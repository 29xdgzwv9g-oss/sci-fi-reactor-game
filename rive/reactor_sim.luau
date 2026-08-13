--!nonstrict
--
-- SCRAM // Reactor — prototype simulation
-- A Rive Node script (Luau). Paste this into a new Node script in the Rive editor.
--
-- ===========================================================================
-- THE GAME IN FOUR RULES
--
--   1. POWER makes money and makes heat.
--   2. THE HOTTER THE CORE, THE MORE EVERY UNIT OF POWER IS WORTH. Push past the
--      red line and you melt down and lose the run.
--   3. COOLING removes heat, but it burns COOLANT RESERVE. The reserve refills ONLY
--      while the pumps are switched OFF, and an empty reserve means the pumps barely
--      work at all.
--   4. DEBRIS waves arrive every 10-20 seconds. Route power to SHIELDS to block one.
--      Anything that gets through spikes the core temperature and permanently wrecks
--      some of your cooling capacity.
--
-- WHY THAT IS A GAME AND NOT A THERMOSTAT
--   You want to sit as close to the red line as you dare, because heat is money.
--   Getting there is easy: ease off the pumps. Staying there is the hard part,
--   because heat only ever comes down by spending reserve, and reserve only ever
--   comes back by letting heat climb. The two meters fight each other, so neither
--   switch can be set once and forgotten.
--
--   The run therefore has a rhythm: bank reserve while the core warms, cash the
--   heat in at high power, then spend the reserve to pull back from the edge before
--   a debris hit shoves you over it.
-- ===========================================================================
--
-- WHAT THIS SCRIPT DOES NOT DO
--   It draws nothing. Gauges, the core, the shield bubble, switches and text are all
--   ordinary Rive artwork bound to the view model properties below. You should not
--   need to touch this file to change how the game looks.
--
-- Every balance number is a script Input, so it appears as an editable field in the
-- Rive inspector. Tune the game there, not in here.

-- ---------------------------------------------------------------------------
-- View model properties this script READS (set these from your UI)
--   powerIndex      number   0..3  ->  25 / 50 / 75 / 100 % power
--   coolingIndex    number   0..3  ->  OFF / LOW / HIGH / MAX pumps
--   routeToShields  boolean  false = earn score, true = charge shields
--   startRun        trigger  fire to start or restart a run
--
-- View model properties this script WRITES (bind your artwork to these)
--   Core
--     temperature       number   0..100. Meltdown at 100. Core hue, glow, gauge
--     temperatureDrift  number   signed points/sec, for a rising/falling arrow
--     dangerZone        boolean  true once temperature is into the red
--     heatBonus         number   the current output multiplier from being hot
--   Coolant
--     coolant           number   0..100 reserve remaining
--     coolantDrift      number   signed points/sec
--     coolantDry        boolean  true when the reserve is empty and pumps are failing
--     coolingCapacity   number   0..1, how much cooling hardware still works
--   Money
--     outputMW          number   what is currently reaching the grid
--     score             number   running total
--   Shields and threats
--     shield            number   0..100
--     shieldRequired    number   0..100, how much the inbound wave needs
--     waveInbound       boolean  true while debris is on its way
--     waveProximity     number   0..1, 0 when the warning starts, 1 at impact
--     damageCount       number   how many breaches have been taken
--   Run and demo
--     timeLeft          number   seconds remaining
--     running           boolean  true during a run
--     lastScore         number   score of the run that just finished
--     bestScore         number   best score this session
--     best1/best2/best3 number   session leaderboard, highest first
--     lastRank          number   where the last run placed (1..3, 0 if unplaced)
--     runsPlayed        number   how many runs this session
--   Triggers
--     breach / shieldHeld / meltdown / runEnded / newRecord
-- ---------------------------------------------------------------------------

local POWER_LEVELS = { 25, 50, 75, 100 }
-- Pump settings. OFF is a real, useful position: it is how you refill the reserve
-- fastest, at the price of letting the core climb.
local COOLING_LEVELS = { 0, 33, 66, 100 }

local MAX_CATCHUP_STEPS = 5
local LEADERBOARD_SIZE = 3

