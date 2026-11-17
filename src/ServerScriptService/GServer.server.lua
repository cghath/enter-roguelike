-- Enter: the dungeon run. Rooms lock when you walk in and enemies attack in waves. Weakened enemies can be
-- possessed to use their attack. Enemy bullets are moved and dodged on each player's own screen (GClient),
-- which tells the server when one hits; the server runs everything else, including the players' bullets.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = require(ReplicatedStorage:WaitForChild("GShared"))
-- What the server's parts share (this script and the modules in ServerScriptService.Server; see Server/State).
local Parts = script.Parent:WaitForChild("Server")
local G = require(Parts:WaitForChild("State"))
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
-- moment were really dodged or ignored on their screen, so they don't count as unreported. (since: a roll's start,
-- for one the server judged a moment after it arrived: see special.judgeRoll. Only a little before it, so the gap
-- between rolls chained beside a wall isn't forgiven too.)
local function forgiveRecent(player, since)
	local from = since and since - 0.2 or os.clock() - 0.6
	for k = #unreported, 1, -1 do
		if unreported[k].player == player and unreported[k].at > from then table.remove(unreported, k) end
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
	normal = 2717658315279017, -- "Spire Conquered": beat the top floor's boss
	hard = 422135488993286, -- "Hard Conquered": beat the top floor's boss on Hard
	nightmare = 3894415564082485, -- "Nightmare Conquered": beat the top floor's boss on Nightmare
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

