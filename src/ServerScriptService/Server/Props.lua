-- The server's part for props: the breakable and solid things in rooms.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Players, RunService, Shared, dungeon, FxRemote, lootFolder = G.Players, G.RunService, G.Shared, G.dungeon, G.FxRemote, G.lootFolder
local Y, flat, tower, enemies, enemyBullets, rootOf = G.Y, G.flat, G.tower, G.enemies, G.enemyBullets, G.rootOf
local alivePlayers, fx, bulletAt, damageEnemy, dropHeart, dropSouls = G.alivePlayers, G.fx, G.bulletAt, G.damageEnemy, G.dropHeart, G.dropSouls
local spawnEnemy = G.spawnEnemy

-- Props ---------------------------------------------------------------------------------
-- Barrels, crates and tables (Shared.PROPS), scattered fresh each run. Each is a box enemies walk around
-- (room.props). The ones that stop bullets sit in Dungeon.Solid.Props, where every bullet's wall check finds
-- them; unflipped tables sit in Dungeon.Decor.Props, and bullets fly over them.
local function folderIn(parent, name)
	local f = parent:FindFirstChild(name) or Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end
local solidProps = folderIn(dungeon.Solid, "Props")
local openProps = folderIn(dungeon.Decor, "Props")
local props = {} -- this run's props: { kind, room, x, z, hx, hz (half sizes), hp, model, solid, dead }
local partProp = {} -- part -> its prop, for player bullets that hit one

local function dropBlank(pos)
	local orb = Instance.new("Part")
	orb.Name = "BlankPickup"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * 1.5
	orb.Position = Vector3.new(pos.X, 1.4, pos.Z)
	orb.Anchored = true
	orb.CanCollide = false
	orb.Color = Color3.fromRGB(150, 210, 255)
	orb.Material = Enum.Material.Neon
	local taken = false
	orb.Touched:Connect(function(hit)
		local p = Players:GetPlayerFromCharacter(hit.Parent)
		if taken or not p or not p:GetAttribute("InRun") or p:GetAttribute("Down") then return end
		taken = true
		p:SetAttribute("Blanks", (p:GetAttribute("Blanks") or 0) + 1)
		FxRemote:FireClient(p, "pickup", "+1 ward", orb.Color)
		orb:Destroy()
	end)
	orb.Parent = lootFolder
end

-- How far an (unturned or quarter-turned) part reaches from its middle along X and Z.
local function boxOf(part)
	local cf, s = part.CFrame, part.Size / 2
	local hx = math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z
	local hz = math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
	return part.Position.X, part.Position.Z, hx, hz
end

-- A clock's insides flying out as it breaks (the belfry's mantel clocks and gearboxes): a player shot of attack
-- kind for each heading (degrees, 0 = -Z) from pos, fired by no one. They hurt enemies and set off other props they
-- hit, never players. Everyone's screen is sent them.
local function fling(kind, pos, headings)
	local attack = Shared.ATTACKS[kind]
	local t0 = workspace:GetServerTimeNow()
	local list = {}
	for _, h in ipairs(headings) do
		local a = math.rad(h)
		local s = { x = pos.X, z = pos.Z, vx = math.sin(a) * attack.speed, vz = -math.cos(a) * attack.speed, t0 = t0, damage = attack.damage, radius = attack.radius,
			pierce = attack.pierce == true, bounce = attack.bounce or 0, life = attack.life, kind = kind, hits = {} }
		table.insert(G.playerBullets, s)
		table.insert(list, { s.x, s.z, s.vx, s.vz, t0, kind, s.radius, s.pierce, s.bounce, 0 })
	end
	table.insert(G.outgoingShots, { list = list })
end

-- n headings from pos at the nearest enemies in reach (any way at all for the ones left over).
local function headingsAt(pos, n, reach)
	local near = {}
	for _, e in ipairs(enemies) do
		local d = not e.dead and ((e.pos - pos) * flat).Magnitude
		if d and d < reach then table.insert(near, { e = e, d = d }) end
	end
	table.sort(near, function(a, b) return a.d < b.d end)
	local headings = {}
	for k = 1, n do
		local e = near[k] and near[k].e
		table.insert(headings, e and math.deg(math.atan2(e.pos.X - pos.X, -(e.pos.Z - pos.Z))) or math.random() * 360)
	end
	return headings
end

