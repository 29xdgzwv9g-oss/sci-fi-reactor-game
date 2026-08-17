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
--   * You must not be able to win by setting the power dial once and leaving it.
--   * You must not be able to win by ignoring the debris schedule.
--   * You must not be able to win by hiding at low power.
--   * Both controls must earn their place.
--   * The best play must be a rhythm a first-time player can physically keep up with.

local NUMBER_PROPERTIES = {
	"powerIndex", "temperature", "temperatureDrift", "efficiency", "headroom",
	"radiatorCapacity", "deployment", "shedding", "outputMW", "score", "nextWaveIn",
	"waveProximity", "damageCount", "timeLeft", "lastScore", "bestScore", "best1",
	"best2", "best3", "lastRank", "runsPlayed",
}
local BOOLEAN_PROPERTIES = { "radiatorsStowed", "dangerZone", "stowed", "waveImminent", "exposed", "running" }
local TRIGGER_PROPERTIES = {
	"radiatorHit", "meltdown", "runEnded", "newRecord", "waveWarning", "wavePassed", "startRun",
}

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

-- Fire the Start button the way a Rive listener would. Files that include
-- startRun no longer auto-begin, so every harness that has the trigger must
-- do this after init. startRun itself publishes, so the next frame of the
-- play loop can set the controls before any physics runs.
local function pressStart(harness)
	local start = harness.triggers.startRun
	if start and start.callback then
		start.callback(start.anchor)
	end
end

-- Play one full shift. The strategy only sees what a human player can see on screen.
local function playRun(strategy, seed)
	local harness = makeHarness()
	local node = factory()
	node.randomSeed = seed
	node.init(node, harness.context)
	pressStart(harness)

	local frames, hotFrames, moves = 0, 0, 0
	local lastPower, lastStow = -1, nil

	while harness.booleans.running.value and frames < 60 * 300 do
		local view = {
			temperature = harness.numbers.temperature.value,
			temperatureDrift = harness.numbers.temperatureDrift.value,
			radiatorCapacity = harness.numbers.radiatorCapacity.value,
			deployment = harness.numbers.deployment.value,
			nextWaveIn = harness.numbers.nextWaveIn.value,
			waveImminent = harness.booleans.waveImminent.value,
			exposed = harness.booleans.exposed.value,
			damageCount = harness.numbers.damageCount.value,
			timeLeft = harness.numbers.timeLeft.value,
		}
		local power, stow = strategy(view)
		if power ~= lastPower then
			moves += 1
			lastPower = power
		end
		if stow ~= lastStow then
			moves += 1
			lastStow = stow
		end
		harness.numbers.powerIndex.value = POWER_INDEX[power]
		harness.booleans.radiatorsStowed.value = stow

		node.advance(node, 1 / 60)
		if harness.numbers.temperature.value >= 82 then
			hotFrames += 1
		end
		frames += 1
	end

	local seconds = frames / 60
	return {
		score = harness.numbers.score.value,
		hits = harness.numbers.damageCount.value,
		capacity = harness.numbers.radiatorCapacity.value,
		timeLeft = harness.numbers.timeLeft.value,
		meltdown = (harness.fired.meltdown or 0) > 0,
		frames = frames,
		hotFraction = if frames > 0 then hotFrames / frames else 0,
		clicksPerSecond = if seconds > 0 then moves / seconds else 0,
	}
end

local RUNS = 25

local function average(strategy)
	local score, hits, melt, hot, clicks = 0, 0, 0, 0, 0
	for i = 1, RUNS do
		local r = playRun(strategy, 1000 + i * 7717)
		score += r.score
		hits += r.hits
		hot += r.hotFraction
		clicks += r.clicksPerSecond
		if r.meltdown then
			melt += 1
		end
	end
	return {
		score = score / RUNS,
		hits = hits / RUNS,
		meltdowns = melt,
		hotFraction = hot / RUNS,
		clicksPerSecond = clicks / RUNS,
	}
end

-- ---------------------------------------------------------------------------
-- Strategies
-- ---------------------------------------------------------------------------

-- Set the dial once, leave the panels out, never touch anything again.
local function setAndForget(power)
	return function()
		return power, false
	end
end

