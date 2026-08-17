-- learn/5-the-game.luau
--
-- Stage 5 — a whole shift. This is the game.
--
--   luau learn/5-the-game.luau
--   luau learn/5-the-game.luau -a timid
--   luau learn/5-the-game.luau -a greedy
--   luau learn/5-the-game.luau -a demo
--   luau learn/5-the-game.luau -a check
--   luau learn/5-the-game.luau -a 100 100 75 fold 25 25 25 out 75
--
-- Luau's command-line tool cannot read the keyboard, so you "play" by
-- giving it a list of commands. Each command is one second. Edit the
-- COMMANDS table below, or pass commands after `-a`.
--
-- Commands:
--   25 50 75 100   set reactor power
--   fold           start folding the panels
--   out            start unfolding
--   wait           do nothing this second (power and fold stay as they were)
--
-- Rule 2, the one we have been missing: a hot core is a MORE efficient
-- core. Heat is money, right up until 100.

local TEMP_LIMIT = 100
local TEMP_START = 40
local THERMAL_RATE = 10
local REJECTION_AT_FULL = 0.85
local REJECTION_EXPONENT = 1.5
local STOWED_REJECTION = 0.05
local DEPLOY_TRAVEL = 1.2
local FIRST_WAVE = 13
local WAVE_GAP = 15
local LOSS_PER_HIT = 0.2
local CAPACITY_FLOOR = 0.3
local MAX_OUTPUT = 1200
local SCORE_RATE = 0.6
local EFFICIENCY_COLD = 0.55
local EFFICIENCY_HOT = 1.0
local RUN_SECONDS = 40 -- the Rive game is 75; 40 is enough to feel a shift

local function newShip()
	return {
		temp = TEMP_START,
		power = 75,
		capacity = 1,
		deployment = 1,
		wantFolded = false,
		running = true,
		melted = false,
		seconds = 0,
		waveIn = FIRST_WAVE,
		hits = 0,
		score = 0,
		output = 0,
	}
end

local function heatIn(power)
	return power / 100
end

local function heatOut(self)
	local hot = math.clamp(self.temp / TEMP_LIMIT, 0, 1)
	local full = self.capacity * REJECTION_AT_FULL * (hot ^ REJECTION_EXPONENT)
	local folded = self.capacity * REJECTION_AT_FULL * STOWED_REJECTION
	return folded + (full - folded) * self.deployment
end

-- A heat engine gets more efficient as its hot side gets hotter.
-- At temp 0 you keep 55% of output; at the limit you keep 100%.
local function efficiency(self)
	local fraction = math.clamp(self.temp / TEMP_LIMIT, 0, 1)
	return EFFICIENCY_COLD + (EFFICIENCY_HOT - EFFICIENCY_COLD) * fraction
end

local function resolveWave(self)
	if self.deployment > 0.01 then
		self.hits += 1
		self.capacity = math.max(CAPACITY_FLOOR, self.capacity - LOSS_PER_HIT * self.deployment)
	end
	self.waveIn = WAVE_GAP
end

local function step(self, dt)
	if not self.running then
		return
	end
	self.seconds += dt
	if self.seconds >= RUN_SECONDS then
		self.seconds = RUN_SECONDS
		self.running = false
		return
	end

	local travel = dt / DEPLOY_TRAVEL
	if self.wantFolded then
		self.deployment = math.max(0, self.deployment - travel)
	else
		self.deployment = math.min(1, self.deployment + travel)
	end

	local drift = (heatIn(self.power) - heatOut(self)) * THERMAL_RATE
	self.temp = math.max(0, self.temp + drift * dt)
	if self.temp >= TEMP_LIMIT then
		self.temp = TEMP_LIMIT
		self.running = false
		self.melted = true
		return
	end

	self.output = (self.power / 100) * MAX_OUTPUT * efficiency(self)
	self.score += self.output * SCORE_RATE * dt

	self.waveIn -= dt
	if self.waveIn <= 0 then
		resolveWave(self)
	end
end

local function apply(self, command)
	if command == "25" or command == "50" or command == "75" or command == "100" then
		self.power = tonumber(command)
	elseif command == "fold" then
		self.wantFolded = true
	elseif command == "out" then
		self.wantFolded = false
	elseif command == "wait" or command == nil or command == "" then
		-- hold current controls
	else
		print("unknown command:", command)
	end
end

local function bar(value, maxValue, width)
	local filled = math.floor(math.clamp(value / maxValue, 0, 1) * width)
	return string.rep("#", filled) .. string.rep(".", width - filled)
end

local function describe(self)
	local panels = if self.deployment > 0.95 then "OUT" elseif self.deployment < 0.05 then "FOLDED" else "MOVING"
	local exposed = self.waveIn <= 5 and self.deployment > 0.01
	local alarm = if exposed then "  !! EXPOSED" else ""
	return string.format(
		"t=%4.0f/%d  score=%6.0f  temp=%5.1f [%s]  %s area=%3.0f%%  wave=%4.0fs  pwr=%3d%%  eff=%.2f%s",
		self.seconds,
		RUN_SECONDS,
		self.score,
		self.temp,
		bar(self.temp, TEMP_LIMIT, 20),
		panels,
		self.capacity * 100,
		math.max(0, self.waveIn),
		self.power,
		efficiency(self),
		alarm
	)
