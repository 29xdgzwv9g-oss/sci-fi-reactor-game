# Building the prototype in Rive

A build plan for getting a playable, demoable version of SCRAM out of Rive without
needing to learn to program.

Read this instead of section 5 of `MECHANICS_REVIEW.md`, which was written assuming an
engineer would build the game logic in TypeScript. That advice does not apply to you.

The script in `rive/reactor_sim.luau` has been run and tested — it is not untested
sample code — and every number quoted below was measured by `rive/reactor_sim.test.luau`
over 25 seeded runs per strategy.

---

## 1. The good news about Rive

Rive Scripting is generally available and runs on **Luau** (Roblox's typed dialect of
Lua). You don't need a host app, a web project, or a build step. Complete games have
shipped entirely inside Rive with it — Rive publishes
[Snake](https://rive.app/community/files/25748-48110-snake-game/),
[Slot Machine](https://rive.app/community/files/25759-slot-machine-game-with-scripting/)
and [Plinko](https://rive.app/marketplace/25772-blinko-scripted-game/) as complete
examples you can open and pick apart. Your game is *less* mechanically demanding than
Snake: nothing moves and nothing collides. It's a few meters and three switches.

Three things work in your favour:

- **The visuals need no code.** Gauges, the core, the shield bubble, switch states and
  text readouts are all ordinary Rive artwork driven by data binding. Only the
  simulation needs a script, and it's written.
- **The Rive editor has a built-in [AI Agent](https://rive.app/docs/editor/ai-agent)**
  that writes and edits scripts, so you're not alone with Luau.
- **Rive's docs already fix the timing bug in your HTML build.** Their
  [Fixed-Step Advance](https://rive.app/docs/scripting/protocols/node-scripts) pattern
  is the correct solution, and the script already uses it.

---

## 2. You were right about the loop, and here is why

You said: *"So I set cooling to max and never change it, and just move power up and
down to hold the temperature? That's not a very engaging loop."*

That was correct, and it was a real flaw in what I first proposed. Here is the problem
in one table — thermal drift at each power level with the pumps pinned at maximum:

| Power | Drift with cooling pinned at 100% |
|---|---|
| 25% | −14.8 /s |
| 50% | −9.1 /s |
| 75% | −3.3 /s |
| 100% | +2.5 /s |

You have a slow fall at 75% and a slow rise at 100%, which is everything you need to
hold a temperature. So the cooling switch never has to move. It's decorative.

**The reason is structural, and worth understanding because it will bite any variation
you try.** If you hold a steady state, heat going in must equal heat coming out. That
equation ties the two switches together, so there is really only *one* free choice, and
one free choice means one best setting to park on. I also tried giving cooling a price
(the pumps draw power from your own output, so cooling costs you score). That changed
*which* setting was best and nothing else: parking cooling at 75% scored 19,639 against
17,062 for active play. Still a thermostat.

The only real fix is to give the two switches genuinely **different jobs**, so that
neither one can do the other's work.

You were also right about the second thing: *"low power lets you ignore debris"* is
mechanically defensible but unintuitive. It's gone. Low power is now simply *poor* — a
cold core barely earns anything — and it is no longer safe either.

---

## 3. The loop, in four rules

1. **Power makes money and makes heat.**
2. **The hotter the core, the more every unit of power is worth** — ×0.6 when cold,
   ×1.7 at the red line. Cross the line and you melt down and lose the run.
3. **Cooling removes heat but burns coolant reserve. The reserve only refills while the
   pumps are switched OFF**, and an empty reserve means the pumps barely work.
4. **Debris waves** arrive every 10–20 seconds. Route power to shields to block one.
   Anything that gets through spikes the core temperature and permanently wrecks some
   of your cooling capacity, which lowers your ceiling for the rest of the run.

### Why that is a game and not a thermostat

You *want* to sit as close to the red line as you dare, because heat is money. Getting
there is easy — ease off the pumps. Staying there is the hard part, because **heat only
comes down by spending reserve, and reserve only comes back by letting heat climb.**
The two meters fight each other, so neither switch can be set and forgotten.

That gives the run a rhythm the player can feel:

> Pumps off, reactor up — you're earning well and the core is climbing.
> Approaching the red line — throttle down and slam the pumps on. Now you're earning
> almost nothing while the needle comes back. Pumps off again, reactor up.
> And somewhere in the middle of that, debris shows up and you have to spend a second
> of your income on shields instead.

Here is the table that shows why neither switch can be parked:

| Pump setting | Coolant reserve | Highest power it can hold |
|---|---|---|
| OFF | **+14 /s** | nothing — the core always climbs |
| LOW (33%) | −7.3 /s | 25% power, while reserve lasts |
| HIGH (66%) | −14.5 /s | 75% power, while reserve lasts |
| MAX (100%) | −22 /s | 100% power, while reserve lasts |

The only setting that pays you back is the one that can't hold the core. Every setting
that removes heat is borrowing against a reserve that has to be repaid.

### How it measures up

Averaged over 25 seeded runs per strategy:

| How the player plays | Score | Outcome |
|---|---|---|
| Best of all 16 set-and-forget combinations | 16,578 | **melts down 25/25** |
| Best "park the pumps, use power only" policy | 15,796 | **melts down 25/25** |
| Best "park power, use the pumps only" policy | 18,631 | **melts down 25/25** |
| Sit at low power and ignore debris | 7,224 | **melts down 25/25** |
| Play the rhythm but ignore debris | 16,583 | **melts down 25/25** |
| Play the rhythm and block debris | **40,627** | survives 25/25 |

Every way of not engaging now ends in a meltdown, and playing properly scores about
2.5x the best of them. The reward for nerve is visible and smooth, too — holding the
core at 70 scores 32,337, at 85 scores 37,469, and at 94 scores 40,627.

### On tempo

The script's `heatRateScale` sets how fast the core drifts, and it is the most
important number in the file. I tuned it by measuring how many switch changes the best
strategy needs per second:

- At `7`, the best play was frantic switch-mashing at **2.07 clicks/sec**.
- At `4` (the default), the best play is a rhythm at **0.80 clicks/sec** — about one
  change every 1.3 seconds — and greedy fast play melts down.
- At `3`, the core drifts so slowly there's no reason to go near the red line at all.

This matters for your demo specifically: someone playing for the first time, in front
of other people, cannot mash. The test asserts the best play stays under 1 click/sec,
so if you retune something and break that, you'll be told.

---

## 4. Built for a one-day demo

Since you're showing this to several people in one day on your own laptop, the script
already handles the high-score side:

- **A session leaderboard.** `best1`, `best2`, `best3` hold the top three scores of the
  session, `lastScore` and `lastRank` describe the run that just finished, and
  `runsPlayed` counts turns. Nothing is saved to disk, so it resets when you close the
  file — which is what you want for a single day's competition.
- **A `newRecord` trigger** that fires when someone takes the top spot. Put a loud
  animation on this. It is the single best thing you can do for the atmosphere of a
  demo, because it makes the previous player's score something to beat.
- **Instant restart.** Fire the `startRun` trigger and a new run begins immediately. Do
  not put a briefing screen in the way; the HTML build's "Run Again" button goes back
  to the instructions, which is exactly wrong when there's a queue.
- **75-second runs** by default (`runSeconds`). Long enough to have a story, short
  enough that people will want another go. Try 60 if the queue is long.

Two things to get right for handing a laptop around:

- **Make the switches big.** People will be reaching across to a screen that isn't
  theirs. Rive's interactions are pointer-based, so plan on clicking rather than
  keyboard shortcuts.
- **Show the previous score and the session best on screen during play**, not just on
  the results panel. The competition is the fun part, and it should be visible while
  they're playing.

---

## 5. Wiring it up

### The view model

Make one view model called `Reactor` with these properties. The names must match the
script exactly.

**Your UI writes these; the script reads them:**

| Property | Type | Notes |
|---|---|---|
| `powerIndex` | Number | 0–3 for 25/50/75/100% |
| `coolingIndex` | Number | 0–3 for OFF/LOW/HIGH/MAX |
| `routeToShields` | Boolean | false = earn score, true = charge shields |
| `startRun` | Trigger | fire to start or restart |

**The script writes these; bind your artwork to them:**

| Property | Type | What it's for |
|---|---|---|
| `temperature` | Number | 0–100. Core hue, glow, the main gauge |
| `temperatureDrift` | Number | Signed. A rising/falling arrow |
| `dangerZone` | Boolean | Alarm states |
| `heatBonus` | Number | Current output multiplier — show this, it's the reward |
| `coolant` | Number | 0–100 reserve |
| `coolantDrift` | Number | Signed. Refilling or draining |
| `coolantDry` | Boolean | Pumps failing. Make this alarming |
| `coolingCapacity` | Number | 0–1. Permanent debris damage |
| `outputMW` | Number | Current output. Bar, flow speed |
| `score` | Number | The score readout |
| `shield` | Number | 0–100 |
| `shieldRequired` | Number | How much the inbound wave needs |
| `waveInbound` | Boolean | Warning states |
| `waveProximity` | Number | 0–1 across the warning. Countdown ring |
| `damageCount` | Number | Breaches taken |
| `timeLeft` | Number | The clock |
| `running` | Boolean | Swaps menu and play states |
| `lastScore`, `bestScore` | Number | Results and session best |
| `best1`, `best2`, `best3` | Number | The leaderboard |
| `lastRank` | Number | 1–3, or 0 if unplaced |
| `runsPlayed` | Number | Turns taken |
| `breach` | Trigger | Impact — shake, sparks, flash |
| `shieldHeld` | Trigger | Absorbed — a satisfying pulse |
| `meltdown` | Trigger | Loss animation |
| `runEnded` | Trigger | Show the results panel |
| `newRecord` | Trigger | Celebrate |

### The switches

No scripting needed. Each switch position is a shape with a **Listener** that sets
`powerIndex` (or `coolingIndex`) to 0, 1, 2 or 3, and the artwork highlights whichever
position matches. `routeToShields` is a boolean toggle.

Worth noting because you get to skip something awkward: the HTML build recalculates
invisible rectangles inside its drawing code every frame and checks whether your click
landed in one. In Rive, the shape *is* the button.

### The script

Create a new **Node** script, paste in `rive/reactor_sim.luau`, and add it to your
artboard. Select it in the Hierarchy and every balance number appears as an editable
field in the inspector — `heatRateScale`, `coolantRefill`, `heatBonusHot`, `runSeconds`
and the rest. **Tune the game there, not in the code.** That's why they're inputs.

### Layout

Use Rive **Layouts** with constraints. Don't copy the HTML build's approach: it
positions the reactor at fixed pixel offsets, so it clips off the left edge below about
820px wide and collides with the panel divider below about 758px. Since you're
presenting on a laptop, set this up early rather than retrofitting it.

---

## 6. What to build, in priority order

Build in this order so you always have something demoable, and if you run short you
stop at the end of a stage rather than having four half-finished ones.

**Stage 1 — Playable and ugly.** One artboard, the `Reactor` view model, the script
pasted in, three switches as plain rectangles that change colour, meters as plain bars,
score and timer as text. The goal is to feel the rhythm. Everything else is
presentation.

**Stage 2 — Make the meters readable.** The highest-value work on the list, and it's
design work rather than code. In particular:

- The temperature gauge with the red line marked, and an arrow for which way it's
  drifting. This is the main event; make it the biggest thing on screen.
- The coolant reserve right next to it, with its own refill/drain arrow. The player has
  to understand these two are in tension, and putting them side by side does most of
  that teaching for you.
- `heatBonus` shown as a live multiplier ("×1.58"). This is what makes running hot feel
  rewarding rather than just risky, and it's the piece of feedback that will make the
  loop click for a first-time player.
- A marker on the shield bar at `shieldRequired`. In the HTML build the required amount
  is a hidden random number you can only learn by dying.

**Stage 3 — Make it feel good.** What Rive is for. The core glowing and shifting hue
with temperature; the shield bubble thickening as it charges; switch throw animations;
shake and sparks on `breach`; a big `newRecord` celebration; alarms when `dangerZone`
or `coolantDry` go true.

**Stage 4 — Only if there's room.** Sound. A phased tutorial. A third system. Leave all
of it out until 1–3 are solid.

---

## 7. Checking your changes without playing for hours

`rive/reactor_sim.test.luau` runs the **actual script** you paste into Rive against a
stubbed Rive, plays it with a searched grid of strategies, and asserts the design still
holds:

```bash
luau rive/reactor_sim.test.luau
```

It checks that you can't win by parking either switch, that you can't win by touching
nothing, that hiding at low power is bad, that ignoring debris is punished, that the
reward for running hot is real, that the best play stays under one click per second,
and that the leaderboard works. If you change a tunable and a check fails, the output
names the property that no longer holds.

It also prints the top five strategies it found, which is the fastest way to sanity
check a change: if the best strategy suddenly uses the same power setting in both
phases, you've made the power switch decorative again.

You'll need [Luau](https://github.com/luau-lang/luau/releases) — one downloaded file,
no installation.

`tools/balance-sim.js` is the equivalent for the *original HTML* game's numbers, and
needs only Node. It's still useful for understanding the old design, but the Luau
harness is the one that matters now.

---

## 8. The one thing to hold on to

Two of the three things I'd change about the HTML build were about *information*, not
mechanics: the player couldn't see the safe band, the threshold, or how much shield the
incoming wave needed. The new design leans even harder on this, because the whole game
is now a deliberate balancing act between two meters that fight each other. If the
player can't see both meters and which way each is moving, there is no game.

So: build stage 1 fast and badly, then spend real time on stage 2 before you touch
stage 3. Two clear gauges and a live multiplier will do more for your demo than any
amount of glow.
