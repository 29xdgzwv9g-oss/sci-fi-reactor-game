# SCRAM / Stellar Reactor — Game Mechanics Review

A design and balance review of `scram-stellar-reactor.html`, written as prep for a rebuild in Rive.
Every number below was measured by porting the game's `update()` loop into a headless simulator
(`tools/balance-sim.js`) and running strategies against it, rather than by reading the formulas alone.

---

## 1. Headline findings

The core loop is sound: one positive dial (Power Level) with two lagging penalty meters attached to it,
plus a periodic threat that forces you to interrupt scoring. That's a good arcade skeleton, and it's
worth keeping. Five things undermine it:

1. **The three systems pay off very unequally.** Managing temperature alone scores ~19.5k. Adding shield
   timing takes you to ~34.6k. Adding all Core Stability play on top only reaches ~44.9k. So the most
   mechanically complex system in the game — Stability, with its own bespoke penalty curve — is worth
   the last 23% of the score, while a single well-timed button press per meteor wave is worth 41%.

2. **Temperature is easiest to hold at maximum power.** This inverts the intended risk/reward. Of all
   16 power/cooling combinations, the gentlest thermal drift in the game is Power 100 / Cooling 75 at
   +1.09%/s — 22 seconds to cross the green band. At Power 50 your best option drifts at −3.13%/s
   (7.7s). Difficulty in the thermal system is non-monotonic in power and *minimised* at the top.

3. **Stability rewards no precision.** Because the penalty is flat at 1.0 for anything ≥ 55, all
   stability above 55 is a wasted resource. I swept hover thresholds from 55 to 90 and the entire range
   scores within 2.8% of each other (44.3k–45.6k). There is no wrong answer, so there is no skill.

4. **The shield decision is a hidden, random cliff — and half-committing is worse than not trying.**
   Charge to 52% and you take zero breaches for a ~44.9k run. Charge to only 35% and you get 38.1k;
   charge to 20% and you get **24.4k, which is worse than never charging at all** (26.4k). The correct
   threshold is `strength − 6`, where strength is a random 26–48 the player never sees, and guessing low
   costs *permanent* efficiency. It's the highest-stakes decision in the game and the one with the least
   information.

5. **Nothing scales.** The left schematic is drawn at hard-coded ±200px offsets around
   `cx = W × 0.2496`, so it clips off the left edge below ~820px wide and crosses the panel divider
   below ~758px. The game handles `touchstart` and sets `user-scalable=no`, so phones are clearly
   intended, but on a 390px-wide phone the entire reactor is off-canvas.

One hypothesis I had going in turned out to be **wrong**, and it's worth recording: there is no
end-of-run "all-in burn" exploit. Dumping to 100% power for the last N seconds is worth at most +0.5%
(at N=2) and goes negative past about 4 seconds, because stability decay eats the efficiency multiplier
immediately. Multiplying score by the live state, rather than scoring the state at the end, is what
defends against this — keep that property in the rebuild.

---

## 2. The systems as they actually are

### Controls
Three inputs, all discrete — no analogue sliders:

| Control | Values | Effect |
|---|---|---|
| Power Level | 25 / 50 / 75 / 100 | Only source of score. Drives heat up, stability down. |
| Cooling | 25 / 50 / 75 / 100 | Drives heat down. No other effect. |
| Route Power | Score \| Shields | Binary. All output goes to one or the other. |

### Score
```
effectiveEff = efficiency × heatPenalty × stabilityPenalty
rawPower     = (power/100) × 1200 × effectiveEff
score       += rawPower × dt × 0.52      // only while routed to Score
```
`efficiency` is the permanent damage multiplier (1.0, floor 0.30). Both penalties **cap at 1.0**, so
the entire game is penalty-avoidance — there is never a bonus to chase.

### Temperature
```
dHeat/dt = 0.23125 × power − 0.29375 × cooling
```
Green band is 48–72. Below 48: `penalty = 0.40 + heat/48 × 0.60`. Above 72:
`penalty = 1 − (heat−72)/55`. Meltdown at 115.

