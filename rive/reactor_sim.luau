--!nonstrict
--
-- SCRAM // Reactor — prototype simulation
-- A Rive Node script (Luau). Paste this into a new Node script in the Rive editor.
--
-- WHAT THIS DOES
--   Runs the whole reactor game: temperature, shields, debris waves, scoring, the
--   run timer, and win/lose. It reads the player's switch positions from a view
--   model and writes every meter value back to that same view model.
--
-- WHAT THIS DOES *NOT* DO
--   It draws nothing. All visuals — gauges, the core, the shield bubble, switches,
--   text — are normal Rive artwork bound to the view model properties listed below.
--   You should not need to touch this file to change how the game looks.
--
-- SETUP (see RIVE_PROTOTYPE_PLAN.md for the full walkthrough)
--   1. Make a view model called "Reactor" with the properties in the two lists below.
--   2. Create a Node script, paste this in, and add it to your artboard.
--   3. Bind your artwork to the view model properties.
--
-- Every balance number is a script Input, so it appears as an editable field in the
-- Rive inspector. Tune the game there; you should not have to edit this code.

-- ---------------------------------------------------------------------------
-- View model properties this script READS (set these from your UI)
--   powerIndex      number   0..3  -> 25 / 50 / 75 / 100 %
--   coolingIndex    number   0..3  -> 25 / 50 / 75 / 100 %
--   routeToShields  boolean  false = score, true = charge shields
--   startRun        trigger  fire to (re)start a run
--
-- View model properties this script WRITES (bind your artwork to these)
--   temperature     number   0..120, the core temperature
--   temperatureDrift number  signed %/sec, for a rising/falling arrow
--   inBand          boolean  true while temperature is in the efficient green band
--   shield          number   0..100
--   shieldRequired  number   0..100, how much shield the inbound wave needs
--   score           number   running total
--   timeLeft        number   seconds remaining
--   efficiency      number   0..1, permanent damage multiplier
--   damageCount     number   how many breaches have been taken
--   outputMW        number   0..1200, current power going to score
--   waveInbound     boolean  true while a debris wave is on its way
--   waveProximity   number   0..1, 0 when the warning starts, 1 at impact
--   running         boolean  true during a run
--   breach          trigger  fired when debris gets through
--   shieldHeld      trigger  fired when shields absorb a wave
--   meltdown        trigger  fired when the core melts down
--   runEnded        trigger  fired when a run ends for any reason
-- ---------------------------------------------------------------------------

local POWER_LEVELS = { 25, 50, 75, 100 }
local COOLING_LEVELS = { 25, 50, 75, 100 }

-- Never run more than this many catch-up steps in one frame, so a stall or a
-- backgrounded tab can't make the simulation lurch forward.
local MAX_CATCHUP_STEPS = 5

export type Reactor = {
	-- ---- Tunables (these show up as fields in the Rive inspector) ----
	runSeconds: Input<number>,
	fixedStep: Input<number>,
	randomSeed: Input<number>,

	-- Scoring
	maxOutputMW: Input<number>,
	scoreRate: Input<number>,

	-- Temperature. heatCoolBase is deliberately BELOW heatGenBase: that is what
	-- makes 100% power impossible to hold, and makes each higher power level
	-- harder to hold than the one below it.
	heatStart: Input<number>,
	heatGenBase: Input<number>,
	heatCoolBase: Input<number>,
	heatRateScale: Input<number>,
	heatMin: Input<number>,
	heatMax: Input<number>,
	bandLo: Input<number>,
	bandHi: Input<number>,
	coldFloor: Input<number>,
	hotFalloff: Input<number>,
	meltdownAt: Input<number>,
	-- Optional "ride the edge" reward. Set above 1 to pay a bonus for holding the
	-- hot end of the green band. 1.0 disables it.
	edgeBonus: Input<number>,
	edgeBonusFrom: Input<number>,

	-- Shields
	shieldStart: Input<number>,
	shieldMax: Input<number>,
	shieldDrain: Input<number>,
	shieldWaveDrain: Input<number>,
	shieldChargePerMW: Input<number>,

	-- Debris waves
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
	effLossPerBreach: Input<number>,
	effFloor: Input<number>,
	breachHeat: Input<number>,
	-- A damaged reactor runs hotter, so taking a breach makes temperature harder to
	-- manage for the rest of the run. This is what gives shields real weight.
	damageHeatPenalty: Input<number>,

	-- ---- Internal state ----
	accumulator: number,
	rngState: number,
	isRunning: boolean,
	timeLeft: number,
	score: number,
	heat: number,
	heatDrift: number,
	shield: number,
	efficiency: number,
	damage: number,
	output: number,
	waveTimer: number,
	waveActive: boolean,
	warningLeft: number,
	warningTotal: number,
	pendingStrength: number,

	-- ---- Cached view model properties ----
	vm: any,
	pPowerIndex: any,
	pCoolingIndex: any,
	pRouteToShields: any,
	pTemperature: any,
	pTemperatureDrift: any,
	pInBand: any,
	pShield: any,
	pShieldRequired: any,
	pScore: any,
	pTimeLeft: any,
	pEfficiency: any,
	pDamageCount: any,
	pOutputMW: any,
	pWaveInbound: any,
	pWaveProximity: any,
	pRunning: any,
	tBreach: any,
	tShieldHeld: any,
	tMeltdown: any,
	tRunEnded: any,
}

