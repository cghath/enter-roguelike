-- Dresses the lobby (the graveyard): a ring of dead forest and rolling hills around it, the ground carried on past
-- the field, a big moon hanging low over the portals, and more to the landmarks: the portals get pointed arches with
-- a skull keystone, braziers on their pillars, runestones round their circles and drifting souls; the mausoleum gets
-- a glowing doorway, soul-fire braziers, urns and ivy. (The lobby's fog, which hides where the world ends, is set by
-- GClient's lob.lobbyLight.)
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what it
-- built before (Workspace.Lobby.Decor.Dressing), so it can be run again.
local B = {}

local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
local PAL = {
	ground = Color3.fromRGB(28, 36, 30), hill = Color3.fromRGB(24, 30, 28), stone = Color3.fromRGB(92, 88, 102),
	stoneDark = Color3.fromRGB(62, 58, 70), iron = Color3.fromRGB(46, 42, 48), soul = Color3.fromRGB(110, 255, 170),
	ivy = Color3.fromRGB(46, 74, 44), urn = Color3.fromRGB(120, 96, 80), bone = Color3.fromRGB(214, 206, 186),
}

-- A part. opts: shape, t (transparency), solid, class.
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
	p.CanQuery, p.CanTouch = false, false
	p.CastShadow = opts.shadow == true
	if opts.t then p.Transparency = opts.t end
	p.Parent = parent
	return p
end

-- Fire that burns on its own (Roblox's Fire: animated, and no light).
local function fire(at, color, size)
	local f = Instance.new("Fire")
	f.Color = color
	f.SecondaryColor = color:Lerp(Color3.new(1, 1, 1), 0.5)
	f.Size = size
	f.Heat = 6
	f.Parent = at
	return f
end

-- Souls drifting up from a part (its +X when stood on end, so pass the face).
local function souls(at, color, face, rate)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Souls"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1.8, 3)
	e.Rate = rate
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(20, 20)
	e.RotSpeed = NumberRange.new(-90, 90)
	e.EmissionDirection = face
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Parent = at
	return e
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

-- A brazier: an iron bowl on a short stand, burning.
local function brazier(parent, pos, color)
	part(parent, "BrazierStand", Vector3.new(0.6, 2.4, 0.6), CFrame.new(pos + Vector3.new(0, 1.2, 0)), PAL.iron, M.Metal)
	local bowl = part(parent, "BrazierBowl", Vector3.new(0.9, 2.2, 2.2), CFrame.new(pos + Vector3.new(0, 2.6, 0)) * UPRIGHT, PAL.iron, M.Metal, { shape = Enum.PartType.Cylinder })
	part(parent, "BrazierCoals", Vector3.new(0.3, 1.8, 1.8), CFrame.new(pos + Vector3.new(0, 3.05, 0)) * UPRIGHT, color, M.Neon, { shape = Enum.PartType.Cylinder })
	fire(bowl, color, 4)
end

-- The ring of dead forest, the hills and the ground past the field.
local function surroundings(f, rng)
	local decor = workspace.Lobby.Decor
	part(f, "OuterGround", Vector3.new(1000, 1, 640), CFrame.new(0, -1.3, 380), PAL.ground, M.Grass)
	-- Keep clear of the buildings, paths and the fenced graveyard (and of the dungeon, north of z 60).
	local keepOut = { { -72, 72, 108, 234 } }
	for _, name in ipairs({ "BestiaryHall", "GunHall" }) do
		local m = workspace.Lobby:FindFirstChild(name)
		if m then
			local cf, size = m:GetBoundingBox()
			table.insert(keepOut, { cf.X - size.X / 2 - 10, cf.X + size.X / 2 + 10, cf.Z - size.Z / 2 - 10, cf.Z + size.Z / 2 + 10 })
		end
	end
	table.insert(keepOut, { -80, -30, 155, 177 }) -- the path west to the Hall of Souls
	local function clear(x, z)
		for _, b in ipairs(keepOut) do
			if x > b[1] and x < b[2] and z > b[3] and z < b[4] then return false end
		end
		return true
	end
	local tree = decor:FindFirstChild("DeadTree")
	local trees = 0
	for _ = 1, 400 do
		if trees >= 70 then break end
		local x, z = rng:NextNumber(-280, 280), rng:NextNumber(80, 440)
		if clear(x, z) then
			local t = tree:Clone()
			t:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * (tree:GetPivot() - tree:GetPivot().Position))
			t:ScaleTo(rng:NextNumber(1, 2.3))
			-- (Sat on the ground after scaling.)
			local cf, size = t:GetBoundingBox()
			t:PivotTo(t:GetPivot() + Vector3.new(0, size.Y / 2 - cf.Y - 0.2, 0))
			for _, p in ipairs(t:GetDescendants()) do
				if p:IsA("BasePart") then
					p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
				end
			end
			t.Parent = f
			trees += 1
			-- Now and then a lone gravestone among them.
			if rng:NextNumber() < 0.25 then
				part(f, "OldStone", Vector3.new(2.2, 3, 0.6), CFrame.new(x + rng:NextNumber(-5, 5), 1.2, z + rng:NextNumber(-5, 5)) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 3), rng:NextNumber(-0.2, 0.2)),
					PAL.stoneDark, M.Slate)
			end
		end
	end
	-- Hills on every side but the dungeon's, far enough out that the fog turns them to shapes.
	for k = 0, 17 do
		local a = math.rad(k * 20 + rng:NextNumber(-6, 6))
		local r = rng:NextNumber(230, 300)
		local x, z = math.cos(a) * r, 190 + math.sin(a) * r
		if z > 95 then
			local w = rng:NextNumber(90, 150)
			part(f, "Hill", Vector3.new(w, rng:NextNumber(30, 60), w * rng:NextNumber(0.5, 0.8)), CFrame.new(x, -4, z) * CFrame.Angles(0, -a, 0), PAL.hill, M.Grass, { shape = Enum.PartType.Ball })
		end
	end
	-- The moon, big and low over the portals (north).
	local sky = game.Lighting:FindFirstChildOfClass("Sky")
	if sky then sky.MoonAngularSize = 20 end
	game.Lighting.GeographicLatitude = -45
	return trees
