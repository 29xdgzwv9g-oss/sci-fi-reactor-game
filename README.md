# sci-fi-reactor-game

SCRAM — a reactor-management arcade game. You run a ship's reactor as hot as you dare,
because a hot core is an efficient core. The only way to shed heat in vacuum is to
radiate it, and the radiators are fragile — so when a debris field comes through you
have to throttle down and fold them away, shedding nothing while the core climbs.

**If you are learning Rive and you are not a programmer, start at
[`LEARNING_REVIEW.md`](LEARNING_REVIEW.md).** It is a review of the game written for
that, and it is the right first page. There are two games in this folder — the HTML
file is the original prototype, and it is not the game you are building in Rive.

## What's in here

| Path | What it is |
|---|---|
| `LEARNING_REVIEW.md` | Review of the game as a Rive learning project, written for a non-programmer. **Start here.** |
| `scram-stellar-reactor.html` | The original single-file HTML prototype. A different game (cooling + shields). Open it once if you are curious, then close it. |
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
