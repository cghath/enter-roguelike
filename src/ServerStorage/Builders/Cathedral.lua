-- Builds floor 2, the Hollow Cathedral, into Workspace.Dungeon from GShared's room list (rooms on floor 2).
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what
-- it built before (every folder and door ending in "2"), so it can be run again after changes.
local B = {}

local Shared
local D = workspace:WaitForChild("Dungeon")
local WALL_H = 8
local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
local PAL = {
	stone = Color3.fromRGB(150, 142, 136), stoneDark = Color3.fromRGB(116, 108, 108), trim = Color3.fromRGB(72, 66, 76),
	marble = Color3.fromRGB(214, 206, 192), slate = Color3.fromRGB(58, 52, 66), dark = Color3.fromRGB(74, 66, 84),
	gold = Color3.fromRGB(214, 170, 80), wood = Color3.fromRGB(96, 60, 40), woodDark = Color3.fromRGB(62, 40, 28),
	crimson = Color3.fromRGB(128, 24, 38), flame = Color3.fromRGB(255, 180, 90), lead = Color3.fromRGB(28, 24, 32),
	silver = Color3.fromRGB(190, 192, 205), bronze = Color3.fromRGB(176, 120, 52), grass = Color3.fromRGB(58, 84, 52),
}
local GLASS = { Color3.fromRGB(225, 45, 65), Color3.fromRGB(45, 95, 225), Color3.fromRGB(250, 190, 45), Color3.fromRGB(45, 175, 95),
	Color3.fromRGB(155, 65, 205), Color3.fromRGB(255, 125, 45) }
local rng = Random.new(2024)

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