export type Reactor = {
	-- ---- Run ----
	runSeconds: Input<number>,
	fixedStep: Input<number>,
	randomSeed: Input<number>,

	-- ---- Money ----
	maxOutputMW: Input<number>,
	scoreRate: Input<number>,
	-- Output climbs faster than linearly with the power setting, because turbines are
	-- far more efficient near full load. Without this the power switch is decorative:
	-- if output and heat both scale linearly with power, then moving power between the
	-- banking phase and the dumping phase earns exactly the same either way, and there
	-- is no reason to ever touch it.
	outputExponent: Input<number>,
	-- Output multiplier across the temperature range. This is what makes heat
	-- desirable rather than merely survivable.
	heatBonusCold: Input<number>,
	heatBonusHot: Input<number>,

	-- ---- Temperature ----
	heatStart: Input<number>,
	heatGenBase: Input<number>,
	heatCoolBase: Input<number>,
	heatRateScale: Input<number>,
	meltdownAt: Input<number>,
	dangerFrom: Input<number>,

	-- ---- Coolant reserve ----
	coolantStart: Input<number>,
	coolantMax: Input<number>,
	coolantRefill: Input<number>,
	coolantDrainAtMax: Input<number>,
	-- How well the pumps still work once the reserve is empty.
	dryEffectiveness: Input<number>,

	-- ---- Shields ----
	shieldStart: Input<number>,
	shieldMax: Input<number>,
	shieldDrain: Input<number>,
	shieldWaveDrain: Input<number>,
	shieldChargePerMW: Input<number>,

	-- ---- Debris ----
	firstWaveMin: Input<number>,
	firstWaveSpread: Input<number>,
	waveGapMin: Input<number>,
	waveGapSpread: Input<number>,
	waveGapPerBreach: Input<number>,
	waveGapFloor: Input<number>,
	warningMin: Input<number>,
	warningSpread: Input<number>,
	strengthMin: Input<number>,
	strengthSpread: Input<number>,
	strengthPerBreach: Input<number>,
	breachAllowance: Input<number>,
	absorbCost: Input<number>,
	coolingLossPerBreach: Input<number>,
	coolingCapacityFloor: Input<number>,
	breachHeat: Input<number>,

	-- ---- Internal state ----
	accumulator: number,
	rngState: number,
	isRunning: boolean,
	timeLeft: number,
	score: number,
	heat: number,
	heatDrift: number,
	coolant: number,
	coolantDrift: number,
	coolingHealth: number,
	shield: number,
	damage: number,
	output: number,
	waveTimer: number,
	waveActive: boolean,
	warningLeft: number,
	warningTotal: number,
	pendingStrength: number,
	leaderboard: { number },
	runs: number,

	-- ---- Cached view model properties ----
	pPowerIndex: any,
	pCoolingIndex: any,
	pRouteToShields: any,
	pTemperature: any,
	pTemperatureDrift: any,
	pDangerZone: any,
	pHeatBonus: any,
	pCoolant: any,
	pCoolantDrift: any,
	pCoolantDry: any,
	pCoolingCapacity: any,
	pOutputMW: any,
	pScore: any,
	pShield: any,
	pShieldRequired: any,
	pWaveInbound: any,
	pWaveProximity: any,
	pDamageCount: any,
	pTimeLeft: any,
	pRunning: any,
	pLastScore: any,
	pBestScore: any,
	pBest1: any,
	pBest2: any,
	pBest3: any,
	pLastRank: any,
	pRunsPlayed: any,
	tBreach: any,
	tShieldHeld: any,
	tMeltdown: any,
	tRunEnded: any,
	tNewRecord: any,
}

-- ---------------------------------------------------------------------------
-- Random numbers. Park-Miller: reproducible from randomSeed, and the arithmetic
-- stays exact in floating point.
-- ---------------------------------------------------------------------------
local RNG_MODULUS = 2147483647
local RNG_MULTIPLIER = 16807

local function nextRandom(self: Reactor): number
	self.rngState = (self.rngState * RNG_MULTIPLIER) % RNG_MODULUS
	return self.rngState / RNG_MODULUS
end

local function randomRange(self: Reactor, base: number, spread: number): number
	return base + nextRandom(self) * spread
end

