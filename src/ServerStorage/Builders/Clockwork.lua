-- Builds floor 4, the Clockwork Belfry, into Workspace.Dungeon from GShared's room list (rooms on floor 4): rooms of
-- dark wood and brass hung inside the great clock, over a deep pit of slowly turning gears, joined by plank walks.
-- The set pieces (gears, clock faces and hands, pendulums, workbenches, bells, the winding key, lamps) are the
-- Blender models in ServerStorage.ClockworkKit (see art/blender/clockwork_kit.py); a piece missing from there is
-- stood in for by plain parts.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what
-- it built before (every folder and door ending in "4"), so it can be run again after changes.
local B = {}

local Shared
local D = workspace:WaitForChild("Dungeon")
local KIT = game:GetService("ServerStorage"):FindFirstChild("ClockworkKit")
local FLOOR = 4
local WALL_H = 8
local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
local C = Color3.fromRGB
local PAL = {
	pit = C(16, 11, 9), soot = C(44, 32, 26), wood = C(156, 104, 64), woodDark = C(104, 66, 42), woodLight = C(186, 132, 84),
	brass = C(200, 152, 74), brassDark = C(122, 88, 44), copper = C(184, 104, 62), iron = C(56, 52, 56),
	ivory = C(236, 224, 196), amber = C(255, 190, 100), ember = C(255, 140, 60), glass = C(255, 214, 150),
}
local rng = Random.new(4044)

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
local UP = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder (which runs along X) upright: a disc lying flat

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

-- Kit pieces ------------------------------------------------------------------------------------------
-- Each kit piece is one MeshPart made at its own size (see clockwork_kit.py): Gear (10 across, 1 thick, lying
-- flat), ClockFace (10 across, lying flat, 12 o'clock toward -Z), HourHand and MinuteHand (lying flat, pointing
-- -Z, their hub about 15% of their length from the tail, so their middle is 35% ahead of it), Pendulum (hanging down, its pivot at the top), Workbench, Bell,
-- WindingKey, Lamp and Spring. Without the kit, plain stand-ins.
local function standIn(name, size)
	local m = Instance.new("Model")
	local function add(n, s, cf, color, mat, shape)
		local p = part(m, n, s, cf, color, mat, { shape = shape })
		return p
	end
	if name == "Gear" then
		add("Gear", Vector3.new(size.Y, size.X, size.Z), UP, PAL.brass, M.Metal, CYL)
		for k = 0, 11 do
			add("Tooth", Vector3.new(size.X * 0.1, size.Y, size.X * 0.08), CFrame.Angles(0, k * math.pi / 6, 0) * CFrame.new(0, 0, -size.X * 0.52), PAL.brass, M.Metal)
		end
	elseif name == "ClockFace" then
		add("Face", Vector3.new(size.Y, size.X, size.Z), UP, PAL.ivory, M.SmoothPlastic, CYL)
	elseif name == "HourHand" or name == "MinuteHand" then
		add("Hand", size, CFrame.new(), PAL.iron, M.Metal)
	elseif name == "Pendulum" then
		add("Rod", Vector3.new(0.3, size.Y, 0.3), CFrame.new(), PAL.brass, M.Metal)
		add("Bob", Vector3.new(size.X, size.X, size.X * 0.4), CFrame.new(0, -size.Y / 2, 0), PAL.brass, M.Metal, CYL)
	elseif name == "Lamp" then
		add("Lamp", Vector3.one * size.X, CFrame.new(), PAL.amber, M.Neon, BALL)
	else
		add(name, size, CFrame.new(), PAL.woodDark, M.Wood)
	end
	return m
end
local KIT_SIZE = {
	Gear = Vector3.new(10, 1, 10), ClockFace = Vector3.new(10, 0.4, 10), HourHand = Vector3.new(0.9, 0.2, 3.2), MinuteHand = Vector3.new(0.7, 0.2, 4.6),
	Pendulum = Vector3.new(3, 14, 1), Workbench = Vector3.new(6, 3.4, 2.6), Bell = Vector3.new(3, 4.6, 3), WindingKey = Vector3.new(10, 1.2, 4),
	Lamp = Vector3.new(1.2, 2, 1.2), Spring = Vector3.new(2, 4, 2),
}
-- A kit piece's own size (the Blender model's, or the stand-in's).
local function kitSize(name)
	local src = KIT and KIT:FindFirstChild(name)
	return src and src.Size or KIT_SIZE[name]
