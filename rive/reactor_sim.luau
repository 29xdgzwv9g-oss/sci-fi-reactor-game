--!nonstrict
--
-- SCRAM // Reactor — prototype simulation
-- A Rive Node script (Luau). Paste this into a new Node script in the Rive editor.
--
-- ===========================================================================
-- THE SITUATION
--   You are running a ship's reactor. Everything you generate goes into the drive
--   capacitors, and you have one shift to bank as much as you can.
--
-- THE FOUR RULES (all of them are just how a real ship works)
--
--   1. More reactor power means more output and a hotter core.
--
--   2. A hot core is a MORE efficient core, so heat is money -- right up until the
--      core hits its limit and you lose the ship.
--
--   3. In vacuum the only way to shed heat is to radiate it. The radiators work far
--      harder when the core is hot, so every power setting settles at its own
--      temperature. At full power the reactor makes more heat than the radiators can
--      ever shed, so full power is a burst, not a setting.
--
--   4. Debris fields come through on a schedule you can see. Radiators are huge and
--      fragile, so fold them or lose them -- and folded radiators shed almost
--      nothing, so throttle down before you fold.
--
-- WHY THAT IS A GAME
--   Between debris fields you want the core as hot as you dare, because hot is
--   efficient. But the hotter you are when a field arrives, the less room you have to
--   absorb the heat that builds while the radiators are folded. So the run is a
--   sequence of bets: push the core up now, then judge when to back off and fold.
--
--   Fold too early and you throw away good earning time. Fold too late, or fold while
--   still running hot, and the core cooks with nowhere to put the heat. Do not fold at
--   all and you keep every watt, but the debris shreds radiator area you never get
--   back, and every setting you own gets hotter for the rest of the run.
--
--   Near the end of the shift, radiators you will never need again stop being worth
--   protecting, so if a field lands in the closing seconds you can just eat it and keep
--   earning. Measured, that is worth well under a percent on average, because it only
--   pays when the timing happens to line up -- treat it as a flourish for a player who
--   spots it, not as something the game leans on.
-- ===========================================================================
--
-- WHAT THIS SCRIPT DOES NOT DO
--   It draws nothing. Gauges, the core, the radiator panels, switches and text are all
--   ordinary Rive artwork bound to the view model properties below. You should not
--   need to touch this file to change how the game looks.
--
-- Every balance number is a script Input, so it appears as an editable field in the
-- Rive inspector. Tune the game there, not in here.

-- ---------------------------------------------------------------------------
-- View model properties this script READS (set these from your UI)
--   powerIndex       number   0..3  ->  25 / 50 / 75 / 100 % reactor power
--                             (25/50/75/100 are also accepted, so a first
--                             wiring pass that uses the button labels still works)
--   radiatorsStowed  boolean  true = folded away and protected
--   startRun         trigger  fire to start or restart a shift. If this trigger
--                             exists, the script waits for it; if it does not,
--                             a shift starts on its own so a one-property spike
--                             still moves.
--
-- View model properties this script WRITES (bind your artwork to these)
--   Core
--     temperature      number   0..100. You lose at 100. Core hue, glow, main gauge
--     temperatureDrift number   signed points/sec, for a rising/falling arrow
--     dangerZone       boolean  true once the core is into the red
--     efficiency       number   current output multiplier from being hot
--     headroom         number   0..1, how much of the safe range is left
--   Radiators
--     radiatorCapacity number   0..1, how much radiator area survives
--     deployment       number   0..1, 0 folded, 1 fully out (panels animate on this)
--     stowed           boolean  what the switch is currently asking for
--     shedding         number   heat being radiated right now, for glow or particles
--   Output
--     outputMW         number   what the reactor is delivering
--     score            number   running total banked
--   The debris schedule
--     nextWaveIn       number   seconds until the next debris field
--     waveImminent     boolean  true inside the final warning window
--     waveProximity    number   0..1 across the warning window
--     exposed          boolean  true if a field would catch the radiators out
--     damageCount      number   how many times the radiators have been hit
--   Shift and demo
--     timeLeft         number   seconds remaining
--     running          boolean  true during a shift
--     lastScore        number   score of the shift that just finished
--     bestScore        number   best this session
--     best1/best2/best3 number  session leaderboard, highest first
--     lastRank         number   where the last shift placed (1..3, 0 if unplaced)
--     runsPlayed       number   how many shifts this session
--   Triggers
--     radiatorHit / meltdown / runEnded / newRecord / waveWarning / wavePassed
-- ---------------------------------------------------------------------------