-- ---------------------------------------------------------------------------
-- Reading the player's switches
-- ---------------------------------------------------------------------------
local function levelFrom(list: { number }, property: any, fallbackIndex: number): number
	local index = fallbackIndex
	if property then
		-- The UI writes 0..3; Luau tables start at 1.
		index = math.floor(property.value + 0.5) + 1
	end
	if index < 1 then
		index = 1
	elseif index > #list then
		index = #list
	end
	return list[index]
end

local function currentPower(self: Reactor): number
	return levelFrom(POWER_LEVELS, self.pPowerIndex, 2)
end

local function currentCooling(self: Reactor): number
	return levelFrom(COOLING_LEVELS, self.pCoolingIndex, 2)
end

local function isRoutingToShields(self: Reactor): boolean
	if self.pRouteToShields then
		return self.pRouteToShields.value == true
	end
	return false
end

-- ---------------------------------------------------------------------------
-- The core relationships
-- ---------------------------------------------------------------------------

-- Heat is money: a hot core converts power to grid output far more effectively than
-- a cold one. This is the reason to run near the edge.
local function heatBonusFor(self: Reactor): number
	local fraction = math.clamp(self.heat / self.meltdownAt, 0, 1)
	return self.heatBonusCold + (self.heatBonusHot - self.heatBonusCold) * fraction
end

-- How much heat the pumps actually remove. Reduced permanently by debris damage,
-- and crippled while the reserve is empty.
local function coolingPowerFor(self: Reactor, cooling: number): number
	local effectiveness = self.coolingHealth
	if self.coolant <= 0 then
		effectiveness *= self.dryEffectiveness
	end
	return (cooling / 100) * self.heatCoolBase * effectiveness
end

local function heatDriftFor(self: Reactor, power: number, cooling: number): number
	local generated = (power / 100) * self.heatGenBase
	return (generated - coolingPowerFor(self, cooling)) * self.heatRateScale
end

-- The reserve refills ONLY with the pumps off, and drains at every other setting.
-- That is deliberate and it is the heart of the design: there is no pump setting you
-- can leave alone, because the only one that pays you back is the one that lets the
-- core climb. Give any setting both a refilling reserve and survivable heat and the
-- whole game collapses into parking both switches and watching.
local function coolantDriftFor(self: Reactor, cooling: number): number
	if cooling <= 0 then
		return self.coolantRefill
	end
	return -self.coolantDrainAtMax * (cooling / 100)
end

-- ---------------------------------------------------------------------------
-- Debris waves
-- ---------------------------------------------------------------------------
local function scheduleWave(self: Reactor)
	local gap = randomRange(self, self.waveGapMin, self.waveGapSpread)
		- self.damage * self.waveGapPerBreach
	-- Floored, so heavy damage can never stack waves on top of each other.
	self.waveTimer = math.max(self.waveGapFloor, gap)
	self.waveActive = false
	self.warningLeft = 0
	self.warningTotal = 0
	self.pendingStrength = 0
end

local function launchWave(self: Reactor)
	self.waveActive = true
	self.warningTotal = randomRange(self, self.warningMin, self.warningSpread)
	self.warningLeft = self.warningTotal

	local strength = randomRange(self, self.strengthMin, self.strengthSpread)
		+ self.damage * self.strengthPerBreach
	-- Capped at what a full shield can absorb, so a bad run gets harder without ever
	-- becoming impossible.
	self.pendingStrength = math.min(strength, self.shieldMax + self.breachAllowance)
end

local function resolveWave(self: Reactor)
	local strength = self.pendingStrength
	local absorbed = math.min(self.shield, strength)
	local breach = strength - absorbed
	self.shield = math.max(0, self.shield - absorbed * self.absorbCost)

	if breach > self.breachAllowance then
		self.damage += 1
		self.coolingHealth = math.max(
			self.coolingCapacityFloor,
			self.coolingHealth - self.coolingLossPerBreach
		)
		self.heat += self.breachHeat
		if self.tBreach then
			self.tBreach:fire()
		end
	elseif self.tShieldHeld then
		self.tShieldHeld:fire()
	end

	scheduleWave(self)
end

