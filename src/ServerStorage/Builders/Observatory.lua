-- Builds floor 3, the Starlit Observatory, into Workspace.Dungeon from GShared's room list (rooms on floor 3):
-- brass-and-glass platforms adrift among the stars, joined by glass bridges, over a starfield.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what
-- it built before (every folder and door ending in "3"), so it can be run again after changes.
local B = {}

local Shared
local D = workspace:WaitForChild("Dungeon")
local FLOOR = 3
local WALL_H = 8
local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
local C = Color3.fromRGB
local PAL = {
	deep = C(12, 14, 32), navy = C(24, 28, 58), tile = C(34, 40, 80), tile2 = C(26, 30, 64),
	marble = C(222, 226, 238), marbleDark = C(70, 78, 120), brass = C(196, 150, 72), brassDark = C(124, 90, 42),
	glass = C(150, 190, 240), ice = C(170, 205, 255), star = C(255, 236, 170), violet = C(160, 100, 240),
	silver = C(190, 198, 215), wood = C(92, 62, 44), parchment = C(226, 210, 170), moon = C(225, 232, 255),
}
local STARS = { C(255, 255, 255), C(200, 220, 255), C(255, 236, 170), C(170, 190, 255) }
local rng = Random.new(3033)

-- A part. opts: solid (collides and stops bullets), class, shape, t (transparency), shadow.
local function part(parent, name, size, cf, color, material, opts)
	opts = opts or {}
	local p = Instance.new(opts.class or "Part")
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
local UP = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder (which runs along X) upright
local FACE = CFrame.Angles(0, math.rad(90), 0) -- turns a cylinder to face along Z

local function folder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- A glowing ball; with light, a lamp.
local function glow(parent, pos, size, color, light, brightness)
	local g = part(parent, "Glow", Vector3.one * size, CFrame.new(pos), color, M.Neon, { shape = BALL })
	if light then
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness = color, light, brightness or 1.3
		l.Parent = g
	end
	return g
end

