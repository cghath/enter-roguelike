-- A small stand-in for the Roblox globals that GShared needs, so its rules can be tested outside Studio with the
-- plain Luau interpreter (tests/run.luau). It returns them as a table, which run.luau makes GShared's globals.
-- Only what GShared uses is here, and only as much as the tests need: it is not the real Roblox API, and its
-- Random gives different numbers from Roblox's (it's only deterministic per seed, which is what the tests check).

local Stub = {}

-- Vector3 ------------------------------------------------------------------------------------------------------
local Vector3 = {}
local V = {}
V.__index = function(v, key)
	if key == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif key == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	end
	return V[key]
end
local function vec(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, V)
end
local function isVec(v)
	return getmetatable(v) == V
end
function Vector3.new(x, y, z)
	return vec(x or 0, y or 0, z or 0)
end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
V.__mul = function(a, b)
	if type(a) == "number" then return vec(a * b.X, a * b.Y, a * b.Z) end
	if type(b) == "number" then return vec(a.X * b, a.Y * b, a.Z * b) end
	return vec(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V.__div = function(a, b)
	if type(b) == "number" then return vec(a.X / b, a.Y / b, a.Z / b) end
	return vec(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V.__tostring = function(v) return string.format("Vector3(%g, %g, %g)", v.X, v.Y, v.Z) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V.Cross(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
function V.Lerp(a, b, t) return a + (b - a) * t end
Vector3.zero = vec(0, 0, 0)
Vector3.one = vec(1, 1, 1)
Stub.Vector3 = Vector3

-- CFrame (position only: GShared just makes spawn spots) --------------------------------------------------------
local CFrame = {}
local CF = {}
CF.__index = function(cf, key)
	if key == "X" or key == "Y" or key == "Z" then return cf.Position[key] end
	return CF[key]
end
CF.__tostring = function(cf) return "CFrame(" .. tostring(cf.Position) .. ")" end
function CFrame.new(x, y, z)
	if isVec(x) then return setmetatable({ Position = x }, CF) end
	return setmetatable({ Position = Vector3.new(x, y, z) }, CF)
end
Stub.CFrame = CFrame

-- Color3 ------------------------------------------------------------------------------------------------------
local Color3 = {}
local C = {}
C.__index = C
C.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end
C.__tostring = function(c) return string.format("Color3(%g, %g, %g)", c.R, c.G, c.B) end
function Color3.new(r, g, b)
	return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, C)
end
function Color3.fromRGB(r, g, b)
	return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end
function Color3.fromHSV(h, s, v)
	local i = math.floor(h * 6)
	local f = h * 6 - i
	local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
	local k = i % 6
	if k == 0 then return Color3.new(v, t, p) end
	if k == 1 then return Color3.new(q, v, p) end
	if k == 2 then return Color3.new(p, v, t) end
	if k == 3 then return Color3.new(p, q, v) end
	if k == 4 then return Color3.new(t, p, v) end
	return Color3.new(v, p, q)
end
function C.Lerp(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end
function C.ToHex(c)
	local function byte(x) return math.clamp(math.floor(x * 255 + 0.5), 0, 255) end
	return string.format("%02X%02X%02X", byte(c.R), byte(c.G), byte(c.B))
end
Stub.Color3 = Color3

-- Random: a counter stepped by the golden ratio and scrambled by MurmurHash3's finisher, so one seed always gives
-- the same numbers, and nearby seeds (the daily's are a day apart) give unrelated ones, as Roblox's do -------------
local Random = {}
local R = {}
R.__index = R
local TWO32 = 4294967296
local function mul32(a, b) -- a * b mod 2^32, kept exact in doubles
	return ((a % 65536) * b + ((a // 65536) * b % 65536) * 65536) % TWO32
end
local function mix(h)
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = mul32(h, 0x85EBCA6B)
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = mul32(h, 0xC2B2AE35)
	return bit32.bxor(h, bit32.rshift(h, 16))
end
function Random.new(seed)
	return setmetatable({ state = mix(math.floor(seed or os.time()) % TWO32) }, R)
end
local function step(rng)
	rng.state = (rng.state + 0x9E3779B9) % TWO32
	return mix(rng.state)
end
function R.NextNumber(rng, lo, hi)
	local x = step(rng) / TWO32 -- [0, 1)
	if lo then return lo + (hi - lo) * x end
	return x
end
function R.NextInteger(rng, lo, hi)
	assert(hi >= lo, "NextInteger: max is less than min")
	return lo + math.floor(R.NextNumber(rng) * (hi - lo + 1))
end
Stub.Random = Random

-- NumberRange / NumberSequence (just their numbers) -------------------------------------------------------------
Stub.NumberRange = {
	new = function(min, max) return { Min = min, Max = max or min } end,
}
Stub.NumberSequence = {
	new = function(...) return { Keypoints = { ... } } end,
}

-- Enum: any path (Enum.Material.Neon) gives a dummy item --------------------------------------------------------
local function dummy(path)
	return setmetatable({}, {
		__index = function(_, key) return dummy(path .. "." .. tostring(key)) end,
		__tostring = function() return path end,
	})
end
Stub.Enum = dummy("Enum")

-- game: GetService gives a dummy service ------------------------------------------------------------------------
Stub.game = {
	GetService = function(_, name) return dummy(name) end,
}

-- typeof, as Roblox has it for its own types
Stub.typeof = function(x)
	local mt = getmetatable(x)
	if mt == V then return "Vector3" end
	if mt == CF then return "CFrame" end
	if mt == C then return "Color3" end
	if mt == R then return "Random" end
	return typeof(x)
end

return Stub
