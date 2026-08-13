--!nonstrict
--
-- Headless test harness for reactor_sim.luau.
--
--   luau rive/reactor_sim.test.luau
--
-- This loads the REAL script that gets pasted into Rive, stubs out the small bit
-- of Rive it touches (a view model with numbers, booleans and triggers), and plays
-- it with scripted strategies. It checks two things:
--
--   1. The script runs at all -- no syntax or runtime errors.
--   2. The balance behaves as intended: doing nothing fails, each layer of skill
--      pays off, and maximum power cannot be held indefinitely.
--
-- Run this after changing any tunable in reactor_sim.luau.

-- ---------------------------------------------------------------------------
-- Minimal fake of the Rive pieces the script uses
-- ---------------------------------------------------------------------------
local function makeProperty(value: any)
	return { value = value, listeners = {} }
end

local function makeTrigger(name: string, log: { [string]: number })
	local trigger = { name = name }
	function trigger.fire()
		log[name] = (log[name] or 0) + 1
	end
	function trigger.addListener(_self: any, anchor: any, callback: any)
		-- addListener(self, callback) -- the two-argument form the script uses.
		trigger.anchor = anchor
		trigger.callback = callback
	end
	return trigger
end

type Harness = {
	numbers: { [string]: any },
	booleans: { [string]: any },
	triggers: { [string]: any },
	fired: { [string]: number },
	context: any,
}

local function makeHarness(): Harness
	local numbers: { [string]: any } = {}
	local booleans: { [string]: any } = {}
	local triggers: { [string]: any } = {}
	local fired: { [string]: number } = {}

	for _, name in
		{
			"powerIndex",
			"coolingIndex",
			"temperature",
			"temperatureDrift",
			"shield",
			"shieldRequired",
			"score",
			"timeLeft",
			"efficiency",
			"damageCount",
			"outputMW",
			"waveProximity",
		}
	do
		numbers[name] = makeProperty(0)
	end
	for _, name in { "routeToShields", "inBand", "waveInbound", "running" } do
		booleans[name] = makeProperty(false)
	end
	for _, name in { "breach", "shieldHeld", "meltdown", "runEnded", "startRun" } do
		triggers[name] = makeTrigger(name, fired)
	end

	local viewModel = {}
	function viewModel.getNumber(_self: any, name: string)
		return numbers[name]
	end
	function viewModel.getBoolean(_self: any, name: string)
		return booleans[name]
	end
	function viewModel.getTrigger(_self: any, name: string)
		return triggers[name]
	end

	local context = {}
	function context.viewModel(_self: any)
		return viewModel
	end

	return {
		numbers = numbers,
		booleans = booleans,
		triggers = triggers,
		fired = fired,
		context = context,
	}
end

-- ---------------------------------------------------------------------------
-- Load the real script
-- ---------------------------------------------------------------------------
local factory = require("./reactor_sim")

local POWER_INDEX = { [25] = 0, [50] = 1, [75] = 2, [100] = 3 }
local COOLING_INDEX = { [25] = 0, [50] = 1, [75] = 2, [100] = 3 }

-- Play one full run under a strategy. The strategy is handed the published meter
-- values -- exactly what a human player can see -- and returns switch positions.
local function playRun(strategy: any, seed: number, overrides: any)
	local harness = makeHarness()
	local node = factory()

	if overrides then
		for key, value in overrides do
			node[key] = value
		end
	end
	node.randomSeed = seed

	node.init(node, harness.context)

	local frame = 1 / 60
	local guard = 0
	local meltdown = false

	while harness.booleans.running.value and guard < 60 * 200 do
		local view = {
			temperature = harness.numbers.temperature.value,
			shield = harness.numbers.shield.value,
			shieldRequired = harness.numbers.shieldRequired.value,
			timeLeft = harness.numbers.timeLeft.value,
			waveInbound = harness.booleans.waveInbound.value,
			damageCount = harness.numbers.damageCount.value,
		}
		local power, cooling, route = strategy(view)
		harness.numbers.powerIndex.value = POWER_INDEX[power]
		harness.numbers.coolingIndex.value = COOLING_INDEX[cooling]
		harness.booleans.routeToShields.value = route

		node.advance(node, frame)
		guard += 1
	end

	if (harness.fired.meltdown or 0) > 0 then
		meltdown = true
	end

	return {
		score = harness.numbers.score.value,
		temperature = harness.numbers.temperature.value,
		breaches = harness.numbers.damageCount.value,
		efficiency = harness.numbers.efficiency.value,
		timeLeft = harness.numbers.timeLeft.value,
		meltdown = meltdown,
		frames = guard,
	}
