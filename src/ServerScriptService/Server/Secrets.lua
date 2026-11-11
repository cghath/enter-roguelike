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

-- A clock set in the floor at c (radius r), seen from above: a brass rim, a dark face, a mark for each hour (a gold
-- crown at 12) and its two hands lying flat, turning about the middle. Returns the hands' parts.
local BRASS, DARK, IVORY = Color3.fromRGB(196, 150, 72), Color3.fromRGB(30, 24, 22), Color3.fromRGB(236, 224, 196)
local function floorClock(model, c, r, cracked)
	local flatCyl = CFrame.Angles(0, 0, math.rad(90)) -- (a cylinder lying flat: its round faces up and down)
	tower.part(model, "ClockRim", Vector3.new(0.16, r * 2 + 1.4, r * 2 + 1.4), CFrame.new(c + Vector3.new(0, 0.1, 0)) * flatCyl, BRASS, Enum.Material.Metal).Shape = Enum.PartType.Cylinder
	tower.part(model, "ClockFace", Vector3.new(0.18, r * 2, r * 2), CFrame.new(c + Vector3.new(0, 0.12, 0)) * flatCyl, cracked and Color3.fromRGB(46, 40, 52) or DARK, Enum.Material.Slate).Shape = Enum.PartType.Cylinder
	for h = 1, 12 do
		local a = math.rad(h * 30)
		local dir = Vector3.new(math.sin(a), 0, -math.cos(a))
		local at = c + dir * (r - 1) + Vector3.new(0, 0.24, 0)
		if h == 12 then
			tower.part(model, "Crown", Vector3.new(1.4, 0.08, 1.4), CFrame.new(at) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(255, 210, 110), Enum.Material.Neon)
		else
			local long = h % 3 == 0
			tower.part(model, "Mark", Vector3.new(long and 0.5 or 0.35, 0.08, long and 1.6 or 0.8), CFrame.lookAt(at, at + dir), IVORY, Enum.Material.SmoothPlastic)
		end
	end
	if cracked then
		-- A crack across the glass, from the rim in toward the middle: this clock stopped long ago.
		local p, angle = c + Vector3.new(r * 0.8, 0.26, -r * 0.3), math.rad(200)
		for _ = 1, 5 do
			local len = r * 0.22
			local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
			tower.part(model, "Crack", Vector3.new(0.12, 0.05, len), CFrame.lookAt(p + dir * len / 2, p + dir * len), Color3.fromRGB(200, 210, 230), Enum.Material.Neon)
			p += dir * len
			angle += math.rad(math.random(-40, 40))
		end
	end
	local hour = tower.part(model, "HourHand", Vector3.new(0.7, 0.1, r * 0.55), CFrame.new(c), Color3.fromRGB(235, 200, 120), Enum.Material.Neon)
	local minute = tower.part(model, "MinuteHand", Vector3.new(0.4, 0.1, r * 0.85), CFrame.new(c), IVORY, Enum.Material.Neon)
	local hub = tower.part(model, "Hub", Vector3.new(0.3, 1.1, 1.1), CFrame.new(c + Vector3.new(0, 0.32, 0)) * flatCyl, BRASS, Enum.Material.Metal)
	hub.Shape = Enum.PartType.Cylinder
	return hour, minute
end
-- The garden's secret (see Shared.SECRETS' look "beds"): a flowerbed set in the floor at c, wilted until someone
-- stands in it, then in bloom. The Blender bed (ServerStorage.GardenKit's Prop_FlowerbedWilted and
-- Prop_FlowerbedBloom, the same bed in its two states) if it's there; plain parts if not. Each is a Model "Bed<k>".
local HEDGE, BRAMBLE, BUD = Color3.fromRGB(84, 132, 72), Color3.fromRGB(92, 54, 46), Color3.fromRGB(120, 40, 60)
local BED_SIZE = { FlowerbedWilted = Vector3.new(5.02, 0.72, 5.14), FlowerbedBloom = Vector3.new(5.02, 1, 5.14) }
local function gardenKit(name)
	local kit = game:GetService("ServerStorage"):FindFirstChild("GardenKit")
	local src = kit and (kit:FindFirstChild("Prop_" .. name, true) or kit:FindFirstChild(name, true))
	return src and src:IsA("BasePart") and src or nil
