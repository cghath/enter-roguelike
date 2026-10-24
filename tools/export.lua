-- Copies every script in the open place into src/ (through tools/bridge.py, which must be running).
-- Paste into Studio's command bar in Edit mode. HTTP requests are switched on just for the copy, then put back.
-- File names follow Rojo's: Script = .server.lua, LocalScript = .client.lua, ModuleScript = .lua.
local HS = game:GetService("HttpService")
local services = { "Workspace", "ServerScriptService", "ServerStorage", "ReplicatedStorage", "ReplicatedFirst", "StarterPlayer", "StarterGui", "StarterPack", "Lighting", "SoundService" }
local function clean(s) return (s:gsub('[<>:"/\\|%?%*]', "_")) end
local was = HS.HttpEnabled
HS.HttpEnabled = true
local count = 0
local ok, err = pcall(function()
	for _, name in ipairs(services) do
		for _, s in ipairs(game:GetService(name):GetDescendants()) do
			if s:IsA("LuaSourceContainer") then
				local parts = {}
				local node = s.Parent
				while node and node ~= game do
					table.insert(parts, 1, clean(node.Name))
					node = node.Parent
				end
				local ext = s:IsA("LocalScript") and ".client.lua" or s:IsA("Script") and (s.RunContext == Enum.RunContext.Client and ".client.lua" or ".server.lua") or ".lua"
				local path = "src/" .. table.concat(parts, "/") .. "/" .. clean(s.Name) .. ext
				HS:PostAsync("http://localhost:8765/" .. path:gsub(" ", "%%20"), s.Source, Enum.HttpContentType.TextPlain)
				count += 1
			end
		end
	end
end)
HS.HttpEnabled = was
print(ok and ("Exported " .. count .. " scripts") or ("Export failed: " .. tostring(err)))
