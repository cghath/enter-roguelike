-- The server's part for saved progress: loading, saving and the session lock.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Players, RunService, Shared, FxRemote, flat, shop = G.Players, G.RunService, G.Shared, G.FxRemote, G.flat, G.shop
local awardBadge = G.awardBadge

-- Saved progress ----------------------------------------------------------------------------------
-- Each player's souls, unlocked guns and Bestiary entries, kept in a DataStore. If saving isn't available
-- (for example Studio without API access), the game still works and simply doesn't save.
-- Studio tests save to a store of their own, so testing never changes anyone's real progress. The first time a
-- Studio test loads you, it copies your real save in (only reading it), so tests start from where you really are.
local saveStore, liveStore
pcall(function()
	local stores = game:GetService("DataStoreService")
	liveStore = stores:GetDataStore("EnterSave_v1")
	saveStore = RunService:IsStudio() and stores:GetDataStore("EnterSave_v1_studio") or liveStore
end)
G.savesInFlight = 0
-- The session lock: a save holds the id of the server using it (refreshed with every write). A server that finds
-- another one's lock waits for it to be let go, and takes it over once it's stale or after a short wait (Studio
-- takes it at once). A server whose lock was taken stops writing, so two servers can never overwrite each other.
local saveLock = { id = game:GetService("HttpService"):GenerateGUID(false), stale = 150, tries = RunService:IsStudio() and 1 or 6 }

-- Tries a DataStore call a few times (they sometimes fail for a moment), waiting a little longer each time.
local function withRetries(f)
	local ok, result
	for attempt = 1, 3 do
		ok, result = pcall(f)
		if ok then return true, result end
		if attempt < 3 then task.wait(attempt * 2) end
	end
	return false, result
end
local profiles = {} -- player -> { souls, guns = {id = true}, seen = {key = true}, found = {id = true} (higher floors' guns
-- they've come across, now for sale), tips = {id = true} (Shared.TIPS seen), start (starting gun), loaded, dirty, and gunsNewer, foundNewer, skinsNewer,
-- startNewer: ids from a newer version, only carried (Shared.newerIds) }
local runSouls = {} -- player -> souls picked up this run

-- A set's string ids as a sorted list (Shared.idList: the sort can't fail).
local function listOf(set)
	return Shared.idList(set)
end

-- Copies a profile onto the player's attributes so their screen can show it.
local function syncProfile(player)
	local p = profiles[player]
	if not p then return end
	player:SetAttribute("Souls", p.souls)
	player:SetAttribute("Guns", table.concat(listOf(p.guns), ","))
	player:SetAttribute("Collected", table.concat(listOf(p.seen), ","))
	player:SetAttribute("StartGun", p.start or "pistol")
	player:SetAttribute("Found", table.concat(listOf(p.found), ","))
	player:SetAttribute("Tips", table.concat(listOf(p.tips), ","))
	-- A streak only counts if the last daily was beaten today or yesterday.
	local today = Shared.today()
	player:SetAttribute("DailyStreak", (p.dailyDay or 0) >= today - 1 and (p.streak or 0) or 0)
	player:SetAttribute("DailyDone", p.dailyDay == today)
	player:SetAttribute("SavedFloor", p.saved and p.saved.floor or nil)
	player:SetAttribute("SavedNewer", p.savedNewer and true or nil) -- (a saved run only a newer server can continue)
	if shop.refresh then shop.refresh(player) end
end

-- The player's settings (the ⚙ panel): only these six, in range, are kept, and saved with their progress.
function shop.cleanPrefs(t)
	if type(t) ~= "table" then return nil end
	local function unit(v, default)
		v = tonumber(v)
		return v and v == v and math.clamp(math.floor(v * 10 + 0.5) / 10, 0, 1) or default
	end
	local q = tonumber(t.quality)
	return { music = unit(t.music, 1), sfx = unit(t.sfx, 1), quality = q and q == q and math.clamp(math.floor(q), 0, 3) or 0, calm = t.calm == true,
		assist = t.assist ~= false, shake = math.clamp(math.floor(tonumber(t.shake) or 2), 0, 2) }
