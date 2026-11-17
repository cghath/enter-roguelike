-- The server's part for a run's start and end, and enemies dying.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local moveDoor, Shared, doorFolder, FxRemote, gameState, dyingFolder = G.moveDoor, G.Shared, G.doorFolder, G.FxRemote, G.gameState, G.dyingFolder
local lootFolder, START_SPOT, tower, party, rooms, enemies = G.lootFolder, G.START_SPOT, G.tower, G.party, G.rooms, G.enemies
local enemyBullets, playerBullets, outgoing, stopPhantoms, runners, fx = G.enemyBullets, G.playerBullets, G.outgoing, G.stopPhantoms, G.runners, G.fx
local awardBadge, onboardingStep, runStep, stats, revive, resetPlayer = G.awardBadge, G.onboardingStep, G.runStep, G.stats, G.revive, G.resetPlayer
local setDoors, applyRemix, addSouls, buildChest, buildGunPedestal, dropHeart = G.setDoors, G.applyRemix, G.addSouls, G.buildChest, G.buildGunPedestal, G.dropHeart
local dropSouls, listOf, markSeen, profiles, retire, runSouls = G.dropSouls, G.listOf, G.markSeen, G.profiles, G.retire, G.runSouls
local souls, syncProfile = G.souls, G.syncProfile