local function folder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- A flame; with light, a flickering one (the Base attribute is its brightness, for GClient's flicker).
local function flame(parent, pos, size, light, brightness)
	local f = part(parent, "Flame", Vector3.one * size, CFrame.new(pos), PAL.flame, M.Neon, { shape = BALL })
	if light then
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness = Color3.fromRGB(255, 175, 95), light, brightness or 1.4
		l.Parent = f
		f:SetAttribute("Base", brightness or 1.4)
	end
	return f
end

local function candle(parent, pos, h)
	h = h or 1
	part(parent, "Candle", Vector3.new(0.45, h, 0.45), CFrame.new(pos + Vector3.new(0, h / 2, 0)), Color3.fromRGB(238, 228, 205), M.SmoothPlastic)
	flame(parent, pos + Vector3.new(0, h + 0.2, 0), 0.32)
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
-- style: "checker" (marble), "wood" (planks), "grass" (a cloister garden ringed by a stone walk), "stone".
local function buildFloor(f, room, style)
	-- (Wide enough to run under the walls, so the doors waiting under the floor can't be seen past them.)
	part(f, "Floor", Vector3.new(room.w + 4, 1, room.d + 4), CFrame.new(room.x, -0.5, room.z), PAL.slate, M.Slate, { solid = true })
	local n, m = math.max(1, math.floor(room.w / 6 + 0.5)), math.max(1, math.floor(room.d / 6 + 0.5))
	local tw, td = room.w / n, room.d / m
	for i = 0, n - 1 do
		for j = 0, m - 1 do
			local x, z = room.x - room.w / 2 + tw * (i + 0.5), room.z - room.d / 2 + td * (j + 0.5)
			local color, mat, size = nil, M.Marble, Vector3.new(tw - 0.22, 0.1, td - 0.22)
			local jitter = rng:NextNumber(-0.04, 0.04)
			if style == "wood" then
				color, mat = PAL.wood:Lerp(PAL.woodDark, rng:NextNumber(0, 0.6)), M.WoodPlanks
				size = Vector3.new(tw - 0.08, 0.1, td - 0.08)
			elseif style == "grass" and i > 0 and j > 0 and i < n - 1 and j < m - 1 then
				color, mat = PAL.grass:Lerp(Color3.fromRGB(80, 105, 60), rng:NextNumber()), M.Grass
				size = Vector3.new(tw + 0.02, 0.12, td + 0.02)
			elseif style == "stone" or style == "grass" then
				color, mat = PAL.stone:Lerp(PAL.trim, rng:NextNumber(0.1, 0.45)), M.Slate
			else
				color = (i + j) % 2 == 0 and PAL.marble or Color3.fromRGB(64, 58, 76)
				color = color:Lerp(Color3.new(0, 0, 0), 0.08 + jitter)
			end
			part(f, "Tile", size, CFrame.new(x, 0.05, z), color, mat)
		end
	end
end

-- Walls ----------------------------------------------------------------------------------------
-- Doorways (12 wide, with marble posts and gold caps) on the room's door sides, a plain gap on a secret's side
-- (its blocker is added by the server each run), buttresses down the outside, a cornice along the top.
local function buildWalls(solid, decor, room, secretSides)
	local doors = {}
	for _, s in ipairs(room.doors) do doors[s] = true end
	for _, side in ipairs({ "N", "S", "E", "W" }) do
		local c, axis, len, inward = sideInfo(room, side)
		local gap = doors[side] and Shared.DOOR_WIDTH or secretSides[side] and Shared.SECRET_GAP or nil
		local function seg(from, to)
			local L = to - from
			if L <= 0.05 then return end
			local mid = (from + to) / 2
			local pos = along(axis, c, mid, WALL_H / 2)
			part(solid, "Wall", axis == "x" and Vector3.new(L, WALL_H, 2) or Vector3.new(2, WALL_H, L), CFrame.new(pos), PAL.stone, M.Limestone, { solid = true })
			part(decor, "Cap", axis == "x" and Vector3.new(L + 0.6, 0.5, 2.8) or Vector3.new(2.8, 0.5, L + 0.6), CFrame.new(pos.X, 8.25, pos.Z), PAL.trim, M.Slate)
			-- A darker band along the foot of the wall, inside.
			local skirt = along(axis, c, mid, 0.6) + inward * 1.05
			part(decor, "Skirt", axis == "x" and Vector3.new(L, 1.2, 0.2) or Vector3.new(0.2, 1.2, L), CFrame.new(skirt), PAL.dark, M.Slate)
			-- Buttresses outside, every 12 studs.
			local count = math.floor(L / 12)
			for k = 1, count do
				local o = from + L * k / (count + 1)
				local base = along(axis, c, o) - inward * 2.2
				part(decor, "Buttress", axis == "x" and Vector3.new(2.4, 7, 2.4) or Vector3.new(2.4, 7, 2.4), CFrame.new(base + Vector3.new(0, 3.5, 0)), PAL.stoneDark, M.Limestone, { shadow = true })
				local wedgeCf = CFrame.lookAt(base + Vector3.new(0, 7.9, 0), base + Vector3.new(0, 7.9, 0) + inward) * CFrame.Angles(0, math.pi, 0)
				part(decor, "ButtressTop", Vector3.new(2.4, 1.8, 2.4), wedgeCf, PAL.stoneDark, M.Limestone, { class = "WedgePart" })
			end
		end
		if gap then
			seg(-len / 2, -gap / 2)
			seg(gap / 2, len / 2)
			if doors[side] then
				for _, s in ipairs({ -1, 1 }) do
					local pos = along(axis, c, s * (gap / 2 + 1.6))
					part(solid, "Post", Vector3.new(3, 9.5, 3), CFrame.new(pos + Vector3.new(0, 4.75, 0)), PAL.marble:Lerp(PAL.stone, 0.4), M.Marble, { solid = true })
					part(decor, "PostCap", Vector3.new(3.6, 0.6, 3.6), CFrame.new(pos + Vector3.new(0, 9.8, 0)), PAL.gold, M.Metal)
					part(decor, "Pinnacle", Vector3.new(1.5, 1.5, 1.5), CFrame.new(pos + Vector3.new(0, 10.9, 0)) * CFrame.Angles(math.rad(45), math.rad(45), 0), PAL.gold, M.Metal)
				end
				-- A pointed arch over the doorway.
				local top = along(axis, c, 0, 10.4)
				local look = axis == "x" and CFrame.new(top) or CFrame.new(top) * CFrame.Angles(0, math.rad(90), 0)
				part(decor, "ArchL", Vector3.new(8.6, 1, 2.2), look * CFrame.new(-3.6, 0, 0) * CFrame.Angles(0, 0, math.rad(22)), PAL.stoneDark, M.Marble)
				part(decor, "ArchR", Vector3.new(8.6, 1, 2.2), look * CFrame.new(3.6, 0, 0) * CFrame.Angles(0, 0, math.rad(-22)), PAL.stoneDark, M.Marble)
				part(decor, "Keystone", Vector3.new(1.4, 1.4, 2.4), look * CFrame.new(0, 1.6, 0) * CFrame.Angles(0, 0, math.rad(45)), PAL.gold, M.Metal)
				-- The door itself (hidden under the floor until a fight shuts it).
				part(D.Solid.Doors, room.id .. "_" .. side, axis == "x" and Vector3.new(12, 8, 1.6) or Vector3.new(1.6, 8, 12), CFrame.new(c.X, -9, c.Z), Color3.fromRGB(200, 50, 70), M.Neon, { solid = true })
			end
		else
			seg(-len / 2, len / 2)
		end
	end
	-- Corner towers.
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local p = Vector3.new(room.x + sx * (room.w / 2 + 1), 0, room.z + sz * (room.d / 2 + 1))
			part(solid, "Post", Vector3.new(3.4, 10, 3.4), CFrame.new(p + Vector3.new(0, 5, 0)), PAL.stoneDark, M.Limestone, { solid = true })
			part(decor, "Spire", Vector3.new(2.2, 3, 2.2), CFrame.new(p + Vector3.new(0, 11.2, 0)) * CFrame.Angles(0, math.rad(45), 0), PAL.trim, M.Slate)
			part(decor, "SpireTip", Vector3.one * 1.1, CFrame.new(p + Vector3.new(0, 13.1, 0)) * CFrame.Angles(math.rad(45), math.rad(45), 0), PAL.gold, M.Metal)
		end
	end
end

-- Decor pieces ------------------------------------------------------------------------------------
-- A stained-glass window on a wall's inside face (pos: the middle of the window on that face; facing: into the
-- room), with a pool of its coloured light on the floor in front.
local function window(f, pos, facing, w, h)
	local cf = CFrame.lookAt(pos, pos + facing)
	part(f, "WindowFrame", Vector3.new(w + 0.8, h + 0.8, 0.3), cf * CFrame.new(0, 0, 0.12), PAL.trim, M.Slate)
	part(f, "WindowArch", Vector3.one * (w * 0.74), cf * CFrame.new(0, h / 2, 0.12) * CFrame.Angles(0, 0, math.rad(45)), PAL.trim, M.Slate)
	part(f, "WindowArch", Vector3.new(w * 0.52, w * 0.52, 0.32), cf * CFrame.new(0, h / 2, 0.02) * CFrame.Angles(0, 0, math.rad(45)), GLASS[3], M.Neon, { t = 0.1 })
	local cols, rows = 3, 4
	local cw, ch = (w - 0.4) / cols, (h - 0.4) / rows
	local tints = {}
	for i = 1, cols do
		for j = 1, rows do
			local color = GLASS[rng:NextInteger(1, #GLASS)]
			table.insert(tints, color)
			part(f, "Glass", Vector3.new(cw - 0.14, ch - 0.14, 0.12), cf * CFrame.new(-w / 2 + 0.2 + cw * (i - 0.5), -h / 2 + 0.2 + ch * (j - 0.5), 0), color, M.Neon, { t = 0.12 })
		end
	end
	part(f, "Lead", Vector3.new(0.14, h, 0.16), cf * CFrame.new(0, 0, -0.04), PAL.lead, M.Metal)
	part(f, "Lead", Vector3.new(w, 0.14, 0.16), cf * CFrame.new(0, 0, -0.04), PAL.lead, M.Metal)
	part(f, "Sill", Vector3.new(w + 1.2, 0.35, 0.8), cf * CFrame.new(0, -h / 2 - 0.5, -0.3), PAL.stoneDark, M.Marble)
	-- The coloured light it throws across the floor.
	local floorAt = Vector3.new(pos.X, 0.17, pos.Z)
	for k = 1, 3 do
		local color = tints[rng:NextInteger(1, #tints)]
		local across = facing:Cross(Vector3.yAxis) * (k - 2) * (w / 3)
		local spot = floorAt + facing * (3 + k * 0.6) + across
		part(f, "LightPool", Vector3.new(w / 3 + 0.6, 0.02, 5.5), CFrame.lookAt(spot, spot + facing), color, M.Neon, { t = 0.84 })
	end
end

-- A hanging banner: crimson cloth, gold trim and a gold cross.
local function banner(f, pos, facing, h)
	h = h or 5
	local cf = CFrame.lookAt(pos, pos + facing)
	part(f, "BannerRod", Vector3.new(3.8, 0.25, 0.25), cf * CFrame.new(0, h / 2 + 0.2, 0), PAL.gold, M.Metal)
	part(f, "Banner", Vector3.new(3.2, h, 0.15), cf, PAL.crimson, M.Fabric)
	part(f, "BannerTrim", Vector3.new(3.3, 0.3, 0.18), cf * CFrame.new(0, -h / 2 + 0.3, -0.02), PAL.gold, M.Fabric)
	part(f, "Emblem", Vector3.new(0.35, 1.8, 0.2), cf * CFrame.new(0, 0.4, -0.05), PAL.gold, M.Metal)
	part(f, "Emblem", Vector3.new(1.2, 0.35, 0.2), cf * CFrame.new(0, 0.8, -0.05), PAL.gold, M.Metal)
	part(f, "BannerTail", Vector3.new(1.6, 1.6, 0.15), cf * CFrame.new(0, -h / 2, 0) * CFrame.Angles(0, 0, math.rad(45)), PAL.crimson, M.Fabric)
end

-- A votive stand: a stepped iron rack of little candles.
local function votives(f, pos, facing, light)
	local cf = CFrame.lookAt(pos, pos + facing)
	part(f, "Rack", Vector3.new(3.2, 1.1, 1.2), cf * CFrame.new(0, 0.55, 0), PAL.lead, M.Metal)
	part(f, "Rack", Vector3.new(3.2, 0.5, 0.7), cf * CFrame.new(0, 1.35, 0.25), PAL.lead, M.Metal)
	for row = 0, 1 do
		for k = 1, 5 do
			local p = (cf * CFrame.new(-1.3 + (k - 1) * 0.65, row == 0 and 1.1 or 1.6, row == 0 and -0.3 or 0.25)).Position
			part(f, "Candle", Vector3.new(0.28, 0.35, 0.28), CFrame.new(p + Vector3.new(0, 0.17, 0)), Color3.fromRGB(240, 225, 200), M.SmoothPlastic)
			flame(f, p + Vector3.new(0, 0.48, 0), 0.2)
		end
	end
	if light then flame(f, (cf * CFrame.new(0, 2.2, 0)).Position, 0.01, light, 1.1).Transparency = 1 end
end

-- A chandelier hanging over pos: a gold ring of candles on chains, with one light.
local function chandelier(f, pos, r, light)
	r = r or 3.4
	local y = 13.5
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2
		local p = pos + Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
		part(f, "Ring", Vector3.new(r * 0.66, 0.3, 0.3), CFrame.lookAt(p, p + Vector3.new(-math.sin(a), 0, math.cos(a))) * CFrame.Angles(0, math.rad(90), 0), PAL.gold, M.Metal)
		if k % 2 == 0 then candle(f, p + Vector3.new(0, 0.15, 0), 0.6) end
	end
	for k = 0, 2 do
		local a = k / 3 * math.pi * 2
		local a1 = pos + Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
		local a2 = pos + Vector3.new(0, y + 5, 0)
		part(f, "Chain", Vector3.new(0.12, 0.12, (a2 - a1).Magnitude), CFrame.lookAt((a1 + a2) / 2, a2), PAL.lead, M.Metal)
	end
	part(f, "Hub", Vector3.one * 0.9, CFrame.new(pos + Vector3.new(0, y + 0.2, 0)), PAL.gold, M.Metal, { shape = BALL })
	part(f, "Chain", Vector3.new(0.14, 12, 0.14), CFrame.new(pos + Vector3.new(0, y + 11, 0)), PAL.lead, M.Metal)
	if light then flame(f, pos + Vector3.new(0, y - 0.5, 0), 0.01, light, 1.2).Transparency = 1 end
end

-- A saint on a plinth: robe, head and a glowing halo.
local function statue(f, pos, facing, glow)
	local cf = CFrame.lookAt(pos, pos + facing)
	part(f, "Plinth", Vector3.new(3, 1.4, 3), cf * CFrame.new(0, 0.7, 0), PAL.stoneDark, M.Marble, { solid = true })
	part(f, "Robe", Vector3.new(4.2, 2.2, 2.2), cf * CFrame.new(0, 3.5, 0) * UP, PAL.marble, M.Marble, { shape = CYL, shadow = true })
	part(f, "Shoulders", Vector3.new(2.4, 1.2, 1.6), cf * CFrame.new(0, 5.3, 0), PAL.marble, M.Marble)
	part(f, "Head", Vector3.one * 1.3, cf * CFrame.new(0, 6.3, 0), PAL.marble, M.Marble, { shape = BALL })
	part(f, "Hands", Vector3.new(0.9, 1.1, 0.7), cf * CFrame.new(0, 4.6, -1.1) * CFrame.Angles(math.rad(-15), 0, 0), PAL.marble, M.Marble)
	part(f, "Halo", Vector3.new(0.15, 2.2, 2.2), cf * CFrame.new(0, 6.6, 0.6) * CFrame.Angles(0, math.rad(90), 0), glow or PAL.gold, M.Neon, { shape = CYL, t = 0.25 })
end

-- A tall bookshelf against a wall, rows of coloured spines.
local function bookshelf(f, pos, facing, w)
	w = w or 6
	local cf = CFrame.lookAt(pos, pos + facing)
	part(f, "Shelf", Vector3.new(w, 7.2, 1.6), cf * CFrame.new(0, 3.6, 0.2), PAL.woodDark, M.Wood)
	for row = 0, 3 do
		local y = 1 + row * 1.7
		part(f, "Board", Vector3.new(w - 0.3, 0.16, 1.5), cf * CFrame.new(0, y - 0.1, 0), PAL.wood, M.Wood)
		local x = -w / 2 + 0.35
		while x < w / 2 - 0.5 do
			local bw = rng:NextNumber(0.25, 0.5)
			local bh = rng:NextNumber(0.9, 1.4)
			local tint = GLASS[rng:NextInteger(1, #GLASS)]:Lerp(Color3.fromRGB(70, 50, 40), 0.55)
			part(f, "Book", Vector3.new(bw, bh, 1.1), cf * CFrame.new(x + bw / 2, y + bh / 2, -0.15) * CFrame.Angles(0, 0, rng:NextNumber(-0.05, 0.05)), tint, M.SmoothPlastic)
			x += bw + 0.04
		end
	end
end

-- Each room's own furnishing (around the walls and corners, clear of the middle where the pillars and props go).
local DECOR = {}

function DECOR.start(f, room)
	buildFloor(f.floors, room, "checker")
	local n = room.z - room.d / 2 + 0.06
	part(f.decor, "Carpet", Vector3.new(8, 0.12, room.d - 2), CFrame.new(room.x, 0.16, room.z), PAL.crimson, M.Fabric)
	part(f.decor, "CarpetEdge", Vector3.new(8.8, 0.1, room.d - 1.6), CFrame.new(room.x, 0.14, room.z), PAL.gold, M.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		window(f.decor, Vector3.new(room.x + sx * 14, 4.6, n), Vector3.new(0, 0, 1), 4, 5)
		statue(f.decor, Vector3.new(room.x + sx * 15, 0, room.z - 12), Vector3.new(-sx * 0.4, 0, 1).Unit)
		votives(f.decor, Vector3.new(room.x + sx * 17.5, 0, room.z + 14), Vector3.new(-sx, 0, 0), sx == 1 and 16 or nil)
	end
	-- The way you came up: dark steps down under an arch on the south wall.
	local s = room.z + room.d / 2
	part(f.decor, "StairArch", Vector3.new(10, 7, 0.3), CFrame.new(room.x, 3.6, s - 0.1), Color3.fromRGB(14, 10, 20), M.SmoothPlastic)
	for k = 1, 4 do
		part(f.decor, "StairStep", Vector3.new(9, 0.4, 0.8), CFrame.new(room.x, 0.4 * (5 - k) - 0.1, s - 0.6 - k * 0.7), PAL.stoneDark:Lerp(Color3.new(0, 0, 0), k * 0.15), M.Slate)
	end
	local plaque = part(f.decor, "Plaque", Vector3.new(14, 0.25, 3.2), CFrame.new(room.x, 0.24, room.z + 13), PAL.trim, M.Slate)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Top
	g.PixelsPerStud = 40
	g.LightInfluence = 0
	g.Parent = plaque
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "THE HOLLOW CATHEDRAL"
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(240, 210, 140)
	t.Parent = g
end

function DECOR.nave(f, room)
	buildFloor(f.floors, room, "checker")
	part(f.decor, "Carpet", Vector3.new(9, 0.12, room.d - 4), CFrame.new(room.x, 0.16, room.z), PAL.crimson, M.Fabric)
	part(f.decor, "CarpetEdge", Vector3.new(9.8, 0.1, room.d - 3.6), CFrame.new(room.x, 0.14, room.z), PAL.gold, M.Fabric)
	local n = room.z - room.d / 2 + 0.06
	for _, sx in ipairs({ -1, 1 }) do
		window(f.decor, Vector3.new(room.x + sx * 13, 4.6, n), Vector3.new(0, 0, 1), 4.4, 5.2)
		window(f.decor, Vector3.new(room.x + sx * 25, 4.6, n), Vector3.new(0, 0, 1), 4.4, 5.2)
		-- Banners down the long walls, votives between.
		for k = -1, 1 do
			local z = room.z + k * 30
			banner(f.decor, Vector3.new(room.x + sx * (room.w / 2 - 0.15), 4.6, z + 6), Vector3.new(-sx, 0, 0), 5)
			votives(f.decor, Vector3.new(room.x + sx * (room.w / 2 - 1.4), 0, z - 6), Vector3.new(-sx, 0, 0), k == 0 and 16 or nil)
		end
	end
	chandelier(f.decor, Vector3.new(room.x, 0, room.z - 24), 3.6, 34)
	chandelier(f.decor, Vector3.new(room.x, 0, room.z + 24), 3.6, nil)
end

function DECOR.armory(f, room)
	buildFloor(f.floors, room, "stone")
	local n = room.z - room.d / 2
	for k = -1, 1 do
		-- Kite shields with crosses on the north wall.
		local p = Vector3.new(room.x + k * 9, 5, n + 0.2)
		part(f.decor, "Shield", Vector3.new(2.6, 3.2, 0.3), CFrame.new(p), k == 0 and PAL.crimson or Color3.fromRGB(40, 60, 120), M.Metal)
		part(f.decor, "ShieldTip", Vector3.new(1.84, 1.84, 0.3), CFrame.new(p + Vector3.new(0, -1.6, 0)) * CFrame.Angles(0, 0, math.rad(45)), k == 0 and PAL.crimson or Color3.fromRGB(40, 60, 120), M.Metal)
		part(f.decor, "ShieldCross", Vector3.new(0.35, 2.6, 0.2), CFrame.new(p + Vector3.new(0, 0, 0.2)), PAL.gold, M.Metal)
		part(f.decor, "ShieldCross", Vector3.new(1.9, 0.35, 0.2), CFrame.new(p + Vector3.new(0, 0.5, 0.2)), PAL.gold, M.Metal)
	end
	for _, sx in ipairs({ -1, 1 }) do
		-- Halberd racks along the side walls.
		local x = room.x + sx * (room.w / 2 - 1)
		part(f.decor, "Rack", Vector3.new(0.6, 0.6, 12), CFrame.new(x, 1.2, room.z), PAL.woodDark, M.Wood)
		part(f.decor, "Rack", Vector3.new(0.6, 0.6, 12), CFrame.new(x, 5.6, room.z), PAL.woodDark, M.Wood)
		for k = -2, 2 do
			local z = room.z + k * 2.4
			part(f.decor, "Pole", Vector3.new(0.25, 7.6, 0.25), CFrame.new(x, 3.8, z), PAL.wood, M.Wood)
			part(f.decor, "Blade", Vector3.new(0.12, 1.4, 1), CFrame.new(x - sx * 0.1, 7.2, z + 0.45), PAL.silver, M.Metal)
		end
		votives(f.decor, Vector3.new(room.x + sx * 10, 0, room.z + room.d / 2 - 1.4), Vector3.new(0, 0, -1), sx == 1 and 14 or nil)
	end
end

function DECOR.baptistery(f, room)
	buildFloor(f.floors, room, "checker")
	-- A mosaic ring around the font.
	for k = 0, 15 do
		local a = k / 16 * math.pi * 2
		local p = Vector3.new(room.x + math.cos(a) * 7.2, 0.17, room.z + math.sin(a) * 7.2)
		part(f.decor, "Mosaic", Vector3.new(1.4, 0.04, 2.6), CFrame.lookAt(p, Vector3.new(room.x, 0.17, room.z)), k % 2 == 0 and Color3.fromRGB(45, 95, 200) or PAL.gold, M.Marble)
	end
	-- The font: a stone basin of glowing water (it's solid, but low enough for bullets to fly over).
	part(f.solid, "Font", Vector3.new(2.2, 7, 7), CFrame.new(room.x, 1.1, room.z) * UP, PAL.marble:Lerp(PAL.stone, 0.3), M.Marble, { shape = CYL, solid = true })
	part(f.decor, "FontRim", Vector3.new(0.4, 7.6, 7.6), CFrame.new(room.x, 2.2, room.z) * UP, PAL.gold, M.Metal, { shape = CYL })
	part(f.decor, "Water", Vector3.new(0.1, 6.2, 6.2), CFrame.new(room.x, 2.28, room.z) * UP, Color3.fromRGB(110, 190, 255), M.Neon, { shape = CYL, t = 0.25 })
	local glow = flame(f.decor, Vector3.new(room.x, 3, room.z), 0.01, 18, 1)
	glow.Transparency = 1
	glow.PointLight.Color = Color3.fromRGB(120, 190, 255)
	local n = room.z - room.d / 2 + 0.06
	for _, sx in ipairs({ -1, 0, 1 }) do
		window(f.decor, Vector3.new(room.x + sx * 14, 4.6, n), Vector3.new(0, 0, 1), 4, 5)
	end
	for _, sx in ipairs({ -1, 1 }) do
		votives(f.decor, Vector3.new(room.x + sx * (room.w / 2 - 1.4), 0, room.z + 18), Vector3.new(-sx, 0, 0))
		banner(f.decor, Vector3.new(room.x + sx * (room.w / 2 - 0.15), 4.6, room.z - 14), Vector3.new(-sx, 0, 0), 5)
	end
end

function DECOR.reliquary(f, room) -- the Sacristy
	buildFloor(f.floors, room, "checker")
	local n = room.z - room.d / 2
	for k = -1, 1, 2 do
		-- Vestment wardrobes on the north wall.
		local p = Vector3.new(room.x + k * 8, 0, n + 1.2)
		part(f.decor, "Wardrobe", Vector3.new(5, 7, 2.2), CFrame.new(p + Vector3.new(0, 3.5, 0)), PAL.woodDark, M.Wood)
		part(f.decor, "WardrobeDoor", Vector3.new(2.3, 6, 0.15), CFrame.new(p + Vector3.new(-1.2, 3.4, 1.15)), PAL.wood, M.Wood)
		part(f.decor, "WardrobeDoor", Vector3.new(2.3, 6, 0.15), CFrame.new(p + Vector3.new(1.2, 3.4, 1.15)), PAL.wood, M.Wood)
		part(f.decor, "Knob", Vector3.one * 0.3, CFrame.new(p + Vector3.new(-0.3, 3.4, 1.3)), PAL.gold, M.Metal, { shape = BALL })
		part(f.decor, "Knob", Vector3.one * 0.3, CFrame.new(p + Vector3.new(0.3, 3.4, 1.3)), PAL.gold, M.Metal, { shape = BALL })
	end
	-- A side table with chalices.
	local t = Vector3.new(room.x + room.w / 2 - 2.2, 0, room.z + 8)
	part(f.decor, "SideTable", Vector3.new(2.6, 2.6, 6), CFrame.new(t + Vector3.new(0, 1.3, 0)), PAL.wood, M.Wood)
	part(f.decor, "Cloth", Vector3.new(2.8, 0.1, 6.2), CFrame.new(t + Vector3.new(0, 2.65, 0)), Color3.fromRGB(240, 235, 220), M.Fabric)
	for k = -1, 1 do
		part(f.decor, "Chalice", Vector3.new(0.9, 0.7, 0.7), CFrame.new(t + Vector3.new(0, 3.1, k * 1.8)) * UP, PAL.gold, M.Metal, { shape = CYL })
		part(f.decor, "Stem", Vector3.new(0.15, 0.5, 0.15), CFrame.new(t + Vector3.new(0, 2.85, k * 1.8)), PAL.gold, M.Metal)
	end
	window(f.decor, Vector3.new(room.x, 4.6, n + 0.06), Vector3.new(0, 0, 1), 3.6, 4.6)
	votives(f.decor, Vector3.new(room.x - room.w / 2 + 1.4, 0, room.z + 8), Vector3.new(1, 0, 0), 14)
end

function DECOR.choir(f, room)
	buildFloor(f.floors, room, "wood")
	local n = room.z - room.d / 2
	-- The organ: a fan of pipes rising over the north wall, a console in front.
	for k = -7, 7 do
		if math.abs(k) > 1 then
			local h = 16 - math.abs(k) * 0.9 + (k % 2) * 1.2
			local p = Vector3.new(room.x + k * 1.4, h / 2, n - 0.4)
			part(f.decor, "Pipe", Vector3.new(h, 1.1, 1.1), CFrame.new(p) * UP, PAL.silver, M.Metal, { shape = CYL, shadow = true })
			part(f.decor, "PipeMouth", Vector3.new(0.6, 0.5, 0.2), CFrame.new(room.x + k * 1.4, 3.5, n + 0.2), PAL.lead, M.Metal)
			part(f.decor, "PipeCap", Vector3.new(0.3, 1.25, 1.25), CFrame.new(room.x + k * 1.4, h, n - 0.4) * UP, PAL.gold, M.Metal, { shape = CYL })
		end
	end
	part(f.decor, "OrganCase", Vector3.new(24, 3, 1.4), CFrame.new(room.x, 1.5, n + 0.9), PAL.woodDark, M.Wood)
	part(f.decor, "OrganTrim", Vector3.new(24.4, 0.4, 1.6), CFrame.new(room.x, 3.1, n + 0.9), PAL.gold, M.Metal)
	-- Choir stalls (low benches) along the side walls.
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local p = Vector3.new(room.x + sx * (room.w / 2 - 1.3), 0, room.z + sz * 16)
			part(f.decor, "Stall", Vector3.new(1.8, 1.4, 12), CFrame.new(p + Vector3.new(0, 0.7, 0)), PAL.wood, M.Wood)
			part(f.decor, "StallBack", Vector3.new(0.4, 3.4, 12), CFrame.new(p + Vector3.new(sx * 0.8, 1.7, 0)), PAL.woodDark, M.Wood)
		end
		banner(f.decor, Vector3.new(room.x + sx * (room.w / 2 - 0.15), 4.6, room.z), Vector3.new(-sx, 0, 0), 5)
		window(f.decor, Vector3.new(room.x + sx * 22, 4.6, n + 0.06), Vector3.new(0, 0, 1), 4, 5)
		votives(f.decor, Vector3.new(room.x + sx * 16, 0, n + 2), Vector3.new(0, 0, 1), sx == 1 and 16 or nil)
	end
	-- Hymn books scattered about.
	for _ = 1, 6 do
		local p = Vector3.new(room.x + rng:NextNumber(-room.w / 2 + 4, room.w / 2 - 4), 0.22, room.z + rng:NextNumber(-room.d / 2 + 6, room.d / 2 - 4))
		part(f.decor, "Hymnal", Vector3.new(1, 0.18, 1.3), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.3), 0), Color3.fromRGB(110, 30, 40), M.Fabric)
	end
end

function DECOR.cloister(f, room)
	buildFloor(f.floors, room, "grass")
	-- An arcade: slim columns and arches a walkway's width in from the walls.
	local inset = 6
	local hw, hd = room.w / 2 - inset, room.d / 2 - inset
	local function column(x, z)
		part(f.decor, "Column", Vector3.new(7, 1.1, 1.1), CFrame.new(x, 3.5, z) * UP, PAL.marble, M.Marble, { shape = CYL, shadow = true })
		part(f.decor, "ColumnCap", Vector3.new(1.6, 0.5, 1.6), CFrame.new(x, 7.2, z), PAL.stoneDark, M.Marble)
		part(f.decor, "ColumnBase", Vector3.new(1.6, 0.4, 1.6), CFrame.new(x, 0.3, z), PAL.stoneDark, M.Marble)
	end
	for k = -3, 3 do
		local x, z = room.x + k * hw / 3, room.z + k * hd / 3
		column(x, room.z - hd)
		column(x, room.z + hd)
		if math.abs(k) < 3 then
			column(room.x - hw, z)
			column(room.x + hw, z)
		end
	end
	for _, sz in ipairs({ -1, 1 }) do
		part(f.decor, "Arcade", Vector3.new(hw * 2 + 1.6, 0.8, 1.2), CFrame.new(room.x, 7.8, room.z + sz * hd), PAL.stoneDark, M.Marble)
		part(f.decor, "Arcade", Vector3.new(1.2, 0.8, hd * 2 + 1.6), CFrame.new(room.x + sz * hw, 7.8, room.z), PAL.stoneDark, M.Marble)
	end
	-- Flowers in the garden (not glowing: little bright balls on the floor read as enemy bullets), and a few gravestones.
	for _ = 1, 26 do
		local p = Vector3.new(room.x + rng:NextNumber(-hw + 2, hw - 2), 0.35, room.z + rng:NextNumber(-hd + 2, hd - 2))
		local tint = ({ Color3.fromRGB(240, 240, 255), Color3.fromRGB(230, 120, 170), Color3.fromRGB(250, 210, 90), Color3.fromRGB(170, 140, 255) })[rng:NextInteger(1, 4)]
		part(f.decor, "Flower", Vector3.one * 0.5, CFrame.new(p), tint, M.SmoothPlastic, { shape = BALL })
		part(f.decor, "Stem", Vector3.new(0.1, 0.35, 0.1), CFrame.new(p - Vector3.new(0, 0.3, 0)), Color3.fromRGB(70, 120, 60), M.Grass)
	end
	for k = 1, 3 do
		local p = Vector3.new(room.x - hw + 3 + k * 4, 0, room.z + hd - 3)
		part(f.decor, "Gravestone", Vector3.new(1.8, 2.4, 0.5), CFrame.new(p + Vector3.new(0, 1.2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), 0, math.rad(rng:NextNumber(-6, 6))), PAL.stone, M.Slate)
	end
	-- The tell-tale crack is drawn on the wall blocker by the server; moss creeps toward it here.
	for _ = 1, 5 do
		local p = Vector3.new(room.x + room.w / 2 - 0.4, 0.2, room.z + rng:NextNumber(-7, 7))
		part(f.decor, "Rubble", Vector3.new(rng:NextNumber(0.4, 0.9), rng:NextNumber(0.3, 0.6), rng:NextNumber(0.4, 0.9)), CFrame.new(p) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), 0), PAL.stone, M.Slate)
	end
	window(f.decor, Vector3.new(room.x, 4.6, room.z - room.d / 2 + 0.06), Vector3.new(0, 0, 1), 4.4, 5)
end

function DECOR.scriptorium(f, room)
	buildFloor(f.floors, room, "wood")
	local n, s = room.z - room.d / 2, room.z + room.d / 2
	for k = -4, 4 do
		if k ~= 0 then bookshelf(f.decor, Vector3.new(room.x + k * 6.4, 0, n + 0.8), Vector3.new(0, 0, 1), 6) end
	end
	for k = -1, 1, 2 do
		bookshelf(f.decor, Vector3.new(room.x - room.w / 2 + 0.8, 0, room.z + k * 17), Vector3.new(1, 0, 0), 9)
	end
	-- Writing desks with open books, ink and a candle, against the south wall.
	for k = -2, 2 do
		local p = Vector3.new(room.x + k * 9, 0, s - 2.2)
		part(f.decor, "Desk", Vector3.new(4.4, 2.3, 2.2), CFrame.new(p + Vector3.new(0, 1.15, 0)), PAL.wood, M.Wood)
		part(f.decor, "OpenBook", Vector3.new(1.6, 0.12, 1.1), CFrame.new(p + Vector3.new(-0.5, 2.36, 0)) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), Color3.fromRGB(240, 232, 210), M.SmoothPlastic)
		part(f.decor, "Ink", Vector3.new(0.4, 0.4, 0.4), CFrame.new(p + Vector3.new(1.3, 2.5, -0.2)), PAL.lead, M.Glass)
		if k % 2 == 0 then candle(f.decor, p + Vector3.new(1.6, 2.3, 0.4), 0.6) end
	end
	-- Loose pages and an ink spill.
	for _ = 1, 14 do
		local p = Vector3.new(room.x + rng:NextNumber(-room.w / 2 + 3, room.w / 2 - 3), 0.18, room.z + rng:NextNumber(-room.d / 2 + 4, room.d / 2 - 5))
		part(f.decor, "Page", Vector3.new(0.9, 0.03, 1.2), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.3), 0), Color3.fromRGB(235, 228, 205), M.SmoothPlastic)
	end
	part(f.decor, "InkSpill", Vector3.new(0.05, 3.4, 2.6), CFrame.new(room.x + 12, 0.17, room.z + 6) * UP, Color3.fromRGB(14, 12, 24), M.Glass, { shape = CYL })
	votives(f.decor, Vector3.new(room.x + room.w / 2 - 1.4, 0, room.z - 12), Vector3.new(-1, 0, 0), 16)
	chandelier(f.decor, Vector3.new(room.x, 0, room.z), 3, nil)
end

function DECOR.belfry(f, room)
	buildFloor(f.floors, room, "wood")
	local n = room.z - room.d / 2
	-- Bell ropes hanging down from the dark, coiled on the floor.
	for _, p in ipairs({ { -24, -24 }, { 24, -24 }, { -24, 24 }, { 24, 24 }, { -8, -30 }, { 8, -30 } }) do
		local x, z = room.x + p[1], room.z + p[2]
		part(f.decor, "Rope", Vector3.new(0.3, 22, 0.3), CFrame.new(x, 11, z), Color3.fromRGB(170, 140, 95), M.Fabric)
		part(f.decor, "Sally", Vector3.new(0.6, 1.8, 0.6), CFrame.new(x, 4, z), PAL.crimson, M.Fabric)
		part(f.decor, "Coil", Vector3.new(0.3, 1.6, 1.6), CFrame.new(x, 0.25, z) * UP, Color3.fromRGB(150, 120, 80), M.Fabric, { shape = CYL })
	end
	-- Small bells hung along the wall tops.
	for k = -3, 3 do
		local p = Vector3.new(room.x + k * 9, 9.3, n - 1)
		part(f.decor, "WallBell", Vector3.new(1.4, 1.6, 1.6), CFrame.new(p) * UP, PAL.bronze, M.Metal, { shape = CYL })
		part(f.decor, "WallBellLip", Vector3.new(0.3, 2, 2), CFrame.new(p - Vector3.new(0, 0.7, 0)) * UP, PAL.bronze, M.Metal, { shape = CYL })
	end
	-- Heavy beams across the corners.
	for _, sx in ipairs({ -1, 1 }) do
		part(f.decor, "Beam", Vector3.new(1.4, 1.4, room.d), CFrame.new(room.x + sx * (room.w / 2 - 3), 12.5, room.z), PAL.woodDark, M.Wood, { shadow = true })
		votives(f.decor, Vector3.new(room.x + sx * (room.w / 2 - 1.4), 0, room.z), Vector3.new(-sx, 0, 0), sx == 1 and 18 or nil)
		window(f.decor, Vector3.new(room.x + sx * 18, 4.6, n + 0.06), Vector3.new(0, 0, 1), 4, 5)
	end
	chandelier(f.decor, Vector3.new(room.x, 0, room.z), 3.8, 36)
end

function DECOR.crypt(f, room) -- The Bell Tower (the boss room)
	buildFloor(f.floors, room, "checker")
	local n = room.z - room.d / 2
	-- A great round rug where the Bell comes down, and its fixed pillars.
	part(f.decor, "Rug", Vector3.new(0.12, 34, 34), CFrame.new(room.x, 0.16, room.z) * UP, PAL.crimson, M.Fabric, { shape = CYL })
	part(f.decor, "RugRing", Vector3.new(0.1, 36, 36), CFrame.new(room.x, 0.14, room.z) * UP, PAL.gold, M.Fabric, { shape = CYL })
	part(f.decor, "RugStar", Vector3.new(0.14, 12, 12), CFrame.new(room.x, 0.18, room.z) * UP, PAL.gold, M.Fabric, { shape = CYL })
	for _, p in ipairs(room.pillars) do
		local x, z = room.x + p[1], room.z + p[2]
		part(f.solid, "Pillar", Vector3.new(4, 8, 4), CFrame.new(x, 4, z), PAL.marble:Lerp(PAL.stone, 0.35), M.Marble, { solid = true })
		part(f.decor, "PillarBase", Vector3.new(5, 0.8, 5), CFrame.new(x, 0.4, z), PAL.stoneDark, M.Marble)
		part(f.decor, "PillarCap", Vector3.new(5, 0.6, 5), CFrame.new(x, 8.3, z), PAL.gold, M.Metal)
		flame(f.decor, Vector3.new(x, 9.1, z), 0.7)
	end
	-- The great rose window over the north wall: wedges of glass in a ring, a gold hub and a stone frame.
	local c = Vector3.new(room.x, 9, n + 0.2)
	part(f.decor, "RoseFrame", Vector3.new(0.6, 15, 15), CFrame.new(c + Vector3.new(0, 0, -0.35)) * CFrame.Angles(0, math.rad(90), 0), PAL.trim, M.Slate, { shape = CYL })
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2
		local p = c + Vector3.new(math.cos(a) * 4.4, math.sin(a) * 4.4, 0)
		part(f.decor, "RoseGlass", Vector3.new(2.2, 4.8, 0.2), CFrame.new(p) * CFrame.Angles(0, 0, a + math.pi / 2), GLASS[k % #GLASS + 1], M.Neon, { t = 0.1 })
		local q = c + Vector3.new(math.cos(a + 0.26) * 6.4, math.sin(a + 0.26) * 6.4, 0)
		part(f.decor, "RosePetal", Vector3.one * 1.3, CFrame.new(q) * CFrame.Angles(0, 0, math.rad(45)), GLASS[(k + 2) % #GLASS + 1], M.Neon, { t = 0.1, shape = BALL })
	end
	part(f.decor, "RoseHub", Vector3.new(0.4, 2.6, 2.6), CFrame.new(c + Vector3.new(0, 0, 0.1)) * CFrame.Angles(0, math.rad(90), 0), PAL.gold, M.Neon, { shape = CYL })
	for k = 1, 5 do
		local color = GLASS[k]
		local spot = Vector3.new(room.x + (k - 3) * 4.5, 0.18, n + 9 + math.abs(k - 3) * 1.5)
		part(f.decor, "LightPool", Vector3.new(4.2, 0.02, 9), CFrame.lookAt(spot, spot + Vector3.new((k - 3) * 0.15, 0, 1)), color, M.Neon, { t = 0.84 })
	end
	-- Broken bell pieces and ropes about the edges.
	for _ = 1, 10 do
		local sx, sz = rng:NextInteger(0, 1) * 2 - 1, rng:NextNumber(-1, 1)
		local p = Vector3.new(room.x + sx * rng:NextNumber(room.w / 2 - 8, room.w / 2 - 2), 0.4, room.z + sz * (room.d / 2 - 6))
		part(f.decor, "BellShard", Vector3.new(rng:NextNumber(1, 2.4), 0.5, rng:NextNumber(0.8, 1.6)), CFrame.new(p) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6), rng:NextNumber(-0.4, 0.4)), PAL.bronze, M.Metal)
	end
	for _, sx in ipairs({ -1, 1 }) do
		for k = -1, 1 do
			banner(f.decor, Vector3.new(room.x + sx * (room.w / 2 - 0.15), 4.6, room.z + k * 26), Vector3.new(-sx, 0, 0), 6)
		end
		votives(f.decor, Vector3.new(room.x + sx * 22, 0, n + 1.6), Vector3.new(0, 0, 1), 20)
		statue(f.decor, Vector3.new(room.x + sx * 40, 0, n + 4), Vector3.new(-sx * 0.5, 0, 1).Unit, Color3.fromRGB(255, 220, 140))
	end
	chandelier(f.decor, Vector3.new(room.x - 22, 0, room.z), 3.4, 30)
	chandelier(f.decor, Vector3.new(room.x + 22, 0, room.z), 3.4, 30)
end

function DECOR.shrine(f, room)
	buildFloor(f.floors, room, "checker")
	local n = room.z - room.d / 2
	part(f.decor, "Altar", Vector3.new(6, 2.6, 2.6), CFrame.new(room.x, 1.3, n + 4), PAL.marble, M.Marble)
	part(f.decor, "AltarCloth", Vector3.new(6.3, 0.12, 2.8), CFrame.new(room.x, 2.66, n + 4), PAL.gold, M.Fabric)
	part(f.decor, "AltarCloth", Vector3.new(2, 2, 0.1), CFrame.new(room.x, 1.7, n + 5.33), PAL.crimson, M.Fabric)
	statue(f.decor, Vector3.new(room.x, 0, n + 1.8), Vector3.new(0, 0, 1), Color3.fromRGB(255, 240, 180))
	-- A shaft of light from above, and petals about the floor.
	part(f.decor, "LightShaft", Vector3.new(30, 7, 7), CFrame.new(room.x, 14, n + 3) * UP, Color3.fromRGB(255, 240, 200), M.Neon, { shape = CYL, t = 0.9 })
	for _, sx in ipairs({ -1, 1 }) do
		candle(f.decor, Vector3.new(room.x + sx * 2.4, 2.72, n + 4), 0.8)
		votives(f.decor, Vector3.new(room.x + sx * 9, 0, n + 3), Vector3.new(0, 0, 1), sx == 1 and 18 or nil)
	end
	for _ = 1, 30 do
		local p = Vector3.new(room.x + rng:NextNumber(-10, 10), 0.18, room.z + rng:NextNumber(-8, 10))
		part(f.decor, "Petal", Vector3.new(0.4, 0.04, 0.6), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.3), 0), Color3.fromRGB(235, 110, 150), M.SmoothPlastic)
	end
end

function DECOR.vault(f, room)
	buildFloor(f.floors, room, "stone")
	local n = room.z - room.d / 2
	-- Heaps of coins and a couple of locked strongboxes (the real loot is dropped by the server).
	for _ = 1, 40 do
		local a, r = rng:NextNumber(0, 6.3), rng:NextNumber(0, 4)
		local p = Vector3.new(room.x - 5 + math.cos(a) * r, 0.2 + (4 - r) * 0.12, n + 6 + math.sin(a) * r * 0.6)
		part(f.decor, "Coin", Vector3.new(0.12, 0.8, 0.8), CFrame.new(p) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), math.rad(90) + rng:NextNumber(-0.5, 0.5)), PAL.gold, M.Metal, { shape = CYL })
	end
	for k = -1, 1, 2 do
		local p = Vector3.new(room.x + k * 7, 0, n + 2.5)
		part(f.decor, "Strongbox", Vector3.new(3, 2, 2), CFrame.new(p + Vector3.new(0, 1, 0)), PAL.woodDark, M.Wood)
		part(f.decor, "Band", Vector3.new(3.1, 0.3, 2.1), CFrame.new(p + Vector3.new(0, 1.6, 0)), PAL.lead, M.Metal)
		part(f.decor, "Lock", Vector3.new(0.5, 0.6, 0.2), CFrame.new(p + Vector3.new(0, 1.2, 1.05)), PAL.gold, M.Metal)
	end
	banner(f.decor, Vector3.new(room.x + 4, 4.6, n + 0.2), Vector3.new(0, 0, 1), 4.5)
	candle(f.decor, Vector3.new(room.x + 9, 0, n + 2), 1.2)
	local glow = flame(f.decor, Vector3.new(room.x, 5, room.z), 0.01, 18, 1.3)
	glow.Transparency = 1
	glow.PointLight.Color = Color3.fromRGB(255, 210, 120)
