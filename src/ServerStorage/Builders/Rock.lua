-- Fills the space around floors 1 and 2's rooms and corridors with dark rock, so from the camera above the rooms
-- look dug out of the ground instead of floating in the sky. (Floor 3, the Observatory, keeps its starry sky.)
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what it
-- built before (Workspace.Dungeon.Decor.Rock), so it can be run again after the maps change.
--
-- How: the floor's area is cut into 2-stud squares. A square is open if a floor tile, wall or door of the map
-- covers it; every other square is rock. Rows of rock squares are joined into long strips, and strips that match
-- the row before are joined into blocks, so the whole floor takes a few hundred parts. Then a scatter of lumps,
-- rubble, roots and moss on top breaks up the flat surface (each floor's own mix, in FLOORS below). (Nothing bright
-- or bone-white goes on the rock: from above it would look like something to pick up.)
-- (CryptPolish, floor 1's last step, doesn't touch the rock, so this can be run again before or after it.)
local B = {}

local CELL = 2
local MARGIN = 96 -- (rock this far past the outermost rooms: the camera sees about 80 studs to each side)
local SMOOTH = Enum.SurfaceType.Smooth
local M = Enum.Material
-- Each floor's rock: its top (below the 8-stud walls, so they stand out of it), colours, and what's scattered on it.
-- shade: how far a block's colour can go from rock toward dark (0 = all the same, 1 = all the way).
-- spacing: square studs of ground per try at a scatter bit (bigger = fewer bits). lump: a lump's smallest and
-- biggest width. bits: what a try makes, picked evenly from the list.
local FLOORS = {
	-- (Floor 1 is kept calm: from the camera, rubble and roots read as noise. Only a few big lumps.)
	[1] = { top = 6, rock = Color3.fromRGB(78, 68, 80), dark = Color3.fromRGB(50, 44, 56), material = M.Slate,
		shade = 0.2, spacing = 2400, lump = { 3.5, 6.5 }, bits = { "lump" }, zMax = 58 }, -- (the lobby starts at z 65)
	[2] = { top = 5, rock = Color3.fromRGB(66, 62, 70), dark = Color3.fromRGB(42, 40, 48), material = M.Rock,
		shade = 0.45, spacing = 260, lump = { 2.5, 6 }, bits = { "lump", "lump", "rubble", "rubble", "slab", "moss", "moss", "root" } },
}