-- Beating the daily: bonus souls (more for a streak of days in a row), once per day.
local function payDaily()
	if G.dailyClears.day ~= G.daily.day then G.dailyClears = { day = G.daily.day, names = {} } end
	for _, p in ipairs(runners()) do
		local prof = profiles[p]
		if prof then
			if prof.dailyDay == G.daily.day then
				FxRemote:FireClient(p, "dailydone", 0, prof.streak or 0)
			else
				prof.streak = prof.dailyDay == G.daily.day - 1 and (prof.streak or 0) + 1 or 1
				prof.dailyDay = G.daily.day
				if prof.streak >= 7 then awardBadge(p, "streak") end
				local bonus = Shared.dailyReward(prof.streak)
				addSouls(p, bonus)
				stats.souls(p, true, bonus, prof.souls, "Daily")
				syncProfile(p)
				FxRemote:FireClient(p, "dailydone", bonus, prof.streak)
				task.spawn(G.saveProfile, p)
			end
		end
		if not table.find(G.dailyClears.names, p.DisplayName) then table.insert(G.dailyClears.names, p.DisplayName) end
		task.spawn(party.addDailyClear, G.daily.day, p) -- (and on every lobby's board, see party.readDailyClears)
	end
	party.showDailyClears()
end

-- One step of a kill that touches a model or plays an effect, in a guard of its own: a broken model can't stop the
-- rest of the kill (a boss's floor is already given by then, see killEnemy).
local function guarded(what, f)
	local ok, err = pcall(f)
	if not ok then warn("Enter: killing an enemy failed at " .. what .. ": " .. tostring(err)) end
end

function G.killEnemy(e, possessed)
	if e.dead then return end
	e.dead = true
	-- A boss beats the floor (unless the team already wiped: a late shot doesn't win it back). That comes first,
	-- before anything that touches a model, so a broken model can't leave the room stuck; it all happens in one
	-- frame, so the screens see it as before.
	local beaten = e.def.boss and not G.runOver
	local floor, top, others = 0, false, {}
	if beaten then
		for _, other in ipairs(enemies) do
			if not other.dead then
				other.dead = true
				table.insert(others, other)
			end
		end
		table.clear(enemyBullets)
		table.clear(outgoing) -- (any fired this same frame, not sent yet, would arrive after the screens cleared theirs)
		fx("clearbullets")
		gameState:SetAttribute("BossName", "")
		rooms[e.room.id].status = "cleared"
		tower.publishCleared()
		setDoors(e.room, false)
		-- The top floor's boss wins the run; any other floor's raises stairs to the next (the phantom crew only
		-- ever plays the Crypt).
		floor = e.room.floor
		top = G.runMode == "phantom" or floor >= #Shared.FLOORS
		if top then G.runOver = true end
		for _, p in ipairs(runners()) do
			if p:GetAttribute("Down") then revive(p) end
		end
		if top then
			fx("victory", G.runMode ~= "phantom", e.kind) -- (the boss beaten, for its own last words)
		else
			fx("floorclear", Shared.FLOORS[floor].name, Shared.FLOORS[floor + 1].name)
			tower.raiseStairs(e.room, e.pos)
		end
		local myRun = G.runId
		if top then
			task.delay(12, function()
				if myRun == G.runId then G.endRun() end
			end)
		end
	end
	-- (A body someone took over pays its souls too: possessing is the game, not a way to lose out.)
	guarded("its souls", function()
		dropSouls(e.pos, (Shared.SOULS[e.kind] or 1) * (e.golden and Shared.GOLDEN_SOULS or 1))
	end)
	guarded("its body", function()
		if not possessed then
			fx("edie", e.pos, e.def.color, e.def.boss or e.def.mini, e.kind, e.shotBy and e.shotBy.UserId) -- (a shot that finished it: its shooter's kill effect)
			if not e.def.boss and not e.def.mini and math.random() < 0.06 then dropHeart(e.pos) end
			retire(e.model)
		else
			e.model:Destroy()
		end
	end)
	for _, other in ipairs(others) do
		guarded("a body the boss took with it", function()
			fx("edie", other.pos, other.def.color, nil, other.kind)
			retire(other.model)
		end)
	end
	if e.def.mini then
		-- A mini boss, killed or possessed: a heart where it fell, its bar gone, and in everyone's Bestiary. (Its room
		-- clears as any fight room does, once it's gone: see checkRooms.)
		dropHeart(e.pos)
		gameState:SetAttribute("BossName", "")
		gameState:SetAttribute("BossMini", nil)
		for _, p in ipairs(runners()) do markSeen(p, e.kind, e.def.name) end
	end
	if beaten then
		if top and G.runMode == "daily" and G.daily then
			task.delay(3, function() if G.daily then payDaily() end end)
		end
		local group = runners()
		for _, p in ipairs(group) do
			markSeen(p, e.kind, e.def.name)
			if top then FxRemote:FireClient(p, "runsouls", runSouls[p] or 0) end
			if top and G.runMode == "normal" then tower.conquer(p) end
			if top then party.clearSaved(p) end
			runStep(p, (floor - 1) * 10 + 9, "Beat " .. e.def.name)
			stats.floor(p, "complete", floor)
			if top then stats.result = "win" end
			if floor > 1 then continue end -- (the badges below are for the Crypt's Keeper)
			awardBadge(p, "keeper")
			onboardingStep(p, 6)
			-- Buddy System: a Roblox friend was in the run too.
			task.spawn(function()
				for _, other in ipairs(group) do
					local ok, friends = pcall(function() return other ~= p and p:IsFriendsWith(other.UserId) end)
					if ok and friends then
						awardBadge(p, "buddy")
						return
					end
				end
			end)
		end
		-- Beating the Keeper without a hit: the Unscathed trophy (once) and bonus souls (every time). It's
		-- told after the victory banner (and the daily's, on a daily).
		local masters = {}
		for _, p in ipairs(runners()) do
			if p:GetAttribute("Flawless") and not p:GetAttribute("Down") then table.insert(masters, p) end
			p:SetAttribute("Flawless", nil)
		end
		task.delay(top and G.runMode == "daily" and 7.5 or 3, function()
			for _, p in ipairs(masters) do
				if p.Parent then
					addSouls(p, Shared.MASTER_SOULS)
					FxRemote:FireClient(p, "masterboss", Shared.MASTER_SOULS, e.def.name)
					if e.kind == "keeper" then -- (the trophy and badge are the Crypt Keeper's)
						markSeen(p, "keeper_master", "Unscathed trophy")
						awardBadge(p, "master")
					end
					task.spawn(G.saveProfile, p)
				end
			end
		end)
	end
end

function G.resetRun()
	G.runId += 1
	G.runOver = false
	applyRemix()
	for _, e in ipairs(enemies) do
		e.dead = true
		e.model:Destroy()
	end
	table.clear(enemies)
	table.clear(enemyBullets)
	table.clear(playerBullets)
	table.clear(outgoing)
	if G.cards then table.clear(G.cards.hands) end -- (a shrine's hand left from the last run would block the next shrine)
	lootFolder:ClearAllChildren()
	dyingFolder:ClearAllChildren()
	gameState:SetAttribute("BossName", "")
	gameState:SetAttribute("BossMini", nil)
	for _, room in ipairs(Shared.ROOMS) do
		local fights = room.kind == "fight" or room.kind == "boss"
		rooms[room.id] = { status = fights and "idle" or "cleared", wave = 0, spawning = false, emptySince = nil :: number? } -- (emptySince: see checkRooms)
		setDoors(room, false)
	end
	gameState:SetAttribute("Cleared", "")
	-- Sealed rooms start shut, along with the doorway into them.
	for _, room in ipairs(Shared.ROOMS) do
		if room.lockedBy then
			setDoors(room, true)
			for _, c in ipairs(Shared.CORRIDORS) do
				local door = (c[3] == room.id and c[1] == room.lockedBy and doorFolder:FindFirstChild(c[1] .. "_" .. c[2]))
				if door then moveDoor(door, true) end
			end
		end
	end
	-- Each floor's landing stays shut until everyone has picked a card there (see the Tower section).
	for _, room in ipairs(Shared.ROOMS) do
		if room.kind == "landing" then setDoors(room, true) end
	end
	tower.reset()
	tower.buildSecrets()
	tower.buildLore()
	-- The Armory on each floor offers a random gun from everything the players have unlocked, other than what they
	-- started with.
	local pool = {}
	for _, p in ipairs(runners()) do
		for id in pairs(profiles[p] and profiles[p].guns or {}) do pool[id] = true end
	end
	local fresh = table.clone(pool)
	for _, p in ipairs(runners()) do
		fresh[profiles[p] and profiles[p].start or ""] = nil
	end
	if G.daily then fresh[G.daily.gun or ""] = nil end
	local choices = listOf(next(fresh) and fresh or pool)
	for f = 1, #Shared.FLOORS do
		buildChest(f)
		G.belt.buildRack(f)
		-- A floor with guns of its own (the cathedral) offers one of those in its Armory, found or not.
		local own = {}
		for id, a in pairs(Shared.ATTACKS) do
			if a.floor == f and not a.form then table.insert(own, id) end
		end
		table.sort(own)
		if #own > 0 then
			buildGunPedestal(own[math.random(#own)], f)
		else
			buildGunPedestal(#choices > 0 and choices[math.random(#choices)] or Shared.DEFAULT_GUNS[1], f)
		end
	end
	for _, s in ipairs(souls) do s.part:Destroy() end
	table.clear(souls)
	table.clear(runSouls)
end

-- Takes a group from a portal down into a freshly reset dungeon.
-- from: the floor to start on, continuing a saved run (see Party).
local function startRun(mode, group, tier, from)
	party.inSavedRun = {}
	if G.runMode == "phantom" then stopPhantoms() end -- real players take over from the phantom crew
	G.runMode = mode
	G.daily = mode == "daily" and Shared.daily(Shared.today()) or nil
	for _, p in ipairs(group) do p:SetAttribute("InRun", true) end
	G.resetRun()
	tower.tier = mode == "normal" and (tier or gameState:GetAttribute("Tier") or 1) or 1
	gameState:SetAttribute("RunTier", tower.tier)
	G.runFunnelId = game:GetService("HttpService"):GenerateGUID(false)
	stats.result = "left" -- (until it's won or wiped)
	for _, p in ipairs(group) do
		onboardingStep(p, 2)
		runStep(p, 1, "Run started")
		stats.started[p] = os.clock()
		stats.floor(p, "start", 1)
		stats.custom(p, "RunGun", 1, p:GetAttribute("Gun") or "pistol", stats.runFields())
		-- (Been down at least once: the lobby's start-here guide is done for them. No Bestiary entry, no toast.)
		local prof = profiles[p]
		if prof and not prof.seen.ran then
			prof.seen.ran = true
			prof.dirty = true
			syncProfile(p)
		end
	end
	for i, p in ipairs(group) do
		resetPlayer(p, START_SPOT * CFrame.new((i - (#group + 1) / 2) * 3, 0, 0))
	end
	G.runActive = true
	gameState:SetAttribute("RunActive", true)
	gameState:SetAttribute("RunMode", mode)
	for _, p in ipairs(group) do
		FxRemote:FireClient(p, "runstart", mode, G.daily and G.daily.twist.name, G.daily and G.daily.twist.desc, tower.tier)
	end
	if from then
		tower.floor, tower.stairs, tower.deadline, tower.climbed = from - 1, nil, nil, {}
		for i, p in ipairs(group) do
			party.applySaved(p, from, tower.tier) -- (anyone without a save for this floor comes along as they are)
			local root = G.rootOf(p)
			if root then root.CFrame = Shared.floorStart(from) * CFrame.new((i - 2.5) * 3, 0, 0) end
		end
		tower.landing()
	end
end

-- The run is over (won, lost, or everyone left): back up to the lobby, and the dungeon resets for the next.
function G.endRun()
	if not G.runActive then return end
	G.runActive = false
	stopPhantoms()
	local group = runners()
	if G.runMode ~= "phantom" then
		for _, p in ipairs(group) do
			stats.custom(p, "RunEnd", math.floor(os.clock() - (stats.started[p] or os.clock())), stats.result, tower.floor, (stats.runFields()))
			stats.souls(p, true, runSouls[p], profiles[p] and profiles[p].souls, "Run")
			stats.started[p] = nil
		end
	end
	G.runMode, G.daily = "normal", nil
	for _, p in ipairs(group) do
		p:SetAttribute("InRun", false)
		resetPlayer(p, Shared.LOBBY_SPOT * CFrame.new(math.random(-4, 4), 0, math.random(-3, 3)))
		FxRemote:FireClient(p, "lobby")
	end
	G.resetRun()
	tower.tier = 1
	gameState:SetAttribute("RunTier", 1)
	gameState:SetAttribute("RunActive", false)
	gameState:SetAttribute("RunMode", "")
	if party.isRunServer then party.home() end
end

-- (For the other parts.)
G.startRun = startRun
return true