-- A flat line from a to b on the floor (or anywhere).
local function line(parent, a, b, width, color, t)
	return part(parent, "Line", Vector3.new(width, 0.04, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, M.Neon, { t = t })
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
-- style: "star" (dark tiles flecked with stars), "marble" (white and blue), "brass" (planks), "garden" (silver
-- grass ringed by a marble walk) or "glass" (clear panes on a brass frame, the stars showing through).
-- Each platform has a brass rim and a keel underneath, so it reads as floating.
local function buildFloor(f, room, style)
	-- (Wide enough to run under the walls, so the doors waiting under the floor can't be seen past them.)
	local base = part(f.floors, "Floor", Vector3.new(room.w + 4, 1, room.d + 4), CFrame.new(room.x, -0.5, room.z), PAL.deep, M.Slate, { solid = true })
	if style == "glass" then
		base.Transparency = 1
		for _, s in ipairs({ -1, 1 }) do
			part(f.decor, "Frame", Vector3.new(room.w + 5, 1.2, 1.4), CFrame.new(room.x, -0.7, room.z + s * (room.d / 2 + 1.8)), PAL.brassDark, M.Metal)
			part(f.decor, "Frame", Vector3.new(1.4, 1.2, room.d + 5), CFrame.new(room.x + s * (room.w / 2 + 1.8), -0.7, room.z), PAL.brassDark, M.Metal)
		end
		for k = -2, 2 do
			part(f.decor, "Beam", Vector3.new(0.5, 0.8, room.d + 4), CFrame.new(room.x + k * room.w / 5, -0.6, room.z), PAL.brassDark, M.Metal)
		end
		for k = -4, 4 do
			part(f.decor, "Beam", Vector3.new(room.w + 4, 0.6, 0.4), CFrame.new(room.x, -0.55, room.z + k * room.d / 9), PAL.brassDark, M.Metal)
		end
	else
		part(f.decor, "Rim", Vector3.new(room.w + 5.4, 1.4, room.d + 5.4), CFrame.new(room.x, -1.6, room.z), PAL.brassDark, M.Metal)
		part(f.decor, "RimGlow", Vector3.new(room.w + 5.6, 0.25, room.d + 5.6), CFrame.new(room.x, -2.1, room.z), PAL.ice, M.Neon, { t = 0.35 })
		part(f.decor, "Keel", Vector3.new(room.w - 2, 3, room.d - 2), CFrame.new(room.x, -3.8, room.z), PAL.navy, M.Slate)
		part(f.decor, "Keel", Vector3.new(room.w * 0.55, 3, room.d * 0.55), CFrame.new(room.x, -6.6, room.z), PAL.deep, M.Slate)
		part(f.decor, "KeelLamp", Vector3.new(0.5, room.w * 0.3, room.w * 0.3), CFrame.new(room.x, -8.2, room.z) * UP, PAL.ice, M.Neon, { shape = CYL, t = 0.2 })
	end
	local n, m = math.max(1, math.floor(room.w / 6 + 0.5)), math.max(1, math.floor(room.d / 6 + 0.5))
	local tw, td = room.w / n, room.d / m
	for i = 0, n - 1 do
		for j = 0, m - 1 do
			local x, z = room.x - room.w / 2 + tw * (i + 0.5), room.z - room.d / 2 + td * (j + 0.5)
			local color, mat, size, t = nil, M.Slate, Vector3.new(tw - 0.2, 0.1, td - 0.2), nil
			local edge = i == 0 or j == 0 or i == n - 1 or j == m - 1
			if style == "marble" or (style == "garden" and edge) then
				color, mat = (i + j) % 2 == 0 and PAL.marble or PAL.marbleDark, M.Marble
				color = color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.06))
			elseif style == "garden" then
				color, mat = C(118, 138, 150):Lerp(C(86, 112, 128), rng:NextNumber()), M.Grass
				size = Vector3.new(tw + 0.02, 0.12, td + 0.02)
			elseif style == "brass" then
				color, mat = PAL.wood:Lerp(C(60, 40, 30), rng:NextNumber(0, 0.6)), M.WoodPlanks
				size = Vector3.new(tw - 0.08, 0.1, td - 0.08)
			elseif style == "glass" then
				color, mat, t = PAL.ice, M.Glass, 0.55
				size = Vector3.new(tw - 0.35, 0.1, td - 0.35)
			else
				color = (i + j) % 2 == 0 and PAL.tile or PAL.tile2
			end
			part(f.floors, "Tile", size, CFrame.new(x, 0.05, z), color, mat, { t = t })
			-- Specks of starlight in the dark floors.
			if style == "star" and rng:NextNumber() < 0.35 then
				local p = Vector3.new(x + rng:NextNumber(-tw / 3, tw / 3), 0.11, z + rng:NextNumber(-td / 3, td / 3))
				part(f.floors, "Speck", Vector3.new(0.3, 0.04, 0.3), CFrame.new(p) * CFrame.Angles(0, math.rad(45), 0), STARS[rng:NextInteger(1, #STARS)], M.Neon)
			end
		end
	end
end

-- A constellation set into the floor: dots joined by faint lines (pts are { x, z } from c, times scale).
local function constellation(f, c, pts, links, scale, color)
	local spots = {}
	for i, p in ipairs(pts) do
		spots[i] = c + Vector3.new(p[1] * scale, 0.14, p[2] * scale)
		part(f.decor, "ConstStar", Vector3.one * (i == 1 and 0.75 or 0.5), CFrame.new(spots[i]), color, M.Neon, { shape = BALL })
	end
	for _, l in ipairs(links) do
		line(f.decor, spots[l[1]], spots[l[2]], 0.14, color, 0.45)
	end
end

-- A compass rose in the floor: eight points in brass and ice-blue, inside a brass ring.
local function compass(f, c, r)
	part(f.decor, "RoseRing", Vector3.new(0.06, r * 2 + 1, r * 2 + 1), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
	part(f.decor, "RoseDisc", Vector3.new(0.07, r * 2, r * 2), CFrame.new(c + Vector3.new(0, 0.13, 0)) * UP, PAL.deep, M.Slate, { shape = CYL })
	for k = 0, 7 do
		local a = k * math.pi / 4
		local len = k % 2 == 0 and r or r * 0.6
		local dir = Vector3.new(math.sin(a), 0, -math.cos(a))
		part(f.decor, "RosePoint", Vector3.new(len * 0.24, 0.06, len), CFrame.lookAt(c + dir * len / 2 + Vector3.new(0, 0.16, 0), c + dir * len + Vector3.new(0, 0.16, 0)) * CFrame.Angles(0, 0, 0),
			k % 2 == 0 and PAL.brass or PAL.ice, k % 2 == 0 and M.Metal or M.Neon)
	end
	part(f.decor, "RoseHub", Vector3.one * 1.1, CFrame.new(c + Vector3.new(0, 0.2, 0)), PAL.star, M.Neon, { shape = BALL })
end

-- Walls ----------------------------------------------------------------------------------------
-- Glass walls on a dark marble base with brass mullions and a brass rail; doorways (12 wide) between marble
-- pylons topped with lamps, under a brass arch; a plain gap on a secret's side (its blocker is added by the server
-- each run); brass corner towers with domes.
local function buildWalls(solid, decor, room, secretSides)
	local doors = {}
	for _, s in ipairs(room.doors) do doors[s] = true end
	for _, side in ipairs({ "N", "S", "E", "W" }) do
		local c, axis, len, inward = sideInfo(room, side)
		local function sz(l, h, t) return axis == "x" and Vector3.new(l, h, t) or Vector3.new(t, h, l) end
		local gap = doors[side] and Shared.DOOR_WIDTH or secretSides[side] and Shared.SECRET_GAP or nil
		local function seg(from, to)
			local L = to - from
			if L <= 0.05 then return end
			local mid = (from + to) / 2
			local w = part(solid, "Wall", sz(L, WALL_H, 2), CFrame.new(along(axis, c, mid, WALL_H / 2)), PAL.glass, M.Glass, { solid = true, t = 0.62 })
			w.CastShadow = false
			part(decor, "WallBase", sz(L + 0.1, 2.6, 2.3), CFrame.new(along(axis, c, mid, 1.3)), PAL.navy, M.Marble)
			part(decor, "Sill", sz(L + 0.2, 0.3, 2.6), CFrame.new(along(axis, c, mid, 2.75)), PAL.brass, M.Metal)
			part(decor, "Rail", sz(L + 0.6, 0.45, 2.7), CFrame.new(along(axis, c, mid, 8.2)), PAL.brass, M.Metal)
			local count = math.floor(L / 5)
			for k = 1, count do
				local o = from + L * k / (count + 1)
				part(decor, "Mullion", sz(0.3, 5.3, 2.25), CFrame.new(along(axis, c, o, 5.4)), PAL.brass, M.Metal)
			end
		end
		if gap then
			seg(-len / 2, -gap / 2)
			seg(gap / 2, len / 2)
			if doors[side] then
				for _, s in ipairs({ -1, 1 }) do
					local pos = along(axis, c, s * (gap / 2 + 1.6))
					part(solid, "Post", Vector3.new(3, 9.5, 3), CFrame.new(pos + Vector3.new(0, 4.75, 0)), PAL.marble, M.Marble, { solid = true })
					part(decor, "PostBand", Vector3.new(3.3, 0.4, 3.3), CFrame.new(pos + Vector3.new(0, 2.8, 0)), PAL.brass, M.Metal)
					part(decor, "PostCap", Vector3.new(3.6, 0.6, 3.6), CFrame.new(pos + Vector3.new(0, 9.8, 0)), PAL.brass, M.Metal)
					part(decor, "PostOrb", Vector3.one * 1.4, CFrame.new(pos + Vector3.new(0, 10.8, 0)), PAL.ice, M.Neon, { shape = BALL })
				end
				-- A low brass arch over the doorway, a star at its crown.
				local pts = {}
				for k = 0, 8 do
					local a = k / 8 * math.pi
					table.insert(pts, along(axis, c, math.cos(a) * 7.6, 10 + math.sin(a) * 2.6))
				end
				for k = 1, #pts - 1 do
					part(decor, "Arch", Vector3.new(0.7, 0.7, (pts[k + 1] - pts[k]).Magnitude + 0.3), CFrame.lookAt((pts[k] + pts[k + 1]) / 2, pts[k + 1]), PAL.brass, M.Metal)
				end
				part(decor, "ArchStar", Vector3.new(1.3, 1.3, 0.4), CFrame.new(along(axis, c, 0, 12.9)) * (axis == "x" and CFrame.new() or FACE) * CFrame.Angles(0, 0, math.rad(45)), PAL.star, M.Neon)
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
			part(solid, "Post", Vector3.new(3.4, 10, 3.4), CFrame.new(p + Vector3.new(0, 5, 0)), PAL.marble, M.Marble, { solid = true })
			part(decor, "TowerBand", Vector3.new(3.7, 0.5, 3.7), CFrame.new(p + Vector3.new(0, 8.4, 0)), PAL.brass, M.Metal)
			part(decor, "Dome", Vector3.one * 3.2, CFrame.new(p + Vector3.new(0, 10, 0)), PAL.brass, M.Metal, { shape = BALL })
			part(decor, "DomeTip", Vector3.new(0.9, 0.9, 0.9), CFrame.new(p + Vector3.new(0, 11.9, 0)) * CFrame.Angles(math.rad(45), math.rad(45), 0), PAL.star, M.Neon)
		end
	end
end

-- Decor pieces ------------------------------------------------------------------------------------
-- A brass telescope on a tripod, aimed up past facing (just decor: the props are the ones that block shots).
local function telescope(f, pos, facing, s)
	s = s or 1.4
	local cf = CFrame.lookAt(pos, pos + facing)
	for k = 0, 2 do
		local a = k * math.pi * 2 / 3 + 0.5
		local foot = (cf * CFrame.new(math.cos(a) * 1.6 * s, 0, math.sin(a) * 1.6 * s)).Position
		local top = (cf * CFrame.new(0, 3.4 * s, 0)).Position
		part(f.decor, "Leg", Vector3.new(0.25 * s, 0.25 * s, (top - foot).Magnitude), CFrame.lookAt((foot + top) / 2, top), PAL.wood, M.Wood)
	end
	local tube = cf * CFrame.new(0, 4 * s, 0) * CFrame.Angles(math.rad(35), 0, 0)
	part(f.decor, "Tube", Vector3.new(4.4 * s, 0.85 * s, 0.85 * s), tube * FACE, PAL.brass, M.Metal, { shape = CYL })
	part(f.decor, "Hood", Vector3.new(1 * s, 1.1 * s, 1.1 * s), tube * CFrame.new(0, 0, -2.3 * s) * FACE, PAL.brassDark, M.Metal, { shape = CYL })
	part(f.decor, "Lens", Vector3.new(0.08, 0.9 * s, 0.9 * s), tube * CFrame.new(0, 0, -2.82 * s) * FACE, PAL.ice, M.Neon, { shape = CYL })
end

-- A planet lamp hanging on a chain over pos: a glowing globe with a ring.
local function planetLamp(f, pos, r, color, light)
	local y = 12.5
	local c = pos + Vector3.new(0, y, 0)
	part(f.decor, "Chain", Vector3.new(0.14, 10, 0.14), CFrame.new(c + Vector3.new(0, r + 5, 0)), PAL.brassDark, M.Metal)
	local planet = part(f.decor, "Planet", Vector3.one * r * 2, CFrame.new(c), color, M.Neon, { shape = BALL, t = 0.05 })
	part(f.decor, "PlanetRing", Vector3.new(0.1, r * 3.6, r * 3.6), CFrame.new(c) * CFrame.Angles(math.rad(20), 0, math.rad(90)), PAL.brass, M.Metal, { shape = CYL })
	if light then
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness = color, light, 1.2
		l.Parent = planet
	end
end

-- A star chart on a wall's inside face (facing: into the room): a dark panel in a brass frame, stars and lines.
local function chart(f, pos, facing, w, h)
	local cf = CFrame.lookAt(pos, pos + facing)
	part(f.decor, "ChartFrame", Vector3.new(w + 0.6, h + 0.6, 0.2), cf * CFrame.new(0, 0, 0.1), PAL.brass, M.Metal)
	part(f.decor, "Chart", Vector3.new(w, h, 0.22), cf, PAL.deep, M.SmoothPlastic)
	local dots = {}
	for k = 1, 7 do
		local p = (cf * CFrame.new(rng:NextNumber(-w / 2 + 0.5, w / 2 - 0.5), rng:NextNumber(-h / 2 + 0.5, h / 2 - 0.5), -0.14)).Position
		dots[k] = p
		part(f.decor, "ChartStar", Vector3.one * rng:NextNumber(0.2, 0.4), CFrame.new(p), STARS[rng:NextInteger(1, #STARS)], M.Neon, { shape = BALL })
	end
	for k = 1, 5 do
		local a, b = dots[k], dots[k + 1]
		part(f.decor, "ChartLine", Vector3.new(0.06, 0.06, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), PAL.ice, M.Neon, { t = 0.5 })
	end
	part(f.decor, "ChartArc", Vector3.new(0.05, h * 0.9, h * 0.9), cf * CFrame.new(0, 0, -0.13) * FACE, PAL.brass, M.Metal, { shape = CYL, t = 0.6 })
end

-- An armillary sphere on a stand: three brass rings round a glowing core.
local function armillary(f, pos, s)
	s = s or 1
	part(f.decor, "Stand", Vector3.new(2.6 * s, 0.6 * s, 0.6 * s), CFrame.new(pos + Vector3.new(0, 1.3 * s, 0)) * UP, PAL.brassDark, M.Metal, { shape = CYL })
	part(f.decor, "StandFoot", Vector3.new(0.4, 1.8 * s, 1.8 * s), CFrame.new(pos + Vector3.new(0, 0.2, 0)) * UP, PAL.brassDark, M.Metal, { shape = CYL })
	local c = pos + Vector3.new(0, 4 * s, 0)
	for k, rot in ipairs({ CFrame.Angles(0, 0, 0), CFrame.Angles(0, math.rad(90), 0), CFrame.Angles(0, math.rad(45), math.rad(70)) }) do
		part(f.decor, "Ring", Vector3.new(0.14, 2.8 * s + k * 0.2, 2.8 * s + k * 0.2), CFrame.new(c) * rot, PAL.brass, M.Metal, { shape = CYL })
	end
	part(f.decor, "Core", Vector3.one * 0.8 * s, CFrame.new(c), PAL.star, M.Neon, { shape = BALL })
end

-- A cluster of crystals at pos.
local function crystals(f, pos, n, color)
	for _ = 1, n do
		local h = rng:NextNumber(1.2, 3.4)
		local p = pos + Vector3.new(rng:NextNumber(-1.4, 1.4), h / 2 - 0.2, rng:NextNumber(-1.4, 1.4))
		part(f.decor, "Crystal", Vector3.new(rng:NextNumber(0.5, 0.9), h, rng:NextNumber(0.5, 0.9)), CFrame.new(p) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6), rng:NextNumber(-0.4, 0.4)),
			color, rng:NextNumber() < 0.5 and M.Neon or M.Glass, { t = 0.15 })
	end
end

-- Each room's own furnishing (around the walls and corners, clear of the middle where the pillars and props go).
local DECOR = {}

function DECOR.start(f, room)
	buildFloor(f, room, "marble")
	compass(f, Vector3.new(room.x, 0, room.z - 2), 9)
	local n = room.z - room.d / 2 + 0.2
	for _, sx in ipairs({ -1, 1 }) do
		chart(f, Vector3.new(room.x + sx * 12, 5.2, n), Vector3.new(0, 0, 1), 6, 3.6)
	end
	telescope(f, Vector3.new(room.x - 16, 0, room.z - 15), Vector3.new(1, 0, -1), 1.3)
	armillary(f, Vector3.new(room.x + 17, 0, room.z - 16), 1)
	-- The way you came up: dark steps down under an arch on the south wall.
	local s = room.z + room.d / 2
	part(f.decor, "StairArch", Vector3.new(10, 7, 0.3), CFrame.new(room.x, 3.6, s - 0.1), C(8, 8, 20), M.SmoothPlastic)
	for k = 1, 4 do
		part(f.decor, "StairStep", Vector3.new(9, 0.4, 0.8), CFrame.new(room.x, 0.4 * (5 - k) - 0.1, s - 0.6 - k * 0.7), PAL.marbleDark:Lerp(Color3.new(0, 0, 0), k * 0.15), M.Marble)
	end
	local plaque = part(f.decor, "Plaque", Vector3.new(16, 0.25, 3.2), CFrame.new(room.x, 0.24, room.z + 13), PAL.navy, M.Slate)
	part(f.decor, "PlaqueRim", Vector3.new(16.6, 0.2, 3.8), CFrame.new(room.x, 0.2, room.z + 13), PAL.brass, M.Metal)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Top
	g.PixelsPerStud = 40
	g.LightInfluence = 0
	g.Parent = plaque
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "THE STARLIT OBSERVATORY"
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = C(255, 225, 150)
	t.Parent = g
end

function DECOR.starhall(f, room)
	buildFloor(f, room, "star")
	-- The Great Bear, across the middle of the floor.
	constellation(f, Vector3.new(room.x, 0, room.z), { { -3, -1 }, { -1.6, -1.2 }, { -0.4, -0.8 }, { 0.8, -0.6 }, { 1.2, 0.6 }, { 2.8, 0.8 }, { 3, -0.6 } },
		{ { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 5, 6 }, { 6, 7 }, { 7, 4 } }, 6, PAL.ice)
	local n = room.z - room.d / 2 + 0.2
	for _, sx in ipairs({ -1, 1 }) do
		chart(f, Vector3.new(room.x + sx * 22, 5.2, n), Vector3.new(0, 0, 1), 7, 3.8)
		chart(f, Vector3.new(room.x + sx * (room.w / 2 - 0.2), 5.2, room.z - 14), Vector3.new(-sx, 0, 0), 6, 3.6)
		armillary(f, Vector3.new(room.x + sx * (room.w / 2 - 4), 0, room.z + room.d / 2 - 4), 1)
		telescope(f, Vector3.new(room.x + sx * (room.w / 2 - 4), 0, room.z - room.d / 2 + 4), Vector3.new(sx, 0, -1), 1.2)
	end
	planetLamp(f, Vector3.new(room.x - 16, 0, room.z), 1.4, C(150, 190, 255), nil)
	planetLamp(f, Vector3.new(room.x + 16, 0, room.z), 1.2, C(255, 180, 120), nil)
end

function DECOR.orrery(f, room)
	buildFloor(f, room, "marble")
	local c = Vector3.new(room.x, 0, room.z)
	-- Orbits drawn round it in the floor.
	for k, r in ipairs({ 8, 12, 16, 21 }) do
		part(f.decor, "OrbitLine", Vector3.new(0.05, r * 2 + 0.5, r * 2 + 0.5), CFrame.new(c + Vector3.new(0, 0.11 + k * 0.004, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
		part(f.decor, "OrbitFill", Vector3.new(0.05, r * 2 - 0.2, r * 2 - 0.2), CFrame.new(c + Vector3.new(0, 0.112 + k * 0.004, 0)) * UP, (k % 2 == 0) and PAL.marble or C(200, 206, 226), M.Marble, { shape = CYL })
	end
	-- The great orrery: a solid brass drum (kept clear in every layout), a column, the sun on top, and the
	-- planets on long arms turning slowly overhead (the Spin models turn on players' screens).
	part(f.solid, "Orrery", Vector3.new(2.4, 9, 9), CFrame.new(c + Vector3.new(0, 1.2, 0)) * UP, PAL.brass, M.Metal, { shape = CYL, solid = true })
	part(f.decor, "OrreryTop", Vector3.new(0.4, 9.6, 9.6), CFrame.new(c + Vector3.new(0, 2.5, 0)) * UP, PAL.brassDark, M.Metal, { shape = CYL })
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2
		part(f.decor, "Zodiac", Vector3.new(0.6, 0.15, 0.6), CFrame.new(c + Vector3.new(math.cos(a) * 4.2, 2.75, math.sin(a) * 4.2)) * CFrame.Angles(0, a, 0), PAL.star, M.Neon)
	end
	part(f.decor, "Column", Vector3.new(9, 1, 1), CFrame.new(c + Vector3.new(0, 7, 0)) * UP, PAL.brassDark, M.Metal, { shape = CYL })
	local sun = glow(f.decor, c + Vector3.new(0, 12, 0), 3.4, C(255, 205, 100), 46, 1.6)
	sun.Name = "Sun"
	part(f.decor, "Corona", Vector3.one * 4.6, CFrame.new(c + Vector3.new(0, 12, 0)), C(255, 160, 60), M.Neon, { shape = BALL, t = 0.75 })
	for ring, spec in ipairs({ { spin = 0.22, y = 10.2, planets = { { 9, 1.1, C(225, 120, 80) }, { 15, 1.6, C(90, 160, 235) }, { 21, 1.3, C(190, 220, 140) } } },
		{ spin = -0.4, y = 8.8, planets = { { 6, 0.8, C(230, 220, 200) }, { 12, 1, C(210, 150, 230) } } } }) do
		local model = Instance.new("Model")
		model.Name = "OrreryArms" .. ring
		local hub = part(model, "Hub", Vector3.new(0.8, 1.6, 1.6), CFrame.new(c + Vector3.new(0, spec.y, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
		model.PrimaryPart = hub
		for k, pl in ipairs(spec.planets) do
			local a = k * 2.4 + ring
			local pos = c + Vector3.new(math.cos(a) * pl[1], spec.y, math.sin(a) * pl[1])
			local from = c + Vector3.new(0, spec.y, 0)
			part(model, "Arm", Vector3.new(0.18, 0.18, pl[1]), CFrame.lookAt((from + pos) / 2, pos), PAL.brass, M.Metal)
			part(model, "Drop", Vector3.new(0.12, 1.2, 0.12), CFrame.new(pos - Vector3.new(0, 0.6, 0)), PAL.brass, M.Metal)
			part(model, "Planet", Vector3.one * pl[2] * 2, CFrame.new(pos - Vector3.new(0, 1.2 + pl[2], 0)), pl[3], M.SmoothPlastic, { shape = BALL })
			if k == 2 then part(model, "Ring", Vector3.new(0.1, pl[2] * 3.6, pl[2] * 3.6), CFrame.new(pos - Vector3.new(0, 1.2 + pl[2], 0)) * CFrame.Angles(math.rad(25), 0, math.rad(90)), PAL.star, M.Neon, { shape = CYL, t = 0.3 }) end
		end
		model:SetAttribute("Spin", spec.spin)
		model.Parent = f.decor
	end
	local n = room.z - room.d / 2 + 0.2
	chart(f, Vector3.new(room.x - 18, 5.2, n), Vector3.new(0, 0, 1), 6, 3.6)
	chart(f, Vector3.new(room.x + 18, 5.2, n), Vector3.new(0, 0, 1), 6, 3.6)
	armillary(f, Vector3.new(room.x - room.w / 2 + 4, 0, room.z + room.d / 2 - 4), 1)
	armillary(f, Vector3.new(room.x + room.w / 2 - 4, 0, room.z + room.d / 2 - 4), 1)
end

function DECOR.gallery(f, room)
	buildFloor(f, room, "marble")
	local n = room.z - room.d / 2
	-- Great lenses on brass stands along the north wall.
	for k = -2, 2 do
		local p = Vector3.new(room.x + k * 11, 0, n + 2.4)
		part(f.decor, "LensStand", Vector3.new(0.5, 4.2, 0.5), CFrame.new(p + Vector3.new(0, 2.1, 0)), PAL.brassDark, M.Metal)
		part(f.decor, "LensFoot", Vector3.new(2.4, 0.3, 1.4), CFrame.new(p + Vector3.new(0, 0.15, 0)), PAL.brassDark, M.Metal)
		local s = 3 + (k % 2) * 0.8
		part(f.decor, "LensRim", Vector3.new(0.4, s + 0.5, s + 0.5), CFrame.new(p + Vector3.new(0, 4.4 + s / 2, 0)) * FACE, PAL.brass, M.Metal, { shape = CYL })
		part(f.decor, "Lens", Vector3.new(0.3, s, s), CFrame.new(p + Vector3.new(0, 4.4 + s / 2, 0.05)) * FACE, PAL.ice, M.Glass, { shape = CYL, t = 0.3 })
		part(f.decor, "LensGleam", Vector3.new(0.32, s * 0.25, s * 0.25), CFrame.new(p + Vector3.new(-s * 0.2, 4.4 + s * 0.68, 0.1)) * FACE, C(255, 255, 255), M.Neon, { shape = CYL, t = 0.2 })
	end
	-- Glass cases of fallen stars down the side walls.
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local p = Vector3.new(room.x + sx * (room.w / 2 - 2.4), 0, room.z + sz * 13)
			part(f.decor, "CaseBase", Vector3.new(3, 2.4, 3), CFrame.new(p + Vector3.new(0, 1.2, 0)), PAL.navy, M.Marble)
			part(f.decor, "CaseTrim", Vector3.new(3.2, 0.25, 3.2), CFrame.new(p + Vector3.new(0, 2.45, 0)), PAL.brass, M.Metal)
			part(f.decor, "Case", Vector3.new(2.8, 2.6, 2.8), CFrame.new(p + Vector3.new(0, 3.85, 0)), PAL.glass, M.Glass, { t = 0.7 })
			part(f.decor, "Meteorite", Vector3.new(1.4, 1.1, 1.2), CFrame.new(p + Vector3.new(0, 3.2, 0)) * CFrame.Angles(0.4, rng:NextNumber(0, 6), 0.3), C(70, 60, 64), M.Basalt)
			part(f.decor, "Vein", Vector3.new(0.3, 0.9, 0.3), CFrame.new(p + Vector3.new(0.3, 3.4, -0.4)) * CFrame.Angles(0.6, 0, 0.5), C(255, 150, 70), M.Neon)
		end
		chart(f, Vector3.new(room.x + sx * (room.w / 2 - 0.2), 5.2, room.z), Vector3.new(-sx, 0, 0), 6, 3.6)
	end
	planetLamp(f, Vector3.new(room.x, 0, room.z), 1.5, C(170, 210, 255), nil)
end

function DECOR.armory(f, room)
	buildFloor(f, room, "brass")
	local n = room.z - room.d / 2
	for k = -1, 1 do
		-- Star emblems on the north wall.
		local p = Vector3.new(room.x + k * 9, 5, n + 0.3)
		part(f.decor, "Emblem", Vector3.new(0.3, 3.4, 3.4), CFrame.new(p) * FACE, PAL.navy, M.Metal, { shape = CYL })
		part(f.decor, "EmblemRim", Vector3.new(0.25, 3.8, 3.8), CFrame.new(p - Vector3.new(0, 0, 0.05)) * FACE, PAL.brass, M.Metal, { shape = CYL })
		for r = 0, 1 do
			part(f.decor, "EmblemStar", Vector3.new(0.5, 2.4, 0.3), CFrame.new(p + Vector3.new(0, 0, 0.2)) * CFrame.Angles(0, 0, math.rad(45 * r)), PAL.star, M.Neon)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		local x = room.x + sx * (room.w / 2 - 1)
		part(f.decor, "Rack", Vector3.new(0.6, 0.6, 12), CFrame.new(x, 1.2, room.z), PAL.brassDark, M.Metal)
		part(f.decor, "Rack", Vector3.new(0.6, 0.6, 12), CFrame.new(x, 5.4, room.z), PAL.brassDark, M.Metal)
		for k = -2, 2 do
			local z = room.z + k * 2.4
			part(f.decor, "Barrel", Vector3.new(0.3, 5.4, 0.3), CFrame.new(x, 3.6, z), PAL.brass, M.Metal)
			part(f.decor, "Stock", Vector3.new(0.4, 1.6, 0.7), CFrame.new(x, 1.6, z), PAL.wood, M.Wood)
			part(f.decor, "Muzzle", Vector3.one * 0.4, CFrame.new(x, 6.4, z), PAL.ice, M.Neon, { shape = BALL })
		end
	end
	glow(f.decor, Vector3.new(room.x, 9, room.z), 1.2, PAL.star, 22, 1)
end

function DECOR.planetarium(f, room)
	buildFloor(f, room, "star")
	local c = Vector3.new(room.x, 0, room.z)
	-- A ring of the zodiac round the floor, and the star projector in the middle.
	part(f.decor, "ZodiacRing", Vector3.new(0.05, 58, 58), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
	part(f.decor, "ZodiacFill", Vector3.new(0.05, 56.6, 56.6), CFrame.new(c + Vector3.new(0, 0.125, 0)) * UP, PAL.deep, M.Slate, { shape = CYL })
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2
		local p = c + Vector3.new(math.cos(a) * 25, 0, math.sin(a) * 25)
		local pts, links = {}, {}
		for q = 1, 4 do
			table.insert(pts, { rng:NextNumber(-1, 1), rng:NextNumber(-1, 1) })
			if q > 1 then table.insert(links, { q - 1, q }) end
		end
		constellation(f, p, pts, links, 2.2, k % 2 == 0 and PAL.ice or PAL.star)
	end
	part(f.solid, "Projector", Vector3.new(2.6, 7, 7), CFrame.new(c + Vector3.new(0, 1.3, 0)) * UP, PAL.navy, M.Marble, { shape = CYL, solid = true })
	part(f.decor, "ProjectorTrim", Vector3.new(0.4, 7.4, 7.4), CFrame.new(c + Vector3.new(0, 2.7, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
	part(f.decor, "ProjectorNeck", Vector3.new(3, 1.2, 1.2), CFrame.new(c + Vector3.new(0, 4.2, 0)) * UP, PAL.brassDark, M.Metal, { shape = CYL })
	local head = Instance.new("Model")
	head.Name = "ProjectorHead"
	local globe = part(head, "Globe", Vector3.one * 3.4, CFrame.new(c + Vector3.new(0, 6.6, 0)), C(20, 22, 44), M.Metal, { shape = BALL })
	head.PrimaryPart = globe
	for k = 1, 22 do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.2, 1), rng:NextNumber(-1, 1)).Unit
		local p = globe.Position + dir * 1.7
		part(head, "Pinhole", Vector3.one * 0.3, CFrame.new(p), STARS[rng:NextInteger(1, #STARS)], M.Neon, { shape = BALL })
		if k <= 6 then
			local far = p + dir * 9
			part(head, "Beam", Vector3.new(0.2, 0.2, 9), CFrame.lookAt((p + far) / 2, far), PAL.ice, M.Neon, { t = 0.75 })
		end
	end
	head:SetAttribute("Spin", 0.35)
	head.Parent = f.decor
	glow(f.decor, c + Vector3.new(0, 6.6, 0), 0.01, C(150, 130, 255), 50, 1.4).Transparency = 1
	-- Curved rows of seats between the doors.
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local corner = c + Vector3.new(sx * (room.w / 2 - 3), 0, sz * (room.d / 2 - 3))
			for k = 0, 3 do
				local a = k / 3 * math.pi / 2
				local p = corner + Vector3.new(-sx * math.sin(a) * 7, 0, -sz * math.cos(a) * 7) * 0.9
				part(f.decor, "Seat", Vector3.new(2.6, 1.2, 1.6), CFrame.lookAt(p + Vector3.new(0, 0.6, 0), c + Vector3.new(0, 0.6, 0)), C(110, 40, 60), M.Fabric)
				part(f.decor, "SeatBack", Vector3.new(2.6, 1.6, 0.4), CFrame.lookAt(p + Vector3.new(0, 1.6, 0), c + Vector3.new(0, 1.6, 0)) * CFrame.new(0, 0, 0.7), C(90, 30, 50), M.Fabric)
			end
		end
	end
end

function DECOR.garden(f, room)
	buildFloor(f, room, "garden")
	local c = Vector3.new(room.x, 0, room.z)
	-- The moon pool (solid, low enough for bullets to fly over; kept clear in every layout).
	part(f.solid, "Pool", Vector3.new(1.3, 8, 8), CFrame.new(c + Vector3.new(0, 0.65, 0)) * UP, PAL.marble, M.Marble, { shape = CYL, solid = true })
	part(f.decor, "PoolRim", Vector3.new(0.3, 8.5, 8.5), CFrame.new(c + Vector3.new(0, 1.3, 0)) * UP, PAL.silver, M.Metal, { shape = CYL })
	part(f.decor, "Water", Vector3.new(0.1, 7, 7), CFrame.new(c + Vector3.new(0, 1.36, 0)) * UP, C(120, 150, 220), M.Neon, { shape = CYL, t = 0.3 })
	part(f.decor, "Moonlight", Vector3.new(0.1, 2.4, 2.4), CFrame.new(c + Vector3.new(1.2, 1.4, -1)) * UP, PAL.moon, M.Neon, { shape = CYL })
	local l = glow(f.decor, c + Vector3.new(0, 4, 0), 0.01, C(180, 200, 255), 30, 1.1)
	l.Transparency = 1
	-- Moonflowers, silver trees, crystals and stepping stones.
	for _ = 1, 40 do
		local p
		repeat
			p = c + Vector3.new(rng:NextNumber(-room.w / 2 + 5, room.w / 2 - 5), 0, rng:NextNumber(-room.d / 2 + 5, room.d / 2 - 5))
		until (p - c).Magnitude > 7
		part(f.decor, "Stem", Vector3.new(0.12, 0.6, 0.12), CFrame.new(p + Vector3.new(0, 0.3, 0)), C(110, 150, 140), M.Grass)
		part(f.decor, "Moonflower", Vector3.one * 0.55, CFrame.new(p + Vector3.new(0, 0.7, 0)), rng:NextNumber() < 0.7 and PAL.moon or C(190, 170, 255), M.Neon, { shape = BALL })
	end
	for _, spot in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
		local p = c + Vector3.new(spot[1] * (room.w / 2 - 5), 0, spot[2] * (room.d / 2 - 5))
		if spot[2] > 0 and spot[1] > 0 then
			crystals(f, p, 7, C(170, 150, 255))
		else
			part(f.decor, "Trunk", Vector3.new(7, 0.8, 0.8), CFrame.new(p + Vector3.new(0, 3.5, 0)) * UP, PAL.silver, M.Metal, { shape = CYL })
			for k = 1, 5 do
				part(f.decor, "Leaves", Vector3.one * rng:NextNumber(2.2, 3.4), CFrame.new(p + Vector3.new(rng:NextNumber(-1.6, 1.6), 7 + rng:NextNumber(-0.6, 1.2), rng:NextNumber(-1.6, 1.6))), C(205, 218, 240):Lerp(C(160, 180, 230), rng:NextNumber()), M.SmoothPlastic, { shape = BALL, shadow = true })
				if k <= 2 then part(f.decor, "Fruit", Vector3.one * 0.5, CFrame.new(p + Vector3.new(rng:NextNumber(-1.8, 1.8), 5.8, rng:NextNumber(-1.8, 1.8))), PAL.star, M.Neon, { shape = BALL }) end
			end
		end
	end
	for k = 1, 7 do
		local p = c + Vector3.new(0, 0.12, room.d / 2 - k * 3.6)
		if (p - c).Magnitude > 6 then part(f.decor, "SteppingStone", Vector3.new(0.12, 2.2, 2.2), CFrame.new(p + Vector3.new(rng:NextNumber(-0.6, 0.6), 0, 0)) * UP, PAL.marble, M.Marble, { shape = CYL }) end
	end
	-- Glass shards below the cracked pane in the west wall.
	for _ = 1, 8 do
		local p = Vector3.new(room.x - room.w / 2 + rng:NextNumber(0.6, 2), 0.15, room.z + rng:NextNumber(-6, 6))
		part(f.decor, "Shard", Vector3.new(rng:NextNumber(0.3, 0.8), 0.08, rng:NextNumber(0.4, 1)), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), PAL.glass, M.Glass, { t = 0.3 })
	end
end

function DECOR.reliquary(f, room) -- the Chart Room
	buildFloor(f, room, "brass")
	local n = room.z - room.d / 2
	-- A long map table under the north wall, charts spread on it.
	local t = Vector3.new(room.x, 0, n + 3)
	part(f.decor, "MapTable", Vector3.new(14, 2.6, 3.4), CFrame.new(t + Vector3.new(0, 1.3, 0)), PAL.wood, M.Wood)
	for k = -2, 2 do
		local p = t + Vector3.new(k * 2.7, 2.66, rng:NextNumber(-0.3, 0.3))
		part(f.decor, "Map", Vector3.new(2.4, 0.04, 2.2), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), PAL.parchment, M.SmoothPlastic)
		part(f.decor, "Ink", Vector3.new(1.6, 0.05, 0.08), CFrame.new(p + Vector3.new(0, 0.01, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), C(60, 40, 40), M.SmoothPlastic)
	end
	-- A globe of the heavens on a stand, and racks of rolled charts down the east wall.
	local g = Vector3.new(room.x - room.w / 2 + 4, 0, n + 4)
	part(f.decor, "GlobeStand", Vector3.new(3.2, 0.5, 0.5), CFrame.new(g + Vector3.new(0, 1.6, 0)) * UP, PAL.brassDark, M.Metal, { shape = CYL })
	part(f.decor, "Globe", Vector3.one * 2.8, CFrame.new(g + Vector3.new(0, 4.4, 0)), C(40, 60, 130), M.SmoothPlastic, { shape = BALL })
	part(f.decor, "Meridian", Vector3.new(0.15, 3.4, 3.4), CFrame.new(g + Vector3.new(0, 4.4, 0)) * CFrame.Angles(0, math.rad(30), 0), PAL.brass, M.Metal, { shape = CYL })
	for k = 1, 8 do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit
		part(f.decor, "GlobeStar", Vector3.one * 0.25, CFrame.new(g + Vector3.new(0, 4.4, 0) + dir * 1.4), PAL.star, M.Neon, { shape = BALL })
	end
	local x = room.x + room.w / 2 - 1.3
	for row = 0, 2 do
		part(f.decor, "Rack", Vector3.new(1.6, 0.2, 12), CFrame.new(x, 1.2 + row * 2, room.z), PAL.wood, M.Wood)
		for k = -4, 4 do
			part(f.decor, "Scroll", Vector3.new(1.5, 0.45, 0.45), CFrame.new(x, 1.55 + row * 2, room.z + k * 1.3 + rng:NextNumber(-0.2, 0.2)), PAL.parchment:Lerp(C(190, 160, 110), rng:NextNumber()), M.SmoothPlastic, { shape = CYL })
		end
	end
	glow(f.decor, Vector3.new(room.x, 8, room.z), 0.9, C(255, 210, 140), 26, 1.1)
end

function DECOR.bridge(f, room)
	buildFloor(f, room, "glass")
	-- Guide lights down the middle, and comet lamps down the sides.
	for k = -9, 9 do
		part(f.decor, "Guide", Vector3.new(0.5, 0.06, 1.2), CFrame.new(room.x, 0.14, room.z + k * 4), PAL.ice, M.Neon)
	end
	for _, sx in ipairs({ -1, 1 }) do
		for k = -2, 2 do
			local p = Vector3.new(room.x + sx * (room.w / 2 - 1.2), 0, room.z + k * 15)
			part(f.decor, "LampPost", Vector3.new(0.35, 5, 0.35), CFrame.new(p + Vector3.new(0, 2.5, 0)), PAL.brass, M.Metal)
			glow(f.decor, p + Vector3.new(0, 5.4, 0), 0.9, PAL.star, k == 0 and 30 or nil, 1)
			part(f.decor, "CometTail", Vector3.new(0.5, 0.5, 2.2), CFrame.new(p + Vector3.new(0, 5.4, 1.3)), PAL.star, M.Neon, { t = 0.6 })
		end
	end
end

function DECOR.crypt(f, room) -- The Dome (the boss room)
	buildFloor(f, room, "star")
	local c = Vector3.new(room.x, 0, room.z)
	local n = room.z - room.d / 2
	-- The great eclipse in the floor: a dark disc in a burning ring, rays all round.
	part(f.decor, "Corona", Vector3.new(0.06, 34, 34), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, C(255, 170, 70), M.Neon, { shape = CYL, t = 0.15 })
	part(f.decor, "Moon", Vector3.new(0.07, 30, 30), CFrame.new(c + Vector3.new(0, 0.13, 0)) * UP, C(8, 6, 14), M.Slate, { shape = CYL })
	for k = 0, 23 do
		local a = k / 24 * math.pi * 2
		local len = k % 2 == 0 and 7 or 4
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = c + dir * 17.2 + Vector3.new(0, 0.12, 0)
		part(f.decor, "Ray", Vector3.new(k % 2 == 0 and 1.1 or 0.6, 0.05, len), CFrame.lookAt(from + dir * len / 2, from + dir * len), k % 2 == 0 and C(255, 210, 120) or C(255, 140, 60), M.Neon, { t = 0.2 })
	end
	for _, p in ipairs(room.pillars) do
		local x, z = room.x + p[1], room.z + p[2]
		part(f.solid, "Pillar", Vector3.new(4, 8, 4), CFrame.new(x, 4, z), PAL.marble, M.Marble, { solid = true })
		part(f.decor, "PillarBase", Vector3.new(5, 0.8, 5), CFrame.new(x, 0.4, z), PAL.brass, M.Metal)
		part(f.decor, "PillarBand", Vector3.new(4.3, 0.4, 4.3), CFrame.new(x, 5.6, z), PAL.brass, M.Metal)
		part(f.decor, "PillarCap", Vector3.new(5, 0.6, 5), CFrame.new(x, 8.3, z), PAL.brass, M.Metal)
		glow(f.decor, Vector3.new(x, 9.6, z), 1.8, PAL.ice)
	end
	-- The great telescope, its mount against the north wall, aimed up at the sky.
	local mount = Vector3.new(room.x, 0, n + 5)
	part(f.decor, "Mount", Vector3.new(8, 4, 6), CFrame.new(mount + Vector3.new(0, 2, 0)), PAL.navy, M.Marble)
	part(f.decor, "MountRim", Vector3.new(8.4, 0.4, 6.4), CFrame.new(mount + Vector3.new(0, 4.1, 0)), PAL.brass, M.Metal)
	local tube = CFrame.new(mount + Vector3.new(0, 10, -4)) * CFrame.Angles(math.rad(50), 0, 0)
	part(f.decor, "GreatTube", Vector3.new(22, 4.4, 4.4), tube * FACE, PAL.brass, M.Metal, { shape = CYL, shadow = true })
	for k = -1, 1 do
		part(f.decor, "TubeBand", Vector3.new(0.6, 4.8, 4.8), tube * CFrame.new(0, 0, k * 7) * FACE, PAL.brassDark, M.Metal, { shape = CYL })
	end
	part(f.decor, "GreatLens", Vector3.new(0.2, 4, 4), tube * CFrame.new(0, 0, -11.05) * FACE, PAL.ice, M.Neon, { shape = CYL })
	for _, sx in ipairs({ -1, 1 }) do
		for k = -1, 1 do
			chart(f, Vector3.new(room.x + sx * (room.w / 2 - 0.2), 5.2, room.z + k * 26), Vector3.new(-sx, 0, 0), 7, 4)
		end
		armillary(f, Vector3.new(room.x + sx * 40, 0, n + 5), 1.4)
		planetLamp(f, Vector3.new(room.x + sx * 22, 0, room.z), 1.6, sx == 1 and C(255, 190, 120) or C(160, 190, 255), 36)
	end
end

function DECOR.shrine(f, room) -- the Moon Shrine
	buildFloor(f, room, "marble")
	local n = room.z - room.d / 2
	part(f.decor, "Altar", Vector3.new(6, 2.6, 2.6), CFrame.new(room.x, 1.3, n + 4), PAL.marble, M.Marble)
	part(f.decor, "AltarCloth", Vector3.new(6.3, 0.12, 2.8), CFrame.new(room.x, 2.66, n + 4), PAL.silver, M.Fabric)
	part(f.decor, "AltarCloth", Vector3.new(2, 2, 0.1), CFrame.new(room.x, 1.7, n + 5.33), C(60, 70, 140), M.Fabric)
	-- A great crescent moon over the altar: a bright disc with a dark one across it.
	part(f.decor, "MoonDisc", Vector3.new(0.3, 7, 7), CFrame.new(room.x, 7, n + 1.4) * FACE, PAL.moon, M.Neon, { shape = CYL })
	part(f.decor, "MoonShadow", Vector3.new(0.3, 6.4, 6.4), CFrame.new(room.x + 1.6, 7.3, n + 1.7) * FACE, C(14, 16, 36), M.SmoothPlastic, { shape = CYL })
	part(f.decor, "LightShaft", Vector3.new(30, 7, 7), CFrame.new(room.x, 14, n + 3) * UP, C(210, 225, 255), M.Neon, { shape = CYL, t = 0.9 })
	for _, sx in ipairs({ -1, 1 }) do
		part(f.decor, "Candle", Vector3.new(0.45, 0.8, 0.45), CFrame.new(room.x + sx * 2.4, 3.1, n + 4), C(220, 230, 255), M.SmoothPlastic)
		glow(f.decor, Vector3.new(room.x + sx * 2.4, 3.7, n + 4), 0.3, C(170, 200, 255))
		crystals(f, Vector3.new(room.x + sx * 9, 0, n + 3), 5, C(190, 210, 255))
	end
	for _ = 1, 30 do
		local p = Vector3.new(room.x + rng:NextNumber(-10, 10), 0.18, room.z + rng:NextNumber(-8, 10))
		part(f.decor, "Petal", Vector3.new(0.4, 0.04, 0.6), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.3), 0), PAL.moon, M.SmoothPlastic)
	end
	glow(f.decor, Vector3.new(room.x, 6, room.z), 0.01, C(190, 210, 255), 20, 1.3).Transparency = 1
end

function DECOR.vault(f, room) -- the Star Vault
	buildFloor(f, room, "star")
	local n = room.z - room.d / 2
	for _ = 1, 36 do
		local a, r = rng:NextNumber(0, 6.3), rng:NextNumber(0, 4)
		local p = Vector3.new(room.x - 4 + math.cos(a) * r, 0.2 + (4 - r) * 0.12, n + 6 + math.sin(a) * r * 0.6)
		part(f.decor, "Coin", Vector3.new(0.12, 0.8, 0.8), CFrame.new(p) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), math.rad(90) + rng:NextNumber(-0.5, 0.5)), PAL.brass, M.Metal, { shape = CYL })
	end
	crystals(f, Vector3.new(room.x + 6, 0, n + 4), 8, C(255, 220, 140))
	crystals(f, Vector3.new(room.x + 7, 0, room.z + 6), 6, C(170, 200, 255))
	for k = -1, 1, 2 do
		local p = Vector3.new(room.x + k * 7, 0, room.z + 7)
		part(f.decor, "Strongbox", Vector3.new(3, 2, 2), CFrame.new(p + Vector3.new(0, 1, 0)), PAL.navy, M.Metal)
		part(f.decor, "Band", Vector3.new(3.1, 0.3, 2.1), CFrame.new(p + Vector3.new(0, 1.6, 0)), PAL.brass, M.Metal)
		part(f.decor, "Lock", Vector3.new(0.5, 0.6, 0.2), CFrame.new(p + Vector3.new(0, 1.2, -1.05)), PAL.star, M.Neon)
	end
	glow(f.decor, Vector3.new(room.x, 5, room.z), 0.01, C(255, 215, 140), 18, 1.3).Transparency = 1
end

-- Each room's light and drifting motes (the dust copied from the Crypt's entrance, tinted like starlight).
local function ambience(f, room, color, range)
	local l = part(f.decor, "RoomLight", Vector3.one, CFrame.new(room.x, 18, room.z), Color3.new(), M.Plastic, { t = 1 })
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = color, range, 1, false
	light.Parent = l
	local template = D.Decor:FindFirstChild("start") and D.Decor.start:FindFirstChild("Dust")
	if template then
		local dust = template:Clone()
		dust.Size = Vector3.new(room.w - 4, 6, room.d - 4)
		dust.CFrame = CFrame.new(room.x, 4, room.z)
		dust.ParticleEmitter.Rate = math.max(2, room.w * room.d / 450)
		dust.ParticleEmitter.Color = ColorSequence.new(C(200, 220, 255), C(255, 236, 170))
		dust.ParticleEmitter.LightEmission = 1
		dust.Parent = f.decor
	end
end

-- The hidden passages: a short glass-walled walk from the gap in the room's wall to the secret room's side.
local function passage(f, room, side, secret)
	local from, dir = Shared.doorSpot(room, side)
	local to = Shared.doorSpot(secret, side == "E" and "W" or side == "W" and "E" or side == "N" and "S" or "N")
	local mid = (from + to) / 2
	local len = (to - from).Magnitude
	local alongX = math.abs(dir.X) > 0.5
	local half = Shared.SECRET_GAP / 2
	local function sz(l, w, h) return alongX and Vector3.new(l, h, w) or Vector3.new(w, h, l) end
	part(f.floors, "Passage", sz(len, half * 2 + 2, 1), CFrame.new(mid.X, -0.5, mid.Z), PAL.deep, M.Slate, { solid = true })
	part(f.floors, "PassageWalk", sz(len, half * 2 - 0.4, 0.1), CFrame.new(mid.X, 0.05, mid.Z), PAL.tile, M.Slate)
	part(f.decor, "PassageKeel", sz(len, 3, 1.5), CFrame.new(mid.X, -1.8, mid.Z), PAL.brassDark, M.Metal)
	for _, s in ipairs({ -1, 1 }) do
		local off = alongX and Vector3.new(0, 0, s * (half + 1)) or Vector3.new(s * (half + 1), 0, 0)
		local wl = len - 4
		local w = part(f.solid, "Wall", sz(wl, 2, WALL_H), CFrame.new(mid + off + Vector3.new(0, WALL_H / 2, 0)), PAL.glass, M.Glass, { solid = true, t = 0.62 })
		w.CastShadow = false
		part(f.decor, "Rail", sz(wl + 0.6, 2.7, 0.45), CFrame.new(mid + off + Vector3.new(0, 8.2, 0)), PAL.brass, M.Metal)
		part(f.decor, "WallBase", sz(wl, 2.3, 2.6), CFrame.new(mid + off + Vector3.new(0, 1.3, 0)), PAL.navy, M.Marble)
	end
end

-- Corridors between the rooms: glass bridges on a brass keel, guide lights along the walk, brass hoops overhead.
local function corridor(f, c)
	local a, b = Shared.ROOM_BY_ID[c[1]], Shared.ROOM_BY_ID[c[3]]
	local pa, da = Shared.doorSpot(a, c[2])
	local pb = Shared.doorSpot(b, c[4])
	local mid, len = (pa + pb) / 2, (pb - pa).Magnitude
	local alongX = math.abs(da.X) > 0.5
	local function sz(l, w, h) return alongX and Vector3.new(l, h, w) or Vector3.new(w, h, l) end
	local function at(o, y) return mid + (alongX and Vector3.new(o, y, 0) or Vector3.new(0, y, o)) end
	part(f.floors, "Corridor", sz(len, 14, 1), CFrame.new(mid.X, -0.5, mid.Z), PAL.deep, M.Slate, { solid = true })
	part(f.floors, "Walk", sz(len, 7, 0.1), CFrame.new(mid.X, 0.05, mid.Z), PAL.tile, M.Slate)
	part(f.floors, "WalkEdge", sz(len, 7.8, 0.08), CFrame.new(mid.X, 0.03, mid.Z), PAL.brass, M.Metal)
	part(f.decor, "Keel", sz(len, 4, 2.4), CFrame.new(mid.X, -2.2, mid.Z), PAL.brassDark, M.Metal)
	part(f.decor, "KeelGlow", sz(len, 14.4, 0.25), CFrame.new(mid.X, -1.05, mid.Z), PAL.ice, M.Neon, { t = 0.4 })
	local wl = len - 4
	for _, s in ipairs({ -1, 1 }) do
		local off = alongX and Vector3.new(0, 0, s * 7) or Vector3.new(s * 7, 0, 0)
		local w = part(f.solid, "Wall", sz(wl, 2, WALL_H), CFrame.new(mid + off + Vector3.new(0, WALL_H / 2, 0)), PAL.glass, M.Glass, { solid = true, t = 0.62 })
		w.CastShadow = false
		part(f.decor, "WallBase", sz(wl, 2.3, 2.6), CFrame.new(mid + off + Vector3.new(0, 1.3, 0)), PAL.navy, M.Marble)
		part(f.decor, "Rail", sz(wl + 0.6, 2.7, 0.45), CFrame.new(mid + off + Vector3.new(0, 8.2, 0)), PAL.brass, M.Metal)
		for k = math.floor(-wl / 2 / 4) + 1, math.floor(wl / 2 / 4) - 1 do
			part(f.floors, "Guide", Vector3.new(0.4, 0.06, 0.4), CFrame.new(at(k * 4, 0.12) + (alongX and Vector3.new(0, 0, s * 3.2) or Vector3.new(s * 3.2, 0, 0))), PAL.ice, M.Neon)
		end
	end
	local hoops = math.floor(wl / 10)
	for k = 1, hoops do
		local o = -wl / 2 + wl * k / (hoops + 1)
		part(f.decor, "Hoop", sz(0.6, 16, 0.6), CFrame.new(at(o, 9.1)), PAL.brass, M.Metal)
		part(f.decor, "HoopStar", Vector3.new(0.7, 0.7, 0.7), CFrame.new(at(o, 9.7)) * CFrame.Angles(math.rad(45), math.rad(45), 0), PAL.star, M.Neon)
	end
	local lamp = glow(f.decor, at(0, 6), 0.01, PAL.ice, 16, 0.8)
	lamp.Transparency = 1
end

-- Stars all round, far below the platforms: specks of light, a few nebulae and two planets.
local function starfield(parent)
	local x0 = Shared.FLOORS[FLOOR].x
	for _ = 1, 420 do
		local p = Vector3.new(x0 + rng:NextNumber(-320, 320), rng:NextNumber(-60, -22), rng:NextNumber(-620, 90))
		part(parent, "Star", Vector3.one * rng:NextNumber(0.3, 1.1), CFrame.new(p), STARS[rng:NextInteger(1, #STARS)], M.Neon, { shape = BALL })
	end
	for _, n in ipairs({ { -120, -150, C(120, 70, 200) }, { 140, -60, C(60, 110, 220) }, { -60, -420, C(200, 80, 150) }, { 160, -360, C(80, 60, 190) }, { 20, 40, C(70, 120, 200) }, { -200, -260, C(90, 70, 210) } }) do
		for k = 1, 3 do
			local s = rng:NextNumber(50, 90)
			part(parent, "Nebula", Vector3.new(0.2, s, s * rng:NextNumber(0.6, 1)), CFrame.new(x0 + n[1] + rng:NextNumber(-25, 25), -70 - k * 3, n[2] + rng:NextNumber(-25, 25)) * UP * CFrame.Angles(rng:NextNumber(0, 6), 0, 0), n[3], M.Neon, { shape = CYL, t = 0.9 })
		end
	end
	part(parent, "Planet", Vector3.one * 34, CFrame.new(x0 + 210, -80, -200), C(90, 120, 200), M.SmoothPlastic, { shape = BALL })
	part(parent, "PlanetRing", Vector3.new(0.4, 66, 66), CFrame.new(x0 + 210, -80, -200) * CFrame.Angles(math.rad(20), 0, math.rad(90)), C(220, 200, 160), M.Neon, { shape = CYL, t = 0.55 })
	part(parent, "Moon", Vector3.one * 16, CFrame.new(x0 - 230, -64, -470), C(210, 210, 225), M.Slate, { shape = BALL })
end

-- Builds it all.
function B.build()
	Shared = loadstring(game:GetService("ReplicatedStorage").GShared.Source)()
	-- Out with the old floor 3 (the copies of the Crypt, or a previous build).
	for _, g in ipairs({ D.Floors, D.Solid, D.Decor }) do
		for _, c in ipairs(g:GetChildren()) do
			if c:IsA("Folder") and c.Name:match("3$") then c:Destroy() end
		end
	end
	for _, door in ipairs(D.Solid.Doors:GetChildren()) do
		if door.Name:match("3_%a$") then door:Destroy() end
	end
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
			buildWalls(f.solid, f.decor, room, sides)
			local decor = DECOR[room.base]
			if decor then decor(f, room) else buildFloor(f, room, "star") end
			local warm = room.base == "reliquary" or room.base == "vault"
			ambience(f, room, warm and C(255, 215, 170) or C(175, 195, 255), math.min(60, math.max(room.w, room.d) * 0.62 + 6))
			made += #f.floors:GetChildren() + #f.solid:GetChildren() + #f.decor:GetChildren()
			task.wait()
		end
	end
	local cf = { floors = folder(D.Floors, "Corridors3"), solid = folder(D.Solid, "Corridors3"), decor = folder(D.Decor, "Corridors3") }
	for _, c in ipairs(Shared.CORRIDORS) do
		if Shared.ROOM_BY_ID[c[1]].floor == FLOOR then corridor(cf, c) end
	end
	for _, s in ipairs(Shared.SECRETS) do
		if Shared.ROOM_BY_ID[s.room].floor == FLOOR then passage(cf, Shared.ROOM_BY_ID[s.room], s.side, Shared.ROOM_BY_ID[s.to]) end
	end
	starfield(folder(D.Decor, "Starfield3"))
	local lights = 0
	for _, d in ipairs(D:GetDescendants()) do
		if d:IsA("Light") and d.Parent:IsA("BasePart") and Shared.floorAt(d.Parent.Position) == FLOOR then lights += 1 end
	end
	return made, lights
end

return B