end

local function average(strategy: any, runs: number, overrides: any)
	local totalScore = 0
	local totalBreaches = 0
	local meltdowns = 0
	for i = 1, runs do
		local result = playRun(strategy, 1000 + i * 7717, overrides)
		totalScore += result.score
		totalBreaches += result.breaches
		if result.meltdown then
			meltdowns += 1
		end
	end
	return {
		score = totalScore / runs,
		breaches = totalBreaches / runs,
		meltdowns = meltdowns,
		runs = runs,
	}
end

-- ---------------------------------------------------------------------------
-- Strategies. Each one only uses information the player can actually see.
-- ---------------------------------------------------------------------------

-- Bang-bang cooling: shove cooling up when hot, down when cold.
local function coolingFor(temperature: number, state: any): number
	if temperature > 68 then
		state.cooling = 100
	elseif temperature < 52 then
		state.cooling = 25
	end
	return state.cooling
end

local function neverTouch()
	return function(_view: any)
		return 50, 50, false
	end
end

local function makeStrategy(pickPower: any, useShields: boolean)
	local state = { cooling = 50 }
	return function(view: any)
		local cooling = coolingFor(view.temperature, state)
		local power = pickPower(view)
		local route = false
		-- Top up shields only when a wave is inbound and we are short of what it
		-- needs. Charging scales with output, so spin up while charging.
		if useShields and view.waveInbound and view.shield < view.shieldRequired + 4 then
			route = true
			power = 100
		end
		return power, cooling, route
	end
end

local function flatPower(level: number)
	return function(_view: any)
		return level
	end
end

local function burstPower(burstBelow: number, cruise: number)
	return function(view: any)
		if view.temperature < burstBelow then
			return 100
		end
		return cruise
	end
end

-- ---------------------------------------------------------------------------
-- Report
-- ---------------------------------------------------------------------------
local failures = 0

local function check(label: string, condition: boolean, detail: string)
	if condition then
		print(string.format("  PASS  %s", label))
	else
		print(string.format("  FAIL  %s -- %s", label, detail))
		failures += 1
	end
end

local function row(label: string, result: any)
	print(
		string.format(
			"  %-38s %8d   meltdowns %2d/%d   breaches %.1f",
			label,
			math.floor(result.score),
			result.meltdowns,
			result.runs,
			result.breaches
		)
	)
end

local RUNS = 40

print("\n=== the script runs ===")
local smoke = playRun(makeStrategy(flatPower(75), true), 12345, nil)
check(
	"a run completes and the clock reaches zero",
	smoke.timeLeft == 0 and not smoke.meltdown,
	string.format("timeLeft=%.2f meltdown=%s", smoke.timeLeft, tostring(smoke.meltdown))
)
check(
	"the run lasted about 120 seconds of fixed steps",
	smoke.frames > 60 * 118 and smoke.frames < 60 * 122,
	string.format("frames=%d", smoke.frames)
)
check("it scored something", smoke.score > 1000, string.format("score=%.0f", smoke.score))

print("\n=== skill ladder (each layer should pay) ===")
local nothing = average(neverTouch(), RUNS, nil)
local turtle = average(makeStrategy(flatPower(50), false), RUNS, nil)
local heatShields = average(makeStrategy(flatPower(50), true), RUNS, nil)
local cruise = average(makeStrategy(flatPower(75), true), RUNS, nil)
local burst = average(makeStrategy(burstPower(70, 75), true), RUNS, nil)

row("never touch the controls", nothing)
row("low power, ignore shields (turtle)", turtle)
row("low power + shields", heatShields)
row("+ hold the best sustainable power", cruise)
row("+ burst to 100% when there is headroom", burst)

