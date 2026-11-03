-- The server's part for the special guns.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Shared, remote, ShootRemote, HitRemote, RollRemote, BlankRemote = G.Shared, G.remote, G.ShootRemote, G.HitRemote, G.RollRemote, G.BlankRemote
local PossessRemote, GoneRemote, FxRemote, Y, flat, tower = G.PossessRemote, G.GoneRemote, G.FxRemote, G.Y, G.flat, G.tower
local enemies, enemyBullets, playerBullets, outgoingShots, forgiveRecent, info = G.enemies, G.enemyBullets, G.playerBullets, G.outgoingShots, G.forgiveRecent, G.info
local rayParams, rootOf, toAudience, fx, testSwitch, awardBadge = G.rayParams, G.rootOf, G.toAudience, G.fx, G.testSwitch, G.awardBadge
local onboardingStep, bulletAt, wearBody, setWalk, clips, addGoldGlow = G.onboardingStep, G.bulletAt, G.wearBody, G.setWalk, G.clips, G.addGoldGlow
local clampToRoom, damageEnemy, lobBomb, markSeen, special = G.clampToRoom, G.damageEnemy, G.lobBomb, G.markSeen, G.special

-- Special guns ------------------------------------------------------------------------------
-- Crow Caller and Lich's Lantern (Shared.CROWS, LANTERN), and the co-op soul burst when two players' bullets
-- meet (Shared.CLASH). Players' screens draw all of it from attributes (Crows, Lantern, LanternOpen on the
-- player) and fx.
special.lanternRemote = remote("Lantern") -- ("open", bool), ("soak", { enemy bullet ids it swallowed }), or ("block", ids)
special.aimRemote = remote("Aim") -- where a Crow Caller is aiming, a few times a second

function special.reset(player)
	special.crows[player] = nil
	for _, name in ipairs({ "Crows", "Lantern", "LanternOpen" }) do
		player:SetAttribute(name, nil)
	end
end

