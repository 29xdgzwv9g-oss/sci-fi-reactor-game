--!nonstrict
--
-- Headless test harness for reactor_sim.luau.
--
--   luau rive/reactor_sim.test.luau
--
-- Loads the REAL script that gets pasted into Rive, stubs the small bit of Rive it
-- touches, and plays it with scripted strategies.
--
-- The checks that matter are the ones that catch a collapsed game loop:
--   * You must not be able to win by parking the cooling switch.
--   * You must not be able to win by parking the power switch.
--   * You must not be able to win by never touching anything.
--   * Sitting at low power must be POOR, not a safe way to ignore debris.
--   * Playing well must beat playing safe by a wide margin.

-- ---------------------------------------------------------------------------
-- Minimal fake of the Rive pieces the script uses
-- ---------------------------------------------------------------------------
local NUMBER_PROPERTIES = {
	"powerIndex", "coolingIndex", "temperature", "temperatureDrift", "heatBonus",
	"coolant", "coolantDrift", "coolingCapacity", "outputMW", "score", "shield",
	"shieldRequired", "waveProximity", "damageCount", "timeLeft", "lastScore",
	"bestScore", "best1", "best2", "best3", "lastRank", "runsPlayed",
}
local BOOLEAN_PROPERTIES = { "routeToShields", "dangerZone", "coolantDry", "waveInbound", "running" }
local TRIGGER_PROPERTIES = { "breach", "shieldHeld", "meltdown", "runEnded", "newRecord", "startRun" }

local function makeHarness()
	local numbers, booleans, triggers, fired = {}, {}, {}, {}
	for _, name in NUMBER_PROPERTIES do
		numbers[name] = { value = 0 }
	end
	for _, name in BOOLEAN_PROPERTIES do
		booleans[name] = { value = false }
	end
	for _, name in TRIGGER_PROPERTIES do
		local trigger = { name = name }
		function trigger.fire()
			fired[name] = (fired[name] or 0) + 1
		end
		function trigger.addListener(_self, anchor, callback)
			trigger.anchor, trigger.callback = anchor, callback
		end
		triggers[name] = trigger
	end

	local viewModel = {}
	function viewModel.getNumber(_self, name)
		return numbers[name]
	end
	function viewModel.getBoolean(_self, name)
		return booleans[name]
	end
	function viewModel.getTrigger(_self, name)
		return triggers[name]
	end

	local context = {}
	function context.viewModel(_self)
		return viewModel
	end

	return { numbers = numbers, booleans = booleans, triggers = triggers, fired = fired, context = context }
end

local factory = require("./reactor_sim")

local POWER_INDEX = { [25] = 0, [50] = 1, [75] = 2, [100] = 3 }
local COOLING_INDEX = { [0] = 0, [33] = 1, [66] = 2, [100] = 3 }

-- Play one full run. The strategy only sees what a human player can see on screen.
local function playRun(strategy, seed)
	local harness = makeHarness()
	local node = factory()
	node.randomSeed = seed
	node.init(node, harness.context)

	local frame = 1 / 60
	local guard, hotFrames = 0, 0
	local powerChanges, coolingChanges = 0, 0
	local lastPower, lastCooling = -1, -1

	while harness.booleans.running.value and guard < 60 * 300 do
		local view = {
			temperature = harness.numbers.temperature.value,
			coolant = harness.numbers.coolant.value,
			coolantDry = harness.booleans.coolantDry.value,
			shield = harness.numbers.shield.value,
			shieldRequired = harness.numbers.shieldRequired.value,
			waveInbound = harness.booleans.waveInbound.value,
			coolingCapacity = harness.numbers.coolingCapacity.value,
			timeLeft = harness.numbers.timeLeft.value,
		}
		local power, cooling, route = strategy(view)
		if power ~= lastPower then
			powerChanges += 1
			lastPower = power
		end
		if cooling ~= lastCooling then
			coolingChanges += 1
			lastCooling = cooling
		end
		harness.numbers.powerIndex.value = POWER_INDEX[power]
		harness.numbers.coolingIndex.value = COOLING_INDEX[cooling]
		harness.booleans.routeToShields.value = route

		node.advance(node, frame)
		if harness.numbers.temperature.value >= 80 then
			hotFrames += 1
		end
		guard += 1
	end

	return {
		score = harness.numbers.score.value,
		breaches = harness.numbers.damageCount.value,
		timeLeft = harness.numbers.timeLeft.value,
		meltdown = (harness.fired.meltdown or 0) > 0,
		frames = guard,
		hotFraction = if guard > 0 then hotFrames / guard else 0,
		powerChanges = powerChanges,
		coolingChanges = coolingChanges,
	}
