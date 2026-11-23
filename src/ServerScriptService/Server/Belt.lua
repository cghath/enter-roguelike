-- The server's part for the gun belt and the Gun Racks.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Shared, FxRemote, lootFolder, remote, flat = G.Shared, G.FxRemote, G.lootFolder, G.remote, G.flat
local fx, rootOf, info, clips, gunLook, tower = G.fx, G.rootOf, G.info, G.clips, G.gunLook, G.tower

-- Gun belt ------------------------------------------------------------------------------------
-- In a run you carry up to Shared.BELT_SLOTS guns (the Belt attribute; Gun is the one in hand) and switch between
-- them with the Belt remote ("switch", slot). A gun you pick up goes in a free slot; with the belt full it takes
-- the place of the gun in your hand, which drops at your feet for you or a teammate to pick up. Each gun keeps
-- what's left in its clip while it's put away (one put away mid-reload comes back empty and reloads). The belt
-- starts over every run with just your starting gun (resetPlayer).
local belt = { remote = remote("Belt"), racks = {} }
local GOLD = Color3.fromRGB(255, 215, 90)

local function setBelt(player, list)
	player:SetAttribute("Belt", table.concat(list, ","))
end

-- Puts gun id in the player's hand, keeping the clip of the one they put away.
function belt.hold(player, id)
	if player:GetAttribute("Gun") == id then return end
	local i = info[player]
	local attack = Shared.ATTACKS[id]
	local clip = attack and Shared.clipOf(attack, player)
	if i then
		i.stash = i.stash or {}
		if i.ammoGun then i.stash[i.ammoGun] = i.reloadEnd and 0 or i.ammo end
		i.ammoGun, i.ammo, i.reloadEnd = id, i.stash[id] or clip, nil
	end
	player:SetAttribute("ReloadEnd", nil)
	player:SetAttribute("Gun", id)
	if i and clip and i.ammo <= 0 then clips.startReload(player, i, attack) end
end

-- A gun on the floor (spinning on players' screens) that anyone in the run can pick up with F.
function belt.floorGun(id, pos)
	local model = Instance.new("Model")
	model.Name = "DroppedGun"
	local gun = gunLook(id, CFrame.new(pos))
	gun.Parent = model
	local attack = Shared.ATTACKS[id]
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take"
	prompt.ObjectText = attack.name
	prompt.KeyboardKeyCode = Enum.KeyCode.F -- E is for possessing
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = gun.PrimaryPart
	prompt.Triggered:Connect(function(p)
		if not p:GetAttribute("InRun") or p:GetAttribute("Down") or not prompt.Enabled then return end
		prompt.Enabled = false
		model:Destroy()
		belt.give(p, id)
		fx("gunflourish", p.UserId)
		FxRemote:FireClient(p, "pickup", "Picked up the " .. attack.name, attack.color)
	end)
	model.Parent = lootFolder
end

-- A gun into the player's hands: onto the belt (or swapped for the one in hand if it's full), then held.
function belt.give(player, id)
	local list = Shared.beltOf(player)
	if not table.find(list, id) then
		if #list < Shared.BELT_SLOTS then
			table.insert(list, id)
		else
			local at = table.find(list, player:GetAttribute("Gun")) or 1
			local old = list[at]
			local root = rootOf(player)
			if root then
				local a = math.random() * math.pi * 2
				belt.floorGun(old, Vector3.new(root.Position.X + math.cos(a) * 2.5, 3, root.Position.Z + math.sin(a) * 2.5))
			end
			FxRemote:FireClient(player, "pickup", "Belt full: you dropped the " .. Shared.ATTACKS[old].name, GOLD)
			list[at] = id
		end
		setBelt(player, list)
	end
	belt.hold(player, id)
end