G.Players, G.RunService, G.Shared, G.FxRemote, G.flat, G.shop = Players, RunService, Shared, FxRemote, flat, shop
G.awardBadge = awardBadge
require(Parts.Saves) -- saved progress: loading, saving and the session lock
local addSouls, profiles, segDist = G.addSouls, G.profiles, G.segDist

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
	-- The belfry's, until their finished models are in.
	cogling = {
		{ "Cylinder", Vector3.new(0.8, 2.6, 2.6), Vector3.new(0, 0.2, 0), Color3.fromRGB(205, 160, 80), "Metal" },
		{ "Ball", Vector3.new(0.7, 0.7, 0.7), Vector3.new(0, 0.4, -0.6), Color3.fromRGB(255, 220, 120), "Neon" },
	},
	cuckoo = {
		{ "Block", Vector3.new(2.6, 3, 2.2), Vector3.new(0, -0.3, 0), Color3.fromRGB(110, 70, 45), "Wood" },
		{ "Ball", Vector3.new(1.5, 1.5, 1.5), Vector3.new(0, 0.6, -1.2), Color3.fromRGB(230, 190, 120), "SmoothPlastic" },
		{ "Block", Vector3.new(0.4, 0.3, 0.8), Vector3.new(0, 0.6, -2.1), Color3.fromRGB(255, 170, 60), "SmoothPlastic" },
	},
	soldier = {
		{ "Block", Vector3.new(2, 2.6, 1.4), Vector3.new(0, -0.2, 0), Color3.fromRGB(190, 60, 60), "SmoothPlastic" },
		{ "Block", Vector3.new(1.4, 1.6, 1.3), Vector3.new(0, 1.9, 0), Color3.fromRGB(240, 210, 180), "SmoothPlastic" },
		{ "Block", Vector3.new(1.2, 0.3, 0.3), Vector3.new(0, 0.2, 1), Color3.fromRGB(205, 160, 80), "Metal" },
	},
	automaton = {
		{ "Block", Vector3.new(7, 7, 5), Vector3.new(0, -0.5, 0), Color3.fromRGB(120, 90, 50), "Metal" },
		{ "Cylinder", Vector3.new(0.6, 5, 5), Vector3.new(0, 4.6, -0.8), Color3.fromRGB(240, 230, 200), "SmoothPlastic" },
		{ "Block", Vector3.new(0.3, 0.3, 2), Vector3.new(0, 4.6, -1.3), Color3.fromRGB(40, 30, 20), "Metal" },
	},
	-- The garden's, until their finished models are in. Thistle: a white seed puff on two stalk legs, its green seed
	-- head showing at the front.
	thistle = {
		{ "Ball", Vector3.new(2.8, 2.8, 2.8), Vector3.new(0, 1, 0), Color3.fromRGB(248, 248, 238), "Fabric" },
		{ "Ball", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 1, -0.95), Color3.fromRGB(150, 180, 105), "SmoothPlastic" },
		{ "Block", Vector3.new(0.3, 2.4, 0.3), Vector3.new(-0.5, -1.2, 0), Color3.fromRGB(110, 150, 80), "SmoothPlastic" },
		{ "Block", Vector3.new(0.3, 2.4, 0.3), Vector3.new(0.5, -1.2, 0), Color3.fromRGB(110, 150, 80), "SmoothPlastic" },
	},
	-- Thornback: a dark bramble ball with pale thorns bristling on top, a mossy snout and amber eyes at the front, on
	-- four stubby legs.
	thornback = {
		{ "Ball", Vector3.new(4.2, 3.6, 4.2), Vector3.new(0, 0.2, 0), Color3.fromRGB(92, 78, 52), "Grass" },
		{ "Ball", Vector3.new(1.8, 1.4, 1.6), Vector3.new(0, -0.2, -1.9), Color3.fromRGB(110, 150, 80), "Grass" },
		{ "Block", Vector3.new(0.4, 0.3, 0.2), Vector3.new(-0.55, 0.6, -2.05), Color3.fromRGB(255, 190, 70), "Neon" },
		{ "Block", Vector3.new(0.4, 0.3, 0.2), Vector3.new(0.55, 0.6, -2.05), Color3.fromRGB(255, 190, 70), "Neon" },
		{ "Block", Vector3.new(0.35, 1.4, 0.35), Vector3.new(-0.9, 2.1, 0.3), Color3.fromRGB(225, 215, 180), "SmoothPlastic" },
		{ "Block", Vector3.new(0.35, 1.4, 0.35), Vector3.new(0.9, 2.1, -0.3), Color3.fromRGB(225, 215, 180), "SmoothPlastic" },
		{ "Block", Vector3.new(0.35, 1.4, 0.35), Vector3.new(0, 2.2, 1.1), Color3.fromRGB(225, 215, 180), "SmoothPlastic" },
		{ "Block", Vector3.new(0.35, 1.4, 0.35), Vector3.new(0.2, 2.2, -0.8), Color3.fromRGB(225, 215, 180), "SmoothPlastic" },
		{ "Block", Vector3.new(0.8, 1.4, 0.8), Vector3.new(-1.2, -1.8, -1.1), Color3.fromRGB(70, 58, 40), "Wood" },
		{ "Block", Vector3.new(0.8, 1.4, 0.8), Vector3.new(1.2, -1.8, -1.1), Color3.fromRGB(70, 58, 40), "Wood" },
		{ "Block", Vector3.new(0.8, 1.4, 0.8), Vector3.new(-1.2, -1.8, 1.1), Color3.fromRGB(70, 58, 40), "Wood" },
		{ "Block", Vector3.new(0.8, 1.4, 0.8), Vector3.new(1.2, -1.8, 1.1), Color3.fromRGB(70, 58, 40), "Wood" },
	},
	-- Mourner: a veiled stone statue, its hands over its face at the front, two tears of light below them.
	mourner = {
		{ "Block", Vector3.new(2.4, 3.2, 2), Vector3.new(0, -0.9, 0), Color3.fromRGB(196, 198, 200), "Limestone" },
		{ "Ball", Vector3.new(2, 2, 2), Vector3.new(0, 1.4, 0), Color3.fromRGB(228, 228, 232), "Fabric" },
		{ "Block", Vector3.new(1.3, 0.7, 0.5), Vector3.new(0, 1.4, -0.95), Color3.fromRGB(180, 182, 186), "Limestone" },
		{ "Ball", Vector3.new(0.35, 0.35, 0.35), Vector3.new(-0.35, 0.8, -1.05), Color3.fromRGB(175, 220, 255), "Neon", "Tears" },
		{ "Ball", Vector3.new(0.35, 0.35, 0.35), Vector3.new(0.35, 0.8, -1.05), Color3.fromRGB(175, 220, 255), "Neon", "Tears" },
	},
	-- The Hedgewarden: a hulk of clipped hedge, its front plain from above: a rusted helm forward on top, a glowing
	-- lantern on its chest and long shears sticking out ahead; its back is bare hedge.
	warden = {
		{ "Block", Vector3.new(6, 5.6, 4.4), Vector3.new(0, 0.2, 0.2), Color3.fromRGB(80, 130, 70), "Grass", "Body" },
		{ "Ball", Vector3.new(3.4, 2.6, 3), Vector3.new(0, 2.6, 0.9), Color3.fromRGB(70, 118, 62), "Grass", "Body" },
		{ "Block", Vector3.new(2.6, 2.2, 2.4), Vector3.new(0, 3.1, -1.1), Color3.fromRGB(140, 92, 60), "CorrodedMetal", "Head" },
		{ "Block", Vector3.new(1.8, 0.3, 0.2), Vector3.new(0, 3.1, -2.35), Color3.fromRGB(30, 26, 24), "Metal", "Head" },
		{ "Ball", Vector3.new(1.4, 1.4, 1.4), Vector3.new(0, 0.6, -2.2), Color3.fromRGB(255, 200, 110), "Neon", "Lantern" },
		{ "Block", Vector3.new(0.35, 0.3, 7), Vector3.new(-0.5, 0.4, -5.6), Color3.fromRGB(200, 205, 210), "Metal", "Arm" },
		{ "Block", Vector3.new(0.35, 0.3, 7), Vector3.new(0.5, 0.4, -5.6), Color3.fromRGB(200, 205, 210), "Metal", "Arm" },
		{ "Block", Vector3.new(2.2, 0.5, 0.6), Vector3.new(0, 0.4, -2.3), Color3.fromRGB(90, 62, 40), "Wood", "Arm" },
		{ "Block", Vector3.new(1.4, 1.8, 1.4), Vector3.new(-1.5, -2.6, 0), Color3.fromRGB(60, 98, 54), "Grass", "LeftLeg" },
		{ "Block", Vector3.new(1.4, 1.8, 1.4), Vector3.new(1.5, -2.6, 0), Color3.fromRGB(60, 98, 54), "Grass", "RightLeg" },
	},
	-- The Heartwood: a white trunk with faint violet eyes in its bark, a ring of blossom round it (kept within its
	-- own radius, so it never hides a player), and at the top of the trunk a violet heart shut in by four bark
	-- shutters. When the heart opens they swing out (see openHeart in Server/Enemies) and the heart shows to the sky.
	heartwood = {
		{ "Block", Vector3.new(13, 0.6, 1.4), Vector3.new(0, -2.7, 0), Color3.fromRGB(205, 196, 176), "Wood" },
		{ "Block", Vector3.new(1.4, 0.6, 13), Vector3.new(0, -2.7, 0), Color3.fromRGB(205, 196, 176), "Wood" },
		{ "Block", Vector3.new(4.6, 7, 4.6), Vector3.new(0, -0.5, 0), Color3.fromRGB(232, 228, 214), "Wood", "Trunk" },
		{ "Block", Vector3.new(0.7, 0.35, 0.2), Vector3.new(-0.9, 1.2, -2.35), Color3.fromRGB(200, 150, 255), "Neon", "Eyes" },
		{ "Block", Vector3.new(0.7, 0.35, 0.2), Vector3.new(0.9, 1.2, -2.35), Color3.fromRGB(200, 150, 255), "Neon", "Eyes" },
		{ "Ball", Vector3.new(2.4, 2.4, 2.4), Vector3.new(0, 3.6, 0), Color3.fromRGB(200, 120, 255), "Neon", "Heart" },
		{ "Block", Vector3.new(2.3, 2.6, 2.3), Vector3.new(-1.15, 4.3, -1.15), Color3.fromRGB(214, 206, 188), "Wood", "ShutterFront" },
		{ "Block", Vector3.new(2.3, 2.6, 2.3), Vector3.new(-1.15, 4.3, 1.15), Color3.fromRGB(214, 206, 188), "Wood", "ShutterRight" },
		{ "Block", Vector3.new(2.3, 2.6, 2.3), Vector3.new(1.15, 4.3, 1.15), Color3.fromRGB(214, 206, 188), "Wood", "ShutterBack" },
		{ "Block", Vector3.new(2.3, 2.6, 2.3), Vector3.new(1.15, 4.3, -1.15), Color3.fromRGB(214, 206, 188), "Wood", "ShutterLeft" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(0, 3, -5.2), Color3.fromRGB(248, 222, 232), "Fabric", "Canopy" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(3.7, 3, -3.7), Color3.fromRGB(252, 236, 240), "Fabric", "Canopy" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(5.2, 3, 0), Color3.fromRGB(248, 222, 232), "Fabric", "Canopy" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(3.7, 3, 3.7), Color3.fromRGB(252, 236, 240), "Fabric", "Canopy" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(0, 3, 5.2), Color3.fromRGB(248, 222, 232), "Fabric", "Canopy" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(-3.7, 3, 3.7), Color3.fromRGB(252, 236, 240), "Fabric", "Canopy" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(-5.2, 3, 0), Color3.fromRGB(248, 222, 232), "Fabric", "Canopy" },
		{ "Ball", Vector3.new(3.6, 2.2, 3.6), Vector3.new(-3.7, 3, -3.7), Color3.fromRGB(252, 236, 240), "Fabric", "Canopy" },
	},
}