end

local RUNS = 25

local function average(strategy)
	local score, breaches, melt, hot, pc, cc = 0, 0, 0, 0, 0, 0
	for i = 1, RUNS do
		local r = playRun(strategy, 1000 + i * 7717)
		score += r.score
		breaches += r.breaches
		hot += r.hotFraction
		pc += r.powerChanges
		cc += r.coolingChanges
		if r.meltdown then
			melt += 1
		end
	end
	return {
		score = score / RUNS,
		breaches = breaches / RUNS,
		meltdowns = melt,
		hotFraction = hot / RUNS,
		powerChanges = pc / RUNS,
		coolingChanges = cc / RUNS,
	}
end

-- ---------------------------------------------------------------------------
-- Strategies
-- ---------------------------------------------------------------------------

-- Shared shield behaviour: top up only when a wave is inbound and we are short.
local function withShields(pick, useShields)
	return function(view)
		local power, cooling = pick(view)
		if useShields and view.waveInbound and view.shield < view.shieldRequired + 4 then
			return power, cooling, true
		end
		return power, cooling, false
	end
end

-- Both switches set once and never touched.
local function static(power, cooling)
	return function()
		return power, cooling
	end
end

-- Cooling parked; only power is used to manage temperature.
local function pinnedCooling(cooling, hotAt)
	return function(view)
		if view.temperature > hotAt then
			return 25, cooling
		end
		return 100, cooling
	end
end

-- Power parked; only cooling is used to manage temperature.
local function pinnedPower(power, hotAt)
	return function(view)
		if view.temperature > hotAt then
			return power, 100
		elseif view.temperature > hotAt - 12 then
			return power, 33
		end
		return power, 0
	end
end

-- Play the loop as intended: let the core climb with the pumps off (banking reserve)
-- while cashing in at high power, then spend reserve to pull back from the edge, and
-- never let the reserve run out while the core is hot.
local function ridingTheEdge(target, band, bankPower, dumpPower)
	local pumps = 0
	return function(view)
		-- Hysteresis on the pumps: dump heat near the target, coast below it.
		if view.temperature > target then
			pumps = 100
		elseif view.temperature < target - band then
			pumps = 0
		end

		-- With no reserve the pumps are useless, so the only way down is to stop
		-- making heat.
		local power
		if view.coolant < 12 then
			power = 25
		elseif pumps > 0 then
			power = dumpPower -- ease off while dumping heat
		else
			power = bankPower -- earn while coasting upward and banking reserve
		end
		return power, pumps
	end
end

-- ---------------------------------------------------------------------------
-- Report helpers
-- ---------------------------------------------------------------------------
local failures = 0

local function check(label, condition, detail)
	if condition then
		print(string.format("  PASS  %s", label))
	else
		print(string.format("  FAIL  %s -- %s", label, detail))
		failures += 1
	end
end

local function row(label, r)
	print(
		string.format(
			"  %-38s %8d  melt %2d/%d  breach %.1f  hot %3.0f%%  %.2f clicks/s",
			label, math.floor(r.score), r.meltdowns, RUNS, r.breaches,
			r.hotFraction * 100, (r.powerChanges + r.coolingChanges) / 75
		)
	)
end

print("\n=== the script runs ===")
-- Mechanical checks only. Melting down is a legitimate way for a run to end, so this
-- deliberately does not assert survival -- the averaged results below do that.
local smoke = playRun(withShields(ridingTheEdge(94, 15, 100, 25), true), 12345)
check(
	"a run ends on its own rather than running forever",
	smoke.frames < 60 * 300,
	string.format("the run never terminated (%d frames)", smoke.frames)
)
check(
	"the clock counts down",
	smoke.timeLeft >= 0 and smoke.timeLeft < 75,
	string.format("timeLeft=%.2f", smoke.timeLeft)
)
check("it scores while running", smoke.score > 1000, string.format("score=%.0f", smoke.score))
check(
	"a run that survives to the end stops exactly at zero",
	smoke.meltdown or smoke.timeLeft == 0,
	string.format("ended with timeLeft=%.2f and no meltdown", smoke.timeLeft)
)

