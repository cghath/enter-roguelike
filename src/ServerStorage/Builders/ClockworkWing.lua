-- Builds the Clockwork Wing of the Hall of Souls (Workspace.Lobby.BestiaryHall.ClockworkWing): a wood-and-brass
-- hall behind the Deep Wing, through a doorway in its back wall, holding the Clockwork Belfry's creatures: the
-- Cogling and Windup Soldier down the west side, the Cuckoo on the east, the Grand Automaton on a dais at the back
-- under a great clock on the wall. Each display is what the client's Bestiary code looks for: a Show_<kind> statue
-- and a Plaque_<kind> (Title and Info) in Lobby.Bestiary, the same as the other wings', copied from theirs.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). Run again, it replaces
-- what it built (the Deep Wing's old back wall, once taken out for the doorway, stays out).
local B = {}

local SS = game:GetService("ServerStorage")
local lobby = workspace:WaitForChild("Lobby")
local hall = lobby:WaitForChild("BestiaryHall")
local deep = hall:WaitForChild("DeepWing")
local bestiary = lobby:WaitForChild("Bestiary")
local KIT = SS:FindFirstChild("ClockworkKit")
local M = Enum.Material
local C = Color3.fromRGB
local PAL = { wood = C(120, 78, 50), woodDark = C(70, 44, 30), brass = C(200, 152, 74), brassDark = C(122, 88, 44), carpet = C(92, 30, 44), amber = C(255, 200, 130) }

-- The wing's box: from the Deep Wing's back wall (z 225) to z 261, between walls at x -137 and -101, and taller than
-- the Deep Wing (H), so the great clock shows over the Automaton.
local X0, X1, Z0, Z1, H = -137, -101, 225, 261, 26
local MID = (X0 + X1) / 2

local function part(parent, name, size, cf, color, material, solid)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = solid == true, solid == true, false
	p.CastShadow = solid == true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A kit piece (see Builders/Clockwork), scale times its own size, inside a Model so it can turn as one: spin is
-- radians a second about the world axis `axis` (the client turns models with a Spin attribute, as the belfry's).
local function kit(parent, name, cf, scale, spin, axis)
	local src = KIT and KIT:FindFirstChild(name)
	if not src then return nil end
	local m = Instance.new("Model")
	m.Name = name
	local p = src:Clone()
	p.Size = src.Size * scale
	p.CFrame = CFrame.new()
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = m
	m.PrimaryPart = p
	m.WorldPivot = CFrame.new()
	m:PivotTo(cf)
	if spin then
		m:SetAttribute("Spin", spin)
		if axis then m:SetAttribute("SpinAxis", axis) end
	end
	m.Parent = parent
	return m
end

-- A lamp: the kit's lantern standing on the floor, lit.
local function lamp(parent, x, z)
	kit(parent, "Lamp", CFrame.new(x, 1.2, z), 1.2)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = PAL.amber, 18, 1, false
	local glow = part(parent, "LampLight", Vector3.one * 0.2, CFrame.new(x, 1.9, z), PAL.amber, M.Neon)
	glow.Transparency = 1
	l.Parent = glow
end

-- A display: a statue of kind on a pedestal at (x, z) facing `facing`, and its plaque on a lectern copied from the
-- Deep Wing's (from: the kind whose plaque faces the same way), offset toward the aisle.
local function display(kind, x, z, facing, from, title, info, statueScale)
	for _, n in ipairs({ "Show_" .. kind, "Plaque_" .. kind }) do
		local old = bestiary:FindFirstChild(n)
		if old then old:Destroy() end
	end
	local boss = kind == "automaton"
	local pedestal = part(bestiary, "Pedestal", boss and Vector3.new(9, 1.4, 9) or Vector3.new(5.5, 1, 5.5), CFrame.new(x, boss and 0.7 or 0.5, z), C(120, 116, 140), M.Marble, true)
	pedestal:SetAttribute("Wing", "Clockwork")
	local statue = SS.EnemyModels[kind]:Clone()
	statue.Name = "Show_" .. kind
	if statueScale then statue:ScaleTo(statue:GetScale() * statueScale) end
	local top = pedestal.Position.Y + pedestal.Size.Y / 2
	statue:PivotTo(CFrame.lookAt(Vector3.new(x, top + 3, z), Vector3.new(x, top + 3, z) + facing))
	-- (Then stood on the pedestal: its lowest point on the pedestal's top.)
	local box, size = statue:GetBoundingBox()
	statue:PivotTo(statue:GetPivot() + Vector3.new(0, top - (box.Position.Y - size.Y / 2), 0))
	statue.Parent = bestiary
	local src = bestiary["Plaque_" .. from]
	local plaque = src:Clone()
	plaque.Name = "Plaque_" .. kind
	local spot = Vector3.new(x, 0, z) + facing * (boss and 7 or 5.2)
	plaque.CFrame = CFrame.new(spot.X, src.Position.Y, spot.Z) * src.CFrame.Rotation
	plaque:SetAttribute("Title", title)
	plaque:SetAttribute("Info", info)
	plaque.Parent = bestiary
	local stand = deep:FindFirstChild("LecternStand"):Clone()
	stand.Position = Vector3.new(spot.X, stand.Position.Y, spot.Z)
	stand.Parent = hall.ClockworkWing
end

function B.build()
	local old = hall:FindFirstChild("ClockworkWing")
	if old then old:Destroy() end
	for _, p in ipairs(bestiary:GetChildren()) do
		if p.Name == "Pedestal" and p:GetAttribute("Wing") == "Clockwork" then p:Destroy() end
	end
	local wing = Instance.new("Model")
	wing.Name = "ClockworkWing"
	wing.Parent = hall
	-- Out with the Deep Wing's back wall (the doorway goes in it) and the dead tree that stood where the wing goes.
	for _, w in ipairs(deep:GetChildren()) do
		if w.Name == "Wall" and math.abs(w.Position.Z - Z0) < 1 then w:Destroy() end
	end
	for _, m in ipairs(lobby:GetDescendants()) do
		if m:IsA("Model") and m.Name == "DeadTree" then
			local p = m:GetPivot().Position
			if p.X > X0 - 4 and p.X < X1 + 4 and p.Z > Z0 - 2 and p.Z < Z1 + 6 then m:Destroy() end
		end
	end

	-- The back wall of the Deep Wing again, in the look of its side walls, with a doorway 8 wide in its middle.
	local look = deep:FindFirstChild("Wall")
	local stone, stoneMat = look and look.Color or C(88, 84, 100), look and look.Material or M.Slate
	local door = 8
	for _, s in ipairs({ -1, 1 }) do
		local w = (X1 - X0 + 2 - door) / 2
		part(wing, "Wall", Vector3.new(w, H, 2), CFrame.new(MID + s * (door / 2 + w / 2), H / 2, Z0), stone, stoneMat, true)
	end
	part(wing, "Lintel", Vector3.new(door, H - 11, 2), CFrame.new(MID, 11 + (H - 11) / 2, Z0), stone, stoneMat, true)
	part(wing, "DoorFrame", Vector3.new(door + 1.2, 0.8, 2.4), CFrame.new(MID, 11, Z0), PAL.brassDark, M.Metal)
	for _, s in ipairs({ -1, 1 }) do
		part(wing, "DoorPost", Vector3.new(0.6, 11, 2.4), CFrame.new(MID + s * (door / 2 + 0.3), 5.5, Z0), PAL.brassDark, M.Metal)
	end
	-- A gear turning over the doorway, on the Deep Wing's side (stood upright: the kit's gear lies flat).
	local g = kit(wing, "Gear", CFrame.new(MID, 12.9, Z0 - 1.4) * CFrame.Angles(math.rad(90), 0, 0), 0.32, 0.4, Vector3.zAxis)
	if g then g.Name = "DoorGear" end
	-- Its sign above that, facing into the Deep Wing (a copy of the wing signs there).
	local sign = deep:FindFirstChild("WingSign"):Clone()
	sign.CFrame = CFrame.lookAt(Vector3.new(MID, 16.2, Z0 - 1.15), Vector3.new(MID, 16.2, Z0 - 10))
	sign:FindFirstChildWhichIsA("TextLabel", true).Text = "THE CLOCKWORK BELFRY"
	sign.Parent = wing

	-- Floor, walls, ceiling and roof.
	local depth = Z1 - Z0
	local zMid = (Z0 + Z1) / 2
	part(wing, "Floor", Vector3.new(X1 - X0, 1, depth), CFrame.new(MID, -0.4, zMid), PAL.woodDark, M.WoodPlanks, true)
	for i = 0, 5 do
		for j = 0, 5 do
			local tone = (i + j) % 2 == 0 and PAL.wood or PAL.wood:Lerp(PAL.woodDark, 0.4)
			part(wing, "Parquet", Vector3.new((X1 - X0) / 6 - 0.1, 0.1, depth / 6 - 0.1), CFrame.new(X0 + (i + 0.5) * (X1 - X0) / 6, 0.12, Z0 + (j + 0.5) * depth / 6), tone, M.WoodPlanks)
		end
	end
	part(wing, "Carpet", Vector3.new(6, 0.12, depth - 8), CFrame.new(MID, 0.2, Z0 + (depth - 8) / 2), C(92, 30, 44), M.Fabric)
	for _, s in ipairs({ -1, 1 }) do
		part(wing, "Wall", Vector3.new(2, H, depth + 2), CFrame.new(s < 0 and X0 or X1, H / 2, zMid), PAL.woodDark, M.WoodPlanks, true)
		part(wing, "WallTrim", Vector3.new(2.3, 1.2, depth), CFrame.new(s < 0 and X0 or X1, 0.6, zMid), PAL.brassDark, M.Metal)
		part(wing, "WallRail", Vector3.new(2.3, 0.5, depth), CFrame.new(s < 0 and X0 or X1, 7.5, zMid), PAL.brass, M.Metal)
	end
	part(wing, "Wall", Vector3.new(X1 - X0 + 2, H, 2), CFrame.new(MID, H / 2, Z1), PAL.woodDark, M.WoodPlanks, true)
	part(wing, "Ceiling", Vector3.new(X1 - X0, 1, depth), CFrame.new(MID, H + 0.5, zMid), PAL.woodDark, M.Wood)
	part(wing, "Roof", Vector3.new(X1 - X0 + 2, 1.5, depth + 2), CFrame.new(MID, H + 1.8, zMid), C(58, 54, 68), M.Slate)
	-- Gears turning on the side walls, meshing big and small, each the other way round to the next.
	for k, z in ipairs({ 233, 238.1, 243.2 }) do
		local big = k == 2
		for _, side in ipairs({ { X0 + 1.2, 1 }, { X1 - 1.2, -1 } }) do
			local turn = (big and -0.25 or 0.37) * side[2]
			kit(wing, "Gear", CFrame.new(side[1], 15, z) * CFrame.Angles(0, 0, math.rad(90)), big and 0.62 or 0.42, turn, Vector3.xAxis)
		end
	end
	-- The great clock on the back wall over the dais, facing the room, its hands turning (fast, for the show).
	-- (The face lies flat in the kit, its 12 o'clock toward -Z: stood up, its top faces the room and 12 points up.)
	local s = 1.1
	local face = CFrame.fromMatrix(Vector3.new(MID, 19.6, Z1 - 1.1), Vector3.new(-1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(0, -1, 0))
	kit(wing, "ClockFace", face, s)
	for _, hand in ipairs({ { "HourHand", 10 * 30, 0.1, 0.03 }, { "MinuteHand", 10 * 6, 0.2, 0.36 } }) do
		local src = KIT and KIT:FindFirstChild(hand[1])
		if src then
			-- (Hung by its hub so it turns about it, clockwise as seen from the room.)
			local hub = face * CFrame.new(0, 0.25 * s + hand[3] * s, 0) * CFrame.Angles(0, -math.rad(hand[2]), 0)
			local m = kit(wing, hand[1], hub * CFrame.new(0, 0, -src.Size.Z * s * 0.35), s)
			m.WorldPivot = hub
			m:SetAttribute("Spin", hand[4])
			m:SetAttribute("SpinAxis", Vector3.zAxis)
		end
	end
	part(wing, "ClockHub", Vector3.new(0.5, 1, 1), face * CFrame.new(0, 0.5 * s, 0) * CFrame.Angles(0, 0, math.rad(90)), PAL.brass, M.Metal).Shape = Enum.PartType.Cylinder
	-- Warm light from up in the rafters, and lamps on the floor.
	for _, z in ipairs({ 232, 247 }) do
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = PAL.amber, 34, 0.7, true
		local glow = part(wing, "RafterLight", Vector3.one * 0.2, CFrame.new(MID, H - 4, z), PAL.amber, M.Neon)
		glow.Transparency = 1
		l.Parent = glow
	end
	for _, c in ipairs({ { X0 + 3, Z0 + 3 }, { X1 - 3, Z0 + 3 }, { X0 + 3, Z1 - 3 }, { X1 - 3, Z1 - 3 }, { MID - 6, 250 }, { MID + 6, 250 } }) do
		lamp(wing, c[1], c[2])
	end

	-- The displays.
	display("cogling", -131, 233, Vector3.new(1, 0, 0), "chorister", "COGLING", "Scurries about spinning out curling cogs. Possess it: Gear spin")
	display("soldier", -131, 244, Vector3.new(1, 0, 0), "chorister", "WINDUP SOLDIER", "Marches and fires bursts till its spring runs down. Possess it: Clockwork rifle")
	display("cuckoo", -107, 238, Vector3.new(-1, 0, 0), "golem", "CUCKOO", "Stops time: its shots hang, then all fly at once. Possess it: Frozen call")
	display("automaton", MID, 254, Vector3.new(0, 0, -1), "eclipse", "THE GRAND AUTOMATON", "The top of the spire. Clock hands of bullets, stopped time and midnight", 0.75)
	return "built"
end

return B