-- Manage temperature with the power dial, but never fold the panels.
local function neverFold(hotAt)
	local power = 100
	return function(view)
		if view.temperature > hotAt then
			power = 25
		elseif view.temperature < hotAt - 8 then
			power = 100
		end
		return power, false
	end
end

-- Fold for debris but never touch the power dial.
local function foldOnly(power, foldLead)
	return function(view)
		return power, view.nextWaveIn <= foldLead
	end
end

-- Play it properly: run the core hot between fields, and back off and fold in time
-- for each one.
--   cruise    the temperature to hold between debris fields
--   prepAt    how many seconds before a field to start cooling down
--   foldAt    how many seconds before a field to start folding
--   safeTemp  how cool to be before folding
local function anticipate(cruise, prepAt, foldAt, safeTemp)
	-- Hysteresis on the power dial. A bare threshold would flip the switch every
	-- frame, which no human does and which would make the click rate meaningless.
	local cruising = 100
	local preparing = false
	local lastIncoming = math.huge
	return function(view)
		local incoming = view.nextWaveIn
		-- The countdown jumping back up means the field has passed.
		if incoming > lastIncoming then
			preparing = false
		end
		if incoming <= prepAt then
			preparing = true
		end
		lastIncoming = incoming

		local stow = incoming <= foldAt
		local power

		if view.temperature > cruise then
			cruising = 50
		elseif view.temperature < cruise - 7 then
			cruising = 100
		end

		if preparing then
			-- Committed to getting cool and folded, and staying that way until the
			-- field is past. Dithering here would just cook the core.
			power = if view.temperature > safeTemp then 25 else 50
		else
			power = cruising
		end
		return power, stow
	end
end

-- The same, but stop protecting radiators once the shift is nearly over: panels you
-- will never use again are not worth saving.
local function anticipateWithFinalBurn(cruise, prepAt, foldAt, safeTemp, burnFrom)
	local base = anticipate(cruise, prepAt, foldAt, safeTemp)
	return function(view)
		local power, stow = base(view)
		-- Panels you will never need again are not worth folding for, so keep earning
		-- through the last field and eat the damage.
		if view.timeLeft <= burnFrom then
			return power, false
		end
		return power, stow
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
			"  %-42s %8d  melt %2d/%d  hits %.1f  hot %3.0f%%  %.2f clicks/s",
			label, math.floor(r.score), r.meltdowns, RUNS, r.hits,
			r.hotFraction * 100, r.clicksPerSecond
		)
	)
end

print("\n=== the script runs ===")
local smoke = playRun(anticipate(88, 9, 3.2, 70), 12345)
check(
	"a shift ends on its own rather than running forever",
	smoke.frames < 60 * 300,
	string.format("never terminated (%d frames)", smoke.frames)
)
check("the clock counts down", smoke.timeLeft >= 0 and smoke.timeLeft < 75, string.format("timeLeft=%.2f", smoke.timeLeft))
check("it scores while running", smoke.score > 1000, string.format("score=%.0f", smoke.score))

-- ---------------------------------------------------------------------------
-- Search a grid of sensible human policies, so the test is not assuming how the game
-- is best played.
local best, bestLabel = nil, ""
local found = {}
-- safeTemp is fixed: sweeping it changed scores by under half a percent, and the grid
-- is 3x faster without it.
for _, cruise in { 78, 85, 90, 95 } do
	for _, prepAt in { 6, 9, 12 } do
		for _, foldAt in { 2.0, 3.2, 4.5 } do
			for _, safeTemp in { 70 } do
				local r = average(anticipate(cruise, prepAt, foldAt, safeTemp))
				if r.meltdowns <= RUNS * 0.1 then
					table.insert(found, {
						score = r.score, cruise = cruise, prepAt = prepAt,
						foldAt = foldAt, safeTemp = safeTemp,
					})
					if best == nil or r.score > best.score then
						best = r
						bestLabel = string.format(
							"cruise %d, prep %ds out, fold %.1fs out, cool to %d",
							cruise, prepAt, foldAt, safeTemp
						)
						best.cruise, best.prepAt, best.foldAt, best.safeTemp =
							cruise, prepAt, foldAt, safeTemp
					end
				end
			end
		end
	end
