#!/usr/bin/env node
//
// Headless balance simulator for SCRAM / Stellar Reactor.
//
// A faithful port of the update() loop in scram-stellar-reactor.html, wrapped in a
// strategy harness. Use it to retune the constants below and see what it does to the
// skill ceiling before rebuilding the presentation layer.
//
//   node tools/balance-sim.js
//
// Any tunable can be overridden from the command line to test a proposed change:
//
//   node tools/balance-sim.js heatCoolBase=1.3875
//   node tools/balance-sim.js heatGenExponent=1.6 stabThreshold=70
//
// The number to watch is the spread between the "temperature only", "no stability play"
// and "full play" rows of the strategy table. That spread IS the game's skill ceiling.

// ---------------------------------------------------------------------------
// TUNABLES — these mirror the constants in the HTML build
// ---------------------------------------------------------------------------
const C = {
  runSeconds: 120,

  levels: [25, 50, 75, 100],

  // Score
  powerToMW: 1200,
  scoreRate: 0.52,

  // Temperature
  heatGenBase: 1.85,
  heatGenExponent: 1, // >1 makes heat generation superlinear in power level
  heatCoolBase: 2.35,
  heatDtScale: 12.5,
  heatMin: 8,
  heatMax: 120,
  heatStart: 55,
  bandLo: 48,
  bandHi: 72,
  coldFloor: 0.40, // efficiency multiplier at heat 0
  hotFalloff: 55, // penalty = 1 - (heat - bandHi) / hotFalloff
  meltdownAt: 115,

  // Core Stability (higher is better)
  stabStart: 66,
  stabMin: 8,
  stabMax: 100,
  stabDrain: { 100: -12.0, 75: -4.5, 50: 7.0, 25: 11.0 },
  stabHeatCoupling: 0.05, // per point of heat above 80
  stabHeatCouplingAbove: 80,
  stabThreshold: 55, // penalty is flat 1.0 at or above this
  stabFloorPenalty: 0.25,

  // Shields
  shieldStart: 55,
  shieldMax: 100,
  shieldDrain: 6.2,
  shieldWaveDrain: 5.5,
  shieldChargeDiv: 220,
  shieldChargeMul: 11,

  // Meteors
  firstWaveMin: 14,
  firstWaveRand: 6,
  waveGapMin: 11,
  waveGapRand: 8,
  waveGapPerBreach: 0.9,
  warningMin: 2.4,
  warningRand: 1.1,
  strengthMin: 26,
  strengthRand: 22,
  strengthPerBreach: 4,
  breachAllowance: 6,
  absorbCost: 0.9,
  effLossFlat: 0.09,
  effLossPerBreach: 0.003,
  effFloor: 0.30,
  breachHeatFlat: 15,
  breachHeatPerPoint: 0.4,

  effPenaltyFloor: 0.12,
};

// Apply `key=value` overrides from argv so proposals can be tested without editing the file.
const overrides = [];
for (const arg of process.argv.slice(2)) {
  const m = /^(\w+)=(-?[\d.]+)$/.exec(arg);
  if (!m) {
    console.error(`ignoring unrecognised argument: ${arg}`);
    continue;
  }
  const [, key, value] = m;
  if (!(key in C)) {
    console.error(`ignoring unknown tunable: ${key}`);
    continue;
  }
  C[key] = parseFloat(value);
  overrides.push(`${key}=${value}`);
}
if (overrides.length) console.log(`overrides: ${overrides.join('  ')}`);

const DT = 1 / 60;

// ---------------------------------------------------------------------------
// Deterministic RNG so strategies can be compared on identical wave sequences
// ---------------------------------------------------------------------------
let seed = 12345;
const rnd = () => {
  seed = (seed * 1103515245 + 12345) & 0x7fffffff;
  return seed / 0x7fffffff;
};

