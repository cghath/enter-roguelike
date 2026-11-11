-- The server's part for enemies: spawning, moving and shooting.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Shared, gameState, enemyFolder, dyingFolder, Y, flat = G.Shared, G.gameState, G.enemyFolder, G.dyingFolder, G.Y, G.flat
local tower, enemies, enemyBullets, outgoing, phantoms, twistIs = G.tower, G.enemies, G.enemyBullets, G.outgoing, G.phantoms, G.twistIs
local rootOf, runners, alivePlayers, fx, testSwitch, bulletAt = G.rootOf, G.runners, G.alivePlayers, G.fx, G.testSwitch, G.bulletAt
local makeLook, angleTo = G.makeLook, G.angleTo

-- Enemies ---------------------------------------------------------------------------
-- (Each bar stays hidden until its enemy is first hurt, so a fresh room isn't a crowd of full bars.)
local function updateBar(e)
	local bar = e.model:FindFirstChild("Bar", true)
	if bar then
		bar.Fill.Size = UDim2.new(math.clamp(e.hp / e.max, 0, 1), 0, 1, 0)
		bar.Enabled = e.hp < e.max
	end
end
-- What moves an enemy's weak point (Shared.weakAt): the Party twist, and a Graftvine graft on it (anyone's, see
-- Shared.ATTACKS.graft). damageEnemy turns it weak by these, and its bar's notch is put by the same (updateNotch).
local function weakTerms(e)
	return twistIs("party"), e.grafts and next(e.grafts) and Shared.ATTACKS.graft.graft.weakAt
end
-- Puts the notch on its bar where it turns weak (Shared.weakNotch; none on a boss), and the mini boss's on the HUD's
-- bar (BossWeakAt), whenever that point moves: a graft taken or ended. Set only when it changes.
local function updateNotch(e)
	local at = Shared.weakNotch(e.kind, weakTerms(e))
	if not at or e.notchAt == at then return end
	e.notchAt = at
	local bar = e.model:FindFirstChild("Bar", true)
	local notch = bar and bar:FindFirstChild("Notch")
	if notch then notch.Position = UDim2.new(at, 0, 0.5, 0) end
	if e.def.mini then gameState:SetAttribute("BossWeakAt", at) end
end

-- A golden shine for rare enemies (and for players wearing one).
local function addGoldGlow(model)
	local glow = Instance.new("Highlight")
	glow.Name = "Gold"
	glow.FillColor = Color3.fromRGB(255, 200, 60)
	glow.FillTransparency = 0.5
	glow.OutlineColor = Color3.fromRGB(255, 235, 140)
	glow.Parent = model
	local sparkle = Instance.new("Sparkles")
	sparkle.SparkleColor = Color3.fromRGB(255, 220, 100)
	sparkle.Parent = model:FindFirstChild("Core") or model.PrimaryPart
end

