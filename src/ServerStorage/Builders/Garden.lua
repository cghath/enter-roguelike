-- Builds floor 5, the Dawnlit Garden, into Workspace.Dungeon from GShared's room list (rooms on floor 5): the roof of
-- the spire, open to the first daylight in the game. Terraces of pale stone walled by clipped hedges with white and
-- rose blooms on top, set in a lawn that runs between the rooms, with flowering trees and bushes out on it.
-- Each piece is plain parts unless ServerStorage.GardenKit holds the Blender room piece made for it (a MeshPart named
-- Kit_<piece>, anywhere inside, as art/blender/garden_kit.py names them): then that piece is laid over it instead,
-- stretched to fit, and any solid part under it is kept but made invisible, so what stops players and bullets is the
-- same either way. The walls are the hedge blocks (the Glasshouse's, the glasshouse panels), the hedge arches over the
-- doorways a flattened hedge block, the corner columns and the Crown's pillars the hedge pillar, the flags the
-- flagstone, the bushes the rose bush, the Long Pergola's posts its arches and beams; the corridors get lantern posts
-- and the Crown's roots tangles. (Not the balustrade, yet: a low stone rail in a room would look like cover that shots
-- fly through, and the walls must stay as tall as what they stop.) The things worth stopping for (Shared.LORE and
-- the plan's part 6: the sundial, the topiaries, the slate, the specimen cases, the tool wall, the fountain, the desk
-- and journal, the seed drawers) swap in the same way: each is the Blender prop when ServerStorage.GardenKit holds it (a
-- MeshPart named Prop_<piece> or <piece>, anywhere inside, as garden_props.py names them), and plain parts when not.
-- The Long Pergola's mosaics are the uploaded pictures when GardenKit holds a Decal named mosaic_<picture> (skull,
-- bell, moon, clock, tree). Words the models don't carry (the top step's, the tool wall's chalk, the Seed Vault's)
-- are drawn here as text, from Shared.LORE.
-- The daylight itself is set on each player's screen while their camera is over this floor (GClient's
-- lob.setLighting, from the floor's daylight in Shared.FLOORS), so in Edit mode the garden looks as dark as the rest.
-- It also makes ServerStorage.PillarTemplate5, the clipped hedge each run's cover is cut from, unless one that wasn't
-- made here (a Blender one, with the kit's hedge pillar) is already there; its own stand-in stays plain parts.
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
-- A Model to hold one stand-in's parts, so it reads as one thing in the Explorer.
local function group(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- The Blender props (see the top): each one's real size in studs (the exports come in ten times too big), as
-- docs/FLOOR5-ART-NOTES.md lists them.
local KIT = game:GetService("ServerStorage"):FindFirstChild("GardenKit")
local PROP_SIZE = {
	Fountain = Vector3.new(9, 8.89, 9), Sundial = Vector3.new(12, 1.4, 12), TopiaryKeeper = Vector3.new(3.23, 5.62, 3.3),
	TopiaryBell = Vector3.new(3.22, 5.54, 3.22), TopiaryEclipse = Vector3.new(4.23, 6.41, 3.2), TopiaryAutomaton = Vector3.new(3.2, 5.25, 3.2),
	TopiaryClimber = Vector3.new(4.61, 5.36, 4.15), SlatePost = Vector3.new(2.16, 3.92, 1.04), DeskJournal = Vector3.new(3, 3.38, 1.64),
	SpecimenCase = Vector3.new(1.4, 2.31, 1.45), ToolWall = Vector3.new(6, 4, 0.5), SeedDrawers = Vector3.new(3.2, 3.12, 1.68),
}
-- The Blender prop called name, scale times its real size, standing on the ground at cf with its front toward cf's -Z;
-- nil (and nothing made) if GardenKit doesn't hold it.
local function kitProp(parent, name, cf, scale)
	local src = KIT and (KIT:FindFirstChild("Prop_" .. name, true) or KIT:FindFirstChild(name, true))
	if not (src and src:IsA("BasePart")) then return nil end
	local p = src:Clone()
	p.Name = name
	p.Size = PROP_SIZE[name] * (scale or 1)
	p.CFrame = cf * CFrame.new(0, p.Size.Y / 2, 0)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, true
	p.Parent = parent
	return p
end

-- The Blender room pieces (garden_kit.py: a MeshPart named Kit_<piece>, anywhere inside GardenKit), laid over the
-- plain parts they stand in for. A solid stand-in (a wall, a post, a pillar) stays where it is, only unseen, so it
-- stops players and bullets exactly as before. Each piece's own size is read from the mesh, and it's stretched to
-- the span it covers.
local HEDGE_STRETCH = 2 -- (a hedge block is stretched up to this many times its own length: fewer parts per wall)
local FLAGSTONES = false -- (true: each floor flag becomes the kit's Flagstone. Off for now: 744 of them at 664 triangles
-- each is about 490,000 triangles on the floor, and floor 5's frame rate on a phone hasn't been measured yet.)
local HEDGES = { "HedgeBlockL", "HedgeBlockM", "HedgeBlockS" }
-- The size of the kit's piece called name, or nil if GardenKit doesn't hold it.
local function kitSize(name)
	local src = KIT and KIT:FindFirstChild("Kit_" .. name, true)
	if not (src and src:IsA("BasePart")) then return nil end
	return src.Size
end
-- The kit's piece called name, size studs, its middle at cf; nil (and nothing made) if GardenKit doesn't hold it.
local function kitPiece(parent, name, size, cf, shadow)
	local src = KIT and KIT:FindFirstChild("Kit_" .. name, true)
	if not (src and src:IsA("BasePart")) then return nil end
	local p = src:Clone()
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, shadow ~= false
	-- (A glass panel is a thin sheet with one face. On the wall nearest the camera you'd look at its back and see
	-- nothing, with a solid wall still there, so it's drawn from both sides.)
	if name == "GlasshousePanel" and p:IsA("MeshPart") then p.DoubleSided = true end
	p.Parent = parent
	return p
end
-- A solid stand-in a kit piece now covers: it still stops players and bullets, unseen.
local function hide(p)
	p.Transparency, p.CastShadow = 1, false
end
-- Kit pieces laid end to end along a run len long, its middle at c, along dir: the first of names the kit holds that
-- isn't much longer than the run, each stretched up to stretch times its own length, h high and t thick (its own
-- thickness if t is nil). With face, each piece's front turns that way, and the run stands just behind c (c is then
-- on the face it stands against). False (and nothing made) if the kit holds none of them.
local function kitRun(parent, names, stretch, c, dir, len, h, t, face)
	local name, size
	for _, piece in ipairs(names) do
		local s = kitSize(piece)
		if s then
			name, size = piece, s
			if len >= s.X * 0.75 then break end
		end
	end
	if not size then return false end
	t = t or size.Z
	if face then
		dir = face:Cross(Vector3.yAxis) -- (so the piece's -Z, its front, turns to face)
		c -= face * (t / 2)
	end
	local n = math.max(1, math.floor(len / (size.X * stretch) + 0.5))
	local lap = n > 1 and 0.2 or 0 -- (neighbours overlap a little, so no seam shows; the run's ends stay where they are)
	local each = (len + lap * (n - 1)) / n
	for k = 0, n - 1 do
		kitPiece(parent, name, Vector3.new(each, h, t), CFrame.fromMatrix(c + dir * (-len / 2 + each / 2 + k * (each - lap)), dir, Vector3.yAxis))
	end
	return true
end

-- Turns a thin part (X across, Y up its words, a hair thick in Z) to lie flat with its Front face to the sky: words on
-- that face then read left to right (east) for the camera, which looks down from the south, their tops to the north
-- (-Z). (A Top face's SurfaceGui lies across the other way: its words ran north to south on screen.)
local FLAT = CFrame.fromMatrix(Vector3.zero, Vector3.new(-1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(0, -1, 0))
-- Words laid in the floor, read from the camera above (the first line northmost): lines in a patch w by d, its middle
-- at pos.
local function floorWords(parent, pos, w, d, lines, color, font)
	local plate = part(parent, "Words", Vector3.new(w, d, 0.05), CFrame.new(pos) * FLAT, color, M.SmoothPlastic, { t = 1 })
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 30
	g.LightInfluence = 0.4
	g.Parent = plate
	for i, line in ipairs(lines) do
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(0, (i - 1) / #lines)
		t.Size = UDim2.fromScale(1, 1 / #lines)
		t.Text = line
		t.Font = font or Enum.Font.GothamBlack
		t.TextScaled = true
		t.TextColor3 = color
		t.Parent = g
	end
	return plate
end
-- Words round a circle of radius r at c, as on a coin: the first half over the top (north), reading left to right,
-- the rest under the bottom, upright too. Each letter is spaced studs along the circle and size studs tall.
local function ringWords(parent, c, r, words, spacing, size, color)
	local cut, best = #words, math.huge
	for i = 1, #words do
		if string.sub(words, i, i) == " " and math.abs(i - #words / 2) < best then cut, best = i, math.abs(i - #words / 2) end
	end
	for half, line in ipairs({ string.sub(words, 1, cut - 1), string.sub(words, cut + 1) }) do
		local step = spacing / r
		for i = 1, #line do
			local ch = string.sub(line, i, i)
			if ch == " " then continue end
			local o = (i - (#line + 1) / 2) * step
			-- (Over the top, angles run west to east; under the bottom, east to west, so both read left to right.)
			local a = half == 1 and o or math.pi - o
			local at = c + Vector3.new(math.sin(a) * r, 0, -math.cos(a) * r)
			local turn = half == 1 and -a or math.pi - a -- (each letter's top outward over the top, inward under the bottom)
			local glyph = part(parent, "Letter", Vector3.new(spacing, size, 0.05), CFrame.new(at) * CFrame.Angles(0, turn, 0) * FLAT, color, M.SmoothPlastic, { t = 1 })
			local g = Instance.new("SurfaceGui")
			g.Face = Enum.NormalId.Front
			g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			g.PixelsPerStud = 40
			g.LightInfluence = 0.4
			g.Parent = glyph
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 1)
			t.Text = ch
			t.Font = Enum.Font.Garamond
			t.TextScaled = true
			t.TextColor3 = color
			t.Parent = g
		end
	end
end

-- Little things -----------------------------------------------------------------------------------------
-- A rose or a white bloom.
local function bloom(parent, pos, size)
	part(parent, "Bloom", Vector3.one * size, CFrame.new(pos), BLOOMS[rng:NextInteger(1, #BLOOMS)], M.SmoothPlastic, { shape = BALL })
end
-- A clipped bush (a ball of hedge) with a few blooms on top: the kit's rose bush, size across, when it's there.
local function bush(parent, pos, size)
	local rose = kitSize("RoseBush")
	if rose then
		local s = rose * (size / rose.X)
		kitPiece(parent, "RoseBush", s, CFrame.new(pos + Vector3.new(0, s.Y / 2, 0)) * CFrame.Angles(0, (pos.X * 0.37 + pos.Z * 0.61) % (math.pi * 2), 0))
		-- (The same draws as the plain bush below, so everything placed after it lands where it always did.)
		rng:NextNumber(0, 0.6)
		for _ = 1, 3 do
			rng:NextNumber(0, math.pi * 2)
			rng:NextInteger(1, #BLOOMS)
		end
		return
	end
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
				local tint = rng:NextNumber(0, 0.5)
				-- (Every other one turned half round, so the kit's flagstones don't repeat in rows.)
				if not (FLAGSTONES and kitPiece(f.floors, "Flagstone", Vector3.new(tw - 0.2, 0.1, td - 0.2), CFrame.new(x, 0.05, z) * CFrame.Angles(0, math.pi * ((i + j) % 2), 0), false)) then
					part(f.floors, "Flag", Vector3.new(tw - 0.2, 0.1, td - 0.2), CFrame.new(x, 0.05, z), PAL.stone:Lerp(PAL.stoneDark, tint), M.Limestone)
				end
			end
		end
	end
end

-- Walls ----------------------------------------------------------------------------------------
-- A clipped hedge, its top a lighter green dotted with blooms (seen from above), on a pale stone kerb: the kit's hedge
-- blocks when it holds them. With inward (the way into a room), the kit's glasshouse panels instead, set against the
-- wall's room side, without blooms.
local function hedge(f, size, cf, axisLen, inward)
	local wall = part(f.solid, "Wall", size, cf, PAL.hedge, M.Grass, { solid = true })
	local top = cf.Position + Vector3.new(0, size.Y / 2, 0)
	local thin = size.X < size.Z and "x" or "z"
	local foot = Vector3.new(cf.Position.X, 0, cf.Position.Z)
	local dir = thin == "x" and Vector3.zAxis or Vector3.xAxis
	local depth = math.min(size.X, size.Z)
	local glass = inward ~= nil and kitRun(f.decor, { "GlasshousePanel" }, 1, foot + Vector3.new(0, size.Y / 2, 0) + inward * (depth / 2), dir, axisLen, size.Y, nil, inward)
	local meshed = glass or kitRun(f.decor, HEDGES, HEDGE_STRETCH, foot + Vector3.new(0, (size.Y + 0.3) / 2, 0), dir, axisLen, size.Y + 0.3, depth + 0.3)
	if meshed then
		hide(wall)
	else
		part(f.decor, "HedgeTop", Vector3.new(size.X + 0.2, 0.6, size.Z + 0.2), CFrame.new(top + Vector3.new(0, 0.1, 0)), PAL.hedgeLight, M.Grass)
	end
	part(f.decor, "Kerb", Vector3.new(size.X + 0.6, 0.8, size.Z + 0.6), CFrame.new(cf.Position.X, 0.4, cf.Position.Z), PAL.stone, M.Limestone)
	for k = 1, math.floor(axisLen / 3.5) do
		if rng:NextNumber() < 0.6 then
			local o = -axisLen / 2 + axisLen * (k - 0.5) / math.floor(axisLen / 3.5)
			local across = rng:NextNumber(-0.6, 0.6)
			local off = thin == "x" and Vector3.new(across, 0, o) or Vector3.new(o, 0, across)
			local s = rng:NextNumber(0.7, 1.1)
			if glass then
				rng:NextInteger(1, #BLOOMS) -- (the draw bloom makes, so what comes after lands where it always did)
			else
				-- (Sunk a little into the kit's hedge top, which is lumpier and lower than the plain one.)
				bloom(f.decor, top + off + Vector3.new(0, meshed and 0.2 or 0.5, 0), s)
			end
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
		local c, axis, len, inward = sideInfo(room, side)
		local function sz(l, h, t) return axis == "x" and Vector3.new(l, h, t) or Vector3.new(t, h, l) end
		local gap = doors[side] and Shared.DOOR_WIDTH or secretSides[side] and Shared.SECRET_GAP or nil
		local function seg(from, to)
			local L = to - from
			if L <= 0.05 then return end
			-- (The Glasshouse's walls are the kit's glass panels, when it holds them: hedges everywhere else.)
			hedge(f, sz(L, WALL_H, 2), CFrame.new(along(axis, c, (from + to) / 2, WALL_H / 2)), L, room.base == "glasshouse" and inward or nil)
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
				-- The arch over the doorway: a beam of hedge thick with roses (one of the kit's hedge blocks, flattened).
				local arch = along(axis, c, 0, 10.4)
				if not kitRun(f.decor, HEDGES, math.huge, arch, axis == "x" and Vector3.xAxis or Vector3.zAxis, gap + 4, 1.2, 2.2) then
					part(f.decor, "Arch", sz(gap + 4, 1.2, 2.2), CFrame.new(arch), PAL.hedgeLight, M.Grass)
				end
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
			local post = part(f.solid, "Post", Vector3.new(3.4, 10, 3.4), CFrame.new(p + Vector3.new(0, 5, 0)), PAL.hedgeDark, M.Grass, { solid = true })
			-- (The kit's hedge pillar, drawn up to the column's height with its crown where the ball was.)
			if kitPiece(f.decor, "HedgePillar", Vector3.new(3.8, 12.4, 3.8), CFrame.new(p + Vector3.new(0, 6.2, 0))) then
				hide(post)
			else
				part(f.decor, "Topiary", Vector3.one * 3.8, CFrame.new(p + Vector3.new(0, 11.4, 0)), PAL.hedge, M.Grass, { shape = BALL })
			end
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
	-- The top step of the stairs, across the north doorway, words cut into it (Shared.LORE's laststep: read up close
	-- by its prompt, from the server).
	part(f.decor, "TopStep", Vector3.new(14, 0.16, 3), CFrame.new(room.x, 0.12, room.z - room.d / 2 + 1.6), PAL.stone, M.Marble)
	local step = Shared.LORE_BY_ID.laststep
	floorWords(f.decor, Vector3.new(room.x + step.at.X, 0.22, room.z + step.at.Z), step.w, step.d, step.lines, C(120, 112, 96), Enum.Font.Garamond)
	wallBeds(f, room, "S", 2) -- (the merchant's stall goes by the east wall, the Gun Rack by the west)
end

function DECOR.terrace(f, room) -- the Rose Terrace
	buildFloor(f, room, "flags")
	-- The sundial in the floor: a bronze dial ringed in stone, its shadow pointing north toward the Crown, and round it
	-- its words (Shared.LORE's sundial) big enough to read from above. (The Blender dial carries its own words.)
	local dial = Shared.LORE_BY_ID.sundial
	local c = Vector3.new(room.x + dial.at.X, 0, room.z + dial.at.Z)
	if not kitProp(f.decor, "Sundial", CFrame.new(c + Vector3.new(0, 0.06, 0))) then
		part(f.decor, "DialRim", Vector3.new(0.05, dial.r * 2 + 2.4, dial.r * 2 + 2.4), CFrame.new(c + Vector3.new(0, 0.105, 0)) * UP, PAL.stone, M.Limestone, { shape = CYL })
		part(f.decor, "DialRing", Vector3.new(0.06, 13, 13), CFrame.new(c + Vector3.new(0, 0.11, 0)) * UP, PAL.stoneDark, M.Limestone, { shape = CYL })
		part(f.decor, "Dial", Vector3.new(0.07, 11.4, 11.4), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, PAL.bronze, M.Metal, { shape = CYL })
		part(f.decor, "DialShadow", Vector3.new(0.5, 0.05, 5), CFrame.new(c + Vector3.new(0, 0.16, -2.5)), C(70, 62, 48), M.SmoothPlastic)
		for k = 0, 11 do
			local a = k * math.pi / 6
			part(f.decor, "DialMark", Vector3.new(0.3, 0.05, 1), CFrame.new(c + Vector3.new(math.sin(a) * 5, 0.16, -math.cos(a) * 5)) * CFrame.Angles(0, -a, 0), C(90, 80, 60), M.SmoothPlastic)
		end
		ringWords(f.decor, c + Vector3.new(0, 0.14, 0), dial.r, dial.ring, 1.3, 1.6, C(110, 92, 58))
	end
	corners(f, room, 3)
end

function DECOR.topiary(f, room) -- the Topiary Walk
	buildFloor(f, room, "lawn")
	-- The four bosses beaten on the way up, clipped in hedge in the corners, in the order they were met (from the
	-- north-west): the Crypt Keeper, the Great Bell, the Eclipse and the Grand Automaton, each on a stone kerb.
	local shapes = { "TopiaryKeeper", "TopiaryBell", "TopiaryEclipse", "TopiaryAutomaton" }
	for i, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local p = Vector3.new(room.x + c[1] * (room.w / 2 - 3.4), 0, room.z + c[2] * (room.d / 2 - 3.4))
		local cf = CFrame.lookAt(p, Vector3.new(room.x, 0, room.z)) -- (each turned to face the middle of the walk)
		if not kitProp(f.decor, shapes[i], cf) then
			local m = group(f.decor, shapes[i])
			part(m, "Kerb", Vector3.new(3.8, 0.6, 3.8), CFrame.new(p + Vector3.new(0, 0.3, 0)), PAL.stone, M.Limestone, { shadow = true })
			local function clip(name, size, at, shape, light)
				part(m, name, size, cf * CFrame.new(at), light and PAL.hedgeLight or PAL.hedge, M.Grass, { shape = shape, shadow = true })
			end
			if i == 1 then -- the Crypt Keeper: a hooded figure, its arms out
				part(m, "Robe", Vector3.new(3.6, 2.6, 2.6), CFrame.new(p + Vector3.new(0, 2.4, 0)) * UP, PAL.hedge, M.Grass, { shape = CYL, shadow = true })
				clip("Hood", Vector3.one * 2, Vector3.new(0, 4.7, 0), BALL, true)
				for _, s in ipairs({ -1, 1 }) do clip("Arm", Vector3.new(0.8, 0.8, 1.8), Vector3.new(s * 1.4, 3.4, -0.8), nil, true) end
			elseif i == 2 then -- the Great Bell: a bell, its lip flared
				part(m, "Lip", Vector3.new(0.7, 3.4, 3.4), CFrame.new(p + Vector3.new(0, 0.95, 0)) * UP, PAL.hedgeLight, M.Grass, { shape = CYL, shadow = true })
				part(m, "Body", Vector3.new(2.4, 2.6, 2.6), CFrame.new(p + Vector3.new(0, 2.5, 0)) * UP, PAL.hedge, M.Grass, { shape = CYL, shadow = true })
				clip("Crown", Vector3.one * 2.6, Vector3.new(0, 3.8, 0), BALL)
				clip("Hanger", Vector3.one * 0.9, Vector3.new(0, 5.3, 0), BALL, true)
			elseif i == 3 then -- the Eclipse: a sun standing on edge, a dark moon across it
				clip("Stalk", Vector3.new(0.8, 1.6, 0.8), Vector3.new(0, 1.4, 0))
				part(m, "Sun", Vector3.new(0.9, 3.8, 3.8), cf * CFrame.new(0, 4.1, 0) * CFrame.Angles(0, math.rad(90), 0), PAL.hedgeLight, M.Grass, { shape = CYL, shadow = true })
				part(m, "Moon", Vector3.new(1.1, 2.8, 2.8), cf * CFrame.new(0.7, 4.3, 0) * CFrame.Angles(0, math.rad(90), 0), PAL.hedgeDark, M.Grass, { shape = CYL })
			else -- the Grand Automaton: a square-shouldered machine
				clip("Body", Vector3.new(2.6, 2.6, 2), Vector3.new(0, 2.1, 0))
				clip("Head", Vector3.new(1.6, 1.4, 1.5), Vector3.new(0, 4.2, 0), nil, true)
				for _, s in ipairs({ -1, 1 }) do clip("Arm", Vector3.new(0.7, 2.2, 0.7), Vector3.new(s * 1.75, 2.1, 0), nil, true) end
			end
		end
	end
	-- The gardener's slate on its post, by the way in from the Rose Terrace (Shared.LORE's slate: read by its prompt).
	local slate = Shared.LORE_BY_ID.slate
	local sp = Vector3.new(room.x + slate.at.X, 0, room.z + slate.at.Z)
	local face = CFrame.new(sp) * CFrame.Angles(0, math.rad(90), 0) -- (facing west, into the walk)
	if not kitProp(f.decor, "SlatePost", face) then
		local m = group(f.decor, "SlatePost")
		part(m, "Post", Vector3.new(0.4, 2.8, 0.4), CFrame.new(sp + Vector3.new(0, 1.4, 0)), PAL.woodDark, M.Wood, { shadow = true })
		-- (Leant back, so it can be seen from above.)
		local board = face * CFrame.new(0, 3, 0) * CFrame.Angles(math.rad(-55), 0, 0)
		part(m, "Frame", Vector3.new(2.2, 1.5, 0.14), board, PAL.wood, M.Wood, { shadow = true })
		part(m, "Slate", Vector3.new(1.9, 1.2, 0.16), board, C(52, 56, 60), M.Slate)
		for k = 0, 2 do
			part(m, "Chalk", Vector3.new(1.4 - k * 0.3, 0.08, 0.18), board * CFrame.new(-0.1 + k * 0.1, 0.35 - k * 0.32, 0), C(230, 230, 222), M.SmoothPlastic)
		end
	end
	wallBeds(f, room, "S", 3)
end

function DECOR.glasshouse(f, room) -- the Glasshouse
	buildFloor(f, room, "flags")
	-- Six glass cases along the south wall, each with a pale flower and a faint soul-light inside and a brass label
	-- on its front (Shared.LORE's labels: read in turn by the prompt in front of the middle pair). The last stands empty.
	local z = room.z + room.d / 2 - 2.2
	for k = 1, 6 do
		local x = room.x + (k - 3.5) * 10
		local empty = k == 6
		part(f.decor, "CaseBase", Vector3.new(4, 1, 2.4), CFrame.new(x, 0.5, z), PAL.woodDark, M.Wood, { shadow = true })
		part(f.decor, "Label", Vector3.new(1.4, 0.5, 0.1), CFrame.new(x, 0.6, z - 1.22), PAL.bronze:Lerp(C(255, 220, 140), 0.3), M.Metal)
		if empty or not kitProp(f.decor, "SpecimenCase", CFrame.new(x, 1, z) * CFrame.Angles(0, math.pi, 0), 1.5) then
			part(f.decor, "Case", Vector3.new(3.8, 2.6, 2.2), CFrame.new(x, 2.3, z), PAL.glass, M.Glass, { t = 0.6 })
			if not empty then
				part(f.decor, "Stem", Vector3.new(0.15, 1.4, 0.15), CFrame.new(x, 1.7, z), PAL.hedge, M.SmoothPlastic)
				part(f.decor, "Flower", Vector3.one * 0.8, CFrame.new(x, 2.5, z), PAL.white, M.SmoothPlastic, { shape = BALL })
				part(f.decor, "SoulLight", Vector3.one * 0.35, CFrame.new(x, 2.5, z), PAL.soul, M.Neon, { shape = BALL })
			end
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		planter(f.decor, Vector3.new(room.x + s * (room.w / 2 - 3), 0, room.z - room.d / 2 + 3))
	end
end

function DECOR.armory(f, room) -- the Potting Shed
	buildFloor(f, room, "planks")
	-- A tool wall on the north side, each tool hung in its chalk outline, and one huge outline empty: the shears. Chalk
	-- words on the floor beneath it (Shared.LORE's toolwall). Pots in the corners.
	local n = room.z - room.d / 2
	if not kitProp(f.decor, "ToolWall", CFrame.new(room.x, 1.2, n + 0.6) * CFrame.Angles(0, math.pi, 0), 1.6) then
		local chalk = C(236, 234, 226)
		part(f.decor, "ToolBoard", Vector3.new(16, 4.4, 0.4), CFrame.new(room.x, 3.4, n + 0.3), PAL.woodDark, M.Wood)
		local face = n + 0.52
		for k = 1, 3 do
			local x = room.x - 7.6 + k * 2.6
			part(f.decor, "Outline", Vector3.new(1.6, 4, 0.04), CFrame.new(x, 3.6, face), chalk, M.SmoothPlastic, { t = 0.55 })
			part(f.decor, "Handle", Vector3.new(0.3, 3, 0.3), CFrame.new(x, 3.4, n + 0.7), PAL.wood, M.Wood)
			part(f.decor, "ToolHead", Vector3.new(1.2, 0.5, 0.3), CFrame.new(x, 4.8, n + 0.7), C(120, 120, 126), M.Metal)
		end
		-- The empty one: two long crossed blades and their two handle loops, drawn in chalk, nothing hanging there.
		local sx = room.x + 3.6
		for _, s in ipairs({ -1, 1 }) do
			part(f.decor, "ShearsOutline", Vector3.new(0.14, 3.8, 0.04), CFrame.new(sx, 3.9, face) * CFrame.Angles(0, 0, math.rad(s * 22)), chalk, M.SmoothPlastic)
			-- (A disc flat on the board: a cylinder turned to face the room.)
			part(f.decor, "ShearsLoop", Vector3.new(0.04, 1.1, 1.1), CFrame.new(sx + s * 1.1, 1.9, face) * CFrame.Angles(0, math.rad(90), 0), chalk, M.SmoothPlastic, { shape = CYL, t = 0.35 })
		end
	end
	local words = Shared.LORE_BY_ID.toolwall
	floorWords(f.decor, Vector3.new(room.x + words.at.X, 0.13, room.z + words.at.Z), words.w, words.d, words.lines, C(236, 234, 226), Enum.Font.PermanentMarker)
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
	-- (The basin stands taller than a bullet flies, so shots stop at it, as at any pillar. With the Blender fountain in,
	-- it's still what stops them, unseen inside it.)
	local basin = part(f.solid, "Basin", Vector3.new(3.6, 9, 9), CFrame.new(c + Vector3.new(0, 1.8, 0)) * UP, PAL.stone, M.Limestone, { solid = true, shape = CYL })
	if kitProp(f.decor, "Fountain", CFrame.new(c)) then
		basin.Transparency, basin.CastShadow = 1, false
		corners(f, room, 3)
		return
	end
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
	-- Veiled statues along the north wall, each bowed toward the north, toward the Crown, its hands at its face; and one
	-- apart, by the west wall, that faces that wall instead: the hedge behind it is split by brambles (the secret's
	-- cracked wall, see Shared.SECRETS).
	local function statue(pos, facing)
		local cf = CFrame.lookAt(pos, pos + facing)
		part(f.decor, "Plinth", Vector3.new(2.6, 0.8, 2.6), CFrame.new(pos + Vector3.new(0, 0.4, 0)), PAL.stoneDark, M.Limestone, { shadow = true })
		part(f.decor, "Robe", Vector3.new(3.6, 1.8, 1.8), CFrame.new(pos + Vector3.new(0, 2.6, 0)) * UP, C(214, 212, 204), M.Marble, { shape = CYL, shadow = true })
		part(f.decor, "Veil", Vector3.one * 1.5, cf * CFrame.new(0, 4.8, -0.25), C(232, 230, 224), M.Marble, { shape = BALL, shadow = true })
		part(f.decor, "Hands", Vector3.new(1, 0.8, 0.7), cf * CFrame.new(0, 4.3, -0.95), C(222, 220, 212), M.Marble, { shadow = true })
	end
	local n = room.z - room.d / 2 + 2.6
	for k = -2, 2 do
		statue(Vector3.new(room.x + k * 11, 0, n), Vector3.new(0, 0, -1))
	end
	statue(Vector3.new(room.x - room.w / 2 + 5, 0, room.z - 9), Vector3.new(-1, 0, 0))
	-- (Nothing else along the west wall: its secret, the brambled crack, is there.)
	for _, s in ipairs({ -1, 1 }) do
		planter(f.decor, Vector3.new(room.x + s * (room.w / 2 - 3), 0, room.z + room.d / 2 - 3))
	end
end

function DECOR.reliquary(f, room) -- the Gardener's Lodge
	buildFloor(f, room, "planks")
	-- A desk against the north wall with the gardener's open journal on it (Shared.LORE's journal: read by its prompt),
	-- shelves of seed jars, a rug.
	local desk = Shared.LORE_BY_ID.journal
	local dx, dz = room.x + desk.at.X, room.z + desk.at.Z
	if not kitProp(f.decor, "DeskJournal", CFrame.new(dx, 0, dz) * CFrame.Angles(0, math.pi, 0)) then
		part(f.decor, "Desk", Vector3.new(6, 2.6, 2.4), CFrame.new(dx, 1.3, dz), PAL.woodDark, M.Wood, { shadow = true })
		-- (Open: two pages, a ribbon, and a line of ink on each.)
		for _, s in ipairs({ -1, 1 }) do
			part(f.decor, "Page", Vector3.new(0.9, 0.12, 1.2), CFrame.new(dx, 2.66, dz) * CFrame.Angles(0, 0.2, s * 0.06) * CFrame.new(s * 0.46, 0, 0), PAL.white, M.SmoothPlastic)
			part(f.decor, "Ink", Vector3.new(0.6, 0.02, 0.06), CFrame.new(dx, 2.73, dz) * CFrame.Angles(0, 0.2, 0) * CFrame.new(s * 0.46, 0, -0.2), C(60, 50, 60), M.SmoothPlastic)
		end
		part(f.decor, "Ribbon", Vector3.new(0.08, 0.04, 1.6), CFrame.new(dx, 2.7, dz) * CFrame.Angles(0, 0.2, 0) * CFrame.new(0, 0, 0.3), PAL.roseDeep, M.Fabric)
	end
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
	-- On the north side, a hedge half clipped into a climber holding a gun, as if the Warden had been expecting you:
	-- its top clipped neat, its lower half still rough, the gun pointed at the way in. (The Warden's lantern, left in
	-- the grass after the fight, is the server's: see Secrets' tower.updateLore.)
	local at = Vector3.new(room.x - 14, 0, room.z - room.d / 2 + 3.5)
	local cf = CFrame.new(at) * CFrame.Angles(0, math.pi, 0) -- (facing south)
	if not kitProp(f.decor, "TopiaryClimber", cf, 1.2) then
		local m = group(f.decor, "TopiaryClimber")
		for k = 1, 5 do
			local a = k * 1.3
			part(m, "Rough", Vector3.new(2.6, 2.2, 2.6), CFrame.new(at + Vector3.new(math.cos(a) * 0.8, 1.1 + (k % 2) * 0.4, math.sin(a) * 0.8)), PAL.hedge:Lerp(PAL.hedgeDark, (k % 3) / 3), M.Grass, { shape = BALL, shadow = true })
		end
		part(m, "Body", Vector3.new(1.7, 1.9, 1.1), cf * CFrame.new(0, 3.5, 0), PAL.hedgeLight, M.Grass, { shadow = true })
		part(m, "Head", Vector3.one * 1.25, cf * CFrame.new(0, 5, 0), PAL.hedgeLight, M.Grass, { shape = BALL, shadow = true })
		part(m, "Arms", Vector3.new(0.6, 0.6, 1.6), cf * CFrame.new(0.5, 3.8, -0.9), PAL.hedgeLight, M.Grass)
		part(m, "Gun", Vector3.new(0.5, 0.6, 1.8), cf * CFrame.new(0.5, 3.9, -2), PAL.hedgeDark, M.Grass)
		for k = 1, 6 do -- (clippings in the grass at its foot)
			part(m, "Clipping", Vector3.new(0.5, 0.1, 0.3), CFrame.new(at + Vector3.new(rng:NextNumber(-2.5, 2.5), 0.15, rng:NextNumber(1.2, 2.6))) * CFrame.Angles(0, k, 0), PAL.hedgeLight, M.Grass)
		end
	end
	corners(f, room, 3)
end

function DECOR.pergola(f, room) -- the Long Pergola
	buildFloor(f, room, "flags")
	-- Pergola posts along both long walls, wound with vines and roses (the beams overhead would hide the fight). With the
	-- kit: its pergola arches instead, at their own size, standing along each wall (not across the walk), facing in, and
	-- its beams laid along the wall from each arch's post to the next's.
	local arch, beam = kitSize("PergolaArch"), kitSize("PergolaBeam")
	for _, s in ipairs({ -1, 1 }) do
		local x = room.x + s * (room.w / 2 - 1.1)
		local function facing(z, y) return CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(x - s, y, z)) end
		for k = -3, 3 do
			local p = Vector3.new(room.x + s * (room.w / 2 - 1.4), 0, room.z + k * 12)
			if arch then
				kitPiece(f.decor, "PergolaArch", arch, facing(p.Z, arch.Y / 2))
				rng:NextInteger(1, #BLOOMS) -- (the draw the bloom below makes, so what comes after lands where it always did)
				-- (Each arch's post caps are 0.736 of its height up: garden_kit.py's 6.92 of 9.41.)
				if beam and k < 3 then kitPiece(f.decor, "PergolaBeam", beam, facing(p.Z + 6, arch.Y * 0.736 + beam.Y / 2)) end
			else
				part(f.decor, "PergolaPost", Vector3.new(0.9, 7.6, 0.9), CFrame.new(p + Vector3.new(0, 3.8, 0)), PAL.white, M.Wood, { shadow = true })
				part(f.decor, "Vine", Vector3.new(1.3, 5, 1.3), CFrame.new(p + Vector3.new(0, 3.4, 0)), PAL.hedge, M.Grass, { t = 0.2 })
				bloom(f.decor, p + Vector3.new(0, 6.2, 0), 0.9)
			end
		end
	end
	-- Five mosaics set in the path, one for each floor, met in the order of the climb: a skull (the Crypt), a bell (the
	-- Cathedral), a moon (the Observatory), a clock (the Belfry), and the fifth unfinished: a bare tree, its last tiles
	-- missing (Shared.LORE's mosaic: looked at closer by its prompt). Each is its uploaded picture when GardenKit holds
	-- a Decal named mosaic_<picture>; drawn in plain tiles when not.
	local pictures = { "skull", "bell", "moon", "clock", "tree" }
	local grounds = { C(70, 66, 60), C(96, 40, 44), C(36, 42, 86), C(90, 58, 36), C(214, 208, 192) }
	for k, picture in ipairs(pictures) do
		local c = Vector3.new(room.x, 0, room.z + 32 - (k - 1) * 16)
		part(f.decor, "MosaicFrame", Vector3.new(7, 0.12, 7), CFrame.new(c + Vector3.new(0, 0.11, 0)), PAL.stoneDark, M.Limestone)
		local tile = part(f.decor, "Mosaic", Vector3.new(6, 0.13, 6), CFrame.new(c + Vector3.new(0, 0.12, 0)), grounds[k], M.Slate)
		local decal = KIT and KIT:FindFirstChild("mosaic_" .. picture, true)
		if decal and decal:IsA("Decal") then
			-- (A Top-face decal's top points +Z, south, so seen from the camera in the south it is upside down; half a
			-- turn of the square tile puts the picture's top north.)
			tile.CFrame *= CFrame.Angles(0, math.pi, 0)
			local d = decal:Clone()
			d.Face = Enum.NormalId.Top
			d.Parent = tile
			continue
		end
		local m = group(f.decor, "Mosaic_" .. picture)
		-- (Tiles at at, from the mosaic's middle: x east, y south. A round one in the ground's colour sits a hair
		-- higher, to cut a crescent from the one under it.)
		local function piece(size, at, color)
			part(m, "Tile", size, CFrame.new(c + Vector3.new(at.X, 0.2, at.Y)), color, M.SmoothPlastic)
		end
		local function flatCyl(d, at, color)
			part(m, "Tile", Vector3.new(0.05, d, d), CFrame.new(c + Vector3.new(at.X, 0.2 + (color == grounds[k] and 0.01 or 0), at.Y)) * UP, color, M.SmoothPlastic, { shape = CYL })
		end
		if picture == "skull" then
			flatCyl(3.4, Vector2.new(0, -0.4), C(236, 228, 206))
			piece(Vector3.new(2, 0.05, 1.4), Vector2.new(0, 1.3), C(236, 228, 206))
			for _, s in ipairs({ -1, 1 }) do flatCyl(0.9, Vector2.new(s * 0.75, -0.4), C(30, 26, 24)) end
			piece(Vector3.new(0.3, 0.06, 0.5), Vector2.new(0, 0.6), C(30, 26, 24))
		elseif picture == "bell" then
			piece(Vector3.new(3.4, 0.05, 0.6), Vector2.new(0, 1.4), C(236, 190, 90))
			piece(Vector3.new(2.4, 0.05, 2.4), Vector2.new(0, 0), C(236, 190, 90))
			flatCyl(2.4, Vector2.new(0, -1.1), C(236, 190, 90))
			flatCyl(0.7, Vector2.new(0, 2), C(200, 150, 70))
		elseif picture == "moon" then
			flatCyl(3.6, Vector2.new(0, 0), C(236, 236, 214))
			flatCyl(3.2, Vector2.new(0.9, -0.3), grounds[k])
			for _, at in ipairs({ Vector2.new(-2.1, -2.1), Vector2.new(1.9, 1.8), Vector2.new(2.2, -2) }) do flatCyl(0.35, at, C(255, 240, 180)) end
		elseif picture == "clock" then
			flatCyl(4.4, Vector2.new(0, 0), C(236, 220, 180))
			piece(Vector3.new(0.3, 0.06, 1.5), Vector2.new(0, -0.6), C(40, 34, 30))
			part(m, "Tile", Vector3.new(0.25, 0.06, 1.9), CFrame.new(c + Vector3.new(0, 0.21, 0)) * CFrame.Angles(0, math.rad(-120), 0) * CFrame.new(0, 0, -0.8), C(40, 34, 30), M.SmoothPlastic)
		else -- the bare tree, unfinished: trunk and branches in tiles, and its last corner of tiles not yet laid
			piece(Vector3.new(0.6, 0.05, 2.6), Vector2.new(0, 1), C(120, 100, 84))
			for _, b in ipairs({ { -0.9, -0.9, 35 }, { 0.9, -0.9, -35 }, { 0, -1.3, 0 } }) do
				part(m, "Tile", Vector3.new(0.35, 0.05, 1.8), CFrame.new(c + Vector3.new(b[1] * 0.7, 0.2, b[2])) * CFrame.Angles(0, math.rad(b[3]), 0), C(120, 100, 84), M.SmoothPlastic)
			end
			for i = 0, 2 do
				for j = 0, 2 - i do
					piece(Vector3.new(0.95, 0.06, 0.95), Vector2.new(2.5 - i, -2.5 + j), C(110, 104, 96)) -- (bare grout where tiles are missing)
				end
			end
		end
	end
end

function DECOR.crypt(f, room) -- The Crown: the Heartwood's terrace (the boss room)
	buildFloor(f, room, "lawn")
	local c = Vector3.new(room.x, 0, room.z)
	part(f.decor, "CrownRing", Vector3.new(0.06, 76, 76), CFrame.new(c + Vector3.new(0, 0.11, 0)) * UP, PAL.stone, M.Limestone, { shape = CYL })
	part(f.decor, "CrownGrass", Vector3.new(0.07, 72, 72), CFrame.new(c + Vector3.new(0, 0.12, 0)) * UP, PAL.lawn, M.Grass, { shape = CYL })
	-- Roots running out across the lawn from where the Heartwood stands (with the kit, every other one ends in its
	-- tangle of roots diving back into the ground).
	local root = c + Vector3.new(0, 0, -14)
	local tangle = kitSize("RootTangle")
	for k = 0, 9 do
		local a = k * math.pi / 5 + rng:NextNumber(-0.2, 0.2)
		local len = rng:NextNumber(14, 24)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		part(f.decor, "Root", Vector3.new(1.2, 0.3, len), CFrame.lookAt(root + dir * (len / 2 + 5) + Vector3.new(0, 0.2, 0), root + dir * (len + 5) + Vector3.new(0, 0.2, 0)), PAL.bark:Lerp(PAL.woodDark, 0.25), M.Wood)
		if tangle and k % 2 == 0 then
			kitPiece(f.decor, "RootTangle", tangle, CFrame.new(root + dir * (len + 5) + Vector3.new(0, tangle.Y / 2, 0)) * CFrame.Angles(0, -a, 0), false)
		end
	end
	-- Its four hedge pillars (the room's own, kept in every fight here): the kit's hedge pillar when it's there, as the
	-- cover each run's layout is cut from has.
	for _, p in ipairs(room.pillars) do
		local x, z = room.x + p[1], room.z + p[2]
		local size = p[3] or 4
		local pillar = part(f.solid, "Pillar", Vector3.new(size, 8, size), CFrame.new(x, 4, z), PAL.hedge, M.Grass, { solid = true })
		if kitPiece(f.decor, "HedgePillar", Vector3.new(size, 8, size), CFrame.new(x, 4, z)) then
			hide(pillar)
		else
			part(f.decor, "PillarKerb", Vector3.new(size + 1, 0.8, size + 1), CFrame.new(x, 0.4, z), PAL.stone, M.Limestone)
			part(f.decor, "Topiary", Vector3.one * (size * 0.9), CFrame.new(x, 8 + size * 0.4, z), PAL.hedgeLight, M.Grass, { shape = BALL })
		end
	end
	corners(f, room, 3.5)
end

function DECOR.shrine(f, room) -- the Bramble Shrine
	buildFloor(f, room, "flags")
	corners(f, room, 3)
	-- The altar against the north wall (its prompt is the server's, where Secrets puts every shrine's), wound in roses.
	local at = Vector3.new(room.x, 0, room.z - room.d / 2 + 4)
	part(f.decor, "Altar", Vector3.new(5, 2.6, 2.4), CFrame.new(at + Vector3.new(0, 1.3, 0)), PAL.stone, M.Marble, { shadow = true })
	part(f.decor, "AltarTop", Vector3.new(5.6, 0.4, 2.9), CFrame.new(at + Vector3.new(0, 2.8, 0)), PAL.stoneDark, M.Marble)
	for k = -3, 3 do
		local p = at + Vector3.new(k * 0.85, 2.4 + math.abs(k) * 0.12, -1.3 + (k % 2) * 0.1)
		part(f.decor, "Vine", Vector3.new(0.9, 0.35, 0.35), CFrame.new(p) * CFrame.Angles(0, 0, k * 0.3), PAL.hedge, M.Grass)
		if k % 2 == 0 then bloom(f.decor, p + Vector3.new(0, 0.4, 0), 0.6) end
		bloom(f.decor, at + Vector3.new(k * 0.8, 3.15, rng:NextNumber(-1, 1)), 0.55)
	end
end

function DECOR.vault(f, room) -- the Seed Vault
	buildFloor(f, room, "flags")
	-- A cabinet of seed drawers along the north wall, and the words in the floor (Shared.LORE's spring).
	local n = room.z - room.d / 2
	local placed = false
	for i = -1, 1 do
		placed = kitProp(f.decor, "SeedDrawers", CFrame.new(room.x + i * 3.6, 0, n + 1.2) * CFrame.Angles(0, math.pi, 0)) ~= nil or placed
	end
	if not placed then
		part(f.decor, "Drawers", Vector3.new(12, 4, 1.6), CFrame.new(room.x, 2, n + 1), PAL.woodDark, M.Wood, { shadow = true })
		for i = -2, 2 do
			for j = 0, 2 do
				part(f.decor, "Knob", Vector3.one * 0.3, CFrame.new(room.x + i * 2.2, 0.9 + j * 1.2, n + 1.85), PAL.bronze, M.Metal, { shape = BALL })
			end
		end
	end
	local words = Shared.LORE_BY_ID.spring
	-- (Dark against the pale flagstones, and heavy enough to see from the camera.)
	floorWords(f.decor, Vector3.new(room.x + words.at.X, 0.13, room.z + words.at.Z), words.w, words.d, words.lines, C(84, 62, 44), Enum.Font.GothamBlack)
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
		local tint = rng:NextNumber(0, 0.5)
		if not (FLAGSTONES and kitPiece(f.floors, "Flagstone", sz(len / n - 0.2, width - 4.4, 0.1), CFrame.new(at(o, 0.05)) * CFrame.Angles(0, math.pi * (k % 2), 0), false)) then
			part(f.floors, "Flag", sz(len / n - 0.2, width - 4.4, 0.1), CFrame.new(at(o, 0.05)), PAL.stone:Lerp(PAL.stoneDark, tint), M.Limestone)
		end
	end
	-- With the kit, lantern posts along a corridor (not a hidden passage), on alternate sides, on the grass by the hedge,
	-- facing across the walk. (Lower than the hedges, so they hide nothing from the camera the hedges don't.)
	local lantern = name == "Corridor" and kitSize("LanternPost")
	if lantern then
		local count = math.max(1, math.floor(len / 18))
		for k = 1, count do
			local s = k % 2 == 0 and 1 or -1
			local out = alongX and Vector3.new(0, 0, s) or Vector3.new(s, 0, 0)
			local p = at(-len / 2 + len * (k - 0.5) / count, lantern.Y / 2) + out * (width / 2 - 0.6)
			kitPiece(f.decor, "LanternPost", lantern, CFrame.lookAt(p, p - out))
		end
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
