-- The server's part for the tower: floors, landings and their stairs.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local TweenService, Shared, FxRemote, gameState, lootFolder, flat = G.TweenService, G.Shared, G.FxRemote, G.gameState, G.lootFolder, G.flat
local tower, rootOf, runners, fx, stats, revive = G.tower, G.rootOf, G.runners, G.fx, G.stats, G.revive
local cards, profiles, special, syncProfile = G.cards, G.profiles, G.special, G.syncProfile

-- Tower ------------------------------------------------------------------------------------------
-- Beating a floor's boss (any but the top floor's) raises stairs where it fell. Reaching the glowing gate at the
-- top takes you up to the next floor's landing; once the first player is up, the rest have Shared.STAIRS_WAIT
-- seconds before they're pulled up too. With everyone there, the landing heals them, deals a card (its door
-- opens once everyone has picked) and opens the ghost merchant's stall (Shared.MERCHANT, paid in souls).
function tower.reset()
	special.puddles, special.smokes, special.whirls, special.grazing = {}, {}, {}, {}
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
	tower.updateLore()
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
		G.party.checkpoint(p, f, tower.tier) -- (what they arrive with, before the landing's heal and card: see Party)
		p:SetAttribute("HP", math.min(p:GetAttribute("MaxHP"), p:GetAttribute("HP") + Shared.LANDING_HEAL))
		G.floorSpirit(p) -- (topped up to SPIRIT.floorPips, never lowered; a continued saved run starts its floor here too)
	end
	fx("landing", f, Shared.FLOORS[f].name, Shared.LANDING_HEAL / 2)
	tower.clearBelow(f)
	tower.buildMerchant(room)
	task.spawn(cards.deal, room, {}, true)
end

-- Everyone's up on floor f now, so the souls and pickups still lying on the floors below can never be reached: gone.
function tower.clearBelow(f)
	local function below(pos)
		local r = Shared.roomAt(pos)
		return r ~= nil and r.floor < f
	end
	for k = #G.souls, 1, -1 do
		local s = G.souls[k]
		if below(s.part.Position) then
			s.part:Destroy()
			table.remove(G.souls, k)
		end
	end
	for _, thing in ipairs(lootFolder:GetChildren()) do
		local pos = thing:IsA("BasePart") and thing.Position or thing:IsA("Model") and thing:GetPivot().Position
		if pos and below(pos) then thing:Destroy() end
	end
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
		local cost = Shared.merchantCost(item, room.floor)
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
		words.Text = item.name .. "\n" .. cost .. " souls"
		words.Font = Enum.Font.GothamBold
		words.TextScaled = true
		words.TextColor3 = Color3.fromRGB(240, 235, 255)
		words.TextStrokeTransparency = 0.3
		words.Parent = tag
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Buy"
		prompt.ObjectText = item.name .. ": " .. item.text .. " (" .. cost .. " souls)"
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
	local cost = Shared.merchantCost(item, tower.floor)
	if prof.souls < cost then
		FxRemote:FireClient(p, "notenough", cost - prof.souls)
		return
	end
	prof.souls -= cost
	stats.souls(p, false, cost, prof.souls, item.id, true)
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
	G.party.rememberBuy(p, tower.floor, item.id)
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

return true
