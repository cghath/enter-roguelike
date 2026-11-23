-- Dresses floor 1, the Crypt, which was built by hand in Studio before the other floors had builders: new
-- candles in every room's corners, more varied floor tiles (some cracked or broken), moss along the walls,
-- stains, worn rugs, cobwebs in the corners and a warm pool of light on the floor under every candle and sconce.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what it
-- built before (each room's "Dressing" folder), so it can be run again. (The plain corner candles it replaces are
-- deleted the first time; the tiles keep their first colour in a BaseColor attribute, so recolouring doesn't drift.)
-- Order: Rock, then this, then Candles, Doors and Atmosphere, then CryptPolish and CryptKit. This makes its light pools and
-- moss afresh at full strength, so run CryptPolish again after running this again.
local B = {}

local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
local PAL = {
	wax = Color3.fromRGB(226, 204, 150), waxDark = Color3.fromRGB(196, 170, 118), wick = Color3.fromRGB(30, 24, 22),
	flame = Color3.fromRGB(255, 160, 80), core = Color3.fromRGB(255, 236, 170), iron = Color3.fromRGB(46, 42, 48),
	glow = Color3.fromRGB(255, 150, 70), crack = Color3.fromRGB(28, 24, 34), moss = Color3.fromRGB(64, 92, 56),
	mossLight = Color3.fromRGB(92, 120, 70), stain = Color3.fromRGB(70, 24, 28), soot = Color3.fromRGB(24, 20, 26),
	rug = Color3.fromRGB(110, 28, 40), rugEdge = Color3.fromRGB(190, 150, 70), web = Color3.fromRGB(225, 225, 235),
	tileLight = Color3.fromRGB(122, 116, 134), tileDark = Color3.fromRGB(64, 60, 74),
}
-- Rugs: room id -> { x, z (from the room's middle), width, length, turned }.
local RUGS = {
	start = { 0, 2, 7, 26, false },
	hall = { 0, 6, 8, 30, false },
	crypt = { 0, 14, 10, 34, false },
	chapel = { 0, 8, 7, 34, false },
}

-- A part. opts: shape, t (transparency).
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
	-- (Scenery only: players walk through it and bullets fly over it.)
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	if opts.t then p.Transparency = opts.t end
	p.Parent = parent
	return p
end
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- (a cylinder's length runs along X; this stands it up)
local function disc(parent, name, diameter, height, pos, color, material, t)
	return part(parent, name, Vector3.new(height, diameter, diameter), CFrame.new(pos) * UPRIGHT, color, material, { shape = Enum.PartType.Cylinder, t = t })
end

-- A warm pool of light on the floor: faint glowing discs, one inside the other, so it's brightest in the middle
-- and fades out. (No real light, so it doesn't count toward Roblox's limit.)
local function lightPool(parent, pos, diameter)
	for k, step in ipairs({ { 1, 0.965 }, { 0.68, 0.95 }, { 0.38, 0.93 } }) do
		disc(parent, "LightPool", diameter * step[1], 0.03, Vector3.new(pos.X, 0.12 + k * 0.005, pos.Z), PAL.glow, M.Neon, step[2])
	end
end

-- One candle: wax with a melted lip and drips, a puddle at its foot, a wick and a teardrop flame with a halo.
local function candle(parent, pos, h, rng, lit)
	local w = rng:NextNumber(0.42, 0.55)
	local base = pos.Y
	disc(parent, "Puddle", w * 2.1, 0.06, pos + Vector3.new(rng:NextNumber(-0.1, 0.1), 0.03, rng:NextNumber(-0.1, 0.1)), PAL.waxDark, M.SmoothPlastic)
	disc(parent, "Wax", w, h, pos + Vector3.new(0, h / 2, 0), PAL.wax:Lerp(PAL.waxDark, rng:NextNumber(0, 0.4)), M.SmoothPlastic)
	disc(parent, "Lip", w * 1.18, 0.14, pos + Vector3.new(0, h - 0.12, 0), PAL.wax, M.SmoothPlastic)
	for _ = 1, rng:NextInteger(1, 3) do
		local a = rng:NextNumber(0, math.pi * 2)
		local len = rng:NextNumber(0.3, h * 0.6)
		local side = Vector3.new(math.cos(a), 0, math.sin(a)) * (w / 2 + 0.02)
		part(parent, "Drip", Vector3.new(0.1, len, 0.1), CFrame.new(pos + side + Vector3.new(0, h - 0.1 - len / 2, 0)), PAL.wax, M.SmoothPlastic)
	end
	part(parent, "Wick", Vector3.new(0.06, 0.16, 0.06), CFrame.new(pos + Vector3.new(0, h + 0.06, 0)), PAL.wick, M.SmoothPlastic)
	local flame = part(parent, "Flame", Vector3.one * 0.26, CFrame.new(pos + Vector3.new(0, h + 0.3, 0)), PAL.flame, M.Neon, { shape = Enum.PartType.Ball })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1.9, 1)
	mesh.Parent = flame
	part(parent, "Core", Vector3.one * 0.13, CFrame.new(pos + Vector3.new(0, h + 0.24, 0)), PAL.core, M.Neon, { shape = Enum.PartType.Ball })
	part(parent, "Halo", Vector3.one * 0.9, CFrame.new(pos + Vector3.new(0, h + 0.3, 0)), PAL.glow, M.Neon, { shape = Enum.PartType.Ball, t = 0.88 })
	if lit then
		-- (The corner's one real light, as before: GClient flickers every flame with a light and a Base.)
		local light = Instance.new("PointLight")
		light.Color = PAL.flame
		light.Range = 18
		light.Brightness = 1.4
		light.Shadows = false
		light.Parent = flame
		flame:SetAttribute("Base", 1.4)
	end
	return base
end

-- A corner's cluster: an iron dish with three candles of different heights, and its pool of light.
local function cluster(parent, pos, rng, lit)
	disc(parent, "Dish", 2.7, 0.16, pos + Vector3.new(0, 0.18, 0), PAL.iron, M.Metal)
	disc(parent, "DishRim", 2.9, 0.08, pos + Vector3.new(0, 0.28, 0), PAL.iron:Lerp(Color3.new(0, 0, 0), 0.3), M.Metal)
	local spots = { Vector3.new(-0.55, 0, -0.45), Vector3.new(0.6, 0, -0.3), Vector3.new(0, 0, 0.6) }
	local heights = { 2.5, 1.7, 1.1 }
	for k = 1, 3 do
		candle(parent, pos + spots[k] + Vector3.new(0, 0.32, 0), heights[k] * rng:NextNumber(0.9, 1.1), rng, lit and k == 1)
	end
	lightPool(parent, pos, 10)
end

-- A cobweb in a corner, just under the wall tops (where the camera above sees it): threads fanning out from the
-- corner between the two walls, and two rings of thread across them.
local function cobweb(parent, corner, inX, inZ)
	local top = corner + Vector3.new(0, 7.7, 0)
	local spokes = {}
	for k = 0, 4 do
		local a = k / 4 * math.pi / 2
		local dir = Vector3.new(inX * math.cos(a), -0.12, inZ * math.sin(a)).Unit
		table.insert(spokes, dir)
		part(parent, "Cobweb", Vector3.new(0.05, 0.05, 3.4), CFrame.lookAt(top + dir * 1.7, top + dir * 3.4), PAL.web, M.SmoothPlastic, { t = 0.35 })
	end
	for _, r in ipairs({ 1.3, 2.5 }) do
		for k = 1, #spokes - 1 do
			local a, b = top + spokes[k] * r, top + spokes[k + 1] * r
			part(parent, "Cobweb", Vector3.new(0.04, 0.04, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), PAL.web, M.SmoothPlastic, { t = 0.45 })
		end
	end
end

local function dressRoom(room, rng)
	local D = workspace.Dungeon
	local decor = D.Decor:FindFirstChild(room.id)
	if not decor then return 0 end
	local old = decor:FindFirstChild("Dressing")
	if old then old:Destroy() end
	local f = Instance.new("Folder")
	f.Name = "Dressing"
	local cx, cz, hw, hd = room.x, room.z, room.w / 2, room.d / 2
	-- Corners: the old plain candles go (keeping note of which corner had the light), new clusters come.
	local corners = {}
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			table.insert(corners, { pos = Vector3.new(cx + sx * (hw - 2.4), 0, cz + sz * (hd - 2.4)), sx = sx, sz = sz, wall = Vector3.new(cx + sx * (hw - 1), 0, cz + sz * (hd - 1)) })
		end
	end
	-- (Which corners have the room's real lights is noted the first time, when the old candles are still here.)
	local hadLight = {}
	for k in string.gmatch(decor:GetAttribute("LitCorners") or "", "%d+") do hadLight[tonumber(k)] = true end
	for _, d in ipairs(decor:GetChildren()) do
		if d:IsA("BasePart") and (d.Name == "Candle" or d.Name == "Flame") then
			for k, c in ipairs(corners) do
				if ((d.Position - c.pos) * Vector3.new(1, 0, 1)).Magnitude < 4.5 then
					if d:FindFirstChildOfClass("PointLight") then hadLight[k] = true end
					d:Destroy()
					break
				end
			end
		end
	end
	if decor:GetAttribute("LitCorners") == nil then
		local lit = {}
		for k in pairs(hadLight) do table.insert(lit, k) end
		decor:SetAttribute("LitCorners", table.concat(lit, ","))
	end
	for k, c in ipairs(corners) do
		cluster(f, c.pos, rng, hadLight[k] == true)
		cobweb(f, c.wall, -c.sx, -c.sz)
	end
	-- Sconces on the walls get a pool of light below them (unless a candle cluster's is right there).
	for _, d in ipairs(decor:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "Sconce" then
			local near = false
			for _, c in ipairs(corners) do
				if ((d.Position - c.pos) * Vector3.new(1, 0, 1)).Magnitude < 8 then near = true end
			end
			if not near then lightPool(f, d.Position, 9) end
		end
	end
	-- Tiles: more varied, a few cracked or broken.
	local floors = D.Floors:FindFirstChild(room.id)
	for _, t in ipairs(floors and floors:GetChildren() or {}) do
		if t:IsA("BasePart") and t.Name == "Tile" then
			local base = t:GetAttribute("BaseColor")
			if not base then
				base = t.Color
				t:SetAttribute("BaseColor", base)
			end
			local roll = rng:NextNumber()
			t.Color = roll < 0.5 and base:Lerp(PAL.tileDark, rng:NextNumber(0, 0.35)) or base:Lerp(PAL.tileLight, rng:NextNumber(0, 0.3))
			local top = t.Position.Y + t.Size.Y / 2
			if roll < 0.07 then
				-- Cracked: a jagged dark line across it.
				local a = CFrame.new(t.Position.X + rng:NextNumber(-1.5, 1.5), top + 0.01, t.Position.Z + rng:NextNumber(-1.5, 1.5)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
				for _ = 1, 3 do
					local len = rng:NextNumber(1.2, 2.2)
					part(f, "Crack", Vector3.new(0.12, 0.02, len), a * CFrame.new(0, 0, -len / 2), PAL.crack, M.SmoothPlastic)
					a = a * CFrame.new(0, 0, -len) * CFrame.Angles(0, rng:NextNumber(-0.8, 0.8), 0)
				end
			elseif roll > 0.975 then
				-- Broken: dark underneath, with a few chunks of it lying about.
				t.Color = PAL.crack
				for _ = 1, 4 do
					local s = rng:NextNumber(0.6, 1.3)
					part(f, "Chunk", Vector3.new(s, 0.25, s * rng:NextNumber(0.6, 1)), CFrame.new(t.Position.X + rng:NextNumber(-2, 2), top + 0.1, t.Position.Z + rng:NextNumber(-2, 2)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 3), 0),
						base, M.Slate)
				end
			end
		end
	end
	-- Moss creeping out from the walls, a few patches a room.
	for _ = 1, math.floor((room.w + room.d) / 14) do
		local side = rng:NextInteger(1, 4)
		local along = rng:NextNumber(-0.4, 0.4)
		local pos = side == 1 and Vector3.new(cx + along * room.w, 0, cz - hd + 1.6) or side == 2 and Vector3.new(cx + along * room.w, 0, cz + hd - 1.6)
			or side == 3 and Vector3.new(cx - hw + 1.6, 0, cz + along * room.d) or Vector3.new(cx + hw - 1.6, 0, cz + along * room.d)
		for _ = 1, rng:NextInteger(3, 5) do
			local s = rng:NextNumber(1.2, 2.6)
			part(f, "Moss", Vector3.new(s, 0.05, s * rng:NextNumber(0.6, 1.2)), CFrame.new(pos + Vector3.new(rng:NextNumber(-1.8, 1.8), 0.13, rng:NextNumber(-1.8, 1.8))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
				PAL.moss:Lerp(PAL.mossLight, rng:NextNumber()), M.Grass)
		end
	end
	-- A stain or two: old blood, or soot.
	for _ = 1, rng:NextInteger(1, 2) do
		local pos = Vector3.new(cx + rng:NextNumber(-0.35, 0.35) * room.w, 0.13, cz + rng:NextNumber(-0.35, 0.35) * room.d)
		local color = rng:NextNumber() < 0.5 and PAL.stain or PAL.soot
		disc(f, "Stain", rng:NextNumber(2.5, 4), 0.03, pos, color, M.SmoothPlastic, 0.35)
		disc(f, "Stain", rng:NextNumber(1, 1.8), 0.03, pos + Vector3.new(rng:NextNumber(-1.8, 1.8), 0.005, rng:NextNumber(-1.8, 1.8)), color, M.SmoothPlastic, 0.35)
	end
	-- A worn rug, frayed at the ends.
	local rug = RUGS[room.id]
	if rug then
		local cf = CFrame.new(cx + rug[1], 0.15, cz + rug[2]) * (rug[5] and CFrame.Angles(0, math.pi / 2, 0) or CFrame.identity)
		part(f, "Rug", Vector3.new(rug[3], 0.05, rug[4]), cf, PAL.rug, M.Fabric)
		part(f, "RugBorder", Vector3.new(rug[3] - 1, 0.05, rug[4] - 1), cf * CFrame.new(0, 0.01, 0), PAL.rugEdge, M.Fabric)
		part(f, "RugMiddle", Vector3.new(rug[3] - 1.6, 0.05, rug[4] - 1.6), cf * CFrame.new(0, 0.02, 0), PAL.rug:Lerp(PAL.soot, 0.15), M.Fabric)
		for _, e in ipairs({ -1, 1 }) do
			for k = 0, math.floor(rug[3] / 0.6) - 1 do
				part(f, "Fringe", Vector3.new(0.12, 0.04, 0.5), cf * CFrame.new(-rug[3] / 2 + 0.3 + k * 0.6, 0, e * (rug[4] / 2 + 0.22)), PAL.rugEdge, M.Fabric)
			end
		end
		-- (A bite out of one corner: it's old.)
		part(f, "RugWear", Vector3.new(1.4, 0.06, 1.1), cf * CFrame.new(rug[3] / 2 - 0.5, 0.025, -rug[4] / 2 + 0.6) * CFrame.Angles(0, 0.5, 0), PAL.tileDark, M.Slate)
	end
	f.Parent = decor
	return #f:GetChildren()
end

function B.build()
	local Shared = require(game:GetService("ReplicatedStorage"):WaitForChild("GShared"))
	local report = {}
	local total = 0
	for id, room in pairs(Shared.ROOM_BY_ID) do
		if Shared.floorAt(Vector3.new(room.x, 0, room.z)) == 1 then
			local n = dressRoom(room, Random.new(#id * 131 + room.w))
			total += n
			table.insert(report, id .. " " .. n)
			task.wait()
		end
	end
	table.sort(report)
	return total .. " parts: " .. table.concat(report, ", ")
end

return B