end
table.sort(found, function(a, b)
	return a.score > b.score
end)
print(string.format("\n  %d of 36 policies survive; the best five:", #found))
for i = 1, math.min(5, #found) do
	local e = found[i]
	print(string.format(
		"    %d. cruise at %d, start cooling %ds out, fold %.1fs out, cool to %d -> %d",
		i, e.cruise, e.prepAt, e.foldAt, e.safeTemp, math.floor(e.score)
	))
end

local BEST = function()
	return anticipate(best.cruise, best.prepAt, best.foldAt, best.safeTemp)
end

-- ---------------------------------------------------------------------------
print("\n=== can you win by setting the power dial once and leaving it? ===")
local bestStatic = nil
for _, power in { 25, 50, 75, 100 } do
	local r = average(setAndForget(power))
	row(string.format("hold %d%% power, panels always out", power), r)
	if bestStatic == nil or r.score > bestStatic.score then
		bestStatic = r
	end
end
row("playing properly", best)
check(
	"active play beats every set-and-forget setting by a wide margin",
	best.score > bestStatic.score * 1.5,
	string.format("best=%.0f vs best static=%.0f", best.score, bestStatic.score)
)

print("\n=== can you win by ignoring the debris schedule? ===")
local bestNeverFold = nil
for _, hotAt in { 70, 80, 90 } do
	local r = average(neverFold(hotAt))
	row(string.format("manage heat but never fold (back off at %d)", hotAt), r)
	if bestNeverFold == nil or r.score > bestNeverFold.score then
		bestNeverFold = r
	end
end
check(
	"never folding the panels is punished",
	best.score > bestNeverFold.score * 1.4,
	string.format("best=%.0f vs never folding=%.0f", best.score, bestNeverFold.score)
)
check(
	"never folding wrecks the radiators",
	bestNeverFold.hits >= 3,
	string.format("only %.1f hits taken", bestNeverFold.hits)
)

print("\n=== can you win by folding but never touching the power dial? ===")
local bestFoldOnly = nil
for _, power in { 50, 75, 100 } do
	for _, lead in { 3.2, 5 } do
		local r = average(foldOnly(power, lead))
		if bestFoldOnly == nil or r.score > bestFoldOnly.score then
			bestFoldOnly = r
			bestFoldOnly.label = string.format("fold %.1fs out, hold %d%% power", lead, power)
		end
	end
end
row(bestFoldOnly.label .. " (best of these)", bestFoldOnly)
check(
	"folding alone is not enough -- the power dial has to move too",
	best.score > bestFoldOnly.score * 1.25,
	string.format("best=%.0f vs fold-only=%.0f", best.score, bestFoldOnly.score)
)

print("\n=== is hiding at low power a safe way to ignore debris? ===")
local hide = average(setAndForget(25))
row("hold 25% power and ignore everything", hide)
check(
	"hiding at low power scores far worse than playing",
	hide.score < best.score * 0.5,
	string.format("hiding=%.0f vs best=%.0f", hide.score, best.score)
)

-- ---------------------------------------------------------------------------
print("\n=== the physics does the explaining ===")
local probe = factory()
local function equilibrium(power, capacity)
	-- Solve heatIn = heatOut for temperature, with the panels fully out.
	local ratio = (power / 100) / (capacity * probe.rejectionAtFull)
	return probe.tempLimit * (ratio ^ (1 / probe.rejectionExponent))
end

print("  where each power setting settles, as the radiators get shredded:")
local header = "        power"
for _, cap in { 1.0, 0.8, 0.6, 0.45 } do
	header ..= string.format("%14s", string.format("%.0f%% panels", cap * 100))
end
print(header)
for _, power in { 25, 50, 75, 100 } do
	local line = string.format("        %4d%%", power)
	for _, cap in { 1.0, 0.8, 0.6, 0.45 } do
		local t = equilibrium(power, cap)
		line ..= string.format("%14s", if t >= probe.tempLimit then "MELTS" else string.format("%.0f", t))
	end
	print(line)
end

check(
	"full power always outruns the radiators, so it is a burst not a setting",
	equilibrium(100, 1.0) >= probe.tempLimit,
	string.format("full power settles at %.0f", equilibrium(100, 1.0))
)
check(
	"an undamaged ship has a hot but sustainable cruise setting",
	equilibrium(75, 1.0) < probe.tempLimit and equilibrium(75, 1.0) > probe.dangerFrom,
	string.format("75%% settles at %.0f", equilibrium(75, 1.0))
)
check(
	"radiator damage lowers the ceiling",
	equilibrium(75, 0.8) >= probe.tempLimit and equilibrium(50, 1.0) < probe.tempLimit,
	"damage does not meaningfully restrict which settings are usable"
)
check(
	"a shredded ship can still limp along at low power",
	equilibrium(25, probe.radiatorCapacityFloor) < probe.tempLimit,
	"even minimum power is fatal on a fully damaged ship"
)

-- ---------------------------------------------------------------------------
print("\n=== how hot should you cruise? ===")
for _, cruise in { 70, 78, 85, 90, 95 } do
	row(
		string.format("cruise at %d between fields", cruise),
		average(anticipate(cruise, best.prepAt, best.foldAt, best.safeTemp))
	)
end
check(
	"the best play spends real time in the danger zone",
	best.hotFraction > 0.2,
	string.format("hot %.0f%% of the shift", best.hotFraction * 100)
)
-- Running hot has to actually pay, or there is no reason to go near the limit. Note this
-- holds up even without the efficiency curve, because a higher ceiling also lets you hold
-- a higher power setting for longer -- the curve strengthens the incentive rather than
-- creating it.
local coolCruise = average(anticipate(70, best.prepAt, best.foldAt, best.safeTemp))
local hotCruise = average(anticipate(95, best.prepAt, best.foldAt, best.safeTemp))
check(
	"cruising hot is meaningfully better paid than cruising cool",
	hotCruise.score > coolCruise.score * 1.15,
	string.format(
		"hot cruise %.0f vs cool cruise %.0f (only %.0f%% better; needs 15%%)",
		hotCruise.score, coolCruise.score, (hotCruise.score / coolCruise.score - 1) * 100
	)
)
check(
	"the best play is a rhythm, not a mash (under 1 click/sec)",
	best.clicksPerSecond < 1.0,
	string.format("%.2f clicks/sec", best.clicksPerSecond)
)
check(
	"the best play survives almost every shift",
	best.meltdowns <= RUNS * 0.1,
	string.format("meltdowns=%d/%d", best.meltdowns, RUNS)
)

-- ---------------------------------------------------------------------------
print("\n=== burning the radiators at the end should pay off ===")
local plain = average(BEST())
for _, burnFrom in { 0, 5, 10, 15 } do
	local r = average(anticipateWithFinalBurn(best.cruise, best.prepAt, best.foldAt, best.safeTemp, burnFrom))
	row(string.format("stop protecting the panels with %ds left", burnFrom), r)
end
local burn10 = average(anticipateWithFinalBurn(best.cruise, best.prepAt, best.foldAt, best.safeTemp, 10))
print(string.format(
	"  observation: burning the panels for the last 10s is worth %+.1f%% on average.",
	(burn10.score / plain.score - 1) * 100
))
print("  It only pays when a field actually lands in the closing seconds, so it is a nice")
print("  flourish for a player who spots it rather than a strategy the game depends on.")

-- ---------------------------------------------------------------------------
print("\n=== the session leaderboard works ===")
local harness = makeHarness()
local node = factory()
node.randomSeed = 4242
node.init(node, harness.context)
pressStart(harness)

local function playThrough(strategy)
	while harness.booleans.running.value do
		local view = {
			temperature = harness.numbers.temperature.value,
			nextWaveIn = harness.numbers.nextWaveIn.value,
			waveImminent = harness.booleans.waveImminent.value,
			deployment = harness.numbers.deployment.value,
			timeLeft = harness.numbers.timeLeft.value,
		}
		local power, stow = strategy(view)
		harness.numbers.powerIndex.value = POWER_INDEX[power]
		harness.booleans.radiatorsStowed.value = stow
		node.advance(node, 1 / 60)
	end
end

local function restart()
	harness.triggers.startRun.callback(harness.triggers.startRun.anchor)
	-- startRun flips the internal flag; one advance republishes it to the view model.
	node.advance(node, 1 / 60)
end

playThrough(setAndForget(25))
local afterFirst = harness.numbers.best1.value
restart()
playThrough(neverFold(80))
restart()
playThrough(BEST())
local recordsFired = harness.fired.newRecord or 0
restart()
playThrough(setAndForget(25))

print(string.format("  after 4 shifts: best1=%d best2=%d best3=%d",
	harness.numbers.best1.value, harness.numbers.best2.value, harness.numbers.best3.value))
print(string.format("  shifts played=%d, last score=%d, last rank=%d",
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
check("a better shift takes over the top score", harness.numbers.best1.value > afterFirst,
	string.format("best1=%d, after the first shift it was %d", harness.numbers.best1.value, afterFirst))
check("beating the session best fires newRecord", recordsFired > 0, "newRecord never fired")


-- ---------------------------------------------------------------------------
print("\n=== the script works with a MINIMAL view model ===")
print("  (so a first pass only has to wire up the essentials, not every property)")

local MINIMAL_NUMBERS = {
	"powerIndex", "temperature", "score", "timeLeft", "nextWaveIn", "deployment",
	"radiatorCapacity",
}
local MINIMAL_BOOLEANS = { "radiatorsStowed", "running" }
local MINIMAL_TRIGGERS = { "startRun" }

local function makeMinimalHarness()
	local numbers, booleans, triggers, fired = {}, {}, {}, {}
	for _, name in MINIMAL_NUMBERS do
		numbers[name] = { value = 0 }
	end
	for _, name in MINIMAL_BOOLEANS do
		booleans[name] = { value = false }
	end
	for _, name in MINIMAL_TRIGGERS do
		local trigger = { name = name }
		function trigger.fire()
			fired[name] = (fired[name] or 0) + 1
		end
		function trigger.addListener(_self, anchor, callback)
			trigger.anchor, trigger.callback = anchor, callback
		end
		triggers[name] = trigger
	end

	-- Anything the artwork does not use simply is not there, exactly as it would be
	-- in a half-built Rive file.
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

local function playMinimal(strategy, seed)
	local h = makeMinimalHarness()
	local node = factory()
	node.randomSeed = seed
	node.init(node, h.context)
	pressStart(h)
	local frames = 0
	while h.booleans.running.value and frames < 60 * 300 do
		local view = {
			temperature = h.numbers.temperature.value,
			nextWaveIn = h.numbers.nextWaveIn.value,
			deployment = h.numbers.deployment.value,
			timeLeft = h.numbers.timeLeft.value,
			-- Deliberately absent from a minimal file; the strategy must cope.
			waveImminent = false,
			exposed = false,
			radiatorCapacity = h.numbers.radiatorCapacity.value,
			damageCount = 0,
			temperatureDrift = 0,
		}
		local power, stow = strategy(view)
		h.numbers.powerIndex.value = POWER_INDEX[power]
		h.booleans.radiatorsStowed.value = stow
		node.advance(node, 1 / 60)
		frames += 1
	end
	return { score = h.numbers.score.value, frames = frames, timeLeft = h.numbers.timeLeft.value }
end

local minimalRun = playMinimal(BEST(), 12345)
local fullRun = playRun(BEST(), 12345)

print(string.format("  %d properties wired: scored %d", #MINIMAL_NUMBERS + #MINIMAL_BOOLEANS + #MINIMAL_TRIGGERS, math.floor(minimalRun.score)))
print(string.format("  every property wired: scored %d", math.floor(fullRun.score)))

check(
	"a 10-property view model runs without errors",
	minimalRun.frames > 60,
	string.format("only advanced %d frames", minimalRun.frames)
)
check(
	"the game plays identically with the optional properties missing",
	math.abs(minimalRun.score - fullRun.score) < 1,
	string.format("minimal=%.0f full=%.0f", minimalRun.score, fullRun.score)
)

-- Actually restart a finished minimal shift, rather than inferring from score.
local minimalRestart = makeMinimalHarness()
local minimalNode = factory()
minimalNode.randomSeed = 12345
minimalNode.init(minimalNode, minimalRestart.context)
pressStart(minimalRestart)
local waited = 0
while minimalRestart.booleans.running.value and waited < 60 * 300 do
	minimalNode.advance(minimalNode, 1 / 60)
	waited += 1
end
local scoreAfterFirst = minimalRestart.numbers.score.value
pressStart(minimalRestart)
check(
	"restart still works on a minimal file",
	minimalRestart.booleans.running.value == true
		and minimalRestart.numbers.timeLeft.value > 70
		and minimalRestart.numbers.score.value == 0
		and scoreAfterFirst > 0,
	string.format(
		"running=%s timeLeft=%.1f score=%d (was %d)",
		tostring(minimalRestart.booleans.running.value),
		minimalRestart.numbers.timeLeft.value,
		minimalRestart.numbers.score.value,
		scoreAfterFirst
	)
)

print("\n=== startRun waits, and a file without it still plays ===")
local waiting = makeHarness()
local waitingNode = factory()
waitingNode.init(waitingNode, waiting.context)
check(
	"a file with a Start button does not begin until it is pressed",
	waiting.booleans.running.value == false,
	"init auto-started even though startRun exists"
)
check(
	"the idle screen shows a full clock, not a finished shift",
	waiting.numbers.timeLeft.value > 70,
	string.format("timeLeft=%.1f", waiting.numbers.timeLeft.value)
)
check(
	"the idle countdown is not already at zero",
	waiting.numbers.nextWaveIn.value > 5,
	string.format("nextWaveIn=%.1f (would show as debris imminent)", waiting.numbers.nextWaveIn.value)
)
check(
	"the idle screen is not flashing EXPOSED",
	waiting.booleans.exposed.value == false and waiting.booleans.waveImminent.value == false,
	"exposed or waveImminent was true before Start"
)
pressStart(waiting)
check(
	"pressing Start begins a shift",
	waiting.booleans.running.value == true,
	"running stayed false after startRun"
)

waiting.booleans.radiatorsStowed.value = true
waiting.numbers.powerIndex.value = 0
pressStart(waiting)
check(
	"a new shift snaps the fold toggle back to panels-out",
	waiting.booleans.radiatorsStowed.value == false,
	"radiatorsStowed was still true after startRun"
)
check(
	"a new shift snaps power back to 75%",
	waiting.numbers.powerIndex.value == 2,
	string.format("powerIndex=%s", tostring(waiting.numbers.powerIndex.value))
)

local spikeNumbers, spikeContext = {}, {}
spikeNumbers.temperature = { value = 0 }
function spikeContext.viewModel()
	return {
		getNumber = function(_self, name)
			return spikeNumbers[name]
		end,
		getBoolean = function()
			return nil
		end,
		getTrigger = function()
			return nil
		end,
	}
end
local spike = factory()
spike.init(spike, spikeContext)
check(
	"a one-property file with no Start button begins on its own",
	spike.isRunning == true and spikeNumbers.temperature.value > 0,
	string.format("isRunning=%s temperature=%s", tostring(spike.isRunning), tostring(spikeNumbers.temperature.value))
)

print("\n=== powerIndex accepts the button labels as well as 0..3 ===")
local function outputFor(raw)
	local h = makeHarness()
	local node = factory()
	node.init(node, h.context)
	pressStart(h)
	h.numbers.powerIndex.value = raw
	h.booleans.radiatorsStowed.value = false
	node.advance(node, 1 / 60)
	return h.numbers.outputMW.value
end
check(
	"index 0 and label 25 produce the same output",
	math.abs(outputFor(0) - outputFor(25)) < 1,
	string.format("0 -> %.1f, 25 -> %.1f", outputFor(0), outputFor(25))
)
check(
	"index 3 and label 100 produce the same output",
	math.abs(outputFor(3) - outputFor(100)) < 1,
	string.format("3 -> %.1f, 100 -> %.1f", outputFor(3), outputFor(100))
)
check(
	"label 50 is not silently treated as 100%",
	outputFor(50) < outputFor(100) * 0.7,
	string.format("50 -> %.1f, 100 -> %.1f", outputFor(50), outputFor(100))
)

print("")
if failures == 0 then
	print("All checks passed.")
else
	print(string.format("%d check(s) FAILED.", failures))
end
