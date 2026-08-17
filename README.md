# sci-fi-reactor-game

SCRAM — a reactor-management arcade game. You run a ship's reactor as hot as you dare,
because a hot core is an efficient core. The only way to shed heat in vacuum is to
radiate it, and the radiators are fragile — so when a debris field comes through you
have to throttle down and fold them away, shedding nothing while the core climbs.

## What's in here

| Path | What it is |
|---|---|
| `scram-stellar-reactor.html` | The original single-file HTML prototype. Open it in a browser to play. |
| `SCHEDULE.md` | **Start here.** A three-week day-by-day plan to build it yourself, including learning Rive and Luau. |
| `RIVE_PROTOTYPE_PLAN.md` | What to build and how to wire it up in Rive. Section 0 is the short version. |
| `CODE_WALKTHROUGH.md` | The reactor script explained line by line, teaching Luau from scratch. |
| `MECHANICS_REVIEW.md` | Design and balance review of the original prototype, with measured findings. |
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
