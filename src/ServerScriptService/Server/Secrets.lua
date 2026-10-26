-- The server's part for secrets: hidden rooms, stars and the shrine.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local TweenService, Shared, dungeon, FxRemote, lootFolder, Y = G.TweenService, G.Shared, G.dungeon, G.FxRemote, G.lootFolder, G.Y
local flat, tower, rooms, rootOf, runners, alivePlayers = G.flat, G.tower, G.rooms, G.rootOf, G.runners, G.alivePlayers
local fx, cards, dropBlank, dropHeart, dropSouls, folderIn = G.fx, G.cards, G.dropBlank, G.dropHeart, G.dropSouls, G.folderIn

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

return true
