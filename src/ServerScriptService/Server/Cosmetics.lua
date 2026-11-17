-- The server's part for cosmetics, Game Passes and the shop.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Players, RunService, Shared, remote, FxRemote, shop = G.Players, G.RunService, G.Shared, G.remote, G.FxRemote, G.shop
local info, watching, fx, onboarded, onboardingStep, stats = G.info, G.watching, G.fx, G.onboarded, G.onboardingStep, G.stats
local resetPlayer, setupCharacter, DEV_USERS, cards, gunLook, holdGun = G.resetPlayer, G.setupCharacter, G.DEV_USERS, G.cards, G.gunLook, G.holdGun
local loadProfile, profiles, runSouls, special, syncProfile, withRetries = G.loadProfile, G.profiles, G.runSouls, G.special, G.syncProfile, G.withRetries

-- Cosmetics -------------------------------------------------------------------------------------------------------
-- Looks only (Shared.TRAILS, Shared.POSSESS_FX, Shared.GUN_SKINS, Shared.VIP). Roblox is asked which Game Passes
-- you own when you join and after a purchase; trophies, VIP and souls unlock the rest. Your screen reads your Owned
-- list, and everyone's screen reads the equipped Trail and PossessFx (and VIP) from player attributes; the GunSkin
-- attribute goes on the gun in your hand (holdGun). What you equip, and the skins you buy, are saved.
shop.market = game:GetService("MarketplaceService")
shop.remote = remote("Style")
function shop.owns(player, c)
	local p, passes = profiles[player], shop.passes[player]
	if c.earn then return p ~= nil and p.seen[c.earn] == true end
	if c.souls then return p ~= nil and p.skins[c.id] == true end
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
	for slot, attr in pairs({ trail = "Trail", possess = "PossessFx", skin = "GunSkin" }) do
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
-- A per-player limit for a remote whose every call changes attributes everyone's screen receives: act(player, key,
-- value) runs at once for a call at least `gap` seconds after the last one it ran for. A sooner call isn't dropped: it
-- waits, and when the gap is over the newest waiting call for each key runs, so the last change (a setting clicked
-- through, a style stepped past) always lands. (A call while some are waiting joins them, even once the gap is over,
-- so an older one can't land after it.) Callers check the key is one of a few known ones first. The second function
-- returned drops a key's waiting call (cancel(player, key)), for when something else has just set it.
function shop.limited(gap, act)
	local nextAt, waiting = {}, {}
	Players.PlayerRemoving:Connect(function(player) nextAt[player], waiting[player] = nil, nil end)
	local function cancel(player, key)
		local w = waiting[player]
		if w then w[key] = nil end
	end
	return function(player, key, value)
		local now = os.clock()
		if now >= (nextAt[player] or 0) and not waiting[player] then
			nextAt[player] = now + gap
			act(player, key, value)
			return
		end
		local w = waiting[player]
		if not w then
			w = {}
			waiting[player] = w
			task.delay(nextAt[player] - now, function()
				if waiting[player] ~= w then return end -- (they've left)
				waiting[player] = nil
				nextAt[player] = os.clock() + gap
				for k, v in pairs(w) do act(player, k, v[1]) end
			end)
		end
		w[key] = { value }
	end, cancel
end
-- (The ⚙ panel sends once the clicking has stopped for 0.8 s, so a player never meets this limit.)
local setPrefs = shop.limited(0.5, function(player, _, t)
	local p = profiles[player]
	local clean = shop.cleanPrefs(t)
	if not p or not clean then return end
	p.prefs = clean
	p.dirty = true
	player:SetAttribute("Prefs", game:GetService("HttpService"):JSONEncode(clean))
end)
remote("Prefs").OnServerEvent:Connect(function(player, t) setPrefs(player, "prefs", t) end)
-- A tutorial tip has shown on the player's screen: kept so it never shows again. Only Shared.TIPS ids, each once,
-- and one a second at most.
remote("TipSeen").OnServerEvent:Connect(function(player, id)
	local p = profiles[player]
	if not p or type(id) ~= "string" or not Shared.TIPS[id] or p.tips[id] then return end
	local now = os.clock()
	if now - p.tipAt < 1 then return end
	p.tipAt = now
	p.tips[id] = true
	p.dirty = true
	syncProfile(player)
end)
-- Equip one you own (or nil to take it off), or ("buy", id) a gun skin that costs souls. Equipping and the Firing
-- Range's gun go through a limit (shop.limited): one change every 0.25 s per player, and a quicker one waits its turn,
-- so stepping fast through styles or range guns still ends on the last one picked. (A buy isn't limited: it only
-- answers the buyer, or spends souls, which can't happen often.)
local setStyle, dropStyle = shop.limited(0.25, function(player, slot, id)
	local p = profiles[player]
	if not p then return end
	if slot == "range" then
		shop.rangeGun(player, id)
		return
	end
	if id ~= nil then
		local c = type(id) == "string" and Shared.COSMETIC_BY_ID[id]
		if not c or not table.find(Shared.STYLE_SLOTS[slot], c) or not shop.owns(player, c) then return end
	end
	p[slot] = id
	p.dirty = true
	if slot == "trail" then player:SetAttribute("DevTrail", nil) end -- (wearing one for real ends a dev's try-on)
	shop.refresh(player)
end)
shop.remote.OnServerEvent:Connect(function(player, slot, id)
	if not profiles[player] then return end
	if slot == "buy" then
		shop.buy(player, id)
	elseif slot == "range" or Shared.STYLE_SLOTS[slot] then
		setStyle(player, slot, id)
	end
end)
-- The Firing Range's gun (Shared.RANGE): one you own goes in your hand while you stand on the range, so the muzzle
-- flashes where everyone sees it; nil (stepping off) hands back your starting gun. Runs set their own gun anyway.
function shop.rangeGun(player, id)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if player:GetAttribute("InRun") or not root then return end
	if id == nil then
		id = player:GetAttribute("DevGun") or player:GetAttribute("StartGun") or "pistol"
	elseif type(id) ~= "string" or not Shared.rangeGun(id) or not Shared.ownsGun(player, id) or not Shared.inRange(root.Position) then
		return
	end
	player:SetAttribute("Gun", id)
end
-- Buying a gun skin with souls: it goes on straight away (and an equip still waiting its turn for that slot is
-- dropped, so it can't land after and take the new skin off).
function shop.buy(player, id)
	local p = profiles[player]
	local c = type(id) == "string" and Shared.COSMETIC_BY_ID[id]
	if not p or not c or not c.souls or not table.find(Shared.GUN_SKINS, c) or p.skins[c.id] then return end
	if not p.loaded then
		FxRemote:FireClient(player, "pickup", "Your save isn't loaded, so nothing can be bought")
		return
	end
	if p.souls < c.souls then
		FxRemote:FireClient(player, "notenough", c.souls - p.souls)
		return
	end
	p.souls -= c.souls
	stats.souls(player, false, c.souls, p.souls, c.id, true)
	p.skins[c.id] = true
	p.skin = c.id
	dropStyle(player, "skin")
	p.dirty = true
	syncProfile(player) -- (souls, and shop.refresh: Owned and GunSkin)
	FxRemote:FireClient(player, "skinbought", c.id)
	task.spawn(G.saveProfile, player)
end
shop.market.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
	if not bought or type(passId) ~= "number" then return end
	-- Granted only once Roblox says they own it, not on the purchase signal alone. A fresh purchase can take a moment
	-- to show, so it's asked up to four times over about 12 s. (Studio's test purchases don't really buy anything, so
	-- there the signal is taken as it is.) Not confirmed yet (Roblox can keep giving its old "no" for a while): asked
	-- again about 1 and 3 minutes later while they're still here, and checkPasses finds it when they rejoin anyway.
	local function asked()
		local ok, has = pcall(function() return shop.market:UserOwnsGamePassAsync(player.UserId, passId) end)
		return ok and has == true
	end
	local owns = RunService:IsStudio()
	for attempt = 1, 4 do
		if owns or not player.Parent then break end
		owns = asked()
		if not owns and attempt < 4 then task.wait(attempt * 2) end
	end
	for _, later in ipairs({ 48, 120 }) do
		if owns or not player.Parent then break end
		warn("Enter: couldn't confirm " .. player.Name .. " owns Game Pass " .. passId .. " yet; asking again in " .. later .. " s")
		task.wait(later)
		local passes = shop.passes[player]
		if not player.Parent or passes and passes[passId] then return end -- (left, or checkPasses has found it meanwhile)
		owns = asked()
	end
	if not owns or not player.Parent then
		if not owns then warn("Enter: couldn't confirm " .. player.Name .. " owns Game Pass " .. passId .. "; it'll show when they rejoin") end
		return
	end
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
	player:SetAttribute("SaveLoading", true) -- (as early as can be: loadProfile clears it when the load is over)
	-- (Guarded up to the load: if any of this goes wrong the load never starts, so SaveLoading is cleared and SaveOff
	-- set here instead, or their screen would say "loading" for good and the portals would never take them.)
	local ok, err = pcall(function()
		if RunService:IsStudio() or DEV_USERS[player.UserId] or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId) then
			player:SetAttribute("Dev", true)
			player:SetAttribute("DevTrail", "none") -- (a dev starts on plain shots; the dev panel steps through the trails)
		end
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
		player:GetAttributeChangedSignal("GunSkin"):Connect(function() holdGun(player) end)
		player:SetAttribute("InRun", false)
		resetPlayer(player) -- new players start in the lobby, at the SpawnLocation by the gate
	end)
	if not ok then
		player:SetAttribute("SaveOff", true)
		player:SetAttribute("SaveLoading", nil)
		error(err, 0) -- (stops here, as it did before, and still shows in the output)
	end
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
	-- Leaving in the middle of a fight costs the same as a wipe (half of this run's souls), so leaving can't dodge it.
	local prof = profiles[player]
	if prof and player:GetAttribute("InRun") and G.runActive and not G.runOver and G.runMode ~= "phantom" and G.party.inFight() then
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
			-- (One player's save going wrong mustn't stop the loop, or nobody on the server is saved again.)
			local ok, err = pcall(G.saveProfile, p)
			if not ok then warn("Enter: autosave went wrong for " .. p.Name .. ": " .. tostring(err)) end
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

-- The Soul Forge in the lobby: spend souls to unlock guns for the Armory. It stays between runs. The guns stand on
-- pedestals either side of the aisle from its gate to the hearth, two staggered rows a side facing it (Shared.forgeSlots;
-- the yard, the hearth and the gate are built by src/ServerStorage/Builders/Courtyard.lua round Shared.FORGE). Each stand is an invisible block
-- with the pedestal model (ServerStorage.LobbyKit.GunPedestal) in it; a plain block shows if that's missing.
local function buildForge()
	local forge = workspace:FindFirstChild("Forge") or Instance.new("Folder")
	forge.Name = "Forge"
	forge:ClearAllChildren()
	forge.Parent = workspace
	local kit = game:GetService("ServerStorage"):FindFirstChild("LobbyKit")
	local pedestal = kit and kit:FindFirstChild("GunPedestal")
	local perSide = math.ceil(#Shared.GUN_SHOP / 2)
	local sides = { [true] = Shared.forgeSlots(true), [false] = Shared.forgeSlots(false) }
	for i, item in ipairs(Shared.GUN_SHOP) do
		local attack = Shared.ATTACKS[item.id]
		local north = i <= perSide
		local k = north and i - 1 or i - perSide - 1 -- (even: the front row, odd: the back)
		local pos = sides[north][k + 1]
		if not pos then
			warn("Enter: the Soul Forge is full; " .. item.id .. " has no stand")
			break
		end
		local stand = Instance.new("Part")
		stand.Name = "ForgeStand"
		stand.Size = Vector3.new(2.6, 4.4, 2.6)
		stand.Position = pos + Vector3.new(0, 2.2, 0)
		stand.Color = Color3.fromRGB(110, 104, 130)
		stand.Material = Enum.Material.Slate
		stand.Anchored = true
		stand:SetAttribute("GunId", item.id)
		stand:SetAttribute("Cost", item.cost)
		stand.Parent = forge
		if pedestal then
			stand.Transparency = 1
			local look = pedestal:Clone()
			look:PivotTo(CFrame.new(pos) * CFrame.Angles(0, north and math.pi or 0, 0)) -- (its plaque toward the aisle)
			look.Parent = stand
		end
		local gun = gunLook(item.id, CFrame.new(pos + Vector3.new(0, 5, 0)) * CFrame.Angles(0, math.pi / 2, 0))
		gun.Parent = stand
		-- The label is filled in on each player's screen (owned, or the price).
		local tag = Instance.new("BillboardGui")
		tag.Name = "Price"
		tag.Size = UDim2.new(5.4, 0, 1.9, 0) -- in studs, so it shrinks with the world on phones
		tag.StudsOffset = Vector3.new(0, k % 2 == 1 and 6.8 or 4.8, 0) -- (the back row's higher, so neighbours don't overlap)
		tag.MaxDistance = 22 -- (only the labels of the stands you're at: from the path they'd pile up into a jumble)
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
			elseif not p.loaded then -- (as shop.buy: a gun bought now could never be saved)
				FxRemote:FireClient(player, "pickup", "Your save isn't loaded, so nothing can be bought")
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
end
buildForge()

-- The Firing Range (Shared.RANGE), on the courtyard's east side south of the Forge: a flagstone yard with low walls
-- (a gate in the west one, off the plaza), a backstop, lanterns, a line to shoot from and five straw dummies.
-- Everything on it happens on each player's own screen (see the range in GClient); the dummies here are only what's
-- drawn.
local function buildRange()
	local old = workspace:FindFirstChild("Range")
	if old then old:Destroy() end
	local R = Shared.RANGE
	local folder = Instance.new("Folder")
	folder.Name = "Range"
	local function part(name, size, cf, color, material, parent, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if shape then p.Shape = shape end
		p.Parent = parent or folder
		return p
	end
	local stone, wood = Color3.fromRGB(88, 84, 96), Color3.fromRGB(92, 66, 46)
	local cx, cz = (R.x1 + R.x2) / 2, (R.z1 + R.z2) / 2
	-- The gate, in the middle of the west wall: two pillars and an arch over it.
	local gateX, gateZ, half = R.x1 - 3, cz, 7
	local pillar, cap = Color3.fromRGB(70, 66, 78), Color3.fromRGB(96, 90, 104)
	for _, z in ipairs({ gateZ - half, gateZ + half }) do
		part("GatePillar", Vector3.new(2.4, 8, 2.4), CFrame.new(gateX, 4, z), pillar, Enum.Material.Slate)
		part("GateCap", Vector3.new(3, 0.7, 3), CFrame.new(gateX, 8.35, z), cap, Enum.Material.Slate)
	end
	part("GateArch", Vector3.new(1, 0.8, half * 2 + 1), CFrame.new(gateX, 8.6, gateZ), pillar, Enum.Material.Slate)
	-- The yard: flagstones, low walls round three sides (the west one either side of the gate), and a tall backstop
	-- to the east.
	local floor = part("Floor", Vector3.new(R.x2 - gateX, 0.3, R.z2 - R.z1), CFrame.new((gateX + R.x2) / 2, 0.08, cz), Color3.fromRGB(70, 68, 78), Enum.Material.Slate)
	floor.CanQuery = false
	for _, z in ipairs({ R.z1 - 0.6, R.z2 + 0.6 }) do
		part("Wall", Vector3.new(R.x2 - gateX + 1.2, 3, 1.2), CFrame.new((gateX + R.x2) / 2, 1.5, z), stone, Enum.Material.Cobblestone)
	end
	for _, span in ipairs({ { R.z1 - 1.2, gateZ - half - 1.2 }, { gateZ + half + 1.2, R.z2 + 1.2 } }) do
		part("Wall", Vector3.new(1.2, 3, span[2] - span[1]), CFrame.new(gateX, 1.5, (span[1] + span[2]) / 2), stone, Enum.Material.Cobblestone)
	end
	local solid = Instance.new("Folder")
	solid.Name = "Solid" -- (shots stop on it, on players' screens)
	solid.Parent = folder
	part("Backstop", Vector3.new(2, 7, R.z2 - R.z1 + 2.4), CFrame.new(R.x2 + 1, 3.5, cz), stone, Enum.Material.Cobblestone, solid)
	for z = R.z1 + 4, R.z2 - 4, 8 do
		part("Bale", Vector3.new(2.6, 2.4, 6), CFrame.new(R.x2 - 1.4, 1.2, z), Color3.fromRGB(196, 168, 96), Enum.Material.Sand)
	end
	-- The line to shoot from, glowing faintly.
	local line = part("Line", Vector3.new(0.4, 0.08, R.z2 - R.z1 - 2), CFrame.new(cx - 12, 0.22, cz), Color3.fromRGB(255, 190, 90), Enum.Material.Neon)
	line.Transparency, line.CanCollide, line.CanQuery = 0.65, false, false
	-- Lanterns at the corners and by the dummies (the lobby's night is too dark to see hits in).
	for _, at in ipairs({ Vector3.new(R.x1 + 1, 0, R.z1 + 1), Vector3.new(R.x1 + 1, 0, R.z2 - 1), Vector3.new(R.x2 - 6, 0, R.z1 + 1), Vector3.new(R.x2 - 6, 0, R.z2 - 1),
		Vector3.new(cx + 6, 0, R.z1 + 1), Vector3.new(cx + 6, 0, R.z2 - 1) }) do
		part("LanternPost", Vector3.new(0.6, 7, 0.6), CFrame.new(at + Vector3.new(0, 3.5, 0)), Color3.fromRGB(30, 28, 34), Enum.Material.Metal)
		local glow = part("Lantern", Vector3.new(1.1, 1.4, 1.1), CFrame.new(at + Vector3.new(0, 7.4, 0)), Color3.fromRGB(255, 200, 120), Enum.Material.Neon)
		glow.CanCollide = false
		local light = Instance.new("PointLight")
		light.Color, light.Brightness, light.Range, light.Shadows = Color3.fromRGB(255, 205, 140), 2.2, 30, false
		light.Parent = glow
	end
	-- The dummies: a stake, a cross-piece for arms, a stuffed sack of a body and a head with stitched eyes.
	local dummies = Instance.new("Folder")
	dummies.Name = "Dummies"
	dummies.Parent = folder
	local straw, sack, dark = Color3.fromRGB(214, 184, 112), Color3.fromRGB(176, 140, 92), Color3.fromRGB(40, 28, 22)
	for i, at in ipairs(R.dummies) do
		local m = Instance.new("Model")
		m.Name = "Dummy"
		local face = CFrame.lookAt(at, Vector3.new(R.x1, 0, at.Z)) -- (facing the shooting line)
		local function bit(name, size, off, color, material, shape)
			local p = part(name, size, face * off, color, material, m, shape)
			p.CanCollide = false
			return p
		end
		bit("Stand", Vector3.new(3, 0.4, 3), CFrame.new(0, 0.2, 0), wood, Enum.Material.Wood)
		bit("Stake", Vector3.new(0.45, 6.2, 0.45), CFrame.new(0, 3.1, 0), wood, Enum.Material.Wood)
		bit("Arms", Vector3.new(4.6, 0.4, 0.4), CFrame.new(0, 4.4, 0), wood, Enum.Material.Wood)
		local body = bit("Body", Vector3.new(2.4, 3, 1.6), CFrame.new(0, 3.5, 0), sack, Enum.Material.Fabric)
		bit("Belt", Vector3.new(2.5, 0.35, 1.7), CFrame.new(0, 2.6, 0), dark, Enum.Material.Fabric)
		bit("Head", Vector3.new(1.9, 1.9, 1.9), CFrame.new(0, 5.9, 0), straw, Enum.Material.Fabric, Enum.PartType.Ball)
		for _, x in ipairs({ -0.4, 0.4 }) do
			bit("Eye", Vector3.new(0.4, 0.1, 0.1), CFrame.new(x, 6.1, -0.92) * CFrame.Angles(0, 0, math.rad(45)), dark, Enum.Material.SmoothPlastic)
			bit("Eye", Vector3.new(0.4, 0.1, 0.1), CFrame.new(x, 6.1, -0.92) * CFrame.Angles(0, 0, math.rad(-45)), dark, Enum.Material.SmoothPlastic)
		end
		bit("Mouth", Vector3.new(0.8, 0.08, 0.1), CFrame.new(0, 5.55, -0.93), dark, Enum.Material.SmoothPlastic)
		for k, x in ipairs({ -2.5, 2.5 }) do
			bit("Straw", Vector3.new(0.7, 0.5, 0.5), CFrame.new(x, 4.4, 0) * CFrame.Angles(0, 0, math.rad(k == 1 and 20 or -20)), straw, Enum.Material.Sand)
		end
		m.PrimaryPart = body
		m:SetAttribute("Radius", R.radius)
		m:SetAttribute("Index", i)
		m.Parent = dummies
	end
	-- A floor plaque inside the gate.
	local sign = part("RangeSign", Vector3.new(3.6, 0.12, 10), CFrame.new(R.x1 + 3, 0.22, cz), Color3.fromRGB(56, 40, 30), Enum.Material.Slate)
	sign.CanCollide, sign.CanQuery = false, false
	-- Its name in sculpted letters (LobbyKit.Signs, art/blender/lobby_signs.py), lying flat, read walking in through the
	-- gate; painted on if the place hasn't got them.
	local kit = game:GetService("ServerStorage"):FindFirstChild("LobbyKit")
	local letters = kit and kit:FindFirstChild("Signs")
	if letters and letters:FindFirstChild("SignRange_Letters") then
		local flat = CFrame.fromMatrix(sign.Position + Vector3.new(0, 0.07, 0), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(0, -1, 0))
		for layer, look in pairs({ Letters = { Color3.fromRGB(255, 200, 110), Enum.Material.Metal }, Outline = { Color3.fromRGB(14, 10, 18), Enum.Material.SmoothPlastic } }) do
			local shape = letters["SignRange_" .. layer]:Clone()
			shape.CFrame = flat * CFrame.new(shape:GetAttribute("LookOffset"))
			shape.Color, shape.Material = look[1], look[2]
			shape.Parent = sign
		end
		folder.Parent = workspace
		return
	end
	local board = Instance.new("SurfaceGui")
	board.Face = Enum.NormalId.Top
	board.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	board.PixelsPerStud = 40
	board.LightInfluence = 0.3
	board.Parent = sign
	for k, t in ipairs({ { "FIRING RANGE", Color3.fromRGB(255, 200, 110), Enum.Font.GothamBlack }, { "Try any gun you own, and any shot style", Color3.fromRGB(235, 220, 200), Enum.Font.GothamBold } }) do
		local l = Instance.new("TextLabel")
		l.Position = UDim2.new(0, 0, k == 1 and 0 or 0.6, 0)
		l.Size = UDim2.new(1, 0, k == 1 and 0.6 or 0.4, 0)
		l.BackgroundTransparency = 1
		l.Font = t[3]
		l.TextScaled = true
		l.TextColor3 = t[2]
		l.TextStrokeTransparency = 0.25
		l.Text = t[1]
		l.Parent = board
	end
	folder.Parent = workspace
end
buildRange()

-- Firing Range shots are made on the shooter's own screen; this passes them to whoever else is in the range, for show.
do
	local shots, bullets = remote("RangeShots"), remote("Bullets")
	local last, recalled = {}, {}
	local spent = {} -- player -> { since, shots }: a limit of shots a second (the fastest gun fires under 20)
	local function inTheRange(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		return root and not p:GetAttribute("InRun") and Shared.inRange(root.Position) and root or nil
	end
	shots.OnServerEvent:Connect(function(player, list)
		local now = os.clock()
		local root = inTheRange(player)
		if not root then return end
		local function toOthers(kind, what)
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= player and inTheRange(p) then bullets:FireClient(p, kind, what) end
			end
		end
		if list == "recall" then -- (they reloaded their Revenant Blades: home they come on everyone's screen)
			if now - (recalled[player] or 0) >= 0.3 then
				recalled[player] = now
				toOthers("rr", player.UserId)
			end
			return
		end
		if now - (last[player] or 0) < 0.07 then return end
		last[player] = now
		local clean = Shared.cleanRangeShots(list, root.Position.X, root.Position.Z, player.UserId, workspace:GetServerTimeNow())
		if #clean == 0 then return end
		local s = spent[player]
		if not s or now - s.since >= 1 then
			s = { since = now, shots = 0 }
			spent[player] = s
		end
		if s.shots + #clean > 60 then return end
		s.shots += #clean
		toOthers("r", clean)
	end)
	Players.PlayerRemoving:Connect(function(p) last[p], recalled[p], spent[p] = nil, nil, nil end)
end

-- The Hall of Arms through the lobby's south gate (Workspace.Lobby.GunHall): every gun on a pedestal, with a
-- plaque. Players' screens only show the ones they own (a veiled shape and "???" until then; see the gun book).
local function buildGunHall()
	local hall = workspace.Lobby:FindFirstChild("GunHall")
	if not hall then return end
	local old = hall:FindFirstChild("Displays")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "Displays"
	-- Spots { where, which way the plaque faces }: see Shared.hallSlots.
	local slots = Shared.hallSlots()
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
				prof.startNewer = nil -- (chosen here, so it wins over one a newer version saved)
				prof.dirty = true
				syncProfile(p)
				task.spawn(G.saveProfile, p)
				if not p:GetAttribute("DevGun") and p:GetAttribute("Gun") ~= id then
					p:SetAttribute("Gun", id)
					p:SetAttribute("Belt", id)
				end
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

return true