// ---------------------------------------------------------------------------
// Simulation
// ---------------------------------------------------------------------------
function makeGame() {
  return {
    timeLeft: C.runSeconds,
    totalEnergy: 0,
    heat: C.heatStart,
    stability: C.stabStart,
    shield: C.shieldStart,
    efficiency: 1.0,
    effectiveEff: 1.0,
    output: 0,
    waveTimer: C.firstWaveMin + rnd() * C.firstWaveRand,
    waveInbound: false,
    warningLeft: 0,
    breaches: 0,
    dead: null,
    // telemetry
    timeInBand: 0,
    timeStabOk: 0,
    divertTime: 0,
    waves: 0,
  };
}

function heatDrift(power, cooling, efficiency = 1) {
  const gen =
    Math.pow(power / 100, C.heatGenExponent) *
    C.heatGenBase *
    (1 + (1 - efficiency) * 0.35);
  const cool = (cooling / 100) * C.heatCoolBase * (0.75 + efficiency * 0.25);
  return (gen - cool) * C.heatDtScale;
}

function heatPenaltyFor(heat) {
  if (heat < C.bandLo) return C.coldFloor + (heat / C.bandLo) * (1 - C.coldFloor);
  if (heat > C.bandHi) return 1 - (heat - C.bandHi) / C.hotFalloff;
  return 1;
}

function stabPenaltyFor(stability) {
  if (stability >= C.stabThreshold) return 1;
  return C.stabFloorPenalty + (stability / C.stabThreshold) * (1 - C.stabFloorPenalty);
}

function step(G, dt, ctrl) {
  const { power, cooling, routeToShields } = ctrl;

  G.timeLeft -= dt;
  if (G.timeLeft <= 0) {
    G.dead = 'TIME UP';
    return;
  }

  let stab = G.stability + C.stabDrain[power] * dt;
  if (G.heat > C.stabHeatCouplingAbove) {
    stab -= (G.heat - C.stabHeatCouplingAbove) * C.stabHeatCoupling * dt;
  }
  G.stability = Math.max(C.stabMin, Math.min(C.stabMax, stab));

  G.heat += heatDrift(power, cooling, G.efficiency) * dt;
  G.heat = Math.max(C.heatMin, Math.min(C.heatMax, G.heat));

  const hp = heatPenaltyFor(G.heat);
  if (G.heat >= C.meltdownAt) {
    G.dead = 'MELTDOWN';
    return;
  }
  const sp = stabPenaltyFor(G.stability);

  if (hp >= 1) G.timeInBand += dt;
  if (sp >= 1) G.timeStabOk += dt;

  G.effectiveEff =
    G.efficiency *
    Math.max(C.effPenaltyFloor, hp) *
    Math.max(C.effPenaltyFloor, sp);

  const rawPower = (power / 100) * C.powerToMW * G.effectiveEff;

  let toShields = 0;
  if (routeToShields) {
    toShields = rawPower;
    G.output = 0;
    G.divertTime += dt;
  } else {
    G.output = rawPower;
    G.totalEnergy += rawPower * dt * C.scoreRate;
  }

  const charge = routeToShields
    ? (toShields / C.shieldChargeDiv) * C.shieldChargeMul * dt
    : 0;
  const drain = (C.shieldDrain + (G.waveInbound ? C.shieldWaveDrain : 0)) * dt;
  G.shield = Math.min(C.shieldMax, Math.max(0, G.shield + charge - drain));

  if (!G.waveInbound) {
    G.waveTimer -= dt;
    if (G.waveTimer <= 0) {
      G.waveInbound = true;
      G.warningLeft = C.warningMin + rnd() * C.warningRand;
      G.waves++;
    }
  } else {
    G.warningLeft -= dt;
    if (G.warningLeft <= 0) {
      G.waveInbound = false;
      const strength =
        C.strengthMin + rnd() * C.strengthRand + G.breaches * C.strengthPerBreach;
      const absorbed = Math.min(G.shield, strength);
      const breach = strength - absorbed;
      G.shield = Math.max(0, G.shield - absorbed * C.absorbCost);
      if (breach > C.breachAllowance) {
        G.breaches++;
        G.efficiency = Math.max(
          C.effFloor,
          G.efficiency - C.effLossFlat - breach * C.effLossPerBreach
        );
        G.heat += C.breachHeatFlat + breach * C.breachHeatPerPoint;
      }
      G.waveTimer =
        C.waveGapMin + rnd() * C.waveGapRand - G.breaches * C.waveGapPerBreach;
    }
  }
}

