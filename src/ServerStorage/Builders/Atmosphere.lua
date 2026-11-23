-- Mood: a soft pool of light on the floor under every low flame and lamp on floors 2 and 3, in its light's own
-- colour (floor 1's come with CryptDressing), and a gentle colour grade over everything (Lighting.Grade: a touch
-- more contrast and colour). The pools are faint glowing discs, not lights, so they cost nothing toward Roblox's
-- limit on lights.
-- Not used by the game: run it in Studio's Edit mode, e.g. loadstring(source)().build(). It first deletes what it
-- built before (Workspace.Dungeon.Decor.LightPools), so it can be run again, after a floor builder too. It doesn't
-- touch floor 1's rooms, so it doesn't undo CryptPolish (which runs after it, as floor 1's last step).
local B = {}

local M = Enum.Material
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local function disc(parent, diameter, pos, color, t)
	local p = Instance.new("Part")
	p.Name = "LightPool"
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.03, diameter, diameter)
	p.CFrame = CFrame.new(pos) * UPRIGHT
	p.Color = color
	p.Material = M.Neon
	p.Transparency = t
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Parent = parent
end

function B.build()
	local decor = workspace:WaitForChild("Dungeon"):WaitForChild("Decor")
	local old = decor:FindFirstChild("LightPools")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "LightPools"
	local spots = {}
	for _, light in ipairs(decor:GetDescendants()) do
		local src = light:IsA("PointLight") and light.Parent
		if src and src:IsA("BasePart") and src.Position.X > 500 and src.Position.Y < 10 and not src:IsDescendantOf(folder) then
			local pos = Vector3.new(src.Position.X, 0, src.Position.Z)
			local near = false
			for _, s in ipairs(spots) do
				if (s - pos).Magnitude < 5 then near = true end
			end
			if not near then
				table.insert(spots, pos)
				local size = math.clamp(light.Range * 0.55, 7, 12)
				for k, step in ipairs({ { 1, 0.965 }, { 0.68, 0.95 }, { 0.38, 0.93 } }) do
					disc(folder, size * step[1], pos + Vector3.new(0, 0.14 + k * 0.005, 0), light.Color, step[2])
				end
			end
		end
	end
	folder.Parent = decor
	-- The colour grade.
	local grade = game.Lighting:FindFirstChild("Grade") or Instance.new("ColorCorrectionEffect")
	grade.Name = "Grade"
	grade.Contrast = 0.12
	grade.Saturation = 0.12
	grade.Brightness = 0.02
	grade.TintColor = Color3.fromRGB(255, 248, 240)
	grade.Parent = game.Lighting
	return #spots .. " light pools, grade set"
end

return B
