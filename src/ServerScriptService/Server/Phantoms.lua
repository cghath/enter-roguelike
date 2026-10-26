-- The server's part for the phantom crew.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Players, Shared, GoneRemote, gameState, Y, flat = G.Players, G.Shared, G.GoneRemote, G.gameState, G.Y, G.flat
local START_SPOT, party, rooms, enemies, enemyBullets, playerBullets = G.START_SPOT, G.party, G.rooms, G.enemies, G.enemyBullets, G.playerBullets
local outgoingShots, lobby, phantoms, phantomFolder, stopPhantoms, rootOf = G.outgoingShots, G.lobby, G.phantoms, G.phantomFolder, G.stopPhantoms, G.rootOf
local watching, toAudience, fx, testSwitch, bulletAt, makeLook = G.watching, G.toAudience, G.fx, G.testSwitch, G.bulletAt, G.makeLook
local HELD_SCALE, addGoldGlow, clampToRoom, damageEnemy, gunLook, lobBomb = G.HELD_SCALE, G.addGoldGlow, G.clampToRoom, G.damageEnemy, G.gunLook, G.lobBomb
local portalTimers = G.portalTimers

-- Phantoms ------------------------------------------------------------------------------------
-- The phantom crew (see the top): three ghosts with guns that clear the floor room by room, dodge, possess
-- weakened enemies and go down like players. Enemies target them like players (nearestPlayer), their shots
-- are ordinary player bullets, and enemy bullets that reach them are checked here. Nothing they do is saved.
-- (Test switch: the workspace attribute EnterNoPhantoms stops a new crew from starting.)
local PHANTOM_NAMES = { "Wisp", "Gloom", "Murk", "Shade", "Hollow", "Vesper", "Mothwing", "Cinder" }
local PHANTOM_GUNS = { "pistol", "repeater", "buster", "lance" }
local PHANTOM_ROUTE = { "hall", "chapel", "ossuary", "gate", "crypt" }
local PHANTOM_IDLE = 3 -- seconds of an empty dungeon (with someone to see it) before a crew goes down
local PHANTOM_ALONE = 15 -- seconds a crew keeps playing after the last person stops watching or walks away
local phantomAlone = 0
-- Tuned so a crew sometimes loses: a full-strength crew of three cleared the floor in about a minute.
local PHANTOM_DAMAGE = 0.5 -- share of a real shot's damage
local PHANTOM_FIRE = 2 -- times a player's time between shots
local PHANTOM_DODGE = 0.5 -- chance to roll away from a bullet heading at it
local PHANTOM_POSSESS = 0.5 -- chance it goes for a weakened enemy at all
local phantomIdle = 0
local crew = { stage = 1 } -- which room of the route the crew is heading for (or fighting in), and its path

-- The walk into route room i: from inside the room before it, through the corridor, well into the room.
local function phantomPath(i)
	local to, from = PHANTOM_ROUTE[i], PHANTOM_ROUTE[i - 1] or "start"
	for _, c in ipairs(Shared.CORRIDORS) do
		local a, aSide, b, bSide
		if c[1] == from and c[3] == to then
			a, aSide, b, bSide = c[1], c[2], c[3], c[4]
		elseif c[3] == from and c[1] == to then
			a, aSide, b, bSide = c[3], c[4], c[1], c[2]
		end
		if a then
			local door1, out1 = Shared.doorSpot(Shared.ROOM_BY_ID[a], aSide)
			local door2, out2 = Shared.doorSpot(Shared.ROOM_BY_ID[b], bSide)
			local function at(v) return Vector3.new(v.X, Y, v.Z) end
			return { at(door1 - out1 * 5), at(door1 + out1 * 2), at(door2 + out2 * 2), at(door2 - out2 * 11) }
		end
	end
end