-- ---------------------------------------------------------------------------
-- Run lifecycle
-- ---------------------------------------------------------------------------
local function recordScore(self: Reactor)
	local final = math.floor(self.score)
	self.runs += 1

	local board = self.leaderboard
	table.insert(board, final)
	table.sort(board, function(a, b)
		return a > b
	end)
	while #board > LEADERBOARD_SIZE do
		table.remove(board)
	end

	-- Where did this run place? 0 means it did not make the board.
	local rank = 0
	for index, value in board do
		if value == final then
			rank = index
			break
		end
	end

	local isRecord = rank == 1 and self.runs > 1
	if self.pLastScore then
		self.pLastScore.value = final
	end
	if self.pLastRank then
		self.pLastRank.value = rank
	end
	if isRecord and self.tNewRecord then
		self.tNewRecord:fire()
	end
end

local function endRun(self: Reactor, melted: boolean)
	self.isRunning = false
	self.output = 0
	recordScore(self)
	if melted and self.tMeltdown then
		self.tMeltdown:fire()
	end
	if self.tRunEnded then
		self.tRunEnded:fire()
	end
end

local function startRun(self: Reactor)
	self.accumulator = 0
	self.isRunning = true
	self.timeLeft = self.runSeconds
	self.score = 0
	self.heat = self.heatStart
	self.heatDrift = 0
	self.coolant = self.coolantStart
	self.coolantDrift = 0
	self.coolingHealth = 1
	self.shield = self.shieldStart
	self.damage = 0
	self.output = 0
	self.waveActive = false
	-- Park-Miller degenerates at 0, so keep the state in 1..modulus-1. Vary it per
	-- run so repeat plays during a demo are not identical.
	self.rngState = (math.floor(self.randomSeed) + self.runs * 7717) % (RNG_MODULUS - 1) + 1
	scheduleWave(self)
	self.waveTimer = randomRange(self, self.firstWaveMin, self.firstWaveSpread)
end

-- ---------------------------------------------------------------------------
-- One fixed simulation step
-- ---------------------------------------------------------------------------
local function stepOnce(self: Reactor, dt: number)
	self.timeLeft -= dt
	if self.timeLeft <= 0 then
		self.timeLeft = 0
		endRun(self, false)
		return
	end

	local power = currentPower(self)
	local cooling = currentCooling(self)

	-- Coolant first, so an empty reserve cripples the pumps on the same step.
	self.coolantDrift = coolantDriftFor(self, cooling)
	self.coolant = math.clamp(self.coolant + self.coolantDrift * dt, 0, self.coolantMax)

	self.heatDrift = heatDriftFor(self, power, cooling)
	self.heat = math.max(0, self.heat + self.heatDrift * dt)

	if self.heat >= self.meltdownAt then
		self.heat = self.meltdownAt
		endRun(self, true)
		return
	end

	self.output = ((power / 100) ^ self.outputExponent) * self.maxOutputMW * heatBonusFor(self)

	if isRoutingToShields(self) then
		self.shield += self.output * self.shieldChargePerMW * dt
		self.output = 0
	else
		self.score += self.output * self.scoreRate * dt
	end

	-- Shields always leak, so they cannot simply be banked at the start of a run.
	local drain = self.shieldDrain
	if self.waveActive then
		drain += self.shieldWaveDrain
	end
	self.shield = math.clamp(self.shield - drain * dt, 0, self.shieldMax)

	if self.waveActive then
		self.warningLeft -= dt
		if self.warningLeft <= 0 then
			resolveWave(self)
		end
	else
		self.waveTimer -= dt
		if self.waveTimer <= 0 then
			launchWave(self)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Publishing state so the artwork can react to it
-- ---------------------------------------------------------------------------
local function put(property: any, value: any)
	if property then
		property.value = value
	end
end