end

-- Each room's light and drifting dust (the dust copied from the Crypt's entrance).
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
		dust.Parent = f.decor
	end
end

-- The hidden passages: a short walled corridor from the gap in the room's wall to the secret room's side.
local function passage(f, room, side, secret)
	local from, dir = Shared.doorSpot(room, side)
	local to = Shared.doorSpot(secret, side == "E" and "W" or side == "W" and "E" or side == "N" and "S" or "N")
	local mid = (from + to) / 2
	local len = (to - from).Magnitude
	local alongX = math.abs(dir.X) > 0.5
	local half = Shared.SECRET_GAP / 2
	part(f.floors, "Passage", alongX and Vector3.new(len, 1, half * 2 + 2) or Vector3.new(half * 2 + 2, 1, len), CFrame.new(mid.X, -0.5, mid.Z), PAL.slate, M.Slate, { solid = true })
	part(f.floors, "PassageStones", alongX and Vector3.new(len, 0.1, half * 2 - 0.4) or Vector3.new(half * 2 - 0.4, 0.1, len), CFrame.new(mid.X, 0.05, mid.Z), PAL.stone:Lerp(PAL.trim, 0.4), M.Slate)
	for _, s in ipairs({ -1, 1 }) do
		local off = alongX and Vector3.new(0, 0, s * (half + 1)) or Vector3.new(s * (half + 1), 0, 0)
		local wl = len - 4
		part(f.solid, "Wall", alongX and Vector3.new(wl, WALL_H, 2) or Vector3.new(2, WALL_H, wl), CFrame.new(mid + off + Vector3.new(0, WALL_H / 2, 0)), PAL.stoneDark, M.Limestone, { solid = true })
		part(f.decor, "Cap", alongX and Vector3.new(wl + 0.6, 0.5, 2.8) or Vector3.new(2.8, 0.5, wl + 0.6), CFrame.new(mid + off + Vector3.new(0, 8.25, 0)), PAL.trim, M.Slate)
	end
	-- The secret room's wall has a plain opening on this side.
	return side == "E" and "W" or side == "W" and "E" or side == "N" and "S" or "N"
