-- learn/0-hello.luau
--
-- Stage 0 — prove you can run code.
--
--   luau learn/0-hello.luau
--
-- Luau is a dialect of Lua. A file is just a list of statements that run
-- from top to bottom. `--` starts a comment; the computer ignores it.

print("hello from luau")

local x = 2 + 2
print("two plus two is", x)

-- `local` means "this name only exists in this file." Without it, you create
-- a global, which is how programs accidentally stomp on each other. Use
-- `local` every time until you have a reason not to.

local function double(n)
	return n * 2
end

print("double 7 is", double(7))

-- Decisions. Note `~=` for "not equal" (not `!=`), and `then` / `end`.
local heat = 40
if heat < 50 then
	print("the core is cool")
elseif heat < 90 then
	print("the core is warm")
else
	print("the core is in the red")
end

-- A table is Luau's one container. Other languages split "list" and
-- "object" into different types. Here both are a table.
local scores = { 10, 20, 30 } -- used as a list; index 1 is 10, not 0
local ship = { name = "SCRAM", temp = 40 } -- used as a record

print("first score is", scores[1])
print("the ship is at", ship.temp)

-- ---------------------------------------------------------------------------
-- Exercises (do these before stage 1)
--
-- 1. Change `x` so the program prints `two plus two is 10`. Yes, that is a
--    lie. The point is: edit, run, see the new output. That loop is the
--    whole job.
--
-- 2. Add a function `asPercent(n)` that returns a string like "40%".
--    `tostring(n)` turns a number into text. `..` glues strings together:
--        return tostring(n) .. "%"
--    Print `asPercent(ship.temp)`.
--
-- 3. Set `heat = 95` and run again. Which branch printed? Why?