end
local function flowerbed(model, k, c, bloom)
	local bed = model:FindFirstChild("Bed" .. k) or Instance.new("Model")
	bed.Name = "Bed" .. k
	bed:ClearAllChildren()
	bed:SetAttribute("At", c)
	local name = bloom and "FlowerbedBloom" or "FlowerbedWilted"
	local src = gardenKit(name)
	if src then
		local p = src:Clone()
		p.Size = BED_SIZE[name]
		p.CFrame = CFrame.new(c + Vector3.new(0, p.Size.Y / 2, 0))
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = bed
	else
		tower.part(bed, "Kerb", Vector3.new(5, 0.4, 5), CFrame.new(c + Vector3.new(0, 0.2, 0)), Color3.fromRGB(220, 214, 198), Enum.Material.Limestone)
		tower.part(bed, "Soil", Vector3.new(4.2, 0.45, 4.2), CFrame.new(c + Vector3.new(0, 0.24, 0)), bloom and Color3.fromRGB(96, 74, 54) or Color3.fromRGB(128, 110, 92), Enum.Material.Ground)
		local rng = Random.new(k * 31)
		for _ = 1, bloom and 9 or 6 do
			local p = c + Vector3.new(rng:NextNumber(-1.6, 1.6), 0, rng:NextNumber(-1.6, 1.6))
			if bloom then
				tower.part(bed, "Leaves", Vector3.new(1, 0.5, 1), CFrame.new(p + Vector3.new(0, 0.6, 0)), Color3.fromRGB(116, 160, 90), Enum.Material.Grass).Shape = Enum.PartType.Ball
				local flower = tower.part(bed, "Bloom", Vector3.one * rng:NextNumber(0.6, 0.9), CFrame.new(p + Vector3.new(0, 1, 0)), rng:NextNumber() < 0.5 and Color3.fromRGB(242, 154, 176) or Color3.fromRGB(252, 250, 240), Enum.Material.SmoothPlastic)
				flower.Shape = Enum.PartType.Ball
			else
				-- (A bent brown stalk with its dead head hanging.)
				tower.part(bed, "Stalk", Vector3.new(0.14, 1, 0.14), CFrame.new(p + Vector3.new(0, 0.9, 0)) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), 0, rng:NextNumber(-0.5, 0.5)), Color3.fromRGB(130, 112, 76), Enum.Material.Wood)
				tower.part(bed, "Head", Vector3.one * 0.35, CFrame.new(p + Vector3.new(rng:NextNumber(-0.3, 0.3), 1.3, rng:NextNumber(-0.3, 0.3))), Color3.fromRGB(110, 86, 70), Enum.Material.SmoothPlastic).Shape = Enum.PartType.Ball
			end
		end
	end
	for _, p in ipairs(bed:GetDescendants()) do
		if p:IsA("BasePart") then p.CastShadow = false end
	end
	bed.Parent = model
end

