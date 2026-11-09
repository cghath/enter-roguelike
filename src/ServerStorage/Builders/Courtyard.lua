-- Builds the lobby's courtyard at the foot of the Spire of Souls (Workspace.Lobby.Decor.Courtyard): the Spire at its
-- head with the two run portals at its doors, a walled yard of about 280 by 210 studs, a flagstone plaza round the
-- soul well, cobbled paths out to the Hall of Souls (west), the Soul Forge and the Firing Range (east) and the Hall
-- of Arms (south), lampposts, statues and little graveyards in the corners, and the Soul Forge's yard (its hearth,
-- canopy and gate; the guns' pedestals are set out by the Forge's own code, Cosmetics.lua). The set pieces are the
-- Blender models in ServerStorage.LobbyKit (art/blender/lobby_spire.py, lobby_kit.py, lobby_forge.py). It also moves
-- what the game looks up by name into the new layout: the portals' Pads, the scrying mirror, the daily board and the
-- SpawnLocation (the code's own spots are in GShared: LOBBY_SPOT, FORGE, RANGE).
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what it
-- built before, and the old graveyard's fences, paths, graves and lanterns, so it can be run again. Then run
-- Lobby.lua for the forest round the outside.
local B = {}

local SS = game:GetService("ServerStorage")
local Shared = require(game:GetService("ReplicatedStorage"):WaitForChild("GShared"))
local KIT = SS:WaitForChild("LobbyKit")
local L = workspace:WaitForChild("Lobby")
local M = Enum.Material
local C = Color3.fromRGB
local SMOOTH = Enum.SurfaceType.Smooth

local AREA = { x1 = -148, x2 = 130, z1 = 62, z2 = 274 } -- the walls' line
local SPIRE = CFrame.new(0, 0, 96) * CFrame.Angles(0, math.pi, 0) -- (its doors face south, down the courtyard)
local PLAZA, PLAZA_R = Vector3.new(0, 0, 178), 30
local PORTALS = { Normal = Vector3.new(-20, 0, 133), Daily = Vector3.new(20, 0, 133) }
local MIRROR = Vector3.new(-46, 0, 176)
local BOARD = Vector3.new(46, 0, 176)
local SPAWN = Vector3.new(0, 0, 206)
local PAL = {
	grass = C(42, 54, 42), cobble = C(92, 88, 102), flag = C(70, 68, 82), kerb = C(116, 110, 126),
	lamp = C(255, 196, 130), soul = C(110, 255, 170), purple = C(190, 90, 255), gold = C(255, 205, 80),
}
-- Cobbled paths (x1, x2, z1, z2): the avenue from the Spire's stair to the plaza, and out to the halls, the Forge
-- and the range's gate.
local PATHS = {
	{ -8, 8, 118, 152 }, -- the avenue
	{ -6, 6, 204, 223 }, -- south to the Hall of Arms
	{ -67, -26, 161, 171 }, -- west to the Hall of Souls
	{ 24, 62, 211, 225 }, -- east to the Firing Range's gate
	{ 8, 70, 134, 144 }, -- east to the Soul Forge
}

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
	p.CanCollide = opts.solid ~= false
	p.CanQuery = opts.query == true
	p.CanTouch = false
	p.CastShadow = opts.shadow == true
	if opts.t then p.Transparency = opts.t end
	p.Parent = parent
	return p
end

-- A copy of a kit piece at cf (its pivot is on the ground). solid: whether people bump into it.
local function piece(parent, name, cf, solid)
	local m = KIT:FindFirstChild(name)
	if not m then
		warn("LobbyKit has no " .. name)
		return nil
	end
	m = m:Clone()
	m:PivotTo(cf)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and p.Material ~= M.Neon then
			p.CanCollide = solid == true
			p.CanQuery = false
			pcall(function() p.CollisionFidelity = Enum.CollisionFidelity.Box end)
		end
	end
	m.Parent = parent
	return m
end

local function light(p, color, brightness, range, flicker)
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range, l.Shadows = color, brightness, range, false
	l.Parent = p
	if flicker then p:SetAttribute("Base", brightness) end -- (GClient makes it flicker)
	return l
end

local function onPath(x, z, margin)
	margin = margin or 0
	for _, r in ipairs(PATHS) do
		if x > r[1] - margin and x < r[2] + margin and z > r[3] - margin and z < r[4] + margin then return true end
	end
	return false
end

-- The old graveyard: what the courtyard replaces.
local function clearOld()
	local ground = L:FindFirstChild("Ground")
	for _, p in ipairs(ground and ground:GetChildren() or {}) do
		if p.Name ~= "Field" then p:Destroy() end
	end
	local decor = L:FindFirstChild("Decor")
	local gone = { FenceRail = true, FencePost = true, FenceTip = true, GateArch = true, GateCap = true, GatePillar = true,
		Graves = true, DeadTree = true, Lantern = true, Mausoleum = true, HallSignpost = true, Courtyard = true, ForgeBrazier = true }
	for _, c in ipairs(decor:GetChildren()) do
		if gone[c.Name] then c:Destroy() end
	end
end

-- The ground: grass over the whole yard, cobbled paths, the flagstone plaza and the portals' circles.
local function ground(f)
	local w, d = AREA.x2 - AREA.x1 + 16, AREA.z2 - AREA.z1 + 16
	part(f, "Grass", Vector3.new(w, 1, d), CFrame.new((AREA.x1 + AREA.x2) / 2, -0.5, (AREA.z1 + AREA.z2) / 2), PAL.grass, M.Grass, { query = true })
	for _, r in ipairs(PATHS) do
		part(f, "Path", Vector3.new(r[2] - r[1], 0.2, r[4] - r[3]), CFrame.new((r[1] + r[2]) / 2, -0.05, (r[3] + r[4]) / 2), PAL.cobble, M.Cobblestone, { query = true })
	end
	local up = CFrame.Angles(0, 0, math.rad(90))
	part(f, "PlazaKerb", Vector3.new(0.3, PLAZA_R * 2 + 3, PLAZA_R * 2 + 3), CFrame.new(PLAZA + Vector3.new(0, 0.02, 0)) * up, PAL.kerb, M.Slate, { shape = Enum.PartType.Cylinder, query = true })
	part(f, "Plaza", Vector3.new(0.3, PLAZA_R * 2, PLAZA_R * 2), CFrame.new(PLAZA + Vector3.new(0, 0.05, 0)) * up, PAL.flag, M.Slate, { shape = Enum.PartType.Cylinder, query = true })
	for _, at in pairs(PORTALS) do
		part(f, "PortalStone", Vector3.new(0.3, 19, 19), CFrame.new(at + Vector3.new(0, 0.05, 0)) * up, PAL.flag, M.Slate, { shape = Enum.PartType.Cylinder, query = true })
	end
end

-- The Spire's stained glass: pictures drawn by art/blender/stained_glass.py, each on a thin invisible part in front of
-- the glowing shape it replaces (those stay in the model, unseen, to hold their lights). Bottom windows: bronze behind
-- the purple portal's name and violet behind the gold one's, so the words stand out; their lower halves are plain.
local function spireGlass(s)
	local IMG = {
		ruby = "rbxassetid://90718658022372", sapphire = "rbxassetid://90555747253271", amber = "rbxassetid://102245327938285",
		star = "rbxassetid://138348941393964", normal = "rbxassetid://98743634518275", daily = "rbxassetid://89222806920558",
		door = "rbxassetid://99684100453904", rose = "rbxassetid://105707207330706",
	}
	for _, name in ipairs({ "GlassRed", "GlassBlue", "GlassAmber", "GlassStar", "SoulGlow", "PortalNormal", "PortalDaily" }) do
		s[name].Transparency = 1
	end
	local old = s:FindFirstChild("StainedGlass")
	if old then old:Destroy() end
	local model = Instance.new("Model")
	model.Name = "StainedGlass"
	-- One window: at (x, y) in the Spire's own plan and height y0, on a face turned by angle round the tower's middle.
	local function window(image, bx, by, height, angle, w, h)
		local c, r = math.cos(angle), math.sin(angle)
		local pos = Vector3.new(bx * c - by * r, height, 96 - (bx * r + by * c))
		local normal = Vector3.new(r, 0, c)
		local pane = Instance.new("Part")
		pane.Name = "Window"
		pane.Size = Vector3.new(w, h, 0.05)
		pane.CFrame = CFrame.lookAt(pos + normal * 0.03, pos + normal * 2)
		pane.Transparency, pane.Anchored = 1, true
		pane.CanCollide, pane.CanQuery, pane.CanTouch, pane.CastShadow = false, false, false, false
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Front
		surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surface.PixelsPerStud = 50
		surface.LightInfluence = 0
		surface.Brightness = 1
		surface.Parent = pane
		local picture = Instance.new("ImageLabel")
		picture.Size = UDim2.fromScale(1, 1)
		picture.BackgroundTransparency = 1
		picture.Image = image
		picture.Parent = surface
		pane.Parent = model
	end
	window(IMG.door, 0, -21, 12.43, 0, 13, 21.26)
	window(IMG.rose, 0, -20.92, 31.3, 0, 8.5, 8.5)
	window(IMG.normal, -20, -21, 10.2, 0, 9, 16.79)
	window(IMG.daily, 20, -21, 10.2, 0, 9, 16.79)
	local order = { IMG.ruby, IMG.sapphire, IMG.amber, IMG.sapphire, IMG.ruby }
	for side = 0, 3 do -- the nave's lancets: five on the wide faces, three on the narrow
		local wide = side % 2 == 0
		local count = wide and 5 or 3
		local span = (wide and 40 or 30) - 10
		local face = -(wide and 30 or 40) / 2 - 0.6
		for i = 0, count - 1 do
			window(order[i % 5 + 1], -span / 2 + span * i / (count - 1), face, 55.7, side * math.pi / 2, 3, 16.2)
		end
	end
	for k = 0, 9 do -- the observatory's, round the drum
		window(IMG.star, 0, -14, 88.83, k * 2 * math.pi / 10, 2.6, 11.25)
	end
	model.Parent = s
end

-- The Spire, with its doors and the soul flame on top lit.
local function spire(f)
	local s = piece(f, "Spire", SPIRE, false)
	for _, p in ipairs(s:GetChildren()) do
		if p.Name == "Plinth" or p.Name == "Crypt" then
			p.CanCollide = true
			pcall(function() p.CollisionFidelity = p.Name == "Plinth" and Enum.CollisionFidelity.PreciseConvexDecomposition or Enum.CollisionFidelity.Box end)
		end
	end
	light(s.SoulGlow, PAL.soul, 1, 34)
	light(s.PortalNormal, C(255, 170, 90), 0.9, 22)
	light(s.PortalDaily, C(150, 100, 255), 0.9, 22)
	light(s.SoulFlame, PAL.soul, 3, 60)
	spireGlass(s)
	-- Two mourners at the foot of the stair, looking down the avenue.
	for _, x in ipairs({ -15, 15 }) do
		piece(f, "Statue", CFrame.lookAt(Vector3.new(x, 0, 127), Vector3.new(x * 0.6, 0, 160)), true)
	end
end

-- The walls round the yard: a pillar at every corner and every 26 studs or so, wall between, and a tall invisible
-- wall on top so nobody climbs out.
local function walls(f)
	local corners = { Vector3.new(AREA.x1, 0, AREA.z1), Vector3.new(AREA.x2, 0, AREA.z1), Vector3.new(AREA.x2, 0, AREA.z2), Vector3.new(AREA.x1, 0, AREA.z2) }
	for i, a in ipairs(corners) do
		local b = corners[i % 4 + 1]
		local dir = (b - a).Unit
		local len = (b - a).Magnitude
		local n = math.max(1, math.floor(len / 26 + 0.5))
		local step = len / n
		for k = 0, n - 1 do
			local p0 = a + dir * (k * step)
			piece(f, "WallPillar", CFrame.lookAt(p0, p0 - Vector3.new(-dir.Z, 0, dir.X)), true)
			local mid = a + dir * ((k + 0.5) * step)
			local wall = piece(f, "Wall", CFrame.fromMatrix(mid, dir, Vector3.yAxis), true)
			local mesh = wall and wall:FindFirstChildWhichIsA("BasePart")
			if mesh then
				local cf = mesh.CFrame
				mesh.Size = Vector3.new(step - 4.4, mesh.Size.Y, mesh.Size.Z)
				mesh.CFrame = cf
			end
		end
		local barrier = part(f, "Barrier", Vector3.new(len + 4, 60, 3), CFrame.fromMatrix((a + b) / 2 + Vector3.new(0, 30, 0), dir, Vector3.yAxis), PAL.grass, M.SmoothPlastic, { t = 1 })
		barrier.CanQuery = false
	end
end

-- Lampposts: the lantern hangs out over toward (it turns to face it).
local function lamp(f, at, toward)
	local d = (toward - at) * Vector3.new(1, 0, 1)
	local m = piece(f, "Lamppost", CFrame.lookAt(at, at + d) * CFrame.Angles(0, -math.pi / 2, 0), true)
	local glass = m and m:FindFirstChild("LampGlass")
	if glass then light(glass, PAL.lamp, 1.3, 20, true) end
end

-- The plaza: the soul well in the middle, benches round it, lampposts round its rim.
local function plaza(f)
	local well = piece(f, "SoulWell", CFrame.new(PLAZA), true)
	if well and well:FindFirstChild("WellOrb") then light(well.WellOrb, PAL.soul, 2, 28) end
	for k = 0, 3 do
		local a = math.rad(45 + k * 90)
		local at = PLAZA + Vector3.new(math.cos(a), 0, math.sin(a)) * 19
		piece(f, "Bench", CFrame.lookAt(at, PLAZA), true)
	end
	for k = 0, 7 do
		local a = math.rad(22.5 + k * 45)
		local at = PLAZA + Vector3.new(math.cos(a), 0, math.sin(a)) * (PLAZA_R + 3)
		if not onPath(at.X, at.Z, 3) then lamp(f, at, PLAZA) end
	end
	-- The avenue and the paths out get lamps along them too.
	for _, z in ipairs({ 124, 142 }) do
		lamp(f, Vector3.new(-11, 0, z), Vector3.new(0, 0, z))
		lamp(f, Vector3.new(11, 0, z), Vector3.new(0, 0, z))
	end
	lamp(f, Vector3.new(-48, 0, 158), Vector3.new(-48, 0, 166))
	lamp(f, Vector3.new(44, 0, 228), Vector3.new(44, 0, 218))
	lamp(f, Vector3.new(40, 0, 131), Vector3.new(40, 0, 139))
	lamp(f, Vector3.new(-9, 0, 214), Vector3.new(0, 0, 214))
end

-- Little graveyards in the corners: rows of headstones and crosses (a tomb, an obelisk or an urn among them), a
-- dead tree or two and a statue. rect: x1, x2, z1, z2; rows run along X.
local function graveyard(f, rng, rect, trees, statue)
	local kinds = { "Grave", "Grave", "Grave", "GraveCross", "GraveCross", "GraveObelisk", "Tomb", "Urn" }
	for z = rect[3] + 4, rect[4] - 3, 7 do
		for x = rect[1] + 3, rect[2] - 3, 6 do
			if rng:NextNumber() < 0.72 then
				local at = Vector3.new(x + rng:NextNumber(-1.2, 1.2), 0, z + rng:NextNumber(-1, 1))
				if not onPath(at.X, at.Z, 3) then
					local kind = kinds[rng:NextInteger(1, #kinds)]
					local tilt = CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), 0, math.rad(rng:NextNumber(-5, 5)))
					piece(f, kind, CFrame.new(at) * CFrame.Angles(0, math.pi + math.rad(rng:NextNumber(-8, 8)), 0) * tilt, kind == "Tomb" or kind == "GraveObelisk")
				end
			end
		end
	end
	for _ = 1, trees do
		local at = Vector3.new(rng:NextNumber(rect[1] + 4, rect[2] - 4), 0, rng:NextNumber(rect[3] + 4, rect[4] - 4))
		local tree = piece(f, "DeadTree", CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), false)
		local scale = rng:NextNumber(0.85, 1.25)
		if tree then tree:ScaleTo(scale) end
	end
	if statue then
		piece(f, "Statue", CFrame.lookAt(statue, PLAZA * Vector3.new(1, 0, 1)), true)
	end