-- ---------------------------------------------------------------------------
-- Random numbers
--
-- A small self-contained generator, so runs are reproducible from randomSeed and
-- we don't depend on a shared global random source.
-- ---------------------------------------------------------------------------
local RNG_MODULUS = 2147483647
local RNG_MULTIPLIER = 16807

local function nextRandom(self: Reactor): number
	-- Park-Miller. The multiplier is small enough that state * multiplier always
	-- stays under 2^53, so this stays exact in floating point.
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
	return levelFrom(POWER_LEVELS, self.pPowerIndex, 3)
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
-- Temperature
-- ---------------------------------------------------------------------------
local function heatDriftFor(self: Reactor, power: number, cooling: number): number
	local damageFactor = 1 + (1 - self.efficiency) * self.damageHeatPenalty
	local generated = (power / 100) * self.heatGenBase * damageFactor
	local removed = (cooling / 100) * self.heatCoolBase
	return (generated - removed) * self.heatRateScale
end

-- How much of full output the reactor actually delivers at this temperature.
-- Too cold is inefficient but safe; too hot is inefficient and eventually fatal.
local function heatEfficiency(self: Reactor): number
	local heat = self.heat
	if heat < self.bandLo then
		local coldness = heat / self.bandLo
		return self.coldFloor + coldness * (1 - self.coldFloor)
	end
	if heat > self.bandHi then
		local over = (heat - self.bandHi) / self.hotFalloff
		return math.max(0.12, 1 - over)
	end
	-- Inside the band. Optionally pay a bonus for holding the hot end of it.
	if self.edgeBonus > 1 and heat >= self.edgeBonusFrom then
		local intoEdge = (heat - self.edgeBonusFrom) / math.max(0.001, self.bandHi - self.edgeBonusFrom)
		return 1 + (self.edgeBonus - 1) * math.min(1, intoEdge)
	end
	return 1
end

-- ---------------------------------------------------------------------------
-- Debris waves
-- ---------------------------------------------------------------------------
local function scheduleWave(self: Reactor)
	local gap = randomRange(self, self.waveGapMin, self.waveGapSpread)
		- self.damage * self.waveGapPerBreach
	-- Floor the gap so heavy damage can't stack waves on top of each other.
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
	-- Cap strength at what a full shield can absorb, so the run never becomes
	-- unwinnable no matter how much damage has piled up.
	self.pendingStrength = math.min(strength, self.shieldMax + self.breachAllowance)
end

local function resolveWave(self: Reactor)
	local strength = self.pendingStrength
	local absorbed = math.min(self.shield, strength)
	local breach = strength - absorbed
	self.shield = math.max(0, self.shield - absorbed * self.absorbCost)

	if breach > self.breachAllowance then
		self.damage += 1
		self.efficiency = math.max(self.effFloor, self.efficiency - self.effLossPerBreach)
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
local function endRun(self: Reactor, melted: boolean)
	self.isRunning = false
	self.output = 0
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
	self.shield = self.shieldStart
	self.efficiency = 1
	self.damage = 0
	self.output = 0
	-- Park-Miller degenerates if the state ever reaches 0, so keep it in 1..modulus-1.
	self.rngState = math.floor(self.randomSeed) % (RNG_MODULUS - 1) + 1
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

	-- Temperature moves first, so the efficiency below reflects this instant.
	self.heatDrift = heatDriftFor(self, power, cooling)
	self.heat += self.heatDrift * dt
	self.heat = math.clamp(self.heat, self.heatMin, self.heatMax)

	if self.heat >= self.meltdownAt then
		endRun(self, true)
		return
	end

	local effective = self.efficiency * heatEfficiency(self)
	local generatedMW = (power / 100) * self.maxOutputMW * effective

	if isRoutingToShields(self) then
		self.output = 0
		self.shield += generatedMW * self.shieldChargePerMW * dt
	else
		self.output = generatedMW
		self.score += generatedMW * self.scoreRate * dt
	end

	-- Shields always leak, so they can't simply be banked at the start of a run.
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
-- Publishing state to the view model, so the artwork can react to it
-- ---------------------------------------------------------------------------
local function setNumber(property: any, value: number)
	if property then
		property.value = value
	end
end

local function setBoolean(property: any, value: boolean)
	if property then
		property.value = value
	end
end