end

-- Corridors between the rooms: a carpeted walk under arching ribs, with a lantern halfway.
local function corridor(f, c)
	local a, b = Shared.ROOM_BY_ID[c[1]], Shared.ROOM_BY_ID[c[3]]
	local pa, da = Shared.doorSpot(a, c[2])
	local pb = Shared.doorSpot(b, c[4])
	local mid, len = (pa + pb) / 2, (pb - pa).Magnitude
	local alongX = math.abs(da.X) > 0.5
	local function sz(l, w, h) return alongX and Vector3.new(l, h, w) or Vector3.new(w, h, l) end
	part(f.floors, "Corridor", sz(len, 14, 1), CFrame.new(mid.X, -0.5, mid.Z), PAL.slate, M.Slate, { solid = true })
	part(f.floors, "Runner", sz(len, 6, 0.12), CFrame.new(mid.X, 0.06, mid.Z), PAL.crimson, M.Fabric)
	part(f.floors, "RunnerEdge", sz(len, 6.8, 0.1), CFrame.new(mid.X, 0.04, mid.Z), PAL.gold, M.Fabric)
	part(f.floors, "Flagstones", sz(len, 12, 0.08), CFrame.new(mid.X, 0.02, mid.Z), PAL.stone:Lerp(PAL.trim, 0.3), M.Slate)
	local wl = len - 4
	for _, s in ipairs({ -1, 1 }) do
		local off = alongX and Vector3.new(0, 0, s * 7) or Vector3.new(s * 7, 0, 0)
		part(f.solid, "Wall", sz(wl, 2, WALL_H), CFrame.new(mid + off + Vector3.new(0, WALL_H / 2, 0)), PAL.stone, M.Limestone, { solid = true })
		part(f.decor, "Cap", sz(wl + 0.6, 2.8, 0.5), CFrame.new(mid + off + Vector3.new(0, 8.25, 0)), PAL.trim, M.Slate)
		-- Little iron lanterns along the walls (glow only).
		for k = -1, 1, 2 do
			local p = mid + off * 0.86 + (alongX and Vector3.new(k * wl / 4, 5, 0) or Vector3.new(0, 5, k * wl / 4))
			part(f.decor, "Lantern", Vector3.new(0.7, 1, 0.7), CFrame.new(p), PAL.lead, M.Metal)
			flame(f.decor, p + Vector3.new(0, 0.1, 0), 0.45)
		end
	end
	-- Ribs arching over the walk.
	local ribs = math.floor(wl / 8)
	for k = 1, ribs do
		local o = -wl / 2 + wl * k / (ribs + 1)
		local p = mid + (alongX and Vector3.new(o, 8.9, 0) or Vector3.new(0, 8.9, o))
		part(f.decor, "Rib", sz(0.9, 16, 0.7), CFrame.new(p), PAL.stoneDark, M.Marble)
	end
	local glow = flame(f.decor, mid + Vector3.new(0, 6, 0), 0.01, 16, 0.8)
	glow.Transparency = 1
