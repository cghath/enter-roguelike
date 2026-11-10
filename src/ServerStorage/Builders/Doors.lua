-- Turns every door in Workspace.Dungeon.Solid.Doors into a portcullis: iron bars (brass on the Observatory and the Belfry,
-- verdigris on the Dawnlit Garden) and a thin red glow behind them, welded to the door. The door part itself turns
-- invisible (ClosedT 1, used by GServer's
-- moveDoor) but is still what stops players and bullets; the bars and glow are only for show.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). Run it again after any
-- floor builder, since those make their floor's doors afresh. It first deletes the bars it made before.
local B = {}

local M = Enum.Material
local IRON = Color3.fromRGB(98, 92, 106)
local BRASS = Color3.fromRGB(176, 132, 68)
local VERDIGRIS = Color3.fromRGB(112, 158, 136) -- (the garden's old green bronze)
local GLOW = Color3.fromRGB(200, 30, 50)

local function bar(door, name, size, offset, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = door.CFrame * offset
	p.Color = color
	p.Material = material or M.Metal
	p.Anchored = false
	p.Massless = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p:SetAttribute("Portcullis", true)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = door, p
	weld.Parent = p
	p.Parent = door
	return p
end

function B.build()
	-- (Read afresh each time, as the floor builders do: a required copy can be one from before the floors last changed.)
	local Shared = assert(loadstring(game:GetService("ReplicatedStorage").GShared.Source), "GShared doesn't compile")()
	local doors = workspace:WaitForChild("Dungeon"):WaitForChild("Solid"):WaitForChild("Doors")
	local count = 0
	for _, door in ipairs(doors:GetChildren()) do
		if door:IsA("BasePart") then
			for _, c in ipairs(door:GetChildren()) do
				if c:GetAttribute("Portcullis") then c:Destroy() end
			end
			local floor = Shared.floorAt(door.Position)
			local metal = Shared.FLOORS[floor].daylight and VERDIGRIS or floor >= 3 and BRASS or IRON
			-- The door's long side runs along its own X or Z.
			local alongX = door.Size.X >= door.Size.Z
			local width, height = alongX and door.Size.X or door.Size.Z, door.Size.Y
			local function at(u, v) -- u across the door, v up from its middle
				return alongX and CFrame.new(u, v, 0) or CFrame.new(0, v, u)
			end
			local upright = Vector3.new(0.44, height - 0.2, 0.44)
			local n = math.floor(width / 1.1)
			for k = 0, n do
				local u = -width / 2 + 0.3 + k * (width - 0.6) / n
				bar(door, "Bar", upright, at(u, 0), metal)
				-- A point at the foot of each bar, where it meets the floor.
				bar(door, "Spike", Vector3.new(0.22, 0.5, 0.22), at(u, -height / 2 + 0.05), metal:Lerp(Color3.new(0, 0, 0), 0.2))
			end
			for _, v in ipairs({ -height / 2 + 1.6, 0.6, height / 2 - 0.35 }) do
				bar(door, "Cross", alongX and Vector3.new(width - 0.2, 0.36, 0.42) or Vector3.new(0.42, 0.36, width - 0.2), at(0, v), metal)
			end
			-- Rivets where the cross bars meet the uprights, every other one.
			for k = 0, n, 2 do
				local u = -width / 2 + 0.3 + k * (width - 0.6) / n
				for _, v in ipairs({ -height / 2 + 1.6, 0.6 }) do
					bar(door, "Rivet", Vector3.new(0.5, 0.5, 0.5), at(u, v), metal:Lerp(Color3.new(1, 1, 1), 0.15))
				end
			end
			-- The red glow: a thin sheet between the bars (behind them from either side).
			local glow = bar(door, "Glow", alongX and Vector3.new(width - 0.3, height - 0.5, 0.12) or Vector3.new(0.12, height - 0.5, width - 0.3), at(0, -0.1), GLOW, M.Neon)
			glow.Transparency = 0.72
			door:SetAttribute("ClosedT", 1) -- (the door itself stays unseen, shut or open)
			door.Transparency = 1
			count += 1
		end
	end
	return count .. " doors"
end

return B