check(
	"doing nothing fails",
	nothing.meltdowns >= RUNS * 0.9,
	string.format("meltdowns=%d/%d", nothing.meltdowns, RUNS)
)
-- Turtling at low power without shields should be survivable but poor: it is the
-- safe, boring option, and it should not be competitive.
check(
	"turtling survives but scores badly",
	turtle.meltdowns <= RUNS * 0.2 and turtle.score < cruise.score * 0.6,
	string.format("meltdowns=%d/%d score=%.0f vs cruise %.0f", turtle.meltdowns, RUNS, turtle.score, cruise.score)
)
check(
	"holding a higher sustainable power pays",
	cruise.score > heatShields.score * 1.2,
	string.format("%.0f vs %.0f", cruise.score, heatShields.score)
)
check(
	"bursting beats cruising",
	burst.score > cruise.score * 1.1,
	string.format("%.0f vs %.0f", burst.score, cruise.score)
)
check(
	"skilled play is worth several times unskilled play",
	burst.score > nothing.score * 5,
	string.format("%.0f vs %.0f", burst.score, nothing.score)
)

print("\n=== flat power levels ===")
for _, level in { 25, 50, 75, 100 } do
	row(string.format("hold %d%% for the whole run", level), average(makeStrategy(flatPower(level), true), RUNS, nil))
end

local holdMax = average(makeStrategy(flatPower(100), true), RUNS, nil)
check(
	"100% power cannot be held for a whole run",
	holdMax.meltdowns >= RUNS * 0.9,
	string.format("meltdowns=%d/%d", holdMax.meltdowns, RUNS)
)

print("\n=== thermal drift is harder at every step up in power ===")
local probe = factory()
local previous = -1
local monotonic = true
for _, power in { 25, 50, 75, 100 } do
	local best = math.huge
	local bestCooling = 0
	local anyHoldable = false
	for _, cooling in { 25, 50, 75, 100 } do
		local drift = ((power / 100) * probe.heatGenBase - (cooling / 100) * probe.heatCoolBase)
			* probe.heatRateScale
		if drift <= 0 then
			anyHoldable = true
		end
		if math.abs(drift) < best then
			best = math.abs(drift)
			bestCooling = cooling
		end
	end
	print(
		string.format(
			"  power %3d%%: best cooling %3d%% -> %.2f%%/s%s",
			power,
			bestCooling,
			best,
			if anyHoldable then "" else "   (cannot be held at any cooling setting)"
		)
	)
	if best <= previous then
		monotonic = false
	end
	previous = best
end
check("higher power is always harder to hold", monotonic, "drift ordering is not monotonic")

print("\n=== shields: charging just enough should beat over- and under-charging ===")
local function shieldTargetStrategy(margin: number)
	local state = { cooling = 50 }
	return function(view: any)
		local cooling = coolingFor(view.temperature, state)
		local power = 75
		local route = false
		if view.waveInbound and view.shield < view.shieldRequired + margin then
			route = true
			power = 100
		end
		return power, cooling, route
	end
end

local under = average(shieldTargetStrategy(-30), RUNS, nil)
local justEnough = average(shieldTargetStrategy(4), RUNS, nil)
local over = average(shieldTargetStrategy(60), RUNS, nil)
row("undercharge (30 short)", under)
row("charge to just enough", justEnough)
row("overcharge (60 spare)", over)
check(
	"just enough beats overcharging",
	justEnough.score > over.score,
	string.format("%.0f vs %.0f", justEnough.score, over.score)
)
check(
	"just enough beats undercharging",
	justEnough.score > under.score,
	string.format("%.0f vs %.0f", justEnough.score, under.score)
)

print("\n=== shields are what let you run hot ===")
-- The two systems interlock: at low power you can ignore debris and just score
-- badly, but at high power a breach makes the core impossible to cool, so shields
-- are the thing that permits a high-power run rather than a side tax on it.
local hotNoShields = average(shieldTargetStrategy(-999), RUNS, nil)
row("high power, never charge shields", hotNoShields)
row("high power + shields", cruise)
check(
	"ignoring shields at high power is usually fatal",
	hotNoShields.meltdowns >= RUNS * 0.5,
	string.format("meltdowns=%d/%d", hotNoShields.meltdowns, RUNS)
)
check(
	"shielding at high power beats turtling at low power",
	cruise.score > turtle.score * 1.5,
	string.format("%.0f vs %.0f", cruise.score, turtle.score)
)

print("")
if failures == 0 then
	print("All checks passed.")
else
	print(string.format("%d check(s) FAILED.", failures))
end