Drift rate, %/sec, at full efficiency:

|  | cool 25 | cool 50 | cool 75 | cool 100 |
|---|---|---|---|---|
| **power 25** | −1.56 | −8.91 | −16.25 | −23.59 |
| **power 50** | +4.22 | −3.13 | −10.47 | −17.81 |
| **power 75** | +10.00 | +2.66 | −4.69 | −12.03 |
| **power 100** | +15.78 | +8.44 | **+1.09** | −6.25 |

No pair holds equilibrium, which is fine and intentional — it's what keeps the player working. But note
the best-available drift per power level: 1.56 (p25), 3.13 (p50), 2.66 (p75), **1.09 (p100)**. That
ordering is the bug described in finding #2.

Note also the asymmetry of stakes: cold is *safe*. At the floor (heat 8) you still keep 50% efficiency
and there is no cold failure state, so the cooling dial has lethal consequences in one direction only.

### Core Stability
```
power 100 → −12.0 /s     power 50 → +7.0 /s
power  75 →  −4.5 /s     power 25 → +11.0 /s
plus, if heat > 80:  −(heat−80) × 0.05 /s
penalty = 1 if stability ≥ 55, else 0.25 + stability/55 × 0.75
```
Full swing is 7.7s down / 8.4–13s up — the *same* time scale as the thermal loop, so the two meters
don't layer into distinct rhythms; they just both wobble at ~10s.

The `heat > 80` term is the only genuine cross-system coupling in the design, and it's numerically
negligible: even at heat 115 it contributes −1.75/s against power's −12/s.

### Shields and meteors
```
drain      = 6.2/s constant, +5.5/s while a wave is inbound
charge     = rawPower / 220 × 11    (only while routed to Shields)
strength   = 26 + rand×22 + breaches×4
breach     = strength − min(shield, strength);  damage if breach > 6
on damage  : efficiency −= 0.09 + breach×0.003 ;  heat += 15 + breach×0.4
next wave  : 11 + rand×8 − breaches×0.9  seconds
```
Time to charge shields 0→50% while routed, by power level: 5.68s at p25, 2.10s at p50, 1.29s at p75,
**0.93s at p100**. Since charge scales with `rawPower`, you always want maximum power while charging —
so the two systems *align* rather than conflict, and the advertised "Score or Shields" tension collapses
to a sub-second tap. The real hidden cost of a top-up is the stability you burn spinning to 100%, which
is never communicated.

Full shields decay to zero in 16.1s against an 11–19s wave cadence, so you are always near-empty when a
wave lands. That part is nicely tuned.

---

## 3. Measured strategy results

Averaged over 40 randomised meteor sequences, 60Hz fixed step. How much each system is worth:

| Strategy | Score | Deaths | Breaches |
|---|---|---|---|
| Set power 50 / cooling 50, never touch again | 11,281 | 40/40 | 3.8 |
| Temperature management only (power fixed 50, no shields) | 19,513 | 0/40 | 7.6 |
| Temperature + shield top-ups, no stability play | 34,629 | 0/40 | 0.0 |
| Temperature + shields + stability hover | **44,923** | 0/40 | 0.0 |

Flat power levels, with heat managed and shields on:

| Strategy | Score | Deaths |
|---|---|---|
| Hold 25% forever | 15,544 | 0/40 |
| Hold 50% forever | 34,629 | 0/40 |
| Hold 75% forever | 12,501 | 31/40 |
| Hold 100% forever | 13,356 | 38/40 |

Reading these: the game does demand input (doing nothing melts down 40/40), and shields are the single
highest-leverage action. But a player who never engages with Stability at all still banks 77% of a strong
run, and the 4-position Power switch is effectively a 2-position switch — every good strategy I found
only ever uses 100% and 50%. Note also that holding 75% or 100% is *worse than holding 25%*, because
stability collapse plus thermal runaway kills the run outright; the punishment for over-committing is
already very steep.

