# sci-fi-reactor-game

SCRAM — a reactor-management arcade game. You run a ship's reactor as hot as you dare,
because a hot core is an efficient core. The only way to shed heat in vacuum is to
radiate it, and the radiators are fragile — so when a debris field comes through you
have to throttle down and fold them away, shedding nothing while the core climbs.

**If you are learning Luau, and then Rive, start at
[`learn/START_HERE.md`](learn/START_HERE.md).** The game is a small script you write
in stages and run in the terminal. The Rive file is that same script with gauges
attached.

The HTML file is an older prototype with extra systems (cooling, shields, stability).
It is not the game you are building.

## What's in here

| Path | What it is |
|---|---|
| `learn/START_HERE.md` | **Start here.** A staged Luau course that builds the game, then hands you to Rive. |
| `learn/0-hello.luau` … `learn/5-the-game.luau` | The stages. Each file runs on its own. |
| `learn/6-rive.md` | How the terminal game maps onto `rive/reactor_sim.luau`. |
| `LEARNING_REVIEW.md` | Design review of the game, and how it plays as a Rive project. |
| `SCHEDULE.md` | Optional later: a three-week calendar. The `learn/` stages are the actual course. |
| `CODE_WALKTHROUGH.md` | Optional later: the Rive script line by line. Read this after stage 6, not instead of `learn/`. |
| `scram-stellar-reactor.html` | The original single-file HTML prototype. A different game (cooling + shields). |
| `MECHANICS_REVIEW.md` | Design and balance review of that HTML prototype, with measured findings. |
| `RIVE_PROTOTYPE_PLAN.md` | Build plan for the Rive game, written for a non-programmer. |
| `rive/reactor_sim.luau` | The game logic as a Rive Node script (Luau), ready to paste into the editor. |
| `rive/reactor_sim.test.luau` | Runs that script headlessly and asserts the loop has not collapsed. |
| `tools/balance-sim.js` | Headless simulator of the original HTML game, for exploring balance changes. |

## Checking the balance

The Rive script's test harness runs the real script against a stubbed Rive, searches a
grid of play strategies, and checks that the game cannot be beaten by parking a switch.
It needs [Luau](https://github.com/luau-lang/luau/releases) (a single downloaded binary,
no install):

```bash
luau rive/reactor_sim.test.luau
```

Every balance constant in the Rive script is a script Input, so tuning happens in the
Rive inspector rather than in code.

The simulator for the *original HTML* build needs only Node, and accepts `key=value`
overrides for any balance constant:

```bash
node tools/balance-sim.js
node tools/balance-sim.js heatCoolBase=1.65 stabThreshold=0
```