end
-- A kit piece at cf, scale times its own size, inside a Model (named name) so it can be spun or swung as one.
-- opts: solid, shadow, spin (radians a second), swing (radians either way), axis.
local function kit(parent, name, cf, scale, opts)
	opts = opts or {}
	local m
	local src = KIT and KIT:FindFirstChild(name)
	if src then
		m = Instance.new("Model")
		local p = src:Clone()
		p.Size = src.Size * scale
		p.CFrame = CFrame.new()
		p.Parent = m
		m.PrimaryPart = p
	else
		m = standIn(name, KIT_SIZE[name] * scale)
	end
	m.Name = name
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide, p.CanQuery, p.CanTouch = opts.solid == true, opts.solid == true, false
			p.CastShadow = opts.shadow == true
		end
	end
	m.WorldPivot = CFrame.new()
	m:PivotTo(cf)
	if opts.spin then
		m:SetAttribute("Spin", opts.spin)
		if opts.swing then m:SetAttribute("Swing", opts.swing) end
		if opts.axis then m:SetAttribute("SpinAxis", opts.axis) end
	end
	m.Parent = parent
	return m
end
-- A gear lying flat at pos, d across, turning (spin radians a second; it keeps turning on the players' screens).
local function gear(parent, pos, d, spin, opts)
	opts = opts or {}
	opts.spin = spin
	return kit(parent, "Gear", CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6.3), 0), d / 10, opts)
