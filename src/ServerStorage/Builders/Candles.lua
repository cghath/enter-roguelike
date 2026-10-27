-- Gives every plain candle and flame in the dungeon (floor 1's chapel and halls, floor 2's votive racks and
-- chandeliers, floor 3's shrine) the same look as CryptDressing's corner candles: round wax with a melted
-- lip, a drip and a puddle, a wick, and a teardrop flame with a bright core and a soft halo. Sconce and brazier
-- flames get the teardrop and core too. Lights are left as they are (GClient still flickers them).
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). Run it again after any
-- floor builder. Each candle and flame keeps its first size and place in attributes (OrigSize, OrigCFrame), and the
-- extra pieces go in "Candlework" folders that are deleted first, so it can be run any number of times.
local B = {}

local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
local PAL = {
	wax = Color3.fromRGB(226, 204, 150), waxDark = Color3.fromRGB(196, 170, 118), wick = Color3.fromRGB(30, 24, 22),
	flame = Color3.fromRGB(255, 160, 80), core = Color3.fromRGB(255, 236, 170), glow = Color3.fromRGB(255, 150, 70),
}
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- (a cylinder's length runs along X; this stands it up)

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
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	if opts.t then p.Transparency = opts.t end
	p.Parent = parent
	return p
end
local function disc(parent, name, diameter, height, pos, color, material)
	return part(parent, name, Vector3.new(height, diameter, diameter), CFrame.new(pos) * UPRIGHT, color, material, { shape = Enum.PartType.Cylinder })
end

-- A part's first size and place (noted the first time this runs).
local function original(p)
	if not p:GetAttribute("OrigSize") then
		p:SetAttribute("OrigSize", p.Size)
		p:SetAttribute("OrigCFrame", p.CFrame)
		p:SetAttribute("OrigColor", p.Color)
	end
	return p:GetAttribute("OrigSize"), p:GetAttribute("OrigCFrame"), p:GetAttribute("OrigColor")
end

-- A flame becomes a teardrop with a bright core (and a halo, if it's big enough to see one).
local function restyleFlame(work, flame, pos, size)
	flame.Shape = Enum.PartType.Ball
	flame.Size = Vector3.one * size
	flame.CFrame = CFrame.new(pos + Vector3.new(0, size * 0.35, 0))
	flame.Color = PAL.flame
	local mesh = flame:FindFirstChildOfClass("SpecialMesh") or Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1.9, 1)
	mesh.Parent = flame
	part(work, "Core", Vector3.one * size * 0.5, CFrame.new(pos + Vector3.new(0, size * 0.15, 0)), PAL.core, M.Neon, { shape = Enum.PartType.Ball })
	if size >= 0.3 then
		part(work, "Halo", Vector3.one * size * 2.5, CFrame.new(pos + Vector3.new(0, size * 0.35, 0)), PAL.glow, M.Neon, { shape = Enum.PartType.Ball, t = 0.94 })
	end
end

local function workFolder(parent, folders)
	local w = folders[parent]
	if not w then
		w = Instance.new("Folder")
		w.Name = "Candlework"
		w.Parent = parent
		folders[parent] = w
	end
	return w
end

function B.build()
	local decor = workspace:WaitForChild("Dungeon"):WaitForChild("Decor")
	for _, d in ipairs(decor:GetDescendants()) do
		if d:IsA("Folder") and d.Name == "Candlework" then d:Destroy() end
	end
	local candles, flames = {}, {}
	for _, d in ipairs(decor:GetDescendants()) do
		-- (Not CryptDressing's candles, which already look like this, nor the hidden flames that only hold a light.)
		if d:IsA("BasePart") and not d:FindFirstAncestor("Dressing") then
			if d.Name == "Candle" then
				table.insert(candles, d)
			elseif d.Name == "Flame" and d.Transparency < 1 and d.Shape == Enum.PartType.Ball then
				table.insert(flames, d)
			end
		end
	end
	local rng = Random.new(31)
	local folders, used = {}, {}
	for _, c in ipairs(candles) do
		local size, cf, color = original(c)
		local work = workFolder(c.Parent, folders)
		-- (The little votives were specks from the camera: make them a bit bigger.)
		local w, h = math.max(size.X, 0.4) * 1.1, math.max(size.Y, 0.5)
		local base = cf.Position - Vector3.new(0, size.Y / 2, 0)
		c.Shape = Enum.PartType.Cylinder
		c.Size = Vector3.new(h, w, w)
		c.CFrame = CFrame.new(base + Vector3.new(0, h / 2, 0)) * UPRIGHT
		-- (Keeps a hint of its first colour: floor 3's are a cold blue-white.)
		c.Color = color:Lerp(PAL.wax, 0.7):Lerp(PAL.waxDark, rng:NextNumber(0, 0.35))
		c.Material = M.SmoothPlastic
		disc(work, "Puddle", w * 1.9, 0.05, base + Vector3.new(0, 0.025, 0), PAL.waxDark, M.SmoothPlastic)
		disc(work, "Lip", w * 1.18, 0.1, base + Vector3.new(0, h - 0.08, 0), c.Color:Lerp(PAL.wax, 0.5), M.SmoothPlastic)
		local a = rng:NextNumber(0, math.pi * 2)
		local len = rng:NextNumber(0.2, h * 0.6)
		local side = Vector3.new(math.cos(a), 0, math.sin(a)) * (w / 2 + 0.02)
		part(work, "Drip", Vector3.new(0.08, len, 0.08), CFrame.new(base + side + Vector3.new(0, h - 0.06 - len / 2, 0)), c.Color, M.SmoothPlastic)
		part(work, "Wick", Vector3.new(0.05, 0.14, 0.05), CFrame.new(base + Vector3.new(0, h + 0.05, 0)), PAL.wick, M.SmoothPlastic)
		-- Its flame: the one just above where the candle first stood.
		local top = base + Vector3.new(0, size.Y, 0)
		for _, f in ipairs(flames) do
			local _, fcf = original(f)
			local off = fcf.Position - top
			if not used[f] and math.abs(off.X) < 0.1 and math.abs(off.Z) < 0.1 and off.Y > -0.05 and off.Y < 0.6 then
				used[f] = true
				restyleFlame(work, f, base + Vector3.new(0, h + 0.1, 0), math.max(w * 0.6, 0.24))
				break
			end
		end
	end
	-- The rest: sconces, braziers, lanterns.
	local others = 0
	for _, f in ipairs(flames) do
		if not used[f] then
			local size, cf = original(f)
			restyleFlame(workFolder(f.Parent, folders), f, cf.Position - Vector3.new(0, size.X * 0.3, 0), size.X)
			others += 1
		end
	end
	return string.format("%d candles, %d other flames", #candles, others)
end

return B
