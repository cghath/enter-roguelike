-- Backs up the place's models and maps into backup/place/ (through tools/bridge.py, which must be running): one .rbxm
-- model file per service, holding everything in it (scripts too). Paste into Studio's command bar in Edit mode.
-- HTTP requests are switched on just for the copy, then put back.
--
-- To restore one, drag its .rbxm into Studio (or Model → Import), and move its children into the matching service.
-- Each service's own settings (Lighting's time of day and so on) are written to backup/place/settings.json.
local HS = game:GetService("HttpService")
local SS = game:GetService("SerializationService")
local SERVICES = { "Workspace", "Lighting", "ReplicatedStorage", "ReplicatedFirst", "ServerStorage", "ServerScriptService", "StarterGui", "StarterPack", "StarterPlayer", "SoundService", "Teams", "TextChatService" }
local PIECE = 600000 -- bytes per request (a multiple of 3, so each piece's base64 stands alone)

local CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local digit = {}
for i = 0, 63 do digit[i] = CHARS:sub(i + 1, i + 1) end
-- Bytes [from, to) of buf as base64.
local function base64(buf, from, to)
	local out = {}
	for i = from, to - 1, 3 do
		local b1, b2, b3 = buffer.readu8(buf, i), i + 1 < to and buffer.readu8(buf, i + 1) or 0, i + 2 < to and buffer.readu8(buf, i + 2) or 0
		local n = b1 * 65536 + b2 * 256 + b3
		out[#out + 1] = digit[n // 262144] .. digit[n // 4096 % 64] .. (i + 1 < to and digit[n // 64 % 64] or "=") .. (i + 2 < to and digit[n % 64] or "=")
	end
	return table.concat(out)
end

local function post(path, body, query)
	HS:PostAsync("http://localhost:8765/" .. path .. (query or ""), body, Enum.HttpContentType.TextPlain)
end

local was = HS.HttpEnabled
HS.HttpEnabled = true
local report = {}
local ok, err = pcall(function()
	local settings = {}
	for _, name in ipairs(SERVICES) do
		local service = game:GetService(name)
		local list = {}
		for _, child in ipairs(service:GetChildren()) do
			if child.Archivable and not child:IsA("Terrain") and not child:IsA("Camera") then table.insert(list, child) end
		end
		if #list > 0 then
			local buf = SS:SerializeInstancesAsync(list)
			local path = "backup/place/" .. name .. ".rbxm"
			for from = 0, buffer.len(buf) - 1, PIECE do
				post(path, base64(buf, from, math.min(from + PIECE, buffer.len(buf))), from == 0 and "?b64=1" or "?b64=1&append=1")
				task.wait()
			end
			table.insert(report, string.format("%s: %d items, %.2f MB", name, #list, buffer.len(buf) / 1e6))
		end
	end
	local L = game:GetService("Lighting")
	settings.Lighting = {
		ClockTime = L.ClockTime, Brightness = L.Brightness, Ambient = tostring(L.Ambient), OutdoorAmbient = tostring(L.OutdoorAmbient),
		FogColor = tostring(L.FogColor), FogStart = L.FogStart, FogEnd = L.FogEnd, ExposureCompensation = L.ExposureCompensation,
		EnvironmentDiffuseScale = L.EnvironmentDiffuseScale, EnvironmentSpecularScale = L.EnvironmentSpecularScale,
		GlobalShadows = L.GlobalShadows, -- (Technology can't be read from a script)
	}
	settings.Workspace = { Gravity = workspace.Gravity, FallenPartsDestroyHeight = workspace.FallenPartsDestroyHeight }
	settings.savedAt = os.date("!%Y-%m-%d %H:%M UTC")
	post("backup/place/settings.json", HS:JSONEncode(settings))
end)
HS.HttpEnabled = was
print(ok and ("Backed up:\n" .. table.concat(report, "\n")) or ("Backup failed: " .. tostring(err)))