end
-- What a save holds, read into the profile. Every field may be missing or of the wrong type (a damaged or hand-edited
-- save): each is read as far as it sensibly can be, and a list keeps only its string ids (Shared.stringIds).
local function readSave(p, data)
	-- (Souls picked up while the save was loading are added on top, not lost.)
	p.souls += Shared.savedCount(data.souls, Shared.SAVED_MAX.souls)
	for _, id in ipairs(Shared.stringIds(data.guns)) do
		if Shared.ATTACKS[id] and Shared.ATTACKS[id].gun then
			p.guns[id] = true
		elseif Shared.RETIRED_GUNS[id] then
			-- A gun taken out of the game: its souls back (and the next save drops it, so only once).
			p.souls += Shared.RETIRED_GUNS[id]
			p.dirty = true
		end
	end
	for _, id in ipairs(Shared.stringIds(data.seen)) do p.seen[id] = true end
	for _, id in ipairs(Shared.stringIds(data.found)) do
		if Shared.ATTACKS[id] then p.found[id] = true end
	end
	if type(data.start) == "string" and p.guns[data.start] and Shared.canStartWith(data.start) then p.start = data.start end
	-- (Guns, found guns, skins and a starting gun from a newer version: kept aside, never used here, and written
	-- back as they were, so landing on an older server during an update doesn't lose them. See Shared.newerIds.)
	p.gunsNewer = Shared.newerIds(data.guns, Shared.knownGunId)
	p.foundNewer = Shared.newerIds(data.found, Shared.knownGunId)
	p.skinsNewer = Shared.newerIds(data.skins, function(id) return Shared.COSMETIC_BY_ID[id] ~= nil end)
	p.startNewer = Shared.newerIds({ data.start }, Shared.knownGunId)[1]
	p.dailyDay = Shared.savedCount(data.dailyDay, Shared.SAVED_MAX.dailyDay)
	p.streak = Shared.savedCount(data.streak, Shared.SAVED_MAX.streak)
	p.trail = type(data.trail) == "string" and data.trail or nil
	p.possess = type(data.possess) == "string" and data.possess or nil
	p.skin = type(data.skin) == "string" and data.skin or nil
	for _, id in ipairs(Shared.stringIds(data.skins)) do
		local c = Shared.COSMETIC_BY_ID[id]
		if c and c.souls then p.skins[id] = true end
	end
	p.tips = Shared.cleanTips(data.tips)
	p.prefs = shop.cleanPrefs(data.prefs)
	-- (A run saved by a newer version, on a floor or with a gun this server doesn't know: carried as it
	-- is, never continued here, so landing on an older server during an update doesn't lose it.)
	p.saved, p.savedNewer = Shared.loadCheckpoint(data.saved)
end

-- Loads a player's save into their profile (see loadProfile, which wraps this so nothing can leave it half done).
local function readProfile(player, p)
	if saveStore then
		local key = "u" .. player.UserId
		-- Read the save and claim its lock in one go (waiting 5 s between tries while another server holds it).
		local ok, data, fresh
		for attempt = 1, saveLock.tries do
			local locked = false
			ok, data = withRetries(function()
				return saveStore:UpdateAsync(key, function(old)
					local lock = type(old) == "table" and type(old.lock) == "table" and old.lock
					locked = lock and lock.id ~= saveLock.id and os.time() - (tonumber(lock.t) or 0) < saveLock.stale and attempt < saveLock.tries or false
					if locked then return nil end
					fresh = type(old) ~= "table"
					old = fresh and {} or old
					old.lock = { id = saveLock.id, t = os.time() }
					return old
				end)
			end)
			if not ok or not locked then break end
			task.wait(5)
		end
		p.lockT = os.time()
		if ok and fresh and saveStore ~= liveStore then
			ok, data = withRetries(function() return liveStore:GetAsync(key) end)
		end
		local err
		if ok and type(data) == "table" then
			ok, err = pcall(readSave, p, data)
		end
		if ok then
			p.loaded = true
		else
			-- (A save that couldn't be read through is treated like one that didn't load: never written over.)
			warn("Enter: couldn't load the save for " .. player.Name .. ": " .. tostring(err or data))
		end
	end
	-- Only a save that loaded properly is ever written back, so a failed load can't wipe progress.
	if p.prefs then player:SetAttribute("Prefs", game:GetService("HttpService"):JSONEncode(p.prefs)) end
	p.ready = true -- (loaded, or given up on: a run server waits for this)
	player:SetAttribute("SaveOff", not p.loaded)
	syncProfile(player)
	-- (Already in the lobby by now: in hand straight away.)
	if p.start and not player:GetAttribute("InRun") and not player:GetAttribute("DevGun") then
		player:SetAttribute("Gun", p.start)
		player:SetAttribute("Belt", p.start)
	end
end
-- Loads a player's save. SaveLoading is set on the player from the start until it's done, loaded or not (their screen
-- says the save is still loading meanwhile; SaveOff then says if it failed). Nothing that goes wrong in it can leave
-- SaveLoading set, the profile never ready, or the lock held by someone who's left.
local function loadProfile(player)
	player:SetAttribute("SaveLoading", true)
	local p = { souls = 0, guns = {}, seen = {}, found = {}, skins = {}, tips = {}, tipAt = 0, loaded = false, dirty = false,
		gunsNewer = {}, foundNewer = {}, skinsNewer = {}, startNewer = nil :: any }
	for _, id in ipairs(Shared.DEFAULT_GUNS) do p.guns[id] = true end
	profiles[player] = p
	local ok, err = pcall(readProfile, player, p)
	if not ok then
		warn("Enter: loading the save for " .. player.Name .. " went wrong: " .. tostring(err))
		p.ready = true
		player:SetAttribute("SaveOff", not p.loaded)
		pcall(syncProfile, player)
	end
	player:SetAttribute("SaveLoading", nil)
	-- Left while it was loading: let the lock go again straight away.
	if player.Parent ~= Players and p.loaded then
		profiles[player] = p
		G.saveProfile(player, true)
		profiles[player] = nil
	end
end

-- Writes a player's save (when something changed, or to keep the lock fresh). final: they're leaving, so the
-- lock is let go. One save at a time for each player: one asked for while another is being written makes that
-- one go round again with the newest numbers, so saves never cross and the last one always lands.
function G.saveProfile(player, final)
	local p = profiles[player]
	if not p or not saveStore or not p.loaded then return end
	if final then p.final = true end
	if p.saving then
		p.again = true
		return
	end
	p.saving = true
	G.savesInFlight += 1
	-- (Guarded: if anything in here goes wrong, the flags and the count still come back, so this player can be saved
	-- next time, shutdown doesn't wait for a save that's gone, and whoever called this carries on.)
	local done, problem = pcall(function()
		repeat
			p.again = false
			if p.dirty or p.final or os.time() - (p.lockT or 0) > 50 then
				p.dirty = false
				local release = p.final
				-- (With what's carried for a newer version put back: see loadProfile.)
				local data = { souls = p.souls, guns = Shared.idList(p.guns, p.gunsNewer), seen = listOf(p.seen), found = Shared.idList(p.found, p.foundNewer),
					start = p.start or p.startNewer, dailyDay = p.dailyDay or 0, streak = p.streak or 0, trail = p.trail, possess = p.possess, skin = p.skin,
					skins = Shared.idList(p.skins, p.skinsNewer), tips = listOf(p.tips), prefs = p.prefs, saved = p.saved or p.savedNewer }
				local lost = false
				local ok, err = withRetries(function()
					saveStore:UpdateAsync("u" .. player.UserId, function(old)
						lost = type(old) == "table" and type(old.lock) == "table" and old.lock.id ~= saveLock.id
						if lost then return nil end
						data.lock = not release and { id = saveLock.id, t = os.time() } or nil
						return data
					end)
				end)
				if lost then
					-- Another server took this save over: stop writing it here.
					p.loaded = false
					warn("Enter: " .. player.Name .. "'s save was opened on another server; not saving it here any more")
					if player.Parent == Players and not release then
						player:SetAttribute("SaveOff", true)
						player:Kick("Your save was opened on another server. Rejoin to keep playing.")
					end
					break
				elseif ok then
					p.lockT = os.time()
				else
					p.dirty = true
					warn("Enter: save failed for " .. player.Name .. ": " .. tostring(err))
				end
			end
		until not p.again
	end)
	if not done then
		p.dirty, p.again = true, false -- (tried again with the next save)
		warn("Enter: saving went wrong for " .. player.Name .. ": " .. tostring(problem))
	end
	p.saving = false
	G.savesInFlight -= 1
end

local function addSouls(player, n)
	local p = profiles[player]
	if not p then return end
	p.souls += n
	p.dirty = true
	runSouls[player] = (runSouls[player] or 0) + n
	player:SetAttribute("Souls", p.souls)
end

-- Adds an entry to a player's Bestiary (the first time only).
local function markSeen(player, key, name)
	local p = profiles[player]
	if not p or p.seen[key] then return end
	p.seen[key] = true
	p.dirty = true
	syncProfile(player)
	FxRemote:FireClient(player, "collected", name)
	for _, id in ipairs(Shared.COLLECTION) do
		if not p.seen[id] then return end
	end
	awardBadge(player, "collector")
end

-- The angle (degrees, 0 = north) from one spot to another, and a direction from an angle.
local function angleTo(from, to)
	local d = to - from
	return math.deg(math.atan2(d.X, -d.Z))
end

-- How close point p comes to the line from a to b, on the ground plane.
local function segDist(p, a, b)
	local ab = (b - a) * flat
	local t = 0
	if ab.Magnitude > 0.001 then
		t = math.clamp(((p - a) * flat):Dot(ab) / ab:Dot(ab), 0, 1)
	end
	return ((a + ab * t - p) * flat).Magnitude
end

-- (For the other parts.)
G.addSouls, G.angleTo, G.listOf, G.loadProfile, G.markSeen, G.profiles = addSouls, angleTo, listOf, loadProfile, markSeen, profiles
G.runSouls, G.segDist, G.syncProfile, G.withRetries = runSouls, segDist, syncProfile, withRetries
return true