local function publish(self: Reactor)
	put(self.pTemperature, self.heat)
	put(self.pTemperatureDrift, self.heatDrift)
	put(self.pDangerZone, self.heat >= self.dangerFrom)
	put(self.pHeatBonus, heatBonusFor(self))
	put(self.pCoolant, self.coolant)
	put(self.pCoolantDrift, self.coolantDrift)
	put(self.pCoolantDry, self.coolant <= 0)
	put(self.pCoolingCapacity, self.coolingHealth)
	put(self.pOutputMW, self.output)
	put(self.pScore, math.floor(self.score))
	put(self.pShield, self.shield)
	put(self.pDamageCount, self.damage)
	put(self.pTimeLeft, self.timeLeft)
	put(self.pRunning, self.isRunning)
	put(self.pWaveInbound, self.waveActive)
	put(self.pRunsPlayed, self.runs)

	-- Tell the player how much shield the inbound wave actually needs. Without this
	-- the right amount to charge is invisible and can only be found by dying.
	if self.waveActive then
		local required = math.max(0, self.pendingStrength - self.breachAllowance)
		put(self.pShieldRequired, math.min(required, self.shieldMax))
		local elapsed = self.warningTotal - self.warningLeft
		put(self.pWaveProximity, math.clamp(elapsed / math.max(0.001, self.warningTotal), 0, 1))
	else
		put(self.pShieldRequired, 0)
		put(self.pWaveProximity, 0)
	end

	local board = self.leaderboard
	put(self.pBest1, board[1] or 0)
	put(self.pBest2, board[2] or 0)
	put(self.pBest3, board[3] or 0)
	put(self.pBestScore, board[1] or 0)
end

-- ---------------------------------------------------------------------------
-- Rive lifecycle
-- ---------------------------------------------------------------------------
function init(self: Reactor, context: Context): boolean
	local vm = context:viewModel()

	if vm then
		self.pPowerIndex = vm:getNumber("powerIndex")
		self.pCoolingIndex = vm:getNumber("coolingIndex")
		self.pRouteToShields = vm:getBoolean("routeToShields")

		self.pTemperature = vm:getNumber("temperature")
		self.pTemperatureDrift = vm:getNumber("temperatureDrift")
		self.pDangerZone = vm:getBoolean("dangerZone")
		self.pHeatBonus = vm:getNumber("heatBonus")
		self.pCoolant = vm:getNumber("coolant")
		self.pCoolantDrift = vm:getNumber("coolantDrift")
		self.pCoolantDry = vm:getBoolean("coolantDry")
		self.pCoolingCapacity = vm:getNumber("coolingCapacity")
		self.pOutputMW = vm:getNumber("outputMW")
		self.pScore = vm:getNumber("score")
		self.pShield = vm:getNumber("shield")
		self.pShieldRequired = vm:getNumber("shieldRequired")
		self.pWaveInbound = vm:getBoolean("waveInbound")
		self.pWaveProximity = vm:getNumber("waveProximity")
		self.pDamageCount = vm:getNumber("damageCount")
		self.pTimeLeft = vm:getNumber("timeLeft")
		self.pRunning = vm:getBoolean("running")

		self.pLastScore = vm:getNumber("lastScore")
		self.pBestScore = vm:getNumber("bestScore")
		self.pBest1 = vm:getNumber("best1")
		self.pBest2 = vm:getNumber("best2")
		self.pBest3 = vm:getNumber("best3")
		self.pLastRank = vm:getNumber("lastRank")
		self.pRunsPlayed = vm:getNumber("runsPlayed")

		self.tBreach = vm:getTrigger("breach")
		self.tShieldHeld = vm:getTrigger("shieldHeld")
		self.tMeltdown = vm:getTrigger("meltdown")
		self.tRunEnded = vm:getTrigger("runEnded")
		self.tNewRecord = vm:getTrigger("newRecord")

		local start = vm:getTrigger("startRun")
		if start then
			start:addListener(self, startRun)
		end
	end

	startRun(self)
	publish(self)
	return true
end

-- Advance in fixed steps rather than by raw frame time, so the game plays the same
-- on a 60Hz and a 120Hz screen and a stalled frame cannot make it lurch. This is
-- the pattern from Rive's "Fixed-Step Advance" docs.
function advance(self: Reactor, seconds: number): boolean
	if not self.isRunning then
		publish(self)
		return true
	end

	self.accumulator += seconds
	local dt = self.fixedStep
	local steps = 0

	while self.accumulator >= dt and steps < MAX_CATCHUP_STEPS and self.isRunning do
		stepOnce(self, dt)
		self.accumulator -= dt
		steps += 1
	end

	-- If we hit the step ceiling, drop the backlog rather than trying to catch up.
	if self.accumulator > dt * MAX_CATCHUP_STEPS then
		self.accumulator = 0
	end

	publish(self)
	return true
