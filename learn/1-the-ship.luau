-- learn/1-the-ship.luau
--
-- Stage 1 — an object is a table.
--
--   luau learn/1-the-ship.luau
--
-- In your OOP class this was a class with fields and a constructor.
-- Luau has no `class` keyword. You make a table, and you write functions
-- that take that table as `self` — the same role as `this`.

local function newShip()
	-- This is the constructor. It returns a fresh table every time you call
	-- it, so two ships do not share temperature.
	return {
		temp = 40,
		power = 75,
		score = 0,
		running = true,
	}
end

-- A method: the first argument is the instance. By convention we call it
-- `self`. Nothing magical — it is just a function.
local function describe(self)
	return "power "
		.. tostring(self.power)
		.. "%  temp "
		.. tostring(self.temp)
		.. "  score "
		.. tostring(self.score)
end

local function setPower(self, power)
	-- Only the four switch positions exist in the real game.
	if power == 25 or power == 50 or power == 75 or power == 100 then
		self.power = power
	else
		print("ignored power", power, "(use 25, 50, 75, or 100)")
	end
end

local ship = newShip()
print("new ship:", describe(ship))

setPower(ship, 100)
print("after setting 100:", describe(ship))

setPower(ship, 80)
print("after setting 80:", describe(ship))

-- Two instances. If this still feels like `new Thing()`, that is because
-- it is the same idea.
local other = newShip()
print("second ship is still at", other.temp, "(first is at", ship.temp, ")")

-- A tiny check so you know the file is doing what it claims.
assert(ship.power == 100, "setPower should have accepted 100")
assert(other.power == 75, "the second ship should not share power with the first")
assert(ship.temp == other.temp, "both start at the same temperature")
print("checks passed")

-- ---------------------------------------------------------------------------
-- Exercises
--
-- 1. Add a field `name` to the table `newShip` returns. Print it from
--    `describe`. Give the two ships different names when you construct
--    them — that means `newShip` will need an argument.
--
-- 2. Write `local function shutdown(self)` that sets `running = false`.
--    Call it on `ship`, then print both ships and confirm only one stopped.
--
-- 3. In your own words (a comment at the bottom of this file): what is the
--    difference between `ship.temp` and `temp`? When would a program using
--    a bare `temp` go wrong?