local function breakProp(prop)
	prop.dead = true
	local pos = Vector3.new(prop.x, Y, prop.z)
	local body = prop.model:FindFirstChild("Body") or prop.model:FindFirstChild("Top")
	local color = body and body.Color or Color3.fromRGB(150, 105, 60)
	fx("edie", pos, color)
	-- Everything that breaks throws debris, some of it up at everyone's screen (what it's made of decides how).
	local debris = ({ barrel = "metal", crate = "wood", coffin = "wood", bell = "bronze", pew = "wood", urn = "pottery", candelabra = "iron", orb = "glass", telescope = "metal", grandclock = "clockwork", mantelclock = "clockwork", gearbox = "clockwork" })[prop.kind]
	if debris then fx("pop", pos, color, debris) end
	prop.model:Destroy()
	if prop.kind == "barrel" then
		-- Boom: hurts every enemy and player close by (you too), and sets off whatever's next to it.
		local def = Shared.PROPS.barrel
		fx("boom", pos, def.blast)
		local myRun = G.runId
		task.delay(0.12, function()
			if myRun ~= G.runId then return end
			for _, e in ipairs(enemies) do
				if not e.dead and ((e.pos - pos) * flat).Magnitude < def.blast + e.radius then damageEnemy(e, def.damage) end
			end
			for _, p in ipairs(alivePlayers()) do
				if ((rootOf(p).Position - pos) * flat).Magnitude < def.blast then G.hurtPlayer(p, 1) end
			end
			G.blastProps(pos, def.blast, 30)
		end)
	elseif prop.kind == "crate" then
		local roll, drops = math.random(), Shared.CRATE_DROPS
		if roll < drops.heart then
			dropHeart(pos)
		elseif roll < drops.heart + drops.blank then
			dropBlank(pos)
		elseif roll < drops.heart + drops.blank + drops.soul then
			dropSouls(pos, math.random(1, 2))
		end
	elseif prop.kind == "bell" then
		-- It tolls as it breaks: enemies close by are hurt and enemy bullets nearby are wiped out (you're safe).
		local def = Shared.PROPS.bell
		fx("toll", pos, def.blast)
		tower.blastSecrets(pos, def.blast)
		local now = workspace:GetServerTimeNow()
		for id, b in pairs(enemyBullets) do
			if ((bulletAt(b, now - b.t0) - pos) * flat).Magnitude < def.blast then enemyBullets[id] = nil end
		end
		for _, e in ipairs(enemies) do
			if not e.dead and ((e.pos - pos) * flat).Magnitude < def.blast + e.radius then damageEnemy(e, def.damage) end
		end
		if math.random() < 0.3 then dropSouls(pos, math.random(1, 3)) end
	elseif prop.kind == "orb" then
		-- A flash of starlight: enemies close by are hurt and enemy bullets nearby are wiped out (you're safe).
		local def = Shared.PROPS.orb
		fx("starburst", pos, def.blast)
		tower.blastSecrets(pos, def.blast)
		local now = workspace:GetServerTimeNow()
		for id, b in pairs(enemyBullets) do
			if ((bulletAt(b, now - b.t0) - pos) * flat).Magnitude < def.blast then enemyBullets[id] = nil end
		end
		for _, e in ipairs(enemies) do
			if not e.dead and ((e.pos - pos) * flat).Magnitude < def.blast + e.radius then damageEnemy(e, def.damage) end
		end
		if math.random() < 0.3 then dropSouls(pos, math.random(1, 2)) end
	elseif prop.kind == "telescope" then
		if math.random() < 0.3 then dropSouls(pos, math.random(1, 2)) end
	elseif prop.kind == "mantelclock" then
		-- It strikes once as it breaks, and its two hands fly out at the nearest enemies.
		fx("chime", pos)
		fling("clockhand", pos, headingsAt(pos, 2, 45))
		if math.random() < 0.25 then dropSouls(pos, 1) end
	elseif prop.kind == "gearbox" then
		-- Bursts into a ring of saw gears that bounce about the room.
		local n, turn = Shared.PROPS.gearbox.gears, math.random() * 45
		local headings = {}
		for k = 1, n do table.insert(headings, turn + k * 360 / n) end
		fx("tick", pos)
		fling("gear_shard", pos, headings)
		if math.random() < 0.3 then dropSouls(pos, math.random(1, 2)) end
	elseif prop.kind == "pew" or prop.kind == "grandclock" then
		if math.random() < 0.35 then dropSouls(pos, math.random(1, 2)) end
	elseif prop.kind == "candelabra" then
		if math.random() < 0.2 then dropSouls(pos, 1) end
	elseif prop.kind == "urn" then
		if math.random() < Shared.URN_SOUL then dropSouls(pos, 1) end
	elseif prop.kind == "coffin" then
		local roll, drops = math.random(), Shared.COFFIN_DROPS
		if roll < drops.bonehead then
			-- Surprise! Something was still in there.
			spawnEnemy("bonehead", prop.room, pos)
			fx("banner", "SURPRISE!", Color3.fromRGB(240, 235, 210), 1.2)
		elseif roll < drops.bonehead + drops.heart then
			dropHeart(pos)
		elseif roll < drops.bonehead + drops.heart + drops.blank then
			dropBlank(pos)
		else
			dropSouls(pos, math.random(2, 4))
		end
	end
end

local function damageProp(prop, amount)
	if prop.dead or not prop.solid then return end
	prop.hp -= amount
	if prop.hp <= 0 then
		breakProp(prop)
	elseif os.clock() - (prop.lastFx or 0) > 0.1 then
		prop.lastFx = os.clock()
		fx("ehit", prop.model)
		if prop.kind == "bell" then fx("ding", Vector3.new(prop.x, Y, prop.z), prop.model) end
	end
end

-- Damages the props in a blast (enemy bombs, your bombs, barrels).
function G.blastProps(pos, radius, amount, byEnemy)
	tower.blastSecrets(pos, radius)
	for _, q in ipairs(props) do
		if not q.dead and q.solid and not (byEnemy and Shared.PROPS[q.kind].yours) and math.abs(q.x - pos.X) < radius + q.hx and math.abs(q.z - pos.Z) < radius + q.hz then
			damageProp(q, amount)
		end
	end
end

-- Tips a table over away from the player (from = where they stand), so its top becomes a wall.
local function flipTable(prop, from)
	if prop.flipped or prop.dead then return end
	prop.flipped = true
	local prompt = prop.model:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then prompt:Destroy() end
	local perp = prop.axis == "x" and Vector3.zAxis or Vector3.xAxis
	local side = ((Vector3.new(prop.x, 0, prop.z) - from) * flat):Dot(perp) >= 0 and 1 or -1
	-- It turns on its far bottom edge and slides back, so the top ends up standing where that edge was,
	-- legs pointing at you.
	local hinge = CFrame.new(Vector3.new(prop.x, 0, prop.z) + perp * side * 1.8)
	local start = prop.model:GetPivot()
	local function at(k)
		local a = math.rad(90) * k * side
		local turn = prop.axis == "x" and CFrame.Angles(a, 0, 0) or CFrame.Angles(0, 0, -a)
		return CFrame.new(-perp * side * 2.6 * k) * hinge * turn * hinge:Inverse() * start
	end
	for _, part in ipairs(prop.model:GetChildren()) do
		if part:IsA("BasePart") then part.CanCollide = false end
	end
	fx("flip", Vector3.new(prop.x, Y, prop.z))
	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		if prop.dead or not prop.model.Parent then
			conn:Disconnect()
			return
		end
		local k = math.min(1, (os.clock() - t0) / 0.2)
		prop.model:PivotTo(at(k * k)) -- speeding up, like it's falling
		if k >= 1 then
			conn:Disconnect()
			local top = prop.model.Top
			top.CanCollide = true
			local x, z, hx, hz = boxOf(top)
			prop.x, prop.z, prop.hx, prop.hz = x, z, math.max(hx, 0.6), math.max(hz, 0.6)
			prop.solid = true
			prop.model.Parent = solidProps
		end
	end)
end

local function propPart(model, name, shape, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function makeProp(kind, room, x, z, axis)
	local model = Instance.new("Model")
	model.Name = kind
	local prop = { kind = kind, room = room, x = x, z = z, hp = Shared.PROPS[kind].hp, model = model, solid = true }
	local block, cyl = Enum.PartType.Block, Enum.PartType.Cylinder
	if kind == "barrel" then
		local up = CFrame.new(x, 1.8, z) * CFrame.Angles(0, 0, math.rad(90)) -- (cylinders run along X)
		propPart(model, "Body", cyl, Vector3.new(3.6, 2.4, 2.4), up, Color3.fromRGB(170, 45, 35), Enum.Material.Metal)
		for _, off in ipairs({ -1.1, 1.1 }) do
			propPart(model, "Band", cyl, Vector3.new(0.3, 2.55, 2.55), up * CFrame.new(off, 0, 0), Color3.fromRGB(50, 45, 50), Enum.Material.Metal)
		end
		local cap = propPart(model, "Cap", cyl, Vector3.new(0.12, 1.5, 1.5), up * CFrame.new(1.82, 0, 0), Color3.fromRGB(255, 150, 60), Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color = cap.Color
		light.Range = 7
		light.Brightness = 0.8
		light.Parent = cap
		prop.hx, prop.hz = 1.3, 1.3
	elseif kind == "crate" then
		propPart(model, "Body", block, Vector3.new(3.2, 3.4, 3.2), CFrame.new(x, 1.7, z), Color3.fromRGB(150, 105, 60), Enum.Material.WoodPlanks)
		for _, y in ipairs({ 0.3, 3.25 }) do
			propPart(model, "Trim", block, Vector3.new(3.4, 0.35, 3.4), CFrame.new(x, y, z), Color3.fromRGB(90, 62, 40), Enum.Material.Wood)
		end
		prop.hx, prop.hz = 1.7, 1.7
	elseif kind == "urn" then
		local tints = { Color3.fromRGB(165, 92, 60), Color3.fromRGB(112, 118, 135), Color3.fromRGB(150, 130, 95) }
		local color = tints[math.random(#tints)]
		local rim = color:Lerp(Color3.new(0, 0, 0), 0.35)
		local up = CFrame.new(x, 0, z) * CFrame.Angles(0, math.random() * 6.3, 0)
		propPart(model, "Body", Enum.PartType.Ball, Vector3.one * 1.9, up * CFrame.new(0, 1.05, 0), color, Enum.Material.Sandstone)
		propPart(model, "Foot", cyl, Vector3.new(0.3, 1.1, 1.1), up * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)), rim, Enum.Material.Sandstone)
		propPart(model, "Neck", cyl, Vector3.new(0.8, 0.85, 0.85), up * CFrame.new(0, 2.1, 0) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Sandstone)
		propPart(model, "Lip", cyl, Vector3.new(0.2, 1.2, 1.2), up * CFrame.new(0, 2.55, 0) * CFrame.Angles(0, 0, math.rad(90)), rim, Enum.Material.Sandstone)
		propPart(model, "Band", cyl, Vector3.new(0.18, 1.95, 1.95), up * CFrame.new(0, 1.3, 0) * CFrame.Angles(0, 0, math.rad(90)), rim, Enum.Material.Sandstone)
		prop.hx, prop.hz = 1, 1
	elseif kind == "bones" then
		-- A heap of loose bones and a skull, low enough to walk through.
		local bone = Color3.fromRGB(225, 218, 192)
		for k = 1, 6 do
			local a = math.random() * 6.3
			local r = math.random() * 0.9
			local b = propPart(model, k == 1 and "Body" or "Bone", block, Vector3.new(0.3, 0.3, 1.4 + math.random() * 0.6),
				CFrame.new(x + math.cos(a) * r, 0.25 + k * 0.08, z + math.sin(a) * r) * CFrame.Angles(math.random() * 0.6 - 0.3, math.random() * 6.3, math.random() * 0.6 - 0.3), bone, Enum.Material.SmoothPlastic)
			b.CanCollide = false
		end
		local skull = propPart(model, "Skull", Enum.PartType.Ball, Vector3.one * 0.95, CFrame.new(x + 0.3, 0.8, z - 0.2), bone, Enum.Material.SmoothPlastic)
		skull.CanCollide = false
		prop.hx, prop.hz = 1.3, 1.3
	elseif kind == "bell" then
		-- A bronze bell hung in a little wooden frame (it rings when shot, and tolls when it breaks).
		local cf = CFrame.new(x, 0, z) * (axis == "x" and CFrame.new() or CFrame.Angles(0, math.rad(90), 0))
		local wood, bronze = Color3.fromRGB(92, 60, 40), Color3.fromRGB(184, 128, 58)
		for _, s in ipairs({ -1, 1 }) do
			propPart(model, "Post", block, Vector3.new(0.45, 5.4, 0.45), cf * CFrame.new(s * 1.75, 2.6, 0) * CFrame.Angles(0, 0, math.rad(s * 6)), wood, Enum.Material.Wood)
			propPart(model, "Foot", block, Vector3.new(0.6, 0.35, 2.6), cf * CFrame.new(s * 1.95, 0.18, 0), wood, Enum.Material.Wood)
		end
		propPart(model, "Beam", block, Vector3.new(4.3, 0.5, 0.6), cf * CFrame.new(0, 5.35, 0), wood, Enum.Material.Wood)
		propPart(model, "Body", cyl, Vector3.new(2.3, 2.3, 2.3), cf * CFrame.new(0, 3.75, 0) * CFrame.Angles(0, 0, math.rad(90)), bronze, Enum.Material.Metal)
		propPart(model, "Lip", cyl, Vector3.new(0.45, 3.1, 3.1), cf * CFrame.new(0, 2.5, 0) * CFrame.Angles(0, 0, math.rad(90)), bronze:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Metal)
		propPart(model, "Crown", Enum.PartType.Ball, Vector3.one * 1.9, cf * CFrame.new(0, 4.8, 0), bronze, Enum.Material.Metal)
		propPart(model, "Clapper", Enum.PartType.Ball, Vector3.one * 0.7, cf * CFrame.new(0, 2.05, 0), Color3.fromRGB(60, 50, 44), Enum.Material.Metal)
		prop.hx, prop.hz = 1.8, 1.8
	elseif kind == "pew" then
		-- A church pew: cover that splinters apart.
		local L = 6
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, (axis == "x" and 0 or math.rad(90)) + (math.random() < 0.5 and 0 or math.pi), 0)
		local wood, dark = Color3.fromRGB(112, 72, 46), Color3.fromRGB(76, 48, 32)
		propPart(model, "Body", block, Vector3.new(L, 0.4, 1.5), cf * CFrame.new(0, 1.5, 0), wood, Enum.Material.WoodPlanks)
		propPart(model, "Back", block, Vector3.new(L, 2.7, 0.3), cf * CFrame.new(0, 2.95, 0.65), dark, Enum.Material.WoodPlanks)
		propPart(model, "Rail", block, Vector3.new(L + 0.2, 0.25, 0.5), cf * CFrame.new(0, 4.35, 0.65), wood, Enum.Material.Wood)
		for _, s in ipairs({ -1, 1 }) do
			propPart(model, "End", block, Vector3.new(0.35, 3.3, 1.8), cf * CFrame.new(s * L / 2, 1.65, 0.1), dark, Enum.Material.Wood)
			propPart(model, "Finial", Enum.PartType.Ball, Vector3.one * 0.6, cf * CFrame.new(s * L / 2, 3.5, 0.65), wood, Enum.Material.Wood)
		end
		prop.hx, prop.hz = axis == "x" and L / 2 + 0.2 or 1, axis == "x" and 1 or L / 2 + 0.2
	elseif kind == "candelabra" then
		-- A tall iron candle stand: one shot topples it in a shower of sparks.
		local iron, wax = Color3.fromRGB(46, 40, 50), Color3.fromRGB(238, 228, 205)
		local turn = CFrame.new(x, 0, z) * CFrame.Angles(0, math.random() * math.pi, 0)
		propPart(model, "Body", cyl, Vector3.new(4.6, 0.35, 0.35), CFrame.new(x, 2.4, z) * CFrame.Angles(0, 0, math.rad(90)), iron, Enum.Material.Metal)
		propPart(model, "Foot", cyl, Vector3.new(0.3, 1.7, 1.7), CFrame.new(x, 0.15, z) * CFrame.Angles(0, 0, math.rad(90)), iron, Enum.Material.Metal)
		propPart(model, "Arms", block, Vector3.new(2.8, 0.22, 0.22), turn * CFrame.new(0, 4.6, 0), iron, Enum.Material.Metal)
		for _, o in ipairs({ -1.3, 0, 1.3 }) do
			local h = o == 0 and 1.3 or 0.9
			propPart(model, "Cup", cyl, Vector3.new(0.2, 0.6, 0.6), turn * CFrame.new(o, 4.8, 0) * CFrame.Angles(0, 0, math.rad(90)), iron, Enum.Material.Metal)
			propPart(model, "Wax", block, Vector3.new(0.34, h, 0.34), turn * CFrame.new(o, 4.9 + h / 2, 0), wax, Enum.Material.SmoothPlastic)
			propPart(model, "Flame", Enum.PartType.Ball, Vector3.one * 0.42, turn * CFrame.new(o, 5.1 + h, 0), Color3.fromRGB(255, 180, 90), Enum.Material.Neon)
		end
		local hit = propPart(model, "Hit", block, Vector3.new(1.4, 4.5, 1.4), CFrame.new(x, 2.25, z), Color3.new(), Enum.Material.SmoothPlastic)
		hit.Transparency = 1
		hit.CastShadow = false
		prop.hx, prop.hz = 0.8, 0.8
	elseif kind == "orb" then
		-- A star orb: a deep blue glass globe on a brass stand, a little star burning inside it, a ring around it.
		local brass, glass = Color3.fromRGB(196, 150, 72), Color3.fromRGB(70, 110, 230)
		local turn = CFrame.new(x, 0, z) * CFrame.Angles(0, math.random() * math.pi, 0)
		propPart(model, "Foot", cyl, Vector3.new(0.4, 2, 2), CFrame.new(x, 0.2, z) * CFrame.Angles(0, 0, math.rad(90)), brass:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Metal)
		propPart(model, "Stem", cyl, Vector3.new(1.8, 0.5, 0.5), CFrame.new(x, 1.2, z) * CFrame.Angles(0, 0, math.rad(90)), brass, Enum.Material.Metal)
		propPart(model, "Cup", cyl, Vector3.new(0.35, 1.4, 1.4), CFrame.new(x, 2.15, z) * CFrame.Angles(0, 0, math.rad(90)), brass, Enum.Material.Metal)
		local orb = propPart(model, "Body", Enum.PartType.Ball, Vector3.one * 2.1, CFrame.new(x, 3.2, z), glass, Enum.Material.Glass)
		orb.Transparency = 0.25
		propPart(model, "Star", Enum.PartType.Ball, Vector3.one * 0.8, CFrame.new(x, 3.2, z), Color3.fromRGB(255, 235, 160), Enum.Material.Neon)
		propPart(model, "Ring", cyl, Vector3.new(0.12, 2.9, 2.9), turn * CFrame.new(0, 3.2, 0) * CFrame.Angles(math.rad(20), 0, math.rad(90)), brass, Enum.Material.Metal)
		prop.hx, prop.hz = 1.1, 1.1
	elseif kind == "telescope" then
		-- A brass telescope on a wooden tripod, tipped up at the sky (an invisible box catches the shots).
		local brass, wood = Color3.fromRGB(196, 150, 72), Color3.fromRGB(96, 64, 44)
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
		for k = 0, 2 do
			local a = k * math.pi * 2 / 3
			local foot = cf * CFrame.new(math.cos(a) * 1.5, 0, math.sin(a) * 1.5)
			local top = cf * CFrame.new(0, 3.4, 0)
			local mid = (foot.Position + top.Position) / 2
			propPart(model, "Leg", block, Vector3.new(0.25, 0.25, (top.Position - foot.Position).Magnitude), CFrame.lookAt(mid, top.Position), wood, Enum.Material.Wood)
		end
		local tube = cf * CFrame.new(0, 4, 0) * CFrame.Angles(math.rad(35), 0, 0)
		propPart(model, "Body", cyl, Vector3.new(4.2, 0.8, 0.8), tube * CFrame.Angles(0, math.rad(90), 0), brass, Enum.Material.Metal)
		propPart(model, "Hood", cyl, Vector3.new(0.9, 1.05, 1.05), tube * CFrame.new(0, 0, -2.2) * CFrame.Angles(0, math.rad(90), 0), brass:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Metal)
		propPart(model, "Lens", cyl, Vector3.new(0.08, 0.85, 0.85), tube * CFrame.new(0, 0, -2.66) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(150, 200, 255), Enum.Material.Neon)
		propPart(model, "Eyepiece", cyl, Vector3.new(0.7, 0.4, 0.4), tube * CFrame.new(0, 0, 2.3) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(50, 44, 52), Enum.Material.Metal)
		local hit = propPart(model, "Hit", block, Vector3.new(2.6, 4.6, 2.6), CFrame.new(x, 2.3, z), Color3.new(), Enum.Material.SmoothPlastic)
		hit.Transparency = 1
		hit.CastShadow = false
		prop.hx, prop.hz = 1.4, 1.4
	elseif kind == "grandclock" then
		-- A grandfather clock: a tall dark case, a face near the top and a brass pendulum behind a little window. (Its
		-- finished model, if there is one, is ServerStorage.PropModels.grandclock: a Model whose "Body" is the case,
		-- standing on the origin, facing -Z.)
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(90 * math.random(0, 3)), 0)
		local template = game:GetService("ServerStorage"):FindFirstChild("PropModels") and game:GetService("ServerStorage").PropModels:FindFirstChild("grandclock")
		if template then
			for _, part in ipairs(template:GetChildren()) do
				if part:IsA("BasePart") then
					local copy = part:Clone()
					copy.CFrame = cf * part.CFrame
					copy.Anchored = true
					copy.Parent = model
				end
			end
		else
			local wood, dark, brass = Color3.fromRGB(96, 58, 36), Color3.fromRGB(62, 38, 26), Color3.fromRGB(205, 160, 80)
			propPart(model, "Body", block, Vector3.new(2.4, 5.6, 1.6), cf * CFrame.new(0, 2.8, 0), wood, Enum.Material.Wood)
			propPart(model, "Hood", block, Vector3.new(2.8, 1.8, 1.9), cf * CFrame.new(0, 6.3, 0), dark, Enum.Material.Wood)
			propPart(model, "Crest", block, Vector3.new(2.2, 0.5, 1.4), cf * CFrame.new(0, 7.45, 0), dark, Enum.Material.Wood)
			propPart(model, "Face", cyl, Vector3.new(0.12, 1.5, 1.5), cf * CFrame.new(0, 6.3, -0.96) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(236, 224, 196), Enum.Material.SmoothPlastic)
			propPart(model, "Window", block, Vector3.new(1.3, 2.8, 0.1), cf * CFrame.new(0, 3.2, -0.82), Color3.fromRGB(30, 22, 18), Enum.Material.Glass)
			propPart(model, "Bob", cyl, Vector3.new(0.12, 0.8, 0.8), cf * CFrame.new(0, 2.3, -0.86) * CFrame.Angles(0, math.rad(90), 0), brass, Enum.Material.Neon)
		end
		prop.hx, prop.hz = 1.4, 1.4
	elseif kind == "mantelclock" then
		-- A mantel clock on a little wooden stand: a domed case on brass feet, a cream face and two blued hands (the
		-- ones that fly out when it breaks).
		local wood, dark, brass, blued = Color3.fromRGB(122, 74, 44), Color3.fromRGB(64, 40, 28), Color3.fromRGB(205, 160, 80), Color3.fromRGB(50, 60, 110)
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(90 * math.random(0, 3)), 0)
		local across = CFrame.Angles(0, math.rad(90), 0) -- (a cylinder facing -Z)
		propPart(model, "Stand", block, Vector3.new(1.7, 2.3, 1.4), cf * CFrame.new(0, 1.15, 0), dark, Enum.Material.Wood)
		propPart(model, "StandTop", block, Vector3.new(2, 0.2, 1.6), cf * CFrame.new(0, 2.4, 0), dark, Enum.Material.Wood)
		for _, sx in ipairs({ -0.75, 0.75 }) do
			propPart(model, "Foot", Enum.PartType.Ball, Vector3.one * 0.35, cf * CFrame.new(sx, 2.6, 0), brass, Enum.Material.Metal)
		end
		propPart(model, "Body", block, Vector3.new(2, 1.4, 1.1), cf * CFrame.new(0, 3.45, 0), wood, Enum.Material.Wood)
		propPart(model, "Dome", cyl, Vector3.new(1.1, 2, 2), cf * CFrame.new(0, 4.15, 0) * across, wood, Enum.Material.Wood)
		propPart(model, "Bezel", cyl, Vector3.new(0.1, 1.55, 1.55), cf * CFrame.new(0, 3.85, -0.57) * across, brass, Enum.Material.Metal)
		propPart(model, "Face", cyl, Vector3.new(0.1, 1.35, 1.35), cf * CFrame.new(0, 3.85, -0.6) * across, Color3.fromRGB(240, 228, 200), Enum.Material.SmoothPlastic)
		propPart(model, "HourHand", block, Vector3.new(0.1, 0.42, 0.05), cf * CFrame.new(0, 3.85, -0.67) * CFrame.Angles(0, 0, math.rad(-60)) * CFrame.new(0, 0.18, 0), blued, Enum.Material.Metal)
		propPart(model, "MinuteHand", block, Vector3.new(0.08, 0.6, 0.05), cf * CFrame.new(0, 3.85, -0.68) * CFrame.Angles(0, 0, math.rad(40)) * CFrame.new(0, 0.27, 0), blued, Enum.Material.Metal)
		propPart(model, "Finial", Enum.PartType.Ball, Vector3.one * 0.4, cf * CFrame.new(0, 5.2, 0), brass, Enum.Material.Metal)
		prop.hx, prop.hz = 1, 1
	elseif kind == "gearbox" then
		-- A gearbox: a squat brass drum banded with iron, two gears meshing on its lid and a winding crank on its side.
		local brass, iron, steel = Color3.fromRGB(196, 150, 72), Color3.fromRGB(56, 52, 60), Color3.fromRGB(180, 184, 194)
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
		local up = CFrame.Angles(0, 0, math.rad(90)) -- (cylinders run along X)
		propPart(model, "Body", cyl, Vector3.new(3.4, 2.9, 2.9), cf * CFrame.new(0, 1.7, 0) * up, brass, Enum.Material.Metal)
		for _, y in ipairs({ 0.25, 3.15 }) do
			propPart(model, "Band", cyl, Vector3.new(0.3, 3.05, 3.05), cf * CFrame.new(0, y, 0) * up, iron, Enum.Material.Metal)
		end
		-- (Each gear: where it sits on the lid, how wide, how many teeth.)
		for _, g in ipairs({ { -0.35, 0.2, 1.9, 10 }, { 0.85, -0.55, 1.1, 7 } }) do
			local at = cf * CFrame.new(g[1], 3.55, g[2])
			propPart(model, "Gear", cyl, Vector3.new(0.3, g[3], g[3]), at * up, steel, Enum.Material.Metal)
			for k = 1, g[4] do
				propPart(model, "Tooth", block, Vector3.new(0.26, 0.3, 0.3), at * CFrame.Angles(0, k * math.pi * 2 / g[4], 0) * CFrame.new(0, 0, -g[3] / 2 - 0.08), steel, Enum.Material.Metal)
			end
			propPart(model, "Hub", cyl, Vector3.new(0.4, 0.45, 0.45), at * CFrame.new(0, 0.1, 0) * up, brass, Enum.Material.Metal)
		end
		propPart(model, "CrankArm", block, Vector3.new(0.25, 1.1, 0.25), cf * CFrame.new(1.6, 2.2, 0), iron, Enum.Material.Metal)
		propPart(model, "CrankKnob", cyl, Vector3.new(0.6, 0.35, 0.35), cf * CFrame.new(1.85, 2.7, 0), Color3.fromRGB(96, 60, 38), Enum.Material.Wood)
		prop.hx, prop.hz = 1.5, 1.5
	elseif kind == "coffin" then
		-- Standing upright against nothing, lid facing a random way.
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(90 * math.random(0, 3)), 0)
		propPart(model, "Body", block, Vector3.new(2.4, 5, 1.3), cf * CFrame.new(0, 2.5, 0), Color3.fromRGB(70, 45, 35), Enum.Material.Wood)
		propPart(model, "Shoulders", block, Vector3.new(2.8, 1.4, 1.35), cf * CFrame.new(0, 3.6, 0), Color3.fromRGB(70, 45, 35), Enum.Material.Wood)
		propPart(model, "Lid", block, Vector3.new(2.1, 4.6, 0.25), cf * CFrame.new(0, 2.6, -0.75), Color3.fromRGB(95, 62, 44), Enum.Material.Wood)
		propPart(model, "CrossV", block, Vector3.new(0.25, 1.7, 0.12), cf * CFrame.new(0, 3.2, -0.92), Color3.fromRGB(215, 185, 110), Enum.Material.Metal)
		propPart(model, "CrossH", block, Vector3.new(1.0, 0.25, 0.12), cf * CFrame.new(0, 3.6, -0.92), Color3.fromRGB(215, 185, 110), Enum.Material.Metal)
		local _, _, hx, hz = boxOf(model.Shoulders)
		prop.hx, prop.hz = math.max(hx, 0.8), math.max(hz, 0.8)
	else
		-- A table, long along axis. Bullets fly over it until someone flips it.
		local L, D = 7, 3.6
		local cf = CFrame.new(x, 0, z) * (axis == "x" and CFrame.new() or CFrame.Angles(0, math.rad(90), 0))
		local top = propPart(model, "Top", block, Vector3.new(L, 0.4, D), cf * CFrame.new(0, 2.6, 0), Color3.fromRGB(110, 74, 48), Enum.Material.Wood)
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				propPart(model, "Leg", block, Vector3.new(0.4, 2.4, 0.4), cf * CFrame.new(sx * (L / 2 - 0.4), 1.2, sz * (D / 2 - 0.3)), Color3.fromRGB(80, 52, 34), Enum.Material.Wood)
			end
		end
		prop.axis = axis
		prop.hx, prop.hz = axis == "x" and L / 2 or D / 2, axis == "x" and D / 2 or L / 2
		prop.solid = false
		-- (Custom: no Roblox bubble. Each player's screen outlines the table whose prompt is showing and a tap on it
		-- flips it, see Table flips in GClient; F and the controller's X still trigger it as before.)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "FlipPrompt"
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.ActionText = "Flip"
		prompt.ObjectText = "Table"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = top
		prompt.Triggered:Connect(function(p)
			local root = rootOf(p)
			-- (Within 12 studs of it, so the prompt's reach of 8 plus some lag: never from across the room.)
			if root and p:GetAttribute("InRun") and not p:GetAttribute("Down") and (root.Position - top.Position).Magnitude <= 12 then flipTable(prop, root.Position) end
		end)
	end
	if kind == "urn" or kind == "bones" then
		-- Too short to reach bullet height, so an invisible box catches the shots.
		local hit = propPart(model, "Hit", block, Vector3.new(prop.hx * 2, 4, prop.hz * 2), CFrame.new(x, 2, z), Color3.new(), Enum.Material.SmoothPlastic)
		hit.Transparency = 1
		hit.CanCollide = false
		hit.CastShadow = false
	end
	for _, part in ipairs(model:GetChildren()) do partProp[part] = prop end
	model.Parent = prop.solid and solidProps or openProps
	table.insert(room.props, prop)
	table.insert(props, prop)
end

-- A random spot for a prop of half size hx, hz: clear of the doorways, pillars, other props and the
-- Keeper's landing spot (and a mini boss's).
local function freeSpot(room, rng, hx, hz)
	for _ = 1, 30 do
		local dx = (rng:NextNumber() - 0.5) * (room.w - 12)
		local dz = (rng:NextNumber() - 0.5) * (room.d - 12)
		local ok = not (math.abs(dx) < 9 and math.abs(dz) > room.d / 2 - 14) and not (math.abs(dz) < 9 and math.abs(dx) > room.w / 2 - 14)
		if (room.kind == "boss" or room.mini) and math.abs(dx) < 12 and math.abs(dz + 14) < 10 then ok = false end
		-- (Clear of a clock set in the floor: the belfry's puzzle and its clue.)
		for _, s in ipairs(Shared.SECRETS) do
			if s.kind == "clock" then
				local dial = s.room == room.id and s.dial or s.clue.room == room.id and s.clue.at
				local r = s.room == room.id and s.dialR + 6 or s.clue.r + 2
				if dial and math.abs(dx - dial.X) < r + hx and math.abs(dz - dial.Z) < r + hz then ok = false end
			end
		end
		-- (Clear of the words in a floor and the things to read: Shared.LORE's clear.)
		for _, piece in ipairs(Shared.LORE) do
			if piece.clear and piece.room == room.id and math.abs(dx - piece.at.X) < piece.clear + hx and math.abs(dz - piece.at.Z) < piece.clear + hz then ok = false end
		end
		for _, p in ipairs(room.pillars or {}) do
			if math.abs(dx - p[1]) < (p[3] or 4) / 2 + hx + 3 and math.abs(dz - p[2]) < (p[3] or 4) / 2 + hz + 3 then ok = false end
		end
		for _, q in ipairs(room.props) do
			if math.abs(room.x + dx - q.x) < q.hx + hx + 3 and math.abs(room.z + dz - q.z) < q.hz + hz + 3 then ok = false end
		end
		if ok then return room.x + dx, room.z + dz end
	end
end

local function buildProps(rng)
	solidProps:ClearAllChildren()
	openProps:ClearAllChildren()
	table.clear(props)
	table.clear(partProp)
	for _, room in ipairs(Shared.ROOMS) do
		room.props = {}
		if room.kind == "fight" or room.kind == "boss" then
			-- A floor with props of its own (the cathedral) uses its counts; the Crypt (and its copies) PROP_COUNTS.
			local own = Shared.FLOORS[room.floor].props
			for _, kind in ipairs({ "table", "barrel", "crate", "coffin", "urn", "bones", "bell", "pew", "candelabra", "orb", "telescope", "grandclock", "mantelclock", "gearbox" }) do
				local count = own and own[room.kind][kind] or not own and Shared.PROP_COUNTS[kind] or 0
				if not own and room.kind == "boss" and (kind == "crate" or kind == "coffin") then count = 0 end
				for _ = 1, count do
					local axis = rng:NextNumber() < 0.5 and "x" or "z"
					local hx, hz = 1.7, 1.7
					if kind == "table" then hx, hz = axis == "x" and 3.5 or 1.8, axis == "x" and 1.8 or 3.5 end
					if kind == "pew" then hx, hz = axis == "x" and 3.2 or 1, axis == "x" and 1 or 3.2 end
					if kind == "bell" then hx, hz = 1.9, 1.9 end
					if kind == "urn" or kind == "candelabra" or kind == "mantelclock" then hx, hz = 1, 1 end
					if kind == "gearbox" then hx, hz = 1.5, 1.5 end
					if kind == "orb" then hx, hz = 1.2, 1.2 end
					if kind == "telescope" or kind == "grandclock" then hx, hz = 1.6, 1.6 end
					if kind == "bones" then hx, hz = 1.3, 1.3 end
					local x, z = freeSpot(room, rng, hx, hz)
					if x then makeProp(kind, room, x, z, axis) end
				end
			end
		end
	end
end

-- (For the other parts.)
G.buildProps, G.damageProp, G.dropBlank, G.folderIn, G.partProp, G.props = buildProps, damageProp, dropBlank, folderIn, partProp, props
return true