end

return function(): Node<Reactor>
	return {
		init = init,
		advance = advance,

		-- ---- Run ----
		-- 75 seconds suits a demo: long enough to have a story, short enough that
		-- people will queue for another go.
		runSeconds = 75,
		fixedStep = 1 / 60,
		randomSeed = 12345,

		-- ---- Money ----
		maxOutputMW = 1200,
		scoreRate = 0.7,
		outputExponent = 1.5,
		heatBonusCold = 0.6,
		heatBonusHot = 1.7,

		-- ---- Temperature (0-100, meltdown at the top) ----
		heatStart = 30,
		heatGenBase = 1.85,
		heatCoolBase = 2.6,
		-- Sets the tempo of the whole game, and it is the most important number here.
		-- Lower means the core drifts more slowly and the player has longer between
		-- decisions. At 4 the best play is a steady rhythm of roughly one switch change
		-- every 1.3 seconds. Push it up towards 7 and frantic switch-mashing starts to
		-- outscore composure; drop it to 3 and the core drifts so slowly that there is
		-- no reason to go anywhere near the red line.
		heatRateScale = 4,
		meltdownAt = 100,
		dangerFrom = 80,

		-- ---- Coolant reserve ----
		-- Refills only with the pumps OFF. Every other setting is borrowing.
		coolantStart = 100,
		coolantMax = 100,
		coolantRefill = 14,
		coolantDrainAtMax = 22,
		-- Low on purpose: dry pumps must not be able to cool even a low-power core,
		-- or the reserve stops mattering and the pumps can just be left on MAX.
		dryEffectiveness = 0.1,

		-- ---- Shields ----
		shieldStart = 55,
		shieldMax = 100,
		shieldDrain = 6.2,
		shieldWaveDrain = 5.5,
		shieldChargePerMW = 0.05,

		-- ---- Debris ----
		firstWaveMin = 12,
		firstWaveSpread = 5,
		waveGapMin = 11,
		waveGapSpread = 8,
		waveGapPerBreach = 0.9,
		waveGapFloor = 4,
		warningMin = 2.4,
		warningSpread = 1.1,
		strengthMin = 26,
		strengthSpread = 22,
		strengthPerBreach = 4,
		breachAllowance = 6,
		absorbCost = 0.9,
		coolingLossPerBreach = 0.08,
		coolingCapacityFloor = 0.4,
		breachHeat = 15,

		-- ---- Internal state ----
		accumulator = 0,
		rngState = 12345,
		isRunning = false,
		timeLeft = 0,
		score = 0,
		heat = 30,
		heatDrift = 0,
		coolant = 100,
		coolantDrift = 0,
		coolingHealth = 1,
		shield = 55,
		damage = 0,
		output = 0,
		waveTimer = 0,
		waveActive = false,
		warningLeft = 0,
		warningTotal = 0,
		pendingStrength = 0,
		leaderboard = {},
		runs = 0,

		pPowerIndex = nil,
		pCoolingIndex = nil,
		pRouteToShields = nil,
		pTemperature = nil,
		pTemperatureDrift = nil,
		pDangerZone = nil,
		pHeatBonus = nil,
		pCoolant = nil,
		pCoolantDrift = nil,
		pCoolantDry = nil,
		pCoolingCapacity = nil,
		pOutputMW = nil,
		pScore = nil,
		pShield = nil,
		pShieldRequired = nil,
		pWaveInbound = nil,
		pWaveProximity = nil,
		pDamageCount = nil,
		pTimeLeft = nil,
		pRunning = nil,
		pLastScore = nil,
		pBestScore = nil,
		pBest1 = nil,
		pBest2 = nil,
		pBest3 = nil,
		pLastRank = nil,
		pRunsPlayed = nil,
		tBreach = nil,
		tShieldHeld = nil,
		tMeltdown = nil,
		tRunEnded = nil,
		tNewRecord = nil,
	}
end
