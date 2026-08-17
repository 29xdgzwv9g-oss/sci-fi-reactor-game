# Stage 6 — the same game, talking to Rive

You have a game. `learn/5-the-game.luau` is the whole loop: power, heat,
radiators, debris, score. The Rive file is that loop plus a way to show
it on a ship console.

Open [`rive/reactor_sim.luau`](../rive/reactor_sim.luau) beside this page.
You are not going to rewrite it. You are going to find the functions you
already wrote.

---

## What Rive actually needs

Rive draws. It does not know what a reactor is. The deal is:

- Your artwork has a **view model** — a named bag of numbers, booleans,
  and triggers (`temperature`, `radiatorsStowed`, `startRun`, …).
- Buttons write into that bag (a listener sets `powerIndex` to 2).
- The script reads the bag, steps the world, and writes the new numbers
  back (`temperature = 73.1`).
- Bindings on the artwork make a gauge needle follow `temperature`.

So the extra code in the Rive script, the part that was not in stage 5,
is almost all “talk to the bag.” The physics is the same.

---

## A map, not a tour

Search the Rive file (Ctrl-F / Cmd-F) for each of these. You have already
written them.

| You wrote this in `learn/` | In the Rive script it is called | What changed |
|---|---|---|
| `newShip()` | `startRun` + the factory table at the bottom | Same fields, plus Rive property handles (`pTemperature`, …) |
| `heatIn` | `heatIn` | Identical: `power / 100` |
| `heatOut` | `heatOut` | Identical formula. `self.capacity`, `rejectionAtFull`, `rejectionExponent`, `stowedRejection`, `self.deployment` |
| `efficiency` | `efficiencyFor` | Identical: lerp from `efficiencyCold` to `efficiencyHot` by `temp / tempLimit` |
| `step` | `stepOnce` | Same order: fold, heat, melt, score, debris. `dt` is 1/60 of a second instead of 1 second |
| `resolveWave` | `resolveWave` | Same hit rule. Then it fires a Rive trigger so artwork can spark |
| `apply("fold")` | `wantsStowed` | Reads `radiatorsStowed` from the view model instead of a command string |
| `YOURS` / commands | the player | A listener on a shape writes `powerIndex` |

The numbers match on purpose. `THERMAL_RATE = 10` in stage 2 is
`thermalRate = 10` in the factory. If you retune the learn game and like
the feel, you set the same field in Rive’s inspector — you do not have to
edit the script.

---

## Three things that are new, and why

**1. `init` and `advance`.** Rive calls `init` once when the file opens,
and `advance(seconds)` every frame with however much real time just
passed. That is why the Rive script has a `fixedStep` accumulator: it
chops “this frame lasted 16ms” into 1/60-second bites so the game plays
the same on a 60Hz and a 120Hz screen. Stage 5 just used `dt = 1`. Same
`stepOnce`, smaller slices.

**2. `publish`.** After each slice the script copies `self.temp` onto
`pTemperature.value` (and the rest). Stage 5 copied them onto a
`print`. That is the entire difference between a terminal game and a
Rive game.

**3. Properties you might not have created yet.** Every read and write
is guarded (`if self.pTemperature then`). A half-built Rive file with
only `temperature` wired still runs. That is so day one in the editor
can be one rectangle.

The leaderboard, the session best, `newRecord`, the Park-Miller random
spread on wave timing — those are extras. You can ignore them until the
ship is playable. Waves in stage 4 used a fixed 15-second gap; the Rive
script rolls 13 plus a random 0–5, then floors at 8.

---

## How to go into Rive without getting lost

The build plan is [`RIVE_PROTOTYPE_PLAN.md`](../RIVE_PROTOTYPE_PLAN.md).
Section 0 is the short version: ten view-model properties, then stop.

The first session in Rive is not art. It is the same spike as stage 0
was for Luau:

1. New file, one artboard.
2. A view model called `Reactor` with a Number property `temperature`.
3. A Node script. Paste `rive/reactor_sim.luau` in. Add it to the artboard.
4. One rectangle whose height is bound to `temperature`.
5. Press play.

If that rectangle moves, the pipe works. Everything after that is
repeating those four steps with new names: `score`, `nextWaveIn`,
`deployment`. `deployment` is 0–1; bind it to the panels’ rotation so
a half-fold is visible — debris can hit you mid-fold, and you already
saw that in stage 4 exercise 1.

Bring the same office-hours prompt you have been using, and add:

> I have finished `learn/`. I am in the Rive editor doing the
> temperature-bar spike from section 0 of `RIVE_PROTOTYPE_PLAN.md`.
> Do not write new game logic. Help me wire what I already wrote.

---

## What “done” looks like for the coding project

You can, without looking:

- Draw the settle table from stage 3 on paper (25/50/75/100, which melt).
- Explain why folding at 100% power cooks the core.
- Point at `heatOut` in the Rive file and say what each term is.
- Name the three readings a player needs: temperature (and which way it
  is drifting), the debris countdown, and the “panels still out” light.

After that, Rive is a design tool, and you know what you are binding.
