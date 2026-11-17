-- The server's part for run servers, watching, and what lobbies hear of other servers.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Players, RunService, Shared, remote, FxRemote, gameState = G.Players, G.RunService, G.Shared, G.remote, G.FxRemote, G.gameState
local flat, tower, party, rooms, enemies, lobby = G.flat, G.tower, G.party, G.rooms, G.enemies, G.lobby
local phantoms, rootOf, runners, alivePlayers, fx, testSwitch = G.phantoms, G.rootOf, G.runners, G.alivePlayers, G.fx, G.testSwitch
local awardBadge, stats, wavesOf, nextWave, startFight, clearRoom = G.awardBadge, G.stats, G.wavesOf, G.nextWave, G.startFight, G.clearRoom
local profiles, runSouls, startRun, syncProfile = G.profiles, G.runSouls, G.startRun, G.syncProfile

-- Runs on their own servers -------------------------------------------------------------------------------
-- In a published game no run is played in a lobby server: when a portal's countdown ends, its group is teleported
-- to a new private (reserved) server of this same place, which starts their run as soon as they've all arrived and
-- sends them back to the lobby server they came from when it's over. So every group can play at once, however full
-- the lobby is. Studio can't teleport, so there (and when a teleport fails) the run is played right here instead,
-- one at a time, as before. Test switch EnterTestRunServer = "normal" or "daily" makes a Studio test act like a
-- run server that was sent everyone in it (EnterTestTier picks the tier).
party.TS = game:GetService("TeleportService")
party.isRunServer = (game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0) or testSwitch("EnterTestRunServer") ~= nil
party.sending = {} -- player -> true while their teleport is on its way
party.started = false -- (a run server) its run has begun
-- Can this server send groups away? (A lobby server of the published game.)
function party.teleports()
	return not RunService:IsStudio() and not party.isRunServer
