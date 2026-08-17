-- learn/4-debris.luau
--
-- Stage 4 — debris shreds radiators. Fold or lose them.
--
--   luau learn/4-debris.luau
--
-- Rule 4 of SCRAM: fields arrive on a schedule you can see. Folded panels
-- are safe, and they shed almost nothing, so you throttle down before you
-- fold. Taking a hit is not instant death — it permanently lowers
-- `capacity`, which makes every remaining setting hotter.

local TEMP_LIMIT = 100
local TEMP_START = 40
local THERMAL_RATE = 10
local REJECTION_AT_FULL = 0.85
local REJECTION_EXPONENT = 1.5
local STOWED_REJECTION = 0.05
local DEPLOY_TRAVEL = 1.2
local FIRST_WAVE = 13 -- seconds to the first field
local WAVE_GAP = 15 -- later fields (the real script rolls 13–18)
local LOSS_PER_HIT = 0.2
local CAPACITY_FLOOR = 0.3

local function newShip()
	return {
		temp = TEMP_START,
		power = 75,
		capacity = 1,
		deployment = 1,
		wantFolded = false,
		running = true,
		seconds = 0,
		waveIn = FIRST_WAVE,
		hits = 0,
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

local function resolveWave(self)
	-- Anything still unfolded gets torn up, in proportion to how exposed it was.
	if self.deployment > 0.01 then
		self.hits += 1
		self.capacity = math.max(CAPACITY_FLOOR, self.capacity - LOSS_PER_HIT * self.deployment)
		print(string.format("  >> HIT  capacity now %.0f%%", self.capacity * 100))
	else
		print("  >> field passed, panels were in")
	end
	self.waveIn = WAVE_GAP
end

local function step(self, dt)
	if not self.running then
		return
	end
	self.seconds += dt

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
		return
	end

	self.waveIn -= dt
	if self.waveIn <= 0 then
		resolveWave(self)
	end
end

local function describe(self)
	local panels = if self.deployment > 0.95 then "OUT" elseif self.deployment < 0.05 then "FOLDED" else "MOVING"
	return string.format(
		"t=%5.1fs  pwr=%3d%%  temp=%5.1f  panels=%-6s  area=%3.0f%%  wave=%.0fs",
		self.seconds,
		self.power,
		self.temp,
		panels,
		self.capacity * 100,
		math.max(0, self.waveIn)
	)
end

-- Two shifts. Same power. One never folds; one folds three seconds out.
local function run(label, foldLead, seconds)
	print("--- " .. label .. " ---")
	local ship = newShip()
	ship.power = 50 -- 50% survives a hit; 75% on a shredded ship does not
	for _ = 1, seconds do
		if foldLead ~= nil then
			ship.wantFolded = ship.waveIn <= foldLead
		end
		step(ship, 1)
		if ship.seconds % 4 == 0 or ship.waveIn > WAVE_GAP - 0.01 or not ship.running then
			print(describe(ship))
		end
		if not ship.running then
			break
		end
	end
	print(string.format("result: hits=%d  capacity=%.0f%%  temp=%.0f  %s\n",
		ship.hits, ship.capacity * 100, ship.temp, if ship.running then "alive" else "dead"))
	return ship
end

local never = run("never fold, hold 50%", nil, 40)
local folded = run("fold 3 seconds before each field, hold 50%", 3, 40)

assert(never.hits >= 2, "sitting with panels out should take hits")
assert(folded.hits == 0, "folding 3s out should miss both fields")
assert(folded.capacity > never.capacity, "the ship that folded should have more panel area left")
print("checks passed")

-- ---------------------------------------------------------------------------
-- Exercises
--
-- 1. Why `foldLead = 3`, not 1? Folding takes 1.2 seconds (`DEPLOY_TRAVEL`).
--    If you flip the switch 1 second out, the panels are still part-way
--    out when the field hits, and you lose a fraction of a panel. Try
--    `run("fold 1s out", 1, 40)` and compare `capacity` to the 3-second run.
--
-- 2. Change the never-fold run to `ship.power = 75`. It will probably
--    melt after the first hit. That is the difficulty ramp: damage does
--    not make the waves harder, it takes settings away from you.
--
-- 3. The real game shows `exposed` — a field is close AND the panels are
--    still out. Add a print when `self.waveIn <= 5 and self.deployment > 0.01`.
--    That one light prevents almost every death that feels unfair.
