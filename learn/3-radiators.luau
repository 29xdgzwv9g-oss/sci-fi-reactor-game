-- learn/3-radiators.luau
--
-- Stage 3 — the only way to shed heat in vacuum is to radiate it.
--
--   luau learn/3-radiators.luau
--
-- Rule 3 of SCRAM: radiators work harder when the core is hot, so every
-- power setting settles at its own temperature. At full power the reactor
-- makes more heat than the radiators can ever shed, so 100% is a burst,
-- not a setting.
--
-- `deployment` is 0 (folded against the hull) to 1 (fully out). Folding
-- takes time, so you commit before the debris arrives — that comes in
-- stage 4.

local TEMP_LIMIT = 100
local TEMP_START = 40
local THERMAL_RATE = 10
local REJECTION_AT_FULL = 0.85 -- even healthy panels cannot keep up with 100%
local REJECTION_EXPONENT = 1.5 -- how steeply shedding climbs with temperature
local STOWED_REJECTION = 0.05 -- what folded panels still manage, through the hull
local DEPLOY_TRAVEL = 1.2 -- seconds to fold or unfold

local function newShip()
	return {
		temp = TEMP_START,
		power = 75,
		capacity = 1, -- surviving panel area. 1 = undamaged. Stage 4 will chip this.
		deployment = 1, -- 1 = out, 0 = folded
		wantFolded = false,
		running = true,
		seconds = 0,
	}
end

local function heatIn(power)
	return power / 100
end

-- Heat the radiators are shedding, as a fraction of what full power produces.
-- Read this as: surviving area * how good the panels are * how hot the core is,
-- then mix between "fully out" and "folded" by how far the panels have travelled.
local function heatOut(self)
	local hot = math.clamp(self.temp / TEMP_LIMIT, 0, 1)
	local full = self.capacity * REJECTION_AT_FULL * (hot ^ REJECTION_EXPONENT)
	local folded = self.capacity * REJECTION_AT_FULL * STOWED_REJECTION
	return folded + (full - folded) * self.deployment
end

local function step(self, dt)
	if not self.running then
		return
	end
	self.seconds += dt

	-- Panels take time to move. `wantFolded` is the switch; `deployment` is
	-- where they actually are.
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
	end
end

local function describe(self)
	local panels = if self.deployment > 0.95 then "OUT" elseif self.deployment < 0.05 then "FOLDED" else "MOVING"
	return string.format(
		"t=%5.1fs  power=%3d%%  temp=%5.1f  panels=%-6s  shed=%.2f",
		self.seconds,
		self.power,
		self.temp,
		panels,
		heatOut(self)
	)
end

-- Hold a power setting with the panels out until the temperature stops
-- moving (or it melts). That settled number is the whole difficulty curve.
local function settle(power)
	local ship = newShip()
	ship.power = power
	local last = -1
	while ship.running and ship.seconds < 40 do
		step(ship, 0.25)
		if math.abs(ship.temp - last) < 0.05 then
			break
		end
		last = ship.temp
	end
	return ship
end

print("where each power setting settles, panels out, undamaged ship:")
for _, power in { 25, 50, 75, 100 } do
	local ship = settle(power)
	if ship.running then
		print(string.format("  %3d%%  ->  temp %.0f", power, ship.temp))
	else
		print(string.format("  %3d%%  ->  MELTS", power))
	end
end
print("")

-- Fold while holding 75%: shedding collapses, so the core should start climbing.
print("--- 75% power, then fold at t=8 ---")
local demo = newShip()
demo.power = 75
for _ = 1, 8 do
	step(demo, 1)
end
print(describe(demo))
demo.wantFolded = true
for _ = 1, 6 do
	step(demo, 1)
	print(describe(demo))
	if not demo.running then
		print("MELTDOWN — folded while still running hot, with nowhere to put the heat")
		break
	end
end

local cruise = settle(75)
assert(cruise.running, "75% should be a sustainable cruise")
assert(cruise.temp > 80, "75% should sit in the red (that is the point)")
local burst = settle(100)
assert(burst.running == false, "100% should outrun the radiators")
print("\nchecks passed")

-- ---------------------------------------------------------------------------
-- Exercises
--
-- 1. Look at the settle table. Why is 50% cooler than 75% even though the
--    panels are the same? (Hint: heatIn grew, heatOut only grows once the
--    core is hotter — they meet at a new point.)
--
-- 2. Set `REJECTION_AT_FULL = 1.2` and run again. 100% will now settle
--    instead of melting. You just deleted the reason 100% is a burst.
--    Put it back.
--
-- 3. The fold demo melted because you folded while still at 75%. Copy the
--    demo, but set `demo.power = 25` in the same moment you set
--    `wantFolded = true`. Does it still melt? That is the whole rhythm:
--    throttle down, then fold.
--
-- 4. (Optional) Set `demo.capacity = 0.6` at the start of the fold demo
--    (a ship that has already lost panels). Does 75% still settle, or
--    does it melt? This is stage 4's whole threat.