end

-- Builds it all.
function B.build()
	Shared = loadstring(game:GetService("ReplicatedStorage").GShared.Source)()
	-- Out with the old floor 2 (the copies of the Crypt, or a previous build).
	for _, g in ipairs({ D.Floors, D.Solid, D.Decor }) do
		for _, c in ipairs(g:GetChildren()) do
			if c:IsA("Folder") and c.Name:match("2$") then c:Destroy() end
		end
	end
	for _, door in ipairs(D.Solid.Doors:GetChildren()) do
		local id = door.Name:match("^(%a+)_%a$")
		local room = id and Shared.ROOM_BY_ID[id]
		if room and room.floor == 2 or door.Name:match("2_%a$") then door:Destroy() end
	end
	local secretSides = {}
	for _, s in ipairs(Shared.SECRETS) do
		secretSides[s.room] = secretSides[s.room] or {}
		secretSides[s.room][s.side] = true
	end
	local made = 0
	for _, room in ipairs(Shared.ROOMS) do
		if room.floor == 2 then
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
			if decor then decor(f, room) else buildFloor(f.floors, room, "checker") end
			local cool = room.base == "cloister" or room.base == "vault" or room.base == "shrine"
			ambience(f, room, cool and Color3.fromRGB(170, 190, 255) or Color3.fromRGB(255, 220, 175), math.min(60, math.max(room.w, room.d) * 0.62 + 6))
			made += #f.floors:GetChildren() + #f.solid:GetChildren() + #f.decor:GetChildren()
			task.wait()
		end
	end
	local cf = { floors = folder(D.Floors, "Corridors2"), solid = folder(D.Solid, "Corridors2"), decor = folder(D.Decor, "Corridors2") }
	for _, c in ipairs(Shared.CORRIDORS) do
		if Shared.ROOM_BY_ID[c[1]].floor == 2 then corridor(cf, c) end
	end
	for _, s in ipairs(Shared.SECRETS) do
		if Shared.ROOM_BY_ID[s.room].floor == 2 then passage(cf, Shared.ROOM_BY_ID[s.room], s.side, Shared.ROOM_BY_ID[s.to]) end
	end
	local lights = 0
	for _, d in ipairs(D:GetDescendants()) do
		if d:IsA("Light") and Shared.floorAt(d.Parent.Position) == 2 then lights += 1 end
	end
	return made, lights
end

return B