Shield top-up target sweep, on the stability-hover baseline:

| Charge target | Score | Deaths | Breaches |
|---|---|---|---|
| never charge shields | 26,407 | 1/40 | 7.6 |
| 20% | 24,370 | 25/40 | 6.9 |
| 35% | 38,128 | 3/40 | 3.3 |
| **52%** | **44,923** | 0/40 | 0.0 |
| 70% | 42,956 | 0/40 | 0.0 |
| 100% | 38,844 | 0/40 | 0.0 |

There *is* a real optimum here — enough, but not more — which is a good mechanic buried under bad
information, since the player cannot see wave strength and so cannot find 52% except by dying.

The non-monotonic bit is worth dwelling on: aiming for 20% scores *below* not shielding at all, and
melts the run down 25 times in 40. Two costs compound. You pay the routing time and still eat the
breach, and then both the breach's `heat += 15` spike and the 100%-power charge window (charge scales
with `rawPower`, so any rational player spins up to charge) push heat into runaway. So the shield system
punishes a tentative, learning player harder than an ignorant one — the worst possible shape for a
mechanic a new player has to discover by experiment.

---

## 4. Recommendations for the rebuild

Roughly ordered by value per unit of work. Note that two different goals are mixed in here — some of
these raise the skill ceiling (making expert play deeper) and some lower the difficulty floor (making the
first run survivable). Where I could measure which one an item affects, I've said so.

**Show the player the numbers they're being judged on.** The green band (48–72), the stability threshold
(55), and the required shield level for the inbound wave are all invisible; the player gets a number and
a colour change. A gauge with a painted green zone, a drift-direction arrow, a threshold tick on the
stability meter, and a "required" marker on the shield bar would convert three guessing games into three
readable decisions. This is nearly free in Rive and is the highest-value change on the list.

**Fix the thermal inversion by capping cooling capacity, not by curving the power response.** I tried
the obvious fix first — making heat generation superlinear, `heatGen ∝ (power/100)^1.6` — and it doesn't
work. Because "difficulty" here is really *how closely some cooling step can cancel the current power
step*, curving one side just re-rolls which pairs happen to line up: best-available drift becomes 4.83
(p25), 0.28 (p50), 0.09 (p75), 1.09 (p100), which makes the lowest power setting the hardest to hold.
Worse inversion than before.

What does work is making maximum cooling insufficient at maximum power. Set
`heatCoolBase = 1.3875` (so cooling 100 exactly cancels power 75) and you get:

| power | best cooling | best drift | verdict |
|---|---|---|---|
| 25 | 25 | 1.45%/s | holdable |
| 50 | 75 | 1.45%/s | holdable |
| 75 | 100 | 0.00%/s | the sustainable cruise setting |
| 100 | 100 | **+5.78%/s** | **unsustainable — 4.2s in band before you must back off** |

That's the design statement you want: 75% is where you live, 100% is a burst you buy with a countdown.
Verify any variant with `node tools/balance-sim.js heatCoolBase=1.3875`; the tool flags power levels that
no cooling setting can hold.

**But know what retuning heat can and cannot buy you.** With that change the ceiling barely moves —
44,912 versus 44,923 — because a competent player just picks a different cooling step; heat is not the
binding constraint on a good run. What *does* change is the beginner experience: "never touch anything"
falls from 11,281 to 4,528 and "temperature only" goes from surviving 40/40 to dying 40/40. So thermal
retuning is a difficulty-floor lever, not a skill-ceiling lever. If you want temperature to matter to
good players, it needs an upside (see below), not harsher penalties.

**Give Stability a reason to be above the threshold.** Replace the flat cap with a continuous curve that
keeps paying — e.g. `penalty = 0.25 + 0.75 × (stability/55)` clamped to 1.15 instead of 1.0, so banking
stability buys a genuine overdrive bonus. Then the hover-threshold decision stops being a 2.8% plateau.