function run(policy, s) {
  seed = s;
  const G = makeGame();
  let t = 0;
  while (!G.dead) {
    step(G, DT, policy(G, t));
    t += DT;
  }
  return G;
}

function avg(policy, n = 40) {
  let score = 0,
    deaths = 0,
    breaches = 0;
  for (let i = 0; i < n; i++) {
    const G = run(policy, 1000 + i * 7717);
    score += G.totalEnergy;
    breaches += G.breaches;
    if (G.dead !== 'TIME UP') deaths++;
  }
  return { score: score / n, deaths, breaches: breaches / n, n };
}

// ---------------------------------------------------------------------------
// Strategies. `powerFn` picks a power level; cooling is a bang-bang controller
// aimed at the middle of the green band; shields are topped up only when a wave
// is inbound and we are below target.
// ---------------------------------------------------------------------------
function strategy(powerFn, opts = {}) {
  const shieldTarget = opts.shieldTarget ?? 52;
  const useShields = opts.useShields !== false;
  const manageHeat = opts.manageHeat !== false;
  let cooling = 50;
  return (G, t) => {
    if (manageHeat) {
      if (G.heat > C.bandHi - 4) cooling = 100;
      else if (G.heat < C.bandLo + 4) cooling = 25;
    }
    let power = powerFn(G, t);
    let routeToShields = false;
    if (useShields && G.waveInbound && G.shield < shieldTarget) {
      routeToShields = true;
      power = 100; // charge scales with raw power, so always spin up
    }
    return { power, cooling, routeToShields };
  };
}

const hover = (th = 58) => (G) => (G.stability > th ? 100 : 50);

// Spend time at maximum power while there is thermal headroom, fall back to a
// sustainable level once heat climbs. This is the skill expression in a design
// where max power cannot be held indefinitely.
const thermalBurst = (burstBelow, cruise) => (G) =>
  G.heat < burstBelow ? 100 : cruise;

// ---------------------------------------------------------------------------
// Report
// ---------------------------------------------------------------------------
const pad = (s, n) => String(s).padStart(n);
const padE = (s, n) => String(s).padEnd(n);

function table(title, rows) {
  console.log(`\n=== ${title} ===`);
  for (const [label, r] of rows) {
    console.log(
      `  ${padE(label, 40)} ${pad(r.score.toFixed(0), 7)}   deaths ${pad(
        r.deaths,
        2
      )}/${r.n}   breaches ${r.breaches.toFixed(1)}`
    );
  }
}

table('how much does each system contribute?', [
  [
    'nothing: power 50 / cool 50, never touched',
    avg(() => ({ power: 50, cooling: 50, routeToShields: false })),
  ],
  [
    'temperature only',
    avg(strategy(() => 50, { useShields: false })),
  ],
  ['temperature + shields', avg(strategy(() => 50))],
  ['temperature + shields + stability', avg(strategy(hover(58)))],
]);

table(
  'flat power levels (heat managed, shields on)',
  C.levels.map((lv) => [`hold ${lv}% forever`, avg(strategy(() => lv))])
);

table(
  'thermal burst: 100% while heat < X, else cruise at 75%',
  [50, 55, 60, 65, 70].map((x) => [
    `burst below heat ${x}`,
    avg(strategy(thermalBurst(x, 75))),
  ])
);