local function spawnEnemy(kind, room, pos, golden)
	local def = Shared.ENEMIES[kind]
	local model = makeLook(kind, CFrame.new(pos))
	model.Name = def.name
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Radius", def.radius)
	if not def.boss then
		local gui = Instance.new("BillboardGui")
		gui.Name = "Bar"
		-- Sized in studs (not pixels) so it shrinks with the world on small phone screens. A slim rounded pill.
		gui.Size = UDim2.new(1.7 + def.radius * 1.1, 0, 0.3, 0)
		gui.StudsOffset = Vector3.new(0, def.radius + 2.4, 0)
		gui.LightInfluence = 0 -- (AlwaysOnTop bars didn't show up with this camera)
		gui.Enabled = false -- (see updateBar)
		gui.Parent = model.Core
		local back = Instance.new("Frame")
		back.Size = UDim2.new(1, 0, 1, 0)
		back.BackgroundColor3 = Color3.fromRGB(20, 16, 26)
		back.BackgroundTransparency = 0.2
		back.BorderSizePixel = 0
		back.Parent = gui
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.fromRGB(8, 6, 12)
		edge.Thickness = 1
		edge.Parent = back
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.new(1, 0, 1, 0)
		fill.BackgroundColor3 = Color3.new(1, 1, 1)
		fill.BorderSizePixel = 0
		fill.Parent = gui
		local shade = Instance.new("UIGradient")
		shade.Color = ColorSequence.new(Color3.fromRGB(255, 120, 125), Color3.fromRGB(205, 45, 75))
		shade.Rotation = 90
		shade.Parent = fill
		for _, f in ipairs({ back, fill }) do
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0.5, 0)
			round.Parent = f
		end
		-- A notch where it turns weak (put there by updateNotch): a pale tick 2 px wide edged dark, two and a half times
		-- as tall as the bar, so it reads over the fill and the empty part alike, on a phone too. None on an enemy that
		-- can't be possessed.
		if Shared.weakNotch(kind) then
			local notch = Instance.new("Frame")
			notch.Name = "Notch"
			notch.AnchorPoint = Vector2.new(0.5, 0.5)
			notch.Size = UDim2.new(0, 2, 2.5, 0)
			notch.BackgroundColor3 = Color3.fromRGB(240, 236, 228)
			notch.BorderSizePixel = 0
			notch.ZIndex = 2
			notch.Parent = gui
			local notchEdge = Instance.new("UIStroke")
			notchEdge.Color = Color3.fromRGB(8, 6, 12)
			notchEdge.Thickness = 1
			notchEdge.Parent = notch
		end
		-- Shown once it's weak enough to possess.
		local tag = Instance.new("BillboardGui")
		tag.Name = "Tag"
		tag.Size = UDim2.new(11, 0, 3, 0)
		tag.StudsOffset = Vector3.new(0, def.radius + 4.9, 0)
		tag.LightInfluence = 0
		tag.Enabled = false
		tag.Parent = model.Core
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Text = "[E] possess"
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(210, 150, 255)
		label.TextStrokeTransparency = 0.2
		label.Parent = tag
	end
	model.Parent = enemyFolder
	-- Tougher with more players in the run (the phantom crew counts as its own players).
	local crew = G.runMode == "phantom" and #phantoms or #runners()
	local scale = 1 + 0.35 * math.max(0, crew - 1)
	local e = {
		kind = kind, def = def, model = model, pos = pos, room = room, radius = def.radius,
		hp = def.hp * scale * Shared.FLOORS[room.floor].hp * Shared.DIFFICULTY[tower.tier].hp, timer = 1 + math.random() * 1.2, mode = "walk", modeT = 0,
		strafe = math.random() < 0.5 and 1 or -1, face = Vector3.new(0, 0, 1), dazedUntil = 0,
		worth = Shared.spiritWorth(crew, def.boss or def.mini, twistIs("party")), -- (for the spirit meter, see damageEnemy)
		notchAt = nil :: number?, -- (where its bar's notch is, see updateNotch)
	}
	e.max = e.hp
	e.animated = model:FindFirstChild("Anim", true) ~= nil -- a rigged model: move only its Core
	-- Now and then a rare golden one: tougher, sparkly, worth more souls, and a Bestiary entry of its own.
	if golden == nil then
		-- (test switch: the workspace attribute EnterTestGolden makes every enemy golden)
		golden = Shared.canBeGolden(def) and (math.random() < (twistIs("golden") and 0.25 or Shared.GOLDEN_CHANCE) or testSwitch("EnterTestGolden") == true)
	end
	if golden then
		e.golden = true
		e.hp *= 1.5
		e.max = e.hp
		model.Name = "Golden " .. def.name
		model:SetAttribute("Golden", true)
		addGoldGlow(model)
	end
	updateNotch(e)
	table.insert(enemies, e)
	return e
end

-- Moves an enemy. Rigged models move by their Core alone, so the players' bounce animation isn't overwritten.
local function place(e, cf)
	if e.animated then
		e.model.Core.CFrame = cf
	else
		e.model:PivotTo(cf)
	end
end

-- Tells players' screens this enemy just fired (they play a little recoil).
local function fired(e)
	e.model:SetAttribute("ShotN", (e.model:GetAttribute("ShotN") or 0) + 1)
end

-- Hands a dead enemy's model to the Dying folder for its death animation.
local function retire(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BillboardGui") or d:IsA("Highlight") then d:Destroy() end
	end
	model.Parent = dyingFolder
	game:GetService("Debris"):AddItem(model, 0.5)
end

-- Keeps an enemy inside its room and out of the pillars.
local function clampToRoom(e, pos)
	local r = e.room
	local m = e.radius + 1
	local x = math.clamp(pos.X, r.x - r.w / 2 + m, r.x + r.w / 2 - m)
	local z = math.clamp(pos.Z, r.z - r.d / 2 + m, r.z + r.d / 2 - m)
	for _, p in ipairs(r.pillars or {}) do
		local px, pz = r.x + p[1], r.z + p[2]
		local reach = (p[3] or 4) / 2 + e.radius
		local dx, dz = x - px, z - pz
		if math.abs(dx) < reach and math.abs(dz) < reach then
			if math.abs(dx) > math.abs(dz) then
				x = px + (dx >= 0 and reach or -reach)
			else
				z = pz + (dz >= 0 and reach or -reach)
			end
		end
	end
	-- Props are boxes too (not always square), so push out the shortest way.
	for _, q in ipairs(r.props or {}) do
		if not q.dead then
			local rx, rz = q.hx + e.radius, q.hz + e.radius
			local dx, dz = x - q.x, z - q.z
			if math.abs(dx) < rx and math.abs(dz) < rz then
				if rx - math.abs(dx) < rz - math.abs(dz) then
					x = q.x + (dx >= 0 and rx or -rx)
				else
					z = q.z + (dz >= 0 and rz or -rz)
				end
			end
		end
	end
	return Vector3.new(x, Y, z)
end

local function step(e, dir, speed, dt)
	dir = dir * flat
	if dir.Magnitude > 0.01 then
		e.pos = clampToRoom(e, e.pos + dir.Unit * speed * dt)
	end
end

-- Fires an enemy bullet. w (radians a second) makes it curve; hang (seconds) keeps it frozen where it is that long
-- before it flies (time stopped: its start time is still to come).
local function enemyShot(x, z, angle, speed, w, hang)
	if twistIs("storm") then speed *= 1.3 end
	speed *= Shared.DIFFICULTY[tower.tier].speed
	G.nextBulletId += 1
	local a = math.rad(angle)
	local b = { id = G.nextBulletId, x = x, z = z, vx = math.sin(a) * speed, vz = -math.cos(a) * speed, w = w, t0 = workspace:GetServerTimeNow() + (hang or 0) }
	enemyBullets[b.id] = b
	table.insert(outgoing, b)
end

-- The nearest player who isn't down, in the same room.
local function nearestPlayer(e)
	local best, bestD
	for _, p in ipairs(alivePlayers()) do
		local root = rootOf(p)
		local r = Shared.roomAt(root.Position)
		local nearby = (not r or r.kind == "secret") and math.abs(root.Position.X - e.room.x) < e.room.w / 2 + 40 and math.abs(root.Position.Z - e.room.z) < e.room.d / 2 + 40
		if r == e.room or nearby then
			local d = ((root.Position - e.pos) * flat).Magnitude
			if not bestD or d < bestD then best, bestD = root, d end
		end
	end
	for _, ph in ipairs(phantoms) do
		if not ph.down and ph.room == e.room then
			local d = ((ph.pos - e.pos) * flat).Magnitude
			if not bestD or d < bestD then best, bestD = ph.root, d end
		end
	end
	return best, bestD
end

local special = { crows = {} } -- the special guns' state and rules (see Special guns)
-- How close a bullet came to pos over the last dt seconds of its flight (so a fast one can't skip past).
function special.pathGap(b, age, dt, pos)
	local a, c = bulletAt(b, math.max(0, age - dt)), bulletAt(b, age)
	local seg, to = (c - a) * flat, (pos - a) * flat
	local len2 = seg:Dot(seg)
	local t = len2 > 0 and math.clamp(to:Dot(seg) / len2, 0, 1) or 0
	return (to - seg * t).Magnitude
end
-- The player whose own gun fired bullet b (it fills their spirit meter, see damageEnemy), or nil: a body's attack, a
-- phantom's or a prop's.
function special.gunner(b)
	local attack = b.kind and Shared.ATTACKS[b.kind]
	return typeof(b.owner) == "Instance" and attack and attack.gun and b.owner or nil
end

-- by: the player whose own gun did it (or nil). They're given spirit for the health it really took (G.creditSpirit).
-- blocked: what a shield let through (GServer's hit loop), whose "block" effect shows it instead of a hit flash.
local function damageEnemy(e, amount, by, blocked)
	if e.dead or G.runOver then return end -- (nothing more to hurt once the run is lost or won)
	if e.stone then
		-- A Gargoyle sitting as stone: everything bounces off.
		if os.clock() - (e.lastBlockFx or 0) > 0.12 then
			e.lastBlockFx = os.clock()
			fx("block", e.pos, Shared.blockKind(e.def, true), e.model)
		end
		return
	end
	-- A Windup Soldier standing run down takes extra damage, and so does the Heartwood once its heart is open.
	if e.mode == "unwound" then amount *= 1.6 end
	if e.heartOpen then amount *= Shared.HEARTWOOD.heartDamage end
	local before = e.hp
	e.hp -= amount
	-- While a new player is learning, a dazed weak enemy can't be shot dead by accident.
	if e.learning and os.clock() < e.dazedUntil then e.hp = math.max(e.hp, 1) end
	-- ...and one with a grace (the Thistle) can't be, by anyone, for a moment after it turns weak.
	if e.weak and os.clock() < (e.graceUntil or 0) then e.hp = math.max(e.hp, 1) end
	-- (Only the health really taken: none past its last point.)
	if by then G.creditSpirit(by, math.max(0, before - math.max(e.hp, 0)), e) end
	-- (At most one hit flash per enemy every 0.08 s: fast guns would otherwise flood every screen with them.)
	if not blocked and os.clock() - (e.lastHitFx or 0) > 0.08 then
		e.lastHitFx = os.clock()
		fx("ehit", e.model)
	end
	updateBar(e)
	if e.def.mini then gameState:SetAttribute("BossHP", math.max(0, math.ceil(e.hp))) end -- (its boss bar)
	if e.hp <= 0 then
		G.killEnemy(e, false)
		return
	end
	-- (Grafted by anyone's Graftvine: weak sooner, see Shared.ATTACKS.graft. Its bar's notch shows the same point.)
	if not e.def.boss and not e.weak and e.hp <= e.max * Shared.weakAt(e.def, weakTerms(e)) then
		e.weak = true
		e.graceUntil = os.clock() + (e.def.grace or 0)
		if e.def.mini then fx("banner", e.def.name .. " kneels! Possess it!", Color3.fromRGB(210, 150, 255), 2) end
		-- Stays dazed longer while someone here is still learning to possess.
		local learning = testSwitch("EnterTestNewPlayer") == true
		for _, pl in ipairs(runners()) do
			if not Shared.hasPossessed(pl:GetAttribute("Collected")) then learning = true end
		end
		e.learning = learning
		e.dazedUntil = os.clock() + (learning and Shared.NEWBIE_DAZE_TIME or Shared.DAZE_TIME)
		local gold = e.model:FindFirstChild("Gold")
		if gold then gold:Destroy() end -- the purple "weak" glow takes over
		local glow = Instance.new("Highlight")
		glow.Name = "Weak"
		glow.FillColor = Color3.fromRGB(170, 90, 255)
		glow.FillTransparency = 0.55
		glow.OutlineColor = Color3.fromRGB(220, 170, 255)
		glow.Parent = e.model
		local tag = e.model.Core:FindFirstChild("Tag")
		if tag then tag.Enabled = true end
		fx("weak", e.model)
	end
end

-- Hurts every player a charging enemy touches (once per charge).
local function contactDamage(e)
	for _, p in ipairs(alivePlayers()) do
		local root = rootOf(p)
		if not e.hitList[p] and ((root.Position - e.pos) * flat).Magnitude < e.radius + Shared.CONTACT_REACH then
			e.hitList[p] = true
			G.hurtPlayer(p, 1)
		end
	end
end

-- A bomb lobbed from one spot to another. Every screen draws the arc and a warning circle where it will land.
-- When it lands, an enemy's bomb bursts into a ring of bullets; a player's bomb hurts enemies in the blast.
-- by: the player whose own gun lobbed it (it fills their spirit meter, see damageEnemy), or nil.
local function lobBomb(from, to, flight, byEnemy, damage, blast, by)
	fx("bomb", from, to, flight, byEnemy, blast)
	local myRun = G.runId
	task.delay(flight, function()
		-- (An enemy's bomb still in the air when the run is won or lost doesn't burst: the top boss's death has just
		-- cleared every bullet.)
		if myRun ~= G.runId or (byEnemy and G.runOver) then return end
		fx("blast", to, byEnemy, blast)
		G.blastProps(to, blast or 3.5, 10, byEnemy) -- (an enemy's bomb has no blast size; screens draw it at 3.5)
		if byEnemy then
			local spin = math.random() * 45
			for i = 0, 7 do
				enemyShot(to.X, to.Z, spin + i * 45, 15)
			end
		else
			for _, e in ipairs(enemies) do
				if not e.dead and ((e.pos - to) * flat).Magnitude < blast + e.radius then
					damageEnemy(e, damage, by)
				end
			end
		end
	end)
end

-- The Heartwood (see Shared.HEARTWOOD). Its roots are queued on it and fired by its own clock (e.clock) as it's
-- updated, so none is left to fire once it's dead.
local function queueRoot(e, angle, delay, speed)
	table.insert(e.roots, { a = angle, warnAt = e.clock + delay, speed = speed })
end

-- Each root shows its warning line, then breaks: from near the trunk out to the root's end (or short of a wall or
-- pillar, where the line stops too), two bullets fly out at right angles to it every few studs.
local function updateRoots(e)
	local R = Shared.HEARTWOOD.rootbreak
	for i = #e.roots, 1, -1 do
		local r = e.roots[i]
		if not r.reach and e.clock >= r.warnAt then
			local a = math.rad(r.a)
			r.dir = Vector3.new(math.sin(a), 0, -math.cos(a))
			local wall = workspace:Raycast(e.pos, r.dir * R.to, G.rayParams)
			r.reach = wall and ((wall.Position - e.pos) * flat).Magnitude - 1 or R.to
			fx("beamwarn", e.pos, r.a, R.to, R.warn)
		end
		if r.reach and e.clock >= r.warnAt + R.warn then
			for _, d in ipairs(Shared.rootSpots(r.reach)) do
				local p = e.pos + r.dir * d
				enemyShot(p.X, p.Z, r.a + 90, r.speed)
				enemyShot(p.X, p.Z, r.a - 90, r.speed)
			end
			fired(e)
			table.remove(e.roots, i)
		end
	end
end

-- Where a petal hangs: somewhere within reach of the player it falls round, in the room, but never right on top of a
-- player or inside the tree. (nil if no spot was found in a few tries: that petal is skipped.)
local function petalSpot(e, tp)
	local P = Shared.HEARTWOOD.petalfall
	for _ = 1, 6 do
		local a, d = math.random() * math.pi * 2, math.sqrt(math.random()) * P.within
		local spot = clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d))
		local clear = ((spot - e.pos) * flat).Magnitude > e.radius + 1
		for _, p in ipairs(alivePlayers()) do
			if ((rootOf(p).Position - spot) * flat).Magnitude < P.clear then clear = false end
		end
		if clear then return spot end
	end
	return nil
end

-- At a third of its health the Heartwood's heart opens. A finished model's bark shutters are swung open on each
-- player's screen (their "shutter" role, see GClient's animate); the stand-in look's are swung open here, about
-- 110 degrees on a hinge at each one's outer foot, top first (the model keeps them so as it turns). So are an unrigged
-- finished model's, wherever they sit in it, by name or as "<model>_<piece>" (heartwood_ShutterFront), as glowPieces
-- finds its pieces.
local function openHeart(e)
	e.heartOpen = true
	e.model:SetAttribute("HeartOpen", true)
	if e.animated then return end
	local core = e.model:FindFirstChild("Core")
	if not core then return end
	for _, p in ipairs(e.model:GetDescendants()) do
		local piece = p:IsA("BasePart") and (string.match(p.Name, "_(%w+)$") or p.Name)
		if piece and string.sub(piece, 1, 7) == "Shutter" then
			local rel = core.CFrame:ToObjectSpace(p.CFrame)
			local o = rel.Position
			local out = Vector3.new(o.X, 0, o.Z)
			if out.Magnitude > 0.01 then
				out = out.Unit
				local reach = math.abs(p.Size.X / 2 * out.X) + math.abs(p.Size.Z / 2 * out.Z)
				local hinge = Vector3.new(o.X, o.Y - p.Size.Y / 2, o.Z) + out * reach
				local turn = CFrame.new(hinge) * CFrame.fromAxisAngle(Vector3.new(out.Z, 0, -out.X), math.rad(110)) * CFrame.new(-hinge)
				p.CFrame = core.CFrame * turn * rel
			end
		end
	end
end

-- The end of one of the Heartwood's patterns: a rest, and once its heart is open, a root at you during it.
local function heartwoodRest(e, tp, rage)
	local H = Shared.HEARTWOOD
	e.mode, e.modeT = "rest", H.rest
	if e.heartOpen then queueRoot(e, angleTo(e.pos, tp), 0, rage and H.rootbreak.rageSpeed or H.rootbreak.speed) end
end

-- The Hedgewarden (see Shared.HEDGEWARDEN). Its guard down (stuck after a lunge): open from every side, and every
-- screen knows (GuardDown), for its shield and its pose.
local function setGuard(e, down)
	e.guardDown = down
	e.model:SetAttribute("GuardDown", down or nil)
end

-- A direction turned toward another by at most turn radians.
local function turnToward(cur, want, turn)
	if want.Magnitude < 0.1 then return cur end
	want = want.Unit
	local a = math.clamp(math.atan2(cur:Cross(want).Y, cur:Dot(want)), -turn, turn)
	return (CFrame.Angles(0, a, 0) * cur).Unit
end

-- A lunge's warning: the line it will dash down, at you, as wide as what it hurts.
local function wardenAim(e, tp)
	local L = Shared.HEDGEWARDEN.lunge
	local to = (tp - e.pos) * flat
	e.chargeDir = to.Magnitude > 0.1 and to.Unit or e.wardFace
	e.wardFace = e.chargeDir
	e.mode, e.modeT = "aim", L.warn
	fx("beamwarn", e.pos, angleTo(e.pos, e.pos + e.chargeDir), L.length, L.warn, Shared.lungeWarnWidth(e.radius))
	fx("windup", e.model)
end

-- Whether the Hedgewarden has a clear straight line to you (tp): no wall, hedge or prop between.
local function wardenSees(e, tp)
	return workspace:Raycast(e.pos, (tp - e.pos) * flat, G.rayParams) == nil
end

-- A hedgerow: rows of thorns across the whole room, between it and the far wall behind it, rolling at you (tp), each
-- with one gap away from where you stand. Thorns that would start in a pillar, a prop or on a player are left out.
local function hedgerow(e, tp)
	local R = Shared.HEDGEWARDEN.hedgerow
	local room = e.room
	local to = (tp - e.pos) * flat
	local alongX = math.abs(to.Z) >= math.abs(to.X) -- (rows running east to west, rolling north or south)
	local sign = (alongX and to.Z or to.X) >= 0 and 1 or -1
	local angle = alongX and (sign > 0 and 180 or 0) or (sign > 0 and 90 or 270)
	local mid, half = alongX and room.z or room.x, (alongX and room.d or room.w) / 2 - 2
	local crossMid, crossHalf = alongX and room.x or room.z, (alongX and room.w or room.d) / 2 - 2
	local you = alongX and tp.X or tp.Z
	for k, at in ipairs(Shared.hedgerowRows(alongX and e.pos.Z or e.pos.X, sign, mid - half, mid + half)) do
		local gap = crossMid
		for _ = 1, 8 do
			gap = crossMid + (math.random() * 2 - 1) * (crossHalf - R.gap)
			if math.abs(gap - you) >= R.clear then break end
		end
		for _, c in ipairs(Shared.hedgerowSpots(crossMid - crossHalf, crossMid + crossHalf, gap)) do
			local p = alongX and Vector3.new(c, Y, at) or Vector3.new(at, Y, c)
			local free = true
			for _, pl in ipairs(room.pillars or {}) do
				local r = (pl[3] or 4) / 2 + 0.6
				if math.abs(p.X - room.x - pl[1]) < r and math.abs(p.Z - room.z - pl[2]) < r then free = false end
			end
			for _, q in ipairs(room.props or {}) do
				if not q.dead and math.abs(p.X - q.x) < q.hx + 0.6 and math.abs(p.Z - q.z) < q.hz + 0.6 then free = false end
			end
			for _, pl in ipairs(alivePlayers()) do
				if ((rootOf(pl).Position - p) * flat).Magnitude < 3 then free = false end
			end
			if free then enemyShot(p.X, p.Z, angle, R.speed, nil, R.hang + (k - 1) * R.stagger) end
		end
	end
	fired(e)
end

local function updateEnemy(e, dt, now)
	local fire = dt * Shared.DIFFICULTY[tower.tier].fire
	local target, dist = nearestPlayer(e)
	if not e.def.boss then updateNotch(e) end -- (a graft taken or ended moves it)
	if e.def.shield then
		-- (Whether its front shield is up right now, as GServer's hit loop judges it, so every screen agrees: Guarded.
		-- Set only when it changes.)
		local guarded = now >= e.dazedUntil and not e.guardDown
		if e.model:GetAttribute("Guarded") ~= guarded then e.model:SetAttribute("Guarded", guarded) end
	end
	if now < e.dazedUntil then
		-- Dazed: wobbles in place (a Void Seer forgets its stare).
		if e.mode == "stare" then e.mode, e.timer = "walk", 1 end
		place(e, CFrame.lookAt(e.pos, e.pos + e.face) * CFrame.Angles(0, math.sin(now * 22) * 0.35, 0))
		return
	end
	if not target then
		return
	end
	local tp = Vector3.new(target.Position.X, Y, target.Position.Z)
	local toT = (tp - e.pos) * flat
	if toT.Magnitude > 0.1 then e.face = toT.Unit end
	local x, z = e.pos.X, e.pos.Z

	if e.kind == "bonehead" then
		-- Keeps its distance and sidesteps, firing an aimed shot now and then.
		local want
		if dist > 20 then
			want = toT
		elseif dist < 11 then
			want = -toT
		else
			want = Vector3.new(-toT.Z, 0, toT.X) * e.strafe
		end
		step(e, want, e.def.speed, dt)
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 1.6 + math.random() * 0.7
			if math.random() < 0.3 then e.strafe = -e.strafe end
			enemyShot(x, z, angleTo(e.pos, tp), 30)
			fired(e)
		end
	elseif e.kind == "wick" then
		-- Drifts about and fires a ring of slow flames.
		e.modeT -= dt
		if e.modeT <= 0 or not e.wander then
			e.modeT = 1.5 + math.random()
			local a = math.random() * math.pi * 2
			e.wander = Vector3.new(math.cos(a), 0, math.sin(a))
		end
		step(e, e.wander, e.def.speed, dt)
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 2.6
			e.ring = (e.ring or 0) + 22.5
			for i = 0, 7 do
				enemyShot(x, z, e.ring + i * 45, 16)
			end
			fired(e)
		end
	elseif e.kind == "brute" then
		-- Walks at you, winds up, charges, then blasts a spread.
		if e.mode == "walk" then
			step(e, toT, e.def.speed, dt)
			e.timer -= fire
			if e.timer <= 0 and dist < 30 then
				e.mode = "windup"
				e.modeT = 0.6
				fx("windup", e.model)
			end
		elseif e.mode == "windup" then
			e.modeT -= dt
			if e.modeT <= 0 then
				e.mode = "charge"
				e.modeT = 0.5
				e.chargeDir = toT.Magnitude > 0.1 and toT.Unit or e.face
				e.hitList = {}
			end
		elseif e.mode == "charge" then
			e.modeT -= dt
			e.face = e.chargeDir
			step(e, e.chargeDir, 40, dt)
			contactDamage(e)
			if e.modeT <= 0 then
				local a = angleTo(e.pos, tp)
				for _, off in ipairs({ -24, -12, 0, 12, 24 }) do
					enemyShot(e.pos.X, e.pos.Z, a + off, 24)
				end
				fired(e)
				e.mode = "rest"
				e.modeT = 1.2
			end
		else
			e.modeT -= dt
			if e.modeT <= 0 then
				e.mode = "walk"
				e.timer = 1.2 + math.random()
			end
		end
	elseif e.kind == "digger" then
		-- Keeps back and lobs bone-bombs where you're heading.
		local want = dist > 24 and toT or dist < 14 and -toT or Vector3.new(-toT.Z, 0, toT.X) * e.strafe
		step(e, want, e.def.speed, dt)
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 2.6 + math.random() * 0.8
			if math.random() < 0.4 then e.strafe = -e.strafe end
			local lead = target.AssemblyLinearVelocity * flat * 0.5
			lobBomb(e.pos, clampToRoom(e, tp + lead), 1.1, true)
			fired(e)
		end
	elseif e.kind == "banshee" then
		-- Circles you, then blinks somewhere new and fires three slow wails; the outer two curve inward.
		step(e, Vector3.new(-toT.Z, 0, toT.X) * e.strafe + (dist > 20 and toT.Unit or Vector3.zero), e.def.speed, dt)
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 2.8 + math.random() * 0.8
			local from = e.pos
			for _ = 1, 8 do
				local a = math.random() * math.pi * 2
				local d = 10 + math.random() * 10
				local spot = clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d))
				if ((spot - tp) * flat).Magnitude > 8 then
					e.pos = spot
					break
				end
			end
			fx("blink", from, e.pos)
			local myRun = G.runId
			task.delay(0.45, function()
				local t2 = nearestPlayer(e)
				if myRun ~= G.runId or e.dead or os.clock() < e.dazedUntil or not t2 then return end
				local a = angleTo(e.pos, t2.Position)
				enemyShot(e.pos.X, e.pos.Z, a - 35, 14, 0.9)
				enemyShot(e.pos.X, e.pos.Z, a, 14)
				enemyShot(e.pos.X, e.pos.Z, a + 35, 14, -0.9)
				fired(e)
			end)
		end
	elseif e.kind == "knight" or e.kind == "bulwark" then
		-- Turns slowly to keep its shield toward you (so you can get around it), advances, and fires spear bursts.
		-- The Bulwark turns even slower.
		local cur = e.shieldFace or e.face
		local want = toT.Magnitude > 0.1 and toT.Unit or cur
		local rate = e.kind == "bulwark" and 1.0 or 1.4
		local turn = math.clamp(math.atan2(cur:Cross(want).Y, cur:Dot(want)), -rate * dt, rate * dt)
		e.shieldFace = (CFrame.Angles(0, turn, 0) * cur).Unit
		if dist > 9 then step(e, toT, e.def.speed, dt) end
		e.timer -= fire
		if e.timer <= 0 and dist < 32 then
			e.timer = 2.4
			local myRun = G.runId
			for i = 0, 2 do
				task.delay(i * 0.15, function()
					if myRun ~= G.runId or e.dead or os.clock() < e.dazedUntil then return end
					enemyShot(e.pos.X, e.pos.Z, math.deg(math.atan2(e.shieldFace.X, -e.shieldFace.Z)), 32)
				end)
			end
			fired(e)
		end
		e.face = e.shieldFace
	elseif e.kind == "chorister" then
		-- Floats at a middling distance and sings fans of notes; the outer notes weave in across the middle ones,
		-- one way and then the other.
		step(e, dist > 24 and toT or dist < 14 and -toT or Vector3.new(-toT.Z, 0, toT.X) * e.strafe, e.def.speed, dt)
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 2.3 + math.random() * 0.6
			if math.random() < 0.35 then e.strafe = -e.strafe end
			e.verse = -(e.verse or 1)
			local a = angleTo(e.pos, tp)
			for i = -2, 2 do
				local curl = i == 0 and 0 or -math.sign(i) * (math.abs(i) == 2 and 0.8 or 0.4) * e.verse
				enemyShot(x, z, a + i * 13, 17, curl)
			end
			fired(e)
		end
	elseif e.kind == "gargoyle" then
		-- Prowls, crouches (a flash), dives at you, sprays stone shards where it lands (a + or an x, by turns),
		-- then sits as stone for a moment: shots bounce off it then (see damageEnemy).
		if e.mode == "walk" then
			step(e, dist > 16 and toT or Vector3.new(-toT.Z, 0, toT.X) * e.strafe, e.def.speed, dt)
			e.timer -= fire
			if e.timer <= 0 and dist < 34 then
				e.mode, e.modeT = "windup", 0.5
				fx("windup", e.model)
			end
		elseif e.mode == "windup" then
			e.modeT -= dt
			if e.modeT <= 0 then
				e.mode, e.modeT = "dive", 0.42
				e.chargeDir = toT.Magnitude > 0.1 and toT.Unit or e.face
				e.hitList = {}
			end
		elseif e.mode == "dive" then
			e.modeT -= dt
			e.face = e.chargeDir
			step(e, e.chargeDir, 38, dt)
			contactDamage(e)
			if e.modeT <= 0 then
				e.cross = not e.cross
				for i = 0, 7 do
					enemyShot(e.pos.X, e.pos.Z, i * 45 + (e.cross and 22.5 or 0), 22)
				end
				fired(e)
				e.mode, e.modeT, e.stone = "stone", 1.8, true
				e.model:SetAttribute("Stone", true)
			end
		else
			e.modeT -= dt
			if e.modeT <= 0 then
				e.mode, e.stone = "walk", false
				e.model:SetAttribute("Stone", nil)
				e.timer = 1.6 + math.random() * 1.2
			end
		end
	elseif e.kind == "bellringer" then
		-- Plods into range and rings its handbell twice: rings of slow bullets, each with a gap somewhere near you.
		if dist > 16 then step(e, toT, e.def.speed, dt) elseif dist < 9 then step(e, -toT, e.def.speed, dt) end
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 3 + math.random() * 0.6
			local a = angleTo(e.pos, tp)
			local myRun = G.runId
			for k = 0, 1 do
				task.delay(k * 0.55, function()
					if myRun ~= G.runId or e.dead or os.clock() < e.dazedUntil then return end
					local gap = a + (math.random() - 0.5) * 140
					for i = 0, 17 do
						if math.abs((i * 20 - gap + 180) % 360 - 180) > 26 then enemyShot(e.pos.X, e.pos.Z, i * 20, 13 + k * 3) end
					end
					fired(e)
					fx("ding", e.pos)
				end)
			end
		end
	elseif e.kind == "bell" then
		-- The Great Bell: drifts about the middle, then tolls (rings with two gaps), swings (two streams sweeping
		-- back and forth like a pendulum) or slams down twice where you stand (a warning circle first).
		local center = Vector3.new(e.room.x, Y, e.room.z)
		if e.mode ~= "hop" then step(e, (dist > 20 and toT or -toT).Unit * 0.6 + (center - e.pos) * 0.025, e.def.speed, dt) end
		e.modeT -= dt
		if e.mode == "rest" or e.mode == "walk" then
			if e.modeT <= 0 then
				e.pattern = (e.pattern or 0) % 3 + 1
				e.mode = ({ "toll", "swing", "slam" })[e.pattern]
				e.modeT = e.mode == "swing" and 3 or 2.4
				e.shotT, e.count, e.swingT, e.swingBase = 0, 0, 0, angleTo(e.pos, tp)
			end
		elseif e.mode == "toll" then
			e.shotT -= dt
			if e.shotT <= 0 then
				e.shotT = 0.75
				e.count += 1
				fired(e)
				fx("bellring", e.pos)
				local gapA = angleTo(e.pos, tp) + (math.random() - 0.5) * 100
				for i = 0, 29 do
					local ang = i * 12 + e.count * 6
					local d1 = math.abs((ang - gapA + 180) % 360 - 180)
					local d2 = math.abs((ang - gapA + 360) % 360 - 180)
					if d1 > 18 and d2 > 18 then enemyShot(x, z, ang, 15) end
				end
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.2 end
		elseif e.mode == "swing" then
			e.shotT -= dt
			e.swingT += dt
			if e.shotT <= 0 then
				e.shotT = 0.09
				local sway = math.sin(e.swingT * 2.6) * 55
				enemyShot(x, z, e.swingBase + sway, 24)
				enemyShot(x, z, e.swingBase + 180 - sway, 24)
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.2 end
		elseif e.mode == "slam" then
			e.count += 1
			local land = clampToRoom(e, tp)
			fx("slamwarn", land, 7, 0.9)
			e.mode, e.modeT, e.hopFrom, e.hopTo = "hop", 0.9, e.pos, land
			e.model:SetAttribute("Hop", workspace:GetServerTimeNow())
		elseif e.mode == "hop" then
			e.pos = e.hopFrom:Lerp(e.hopTo, math.clamp(1 - e.modeT / 0.9, 0, 1))
			if e.modeT <= 0 then
				fx("slam", e.pos, 8)
				for i = 0, 23 do
					enemyShot(e.pos.X, e.pos.Z, i * 15 + e.count * 7, 26)
				end
				for _, p in ipairs(alivePlayers()) do
					if ((rootOf(p).Position - e.pos) * flat).Magnitude < 7 then G.hurtPlayer(p, 1) end
				end
				G.blastProps(e.pos, 8, 20, true)
				if e.count < 2 then e.mode = "slam" else e.mode, e.modeT = "rest", 1.4 end
			end
		end
		-- Wakes the gargoyles at 66% and 33% health.
		for _, at in ipairs({ 0.66, 0.33 }) do
			if not e["summoned" .. at] and e.hp < e.max * at then
				e["summoned" .. at] = true
				fx("banner", "The Bell wakes the gargoyles!", Color3.fromRGB(235, 185, 85), 1.6)
				for _, side in ipairs({ -1, 1 }) do
					spawnEnemy("gargoyle", e.room, clampToRoom(e, Vector3.new(e.room.x + side * 30, Y, e.room.z - 30)))
				end
			end
		end
		gameState:SetAttribute("BossHP", math.max(0, math.ceil(e.hp)))
	elseif e.kind == "wisp" then
		-- Darts to a spot near you, hangs there a moment glowing, then twinkles: a turning cross of stars and one
		-- straight at you.
		if e.mode == "walk" then
			local a = math.random() * math.pi * 2
			local d = 10 + math.random() * 7
			e.dartTo = clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d))
			e.mode, e.modeT = "dart", 0.9
		elseif e.mode == "dart" then
			e.modeT -= dt
			local to = (e.dartTo - e.pos) * flat
			if to.Magnitude > 1 and e.modeT > 0 then
				step(e, to, 26, dt)
			else
				e.mode, e.modeT = "hover", 0.55
				fx("windup", e.model)
			end
		elseif e.mode == "hover" then
			e.modeT -= dt
			if e.modeT <= 0 then
				e.spin = (e.spin or 0) + 22.5
				for i = 0, 3 do
					enemyShot(x, z, e.spin + i * 90, 19)
				end
				enemyShot(x, z, angleTo(e.pos, tp), 24)
				fired(e)
				e.mode, e.modeT = "rest", 0.5 + math.random() * 0.5
			end
		else
			e.modeT -= dt
			if e.modeT <= 0 then e.mode = "walk" end
		end
	elseif e.kind == "golem" then
		-- Plods into range and flings its three planets: the outer two start wide and curve back across your path.
		-- Every third time it throws the whole system instead: two rings turning opposite ways.
		if dist > 14 then step(e, toT, e.def.speed, dt) elseif dist < 8 then step(e, -toT, e.def.speed, dt) end
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 2.4 + math.random() * 0.6
			e.count = (e.count or 0) + 1
			if e.count % 3 == 0 then
				for i = 0, 9 do
					enemyShot(x, z, i * 36, 13, 0.9)
					enemyShot(x, z, i * 36 + 18, 13, -0.9)
				end
			else
				local a = angleTo(e.pos, tp)
				for _, w in ipairs({ -0.9, 0, 0.9 }) do
					enemyShot(x, z, a - w * 33, 20, w)
				end
			end
			fired(e)
		end
	elseif e.kind == "seer" then
		-- Keeps its distance, drifting sideways; then stares (a line shows where) and fires a beam of void-light
		-- down that line: a dozen bullets flying out together, plus one either side.
		if e.mode == "stare" then
			e.modeT -= dt
			local a = math.rad(e.beamA)
			e.face = Vector3.new(math.sin(a), 0, -math.cos(a))
			if e.modeT <= 0 then
				for k = 0, 11 do
					enemyShot(x, z, e.beamA, 26 + k * 4.5)
				end
				enemyShot(x, z, e.beamA - 24, 18)
				enemyShot(x, z, e.beamA + 24, 18)
				fired(e)
				e.mode, e.timer = "walk", 2.6 + math.random() * 0.8
			end
		else
			step(e, dist > 26 and toT or dist < 16 and -toT or Vector3.new(-toT.Z, 0, toT.X) * e.strafe, e.def.speed, dt)
			e.timer -= fire
			if e.timer <= 0 then
				if math.random() < 0.4 then e.strafe = -e.strafe end
				e.mode, e.modeT = "stare", 0.75
				e.beamA = angleTo(e.pos, tp)
				fx("beamwarn", e.pos, e.beamA, 70, 0.75)
			end
		end
	elseif e.kind == "eclipse" then
		-- The Eclipse: drifts about the middle and rains falling stars around you (each lands in a warning circle
		-- and bursts), spins its corona out in spirals, or throws crescents (fans that curve). Below half health it
		-- gets faster, and its corona spins both ways. Calls down Star Wisps at 66% and 33%.
		local center = Vector3.new(e.room.x, Y, e.room.z)
		step(e, (dist > 22 and toT or -toT).Unit * 0.6 + (center - e.pos) * 0.025, e.def.speed, dt)
		local rage = e.hp < e.max * 0.5
		e.modeT -= dt
		if e.mode == "rest" or e.mode == "walk" then
			if e.modeT <= 0 then
				e.pattern = (e.pattern or 0) % 3 + 1
				e.mode = ({ "starfall", "corona", "crescent" })[e.pattern]
				e.modeT = e.mode == "corona" and 3.4 or 2.3
				e.shotT, e.count = 0, 0
				e.model:SetAttribute("Flare", workspace:GetServerTimeNow())
			end
		elseif e.mode == "starfall" then
			e.shotT -= dt
			if e.shotT <= 0 then
				e.shotT = rage and 0.24 or 0.34
				e.count += 1
				local a = math.random() * math.pi * 2
				local d = e.count == 1 and 0 or 4 + math.random() * 10
				lobBomb(e.pos, clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)), 1.1, true)
				fired(e)
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.3 end
		elseif e.mode == "corona" then
			e.shotT -= dt
			if e.shotT <= 0 then
				e.shotT = rage and 0.11 or 0.15
				e.spin = (e.spin or 0) + 11
				for i = 0, 3 do
					enemyShot(x, z, e.spin + i * 90, 19)
					if rage then enemyShot(x, z, -e.spin + i * 90 + 45, 15) end
				end
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.3 end
		elseif e.mode == "crescent" then
			e.shotT -= dt
			if e.shotT <= 0 then
				e.shotT = rage and 0.5 or 0.65
				e.count += 1
				fired(e)
				local a = angleTo(e.pos, tp)
				local w = e.count % 2 == 0 and 0.7 or -0.7
				for i = -4, 4 do
					enemyShot(x, z, a + i * 9 - w * 25, 22, w)
				end
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.3 end
		end
		for _, at in ipairs({ 0.66, 0.33 }) do
			if not e["summoned" .. at] and e.hp < e.max * at then
				e["summoned" .. at] = true
				fx("banner", "The Eclipse calls down its stars!", Color3.fromRGB(255, 220, 140), 1.6)
				for _, side in ipairs({ -1, 0, 1 }) do
					spawnEnemy("wisp", e.room, clampToRoom(e, Vector3.new(e.room.x + side * 28, Y, e.room.z - 28)))
				end
			end
		end
		gameState:SetAttribute("BossHP", math.max(0, math.ceil(e.hp)))
	elseif e.kind == "cogling" then
		-- Scurries in short dashes about you, stops, and spins out a cog: six bullets that curl as they go.
		if e.mode == "walk" then
			local a = math.random() * math.pi * 2
			local d = 8 + math.random() * 8
			e.runTo = clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d))
			e.mode, e.modeT = "run", 0.8
		elseif e.mode == "run" then
			e.modeT -= dt
			local to = (e.runTo - e.pos) * flat
			if to.Magnitude > 1 and e.modeT > 0 then
				step(e, to, e.def.speed, dt)
			else
				e.mode, e.modeT = "spin", 0.35
				fx("windup", e.model)
			end
		elseif e.mode == "spin" then
			e.modeT -= dt
			if e.modeT <= 0 then
				e.spin = (e.spin or 0) + 30
				for i = 0, 5 do
					enemyShot(x, z, e.spin + i * 60, 17, e.strafe * 1.3)
				end
				fired(e)
				if math.random() < 0.3 then e.strafe = -e.strafe end
				e.mode, e.modeT = "rest", 0.9 + math.random() * 0.6
			end
		else
			e.modeT -= fire
			if e.modeT <= 0 then e.mode = "walk" end
		end
	elseif e.kind == "cuckoo" then
		-- Keeps its distance, sidling; then cuckoos and time stops: a fan of shots hangs frozen in front of it, then
		-- they all fly at once. Every third call it's a ring all round it instead.
		step(e, dist > 24 and toT or dist < 15 and -toT or Vector3.new(-toT.Z, 0, toT.X) * e.strafe, e.def.speed, dt)
		e.timer -= fire
		if e.timer <= 0 then
			e.timer = 2.8 + math.random() * 0.8
			e.count = (e.count or 0) + 1
			if math.random() < 0.4 then e.strafe = -e.strafe end
			local a = angleTo(e.pos, tp)
			if e.count % 3 == 0 then
				for i = 0, 9 do
					-- (Each spawns 3.5 out, or short of a wall it would be inside: one against a wall mustn't send shots
					-- through it into the next room.)
					local r = math.rad(i * 36)
					local out = Vector3.new(math.sin(r), 0, -math.cos(r)) * 3.5
					local wall = workspace:Raycast(Vector3.new(x, Y, z), out, G.rayParams)
					local reach = wall and math.max(0, (wall.Position - Vector3.new(x, Y, z)).Magnitude - 0.6) or 3.5
					enemyShot(x + math.sin(r) * reach, z - math.cos(r) * reach, i * 36, 20, nil, 0.9)
				end
			else
				for i = -2, 2 do
					local r = math.rad(a + i * 12)
					local out = 2.5 + math.abs(i) * 0.7
					enemyShot(x + math.sin(r) * out, z - math.cos(r) * out, a + i * 12, 24, nil, 0.8)
				end
			end
			fx("timestop", e.pos, 0.8)
			fired(e)
		end
	elseif e.kind == "soldier" then
		-- Marches at you (stopping a little way off), firing bursts while its spring is wound. When the spring runs
		-- down it stands still, its key turning, and takes extra damage (see damageEnemy) until it's wound up again.
		e.wind = e.wind or 5 + math.random() * 2
		if e.mode == "unwound" then
			e.modeT -= dt
			if e.modeT <= 0 then
				e.mode, e.wind = "walk", 6 + math.random() * 2
				e.model:SetAttribute("Unwound", false)
			end
		else
			e.wind -= dt
			if dist > 12 then step(e, toT, e.def.speed, dt) end
			e.timer -= fire
			if e.timer <= 0 then
				e.timer = 1.4 + math.random() * 0.4
				-- A burst of three down one line (the later ones faster, so they come in a row), a little apart.
				local a = angleTo(e.pos, tp)
				for k = 0, 2 do
					enemyShot(x, z, a + (k - 1) * 3, 28 + k * 5)
				end
				fired(e)
			end
			if e.wind <= 0 then
				e.mode, e.modeT = "unwound", 2.5
				e.model:SetAttribute("Unwound", true)
			end
		end
	elseif e.kind == "thistle" then
		-- Darts to a spot 10 to 17 studs from you (as a Star Wisp does), trembles, then puffs a ring of ten seeds that
		-- hang frozen a moment and drift outward. Each puff turns the ring by half a gap, so the gaps move.
		if e.mode == "walk" then
			local a = math.random() * math.pi * 2
			local d = 10 + math.random() * 7
			e.dartTo = clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d))
			e.mode, e.modeT = "dart", 0.9
		elseif e.mode == "dart" then
			e.modeT -= dt
			local to = (e.dartTo - e.pos) * flat
			if to.Magnitude > 1 and e.modeT > 0 then
				step(e, to, 26, dt)
			else
				e.mode, e.modeT = "tremble", 0.55
				fx("windup", e.model)
			end
		elseif e.mode == "tremble" then
			e.modeT -= dt
			if e.modeT <= 0 then
				e.spin = (e.spin or 0) + 18
				for i = 0, 9 do
					-- (Each seed starts a little way out, or short of a wall it would be inside, as a Cuckoo's ring does.)
					local ang = e.spin + i * 36
					local r = math.rad(ang)
					local out = Vector3.new(math.sin(r), 0, -math.cos(r)) * 1.8
					local wall = workspace:Raycast(Vector3.new(x, Y, z), out, G.rayParams)
					local reach = wall and math.max(0, (wall.Position - Vector3.new(x, Y, z)).Magnitude - 0.6) or 1.8
					enemyShot(x + math.sin(r) * reach, z - math.cos(r) * reach, ang, 14, nil, 0.45)
				end
				fired(e)
				e.mode, e.modeT = "rest", 0.6 + math.random() * 0.5
			end
		else
			e.modeT -= fire
			if e.modeT <= 0 then e.mode = "walk" end
		end
	elseif e.kind == "thornback" then
		-- Walks at you, winds up and charges as a Grave Brute does, but drops a pair of thorns every tenth of a second
		-- of the charge, aimed out to either side: they hang a moment, then fly, a corridor of thorns bursting open
		-- behind it. It ends the charge with three shots at you.
		if e.mode == "walk" then
			-- (Walking into a prop or pillar between it and you, it gets nowhere: after a moment it lets fly with its three
			-- shots and goes round, one way and then the other if that's blocked too.)
			local from = e.pos
			step(e, (e.detourT or 0) > 0 and Vector3.new(-toT.Z, 0, toT.X) * e.strafe or toT, e.def.speed, dt)
			e.detourT = math.max(0, (e.detourT or 0) - dt)
			local blocked = dist > e.radius + 2 and ((e.pos - from) * flat).Magnitude < e.def.speed * dt * 0.3
			e.blockedT = blocked and (e.blockedT or 0) + dt or 0
			if e.blockedT > 0.8 then
				e.blockedT, e.detourT, e.strafe = 0, 0.9, -e.strafe
				-- (At most one burst every 2 s: wedged in a corner, it would otherwise fire one every detour.)
				if now >= (e.burstReady or 0) then
					e.burstReady = now + 2
					local a = angleTo(e.pos, tp)
					for _, off in ipairs({ -12, 0, 12 }) do
						enemyShot(e.pos.X, e.pos.Z, a + off, 24)
					end
					fired(e)
				end
			end
			e.timer -= fire
			if e.timer <= 0 and dist < 30 then
				e.mode, e.modeT = "windup", 0.6
				fx("windup", e.model)
			end
		elseif e.mode == "windup" then
			e.modeT -= dt
			if e.modeT <= 0 then
				e.mode, e.modeT, e.dropT = "charge", 0.5, 0
				e.chargeDir = toT.Magnitude > 0.1 and toT.Unit or e.face
				e.hitList = {}
			end
		elseif e.mode == "charge" then
			e.modeT -= dt
			e.dropT -= dt
			e.face = e.chargeDir
			step(e, e.chargeDir, 40, dt)
			contactDamage(e)
			if e.dropT <= 0 and e.modeT > 0 then
				e.dropT = 0.1
				local a = math.deg(math.atan2(e.chargeDir.X, -e.chargeDir.Z))
				enemyShot(e.pos.X, e.pos.Z, a + 90, 13, nil, 0.8)
				enemyShot(e.pos.X, e.pos.Z, a - 90, 13, nil, 0.8)
			end
			if e.modeT <= 0 then
				local a = angleTo(e.pos, tp)
				for _, off in ipairs({ -12, 0, 12 }) do
					enemyShot(e.pos.X, e.pos.Z, a + off, 24)
				end
				fired(e)
				e.mode, e.modeT = "rest", 1.2
			end
		else
			e.modeT -= dt
			if e.modeT <= 0 then
				e.mode = "walk"
				e.timer = 1.2 + math.random()
			end
		end
	elseif e.kind == "mourner" then
		-- Keeps its distance as a Bomb Digger does. Every few seconds it kneels (a flash), then weeps three tears: one
		-- where you're heading and two 7 studs either side of it, across its line to you, each bursting into a ring.
		-- Every third time it then covers its face and turns to stone a moment: shots bounce off (see damageEnemy).
		if e.mode == "kneel" then
			e.modeT -= dt
			if e.modeT <= 0 then
				local land = tp + target.AssemblyLinearVelocity * flat * 0.5
				local across = Vector3.new(-toT.Z, 0, toT.X)
				across = across.Magnitude > 0.1 and across.Unit or Vector3.xAxis
				for k = -1, 1 do
					lobBomb(e.pos, clampToRoom(e, land + across * 7 * k), 1.2, true)
				end
				fired(e)
				e.timer = 3 + math.random() * 0.6
				e.count = (e.count or 0) + 1
				if e.count % 3 == 0 then
					e.mode, e.modeT, e.stone = "stone", 1.2, true
					e.model:SetAttribute("Stone", true)
				else
					e.mode = "walk"
				end
			end
		elseif e.mode == "stone" then
			e.modeT -= dt
			e.timer -= fire
			if e.modeT <= 0 then
				e.mode, e.stone = "walk", false
				e.model:SetAttribute("Stone", nil)
			end
		else
			step(e, dist > 24 and toT or dist < 14 and -toT or Vector3.new(-toT.Z, 0, toT.X) * e.strafe, e.def.speed, dt)
			e.timer -= fire
			if e.timer <= 0 then
				if math.random() < 0.4 then e.strafe = -e.strafe end
				e.mode, e.modeT = "kneel", 0.6
				fx("windup", e.model)
			end
		end
	elseif e.kind == "warden" then
		-- The Hedgewarden, the garden's mini boss: a duel (Shared.HEDGEWARDEN has the numbers). It walks at you, turning
		-- slowly to keep its guarded front toward you, then cycles lunge (a warning line, a dash down it that hurts
		-- whoever it touches, its shears snapping a fan at you; then stuck, guard down, open from every side), clip (a
		-- full turn on the spot, a two-armed spiral from its blade tips, its guard turning with it) and hedgerow (rows
		-- of thorns across the room that hang, then roll at you, each with a gap). Below rage its lunges come in
		-- threes; once it has knelt (weak) and got up, it's quicker at everything but the warning and being stuck.
		local W, L = Shared.HEDGEWARDEN, Shared.HEDGEWARDEN.lunge
		local rage = e.hp < e.max * W.rage
		if rage and not e.raged then
			-- (Once, as it goes below rage: what changes, said as the Heartwood's summons are.)
			e.raged = true
			fx("banner", "The Hedgewarden grows wild: " .. W.rageLunges .. " lunges in a row!", Color3.fromRGB(170, 225, 140), 1.6)
		end
		local pace = e.weak and W.risen or 1
		e.wardFace = e.wardFace or e.face
		if e.weak and not e.rose then
			-- Up from kneeling: whatever it was doing is dropped, its guard back up.
			e.rose = true
			e.mode, e.modeT = "walk", W.walk
			setGuard(e, false)
		end
		local mode = e.mode :: string -- (this frame's)
		-- (The warnings and being stuck are the player's, so they never speed up.)
		e.modeT -= (mode == "aim" or mode == "stuck" or mode == "clipwarn") and dt or dt * pace * (mode == "walk" and Shared.DIFFICULTY[tower.tier].fire or 1)
		if mode == "walk" then
			local sees = wardenSees(e, tp)
			e.unseenT = sees and 0 or (e.unseenT or 0) + dt
			e.wardFace = turnToward(e.wardFace, toT, W.turn * pace * dt)
			if dist > e.radius + 3 then
				local speed = (rage and W.rageSpeed or e.def.speed) * pace
				if sees then
					step(e, toT, speed, dt)
				else
					-- (A hedge or a prop between it and you: it walks round, one way, and the other way if that's blocked.)
					local from = e.pos
					step(e, Vector3.new(-toT.Z, 0, toT.X).Unit * e.strafe + toT.Unit * 0.3, speed, dt)
					if ((e.pos - from) * flat).Magnitude < speed * dt * 0.3 then e.strafe = -e.strafe end
				end
			end
			-- (A lunge waits until it can see you; after hunt seconds of not seeing you, it skips to its next other pattern.)
			local nextP = (e.pattern or 0) % #W.order + 1
			if e.modeT <= 0 and W.order[nextP] == "lunge" and not sees and e.unseenT >= W.hunt then
				while W.order[nextP] == "lunge" do nextP = nextP % #W.order + 1 end
			end
			if e.modeT <= 0 and (sees or W.order[nextP] ~= "lunge") then
				e.pattern = nextP
				local pick = W.order[e.pattern]
				if pick == "lunge" then
					e.lunges = rage and W.rageLunges or 1
					wardenAim(e, tp)
				elseif pick == "clip" then
					-- (It plants its feet a moment first, the windup showing: the clip's warning.)
					e.mode, e.modeT = "clipwarn", W.clip.warn
					fx("windup", e.model)
				else
					e.mode, e.modeT = "plant", W.hedgerow.hang + (W.hedgerow.rows - 1) * W.hedgerow.stagger
					fx("windup", e.model)
					hedgerow(e, tp)
				end
			end
		elseif mode == "aim" then
			if e.modeT <= 0 then
				e.mode, e.modeT, e.hitList = "lunge", L.time, {}
			end
		elseif mode == "lunge" then
			-- (Straight down its warning line only: anything in its way, a wall, a hedge or a prop, ends this lunge where
			-- it is, so it never slides round past the line's end.)
			local want = e.pos + e.chargeDir * L.speed * pace * dt
			local cut = ((clampToRoom(e, want) - want) * flat).Magnitude > 0.01
			if not cut then e.pos = Vector3.new(want.X, Y, want.Z) end
			contactDamage(e)
			if e.modeT <= 0 or cut then
				-- (Its shears' fan hangs a moment where it is before it flies: you see it coming.)
				local a = angleTo(e.pos, tp)
				for i = 0, L.snap - 1 do
					enemyShot(e.pos.X, e.pos.Z, a + (i - (L.snap - 1) / 2) * L.snapGap, L.snapSpeed, nil, L.snapHang)
				end
				fired(e)
				e.lunges -= 1
				if e.lunges > 0 then
					e.mode, e.modeT = "between", L.between
				else
					e.mode, e.modeT = "stuck", L.stuck
					setGuard(e, true)
				end
			end
		elseif mode == "between" then
			-- (The next in a row, if it can still see you; if not, the row ends there, shears in the ground.)
			if e.modeT <= 0 then
				if wardenSees(e, tp) then
					wardenAim(e, tp)
				else
					e.mode, e.modeT = "stuck", L.stuck
					setGuard(e, true)
				end
			end
		elseif mode == "clipwarn" then
			if e.modeT <= 0 then
				e.mode, e.modeT, e.shotT = "clip", W.clip.time, 0
				e.spinA, e.spinDir = math.deg(math.atan2(e.wardFace.X, -e.wardFace.Z)), math.random() < 0.5 and 1 or -1
			end
		elseif mode == "stuck" then
			if e.modeT <= 0 then
				setGuard(e, false)
				e.mode, e.modeT = "walk", W.walk
			end
		elseif mode == "clip" then
			local C = W.clip
			e.spinA += e.spinDir * 360 / C.time * dt * pace
			local r = math.rad(e.spinA)
			e.wardFace = Vector3.new(math.sin(r), 0, -math.cos(r))
			e.shotT -= dt * pace
			while e.shotT <= 0 do
				e.shotT += C.every
				for _, a in ipairs({ e.spinA, e.spinA + 180 }) do
					-- (From the blade tip, or short of a wall it would be inside, as a Cuckoo's ring does.)
					local ra = math.rad(a)
					local out = Vector3.new(math.sin(ra), 0, -math.cos(ra)) * C.tip
					local wall = workspace:Raycast(Vector3.new(x, Y, z), out, G.rayParams)
					local reach = wall and math.max(0, (wall.Position - Vector3.new(x, Y, z)).Magnitude - 0.6) or C.tip
					enemyShot(x + math.sin(ra) * reach, z - math.cos(ra) * reach, a, C.speed)
				end
			end
			if e.modeT <= 0 then e.mode, e.modeT = "walk", W.walk end
		elseif mode == "plant" then
			if e.modeT <= 0 then e.mode, e.modeT = "walk", W.walk end
		else
			e.mode, e.modeT = "walk", W.walk -- (a mode it doesn't know, such as one given it at its spawn)
		end
		e.face = e.wardFace
	elseif e.kind == "automaton" then
		-- The Grand Automaton: lumbers about the middle and cycles its hands (two clock hands of bullets sweeping
		-- round, the long one fast, the short one slow the other way), a time stop (a ring of frozen bullets all round
		-- you that closes in at once) and its gears (lobbed, bursting into rings). Below half health it's faster
		-- and strikes midnight too: twelve chimes, each a ring with a gap that moves round. Winds up Coglings at
		-- 66% and 33%.
		local center = Vector3.new(e.room.x, Y, e.room.z)
		local rage = e.hp < e.max * 0.5
		if e.mode ~= "hands" then step(e, (dist > 24 and toT or -toT).Unit * 0.5 + (center - e.pos) * 0.03, e.def.speed, dt) end
		e.modeT -= dt
		if e.mode == "rest" or e.mode == "walk" then
			if e.modeT <= 0 then
				local order = rage and { "hands", "timestop", "gears", "midnight" } or { "hands", "timestop", "gears" }
				e.pattern = (e.pattern or 0) % #order + 1
				e.mode = order[e.pattern]
				e.modeT = ({ hands = 4, timestop = 2.4, gears = 2.4, midnight = 3.4 })[e.mode]
				e.shotT, e.count = 0, 0
				e.minA, e.hourA = angleTo(e.pos, tp) + 180, angleTo(e.pos, tp) + 90
				e.model:SetAttribute("Pattern", e.mode)
			end
		elseif e.mode == "hands" then
			e.shotT -= dt
			e.minA += dt * (rage and 95 or 75)
			e.hourA -= dt * (rage and 30 or 22)
			if e.shotT <= 0 then
				e.shotT = 0.09
				enemyShot(x, z, e.minA, 26)
				enemyShot(x, z, e.hourA, 16)
				if rage then enemyShot(x, z, e.minA + 180, 26) end
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.2 end
		elseif e.mode == "timestop" then
			if e.count == 0 then
				e.count = 1
				fx("banner", "Time stops!", Color3.fromRGB(255, 225, 150), 1.1)
				-- (Rings of frozen bullets round where you stand, aimed in at that spot: get out through a gap.)
				for ring, r in ipairs(rage and { 13, 19 } or { 13 }) do
					local n = ring == 1 and 12 or 16
					for i = 0, n - 1 do
						local a = i * 360 / n + (ring - 1) * 11
						local p = clampToRoom(e, tp + Vector3.new(math.sin(math.rad(a)), 0, -math.cos(math.rad(a))) * r)
						enemyShot(p.X, p.Z, angleTo(p, tp), 15, nil, 1.1 + (ring - 1) * 0.35)
					end
				end
				fx("timestop", tp, 1.1)
				fired(e)
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1 end
		elseif e.mode == "gears" then
			e.shotT -= dt
			if e.shotT <= 0 then
				e.shotT = rage and 0.45 or 0.6
				e.count += 1
				local a = math.random() * math.pi * 2
				local d = e.count == 1 and 0 or 5 + math.random() * 9
				lobBomb(e.pos, clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)), 1, true)
				fired(e)
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.2 end
		elseif e.mode == "midnight" then
			e.shotT -= dt
			if e.shotT <= 0 and e.count < 12 then
				e.shotT = 0.26
				e.count += 1
				local gap = e.count * 30
				for i = 0, 23 do
					local a = i * 15
					if math.abs((a - gap + 180) % 360 - 180) > 22 then enemyShot(x, z, a, 17) end
				end
				fx("ding", Vector3.new(x, Y, z))
				fired(e)
			end
			if e.modeT <= 0 then e.mode, e.modeT = "rest", 1.3 end
		end
		for _, at in ipairs({ 0.66, 0.33 }) do
			if not e["summoned" .. at] and e.hp < e.max * at then
				e["summoned" .. at] = true
				fx("banner", "The Automaton winds up its Coglings!", Color3.fromRGB(255, 205, 120), 1.6)
				for _, side in ipairs({ -1, 0, 1 }) do
					spawnEnemy("cogling", e.room, clampToRoom(e, Vector3.new(e.room.x + side * 28, Y, e.room.z - 28)))
				end
			end
		end
		gameState:SetAttribute("BossHP", math.max(0, math.ceil(e.hp)))
	elseif e.kind == "heartwood" then
		-- The Heartwood: never moves (speed 0: it only turns to face you) and cycles curtains (Shared.HEARTWOOD has
		-- the numbers): rootbreak (roots break along warning lines, bullets flying out sideways), petalfall (petals hang
		-- where they'll be, then all ride the same wind, which turns each cast) and seedfall (pods land in circles and
		-- burst). Below half health it adds bloom, a petal spiral, and its roots come faster and more. Wakes its garden
		-- at 66%; at 33% wakes more, and its heart opens: it takes more damage and fires a root in every rest.
		local H = Shared.HEARTWOOD
		local rage = e.hp < e.max * H.rage
		e.clock = (e.clock or 0) + dt
		e.roots = e.roots or {}
		e.modeT -= dt
		local mode = e.mode :: string -- (this frame's pattern)
		if mode == "rest" or mode == "walk" then
			if e.modeT <= 0 then
				local order = rage and { "rootbreak", "petalfall", "seedfall", "bloom" } or { "rootbreak", "petalfall", "seedfall" }
				e.pattern = (e.pattern or 0) % #order + 1
				local pick = order[e.pattern]
				e.mode, e.modeT = pick, H[pick].length
				e.shotT, e.count = 0, 0
				if pick == "rootbreak" then
					local speed = rage and H.rootbreak.rageSpeed or H.rootbreak.speed
					for i, a in ipairs(Shared.rootAngles(angleTo(e.pos, tp), rage)) do
						queueRoot(e, a, (i - 1) * H.rootbreak.gap, speed)
					end
				end
			end
		elseif mode == "rootbreak" then
			if e.modeT <= 0 then heartwoodRest(e, tp, rage) end
		elseif mode == "petalfall" then
			local P = H.petalfall
			e.shotT -= dt
			if e.shotT <= 0 and e.count < P.casts then
				e.shotT = P.gap
				e.count += 1
				e.wind = ((e.wind or -90) + 90) % 360 -- (north, east, south, west, and round again)
				for _ = 1, P.petals do
					local spot = petalSpot(e, tp)
					if spot then enemyShot(spot.X, spot.Z, e.wind, P.speed, P.curl, P.hang) end
				end
				fired(e)
			end
			if e.modeT <= 0 then heartwoodRest(e, tp, rage) end
		elseif mode == "seedfall" then
			local S = H.seedfall
			e.shotT -= dt
			if e.shotT <= 0 and e.count < S.pods then
				e.shotT = rage and S.rageGap or S.gap
				e.count += 1
				local a = math.random() * math.pi * 2
				local d = e.count == 1 and 0 or S.near + math.random() * (S.far - S.near)
				lobBomb(e.pos, clampToRoom(e, tp + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)), S.flight, true)
				fired(e)
			end
			if e.modeT <= 0 then heartwoodRest(e, tp, rage) end
		elseif mode == "bloom" then
			local B = H.bloom
			e.shotT -= dt
			if e.shotT <= 0 then
				e.shotT = B.every
				e.count += 1
				e.spin = (e.spin or 0) + B.turn
				local curl = e.count % 2 == 0 and B.curl or -B.curl
				for i = 0, B.arms - 1 do
					enemyShot(x, z, e.spin + i * 360 / B.arms, B.speed, curl)
				end
			end
			if e.modeT <= 0 then heartwoodRest(e, tp, rage) end
		end
		updateRoots(e)
		-- Wakes its garden along the north side of the room (each wake once, however many players are hitting it).
		for k, s in ipairs(H.summons) do
			if not e["summoned" .. k] and e.hp < e.max * s.at then
				e["summoned" .. k] = true
				fx("banner", s.banner, Color3.fromRGB(235, 200, 255), 1.6)
				-- (Each wakes at its spot on the north side, unless a player is close to it: then anywhere clear of
				-- everyone, as a wave's enemies do. Marks show where, a moment before, as for a wave.)
				local woken = {}
				for i, kind in ipairs(s.kinds) do
					local side = i - (#s.kinds + 1) / 2
					local spot = clampToRoom(e, Vector3.new(e.room.x + side * 24, Y, e.room.z - 30))
					for _, p in ipairs(alivePlayers()) do
						if ((rootOf(p).Position - spot) * flat).Magnitude < 14 then
							-- (Never inside the trunk, either: if no clear spot turns up, it wakes at its own spot.)
							for _ = 1, 8 do
								local other = G.spawnSpot(e.room)
								if ((other - e.pos) * flat).Magnitude >= e.radius + 4 then
									spot = other
									break
								end
							end
							break
						end
					end
					table.insert(woken, { kind = kind, pos = spot })
				end
				local spots = {}
				for _, w in ipairs(woken) do table.insert(spots, w.pos) end
				fx("spawnmark", spots)
				local myRun = G.runId
				task.delay(0.9, function()
					if myRun ~= G.runId or e.dead or G.runOver then return end
					for _, w in ipairs(woken) do spawnEnemy(w.kind, e.room, w.pos) end
				end)
			end
		end
		if not e.heartOpen and e.hp < e.max * H.heart then openHeart(e) end
		gameState:SetAttribute("BossHP", math.max(0, math.ceil(e.hp)))
	elseif e.kind == "keeper" then
		-- The boss: drifts around the middle and cycles spiral, fan and ring attacks.
		local center = Vector3.new(e.room.x, Y, e.room.z)
		local want = (dist > 18 and toT or -toT).Unit * 0.7 + (center - e.pos) * 0.02
		step(e, want, e.def.speed, dt)
		e.modeT -= dt
		if e.mode == "rest" or e.mode == "walk" then
			if e.modeT <= 0 then
				e.pattern = (e.pattern or 0) % 3 + 1
				e.mode = ({ "spiral", "fans", "rings" })[e.pattern]
				e.modeT = e.mode == "spiral" and 3.2 or 2.4
				e.shotT = 0
				e.count = 0
			end
		else
			e.shotT -= dt
			if e.shotT <= 0 then
				if e.mode == "spiral" then
					e.shotT = 0.13
					e.spin = (e.spin or 0) + 13
					for i = 0, 2 do
						enemyShot(x, z, e.spin + i * 120, 20)
					end
				elseif e.mode == "fans" then
					fired(e)
					e.shotT = 0.8
					local a = angleTo(e.pos, tp)
					for i = -3, 3 do
						enemyShot(x, z, a + i * 11, 26)
					end
				else
					fired(e)
					e.shotT = 0.75
					e.count += 1
					for i = 0, 17 do
						enemyShot(x, z, i * 20 + e.count * 10, 16)
					end
				end
			end
			if e.modeT <= 0 then
				e.mode = "rest"
				e.modeT = 1.3
			end
		end
		-- Calls in Boneheads at 60% and 30% health.
		for _, at in ipairs({ 0.6, 0.3 }) do
			if not e["summoned" .. at] and e.hp < e.max * at then
				e["summoned" .. at] = true
				fx("banner", "The Keeper calls for help!", Color3.fromRGB(120, 255, 150), 1.6)
				for _, side in ipairs({ -1, 1 }) do
					spawnEnemy("bonehead", e.room, clampToRoom(e, e.pos + Vector3.new(side * 10, 0, 6)))
				end
			end
		end
		gameState:SetAttribute("BossHP", math.max(0, math.ceil(e.hp)))
	end
	place(e, CFrame.lookAt(e.pos, e.pos + e.face))
end

-- (For the other parts.)
G.addGoldGlow, G.clampToRoom, G.damageEnemy, G.lobBomb, G.retire, G.spawnEnemy = addGoldGlow, clampToRoom, damageEnemy, lobBomb, retire, spawnEnemy
G.special, G.updateEnemy = special, updateEnemy
return true