end
-- A clock face lying flat at pos, d across, with its hands (hours and minutes as numbers, or turning if spin).
local function clockFace(parent, pos, d, h, m, spin)
	kit(parent, "ClockFace", CFrame.new(pos), d / 10)
	local s = d / 10
	for _, hand in ipairs({ { "HourHand", (h or 10) * 30, 0.1, spin and spin / 12 }, { "MinuteHand", (m or 10) * 6, 0.2, spin } }) do
		local size = kitSize(hand[1]) * s
		-- (Hung by its hub: the hand's middle sits ahead of the hub along the hand, so it turns about the hub.)
		local hub = CFrame.new(pos + Vector3.new(0, 0.25 * s + hand[3] * s, 0)) * CFrame.Angles(0, -math.rad(hand[2]), 0)
		local model = kit(parent, hand[1], hub * CFrame.new(0, 0, -size.Z * 0.35), s)
		model.WorldPivot = hub
		if hand[4] then model:SetAttribute("Spin", -hand[4]) end
	end
	part(parent, "ClockHub", Vector3.new(0.4 * s, 0.9 * s, 0.9 * s), CFrame.new(pos + Vector3.new(0, 0.45 * s, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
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
-- style: "parquet" (dark wooden planks laid in squares that alternate their grain, a brass inlay round the edge),
-- "plate" (riveted brass plates) or "glass" (clear panes over something lit below: the clock face, the pendulum).
-- Each room hangs over the pit on a wooden keel, so it reads as floating.
local function buildFloor(f, room, style)
	-- (Wide enough to run under the walls, so the doors waiting under the floor can't be seen past them.)
	local base = part(f.floors, "Floor", Vector3.new(room.w + 4, 1, room.d + 4), CFrame.new(room.x, -0.5, room.z), PAL.soot, M.Wood, { solid = true })
	if style == "glass" then
		-- (Nothing under a glass floor but what's meant to be seen through it, and a brass frame round its edge.)
		base.Transparency = 1
		for _, s in ipairs({ -1, 1 }) do
			part(f.decor, "Frame", Vector3.new(room.w + 5, 1.2, 1.4), CFrame.new(room.x, -0.7, room.z + s * (room.d / 2 + 1.8)), PAL.brassDark, M.Metal)
			part(f.decor, "Frame", Vector3.new(1.4, 1.2, room.d + 5), CFrame.new(room.x + s * (room.w / 2 + 1.8), -0.7, room.z), PAL.brassDark, M.Metal)
		end
	else
		part(f.decor, "Rim", Vector3.new(room.w + 5.4, 1.4, room.d + 5.4), CFrame.new(room.x, -1.6, room.z), PAL.brassDark, M.Metal)
		part(f.decor, "Keel", Vector3.new(room.w - 2, 3, room.d - 2), CFrame.new(room.x, -3.8, room.z), PAL.woodDark, M.WoodPlanks)
		for k = -1, 1 do
			part(f.decor, "Beam", Vector3.new(1.4, 1.6, room.d + 6), CFrame.new(room.x + k * room.w / 3, -2.4, room.z), PAL.woodDark, M.Wood)
		end
	end
	local n, m = math.max(1, math.floor(room.w / 6 + 0.5)), math.max(1, math.floor(room.d / 6 + 0.5))
	local tw, td = room.w / n, room.d / m
	for i = 0, n - 1 do
		for j = 0, m - 1 do
			local x, z = room.x - room.w / 2 + tw * (i + 0.5), room.z - room.d / 2 + td * (j + 0.5)
			local edge = i == 0 or j == 0 or i == n - 1 or j == m - 1
			if style == "glass" then
				part(f.floors, "Pane", Vector3.new(tw - 0.3, 0.1, td - 0.3), CFrame.new(x, 0.05, z), C(225, 230, 240), M.SmoothPlastic, { t = 0.9 }) -- (Glass blurs what's under it)
			elseif style == "plate" then
				part(f.floors, "Plate", Vector3.new(tw - 0.12, 0.1, td - 0.12), CFrame.new(x, 0.05, z), PAL.brass:Lerp(PAL.brassDark, rng:NextNumber(0.2, 0.6)), M.DiamondPlate)
				for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
					part(f.floors, "Rivet", Vector3.new(0.3, 0.06, 0.3), CFrame.new(x + c[1] * (tw / 2 - 0.5), 0.12, z + c[2] * (td / 2 - 0.5)), PAL.brassDark, M.Metal)
				end
			else
				-- Planks: three to a square, running across the square or along it in turn.
				local across = (i + j) % 2 == 0
				for k = -1, 1 do
					local tone = PAL.wood:Lerp(PAL.woodDark, rng:NextNumber(0, 0.7))
					local size = across and Vector3.new(tw - 0.1, 0.1, td / 3 - 0.08) or Vector3.new(tw / 3 - 0.08, 0.1, td - 0.1)
					local off = across and Vector3.new(0, 0, k * td / 3) or Vector3.new(k * tw / 3, 0, 0)
					part(f.floors, "Plank", size, CFrame.new(x, 0.05, z) + off, edge and tone:Lerp(PAL.woodDark, 0.4) or tone, M.WoodPlanks)
				end
			end
		end
	end
	if style ~= "glass" then
		-- The brass inlay, one square in from the walls.
		for _, s in ipairs({ -1, 1 }) do
			part(f.floors, "Inlay", Vector3.new(room.w - tw * 2 + 0.4, 0.12, 0.4), CFrame.new(room.x, 0.07, room.z + s * (room.d / 2 - td)), PAL.brass, M.Metal)
			part(f.floors, "Inlay", Vector3.new(0.4, 0.12, room.d - td * 2 + 0.4), CFrame.new(room.x + s * (room.w / 2 - tw), 0.07, room.z), PAL.brass, M.Metal)
		end
	end
end

-- Walls ----------------------------------------------------------------------------------------
-- Dark wood panelling on a brass-trimmed base, a row of little brass gears along the top (seen from above), and
-- doorways between brass posts with lamps, a gear over each; a plain gap on a secret's side (its blocker is added by
-- the server each run); tall brass corner columns, each crowned by a turning gear.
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
			local mid = (from + to) / 2
			part(f.solid, "Wall", sz(L, WALL_H, 2), CFrame.new(along(axis, c, mid, WALL_H / 2)), PAL.woodDark, M.WoodPlanks, { solid = true })
			part(f.decor, "WallBase", sz(L + 0.1, 1.4, 2.3), CFrame.new(along(axis, c, mid, 0.7)), PAL.brassDark, M.Metal)
			part(f.decor, "Cap", sz(L + 0.3, 0.5, 2.6), CFrame.new(along(axis, c, mid, WALL_H + 0.25)), PAL.brass, M.Metal)
			local count = math.floor(L / 6)
			for k = 1, count do
				local o = from + L * k / (count + 1)
				part(f.decor, "Stile", sz(0.5, WALL_H - 1.6, 2.2), CFrame.new(along(axis, c, o, WALL_H / 2 + 0.4)), PAL.wood, M.Wood)
				if k % 2 == 1 then gear(f.decor, along(axis, c, o, WALL_H + 0.6), 1.8) end -- (still: there are hundreds)
			end
		end
		if gap then
			seg(-len / 2, -gap / 2)
			seg(gap / 2, len / 2)
			if doors[side] then
				for _, s in ipairs({ -1, 1 }) do
					local pos = along(axis, c, s * (gap / 2 + 1.6))
					part(f.solid, "Post", Vector3.new(3, 9.5, 3), CFrame.new(pos + Vector3.new(0, 4.75, 0)), PAL.brassDark, M.Metal, { solid = true })
					part(f.decor, "PostBand", Vector3.new(3.3, 0.4, 3.3), CFrame.new(pos + Vector3.new(0, 2.6, 0)), PAL.brass, M.Metal)
					part(f.decor, "PostCap", Vector3.new(3.6, 0.6, 3.6), CFrame.new(pos + Vector3.new(0, 9.8, 0)), PAL.brass, M.Metal)
					kit(f.decor, "Lamp", CFrame.new(pos + Vector3.new(0, 11.1, 0)), 1)
				end
				-- A gear standing over the doorway, half sunk in a brass beam.
				part(f.decor, "Lintel", sz(gap + 6, 0.8, 1.6), CFrame.new(along(axis, c, 0, 10.2)), PAL.brass, M.Metal)
				gear(f.decor, along(axis, c, 0, 10.8), 3.6, 0.6)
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
			part(f.solid, "Post", Vector3.new(3.4, 10, 3.4), CFrame.new(p + Vector3.new(0, 5, 0)), PAL.brassDark, M.Metal, { solid = true })
			part(f.decor, "ColumnBand", Vector3.new(3.7, 0.5, 3.7), CFrame.new(p + Vector3.new(0, 8.4, 0)), PAL.brass, M.Metal)
			gear(f.decor, p + Vector3.new(0, 10.4, 0), 4.6, (sx * sz) * 0.5)
		end
	end
end

-- Each room's light and drifting motes (the dust copied from the Crypt's entrance, tinted like lamplight).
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
		dust.ParticleEmitter.Color = ColorSequence.new(C(255, 220, 160), C(255, 180, 110))
		dust.Parent = f.decor
	end
end

-- Decor pieces ------------------------------------------------------------------------------------
-- Gears set in the floor, turning (cut into a brass-ringed well so they read as sunk in).
local function floorGear(f, pos, d, spin)
	part(f.decor, "GearWell", Vector3.new(0.06, d + 1.2, d + 1.2), CFrame.new(pos + Vector3.new(0, 0.11, 0)) * UP, PAL.pit, M.Slate, { shape = CYL })
	part(f.decor, "GearRing", Vector3.new(0.05, d + 1.8, d + 1.8), CFrame.new(pos + Vector3.new(0, 0.1, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
	gear(f.decor, pos + Vector3.new(0, 0.14, 0), d, spin)
end
-- Workbenches against a wall: pos at the wall's foot, facing into the room.
local function bench(f, pos, facing)
	kit(f.decor, "Workbench", CFrame.lookAt(pos, pos + facing) * CFrame.new(0, kitSize("Workbench").Y / 2, 0), 1, { shadow = true })
end
local function lamp(f, pos, light)
	kit(f.decor, "Lamp", CFrame.new(pos), 1)
	if light then glow(f.decor, pos + Vector3.new(0, 0.5, 0), 0.01, PAL.amber, light, 1.1).Transparency = 1 end
end

local DECOR = {}

function DECOR.start(f, room)
	buildFloor(f, room, "parquet")
	-- A clock face set in the middle of the floor, stopped at the stroke of twelve, and lamps round the walls.
	clockFace(f.decor, Vector3.new(room.x, 0.12, room.z), 16, 12, 0)
	for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		lamp(f, Vector3.new(room.x + c[1] * (room.w / 2 - 3), 0.8, room.z + c[2] * (room.d / 2 - 3)), c[2] < 0 and 14)
	end
end

function DECOR.gearhall(f, room)
	buildFloor(f, room, "parquet")
	-- Gears of every size sunk in the floor, meshing as they turn (neighbours turn opposite ways).
	floorGear(f, Vector3.new(room.x - 20, 0, room.z - 16), 9, 0.5)
	floorGear(f, Vector3.new(room.x - 12.3, 0, room.z - 12.2), 5, -0.9)
	floorGear(f, Vector3.new(room.x + 22, 0, room.z + 14), 10, -0.4)
	floorGear(f, Vector3.new(room.x + 14, 0, room.z + 18.2), 5.4, 0.75)
	floorGear(f, Vector3.new(room.x + 26, 0, room.z - 18), 6, 0.6)
	floorGear(f, Vector3.new(room.x - 25, 0, room.z + 18), 6, -0.6)
	for _, s in ipairs({ -1, 1 }) do
		bench(f, Vector3.new(room.x + s * 16, 0, room.z - room.d / 2 + 1.4), Vector3.new(0, 0, 1))
		lamp(f, Vector3.new(room.x + s * (room.w / 2 - 2.5), 0.8, room.z), true)
	end
end

function DECOR.pendulum(f, room)
	buildFloor(f, room, "parquet")
	-- A glass slot across the south of the floor, and under it, in the dark, the great pendulum swinging.
	local slotZ = room.z + 20
	part(f.decor, "SlotRim", Vector3.new(room.w - 10, 0.12, 9.2), CFrame.new(room.x, 0.07, slotZ), PAL.brass, M.Metal)
	part(f.decor, "Slot", Vector3.new(room.w - 11, 0.14, 8.2), CFrame.new(room.x, 0.08, slotZ), PAL.pit, M.Glass, { t = 0.35 })
	part(f.decor, "SlotGlow", Vector3.new(room.w - 12, 0.1, 7), CFrame.new(room.x, -16, slotZ), PAL.ember, M.Neon, { t = 0.6 })
	local pivot = CFrame.new(room.x, -1.2, slotZ)
	local pend = kit(f.decor, "Pendulum", pivot * CFrame.new(0, -kitSize("Pendulum").Y / 2, 0), 1, { spin = 0.9, swing = math.rad(32), axis = Vector3.zAxis })
	pend.WorldPivot = pivot
	for _, s in ipairs({ -1, 1 }) do
		lamp(f, Vector3.new(room.x + s * (room.w / 2 - 2.5), 0.8, room.z - 10), true)
		kit(f.decor, "Spring", CFrame.new(room.x + s * (room.w / 2 - 3), 2, room.z - room.d / 2 + 3), 1)
	end
end

function DECOR.workshop(f, room)
	buildFloor(f, room, "plate")
	-- Workbenches all round, spare gears and springs lying about.
	for _, s in ipairs({ -1, 1 }) do
		bench(f, Vector3.new(room.x + s * 18, 0, room.z - room.d / 2 + 1.4), Vector3.new(0, 0, 1))
		bench(f, Vector3.new(room.x + s * 18, 0, room.z + room.d / 2 - 1.4), Vector3.new(0, 0, -1))
		lamp(f, Vector3.new(room.x + s * 8, 0.8, room.z - room.d / 2 + 2), true)
	end
	for _ = 1, 8 do
		local p = Vector3.new(room.x + rng:NextNumber(-room.w / 2 + 4, room.w / 2 - 4), 0.2, room.z + (rng:NextNumber() < 0.5 and -1 or 1) * rng:NextNumber(room.d / 2 - 7, room.d / 2 - 4))
		gear(f.decor, p, rng:NextNumber(1, 2.2))
	end
	kit(f.decor, "Spring", CFrame.new(room.x + room.w / 2 - 3, 2, room.z + 6), 1)
	kit(f.decor, "Spring", CFrame.new(room.x - room.w / 2 + 3, 2, room.z - 6), 0.8)
end

function DECOR.armory(f, room)
	buildFloor(f, room, "plate")
	floorGear(f, Vector3.new(room.x, 0, room.z), 10, 0.4)
	bench(f, Vector3.new(room.x, 0, room.z - room.d / 2 + 1.4), Vector3.new(0, 0, 1))
	lamp(f, Vector3.new(room.x - 12, 0.8, room.z + 12), true)
	lamp(f, Vector3.new(room.x + 12, 0.8, room.z + 12))
end

function DECOR.escapement(f, room)
	buildFloor(f, room, "parquet")
	-- The great escapement wheel turning in the floor's middle (its hub is the room's fixed obstacle), the anchor
	-- rocking over it, and two smaller gears feeding it.
	local c = Vector3.new(room.x, 0, room.z)
	part(f.decor, "WheelWell", Vector3.new(0.06, 30, 30), CFrame.new(c + Vector3.new(0, 0.1, 0)) * UP, PAL.pit, M.Slate, { shape = CYL })
	part(f.decor, "WheelRing", Vector3.new(0.05, 31, 31), CFrame.new(c + Vector3.new(0, 0.09, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
	gear(f.decor, c + Vector3.new(0, 0.14, 0), 28, 0.35)
	part(f.solid, "Hub", Vector3.new(3, 8.6, 8.6), CFrame.new(c + Vector3.new(0, 1.5, 0)) * UP, PAL.brassDark, M.Metal, { solid = true, shape = CYL })
	part(f.decor, "HubCap", Vector3.new(0.6, 6, 6), CFrame.new(c + Vector3.new(0, 3.2, 0)) * UP, PAL.amber, M.Neon, { shape = CYL })
	local anchor = Instance.new("Model")
	anchor.Name = "Anchor"
	part(anchor, "AnchorArm", Vector3.new(22, 0.6, 1.2), CFrame.new(c + Vector3.new(0, 3.8, 0)), PAL.iron, M.Metal)
	for _, s in ipairs({ -1, 1 }) do
		part(anchor, "Pallet", Vector3.new(1.4, 0.6, 2.4), CFrame.new(c + Vector3.new(s * 11, 3.8, 0.8)), PAL.copper, M.Metal)
	end
	anchor.WorldPivot = CFrame.new(c + Vector3.new(0, 3.8, 0))
	anchor:SetAttribute("Spin", 1.6)
	anchor:SetAttribute("Swing", math.rad(9))
	anchor.Parent = f.decor
	floorGear(f, Vector3.new(room.x - 26, 0, room.z - 26), 8, -0.9)
	floorGear(f, Vector3.new(room.x + 26, 0, room.z + 26), 8, -0.9)
	for _, s in ipairs({ -1, 1 }) do
		lamp(f, Vector3.new(room.x + s * (room.w / 2 - 2.5), 0.8, room.z - 20), true)
		lamp(f, Vector3.new(room.x + s * (room.w / 2 - 2.5), 0.8, room.z + 20))
	end
end

function DECOR.chime(f, room)
	buildFloor(f, room, "plate")
	-- Bells along the north wall and chime tubes in the corners (the great clock in the middle is built each run, by
	-- the server's secrets).
	for k = -2, 2 do
		kit(f.decor, "Bell", CFrame.new(room.x + k * 8, kitSize("Bell").Y / 2 * (k % 2 == 0 and 1 or 0.8), room.z - room.d / 2 + 2.6), k % 2 == 0 and 1 or 0.8, { shadow = true })
	end
	for _, c in ipairs({ { -1, 1 }, { 1, 1 } }) do
		for t = 0, 3 do
			local p = Vector3.new(room.x + c[1] * (room.w / 2 - 3 - t * 1.1), 0, room.z + c[2] * (room.d / 2 - 3))
			local h = 6.4 - t * 0.9
			part(f.decor, "Chime", Vector3.new(h, 0.5, 0.5), CFrame.new(p + Vector3.new(0, h / 2, 0)) * UP, PAL.brass, M.Metal, { shape = CYL, shadow = true })
		end
	end
	lamp(f, Vector3.new(room.x - room.w / 2 + 2.5, 0.8, room.z), true)
	lamp(f, Vector3.new(room.x + room.w / 2 - 2.5, 0.8, room.z), true)
end

function DECOR.reliquary(f, room) -- the Winding Room
	buildFloor(f, room, "plate")
	-- The tower's great winding key, set in the floor, slowly turning, and springs round the walls.
	local c = Vector3.new(room.x, 0.15, room.z + 4)
	part(f.decor, "KeyWell", Vector3.new(0.06, 14, 14), CFrame.new(c - Vector3.new(0, 0.04, 0)) * UP, PAL.pit, M.Slate, { shape = CYL })
	kit(f.decor, "WindingKey", CFrame.new(c + Vector3.new(0, 0.5, 0)), 1.2, { spin = 0.3 })
	for _, s in ipairs({ -1, 1 }) do
		kit(f.decor, "Spring", CFrame.new(room.x + s * (room.w / 2 - 3), 2, room.z - room.d / 2 + 3), 1)
		lamp(f, Vector3.new(room.x + s * (room.w / 2 - 3), 0.8, room.z + room.d / 2 - 3), s < 0 and 12)
	end
end

function DECOR.clockface(f, room)
	buildFloor(f, room, "glass")
	-- The walk crosses the tower clock's own face: under the glass, the great dial, lit from behind, its hands
	-- turning (a minute a few seconds).
	-- (Sunk deep enough that its hands, as big as they are, stay under the glass.)
	local c = Vector3.new(room.x, -3.2, room.z)
	part(f.decor, "Backlight", Vector3.new(0.4, room.w + 2, room.w + 2), CFrame.new(c - Vector3.new(0, 1.6, 0)) * UP, PAL.amber, M.Neon, { shape = CYL, t = 0.8 })
	clockFace(f.decor, c, room.w - 2, 3, 40, 0.25)
	-- Outside the dial (the walk is longer than it's wide): dark plates.
	for _, s in ipairs({ -1, 1 }) do
		part(f.decor, "Underplate", Vector3.new(room.w + 2, 0.3, (room.d - room.w) / 2 + 2), CFrame.new(room.x, -2.6, room.z + s * (room.w / 2 + (room.d - room.w) / 4)), PAL.soot, M.Wood)
	end
	glow(f.decor, Vector3.new(room.x, 4, room.z), 0.01, C(255, 232, 196), 40, 1.1).Transparency = 1
end

function DECOR.crypt(f, room) -- The Great Mechanism (the boss room)
	buildFloor(f, room, "plate")
	-- Rings of gears turning round the arena, a huge clock face on the floor at the north end where the Automaton
	-- stands, and the four corners lit.
	local c = Vector3.new(room.x, 0, room.z)
	part(f.decor, "RingInlay", Vector3.new(0.05, 64, 64), CFrame.new(c + Vector3.new(0, 0.1, 0)) * UP, PAL.brass, M.Metal, { shape = CYL })
	for k = 0, 11 do
		local a = k * math.pi / 6
		floorGear(f, c + Vector3.new(math.sin(a) * 38, 0, -math.cos(a) * 38), k % 3 == 0 and 7 or 4.5, (k % 2 == 0 and 1 or -1) * 0.5)
	end
	clockFace(f.decor, c + Vector3.new(0, 0.12, -6), 26, 11, 55)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			lamp(f, Vector3.new(room.x + sx * (room.w / 2 - 3), 0.8, room.z + sz * (room.d / 2 - 3)), true)
		end
	end
end

function DECOR.vault(f, room) -- the Clockmaker's Vault
	buildFloor(f, room, "plate")
	-- The clockmaker's hoard: pocket watches and coins, a bench, a lamp.
	local n = room.z - room.d / 2
	for _ = 1, 30 do
		local a, r = rng:NextNumber(0, 6.3), rng:NextNumber(0, 4)
		local p = Vector3.new(room.x - 4 + math.cos(a) * r, 0.2 + (4 - r) * 0.12, n + 7 + math.sin(a) * r * 0.6)
		part(f.decor, "Coin", Vector3.new(0.12, 0.8, 0.8), CFrame.new(p) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), math.rad(90) + rng:NextNumber(-0.5, 0.5)), PAL.brass, M.Metal, { shape = CYL })
	end
	for _ = 1, 6 do
		local p = Vector3.new(room.x + rng:NextNumber(2, 8), 0.3, room.z + rng:NextNumber(-6, 6))
		clockFace(f.decor, p, 1.2, rng:NextInteger(1, 12), rng:NextInteger(0, 59))
	end
	bench(f, Vector3.new(room.x, 0, n + 1.4), Vector3.new(0, 0, 1))
	lamp(f, Vector3.new(room.x + 8, 0.8, room.z + 8), 18)
end

-- The hidden passage: a short wood-walled walk from the gap in the room's wall to the secret room's side.
local function passage(f, room, side, secret)
	local from, dir = Shared.doorSpot(room, side)
	local to = Shared.doorSpot(secret, side == "E" and "W" or side == "W" and "E" or side == "N" and "S" or "N")
	local mid = (from + to) / 2
	local len = (to - from).Magnitude
	local alongX = math.abs(dir.X) > 0.5
	local half = Shared.SECRET_GAP / 2
	local function sz(l, w, h) return alongX and Vector3.new(l, h, w) or Vector3.new(w, h, l) end
	part(f.floors, "Passage", sz(len, half * 2 + 2, 1), CFrame.new(mid.X, -0.5, mid.Z), PAL.soot, M.Wood, { solid = true })
	part(f.floors, "PassageWalk", sz(len, half * 2 - 0.4, 0.1), CFrame.new(mid.X, 0.05, mid.Z), PAL.wood, M.WoodPlanks)
	for _, s in ipairs({ -1, 1 }) do
		local off = alongX and Vector3.new(0, 0, s * (half + 1)) or Vector3.new(s * (half + 1), 0, 0)
		local wl = len - 4
		part(f.solid, "Wall", sz(wl, 2, WALL_H), CFrame.new(mid + off + Vector3.new(0, WALL_H / 2, 0)), PAL.woodDark, M.WoodPlanks, { solid = true })
		part(f.decor, "Cap", sz(wl + 0.3, 2.6, 0.5), CFrame.new(mid + off + Vector3.new(0, WALL_H + 0.25, 0)), PAL.brass, M.Metal)
	end
end

-- Corridors between the rooms: plank walks on a wooden trestle over the pit, panelled walls, lamps along the way.
local function corridor(f, c)
	local a, b = Shared.ROOM_BY_ID[c[1]], Shared.ROOM_BY_ID[c[3]]
	local pa, da = Shared.doorSpot(a, c[2])
	local pb = Shared.doorSpot(b, c[4])
	local mid, len = (pa + pb) / 2, (pb - pa).Magnitude
	local alongX = math.abs(da.X) > 0.5
	local function sz(l, w, h) return alongX and Vector3.new(l, h, w) or Vector3.new(w, h, l) end
	local function at(o, y) return mid + (alongX and Vector3.new(o, y, 0) or Vector3.new(0, y, o)) end
	part(f.floors, "Corridor", sz(len, 14, 1), CFrame.new(mid.X, -0.5, mid.Z), PAL.soot, M.Wood, { solid = true })
	-- Planks laid across the walk.
	local n = math.floor(len / 1.6)
	for k = 0, n - 1 do
		local o = -len / 2 + (k + 0.5) * len / n
		part(f.floors, "Plank", sz(len / n - 0.12, 7.6, 0.1), CFrame.new(at(o, 0.05)), PAL.wood:Lerp(PAL.woodDark, rng:NextNumber(0, 0.6)), M.WoodPlanks)
	end
	part(f.decor, "Trestle", sz(len, 4, 2.4), CFrame.new(mid.X, -2.2, mid.Z), PAL.woodDark, M.Wood)
	local wl = len - 4
	for _, s in ipairs({ -1, 1 }) do
		local off = alongX and Vector3.new(0, 0, s * 7) or Vector3.new(s * 7, 0, 0)
		part(f.solid, "Wall", sz(wl, 2, WALL_H), CFrame.new(mid + off + Vector3.new(0, WALL_H / 2, 0)), PAL.woodDark, M.WoodPlanks, { solid = true })
		part(f.decor, "WallBase", sz(wl, 2.3, 1.4), CFrame.new(mid + off + Vector3.new(0, 0.7, 0)), PAL.brassDark, M.Metal)
		part(f.decor, "Cap", sz(wl + 0.3, 2.6, 0.5), CFrame.new(mid + off + Vector3.new(0, WALL_H + 0.25, 0)), PAL.brass, M.Metal)
	end
	lamp(f, at(0, 0.8) + (alongX and Vector3.new(0, 0, 5) or Vector3.new(5, 0, 0)), 16)
end

-- The pit under it all: big gears turning slowly at many depths, over a dark floor far below.
local function pit(parent)
	local x0 = Shared.FLOORS[FLOOR].x
	for _ = 1, 60 do
		local p = Vector3.new(x0 + rng:NextNumber(-260, 260), rng:NextNumber(-55, -10), rng:NextNumber(-600, 70))
		gear(parent, p, rng:NextNumber(14, 60), (rng:NextNumber() < 0.5 and -1 or 1) * rng:NextNumber(0.05, 0.25))
	end
	part(parent, "Depths", Vector3.new(700, 1, 800), CFrame.new(x0, -80, -265), PAL.pit, M.Slate)
end

-- Builds it all.
function B.build()
	Shared = loadstring(game:GetService("ReplicatedStorage").GShared.Source)()
	-- Out with the old floor 4 (a previous build).
	for _, g in ipairs({ D.Floors, D.Solid, D.Decor }) do
		for _, c in ipairs(g:GetChildren()) do
			if c:IsA("Folder") and c.Name:match("4$") then c:Destroy() end
		end
	end
	for _, door in ipairs(D.Solid.Doors:GetChildren()) do
		if door.Name:match("4_%a$") then door:Destroy() end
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
			buildWalls(f, room, sides)
			local decor = DECOR[room.base]
			if decor then decor(f, room) else buildFloor(f, room, "parquet") end
			local cool = room.base == "clockface"
			ambience(f, room, cool and C(255, 225, 170) or C(255, 196, 130), math.min(60, math.max(room.w, room.d) * 0.62 + 6))
			made += #f.floors:GetDescendants() + #f.solid:GetDescendants() + #f.decor:GetDescendants()
			task.wait()
		end
	end
	local cf = { floors = folder(D.Floors, "Corridors4"), solid = folder(D.Solid, "Corridors4"), decor = folder(D.Decor, "Corridors4") }
	for _, c in ipairs(Shared.CORRIDORS) do
		if Shared.ROOM_BY_ID[c[1]].floor == FLOOR then corridor(cf, c) end
	end
	for _, s in ipairs(Shared.SECRETS) do
		if Shared.ROOM_BY_ID[s.room].floor == FLOOR then passage(cf, Shared.ROOM_BY_ID[s.room], s.side, Shared.ROOM_BY_ID[s.to]) end
	end
	pit(folder(D.Decor, "Pit4"))
	local lights = 0
	for _, d in ipairs(D:GetDescendants()) do
		if d:IsA("Light") and d.Parent:IsA("BasePart") and Shared.floorAt(d.Parent.Position) == FLOOR then lights += 1 end
	end
	return made, lights
end

return B
