# Building the prototype in Rive

A build plan for getting a playable, demoable version of SCRAM out of Rive without
needing to learn to program.

Read this instead of section 5 of `MECHANICS_REVIEW.md`, which was written assuming an
engineer would build the game logic in TypeScript. That advice does not apply to you.

The script in `rive/reactor_sim.luau` has been run and tested — it is not untested
sample code — and every number below was measured by `rive/reactor_sim.test.luau` over
25 seeded runs per strategy.

---

## 1. The good news about Rive

Rive Scripting is generally available and runs on **Luau** (Roblox's typed dialect of
Lua). You don't need a host app, a web project, or a build step. Complete games have
shipped entirely inside Rive with it — Rive publishes
[Snake](https://rive.app/community/files/25748-48110-snake-game/),
[Slot Machine](https://rive.app/community/files/25759-slot-machine-game-with-scripting/)
and [Plinko](https://rive.app/marketplace/25772-blinko-scripted-game/) as complete
examples you can open and pick apart. Your game is *less* mechanically demanding than
Snake: nothing moves and nothing collides.

Three things work in your favour:

- **The visuals need no code.** Gauges, the core, the radiator panels, switch states
  and text are all ordinary Rive artwork driven by data binding. Only the simulation
  needs a script, and it's written.
- **The Rive editor has a built-in [AI Agent](https://rive.app/docs/editor/ai-agent)**
  that writes and edits scripts.
- **Rive's docs already fix the timing bug in your HTML build.** Their
  [Fixed-Step Advance](https://rive.app/docs/scripting/protocols/node-scripts) pattern
  is the right solution and the script uses it.

---

## 2. The design has to come from real physics, or you end up teaching rules

Two earlier attempts failed, and both failures are worth keeping in mind because they
are the traps to avoid if you tune this yourself.

**Attempt one was a thermostat.** With cooling pinned at maximum, the four power levels
still spanned a usable range of thermal drift, so the cooling switch never had to move.
The reason is structural: in a steady state, heat in must equal heat out, which ties the
two switches together and leaves only *one* free choice — and one free choice means one
best setting to park on. Giving cooling a price changed which setting that was and
nothing else.

**Attempt two was invented physics.** To force both switches to stay live, I made
cooling consume a "coolant reserve" that only refilled with the pumps off. It worked
mechanically and it was nonsense: a real reactor runs a closed loop and consumes no
coolant, the pumps scale with reactor power rather than being independent, and there is
nowhere for the waste to go on a ship. It was a rule you would have to teach, and every
player would have quietly noticed it was fake.

**The third attempt just uses the constraint that actually governs a nuclear ship.** In
vacuum there is no air and no water to dump heat into, so the only way to shed it is to
radiate it. That means enormous, thin, fragile radiator panels — and those panels are
exactly what a debris field destroys. Once you start from there, the whole game falls
out and there is nothing left to explain.

---

## 3. The loop, in four rules

1. **More reactor power means more output and a hotter core.**
2. **A hot core is a more efficient core**, so heat is money — right up until the core
   hits its limit and you lose the ship.
3. **The radiators shed heat, and they work far harder when the core is hot.** So every
   power setting settles at its own temperature. At full power the reactor makes more
   heat than the radiators can ever shed, so full power is a burst, not a setting.
4. **Debris fields arrive on a schedule you can see.** Fold the panels or lose them —
   and folded panels shed almost nothing, so throttle down before you fold.

Every one of those is just how the ship works. There is no budget to explain, no
resource that comes from nowhere.

### Where each power setting settles

This table is not hand-placed. It falls out of one exponent in rule 3, and it is the
whole difficulty curve of the game:

| Reactor power | Undamaged | 80% panels | 60% panels | 45% panels |
|---|---|---|---|---|
| 25% | 44 | 51 | 62 | 75 |
| 50% | 70 | 81 | 99 | **melts** |
| 75% | 92 | **melts** | **melts** | **melts** |
| 100% | **melts** | **melts** | **melts** | **melts** |

Read down the first column and you have the core tension: 75% is a hot, sustainable
cruise with almost no margin, and 100% is always a countdown. Read across and you have
the consequence of losing panels — every hit takes a setting away from you, permanently.
That's your difficulty ramp, and the player *feels* it as their ship degrading rather
than as a difficulty number going up.

### What playing well actually looks like

> Panels out, reactor up, core climbing into the red — you're earning double what a
> cautious player earns. The debris countdown hits ten seconds, so you throttle back and
> watch the needle fall. At three seconds you fold the panels, and now nothing is
> shedding heat at all, so you're sitting at minimum power with the core creeping up
> while the field goes past. Panels back out, reactor to full, and you're climbing again.

Fold too early and you throw away good earning time. Fold too late, or fold while still
running hot, and the core cooks with nowhere to put the heat. Don't fold at all and you
keep every watt, but the debris shreds panel area you never get back.

And near the end of the shift, panels you'll never need again stop being worth
protecting — so you leave them out and take the hit. It's situational rather than a big
win, but it's a lovely last beat for a high-score run.

### How it measures up

| How the player plays | Score | Outcome |
|---|---|---|
| Hold 100% power, never touch anything | 8,952 | **melts down 25/25** |
| Hold 75% power, never touch anything | 12,865 | **melts down 25/25** |
| Hold 50% power, never touch anything | 14,687 | **melts down 25/25** |
| Hide at 25% power and ignore everything | 10,922 | survives, earns almost nothing |
| Manage heat well but never fold the panels | 22,220 | survives on a shredded ship |
| Fold on time but never move the power dial | 23,898 | survives |
| Play it properly | **32,122** | survives 25/25 |

Both controls have to earn their keep, and they do: folding without managing power gets
you 74% of a good score, and managing power without folding gets you 69%. Cruising
hotter pays smoothly too — 24,614 at a cruise temperature of 70, up to 32,122 at 95 —
so there's a visible reward for nerve rather than a cliff.

### On tempo

`thermalRate` in the script sets how fast the core reacts, and it's the most important
number in the file. The best play currently needs **0.75 switch changes per second** —
about one every 1.3 seconds. That matters for your demo specifically: someone playing
for the first time, in front of other people, cannot mash. The test asserts the best
play stays under one click per second, so you'll be told if retuning breaks it.

---

## 4. Built for a one-day demo

Since you're showing this to several people in one day on your own laptop:

- **A session leaderboard.** `best1`, `best2`, `best3` hold the session's top three,
  `lastScore` and `lastRank` describe the shift that just finished, `runsPlayed` counts
  turns. Nothing is written to disk, so it resets when you close the file — which is
  what you want for a single day's competition.
- **A `newRecord` trigger** that fires when someone takes the top spot. Put a loud
  animation on this. It's the single best thing you can do for the atmosphere, because
  it makes the previous player's score something to beat.
- **Instant restart.** Fire `startRun` and a new shift begins immediately. Don't put a
  briefing screen in the way; the HTML build's "Run Again" goes back to the
  instructions, which is exactly wrong when there's a queue.
- **75-second shifts** by default (`runSeconds`). Try 60 if the queue is long.

Two things for handing a laptop around: **make the two controls big**, since people will
be reaching across to a screen that isn't theirs and Rive's interactions are
pointer-based; and **show the session best on screen during play**, not just on the
results panel. The competition is the fun part and it should be visible while they play.

---

## 5. Wiring it up

### The view model

Make one view model called `Reactor` with these properties. The names must match the
script exactly.

**Your UI writes these; the script reads them:**

| Property | Type | Notes |
|---|---|---|
| `powerIndex` | Number | 0–3 for 25/50/75/100% |
| `radiatorsStowed` | Boolean | true = folded and protected |
| `startRun` | Trigger | fire to start or restart |

**The script writes these; bind your artwork to them:**

| Property | Type | What it's for |
|---|---|---|
| `temperature` | Number | 0–100, you lose at 100. Core hue, glow, the main gauge |
| `temperatureDrift` | Number | Signed. A rising/falling arrow |
| `dangerZone` | Boolean | Alarm states |
| `efficiency` | Number | Current output multiplier — show it, it's the reward |
| `headroom` | Number | 0–1 of safe range left |
| `radiatorCapacity` | Number | 0–1 surviving panel area |
| `deployment` | Number | 0–1 — drive the panel fold animation directly from this |
| `stowed` | Boolean | What the switch is asking for |
| `shedding` | Number | Heat being radiated now. Panel glow, heat shimmer |
| `outputMW` | Number | Current output |
| `score` | Number | The score readout |
| `nextWaveIn` | Number | Seconds to the next field — **put this on screen, it's the plan** |
| `waveImminent` | Boolean | Inside the warning window |
| `waveProximity` | Number | 0–1 across the warning. Countdown ring |
| `exposed` | Boolean | A field is close and the panels are still out. Big red light |
| `damageCount` | Number | Hits taken |
| `timeLeft` | Number | The clock |
| `running` | Boolean | Swaps menu and play states |
| `lastScore`, `bestScore` | Number | Results and session best |
| `best1`, `best2`, `best3` | Number | The leaderboard |
| `lastRank` | Number | 1–3, or 0 if unplaced |
| `runsPlayed` | Number | Turns taken |
| `radiatorHit` | Trigger | Panels shredded — shake, sparks, tear |
| `wavePassed` | Trigger | Got through clean — a satisfying pulse |
| `waveWarning` | Trigger | Field detected — klaxon |
| `meltdown` | Trigger | Loss animation |
| `runEnded` | Trigger | Show results |
| `newRecord` | Trigger | Celebrate |

### The controls

No scripting needed. Each power position is a shape with a **Listener** that sets
`powerIndex` to 0, 1, 2 or 3, and the artwork highlights whichever matches.
`radiatorsStowed` is a toggle.

Worth noting because you skip something awkward: the HTML build recalculates invisible
rectangles inside its drawing code every frame and checks whether your click landed in
one. In Rive, the shape *is* the button.

### The script

Create a new **Node** script, paste in `rive/reactor_sim.luau`, add it to your artboard.
Select it in the Hierarchy and every balance number appears as an editable field —
`thermalRate`, `rejectionAtFull`, `radiatorLossPerHit`, `runSeconds` and the rest. **Tune
the game there, not in the code.**

### Layout

Use Rive **Layouts** with constraints. Don't copy the HTML build's approach: it positions
the reactor at fixed pixel offsets, so it clips off the left edge below about 820px wide
and collides with the panel divider below about 758px.

---

## 6. What to build, in priority order

Build in this order so you always have something demoable, and if you run short you stop
at the end of a stage rather than having four half-finished ones.

**Stage 1 — Playable and ugly.** One artboard, the `Reactor` view model, the script
pasted in, four power buttons and a fold toggle as plain rectangles, meters as plain
bars, score and countdown as text. The goal is to feel the rhythm.

**Stage 2 — Make the three readings legible.** The highest-value work on the list, and
it's design work rather than code. The player needs exactly three things at a glance:

- **The core temperature**, with the limit marked and an arrow for which way it's
  drifting. Biggest thing on screen.
- **The countdown to the next debris field.** This is what turns the game from a
  reaction test into a plan. Make it impossible to miss.
- **Whether the panels are still out.** Bind a big warning to `exposed` — a field is
  close and you haven't folded. This one property prevents nearly every unfair death.

Show `efficiency` as a live multiplier too. It's what makes running hot feel rewarding
rather than merely risky.

**Stage 3 — Make it feel good.** What Rive is for. Drive the panel fold animation
straight off `deployment`; make the core glow and shift hue with temperature; put heat
shimmer on `shedding`; shake and tear on `radiatorHit`; a big `newRecord` celebration.
The radiators folding and unfolding is your hero animation — it's the most physical,
readable thing in the game, and it happens five times a run.

**Stage 4 — Only if there's room.** Sound. A phased tutorial. Leave it out until 1–3 are
solid.

---

## 7. Checking your changes without playing for hours

`rive/reactor_sim.test.luau` runs the **actual script** you paste into Rive against a
stubbed Rive, searches a grid of play strategies, and asserts the design still holds:

```bash
luau rive/reactor_sim.test.luau
```

It checks that you can't win by setting the power dial once, that ignoring the debris
schedule is punished, that folding alone isn't enough, that hiding at low power is poor,
that running hot is rewarded, that the best play stays under one click per second, and
that the leaderboard works. It also prints the equilibrium table above, recalculated from
whatever constants you've set — the fastest way to see what a tuning change did.

You'll need [Luau](https://github.com/luau-lang/luau/releases) — one downloaded file, no
installation.

`tools/balance-sim.js` is the equivalent for the *original HTML* game and needs only
Node. It's still useful for understanding the old design.

---

## 8. The one thing to hold on to

The single most valuable property of this version is that **you never have to explain
it.** Panels shed heat. Debris breaks panels. Folded panels don't shed. A hot reactor
makes more power. Someone can watch one run over your shoulder and understand the whole
game.

Protect that as you build. If you find yourself adding a rule that needs a sentence of
justification — a meter that fills for no reason, a resource that comes from nowhere —
it will read as fake to a player even if they can't say why, and the demo will land
worse for it. Everything in the current design is something a ship actually has to deal
with, and that's what will make it feel real.
