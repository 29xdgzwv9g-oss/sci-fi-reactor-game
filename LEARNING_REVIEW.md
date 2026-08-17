# Review of SCRAM — for learning Rive

You asked for a review of the game as a learning project: you want to
build it in Rive, and you are not a programmer. This is written for that,
not as an engineering teardown. The numbers in
[`MECHANICS_REVIEW.md`](MECHANICS_REVIEW.md) still stand if you ever want
them; you do not need them to start.

---

## Verdict

This is a **good game idea**, and a **good Rive learning project**, as long
as you treat the script as a finished part and spend your time on the
visual side — data binding, listeners, layouts, and the radiator fold.

It is a **bad first programming project**. Do not try to learn Rive and
learn to code on the same deadline. The script in `rive/reactor_sim.luau`
is already written and tested. Paste it in, then learn Rive by making the
ship readable and beautiful.

The original HTML file is useful as a mood board (cyan vector, glowing
core, switch panel). It is **not** the game you are building.

---

## There are two games in this folder

This is the thing that will waste the most time if it is not said plainly.

| | What you can open in a browser | What you are building in Rive |
|---|---|---|
| File | `scram-stellar-reactor.html` | `rive/reactor_sim.luau` + your artwork |
| Controls | Power, Cooling, Score-or-Shields | Power, Fold radiators |
| Threat | Charge shields before debris | Fold the panels before debris |
| Heat | A green band you are told to stay in | Heat is money — run hot on purpose |
| Extra meter | Core Stability | Gone. Folding *is* the defensive move |

The HTML game has three systems and a briefing you have to read. The Rive
game has two controls and four rules that are just how a ship works:
power makes heat, a hot core earns more, radiators shed heat, debris
shreds radiators so you fold them.

If you play the HTML file and then try to rebuild *that* in Rive, you will
be building the harder, worse game. Play it once if you are curious, then
close it. The loop you want is the one in
[`RIVE_PROTOTYPE_PLAN.md`](RIVE_PROTOTYPE_PLAN.md) section 3.

---

## The HTML prototype, as a player

The look is doing a lot of work. Orbitron, cyan on black, a pulsing core,
coolant pipes, a shield ellipse — it already feels like a ship’s console.
That aesthetic is worth keeping.

Underneath, the play is muddy:

- **You cannot see the rules you are judged on.** The briefing mentions a
  green temperature band (48–72) and a stability threshold (55). The
  gauges are just numbers that change colour. A first-time player is
  guessing.
- **Shields are a hidden cliff.** You are told to route power to shields
  when debris comes. You are not told how much is enough. Charging a
  little is *worse* than not charging at all, because you spend scoring
  time and still get hit. That punishes the player who is trying.
- **Three systems on one time scale.** Temperature, stability, and shields
  all wobble every few seconds. It feels like spinning plates, which is
  what the briefing says — but you cannot tell which plate matters.
- **It does not fit a laptop, let alone a phone.** The reactor drawing is
  parked at fixed pixel offsets. Below about 820px wide it falls off the
  left edge. The game already listens for touch, so phones were intended,
  but a 390px screen shows none of the reactor.

None of that is a reason to keep polishing the HTML file. It is a reason
the Rive rebuild dropped cooling, stability, and shields, and started from
radiators instead.

---

## The Rive game, as a player

The radiator loop is the right game. Someone can watch one run over your
shoulder and understand it:

> Panels out, reactor up, core climbing — you are earning. Countdown hits
> ten seconds, throttle back, needle falls. At three seconds you fold.
> Field goes past. Panels out, reactor up again.

That is a complete arcade sentence. The HTML briefing is a paragraph of
exceptions.

A few things the tests have already checked, so you do not have to take
this on faith:

- You cannot win by setting the power dial once and walking away.
- You cannot win by ignoring debris, or by folding and never touching
  power.
- Hiding at 25% survives and earns almost nothing — a valid timid first
  run, not a strategy.
- Running hotter pays smoothly, so nerve is rewarded instead of a cliff.
- Good play is about **one click every second or so**, not mashing. That
  matters if you will hand a laptop to someone in front of other people.

The end-of-shift “leave the panels out and take the hit” beat is real as
*drama* — it is a lovely last ten seconds — but it is not a big score
trick. Do not build the demo around it.

What the player actually needs on screen, in this order:

1. **Core temperature**, with the limit marked and an arrow for which way
   it is drifting. Biggest thing on the board.
2. **Countdown to the next debris field.** This is what turns a reaction
   test into a plan.
3. **A big red light when the field is close and the panels are still
   out.** That is the `exposed` property. It prevents almost every death
   that feels unfair.
4. **The live efficiency multiplier.** It is why running hot feels like
   greed rather than a mistake.

Everything else is garnish.

---

## Is this a good Rive learning project?

**Yes**, because the skills you will actually practise are Rive’s, not a
programmer’s:

| Rive skill | Where it shows up in this game |
|---|---|
| View Models and data binding | Temperature, score, countdown, every meter |
| Listeners on shapes | Four power buttons and a fold toggle |
| Layouts and constraints | Two-panel console that still works on a laptop |
| Binding a number to motion | Radiators folding on `deployment` (0 = folded, 1 = out) |
| Binding a number to style | Core glow and hue from `temperature` |
| Booleans swapping screens | `running` for play vs results |
| Triggers for one-shots | `radiatorHit`, `newRecord`, `meltdown` |

Your game is mechanically simpler than Rive’s own [Snake](https://rive.app/community/files/25748-48110-snake-game/)
example. Nothing moves on its own except numbers. The hard, fun part is
making those numbers *look like a ship*.

### The trap

Rive scripting (Luau) is the newest part of the editor. It is also the
part this project does **not** need you to learn. If you open the script
and start editing it, you have stepped off the Rive-learning path and
onto a programming path. The inspector fields (`thermalRate`,
`runSeconds`, and so on) are the only numbers you should touch, and only
after the game is playable.

A three-week “rewrite the simulation from an empty file” plan exists on
another branch. That is a fine way to learn to code *later*. It is the
wrong way to learn Rive *now*.

---

## What I would do in your first three sessions

Follow the day-one spike in section 0 of the plan. The rest of this is
just that, said in session-sized pieces.

**Session 1 — prove the pipe, throw the file away.** New Rive file. One
artboard. A view model called `Reactor` with a single Number,
`temperature`. A Node script with `rive/reactor_sim.luau` pasted in,
added to the artboard. One rectangle whose height is bound to
`temperature`. Press play.

If that rectangle grows on its own, you are done with the hard part.
If it does not, stop and fix the pipe (spelling of `temperature`, script
actually on the artboard, view model instance bound to the artboard)
before drawing anything nice. This session is supposed to be ugly.

**Session 2 — ugly and playable.** The ten essential properties from the
plan. Four grey power buttons (listeners set `powerIndex` to **0, 1, 2,
3** — not 25, 50, 75, 100). A fold toggle. Two bars. Score, clock, and
countdown as text. Play it. The goal is the rhythm, not the look.

**Session 3 — the fold.** Bind `deployment` to the radiator panels’
rotation (0 → flat against the hull, 1 → fully out). This is the hero
shot of the game. It happens about five times a run. Make it readable
before you make the core glow.

Then stop and play it with someone else watching. Write down what they
cannot see. That list is your next week of Rive work — gauges, the
`exposed` light, the `newRecord` celebration — not more systems.

---

## Things that will trip you up in the editor

These are the mistakes a non-programmer hits on this exact file.

**`powerIndex` is 0, 1, 2, 3.** Those are the four switch positions
(25 / 50 / 75 / 100%). If a listener writes `25` because that is the
label on the button, older versions of the script treated that as “max
power” and every button felt the same. The script now accepts both
styles, but you should still wire 0–3 so it matches the plan.

**Names must match exactly.** `temperature` and `Temperature` are
different properties. The script looks up names as strings; it will not
guess.

**The script does nothing until it is on the artboard, and the artboard
has a view model instance.** Creating the view model in the Data panel is
not enough. Bind an instance of `Reactor` to the artboard, then add the
script.

**A file with a Start button waits; a file without one starts itself.**
That is deliberate. Session 1 has no `startRun` trigger, so the
temperature bar has to move on its own or you would think the spike
failed. Once you add `startRun` (session 2), the script waits for that
button. Bind `running` to swap the play screen and the results screen.

**Restart used to keep the fold toggle.** If someone ended a shift with
the panels folded, the next shift started folding on frame one. The
script now snaps power back to 75% and panels out when `startRun` fires.

**`deployment` is 0 to 1, not an animation you play.** Do not put the
fold on a state-machine transition that plays a 1-second timeline. Bind
the number to rotation (or to a mix) so a half-folded panel is possible
— because the debris can hit you mid-fold, and that is part of the game.

**Make the two controls huge.** People will be reaching across a laptop
that is not theirs. Rive’s listeners are pointer-based. Tiny switches
will dominate your first playtest notes.

---

## What I would not do

- Rebuild cooling, core stability, or the Score/Shields divert. They are
  why the HTML game needs a briefing.
- Draw a beautiful core before the temperature bar moves by itself.
- Add sound, a tutorial, or a third system until the three readings
  above are impossible to miss.
- Rewrite the Luau. Tune `thermalRate` and `runSeconds` in the inspector
  if the tempo feels wrong; leave the rest.
- Use the HTML file as a layout reference. Its coordinates do not scale.
  Use Rive Layouts.

---

## If you only take three things

1. **Build the Rive game, not the HTML game.** Two controls, radiators,
   heat is money.
2. **Session 1 is a moving grey bar.** If you skip that spike, you will
   spend a week on art you cannot hook up.
3. **The player needs temperature, the countdown, and the “panels still
   out” light.** That is the whole information design. Rive is unusually
   good at those three things.
