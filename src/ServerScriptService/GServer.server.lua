-- Enter: the dungeon run. Rooms lock when you walk in and enemies attack in waves. Weakened enemies can be
-- possessed to use their attack. Enemy bullets are moved and dodged on each player's own screen (GClient),
-- which tells the server when one hits; the server runs everything else, including the players' bullets.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = require(ReplicatedStorage:WaitForChild("GShared"))
-- What the server's parts share (this script and the modules in ServerScriptService.Server; see Server/State).
local G = require(script.Parent:WaitForChild("Server"):WaitForChild("State"))
local dungeon = workspace:WaitForChild("Dungeon")
local doorFolder = dungeon:WaitForChild("Solid"):WaitForChild("Doors")

local remotes = ReplicatedStorage:FindFirstChild("GRemotes") or Instance.new("Folder")
remotes.Name = "GRemotes"
remotes.Parent = ReplicatedStorage
local function remote(name)
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local ShootRemote = remote("Shoot")
local HitRemote = remote("Hit")
local RollRemote = remote("Roll")
local BlankRemote = remote("Blank")
local PossessRemote = remote("Possess")
local BulletRemote = remote("Bullets") -- new bullets for everyone's screens
local GoneRemote = remote("BulletGone") -- an enemy bullet hit someone, so remove it everywhere
local FxRemote = remote("Fx")

local gameState = ReplicatedStorage:FindFirstChild("GState") or Instance.new("Configuration")
gameState.Name = "GState"
gameState.Parent = ReplicatedStorage

local enemyFolder = workspace:FindFirstChild("Enemies") or Instance.new("Folder")
enemyFolder.Name = "Enemies"
enemyFolder:ClearAllChildren()
enemyFolder.Parent = workspace
-- Enemies that just died sit here for a moment so players' screens can play their death.
local dyingFolder = workspace:FindFirstChild("Dying") or Instance.new("Folder")
dyingFolder.Name = "Dying"
dyingFolder:ClearAllChildren()
dyingFolder.Parent = workspace
local lootFolder = workspace:FindFirstChild("Loot") or Instance.new("Folder")
lootFolder.Name = "Loot"
lootFolder:ClearAllChildren()
lootFolder.Parent = workspace

local Y = Shared.BULLET_Y
local flat = Vector3.new(1, 0, 1)
local START_SPOT = CFrame.new(0, 4, 6)
-- The tower (Shared.FLOORS): the floor the run is on, plus the stairs, landing and merchant between floors
-- (see the Tower section).
local tower = { floor = 1, tier = 1 } -- (tier: the run's Shared.DIFFICULTY)
local shop = { passes = {} } -- cosmetics: the Game Passes each player owns, and the rules (see Cosmetics)
local party = { expected = false, remoteRuns = {} } -- runs on servers of their own: sending groups off, and (on a run server) starting theirs (see Runs on their own servers)

local rooms = {} -- room id -> { status = "idle" | "fighting" | "cleared", wave, spawning }
local enemies = {} -- every live enemy
local enemyBullets = {} -- id -> bullet, kept to check the hits players report
local playerBullets = {} -- the players' bullets, moved here to hit enemies
local outgoing = {} -- new enemy bullets to send this frame
local outgoingShots = {} -- players' (and phantoms') new shots to send this frame: { shooter, list }
local unreported = {} -- bullets that went through a player without a hit report yet (see the backup hit check)
-- A hit or roll on the player's screen reaches the server a moment late; bullets that went through them in that
-- moment were really dodged or ignored on their screen, so they don't count as unreported.
local function forgiveRecent(player)
	local now = os.clock()
	for k = #unreported, 1, -1 do
		if unreported[k].player == player and now - unreported[k].at < 0.6 then table.remove(unreported, k) end
	end
end
G.nextBulletId = 0
G.runId = 0 -- goes up each new run, so delayed actions from an old run do nothing
G.runOver = false
local info = {} -- player -> { lastShot, invulnUntil, rollUntil, rollHits, lastBlank }

-- The lobby and runs. Players wait in the graveyard lobby; standing in a portal takes a group down into the
-- dungeon (player attribute InRun). A published game plays each run on a server of its own (see "Runs on their
-- own servers"), so a lobby server's dungeon only ever holds the phantom crew; in Studio, one run at a time here.
local lobby = workspace:WaitForChild("Lobby")
G.runActive = false
G.remix = nil -- this run's room layouts, waves and side-room swap (Shared.remix)
G.runMode = "normal" -- "normal" or "daily"
G.daily = nil -- today's daily (Shared.daily), while a daily run is going
G.dailyClears = { day = 0, names = {} } -- who beat today's daily (on any server: see party.readDailyClears)

-- The phantom crew: while nobody is in a run, three ghost bots play one, so the lobby always has something to
-- watch (the scrying mirror and WATCH A RUN). runMode is "phantom" then, and a group stepping into a portal
-- ends it at once. Most of it is in the Phantoms section further down.
local phantoms = {}
local phantomFolder = workspace:FindFirstChild("Phantoms") or Instance.new("Folder")
phantomFolder.Name = "Phantoms"
phantomFolder:ClearAllChildren()
phantomFolder.Parent = workspace
local function stopPhantoms()
	table.clear(phantoms)
	phantomFolder:ClearAllChildren()
end

-- Is today's daily twist this one (and are we in a daily run)?
local function twistIs(id)
	return G.runMode == "daily" and G.daily ~= nil and G.daily.twist.id == id
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { dungeon.Solid }

-- Helpers ------------------------------------------------------------------------
local function rootOf(player)
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end

-- The players down in the dungeon this run.
local function runners()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("InRun") then table.insert(list, p) end
	end
	return list
end

local function alivePlayers()
	local list = {}
	for _, p in ipairs(runners()) do
		if not p:GetAttribute("Down") and rootOf(p) then table.insert(list, p) end
	end
	return list
end

-- Who gets a run's bullets and effects: the players down there, and anyone watching it from the lobby (their
-- screens say so through the Watch remote). Nobody else needs them, which saves a lot of traffic.
local WatchRemote = remote("Watch")
local watching = {} -- player -> true while they're watching a run
WatchRemote.OnServerEvent:Connect(function(player, on)
	watching[player] = on == true or nil
end)
local function audience()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("InRun") or watching[p] then table.insert(list, p) end
	end
	return list
end
local function toAudience(event, ...)
	for _, p in ipairs(audience()) do event:FireClient(p, ...) end
end

local function fx(...)
	toAudience(FxRemote, ...)
end

-- Test switches: workspace attributes for testing that only ever work in Studio (each is described where used).
local function testSwitch(name)
	return RunService:IsStudio() and workspace:GetAttribute(name) or nil
end

-- Badges. Make each one on the Creator Hub (the game → Engagement → Badges → Create a Badge) and paste its
-- number here. A badge still at 0 is simply skipped.
local BADGES = {
	possess = 2477709368488641, -- "Body Snatcher": possess your first enemy
	keeper = 2841844786659421, -- "Crypt Cleared": beat the Crypt Keeper
	master = 2583874168334632, -- "Untouchable": beat the Keeper without getting hit
	buddy = 4042679031578468, -- "Buddy System": beat the Keeper with a Roblox friend in your run
	streak = 56789648254897, -- "Night Owl": beat the daily 7 days in a row
	collector = 1226372222953346, -- "Hall of Souls": fill the whole Bestiary
	normal = 2717658315279017, -- "Spire Conquered": beat the Eclipse
	hard = 422135488993286, -- "Hard Conquered": beat the Eclipse on Hard
	nightmare = 3894415564082485, -- "Nightmare Conquered": beat the Eclipse on Nightmare
}
local BadgeService = game:GetService("BadgeService")
local function awardBadge(player, key)
	local id = BADGES[key]
	if not id or id == 0 then return end
	task.spawn(function()
		local ok, err = pcall(function()
			if not BadgeService:UserHasBadgeAsync(player.UserId, id) then BadgeService:AwardBadge(player.UserId, id) end
		end)
		if not ok then warn("Enter: couldn't award badge " .. key .. ": " .. tostring(err)) end
	end)
end

-- Analytics (Creator Hub → the game → Analytics → Funnels): where new players drop off (each step counted once
-- per player), and how far each run gets.
local AnalyticsService = game:GetService("AnalyticsService")
local ONBOARDING = { "Joined", "Entered a portal", "First possession", "Cleared a room", "Reached the Keeper", "Beat the Keeper" }
local onboarded = {} -- player -> { [step] = true } logged this session
local function onboardingStep(player, step)
	onboarded[player] = onboarded[player] or {}
	if onboarded[player][step] then return end
	onboarded[player][step] = true
	pcall(function() AnalyticsService:LogOnboardingFunnelStepEvent(player, step, ONBOARDING[step]) end)
end
G.runFunnelId = "" -- a new id for each run
local function runStep(player, step, name)
	pcall(function() AnalyticsService:LogFunnelStepEvent(player, "Run", G.runFunnelId .. player.UserId, step, name) end)
end

-- More for the Creator Hub's Analytics: progression (each floor started, cleared or failed, by difficulty), the
-- souls economy (each run's souls in, a wipe's half out, the daily's reward, and what's bought at the Forge and the
-- merchant), and custom events: how each run ends and how long it took, how long a new player takes to start their
-- first run, and which cards and starting guns get picked. Up to three custom fields go with each (Roblox's
-- CustomField01 to 03). All of it is best effort: a failed call is ignored.
local stats = { joined = {}, started = {}, result = "left" }
function stats.fields(a, b, c)
	local f = {}
	pcall(function()
		local keys = Enum.AnalyticsCustomFieldKeys
		if a ~= nil then f[keys.CustomField01.Name] = tostring(a) end
		if b ~= nil then f[keys.CustomField02.Name] = tostring(b) end
		if c ~= nil then f[keys.CustomField03.Name] = tostring(c) end
	end)
	return f
end
function stats.custom(player, name, value, a, b, c)
	pcall(function() AnalyticsService:LogCustomEvent(player, name, value or 1, stats.fields(a, b, c)) end)
end
-- The run's difficulty and mode, for the fields.
function stats.runFields()
	return Shared.DIFFICULTY[tower.tier] and Shared.DIFFICULTY[tower.tier].id or "normal", G.runMode
end
function stats.floor(player, status, floor)
	local tier, mode = stats.runFields()
	local name = Shared.FLOORS[floor] and Shared.FLOORS[floor].name or ("Floor " .. floor)
	pcall(function()
		local fields = stats.fields(tier, mode)
		if status == "start" then
			AnalyticsService:LogProgressionStartEvent(player, "Spire", floor, name, fields)
		elseif status == "complete" then
			AnalyticsService:LogProgressionCompleteEvent(player, "Spire", floor, name, fields)
		else
			AnalyticsService:LogProgressionFailEvent(player, "Spire", floor, name, fields)
		end
	end)
end
-- Souls in (source) or out (sink); what is a short name for where they came from or went.
function stats.souls(player, source, amount, balance, what, inShop)
	if not amount or amount <= 0 then return end
	pcall(function()
		AnalyticsService:LogEconomyEvent(player, source and Enum.AnalyticsEconomyFlowType.Source or Enum.AnalyticsEconomyFlowType.Sink, "Souls",
			amount, balance or 0, (inShop and Enum.AnalyticsEconomyTransactionType.Shop or Enum.AnalyticsEconomyTransactionType.Gameplay).Name, what)
	end)
end

-- Where a bullet is age seconds after it was fired (curving bullets have a turn rate w).
local function bulletAt(b, age)
	local x, z = Shared.bulletPos(b.x, b.z, b.vx, b.vz, b.w, age)
	return Vector3.new(x, Y, z)
end

-- True if a wall, pillar or door stood in an enemy bullet's way so far. Players' screens stop bullets there,
-- but the server's copies fly on, so this is checked before blaming anyone. (Curving bullets are followed in steps.)
local function bulletBlocked(b, age)
	local steps = (b.w and b.w ~= 0) and 6 or 1
	local from = bulletAt(b, 0)
	for k = 1, steps do
		local to = bulletAt(b, age * k / steps)
		if (to - from).Magnitude > 0.01 and workspace:Raycast(from, to - from, rayParams) then return true end
		from = to
	end
	return false
end

-- Saved progress ----------------------------------------------------------------------------------
-- Each player's souls, unlocked guns and Bestiary entries, kept in a DataStore. If saving isn't available
-- (for example Studio without API access), the game still works and simply doesn't save.
-- Studio tests save to a store of their own, so testing never changes anyone's real progress. The first time a
-- Studio test loads you, it copies your real save in (only reading it), so tests start from where you really are.
local saveStore, liveStore
pcall(function()
	local stores = game:GetService("DataStoreService")
	liveStore = stores:GetDataStore("EnterSave_v1")
	saveStore = RunService:IsStudio() and stores:GetDataStore("EnterSave_v1_studio") or liveStore
end)
G.savesInFlight = 0
-- The session lock: a save holds the id of the server using it (refreshed with every write). A server that finds
-- another one's lock waits for it to be let go, and takes it over once it's stale or after a short wait (Studio
-- takes it at once). A server whose lock was taken stops writing, so two servers can never overwrite each other.
local saveLock = { id = game:GetService("HttpService"):GenerateGUID(false), stale = 150, tries = RunService:IsStudio() and 1 or 6 }

-- Tries a DataStore call a few times (they sometimes fail for a moment), waiting a little longer each time.
local function withRetries(f)
	local ok, result
	for attempt = 1, 3 do
		ok, result = pcall(f)
		if ok then return true, result end
		if attempt < 3 then task.wait(attempt * 2) end
	end
	return false, result