local function part(parent, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	if shape then p.Shape = shape end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface, p.BottomSurface = SMOOTH, SMOOTH
	-- (Scenery only: nothing walks on it, shoots it or sees it in a raycast.)
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- The XZ box a part covers, rotated or not.
local function footprint(p)
	local cf, s = p.CFrame, p.Size / 2
	local r = cf.RightVector
	local u = cf.UpVector
	local l = cf.LookVector
	local hx = math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z
	local hz = math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	return cf.X - hx, cf.X + hx, cf.Z - hz, cf.Z + hz
end

local function buildFloor(Shared, root, f, spec, rng)
	local D = workspace.Dungeon
	local fx = Shared.FLOORS[f].x
	-- The floor's rooms set its area.
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, r in pairs(Shared.ROOM_BY_ID) do
		if Shared.floorAt(Vector3.new(r.x, 0, r.z)) == f then
			x0, x1 = math.min(x0, r.x - r.w / 2), math.max(x1, r.x + r.w / 2)
			z0, z1 = math.min(z0, r.z - r.d / 2), math.max(z1, r.z + r.d / 2)
		end
	end
	x0, x1, z0, z1 = x0 - MARGIN, x1 + MARGIN, z0 - MARGIN, math.min(z1 + MARGIN, spec.zMax or math.huge)
	x0, x1 = math.max(x0, fx - 499), math.min(x1, fx + 499)
	local nx, nz = math.ceil((x1 - x0) / CELL), math.ceil((z1 - z0) / CELL)
	-- Open squares: under any floor, wall or door of this floor's map.
	local open = {}
	local function mark(p)
		local a, b, c, d = footprint(p)
		if b < x0 or a > x1 or d < z0 or c > z1 then return end
		for i = math.max(0, math.floor((a - x0) / CELL)), math.min(nx - 1, math.ceil((b - x0) / CELL) - 1) do
			local col = open[i] or {}
			open[i] = col
			for j = math.max(0, math.floor((c - z0) / CELL)), math.min(nz - 1, math.ceil((d - z0) / CELL) - 1) do
				col[j] = true
			end
		end
	end
	for _, folder in ipairs({ D.Floors, D.Solid }) do
		for _, p in ipairs(folder:GetDescendants()) do
			if p:IsA("BasePart") and math.abs(p.Position.X - fx) < 500 and p.Size.Y < 60 then mark(p) end
		end
	end
	-- Strips of rock along each row, then blocks of strips that match the row before.
	local folder = Instance.new("Folder")
	folder.Name = "Floor" .. f
	folder.Parent = root
	local blocks, live = 0, {} -- live: strips still growing, keyed "from:to"
	local function finish(s)
		local w, d = (s.i1 - s.i0 + 1) * CELL, (s.j1 - s.j0 + 1) * CELL
		local cx, cz = x0 + (s.i0 * CELL) + w / 2, z0 + (s.j0 * CELL) + d / 2
		local h = spec.top + 2
		-- (Each block a slightly different shade, so the rock isn't one flat sheet.)
		local shade = spec.rock:Lerp(spec.dark, rng:NextNumber(0, spec.shade))
		part(folder, "Rock", Vector3.new(w, h, d), CFrame.new(cx, spec.top - h / 2, cz), shade, spec.material)
		blocks += 1
	end
	for j = 0, nz - 1 do
		local now = {}
		local i = 0
		while i < nx do
			if not (open[i] and open[i][j]) then
				local from = i
				while i + 1 < nx and not (open[i + 1] and open[i + 1][j]) do i += 1 end
				local key = from .. ":" .. i
				local s = live[key]
				if s then
					s.j1 = j
					live[key] = nil
				else
					s = { i0 = from, i1 = i, j0 = j, j1 = j }
				end
				now[key] = s
			end
			i += 1
		end
		for _, s in pairs(live) do finish(s) end
		live = now
	end
	for _, s in pairs(live) do finish(s) end
	-- Scatter: only on rock, and not right against a wall (so nothing pokes over into a room).
	local function rockAt(x, z, clear)
		local i, j = math.floor((x - x0) / CELL), math.floor((z - z0) / CELL)
		for di = -clear, clear do
			for dj = -clear, clear do
				local col = open[i + di]
				if i + di < 0 or i + di >= nx or j + dj < 0 or j + dj >= nz or (col and col[j + dj]) then return false end
			end
		end
		return true
	end
	local bits = 0
	local area = (x1 - x0) * (z1 - z0)
	for _ = 1, math.floor(area / spec.spacing) do
		local x, z = rng:NextNumber(x0, x1), rng:NextNumber(z0, z1)
		if rockAt(x, z, 2) then
			local kind = spec.bits[rng:NextInteger(1, #spec.bits)]
			local y = spec.top
			local turn = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			if kind == "lump" then
				local s = rng:NextNumber(spec.lump[1], spec.lump[2])
				part(folder, "Lump", Vector3.new(s, s * rng:NextNumber(0.35, 0.6), s * rng:NextNumber(0.7, 1.1)),
					CFrame.new(x, y, z) * turn * CFrame.Angles(rng:NextNumber(-0.2, 0.2), 0, rng:NextNumber(-0.2, 0.2)),
					spec.rock:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.3)), spec.material)
			elseif kind == "rubble" then
				for _ = 1, rng:NextInteger(3, 6) do
					local s = rng:NextNumber(0.6, 1.6)
					part(folder, "Rubble", Vector3.new(s, s * 0.7, s), CFrame.new(x + rng:NextNumber(-2.5, 2.5), y + s * 0.2, z + rng:NextNumber(-2.5, 2.5)) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0),
						spec.rock:Lerp(Color3.fromRGB(120, 112, 118), rng:NextNumber(0.1, 0.4)), spec.material)
				end
			elseif kind == "slab" then
				part(folder, "Slab", Vector3.new(rng:NextNumber(3, 6), 0.6, rng:NextNumber(2, 4)), CFrame.new(x, y + 0.2, z) * turn * CFrame.Angles(0.15, 0, 0.1),
					Color3.fromRGB(110, 104, 108), M.Slate)
			elseif kind == "root" then
				-- A dead root snaking across the rock.
				local a = CFrame.new(x, y + 0.2, z) * turn
				for k = 1, rng:NextInteger(3, 5) do
					a = a * CFrame.Angles(0, rng:NextNumber(-0.7, 0.7), 0) * CFrame.new(0, 0, -1.6)
					part(folder, "Root", Vector3.new(0.5 - k * 0.06, 0.4, 2), a, Color3.fromRGB(52, 38, 32), M.Wood)
				end
			elseif kind == "bones" then
				part(folder, "Bone", Vector3.new(0.35, 0.35, 2.2), CFrame.new(x, y + 0.15, z) * turn, Color3.fromRGB(200, 190, 165), M.SmoothPlastic)
				part(folder, "Bone", Vector3.new(0.35, 0.35, 1.8), CFrame.new(x + 0.6, y + 0.15, z + 0.4) * turn * CFrame.Angles(0, 1.1, 0), Color3.fromRGB(190, 180, 155), M.SmoothPlastic)
				part(folder, "Skull", Vector3.one * 0.9, CFrame.new(x - 0.8, y + 0.4, z - 0.6), Color3.fromRGB(210, 200, 175), M.SmoothPlastic, Enum.PartType.Ball)
			elseif kind == "fungus" then
				-- A little patch of ghostly glowing mushrooms.
				for _ = 1, rng:NextInteger(3, 5) do
					local h = rng:NextNumber(0.3, 0.8)
					local px, pz = x + rng:NextNumber(-1.5, 1.5), z + rng:NextNumber(-1.5, 1.5)
					part(folder, "Stalk", Vector3.new(0.18, h, 0.18), CFrame.new(px, y + h / 2, pz), Color3.fromRGB(150, 170, 160), M.SmoothPlastic)
					part(folder, "Cap", Vector3.new(0.4, 0.8, 0.8) * rng:NextNumber(0.8, 1.3), CFrame.new(px, y + h, pz) * CFrame.Angles(0, 0, math.pi / 2),
						Color3.fromRGB(90, 255, 190), M.Neon, Enum.PartType.Cylinder)
				end
			elseif kind == "moss" then
				part(folder, "Moss", Vector3.new(rng:NextNumber(3, 7), 0.1, rng:NextNumber(3, 7)), CFrame.new(x, y + 0.03, z) * turn, Color3.fromRGB(58, 78, 50), M.Grass)
			end
			bits += 1
		end
	end
	return blocks, bits
end

function B.build()
	local Shared = require(game:GetService("ReplicatedStorage"):WaitForChild("GShared"))
	local decor = workspace:WaitForChild("Dungeon"):WaitForChild("Decor")
	local old = decor:FindFirstChild("Rock")
	if old then old:Destroy() end
	local root = Instance.new("Folder")
	root.Name = "Rock"
	local report = {}
	for f, spec in pairs(FLOORS) do
		local blocks, bits = buildFloor(Shared, root, f, spec, Random.new(77 + f))
		table.insert(report, string.format("floor %d: %d rock blocks, %d bits", f, blocks, bits))
		task.wait()
	end
	root.Parent = decor
	return table.concat(report, "; ")
end

return B