-- Gun Racks ------------------------------------------------------------------------------------
-- One in each floor's first room (floor 1's Entrance, the landings above), by the west wall: a low weapon table with
-- the guns laid on it on their sides, so the camera above sees each one's shape. Its prompt opens a panel on the
-- player's screen (fx "rack") to hang a gun from their belt on it (keeping at least one), take one down (theirs, or
-- one a teammate left), or change the belt's order. The rack's guns are in its Guns attribute.
function belt.buildRack(floor)
	local room = Shared.floorRoom(floor, "start")
	local x, z = room.x - room.w / 2 + 5, room.z + (floor == 1 and 10 or 2)
	local model = Instance.new("Model")
	model.Name = "GunRack" .. floor
	model:SetAttribute("Floor", floor)
	model:SetAttribute("Guns", "")
	local wood, dark, cloth = Color3.fromRGB(92, 62, 44), Color3.fromRGB(58, 40, 30), Color3.fromRGB(205, 188, 150) -- (pale felt: dark guns show up on it)
	local board = tower.part(model, "Board", Vector3.new(5, 0.5, 13.4), CFrame.new(x, 2.75, z), wood, Enum.Material.Wood, true)
	tower.part(model, "Cloth", Vector3.new(4.2, 0.08, 12.6), CFrame.new(x, 3.04, z), cloth, Enum.Material.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			tower.part(model, "Leg", Vector3.new(0.6, 2.5, 0.6), CFrame.new(x + sx * 2, 1.25, z + sz * 6.1), dark, Enum.Material.Wood, true)
		end
	end
	-- A low rail along the back, with a lamp-post at each end.
	tower.part(model, "Rail", Vector3.new(0.4, 1.4, 13.4), CFrame.new(x - 2.3, 3.7, z), dark, Enum.Material.Wood)
	for _, sz in ipairs({ -1, 1 }) do
		tower.part(model, "Post", Vector3.new(0.5, 2.6, 0.5), CFrame.new(x - 2.3, 4.3, z + sz * 6.5), dark, Enum.Material.Wood)
		local knob = tower.part(model, "Knob", Vector3.one * 0.7, CFrame.new(x - 2.3, 5.8, z + sz * 6.5), GOLD, Enum.Material.Neon)
		knob.Shape = Enum.PartType.Ball
	end
	-- The sign floats just above the table's north end as the camera sees it (up the screen, clear of the posts' knobs
	-- and the guns), a little into the room from the wall. Its size is studs plus pixels: about 13 points tall on a
	-- phone and 24 pixels on a PC.
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.new(8, 42, 1.5, 7)
	sign.StudsOffset = Vector3.new(2, 9.5, 0)
	sign.LightInfluence = 0
	sign.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = "GUN RACK"
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = GOLD
	label.TextStrokeTransparency = 0.3
	label.Parent = sign
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open"
	prompt.ObjectText = "Gun Rack: swap guns on your belt"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = board
	prompt.Triggered:Connect(function(p)
		if p:GetAttribute("InRun") and not p:GetAttribute("Down") then FxRemote:FireClient(p, "rack", floor) end
	end)
	local hung = Instance.new("Folder")
	hung.Name = "Hung"
	hung.Parent = model
	model.Parent = lootFolder
	belt.racks[floor] = { model = model, hung = hung, board = board, guns = {} }
end

-- Shows the rack's guns on the table: in a row along it, each on its side with the barrel pointing into the room.
function belt.showRack(rack)
	rack.hung:ClearAllChildren()
	local b = rack.board.Position
	for k, id in ipairs(rack.guns) do
		local cf = CFrame.new(b.X + 0.3, 3.6, b.Z + (k - 3.5) * 2.1) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
		local gun = gunLook(id, cf, 1.4)
		gun.Name = "RackGun"
		gun.Parent = rack.hung
	end
	rack.model:SetAttribute("Guns", table.concat(rack.guns, ","))
end

-- The player's floor's rack, if they're standing at it.
local function rackNear(player, floor)
	local rack = belt.racks[floor]
	local root = rootOf(player)
	if not rack or not root or ((root.Position - rack.board.Position) * flat).Magnitude > 16 then return nil end
	return rack
end

belt.remote.OnServerEvent:Connect(function(player, action, a, b, want)
	if not player:GetAttribute("InRun") or player:GetAttribute("Down") then return end
	local i = info[player]
	if not i or os.clock() - (i.lastBelt or 0) < 0.12 then return end
	i.lastBelt = os.clock()
	local list = Shared.beltOf(player)
	if action == "switch" then
		-- (Not inside a possessed body: you're using its attack.)
		if (player:GetAttribute("Body") or "") ~= "" or type(a) ~= "number" or not list[a] then return end
		belt.hold(player, list[a])
	elseif action == "move" then
		-- Belt order: slot a swaps with its neighbour (b = -1 or 1).
		local c = type(a) == "number" and type(b) == "number" and a + b
		if not c or not list[a] or not list[c] then return end
		list[a], list[c] = list[c], list[a]
		setBelt(player, list)
	elseif action == "hang" then
		local rack = rackNear(player, a)
		local id = type(b) == "number" and list[b]
		if not rack or not id then return end
		if #list <= 1 then
			FxRemote:FireClient(player, "pickup", "Keep at least one gun on your belt")
		elseif #rack.guns >= Shared.RACK_SLOTS then
			FxRemote:FireClient(player, "pickup", "The rack is full: take a gun down first")
		else
			table.remove(list, b)
			table.insert(rack.guns, id)
			setBelt(player, list)
			if player:GetAttribute("Gun") == id then belt.hold(player, list[math.min(b, #list)]) end
			belt.showRack(rack)
		end
	elseif action == "take" then
		local rack = rackNear(player, a)
		local id = rack and type(b) == "number" and rack.guns[b]
		-- (want: the gun the player saw in that slot. If someone took one first, the slots moved: find it, or stop.)
		if id and type(want) == "string" and id ~= want then
			b = table.find(rack.guns, want)
			id = b and want
		end
		if not id then return end
		if #list >= Shared.BELT_SLOTS then
			FxRemote:FireClient(player, "pickup", "Your belt is full: hang a gun up first")
			return
		end
		table.remove(rack.guns, b)
		table.insert(list, id)
		setBelt(player, list)
		belt.showRack(rack)
		if (player:GetAttribute("Body") or "") == "" then belt.hold(player, id) end
		fx("gunflourish", player.UserId)
	end
end)

-- (For the other parts.)
G.belt = belt
return true
