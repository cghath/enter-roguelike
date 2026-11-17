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
	-- (And a Graftvine's graft, see below. Not its gap, GraftReady, which a gun swap mustn't end: resetPlayer does.)
	special.endGraft(player)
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
					if myRun == G.runId and not target.dead then damageEnemy(target, damage, player) end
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
		damageEnemy(best, damage, special.gunner(b))
		special.shock(best, attack)
		from = best
	end
	fx("arc", points)
end
-- The first time a Storm Coil's lightning touches an enemy, it's stunned (dazed) for a moment. Not bosses, nor the mini
-- boss (a daze would drop its guard).
function special.shock(e, attack)
	if e.shocked or e.dead or e.def.boss or e.def.mini then return end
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
				if not e.dead and ((e.pos - pd.pos) * flat).Magnitude < Shared.PUDDLE.radius + e.radius * 0.5 then damageEnemy(e, pd.damage, pd.owner) end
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

-- Whirligig (Shared.ATTACKS.whirligig): where a seed lands it becomes a whirl, if that's inside a room with a fight
-- on. A whirl drags the enemies of its room that can be moved toward its middle (step by step, each step kept in the
-- room and out of its pillars and props, as an enemy's own walking is) and cuts everything in it, until its time is
-- up, its room's fight is over, or its owner goes down or leaves the run. Screens draw it (fx "whirl", "whirlend").
special.whirls, special.whirlId = {}, 0
-- Whether a whirl may move this enemy: not a boss, the mini boss, one that never moves (the Heartwood) or one sitting as
-- stone (a Gargoyle's or a Mourner's).
function special.movable(e)
	return not e.dead and not e.def.boss and not e.def.mini and e.def.speed > 0 and not e.stone
end
function special.addWhirl(owner, w, pos)
	if typeof(owner) ~= "Instance" or not owner.Parent or not owner:GetAttribute("InRun") or owner:GetAttribute("Down") or G.runOver then return end
	local room = Shared.roomAt(pos)
	local rs = room and G.rooms[room.id]
	if not rs or rs.status ~= "fighting" then return end
	-- (A new one past the most a player can have ends their oldest.)
	local mine = {}
	for _, old in ipairs(special.whirls) do
		if old.owner == owner then table.insert(mine, old) end
	end
	for k = 1, #mine - w.max + 1 do special.endWhirl(mine[k]) end
	special.whirlId += 1
	local now = os.clock()
	-- (Its cuts carry the shooter's Hot Rounds, Berserker and Cracked Skull (GunMult and DmgMult), as a puddle's do.)
	local mult = (tonumber(owner:GetAttribute("DmgMult")) or 1) * (tonumber(owner:GetAttribute("GunMult")) or 1)
	table.insert(special.whirls, { id = special.whirlId, owner = owner, w = w, room = room, pos = Vector3.new(pos.X, Y, pos.Z), untilT = now + w.life, nextTick = now + w.tick, damage = w.damage * mult })
	fx("whirl", special.whirlId, Vector3.new(pos.X, 0, pos.Z), w.radius, w.life, (owner :: any).UserId)
end
function special.endWhirl(wh)
	local k = table.find(special.whirls, wh)
	if k then table.remove(special.whirls, k) end
	fx("whirlend", wh.id)
end
-- Every frame: whirls drag and cut.
function special.updateWhirls(now, dt)
	for k = #special.whirls, 1, -1 do
		local wh = special.whirls[k]
		local o, w = wh.owner, wh.w
		local rs = G.rooms[wh.room.id]
		if now > wh.untilT then
			table.remove(special.whirls, k) -- (screens end it by their own clock)
		elseif G.runOver or not o.Parent or not o:GetAttribute("InRun") or o:GetAttribute("Down") or not rs or rs.status ~= "fighting" then
			special.endWhirl(wh)
		else
			local cut = now >= wh.nextTick
			if cut then wh.nextTick += w.tick end
			for _, e in ipairs(enemies) do
				if not e.dead and e.room == wh.room then
					if cut and ((e.pos - wh.pos) * flat).Magnitude < w.radius + e.radius * 0.5 then damageEnemy(e, wh.damage, o) end
					-- (Not one just swapped by a Changeling, until its daze ends: it would be dragged straight back onto you.)
					if special.movable(e) and now >= (e.swapReady or 0) then
						local to = Shared.whirlStep(e.pos, wh.pos, w, dt)
						if to ~= e.pos then e.pos = clampToRoom(e, to) end
					end
				end
			end
		end
	end
end

-- Changeling (Shared.ATTACKS.changeling): its shot b hit enemy e (and hurt it). If the swap is allowed, the shooter
-- and the enemy trade places: both spots are checked first (inside the room, clear of pillars, props, anything solid
-- and anything that never moves), and if either isn't clear the shot only hurts. The shooter must be in that room, in
-- their own body, up and in the run; each player swaps at most once every swap.cooldown, and an enemy just swapped
-- can't be again until it comes out of its daze (so two players swapping with one enemy at once: the first does).
-- Screens are told (fx "swap") for the flash, and the shooter's for the moment they can't be hit.
local swapOverlap = OverlapParams.new()
swapOverlap.FilterType = Enum.RaycastFilterType.Include
swapOverlap.FilterDescendantsInstances = rayParams.FilterDescendantsInstances
local PLAYER_SPOT = 1 -- (how much room a player needs, as a radius)
-- Whether anything solid (walls, pillars, props, shut doors: what stops bullets) stands within r of pos, between knee
-- and head height. (A spot pushed right up against a pillar only touches it, so the box is a little smaller.)
function special.solidAt(pos, r)
	return #workspace:GetPartBoundsInBox(CFrame.new(pos.X, 3, pos.Z), Vector3.new(r * 2 - 0.2, 4, r * 2 - 0.2), swapOverlap) > 0
end
-- Whether something r across can be put at pos in room by the server (a Changeling swap, a Graftvine leap or a possession
-- from afar): inside the room, clear of its pillars and standing props, of anything solid, and of any enemy that never
-- moves (the Heartwood), other than `except` (the enemy being swapped or possessed).
function special.spotFree(room, pos, r, except)
	if not Shared.spotClear(room, pos, r) or special.solidAt(pos, r) then return false end
	for _, o in ipairs(enemies) do
		if o ~= except and not o.dead and o.def.speed <= 0 and ((o.pos - pos) * flat).Magnitude < o.radius + r then return false end
	end
	return true
end
function special.swapWith(b, e)
	local player, S = b.owner, b.swap
	if typeof(player) ~= "Instance" or not player.Parent or e.dead or not special.movable(e) then return end
	local i, root = info[player], rootOf(player)
	local now = os.clock()
	if not i or not root or G.runOver or not player:GetAttribute("InRun") or player:GetAttribute("Down") or (player:GetAttribute("Body") or "") ~= "" then return end
	if now < (i.swapReady or 0) or now < (e.swapReady or 0) then return end
	local room = e.room
	if Shared.roomAt(root.Position) ~= room then return end
	local from = Vector3.new(root.Position.X, Y, root.Position.Z)
	local mine = clampToRoom(e, from) -- (where the enemy goes: where you were, or as near as it fits)
	local yours = Vector3.new(e.pos.X, Y, e.pos.Z)
	-- (All or nothing: both spots are checked before either of you moves, and a swap that would leave you both on one
	-- spot, or put the enemy far from where you stood, doesn't happen at all: the shot only hurts.)
	if not Shared.swapFits(from, mine, yours, e.radius, PLAYER_SPOT) then return end
	if not special.spotFree(room, mine, e.radius, e) or not special.spotFree(room, yours, PLAYER_SPOT, e) then return end
	i.swapReady, e.swapReady = now + S.cooldown, now + S.daze
	i.invulnUntil = math.max(i.invulnUntil, now + S.invuln)
	e.pos = mine
	e.dazedUntil = math.max(e.dazedUntil, now + S.daze)
	root.CFrame = CFrame.new(yours.X, root.Position.Y, yours.Z) * root.CFrame.Rotation
	root.AssemblyLinearVelocity = Vector3.zero
	fx("swap", from, yours, (player :: any).UserId, S.invuln, e.model)
end

-- Hummingbird (Shared.ATTACKS.hummingbird): never reloads. Each frame, for each player up, in their own body and
-- holding one: an enemy bullet that comes within graze.radius of them (on the server's own copy of its path) is
-- marked; once it's out of that ring again, and a moment later still hasn't been reported as hitting them nor had a
-- wall in its way (where their screen stopped it), it's a graze, a shot back in the clip (once a bullet, for each
-- player). A shot also trickles back every graze.trickle seconds (quicker with Quick Hands). Their screen is told
-- the clip after each (fx "graze"). Nothing the screen sends adds a shot.
special.grazing = {} -- { b, player, at }: bullets out of someone's ring again, waiting to count
-- Tells a Hummingbird's screen what's in its clip, and how many shot messages from it that count has heard (so the
-- screen can take off the ones still on their way, Shared.ammoFollow). n: grazes just now (0 for a trickle).
function special.tellGraze(player, i, gunId, n)
	i.grazeToldAt = os.clock()
	FxRemote:FireClient(player, "graze", gunId, i.ammo, i.shots or 0, n)
end
function special.updateGraze(now, dt)
	local serverNow = workspace:GetServerTimeNow()
	local gained = {}
	for _, p in ipairs(G.alivePlayers()) do
		local i, root = info[p], rootOf(p)
		local gunId = p:GetAttribute("Gun") or "pistol"
		local attack = Shared.ATTACKS[gunId]
		local g = attack and attack.graze
		if not (i and root and g) or (p:GetAttribute("Body") or "") ~= "" or i.ammoGun ~= gunId then
			if i then i.trickleAt = nil end
		else
			local clip = Shared.clipOf(attack, p)
			if i.ammo < clip then
				i.trickleAt = i.trickleAt or now + g.trickle * (p:GetAttribute("ReloadMult") or 1)
				if now >= i.trickleAt then
					i.trickleAt = now + g.trickle * (p:GetAttribute("ReloadMult") or 1)
					i.ammo += 1
					gained[p] = gained[p] or 0
				end
			else
				i.trickleAt = nil
			end
			local pos = root.Position
			-- (While they can't be hit, other than by rolling, a bullet that went through them is no graze: it's spent.)
			local shielded = now < i.invulnUntil and now >= i.rollUntil
			local hitR = Shared.PLAYER_RADIUS + Shared.ENEMY_BULLET_RADIUS
			for _, b in pairs(enemyBullets) do
				local age = serverNow - b.t0
				local state = b.graze and b.graze[p]
				if age > 0 and state ~= true then
					local at = bulletAt(b, age)
					if not state then
						if math.abs(at.X - pos.X) < g.radius + 2 and math.abs(at.Z - pos.Z) < g.radius + 2 then
							local gap = special.pathGap(b, age, dt, pos)
							if gap < g.radius then
								b.graze = b.graze or {}
								b.graze[p] = (shielded and gap < hitR) or "in"
							end
						end
					elseif shielded and special.pathGap(b, age, dt, pos) < hitR then
						b.graze[p] = true
					elseif ((at - pos) * flat).Magnitude > g.radius then
						b.graze[p] = true
						table.insert(special.grazing, { b = b, player = p, at = now + 0.3, age = age })
					end
				end
			end
		end
	end
	-- (A moment's wait, for a hit their screen saw to be reported.)
	for k = #special.grazing, 1, -1 do
		local m = special.grazing[k]
		if now >= m.at then
			table.remove(special.grazing, k)
			local p = m.player
			local i = info[p]
			local gunId = p:GetAttribute("Gun") or "pistol"
			local attack = Shared.ATTACKS[gunId]
			if i and attack and attack.graze and i.ammoGun == gunId and m.b.hitBy ~= p and not p:GetAttribute("Down") and (p:GetAttribute("Body") or "") == ""
				and not G.bulletBlocked(m.b, m.age) then
				i.ammo = math.min(Shared.clipOf(attack, p), i.ammo + 1)
				gained[p] = (gained[p] or 0) + 1
			end
		end
	end
	for p, n in pairs(gained) do
		local i = info[p]
		if i then special.tellGraze(p, i, p:GetAttribute("Gun"), n) end
	end
end

-- Graftvine (Shared.ATTACKS.graft): the first enemy its shot hits is grafted, the shooter's one graft (a new one
-- replaces it). The graft is kept here (special.grafts), on the enemy (e.grafts, which makes it weak sooner for
-- everyone, see damageEnemy) and, for players' screens, as an ObjectValue "Graft" under the player pointing at the
-- enemy's model (they draw the vine to it and the wreath under it). A graft ends when its enemy dies or is possessed
-- (by anyone), when the shooter grafts another, goes down, leaves the run or the game, and when the run ends or is
-- reset; special.updateGrafts checks every frame, so nothing is left behind. Two players can graft the same enemy:
-- each has their own, and whoever possesses it first ends the other's.
special.grafts = {} -- player -> the enemy they've grafted
-- Shot b (a Graftvine's) is about to hurt enemy e, which a shield didn't stop. (Not stone, which it bounces off.)
function special.graft(b, e)
	local player = b.owner
	if typeof(player) ~= "Instance" or not player.Parent or e.dead or e.stone or not Shared.graftable(e.kind) then return end
	if G.runOver or not player:GetAttribute("InRun") or player:GetAttribute("Down") or special.grafts[player] == e then return end
	-- (A shot still flying after its shooter switched guns grafts nothing: a graft is only ever held with the Graftvine.)
	if player:GetAttribute("Gun") ~= "graft" then return end
	special.endGraft(player)
	special.grafts[player] = e
	e.grafts = e.grafts or {}
	e.grafts[player] = true
	local mark = Instance.new("ObjectValue")
	mark.Name = "Graft"
	mark.Value = e.model
	mark.Parent = player
end
function special.endGraft(player)
	local e = special.grafts[player]
	special.grafts[player] = nil
	if e and e.grafts then e.grafts[player] = nil end
	for _, mark in ipairs(player:GetChildren()) do
		if mark.Name == "Graft" and mark:IsA("ObjectValue") then mark:Destroy() end
	end
end
-- Every frame: grafts whose enemy or shooter is gone end.
function special.updateGrafts()
	for p, e in pairs(special.grafts) do
		if e.dead or not p.Parent or G.runOver or not p:GetAttribute("InRun") or p:GetAttribute("Down") then special.endGraft(p) end
	end
end
-- Whether a player (root: their HumanoidRootPart) can possess enemy e through their graft, beyond an ordinary
-- possession's reach: it's their graft, weak, in the room they're standing in, within Shared.graftReach, and they
-- aren't in the gap after coming out of a body taken that way (GraftReady, in server time, so screens can show it).
function special.graftCan(player, e, root)
	if special.grafts[player] ~= e or e.dead or not e.weak or Shared.roomAt(root.Position) ~= e.room then return false end
	if workspace:GetServerTimeNow() < (tonumber(player:GetAttribute("GraftReady")) or 0) then return false end
	return ((e.pos - root.Position) * flat).Magnitude < Shared.graftReach(player, e.radius)
end
-- Possessing weakened enemy e (the one checks are done by the caller). how: nil for an ordinary possession; "far"
-- through the graft from beyond an ordinary reach, or "leap" on leaving a body: then the player is moved onto the
-- enemy's spot (the caller checks it with special.spotFree, as a swap's are), and the gap starts when they
-- come out of this body (special.leftBody).
function special.possess(player, best, root, how)
	local def = best.def
	local from = root.Position
	G.killEnemy(best, true)
	if how then
		root.CFrame = CFrame.new(best.pos.X, root.Position.Y, best.pos.Z) * root.CFrame.Rotation
		root.AssemblyLinearVelocity = Vector3.zero
		fx("graftleap", from, Vector3.new(best.pos.X, Y, best.pos.Z), player.UserId, how)
		info[player].graftBody = true
	end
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
	info[player].invulnUntil = how and math.max(info[player].invulnUntil, os.clock() + 0.6) or os.clock() + 0.6
end
-- A player just came out of a body (G.eject). If they'd taken it through their graft, the gap starts. Then, if they
-- left on purpose (noLeap is set for every other way out: going down, a body that breaks or wears out, a new
-- character), the leap: straight into their graft if it can be possessed through it from here.
function special.leftBody(player, noLeap)
	local i, root = info[player], rootOf(player)
	if not i then return end
	if i.graftBody then
		i.graftBody = nil
		player:SetAttribute("GraftReady", workspace:GetServerTimeNow() + Shared.ATTACKS.graft.graft.gap)
	end
	local e = special.grafts[player]
	if noLeap or not e or not root or not Shared.ATTACKS.graft.graft.leap then return end
	if G.runOver or not player:GetAttribute("InRun") or player:GetAttribute("Down") or (player:GetAttribute("Body") or "") ~= "" then return end
	if special.graftCan(player, e, root) and special.spotFree(e.room, e.pos, PLAYER_SPOT, e) then
		-- (The leap costs spirit like any possession. Too little: no leap, and their screen is told it was the leap.)
		if not G.paySpirit(player, e) then
			FxRemote:FireClient(player, "nopossess", "spirit", "leap")
			return
		end
		special.possess(player, e, root, "leap")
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
	local i = info[player]
	-- (Every shot message is counted, turned down or not, so a Hummingbird's screen can follow its clip: see
	-- special.tellGraze.)
	if i then i.shots = (i.shots or 0) + 1 end
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then return end
	-- (Real numbers only: an infinity or not-a-number would make bullets that every screen then has to draw.)
	if not (origin.Magnitude < 1e6 and dir.Magnitude < 1e6) then return end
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
	if attack.gun and not clips.use(player, i, Shared.ATTACKS[gunId] or attack, gunId) then
		-- (An empty Hummingbird: its screen thought it had a shot, so it's told what's really left.)
		if attack.graze and now - (i.grazeToldAt or 0) > 0.25 then special.tellGraze(player, i, gunId, 0) end
		return
	end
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
		lobBomb(root.Position, Vector3.new(land.X, Y, land.Z), attack.flight, false, damage * (player:GetAttribute("DmgMult") or 1) * mult, attack.blast, attack.gun and player or nil)
		local look = player.Character and player.Character:FindFirstChild("BodyLook")
		if look then look:SetAttribute("ShotN", (look:GetAttribute("ShotN") or 0) + 1) end
		return
	end
	dir = dir.Unit
	if typeof(origin) ~= "Vector3" or ((origin - root.Position) * flat).Magnitude > 7 -- (a long gun's muzzle is ~5 out)
		or workspace:Raycast(root.Position, (origin - root.Position) * flat, rayParams) then
		origin = root.Position
	end
	-- Gun cards: extra shots, bigger shots, piercing and bouncing.
	local angles, radius, pierce, bounce = Shared.shotStats(attack, player)
	if attack.charge then
		-- Soul Charger: no more charge than the time since the last shot allows. A quarter charge or more grows the
		-- shot toward chargedDamage and chargedRadius, and from 60% it pierces.
		charge = tonumber(charge) or 0
		charge = charge == charge and math.clamp(math.min(charge, sinceLast / attack.charge), 0, 1) or 0
		if charge >= 0.25 then
			radius *= 1 + (attack.chargedRadius / attack.radius - 1) * charge
			pierce = pierce or charge >= 0.6
		end
	end
	local damage = Shared.shotDamage(attack, player, charge)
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
					split = attack.split, wallSplit = attack.wallSplit, recall = attack.recall, puddle = attack.puddle, chain = attack.chain, whirl = attack.whirl, swap = attack.swap, graft = attack.graft }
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
	b.hitBy = player -- (so it's no Hummingbird graze for them, see special.updateGraze)
	-- The bullet is gone for everyone only if the hit counts. One that can't (down, rolling, just hit, out of the run)
	-- leaves it flying for the rest of the team; their own screen has already dropped it, so if it was right on them
	-- the backup hit check isn't to blame them for it till Shared.NEAR_HOLDS after they can be hit again (b.near[player]:
	-- till when, see frame.backupBullet).
	if not G.hurtPlayer(player, 1) then
		local i = info[player]
		if i and ((pos - root.Position) * flat).Magnitude < Shared.PLAYER_RADIUS + 3 then
			b.near = b.near or {}
			b.near[player] = math.max(os.clock(), i.invulnUntil, i.rollUntil) + Shared.NEAR_HOLDS
		end
		return
	end
	enemyBullets[id] = nil
	toAudience(GoneRemote, id)
	forgiveRecent(player)
end)

-- Whether a wall (or anything solid), or another player's character, is right beside pos: a roll into one doesn't
-- move. (Characters bump into each other; enemies and phantoms don't block anyone.)
local function wallBeside(player, pos)
	for other in pairs(info) do
		local r = other ~= player and rootOf(other)
		if r and ((r.Position - pos) * flat).Magnitude < 3.5 then return true end
	end
	for k = 0, 7 do
		local a = k * math.pi / 4
		if workspace:Raycast(pos, Vector3.new(math.cos(a), 0, math.sin(a)) * 3, rayParams) then return true end
	end
	return false
end

-- A roll the server hasn't judged yet (see Shared.rollVerdict), checked every frame: one seen to move (or into a wall)
-- is a roll, and a player whose rolls lately didn't move is safe only from then on. One that never moves is a fake.
function special.judgeRoll(player, i, now)
	local root, humanoid = rootOf(player)
	if not root or not humanoid then
		i.rollPending, i.heldHit = false, nil
		return
	end
	local moved = ((root.Position - i.rollFrom) * flat).Magnitude
	local elapsed = now - i.rollStart
	-- (The walking speed the server set, not one a screen may claim; the walls looked for only when it's needed.)
	local verdict = Shared.rollVerdict(moved, elapsed, humanoid.WalkSpeed, false)
	if verdict ~= "ok" and elapsed >= Shared.ROLL_WALL_AFTER and wallBeside(player, root.Position) then
		verdict = Shared.rollVerdict(moved, elapsed, humanoid.WalkSpeed, true)
	end
	if verdict == "ok" then
		i.rollPending, i.heldHit = false, nil
		i.rollUntil = math.max(i.rollUntil, i.rollStart + Shared.ROLL_TIME)
		forgiveRecent(player, i.rollStart) -- (what went through them since it started was rolled through)
	elseif verdict == "fake" then
		i.rollPending = false
		i.fakeRolls = Shared.decayCount(i.fakeRolls, now - (i.fakeRollAt or now), Shared.ROLL_FORGIVE) + 1
		i.fakeRollAt = now
		-- (A suspect's bullets that waited for the verdict, see frame.backupBullet: one hit, as they'd have taken.)
		if i.heldHit and i.suspect then G.hurtPlayer(player, 1) end
		i.heldHit = nil
	end
end

RollRemote.OnServerEvent:Connect(function(player)
	local i = info[player]
	local root = rootOf(player)
	local now = os.clock()
	-- Only a real roll counts: in a run, not down, and not before the last one plus its cooldown is over (a little
	-- early is allowed for lag). So even spamming the remote can't stay safe longer than the fastest real roller.
	if not i or not root or not player:GetAttribute("InRun") or player:GetAttribute("Down") or now < (i.nextRoll or 0) then return end
	if i.rollPending then special.judgeRoll(player, i, now) end -- (the last one, if a slow frame left it unjudged)
	i.nextRoll = now + Shared.ROLL_TIME + Shared.ROLL_COOLDOWN + (player:GetAttribute("RollDelay") or 0) - 0.05
	i.rollHits = {}
	-- It's judged from here (special.judgeRoll). Safe at once, as ever, unless their rolls lately didn't move them:
	-- then only once this one does. (Not a Banshee's or Thistle's blink: the screen jumps before it tells the server,
	-- so the server may see it land before the message comes, and it would look like no move at all.)
	local body = player:GetAttribute("Body") or ""
	local blink = body ~= "" and Shared.ENEMIES[body] and Shared.ATTACKS[Shared.ENEMIES[body].attack].blink
	i.rollStart, i.rollFrom, i.rollPending, i.heldHit = now, root.Position, not blink, nil
	if blink or Shared.decayCount(i.fakeRolls, now - (i.fakeRollAt or now), Shared.ROLL_FORGIVE) < Shared.ROLL_DOUBT then
		i.rollUntil = now + Shared.ROLL_TIME
		forgiveRecent(player)
	end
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
	-- Pushes nearby enemies back (not one that can't move, the Heartwood, nor the Hedgewarden while its shears are stuck
	-- in the ground: that's the moment to hit it, not to knock it away).
	for _, e in ipairs(enemies) do
		local away = (e.pos - root.Position) * flat
		if not e.dead and e.def.speed > 0 and not e.guardDown and away.Magnitude < 16 and away.Magnitude > 0.1 then
			e.pos = clampToRoom(e, e.pos + away.Unit * 6)
		end
	end
	fx("blank", root.Position)
end)

-- want: what the player's screen showed at the press, "leave" (in a body) or "possess" (not). One that no longer fits
-- (the body broke or wore out just before the press arrived) does nothing at all. With no word (an older screen), the
-- press does whichever fits now.
PossessRemote.OnServerEvent:Connect(function(player, want)
	if not player:GetAttribute("InRun") then return end
	local root = rootOf(player)
	if not root or G.runOver or player:GetAttribute("Down") then return end
	local inBody = (player:GetAttribute("Body") or "") ~= ""
	if want ~= nil and want ~= (inBody and "leave" or "possess") then return end
	if inBody then
		G.eject(player, nil, true) -- (leaving on purpose)
		return
	end
	-- The nearest weak enemy in reach (a Graftvine graft's reach is longer: special.graftCan; and from afar you're moved
	-- onto its spot, so that must be one you can stand on, as for a swap).
	local best, bestD, far
	for _, e in ipairs(enemies) do
		local d = ((e.pos - root.Position) * flat).Magnitude
		if not e.dead and e.weak and (not bestD or d < bestD) then
			local near = d < Shared.possessRange(player) + e.radius
			if near or (special.graftCan(player, e, root) and special.spotFree(e.room, e.pos, PLAYER_SPOT, e)) then best, bestD, far = e, d, not near end
		end
	end
	if not best or not info[player] then
		FxRemote:FireClient(player, "nopossess")
		return
	end
	-- (It costs spirit, from afar too: see G.paySpirit. Too little, and nothing happens.)
	if not G.paySpirit(player, best) then
		FxRemote:FireClient(player, "nopossess", "spirit")
		return
	end
	special.possess(player, best, root, far and "far" or nil)
end)

return true