end
-- A portal's group: off to a run server of their own, or, if that can't be done, down into this one's dungeon.
function party.go(mode, group)
	for _, p in ipairs(group) do
		local prof = profiles[p]
		if prof and prof.loaded and not prof.seen.ran and stats.joined[p] then
			stats.custom(p, "FirstRunSeconds", math.floor(os.clock() - stats.joined[p]))
		end
	end
	local tier = mode == "normal" and (gameState:GetAttribute("Tier") or 1) or 1
	-- (Someone in this group chose to continue their saved run: its floor and difficulty. A group they aren't in
	-- leaves their choice standing.)
	local from
	if party.continuing and table.find(group, party.continuing) then
		local saved = mode == "normal" and profiles[party.continuing] and profiles[party.continuing].saved
		if saved then from, tier = saved.floor, saved.tier end
		party.setContinue(nil)
	end
	local function here()
		local left = {}
		for _, p in ipairs(group) do
			party.sending[p] = nil
			if p.Parent and not p:GetAttribute("InRun") then table.insert(left, p) end
		end
		if #left == 0 then return end
		if not G.runActive or G.runMode == "phantom" then
			startRun(mode, left, tier, from)
		else
			for _, p in ipairs(left) do FxRemote:FireClient(p, "partyfail") end
		end
	end
	if not party.teleports() then return here() end
	local ids = {}
	for _, p in ipairs(group) do
		party.sending[p] = true
		table.insert(ids, p.UserId)
		FxRemote:FireClient(p, "partysend", mode)
	end
	task.spawn(function()
		-- (The server is reserved first, so its code can go along: the run passes it on to the lobbies, which use
		-- it to send watchers in. Without one the run just can't be watched from elsewhere.)
		local options = Instance.new("TeleportOptions")
		local reserved, code = pcall(function() return party.TS:ReserveServerAsync(game.PlaceId) end)
		if reserved and type(code) == "string" then
			options.ReservedServerAccessCode = code
		else
			code = nil
			options.ShouldReserveServer = true
		end
		options:SetTeleportData({ enter = 1, mode = mode, tier = tier, ids = ids, from = game.JobId, code = code, floor = from })
		local ok, err = pcall(function() return party.TS:TeleportAsync(game.PlaceId, group, options) end)
		if not ok then
			warn("Enter: couldn't send a group to its own server, so it plays here: " .. tostring(err))
			here()
			return
		end
		-- (Anyone still here a while later never went: free to try again.)
		task.delay(30, function()
			for _, p in ipairs(group) do party.sending[p] = nil end
		end)
	end)
end
-- One player's teleport didn't work out: they're back in the lobby, free to step in again.
party.TS.TeleportInitFailed:Connect(function(player, _, message)
	local watcher = party.sending[player] == "watch"
	party.sending[player] = nil
	warn("Enter: teleport failed for " .. player.Name .. ": " .. tostring(message))
	local tries = party.isRunServer and party.homeTries[player]
	if tries then
		-- (A run server sending them home: their own lobby may be gone, so any lobby, after a moment.)
		if tries < 3 then
			FxRemote:FireClient(player, "pickup", "Couldn't reach your lobby: finding another...", Color3.fromRGB(255, 200, 120))
			task.delay(2, function() party.sendBack({ player }, nil) end)
		else
			FxRemote:FireClient(player, "pickup", "The lobby can't be reached right now. Step into the portal to play again here", Color3.fromRGB(255, 150, 120))
		end
		return
	end
	FxRemote:FireClient(player, watcher and "watchfail" or "partyfail")
end)
Players.PlayerRemoving:Connect(function(player) party.homeTries[player] = nil end)
-- (A run server) who it's waiting for, from the first arrival's teleport data.
function party.floorOf(v: any)
	local n = tonumber(v)
	return n and math.clamp(math.floor(n), 2, #Shared.FLOORS) or nil
end
function party.arrive(player)
	if not party.isRunServer then return end
	local join = player:GetJoinData()
	local data = type(join) == "table" and join.TeleportData
	if type(data) == "table" and data.enter == 1 and data.watch == true then return party.watcher(player, data.from) end
	if type(data) ~= "table" or data.enter ~= 1 then
		-- (A Studio test standing in for a run server: everyone here is the party.)
		local mode = testSwitch("EnterTestRunServer")
		data = mode and { mode = mode, tier = workspace:GetAttribute("EnterTestTier") or 1, ids = { player.UserId } } or nil
	end
	if data and not party.expected then
		local ids = {}
		for _, id in ipairs(type(data.ids) == "table" and data.ids or {}) do
			if tonumber(id) then ids[tonumber(id)] = true end
		end
		ids[player.UserId] = true
		local tier = math.clamp(math.floor(tonumber(data.tier) or 1), 1, #Shared.DIFFICULTY)
		party.expected = { mode = data.mode == "daily" and "daily" or "normal", tier = tier, ids = ids,
			from = type(data.from) == "string" and data.from or nil, deadline = os.clock() + 25,
			floor = party.floorOf(data.floor) }
		party.code = type(data.code) == "string" and #data.code < 200 and data.code or nil
	elseif data and party.expected and not party.started then
		party.expected.ids[player.UserId] = true -- (a Studio test's second player)
	end
	-- (Arriving after the run began, a slow load, they wait too: party.update sends them down once their save is in.)
	FxRemote:FireClient(player, "partywait")
end
-- (A run server) a party member whose save loaded after the run began: down to the others, set up as the rest
-- were (their own starting gun), or straight home if the run is already over.
party.joined = {} -- player -> true once they've gone down (or home)
function party.lateJoin(player)
	party.joined[player] = true
	if not G.runActive or G.runOver then
		FxRemote:FireClient(player, "partyhome")
		task.delay(4, function() party.sendBack({ player }, party.expected and party.expected.from) end)
		return
	end
	player:SetAttribute("InRun", true)
	G.resetPlayer(player)
	if party.expected and party.expected.floor then party.applySaved(player, tower.floor, tower.tier) end
	stats.started[player] = os.clock()
	player:LoadCharacter() -- (setupCharacter puts them beside the others)
	FxRemote:FireClient(player, "runstart", G.runMode, G.daily and G.daily.twist.name, G.daily and G.daily.twist.desc, tower.tier)
end
-- (A run server) starts the run once the whole party has arrived and loaded, or when the wait is up.
-- After that, anyone in the party who was still loading joins as soon as they're ready (party.lateJoin).
function party.update()
	local want = party.expected
	if not want then return end
	local ready, missing = {}, 0
	for id in pairs(want.ids) do
		local p = Players:GetPlayerByUserId(id)
		local prof = p and profiles[p]
		if p and prof and prof.ready and rootOf(p) then table.insert(ready, p) else missing += 1 end
	end
	if party.started then
		for _, p in ipairs(ready) do
			if not party.joined[p] then party.lateJoin(p) end
		end
	elseif #ready > 0 and (missing == 0 or os.clock() > want.deadline) then
		party.started = true
		for _, p in ipairs(ready) do party.joined[p] = true end
		startRun(want.mode, ready, want.tier, want.floor)
	end
end
-- (A run server) the run is over: everyone back to their lobby (or any lobby, if theirs has gone or filled up). That's
-- everyone on the server, not just the runners: a party member who never made it down isn't left behind.
function party.home()
	task.spawn(party.cast, { id = string.sub(game.JobId, 1, 12), over = true }) -- (off the lobbies' mirrors)
	local group = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if party.watchers[p] == nil then table.insert(group, p) end
		party.joined[p] = true -- (anyone whose save loads from here on goes straight home, see party.lateJoin)
	end
	for _, p in ipairs(group) do FxRemote:FireClient(p, "partyhome") end
	for p in pairs(party.watchers) do FxRemote:FireClient(p, "partyhome") end
	task.delay(4, function()
		party.sendBack(group, party.expected and party.expected.from)
		for p, from in pairs(party.watchers) do party.sendBack({ p }, from or nil) end
	end)
end
-- Players back to a lobby server: from (that server's JobId) if it's still there with room, or any lobby. A teleport
-- can also fail after it's been asked for (their lobby closed while they were away, as an empty one does): then
-- TeleportInitFailed tries any lobby, up to three tries in all (party.homeTries).
party.homeTries = {} -- (a run server) player -> how many times they've been sent home
function party.sendBack(players, from)
	local stay = {}
	for _, p in ipairs(players) do
		if p.Parent then
			table.insert(stay, p)
			party.homeTries[p] = (party.homeTries[p] or 0) + 1
		end
	end
	if #stay == 0 or RunService:IsStudio() then return end
	local ok = false
	if from then
		local options = Instance.new("TeleportOptions")
		options.ServerInstanceId = from
		ok = pcall(function() return party.TS:TeleportAsync(game.PlaceId, stay, options) end)
	end
	if not ok then
		local sent, err = pcall(function() return party.TS:TeleportAsync(game.PlaceId, stay) end)
		if not sent then warn("Enter: couldn't send players back to the lobby: " .. tostring(err)) end
	end
end

-- Watching a run on another server. A lobby hears each run's server code in its summaries (kept here, never sent
-- to screens); WATCH A RUN or the mirror asks for the run the mirror is showing (the WatchFar remote), and the
-- player is sent there with watch = true in their teleport data. A run server takes a watcher as just that: they
-- stand in its lobby while their screen follows the runners (as watching does on any server), and BACK (the
-- WatchLeave remote) or the run's end sends them home to the lobby they came from.
party.watchers = {} -- (a run server) watcher -> the JobId of their lobby (or false)
function party.watcher(player, from)
	party.watchers[player] = type(from) == "string" and from or false
	party.joined[player] = true -- (a runner who left and came back to watch stays a watcher: see party.update)
	player:SetAttribute("Watcher", true)
	if G.runActive and not G.runOver then
		FxRemote:FireClient(player, "watcharrive")
	else
		-- (Came too late: it's over.)
		FxRemote:FireClient(player, "partyhome")
		task.delay(3, function() party.sendBack({ player }, party.watchers[player] or nil) end)
	end
end
remote("WatchFar").OnServerEvent:Connect(function(player, id)
	if party.isRunServer or player:GetAttribute("InRun") or party.sending[player] then return end
	local run = type(id) == "string" and party.remoteRuns[id]
	if not run or not run.code then
		FxRemote:FireClient(player, "watchfail")
		return
	end
	party.sending[player] = "watch"
	FxRemote:FireClient(player, "watchsend")
	task.spawn(function()
		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = run.code
		options:SetTeleportData({ enter = 1, watch = true, from = game.JobId })
		local ok, err = pcall(function() return party.TS:TeleportAsync(game.PlaceId, { player }, options) end)
		if not ok then
			party.sending[player] = nil
			warn("Enter: couldn't send a watcher: " .. tostring(err))
			FxRemote:FireClient(player, "watchfail")
			return
		end
		task.delay(30, function()
			if party.sending[player] == "watch" then party.sending[player] = nil end
		end)
	end)
end)
remote("WatchLeave").OnServerEvent:Connect(function(player)
	if not player:GetAttribute("Watcher") or party.sending[player] then return end
	if RunService:IsStudio() then
		player:SetAttribute("Watcher", nil) -- (Studio can't teleport: a test watcher just stops being one)
		return
	end
	party.sending[player] = true
	party.sendBack({ player }, party.watchers[player] or nil)
	task.delay(30, function() party.sending[player] = nil end)
end)
Players.PlayerRemoving:Connect(function(player)
	if party.continuing == player then party.setContinue(nil) end
	party.watchers[player] = nil
	party.joined[player] = nil
end)
task.spawn(function()
	while party.isRunServer do
		task.wait(0.5)
		party.update()
	end
end)
Players.PlayerAdded:Connect(party.arrive)
for _, p in ipairs(Players:GetPlayers()) do task.spawn(party.arrive, p) end

-- What lobbies show of runs on other servers. Every server is its own copy of the game, so a run server tells the
-- others about its run: who beat today's daily goes into a MemoryStore map for the day (every server reads it every
-- 30 s), and a short summary of the run (names, floor, room, boss, rough positions) goes out on MessagingService
-- every 4 s, which every lobby server keeps in the GState attribute RemoteRuns for the scrying mirror. (Every 4 s
-- keeps a game under Roblox's per-topic message limit however many runs there are.) If either service fails, the
-- lobby just shows less.
party.http = game:GetService("HttpService")
-- (party.remoteRuns, up top: run id -> { data, t, code })
function party.addDailyClear(day, player)
	pcall(function()
		game:GetService("MemoryStoreService"):GetSortedMap("EnterDaily_" .. day):SetAsync(tostring(player.UserId), player.DisplayName, 2 * 86400)
	end)
end
function party.readDailyClears()
	local day = Shared.today()
	local ok, items = pcall(function()
		return game:GetService("MemoryStoreService"):GetSortedMap("EnterDaily_" .. day):GetRangeAsync(Enum.SortDirection.Ascending, 100)
	end)
	if not ok then return end
	if G.dailyClears.day ~= day then G.dailyClears = { day = day, names = {} } end
	for _, item in ipairs(items) do
		if type(item.value) == "string" and not table.find(G.dailyClears.names, item.value) then table.insert(G.dailyClears.names, item.value) end
	end
	party.showDailyClears()
end
-- Today's names for the board: the first dozen, and how many more.
function party.showDailyClears()
	local names = G.dailyClears.names
	local shown = table.concat(names, ", ", 1, math.min(#names, 12))
	if #names > 12 then shown ..= " and " .. (#names - 12) .. " more" end
	gameState:SetAttribute("DailyClearsDay", G.dailyClears.day)
	gameState:SetAttribute("DailyClears", shown)
end
-- (A run server) this run, in a few hundred characters.
function party.summary()
	local names, r, e = {}, {}, {}
	local where
	for _, p in ipairs(runners()) do
		table.insert(names, p.DisplayName)
		local root = rootOf(p)
		if root then
			table.insert(r, { math.floor(root.Position.X + 0.5), math.floor(root.Position.Z + 0.5), p:GetAttribute("Down") and 1 or 0 })
			where = where or Shared.roomAt(root.Position, 4)
		end
	end
	for _, en in ipairs(enemies) do
		if #e >= 24 then break end
		if not en.dead then table.insert(e, { math.floor(en.pos.X + 0.5), math.floor(en.pos.Z + 0.5), en.def.boss and 3 or en.weak and 2 or 1 }) end
	end
	local bossName = gameState:GetAttribute("BossName") or ""
	return { id = string.sub(game.JobId, 1, 12), names = names, floor = tower.floor, room = where and where.name or "",
		boss = bossName, hp = bossName ~= "" and math.floor(100 * (gameState:GetAttribute("BossHP") or 0) / math.max(1, gameState:GetAttribute("BossMax") or 1)) or nil,
		mode = G.runMode, tier = tower.tier, r = r, e = e, code = party.code }
end
function party.cast(data)
	local text = party.http:JSONEncode(data)
	if #text > 950 then -- (MessagingService takes up to 1 kB a message)
		data.e = {}
		text = party.http:JSONEncode(data)
	end
	pcall(function() game:GetService("MessagingService"):PublishAsync("EnterRuns", text) end)
end
-- (A lobby server) runs heard from, freshest first, into RemoteRuns; one not heard from for 10 s has ended.
function party.showRemoteRuns()
	local list = {}
	for id, run in pairs(party.remoteRuns) do
		if os.clock() - run.t > 10 then party.remoteRuns[id] = nil else table.insert(list, run.data) end
	end
	table.sort(list, function(a, b) return tostring(a.id) < tostring(b.id) end)
	gameState:SetAttribute("RemoteRuns", #list > 0 and party.http:JSONEncode(list) or "")
end
if not party.isRunServer then
	task.spawn(function()
		pcall(function()
			game:GetService("MessagingService"):SubscribeAsync("EnterRuns", function(message)
				local ok, data = pcall(function() return party.http:JSONDecode(message.Data) end)
				if not ok or type(data) ~= "table" or type(data.id) ~= "string" then return end
				if data.over then
					party.remoteRuns[data.id] = nil
				else
					-- (The code stays here: screens only hear whether the run can be watched.)
					local code = type(data.code) == "string" and data.code or nil
					data.code, data.watch = nil, code ~= nil
					party.remoteRuns[data.id] = { data = data, t = os.clock(), code = code }
				end
			end)
		end)
	end)
	task.spawn(function()
		while true do
			party.showRemoteRuns()
			task.wait(1)
		end
	end)
	task.spawn(function()
		while true do
			party.readDailyClears()
			task.wait(30)
		end
	end)
else
	task.spawn(function()
		while true do
			task.wait(4)
			if G.runActive and not G.runOver and G.runMode ~= "phantom" then party.cast(party.summary()) end
		end
	end)
end

-- The portals: a countdown runs while someone stands in a circle, then everyone in it goes down together. Someone whose
-- save is still loading isn't counted (their saved run, and its Continue, can't be offered until it's in), so they
-- neither go nor start or hold a countdown for the others.
local portalTimers = {}
-- selene: allow(shadowing)
local function updatePortals(step)
	for _, portal in ipairs(lobby.Portals:GetChildren()) do
		local pad = portal:FindFirstChild("Pad")
		if pad then
			local group = {}
			-- (A lobby server sends groups to servers of their own, so its portals are always open. A run server's
			-- open once its run is over, for anyone who couldn't be sent home: they play again right here.)
			local open = not party.isRunServer or party.started and not G.runActive
			if open and (party.teleports() or not G.runActive or G.runMode == "phantom") then
				for _, p in ipairs(Players:GetPlayers()) do
					local root = rootOf(p)
					if root and not p:GetAttribute("InRun") and not party.sending[p] and not p:GetAttribute("SaveLoading") and #group < Shared.PARTY_SIZE
						and ((root.Position - pad.Position) * flat).Magnitude < Shared.PORTAL_RADIUS then
						table.insert(group, p)
					end
				end
			end
			local t = portalTimers[portal.Name]
			if #group > 0 then
				t = (t or Shared.PORTAL_COUNTDOWN) - step
				if t <= 0 then
					t = nil
					party.go(portal.Name == "Daily" and "daily" or "normal", group)
				end
			else
				t = nil
			end
			portalTimers[portal.Name] = t
			gameState:SetAttribute("Countdown" .. portal.Name, t and math.ceil(t) or 0)
			gameState:SetAttribute("Waiting" .. portal.Name, #group)
		end
	end
end

-- The difficulty picker: a prompt on the normal portal steps through the tiers the person using it has unlocked.
-- The tier shown on the portal is the one the next run there plays at.
function tower.pickTier(player)
	local p = profiles[player]
	if not p then return end
	local t = gameState:GetAttribute("Tier") or 1
	for _ = 1, #Shared.DIFFICULTY do
		t = t % #Shared.DIFFICULTY + 1
		local d = Shared.DIFFICULTY[t]
		if not d.unlock or p.seen[d.unlock] then break end
	end
	gameState:SetAttribute("Tier", t)
	local nextTier = Shared.DIFFICULTY[2]
	if t == 1 and not p.seen[nextTier.unlock] then FxRemote:FireClient(player, "tierlocked", nextTier.name) end
end
gameState:SetAttribute("Tier", 1)
gameState:SetAttribute("RunTier", 1)
do
	local pad = lobby.Portals:FindFirstChild("Normal") and lobby.Portals.Normal:FindFirstChild("Pad")
	if pad then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TierPrompt"
		prompt.ActionText = "Change difficulty"
		prompt.ObjectText = "Difficulty"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad
		prompt.Triggered:Connect(tower.pickTier)
	end
end

-- Saved runs. Arriving on a new floor saves where you are (profile.saved, one per player), so a run can be left and
-- picked up later from the start of that floor. A wipe or beating the top floor ends it. Floor 1 is never saved.
party.inSavedRun = {} -- player -> true if this run is the one their save belongs to
function party.checkpoint(p, floor, tier)
	local prof = profiles[p]
	if not prof or not prof.loaded or G.runMode ~= "normal" then return end
	-- (A save from a newer version this server only carries stays the same way: a new run here replaces it only by
	-- getting as far, so one on a floor this server hasn't got always stays.)
	local old, ours = prof.saved or prof.savedNewer, party.inSavedRun[p]
	if Shared.saveStays(old, ours, floor) then return end
	local new = Shared.cleanCheckpoint(Shared.checkpointFrom(function(name) return p:GetAttribute(name) end, floor, tier))
	if not new then return end
	if old and ours and old.floor == floor then new.hand, new.bought = old.hand, old.bought end -- (continuing: the same landing)
	if old and not ours then FxRemote:FireClient(p, "pickup", "This run is now your saved run", Color3.fromRGB(255, 210, 120)) end
	prof.saved, prof.savedNewer = new, nil
	party.inSavedRun[p] = true
	prof.dirty = true
	syncProfile(p)
	task.spawn(G.saveProfile, p)
end
function party.applySaved(p, floor, tier)
	local prof = profiles[p]
	local s = prof and prof.saved
	if not s or s.floor ~= floor or s.tier ~= tier then return false end
	p:SetAttribute("Cards", s.cards)
	p:SetAttribute("MaxHP", s.maxHp)
	p:SetAttribute("HP", math.max(1, s.hp))
	p:SetAttribute("Blanks", s.blanks)
	p:SetAttribute("PistolDmg", s.pistolDmg)
	p:SetAttribute("FireRate", s.fireRate)
	p:SetAttribute("DmgMult", s.dmgMult)
	for name, v in pairs(s.stats) do p:SetAttribute(name, v) end
	for _, id in ipairs(s.bought or {}) do tower.bought[p.UserId .. ":" .. floor .. ":" .. id] = true end
	p:SetAttribute("Gun", s.gun)
	p:SetAttribute("Belt", s.belt)
	G.setWalk(p)
	party.inSavedRun[p] = true
	return true
end
-- A saved floor's landing offers the same cards every time (or leaving would be a free re-roll) and remembers what you
-- bought at its stall (paid for, so it comes back with you, and it's still one of each).
function party.ownSave(p, floor)
	local prof = profiles[p]
	local s = prof and prof.saved
	if s and s.floor == floor and party.inSavedRun[p] then return s, prof end
	return nil, nil
end
function party.savedHand(p, floor)
	local s = party.ownSave(p, floor)
	return s and s.hand
end
function party.rememberHand(p, floor, hand)
	local s, prof = party.ownSave(p, floor)
	if not s or s.hand then return end
	s.hand = hand
	prof.dirty = true
	task.spawn(G.saveProfile, p)
end
function party.rememberBuy(p, floor, id)
	local s, prof = party.ownSave(p, floor)
	if not s then return end
	s.bought = s.bought or {}
	table.insert(s.bought, id)
	if id == "mend" then
		s.hp = math.min(s.maxHp, s.hp + 2)
	elseif id == "ward" then
		s.blanks += 1
	elseif id == "heart" then
		s.maxHp, s.hp = s.maxHp + 2, s.hp + 2
	end
	prof.dirty = true
	task.spawn(G.saveProfile, p)
end
function party.clearSaved(p)
	local prof = profiles[p]
	if prof and prof.saved and party.inSavedRun[p] then
		prof.saved = nil
		prof.dirty = true
		syncProfile(p)
		task.spawn(G.saveProfile, p)
	end
	party.inSavedRun[p] = nil
end
function party.inFight()
	for _, rs in pairs(rooms) do
		if rs.status == "fighting" then return true end
	end
	return false
end

-- Leave run (the settings panel): back up to the lobby. Between fights you keep every soul; in a fight it costs what a
-- wipe would. The others carry on (checkRooms ends the run when nobody's left).
remote("LeaveRun").OnServerEvent:Connect(function(player)
	if not player:GetAttribute("InRun") or not G.runActive or G.runOver or G.runMode == "phantom" then return end
	local prof = profiles[player]
	local lost = party.inFight() and math.floor((runSouls[player] or 0) / 2) or 0
	if prof then
		prof.souls = math.max(0, prof.souls - lost)
		prof.dirty = true
		syncProfile(player)
		task.spawn(G.saveProfile, player)
	end
	stats.started[player], runSouls[player] = nil, nil
	player:SetAttribute("InRun", false)
	G.resetPlayer(player, Shared.LOBBY_SPOT * CFrame.new(math.random(-4, 4), 0, math.random(-3, 3)))
	if G.runMode == "daily" then -- (the daily's own gun and twist stay in the daily)
		local start = prof and prof.start or "pistol"
		player:SetAttribute("Gun", start)
		player:SetAttribute("Belt", start)
		player:SetAttribute("DmgMult", 1)
	end
	FxRemote:FireClient(player, "lobby")
	local saved = prof and (prof.saved or prof.savedNewer)
	FxRemote:FireClient(player, "leftrun", lost, saved and party.inSavedRun[player] and saved.floor or 0, saved and saved.floor or 0)
	if party.isRunServer then
		FxRemote:FireClient(player, "partyhome")
		task.delay(3, function() party.sendBack({ player }, party.expected and party.expected.from) end)
	end
end)

-- The Continue prompt on the normal portal: whoever has a saved run can take the next group there to it (only their own
-- screen shows the prompt). Pressing it again goes back to a new run. One at a time: nobody can take it from someone
-- who's already chosen to, or the first player would be carried off to the second one's floor without their build.
function party.setContinue(player)
	party.continuing = player
	local saved = player and profiles[player] and profiles[player].saved
	gameState:SetAttribute("ContinueFloor", saved and saved.floor or 0)
	gameState:SetAttribute("ContinueName", saved and player.DisplayName or "")
end
party.setContinue(nil)
do
	local pad = lobby.Portals:FindFirstChild("Normal") and lobby.Portals.Normal:FindFirstChild("Pad")
	if pad then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ContinuePrompt"
		prompt.ActionText = "Continue your run"
		prompt.ObjectText = "Saved run"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, 70)
		prompt.Parent = pad
		prompt.Triggered:Connect(function(player)
			local prof = profiles[player]
			if party.continuing == player then
				party.setContinue(nil)
			elseif party.continuing then
				FxRemote:FireClient(player, "pickup", party.continuing.DisplayName .. " is continuing their run. Join them in the circle, or they can cancel it", Color3.fromRGB(255, 200, 120))
			elseif prof and prof.saved then
				party.setContinue(player)
			end
		end)
	end
end

-- Beating the top floor's boss: this tier's trophy (and badge), and the next tier opens up. Told after the victory banner.
function tower.conquer(player)
	local p = profiles[player]
	local d = Shared.DIFFICULTY[tower.tier]
	if not p or p.seen["beat_" .. d.id] then return end
	p.seen["beat_" .. d.id] = true
	p.dirty = true
	syncProfile(player)
	awardBadge(player, d.id)
	local nextTier = Shared.DIFFICULTY[tower.tier + 1]
	task.delay(3.5, function()
		if player.Parent then FxRemote:FireClient(player, "tierwin", d.name, nextTier and nextTier.name) end
	end)
end

-- The dungeon's walls are only 8 studs high, and a dodge off a table can carry someone over one: invisible walls above
-- them (not in Solid, so shots never meet them), and anyone who still gets out to the lobby is put back on their floor.
do
	local caps = Instance.new("Folder")
	caps.Name = "WallCaps"
	for _, wall in ipairs(G.dungeon.Solid:GetDescendants()) do
		if wall:IsA("BasePart") and wall.Name == "Wall" and wall.CanCollide then
			local cap = Instance.new("Part")
			cap.Name = "WallCap"
			cap.Size = Vector3.new(wall.Size.X, 60, wall.Size.Z)
			cap.CFrame = wall.CFrame + Vector3.new(0, wall.Size.Y / 2 + 30, 0)
			cap.Anchored, cap.Transparency, cap.CanTouch, cap.CastShadow = true, 1, false, false
			cap.Parent = caps
		end
	end
	caps.Parent = G.dungeon
end
function party.backInside()
	for _, p in ipairs(runners()) do
		local root = rootOf(p)
		if root and root.Position.Z > Shared.LOBBY_Z and math.abs(root.Position.X) < 200 then
			root.CFrame = Shared.floorStart(tower.floor)
		end
	end
end

-- A fight going on with nobody up inside its room (a player moved out of it by the server, or slipping out as its doors
-- shut) would leave its doors shut for good, and the Hedge Court's is the only way on. After Shared.EMPTY_FIGHT seconds
-- of that it starts over: its enemies go (no souls, no kill), its doors open, and the next player to walk in starts it
-- again from its first wave. (A fight always has someone inside in ordinary play: everyone is pulled in when it starts.)
local function upInside(room)
	for _, p in ipairs(alivePlayers()) do
		local root = rootOf(p)
		if root and Shared.roomAt(root.Position) == room then return true end
	end
	for _, ph in ipairs(phantoms) do
		if not ph.down and Shared.roomAt(ph.pos) == room then return true end
	end
	return false
end
local function restartFight(room)
	for _, e in ipairs(enemies) do
		if not e.dead and e.room == room then
			e.dead = true
			e.model:Destroy()
			if e.def.boss or e.def.mini then
				gameState:SetAttribute("BossName", "")
				gameState:SetAttribute("BossMini", nil)
			end
		end
	end
	local rs = rooms[room.id]
	rs.status, rs.wave, rs.emptySince = "idle", 0, nil
	G.setDoors(room, false)
	fx("doors", false)
end

local function checkRooms()
	if not G.runActive or G.runOver then return end
	if #runners() == 0 and G.runMode ~= "phantom" then
		G.endRun() -- everyone left
		return
	end
	party.backInside()
	tower.update()
	for _, room in ipairs(Shared.ROOMS) do
		local rs = rooms[room.id]
		-- (Not while its enemies are on their way in: their spawn would then find the room idle, or started again.)
		if rs.status == "fighting" and not rs.spawning then
			if upInside(room) then
				rs.emptySince = nil
			elseif not rs.emptySince then
				rs.emptySince = os.clock()
			elseif os.clock() - rs.emptySince >= Shared.EMPTY_FIGHT then
				restartFight(room)
			end
		end
		if rs.status == "idle" and room.floor == tower.floor and not tower.stairs then
			for _, p in ipairs(alivePlayers()) do
				local root = rootOf(p)
				if Shared.roomAt(root.Position, 5) == room then
					startFight(room, root)
					break
				end
			end
			for _, ph in ipairs(phantoms) do
				if rs.status == "idle" and not ph.down and Shared.roomAt(ph.pos, 5) == room then
					startFight(room, ph.root)
				end
			end
		elseif rs.status == "fighting" and room.kind == "fight" and not rs.spawning then
			local left = 0
			for _, e in ipairs(enemies) do
				if not e.dead and e.room == room then left += 1 end
			end
			if left == 0 then
				if rs.wave < #wavesOf(room) then
					nextWave(room)
				else
					clearRoom(room)
				end
			end
		end
	end
	-- The whole phantom crew down: their run is over too.
	if G.runMode == "phantom" and #phantoms > 0 then
		local up = false
		for _, ph in ipairs(phantoms) do
			if not ph.down then up = true end
		end
		if not up then
			G.runOver = true
			fx("runover")
			local myRun = G.runId
			task.delay(6, function()
				if myRun == G.runId then G.endRun() end
			end)
			return
		end
	end
	-- Everyone down: the run is over.
	local players = runners()
	if #players > 0 and #alivePlayers() == 0 then
		local anyDown = false
		for _, p in ipairs(players) do
			if p:GetAttribute("Down") then anyDown = true end
		end
		if anyDown then
			G.runOver = true
			fx("runover")
			-- A wipe costs half the souls picked up this run (beating the top floor keeps them all).
			stats.result = "wipe"
			for _, p in ipairs(players) do
				local lost = math.floor((runSouls[p] or 0) / 2)
				local prof = profiles[p]
				stats.floor(p, "fail", tower.floor)
				stats.souls(p, false, lost, prof and math.max(0, prof.souls - lost), "Wipe")
				if prof and lost > 0 then
					prof.souls = math.max(0, prof.souls - lost)
					prof.dirty = true
					syncProfile(p)
					task.spawn(G.saveProfile, p)
				end
				FxRemote:FireClient(p, "runsouls", (runSouls[p] or 0) - lost, lost)
				party.clearSaved(p) -- (a wipe ends a saved run)
			end
			local myRun = G.runId
			task.delay(6, function()
				if myRun == G.runId then G.endRun() end
			end)
		end
	end
end

-- (For the other parts.)
G.checkRooms, G.portalTimers, G.updatePortals = checkRooms, portalTimers, updatePortals
return true
