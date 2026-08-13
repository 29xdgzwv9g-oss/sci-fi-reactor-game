# Understanding the reactor script, line by line

A guide to `rive/reactor_sim.luau` written for someone who hasn't programmed before. It
teaches you Luau using this one file as the material, so by the end you should be able to
delete the file and write your own version — which is the goal.

Work through it with the file open beside you. Every code block here is quoted from the
real file with its line numbers, so you can always find what's being discussed.

---

## Part 0 — Get to where you can run code

Before reading any code, get to a place where you can *run* it. Reading programming
without running it is like reading sheet music without a piano.

1. Download the `luau` binary from
   [the Luau releases page](https://github.com/luau-lang/luau/releases). It's a single
   file, no installer. Get the one for your operating system and unzip it.
2. Make a file called `hello.luau` with this in it:

```lua
print("hello")
local x = 2 + 2
print("two plus two is", x)
```

3. In a terminal, run `luau hello.luau`. You should see `hello` and
   `two plus two is 4`.

That's it. You now have a way to try any idea in about ten seconds, which is the single
most useful thing you can have while learning. **Use it constantly while reading this
document.** When you hit something you don't believe, write four lines and prove it.

The official [introduction to Luau](https://luau.org/getting-started/) is short and worth
skimming now. For fuller reference, Roblox's [Luau documentation](https://create.roblox.com/docs/luau)
is the most beginner-friendly writing on the language — ignore the Roblox-specific parts
about game objects, the language material all applies.

---

## Part 1 — What kind of thing is this file?

A Rive Node script is a **module**: a file that hands something back to whoever loads it.
The very last thing in our file is:

```512:515:rive/reactor_sim.luau
return function(): Node<Reactor>
	return {
		init = init,
		advance = advance,
```

Read that as: *"this file hands back a function. When Rive calls that function, it hands
back a table containing everything the script needs."*

Two ideas there, and they're the two biggest ideas in the file.

**A table is Luau's one container.** Other languages have separate types for lists,
dictionaries, objects, and records. Luau has tables for all of it. Curly braces make one:

```lua
local scores = { 10, 20, 30 }        -- used as a list
local ship = { name = "Rocinante", fuel = 80 }  -- used as a record
print(scores[1])   -- 10  (lists start at 1 in Luau, not 0)
print(ship.fuel)   -- 80
print(#scores)     -- 3   (# means "how many items")
```

Lists starting at **1** rather than 0 is unusual and will trip you up at least once.

**A function can be a value.** `init = init` inside that table is putting a function into
a table, the same way you'd put a number in. Rive later reaches into the table, finds the
thing called `init`, and calls it. That's how Rive knows what to run.

### The four lifecycle functions

Rive will call these if it finds them. We use two:

| Function | When Rive calls it | What we do with it |
|---|---|---|
| `init` | once, at the start | find the view model properties and remember them |
| `advance` | every single frame | move the simulation forward, publish the results |
| `update` | when an inspector input changes | not used |
| `draw` | every frame, for custom drawing | not used — our visuals are artwork |

So the whole file is really: *set up once, then do a bit of work every frame, forever.*

---

## Part 2 — The Luau you need, all of it

Everything in the file is built from the following. There isn't a hidden second half of
the language you're missing.

### Comments

```lua
-- two dashes make the rest of the line a note to humans
```

The first line of our file is `--!nonstrict`. That looks like a comment and it is, but
Luau reads it as an instruction: *check my types, but don't be strict about it.* You can
also write `--!strict` for maximum checking. Non-strict is right for us because Rive's own
types aren't visible when you run the file outside the editor.

### Variables

```lua
local temperature = 40
```

`local` means "this name exists only in here." Always use it. Leaving it off makes a
*global*, which is visible everywhere and a common source of bugs where two bits of code
accidentally share a name.

Values can be numbers, strings (`"text"`), booleans (`true`/`false`), tables, functions,
or `nil`, which means *nothing here*.

### Doing arithmetic

```lua
local a = 10 + 3   -- 13
local b = 10 - 3   -- 7
local c = 10 * 3   -- 30
local d = 10 / 3   -- 3.333...
local e = 10 % 3   -- 1     remainder after dividing
local f = 10 ^ 3   -- 1000  ten to the power of three
```

Both `%` and `^` appear in our file and both matter. `^` is the exponent that creates the
radiator curve, and `%` keeps the random number generator in range.

Luau also has shorthand for changing a variable:

```lua
score += 100   -- same as score = score + 100
timeLeft -= dt -- same as timeLeft = timeLeft - dt
```

### Making decisions

```lua
if temperature > 90 then
	print("too hot")
elseif temperature < 20 then
	print("too cold")
else
	print("fine")
end
```

Every block ends with `end`. Luau has no curly braces or meaningful indentation for this —
you indent for your own readability, but `end` is what actually closes the block.

`and`, `or` and `not` combine conditions:

```lua
if isRunning and not isPaused then ... end
```

### Repeating things

A `while` loop repeats as long as something stays true:

```lua
while accumulator >= dt do
	accumulator -= dt
end
```

Be careful: if the condition never becomes false, your program hangs forever. Our
`advance` guards against exactly that, which we'll come to.

A `for ... in` loop walks through a table:

```lua
for index, value in scores do
	print(index, value)
end
```

Luau lets you write that without `ipairs`/`pairs`, which you'll see in older Lua examples.

### Functions

```lua
local function double(x: number): number
	return x * 2
end

print(double(21))  -- 42
```

The `: number` bits are **type annotations**. `x: number` says "x should be a number", and
the `: number` after the brackets says "this function hands back a number". They're
optional — the code runs the same without them — but they let the editor catch you passing
the wrong kind of thing, which is genuinely useful when you have thirty-odd properties
flying around.

### The `self` convention

You'll see almost every function in our file take a first parameter called `self`:

```194:197:rive/reactor_sim.luau
local function nextRandom(self: Reactor): number
	self.rngState = (self.rngState * RNG_MULTIPLIER) % RNG_MODULUS
	return self.rngState / RNG_MODULUS
end
```

`self` is that big table Rive created from our factory. It holds every setting and every
piece of live state. Passing it into each function is how the functions all work on the
same reactor. There's nothing magic about the name — it's a convention, and Rive's own
examples use it.

Notice also `self.rngState = ...` on the left of the `=`. Tables are the one place Luau
lets you store something that outlives a single function call. Every value that has to
survive from one frame to the next lives on `self`.

---

## Part 3 — Walking the file

### Lines 1–87: the comment block

Nothing executes here. It's the four rules of the game and the list of every view model
property, so that someone opening the file cold — including you in a fortnight — knows
what it expects from Rive. When you write your own version, keep this habit. It costs
nothing and it's the difference between a file you can come back to and one you can't.

### Lines 90–92: constants

```90:92:rive/reactor_sim.luau
local POWER_LEVELS = { 25, 50, 75, 100 }
local MAX_CATCHUP_STEPS = 5
local LEADERBOARD_SIZE = 3
```

Three values that never change during play. The ALL-CAPS naming is a convention meaning
"this is a fixed constant, not something that varies." `POWER_LEVELS` is a list, so
`POWER_LEVELS[1]` is 25 and `POWER_LEVELS[4]` is 100.

### Lines 94–186: `export type Reactor`

This is the longest block in the file and it *does nothing at all* when the game runs.
It's a description, for the type checker, of what's allowed to be on that `self` table.

```lua
export type Reactor = {
	runSeconds: Input<number>,
	temp: number,
	...
}
```

Two kinds of entry in there:

- `Input<number>` — a number that Rive shows as an editable field in the inspector. The
  angle brackets are a *generic*: `Input` is "an editable input of some type", and
  `<number>` fills in which type. You'll also see `Node<Reactor>` and `Property<number>`.
- plain `number`, `boolean` or `any` — ordinary internal state.

`any` means "I'm not telling you what this is." We use it for the cached Rive properties
because their real types only exist inside the Rive editor.

You could delete this whole block and the game would run identically. Keep it: it's what
makes the editor tell you that you typed `self.tmep` instead of `self.temp`.

### Lines 188–197: random numbers

We generate our own random numbers instead of using a built-in, for two reasons: repeat
plays during a demo shouldn't be identical, but a *test* needs to be able to replay the
exact same debris pattern to compare two strategies fairly.

```194:197:rive/reactor_sim.luau
local function nextRandom(self: Reactor): number
	self.rngState = (self.rngState * RNG_MULTIPLIER) % RNG_MODULUS
	return self.rngState / RNG_MODULUS
end
```

The trick: take the current state, multiply it by a big number, and keep only the
remainder after dividing by another big number. The result jumps around unpredictably, but
it's completely determined by where you started. Dividing by the modulus at the end turns
it into a fraction between 0 and 1.

The two specific constants aren't arbitrary — they're a known-good pair called Park–Miller.
The important practical point is that `16807 × 2147483646` is small enough to stay exact
in a computer's floating-point numbers. Pick your own constants carelessly and you get
silent rounding errors and a generator that repeats itself.

### Lines 199–216: reading the player's controls

```202:209:rive/reactor_sim.luau
local function currentPower(self: Reactor): number
	local index = 2
	if self.pPowerIndex then
		index = math.floor(self.pPowerIndex.value + 0.5) + 1
	end
	index = math.clamp(index, 1, #POWER_LEVELS)
	return POWER_LEVELS[index]
end
```

Four things worth pulling apart, because this small function is doing a lot of defensive
work.

**`if self.pPowerIndex then`** — no comparison, just the value. In Luau, everything is
"truthy" except `false` and `nil`. So this reads *"if that property actually exists."* If
you never created `powerIndex` in your Rive file, this is `nil`, the block is skipped, and
the default of 2 is used. **This is the pattern that lets a half-built Rive file work
instead of crashing**, and it's used throughout the file.

**`math.floor(... + 0.5)`** — `math.floor` throws away the fractional part, so
`math.floor(2.7)` is 2. Adding 0.5 first turns it into rounding to nearest: 2.7 becomes
3.2, floors to 3. We do this because a number coming from Rive might be 1.9999999 rather
than exactly 2.

**`+ 1`** — the UI writes 0, 1, 2, 3 because that's natural for buttons. Luau lists start
at 1. This is the bridge, and it is exactly the kind of detail that causes an off-by-one
bug if you skip it.

**`math.clamp(index, 1, #POWER_LEVELS)`** — force the value to sit between 1 and 4. Even
if something upstream goes wrong, we can never read past the end of the list. `#` is the
length of the table.

### Lines 218–241: the thermodynamics — the actual game

This is the heart of the whole thing, and it's twelve lines.

```224:227:rive/reactor_sim.luau
local function efficiencyFor(self: Reactor): number
	local fraction = math.clamp(self.temp / self.tempLimit, 0, 1)
	return self.efficiencyCold + (self.efficiencyHot - self.efficiencyCold) * fraction
end
```

Turn the temperature into a fraction from 0 to 1, then use it to slide between two values.
That pattern — `low + (high - low) * fraction` — is called linear interpolation and it's
probably the single most useful three-line idea in games programming. At `fraction = 0` you
get `efficiencyCold` (0.55), at `1` you get `efficiencyHot` (1.0), and halfway you get
0.775. This is rule 2: a hot core is a more efficient core.

```236:241:rive/reactor_sim.luau
local function heatOut(self: Reactor): number
	local hot = math.clamp(self.temp / self.tempLimit, 0, 1)
	local full = self.capacity * self.rejectionAtFull * (hot ^ self.rejectionExponent)
	local folded = self.capacity * self.rejectionAtFull * self.stowedRejection
	return folded + (full - folded) * self.deployment
end
```

This is the most important function in the game, so take it slowly.

`full` is what the radiators shed when fully deployed. Three things multiplied: how much
panel area survives (`capacity`), how good the panels are at their best
(`rejectionAtFull`), and `hot ^ rejectionExponent` — the temperature fraction raised to a
power. That exponent is 1.5, so heat rejection climbs *faster* than temperature does. Try
it in your terminal:

```lua
print(0.5 ^ 1.5)  -- 0.354
print(0.9 ^ 1.5)  -- 0.854
```

At half the limit the radiators shed 35% of their best; at 90% they shed 85%. That single
exponent is what makes every power setting settle at its own temperature, and it's why
full power can never be held. Change 1.5 and you change the entire difficulty curve.

Worth knowing, because it surprised me when I measured it: **running hot pays for two
independent reasons.** The obvious one is `efficiencyFor` above. The less obvious one is
that a higher temperature ceiling simply lets you hold a higher power setting for longer.
Set `efficiencyHot` equal to `efficiencyCold` — deleting the efficiency reward entirely —
and cruising hot *still* out-earns cruising cool, because of the second reason alone. The
efficiency curve makes the incentive stronger and more legible to the player; it isn't
what creates it.

`folded` is the trickle that still escapes through the hull with the panels away.

The last line interpolates between them using `deployment`, which slides from 0 to 1 as
the panels physically move. So a half-folded panel sheds about half. Same interpolation
pattern as before — once you spot it you'll see it everywhere.

### Lines 243–269: debris

`scheduleWave` picks a random gap until the next field, shortens it slightly for every hit
already taken, and — importantly — floors it with `math.max` so it can never become absurd
however badly the run is going.

`resolveWave` decides what a field does. The key line is `if self.deployment > 0.01 then`:
if the panels are even slightly out, they get torn, and the damage is multiplied by
`deployment` so being caught halfway costs you half. Otherwise a different trigger fires
so the artwork can celebrate a clean pass.

### Lines 271–335: the shift lifecycle

`recordScore` is where the leaderboard lives, and it's a nice tour of table handling:

```274:293:rive/reactor_sim.luau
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
```

- `table.insert(board, final)` adds the new score to the end.
- `table.sort(board, ...)` reorders it. The second argument is a **function written inline**,
  with no name, that gets handed two scores and answers "should `a` come before `b`?" We
  return `a > b`, meaning biggest first. Swap it to `a < b` and you'd have smallest first.
  Being able to pass a function as an argument is a genuinely powerful idea and this is the
  gentlest possible introduction to it.
- The `while` loop trims anything past third place.
- The `for` loop finds where this score landed. `break` leaves the loop early once found.

`startRun` resets every piece of state back to its starting value. Note the line

```lua
self.rngState = (math.floor(self.randomSeed) + self.runs * 7717) % (RNG_MODULUS - 1) + 1
```

which mixes the run number into the seed so the second player of the day doesn't get the
first player's debris pattern, and keeps the result in the range 1 to modulus-1 because a
Park–Miller generator gets stuck forever if its state ever reaches 0.

### Lines 337–382: `stepOnce` — one slice of time

This is the simulation. Everything above was preparation.

```340:361:rive/reactor_sim.luau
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
```

`dt` is short for "delta time" — how much time this step represents, always 1/60th of a
second for us.

The order matters. Clock first, and `return` immediately if the shift is over so nothing
else runs. Then move the panels a little. Then work out the temperature.

That temperature line is the one to burn into your memory:

> heat coming in, minus heat going out, times a tempo number, gives a rate of change.
> Multiply the rate by how much time passed, and add it on.

That's how essentially every simulation in every game works. It's called integration and
it is genuinely this simple.

`math.max(0, ...)` stops the temperature going negative. `math.min(1, ...)` and
`math.max(0, ...)` on `deployment` stop the panels going more than fully out or more than
fully folded.

After that: check for meltdown and bail out, work out the output and add to the score,
count down to the next debris field, fire the warning trigger once (note `self.warned`,
which stops it firing every frame for five seconds), and resolve the field when the timer
runs out.

### Lines 384–428: publishing

```387:391:rive/reactor_sim.luau
local function put(property: any, value: any)
	if property then
		property.value = value
	end
end
```

Five lines that do a lot of work. Instead of writing `if self.pTemperature then ... end`
thirty times, we write the check once and call `put` thirty times. When you find yourself
writing the same shape of code repeatedly, that's the signal to wrap it in a function like
this — it's the main way programs stay readable as they grow.

It's also the other half of why a minimal Rive file works: `put` silently does nothing for
properties you never created.

`publish` then copies every piece of live state out to the view model so your artwork can
react to it. Nothing clever, just a long list — and long lists of boring code are a normal
and healthy part of programs.

### Lines 430–486: `init`

Runs once. `context:viewModel()` asks Rive for the view model attached to this artboard,
then we look up every property by name and stash it on `self`.

Note the colon in `context:viewModel()` rather than a dot. A colon means "call this
function that belongs to this thing, and pass the thing itself as a hidden first
argument." You'll see it again in `start:addListener(...)` and `trigger:fire()`. Using a
dot where a colon is needed is one of the most common Lua mistakes, and the error message
is usually confusing, so it's worth remembering now.

**Looking a property up by name is where your typos will bite.** `vm:getNumber("temprature")`
returns `nil`, `put` quietly skips it, and your gauge simply never moves — with no error
anywhere. If something on screen is dead, check the spelling in both places first.

At the end, `startRun(self)` begins the first shift and `publish(self)` pushes the initial
values out, so the screen looks right before the first frame is drawn.

### Lines 488–510: `advance`

```488:510:rive/reactor_sim.luau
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
```

Rive hands us `seconds` — the real time since the last frame. That number is different on
every machine: about 0.0167 at 60Hz, half that at 120Hz, and occasionally much larger if
the computer hiccups.

If we fed that straight into the physics, the game would play differently on different
screens. So instead we bank the time in `accumulator` and spend it in fixed 1/60th
portions. Sometimes that's one step, sometimes two, sometimes none. The physics only ever
sees exactly 1/60th, so it behaves identically everywhere.

`steps < MAX_CATCHUP_STEPS` is the safety catch. Without it, a computer that froze for
three seconds would try to run 180 steps in one frame, freeze again, and spiral. We run at
most five and throw the rest away.

This is worth understanding properly rather than copying, because the HTML version of the
game gets it wrong, and the consequence is that on a laggy machine the "75 second" shift
lasts longer than 75 seconds.

### Lines 512–605: the factory

The `return function()` at the end builds the table with everything in it: the two
lifecycle functions, then every tunable with its default, then every piece of state at its
starting value, then every cached property set to `nil`.

Rive calls this once to make your reactor. The reason it's a function rather than just a
table is that Rive may want more than one — and if they all shared a single table they'd
share a single temperature.

Note that the tunables' values here are *defaults*. Once the script is on your artboard,
the inspector fields override them, which is why you tune the game in Rive rather than in
the file.

---

## Part 4 — Five things that will catch you out

1. **Lists start at 1.** Not 0. `POWER_LEVELS[0]` is `nil`.
2. **`nil` isn't an error.** Misspell a property and you get `nil`, which quietly does
   nothing. No crash, no message, just a gauge that never moves.
3. **Colon versus dot.** `thing:method()` passes `thing` in automatically; `thing.method()`
   doesn't. Get it wrong and you get a confusing error about a nil value.
4. **`=` versus `==`.** One assigns, two compares. `if x = 5` is a syntax error;
   `if x == 5` is a question.
5. **Forgetting `end`.** Every `if`, `while`, `for` and `function` needs one. When a file
   won't parse, a missing or extra `end` is the first thing to look for. Consistent
   indentation is how you spot it.

---

## Part 5 — Prove to yourself you understand it

Don't move on until you can do these. Each one is a small edit with a prediction attached:
**say out loud what you expect to happen before you run it.** Being wrong is the useful
part.

Each of these is a one-line edit to `rive/reactor_sim.luau` followed by
`luau rive/reactor_sim.test.luau`. Put each value back afterwards.

1. **`rejectionExponent` 1.5 → 1.0.** Look at the equilibrium table the test prints. Every
   number drops (25% power settles at 29 instead of 44). Can you explain why a smaller
   exponent makes the whole ship run cooler?
2. **`rejectionAtFull` 0.85 → 1.2.** Five checks fail, including *"full power always
   outruns the radiators"* — it now settles at 89 instead of melting. Read the other four
   failures and work out why one number above 1 collapses the entire game into parking the
   dial at 100%. This is the most instructive single edit in the file.
3. **`stowedRejection` 0.05 → 0.9.** One check fails: *"folding alone is not enough."* If
   folded panels still shed heat, folding costs nothing, so the power dial stops mattering.
   This is why folding has to hurt.
4. **`deployTravelSeconds` to something tiny.** Panels fold instantly. Predict whether the
   game gets easier or harder *before* you run it.
5. Add a fifth power level of 10% to `POWER_LEVELS`. What else has to change? (Look at
   `currentPower`, and think about what your buttons write.)
6. Without looking at the file, write `efficiencyFor` from scratch on paper, then check it.
7. Explain to someone else — out loud, no notes — why `advance` has an accumulator instead
   of just using the time Rive gives it.

Exercises 1 to 3 are the ones that teach you the design rather than the syntax: each shows
a single constant holding the whole game up. When all seven are comfortable, you know this
file. At that point the honest thing to do is
**write your own version from an empty file**, in the stages set out in `SCHEDULE.md`,
using `luau rive/reactor_sim.test.luau` to tell you when yours behaves correctly. The
original is in git history if you need to compare, but try to reach for it only after
you've been stuck for a while — being stuck for twenty minutes and then getting it is
worth more than five clean copies.
