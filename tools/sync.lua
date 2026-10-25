-- Copies the scripts from the repo into Studio (the files are the source; see default.project.json), through
-- tools/bridge.py, which must be running. Paste into Studio's command bar in Edit mode. It's what Rojo's plugin does
-- live, for when nobody is there to press its Connect button. HTTP requests are switched on just for the copy.
--
-- Each file is compiled first and skipped if it doesn't, so a broken file never reaches Studio. Only scripts whose
-- text changed are touched, and a script the project names but Studio lacks is created.
local HS = game:GetService("HttpService")
local SES = game:GetService("ScriptEditorService")
local BRIDGE = "http://localhost:8765/"

local function get(path)
	return HS:GetAsync(BRIDGE .. path:gsub(" ", "%%20"), true)
end

-- The script class a file makes, by its name (Rojo's rules).
local function classOf(path)
	if path:match("%.server%.luau?$") then return "Script" end
	if path:match("%.client%.luau?$") then return "LocalScript" end
	return "ModuleScript"
end

local was = HS.HttpEnabled
HS.HttpEnabled = true
local report = {}
local ok, err = pcall(function()
	local project = HS:JSONDecode(get("default.project.json"))
	-- Walks the project tree: names below the DataModel are services, then children by name.
	local function walk(node, parent, name)
		local inst
		if parent == nil then
			inst = game
		elseif parent == game then
			inst = game:GetService(name)
		else
			inst = parent:FindFirstChild(name)
		end
		local path = node["$path"]
		if path then
			local text = get(path):gsub("\r\n", "\n")
			local compiled, problem = loadstring(text)
			if not compiled then
				table.insert(report, "SKIPPED " .. path .. " (doesn't compile: " .. tostring(problem) .. ")")
				return
			end
			if not inst then
				inst = Instance.new(classOf(path))
				inst.Name = name
				inst.Parent = parent
				table.insert(report, "created " .. inst:GetFullName())
			end
			if inst.Source ~= text then
				SES:UpdateSourceAsync(inst, function() return text end)
				table.insert(report, "updated " .. inst:GetFullName() .. " (" .. #text .. " characters)")
			end
			return
		end
		if not inst and node["$className"] then
			inst = Instance.new(node["$className"])
			inst.Name = name
			inst.Parent = parent
		end
		for key, child in pairs(node) do
			if key:sub(1, 1) ~= "$" and type(child) == "table" then walk(child, inst, key) end
		end
	end
	walk(project.tree, nil, nil)
end)
HS.HttpEnabled = was
print(ok and (#report > 0 and ("Synced:\n" .. table.concat(report, "\n")) or "Synced: everything already matches") or ("Sync failed: " .. tostring(err)))
