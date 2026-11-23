-- Enter, the player's side: the top-down camera, aiming, shooting, the dodge roll, every bullet on screen and
-- the HUD. Enemy bullets are moved and dodged here, and this script tells the server when one hits you.
-- Controls: WASD move, the mouse aims, hold left click to shoot, Space rolls, Q uses a blank,
-- E possesses a weakened (purple) enemy, or leaves the body you're in.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")

local Shared = require(ReplicatedStorage:WaitForChild("GShared"))
local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("GRemotes")
local ShootRemote = remotes:WaitForChild("Shoot")
local HitRemote = remotes:WaitForChild("Hit")
local RollRemote = remotes:WaitForChild("Roll")
local BlankRemote = remotes:WaitForChild("Blank")
local PossessRemote = remotes:WaitForChild("Possess")
local BulletRemote = remotes:WaitForChild("Bullets")
local GoneRemote = remotes:WaitForChild("BulletGone")
local FxRemote = remotes:WaitForChild("Fx")
local WatchRemote = remotes:WaitForChild("Watch")
local CardRemote = remotes:WaitForChild("Card")
local ReloadRemote = remotes:WaitForChild("Reload")
local gameState = ReplicatedStorage:WaitForChild("GState")
-- A place object this screen needs, waited for as always. One still missing after 10 s is named in a warning (once);
-- then an optional one is given up on (nil: the code using it copes without it) and any other is waited for as before.
-- (A missing parent passes nil on.)
local function placeChild(parent, name, optional)
	if not parent then return nil end
	local found = parent:WaitForChild(name, 10)
	if found then return found end
	warn("Enter screen: " .. parent:GetFullName() .. "." .. name .. " is missing from the place; " .. (optional and "carrying on without it" or "still waiting for it"))
	if optional then return nil end
	return parent:WaitForChild(name)
end
local dungeon = placeChild(workspace, "Dungeon")
local enemyFolder = placeChild(workspace, "Enemies")
local camera = workspace.CurrentCamera

-- Test switches: workspace attributes for testing that only ever work in Studio (each is described where used).
local function testSwitch(name)
	return RunService:IsStudio() and workspace:GetAttribute(name) or nil
end

-- Every-frame work runs in guarded pieces (stage.guard(name, pcall(piece, ...))), so one piece that keeps failing
-- stops only itself, never the camera, aiming or the rest of the screen. A failing piece warns with its name and the
-- error, at most once every 5 seconds. The frame loop's own pieces are stage.camera, stage.bullets... (near the end).
local stage = { warnedAt = {} }
function stage.guard(name, ok, err)
	if ok then return end
	local now = os.clock()
	if now - (stage.warnedAt[name] or -math.huge) >= 5 then
		stage.warnedAt[name] = now
		warn("Enter screen, " .. name .. " (every frame; the rest carries on): " .. tostring(err))
	end
end

-- The player's own settings (the ⚙ panel, under Settings): music and sound-effect volume (0 to 1), effects quality
-- (0 automatic, or 1 low, 2 medium, 3 high, held there) and calm (fewer screen flashes and less shaking). Every sound
-- plays in one of two SoundGroups, so the volumes reach all of them.
local prefs = { music = 1, sfx = 1, quality = 0, calm = false, assist = true, shake = 2 } -- (shake: 0 off, 1 low, 2 full)
prefs.effectsGroup = Instance.new("SoundGroup")
prefs.effectsGroup.Name = "Effects"
prefs.effectsGroup.Parent = game:GetService("SoundService")
prefs.musicGroup = Instance.new("SoundGroup")
prefs.musicGroup.Name = "Music"
prefs.musicGroup.Parent = game:GetService("SoundService")
function prefs.apply()
	prefs.effectsGroup.Volume = prefs.sfx
	prefs.musicGroup.Volume = prefs.music
end
prefs.apply() -- (a new SoundGroup starts at half volume)

-- Effects on weaker devices. Most players are on phones, many of them cheap, so the game watches its own frame rate
-- and picks an effects level: 3 is everything; 2 is lighter (fewer sparkles, casings and flying chunks, no halos round
-- trail shots); 1 is lightest (no sparkles or flash lights, short trails, few casings and chunks). It drops a level
-- after 3 slow seconds in a row (under 40 frames a second) and climbs back after 20 smooth ones (over 57). Someone who
-- has turned Roblox's graphics quality down by hand never gets more than that allows. Test switch EnterTestPerf = 1,
-- 2 or 3 holds it at that level.
local perf = { level = 3, slow = 0, smooth = 0, frames = 0, t = os.clock() }
-- The highest level the player's own graphics setting allows (Automatic: any, and the frame rate decides).
function perf.cap()
	local q = 0
	pcall(function() q = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value end)
	if q == 0 then return 3 end
	return q <= 3 and 1 or q <= 6 and 2 or 3
end
-- How many of something (sparkles a second, casings, chunks) to show at this level: all of them at 3, a mid share at
-- 2 (half unless given), a low share at 1 (a fifth unless given).
function perf.n(n, mid, low)
	local k = perf.level >= 3 and 1 or perf.level == 2 and (mid or 0.5) or (low or 0.2)
	return math.max(0, math.floor(n * k + 0.5))
end
function perf.tick()
	perf.frames += 1
	local now = os.clock()
	if now - perf.t < 1 then return end
	local fps = perf.frames / (now - perf.t)
	perf.frames, perf.t = 0, now
	local held = tonumber(testSwitch("EnterTestPerf")) or (prefs.quality > 0 and prefs.quality or nil)
	if held then
		perf.level = math.clamp(math.floor(held), 1, 3)
		return
	end
	perf.slow = fps < 40 and perf.slow + 1 or 0
	perf.smooth = fps > 57 and perf.smooth + 1 or 0
	local cap = perf.cap()
	if perf.slow >= 3 and perf.level > 1 then
		perf.level -= 1
		perf.slow = 0
	elseif perf.smooth >= 20 and perf.level < cap then
		perf.level += 1
		perf.smooth = 0
	end
	perf.level = math.min(perf.level, cap)
end
RunService.RenderStepped:Connect(function()
	stage.guard("effects level", pcall(perf.tick))
end)

-- No resetting your character during a run (you'd respawn up in the lobby, away from your team).
local function allowReset()
	for _ = 1, 10 do
		if pcall(function() game:GetService("StarterGui"):SetCore("ResetButtonCallback", player:GetAttribute("InRun") ~= true) end) then return end
		task.wait(0.5)
	end
end
player:GetAttributeChangedSignal("InRun"):Connect(allowReset)
task.spawn(allowReset)

local Y = Shared.BULLET_Y
local flat = Vector3.new(1, 0, 1)
local WHITE = Color3.new(1, 1, 1)
local DARK = Color3.fromRGB(16, 12, 22)
local PANEL = Color3.fromRGB(34, 28, 46)
local RED = Color3.fromRGB(240, 60, 85)
local GOLD = Color3.fromRGB(250, 200, 110)
local PURPLE = Color3.fromRGB(200, 140, 255)
local GHOST = Color3.fromRGB(120, 255, 150)
local ENEMY_BULLET = Color3.fromRGB(255, 70, 120)

local function getRoot()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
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

-- Sounds (free Creator Store sounds, reused from the other prototypes) -------------------
local SOUNDS = {
	shoot = { id = 115842676995967, volume = 0.22, speed = 2.2 },
	hurt = { id = 96795857757261, volume = 0.7, speed = 1.8 },
	ehit = { id = 106623224876186, volume = 0.35, speed = 1.3 },
	edie = { id = 94978851787238, volume = 0.45, speed = 1.8 },
	roll = { id = 138409154614452, volume = 0.5, speed = 0.7 },
	blank = { id = 94978851787238, volume = 0.8, speed = 0.6 },
	possess = { id = 130018094603454, volume = 0.5, speed = 1.4 },
	door = { id = 94978851787238, volume = 0.4, speed = 0.9 },
	pickup = { id = 130378474223829, volume = 0.8 },
	boss = { id = 1846902548, volume = 0.6 },
	victory = { id = 130378474223829, volume = 0.9, speed = 0.75 },
	weak = { id = 138409154614452, volume = 0.6, speed = 1.6 },
	soul = { id = 130378474223829, volume = 0.3, speed = 2.4 },
	nospirit = { id = 94978851787238, volume = 0.35, speed = 0.45 }, -- too little spirit to possess: the ward's sound, dull and low
	reload = { id = 117963160131194, volume = 0.6 }, -- (1 second long; sped up or slowed to fit each gun's reload)
	caw = { id = 9118066964, volume = 0.5 }, -- a crow joins your flock (Pro Sound Effects raven)
	crowdive = { id = 9118066003, volume = 0.45 }, -- ...and dives, played sharper
	-- A bell tolls ("Church Bell Toll" by Daily Sounds, 6 s, a clean single toll). solo: a new toll fades out the one
	-- still ringing; cut: seconds before it fades away, so tolls in a row stay clean instead of piling up.
	toll = { id = 87058958593472, volume = 0.6, solo = true, cut = 2.5 },
	ding = { id = 9120288772, volume = 0.45, speed = 0.55 }, -- a shot rings a bell (Pro Sound Effects tuning fork, pitched down)
	-- Deaths, by what the enemy is made of (Shared.DEATH_SOUNDS; all Pro Sound Effects).
	dieBone = { id = 9113542694, volume = 0.55, speed = 1.15 }, -- "Bone Cracks 16": dry, crackly
	dieFire = { id = 9114463219, volume = 0.5, speed = 1.3, cut = 0.8 }, -- "Flame Licks 8": a flame whooshing out
	dieGhoul = { id = 9114628321, volume = 0.45, speed = 1.25, cut = 0.9 }, -- "Goliath Vocal 17": a deep growl, cut short
	dieGhost = { id = 9125442175, volume = 0.45, speed = 1.35, cut = 1 }, -- "Cloth Whooshes 9": a soft, whomping hiss
	dieMetal = { id = 9116669163, volume = 0.45, speed = 1.1 }, -- "Metal Impact 6": a hard clang
	dieStone = { id = 9118588165, volume = 0.55 }, -- "Rock Drop 10": a rock dropping and breaking
	dieMagic = { id = 9120288772, volume = 0.4, speed = 1.5 }, -- the tuning fork, high: a bright chime
	-- A shot stopped by a shield or stone (the "block" effect): death sounds, pitched and cut short. A shield that let
	-- part through clanks low and dull; one that let nothing through rings a bright ting; stone cracks sharp.
	clank = { id = 9116669163, volume = 0.55, speed = 0.75, cut = 0.16, fade = 0.1 },
	ting = { id = 9116669163, volume = 0.5, speed = 1.7, cut = 0.14, fade = 0.1 },
	crack = { id = 9118588165, volume = 0.55, speed = 1.6, cut = 0.14, fade = 0.1 },
	-- The hit that makes an enemy possessable (weakMoment): the same rock breaking, lower and louder, under "weak".
	snap = { id = 9118588165, volume = 0.75, speed = 1.15, cut = 0.22, fade = 0.12 },
	-- One beat of the low-health heartbeat (played twice, "lub-dub"): "Acoustic Whomps 6", a boomy thump.
	thump = { id = 9113042060, volume = 0.55 },
	-- Guns with a shot sound of their own (GUN_SOUNDS; all Pro Sound Effects). fade: seconds to fade out after cut.
	zapShot = { id = 9116279339, volume = 0.4, speed = 1.1 }, -- Storm Coil: "Lightning Flashes Quick Electrical Bursts 52"
	zap = { id = 9114277757, volume = 0.35, speed = 1.2, cut = 0.45, fade = 0.3 }, -- ...and its arcs: "Electric Zaps 12"
	nailShot = { id = 9117052716, volume = 0.45, speed = 1.1, cut = 0.16, fade = 0.1 }, -- Coffin Nailer: "Nail Gun Pneumatic Air Bursts 4", one burst of it
	spray = { id = 9113044832, volume = 0.22, speed = 1.1 }, -- Holy Water Sprayer: "Aerosol Spray 12"
	swing = { id = 9120972444, volume = 0.45 }, -- Censer Flail: "Wood Whoosh Slicing Air Quick Swings 1"
	lanceShot = { id = 9120730097, volume = 0.4, speed = 1.3, cut = 0.5, fade = 0.4 }, -- Grave Lance: "Whoosh Impact 3"
	rattle = { id = 9116361236, volume = 0.3 }, -- Bone Gatling: "Machine Gun Bursts 12"
	-- A clock's tick (time stopping, the great clock's cranks): "Nail Gun Clicking 1", one click of it, pitched up.
	tick = { id = 9117048518, volume = 0.5, speed = 1.5, cut = 0.12, fade = 0.08 },
	chime = { id = 9116394545, volume = 0.3, cut = 0.5, fade = 0.4 }, -- Starcaller: "Magic Glows Soft Clusters Of Chiming Hits 1"
	wisp = { id = 9125442175, volume = 0.35, cut = 0.35, fade = 0.25 }, -- Wisp Seeker: "Cloth Whooshes 9", high and short
	throw = { id = 9120972321, volume = 0.4, speed = 1.25 }, -- Bone Boomerang: "Wood Whoosh Slicing Air Quick Swings 4"
	flame = { id = 9114463219, volume = 0.4, cut = 0.4, fade = 0.3 }, -- Lich's Lantern: "Flame Licks 8", a quick whoosh of fire
	pistolShot = { id = 9114715019, volume = 0.22, speed = 1.15, cut = 0.22, fade = 0.12 }, -- Pistol: "Gun Live Ammunition 202" (a 9mm), one shot of it
	goo = { id = 9117284026, volume = 0.22, speed = 1.7, cut = 0.16, fade = 0.08 }, -- Ecto Repeater: "Penguins Flop Watery Splatting Impacts 7", a wet smack
	boneBlast = { id = 9113960605, volume = 0.4, speed = 1.2, cut = 0.35, fade = 0.2 }, -- Bone Buster: "Cracky Punch 6", a bone breaking
	soulSpark = { id = 9116394876, volume = 0.22, speed = 2.2, cut = 0.16, fade = 0.12 }, -- Soul Charger: "Magic Glows Soft Clusters Of Chiming Hits 2", very high and short
	soulBlast = { id = 9120694154, volume = 0.5, speed = 0.9, cut = 0.9, fade = 0.4 }, -- ...fully charged: "Whoosh Burst 1", air release and deep impacts
	heartShot = { id = 9114079968, volume = 0.4, speed = 1.9, cut = 0.14, fade = 0.08 }, -- Heartbeat Revolver: "Dinosaur Footsteps Boomy Thumps 6", sped up to a quick thud
	tear = { id = 9120507515, volume = 0.4, speed = 1.3, cut = 0.25, fade = 0.12 }, -- Two-Faced Revolver, weeping: "Water Drip Cu Single Drips 3"
	wail = { id = 9114170094, volume = 0.3, speed = 1.2, cut = 0.5, fade = 0.3 }, -- ...wailing: "Dream Weirdness Constant 6" (filed under Ghosts: screeching wails)
	grind = { id = 9116944809, volume = 0.35, speed = 1.3, cut = 0.4, fade = 0.25 }, -- Gear Grinder: "Mole Drill Gears 6", metal whine and clanking
	bladeThrow = { id = 9113617992, volume = 0.35, speed = 1.6, cut = 0.25, fade = 0.12 }, -- Revenant Blades: "Buggy Whip Swish 9", thin and quick
	glassShot = { id = 9114592716, volume = 0.22, speed = 1.5, cut = 0.35, fade = 0.2 }, -- Rose Window: "Glass Breaks 10"
	tube = { id = 9116897188, volume = 0.5, speed = 0.55, cut = 0.5, fade = 0.3 }, -- Meteor Mortar: "Metal Thunk 23", low: a shell leaving its tube
}
task.spawn(function()
	local list = {}
	for _, s in pairs(SOUNDS) do
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxassetid://" .. s.id
		table.insert(list, sound)
	end
	-- (And the shot styles' bursts and the heart monitor's traces: a particle image is only fetched the first time
	-- one's shown, so the first beats of a streak would draw nothing.)
	local images = table.clone(Shared.RAD.ecg)
	for _, c in ipairs(Shared.TRAILS) do
		if c.burst then table.insert(images, c.burst) end
	end
	for _, id in ipairs(images) do
		local decal = Instance.new("Decal")
		decal.Texture = "rbxassetid://" .. id
		table.insert(list, decal)
	end
	pcall(function() ContentProvider:PreloadAsync(list) end)
end)
local function playSound(name, speed)
	local s = SOUNDS[name]
	if not s then return end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://" .. s.id
	sound.Volume = s.volume
	sound.PlaybackSpeed = speed or s.speed or 1
	sound.SoundGroup = prefs.effectsGroup
	sound.Parent = SoundService
	if s.solo and s.current and s.current.Parent then
		local old = s.current
		TweenService:Create(old, TweenInfo.new(0.15), { Volume = 0 }):Play()
		task.delay(0.2, function() old:Destroy() end)
	end
	if s.solo then s.current = sound end
	sound:Play()
	sound.Ended:Connect(function() sound:Destroy() end)
	-- (One that never loads never ends either: gone after a while all the same.)
	task.delay(8, function()
		if sound.Parent and not sound.IsPlaying then sound:Destroy() end
	end)
	if s.cut then
		task.delay(s.cut, function()
			if sound.Parent then TweenService:Create(sound, TweenInfo.new(s.fade or 0.8), { Volume = 0 }):Play() end
		end)
	end
end
-- Hit sounds share one limit (Shared.newLimiter): about 18 a second over everything, 4 at once, so four fast guns on
-- one enemy don't stack into noise. (Every hit sound uses it, plain and blocked; not the turning-weak crack, which
-- must always play.)
local hitSounds = Shared.newLimiter(18, 4)
local function hitSound(name, speed)
	if Shared.limiterTake(hitSounds, os.clock()) then playSound(name, speed) end
end

-- A gun's shot sound (GUN_SOUNDS): every gun has its own; anything else that fires (a possessed body) uses the shared
-- "shoot". every: at most one every this many seconds (the Bone Gatling's rattle already has several shots in it);
-- speed: pitched for this gun; big: the sound of a fully charged shot; no sound at all for the Crow Caller (its crow's
-- dive caw is the shot).
local GUN_SOUNDS = {
	pistol = { "pistolShot" }, repeater = { "goo" }, buster = { "boneBlast" }, charger = { "soulSpark", big = "soulBlast" }, rad = { "heartShot" },
	trick = { "tear" }, trick_shotgun = { "wail" },
	storm = { "zapShot" }, nailer = { "nailShot" }, holy = { "spray" }, censer = { "swing" }, lance = { "lanceShot" }, vulcan = { "rattle", every = 0.45 },
	secondhand = { "tick", speed = 1.9 }, gear = { "grind" }, revenant = { "bladeThrow" },
	starcaller = { "chime", speed = 1.3 }, rose = { "glassShot" }, seeker = { "wisp", speed = 1.8 }, boomerang = { "throw" },
	lantern = { "flame", speed = 1.6 }, blunderbell = { "ding", speed = 0.42 }, mortar = { "tube" }, crow = {},
	whirligig = { "throw", speed = 1.7 }, changeling = { "wail", speed = 1.7 }, hummingbird = { "bladeThrow", speed = 2.3 }, graft = { "wisp", speed = 1.2 },
}
local function shotSound(id, big)
	local g = GUN_SOUNDS[id]
	if not g then
		playSound("shoot", big and 0.7 or 1.4)
		return
	end
	local now = os.clock()
	if g.every and now - (g.last or 0) < g.every then return end
	g.last = now
	if g[1] then playSound(big and g.big or g[1], g.speed) end
end

-- GUI helpers ------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "EnterHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end
-- (On a phone, scaled text never shrinks below 13 where its box has room for it, or the small screen makes it
-- unreadable. Not on a PC, where long one-line labels like the controls hint need to shrink to fit.)
local phoneText = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local function text(parent, props)
	local l = make("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextScaled = true }, parent)
	for k, v in pairs(props) do l[k] = v end
	if phoneText and l.TextScaled and l.Size.Y.Scale == 0 and l.Size.Y.Offset >= 16 and not l:FindFirstChildOfClass("UITextSizeConstraint") then
		make("UITextSizeConstraint", { MinTextSize = 13 }, l)
	end
	return l
end
local function round(inst, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, inst)
end

-- The HUD lives in one table to keep the number of local names down.
-- (The read card's, made with Things to read further down, but used by the effects before then.)
-- (possessedUntil: when your "You possessed ...!" toast ends, so a room's "cleared!" waits for it: see "clear".)
local hud = { hearts = {}, read = nil :: any, readCard = nil :: any, readClose = nil :: any, gardenFreed = nil :: any, possessedUntil = 0, loadingSince = nil :: any }

-- Hearts and blanks, top left.
hud.heartRow = make("Frame", { Position = UDim2.new(0, 20, 0, 60), Size = UDim2.new(0, 400, 0, 36), BackgroundTransparency = 1 }, gui)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }, hud.heartRow)
hud.blanks = text(gui, { Position = UDim2.new(0, 22, 0, 100), Size = UDim2.new(0, 300, 0, 22), Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(150, 210, 255), TextStrokeTransparency = 0.3 })
hud.gun = text(gui, { Position = UDim2.new(0, 22, 0, 126), Size = UDim2.new(0, 360, 0, 20), Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 230, 120), TextStrokeTransparency = 0.3 })
hud.souls = text(gui, { Position = UDim2.new(0, 22, 0, 150), Size = UDim2.new(0, 300, 0, 20), Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(120, 255, 220), TextStrokeTransparency = 0.3 })
-- Shown during a fight while you haven't been hit yet, and for a moment in grey when a hit loses the bonus
-- (hud.noHitLost: until when). (In a run, the gun belt's strip sits under your gun and these move down below it.)
hud.flawless = text(gui, { Position = UDim2.new(0, 22, 0, 220), Size = UDim2.new(0, 300, 0, 20), Text = "◆ No hits = +1 max heart", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, TextStrokeTransparency = 0.3, Visible = false })
hud.noHitLost = 0
-- A tutorial tip that's just been shown makes its button glow (phones) or the wards line (otherwise) until it's
-- next pressed (see Roll and ward tips).
hud.glow = { roll = false, ward = false }
-- The upgrade cards you've picked this run.
hud.cardList = text(gui, { Position = UDim2.new(0, 22, 0, 246), Size = UDim2.new(0, 330, 0, 80), TextScaled = false, TextSize = 15, TextWrapped = true, Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Color3.fromRGB(205, 175, 255), TextStrokeTransparency = 0.4 })

function hud.heart(i)
	local back = text(hud.heartRow, { Size = UDim2.new(0, 34, 0, 34), Text = "♥", TextColor3 = Color3.fromRGB(70, 55, 80), LayoutOrder = i, TextStrokeTransparency = 0.4 })
	local clip = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, ClipsDescendants = true }, back)
	text(clip, { Size = UDim2.new(0, 34, 0, 34), Text = "♥", TextColor3 = RED })
	return { back = back, clip = clip }
end

-- Inside a body: which one, its attack, and how long it lasts.
hud.body = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -48), Size = UDim2.new(0, 340, 0, 70), BackgroundColor3 = PANEL, BackgroundTransparency = 0.15, Visible = false }, gui)
round(hud.body, 12)
make("UIStroke", { Color = PURPLE, Thickness = 2, Transparency = 0.3 }, hud.body)
hud.bodyName = text(hud.body, { Position = UDim2.new(0, 12, 0, 6), Size = UDim2.new(1, -24, 0, 24), Text = "", TextColor3 = PURPLE })
hud.bodyTrack = make("Frame", { Position = UDim2.new(0, 12, 0, 34), Size = UDim2.new(1, -24, 0, 12), BackgroundColor3 = Color3.fromRGB(60, 50, 75), BorderSizePixel = 0 }, hud.body)
round(hud.bodyTrack, 6)
hud.bodyFill = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = PURPLE, BorderSizePixel = 0 }, hud.bodyTrack)
round(hud.bodyFill, 6)
hud.bodyHint = text(hud.body, { Position = UDim2.new(0, 12, 0, 50), Size = UDim2.new(1, -24, 0, 16), Text = "[E] leave the body early", TextColor3 = Color3.fromRGB(180, 170, 200) })

-- Your spirit (Shared.SPIRIT), bottom centre just above the body panel: a diamond a pip, filling purple from the bottom
-- up (see hud.spiritUpdate). Each pip: its dark diamond with a light outline (edge), the fill (clipped to how full it
-- is), a white flash for when it's spent, and a scale for its pop. The row sits on a dark plate, so it reads on a
-- bright floor or the red carpet: 24 px diamonds, 4 apart, on a 92 by 32 plate, 6 px above the PC body panel. (On
-- phones it's moved 40 px left, clear of the aim stick's ring and its label: see hud.spiritUpdate.)
hud.spirit = { pips = {}, last = nil :: number?, lastBody = "", since = 0, shakeUntil = 0, dropAt = -10, held = false,
	frame = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -124), Size = UDim2.new(0, Shared.SPIRIT.maxPips * 28 + 8, 0, 32), BackgroundColor3 = PANEL, BackgroundTransparency = 0.15, Visible = false }, gui) }
round(hud.spirit.frame, 10)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4) }, hud.spirit.frame)
for i = 1, Shared.SPIRIT.maxPips do
	local back = text(hud.spirit.frame, { Size = UDim2.new(0, 24, 0, 24), Text = "◆", TextColor3 = Color3.fromRGB(40, 30, 55), LayoutOrder = i })
	local edge = make("UIStroke", { Color = Color3.fromRGB(235, 225, 255), Thickness = 2 }, back)
	local clip = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, ClipsDescendants = true }, back)
	local fill = text(clip, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(0, 24, 0, 24), Text = "◆", TextColor3 = PURPLE })
	local flash = text(back, { Size = UDim2.new(1, 0, 1, 0), Text = "◆", TextColor3 = WHITE, TextTransparency = 1, ZIndex = 2 })
	hud.spirit.pips[i] = { back = back, edge = edge, clip = clip, fill = fill, flash = flash, scale = make("UIScale", {}, back) }
end

-- The boss's health, top centre.
hud.boss = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56), Size = UDim2.new(0.45, 0, 0, 50), BackgroundTransparency = 1, Visible = false }, gui)
make("UISizeConstraint", { MaxSize = Vector2.new(520, 50) }, hud.boss) -- (narrower on a phone, clear of the hearts)
hud.bossName = text(hud.boss, { Size = UDim2.new(1, 0, 0, 22), Text = "", TextColor3 = GHOST, TextStrokeTransparency = 0.2 })
hud.bossTrack = make("Frame", { Position = UDim2.new(0, 0, 0, 28), Size = UDim2.new(1, 0, 0, 14), BackgroundColor3 = Color3.fromRGB(40, 30, 50), BorderSizePixel = 0 }, hud.boss)
round(hud.bossTrack, 6)
hud.bossFill = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = GHOST, BorderSizePixel = 0 }, hud.bossTrack)
round(hud.bossFill, 6)
-- (The mini boss's has a notch where it kneels, as its own bar does: BossWeakAt. A boss's has none.)
hud.bossNotch = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.4, 0, 0.5, 0), Size = UDim2.new(0, 3, 1, 6), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Visible = false }, hud.bossTrack)
make("UIStroke", { Color = DARK, Thickness = 1 }, hud.bossNotch)

-- Big centre banner, and a smaller toast above it.
hud.banner = text(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.3, 0), Size = UDim2.new(0.94, 0, 0, 80), Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0.1, TextStrokeColor3 = DARK, Text = "", Visible = false, ZIndex = 3 })
make("UISizeConstraint", { MaxSize = Vector2.new(760, 80) }, hud.banner) -- (as wide as a phone allows, up to 760)
hud.bannerScale = make("UIScale", {}, hud.banner)
hud.sub = text(hud.banner, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.new(0.84, 0, 0, 24), Text = "", TextStrokeTransparency = 0.3, ZIndex = 3 })
hud.toast = text(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.17, 0), Size = UDim2.new(0.9, 0, 0, 34), Text = "", TextColor3 = GOLD, TextStrokeTransparency = 0.2, Visible = false, ZIndex = 3 })
make("UISizeConstraint", { MaxSize = Vector2.new(600, 34) }, hud.toast)
hud.bannerToken, hud.toastToken = 0, 0

-- (Words stay up long enough to read: at least a second plus a twentieth a letter, so a long clue or hint isn't gone
-- before it's read, whatever time the caller asked for.)
function hud.readTime(seconds, words)
	return math.max(seconds or 2, 1 + #words * 0.05)
end
function hud.showBanner(words, color, seconds, sub)
	seconds = hud.readTime(seconds, words .. (sub or ""))
	hud.bannerToken += 1
	local token = hud.bannerToken
	hud.banner.Text = words
	hud.banner.TextColor3 = color or WHITE
	hud.sub.Text = sub or ""
	hud.banner.Visible = true
	hud.bannerScale.Scale = 1.5
	TweenService:Create(hud.bannerScale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(seconds or 2, function()
		if token == hud.bannerToken then hud.banner.Visible = false end
	end)
end
-- Boss intros: black bars slide in at the top and bottom of the screen for a moment, like a film.
hud.bars = {}
for i, edge in ipairs({ 0, 1 }) do
	hud.bars[i] = make("Frame", { AnchorPoint = Vector2.new(0, edge), Position = UDim2.fromScale(0, edge), Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 3 }, gui)
end
function hud.letterbox(seconds)
	for _, bar in ipairs(hud.bars) do
		TweenService:Create(bar, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.new(1, 0, 0.09, 0) }):Play()
	end
	task.delay(seconds, function()
		for _, bar in ipairs(hud.bars) do
			TweenService:Create(bar, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = UDim2.new(1, 0, 0, 0) }):Play()
		end
	end)
end
-- Down to your last heart: a heartbeat, and red at the edges of the screen pulsing with it (fainter with calmer
-- effects). Four strips, each fading inward, make the red edge.
hud.danger = {}
for _, side in ipairs({ { 0, 0, 1, 0.16, 90 }, { 0, 0.84, 1, 0.16, -90 }, { 0, 0, 0.1, 1, 0 }, { 0.9, 0, 0.1, 1, 180 } }) do
	local f = make("Frame", { Position = UDim2.fromScale(side[1], side[2]), Size = UDim2.fromScale(side[3], side[4]), BackgroundColor3 = RED, BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = 2 }, gui)
	make("UIGradient", { Rotation = side[5], Transparency = NumberSequence.new(0, 1) }, f)
	table.insert(hud.danger, f)
end
task.spawn(function()
	while true do
		local hp, max = player:GetAttribute("HP") or 0, player:GetAttribute("MaxHP") or 0
		local low = player:GetAttribute("InRun") == true and not player:GetAttribute("Down") and hp > 0 and hp <= 2 and max > 2
		if low then
			playSound("thump", 0.85)
			task.delay(0.16, function() playSound("thump", 1) end)
			for _, f in ipairs(hud.danger) do
				f.BackgroundTransparency = prefs.calm and 0.8 or 0.45
				TweenService:Create(f, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
			end
		end
		task.wait(low and 0.95 or 0.3)
	end
end)

-- What a teleport shows while the next server loads (Roblox carries it across).
function hud.loadingScreen(words)
	local screen = Instance.new("ScreenGui")
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 100
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(10, 8, 16)
	back.Parent = screen
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.new(0.8, 0, 0, 60)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = GOLD
	label.Text = words
	label.Parent = back
	pcall(function() game:GetService("TeleportService"):SetTeleportGui(screen) end)
end
-- tutorial: a tutorial tip (true, or a function called just as its turn comes: it returns true if the tip's moment
-- is still on, or else the tip is skipped), or "must" for a message that must be read (see hud.mustToast). Nothing
-- ordinary replaces either while it's up (hud.held says which is up): tutorial tips wait their turn, must-show ones
-- wait behind a must-show one, and an ordinary toast waits in one slot (the newest wins; dropped if it's waited
-- over 2 s, so it isn't shown late). A must-show toast never waits behind a tutorial tip: it ends it at once.
hud.held, hud.tutorialQueue, hud.mustQueue, hud.toastWaiting = nil :: any, {}, {}, nil :: any
function hud.showToast(words, color, seconds, tutorial)
	local must = tutorial == "must"
	if hud.held == "must" or (hud.held == "tutorial" and not must) then
		local entry = { words = words, color = color, seconds = seconds, tutorial = tutorial, at = os.clock() }
		if must then
			table.insert(hud.mustQueue, entry)
		elseif tutorial then
			table.insert(hud.tutorialQueue, entry)
		else
			hud.toastWaiting = entry
		end
		return
	end
	if type(tutorial) == "function" and not tutorial() then
		hud.nextToast() -- (its moment has passed: skipped, and the next in line has its turn)
		return
	end
	seconds = hud.readTime(seconds, words)
	hud.toastToken += 1
	local token = hud.toastToken
	hud.toast.Text = words
	hud.toast.TextColor3 = color or GOLD
	hud.toast.Visible = true
	hud.held = must and "must" or tutorial and "tutorial" or nil
	task.delay(seconds or 2, function()
		if token ~= hud.toastToken then return end
		hud.toast.Visible = false
		if not tutorial then return end
		hud.held = nil
		hud.nextToast()
	end)
end
-- After a tutorial tip or must-show toast: the next waiting one (must-show first), or the ordinary one if it's fresh.
function hud.nextToast()
	local nextOne = table.remove(hud.mustQueue, 1) or table.remove(hud.tutorialQueue, 1)
	if not nextOne then
		nextOne = hud.toastWaiting
		hud.toastWaiting = nil
		if nextOne and os.clock() - nextOne.at > 2 then nextOne = nil end
	end
	if nextOne then hud.showToast(nextOne.words, nextOne.color, nextOne.seconds, nextOne.tutorial) end
end
-- A message that must be read (what a run kept, why you're going home...): shown at once even over a tutorial tip,
-- and never replaced or dropped.
function hud.mustToast(words, color, seconds)
	hud.showToast(words, color, seconds, "must")
end
-- A run's over (or you're off to another server): the waiting tips and toast are dropped, and a tutorial tip on
-- screen comes down, so none shows in the graveyard or behind a loading screen. (A must-show toast stays.)
function hud.clearTips()
	table.clear(hud.tutorialQueue)
	hud.toastWaiting = nil
	if hud.held == "tutorial" then
		hud.held = nil
		hud.toastToken += 1
		hud.toast.Visible = false
	end
end

-- Controls, bottom left (the body panel sits above this line).
hud.hint = text(gui, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -14), Size = UDim2.new(0, 660, 0, 18), Text = "WASD move  ·  Click shoot  ·  R reload  ·  Wheel or 1-4 switch gun  ·  Space roll  ·  Q ward  ·  E possess a purple enemy  ·  F flip a table", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(170, 160, 190), TextStrokeTransparency = 0.5 })

-- A red flash when you're hurt, and the crosshair.
hud.flash = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = RED, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 4 }, gui)
-- Black over everything while climbing the stairs to the next floor.
hud.fade = make("Frame", { Position = UDim2.new(0, 0, 0, -60), Size = UDim2.new(1, 0, 1, 60), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 80 }, gui)
hud.cross = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 26, 0, 26), BackgroundTransparency = 1, ZIndex = 5 }, gui)
round(hud.cross, 13)
make("UIStroke", { Color = WHITE, Thickness = 2 }, hud.cross)
make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0, 4, 0, 4), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 5 }, hud.cross)
UserInputService.MouseIconEnabled = false

local ammo, gunFx = {}, {} -- your gun's clip, and everyone's gun animations (see Clips and Gun animations below)
local range = { on = false, hp = {}, down = {}, queue = nil :: any, company = nil :: any, remote = nil :: any, try = nil :: any, picked = nil :: any, pops = {}, popSlot = 0, stats = nil :: any,
	plant = nil :: any, whirlCut = nil :: any, whirls = {}, whirlN = 0, swapReady = 0, NOTES = nil :: any, note = nil :: any, graft = nil :: any } -- the lobby's Firing Range (see The Firing Range below)
local special = { recallBlades = nil :: any, drawWhirl = nil :: any, endWhirl = nil :: any, swapFx = nil :: any, onGraze = nil :: any, grazeRing = nil :: any, leapFx = nil :: any, canGraft = nil :: any, canPay = nil :: any, noPossessWords = nil :: any } -- crows, the lantern and soul bursts (see Special guns below)

-- Bullets ------------------------------------------------------------------------------------
-- Every bullet is drawn here. Positions come from when it was fired (server time), so everyone sees them in
-- the same place.
local bulletFolder = Instance.new("Folder")
bulletFolder.Name = "Bullets"
bulletFolder.Parent = workspace
local pool = {}
local bullets = {}
local byId = {} -- enemy bullet id -> bullet
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { placeChild(dungeon, "Solid") }

-- Bullet looks: every gun, and every body you can possess, fires its own thing (an ember, a coffin nail, a
-- ghost spear...). A look is an invisible anchored root that the bullet loop moves, with a few pieces welded
-- on and a short trail. Sizes are for the attack's normal radius (r) and grow with Big Shot cards. Pieces:
-- { shape, size, color, transparency, offset, material }; shapes are ball, egg (a stretched ball), block, cyl.
-- Forward is -Z. spin turns it flat as it flies, tumble flips it end over end, sway wiggles it side to side.
-- Looks are drawn SHOW times bigger than the shot really is (a style's show changes that), or from up where the
-- camera is they'd be specks; the hit size stays the same.
local bulletLook = { pools = {}, SHOW = 2.7 }
do
	local C, V, N = Color3.fromRGB, Vector3.new, CFrame.new
	local A = function(x, y, z) return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z)) end
	local plain = Enum.Material.SmoothPlastic -- (only eyes and other dark bits: the rest glow, or they'd vanish in the crypt)
	local along = A(0, 90, 0) -- (a cylinder lies along X; this turns it to point forward)
	bulletLook.styles = {
		-- Candle Pistol: a slug of candle wax, burning, its flame streaming behind.
		pistol = { r = 0.45, bits = {
			{ "cyl", V(0.5, 0.36, 0.36), C(255, 240, 205), 0, along },
			{ "egg", V(0.5, 0.5, 0.95), C(255, 160, 50), 0.15, N(0, 0, 0.55) },
			{ "egg", V(0.26, 0.26, 0.55), C(255, 240, 160), 0, N(0, 0, 0.45) },
		}, trail = { w = 0.55, life = 0.12, z = 0.6, C(255, 220, 120), C(255, 90, 30) } },
		-- Repeater: globs of green ectoplasm, dripping as they go.
		repeater = { r = 0.5, sway = 0.08, bits = {
			{ "egg", V(0.5, 0.42, 0.7), C(200, 255, 215) },
			{ "egg", V(0.8, 0.6, 1.1), C(70, 255, 130), 0.35, N(0, 0, 0.15) },
			{ "ball", V(0.22, 0.22, 0.22), C(120, 255, 160), 0, N(0.22, 0, 0.6) },
			{ "ball", V(0.15, 0.15, 0.15), C(120, 255, 160), 0, N(-0.18, 0, 0.85) },
		}, trail = { w = 0.5, life = 0.1, z = 0.4, C(140, 255, 170), C(40, 200, 90) } },
		-- Bone Buster: shards of bone, tumbling slowly enough to make out. Solid bone, not glowing: a glow washed out
		-- their shapes. (The room lights show them.)
		buster = { r = 0.45, tumble = 7, bits = {
			{ "block", V(0.32, 0.22, 0.85), C(252, 246, 226), 0, nil, plain },
			{ "block", V(0.26, 0.2, 0.4), C(214, 198, 162), 0, N(0.1, 0, -0.45) * A(0, 35, 0), plain },
		}, trail = { w = 0.25, life = 0.06, fade = 0.55, C(240, 230, 205), C(200, 180, 140) } },
		-- Lance: a long purple ghost spear with a white point.
		lance = { r = 0.6, show = 2, bits = {
			{ "egg", V(0.3, 0.3, 3), C(215, 170, 255) },
			{ "egg", V(0.75, 0.75, 3.4), C(150, 80, 255), 0.6 },
			{ "egg", V(0.22, 0.22, 0.9), C(255, 255, 255), 0, N(0, 0, -1.35) },
		}, trail = { w = 0.6, life = 0.16, z = 1.5, C(200, 150, 255), C(110, 50, 220) } },
		-- Coffin Nailer: iron nails, point first.
		nailer = { r = 0.35, bits = {
			{ "cyl", V(1.3, 0.17, 0.17), C(195, 195, 210), 0, along },
			{ "egg", V(0.17, 0.17, 0.45), C(195, 195, 210), 0, N(0, 0, -0.75) },
			{ "cyl", V(0.1, 0.5, 0.5), C(160, 160, 175), 0, N(0, 0, 0.65) * along },
		}, trail = { w = 0.22, life = 0.09, z = 0.6, C(230, 230, 240), C(150, 150, 170) } },
		-- Wisp Seeker: a tiny ghost with eyes, wiggling as it hunts.
		seeker = { r = 0.6, sway = 0.2, bits = {
			{ "ball", V(0.85, 0.85, 0.85), C(190, 240, 255) },
			{ "egg", V(0.6, 0.45, 1.3), C(130, 215, 255), 0.35, N(0, -0.05, 0.7) },
			{ "ball", V(0.18, 0.18, 0.18), C(20, 20, 35), 0, N(-0.17, 0.3, -0.22), plain },
			{ "ball", V(0.18, 0.18, 0.18), C(20, 20, 35), 0, N(0.17, 0.3, -0.22), plain },
		}, trail = { w = 0.6, life = 0.28, z = 0.9, C(160, 230, 255), C(60, 140, 255) } },
		-- Soul Charger: a spinning teal soul-spark, or a glowing skull when charged up (see below).
		charger = { r = 0.4, spin = 6, bits = {
			{ "block", V(0.45, 0.25, 0.45), C(225, 255, 245), 0, A(0, 45, 0) },
			{ "block", V(0.8, 0.12, 0.8), C(90, 255, 215), 0.4, A(0, 45, 0) },
		}, trail = { w = 0.4, life = 0.1, C(150, 255, 230), C(40, 200, 170) } },
		-- Heartbeat Revolver: drops of blood, wobbling as they fly, until four beats in a row turn them into hearts
		-- (below). Each one splats where it ends (bulletLook.splat).
		rad = { r = 0.4, sway = 0.04, bits = {
			{ "ball", V(0.5, 0.5, 0.5), C(255, 50, 80), 0, N(0, 0, -0.05) },
			{ "egg", V(0.32, 0.32, 0.75), C(255, 50, 80), 0, N(0, 0, 0.32) },
			{ "ball", V(0.14, 0.14, 0.14), C(255, 230, 235), 0, N(-0.1, 0.18, -0.12) },
		}, trail = { w = 0.45, life = 0.12, C(255, 60, 90), C(120, 0, 30) } },
		-- Two-Faced Revolver: pale blue tears when it weeps, and three tumbling embers when it wails.
		trick = { r = 0.4, bits = {
			{ "ball", V(0.48, 0.48, 0.48), C(215, 238, 255) },
			{ "egg", V(0.3, 0.3, 0.75), C(160, 210, 255), 0, N(0, 0, 0.32) },
			{ "ball", V(0.14, 0.14, 0.14), C(255, 255, 255), 0, N(-0.1, 0.18, -0.1) },
			{ "egg", V(0.8, 0.8, 1.3), C(110, 175, 255), 0.6, N(0, 0, 0.2) },
		}, trail = { w = 0.35, life = 0.12, z = 0.3, C(190, 225, 255), C(60, 110, 220) } },
		trick_shotgun = { r = 0.5, tumble = 15, bits = {
			{ "block", V(0.45, 0.45, 0.45), C(255, 220, 140), 0, A(20, 30, 10) },
			{ "block", V(0.38, 0.38, 0.38), C(255, 110, 30), 0, N(0.12, 0.05, 0.1) * A(50, 10, 40) },
			{ "ball", V(0.95, 0.95, 0.95), C(255, 90, 20), 0.6 },
		}, trail = { w = 0.6, life = 0.08, C(255, 170, 60), C(200, 40, 10) } },
		-- Bone Gatling: ivory splinters, lots of them.
		vulcan = { r = 0.4, bits = {
			{ "block", V(0.22, 0.22, 0.95), C(240, 232, 205) },
			{ "egg", V(0.3, 0.3, 0.35), C(255, 250, 235), 0, N(0, 0, -0.45) },
		}, trail = { w = 0.25, life = 0.06, z = 0.4, C(235, 225, 195), C(150, 130, 100) } },
		-- Lich's Lantern: the bullets it swallowed come back as little skulls in green ghost fire.
		lantern = { r = 0.5, sway = 0.12, bits = {
			{ "ball", V(0.6, 0.55, 0.62), C(210, 255, 220) },
			{ "ball", V(0.17, 0.17, 0.17), C(10, 40, 20), 0, N(-0.13, 0.22, -0.15), plain },
			{ "ball", V(0.17, 0.17, 0.17), C(10, 40, 20), 0, N(0.13, 0.22, -0.15), plain },
			{ "egg", V(0.75, 0.6, 1.4), C(80, 255, 130), 0.3, N(0, 0, 0.45) },
			{ "egg", V(0.4, 0.3, 1), C(180, 255, 190), 0.2, N(0, 0.05, 0.65) },
		}, trail = { w = 0.5, life = 0.16, z = 0.6, C(150, 255, 170), C(30, 160, 70) } },
		-- Possessed bodies. Bonehead: a thrown bone, spinning.
		bonehead = { r = 0.5, spin = 18, bits = {
			{ "cyl", V(1.1, 0.2, 0.2), C(240, 232, 210) },
			{ "ball", V(0.3, 0.3, 0.3), C(240, 232, 210), 0, N(-0.55, 0, -0.12) },
			{ "ball", V(0.3, 0.3, 0.3), C(240, 232, 210), 0, N(-0.55, 0, 0.12) },
			{ "ball", V(0.3, 0.3, 0.3), C(240, 232, 210), 0, N(0.55, 0, -0.12) },
			{ "ball", V(0.3, 0.3, 0.3), C(240, 232, 210), 0, N(0.55, 0, 0.12) },
		}, trail = { w = 0.3, life = 0.08, C(240, 235, 215), C(190, 180, 150) } },
		-- Shield Knight: a silver dagger.
		knight = { r = 0.5, bits = {
			{ "block", V(0.28, 0.07, 1), C(220, 225, 240), 0, N(0, 0, -0.3) },
			{ "block", V(0.7, 0.12, 0.12), C(180, 150, 80), 0, N(0, 0, 0.22) },
			{ "block", V(0.12, 0.12, 0.4), C(90, 60, 40), 0, N(0, 0, 0.48) },
			{ "ball", V(0.16, 0.16, 0.16), C(180, 150, 80), 0, N(0, 0, 0.72) },
		}, trail = { w = 0.3, life = 0.09, z = 0.3, C(230, 235, 255), C(150, 160, 200) } },
		-- Bulwark Knight: a spiked golden ball.
		bulwark = { r = 0.6, show = 2.25, spin = 10, bits = {
			{ "ball", V(0.9, 0.9, 0.9), C(235, 205, 120), 0, nil },
			{ "block", V(0.22, 0.22, 0.22), C(255, 230, 160), 0, N(0.5, 0, 0) * A(45, 45, 0) },
			{ "block", V(0.22, 0.22, 0.22), C(255, 230, 160), 0, N(-0.5, 0, 0) * A(45, 45, 0) },
			{ "block", V(0.22, 0.22, 0.22), C(255, 230, 160), 0, N(0, 0, 0.5) * A(45, 45, 0) },
			{ "block", V(0.22, 0.22, 0.22), C(255, 230, 160), 0, N(0, 0, -0.5) * A(45, 45, 0) },
			{ "block", V(0.22, 0.22, 0.22), C(255, 230, 160), 0, N(0, 0.5, 0) * A(45, 45, 0) },
			{ "ball", V(1.3, 1.3, 1.3), C(255, 210, 110), 0.75 },
		}, trail = { w = 0.55, life = 0.12, C(255, 225, 140), C(200, 150, 60) } },
		-- Banshee: a wail, a curved ripple of sound.
		banshee = { r = 0.9, show = 1.95, bits = {
			{ "egg", V(1.7, 0.25, 0.35), C(200, 235, 255), 0.25 },
			{ "egg", V(1, 0.25, 0.32), C(200, 235, 255), 0.35, N(0.95, 0, 0.32) * A(0, -30, 0) },
			{ "egg", V(1, 0.25, 0.32), C(200, 235, 255), 0.35, N(-0.95, 0, 0.32) * A(0, 30, 0) },
			{ "egg", V(1.1, 0.2, 0.25), C(170, 210, 255), 0.55, N(0, 0, 0.7) },
		}, trail = { w = 1.2, life = 0.15, fade = 0.5, C(190, 225, 255), C(120, 160, 255) } },
		-- Grave Brute: a chunk of tombstone, tumbling.
		brute = { r = 0.6, tumble = 9, bits = {
			{ "block", V(0.9, 0.75, 0.32), C(120, 122, 138), 0, N(0, -0.15, 0) },
			{ "cyl", V(0.32, 0.9, 0.9), C(120, 122, 138), 0, N(0, 0.2, 0) * along },
			{ "block", V(0.4, 0.15, 0.34), C(110, 170, 80), 0, N(-0.2, -0.45, 0) },
		}, trail = { w = 0.45, life = 0.1, C(170, 230, 140), C(80, 150, 60) } },
		-- Wick: a fireball.
		wick = { r = 0.6, show = 2.25, bits = {
			{ "ball", V(0.6, 0.6, 0.6), C(255, 250, 200) },
			{ "egg", V(1, 1, 1.7), C(255, 150, 40), 0.25, N(0, 0, 0.4) },
			{ "egg", V(1.4, 1.4, 2.3), C(255, 70, 20), 0.65, N(0, 0, 0.6) },
		}, trail = { w = 0.8, life = 0.18, z = 0.8, C(255, 190, 80), C(220, 40, 10) } },
		-- The Hollow Cathedral's guns. Bell Blunderbuss: golden music notes, tumbling.
		blunderbell = { r = 0.55, tumble = 10, bits = {
			{ "ball", V(0.55, 0.45, 0.45), C(255, 215, 110) },
			{ "block", V(0.1, 0.85, 0.1), C(255, 230, 150), 0, N(0.25, 0.4, 0) },
			{ "block", V(0.32, 0.12, 0.1), C(255, 230, 150), 0, N(0.38, 0.8, 0) * A(0, 0, -25) },
			{ "ball", V(0.95, 0.95, 0.95), C(255, 190, 80), 0.7 },
		}, trail = { w = 0.5, life = 0.12, C(255, 220, 130), C(200, 140, 40) } },
		-- Rose Window: a spinning rose-pink pane of glass, and the three bright shards it breaks into.
		rose = { r = 0.55, spin = 14, bits = {
			{ "block", V(0.7, 0.08, 0.7), C(255, 110, 170), 0.15, A(0, 45, 0) },
			{ "block", V(0.5, 0.1, 0.5), C(255, 220, 120), 0.1 },
			{ "ball", V(1.1, 1.1, 1.1), C(255, 120, 190), 0.75 },
		}, trail = { w = 0.5, life = 0.14, C(255, 150, 200), C(150, 80, 255) } },
		rose_shard = { r = 0.4, show = 3.45, tumble = 18, bits = {
			{ "block", V(0.12, 0.45, 0.7), C(120, 200, 255), 0.1 },
			{ "block", V(0.1, 0.3, 0.4), C(255, 230, 120), 0.1, N(0, 0.1, 0.2) },
		}, trail = { w = 0.3, life = 0.1, C(150, 220, 255), C(255, 120, 190) } },
		-- Holy Water Sprayer: glistening drops, each with a little gold cross.
		holy = { r = 0.5, bits = {
			{ "egg", V(0.42, 0.42, 0.62), C(225, 245, 255) },
			{ "egg", V(0.7, 0.7, 1.05), C(110, 190, 255), 0.45, N(0, 0, 0.2) },
			{ "block", V(0.1, 0.06, 0.5), C(255, 220, 120), 0, N(0, 0.42, 0) },
			{ "block", V(0.34, 0.06, 0.1), C(255, 220, 120), 0, N(0, 0.42, -0.09) },
		}, trail = { w = 0.45, life = 0.1, z = 0.3, C(170, 225, 255), C(80, 150, 255) } },
		-- Censer Flail: smouldering lumps of incense, puffing smoke.
		censer = { r = 1.3, show = 3.6, spin = 5, bits = {
			{ "block", V(0.55, 0.45, 0.55), C(255, 140, 50), 0, A(20, 35, 10) },
			{ "ball", V(0.35, 0.35, 0.35), C(255, 235, 170), 0, N(0, 0.1, 0) },
			{ "ball", V(1.1, 1.1, 1.1), C(200, 190, 175), 0.55, N(0, 0.15, 0.5), plain },
			{ "ball", V(0.8, 0.8, 0.8), C(180, 170, 160), 0.65, N(0.35, 0.2, 0.95), plain },
		}, trail = { w = 0.8, life = 0.16, fade = 0.4, C(255, 200, 130), C(150, 140, 130) } },
		-- The cathedral's bodies. Chorister: a sung note, bobbing.
		chorister = { r = 0.6, sway = 0.18, bits = {
			{ "ball", V(0.6, 0.5, 0.5), C(225, 235, 255) },
			{ "block", V(0.1, 0.9, 0.1), C(225, 235, 255), 0, N(0.27, 0.45, 0) },
			{ "ball", V(1, 1, 1), C(170, 200, 255), 0.7 },
		}, trail = { w = 0.5, life = 0.15, C(210, 225, 255), C(140, 160, 255) } },
		-- Gargoyle: a stone shard.
		gargoyle = { r = 0.5, tumble = 12, bits = {
			{ "block", V(0.5, 0.35, 0.8), C(175, 175, 185) },
			{ "block", V(0.3, 0.25, 0.4), C(140, 140, 150), 0, N(0.15, 0.1, -0.4) * A(0, 30, 0) },
		}, trail = { w = 0.35, life = 0.08, C(200, 200, 210), C(120, 120, 130) } },
		-- Bellringer: rings of sound.
		bellringer = { r = 0.65, bits = {
			{ "cyl", V(0.15, 1, 1), C(255, 210, 120), 0.2 },
			{ "cyl", V(0.1, 1.5, 1.5), C(255, 190, 90), 0.6 },
		}, trail = { w = 0.6, life = 0.1, C(255, 210, 130), C(200, 140, 50) } },
		-- (The Crow Caller's crow and the Starcaller's star and stardust are built in code below.)
		-- The observatory's bodies. Star Wisp: a twinkle; Orrery Golem: a little ringed planet; Void Seer: a violet bolt.
		wisp = { r = 0.45, spin = 12, bits = {
			{ "ball", V(0.4, 0.4, 0.4), C(255, 250, 220) },
			{ "block", V(1.1, 0.08, 0.16), C(255, 235, 150) },
			{ "block", V(1.1, 0.08, 0.16), C(255, 235, 150), 0, A(0, 90, 0) },
		}, trail = { w = 0.35, life = 0.12, C(255, 240, 170), C(255, 190, 90) } },
		golem = { r = 1.1, show = 1.65, spin = 3, bits = {
			{ "ball", V(1.6, 1.6, 1.6), C(225, 150, 90) },
			{ "cyl", V(0.08, 2.7, 2.7), C(240, 210, 150), 0.2, A(20, 0, 90) },
		}, trail = { w = 1, life = 0.15, C(240, 180, 110), C(160, 90, 50) } },
		seer = { r = 0.55, bits = {
			{ "egg", V(0.3, 0.3, 2.2), C(235, 210, 255) },
			{ "egg", V(0.7, 0.7, 2.8), C(150, 80, 240), 0.45 },
		}, trail = { w = 0.6, life = 0.15, z = 1.2, C(200, 140, 255), C(90, 40, 200) } },
		-- The belfry's. Second Hand: a little gold clock hand, red-tipped; Gear Grinder: a spinning steel sawtooth gear.
		secondhand = { r = 0.45, bits = {
			{ "block", V(0.12, 0.08, 1.1), C(255, 215, 120) },
			{ "block", V(0.32, 0.08, 0.32), C(235, 60, 50), 0, N(0, 0, -0.55) * A(0, 45, 0) },
			{ "ball", V(0.26, 0.26, 0.26), C(255, 235, 170), 0, N(0, 0, 0.45) },
		}, trail = { w = 0.3, life = 0.1, C(255, 220, 140), C(200, 120, 50) } },
		-- (Drawn in real metal, not glowing, so it reads as a gear: a steel rim and teeth round a dark web with six
		-- spokes and a glowing brass hub, over a faint gold glow so it still shows in the dark. Turns slowly enough to
		-- see its teeth; skinW keeps a bought trail from washing it out.)
		gear = { r = 1, show = 1.3, spin = 7, skinW = 0.7, bits = (function()
			local steel, dark, metal = C(150, 155, 170), C(50, 52, 62), Enum.Material.Metal
			local bits = {
				{ "cyl", V(0.06, 2.1, 2.1), C(255, 205, 120), 0.8, A(0, 0, 90) },
				{ "cyl", V(0.2, 1.5, 1.5), steel, 0, A(0, 0, 90), metal },
				{ "cyl", V(0.24, 1.1, 1.1), dark, 0, A(0, 0, 90), metal },
				{ "cyl", V(0.32, 0.42, 0.42), C(235, 190, 100), 0, A(0, 0, 90) },
			}
			for k = 0, 2 do
				table.insert(bits, { "block", V(0.14, 0.28, 1.05), steel, 0, A(0, k * 60, 0), metal })
			end
			for k = 0, 9 do
				table.insert(bits, { "block", V(0.32, 0.2, 0.34), steel, 0, A(0, k * 36, 0) * N(0, 0, -0.82), metal })
			end
			return bits
		end)(), trail = { w = 0.5, life = 0.06, fade = 0.5, C(210, 210, 225), C(120, 120, 135) } },
		-- A broken mantel clock's hands: long blued hands with spade tips, whirling round their brass hubs.
		clockhand = { r = 0.8, spin = 16, bits = {
			{ "block", V(0.16, 0.1, 1.9), C(70, 80, 140) },
			{ "block", V(0.42, 0.1, 0.42), C(70, 80, 140), 0, N(0, 0, -0.95) * A(0, 45, 0) },
			{ "cyl", V(0.14, 0.4, 0.4), C(225, 185, 100), 0, A(0, 0, 90) },
		}, trail = { w = 0.7, life = 0.1, C(150, 160, 220), C(60, 70, 130) } },
		-- Bodies: a Cogling's little spinning cog, a Cuckoo's feather, a Windup Soldier's musket ball.
		cogling = { r = 0.5, spin = 10, bits = (function()
			local bits = { { "cyl", V(0.14, 0.9, 0.9), C(220, 175, 90), 0, A(0, 0, 90) } }
			for k = 0, 5 do
				table.insert(bits, { "block", V(0.22, 0.12, 0.2), C(200, 150, 70), 0, A(0, k * 60, 0) * N(0, 0, -0.5) })
			end
			return bits
		end)(), trail = { w = 0.35, life = 0.1, C(240, 200, 120), C(150, 100, 40) } },
		cuckoo = { r = 0.5, sway = 0.12, bits = {
			{ "egg", V(0.32, 0.12, 1.1), C(150, 110, 70) },
			{ "egg", V(0.2, 0.1, 0.4), C(240, 225, 190), 0, N(0, 0, -0.45) },
		}, trail = { w = 0.3, life = 0.1, C(240, 220, 180), C(140, 100, 60) } },
		soldier = { r = 0.45, bits = {
			{ "ball", V(0.45, 0.45, 0.45), C(70, 66, 76), 0, nil, Enum.Material.Metal },
			{ "ball", V(0.7, 0.7, 0.7), C(235, 90, 80), 0.6 },
		}, trail = { w = 0.3, life = 0.08, C(255, 150, 120), C(160, 50, 40) } },
		-- The garden's: a Thornback's bramble thorn.
		thornback = { r = 0.55, bits = {
			{ "egg", V(0.28, 0.28, 1.1), C(225, 215, 175) },
			{ "egg", V(0.5, 0.5, 0.7), C(110, 150, 80), 0, N(0, 0, 0.35) },
		}, trail = { w = 0.35, life = 0.1, C(180, 210, 130), C(90, 120, 60) } },
		-- The garden's guns (until their Blender looks are imported: bulletLook.MESHES). Whirligig: a winged seed, whirling
		-- as it flies; Changeling: a pale bolt in a violet haze; Hummingbird: a needle, ruby at the tip.
		whirligig = { r = 0.7, spin = 16, bits = {
			{ "egg", V(0.38, 0.3, 0.38), C(215, 180, 110) },
			{ "block", V(1.1, 0.05, 0.32), C(190, 235, 140), 0.1, N(0.55, 0, 0) },
			{ "ball", V(1.2, 1.2, 1.2), C(170, 230, 120), 0.82 },
		}, trail = { w = 0.4, life = 0.12, C(200, 240, 150), C(110, 170, 70) } },
		changeling = { r = 0.5, sway = 0.06, bits = {
			{ "egg", V(0.34, 0.34, 1.1), C(245, 235, 255) },
			{ "egg", V(0.65, 0.65, 1.4), C(235, 150, 255), 0.5, N(0, 0, 0.2) },
			{ "ball", V(0.2, 0.2, 0.2), C(150, 80, 220), 0, N(0, 0, 0.6) },
		}, trail = { w = 0.45, life = 0.12, z = 0.5, C(240, 180, 255), C(120, 60, 200) } },
		hummingbird = { r = 0.4, bits = {
			{ "block", V(0.08, 0.08, 1.2), C(225, 245, 235) },
			{ "egg", V(0.12, 0.12, 0.25), C(255, 70, 110), 0, N(0, 0, -0.62) },
			{ "egg", V(0.26, 0.26, 0.6), C(110, 235, 160), 0.3, N(0, 0, 0.4) },
		}, trail = { w = 0.25, life = 0.08, z = 0.6, C(160, 255, 200), C(60, 170, 110) } },
		-- Graftvine: a green thorn on a curl of vine, a violet bud at its tip.
		graft = { r = 0.45, sway = 0.08, bits = {
			{ "egg", V(0.22, 0.22, 1.1), C(150, 230, 120) },
			{ "block", V(0.5, 0.05, 0.22), C(110, 190, 80), 0.1, N(0, 0, 0.25) * A(0, 30, 0) },
			{ "ball", V(0.26, 0.26, 0.26), C(210, 150, 255), 0, N(0, 0, -0.6) },
		}, trail = { w = 0.3, life = 0.12, z = 0.5, C(180, 240, 150), C(80, 140, 60) } },
		-- A Graftvine's mark, about 2 across (drawn round the grafted enemy, see special.updateGrafts): a wreath of leaves
		-- on a faint ring, a violet bud on one side.
		graft_mark = { r = 1, bits = (function()
			local bits = {
				{ "cyl", V(0.01, 2, 2), C(150, 230, 120), 0.7, A(0, 0, 90) },
				{ "ball", V(0.2, 0.16, 0.2), C(210, 150, 255), 0, N(-0.95, 0.05, 0) },
			}
			for k = 0, 9 do
				table.insert(bits, { "egg", V(0.34, 0.06, 0.16), C(120, 200, 90), 0.1, A(0, k * 36, 0) * N(0.9, 0.03, 0) * A(0, 60, 0) })
			end
			return bits
		end)() },
		-- A Whirligig's whirl, about 2 across (drawn as big as its pull, see special.drawWhirl): a faint disc with a rim,
		-- three arms curling round a bright heart.
		whirligig_whirl = { r = 1, bits = (function()
			local bits = {
				{ "cyl", V(0.01, 2.06, 2.06), C(220, 255, 180), 0.75, N(0, -0.01, 0) * A(0, 0, 90) },
				{ "cyl", V(0.01, 2, 2), C(150, 220, 110), 0.88, A(0, 0, 90) },
				{ "egg", V(0.22, 0.06, 0.22), C(255, 250, 220), 0, N(0, 0.02, 0) },
			}
			for k = 0, 2 do
				table.insert(bits, { "block", V(0.5, 0.012, 0.07), C(200, 245, 150), 0.25, A(0, k * 120, 0) * N(0.3, 0.015, 0) })
				table.insert(bits, { "block", V(0.4, 0.012, 0.06), C(200, 245, 150), 0.4, A(0, k * 120 + 35, 0) * N(0.62, 0.015, 0) * A(0, 25, 0) })
				table.insert(bits, { "block", V(0.3, 0.012, 0.05), C(200, 245, 150), 0.55, A(0, k * 120 + 65, 0) * N(0.85, 0.015, 0) * A(0, 40, 0) })
			end
			return bits
		end)() },
	}
	-- Revenant Blades: a ghostly throwing knife (blade, diamond tip, iron guard, dark grip, a soul-glow pommel) in a
	-- pale haze, spinning flat as it flies; stuck, it stands tip-down in the floor (bulletLook.place).
	bulletLook.styles.revenant = { r = 0.5, spin = 22, skinW = 0.45, bits = {
		{ "block", V(0.3, 0.06, 1.2), C(215, 245, 255), 0, N(0, 0, -0.3) },
		{ "block", V(0.22, 0.06, 0.22), C(215, 245, 255), 0, N(0, 0, -0.9) * A(0, 45, 0) },
		{ "block", V(0.62, 0.12, 0.12), C(80, 90, 110), 0, N(0, 0, 0.32), plain },
		{ "block", V(0.13, 0.13, 0.45), C(50, 36, 60), 0, N(0, 0, 0.6), plain },
		{ "ball", V(0.2, 0.2, 0.2), C(150, 230, 255), 0, N(0, 0, 0.85) },
		{ "egg", V(0.7, 0.3, 1.9), C(120, 210, 255), 0.75, N(0, 0, -0.2) },
	}, trail = { w = 0.5, life = 0.12, C(190, 240, 255), C(90, 150, 255) } }
	-- The three gears a Gear Grinder's gear breaks into (and a gearbox's): the same gear, drawn smaller (by its radius).
	bulletLook.styles.gear_shard = bulletLook.styles.gear
	-- Four beats in a row: a glowing heart, always turned to face you (faceCam), like a sprite. (Two round lobes
	-- and a square turned 45° for the point, plus a glint.)
	bulletLook.styles.rad.cool = { r = 0.56, show = 2.25, faceCam = true, bits = {
		{ "ball", V(0.62, 0.62, 0.5), C(255, 45, 80), 0, N(-0.2, 0.13, 0) },
		{ "ball", V(0.62, 0.62, 0.5), C(255, 45, 80), 0, N(0.2, 0.13, 0) },
		{ "block", V(0.58, 0.58, 0.45), C(255, 45, 80), 0, N(0, -0.1, 0) * A(0, 0, 45) },
		{ "ball", V(0.16, 0.16, 0.1), C(255, 235, 240), 0, N(-0.24, 0.2, -0.26) },
		{ "ball", V(1.5, 1.5, 0.4), C(255, 90, 120), 0.75 },
	}, trail = { w = 0.6, life = 0.14, C(255, 60, 90), C(120, 0, 30) } }
	-- Eight beats in a row: a bigger, white-hot heart that throws off sparks and leaves a long streak.
	-- Storm Coil: a real bolt of lightning, about four studs long (it flies so fast that anything shorter shows as
	-- just its trail): a thin zigzag line with two little forks, pale blue inside a faint deeper-blue glow, with a
	-- small bright head. (Neon makes any near-white glare pure white, and thick, so it's kept thin and blue.) It
	-- flickers as it flies (flicker: mirrored at random every frame, so the zigzag jumps about). Its head is where the
	-- shot really is, the rest trails behind, so it never pokes through what it hits.
	do
		local zig = { V(0, 0, 0), V(0.4, 0, 0.8), V(-0.35, 0, 1.7), V(0.32, 0, 2.6), V(-0.25, 0, 3.45), V(0.05, 0, 4.2) }
		local lines = {}
		for k = 1, #zig - 1 do
			table.insert(lines, { zig[k], zig[k + 1] })
		end
		table.insert(lines, { zig[2], V(0.75, 0, 1.4) })
		table.insert(lines, { zig[4], V(0.7, 0, 3.1) })
		local bits = {}
		for _, line in lines do
			local p, q = line[1], line[2]
			local cf = CFrame.lookAt((p + q) / 2, q)
			local len = (q - p).Magnitude
			table.insert(bits, { "block", V(0.1, 0.1, len + 0.08), C(160, 228, 255), 0, cf })
			table.insert(bits, { "block", V(0.36, 0.36, len + 0.2), C(40, 120, 255), 0.72, cf })
		end
		table.insert(bits, { "ball", V(0.45, 0.45, 0.45), C(180, 236, 255), 0 })
		bulletLook.styles.storm = { r = 0.5, show = 1, flicker = true, bits = bits, trail = { w = 0.3, life = 0.06, z = 4.2, fade = 0.5, C(200, 240, 255), C(60, 140, 255) } }
	end
	-- Bone Buster: each pellet of the spread is a shard (above), a tooth or a little knuckle bone, picked at random
	-- (variants). They break into chips where they land (bulletLook.splat).
	do
		local buster = bulletLook.styles.buster
		local ivory, old = C(252, 246, 226), C(214, 198, 162)
		local tooth = { r = 0.45, tumble = 6, bits = {
			{ "egg", V(0.32, 0.28, 0.5), ivory, 0, nil, plain },
			{ "block", V(0.1, 0.1, 0.32), old, 0, N(0.07, 0, 0.3) * A(0, 10, 0), plain },
			{ "block", V(0.1, 0.1, 0.32), old, 0, N(-0.07, 0, 0.3) * A(0, -10, 0), plain },
		}, trail = buster.trail }
		local knuckle = { r = 0.45, spin = 5, bits = {
			{ "cyl", V(0.6, 0.14, 0.14), ivory, 0, along, plain },
		}, trail = buster.trail }
		for _, x in ipairs({ -0.06, 0.06 }) do
			for _, z in ipairs({ -0.3, 0.3 }) do table.insert(knuckle.bits, { "ball", V(0.22, 0.22, 0.22), old, 0, N(x, 0, z), plain }) end
		end
		buster.variants = { buster, tooth, knuckle }
	end
	bulletLook.styles.rad.cool.hot = { r = 0.56, show = 2.6, faceCam = true, bits = {
		{ "ball", V(0.62, 0.62, 0.5), C(255, 70, 110), 0, N(-0.2, 0.13, 0) },
		{ "ball", V(0.62, 0.62, 0.5), C(255, 70, 110), 0, N(0.2, 0.13, 0) },
		{ "block", V(0.58, 0.58, 0.45), C(255, 70, 110), 0, N(0, -0.1, 0) * A(0, 0, 45) },
		{ "ball", V(0.34, 0.34, 0.2), C(255, 225, 235), 0, N(0, 0.04, -0.2) },
		{ "ball", V(1.8, 1.8, 0.4), C(255, 120, 170), 0.7 },
	}, sparkle = { color = C(255, 150, 190), rate = 16 }, trail = { w = 0.8, life = 0.24, C(255, 120, 160), C(150, 0, 40) } }
	-- The Crow Caller's crow, when the place hasn't got its Blender model (bulletLook.MESHES): two-part wings with fanned feathers that flap from the shoulder (wing = side, hinge =
	-- the shoulder; the outer half and feathers also bend at the elbow by amp - 1 times as much), a tail fan, a crest
	-- and glowing eyes.
	-- The flock circling you and the diving crows are the same bird (special.newCrow).
	do
		local body, dark, wing, tip, quill = C(46, 36, 78), C(34, 26, 60), C(78, 62, 128), C(140, 110, 220), C(40, 30, 72)
		local bits = {
			{ "egg", V(0.8, 0.7, 1.7), body },
			{ "egg", V(0.62, 0.5, 1.2), C(66, 52, 108), 0, N(0, -0.14, 0.05) },
			{ "ball", V(0.68, 0.68, 0.68), C(38, 30, 66), 0, N(0, 0.2, -0.9) },
			{ "egg", V(0.2, 0.16, 0.62), C(255, 200, 80), 0, N(0, 0.14, -1.38) },
			{ "egg", V(0.12, 0.08, 0.3), C(200, 140, 50), 0, N(0, 0.06, -1.3) },
			{ "block", V(0.08, 0.32, 0.26), dark, 0, N(0, 0.55, -0.82) * A(-25, 0, 0) },
			{ "block", V(0.08, 0.24, 0.22), dark, 0, N(0, 0.5, -0.6) * A(-35, 0, 0) },
			{ "ball", V(1.9, 1.9, 1.9), C(140, 100, 255), 0.88 },
		}
		for _, s in ipairs({ -1, 1 }) do
			table.insert(bits, { "ball", V(0.17, 0.17, 0.17), C(255, 70, 70), 0, N(s * 0.21, 0.32, -1.1) })
			table.insert(bits, { "ball", V(0.36, 0.36, 0.36), C(255, 60, 60), 0.65, N(s * 0.21, 0.32, -1.08) })
			local hinge = V(s * 0.25, 0.18, 0)
			table.insert(bits, { "block", V(0.95, 0.08, 0.72), wing, 0, N(s * 0.7, 0.18, -0.05), wing = s, hinge = hinge, amp = 1 })
			table.insert(bits, { "block", V(0.7, 0.09, 0.2), tip, 0, N(s * 0.75, 0.22, -0.35), wing = s, hinge = hinge, amp = 1 })
			local elbow = V(s * 1.08, 0.18, 0)
			table.insert(bits, { "block", V(0.9, 0.07, 0.6), wing, 0, N(s * 1.5, 0.18, 0.08), wing = s, hinge = hinge, elbow = elbow, amp = 1.6 })
			for k = 0, 3 do
				-- Long dark flight feathers, pale at the tips, fanned back.
				table.insert(bits, { "block", V(0.78, 0.05, 0.16), quill, 0, N(s * 2.25, 0.18, -0.12 + k * 0.18) * A(0, -s * k * 10, 0), wing = s, hinge = hinge, elbow = elbow, amp = 1.75 })
				table.insert(bits, { "block", V(0.22, 0.06, 0.17), tip, 0, N(s * 2.25, 0.18, -0.12 + k * 0.18) * A(0, -s * k * 10, 0) * N(s * 0.39, 0, 0), wing = s, hinge = hinge, elbow = elbow, amp = 1.75 })
			end
		end
		for k = -1, 1 do
			table.insert(bits, { "egg", V(0.26, 0.07, 1), body, 0, N(k * 0.18, 0.08, 1.25) * A(0, k * 16, 0) })
			table.insert(bits, { "block", V(0.3, 0.05, 0.12), tip, 0, N(k * 0.32, 0.08, 1.72) * A(0, k * 16, 0) })
		end
		bulletLook.styles.crow = { r = 0.6, show = 1, flap = { 16, math.rad(32) }, bits = bits, sparkle = { color = C(170, 130, 255), rate = 10 },
			trail = { w = 1.8, life = 0.18, z = 0.3, C(170, 130, 255), C(40, 25, 70) } }
	end
	-- The Starcaller's star: five glowing points that turn (turn = radians a second) inside a halo, trailing a comet
	-- tail that stays pointed back the way it came, and throwing sparkles. Its stardust: little twinkling stars.
	do
		local bits = {
			{ "ball", V(0.55, 0.55, 0.55), C(255, 255, 255) },
			{ "ball", V(1.5, 1.5, 1.5), C(255, 190, 70), 0.84 },
			{ "cyl", V(0.08, 2.5, 2.5), C(255, 200, 90), 0.45, A(0, 0, 90) },
			{ "egg", V(0.7, 0.35, 2.6), C(255, 190, 90), 0.55, N(0, 0, 1.6) },
			{ "egg", V(0.35, 0.2, 3.6), C(255, 240, 200), 0.6, N(0, 0, 2.1) },
		}
		for k = 0, 4 do
			local a = k / 5 * math.pi * 2
			local dir = Vector3.new(math.sin(a), 0, -math.cos(a))
			table.insert(bits, { "egg", V(0.38, 0.22, 1.2), C(255, 200, 50), 0, CFrame.lookAt(dir * 0.64, dir * 1.64), turn = 3 })
			table.insert(bits, { "egg", V(0.14, 0.12, 0.7), C(255, 255, 240), 0, CFrame.lookAt(dir * 0.5 + Vector3.new(0, 0.06, 0), dir * 1.5 + Vector3.new(0, 0.06, 0)), turn = 3 })
		end
		bulletLook.styles.starcaller = { r = 0.75, show = 1.9, bits = bits, sparkle = { color = C(255, 235, 160), rate = 30 },
			trail = { w = 1.2, life = 0.35, z = 1, C(255, 230, 140), C(255, 255, 255) } }
		bulletLook.styles.stardust = { r = 0.45, show = 2.25, spin = 9, sway = 0.08, sparkle = { color = C(190, 215, 255), rate = 8 }, bits = {
			{ "ball", V(0.35, 0.35, 0.35), C(255, 255, 255) },
			{ "egg", V(0.15, 0.1, 1.15), C(160, 205, 255) },
			{ "egg", V(0.15, 0.1, 1.15), C(160, 205, 255), 0, A(0, 90, 0) },
			{ "egg", V(0.1, 0.08, 0.55), C(255, 255, 255), 0, A(0, 45, 0) },
			{ "egg", V(0.1, 0.08, 0.55), C(255, 255, 255), 0, A(0, 135, 0) },
			{ "ball", V(0.75, 0.75, 0.75), C(140, 185, 255), 0.78 },
		}, trail = { w = 0.45, life = 0.3, C(200, 225, 255), C(120, 150, 255) } }
	end
	-- A fully charged Soul Charger shot is a skull.
	bulletLook.styles.charger.charged = { r = 1.1, show = 1.95, bits = {
		{ "ball", V(1.9, 1.9, 1.9), C(200, 250, 235) },
		{ "block", V(1, 0.45, 0.6), C(130, 215, 190), 0, N(0, -0.65, -0.55) },
		{ "ball", V(0.55, 0.55, 0.55), C(10, 25, 25), 0, N(-0.4, 0.3, -0.72), plain },
		{ "ball", V(0.55, 0.55, 0.55), C(10, 25, 25), 0, N(0.4, 0.3, -0.72), plain },
		{ "block", V(0.18, 0.22, 0.15), C(10, 25, 25), 0, N(0, -0.05, -0.95), plain },
	}, trail = { w = 1.4, life = 0.2, z = 0.6, C(150, 255, 230), C(30, 180, 150) } }
end

-- Bullet looks made in Blender (art/blender/bullets.py), in ReplicatedStorage.BulletModels as one model per gun with
-- a MeshPart per layer: where a gun's model is there, its layers take the place of the blocks and balls above. Each
-- part says its size and where it sits in look units (LookSize, LookOffset); { layer, colour, transparency, material }.
-- (Auras only a faint haze: any stronger and they swallow the shape; a shot style still tints them. And no pale
-- colours on anything big: Neon glares anything near white to pure white, a tear or a skull to a blank blob.)
-- A look inside another (a charged Soul Charger's skull, the Heartbeat's hearts) goes by its path ("rad.cool"), and
-- model says which model it's drawn from when that isn't its name, and scale how much bigger to draw it. Its own streak, with no shot style on: trail
-- (how wide, how long, how faded) where the thin wisp isn't right, or keepTrail for the one it had; and bits shed
-- along the way, sparkle ({ colour, rate, size and life in look units, texture = FIRE for flames }). A layer with
-- turn spins round the middle as it flies (radians a second: a Starcaller's points).
do
	local C = Color3.fromRGB
	local plain = Enum.Material.SmoothPlastic
	local FIRE = "rbxasset://textures/particles/fire_main.dds"
	bulletLook.MESHES = {
		pistol = { { "aura", C(255, 100, 30), 0.93 }, { "glow", C(255, 130, 35), 0.1 }, { "body", C(255, 240, 210) }, { "core", C(255, 235, 150) } },
		repeater = { { "aura", C(40, 220, 100), 0.93 }, { "glow", C(60, 240, 120), 0.2 }, { "core", C(230, 255, 235) } },
		buster = { { "body", C(240, 232, 205), 0, plain }, { "detail", C(140, 96, 78), 0, plain } },
		lance = { { "aura", C(140, 80, 255), 0.93 }, { "body", C(165, 105, 255) }, { "glow", C(215, 180, 255), 0.15 }, { "core", C(255, 255, 255) } },
		nailer = { { "body", C(165, 165, 185) }, { "detail", C(110, 110, 130) }, { "core", C(240, 240, 255) } },
		seeker = { { "aura", C(90, 170, 255), 0.93 }, { "body", C(205, 245, 255) }, { "glow", C(120, 205, 255), 0.15 }, { "detail", C(15, 18, 35), 0, plain } },
		-- Floor 1's specials. Soul Charger: a spinning soul-spark, shedding motes; charged, a skull in teal fire.
		charger = { { "aura", C(60, 230, 190), 0.93 }, { "body", C(90, 255, 215) }, { "glow", C(170, 255, 235) }, { "core", C(235, 255, 250) },
			trail = { w = 0.35, life = 0.1, fade = 0.5 }, sparkle = { color = C(150, 255, 230), rate = 12, size = 0.12, life = 0.4 } },
		["charger.charged"] = { model = "charger_charged", scale = 1.8, { "aura", C(60, 230, 190), 0.93 }, { "glow", C(70, 240, 195), 0.15 }, { "body", C(120, 225, 195) },
			{ "detail", C(10, 25, 25), 0, plain }, { "core", C(200, 255, 240) },
			trail = { w = 0.8, life = 0.16, fade = 0.45 }, sparkle = { color = C(90, 255, 210), rate = 22, size = 0.45, life = 0.35, texture = FIRE } },
		-- Heartbeat Revolver: a drop of blood flicking off droplets; on a streak, a heart (and white-hot at eight).
		rad = { { "aura", C(255, 40, 70), 0.93 }, { "glow", C(190, 15, 45) }, { "body", C(255, 45, 75) }, { "core", C(255, 225, 230) },
			trail = { w = 0.2, life = 0.08, fade = 0.5 }, sparkle = { color = C(220, 20, 50), rate = 8, size = 0.09, life = 0.45 } },
		["rad.cool"] = { model = "rad_heart", keepTrail = true, { "aura", C(255, 90, 120), 0.8 }, { "body", C(255, 45, 80) }, { "core", C(255, 235, 240) } },
		["rad.cool.hot"] = { model = "rad_heart", keepTrail = true, { "aura", C(255, 140, 180), 0.72 }, { "body", C(255, 95, 135) }, { "core", C(255, 245, 250) } },
		-- Two-Faced Revolver: a tear with a glint, twinkling; wailing, a chunk of coal throwing sparks.
		trick = { { "aura", C(110, 175, 255), 0.93 }, { "body", C(90, 160, 255), 0.15 }, { "glow", C(170, 215, 255) }, { "core", C(255, 255, 255) },
			trail = { w = 0.15, life = 0.1, fade = 0.55 }, sparkle = { color = C(210, 235, 255), rate = 6, size = 0.12, life = 0.4 } },
		trick_shotgun = { { "aura", C(255, 90, 20), 0.85 }, { "body", C(150, 35, 12) }, { "core", C(255, 190, 70) },
			trail = { w = 0.25, life = 0.06, fade = 0.5 }, sparkle = { color = C(255, 150, 40), rate = 24, size = 0.18, life = 0.3, texture = FIRE } },
		-- Bone Gatling: a bone splinter (hundreds at once: just the thin wisp, nothing shed).
		vulcan = { { "body", C(240, 232, 205), 0, plain }, { "detail", C(150, 105, 80), 0, plain } },
		-- Lich's Lantern: a little skull in green ghost fire, leaving flames.
		lantern = { { "aura", C(60, 255, 120), 0.93 }, { "glow", C(80, 255, 130), 0.2 }, { "core", C(190, 255, 200) }, { "body", C(140, 240, 170) },
			{ "detail", C(10, 40, 20), 0, plain },
			trail = { w = 0.3, life = 0.12, fade = 0.5 }, sparkle = { color = C(90, 255, 140), rate = 14, size = 0.35, life = 0.35, texture = FIRE } },
		-- Revenant Blades: a ghostly throwing knife, its soul-gem glinting.
		revenant = { { "aura", C(120, 210, 255), 0.93 }, { "body", C(215, 245, 255) }, { "core", C(255, 255, 255) }, { "detail", C(80, 90, 110), 0, plain },
			{ "grip", C(55, 40, 66), 0, plain }, { "glow", C(150, 230, 255) },
			trail = { w = 0.2, life = 0.1, fade = 0.55 }, sparkle = { color = C(170, 235, 255), rate = 6, size = 0.12, life = 0.4 } },
		-- The Hollow Cathedral's. Bell Blunderbuss: golden music notes, shedding twinkles.
		blunderbell = { { "aura", C(255, 190, 60), 0.93 }, { "body", C(255, 200, 70) }, { "core", C(255, 240, 170) },
			trail = { w = 0.3, life = 0.1, fade = 0.5 }, sparkle = { color = C(255, 215, 110), rate = 6, size = 0.15, life = 0.4 } },
		-- Rose Window: a spinning stained-glass window, rose and blue in gold tracery, and the shards it breaks into.
		rose = { { "aura", C(255, 110, 180), 0.93 }, { "body", C(255, 80, 150), 0.1 }, { "glow", C(70, 140, 255), 0.1 }, { "detail", C(255, 200, 80) },
			{ "core", C(255, 245, 200) }, trail = { w = 0.3, life = 0.12, fade = 0.5 }, sparkle = { color = C(255, 150, 200), rate = 8, size = 0.12, life = 0.4 } },
		rose_shard = { { "body", C(90, 170, 255), 0.1 }, { "detail", C(255, 205, 90) }, trail = { w = 0.2, life = 0.08, fade = 0.5 } },
		-- Holy Water Sprayer: a blue drop with a gold cross (a stream of them: nothing shed).
		holy = { { "aura", C(110, 190, 255), 0.93 }, { "body", C(90, 170, 255), 0.15 }, { "glow", C(180, 225, 255) }, { "core", C(255, 210, 90) },
			trail = { w = 0.2, life = 0.08, fade = 0.5 } },
		-- Censer Flail: a smouldering lump of incense trailing smoke, throwing sparks.
		censer = { { "body", C(230, 110, 30) }, { "core", C(255, 220, 120) }, { "smoke", C(190, 180, 170), 0.55, plain },
			trail = { w = 0.5, life = 0.14, fade = 0.45 }, sparkle = { color = C(255, 150, 60), rate = 10, size = 0.25, life = 0.35, texture = FIRE } },
		-- The observatory's. Storm Coil: a forked bolt of lightning (still mirrored at random as it flies).
		storm = { keepTrail = true, { "glow", C(40, 110, 255), 0.6 }, { "body", C(150, 215, 255) }, { "core", C(190, 235, 255) } },
		-- Starcaller: a gold star whose points turn, on a comet's tail.
		starcaller = { scale = 1.4, keepTrail = true, { "aura", C(255, 190, 70), 0.9 }, { "glow", C(255, 180, 70), 0.2 }, { "detail", C(255, 230, 150), 0.1 },
			{ "points", C(255, 195, 50), 0, nil, turn = 3 }, { "core", C(255, 250, 225) } },
		-- The belfry's. Second Hand: a gold clock hand, red-tipped; the blued hands it throws; the Gear Grinder's gear (and
		-- its shards, the same look).
		secondhand = { { "body", C(255, 200, 80) }, { "detail", C(240, 50, 45) }, { "core", C(255, 235, 160) }, trail = { w = 0.2, life = 0.1, fade = 0.5 } },
		clockhand = { { "body", C(70, 85, 170) }, { "core", C(240, 190, 90) }, trail = { w = 0.4, life = 0.1, fade = 0.5 } },
		-- Crow Caller: a ragged raven (art/blender/crow.py). Each half of each wing is its own piece, flapping from the
		-- shoulder (hinge) and bending at the elbow, like the bird it replaced. wing: which side (the sign of its x).
		crow = { keepTrail = true, { "aura", C(140, 100, 255), 0.9 }, { "body", C(38, 30, 60) }, { "sheen", C(64, 46, 130) }, { "beak", C(28, 26, 36), 0, plain },
			{ "eyes", C(255, 60, 50) },
			{ "wingL_in", C(30, 24, 50), 0, nil, wing = -1, hinge = Vector3.new(-0.25, 0.18, 0), amp = 1 },
			{ "wingL_out", C(30, 24, 50), 0, nil, wing = -1, hinge = Vector3.new(-0.25, 0.18, 0), elbow = Vector3.new(-1.08, 0.18, 0), amp = 1.75 },
			{ "wingL_tip", C(150, 110, 255), 0, nil, wing = -1, hinge = Vector3.new(-0.25, 0.18, 0), elbow = Vector3.new(-1.08, 0.18, 0), amp = 1.75 },
			{ "wingR_in", C(30, 24, 50), 0, nil, wing = 1, hinge = Vector3.new(0.25, 0.18, 0), amp = 1 },
			{ "wingR_out", C(30, 24, 50), 0, nil, wing = 1, hinge = Vector3.new(0.25, 0.18, 0), elbow = Vector3.new(1.08, 0.18, 0), amp = 1.75 },
			{ "wingR_tip", C(150, 110, 255), 0, nil, wing = 1, hinge = Vector3.new(0.25, 0.18, 0), elbow = Vector3.new(1.08, 0.18, 0), amp = 1.75 } },
		gear = { keepTrail = true, { "aura", C(255, 200, 110), 0.85 }, { "detail", C(50, 52, 62), 0, Enum.Material.Metal },
			{ "body", C(160, 165, 180), 0, Enum.Material.Metal }, { "core", C(240, 190, 90) } },
		-- The garden's (art/export/bullets/floor5_layers.txt). Whirligig: a winged seed, and the whirl it becomes; Changeling:
		-- a pale bolt in a violet haze; Hummingbird: a needle with a ruby tip.
		whirligig = { { "aura", C(170, 230, 120), 0.93 }, { "body", C(200, 235, 150) }, { "detail", C(150, 110, 60), 0, plain }, { "core", C(255, 240, 180) },
			trail = { w = 0.2, life = 0.1, fade = 0.5 } },
		whirligig_whirl = { { "aura", C(150, 220, 110), 0.9 }, { "glow", C(190, 240, 140), 0.75 }, { "body", C(200, 240, 160), 0.35 }, { "detail", C(240, 255, 210), 0.3 },
			{ "core", C(255, 250, 220) } },
		changeling = { { "aura", C(200, 120, 255), 0.93 }, { "body", C(240, 225, 255) }, { "glow", C(235, 150, 255), 0.2 }, { "core", C(255, 255, 255) },
			trail = { w = 0.2, life = 0.1, fade = 0.5 } },
		hummingbird = { { "aura", C(90, 220, 150), 0.93 }, { "body", C(220, 240, 230) }, { "glow", C(110, 235, 160), 0.2 }, { "core", C(255, 80, 120) },
			trail = { w = 0.15, life = 0.08, fade = 0.55 } },
		-- Graftvine: a thorn on its vine with a violet bud, and the wreath it leaves on what it grafts.
		graft = { { "aura", C(150, 230, 120), 0.93 }, { "body", C(150, 220, 110) }, { "glow", C(190, 245, 160), 0.3 }, { "core", C(210, 150, 255) },
			trail = { w = 0.2, life = 0.1, fade = 0.5 } },
		-- (The mark's layers are about 1.4 across: scaled to 2, as the stand-in is.)
		graft_mark = { scale = 1.4, { "aura", C(150, 230, 120), 0.8 }, { "glow", C(190, 245, 160), 0.7 }, { "body", C(120, 200, 90), 0.1 }, { "core", C(210, 150, 255) } },
	}
	local models = ReplicatedStorage:FindFirstChild("BulletModels")
	for id, layers in pairs(bulletLook.MESHES) do
		local model = models and models:FindFirstChild(layers.model or id)
		local style: any = bulletLook.styles
		for step in string.gmatch(id, "[^.]+") do
			style = style and style[step]
		end
		if model and style then
			local bits, tail = {}, 0
			for _, l in ipairs(layers) do
				local part = model:FindFirstChild(l[1])
				local size, at = part and part:GetAttribute("LookSize"), part and part:GetAttribute("LookOffset")
				if size and at then
					size, at = size * (layers.scale or 1), at * (layers.scale or 1)
					table.insert(bits, { "mesh", size, l[2], l[3] or 0, CFrame.new(at), l[4], mesh = part, turn = l.turn,
						wing = l.wing, hinge = l.hinge, elbow = l.elbow, amp = l.amp })
					if l[1] ~= "aura" then tail = math.max(tail, at.Z + size.Z / 2) end
				end
			end
			if #bits > 0 then
				-- (The shape is the show now: its streak is only a thin wisp, and it and everything else left behind
				-- (a shot style's line, strands and bursts) start where the shape ends, not over it.)
				style.bits, style.tail = bits, tail
				local t, own = style.trail, layers.trail or {}
				if t and not layers.keepTrail then style.trail = { w = own.w or 0.12, life = own.life or 0.05, z = tail, fade = own.fade or 0.65, t[1], t[2] } end
				if layers.sparkle then style.sparkle = layers.sparkle end
			end
		end
	end
end

bulletLook.movers = {} -- root -> its moving bits (wings that flap, points that turn), bent every frame
bulletLook.strands = {} -- root -> the streaks of its strands (see bulletLook.build)

-- A streak behind a part (t: w wide and z back, life seconds long, fading from colour t[1] to t[2]), off until the
-- shot starts moving.
function bulletLook.ribbon(part, t, s)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-t.w / 2, 0, (t.z or 0)) * s
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(t.w / 2, 0, (t.z or 0)) * s
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.FaceCamera = true
	trail.Lifetime = t.life
	trail:SetAttribute("Life", t.life) -- (the full length; perf trims it)
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(t[1], t[2])
	trail.Transparency = NumberSequence.new(t.fade or 0.25, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Enabled = false
	trail.Parent = part
	return trail
end

function bulletLook.build(style, s)
	local root = Instance.new("Part")
	root.Name = "Bullet"
	root.Size = Vector3.one * 0.2
	root.Transparency = 1
	root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch, root.CastShadow = true, false, false, false, false
	for _, bit in ipairs(style.bits) do
		local shape, size, color, transparency, offset, material = bit[1], bit[2], bit[3], bit[4], bit[5], bit[6]
		local p = shape == "mesh" and bit.mesh:Clone() or Instance.new("Part") -- (a mesh: a layer made in Blender, see above)
		if shape == "ball" then p.Shape = Enum.PartType.Ball elseif shape == "cyl" then p.Shape = Enum.PartType.Cylinder end
		p.Size = size * s
		if shape == "egg" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Color, p.Transparency, p.Material = color, transparency or 0, material or Enum.Material.Neon
		if bit.name then p.Name = bit.name end
		p.Anchored, p.Massless, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, true, false, false, false, false
		offset = offset or CFrame.identity
		p.CFrame = CFrame.new(offset.Position * s) * offset.Rotation
		if bit.wing or bit.turn or bit.roll then
			-- A moving bit hangs on a Weld, so its C0 can be bent each frame (bulletLook.animate).
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1 = root, p
			weld.C0 = p.CFrame
			weld.Parent = p
			bulletLook.movers[root] = bulletLook.movers[root] or {}
			table.insert(bulletLook.movers[root], { weld = weld, base = weld.C0, side = bit.wing, hinge = CFrame.new((bit.hinge or Vector3.zero) * s), elbow = bit.elbow and CFrame.new(bit.elbow * s), amp = bit.amp or 1, turn = bit.turn, roll = bit.roll })
		else
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = root, p
			weld.Parent = p
		end
		p.Parent = root
		if bit.strand then
			-- (A strand: a bit with a thin streak of its own, which twists round the shot when the bit rolls.)
			bulletLook.strands[root] = bulletLook.strands[root] or {}
			table.insert(bulletLook.strands[root], bulletLook.ribbon(p, bit.strand, s))
		end
	end
	if style.sparkle then
		local e = Instance.new("ParticleEmitter")
		e.Name = "Sparkle"
		-- (A Blender look's own sparkle can say how big, how long, and in what: see bulletLook.MESHES.)
		local sp = style.sparkle
		e.Texture = sp.texture or "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(sp.color)
		e.LightEmission = 1
		e.Size = NumberSequence.new((sp.size or 0.35) * s, 0)
		e.Lifetime = sp.life and NumberRange.new(sp.life * 0.6, sp.life) or NumberRange.new(0.35, 0.7)
		e.Rate = style.sparkle.rate
		e:SetAttribute("Rate", style.sparkle.rate) -- (the full rate; perf trims it)
		e.Speed = NumberRange.new(0.5, 1.5)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Parent = root
	end
	if style.drops then
		-- A shot style's burst in miniature, left behind along the way (and staying where it was left).
		local d = style.drops
		local e = Instance.new("ParticleEmitter")
		e.Name = "Drops"
		e.Texture = "rbxassetid://" .. d.burst
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Color = ColorSequence.new(d.glow, d.tail)
		e.LightEmission = d.dark and 0.55 or 1 -- (dark smoke and blood would vanish on a dark floor)
		e.LightInfluence = 0
		e.Size = NumberSequence.new(d.size)
		e.Lifetime = NumberRange.new(0.45)
		e.Rate = d.rate
		e:SetAttribute("Rate", d.rate) -- (the full rate; perf trims it)
		e.Speed = NumberRange.new(0)
		e.Rotation = NumberRange.new(0, 360)
		local at = Instance.new("Attachment") -- (behind the shape, see bulletLook.MESHES)
		at.Position = Vector3.new(0, 0, d.at * s)
		at.Parent = root
		e.Parent = at
	end
	local trail = style.trail and bulletLook.ribbon(root, style.trail, s)
	root.Parent = bulletFolder
	return root, trail
end

-- Gives a bullet its look, from the pool if one was used before (one pool per look and size).
function bulletLook.give(b, style)
	-- (Sizes go in steps of an eighth, so a Soul Charger's many charge sizes share a few pools, not dozens.)
	local s = math.floor(math.clamp(b.radius / style.r, 0.5, 3) * (style.show or bulletLook.SHOW) * 8 + 0.5) / 8
	local key = tostring(style) .. s * 8
	-- selene: allow(shadowing)
	local pool = bulletLook.pools[key]
	local root = pool and table.remove(pool)
	local trail = root and root:FindFirstChildOfClass("Trail")
	if not root then root, trail = bulletLook.build(style, s) end
	b.style, b.poolKey, b.part, b.trail = style, key, root, trail
	b.phase = math.random() * math.pi * 2
	b.fx, b.fz = b.vx, b.vz
	root.CFrame = bulletLook.place(b, b.x, b.z, workspace:GetServerTimeNow())
	local streaks = table.clone(bulletLook.strands[root] or {})
	if trail then table.insert(streaks, trail) end
	for _, t in ipairs(streaks) do
		t:Clear() -- (and it's switched on once it starts moving, so it doesn't streak from the pool)
		t.Lifetime = (t:GetAttribute("Life") or t.Lifetime) * (perf.level == 1 and 0.5 or 1)
	end
	-- (Trimmed to the effects level: fewer sparkles, and no halo round a trail shot below the top level.)
	for _, e in ipairs(root:GetDescendants()) do
		if e:IsA("ParticleEmitter") then
			e.Rate = perf.n(e:GetAttribute("Rate") or e.Rate, 0.35, e.Name == "Drops" and 0.3 or 0)
			e.Enabled = e.Rate > 0
		end
	end
	local halo = root:FindFirstChild("Halo")
	if halo then halo.Transparency = perf.level >= 3 and 0.8 or 1 end
end

-- Teammates' shots are drawn fainter than your own, so a red Heartbeat round, a pink rose shard or a possessed
-- Soldier's shot can't pass for an enemy's. (Pooled looks are reused, so yours are set back to full each time.)
function bulletLook.fade(root, faint)
	local k = faint and 0.5 or 0
	if root:IsA("BasePart") then root.LocalTransparencyModifier = k end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then d.LocalTransparencyModifier = k end
	end
end

function bulletLook.drop(b)
	if b.trail then b.trail.Enabled = false end
	for _, t in ipairs(bulletLook.strands[b.part] or {}) do t.Enabled = false end
	for _, e in ipairs(b.part:GetDescendants()) do
		if e:IsA("ParticleEmitter") then e.Enabled = false end
	end
	b.part.CFrame = CFrame.new(0, -500, 0)
	-- selene: allow(shadowing)
	local pool = bulletLook.pools[b.poolKey]
	if not pool then
		pool = {}
		bulletLook.pools[b.poolKey] = pool
	end
	-- (A pool keeps 60 at most: past a burst that needed more, the spares go.)
	if #pool >= 60 then
		bulletLook.movers[b.part], bulletLook.strands[b.part] = nil, nil
		b.part:Destroy()
	else
		table.insert(pool, b.part)
	end
end

-- What some shots leave where they end, fading away (30 at most at once, fewer on a lower effects level): a Heartbeat
-- Revolver shot splats a dark red pool with a few drops round it (bigger for a heart); a Bone Buster pellet breaks
-- into chips of bone.
bulletLook.splats = {}
function bulletLook.splat(pos, big, bone)
	local most = perf.n(30, 0.5, 0.2)
	if most < 1 then return end
	while #bulletLook.splats >= most do
		local old = table.remove(bulletLook.splats, 1)
		old:Destroy()
	end
	local model = Instance.new("Model")
	local size = (big and 1.6 or 1) * (0.8 + math.random() * 0.4)
	local function drop(x, z, d, color)
		make("Part", {
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, d, d), CFrame = CFrame.new(x, 0.23, z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color, Material = Enum.Material.SmoothPlastic, Transparency = 0.1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		}, model)
	end
	if bone then
		for k = 1, perf.level >= 2 and 4 or 2 do
			local a, r = math.random() * math.pi * 2, k == 1 and 0 or 0.3 + math.random() * 0.5
			make("Part", {
				Size = Vector3.new(0.12 + math.random() * 0.14, 0.07, 0.07 + math.random() * 0.08),
				CFrame = CFrame.new(pos.X + math.cos(a) * r, 0.24, pos.Z + math.sin(a) * r) * CFrame.Angles(0, math.random() * math.pi * 2, 0),
				Color = k % 2 == 0 and Color3.fromRGB(222, 208, 172) or Color3.fromRGB(240, 232, 208), Material = Enum.Material.SmoothPlastic,
				Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			}, model)
		end
	else
		drop(pos.X, pos.Z, size, Color3.fromRGB(120, 6, 28))
		drop(pos.X, pos.Z, size * 0.55, Color3.fromRGB(165, 14, 40))
		for _ = 1, perf.level >= 2 and 3 or 0 do
			local a, r = math.random() * math.pi * 2, size * (0.55 + math.random() * 0.4)
			drop(pos.X + math.cos(a) * r, pos.Z + math.sin(a) * r, size * (0.15 + math.random() * 0.15), Color3.fromRGB(130, 8, 30))
		end
	end
	model.Parent = bulletFolder
	table.insert(bulletLook.splats, model)
	task.delay(1.2, function()
		if not model.Parent then return end
		for _, p in ipairs(model:GetChildren()) do TweenService:Create(p, TweenInfo.new(0.8), { Transparency = 1 }):Play() end
		task.delay(0.85, function()
			local k = table.find(bulletLook.splats, model)
			if k then table.remove(bulletLook.splats, k) end
			model:Destroy()
		end)
	end)
end

-- Where a bullet's look goes this frame: pointing where it's heading, spinning or tumbling if it does.
function bulletLook.place(b, x, z, now)
	local style = b.style
	local dx, dz = x - (b.lx or x), z - (b.lz or z)
	if dx * dx + dz * dz > 1e-6 then b.fx, b.fz = dx, dz end
	local pos = Vector3.new(x, Y + (b.lift and b.lift * math.clamp(1 - (now - (b.born or b.t0)) / 0.12, 0, 1) or 0), z)
	local cf = (b.fx ~= 0 or b.fz ~= 0) and CFrame.lookAt(pos, pos + Vector3.new(b.fx, 0, b.fz)) or CFrame.new(pos)
	if style.faceCam then cf = CFrame.lookAt(pos, camera.CFrame.Position) end
	local age = now - (b.born or b.t0)
	if b.stuck then
		-- (A stuck Revenant Blade: its tip sunk in the floor, still, its hilt up.)
		cf = CFrame.new(pos - Vector3.new(0, Y - 1.1, 0)) * cf.Rotation * CFrame.Angles(math.rad(-55), 0, 0)
	elseif style.spin then
		cf *= CFrame.Angles(0, age * style.spin + b.phase, 0)
	elseif style.tumble then
		cf *= CFrame.Angles(age * style.tumble + b.phase, b.phase, 0)
	end
	if style.sway then cf *= CFrame.new(math.sin(now * 12 + b.phase) * style.sway, 0, 0) end
	if style.flicker and math.random() < 0.5 then cf *= CFrame.Angles(0, 0, math.pi) end -- (a Storm Coil bolt's zigzag jumps)
	if b.trail and b.lx and not b.trail.Enabled then b.trail.Enabled = true end
	local strands = bulletLook.strands[b.part]
	if strands and b.lx and not strands[1].Enabled then
		for _, t in ipairs(strands) do t.Enabled = true end
	end
	if bulletLook.movers[b.part] then
		bulletLook.animate(b.part, style.flap and math.sin(now * style.flap[1] + b.phase) * style.flap[2] or 0, now + b.phase)
	end
	if b.ecg then bulletLook.ecg(b, Vector3.new(x, Y, z)) end
	return cf
end

-- Bends a look's moving bits: wings to flap radians (each part by its amp, about its shoulder), turning bits to
-- their angle at time t.
function bulletLook.animate(root, flap, t)
	for _, m in ipairs(bulletLook.movers[root] or {}) do
		if m.elbow then
			m.weld.C0 = m.hinge * CFrame.Angles(0, 0, m.side * flap) * m.hinge:Inverse() * m.elbow * CFrame.Angles(0, 0, m.side * flap * (m.amp - 1)) * m.elbow:Inverse() * m.base
		elseif m.side then
			m.weld.C0 = m.hinge * CFrame.Angles(0, 0, m.side * flap * m.amp) * m.hinge:Inverse() * m.base
		elseif m.roll then
			-- (Round the way it flies. t is server time, billions of seconds: the angle's wrapped here, in full
			-- precision, as CFrame would lose it.)
			m.weld.C0 = CFrame.Angles(0, 0, (t * m.roll) % (math.pi * 2)) * m.base
		else
			m.weld.C0 = CFrame.Angles(0, t * m.turn, 0) * m.base
		end
	end
end

-- A gun's look in a cosmetic trail's colours (Shared.TRAILS): the shot itself keeps its own shape and colours (a nail
-- stays a nail), its see-through glows take the glow colour, and the streak behind it fades to the tail colour.
-- Made once per look and trail; Prism makes eight, one per hue, and each shot takes the next.
bulletLook.skins, bulletLook.hue = {}, 0
function bulletLook.skin(style, c)
	local hue
	if c.rainbow then
		bulletLook.hue = (bulletLook.hue + 1) % 8
		hue = bulletLook.hue
	end
	local key = tostring(style) .. c.id .. (hue or "")
	if bulletLook.skins[key] then return bulletLook.skins[key] end
	local core, glow, tail = c.core, c.glow, c.tail
	if hue then core, glow, tail = Color3.fromHSV(hue / 8, 0.25, 1), Color3.fromHSV(hue / 8, 0.9, 1), Color3.fromHSV(hue / 8, 1, 0.6) end
	local skin = table.clone(style)
	skin.bits = {}
	for _, bit in ipairs(style.bits) do
		local copy = table.clone(bit)
		if not bit[6] and (bit[4] or 0) >= 0.3 then copy[3] = glow end
		table.insert(skin.bits, copy)
	end
	-- (A trail is bought to be seen: a long, wide streak that starts bright, a soft halo round the shot, and sparkles.
	-- A look that would vanish under all that, like the Gear Grinder's, says how wide a trail in skinW, and gets no
	-- halo and fewer sparkles.)
	local t = style.trail
	skin.trail = { w = style.skinW or math.max(t and t.w or 0, style.r * 2.2) * 1.2, life = 0.32, z = t and t.z, fade = 0, core:Lerp(glow, 0.35), tail }
	local show = style.show or bulletLook.SHOW
	if c.burst then
		-- A shot style: a thin bright line, its strands round it (each a bit with a streak of its own, rolling round
		-- the way it flies or not), and its burst in miniature left along the way. Sizes in studs, however big the
		-- look is drawn. No halo.
		skin.trail = { w = (c.line or 0.4) / show, life = 0.4, z = t and t.z, fade = 0, core, glow }
		for k, sd in ipairs(c.strands or {}) do
			local from, to = k % 2 == 1 and core or glow, k % 2 == 1 and glow or tail
			table.insert(skin.bits, { "ball", Vector3.one * 0.3 / show, from, 0, CFrame.new(0, 0, style.tail or 0) * CFrame.Angles(0, 0, sd.phase or 0) * CFrame.new(sd.r / show, 0, 0), roll = sd.roll,
				strand = { w = (sd.w or 0.3) / show, life = sd.life or 0.45, fade = 0, from, to } })
		end
		skin.drops = c.drops and { burst = c.burst, rate = c.drops.rate, size = c.drops.size * 0.7, dark = c.dark, glow = glow, tail = tail, at = style.tail or 0 }
	elseif not style.skinW then
		-- (About 2.6 studs across however big the look is drawn, so a big look like the censer's doesn't get a huge one.)
		table.insert(skin.bits, { "ball", Vector3.one * 2.6 / show, glow, 0.8, name = "Halo" })
	end
	skin.sparkle = { color = glow, rate = (c.sparkle or (c.burst and 6 or 18)) * (style.skinW and 0.35 or 1) }
	skin.glow = glow -- (what its hits and muzzle flashes burst in)
	bulletLook.skins[key] = skin
	return skin
end

-- The shot style someone's shots wear (Shared.TRAILS): their Trail, or yours on the Firing Range, the one you're
-- trying there (none for plain shots).
function range.styleOf(p)
	if p == player and range.on and range.try ~= nil then return range.try or nil end
	return Shared.COSMETIC_BY_ID[p:GetAttribute("Trail") or ""]
end

local function addBullet(b)
	local p
	local bone = b.boomerang and ReplicatedStorage:FindFirstChild("GunModels") and ReplicatedStorage.GunModels:FindFirstChild("boomerang")
	if bone then
		-- A Bone Boomerang flies as the real thing, spinning (see the bullet loop), not as a ball.
		p = bone:Clone()
		p.Size = bone.Size * (2.8 / math.max(bone.Size.X, bone.Size.Y))
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.CFrame = CFrame.new(b.x, Y, b.z)
		p.Parent = bulletFolder
		b.part, b.own = p, true
		b.lx, b.lz = b.x, b.z
		table.insert(bullets, b)
		return
	end
	local style = b.kind and bulletLook.styles[b.kind]
	if style then
		if style.variants then style = style.variants[math.random(#style.variants)] end
		if style.charged and b.radius >= style.r * 1.8 then style = style.charged end
		local level = style.cool and b.owner and b.owner:GetAttribute("RadLevel") or 0
		if level >= 4 then style = level >= 8 and style.cool.hot or style.cool end
		if b.kind == "rad" then b.ecg = level end -- (a heart monitor's trace behind it, see bulletLook.ecg)
		-- The shooter's trail, on gun shots (not a possessed body's, and never the Crow Caller's birds).
		-- A gun shot starts level with the shooter's gun and drops to the bullets' height in its first moment.
		local held = b.owner and Shared.ATTACKS[b.kind] and Shared.ATTACKS[b.kind].gun and b.owner.Character and b.owner.Character:FindFirstChild("HeldGun")
		local heldPart = held and held:FindFirstChildWhichIsA("BasePart")
		if heldPart then b.lift = math.clamp(heldPart.Position.Y - Y, 0, 2) end
		local trail = b.owner and range.styleOf(b.owner)
		if trail and Shared.ATTACKS[b.kind] and Shared.ATTACKS[b.kind].gun and not style.flap then
			style = bulletLook.skin(style, trail)
			b.cos = trail -- (its hits and kills play the style's effects)
		end
		bulletLook.give(b, style)
		bulletLook.fade(b.part, b.owner ~= nil and b.owner ~= player)
		b.lx, b.lz = b.x, b.z
		table.insert(bullets, b)
		return
	end
	p = table.remove(pool)
	if not p then
		p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Parent = bulletFolder
	end
	p.Size = Vector3.one * b.radius * 2
	p.Color = b.color
	-- Enemy bullets have a look nothing else has, so they read at a glance on any floor (and to colourblind eyes): a
	-- white-hot core, a pink glow round it, and a dark ring under it that outlines it from above. The glow and ring are
	-- handle adornments, which draw cheaply and follow the part.
	local glow, ring = p:FindFirstChild("Glow"), p:FindFirstChild("Ring")
	if b.enemy then
		if not glow then
			glow = make("SphereHandleAdornment", { Name = "Glow", Adornee = p, Color3 = b.color, Transparency = 0.35, ZIndex = 1 }, p)
			ring = make("CylinderHandleAdornment", { Name = "Ring", Adornee = p, Color3 = Color3.fromRGB(12, 6, 20), Transparency = 0.15, Height = 0.08, ZIndex = 0 }, p)
		end
		-- (On a small screen they're drawn a third bigger, so the shots you must dodge aren't the smallest things on it.
		-- Only drawn: what hits you is the same size.)
		local k = camera.ViewportSize.Y < 520 and 1.35 or 1
		p.Size = Vector3.one * b.radius * 1.1 * k
		p.Color = Color3.fromRGB(255, 230, 240)
		glow.Radius = b.radius * k
		ring.Radius = b.radius * 1.5 * k
		ring.CFrame = CFrame.new(0, -b.radius * 0.9, 0) * CFrame.Angles(math.rad(90), 0, 0)
	end
	if glow then
		glow.Visible = b.enemy == true
		ring.Visible = b.enemy == true
	end
	p.CFrame = CFrame.new(b.x, Y, b.z)
	b.part = p
	b.lx, b.lz = b.x, b.z
	table.insert(bullets, b)
	if b.id then byId[b.id] = b end
end

local function removeBullet(b)
	if b.dead then return end
	b.dead = true
	if b.own then
		b.part:Destroy()
	elseif b.style then
		if b.kind == "rad" or b.kind == "buster" then bulletLook.splat(b.part.Position, b.style.faceCam, b.kind == "buster") end
		bulletLook.drop(b)
	else
		b.part.CFrame = CFrame.new(0, -500, 0)
		table.insert(pool, b.part)
	end
	if b.id then byId[b.id] = nil end
end

-- Removes enemy bullets (all of them, or those within radius of pos).
local function clearEnemyBullets(pos, radius)
	local now = workspace:GetServerTimeNow()
	for _, b in ipairs(bullets) do
		if b.enemy and not b.dead then
			local age = now - b.t0
			local x, z = Shared.bulletPos(b.x, b.z, b.vx, b.vz, b.w, age)
			if not pos or ((Vector3.new(x, Y, z) - pos) * flat).Magnitude < radius then
				removeBullet(b)
			end
		end
	end
end

BulletRemote.OnClientEvent:Connect(function(kind, list)
	if kind == "rr" then -- (someone in the Firing Range reloaded their Revenant Blades: list is who)
		local owner = Players:GetPlayerByUserId(list)
		if owner then special.recallBlades(owner) end
	elseif kind == "e" then
		for _, t in ipairs(list) do
			addBullet({ id = t[1], x = t[2], z = t[3], vx = t[4], vz = t[5], t0 = t[6], w = t[7], life = Shared.ENEMY_BULLET_LIFE, radius = Shared.ENEMY_BULLET_RADIUS, color = ENEMY_BULLET, enemy = true })
		end
	else
		local shooters = {}
		for _, t in ipairs(list) do
			-- (Size, piercing and bounces come along when cards change them; t[10] is who fired it.)
			local attack = Shared.ATTACKS[t[6]]
			local owner = t[10] and Players:GetPlayerByUserId(t[10])
			-- (Someone else's Firing Range shot ("r") is only for show, so it starts from the muzzle when it gets here, rather
			-- than where it would be by now: otherwise the first part of its flight is missing.)
			local t0 = kind == "r" and math.max(t[5], workspace:GetServerTimeNow()) or t[5]
			addBullet({ x = t[1], z = t[2], vx = t[3], vz = t[4], t0 = t0, life = attack.life or Shared.PLAYER_BULLET_LIFE, radius = t[7] or attack.radius, color = attack.color, pierce = t[8] or attack.pierce, bounce = kind == "r" and attack.bounce or t[9],
				home = attack.home, boomerang = attack.boomerang, curl = attack.curl, recall = attack.recall, owner = owner, kind = t[6] })
			if owner and not Shared.SPLIT_FORMS[t[6]] then shooters[owner] = attack end
		end
		for p, attack in pairs(shooters) do
			gunFx.shot(p, attack)
		end
	end
end)

GoneRemote.OnClientEvent:Connect(function(id)
	local b = byId[id]
	if b then removeBullet(b) end
end)

-- Little effects -----------------------------------------------------------------------------
local fxFolder = Instance.new("Folder")
fxFolder.Name = "Effects"
fxFolder.Parent = workspace

-- An expanding ring on the floor.
-- (from: the radius it starts at, 1 unless given.)
local function ring(pos, radius, color, seconds, from)
	local p = make("Part", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, (from or 1) * 2, (from or 1) * 2), CFrame = CFrame.new(pos.X, 0.3, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = color, Transparency = 0.2,
	}, fxFolder)
	TweenService:Create(p, TweenInfo.new(seconds or 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.2, radius * 2, radius * 2), Transparency = 1 }):Play()
	task.delay(seconds or 0.5, function() p:Destroy() end)
end

-- Shards flying out when something dies.
local function burst(pos, color, count, size)
	for _ = 1, count do
		local p = make("Part", {
			Size = Vector3.one * (size or 0.6), CFrame = CFrame.new(pos), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			Material = Enum.Material.Neon, Color = color,
		}, fxFolder)
		local a = math.random() * math.pi * 2
		local goal = pos + Vector3.new(math.cos(a), 0.3, math.sin(a)) * (4 + math.random() * 4)
		TweenService:Create(p, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(goal) * CFrame.Angles(math.random() * 3, math.random() * 3, 0), Transparency = 1 }):Play()
		task.delay(0.45, function() p:Destroy() end)
	end
end

-- A puff of particles at pos: sparks flying out ("spark"), or a shot style's burst ("burst", c: the style, its
-- 64-frame flipbook played once, size studs across). One emitter per kind, colour and size, kept and moved to each
-- puff (a change would change the puffs still in the air).
bulletLook.puffs = {}
function bulletLook.puff(pos, color, n, kind, c, size)
	if n < 1 then return end
	local key = kind .. color:ToHex() .. (c and c.id or "") .. (size or "")
	local e = bulletLook.puffs[key]
	if not e then
		local holder = make("Part", { Name = "Puff", Size = Vector3.one * 0.2, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		e = make("ParticleEmitter", { Rate = 0, Color = ColorSequence.new(color), LightEmission = 1, LightInfluence = 0, SpreadAngle = Vector2.new(180, 180), Rotation = NumberRange.new(0, 360) }, holder)
		if kind == "burst" then
			e.Texture = "rbxassetid://" .. c.burst
			e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
			e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			e.Size = NumberSequence.new(size)
			e.Lifetime = NumberRange.new(0.5)
			e.Speed = NumberRange.new(0)
			e.LightEmission = c.dark and 0.55 or 1
		elseif kind == "fire" then
			-- (A gun's own hits, bulletLook.HITS: a lick of flame, a puff of smoke, embers drifting off.)
			e.Texture = "rbxasset://textures/particles/fire_main.dds"
			e.Size = NumberSequence.new(1.8, 0)
			e.Lifetime = NumberRange.new(0.25, 0.45)
			e.Speed = NumberRange.new(2, 6)
			e.Drag = 3
		elseif kind == "smoke" then
			e.Texture = "rbxasset://textures/particles/smoke_main.dds"
			e.LightEmission = 0
			e.Size = NumberSequence.new(1.2, 3.2)
			e.Transparency = NumberSequence.new(0.35, 1)
			e.Lifetime = NumberRange.new(0.5, 0.9)
			e.Speed = NumberRange.new(1, 3)
			e.Drag = 2
		elseif kind == "ember" then
			e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			e.Size = NumberSequence.new(0.7, 0)
			e.Lifetime = NumberRange.new(0.3, 0.6)
			e.Speed = NumberRange.new(4, 9)
			e.Drag = 2
		else
			e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			e.Size = NumberSequence.new(1.3, 0)
			e.Lifetime = NumberRange.new(0.14, 0.3)
			e.Speed = NumberRange.new(14, 26)
			e.Drag = 6
		end
		bulletLook.puffs[key] = e
	end
	e.Parent.CFrame = CFrame.new(pos)
	e:Emit(n)
end

-- Each gun's own hit, where it has one (and no shot style's burst takes its place): what its shot does when it
-- lands, made of a few pieces below. at: where, on the shots' plane; mine: your own shot (a teammate's is smaller);
-- b: the shot. Kept small and quick: dozens land a second.
local hitFx = {}
-- Bits flying out flat from at and dropping as they fade: chips, shards, drops ("ball"). n of them, size studs.
function hitFx.bits(at, color, n, size, shape, reach, life)
	n = perf.n(n, 0.5, 0)
	for _ = 1, n do
		local a = math.random() * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local d = size * (0.7 + math.random() * 0.6)
		local part = make("Part", { Shape = shape == "ball" and Enum.PartType.Ball or Enum.PartType.Block,
			Size = shape == "ball" and Vector3.one * d or Vector3.new(d, d * 0.35, d * (0.5 + math.random())),
			CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6), Material = Enum.Material.Neon, Color = color,
			Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		local to = at + dir * reach * (0.5 + math.random() * 0.5) - Vector3.new(0, at.Y - 0.3, 0)
		local t = life * (0.7 + math.random() * 0.5)
		TweenService:Create(part, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = CFrame.new(to) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6) }):Play()
		TweenService:Create(part, TweenInfo.new(t * 0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, t * 0.6), { Transparency = 1 }):Play()
		task.delay(t + 0.05, function() part:Destroy() end)
	end
end
-- A ring spreading out flat from at (a bell's ding, a splash, a soul's shockwave): a circle's outline drawn on a
-- flat hidden part that grows to size studs across, fading as it goes.
function hitFx.ring(at, color, size, life, thick)
	if perf.level < 2 then return end
	local part = make("Part", { Size = Vector3.new(0.6, 0.05, 0.6), CFrame = CFrame.new(at), Transparency = 1, Anchored = true, CanCollide = false,
		CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
	local surface = make("SurfaceGui", { Face = Enum.NormalId.Top, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(256, 256),
		LightInfluence = 0, Brightness = 2 }, part)
	local circle = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, surface)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, circle)
	local stroke = make("UIStroke", { Color = color, Thickness = thick or 22 }, circle)
	TweenService:Create(part, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(size, 0.05, size) }):Play()
	TweenService:Create(stroke, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(life + 0.05, function() part:Destroy() end)
end
-- A stain left on the floor (spilt water, goo, wax), fading after a moment.
function hitFx.stain(at, color, size)
	if perf.level < 2 then return end
	local spot = make("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, size, size),
		CFrame = CFrame.new(at.X, 0.22, at.Z) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Material = Enum.Material.SmoothPlastic,
		Transparency = 0.25, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
	TweenService:Create(spot, TweenInfo.new(0.7, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.6), { Transparency = 1 }):Play()
	task.delay(1.35, function() spot:Destroy() end)
end
-- Music notes floating up out of a hit (the Bell Blunderbuss), drifting apart and fading.
function hitFx.notes(at, color, n)
	n = perf.n(n, 0.5, 0)
	for k = 1, n do
		local board = make("BillboardGui", { Size = UDim2.fromOffset(34, 34), StudsOffsetWorldSpace = Vector3.new(0, 1, 0), LightInfluence = 0 }, fxFolder)
		local holder = make("Part", { Size = Vector3.one * 0.2, CFrame = CFrame.new(at + Vector3.new((math.random() - 0.5) * 1.5, 0, (math.random() - 0.5) * 1.5)),
			Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		board.Adornee = holder
		local label = text(board, { Size = UDim2.fromScale(1, 1), Text = k % 2 == 0 and "♫" or "♪", TextScaled = true, Font = Enum.Font.GothamBlack,
			TextColor3 = color, TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.4 })
		local drift = Vector3.new((math.random() - 0.5) * 2, 4, (math.random() - 0.5) * 2)
		TweenService:Create(board, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = drift }):Play()
		TweenService:Create(label, TweenInfo.new(0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.35), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(0.75, function() board:Destroy() holder:Destroy() end)
	end
end
-- n short streaks glancing off a shield's face at at (normal: the flat way the face points, the side the shot came
-- from; nil: any way), out to either side, gone within a fifth of a second. bright: lit steel (a full block); else
-- dull. None at the lowest effects level.
function hitFx.glance(at, normal, color, n, bright)
	if perf.level < 2 then return end
	local base = math.random() * math.pi * 2
	for k = 1, n do
		local dir
		if normal then
			local side = Vector3.new(-normal.Z, 0, normal.X) * (k % 2 == 0 and 1 or -1)
			dir = (normal * 0.6 + side * (0.8 + math.random() * 0.4) + Vector3.new(0, 0.35, 0)).Unit
		else
			local a = base + k * math.pi
			dir = Vector3.new(math.cos(a), 0.4, math.sin(a)).Unit
		end
		-- (0.2 studs thick: thinner was under a point wide on a phone.)
		local part = make("Part", { Size = Vector3.new(0.2, 0.2, 0.8), CFrame = CFrame.lookAt(at, at + dir), Material = bright and Enum.Material.Neon or Enum.Material.SmoothPlastic,
			Color = color, Transparency = bright and 0.15 or 0, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		local to = at + dir * 1.8
		TweenService:Create(part, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.lookAt(to, to + dir), Size = Vector3.new(0.1, 0.1, 0.3), Transparency = 1 }):Play()
		task.delay(0.17, function() part:Destroy() end)
	end
end
-- n dull chips of stone dropping from at to the floor close by, fading as they fall (under a quarter of a second).
-- Just one at the lowest effects level, so a shot on stone still shows something there.
function hitFx.chips(at, color, n)
	if perf.level < 2 then n = math.min(n, 1) end
	for _ = 1, n do
		local a = math.random() * math.pi * 2
		local part = make("Part", { Size = Vector3.new(0.3, 0.2, 0.26), CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, 0), Material = Enum.Material.Slate,
			Color = color, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		local to = Vector3.new(at.X + math.cos(a) * 1.2, 0.3, at.Z + math.sin(a) * 1.2)
		TweenService:Create(part, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(to) * CFrame.Angles(math.random() * 6, math.random() * 6, 0), Transparency = 1 }):Play()
		task.delay(0.23, function() part:Destroy() end)
	end
end
do
	local C = Color3.fromRGB
	local puff = function(at, color, n, kind) bulletLook.puff(at, color, perf.n(n, 0.5, 0), kind) end
	local spark = function(at, color, n) puff(at, color, n, "spark") end
	bulletLook.HITS = {
		-- Candle Pistol: a lick of flame, a fleck of wax.
		pistol = function(at) puff(at, C(255, 140, 40), 3, "fire") spark(at, C(255, 210, 120), 3) end,
		-- Ecto Repeater: a splash of goo, drops flying.
		repeater = function(at) hitFx.bits(at, C(60, 240, 120), 4, 0.35, "ball", 2.2, 0.35) hitFx.stain(at, C(30, 150, 70), 1.3) end,
		-- Bone Buster and Bone Gatling: chips of bone (the Buster's lie where they land too, bulletLook.splat).
		buster = function(at) hitFx.bits(at, C(240, 232, 205), 3, 0.3, "block", 2.4, 0.35) spark(at, C(255, 245, 220), 2) end,
		vulcan = function(at) spark(at, C(240, 230, 200), 2) end,
		-- Grave Lance: a ring of old bone. (Not purple, though the spear is: a purple ring means "turning weak, take it",
		-- see weakMoment. Nor sky blue, the colour of a table you can flip, see Table flips.)
		lance = function(at) hitFx.ring(at, C(220, 210, 185), 5, 0.3) spark(at, C(220, 190, 255), 4) end,
		-- Coffin Nailer: a shower of sparks off iron.
		nailer = function(at) spark(at, C(255, 230, 160), 8) end,
		-- Wisp Seeker: the little ghost bursts into a pale puff.
		seeker = function(at) puff(at, C(170, 220, 255), 3, "ember") hitFx.ring(at, C(150, 210, 255), 3, 0.25, 16) end,
		-- Soul Charger: a teal shockwave; charged, a big one and soul fire.
		charger = function(at, _, b)
			if b.style == bulletLook.styles.charger.charged then
				hitFx.ring(at, C(90, 255, 215), 10, 0.4, 26) puff(at, C(90, 255, 210), 6, "fire") spark(at, C(200, 255, 240), 6)
			else
				hitFx.ring(at, C(90, 255, 215), 4, 0.25, 18) puff(at, C(150, 255, 230), 4, "ember")
			end
		end,
		-- Heartbeat Revolver: blood flicks (the splat it leaves is bulletLook.splat); a heart's hit pulses a pink ring.
		rad = function(at, _, b)
			hitFx.bits(at, C(200, 20, 50), 3, 0.25, "ball", 1.8, 0.3)
			if b.style and b.style.faceCam then hitFx.ring(at, C(255, 90, 130), 4.5, 0.3, 20) end
		end,
		-- Two-Faced Revolver: a tear splashes; an ember bursts into sparks.
		trick = function(at) hitFx.ring(at, C(110, 175, 255), 3.2, 0.3, 14) hitFx.bits(at, C(120, 190, 255), 4, 0.22, "ball", 1.8, 0.3) hitFx.stain(at, C(70, 120, 200), 1.1) end,
		trick_shotgun = function(at) puff(at, C(255, 120, 30), 2, "fire") puff(at, C(255, 170, 60), 5, "ember") end,
		-- Lich's Lantern: a gout of green ghost fire.
		lantern = function(at) puff(at, C(80, 255, 130), 4, "fire") end,
		-- Revenant Blades: steel on stone.
		revenant = function(at) spark(at, C(200, 240, 255), 5) end,
		-- Bell Blunderbuss: it rings: a golden ring and notes floating up.
		blunderbell = function(at, mine) hitFx.ring(at, C(255, 205, 80), 4, 0.35, 14) if mine then hitFx.notes(at, C(255, 215, 110), 1) end end,
		-- Rose Window: it shatters into glinting glass (and three shards fly on, sent by the server).
		rose = function(at) hitFx.bits(at, C(255, 90, 160), 3, 0.3, "block", 2.6, 0.4) hitFx.bits(at, C(80, 150, 255), 3, 0.3, "block", 2.6, 0.4) spark(at, C(255, 230, 160), 3) end,
		rose_shard = function(at) hitFx.bits(at, C(90, 170, 255), 2, 0.22, "block", 1.8, 0.3) spark(at, C(200, 230, 255), 2) end,
		-- Holy Water Sprayer: a splash with a glint of gold (a stream of them: kept small).
		holy = function(at) hitFx.bits(at, C(110, 190, 255), 2, 0.2, "ball", 1.5, 0.25) spark(at, C(255, 215, 120), 1) end,
		-- Censer Flail: a puff of incense smoke and sparks.
		censer = function(at) puff(at, C(200, 190, 175), 2, "smoke") puff(at, C(255, 150, 60), 4, "ember") end,
		-- Starcaller: a burst of starlight (the stardust it breaks into is sent by the server).
		starcaller = function(at) hitFx.ring(at, C(255, 210, 90), 5, 0.3, 16) puff(at, C(255, 235, 160), 6, "ember") end,
		-- Second Hand and its clock hands: brass sparks; Gear Grinder: a shower of them off steel teeth.
		secondhand = function(at) spark(at, C(255, 215, 120), 4) end,
		clockhand = function(at) spark(at, C(170, 180, 255), 4) end,
		gear = function(at) spark(at, C(255, 225, 150), 9) end,
		-- The garden's. Whirligig: bits of seed-wing (the whirl it becomes is sent by the server); Changeling: a ring of
		-- fey green (not purple, which means "turning weak, take it": see weakMoment); Hummingbird: a prick of green sparks.
		whirligig = function(at) hitFx.bits(at, C(190, 235, 140), 3, 0.25, "block", 2, 0.3) spark(at, C(240, 255, 200), 2) end,
		changeling = function(at) hitFx.ring(at, C(120, 230, 170), 4, 0.3, 16) spark(at, C(250, 230, 255), 3) end,
		hummingbird = function(at) spark(at, C(150, 255, 190), 3) end,
		-- Graftvine: a burst of leaves.
		graft = function(at) hitFx.bits(at, C(130, 210, 95), 4, 0.22, "block", 2, 0.35) spark(at, C(220, 180, 255), 2) end,
	}
	bulletLook.HITS.gear_shard = bulletLook.HITS.gear
end

-- The Heartbeat Revolver's heart monitor (Shared.RAD.ecg): its shots lay a trace behind them, one beat at a time,
-- end to end. With no streak it's a small, plain beat (still easy to see); each beat in a row makes the pulse stronger, the beats longer and
-- the trace hotter, from a bright red to white-hot pink. Each beat is the picture laid flat in the world along the way
-- the shot flies (on the top of a thin hidden part, unlit), so beats join end to end whichever way the shot goes and
-- however the camera is turned (a camera-facing particle only lined up when the camera looked straight down).
bulletLook.ecgPool, bulletLook.ecgLive = {}, {}
function bulletLook.ecg(b, pos)
	local level = math.min(b.ecg, Shared.RAD.max)
	local len = 5 + level * 0.5
	b.ecgFrom = b.ecgFrom or pos
	if ((pos - b.ecgFrom) * flat).Magnitude < len then return end
	local k = level / Shared.RAD.max
	local color = k < 0.5 and Color3.fromRGB(255, 60, 90):Lerp(Color3.fromRGB(255, 45, 85), k * 2) or Color3.fromRGB(255, 45, 85):Lerp(Color3.fromRGB(255, 210, 230), k * 2 - 1)
	local list = Shared.RAD.ecg
	local strength = level == 0 and 1 or level == 1 and 2 or level <= 3 and 3 or level <= 6 and 4 or 5
	local dir = ((pos - b.ecgFrom) * flat).Unit
	while ((pos - b.ecgFrom) * flat).Magnitude >= len do
		local beat = table.remove(bulletLook.ecgPool)
		if not beat then
			local part = make("Part", { Name = "Ecg", Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
			local surface = make("SurfaceGui", { Face = Enum.NormalId.Top, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(256, 256), LightInfluence = 0, Brightness = 2.2 }, part)
			beat = { part = part, gui = surface, image = make("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, surface) }
		end
		beat.part.Size = Vector3.new(len, 0.05, len)
		beat.part.CFrame = CFrame.lookAt(b.ecgFrom + dir * len / 2, b.ecgFrom + dir * len) -- (a top face's picture runs along the part's length)
		beat.image.Image = "rbxassetid://" .. list[math.min(strength, #list)]
		beat.image.ImageColor3, beat.image.ImageTransparency = color, 0
		beat.gui.Enabled = true
		beat.born, beat.life = os.clock(), 0.5 + level * 0.03
		table.insert(bulletLook.ecgLive, beat)
		b.ecgFrom += dir * len
	end
end
-- (Every frame: each beat holds, then fades out over its life, and goes back to the pool.)
function bulletLook.ecgTick()
	local live = bulletLook.ecgLive
	for i = #live, 1, -1 do
		local beat = live[i]
		local t = (os.clock() - beat.born) / beat.life
		if t >= 1 then
			beat.gui.Enabled = false
			table.insert(bulletLook.ecgPool, table.remove(live, i))
		else
			beat.image.ImageTransparency = t < 0.6 and t * 0.25 or 0.15 + (t - 0.6) / 0.4 * 0.85
		end
	end
end
RunService.RenderStepped:Connect(function()
	stage.guard("heart monitor", pcall(bulletLook.ecgTick))
end)

-- Where a player's shot hits something (an enemy, a dummy, a wall): yours does what its gun does (bulletLook.HITS)
-- or sparks in its colour, with a quick flash too; a teammate's only sparks, smaller. A shot style bursts as it says
-- (Shared.TRAILS impact).
function bulletLook.impact(b, pos)
	if not b.style or b.enemy then return end
	local mine = b.owner == player
	local color = b.style.glow or b.color
	local at = Vector3.new(pos.X, Y, pos.Z)
	local c = b.cos
	-- (A gun's own hit where it has one, bulletLook.HITS, unless a shot style's burst takes over; a teammate's is
	-- only its sparks.)
	local own = not (c and c.burst) and bulletLook.HITS[b.kind or ""]
	if own and mine then
		own(at, mine, b)
	else
		bulletLook.puff(at, color, perf.n(mine and 6 or 3, 0.5, 0), "spark")
	end
	if mine and perf.level >= 2 then
		local flash = make("Part", { Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, CFrame = CFrame.new(at), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			Material = Enum.Material.Neon, Color = color, Transparency = 0.15 }, fxFolder)
		TweenService:Create(flash, TweenInfo.new(0.1), { Size = Vector3.one * 3.6, Transparency = 1 }):Play()
		task.delay(0.11, function() flash:Destroy() end)
	end
	if c and c.burst and (mine or perf.level >= 2) then bulletLook.puff(at, color, 1, "burst", c, mine and 5 or 3.5) end
end
-- Where a player's shot is stopped by a raised shield or by stone: in place of bulletLook.impact, only a glint of
-- steel off your own (normal: the shield's facing, nil for stone). The server's "block" effect shows the rest on
-- everyone's screen (blockedHit).
function bulletLook.blocked(b, pos, normal)
	if not b.style or b.enemy or b.owner ~= player then return end
	hitFx.glance(Vector3.new(pos.X, Y, pos.Z), normal, Color3.fromRGB(185, 190, 200), 1, false)
end

-- A crackling bolt of lightning from a to b (the Storm Coil's arcs, sparks on what it stuns, its muzzle): a jagged
-- line of thin neon pieces, a white-hot core in a blue glow, that jumps to a new shape every frame or two and fades
-- over seconds.
local function lightning(a, b, seconds, width)
	local dir = b - a
	local len = dir.Magnitude
	if len < 0.1 then return end
	width = width or 0.14
	local n = math.clamp(math.floor(len / 1.6), 2, 10)
	local side = dir.Unit:Cross(Vector3.yAxis)
	side = side.Magnitude > 0.1 and side.Unit or Vector3.xAxis
	local cores, glows = {}, {}
	for i = 1, n do
		cores[i] = make("Part", { Material = Enum.Material.Neon, Color = Color3.fromRGB(225, 248, 255), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		glows[i] = make("Part", { Material = Enum.Material.Neon, Color = Color3.fromRGB(90, 180, 255), Transparency = 0.6, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
	end
	local wiggle = math.min(1.4, len * 0.2)
	local function shape(fade)
		local pts = { a }
		for i = 1, n - 1 do
			table.insert(pts, a + dir * (i / n) + side * (math.random() - 0.5) * wiggle + Vector3.new(0, (math.random() - 0.5) * wiggle * 0.5, 0))
		end
		table.insert(pts, b)
		for i = 1, n do
			local p, q = pts[i], pts[i + 1]
			local cf = CFrame.lookAt((p + q) / 2, q)
			local l = (q - p).Magnitude
			cores[i].Size, cores[i].CFrame, cores[i].Transparency = Vector3.new(width, width, l + width), cf, fade
			glows[i].Size, glows[i].CFrame, glows[i].Transparency = Vector3.new(width * 3.5, width * 3.5, l + width * 3), cf, 0.6 + 0.4 * fade
		end
	end
	shape(0)
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			task.wait(0.045)
			shape(math.clamp((os.clock() - t0) / seconds, 0, 1) ^ 2)
		end
		for i = 1, n do
			cores[i]:Destroy()
			glows[i]:Destroy()
		end
	end)
end

-- Debris when something breaks, shaped by what it was made of (wood splinters and planks, metal plates and
-- rings, bronze shards and the clapper, pottery chips, iron rods, glass shards):
--   a flash, sparks and a puff of dust where it broke;
--   small bits that hop out, bounce on the floor, settle and fade;
--   big pieces that jump up and then rush at the camera, tumbling and trailing streaks, growing as they come,
--   most whipping past the edges of the screen;
--   and one or two that hit the screen itself: a starburst crack for hard things, a splat of dust with chips
--   sliding down for soft ones, with a jolt.
local shakeUntil = 0

-- Possession effects (Shared.POSSESS_FX), played over the usual purple ring when someone takes a body.
local cosmetic = {}
function cosmetic.bit(size, cf, color, shape)
	return make("Part", { Shape = shape or Enum.PartType.Block, Size = size, CFrame = cf, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Material = Enum.Material.Neon, Color = color }, fxFolder)
end
function cosmetic.fade(p, seconds, goal, style)
	goal.Transparency = goal.Transparency or 1
	TweenService:Create(p, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	task.delay(seconds, function() p:Destroy() end)
end
function cosmetic.possess(id, pos)
	local base = Vector3.new(pos.X, Y, pos.Z)
	if id == "bats" then
		-- Bats fly out and up, flapping (their wings narrow and widen).
		local bats = {}
		for _ = 1, 14 do
			local a = math.random() * math.pi * 2
			local goal = base + Vector3.new(math.cos(a) * (6 + math.random() * 6), 4 + math.random() * 6, math.sin(a) * (6 + math.random() * 6))
			local bat = cosmetic.bit(Vector3.new(1.4, 0.15, 0.6), CFrame.lookAt(base, goal), Color3.fromRGB(45, 20, 70))
			cosmetic.fade(bat, 0.8, { CFrame = CFrame.lookAt(goal, goal + (goal - base)) })
			table.insert(bats, bat)
		end
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < 0.8 do
				for i, bat in ipairs(bats) do
					if bat.Parent then bat.Size = Vector3.new(0.3 + math.abs(math.sin((os.clock() - t0) * 28 + i)) * 1.3, 0.15, 0.6) end
				end
				task.wait()
			end
		end)
		playSound("caw", 2.4)
	elseif id == "lightning" then
		-- A jagged bolt from the sky onto the body, and a flash.
		local top = base + Vector3.new(math.random(-4, 4), 45, math.random(-4, 4))
		local prev = top
		for k = 1, 7 do
			local nxt = k == 7 and base or top:Lerp(base, k / 7) + Vector3.new(math.random(-25, 25) / 10, 0, math.random(-25, 25) / 10)
			cosmetic.fade(cosmetic.bit(Vector3.new(0.4, 0.4, (nxt - prev).Magnitude), CFrame.lookAt((prev + nxt) / 2, nxt), Color3.fromRGB(205, 230, 255)), 0.35, {})
			prev = nxt
		end
		local flash = cosmetic.bit(Vector3.one * 2, CFrame.new(base), WHITE, Enum.PartType.Ball)
		if perf.level >= 2 and not prefs.calm then make("PointLight", { Color = Color3.fromRGB(190, 220, 255), Brightness = 6, Range = 30 }, flash) end
		cosmetic.fade(flash, 0.3, { Size = Vector3.one * 9 })
		ring(base, 12, Color3.fromRGB(170, 210, 255), 0.4)
		playSound("blank", 0.45)
		shakeUntil = math.max(shakeUntil, os.clock() + 0.2)
	elseif id == "vortex" then
		-- Souls spiral in from all around and burst into the body.
		local motes = {}
		for _ = 1, 12 do
			table.insert(motes, cosmetic.bit(Vector3.one * 0.7, CFrame.new(base), Color3.fromRGB(150, 255, 230), Enum.PartType.Ball))
		end
		ring(base, 11, Color3.fromRGB(190, 110, 255), 0.7)
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < 0.65 do
				local k = (os.clock() - t0) / 0.65
				for i, m in ipairs(motes) do
					local a = i / #motes * math.pi * 2 + k * 9
					m.CFrame = CFrame.new(base + Vector3.new(math.cos(a) * 11 * (1 - k), 1 + k * 2, math.sin(a) * 11 * (1 - k)))
				end
				task.wait()
			end
			for _, m in ipairs(motes) do m:Destroy() end
			burst(base + Vector3.new(0, 2, 0), Color3.fromRGB(200, 130, 255), 12, 0.5)
		end)
		playSound("possess", 0.8)
	elseif id == "embers" then
		-- Embers swirl up out of the body.
		for _ = 1, 24 do
			local e = cosmetic.bit(Vector3.one * (0.25 + math.random() * 0.3), CFrame.new(base + Vector3.new(math.random(-20, 20) / 10, 0, math.random(-20, 20) / 10)),
				math.random() < 0.5 and Color3.fromRGB(255, 140, 40) or Color3.fromRGB(255, 215, 90))
			local goal = e.Position + Vector3.new(math.random(-40, 40) / 10, 6 + math.random() * 6, math.random(-40, 40) / 10)
			cosmetic.fade(e, 0.8 + math.random() * 0.5, { CFrame = CFrame.new(goal) * CFrame.Angles(math.random() * 3, math.random() * 3, 0), Size = Vector3.one * 0.1 })
		end
		ring(base, 9, Color3.fromRGB(255, 150, 50), 0.45)
	end
end
-- A shot style's kill, over an enemy (or a range dummy) its shot finished: its burst, big, and its kill if it has
-- one (Shared.TRAILS).
function cosmetic.kill(c, pos)
	local base = Vector3.new(pos.X, Y, pos.Z)
	local glow = c.glow or Color3.fromHSV(bulletLook.hue / 8, 0.9, 1)
	if c.burst then
		bulletLook.puff(base, glow, 1, "burst", c, 13)
		ring(base, 9, glow, 0.55)
	end
	if c.kill == "ghost" then
		-- Soul-flame bursts where it stood and a ghost rises out of it, swaying and wailing, its face turned up to
		-- the camera, and fades.
		-- (Drawn big, like the bullet looks, to read from up where the camera is.)
		local k = 1.9
		local flash = cosmetic.bit(Vector3.one * 3, CFrame.new(base), WHITE, Enum.PartType.Ball)
		cosmetic.fade(flash, 0.2, { Size = Vector3.one * 8 })
		local head = cosmetic.bit(Vector3.one * 2.1 * k, CFrame.new(base), glow, Enum.PartType.Ball)
		local body = cosmetic.bit(Vector3.new(2, 2.8, 1.6) * k, CFrame.new(base), glow)
		make("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, body)
		local tail = cosmetic.bit(Vector3.new(1.1, 1.8, 0.9) * k, CFrame.new(base), glow)
		make("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, tail)
		local dark = Color3.fromRGB(10, 30, 18)
		local face = {
			{ cosmetic.bit(Vector3.new(0.42, 0.62, 0.3) * k, CFrame.new(base), dark, Enum.PartType.Ball), CFrame.new(-0.42 * k, 0.2 * k, -0.92 * k) },
			{ cosmetic.bit(Vector3.new(0.42, 0.62, 0.3) * k, CFrame.new(base), dark, Enum.PartType.Ball), CFrame.new(0.42 * k, 0.2 * k, -0.92 * k) },
			{ cosmetic.bit(Vector3.new(0.5, 0.7, 0.3) * k, CFrame.new(base), dark, Enum.PartType.Ball), CFrame.new(0, -0.5 * k, -0.92 * k) },
		}
		for _, f in ipairs(face) do f[1].Material = Enum.Material.SmoothPlastic end
		local parts = { head, body, tail, face[1][1], face[2][1], face[3][1] }
		playSound("dieGhost", 0.8)
		task.spawn(function()
			local t0, life = os.clock(), 1.6
			while os.clock() - t0 < life do
				local t = os.clock() - t0
				local u = t / life
				local at = base + Vector3.new(math.sin(t * 5) * 1.2, 2 + (1 - (1 - u) ^ 2) * 12, 0)
				local cf = CFrame.lookAt(at, at + Vector3.new(0, 1.1, 1)) * CFrame.Angles(0, 0, math.sin(t * 5) * 0.2)
				head.CFrame = cf
				body.CFrame = cf * CFrame.new(0, -1.5 * k, 0.3 * k)
				tail.CFrame = cf * CFrame.new(math.sin(t * 9) * 0.25 * k, -3 * k, 0.6 * k)
				for _, f in ipairs(face) do f[1].CFrame = cf * f[2] end
				local fade = math.clamp((u - 0.55) / 0.45, 0, 1)
				head.Transparency, body.Transparency, tail.Transparency = 0.1 + fade * 0.9, 0.3 + fade * 0.7, 0.5 + fade * 0.5
				for _, f in ipairs(face) do f[1].Transparency = fade end
				task.wait()
			end
			for _, p in ipairs(parts) do p:Destroy() end
		end)
	end
end
local debris = {
	PROFILES = {
		wood = { shapes = { "splinter", "plank", "chip", "splinter" }, material = Enum.Material.WoodPlanks, fly = 7, floor = 10, dust = Color3.fromRGB(150, 120, 90) },
		metal = { shapes = { "plate", "shard", "ring", "plate" }, material = Enum.Material.Metal, fly = 7, floor = 8, sparks = 26, dust = Color3.fromRGB(70, 60, 60), flash = Color3.fromRGB(255, 150, 70), crack = true },
		bronze = { shapes = { "plate", "shard", "clapper", "shard" }, material = Enum.Material.Metal, fly = 9, floor = 10, sparks = 32, dust = Color3.fromRGB(200, 160, 90), flash = Color3.fromRGB(255, 210, 120), crack = true },
		pottery = { shapes = { "chip", "plate", "chip" }, material = Enum.Material.Sandstone, fly = 4, floor = 8, dust = Color3.fromRGB(170, 140, 110) },
		iron = { shapes = { "rod", "chip", "rod" }, material = Enum.Material.Metal, fly = 3, floor = 6, sparks = 20, dust = Color3.fromRGB(60, 55, 60), flash = Color3.fromRGB(255, 180, 90), crack = true },
		glass = { shapes = { "shard", "shard", "chip" }, material = Enum.Material.Glass, fly = 8, floor = 12, sparks = 12, dust = Color3.fromRGB(200, 220, 255), crack = true, glass = true },
		stone = { shapes = { "chip", "plate", "chip", "chip" }, material = Enum.Material.Slate, fly = 9, floor = 16, dust = Color3.fromRGB(165, 155, 150), crack = true },
		clockwork = { shapes = { "gear", "hand", "gear", "spring", "splinter" }, material = Enum.Material.Metal, fly = 9, floor = 14, sparks = 22, dust = Color3.fromRGB(150, 120, 90), flash = Color3.fromRGB(255, 210, 130), crack = true },
	},
}

-- One piece of debris (not yet parented) and its size.
function debris.piece(shape, color, material)
	local r = math.random
	local size, class, partShape
	if shape == "splinter" then
		size = Vector3.new(0.22 + r() * 0.2, 0.22, 1.4 + r() * 1.2)
	elseif shape == "plank" then
		size = Vector3.new(0.8 + r() * 0.5, 0.22, 1.6 + r())
	elseif shape == "chip" then
		size, class = Vector3.one * (0.4 + r() * 0.45), "WedgePart"
	elseif shape == "shard" then
		size, class = Vector3.new(0.1, 0.8 + r() * 0.9, 0.6 + r() * 0.7), "WedgePart"
	elseif shape == "plate" then
		size = Vector3.new(0.9 + r() * 0.7, 0.16, 0.7 + r() * 0.6)
	elseif shape == "ring" then
		size, partShape = Vector3.new(0.25, 1.3, 1.3), Enum.PartType.Cylinder
	elseif shape == "clapper" then
		size, partShape = Vector3.one * 0.8, Enum.PartType.Ball
	elseif shape == "gear" then
		-- (Clockwork keeps its own colours, whatever the case was made of: brass gears, blued hands, copper springs.)
		local d = 0.9 + r() * 0.9
		size, partShape, color = Vector3.new(0.22, d, d), Enum.PartType.Cylinder, Color3.fromRGB(215, 170, 85)
	elseif shape == "hand" then
		size, color = Vector3.new(0.14, 0.08, 1.3 + r()), Color3.fromRGB(60, 70, 125)
	elseif shape == "spring" then
		size, partShape, color = Vector3.new(0.5, 0.55, 0.55), Enum.PartType.Cylinder, Color3.fromRGB(200, 115, 70)
	else -- rod
		size = Vector3.new(0.2, 0.2, 1.5 + r())
	end
	local p = make(class or "Part", { Size = size, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = material,
		Color = color:Lerp(Color3.new(0, 0, 0), r() * 0.35), TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth })
	if partShape then p.Shape = partShape end
	return p, size
end

-- The flash, sparks and dust where it broke.
function debris.puff(pos, p)
	local holder = make("Part", { Size = Vector3.one * 0.2, CFrame = CFrame.new(pos), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 }, fxFolder)
	make("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(p.dust), Enabled = false, LightInfluence = 0.6,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 6.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(6, 13), SpreadAngle = Vector2.new(180, 180), Drag = 4,
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-70, 70), Acceleration = Vector3.new(0, 3, 0),
	}, holder):Emit(perf.n(12))
	if p.sparks then
		make("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(p.flash or Color3.fromRGB(255, 200, 120)), Enabled = false, LightEmission = 1,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) }),
			Lifetime = NumberRange.new(0.3, 0.75), Speed = NumberRange.new(18, 36), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -45, 0), Drag = 1.5,
		}, holder):Emit(perf.n(p.sparks))
	end
	if p.flash and perf.level >= 2 and not prefs.calm then
		local light = make("PointLight", { Color = p.flash, Range = 20, Brightness = 4 }, holder)
		TweenService:Create(light, TweenInfo.new(0.35), { Brightness = 0 }):Play()
	end
	task.delay(1.5, function() holder:Destroy() end)
end

-- Small bits that hop out, bounce, settle on the floor and fade.
function debris.floorBits(pos, color, p, n)
	local bits = {}
	for _ = 1, perf.n(n) do
		local part, size = debris.piece(p.shapes[math.random(#p.shapes)], color, p.material)
		part.Size = size * 0.55
		if p.glass then part.Transparency, part.Reflectance = 0.25, 0.3 end
		part.CFrame = CFrame.new(pos)
		part.Parent = fxFolder
		local a, speed = math.random() * math.pi * 2, 8 + math.random() * 11
		table.insert(bits, {
			part = part, pos = pos + Vector3.new(0, 0.6, 0), half = part.Size.Y / 2, rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			vel = Vector3.new(math.cos(a) * speed, 10 + math.random() * 13, math.sin(a) * speed),
			spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 22,
		})
	end
	local t0, last = os.clock(), os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local dt, age = math.min(now - last, 0.05), now - t0
		last = now
		for _, b in ipairs(bits) do
			if b.vel then
				b.vel += Vector3.new(0, -70 * dt, 0)
				b.pos += b.vel * dt
				b.rot *= CFrame.Angles(b.spin.X * dt, b.spin.Y * dt, b.spin.Z * dt)
				local floorY = 0.2 + b.half
				if b.pos.Y < floorY and b.vel.Y < 0 then
					b.pos = Vector3.new(b.pos.X, floorY, b.pos.Z)
					if b.vel.Y < -9 then
						b.vel = Vector3.new(b.vel.X * 0.5, -b.vel.Y * 0.35, b.vel.Z * 0.5) -- bounce
						b.spin *= 0.5
					else
						b.vel = nil -- settled, lying (nearly) flat
						b.rot = CFrame.Angles(0, math.random() * 6, 0) * CFrame.Angles((math.random() - 0.5) * 0.4, 0, (math.random() - 0.5) * 0.4)
					end
				end
			end
			b.part.CFrame = CFrame.new(b.pos) * b.rot
			if age > 2.6 then b.part.Transparency = math.max(b.part.Transparency, math.min(1, (age - 2.6) / 0.6)) end
		end
		if age > 3.2 then
			conn:Disconnect()
			for _, b in ipairs(bits) do b.part:Destroy() end
		end
	end)
end

-- A piece hitting the screen at a world spot just in front of the camera.
function debris.impact(worldPos, color, p)
	local sp = camera:WorldToViewportPoint(worldPos)
	local center = Vector2.new(sp.X, sp.Y)
	local hold = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 70 }, gui)
	shakeUntil = math.max(shakeUntil, os.clock() + 0.15)
	local function line(from, angle, len, width, alpha)
		local dir = Vector2.new(math.cos(angle), math.sin(angle))
		local mid = from + dir * len / 2
		make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(mid.X, mid.Y), Size = UDim2.fromOffset(len, width), Rotation = math.deg(angle),
			BackgroundColor3 = Color3.fromRGB(235, 240, 255), BackgroundTransparency = alpha or 0.15, BorderSizePixel = 0, ZIndex = 71 }, hold)
		return from + dir * len
	end
	if p.crack then
		-- A starburst of jagged cracks with forks, rings of smaller cracks, a white flash at the heart.
		playSound("ehit", 2.6)
		local arms = math.random(6, 9)
		for i = 1, arms do
			local angle = i / arms * math.pi * 2 + (math.random() - 0.5) * 0.5
			local reach = 50 + math.random() * 110
			local at = center
			for seg = 1, 3 do
				local len = reach / 3 * (0.7 + math.random() * 0.6)
				at = line(at, angle, len, 3.2 - seg * 0.8)
				if math.random() < 0.55 then line(at, angle + (math.random() < 0.5 and -1 or 1) * (0.45 + math.random() * 0.45), len * 0.65, 1.3, 0.3) end
				angle += (math.random() - 0.5) * 0.6
			end
		end
		for ringN = 1, 2 do
			local radius = 16 * ringN + math.random() * 10
			for i = 1, 8 do
				local angle = i / 8 * math.pi * 2 + math.random() * 0.3
				local from = center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
				line(from, angle + math.pi / 2, radius * 0.75, 1.4, 0.35)
			end
		end
		if p.glass then
			-- Glass leaves a few coloured flecks stuck in the crack.
			for _ = 1, 6 do
				make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X + (math.random() - 0.5) * 80, center.Y + (math.random() - 0.5) * 60), Size = UDim2.fromOffset(6, 10),
					Rotation = math.random() * 360, BackgroundColor3 = color, BackgroundTransparency = 0.3, BorderSizePixel = 0, ZIndex = 71 }, hold)
			end
		end
		local flash = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X, center.Y), Size = UDim2.fromOffset(24, 24), BackgroundColor3 = WHITE, BackgroundTransparency = 0.05, ZIndex = 72 }, hold)
		round(flash, 40)
		TweenService:Create(flash, TweenInfo.new(0.25), { Size = UDim2.fromOffset(80, 80), BackgroundTransparency = 1 }):Play()
	else
		-- A splat of dust and chips sliding down the glass.
		playSound("door", 1.4)
		local splat = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X, center.Y), Size = UDim2.fromOffset(30, 26), BackgroundColor3 = p.dust, BackgroundTransparency = 0.2, ZIndex = 71 }, hold)
		round(splat, 90)
		TweenService:Create(splat, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(160, 120), BackgroundTransparency = 0.65 }):Play()
		for _ = 1, 8 do
			local chip = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X + (math.random() - 0.5) * 70, center.Y + (math.random() - 0.5) * 44), Size = UDim2.fromOffset(6 + math.random() * 11, 4 + math.random() * 8),
				Rotation = math.random() * 360, BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), math.random() * 0.4), BorderSizePixel = 0, ZIndex = 72 }, hold)
			TweenService:Create(chip, TweenInfo.new(0.9 + math.random() * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = chip.Position + UDim2.fromOffset((math.random() - 0.5) * 30, 140 + math.random() * 130), Rotation = chip.Rotation + (math.random() - 0.5) * 220, BackgroundTransparency = 1 }):Play()
		end
	end
	task.delay(0.55, function()
		for _, d in ipairs(hold:GetDescendants()) do
			if d:IsA("Frame") then TweenService:Create(d, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play() end
		end
		task.delay(0.65, function() hold:Destroy() end)
	end)
end

-- The big pieces that rush the camera.
function debris.atScreen(pos, color, p, n)
	local cam = camera.CFrame
	local hitters = math.random(1, 2)
	for k = 1, perf.n(n, 0.6, 0.3) do
		local part, size = debris.piece(p.shapes[math.random(#p.shapes)], color, p.material)
		if p.glass then part.Transparency, part.Reflectance = 0.25, 0.3 end
		local a0 = make("Attachment", { Position = Vector3.new(0, 0, size.Z / 2) }, part)
		local a1 = make("Attachment", { Position = Vector3.new(0, 0, -size.Z / 2) }, part)
		make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.12, MinLength = 0, FaceCamera = true, LightEmission = 0.3,
			Color = ColorSequence.new(part.Color:Lerp(WHITE, 0.3)), Transparency = NumberSequence.new(0.55, 1), WidthScale = NumberSequence.new(1, 0) }, part)
		local hits = k <= hitters
		-- Where it ends: most just past the edges of the screen; a hitter right on the glass.
		local spread = hits and Vector2.new((math.random() - 0.5) * 3, (math.random() - 0.5) * 1.6)
			or Vector2.new((math.random() < 0.5 and -1 or 1) * (2.6 + math.random() * 3), (math.random() - 0.5) * 4.5)
		local goal = cam.Position + cam.LookVector * (hits and 4 or 6) + cam.RightVector * spread.X + cam.UpVector * spread.Y
		local start = pos + Vector3.new(0, 1, 0)
		-- A hop up and out first, then the rush at you.
		local hop = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit * (3 + math.random() * 4) + Vector3.new(0, 4 + math.random() * 5, 0)
		local turn = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local axis = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5).Unit
		local spinRate = 8 + math.random() * 10
		local t0, length = os.clock() + math.random() * 0.12, 0.62 + math.random() * 0.3
		part.CFrame = CFrame.new(start)
		part.Parent = fxFolder
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local t = (os.clock() - t0) / length
			if t < 0 then return end
			if t >= 1 or not part.Parent then
				conn:Disconnect()
				if hits and part.Parent then debris.impact(goal, part.Color, p) end
				part:Destroy()
				return
			end
			-- Along a curve through the top of its hop, speeding up all the way.
			local e = t * t * (0.6 + 0.4 * t)
			local top = start + hop
			local at = start:Lerp(top, e):Lerp(top:Lerp(goal, e), e)
			part.Size = size * (1 + e * (hits and 3.2 or 2.2))
			part.CFrame = CFrame.new(at) * turn * CFrame.fromAxisAngle(axis, t * spinRate)
			if not hits and t > 0.82 then part.Transparency = math.max(part.Transparency, (t - 0.82) / 0.18) end
		end)
	end
end

function debris.burst(pos, color, kind)
	local p = debris.PROFILES[kind] or debris.PROFILES.wood
	debris.puff(pos, p)
	debris.floorBits(pos, color, p, p.floor)
	-- (Only when it's on your screen: no flying pieces from a fight you can't see.)
	if ((pos - camera.CFrame.Position) * flat).Magnitude < 90 then debris.atScreen(pos, color, p, p.fly) end
end

-- (fill: how see-through the glow is, 0.2 unless given.)
local function flashModel(model, color, seconds, fill)
	if not model or not model.Parent then return end
	-- One glow per model, reused: Roblox only shows 31 glows at once, and the purple "weak" glow must not lose out.
	local h = model:FindFirstChild("Flash")
	if not h then
		h = make("Highlight", { Name = "Flash", FillTransparency = 0.2, OutlineTransparency = 1, DepthMode = Enum.HighlightDepthMode.Occluded }, model)
	end
	h.FillColor = color
	h.FillTransparency = fill or 0.2
	h.Enabled = true
	local token = (h:GetAttribute("Token") or 0) + 1
	h:SetAttribute("Token", token)
	task.delay(seconds, function()
		if h.Parent and h:GetAttribute("Token") == token then h.Enabled = false end
	end)
end
-- Whether model's red attack warning (the "windup" effect, which sets WindupUntil on this screen) is still showing on
-- its Flash glow: hit and block tints then leave that glow alone, so a hit can't recolour the warning or end it early.
local function windingUp(model)
	return os.clock() < (model:GetAttribute("WindupUntil") or 0)
end
-- The flash on something a hit got through to (the "ehit" effect, a Firing Range dummy): white for 0.12 s at every
-- quality level; under Calmer effects a softer tint, at most about three a second on each. A weak enemy gets no white
-- at all: its own purple glow brightens for the same moment instead, so it stays plainly purple however fast it's
-- shot. (So the Flash glow is never switched on over the Weak one, and the two can't fight: see weakMoment.) A flash
-- still showing runs out before the next starts, with a gap after it: the server sends one about every 0.083 s under
-- steady fire, so a fast gun reads as 0.12 s on, about 0.05 s off. An enemy's red attack warning (windingUp) keeps the
-- glow: no white over it.
local function hitFlash(model)
	if typeof(model) ~= "Instance" or not model.Parent then return end
	local now = os.clock()
	if now - (model:GetAttribute("HitFlashAt") or -1) < (prefs.calm and 0.33 or 0.16) then return end
	model:SetAttribute("HitFlashAt", now) -- (on this screen only)
	local glow = model:FindFirstChild("Weak")
	if glow and glow:IsA("Highlight") then
		local base = glow:GetAttribute("BaseFill")
		if type(base) ~= "number" then
			base = glow.FillTransparency
			glow:SetAttribute("BaseFill", base)
		end
		glow.FillTransparency = base * (prefs.calm and 0.7 or 0.4)
		local token = (glow:GetAttribute("Token") or 0) + 1
		glow:SetAttribute("Token", token)
		task.delay(0.12, function()
			if glow.Parent and glow:GetAttribute("Token") == token then glow.FillTransparency = base end
		end)
		return
	end
	if windingUp(model) then return end
	flashModel(model, WHITE, 0.12, prefs.calm and 0.6 or nil)
end

local anim = {} -- model -> its animation state (see Animation below)

-- A shot that got through landing on an enemy, as this screen's own bullets see it: its picture tips and slides a
-- little the way the shot was going (dir), and settles within about a tenth of a second (see animate; less on a big
-- enemy or a boss). Only the picture moves, never where the server has it. mine: your own shot, a clear lean; a
-- teammate's leans half as much, and Calmer effects halves it again. A block stand-in has no picture to move.
local function leanFrom(model, dir, mine)
	local s = anim[model]
	local d = dir * flat
	if not s or d.Magnitude < 0.001 then return end
	if mine then s.myHitAt, s.myLeanDir = os.clock(), d.Unit end -- (for the turning-weak moment's big lean, see weakMoment)
	local amp = (mine and 1 or 0.5) * (prefs.calm and 0.5 or 1)
	s.leanAmp = math.max(amp, s.leanAmp * s.lean) -- (a teammate's shot doesn't cut short your own lean)
	s.leanDir = d.Unit
	s.lean = 1
end

-- A shot an enemy's shield or stone stopped (the "block" effect). at: on the shield's face (the enemy's middle for
-- stone); kind (Shared.blockKind): "reduced", part got through (a grey-blue tint in place of the white hit flash, a
-- shudder, two dull sparks and a clank), "full", nothing did (a dark steel tint, two bright sparks and a ting), or
-- "stone" (a spark, two stone chips and a crack; one chip at the lowest effects level). So white is hurt, grey-blue
-- hurt a little, dark steel nothing got through, each seen with the sound off. nil (an older server) shows as full.
-- model: the enemy, if it was sent. (Neither tint goes over a weak one's purple glow, see hitFlash, nor over a red
-- attack warning, see windingUp.)
local function blockedHit(at, kind, model)
	local mid = typeof(model) == "Instance" and model:IsA("Model") and model.Parent and model:GetPivot().Position
	local out = mid and (at - mid) * flat
	local normal = out and out.Magnitude > 0.1 and out.Unit or nil -- (the shield's face: from its middle out to at)
	local tint = mid and not model:FindFirstChild("Weak") and not windingUp(model)
	if kind == "stone" then
		hitFx.glance(at, normal, Color3.fromRGB(205, 210, 218), 1, true)
		hitFx.chips(at, Color3.fromRGB(118, 118, 126), 2)
		hitSound("crack")
	elseif kind == "reduced" then
		if tint then flashModel(model, Color3.fromRGB(140, 160, 190), 0.12, prefs.calm and 0.65 or 0.35) end
		if mid and anim[model] and not prefs.calm then anim[model].shudder = 1 end
		hitFx.glance(at, normal, Color3.fromRGB(150, 156, 168), 2, false)
		hitSound("clank")
	else
		if tint then flashModel(model, Color3.fromRGB(70, 75, 90), 0.12, prefs.calm and 0.7 or 0.5) end
		hitFx.glance(at, normal, Color3.fromRGB(215, 220, 230), 2, true)
		hitSound("ting")
	end
end

-- The hit that makes an enemy possessable (the "weak" effect, as its purple glow comes on), at every quality level:
-- its pose holds a tenth of a second under a big flinch, and a big lean the way your shot went if one of your own
-- landed on it in the last 0.4 s (the stagger, see animate; keyed to your last impact, as this message comes a round
-- trip after the lean has settled; never for a teammate's); a ring spreads on the floor from its body's edge out to
-- 2.5 studs past it (3.5 for the mini boss), gone within 0.4 s; and a crack sounds under the "weak" sound, always (not
-- through the hit-sound limit). The ring is the possession purple, or grey on your screen while you can't pay for
-- this one (special.canPay), so purple still means "take it"; anyone watching sees purple, and the kneeling mini boss
-- can always be paid for. The mini boss's moment is larger and deeper. Calmer effects: half the stagger and lean, no
-- hold. Only on a live enemy, looked at a frame later: a shot that turns it weak and one that kills it in the same
-- moment ("weak" then "edie") play none of it over its death.
local function weakMoment(model)
	task.delay(0, function()
		if typeof(model) ~= "Instance" or not model:IsA("Model") or model.Parent ~= enemyFolder then return end
		local def = Shared.ENEMIES[model:GetAttribute("Kind") or ""]
		local mini = def and def.mini == true
		local calm = prefs.calm
		playSound("snap", mini and 0.95 or nil)
		local flash = model:FindFirstChild("Flash")
		if flash then flash.Enabled = false end -- (the purple glow takes over at once, see hitFlash)
		local radius = model:GetAttribute("Radius") or 2
		local can = mini or player:GetAttribute("InRun") ~= true or special.canPay(model)
		ring(model:GetPivot().Position, radius + (mini and 3.5 or 2.5), can and PURPLE or Color3.fromRGB(150, 145, 160), 0.4, radius)
		local s = anim[model]
		if s then
			local now = os.clock()
			if not calm then s.holdUntil, s.holdAt = now + 0.1, now end
			s.stagger = (mini and 1.3 or 1) * (calm and 0.5 or 1)
			if now - s.myHitAt < 0.4 then s.leanAmp, s.lean, s.leanDir = calm and 1 or 2, 1, s.myLeanDir end
		end
	end)
end

-- The lobby (filled in further down). Effects from the dungeon only matter to you if you're down there or
-- watching; in the lobby only these personal ones get through.
local lob = {
	watch = { on = false, index = 1, startedAt = 0 },
	leftUntil = 0, -- (the Leave run message stays up till then)
	-- (The newer-save message, for a saved run only a newer server can continue: told once in the lobby when it's
	-- carried, and again on the portal pad, see lob.refresh.)
	NEWER_WORDS = "Your saved run needs the new update. It's safe: rejoin soon to continue it.", newerTold = false, newerPadAt = -math.huge,
	loadPadAt = -math.huge, -- (the save-still-loading message on a portal pad, see lob.refresh)
	always = { leftrun = true, unlocked = true, notenough = true, pickup = true, collected = true, lobby = true, dailydone = true, runsouls = true, runstart = true, soul = true, nopossess = true, tierwin = true, tierlocked = true, bought = true, skinbought = true, tipthanks = true, partysend = true, partyfail = true, partywait = true, partyhome = true, watchsend = true, watchfail = true, watcharrive = true },
}
local cards = { open = false, hand = {} } -- the upgrade card picker (see Upgrade cards, further down)
local belt: any = { panelOpen = false } -- your gun belt and the Gun Rack panel (see Gun belt, further down)
function lob.involved()
	return player:GetAttribute("InRun") == true or lob.watch.on
end
-- Whether you're in a run on your own.
function lob.solo()
	if player:GetAttribute("InRun") ~= true then return false end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p:GetAttribute("InRun") == true then return false end
	end
	return true
end

FxRemote.OnClientEvent:Connect(function(kind, a, b, c, d, e)
	if not lob.involved() and not lob.always[kind] then return end
	if kind == "banner" then
		hud.showBanner(a, b, c)
	elseif kind == "bomb" then
		-- A lobbed bomb from a to b, landing after c seconds (d: an enemy's; e: blast radius).
		local color = d and Color3.fromRGB(255, 110, 60) or Color3.fromRGB(255, 190, 110)
		if d and Shared.floorAt(a) == 3 then color = Color3.fromRGB(255, 225, 140) end
		local size = (e or 3.5) * 2
		local ball = make("Part", { Shape = Enum.PartType.Ball, Size = Vector3.one * 1.3, Material = Enum.Material.Neon, Color = color, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		local mark = make("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, size, size), CFrame = CFrame.new(b.X, 0.15, b.Z) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Neon, Color = color, Transparency = 0.75, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		local start = os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local k = (os.clock() - start) / c
			if k >= 1 or not ball.Parent then
				conn:Disconnect()
				ball:Destroy()
				mark:Destroy()
				return
			end
			local p = a:Lerp(b, k)
			ball.CFrame = CFrame.new(p.X, Y + math.sin(k * math.pi) * 9, p.Z)
			mark.Transparency = 0.75 - 0.4 * k
		end)
	elseif kind == "blast" then
		local color = b and Color3.fromRGB(255, 110, 60) or Color3.fromRGB(255, 190, 110)
		ring(a, c or 4, color, 0.4)
		burst(a, color, 10, 0.6)
		playSound("edie", 1.4)
	elseif kind == "blink" then
		local color = Color3.fromRGB(170, 220, 255)
		ring(a, 3, color, 0.35)
		ring(b, 3, color, 0.35)
		burst(a, color, 8, 0.5)
		playSound("roll", 1.6)
	elseif kind == "block" then
		blockedHit(a, b, c) -- (b: what kind of block, c: the enemy)
	elseif kind == "boom" then
		-- An exploding barrel at a (blast radius b).
		ring(a, b, Color3.fromRGB(255, 120, 50), 0.45)
		burst(a, Color3.fromRGB(255, 160, 60), 16, 0.8)
		playSound("edie", 0.55)
		shakeUntil = os.clock() + 0.3
	elseif kind == "pop" then
		debris.burst(a, b, c)
	elseif kind == "toll" then
		-- A bell tolls (a breaking bell, or a Bell Blunderbuss): a golden shockwave that wipes out enemy bullets.
		clearEnemyBullets(a, b)
		ring(a, b, GOLD, 0.6)
		ring(a, b * 0.55, Color3.fromRGB(255, 235, 170), 0.35)
		task.delay(0.12, function() ring(a, b * 1.15, GOLD, 0.75) end)
		playSound("toll")
		shakeUntil = math.max(shakeUntil, os.clock() + 0.3)
	elseif kind == "smoke" then
		-- Censer smoke: billowing puffs that swallow enemy bullets for a moment (the server wipes its copies too).
		local puffs = {}
		for k = 1, 7 do
			local ang = k / 7 * math.pi * 2 + math.random()
			local off = Vector3.new(math.cos(ang), 0, math.sin(ang)) * (b * 0.45)
			local p = make("Part", { Shape = Enum.PartType.Ball, Size = Vector3.one * 2, CFrame = CFrame.new(a + Vector3.new(0, 1.5, 0)), Material = Enum.Material.SmoothPlastic,
				Color = Color3.fromRGB(200, 192, 178), Transparency = 0.45, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
			TweenService:Create(p, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(a + off + Vector3.new(0, 2 + math.random(), 0)), Size = Vector3.one * (b * 0.8 + math.random() * 1.5) }):Play()
			TweenService:Create(p, TweenInfo.new(c, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
			table.insert(puffs, p)
		end
		local t0 = os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			if os.clock() - t0 > c then
				conn:Disconnect()
				for _, p in ipairs(puffs) do p:Destroy() end
				return
			end
			clearEnemyBullets(a, b)
		end)
	elseif kind == "puddle" then
		-- Holy water: a shimmering pool that spreads, glows and dries up.
		local size = b * 2
		-- selene: allow(shadowing)
		local pool = make("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 1, 1), CFrame = CFrame.new(a.X, 0.22, a.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Material = Enum.Material.Neon, Color = Color3.fromRGB(120, 200, 255), Transparency = 0.5, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		TweenService:Create(pool, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.12, size, size * (0.8 + math.random() * 0.3)) }):Play()
		make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(200, 240, 255)), LightEmission = 1,
			Size = NumberSequence.new(0.35, 0), Lifetime = NumberRange.new(0.4, 0.8), Rate = 6, Speed = NumberRange.new(1, 3), SpreadAngle = Vector2.new(30, 30),
			EmissionDirection = Enum.NormalId.Right }, pool)
		task.delay(c - 0.5, function()
			TweenService:Create(pool, TweenInfo.new(0.5), { Transparency = 1 }):Play()
			task.delay(0.5, function() pool:Destroy() end)
		end)
	elseif kind == "whirl" then
		-- A Whirligig's whirl: a its id, at b, c across (its pull), lasting d seconds, e the shooter's UserId.
		special.drawWhirl(a, b, c, d)
	elseif kind == "whirlend" then
		special.endWhirl(a) -- (over early: its room's fight ended, or its owner went down, left or planted a third)
	elseif kind == "swap" then
		-- A Changeling swap: someone (c, a UserId) went from a to b, and the enemy (e) the other way; d: how long they
		-- can't be hit.
		special.swapFx(a, b, c, d, e)
	elseif kind == "graftleap" then
		-- A Graftvine possession from afar, or its leap: someone (c, a UserId) went from a into their graft at b (d: "far"
		-- or "leap"; your first leap's tip is under Roll and ward tips).
		special.leapFx(a, b)
	elseif kind == "graze" then
		-- Your Hummingbird's clip as the server counts it (a: the gun, b: shots in it, c: your shot messages it had
		-- heard), after d grazes (0: a trickle, or a shot it turned down).
		special.onGraze(a, b, c, d)
	elseif kind == "shatter" then
		-- A Rose Window pane breaking on an enemy: coloured glass everywhere.
		local glass = debris.PROFILES.glass
		debris.puff(a, glass)
		debris.floorBits(a, Color3.fromHSV(math.random(), 0.6, 1), glass, 5)
		playSound("ehit", 2.8)
	elseif kind == "arc" then
		-- A Storm Coil bolt arcing from enemy to enemy (a: the points, the first enemy hit first), with a flash on each.
		local up = Vector3.new(0, 1, 0)
		for k = 1, #a do
			if a[k + 1] then lightning(a[k] + up, a[k + 1] + up, 0.24, 0.15) end
			if k > 1 then
				local flash = make("Part", { Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, CFrame = CFrame.new(a[k] + up), Material = Enum.Material.Neon, Color = Color3.fromRGB(170, 230, 255),
					Transparency = 0.2, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
				TweenService:Create(flash, TweenInfo.new(0.18), { Size = Vector3.one * 2.6, Transparency = 1 }):Play()
				task.delay(0.2, function() flash:Destroy() end)
			end
		end
		playSound("zap", 1.05 + math.random() * 0.3)
	elseif kind == "stun" then
		-- An enemy stunned by a Storm Coil: a blue flash, then little sparks crackling over it for b seconds.
		if typeof(a) == "Instance" and not a:FindFirstChild("Weak") then flashModel(a, Color3.fromRGB(150, 220, 255), 0.2) end -- (not over a weak one's purple glow)
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < b and a.Parent do
				local mid = a:GetPivot().Position
				local function near() return mid + Vector3.new((math.random() - 0.5) * 3, math.random() * 2.2, (math.random() - 0.5) * 3) end
				lightning(near(), near(), 0.09, 0.07)
				task.wait(perf.level >= 2 and 0.09 or 0.2)
			end
		end)
	elseif kind == "discovered" then
		hud.showBanner("FOUND: " .. string.upper(a), GOLD, 3.2, "Yours for this run, and now for sale at the Soul Forge")
	elseif kind == "secret" then
		hud.showBanner("A SECRET!", GOLD, 3.2, "The way to the " .. a .. " is open")
		playSound("victory", 1.25)
	elseif kind == "rumble" then
		-- A bookshelf grinding aside.
		shakeUntil = math.max(shakeUntil, os.clock() + 1.4)
		playSound("door", 0.45)
		burst(a + Vector3.new(0, 3, 0), Color3.fromRGB(150, 130, 110), 10, 0.5)
	elseif kind == "shrine" then
		local who = Players:GetPlayerByUserId(a)
		if who == player then
			hud.showBanner("THE SHRINE ANSWERS", GOLD, 2.6, "A heart given up. Choose a blessing")
			hud.flash.BackgroundTransparency = prefs.calm and 0.92 or 0.6
			TweenService:Create(hud.flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		end
		playSound("toll", 1.1)
	elseif kind == "ding" then
		-- A shot rang a bell.
		playSound("ding", 0.5 + math.random() * 0.15)
		ring(a, 2.6, Color3.fromRGB(255, 210, 120), 0.3)
	elseif kind == "flip" then
		burst(a, Color3.fromRGB(150, 110, 75), 6, 0.5)
		playSound("door", 1.6)
	elseif kind == "master" then
		-- (b: whether this room gave the floor's one no-hit heart; c: whether it deals cards. An older server sends
		-- neither, and gave a heart every time.)
		hud.showBanner("NO HITS!", GOLD, 2.8, b ~= false and "Room cleared without a hit: +1 max heart" or c and "Room cleared without a hit: better cards" or "Room cleared without a hit: next heart on the next floor")
		playSound("victory", 1.4)
	elseif kind == "masterboss" then
		hud.showBanner("NO HITS!", GOLD, 4, (b or "The Keeper") .. " beaten without a hit: +" .. a .. " souls")
		playSound("victory", 1.4)
	elseif kind == "masterlost" then
		hud.noHitLost = os.clock() + 1.5 -- (the HUD line goes grey for a moment, see the HUD)
	elseif kind == "spawnmark" then
		-- Glowing marks where enemies are about to appear.
		for _, pos in ipairs(a) do
			local p = make("Part", {
				Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 4, 4), CFrame = CFrame.new(pos.X, 0.15, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
				Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Material = Enum.Material.Neon, Color = PURPLE, Transparency = 0.4,
			}, fxFolder)
			TweenService:Create(p, TweenInfo.new(0.9), { Size = Vector3.new(0.2, 1, 1), Transparency = 0 }):Play()
			task.delay(0.9, function() p:Destroy() end)
		end
	elseif kind == "ehit" then
		hitFlash(a)
		if anim[a] then anim[a].squash = 1 end
		hitSound("ehit")
	elseif kind == "edie" then
		-- (d: the enemy's kind, for a death that sounds like what it's made of; props and anything else get the old one.)
		burst(a, b, c and 24 or 8, c and 1.2 or 0.6)
		local family = d and Shared.DEATH_SOUNDS[d]
		if family == "Bell" then
			playSound("toll", 0.9)
		elseif family then
			playSound("die" .. family, c and 0.8 or nil)
		else
			playSound("edie", c and 0.7 or nil)
		end
		if c then shakeUntil = math.max(shakeUntil, os.clock() + 0.6) end -- (a boss going down)
		-- (e: who shot it dead, for their shot style's kill.)
		local killer = e and Players:GetPlayerByUserId(e)
		local style = killer and range.styleOf(killer)
		if style and style.burst then cosmetic.kill(style, a) end
	elseif kind == "weak" then
		playSound("weak")
		weakMoment(a)
	elseif kind == "windup" then
		flashModel(a, RED, 0.6)
		if typeof(a) == "Instance" then a:SetAttribute("WindupUntil", os.clock() + 0.6) end -- (on this screen only: see windingUp)
		if anim[a] then anim[a].windupUntil = os.clock() + 0.6 end
	elseif kind == "possess" then
		ring(a, 8, PURPLE, 0.5)
		playSound("possess")
		local who = Players:GetPlayerByUserId(b or 0)
		if who then cosmetic.possess(who:GetAttribute("PossessFx"), a) end
		if b == player.UserId then
			local words = "You possessed " .. Shared.aName(c) .. "!"
			hud.showToast(words, PURPLE, 1.6)
			hud.possessedUntil = os.clock() + hud.readTime(1.6, words)
		end
	elseif kind == "nopossess" then
		-- (a: "spirit", too little to pay for it, see Shared.spiritPay: your pip row shakes red, with a dull note; b: "leap",
		-- a Graftvine leap that couldn't be paid for, and then no toast, as you've just landed in a fight.)
		if a == "spirit" then
			hud.spirit.shakeUntil, hud.spirit.held = os.clock() + 0.3, false
			playSound("nospirit")
		end
		if b ~= "leap" then hud.showToast(special.noPossessWords(a), PURPLE, 2.2) end
	elseif kind == "leave" then
		-- Leaving a body on purpose: the blast's ring at its real reach (b). It clears no bullets, unlike "eject".
		ring(a, b, PURPLE, 0.45)
		playSound("blank", 1.3)
	elseif kind == "eject" then
		clearEnemyBullets(a, b)
		ring(a, b, PURPLE, 0.45)
		playSound("blank", 1.3)
	elseif kind == "blank" then
		clearEnemyBullets()
		ring(a, 40, Color3.fromRGB(150, 210, 255), 0.6)
		playSound("blank")
		shakeUntil = os.clock() + 0.25
	elseif kind == "doors" then
		playSound("door")
		if a == true and hud.readClose then hud.readClose() end -- (a fight starts: nothing to read now)
	elseif kind == "clear" then
		-- (Possessing a room's last enemy, as the Hedgewarden always is, clears it a moment later: the "cleared!" waits
		-- until the "You possessed ...!" has been read, rather than replacing it, and is skipped if you've left the run by
		-- then. Behind a tutorial tip it joins their line, so it shows in turn rather than being dropped; and one that waited
		-- always does, as a first possession's follow-up tip, see tip.update, comes due at that same moment.)
		local words, wait = a .. " cleared!", hud.possessedUntil - os.clock()
		local function show(late)
			if late and player:GetAttribute("InRun") ~= true then return end
			local queued = late or hud.held == "tutorial"
			hud.showToast(words, GOLD, 2, queued and function() return not late or player:GetAttribute("InRun") == true end or nil)
		end
		if wait > 0 then
			task.delay(wait, show, true)
		else
			show(false)
		end
		playSound("pickup", 1.2)
	elseif kind == "cards" then
		cards.show(a, b, c)
	elseif kind == "cardpick" then
		-- Someone took a card (a: their UserId, b: their name, c: the card).
		local card = Shared.CARD_BY_ID[c]
		if a == player.UserId then
			if cards.open and not cards.picked then cards.picked = table.find(cards.hand, c) cards.refresh() end
		elseif card then
			hud.showToast(b .. " took " .. card.name, PURPLE, 2)
		end
	elseif kind == "cardsdone" then
		cards.close()
		playSound("door")
	elseif kind == "phoenix" then
		if b then ring(b, 10, GOLD, 0.6) burst(b, GOLD, 14, 0.6) end
		if a == player.UserId then hud.showBanner("PHOENIX FEATHER!", GOLD, 2.6, "Back on your feet with a heart") end
		playSound("victory", 1.5)
	elseif kind == "beamwarn" then
		-- A Void Seer's stare: a thin violet line out from a (b degrees, c long) that brightens for d seconds; the
		-- beam follows it. (e: a wide one, that many studs across, for the Hedgewarden's lunge: all of what it hurts, at
		-- full width and plainly seen from the first moment, only brightening.)
		local dir = Vector3.new(math.sin(math.rad(b)), 0, -math.cos(math.rad(b)))
		local wall = workspace:Raycast(Vector3.new(a.X, Y, a.Z), dir * c, rayParams)
		if wall then c = math.max(1, (Vector3.new(wall.Position.X, 0, wall.Position.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude) end
		local mid = Vector3.new(a.X, 0.3, a.Z) + dir * c / 2
		local wide = e or 1
		local line = make("Part", { Size = Vector3.new(e and wide or wide * 0.3, 0.08, c), CFrame = CFrame.lookAt(mid, mid + dir), Material = Enum.Material.Neon, Color = Color3.fromRGB(190, 110, 255),
			Transparency = e and 0.5 or 0.85, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		if e then
			TweenService:Create(line, TweenInfo.new(d, Enum.EasingStyle.Linear), { Transparency = 0.15 }):Play()
		else
			TweenService:Create(line, TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 0.2, Size = Vector3.new(wide, 0.08, c) }):Play()
		end
		task.delay(d, function() line:Destroy() end)
		playSound("ding", 1.7)
	elseif kind == "starburst" then
		-- A star orb bursting: a flash of white-gold starlight that wipes out enemy bullets nearby.
		clearEnemyBullets(a, b)
		ring(a, b, Color3.fromRGB(255, 235, 160), 0.5)
		ring(a, b * 0.6, Color3.fromRGB(170, 200, 255), 0.35)
		burst(a, Color3.fromRGB(255, 240, 190), 14, 0.6)
		playSound("ding", 1.4)
		shakeUntil = math.max(shakeUntil, os.clock() + 0.2)
	elseif kind == "timestop" then
		-- Time stops round a (a Cuckoo, the Automaton): pale rings ripple out, and the shots there hang frozen for b
		-- seconds (they throb, see the bullet loop) with the clock ticking, then a tock as they all set off.
		ring(a, 5, Color3.fromRGB(255, 232, 170), 0.35)
		task.delay(0.12, function() ring(a, 11, Color3.fromRGB(200, 220, 255), 0.6) end)
		playSound("tick")
		task.delay(b, function() playSound("tick", 0.75) end)
	elseif kind == "tick" then
		-- A crank turns a hand of the great clock.
		playSound("tick", 1.15 + math.random() * 0.1)
	elseif kind == "recall" then
		-- Revenant Blades: player a reloaded, and every blade they have out comes flying home. (Yours usually already
		-- did, and blades on their way home are left be; but a reload the server starts itself, swapping back to an empty
		-- Revenant, only shows here.)
		local owner = Players:GetPlayerByUserId(a)
		if owner then special.recallBlades(owner) end
	elseif kind == "gearsplit" then
		-- A Gear Grinder's gear breaks on a wall: a clank and a spray of brass sparks.
		burst(a, Color3.fromRGB(235, 195, 110), 8, 0.35)
		playSound("ehit", 1.5)
	elseif kind == "chime" then
		-- The great clock strikes the right time: the secret opens.
		ring(a, 9, GOLD, 0.7)
		playSound("toll", 1.25)
	elseif kind == "boss" then
		local hints = {
			bell = "Slip through the gaps in its rings. Watch where it lands!",
			eclipse = "Falling stars land in the circles: keep moving! Its crescents curve.",
			automaton = "When time stops, get out through a gap before the ring closes in!",
			heartwood = "Roots break along the lines. Petals hang, then ride the wind!",
			warden = "Dodge its lunge, then hit its back or its stuck shears!",
		}
		local hint = hints[b] or "Dodge the patterns. Possess the Boneheads it calls in."
		local colors = { bell = GOLD, eclipse = Color3.fromRGB(255, 205, 130), automaton = Color3.fromRGB(255, 215, 140), heartwood = Color3.fromRGB(225, 180, 255), warden = Color3.fromRGB(170, 225, 140) }
		hud.showBanner(string.upper(a), colors[b] or GHOST, 2.6, hint)
		hud.letterbox(2.8)
		playSound("boss")
		if b == "bell" then playSound("toll", 0.92) end
	elseif kind == "bellring" then
		-- The Great Bell tolls a ring of bullets.
		ring(a, 12, GOLD, 0.5)
		playSound("toll", 0.98 + math.random() * 0.04)
		shakeUntil = math.max(shakeUntil, os.clock() + 0.15)
	elseif kind == "slamwarn" then
		-- Where the Great Bell is about to land: a red circle that fills in.
		local size = b * 2
		local mark = make("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, size, size), CFrame = CFrame.new(a.X, 0.2, a.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Material = Enum.Material.Neon, Color = RED, Transparency = 0.7, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		local fill = make("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.17, 0.5, 0.5), CFrame = mark.CFrame,
			Material = Enum.Material.Neon, Color = RED, Transparency = 0.45, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		TweenService:Create(fill, TweenInfo.new(c, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(0.17, size, size) }):Play()
		task.delay(c, function() mark:Destroy() fill:Destroy() end)
	elseif kind == "slam" then
		-- It lands: a shockwave, the floor cracking up in chunks, and a heavy jolt.
		ring(a, b, GOLD, 0.45)
		ring(a, b * 1.8, Color3.fromRGB(255, 220, 150), 0.7)
		debris.burst(a, Color3.fromRGB(120, 112, 128), "stone")
		playSound("toll", 0.88)
		playSound("edie", 0.5)
		shakeUntil = math.max(shakeUntil, os.clock() + 0.45)
	elseif kind == "victory" then
		-- (a: the whole tower was climbed, b the boss at the top; otherwise the phantom crew beat the Crypt)
		cards.close()
		if hud.readClose then hud.readClose() end
		clearEnemyBullets()
		local lastWords = { heartwood = "The Heartwood falls quiet. Every soul it held goes home. A new run starts in a few seconds." }
		if a and b == "heartwood" and hud.gardenFreed then hud.gardenFreed() end
		if a then
			hud.showBanner("TOWER CONQUERED!", GOLD, 10, lastWords[b] or "Every floor beaten, every soul kept. A new run starts in a few seconds.")
		else
			hud.showBanner("FLOOR CLEAR!", GOLD, 10, "The Crypt Keeper is beaten. A new run starts in a few seconds.")
		end
		playSound("victory")
	elseif kind == "floorclear" then
		cards.close()
		clearEnemyBullets()
		hud.showBanner(string.upper(a) .. " BEATEN!", GOLD, 4, "Stairs are rising. Climb them up to " .. b)
		playSound("victory")
	elseif kind == "stairs" then
		-- The stairs grinding up out of the floor.
		shakeUntil = os.clock() + 2.2
		ring(a, 14, PURPLE, 1.2)
		burst(a, Color3.fromRGB(120, 110, 140), 20, 1)
		playSound("door", 0.5)
	elseif kind == "climb" then
		-- Up the stairs: a fade to black and back on the next floor's landing.
		cards.close()
		clearEnemyBullets()
		playSound("door", 0.7)
		TweenService:Create(hud.fade, TweenInfo.new(0.45), { BackgroundTransparency = 0 }):Play()
		task.delay(0.9, function()
			TweenService:Create(hud.fade, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
		end)
	elseif kind == "climbwait" then
		hud.showToast(a .. " climbed up! Follow them up the stairs (" .. b .. "s)", PURPLE, 4)
	elseif kind == "landing" then
		hud.showBanner(string.upper(b), GHOST, 4, "A quiet landing: +" .. c .. " hearts, pick a card, and the ghost merchant sells for souls")
		playSound("victory", 0.8)
	elseif kind == "runover" then
		cards.close()
		if hud.readClose then hud.readClose() end
		hud.clearTips()
		hud.showBanner("RUN OVER", RED, 5, lob.solo() and "You're down. Back to the graveyard..." or "Everyone is down. Back to the graveyard...")
		playSound("hurt", 0.6)
	elseif kind == "gunflourish" then
		local p = Players:GetPlayerByUserId(a)
		if p then gunFx.flourish(p) end
	elseif kind == "runstart" then
		ammo.reset()
		clearEnemyBullets()
		lob.watch.on = false
		local tier = Shared.DIFFICULTY[d or 1]
		if a == "daily" then
			hud.showBanner("DAILY: " .. string.upper(b or ""), GOLD, 3.2, c)
		elseif tier and tier.id ~= "normal" then
			hud.showBanner("INTO THE CRYPT  ·  " .. string.upper(tier.name), tier.color, 3, tier.desc)
		else
			hud.showBanner("INTO THE CRYPT", GHOST, 2.4, "Clear the rooms and beat each floor's boss to climb the spire")
		end
	elseif kind == "lobby" then
		cards.close()
		clearEnemyBullets()
		hud.clearTips()
		hud.mustToast("Back in the graveyard", Color3.fromRGB(180, 200, 255), 2.5)
	elseif kind == "leftrun" then
		local saved = b > 0 and ("Run saved: continue from floor " .. b .. " at the portal")
			or c > 0 and ("This run wasn't saved. Your save on floor " .. c .. " is still there" .. (player:GetAttribute("SavedNewer") and " (rejoin later to continue it)" or ""))
			or "This run wasn't saved"
		hud.mustToast(saved .. (a > 0 and ("  ·  Left during a fight: -" .. a .. " souls") or ""), GOLD, 5)
		lob.leftUntil = os.clock() + 5
	elseif kind == "dailydone" then
		if a > 0 then
			hud.showBanner("DAILY BEATEN!", GOLD, 4, "+" .. a .. " souls  ·  " .. b .. "-day streak")
			playSound("victory", 1.1)
		else
			hud.showToast("You already beat today's daily. A new one comes tomorrow!", GOLD, 3)
		end
	elseif kind == "clearbullets" then
		clearEnemyBullets()
	elseif kind == "loot" then
		hud.showToast(a .. " found " .. b .. ": " .. c, GOLD, 3)
		playSound("pickup")
	elseif kind == "pickup" then
		hud.showToast(a, b or RED, 1.4)
		playSound("pickup")
	elseif kind == "lore" then
		-- Something you stopped to read (a: its id in Shared.LORE, b: which page).
		if hud.readCard then hud.readCard(a, b) end
	elseif kind == "hurt" or kind == "bodyhit" then
		if hud.readClose then hud.readClose() end
		hud.flash.BackgroundTransparency = prefs.calm and 0.9 or kind == "hurt" and 0.55 or 0.8
		TweenService:Create(hud.flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		playSound("hurt", kind == "hurt" and 1.8 or 2.4)
		shakeUntil = os.clock() + 0.2
	elseif kind == "down" then
		-- (Alone, RUN OVER follows at once and says it instead.)
		if a == player.UserId and not lob.solo() then
			hud.showBanner("YOU'RE DOWN", RED, 3, "You come back when your team clears the room")
		end
		playSound("hurt", 0.8)
	elseif kind == "newgun" then
		hud.showBanner(string.upper(a), Color3.fromRGB(120, 255, 170), 2.6, b)
		playSound("victory", 1.3)
	elseif kind == "rack" then
		belt.openRack(a)
	elseif kind == "soul" then
		playSound("soul", 2 + math.random() * 0.8)
	elseif kind == "bought" then
		hud.showToast("Thank you! It's yours: equip it in the STYLE panel", GOLD, 4)
		playSound("victory", 1.4)
	elseif kind == "skinbought" then
		hud.showToast((Shared.COSMETIC_BY_ID[a] and Shared.COSMETIC_BY_ID[a].name or "The skin") .. " is on: every gun you hold wears it", GOLD, 4)
		playSound("victory", 1.4)
	elseif kind == "tipthanks" then
		hud.showToast("Thank you so much for the tip! ♥", GOLD, 4)
		playSound("victory", 1.4)
	-- Runs on servers of their own: off to one, waiting there for the rest, coming back, or it didn't work.
	elseif kind == "partysend" then
		hud.loadingScreen(a == "daily" and "Into the daily..." or "Down into the crypt...")
		hud.clearTips()
		hud.showBanner("THE WAY OPENS", GOLD, 3, "Taking your group down")
	elseif kind == "partywait" then
		hud.showBanner("GATHERING YOUR GROUP", GOLD, 4, "The run starts when everyone's here")
	elseif kind == "partyhome" then
		hud.loadingScreen("Back to the graveyard...")
		hud.clearTips()
		if os.clock() > lob.leftUntil then hud.mustToast("Back up to the lobby in a moment", GOLD, 4) end
	elseif kind == "watchsend" then
		hud.loadingScreen("Off to watch their run...")
		hud.showToast("Off to watch their run", GOLD, 4)
	elseif kind == "watchfail" then
		lob.watch.leaving = false
		hud.mustToast("Couldn't get to that run. Try again in a moment", Color3.fromRGB(255, 150, 120), 4)
	elseif kind == "watcharrive" then
		hud.showBanner("WATCHING THEIR RUN", GOLD, 3.5, "BACK takes you up to the lobby")
	elseif kind == "partyfail" then
		hud.mustToast("The way down didn't open. Step into the portal again", Color3.fromRGB(255, 150, 120), 4)
	elseif kind == "tierwin" then
		-- (a: the tier just beaten; b: the tier it unlocked, if any)
		hud.mustToast(string.upper(a) .. " CONQUERED!  " .. (b and (b .. " is unlocked: pick it at the portal") or "Nothing left to unlock. The spire is yours."), GOLD, 6)
		playSound("victory", 1.3)
	elseif kind == "tierlocked" then
		hud.showToast("Beat all " .. #Shared.FLOORS .. " floors on Normal to unlock " .. a, GHOST, 3)
	elseif kind == "collected" then
		hud.showToast("NEW IN YOUR BESTIARY: " .. string.upper(a), PURPLE, 2.6)
		playSound("victory", 1.6)
	elseif kind == "unlocked" then
		hud.showBanner("UNLOCKED: " .. string.upper(a), Color3.fromRGB(120, 255, 220), 3, b .. (c and ". Equip it in the Hall of Arms to start runs with it." or ". It can now turn up in the Armory."))
		playSound("victory", 1.2)
	elseif kind == "equipped" then
		hud.showBanner(string.upper(a), GOLD, 2.4, "Your starting gun for every run")
		playSound("pickup", 1.2)
	elseif kind == "notenough" then
		hud.showToast("You need " .. a .. " more souls", RED, 2)
	elseif kind == "runsouls" then
		-- (b: souls lost to a wipe, half the run's)
		task.delay(1.5, function()
			if b and b > 0 then
				hud.mustToast("+" .. a .. " souls saved (" .. b .. " lost when the run ended)", Color3.fromRGB(120, 255, 220), 4.5)
			elseif a == 0 then
				hud.mustToast("No souls this run. Souls buy guns at the Soul Forge", Color3.fromRGB(120, 255, 220), 4)
			else
				hud.mustToast("+" .. a .. " souls saved! Spend them at the Soul Forge", Color3.fromRGB(120, 255, 220), 4)
			end
		end)
	elseif kind == "revive" then
		if a == player.UserId then hud.showToast("You're back!", GOLD, 1.6) end
	elseif kind == "crowdive" then
		special.crowDive(a, b, c) -- (whose crow, at which enemy's model, seconds to get there)
	elseif kind == "crowrise" then
		special.crowRise(a, b, c) -- (whose crow, where the missed shot landed, seconds to reach the flock)
	elseif kind == "clash" then
		special.clashFx(a, b)
	end
end)

-- Every torch and candle flame with a light, so they can flicker.
hud.flames = {}
if not game:IsLoaded() then game.Loaded:Wait() end
-- (pairs, not ipairs: either may be missing from the place, see placeChild.)
for _, folder in pairs({ placeChild(dungeon, "Decor", true), placeChild(placeChild(workspace, "Lobby"), "Decor", true) }) do
	for _, f in ipairs(folder:GetDescendants()) do
		local light = f:IsA("BasePart") and f:FindFirstChildOfClass("PointLight")
		if light and f:GetAttribute("Base") then
			table.insert(hud.flames, { light = light, base = f:GetAttribute("Base"), pos = f.Position })
		end
	end
end
-- Pieces of the decor that turn (the observatory's orreries, the belfry's gears): models with a Spin attribute
-- (radians a second, about SpinAxis: straight up unless it says otherwise). With Swing too, they swing to and fro
-- that many radians either way instead, Spin times a second (the belfry's pendulums, hung from their pivot).
-- The Hall of Souls' Clockwork Wing has some too.
hud.spinners = {}
local clockworkWing = placeChild(placeChild(workspace, "Lobby"), "BestiaryHall", true)
clockworkWing = clockworkWing and clockworkWing:FindFirstChild("ClockworkWing")
for _, root in pairs({ dungeon:FindFirstChild("Decor"), clockworkWing }) do -- (pairs: either may be missing)
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and m:GetAttribute("Spin") then
			table.insert(hud.spinners, { model = m, base = m:GetPivot(), spin = m:GetAttribute("Spin"), swing = m:GetAttribute("Swing"), axis = m:GetAttribute("SpinAxis") or Vector3.yAxis })
		end
	end
end

-- Animation -------------------------------------------------------------------------------------
-- Each model's body hangs off its invisible Core on a Weld named "Anim"; bending that weld bounces and tilts
-- the whole thing. Models built in parts also have "Limb" welds (shoulders, hips, neck, a candle's flame)
-- that swing for a walk cycle. All of this happens on this screen only, so it costs nothing on the network.
-- Single-piece models (the Crypt Keeper) move like toys instead: floats, tilts and squashes.
local dyingFolder = placeChild(workspace, "Dying")
local bestiary = placeChild(placeChild(workspace, "Lobby"), "Bestiary", true) -- (nil: no Bestiary, see animateAll and refreshCollection)

local function backOut(k) -- overshoots a little, for the spawn pop
	k -= 1
	return 1 + k * k * (2.70158 * k + 1.70158)
end

local function stateFor(model)
	local s = anim[model]
	if s then return s end
	s = { parts = {}, limbs = {}, meshParts = {}, phase = math.random() * 6, speed = 0, born = os.clock(), kick = 0, squash = 0, shudder = 0,
		lean = 0, leanAmp = 0, leanDir = Vector3.xAxis, myHitAt = -10, myLeanDir = Vector3.xAxis, stagger = 0, holdUntil = 0, holdAt = 0, seed = math.random() * 10, shotN = model:GetAttribute("ShotN") or 0 }
	for _, w in ipairs(model:GetDescendants()) do
		if w:IsA("Weld") and w.Name == "Anim" and w.Part1 then
			table.insert(s.parts, { weld = w, c0 = w.C0, part = w.Part1, size = w.Part1.Size })
		elseif w:IsA("Weld") and w.Name == "Limb" and w.Part1 then
			table.insert(s.limbs, { weld = w, c0 = w.C0, role = w:GetAttribute("Role"), spin = w:GetAttribute("Spin"), open = 0 })
		elseif w:IsA("BasePart") and w.Name ~= "Core" then
			table.insert(s.meshParts, w)
		end
	end
	local core = model:FindFirstChild("Core")
	s.lastPos = core and core.Position
	anim[model] = s
	return s
end

local function animate(model, kind, dt, now, opts)
	local core = model:FindFirstChild("Core")
	if not core then return end
	local s = stateFor(model)
	-- (Just turned weak: its pose holds still a moment, its clock stopped, see weakMoment. Never once it's dying, so its
	-- death spin can't freeze and jump.)
	if now < s.holdUntil and not opts.dying then now, dt = s.holdAt, 0 end
	-- A Gargoyle or a Mourner sitting as stone: grey (block stand-ins too, which move no further here), and perfectly
	-- still.
	local stone = model:GetAttribute("Stone") == true
	local skin = model:FindFirstChild("StoneSkin")
	if stone and not skin then
		make("Highlight", { Name = "StoneSkin", FillColor = Color3.fromRGB(125, 125, 135), FillTransparency = 0.1, OutlineColor = Color3.fromRGB(70, 70, 80), OutlineTransparency = 0.3, DepthMode = Enum.HighlightDepthMode.Occluded }, model)
	elseif skin and not stone then
		skin:Destroy()
	end
	if #s.parts == 0 then return end
	-- How fast it's moving.
	local pos = core.Position
	local v = s.lastPos and ((pos - s.lastPos) * flat).Magnitude / math.max(dt, 1 / 240) or 0
	s.lastPos = pos
	s.speed += (math.min(v, 50) - s.speed) * math.min(1, dt * 10)
	local move = math.clamp(s.speed / 8, 0, 1)
	s.phase += dt * (5 + s.speed * 0.8)
	-- Just fired, or just got hit? Both fade out fast.
	local shotN = model:GetAttribute("ShotN") or 0
	if shotN ~= s.shotN then
		s.shotN = shotN
		s.kick = 1
	end
	s.kick = math.max(0, s.kick - dt * 6)
	s.squash = math.max(0, s.squash - dt * 6)
	s.shudder = math.max(0, s.shudder - dt * 5)
	s.lean = math.max(0, s.lean - dt * 9)
	s.stagger = math.max(0, s.stagger - dt * 6)
	if stone then move, s.kick, s.squash, s.shudder, s.lean, s.stagger = 0, 0, 0, 0, 0, 0 end
	-- (A shield taking a hit that partly got through: a quick shake, a fifth of a second, see blockedHit.)
	local shudder = math.sin(now * 80) * s.shudder
	-- (A shot landing, see leanFrom: your own slides a small enemy up to 0.4 studs and tips it up to 14 degrees the way
	-- it went, enough to see on a phone; less for a big one or a boss. Settles in about a tenth of a second.)
	local lean = CFrame.identity
	if s.lean > 0 then
		local k = s.lean * s.leanAmp * math.clamp(2 / (model:GetAttribute("Radius") or 2), 0.25, 1)
		local d = core.CFrame:VectorToObjectSpace(s.leanDir)
		local axis = Vector3.new(0, 1, 0):Cross(d)
		lean = CFrame.new(d * 0.4 * k)
		if axis.Magnitude > 0.01 then lean *= CFrame.fromAxisAngle(axis.Unit, math.rad(14) * k) end
	end

	local idle = stone and 0 or math.sin(now * 2.2 + s.seed)
	if s.limbs[1] then
		-- A walk cycle: legs step, arms swing the other way, the head nods. (Angles are about the joint's
		-- side-to-side axis; positive swings a hanging arm or leg forward.)
		local swing = math.sin(s.phase * 0.8) * move
		local legAmp, armAmp, bob, sway = math.rad(32), math.rad(24), 0.12, math.rad(3)
		if kind == "brute" then legAmp, armAmp, bob, sway = math.rad(24), math.rad(18), 0.2, math.rad(6) end
		if kind == "wick" then legAmp, armAmp, bob, sway = math.rad(40), math.rad(35), 0.25, math.rad(5) end
		if kind == "golem" then legAmp, armAmp, bob, sway = math.rad(22), math.rad(16), 0.2, math.rad(6) end
		local y = math.abs(math.sin(s.phase * 0.8)) * bob * move + idle * 0.03
		local roll = math.sin(s.phase * 0.8) * sway * move
		local pitch = -math.rad(5) * move + s.kick * math.rad(8) + s.squash * math.rad(14)
		local yaw = 0
		local arms = { leftArm = -swing * armAmp + idle * math.rad(4), rightArm = swing * armAmp - idle * math.rad(4) }
		local legs = { leftLeg = swing * legAmp, rightLeg = -swing * legAmp }
		local head = math.sin(s.phase * 1.6) * math.rad(4) * move + idle * math.rad(2)
		if kind == "bonehead" then
			arms.rightArm += s.kick * math.rad(55) -- the gun arm kicks up
		elseif kind == "wick" then
			arms.leftArm += s.kick * math.rad(70) -- throws its arms up as it fires
			arms.rightArm += s.kick * math.rad(70)
		elseif kind == "brute" then
			if now < (s.windupUntil or 0) then
				local shake = math.sin(now * 60) * math.rad(6)
				arms.leftArm, arms.rightArm = -math.rad(70) + shake, -math.rad(70) - shake -- fists pulled back
				pitch = math.rad(10)
			elseif s.speed > 25 then
				arms.leftArm, arms.rightArm = math.rad(80), math.rad(80) -- fists out front for the charge
				pitch = -math.rad(20)
			end
			arms.leftArm += s.kick * math.rad(45)
			arms.rightArm += s.kick * math.rad(45)
		elseif kind == "digger" then
			arms.rightArm += s.kick * math.rad(110) -- the throwing arm
		elseif kind == "banshee" then
			-- Floats instead of walking, arms lifted, flinging them up as it wails.
			legs.leftLeg, legs.rightLeg = math.rad(10), math.rad(-10)
			y += 0.6 + math.sin(now * 3 + s.seed) * 0.35
			arms.leftArm += math.rad(30) + s.kick * math.rad(70)
			arms.rightArm += math.rad(30) + s.kick * math.rad(70)
		elseif kind == "knight" or kind == "bulwark" then
			-- Shield held up in front (the Bulwark's tower shield already faces forward, so it just holds still).
			arms.leftArm = kind == "bulwark" and 0 or math.rad(70)
			arms.rightArm += s.kick * math.rad(50)
		elseif kind == "chorister" then
			-- Floats, swaying to the hymn; lifts its book and tips its head back to sing.
			y += 0.7 + math.sin(now * 2.4 + s.seed) * 0.4
			roll += math.sin(now * 1.7 + s.seed) * math.rad(6)
			arms.leftArm, arms.rightArm = math.rad(8) + s.kick * math.rad(35), math.rad(8) + s.kick * math.rad(35)
			head = math.sin(now * 3 + s.seed) * math.rad(5) - s.kick * math.rad(18)
		elseif kind == "gargoyle" then
			-- Prowls low; crouches before it dives, wings spread; flaps hard through the dive.
			if now < (s.windupUntil or 0) then
				pitch = math.rad(14)
				y -= 0.25
			elseif s.speed > 25 then
				pitch = -math.rad(18)
				y += 0.8
			end
		elseif kind == "bellringer" then
			-- Its raised arm (the left arm's part, on its right side) shakes the handbell as it rings.
			arms.leftArm = math.rad(10) + math.sin(now * 38) * math.rad(28) * s.kick
		elseif kind == "wisp" then
			-- Floats and bobs, leaning into its darts.
			y += 1 + math.sin(now * 4 + s.seed) * 0.35
			pitch = -math.rad(20) * move + s.kick * math.rad(10)
			roll += math.sin(now * 3 + s.seed) * math.rad(8)
		elseif kind == "golem" then
			-- A heavy brass plod; both arms fling up as it throws its planets.
			arms.leftArm += s.kick * math.rad(60)
			arms.rightArm += s.kick * math.rad(60)
		elseif kind == "seer" then
			-- Floats, hands raised; flings them out as the beam fires.
			legs.leftLeg, legs.rightLeg = 0, 0
			y += 0.9 + math.sin(now * 2 + s.seed) * 0.3
			arms.leftArm, arms.rightArm = math.rad(25) + s.kick * math.rad(60), math.rad(25) + s.kick * math.rad(60)
		elseif kind == "eclipse" then
			-- Hangs high and slow; rocks back when it fires.
			y += 2 + math.sin(now * 1.2 + s.seed) * 0.6
			pitch = s.kick * math.rad(10)
			roll = math.sin(now * 0.9 + s.seed) * math.rad(4)
		elseif kind == "cogling" then
			-- Scurries on quick little legs; spins up (a shudder) before it throws its cog.
			legs.leftLeg, legs.rightLeg = swing * math.rad(45), -swing * math.rad(45)
			arms.leftArm, arms.rightArm = -swing * math.rad(45), swing * math.rad(45)
			if now < (s.windupUntil or 0) then roll += math.sin(now * 70) * math.rad(6) end
		elseif kind == "cuckoo" then
			-- Waddles; as it calls, the bird lunges out of its door and the wings fling up.
			head = -s.kick * math.rad(35)
			arms.leftArm, arms.rightArm = s.kick * math.rad(80), s.kick * math.rad(80)
			pitch += math.sin(now * 2 + s.seed) * math.rad(2)
		elseif kind == "soldier" then
			-- A stiff toy march, legs swinging high, arms straight; run down, it stands slumped and still.
			legs.leftLeg, legs.rightLeg = swing * math.rad(40), -swing * math.rad(40)
			arms.leftArm, arms.rightArm = -swing * math.rad(30), math.rad(20) + s.kick * math.rad(25)
			if model:GetAttribute("Unwound") then
				pitch, y = math.rad(12), y - 0.2
				head = math.rad(25)
				arms.leftArm, arms.rightArm = math.rad(-8), math.rad(-8)
			end
		elseif kind == "automaton" then
			-- A heavy, slow stomp, its whole body shaking with each step; it rears back when it strikes.
			y += math.abs(math.sin(s.phase * 0.6)) * 0.25 * move
			roll = math.sin(s.phase * 0.6) * math.rad(4) * move
			pitch = s.kick * math.rad(-8)
			arms.leftArm, arms.rightArm = arms.leftArm + s.kick * math.rad(40), arms.rightArm + s.kick * math.rad(40)
		elseif kind == "heartwood" then
			-- Rooted: it never walks, only shivers a little as it fires and is hit.
			y, roll = 0, 0
			pitch = s.kick * math.rad(2) + s.squash * math.rad(3)
		elseif kind == "warden" then
			-- The Hedgewarden's Arm (both arms and the shears, role rightArm) rests with the shears held level ahead:
			-- a positive angle lifts the tips, a negative one dips them (as does a negative body pitch, a lean forward).
			-- Raised back and shaking through a lunge's warning, thrust out level (4 degrees down, with the lean)
			-- through the lunge, clacked as the shears fire, and tips in the ground, the body bowed over them, while
			-- it's stuck (GuardDown: 46 degrees down in all, the joint 6.4 up and the tips 9.2 out).
			if now < (s.windupUntil or 0) then
				arms.rightArm = math.rad(35) + math.sin(now * 50) * math.rad(4)
				pitch = math.rad(8)
			elseif s.speed > 25 then
				arms.rightArm = math.rad(10)
				pitch = -math.rad(14)
			elseif model:GetAttribute("GuardDown") then
				arms.rightArm = -math.rad(34)
				pitch = -math.rad(12)
			end
			arms.rightArm += s.kick * math.rad(13)
		end
		local flap = 0
		if kind == "gargoyle" and not stone then
			local fast = s.speed > 25 or now < (s.windupUntil or 0)
			flap = math.sin(now * (fast and 22 or 4) + s.seed) * math.rad(fast and 40 or 10) + (now < (s.windupUntil or 0) and math.rad(30) or 0)
		end
		-- Rise out of the floor when it appears; spin up and fade when it dies.
		local age = now - s.born
		if opts.spawnPop and age < 0.35 then y -= (1 - backOut(age / 0.35)) * 2.5 end
		local fade = 0
		if opts.dying then
			s.dieAt = s.dieAt or now
			local k = math.clamp((now - s.dieAt) / 0.4, 0, 1)
			yaw = k * math.pi * 3
			y += k * 1.5
			fade = k
			arms.leftArm, arms.rightArm = math.rad(150) * k, math.rad(150) * k
		end
		roll += shudder * math.rad(6)
		yaw += shudder * math.rad(4)
		-- (The stagger as it turns weak: rocked back and sunk a little, see weakMoment.)
		pitch += s.stagger * math.rad(18)
		y -= s.stagger * 0.2
		for _, p in ipairs(s.parts) do
			p.weld.C0 = lean * CFrame.new(0, y, 0) * CFrame.Angles(pitch, yaw, roll) * p.c0
		end
		for _, l in ipairs(s.limbs) do
			local a = arms[l.role] or legs[l.role]
			if a then
				l.weld.C0 = l.c0 * CFrame.Angles(a, 0, 0)
			elseif l.role == "head" then
				l.weld.C0 = l.c0 * CFrame.Angles(head, 0, 0)
			elseif l.role == "flame" then
				l.weld.C0 = l.c0 * CFrame.Angles(0, 0, math.sin(now * 6 + s.seed) * math.rad(12))
			elseif l.role == "key" then
				-- A Windup Soldier's key: slowly unwinding as it marches, spinning fast while it's wound back up.
				s.key = (s.key or 0) + dt * (model:GetAttribute("Unwound") and 14 or 2.5)
				l.weld.C0 = l.c0 * CFrame.Angles(0, 0, s.key)
			elseif l.role == "orbit" then
				-- Turns about its joint (an orrery's planets, a wisp's crown of points, the Eclipse's corona, the
				-- Automaton's shoulder gears and clock hands).
				l.weld.C0 = l.c0 * CFrame.Angles(0, now * (l.spin or 1.2), 0)
			elseif l.role == "leftWing" or l.role == "rightWing" then
				l.weld.C0 = l.c0 * CFrame.Angles(0, 0, (l.role == "leftWing" and 1 or -1) * flap)
			elseif l.role == "shutter" then
				-- The Heartwood's bark shutters: shut until its heart opens (HeartOpen), then each swings out over about
				-- a second, 110 degrees about the level line through its hinge, at right angles to the line out from the
				-- trunk's middle to the hinge, top first. (Worked out in the joint's own axes, however the rig turned them.)
				local want = model:GetAttribute("HeartOpen") and 1 or 0
				l.open += math.clamp(want - l.open, -dt, dt)
				local out = l.c0.Position * flat
				if out.Magnitude > 0.01 then
					local axis = l.c0:VectorToObjectSpace(Vector3.new(out.Unit.Z, 0, -out.Unit.X)) -- (straight up, crossed with out)
					l.weld.C0 = l.c0 * CFrame.fromAxisAngle(axis, math.rad(110) * l.open)
				end
			end
		end
		if fade > 0 or s.faded then
			for _, part in ipairs(s.meshParts) do part.LocalTransparencyModifier = fade end
			s.faded = fade > 0
		end
		return
	end

	local y, pitch, roll, yaw, sq = 0, 0, 0, 0, 0
	if kind == "bonehead" then
		-- A gentle shuffle (toned down after playtesting: it was too bouncy).
		local step = s.phase * 0.75
		y = math.abs(math.sin(step)) * 0.2 * move + idle * 0.04
		roll = math.sin(step) * math.rad(6) * move
		pitch = -math.rad(4) * move
	elseif kind == "wick" then
		-- Hops about like jelly, squashing as it lands.
		local hop = math.abs(math.sin(s.phase * 0.8))
		y = hop * 0.9 * move
		sq = (1 - hop) * 0.2 * move + idle * 0.04
		roll = math.sin(now * 2.6 + s.seed) * math.rad(5)
	elseif kind == "brute" then
		-- Heavy stomping sway; shakes while winding up, leans hard into a charge.
		y = math.abs(math.sin(s.phase * 0.6)) * 0.3 * move
		roll = math.sin(s.phase * 0.6) * math.rad(8) * move
		pitch = -math.rad(8) * move
		if now < (s.windupUntil or 0) then
			roll += math.sin(now * 70) * math.rad(5)
			pitch = math.rad(12)
			sq = 0.12
		elseif s.speed > 25 then
			pitch = -math.rad(24)
		end
	elseif kind == "keeper" then
		-- Floats and sways.
		y = math.sin(now * 1.6 + s.seed) * 0.7
		roll = math.sin(now * 1.1 + s.seed) * math.rad(4)
		pitch = -math.rad(5) * move
	elseif kind == "bell" then
		-- The Great Bell hangs in the air swinging; each toll swings it hard; it leaps up and comes down for a slam.
		y = 0.6 + math.sin(now * 1.3 + s.seed) * 0.5
		roll = math.sin(now * 1.8 + s.seed) * math.rad(7) + math.sin(now * 9) * s.kick * math.rad(12)
		local hop = model:GetAttribute("Hop")
		if hop then
			local k = (workspace:GetServerTimeNow() - hop) / 0.9
			if k >= 0 and k < 1 then
				y += math.sin(k * math.pi) * 14
				pitch = math.rad(12) * math.sin(k * math.pi)
			end
		end
	end
	pitch += s.kick * math.rad(16) -- recoil rocks it back
	sq += s.kick * 0.1 + s.squash * 0.22
	-- Pop in when it appears; spin and shrink away when it dies.
	local grow = 1
	local age = now - s.born
	if opts.spawnPop and age < 0.35 then grow = math.max(0.05, backOut(age / 0.35)) end
	if opts.dying then
		s.dieAt = s.dieAt or now
		local k = math.clamp((now - s.dieAt) / 0.4, 0, 1)
		grow = math.max(0.05, 1 - k)
		yaw = k * math.pi * 3
		y += k * 1.2
	end
	roll += shudder * math.rad(6)
	yaw += shudder * math.rad(4)
	-- (The stagger as it turns weak: a big squash, rocked back, see weakMoment.)
	sq += s.stagger * 0.3
	pitch += s.stagger * math.rad(10)
	local scale =Vector3.new(1 + sq, 1 - sq, 1 + sq) * grow
	for _, p in ipairs(s.parts) do
		local drop = p.size.Y * (1 - scale.Y) / 2 -- keeps the feet on the floor while squashed or shrunk
		p.weld.C0 = lean * CFrame.new(0, y - drop, 0) * CFrame.Angles(pitch, yaw, roll) * p.c0
		p.part.Size = p.size * scale
	end
end

local function animateAll(dt)
	local now = os.clock()
	for _, m in ipairs(enemyFolder:GetChildren()) do
		animate(m, m:GetAttribute("Kind"), dt, now, { spawnPop = true })
	end
	for _, m in ipairs(dyingFolder:GetChildren()) do
		animate(m, m:GetAttribute("Kind"), dt, now, { dying = true })
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local look = p.Character and p.Character:FindFirstChild("BodyLook")
		if look then animate(look, p:GetAttribute("Body"), dt, now, { spawnPop = true }) end
	end
	if bestiary and Shared.inLobby(camera.CFrame.Position) then
		for _, m in ipairs(bestiary:GetChildren()) do
			if m:IsA("Model") and m.Name:sub(1, 5) == "Show_" then animate(m, m.Name:sub(6), dt, now, {}) end
		end
	end
	for m in pairs(anim) do
		if not m.Parent then anim[m] = nil end
	end
end

-- Your collection and the Soul Forge --------------------------------------------------------------
-- The Bestiary shows enemies you haven't collected as dark silhouettes, and the Forge labels show what
-- you own. Both are per player, so they're drawn here from your own saved attributes.
local function refreshCollection()
	local collected, count = {}, 0
	for id in string.gmatch(player:GetAttribute("Collected") or "", "[^,]+") do
		collected[id] = true
	end
	for _, id in ipairs(Shared.COLLECTION) do
		if collected[id] then count += 1 end
	end
	if bestiary then
		local sign = bestiary:FindFirstChild("Sign")
		local signText = sign and sign:FindFirstChildWhichIsA("TextLabel", true)
		if signText then signText.Text = "BESTIARY  " .. count .. "/" .. #Shared.COLLECTION end
		-- The dark "not found yet" glows only switch on while your camera is in the lobby, so they never use up
		-- the glow limit down in the dungeon.
		local lobbyView = Shared.inLobby(camera.CFrame.Position)
		for _, kind in ipairs(Shared.BESTIARY_KINDS) do
			local known = collected[kind]
			local show = bestiary:FindFirstChild("Show_" .. kind)
			if show then
				local shadow = show:FindFirstChild("Locked")
				if not known and not shadow then
					make("Highlight", { Name = "Locked", FillColor = DARK, FillTransparency = 0, OutlineColor = PURPLE, OutlineTransparency = 0.4, DepthMode = Enum.HighlightDepthMode.Occluded }, show)
				elseif known and shadow then
					shadow:Destroy()
				end
				local s = show:FindFirstChild("Locked")
				if s then s.Enabled = lobbyView end
			end
			local plaque = bestiary:FindFirstChild("Plaque_" .. kind)
			if not (show and plaque) and not bestiary:GetAttribute("Missing_" .. kind) then
				bestiary:SetAttribute("Missing_" .. kind, true) -- (warned once)
				warn("Enter: the Hall of Souls has no statue or plaque for " .. kind)
			end
			local g = plaque and plaque:FindFirstChildOfClass("SurfaceGui")
			if g and g:FindFirstChild("Title") then
				g.Title.Text = known and plaque:GetAttribute("Title") or "???"
				local info = known and plaque:GetAttribute("Info") or (kind == "keeper" and "Defeat it to add it to your Bestiary" or "Possess one to add it to your Bestiary")
				if not known and Shared.ENEMIES[kind] and (Shared.ENEMIES[kind].floor or 1) > 1 then info = "Lurks on a deeper floor..." end
				if collected[kind .. "_golden"] then info = "★ GOLDEN FOUND ★  " .. info end
				if kind == "keeper" and collected.keeper_master then info = "◆ UNSCATHED ◆  " .. info end
				g.Info.Text = info
			end
		end
		-- The trophies, dark until earned: Unscathed (the Keeper beaten without a hit), and one for beating the
		-- top floor's boss on each difficulty tier. { model, collected key, title, earned text, how to earn it, glow colour }
		local trophies = { { "Trophy_master", "keeper_master", "UNSCATHED", "The Keeper, beaten without a single hit", "Beat the Keeper without getting hit", GOLD } }
		for _, t in ipairs(Shared.DIFFICULTY) do
			table.insert(trophies, { "Trophy_" .. t.id, "beat_" .. t.id, string.upper(t.name) .. " CONQUERED", "The whole spire, beaten on " .. t.name, t.trophy, t.color })
		end
		for _, t in ipairs(trophies) do
			local trophy = bestiary:FindFirstChild(t[1])
			if trophy then
				local known = collected[t[2]]
				local orb = trophy:FindFirstChild("Round") or trophy -- (only the trophy's round goes dark, not its label)
				local shadow = orb:FindFirstChild("Locked")
				if not known and not shadow then
					make("Highlight", { Name = "Locked", FillColor = DARK, FillTransparency = 0, OutlineColor = t[6], OutlineTransparency = 0.4, DepthMode = Enum.HighlightDepthMode.Occluded }, orb)
				elseif known and shadow then
					shadow:Destroy()
				end
				local s = orb:FindFirstChild("Locked")
				if s then s.Enabled = lobbyView end
				local glow = orb:FindFirstChild("PointLight", true)
				if glow then glow.Enabled = known == true end
				local tg = trophy.Base:FindFirstChildOfClass("SurfaceGui")
				if tg then
					tg.Title.Text = known and t[3] or "???"
					tg.Info.Text = known and t[4] or t[5]
				end
			end
		end
	end
	local owned, found = {}, {}
	for id in string.gmatch(player:GetAttribute("Guns") or "", "[^,]+") do owned[id] = true end
	for id in string.gmatch(player:GetAttribute("Found") or "", "[^,]+") do found[id] = true end
	local forge = workspace:FindFirstChild("Forge")
	for _, stand in ipairs(forge and forge:GetChildren() or {}) do
		local id, cost = stand:GetAttribute("GunId"), stand:GetAttribute("Cost")
		local label = id and stand:FindFirstChild("Price") and stand.Price:FindFirstChildOfClass("TextLabel")
		if label then
			local name = Shared.ATTACKS[id].name
			local floor = Shared.ATTACKS[id].floor
			if owned[id] then
				label.Text = name .. "\nUNLOCKED"
				label.TextColor3 = Color3.fromRGB(120, 255, 170)
			elseif player:GetAttribute("SaveLoading") then
				label.Text = "Loading your save…" -- (not yet known whether it's yours)
				label.TextColor3 = Color3.fromRGB(170, 160, 190)
			elseif floor and not found[id] then
				-- A higher floor's gun: it has to be found up there first.
				label.Text = "???\nFind it on " .. Shared.FLOORS[floor].name
				label.TextColor3 = Color3.fromRGB(170, 160, 190)
			else
				local onPad = UserInputService:GetLastInputType().Name:sub(1, 7) == "Gamepad"
				label.Text = name .. "\n" .. cost .. " souls" .. (onPad and "  [X]" or UserInputService.KeyboardEnabled and "  [F]" or "")
				label.TextColor3 = (player:GetAttribute("Souls") or 0) >= cost and GOLD or Color3.fromRGB(200, 170, 170)
			end
		end
	end
end
task.spawn(function()
	while true do
		pcall(refreshCollection)
		task.wait(0.5)
	end
end)

-- Aiming, shooting, rolling ---------------------------------------------------------------------
local aimPoint = Vector3.new(0, Y, -10)
local shooting = false
local lastShot = 0
local roll = { active = false, readyAt = 0, ground = RaycastParams.new() }
local hitReadyAt = 0 -- after a hit you can't be hit again for a moment
local currentRoom

local function currentAttack()
	local body = player:GetAttribute("Body") or ""
	if body ~= "" then
		local id = Shared.ENEMIES[body].attack
		return Shared.ATTACKS[id], id
	end
	return Shared.gunAttack(player) -- (the Two-Faced Revolver's current face)
end

-- charge: for the Soul Charger, how charged the shot is (0 to 1).
local function tryShoot(root, charge)
	local attack, id = currentAttack()
	local cooldown = attack.cooldown * (attack.gun and (player:GetAttribute("FireRate") or 1) or 1)
	local now = os.clock()
	if now - lastShot < cooldown then return end
	if range.on and (attack.lob or attack.lantern or attack.crow) then return end -- (the server draws its shots: the range swaps it for a pistol)
	if attack.gun and not ammo.take() then -- empty, or reloading
		if attack.graze then special.grazeHint() end -- (a Hummingbird never reloads: say how it fills)
		return
	end
	lastShot = now
	if attack.lob then
		-- A lobbed bomb: the server needs how far away you aimed, and draws the arc for everyone.
		ammo.sent += 1
		ShootRemote:FireServer(root.Position, (aimPoint - root.Position) * flat)
		ammo.tellServer()
		playSound("roll", 0.8)
		return
	end
	local dir = (aimPoint - root.Position) * flat
	if dir.Magnitude < 0.5 then dir = root.CFrame.LookVector * flat end
	dir = dir.Unit
	-- A gun's shots leave from its muzzle, aimed from there at your crosshair (a possessed body's from its middle).
	local origin = root.Position + dir * 1.5
	local gun = attack.gun and player.Character and player.Character:FindFirstChild("HeldGun")
	local part, forward
	if gun then part, forward = gunFx.muzzle(gun) end -- (not `gun and gunFx.muzzle(gun)`: that keeps only the first result)
	if part and forward then
		local tip = part.Position + forward * gunFx.reach(part)
		local muzzle = Vector3.new(tip.X, root.Position.Y, tip.Z)
		if ((muzzle - root.Position) * flat).Magnitude < 6.5 then
			origin = muzzle
			local toAim = (aimPoint - muzzle) * flat
			if toAim.Magnitude > 4 then dir = toAim.Unit end
		end
	end
	if attack.spread then
		-- A wobbly gun: the server is sent the wobbled aim, so everyone sees these same shots.
		dir = CFrame.Angles(0, math.rad((math.random() * 2 - 1) * attack.spread), 0):VectorToWorldSpace(dir)
	end
	local angles, radius, pierce, bounce = Shared.shotStats(attack, player) -- (with your upgrade cards)
	charge = attack.charge and charge or nil
	if charge and charge >= 0.25 then
		-- A charged Soul Charger shot: bigger, and piercing from 60% (the server works out the damage).
		radius *= 1 + (attack.chargedRadius / attack.radius - 1) * charge
		pierce = pierce or charge >= 0.6
	end
	local damage = Shared.shotDamage(attack, player, charge) -- (only the Firing Range's dummies go by this: the server works out the rest)
	-- (A Cuckoo's shots hang a moment before they fly; a Second Hand's leave an echo hanging that flies later.)
	local starts = { attack.hang or 0, attack.echo }
	local function volley(from)
		local base = math.deg(math.atan2(dir.X, -dir.Z))
		local fired = workspace:GetServerTimeNow()
		for _, wait in ipairs(starts) do
			for _, off in ipairs(angles) do
				local a = math.rad(base + off)
				addBullet({ x = from.X, z = from.Z, vx = math.sin(a) * attack.speed, vz = -math.cos(a) * attack.speed, t0 = fired + wait, life = attack.life or Shared.PLAYER_BULLET_LIFE, radius = radius, color = attack.color, pierce = pierce, bounce = bounce,
					home = attack.home, boomerang = attack.boomerang, curl = attack.curl, recall = attack.recall, owner = player, kind = id, damage = damage })
				if range.on then range.queue({ from.X, from.Z, math.sin(a) * attack.speed, -math.cos(a) * attack.speed, fired + wait, id, attack.charge and radius or nil, attack.charge and pierce or nil }) end
			end
		end
	end
	volley(origin)
	-- Coffin Nailer: the rest of the burst follows from wherever you are by then (the server does the same).
	for k = 1, (attack.burst or 1) - 1 do
		task.delay(k * attack.burstGap, function()
			local r = getRoot()
			if r and not player:GetAttribute("Down") then
				volley(r.Position + (origin - root.Position) * flat)
				gunFx.shot(player, attack)
				shotSound(id)
			end
		end)
	end
	if not range.on then -- (the Firing Range's shots don't go through the server's game: range.queue shows them to others)
		ammo.sent += 1 -- (counted, as the server counts them, so a Hummingbird's clip can follow the server's: special.onGraze)
		ShootRemote:FireServer(origin, dir, charge)
		ammo.tellServer()
	end
	gunFx.shot(player, attack, charge)
	local big = charge and charge >= 0.6
	shotSound(id, big)
	if big then shakeUntil = os.clock() + 0.15 end
end

local function startRoll()
	hud.glow.roll = false -- (pressed: the roll tip's glow is done)
	local root, humanoid = getRoot()
	if roll.active or os.clock() < roll.readyAt or not root or not humanoid or player:GetAttribute("Down") or not player:GetAttribute("InRun") then return end
	local dir = humanoid.MoveDirection * flat
	if dir.Magnitude < 0.1 then dir = (aimPoint - root.Position) * flat end
	if dir.Magnitude < 0.1 then return end
	dir = dir.Unit
	if currentAttack().blink then
		-- Inside a Banshee the roll is a short blink instead (stopping at walls).
		roll.readyAt = os.clock() + 0.6
		local hit = workspace:Raycast(root.Position, dir * 14, rayParams)
		local target = hit and (hit.Position - dir * 1.5) or (root.Position + dir * 14)
		local from = root.Position
		root.CFrame = CFrame.new(target.X, root.Position.Y, target.Z) * (root.CFrame - root.CFrame.Position)
		RollRemote:FireServer()
		ring(from, 3, Color3.fromRGB(170, 220, 255), 0.35)
		ring(target, 3, Color3.fromRGB(170, 220, 255), 0.35)
		playSound("roll", 1.6)
		hitReadyAt = math.max(hitReadyAt, os.clock() + 0.3)
		return
	end
	roll.active = true
	roll.start = os.clock()
	roll.dir = dir
	RollRemote:FireServer()
	playSound("roll")
	local attachment = root:FindFirstChild("RootAttachment") or make("Attachment", {}, root)
	local push = make("LinearVelocity", {
		Attachment0 = attachment, RelativeTo = Enum.ActuatorRelativeTo.World, VelocityConstraintMode = Enum.VelocityConstraintMode.Plane,
		PrimaryTangentAxis = Vector3.xAxis, SecondaryTangentAxis = Vector3.zAxis, PlaneVelocity = Vector2.new(dir.X, dir.Z) * Shared.ROLL_SPEED * (player:GetAttribute("RollMult") or 1), MaxForce = 1e6,
	}, root)
	task.delay(Shared.ROLL_TIME, function()
		push:Destroy()
		roll.active = false
		roll.readyAt = os.clock() + Shared.ROLL_COOLDOWN + (player:GetAttribute("RollDelay") or 0)
	end)
end

-- Clips -------------------------------------------------------------------------------------------------
-- Your gun's clip, counted here so the HUD and reloading feel instant (the server keeps the same count). It
-- reloads by itself when it's empty, or early with R (RB on a controller). Possessed bodies never reload.
ammo.count = 0
ammo.sent = 0 -- shot messages sent to the server since joining (see special.onGraze)
ammo.owed = nil :: boolean? -- the server is still to be told about a reload, see ammo.tellServer
function ammo.gunAttack()
	local id = player:GetAttribute("Gun") or "pistol"
	return Shared.ATTACKS[id] or Shared.ATTACKS.pistol, id
end
-- After changing guns, what's left in that gun's clip (full for a new one; the server keeps the same count), and the
-- end of a reload once its time is up. Returns the gun and its clip size (nil for a gun that never reloads).
ammo.held = {} -- gun id -> what was left in its clip when you put it away on your belt
function ammo.check()
	local attack, id = ammo.gunAttack()
	local clip = Shared.clipOf(attack, player)
	if ammo.gun ~= id then
		-- (One put away mid-reload comes back empty, and starts reloading.)
		if ammo.gun then ammo.held[ammo.gun] = ammo.reloadEnd and 0 or ammo.count end
		ammo.gun, ammo.count, ammo.reloadEnd, ammo.chargeStart = id, ammo.held[id] or clip or 0, nil, nil
		if clip and ammo.count <= 0 and not attack.graze then -- (a Hummingbird never reloads)
			ammo.reloadLen = Shared.reloadTime(attack, player)
			ammo.reloadEnd = os.clock() + ammo.reloadLen
			ammo.pressed, ammo.markHit = false, nil
		end
	end
	if ammo.reloadEnd and os.clock() >= ammo.reloadEnd then
		ammo.count, ammo.reloadEnd = clip or 0, nil
		playSound("ehit", 2.2)
		if range.on and attack.active then player:SetAttribute("RadLevel", nil) end -- (it reloaded by itself: the streak's over)
	end
	return attack, clip
end
-- Uses a shot from the clip (false if it's empty or reloading).
function ammo.take()
	local _, clip = ammo.check()
	if not clip then return true end
	if ammo.reloadEnd or ammo.count <= 0 then return false end
	ammo.count -= 1
	if ammo.count <= 0 then ammo.reload(true) end
	return true
end
-- (The server is always told, even when the clip ran dry: if lag cost it a shot, its count would be one
-- behind, and this keeps the two reloading together. afterShot: the clip's last shot started it, so the
-- server is told once that shot is sent, see ammo.tellServer; told first, it would turn the shot down.)
function ammo.reload(afterShot)
	local attack, clip = ammo.check()
	if attack.graze then
		-- A Hummingbird never reloads (nor does the server let it): pressing reload says how it fills.
		if not afterShot then special.grazeHint() end
		return
	end
	if ammo.reloadEnd and attack.active then ammo.activePress(clip) return end
	if not clip or ammo.reloadEnd or ammo.count >= clip or not (player:GetAttribute("InRun") or range.on) or player:GetAttribute("Down") then return end
	ammo.reloadLen = Shared.reloadTime(attack, player)
	ammo.reloadEnd = os.clock() + ammo.reloadLen
	ammo.pressed, ammo.markHit = false, nil
	if range.on then
		ammo.owed = nil -- (the range's shots are this screen's own: nothing to tell the server)
	elseif afterShot then
		ammo.owed = true
	else
		ReloadRemote:FireServer()
	end
	playSound("reload", math.clamp(1 / ammo.reloadLen, 0.7, 1.5))
	if attack.recall then -- (Revenant Blades: here at once; the server does the same, and others in the range are told)
		special.recallBlades(player)
		if range.on and range.company() then range.remote:FireServer("recall") end
	end
end
function ammo.tellServer()
	if not ammo.owed then return end
	ammo.owed = nil
	ReloadRemote:FireServer()
end
function ammo.reset()
	ammo.gun, ammo.reloadEnd, ammo.chargeStart = nil, nil, nil
	ammo.held = {}
end
-- Heartbeat Revolver: R again while it reloads. Inside the beat (Shared.RAD) it's done at once and hits harder (the server
-- counts it); outside, the count starts over. One try a reload.
function ammo.activePress(clip)
	if ammo.pressed or not ammo.reloadEnd then return end
	ammo.pressed = true
	local k = 1 - (ammo.reloadEnd - os.clock()) / ammo.reloadLen
	local hit = k >= Shared.RAD.mark[1] and k <= Shared.RAD.mark[2]
	if not range.on then
		ReloadRemote:FireServer("active", hit)
	else
		-- (On the Firing Range this screen keeps the count itself, as the server does in a run: only here, and
		-- cleared on the way out.)
		player:SetAttribute("RadLevel", hit and math.min((player:GetAttribute("RadLevel") or 0) + 1, Shared.RAD.max) or nil)
	end
	ammo.markHit = hit
	if hit then
		ammo.count, ammo.reloadEnd = clip, nil
		playSound("weak", 2.6)
		gunFx.word(Shared.RAD.words[math.random(#Shared.RAD.words)], true)
	else
		playSound("ehit", 0.7)
		gunFx.word(Shared.RAD.miss, false)
	end
end

-- Gun animations ------------------------------------------------------------------------------------------
-- Everyone's gun (the server welds it into their right hand as HeldGun) kicks back and flashes when they shoot,
-- throws out casings, flips over while they reload and twirls when they pick up a new one. It's all drawn on
-- each screen by bending the gun's welds, so none of it costs anything on the network.
gunFx.state = {} -- player -> { kick, flourish, ... }
-- A held gun's weld C0 as the server made it (its BaseC0 attribute). It's kept on the weld itself: a weak table
-- keyed by welds lost entries whenever Roblox dropped a weld's Lua handle, and the next kick then saved an
-- already-bent C0 as the base, leaving guns stuck at odd angles (even backwards).
function gunFx.base(weld)
	local base = weld:GetAttribute("BaseC0")
	if not base then
		base = weld.C0
		weld:SetAttribute("BaseC0", base)
	end
	return base
end
gunFx.casings = {}
gunFx.out = {} -- players whose Bone Boomerang is in the air this frame (their hand is empty)
Players.PlayerRemoving:Connect(function(p) gunFx.state[p] = nil end)

function gunFx.get(p)
	local s = gunFx.state[p]
	if not s then
		s = { kick = 0 }
		gunFx.state[p] = s
	end
	return s
end

-- The hand a gun is welded to, and the gun's own frame in that hand (the grip, tipped down as in holdGun).
function gunFx.frame(model)
	local weld = model:FindFirstChildWhichIsA("Weld", true)
	local hand = weld and weld.Part0
	local grip = hand and hand:FindFirstChild("RightGripAttachment")
	return hand, grip and grip.CFrame * CFrame.Angles(math.rad(-20), 0, 0)
end

-- The gun's muzzle (the part furthest along the barrel) and which way the barrel points.
function gunFx.muzzle(model)
	local hand, g = gunFx.frame(model)
	if not g then return end
	local best, bestZ
	for _, part in ipairs(model:GetChildren()) do
		local weld = part.Name ~= "Rotor" and part:FindFirstChildOfClass("Weld") -- (a Whirligig's rotor is no barrel)
		if weld then
			local z = (g:Inverse() * gunFx.base(weld)).Position.Z - part.Size.Z / 2
			if not bestZ or z < bestZ then best, bestZ = part, z end
		end
	end
	return best, (hand.CFrame * g).LookVector
end

-- How far the muzzle sticks out in front of a part's middle (a gun mesh says how long it is).
function gunFx.reach(part)
	local length = part:GetAttribute("Length")
	return length and length / 2 or part.Size.Z / 2
end

-- Someone fired their gun: a kick, a muzzle flash and casings (charge makes a Soul Charger kick harder).
function gunFx.shot(p, attack, charge)
	local model = p.Character and p.Character:FindFirstChild("HeldGun")
	if not model or not attack.gun then return end
	local s = gunFx.get(p)
	s.kick = math.min(1.6, s.kick + (attack.kick or 0.5) * (1 + 2 * (charge or 0)))
	if attack.active then s.squeeze = os.clock() end -- (the Heartbeat Revolver's heart squeezes out each shot)
	local part, forward = gunFx.muzzle(model)
	if not part then return end
	local size = 0.7 + (charge or 0) * 1.2
	-- (A shot style's muzzle flashes in its glow, and a flame style's spits fire.)
	local style = range.styleOf(p)
	local glow = style and (style.glow or Color3.fromHSV(bulletLook.hue / 8, 0.9, 1))
	local flash = make("Part", {
		Shape = Enum.PartType.Ball, Size = Vector3.one * size, CFrame = CFrame.new(part.Position + forward * (gunFx.reach(part) + size / 3)),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = glow or attack.color, Transparency = 0.1,
	}, fxFolder)
	if style and style.burst and (p == player or perf.level >= 2) then bulletLook.puff(flash.Position, glow, 1, "burst", style, 2.6) end
	TweenService:Create(flash, TweenInfo.new(0.09), { Size = Vector3.one * size * 1.8, Transparency = 1 }):Play()
	task.delay(0.1, function() flash:Destroy() end)
	if attack.chain then
		-- A Storm Coil spits a crackle of lightning out of the muzzle (and its ball of lightning flares).
		s.zap = os.clock()
		local side = CFrame.Angles(0, (math.random() - 0.5) * 0.8, 0):VectorToWorldSpace(forward)
		lightning(flash.Position, flash.Position + side * (1.5 + math.random()), 0.08, 0.1)
	elseif attack.breakOpen then
		-- A break-open gun keeps its shells in until it reloads (gunFx.breakOpen throws them out); a blast of bone dust instead.
		gunFx.dust(flash.Position, forward)
	elseif attack.shell then
		for _ = 1, attack.shells or 1 do gunFx.casing(model, attack) end
	end
end

-- A spent casing flies out of the gun's right side, bounces on the floor and fades (40 at most at once, fewer on a
-- lower effects level).
function gunFx.casing(model, attack)
	local body = model:FindFirstChild("Body")
	if not body then return end
	if #gunFx.casings >= perf.n(40, 0.5, 0.2) then
		local old = table.remove(gunFx.casings, 1)
		old:Destroy()
	end
	local big = (attack.shells or 1) > 1 -- shotgun shells
	local c = make("Part", {
		Size = big and Vector3.new(0.24, 0.24, 0.5) or Vector3.new(0.14, 0.14, 0.34), CFrame = body.CFrame * CFrame.new(0.3, 0.2, 0),
		Color = attack.shell, Material = Enum.Material.Metal, CanCollide = true, CanQuery = false, CanTouch = false, CastShadow = false,
		CustomPhysicalProperties = PhysicalProperties.new(0.2, 0.5, 0.35), Massless = true,
	}, fxFolder)
	c.AssemblyLinearVelocity = body.CFrame.RightVector * (6 + math.random() * 5) + Vector3.new(0, 9 + math.random() * 5, 0)
	c.AssemblyAngularVelocity = Vector3.new(math.random(-25, 25), math.random(-25, 25), math.random(-25, 25))
	table.insert(gunFx.casings, c)
	task.delay(1.6, function()
		if not c.Parent then return end
		TweenService:Create(c, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		task.delay(0.5, function()
			local k = table.find(gunFx.casings, c)
			if k then table.remove(gunFx.casings, k) end
			c:Destroy()
		end)
	end)
end

-- A puff of bone dust blown out of a muzzle: a few chips flying forward in a cone and fading (fewer on a lower
-- effects level).
function gunFx.dust(pos, forward)
	for _ = 1, perf.n(6, 0.5, 0) do
		local dir = CFrame.Angles(0, (math.random() - 0.5) * 0.9, 0):VectorToWorldSpace(forward * Vector3.new(1, 0, 1))
		local p = make("Part", {
			Size = Vector3.one * (0.12 + math.random() * 0.12), CFrame = CFrame.new(pos), Color = Color3.fromRGB(236, 226, 200), Material = Enum.Material.SmoothPlastic,
			Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		}, fxFolder)
		TweenService:Create(p, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(pos + dir.Unit * (1.5 + math.random() * 2)) * CFrame.Angles(math.random() * 3, math.random() * 3, 0), Transparency = 1,
		}):Play()
		task.delay(0.3, function() p:Destroy() end)
	end
end

-- The Bone Buster's reload (k: how far through it is): it breaks open, barrels dropping, and throws out its two
-- spent shells; near the end it snaps shut with a jolt and a puff of dust. Returns how far the barrels are down.
function gunFx.breakOpen(s, model, k, attack)
	if not k then
		s.ejected, s.snapped = nil, nil
		return 0
	end
	local function ease(t)
		t = math.clamp(t, 0, 1)
		return t * t * (3 - 2 * t)
	end
	if k > 0.1 and not s.ejected then
		s.ejected = true
		for _ = 1, attack.shells or 2 do gunFx.casing(model, attack) end
	end
	if k > 0.86 and not s.snapped then
		s.snapped = true
		s.kick += 0.4
		local body = model:FindFirstChild("Body")
		if body then gunFx.dust(body.Position, -body.CFrame.UpVector) end
	end
	return 0.85 * ease(k / 0.15) * (1 - ease((k - 0.8) / 0.07))
end

-- The Storm Coil, every frame: the ball of lightning in its cage (the gun mesh's Orb attribute says where, like the
-- Heartbeat Revolver's Heart) flickers with a glow that flares with each shot. Its reload (k: how far through it is)
-- recharges instead of flipping: the ball brightens as it fills, the gun shudders harder and crackles with sparks,
-- and it flashes blue when it's full. Returns its shudder (yaw, tip).
function gunFx.recharge(s, model, k, now)
	local body = model:FindFirstChild("Body")
	local at = body and body:GetAttribute("Orb")
	if typeof(at) == "Vector3" then
		if not s.orb or s.orb.Parent ~= model then
			if s.orb then s.orb:Destroy() end
			s.orb = make("Part", { Name = "OrbGlow", Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = Color3.fromRGB(150, 225, 255),
				Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, model)
		end
		local bright = math.max(k or 0, s.zap and math.exp(-(now - s.zap) / 0.1) or 0)
		local r = body:GetAttribute("Rot") or Vector3.zero
		s.orb.CFrame = body.CFrame * CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z)):Inverse() * CFrame.new(at * body.Size)
		s.orb.Size = Vector3.one * body.Size.X * (0.72 + 0.3 * bright) * (0.95 + math.random() * 0.1)
		local seen = body.Transparency < 0.5 and body.LocalTransparencyModifier < 0.5
		s.orb.Transparency = seen and math.clamp(0.72 - 0.5 * bright + math.random() * 0.1, 0.15, 0.9) or 1
	end
	if not k then
		s.recharged = nil
		return 0, 0
	end
	if body and now - (s.sparkAt or 0) > (perf.level >= 2 and 0.07 or 0.16) then
		s.sparkAt = now
		local c, r = body.Position, body.Size.Magnitude * 0.4
		local function near() return c + Vector3.new((math.random() - 0.5) * r, (math.random() - 0.3) * r, (math.random() - 0.5) * r) end
		lightning(near(), near(), 0.07, 0.06 + 0.05 * k)
	end
	if k > 0.92 and not s.recharged then
		s.recharged = true
		flashModel(model, Color3.fromRGB(150, 220, 255), 0.25)
	end
	local shake = 0.03 + 0.1 * k
	return (math.random() - 0.5) * shake, (math.random() - 0.5) * shake
end

-- Someone picked up a new gun: it twirls and glows (once the server has put it in their hand).
function gunFx.flourish(p)
	local s = gunFx.get(p)
	s.flourish, s.glow = os.clock(), true
end

-- The Heartbeat Revolver's heart (its gun mesh's Heart attribute says where it sits, as a share of the mesh's size
-- from its middle). It beats lub-dub, faster with each beat in a row (60 a minute up to 140), squeezes with every
-- shot and pumps hard on a beat hit (a pink ring and spray for everyone to see). A miss, or a reload left to finish
-- by itself, flatlines it: it stops, goes grey and the gun droops for a moment. While it reloads, the gun tips over
-- on its side to open, and the heart glows bright the whole time the bar is inside the beat (with a thump on your
-- own screen as it gets there). Returns how far it's swelled (pulse, 0 to about 1.5), its roll and its droop.
local HEART_RED, HEART_BRIGHT, HEART_GREY = Color3.fromRGB(255, 50, 90), Color3.fromRGB(255, 140, 210), Color3.fromRGB(130, 130, 140)
function gunFx.beat(p, s, model, k, now, dt)
	local level = p:GetAttribute("RadLevel") or 0
	if s.beatModel ~= model then s.beatModel, s.radLevel = model, nil end -- (a new gun in hand: nothing to compare with yet)
	if s.radLevel and level > s.radLevel then
		s.beatHit, s.flat = now, nil
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root then
			ring(root.Position, 4.5, HEART_BRIGHT, 0.35)
			burst(root.Position + Vector3.new(0, 1, 0), HEART_RED, perf.level >= 2 and 8 or 3, 0.3)
		end
	elseif s.radLevel and level == 0 and s.radLevel > 0 and s.radLevel < Shared.RAD.max then
		s.flat = now -- (a run of max beats starting over isn't a flatline)
	end
	s.radLevel = level
	s.beatPhase = ((s.beatPhase or 0) + dt * (60 + 10 * math.min(level, 8)) / 60) % 1
	local function bump(at) return math.exp(-((s.beatPhase - at) / 0.045) ^ 2) end
	local stopped = s.flat ~= nil and now - s.flat < 1.4
	local pulse = stopped and 0 or math.max(bump(0.05), 0.6 * bump(0.24))
	if s.squeeze then pulse = math.max(pulse, 0.7 * math.exp(-(now - s.squeeze) / 0.07)) end
	if s.beatHit then pulse = math.max(pulse, 1.5 * math.exp(-(now - s.beatHit) / 0.18)) end
	local tip, inMark = 0, false
	if k then
		local m = Shared.RAD.mark
		local open = math.clamp(math.min(k, 1 - k) / 0.18, 0, 1)
		tip = 1.1 * open * open * (3 - 2 * open)
		inMark = k >= m[1] and k <= m[2] and not (p == player and ammo.markHit == false)
		if inMark then
			pulse = math.max(pulse, 0.9)
			if p == player and not s.cued then
				s.cued = true
				playSound("thump", 1.25)
			end
		end
	else
		s.cued = nil
	end
	gunFx.heartGlow(s, model, pulse, stopped and HEART_GREY or inMark and HEART_BRIGHT or HEART_RED)
	return { pulse = pulse, tip = tip, droop = s.flat and 0.5 * math.exp(-(now - s.flat) / 0.5) or 0 }
end

-- The glow over the heart: two lobes and a point lying flat, so from above it's a heart, swelling with pulse.
function gunFx.heartGlow(s, model, pulse, color)
	local body = model:FindFirstChild("Body")
	local at = body and body:GetAttribute("Heart")
	if typeof(at) ~= "Vector3" then return end
	local h = s.heart
	if not h or h.model ~= model or not h.parts[1].Parent then
		if h then gunFx.dropHeart(s, true) end
		h = { model = model, parts = {} }
		for i = 1, 3 do
			local part = make("Part", { Name = "HeartGlow", Material = Enum.Material.Neon, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, model)
			if i < 3 then make("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, part) end
			h.parts[i] = part
		end
		s.heart = h
	end
	local w, tall = body.Size.X, body.Size.Y * 0.3
	local grow = 1.06 + 0.2 * pulse
	-- (Heart is in the straightened gun's axes, barrel along -Z: undo the mesh's Rot turn first.)
	local r = body:GetAttribute("Rot") or Vector3.zero
	local cf = body.CFrame * CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z)):Inverse() * CFrame.new(at * body.Size)
	local seen = body.Transparency < 0.5 and body.LocalTransparencyModifier < 0.5
	local fade = seen and math.clamp(0.9 - 0.45 * pulse, 0.25, 0.9) or 1
	for i, part in ipairs(h.parts) do
		if i < 3 then
			part.Size = Vector3.new(w * 0.52, tall, w * 0.52) * grow
			part.CFrame = cf * CFrame.new((i == 1 and -1 or 1) * w * 0.2 * grow, 0, w * 0.1 * grow)
		else
			part.Size = Vector3.new(w * 0.46, tall * 0.9, w * 0.46) * grow
			part.CFrame = cf * CFrame.new(0, 0, -w * 0.12 * grow) * CFrame.Angles(0, math.rad(45), 0)
		end
		part.Color, part.Transparency = color, fade
	end
end

-- Takes the heart's glow away (it's no longer in hand). keepCount: it's only being remade, so the beat count stays.
function gunFx.dropHeart(s, keepCount)
	if s.heart then
		for _, part in ipairs(s.heart.parts) do part:Destroy() end
		s.heart = nil
	end
	if not keepCount then s.radLevel, s.flat, s.beatHit = nil, nil, nil end
end

-- Every frame: bends each held gun's welds for its kick, reload flip and pickup twirl.
function gunFx.update(dt)
	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	for _, p in ipairs(Players:GetPlayers()) do
		local model = p.Character and p.Character:FindFirstChild("HeldGun")
		local s = model and gunFx.get(p)
		if s then
			s.kick *= math.exp(-dt * 12)
			-- Reloading: one full flip over the reload (yours from your own clock, others' from the server's).
			local k
			if p == player then
				if ammo.reloadEnd then k = 1 - (ammo.reloadEnd - now) / ammo.reloadLen end
			else
				local e, len = p:GetAttribute("ReloadEnd"), p:GetAttribute("ReloadLen")
				if e and len and serverNow < e then k = 1 - (e - serverNow) / len end
			end
			local spin = k and -2 * math.pi * (k * k * (3 - 2 * k)) or 0
			local yaw, lift, tip, droop = 0, 0, 0, 0
			local beat = p:GetAttribute("Gun") == "rad" and gunFx.beat(p, s, model, k, now, dt)
			if beat then
				-- (The Heartbeat Revolver doesn't flip: it tips over on its side to open, and back.)
				spin, tip, droop = 0, beat.tip, beat.droop
				lift += 0.03 * beat.pulse
			elseif s.heart or s.radLevel then
				gunFx.dropHeart(s)
			end
			local attack = Shared.ATTACKS[p:GetAttribute("Gun") or ""]
			if attack and attack.breakOpen then
				spin = 0
				droop = gunFx.breakOpen(s, model, k, attack)
			elseif attack and attack.chain then
				spin = 0
				yaw, tip = gunFx.recharge(s, model, k, now)
			end
			if s.orb and not (attack and attack.chain) then
				s.orb:Destroy()
				s.orb = nil
			end
			if s.flourish then
				local f = (now - s.flourish) / 0.8
				if f >= 1 then
					s.flourish = nil
				else
					yaw = (1 - (1 - f) ^ 3) * 4 * math.pi
					lift = math.sin(f * math.pi) * 0.8
				end
				if s.glow then
					s.glow = nil
					flashModel(model, GOLD, 0.6)
					burst(model:GetPivot().Position, GOLD, 10, 0.35)
					playSound("pickup", 1.6)
				end
			end
			local hidden = gunFx.out[p] == true
			local moving = s.kick > 0.01 or spin ~= 0 or yaw ~= 0 or droop ~= 0 or beat ~= false
			-- (A Whirligig's rotor turns all the time, faster for a moment after each shot: every piece named Rotor
			-- spins about its own up axis.)
			local rotor = model:FindFirstChild("Rotor") ~= nil
			if rotor then s.rotorA = ((s.rotorA or 0) + dt * (5 + 30 * s.kick)) % (math.pi * 2) end
			if moving or rotor or s.moving or hidden ~= (s.hidden or false) or s.model ~= model then
				s.moving, s.hidden, s.model = moving, hidden, model
				local _, g = gunFx.frame(model)
				if g then
					-- (Once it's still again it goes exactly back to rest.)
					local bend = moving and g * CFrame.new(0, lift + 0.05 * s.kick, 0.4 * s.kick) * CFrame.Angles(0.35 * s.kick + spin - droop, yaw, tip) * g:Inverse() or CFrame.identity
					for _, part in ipairs(model:GetChildren()) do
						local weld = part:FindFirstChildOfClass("Weld")
						if weld then
							weld.C0 = bend * gunFx.base(weld) * (part.Name == "Rotor" and CFrame.Angles(0, s.rotorA, 0) or CFrame.identity)
						end
						if part:IsA("BasePart") then part.LocalTransparencyModifier = hidden and 1 or 0 end
					end
				end
			end
		end
	end
end

-- The Soul Charger's glow at the muzzle while you hold it (level 0 to 1; nil hides it).
function gunFx.charge(level)
	if not level then
		if gunFx.orb then gunFx.orb.Parent = nil end
		gunFx.full = false
		return
	end
	local model = player.Character and player.Character:FindFirstChild("HeldGun")
	if not model then return end
	local part, forward = gunFx.muzzle(model)
	if not part then return end
	gunFx.orb = gunFx.orb or make("Part", { Shape = Enum.PartType.Ball, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = Shared.ATTACKS.charger.color })
	gunFx.orb.Parent = fxFolder
	local size = 0.3 + 1.3 * level + (level >= 1 and math.sin(os.clock() * 20) * 0.15 or 0)
	gunFx.orb.Size = Vector3.one * size
	gunFx.orb.CFrame = CFrame.new(part.Position + forward * (gunFx.reach(part) + size / 2))
	gunFx.orb.Transparency = 0.4 - 0.3 * level
	if level >= 1 and not gunFx.full then
		gunFx.full = true
		playSound("weak", 2.2)
	end
end

-- Special guns ------------------------------------------------------------------------------------------
-- What the server's Special guns do, drawn here: the Crow Caller's flock (the Crows attribute) and its dives,
-- Lich's Lantern (LanternOpen, and Lantern: how many bullets it holds) and the co-op soul burst.
special.lanternRemote = remotes:WaitForChild("Lantern")
special.aimRemote = remotes:WaitForChild("Aim")
special.flocks = {} -- player -> { crows = { crow... } }
special.lastSwoop = 0 -- when one of your crows last swooped at your screen
special.glows = {} -- player -> the glow of their open lantern
special.soak = {} -- enemy bullet ids your lantern swallowed this frame, for the server
special.blocked = {} -- enemy bullet ids your Shield Knight body blocked this frame, for the server
special.lanternOpen, special.lanternHeld = false, false
special.lanternAt, special.lanternReady = 0, 0 -- when yours opened, and when it can open again
special.aimSentAt, special.gulpAt = 0, 0
special.folder = make("Folder", { Name = "SpecialGuns" }, workspace)

-- A crow for the flock or a dive: the Crow Caller's shot look (bulletLook.styles.crow), a little smaller, with its
-- trail and sparkles off until it dives.
function special.newCrow()
	local crow = bulletLook.build(bulletLook.styles.crow, 0.8)
	crow:FindFirstChildOfClass("ParticleEmitter").Enabled = false
	crow.Parent = special.folder
	return crow
end
function special.drawCrow(crow, cf, flap)
	crow.CFrame = cf
	bulletLook.animate(crow, flap, 0)
end
function special.dropCrow(crow)
	bulletLook.movers[crow] = nil
	crow:Destroy()
end

-- Everyone's flock circling over their head.
function special.updateFlocks(now)
	local C = Shared.CROWS
	for p, flock in pairs(special.flocks) do
		if not p.Parent then
			for _, crow in ipairs(flock.crows) do special.dropCrow(crow) end
			special.flocks[p] = nil
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local want = p:GetAttribute("Crows") or 0
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		local flock = special.flocks[p]
		if want > 0 and not flock then
			flock = { crows = {} }
			special.flocks[p] = flock
		end
		if flock then
			if p == player and want > (flock.want or 0) then playSound("caw", 0.9 + math.random() * 0.3) end -- a new crow
			flock.want = want
			local n = root and want or 0
			while #flock.crows < n do table.insert(flock.crows, special.newCrow()) end
			while #flock.crows > n do special.dropCrow(table.remove(flock.crows)) end
			for k, crow in ipairs(flock.crows) do
				local a = now * 2.4 + k * math.pi * 2 / n
				local pos = root.Position + Vector3.new(math.cos(a) * C.orbit, 2.8 + math.sin(now * 3 + k) * 0.3, math.sin(a) * C.orbit)
				special.drawCrow(crow, CFrame.lookAt(pos, pos + Vector3.new(-math.sin(a), 0, math.cos(a))), math.sin(now * 18 + k) * 0.6)
			end
			if want == 0 then special.flocks[p] = nil end
		end
	end
end

-- A puff of crow feathers at pos: they burst out, then drift down, swaying, and fade.
function special.feathers(pos, n)
	local list = {}
	for k = 1, n do
		local part = make("Part", { Size = Vector3.new(0.14, 0.04, 0.55), Color = k % 3 == 0 and Color3.fromRGB(140, 110, 220) or Color3.fromRGB(46, 36, 78), Material = Enum.Material.Neon,
			Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, special.folder)
		table.insert(list, { part = part, vel = Vector3.new((math.random() - 0.5) * 8, 3 + math.random() * 4, (math.random() - 0.5) * 8),
			spin = Vector3.new(math.random() * 8, math.random() * 8, math.random() * 8), cf = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0) })
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - t0
		if t > 1.1 then
			conn:Disconnect()
			for _, f in ipairs(list) do f.part:Destroy() end
			return
		end
		local drag = math.exp(-4 * dt)
		for _, f in ipairs(list) do
			f.vel = Vector3.new(f.vel.X * drag, math.max(f.vel.Y - 14 * dt, -2.5), f.vel.Z * drag)
			f.cf = (f.cf + f.vel * dt) * CFrame.Angles(f.spin.X * dt, f.spin.Y * dt, f.spin.Z * dt)
			f.part.CFrame = f.cf * CFrame.new(math.sin(t * 9 + f.spin.X) * 0.15, 0, 0)
			f.part.Transparency = math.max(0, (t - 0.7) / 0.4)
		end
	end)
end

-- Points a crow from pos toward look (or along +Z when they're the same spot) and flaps it.
function special.flyCrow(crow, pos, look, flap)
	if (look - pos).Magnitude < 0.05 then look = pos + Vector3.zAxis end
	special.drawCrow(crow, CFrame.lookAt(pos, look), flap)
end

-- One of a player's crows dives at an enemy (its model), strikes and is spent: it bursts into feathers. Now and
-- then one of your own (about one dive in four, at most every 5 s) peels off instead and swoops up at your screen,
-- like the pieces of a breaking prop, and is gone in a puff of feathers right in front of you.
function special.crowDive(userId, model, out)
	local p = Players:GetPlayerByUserId(userId)
	local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	local core = model and model:FindFirstChild("Core")
	if not root or not core then return end
	local flock = special.flocks[p]
	local last = flock and flock.crows[#flock.crows]
	local start = last and last.Position or root.Position + Vector3.new(0, 2.8, 0)
	if p == player then playSound("crowdive", 1.35 + math.random() * 0.2) end
	local swoop = p == player and math.random() < 0.25 and os.clock() - special.lastSwoop > 5
	if swoop then special.lastSwoop = os.clock() end
	local crow = special.newCrow()
	crow:FindFirstChildOfClass("Trail").Enabled = true
	crow:FindFirstChildOfClass("ParticleEmitter").Enabled = true
	local target = core.Position
	local side = math.random() < 0.5 and -1 or 1
	local hop = Vector3.new(side * (3 + math.random() * 3), 7 + math.random() * 3, (math.random() - 0.5) * 4)
	local SWOOP = 0.8
	local t0, struck, puffed = os.clock(), false, false
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t < out then
			if core.Parent then target = core.Position end
			special.flyCrow(crow, start:Lerp(target, (t / out) ^ 2), target, math.sin(t * 30) * 0.7)
			return
		end
		if not struck then
			struck = true
			burst(target, Color3.fromRGB(90, 70, 140), 5, 0.3)
			special.feathers(target, 7)
			playSound("ehit", 1.7)
			if not swoop then
				conn:Disconnect()
				special.dropCrow(crow)
				return
			end
			playSound("caw", 1.1)
		end
		-- The swoop: up through the top of a hop and straight at you, speeding up, wings beating hard.
		local k = (t - out) / SWOOP
		if k >= 1 then
			conn:Disconnect()
			special.dropCrow(crow)
			return
		end
		local cam = camera.CFrame
		local goal = cam.Position + cam.LookVector * 2.5 + cam.RightVector * side * 1.8 + cam.UpVector * 0.2
		local e = k ^ 1.3
		local top = target + hop
		local pos = target:Lerp(top, e):Lerp(top:Lerp(goal, e), e)
		special.flyCrow(crow, pos, top:Lerp(goal, math.min(1, e + 0.08)), math.sin(t * 40) * 0.8)
		if k > 0.92 then
			for _, part in ipairs(crow:GetChildren()) do
				if part:IsA("BasePart") then part.LocalTransparencyModifier = (k - 0.92) / 0.08 end
			end
		end
		if k > 0.9 and not puffed then
			puffed = true
			special.feathers(pos, 6)
		end
	end)
end

-- A missed Crow Caller shot: a crow rises from where it landed and flies to its owner's flock (the server adds it
-- to the flock as it arrives, after rise seconds).
function special.crowRise(userId, pos, rise)
	local p = Players:GetPlayerByUserId(userId)
	local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local crow = special.newCrow()
	crow:FindFirstChildOfClass("Trail").Enabled = true
	local start = Vector3.new(pos.X, 1.5, pos.Z)
	special.feathers(start, 3)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		local k = t / rise
		if k >= 1 or not root.Parent then
			conn:Disconnect()
			special.dropCrow(crow)
			return
		end
		local home = root.Position + Vector3.new(0, 2.8, 0)
		local at = start:Lerp(home, k * k * (3 - 2 * k)) + Vector3.new(0, math.sin(k * math.pi) * 4, 0)
		special.flyCrow(crow, at, home + Vector3.new(0, math.sin(k * math.pi) * 2, 0), math.sin(t * 26) * 0.7)
	end)
end

-- Lich's Lantern: open or shut it (the server slows you while it's open). Shutting starts its cooldown.
function special.setLantern(on)
	if special.lanternOpen == on then return end
	special.lanternOpen = on
	special.lanternRemote:FireServer("open", on)
	if on then
		special.lanternAt = os.clock()
		playSound("blank", 2.2)
	else
		special.lanternReady = os.clock() + Shared.LANTERN.cooldown
	end
end
-- Where an open lantern swallows bullets: a circle just in front of you.
function special.lanternSpot(root)
	return root.Position + root.CFrame.LookVector * Shared.LANTERN.ahead
end
-- A swallowed bullet: a green puff (and a gulp, not too often).
function special.gulp(pos)
	burst(pos, Color3.fromRGB(140, 255, 160), 3, 0.3)
	if os.clock() - special.gulpAt > 0.08 then
		special.gulpAt = os.clock()
		playSound("soul", 2.4 + math.random() * 0.4)
	end
end
-- The glow of every open lantern, on the floor where it swallows.
function special.updateGlows()
	local L = Shared.LANTERN
	for _, p in ipairs(Players:GetPlayers()) do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		local on = root and (p == player and special.lanternOpen or p ~= player and p:GetAttribute("LanternOpen"))
		local glow = special.glows[p]
		if on and not glow then
			glow = make("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, L.radius * 2, L.radius * 2), Material = Enum.Material.Neon, Color = Color3.fromRGB(120, 255, 150),
				Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, special.folder)
			special.glows[p] = glow
		elseif not on and glow then
			glow:Destroy()
			special.glows[p] = nil
			glow = nil
		end
		if glow then
			local c = special.lanternSpot(root)
			glow.CFrame = CFrame.new(c.X, 0.3, c.Z) * CFrame.Angles(0, 0, math.rad(90))
			-- (Yours turns red as its time runs out.)
			local k = p == player and math.clamp((os.clock() - special.lanternAt) / L.open, 0, 1) or 0
			glow.Color = Color3.fromRGB(120, 255, 150):Lerp(Color3.fromRGB(255, 90, 70), k)
			glow.Transparency = 0.78 + math.sin(os.clock() * 8) * 0.06
		end
	end
	for p, glow in pairs(special.glows) do
		if not p.Parent then
			glow:Destroy()
			special.glows[p] = nil
		end
	end
end

-- Co-op: two players' bullets met at pos and burst.
function special.clashFx(pos, radius)
	ring(pos, radius, Color3.fromRGB(200, 120, 255), 0.5)
	burst(pos, Color3.fromRGB(225, 170, 255), 14, 0.7)
	clearEnemyBullets(pos, radius)
	-- (The two bullets themselves end here on every screen.)
	local now = workspace:GetServerTimeNow()
	for _, b in ipairs(bullets) do
		if not b.enemy and not b.dead and not b.stuck then
			local x, z = Shared.bulletPos(b.x, b.z, b.vx, b.vz, b.w, now - b.t0)
			if (Vector3.new(x, Y, z) - pos).Magnitude < 3 then removeBullet(b) end
		end
	end
	playSound("blank", 0.9)
	shakeUntil = os.clock() + 0.15
end

-- Revenant Blades: owner reloaded, so every blade they have out comes flying home (Shared.recallBullet).
function special.recallBlades(owner)
	local r = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	if not r then return end
	local now = workspace:GetServerTimeNow()
	local n = 0
	for _, b in ipairs(bullets) do
		if b.owner == owner and b.recall and not b.returning and not b.dead then
			Shared.recallBullet(b, r.Position, now)
			n += 1
		end
	end
	if n > 0 then playSound("wisp", 0.6) end
end

-- Whirligig whirls (Shared.ATTACKS.whirligig): the server's (fx "whirl", by its id), and on the Firing Range your own
-- (range.plant, by a name of their own, with cuts: what they do to the dummies). A whirl is its whirl look
-- (bulletLook.styles.whirligig_whirl, about 2 across: drawn radius times bigger, as wide as its pull), turning on the
-- ground until its time is up, fading at the end.
special.whirls = {} -- id -> { root, pos, born, life, radius, cuts }
function special.drawWhirl(id, pos, radius, life, cuts)
	if typeof(pos) ~= "Vector3" or type(radius) ~= "number" or type(life) ~= "number" then return end
	special.endWhirl(id)
	local root = bulletLook.build(bulletLook.styles.whirligig_whirl, radius)
	root.Parent = fxFolder
	special.whirls[id] = { root = root, pos = Vector3.new(pos.X, 0.3, pos.Z), born = os.clock(), life = life, radius = radius, cuts = cuts }
	playSound("swing", 0.7)
end
function special.endWhirl(id)
	local w = special.whirls[id]
	if not w then return end
	special.whirls[id] = nil
	bulletLook.movers[w.root], bulletLook.strands[w.root] = nil, nil
	w.root:Destroy()
end
-- Every frame: whirls turn and fade, and the Firing Range's cut the dummies in them.
function special.updateWhirls(now)
	for id, w in pairs(special.whirls) do
		local age = now - w.born
		if age >= w.life then
			special.endWhirl(id)
		else
			w.root.CFrame = CFrame.new(w.pos) * CFrame.Angles(0, -(age * 4) % (math.pi * 2), 0)
			local fade = math.clamp((age - (w.life - 0.4)) / 0.4, 0, 1)
			if fade > 0 then
				for _, d in ipairs(w.root:GetDescendants()) do
					if d:IsA("BasePart") then d.LocalTransparencyModifier = fade end
				end
			end
			if w.cuts and now >= w.cuts.next then
				w.cuts.next += w.cuts.every
				if range.on then range.whirlCut(w.pos, w.radius, w.cuts.damage) end
			end
		end
	end
end

-- Changeling (Shared.ATTACKS.changeling): someone swapped places with an enemy (the server moved them both), or you
-- jumped beside a dummy on the Firing Range. A flash at both ends; you can't be hit for a moment after yours.
function special.swapFx(from, to, userId, invuln, model)
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then return end
	local color = Shared.ATTACKS.changeling.color
	for _, at in ipairs({ from, to }) do
		ring(at, 3, color, 0.35)
		burst(Vector3.new(at.X, Y, at.Z), color, 8, 0.4)
	end
	if typeof(model) == "Instance" then flashModel(model, color, 0.3) end
	playSound("roll", 1.6)
	if userId == player.UserId and type(invuln) == "number" and invuln > 0 then hitReadyAt = math.max(hitReadyAt, os.clock() + invuln) end
end

-- Graftvine (Shared.ATTACKS.graft): each player's graft is an ObjectValue "Graft" under them, pointing at the enemy's
-- model (set by the server, see special.graft there); on the Firing Range yours is the dummy you last hit with it
-- (range.graft, this screen's alone). Each is drawn as a wreath round what's grafted (bulletLook.styles.graft_mark)
-- and a vine to it from its grafter: faint, and bright and pulsing when it's yours and you can possess it from where
-- you stand.
special.marks = {} -- grafter -> { model, wreath, foot, beam }
function special.graftOf(p)
	local mark = p:FindFirstChild("Graft")
	local m = mark and mark:IsA("ObjectValue") and mark.Value
	return m and m.Parent and m or nil
end
-- Why you can't possess m through your graft from root (beyond an ordinary reach), as far as this screen can tell
-- what the server judges (special.graftCan, and special.spotFree for the spot you'd be moved onto): nil if you can;
-- else "mine" (it isn't your graft), "weak" (not weak yet), "gap" (in the gap after a body taken that way, GraftReady),
-- "room" (not in your room), "far" (out of reach) or "spot" (where it stands is blocked).
special.spotCheck = OverlapParams.new()
special.spotCheck.FilterType = Enum.RaycastFilterType.Include
special.spotCheck.FilterDescendantsInstances = { dungeon:WaitForChild("Solid") }
function special.graftWhy(m, root)
	if special.graftOf(player) ~= m then return "mine" end
	if not m:FindFirstChild("Weak") then return "weak" end
	if workspace:GetServerTimeNow() < (tonumber(player:GetAttribute("GraftReady")) or 0) then return "gap" end
	local at = m:GetPivot().Position
	local room = Shared.roomAt(root.Position)
	if room == nil or Shared.roomAt(at) ~= room then return "room" end
	if ((at - root.Position) * flat).Magnitude >= Shared.graftReach(player, m:GetAttribute("Radius") or 2) then return "far" end
	-- (The spot, as the server's special.spotFree, for a player 1 across: the room's walls and pillars, anything solid,
	-- and any other enemy that never moves. Props that don't stop bullets are only known to the server.)
	local r = 1
	if not Shared.spotClear(room, at, r) or #workspace:GetPartBoundsInBox(CFrame.new(at.X, 3, at.Z), Vector3.new(r * 2 - 0.2, 4, r * 2 - 0.2), special.spotCheck) > 0 then return "spot" end
	for _, o in ipairs(enemyFolder:GetChildren()) do
		local def = Shared.ENEMIES[o:GetAttribute("Kind") or ""]
		if o ~= m and def and def.speed <= 0 and ((o:GetPivot().Position - at) * flat).Magnitude < (o:GetAttribute("Radius") or 2) + r then return "spot" end
	end
	return nil
end
function special.canGraft(m, root)
	return special.graftWhy(m, root) == nil
end
-- Your graft as a press of POSSESS would find it, for the HUD's gun line and the message when a press takes nothing:
-- "none", "ready" (a press takes it, up close or through the graft), or why not (as special.graftWhy).
function special.graftState(root)
	local m = special.graftOf(player)
	if not m then return "none" end
	if not root then return "far" end
	local why = special.graftWhy(m, root)
	if why == nil or (why ~= "weak" and ((m:GetPivot().Position - root.Position) * flat).Magnitude < Shared.possessRange(player) + (m:GetAttribute("Radius") or 2)) then return "ready" end
	return why
end
-- Whether a press of POSSESS could pay for taking weak enemy m, as the server's G.paySpirit judges it (Shared.spiritPay,
-- from the Spirit and SpiritFree attributes): a kneeling mini boss and a new player's free possessions always can.
function special.canPay(m)
	local def = Shared.ENEMIES[m:GetAttribute("Kind") or ""]
	local kneeling = def ~= nil and def.mini == true and m:FindFirstChild("Weak") ~= nil
	local ok = Shared.spiritPay(player:GetAttribute("Spirit"), player:GetAttribute("SpiritFree"), kneeling)
	return ok
end
-- What to say when a press of POSSESS took nothing (the server's "nopossess"; why: "spirit" when there was a weak enemy
-- but too little spirit, which comes first): next to a mini boss that isn't kneeling yet (its stuck pose looks a little
-- like it), that; holding a Graftvine with a graft, why the graft wasn't taken; else the usual lesson.
function special.noPossessWords(why)
	if why == "spirit" then return "No spirit left: shoot enemies with your gun to fill it" end
	local root = getRoot()
	if root then
		for _, m in ipairs(enemyFolder:GetChildren()) do
			local def = Shared.ENEMIES[m:GetAttribute("Kind") or ""]
			if def and def.mini and not m:FindFirstChild("Weak") and ((m:GetPivot().Position - root.Position) * flat).Magnitude < Shared.possessRange(player) + def.radius + 2 then
				return "Not yet: bring it to its knees first"
			end
		end
	end
	if player:GetAttribute("Gun") == "graft" then
		local words = {
			weak = "Your graft isn't weak yet: keep shooting it",
			gap = "Too soon after a leap: get close to your graft",
			room = "Your graft is in another room",
			far = "Your graft is too far away: get closer",
			spot = "Your graft's spot is blocked: get close to it",
		}
		local said = words[special.graftState(root)]
		if said then return said end
	end
	return "Shoot an enemy until it glows purple, then possess it up close"
end
function special.endMark(p)
	local v = special.marks[p]
	if not v then return end
	special.marks[p] = nil
	bulletLook.movers[v.wreath], bulletLook.strands[v.wreath] = nil, nil
	v.wreath:Destroy()
	v.foot:Destroy()
end
-- Every frame: the marks follow what they're on, and go when it's no longer grafted.
function special.updateGrafts(now)
	local want = {}
	for _, p in ipairs(Players:GetPlayers()) do
		want[p] = special.graftOf(p)
	end
	local g = range.graft
	if range.on and g and g.Parent and g.PrimaryPart and not range.down[g] then want[player] = g end
	for p, v in pairs(special.marks) do
		if want[p] ~= v.model then special.endMark(p) end
	end
	local root = getRoot()
	local color = Shared.ATTACKS.graft.color
	for p, m in pairs(want) do
		local v = special.marks[p]
		if not v then
			-- (Wide enough to show well past the enemy standing on it, from a phone's camera too.)
			local wreath = bulletLook.build(bulletLook.styles.graft_mark, (m:GetAttribute("Radius") or Shared.RANGE.radius) + 1.6)
			wreath.Parent = fxFolder
			local tip = make("Attachment", { Position = Vector3.new(0, 1.2, 0) }, wreath)
			local foot = make("Part", { Name = "VineFoot", Size = Vector3.one * 0.2, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
			local beam = make("Beam", { Attachment0 = make("Attachment", {}, foot), Attachment1 = tip, Color = ColorSequence.new(color, Color3.fromRGB(210, 150, 255)),
				Width0 = 0.9, Width1 = 0.55, FaceCamera = true, Segments = 12, LightEmission = 0.6, LightInfluence = 0 }, foot)
			v = { model = m, wreath = wreath, foot = foot, beam = beam }
			special.marks[p] = v
		end
		local at = m:GetPivot().Position
		v.wreath.CFrame = CFrame.new(at.X, 0.3, at.Z) * CFrame.Angles(0, (now * 0.8) % (math.pi * 2), 0)
		local from = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		v.beam.Enabled = from ~= nil and from:IsA("BasePart")
		if from and from:IsA("BasePart") then v.foot.CFrame = CFrame.new(from.Position) end
		local ready = p == player and not range.on and root ~= nil and special.canGraft(m, root) and special.canPay(m)
		v.beam.Transparency = NumberSequence.new(ready and 0.15 + 0.15 * math.sin(now * 8) or (p == player and 0.5 or 0.75))
		v.beam.CurveSize0, v.beam.CurveSize1 = 1.5 * math.sin(now * 2), -1.5 * math.sin(now * 2 + 1)
	end
end
-- Someone possessed their graft from afar, or leapt into it: a vine whips across, a flash at each end.
function special.leapFx(from, to)
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then return end
	local color = Shared.ATTACKS.graft.color
	ring(from, 3, color, 0.35)
	burst(Vector3.new(to.X, Y, to.Z), color, 8, 0.4)
	local a, b = Vector3.new(from.X, Y, from.Z), Vector3.new(to.X, Y, to.Z)
	if (b - a).Magnitude > 0.5 then
		local vine = make("Part", { Size = Vector3.new(0.3, 0.3, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
			CastShadow = false, Material = Enum.Material.Neon, Color = color, Transparency = 0.2 }, fxFolder)
		TweenService:Create(vine, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1, Size = Vector3.new(0.05, 0.05, vine.Size.Z) }):Play()
		task.delay(0.35, function() vine:Destroy() end)
	end
	playSound("wisp", 0.8)
end

-- Hummingbird (Shared.ATTACKS.hummingbird): it never reloads. The server judges grazes and the trickle and tells this
-- screen the clip (fx "graze"); here the clip follows it, less the shots still on their way (Shared.ammoFollow). A
-- faint ring round you shows how close a bullet must come, and flares on each graze. (On the Firing Range there are
-- no enemy bullets: it trickles back quickly there, on this screen, see special.update.)
special.grazeFlare, special.grazeHintAt = 0, 0
special.trickleAt = nil :: number?
function special.onGraze(gunId, count, heard, n)
	local attack, clip = ammo.check()
	if ammo.gun ~= gunId or not attack.graze or not clip or type(count) ~= "number" or type(heard) ~= "number" then return end
	ammo.count = Shared.ammoFollow(count, heard, ammo.sent, clip)
	if type(n) == "number" and n > 0 then
		special.grazeFlare = os.clock()
		playSound("ding", 2.2)
		gunFx.word("+" .. n, true)
	end
end
-- (Trying to fire it empty, or pressing reload: how it fills. Not too often.)
function special.grazeHint()
	if os.clock() - special.grazeHintAt < 2.5 then return end
	special.grazeHintAt = os.clock()
	hud.showToast("Let bullets fly close to refill!", Shared.ATTACKS.hummingbird.color, 1.8)
end
-- Every frame: the ring round you while you hold one (in your own body, up, in a run or on the Firing Range), and the
-- Firing Range's quick trickle.
function special.updateGraze(now)
	local attack = ammo.gunAttack()
	local g = attack.graze
	local root = getRoot()
	local show = g ~= nil and root ~= nil and (player:GetAttribute("InRun") or range.on) and not player:GetAttribute("Down") and (player:GetAttribute("Body") or "") == ""
	if show and not special.grazeRing then
		local base = make("Part", { Name = "GrazeRing", Size = Vector3.one * 0.2, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
		make("CylinderHandleAdornment", { Name = "Ring", Adornee = base, Height = 0.06, CFrame = CFrame.Angles(math.rad(90), 0, 0), Color3 = attack.color, ZIndex = 0 }, base)
		special.grazeRing = base
	end
	local base = special.grazeRing
	if base then
		local ringPart = base:FindFirstChild("Ring")
		if ringPart and ringPart:IsA("CylinderHandleAdornment") then
			ringPart.Visible = show
			if show and g and root then
				local flare = math.clamp(1 - (now - special.grazeFlare) / 0.35, 0, 1)
				ringPart.Radius, ringPart.InnerRadius = g.radius + 0.1 * flare, g.radius - 0.12 - 0.25 * flare
				ringPart.Transparency = 0.72 - 0.5 * flare
				base.CFrame = CFrame.new(root.Position.X, 0.25, root.Position.Z)
			end
		end
	end
	if range.on and g then
		local _, clip = ammo.check()
		if clip and ammo.count < clip then
			special.trickleAt = special.trickleAt or now + g.rangeTrickle
			if now >= (special.trickleAt or now) then
				ammo.count += 1
				special.trickleAt = now + g.rangeTrickle
			end
		else
			special.trickleAt = nil
		end
	else
		special.trickleAt = nil
	end
end

-- The special guns' bit of the gun line on the HUD.
function special.hudText(gun)
	if gun.crow then
		return "   crows " .. (player:GetAttribute("Crows") or 0) .. "/" .. Shared.CROWS.max
	elseif gun.lantern then
		local n = player:GetAttribute("Lantern") or 0
		local wait = special.lanternReady - os.clock()
		if special.lanternOpen then
			return string.format("   OPEN %.1fs  ·  %d swallowed", math.max(0, Shared.LANTERN.open - (os.clock() - special.lanternAt)), n)
		end
		return wait > 0 and string.format("   cooling %.1fs", wait) or "   ready: hold to open"
	elseif gun.graze then
		return ammo.count <= 0 and "   let bullets fly close to refill!" or "   let bullets fly close"
	elseif gun.graft then
		local state = special.graftState(getRoot())
		if state == "ready" and player:GetAttribute("InRun") == true and not special.canPay(special.graftOf(player)) then return "   graft: no spirit" end
		return state == "none" and "   graft: none" or state == "weak" and "   graft: not weak yet" or state == "ready" and "   graft READY"
			or state == "gap" and "   graft: get close" or "   graft: weak, get closer"
	end
	return ""
end

-- Every frame.
function special.update()
	local now = os.clock()
	special.updateFlocks(now)
	special.updateGlows()
	special.updateWhirls(now)
	special.updateGraze(now)
	special.updateGrafts(now)
	-- The Crow Caller tells the server where you aim, a few times a second, while you have crows.
	if player:GetAttribute("Crows") and now - special.aimSentAt > 0.2 then
		special.aimSentAt = now
		special.aimRemote:FireServer(aimPoint)
	end
	if #special.blocked > 0 then
		special.lanternRemote:FireServer("block", special.blocked)
		special.blocked = {}
	end
	if #special.soak > 0 then
		special.lanternRemote:FireServer("soak", special.soak)
		-- (Counted here at once, so a quick release fires them all; the server's count follows.)
		player:SetAttribute("Lantern", math.min(Shared.LANTERN.max, (player:GetAttribute("Lantern") or 0) + #special.soak))
		special.soak = {}
	end
end

-- A small bar over your head while you reload.
function gunFx.reloadBar(root)
	if not gunFx.bar then
		-- (ResetOnSpawn off: it's made once, in the lobby, and entering a run respawns you.)
		gunFx.bar = make("BillboardGui", { Name = "ReloadBar", Size = UDim2.new(4, 0, 0.45, 0), StudsOffset = Vector3.new(0, 4.4, 0), AlwaysOnTop = true, LightInfluence = 0, Enabled = false, ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
		local back = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = DARK, BackgroundTransparency = 0.2, BorderSizePixel = 0 }, gunFx.bar)
		round(back, 6)
		gunFx.barFill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, back)
		round(gunFx.barFill, 6)
		-- The Heartbeat Revolver's beat: press R while the bar is inside it.
		local m = Shared.RAD.mark
		gunFx.barMark = make("Frame", { Position = UDim2.new(m[1], 0, -0.25, 0), Size = UDim2.new(m[2] - m[1], 0, 1.5, 0), BackgroundColor3 = Color3.fromRGB(255, 110, 200), BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 2 }, back)
		make("UIStroke", { Color = Color3.fromRGB(90, 240, 230), Thickness = 2 }, gunFx.barMark)
	end
	local on = root ~= nil and ammo.reloadEnd ~= nil
	gunFx.bar.Enabled = on
	if on then
		gunFx.bar.Adornee = root
		gunFx.barFill.Size = UDim2.new(math.clamp(1 - (ammo.reloadEnd - os.clock()) / ammo.reloadLen, 0, 1), 0, 1, 0)
		gunFx.barMark.Visible = ammo.gunAttack().active == true
		gunFx.barMark.BackgroundColor3 = ammo.markHit == false and Color3.fromRGB(110, 110, 120) or Color3.fromRGB(255, 110, 200)
	end
end

-- A word that pops up over your head and floats away (the Heartbeat Revolver's BEAT / PULSE / ALIVE!, or FLATLINE).
function gunFx.word(words, good)
	local root = getRoot()
	if not root then return end
	local board = make("BillboardGui", { Size = UDim2.new(6, 0, 1.6, 0), StudsOffset = Vector3.new(0, 5.6, 0), AlwaysOnTop = true, LightInfluence = 0, Adornee = root }, player:WaitForChild("PlayerGui"))
	local label = text(board, { Size = UDim2.new(1, 0, 1, 0), Text = words .. (good and "!" or ""), Font = Enum.Font.GothamBlack, TextScaled = true,
		TextColor3 = good and Color3.fromRGB(255, 120, 210) or Color3.fromRGB(150, 150, 160), TextStrokeColor3 = good and Color3.fromRGB(40, 220, 220) or Color3.new(0, 0, 0), TextStrokeTransparency = 0 })
	local scale = make("UIScale", { Scale = 1.6 }, label)
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(board, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 7.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.95, function() board:Destroy() end)
end

-- Q, LB or the WARD button.
local function useWard()
	hud.glow.ward = false -- (pressed: the ward tip's glow is done)
	if (player:GetAttribute("Blanks") or 0) > 0 then BlankRemote:FireServer() end
end
-- E, Y or the POSSESS / LEAVE button. It says what the screen showed at the press, so a LEAVE that reaches the server
-- after the body already broke doesn't become a possession (the server ignores a word that no longer fits).
local function pressPossess()
	PossessRemote:FireServer((player:GetAttribute("Body") or "") ~= "" and "leave" or "possess")
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		shooting = true
		-- (A click works for the Heartbeat Revolver's mark too, but only once the bar nears the beat: before that it's
		-- a shot still being clicked as the clip ran dry, and would throw away the reload's one try.)
		if ammo.reloadEnd and ammo.gunAttack().active and 1 - (ammo.reloadEnd - os.clock()) / ammo.reloadLen >= Shared.RAD.mark[1] - 0.12 then ammo.reload() end
	elseif input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonR1 then
		ammo.reload()
	elseif input.KeyCode == Enum.KeyCode.Space then
		startRoll()
	elseif input.KeyCode == Enum.KeyCode.Q then
		useWard()
	elseif input.KeyCode == Enum.KeyCode.E then
		pressPossess()
	-- Controller buttons (see Controllers below).
	elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
		shooting = true
	elseif input.KeyCode == Enum.KeyCode.ButtonL2 then
		startRoll()
	elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
		useWard()
	elseif input.KeyCode == Enum.KeyCode.ButtonY then
		pressPossess()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then shooting = false end
end)

-- Controllers (Xbox, PlayStation, or a pad on a PC) ----------------------------------------------------
-- Left stick moves (Roblox's own). Right stick aims and shoots, with the phones' aim assist (RT shoots too); LT rolls,
-- LB blanks, Y possesses. X is Roblox's own button for prompts (chests, tables, the mirror), and the D-pad
-- watches runs from the lobby (in a run, D-pad up opens the big map, see Finding your way). Hints switch to these names while a controller is the last thing used.
local pad = { active = false, aim = Vector3.new(0, 0, -1) }
function pad.refreshMode()
	pad.active = UserInputService:GetLastInputType().Name:sub(1, 7) == "Gamepad"
end
pad.refreshMode()
UserInputService.LastInputTypeChanged:Connect(pad.refreshMode)
-- A control's name for hints: pad.key("Y", "E") is "Y" with a controller and "E" otherwise.
function pad.key(padName, keyName)
	return pad.active and padName or keyName
end
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		-- Screen up is north (-Z), because the camera looks down from the south.
		pad.stick = Vector3.new(input.Position.X, 0, -input.Position.Y)
	end
end)

-- Every frame -------------------------------------------------------------------------------------
local camFocus
-- Phone controls ------------------------------------------------------------------------------------
-- Left thumb: Roblox's own movement stick. Right thumb: press anywhere on the right side and drag to aim;
-- you fire while holding, with a little aim assist. Roll, possess, ward and reload buttons sit by the right thumb
-- (the column kept short enough for a landscape phone, and the map moved left of it, see nav.update).
-- (Test switch: the workspace attribute EnterTestTouch shows these on a PC and lets the mouse drag the stick.)
local touch = { active = false, onTable = nil :: any } -- (onTable: see Table flips)
touch.ui = make("Frame", { Name = "Touch", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false, ZIndex = 2 }, gui)
touch.zone = make("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0), Size = UDim2.new(0.5, 0, 0.7, 0), BackgroundTransparency = 1, Active = true, ZIndex = 2 }, touch.ui)
-- The stick: a ring that jumps to where your thumb lands, and a knob that follows it.
touch.home = UDim2.new(1, -230, 1, -190)
touch.ring = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 150, 0, 150), Position = touch.home, BackgroundColor3 = WHITE, BackgroundTransparency = 0.88, ZIndex = 3 }, touch.ui)
round(touch.ring, 75)
make("UIStroke", { Color = WHITE, Transparency = 0.5, Thickness = 2 }, touch.ring)
touch.knob = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 64, 0, 64), Position = UDim2.new(0.5, 0, 0.5, 0), BackgroundColor3 = GOLD, BackgroundTransparency = 0.3, ZIndex = 4 }, touch.ring)
round(touch.knob, 32)
touch.label = text(touch.ring, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.new(0, 170, 0, 18), Text = "DRAG TO AIM + SHOOT", TextColor3 = Color3.fromRGB(220, 215, 235), TextStrokeTransparency = 0.4, ZIndex = 3 })

function touch.button(name, label, size, pos, color)
	local b = make("TextButton", {
		Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.new(0, size, 0, size), BackgroundColor3 = color, BackgroundTransparency = 0.2,
		Text = label, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, AutoButtonColor = true, ZIndex = 5,
	}, touch.ui)
	round(b, size / 2)
	make("UIStroke", { Color = WHITE, Transparency = 0.4, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	make("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 9) }, b)
	return b
end
touch.roll = touch.button("Roll", "ROLL", 96, UDim2.new(1, -72, 1, -72), Color3.fromRGB(60, 120, 200))
touch.possess = touch.button("Possess", "POSSESS", 78, UDim2.new(1, -72, 1, -186), Color3.fromRGB(130, 70, 200))
touch.blank = touch.button("Blank", "WARD", 66, UDim2.new(1, -72, 1, -280), Color3.fromRGB(70, 110, 150))
-- (Reload, left of the GUN button: early reloads, Revenant Blades' recall and the Heartbeat Revolver's beat. Shown for
-- guns with a clip.)
touch.reload = touch.button("Reload", "RELOAD", 66, UDim2.new(1, -258, 1, -50), Color3.fromRGB(170, 120, 40))
touch.roll.Activated:Connect(startRoll)
touch.reload.Activated:Connect(function()
	ammo.reload()
end)
touch.possess.Activated:Connect(pressPossess)
touch.blank.Activated:Connect(useWard)

local function isStickInput(input)
	return input.UserInputType == Enum.UserInputType.Touch
		or (testSwitch("EnterTestTouch") == true and input.UserInputType == Enum.UserInputType.MouseButton1)
end
touch.zone.InputBegan:Connect(function(input)
	if not isStickInput(input) then return end
	-- (A tap on the glowing table, not a shot: see Table flips. Asked even while another thumb aims, so a second touch
	-- can still flip one, but then it never takes the aim: inZone is false.)
	local free = touch.input == nil
	if touch.onTable and touch.onTable(input, free) then return end
	if not free then return end
	touch.input = input
	touch.origin = Vector2.new(input.Position.X, input.Position.Y)
	touch.pos = touch.origin
end)
UserInputService.InputChanged:Connect(function(input)
	if not touch.input then return end
	if input == touch.input or (touch.input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
		touch.pos = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if touch.input and (input == touch.input or input.UserInputType == touch.input.UserInputType and input.UserInputType == Enum.UserInputType.MouseButton1) then
		touch.input = nil
	end
end)

-- Moves the stick to match your thumb, and works out which way you're aiming (nil if you just pressed).
function touch.update()
	if touch.input then
		local inset = GuiService:GetGuiInset()
		local o = touch.origin + inset
		touch.ring.Position = UDim2.fromOffset(o.X, o.Y)
		local d = touch.pos - touch.origin
		local knob = d.Magnitude > 60 and d.Unit * 60 or d
		touch.knob.Position = UDim2.new(0.5, knob.X, 0.5, knob.Y)
		touch.label.Visible = false
		-- Screen up is north (-Z) and screen right is east (+X), because the camera looks straight down.
		touch.aimDir = d.Magnitude > 12 and Vector3.new(d.X, 0, d.Y).Unit or nil
	else
		touch.ring.Position = touch.home
		touch.knob.Position = UDim2.new(0.5, 0, 0.5, 0)
		touch.label.Visible = true
		touch.aimDir = nil
	end
end

-- Phones can't aim precisely: snap to the nearest enemy within about 20 degrees of where you point
-- (or simply the nearest one if you're holding without dragging). Not to a weakened (purple) one, which you'd
-- rather possess than kill, nor one behind a wall; and not at all with Aim assist off in the settings.
function touch.assist(root, dir)
	if not prefs.assist then return dir end
	local best, bestScore
	for _, m in ipairs(enemyFolder:GetChildren()) do
		local to = (m:GetPivot().Position - root.Position) * flat
		local dist = to.Magnitude
		if dist > 1 and dist < 50 and not m:FindFirstChild("Weak") and not workspace:Raycast(root.Position, to, rayParams) then
			local score
			if dir then
				local angle = math.deg(math.acos(math.clamp(to.Unit:Dot(dir), -1, 1)))
				if angle < 20 then score = angle + dist * 0.1 end
			else
				score = dist
			end
			if score and (not bestScore or score < bestScore) then best, bestScore = to.Unit, score end
		end
	end
	return best or dir
end

-- Shows the phone controls on touch screens (or, on a touch laptop, after you last touched the screen).
function touch.refreshMode()
	local on = testSwitch("EnterTestTouch") == true
		or (UserInputService.TouchEnabled and (not UserInputService.KeyboardEnabled or UserInputService:GetLastInputType() == Enum.UserInputType.Touch))
	if on == touch.active then return end
	touch.active = on
	touch.ui.Visible = on
	hud.hint.Visible = not on
	hud.cross.Visible = not on
	-- On phones the body panel sits a little lower and narrower, between the two thumbs.
	hud.body.Position = on and UDim2.new(0.5, 0, 1, -12) or UDim2.new(0.5, 0, 1, -48)
	hud.body.Size = UDim2.new(0, on and 290 or 340, 0, 70)
	hud.bodyHint.Text = on and "LEAVE to get out early" or "[E] leave the body early"
end
touch.refreshMode()
UserInputService.LastInputTypeChanged:Connect(touch.refreshMode)
workspace:GetAttributeChangedSignal("EnterTestTouch"):Connect(touch.refreshMode)

-- Upgrade cards ------------------------------------------------------------------------------------
-- After each fight room the server deals you three cards (Shared.CARDS) and you keep one for the run: click or
-- tap it, press 1-3, or pick with the D-pad and A on a controller. The doors open once everyone has picked;
-- after Shared.CARD_TIME the server picks a random one for anyone still choosing.
cards.COLORS = { common = Color3.fromRGB(205, 200, 220), rare = Color3.fromRGB(110, 180, 255), legendary = GOLD }
cards.ui = make("Frame", { Name = "Cards", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = DARK, BackgroundTransparency = 0.3, Visible = false, Active = true, ZIndex = 20 }, gui)
cards.box = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0, 780, 0, 450), BackgroundTransparency = 1, ZIndex = 20 }, cards.ui)
cards.scale = make("UIScale", {}, cards.box)
cards.title = text(cards.box, { Size = UDim2.new(1, 0, 0, 44), Text = "CHOOSE AN UPGRADE", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextStrokeTransparency = 0.2, ZIndex = 21 })
cards.sub = text(cards.box, { Position = UDim2.new(0, 0, 0, 48), Size = UDim2.new(1, 0, 0, 22), Text = "", ZIndex = 21 })
cards.row = make("Frame", { Position = UDim2.new(0, 0, 0, 86), Size = UDim2.new(1, 0, 0, 300), BackgroundTransparency = 1, ZIndex = 20 }, cards.box)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 24), SortOrder = Enum.SortOrder.LayoutOrder }, cards.row)
cards.timer = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 400), Size = UDim2.new(0, 500, 0, 8), BackgroundColor3 = Color3.fromRGB(60, 50, 75), BorderSizePixel = 0, ZIndex = 21 }, cards.box)
round(cards.timer, 4)
cards.timerFill = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = GOLD, BorderSizePixel = 0, ZIndex = 22 }, cards.timer)
round(cards.timerFill, 4)
cards.help = text(cards.box, { Position = UDim2.new(0, 0, 0, 418), Size = UDim2.new(1, 0, 0, 20), Text = "", TextColor3 = Color3.fromRGB(170, 160, 190), ZIndex = 21 })
cards.slots = {}
for i = 1, 3 do
	local b = make("TextButton", { LayoutOrder = i, Size = UDim2.new(0, 230, 0, 290), BackgroundColor3 = PANEL, AutoButtonColor = false, Text = "", ZIndex = 21 }, cards.row)
	round(b, 14)
	local slot = { button = b }
	slot.stroke = make("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	slot.scale = make("UIScale", {}, b)
	slot.rarity = text(b, { Position = UDim2.new(0, 10, 0, 12), Size = UDim2.new(1, -20, 0, 18), ZIndex = 22 })
	slot.icon = text(b, { Position = UDim2.new(0, 0, 0, 38), Size = UDim2.new(1, 0, 0, 78), Font = Enum.Font.GothamBlack, ZIndex = 22 })
	slot.name = text(b, { Position = UDim2.new(0, 10, 0, 126), Size = UDim2.new(1, -20, 0, 30), Font = Enum.Font.GothamBlack, ZIndex = 22 })
	slot.desc = text(b, { Position = UDim2.new(0, 14, 0, 166), Size = UDim2.new(1, -28, 0, 80), TextScaled = false, TextSize = 18, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Color3.fromRGB(225, 220, 238), ZIndex = 22 })
	slot.key = text(b, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(0, 140, 0, 20), TextColor3 = Color3.fromRGB(170, 160, 190), ZIndex = 22 })
	b.Activated:Connect(function() cards.pick(i) end)
	b.MouseEnter:Connect(function()
		cards.choice = i
		cards.refresh()
	end)
	cards.slots[i] = slot
end

-- Draws the three cards: the one you're pointing at (or took) stands out.
function cards.refresh()
	for i, slot in ipairs(cards.slots) do
		local card = Shared.CARD_BY_ID[cards.hand[i] or ""]
		slot.button.Visible = card ~= nil
		if card then
			local color = card.risky and RED or cards.COLORS[card.rarity]
			local lit = cards.picked == i or (not cards.picked and cards.choice == i and not touch.active)
			slot.stroke.Color = color
			slot.stroke.Thickness = lit and 5 or 2
			slot.scale.Scale = lit and 1.06 or 1
			slot.button.BackgroundTransparency = cards.picked and cards.picked ~= i and 0.75 or 0.05
			slot.rarity.Text = card.risky and "RISKY" or string.upper(card.rarity)
			slot.rarity.TextColor3 = color
			slot.icon.Text = card.icon
			slot.name.Text = card.name
			slot.name.TextColor3 = color
			slot.desc.Text = card.text
			slot.key.Text = cards.picked and (cards.picked == i and "TAKEN" or "") or touch.active and "TAP" or pad.active and (cards.choice == i and "A: TAKE" or "") or ("[" .. i .. "]")
		end
	end
	cards.help.Text = cards.picked and "" or touch.active and "Tap a card to take it" or pad.active and "D-pad ◀ ▶ to choose  ·  A to take" or "Click a card, or press 1, 2 or 3"
end

-- A new hand from the server (seconds to choose; lucky after an unscathed room).
function cards.show(hand, seconds, lucky)
	cards.hand, cards.picked, cards.open, cards.shownAt = hand, nil, true, os.clock()
	cards.choice = pad.active and 2 or nil
	cards.deadline, cards.seconds = os.clock() + seconds, seconds
	cards.sub.Text = lucky == "shrine" and "★ The shrine answers: rare cards" or lucky and "◆ No hits: better cards!" or "It lasts for the rest of this run"
	cards.sub.TextColor3 = lucky and GOLD or Color3.fromRGB(200, 190, 220)
	local view = camera.ViewportSize
	cards.scale.Scale = math.min(1, view.X / 820, view.Y / 480)
	cards.ui.Visible = true
	cards.refresh()
	playSound("pickup", 0.9)
end

function cards.pick(i)
	if not cards.open or cards.picked or not cards.hand[i] then return end
	-- (Not in the first half second on a touch screen: a thumb still shooting could take a card by accident.)
	if touch.active and os.clock() - (cards.shownAt or 0) < 0.5 then return end
	cards.picked = i
	CardRemote:FireServer(i)
	cards.sub.Text = #Players:GetPlayers() > 1 and "Waiting for your team to choose..." or ""
	cards.refresh()
	playSound("pickup", 1.4)
end

function cards.close()
	cards.open = false
	cards.ui.Visible = false
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not cards.open or cards.picked then return end
	if processed and input.UserInputType == Enum.UserInputType.Keyboard then return end -- (typing in the chat)
	local k = input.KeyCode
	local number = (k == Enum.KeyCode.One or k == Enum.KeyCode.KeypadOne) and 1 or (k == Enum.KeyCode.Two or k == Enum.KeyCode.KeypadTwo) and 2
		or (k == Enum.KeyCode.Three or k == Enum.KeyCode.KeypadThree) and 3 or nil
	if number then
		cards.pick(number)
	elseif k == Enum.KeyCode.DPadLeft or k == Enum.KeyCode.DPadRight then
		cards.choice = math.clamp((cards.choice or 2) + (k == Enum.KeyCode.DPadRight and 1 or -1), 1, #cards.hand)
		cards.refresh()
	elseif k == Enum.KeyCode.ButtonA and cards.choice then
		cards.pick(cards.choice)
	end
end)

-- Things to read ----------------------------------------------------------------------------------------------
-- A small card with the words of something you stopped to read (Shared.LORE: the server sends its id and page, on
-- your screen only). It never pauses anything or takes the controls: keep walking and it closes once you're 8 studs
-- from where you read it. It also closes by itself after a while (but never while you stand still to read it), if a
-- fight starts, if you're hurt or down, or when the run ends; and by its X (click or tap), Esc, or B on a controller.
-- A card with more pages says so on a line of its own. Kept small and high on the screen (its top 12% down, above
-- the prompt over you), clear of the hearts and of a phone's buttons, three lines at most, and scaled down to fit a
-- landscape phone. While it's up, toasts show just above it.
hud.read = { token = 0, open = false }
hud.read.frame = make("Frame", { Name = "ReadCard", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.12, 0), Size = UDim2.new(0.62, 0, 0, 112),
	BackgroundColor3 = PANEL, BackgroundTransparency = 0.08, Visible = false, ZIndex = 8 }, gui)
make("UISizeConstraint", { MaxSize = Vector2.new(540, 130) }, hud.read.frame)
round(hud.read.frame, 12)
make("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 0.45 }, hud.read.frame)
hud.read.scale = make("UIScale", {}, hud.read.frame)
hud.read.title = text(hud.read.frame, { Position = UDim2.new(0, 14, 0, 8), Size = UDim2.new(1, -86, 0, 22), Text = "", Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, ZIndex = 9 })
hud.read.body = text(hud.read.frame, { Position = UDim2.new(0, 14, 0, 36), Size = UDim2.new(1, -28, 0, 68), Text = "", Font = Enum.Font.Gotham, TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Color3.fromRGB(240, 234, 222), ZIndex = 9 })
hud.read.limit = hud.read.body:FindFirstChildOfClass("UITextSizeConstraint") or make("UITextSizeConstraint", {}, hud.read.body) -- (a phone's comes with it)
hud.read.limit.MinTextSize, hud.read.limit.MaxTextSize = 12, 18
hud.read.more = text(hud.read.frame, { Position = UDim2.new(0, 14, 0, 106), Size = UDim2.new(1, -28, 0, 16), Text = "Read again for the next page", Font = Enum.Font.GothamBold,
	TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(190, 180, 205), Visible = false, ZIndex = 9 })
-- (Its label in plain letters: the font has no cross. On a phone a square big enough to tap, 44 or more pixels tall
-- once scaled, with the words kept clear of it.)
hud.read.close = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.new(0, 66, 0, 26), BackgroundColor3 = DARK, BackgroundTransparency = 0.3,
	Text = "X", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = WHITE, ZIndex = 10 }, hud.read.frame)
round(hud.read.close, 8)

-- Where the card goes, for one with the page line or not: 12% down; across, as wide as before (62% of the screen, up
-- to 540, before scaling), moved right to clear the hearts, and on a phone narrowed to stay left of its buttons.
function hud.readPlace(paged)
	local view = camera.ViewportSize
	local s = math.min(1, view.Y / 430)
	local layout = hud.heartRow:FindFirstChildOfClass("UIListLayout")
	local left = hud.heartRow.AbsolutePosition.X + (layout and layout.AbsoluteContentSize.X or 0) + 10
	local right = touch.active and touch.blank.AbsolutePosition.X - 10 or view.X - 16
	local width = math.max(200, math.min(math.min(540, view.X * 0.62) * s, right - left))
	local x = math.clamp(view.X / 2, left + width / 2, math.max(left + width / 2, right - width / 2))
	hud.read.scale.Scale = s
	hud.read.frame.Size = UDim2.fromOffset(width / s, paged and 128 or 112)
	hud.read.frame.Position = UDim2.new(0, x, 0.12, 0)
	local phone = touch.active
	hud.read.close.Size = phone and UDim2.fromOffset(56, 52) or UDim2.fromOffset(66, 26)
	hud.read.close.TextSize = phone and 22 or 14
	hud.read.body.Size = UDim2.new(1, phone and -84 or -28, 0, 68)
	hud.read.more.Visible = paged
end
function hud.readClose()
	hud.read.token += 1
	hud.read.open = false
	hud.read.frame.Visible = false
	hud.toast.Position = UDim2.new(0.5, 0, 0.17, 0)
end
function hud.readCard(id, n)
	local piece = Shared.LORE_BY_ID[id]
	local title, words = Shared.loreText(piece, n)
	if not title or player:GetAttribute("InRun") ~= true then return end
	hud.read.token += 1
	local token = hud.read.token
	hud.read.open = true
	hud.read.title.Text = title
	hud.read.body.Text = words
	hud.read.close.Text = touch.active and "X" or pad.active and "B  X" or "Esc  X"
	-- (Reading again after the last page starts over at the first: see the server's Secrets.)
	hud.read.more.Text = (piece.pages and n >= #piece.pages) and "Read again to start from page 1" or "Read again for the next page"
	hud.readPlace(piece.pages ~= nil and #piece.pages > 1)
	hud.toast.Position = UDim2.new(0.5, 0, 0.12, -20) -- (just above the card, while it's up)
	hud.read.frame.Visible = true
	playSound("pickup", 1.6)
	local root = getRoot()
	local from = root and root.Position
	local last = from
	local closeAt = os.clock() + hud.readTime(6, words)
	task.spawn(function()
		while token == hud.read.token do
			local dt = task.wait(0.1)
			if token ~= hud.read.token then return end
			local r = getRoot()
			-- (Standing still to read: its time doesn't run.)
			if r and last and ((r.Position - last) * flat).Magnitude < 0.05 then closeAt += dt end
			last = r and r.Position
			if os.clock() > closeAt or player:GetAttribute("InRun") ~= true or player:GetAttribute("Down") or player:GetAttribute("Flawless") ~= nil
				or not r or not from or ((r.Position - from) * flat).Magnitude > 8 then
				hud.readClose()
			end
		end
	end)
end
hud.read.close.Activated:Connect(hud.readClose)
UserInputService.InputBegan:Connect(function(input)
	if hud.read.open and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then hud.readClose() end
end)

-- The Heartwood beaten: its canopy bursts into blossom and the souls it held rise out of it, on every screen.
function hud.gardenFreed()
	local crown = Shared.floorRoom(5, "crypt")
	if not crown then return end
	local at = Vector3.new(crown.x, 8, crown.z - 14)
	ring(at, 22, Color3.fromRGB(255, 205, 225), 1.2)
	for k = 0, perf.n(24, 0.5, 0.25) - 1 do
		task.delay(k * 0.08, function()
			burst(at + Vector3.new(math.random(-10, 10), math.random(0, 4), math.random(-8, 8)), k % 2 == 0 and Color3.fromRGB(255, 205, 225) or WHITE, 3, 0.5)
			local soul = make("Part", { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, CFrame = CFrame.new(at + Vector3.new(math.random(-9, 9), 0, math.random(-7, 7))), Material = Enum.Material.Neon,
				Color = Color3.fromRGB(205, 150, 255), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, fxFolder)
			TweenService:Create(soul, TweenInfo.new(2.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = soul.CFrame + Vector3.new(0, 40, 0), Transparency = 1 }):Play()
			task.delay(2.5, function() soul:Destroy() end)
		end)
	end
end

-- Dev mode ------------------------------------------------------------------------------------------
-- Only for the game's owner (and Studio tests; the server sets the Dev attribute): a DEV button that opens a
-- panel to pick any gun (yours now in a run, and at the start of every run after) and to turn damage off.
local dev = { open = false, remote = remotes:WaitForChild("Dev") }
dev.button = make("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -44), Size = UDim2.new(0, 76, 0, 32), BackgroundColor3 = Color3.fromRGB(170, 60, 60), Text = "DEV", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, Visible = false, ZIndex = 30 }, gui)
round(dev.button, 8)
dev.panel = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -84), Size = UDim2.new(0, 340, 0, 330), BackgroundColor3 = PANEL, BackgroundTransparency = 0.05, Visible = false, Active = true, ZIndex = 30 }, gui)
round(dev.panel, 12)
make("UIStroke", { Color = Color3.fromRGB(170, 60, 60), Thickness = 2 }, dev.panel)
text(dev.panel, { Position = UDim2.new(0, 12, 0, 8), Size = UDim2.new(1, -24, 0, 24), Text = "DEV MODE", Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 140, 140), ZIndex = 31 })
text(dev.panel, { Position = UDim2.new(0, 12, 0, 34), Size = UDim2.new(1, -24, 0, 16), Text = "Pick a gun: yours now, and at the start of every run", TextColor3 = Color3.fromRGB(190, 180, 205), ZIndex = 31 })
dev.guns = {}
do
	local ids = {}
	for id, a in pairs(Shared.ATTACKS) do
		if a.gun and not a.form then table.insert(ids, id) end
	end
	table.sort(ids, function(a, b) return a == "pistol" or (b ~= "pistol" and Shared.ATTACKS[a].name < Shared.ATTACKS[b].name) end)
	for i, id in ipairs(ids) do
		local attack = Shared.ATTACKS[id]
		local b = make("TextButton", {
			Position = UDim2.new(0, 12 + ((i - 1) % 3) * 162, 0, 58 + math.floor((i - 1) / 3) * 44), Size = UDim2.new(0, 154, 0, 38),
			BackgroundColor3 = Color3.fromRGB(50, 42, 66), Text = attack.name, Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = attack.color, ZIndex = 31,
		}, dev.panel)
		round(b, 8)
		make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, b)
		dev.guns[id] = make("UIStroke", { Color = WHITE, Thickness = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		b.Activated:Connect(function() dev.remote:FireServer("gun", id) end)
	end
	-- (Three columns, as tall as the list needs, with the run shortcuts and the god toggle underneath.)
	dev.panel.Size = UDim2.new(0, 498, 0, 58 + math.ceil(#ids / 3) * 44 + 292)
end
-- Run shortcuts for testing the tower: up to any floor's landing (in a run), everyone to this floor's boss, and every
-- enemy here dead (the boss too).
for f = 2, #Shared.FLOORS do
	local n = #Shared.FLOORS - 1
	local b = make("TextButton", { Position = UDim2.new((f - 2) / n, f == 2 and 12 or 4, 1, -142), Size = UDim2.new(1 / n, f == 2 and -16 or -8, 0, 38), BackgroundColor3 = Color3.fromRGB(60, 70, 110),
		Text = "FLOOR " .. f, Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, dev.panel)
	round(b, 8)
	make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, b)
	b.Activated:Connect(function()
		if player:GetAttribute("InRun") then
			dev.remote:FireServer("floor", f)
		else
			hud.showToast("Start a run first, then jump to a floor", GHOST, 2)
		end
	end)
end
for i, action in ipairs({ { "boss", "GO TO BOSS" }, { "killall", "KILL ALL" } }) do
	local b = make("TextButton", { Position = UDim2.new((i - 1) * 0.5, i == 1 and 12 or 4, 1, -94), Size = UDim2.new(0.5, -16, 0, 38), BackgroundColor3 = Color3.fromRGB(90, 50, 60), Text = action[2], Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, dev.panel)
	round(b, 8)
	make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, b)
	b.Activated:Connect(function() dev.remote:FireServer(action[1]) end)
end
dev.god = make("TextButton", { Position = UDim2.new(0, 12, 1, -50), Size = UDim2.new(1, -24, 0, 38), BackgroundColor3 = Color3.fromRGB(50, 42, 66), Text = "", Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, dev.panel)
round(dev.god, 8)
dev.god.Activated:Connect(function() dev.remote:FireServer("god", not player:GetAttribute("DevGod")) end)
dev.button.Activated:Connect(function() dev.open = not dev.open end)
dev.scale = make("UIScale", {}, dev.panel) -- (shrinks the panel to fit a short screen; see dev.update)
-- Store cosmetics to try anywhere, a run too (this session only; the STYLE panel is what's saved): step through the
-- trails and possession effects, switch VIP, and play your possession effect just in front of you.
dev.style = {}
function dev.cycle(list, current)
	local ids = { "none" }
	for _, c in ipairs(list) do table.insert(ids, c.id) end
	return ids[(table.find(ids, current or "none") or 1) % #ids + 1]
end
for i, item in ipairs({
	{ "trail", function() dev.remote:FireServer("trail", dev.cycle(Shared.TRAILS, player:GetAttribute("Trail"))) end },
	{ "possess", function() dev.remote:FireServer("possess", dev.cycle(Shared.POSSESS_FX, player:GetAttribute("PossessFx"))) end },
	{ "skin", function() dev.remote:FireServer("skin", dev.cycle(Shared.GUN_SKINS, player:GetAttribute("GunSkin"))) end },
	{ "play", function()
		local root = getRoot()
		if not root then return end
		local pos = root.Position + root.CFrame.LookVector * 6
		ring(pos, 8, PURPLE, 0.5)
		playSound("possess")
		cosmetic.possess(player:GetAttribute("PossessFx"), pos)
	end },
	{ "vip", function() dev.remote:FireServer("vip", not player:GetAttribute("VIP")) end },
}) do
	local left = (i - 1) % 2 == 0
	local b = make("TextButton", { Position = UDim2.new(left and 0 or 0.5, left and 12 or 4, 1, -286 + 48 * math.floor((i - 1) / 2)), Size = UDim2.new(0.5, -16, 0, 38), BackgroundColor3 = Color3.fromRGB(120, 85, 30), Text = "", Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, dev.panel)
	round(b, 8)
	make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, b)
	b.Activated:Connect(item[2])
	dev.style[item[1]] = b
end
-- A frame-rate and bullet-count readout, for testing on a real phone (off until its button here is pressed, and only
-- for this session): a small plate at the top in the middle, between Roblox's own buttons and above the boss bar. Frames
-- are counted every frame; the words are written twice a second (frames a second over the last second, the lowest
-- of those in the last 10 seconds, live enemy and player bullets, live enemies), so it costs next to nothing.
dev.stats = { on = false, frames = 0, time = 0, lastFrames = 0, lastTime = 0, lows = {} :: { number } }
dev.stats.button = make("TextButton", { Position = UDim2.new(0.5, 4, 1, -190), Size = UDim2.new(0.5, -16, 0, 38), BackgroundColor3 = Color3.fromRGB(50, 42, 66), Text = "", Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, dev.panel)
round(dev.stats.button, 8)
make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, dev.stats.button)
dev.stats.plate = text(gui, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.new(0, 330, 0, 38), BackgroundColor3 = DARK, BackgroundTransparency = 0.35,
	TextScaled = false, TextSize = 13, Font = Enum.Font.RobotoMono, Text = "", Visible = false, ZIndex = 30 })
round(dev.stats.plate, 6)
dev.stats.button.Activated:Connect(function()
	local s = dev.stats
	s.on = not s.on
	s.frames, s.time, s.lastFrames, s.lastTime = 0, 0, 0, 0
	table.clear(s.lows)
	s.plate.Text = "..."
end)
-- Every frame while it's on (dt: this frame's length).
function dev.stats.update(dt)
	local s = dev.stats
	s.frames += 1
	s.time += dt
	if s.time < 0.5 then return end
	-- (Each half second: the frame rate over it and the half before, so about a second's average.)
	local fps = (s.frames + s.lastFrames) / (s.time + s.lastTime)
	s.lastFrames, s.lastTime, s.frames, s.time = s.frames, s.time, 0, 0
	table.insert(s.lows, fps)
	if #s.lows > 20 then table.remove(s.lows, 1) end
	local low = math.huge
	for _, f in ipairs(s.lows) do low = math.min(low, f) end
	local enemyShots, playerShots = 0, 0
	for _, b in ipairs(bullets) do
		if not b.dead then
			if b.enemy then enemyShots += 1 else playerShots += 1 end
		end
	end
	s.plate.Text = string.format("%d FPS   low %d (10 s)\nshots: enemy %d  player %d   enemies %d", math.floor(fps + 0.5), math.floor(low + 0.5),
		enemyShots, playerShots, #enemyFolder:GetChildren())
end

-- Every frame: show the button to devs, and mark the chosen gun and god mode (dt: this frame's length, for the readout).
function dev.update(dt)
	local on = player:GetAttribute("Dev") == true
	dev.button.Visible = on
	if not on then dev.open, dev.stats.on = false, false end
	dev.panel.Visible = dev.open
	dev.stats.plate.Visible = dev.stats.on
	if dev.stats.on then dev.stats.update(dt) end
	if dev.open then
		dev.scale.Scale = math.min(1, (camera.ViewportSize.Y - 84 - 70) / dev.panel.Size.Y.Offset)
		local chosen = player:GetAttribute("DevGun") or "pistol"
		for id, stroke in pairs(dev.guns) do stroke.Thickness = id == chosen and 3 or 0 end
		local god = player:GetAttribute("DevGod") == true
		dev.god.Text = god and "GOD MODE: ON (no damage)" or "GOD MODE: OFF"
		dev.god.BackgroundColor3 = god and Color3.fromRGB(60, 130, 80) or Color3.fromRGB(50, 42, 66)
		local trail = Shared.COSMETIC_BY_ID[player:GetAttribute("Trail") or ""]
		local fx = Shared.COSMETIC_BY_ID[player:GetAttribute("PossessFx") or ""]
		dev.style.trail.Text = "TRAIL: " .. (trail and string.upper(trail.name) or "NONE")
		dev.style.possess.Text = "POSSESS FX: " .. (fx and string.upper(fx.name) or "NONE")
		local skin = Shared.COSMETIC_BY_ID[player:GetAttribute("GunSkin") or ""]
		dev.style.skin.Text = "GUN SKIN: " .. (skin and string.upper(skin.name) or "NONE")
		dev.style.vip.Text = player:GetAttribute("VIP") and "VIP: ON" or "VIP: OFF"
		dev.style.play.Text = "PLAY POSSESS FX"
		dev.stats.button.Text = dev.stats.on and "FPS READOUT: ON" or "FPS READOUT: OFF"
		dev.stats.button.BackgroundColor3 = dev.stats.on and Color3.fromRGB(60, 130, 80) or Color3.fromRGB(50, 42, 66)
	end
end

-- Gun book ------------------------------------------------------------------------------------------
-- The GUNS button (or G) opens a book of every gun (Shared.gunList): a grid on the left, where guns you haven't
-- unlocked are dark shapes, and the picked gun on the right, spinning, with what it does, its numbers, how to
-- get it and its bullet flying past. The Hall of Arms in the lobby shows the same on plaques (refreshHall).
local book = { open = false, tiles = {}, bars = {}, list = Shared.gunList(), pick = "pistol", hallAt = 0 }
book.models = placeChild(ReplicatedStorage, "GunModels", true) -- (nil: the book shows no gun pictures, see book.gunMesh)
book.LOCKED = Color3.fromRGB(20, 16, 30) -- (a locked gun's tint: a dark shape)
dev.button.Position = UDim2.new(0, 124, 1, -44) -- (beside the GUNS button)
book.button = make("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -44), Size = UDim2.new(0, 96, 0, 32), BackgroundColor3 = Color3.fromRGB(70, 50, 110), Text = "GUNS [G]", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 30 }, gui)
round(book.button, 8)
make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }, book.button)
book.panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0.9, 0, 0.84, 0), BackgroundColor3 = PANEL, BackgroundTransparency = 0.03, Visible = false, Active = true, ZIndex = 40 }, gui)
round(book.panel, 14)
make("UIStroke", { Color = Color3.fromRGB(150, 110, 220), Thickness = 2 }, book.panel)
make("UISizeConstraint", { MaxSize = Vector2.new(1000, 600) }, book.panel)
text(book.panel, { Position = UDim2.new(0, 18, 0, 10), Size = UDim2.new(0.45, 0, 0, 30), Text = "GUN BESTIARY", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
book.count = text(book.panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 15), Size = UDim2.new(0.35, 0, 0, 20), Text = "", TextColor3 = Color3.fromRGB(190, 180, 205), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 41 })
book.close = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.new(0, 36, 0, 30), BackgroundColor3 = Color3.fromRGB(110, 50, 70), Text = "X", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 41 }, book.panel)
round(book.close, 8)
book.grid = make("ScrollingFrame", { Position = UDim2.new(0, 14, 0, 50), Size = UDim2.new(0.44, -14, 1, -64), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
	AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0), ZIndex = 41 }, book.panel)
make("UIGridLayout", { CellSize = UDim2.new(0.31, 0, 0, 104), CellPadding = UDim2.new(0.02, 0, 0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, book.grid)

-- A ViewportFrame with its own camera.
function book.viewport(parent, props)
	local vf = make("ViewportFrame", props, parent)
	vf.Ambient = Color3.fromRGB(170, 165, 185)
	vf.LightColor = Color3.fromRGB(255, 240, 220)
	vf.LightDirection = Vector3.new(-1, -1.4, -1)
	local cam = make("Camera", { FieldOfView = 30 }, vf)
	vf.CurrentCamera = cam
	return vf, cam
end
-- A gun's mesh for a viewport, at the middle with its barrel pointing right, and how far back to look from.
function book.gunMesh(id)
	local src = book.models and book.models:FindFirstChild(id)
	if not src then return nil, 6 end
	local p = src:Clone()
	local length = src:GetAttribute("Length") or 2
	p.Size = src.Size * (length / math.max(src.Size.X, src.Size.Y, src.Size.Z))
	p.Anchored = true
	local r = src:GetAttribute("Rot") or Vector3.zero
	p.CFrame = CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
	return p, length * 2.1
end

-- The grid of guns.
for i, id in ipairs(book.list) do
	local tile = make("TextButton", { LayoutOrder = i, BackgroundColor3 = Color3.fromRGB(46, 38, 62), Text = "", AutoButtonColor = true, ZIndex = 42 }, book.grid)
	round(tile, 10)
	local stroke = make("UIStroke", { Color = GOLD, Thickness = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tile)
	local vf, cam = book.viewport(tile, { Size = UDim2.new(1, 0, 1, -24), BackgroundTransparency = 1, ZIndex = 43 })
	local mesh, dist = book.gunMesh(id)
	if mesh then mesh.Parent = vf end
	cam.CFrame = CFrame.lookAt(Vector3.new(0, dist * 0.2, dist), Vector3.zero)
	local name = text(tile, { Position = UDim2.new(0, 4, 1, -24), Size = UDim2.new(1, -8, 0, 20), Text = "", ZIndex = 43 })
	book.tiles[id] = { vf = vf, name = name, stroke = stroke }
	tile.Activated:Connect(function() book.show(id) end)
end

-- The picked gun: big and spinning, its name, how to get it, what it does, four bars and its bullet.
book.detail = make("Frame", { Position = UDim2.new(0.44, 10, 0, 50), Size = UDim2.new(0.56, -24, 1, -64), BackgroundColor3 = Color3.fromRGB(26, 21, 36), ZIndex = 41 }, book.panel)
round(book.detail, 12)
book.big, book.bigCam = book.viewport(book.detail, { Size = UDim2.new(0.5, 0, 0.5, 0), BackgroundTransparency = 1, ZIndex = 42 })
book.name = text(book.detail, { Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.new(0.5, -12, 0, 34), Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 42 })
book.source = text(book.detail, { Position = UDim2.new(0.5, 0, 0, 50), Size = UDim2.new(0.5, -12, 0, 20), TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 42 })
book.desc = text(book.detail, { Position = UDim2.new(0.5, 0, 0, 78), Size = UDim2.new(0.5, -12, 0.5, -84), Font = Enum.Font.Gotham, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Color3.fromRGB(215, 205, 230), ZIndex = 42 })
make("UITextSizeConstraint", { MaxTextSize = 20 }, book.desc)
for k, s in ipairs({ { "damage", "DAMAGE" }, { "rate", "FIRE RATE" }, { "range", "RANGE" }, { "clip", "CLIP" } }) do
	local y = 0.53 + (k - 1) * 0.08
	text(book.detail, { Position = UDim2.new(0, 14, y, 0), Size = UDim2.new(0.22, 0, 0.06, 0), Text = s[2], TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(190, 180, 205), ZIndex = 42 })
	local back = make("Frame", { Position = UDim2.new(0.25, 0, y + 0.012, 0), Size = UDim2.new(0.55, 0, 0.04, 0), BackgroundColor3 = DARK, BorderSizePixel = 0, ZIndex = 42 }, book.detail)
	round(back, 4)
	local fill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0, ZIndex = 43 }, back)
	round(fill, 4)
	book.bars[s[1]] = { fill = fill, value = text(book.detail, { Position = UDim2.new(0.82, 0, y, 0), Size = UDim2.new(0.16, -6, 0.06, 0), Text = "", Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 42 }) }
end
text(book.detail, { Position = UDim2.new(0, 14, 0.87, 0), Size = UDim2.new(0.22, 0, 0.06, 0), Text = "BULLET", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(190, 180, 205), ZIndex = 42 })
book.shot, book.shotCam = book.viewport(book.detail, { Position = UDim2.new(0.25, 0, 0.85, 0), Size = UDim2.new(0.72, 0, 0.12, 0), BackgroundColor3 = DARK, BackgroundTransparency = 0.2, ZIndex = 42 })
round(book.shot, 6)
book.shotCam.CFrame = CFrame.lookAt(Vector3.new(0, 1.2, 6), Vector3.zero)
-- The bars go up to the best gun's number (on a square-root scale, so small numbers still show).
book.max = { damage = 0, rate = 0, range = 0 }
for _, id in ipairs(book.list) do
	local s = Shared.gunStats(id)
	for key in pairs(book.max) do book.max[key] = math.max(book.max[key], s[key]) end
end

function book.show(id)
	book.pick = id
	local attack = Shared.ATTACKS[id]
	local owned = Shared.ownsGun(player, id)
	for gid, t in pairs(book.tiles) do t.stroke.Thickness = gid == id and 3 or 0 end
	if book.bigMesh then book.bigMesh:Destroy() end
	local mesh, dist = book.gunMesh(id)
	if mesh then mesh.Parent = book.big end
	book.bigMesh, book.bigBase = mesh, mesh and mesh.CFrame
	book.bigCam.CFrame = CFrame.lookAt(Vector3.new(0, dist * 0.25, dist), Vector3.zero)
	book.big.ImageColor3 = owned and WHITE or book.LOCKED
	book.name.Text = owned and attack.name or "???"
	book.name.TextColor3 = owned and attack.color or Color3.fromRGB(150, 140, 170)
	book.source.Text = player:GetAttribute("StartGun") == id and "YOUR STARTING GUN" or Shared.gunSource(id) .. (owned and "  ·  YOURS" or "")
	book.desc.Text = owned and (attack.desc or "") or player:GetAttribute("SaveLoading") and "Loading your save…" or "Unlock it to learn what it does."
	local stats = Shared.gunStats(id)
	for key, bar in pairs(book.bars) do
		local v, k, words = stats[key], nil, nil
		if key == "clip" then
			k, words = v and math.sqrt(math.min(v, 30) / 30) or 1, v and tostring(v) or "∞"
		else
			k = math.sqrt(v / book.max[key])
			words = key == "rate" and string.format("%.1f/s", v) or key == "range" and tostring(math.floor(v)) or tostring(math.floor(v * 10 + 0.5) / 10)
		end
		bar.fill.Size = UDim2.new(owned and k or 0, 0, 1, 0)
		bar.fill.BackgroundColor3 = attack.color
		bar.value.Text = owned and words or "?"
	end
	-- Its bullet (the Bone Boomerang flies as itself). A crow's or star's flapping parts are forgotten with it.
	if book.shotModel then
		if book.shotModel.PrimaryPart then bulletLook.movers[book.shotModel.PrimaryPart] = nil end
		book.shotModel:Destroy()
	end
	book.shotModel = nil
	if owned then
		local m = Instance.new("Model")
		local style = bulletLook.styles[id]
		local root = style and bulletLook.build(style, 1.4) or book.gunMesh(id)
		if root then
			root.Parent = m
			m.PrimaryPart = root
			m.Parent = book.shot
			book.shotModel = m
		end
	end
end

function book.refreshTiles()
	local n = 0
	for _, id in ipairs(book.list) do
		local owned = Shared.ownsGun(player, id)
		if owned then n += 1 end
		local t = book.tiles[id]
		t.vf.ImageColor3 = owned and WHITE or book.LOCKED
		t.name.Text = owned and Shared.ATTACKS[id].name or "???"
		t.name.TextColor3 = owned and Shared.ATTACKS[id].color or Color3.fromRGB(150, 140, 170)
	end
	book.count.Text = player:GetAttribute("SaveLoading") and "Loading your save…" or n .. " / " .. #book.list .. " unlocked"
end
function book.toggle(on)
	book.open = on
	if on then
		book.refreshTiles()
		book.show(book.pick)
		playSound("pickup", 1.8)
	end
end
book.button.Activated:Connect(function() book.toggle(not book.open) end)
book.close.Activated:Connect(function() book.toggle(false) end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.G then book.toggle(not book.open) end
end)

-- Gun belt ------------------------------------------------------------------------------------------------------
-- The guns you carry in a run (the Belt attribute; see the server's Belt part). Switch with the mouse wheel or 1-4,
-- the D-pad's ◀ ▶, or the phones' GUN button; a strip of icons under your gun shows them (click or tap one too).
-- Each floor's Gun Rack opens a panel (fx "rack") to hang guns up, take them down and change the belt's order.
belt.remote = remotes:WaitForChild("Belt")
belt.switchedAt = 0
function belt.canSwitch()
	return player:GetAttribute("InRun") == true and not cards.open and not belt.panelOpen and (player:GetAttribute("Body") or "") == ""
end
function belt.switchTo(slot)
	local list = Shared.beltOf(player)
	if not list[slot] or list[slot] == player:GetAttribute("Gun") or os.clock() - belt.switchedAt < 0.15 then return end
	belt.switchedAt = os.clock()
	belt.remote:FireServer("switch", slot)
	playSound("reload", 2.4)
end
function belt.cycle(step)
	local list = Shared.beltOf(player)
	if #list < 2 then return end
	local at = table.find(list, player:GetAttribute("Gun")) or 1
	belt.switchTo((at - 1 + step) % #list + 1)
end
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not belt.canSwitch() then return end
	local k = input.KeyCode
	local n = ({ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4 })[k]
	if n then
		belt.switchTo(n)
	elseif k == Enum.KeyCode.DPadLeft or k == Enum.KeyCode.DPadRight then
		belt.cycle(k == Enum.KeyCode.DPadRight and 1 or -1)
	end
end)
UserInputService.InputChanged:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseWheel and not processed and belt.canSwitch() then
		belt.cycle(input.Position.Z > 0 and -1 or 1)
	end
end)

-- A gun's icon in a tile (nil for an empty one).
function belt.fill(t, id)
	if t.id == id then return end
	t.id = id
	for _, c in ipairs(t.vf:GetChildren()) do
		if not c:IsA("Camera") then c:Destroy() end
	end
	if id then
		local mesh, dist = book.gunMesh(id)
		if mesh then mesh.Parent = t.vf end
		t.cam.CFrame = CFrame.lookAt(Vector3.new(0, dist * 0.2, dist), Vector3.zero)
	end
	if t.name then
		t.name.Text = id and Shared.ATTACKS[id].name or ""
		t.name.TextColor3 = id and Shared.ATTACKS[id].color or WHITE
	end
end

-- The strip of icons, under the gun's name (top left). The one in your hand is outlined.
belt.strip = make("Frame", { Position = UDim2.new(0, 20, 0, 150), Size = UDim2.new(0, 200, 0, 42), BackgroundTransparency = 1, Visible = false }, gui)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, belt.strip)
belt.chips = {}
for k = 1, Shared.BELT_SLOTS do
	local b = make("TextButton", { LayoutOrder = k, Size = UDim2.new(0, 42, 0, 42), BackgroundColor3 = PANEL, BackgroundTransparency = 0.25, Text = "", AutoButtonColor = false, ZIndex = 6 }, belt.strip)
	round(b, 8)
	local stroke = make("UIStroke", { Color = GOLD, Thickness = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	local vf, cam = book.viewport(b, { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, ZIndex = 7 })
	local key = text(b, { Position = UDim2.new(0, 3, 0, 1), Size = UDim2.new(0, 12, 0, 13), Text = tostring(k), TextColor3 = Color3.fromRGB(200, 190, 220), ZIndex = 8 })
	b.Activated:Connect(function()
		if belt.canSwitch() then belt.switchTo(k) end
	end)
	belt.chips[k] = { button = b, stroke = stroke, vf = vf, cam = cam, key = key }
end
touch.gun = touch.button("Gun", "GUN", 60, UDim2.new(1, -178, 1, -58), Color3.fromRGB(150, 110, 60))
touch.gun.Activated:Connect(function()
	if belt.canSwitch() then belt.cycle(1) end
end)

-- The Gun Rack panel: your belt on top (click a gun to hang it up, ◀ ▶ to move it), the rack's guns below (click one
-- to take it). It closes when you walk away.
belt.panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0, 700, 0, 370), BackgroundColor3 = PANEL, BackgroundTransparency = 0.03, Visible = false, Active = true, ZIndex = 40 }, gui)
round(belt.panel, 14)
make("UIStroke", { Color = GOLD, Thickness = 2 }, belt.panel)
belt.scale = make("UIScale", {}, belt.panel)
text(belt.panel, { Position = UDim2.new(0, 18, 0, 10), Size = UDim2.new(0.5, 0, 0, 30), Text = "GUN RACK", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
belt.help = text(belt.panel, { Position = UDim2.new(0, 18, 0, 44), Size = UDim2.new(1, -36, 0, 18), Text = "", TextColor3 = Color3.fromRGB(190, 180, 205), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
belt.close = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.new(0, 36, 0, 30), BackgroundColor3 = Color3.fromRGB(110, 50, 70), Text = "X", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 41 }, belt.panel)
round(belt.close, 8)
text(belt.panel, { Position = UDim2.new(0, 18, 0, 72), Size = UDim2.new(0.5, 0, 0, 20), Text = "YOUR BELT", TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
text(belt.panel, { Position = UDim2.new(0, 18, 0, 228), Size = UDim2.new(0.5, 0, 0, 20), Text = "ON THE RACK", TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
function belt.row(y, height)
	local row = make("Frame", { Position = UDim2.new(0, 18, 0, y), Size = UDim2.new(1, -36, 0, height), BackgroundTransparency = 1, ZIndex = 41 }, belt.panel)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	return row
end
function belt.tile(row, size, order)
	local b = make("TextButton", { LayoutOrder = order, Size = size, BackgroundColor3 = Color3.fromRGB(46, 38, 62), Text = "", AutoButtonColor = true, Selectable = true, ZIndex = 42 }, row)
	round(b, 10)
	local stroke = make("UIStroke", { Color = GOLD, Thickness = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	local vf, cam = book.viewport(b, { Size = UDim2.new(1, 0, 1, -22), BackgroundTransparency = 1, ZIndex = 43 })
	local name = text(b, { Position = UDim2.new(0, 4, 1, -21), Size = UDim2.new(1, -8, 0, 17), Text = "", ZIndex = 43 })
	return { button = b, stroke = stroke, vf = vf, cam = cam, name = name }
end
belt.beltTiles, belt.rackTiles = {}, {}
belt.beltRow, belt.rackRow = belt.row(96, 124), belt.row(252, 104)
for k = 1, Shared.BELT_SLOTS do
	local t = belt.tile(belt.beltRow, UDim2.new(0, 152, 0, 124), k)
	t.button.Activated:Connect(function() belt.remote:FireServer("hang", belt.floor, k) end)
	for _, dir in ipairs({ -1, 1 }) do
		local arrow = make("TextButton", { Position = UDim2.new(dir < 0 and 0 or 1, dir < 0 and 4 or -30, 0, 4), Size = UDim2.new(0, 26, 0, 22), BackgroundColor3 = Color3.fromRGB(80, 66, 110), Text = dir < 0 and "◀" or "▶",
			Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 45 }, t.button)
		round(arrow, 6)
		arrow.Activated:Connect(function() belt.remote:FireServer("move", k, dir) end)
		t[dir < 0 and "left" or "right"] = arrow
	end
	belt.beltTiles[k] = t
end
for k = 1, Shared.RACK_SLOTS do
	local t = belt.tile(belt.rackRow, UDim2.new(0, 101, 0, 104), k)
	-- (The gun's id goes too, so a teammate taking from the same rack a moment before can't hand you the wrong one.)
	t.button.Activated:Connect(function() belt.remote:FireServer("take", belt.floor, k, t.id) end)
	belt.rackTiles[k] = t
end

function belt.rackModel()
	local loot = workspace:FindFirstChild("Loot")
	return loot and belt.floor and loot:FindFirstChild("GunRack" .. belt.floor)
end
function belt.openRack(floor)
	belt.floor, belt.panelOpen = floor, true
	shooting = false
	local view = camera.ViewportSize
	belt.scale.Scale = math.min(1, view.X / 740, view.Y / 410)
	belt.panel.Visible = true
	belt.refresh()
	if pad.active then GuiService.SelectedObject = belt.beltTiles[1].button end
	playSound("pickup", 1.6)
end
function belt.closeRack()
	if not belt.panelOpen then return end
	belt.panelOpen = false
	belt.panel.Visible = false
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(belt.panel) then GuiService.SelectedObject = nil end
end
belt.close.Activated:Connect(belt.closeRack)
UserInputService.InputBegan:Connect(function(input)
	if belt.panelOpen and (input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape) then belt.closeRack() end
end)

-- Fills the panel from your Belt attribute and the rack's Guns attribute.
function belt.refresh()
	local list = Shared.beltOf(player)
	local rack = belt.rackModel()
	local onRack = Shared.gunsIn(rack and rack:GetAttribute("Guns"))
	belt.shown = (player:GetAttribute("Belt") or "") .. "|" .. (rack and rack:GetAttribute("Guns") or "") .. "|" .. (player:GetAttribute("Gun") or "")
	for k, t in ipairs(belt.beltTiles) do
		belt.fill(t, list[k])
		t.button.Visible = list[k] ~= nil
		t.stroke.Thickness = list[k] == player:GetAttribute("Gun") and 3 or 0
		t.left.Visible = k > 1 and list[k] ~= nil
		t.right.Visible = list[k + 1] ~= nil
	end
	for k, t in ipairs(belt.rackTiles) do
		belt.fill(t, onRack[k]) -- (it also keeps the gun's id on the tile, for "take"; setting it first would skip the picture)
		t.button.Visible = onRack[k] ~= nil
	end
	local how = touch.active and "Tap" or pad.active and "A on" or "Click"
	belt.help.Text = #onRack == 0 and #list <= 1 and "Find more guns, then leave some here for later or for your team"
		or how .. " a gun on your belt to leave it here  ·  " .. how .. " a gun on the rack to take it  ·  ◀ ▶ change the order"
end

-- Every frame: the strip, the phone button, and the panel (closed once you walk away).
function belt.update(inRun, root)
	local list = Shared.beltOf(player)
	local gun = player:GetAttribute("Gun")
	belt.strip.Visible = inRun
	if inRun then
		for k, c in ipairs(belt.chips) do
			belt.fill(c, list[k])
			c.stroke.Thickness = list[k] and list[k] == gun and 2 or 0
			c.button.BackgroundTransparency = list[k] and 0.25 or 0.7
			c.key.Visible = list[k] ~= nil and not touch.active and not pad.active
		end
	end
	touch.gun.Visible = inRun and #list > 1 and (player:GetAttribute("Body") or "") == ""
	if belt.panelOpen then
		local rack = belt.rackModel()
		local board = rack and rack:FindFirstChild("Board")
		if not inRun or not board or not root or ((root.Position - board.Position) * flat).Magnitude > 18 then
			belt.closeRack()
		elseif belt.shown ~= (player:GetAttribute("Belt") or "") .. "|" .. (rack:GetAttribute("Guns") or "") .. "|" .. (gun or "") then
			belt.refresh()
		end
	end
end

-- Music ---------------------------------------------------------------------------------------------------------
-- One track at a time, crossfading: the lobby's, then the floor's while you're in a run (or watching one), and the
-- boss's during its fight. The ♪ button, or M, turns it off and on.
local music = { on = true }
music.button = make("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -84), Size = UDim2.new(0, 32, 0, 32), BackgroundColor3 = Color3.fromRGB(70, 50, 110), Text = "♪", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 30 }, gui)
round(music.button, 8)
function music.want()
	if not music.on then return nil end
	if not lob.involved() then return Shared.MUSIC.lobby end
	local floor = gameState:GetAttribute("Floor") or 1
	-- (Not a mini boss's fight: the floor's own boss track would give it away.)
	if (gameState:GetAttribute("BossName") or "") ~= "" and not gameState:GetAttribute("BossMini") then
		return Shared.MUSIC.bosses[Shared.FLOORS[floor].boss or "keeper"] or Shared.MUSIC.floors[floor]
	end
	return Shared.MUSIC.floors[floor]
end
function music.update()
	local want = music.want()
	if want == music.track then return end
	music.track = want
	local old = music.sound
	if old then
		TweenService:Create(old, TweenInfo.new(1.2), { Volume = 0 }):Play()
		task.delay(1.3, function() old:Destroy() end)
	end
	music.sound = want and make("Sound", { Name = "Music", SoundId = "rbxassetid://" .. want.id, Volume = 0, Looped = true, SoundGroup = prefs.musicGroup }, SoundService)
	if music.sound then
		music.sound:Play()
		TweenService:Create(music.sound, TweenInfo.new(1.5), { Volume = want.volume }):Play()
	end
end
function music.toggle()
	music.on = not music.on
	music.button.TextTransparency = music.on and 0 or 0.6
	music.update()
end
music.button.Activated:Connect(music.toggle)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M then music.toggle() end
end)
task.spawn(function()
	while true do
		pcall(music.update)
		task.wait(0.25)
	end
end)

-- The Style panel ------------------------------------------------------------------------------------------------
-- Cosmetics (looks only): bullet trails and possession effects to equip, buy as Game Passes or earn with trophies,
-- plus VIP and the tip jar. Opened from the STYLE button or C, in the lobby.
local wardrobe = { open = false, cards = {} }
local MarketplaceService = game:GetService("MarketplaceService")
wardrobe.button = make("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -84), Size = UDim2.new(0, 88, 0, 32), BackgroundColor3 = Color3.fromRGB(150, 100, 30), Text = "STYLE [C]", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 30 }, gui)
round(wardrobe.button, 8)
make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }, wardrobe.button)
wardrobe.panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0.9, 0, 0.84, 0), BackgroundColor3 = PANEL, BackgroundTransparency = 0.03, Visible = false, Active = true, ZIndex = 40 }, gui)
round(wardrobe.panel, 14)
make("UIStroke", { Color = GOLD, Thickness = 2 }, wardrobe.panel)
make("UISizeConstraint", { MaxSize = Vector2.new(880, 600) }, wardrobe.panel)
text(wardrobe.panel, { Position = UDim2.new(0, 18, 0, 10), Size = UDim2.new(0.5, 0, 0, 30), Text = "STYLE", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
wardrobe.close = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.new(0, 36, 0, 30), BackgroundColor3 = Color3.fromRGB(110, 50, 70), Text = "X", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 41 }, wardrobe.panel)
round(wardrobe.close, 8)
wardrobe.list = make("ScrollingFrame", { Position = UDim2.new(0, 14, 0, 50), Size = UDim2.new(1, -28, 1, -64), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
	AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0), ZIndex = 41 }, wardrobe.panel)
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, wardrobe.list)

-- A section: its heading, then a grid of cards.
function wardrobe.section(order, title, note)
	text(wardrobe.list, { LayoutOrder = order, Size = UDim2.new(1, -8, 0, 24), Text = title .. (note and ("   <font color=\"#a89cb8\" size=\"14\">" .. note .. "</font>") or ""), RichText = true, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
	local grid = make("Frame", { LayoutOrder = order + 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 41 }, wardrobe.list)
	make("UIGridLayout", { CellSize = UDim2.new(0, 156, 0, 150), CellPadding = UDim2.new(0, 10, 0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	return grid
end
-- A card: a picture (a colour swatch for a trail, a gun wearing it for a gun skin, an icon otherwise), the name, a
-- line about it, and a button.
function wardrobe.card(grid, order, item, kind)
	local card = make("Frame", { LayoutOrder = order, BackgroundColor3 = Color3.fromRGB(48, 40, 64), ZIndex = 42 }, grid)
	round(card, 10)
	local stroke = make("UIStroke", { Color = Color3.fromRGB(90, 75, 120), Thickness = 2 }, card)
	local pic = make("Frame", { Position = UDim2.new(0, 8, 0, 8), Size = UDim2.new(1, -16, 0, 34), BackgroundColor3 = WHITE, ZIndex = 43 }, card)
	round(pic, 8)
	if kind == "trail" then
		local seq = item.rainbow and ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 0.9, 1)), ColorSequenceKeypoint.new(0.25, Color3.fromHSV(0.17, 0.9, 1)), ColorSequenceKeypoint.new(0.5, Color3.fromHSV(0.4, 0.9, 1)),
			ColorSequenceKeypoint.new(0.75, Color3.fromHSV(0.62, 0.9, 1)), ColorSequenceKeypoint.new(1, Color3.fromHSV(0.83, 0.9, 1)) })
			or ColorSequence.new({ ColorSequenceKeypoint.new(0, item.tail), ColorSequenceKeypoint.new(0.6, item.glow), ColorSequenceKeypoint.new(1, item.core) })
		make("UIGradient", { Color = seq }, pic)
	elseif kind == "skin" then
		pic.BackgroundColor3 = Color3.fromRGB(30, 24, 42)
		local vf, cam = book.viewport(pic, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 44 })
		local mesh, dist = book.gunMesh("buster")
		if mesh then
			Shared.wearSkin(mesh, item)
			mesh.Parent = vf
		end
		dist *= 0.38 -- (close in: the picture is a wide strip)
		cam.CFrame = CFrame.lookAt(Vector3.new(0, dist * 0.1, dist), Vector3.zero)
	else
		pic.BackgroundColor3 = Color3.fromRGB(30, 24, 42)
		text(pic, { Size = UDim2.fromScale(1, 1), Text = item.icon or "★", Font = Enum.Font.GothamBlack, ZIndex = 44 })
	end
	text(card, { Position = UDim2.new(0, 8, 0, 46), Size = UDim2.new(1, -16, 0, 20), Text = item.name, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, ZIndex = 43 })
	text(card, { Position = UDim2.new(0, 8, 0, 68), Size = UDim2.new(1, -16, 0, 34), Text = item.desc, TextWrapped = true, TextScaled = false, TextSize = 12, Font = Enum.Font.Gotham, TextColor3 = Color3.fromRGB(190, 180, 205), TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 43 })
	local button = make("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 30), Text = "", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 43 }, card)
	round(button, 8)
	make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, button)
	local entry = { item = item, kind = kind, button = button, stroke = stroke }
	button.Activated:Connect(function() wardrobe.press(entry) end)
	table.insert(wardrobe.cards, entry)
end
do
	local trails = wardrobe.section(1, "BULLET TRAILS", "your shots, as everyone sees them")
	for i, t in ipairs(Shared.TRAILS) do wardrobe.card(trails, i, t, "trail") end
	local skins = wardrobe.section(3, "GUN SKINS", "on every gun you hold")
	for i, t in ipairs(Shared.GUN_SKINS) do wardrobe.card(skins, i, t, "skin") end
	local possess = wardrobe.section(5, "POSSESSION EFFECTS", "when you take a body")
	for i, t in ipairs(Shared.POSSESS_FX) do wardrobe.card(possess, i, t, "possess") end
	local extras = wardrobe.section(7, "VIP & SUPPORT")
	wardrobe.card(extras, 1, { name = Shared.VIP.name, desc = Shared.VIP.desc, icon = "★" }, "vip")
	wardrobe.card(extras, 2, { name = Shared.TIP.name, desc = Shared.TIP.desc, icon = "♥" }, "tip")
end

-- A pass's price as Roblox has it now (it can differ by country, with regional pricing), asked once and then
-- remembered; the price in Shared is shown until Roblox answers.
wardrobe.prices = {}
function wardrobe.price(pass, fallback)
	if wardrobe.prices[pass] == nil then
		wardrobe.prices[pass] = false
		task.spawn(function()
			local ok, got = pcall(function() return MarketplaceService:GetProductInfoAsync(pass, Enum.InfoType.GamePass) end)
			if ok and type(got) == "table" and tonumber(got.PriceInRobux) then
				wardrobe.prices[pass] = tonumber(got.PriceInRobux)
				if wardrobe.open then wardrobe.refresh() end
			end
		end)
	end
	return "R$ " .. (wardrobe.prices[pass] or fallback)
end

-- What each card's button says and does, from what you own and have on.
wardrobe.ATTRS = { trail = "Trail", possess = "PossessFx", skin = "GunSkin" } -- (what each kind has on)
function wardrobe.state(entry)
	local item, kind = entry.item, entry.kind
	local owned = {}
	for id in string.gmatch(player:GetAttribute("Owned") or "", "[^,]+") do owned[id] = true end
	local vip = player:GetAttribute("VIP") == true
	if kind == "vip" then
		if vip then return "YOU'RE VIP", GOLD end
		return Shared.VIP.pass ~= 0 and wardrobe.price(Shared.VIP.pass, Shared.VIP.robux) or "COMING SOON", Color3.fromRGB(60, 140, 80), Shared.VIP.pass ~= 0 and "buy" or nil, Shared.VIP.pass
	elseif kind == "tip" then
		if Shared.TIP.product ~= 0 then return "TIP R$ " .. Shared.TIP.robux, Color3.fromRGB(170, 70, 110), "tip" end
		if player:GetAttribute("Tipped") then return "THANK YOU ♥", GOLD end
		if (Shared.TIP.pass or 0) ~= 0 then return "TIP " .. wardrobe.price(Shared.TIP.pass, Shared.TIP.robux), Color3.fromRGB(170, 70, 110), "buy", Shared.TIP.pass end
		return "COMING SOON", Color3.fromRGB(70, 62, 86)
	end
	local on = player:GetAttribute(wardrobe.ATTRS[kind]) == item.id
	if on then return "EQUIPPED", Color3.fromRGB(150, 100, 30), "unequip" end
	if owned[item.id] then return "EQUIP", Color3.fromRGB(90, 70, 150), "equip" end
	if item.earn then return item.how, Color3.fromRGB(70, 62, 86) end
	if item.souls and player:GetAttribute("SaveLoading") then return "LOADING…", Color3.fromRGB(70, 62, 86) end -- (yours or not isn't known yet)
	if item.souls then
		local afford = (player:GetAttribute("Souls") or 0) >= item.souls
		return item.souls .. " SOULS", afford and Color3.fromRGB(60, 140, 80) or Color3.fromRGB(70, 62, 86), "soulsbuy"
	end
	if item.vip then return "WITH VIP", Color3.fromRGB(70, 62, 86), Shared.VIP.pass ~= 0 and "buy" or nil, Shared.VIP.pass end
	if item.pass == 0 then return "COMING SOON", Color3.fromRGB(70, 62, 86) end
	return wardrobe.price(item.pass, item.robux), Color3.fromRGB(60, 140, 80), "buy", item.pass
end
function wardrobe.refresh()
	for _, entry in ipairs(wardrobe.cards) do
		local label, color = wardrobe.state(entry)
		entry.button.Text = label
		entry.button.BackgroundColor3 = color
		entry.stroke.Color = label == "EQUIPPED" and GOLD or Color3.fromRGB(90, 75, 120)
	end
end
function wardrobe.press(entry)
	local _, _, action, pass = wardrobe.state(entry)
	local slot = entry.kind
	if action == "equip" then
		remotes:WaitForChild("Style"):FireServer(slot, entry.item.id)
	elseif action == "unequip" then
		remotes:WaitForChild("Style"):FireServer(slot, nil)
	elseif action == "buy" then
		MarketplaceService:PromptGamePassPurchase(player, pass)
	elseif action == "soulsbuy" then
		remotes:WaitForChild("Style"):FireServer("buy", entry.item.id)
	elseif action == "tip" then
		MarketplaceService:PromptProductPurchase(player, Shared.TIP.product)
	end
	playSound("pickup", 1.8)
end
function wardrobe.toggle(on)
	wardrobe.open = on and not player:GetAttribute("InRun")
	wardrobe.panel.Visible = wardrobe.open
	if wardrobe.open then
		book.toggle(false)
		wardrobe.refresh()
		playSound("pickup", 1.8)
	end
end
wardrobe.button.Activated:Connect(function() wardrobe.toggle(not wardrobe.open) end)
wardrobe.close.Activated:Connect(function() wardrobe.toggle(false) end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.C then wardrobe.toggle(not wardrobe.open) end
end)
for _, attr in ipairs({ "Owned", "Trail", "PossessFx", "GunSkin", "Souls", "VIP", "Tipped", "SaveLoading" }) do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if wardrobe.open then wardrobe.refresh() end
	end)
end
-- The Firing Range (Shared.RANGE) ---------------------------------------------------------------------------------
-- Stand on it and you aim and shoot as in a run, at straw dummies that fall after enough hits and stand back up. It's
-- all on this screen: the shots aren't sent anywhere, and the server only puts the gun you pick in your hand. A bar
-- at the top picks the gun (any you own that can fire here) and steps through every shot style to try, owned or not,
-- with the Style panel's button to buy or wear it.
range.bar = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 60), Size = UDim2.new(0.94, 0, 0, 108), BackgroundColor3 = PANEL, BackgroundTransparency = 0.08, Visible = false, Active = true, ZIndex = 30 }, gui)
round(range.bar, 12)
make("UIStroke", { Color = GOLD, Thickness = 2 }, range.bar)
make("UISizeConstraint", { MaxSize = Vector2.new(620, 108) }, range.bar)
range.help = "FIRING RANGE  <font color=\"#a89cb8\">pick a gun and a shot style to try</font>"
range.title = text(range.bar, { Position = UDim2.new(0, 12, 0, 6), Size = UDim2.new(1, -24, 0, 18), Text = range.help, RichText = true, Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 31 })
range.guns = make("ScrollingFrame", { Position = UDim2.new(0, 10, 0, 28), Size = UDim2.new(1, -20, 0, 34), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollingDirection = Enum.ScrollingDirection.X,
	AutomaticCanvasSize = Enum.AutomaticSize.X, CanvasSize = UDim2.new(0, 0, 0, 0), ZIndex = 31 }, range.bar)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, range.guns)
range.prev = make("TextButton", { Position = UDim2.new(0, 10, 1, -40), Size = UDim2.new(0, 34, 0, 32), BackgroundColor3 = Color3.fromRGB(70, 58, 96), Text = "◀", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, range.bar)
range.next = make("TextButton", { Position = UDim2.new(0.62, -40, 1, -40), Size = UDim2.new(0, 34, 0, 32), BackgroundColor3 = Color3.fromRGB(70, 58, 96), Text = "▶", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, range.bar)
range.name = text(range.bar, { Position = UDim2.new(0, 50, 1, -40), Size = UDim2.new(0.62, -96, 0, 32), Text = "", RichText = true, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, ZIndex = 31 })
range.action = make("TextButton", { Position = UDim2.new(0.62, 0, 1, -40), Size = UDim2.new(0.38, -10, 0, 32), Text = "", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 31 }, range.bar)
for _, b in ipairs({ range.prev, range.next, range.action }) do
	round(b, 8)
	make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, b)
end
range.gunButtons = {}

-- The gun buttons: every gun you own that can fire here.
function range.fill()
	for _, b in pairs(range.gunButtons) do b:Destroy() end
	range.gunButtons = {}
	for i, id in ipairs(Shared.gunList()) do
		if Shared.rangeGun(id) and Shared.ownsGun(player, id) then
			local attack = Shared.ATTACKS[id]
			local b = make("TextButton", { LayoutOrder = i, Size = UDim2.new(0, 104, 1, -4), AutomaticSize = Enum.AutomaticSize.None, BackgroundColor3 = Color3.fromRGB(48, 40, 64), Text = attack.name, Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = attack.color, ZIndex = 32 }, range.guns)
			round(b, 8)
			make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, b)
			make("UIStroke", { Color = GOLD, Thickness = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
			make("UITextSizeConstraint", { MaxTextSize = 16 }, b)
			b.Activated:Connect(function() range.choose(id) end)
			range.gunButtons[id] = b
		end
	end
	range.refresh()
end
function range.choose(id)
	if player:GetAttribute("Gun") == id then return end
	remotes:WaitForChild("Style"):FireServer("range", id)
	range.picked = true
	playSound("reload", 1.4)
end

-- The style picker: plain shots, then every shot style (Shared.TRAILS).
function range.refresh()
	local held = player:GetAttribute("Gun")
	if range.note then range.note.Text = range.NOTES[held or ""] or "" end -- (what a garden gun does differently in a run)
	for id, b in pairs(range.gunButtons) do
		b:FindFirstChildOfClass("UIStroke").Thickness = id == held and 2 or 0
		b.BackgroundColor3 = id == held and Color3.fromRGB(80, 64, 40) or Color3.fromRGB(48, 40, 64)
	end
	local c = range.try or nil
	if not c then
		range.name.Text = "PLAIN SHOTS"
		range.action.Text, range.action.BackgroundColor3 = "◀ ▶ TRY A STYLE", Color3.fromRGB(70, 62, 86)
		return
	end
	local color = c.glow and c.glow:ToHex() or "ffffff"
	range.name.Text = "<font color=\"#" .. color .. "\">" .. string.upper(c.name) .. "</font>"
	local label, bg = wardrobe.state({ item = c, kind = "trail" })
	range.action.Text, range.action.BackgroundColor3 = label, bg
end
function range.step(k)
	local i = ((range.try and table.find(Shared.TRAILS, range.try) or 0) + k) % (#Shared.TRAILS + 1)
	range.try = Shared.TRAILS[i] or false
	range.refresh()
	playSound("pickup", 2)
end
range.prev.Activated:Connect(function() range.step(-1) end)
range.next.Activated:Connect(function() range.step(1) end)
range.action.Activated:Connect(function()
	if range.try then wardrobe.press({ item = range.try, kind = "trail" }) end
end)
for _, attr in ipairs({ "Gun", "Owned", "Trail", "VIP" }) do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if range.on then range.refresh() end
	end)
end
player:GetAttributeChangedSignal("Guns"):Connect(function()
	if range.on then range.fill() end
end)
-- Damage a second, in the bar's title: since your first hit, until you've hit nothing for 4 seconds (long enough to
-- reload, so a long run of shots counts its reloads) or change guns. The last reading stays up until then.
function range.resetStats()
	range.stats = nil
	range.title.Text = range.help
end
player:GetAttributeChangedSignal("Gun"):Connect(range.resetStats)
function range.amount(n)
	return (string.format("%.1f", n):gsub("%.0$", ""))
end
function range.tally(damage, attack)
	local now = os.clock()
	local s = range.stats
	if not s or now - s.last > 4 then
		s = { first = now, total = 0, last = now }
		range.stats = s
	end
	s.total += damage
	s.last = now
	-- (Plus one shot's gap: n shots a gap apart take n gaps of firing, so the first hit already reads true.)
	local seconds = now - s.first + (attack and attack.cooldown or 0.2)
	range.title.Text = string.format("FIRING RANGE  <font color=\"#ffffff\">%.1f DPS</font>  <font color=\"#a89cb8\">%s damage in %.1fs</font>", s.total / seconds, range.amount(s.total), seconds)
end
-- What a hit did, floating up off the dummy: gold when it's more than the gun's base damage (a Heartbeat streak, a
-- charged shot). Hits landing together (a shotgun's pellets) add up into one number.
function range.pop(m, amount, boosted)
	local now = os.clock()
	local last = range.pops[m]
	if last and now - last.at < 0.07 and last.board.Parent then
		last.amount += amount
		last.label.Text = range.amount(last.amount)
		return
	end
	-- (Sized on the screen, not in the world: the range's camera is far enough up that 5 studs is only 37 pixels. Each
	-- number takes the next of three spots, so a fast gun's stay readable.)
	range.popSlot = range.popSlot % 3 + 1
	local rise = Vector3.new(({ -7, 7, 0 })[range.popSlot], 4, 0)
	local board = make("BillboardGui", { Size = boosted and UDim2.fromOffset(76, 36) or UDim2.fromOffset(64, 30), StudsOffset = rise, LightInfluence = 0, Adornee = m.PrimaryPart }, player:WaitForChild("PlayerGui"))
	local label = text(board, { Size = UDim2.new(1, 0, 1, 0), Text = range.amount(amount), Font = Enum.Font.GothamBlack, TextScaled = true,
		TextColor3 = boosted and Color3.fromRGB(255, 205, 90) or WHITE, TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0 })
	local scale = make("UIScale", { Scale = 1.5 }, label)
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(board, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = rise + Vector3.new(0, 6.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.45), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.85, function() board:Destroy() end)
	range.pops[m] = { at = now, amount = amount, board = board, label = label }
end

-- Every frame: on the range or not. Stepping on starts you on plain shots, with the gun you hold (one that can't fire
-- here swapped for the pistol); stepping off (not into a run, which picks its own gun) hands your starting gun back.
function range.update(root, inRun, watching)
	local on = root ~= nil and not inRun and not watching and Shared.inRange(root.Position)
	if on == range.on then return end
	range.on = on
	range.bar.Visible = on
	if on then
		local folder = workspace:FindFirstChild("Range")
		local solid = folder and folder:FindFirstChild("Solid")
		if solid and not table.find(rayParams.FilterDescendantsInstances, solid) then
			rayParams.FilterDescendantsInstances = { dungeon:WaitForChild("Solid"), solid } -- (its backstop stops shots)
		end
		range.try = false
		range.resetStats()
		if not Shared.rangeGun(player:GetAttribute("Gun") or "pistol") then range.choose("pistol") end
		range.fill()
	else
		range.try = nil
		if not inRun then player:SetAttribute("RadLevel", nil) end -- (the range's own beat count)
		if range.picked and not inRun then remotes:WaitForChild("Style"):FireServer("range", nil) end
		range.picked = nil
		range.graft = nil -- (a Graftvine's mark stays on the range)
		for m in pairs(range.down) do range.stand(m) end
		table.clear(range.hp)
	end
end

-- The dummies, as targets for your shots (see the bullet loop), while they're standing.
-- Anyone else in the range sees your shots too (for show: only your own count on the dummies on your screen). Sent
-- a few at a time, and only when there's someone to see them.
range.remote = remotes:WaitForChild("RangeShots")
range.outbox = {}
function range.company()
	for _, p in ipairs(Players:GetPlayers()) do
		local root = p ~= player and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root and not p:GetAttribute("InRun") and Shared.inRange(root.Position) then return true end
	end
	return false
end
function range.queue(shot)
	if #range.outbox >= 40 or not range.company() then return end
	table.insert(range.outbox, shot)
	if #range.outbox == 1 then
		task.delay(0.1, function()
			local list = range.outbox
			range.outbox = {}
			range.remote:FireServer(list)
		end)
	end
end
function range.addTargets(targets)
	local folder = workspace:FindFirstChild("Range")
	local dummies = folder and folder:FindFirstChild("Dummies")
	for _, m in ipairs(dummies and dummies:GetChildren() or {}) do
		local body = m.PrimaryPart
		if body and not range.down[m] then
			table.insert(targets, { model = m, dummy = m, pos = Vector3.new(body.Position.X, Y, body.Position.Z), look = body.CFrame.LookVector, radius = m:GetAttribute("Radius") or Shared.RANGE.radius })
		end
	end
end
-- A shot hit a dummy: a flash and a thud, and once it's taken enough it falls (the shot's style plays its kill).
function range.hit(m, b)
	if range.down[m] or b.owner ~= player then return end -- (someone else's shot counts on their own screen)
	local attack = Shared.ATTACKS[b.kind or ""]
	local damage = b.damage or (attack and attack.damage) or 2
	if b.returning and b.recall then damage *= b.recall.mult end -- (a recalled Revenant Blade, as the server does)
	range.pop(m, damage, attack ~= nil and damage > attack.damage + 0.001)
	range.tally(damage, attack)
	if attack and attack.swap then range.swap(m) end -- (a Changeling: you jump beside the dummy)
	if attack and attack.graft then range.graft = m end -- (a Graftvine: the dummy wears your graft's mark)
	local hp = (range.hp[m] or Shared.RANGE.hp) - damage
	range.hp[m] = hp
	hitFlash(m)
	hitSound("ehit")
	if hp > 0 then return end
	range.down[m], range.hp[m] = true, nil
	if range.graft == m then range.graft = nil end
	local pos = m.PrimaryPart.Position
	burst(Vector3.new(pos.X, Y, pos.Z), Color3.fromRGB(214, 184, 112), 10, 0.5)
	playSound("edie")
	if b.cos and b.cos.burst then cosmetic.kill(b.cos, pos) end
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and p.Name ~= "Stand" then p.LocalTransparencyModifier = 1 end
	end
	task.delay(Shared.RANGE.respawn, function()
		if range.down[m] then range.stand(m) end
	end)
end
function range.stand(m)
	range.down[m] = nil
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then p.LocalTransparencyModifier = 0 end
	end
	if range.on and m.PrimaryPart then ring(m.PrimaryPart.Position, 3.5, Color3.fromRGB(214, 184, 112), 0.35) end
end
-- The garden's guns on the Firing Range, where their tricks can't work as in a run (dummies can't be moved, and there
-- are no enemy bullets), so each does what it can here, and a line under the bar says what differs (range.NOTES).
-- Whirligig: your seed's whirl shows and cuts the dummies in it (at most whirl.max of yours, as in a run).
function range.plant(pos)
	local w = Shared.ATTACKS.whirligig.whirl
	range.whirlN += 1
	local id = "range" .. range.whirlN
	table.insert(range.whirls, id)
	while #range.whirls > w.max do special.endWhirl(table.remove(range.whirls, 1)) end
	local mult = (player:GetAttribute("DmgMult") or 1) * (player:GetAttribute("GunMult") or 1)
	special.drawWhirl(id, pos, w.radius, w.life, { next = os.clock() + w.tick, every = w.tick, damage = w.damage * mult })
end
function range.whirlCut(pos, radius, damage)
	local folder = workspace:FindFirstChild("Range")
	local dummies = folder and folder:FindFirstChild("Dummies")
	for _, m in ipairs(dummies and dummies:GetChildren() or {}) do
		local body = m.PrimaryPart
		if body and not range.down[m] and ((body.Position - pos) * flat).Magnitude < radius + (m:GetAttribute("Radius") or Shared.RANGE.radius) * 0.5 then
			range.hit(m, { owner = player, kind = "whirligig", damage = damage })
		end
	end
end
-- Changeling: a hit puts you beside the dummy, on your side of it (as often as a swap could happen in a run).
function range.swap(m)
	local S = Shared.ATTACKS.changeling.swap
	local root = getRoot()
	local now = os.clock()
	if not root or not m.PrimaryPart or now < range.swapReady then return end
	range.swapReady = now + S.cooldown
	local at = m.PrimaryPart.Position
	local away = (root.Position - at) * flat
	away = away.Magnitude > 0.1 and away.Unit or Vector3.new(-1, 0, 0)
	local r = Shared.RANGE
	local spot = at + away * ((m:GetAttribute("Radius") or r.radius) + 2.5)
	spot = Vector3.new(math.clamp(spot.X, r.x1 + 2, r.x2 - 2), root.Position.Y, math.clamp(spot.Z, r.z1 + 2, r.z2 - 2))
	local from = root.Position
	root.CFrame = CFrame.new(spot) * root.CFrame.Rotation
	special.swapFx(from, spot, player.UserId, 0, nil)
end
range.NOTES = {
	whirligig = "In a run the whirl drags enemies together. Dummies stay put.",
	changeling = "In a run you swap places with the enemy you hit.",
	hummingbird = "In a run it refills from near misses (and slowly by itself).",
	graft = "In a run you can possess what you graft early, from afar.",
}
range.note = text(range.bar, { Position = UDim2.new(0, 12, 1, 4), Size = UDim2.new(1, -24, 0, 18), Text = "", Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(230, 220, 245),
	TextStrokeTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 31 })

-- VIPs get a gold tag in chat.
game:GetService("TextChatService").OnIncomingMessage = function(message)
	local who = message.TextSource and Players:GetPlayerByUserId(message.TextSource.UserId)
	if who and who:GetAttribute("VIP") then
		local props = Instance.new("TextChatMessageProperties")
		props.PrefixText = '<font color="#FFD24A">[VIP]</font> ' .. message.PrefixText
		return props
	end
end
for _, attr in ipairs({ "Guns", "SaveLoading" }) do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if book.open then
			book.refreshTiles()
			book.show(book.pick)
		end
	end)
end

-- The Hall of Arms: each pedestal shows its gun and plaque only once you own it (a veiled "?" until then).
function book.refreshHall()
	local hall = workspace.Lobby:FindFirstChild("GunHall")
	local displays = hall and hall:FindFirstChild("Displays")
	for _, stand in ipairs(displays and displays:GetChildren() or {}) do
		local id = stand:GetAttribute("GunId")
		local attack = id and Shared.ATTACKS[id]
		if attack then
			local owned = Shared.ownsGun(player, id)
			local equipped = player:GetAttribute("StartGun") == id
			local prompt = stand:FindFirstChildOfClass("ProximityPrompt")
			if prompt then prompt.Enabled = owned and not equipped end
			local gun = stand:FindFirstChild("GunPickup")
			for _, d in ipairs(gun and gun:GetDescendants() or {}) do
				if d:IsA("BasePart") then d.LocalTransparencyModifier = owned and 0 or 1 end
			end
			local veil = stand:FindFirstChild("Veil")
			if veil then
				veil.LocalTransparencyModifier = owned and 1 or 0
				local mark = veil:FindFirstChildOfClass("BillboardGui")
				if mark then mark.Enabled = not owned end
			end
			local plaque = stand:FindFirstChild("Plaque")
			local sg = plaque and plaque:FindFirstChildOfClass("SurfaceGui")
			if sg and sg:FindFirstChild("Title") then
				sg.Title.Text = owned and attack.name or "???"
				sg.Title.TextColor3 = owned and attack.color or Color3.fromRGB(150, 140, 170)
				sg.Source.Text = equipped and "YOUR STARTING GUN" or Shared.gunSource(id)
					.. (owned and Shared.canStartWith(id) and (touch.active and "  ·  Walk up, hold Equip" or ("  ·  Hold " .. pad.key("X", "F") .. " to equip")) or "")
				sg.Source.TextColor3 = equipped and Color3.fromRGB(120, 255, 170) or Color3.fromRGB(250, 200, 110)
				sg.Desc.Text = owned and (attack.desc or "") or player:GetAttribute("SaveLoading") and "Loading your save…" or "Unlock it to see it here."
			end
		end
	end
end

-- Every frame: the book's spinning gun and flying bullet, and the hall a couple of times a second.
function book.update()
	book.panel.Visible = book.open
	local now = os.clock()
	if book.open then
		if book.bigMesh then book.bigMesh.CFrame = CFrame.Angles(0, now * 0.9, 0) * book.bigBase end
		if book.shotModel then
			local x = -9 + 18 * ((now % 1.3) / 1.3)
			local cf = CFrame.lookAt(Vector3.new(x, 0, 0), Vector3.new(x + 1, 0, 0))
			local style = bulletLook.styles[book.pick]
			if not style then
				cf *= CFrame.Angles(0, now * 12, 0) -- (the boomerang spins)
			elseif style.spin then
				cf *= CFrame.Angles(0, now * style.spin, 0)
			elseif style.tumble then
				cf *= CFrame.Angles(now * style.tumble, 0, 0)
			end
			book.shotModel:PivotTo(cf)
		end
	end
	if now - book.hallAt > 0.5 then
		book.hallAt = now
		book.refreshHall()
	end
end

-- Settings ------------------------------------------------------------------------------------------------------
-- The ⚙ button (above ♪): music and sound-effect volume, effects quality, calmer effects, screen shake and aim assist. Changes are sent to
-- the server a moment after the last click, and saved with your progress (they come back in the Prefs attribute).
prefs.button = make("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -124), Size = UDim2.new(0, 32, 0, 32), BackgroundColor3 = Color3.fromRGB(70, 50, 110), Text = "⚙", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 30 }, gui)
round(prefs.button, 8)
prefs.panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.9, 0, 0, 480), BackgroundColor3 = PANEL, BackgroundTransparency = 0.03, Visible = false, Active = true, ZIndex = 40 }, gui)
round(prefs.panel, 14)
make("UIStroke", { Color = GOLD, Thickness = 2 }, prefs.panel)
make("UISizeConstraint", { MaxSize = Vector2.new(460, 480) }, prefs.panel)
prefs.scale = make("UIScale", {}, prefs.panel) -- (set as it opens: a landscape phone is shorter than the panel)
text(prefs.panel, { Position = UDim2.new(0, 18, 0, 10), Size = UDim2.new(0.6, 0, 0, 30), Text = "SETTINGS", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
prefs.close = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.new(0, 36, 0, 30), BackgroundColor3 = Color3.fromRGB(110, 50, 70), Text = "X", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 41 }, prefs.panel)
round(prefs.close, 8)
prefs.rows = {}
-- One row: its name (and a note under it), what it's set to, and its buttons (each { label, function }).
function prefs.row(order, name, note, buttons)
	local y = 52 + (order - 1) * 60
	text(prefs.panel, { Position = UDim2.new(0, 18, 0, y), Size = UDim2.new(0.5, -18, 0, 24), Text = name, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
	if note then
		text(prefs.panel, { Position = UDim2.new(0, 18, 0, y + 24), Size = UDim2.new(0.55, -18, 0, 16), Text = note, TextColor3 = Color3.fromRGB(170, 160, 190), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41 })
	end
	local value = text(prefs.panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18 - #buttons * 46, 0, y + 4), Size = UDim2.new(0, 110, 0, 26), Text = "", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, ZIndex = 41 })
	for i, b in ipairs(buttons) do
		local btn = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18 - (#buttons - i) * 46, 0, y), Size = UDim2.new(0, 40, 0, 34), BackgroundColor3 = Color3.fromRGB(90, 70, 150), Text = b[1], Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 41 }, prefs.panel)
		round(btn, 8)
		btn.Activated:Connect(function()
			b[2]()
			prefs.apply()
			prefs.refresh()
			prefs.send()
			playSound("pickup", 1.8)
		end)
	end
	table.insert(prefs.rows, value)
	return value
end
local function prefStep(key, by)
	return function() prefs[key] = math.clamp(math.floor((prefs[key] + by) * 10 + 0.5) / 10, 0, 1) end
end
prefs.musicValue = prefs.row(1, "Music", nil, { { "−", prefStep("music", -0.1) }, { "+", prefStep("music", 0.1) } })
prefs.sfxValue = prefs.row(2, "Sound effects", nil, { { "−", prefStep("sfx", -0.1) }, { "+", prefStep("sfx", 0.1) } })
prefs.qualityValue = prefs.row(3, "Effects", "Auto lightens them when frames drop", { { ">", function() prefs.quality = (prefs.quality + 1) % 4 end } })
prefs.calmValue = prefs.row(4, "Calmer effects", "Fewer screen flashes, less shaking", { { ">", function() prefs.calm = not prefs.calm end } })
prefs.shakeValue = prefs.row(5, "Screen shake", nil, { { ">", function() prefs.shake = (prefs.shake + 2) % 3 end } })
prefs.assistValue = prefs.row(6, "Aim assist", "Touch and pad aim snap to enemies", { { ">", function() prefs.assist = not prefs.assist end } })
function prefs.refresh()
	prefs.musicValue.Text = math.floor(prefs.music * 100 + 0.5) .. "%"
	prefs.sfxValue.Text = math.floor(prefs.sfx * 100 + 0.5) .. "%"
	prefs.qualityValue.Text = ({ [0] = "AUTO", "LOW", "MEDIUM", "HIGH" })[prefs.quality]
	prefs.calmValue.Text = prefs.calm and "ON" or "OFF"
	prefs.assistValue.Text = prefs.assist and "ON" or "OFF"
	prefs.shakeValue.Text = ({ [0] = "OFF", "LOW", "FULL" })[prefs.shake]
end
-- Off to the server once the clicking stops.
function prefs.send()
	prefs.sendAt = os.clock()
	task.delay(0.8, function()
		if os.clock() - prefs.sendAt < 0.75 then return end
		remotes:WaitForChild("Prefs"):FireServer({ music = prefs.music, sfx = prefs.sfx, quality = prefs.quality, calm = prefs.calm, assist = prefs.assist, shake = prefs.shake })
	end)
end
-- The saved settings, when your progress loads.
function prefs.load()
	local ok, saved = pcall(function() return game:GetService("HttpService"):JSONDecode(player:GetAttribute("Prefs") or "") end)
	if not ok or type(saved) ~= "table" then return end
	prefs.music = tonumber(saved.music) or prefs.music
	prefs.sfx = tonumber(saved.sfx) or prefs.sfx
	prefs.quality = tonumber(saved.quality) or prefs.quality
	prefs.calm = saved.calm == true
	prefs.assist = saved.assist ~= false
	prefs.shake = math.clamp(math.floor(tonumber(saved.shake) or 2), 0, 2)
	prefs.apply()
	prefs.refresh()
end
player:GetAttributeChangedSignal("Prefs"):Connect(function()
	if not prefs.panel.Visible then prefs.load() end -- (not while you're changing them)
end)
prefs.load()
prefs.refresh()
-- Leave run, with a second press to be sure (and what it'll mean).
prefs.leave = make("TextButton", { Position = UDim2.new(0, 18, 0, 416), Size = UDim2.new(1, -36, 0, 50), BackgroundColor3 = Color3.fromRGB(120, 34, 44), TextColor3 = WHITE,
	Font = Enum.Font.GothamBlack, TextSize = 15, TextWrapped = true, Text = "LEAVE RUN", Visible = false }, prefs.panel)
round(prefs.leave, 8)
function prefs.leaveReset()
	prefs.leaveArmed = false
	prefs.leave.Text = "LEAVE RUN"
end
prefs.leave.Activated:Connect(function()
	if prefs.leaveArmed then
		prefs.leaveReset()
		remotes:WaitForChild("LeaveRun"):FireServer()
		prefs.toggle(false)
		return
	end
	prefs.leaveArmed = true
	local floor = gameState:GetAttribute("Floor") or 1
	local saved = player:GetAttribute("SavedFloor")
	prefs.leave.Text = (gameState:GetAttribute("RunMode") == "daily" and "SURE? A daily can't be continued." or saved == floor and "SURE? You'll continue from the start of this floor."
		or saved and ("SURE? This run isn't saved, but your save on floor " .. saved .. " stays.")
		or player:GetAttribute("SavedNewer") and "SURE? This run isn't saved, but your newer save is safe."
		or "SURE? This run isn't saved yet.") .. " Leaving in a fight costs half this run's souls."
	task.delay(5, function()
		if prefs.leaveArmed then prefs.leaveReset() end
	end)
end)
function prefs.toggle(on)
	prefs.panel.Visible = on
	if on then
		prefs.scale.Scale = math.min(1, (camera.ViewportSize.Y - 20) / 480)
		prefs.leave.Visible = player:GetAttribute("InRun") == true
		prefs.leaveReset()
		book.toggle(false)
		wardrobe.toggle(false)
		prefs.refresh()
	end
end
prefs.button.Activated:Connect(function() prefs.toggle(not prefs.panel.Visible) playSound("pickup", 1.8) end)
prefs.close.Activated:Connect(function() prefs.toggle(false) end)

-- Controllers and the menus: View (Back) opens the settings; in the lobby LB opens the GUNS book and RB STYLE (in a
-- run those two are ward and reload); R3 turns the music on or off; B closes whichever menu is open. A menu opened
-- this way selects its first button (not its X), so the D-pad moves between buttons and A presses one.
function pad.focus(panel, skip)
	if not pad.active then return end
	local first, firstAt
	for _, d in ipairs(panel:GetDescendants()) do
		if d:IsA("GuiButton") and d ~= skip then
			local shown, up = true, d
			while up and up ~= panel do
				if up:IsA("GuiObject") and not up.Visible then shown = false break end
				up = up.Parent
			end
			local at = d.AbsolutePosition
			if shown and (not firstAt or at.Y < firstAt.Y - 4 or (math.abs(at.Y - firstAt.Y) <= 4 and at.X < firstAt.X)) then first, firstAt = d, at end
		end
	end
	GuiService.SelectedObject = first
end
function pad.closeMenus()
	if prefs.panel.Visible then prefs.toggle(false) elseif book.open then book.toggle(false) elseif wardrobe.open then wardrobe.toggle(false) end
	local sel = GuiService.SelectedObject
	if sel and (sel:IsDescendantOf(prefs.panel) or sel:IsDescendantOf(book.panel) or sel:IsDescendantOf(wardrobe.panel)) then GuiService.SelectedObject = nil end
end
UserInputService.InputBegan:Connect(function(input)
	local k = input.KeyCode
	local lobby = not player:GetAttribute("InRun") and not belt.panelOpen
	if k == Enum.KeyCode.ButtonSelect then
		if prefs.panel.Visible then pad.closeMenus() else
			prefs.toggle(true)
			pad.focus(prefs.panel, prefs.close)
		end
	elseif k == Enum.KeyCode.ButtonL1 and lobby then
		if book.open then pad.closeMenus() else
			prefs.toggle(false)
			wardrobe.toggle(false)
			book.toggle(true)
			task.defer(pad.focus, book.panel, book.close) -- (once its tiles are laid out)
		end
	elseif k == Enum.KeyCode.ButtonR1 and lobby then
		if wardrobe.open then pad.closeMenus() else
			prefs.toggle(false)
			wardrobe.toggle(true)
			task.defer(pad.focus, wardrobe.panel, wardrobe.close)
		end
	elseif k == Enum.KeyCode.ButtonR3 then
		music.toggle()
	elseif k == Enum.KeyCode.ButtonB then
		pad.closeMenus()
	end
end)

-- Possession tip ----------------------------------------------------------------------------------
-- Until you've possessed something, a tip explains it at the first fight, then an arrow points at the first
-- weakened enemy and tells you what to do. (The server also keeps that enemy dazed longer.)
-- Test switch: the workspace attribute EnterTestNewPlayer = true shows it even if you've possessed before.
-- (fight: fight rooms started this run; lesson: the one a tip was last taught in, so it's one lesson a room. The rest
-- are for the roll and ward tips and the lobby's guide, below.)
local tip = { stage = "intro", guide = false, welcomed = false, fight = 0, lesson = 0, rolled = false, warded = false, leapt = false, spirited = false, shielded = false, tabled = false, arrived = true, atForge = false }
-- Drawn on the screen (not a billboard) so walls never hide it; it's moved over the enemy every frame.
tip.arrow = make("Frame", { Name = "PossessTip", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.new(0, 200, 0, 66), BackgroundTransparency = 1, Visible = false, ZIndex = 6 }, gui)
tip.words = text(tip.arrow, { Size = UDim2.new(1, 0, 0, 30), Text = "GET CLOSE!", Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0, ZIndex = 6 })
tip.point = text(tip.arrow, { Position = UDim2.new(0, 0, 0, 30), Size = UDim2.new(1, 0, 0, 34), Text = "▼", Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(200, 140, 255), TextStrokeTransparency = 0, ZIndex = 6 })

function tip.learning()
	return testSwitch("EnterTestNewPlayer") == true or not Shared.hasPossessed(player:GetAttribute("Collected"))
end

-- (A possession tip whose turn comes once you're down or out of the run is skipped: see hud.showToast.)
function tip.inRun()
	return player:GetAttribute("InRun") == true and not player:GetAttribute("Down")
end

function tip.update(root)
	if tip.stage == "done" or not root then
		tip.arrow.Visible = false
		return
	end
	-- First possession: two follow-up tips about the body, then the tip is finished for good.
	local body = player:GetAttribute("Body") or ""
	if body ~= "" then
		tip.stage = "done"
		tip.arrow.Visible = false
		local def = Shared.ENEMIES[body]
		task.delay(1.7, function()
			-- (Not before "You possessed ...!" has been read: hud.possessedUntil, set by the possession's effect.)
			local left = hud.possessedUntil - os.clock()
			if left > 0 then task.wait(left) end
			if not tip.inRun() then return end
			hud.showToast("You have the " .. Shared.bareName(def.name) .. "'s attack now! Its body wears out over time.", PURPLE, 3.2, tip.inRun)
			task.delay(3.4, function()
				if not tip.inRun() then return end
				hud.showToast((touch.active and "Tap LEAVE" or ("Press " .. pad.key("Y", "E"))) .. " to jump out early: it hits enemies close by", PURPLE, 3.6, tip.inRun)
			end)
		end)
		return
	end
	if not tip.learning() then
		tip.stage = "done"
		tip.arrow.Visible = false
		return
	end
	-- (The nearest, but one a press would take first: a Graftvine graft in its longer reach, as the server picks.)
	local best, bestKey, reach
	for _, m in ipairs(enemyFolder:GetChildren()) do
		if m:FindFirstChild("Weak") and m:FindFirstChild("Core") then
			local d = ((m:GetPivot().Position - root.Position) * flat).Magnitude
			local ok = d < Shared.possessRange(player) + 1.5 or special.canGraft(m, root)
			local key = ok and d or d + 1000 -- (any in reach before any out of it)
			if not bestKey or key < bestKey then best, bestKey, reach = m, key, ok end
		end
	end
	if tip.stage == "intro" and not best and #enemyFolder:GetChildren() > 0 then
		tip.stage = "watch"
		tip.lesson = tip.fight
		hud.showToast("Tip: shoot an enemy until it glows purple, then you can take over its body!", PURPLE, 4, tip.inRun)
	end
	if best then
		-- Sits above the enemy's own "possess" tag and bobs up and down.
		local spot, onScreen = camera:WorldToViewportPoint(best.Core.Position + Vector3.new(0, (best:GetAttribute("Radius") or 2) + 8.6, 0))
		tip.arrow.Visible = onScreen
		tip.arrow.Position = UDim2.fromOffset(spot.X, spot.Y - math.abs(math.sin(os.clock() * 6)) * 8)
		tip.words.Text = reach and (touch.active and "TAP POSSESS!" or ("PRESS " .. pad.key("Y", "E") .. "!")) or "GET CLOSE!"
		tip.words.TextColor3 = reach and Color3.fromRGB(230, 190, 255) or WHITE
	else
		tip.arrow.Visible = false
	end
end
workspace:GetAttributeChangedSignal("EnterTestNewPlayer"):Connect(function()
	if tip.learning() then tip.stage = "intro" end
end)

-- Roll and ward tips ------------------------------------------------------------------------------
-- One lesson a fight room: possession in the first (above), rolling in the second (the first time you're hit
-- there, or 8 s in), and warding when it's needed (the first time you're down to your last heart in a fight with a
-- ward left, or else 6 s after the first boss's intro). Each shows once for good: the server keeps the ones you've
-- seen (your Tips attribute), told through the TipSeen remote. Then its phone button (or the wards line, for the
-- ward tip on a PC or controller) glows until you next press it. (Test switch EnterTestNewPlayer shows them again,
-- once a run.)
function tip.seen(id)
	if testSwitch("EnterTestNewPlayer") == true then return false end
	local tips = player:GetAttribute("Tips")
	-- (No Tips yet: the save hasn't loaded, so leave it for now.)
	return type(tips) ~= "string" or string.find("," .. tips .. ",", "," .. id .. ",", 1, true) ~= nil
end
-- In a fight you can be hurt in (the Flawless attribute is only set during one).
function tip.fighting()
	return player:GetAttribute("InRun") == true and not player:GetAttribute("Down") and player:GetAttribute("Flawless") ~= nil
end
function tip.show(id, words)
	tip.lesson = tip.fight
	hud.showToast(words, Color3.fromRGB(150, 210, 255), 4, function()
		-- (Its turn came after the fight, or once you're down or the run's over: skipped, and not kept as seen, so
		-- it's taught another time.)
		if not tip.fighting() then return false end
		hud.glow[id] = true
		local remote = remotes:FindFirstChild("TipSeen")
		if remote then remote:FireServer(id) end
		return true
	end)
end
function tip.roll()
	if tip.rolled or tip.fight ~= 2 or not tip.fighting() or tip.seen("roll") then return end
	tip.rolled = true
	tip.show("roll", touch.active and "Tap ROLL to dodge: bullets can't hit you mid-roll"
		or ("Press " .. pad.key("LT", "Space") .. " to roll: bullets can't hit you mid-roll"))
end
-- boss: the boss intro's fallback, so it doesn't need you to be low.
function tip.ward(boss)
	local hp, max, wards = player:GetAttribute("HP") or 0, player:GetAttribute("MaxHP") or 0, player:GetAttribute("Blanks") or 0
	local low = hp > 0 and hp <= 2 and max > 2 -- (as the red danger edge, see the HUD)
	local rollRoom = tip.fight == 2 and not tip.rolled and not tip.seen("roll") -- (kept for the roll tip)
	if tip.warded or wards < 1 or not (low or boss) or tip.lesson == tip.fight or rollRoom or not tip.fighting() or tip.seen("ward") then return end
	tip.warded = true
	local left = " (" .. wards .. " left)"
	tip.show("ward", touch.active and ("Tap WARD: all enemy bullets vanish!" .. left)
		or ("Press " .. pad.key("LB", "Q") .. " to ward: all enemy bullets vanish!" .. left))
end
-- Your first Graftvine leap (out of a body straight into your graft): what just happened, once for good. (Not
-- shown after the fight, nor kept as seen then; it has no button to glow.)
function tip.leap()
	if tip.leapt or tip.seen("leap") then return end
	tip.leapt = true
	hud.showToast("Vine leap! Leaving a body on purpose jumps you into your graft", Shared.ATTACKS.graft.color, 4, function()
		if not tip.fighting() then
			tip.leapt = false
			return false
		end
		local remote = remotes:FindFirstChild("TipSeen")
		if remote then remote:FireServer("leap") end
		return true
	end)
end
-- Your first possession paid for with spirit (not a free one, nor the kneeling mini boss): what it cost and how to fill
-- it, once for good, read safely inside the body. (Not kept as seen if its turn comes once you're down or out of the run.)
function tip.spirit()
	if tip.spirited or tip.seen("spirit") then return end
	tip.spirited = true
	hud.showToast("Taking a body costs " .. Shared.SPIRIT.cost .. " spirit ◆. Shoot enemies with your gun to fill it.", PURPLE, 4, function()
		if not tip.inRun() then
			tip.spirited = false
			return false
		end
		local remote = remotes:FindFirstChild("TipSeen")
		if remote then remote:FireServer("spirit") end
		return true
	end)
end
-- The first time one of your own shots is stopped by a shield (not stone), in a run: what to do about it, once for
-- good. (Not kept as seen if its turn comes once you're down or out of the run.)
function tip.shield()
	if tip.shielded or player:GetAttribute("InRun") ~= true or tip.seen("shield") then return end
	tip.shielded = true
	hud.showToast("Shields stop shots from the front. Shoot it from the side or back!", Color3.fromRGB(150, 210, 255), 4, function()
		if not tip.inRun() then
			tip.shielded = false
			return false
		end
		local remote = remotes:FindFirstChild("TipSeen")
		if remote then remote:FireServer("shield") end
		return true
	end)
end
-- The first time a table near you glows to be flipped (see Table flips), in a run: how to flip it, once for good, for
-- the way you're playing (key: the prompt's key or button). One lesson a room, as the ward tip: not in a room another
-- tip taught in, nor the roll tip's room while it's still to come, nor before the second fight while you're still
-- learning to possess. (Not kept as seen if its turn comes once you're down or out of the run.)
function tip.flipTable(key)
	if tip.tabled or player:GetAttribute("InRun") ~= true or tip.seen("table") then return end
	local rollRoom = tip.fight == 2 and not tip.rolled and not tip.seen("roll")
	if tip.lesson == tip.fight or rollRoom or (tip.learning() and tip.fight < 2) then return end
	tip.tabled = true
	tip.lesson = tip.fight
	local how = touch.active and "Tap a glowing table" or ("Press " .. key .. " at a glowing table")
	hud.showToast(how .. " to flip it for cover.", Color3.fromRGB(150, 210, 255), 4, function()
		if not tip.inRun() then
			tip.tabled = false
			return false
		end
		local remote = remotes:FindFirstChild("TipSeen")
		if remote then remote:FireServer("table") end
		return true
	end)
end

-- Table flips ---------------------------------------------------------------------------------------
-- A table's prompt (FlipPrompt, made in Props on the server) draws no Roblox bubble. While it's showing (Roblox shows
-- only the nearest of the prompts that share a key), that table gets one outline, on your screen only: sky blue, a
-- colour nothing else uses for a thing in the room (purple is a weak enemy, red and pink danger, gold loot, teal
-- souls), with a faint fill so it reads on a small screen. Over it sits a small key cap: F on a keyboard, the prompt's
-- button on a controller, TAP on a phone until your first flip by a tap this session (flipped). F and that button flip
-- it through Roblox as before; a mouse click never does (it shoots). On a phone a tap on the outlined table flips it: a
-- touch that starts on it (its box on screen, padded to at least MIN pixels) and not on a button, the move stick or the
-- aim ring where it rests, and lifts within HOLD seconds having moved under SLOP pixels. One that started in the aim
-- zone and drags or stays down aims instead, as it would have anywhere there. The tap presses the prompt, so the server
-- still decides (in reach, in the run, not down). The outline goes when the prompt hides or is gone (the table flipped,
-- broke or its room was cleared), when you're down and when you're out of the run. The first time it shows, the table
-- tip (tip.flipTable).
local flip = { prompts = {}, prompt = nil :: any, tap = nil :: any, tapFrom = Vector2.zero, tapPos = Vector2.zero, tapAt = 0, tapZone = false, flipped = false,
	HOLD = 0.4, SLOP = 20, PAD = 8, MIN = 80, COLOR = Color3.fromRGB(90, 205, 255) }
flip.glow = make("Highlight", { Name = "FlipGlow", FillColor = flip.COLOR, FillTransparency = 0.8, OutlineColor = flip.COLOR, OutlineTransparency = 0,
	DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = false }, fxFolder)
-- (ResetOnSpawn off, or entering a run, which respawns you, would destroy it.)
flip.cap = make("BillboardGui", { Name = "FlipKey", Size = UDim2.fromOffset(26, 26), StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0), AlwaysOnTop = true, LightInfluence = 0, Enabled = false,
	ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
flip.capBack = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = DARK, BackgroundTransparency = 0.35 }, flip.cap)
round(flip.capBack, 6)
make("UIStroke", { Color = flip.COLOR, Transparency = 0.3, Thickness = 1.5 }, flip.capBack)
flip.capKey = text(flip.capBack, { Size = UDim2.fromScale(1, 1), Text = "F", Font = Enum.Font.GothamBlack })
flip.capImage = make("ImageLabel", { Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), BackgroundTransparency = 1, Visible = false }, flip.capBack)
local promptService = game:GetService("ProximityPromptService")
promptService.PromptShown:Connect(function(prompt)
	if prompt.Name == "FlipPrompt" then flip.prompts[prompt] = true end
end)
promptService.PromptHidden:Connect(function(prompt)
	flip.prompts[prompt] = nil
end)

-- The prompt's key for words: "F", or a controller's button ("X").
function flip.keyName(prompt)
	if pad.active then return (prompt.GamepadKeyCode.Name:gsub("^Button", "")) end
	return prompt.KeyboardKeyCode.Name
end

-- The table's box on the screen (counted as a touch's Position is, from under the top bar), padded to a finger's width.
function flip.box(model)
	local cf, size = model:GetBoundingBox()
	local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
	for _, sx in ipairs({ -0.5, 0.5 }) do
		for _, sy in ipairs({ -0.5, 0.5 }) do
			for _, sz in ipairs({ -0.5, 0.5 }) do
				local p = camera:WorldToScreenPoint((cf * CFrame.new(size.X * sx, size.Y * sy, size.Z * sz)).Position)
				x1, y1, x2, y2 = math.min(x1, p.X), math.min(y1, p.Y), math.max(x2, p.X), math.max(y2, p.Y)
			end
		end
	end
	local mx, my = (x1 + x2) / 2, (y1 + y2) / 2
	local hx, hy = math.max((x2 - x1) / 2 + flip.PAD, flip.MIN / 2), math.max((y2 - y1) / 2 + flip.PAD, flip.MIN / 2)
	return mx - hx, my - hy, mx + hx, my + hy
end

-- Whether a screen point (as a touch's Position) is on one of the phone buttons, or on Roblox's move stick or jump
-- button: those never flip a table.
function flip.onControl(pos)
	local inset = GuiService:GetGuiInset()
	local function inside(g)
		if not (g and g:IsA("GuiObject") and g.Visible) then return false end
		local screen = g:FindFirstAncestorWhichIsA("ScreenGui")
		local at = g.AbsolutePosition - ((screen and screen.IgnoreGuiInset) and inset or Vector2.zero)
		return pos.X >= at.X and pos.Y >= at.Y and pos.X <= at.X + g.AbsoluteSize.X and pos.Y <= at.Y + g.AbsoluteSize.Y
	end
	if touch.ui.Visible then
		for _, b in ipairs({ touch.roll, touch.possess, touch.blank, touch.reload }) do
			if inside(b) then return true end
		end
	end
	local pads = player.PlayerGui:FindFirstChild("TouchGui")
	for _, name in ipairs({ "DynamicThumbstickFrame", "ThumbstickFrame", "JumpButton" }) do
		if pads and inside(pads:FindFirstChild(name, true)) then return true end
	end
	-- (And where Roblox's own stick takes a touch, should its frame not be found: the left 40% of the screen's lower two
	-- thirds, or its lower 40% held upright.)
	local view = camera.ViewportSize
	if view.X >= view.Y then return pos.X < view.X * 0.4 and pos.Y + inset.Y > view.Y / 3 end
	return pos.Y + inset.Y > view.Y * 0.6
end

-- A touch has started (inZone: in the aim zone, see touch.zone): true if it's on the outlined table, kept as a
-- possible tap. (Asked twice for the same touch, it stays the same tap.)
function touch.onTable(input, inZone)
	if flip.tap == input then
		flip.tapZone = flip.tapZone or inZone
		return true
	end
	local top = flip.prompt and flip.prompt.Parent
	if not (top and top.Parent) or flip.tap or not touch.active then return false end
	local pos = Vector2.new(input.Position.X, input.Position.Y)
	local x1, y1, x2, y2 = flip.box(top.Parent)
	if pos.X < x1 or pos.Y < y1 or pos.X > x2 or pos.Y > y2 or flip.onControl(pos) then return false end
	-- (Nor in the aim ring's own circle where it rests, touch.home: that aims at once, however big the table's box.)
	local size, home = touch.ui.AbsoluteSize, touch.home
	local rest = touch.ui.AbsolutePosition + Vector2.new(home.X.Scale * size.X + home.X.Offset, home.Y.Scale * size.Y + home.Y.Offset) - GuiService:GetGuiInset()
	if (pos - rest).Magnitude <= touch.ring.Size.X.Offset / 2 then return false end
	flip.tap, flip.tapFrom, flip.tapPos, flip.tapAt, flip.tapZone = input, pos, pos, os.clock(), inZone
	return true
end
-- Not a tap after all (it dragged, stayed down, or the table's outline moved on): if it started in the aim zone, it
-- aims from where it started, as any touch there does.
function flip.toAim()
	local input = flip.tap
	flip.tap = nil
	if input and flip.tapZone and not touch.input then
		touch.input = input
		touch.origin = flip.tapFrom
		touch.pos = flip.tapPos
	end
end
UserInputService.InputBegan:Connect(function(input, processed)
	-- (Outside the aim zone. A touch on a button or the zone itself comes here as processed.)
	if not processed and isStickInput(input) then touch.onTable(input, false) end
end)
UserInputService.InputChanged:Connect(function(input)
	local tap = flip.tap
	if tap and (input == tap or (tap.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
		flip.tapPos = Vector2.new(input.Position.X, input.Position.Y)
		if (flip.tapPos - flip.tapFrom).Magnitude > flip.SLOP then flip.toAim() end
	end
end)
UserInputService.InputEnded:Connect(function(input)
	local tap = flip.tap
	if not tap or not (input == tap or (input.UserInputType == tap.UserInputType and input.UserInputType == Enum.UserInputType.MouseButton1)) then return end
	flip.tap = nil
	local prompt = flip.prompt
	if prompt and prompt.Parent and os.clock() - flip.tapAt <= flip.HOLD then
		prompt:InputHoldBegin()
		prompt:InputHoldEnd()
		-- (The server takes a flipped table's prompt away: gone within 2 s of the tap, it flipped, and the TAP cap is done.)
		local at = os.clock()
		local conn
		conn = prompt.AncestryChanged:Connect(function()
			if prompt.Parent then return end
			conn:Disconnect()
			if os.clock() - at <= 2 then flip.flipped = true end
		end)
		task.delay(2.1, function() conn:Disconnect() end)
	end
end)

-- Every frame: which table is outlined (the nearest showing prompt's, while you're up and in the run), its key cap,
-- and a held tap that's become a hold.
function flip.tick()
	local root = getRoot()
	local best, bestD
	for prompt in pairs(flip.prompts) do
		local top = prompt.Parent
		if not (top and top:IsA("BasePart") and top.Parent and top.Parent.Parent) then
			flip.prompts[prompt] = nil -- (gone: flipped, broken or its room cleared)
		elseif root and prompt.Enabled then
			local d = (top.Position - root.Position).Magnitude
			if not bestD or d < bestD then best, bestD = prompt, d end
		end
	end
	if player:GetAttribute("InRun") ~= true or player:GetAttribute("Down") then best = nil end
	if best ~= flip.prompt then
		if flip.tap then flip.toAim() end
		flip.prompt = best
	end
	local model = best and best.Parent.Parent
	flip.glow.Adornee = model
	flip.glow.Enabled = model ~= nil
	flip.cap.Adornee = best and best.Parent
	flip.cap.Enabled = best ~= nil and not (touch.active and flip.flipped)
	if best then
		local key = flip.keyName(best)
		if touch.active then
			flip.capImage.Visible = false
			flip.capKey.Visible = true
			flip.capKey.Text = "TAP"
		else
			-- (A controller's button as Roblox draws it for that pad, or its name if there's no picture.)
			local image = ""
			if pad.active then
				local ok, got = pcall(function() return UserInputService:GetImageForKeyCode(best.GamepadKeyCode) end)
				image = ok and type(got) == "string" and got or ""
			end
			flip.capImage.Image = image
			flip.capImage.Visible = image ~= ""
			flip.capKey.Visible = image == ""
			flip.capKey.Text = key
		end
		tip.flipTable(key)
	end
	if flip.tap and os.clock() - flip.tapAt > flip.HOLD then flip.toAim() end
end
RunService.RenderStepped:Connect(function()
	stage.guard("table flipping", pcall(flip.tick))
end)

-- Every frame, the pip row (hud.spirit): yours only, in a run. A pip fills: it pops, with the soul sound pitched up. A
-- pip is spent (Spirit drops by a pip, which in a run only a possession does): that one flashes white and empties, and
-- if a body was taken with it, the spirit tip. held: hidden while a new player's free possessions last, and after them
-- until the first one paid for (or turned down for want of spirit), when it pops into view. Calmer effects: a smaller
-- shake and a fainter flash.
function hud.spiritUpdate(inRun)
	local s = hud.spirit
	if not inRun then
		s.last, s.held = nil, false
		s.frame.Visible = false
		return
	end
	local now = os.clock()
	local pips = Shared.spiritClamp(player:GetAttribute("Spirit"))
	local body = player:GetAttribute("Body") or ""
	if (player:GetAttribute("SpiritFree") or 0) > 0 then s.held = true end
	local last = s.last
	if last == nil then
		last, s.since, s.lastBody = pips, now, body -- (a run's first moment: its starting pip isn't a fill)
	end
	local whole, was = math.floor(pips + Shared.SPIRIT.near), math.floor(last + Shared.SPIRIT.near) -- (as Shared.spiritPip counts full)
	local spent = pips <= last - Shared.SPIRIT.cost + 0.02
	if spent then
		s.dropAt = now
		local p = s.pips[math.clamp(was, 1, #s.pips)]
		p.flash.TextTransparency = prefs.calm and 0.5 or 0
		TweenService:Create(p.flash, TweenInfo.new(prefs.calm and 0.25 or 0.4), { TextTransparency = 1 }):Play()
	elseif whole > was and now - s.since > 0.5 and not s.held then
		for k = was + 1, math.min(whole, #s.pips) do
			s.pips[k].scale.Scale = 1
			TweenService:Create(s.pips[k].scale, TweenInfo.new(0.075, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { Scale = 1.3 }):Play()
		end
		playSound("soul", 3)
	end
	s.last = pips
	-- (Paid for: spent with a body on, or a body taken just after. A Graftvine leap goes from one body to the next at once.)
	local entered = body ~= "" and s.lastBody == ""
	s.lastBody = body
	if (spent and body ~= "") or (entered and now - s.dropAt < 0.5) then
		s.dropAt = -10
		if s.held then
			s.held = false
			for _, p in ipairs(s.pips) do
				p.scale.Scale = 1
				TweenService:Create(p.scale, TweenInfo.new(0.075, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { Scale = 1.3 }):Play()
			end
		end
		tip.spirit()
	end
	s.frame.Visible = not s.held
	local shaking = now < s.shakeUntil
	-- (On a phone, 40 px left: on a 667 by 375 screen the plate then ends 12 px short of the aim ring's label and 20 px
	-- short of the ring itself, and sits 42 px above the phone's body panel.)
	s.frame.Position = UDim2.new(0.5, (touch.active and -40 or 0) + (shaking and math.sin(now * 70) * (prefs.calm and 1.5 or 4) or 0), 1, -124)
	for k, p in ipairs(s.pips) do
		local full = Shared.spiritPip(pips, k)
		p.clip.Size = UDim2.new(1, 0, full, 0)
		p.fill.TextColor3 = shaking and RED or full >= 1 and PURPLE or Color3.fromRGB(150, 95, 210)
		p.back.TextColor3 = shaking and Color3.fromRGB(90, 20, 35) or Color3.fromRGB(40, 30, 55)
		p.edge.Color = shaking and RED or Color3.fromRGB(235, 225, 255)
	end
end
FxRemote.OnClientEvent:Connect(function(kind, a, _b, c, d)
	if kind == "runstart" then
		tip.fight, tip.lesson, tip.rolled, tip.warded = 0, 0, false, false
	elseif player:GetAttribute("InRun") ~= true then
		return -- (not when watching someone else's run)
	elseif kind == "graftleap" and c == player.UserId and d == "leap" then
		tip.leap()
	elseif kind == "doors" and a == true then
		-- A fight starts (the boss's too).
		tip.fight += 1
		local n = tip.fight
		if n == 2 then
			task.delay(8, function()
				if tip.fight == n then tip.roll() end
			end)
		end
		task.defer(tip.ward, false) -- (still low from the room before)
	elseif kind == "hurt" or kind == "bodyhit" then
		tip.roll()
	elseif kind == "boss" then
		task.delay(6, function() tip.ward(true) end) -- (after the intro's banner)
	end
end)
player:GetAttributeChangedSignal("HP"):Connect(function() tip.ward(false) end)

-- Start here: until you've been down once, a welcome when you arrive, a glowing line from you to the crypt portal
-- and START HERE over it, so a new player is in a run within moments. (Test switch EnterTestNewPlayer shows it too.)
function tip.newcomer()
	if testSwitch("EnterTestNewPlayer") == true then return true end
	local collected = player:GetAttribute("Collected")
	-- (Not until the save has loaded; and anyone with anything collected has played before, "ran" or not.)
	return collected == ""
end
-- After that, each time you arrive, until the returning player's guide is done for good (you own a gun the Soul Forge
-- sells, any of Shared.GUN_SHOP's; or you've stood at the Forge while the line led there, kept as the "forge" tip; or
-- you've beaten the first floor's boss): with enough souls for the cheapest gun, the line leads to the Forge
-- ("forge"; once you're there, on to the portal for the rest of this visit, "portal"); short of it, a welcome back
-- says how many more ("short").
function tip.lobbyMode(root)
	if tip.newcomer() then return "new" end
	local souls, collected = player:GetAttribute("Souls"), player:GetAttribute("Collected")
	if collected == nil or player:GetAttribute("Guns") == nil or type(souls) ~= "number" then return nil end
	for _, item in ipairs(Shared.GUN_SHOP) do
		if Shared.ownsGun(player, item.id) then return nil end
	end
	if tip.atForge then return "portal" end
	if tip.seen("forge") or Shared.beatFirstBoss(collected) then return nil end
	if souls < Shared.cheapestGun() then return "short" end
	if tip.guide and tip.guide.mode == "forge" and ((root.Position - Shared.FORGE) * flat).Magnitude < 18 then
		tip.atForge = true
		local remote = remotes:FindFirstChild("TipSeen")
		if remote then remote:FireServer("forge") end
		return "portal"
	end
	return "forge"
end
-- (A real arrival is joining or coming back from a run, so that's when the guide starts afresh and greets you; not a
-- respawn in the lobby, nor a change of mode while you're there.)
player:GetAttributeChangedSignal("InRun"):Connect(function()
	if player:GetAttribute("InRun") == true then tip.arrived, tip.atForge = true, false end
end)
function tip.lobby(root)
	local here = root ~= nil and Shared.inLobby(root.Position)
	local mode = here and not lob.watch.on and tip.lobbyMode(root) or nil
	local g = tip.guide
	if g and g.mode ~= mode then
		for _, thing in ipairs(g.things) do thing:Destroy() end
		tip.guide = false
		g = false
	end
	if not mode then return end
	if not g then
		local target = lob.model.Portals.Normal.Pad
		g = { things = {}, mode = mode }
		if mode == "forge" then
			target = make("Part", { Name = "ForgeGuide", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1,
				Size = Vector3.one, Position = Shared.FORGE + Vector3.new(0, 1, 0) }, workspace)
		end
		local from = make("Attachment", { Name = "GuideFrom", Position = Vector3.new(0, -2.6, 0) }, root)
		local to = make("Attachment", { Name = "GuideTo", Position = Vector3.new(0, 0.4, 0) }, target)
		g.beam = make("Beam", { Attachment0 = from, Attachment1 = to, Color = ColorSequence.new(GOLD), LightEmission = 1, LightInfluence = 0,
			Width0 = 1.1, Width1 = 1.6, FaceCamera = true, Segments = 24, Transparency = NumberSequence.new(0.25) }, from)
		g.sign = make("BillboardGui", { Name = "StartHere", Adornee = target, Size = UDim2.new(12, 0, 3, 0), StudsOffset = Vector3.new(0, 9, 0),
			LightInfluence = 0, MaxDistance = 400 }, gui)
		text(g.sign, { Size = UDim2.fromScale(1, 1), Text = mode == "forge" and "SOUL FORGE ▼" or "START HERE ▼", Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextStrokeTransparency = 0 })
		g.things = { from, to, g.sign }
		if mode == "forge" then table.insert(g.things, target) end
		tip.guide = g
		local arriving = tip.arrived
		tip.arrived = false
		if mode == "new" and not tip.welcomed then
			tip.welcomed = true
			hud.showBanner("WELCOME TO THE SPIRE OF SOULS", GOLD, 5, "Follow the gold line into the portal to start your first run")
		elseif arriving and mode == "forge" then
			hud.showBanner("YOU CAN BUY A GUN!", GOLD, 5, "Follow the gold line to the Soul Forge")
		elseif arriving and mode == "short" then
			hud.showBanner("WELCOME BACK", GOLD, 5, (player:GetAttribute("Souls") or 0) .. " / " .. Shared.cheapestGun() .. " souls for your first gun. Play a run to earn more!")
		end
	end
	-- (It breathes, and the sign bobs.)
	local k = (math.sin(os.clock() * 4) + 1) / 2
	g.beam.Transparency = NumberSequence.new(0.15 + 0.35 * k)
	g.sign.StudsOffset = Vector3.new(0, 9 + math.abs(math.sin(os.clock() * 3)) * 1.2, 0)
end

-- Finding your way --------------------------------------------------------------------------------
-- The higher floors are big, so a run shows a small map of the floor in the top-right corner (click or tap it for
-- a big one, and again to shrink it): cleared rooms filled in, rooms you've been in a little lighter, the rest dim,
-- your room outlined in gold, ★ on card rooms still to clear and ☠ on the boss room, and a dot for each of you.
-- Between fights, an arrow by your feet points along the corridors to the nearest room still to clear (the boss's,
-- once the rest are done). Cleared rooms come from the server (GState Cleared); the rooms you've been in are this
-- screen's own.
local nav = { floor = 0, visited = {}, boxes = {}, dots = {}, big = false, wasInRun = false, nextPaint = 0, bannerGone = -10, bounds = { minX = 0, maxX = 1, minZ = 0, maxZ = 1 } }
nav.frame = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 64), Size = UDim2.fromOffset(190, 190),
	BackgroundColor3 = Color3.fromRGB(14, 10, 22), BackgroundTransparency = 0.1, AutoButtonColor = false, Text = "", Visible = false, ZIndex = 3 }, gui)
round(nav.frame, 10)
make("UIStroke", { Color = Color3.fromRGB(150, 110, 220), Transparency = 0.3, Thickness = 2 }, nav.frame)
nav.map = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -6), Size = UDim2.fromScale(0.9, 0.82), BackgroundTransparency = 1, ZIndex = 3 }, nav.frame)
nav.title = text(nav.frame, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3), Size = UDim2.new(1, -10, 0, 14), Text = "", TextColor3 = Color3.fromRGB(200, 180, 240), ZIndex = 4 })
nav.frame.Activated:Connect(function()
	nav.big = not nav.big
	playSound("pickup", 1.6)
end)
-- On a controller, D-pad up does the same in a run (in the lobby it's for watching runs, see Watching).
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= Enum.KeyCode.DPadUp or not player:GetAttribute("InRun") or not nav.frame.Visible then return end
	nav.big = not nav.big
	playSound("pickup", 1.6)
end)
nav.arrow = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(120, 56), BackgroundTransparency = 1, Visible = false, ZIndex = 4 }, gui)
nav.arrowHead = text(nav.arrow, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.35), Size = UDim2.fromOffset(34, 34), Text = "▲",
	Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextStrokeTransparency = 0, ZIndex = 4 })
nav.arrowName = text(nav.arrow, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.62, 0), Size = UDim2.new(1, 0, 0, 16), Text = "",
	TextColor3 = GOLD, TextStrokeTransparency = 0.2, ZIndex = 4 })

-- Draws the floor's rooms and corridors (the secret ones stay off it).
function nav.build(floor)
	nav.map:ClearAllChildren()
	nav.boxes, nav.dots, nav.floor = {}, {}, floor
	local b = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for _, r in ipairs(Shared.ROOMS) do
		if r.floor == floor and r.kind ~= "secret" then
			b.minX, b.maxX = math.min(b.minX, r.x - r.w / 2 - 3), math.max(b.maxX, r.x + r.w / 2 + 3)
			b.minZ, b.maxZ = math.min(b.minZ, r.z - r.d / 2 - 3), math.max(b.maxZ, r.z + r.d / 2 + 3)
		end
	end
	nav.bounds = b
	make("UIAspectRatioConstraint", { AspectRatio = (b.maxX - b.minX) / (b.maxZ - b.minZ) }, nav.map)
	local function box(x1, z1, x2, z2)
		return make("Frame", { Position = nav.pos(math.min(x1, x2), math.min(z1, z2)), BorderSizePixel = 0, ZIndex = 3,
			Size = UDim2.fromScale(math.abs(x2 - x1) / (b.maxX - b.minX), math.abs(z2 - z1) / (b.maxZ - b.minZ)) }, nav.map)
	end
	for _, c in ipairs(Shared.CORRIDORS) do
		local r1, r2 = Shared.ROOM_BY_ID[c[1]], Shared.ROOM_BY_ID[c[3]]
		if r1.floor == floor and r1.kind ~= "secret" and r2.kind ~= "secret" then
			local a, d = Shared.doorSpot(r1, c[2]), Shared.doorSpot(r2, c[4])
			local wide = math.abs(a.X - d.X) > math.abs(a.Z - d.Z)
			local f = box(a.X - (wide and 0 or 2), a.Z - (wide and 2 or 0), d.X + (wide and 0 or 2), d.Z + (wide and 2 or 0))
			f.BackgroundColor3, f.BackgroundTransparency = Color3.fromRGB(90, 70, 130), 0.3
		end
	end
	for _, r in ipairs(Shared.ROOMS) do
		if r.floor == floor and r.kind ~= "secret" then
			local f = box(r.x - r.w / 2, r.z - r.d / 2, r.x + r.w / 2, r.z + r.d / 2)
			local stroke = make("UIStroke", { Thickness = 1.5 }, f)
			local mark = text(f, { Size = UDim2.fromScale(1, 1), Text = "", TextColor3 = GOLD, TextStrokeTransparency = 0.3, ZIndex = 4 })
			nav.boxes[r.id] = { room = r, frame = f, stroke = stroke, mark = mark }
		end
	end
end
function nav.pos(x, z)
	local b = nav.bounds
	return UDim2.fromScale((x - b.minX) / (b.maxX - b.minX), (z - b.minZ) / (b.maxZ - b.minZ))
end
function nav.isIn(list, id)
	return string.find("," .. list .. ",", "," .. id .. ",", 1, true) ~= nil
end

-- The way to the nearest room still to clear on this floor (the boss's once the rest are done), along the corridors
-- from the room you're in: the doorway to head for, and that room.
function nav.next(fromRoom, cleared)
	if not fromRoom then return nil end
	local links = {}
	for _, c in ipairs(Shared.CORRIDORS) do
		local r1, r2 = Shared.ROOM_BY_ID[c[1]], Shared.ROOM_BY_ID[c[3]]
		if r1.floor == fromRoom.floor and r1.kind ~= "secret" and r2.kind ~= "secret" then
			links[r1.id] = links[r1.id] or {}
			links[r2.id] = links[r2.id] or {}
			table.insert(links[r1.id], { to = r2, side = c[2], otherSide = c[4] })
			table.insert(links[r2.id], { to = r1, side = c[4], otherSide = c[2] })
		end
	end
	local function wanted(r, bossToo)
		if nav.isIn(cleared, r.id) or r == fromRoom then return false end
		return r.kind == "fight" or (bossToo and r.kind == "boss")
	end
	for _, bossToo in ipairs({ false, true }) do
		-- (Breadth first: the first wanted room found is the nearest by rooms passed through.)
		local first, queue, seen = {}, { fromRoom }, { [fromRoom.id] = true }
		while #queue > 0 do
			local r = table.remove(queue, 1)
			for _, link in ipairs(links[r.id] or {}) do
				if not seen[link.to.id] then
					seen[link.to.id] = true
					first[link.to.id] = first[r.id] or link
					if wanted(link.to, bossToo) then return first[link.to.id], link.to end
					table.insert(queue, link.to)
				end
			end
		end
	end
	return nil
end

function nav.update(root)
	local inRun = root ~= nil and player:GetAttribute("InRun") == true
	if inRun ~= nav.wasInRun then
		nav.wasInRun = inRun
		if inRun then nav.visited = {} end -- (a new run: nowhere visited yet)
		-- Roblox's player list sits in the same corner; it's back in the lobby.
		pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, not inRun) end)
	end
	nav.frame.Visible = inRun
	if not inRun then
		nav.arrow.Visible = false
		return
	end
	-- The floor you're on, not the party's: whoever climbs first sees the new floor while the rest catch up.
	local here = Shared.roomAt(root.Position, 2)
	local floor = here and here.floor or nav.floor or gameState:GetAttribute("Floor") or 1
	if floor ~= nav.floor then nav.build(floor) end
	if here then nav.visited[here.id] = true end
	local cleared = gameState:GetAttribute("Cleared") or ""
	-- The map: its size, and the rooms' colours a few times a second.
	-- (On phones it sits left of the button column, so a tap meant for WARD or POSSESS can't open it.)
	local small = touch.active and 120 or 190
	local side = nav.big and math.floor(math.min(camera.ViewportSize.X, camera.ViewportSize.Y) * 0.7) or small
	nav.frame.Size = UDim2.fromOffset(side, side)
	nav.frame.AnchorPoint = nav.big and Vector2.new(0.5, 0.5) or Vector2.new(1, 0)
	nav.frame.Position = nav.big and UDim2.fromScale(0.5, 0.5) or UDim2.new(1, touch.active and -128 or -16, 0, 64)
	local now = os.clock()
	if now >= nav.nextPaint then
		nav.nextPaint = now + 0.25
		nav.title.Text = Shared.FLOORS[floor] and Shared.FLOORS[floor].name or ""
		local cardRooms = gameState:GetAttribute("CardRooms") or ""
		for id, bx in pairs(nav.boxes) do
			local done = nav.isIn(cleared, id) and (bx.room.kind == "fight" or bx.room.kind == "boss")
			local been = nav.visited[id]
			-- (Cleared: bright and filled. Been in: mid. Not yet: dark, but its outline still shows the way.)
			bx.frame.BackgroundColor3 = done and Color3.fromRGB(150, 120, 215) or been and Color3.fromRGB(95, 72, 150) or Color3.fromRGB(52, 40, 82)
			bx.frame.BackgroundTransparency = done and 0 or been and 0.1 or 0.15
			bx.stroke.Color = bx.room == here and GOLD or Color3.fromRGB(175, 140, 240)
			bx.stroke.Transparency = bx.room == here and 0 or (been or done) and 0.15 or 0.35
			bx.stroke.Thickness = bx.room == here and 2.5 or 1.5
			if bx.room.kind == "boss" then
				bx.mark.Text, bx.mark.TextColor3 = "☠", done and Color3.fromRGB(150, 140, 170) or RED
			elseif nav.isIn(cardRooms, id) and not done then
				bx.mark.Text, bx.mark.TextColor3 = "★", GOLD
			else
				bx.mark.Text = ""
			end
			bx.mark.TextSize = nav.big and 28 or 14
		end
	end
	-- Dots for everyone in the run: you in gold and bigger.
	local used = 0
	for _, p in ipairs(Players:GetPlayers()) do
		local r = p:GetAttribute("InRun") and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r and Shared.floorAt(r.Position) == floor then
			used += 1
			local d = nav.dots[used]
			if not d then
				d = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 5 }, nav.map)
				round(d, 20)
				nav.dots[used] = d
			end
			d.Visible = true
			d.Position = nav.pos(r.Position.X, r.Position.Z)
			local size = (p == player and 9 or 7) * (nav.big and 2 or 1)
			d.Size = UDim2.fromOffset(size, size)
			d.BackgroundColor3 = p == player and GOLD or p:GetAttribute("Down") and GHOST or WHITE
		end
	end
	for i = used + 1, #nav.dots do nav.dots[i].Visible = false end
	-- The arrow: only between fights (no enemies about, no cards to pick), from the room you're in or last were in.
	local from = here or currentRoom
	local link, target
	if #enemyFolder:GetChildren() == 0 and not cards.open then link, target = nav.next(from, cleared) end
	if not link then
		nav.arrow.Visible = false
		return
	end
	-- Head for this room's doorway into the corridor, then (once there) the far end of it.
	local door = Shared.doorSpot(from, link.side)
	if ((door - root.Position) * flat).Magnitude < 7 then door = Shared.doorSpot(link.to, link.otherSide) end
	local me = camera:WorldToViewportPoint(root.Position)
	local there = camera:WorldToViewportPoint(Vector3.new(door.X, root.Position.Y, door.Z))
	local dir = Vector2.new(there.X - me.X, there.Y - me.Y)
	if dir.Magnitude < 1 then
		nav.arrow.Visible = false
		return
	end
	dir = dir.Unit
	-- (Not where a big banner's words are: the room's name would print through them, which happens on phones and
	-- small windows. It fades back in after. The test leaves the arrow's bob out, so it can't blink at the edge.)
	if hud.banner.Visible then
		local origin, b, s = gui.AbsolutePosition, hud.banner, hud.sub
		local left, top = b.AbsolutePosition.X - origin.X, b.AbsolutePosition.Y - origin.Y
		local right, bottom = left + b.AbsoluteSize.X, s.AbsolutePosition.Y - origin.Y + s.AbsoluteSize.Y
		local ax, ay = me.X + dir.X * 78, me.Y + dir.Y * 78
		if ax + 72 > left and ax - 72 < right and ay + 40 > top and ay - 40 < bottom then
			nav.bannerGone = now
			nav.arrow.Visible = false
			return
		end
	end
	local fade = 1 - math.clamp((now - nav.bannerGone) / 0.4, 0, 1)
	nav.arrowHead.TextTransparency, nav.arrowHead.TextStrokeTransparency = fade, fade
	nav.arrowName.TextTransparency, nav.arrowName.TextStrokeTransparency = fade, 0.2 + 0.8 * fade
	local reach = 78 + math.sin(now * 5) * 6
	nav.arrow.Visible = true
	nav.arrow.Position = UDim2.fromOffset(me.X + dir.X * reach, me.Y + dir.Y * reach)
	nav.arrowHead.Rotation = math.deg(math.atan2(dir.Y, dir.X)) + 90
	nav.arrowName.Text = (gameState:GetAttribute("RoomName_" .. target.id) or target.name) .. (target.kind == "boss" and "  ☠" or "")
end

-- Lobby: portal labels, the daily board, moonlight, and watching a run ------------------------------
lob.model = placeChild(workspace, "Lobby")
lob.hintRun = hud.hint.Text
player.CameraMinZoomDistance = 6
player.CameraMaxZoomDistance = 30
-- Moonlit graveyard vs the dungeon vs the daylit garden at the top (a floor with daylight in Shared.FLOORS): the
-- lighting changes with where the camera is (on this screen only). The lobby and the garden each change some of the
-- dungeon's settings; the rest stay the dungeon's.
lob.dungeonLight = {}
for _, k in ipairs({ "Ambient", "OutdoorAmbient", "FogColor", "FogStart", "FogEnd", "ClockTime", "Brightness" }) do lob.dungeonLight[k] = game.Lighting[k] end
-- (The fog starts close enough to hide where the world ends, and is a misty blue, so the dead forest and hills
-- stand out against it as dark shapes.)
lob.lobbyLight = { Ambient = Color3.fromRGB(130, 140, 190), OutdoorAmbient = Color3.fromRGB(130, 140, 190), FogColor = Color3.fromRGB(46, 52, 84), FogStart = 90, FogEnd = 420 }
-- (Early morning: a low warm sun that throws long shadows off the hedges, bright pale ambient, and a soft golden haze
-- far off.)
lob.gardenLight = { Ambient = Color3.fromRGB(150, 150, 142), OutdoorAmbient = Color3.fromRGB(175, 172, 160), FogColor = Color3.fromRGB(235, 222, 200), FogStart = 140, FogEnd = 600, ClockTime = 7.4, Brightness = 2.2 }
function lob.setLighting(pos)
	local mode = Shared.inLobby(pos) and "lobby" or Shared.FLOORS[Shared.floorAt(pos)].daylight and "garden" or "dungeon"
	if mode == lob.lit then return end
	lob.lit = mode
	local over = mode == "lobby" and lob.lobbyLight or mode == "garden" and lob.gardenLight or {}
	for k, v in pairs(lob.dungeonLight) do
		local want = over[k]
		if want == nil then want = v end
		game.Lighting[k] = want
	end
end

-- Watching: follow someone who's down in the dungeon.
lob.watchBtn = make("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -16), Size = UDim2.new(0, 230, 0, 46), BackgroundColor3 = Color3.fromRGB(70, 50, 110), Text = "👁  WATCH A RUN", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, Visible = false, ZIndex = 6 }, gui)
round(lob.watchBtn, 12)
make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10) }, lob.watchBtn)
lob.watchBar = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.new(0, 440, 0, 46), BackgroundColor3 = PANEL, BackgroundTransparency = 0.15, Visible = false, ZIndex = 6 }, gui)
round(lob.watchBar, 12)
lob.watchName = text(lob.watchBar, { Position = UDim2.new(0, 56, 0, 6), Size = UDim2.new(1, -212, 1, -12), Text = "", ZIndex = 7 })
local function watchButton(label, x, w)
	local b = make("TextButton", { Position = UDim2.new(0, x, 0, 4), Size = UDim2.new(0, w, 1, -8), BackgroundColor3 = Color3.fromRGB(70, 50, 110), Text = label, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, ZIndex = 7 }, lob.watchBar)
	round(b, 8)
	return b
end
lob.prevBtn = watchButton("◀", 6, 44)
lob.nextBtn = watchButton("▶", 440 - 150, 44)
lob.backBtn = watchButton("BACK", 440 - 100, 94)

-- Inviting friends: standing alone in a portal circle shows an invite button (D-pad down on a controller).
-- (Test switch: the workspace attribute EnterTestInvite shows it in Studio, where invites can't be sent.)
lob.inviteBtn = make("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -72), Size = UDim2.new(0, 230, 0, 46), BackgroundColor3 = Color3.fromRGB(50, 120, 90), Text = "✉  INVITE A FRIEND", Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, Visible = false, ZIndex = 6 }, gui)
round(lob.inviteBtn, 12)
make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10) }, lob.inviteBtn)
lob.canInvite = false
task.spawn(function()
	local ok, can = pcall(function() return game:GetService("SocialService"):CanSendGameInviteAsync(player) end)
	lob.canInvite = ok and can == true
end)
function lob.invite()
	pcall(function() game:GetService("SocialService"):PromptGameInvite(player) end)
end
lob.inviteBtn.Activated:Connect(lob.invite)
-- Who can be watched: { name, root } for each runner, or for each of the phantom crew (the bots that play a
-- run while nobody else is down there).
function lob.watchTargets()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p:GetAttribute("InRun") and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
			table.insert(list, { name = p.DisplayName, root = p.Character.HumanoidRootPart })
		end
	end
	local crew = workspace:FindFirstChild("Phantoms")
	for _, m in ipairs(crew and crew:GetChildren() or {}) do
		if m.PrimaryPart then table.insert(list, { name = m.Name .. " (phantom)", root = m.PrimaryPart, phantom = true }) end
	end
	return list
end
function lob.watchTarget()
	local list = lob.watchTargets()
	if #list == 0 then return nil end
	lob.watch.index = (lob.watch.index - 1) % #list + 1
	local t = list[lob.watch.index]
	lob.watchName.Text = "WATCHING " .. string.upper(t.name) .. (#list > 1 and ("  (" .. lob.watch.index .. "/" .. #list .. ")") or "")
	return t.root
end
-- Starts watching a random runner (from the button or the scrying mirror).
function lob.startWatch()
	-- (Once a second at most: a controller's X at the mirror can arrive both as the prompt and as the button.)
	if os.clock() - lob.watch.startedAt < 1 then return end
	lob.watch.startedAt = os.clock()
	local list = lob.watchTargets()
	if #list == 0 or list[1].phantom then
		-- Nobody real down on this server: a run on another server comes before the phantom crew (off there to watch
		-- the one the mirror is showing).
		local runs = lob.remoteRuns()
		local run = #runs > 0 and lob.shownRun(runs)
		if run and run.watch and not player:GetAttribute("Watcher") then
			remotes:WaitForChild("WatchFar"):FireServer(run.id)
			return
		end
	end
	if #list == 0 then
		hud.showToast("Nobody is down in the crypt right now", Color3.fromRGB(200, 180, 255), 2.5)
		return
	end
	lob.watch.on, lob.watch.index = true, math.random(#list)
end
-- Stops watching. Someone sent here to watch (a Watcher) goes back to their lobby instead.
function lob.stopWatch()
	if player:GetAttribute("Watcher") then
		if lob.watch.leaving then return end
		lob.watch.leaving = true
		hud.loadingScreen("Back to the graveyard...")
		remotes:WaitForChild("WatchLeave"):FireServer()
		task.delay(10, function() lob.watch.leaving = false end)
		return
	end
	lob.watch.on = false
end
-- Runs on other servers, from their summaries (the GState attribute RemoteRuns), and which one the mirror shows.
function lob.remoteRuns()
	local remote = gameState:GetAttribute("RemoteRuns") or ""
	if remote == "" then return {} end
	local ok, runs = pcall(function() return game:GetService("HttpService"):JSONDecode(remote) end)
	return ok and type(runs) == "table" and runs or {}
end
function lob.shownRun(runs)
	return runs[math.floor(os.clock() / 8) % #runs + 1]
end
lob.watchBtn.Activated:Connect(lob.startWatch)
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
	if prompt.Name == "WatchPrompt" then lob.startWatch() end
end)

-- The scrying mirror: a live map of the run, drawn from the room list, with dots for runners and enemies.
-- Every floor has the Crypt's shape for now, so it draws the Crypt and shows whichever floor the run is on.
lob.mirror = lob.model.Decor:FindFirstChild("ScryingMirror")
lob.mirrorGui = lob.mirror and lob.mirror.Glass:FindFirstChild("Gui")
if lob.mirrorGui then
	-- Drawn again whenever the run moves up a floor (the secret rooms stay off it).
	function lob.buildMirror(floor)
		local map = lob.mirrorGui.Map
		map:ClearAllChildren()
		map.ClipsDescendants = true
		lob.dots = {}
		lob.mirrorFloor = floor
		local b = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
		for _, r in ipairs(Shared.ROOMS) do
			if r.floor ~= floor or r.kind == "secret" then continue end
			b.minX, b.maxX = math.min(b.minX, r.x - r.w / 2 - 4), math.max(b.maxX, r.x + r.w / 2 + 4)
			b.minZ, b.maxZ = math.min(b.minZ, r.z - r.d / 2 - 4), math.max(b.maxZ, r.z + r.d / 2 + 4)
		end
		lob.mapBounds = b
		-- Keep the map's shape: fit it inside the frame without stretching.
		make("UIAspectRatioConstraint", { AspectRatio = (b.maxX - b.minX) / (b.maxZ - b.minZ) }, map)
		local function box(x1, z1, x2, z2, color, transparency)
			local f = make("Frame", {
				Position = lob.mapPos(math.min(x1, x2), math.min(z1, z2)),
				Size = UDim2.fromScale(math.abs(x2 - x1) / (b.maxX - b.minX), math.abs(z2 - z1) / (b.maxZ - b.minZ)),
				BackgroundColor3 = color, BackgroundTransparency = transparency, BorderSizePixel = 0,
			}, map)
			return f
		end
		for _, c in ipairs(Shared.CORRIDORS) do
			if Shared.ROOM_BY_ID[c[1]].floor ~= floor then continue end
			local a = Shared.doorSpot(Shared.ROOM_BY_ID[c[1]], c[2])
			local d = Shared.doorSpot(Shared.ROOM_BY_ID[c[3]], c[4])
			local wide = math.abs(a.X - d.X) > math.abs(a.Z - d.Z)
			box(a.X - (wide and 0 or 3), a.Z - (wide and 3 or 0), d.X + (wide and 0 or 3), d.Z + (wide and 3 or 0), Color3.fromRGB(80, 60, 120), 0.35)
		end
		for _, r in ipairs(Shared.ROOMS) do
			if r.floor ~= floor or r.kind == "secret" then continue end
			local f = box(r.x - r.w / 2, r.z - r.d / 2, r.x + r.w / 2, r.z + r.d / 2, Color3.fromRGB(70, 52, 110), 0.2)
			make("UIStroke", { Color = Color3.fromRGB(190, 140, 255), Transparency = 0.35, Thickness = 2 }, f)
		end
	end
	function lob.mapPos(x, z)
		local b = lob.mapBounds
		return UDim2.fromScale((x - b.minX) / (b.maxX - b.minX), (z - b.minZ) / (b.maxZ - b.minZ))
	end
	lob.buildMirror(gameState:GetAttribute("Floor") or 1)
end

-- Is a real run (not the phantom crew) going on this server?
function lob.localRun()
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("InRun") then return true end
	end
	return false
end
-- A run on another server, from its last summary (the GState attribute RemoteRuns; see the server's party.cast).
function lob.drawRemote(runs)
	local g = lob.mirrorGui
	local run = lob.shownRun(runs)
	local floor = math.clamp(tonumber(run.floor) or 1, 1, #Shared.FLOORS)
	if floor ~= lob.mirrorFloor then lob.buildMirror(floor) end
	local used = 0
	local function dot(x, z, color, size)
		used += 1
		local d = lob.dots[used]
		if not d then
			d = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 3 }, g.Map)
			round(d, 20)
			lob.dots[used] = d
		end
		d.Visible = true
		d.Position = lob.mapPos(x, z)
		d.Size = UDim2.fromOffset(size, size)
		d.BackgroundColor3 = color
	end
	for _, r in ipairs(type(run.r) == "table" and run.r or {}) do
		if tonumber(r[1]) and tonumber(r[2]) then dot(r[1], r[2], r[3] == 1 and Color3.fromRGB(120, 255, 160) or GOLD, 12) end
	end
	for _, e in ipairs(type(run.e) == "table" and run.e or {}) do
		if tonumber(e[1]) and tonumber(e[2]) then
			dot(e[1], e[2], e[3] == 3 and Color3.fromRGB(190, 255, 120) or e[3] == 2 and PURPLE or RED, e[3] == 3 and 18 or 8)
		end
	end
	for i = used + 1, #lob.dots do lob.dots[i].Visible = false end
	local tier = Shared.DIFFICULTY[math.clamp(tonumber(run.tier) or 1, 1, #Shared.DIFFICULTY)]
	local mode = (run.mode == "daily" and "Daily: " or tier.id ~= "normal" and (tier.name .. ": ") or "") .. (floor > 1 and Shared.FLOORS[floor].name .. "  ·  " or "")
	local names = {}
	for _, n in ipairs(type(run.names) == "table" and run.names or {}) do table.insert(names, tostring(n)) end
	local extra = (run.boss or "") ~= "" and string.format("  ·  %s at %d%%", tostring(run.boss), tonumber(run.hp) or 0) or ((run.room or "") ~= "" and ("  ·  " .. tostring(run.room)) or "")
	g.Status.Text = (#runs > 1 and (#runs .. " groups below  ·  ") or "") .. mode .. table.concat(names, ", ") .. extra
	g.Hint.Text = not run.watch and "Step into a glowing circle to go down too"
		or pad.active and "Press X here, or D-pad up, to go and watch" or UserInputService.KeyboardEnabled and "Press F here, or WATCH A RUN, to go and watch"
		or "Tap here, or WATCH A RUN, to go and watch"
end

-- Moves the mirror's dots: gold for runners, red for enemies (bigger for the Keeper).
function lob.drawMirror()
	local g = lob.mirrorGui
	if not g then return end
	-- Runs on other servers (most runs, in the published game) come first, a few seconds each; the phantom crew or
	-- a run on this server shows when there are none.
	local remote = gameState:GetAttribute("RemoteRuns") or ""
	if remote ~= "" and not lob.localRun() then
		local ok, runs = pcall(function() return game:GetService("HttpService"):JSONDecode(remote) end)
		if ok and type(runs) == "table" and #runs > 0 then return lob.drawRemote(runs) end
	end
	local floor = gameState:GetAttribute("Floor") or 1
	if floor ~= lob.mirrorFloor then lob.buildMirror(floor) end
	local used = 0
	local function dot(pos, color, size)
		used += 1
		local d = lob.dots[used]
		if not d then
			d = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 3 }, g.Map)
			round(d, 20)
			lob.dots[used] = d
		end
		d.Visible = true
		d.Position = lob.mapPos(pos.X, pos.Z)
		d.Size = UDim2.fromOffset(size, size)
		d.BackgroundColor3 = color
	end
	local runnerNames, where = {}, nil
	for _, p in ipairs(Players:GetPlayers()) do
		local r = p:GetAttribute("InRun") and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r then
			dot(r.Position, p:GetAttribute("Down") and Color3.fromRGB(120, 255, 160) or GOLD, 12)
			table.insert(runnerNames, p.DisplayName)
			where = where or Shared.roomAt(r.Position, 4)
		end
	end
	local crew = workspace:FindFirstChild("Phantoms")
	for _, m in ipairs(crew and crew:GetChildren() or {}) do
		local r = m.PrimaryPart
		if r then
			dot(r.Position, m:GetAttribute("Down") and Color3.fromRGB(110, 100, 160) or Color3.fromRGB(200, 195, 255), 12)
			table.insert(runnerNames, m.Name)
			where = where or Shared.roomAt(r.Position, 4)
		end
	end
	for _, m in ipairs(enemyFolder:GetChildren()) do
		local def = Shared.ENEMIES[m:GetAttribute("Kind") or ""]
		local boss = def and def.boss
		dot(m:GetPivot().Position, boss and Color3.fromRGB(190, 255, 120) or (m:FindFirstChild("Weak") and PURPLE or RED), boss and 18 or 8)
	end
	for i = used + 1, #lob.dots do lob.dots[i].Visible = false end
	if #runnerNames == 0 then
		g.Status.Text = "The crypt is quiet..."
		g.Hint.Text = "Step into a glowing circle to go down"
	else
		local runMode = gameState:GetAttribute("RunMode")
		local tier = Shared.DIFFICULTY[gameState:GetAttribute("RunTier") or 1]
		local mode = (runMode == "daily" and "Daily: " or runMode == "phantom" and "Phantom crew: " or tier.id ~= "normal" and (tier.name .. ": ") or "") .. (floor > 1 and Shared.FLOORS[floor].name .. "  ·  " or "")
		local bossName = gameState:GetAttribute("BossName") or ""
		local extra = bossName ~= "" and string.format("  ·  " .. bossName .. " at %d%%", math.floor(100 * (gameState:GetAttribute("BossHP") or 0) / math.max(1, gameState:GetAttribute("BossMax") or 1))) or (where and ("  ·  " .. where.name) or "")
		g.Status.Text = mode .. table.concat(runnerNames, ", ") .. extra
		g.Hint.Text = pad.active and "Press X here, or D-pad up, to follow them"
			or UserInputService.KeyboardEnabled and "Press F here, or WATCH A RUN, to follow them" or "Tap here, or WATCH A RUN, to follow them"
	end
end
task.spawn(function()
	while true do
		local root = getRoot()
		if lob.mirror and root and (root.Position - lob.mirror.Glass.Position).Magnitude < 90 then
			pcall(lob.drawMirror)
		end
		task.wait(0.1)
	end
end)
lob.prevBtn.Activated:Connect(function() lob.watch.index -= 1 end)
lob.nextBtn.Activated:Connect(function() lob.watch.index += 1 end)
lob.backBtn.Activated:Connect(lob.stopWatch)
-- Controllers: D-pad up starts (or stops) watching, left and right switch who you follow, B stops. X at the mirror
-- starts watching too, even if Roblox's own prompt misses the press (players on Xbox found it did).
UserInputService.InputBegan:Connect(function(input)
	if player:GetAttribute("InRun") then return end
	local k = input.KeyCode
	local root = getRoot()
	if k == Enum.KeyCode.DPadUp then
		if lob.watch.on then lob.stopWatch() else lob.startWatch() end
	elseif k == Enum.KeyCode.ButtonX and not lob.watch.on and lob.mirror and root and (root.Position - lob.mirror.Glass.Position).Magnitude < 14 then
		lob.startWatch()
	elseif lob.watch.on and k == Enum.KeyCode.DPadLeft then
		lob.watch.index -= 1
	elseif lob.watch.on and k == Enum.KeyCode.DPadRight then
		lob.watch.index += 1
	elseif lob.watch.on and k == Enum.KeyCode.ButtonB then
		lob.stopWatch()
	elseif k == Enum.KeyCode.DPadDown and lob.inviteBtn.Visible then
		lob.invite()
	end
end)

-- Portal labels and the daily board, kept up to date a few times a second.
function lob.refresh()
	local d = Shared.daily(Shared.today())
	local active = gameState:GetAttribute("RunActive") == true
	local mode = gameState:GetAttribute("RunMode")
	for _, portal in ipairs(lob.model.Portals:GetChildren()) do
		local label = portal:FindFirstChild("Pad") and portal.Pad:FindFirstChild("Label")
		if label then
			local isDaily = portal.Name == "Daily"
			local tier = Shared.DIFFICULTY[gameState:GetAttribute(active and "RunTier" or "Tier") or 1]
			label.Title.RichText = true
			local continueFloor = not isDaily and gameState:GetAttribute("ContinueFloor") or 0
			local prompt = portal.Pad:FindFirstChild("ContinuePrompt")
			if prompt then
				local mine = player:GetAttribute("SavedFloor")
				prompt.Enabled = mine ~= nil
				if mine then prompt.ActionText = (continueFloor > 0 and gameState:GetAttribute("ContinueName") == player.DisplayName) and "Start a new run instead" or ("Continue: " .. Shared.FLOORS[mine].name) end
				-- (A saved run only a newer server can continue, SavedNewer: no Continue here, so standing on this pad
				-- says why, at most every 20 s.)
				local root = getRoot()
				if not mine and lob.newerTold and player:GetAttribute("InRun") ~= true and root
					and ((root.Position - portal.Pad.Position) * flat).Magnitude < Shared.PORTAL_RADIUS and os.clock() - lob.newerPadAt >= 20 then
					lob.newerPadAt = os.clock()
					hud.mustToast(lob.NEWER_WORDS, GOLD, 5)
				end
			end
			label.Title.Text = isDaily and ("DAILY: " .. string.upper(d.twist.name))
				or "INTO THE CRYPT" .. (tier.id ~= "normal" and string.format('  <font color="#%s">· %s</font>', tier.color:ToHex(), string.upper(tier.name)) or "")
			local cd = gameState:GetAttribute("Countdown" .. portal.Name) or 0
			local waiting = gameState:GetAttribute("Waiting" .. portal.Name) or 0
			if player:GetAttribute("SaveLoading") then
				-- (The portals won't take you till your save has loaded: standing on one says so, at most every 5 s.)
				label.Sub.Text = "Loading your save… one moment"
				local root = getRoot()
				if player:GetAttribute("InRun") ~= true and root and ((root.Position - portal.Pad.Position) * flat).Magnitude < Shared.PORTAL_RADIUS
					and os.clock() - lob.loadPadAt >= 5 then
					lob.loadPadAt = os.clock()
					hud.showToast("Your save is still loading. Step in again in a moment.", GOLD, 4)
				end
			elseif active then
				label.Sub.Text = mode == (isDaily and "daily" or "normal") and "A run is underway. Press WATCH to see it" or "Wait for the current run to finish"
			elseif cd > 0 then
				label.Sub.Text = "Going down in " .. cd .. "...  (" .. waiting .. (waiting == 1 and " player)" or " players)")
			elseif isDaily then
				label.Sub.Text = "Stand in the circle  ·  " .. (player:GetAttribute("DailyDone") and "beaten today" or player:GetAttribute("SaveLoading") and "loading your save…" or "reward waiting")
			elseif continueFloor > 0 then
				local who = gameState:GetAttribute("ContinueName") or ""
				label.Sub.Text = (who == player.DisplayName and "Stand in the circle to continue your run: " or "Stand in the circle with " .. who .. " to continue their run: ") .. Shared.FLOORS[continueFloor].name
			else
				label.Sub.Text = "Stand in the circle to go down  ·  Difficulty: " .. tier.name
			end
		end
	end
	local boardPart = lob.model.Decor:FindFirstChild("DailyBoard") and lob.model.Decor.DailyBoard:FindFirstChild("Board")
	local g = boardPart and boardPart:FindFirstChild("Gui")
	if g then
		g.Twist.Text = string.upper(d.twist.name)
		g.Desc.Text = d.twist.desc
		g.Setup.Text = "Everyone starts with the " .. Shared.ATTACKS[d.gun].name .. ". Same enemies for everyone today."
		local streak = player:GetAttribute("DailyStreak") or 0
		local done = player:GetAttribute("DailyDone") == true
		local nextStreak = done and streak or streak + 1
		g.Reward.Text = player:GetAttribute("SaveLoading") and "Reward: loading your save…" or done and "You've beaten today's daily. Come back tomorrow!" or ("Reward: " .. Shared.dailyReward(nextStreak) .. " souls" .. (nextStreak > 1 and (" (day " .. nextStreak .. " of your streak)") or ""))
		g.Streak.Text = player:GetAttribute("SaveLoading") and "Loading your save…" or "YOUR STREAK: " .. streak .. (streak == 1 and " DAY" or " DAYS")
		local clears = gameState:GetAttribute("DailyClearsDay") == d.day and gameState:GetAttribute("DailyClears") or ""
		g.Clears.Text = clears ~= "" and ("Beaten today: " .. clears) or "Nobody has beaten it yet today"
		local left = 86400 - os.time() % 86400
		g.Reset.Text = string.format("New challenge in %dh %02dm", left // 3600, (left % 3600) // 60)
	end
	local inRun = player:GetAttribute("InRun") == true
	if not player:GetAttribute("SavedNewer") then
		lob.newerTold = false
	elseif not inRun and not lob.newerTold then
		lob.newerTold, lob.newerPadAt = true, os.clock()
		hud.mustToast(lob.NEWER_WORDS, GOLD, 5)
	end
	if lob.watch.on and (inRun or #lob.watchTargets() == 0) then lob.watch.on = false end
	if player:GetAttribute("Watcher") and not inRun and not lob.watch.on and #lob.watchTargets() > 0 then lob.watch.on = true end
	-- The server only sends a run's bullets and effects to its players and its watchers, so tell it.
	if lob.watch.on ~= lob.watch.sent then
		lob.watch.sent = lob.watch.on
		WatchRemote:FireServer(lob.watch.on)
	end
	lob.watchBtn.Visible = not inRun and not lob.watch.on
	-- (On phones, left of Roblox's jump button.)
	lob.watchBtn.Position = touch.active and UDim2.new(1, -110, 1, -16) or UDim2.new(1, -20, 1, -16)
	-- The invite button: only while you wait alone in a portal circle.
	local alone = false
	local myRoot = getRoot()
	if (lob.canInvite or testSwitch("EnterTestInvite")) and myRoot and not inRun then
		for _, portal in ipairs(lob.model.Portals:GetChildren()) do
			local padPart = portal:FindFirstChild("Pad")
			if padPart and ((myRoot.Position - padPart.Position) * flat).Magnitude < Shared.PORTAL_RADIUS
				and (gameState:GetAttribute("Waiting" .. portal.Name) or 0) <= 1 then
				alone = true
			end
		end
	end
	lob.inviteBtn.Visible = alone
	lob.inviteBtn.Text = pad.active and "✉  INVITE (D-pad ▼)" or "✉  INVITE A FRIEND"
	lob.watchBtn.Text = pad.active and "👁  WATCH (D-pad ▲)" or "👁  WATCH A RUN"
	lob.backBtn.Text = pad.active and "B: BACK" or "BACK"
	lob.watchBtn.BackgroundTransparency = (#lob.watchTargets() > 0 or #lob.remoteRuns() > 0) and 0 or 0.45
	lob.watchBar.Visible = lob.watch.on
end
task.spawn(function()
	while true do
		local ok, err = pcall(lob.refresh)
		if not ok then warn("Enter lobby: " .. tostring(err)) end
		task.wait(0.25)
	end
end)

-- In a run everyone holds their gun up and forward, over the walk animation's right arm; in the lobby it's
-- carried low and ready (elbow bent, gun pointing ahead) rather than dangling from a hanging arm. (Animations
-- set each joint before Stepped, so setting them here wins.) Inside a possessed body there's no arm to pose.
function stage.arms()
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		if c and (p:GetAttribute("Body") or "") == "" then
			local inRun = p:GetAttribute("InRun") == true
			local arm = c:FindFirstChild("RightUpperArm")
			local r15 = arm and arm:FindFirstChild("RightShoulder")
			local lower = c:FindFirstChild("RightLowerArm")
			local elbow = lower and lower:FindFirstChild("RightElbow")
			local torso = c:FindFirstChild("Torso")
			local r6 = torso and torso:FindFirstChild("Right Shoulder")
			if r15 then
				r15.Transform = CFrame.Angles(math.rad(inRun and 90 or 30), 0, 0)
				if elbow and not inRun then elbow.Transform = CFrame.Angles(math.rad(60), 0, 0) end
			elseif r6 then
				r6.Transform = CFrame.Angles(0, 0, math.rad(inRun and 90 or 60))
			end
		end
	end
end
RunService.Stepped:Connect(function()
	stage.guard("arm poses", pcall(stage.arms))
end)

-- The frame loop, in pieces: each is guarded (stage.guard), so one that fails stops only itself. The loop at the end
-- of this script runs them in the order they're written here, and works out what each is given.
-- The mouse cursor and where the corner buttons (GUNS, ♪, STYLE, ⚙) sit.
function stage.menus(inRun, playing)
	UserInputService.MouseIconEnabled = not playing or cards.open or dev.open or book.open or wardrobe.open or prefs.panel.Visible
	hud.cross.Visible = playing and not touch.active and not cards.open and not dev.open and not book.open and not wardrobe.open and not prefs.panel.Visible
	touch.ui.Visible = touch.active and playing
	book.button.Visible = not (inRun and touch.active)
	music.button.Visible = book.button.Visible
	-- (On phones in the lobby GUNS, ♪, STYLE and ⚙ sit in a row at the top left, under Roblox's top bar and above the
	-- move stick's reach, or on the Firing Range just under its gun bar: no key letters, and ♪ and ⚙ a finger wide.
	-- Elsewhere, bottom left as they always were.)
	local phoneTop = touch.active and not inRun
	local topY = range.on and range.bar.AbsolutePosition.Y + range.bar.AbsoluteSize.Y + 30 or 64
	local small = phoneTop and UDim2.fromOffset(44, 44) or UDim2.fromOffset(32, 32)
	book.button.AnchorPoint = phoneTop and Vector2.zero or Vector2.new(0, 1)
	book.button.Position = phoneTop and UDim2.fromOffset(20, topY) or UDim2.new(0, 20, 1, -44)
	book.button.Text = phoneTop and "GUNS" or "GUNS [G]"
	music.button.AnchorPoint = book.button.AnchorPoint
	music.button.Position = phoneTop and UDim2.fromOffset(124, topY) or UDim2.new(0, 20, 1, -84)
	music.button.Size = small
	wardrobe.button.AnchorPoint = book.button.AnchorPoint
	wardrobe.button.Position = phoneTop and UDim2.fromOffset(176, topY) or UDim2.new(0, 60, 1, -84)
	wardrobe.button.Text = phoneTop and "STYLE" or "STYLE [C]"
	-- (On phones in a run the ⚙ moves up beside the minimap, out of the left thumb's way.)
	prefs.button.AnchorPoint = book.button.AnchorPoint
	prefs.button.Position = phoneTop and UDim2.fromOffset(272, topY) or (inRun and touch.active) and UDim2.new(1, -290, 0, 96) or UDim2.new(0, 20, 1, -124)
	prefs.button.Size = small
	wardrobe.button.Visible = not inRun
	if inRun and wardrobe.open then wardrobe.toggle(false) end
end
-- Moving and aiming.
function stage.input(root, humanoid, down, inRun)
	-- Lobby: jump, and hold Shift to sprint (phones always sprint there). Runs keep their speed and no jumping.
	if humanoid then
		humanoid.UseJumpPower = true
		if not inRun then
			local sprint = touch.active or pad.active or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
			humanoid.WalkSpeed = sprint and Shared.LOBBY_SPRINT or Shared.WALK
			humanoid.JumpPower = Shared.LOBBY_JUMP
			lob.moved = true
		else
			humanoid.JumpPower = 0 -- (every frame: a new body, after a respawn or joining late, can jump until told not to)
			if lob.moved then
				lob.moved = false
				humanoid.WalkSpeed = down and 10 or Shared.WALK * (player:GetAttribute("SpeedMult") or 1)
			end
		end
	end

	if touch.active then
		-- Phone: aim with the right stick (plus aim assist) and fire while it's held; otherwise face where you walk.
		touch.update()
		shooting = touch.input ~= nil
		if root then
			local dir = touch.input and touch.assist(root, touch.aimDir) or nil
			if touch.input and not dir then dir = root.CFrame.LookVector * flat end
			if not dir and humanoid.MoveDirection.Magnitude > 0.1 then dir = humanoid.MoveDirection * flat end
			if dir and dir.Magnitude > 0.01 then
				aimPoint = Vector3.new(root.Position.X, Y, root.Position.Z) + dir.Unit * 20
			end
		end
	elseif pad.active then
		-- Controller: aim with the right stick (plus aim assist). It keeps pointing the last way you pushed it.
		-- Pushing it past halfway also fires (there's no ammo, so aiming means shooting); RT fires too, the last
		-- way you aimed.
		if pad.stick and pad.stick.Magnitude > 0.3 then pad.aim = pad.stick.Unit end
		shooting = (pad.stick ~= nil and pad.stick.Magnitude > 0.5) or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2)
		if root then
			local dir = touch.assist(root, pad.aim) or pad.aim
			aimPoint = Vector3.new(root.Position.X, Y, root.Position.Z) + dir.Unit * 20
			local spot = camera:WorldToViewportPoint(aimPoint)
			hud.cross.Position = UDim2.fromOffset(spot.X, spot.Y)
		end
	else
		-- Aim at the spot under the mouse, at bullet height.
		local mouse = UserInputService:GetMouseLocation()
		hud.cross.Position = UDim2.fromOffset(mouse.X, mouse.Y)
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		if math.abs(ray.Direction.Y) > 0.001 then
			local t = (Y - ray.Origin.Y) / ray.Direction.Y
			if t > 0 then aimPoint = ray.Origin + ray.Direction * t end
		end
	end
end
-- The camera. In the lobby (and not watching) it's Roblox's normal over-the-shoulder one, with the mouse free; on the
-- Firing Range it's a run's, and you aim and shoot (playing).
function stage.camera(dt, root, humanoid, focus, watchRoot, lobbyCam)
	if lobbyCam then
		if camera.CameraType ~= Enum.CameraType.Custom then
			camera.CameraType = Enum.CameraType.Custom
			if humanoid then camera.CameraSubject = humanoid end
			-- Start from behind the character, not from the top-down view.
			if root then camera.CFrame = CFrame.lookAt((root.CFrame * CFrame.new(0, 5, 14)).Position, root.Position + Vector3.new(0, 2, 0)) end
		end
		if humanoid then humanoid.AutoRotate = true end
		shooting = false
		camFocus = nil
		if root then lob.setLighting(root.Position) end
	elseif camera.CameraType ~= Enum.CameraType.Scriptable then
		-- In a run (or watching one) the camera looks straight down from above, leaning toward where you aim.
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if root and not lobbyCam then
		local lean = (aimPoint - root.Position) * flat
		if lean.Magnitude > 16 then lean = lean.Unit * 16 end
		if watchRoot then lean = Vector3.zero end
		local target = Vector3.new(focus.Position.X, 0, focus.Position.Z) + lean * 0.3
		-- Jump straight there after a big move (lobby to dungeon, or starting to watch).
		if camFocus and (camFocus - target).Magnitude > 60 then camFocus = target end
		camFocus = camFocus and camFocus:Lerp(target, math.min(1, dt * 8)) or target
		local shake = os.clock() < shakeUntil and Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * (prefs.calm and 0.4 or 1.2) * prefs.shake / 2 or Vector3.zero
		camera.CFrame = CFrame.lookAt(camFocus + shake + Vector3.new(0, 64, 26), camFocus + shake)
		lob.setLighting(camFocus)
	end
end
-- Facing the aim (or spinning through a roll), and shooting.
function stage.aim(root, humanoid, down, watchRoot, lobbyCam)
	if root and not lobbyCam then
		-- A dodge at full tilt into a table can fling you into the air: if you're rising with nothing under your feet, you
		-- stop rising. (Going up the stairs there's a ramp under you, so that's left alone.)
		if roll.start and os.clock() - roll.start < Shared.ROLL_TIME + 0.3 and root.AssemblyLinearVelocity.Y > 4 then
			roll.ground.FilterType = Enum.RaycastFilterType.Exclude
			roll.ground.FilterDescendantsInstances = { player.Character }
			local below = workspace:Raycast(root.Position, Vector3.new(0, -6, 0), roll.ground)
			if not below or root.Position.Y - below.Position.Y > 3.6 then
				root.AssemblyLinearVelocity = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
			end
		end
		-- Face the aim, or spin through a roll.
		humanoid.AutoRotate = false
		if roll.active then
			local k = (os.clock() - roll.start) / Shared.ROLL_TIME
			root.CFrame = CFrame.lookAt(root.Position, root.Position + roll.dir) * CFrame.Angles(0, -k * math.pi * 2, 0)
		else
			local look = (aimPoint - root.Position) * flat
			if look.Magnitude > 0.5 then
				root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
			end
			local held = shooting and not down and not watchRoot
			local attackNow = currentAttack()
			if not attackNow.lantern and special.lanternOpen then special.setLantern(false) end
			if attackNow.lantern then
				-- Lich's Lantern: hold to open it, let go to fire back everything it swallowed. It fires by itself after
				-- a moment, then needs letting go and its cooldown before it opens again.
				if not held then special.lanternHeld = false end
				if held and not special.lanternOpen and not special.lanternHeld and os.clock() >= special.lanternReady then
					special.setLantern(true)
					special.lanternHeld = true
				elseif special.lanternOpen and (not held or os.clock() - special.lanternAt >= Shared.LANTERN.open) then
					special.setLantern(false)
					tryShoot(root)
					player:SetAttribute("Lantern", nil) -- (the server clears it too)
				end
				gunFx.charge(nil)
			elseif attackNow.charge then
				-- Soul Charger: hold to charge, let go to fire (a quick tap is a weak shot). No charging while reloading.
				if held and not ammo.reloadEnd then
					ammo.chargeStart = ammo.chargeStart or os.clock()
				elseif ammo.chargeStart then
					tryShoot(root, math.clamp((os.clock() - ammo.chargeStart) / attackNow.charge, 0, 1))
					ammo.chargeStart = nil
				end
				gunFx.charge(ammo.chargeStart and math.clamp((os.clock() - ammo.chargeStart) / attackNow.charge, 0, 1))
			else
				ammo.chargeStart = nil
				gunFx.charge(nil)
				if held then tryShoot(root) end
			end
		end
	end
end
-- Room names as you walk in.
function stage.rooms(root, lobbyCam)
	if root and not lobbyCam then
		local room = Shared.roomAt(root.Position, 4)
		if room and room ~= currentRoom then
			currentRoom = room
			-- (A card room says so: clearing it deals everyone a card.)
			local cardRoom = string.find("," .. (gameState:GetAttribute("CardRooms") or "") .. ",", "," .. room.id .. ",", 1, true)
			if room.kind ~= "boss" then
				hud.showToast((gameState:GetAttribute("RoomName_" .. room.id) or room.name) .. (cardRoom and "  ★ clear it for a card" or ""),
					cardRoom and GOLD or Color3.fromRGB(200, 190, 220), cardRoom and 2.4 or 1.6)
			end
		end
	end
end
-- Move every bullet; stop it at walls; check hits.
function stage.bullets(dt, root, down)
	local now = workspace:GetServerTimeNow()
	local canBeHit = root and not roll.active and not down and os.clock() >= hitReadyAt
	local myShield = canBeHit and currentAttack().shield
	-- Every enemy looked up once per frame (where it is, how big, whether its shield is up), not once per bullet:
	-- with lots of bullets and enemies this was the most expensive thing on phones.
	local targets = {}
	for _, m in ipairs(enemyFolder:GetChildren()) do
		local r = m:GetAttribute("Radius")
		if r then
			local cf = m:GetPivot()
			local def = Shared.ENEMIES[m:GetAttribute("Kind") or ""]
			-- (Guarded, which the server sets on every shielded enemy, says whether its front shield is up right now;
			-- an older server set it only on the Hedgewarden. Stone: a Gargoyle or Mourner everything bounces off.)
			local guarded = m:GetAttribute("Guarded")
			table.insert(targets, { model = m, pos = cf.Position, look = cf.LookVector, radius = r, stone = m:GetAttribute("Stone") == true,
				shield = def and def.shield and (guarded == true or (guarded == nil and not m:FindFirstChild("Weak") and not m:GetAttribute("GuardDown"))) })
		end
	end
	if range.on then range.addTargets(targets) end
	local parts, cfs = {}, {}
	gunFx.out = {}
	for i = #bullets, 1, -1 do
		local b = bullets[i]
		if not b.dead then
			-- Wisp Seeker shots curve toward enemies; a Bone Boomerang comes back and is caught.
			local caught = false
			if b.home or b.boomerang or b.returning then
				local ownerRoot = b.owner and b.owner.Character and b.owner.Character:FindFirstChild("HumanoidRootPart")
				caught = Shared.guideBullet(b, now, dt, targets, ownerRoot and ownerRoot.Position)
				if b.boomerang and not caught and b.owner then gunFx.out[b.owner] = true end
			end
			local age = now - b.t0
			local x, z = Shared.bulletPos(b.x, b.z, b.vx, b.vz, b.w, age)
			local from = Vector3.new(b.lx, Y, b.lz)
			local to = Vector3.new(x, Y, z)
			local expired = caught or now - (b.born or b.t0) > b.life
			-- A Revenant Blade sticks where it's flown as far as it goes (in step with the server).
			if b.recall and not expired and not b.stuck and not b.returning and now - (b.born or b.t0) > b.recall.stick then
				Shared.stickBullet(b, x, z, now)
				to = Vector3.new(x, Y, z)
			end
			-- (A returning boomerang flies over walls to get back.)
			local wall = not expired and not b.returning and (to - from).Magnitude > 0.001 and workspace:Raycast(from, to - from, rayParams)
			if expired then
				removeBullet(b)
			elseif wall and b.boomerang then
				-- A boomerang that hits a wall turns for home.
				b.returning, b.bounce = true, 1
				Shared.bounceBullet(b, wall, now)
				x, z = b.x, b.z
			elseif wall and b.recall then
				-- A Revenant Blade sticks in the wall it hits (just off it).
				Shared.stickBullet(b, wall.Position.X + wall.Normal.X * 0.4, wall.Position.Z + wall.Normal.Z * 0.4, now)
				x, z = b.x, b.z
			elseif wall and b.kind and Shared.ATTACKS[b.kind] and Shared.ATTACKS[b.kind].wallSplit then
				bulletLook.impact(b, wall.Position)
				removeBullet(b) -- a Gear Grinder's gear breaks on the wall (the server sends everyone the three it breaks into)
			elseif wall and (b.bounce or 0) > 0 and Shared.bounceBullet(b, wall, now) then
				x, z = b.x, b.z -- a Ricochet card bounced it off the wall
			elseif wall then
				bulletLook.impact(b, wall.Position)
				removeBullet(b)
			elseif b.enemy then
				local moving = to - from
				if special.lanternOpen and root and ((to - special.lanternSpot(root)) * flat).Magnitude < Shared.LANTERN.radius + b.radius then
					-- Lich's Lantern swallows it (the server is told below).
					removeBullet(b)
					table.insert(special.soak, b.id)
					special.gulp(to)
				elseif canBeHit and myShield and segDist(root.Position, from, to) < b.radius + Shared.PLAYER_RADIUS
					and moving.Magnitude > 0.001 and moving.Unit:Dot(root.CFrame.LookVector) < -0.35 then
					-- Inside a Shield Knight: bullets hitting your front are blocked (for everyone: the server is told below).
					removeBullet(b)
					table.insert(special.blocked, b.id)
					burst(to, Color3.fromRGB(220, 230, 255), 5, 0.3)
					playSound("ehit", 2.4)
				elseif canBeHit and segDist(root.Position, from, to) < b.radius + Shared.PLAYER_RADIUS then
					removeBullet(b)
					canBeHit = false
					hitReadyAt = os.clock() + ((player:GetAttribute("Body") or "") ~= "" and 0.5 or Shared.HIT_INVULN)
					HitRemote:FireServer(b.id)
				end
			else
				local step = to - from
				local stepLen = step.Magnitude
				for _, t in ipairs(targets) do
					local reach = t.radius + b.radius
					-- (A quick distance check first; the exact one only for enemies that are close.)
					if math.abs(t.pos.X - to.X) < reach + stepLen and math.abs(t.pos.Z - to.Z) < reach + stepLen
						and segDist(t.pos, from, to) < reach then
						-- Piercing shots go through, except into a Shield Knight's shield. (A piercing shot bursts on
						-- each one it goes through, once.) A raised shield hit from the front, or stone, shows the small
						-- blocked look, not the gun's hit. (Judged by the shot's heading as the server does, b.vx, b.vz.)
						local shielded = t.shield and Shared.hitsShield(b.vx, b.vz, t.look.X, t.look.Z)
						local blocked = shielded or t.stone
						-- (One that got through leans the enemy's picture the way the shot went: leanFrom.)
						if not b.pierce or shielded then
							if blocked then bulletLook.blocked(b, to, shielded and t.look * flat or nil) else bulletLook.impact(b, to) leanFrom(t.model, step, b.owner == player) end
							if shielded and b.owner == player and not b.enemy then tip.shield() end -- (your first shot a shield stops)
							if t.dummy then range.hit(t.dummy, b) end
							removeBullet(b)
							break
						end
						b.struck = b.struck or {}
						if not b.struck[t.model] then
							b.struck[t.model] = true
							if blocked then bulletLook.blocked(b, to, nil) else bulletLook.impact(b, to) leanFrom(t.model, step, b.owner == player) end
							if t.dummy then range.hit(t.dummy, b) end
						end
					end
				end
			end
			if not b.dead then
				-- A shot frozen in time (a Cuckoo's, the Automaton's) throbs until it sets off.
				if age < 0 and b.enemy then
					b.frozen = true
					b.part.Glow.Radius = b.radius * (1.3 + 0.3 * math.sin(now * 24))
				elseif b.frozen then
					b.frozen = nil
					b.part.Glow.Radius = b.radius
				end
				table.insert(parts, b.part)
				-- (A boomerang lies flat and spins; the rest point where they're going, see Bullet looks.)
				table.insert(cfs, b.own and CFrame.new(x, Y, z) * CFrame.Angles(0, now * 16, 0) * CFrame.Angles(math.rad(90), 0, 0)
					or b.style and bulletLook.place(b, x, z, now) or CFrame.new(x, Y, z))
				b.lx, b.lz = x, z
			end
		end
		if b.dead and b.kind == "whirligig" and b.owner == player and range.on and b.lx then
			range.plant(Vector3.new(b.lx, Y, b.lz)) -- (your Whirligig seed on the Firing Range becomes a whirl where it stopped)
		end
		if b.dead then
			-- (Swap in the last bullet instead of shifting the whole list down.)
			bullets[i] = bullets[#bullets]
			bullets[#bullets] = nil
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end
-- The guns' own effects, and flickering while you can't be hit.
function stage.gunFx(dt, inRun, root)
	gunFx.update(dt)
	special.update()
	gunFx.reloadBar(inRun and root or nil)

	-- Flicker while you can't be hit.
	if player.Character then
		local flicker = (os.clock() < hitReadyAt and math.floor(os.clock() * 16) % 2 == 0) and 0.6 or 0
		for _, d in ipairs(player.Character:GetChildren()) do
			if d:IsA("BasePart") then d.LocalTransparencyModifier = flicker end
		end
	end
end
-- HUD ---------------------------------------------------------------------------------------
function stage.hud(inRun)
	local hp, maxHp = player:GetAttribute("HP") or 0, player:GetAttribute("MaxHP") or 6
	for i = 1, math.max(#hud.hearts, maxHp / 2) do
		if i <= maxHp / 2 and not hud.hearts[i] then hud.hearts[i] = hud.heart(i) end
		local h = hud.hearts[i]
		if h then
			h.back.Visible = i <= maxHp / 2
			h.clip.Size = UDim2.new(math.clamp(hp - (i - 1) * 2, 0, 2) / 2, 0, 1, 0)
		end
	end
	-- In the lobby only your souls matter; hearts, blanks and gun are for runs.
	hud.heartRow.Visible = inRun
	local noHits = player:GetAttribute("Flawless") == true
	hud.flawless.Visible = inRun and (noHits or os.clock() < hud.noHitLost)
	-- (A boss beaten without a hit pays souls, not a heart: the boss bar shows while BossName is set. A mini boss's room
	-- is a fight room, so it's a heart there.)
	local bossFight = (gameState:GetAttribute("BossName") or "") ~= "" and not gameState:GetAttribute("BossMini")
	-- (The heart is one a floor: after it, a no-hit room still deals luckier cards where it deals cards at all.)
	local heartLeft = Shared.unscathedHeart(player:GetAttribute("NoHitHeart"), gameState:GetAttribute("Floor"))
	local cardHere = currentRoom and string.find("," .. (gameState:GetAttribute("CardRooms") or "") .. ",", "," .. currentRoom.id .. ",", 1, true)
	hud.flawless.Text = noHits and (bossFight and "◆ No hits = bonus souls" or heartLeft and "◆ No hits = +1 max heart" or cardHere and "◆ No hits = better cards" or "◆ No hits (heart again next floor)") or "◇ No-hit bonus lost"
	hud.flawless.TextColor3 = noHits and GOLD or Color3.fromRGB(150, 145, 160)
	hud.cardList.Visible = inRun
	local picked = player:GetAttribute("Cards") or ""
	if picked ~= hud.cardsShown then
		hud.cardsShown = picked
		-- (A card taken again shows as x2, and past 8 kinds the rest is "+N more", so the list stays in its box.)
		local order, count = {}, {}
		for _, id in ipairs(string.split(picked, ",")) do
			if Shared.CARD_BY_ID[id] then
				if not count[id] then table.insert(order, id) end
				count[id] = (count[id] or 0) + 1
			end
		end
		-- (Triple Barrel is Double Barrel's next step: held together, they're one line, "≡ Triple Barrel".)
		if count.triple and table.find(order, "double") then table.remove(order, table.find(order, "double")) end
		local names = {}
		for i, id in ipairs(order) do
			if i > 8 then
				table.insert(names, "+" .. (#order - 8) .. " more")
				break
			end
			local card = Shared.CARD_BY_ID[id]
			table.insert(names, card.icon .. " " .. card.name .. (count[id] > 1 and " x" .. count[id] or ""))
		end
		hud.cardList.Text = table.concat(names, "   ")
	end
	if cards.open then
		cards.timerFill.Size = UDim2.new(math.clamp((cards.deadline - os.clock()) / cards.seconds, 0, 1), 0, 1, 0)
	end
	hud.blanks.Visible = inRun
	hud.gun.Visible = inRun
	if pad.active then
		hud.hint.Text = inRun and "Left stick move  ·  Right stick aim + shoot  ·  RB reload  ·  LT roll  ·  LB ward  ·  Y possess  ·  X flip a table  ·  D-pad ◀ ▶ switch gun  ·  D-pad up map  ·  View settings"
			or "Left stick move  ·  A jump  ·  LB guns  ·  RB style  ·  View settings  ·  D-pad up: watch a run  ·  Stand in a glowing circle to start a run"
	else
		hud.hint.Text = inRun and lob.hintRun or "WASD move  ·  Shift sprint  ·  Space jump  ·  Right-drag to look  ·  Stand in a glowing circle to start a run"
	end
	if not touch.active then hud.bodyHint.Text = "[" .. pad.key("Y", "E") .. "] leave the body early" end
	local blanks = player:GetAttribute("Blanks") or 0
	hud.blanks.Text = string.rep("◎ ", blanks) .. (blanks > 0 and (touch.active and " wards" or (" [" .. pad.key("LB", "Q") .. "] ward")) or "no wards")
	local glowing = (math.sin(os.clock() * 8) + 1) / 2 -- (0 to 1, for the tips' glow)
	hud.blanks.TextColor3 = hud.glow.ward and not touch.active and Color3.fromRGB(150, 210, 255):Lerp(GOLD, glowing) or Color3.fromRGB(150, 210, 255)
	local gunAttack = Shared.ATTACKS[player:GetAttribute("Gun") or "pistol"]
	local _, clip = ammo.check()
	hud.gun.Text = "Gun: " .. (gunAttack and gunAttack.name or "Pistol") .. (not clip and "" or ammo.reloadEnd and "   RELOADING" or ("   " .. ammo.count .. "/" .. clip))
		.. special.hudText(gunAttack or Shared.ATTACKS.pistol)
	hud.gun.TextColor3 = gunAttack and gunAttack.color or GOLD
	-- (While the server is still loading your save, SaveLoading, no number: coming home from a run mustn't look like a
	-- wiped save. A server without SaveLoading never sets it, so there it reads as it always did. Souls not here yet
	-- counts as loading too, unless SaveOff says the save is down: then it's "Souls: 0  (not saving)". After 8 s it
	-- says the save is safe.)
	local loading = player:GetAttribute("SaveLoading") or (player:GetAttribute("Souls") == nil and not player:GetAttribute("SaveOff"))
	if not loading then
		hud.loadingSince = nil
	elseif not hud.loadingSince then
		hud.loadingSince = os.clock()
	end
	hud.souls.Text = loading and (os.clock() - hud.loadingSince >= 8 and "Still loading your save (it's safe)" or "Loading your save…")
		or "Souls: " .. (player:GetAttribute("Souls") or 0) .. (player:GetAttribute("SaveOff") and "  (not saving)" or "")
	hud.souls.Position = UDim2.new(0, 22, 0, inRun and 196 or 150)
end
-- Phone buttons: POSSESS lights up when a weakened enemy is in reach (and becomes LEAVE inside a body).
-- (clip, blanks and glowing as the HUD worked them out; clipOf is what ammo.check returns, without its side effects.)
function stage.buttons(inRun, root)
	local clip = Shared.clipOf(ammo.gunAttack(), player)
	local blanks = player:GetAttribute("Blanks") or 0
	local glowing = (math.sin(os.clock() * 8) + 1) / 2
	touch.possess.Visible = inRun
	touch.blank.Visible = inRun
	touch.reload.Visible = inRun and clip ~= nil and (player:GetAttribute("Body") or "") == "" and not ammo.gunAttack().graze -- (a Hummingbird never reloads)
	-- The "[E] possess" tag over a weakened enemy names the button for phones and controllers. In grey, "no spirit", over
	-- one you can't pay for (special.canPay; not while watching someone else's run, where your spirit isn't theirs).
	local tagText = touch.active and "POSSESS!" or ("[" .. pad.key("Y", "E") .. "] possess")
	for _, m in ipairs(enemyFolder:GetChildren()) do
		local tag = m:FindFirstChild("Weak") and m:FindFirstChild("Core") and m.Core:FindFirstChild("Tag")
		local label = tag and tag:FindFirstChildOfClass("TextLabel")
		local can = not inRun or special.canPay(m)
		local words = can and tagText or "no spirit"
		if label and label.Text ~= words then
			label.Text = words
			label.TextColor3 = can and Color3.fromRGB(210, 150, 255) or Color3.fromRGB(150, 145, 160)
		end
	end
	hud.spiritUpdate(inRun and not lob.watch.on)
	if touch.active and root then
		local inside = (player:GetAttribute("Body") or "") ~= ""
		local near = false
		for _, m in ipairs(enemyFolder:GetChildren()) do
			if m:FindFirstChild("Weak") then
				-- (Or farther, for your Graftvine graft. Not one you can't pay for: the button stays dim.)
				if not inside and (((m:GetPivot().Position - root.Position) * flat).Magnitude < Shared.possessRange(player) + (m:GetAttribute("Radius") or 2) or special.canGraft(m, root)) and special.canPay(m) then
					near = true
				end
			end
		end
		local lit = near or inside
		touch.possess.Text = inside and "LEAVE" or "POSSESS"
		touch.possess.BackgroundTransparency = lit and (0.05 + 0.15 * math.sin(os.clock() * 8)) or 0.7
		touch.possess.TextTransparency = lit and 0 or 0.45
		touch.blank.Text = "WARD " .. blanks
		touch.blank.BackgroundTransparency = blanks > 0 and 0.2 or 0.75
		-- (A tip's button has a thick gold ring pulsing round it until it's pressed.)
		for button, on in pairs({ [touch.roll] = hud.glow.roll, [touch.blank] = hud.glow.ward }) do
			local edge = button:FindFirstChildOfClass("UIStroke")
			if edge then
				edge.Color = on and GOLD or WHITE
				edge.Thickness = on and 3 + 4 * glowing or 2
				edge.Transparency = on and 0 or 0.4
			end
		end
		local attack = ammo.gunAttack()
		local beat = ammo.reloadEnd and attack.active
		touch.reload.Text = beat and "BEAT" or attack.recall and "RECALL" or "RELOAD"
		touch.reload.BackgroundTransparency = (beat or (clip and ammo.count < clip and not ammo.reloadEnd)) and 0.2 or 0.7
	end
end
-- Torches and candles flicker.
function stage.flames()
	local t = os.clock()
	local seen = camera.CFrame.Position
	for i, f in ipairs(hud.flames) do
		-- (Only the ones near the camera: the other floors' torches can't be seen.)
		if math.abs(f.pos.X - seen.X) < 160 and math.abs(f.pos.Z - seen.Z) < 160 then
			f.light.Brightness = f.base * (0.85 + 0.45 * math.noise(t * 3, i * 0.37))
		end
	end
	for _, sp in ipairs(hud.spinners) do
		local p = sp.base.Position
		if math.abs(p.X - seen.X) < 160 and math.abs(p.Z - seen.Z) < 160 then
			local a = sp.swing and math.sin(t * sp.spin) * sp.swing or t * sp.spin
			sp.model:PivotTo(CFrame.new(sp.base.Position) * CFrame.fromAxisAngle(sp.axis, a) * sp.base.Rotation)
		end
	end
end
-- The bar of the body you're in, and the boss's.
function stage.bars()
	local body = player:GetAttribute("Body") or ""
	hud.body.Visible = body ~= ""
	if body ~= "" then
		local def = Shared.ENEMIES[body]
		hud.bodyName.Text = "INSIDE " .. string.upper(Shared.aName(def.name)) .. "  ·  " .. Shared.ATTACKS[def.attack].name
		hud.bodyFill.Size = UDim2.new(math.clamp((player:GetAttribute("BodyHP") or 0) / (player:GetAttribute("BodyMax") or 1), 0, 1), 0, 1, 0)
	end

	local bossName = gameState:GetAttribute("BossName") or ""
	hud.boss.Visible = bossName ~= "" and lob.involved()
	if bossName ~= "" then
		hud.bossName.Text = bossName
		hud.bossFill.Size = UDim2.new(math.clamp((gameState:GetAttribute("BossHP") or 0) / (gameState:GetAttribute("BossMax") or 1), 0, 1), 0, 1, 0)
	end
	local notchAt = gameState:GetAttribute("BossWeakAt")
	hud.bossNotch.Visible = bossName ~= "" and gameState:GetAttribute("BossMini") == true and type(notchAt) == "number"
	if hud.bossNotch.Visible then hud.bossNotch.Position = UDim2.new(notchAt, 0, 0.5, 0) end
end
-- Hearts bob gently; the Armory's gun spins, and so do guns dropped from a full belt.
function stage.spin()
	local t = os.clock()
	local loot = workspace:FindFirstChild("Loot")
	local pedestal = loot and loot:FindFirstChild("GunPedestal")
	local spinning = { pedestal and pedestal:FindFirstChild("GunPickup") }
	for _, d in ipairs(loot and loot:GetChildren() or {}) do
		if d.Name == "DroppedGun" then table.insert(spinning, d:FindFirstChild("GunPickup")) end
	end
	-- (The Forge's and the Hall of Arms' guns only spin while you can see the lobby.)
	local forge = Shared.inLobby(camera.CFrame.Position) and workspace:FindFirstChild("Forge")
	for _, stand in ipairs(forge and forge:GetChildren() or {}) do
		table.insert(spinning, stand:FindFirstChild("GunPickup"))
	end
	local hall = forge and workspace.Lobby:FindFirstChild("GunHall")
	for _, stand in ipairs(hall and hall:FindFirstChild("Displays") and hall.Displays:GetChildren() or {}) do
		table.insert(spinning, stand:FindFirstChild("GunPickup"))
	end
	for i, pickup in ipairs(spinning) do
		if pickup.PrimaryPart then
			local base = pickup:GetAttribute("Base")
			pickup:PivotTo(CFrame.new(base + Vector3.new(0, math.sin(t * 2.2 + i) * 0.35, 0)) * CFrame.Angles(0, t * 1.4 + i, 0))
		end
	end
	if loot then
		for _, h in ipairs(loot:GetChildren()) do
			if h.Name == "Heart" or h.Name == "BlankPickup" then
				h.CFrame = CFrame.new(h.Position.X, 1.4 + math.sin(os.clock() * 3) * 0.3, h.Position.Z)
			end
		end
	end
end

-- The frame loop: every piece above, guarded, in the order they've always run. (Each is a function made once, called
-- through pcall with what it needs: nothing new is made each frame.)
RunService.RenderStepped:Connect(function(dt)
	local guard = stage.guard
	guard("animation", pcall(animateAll, dt))
	local root, humanoid = getRoot()
	local down = player:GetAttribute("Down")
	local inRun = player:GetAttribute("InRun") == true
	local watchOk, watchRoot = true, nil
	if lob.watch.on then watchOk, watchRoot = pcall(lob.watchTarget) end
	guard("watching", watchOk, watchRoot)
	if not watchOk then watchRoot = nil end
	local focus = watchRoot or root
	guard("Firing Range", pcall(range.update, root, inRun, watchRoot))
	local playing = inRun or range.on
	local lobbyCam = not playing and not watchRoot
	guard("dev tools", pcall(dev.update, dt))
	guard("guns book", pcall(book.update))
	guard("menu buttons", pcall(stage.menus, inRun, playing))
	guard("moving and aiming", pcall(stage.input, root, humanoid, down, inRun))
	guard("camera", pcall(stage.camera, dt, root, humanoid, focus, watchRoot, lobbyCam))
	guard("shooting", pcall(stage.aim, root, humanoid, down, watchRoot, lobbyCam))
	guard("room names", pcall(stage.rooms, root, lobbyCam))
	guard("bullets", pcall(stage.bullets, dt, root, down))
	guard("gun effects", pcall(stage.gunFx, dt, inRun, root))
	guard("HUD", pcall(stage.hud, inRun))
	guard("gun belt", pcall(belt.update, inRun, root))
	guard("possess tags and phone buttons", pcall(stage.buttons, inRun, root))
	guard("tips", pcall(tip.update, inRun and root or nil))
	guard("lobby tips", pcall(tip.lobby, not inRun and root or nil))
	guard("minimap", pcall(nav.update, inRun and root or nil))
	guard("torches", pcall(stage.flames))
	guard("body and boss bars", pcall(stage.bars))
	guard("spinning pickups", pcall(stage.spin))
end)