end

-- The portals: pointed arches with a skull keystone, braziers, runestones and drifting souls.
local function portals(f)
	for _, portal in ipairs(workspace.Lobby.Portals:GetChildren()) do
		local glow = portal:FindFirstChild("ArchGlow")
		local top = portal:FindFirstChild("ArchTop")
		local pad = portal:FindFirstChild("Pad")
		if glow and top and pad then
			local color = glow.Color
			local cx, z = top.Position.X, top.Position.Z
			local y = top.Position.Y + top.Size.Y / 2
			-- The point of the arch: two wedges meeting over the middle.
			for _, side in ipairs({ -1, 1 }) do
				part(f, "ArchPeak", Vector3.new(top.Size.Z, 3, top.Size.X / 2), CFrame.new(cx + side * top.Size.X / 4, y + 1.5, z) * CFrame.Angles(0, -side * math.pi / 2, 0), -- (tall end in the middle)
					PAL.stone, M.Slate, { class = "WedgePart" })
			end
			-- The skull keystone, its eyes the portal's colour.
			part(f, "Keystone", Vector3.new(2.2, 2.2, 2.4), CFrame.new(cx, y + 1.4, z + 0.2), PAL.bone, M.SmoothPlastic, { shape = Enum.PartType.Ball })
			for _, side in ipairs({ -0.45, 0.45 }) do
				part(f, "SkullEye", Vector3.new(0.5, 0.5, 0.3), CFrame.new(cx + side, y + 1.55, z + 1.35), color, M.Neon)
			end
			-- Braziers on the pillars.
			for _, pillar in ipairs(portal:GetChildren()) do
				if pillar.Name == "ArchPillar" then
					local p = pillar.Position
					local bowl = part(f, "PillarBowl", Vector3.new(0.8, 2.4, 2.4), CFrame.new(p.X, top.Position.Y + top.Size.Y / 2 + 0.4, p.Z) * UPRIGHT, PAL.iron, M.Metal, { shape = Enum.PartType.Cylinder })
					fire(bowl, color, 3.5)
				end
			end
			-- Souls swirling up through the arch, and rising off the circle.
			souls(glow, color, Enum.NormalId.Top, 10)
			souls(pad, color, Enum.NormalId.Right, 14) -- (the pad is a cylinder on its side: its +X is up)
			-- Runestones round the circle, each with a glowing mark facing in.
			local c = pad.Position
			local r = pad.Size.Y / 2 + 1.8
			for k = 0, 5 do
				local a = math.rad(k * 60 + 30)
				local spot = Vector3.new(c.X + math.cos(a) * r, 0, c.Z + math.sin(a) * r)
				local face = CFrame.lookAt(spot + Vector3.new(0, 1.3, 0), Vector3.new(c.X, 1.3, c.Z))
				part(f, "Runestone", Vector3.new(1.3, 2.6, 0.7), face * CFrame.Angles(0, 0, (k % 2 == 0 and 0.06 or -0.05)), PAL.stoneDark, M.Slate)
				part(f, "Rune", Vector3.new(0.5, 1.2, 0.08), face * CFrame.new(0, 0.1, -0.38), color, M.Neon)
			end
		end
	end
