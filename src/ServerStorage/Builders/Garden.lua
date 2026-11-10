-- Builds floor 5, the Dawnlit Garden, into Workspace.Dungeon from GShared's room list (rooms on floor 5): the roof of
-- the spire, open to the first daylight in the game. Terraces of pale stone walled by clipped hedges with white and
-- rose blooms on top, set in a lawn that runs between the rooms, with flowering trees and bushes out on it.
-- Everything is plain parts for now: the garden kit made in Blender (art/blender/garden_kit.py) isn't imported yet,
-- so each piece here is a stand-in that a kit piece can replace later.
-- The daylight itself is set on each player's screen while their camera is over this floor (GClient's
-- lob.setLighting, from the floor's daylight in Shared.FLOORS), so in Edit mode the garden looks as dark as the rest.
-- It also makes ServerStorage.PillarTemplate5, the clipped hedge each run's cover is cut from, unless one that wasn't
-- made here (a Blender one) is already there.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what it
-- built before (the folders named after floor 5's rooms, Corridors5 and Grounds5, and floor 5's doors), so it can be
-- run again after changes. It touches nothing on the other floors or in the lobby.
local B = {}

local Shared
local D = workspace:WaitForChild("Dungeon")
local FLOOR = 5
local WALL_H = 8
local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
local C = Color3.fromRGB
local PAL = {
	stone = C(234, 230, 216), stoneDark = C(200, 194, 178), grout = C(168, 162, 146),
	hedge = C(84, 132, 72), hedgeDark = C(62, 104, 58), hedgeLight = C(116, 160, 90),
	lawn = C(128, 172, 94), lawnDark = C(104, 150, 78), soil = C(112, 88, 66),
	rose = C(242, 154, 176), roseDeep = C(214, 100, 130), white = C(252, 250, 240),
	wood = C(178, 144, 106), woodDark = C(128, 98, 70), bark = C(228, 222, 206),
	water = C(150, 205, 222), bronze = C(150, 138, 98), glass = C(222, 242, 236), soul = C(205, 150, 255),
}
local BLOOMS = { PAL.white, PAL.white, PAL.rose, PAL.rose, PAL.roseDeep }
local rng = Random.new(5055)

-- A part. opts: solid (collides and stops bullets), shape, t (transparency), shadow.
local function part(parent, name, size, cf, color, material, opts)
	opts = opts or {}
	local p = Instance.new("Part")
	p.Name = name
	if opts.shape then p.Shape = opts.shape end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface, p.BottomSurface = SMOOTH, SMOOTH
	p.CanCollide = opts.solid == true
	p.CanQuery = opts.solid == true
	p.CanTouch = false
	p.CastShadow = opts.shadow == true or (opts.shadow == nil and opts.solid == true)
	if opts.t then p.Transparency = opts.t end
	p.Parent = parent
	return p
end
local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder
local UP = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder (which runs along X) upright: a disc lying flat