local function makePhantom(name, pos)
	local model = Instance.new("Model")
	model.Name = name
	local ghost = Color3.fromRGB(200, 195, 255)
	local function part(partName, shape, size, offset, color, material, transparency)
		local p = Instance.new("Part")
		p.Name = partName
		p.Shape = shape
		p.Size = size
		p.CFrame = CFrame.new(pos + offset)
		p.Color = color
		p.Material = material
		p.Transparency = transparency or 0
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p:SetAttribute("BaseT", p.Transparency)
		p.Parent = model
		return p
	end
	local ball = Enum.PartType.Ball
	local root = part("Root", Enum.PartType.Block, Vector3.one, Vector3.zero, ghost, Enum.Material.SmoothPlastic, 1)
	local head = part("Head", ball, Vector3.one * 2.2, Vector3.new(0, 1.5, 0), ghost, Enum.Material.SmoothPlastic, 0.2)
	part("Body", ball, Vector3.one * 2.4, Vector3.new(0, -0.1, 0), ghost, Enum.Material.SmoothPlastic, 0.3)
	part("Tail", ball, Vector3.one * 1.4, Vector3.new(0, -1.4, 0.3), ghost, Enum.Material.SmoothPlastic, 0.45)
	for _, x in ipairs({ -0.45, 0.45 }) do
		part("Eye", Enum.PartType.Block, Vector3.new(0.38, 0.6, 0.15), Vector3.new(x, 1.6, -1.02), Color3.fromRGB(40, 30, 80), Enum.Material.Neon)
	end
	local light = Instance.new("PointLight")
	light.Color = ghost
	light.Range = 9
	light.Brightness = 0.8
	light.Parent = head
	-- A gun in its "hand".
	local gunId = PHANTOM_GUNS[math.random(#PHANTOM_GUNS)]
	local gun = gunLook(gunId, CFrame.new(pos))
	gun.Name = "Gun"
	gun:ScaleTo((HELD_SCALE[gunId] or 0.6) * 1.2)
	gun:PivotTo(CFrame.new(pos + Vector3.new(1.4, -0.1, -0.9)))
	for _, p in ipairs(gun:GetChildren()) do
		p.CanQuery = false
		p.CanTouch = false
		p:SetAttribute("BaseT", p.Transparency)
	end
	gun.Parent = model
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.new(8, 0, 1.5, 0)
	tag.StudsOffset = Vector3.new(0, 4, 0)
	tag.LightInfluence = 0
	tag.Parent = root
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = name
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = ghost
	label.TextStrokeTransparency = 0.3
	label.Parent = tag
	model.PrimaryPart = root
	model.Parent = phantomFolder
	return {
		name = name, model = model, root = root, pos = pos, face = Vector3.new(0, 0, -1), hp = Shared.START_HP, gun = gunId,
		lastShot = 0, invulnUntil = 0, dodgeUntil = 0, dodgeReady = 0, strafe = 1, strafeT = 0, wp = 1, bob = math.random() * 6,
	}
end

-- Shows a phantom as "normal", "ghost" (down) or "hidden" (inside a body).
local function phantomShow(ph, mode)
	for _, d in ipairs(ph.model:GetDescendants()) do
		local base = d:IsA("BasePart") and d:GetAttribute("BaseT")
		if base then
			d.Transparency = mode == "hidden" and 1 or mode == "ghost" and math.max(base, 0.8) or base
		end
	end
	ph.model:SetAttribute("Down", mode == "ghost")
end

local function phantomPossess(ph, e)
	local def = e.def
	G.killEnemy(e, true)
	fx("possess", e.pos, 0, def.name)
	ph.body, ph.bodyHP = e.kind, def.bodyHP
	ph.invulnUntil = os.clock() + 0.6
	local look = makeLook(e.kind, ph.model:GetPivot())
	look.Name = "BodyLook"
	for _, d in ipairs(look:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	if e.golden then addGoldGlow(look) end
	look.Parent = ph.model
end

-- Out of the body: bursting out clears nearby enemy bullets and knocks enemies back, as it does for players.
local function phantomEject(ph)
	local look = ph.model:FindFirstChild("BodyLook")
	if look then look:Destroy() end
	ph.body = nil
	if ph.down then return end
	local now = workspace:GetServerTimeNow()
	for id, b in pairs(enemyBullets) do
		if ((bulletAt(b, now - b.t0) - ph.pos) * flat).Magnitude < Shared.EJECT_RADIUS then enemyBullets[id] = nil end
	end
	for _, e in ipairs(enemies) do
		if not e.dead and ((e.pos - ph.pos) * flat).Magnitude < 10 then damageEnemy(e, 4) end
	end
	fx("eject", ph.pos, Shared.EJECT_RADIUS)
	ph.invulnUntil = os.clock() + 1
end

local function phantomHurt(ph)
	local now = os.clock()
	fx("ehit", ph.model)
	if ph.body then
		ph.invulnUntil = now + 0.5
		ph.bodyHP -= 1.5
		if ph.bodyHP <= 0 then phantomEject(ph) end
		return
	end
	ph.invulnUntil = now + Shared.HIT_INVULN
	ph.hp -= 1
	if ph.hp <= 0 then ph.down = true end
end

-- Fires at a spot with its gun (or the attack of the body it's in), a little less accurately than a player.
local function phantomShoot(ph, at)
	local attackId = ph.body and Shared.ENEMIES[ph.body].attack or ph.gun
	local attack = Shared.ATTACKS[attackId]
	local now = os.clock()
	if now - ph.lastShot < attack.cooldown * PHANTOM_FIRE then return end
	ph.lastShot = now
	local look = ph.model:FindFirstChild("BodyLook")
	if look then look:SetAttribute("ShotN", (look:GetAttribute("ShotN") or 0) + 1) end
	if attack.lob then
		lobBomb(ph.pos, Vector3.new(at.X, Y, at.Z), attack.flight, false, attack.damage * PHANTOM_DAMAGE, attack.blast)
		return
	end
	local dir = (at - ph.pos) * flat
	if dir.Magnitude < 0.5 then return end
	dir = dir.Unit
	local origin = ph.pos + dir * 1.5
	local base = math.deg(math.atan2(dir.X, -dir.Z)) + (math.random() - 0.5) * 10
	local t0 = workspace:GetServerTimeNow()
	local list = {}
	for _, off in ipairs(Shared.attackAngles(attack)) do
		local a = math.rad(base + off)
		local b = { x = origin.X, z = origin.Z, vx = math.sin(a) * attack.speed, vz = -math.cos(a) * attack.speed, t0 = t0, damage = attack.damage * PHANTOM_DAMAGE, radius = attack.radius, pierce = attack.pierce, hits = {} }
		table.insert(playerBullets, b)
		table.insert(list, { b.x, b.z, b.vx, b.vz, t0, attackId })
	end
	table.insert(outgoingShots, { list = list })
end

local function phantomMove(ph, dir, speed, dt, room)
	dir = dir * flat
	if dir.Magnitude < 0.01 then return end
	local pos = ph.pos + dir.Unit * speed * dt
	if room then pos = clampToRoom({ room = room, radius = 1 }, pos) end
	ph.pos = Vector3.new(pos.X, Y, pos.Z)
	ph.face = dir.Unit
end

local function startPhantomRun()
	G.runMode, G.daily = "phantom", nil
	G.resetRun()
	stopPhantoms()
	local names = table.clone(PHANTOM_NAMES)
	for i = 1, 3 do
		local name = table.remove(names, math.random(#names))
		table.insert(phantoms, makePhantom(name, Vector3.new(START_SPOT.Position.X + (i - 2) * 3, Y, START_SPOT.Position.Z)))
	end
	crew.stage = 1
	crew.path = phantomPath(1)
	G.runActive = true
	gameState:SetAttribute("RunMode", "phantom") -- (RunActive stays false, so the portals stay open)
end

-- True if someone would see a crew: they're watching, or standing near the scrying mirror.
local mirrorGlass = lobby:FindFirstChild("ScryingMirror", true)
mirrorGlass = mirrorGlass and mirrorGlass:FindFirstChild("Glass")
local function phantomViewers()
	for _, p in ipairs(Players:GetPlayers()) do
		if watching[p] then return true end
		local root = rootOf(p)
		if root and mirrorGlass and (root.Position - mirrorGlass.Position).Magnitude < 70 then return true end
	end
	return false
end

-- Starts a crew once the dungeon has sat empty for a moment and someone would see it (and nobody is counting
-- down in a portal); ends it a while after nobody is looking any more, so it isn't running for no one.
-- selene: allow(shadowing)
local function updatePhantomStarter(step)
	if G.runMode == "phantom" and G.runActive and not G.runOver then
		phantomAlone = phantomViewers() and 0 or phantomAlone + step
		if phantomAlone >= PHANTOM_ALONE then
			phantomAlone = 0
			G.endRun()
		end
		return
	end
	local counting = false
	for _, t in pairs(portalTimers) do
		if t then counting = true end
	end
	if G.runActive or counting or party.isRunServer or not phantomViewers() or testSwitch("EnterNoPhantoms") then
		phantomIdle = 0
		return
	end
	phantomIdle += step
	if phantomIdle >= PHANTOM_IDLE then
		phantomIdle = 0
		startPhantomRun()
	end
end

local function updatePhantoms(dt, now)
	if G.runMode ~= "phantom" or #phantoms == 0 then return end
	-- The crew moves on once its room is cleared.
	local goal = Shared.ROOM_BY_ID[PHANTOM_ROUTE[crew.stage]]
	if rooms[goal.id].status == "cleared" and crew.stage < #PHANTOM_ROUTE then
		crew.stage += 1
		crew.path = phantomPath(crew.stage)
		goal = Shared.ROOM_BY_ID[PHANTOM_ROUTE[crew.stage]]
		for _, ph in ipairs(phantoms) do ph.wp = 1 end
	end
	local fighting = rooms[goal.id].status == "fighting" and not G.runOver
	-- Where every enemy bullet is now, for dodging and hits.
	local near = {}
	if fighting then
		local serverNow = workspace:GetServerTimeNow()
		for id, b in pairs(enemyBullets) do
			table.insert(near, { id = id, b = b, p = bulletAt(b, serverNow - b.t0) })
		end
	end
	for i, ph in ipairs(phantoms) do
		local room = Shared.roomAt(ph.pos, 1)
		ph.room = room
		if ph.down then
			-- A downed phantom drifts after a crewmate who's still up.
			for _, o in ipairs(phantoms) do
				if not o.down then
					if ((o.pos - ph.pos) * flat).Magnitude > 5 then phantomMove(ph, o.pos - ph.pos, 10, dt, nil) end
					break
				end
			end
		elseif fighting and room == goal then
			local target, td, weak, wd
			for _, e in ipairs(enemies) do
				if not e.dead and e.room == goal then
					local d = ((e.pos - ph.pos) * flat).Magnitude
					if not td or d < td then target, td = e, d end
					if e.weak and e.phantomPick == nil then e.phantomPick = math.random() < PHANTOM_POSSESS end
					if e.weak and e.phantomPick and not e.def.boss and not ph.body and not e.claimed and d < 30 and (not wd or d < wd) then weak, wd = e, d end
				end
			end
			if weak then
				-- Hurries over to possess it.
				if wd < Shared.POSSESS_RANGE + weak.radius - 1 then
					weak.claimed = true
					phantomPossess(ph, weak)
				else
					phantomMove(ph, weak.pos - ph.pos, 18, dt, goal)
				end
			elseif now < ph.dodgeUntil then
				phantomMove(ph, ph.dodgeDir, Shared.ROLL_SPEED, dt, goal)
			else
				-- Rolls sideways out of the way of a bullet heading at it (not every time; they're not perfect).
				local threat
				for _, nb in ipairs(near) do
					local to = (ph.pos - nb.p) * flat
					if to.Magnitude < 5 and Vector3.new(nb.b.vx, 0, nb.b.vz):Dot(to) > 0 then
						threat = nb
						break
					end
				end
				if threat and now > ph.dodgeReady then
					ph.dodgeReady = now + 0.9
					if math.random() < PHANTOM_DODGE then
						local v = Vector3.new(threat.b.vx, 0, threat.b.vz).Unit
						ph.dodgeDir = Vector3.new(-v.Z, 0, v.X) * (math.random() < 0.5 and 1 or -1)
						ph.dodgeUntil = now + Shared.ROLL_TIME
					end
				elseif target then
					-- Keeps a fighting distance, circles, and spreads out from the others.
					ph.strafeT -= dt
					if ph.strafeT <= 0 then
						ph.strafeT = 1.2 + math.random() * 1.8
						ph.strafe = math.random() < 0.5 and 1 or -1
					end
					local to = (target.pos - ph.pos) * flat
					local u = to.Magnitude > 0.1 and to.Unit or Vector3.zAxis
					local want = Vector3.new(-u.Z, 0, u.X) * ph.strafe
					if td > 18 then want += u elseif td < 10 then want -= u end
					for _, o in ipairs(phantoms) do
						local away = (ph.pos - o.pos) * flat
						if o ~= ph and away.Magnitude < 5 and away.Magnitude > 0.01 then want += away.Unit * 1.5 end
					end
					phantomMove(ph, want, 14, dt, goal)
				end
			end
			if target then
				local to = (target.pos - ph.pos) * flat
				if to.Magnitude > 0.1 then ph.face = to.Unit end
				phantomShoot(ph, target.pos)
			end
			-- Enemy bullets that reach it (rolling dodges them, like a player's roll).
			if now >= ph.invulnUntil and now >= ph.dodgeUntil then
				for _, nb in ipairs(near) do
					if enemyBullets[nb.id] and ((nb.p - ph.pos) * flat).Magnitude < Shared.ENEMY_BULLET_RADIUS + Shared.PLAYER_RADIUS then
						enemyBullets[nb.id] = nil
						toAudience(GoneRemote, nb.id)
						phantomHurt(ph)
						break
					end
				end
			end
		else
			-- Walking to the next room, a little apart from each other.
			local path = crew.path
			local spot = path and path[math.min(ph.wp, #path)]
			if spot then
				local to = (spot + Vector3.new((i - 2) * 2.5, 0, (i - 2) * 1.5) - ph.pos) * flat
				if to.Magnitude < 1.5 then
					if ph.wp < #path then ph.wp += 1 end
				else
					phantomMove(ph, to, 16, dt, (ph.wp == 1 or ph.wp == #path) and room or nil)
				end
			end
		end
		-- A body wears out.
		if ph.body then
			ph.bodyHP -= Shared.ENEMIES[ph.body].decay * dt
			if ph.bodyHP <= 0 then phantomEject(ph) end
		end
		local mode = ph.body and "hidden" or ph.down and "ghost" or "normal"
		if mode ~= ph.shown then
			ph.shown = mode
			phantomShow(ph, mode)
		end
		local bob = ph.body and 0 or math.sin(now * 3 + ph.bob) * 0.25
		ph.model:PivotTo(CFrame.lookAt(ph.pos, ph.pos + ph.face) + Vector3.new(0, bob, 0))
	end
end

-- (For the other parts.)
G.updatePhantomStarter, G.updatePhantoms = updatePhantomStarter, updatePhantoms
return true
