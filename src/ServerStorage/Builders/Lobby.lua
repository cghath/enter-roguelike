-- Dresses round the outside of the lobby's courtyard (see Courtyard.lua, which builds the yard itself): a ring of
-- dead forest (ServerStorage.LobbyKit's DeadTree) and rolling hills, the ground carried on past the walls, and a big
-- moon hanging low over the Spire. (The lobby's fog, which hides where the world ends, is set by GClient's
-- lob.lobbyLight.)
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(), after Courtyard.lua. It first
-- deletes what it built before (Workspace.Lobby.Decor.Dressing), so it can be run again.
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

-- The ring of dead forest, the hills and the ground past the field.
local function surroundings(f, rng)
	part(f, "OuterGround", Vector3.new(1000, 1, 640), CFrame.new(0, -1.3, 380), PAL.ground, M.Grass)
	-- Keep clear of the courtyard and its walls (and of the dungeon, north of z 60).
	local keepOut = { { -162, 144, 48, 288 } }
	local function clear(x, z)
		for _, b in ipairs(keepOut) do
			if x > b[1] and x < b[2] and z > b[3] and z < b[4] then return false end
		end
		return true
	end
	local tree = game:GetService("ServerStorage").LobbyKit.DeadTree
	local trees = 0
	for _ = 1, 400 do
		if trees >= 70 then break end
		local x, z = rng:NextNumber(-330, 330), rng:NextNumber(70, 480)
		if clear(x, z) then
			local t = tree:Clone()
			t:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * (tree:GetPivot() - tree:GetPivot().Position))
			t:ScaleTo(rng:NextNumber(0.9, 1.8))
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
		local r = rng:NextNumber(280, 350)
		local x, z = math.cos(a) * r, 170 + math.sin(a) * r
		if z > 95 then
			local w = rng:NextNumber(90, 150)
			part(f, "Hill", Vector3.new(w, rng:NextNumber(30, 60), w * rng:NextNumber(0.5, 0.8)), CFrame.new(x, -4, z) * CFrame.Angles(0, -a, 0), PAL.hill, M.Grass, { shape = Enum.PartType.Ball })
		end
	end
	-- The moon, big and low over the Spire (north).
	local sky = game.Lighting:FindFirstChildOfClass("Sky")
	if sky then sky.MoonAngularSize = 20 end
	game.Lighting.GeographicLatitude = -45
	return trees
end

function B.build()
	local decor = workspace:WaitForChild("Lobby"):WaitForChild("Decor")
	local old = decor:FindFirstChild("Dressing")
	if old then old:Destroy() end
	local f = Instance.new("Folder")
	f.Name = "Dressing"
	local rng = Random.new(1031)
	local trees = surroundings(f, rng)
	f.Parent = decor
	local n = 0
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("BasePart") then n += 1 end
	end
	return trees .. " trees, " .. n .. " parts"
end

return B