table(
  'stability hover threshold sweep',
  [55, 58, 60, 65, 70, 80, 90].map((th) => [
    `hover at ${th} (100% above / 50% below)`,
    avg(strategy(hover(th))),
  ])
);

table(
  'shield top-up target sweep',
  [0, 20, 35, 52, 70, 100].map((tg) => [
    tg === 0 ? 'never charge shields' : `charge to ${tg}%`,
    avg(strategy(hover(58), { useShields: tg > 0, shieldTarget: tg })),
  ])
);

table(
  'end-of-run burn (force 100% for the last N seconds)',
  [0, 2, 4, 6, 8, 12, 20].map((n) => [
    n === 0 ? 'no burn' : `burn last ${n}s`,
    avg(strategy((G) => (G.timeLeft < n ? 100 : hover(58)(G)))),
  ])
);

console.log('\n=== thermal drift, %/sec at full efficiency ===');
process.stdout.write('        ');
C.levels.forEach((c) => process.stdout.write(pad('cool ' + c, 9)));
console.log();
for (const p of C.levels) {
  process.stdout.write(pad('pwr ' + p, 8));
  for (const c of C.levels) {
    const r = heatDrift(p, c);
    process.stdout.write(pad((r >= 0 ? '+' : '') + r.toFixed(2), 9));
  }
  console.log();
}

console.log('\n  gentlest available drift per power level (lower = easier to hold):');
for (const p of C.levels) {
  let best = Infinity,
    bestC = null;
  for (const c of C.levels) {
    const r = Math.abs(heatDrift(p, c));
    if (r < best) {
      best = r;
      bestC = c;
    }
  }
  const band = C.bandHi - C.bandLo;
  const EPS = 1e-9;
  // If every cooling option still leaves heat rising, this power level cannot be held.
  const sustainable = C.levels.some((c) => heatDrift(p, c) <= EPS);
  const crossing =
    best < EPS ? 'holds indefinitely' : `${(band / best).toFixed(1)}s to cross the ${band}-point band`;
  console.log(
    `    power ${pad(p, 3)}%: cooling ${pad(bestC, 3)}% -> ${best.toFixed(
      2
    )}%/s  (${crossing})` +
      (sustainable ? '' : '   UNSUSTAINABLE: heat rises at every cooling setting')
  );
}

console.log('\n=== seconds of routing needed to charge shields 0 -> 50% ===');
for (const p of C.levels) {
  const gross = ((p / 100) * C.powerToMW / C.shieldChargeDiv) * C.shieldChargeMul;
  const net = gross - C.shieldDrain;
  console.log(
    `  power ${pad(p, 3)}%: gross ${gross.toFixed(1)}/s   net ${net.toFixed(
      1
    )}/s   -> ${(50 / net).toFixed(2)}s`
  );
}

console.log('\n=== meteor escalation ===');
console.log('  (a full shield absorbs up to shieldMax + breachAllowance before a breach lands)');
const absorbable = C.shieldMax + C.breachAllowance;
for (let b = 0; b <= 22; b += 2) {
  const lo = C.waveGapMin - b * C.waveGapPerBreach;
  const hi = C.waveGapMin + C.waveGapRand - b * C.waveGapPerBreach;
  const smin = C.strengthMin + b * C.strengthPerBreach;
  const smax = C.strengthMin + C.strengthRand + b * C.strengthPerBreach;
  const notes = [];
  if (lo < 0) notes.push('gap can go negative: back-to-back waves');
  if (smax > absorbable) {
    notes.push(
      smin > absorbable
        ? 'EVERY wave beats a full shield'
        : 'unlucky rolls beat a full shield'
    );
  }
  console.log(
    `  ${pad(b, 2)} breaches: gap ${pad(lo.toFixed(1), 5)}..${hi.toFixed(
      1
    )}s   strength ${pad(smin, 3)}..${pad(smax, 3)}` +
      (notes.length ? `   <-- ${notes.join('; ')}` : '')
  );
}
console.log();