-- The pieces of a finished model that glow, by their name (an imported mesh can be named "<model>_<piece>"): they're
-- turned to Neon in this colour, and those with a light get a soft one. (The export bakes colour only.)
local GLOW_PIECES = {
	heartwood = { Heart = { Color3.fromRGB(200, 120, 255), 14 }, Eyes = { Color3.fromRGB(165, 125, 215) } }, -- (the eyes faint)
	mourner = { Tears = { Color3.fromRGB(175, 220, 255), 6 } },
	warden = { Lantern = { Color3.fromRGB(255, 200, 110), 10 } }, -- (the caged soul-lantern in its chest)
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

-- Lights up a finished model's glowing pieces (GLOW_PIECES). A model without them is left as it is.
local function glowPieces(kind, model)
	local pieces = GLOW_PIECES[kind]
	if not pieces then return end
	for _, p in ipairs(model:GetDescendants()) do
		local glow = p:IsA("BasePart") and (pieces[p.Name] or pieces[string.match(p.Name, "_(%w+)$") or ""])
		if glow then
			p.Material = Enum.Material.Neon
			p.Color = glow[1]
			if glow[2] and not p:FindFirstChildOfClass("PointLight") then
				local light = Instance.new("PointLight")
				light.Color = glow[1]
				light.Range = glow[2]
				light.Brightness = 1.2
				light.Shadows = true -- (so a heart shut behind its bark doesn't shine through it)
				light.Parent = p
			end
		end
	end
end

-- Builds a look as a model at cf, with an invisible "Core" part as its middle.
local function makeLook(kind, cf)
	local template = finishedModels and finishedModels:FindFirstChild(kind)
	if template then
		local model = template:Clone()
		model:PivotTo(cf)
		addGlow(kind, model.Core)
		glowPieces(kind, model)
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
		if l[6] then p.Name = l[6] end -- (a named piece: one the game moves or lights, such as the Heartwood's shutters)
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

-- Players' looks: "normal", "ghost" (down) or "hidden" (inside a body). The body they're wearing (BodyLook) is
-- never touched: it's what's seen while they're hidden.
local function rememberLook(character)
	for _, d in ipairs(character:GetDescendants()) do
		if (d:IsA("BasePart") or d:IsA("Decal")) and d:GetAttribute("BaseT") == nil and not d:FindFirstAncestor("BodyLook") then
			d:SetAttribute("BaseT", d.Transparency)
		end
	end
end
local function setLook(player, mode)
	local character = player.Character
	if not character then return end
	for _, d in ipairs(character:GetDescendants()) do
		local base = d:GetAttribute("BaseT")
		if d:FindFirstAncestor("BodyLook") then
			continue
		elseif base then
			d.Transparency = mode == "hidden" and 1 or mode == "ghost" and math.max(base, 0.65) or base
		elseif d:IsA("ParticleEmitter") and d.Name == "SkinDrips" then
			d.Enabled = mode ~= "hidden" -- (a gun skin's blood stops dripping while you're inside a body)
		end
	end
end

G.gameState, G.enemyFolder, G.dyingFolder, G.Y, G.tower, G.enemies = gameState, enemyFolder, dyingFolder, Y, tower, enemies
G.enemyBullets, G.outgoing, G.phantoms, G.twistIs, G.rootOf, G.runners = enemyBullets, outgoing, phantoms, twistIs, rootOf, runners
G.alivePlayers, G.fx, G.testSwitch, G.bulletAt, G.makeLook = alivePlayers, fx, testSwitch, bulletAt, makeLook
require(Parts.Enemies) -- enemies: spawning, moving and shooting
local damageEnemy, spawnEnemy, special, updateEnemy = G.damageEnemy, G.spawnEnemy, G.special, G.updateEnemy

G.ReplicatedStorage, G.TweenService, G.lootFolder, G.rememberLook, G.setLook = ReplicatedStorage, TweenService, lootFolder, rememberLook, setLook
require(Parts.Hearts) -- hearts, souls and the chest
local holdGun, souls = G.holdGun, G.souls

-- Possession ---------------------------------------------------------------------------
-- The spirit meter (Shared.SPIRIT): a possession costs spirit, and it fills with what your own gun does to enemies.
-- The exact amount is kept here (info[player].spirit); the Spirit attribute shows it rounded, set only when that
-- changes. Free possessions left (a new player's) are the SpiritFree attribute. Neither is saved.
local function setSpirit(player, pips)
	local i = info[player]
	if not i then return end
	i.spirit = Shared.spiritClamp(pips)
	local shown = Shared.spiritShown(i.spirit)
	if player:GetAttribute("Spirit") ~= shown then player:SetAttribute("Spirit", shown) end
end
local function spiritOf(player)
	return info[player] and info[player].spirit or 0
end
-- dealt health off enemy e by player's own gun (see damageEnemy): spirit for them, if they're in the run, up, and
-- not in a body as it lands (a shot fired before they went into one gives nothing).
function G.creditSpirit(player, dealt, e)
	if dealt <= 0 or typeof(player) ~= "Instance" or not player:IsA("Player") then return end
	if not player:GetAttribute("InRun") or player:GetAttribute("Down") or (player:GetAttribute("Body") or "") ~= "" then return end
	local gain = Shared.spiritGain(dealt, e.max, e.worth)
	if gain > 0 then setSpirit(player, spiritOf(player) + gain) end
end
-- Arriving on a new floor (see tower.landing).
function G.floorSpirit(player)
	setSpirit(player, Shared.spiritFloor(spiritOf(player)))
end
-- Pays for possessing enemy e (see Shared.spiritPay). False, with nothing spent, if they can't: the caller then
-- doesn't possess. Call it only once every other check has passed, just before special.possess.
function G.paySpirit(player, e)
	if not info[player] then return false end
	local free = player:GetAttribute("SpiritFree") or 0
	local ok, pips, left = Shared.spiritPay(spiritOf(player), free, e.def.mini and e.weak)
	if not ok then return false end
	setSpirit(player, pips)
	if left ~= free then player:SetAttribute("SpiritFree", left) end
	return true
end

local function wearBody(player, kind)
	local root = rootOf(player)
	if not root then return end
	setLook(player, "hidden")
	local look = makeLook(kind, root.CFrame)
	look.Name = "BodyLook"
	-- Rigged pieces stay on their Anim and Limb welds (so they can still walk); the rest weld to you. (A piece is
	-- rigged if it hangs on one, wherever the weld itself is kept: the belfry's rigs keep Anim in the Core.)
	local rigged = {}
	for _, w in ipairs(look:GetDescendants()) do
		if w:IsA("Weld") and (w.Name == "Anim" or w.Name == "Limb") and w.Part1 then rigged[w.Part1] = true end
	end
	for _, p in ipairs(look:GetDescendants()) do
		if p:IsA("BasePart") and not rigged[p] then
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

-- noLeap: going down (no Graftvine leap, see special.leftBody). onPurpose: the player's own LEAVE (the possess
-- remote), which clears no enemy bullets and gives only SPIRIT.leaveSafe of safety; a body that breaks keeps both.
-- Only a leave on purpose can leap: a body that breaks or wears out never does, so never spends spirit on one.
function G.eject(player, noLeap, onPurpose)
	local root = rootOf(player)
	player:SetAttribute("Body", "")
	player:SetAttribute("BodyHP", 0)
	if player.Character and player.Character:FindFirstChild("BodyLook") then
		player.Character.BodyLook:Destroy()
	end
	setLook(player, player:GetAttribute("Down") and "ghost" or "normal")
	setWalk(player)
	if root and not player:GetAttribute("Down") then
		-- Bursting out clears nearby enemy bullets (not leaving on purpose) and knocks enemies back a little.
		local now = workspace:GetServerTimeNow()
		if not onPurpose then
			for id, b in pairs(enemyBullets) do
				if ((bulletAt(b, now - b.t0) - root.Position) * flat).Magnitude < Shared.EJECT_RADIUS then
					enemyBullets[id] = nil
				end
			end
		end
		local reach = 10
		for _, e in ipairs(enemies) do
			if not e.dead and ((e.pos - root.Position) * flat).Magnitude < reach then
				damageEnemy(e, 4 * (player:GetAttribute("EjectPower") or 1))
			end
		end
		-- Soul Siphon cards heal you as you come out.
		local heal = player:GetAttribute("EjectHeal") or 0
		if heal > 0 then player:SetAttribute("HP", math.min(player:GetAttribute("MaxHP"), player:GetAttribute("HP") + heal)) end
		if onPurpose then
			-- ("leave", not "eject": the screens' eject clears their bullets. Its ring is the blast's real reach.)
			fx("leave", root.Position, reach)
			info[player].invulnUntil = math.max(info[player].invulnUntil, os.clock() + Shared.SPIRIT.leaveSafe)
		else
			fx("eject", root.Position, Shared.EJECT_RADIUS)
			info[player].invulnUntil = os.clock() + 1
		end
	end
	special.leftBody(player, noLeap or not onPurpose) -- (a Graftvine's leap into your graft: only when leaving on purpose)
end

-- Players ---------------------------------------------------------------------------
local function goDown(player)
	if player:GetAttribute("Body") ~= "" then G.eject(player, true) end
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

-- True if the hit landed: on their hearts or their body (or it would have, but for god mode). Not while the run is
-- over, they're down or out of the run, rolling, or just hit.
function G.hurtPlayer(player, amount)
	local i = info[player]
	local now = os.clock()
	if G.runOver or not player:GetAttribute("InRun") or not i or player:GetAttribute("Down") or now < i.invulnUntil or now < i.rollUntil then
		return false
	end
	if testSwitch("EnterTestGod") or player:GetAttribute("DevGod") then return true end -- test switch / dev mode: no damage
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
		return true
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
	return true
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
	player:SetAttribute("Belt", player:GetAttribute("Gun")) -- (just that one on the belt, see Belt)
	-- A full clip to start (see Clips).
	if info[player] then info[player].ammoGun, info[player].reloadEnd, info[player].stash, info[player].graftBody = nil, nil, nil, nil end
	player:SetAttribute("GraftReady", nil) -- (a Graftvine's gap, see special.leftBody)
	player:SetAttribute("ReloadEnd", nil)
	player:SetAttribute("TrickForm", nil)
	player:SetAttribute("RadLevel", nil)
	special.reset(player)
	player:SetAttribute("Down", false)
	player:SetAttribute("Flawless", nil)
	-- A run starts with SPIRIT.startPips, and a player who has never possessed anything (or the test switch
	-- EnterTestNewPlayer) with SPIRIT.freeFirst free possessions. Out of a run, both are empty. (Only a save that
	-- loaded can show they've never possessed: one that failed to load shows nothing, every run.)
	local inRun = player:GetAttribute("InRun") == true
	setSpirit(player, inRun and Shared.SPIRIT.startPips or 0)
	local newbie = testSwitch("EnterTestNewPlayer") == true or prof ~= nil and prof.loaded and not Shared.hasPossessed(player:GetAttribute("Collected"))
	player:SetAttribute("SpiritFree", inRun and newbie and Shared.SPIRIT.freeFirst or 0)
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

G.dungeon = dungeon
require(Parts.Props) -- props: the breakable and solid things in rooms
local buildProps, damageProp, partProp, props = G.buildProps, G.damageProp, G.partProp, G.props

-- Rooms ---------------------------------------------------------------------------------
-- Shuts a door (up out of the floor) or opens it. (Open doors wait under the floor, unseen: they'd show through the
-- gaps beside the corridors.) Its whole frame moves, so the portcullis bars welded to it go too; a door with a
-- ClosedT is that see-through while shut (the red glow behind the bars, see Builders/Doors).
local function moveDoor(door, closed)
	local y = closed and Shared.WALL_HEIGHT / 2 or -9
	TweenService:Create(door, TweenInfo.new(0.3), { CFrame = door.CFrame - Vector3.new(0, door.Position.Y - y, 0), Transparency = closed and (door:GetAttribute("ClosedT") or 0) or 1 }):Play()
end
local function setDoors(room, closed)
	for _, side in ipairs(room.doors) do
		local door = doorFolder:FindFirstChild(room.id .. "_" .. side)
		if door then moveDoor(door, closed) end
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
		local def = Shared.ENEMIES[kind]
		for _ = 1, Shared.spawnCount(def, wave[kind], Shared.DIFFICULTY[tower.tier].count, math.random()) do
			-- (A mini boss stands where a boss would, kept clear of props: see Props.)
			table.insert(list, { kind = kind, pos = def.mini and Vector3.new(room.x, Y, room.z - 14) or spawnSpot(room) })
			-- ...and is introduced like one.
			if def.mini then fx("boss", def.name, kind) end
		end
	end
	local spots = {}
	for _, s in ipairs(list) do table.insert(spots, s.pos) end
	fx("spawnmark", spots)
	local myRun = G.runId
	task.delay(0.9, function()
		if myRun ~= G.runId or rs.status ~= "fighting" then return end
		for _, s in ipairs(list) do
			local e = spawnEnemy(s.kind, room, s.pos)
			if e.def.mini then
				-- The boss bar, while it lives (see damageEnemy and killEnemy), and a moment before its first move.
				e.modeT = 1.6
				gameState:SetAttribute("BossMini", true)
				gameState:SetAttribute("BossName", e.def.name)
				gameState:SetAttribute("BossMax", math.ceil(e.max))
				gameState:SetAttribute("BossHP", math.ceil(e.hp))
			end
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
	-- Unscathed: everyone starts the fight unhit (see hurtPlayer and clearRoom). A ghost can't be hit, so not them.
	for _, p in ipairs(runners()) do
		p:SetAttribute("Flawless", not p:GetAttribute("Down") or nil)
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

G.remote, G.rooms, G.onboardingStep, G.runStep, G.stats, G.setWalk = remote, rooms, onboardingStep, runStep, stats, setWalk
G.revive, G.setDoors, G.moveDoor, G.spawnSpot = revive, setDoors, moveDoor, spawnSpot
require(Parts.Cards) -- upgrade cards

require(Parts.Tower) -- the tower: floors, landings and their stairs

require(Parts.Secrets) -- secrets: hidden rooms, stars and the shrine

G.doorFolder, G.START_SPOT, G.party, G.playerBullets, G.stopPhantoms, G.resetPlayer = doorFolder, START_SPOT, party, playerBullets, stopPhantoms, resetPlayer
G.applyRemix = applyRemix
require(Parts.Runs) -- a run's start and end, and enemies dying

G.lobby, G.wavesOf, G.nextWave, G.startFight = lobby, wavesOf, nextWave, startFight
require(Parts.Party) -- run servers, watching, and what lobbies hear of other servers
local checkRooms, updatePortals = G.checkRooms, G.updatePortals

-- Clips -----------------------------------------------------------------------------------
-- A gun with a clip (Shared.ATTACKS) holds that many trigger pulls, then reloads: by itself once it's empty,
-- or when the player's screen says it's reloading (Reload remote; it always does, so a shot lost to lag can't
-- leave the two counts apart). The screen runs the same clock and shows it; here it only turns away shots
-- that come too early (with a little slack for lag). Bodies' attacks never reload.
local clips = { remote = remote("Reload") }
function clips.startReload(player, i, attack)
	if attack.graze then return end -- (a Hummingbird never reloads: only grazes and its trickle fill it, see Guns)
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
	-- Revenant Blades: every blade this player has out comes flying home, hitting harder (everyone's screen too).
	local root = attack.recall and not player:GetAttribute("Down") and rootOf(player) -- (not a downed player's)
	if root then
		local now = workspace:GetServerTimeNow()
		for _, b in ipairs(playerBullets) do
			if b.owner == player and b.recall and not b.returning then
				Shared.recallBullet(b, root.Position, now)
				b.damage *= b.recall.mult
			end
		end
		fx("recall", player.UserId)
	end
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
	if not i or not clip or i.reloadEnd or i.ammoGun ~= gunId or i.ammo >= clip or not player:GetAttribute("InRun") or player:GetAttribute("Down") then return end
	clips.startReload(player, i, attack)
end)

-- Remotes ----------------------------------------------------------------------------------
G.ShootRemote, G.HitRemote, G.RollRemote, G.BlankRemote, G.PossessRemote, G.GoneRemote = ShootRemote, HitRemote, RollRemote, BlankRemote, PossessRemote, GoneRemote
G.outgoingShots, G.forgiveRecent, G.info, G.rayParams, G.toAudience, G.wearBody = outgoingShots, forgiveRecent, info, rayParams, toAudience, wearBody
G.clips, G.bulletBlocked = clips, bulletBlocked
require(Parts.Guns) -- the special guns
require(Parts.Belt) -- the gun belt and the Gun Racks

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
	-- A new character starts in its own body. (Out of one it was in: as leaving it, for a Graftvine's gap, but no leap.)
	if (player:GetAttribute("Body") or "") ~= "" then special.leftBody(player, true) end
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
			G.belt.give(player, value)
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
	elseif action == "trail" or action == "possess" or action == "skin" then
		-- Try on any trail, possession effect or gun skin, anywhere, for this session only ("none" wears nothing).
		local c = Shared.COSMETIC_BY_ID[type(value) == "string" and value or ""]
		if value == "none" or (c and table.find(Shared.STYLE_SLOTS[action], c)) then
			player:SetAttribute(({ trail = "DevTrail", possess = "DevPossessFx", skin = "DevGunSkin" })[action], value)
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

G.watching, G.onboarded, G.setupCharacter, G.DEV_USERS = watching, onboarded, setupCharacter, DEV_USERS
require(Parts.Cosmetics) -- cosmetics, Game Passes and the shop

G.phantomFolder = phantomFolder
require(Parts.Phantoms) -- the phantom crew
local updatePhantomStarter, updatePhantoms = G.updatePhantomStarter, G.updatePhantoms

-- Every frame ---------------------------------------------------------------------------------
-- The frame runs in stages (frame.*, made once), each in a guard of its own, as the lobby's refresh does on screens:
-- one that throws doesn't stop the rest, so the room checks still run and a room can still clear. A failure is
-- warned of with its stage, at most once every frame.WARN_EVERY seconds a stage, so one that recurs can't flood the
-- log. An enemy that throws frame.STRIKES frames in a row is taken out of the fight (a floor's boss, every frame for
-- frame.BOSS_STRIKE seconds); a bullet that throws is dropped.
local frame = { WARN_EVERY = 5, STRIKES = 3, BOSS_STRIKE = 2, warnedAt = {}, tickTime = 0 }
function frame.failed(stage, err)
	local now = os.clock()
	if now - (frame.warnedAt[stage] or -math.huge) >= frame.WARN_EVERY then
		frame.warnedAt[stage] = now
		warn("Enter: the server's frame failed at " .. stage .. ": " .. tostring(err))
	end
end
function frame.run(stage, f, ...)
	local ok, err = pcall(f, ...)
	if not ok then frame.failed(stage, err) end
end

-- Soul orbs drift to the nearest player close by, and count when they arrive: for every runner still up, so a
-- party doesn't split a run's souls (four players each earn what one would alone).
function frame.souls(dt, now)
	if #souls == 0 then return end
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
				for _, p in ipairs(alive) do addSouls(p, 1) end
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

-- An enemy that keeps failing is taken out of the fight as if it had left (no souls, nothing to possess), with one
-- warning naming its kind, so its room can still clear. A floor's boss can't just leave (its room clears only when
-- it's killed): it's killed, so a bug never costs the team the run, but with nobody's no-hit bonus paid for it.
-- (A mini boss's room clears by itself once it's gone.)
function frame.dropEnemy(e, err)
	if e.def and e.def.boss then
		warn("Enter: the boss " .. tostring(e.kind) .. " kept failing and was killed so the team gets the floor: " .. tostring(err))
		for _, p in ipairs(runners()) do p:SetAttribute("Flawless", nil) end
		local ok, killErr = pcall(G.killEnemy, e, false)
		if ok then return end
		warn("Enter: killing the failing boss failed too: " .. tostring(killErr))
	end
	e.dead = true
	warn("Enter: a " .. tostring(e.kind) .. " kept failing and was taken out of the fight: " .. tostring(err))
	if e.def and (e.def.boss or e.def.mini) then
		gameState:SetAttribute("BossName", "")
		gameState:SetAttribute("BossMini", nil)
	end
	if typeof(e.model) == "Instance" then e.model:Destroy() end
end
-- Each enemy in a guard of its own (e.fails: the frames in a row it has failed, since e.failSince). A floor's boss is
-- judged on time instead, frame.BOSS_STRIKE seconds of failing every frame: killing it hands out the floor.
function frame.enemies(dt, now)
	for _, e in ipairs(enemies) do
		if not e.dead then
			local ok, err = pcall(updateEnemy, e, dt, now)
			if ok then
				if e.fails then e.fails, e.failSince = nil, nil end
			else
				e.fails = (e.fails or 0) + 1
				e.failSince = e.failSince or now
				local out = e.fails >= frame.STRIKES
				if e.def and e.def.boss then out = now - e.failSince >= frame.BOSS_STRIKE end
				if out then frame.dropEnemy(e, err) else frame.failed("enemy " .. tostring(e.kind), err) end
			end
		end
	end
	for i = #enemies, 1, -1 do
		if enemies[i].dead then table.remove(enemies, i) end
	end
end

-- The players' bullets: stop at walls, hurt the first enemy they touch. (One bullet, number i in playerBullets.)
function frame.playerBullet(i, b, dt, now, serverNow)
	-- Wisp Seeker shots curve toward enemies; a Bone Boomerang (or a recalled Revenant Blade) comes back and is caught.
	local caught = false
	if b.home or b.boomerang or b.returning then
		local ownerRoot = b.owner and rootOf(b.owner)
		caught = Shared.guideBullet(b, serverNow, dt, enemies, ownerRoot and ownerRoot.Position)
	end
	local age = math.max(0, serverNow - b.t0) -- (a hanging shot waits where it was fired)
	local from = Vector3.new(b.lx or b.x, Y, b.lz or b.z)
	local to = Vector3.new(b.x + b.vx * age, Y, b.z + b.vz * age)
	local dead = caught or serverNow - (b.born or b.t0) > (b.life or Shared.PLAYER_BULLET_LIFE)
	-- A Revenant Blade sticks where it's flown as far as it goes.
	if b.recall and not dead and not b.stuck and not b.returning and serverNow - (b.born or b.t0) > b.recall.stick then
		Shared.stickBullet(b, to.X, to.Z, serverNow)
	end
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
			elseif b.recall then
				-- A Revenant Blade sticks in the wall it hits (just off it).
				Shared.stickBullet(b, hit.Position.X + hit.Normal.X * 0.4, hit.Position.Z + hit.Normal.Z * 0.4, serverNow)
				to = Vector3.new(b.x, Y, b.z)
			elseif b.wallSplit then
				-- A Gear Grinder's gear breaks into three where it hits.
				special.wallSplit(b, hit)
				dead = true
			elseif (b.bounce or 0) > 0 and Shared.bounceBullet(b, hit, serverNow) then
				-- Ricochet cards bounce it off instead.
				to = Vector3.new(b.x, Y, b.z)
			else
				dead = true
			end
		end
	end
	local by = special.gunner(b) -- (whose spirit meter its hits fill, if anyone's)
	for _, e in ipairs(enemies) do
		if not e.dead and not b.hits[e] and segDist(e.pos, from, to) < e.radius + b.radius then
			-- A Shield Knight's shield stops shots that hit its front (unless it's dazed, or it's the Hedgewarden with
			-- its guard down); only part of the damage gets through.
			if e.def.shield and now >= e.dazedUntil and not e.guardDown and Shared.hitsShield(b.vx, b.vz, e.face.X, e.face.Z) then
				if now - (e.lastBlockFx or 0) > 0.12 then
					e.lastBlockFx = now
					-- (Its kind and the enemy, so every screen shows it on the enemy: Shared.blockKind.)
					fx("block", e.pos + e.face * e.radius, Shared.blockKind(e.def), e.model)
				end
				-- (The block stands for this hit on screen: no hit flash for the part that gets through.)
				if e.def.shield > 0 then damageEnemy(e, b.damage * e.def.shield, by, true) end
				dead = true
				break
			end
			if b.graft then
				special.graft(b, e) -- (a Graftvine shot grafts the first enemy it hits: before the hit, which may weaken it)
				b.graft = nil
			end
			e.shotBy = typeof(b.owner) == "Instance" and b.owner or nil -- (whose shot style plays if it dies, see killEnemy)
			damageEnemy(e, b.damage, by)
			e.shotBy = nil
			if b.split then special.split(b, from, to, e) end -- (a Rose Window shard shatters)
			if b.chain then
				b.chain = nil -- (a Storm Coil bolt arcs on from the first enemy it hits, once)
				special.arc(b, e)
			end
			if b.swap then
				special.swapWith(b, e) -- (a Changeling shot trades places with the first enemy it hits, if it can)
				b.swap = nil
			end
			if b.pierce then
				b.hits[e] = true -- keeps going, but hits each enemy only once
			else
				if b.whirl then b.plantAt = e.pos end -- (a Whirligig seed that hits an enemy whirls round it)
				dead = true
				break
			end
		end
	end
	b.fx0, b.fz0 = from.X, from.Z -- (this frame's path, for special.clash)
	b.lx, b.lz = to.X, to.Z
	if dead then
		if b.puddle then special.addPuddle(b.owner, to) end -- (holy water leaves a puddle where it lands)
		if b.whirl then
			-- (A Whirligig seed becomes a whirl where it stops: a little back from a wall it hit.)
			local back = (to - from).Magnitude > 0.01 and (to - from).Unit * 0.6 or Vector3.zero
			special.addWhirl(b.owner, b.whirl, b.plantAt or to - back)
		end
		if b.kind == "crow" and typeof(b.owner) == "Instance" and not next(b.hits) then special.missCrow(b.owner, to) end
		table.remove(playerBullets, i)
	end
end
-- Each in a guard of its own: one that throws is dropped. (Any a bullet adds, a Rose Window's shards say, go on the
-- end, so the ones still to do keep their places.)
function frame.playerBullets(dt, now, serverNow)
	for i = #playerBullets, 1, -1 do
		local b = playerBullets[i]
		local ok, err = pcall(frame.playerBullet, i, b, dt, now, serverNow)
		if not ok then
			frame.failed("players' bullets", err)
			if playerBullets[i] == b then table.remove(playerBullets, i) end
		end
	end
end

-- Inside a Grave Brute, your roll is a charge that hurts what you hit. And rolls the server has still to judge
-- (special.judgeRoll), each in a guard of its own.
function frame.players(now)
	for player, i in pairs(info) do
		if i.rollPending then
			local ok, err = pcall(special.judgeRoll, player, i, now)
			if not ok then
				i.rollPending, i.heldHit = false, nil
				frame.failed("rolls", err)
			end
		end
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
end

-- Backup hit check. Each player's own screen decides when they're hit (so dodges feel fair), and the server
-- can't see exactly what they saw. But a bullet that goes right through the middle of a player, with no hit
-- reported soon after, is suspicious. A player who keeps doing that is treated as cheating, and from then on
-- the server counts their hits itself. (Rolling, just-hit and shield-blocked bullets never count; nor a roll the
-- server hasn't yet seen move, see special.judgeRoll.) "Right through the middle": within Shared.BACKUP_REACH both
-- of where the server sees them and of `ahead`, where their screen may already have them.
-- One enemy bullet b (id) against player p: true if it went through them (then no more for them this frame).
-- (b.near[p]: till when it's passed over for them. The Hit remote's, for a hit that couldn't count, ends
-- Shared.NEAR_HOLDS after they could be hit again; this check's own, once it's counted, never. Neither holds for a
-- suspect, so a hit spammed while they can't be hurt can't make bullets harmless to them.)
function frame.backupBullet(p, i, root, ahead, reach, shielded, id, b, now, serverNow, dt)
	local mark = not i.suspect and b.near and b.near[p]
	if (mark and now < mark) or special.pathGap(b, serverNow - b.t0, dt, root.Position) >= reach
		or (ahead and special.pathGap(b, serverNow - b.t0, dt, ahead) >= reach)
		or (shielded and Vector3.new(b.vx, 0, b.vz).Unit:Dot(root.CFrame.LookVector) < -0.35) then
		return false
	end
	if bulletBlocked(b, serverNow - b.t0) then
		-- It really stopped at a wall on everyone's screen: drop it here too.
		enemyBullets[id] = nil
	elseif i.suspect and i.rollPending then
		-- A roll of theirs still to be judged: the bullet waits for the verdict (special.judgeRoll), not hurting them
		-- and not gone. If the roll was a fake, it hurts them then.
		i.heldHit = true
		return false
	elseif i.suspect then
		-- (Gone for everyone only if it really hurt them, as a reported hit is: see the Hit remote.)
		if G.hurtPlayer(p, 1) then
			enemyBullets[id] = nil
			toAudience(GoneRemote, id)
		end
	else
		b.near = b.near or {}
		b.near[p] = math.huge
		table.insert(unreported, { id = id, b = b, player = p, at = now })
	end
	return true
end
function frame.backupCheck(dt, now, serverNow)
	if not (G.runActive and G.runMode ~= "phantom" and next(enemyBullets)) then return end
	for _, p in ipairs(alivePlayers()) do
		local i = info[p]
		local root, humanoid = rootOf(p)
		-- (Not in dev god mode: hits there never start the server's invulnerability, so it would misfire. A roll the
		-- server granted is skipped for its whole length; a doubted player's isn't granted till it's seen to move.)
		if i and root and now >= i.invulnUntil and now >= i.rollUntil and not p:GetAttribute("DevGod") then
			local body = p:GetAttribute("Body") or ""
			local shielded = body ~= "" and Shared.ATTACKS[Shared.ENEMIES[body].attack].shield
			-- (Once they're a suspect, the real hit radius, where the server sees them.)
			local reach = i.suspect and Shared.ENEMY_BULLET_RADIUS + Shared.PLAYER_RADIUS or Shared.BACKUP_REACH
			-- (The speed their own screen sends, no faster than the walk the server set: see Shared.leadVelocity.)
			local vx, vz = Shared.leadVelocity(root.AssemblyLinearVelocity.X, root.AssemblyLinearVelocity.Z, humanoid and humanoid.WalkSpeed)
			local ahead = not i.suspect and root.Position + Vector3.new(vx, 0, vz) * Shared.BACKUP_LEAD or nil
			for id, b in pairs(enemyBullets) do
				local ok, hit = pcall(frame.backupBullet, p, i, root, ahead, reach, shielded, id, b, now, serverNow, dt)
				if not ok then
					-- (A bullet that throws is dropped, for everyone.)
					frame.failed("backup hit check", hit)
					enemyBullets[id] = nil
					toAudience(GoneRemote, id)
				elseif hit then
					break
				end
			end
		end
	end
end
function frame.unreported(now)
	for k = #unreported, 1, -1 do
		local m = unreported[k]
		local i = info[m.player]
		-- (Not while a roll of theirs is still to be judged: one seen to move forgives them.)
		if now - m.at > 0.4 and not (i and i.rollPending) then
			table.remove(unreported, k)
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
end

-- Enemy bullets wear down the props they hit (each player's screen stops them there by itself). (One bullet b, id,
-- against the props fighting now.)
function frame.propBullet(id, b, liveProps, serverNow)
	local margin = Shared.ENEMY_BULLET_RADIUS * 0.5
	local p = bulletAt(b, serverNow - b.t0)
	for _, q in ipairs(liveProps) do
		if not q.dead and math.abs(p.X - q.x) < q.hx + margin and math.abs(p.Z - q.z) < q.hz + margin then
			enemyBullets[id] = nil
			-- (It's for you to set those off.)
			if q.kind ~= "barrel" and q.kind ~= "bell" and q.kind ~= "orb" and not Shared.PROPS[q.kind].yours then damageProp(q, Shared.PROP_ENEMY_HIT) end
			break
		end
	end
end
function frame.propWear(serverNow)
	local liveProps = {}
	for _, q in ipairs(props) do
		if not q.dead and q.solid and rooms[q.room.id] and rooms[q.room.id].status == "fighting" then table.insert(liveProps, q) end
	end
	if #liveProps == 0 then return end
	for id, b in pairs(enemyBullets) do
		local ok, err = pcall(frame.propBullet, id, b, liveProps, serverNow)
		if not ok then
			frame.failed("props and bullets", err)
			enemyBullets[id] = nil
			toAudience(GoneRemote, id)
		end
	end
end

-- This frame's new bullets, sent.
function frame.send()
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
end

-- Test switches (Studio only).
function frame.testSwitches()
	-- EnterGiveSouls: set to a number to give everyone that many souls.
	local gift = workspace:GetAttribute("EnterGiveSouls")
	if type(gift) == "number" and RunService:IsStudio() then
		workspace:SetAttribute("EnterGiveSouls", nil)
		for _, p in ipairs(Players:GetPlayers()) do addSouls(p, gift) end
	end
	-- EnterTestSpawn = "kind" spawns that enemy 12 studs north of the first runner, in whatever room they're in;
	-- EnterTestWeak = true weakens every enemy (ready to possess).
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
	-- EnterTestWin = true defeats the Keeper on the spot.
	if workspace:GetAttribute("EnterTestWin") and RunService:IsStudio() then
		for _, e in ipairs(enemies) do
			if not e.dead and e.def.boss then
				workspace:SetAttribute("EnterTestWin", nil)
				G.killEnemy(e, false)
			end
		end
	end
end

-- Possessed bodies wear out.
function frame.bodies(step)
	for _, p in ipairs(Players:GetPlayers()) do
		local body = p:GetAttribute("Body")
		if body and body ~= "" then
			local left = p:GetAttribute("BodyHP") - Shared.ENEMIES[body].decay * step * (twistIs("party") and 0.5 or 1) * (p:GetAttribute("DecayMult") or 1)
			p:SetAttribute("BodyHP", math.max(0, left))
			if left <= 0 then G.eject(p) end
		end
	end
end
-- Enemy bullets past their life.
function frame.oldBullets(serverNow)
	for id, b in pairs(enemyBullets) do
		if serverNow - b.t0 > Shared.ENEMY_BULLET_LIFE then enemyBullets[id] = nil end
	end
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	local run = frame.run
	run("souls", frame.souls, dt, now)
	run("enemies", frame.enemies, dt, now)
	run("phantoms", updatePhantoms, dt, now)
	run("crows", special.updateCrows, now)
	run("fields", special.updateFields, now)
	run("whirls", special.updateWhirls, now, dt)
	run("grazes", special.updateGraze, now, dt)
	run("grafts", special.updateGrafts)
	run("players' bullets", frame.playerBullets, dt, now, serverNow)
	run("bullet clashes", special.clash) -- co-op: teammates' bullets that meet burst
	run("players", frame.players, now)
	run("backup hit check", frame.backupCheck, dt, now, serverNow)
	run("unreported hits", frame.unreported, now)
	run("props and bullets", frame.propWear, serverNow)
	run("sending bullets", frame.send)

	frame.tickTime += dt
	if frame.tickTime >= 0.1 then
		-- selene: allow(shadowing)
		local step = frame.tickTime
		frame.tickTime = 0
		run("room checks", checkRooms)
		run("portals", updatePortals, step)
		run("phantom starter", updatePhantomStarter, step)
		run("test switches", frame.testSwitches)
		run("bodies wearing out", frame.bodies, step)
		run("old bullets", frame.oldBullets, serverNow)
	end
end)

G.resetRun()
gameState:SetAttribute("RunActive", false)
gameState:SetAttribute("RunMode", "")