local POWER_LEVELS = { 25, 50, 75, 100 }
local MAX_CATCHUP_STEPS = 5
local LEADERBOARD_SIZE = 3

export type Reactor = {
	-- ---- Shift ----
	runSeconds: Input<number>,
	fixedStep: Input<number>,
	randomSeed: Input<number>,

	-- ---- Output ----
	maxOutputMW: Input<number>,
	scoreRate: Input<number>,
	-- A heat engine gets more efficient as its hot side gets hotter, which is why
	-- pushing the core up is worth doing at all.
	efficiencyCold: Input<number>,
	efficiencyHot: Input<number>,

	-- ---- Core and radiators ----
	tempStart: Input<number>,
	tempLimit: Input<number>,
	dangerFrom: Input<number>,
	-- Heat shed at full radiator deployment, as a fraction of the heat that full
	-- reactor power makes. Below 1 on purpose: that is what stops full power being
	-- something you can simply leave switched on.
	rejectionAtFull: Input<number>,
	-- How sharply radiator performance climbs with core temperature.
	rejectionExponent: Input<number>,
	-- What folded radiators still manage, through the hull.
	stowedRejection: Input<number>,
	-- Seconds for the panels to fold or unfold. Folding is a commitment.
	deployTravelSeconds: Input<number>,
	thermalRate: Input<number>,

	-- ---- Debris ----
	firstWaveSeconds: Input<number>,
	waveIntervalMin: Input<number>,
	waveIntervalSpread: Input<number>,
	waveIntervalPerHit: Input<number>,
	waveIntervalFloor: Input<number>,
	warningSeconds: Input<number>,
	radiatorLossPerHit: Input<number>,
	radiatorCapacityFloor: Input<number>,

	-- ---- Internal state ----
	accumulator: number,
	rngState: number,
	isRunning: boolean,
	timeLeft: number,
	score: number,
	temp: number,
	tempDrift: number,
	capacity: number,
	deployment: number,
	shedding: number,
	output: number,
	damage: number,
	waveTimer: number,
	warned: boolean,
	leaderboard: { number },
	runs: number,

	-- ---- Cached view model properties ----
	pPowerIndex: any,
	pRadiatorsStowed: any,
	pTemperature: any,
	pTemperatureDrift: any,
	pDangerZone: any,
	pEfficiency: any,
	pHeadroom: any,
	pRadiatorCapacity: any,
	pDeployment: any,
	pStowed: any,
	pShedding: any,
	pOutputMW: any,
	pScore: any,
	pNextWaveIn: any,
	pWaveImminent: any,
	pWaveProximity: any,
	pExposed: any,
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
	tRadiatorHit: any,
	tMeltdown: any,
	tRunEnded: any,
	tNewRecord: any,
	tWaveWarning: any,
	tWavePassed: any,
}

-- ---------------------------------------------------------------------------
-- Random numbers. Park-Miller: reproducible from randomSeed, exact in floating point.
-- ---------------------------------------------------------------------------
local RNG_MODULUS = 2147483647
local RNG_MULTIPLIER = 16807

local function nextRandom(self: Reactor): number
	self.rngState = (self.rngState * RNG_MULTIPLIER) % RNG_MODULUS
	return self.rngState / RNG_MODULUS
end

