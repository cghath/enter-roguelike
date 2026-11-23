-- Polishes floor 1, the Crypt, for the camera above: walls, posts and pillars in a warmer stone (their caps and bases
-- darker) so they stand apart from the cool purple floor; each room's floor slab lighter, so the lines between tiles
-- are softer; bones and skulls duller and darker, so they aren't taken for Bonehead enemies or pickups; the glowing
-- light pools fainter (fainter still in the boss room, where they looked like bullets); the boss room's light less
-- green; and the moss a little darker and greyer, so green shots stand out on it.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(), and .undo() to put every
-- part back. It only recolours parts already there (colour and transparency, nothing else) in floor 1's folders.
-- Each part keeps its first colour or transparency in a PolishColor or PolishT attribute, and every run works from
-- those, so it can be run any number of times (and undo clears them again).
-- Order: after Rock, CryptDressing, Candles, Doors and Atmosphere; only CryptKit comes after it. CryptDressing
-- makes its light pools and moss afresh, so after running CryptDressing again, run this again too. CryptKit moves
-- the parts it replaces out of the workspace, where this undo can't reach them: run CryptKit's undo before this one's.
local B = {}

local C = Color3.fromRGB
-- Floor 1's room folders (the same name under Dungeon.Solid, Dungeon.Floors and Dungeon.Decor). Nothing else is touched.
local ROOMS = { "start", "hall", "chapel", "reliquary", "armory", "ossuary", "gate", "crypt", "Corridors" }
local BOSS = "crypt" -- the Keeper's Crypt, the boss room
local SET = {
	-- The solid stone (in Dungeon.Solid), by part name: a warm grey-brown, so walls stand apart from the floor.
	stone = { Wall = C(132, 122, 116), Post = C(150, 140, 130), Pillar = C(150, 140, 130) },
	-- The stone trim on top of and under it (in Dungeon.Decor), by part name: the same warm stone, darker.
	trim = { Cap = C(92, 84, 84), PostCap = C(92, 84, 84), PillarBase = C(92, 84, 84), PillarCap = C(92, 84, 84) },
	-- Each room's floor slab, which shows between the tiles: lighter, so the grid lines are softer.
	floor = C(66, 62, 78),
	-- Bones and skulls: the middle colour they move to.
	bone = C(150, 140, 120),
	-- The middle of their colours today. Each one keeps its own difference from this, so they still vary a little.
	boneMiddle = C(229, 223, 197),
	-- How much of that difference each one keeps (1 = all of it, 0 = all the same colour).
	boneVary = 1,
	-- Light pools: how much of each disc's glow is kept (1 = as bright as before, 0 = gone).
	pool = 0.6,
	-- The same, in the boss room.
	poolBoss = 0.35,
	-- The boss room's light (its RoomLight's PointLight). Other rooms' lights are left alone.
	bossLight = C(205, 235, 215),
	-- The boss room's four brazier fires (the big Flame balls with a light in them). Their strong green lights were
	-- what turned the whole room green, and from above the bright balls looked like bullets or barrel tops.
	-- The ball's colour (a deeper orange, so it glows less white):
	bossFlame = C(225, 100, 40),
	-- Their light's colour (a paler green: the room keeps a hint of the Keeper's green, not a flood of it):
	bossFlameLight = C(190, 230, 185),
	-- How much of their light's strength is kept (1 = as bright as before). The screen script flickers each light
	-- around the part's Base attribute, so that is what this scales.
	bossFlameGlow = 0.6,
	-- Moss: the grey it moves toward, and how far (0 = not at all, 1 = all the way).
	mossGrey = C(66, 70, 62),
	mossAmount = 0.35,
}

-- The thing's first value of an attribute, noted the first time.
local function first(p: Instance, key: string, value: any): any
	local v = p:GetAttribute(key)
	if v == nil then
		p:SetAttribute(key, value)
		v = value
	end
	return v
end

-- A bone's colour: the new middle plus its old difference from the old middle (scaled by boneVary).
local function boneColor(c: Color3): Color3
	local function ch(v, from, to)
		return math.clamp(to + (v - from) * SET.boneVary, 0, 1)
	end
	local a, b = SET.boneMiddle, SET.bone
	return Color3.new(ch(c.R, a.R, b.R), ch(c.G, a.G, b.G), ch(c.B, a.B, b.B))
end