**Make routing a real trade.** Two options: decouple shield charge from power level (fixed charge rate,
so spinning up doesn't help and the choice is purely time-vs-score), or make routing a three-way split
instead of binary. Either way, surface the stability cost of a top-up, since that's the actual price and
it's currently hidden. Decoupling also defuses the non-monotonic trap in §3 — if charging doesn't force
you to 100% power, a partial top-up stops being a meltdown risk and becomes an honest partial mitigation.
Consider softening the breach heat spike (`heat += 15`) for the same reason: it converts one mistake into
a second, unrelated failure.

**Reward the temperature band instead of only punishing its edges.** A narrow hot zone (say 68–72) that
pays 1.10–1.15× would turn "avoid the red" into "ride the edge" — a much better fit for a 2-minute
score attack, and it gives the cooling dial an upside of its own instead of being pure error-correction.

**Separate the time constants.** Put heat on a fast loop (2–4s corrections) and stability on a slow one
(20–30s of accumulated consequence), so the player is layering a twitch task over a strategic one rather
than juggling two things that both wobble every ten seconds.

**Add a difficulty ramp.** Right now the only escalation is meteor cadence. A 2-minute run wants
distinct phases — e.g. thermal only for the first 30s, shields introduced at 30s, stability drain
doubling in the last 40s — so the player learns one system at a time in their first run.

**Clamp the death spiral.** Three unbounded terms compound. `nextWave = 11 + rand×8 − breaches×0.9`
goes negative from 13 breaches, so waves become back-to-back (floored only by the 2.4–3.5s warning
window). Strength grows +4/breach without bound while shields cap at 100, so from 15 breaches an unlucky
roll beats a *full* shield and from 21 breaches every wave does. Efficiency floors at 0.30, so the run
becomes unwinnable but keeps going — the worst of both. Clamp the interval (`Math.max(4, …)`) and cap
strength at what a full shield can absorb (`shieldMax + breachAllowance`, i.e. 106).

**Instant restart.** The end panel's button returns to the briefing screen rather than restarting. For
score attack, "Run Again" should drop straight into a run.

**Add keyboard input.** Four discrete positions map perfectly onto 1–4 / arrow keys; there's currently
mouse and touch only.

---

## 5. Notes for the Rive port specifically

> **If you are building this yourself inside Rive rather than handing it to an engineer, read
> [`RIVE_PROTOTYPE_PLAN.md`](RIVE_PROTOTYPE_PLAN.md) instead of this section.** The first
> recommendation below assumes a developer with a host application, and it is the wrong plan for
> building the whole thing in the Rive editor. The rest of the section still applies.

**With a host app: keep the simulation in code and use Rive for presentation and input.** The reactor is
a numeric integration over continuous state — that belongs in TypeScript, not in a hand-built state
machine. Rive should own every *reactive visual*: core glow and hue, coolant flow speed, shield bubble
scale and opacity, warning pulses, needle and meter positions, damage overlays, switch press feedback.
Drive them from the sim via data binding each frame, and let listeners on the switch shapes report input
back.

**Building entirely in Rive instead:** Rive Scripting (Luau) is generally available and can host the
whole simulation in one Node script, with no host app at all — see `rive/reactor_sim.luau` for a working,
tested implementation and the plan document for how to wire it up.

A concrete input surface to build against:

| Kind | Name | Range / notes |
|---|---|---|
| Number | `temperature` | 0–120, drives core hue, glow, gauge needle |
| Number | `temperatureDrift` | signed %/s, drives the direction arrow |
| Number | `stability` | 0–100 |
| Number | `shield` | 0–100 |
| Number | `shieldRequired` | 0–100, the marker for the inbound wave |
| Number | `efficiency` | 0–1, permanent damage state |
| Number | `outputMW` | 0–1200, drives the output bar and flow density |
| Number | `powerIndex` / `coolingIndex` | 0–3, switch positions |
| Number | `threatProximity` | 0–1 over the warning window, drives the incoming ring |
| Number | `timeLeft` | for the clock and the final-20s urgency state |
| Boolean | `routeToShields` | swaps the flow path highlight |
| Boolean | `waveInbound`, `meltdownImminent`, `running` | latching visual states |
| Trigger | `breach`, `shieldHold`, `meltdown`, `switchClick`, `runStart`, `runEnd` | one-shot effects |

**Three things get strictly better in Rive, so don't port the workarounds:**

- *Hit testing.* The current build rebuilds `controls.reactorBtns` inside `draw()` every frame and hit
  tests those rectangles. Rive listeners attach to the actual shapes — the geometry/input coupling
  disappears, and irregular switch shapes become free.
- *Layout.* Use Rive Layouts with constraints for the two-panel split instead of `leftW = W × 0.52` plus
  hard-coded ±200px offsets. This is what fixes finding #5, and it's what makes the touch support the
  game already has actually usable.
- *Frame-rate independence.* `GAME.shake *= 0.87` and the particle updates (`p.x += p.vx`) are per-frame
  rather than per-second, so screen shake decays twice as fast and sparks fly twice as fast on a 120Hz
  display. Rive's timeline advances in real time, so moving shake and sparks into Rive animations
  removes the class of bug entirely.

**Fix the run clock while you're at it.** `dt = Math.min(0.05, …)` with no accumulator means the
simulation *and the countdown* run slow on frames longer than 50ms, and because it's driven by
`requestAnimationFrame`, backgrounding the tab freezes the run — a free pause on a high-score game.
Drive the timer from wall-clock time and use a fixed-step accumulator for the physics.

**Give the message banner a priority system.** The temperature and stability warnings at lines 502, 508
and 523 re-assign `GAME.message` *every frame* the condition holds, so they overwrite
`⚠ DEBRIS INCOMING` on the frame after it appears. The `stability < 35` warning re-arms its own 1.8s
timer continuously and pins the channel shut. Right now the player loses the shield cue at exactly the
moment they're also fighting temperature. Rank messages by severity and let the meteor warning own the
channel for its full window.

**Dead state not worth carrying over:** `GAME.maxHeat` (unused; the real limits are 115 death / 120
clamp), `GAME.lastMeteorDamage` (written, never read), `mouse.down` (tracked by four handlers, never
read), `controls.reactorBtns[i].level` (stored, never read — the index is what's used), and
`meteorWarning` / `meteorIncoming`, which are always set and cleared together and can collapse to one
flag. Also worth renaming: the internal variable is `confinement` but the UI says "Core Stability", and
`efficiency` vs `effectiveEff` is an easy pair to confuse — the UI's "EFF" readout is the derived one,
so permanent damage is only ever visible as `DMG ×N`.

---

## 6. Using the balance simulator

`tools/balance-sim.js` is a faithful headless port of `update()` — same formulas, same constants, a
seeded RNG so strategies are compared against identical meteor sequences. It's the fastest way to retune
before committing to art:

```bash
node tools/balance-sim.js                            # baseline report
node tools/balance-sim.js heatCoolBase=1.3875         # test the cooling cap
node tools/balance-sim.js heatGenExponent=1.6 stabThreshold=70
```

Any tunable in the `C` block can be overridden as `key=value` on the command line. The report covers
per-system contribution, flat power levels, the stability hover sweep, the shield top-up sweep, the
end-of-run burn check, the thermal drift matrix (flagging power levels no cooling setting can hold),
shield charge timings, and the meteor escalation ramp.

Two things to watch when you change a number. First, the spread between the "temperature only", "no
stability play" and "full play" rows — that gap *is* the skill ceiling, and widening it is the main
balance goal. Second, whether the "nothing: never touched" and flat-power rows move in the same
direction as the ceiling or the opposite way; as the thermal experiment above shows, it's easy to make a
change that only punishes beginners while leaving expert play untouched.