local function publish(self: Reactor)
	setNumber(self.pTemperature, self.heat)
	setNumber(self.pTemperatureDrift, self.heatDrift)
	setBoolean(self.pInBand, self.heat >= self.bandLo and self.heat <= self.bandHi)
	setNumber(self.pShield, self.shield)
	setNumber(self.pScore, math.floor(self.score))
	setNumber(self.pTimeLeft, self.timeLeft)
	setNumber(self.pEfficiency, self.efficiency)
	setNumber(self.pDamageCount, self.damage)
	setNumber(self.pOutputMW, self.output)
	setBoolean(self.pRunning, self.isRunning)
	setBoolean(self.pWaveInbound, self.waveActive)

	-- Tell the player how much shield the inbound wave actually needs. Without
	-- this the correct amount to charge is invisible and can only be guessed.
	if self.waveActive then
		local required = math.max(0, self.pendingStrength - self.breachAllowance)
		setNumber(self.pShieldRequired, math.min(required, self.shieldMax))
		local elapsed = self.warningTotal - self.warningLeft
		setNumber(self.pWaveProximity, math.clamp(elapsed / math.max(0.001, self.warningTotal), 0, 1))
	else
		setNumber(self.pShieldRequired, 0)
		setNumber(self.pWaveProximity, 0)
	end
end

-- ---------------------------------------------------------------------------
-- Rive lifecycle
-- ---------------------------------------------------------------------------
function init(self: Reactor, context: Context): boolean
	local vm = context:viewModel()
	self.vm = vm

	if vm then
		self.pPowerIndex = vm:getNumber("powerIndex")
		self.pCoolingIndex = vm:getNumber("coolingIndex")
		self.pRouteToShields = vm:getBoolean("routeToShields")

		self.pTemperature = vm:getNumber("temperature")
		self.pTemperatureDrift = vm:getNumber("temperatureDrift")
		self.pInBand = vm:getBoolean("inBand")
		self.pShield = vm:getNumber("shield")
		self.pShieldRequired = vm:getNumber("shieldRequired")
		self.pScore = vm:getNumber("score")
		self.pTimeLeft = vm:getNumber("timeLeft")
		self.pEfficiency = vm:getNumber("efficiency")
		self.pDamageCount = vm:getNumber("damageCount")
		self.pOutputMW = vm:getNumber("outputMW")
		self.pWaveInbound = vm:getBoolean("waveInbound")
		self.pWaveProximity = vm:getNumber("waveProximity")
		self.pRunning = vm:getBoolean("running")

		self.tBreach = vm:getTrigger("breach")
		self.tShieldHeld = vm:getTrigger("shieldHeld")
		self.tMeltdown = vm:getTrigger("meltdown")
		self.tRunEnded = vm:getTrigger("runEnded")

		local start = vm:getTrigger("startRun")
		if start then
			start:addListener(self, startRun)
		end
	end

	startRun(self)
	publish(self)
	return true
end

-- Advance the simulation in fixed steps rather than by raw frame time, so the game
-- plays identically on a 60Hz and a 120Hz display and can't be slowed by a laggy
-- frame. This is the pattern from Rive's "Fixed-Step Advance" docs.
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

	-- If we hit the step ceiling, drop the backlog instead of trying to catch up.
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
		runSeconds = 120,
		fixedStep = 1 / 60,
		randomSeed = 12345,

		-- ---- Scoring ----
		maxOutputMW = 1200,
		scoreRate = 0.52,

		-- ---- Temperature ----
		heatStart = 55,
		heatGenBase = 1.85,
		-- Below heatGenBase on purpose. See the note in the type above.
		heatCoolBase = 1.65,
		heatRateScale = 12.5,
		heatMin = 8,
		heatMax = 120,
		bandLo = 48,
		bandHi = 72,
		coldFloor = 0.4,
		hotFalloff = 55,
		meltdownAt = 115,
		edgeBonus = 1.0,
		edgeBonusFrom = 64,

		-- ---- Shields ----
		shieldStart = 55,
		shieldMax = 100,
		shieldDrain = 6.2,
		shieldWaveDrain = 5.5,
		shieldChargePerMW = 0.05,

		-- ---- Debris ----
		firstWaveMin = 14,
		firstWaveSpread = 6,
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
		effLossPerBreach = 0.1,
		effFloor = 0.3,
		breachHeat = 15,
		damageHeatPenalty = 0.35,

		-- ---- Internal state ----
		accumulator = 0,
		rngState = 12345,
		isRunning = false,
		timeLeft = 0,
		score = 0,
		heat = 55,
		heatDrift = 0,
		shield = 55,
		efficiency = 1,
		damage = 0,
		output = 0,
		waveTimer = 0,
		waveActive = false,
		warningLeft = 0,
		warningTotal = 0,
		pendingStrength = 0,

		vm = nil,
		pPowerIndex = nil,
		pCoolingIndex = nil,
		pRouteToShields = nil,
		pTemperature = nil,
		pTemperatureDrift = nil,
		pInBand = nil,
		pShield = nil,
		pShieldRequired = nil,
		pScore = nil,
		pTimeLeft = nil,
		pEfficiency = nil,
		pDamageCount = nil,
		pOutputMW = nil,
		pWaveInbound = nil,
		pWaveProximity = nil,
		pRunning = nil,
		tBreach = nil,
		tShieldHeld = nil,
		tMeltdown = nil,
		tRunEnded = nil,
	}
end