end

-- Build a list like {"100","100","100"} from ("100", 3).
local function hold(command, seconds)
	local list = {}
	for _ = 1, seconds do
		table.insert(list, command)
	end
	return list
end

-- Glue several lists into one playbook.
local function join(...)
	local out = {}
	for i = 1, select("#", ...) do
		local piece = select(i, ...)
		for _, command in piece do
			table.insert(out, command)
		end
	end
	return out
end

-- ---------------------------------------------------------------------------
-- Playbooks. Edit YOURS, then run the file with no arguments.
-- ---------------------------------------------------------------------------

-- A first try: cruise at 75%, fold a little late. Survives, takes a scrape.
-- Beat it by folding earlier (see DEMO).
local YOURS = join(
	hold("75", 8),
	hold("25", 2),
	hold("fold", 1),
	hold("25", 5),
	hold("out", 1),
	hold("75", 8),
	hold("25", 2),
	hold("fold", 1),
	hold("25", 5),
	hold("out", 1),
	hold("75", 12)
)

local TIMID = hold("25", RUN_SECONDS)
local GREEDY = hold("100", RUN_SECONDS)

-- Cruise at 75%, fold with enough lead that the panels are actually in.
-- Used by ` -a demo`.
local DEMO = join(
	hold("75", 8),
	hold("25", 1),
	hold("fold", 1),
	hold("25", 4),
	hold("out", 1),
	hold("75", 8),
	hold("25", 1),
	hold("fold", 1),
	hold("25", 4),
	hold("out", 1),
	hold("75", 20)
)

local function play(commands, silent)
	local ship = newShip()
	if not silent then
		print(describe(ship))
	end
	for _, command in commands do
		if not ship.running then
			break
		end
		apply(ship, command)
		step(ship, 1)
		if not silent then
			print(describe(ship))
		end
	end
	-- If the playbook is shorter than the shift, keep holding the last controls.
	while ship.running do
		step(ship, 1)
		if not silent then
			print(describe(ship))
		end
	end
	local ending = if ship.melted then "MELTDOWN" else "SHIFT OVER"
	if not silent then
		print(string.format(
			"%s  score=%d  hits=%d  capacity=%.0f%%  final temp=%.0f",
			ending,
			math.floor(ship.score),
			ship.hits,
			ship.capacity * 100,
			ship.temp
		))
	end
	return ship
end

local function check()
	local timid = play(TIMID, true)
	local greedy = play(GREEDY, true)
	local demo = play(DEMO, true)
	print(string.format("timid  score=%d  melted=%s  hits=%d", math.floor(timid.score), tostring(timid.melted), timid.hits))
	print(string.format("greedy score=%d  melted=%s  hits=%d", math.floor(greedy.score), tostring(greedy.melted), greedy.hits))
	print(string.format("demo   score=%d  melted=%s  hits=%d", math.floor(demo.score), tostring(demo.melted), demo.hits))
	assert(timid.melted == false, "hiding at 25% should survive")
	assert(greedy.melted == true, "holding 100% should melt")
	assert(demo.melted == false, "the demo playbook should survive")
	assert(demo.score > timid.score * 1.4, "playing properly should beat hiding")
	print("checks passed")
end

local args = { ... }
local mode = args[1]

if mode == "check" then
	check()
elseif mode == "timid" then
	play(TIMID)
elseif mode == "greedy" then
	play(GREEDY)
elseif mode == "demo" then
	play(DEMO)
elseif #args > 0 then
	play(args)
else
	print("Playing YOURS (the COMMANDS table in this file). Try -a demo, -a timid, -a greedy.\n")
	play(YOURS)
end

-- ---------------------------------------------------------------------------
-- Exercises
--
-- 1. Run `luau learn/5-the-game.luau -a check`. You should see timid
--    survive, greedy melt, demo beat timid. If that fails, you changed a
--    constant by accident — diff against git.
--
-- 2. Run `-a timid`, then `-a greedy`, then `-a demo`. Watch `eff=` on
--    the demo run: it climbs as the core climbs. That is why you run hot.
--
-- 3. Edit YOURS. Beat the demo score without melting. That is the game.
--    Hint: DEMO cruises at 75%. Short bursts of 100% between fields pay,
--    but only if you cool off before you fold. After the last field
--    (~t=28) panels you will not need again are not worth saving.
--
-- 4. Set `EFFICIENCY_HOT = EFFICIENCY_COLD` and run `-a demo` vs a version
--    that cruises cooler (hold 50% between folds). The gap shrinks but
--    does not vanish: a hotter ceiling also lets you hold a higher power
--    setting for longer. Put the constant back.
--
-- 5. You are ready for `learn/6-rive.md`. Do not open the Rive script
--    until you can explain, out loud, why folding while still at 100%
--    cooks the core.
