-- Rebuilds the lobby's two halls (Workspace.Lobby.BestiaryHall, the Hall of Souls with its Deep Wing; and
-- Workspace.Lobby.GunHall, the Hall of Arms) in the Spire's gothic stone, from the Blender bays in
-- ServerStorage.LobbyKit (art/blender/lobby_halls.py): along every outside wall a row of windowed bays with a
-- buttressed pier between each, a pitched slate roof over every room, a grand entrance (pointed doorway, gable, rose
-- window, the hall's name) at each front door, vault ribs springing from the piers inside, and iron chandeliers in
-- place of the wall sconces. The halls' old walls stay where they are as the solid, invisible walls; every display
-- (Lobby.Bestiary, the Hall of Arms' stands) stays where it is. The Clockwork Wing keeps its walls (panelled in
-- wood inside): its bays stand just outside them, stretched to its height.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). Everything it adds goes in a
-- "Gothic" folder in each hall, deleted first, so it can be run again.
local B = {}

local KIT = game:GetService("ServerStorage"):WaitForChild("LobbyKit")
local L = workspace:WaitForChild("Lobby")
local M = Enum.Material
local C = Color3.fromRGB
local H = 18 -- the halls' walls
local PAL = {
	stone = C(112, 106, 126), floor = C(70, 68, 82), carpet = C(110, 30, 40), ceiling = C(52, 46, 58),
	candle = C(255, 196, 120), rose = C(110, 255, 170),
}
local SOULS_PIERS = { -75, -80.5, -91.5, -102.5, -113.5, -124.5, -137 } -- (the Hall of Souls' alcoves sit between these)

-- The walls of each hall that face outside: from a to b, n the way out; door: { how far along the run its middle is,
-- width, name, name colour } (a named door gets the grand entrance); piers: where the piers go along it, if not
-- evenly; out: how far outside the wall's line the bays stand (to keep the old wall showing inside), tall: the
-- wall's height if not H.
local HALLS = {
	{
		hall = "GunHall",
		runs = {
			{ a = Vector3.new(-23, 0, 223), b = Vector3.new(23, 0, 223), n = Vector3.new(0, 0, -1), door = { 23, 12, "HALL OF ARMS", C(250, 200, 110) } },
			{ a = Vector3.new(23, 0, 223), b = Vector3.new(23, 0, 264), n = Vector3.new(1, 0, 0), ribs = true },
			{ a = Vector3.new(23, 0, 264), b = Vector3.new(-23, 0, 264), n = Vector3.new(0, 0, 1) },
			{ a = Vector3.new(-23, 0, 264), b = Vector3.new(-23, 0, 223), n = Vector3.new(-1, 0, 0) },
		},
		ribAcross = { x1 = -23, x2 = 23 }, -- (ribs span the room east to west, at the east wall's piers)
		roofs = { { cx = 0, cz = 243.5, span = 50, long = 41, rise = 11, alongZ = true } }, -- (its end at the front wall, behind the entrance's gable)
		chandeliers = { Vector3.new(0, H, 230), Vector3.new(0, H, 243.5), Vector3.new(0, H, 257) },
		banners = { { Vector3.new(-14, 16, 262.6), Vector3.new(0, 0, -1) }, { Vector3.new(14, 16, 262.6), Vector3.new(0, 0, -1) } },
	},
	{
		hall = "BestiaryHall",
		runs = {
			{ a = Vector3.new(-75, 0, 149), b = Vector3.new(-137, 0, 149), n = Vector3.new(0, 0, -1), piers = SOULS_PIERS, ribs = true },
			{ a = Vector3.new(-137, 0, 149), b = Vector3.new(-137, 0, 183), n = Vector3.new(-1, 0, 0) },
			{ a = Vector3.new(-101, 0, 183), b = Vector3.new(-75, 0, 183), n = Vector3.new(0, 0, 1), piers = { -101, -91.5, -80.5, -75 } },
			{ a = Vector3.new(-75, 0, 183), b = Vector3.new(-75, 0, 149), n = Vector3.new(1, 0, 0), door = { 17, 10, "HALL OF SOULS", C(215, 170, 255) } },
			-- The Deep Wing, north of the main hall (its north end opens into the Clockwork Wing).
			{ a = Vector3.new(-137, 0, 183), b = Vector3.new(-137, 0, 225), n = Vector3.new(-1, 0, 0), deep = true },
			{ a = Vector3.new(-101, 0, 225), b = Vector3.new(-101, 0, 183), n = Vector3.new(1, 0, 0), deep = true, ribs = true },
			-- The Clockwork Wing, north of that (26 high).
			{ a = Vector3.new(-137, 0, 225), b = Vector3.new(-137, 0, 261), n = Vector3.new(-1, 0, 0), out = 2, tall = 26 },
			{ a = Vector3.new(-137, 0, 261), b = Vector3.new(-101, 0, 261), n = Vector3.new(0, 0, 1), out = 2, tall = 26 },
			{ a = Vector3.new(-101, 0, 261), b = Vector3.new(-101, 0, 225), n = Vector3.new(1, 0, 0), out = 2, tall = 26 },
		},
		ribAcrossZ = { z1 = 149, z2 = 183 }, -- (the main hall's ribs span it north to south, at the south wall's piers)
		ribAcross = { x1 = -137, x2 = -101, deep = true }, -- (the Deep Wing's span it east to west)
		roofs = {
			{ cx = -106, cz = 166, span = 38, long = 62, rise = 10, alongZ = false },
			{ cx = -119, cz = 204.5, span = 40, long = 43, rise = 10, alongZ = true },
			{ cx = -119, cz = 243, span = 44, long = 40, rise = 11, alongZ = true, base = 26 },
		},
		chandeliers = { Vector3.new(-86, H, 166), Vector3.new(-108, H, 166), Vector3.new(-119, H, 198.75), Vector3.new(-119, H, 219.75) },
		banners = { { Vector3.new(-135.6, 16, 156), Vector3.new(1, 0, 0) }, { Vector3.new(-135.6, 16, 176), Vector3.new(1, 0, 0) } },
	},
}

-- A copy of a kit piece at cf: it's only looks (the old walls stop people), so nothing on it collides.
local function piece(parent, name, cf)
	local m = KIT:FindFirstChild(name)
	if not m then
		warn("LobbyKit has no " .. name)
		return nil
	end
	m = m:Clone()
	m:PivotTo(cf)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		end
	end
	m.Parent = parent
	return m
end

-- Makes a piece k times as tall (every part of it, from its pivot on the ground).
local function tallen(m, k)
	if not m or k == 1 then return end
	local pivot = m:GetPivot()
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			local rel = pivot:ToObjectSpace(p.CFrame)
			p.Size = Vector3.new(p.Size.X, p.Size.Y * k, p.Size.Z)
			p.CFrame = pivot * CFrame.new(rel.X, rel.Y * k, rel.Z) * rel.Rotation
		end
	end
end

-- Stretches a piece's own mesh (not its glowing bits) to a new size, keeping its middle where it was.
local function stretch(m, name, size)
	local mesh = m and m:FindFirstChild(name)
	if mesh then
		local cf = mesh.CFrame
		mesh.Size = size
		mesh.CFrame = cf
	end
end

local function light(p, color, brightness, range)
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range, l.Shadows = color, brightness, range, false
	l.Parent = p
end

-- The name over a grand entrance, on its board.
local function nameBoard(portal, text, color)
	local board = portal and portal:FindFirstChild("HallSignBoard")
	if not board then return end
	board.CFrame = board.CFrame + portal:GetPivot().LookVector * 0.9 -- (hung in front of the arch's mouldings)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do -- (an imported mesh's front isn't always its -Z)
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0.2
		gui.Parent = board
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(0.94, 0, 0.84, 0)
		l.Position = UDim2.new(0.03, 0, 0.08, 0)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = color
		l.TextStrokeTransparency = 0.3
		l.Text = text
		l.Parent = gui
	end
end

-- One outside wall: bays between piers (a plain one where a bay would be too short for a window), leaving the door
-- open, with the grand entrance over it. Returns where its piers are along it (for the vault ribs).
local function run(f, r)
	local len = (r.b - r.a).Magnitude
	local dir = (r.b - r.a).Unit
	local out, k = r.n * (r.out or 0), (r.tall or H) / H
	local face = function(at) return CFrame.lookAt(at + out, at + out + r.n) end -- (a piece's outside, its -Z, faces out)
	-- Where the piers go: given, or evenly about every 11 studs (either side of a door separately).
	local cuts = {}
	if r.piers then
		for _, x in ipairs(r.piers) do
			table.insert(cuts, math.abs(x - r.a.X)) -- (how far along the run: given piers are only on runs along X)
		end
		table.sort(cuts)
	else
		local spans = { { 0, len } }
		if r.door then spans = { { 0, r.door[1] - r.door[2] / 2 }, { r.door[1] + r.door[2] / 2, len } } end
		for _, s in ipairs(spans) do
			local n = math.max(1, math.floor((s[2] - s[1]) / 11 + 0.5))
			for i = 0, n do table.insert(cuts, s[1] + (s[2] - s[1]) * i / n) end
		end
	end
	local function inDoor(t)
		return r.door and t > r.door[1] - r.door[2] / 2 - 0.01 and t < r.door[1] + r.door[2] / 2 + 0.01
	end
	local piers = {}
	for i = 1, #cuts - 1 do
		local t0, t1 = cuts[i], cuts[i + 1]
		local mid = (t0 + t1) / 2
		if t1 - t0 > 0.5 and not inDoor(mid) then
			local at = r.a + dir * mid
			local bay = piece(f, t1 - t0 >= 7 and "HallBay" or "HallBayPlain", face(at))
			local mesh = bay and (bay:FindFirstChild("HallBay") or bay:FindFirstChild("HallBayPlain"))
			if mesh then stretch(bay, mesh.Name, Vector3.new(t1 - t0, mesh.Size.Y, mesh.Size.Z)) end
			tallen(bay, k)
		end
	end
	for _, t in ipairs(cuts) do
		local edgeOfDoor = r.door and math.abs(math.abs(t - r.door[1]) - r.door[2] / 2) < 0.05
		if not edgeOfDoor then
			tallen(piece(f, "HallPier", face(r.a + dir * t)), k)
			if t > 0.5 and t < len - 0.5 then table.insert(piers, r.a + dir * t) end
		end
	end
	if r.door and r.door[3] then
		local portal = piece(f, "HallPortal", face(r.a + dir * r.door[1]))
		nameBoard(portal, r.door[3], r.door[4])
		if portal and portal:FindFirstChild("PortalRose") then light(portal.PortalRose, PAL.rose, 1.2, 16) end
	end
	return piers
end

local function roof(f, rf)
	-- (The kit's roof has its ridge along Z: turned a quarter for a hall whose ridge runs east-west.)
	local cf = CFrame.new(rf.cx, (rf.base or H) + 0.4, rf.cz) * (rf.alongZ and CFrame.new() or CFrame.Angles(0, math.pi / 2, 0))
	local m = piece(f, "HallRoof", cf)
	local mesh = m and m:FindFirstChild("HallRoof")
	if mesh then
		mesh.Size = Vector3.new(rf.span, rf.rise, rf.long)
		mesh.CFrame = cf * CFrame.new(0, rf.rise / 2, 0)
	end
end

-- A vault rib across the room at a pier, from capital to capital (span: the room's inside width).
local function rib(f, at, span, alongZ)
	local cf = CFrame.new(at) * (alongZ and CFrame.Angles(0, math.pi / 2, 0) or CFrame.new())
	local m = piece(f, "VaultRib", cf)
	local mesh = m and m:FindFirstChild("VaultRib")
	if mesh then
		local mid = mesh.CFrame
		mesh.Size = Vector3.new(span, mesh.Size.Y, mesh.Size.Z)
		mesh.CFrame = mid
	end
end

-- The old shell: its walls kept (hidden where the new bays stand in front of them), columns and sconces gone, the
-- floor, carpet, ceiling and the shared walls restyled to match. hidden(wall) says whether a wall is behind new bays,
-- and if part of it reaches on past them (into a wall shared with the next room), how far: that part gets a visible
-- copy.
local function restyle(hall, hidden)
	local function each(m)
		for _, c in ipairs(m:GetChildren()) do
			if c:IsA("BasePart") then
				if c.Name == "WallFill" then
					c:Destroy() -- (made by an earlier run: made again below)
				elseif c.Name == "Wall" then
					local behind, lo, hi = hidden(c)
					if behind then
						c.Transparency = 1
						if lo then
							local fill = c:Clone()
							fill.Name = "WallFill"
							fill.Transparency, fill.CanCollide, fill.Color, fill.Material = 0, false, PAL.stone, M.Slate
							fill.Size = Vector3.new(math.abs(hi.X - lo.X) + (hi.X == lo.X and c.Size.X or 0), c.Size.Y, math.abs(hi.Z - lo.Z) + (hi.Z == lo.Z and c.Size.Z or 0))
							fill.Position = Vector3.new((lo.X + hi.X) / 2, c.Position.Y, (lo.Z + hi.Z) / 2)
							fill.Parent = c.Parent
						end
					else
						c.Color, c.Material = PAL.stone, M.Slate
					end
				elseif c.Name == "Lintel" then
					c.Color, c.Material = PAL.stone, M.Slate
				elseif c.Name == "Sconce" or c.Name == "Flame" or c.Name == "DoorPillar" or c.Name == "HallSign" or c.Name == "Roof" or c.Name == "RoofSlab" then
					c:Destroy()
				elseif c.Name == "Column" then
					-- (Kept only along the Hall of Souls' wall with the Deep Wing, where there are no piers.)
					if math.abs(c.Position.Z - 181.6) < 0.2 and c.Position.X < -105 then
						c.Color, c.Material = PAL.stone, M.Slate
					else
						c:Destroy()
					end
				elseif c.Name == "Floor" then
					c.Color, c.Material = PAL.floor, M.Slate
				elseif c.Name == "Carpet" then
					c.Color, c.Material = PAL.carpet, M.Fabric
				elseif c.Name == "Ceiling" then
					c.Color, c.Material = PAL.ceiling, M.WoodPlanks
				end
			end
		end
	end
	each(hall)
	local deep = hall:FindFirstChild("DeepWing")
	if deep then each(deep) end
	-- (The Clockwork Wing keeps everything but its flat roof.)
	local clock = hall:FindFirstChild("ClockworkWing")
	local flat = clock and clock:FindFirstChild("Roof")
	if flat then flat:Destroy() end
end

-- The halls' stained glass (art/blender/stained_glass.py): a picture on the outer and inner face of a thin invisible
-- part laid over each glowing window, and one on the front of each rose over a door. The glowing shapes stay, unseen.
-- Hall of Souls: skulls and souls (its Clockwork Wing's taller windows, gears and clocks). Hall of Arms: shields and blades.
local function hallGlass(hallName, gothic)
	local LOOKS = {
		BestiaryHall = {
			short = { "rbxassetid://139895977478564", "rbxassetid://114667462839638" },
			tall = { "rbxassetid://131144147176910", "rbxassetid://131039237590363" },
			rose = "rbxassetid://122189143662826", light = C(150, 110, 255),
		},
		GunHall = {
			short = { "rbxassetid://93026551099440", "rbxassetid://75052860736781" },
			tall = {},
			rose = "rbxassetid://85202787113841", light = C(255, 150, 80),
		},
	}
	local look = LOOKS[hallName]
	local old = gothic:FindFirstChild("StainedGlass")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "StainedGlass"
	local function picture(pane, face, image)
		local surface = Instance.new("SurfaceGui")
		surface.Face = face
		surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surface.PixelsPerStud = 50
		surface.LightInfluence = 0
		surface.Brightness = 1
		surface.Parent = pane
		local label = Instance.new("ImageLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Image = image
		label.Parent = surface
	end
	local function sheet(cf, size)
		local pane = Instance.new("Part")
		pane.Name = "Window"
		pane.Size, pane.CFrame = size, cf
		pane.Transparency, pane.Anchored = 1, true
		pane.CanCollide, pane.CanQuery, pane.CanTouch, pane.CastShadow = false, false, false, false
		pane.Parent = folder
		return pane
	end
	local windows, roses = {}, {}
	for _, d in ipairs(gothic:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "HallGlass" then table.insert(windows, d) end
		if d:IsA("BasePart") and d.Name == "PortalRose" then table.insert(roses, d) end
	end
	table.sort(windows, function(a, b) return a.Position.X + a.Position.Z < b.Position.X + b.Position.Z end)
	local turn = {} -- (the two designs take turns along each wall)
	for _, p in ipairs(windows) do
		local kind = p.Size.Y > 8 and "tall" or "short"
		local out = p.CFrame.LookVector
		local wall = string.format("%d,%d", math.round(out.X * p.Position.X), math.round(out.Z * p.Position.Z))
		turn[wall] = (turn[wall] or 0) + 1
		local image = look[kind][turn[wall] % 2 + 1]
		p.Transparency = 1
		local pane = sheet(p.CFrame, Vector3.new(p.Size.X, p.Size.Y, p.Size.Z + 0.08))
		picture(pane, Enum.NormalId.Front, image)
		picture(pane, Enum.NormalId.Back, image)
	end
	for _, p in ipairs(roses) do
		p.Transparency = 1
		local glow = p:FindFirstChildOfClass("PointLight")
		if glow then glow.Color, glow.Brightness = look.light, 0.8 end
		picture(sheet(p.CFrame * CFrame.new(0, 0, -0.12), Vector3.new(4.8, 4.8, 0.02)), Enum.NormalId.Front, look.rose)
	end
	folder.Parent = gothic
end

function B.build()
	local done = {}
	for _, h in ipairs(HALLS) do
		local hall = L:FindFirstChild(h.hall)
		if not hall then
			warn("no " .. h.hall)
			continue
		end
		local old = hall:FindFirstChild("Gothic")
		if old then old:Destroy() end
		local f = Instance.new("Folder")
		f.Name = "Gothic"
		local ribPiers = {}
		for _, r in ipairs(h.runs) do
			local piers = run(f, r)
			if r.ribs then
				for _, p in ipairs(piers) do table.insert(ribPiers, { p, r.deep }) end
			end
		end
		-- Ribs across the room at the piers of the wall marked ribs.
		for _, rp in ipairs(ribPiers) do
			local p, deep = rp[1], rp[2]
			if h.ribAcrossZ and not deep then
				local z1, z2 = h.ribAcrossZ.z1, h.ribAcrossZ.z2
				rib(f, Vector3.new(p.X, 0, (z1 + z2) / 2), z2 - z1 - 2.7, true)
			else
				local a = h.ribAcross
				rib(f, Vector3.new((a.x1 + a.x2) / 2, 0, p.Z), a.x2 - a.x1 - 2.7, false)
			end
		end
		for _, rf in ipairs(h.roofs) do roof(f, rf) end
		for _, at in ipairs(h.chandeliers) do
			local m = piece(f, "Chandelier", CFrame.new(at))
			if m and m:FindFirstChild("CandleFlames") then light(m.CandleFlames, PAL.candle, 1.6, 26) end
		end
		for _, bn in ipairs(h.banners) do
			piece(f, "Banner", CFrame.lookAt(bn[1], bn[1] + bn[2]))
		end
		f.Parent = hall
		hallGlass(h.hall, f)
		-- Hide the old walls the new bays now stand in front of (the walls along an outside run).
		restyle(hall, function(w)
			for _, r in ipairs(h.runs) do
				if r.out then continue end -- (walls the bays stand outside of stay as they are)
				local dir = (r.b - r.a).Unit
				local rel = w.Position - r.a
				local across = rel - dir * rel:Dot(dir)
				local t = rel:Dot(dir)
				local len = (r.b - r.a).Magnitude
				if (across * Vector3.new(1, 0, 1)).Magnitude < 1.5 and t > -1 and t < len + 1 then
					-- (How far the wall reaches along the run, past either end of it.)
					local half = math.abs((w.Size * Vector3.new(dir.X, 0, dir.Z)).Magnitude) / 2
					if t - half < -1.5 then return true, r.a + dir * (t - half), r.a end
					if t + half > len + 1.5 then return true, r.b, r.a + dir * (t + half) end
					return true
				end
			end
			return false
		end)
		table.insert(done, h.hall .. ": " .. #f:GetChildren() .. " pieces")
	end
	return table.concat(done, ", ")
end

return B