-- Lays a clock's hands at h o'clock and q quarters past (seconds: how long they take to swing there).
local function setHands(c, hour, minute, h, q, seconds)
	local function at(part, degrees, y)
		return CFrame.new(c + Vector3.new(0, y, 0)) * CFrame.Angles(0, -math.rad(degrees), 0) * CFrame.new(0, 0, -part.Size.Z / 2 + 0.4)
	end
	local goals = { [hour] = at(hour, h * 30, 0.28), [minute] = at(minute, q * 90, 0.3) }
	for part, cf in pairs(goals) do
		if seconds then
			TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Back), { CFrame = cf }):Play()
		else
			part.CFrame = cf
		end
	end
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
		local brambles = s.look == "brambles" -- (the garden's walls are hedge, so its crack is a hedge split by brambles)
		if s.kind == "crack" then
			local wall = tower.part(model, "CrackedWall", size, CFrame.new(at + Vector3.new(0, Shared.WALL_HEIGHT / 2, 0)), glass and Color3.fromRGB(150, 185, 235) or brambles and HEDGE or stone:Lerp(Color3.new(0, 0, 0), 0.06), glass and Enum.Material.Glass or brambles and Enum.Material.Grass or Enum.Material.Limestone, true)
			-- selene: allow(shadowing)
			local crackColor = crackColor
			if glass then
				wall.Transparency = 0.45
				wall:SetAttribute("Hint", "This glass is cracked right through... a ward or a blast might shatter it")
				crackColor = Color3.fromRGB(235, 245, 255)
			end
			if s.hint then wall:SetAttribute("Hint", s.hint) end
			-- Jagged cracks that glow faintly violet (or dark thorny brambles, splitting a hedge), and rubble at its foot
			-- (torn leaves).
			local rng = Random.new(7)
			for _ = 1, brambles and 5 or 3 do
				local p = face + across * rng:NextNumber(-3, 3) + Vector3.new(0, rng:NextNumber(1.5, 6.5), 0)
				local angle = rng:NextNumber(0, math.pi)
				for _ = 1, 4 do
					local len = rng:NextNumber(0.8, 1.8)
					local dir = across * math.cos(angle) + Vector3.yAxis * math.sin(angle)
					local c = tower.part(model, "Crack", Vector3.new(brambles and 0.35 or 0.18, brambles and 0.35 or 0.18, len), CFrame.lookAt(p + dir * len / 2, p + dir * len), brambles and BRAMBLE or crackColor, brambles and Enum.Material.Wood or Enum.Material.Neon)
					c.CastShadow = false
					if brambles then
						tower.part(model, "Thorn", Vector3.new(0.12, 0.12, 0.5), CFrame.lookAt(p, p - out + Vector3.new(0, 0.3, 0)), BRAMBLE, Enum.Material.Wood).CastShadow = false
					end
					p += dir * len
					angle += rng:NextNumber(-0.9, 0.9)
				end
			end
			for _ = 1, 6 do
				tower.part(model, "Rubble", Vector3.one * rng:NextNumber(0.4, 0.9), CFrame.new(face - out * rng:NextNumber(0.5, 1.6) + across * rng:NextNumber(-4, 4) + Vector3.new(0, 0.3, 0)) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0), brambles and HEDGE:Lerp(Color3.fromRGB(150, 130, 70), 0.4) or stone, brambles and Enum.Material.Grass or Enum.Material.Slate)
			end
		elseif s.kind == "stars" and s.look == "beds" then
			-- A hedge fills the gap, three dark rose buds on its face; three wilted flowerbeds are set in the floor.
			for _, half in ipairs({ -1, 1 }) do
				local mid = at + across * half * w / 4
				local hedgeSize = alongX and Vector3.new(w / 2, Shared.WALL_HEIGHT, 2) or Vector3.new(2, Shared.WALL_HEIGHT, w / 2)
				local hedge = tower.part(model, "HedgeDoor", hedgeSize, CFrame.new(mid + Vector3.new(0, Shared.WALL_HEIGHT / 2, 0)), HEDGE, Enum.Material.Grass, true)
				local top = tower.part(model, "HedgeDoorTop", hedgeSize * Vector3.new(1, 0, 1) + Vector3.new(0.2, 0.6, 0.2), CFrame.new(mid + Vector3.new(0, Shared.WALL_HEIGHT + 0.1, 0)), HEDGE:Lerp(Color3.new(1, 1, 1), 0.2), Enum.Material.Grass)
				for _, p in ipairs({ hedge, top }) do
					p:SetAttribute("Door", true)
					p:SetAttribute("Half", half)
				end
			end
			for k, p in ipairs({ Vector3.new(-2.6, 5.8, 0), Vector3.new(2.8, 4.4, 0), Vector3.new(-1.6, 2.2, 0) }) do
				local bud = tower.part(model, "Bud" .. k, Vector3.one * 0.8, CFrame.new(face - out * 0.1 + across * p.X + Vector3.new(0, p.Y, 0)), BUD, Enum.Material.SmoothPlastic)
				bud.Shape = Enum.PartType.Ball
				bud:SetAttribute("Door", true)
				bud:SetAttribute("Half", p.X < 0 and -1 or 1)
			end
			tower.lit[s.id] = {}
			for k, off in ipairs(s.stars) do
				flowerbed(model, k, Vector3.new(room.x + off.X, 0, room.z + off.Z), false)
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
		elseif s.kind == "clock" then
			-- A dark wooden panel fills the gap, a great brass gear on its face (it rolls aside as the secret opens).
			local panel = tower.part(model, "GearDoor", size, CFrame.new(at + Vector3.new(0, Shared.WALL_HEIGHT / 2, 0)), Color3.fromRGB(58, 38, 28), Enum.Material.Wood, true)
			panel:SetAttribute("Door", true)
			local gear = Instance.new("Model")
			gear.Name = "Gear"
			local hubAt = face - out * 0.15 + Vector3.new(0, Shared.WALL_HEIGHT / 2, 0)
			local spin = CFrame.lookAt(hubAt, hubAt - out) -- (facing into the room)
			local disc = tower.part(gear, "GearDisc", Vector3.new(0.5, 7, 7), spin * CFrame.Angles(0, math.rad(90), 0), BRASS, Enum.Material.Metal)
			disc.Shape = Enum.PartType.Cylinder
			for k = 0, 11 do
				tower.part(gear, "Tooth", Vector3.new(1, 1, 0.5), spin * CFrame.Angles(0, 0, k * math.pi / 6) * CFrame.new(0, 3.8, 0), BRASS, Enum.Material.Metal)
			end
			for k = 0, 2 do
				tower.part(gear, "Spoke", Vector3.new(0.5, 5.6, 0.3), spin * CFrame.new(0, 0, -0.3) * CFrame.Angles(0, 0, k * math.pi / 3), Color3.fromRGB(124, 90, 42), Enum.Material.Metal)
			end
			tower.part(gear, "GearHub", Vector3.new(0.9, 1.6, 1.6), spin * CFrame.new(0, 0, -0.4) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(255, 210, 110), Enum.Material.Neon).Shape = Enum.PartType.Cylinder
			gear.PrimaryPart = disc
			gear.Parent = model
			-- This run's time, shown by the stopped clock in the clue's room (never noon, where the hands start).
			local h, q = math.random(1, 12), math.random(0, Shared.CLOCK_QUARTERS - 1)
			if h == 12 and q == 0 then h = math.random(1, 11) end
			local clueRoom = Shared.ROOM_BY_ID[s.clue.room]
			local clueAt = Vector3.new(clueRoom.x + s.clue.at.X, 0, clueRoom.z + s.clue.at.Z)
			local stoppedH, stoppedM = floorClock(model, clueAt, s.clue.r, true)
			setHands(clueAt, stoppedH, stoppedM, h, q)
			local read = tower.part(model, "ReadSpot", Vector3.new(2, 2, 2), CFrame.new(clueAt + Vector3.new(0, 1, 0)), Color3.new(), Enum.Material.SmoothPlastic)
			read.Transparency = 1
			local look = Instance.new("ProximityPrompt")
			look.Name = "ReadPrompt"
			look.ActionText = "Read"
			look.ObjectText = "Stopped clock"
			look.KeyboardKeyCode = Enum.KeyCode.F
			look.MaxActivationDistance = s.clue.r + 3
			look.RequiresLineOfSight = false
			look.Parent = read
			look.Triggered:Connect(function(p)
				FxRemote:FireClient(p, "pickup", string.format("The stopped clock reads %d:%02d", h, q * 15), Color3.fromRGB(255, 220, 150))
			end)
			-- The great clock, its hands at noon, and a crank for each hand on either side of it.
			local dialAt = Vector3.new(room.x + s.dial.X, 0, room.z + s.dial.Z)
			local hourHand, minuteHand = floorClock(model, dialAt, s.dialR, false)
			local set = { h = 12, q = 0 }
			setHands(dialAt, hourHand, minuteHand, set.h, set.q)
			for _, crank in ipairs({ { "hour", -1, "Turn the hour hand" }, { "minute", 1, "Turn the minute hand" } }) do
				local base = dialAt + Vector3.new(crank[2] * (s.dialR + 4), 0, s.dialR * 0.6)
				tower.part(model, "CrankPost", Vector3.new(1.2, 3, 1.2), CFrame.new(base + Vector3.new(0, 1.5, 0)), Color3.fromRGB(70, 48, 34), Enum.Material.Wood)
				local wheel = tower.part(model, "CrankWheel", Vector3.new(0.3, 2.2, 2.2), CFrame.new(base + Vector3.new(0, 3.2, 0)), crank[1] == "hour" and Color3.fromRGB(235, 200, 120) or IVORY, Enum.Material.Metal)
				wheel.Shape = Enum.PartType.Cylinder
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "CrankPrompt"
				prompt.ActionText = crank[3]
				prompt.ObjectText = "Great clock"
				prompt.KeyboardKeyCode = Enum.KeyCode.F
				prompt.MaxActivationDistance = 7
				prompt.RequiresLineOfSight = false
				prompt.Parent = wheel
				prompt.Triggered:Connect(function(p)
					if tower.opened[s.id] or not p:GetAttribute("InRun") or p:GetAttribute("Down") then return end
					if crank[1] == "hour" then set.h = set.h % 12 + 1 else set.q = (set.q + 1) % Shared.CLOCK_QUARTERS end
					setHands(dialAt, hourHand, minuteHand, set.h, set.q, 0.3)
					wheel.CFrame *= CFrame.Angles(math.rad(60), 0, 0)
					fx("tick", dialAt)
					if not tower.hintAt["clock" .. p.UserId] then
						tower.hintAt["clock" .. p.UserId] = true
						FxRemote:FireClient(p, "pickup", "The hands turn... somewhere on this floor a clock has stopped at the right time", Color3.fromRGB(255, 220, 150))
					end
					if set.h == h and set.q == q then
						local myRun = G.runId
						task.delay(0.5, function()
							if myRun == G.runId then tower.openSecret(s.id) end
						end)
					end
				end)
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
		local brambles = s.look == "brambles"
		fx("pop", at + Vector3.new(0, Y, 0) - out, glass and Color3.fromRGB(170, 205, 255) or brambles and HEDGE or Color3.fromRGB(150, 142, 136), glass and "glass" or brambles and "wood" or "stone")
		fx("boom", at, 5)
		if model then model:Destroy() end
	elseif model and s.kind == "stars" and s.look == "beds" then
		-- The hedge parts, each half drawing back into the hedge beside it.
		local across = math.abs(out.Z) > 0.5 and Vector3.xAxis or Vector3.zAxis
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") and p:GetAttribute("Door") then
				TweenService:Create(p, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = p.CFrame + across * (p:GetAttribute("Half") or 1) * (Shared.SECRET_GAP / 2 + 0.2) }):Play()
			end
		end
		fx("rumble", at)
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
	elseif model and s.kind == "clock" then
		-- The clock strikes, and the gear rolls aside along the wall, taking the panel with it.
		local slide = (math.abs(out.Z) > 0.5 and Vector3.xAxis or Vector3.zAxis) * (Shared.SECRET_GAP + 0.5)
		local gear, panel = model:FindFirstChild("Gear"), model:FindFirstChild("GearDoor")
		if panel then TweenService:Create(panel, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = panel.CFrame + slide }):Play() end
		if gear then
			local start = gear:GetPivot()
			local roll = slide.Magnitude / 3.5 -- (radians: as far as a wheel this size rolls in that distance)
			local t0 = os.clock()
			local conn
			conn = game:GetService("RunService").Heartbeat:Connect(function()
				local k = math.min(1, (os.clock() - t0) / 1.6)
				k = k * k * (3 - 2 * k)
				-- (The gear's pivot is its disc, whose X is the axle, so turning about X rolls it.)
				if gear.Parent then gear:PivotTo((start + slide * k) * CFrame.Angles(roll * k, 0, 0)) end
				if k >= 1 or not gear.Parent then conn:Disconnect() end
			end)
		end
		fx("chime", at)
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
					if model and s.look == "beds" then
						-- The bed blooms, and a bud on the hedge opens with it.
						flowerbed(model, k, c, true)
						local bud = model:FindFirstChild("Bud" .. k)
						if bud then bud.Color = Color3.fromRGB(242, 154, 176) end
					end
					for _, part in ipairs(model and model:GetChildren() or {}) do
						if part.Name == "Star" .. k or part.Name == "PanelStar" .. k then part.Color = Color3.fromRGB(255, 230, 140) end
					end
					local n = 0
					for _ in pairs(lit) do n += 1 end
					fx("ding", Vector3.new(c.X, Y, c.Z))
					if n < #s.stars then
						for _, q in ipairs(runners()) do
							FxRemote:FireClient(q, "pickup", (s.lit or "A star in the floor lights up") .. " (" .. n .. " of " .. #s.stars .. ")", Color3.fromRGB(255, 225, 140))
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

-- Things worth stopping for (Shared.LORE) -------------------------------------------------------------------
-- Each piece with a prompt gets an invisible spot with a "Read" prompt (F; Roblox gives it X on a controller and a
-- tap target on a phone), rebuilt every run. A prompt is only on while its room is safe: never while a fight is on
-- anywhere on its floor, and in a fight room only once that room is cleared (see tower.updateLore). Reading sends
-- the reader alone the piece's id and page; their screen shows the words (GClient's hud.readCard). Which page each
-- player is on, and the fountain's one wish each, are kept for the run only (tower.loreRead), never saved.
function tower.buildLore()
	tower.loreRead, tower.lorePrompts, tower.loreLantern = {}, {}, false
	local holder = folderIn(dungeon.Decor, "Lore")
	holder:ClearAllChildren()
	for _, piece in ipairs(Shared.LORE) do
		if not piece.prompt then continue end
		local room = Shared.ROOM_BY_ID[piece.room]
		local spot = tower.part(holder, piece.id, Vector3.new(2, 2, 2), CFrame.new(room.x + piece.at.X, 1, room.z + piece.at.Z), Color3.new(), Enum.Material.SmoothPlastic)
		spot.Transparency = 1
		spot.CastShadow = false
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LorePrompt"
		prompt.ActionText = piece.prompt[1]
		prompt.ObjectText = piece.prompt[2]
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.MaxActivationDistance = piece.range or 7
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false -- (until tower.updateLore finds its room safe)
		prompt.Parent = spot
		prompt.Triggered:Connect(function(p) tower.readLore(p, piece) end)
		tower.lorePrompts[piece.id] = prompt
	end
end

-- Whether a room's pieces can be read now: in a run, on the floor the run is on, with no fight on anywhere on that
-- floor (one starting pulls everyone into it), and the room's own fight, if it has one, won.
function tower.loreSafe(room)
	if not G.runActive or G.runOver or room.floor ~= tower.floor then return false end
	if (room.kind == "fight" or room.kind == "boss") and not (rooms[room.id] and rooms[room.id].status == "cleared") then return false end
	for _, r in ipairs(Shared.ROOMS) do
		if r.floor == room.floor and rooms[r.id] and rooms[r.id].status == "fighting" then return false end
	end
	return true
end

-- A press of a piece's prompt: checked here, whatever the screen did (in the run, up, close by, the room safe, and not
-- pressed in the last moment), then the reader's next page, or their wish (picked once a run, the same after).
function tower.readLore(p, piece)
	local room = Shared.ROOM_BY_ID[piece.room]
	if not p:GetAttribute("InRun") or p:GetAttribute("Down") or not tower.loreSafe(room) then return end
	local root = rootOf(p)
	local spot = Vector3.new(room.x + piece.at.X, 0, room.z + piece.at.Z)
	if not root or ((root.Position - spot) * flat).Magnitude > (piece.range or 7) + 3 then return end
	local now, last = os.clock(), "last" .. p.UserId
	if now - (tower.loreRead[last] or 0) < 0.3 then return end
	tower.loreRead[last] = now
	local key, n = p.UserId .. ":" .. piece.id, 1
	if piece.pages then
		n = (tower.loreRead[key] or 0) % #piece.pages + 1
	elseif piece.fortunes then
		n = tower.loreRead[key] or math.random(#piece.fortunes)
	end
	tower.loreRead[key] = n
	FxRemote:FireClient(p, "lore", piece.id, n)
end

-- Every tenth of a second in a run (from tower.update): each prompt on only while its room is safe; and once the
-- Hedge Court is won, the Hedgewarden's chest-lantern lies in its grass, still glowing (not while someone wears it).
function tower.updateLore()
	for id, prompt in pairs(tower.lorePrompts or {}) do
		local safe = tower.loreSafe(Shared.ROOM_BY_ID[Shared.LORE_BY_ID[id].room])
		if prompt.Enabled ~= safe then prompt.Enabled = safe end
	end
	local court = Shared.floorRoom(5, "hedgecourt")
	if tower.loreLantern or not court or not (rooms[court.id] and rooms[court.id].status == "cleared") then return end
	for _, p in ipairs(runners()) do
		if p:GetAttribute("Body") == "warden" then return end
	end
	tower.loreLantern = true
	local holder = folderIn(dungeon.Decor, "Lore")
	local lantern = Instance.new("Model")
	lantern.Name = "WardenLantern"
	-- (On its side in the grass: a dark iron cage round a violet soul-light.)
	local cf = CFrame.new(court.x + 3, 0.7, court.z - 4) * CFrame.Angles(0, math.rad(35), math.rad(90))
	local iron = Color3.fromRGB(58, 52, 50)
	local glow = tower.part(lantern, "Soul", Vector3.one * 0.9, cf, Color3.fromRGB(205, 150, 255), Enum.Material.Neon)
	glow.Shape = Enum.PartType.Ball
	for _, y in ipairs({ -0.75, 0.75 }) do
		tower.part(lantern, "Cap", Vector3.new(1.5, 0.2, 1.5), cf * CFrame.new(0, y, 0), iron, Enum.Material.Metal)
	end
	for k = 0, 3 do
		local a = k * math.pi / 2
		tower.part(lantern, "Bar", Vector3.new(0.12, 1.5, 0.12), cf * CFrame.new(math.cos(a) * 0.62, 0, math.sin(a) * 0.62), iron, Enum.Material.Metal)
	end
	tower.part(lantern, "Ring", Vector3.new(0.6, 0.12, 0.12), cf * CFrame.new(0, 1, 0), iron, Enum.Material.Metal)
	for _, part in ipairs(lantern:GetChildren()) do part.CastShadow = false end
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = Color3.fromRGB(205, 150, 255), 9, 1.4
	light.Parent = glow
	lantern.Parent = holder
end

return true