-- ---------------------------------------------------------------------------
-- Find the best actively-played strategy to measure everything else against.
-- Search a grid of sensible human policies so the test is not hardcoding an
-- assumption about how the game is best played.
local best, bestTarget, bestBand, bestBank, bestDump = nil, 0, 0, 0, 0
local policyResults = {}
for _, target in { 80, 88, 94 } do
	for _, band in { 15, 25, 35 } do
		for _, bank in { 50, 75, 100 } do
			for _, dump in { 25, 50 } do
				local r = average(withShields(ridingTheEdge(target, band, bank, dump), true))
				if r.meltdowns <= RUNS * 0.1 then
					table.insert(policyResults, {
						score = r.score, target = target, band = band, bank = bank, dump = dump,
					})
				end
				if best == nil or (r.score > best.score and r.meltdowns <= RUNS * 0.1) then
					best, bestTarget, bestBand, bestBank, bestDump = r, target, band, bank, dump
				end
			end
		end
	end
end
local BEST = function()
	return ridingTheEdge(bestTarget, bestBand, bestBank, bestDump)
end
table.sort(policyResults, function(a, b)
	return a.score > b.score
end)
print("  top surviving policies found by search:")
for i = 1, math.min(5, #policyResults) do
	local e = policyResults[i]
	print(string.format(
		"    %d. hold %d, band %d, power %d%% banking / %d%% dumping -> %d",
		i, e.target, e.band, e.bank, e.dump, math.floor(e.score)
	))
end
print(string.format(
	"  best human policy found: hold the core at %d with a %d-point band,\n  power %d%% while banking reserve, %d%% while dumping heat",
	bestTarget, bestBand, bestBank, bestDump
))

print("\n=== OBJECTION 1: can you win by parking the cooling switch? ===")
local bestPinnedCooling, bestPinnedLabel = nil, ""
for _, cooling in { 0, 33, 66, 100 } do
	local candidate = nil
	for _, hotAt in { 60, 75, 85, 92 } do
		local r = average(withShields(pinnedCooling(cooling, hotAt), true))
		if candidate == nil or r.score > candidate.score then
			candidate = r
		end
	end
	row(string.format("cooling parked at %d%%, power only (best)", cooling), candidate)
	if bestPinnedCooling == nil or candidate.score > bestPinnedCooling.score then
		bestPinnedCooling, bestPinnedLabel = candidate, tostring(cooling)
	end
end
row("using both switches (best policy found)", best)
check(
	"using both switches clearly beats any parked cooling setting",
	best.score > bestPinnedCooling.score * 1.25,
	string.format("both=%.0f vs parked-at-%s=%.0f (needs +25%%)", best.score, bestPinnedLabel, bestPinnedCooling.score)
)

print("\n=== OBJECTION 1b: can you win by parking the power switch? ===")
local bestPinnedPower = nil
for _, power in { 25, 50, 75, 100 } do
	local candidate = nil
	for _, hotAt in { 75, 85, 92 } do
		local r = average(withShields(pinnedPower(power, hotAt), true))
		if candidate == nil or r.score > candidate.score then
			candidate = r
		end
	end
	row(string.format("power parked at %d%%, cooling only (best)", power), candidate)
	if bestPinnedPower == nil or candidate.score > bestPinnedPower.score then
		bestPinnedPower = candidate
	end
end
check(
	"using both switches beats any parked power setting",
	best.score > bestPinnedPower.score * 1.1,
	string.format("both=%.0f vs best parked power=%.0f", best.score, bestPinnedPower.score)
)

print("\n=== can you win by never touching anything? ===")
local bestStatic = nil
for _, power in { 25, 50, 75, 100 } do
	for _, cooling in { 0, 33, 66, 100 } do
		local r = average(withShields(static(power, cooling), true))
		if bestStatic == nil or r.score > bestStatic.score then
			bestStatic = r
			bestStatic.label = string.format("power %d%% / cooling %d%%", power, cooling)
		end
	end
end
row("best of all 16 set-and-forget combinations", bestStatic)
print(string.format("    (that was %s)", bestStatic.label))
check(
	"active play beats every set-and-forget combination by a wide margin",
	best.score > bestStatic.score * 1.5,
	string.format("both=%.0f vs best static=%.0f", best.score, bestStatic.score)
)

-- ---------------------------------------------------------------------------
print("\n=== OBJECTION 2: is low power a safe way to ignore debris? ===")
print("  (low power should be POOR rather than SAFE: a cold core barely earns)")
local lowIgnore = average(withShields(pinnedPower(25, 85), false))
local lowBlock = average(withShields(pinnedPower(25, 85), true))
row("power 25%, ignore debris", lowIgnore)
row("power 25%, block debris", lowBlock)
row("playing properly", best)
check(
	"hiding at low power scores far worse than playing",
	lowIgnore.score < best.score * 0.45,
	string.format("low=%.0f vs best=%.0f", lowIgnore.score, best.score)
)
check(
	"low power is not a safe haven -- it melts down too",
	lowIgnore.meltdowns >= RUNS * 0.5,
	string.format("meltdowns=%d/%d", lowIgnore.meltdowns, RUNS)
)

local ignoreDebris = average(withShields(BEST(), false))
row("playing properly but ignoring debris", ignoreDebris)
check(
	"ignoring debris while playing properly is punished",
	ignoreDebris.score < best.score * 0.8,
	string.format("%.0f vs %.0f", ignoreDebris.score, best.score)
)

-- ---------------------------------------------------------------------------
print("\n=== why neither switch can be parked ===")
local probe = factory()
local function heatDrift(p, c)
	return ((p / 100) * probe.heatGenBase - (c / 100) * probe.heatCoolBase) * probe.heatRateScale
end
local function coolantDrift(c)
	if c <= 0 then
		return probe.coolantRefill
	end
	return -probe.coolantDrainAtMax * (c / 100)
end

print("  pump setting -> reserve change, and the highest power it can hold:")
for _, cooling in { 0, 33, 66, 100 } do
	local ceiling = "nothing"
	for _, power in { 25, 50, 75, 100 } do
		if heatDrift(power, cooling) <= 0 then
			ceiling = string.format("%d%% power", power)
		end
	end
	print(
		string.format(
			"    cooling %3d%%: reserve %+.1f/s, holds %-12s %s",
			cooling,
			coolantDrift(cooling),
			ceiling,
			if coolantDrift(cooling) < 0 then "<- only while reserve lasts" else ""
		)
	)
end

check(
	"the only reserve-positive pump setting cannot hold any power level",
	coolantDrift(0) > 0 and heatDrift(25, 0) > 0,
	"the reserve refills at a setting that also holds the core, so cooling can be parked"
)
check(
	"every pump setting that removes heat costs reserve",
	coolantDrift(33) < 0 and coolantDrift(66) < 0 and coolantDrift(100) < 0,
	"some heat-removing pump setting is free"
)
check(
	"the pump settings that hold high power all drain the reserve",
	coolantDrift(66) < 0 and coolantDrift(100) < 0,
	"a reserve-positive pump setting holds high power"
)
check(
	"heat always rises with the pumps off",
	heatDrift(25, 0) > 0,
	"pumps off is a free ride"
)

print("\n  heat drift by power and pump setting (points/sec, undamaged):")
local header = "            "
for _, c in { 0, 33, 66, 100 } do
	header ..= string.format("%10s", "pump " .. c)
end
print(header)
for _, p in { 25, 50, 75, 100 } do
	local line = string.format("    power %3d%%", p)
	for _, c in { 0, 33, 66, 100 } do
		line ..= string.format("%+10.2f", heatDrift(p, c))
	end
	print(line)
end

print("\n  what heat is worth (output multiplier):")
for _, heat in { 0, 25, 50, 75, 90, 100 } do
	local bonus = probe.heatBonusCold + (probe.heatBonusHot - probe.heatBonusCold) * (heat / probe.meltdownAt)
	print(string.format("    core at %3d: x%.2f output", heat, bonus))
end

-- ---------------------------------------------------------------------------
print("\n=== how close to the line should you run? ===")
print("  (a demo wants a visible reward for nerve and a real penalty for greed)")
for _, target in { 70, 78, 85, 90, 94 } do
	row(
		string.format("hold the core at %d", target),
		average(withShields(ridingTheEdge(target, bestBand, bestBank, bestDump), true))
	)
end
check(
	"the best play survives almost every run",
	best.meltdowns <= RUNS * 0.1,
	string.format("meltdowns=%d/%d", best.meltdowns, RUNS)
)
check(
	"the best play spends real time in the danger zone",
	best.hotFraction > 0.2,
	string.format("hot %.0f%% of the run", best.hotFraction * 100)
)
check(
	"the power switch does a different job from the pumps",
	bestBank ~= bestDump,
	string.format("best policy uses power %d%% in both phases, so power is decorative", bestBank)
)
check(
	"both switches get used regularly",
	best.powerChanges > 8 and best.coolingChanges > 8,
	string.format("power moves %.0f, cooling moves %.0f per run", best.powerChanges, best.coolingChanges)
)
-- A first-time player at a demo cannot sustain rapid-fire switching, so the best
-- play must not require it.
local clicksPerSecond = (best.powerChanges + best.coolingChanges) / 75
check(
	"the best play is a rhythm, not a mash (under 1 click/sec)",
	clicksPerSecond < 1.0,
	string.format("%.2f clicks/sec", clicksPerSecond)
)

-- ---------------------------------------------------------------------------
print("\n=== debris damage lowers your ceiling ===")
print("  breaches -> cooling capacity -> highest power the pumps can still hold:")
for breaches = 0, 8, 2 do
	local health = math.max(probe.coolingCapacityFloor, 1 - breaches * probe.coolingLossPerBreach)
	local ceiling = "nothing"
	for _, p in { 25, 50, 75, 100 } do
		if (p / 100) * probe.heatGenBase - probe.heatCoolBase * health <= 0 then
			ceiling = string.format("%d%% power", p)
		end
	end
	print(string.format("    %d breaches: pumps at %3.0f%% capacity -> holds %s", breaches, health * 100, ceiling))
end
local floorHealth = probe.coolingCapacityFloor
check(
	"even fully damaged, the lowest power is still survivable",
	(25 / 100) * probe.heatGenBase - probe.heatCoolBase * floorHealth <= 0,
	"a fully damaged reactor cannot be saved at any power"
)

-- ---------------------------------------------------------------------------
print("\n=== the session leaderboard works ===")
local harness = makeHarness()
local node = factory()
node.randomSeed = 4242
node.init(node, harness.context)

local function playThrough(strategy)
	while harness.booleans.running.value do
		local view = {
			temperature = harness.numbers.temperature.value,
			coolant = harness.numbers.coolant.value,
			coolantDry = harness.booleans.coolantDry.value,
			shield = harness.numbers.shield.value,
			shieldRequired = harness.numbers.shieldRequired.value,
			waveInbound = harness.booleans.waveInbound.value,
		}
		local power, cooling, route = strategy(view)
		harness.numbers.powerIndex.value = POWER_INDEX[power]
		harness.numbers.coolingIndex.value = COOLING_INDEX[cooling]
		harness.booleans.routeToShields.value = route
		node.advance(node, 1 / 60)
	end
end

local function restart()
	harness.triggers.startRun.callback(harness.triggers.startRun.anchor)
	-- startRun flips the internal flag; one advance republishes it to the view model.
	node.advance(node, 1 / 60)
end

playThrough(withShields(static(25, 33), false))
local afterFirst = harness.numbers.best1.value
restart()
playThrough(withShields(pinnedCooling(33, 85), true))
restart()
playThrough(withShields(BEST(), true))
local recordsFired = harness.fired.newRecord or 0
restart()
playThrough(withShields(static(25, 33), false))

print(string.format("  after 4 runs: best1=%d best2=%d best3=%d",
	harness.numbers.best1.value, harness.numbers.best2.value, harness.numbers.best3.value))
print(string.format("  runs played=%d, last score=%d, last rank=%d",
	harness.numbers.runsPlayed.value, harness.numbers.lastScore.value, harness.numbers.lastRank.value))

check("restarting with the startRun trigger works", harness.numbers.runsPlayed.value == 4,
	string.format("runsPlayed=%d", harness.numbers.runsPlayed.value))
check(
	"the leaderboard keeps the top three in order",
	harness.numbers.best1.value >= harness.numbers.best2.value
		and harness.numbers.best2.value >= harness.numbers.best3.value
		and harness.numbers.best3.value > 0,
	string.format("%d/%d/%d", harness.numbers.best1.value, harness.numbers.best2.value, harness.numbers.best3.value)
)
check("a better run takes over the top score", harness.numbers.best1.value > afterFirst,
	string.format("best1=%d, after first run was %d", harness.numbers.best1.value, afterFirst))
check("beating the session best fires newRecord", recordsFired > 0, "newRecord never fired")

print("")
if failures == 0 then
	print("All checks passed.")
else
	print(string.format("%d check(s) FAILED.", failures))
end
