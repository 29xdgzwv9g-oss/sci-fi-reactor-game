# Building the prototype in Rive

A build plan for getting a playable, demoable version of SCRAM out of Rive without
needing to learn to program. Read this instead of section 5 of `MECHANICS_REVIEW.md`,
which was written on the assumption that an engineer would build the game logic in
TypeScript. That advice does not apply to you.

Everything here is checked against the current Rive docs, and the script in
`rive/reactor_sim.luau` has been run and tested — it is not untested sample code.

---

## 1. The good news

Rive Scripting is generally available and runs on **Luau** (Roblox's typed dialect of
Lua). You don't need a host app, a web project, or a build step. Complete games have
been shipped entirely inside Rive with it — Rive publishes
[Snake](https://rive.app/community/files/25748-48110-snake-game/),
[Slot Machine](https://rive.app/community/files/25759-slot-machine-game-with-scripting/)
and [Plinko](https://rive.app/marketplace/25772-blinko-scripted-game/) as complete
examples you can open and pick apart. Your game is *less* mechanically demanding than
Snake: nothing moves, nothing collides. It's four meters and three switches.

Three things in particular work in your favour:

- **The visuals need no code.** Gauges, the core, the shield bubble, switch states,
  text readouts — all of that is ordinary Rive artwork driven by data binding. Only
  the simulation needs a script.
- **The Rive editor has a built-in [AI Agent](https://rive.app/docs/editor/ai-agent)**
  that writes and edits scripts. You're not on your own with Luau.
- **Rive's docs already solve the timing bug in your HTML build.** Their
  [Fixed-Step Advance](https://rive.app/docs/scripting/protocols/node-scripts) pattern
  is exactly the fix, and `rive/reactor_sim.luau` already uses it.

---

## 2. What to cut, and why it makes the game better

Your HTML build has three systems: Temperature, Core Stability, and Shields. **Cut
Core Stability.** This is not just to save work — I measured it, and the two-system
version has *more* skill depth than the three-system one.

There is one catch that matters, and it's the kind of thing that's easy to get wrong.
In the current build, Core Stability is the **only** thing stopping you from setting
power to 100% and never touching the controls again. If you simply delete it, "hold
100% forever" scores 69,258 with zero deaths and the game is over as a design.

So Stability's job has to be given to something else. The fix is one number:
**make maximum cooling slightly weaker than maximum heat generation.** In the script
that's `heatCoolBase = 1.65` against `heatGenBase = 1.85`. Because both the power and
cooling switches are evenly spaced, the leftover heat you can't remove ends up
proportional to the power level:

| Power | Best cooling | Heat still rises at | Meaning |
|---|---|---|---|
| 25% | 25% | 0.63 %/s | very easy to hold |
| 50% | 50% | 1.25 %/s | easy |
| 75% | 75% | 1.88 %/s | the sustainable cruise |
| 100% | 100% | 2.50 %/s | **cannot be held at all** |

That single change does three things at once. Higher power is now genuinely harder to
manage than lower power (which, as the review documents, is *backwards* in the current
build). 100% power becomes a burst you spend rather than a setting you park on. And
the cooling switch finally has a real job.

Measured result of the two-system design, from `rive/reactor_sim.test.luau`:

| How the player plays | Score | Outcome |
|---|---|---|
| Never touches the controls | 7,461 | melts down 40/40 |
| Low power, ignores debris ("turtling") | 25,825 | survives, scores badly |
| Low power + shields | 35,222 | survives |
| Holds the best sustainable power (75%) | 52,834 | survives |
| Bursts to 100% whenever there's thermal headroom | **62,749** | survives |

An 8.4x spread between not playing and playing well, from **two** systems and three
switches. The current three-system HTML build spans 11,281 to 44,923 — a 4x spread —
and its top tier depends on the Stability system, which is the hardest one to explain
and the least visually interesting.

There's also a nice thing that falls out of it, worth knowing because it's the story
you'll tell when demoing: **shields aren't a tax on scoring, they're what permits a
high-power run.** At low power you can ignore debris and just score badly. At 75%
power, ignoring debris melts you down in 30 of 40 runs, because a breach makes the
core run hotter and you can no longer cool it. The two systems interlock instead of
just competing for your attention.

### Also cut, for a first prototype

- **The permanent-damage death spiral.** Keep breaches painful, but the script already
  caps debris strength at what a full shield can absorb and floors the gap between
  waves, so a bad run gets hard without becoming unwinnable. A demo player should
  always feel they can fight back.
- **The 2-minute run length, maybe.** For showing the idea to someone standing next to
  you, 60–75 seconds is plenty and doubles how many times they can try. `runSeconds`
  is an editor field, so try both.
- **The briefing screen wall of text.** If the gauges are legible you won't need it,
  and if you do need it the prototype isn't communicating.

---

## 3. What to build, in priority order

Build it in this order so that you always have something demoable. If you run short,
you stop at the end of whichever stage you reached and still have a working demo,
rather than a half-finished stage of everything.

**Stage 1 — Make it playable, ugly.** One artboard. The `Reactor` view model. The
script pasted in. Three switches as plain rectangles that change colour, four meters
as plain bars, score and timer as text. No polish at all. The goal is that you can
play it and feel the loop. Everything after this is presentation.

**Stage 2 — Make the meters readable.** This is the single highest-value work on the
list and it's design work, not code. The review found that the green temperature
band, the danger threshold, and the required shield level are all invisible in the
HTML build — the player gets a bare number and a colour change. So:

- A temperature gauge with the safe band **painted on it**, plus an arrow showing
  which way the needle is drifting (bind it to `temperatureDrift`).
- A shield bar with a **marker showing how much the incoming wave needs**. The script
  publishes this as `shieldRequired`. In the HTML build the right amount is a hidden
  random number between 26 and 48 that you can only learn by dying; a marker turns the
  game's highest-stakes decision from a guess into a read.
- A countdown ring or bar for the inbound wave, bound to `waveProximity`.

**Stage 3 — Make it feel good.** This is what Rive is actually for, and it's where
your prototype will win or lose an audience. The core glowing and shifting hue with
temperature. The shield bubble thickening as it charges. Switch throw animations.
Screen shake and sparks on a breach (as Rive animations, triggered by the `breach`
trigger — this also sidesteps the frame-rate bug in the HTML version). Alarm states
when temperature goes critical.

**Stage 4 — Only if there's room.** Sound. A tutorial or phased introduction. Core
Stability as a third system. A high-score display. Leave all of it out until stages
1–3 are solid; a beautiful two-system game demos far better than a rough three-system
one.

---

## 4. Wiring it up

### The view model

Make one view model called `Reactor` with these properties. The names must match the
script exactly.

**Your UI writes these; the script reads them:**

| Property | Type | Notes |
|---|---|---|
| `powerIndex` | Number | 0–3 for 25/50/75/100% |
| `coolingIndex` | Number | 0–3 |
| `routeToShields` | Boolean | false = score, true = charge shields |
| `startRun` | Trigger | fire to start or restart |

**The script writes these; bind your artwork to them:**

| Property | Type | What it's for |
|---|---|---|
| `temperature` | Number | 0–120. Core hue, glow, gauge needle |
| `temperatureDrift` | Number | Signed %/sec. The drift arrow |
| `inBand` | Boolean | True while efficient. Green/amber states |
| `shield` | Number | 0–100 |
| `shieldRequired` | Number | 0–100. The marker on the shield bar |
| `score` | Number | The score readout |
| `timeLeft` | Number | The clock |
| `efficiency` | Number | 0–1. Permanent damage |
| `damageCount` | Number | How many breaches taken |
| `outputMW` | Number | 0–1200. Output bar, flow speed |
| `waveInbound` | Boolean | Warning states |
| `waveProximity` | Number | 0–1 across the warning. Countdown ring |
| `running` | Boolean | Swaps between menu and play states |
| `breach` | Trigger | Impact hit — shake, sparks, flash |
| `shieldHeld` | Trigger | Shields absorbed it — a satisfying pulse |
| `meltdown` | Trigger | Loss animation |
| `runEnded` | Trigger | Show the results screen |

### The switches

No scripting. Each switch position is a shape with a **Listener** that sets
`powerIndex` (or `coolingIndex`) to 0, 1, 2 or 3, and the artwork highlights whichever
position matches. `routeToShields` is a boolean toggle.

This is worth pointing out because it's a place where the HTML build does something
awkward that you get to skip entirely: it recalculates invisible rectangles every
single frame inside its drawing code and checks whether your click landed in one.
In Rive, the shape *is* the button.

### The script

Create a new **Node** script, paste in `rive/reactor_sim.luau`, and add it to your
artboard. Then select it in the Hierarchy and you'll see every balance number as an
editable field in the inspector — `heatCoolBase`, `runSeconds`, `strengthMin` and the
rest. **Tune the game there, not in the code.** That's the whole point of exposing
them as inputs.

### Layout

Use Rive **Layouts** with constraints for the two-panel split. Don't copy the HTML
build's approach: it positions the reactor at fixed pixel offsets, so it clips off the
left edge below about 820px wide and collides with the divider below about 758px.
It handles touch input and disables pinch-zoom, so phones were clearly intended, but
on a 390px-wide phone the entire reactor is off-screen. Since you'll likely demo this
on a laptop *and* hand someone a phone, get this right from the start — it's much
harder to retrofit.

---

## 5. Showing it to people

Worth sorting out early, because it affects which Rive plan you need:

- **Presentation Mode** — hit "Present" in the editor for a full-screen interactive
  view. No export, no hosting. This is the best option for demoing live or over a
  call, and it works while you're still building.
- **Community upload** — available on the free plan. Uploading gives you a public
  link you can send.
- **Embed URLs** (hamburger menu → Generate Embed URL) — a hosted link, a bare embed
  link, or an iframe snippet. This is the "send someone a link" option, but it
  **requires a paid plan** (Voyager or Enterprise), and each link is a *snapshot* —
  change the file and you must regenerate it.
- **`.riv` export** — available on the free plan. This is what a developer would need
  later if you take it further.

If your plan is "send a link to people who aren't in the room," check the pricing
before the last day rather than after.

---

## 6. Checking your changes without playing for hours

Two tools in this repo, both of which run from a terminal with one command.

`rive/reactor_sim.test.luau` runs the **actual script** you paste into Rive against a
fake Rive, plays it with several strategies, and asserts that the game still works:

```bash
luau rive/reactor_sim.test.luau
```

It checks that doing nothing fails, that each layer of skill pays off, that 100% power
still can't be held, that higher power is still harder than lower power, and that
charging shields to just-enough still beats over- and under-charging. If you change a
tunable and a check fails, you've broken something — the output tells you which
property no longer holds. (You'll need [Luau](https://github.com/luau-lang/luau/releases)
on your machine; it's a single downloaded file, no installation.)

`tools/balance-sim.js` is the same idea for the *original HTML* game's numbers, and is
useful for exploring a change quickly before committing to it:

```bash
node tools/balance-sim.js heatCoolBase=1.65 stabThreshold=0
```

The two implementations agree within about 2%, which is a good sign that the balance
numbers in this document are real and not an artifact of one buggy simulator.

---

## 7. The one thing to keep hold of

The temptation with three weeks and a design tool this capable is to spend it all on
the reactor looking beautiful. Resist a little. The measurements say the difference
between this being a toy and being a game is almost entirely **whether the player can
see what the machine is about to do to them** — the painted safe band, the drift
arrow, the required-shield marker. That's a few hours of design work that's worth more
than any amount of glow.

Build stage 1 fast and badly, then spend your time on stage 2 before stage 3.