-- ---------------------------------------------------------------------------
-- Reading the player's controls
-- ---------------------------------------------------------------------------
-- powerIndex is documented as 0..3 (the four switch positions). First wiring
-- passes often write 25/50/75/100 instead, because those are the labels on
-- the buttons. Anything >= 3 used to clamp to 100%, so every button felt the
-- same. Accept both.
local function currentPower(self: Reactor): number
	local raw = 2
	if self.pPowerIndex then
		raw = self.pPowerIndex.value
	end
	if raw >= 20 then
		local nearest = POWER_LEVELS[1]
		local best = math.abs(raw - nearest)
		for _, level in POWER_LEVELS do
			local distance = math.abs(raw - level)
			if distance < best then
				nearest = level
				best = distance
			end
		end
		return nearest
	end
	local index = math.floor(raw + 0.5) + 1
	index = math.clamp(index, 1, #POWER_LEVELS)
	return POWER_LEVELS[index]
end

local function wantsStowed(self: Reactor): boolean
	if self.pRadiatorsStowed then
		return self.pRadiatorsStowed.value == true
	end
	return false
end

-- ---------------------------------------------------------------------------
-- Thermodynamics
-- ---------------------------------------------------------------------------

-- A hotter core converts heat to output more effectively. This is the reason to run
-- the reactor hot instead of merely keeping it alive.
local function efficiencyFor(self: Reactor): number
	local fraction = math.clamp(self.temp / self.tempLimit, 0, 1)
	return self.efficiencyCold + (self.efficiencyHot - self.efficiencyCold) * fraction
end

-- Heat the reactor is producing, as a fraction of what full power produces.
local function heatIn(power: number): number
	return power / 100
end

-- Heat the radiators are shedding. Rises steeply with core temperature, scales with
-- surviving radiator area, and collapses to almost nothing when the panels are folded.
local function heatOut(self: Reactor): number
	local hot = math.clamp(self.temp / self.tempLimit, 0, 1)
	local full = self.capacity * self.rejectionAtFull * (hot ^ self.rejectionExponent)
	local folded = self.capacity * self.rejectionAtFull * self.stowedRejection
	return folded + (full - folded) * self.deployment
end

-- ---------------------------------------------------------------------------
-- Debris
-- ---------------------------------------------------------------------------
local function scheduleWave(self: Reactor)
	local interval = self.waveIntervalMin
		+ nextRandom(self) * self.waveIntervalSpread
		- self.damage * self.waveIntervalPerHit
	self.waveTimer = math.max(self.waveIntervalFloor, interval)
	self.warned = false
end

local function resolveWave(self: Reactor)
	-- Anything still unfolded gets torn up, in proportion to how exposed it was.
	if self.deployment > 0.01 then
		self.damage += 1
		self.capacity = math.max(
			self.radiatorCapacityFloor,
			self.capacity - self.radiatorLossPerHit * self.deployment
		)
		if self.tRadiatorHit then
			self.tRadiatorHit:fire()
		end
	elseif self.tWavePassed then
		self.tWavePassed:fire()
	end
	scheduleWave(self)
end

-- ---------------------------------------------------------------------------
-- Shift lifecycle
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

	local rank = 0
	for index, value in board do
		if value == final then
			rank = index
			break
		end
	end

	if self.pLastScore then
		self.pLastScore.value = final
	end
	if self.pLastRank then
		self.pLastRank.value = rank
	end
	if rank == 1 and self.runs > 1 and self.tNewRecord then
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

-- Forward-declared so startRun can push the new shift to the view model on the
-- same click, without waiting for the next frame.
local publish

local function startRun(self: Reactor)
	self.accumulator = 0
	self.isRunning = true
	self.timeLeft = self.runSeconds
	self.score = 0
	self.temp = self.tempStart
	self.tempDrift = 0
	self.capacity = 1
	self.deployment = 1
	self.shedding = 0
	self.output = 0
	self.damage = 0
	-- Park-Miller degenerates at 0, so keep the state in 1..modulus-1. Vary it per run
	-- so repeat plays during a demo are not identical.
	self.rngState = (math.floor(self.randomSeed) + self.runs * 7717) % (RNG_MODULUS - 1) + 1
	self.waveTimer = self.firstWaveSeconds
	self.warned = false
	-- A leftover fold toggle from the last shift would start folding the
	-- panels on frame one of the new one. Snap both controls back to cruise.
	if self.pPowerIndex then
		self.pPowerIndex.value = 2
	end
	if self.pRadiatorsStowed then
		self.pRadiatorsStowed.value = false
	end
	publish(self)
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

	-- Panels take time to fold and unfold, so committing to fold costs seconds at
	-- both ends.
	local travel = dt / math.max(0.05, self.deployTravelSeconds)
	if wantsStowed(self) then
		self.deployment = math.max(0, self.deployment - travel)
	else
		self.deployment = math.min(1, self.deployment + travel)
	end

	self.shedding = heatOut(self)
	self.tempDrift = (heatIn(power) - self.shedding) * self.thermalRate
	self.temp = math.max(0, self.temp + self.tempDrift * dt)

	if self.temp >= self.tempLimit then
		self.temp = self.tempLimit
		endRun(self, true)
		return
	end

	self.output = (power / 100) * self.maxOutputMW * efficiencyFor(self)
	self.score += self.output * self.scoreRate * dt

	self.waveTimer -= dt
	if not self.warned and self.waveTimer <= self.warningSeconds then
		self.warned = true
		if self.tWaveWarning then
			self.tWaveWarning:fire()
		end
	end
	if self.waveTimer <= 0 then
		resolveWave(self)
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

publish = function(self: Reactor)
	put(self.pTemperature, self.temp)
	put(self.pTemperatureDrift, self.tempDrift)
	put(self.pDangerZone, self.temp >= self.dangerFrom)
	put(self.pEfficiency, efficiencyFor(self))
	put(self.pHeadroom, math.clamp((self.tempLimit - self.temp) / self.tempLimit, 0, 1))
	put(self.pRadiatorCapacity, self.capacity)
	put(self.pDeployment, self.deployment)
	put(self.pStowed, wantsStowed(self))
	put(self.pShedding, self.shedding)
	put(self.pOutputMW, self.output)
	put(self.pScore, math.floor(self.score))
	put(self.pNextWaveIn, math.max(0, self.waveTimer))
	put(self.pWaveImminent, self.waveTimer <= self.warningSeconds)
	put(self.pDamageCount, self.damage)
	put(self.pTimeLeft, self.timeLeft)
	put(self.pRunning, self.isRunning)
	put(self.pRunsPlayed, self.runs)

	-- True when a field would currently catch the panels out. This is the single most
	-- useful warning light you can put on screen.
	put(self.pExposed, self.waveTimer <= self.warningSeconds and self.deployment > 0.01)

	if self.waveTimer <= self.warningSeconds then
		local elapsed = self.warningSeconds - self.waveTimer
		put(self.pWaveProximity, math.clamp(elapsed / math.max(0.001, self.warningSeconds), 0, 1))
	else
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
	local start = nil

	if vm then
		self.pPowerIndex = vm:getNumber("powerIndex")
		self.pRadiatorsStowed = vm:getBoolean("radiatorsStowed")

		self.pTemperature = vm:getNumber("temperature")
		self.pTemperatureDrift = vm:getNumber("temperatureDrift")
		self.pDangerZone = vm:getBoolean("dangerZone")
		self.pEfficiency = vm:getNumber("efficiency")
		self.pHeadroom = vm:getNumber("headroom")
		self.pRadiatorCapacity = vm:getNumber("radiatorCapacity")
		self.pDeployment = vm:getNumber("deployment")
		self.pStowed = vm:getBoolean("stowed")
		self.pShedding = vm:getNumber("shedding")
		self.pOutputMW = vm:getNumber("outputMW")
		self.pScore = vm:getNumber("score")
		self.pNextWaveIn = vm:getNumber("nextWaveIn")
		self.pWaveImminent = vm:getBoolean("waveImminent")
		self.pWaveProximity = vm:getNumber("waveProximity")
		self.pExposed = vm:getBoolean("exposed")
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

		self.tRadiatorHit = vm:getTrigger("radiatorHit")
		self.tMeltdown = vm:getTrigger("meltdown")
		self.tRunEnded = vm:getTrigger("runEnded")
		self.tNewRecord = vm:getTrigger("newRecord")
		self.tWaveWarning = vm:getTrigger("waveWarning")
		self.tWavePassed = vm:getTrigger("wavePassed")

		start = vm:getTrigger("startRun")
		if start then
			start:addListener(self, startRun)
		end
	end

	-- A file with no Start button (the day-one temperature-bar spike) should
	-- begin a shift on its own so something visibly happens. Once startRun
	-- exists, wait for it — that is how the menu and results screens work.
	if start then
		self.temp = self.tempStart
		self.tempDrift = 0
		self.timeLeft = self.runSeconds
		self.capacity = 1
		self.deployment = 1
		self.shedding = 0
		self.output = 0
		self.score = 0
		self.damage = 0
		self.waveTimer = self.firstWaveSeconds
		self.warned = false
		publish(self)
	else
		startRun(self)
	end
	return true
end

-- Advance in fixed steps rather than by raw frame time, so the game plays the same on
-- a 60Hz and a 120Hz screen and a stalled frame cannot make it lurch. This is the
-- pattern from Rive's "Fixed-Step Advance" docs.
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

		-- ---- Shift ----
		-- 75 seconds suits a demo: long enough to have a story, short enough that
		-- people will queue for another go.
		runSeconds = 75,
		fixedStep = 1 / 60,
		randomSeed = 12345,

		-- ---- Output ----
		maxOutputMW = 1200,
		scoreRate = 0.6,
		efficiencyCold = 0.55,
		efficiencyHot = 1.0,

		-- ---- Core and radiators ----
		tempStart = 40,
		tempLimit = 100,
		dangerFrom = 82,
		-- Under 1, so full power always outruns the radiators.
		rejectionAtFull = 0.85,
		rejectionExponent = 1.5,
		stowedRejection = 0.05,
		deployTravelSeconds = 1.2,
		-- Sets the tempo. Higher means the core reacts faster and the player has less
		-- time to think.
		thermalRate = 10,

		-- ---- Debris ----
		firstWaveSeconds = 13,
		waveIntervalMin = 13,
		waveIntervalSpread = 5,
		waveIntervalPerHit = 0.8,
		waveIntervalFloor = 8,
		warningSeconds = 5,
		radiatorLossPerHit = 0.2,
		radiatorCapacityFloor = 0.3,

		-- ---- Internal state ----
		accumulator = 0,
		rngState = 12345,
		isRunning = false,
		timeLeft = 0,
		score = 0,
		temp = 40,
		tempDrift = 0,
		capacity = 1,
		deployment = 1,
		shedding = 0,
		output = 0,
		damage = 0,
		waveTimer = 0,
		warned = false,
		leaderboard = {},
		runs = 0,

		pPowerIndex = nil,
		pRadiatorsStowed = nil,
		pTemperature = nil,
		pTemperatureDrift = nil,
		pDangerZone = nil,
		pEfficiency = nil,
		pHeadroom = nil,
		pRadiatorCapacity = nil,
		pDeployment = nil,
		pStowed = nil,
		pShedding = nil,
		pOutputMW = nil,
		pScore = nil,
		pNextWaveIn = nil,
		pWaveImminent = nil,
		pWaveProximity = nil,
		pExposed = nil,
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
		tRadiatorHit = nil,
		tMeltdown = nil,
		tRunEnded = nil,
		tNewRecord = nil,
		tWaveWarning = nil,
		tWavePassed = nil,
	}
end
