-- learn/2-heat-and-power.luau
--
-- Stage 2 — time steps. Power makes heat.
--
--   luau learn/2-heat-and-power.luau
--
-- A game is a loop: look at the controls, update the world by a little bit
-- of time, repeat. The little bit is `dt` (delta time), in seconds.
--
-- Rule 1 of SCRAM: more reactor power means more heat. There are no
-- radiators yet, so the core only climbs. That is enough to get a
-- meltdown, which is already a game — last as long as you can.

local TEMP_LIMIT = 100
local TEMP_START = 40
local THERMAL_RATE = 10 -- how fast the core reacts. Higher = twitchier.

local function newShip()
	return {
		temp = TEMP_START,
		power = 75,
		running = true,
		seconds = 0,
	}
end

-- Heat the reactor is producing, as a fraction of what full power produces.
-- 25% power -> 0.25, 100% power -> 1.0.
local function heatIn(power)
	return power / 100
end

-- Advance the world by `dt` seconds. This is the heart of every later stage.
local function step(self, dt)
	if not self.running then
		return
	end

	self.seconds += dt

	-- No radiators yet, so nothing is leaving. The core just climbs.
	local drift = heatIn(self.power) * THERMAL_RATE
	self.temp += drift * dt

	if self.temp >= TEMP_LIMIT then
		self.temp = TEMP_LIMIT
		self.running = false
	end
end

local function describe(self)
	return string.format("t=%5.1fs  power=%3d%%  temp=%5.1f", self.seconds, self.power, self.temp)
end

-- Run a ship at a fixed power and print every second until it melts or
-- we hit the time cap.
local function runUntilMelt(power, maxSeconds)
	local ship = newShip()
	ship.power = power
	print(string.format("--- holding %d%% ---", power))
	print(describe(ship))
	while ship.running and ship.seconds < maxSeconds do
		step(ship, 1)
		-- Print every 2 seconds so the table stays readable.
		if ship.seconds % 2 == 0 or not ship.running then
			print(describe(ship))
		end
		if not ship.running then
			print(string.format("MELTDOWN at t=%.1fs  (power was %d%%)", ship.seconds, ship.power))
			break
		end
	end
	if ship.running then
		print("still alive at the time cap")
	end
	print("")
	return ship
end

runUntilMelt(25, 20)
runUntilMelt(100, 20)

-- At 100% with no radiators, heatIn is 1.0 and drift is 10 points/sec.
-- From 40 to 100 is 60 points, so it should melt in 6 seconds.
local probe = newShip()
probe.power = 100
for _ = 1, 6 do
	step(probe, 1)
end
assert(probe.running == false, "100% with no radiators should melt in 6 seconds")
assert(probe.temp == TEMP_LIMIT, "temp should clamp at the limit")
print("checks passed")

-- ---------------------------------------------------------------------------
-- Exercises
--
-- 1. At 25% power, how many seconds to melt from 40? Work it out on paper
--    (drift = 0.25 * 10 = 2.5 per second, 60 points to climb), then change
--    `runUntilMelt(25, 20)` to a higher cap and confirm.
--
-- 2. Change `THERMAL_RATE` to 20 and run again. What happened to the 100%
--    run? This is the number you will later tune in Rive's inspector
--    without touching code.
--
-- 3. Add a `self.power = 25` assignment inside `step` when `self.temp`
--    crosses 80 — an automatic scram. Does the 100% ship now survive the
--    20 second cap? (You can remove this after; it is not in the real game.
--    The real game lets you scram by moving the switch yourself.)