local function folder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Little things -----------------------------------------------------------------------------------------
-- A rose or a white bloom.
local function bloom(parent, pos, size)
	part(parent, "Bloom", Vector3.one * size, CFrame.new(pos), BLOOMS[rng:NextInteger(1, #BLOOMS)], M.SmoothPlastic, { shape = BALL })
end
-- A clipped bush (a ball of hedge) with a few blooms on top.
local function bush(parent, pos, size)
	part(parent, "Bush", Vector3.new(size, size * 0.8, size), CFrame.new(pos + Vector3.new(0, size * 0.4, 0)), PAL.hedge:Lerp(PAL.hedgeLight, rng:NextNumber(0, 0.6)), M.Grass, { shape = BALL, shadow = true })
	for _ = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		bloom(parent, pos + Vector3.new(math.cos(a) * size * 0.25, size * 0.75, math.sin(a) * size * 0.25), size * 0.22)
	end
end
-- A stone planter with a bush in it.
local function planter(parent, pos)
	part(parent, "Planter", Vector3.new(1.6, 2.6, 2.6), CFrame.new(pos + Vector3.new(0, 0.8, 0)) * UP, PAL.stoneDark, M.Limestone, { shape = CYL, shadow = true })
	part(parent, "PlanterRim", Vector3.new(0.3, 2.9, 2.9), CFrame.new(pos + Vector3.new(0, 1.6, 0)) * UP, PAL.stone, M.Limestone, { shape = CYL })
	bush(parent, pos + Vector3.new(0, 1.5, 0), 2.4)
end
-- A flower bed along a wall: a soil strip (size x across, z along the wall's other way) full of blooms.
local function bed(parent, pos, sx, sz)
	part(parent, "Kerb", Vector3.new(sx + 0.6, 0.5, sz + 0.6), CFrame.new(pos + Vector3.new(0, 0.25, 0)), PAL.stone, M.Limestone)
	part(parent, "Soil", Vector3.new(sx, 0.55, sz), CFrame.new(pos + Vector3.new(0, 0.3, 0)), PAL.soil, M.Ground)
	for _ = 1, math.floor(sx * sz / 3) do
		local p = pos + Vector3.new(rng:NextNumber(-sx / 2 + 0.4, sx / 2 - 0.4), 0.75, rng:NextNumber(-sz / 2 + 0.4, sz / 2 - 0.4))
		if rng:NextNumber() < 0.45 then
			part(parent, "Leaves", Vector3.new(0.9, 0.5, 0.9), CFrame.new(p), PAL.hedgeLight, M.Grass, { shape = BALL })
		else
			bloom(parent, p + Vector3.new(0, 0.1, 0), rng:NextNumber(0.5, 0.8))
		end
	end
end
-- A flowering tree: a white trunk under a round canopy of blossom.
local function tree(parent, pos, size)
	part(parent, "Trunk", Vector3.new(size * 0.7, size * 0.18, size * 0.18), CFrame.new(pos + Vector3.new(0, size * 0.35, 0)) * UP, PAL.bark, M.Wood, { shape = CYL, shadow = true })
	local blossom = rng:NextNumber() < 0.5 and PAL.white:Lerp(PAL.rose, 0.25) or PAL.rose:Lerp(PAL.white, 0.3)
	part(parent, "Canopy", Vector3.new(size, size * 0.7, size), CFrame.new(pos + Vector3.new(0, size * 0.85, 0)), blossom, M.Grass, { shape = BALL, shadow = true })
	part(parent, "Canopy", Vector3.new(size * 0.6, size * 0.45, size * 0.6), CFrame.new(pos + Vector3.new(size * 0.25, size * 1.05, -size * 0.1)), blossom:Lerp(PAL.white, 0.3), M.Grass, { shape = BALL })
end

-- Where a room's wall on one side runs: the middle of the wall's line, the axis it runs along, its length,
-- and the way into the room.
local function sideInfo(room, side)
	if side == "N" then return Vector3.new(room.x, 0, room.z - room.d / 2 - 1), "x", room.w + 4, Vector3.new(0, 0, 1) end
	if side == "S" then return Vector3.new(room.x, 0, room.z + room.d / 2 + 1), "x", room.w + 4, Vector3.new(0, 0, -1) end
	if side == "E" then return Vector3.new(room.x + room.w / 2 + 1, 0, room.z), "z", room.d, Vector3.new(-1, 0, 0) end
	return Vector3.new(room.x - room.w / 2 - 1, 0, room.z), "z", room.d, Vector3.new(1, 0, 0)
end
local function along(axis, c, o, y)
	return axis == "x" and c + Vector3.new(o, y or 0, 0) or c + Vector3.new(0, y or 0, o)
end

-- Floors -----------------------------------------------------------------------------------------
-- style: "flags" (pale flagstones, with a grass border along the walls), "lawn" (clipped grass, with a flagstone path
-- round its edge) or "planks" (a wooden floor, for the shed and the lodge).
local function buildFloor(f, room, style)
	-- (Wide enough to run under the walls, so the doors waiting under the floor can't be seen past them.)
	part(f.floors, "Floor", Vector3.new(room.w + 4, 1, room.d + 4), CFrame.new(room.x, -0.5, room.z), PAL.grout, M.Concrete, { solid = true })
	local n, m = math.max(1, math.floor(room.w / 6 + 0.5)), math.max(1, math.floor(room.d / 6 + 0.5))
	local tw, td = room.w / n, room.d / m
	for i = 0, n - 1 do
		for j = 0, m - 1 do
			local x, z = room.x - room.w / 2 + tw * (i + 0.5), room.z - room.d / 2 + td * (j + 0.5)
			local edge = i == 0 or j == 0 or i == n - 1 or j == m - 1
			local grass
			if style == "lawn" then grass = not edge else grass = style == "flags" and edge end
			if style == "planks" then
				for k = -1, 1 do
					part(f.floors, "Plank", Vector3.new(tw / 3 - 0.08, 0.1, td - 0.06), CFrame.new(x + k * tw / 3, 0.05, z), PAL.wood:Lerp(PAL.woodDark, rng:NextNumber(0, 0.6)), M.WoodPlanks)
				end
			elseif grass then
				part(f.floors, "Grass", Vector3.new(tw, 0.1, td), CFrame.new(x, 0.05, z), PAL.lawn:Lerp(PAL.lawnDark, rng:NextNumber(0, 0.5)), M.Grass)
			else
				part(f.floors, "Flag", Vector3.new(tw - 0.2, 0.1, td - 0.2), CFrame.new(x, 0.05, z), PAL.stone:Lerp(PAL.stoneDark, rng:NextNumber(0, 0.5)), M.Limestone)
			end
		end
	end
end

-- Walls ----------------------------------------------------------------------------------------
-- A clipped hedge, its top a lighter green dotted with blooms (seen from above), on a pale stone kerb.
local function hedge(f, size, cf, axisLen)
	part(f.solid, "Wall", size, cf, PAL.hedge, M.Grass, { solid = true })
	local top = cf.Position + Vector3.new(0, size.Y / 2, 0)
	local thin = size.X < size.Z and "x" or "z"
	part(f.decor, "HedgeTop", Vector3.new(size.X + 0.2, 0.6, size.Z + 0.2), CFrame.new(top + Vector3.new(0, 0.1, 0)), PAL.hedgeLight, M.Grass)
	part(f.decor, "Kerb", Vector3.new(size.X + 0.6, 0.8, size.Z + 0.6), CFrame.new(cf.Position.X, 0.4, cf.Position.Z), PAL.stone, M.Limestone)
	for k = 1, math.floor(axisLen / 3.5) do
		if rng:NextNumber() < 0.6 then
			local o = -axisLen / 2 + axisLen * (k - 0.5) / math.floor(axisLen / 3.5)
			local across = rng:NextNumber(-0.6, 0.6)
			local off = thin == "x" and Vector3.new(across, 0, o) or Vector3.new(o, 0, across)
			bloom(f.decor, top + off + Vector3.new(0, 0.5, 0), rng:NextNumber(0.7, 1.1))
		end
	end
end

-- Hedge walls on all four sides; doorways between pale stone gate posts under an arch of hedge and roses; a plain
-- gap on a secret's side (its blocker is added by the server each run); tall hedge columns at the corners, each
-- crowned by a clipped ball.
local function buildWalls(f, room, secretSides)
	local doors = {}
	for _, s in ipairs(room.doors) do doors[s] = true end
	for _, side in ipairs({ "N", "S", "E", "W" }) do
		local c, axis, len = sideInfo(room, side)
		local function sz(l, h, t) return axis == "x" and Vector3.new(l, h, t) or Vector3.new(t, h, l) end
		local gap = doors[side] and Shared.DOOR_WIDTH or secretSides[side] and Shared.SECRET_GAP or nil
		local function seg(from, to)
			local L = to - from
			if L <= 0.05 then return end
			hedge(f, sz(L, WALL_H, 2), CFrame.new(along(axis, c, (from + to) / 2, WALL_H / 2)), L)
		end
		if gap then
			seg(-len / 2, -gap / 2)
			seg(gap / 2, len / 2)
			if doors[side] then
				for _, s in ipairs({ -1, 1 }) do
					local pos = along(axis, c, s * (gap / 2 + 1.6))
					part(f.solid, "Post", Vector3.new(3, 9.5, 3), CFrame.new(pos + Vector3.new(0, 4.75, 0)), PAL.stone, M.Limestone, { solid = true })
					part(f.decor, "PostCap", Vector3.new(3.6, 0.6, 3.6), CFrame.new(pos + Vector3.new(0, 9.8, 0)), PAL.stoneDark, M.Limestone)
					part(f.decor, "Finial", Vector3.one * 1.6, CFrame.new(pos + Vector3.new(0, 10.9, 0)), PAL.stone, M.Limestone, { shape = BALL })
				end
				-- The arch over the doorway: a beam of hedge thick with roses.
				local arch = along(axis, c, 0, 10.4)
				part(f.decor, "Arch", sz(gap + 4, 1.2, 2.2), CFrame.new(arch), PAL.hedgeLight, M.Grass)
				for k = -2, 2 do
					bloom(f.decor, along(axis, c, k * (gap / 5), 11.1), 1)
				end
				-- The door itself (hidden under the floor until a fight shuts it).
				part(D.Solid.Doors, room.id .. "_" .. side, axis == "x" and Vector3.new(12, 8, 1.6) or Vector3.new(1.6, 8, 12), CFrame.new(c.X, -9, c.Z), C(200, 50, 70), M.Neon, { solid = true })
			end
		else
			seg(-len / 2, len / 2)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local p = Vector3.new(room.x + sx * (room.w / 2 + 1), 0, room.z + sz * (room.d / 2 + 1))
			part(f.solid, "Post", Vector3.new(3.4, 10, 3.4), CFrame.new(p + Vector3.new(0, 5, 0)), PAL.hedgeDark, M.Grass, { solid = true })
			part(f.decor, "Topiary", Vector3.one * 3.8, CFrame.new(p + Vector3.new(0, 11.4, 0)), PAL.hedge, M.Grass, { shape = BALL })
		end
	end
end

-- Petals drifting on the wind (the dust copied from the Crypt's entrance, tinted rose and white).
local function petals(f, room)
	local template = D.Decor:FindFirstChild("start") and D.Decor.start:FindFirstChild("Dust")
	if not template then return end
	local dust = template:Clone()
	dust.Size = Vector3.new(room.w - 4, 6, room.d - 4)
	dust.CFrame = CFrame.new(room.x, 4, room.z)
	dust.ParticleEmitter.Rate = math.max(2, room.w * room.d / 500)
	dust.ParticleEmitter.Color = ColorSequence.new(C(255, 225, 235), C(255, 255, 250))
	dust.Parent = f.decor
end

-- Rooms ---------------------------------------------------------------------------------------------
-- (Each room's dressing keeps to its walls and corners: the middle is where the hedges of each run's layout, the
-- props and the fights go. Some pieces stand in for the plan's things to stop and look at, which come later.)
local function corners(f, room, inset)
	for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		planter(f.decor, Vector3.new(room.x + c[1] * (room.w / 2 - inset), 0, room.z + c[2] * (room.d / 2 - inset)))
	end
end
-- Beds along a wall without a door (side), leaving the corners clear.
local function wallBeds(f, room, side, count)
	local c, axis, _, inward = sideInfo(room, side)
	local inner = (axis == "x" and room.w or room.d) - 12
	local each = inner / count
	for k = 1, count do
		local o = -inner / 2 + each * (k - 0.5)
		local pos = along(axis, c, o) + inward * 2.6
		bed(f.decor, pos, axis == "x" and each - 2 or 2, axis == "x" and 2 or each - 2)
	end
end

local DECOR = {}

function DECOR.start(f, room) -- the Stairwell Landing: the first daylight
	buildFloor(f, room, "flags")
	corners(f, room, 3)
	-- The top step of the stairs, across the north doorway (its words come later).
	part(f.decor, "TopStep", Vector3.new(14, 0.16, 3), CFrame.new(room.x, 0.12, room.z - room.d / 2 + 1.6), PAL.stone, M.Marble)
	wallBeds(f, room, "S", 2) -- (the merchant's stall goes by the east wall, the Gun Rack by the west)
end

function DECOR.terrace(f, room) -- the Rose Terrace
	buildFloor(f, room, "flags")
	-- The sundial in the floor: a bronze dial ringed in stone, its shadow pointing north toward the Crown.
	local c = Vector3.new(room.x, 0, room.z)
	part(f.decor, "DialRing", Vector3.new(0.06, 13, 13), CFrame.new(c + Vector3.new(0, 0.11, 0)) * UP, PAL.stoneDark, M.Limestone, { shape = CYL })
	part(f.decor, "Dial", Vector3.new(0.07, 11.4, 11.4), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, PAL.bronze, M.Metal, { shape = CYL })
	part(f.decor, "DialShadow", Vector3.new(0.5, 0.05, 5), CFrame.new(c + Vector3.new(0, 0.16, -2.5)), C(70, 62, 48), M.SmoothPlastic)
	for k = 0, 11 do
		local a = k * math.pi / 6
		part(f.decor, "DialMark", Vector3.new(0.3, 0.05, 1), CFrame.new(c + Vector3.new(math.sin(a) * 5, 0.16, -math.cos(a) * 5)) * CFrame.Angles(0, -a, 0), C(90, 80, 60), M.SmoothPlastic)
	end
	corners(f, room, 3)
end

function DECOR.topiary(f, room) -- the Topiary Walk
	buildFloor(f, room, "lawn")
	-- Clipped shapes in the corners: stacked balls of hedge (the four bosses' topiaries come later).
	for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local p = Vector3.new(room.x + c[1] * (room.w / 2 - 3.2), 0, room.z + c[2] * (room.d / 2 - 3.2))
		part(f.decor, "Topiary", Vector3.one * 3.4, CFrame.new(p + Vector3.new(0, 1.7, 0)), PAL.hedge, M.Grass, { shape = BALL, shadow = true })
		part(f.decor, "Topiary", Vector3.one * 2.4, CFrame.new(p + Vector3.new(0, 3.9, 0)), PAL.hedgeLight, M.Grass, { shape = BALL, shadow = true })
		part(f.decor, "Topiary", Vector3.one * 1.4, CFrame.new(p + Vector3.new(0, 5.4, 0)), PAL.hedge, M.Grass, { shape = BALL })
	end
	wallBeds(f, room, "S", 3)
end

function DECOR.glasshouse(f, room) -- the Glasshouse
	buildFloor(f, room, "flags")
	-- Glass cases along the south wall, each with a pale flower and a faint soul-light inside.
	local z = room.z + room.d / 2 - 2.2
	for k = -2, 2 do
		local x = room.x + k * 10
		part(f.decor, "CaseBase", Vector3.new(4, 1, 2.4), CFrame.new(x, 0.5, z), PAL.woodDark, M.Wood, { shadow = true })
		part(f.decor, "Case", Vector3.new(3.8, 2.6, 2.2), CFrame.new(x, 2.3, z), PAL.glass, M.Glass, { t = 0.6 })
		part(f.decor, "Stem", Vector3.new(0.15, 1.4, 0.15), CFrame.new(x, 1.7, z), PAL.hedge, M.SmoothPlastic)
		part(f.decor, "Flower", Vector3.one * 0.8, CFrame.new(x, 2.5, z), PAL.white, M.SmoothPlastic, { shape = BALL })
		part(f.decor, "SoulLight", Vector3.one * 0.35, CFrame.new(x, 2.5, z), PAL.soul, M.Neon, { shape = BALL })
	end
	for _, s in ipairs({ -1, 1 }) do
		planter(f.decor, Vector3.new(room.x + s * (room.w / 2 - 3), 0, room.z - room.d / 2 + 3))
	end
end

function DECOR.armory(f, room) -- the Potting Shed
	buildFloor(f, room, "planks")
	-- A tool wall on the north side (the empty outline of the shears comes later), and pots in the corners.
	local n = room.z - room.d / 2
	part(f.decor, "ToolBoard", Vector3.new(16, 4, 0.4), CFrame.new(room.x, 3.4, n + 0.3), PAL.woodDark, M.Wood)
	for k = -2, 2 do
		part(f.decor, "Handle", Vector3.new(0.3, 3, 0.3), CFrame.new(room.x + k * 3, 3.4, n + 0.7), PAL.wood, M.Wood)
		part(f.decor, "ToolHead", Vector3.new(1.2, 0.5, 0.3), CFrame.new(room.x + k * 3, 4.8, n + 0.7), C(120, 120, 126), M.Metal)
	end
	for _, c in ipairs({ { -1, 1 }, { 1, 1 } }) do
		local p = Vector3.new(room.x + c[1] * (room.w / 2 - 2.5), 0, room.z + c[2] * (room.d / 2 - 2.5))
		for k = 0, 2 do
			part(f.decor, "Pot", Vector3.new(1.2, 1.4, 1.4), CFrame.new(p + Vector3.new(k * 0.4 * -c[1], 0.6 + k * 1.2, 0)) * UP, C(190, 110, 80), M.Brick, { shape = CYL })
		end
	end
end

function DECOR.fountain(f, room) -- the Fountain Court: the wishing fountain in the middle (the room's fixed obstacle)
	buildFloor(f, room, "flags")
	local c = Vector3.new(room.x, 0, room.z)
	part(f.decor, "FountainRing", Vector3.new(0.06, 16, 16), CFrame.new(c + Vector3.new(0, 0.11, 0)) * UP, PAL.stoneDark, M.Limestone, { shape = CYL })
	-- (The basin stands taller than a bullet flies, so shots stop at it, as at any pillar.)
	part(f.solid, "Basin", Vector3.new(3.6, 9, 9), CFrame.new(c + Vector3.new(0, 1.8, 0)) * UP, PAL.stone, M.Limestone, { solid = true, shape = CYL })
	part(f.decor, "Water", Vector3.new(0.1, 7.6, 7.6), CFrame.new(c + Vector3.new(0, 3.55, 0)) * UP, PAL.water, M.Glass, { shape = CYL, t = 0.25 })
	-- The statue: a hooded figure holding a sapling up to the sky.
	part(f.decor, "Plinth", Vector3.new(2.2, 2, 2), CFrame.new(c + Vector3.new(0, 4.6, 0)) * UP, PAL.stoneDark, M.Limestone, { shape = CYL, shadow = true })
	part(f.decor, "Robe", Vector3.new(3.2, 1.5, 1.5), CFrame.new(c + Vector3.new(0, 7.2, 0)) * UP, PAL.white, M.Marble, { shape = CYL, shadow = true })
	part(f.decor, "Hood", Vector3.one * 1.3, CFrame.new(c + Vector3.new(0, 9.2, 0)), PAL.white, M.Marble, { shape = BALL })
	part(f.decor, "Sapling", Vector3.one * 1.4, CFrame.new(c + Vector3.new(0, 10.6, -0.5)), PAL.hedgeLight, M.Grass, { shape = BALL })
	corners(f, room, 3)
end

function DECOR.mourning(f, room) -- the Mourners' Garden
	buildFloor(f, room, "lawn")
	-- Veiled statues along the north wall, facing north toward the Crown (the one that faces west comes later).
	local n = room.z - room.d / 2 + 2.6
	for k = -2, 2 do
		local x = room.x + k * 11
		part(f.decor, "Plinth", Vector3.new(2.6, 0.8, 2.6), CFrame.new(x, 0.4, n), PAL.stoneDark, M.Limestone, { shadow = true })
		part(f.decor, "Robe", Vector3.new(3.6, 1.8, 1.8), CFrame.new(x, 2.6, n) * UP, C(214, 212, 204), M.Marble, { shape = CYL, shadow = true })
		part(f.decor, "Veil", Vector3.one * 1.5, CFrame.new(x, 4.9, n), C(232, 230, 224), M.Marble, { shape = BALL, shadow = true })
	end
	-- (Nothing along the west wall: its secret, the brambled crack, goes there.)
	for _, s in ipairs({ -1, 1 }) do
		planter(f.decor, Vector3.new(room.x + s * (room.w / 2 - 3), 0, room.z + room.d / 2 - 3))
	end
end

function DECOR.reliquary(f, room) -- the Gardener's Lodge
	buildFloor(f, room, "planks")
	-- A desk against the north wall with an open journal on it (it can be read later), shelves of seed jars, a rug.
	local n = room.z - room.d / 2
	part(f.decor, "Desk", Vector3.new(6, 2.6, 2.4), CFrame.new(room.x - 6, 1.3, n + 1.6), PAL.woodDark, M.Wood, { shadow = true })
	part(f.decor, "Journal", Vector3.new(1.8, 0.12, 1.2), CFrame.new(room.x - 6, 2.68, n + 1.6) * CFrame.Angles(0, 0.2, 0), PAL.white, M.SmoothPlastic)
	part(f.decor, "Shelf", Vector3.new(1.6, 5, 10), CFrame.new(room.x + room.w / 2 - 1, 2.5, room.z), PAL.wood, M.Wood, { shadow = true })
	for k = -3, 3 do
		part(f.decor, "Jar", Vector3.new(0.7, 0.9, 0.9), CFrame.new(room.x + room.w / 2 - 1.3, 5.3, room.z + k * 1.3) * UP, PAL.glass, M.Glass, { shape = CYL, t = 0.3 })
	end
	part(f.decor, "Rug", Vector3.new(12, 0.06, 8), CFrame.new(room.x, 0.13, room.z + 4), C(150, 110, 120), M.Fabric)
end

function DECOR.hedgecourt(f, room) -- the Hedge Court: an open duelling ground
	buildFloor(f, room, "lawn")
	local c = Vector3.new(room.x, 0, room.z)
	part(f.decor, "DuelRing", Vector3.new(0.06, 52, 52), CFrame.new(c + Vector3.new(0, 0.11, 0)) * UP, PAL.stone, M.Limestone, { shape = CYL })
	part(f.decor, "DuelGrass", Vector3.new(0.07, 49, 49), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, PAL.lawnDark, M.Grass, { shape = CYL })
	corners(f, room, 3)
end

function DECOR.pergola(f, room) -- the Long Pergola
	buildFloor(f, room, "flags")
	-- Pergola posts along both long walls, wound with vines and roses (the beams overhead would hide the fight).
	for _, s in ipairs({ -1, 1 }) do
		for k = -3, 3 do
			local p = Vector3.new(room.x + s * (room.w / 2 - 1.4), 0, room.z + k * 12)
			part(f.decor, "PergolaPost", Vector3.new(0.9, 7.6, 0.9), CFrame.new(p + Vector3.new(0, 3.8, 0)), PAL.white, M.Wood, { shadow = true })
			part(f.decor, "Vine", Vector3.new(1.3, 5, 1.3), CFrame.new(p + Vector3.new(0, 3.4, 0)), PAL.hedge, M.Grass, { t = 0.2 })
			bloom(f.decor, p + Vector3.new(0, 6.2, 0), 0.9)
		end
	end
	-- Five squares set in the path, one for each floor (their mosaics come later): bone, gold, night blue, amber, and
	-- the fifth bare.
	for k, color in ipairs({ C(222, 214, 190), C(220, 180, 90), C(60, 70, 130), C(200, 130, 60), C(240, 238, 230) }) do
		local z = room.z + 32 - (k - 1) * 16
		part(f.decor, "MosaicFrame", Vector3.new(7, 0.12, 7), CFrame.new(room.x, 0.11, z), PAL.stoneDark, M.Limestone)
		part(f.decor, "Mosaic", Vector3.new(6, 0.13, 6), CFrame.new(room.x, 0.12, z), color, M.Slate)
	end
end

function DECOR.crypt(f, room) -- The Crown: the Heartwood's terrace (the boss room)
	buildFloor(f, room, "lawn")
	local c = Vector3.new(room.x, 0, room.z)
	part(f.decor, "CrownRing", Vector3.new(0.06, 76, 76), CFrame.new(c + Vector3.new(0, 0.11, 0)) * UP, PAL.stone, M.Limestone, { shape = CYL })
	part(f.decor, "CrownGrass", Vector3.new(0.07, 72, 72), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, PAL.lawn, M.Grass, { shape = CYL })
	-- Roots running out across the lawn from where the Heartwood stands.
	local root = c + Vector3.new(0, 0, -14)
	for k = 0, 9 do
		local a = k * math.pi / 5 + rng:NextNumber(-0.2, 0.2)
		local len = rng:NextNumber(14, 24)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		part(f.decor, "Root", Vector3.new(1.2, 0.3, len), CFrame.lookAt(root + dir * (len / 2 + 5) + Vector3.new(0, 0.2, 0), root + dir * (len + 5) + Vector3.new(0, 0.2, 0)), PAL.bark:Lerp(PAL.woodDark, 0.25), M.Wood)
	end
	-- Its four hedge pillars (the room's own, kept in every fight here).
	for _, p in ipairs(room.pillars) do
		local x, z = room.x + p[1], room.z + p[2]
		local size = p[3] or 4
		part(f.solid, "Pillar", Vector3.new(size, 8, size), CFrame.new(x, 4, z), PAL.hedge, M.Grass, { solid = true })
		part(f.decor, "PillarKerb", Vector3.new(size + 1, 0.8, size + 1), CFrame.new(x, 0.4, z), PAL.stone, M.Limestone)
		part(f.decor, "Topiary", Vector3.one * (size * 0.9), CFrame.new(x, 8 + size * 0.4, z), PAL.hedgeLight, M.Grass, { shape = BALL })
	end
	corners(f, room, 3.5)
end

function DECOR.shrine(f, room) -- the Bramble Shrine
	buildFloor(f, room, "flags")
	corners(f, room, 3)
end

function DECOR.vault(f, room) -- the Seed Vault
	buildFloor(f, room, "flags")
	-- A cabinet of seed drawers along the north wall.
	local n = room.z - room.d / 2
	part(f.decor, "Drawers", Vector3.new(12, 4, 1.6), CFrame.new(room.x, 2, n + 1), PAL.woodDark, M.Wood, { shadow = true })
	for i = -2, 2 do
		for j = 0, 2 do
			part(f.decor, "Knob", Vector3.one * 0.3, CFrame.new(room.x + i * 2.2, 0.9 + j * 1.2, n + 1.85), PAL.bronze, M.Metal, { shape = BALL })
		end
	end
end

-- Corridors and passages ---------------------------------------------------------------------------
-- A walk between rooms: flagstones between clipped hedges.
local corridorBoxes = {} -- (the footprint of each walk, kept clear of the lawn's trees and bushes)
local function walk(f, from, to, width, name)
	local mid, len = (from + to) / 2, (to - from).Magnitude
	local alongX = math.abs((to - from).X) > math.abs((to - from).Z)
	local function sz(l, w, h) return alongX and Vector3.new(l, h, w) or Vector3.new(w, h, l) end
	local function at(o, y) return mid + (alongX and Vector3.new(o, y, 0) or Vector3.new(0, y, o)) end
	part(f.floors, name, sz(len, width + 2, 1), CFrame.new(mid.X, -0.5, mid.Z), PAL.grout, M.Concrete, { solid = true })
	local n = math.max(1, math.floor(len / 3))
	for k = 0, n - 1 do
		local o = -len / 2 + (k + 0.5) * len / n
		part(f.floors, "Flag", sz(len / n - 0.2, width - 4.4, 0.1), CFrame.new(at(o, 0.05)), PAL.stone:Lerp(PAL.stoneDark, rng:NextNumber(0, 0.5)), M.Limestone)
	end
	for _, s in ipairs({ -1, 1 }) do
		local edge = alongX and Vector3.new(0, 0, s * (width / 2 - 1.1)) or Vector3.new(s * (width / 2 - 1.1), 0, 0)
		part(f.floors, "Grass", sz(len, 2.2, 0.1), CFrame.new(mid + edge + Vector3.new(0, 0.05, 0)), PAL.lawn, M.Grass)
		local off = alongX and Vector3.new(0, 0, s * (width / 2 + 1)) or Vector3.new(s * (width / 2 + 1), 0, 0)
		local wl = len - 4
		if wl > 0.05 then hedge(f, sz(wl, 2, WALL_H), CFrame.new(mid + off + Vector3.new(0, WALL_H / 2, 0)), wl) end
	end
	table.insert(corridorBoxes, { x = mid.X, z = mid.Z, hx = (alongX and len / 2 or width / 2 + 2), hz = (alongX and width / 2 + 2 or len / 2) })
end
local function corridor(f, c)
	local a, b = Shared.ROOM_BY_ID[c[1]], Shared.ROOM_BY_ID[c[3]]
	walk(f, Shared.doorSpot(a, c[2]), Shared.doorSpot(b, c[4]), 12, "Corridor")
end
-- The hidden passage from the gap in a room's wall to its secret room's side (for the secrets in Shared.SECRETS).
local function passage(f, room, side, secret)
	local back = side == "E" and "W" or side == "W" and "E" or side == "N" and "S" or "N"
	walk(f, Shared.doorSpot(room, side), Shared.doorSpot(secret, back), Shared.SECRET_GAP, "Passage")
end

-- The grounds -------------------------------------------------------------------------------------
-- The roof itself: a lawn under and between every room, with flowering trees, clipped bushes and flower beds out on
-- it (never on a room or a walk, nor close enough to show over a wall into one).
local function inUse(x, z, pad)
	for _, r in ipairs(Shared.ROOMS) do
		if r.floor == FLOOR and math.abs(x - r.x) < r.w / 2 + 3 + pad and math.abs(z - r.z) < r.d / 2 + 3 + pad then return true end
	end
	for _, box in ipairs(corridorBoxes) do
		if math.abs(x - box.x) < box.hx + pad and math.abs(z - box.z) < box.hz + pad then return true end
	end
	return false
end
local function grounds(parent)
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, r in ipairs(Shared.ROOMS) do
		if r.floor == FLOOR then
			x0, x1 = math.min(x0, r.x - r.w / 2), math.max(x1, r.x + r.w / 2)
			z0, z1 = math.min(z0, r.z - r.d / 2), math.max(z1, r.z + r.d / 2)
		end
	end
	local MARGIN = 130 -- (the camera sees about 80 studs to each side)
	x0, x1, z0, z1 = x0 - MARGIN, x1 + MARGIN, z0 - MARGIN, z1 + MARGIN
	part(parent, "Lawn", Vector3.new(x1 - x0, 1, z1 - z0), CFrame.new((x0 + x1) / 2, -1.6, (z0 + z1) / 2), PAL.lawnDark, M.Grass)
	local count = 0
	for _ = 1, math.floor((x1 - x0) * (z1 - z0) / 1100) do
		local x, z = rng:NextNumber(x0, x1), rng:NextNumber(z0, z1)
		local roll = rng:NextNumber()
		local pos = Vector3.new(x, -1.1, z)
		if roll < 0.3 then
			local size = rng:NextNumber(7, 11)
			if not inUse(x, z, size * 0.6 + 4) then
				tree(parent, pos, size)
				count += 1
			end
		elseif roll < 0.7 then
			local size = rng:NextNumber(2.5, 5)
			if not inUse(x, z, size) then
				bush(parent, pos, size)
				count += 1
			end
		else
			local sx, sz = rng:NextNumber(4, 9), rng:NextNumber(2, 4)
			if rng:NextNumber() < 0.5 then sx, sz = sz, sx end
			if not inUse(x, z, math.max(sx, sz) / 2 + 1) then
				bed(parent, pos, sx, sz)
				count += 1
			end
		end
	end
	return count
end

-- The cover each run's layout is cut from (see GServer's applyRemix): a clipped hedge block 4 across (scaled to each
-- pillar's size), on a stone kerb, its top a lighter green. (Only "Pillar" is solid; the rest is for show.)
local function pillarTemplate()
	local storage = game:GetService("ServerStorage")
	local old = storage:FindFirstChild("PillarTemplate5")
	if old and not old:GetAttribute("GardenStandIn") then return "kept the PillarTemplate5 already there" end
	if old then old:Destroy() end
	local m = Instance.new("Model")
	m.Name = "PillarTemplate5"
	m:SetAttribute("GardenStandIn", true) -- (made by this builder: a Blender one, without this, is never replaced)
	part(m, "Pillar", Vector3.new(4, 6, 4), CFrame.new(0, 3, 0), PAL.hedge, M.Grass, { solid = true })
	part(m, "HedgeTop", Vector3.new(4.2, 0.6, 4.2), CFrame.new(0, 6.1, 0), PAL.hedgeLight, M.Grass)
	part(m, "Kerb", Vector3.new(4.6, 0.8, 4.6), CFrame.new(0, 0.4, 0), PAL.stone, M.Limestone)
	m.Parent = storage
	return "made a stand-in PillarTemplate5"
end

-- Builds it all.
function B.build()
	Shared = assert(loadstring(game:GetService("ReplicatedStorage").GShared.Source), "GShared doesn't compile")()
	-- Out with the old floor 5 (a previous build): only what this builder makes, by name.
	local mine = { Corridors5 = true, Grounds5 = true }
	for _, room in ipairs(Shared.ROOMS) do
		if room.floor == FLOOR then mine[room.id] = true end
	end
	for _, g in ipairs({ D.Floors, D.Solid, D.Decor }) do
		for _, c in ipairs(g:GetChildren()) do
			if c:IsA("Folder") and mine[c.Name] then c:Destroy() end
		end
	end
	for _, door in ipairs(D.Solid.Doors:GetChildren()) do
		local id = door.Name:match("^(.+)_%a$")
		if id and mine[id] and Shared.ROOM_BY_ID[id] then door:Destroy() end
	end
	table.clear(corridorBoxes)
	local secretSides = {}
	for _, s in ipairs(Shared.SECRETS) do
		secretSides[s.room] = secretSides[s.room] or {}
		secretSides[s.room][s.side] = true
	end
	local made = 0
	for _, room in ipairs(Shared.ROOMS) do
		if room.floor == FLOOR then
			local f = { floors = folder(D.Floors, room.id), solid = folder(D.Solid, room.id), decor = folder(D.Decor, room.id) }
			local sides = table.clone(secretSides[room.id] or {})
			for _, s in ipairs(Shared.SECRETS) do
				if s.to == room.id then
					local back = s.side == "E" and "W" or s.side == "W" and "E" or s.side == "N" and "S" or "N"
					sides[back] = true
				end
			end
			buildWalls(f, room, sides)
			local decor = DECOR[room.base]
			if decor then decor(f, room) else buildFloor(f, room, "flags") end
			petals(f, room)
			made += #f.floors:GetDescendants() + #f.solid:GetDescendants() + #f.decor:GetDescendants()
			task.wait()
		end
	end
	local cf = { floors = folder(D.Floors, "Corridors5"), solid = folder(D.Solid, "Corridors5"), decor = folder(D.Decor, "Corridors5") }
	for _, c in ipairs(Shared.CORRIDORS) do
		if Shared.ROOM_BY_ID[c[1]].floor == FLOOR then corridor(cf, c) end
	end
	for _, s in ipairs(Shared.SECRETS) do
		if Shared.ROOM_BY_ID[s.room].floor == FLOOR then passage(cf, Shared.ROOM_BY_ID[s.room], s.side, Shared.ROOM_BY_ID[s.to]) end
	end
	made += #cf.floors:GetDescendants() + #cf.solid:GetDescendants() + #cf.decor:GetDescendants()
	local scattered = grounds(folder(D.Decor, "Grounds5"))
	return string.format("%d parts in the rooms and walks, %d things on the lawn; %s", made, scattered, pillarTemplate())
end

return B
