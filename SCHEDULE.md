# Three-week build schedule

A working plan for building SCRAM in Rive yourself, from a starting point of "beginner at
Rive, beginner at coding", including the time to learn both properly rather than pasting
code you don't understand.

**Fifteen working days, roughly 2–3 hours each.** If you have more time per day you'll
finish early; if you have less, the cut list at the end tells you exactly what to drop and
in what order.

---

## How this is structured

Each week ends with something you could actually show someone. That's deliberate: if
anything goes wrong, you always have a working demo from the previous Friday rather than a
half-finished everything.

| Week | Theme | You end the week with |
|---|---|---|
| 1 | Learn Rive, prove the pipeline, get it playable | An ugly but fully playable game |
| 2 | Learn Luau, write the simulation yourself | The same game, running on *your* code |
| 3 | Legibility, feel, demo prep | Something you're pleased to hand to people |

Two rules that matter more than the schedule itself:

- **Never spend a day on something that looks nice while the game isn't playable.** Beauty
  is week 3. This is the mistake that eats prototypes.
- **When you get stuck for more than 30 minutes, write it down and move on.** Come back
  the next day. Keep a running "stuck list" — most items solve themselves once you've
  learned the next thing.

---

## Day 0 — Setup (30 minutes, do it now)

- Rive account, editor open. Free plan is fine to build on.
- Download the `luau` binary from [the releases page](https://github.com/luau-lang/luau/releases).
  One file, no installer.
- Confirm it works: make `hello.luau` containing `print("hello")` and run `luau hello.luau`.
- Clone this repo so you have `rive/reactor_sim.luau`, `CODE_WALKTHROUGH.md` and the test
  harness locally.
- Run `luau rive/reactor_sim.test.luau`. It should end with "All checks passed." **Now you
  have a way to check your own work later.**
- Start a plain text file called `stuck.txt`. You'll use it.

---

## Week 1 — Learn Rive and get it playable

### Day 1 — Rive fundamentals

No scripting, no game. Just learn the tool.

- Work through Rive's own [beginner's guide to the state machine](https://rive.app/blog/how-state-machines-work-in-rive).
- In the editor: make an artboard, draw a rectangle, animate it on a timeline, make a
  second animation, wire the two together in a state machine with a boolean.
- Add a **Listener** so clicking a shape flips that boolean.

**Done when:** you can click a shape and watch a rectangle animate between two states, and
you understand which panel each of those things lives in.

### Day 2 — Data binding

This is the concept the whole project rests on, so give it a full day.

- Read Rive's [core concepts of data binding](https://rive.app/blog/getting-started-with-data-binding),
  then work through [part 2](https://rive.app/blog/getting-started-with-data-binding-learn-by-doing-pt-ii),
  which is a small game mechanic and closer to what you're doing than any UI example.
- Then, on your own: make a view model with a Number property, bind a rectangle's height to
  it, and make a button that raises the number. Watch the bar grow.

**Done when:** you can add a property to a view model and bind something to it without
looking up how.

### Day 3 — The integration spike

**The most important day in the schedule.** The one genuine unknown is whether you can get
Rive scripting talking to data binding, because it's the newest part and the part you've
never done. Prove it today, on a throwaway file, before any art exists.

1. New file, one artboard.
2. A view model called `Reactor` with one Number property, `temperature`.
3. A **Node** script. Paste in `rive/reactor_sim.luau` and add it to the artboard.
4. One rectangle with its height bound to `temperature`.
5. Press play.

If that rectangle moves on its own, **the hard part is over** and the rest of the project
is that same loop repeated with different names.

If it doesn't: check the spelling of `temperature` in both places, check the script is
actually added to the artboard, and read Rive's
[scripting getting started](https://rive.app/docs/scripting/getting-started) and
[debug panel](https://rive.app/docs/scripting/debugging/debug-panel) pages. If it's still
dead by end of day, ask on the Rive community forum tonight — you have two and a half
weeks of slack, which is exactly why this day is day 3 and not day 12.

**Done when:** a bar moves by itself, driven by the script.

### Day 4 — The ten properties

- Create the ten essential properties on the `Reactor` view model (the table in section 0
  of `RIVE_PROTOTYPE_PLAN.md`).
- Four power buttons, each a shape with a Listener that sets `powerIndex` to 0, 1, 2 or 3.
- A fold toggle that flips `radiatorsStowed`.
- Bind `temperature` and `radiatorCapacity` to two plain bars.
- Bind `score`, `timeLeft` and `nextWaveIn` to three text runs.

Grey boxes and default fonts. No styling at all today.

**Done when:** clicking the power buttons visibly changes how fast the temperature bar
moves.

### Day 5 — Playable, and the panels move

- Use `deployment` (0 to 1) to drive a simple panel animation — two shapes rotating or
  sliding. This is your hero animation later; today just make it move.
- Bind `running` so the play screen and a results screen swap over.
- A restart button that fires `startRun`.
- **Play it twenty times.** Write down what confuses you. That list is your week 3 plan.

**Milestone 1:** an ugly, complete, playable game. Restart works. If everything after this
point fell through, you could still demo this.

---

## Week 2 — Learn Luau and write the simulation yourself

The goal this week is that the code running your game is code you wrote and understand. Set
your Rive file aside for a few days; this is terminal work.

### Day 6 — Luau from scratch

- Read [the introduction to Luau](https://luau.org/getting-started/) — it's short.
- Then work through the language sections of Roblox's
  [Luau documentation](https://create.roblox.com/docs/luau): variables, data types, tables,
  control structures, functions. Skip anything about Roblox game objects.
- Type out every example yourself and run it with `luau`. Do not copy-paste. The typing is
  the learning.

**Done when:** from an empty file you can write a function that takes a number, decides
something with `if`, loops over a table, and prints the result.

### Day 7 — Read the reactor script properly

- Work through `CODE_WALKTHROUGH.md` with `rive/reactor_sim.luau` open beside it.
- Do all six exercises in Part 5. Predict out loud before each one, then run it.

**Done when:** you can explain, without notes, why `advance` uses an accumulator and what
`rejectionExponent` does to the game.

### Days 8–10 — Write your own version

Rename the existing file to `reactor_sim.reference.luau`, open an empty `reactor_sim.luau`,
and build it in six stages. Run `luau rive/reactor_sim.luau` after every stage — even if it
only prints something, running it constantly is how you catch mistakes while they're still
small.

**Day 8 — the core.** The factory, `init`, `advance`, and a `stepOnce` that only handles
temperature: read `powerIndex`, work out heat in and heat out, move `temp`, publish it. This
is the whole game in about 80 lines and it's the part worth writing most carefully.

**Day 9 — radiators and scoring.** `deployment` moving over time, the folded/deployed
interpolation, `efficiencyFor`, output, and `score`. Then the shift clock and the run
lifecycle: `startRun`, `endRun`, `running`, `timeLeft`.

**Day 10 — debris and the leaderboard.** The random number generator, `scheduleWave`,
`resolveWave`, radiator damage. Then `recordScore` and the top-three board.

Then run the acceptance test:

```bash
luau rive/reactor_sim.test.luau
```

It plays *your* script and checks the game still works: that you can't win by leaving the
power dial alone, that ignoring debris is punished, that hiding at low power is poor, that
the equilibrium table looks right. When it says "All checks passed", your version is
correct — not merely running, but actually balanced the same way.

If a check fails, the output names the property that broke, which is usually enough to find
it. Only reach for the reference file after you've been stuck a while; twenty minutes stuck
and then solving it beats five clean copies.

**Milestone 2:** the same game, running on code you wrote and can change.

---

## Week 3 — Make it readable, then make it feel good

### Day 11 — The three readings

This is the highest-value day in the project and it's design work, not code. A player needs
three things at a glance:

- **Core temperature**, with the limit marked and an arrow showing which way it's drifting
  (`temperatureDrift`). Make this the biggest thing on screen.
- **The countdown to the next debris field** (`nextWaveIn`). This is what turns the game
  from a reaction test into a plan. Impossible to miss.
- **Whether the panels are still out when a field is close.** Add the `exposed` boolean and
  put a large unmissable warning on it. This one property prevents nearly every unfair
  death.

Add `efficiency` as a live multiplier too ("×1.58"). It's what makes running hot feel
*rewarding* rather than merely risky, and it's the piece that makes the loop click for a
first-time player.

### Day 12 — The panels are the hero

The radiators folding and unfolding is the most physical, readable thing in the game and it
happens five times a run. Spend a day on it: real panel geometry driven off `deployment`,
heat shimmer driven off `shedding`, the core changing hue with `temperature`.

### Day 13 — Impact and reward

Add the trigger animations: `radiatorHit` (shake, sparks, a tear in the panel),
`wavePassed` (a clean satisfying pulse), `waveWarning` (klaxon), `meltdown` (loss),
`dangerZone` (alarm state).

### Day 14 — Demo preparation

- Wire the leaderboard: `best1`, `best2`, `best3`, and a big celebration on `newRecord`.
  This is what makes a queue of people competitive, so don't skip it.
- Show the session best **during play**, not just on the results screen.
- Check restart is instant and lands straight back in a shift.
- Make the controls big — people will reach across a screen that isn't theirs.
- Set up how you'll present: Rive's **Presentation Mode** works on any plan and is the
  right choice for showing it in person. (Shareable embed links need a paid plan, so if you
  want to send links, sort that out today rather than on the morning.)
- Try `runSeconds` at 60 as well as 75. Shorter shifts mean more turns.

### Day 15 — Playtest and tune

- Get three people who've never seen it to play, and **say nothing while they do**. Write
  down every moment of confusion.
- Fix only what confused them. Resist adding anything new.
- Tune from the inspector, not the code: `thermalRate` for tempo, `runSeconds` for length,
  `radiatorLossPerHit` for how punishing debris is. After any change, re-run
  `luau rive/reactor_sim.test.luau` to check you haven't broken the balance.
- Leave the last hour completely empty. Something will need it.

**Milestone 3:** demo-ready.

---

## Go / no-go checkpoints

Three moments to be honest with yourself. Each has a fallback, and taking a fallback early
is much better than discovering the problem in week 3.

| When | The question | If no |
|---|---|---|
| End of day 3 | Does a bar move on its own, driven by the script? | Stop and solve only this. Ask the Rive forum. Nothing else matters yet. |
| End of day 5 | Is it playable end to end, however ugly? | Cut week 2 entirely — keep the reference script and spend weeks 2 and 3 on the Rive side. You still get a good demo. |
| End of day 10 | Does your own script pass the test harness? | Ship the reference script for the demo and keep learning afterwards with no deadline on it. |

---

## If you fall behind, cut in this order

1. **The `newRecord` celebration and leaderboard visuals** — keep the score text.
2. **Trigger animations** (shake, sparks, klaxon) — the game plays fine without them.
3. **The panel animation** — a simple two-state "out / folded" swap works.
4. **Writing your own script** — use the reference. This costs you learning, not the demo.
5. **The results screen** — show the score in place and restart with a key.

Do **not** cut: the temperature gauge, the debris countdown, the `exposed` warning, or
instant restart. Those four are the difference between a game and a toy.

---

## Risks, honestly

**Rive scripting doesn't cooperate.** The real unknown, which is why it's day 3. Two and a
half weeks of slack behind it.

**You get absorbed in the art.** The most likely way this goes wrong, and it won't feel
like a mistake at the time. The stage order is the defence: nothing that only looks nice
happens before day 11.

**Learning Luau takes longer than three days.** Quite possible, and it's fine — that's what
checkpoint 3 is for. The reference script exists precisely so that learning to code and
having a demo aren't the same deadline.

**You want to add a third system back.** You will. Don't. The design has been through three
versions and every one got *smaller*; that's not an accident. Write the idea down for after
the demo.

**The safety net you might forget:** `scram-stellar-reactor.html` already works in a
browser. If Rive fights you the whole way, you can still run your demo. The Rive build is
an upgrade, not a do-or-die, and knowing that should take the pressure off.
