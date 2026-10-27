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
remote("Prefs").OnServerEvent:Connect(function(player, t)
	local p = profiles[player]
	local clean = shop.cleanPrefs(t)
	if not p or not clean then return end
	p.prefs = clean
	p.dirty = true
	player:SetAttribute("Prefs", game:GetService("HttpService"):JSONEncode(clean))
end)
-- Equip one you own (or nil to take it off), or ("buy", id) a gun skin that costs souls.
shop.remote.OnServerEvent:Connect(function(player, slot, id)
	local p = profiles[player]
	if not p then return end
	if slot == "buy" then
		shop.buy(player, id)
		return
	end
	if not Shared.STYLE_SLOTS[slot] then return end
	if id ~= nil then
		local c = type(id) == "string" and Shared.COSMETIC_BY_ID[id]
		if not c or not table.find(Shared.STYLE_SLOTS[slot], c) or not shop.owns(player, c) then return end
	end
	p[slot] = id
	p.dirty = true
	shop.refresh(player)
end)
-- Buying a gun skin with souls: it goes on straight away.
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
	p.dirty = true
	syncProfile(player) -- (souls, and shop.refresh: Owned and GunSkin)
	FxRemote:FireClient(player, "skinbought", c.id)
	task.spawn(G.saveProfile, player)
end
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
	player:GetAttributeChangedSignal("GunSkin"):Connect(function() holdGun(player) end)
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
		tag.Size = UDim2.new(6, 0, 1.9, 0) -- in studs, so it shrinks with the world on phones
		tag.StudsOffset = Vector3.new(0, i % 2 == 0 and 7.4 or 5.4, 0) -- (staggered, so neighbours don't overlap)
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