-- Every folder of floor 1's room id that exists.
local function folders(id: string): { Instance }
	local D = workspace:WaitForChild("Dungeon")
	local out = {}
	for _, group in ipairs({ "Solid", "Floors", "Decor" }) do
		local g = D:FindFirstChild(group)
		local f = g and g:FindFirstChild(id)
		if f then table.insert(out, f) end
	end
	return out
end

function B.build()
	local D = workspace:WaitForChild("Dungeon")
	local n = { stone = 0, trim = 0, floor = 0, bone = 0, pool = 0, poolBoss = 0, moss = 0, light = 0, flame = 0 }
	local missing = {}
	for _, id in ipairs(ROOMS) do
		if #folders(id) == 0 then table.insert(missing, id) end
		local solid, floors, decor = D.Solid:FindFirstChild(id), D.Floors:FindFirstChild(id), D.Decor:FindFirstChild(id)
		for _, p in ipairs(solid and solid:GetDescendants() or {}) do
			local to = SET.stone[p.Name]
			if to and p:IsA("BasePart") then
				first(p, "PolishColor", p.Color)
				p.Color = to
				n.stone += 1
			end
		end
		for _, p in ipairs(floors and floors:GetDescendants() or {}) do
			if p.Name == "Floor" and p:IsA("BasePart") then
				first(p, "PolishColor", p.Color)
				p.Color = SET.floor
				n.floor += 1
			end
		end
		for _, p in ipairs(decor and decor:GetDescendants() or {}) do
			if p:IsA("BasePart") then
				if SET.trim[p.Name] then
					first(p, "PolishColor", p.Color)
					p.Color = SET.trim[p.Name]
					n.trim += 1
				elseif p.Name == "Bone" or p.Name == "Skull" then
					p.Color = boneColor(first(p, "PolishColor", p.Color))
					n.bone += 1
				elseif p.Name == "LightPool" then
					local keep = id == BOSS and SET.poolBoss or SET.pool
					p.Transparency = 1 - (1 - first(p, "PolishT", p.Transparency)) * keep
					if id == BOSS then n.poolBoss += 1 else n.pool += 1 end
				elseif p.Name == "Moss" then
					p.Color = (first(p, "PolishColor", p.Color) :: Color3):Lerp(SET.mossGrey, SET.mossAmount)
					n.moss += 1
				elseif id == BOSS and p.Name == "Flame" and p.Parent == decor and p:GetAttribute("Base") then
					-- (A brazier's fire: hand-placed straight in the room's folder, with a light the screen flickers.)
					local light = p:FindFirstChildOfClass("PointLight")
					if light and (first(light, "PolishColor", light.Color) :: Color3).G > 0.9 then
						first(p, "PolishColor", p.Color)
						p.Color = SET.bossFlame
						light.Color = SET.bossFlameLight
						local base = first(p, "PolishBase", p:GetAttribute("Base")) * SET.bossFlameGlow
						p:SetAttribute("Base", base)
						light.Brightness = base
						n.flame += 1
					end
				end
			elseif id == BOSS and p:IsA("PointLight") and p.Parent and p.Parent.Name == "RoomLight" then
				first(p, "PolishColor", p.Color)
				p.Color = SET.bossLight
				n.light += 1
			end
		end
	end
	return string.format("stone %d, trim %d, floor slabs %d, bones and skulls %d, light pools %d (+%d in the boss room), moss %d, boss light %d, boss brazier fires %d",
		n.stone, n.trim, n.floor, n.bone, n.pool, n.poolBoss, n.moss, n.light, n.flame)
		.. (#missing > 0 and "; not found: " .. table.concat(missing, ", ") or "")
end

-- Puts every part back as it was before the first build, and clears the attributes.
function B.undo()
	local count = 0
	for _, id in ipairs(ROOMS) do
		for _, f in ipairs(folders(id)) do
			for _, p in ipairs(f:GetDescendants()) do
				local c, t, base = p:GetAttribute("PolishColor"), p:GetAttribute("PolishT"), p:GetAttribute("PolishBase")
				if base ~= nil then
					p:SetAttribute("Base", base)
					local light = p:FindFirstChildOfClass("PointLight")
					if light then light.Brightness = base end
					p:SetAttribute("PolishBase", nil)
					count += 1
				end
				if c ~= nil then
					if p:IsA("BasePart") then
						p.Color = c
					elseif p:IsA("PointLight") then
						p.Color = c
					end
					p:SetAttribute("PolishColor", nil)
					count += 1
				end
				if t ~= nil and p:IsA("BasePart") then
					p.Transparency = t
					p:SetAttribute("PolishT", nil)
					count += 1
				end
			end
		end
	end
	return count .. " values put back"
end

return B
