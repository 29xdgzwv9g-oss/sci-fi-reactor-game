# sci-fi-reactor-game

SCRAM — a 2-minute reactor-management arcade game. You route power for score while
keeping the core in its efficient temperature band and holding off debris waves.

## What's in here

| Path | What it is |
|---|---|
| `scram-stellar-reactor.html` | The original single-file HTML prototype. Open it in a browser to play. |
| `MECHANICS_REVIEW.md` | Design and balance review of that prototype, with measured findings. |
| `RIVE_PROTOTYPE_PLAN.md` | Build plan for remaking it in Rive, written for a non-programmer. |
| `rive/reactor_sim.luau` | The game logic as a Rive Node script (Luau), ready to paste into the editor. |
| `rive/reactor_sim.test.luau` | Runs that script headlessly and asserts the balance still holds. |
| `tools/balance-sim.js` | Headless simulator of the original HTML game, for exploring balance changes. |

## Checking the balance

The Rive script's test harness runs the real script against a stubbed Rive and checks
the game still plays as intended. It needs [Luau](https://github.com/luau-lang/luau/releases)
(a single downloaded binary, no install):

```bash
luau rive/reactor_sim.test.luau
```

The simulator for the original HTML build needs only Node, and accepts `key=value`
overrides for any balance constant:

```bash
node tools/balance-sim.js
node tools/balance-sim.js heatCoolBase=1.65 stabThreshold=0
```