end

-- The mausoleum: a glowing doorway, soul-fire braziers, urns and ivy.
local function mausoleum(f, rng)
	local m = workspace.Lobby.Decor:FindFirstChild("Mausoleum")
	if not m then return end
	local back = m:FindFirstChild("Back")
	local base = m:FindFirstChild("Base")
	local cx, front = base.Position.X, base.Position.Z + base.Size.Z / 2
	-- The doorway: a dark way down with a faint purple glow round its edge, and souls drifting out of it.
	local doorZ = back.Position.Z + back.Size.Z / 2 + 0.15
	local door = part(f, "DoorDark", Vector3.new(9.6, 8, 0.2), CFrame.new(cx, 5, doorZ), Color3.fromRGB(22, 10, 36), M.SmoothPlastic)
	for _, edge in ipairs({ { Vector3.new(9.6, 0.25, 0.1), Vector3.new(0, 3.9, 0) }, { Vector3.new(0.25, 8, 0.1), Vector3.new(-4.7, 0, 0) }, { Vector3.new(0.25, 8, 0.1), Vector3.new(4.7, 0, 0) } }) do
		part(f, "DoorGlow", edge[1], CFrame.new(cx, 5, doorZ + 0.12) + edge[2], Color3.fromRGB(150, 90, 255), M.Neon, { t = 0.3 })
	end
	part(f, "DoorHaze", Vector3.new(9, 7.4, 0.1), CFrame.new(cx, 4.8, doorZ + 0.14), Color3.fromRGB(120, 70, 220), M.Neon, { t = 0.88 })
	souls(door, Color3.fromRGB(190, 150, 255), Enum.NormalId.Front, 6)
	part(f, "DoorFrame", Vector3.new(10.6, 0.8, 0.5), CFrame.new(cx, 9.2, back.Position.Z + back.Size.Z / 2 + 0.3), PAL.stone, M.Slate)
	for _, side in ipairs({ -1, 1 }) do
		brazier(f, Vector3.new(cx + side * 9.2, 0, front - 0.6), PAL.soul) -- (clear of the portals' runestones)
		-- Urns on the base's front corners.
		local u = Vector3.new(cx + side * 7.4, 1, front - 0.6)
		part(f, "Urn", Vector3.new(1.4, 1.6, 1.4), CFrame.new(u + Vector3.new(0, 0.8, 0)), PAL.urn, M.Slate, { shape = Enum.PartType.Ball })
		part(f, "UrnNeck", Vector3.new(0.6, 0.8, 0.8), CFrame.new(u + Vector3.new(0, 1.8, 0)) * UPRIGHT, PAL.urn, M.Slate, { shape = Enum.PartType.Cylinder })
		-- Ivy climbing the sides.
		local s = m:FindFirstChild("Side")
		for _ = 1, 9 do
			local h = rng:NextNumber(1, 8)
			part(f, "Ivy", Vector3.new(0.2, rng:NextNumber(1, 2.4), rng:NextNumber(1.2, 2.6)),
				CFrame.new(cx + side * (s.Size.X / 2 + math.abs(s.Position.X - cx)) + side * 0.12, h, s.Position.Z + rng:NextNumber(-3.5, 3.5)), PAL.ivy:Lerp(Color3.fromRGB(70, 100, 60), rng:NextNumber()), M.Grass)
		end
	end
end

function B.build()
	local decor = workspace:WaitForChild("Lobby"):WaitForChild("Decor")
	local old = decor:FindFirstChild("Dressing")
	if old then old:Destroy() end
	local f = Instance.new("Folder")
	f.Name = "Dressing"
	local rng = Random.new(1031)
	local trees = surroundings(f, rng)
	portals(f)
	mausoleum(f, rng)
	f.Parent = decor
	local n = 0
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("BasePart") then n += 1 end
	end
	return trees .. " trees, " .. n .. " parts"
end

return B