end

-- An iron railing from a to b, in as many kit railings as it takes (each stretched to fit).
local function railing(f, a, b)
	local len = (b - a).Magnitude
	local n = math.max(1, math.ceil(len / 12.4))
	local dir = (b - a).Unit
	for k = 0, n - 1 do
		local m = piece(f, "Railing", CFrame.fromMatrix(a + dir * ((k + 0.5) * len / n), dir, Vector3.yAxis), true)
		local mesh = m and m:FindFirstChildWhichIsA("BasePart")
		if mesh then
			local cf = mesh.CFrame
			mesh.Size = Vector3.new(len / n, mesh.Size.Y, mesh.Size.Z)
			mesh.CFrame = cf
		end
	end
end

-- The Soul Forge's yard round Shared.FORGE: flagstones inside a railing, the gate on the west (off the path from the
-- avenue), and the hearth under its canopy at the east end of the aisle between the two rows of guns.
local function forge(f)
	local c = Shared.FORGE
	local x1, x2, z1, z2 = c.X - 22, c.X + 25, c.Z - 23, c.Z + 23
	part(f, "ForgeYard", Vector3.new(x2 - x1, 0.2, z2 - z1), CFrame.new((x1 + x2) / 2, -0.04, c.Z), PAL.flag, M.Slate, { query = true })
	local west = CFrame.Angles(0, math.pi / 2, 0) -- (turns a piece's front, -Z, to face west)
	local gateZ = 7.5
	railing(f, Vector3.new(x1, 0, z1), Vector3.new(x2, 0, z1))
	railing(f, Vector3.new(x2, 0, z1), Vector3.new(x2, 0, z2))
	railing(f, Vector3.new(x2, 0, z2), Vector3.new(x1, 0, z2))
	railing(f, Vector3.new(x1, 0, z2), Vector3.new(x1, 0, c.Z + gateZ))
	railing(f, Vector3.new(x1, 0, c.Z - gateZ), Vector3.new(x1, 0, z1))
	local gate = piece(f, "ForgeGate", CFrame.new(x1, 0, c.Z) * west, true)
	local board = gate and gate:FindFirstChild("ForgeSignBoard")
	if board then
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 50
			gui.LightInfluence = 0.2
			gui.Parent = board
			for _, t in ipairs({ { "SOUL FORGE", C(120, 255, 220), Enum.Font.GothamBlack, 0, 0.62 }, { "Unlock guns with souls", C(230, 214, 190), Enum.Font.GothamBold, 0.62, 0.38 } }) do
				local l = Instance.new("TextLabel")
				l.Position = UDim2.new(0.05, 0, t[4], 0)
				l.Size = UDim2.new(0.9, 0, t[5], 0)
				l.BackgroundTransparency = 1
				l.Font = t[3]
				l.TextScaled = true
				l.TextColor3 = t[2]
				l.TextStrokeTransparency = 0.3
				l.Text = t[1]
				l.Parent = gui
			end
		end
	end
	local hearth = piece(f, "Hearth", CFrame.new(c.X + 17, 0, c.Z) * west, true)
	if hearth then
		if hearth:FindFirstChild("ForgeFire") then light(hearth.ForgeFire, C(90, 240, 220), 2.2, 30, true) end
		if hearth:FindFirstChild("ForgeIngot") then light(hearth.ForgeIngot, C(255, 150, 60), 1, 8) end
	end
	piece(f, "ForgeCanopy", CFrame.new(c.X + 15, 0, c.Z) * west, true)
	lamp(f, Vector3.new(x1 - 3, 0, c.Z - 11), Vector3.new(x1 - 3, 0, c.Z))
	lamp(f, Vector3.new(x1 - 3, 0, c.Z + 11), Vector3.new(x1 - 3, 0, c.Z))
end

-- What the game finds by name, moved into the courtyard.
local function moveLandmarks()
	for name, at in pairs(PORTALS) do
		local portal = L.Portals:FindFirstChild(name)
		if portal then
			for _, c in ipairs(portal:GetChildren()) do
				if c.Name:match("^Arch") then c:Destroy() end -- (the Spire's doors are its arches now)
			end
			local pad = portal:FindFirstChild("Pad")
			if pad then
				local delta = at + Vector3.new(0, pad.Position.Y, 0) - pad.Position
				for _, c in ipairs(portal:GetChildren()) do
					if c:IsA("BasePart") then c.CFrame = c.CFrame + delta end
				end
			end
		end
	end
	local mirror = L.Decor:FindFirstChild("ScryingMirror")
	if mirror then
		local p = mirror:GetPivot()
		mirror:PivotTo(CFrame.new(MIRROR.X, p.Y, MIRROR.Z) * p.Rotation) -- (it already faces east, toward the plaza)
	end
	local board = L.Decor:FindFirstChild("DailyBoard")
	if board then
		local p = board:GetPivot()
		board:PivotTo(CFrame.new(BOARD.X, p.Y, BOARD.Z) * CFrame.Angles(0, -math.pi / 2, 0)) -- (facing west, toward the plaza)
	end
	local spawn = workspace:FindFirstChild("SpawnLocation")
	if spawn then spawn.CFrame = CFrame.new(SPAWN + Vector3.new(0, spawn.Size.Y / 2, 0)) end
end

-- The sculpted letters (art/blender/lobby_signs.py, in LobbyKit.Signs) on the name boards of the buildings: the Hall of
-- Souls, the Hall of Arms, the Soul Forge's gate (both sides) and the wings inside. They replace the boards' painted
-- text. Run B.signs() after B.build() and Halls.lua's build(), which make the boards; it can be run again.
function B.signs()
	local kit = KIT:WaitForChild("Signs")
	local folder = L.Decor:FindFirstChild("Signs")
	if folder then folder:Destroy() end
	folder = Instance.new("Folder")
	folder.Name = "Signs"
	local LOOK = {
		SignSouls = C(215, 170, 255), SignArms = C(250, 200, 110), SignForge = C(120, 255, 220), SignDeeper = C(230, 200, 120),
		SignCathedral = C(235, 190, 110), SignObservatory = C(170, 200, 255), SignBelfry = C(235, 190, 110),
	}
	local function mount(name, cf)
		local shape = kit[name .. "_Letters"]:Clone()
		shape.CFrame = cf * CFrame.new(shape:GetAttribute("LookOffset"))
		shape.Color, shape.Material = LOOK[name], M.Metal
		shape.Parent = folder
		local edge = kit[name .. "_Outline"]:Clone()
		edge.CFrame = cf * CFrame.new(edge:GetAttribute("LookOffset"))
		edge.Color, edge.Material = C(14, 10, 18), M.SmoothPlastic
		edge.Parent = folder
	end
	local function front(board)
		return board.CFrame * CFrame.new(0, 0, -board.Size.Z / 2 - 0.01)
	end
	-- Which sign a board gets, the first time from what's painted on it (the paint goes; the name stays on the board).
	local WORDS = { ["HALL OF SOULS"] = "SignSouls", ["HALL OF ARMS"] = "SignArms", ["SOUL FORGE"] = "SignForge", ["THE DEEPER FLOORS"] = "SignDeeper",
		["THE HOLLOW CATHEDRAL"] = "SignCathedral", ["THE STARLIT OBSERVATORY"] = "SignObservatory", ["THE CLOCKWORK BELFRY"] = "SignBelfry" }
	local count = 0
	for _, board in ipairs(L:GetDescendants()) do
		if board:IsA("BasePart") and (board.Name == "HallSignBoard" or board.Name == "ForgeSignBoard" or board.Name == "WingSign") then
			local name = board:GetAttribute("Sign")
			for _, gui in ipairs(board:GetChildren()) do
				if gui:IsA("SurfaceGui") then
					for _, label in ipairs(gui:GetChildren()) do
						if label:IsA("TextLabel") and WORDS[label.Text] then name = WORDS[label.Text] end
					end
					gui:Destroy()
				end
			end
			if name then
				board:SetAttribute("Sign", name)
				mount(name, front(board))
				if board.Name == "ForgeSignBoard" then -- (read from inside the yard too)
					mount(name, board.CFrame * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, 0, -board.Size.Z / 2 - 0.01))
				end
				count += 1
			end
		end
	end
	folder.Parent = L.Decor
	return count .. " signs"
end

function B.build()
	clearOld()
	local f = Instance.new("Folder")
	f.Name = "Courtyard"
	local rng = Random.new(1031)
	ground(f)
	task.wait()
	spire(f)
	walls(f)
	task.wait()
	plaza(f)
	forge(f)
	graveyard(f, rng, { AREA.x1 + 6, -44, AREA.z1 + 6, 116 }, 4, Vector3.new(-92, 0, 92)) -- north-west
	graveyard(f, rng, { 44, AREA.x2 - 6, AREA.z1 + 6, 114 }, 3, Vector3.new(86, 0, 90)) -- north-east
	graveyard(f, rng, { -60, -28, 228, AREA.z2 - 5 }, 2, nil) -- between the halls
	graveyard(f, rng, { -62, -32, 190, 222 }, 1, nil) -- west of the plaza (south of the mirror)
	task.wait()
	f.Parent = L.Decor
	moveLandmarks()
	return "built " .. #f:GetChildren() .. " things"
end

return B
