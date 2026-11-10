-- The server's part for hearts, souls and the chest.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Players, ReplicatedStorage, TweenService, Shared, FxRemote, lootFolder = G.Players, G.ReplicatedStorage, G.TweenService, G.Shared, G.FxRemote, G.lootFolder
local tower, twistIs, fx, rememberLook, setLook, profiles = G.tower, G.twistIs, G.fx, G.rememberLook, G.setLook, G.profiles
local syncProfile = G.syncProfile

-- Hearts and the chest ---------------------------------------------------------------
-- Soul orbs: dropped by dead enemies, they float to the nearest player and are saved straight away.
local soulFolder = workspace:FindFirstChild("Souls") or Instance.new("Folder")
soulFolder.Name = "Souls"
soulFolder:ClearAllChildren()
soulFolder.Parent = workspace
local souls = {} -- { part, born }

local function dropSouls(pos, n)
	if G.runMode == "phantom" then return end -- (the phantom crew collects nothing: they'd lie there all run)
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
			G.belt.give(p, id)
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
				G.belt.give(p, id)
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
			p:SetAttribute("GunMult", (p:GetAttribute("GunMult") or 1) + 0.2)
		else
			p:SetAttribute("FireRate", math.max(p:GetAttribute("FireRate") * 0.7, 0.6)) -- (Rapid Trigger's floor too)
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
	-- A dark hilt-frame with three ghost blades laid along its top, a soul-glass core that calls them home, and a
	-- wrapped grip.
	revenant = {
		{ "Body", "Block", Vector3.new(0.6, 0.55, 2.4), Vector3.new(0, 0, 0.1), Color3.fromRGB(46, 40, 58), "Metal" },
		{ "BladeL", "Block", Vector3.new(0.32, 0.1, 1.9), Vector3.new(-0.42, 0.35, -1.2), Color3.fromRGB(170, 235, 255), "Neon" },
		{ "BladeM", "Block", Vector3.new(0.36, 0.1, 2.4), Vector3.new(0, 0.42, -1.45), Color3.fromRGB(200, 245, 255), "Neon" },
		{ "BladeR", "Block", Vector3.new(0.32, 0.1, 1.9), Vector3.new(0.42, 0.35, -1.2), Color3.fromRGB(170, 235, 255), "Neon" },
		{ "Guard", "Block", Vector3.new(1.4, 0.25, 0.3), Vector3.new(0, 0.3, -0.1), Color3.fromRGB(90, 96, 115), "Metal" },
		{ "Core", "Ball", Vector3.one * 0.7, Vector3.new(0, 0.45, 0.8), Color3.fromRGB(120, 210, 255), "Neon" },
		{ "Grip", "Block", Vector3.new(0.45, 1.1, 0.55), Vector3.new(0, -0.8, 0.9), Color3.fromRGB(50, 36, 60), "Fabric" },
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
	-- The garden's, until their Blender models are imported. Whirligig: a seed-pod launcher of pale wood and brass with a
	-- little rotor on a mast (its two blades are both named Rotor: players' screens spin every piece called that).
	whirligig = {
		{ "Body", "Block", Vector3.new(0.7, 0.7, 2.4), Vector3.new(0, 0, 0.1), Color3.fromRGB(196, 160, 110), "Wood" },
		{ "Barrel", "Block", Vector3.new(0.45, 0.45, 1.1), Vector3.new(0, 0.05, -1.7), Color3.fromRGB(190, 150, 80), "Metal" },
		{ "Seed", "Ball", Vector3.one * 0.55, Vector3.new(0, 0.05, -2.3), Color3.fromRGB(190, 235, 140), "Neon" },
		{ "Mast", "Block", Vector3.new(0.15, 0.9, 0.15), Vector3.new(0, 0.8, -0.1), Color3.fromRGB(190, 150, 80), "Metal" },
		{ "Rotor", "Block", Vector3.new(2.2, 0.08, 0.32), Vector3.new(0, 1.25, -0.1), Color3.fromRGB(225, 240, 190), "SmoothPlastic" },
		{ "Rotor", "Block", Vector3.new(0.32, 0.08, 2.2), Vector3.new(0, 1.25, -0.1), Color3.fromRGB(225, 240, 190), "SmoothPlastic" },
		{ "Grip", "Block", Vector3.new(0.45, 1.1, 0.55), Vector3.new(0, -0.8, 0.8), Color3.fromRGB(110, 80, 50), "Wood" },
	},
	-- Changeling: a two-faced mask on a dark frame, one face pale and one violet.
	changeling = {
		{ "Body", "Block", Vector3.new(0.6, 0.6, 2.4), Vector3.new(0, 0, 0.1), Color3.fromRGB(52, 40, 66), "Metal" },
		{ "Barrel", "Block", Vector3.new(0.35, 0.35, 1.2), Vector3.new(0, 0.05, -1.75), Color3.fromRGB(90, 76, 110), "Metal" },
		{ "FaceL", "Ball", Vector3.one * 0.8, Vector3.new(-0.3, 0.55, -0.6), Color3.fromRGB(240, 232, 245), "SmoothPlastic" },
		{ "FaceR", "Ball", Vector3.one * 0.8, Vector3.new(0.3, 0.55, -0.6), Color3.fromRGB(235, 150, 255), "Neon" },
		{ "Tip", "Ball", Vector3.one * 0.45, Vector3.new(0, 0.05, -2.4), Color3.fromRGB(235, 150, 255), "Neon" },
		{ "Grip", "Block", Vector3.new(0.45, 1.1, 0.55), Vector3.new(0, -0.8, 0.85), Color3.fromRGB(40, 30, 50), "Fabric" },
	},
	-- Hummingbird: a little green bird with a long needle beak for a barrel, its wings out to the sides.
	hummingbird = {
		{ "Body", "Block", Vector3.new(0.7, 0.7, 1.5), Vector3.new(0, 0, 0.1), Color3.fromRGB(70, 170, 110), "SmoothPlastic" },
		{ "Head", "Ball", Vector3.one * 0.75, Vector3.new(0, 0.1, -0.6), Color3.fromRGB(80, 185, 120), "SmoothPlastic" },
		{ "Throat", "Ball", Vector3.one * 0.45, Vector3.new(0, -0.15, -0.7), Color3.fromRGB(220, 50, 90), "Neon" },
		{ "Tail", "Block", Vector3.new(0.5, 0.08, 0.7), Vector3.new(0, 0.1, 1.15), Color3.fromRGB(50, 120, 80), "SmoothPlastic" },
		{ "Beak", "Block", Vector3.new(0.1, 0.1, 1.6), Vector3.new(0, 0.05, -1.45), Color3.fromRGB(50, 46, 40), "Metal" },
		{ "WingL", "Block", Vector3.new(1, 0.06, 0.5), Vector3.new(-0.75, 0.25, 0.2), Color3.fromRGB(110, 235, 160), "Neon" },
		{ "WingR", "Block", Vector3.new(1, 0.06, 0.5), Vector3.new(0.75, 0.25, 0.2), Color3.fromRGB(110, 235, 160), "Neon" },
		{ "Grip", "Block", Vector3.new(0.4, 1, 0.5), Vector3.new(0, -0.75, 0.75), Color3.fromRGB(60, 50, 40), "Wood" },
	},
	-- Graftvine: a grafting knife on a gnarled wooden stock, a green vine wound along it to a violet bud at the tip.
	graft = {
		{ "Body", "Block", Vector3.new(0.55, 0.6, 2.2), Vector3.new(0, 0, 0.2), Color3.fromRGB(105, 75, 45), "Wood" },
		{ "Blade", "Block", Vector3.new(0.12, 0.3, 1.3), Vector3.new(0, 0.05, -1.5), Color3.fromRGB(200, 205, 210), "Metal" },
		{ "Vine", "Block", Vector3.new(0.18, 0.18, 2.6), Vector3.new(0.3, 0.3, -0.4), Color3.fromRGB(110, 190, 80), "SmoothPlastic" },
		{ "Leaf", "Block", Vector3.new(0.5, 0.06, 0.3), Vector3.new(0.55, 0.4, 0.3), Color3.fromRGB(150, 230, 120), "Neon" },
		{ "Bud", "Ball", Vector3.one * 0.45, Vector3.new(0.3, 0.3, -1.8), Color3.fromRGB(210, 150, 255), "Neon" },
		{ "Grip", "Block", Vector3.new(0.45, 1.1, 0.55), Vector3.new(0, -0.8, 0.85), Color3.fromRGB(70, 50, 30), "Wood" },
	},
}
-- Where a gun's separately turning piece (an imported mesh named "<gun>_rotor" beside the gun's, see gunMesh) sits on
-- the gun, as a share of the gun's size from its middle, when the gun's mesh has no Rotor attribute to say so.
local ROTOR_AT = { whirligig = Vector3.new(-0.012, 0.489, -0.028) }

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
-- A gun mesh's separately turning piece, if it has one (GunModels "<gun>_rotor", or "gun_<gun>_rotor" as exported):
-- named Rotor (players' screens spin every piece called that, about its own up axis), scaled as the gun's mesh was,
-- and where it sits in that mesh's own axes (its Rotor attribute, or ROTOR_AT). nil for a gun without one.
local function gunRotor(gunId, mesh)
	local src = gunModels:FindFirstChild(gunId .. "_rotor") or gunModels:FindFirstChild("gun_" .. gunId .. "_rotor")
	local gun = gunModels:FindFirstChild(gunId)
	if not (src and src:IsA("BasePart") and gun and gun:IsA("BasePart")) then return nil, nil end
	local p = src:Clone()
	p.Name = "Rotor"
	p.Size = src.Size * (mesh.Size.X / gun.Size.X)
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	return p, CFrame.new((gun:GetAttribute("Rotor") or ROTOR_AT[gunId] or Vector3.zero) * mesh.Size)
end

-- Builds a floating gun model named "GunPickup" at cf (players' screens spin and bob it), scale times its held size
-- (2 if not given).
local function gunLook(gunId, cf, scale)
	local gun = Instance.new("Model")
	gun.Name = "GunPickup"
	local mesh, fix = gunMesh(gunId, scale or 2)
	if mesh then
		mesh.CFrame = cf * fix
		mesh.PivotOffset = fix:Inverse() -- (so spinning it on players' screens keeps it straight)
		mesh.Anchored = true
		mesh.Parent = gun
		gun.PrimaryPart = mesh
		local rotor, at = gunRotor(gunId, mesh)
		if rotor and at then
			rotor.Anchored = true
			rotor.CFrame = mesh.CFrame * at
			rotor.Parent = gun
		end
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
local HELD_SCALE = { pistol = 1, repeater = 0.55, buster = 0.55, lance = 0.5, nailer = 0.6, seeker = 0.6, boomerang = 0.55, charger = 0.55, revenant = 0.55 }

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
		local rotor, at = gunRotor(id, mesh)
		if rotor and at then
			rotor.Anchored = false
			rotor.Massless = true
			local spin = Instance.new("Weld")
			spin.Part0 = hand
			spin.Part1 = rotor
			spin.C0 = weld.C0 * at
			spin:SetAttribute("BaseC0", spin.C0)
			spin.Parent = rotor
			rotor.Parent = model
		end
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
	-- Your gun skin (Shared.GUN_SKINS), on every piece.
	local skin = Shared.COSMETIC_BY_ID[player:GetAttribute("GunSkin") or ""]
	for _, piece in ipairs(model:GetChildren()) do Shared.wearSkin(piece, skin) end
	model.Parent = character
	-- Match the rest of the body: hidden inside a possessed body, see-through while down.
	rememberLook(character)
	setLook(player, (player:GetAttribute("Body") or "") ~= "" and "hidden" or player:GetAttribute("Down") and "ghost" or "normal")
end

-- The Armory's gun: a gun on a pedestal that goes on your belt (see Belt).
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
		G.belt.give(p, gunId)
		tower.discover(p, gunId)
		local attack = Shared.ATTACKS[gunId]
		fx("loot", p.DisplayName, "the " .. attack.name, string.lower(attack.desc))
		fx("gunflourish", p.UserId)
		FxRemote:FireClient(p, "newgun", attack.name, attack.desc)
	end)
	model.Parent = lootFolder
end

-- (For the other parts.)
G.HELD_SCALE, G.buildChest, G.buildGunPedestal, G.dropHeart, G.dropSouls, G.gunLook = HELD_SCALE, buildChest, buildGunPedestal, dropHeart, dropSouls, gunLook
G.holdGun, G.souls = holdGun, souls
return true
