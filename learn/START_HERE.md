# Learning SCRAM by writing it

You asked to use this as a **coding project**: one OOP class a while back,
no deadline, and you want to understand the game before you rebuild it in
Rive. This folder is that project.

The rest of the repo was generated in earlier conversations you have not
read yet. You can ignore it until stage 6. You do not need the HTML file
or the 600-line Rive script to start.

Two files landed from a previous pull request while this course was being
written: `SCHEDULE.md` (a three-week calendar) and `CODE_WALKTHROUGH.md`
(the Rive script line by line). They are optional later reading. Do not
start there — they assume you are rewriting the 600-line file, which is
the opposite of these stages.

---

## What you will have at the end

A small Luau program that *is* the game: power makes heat, a hot core
earns more, radiators shed heat, debris shreds radiators so you fold them.
You will have written it in pieces, run it after every piece, and played
it by feeding it a list of commands.

Then you open `rive/reactor_sim.luau` and recognise the same functions
with extra wiring so Rive can draw gauges. That is the point. Rive is a
skin. The game is the script.

---

## Setup (15 minutes, once)

1. Download the `luau` binary from
   [the Luau releases page](https://github.com/luau-lang/luau/releases).
   Get `luau-macos.zip`, `luau-ubuntu.zip`, or `luau-windows.zip`. Unzip
   it. One file, no installer.
2. In a terminal, from this repo:

```bash
luau learn/0-hello.luau
```

You should see `hello from luau` and `two plus two is 4`. If that works,
you are set. If the command is not found, use the full path to the binary
you unzipped, or add that folder to your PATH.

---

## How this maps to the OOP class

Luau does not have a `class` keyword. Everything you remember still
shows up, just in a more stripped-down form:

| In that class | In this folder |
|---|---|
| A class | A table, plus functions that take `self` |
| `this.temp` | `self.temp` |
| A constructor | A function that returns a table (`newShip()`) |
| A method | `function step(self, dt)` — `self` is the instance |
| Fields / members | Keys on the table: `ship.temp`, `ship.score` |
| Inheritance | We will not use it |

If you remember “an object is data plus the operations on that data,”
you already have the model. We will build one object: the ship.

Luau is a dialect of Lua. Two things that will trip you once:

- Arrays start at **1**, not 0. `POWER_LEVELS[1]` is 25.
- Not-equal is `~=`, not `!=`.

---

## The stages

Do them in order. Each file runs on its own. Do not skip ahead to make
the Rive file work — that is a different skill, and it will make more
sense after 5.

| File | You will be able to |
|---|---|
| [`0-hello.luau`](0-hello.luau) | Run a program, print, write a function |
| [`1-the-ship.luau`](1-the-ship.luau) | Build an object as a table |
| [`2-heat-and-power.luau`](2-heat-and-power.luau) | Step time: power makes the core climb |
| [`3-radiators.luau`](3-radiators.luau) | Shed heat, fold the panels |
| [`4-debris.luau`](4-debris.luau) | Survive a debris field, or lose panel area |
| [`5-the-game.luau`](5-the-game.luau) | Play a whole shift by editing a command list |
| [`6-rive.md`](6-rive.md) | Open the real Rive script and see the same game |

After each file:

```bash
luau learn/2-heat-and-power.luau
```

Read the output. Then do the exercises in the comments at the bottom of
the file *before* opening the next one. The exercises are the actual
learning. If you only run the files, you will have watched a demo.

---

## How to get walked through (this is the AI part)

Keep this chat (or a new Cursor chat with the repo open) and treat it as
office hours, not as an author. The repo already contains working
answers. If you say “write stage 3 for me,” you will skip the part that
makes stage 6 make sense.

Paste something like this when you sit down:

> I am learning Luau from `learn/` in this repo. I have one old OOP
> class. I am on `learn/2-heat-and-power.luau`. Walk me through it like
> office hours. Do not write the next stage. Ask me what I think a
> function does before you explain it. If I paste code, tell me what it
> actually does, then what I probably meant.

When you are stuck on an exercise:

> I am on the second exercise in `learn/3-radiators.luau`. Here is what I
> changed. Here is the output. I expected X. Why is it Y?

When you finish a stage:

> I just finished `learn/4-debris.luau`. Quiz me on it, then tell me
> whether I am ready for 5.

Three rules that keep the AI useful:

1. **One stage at a time.** Do not ask it to explain `rive/reactor_sim.luau`
   until you have run stage 5.
2. **Do not let it replace the exercises.** If it offers a finished file,
   say “give me a hint, not the patch.”
3. **Paste your output.** “It didn’t work” is not enough; the printout is
   the evidence.

---

## What you should not do yet

- Do not open `scram-stellar-reactor.html` as the game you are writing.
  That is an older prototype with extra systems (cooling, shields, core
  stability). Your game is power + fold.
- Do not start in the Rive editor. Stage 6 is the hand-off.
- Do not try to learn JavaScript, the HTML file, and Luau at once.

---

## Time, roughly

No deadline, so this is a feel rather than a schedule. Stages 0–1 are a
single sitting. 2–4 are each a sitting if you do the exercises. Stage 5
is the one you will replay. Stage 6 is a reading day with the Rive file
open beside you.

If you want a number: a few evenings to have a game you wrote, then
however long Rive takes as its own skill.