end
local profiles = {} -- player -> { souls, guns = {id = true}, seen = {key = true}, found = {id = true} (higher floors' guns
-- they've come across, now for sale), start (starting gun), loaded, dirty }
local runSouls = {} -- player -> souls picked up this run

local function listOf(set)
	local list = {}
	for id in pairs(set) do table.insert(list, id) end
	table.sort(list)
	return list
end

-- Copies a profile onto the player's attributes so their screen can show it.
local function syncProfile(player)
	local p = profiles[player]
	if not p then return end
	player:SetAttribute("Souls", p.souls)
	player:SetAttribute("Guns", table.concat(listOf(p.guns), ","))
	player:SetAttribute("Collected", table.concat(listOf(p.seen), ","))
	player:SetAttribute("StartGun", p.start or "pistol")
	player:SetAttribute("Found", table.concat(listOf(p.found), ","))
	-- A streak only counts if the last daily was beaten today or yesterday.
	local today = Shared.today()
	player:SetAttribute("DailyStreak", (p.dailyDay or 0) >= today - 1 and (p.streak or 0) or 0)
	player:SetAttribute("DailyDone", p.dailyDay == today)
	if shop.refresh then shop.refresh(player) end
end

-- The player's settings (the ⚙ panel): only these four, in range, are kept, and saved with their progress.
function shop.cleanPrefs(t)
	if type(t) ~= "table" then return nil end
	local function unit(v, default)
		v = tonumber(v)
		return v and v == v and math.clamp(math.floor(v * 10 + 0.5) / 10, 0, 1) or default
	end
	local q = tonumber(t.quality)
	return { music = unit(t.music, 1), sfx = unit(t.sfx, 1), quality = q and q == q and math.clamp(math.floor(q), 0, 3) or 0, calm = t.calm == true }
end
local function loadProfile(player)
	local p = { souls = 0, guns = {}, seen = {}, found = {}, loaded = false, dirty = false }
	for _, id in ipairs(Shared.DEFAULT_GUNS) do p.guns[id] = true end
	profiles[player] = p
	if saveStore then
		local key = "u" .. player.UserId
		-- Read the save and claim its lock in one go (waiting 5 s between tries while another server holds it).
		local ok, data, fresh
		for attempt = 1, saveLock.tries do
			local locked = false
			ok, data = withRetries(function()
				return saveStore:UpdateAsync(key, function(old)
					local lock = type(old) == "table" and type(old.lock) == "table" and old.lock
					locked = lock and lock.id ~= saveLock.id and os.time() - (tonumber(lock.t) or 0) < saveLock.stale and attempt < saveLock.tries or false
					if locked then return nil end
					fresh = type(old) ~= "table"
					old = fresh and {} or old
					old.lock = { id = saveLock.id, t = os.time() }
					return old
				end)
			end)
			if not ok or not locked then break end
			task.wait(5)
		end
		p.lockT = os.time()
		if ok and fresh and saveStore ~= liveStore then
			ok, data = withRetries(function() return liveStore:GetAsync(key) end)
		end
		if ok then
			p.loaded = true
			if type(data) == "table" then
				-- (Souls picked up while the save was loading are added on top, not lost.)
				p.souls += tonumber(data.souls) or 0
				for _, id in ipairs(data.guns or {}) do
					if Shared.ATTACKS[id] and Shared.ATTACKS[id].gun then
						p.guns[id] = true
					elseif Shared.RETIRED_GUNS[id] then
						-- A gun taken out of the game: its souls back (and the next save drops it, so only once).
						p.souls += Shared.RETIRED_GUNS[id]
						p.dirty = true
					end
				end
				for _, id in ipairs(data.seen or {}) do p.seen[id] = true end
				for _, id in ipairs(data.found or {}) do
					if Shared.ATTACKS[id] then p.found[id] = true end
				end
				if type(data.start) == "string" and p.guns[data.start] and Shared.canStartWith(data.start) then p.start = data.start end
				p.dailyDay = tonumber(data.dailyDay) or 0
				p.streak = tonumber(data.streak) or 0
				p.trail = type(data.trail) == "string" and data.trail or nil
				p.possess = type(data.possess) == "string" and data.possess or nil
				p.prefs = shop.cleanPrefs(data.prefs)
			end
		else
			warn("Enter: couldn't load the save for " .. player.Name .. ": " .. tostring(data))
		end
	end
	-- Only a save that loaded properly is ever written back, so a failed load can't wipe progress.
	if p.prefs then player:SetAttribute("Prefs", game:GetService("HttpService"):JSONEncode(p.prefs)) end
	p.ready = true -- (loaded, or given up on: a run server waits for this)
	player:SetAttribute("SaveOff", not p.loaded)
	syncProfile(player)
	-- (Already in the lobby by now: in hand straight away.)
	if p.start and not player:GetAttribute("InRun") and not player:GetAttribute("DevGun") then player:SetAttribute("Gun", p.start) end
	-- Left while it was loading: let the lock go again straight away.
	if player.Parent ~= Players and p.loaded then
		profiles[player] = p
		G.saveProfile(player, true)
		profiles[player] = nil
	end
end

-- Writes a player's save (when something changed, or to keep the lock fresh). final: they're leaving, so the
-- lock is let go. One save at a time for each player: one asked for while another is being written makes that
-- one go round again with the newest numbers, so saves never cross and the last one always lands.
function G.saveProfile(player, final)
	local p = profiles[player]
	if not p or not saveStore or not p.loaded then return end
	if final then p.final = true end
	if p.saving then
		p.again = true
		return
	end
	p.saving = true
	G.savesInFlight += 1
	repeat
		p.again = false
		if p.dirty or p.final or os.time() - (p.lockT or 0) > 50 then
			p.dirty = false
			local release = p.final
			local data = { souls = p.souls, guns = listOf(p.guns), seen = listOf(p.seen), found = listOf(p.found), start = p.start, dailyDay = p.dailyDay or 0, streak = p.streak or 0,
				trail = p.trail, possess = p.possess, prefs = p.prefs }
			local lost = false
			local ok, err = withRetries(function()
				saveStore:UpdateAsync("u" .. player.UserId, function(old)
					lost = type(old) == "table" and type(old.lock) == "table" and old.lock.id ~= saveLock.id
					if lost then return nil end
					data.lock = not release and { id = saveLock.id, t = os.time() } or nil
					return data
				end)
			end)
			if lost then
				-- Another server took this save over: stop writing it here.
				p.loaded = false
				warn("Enter: " .. player.Name .. "'s save was opened on another server; not saving it here any more")
				if player.Parent == Players and not release then
					player:SetAttribute("SaveOff", true)
					player:Kick("Your save was opened on another server. Rejoin to keep playing.")
				end
				break
			elseif ok then
				p.lockT = os.time()
			else
				p.dirty = true
				warn("Enter: save failed for " .. player.Name .. ": " .. tostring(err))
			end
		end
	until not p.again
	p.saving = false
	G.savesInFlight -= 1
end

local function addSouls(player, n)
	local p = profiles[player]
	if not p then return end
	p.souls += n
	p.dirty = true
	runSouls[player] = (runSouls[player] or 0) + n
	player:SetAttribute("Souls", p.souls)
end

-- Adds an entry to a player's Bestiary (the first time only).
local function markSeen(player, key, name)
	local p = profiles[player]
	if not p or p.seen[key] then return end
	p.seen[key] = true
	p.dirty = true
	syncProfile(player)
	FxRemote:FireClient(player, "collected", name)
	for _, id in ipairs(Shared.COLLECTION) do
		if not p.seen[id] then return end
	end
	awardBadge(player, "collector")
end

-- The angle (degrees, 0 = north) from one spot to another, and a direction from an angle.
local function angleTo(from, to)
	local d = to - from
	return math.deg(math.atan2(d.X, -d.Z))
end

-- How close point p comes to the line from a to b, on the ground plane.
local function segDist(p, a, b)
	local ab = (b - a) * flat
	local t = 0
	if ab.Magnitude > 0.001 then
		t = math.clamp(((p - a) * flat):Dot(ab) / ab:Dot(ab), 0, 1)
	end
	return ((a + ab * t - p) * flat).Magnitude
end

-- Looks ----------------------------------------------------------------------------
-- Each look is a list of { shape, size, offset, color, material }. -Z is the front.
local BONE = Color3.fromRGB(235, 230, 205)
local BLACK = Color3.fromRGB(20, 18, 24)
local LOOKS = {
	digger = {
		{ "Block", Vector3.new(2.4, 2.6, 1.6), Vector3.new(0, -0.8, 0), Color3.fromRGB(120, 90, 60), "Fabric" },
		{ "Ball", Vector3.new(2, 2, 2), Vector3.new(0, 1.3, 0), Color3.fromRGB(225, 220, 195), "SmoothPlastic" },
		{ "Block", Vector3.new(0.3, 3.2, 0.3), Vector3.new(1.5, 0, -0.6), Color3.fromRGB(90, 70, 50), "Wood" },
		{ "Ball", Vector3.new(1.1, 1.1, 1.1), Vector3.new(-1.4, -0.2, -0.6), Color3.fromRGB(255, 170, 90), "Neon" },
	},
	banshee = {
		{ "Ball", Vector3.new(2.6, 3, 2.6), Vector3.new(0, 0.4, 0), Color3.fromRGB(190, 225, 255), "Glass" },
		{ "Block", Vector3.new(0.5, 0.5, 0.2), Vector3.new(-0.5, 0.8, -1.2), Color3.fromRGB(30, 40, 70), "Neon" },
		{ "Block", Vector3.new(0.5, 0.5, 0.2), Vector3.new(0.5, 0.8, -1.2), Color3.fromRGB(30, 40, 70), "Neon" },
		{ "Block", Vector3.new(2.2, 1.6, 2.2), Vector3.new(0, -1.4, 0), Color3.fromRGB(170, 210, 245), "Glass" },
	},
	knight = {
		{ "Block", Vector3.new(2.4, 2.8, 1.6), Vector3.new(0, -0.6, 0), Color3.fromRGB(150, 155, 170), "Metal" },
		{ "Block", Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 1.6, 0), Color3.fromRGB(170, 175, 190), "Metal" },
		{ "Block", Vector3.new(2.8, 3, 0.4), Vector3.new(0, -0.3, -1.3), Color3.fromRGB(90, 60, 130), "Metal" },
		{ "Block", Vector3.new(0.3, 4, 0.3), Vector3.new(1.5, 0.4, -0.4), Color3.fromRGB(200, 200, 210), "Metal" },
	},
	bonehead = {
		{ "Ball", Vector3.new(2.6, 2.6, 2.6), Vector3.new(0, 1.2, 0), BONE, "SmoothPlastic" },
		{ "Block", Vector3.new(2.2, 2.4, 1.4), Vector3.new(0, -1.2, 0), Color3.fromRGB(210, 205, 180), "SmoothPlastic" },
		{ "Block", Vector3.new(0.55, 0.55, 0.2), Vector3.new(-0.55, 1.4, -1.25), BLACK, "SmoothPlastic" },
		{ "Block", Vector3.new(0.55, 0.55, 0.2), Vector3.new(0.55, 1.4, -1.25), BLACK, "SmoothPlastic" },
		{ "Block", Vector3.new(0.5, 0.6, 1.8), Vector3.new(1.3, -0.6, -1), Color3.fromRGB(45, 45, 55), "Metal" },
	},
	wick = {
		{ "Block", Vector3.new(2.2, 3.6, 2.2), Vector3.new(0, -0.4, 0), Color3.fromRGB(240, 232, 205), "SmoothPlastic" },
		{ "Ball", Vector3.new(1.4, 1.4, 1.4), Vector3.new(0, 2, 0), Color3.fromRGB(255, 150, 50), "Neon" },
		{ "Block", Vector3.new(0.45, 0.6, 0.2), Vector3.new(-0.45, 0.5, -1.15), BLACK, "SmoothPlastic" },
		{ "Block", Vector3.new(0.45, 0.6, 0.2), Vector3.new(0.45, 0.5, -1.15), BLACK, "SmoothPlastic" },
		{ "Block", Vector3.new(0.6, 1, 0.5), Vector3.new(0.7, 1.1, -0.9), Color3.fromRGB(230, 220, 190), "SmoothPlastic" },
	},
	brute = {
		{ "Block", Vector3.new(4.4, 3.6, 3.2), Vector3.new(0, -0.2, 0), Color3.fromRGB(100, 128, 92), "Slate" },
		{ "Ball", Vector3.new(2.4, 2.4, 2.4), Vector3.new(0, 2, -0.4), Color3.fromRGB(120, 150, 105), "SmoothPlastic" },
		{ "Block", Vector3.new(0.5, 0.4, 0.2), Vector3.new(-0.5, 2.2, -1.55), Color3.fromRGB(255, 60, 60), "Neon" },
		{ "Block", Vector3.new(0.5, 0.4, 0.2), Vector3.new(0.5, 2.2, -1.55), Color3.fromRGB(255, 60, 60), "Neon" },
		{ "Block", Vector3.new(1.4, 3.2, 1.4), Vector3.new(-2.9, -0.4, -0.4), Color3.fromRGB(95, 120, 88), "Slate" },
		{ "Block", Vector3.new(1.4, 3.2, 1.4), Vector3.new(2.9, -0.4, -0.4), Color3.fromRGB(95, 120, 88), "Slate" },
	},
	keeper = {
		{ "Block", Vector3.new(7, 7, 5), Vector3.new(0, -0.5, 0), Color3.fromRGB(48, 36, 66), "Fabric" },
		{ "Block", Vector3.new(5, 2, 4.5), Vector3.new(0, 3.6, 0.2), Color3.fromRGB(40, 30, 56), "Fabric" },
		{ "Ball", Vector3.new(3.4, 3.4, 3.4), Vector3.new(0, 3.2, -1.2), BONE, "SmoothPlastic" },
		{ "Block", Vector3.new(0.8, 0.6, 0.2), Vector3.new(-0.7, 3.4, -2.85), Color3.fromRGB(120, 255, 150), "Neon" },
		{ "Block", Vector3.new(0.8, 0.6, 0.2), Vector3.new(0.7, 3.4, -2.85), Color3.fromRGB(120, 255, 150), "Neon" },
		{ "Block", Vector3.new(0.5, 9, 0.5), Vector3.new(4.4, 0.5, -1), Color3.fromRGB(70, 50, 35), "Wood" },
		{ "Block", Vector3.new(4, 0.4, 1), Vector3.new(3.2, 4.8, -1.2), Color3.fromRGB(180, 190, 200), "Metal" },
	},
}

-- Finished models (AI-generated meshes) live in ServerStorage.EnemyModels, one per kind, each with an
-- invisible "Core" part as its middle. Without one, the enemy is built from the block LOOKS above.
local finishedModels = game:GetService("ServerStorage"):FindFirstChild("EnemyModels")

local function addGlow(kind, core)
	if kind == "wick" or kind == "keeper" then
		local light = Instance.new("PointLight")
		light.Color = Shared.ENEMIES[kind].color
		light.Range = kind == "keeper" and 22 or 12
		light.Brightness = 1.5
		light.Parent = core
	end
end

-- Builds a look as a model at cf, with an invisible "Core" part as its middle.
local function makeLook(kind, cf)
	local template = finishedModels and finishedModels:FindFirstChild(kind)
	if template then
		local model = template:Clone()
		model:PivotTo(cf)
		addGlow(kind, model.Core)
		return model
	end
	local model = Instance.new("Model")
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Size = Vector3.one
	core.Transparency = 1
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CFrame = cf
	core.Parent = model
	model.PrimaryPart = core
	for _, l in ipairs(LOOKS[kind]) do
		local p = Instance.new("Part")
		p.Shape = Enum.PartType[l[1]]
		p.Size = l[2]
		p.CFrame = cf * CFrame.new(l[3])
		p.Color = l[4]
		p.Material = Enum.Material[l[5]]
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
	end
	addGlow(kind, core)
	return model
end

-- Players' looks: "normal", "ghost" (down) or "hidden" (inside a body).
local function rememberLook(character)
	for _, d in ipairs(character:GetDescendants()) do
		if (d:IsA("BasePart") or d:IsA("Decal")) and d:GetAttribute("BaseT") == nil then
			d:SetAttribute("BaseT", d.Transparency)
		end
	end
end
local function setLook(player, mode)
	local character = player.Character
	if not character then return end
	for _, d in ipairs(character:GetDescendants()) do
		local base = d:GetAttribute("BaseT")
		if base then
			d.Transparency = mode == "hidden" and 1 or mode == "ghost" and math.max(base, 0.65) or base
		end
	end
end

-- Enemies ---------------------------------------------------------------------------
local function updateBar(e)
	local bar = e.model:FindFirstChild("Bar", true)
	if bar then
		bar.Fill.Size = UDim2.new(math.clamp(e.hp / e.max, 0, 1), 0, 1, 0)
	end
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
		-- Sized in studs (not pixels) so it shrinks with the world on small phone screens.
		gui.Size = UDim2.new(2.1 + def.radius * 1.35, 0, 0.55, 0)
		gui.StudsOffset = Vector3.new(0, def.radius + 2.6, 0)
		gui.LightInfluence = 0 -- (AlwaysOnTop bars didn't show up with this camera)
		gui.Parent = model.Core
		local back = Instance.new("Frame")
		back.Size = UDim2.new(1, 0, 1, 0)
		back.BackgroundColor3 = Color3.fromRGB(30, 25, 35)
		back.BorderSizePixel = 0
		back.Parent = gui
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.fromRGB(10, 8, 14)
		edge.Thickness = 1
		edge.Parent = back
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.new(1, 0, 1, 0)
		fill.BackgroundColor3 = Color3.fromRGB(230, 70, 90)
		fill.BorderSizePixel = 0
		fill.Parent = gui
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
	}
	e.max = e.hp
	e.animated = model:FindFirstChild("Anim", true) ~= nil -- a rigged model: move only its Core
	-- Now and then a rare golden one: tougher, sparkly, worth more souls, and a Bestiary entry of its own.
	if golden == nil then
		-- (test switch: the workspace attribute EnterTestGolden makes every enemy golden)
		golden = not def.boss and (math.random() < (twistIs("golden") and 0.25 or Shared.GOLDEN_CHANCE) or testSwitch("EnterTestGolden") == true)
	end
	if golden then
		e.golden = true
		e.hp *= 1.5
		e.max = e.hp
		model.Name = "Golden " .. def.name
		model:SetAttribute("Golden", true)
		addGoldGlow(model)
	end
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

-- Fires an enemy bullet. w (radians a second) makes it curve.
local function enemyShot(x, z, angle, speed, w)
	if twistIs("storm") then speed *= 1.3 end
	speed *= Shared.DIFFICULTY[tower.tier].speed
	G.nextBulletId += 1
	local a = math.rad(angle)
	local b = { id = G.nextBulletId, x = x, z = z, vx = math.sin(a) * speed, vz = -math.cos(a) * speed, w = w, t0 = workspace:GetServerTimeNow() }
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

local function damageEnemy(e, amount)
	if e.dead or G.runOver then return end -- (nothing more to hurt once the run is lost or won)
	if e.stone then
		-- A Gargoyle sitting as stone: everything bounces off.
		if os.clock() - (e.lastBlockFx or 0) > 0.12 then
			e.lastBlockFx = os.clock()
			fx("block", e.pos)
		end
		return
	end
	e.hp -= amount
	-- While a new player is learning, a dazed weak enemy can't be shot dead by accident.
	if e.learning and os.clock() < e.dazedUntil then e.hp = math.max(e.hp, 1) end
	-- (At most one hit flash per enemy every 0.08 s: fast guns would otherwise flood every screen with them.)
	if os.clock() - (e.lastHitFx or 0) > 0.08 then
		e.lastHitFx = os.clock()
		fx("ehit", e.model)
	end
	updateBar(e)
	if e.hp <= 0 then
		G.killEnemy(e, false)
		return
	end
	if not e.def.boss and not e.weak and e.hp <= e.max * (twistIs("party") and 0.6 or Shared.WEAK_AT) then
		e.weak = true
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
		if not e.hitList[p] and ((root.Position - e.pos) * flat).Magnitude < e.radius + 1.2 then
			e.hitList[p] = true
			G.hurtPlayer(p, 1)
		end
	end
end

-- A bomb lobbed from one spot to another. Every screen draws the arc and a warning circle where it will land.
-- When it lands, an enemy's bomb bursts into a ring of bullets; a player's bomb hurts enemies in the blast.
local function lobBomb(from, to, flight, byEnemy, damage, blast)
	fx("bomb", from, to, flight, byEnemy, blast)
	local myRun = G.runId
	task.delay(flight, function()
		if myRun ~= G.runId then return end
		fx("blast", to, byEnemy, blast)
		G.blastProps(to, blast or 3.5, 10) -- (an enemy's bomb has no blast size; screens draw it at 3.5)
		if byEnemy then
			local spin = math.random() * 45
			for i = 0, 7 do
				enemyShot(to.X, to.Z, spin + i * 45, 15)
			end
		else
			for _, e in ipairs(enemies) do
				if not e.dead and ((e.pos - to) * flat).Magnitude < blast + e.radius then
					damageEnemy(e, damage)
				end
			end
		end
	end)
end

local function updateEnemy(e, dt, now)
	local fire = dt * Shared.DIFFICULTY[tower.tier].fire
	local target, dist = nearestPlayer(e)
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
				G.blastProps(e.pos, 8, 20)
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

-- Hearts and the chest ---------------------------------------------------------------
-- Soul orbs: dropped by dead enemies, they float to the nearest player and are saved straight away.
local soulFolder = workspace:FindFirstChild("Souls") or Instance.new("Folder")
soulFolder.Name = "Souls"
soulFolder:ClearAllChildren()
soulFolder.Parent = workspace
local souls = {} -- { part, born }

local function dropSouls(pos, n)
	n = math.floor(n * Shared.DIFFICULTY[tower.tier].souls + math.random()) -- (harder tiers drop more)
	for _ = 1, n do
		local orb = Instance.new("Part")
		orb.Name = "Soul"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * 0.9
		orb.Position = Vector3.new(pos.X + math.random(-20, 20) / 10, 1.4, pos.Z + math.random(-20, 20) / 10)
		orb.Color = Color3.fromRGB(120, 255, 220)
		orb.Material = Enum.Material.Neon
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.CanTouch = false
		orb.CastShadow = false
		orb.Parent = soulFolder
		table.insert(souls, { part = orb, born = os.clock() })
	end
end

local function dropHeart(pos)
	if twistIs("blanks") then return end
	local heart = Instance.new("Part")
	heart.Name = "Heart"
	heart.Shape = Enum.PartType.Ball
	heart.Size = Vector3.one * 1.8
	heart.Position = Vector3.new(pos.X, 1.4, pos.Z)
	heart.Anchored = true
	heart.CanCollide = false
	heart.Color = Color3.fromRGB(255, 60, 90)
	heart.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = heart.Color
	light.Range = 8
	light.Parent = heart
	local taken = false
	heart.Touched:Connect(function(hit)
		local p = Players:GetPlayerFromCharacter(hit.Parent)
		if taken or not p or not p:GetAttribute("InRun") or p:GetAttribute("Down") then return end
		local hp, max = p:GetAttribute("HP"), p:GetAttribute("MaxHP")
		if hp >= max then return end
		taken = true
		p:SetAttribute("HP", math.min(max, hp + 2))
		FxRemote:FireClient(p, "pickup", "+1 heart")
		heart:Destroy()
	end)
	heart.Parent = lootFolder
end

local function buildChest(floor)
	-- The chest and the Armory's gun swap side rooms in some runs. (One of each on every floor.)
	local room = Shared.floorRoom(floor, G.remix and G.remix.swap and "armory" or "reliquary")
	local model = Instance.new("Model")
	model.Name = "Chest"
	local function piece(name, size, pos, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Position = pos
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.Parent = model
		return p
	end
	local base = piece("Base", Vector3.new(4, 2.4, 3), Vector3.new(room.x, 1.2, room.z), Color3.fromRGB(110, 70, 40), Enum.Material.Wood)
	piece("Trim", Vector3.new(4.2, 0.4, 3.2), Vector3.new(room.x, 2.2, room.z), Color3.fromRGB(230, 180, 60), Enum.Material.Metal)
	local lid = piece("Lid", Vector3.new(4, 0.9, 3), Vector3.new(room.x, 2.85, room.z), Color3.fromRGB(125, 80, 45), Enum.Material.Wood)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 210, 120)
	light.Range = 14
	light.Parent = base
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open"
	prompt.ObjectText = "Chest"
	prompt.KeyboardKeyCode = Enum.KeyCode.F -- E is for possessing
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	prompt.Triggered:Connect(function(p)
		if not p:GetAttribute("InRun") or p:GetAttribute("Down") or not prompt.Enabled then return end
		prompt.Enabled = false
		TweenService:Create(lid, TweenInfo.new(0.4, Enum.EasingStyle.Back), { CFrame = lid.CFrame * CFrame.new(0, 0.6, 1.4) * CFrame.Angles(math.rad(70), 0, 0) }):Play()
		-- Sometimes a gun you can't buy (found = true) that you haven't found yet: yours for good, and in hand now.
		local prof = profiles[p]
		-- Up in the tower, the chest often holds one of that floor's own guns (one you haven't found yet, if any).
		local floorGuns, fresh = {}, {}
		for id, a in pairs(Shared.ATTACKS) do
			if a.floor == room.floor and not a.form then
				table.insert(floorGuns, id)
				if not (prof and prof.found[id]) then table.insert(fresh, id) end
			end
		end
		if #floorGuns > 0 and math.random() < 0.5 then
			local list = #fresh > 0 and fresh or floorGuns
			local id = list[math.random(#list)]
			local attack = Shared.ATTACKS[id]
			p:SetAttribute("Gun", id)
			tower.discover(p, id)
			fx("loot", p.DisplayName, "the " .. attack.name, string.lower(attack.desc))
			fx("gunflourish", p.UserId)
			FxRemote:FireClient(p, "newgun", attack.name, attack.desc)
			return
		end
		if prof and math.random() < Shared.FOUND_GUN_CHANCE then
			local unfound = {}
			for id, a in pairs(Shared.ATTACKS) do
				if a.found and not prof.guns[id] then table.insert(unfound, id) end
			end
			if #unfound > 0 then
				local id = unfound[math.random(#unfound)]
				local attack = Shared.ATTACKS[id]
				prof.guns[id] = true
				prof.dirty = true
				syncProfile(p)
				task.spawn(G.saveProfile, p)
				p:SetAttribute("Gun", id)
				fx("loot", p.DisplayName, "the " .. attack.name, "a gun found only in the crypt")
				fx("gunflourish", p.UserId)
				FxRemote:FireClient(p, "unlocked", attack.name, attack.desc)
				return
			end
		end
		local loot = Shared.CHEST_LOOT[math.random(#Shared.CHEST_LOOT)]
		if loot.id == "heart" then
			p:SetAttribute("MaxHP", p:GetAttribute("MaxHP") + 2)
			p:SetAttribute("HP", p:GetAttribute("HP") + 2)
		elseif loot.id == "blank" then
			p:SetAttribute("Blanks", p:GetAttribute("Blanks") + 1)
		elseif loot.id == "hot" then
			p:SetAttribute("PistolDmg", p:GetAttribute("PistolDmg") + 1)
		else
			p:SetAttribute("FireRate", p:GetAttribute("FireRate") * 0.7)
		end
		fx("loot", p.DisplayName, loot.name, loot.text)
	end)
	model.Parent = lootFolder
end

-- What each gun looks like: { name, shape, size, offset, color, material }. The first piece is the middle.
local GUN_LOOKS = {
	pistol = {
		{ "Body", "Block", Vector3.new(0.4, 0.55, 1.5), Vector3.new(0, 0, -0.1), Color3.fromRGB(48, 46, 58), "Metal" },
		{ "Barrel", "Block", Vector3.new(0.26, 0.26, 0.5), Vector3.new(0, 0.08, -1.05), Color3.fromRGB(250, 200, 110), "Neon" },
		{ "Grip", "Block", Vector3.new(0.36, 0.9, 0.45), Vector3.new(0, -0.6, 0.4), Color3.fromRGB(90, 60, 44), "Wood" },
	},
	repeater = {
		{ "Body", "Block", Vector3.new(0.7, 0.9, 3.2), Vector3.new(0, 0, 0), Color3.fromRGB(40, 70, 55), "Metal" },
		{ "Barrel", "Block", Vector3.new(0.4, 0.4, 1.4), Vector3.new(0, 0.1, -2.2), Color3.fromRGB(120, 255, 170), "Neon" },
		{ "Drum", "Ball", Vector3.one * 1.2, Vector3.new(0, 0.6, 0.6), Color3.fromRGB(120, 255, 170), "Neon" },
		{ "Grip", "Block", Vector3.new(0.5, 1.2, 0.6), Vector3.new(0, -0.9, 1), Color3.fromRGB(30, 34, 36), "Metal" },
	},
	buster = {
		{ "Body", "Block", Vector3.new(1.1, 0.9, 2.6), Vector3.new(0, 0, 0.2), Color3.fromRGB(100, 66, 42), "Wood" },
		{ "BarrelL", "Block", Vector3.new(0.42, 0.42, 2.4), Vector3.new(-0.24, 0.15, -2.2), Color3.fromRGB(70, 72, 80), "Metal" },
		{ "BarrelR", "Block", Vector3.new(0.42, 0.42, 2.4), Vector3.new(0.24, 0.15, -2.2), Color3.fromRGB(70, 72, 80), "Metal" },
		{ "Band", "Block", Vector3.new(1.2, 0.3, 0.3), Vector3.new(0, 0.15, -1.4), Color3.fromRGB(240, 230, 200), "Neon" },
		{ "Grip", "Block", Vector3.new(0.5, 1.3, 0.7), Vector3.new(0, -0.9, 1.3), Color3.fromRGB(230, 222, 196), "SmoothPlastic" },
	},
	lance = {
		{ "Body", "Block", Vector3.new(0.5, 0.6, 4.4), Vector3.new(0, 0, 0), Color3.fromRGB(60, 40, 90), "Metal" },
		{ "Tip", "Ball", Vector3.one * 0.9, Vector3.new(0, 0, -2.6), Color3.fromRGB(200, 140, 255), "Neon" },
		{ "Ring", "Block", Vector3.new(0.8, 0.8, 0.25), Vector3.new(0, 0, -1.6), Color3.fromRGB(200, 140, 255), "Neon" },
		{ "Fin", "Block", Vector3.new(1.6, 0.15, 0.8), Vector3.new(0, 0, 1.2), Color3.fromRGB(90, 60, 130), "Metal" },
		{ "Grip", "Block", Vector3.new(0.45, 1.1, 0.6), Vector3.new(0, -0.8, 0.8), Color3.fromRGB(30, 28, 36), "Metal" },
	},
	-- A little coffin with a nail-gun muzzle.
	nailer = {
		{ "Body", "Block", Vector3.new(0.8, 0.7, 2.4), Vector3.new(0, 0, 0), Color3.fromRGB(70, 45, 35), "Wood" },
		{ "Lid", "Block", Vector3.new(0.9, 0.2, 2.0), Vector3.new(0, 0.45, 0.1), Color3.fromRGB(100, 66, 46), "Wood" },
		{ "Cross", "Block", Vector3.new(0.5, 0.1, 0.16), Vector3.new(0, 0.6, -0.1), Color3.fromRGB(215, 205, 175), "Metal" },
		{ "Barrel", "Block", Vector3.new(0.3, 0.3, 1.0), Vector3.new(0, 0.05, -1.6), Color3.fromRGB(190, 190, 205), "Metal" },
		{ "Muzzle", "Block", Vector3.new(0.22, 0.22, 0.3), Vector3.new(0, 0.05, -2.2), Color3.fromRGB(230, 230, 245), "Neon" },
		{ "Grip", "Block", Vector3.new(0.45, 1.1, 0.55), Vector3.new(0, -0.8, 0.7), Color3.fromRGB(40, 30, 26), "Wood" },
	},
	-- A lantern with a wisp inside.
	seeker = {
		{ "Body", "Block", Vector3.new(0.6, 0.6, 2.4), Vector3.new(0, 0, 0), Color3.fromRGB(45, 55, 75), "Metal" },
		{ "Lantern", "Ball", Vector3.one * 1.1, Vector3.new(0, 0.15, -1.5), Color3.fromRGB(150, 230, 255), "Neon" },
		{ "Band", "Block", Vector3.new(1.25, 0.16, 0.16), Vector3.new(0, 0.15, -1.5), Color3.fromRGB(30, 30, 40), "Metal" },
		{ "Cap", "Block", Vector3.new(0.55, 0.3, 0.55), Vector3.new(0, 0.8, -1.5), Color3.fromRGB(30, 30, 40), "Metal" },
		{ "Grip", "Block", Vector3.new(0.45, 1.1, 0.55), Vector3.new(0, -0.8, 0.8), Color3.fromRGB(35, 35, 45), "Metal" },
	},
	-- An L-shaped bone with knobbly ends.
	boomerang = {
		{ "Body", "Block", Vector3.new(0.6, 0.4, 0.6), Vector3.new(0, 0, 0), Color3.fromRGB(240, 232, 205), "SmoothPlastic" },
		{ "ArmA", "Block", Vector3.new(0.4, 0.35, 2.2), Vector3.new(0, 0, -1.3), Color3.fromRGB(235, 226, 198), "SmoothPlastic" },
		{ "KnobA", "Ball", Vector3.one * 0.7, Vector3.new(0, 0, -2.45), Color3.fromRGB(245, 238, 215), "SmoothPlastic" },
		{ "ArmB", "Block", Vector3.new(1.9, 0.35, 0.4), Vector3.new(1.15, 0, 0), Color3.fromRGB(235, 226, 198), "SmoothPlastic" },
		{ "KnobB", "Ball", Vector3.one * 0.7, Vector3.new(2.15, 0, 0), Color3.fromRGB(245, 238, 215), "SmoothPlastic" },
		{ "Grip", "Block", Vector3.new(0.45, 0.8, 0.45), Vector3.new(0, -0.5, 0.1), Color3.fromRGB(140, 100, 70), "Fabric" },
	},
	-- Glowing coils and a soul core.
	charger = {
		{ "Body", "Block", Vector3.new(0.8, 0.9, 3.0), Vector3.new(0, 0, 0), Color3.fromRGB(35, 60, 65), "Metal" },
		{ "Coil1", "Block", Vector3.new(1.05, 1.05, 0.25), Vector3.new(0, 0, -0.6), Color3.fromRGB(120, 255, 220), "Neon" },
		{ "Coil2", "Block", Vector3.new(1.05, 1.05, 0.25), Vector3.new(0, 0, -1.2), Color3.fromRGB(120, 255, 220), "Neon" },
		{ "Barrel", "Block", Vector3.new(0.45, 0.45, 1.0), Vector3.new(0, 0, -2.0), Color3.fromRGB(60, 90, 95), "Metal" },
		{ "Core", "Ball", Vector3.one * 0.8, Vector3.new(0, 0.7, 0.6), Color3.fromRGB(120, 255, 220), "Neon" },
		{ "Grip", "Block", Vector3.new(0.5, 1.2, 0.6), Vector3.new(0, -0.9, 0.9), Color3.fromRGB(25, 30, 32), "Metal" },
	},
}

-- The guns' real looks: AI-made meshes in ReplicatedStorage.GunModels, one MeshPart per gun id, barrel along -Z.
-- Each has attributes Length (its longest side in studs when held), Grip (where the hand goes, as a share of its
-- size from the middle) and Rot (degrees, to straighten a mesh that came out tilted or turned). A gun without one is
-- built from the blocks in GUN_LOOKS instead.
local gunModels = ReplicatedStorage:WaitForChild("GunModels")
-- A copy of a gun's mesh, scale times its held size, and the turn that straightens it.
local function gunMesh(gunId, scale)
	local src = gunModels:FindFirstChild(gunId)
	if not src then return nil end
	local p = src:Clone()
	p.Name = "Body"
	p.Anchored = false -- (the stored ones are anchored; a held one must move with the hand)
	p.Size = src.Size * ((src:GetAttribute("Length") or 2) / math.max(src.Size.X, src.Size.Y, src.Size.Z)) * scale
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	local r = src:GetAttribute("Rot") or Vector3.zero
	return p, CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
end

-- Builds a floating gun model named "GunPickup" at cf (players' screens spin and bob it).
local function gunLook(gunId, cf)
	local gun = Instance.new("Model")
	gun.Name = "GunPickup"
	local mesh, fix = gunMesh(gunId, 2)
	if mesh then
		mesh.CFrame = cf * fix
		mesh.PivotOffset = fix:Inverse() -- (so spinning it on players' screens keeps it straight)
		mesh.Anchored = true
		mesh.Parent = gun
		gun.PrimaryPart = mesh
		gun:SetAttribute("Base", cf.Position)
		return gun
	end
	for i, l in ipairs(GUN_LOOKS[gunId] or GUN_LOOKS.repeater) do
		local p = Instance.new("Part")
		p.Name = l[1]
		p.Shape = Enum.PartType[l[2]]
		p.Size = l[3]
		p.CFrame = cf * CFrame.new(l[4])
		p.Color = l[5]
		p.Material = Enum.Material[l[6]]
		p.Anchored = true
		p.CanCollide = false
		p.Parent = gun
		if i == 1 then gun.PrimaryPart = p end
	end
	gun:SetAttribute("Base", cf.Position)
	-- (No PointLight: the neon parts glow on their own, and too many lights make Roblox drop the room lights.)
	return gun
end

-- How big each gun is in your hand (the looks above are pickup-sized).
local HELD_SCALE = { pistol = 1, repeater = 0.55, buster = 0.55, lance = 0.5, nailer = 0.6, seeker = 0.6, boomerang = 0.55, charger = 0.55 }

-- Puts the player's current gun in their right hand (rebuilt whenever the Gun attribute changes).
-- The grip sits on the hand's RightGripAttachment, barrel pointing where the fingers point.
local function holdGun(player)
	local character = player.Character
	if not character then return end
	local old = character:FindFirstChild("HeldGun")
	if old then old:Destroy() end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local grip = hand and hand:FindFirstChild("RightGripAttachment")
	if not grip then return end
	local _, id = Shared.gunAttack(player) -- (the Two-Faced Revolver's wailing face has its own model)
	local model = Instance.new("Model")
	model.Name = "HeldGun"
	local mesh, fix = gunMesh(id, 1)
	if mesh then
		mesh.Massless = true
		local weld = Instance.new("Weld")
		weld.Part0 = hand
		weld.Part1 = mesh
		-- (Grip is in the mesh's own axes, so it's applied after the straightening turn.)
		weld.C0 = grip.CFrame * CFrame.Angles(math.rad(-20), 0, 0) * fix * CFrame.new(-(gunModels[id]:GetAttribute("Grip") or Vector3.new(0, -0.3, 0.25)) * mesh.Size)
		weld:SetAttribute("BaseC0", weld.C0) -- (players' screens bend the weld for kicks and twirls, then put it back to this)
		weld.Parent = mesh
		mesh.Parent = model
	end
	local look = GUN_LOOKS[id] or GUN_LOOKS.pistol
	local s = HELD_SCALE[id] or 0.55
	local gripOffset = look[#look][4] -- the last piece is always the grip
	for _, l in ipairs(mesh and {} or look) do
		local p = Instance.new("Part")
		p.Name = l[1]
		p.Shape = Enum.PartType[l[2]]
		p.Size = l[3] * s
		p.Color = l[5]
		p.Material = Enum.Material[l[6]]
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		local weld = Instance.new("Weld")
		weld.Part0 = hand
		weld.Part1 = p
		weld.C0 = grip.CFrame * CFrame.Angles(math.rad(-20), 0, 0) * CFrame.new((l[4] - gripOffset) * s) -- tipped down so it's level when aimed
		weld:SetAttribute("BaseC0", weld.C0)
		weld.Parent = p
		p.Parent = model
	end
	model.Parent = character
	-- Match the rest of the body: hidden inside a possessed body, see-through while down.
	rememberLook(character)
	setLook(player, (player:GetAttribute("Body") or "") ~= "" and "hidden" or player:GetAttribute("Down") and "ghost" or "normal")
end

-- The Armory's gun: a gun on a pedestal that replaces your pistol for the rest of the run.
local function buildGunPedestal(gunId, floor)
	local room = Shared.floorRoom(floor, G.remix and G.remix.swap and "reliquary" or "armory")
	local model = Instance.new("Model")
	model.Name = "GunPedestal"
	local function piece(name, size, pos, color, material, parent, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape or Enum.PartType.Block
		p.Size = size
		p.Position = pos
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = name == "Pedestal"
		p.Parent = parent
		return p
	end
	local c = Vector3.new(room.x, 0, room.z)
	local base = piece("Pedestal", Vector3.new(3.4, 3, 3.4), c + Vector3.new(0, 1.5, 0), Color3.fromRGB(120, 116, 140), Enum.Material.Marble, model)
	piece("Top", Vector3.new(4, 0.4, 4), c + Vector3.new(0, 3.2, 0), Color3.fromRGB(70, 66, 84), Enum.Material.Slate, model)
	local gun = gunLook(gunId, CFrame.new(c + Vector3.new(0, 5, 0)))
	gun.Parent = model
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take"
	prompt.ObjectText = Shared.ATTACKS[gunId].name
	prompt.KeyboardKeyCode = Enum.KeyCode.F -- E is for possessing
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	prompt.Triggered:Connect(function(p)
		if not p:GetAttribute("InRun") or p:GetAttribute("Down") or not prompt.Enabled then return end
		prompt.Enabled = false
		gun:Destroy()
		p:SetAttribute("Gun", gunId)
		tower.discover(p, gunId)
		local attack = Shared.ATTACKS[gunId]
		fx("loot", p.DisplayName, "the " .. attack.name, string.lower(attack.desc))
		fx("gunflourish", p.UserId)
		FxRemote:FireClient(p, "newgun", attack.name, attack.desc)
	end)
	model.Parent = lootFolder
end

-- Possession ---------------------------------------------------------------------------
local function wearBody(player, kind)
	local root = rootOf(player)
	if not root then return end
	setLook(player, "hidden")
	local look = makeLook(kind, root.CFrame)
	look.Name = "BodyLook"
	for _, p in ipairs(look:GetDescendants()) do
		-- Rigged pieces stay on their Anim and Limb welds (so they can still walk); the rest weld to you.
		if p:IsA("BasePart") and not p:FindFirstChild("Anim") and not p:FindFirstChild("Limb") then
			p.Anchored = false
			p.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = p
			weld.Parent = p
		end
	end
	look.Parent = player.Character
end

-- Walking speed: a ghost's when down, the body's when possessing one, and Quick Feet cards on top.
local function setWalk(player)
	local _, humanoid = rootOf(player)
	if not humanoid then return end
	local body = player:GetAttribute("Body") or ""
	local base = body ~= "" and Shared.ENEMIES[body].walk or Shared.WALK
	if player:GetAttribute("LanternOpen") then base *= Shared.LANTERN.walk end -- (holding Lich's Lantern open)
	humanoid.WalkSpeed = player:GetAttribute("Down") and 10 or base * (player:GetAttribute("SpeedMult") or 1)
end

function G.eject(player)
	local root = rootOf(player)
	player:SetAttribute("Body", "")
	player:SetAttribute("BodyHP", 0)
	if player.Character and player.Character:FindFirstChild("BodyLook") then
		player.Character.BodyLook:Destroy()
	end
	setLook(player, player:GetAttribute("Down") and "ghost" or "normal")
	setWalk(player)
	if root and not player:GetAttribute("Down") then
		-- Bursting out clears nearby enemy bullets and knocks enemies back a little.
		local now = workspace:GetServerTimeNow()
		for id, b in pairs(enemyBullets) do
			if ((bulletAt(b, now - b.t0) - root.Position) * flat).Magnitude < Shared.EJECT_RADIUS then
				enemyBullets[id] = nil
			end
		end
		for _, e in ipairs(enemies) do
			if not e.dead and ((e.pos - root.Position) * flat).Magnitude < 10 then
				damageEnemy(e, 4 * (player:GetAttribute("EjectPower") or 1))
			end
		end
		-- Soul Siphon cards heal you as you come out.
		local heal = player:GetAttribute("EjectHeal") or 0
		if heal > 0 then player:SetAttribute("HP", math.min(player:GetAttribute("MaxHP"), player:GetAttribute("HP") + heal)) end
		fx("eject", root.Position, Shared.EJECT_RADIUS)
		info[player].invulnUntil = os.clock() + 1
	end
end

-- Players ---------------------------------------------------------------------------
local function goDown(player)
	if player:GetAttribute("Body") ~= "" then G.eject(player) end
	player:SetAttribute("Down", true)
	setLook(player, "ghost")
	local _, humanoid = rootOf(player)
	if humanoid then humanoid.WalkSpeed = 10 end
	fx("down", player.UserId)
end

local function revive(player)
	player:SetAttribute("Down", false)
	player:SetAttribute("HP", math.max(2, player:GetAttribute("HP")))
	setLook(player, "normal")
	setWalk(player)
	fx("revive", player.UserId)
end

function G.hurtPlayer(player, amount)
	local i = info[player]
	local now = os.clock()
	if G.runOver or not player:GetAttribute("InRun") or not i or player:GetAttribute("Down") or now < i.invulnUntil or now < i.rollUntil then
		return
	end
	if testSwitch("EnterTestGod") or player:GetAttribute("DevGod") then return end -- test switch / dev mode: no damage
	-- Any hit in a fight (to your hearts or to a body you're in) costs that room's Unscathed bonus.
	if player:GetAttribute("Flawless") then
		player:SetAttribute("Flawless", false)
		FxRemote:FireClient(player, "masterlost")
	end
	if player:GetAttribute("Body") ~= "" then
		-- Inside a body, the body takes the hit instead of your hearts.
		i.invulnUntil = now + 0.5
		local left = player:GetAttribute("BodyHP") - amount * 1.5
		player:SetAttribute("BodyHP", math.max(0, left))
		FxRemote:FireClient(player, "bodyhit")
		if left <= 0 then G.eject(player) end
		return
	end
	i.invulnUntil = now + Shared.HIT_INVULN
	local hp = player:GetAttribute("HP") - amount
	player:SetAttribute("HP", math.max(0, hp))
	FxRemote:FireClient(player, "hurt")
	if hp <= 0 and player:GetAttribute("Phoenix") then
		-- A Phoenix Feather card: back up with a heart instead of going down (once).
		player:SetAttribute("Phoenix", false)
		player:SetAttribute("HP", 2)
		i.invulnUntil = now + 2
		local root = rootOf(player)
		fx("phoenix", player.UserId, root and root.Position)
	elseif hp <= 0 then
		goDown(player)
	end
end

-- Fresh hearts, blanks and gun, then moves the player to spot (if given). Daily twists change the start.
local function resetPlayer(player, spot)
	local hp = twistIs("glass") and 2 or Shared.START_HP
	player:SetAttribute("HP", hp)
	player:SetAttribute("MaxHP", hp)
	player:SetAttribute("Blanks", twistIs("blanks") and 5 or Shared.START_BLANKS)
	player:SetAttribute("PistolDmg", Shared.ATTACKS.pistol.damage)
	player:SetAttribute("FireRate", 1)
	player:SetAttribute("DmgMult", twistIs("glass") and 2 or 1)
	-- Upgrade cards (see Cards) only last one run.
	player:SetAttribute("Cards", "")
	for name, v in pairs(Shared.CARD_STATS) do
		player:SetAttribute(name, v)
	end
	-- (The daily always hands out its own gun; otherwise the starting gun picked in the Hall of Arms.)
	local prof = profiles[player]
	player:SetAttribute("Gun", player:GetAttribute("DevGun") or G.runMode == "daily" and G.daily and G.daily.gun or prof and prof.start or "pistol")
	-- A full clip to start (see Clips).
	if info[player] then info[player].ammoGun, info[player].reloadEnd = nil, nil end
	player:SetAttribute("ReloadEnd", nil)
	player:SetAttribute("TrickForm", nil)
	player:SetAttribute("RadLevel", nil)
	special.reset(player)
	player:SetAttribute("Down", false)
	player:SetAttribute("Flawless", nil)
	if player:GetAttribute("Body") ~= nil and player:GetAttribute("Body") ~= "" and player.Character and player.Character:FindFirstChild("BodyLook") then
		player.Character.BodyLook:Destroy()
	end
	player:SetAttribute("Body", "")
	player:SetAttribute("BodyHP", 0)
	player:SetAttribute("BodyMax", 1)
	setLook(player, "normal")
	setWalk(player)
	local root = rootOf(player)
	if root and spot then root.CFrame = spot end
end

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

local function breakProp(prop)
	prop.dead = true
	local pos = Vector3.new(prop.x, Y, prop.z)
	local body = prop.model:FindFirstChild("Body") or prop.model:FindFirstChild("Top")
	local color = body and body.Color or Color3.fromRGB(150, 105, 60)
	fx("edie", pos, color)
	-- Everything that breaks throws debris, some of it up at everyone's screen (what it's made of decides how).
	local debris = ({ barrel = "metal", crate = "wood", coffin = "wood", bell = "bronze", pew = "wood", urn = "pottery", candelabra = "iron", orb = "glass", telescope = "metal" })[prop.kind]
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
	elseif prop.kind == "pew" then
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
function G.blastProps(pos, radius, amount)
	tower.blastSecrets(pos, radius)
	for _, q in ipairs(props) do
		if not q.dead and q.solid and math.abs(q.x - pos.X) < radius + q.hx and math.abs(q.z - pos.Z) < radius + q.hz then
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
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Flip"
		prompt.ObjectText = "Table"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = top
		prompt.Triggered:Connect(function(p)
			local root = rootOf(p)
			if root and p:GetAttribute("InRun") and not p:GetAttribute("Down") then flipTable(prop, root.Position) end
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
-- Keeper's landing spot.
local function freeSpot(room, rng, hx, hz)
	for _ = 1, 30 do
		local dx = (rng:NextNumber() - 0.5) * (room.w - 12)
		local dz = (rng:NextNumber() - 0.5) * (room.d - 12)
		local ok = not (math.abs(dx) < 9 and math.abs(dz) > room.d / 2 - 14) and not (math.abs(dz) < 9 and math.abs(dx) > room.w / 2 - 14)
		if room.kind == "boss" and math.abs(dx) < 12 and math.abs(dz + 14) < 10 then ok = false end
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
			for _, kind in ipairs({ "table", "barrel", "crate", "coffin", "urn", "bones", "bell", "pew", "candelabra", "orb", "telescope" }) do
				local count = own and own[room.kind][kind] or not own and Shared.PROP_COUNTS[kind] or 0
				if not own and room.kind == "boss" and (kind == "crate" or kind == "coffin") then count = 0 end
				for _ = 1, count do
					local axis = rng:NextNumber() < 0.5 and "x" or "z"
					local hx, hz = 1.7, 1.7
					if kind == "table" then hx, hz = axis == "x" and 3.5 or 1.8, axis == "x" and 1.8 or 3.5 end
					if kind == "pew" then hx, hz = axis == "x" and 3.2 or 1, axis == "x" and 1 or 3.2 end
					if kind == "bell" then hx, hz = 1.9, 1.9 end
					if kind == "urn" or kind == "candelabra" then hx, hz = 1, 1 end
					if kind == "orb" then hx, hz = 1.2, 1.2 end
					if kind == "telescope" then hx, hz = 1.6, 1.6 end
					if kind == "bones" then hx, hz = 1.3, 1.3 end
					local x, z = freeSpot(room, rng, hx, hz)
					if x then makeProp(kind, room, x, z, axis) end
				end
			end
		end
	end
end

-- Rooms ---------------------------------------------------------------------------------
local function setDoors(room, closed)
	for _, side in ipairs(room.doors) do
		local door = doorFolder:FindFirstChild(room.id .. "_" .. side)
		if door then
			-- (Open doors wait under the floor, unseen: they'd show through the gaps beside the corridors.)
			local y = closed and Shared.WALL_HEIGHT / 2 or -9
			TweenService:Create(door, TweenInfo.new(0.3), { Position = Vector3.new(door.Position.X, y, door.Position.Z), Transparency = closed and 0 or 1 }):Play()
		end
	end
end

-- A random free spot in a room, away from the players and pillars.
local function spawnSpot(room)
	local spot
	for _ = 1, 40 do
		spot = Vector3.new(room.x + (math.random() - 0.5) * (room.w - 10), Y, room.z + (math.random() - 0.5) * (room.d - 10))
		local ok = true
		for _, p in ipairs(alivePlayers()) do
			if ((rootOf(p).Position - spot) * flat).Magnitude < 14 then ok = false end
		end
		for _, pl in ipairs(room.pillars or {}) do
			if math.abs(spot.X - room.x - pl[1]) < (pl[3] or 4) / 2 + 3 and math.abs(spot.Z - room.z - pl[2]) < (pl[3] or 4) / 2 + 3 then ok = false end
		end
		for _, q in ipairs(room.props or {}) do
			if not q.dead and math.abs(spot.X - q.x) < q.hx + 3 and math.abs(spot.Z - q.z) < q.hz + 3 then ok = false end
		end
		if ok then break end
	end
	return spot
end

-- This run's waves for a room.
local function wavesOf(room)
	return G.remix and G.remix.waves[room.id] or room.waves
end

-- Rolls this run's remix: new pillars in every fight room (built from ServerStorage.PillarTemplate, scaled
-- by size), new waves, and maybe the chest and gun swapped. Dailies use the day as the seed.
local pillarTemplate = game:GetService("ServerStorage"):WaitForChild("PillarTemplate")
local function applyRemix()
	local rng = (G.runMode == "daily" and G.daily) and Random.new(G.daily.day * 977 + 3) or Random.new()
	G.remix = Shared.remix(rng)
	dungeon.Solid.Cover:ClearAllChildren()
	dungeon.Decor.Cover:ClearAllChildren()
	for _, room in ipairs(Shared.ROOMS) do
		if room.kind == "fight" then
			local layout = Shared.LAYOUTS[room.base][G.remix.layouts[room.id]]
			room.pillars = table.clone(layout)
			for _, p in ipairs(room.fixed or {}) do table.insert(room.pillars, p) end -- (already built: the font)
			local template = game:GetService("ServerStorage"):FindFirstChild("PillarTemplate" .. room.floor) or pillarTemplate
			for _, p in ipairs(layout) do
				local k = (p[3] or 4) / 4
				for _, piece in ipairs(template:GetChildren()) do
					local c = piece:Clone()
					c.Size = Vector3.new(c.Size.X * k, c.Size.Y, c.Size.Z * k)
					c.Position = c.Position + Vector3.new(room.x + p[1], 0, room.z + p[2])
					c.Parent = c.Name == "Pillar" and dungeon.Solid.Cover or dungeon.Decor.Cover
				end
			end
		end
	end
	buildProps(rng)
	-- Which rooms deal a card, for the toasts as you walk in.
	local cardRooms = {}
	for id in pairs(G.remix.cardRooms) do table.insert(cardRooms, id) end
	table.sort(cardRooms)
	gameState:SetAttribute("CardRooms", table.concat(cardRooms, ","))
	-- Room names follow the swap, so the toasts match what's inside.
	for f = 1, #Shared.FLOORS do
		local arm, rel = Shared.floorRoom(f, "armory"), Shared.floorRoom(f, "reliquary")
		gameState:SetAttribute("RoomName_" .. arm.id, G.remix.swap and "Sealed " .. rel.name or arm.name)
		gameState:SetAttribute("RoomName_" .. rel.id, G.remix.swap and arm.name or rel.name)
	end
end

local function nextWave(room)
	local rs = rooms[room.id]
	rs.wave += 1
	rs.spawning = true
	local list = {}
	local wave = wavesOf(room)[rs.wave]
	local kinds = {}
	for kind in pairs(wave) do table.insert(kinds, kind) end
	table.sort(kinds)
	for _, kind in ipairs(kinds) do
		for _ = 1, math.floor(wave[kind] * Shared.DIFFICULTY[tower.tier].count + math.random()) do
			table.insert(list, { kind = kind, pos = spawnSpot(room) })
		end
	end
	local spots = {}
	for _, s in ipairs(list) do table.insert(spots, s.pos) end
	fx("spawnmark", spots)
	local myRun = G.runId
	task.delay(0.9, function()
		if myRun ~= G.runId or rs.status ~= "fighting" then return end
		for _, s in ipairs(list) do
			spawnEnemy(s.kind, room, s.pos)
		end
		rs.spawning = false
	end)
end

local function startBoss(room)
	local rs = rooms[room.id]
	rs.spawning = true
	local kind = Shared.FLOORS[room.floor].boss or "keeper"
	fx("boss", Shared.ENEMIES[kind].name, kind)
	for _, p in ipairs(runners()) do
		onboardingStep(p, 5)
		runStep(p, (room.floor - 1) * 10 + 8, "Reached " .. Shared.ENEMIES[kind].name)
	end
	local myRun = G.runId
	task.delay(1.6, function()
		if myRun ~= G.runId then return end
		local e = spawnEnemy(kind, room, Vector3.new(room.x, Y, room.z - 14))
		e.mode = "rest"
		e.modeT = 1.2
		gameState:SetAttribute("BossName", e.def.name)
		gameState:SetAttribute("BossMax", math.ceil(e.max))
		gameState:SetAttribute("BossHP", math.ceil(e.hp))
		rs.spawning = false
	end)
end

local function startFight(room, trigger)
	local rs = rooms[room.id]
	rs.status = "fighting"
	rs.wave = 0
	-- Unscathed: everyone starts the fight unhit (see hurtPlayer and clearRoom).
	for _, p in ipairs(runners()) do
		p:SetAttribute("Flawless", true)
	end
	-- Everyone else is pulled into the room.
	for _, p in ipairs(runners()) do
		local root = rootOf(p)
		if root and root ~= trigger and Shared.roomAt(root.Position, 2) ~= room and not tower.climbed[p] and Shared.floorAt(root.Position) == room.floor then
			root.CFrame = trigger.CFrame * CFrame.new(math.random(-3, 3), 0, 3)
		end
	end
	for _, ph in ipairs(phantoms) do
		if Shared.roomAt(ph.pos, 2) ~= room then
			ph.pos = Vector3.new(trigger.Position.X + math.random(-3, 3), Y, trigger.Position.Z + math.random(-3, 3))
		end
	end
	setDoors(room, true)
	fx("doors", true)
	if room.kind == "boss" then
		startBoss(room)
	else
		nextWave(room)
	end
end

-- Upgrade cards ---------------------------------------------------------------------------------
-- After a few fight rooms a floor (Shared.CARD_ROOMS, picked by the remix) and at each landing, everyone in the run
-- picks one of three cards (Shared.CARDS) while the doors stay shut.
-- A room cleared without a hit (unscathed) deals better odds. The cards' effects are player attributes
-- (Shared.CARD_STATS) that the rest of this script reads; resetPlayer clears them for the next run.
-- (All in one table, to keep the number of local names down.)
local cards = {
	remote = remote("Card"),
	hands = {}, -- player -> { cards = { id, id, id }, run } while they're choosing
}
local function mult(player, name, k)
	player:SetAttribute(name, (player:GetAttribute(name) or 1) * k)
end
local function add(player, name, n)
	player:SetAttribute(name, (player:GetAttribute(name) or 0) + n)
end
cards.effects = {
	heart = function(p) add(p, "MaxHP", 2) add(p, "HP", 2) end,
	mend = function(p) p:SetAttribute("HP", p:GetAttribute("MaxHP")) end,
	blank = function(p) add(p, "Blanks", 2) end,
	hot = function(p) add(p, "PistolDmg", 1) end,
	rapid = function(p) mult(p, "FireRate", 0.85) end,
	big = function(p) mult(p, "ShotSize", 1.4) end,
	swift = function(p) mult(p, "SpeedMult", 1.15) end,
	longroll = function(p) mult(p, "RollMult", 1.35) end,
	sturdy = function(p) mult(p, "BodyMult", 1.5) end,
	reach = function(p) add(p, "Reach", 5) end,
	burst = function(p) mult(p, "EjectPower", 2.5) end,
	quickhands = function(p) mult(p, "ReloadMult", 0.6) end,
	pockets = function(p) mult(p, "ClipMult", 1.5) end,
	pierce = function(p) p:SetAttribute("Pierce", true) end,
	bounce = function(p) add(p, "Bounce", 1) end,
	siphon = function(p) add(p, "EjectHeal", 1) end,
	brutal = function(p) mult(p, "HostDmg", 1.5) end,
	cracked = function(p)
		mult(p, "DmgMult", 1.5)
		p:SetAttribute("MaxHP", math.max(2, p:GetAttribute("MaxHP") - 2))
		p:SetAttribute("HP", math.min(p:GetAttribute("HP"), p:GetAttribute("MaxHP")))
	end,
	berserk = function(p) add(p, "PistolDmg", 2) add(p, "RollDelay", 0.5) end,
	hungry = function(p) mult(p, "HostDmg", 2) mult(p, "DecayMult", 2) end,
	triple = function(p) add(p, "ExtraShots", 2) end,
	phoenix = function(p) p:SetAttribute("Phoenix", true) end,
	everlasting = function(p) p:SetAttribute("DecayMult", 0) end,
}

-- Whether a card can be dealt to this player right now.
function cards.allowed(player, card)
	local taken = "," .. (player:GetAttribute("Cards") or "") .. ","
	if card.once and string.find(taken, "," .. card.id .. ",", 1, true) then return false end
	if card.id == "mend" then return player:GetAttribute("HP") < player:GetAttribute("MaxHP") end
	if card.id == "cracked" then return player:GetAttribute("MaxHP") > 2 end
	if card.id == "phoenix" then return not player:GetAttribute("Phoenix") end
	return true
end

-- Three different cards: each slot rolls a rarity first, then a card of that rarity.
function cards.hand(player, lucky)
	local odds = lucky and Shared.CARD_ODDS_MASTER or Shared.CARD_ODDS
	local hand = {}
	for _ = 1, 3 do
		local roll = math.random() * (odds.common + odds.rare + odds.legendary)
		local rarity = roll < odds.legendary and "legendary" or roll < odds.legendary + odds.rare and "rare" or "common"
		local choices, fallback = {}, {}
		for _, card in ipairs(Shared.CARDS) do
			if not table.find(hand, card.id) and cards.allowed(player, card) then
				table.insert(fallback, card.id)
				if card.rarity == rarity then table.insert(choices, card.id) end
			end
		end
		if #choices == 0 then choices = fallback end
		if #choices > 0 then table.insert(hand, choices[math.random(#choices)]) end
	end
	return hand
end

function cards.take(player, index)
	local hand = cards.hands[player]
	local id = hand and hand.run == G.runId and hand.cards[index]
	if not id then return end
	cards.hands[player] = nil
	cards.effects[id](player)
	stats.custom(player, "CardPick", 1, id, Shared.CARD_BY_ID[id] and Shared.CARD_BY_ID[id].rarity, tower.floor)
	local list = player:GetAttribute("Cards") or ""
	player:SetAttribute("Cards", list == "" and id or list .. "," .. id)
	setWalk(player)
	fx("cardpick", player.UserId, player.DisplayName, id)
	if hand.shrine then FxRemote:FireClient(player, "cardsdone") end -- (a shrine's pick has no room waiting on it)
end
cards.remote.OnServerEvent:Connect(function(player, index)
	if type(index) == "number" then cards.take(player, math.floor(index)) end
end)

-- Deals everyone in the run a hand (lucky = the players who cleared the room without a hit), then opens the
-- room once they've all picked, or after Shared.CARD_TIME (a random card for anyone still choosing).
function cards.deal(room, lucky)
	local group = runners()
	if #group == 0 then -- (a phantom crew's run: no cards)
		setDoors(room, false)
		return
	end
	local myRun = G.runId
	task.wait(1) -- let the "cleared" and Unscathed banners show first
	if myRun ~= G.runId then return end
	for _, p in ipairs(group) do
		cards.hands[p] = { cards = cards.hand(p, lucky[p]), run = G.runId }
		FxRemote:FireClient(p, "cards", cards.hands[p].cards, Shared.CARD_TIME, lucky[p] == true)
	end
	local start = os.clock()
	while myRun == G.runId do
		local waiting = false
		for _, p in ipairs(group) do
			if cards.hands[p] and p.Parent and p:GetAttribute("InRun") then waiting = true end
		end
		if not waiting then break end
		if os.clock() - start > Shared.CARD_TIME + 1 then
			for _, p in ipairs(group) do
				if cards.hands[p] then cards.take(p, math.random(#cards.hands[p].cards)) end
			end
			break
		end
		task.wait(0.1)
	end
	for _, p in ipairs(group) do cards.hands[p] = nil end
	if myRun ~= G.runId then return end
	setDoors(room, false)
	fx("cardsdone")
end

-- Which fight and boss rooms are cleared, for the players' maps (GState Cleared).
function tower.publishCleared()
	local list = {}
	for id, rs in pairs(rooms) do
		local r = Shared.ROOM_BY_ID[id]
		if rs.status == "cleared" and r and (r.kind == "fight" or r.kind == "boss") then table.insert(list, id) end
	end
	table.sort(list)
	gameState:SetAttribute("Cleared", table.concat(list, ","))
end

local function clearRoom(room)
	rooms[room.id].status = "cleared"
	tower.publishCleared()
	fx("clear", room.name)
	-- Funnel steps go by floor: floor N's rooms are (N-1)*10 + 2 and up, its boss +8 and +9.
	local cleared = 0
	for _, r in ipairs(Shared.ROOMS) do
		if r.kind == "fight" and r.floor == room.floor and rooms[r.id].status == "cleared" then cleared += 1 end
	end
	for _, p in ipairs(runners()) do
		onboardingStep(p, 4)
		runStep(p, (room.floor - 1) * 10 + 1 + math.min(cleared, 6), Shared.FLOORS[room.floor].name .. ": cleared " .. cleared .. (cleared == 1 and " room" or " rooms"))
	end
	-- Sealed rooms that open once this one is cleared.
	for _, other in ipairs(Shared.ROOMS) do
		if other.lockedBy == room.id then
			setDoors(other, false)
			task.delay(1.2, function()
				fx("banner", "A sealed door opened...", Color3.fromRGB(120, 255, 170), 2)
			end)
		end
	end
	-- Unscathed (+1 max heart, and luckier cards) for everyone who got through without a hit.
	local lucky = {}
	for _, p in ipairs(runners()) do
		if p:GetAttribute("Flawless") and not p:GetAttribute("Down") then
			lucky[p] = true
			p:SetAttribute("MaxHP", p:GetAttribute("MaxHP") + 2)
			p:SetAttribute("HP", p:GetAttribute("HP") + 2)
			FxRemote:FireClient(p, "master", room.name)
		end
		p:SetAttribute("Flawless", nil)
	end
	for _, p in ipairs(runners()) do
		if p:GetAttribute("Down") then revive(p) end
	end
	for _, ph in ipairs(phantoms) do
		if ph.down then
			ph.down = false
			ph.hp = math.max(ph.hp, 2)
		end
	end
	if math.random() < 0.4 then
		dropHeart(Vector3.new(room.x, 0, room.z))
	end
	-- Only the floor's card rooms deal a hand; the rest open a moment after the "cleared" banner.
	if G.remix and G.remix.cardRooms[room.id] then
		task.spawn(cards.deal, room, lucky)
	else
		local myRun = G.runId
		task.delay(1, function()
			if myRun ~= G.runId then return end
			setDoors(room, false)
			fx("cardsdone")
		end)
	end
end

-- Tower ------------------------------------------------------------------------------------------
-- Beating a floor's boss (any but the top floor's) raises stairs where it fell. Reaching the glowing gate at the
-- top takes you up to the next floor's landing; once the first player is up, the rest have Shared.STAIRS_WAIT
-- seconds before they're pulled up too. With everyone there, the landing heals them, deals a card (its door
-- opens once everyone has picked) and opens the ghost merchant's stall (Shared.MERCHANT, paid in souls).
function tower.reset()
	special.puddles, special.smokes = {}, {}
	tower.floor = 1
	tower.stairs, tower.deadline = nil, nil
	tower.climbed, tower.bought = {}, {}
	gameState:SetAttribute("Floor", 1)
end

function tower.part(parent, name, size, cf, color, material, solid, class)
	local p = Instance.new(class or "Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = solid == true
	p.CanQuery = solid == true
	p.CanTouch = false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Stairs grind up out of the floor where the boss fell (kept clear of the pillars), climbing north to a
-- platform with a glowing gate.
function tower.raiseStairs(room, pos)
	local steps, rise, run = 12, 1, 2
	local top = steps * rise
	local x = math.clamp(pos.X, room.x - 14, room.x + 14)
	local z = math.clamp(pos.Z, room.z - room.d / 2 + steps * run + 12, room.z + room.d / 2 - 6)
	for _, prop in ipairs(room.props or {}) do
		if not prop.dead and math.abs(prop.x - x) < 9 and prop.z < z + 3 and prop.z > z - steps * run - 12 then
			prop.dead = true
			prop.model:Destroy()
		end
	end
	local model = Instance.new("Model")
	model.Name = "Stairs"
	local stone, trim, glow = Color3.fromRGB(84, 78, 100), Color3.fromRGB(52, 48, 62), Color3.fromRGB(170, 120, 255)
	for k = 1, steps do
		tower.part(model, "Step", Vector3.new(8, k * rise, run), CFrame.new(x, k * rise / 2, z - (k - 0.5) * run), k % 2 == 0 and stone or trim, Enum.Material.Slate)
	end
	-- An invisible ramp under the steps is what you really walk on (there's no jumping down here).
	local ramp = tower.part(model, "Ramp", Vector3.new(8, top, steps * run), CFrame.new(x, top / 2, z - steps * run / 2) * CFrame.Angles(0, math.pi, 0), stone, Enum.Material.Slate, true, "WedgePart")
	ramp.Transparency = 1
	local pz = z - steps * run - 5
	tower.part(model, "Platform", Vector3.new(12, top, 10), CFrame.new(x, top / 2, pz), trim, Enum.Material.Slate, true)
	for _, side in ipairs({ -1, 1 }) do
		tower.part(model, "Post", Vector3.new(1.4, 9, 1.4), CFrame.new(x + side * 4, top + 4.5, pz - 4), stone, Enum.Material.Slate, true)
		tower.part(model, "Rail", Vector3.new(0.6, 1.2, steps * run), CFrame.new(x + side * 4.3, top / 2 + 0.6, z - steps * run / 2) * CFrame.Angles(math.atan2(top, steps * run), 0, 0), trim, Enum.Material.Slate)
	end
	tower.part(model, "Lintel", Vector3.new(10, 1.4, 1.8), CFrame.new(x, top + 9.6, pz - 4), stone, Enum.Material.Slate)
	local gate = tower.part(model, "Gate", Vector3.new(6.6, 8.6, 0.4), CFrame.new(x, top + 4.3, pz - 4), glow, Enum.Material.Neon)
	gate.Transparency = 0.25
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = glow, 26, 3
	light.Parent = gate
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.new(16, 0, 3, 0)
	sign.StudsOffset = Vector3.new(0, 7.5, 0)
	sign.LightInfluence = 0
	sign.Parent = gate
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = "UP TO " .. string.upper(Shared.FLOORS[room.floor + 1].name)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(220, 200, 255)
	label.TextStrokeTransparency = 0.3
	label.Parent = sign
	-- Up out of the floor.
	for _, p in ipairs(model:GetChildren()) do
		local goal = p.CFrame
		p.CFrame = goal - Vector3.new(0, top + 12, 0)
		TweenService:Create(p, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = goal }):Play()
	end
	model.Parent = lootFolder
	fx("stairs", Vector3.new(x, 0, z))
	tower.stairs = { gate = Vector3.new(x, top, pz - 4), top = top, readyAt = os.clock() + 2.4 }
end

-- One player through the gate: a fade on their screen, then up on the next floor's landing.
function tower.climb(player)
	tower.climbed[player] = true
	local nextFloor = tower.floor + 1
	local n = 0
	for _ in pairs(tower.climbed) do n += 1 end
	FxRemote:FireClient(player, "climb", Shared.FLOORS[nextFloor].name)
	local myRun = G.runId
	task.delay(0.5, function()
		local root = myRun == G.runId and rootOf(player)
		if root then root.CFrame = Shared.floorStart(nextFloor) * CFrame.new((n - 2.5) * 3, 0, 0) end
	end)
	if not tower.deadline then
		tower.deadline = os.clock() + Shared.STAIRS_WAIT
		for _, p in ipairs(runners()) do
			if p ~= player then FxRemote:FireClient(p, "climbwait", player.DisplayName, Shared.STAIRS_WAIT) end
		end
	end
end

-- Watches the stairs: who has reached the gate, and stragglers once time's up. Everyone up: the landing.
function tower.update()
	tower.checkStars()
	local s = tower.stairs
	if not s or os.clock() < s.readyAt then return end
	local group = runners()
	local late = tower.deadline and os.clock() > tower.deadline
	local waiting = false
	for _, p in ipairs(group) do
		if not tower.climbed[p] then
			local root = rootOf(p)
			if late or (root and root.Position.Y > s.top - 2 and ((root.Position - s.gate) * flat).Magnitude < 6) then
				tower.climb(p)
			else
				waiting = true
			end
		end
	end
	if not waiting and #group > 0 then
		tower.stairs = nil
		local myRun = G.runId
		task.delay(0.8, function()
			if myRun == G.runId then tower.landing() end
		end)
	end
end

function tower.landing()
	local f = tower.floor + 1
	tower.floor, tower.deadline, tower.climbed = f, nil, {}
	gameState:SetAttribute("Floor", f)
	local room = Shared.floorRoom(f, "start")
	for _, p in ipairs(runners()) do stats.floor(p, "start", f) end
	for _, p in ipairs(runners()) do
		if p:GetAttribute("Down") then revive(p) end
		p:SetAttribute("HP", math.min(p:GetAttribute("MaxHP"), p:GetAttribute("HP") + Shared.LANDING_HEAL))
	end
	fx("landing", f, Shared.FLOORS[f].name, Shared.LANDING_HEAL / 2)
	tower.buildMerchant(room)
	task.spawn(cards.deal, room, {})
end

-- The ghost merchant: a stall by the landing's east wall, one of each ware per player per landing. (The wares
-- are far enough apart, and their prompts short enough, that only the one you stand at answers.)
function tower.buildMerchant(room)
	local model = Instance.new("Model")
	model.Name = "Merchant"
	local cx, cz, gap = room.x + 13, room.z - 1, 6
	tower.part(model, "Counter", Vector3.new(4, 3, gap * 3), CFrame.new(cx, 1.5, cz), Color3.fromRGB(78, 54, 40), Enum.Material.Wood, true)
	tower.part(model, "Cloth", Vector3.new(4.4, 0.2, gap * 3 + 0.4), CFrame.new(cx, 3.1, cz), Color3.fromRGB(90, 50, 130), Enum.Material.Fabric)
	local ghostColor = Color3.fromRGB(200, 215, 255)
	local head = tower.part(model, "Head", Vector3.one * 3.2, CFrame.new(cx + 4.5, 6.4, cz), ghostColor, Enum.Material.Neon, false, nil)
	head.Shape = Enum.PartType.Ball
	head.Transparency = 0.3
	local robe = tower.part(model, "Robe", Vector3.new(4.6, 2.8, 2.8), CFrame.new(cx + 4.5, 3.4, cz) * CFrame.Angles(0, 0, math.rad(90)), ghostColor, Enum.Material.Neon)
	robe.Shape = Enum.PartType.Cylinder
	robe.Transparency = 0.45
	for _, side in ipairs({ -1, 1 }) do
		local eye = tower.part(model, "Eye", Vector3.one * 0.6, CFrame.new(cx + 3.05, 6.7, cz + side * 0.65), Color3.fromRGB(20, 10, 40), Enum.Material.SmoothPlastic)
		eye.Shape = Enum.PartType.Ball
	end
	local lamp = tower.part(model, "Lamp", Vector3.one * 0.9, CFrame.new(cx, 5.4, cz - gap * 1.5 - 1), Color3.fromRGB(140, 255, 160), Enum.Material.Neon)
	lamp.Shape = Enum.PartType.Ball
	tower.part(model, "LampPost", Vector3.new(0.3, 5.4, 0.3), CFrame.new(cx, 2.7, cz - gap * 1.5 - 1), Color3.fromRGB(40, 36, 48), Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = Color3.fromRGB(140, 255, 160), 18, 2
	light.Parent = lamp
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.new(14, 0, 2.6, 0)
	sign.StudsOffset = Vector3.new(0, 2.4, 0)
	sign.LightInfluence = 0
	sign.Parent = lamp -- (at the north end, clear of the price tags)
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 1, 0)
	title.BackgroundTransparency = 1
	title.Text = "GHOST MERCHANT"
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(140, 255, 160)
	title.TextStrokeTransparency = 0.3
	title.Parent = sign
	for i, item in ipairs(Shared.MERCHANT) do
		local ware = tower.part(model, "Ware", Vector3.one * 1.5, CFrame.new(cx, 3.9, cz + (i - 2) * gap), item.color, Enum.Material.Neon)
		ware.Shape = Enum.PartType.Ball
		local tag = Instance.new("BillboardGui")
		tag.Size = UDim2.new(9, 0, 2.8, 0)
		tag.StudsOffset = Vector3.new(0, 2, 0)
		tag.LightInfluence = 0
		tag.Parent = ware
		local words = Instance.new("TextLabel")
		words.Size = UDim2.new(1, 0, 1, 0)
		words.BackgroundTransparency = 1
		words.Text = item.name .. "\n" .. item.cost .. " souls"
		words.Font = Enum.Font.GothamBold
		words.TextScaled = true
		words.TextColor3 = Color3.fromRGB(240, 235, 255)
		words.TextStrokeTransparency = 0.3
		words.Parent = tag
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Buy"
		prompt.ObjectText = item.name .. ": " .. item.text .. " (" .. item.cost .. " souls)"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.HoldDuration = 0.25
		prompt.MaxActivationDistance = 5
		prompt.RequiresLineOfSight = false
		prompt.Parent = ware
		prompt.Triggered:Connect(function(p) tower.buy(p, item) end)
	end
	model.Parent = lootFolder
end

function tower.buy(p, item)
	local prof = profiles[p]
	if not prof or not p:GetAttribute("InRun") or p:GetAttribute("Down") then return end
	local key = p.UserId .. ":" .. tower.floor .. ":" .. item.id
	if tower.bought[key] then
		FxRemote:FireClient(p, "pickup", "Sold out: one of each per landing")
		return
	end
	if item.id == "mend" and p:GetAttribute("HP") >= p:GetAttribute("MaxHP") then
		FxRemote:FireClient(p, "pickup", "Your hearts are already full")
		return
	end
	if prof.souls < item.cost then
		FxRemote:FireClient(p, "notenough", item.cost - prof.souls)
		return
	end
	prof.souls -= item.cost
	stats.souls(p, false, item.cost, prof.souls, item.id, true)
	prof.dirty = true
	syncProfile(p)
	task.spawn(G.saveProfile, p)
	tower.bought[key] = true
	if item.id == "mend" then
		p:SetAttribute("HP", math.min(p:GetAttribute("MaxHP"), p:GetAttribute("HP") + 2))
	elseif item.id == "ward" then
		p:SetAttribute("Blanks", p:GetAttribute("Blanks") + 1)
	elseif item.id == "heart" then
		p:SetAttribute("MaxHP", p:GetAttribute("MaxHP") + 2)
		p:SetAttribute("HP", p:GetAttribute("HP") + 2)
	end
	fx("loot", p.DisplayName, item.name, string.lower(item.text))
end

-- A higher floor's gun in a player's hands for the first time: from now on it's for sale at the Soul Forge.
function tower.discover(player, id)
	local prof = profiles[player]
	local attack = Shared.ATTACKS[id]
	if not prof or not attack or not attack.floor or prof.found[id] or prof.guns[id] then return end
	prof.found[id] = true
	prof.dirty = true
	syncProfile(player)
	task.spawn(G.saveProfile, player)
	FxRemote:FireClient(player, "discovered", attack.name)
end

-- Secrets (Shared.SECRETS) ------------------------------------------------------------------------
-- A cracked stretch of wall that a ward or a blast breaks open (shooting it gives a hint), and an odd candelabra
-- that swings a bookshelf aside. Both are rebuilt shut every run. Behind them: the Hidden Shrine (give up a max
-- heart for a pick of rare-or-better cards, once a run each) and the Hidden Vault (loot spills out as it opens).
function tower.secretSpot(s)
	local spot, out = Shared.doorSpot(Shared.ROOM_BY_ID[s.room], s.side)
	return spot + out, out -- (the middle of the wall's line, and the way out of the room)
end

function tower.buildSecrets()
	tower.opened, tower.shrineUsed, tower.hintAt, tower.lit = {}, {}, {}, {}
	local holder = folderIn(dungeon.Solid, "Secrets")
	holder:ClearAllChildren()
	local stone, crackColor = Color3.fromRGB(150, 142, 136), Color3.fromRGB(70, 46, 110)
	for _, s in ipairs(Shared.SECRETS) do
		local at, out = tower.secretSpot(s)
		local alongX = math.abs(out.Z) > 0.5 -- (a north or south wall runs along X)
		local w = Shared.SECRET_GAP
		local model = Instance.new("Model")
		model.Name = s.id
		local size = alongX and Vector3.new(w, Shared.WALL_HEIGHT, 2) or Vector3.new(2, Shared.WALL_HEIGHT, w)
		local across = alongX and Vector3.xAxis or Vector3.zAxis
		local face = at - out * 1.03 -- the side facing into the room
		local room = Shared.ROOM_BY_ID[s.room]
		local glass = room.floor == 3 -- (the observatory's walls are glass, so its crack is a cracked pane)
		if s.kind == "crack" then
			local wall = tower.part(model, "CrackedWall", size, CFrame.new(at + Vector3.new(0, Shared.WALL_HEIGHT / 2, 0)), glass and Color3.fromRGB(150, 185, 235) or stone:Lerp(Color3.new(0, 0, 0), 0.06), glass and Enum.Material.Glass or Enum.Material.Limestone, true)
			-- selene: allow(shadowing)
			local crackColor = crackColor
			if glass then
				wall.Transparency = 0.45
				wall:SetAttribute("Hint", "This glass is cracked right through... a ward or a blast might shatter it")
				crackColor = Color3.fromRGB(235, 245, 255)
			end
			-- Jagged cracks that glow faintly violet, and rubble at its foot.
			local rng = Random.new(7)
			for _ = 1, 3 do
				local p = face + across * rng:NextNumber(-3, 3) + Vector3.new(0, rng:NextNumber(1.5, 6.5), 0)
				local angle = rng:NextNumber(0, math.pi)
				for _ = 1, 4 do
					local len = rng:NextNumber(0.8, 1.8)
					local dir = across * math.cos(angle) + Vector3.yAxis * math.sin(angle)
					local c = tower.part(model, "Crack", Vector3.new(0.18, 0.18, len), CFrame.lookAt(p + dir * len / 2, p + dir * len), crackColor, Enum.Material.Neon)
					c.CastShadow = false
					p += dir * len
					angle += rng:NextNumber(-0.9, 0.9)
				end
			end
			for _ = 1, 6 do
				tower.part(model, "Rubble", Vector3.one * rng:NextNumber(0.4, 0.9), CFrame.new(face - out * rng:NextNumber(0.5, 1.6) + across * rng:NextNumber(-4, 4) + Vector3.new(0, 0.3, 0)) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0), stone, Enum.Material.Slate)
			end
		elseif s.kind == "stars" then
			-- A brass-rimmed panel with a dim constellation fills the gap; three dim stars are set in the floor.
			local panel = tower.part(model, "StarDoor", size, CFrame.new(at + Vector3.new(0, Shared.WALL_HEIGHT / 2, 0)), Color3.fromRGB(40, 44, 78), Enum.Material.Metal, true)
			panel:SetAttribute("Door", true)
			local rim = tower.part(model, "StarDoorRim", alongX and Vector3.new(w + 0.2, 0.5, 2.2) or Vector3.new(2.2, 0.5, w + 0.2), CFrame.new(at + Vector3.new(0, Shared.WALL_HEIGHT - 0.25, 0)), Color3.fromRGB(196, 150, 72), Enum.Material.Metal)
			rim:SetAttribute("Door", true)
			for k, p in ipairs({ Vector3.new(-2.6, 5.8, 0), Vector3.new(2.8, 4.4, 0), Vector3.new(-1.6, 2.2, 0) }) do
				local dot = tower.part(model, "PanelStar" .. k, Vector3.one * 0.6, CFrame.new(face - out * 0.05 + across * p.X + Vector3.new(0, p.Y, 0)), Color3.fromRGB(90, 110, 170), Enum.Material.Neon)
				dot.Shape = Enum.PartType.Ball
				dot:SetAttribute("Door", true)
			end
			tower.lit[s.id] = {}
			for k, off in ipairs(s.stars) do
				local c = Vector3.new(room.x + off.X, 0, room.z + off.Z)
				local ring = tower.part(model, "StarRing" .. k, Vector3.new(0.14, 4.2, 4.2), CFrame.new(c + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(196, 150, 72), Enum.Material.Metal)
				ring.Shape = Enum.PartType.Cylinder
				local inner = tower.part(model, "StarBase" .. k, Vector3.new(0.16, 3.4, 3.4), CFrame.new(c + Vector3.new(0, 0.11, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(24, 26, 52), Enum.Material.Slate)
				inner.Shape = Enum.PartType.Cylinder
				for r = 0, 1 do
					local arm = tower.part(model, "Star" .. k, Vector3.new(0.4, 0.06, 2.6), CFrame.new(c + Vector3.new(0, 0.22, 0)) * CFrame.Angles(0, math.rad(45 * r), 0), Color3.fromRGB(80, 100, 160), Enum.Material.Neon)
					arm.CastShadow = false
				end
			end
		else
			-- A bookshelf filling the gap, and the candelabra that moves it.
			local shelf = tower.part(model, "SecretShelf", size, CFrame.new(at + Vector3.new(0, Shared.WALL_HEIGHT / 2, 0)), Color3.fromRGB(62, 40, 28), Enum.Material.Wood, true)
			local rng = Random.new(11)
			for row = 0, 3 do
				local x = -w / 2 + 0.4
				while x < w / 2 - 0.5 do
					local bw, bh = rng:NextNumber(0.25, 0.5), rng:NextNumber(0.9, 1.4)
					local tint = Color3.fromHSV(rng:NextNumber(), 0.5, 0.45)
					local p = face - out * 0.1 + across * (x + bw / 2) + Vector3.new(0, 1 + row * 1.7 + bh / 2, 0)
					local book = tower.part(model, "Book", alongX and Vector3.new(bw, bh, 0.3) or Vector3.new(0.3, bh, bw), CFrame.new(p), tint, Enum.Material.SmoothPlastic)
					book.CastShadow = false
					x += bw + 0.05
				end
				tower.part(model, "Board", alongX and Vector3.new(w, 0.16, 0.4) or Vector3.new(0.4, 0.16, w), CFrame.new(face - out * 0.15 + Vector3.new(0, 0.92 + row * 1.7, 0)), Color3.fromRGB(96, 60, 40), Enum.Material.Wood)
			end
			tower.shelfHome = shelf.CFrame
			local base = Vector3.new(room.x + s.lever.X, 0, room.z + s.lever.Z)
			-- Odd: it leans, and its flames burn green.
			local lean = CFrame.new(base) * CFrame.Angles(math.rad(10), 0, math.rad(-8))
			local iron = Color3.fromRGB(46, 40, 50)
			tower.part(model, "Foot", Vector3.new(0.3, 1.8, 1.8), CFrame.new(base + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)), iron, Enum.Material.Metal, false).Shape = Enum.PartType.Cylinder
			local stem = tower.part(model, "Stem", Vector3.new(0.35, 4.6, 0.35), lean * CFrame.new(0, 2.4, 0), iron, Enum.Material.Metal)
			tower.part(model, "Arms", Vector3.new(2.8, 0.22, 0.22), lean * CFrame.new(0, 4.6, 0), iron, Enum.Material.Metal)
			for _, o in ipairs({ -1.3, 0, 1.3 }) do
				tower.part(model, "Wax", Vector3.new(0.34, 1, 0.34), lean * CFrame.new(o, 5.2, 0), Color3.fromRGB(238, 228, 205), Enum.Material.SmoothPlastic)
				local fl = tower.part(model, "Flame", Vector3.one * 0.45, lean * CFrame.new(o, 5.95, 0), Color3.fromRGB(120, 255, 140), Enum.Material.Neon)
				fl.Shape = Enum.PartType.Ball
			end
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = Color3.fromRGB(120, 255, 140), 10, 1.2
			light.Parent = stem
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "LeverPrompt"
			prompt.ActionText = "Pull"
			prompt.ObjectText = "Odd candelabra"
			prompt.KeyboardKeyCode = Enum.KeyCode.F
			prompt.HoldDuration = 0.5
			prompt.MaxActivationDistance = 7
			prompt.RequiresLineOfSight = false
			prompt.Parent = stem
			prompt.Triggered:Connect(function(p)
				if p:GetAttribute("InRun") and not p:GetAttribute("Down") then
					prompt.Enabled = false
					tower.openSecret(s.id)
				end
			end)
		end
		model.Parent = holder
	end
	-- Each shrine's altar (it can only be reached once its wall is open).
	for _, shrine in ipairs(Shared.ROOMS) do
		if shrine.kind ~= "secret" or shrine.base ~= "shrine" then continue end
		local spot = tower.part(lootFolder, "ShrineAltar", Vector3.new(6, 3, 3), CFrame.new(shrine.x, 1.5, shrine.z - shrine.d / 2 + 4), Color3.new(), Enum.Material.SmoothPlastic)
		spot.Transparency = 1
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Offer a heart"
		prompt.ObjectText = "Hidden Shrine: pick a rare card"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = spot
		prompt.Triggered:Connect(function(p) tower.pray(p) end)
	end
end

-- Opens a secret (once a run): the wall crumbles, or the bookshelf slides into the wall.
function tower.openSecret(id)
	if tower.opened[id] then return end
	tower.opened[id] = true
	local s
	for _, x in ipairs(Shared.SECRETS) do
		if x.id == id then s = x end
	end
	local model = dungeon.Solid.Secrets:FindFirstChild(id)
	local at, out = tower.secretSpot(s)
	if s.kind == "crack" then
		local glass = Shared.ROOM_BY_ID[s.room].floor == 3
		fx("pop", at + Vector3.new(0, Y, 0) - out, glass and Color3.fromRGB(170, 205, 255) or Color3.fromRGB(150, 142, 136), glass and "glass" or "stone")
		fx("boom", at, 5)
		if model then model:Destroy() end
	elseif model and s.kind == "stars" then
		-- The panel sinks into the floor, and lines of light join the three stars.
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") and p:GetAttribute("Door") then
				TweenService:Create(p, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = p.CFrame - Vector3.new(0, Shared.WALL_HEIGHT + 2, 0) }):Play()
			end
		end
		local room = Shared.ROOM_BY_ID[s.room]
		for k = 1, #s.stars do
			local a, b = s.stars[k], s.stars[k % #s.stars + 1]
			local pa, pb = Vector3.new(room.x + a.X, 0.2, room.z + a.Z), Vector3.new(room.x + b.X, 0.2, room.z + b.Z)
			local line = tower.part(model, "StarLine", Vector3.new(0.3, 0.05, (pb - pa).Magnitude - 3.6), CFrame.lookAt((pa + pb) / 2, pb), Color3.fromRGB(255, 225, 140), Enum.Material.Neon)
			line.Transparency = 1
			line.CastShadow = false
			TweenService:Create(line, TweenInfo.new(1.2), { Transparency = 0.15 }):Play()
		end
		fx("rumble", at)
	elseif model then
		-- It grinds sideways into the wall beside the gap.
		local slide = (math.abs(out.Z) > 0.5 and Vector3.xAxis or Vector3.zAxis) * (Shared.SECRET_GAP + 0.5)
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") and (p.Name == "SecretShelf" or p.Name == "Book" or p.Name == "Board") then
				TweenService:Create(p, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = p.CFrame + slide }):Play()
			end
		end
		fx("rumble", at)
	end
	fx("secret", Shared.ROOM_BY_ID[s.to].name)
	if Shared.ROOM_BY_ID[s.to].base == "vault" then
		-- The vault's hoard spills out.
		local vault = Shared.ROOM_BY_ID[s.to] 
		local myRun = G.runId
		task.delay(1.2, function()
			if myRun ~= G.runId then return end
			local c = Vector3.new(vault.x, Y, vault.z)
			dropSouls(c, 12)
			dropHeart(c + Vector3.new(-4, 0, 3))
			dropBlank(c + Vector3.new(4, 0, 3))
		end)
	end
end

-- A ward or a blast near the cracked wall breaks it.
function tower.blastSecrets(pos, radius)
	for _, s in ipairs(Shared.SECRETS) do
		if s.kind == "crack" and not (tower.opened or {})[s.id] then
			local at = tower.secretSpot(s)
			if ((at - pos) * flat).Magnitude < radius + 4 then tower.openSecret(s.id) end
		end
	end
end

-- The stars set in a floor: each lights as someone stands on it, and with all of them lit the secret opens.
function tower.checkStars()
	for _, s in ipairs(Shared.SECRETS) do
		local room = Shared.ROOM_BY_ID[s.room]
		local lit = tower.lit and tower.lit[s.id]
		if s.kind ~= "stars" or not lit or tower.opened[s.id] or room.floor ~= tower.floor then continue end
		for k, off in ipairs(s.stars) do
			if lit[k] then continue end
			local c = Vector3.new(room.x + off.X, 0, room.z + off.Z)
			for _, p in ipairs(alivePlayers()) do
				local root = rootOf(p)
				if root and ((root.Position - c) * flat).Magnitude < 2.6 then
					lit[k] = true
					local model = dungeon.Solid.Secrets:FindFirstChild(s.id)
					for _, part in ipairs(model and model:GetChildren() or {}) do
						if part.Name == "Star" .. k or part.Name == "PanelStar" .. k then part.Color = Color3.fromRGB(255, 230, 140) end
					end
					local n = 0
					for _ in pairs(lit) do n += 1 end
					fx("ding", Vector3.new(c.X, Y, c.Z))
					if n < #s.stars then
						for _, q in ipairs(runners()) do
							FxRemote:FireClient(q, "pickup", "A star in the floor lights up (" .. n .. " of " .. #s.stars .. ")", Color3.fromRGB(255, 225, 140))
						end
					else
						tower.openSecret(s.id)
					end
					break
				end
			end
		end
	end
end

-- The shrine: a max heart for a hand of rare-or-better cards, once a run each.
function tower.pray(p)
	if not p:GetAttribute("InRun") or p:GetAttribute("Down") then return end
	local key = p.UserId .. ":" .. tower.floor -- (each shrine once a run)
	if tower.shrineUsed[key] then
		FxRemote:FireClient(p, "pickup", "The shrine has already answered you")
		return
	end
	if cards.hands[p] then
		FxRemote:FireClient(p, "pickup", "Finish your card pick first")
		return
	end
	for _, s in ipairs(Shared.SECRETS) do
		local host = Shared.ROOM_BY_ID[s.to].floor == tower.floor and Shared.ROOM_BY_ID[s.to].base == "shrine" and rooms[s.room]
		if host and host.status == "fighting" then
			FxRemote:FireClient(p, "pickup", "The shrine is silent while the fight rages")
			return
		end
	end
	if p:GetAttribute("MaxHP") <= Shared.SHRINE_COST then
		FxRemote:FireClient(p, "pickup", "You have no heart to spare")
		return
	end
	tower.shrineUsed[key] = true
	p:SetAttribute("MaxHP", p:GetAttribute("MaxHP") - Shared.SHRINE_COST)
	p:SetAttribute("HP", math.min(p:GetAttribute("HP"), p:GetAttribute("MaxHP")))
	local choices = {}
	for _, card in ipairs(Shared.CARDS) do
		if card.rarity ~= "common" and cards.allowed(p, card) then table.insert(choices, card.id) end
	end
	local hand = {}
	while #hand < 3 and #choices > 0 do
		table.insert(hand, table.remove(choices, math.random(#choices)))
	end
	if #hand == 0 then return end
	cards.hands[p] = { cards = hand, run = G.runId, shrine = true }
	FxRemote:FireClient(p, "cards", hand, Shared.CARD_TIME, "shrine")
	fx("shrine", p.UserId)
	local myRun = G.runId
	task.delay(Shared.CARD_TIME + 1, function()
		local h = cards.hands[p]
		if myRun == G.runId and h and h.cards == hand then
			cards.take(p, math.random(#hand))
			FxRemote:FireClient(p, "cardsdone")
		end
	end)
end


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

function G.killEnemy(e, possessed)
	if e.dead then return end
	e.dead = true
	if not possessed then
		fx("edie", e.pos, e.def.color, e.def.boss, e.kind)
		if not e.def.boss and math.random() < 0.06 then dropHeart(e.pos) end
		dropSouls(e.pos, (Shared.SOULS[e.kind] or 1) * (e.golden and Shared.GOLDEN_SOULS or 1))
		retire(e.model)
	else
		e.model:Destroy()
	end
	if e.def.boss and not G.runOver then
		-- The floor is beaten (unless the team already wiped: a late shot doesn't win it back).
		for _, other in ipairs(enemies) do
			if not other.dead then
				other.dead = true
				fx("edie", other.pos, other.def.color, nil, other.kind)
				retire(other.model)
			end
		end
		table.clear(enemyBullets)
		fx("clearbullets")
		gameState:SetAttribute("BossName", "")
		rooms[e.room.id].status = "cleared"
		tower.publishCleared()
		setDoors(e.room, false)
		-- The top floor's boss wins the run; any other floor's raises stairs to the next (the phantom crew only
		-- ever plays the Crypt).
		local floor = e.room.floor
		local top = G.runMode == "phantom" or floor >= #Shared.FLOORS
		if top then G.runOver = true end
		for _, p in ipairs(runners()) do
			if p:GetAttribute("Down") then revive(p) end
		end
		if top then
			fx("victory", G.runMode ~= "phantom")
		else
			fx("floorclear", Shared.FLOORS[floor].name, Shared.FLOORS[floor + 1].name)
			tower.raiseStairs(e.room, e.pos)
		end
		if top and G.runMode == "daily" and G.daily then
			task.delay(3, function() if G.daily then payDaily() end end)
		end
		local group = runners()
		for _, p in ipairs(group) do
			markSeen(p, e.kind, e.def.name)
			if top then FxRemote:FireClient(p, "runsouls", runSouls[p] or 0) end
			if top and G.runMode == "normal" then tower.conquer(p) end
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
			if p:GetAttribute("Flawless") then table.insert(masters, p) end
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
		local myRun = G.runId
		if top then
			task.delay(12, function()
				if myRun == G.runId then G.endRun() end
			end)
		end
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
	lootFolder:ClearAllChildren()
	dyingFolder:ClearAllChildren()
	gameState:SetAttribute("BossName", "")
	for _, room in ipairs(Shared.ROOMS) do
		local fights = room.kind == "fight" or room.kind == "boss"
		rooms[room.id] = { status = fights and "idle" or "cleared", wave = 0, spawning = false }
		setDoors(room, false)
	end
	gameState:SetAttribute("Cleared", "")
	-- Sealed rooms start shut, along with the doorway into them.
	for _, room in ipairs(Shared.ROOMS) do
		if room.lockedBy then
			setDoors(room, true)
			for _, c in ipairs(Shared.CORRIDORS) do
				local door = (c[3] == room.id and c[1] == room.lockedBy and doorFolder:FindFirstChild(c[1] .. "_" .. c[2]))
				if door then
					TweenService:Create(door, TweenInfo.new(0.3), { Position = Vector3.new(door.Position.X, Shared.WALL_HEIGHT / 2, door.Position.Z), Transparency = 0 }):Play()
				end
			end
		end
	end
	-- Each floor's landing stays shut until everyone has picked a card there (see the Tower section).
	for _, room in ipairs(Shared.ROOMS) do
		if room.kind == "landing" then setDoors(room, true) end
	end
	tower.reset()
	tower.buildSecrets()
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
local function startRun(mode, group, tier)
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
	if party.isRunServer then party.home(group) end
end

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
	local function here()
		local left = {}
		for _, p in ipairs(group) do
			party.sending[p] = nil
			if p.Parent and not p:GetAttribute("InRun") then table.insert(left, p) end
		end
		if #left == 0 then return end
		if not G.runActive or G.runMode == "phantom" then
			startRun(mode, left, tier)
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
		options:SetTeleportData({ enter = 1, mode = mode, tier = tier, ids = ids, from = game.JobId, code = code })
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
	FxRemote:FireClient(player, watcher and "watchfail" or "partyfail")
end)
-- (A run server) who it's waiting for, from the first arrival's teleport data.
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
			from = type(data.from) == "string" and data.from or nil, deadline = os.clock() + 25 }
		party.code = type(data.code) == "string" and #data.code < 200 and data.code or nil
	elseif data and party.expected and not party.started then
		party.expected.ids[player.UserId] = true -- (a Studio test's second player)
	end
	if party.started then
		-- Came after the run began (a slow load): straight down to the others.
		if G.runActive and not G.runOver then
			player:SetAttribute("InRun", true)
			player:LoadCharacter()
		end
	else
		FxRemote:FireClient(player, "partywait")
	end
end
-- (A run server) starts the run once the whole party has arrived and loaded, or when the wait is up.
function party.update()
	local want = party.expected
	if party.started or not want then return end
	local ready, missing = {}, 0
	for id in pairs(want.ids) do
		local p = Players:GetPlayerByUserId(id)
		local prof = p and profiles[p]
		if p and prof and prof.ready and rootOf(p) then table.insert(ready, p) else missing += 1 end
	end
	if #ready > 0 and (missing == 0 or os.clock() > want.deadline) then
		party.started = true
		startRun(want.mode, ready, want.tier)
	end
end
-- (A run server) the run is over: everyone back to their lobby (or any lobby, if theirs has gone or filled up).
function party.home(group)
	task.spawn(party.cast, { id = string.sub(game.JobId, 1, 12), over = true }) -- (off the lobbies' mirrors)
	for _, p in ipairs(group) do FxRemote:FireClient(p, "partyhome") end
	for p in pairs(party.watchers) do FxRemote:FireClient(p, "partyhome") end
	task.delay(4, function()
		party.sendBack(group, party.expected and party.expected.from)
		for p, from in pairs(party.watchers) do party.sendBack({ p }, from or nil) end
	end)
end
-- Players back to a lobby server: from (that server's JobId) if it's still there with room, or any lobby.
function party.sendBack(players, from)
	local stay = {}
	for _, p in ipairs(players) do
		if p.Parent then table.insert(stay, p) end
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
	party.watchers[player] = nil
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

-- The portals: a countdown runs while someone stands in a circle, then everyone in it goes down together.
local portalTimers = {}
-- selene: allow(shadowing)
local function updatePortals(step)
	for _, portal in ipairs(lobby.Portals:GetChildren()) do
		local pad = portal:FindFirstChild("Pad")
		if pad then
			local group = {}
			-- (A lobby server sends groups to servers of their own, so its portals are always open; a run server's
			-- never are.)
			if not party.isRunServer and (party.teleports() or not G.runActive or G.runMode == "phantom") then
				for _, p in ipairs(Players:GetPlayers()) do
					local root = rootOf(p)
					if root and not p:GetAttribute("InRun") and not party.sending[p] and #group < Shared.PARTY_SIZE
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

-- Beating the Eclipse: this tier's trophy (and badge), and the next tier opens up. Told after the victory banner.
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

local function checkRooms()
	if not G.runActive or G.runOver then return end
	if #runners() == 0 and G.runMode ~= "phantom" then
		G.endRun() -- everyone left
		return
	end
	tower.update()
	for _, room in ipairs(Shared.ROOMS) do
		local rs = rooms[room.id]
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
			end
			local myRun = G.runId
			task.delay(6, function()
				if myRun == G.runId then G.endRun() end
			end)
		end
	end
end

-- Clips -----------------------------------------------------------------------------------
-- A gun with a clip (Shared.ATTACKS) holds that many trigger pulls, then reloads: by itself once it's empty,
-- or when the player's screen says it's reloading (Reload remote; it always does, so a shot lost to lag can't
-- leave the two counts apart). The screen runs the same clock and shows it; here it only turns away shots
-- that come too early (with a little slack for lag). Bodies' attacks never reload.
local clips = { remote = remote("Reload") }
function clips.startReload(player, i, attack)
	if attack.active then
		-- Heartbeat Revolver (Shared.RAD): after max beats in a row the count starts over.
		if (player:GetAttribute("RadLevel") or 0) >= Shared.RAD.max then player:SetAttribute("RadLevel", nil) end
		i.radStart, i.radPressed, i.radHit = os.clock(), false, false
	end
	local t = Shared.reloadTime(attack, player)
	i.reloadEnd = os.clock() + t
	-- Everyone's screen spins this player's gun until then.
	player:SetAttribute("ReloadLen", t)
	player:SetAttribute("ReloadEnd", workspace:GetServerTimeNow() + t)
	-- Two-Faced Revolver: every reload turns its face, weeping to wailing and back (holdGun swaps the model).
	if attack.trick then player:SetAttribute("TrickForm", not player:GetAttribute("TrickForm") or nil) end
end
-- Uses one shot of the gun's clip; false if it's empty or still reloading.
function clips.use(player, i, attack, gunId)
	local clip = Shared.clipOf(attack, player)
	if not clip then return true end
	if i.ammoGun ~= gunId then i.ammoGun, i.ammo, i.reloadEnd = gunId, clip, nil end
	if i.reloadEnd then
		if os.clock() < i.reloadEnd - 0.25 then return false end
		i.ammo, i.reloadEnd = clip, nil
		if attack.active and not i.radHit then player:SetAttribute("RadLevel", nil) end -- (it reloaded by itself)
	end
	if i.ammo <= 0 then return false end
	i.ammo -= 1
	if i.ammo <= 0 then clips.startReload(player, i, attack) end
	return true
end
-- (press = "active": a Heartbeat Revolver beat press, and whether it was in the mark on the player's screen.)
clips.remote.OnServerEvent:Connect(function(player, press, hit)
	local i = info[player]
	local gunId = player:GetAttribute("Gun") or "pistol"
	local attack = Shared.ATTACKS[gunId]
	if press == "active" then
		-- It's judged on the player's screen; here a hit is only turned down if it can't have been in the mark,
		-- with slack for lag. A hit finishes the reload now and counts up; a miss starts the count over.
		if not i or not attack or not attack.active or not i.reloadEnd or i.radPressed then return end
		i.radPressed = true
		local len, at = i.reloadEnd - i.radStart, os.clock() - i.radStart
		if hit == true and at > len * Shared.RAD.mark[1] - 0.1 and at < len * Shared.RAD.mark[2] + 0.5 then
			i.radHit = true
			i.reloadEnd = os.clock()
			player:SetAttribute("RadLevel", (player:GetAttribute("RadLevel") or 0) + 1)
			player:SetAttribute("ReloadEnd", workspace:GetServerTimeNow())
		else
			player:SetAttribute("RadLevel", nil)
		end
		return
	end
	local clip = attack and Shared.clipOf(attack, player)
	if not i or not clip or i.reloadEnd or i.ammoGun ~= gunId or i.ammo >= clip or not player:GetAttribute("InRun") then return end
	clips.startReload(player, i, attack)
end)

-- Remotes ----------------------------------------------------------------------------------
-- Special guns ------------------------------------------------------------------------------
-- Crow Caller and Lich's Lantern (Shared.CROWS, LANTERN), and the co-op soul burst when two players' bullets
-- meet (Shared.CLASH). Players' screens draw all of it from attributes (Crows, Lantern, LanternOpen on the
-- player) and fx.
special.lanternRemote = remote("Lantern") -- ("open", bool) or ("soak", { enemy bullet ids it swallowed })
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
	end
end)

-- A shot was just fired: a Crow Caller's adds a crow to the flock; every toll-th pull of a Bell Blunderbuss tolls;
-- a Censer Flail's swing leaves smoke.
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
	if attack.smoke then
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

-- Rose Window: a shard that hits an enemy shatters into its split attack, flying on from there (and not
-- hitting that enemy again). Everyone's screen is sent the new shards, the shooter's too.
function special.split(b, _from, _to, e)
	local attack = Shared.ATTACKS[b.split]
	local heading = math.deg(math.atan2(b.vx, -b.vz))
	local at = e.pos - Vector3.new(b.vx, 0, b.vz).Unit * e.radius * 0.5
	local t0 = workspace:GetServerTimeNow()
	local damage = attack.damage * (b.owner and typeof(b.owner) == "Instance" and b.owner:GetAttribute("DmgMult") or 1)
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
function special.clash()
	local n = #playerBullets
	if n < 2 then return end
	local selfToo = testSwitch("EnterTestClash")
	local popped = {}
	for a = 1, n do
		local b = playerBullets[a]
		if b.owner and b.fx0 and not popped[b] then
			for k = a + 1, n do
				local c = playerBullets[k]
				if c.owner and c.fx0 and not popped[c] and (c.owner ~= b.owner or selfToo and math.abs((c.born or c.t0) - (b.born or b.t0)) > 0.1) then
					-- Their closest approach this frame.
					local px, pz = b.fx0 - c.fx0, b.fz0 - c.fz0
					local vx, vz = (b.lx - b.fx0) - (c.lx - c.fx0), (b.lz - b.fz0) - (c.lz - c.fz0)
					local vv = vx * vx + vz * vz
					local t = vv > 1e-6 and math.clamp(-(px * vx + pz * vz) / vv, 0, 1) or 0
					local dx, dz = px + vx * t, pz + vz * t
					if dx * dx + dz * dz < (b.radius + c.radius + 0.3) ^ 2 then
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
		lobBomb(root.Position, Vector3.new(land.X, Y, land.Z), attack.flight, false, damage * (player:GetAttribute("DmgMult") or 1) * (attack.gun and 1 or player:GetAttribute("HostDmg") or 1), attack.blast)
		local look = player.Character and player.Character:FindFirstChild("BodyLook")
		if look then look:SetAttribute("ShotN", (look:GetAttribute("ShotN") or 0) + 1) end
		return
	end
	dir = dir.Unit
	if typeof(origin) ~= "Vector3" or ((origin - root.Position) * flat).Magnitude > 7 -- (a long gun's muzzle is ~5 out)
		or workspace:Raycast(root.Position, (origin - root.Position) * flat, rayParams) then
		origin = root.Position
	end
	-- Hot rounds from the chest add to whichever gun you hold.
	local damage = attack.gun and attack.damage + player:GetAttribute("PistolDmg") - Shared.ATTACKS.pistol.damage or attack.damage
	damage *= player:GetAttribute("DmgMult") or 1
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
	local function volley(from, aim)
		local base = math.deg(math.atan2(aim.X, -aim.Z))
		local t0 = workspace:GetServerTimeNow()
		local list = {}
		for _, off in ipairs(angles) do
			local a = math.rad(base + off)
			local b = { x = from.X, z = from.Z, vx = math.sin(a) * attack.speed, vz = -math.cos(a) * attack.speed, t0 = t0, damage = damage, radius = radius, pierce = pierce, bounce = bounce,
				home = attack.home, boomerang = attack.boomerang, curl = attack.curl, life = attack.life, owner = player, kind = attackId, hits = {},
				split = attack.split, puddle = attack.puddle }
			table.insert(playerBullets, b)
			table.insert(list, { b.x, b.z, b.vx, b.vz, t0, attackId, radius, pierce, bounce, player.UserId })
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

-- Joining -------------------------------------------------------------------------------
local function setupCharacter(player, character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not root or not humanoid then return end
	task.wait(0.2)
	-- Respawned in the middle of a run (a reset, say): back down beside the others, not stuck in the lobby.
	if player:GetAttribute("InRun") then
		local spot = Shared.floorStart(tower.floor)
		for _, other in ipairs(alivePlayers()) do
			local r = other ~= player and rootOf(other)
			if r then
				spot = r.CFrame * CFrame.new(0, 0, 3)
				break
			end
		end
		root.CFrame = spot
	end
	rememberLook(character)
	holdGun(player)
	-- A new character starts in its own body.
	player:SetAttribute("Body", "")
	player:SetAttribute("BodyHP", 0)
	setWalk(player)
	setLook(player, player:GetAttribute("Down") and "ghost" or "normal")
end

-- Dev mode: the game's owner (and anyone testing in Studio) gets a DEV button to pick any gun, now and for every
-- run after (DevGun), to turn damage off (DevGod), and to skip ahead in a run (boss, killall). Nobody else can
-- use it.
local DEV_USERS = { [168506046] = true }
local DevRemote = remote("Dev")
DevRemote.OnServerEvent:Connect(function(player, action, value)
	if not player:GetAttribute("Dev") then return end
	if action == "gun" then
		local attack = type(value) == "string" and Shared.ATTACKS[value]
		if not (attack and attack.gun) then return end
		player:SetAttribute("DevGun", value ~= "pistol" and value or nil)
		if player:GetAttribute("InRun") and player:GetAttribute("Gun") ~= value then
			player:SetAttribute("Gun", value)
			fx("gunflourish", player.UserId)
		end
	elseif action == "god" then
		player:SetAttribute("DevGod", value == true or nil)
	elseif action == "boss" and player:GetAttribute("InRun") and G.runActive and not G.runOver then
		-- Everyone to the door of this floor's boss room (walking in starts the fight).
		local room = Shared.floorRoom(tower.floor, "crypt")
		for i, p in ipairs(runners()) do
			local root = rootOf(p)
			if root then root.CFrame = CFrame.new(room.x + (i - 1) * 3, 4, room.z + room.d / 2 - 8) end
		end
	elseif action == "floor" and player:GetAttribute("InRun") and G.runActive and not G.runOver and G.runMode ~= "phantom" then
		-- Everyone up to floor value's landing, as if they'd just climbed the stairs.
		local f = math.clamp(tonumber(value) or 2, 2, #Shared.FLOORS)
		tower.floor, tower.stairs, tower.deadline, tower.climbed = f - 1, nil, nil, {}
		for i, p in ipairs(runners()) do
			local root = rootOf(p)
			if root then root.CFrame = Shared.floorStart(f) * CFrame.new((i - 2.5) * 3, 0, 0) end
		end
		tower.landing()
	elseif action == "trail" or action == "possess" then
		-- Try on any trail or possession effect, anywhere, for this session only ("none" wears nothing).
		local c = Shared.COSMETIC_BY_ID[type(value) == "string" and value or ""]
		if value == "none" or (c and table.find(action == "trail" and Shared.TRAILS or Shared.POSSESS_FX, c)) then
			player:SetAttribute(action == "trail" and "DevTrail" or "DevPossessFx", value)
			shop.refresh(player)
		end
	elseif action == "vip" then
		player:SetAttribute("DevVIP", value == true)
		shop.refresh(player)
	elseif action == "killall" and player:GetAttribute("InRun") then
		local boss
		for _, e in ipairs(enemies) do
			if not e.dead then
				if e.def.boss then boss = e else G.killEnemy(e) end
			end
		end
		if boss then G.killEnemy(boss) end
	end
end)

-- Cosmetics -------------------------------------------------------------------------------------------------------
-- Looks only (Shared.TRAILS, Shared.POSSESS_FX, Shared.VIP). Roblox is asked which Game Passes you own when you
-- join and after a purchase; trophies and VIP unlock the rest. Your screen reads your Owned list, and everyone's
-- screen reads the equipped Trail and PossessFx (and VIP) from player attributes. What you equip is saved.
shop.market = game:GetService("MarketplaceService")
shop.remote = remote("Style")
function shop.owns(player, c)
	local p, passes = profiles[player], shop.passes[player]
	if c.earn then return p ~= nil and p.seen[c.earn] == true end
	if c.vip then return passes ~= nil and passes[Shared.VIP.pass] == true end
	return passes ~= nil and c.pass ~= 0 and passes[c.pass] == true
end
function shop.refresh(player)
	local p = profiles[player]
	if not p then return end
	local passes = shop.passes[player]
	local owned = {}
	for id, c in pairs(Shared.COSMETIC_BY_ID) do
		if shop.owns(player, c) then table.insert(owned, id) end
	end
	table.sort(owned)
	player:SetAttribute("Owned", table.concat(owned, ","))
	-- (A dev's try-ons, DevVIP, DevTrail and DevPossessFx, win over what's owned and saved; see the Dev remote.)
	local devVip = player:GetAttribute("DevVIP")
	player:SetAttribute("VIP", (devVip == nil and passes ~= nil and passes[Shared.VIP.pass] == true) or devVip == true or nil)
	player:SetAttribute("Tipped", passes ~= nil and passes[Shared.TIP.pass] == true or nil)
	for slot, attr in pairs({ trail = "Trail", possess = "PossessFx" }) do
		local id = p[slot]
		local ok = id ~= nil and Shared.COSMETIC_BY_ID[id] ~= nil and shop.owns(player, Shared.COSMETIC_BY_ID[id])
		-- (Something no longer owned, say a refunded pass, comes off, but only once Roblox has surely answered.)
		if id and not ok and passes and not passes.unsure then
			p[slot] = nil
			p.dirty = true
		end
		local try = player:GetAttribute("Dev" .. attr)
		if try then
			player:SetAttribute(attr, try ~= "none" and try or nil)
		else
			player:SetAttribute(attr, ok and id or nil)
		end
	end
	shop.tag(player)
end
-- VIP's gold tag over your head.
function shop.tag(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head then return end
	local tag = head:FindFirstChild("VipTag")
	if player:GetAttribute("VIP") and not tag then
		tag = Instance.new("BillboardGui")
		tag.Name = "VipTag"
		tag.Size = UDim2.new(4, 0, 1, 0)
		tag.StudsOffset = Vector3.new(0, 2.6, 0)
		tag.LightInfluence = 0
		tag.MaxDistance = 150
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 210, 74)
		label.TextStrokeTransparency = 0.3
		label.Text = "★ VIP"
		label.Parent = tag
		tag.Parent = head
	elseif tag and not player:GetAttribute("VIP") then
		tag:Destroy()
	end
end
function shop.checkPasses(player)
	local owned = {}
	local ids = { Shared.VIP.pass, Shared.TIP.pass or 0 }
	for _, c in pairs(Shared.COSMETIC_BY_ID) do
		if c.pass then table.insert(ids, c.pass) end
	end
	for _, id in ipairs(ids) do
		if id ~= 0 then
			local ok, has = withRetries(function() return shop.market:UserOwnsGamePassAsync(player.UserId, id) end)
			if not ok then owned.unsure = true elseif has then owned[id] = true end
		end
	end
	if not player.Parent then return end
	-- (Anything bought while this was asking counts too.)
	for id, has in pairs(shop.passes[player] or {}) do
		if id ~= "unsure" and has then owned[id] = true end
	end
	shop.passes[player] = owned
	shop.refresh(player)
	-- Roblox didn't answer about some of them: ask again in a minute, so what someone paid for isn't gone all session.
	if owned.unsure then
		task.delay(60, function()
			if player.Parent and shop.passes[player] == owned then shop.checkPasses(player) end
		end)
	end
end
remote("Prefs").OnServerEvent:Connect(function(player, t)
	local p = profiles[player]
	local clean = shop.cleanPrefs(t)
	if not p or not clean then return end
	p.prefs = clean
	p.dirty = true
	player:SetAttribute("Prefs", game:GetService("HttpService"):JSONEncode(clean))
end)
-- Equip one you own (or nil to take it off).
shop.remote.OnServerEvent:Connect(function(player, slot, id)
	local p = profiles[player]
	if not p or (slot ~= "trail" and slot ~= "possess") then return end
	if id ~= nil then
		local c = type(id) == "string" and Shared.COSMETIC_BY_ID[id]
		if not c or not table.find(slot == "trail" and Shared.TRAILS or Shared.POSSESS_FX, c) or not shop.owns(player, c) then return end
	end
	p[slot] = id
	p.dirty = true
	shop.refresh(player)
end)
shop.market.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
	if not bought then return end
	-- (Bought before Roblox has said what else they own: kept, and added to that answer when it comes.)
	local passes = shop.passes[player] or { unsure = true }
	shop.passes[player] = passes
	passes[passId] = true
	shop.refresh(player)
	FxRemote:FireClient(player, passId == Shared.TIP.pass and "tipthanks" or "bought")
end)
-- The tip jar: nothing to hand over, just thanks.
-- selene: allow(shadowing)
shop.market.ProcessReceipt = function(info)
	if Shared.TIP.product ~= 0 and info.ProductId == Shared.TIP.product then
		local player = Players:GetPlayerByUserId(info.PlayerId)
		if player then FxRemote:FireClient(player, "tipthanks") end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end
Players.PlayerAdded:Connect(function(player)
	task.spawn(shop.checkPasses, player)
	player.CharacterAdded:Connect(function(char)
		char:WaitForChild("Head", 5)
		shop.tag(player)
	end)
end)
Players.PlayerRemoving:Connect(function(player) shop.passes[player] = nil end)
for _, player in ipairs(Players:GetPlayers()) do task.spawn(shop.checkPasses, player) end

Players.PlayerAdded:Connect(function(player)
	if RunService:IsStudio() or DEV_USERS[player.UserId] or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId) then player:SetAttribute("Dev", true) end
	info[player] = { lastShot = 0, invulnUntil = 0, rollUntil = 0, rollHits = {}, lastBlank = 0 }
	onboardingStep(player, 1)
	stats.joined[player] = os.clock()
	player:GetAttributeChangedSignal("Gun"):Connect(function()
		-- A new gun starts fresh: the Two-Faced Revolver weeping, the Heartbeat Revolver's count at nothing.
		player:SetAttribute("TrickForm", nil)
		player:SetAttribute("RadLevel", nil)
		special.reset(player) -- (crows and the lantern don't carry over)
		holdGun(player)
	end)
	player:GetAttributeChangedSignal("TrickForm"):Connect(function() holdGun(player) end)
	player:SetAttribute("InRun", false)
	resetPlayer(player) -- new players start in the lobby, at the SpawnLocation by the gate
	task.spawn(loadProfile, player)
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	if player.Character then
		setupCharacter(player, player.Character)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	stats.joined[player], stats.started[player] = nil, nil
	info[player] = nil
	watching[player] = nil
	onboarded[player] = nil
	cards.hands[player] = nil
	-- Leaving in the middle of a run costs the same as a wipe (half of this run's souls), so leaving can't dodge it.
	local prof = profiles[player]
	if prof and player:GetAttribute("InRun") and G.runActive and not G.runOver and G.runMode ~= "phantom" then
		local lost = math.floor((runSouls[player] or 0) / 2)
		if lost > 0 then
			prof.souls = math.max(0, prof.souls - lost)
			prof.dirty = true
		end
	end
	G.saveProfile(player, true) -- (lets the lock go; retries if it fails, and finishes even after the profile is let go)
	profiles[player] = nil
	runSouls[player] = nil
end)

-- Save every minute, and when the server shuts down.
task.spawn(function()
	while true do
		task.wait(60)
		for _, p in ipairs(Players:GetPlayers()) do
			G.saveProfile(p)
		end
	end
end)
game:BindToClose(function()
	-- Save everyone at once, then wait (up to 25 s) for every save still going, including ones from players leaving.
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(G.saveProfile, p, true)
	end
	task.wait(0.1)
	local start = os.clock()
	while G.savesInFlight > 0 and os.clock() - start < 25 do
		task.wait(0.2)
	end
end)

-- The Soul Forge in the lobby: spend souls to unlock guns for the Armory. It stays between runs.
local function buildForge()
	local forge = workspace:FindFirstChild("Forge") or Instance.new("Folder")
	forge.Name = "Forge"
	forge:ClearAllChildren()
	forge.Parent = workspace
	for i, item in ipairs(Shared.GUN_SHOP) do
		local attack = Shared.ATTACKS[item.id]
		-- In an arc around the Forge's brazier, open to the path on the west; every other stand a step further out,
		-- so a long row of guns doesn't crowd.
		local a = math.rad(100 + (i - 1) * 160 / math.max(1, #Shared.GUN_SHOP - 1))
		local r = i % 2 == 0 and 21 or 16
		local pos = Vector3.new(52 + math.cos(a) * r, 0, 164 + math.sin(a) * r)
		local stand = Instance.new("Part")
		stand.Name = "ForgeStand"
		stand.Size = Vector3.new(3, 3, 3)
		stand.Position = pos + Vector3.new(0, 1.5, 0)
		stand.Color = Color3.fromRGB(110, 104, 130)
		stand.Material = Enum.Material.Marble
		stand.Anchored = true
		stand:SetAttribute("GunId", item.id)
		stand:SetAttribute("Cost", item.cost)
		stand.Parent = forge
		local gun = gunLook(item.id, CFrame.new(pos + Vector3.new(0, 4.6, 0)) * CFrame.Angles(0, math.pi / 2, 0))
		gun.Parent = stand
		-- The label is filled in on each player's screen (owned, or the price).
		local tag = Instance.new("BillboardGui")
		tag.Name = "Price"
		tag.Size = UDim2.new(7.5, 0, 2.3, 0) -- in studs, so it shrinks with the world on phones
		tag.StudsOffset = Vector3.new(0, i % 2 == 0 and 7.8 or 5.4, 0) -- (staggered, so neighbours don't overlap)
		tag.MaxDistance = 45 -- (only the nearby labels, so they don't pile up)
		tag.LightInfluence = 0
		tag.Parent = stand
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextStrokeTransparency = 0.2
		label.TextColor3 = Color3.fromRGB(255, 230, 150)
		label.Text = attack.name .. "\n" .. item.cost .. " souls"
		label.Parent = tag
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Unlock"
		prompt.ObjectText = attack.name .. " (" .. item.cost .. " souls)"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = stand
		prompt.Triggered:Connect(function(player)
			local p = profiles[player]
			if not p then return end
			if p.guns[item.id] then
				FxRemote:FireClient(player, "pickup", attack.name .. " is already unlocked")
			elseif attack.floor and not p.found[item.id] then
				FxRemote:FireClient(player, "pickup", "Find the " .. attack.name .. " on " .. Shared.FLOORS[attack.floor].name .. " first")
			elseif p.souls < item.cost then
				FxRemote:FireClient(player, "notenough", item.cost - p.souls)
			else
				p.souls -= item.cost
				stats.souls(player, false, item.cost, p.souls, item.id, true)
				p.guns[item.id] = true
				p.dirty = true
				syncProfile(player)
				FxRemote:FireClient(player, "unlocked", attack.name, attack.desc, true) -- (true: say it can be equipped)
				task.spawn(G.saveProfile, player)
			end
		end)
	end
	-- A floor plaque inside the arc.
	local sign = Instance.new("Part")
	sign.Name = "ForgeSign"
	sign.Size = Vector3.new(3.6, 0.12, 10)
	sign.CFrame = CFrame.new(44, 0.12, 164) * CFrame.Angles(0, -math.pi / 2, 0)
	sign.Color = Color3.fromRGB(30, 52, 56)
	sign.Material = Enum.Material.Slate
	sign.Anchored = true
	sign.CanCollide = false
	sign.CanQuery = false
	sign.Parent = forge
	local board = Instance.new("SurfaceGui")
	board.Face = Enum.NormalId.Top
	board.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	board.PixelsPerStud = 40
	board.LightInfluence = 0.3
	board.Parent = sign
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0.6, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(120, 255, 220)
	title.TextStrokeTransparency = 0.2
	title.Text = "SOUL FORGE"
	title.Parent = board
	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.new(0, 0, 0.6, 0)
	sub.Size = UDim2.new(1, 0, 0.4, 0)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextColor3 = Color3.fromRGB(200, 230, 225)
	sub.TextStrokeTransparency = 0.3
	sub.Text = "Unlock guns for the Armory"
	sub.Parent = board
end
buildForge()

-- The Hall of Arms through the lobby's south gate (Workspace.Lobby.GunHall): every gun on a pedestal, with a
-- plaque. Players' screens only show the ones they own (a veiled shape and "???" until then; see the gun book).
local function buildGunHall()
	local hall = workspace.Lobby:FindFirstChild("GunHall")
	if not hall then return end
	local old = hall:FindFirstChild("Displays")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "Displays"
	-- Spots { where, which way the plaque faces }: down each side wall facing the aisle, then across the back.
	local slots = {}
	local rows = math.max(7, math.ceil((#Shared.gunList() - 5) / 2))
	for k = 0, rows - 1 do
		local z = 226 + 33 * k / (rows - 1)
		table.insert(slots, { Vector3.new(-16, 0, z), Vector3.new(1, 0, 0) })
		table.insert(slots, { Vector3.new(16, 0, z), Vector3.new(-1, 0, 0) })
	end
	for _, x in ipairs({ -10, -5, 0, 5, 10 }) do
		table.insert(slots, { Vector3.new(x, 0, 261), Vector3.new(0, 0, -1) })
	end
	for i, id in ipairs(Shared.gunList()) do
		local slot = slots[i]
		if not slot then
			warn("Enter: the Hall of Arms is full; " .. id .. " has no pedestal")
			break
		end
		local pos, face = slot[1], slot[2]
		local attack = Shared.ATTACKS[id]
		local stand = Instance.new("Part")
		stand.Name = "Stand"
		stand.Size = Vector3.new(3, 3, 3)
		stand.Position = pos + Vector3.new(0, 1.5, 0)
		stand.Color = Color3.fromRGB(110, 104, 130)
		stand.Material = Enum.Material.Marble
		stand.Anchored = true
		stand:SetAttribute("GunId", id)
		stand.Parent = folder
		local gun = gunLook(id, CFrame.new(pos + Vector3.new(0, 4.8, 0)) * CFrame.Angles(0, math.pi / 2, 0))
		gun.Parent = stand
		-- Equip: start every run with this gun (if you own it and it isn't a chest-only gun). Each player's screen
		-- hides the prompt where it doesn't apply to them (refreshHall).
		if Shared.canStartWith(id) then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Equip"
			prompt.ObjectText = attack.name .. " as your starting gun"
			prompt.KeyboardKeyCode = Enum.KeyCode.F
			prompt.HoldDuration = 0.3
			prompt.MaxActivationDistance = 7
			prompt.RequiresLineOfSight = false
			prompt.Parent = stand
			prompt.Triggered:Connect(function(p)
				local prof = profiles[p]
				if not prof or p:GetAttribute("InRun") or not Shared.ownsGun(p, id) then return end
				prof.start = id ~= "pistol" and id or nil
				prof.dirty = true
				syncProfile(p)
				task.spawn(G.saveProfile, p)
				if not p:GetAttribute("DevGun") and p:GetAttribute("Gun") ~= id then p:SetAttribute("Gun", id) end
				fx("gunflourish", p.UserId)
				FxRemote:FireClient(p, "equipped", attack.name)
			end)
		end
		-- The veil shown in its place until a player owns it.
		local veil = Instance.new("Part")
		veil.Name = "Veil"
		veil.Shape = Enum.PartType.Ball
		veil.Size = Vector3.one * 2.2
		veil.Position = pos + Vector3.new(0, 4.8, 0)
		veil.Color = Color3.fromRGB(55, 38, 85)
		veil.Material = Enum.Material.Neon
		veil.Transparency = 0.2
		veil.Anchored, veil.CanCollide, veil.CanQuery, veil.CanTouch, veil.CastShadow = true, false, false, false, false
		veil.Parent = stand
		local mark = Instance.new("BillboardGui")
		mark.Size = UDim2.new(2.2, 0, 2.2, 0)
		mark.LightInfluence = 0
		mark.Parent = veil
		local q = Instance.new("TextLabel")
		q.Size = UDim2.new(1, 0, 1, 0)
		q.BackgroundTransparency = 1
		q.Text = "?"
		q.Font = Enum.Font.GothamBlack
		q.TextScaled = true
		q.TextColor3 = Color3.fromRGB(200, 170, 255)
		q.Parent = mark
		-- A slanted plaque on a post, facing the aisle. Its text is filled in on each player's screen.
		local spot = pos + face * 2.6
		local post = Instance.new("Part")
		post.Name = "Post"
		post.Size = Vector3.new(0.7, 2, 0.7)
		post.Position = spot + Vector3.new(0, 1, 0)
		post.Color = Color3.fromRGB(58, 55, 68)
		post.Material = Enum.Material.Slate
		post.Anchored = true
		post.Parent = stand
		local plaque = Instance.new("Part")
		plaque.Name = "Plaque"
		plaque.Size = Vector3.new(4.4, 2.8, 0.2)
		plaque.CFrame = CFrame.lookAt(spot + Vector3.new(0, 2.4, 0), spot + Vector3.new(0, 2.4, 0) + face) * CFrame.Angles(math.rad(35), 0, 0)
		plaque.Color = Color3.fromRGB(40, 36, 50)
		plaque.Material = Enum.Material.Slate
		plaque.Anchored = true
		plaque.Parent = stand
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.PixelsPerStud = 50
		sg.LightInfluence = 0
		sg.Parent = plaque
		local function label(name, y, h, font, color)
			local l = Instance.new("TextLabel")
			l.Name = name
			l.Position = UDim2.new(0.05, 0, y, 0)
			l.Size = UDim2.new(0.9, 0, h, 0)
			l.BackgroundTransparency = 1
			l.Font = font
			l.TextScaled = true
			l.TextWrapped = true
			l.TextColor3 = color
			l.Text = ""
			l.Parent = sg
		end
		label("Title", 0.06, 0.26, Enum.Font.GothamBlack, attack.color)
		label("Source", 0.34, 0.14, Enum.Font.GothamBold, Color3.fromRGB(250, 200, 110))
		label("Desc", 0.52, 0.42, Enum.Font.Gotham, Color3.fromRGB(215, 205, 230))
	end
	folder.Parent = hall
end
buildGunHall()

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

-- Every frame ---------------------------------------------------------------------------------
local tickTime = 0
RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	local serverNow = workspace:GetServerTimeNow()

	-- Soul orbs drift to the nearest player close by, and count when they arrive.
	if #souls > 0 then
		local alive = alivePlayers()
		for i = #souls, 1, -1 do
			local s = souls[i]
			local best, bestD, bestRoot
			for _, p in ipairs(alive) do
				local r = rootOf(p)
				local d = ((r.Position - s.part.Position) * flat).Magnitude
				if d < 18 and (not bestD or d < bestD) then best, bestD, bestRoot = p, d, r end
			end
			if best and now - s.born > 0.4 then
				if bestD < 2 then
					addSouls(best, 1)
					FxRemote:FireClient(best, "soul")
					s.part:Destroy()
					table.remove(souls, i)
				else
					local target = Vector3.new(bestRoot.Position.X, 1.6, bestRoot.Position.Z)
					local stepSize = math.min(bestD, (24 + (18 - bestD) * 3) * dt)
					s.part.Position += (target - s.part.Position).Unit * stepSize
				end
			end
		end
	end

	for _, e in ipairs(enemies) do
		if not e.dead then updateEnemy(e, dt, now) end
	end
	for i = #enemies, 1, -1 do
		if enemies[i].dead then table.remove(enemies, i) end
	end
	updatePhantoms(dt, now)
	special.updateCrows(now)
	special.updateFields(now)

	-- The players' bullets: stop at walls, hurt the first enemy they touch.
	for i = #playerBullets, 1, -1 do
		local b = playerBullets[i]
		-- Wisp Seeker shots curve toward enemies; a Bone Boomerang comes back and is caught.
		local caught = false
		if b.home or b.boomerang then
			local ownerRoot = b.owner and rootOf(b.owner)
			caught = Shared.guideBullet(b, serverNow, dt, enemies, ownerRoot and ownerRoot.Position)
		end
		local age = serverNow - b.t0
		local from = Vector3.new(b.lx or b.x, Y, b.lz or b.z)
		local to = Vector3.new(b.x + b.vx * age, Y, b.z + b.vz * age)
		local dead = caught or serverNow - (b.born or b.t0) > (b.life or Shared.PLAYER_BULLET_LIFE)
		-- (A returning boomerang flies over walls to get back to you.)
		if not dead and not b.returning and (to - from).Magnitude > 0.001 then
			local hit = workspace:Raycast(from, to - from, rayParams)
			if hit then
				to = hit.Position
				if partProp[hit.Instance] then damageProp(partProp[hit.Instance], b.damage) end
				-- A hint for whoever shoots the cracked wall.
				if hit.Instance.Name == "CrackedWall" and typeof(b.owner) == "Instance" and now - (tower.hintAt[b.owner] or 0) > 6 then
					tower.hintAt[b.owner] = now
					FxRemote:FireClient(b.owner, "pickup", hit.Instance:GetAttribute("Hint") or "This wall sounds hollow... a ward or a blast might break it", Color3.fromRGB(200, 170, 255))
				end
				if b.boomerang then
					-- A boomerang that hits a wall turns for home.
					b.returning, b.hits = true, {}
					b.bounce = 1
					Shared.bounceBullet(b, hit, serverNow)
					to = Vector3.new(b.x, Y, b.z)
				elseif (b.bounce or 0) > 0 and Shared.bounceBullet(b, hit, serverNow) then
					-- Ricochet cards bounce it off instead.
					to = Vector3.new(b.x, Y, b.z)
				else
					dead = true
				end
			end
		end
		for _, e in ipairs(enemies) do
			if not e.dead and not b.hits[e] and segDist(e.pos, from, to) < e.radius + b.radius then
				-- A Shield Knight's shield stops shots that hit its front (unless it's dazed); only part of the damage
				-- gets through.
				if e.def.shield and now >= e.dazedUntil and Vector3.new(b.vx, 0, b.vz).Unit:Dot(e.face) < -0.35 then
					if now - (e.lastBlockFx or 0) > 0.12 then
						e.lastBlockFx = now
						fx("block", e.pos + e.face * e.radius)
					end
					if e.def.shield > 0 then damageEnemy(e, b.damage * e.def.shield) end
					dead = true
					break
				end
				damageEnemy(e, b.damage)
				if b.split then special.split(b, from, to, e) end -- (a Rose Window shard shatters)
				if b.pierce then
					b.hits[e] = true -- keeps going, but hits each enemy only once
				else
					dead = true
					break
				end
			end
		end
		b.fx0, b.fz0 = from.X, from.Z -- (this frame's path, for special.clash)
		b.lx, b.lz = to.X, to.Z
		if dead then
			if b.puddle then special.addPuddle(b.owner, to) end -- (holy water leaves a puddle where it lands)
			if b.kind == "crow" and typeof(b.owner) == "Instance" and not next(b.hits) then special.missCrow(b.owner, to) end
			table.remove(playerBullets, i)
		end
	end
	special.clash() -- co-op: teammates' bullets that meet burst

	-- Inside a Grave Brute, your roll is a charge that hurts what you hit.
	for player, i in pairs(info) do
		if now < i.rollUntil and player:GetAttribute("Body") == "brute" then
			local root = rootOf(player)
			for _, e in ipairs(enemies) do
				if root and not e.dead and not i.rollHits[e] and ((e.pos - root.Position) * flat).Magnitude < e.radius + 2.5 then
					i.rollHits[e] = true
					damageEnemy(e, 6 * (player:GetAttribute("HostDmg") or 1))
				end
			end
			for _, q in ipairs(props) do
				if root and not q.dead and not i.rollHits[q] and math.abs(root.Position.X - q.x) < q.hx + 2 and math.abs(root.Position.Z - q.z) < q.hz + 2 then
					i.rollHits[q] = true
					damageProp(q, 6)
				end
			end
		end
	end

	-- Backup hit check. Each player's own screen decides when they're hit (so dodges feel fair), and the server
	-- can't see exactly what they saw. But a bullet that goes right through the middle of a player, with no hit
	-- reported soon after, is suspicious. A player who keeps doing that is treated as cheating, and from then on
	-- the server counts their hits itself. (Rolling, just-hit and shield-blocked bullets never count.)
	if G.runActive and G.runMode ~= "phantom" and next(enemyBullets) then
		for _, p in ipairs(alivePlayers()) do
			local i, root = info[p], rootOf(p)
			-- (Not in dev god mode: hits there never start the server's invulnerability, so it would misfire.)
			if i and root and now >= i.invulnUntil and now >= i.rollUntil and not p:GetAttribute("DevGod") then
				local body = p:GetAttribute("Body") or ""
				local shielded = body ~= "" and Shared.ATTACKS[Shared.ENEMIES[body].attack].shield
				local reach = i.suspect and Shared.ENEMY_BULLET_RADIUS + Shared.PLAYER_RADIUS or 0.75
				for id, b in pairs(enemyBullets) do
					if not (b.near and b.near[p]) and special.pathGap(b, serverNow - b.t0, dt, root.Position) < reach
						and not (shielded and Vector3.new(b.vx, 0, b.vz).Unit:Dot(root.CFrame.LookVector) < -0.35) then
						if bulletBlocked(b, serverNow - b.t0) then
							-- It really stopped at a wall on everyone's screen: drop it here too.
							enemyBullets[id] = nil
						elseif i.suspect then
							enemyBullets[id] = nil
							toAudience(GoneRemote, id)
							G.hurtPlayer(p, 1)
						else
							b.near = b.near or {}
							b.near[p] = true
							table.insert(unreported, { id = id, b = b, player = p, at = now })
						end
						break
					end
				end
			end
		end
	end
	for k = #unreported, 1, -1 do
		local m = unreported[k]
		if now - m.at > 0.4 then
			table.remove(unreported, k)
			local i = info[m.player]
			if i and enemyBullets[m.id] == m.b then
				-- Still flying 0.4 s after going through them, so their screen never reported it.
				-- (One unreported bullet is forgiven every 30 s.)
				i.missed = math.max(0, (i.missed or 0) - (now - (i.missedAt or now)) / 30) + 1
				i.missedAt = now
				if i.missed >= 4 and not i.suspect then
					i.suspect = true
					m.player:SetAttribute("Flawless", false)
					warn("Enter: " .. m.player.Name .. " isn't reporting hits; the server counts them from now on")
				end
			end
		end
	end

	-- Enemy bullets wear down the props they hit (each player's screen stops them there by itself).
	local liveProps = {}
	for _, q in ipairs(props) do
		if not q.dead and q.solid and rooms[q.room.id] and rooms[q.room.id].status == "fighting" then table.insert(liveProps, q) end
	end
	if #liveProps > 0 then
		local margin = Shared.ENEMY_BULLET_RADIUS * 0.5
		for id, b in pairs(enemyBullets) do
			local p = bulletAt(b, serverNow - b.t0)
			for _, q in ipairs(liveProps) do
				if not q.dead and math.abs(p.X - q.x) < q.hx + margin and math.abs(p.Z - q.z) < q.hz + margin then
					enemyBullets[id] = nil
					if q.kind ~= "barrel" and q.kind ~= "bell" and q.kind ~= "orb" then damageProp(q, Shared.PROP_ENEMY_HIT) end -- (it's for you to set those off)
					break
				end
			end
		end
	end

	if #outgoing > 0 then
		local list = {}
		for _, b in ipairs(outgoing) do
			table.insert(list, { b.id, b.x, b.z, b.vx, b.vz, b.t0, b.w or 0 })
		end
		table.clear(outgoing)
		toAudience(BulletRemote, "e", list)
	end
	-- Players' shots from this frame, in one message to each player who needs them (minus their own).
	if #outgoingShots > 0 then
		local shots = table.clone(outgoingShots)
		table.clear(outgoingShots)
		for _, p in ipairs(audience()) do
			local list = {}
			for _, s in ipairs(shots) do
				if s.shooter ~= p then
					for _, t in ipairs(s.list) do table.insert(list, t) end
				end
			end
			if #list > 0 then BulletRemote:FireClient(p, "p", list) end
		end
	end

	tickTime += dt
	if tickTime >= 0.1 then
		-- selene: allow(shadowing)
		local step = tickTime
		tickTime = 0
		checkRooms()
		updatePortals(step)
		updatePhantomStarter(step)
		-- Test switch: set the workspace attribute EnterGiveSouls to a number to give everyone that many souls.
		local gift = workspace:GetAttribute("EnterGiveSouls")
		if type(gift) == "number" and RunService:IsStudio() then
			workspace:SetAttribute("EnterGiveSouls", nil)
			for _, p in ipairs(Players:GetPlayers()) do addSouls(p, gift) end
		end
		-- Test switches (Studio only): EnterTestSpawn = "kind" spawns that enemy 12 studs north of the first
		-- runner, in whatever room they're in; EnterTestWeak = true weakens every enemy (ready to possess).
		local spawnKind = workspace:GetAttribute("EnterTestSpawn")
		if type(spawnKind) == "string" and RunService:IsStudio() then
			workspace:SetAttribute("EnterTestSpawn", nil)
			local p = runners()[1]
			local root = p and rootOf(p)
			local room = root and Shared.roomAt(root.Position)
			if room and Shared.ENEMIES[spawnKind] then
				spawnEnemy(spawnKind, room, Vector3.new(root.Position.X, Y, root.Position.Z - 12))
			end
		end
		if workspace:GetAttribute("EnterTestWeak") and RunService:IsStudio() then
			workspace:SetAttribute("EnterTestWeak", nil)
			for _, e in ipairs(enemies) do
				if not e.dead and not e.def.boss then
					e.learning = true -- (can't die while dazed)
					damageEnemy(e, math.max(0, e.hp - e.max * 0.3))
				end
			end
		end
		-- Test switch: EnterTestWin = true defeats the Keeper on the spot (Studio only).
		if workspace:GetAttribute("EnterTestWin") and RunService:IsStudio() then
			for _, e in ipairs(enemies) do
				if not e.dead and e.def.boss then
					workspace:SetAttribute("EnterTestWin", nil)
					G.killEnemy(e, false)
				end
			end
		end
		-- Possessed bodies wear out.
		for _, p in ipairs(Players:GetPlayers()) do
			local body = p:GetAttribute("Body")
			if body and body ~= "" then
				local left = p:GetAttribute("BodyHP") - Shared.ENEMIES[body].decay * step * (twistIs("party") and 0.5 or 1) * (p:GetAttribute("DecayMult") or 1)
				p:SetAttribute("BodyHP", math.max(0, left))
				if left <= 0 then G.eject(p) end
			end
		end
		for id, b in pairs(enemyBullets) do
			if serverNow - b.t0 > Shared.ENEMY_BULLET_LIFE then enemyBullets[id] = nil end
		end
	end
end)

G.resetRun()
gameState:SetAttribute("RunActive", false)
gameState:SetAttribute("RunMode", "")