-- Crow Caller: a shot adds a crow to the flock (a full flock's oldest crow is refreshed instead).
function special.addCrow(player)
	local flock = special.crows[player] or { list = {}, nextDive = 0 }
	special.crows[player] = flock
	local now = os.clock()
	if #flock.list >= Shared.CROWS.max then
		table.sort(flock.list, function(a, b) return a.born < b.born end)
		flock.list[1].born = now
	else
		table.insert(flock.list, { born = now })
	end
	player:SetAttribute("Crows", #flock.list)
end
-- The enemy nearest where a player aims, within reach of them and in their room.
function special.crowTarget(player, root)
	local i = info[player]
	local aim = i and i.aim or root.Position
	local room = Shared.roomAt(root.Position)
	local best, bestD
	for _, e in ipairs(enemies) do
		if not e.dead and e.room == room and ((e.pos - root.Position) * flat).Magnitude < Shared.CROWS.reach then
			local d = ((e.pos - aim) * flat).Magnitude
			if not bestD or d < bestD then best, bestD = e, d end
		end
	end
	return best
end
-- A Crow Caller shot that missed everything: a crow rises from where it landed and joins the flock.
function special.missCrow(player, pos)
	fx("crowrise", player.UserId, pos, Shared.CROWS.rise)
	local myRun = G.runId
	task.delay(Shared.CROWS.rise, function()
		if myRun == G.runId and player.Parent and player:GetAttribute("InRun") and not player:GetAttribute("Down") then special.addCrow(player) end
	end)
end
-- Every frame: old crows fly off, and a crow dives (and is spent) every so often.
function special.updateCrows(now)
	local C = Shared.CROWS
	for player, flock in pairs(special.crows) do
		for k = #flock.list, 1, -1 do
			if now - flock.list[k].born > C.life then table.remove(flock.list, k) end
		end
		local count = #flock.list > 0 and #flock.list or nil
		if player:GetAttribute("Crows") ~= count then player:SetAttribute("Crows", count) end
		local root = player.Parent and rootOf(player)
		if not count or not player.Parent then
			special.crows[player] = nil
		elseif root and now >= flock.nextDive and player:GetAttribute("InRun") and not player:GetAttribute("Down") then
			local target = special.crowTarget(player, root)
			if target then
				flock.nextDive = now + C.every
				table.remove(flock.list, 1)
				player:SetAttribute("Crows", #flock.list > 0 and #flock.list or nil)
				fx("crowdive", player.UserId, target.model, C.out)
				local myRun, damage = G.runId, C.damage * (player:GetAttribute("DmgMult") or 1)
				task.delay(C.out, function()
					if myRun == G.runId and not target.dead then damageEnemy(target, damage) end
				end)
			end
		end
	end
end
special.aimRemote.OnServerEvent:Connect(function(player, aim)
	local i = info[player]
	if i and typeof(aim) == "Vector3" then i.aim = aim end
end)

-- Lich's Lantern: opening it starts a timer (it shuts by itself after L.open seconds, a little later than the
-- player's screen fires it), and shutting it starts the cooldown.
function special.setLantern(player, open)
	local i = info[player]
	if not i then return end
	player:SetAttribute("LanternOpen", open)
	setWalk(player)
	if open then
		local at = os.clock()
		i.lanternAt = at
		task.delay(Shared.LANTERN.open + 0.3, function()
			if i.lanternAt == at and player:GetAttribute("LanternOpen") then special.setLantern(player, nil) end
		end)
	else
		i.lanternReady = os.clock() + Shared.LANTERN.cooldown
	end
end
-- Opening and shutting it, and the enemy bullets it swallowed (judged on the player's screen; here only
-- bullets that can't have been near them are turned down). Each one is a shot it fires back on release.
special.lanternRemote.OnServerEvent:Connect(function(player, action, data)
	local root = rootOf(player)
	local i = info[player]
	local L = Shared.LANTERN
	if action == "open" then
		-- (Not while it's cooling down; a little slack for lag.)
		local open = data == true and root and i and os.clock() >= (i.lanternReady or 0) - 0.3 and player:GetAttribute("InRun") and not player:GetAttribute("Down")
			and (player:GetAttribute("Body") or "") == "" and Shared.gunAttack(player).lantern and true or nil
		if open ~= player:GetAttribute("LanternOpen") then special.setLantern(player, open) end
	elseif action == "soak" and player:GetAttribute("LanternOpen") and root and type(data) == "table" then
		local now = workspace:GetServerTimeNow()
		local n = player:GetAttribute("Lantern") or 0
		local mouth = root.Position + (root.CFrame.LookVector * flat).Unit * L.ahead
		for k = 1, math.min(#data, 15) do
			local b = enemyBullets[data[k]]
			if b and ((bulletAt(b, now - b.t0) - mouth) * flat).Magnitude < L.radius + 3 then
				enemyBullets[data[k]] = nil
				toAudience(GoneRemote, data[k])
				n = math.min(L.max, n + 1)
			end
		end
		player:SetAttribute("Lantern", n > 0 and n or nil)
	elseif action == "block" and root and type(data) == "table" then
		-- A Shield Knight's (or Bulwark's) shield stopped these on the player's screen: gone for everyone, so a
		-- teammate behind them is covered too. (Only bullets that can have been at the shield.)
		local body = player:GetAttribute("Body") or ""
		local def = Shared.ENEMIES[body]
		if not def or not Shared.ATTACKS[def.attack].shield then return end
		local now = workspace:GetServerTimeNow()
		for k = 1, math.min(#data, 15) do
			local b = enemyBullets[data[k]]
			if b and ((bulletAt(b, now - b.t0) - root.Position) * flat).Magnitude < Shared.PLAYER_RADIUS + 4 then
				enemyBullets[data[k]] = nil
				toAudience(GoneRemote, data[k])
			end
		end
	end
end)

-- A shot was just fired: a Crow Caller's adds a crow to the flock; every toll-th pull of a Bell Blunderbuss tolls;
-- every Shared.SMOKE.every-th swing of a Censer Flail leaves smoke.
function special.onShoot(player, attack)
	if attack.crow then special.addCrow(player) end
	local i, root = info[player], rootOf(player)
	if not i or not root then return end
	if attack.toll then
		i.tolls = (i.tolls or 0) + 1
		if i.tolls >= attack.toll then
			i.tolls = 0
			special.wipe(root.Position, attack.tollRadius)
			fx("toll", root.Position, attack.tollRadius)
			tower.blastSecrets(root.Position, attack.tollRadius)
		end
		player:SetAttribute("Tolls", i.tolls)
	end
	i.swings = attack.smoke and (i.swings or 0) + 1 or 0
	if attack.smoke and i.swings >= Shared.SMOKE.every then
		i.swings = 0
		local S = Shared.SMOKE
		table.insert(special.smokes, { pos = root.Position, untilT = os.clock() + S.life })
		fx("smoke", root.Position, S.radius, S.life)
	end
end

-- Wipes out the enemy bullets within radius of pos (the players' screens are told by the fx that goes with it).
function special.wipe(pos, radius)
	local now = workspace:GetServerTimeNow()
	for id, eb in pairs(enemyBullets) do
		if ((bulletAt(eb, now - eb.t0) - pos) * flat).Magnitude < radius then enemyBullets[id] = nil end
	end
end

-- The damage of shots a gun's shot breaks into (Rose Window shards, Gear Grinder gears): the shooter's cards carry
-- on into them, Berserker's bonus, Hot Rounds and Cracked Skull. (Ownerless ones, from props, get none.)
function special.formDamage(attack, owner)
	if not owner or typeof(owner) ~= "Instance" then return attack.damage end
	local bonus = (owner:GetAttribute("PistolDmg") or Shared.ATTACKS.pistol.damage) - Shared.ATTACKS.pistol.damage
	return (attack.damage + bonus) * (owner:GetAttribute("DmgMult") or 1) * (owner:GetAttribute("GunMult") or 1)
end

-- Rose Window: a shard that hits an enemy shatters into its split attack, flying on from there (and not
-- hitting that enemy again). Everyone's screen is sent the new shards, the shooter's too.
function special.split(b, _from, _to, e)
	local attack = Shared.ATTACKS[b.split]
	local heading = math.deg(math.atan2(b.vx, -b.vz))
	local at = e.pos - Vector3.new(b.vx, 0, b.vz).Unit * e.radius * 0.5
	local t0 = workspace:GetServerTimeNow()
	local damage = special.formDamage(attack, b.owner)
	local list = {}
	for _, off in ipairs(attack.angles) do
		local a = math.rad(heading + off)
		local s = { x = at.X, z = at.Z, vx = math.sin(a) * attack.speed, vz = -math.cos(a) * attack.speed, t0 = t0, damage = damage, radius = attack.radius, pierce = false, bounce = 0,
			life = attack.life, home = attack.home, owner = b.owner, kind = b.split, hits = { [e] = true } }
		table.insert(playerBullets, s)
		table.insert(list, { s.x, s.z, s.vx, s.vz, t0, b.split, s.radius, false, 0, b.owner and typeof(b.owner) == "Instance" and b.owner.UserId or 0 })
	end
	table.insert(outgoingShots, { list = list })
	fx("shatter", Vector3.new(at.X, Y, at.Z))
end

-- Gear Grinder: a gear that hits a wall breaks into its wallSplit attack, three smaller gears flying on off the
-- wall (fanned round the way it would have bounced). Everyone's screen is sent them, the shooter's too.
function special.wallSplit(b, hit)
	local attack = Shared.ATTACKS[b.wallSplit]
	local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
	n = n.Magnitude > 0.01 and n.Unit or -Vector3.new(b.vx, 0, b.vz).Unit
	local v = Vector3.new(b.vx, 0, b.vz)
	v -= 2 * v:Dot(n) * n
	local heading = math.deg(math.atan2(v.X, -v.Z))
	local at = hit.Position + n * (attack.radius + 0.3)
	local t0 = workspace:GetServerTimeNow()
	local damage = special.formDamage(attack, b.owner)
	local list = {}
	for _, off in ipairs(attack.angles) do
		local a = math.rad(heading + off)
		local s = { x = at.X, z = at.Z, vx = math.sin(a) * attack.speed, vz = -math.cos(a) * attack.speed, t0 = t0, damage = damage, radius = attack.radius, pierce = attack.pierce,
			bounce = (attack.bounce or 0) + (b.owner and typeof(b.owner) == "Instance" and b.owner:GetAttribute("Bounce") or 0), life = attack.life,
			owner = b.owner, kind = b.wallSplit, hits = {} }
		table.insert(playerBullets, s)
		table.insert(list, { s.x, s.z, s.vx, s.vz, t0, b.wallSplit, s.radius, s.pierce, s.bounce, b.owner and typeof(b.owner) == "Instance" and b.owner.UserId or 0 })
	end
	table.insert(outgoingShots, { list = list })
	fx("gearsplit", Vector3.new(at.X, Y, at.Z))
end

-- Storm Coil: a bolt that hits an enemy arcs on to the nearest enemy it hasn't touched (in reach, and not through a
-- wall), again and again, each hit weaker (Shared.ATTACKS.storm). Screens draw the arcs (fx "arc") and the stuns.
function special.arc(b, e)
	local attack = Shared.ATTACKS[b.kind]
	local points, touched = { e.pos }, { [e] = true }
	special.shock(e, attack)
	local damage, from = b.damage, e
	for _ = 1, attack.chain do
		damage *= attack.chainFalloff
		local best, bestD
		for _, o in ipairs(enemies) do
			local d = not o.dead and not touched[o] and ((o.pos - from.pos) * flat).Magnitude
			if d and d < attack.chainRange + o.radius and (not bestD or d < bestD) and not workspace:Raycast(from.pos, (o.pos - from.pos) * flat, rayParams) then
				best, bestD = o, d
			end
		end
		if not best then break end
		touched[best] = true
		table.insert(points, best.pos)
		damageEnemy(best, damage)
		special.shock(best, attack)
		from = best
	end
	fx("arc", points)
end
-- The first time a Storm Coil's lightning touches an enemy, it's stunned (dazed) for a moment. Not bosses.
function special.shock(e, attack)
	if e.shocked or e.dead or e.def.boss then return end
	e.shocked = true
	e.dazedUntil = math.max(e.dazedUntil, os.clock() + attack.stun)
	fx("stun", e.model, attack.stun)
end

-- Holy Water Sprayer: a drop that lands leaves a burning puddle there, or tops up one close by.
special.puddles, special.smokes = {}, {}
function special.addPuddle(owner, pos)
	local P = Shared.PUDDLE
	local now = os.clock()
	local mine = 0
	for _, pd in ipairs(special.puddles) do
		if pd.owner == owner then
			if ((pd.pos - pos) * flat).Magnitude < P.radius * 0.7 then
				-- (Topped up. Screens only hear about it when their pool is about to dry up.)
				if pd.untilT - now < 1.5 then fx("puddle", Vector3.new(pd.pos.X, 0, pd.pos.Z), P.radius, P.life) end
				pd.untilT = now + P.life
				return
			end
			mine += 1
		end
	end
	if mine >= P.max then
		for k, pd in ipairs(special.puddles) do
			if pd.owner == owner then
				table.remove(special.puddles, k)
				break
			end
		end
	end
	-- selene: allow(shadowing)
	local mult = owner and typeof(owner) == "Instance" and owner:GetAttribute("DmgMult") or 1
	table.insert(special.puddles, { owner = owner, pos = Vector3.new(pos.X, Y, pos.Z), untilT = now + P.life, nextTick = now + P.tick, damage = P.damage * mult })
	fx("puddle", Vector3.new(pos.X, 0, pos.Z), P.radius, P.life)
end

-- Every frame: puddles burn the enemies standing in them; censer smoke swallows enemy bullets.
function special.updateFields(now)
	for k = #special.puddles, 1, -1 do
		local pd = special.puddles[k]
		if now > pd.untilT then
			table.remove(special.puddles, k)
		elseif now >= pd.nextTick then
			pd.nextTick = now + Shared.PUDDLE.tick
			for _, e in ipairs(enemies) do
				if not e.dead and ((e.pos - pd.pos) * flat).Magnitude < Shared.PUDDLE.radius + e.radius * 0.5 then damageEnemy(e, pd.damage) end
			end
		end
	end
	for k = #special.smokes, 1, -1 do
		local sm = special.smokes[k]
		if now > sm.untilT then
			table.remove(special.smokes, k)
		else
			special.wipe(sm.pos, Shared.SMOKE.radius)
		end
	end
end

-- Co-op: two players' bullets that meet this frame (each moved in a straight line from fx0, fz0 to lx, lz) pop
-- in a soul burst. (Test switch EnterTestClash: your own bullets from different trigger pulls count too.)
function special.burst(pos, damage)
	for _, e in ipairs(enemies) do
		if not e.dead and ((e.pos - pos) * flat).Magnitude < Shared.CLASH.radius + e.radius then damageEnemy(e, damage) end
	end
	local now = workspace:GetServerTimeNow()
	for id, eb in pairs(enemyBullets) do
		if ((bulletAt(eb, now - eb.t0) - pos) * flat).Magnitude < Shared.CLASH.radius then enemyBullets[id] = nil end
	end
	fx("clash", pos, Shared.CLASH.radius)
end
special.clashAt = {} -- "userId:userId" -> when that pair last burst (see Shared.CLASH.cooldown)
function special.clash()
	local n = #playerBullets
	if n < 2 then return end
	local selfToo = testSwitch("EnterTestClash")
	local popped = {}
	local clock = os.clock()
	for a = 1, n do
		local b = playerBullets[a]
		if b.owner and b.fx0 and not b.stuck and not popped[b] then
			for k = a + 1, n do
				local c = playerBullets[k]
				if c.owner and c.fx0 and not c.stuck and not popped[c] and (c.owner ~= b.owner or selfToo and math.abs((c.born or c.t0) - (b.born or b.t0)) > 0.1) then
					-- Their closest approach this frame.
					local px, pz = b.fx0 - c.fx0, b.fz0 - c.fz0
					local vx, vz = (b.lx - b.fx0) - (c.lx - c.fx0), (b.lz - b.fz0) - (c.lz - c.fz0)
					local vv = vx * vx + vz * vz
					local t = vv > 1e-6 and math.clamp(-(px * vx + pz * vz) / vv, 0, 1) or 0
					local dx, dz = px + vx * t, pz + vz * t
					local u, w = b.owner.UserId, c.owner.UserId
					local pair = math.min(u, w) .. ":" .. math.max(u, w)
					if dx * dx + dz * dz < (b.radius + c.radius + 0.3) ^ 2 and clock >= (special.clashAt[pair] or 0) + Shared.CLASH.cooldown then
						special.clashAt[pair] = clock
						popped[b], popped[c] = true, true
						local pos = Vector3.new(b.fx0 + (b.lx - b.fx0) * t, Y, b.fz0 + (b.lz - b.fz0) * t)
						special.burst(pos, (b.damage + c.damage) * Shared.CLASH.mult)
						break
					end
				end
			end
		end
	end
	if next(popped) then
		for k = #playerBullets, 1, -1 do
			if popped[playerBullets[k]] then table.remove(playerBullets, k) end
		end
	end
end

-- charge: how charged a Soul Charger shot was (0 to 1).
ShootRemote.OnServerEvent:Connect(function(player, origin, dir, charge)
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then return end
	-- (Real numbers only: an infinity or not-a-number would make bullets that every screen then has to draw.)
	if not (origin.Magnitude < 1e6 and dir.Magnitude < 1e6) then return end
	local i = info[player]
	local root = rootOf(player)
	if not i or not root or not player:GetAttribute("InRun") or player:GetAttribute("Down") then return end
	local body = player:GetAttribute("Body")
	local gunId = player:GetAttribute("Gun") or "pistol"
	local attack, attackId
	if body ~= "" then
		attackId = Shared.ENEMIES[body].attack
		attack = Shared.ATTACKS[attackId]
	else
		attack, attackId = Shared.gunAttack(player) -- (the Two-Faced Revolver's current face)
	end
	local cooldown = attack.cooldown * (attack.gun and player:GetAttribute("FireRate") or 1)
	local now = os.clock()
	if now - i.lastShot < cooldown * 0.75 then return end
	if attack.gun and not clips.use(player, i, Shared.ATTACKS[gunId] or attack, gunId) then return end
	local sinceLast = now - i.lastShot
	i.lastShot = now
	dir = dir * flat
	if dir.Magnitude < 0.01 then return end
	special.onShoot(player, attack)
	if attack.lob then
		-- A lobbed bomb lands where you aimed (dir's length is the distance), up to the attack's range.
		local land = root.Position + dir.Unit * math.clamp(dir.Magnitude, 6, attack.range)
		local damage = attack.damage + (attack.gun and player:GetAttribute("PistolDmg") - Shared.ATTACKS.pistol.damage or 0)
		local mult = attack.gun and player:GetAttribute("GunMult") or player:GetAttribute("HostDmg") or 1
		lobBomb(root.Position, Vector3.new(land.X, Y, land.Z), attack.flight, false, damage * (player:GetAttribute("DmgMult") or 1) * mult, attack.blast)
		local look = player.Character and player.Character:FindFirstChild("BodyLook")
		if look then look:SetAttribute("ShotN", (look:GetAttribute("ShotN") or 0) + 1) end
		return
	end
	dir = dir.Unit
	if typeof(origin) ~= "Vector3" or ((origin - root.Position) * flat).Magnitude > 7 -- (a long gun's muzzle is ~5 out)
		or workspace:Raycast(root.Position, (origin - root.Position) * flat, rayParams) then
		origin = root.Position
	end
	-- Berserker adds to whichever gun you hold, and Hot Rounds (the card or the chest's) multiply it.
	local damage = attack.gun and attack.damage + player:GetAttribute("PistolDmg") - Shared.ATTACKS.pistol.damage or attack.damage
	damage *= player:GetAttribute("DmgMult") or 1
	if attack.gun then damage *= player:GetAttribute("GunMult") or 1 end
	if attack.active then damage *= Shared.radDamage(player:GetAttribute("RadLevel") or 0) end -- Heartbeat Revolver beats in a row
	if not attack.gun then damage *= player:GetAttribute("HostDmg") or 1 end -- Brutal / Hungry Hosts cards
	-- Gun cards: extra shots, bigger shots, piercing and bouncing.
	local angles, radius, pierce, bounce = Shared.shotStats(attack, player)
	if attack.charge then
		-- Soul Charger: no more charge than the time since the last shot allows. A quarter charge or more grows the
		-- shot toward chargedDamage and chargedRadius, and from 60% it pierces.
		charge = tonumber(charge) or 0
		charge = charge == charge and math.clamp(math.min(charge, sinceLast / attack.charge), 0, 1) or 0
		if charge >= 0.25 then
			damage *= 1 + (attack.chargedDamage / attack.damage - 1) * charge
			radius *= 1 + (attack.chargedRadius / attack.radius - 1) * charge
			pierce = pierce or charge >= 0.6
		end
	end
	-- (A Cuckoo's shots hang a moment before they fly; a Second Hand's leave an echo hanging that flies later.)
	local starts = { attack.hang or 0, attack.echo }
	local function volley(from, aim)
		local base = math.deg(math.atan2(aim.X, -aim.Z))
		local fired = workspace:GetServerTimeNow()
		local list = {}
		for _, wait in ipairs(starts) do
			local t0 = fired + wait
			for _, off in ipairs(angles) do
				local a = math.rad(base + off)
				local b = { x = from.X, z = from.Z, vx = math.sin(a) * attack.speed, vz = -math.cos(a) * attack.speed, t0 = t0, damage = damage, radius = radius, pierce = pierce, bounce = bounce,
					home = attack.home, boomerang = attack.boomerang, curl = attack.curl, life = attack.life, owner = player, kind = attackId, hits = {},
					split = attack.split, wallSplit = attack.wallSplit, recall = attack.recall, puddle = attack.puddle, chain = attack.chain }
				table.insert(playerBullets, b)
				table.insert(list, { b.x, b.z, b.vx, b.vz, t0, attackId, radius, pierce, bounce, player.UserId })
			end
		end
		table.insert(outgoingShots, { shooter = player, list = list })
	end
	volley(origin, dir)
	if attack.lantern then player:SetAttribute("Lantern", nil) end -- (everything it swallowed just went out)
	-- Coffin Nailer: the rest of the burst follows from wherever you are by then (from the same spot by your hand).
	local myRun = G.runId
	local off = (origin - root.Position) * flat
	for k = 1, (attack.burst or 1) - 1 do
		task.delay(k * attack.burstGap, function()
			local r = rootOf(player)
			if myRun == G.runId and r and player:GetAttribute("InRun") and not player:GetAttribute("Down") then volley(r.Position + off, dir) end
		end)
	end
	local look = body ~= "" and player.Character and player.Character:FindFirstChild("BodyLook")
	if look then look:SetAttribute("ShotN", (look:GetAttribute("ShotN") or 0) + 1) end
end)

HitRemote.OnServerEvent:Connect(function(player, id)
	local b = enemyBullets[id]
	local root = rootOf(player)
	if not b or not root then return end
	local pos = bulletAt(b, workspace:GetServerTimeNow() - b.t0)
	if ((pos - root.Position) * flat).Magnitude > 12 then return end -- a loose check: dodging is judged on the player's screen
	enemyBullets[id] = nil
	toAudience(GoneRemote, id)
	G.hurtPlayer(player, 1)
	forgiveRecent(player)
end)

RollRemote.OnServerEvent:Connect(function(player)
	local i = info[player]
	local now = os.clock()
	-- Only a real roll counts: in a run, not down, and not before the last one plus its cooldown is over (a little
	-- early is allowed for lag). So even spamming the remote can't stay safe longer than the fastest real roller.
	if not i or not player:GetAttribute("InRun") or player:GetAttribute("Down") or now < (i.nextRoll or 0) then return end
	i.nextRoll = now + Shared.ROLL_TIME + Shared.ROLL_COOLDOWN + (player:GetAttribute("RollDelay") or 0) - 0.05
	i.rollUntil = now + Shared.ROLL_TIME
	i.rollHits = {}
	forgiveRecent(player)
end)

BlankRemote.OnServerEvent:Connect(function(player)
	if not player:GetAttribute("InRun") then return end
	local i = info[player]
	local root = rootOf(player)
	local blanks = player:GetAttribute("Blanks") or 0
	if not i or not root or G.runOver or player:GetAttribute("Down") or blanks <= 0 or os.clock() - i.lastBlank < 1 then return end
	i.lastBlank = os.clock()
	player:SetAttribute("Blanks", blanks - 1)
	table.clear(enemyBullets)
	tower.blastSecrets(root.Position, 26) -- (a ward breaks a cracked wall close by)
	-- Pushes nearby enemies back.
	for _, e in ipairs(enemies) do
		local away = (e.pos - root.Position) * flat
		if not e.dead and away.Magnitude < 16 and away.Magnitude > 0.1 then
			e.pos = clampToRoom(e, e.pos + away.Unit * 6)
		end
	end
	fx("blank", root.Position)
end)

PossessRemote.OnServerEvent:Connect(function(player)
	if not player:GetAttribute("InRun") then return end
	local root = rootOf(player)
	if not root or G.runOver or player:GetAttribute("Down") then return end
	if player:GetAttribute("Body") ~= "" then
		G.eject(player)
		return
	end
	local best, bestD
	for _, e in ipairs(enemies) do
		local d = ((e.pos - root.Position) * flat).Magnitude
		if not e.dead and e.weak and d < Shared.possessRange(player) + e.radius and (not bestD or d < bestD) then
			best, bestD = e, d
		end
	end
	if not best then
		FxRemote:FireClient(player, "nopossess")
		return
	end
	local def = best.def
	G.killEnemy(best, true)
	fx("possess", best.pos, player.UserId, def.name)
	player:SetAttribute("Body", best.kind)
	local bodyHP = def.bodyHP * (player:GetAttribute("BodyMult") or 1) -- Sturdy Hosts cards
	player:SetAttribute("BodyHP", bodyHP)
	player:SetAttribute("BodyMax", bodyHP)
	wearBody(player, best.kind)
	if best.golden and player.Character:FindFirstChild("BodyLook") then addGoldGlow(player.Character.BodyLook) end
	-- Possessing one adds it to your Bestiary.
	markSeen(player, best.kind, def.name)
	if best.golden then markSeen(player, best.kind .. "_golden", "Golden " .. def.name) end
	awardBadge(player, "possess")
	onboardingStep(player, 3)
	setWalk(player)
	info[player].invulnUntil = os.clock() + 0.6
end)

return true
