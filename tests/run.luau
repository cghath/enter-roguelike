-- Tests for the game's shared data and rules (src/ReplicatedStorage/GShared.lua), run outside Studio with the
-- plain Luau interpreter. Run them with:  python tools/check.py  (it runs them along with the other checks).
--
-- The Luau interpreter can't read files and won't let a script set another one's globals, so check.py first writes
-- tests/build/sources.luau, which returns GShared's source as a string. This file loads that with loadstring, with
-- the stand-ins from tests/roblox_stub.luau as its Roblox globals (Color3, Vector3, Random and so on). Line numbers
-- in errors are GShared.lua's own.
--
-- Each test prints PASS or FAIL (with what was wrong); any failure makes the script end in an error, so luau exits 1.
-- xfail marks a test that fails because of a known bug: it prints XFAIL and doesn't fail the run, but once the bug
-- is fixed it prints XPASS and fails, so the mark gets taken off.

local Stub = require("./roblox_stub")
local sources = require("./build/sources")

local function loadModule(name)
	local chunk, err = loadstring(sources[name], "=" .. name)
	assert(chunk, err)
	local env = setmetatable(table.clone(Stub), { __index = getfenv(1) })
	setfenv(chunk, env)
	return chunk()
end

local Shared = loadModule("GShared.lua")
local Random, Vector3 = Stub.Random, Stub.Vector3

-- Test helpers --------------------------------------------------------------------------------------------------
local tests = {}
-- fn gets bad(message, ...): call it for each thing that's wrong (formatted like string.format), so one run lists
-- every problem rather than stopping at the first.
local function test(name, fn) table.insert(tests, { name = name, fn = fn }) end
local function xfail(name, why, fn) table.insert(tests, { name = name, fn = fn, xfail = why }) end

local function count(t)
	local n = 0
	for _ in pairs(t) do n += 1 end
	return n
end
local function deepEqual(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end
local function near(a, b, tolerance) return math.abs(a - b) <= (tolerance or 1e-6) end
local SIDES = { N = true, S = true, E = true, W = true }
local OPPOSITE = { N = "S", S = "N", E = "W", W = "E" }

-- Data consistency -----------------------------------------------------------------------------------------------
test("every Bestiary entry is an enemy, a golden enemy or keeper_master", function(bad)
	local seen = {}
	for _, id in ipairs(Shared.COLLECTION) do
		if seen[id] then bad("%s is listed twice", id) end
		seen[id] = true
		local kind = string.match(id, "^(.+)_golden$")
		if id ~= "keeper_master" and not Shared.ENEMIES[id] and not (kind and Shared.ENEMIES[kind]) then
			bad("%s is no enemy", id)
		end
	end
	for kind in pairs(Shared.ENEMIES) do
		if not seen[kind] then bad("enemy %s has no Bestiary entry", kind) end
	end
end)

test("the Hall of Souls, souls and possessable lists name real enemies", function(bad)
	local shown = {}
	for _, kind in ipairs(Shared.BESTIARY_KINDS) do
		if not Shared.ENEMIES[kind] then bad("BESTIARY_KINDS: %s is no enemy", kind) end
		shown[kind] = true
	end
	for kind in pairs(Shared.ENEMIES) do
		if not shown[kind] then bad("BESTIARY_KINDS is missing %s", kind) end
		if not Shared.SOULS[kind] then bad("SOULS has nothing for %s", kind) end
	end
	for kind in pairs(Shared.SOULS) do
		if not Shared.ENEMIES[kind] then bad("SOULS: %s is no enemy", kind) end
	end
	for _, kind in ipairs(Shared.POSSESSABLE) do
		local e = Shared.ENEMIES[kind]
		if not e then bad("POSSESSABLE: %s is no enemy", kind)
		elseif e.boss then bad("POSSESSABLE: %s is a boss", kind)
		elseif not (e.bodyHP and e.decay and e.walk and e.attack) then bad("POSSESSABLE: %s has no body stats", kind) end
	end
end)

test("every enemy's attack exists, and every non-boss has one", function(bad)
	for kind, e in pairs(Shared.ENEMIES) do
		if e.attack and not Shared.ATTACKS[e.attack] then bad("%s attacks with %s, which doesn't exist", kind, e.attack) end
		if not e.boss and not e.attack then bad("%s has no attack", kind) end
		if not (e.name and e.hp and e.radius and e.speed) then bad("%s is missing name/hp/radius/speed", kind) end
		if e.floor and not Shared.FLOORS[e.floor] then bad("%s is on floor %s, which doesn't exist", kind, tostring(e.floor)) end
	end
end)

test("every gun has damage, cooldown and speed, and its other forms exist", function(bad)
	for id, a in pairs(Shared.ATTACKS) do
		if a.gun then
			for _, key in ipairs({ "damage", "cooldown", "speed" }) do
				if type(a[key]) ~= "number" or a[key] <= 0 then bad("%s has no %s", id, key) end
			end
		end
		if not a.angles and not a.ring then bad("%s has no angles or ring", id) end
		if a.trick and not Shared.ATTACKS[a.trick] then bad("%s turns into %s, which doesn't exist", id, a.trick) end
		if a.split and not Shared.ATTACKS[a.split] then bad("%s splits into %s, which doesn't exist", id, a.split) end
		if a.floor and not Shared.FLOORS[a.floor] then bad("%s is on floor %s, which doesn't exist", id, tostring(a.floor)) end
	end
end)

test("the Forge, default and retired guns are real guns", function(bad)
	local seen = {}
	for _, item in ipairs(Shared.GUN_SHOP) do
		local a = Shared.ATTACKS[item.id]
		if not (a and a.gun and not a.form) then bad("GUN_SHOP: %s is no gun", item.id) end
		if a and a.found then bad("GUN_SHOP: %s is a found-only gun", item.id) end
		if seen[item.id] then bad("GUN_SHOP: %s is listed twice", item.id) end
		if type(item.cost) ~= "number" or item.cost <= 0 then bad("GUN_SHOP: %s has no cost", item.id) end
		seen[item.id] = true
	end
	for _, id in ipairs(Shared.DEFAULT_GUNS) do
		if not (Shared.ATTACKS[id] and Shared.ATTACKS[id].gun) then bad("DEFAULT_GUNS: %s is no gun", id) end
	end
	for id in pairs(Shared.RETIRED_GUNS) do
		if Shared.ATTACKS[id] then bad("RETIRED_GUNS: %s is still in the game", id) end
	end
end)

test("every card has an id, name and rarity with odds, and CARD_BY_ID has them all", function(bad)
	for i, c in ipairs(Shared.CARDS) do
		if not (c.id and c.name and c.rarity) then bad("card %d is missing id/name/rarity", i) end
		if c.rarity and not Shared.CARD_ODDS[c.rarity] then bad("card %s: rarity %s has no CARD_ODDS", tostring(c.id), c.rarity) end
		if c.rarity and not Shared.CARD_ODDS_MASTER[c.rarity] then bad("card %s: rarity %s has no CARD_ODDS_MASTER", tostring(c.id), c.rarity) end
		if c.id and Shared.CARD_BY_ID[c.id] ~= c then bad("CARD_BY_ID[%s] isn't that card (is the id used twice?)", c.id) end
	end
	if count(Shared.CARD_BY_ID) ~= #Shared.CARDS then bad("CARD_BY_ID has %d cards, CARDS %d", count(Shared.CARD_BY_ID), #Shared.CARDS) end
	for rarity in pairs(Shared.CARD_ODDS) do
		local any = false
		for _, c in ipairs(Shared.CARDS) do any = any or c.rarity == rarity end
		if not any then bad("no card is %s, but CARD_ODDS deals them", rarity) end
	end
end)

test("rooms have unique ids on real floors, and ROOM_BY_ID has them all", function(bad)
	local seen = {}
	for _, r in ipairs(Shared.ROOMS) do
		if seen[r.id] then bad("room id %s is used twice", r.id) end
		seen[r.id] = true
		if not Shared.FLOORS[r.floor] then bad("%s is on floor %s, which doesn't exist", r.id, tostring(r.floor)) end
		if Shared.ROOM_BY_ID[r.id] ~= r then bad("ROOM_BY_ID[%s] isn't that room", r.id) end
		for _, side in ipairs(r.doors or {}) do
			if not SIDES[side] then bad("%s has a door on side %s", r.id, tostring(side)) end
		end
		if r.lockedBy then
			local by = Shared.ROOM_BY_ID[r.lockedBy]
			if not by then bad("%s is locked by %s, which doesn't exist", r.id, r.lockedBy)
			elseif by.floor ~= r.floor then bad("%s is locked by %s, on another floor", r.id, r.lockedBy) end
		end
	end
end)

test("every floor has a landing, armory, chest room and boss room, and a boss", function(bad)
	for f, floor in ipairs(Shared.FLOORS) do
		local kinds = { start = f == 1 and "start" or "landing", armory = "armory", reliquary = "chest", crypt = "boss" }
		for id, kind in pairs(kinds) do
			local r = Shared.floorRoom(f, id)
			if not r then bad("floor %d has no %s", f, id)
			elseif r.kind ~= kind then bad("floor %d's %s is a %s room, not %s", f, id, tostring(r.kind), kind) end
		end
		local boss = Shared.ENEMIES[floor.boss]
		if not (boss and boss.boss) then bad("floor %d's boss %s is no boss", f, tostring(floor.boss)) end
		if type(floor.hp) ~= "number" then bad("floor %d has no hp", f) end
	end
end)

test("rooms on a floor don't overlap", function(bad)
	for i, a in ipairs(Shared.ROOMS) do
		for j = i + 1, #Shared.ROOMS do
			local b = Shared.ROOMS[j]
			if a.floor == b.floor and math.abs(a.x - b.x) < (a.w + b.w) / 2 and math.abs(a.z - b.z) < (a.d + b.d) / 2 then
				bad("%s and %s overlap", a.id, b.id)
			end
		end
	end
end)

test("corridors join doors of two rooms on one floor, face to face and in line", function(bad)
	local used = {}
	for i, c in ipairs(Shared.CORRIDORS) do
		local a, b = Shared.ROOM_BY_ID[c[1]], Shared.ROOM_BY_ID[c[3]]
		local name = string.format("corridor %d (%s %s - %s %s)", i, tostring(c[1]), tostring(c[2]), tostring(c[3]), tostring(c[4]))
		if not a or not b then bad("%s: no such room", name) continue end
		if a.floor ~= b.floor then bad("%s: the rooms are on different floors", name) end
		for _, end_ in ipairs({ { a, c[2] }, { b, c[4] } }) do
			local room, side = end_[1], end_[2]
			if not SIDES[side] then bad("%s: %s isn't a side", name, tostring(side))
			elseif not table.find(room.doors or {}, side) then bad("%s: %s has no door on side %s", name, room.id, side) end
			local key = room.id .. " " .. tostring(side)
			if used[key] then bad("%s: the %s door is already used by %s", name, key, used[key]) end
			used[key] = name
		end
		if OPPOSITE[c[2]] ~= c[4] then bad("%s: the doors don't face each other", name) end
		if SIDES[c[2]] and SIDES[c[4]] then
			local p, q = Shared.doorSpot(a, c[2]), Shared.doorSpot(b, c[4])
			local alongZ = c[2] == "N" or c[2] == "S"
			if (alongZ and p.X ~= q.X) or (not alongZ and p.Z ~= q.Z) then bad("%s: the doors aren't in line", name) end
		end
	end
	for _, r in ipairs(Shared.ROOMS) do
		for _, side in ipairs(r.doors or {}) do
			if not used[r.id .. " " .. side] then bad("%s's %s door leads nowhere", r.id, side) end
		end
	end
end)

test("secrets join a room's wall to a hidden room on the same floor", function(bad)
	for _, s in ipairs(Shared.SECRETS) do
		local room, to = Shared.ROOM_BY_ID[s.room], Shared.ROOM_BY_ID[s.to]
		if not room or not to then bad("secret %s: no such room", s.id) continue end
		if room.floor ~= to.floor then bad("secret %s: the rooms are on different floors", s.id) end
		if to.kind ~= "secret" then bad("secret %s leads to %s, which isn't a secret room", s.id, to.id) end
		if not SIDES[s.side] then bad("secret %s: %s isn't a side", s.id, tostring(s.side))
		elseif table.find(room.doors or {}, s.side) then bad("secret %s: %s already has a door on side %s", s.id, room.id, s.side) end
		if not (s.kind == "crack" or s.kind == "lever" or s.kind == "stars" or s.kind == "clock") then bad("secret %s: unknown kind %s", s.id, tostring(s.kind)) end
		if s.kind == "clock" then
			local clue = s.clue and Shared.ROOM_BY_ID[s.clue.room]
			if not clue then bad("secret %s: its clue's room doesn't exist", s.id)
			elseif clue.floor ~= room.floor then bad("secret %s: its clue is on another floor", s.id) end
		end
	end
end)

test("every fight room has layouts, a tier and a wave pool to draw two waves from", function(bad)
	for _, r in ipairs(Shared.ROOMS) do
		if r.kind == "fight" then
			local layouts = Shared.LAYOUTS[r.base]
			if not layouts or #layouts == 0 then bad("%s has no layouts (Shared.LAYOUTS.%s)", r.id, r.base) end
			local tier = Shared.ROOM_TIER[r.base]
			if not tier then bad("%s has no ROOM_TIER", r.id) continue end
			local own = Shared.FLOORS[r.floor].waves
			local pool = own and own[tier] or Shared.WAVE_POOLS[math.min(#Shared.WAVE_POOLS, tier + r.floor - 1)]
			if not pool or #pool < 2 then bad("%s's wave pool has fewer than two waves", r.id) end
		end
	end
end)

test("every wave names real, non-boss enemies", function(bad)
	local pools = { WAVE_POOLS = Shared.WAVE_POOLS }
	for f, floor in ipairs(Shared.FLOORS) do
		if floor.waves then pools["FLOORS[" .. f .. "].waves"] = floor.waves end
	end
	for where, tiers in pairs(pools) do
		for t, pool in ipairs(tiers) do
			for w, wave in ipairs(pool) do
				for kind, n in pairs(wave) do
					local e = Shared.ENEMIES[kind]
					if not e or e.boss then bad("%s tier %d wave %d: %s isn't a regular enemy", where, t, w, kind) end
					if type(n) ~= "number" or n < 1 then bad("%s tier %d wave %d: %s count is %s", where, t, w, kind, tostring(n)) end
				end
			end
		end
	end
	for _, r in ipairs(Shared.ROOMS) do
		for i, wave in ipairs(r.waves or {}) do
			for kind in pairs(wave) do
				if not Shared.ENEMIES[kind] then bad("%s wave %d: %s is no enemy", r.id, i, kind) end
			end
		end
	end
end)

test("difficulty tiers unlock one after another", function(bad)
	local seen = {}
	for i, d in ipairs(Shared.DIFFICULTY) do
		if seen[d.id] then bad("difficulty %s is listed twice", d.id) end
		seen[d.id] = true
		if i == 1 then
			if d.unlock then bad("the first tier (%s) needs unlocking", d.id) end
		elseif d.unlock ~= "beat_" .. Shared.DIFFICULTY[i - 1].id then
			bad("%s unlocks from %s, not beat_%s", d.id, tostring(d.unlock), Shared.DIFFICULTY[i - 1].id)
		end
		for _, key in ipairs({ "hp", "count", "speed", "fire", "souls" }) do
			if type(d[key]) ~= "number" then bad("%s has no %s", d.id, key) end
		end
	end
end)

test("cosmetics have unique ids in COSMETIC_BY_ID, and earned ones name real trophies", function(bad)
	local seen, n = {}, 0
	local trophies = { keeper_master = true }
	for _, d in ipairs(Shared.DIFFICULTY) do trophies["beat_" .. d.id] = true end
	for _, list in ipairs({ Shared.TRAILS, Shared.POSSESS_FX, Shared.GUN_SKINS }) do
		for _, c in ipairs(list) do
			n += 1
			if seen[c.id] then bad("cosmetic id %s is used twice", c.id) end
			seen[c.id] = true
			if Shared.COSMETIC_BY_ID[c.id] ~= c then bad("COSMETIC_BY_ID[%s] isn't that cosmetic", c.id) end
			if c.earn and not trophies[c.earn] then bad("%s is earned with %s, which isn't a trophy", c.id, c.earn) end
			if not (c.pass or c.earn or c.vip or c.souls) then bad("%s has no way to get it (pass, earn, vip or souls)", c.id) end
		end
	end
	if count(Shared.COSMETIC_BY_ID) ~= n then bad("COSMETIC_BY_ID has %d, the lists %d", count(Shared.COSMETIC_BY_ID), n) end
end)

test("gun skins each have a whole look, and a fair souls price", function(bad)
	for _, c in ipairs(Shared.GUN_SKINS) do
		if c.tint then
			if type(c.shell) ~= "number" or c.shell <= 0 or c.shell >= 1 then bad("%s's shell should be see-through (between 0 and 1)", c.id) end
		elseif not (c.color and type(c.material) == "string") then
			bad("%s has neither a tint nor a colour and material", c.id)
		end
		if c.souls and (c.souls <= 0 or c.souls ~= math.floor(c.souls)) then bad("%s costs %s souls", c.id, tostring(c.souls)) end
		if c.souls and c.pass then bad("%s is both a pass and bought with souls", c.id) end
	end
end)

test("every floor and boss has music", function(bad)
	if #Shared.MUSIC.floors ~= #Shared.FLOORS then bad("%d floor tracks for %d floors", #Shared.MUSIC.floors, #Shared.FLOORS) end
	for f, floor in ipairs(Shared.FLOORS) do
		if not Shared.MUSIC.bosses[floor.boss] then bad("floor %d's boss %s has no track", f, tostring(floor.boss)) end
	end
end)

test("lists kept by floor have an entry for every floor", function(bad)
	for _, item in ipairs(Shared.MERCHANT) do
		if item.costs then
			for f in ipairs(Shared.FLOORS) do
				local cost = Shared.merchantCost(item, f)
				if item.costs[f] == nil then bad("the merchant's %s has no price for floor %d", item.id, f) end
				if f > 1 and cost < Shared.merchantCost(item, f - 1) then bad("the merchant's %s is cheaper on floor %d than below it", item.id, f) end
			end
		end
	end
end)

test("a floor's waves only hold enemies from that floor or below", function(bad)
	for f, floor in ipairs(Shared.FLOORS) do
		for t, pool in ipairs(floor.waves or {}) do
			for w, wave in ipairs(pool) do
				for kind in pairs(wave) do
					local e = Shared.ENEMIES[kind]
					if e and (e.floor or 1) > f then bad("floor %d tier %d wave %d: %s is from floor %d, higher up", f, t, w, kind, e.floor) end
				end
			end
		end
	end
end)

test("only the top floor's boss ends the run, and every floor's boss is its own", function(bad)
	-- (Runs.lua wins the run on the boss of floor #FLOORS and raises stairs for every other: adding a floor moves the
	-- end, and the unlocks with it, so a boss on two floors would end the run early or never.)
	local seen = {}
	for f, floor in ipairs(Shared.FLOORS) do
		if seen[floor.boss] then bad("%s is the boss of floors %d and %d", floor.boss, seen[floor.boss], f) end
		seen[floor.boss] = f
		local e = Shared.ENEMIES[floor.boss]
		if e and e.floor and e.floor ~= f then bad("floor %d's boss %s says it's on floor %d", f, floor.boss, e.floor) end
	end
	local top = Shared.FLOORS[#Shared.FLOORS]
	if top.boss ~= "heartwood" then bad("the top floor's boss is %s, not the Heartwood", tostring(top.boss)) end
end)

test("the Dawnlit Garden has the plan's 13 rooms, 7 of them fights, and the Hedge Court is on the only way north", function(bad)
	local rooms, fights = 0, 0
	for _, r in ipairs(Shared.ROOMS) do
		if r.floor == 5 then
			rooms += 1
			if r.kind == "fight" then fights += 1 end
		end
	end
	if rooms ~= 13 or fights ~= 7 then bad("floor 5 has %d rooms and %d fights, not 13 and 7", rooms, fights) end
	-- (Every way to the Crown passes the Hedge Court: the only corridor into the Long Pergola comes from it, and the only
	-- one into the Crown from the Pergola.)
	local into = {}
	for _, c in ipairs(Shared.CORRIDORS) do
		for _, pair in ipairs({ { c[1], c[3] }, { c[3], c[1] } }) do
			into[pair[2]] = into[pair[2]] or {}
			table.insert(into[pair[2]], pair[1])
		end
	end
	if not deepEqual(into.crypt5 or {}, { "pergola5" }) then bad("the Crown can be reached from %s", table.concat(into.crypt5 or {}, ", ")) end
	local pergola = into.pergola5 or {}
	table.sort(pergola)
	if not deepEqual(pergola, { "crypt5", "hedgecourt5" }) then bad("the Long Pergola joins %s", table.concat(pergola, ", ")) end
end)

test("every thing to read has words and a real floor-5 room, and every one with a prompt fits its card", function(bad)
	local seen, readable = {}, 0
	for i, piece in ipairs(Shared.LORE) do
		local name = tostring(piece.id or i)
		if seen[name] then bad("%s is listed twice", name) end
		seen[name] = true
		if Shared.LORE_BY_ID[name] ~= piece then bad("LORE_BY_ID[%s] isn't that piece", name) end
		local room = Shared.ROOM_BY_ID[piece.room or ""]
		if not room then bad("%s is in %s, which isn't a room", name, tostring(piece.room))
		elseif room.floor ~= 5 then bad("%s is in %s, on floor %d", name, room.id, room.floor) end
		if Stub.typeof(piece.at) ~= "Vector3" then bad("%s has no spot", name) end
		local words = (piece.lines and #piece.lines > 0) or (piece.pages and #piece.pages > 0) or (piece.fortunes and #piece.fortunes > 0) or (type(piece.ring) == "string" and piece.ring ~= "")
		if not words then bad("%s has no words", name) end
		if piece.ring and not (piece.r and piece.r > 0) then bad("%s's ring has no radius", name) end
		if (piece.w or piece.d) and not (piece.w and piece.d and piece.lines) then bad("%s's words in the floor need w, d and lines", name) end
		if piece.prompt then
			readable += 1
			local action, object = piece.prompt[1], piece.prompt[2]
			if type(action) ~= "string" or action == "" or type(object) ~= "string" or object == "" then bad("%s's prompt has no label", name) end
			if piece.fortunes and type(piece.intro) ~= "string" then bad("%s's fortunes have no intro", name) end
			local pages = piece.pages and #piece.pages or piece.fortunes and #piece.fortunes or 1
			for n = 1, pages do
				local title, text = Shared.loreText(piece, n)
				if not title or not text or text == "" then bad("%s page %d has no card", name, n) continue end
				-- (Three lines at most, short enough for a landscape phone's card.)
				local _, breaks = string.gsub(text, "\n", "")
				if breaks > 2 or #text > 120 then bad("%s page %d is too long for the card (%d letters, %d lines)", name, n, #text, breaks + 1) end
			end
			if Shared.loreText(piece, pages + 1) or Shared.loreText(piece, 0) then bad("%s has a card past its last page", name) end
		elseif Shared.loreText(piece, 1) then
			bad("%s has no prompt but makes a card", name)
		end
	end
	if readable < 3 then bad("only %d pieces can be read (the plan asks for at least 3)", readable) end
	-- (Words in a floor are too small to read on a phone from where the camera sits: every one has a card too, and the
	-- card says what the floor says.)
	for _, piece in ipairs(Shared.LORE) do
		if (piece.ring or piece.w) and not piece.prompt then bad("%s's words in the floor have no prompt to read them by", piece.id) end
		local _, text = Shared.loreText(piece, 1)
		if piece.ring and text ~= piece.ring then bad("%s's card doesn't show its ring's words", piece.id) end
		if piece.w and piece.lines and text ~= table.concat(piece.lines, "\n") then bad("%s's card doesn't show its floor's words", piece.id) end
	end
	local ids = {}
	for _, id in ipairs({ "sundial", "toolwall", "spring" }) do
		local piece = Shared.LORE_BY_ID[id]
		if not (piece and piece.prompt) then bad("%s can't be read by a prompt", id) else table.insert(ids, piece.prompt[2]) end
	end
	if table.concat(ids, ", ") ~= "Sundial, Chalk words, Seed drawers" then bad("the floor words' cards are titled %s", table.concat(ids, ", ")) end
	if Shared.loreText(nil, 1) or Shared.loreText({}, 1) then bad("loreText made a card from nothing") end
end)

-- Whether a box (half sizes hx, hz, at x, z) comes within margin of any of the room's hedges in any of its layouts.
local function hitsLayout(room, x, z, hx, hz, margin)
	for li, layout in ipairs(Shared.LAYOUTS[room.base] or {}) do
		for _, p in ipairs(layout) do
			local h = (p[3] or 4) / 2
			if math.abs(x - p[1]) < h + hx + margin and math.abs(z - p[2]) < h + hz + margin then return li end
		end
	end
	return nil
end

test("the garden's words and prompts sit inside their rooms and clear of every layout's hedges", function(bad)
	for _, piece in ipairs(Shared.LORE) do
		local room = Shared.ROOM_BY_ID[piece.room or ""]
		if not room or Stub.typeof(piece.at) ~= "Vector3" then continue end
		local x, z = piece.at.X, piece.at.Z
		if piece.ring then
			-- (The ring of letters, 1.6 deep, against each hedge's nearest and farthest corners.)
			for li, layout in ipairs(Shared.LAYOUTS[room.base] or {}) do
				for _, p in ipairs(layout) do
					local h = (p[3] or 4) / 2
					local nx, nz = math.max(0, math.abs(p[1] - x) - h), math.max(0, math.abs(p[2] - z) - h)
					local fx, fz = math.abs(p[1] - x) + h, math.abs(p[2] - z) + h
					if math.sqrt(nx * nx + nz * nz) < piece.r + 1 and math.sqrt(fx * fx + fz * fz) > piece.r - 1 then
						bad("%s's ring runs under a hedge in layout %d of %s", piece.id, li, room.id)
					end
				end
			end
			if math.abs(x) + piece.r + 1 > room.w / 2 or math.abs(z) + piece.r + 1 > room.d / 2 then bad("%s's ring leaves %s", piece.id, room.id) end
		else
			local hx, hz = (piece.w or 2) / 2, (piece.d or 2) / 2
			local li = hitsLayout(room, x, z, hx, hz, 0.5)
			if li then bad("%s is under a hedge in layout %d of %s", piece.id, li, room.id) end
			if math.abs(x) + hx > room.w / 2 or math.abs(z) + hz > room.d / 2 then bad("%s is outside %s", piece.id, room.id) end
		end
	end
end)

test("the garden's two secrets are floor 3's kinds in floor 3's places, and every star (or flowerbed) is clear of the hedges", function(bad)
	local function offset(id)
		local r = Shared.ROOM_BY_ID[id]
		return r and Vector3.new(r.x - Shared.FLOORS[r.floor].x, 0, r.z)
	end
	local mine = {}
	for _, s in ipairs(Shared.SECRETS) do
		local room = Shared.ROOM_BY_ID[s.room]
		if room and room.floor == 5 then table.insert(mine, s) end
		if room and s.kind == "stars" then
			for k, star in ipairs(s.stars or {}) do
				local li = hitsLayout(room, star.X, star.Z, 2.6, 2.6, 0)
				if li then bad("secret %s: star %d is under a hedge in layout %d", s.id, k, li) end
			end
		end
		if s.look and s.look ~= "brambles" and s.look ~= "beds" then bad("secret %s: unknown look %s", s.id, tostring(s.look)) end
		if s.look == "brambles" and (s.kind ~= "crack" or type(s.hint) ~= "string") then bad("secret %s: brambles are a cracked wall with a hint", s.id) end
		if s.look == "beds" and (s.kind ~= "stars" or type(s.lit) ~= "string") then bad("secret %s: flowerbeds are stars, with what blooming says", s.id) end
	end
	if #mine ~= 2 then bad("floor 5 has %d secrets, not 2", #mine) end
	for _, s in ipairs(mine) do
		local twin
		for _, t in ipairs(Shared.SECRETS) do
			local room = Shared.ROOM_BY_ID[t.room]
			if room and room.floor == 3 and t.kind == s.kind then twin = t end
		end
		if not twin then bad("secret %s: floor 3 has no %s secret", s.id, s.kind) continue end
		if s.side ~= twin.side then bad("secret %s is on side %s, floor 3's on %s", s.id, s.side, twin.side) end
		if offset(s.room) ~= offset(twin.room) then bad("secret %s's room isn't where floor 3's is", s.id) end
		if offset(s.to) ~= offset(twin.to) or Shared.ROOM_BY_ID[s.to].base ~= Shared.ROOM_BY_ID[twin.to].base then
			bad("secret %s leads to %s, not floor 5's copy of %s", s.id, s.to, twin.to)
		end
		if s.kind == "stars" and not deepEqual(s.stars, twin.stars) then bad("secret %s's beds aren't floor 3's star spots", s.id) end
	end
end)

test("tier unlocks and trophies keep their saved names", function(bad)
	-- (Saves hold "beat_normal" and "beat_hard"; renaming a tier would take away what players have earned.)
	local want = { "normal", "hard", "nightmare" }
	for i, id in ipairs(want) do
		local d = Shared.DIFFICULTY[i]
		if not d or d.id ~= id then bad("tier %d is %s, not %s", i, d and d.id or "missing", id) end
	end
	if Shared.DIFFICULTY[2] and Shared.DIFFICULTY[2].unlock ~= "beat_normal" then bad("Hard isn't unlocked by beat_normal") end
	if Shared.DIFFICULTY[3] and Shared.DIFFICULTY[3].unlock ~= "beat_hard" then bad("Nightmare isn't unlocked by beat_hard") end
	for _, c in ipairs({ "haunted", "embers", "nightmare" }) do
		local earn = Shared.COSMETIC_BY_ID[c] and Shared.COSMETIC_BY_ID[c].earn
		if earn and not string.match(earn, "^beat_") then bad("%s is earned with %s, not a beat_ trophy", c, earn) end
	end
end)

test("every enemy has a death sound, every body a golden Bestiary entry, and every non-boss can be possessed", function(bad)
	local families = { Bone = true, Fire = true, Ghoul = true, Ghost = true, Metal = true, Stone = true, Magic = true, Bell = true }
	local collected, possessable = {}, {}
	for _, id in ipairs(Shared.COLLECTION) do collected[id] = true end
	for _, kind in ipairs(Shared.POSSESSABLE) do possessable[kind] = true end
	for kind, e in pairs(Shared.ENEMIES) do
		local family = Shared.DEATH_SOUNDS[kind]
		if not family then bad("%s has no death sound", kind) elseif not families[family] then bad("%s dies with %s, a sound the screen doesn't have", kind, family) end
		if not e.boss and not possessable[kind] then bad("%s can't be possessed", kind) end
		-- (A mini boss is never golden, so a golden entry for it could never be filled.)
		if possessable[kind] and not e.mini and not collected[kind .. "_golden"] then bad("%s has no golden Bestiary entry", kind) end
		if e.mini and collected[kind .. "_golden"] then bad("%s is a mini boss, never golden, but has a golden Bestiary entry", kind) end
	end
	for kind in pairs(Shared.DEATH_SOUNDS) do
		if not Shared.ENEMIES[kind] then bad("DEATH_SOUNDS: %s is no enemy", kind) end
	end
end)

test("lobbed attacks say how far, how long and how big", function(bad)
	for id, a in pairs(Shared.ATTACKS) do
		if a.lob then
			for _, key in ipairs({ "range", "flight", "damage", "blast" }) do
				if type(a[key]) ~= "number" or a[key] <= 0 then bad("%s is lobbed but has no %s", id, key) end
			end
		end
	end
end)

test("each floor's own enemies turn up in its waves", function(bad)
	for f, floor in ipairs(Shared.FLOORS) do
		if floor.waves then
			local used = {}
			for _, pool in ipairs(floor.waves) do
				for _, wave in ipairs(pool) do
					for kind in pairs(wave) do used[kind] = true end
				end
			end
			for kind, e in pairs(Shared.ENEMIES) do
				if e.floor == f and not e.boss and not e.mini and not used[kind] then bad("floor %d's %s is in none of its waves", f, kind) end
			end
		end
	end
end)

test("each floor's boss is tougher than the one below", function(bad)
	-- (Health is the boss's hp times its floor's; players and the tier multiply every boss alike.)
	local last = 0
	for f, floor in ipairs(Shared.FLOORS) do
		local e = Shared.ENEMIES[floor.boss]
		local hp = e and e.hp * floor.hp or 0
		if hp <= last then bad("floor %d's boss has %s health, not more than %s below it", f, tostring(hp), tostring(last)) end
		last = hp
	end
	local h = Shared.ENEMIES.heartwood
	if h and not near(h.hp * Shared.FLOORS[5].hp, 672) then bad("the Heartwood has %s health on Normal alone, not the plan's 672", tostring(h.hp * Shared.FLOORS[5].hp)) end
end)

test("the Heartwood's fight keeps the plan's numbers, and wakes real enemies", function(bad)
	local H = Shared.HEARTWOOD
	if not H then bad("there is no Shared.HEARTWOOD") return end
	if not (H.heart < H.rage and H.rage < 1) then bad("its heart opens at %s, not below its rage at %s", tostring(H.heart), tostring(H.rage)) end
	-- The bullets in each pattern, as the plan counts them (docs/FLOOR5-PLAN.md, part 4).
	local spots = #Shared.rootSpots(H.rootbreak.to)
	if spots ~= 14 then bad("a full root has %d spots, not 14", spots) end
	if #Shared.rootSpots(20) ~= 4 then bad("a root 20 studs to a wall has %d spots, not 4 (8, 12, 16, 20)", #Shared.rootSpots(20)) end
	if #Shared.rootSpots(5) ~= 0 then bad("a root blocked right by the trunk still has spots") end
	local counts = {
		rootbreak = #Shared.rootAngles(0, false) * spots * 2,
		rage = #Shared.rootAngles(0, true) * spots * 2,
		petalfall = H.petalfall.casts * H.petalfall.petals,
		seedfall = H.seedfall.pods * 8,
		bloom = math.ceil(H.bloom.length / H.bloom.every) * H.bloom.arms,
	}
	local want = { rootbreak = 84, rage = 140, petalfall = 42, seedfall = 48, bloom = 135 }
	for k, n in pairs(want) do
		if counts[k] ~= n then bad("%s fires %d bullets, not %d", k, counts[k], n) end
	end
	-- (The roots are aimed at you and spread evenly either side.)
	local three, five = Shared.rootAngles(10, false), Shared.rootAngles(10, true)
	if not deepEqual(three, { -20, 10, 40 }) then bad("three roots at 10 degrees go at %s", table.concat(three, ", ")) end
	if not deepEqual(five, { -34, -12, 10, 32, 54 }) then bad("five roots at 10 degrees go at %s", table.concat(five, ", ")) end
	-- Each pattern's roots and pods all go off before it ends.
	local R = H.rootbreak
	if (R.rageRoots - 1) * R.gap + R.warn > R.length then bad("the last root breaks after the rootbreak is over") end
	if R.warn > H.rest then bad("a root in a rest warns longer than the rest") end
	if (H.seedfall.pods - 1) * H.seedfall.gap > H.seedfall.length then bad("not every seed pod is lobbed in time") end
	if (H.petalfall.casts - 1) * H.petalfall.gap > H.petalfall.length then bad("not every petal cast falls in time") end
	local last = 1
	for i, s in ipairs(H.summons) do
		if not (s.at < last and s.at > 0) then bad("summon %d is at %s, not below the one before", i, tostring(s.at)) end
		last = s.at
		if type(s.banner) ~= "string" or s.banner == "" then bad("summon %d has no banner", i) end
		for _, kind in ipairs(s.kinds) do
			local e = Shared.ENEMIES[kind]
			if not e or e.boss or e.mini then bad("summon %d wakes %s, which isn't a regular enemy", i, kind)
			elseif (e.floor or 1) > 5 then bad("summon %d wakes %s, from above the garden", i, kind) end
		end
	end
end)

test("the Hedge Court holds the Hedgewarden: a mini boss, not the floor's boss, possessable, with the plan's health", function(bad)
	local room = Shared.ROOM_BY_ID.hedgecourt5
	if not room then bad("there is no Hedge Court") return end
	if room.kind ~= "fight" or room.mini ~= "warden" then bad("the Hedge Court is a %s room with mini %s", tostring(room.kind), tostring(room.mini)) end
	local w = Shared.ENEMIES.warden
	if not w then bad("there is no Hedgewarden") return end
	if not w.mini then bad("the Hedgewarden isn't a mini boss") end
	-- (Any boss's death ends the floor and raises the stairs, or wins the run: Runs.lua.)
	if w.boss then bad("the Hedgewarden is a boss, so killing it would end the floor") end
	if Shared.FLOORS[5].boss == "warden" then bad("the Hedgewarden is the floor's boss") end
	if not table.find(Shared.POSSESSABLE, "warden") then bad("the Hedgewarden can't be possessed") end
	if not (w.shield and w.shield > 0 and w.shield < 1) then bad("the Hedgewarden's front doesn't let some damage through") end
	if not Shared.ATTACKS[w.attack].shield then bad("the Hedgewarden's body has no front shield") end
	-- (The plan's 256 was tuned down to 208 with a wider front share, 2026-11-10: see "the Hedgewarden's fight takes".)
	if not near(w.hp * Shared.FLOORS[5].hp, 208) then bad("the Hedgewarden has %s health on Normal alone, not the tuned 208", tostring(w.hp * Shared.FLOORS[5].hp)) end
	if Shared.SOULS.warden ~= 30 then bad("the Hedgewarden pays %s souls, not 30", tostring(Shared.SOULS.warden)) end
	-- No other room or wave holds it.
	for _, r in ipairs(Shared.ROOMS) do
		if r.mini and r ~= room then bad("%s has a mini boss too", r.id) end
	end
	for f, floor in ipairs(Shared.FLOORS) do
		for t, pool in ipairs(floor.waves or {}) do
			for i, wave in ipairs(pool) do
				for kind in pairs(wave) do
					if Shared.ENEMIES[kind] and Shared.ENEMIES[kind].mini then bad("floor %d tier %d wave %d holds the mini boss %s", f, t, i, kind) end
				end
			end
		end
	end
end)

test("a blocked hit says its kind: reduced through a shield, full off a tower shield, stone off stone", function(bad)
	local E = Shared.ENEMIES
	local want = { knight = "reduced", warden = "reduced", bulwark = "full" }
	for kind, def in pairs(E) do
		if def.shield then
			if type(def.shield) ~= "number" or def.shield < 0 or def.shield >= 1 then bad("%s's shield lets %s through, not a share below 1", kind, tostring(def.shield)) end
			if not want[kind] then bad("%s has a shield the blocked-hit look doesn't know of", kind) end
		end
	end
	for kind, k in pairs(want) do
		local got = E[kind] and Shared.blockKind(E[kind], false)
		if got ~= k then bad("a shot on %s's shield is %s, not %s", kind, tostring(got), k) end
	end
	for _, kind in ipairs({ "gargoyle", "mourner", "bulwark", "knight" }) do
		if Shared.blockKind(E[kind], true) ~= "stone" then bad("%s sitting as stone isn't a stone block", kind) end
	end
end)

test("a shield stops shots at its front only", function(bad)
	local c, s = math.cos, math.sin
	-- (A shield facing +Z; shots coming in at an angle off head on, in degrees.)
	local function at(deg) local r = math.rad(deg) return Shared.hitsShield(s(r), -c(r), 0, 1) end
	if not at(0) then bad("a head-on shot isn't stopped") end
	if not at(60) or not at(-60) then bad("a shot 60 degrees off head on isn't stopped") end
	if at(80) or at(-80) then bad("a shot 80 degrees off head on is stopped") end
	if at(90) or at(180) then bad("a shot from the side or behind is stopped") end
	if Shared.hitsShield(0, 0, 0, 1) then bad("a shot that isn't moving is stopped") end
	if not Shared.hitsShield(0, -50, 0, 1) then bad("a fast head-on shot isn't stopped (the shot's speed must not count)") end
end)

test("the hit-sound limiter lets a burst through, then about rate a second", function(bad)
	local lim = Shared.newLimiter(10, 3)
	local n = 0
	for _ = 1, 6 do
		if Shared.limiterTake(lim, 100) then n += 1 end
	end
	if n ~= 3 then bad("%d of 6 at once got through, not the burst of 3", n) end
	if Shared.limiterTake(lim, 100.05) then bad("one got through half a gap later") end
	if not Shared.limiterTake(lim, 100.15) then bad("none got through a gap later") end
	-- (A long quiet spell fills it back to the burst, no more.)
	n = 0
	for _ = 1, 6 do
		if Shared.limiterTake(lim, 200) then n += 1 end
	end
	if n ~= 3 then bad("%d of 6 got through after a long wait, not the burst of 3", n) end
	-- (Sixty tries over a second, one every 1/60 s: about the burst plus rate.)
	lim, n = Shared.newLimiter(18, 4), 0
	for k = 0, 59 do
		if Shared.limiterTake(lim, 10 + k / 60) then n += 1 end
	end
	if n < 18 or n > 23 then bad("%d of 60 tries in a second got through, not about 22", n) end
end)

test("a roll counts once the character moves, or rolls into a wall; standing still is a fake", function(bad)
	local full = Shared.ROLL_SPEED * Shared.ROLL_TIME
	if Shared.ROLL_PROOF > full / 3 then bad("the proof, %.1f studs, is over a third of a roll (%.1f)", Shared.ROLL_PROOF, full) end
	if Shared.ROLL_JUDGE <= Shared.ROLL_TIME then bad("a roll is judged before it's even over") end
	-- (The Roll remote lets one through every ROLL_TIME + ROLL_COOLDOWN - 0.05 at the fastest; the last must be judged by then.)
	if Shared.ROLL_JUDGE > Shared.ROLL_TIME + Shared.ROLL_COOLDOWN - 0.05 then bad("the next roll can arrive before the last is judged") end
	-- Judged every frame (1/60 s) from the roll's arrival, the server seeing the character lag seconds late; the
	-- verdict it ends on. how(t) is how far the character has gone t seconds after the press.
	local function judge(how, walk, lag, wall)
		for k = 0, 60 do
			local t = k / 60
			local v = Shared.rollVerdict(how(math.max(0, t - lag)), t, walk, wall)
			if v ~= "wait" then return v end
		end
		return "wait"
	end
	-- (A standing roll: nothing but the roll itself, the worst case; a roll on the move has the walk before it too.)
	local function rolling(t) return math.min(t, Shared.ROLL_TIME) * Shared.ROLL_SPEED end
	local fastest = 0
	for _, def in pairs(Shared.ENEMIES) do fastest = math.max(fastest, def.walk or 0) end
	if fastest < 22 then bad("the fastest body walks at %.1f, not the 22 these cases were worked for", fastest) end
	fastest *= 1.15 ^ 4 -- (four Quick Feet cards: they stack without limit, so the walk the verdict reads is capped)
	-- Walking speeds: base, at the cap, and the fastest body with four Quick Feet. A standing roll passes with the
	-- server seeing its position 0.25 s late at all of them (as late as a laggy phone's).
	for _, walk in ipairs({ Shared.WALK, Shared.WALK * Shared.ROLL_WALK_CAP, fastest }) do
		if judge(rolling, walk, 0, false) ~= "ok" then bad("a roll at walking speed %.1f isn't ok", walk) end
		if judge(rolling, walk, 0.25, false) ~= "ok" then bad("a roll at walking speed %.1f seen 0.25 s late isn't ok", walk) end
		if judge(function() return 0 end, walk, 0, false) ~= "fake" then bad("standing still at walking speed %.1f passes for a roll", walk) end
		-- (Barely moving, a little ahead as positions arrive in bunches, as a cheat spamming the remote might.)
		if judge(function(t) return 8 * t + 0.5 end, walk, 0, false) ~= "fake" then bad("drifting at 8 studs a second passes for a roll") end
		-- A roll into a wall, or into a teammate (characters bump): a stud or two, then stopped, beside it.
		if judge(function(t) return math.min(rolling(t), 1.5) end, walk, 0.25, true) ~= "ok" then bad("a roll into a wall isn't ok") end
	end
	-- (The cap is what keeps the fastest body's roll passing: uncapped, it would need the server under 0.06 s late.)
	if Shared.rollVerdict(Shared.ROLL_SPEED * 0.15, 0.4, fastest, false) ~= "ok" then bad("the walk the verdict reads isn't capped") end
	if Shared.rollVerdict(0, 0.05, 18, true) ~= "wait" then bad("a roll by a wall is ok before it's had time to move") end
	-- (The Banshee's blink: up to 14 studs at once.)
	if Shared.rollVerdict(14, 0.05, 20, false) ~= "ok" then bad("a blink isn't ok") end
	-- Fake rolls are forgotten, one every ROLL_FORGIVE seconds: one fake (a lag spike) never brings doubt; two close together do.
	if Shared.decayCount(nil, 0, Shared.ROLL_FORGIVE) ~= 0 then bad("no fake rolls isn't 0") end
	if Shared.decayCount(0, 0, Shared.ROLL_FORGIVE) + 1 >= Shared.ROLL_DOUBT then bad("one fake roll brings doubt") end
	local two = Shared.decayCount(1, 3, Shared.ROLL_FORGIVE) + 1
	if two < Shared.ROLL_DOUBT then bad("two fake rolls 3 s apart bring no doubt") end
	if Shared.decayCount(two, 60, Shared.ROLL_FORGIVE) >= Shared.ROLL_DOUBT then bad("doubt still there a minute later") end
	if Shared.decayCount(1, -5, 10) ~= 1 then bad("a count grew with time going backwards") end
	-- (The server's backup hit check stays inside the real hit radius.)
	if Shared.BACKUP_REACH >= Shared.ENEMY_BULLET_RADIUS + Shared.PLAYER_RADIUS then bad("the backup check reaches as far as a real hit") end
	-- (Its look-ahead: a real walk as it is; a faked speed no further than a walk could go, the same way; none without
	-- a walking speed or with a speed that isn't a number.)
	local x, z = Shared.leadVelocity(10, 0, 18)
	if x ~= 10 or z ~= 0 then bad("a real walk's look-ahead was changed to %.1f, %.1f", x, z) end
	x, z = Shared.leadVelocity(300, 400, 18)
	local most = 18 * Shared.BACKUP_SPEED_SLACK
	if math.abs(math.sqrt(x * x + z * z) - most) > 1e-6 or math.abs(x / z - 0.75) > 1e-6 then bad("a faked 500 a second leads %.1f, %.1f", x, z) end
	if most * Shared.BACKUP_LEAD > 2.5 then bad("the look-ahead can still reach %.1f studs", most * Shared.BACKUP_LEAD) end
	for _, case in ipairs({ { 50, 0, nil }, { 50, 0, 0 }, { math.huge, 0, 18 }, { 0 / 0, 1, 18 }, { 0, 0, 18 } }) do
		x, z = Shared.leadVelocity(case[1], case[2], case[3])
		if x ~= 0 or z ~= 0 then bad("a look-ahead of %.1f, %.1f from %s, %s at walk %s", x, z, tostring(case[1]), tostring(case[2]), tostring(case[3])) end
	end
end)

test("the health bar's notch sits where each enemy turns weak, moved by the Party twist and a graft; bosses have none", function(bad)
	local E, graft = Shared.ENEMIES, Shared.ATTACKS.graft.graft.weakAt
	for kind, def in pairs(E) do
		local at = Shared.weakNotch(kind, false, nil)
		if def.boss then
			if at ~= nil then bad("the boss %s has a notch at %s", kind, tostring(at)) end
		elseif at == nil then
			bad("%s can turn weak but has no notch", kind)
		else
			-- (The very number damageEnemy turns it weak by, whatever moves it.)
			for _, party in ipairs({ false, true }) do
				for _, g in ipairs({ false, graft }) do
					local want = Shared.weakAt(def, party, g)
					if Shared.weakNotch(kind, party, g) ~= want then bad("%s's notch isn't at its weak point %s (party %s, graft %s)", kind, tostring(want), tostring(party), tostring(g)) end
				end
			end
		end
	end
	local function near(a, b) return a ~= nil and math.abs(a - b) < 1e-9 end
	if not near(Shared.weakNotch("bonehead", false, nil), Shared.WEAK_AT) then bad("a Bonehead's notch isn't at %s", tostring(Shared.WEAK_AT)) end
	if not near(Shared.weakNotch("thistle", false, nil), 0.6) then bad("a Thistle's notch isn't at 0.6") end
	if not near(Shared.weakNotch("bonehead", true, nil), 0.6) then bad("the Party twist doesn't move a Bonehead's notch to 0.6") end
	if not near(Shared.weakNotch("bonehead", false, graft), graft) then bad("a graft doesn't move a Bonehead's notch to %s", tostring(graft)) end
	if not near(Shared.weakNotch("thistle", true, graft), math.max(0.6, graft)) then bad("a grafted Thistle in the Party twist isn't notched at the later point") end
	if not near(Shared.weakNotch("warden", false, graft), Shared.WEAK_AT) then bad("a graft moves the Hedgewarden's notch (it can't be grafted)") end
	if not near(Shared.weakNotch("warden", true, nil), 0.6) then bad("the Party twist doesn't move the Hedgewarden's notch") end
	if Shared.weakNotch("nothing", false, nil) ~= nil then bad("a kind that doesn't exist has a notch") end
end)

test("exactly one mini boss spawns on every tier, never golden; other counts follow the tier", function(bad)
	local w, thistle = Shared.ENEMIES.warden, Shared.ENEMIES.thistle
	for _, d in ipairs(Shared.DIFFICULTY) do
		for _, roll in ipairs({ 0, 0.25, 0.5, 0.75, 0.999 }) do
			local n = Shared.spawnCount(w, 1, d.count, roll)
			if n ~= 1 then bad("%s, roll %g: %d Hedgewardens", d.id, roll, n) end
			local m = Shared.spawnCount(thistle, 2, d.count, roll)
			if m ~= math.floor(2 * d.count + roll) then bad("%s, roll %g: %d Thistles for 2", d.id, roll, m) end
		end
	end
	if Shared.canBeGolden(w) then bad("the Hedgewarden can be golden") end
	for kind, e in pairs(Shared.ENEMIES) do
		if e.boss and Shared.canBeGolden(e) then bad("the boss %s can be golden", kind) end
		if not e.boss and not e.mini and not Shared.canBeGolden(e) then bad("%s can never be golden", kind) end
	end
end)

test("the Hedgewarden's duel keeps the plan's numbers, and its hedgerows fit the room with a gap each", function(bad)
	local W = Shared.HEDGEWARDEN
	if not W then bad("there is no Shared.HEDGEWARDEN") return end
	local L = W.lunge
	-- (The warning is what makes it fair on a phone; being stuck is the solo player's opening.)
	if L.warn < 0.7 then bad("the lunge warns for %g s, under the plan's 0.7", L.warn) end
	if L.stuck < 1.4 then bad("it's stuck for %g s after a lunge, under the plan's 1.4", L.stuck) end
	if not near(L.speed * L.time, 18.9) then bad("a lunge goes %g studs, not about 19", L.speed * L.time) end
	if L.length < L.speed * L.time then bad("the warning line is shorter than the lunge") end
	local count = { lunge = 0, clip = 0, hedgerow = 0 }
	for _, p in ipairs(W.order) do
		if count[p] == nil then bad("its order has %s, a pattern it doesn't know", tostring(p)) else count[p] += 1 end
	end
	if count.lunge ~= 3 or count.clip ~= 1 or count.hedgerow ~= 1 then bad("its order isn't lunge, lunge, clip, lunge, hedgerow") end
	local spiral = math.floor(W.clip.time / W.clip.every + 0.5) * 2
	if spiral < 44 or spiral > 48 then bad("a clip fires %d bullets, not about 46", spiral) end
	-- The Hedge Court's rows: inside the room, 8 studs apart, each about 17 thorns with one gap of 9 studs or more.
	local room = Shared.ROOM_BY_ID.hedgecourt5
	local lo, hi = room.z - room.d / 2 + 2, room.z + room.d / 2 - 2
	for _, case in ipairs({ { room.z, 1 }, { room.z, -1 }, { lo, 1 }, { hi, -1 }, { lo, -1 }, { hi, 1 } }) do
		local rows = Shared.hedgerowRows(case[1], case[2], lo, hi)
		if #rows ~= W.hedgerow.rows then bad("%d rows, not %d", #rows, W.hedgerow.rows) end
		for k, at in ipairs(rows) do
			if at < lo - 1e-6 or at > hi + 1e-6 then bad("a row at %g is outside the room (%g to %g)", at, lo, hi) end
			if k > 1 and not near(math.abs(at - rows[k - 1]), W.hedgerow.apart) then bad("rows %d and %d aren't %g apart", k - 1, k, W.hedgerow.apart) end
		end
	end
	local x0, x1 = room.x - room.w / 2 + 2, room.x + room.w / 2 - 2
	for _, gapAt in ipairs({ room.x - 20, room.x, room.x + 13.3 }) do
		local spots = Shared.hedgerowSpots(x0, x1, gapAt)
		if #spots < 15 or #spots > 19 then bad("a row has %d thorns, not about 17", #spots) end
		local widest = 0
		for k = 2, #spots do widest = math.max(widest, spots[k] - spots[k - 1]) end
		if widest < W.hedgerow.gap then bad("a row's gap is %g studs, under %g", widest, W.hedgerow.gap) end
	end
end)

test("the Hedgewarden's lunge warning covers all it hurts, as far as it can reach, and every attack has a tell", function(bad)
	local W, w = Shared.HEDGEWARDEN, Shared.ENEMIES.warden
	local L = W.lunge
	-- A player is hurt when their middle comes within radius + CONTACT_REACH of its middle, either side of the line.
	local hits = 2 * (w.radius + Shared.CONTACT_REACH)
	local drawn = Shared.lungeWarnWidth(w.radius)
	if drawn < hits - 1e-6 then bad("the line is %g studs wide, under the %g it hurts", drawn, hits) end
	if drawn < w.radius * 2 + 2 * Shared.PLAYER_RADIUS then bad("the line (%g) is narrower than its body with a player each side", drawn) end
	if near(drawn, w.radius * 2) then bad("the line is only as wide as its body again") end
	-- Down the line, as far as its touch reaches at the end of the lunge (as fast risen: it's quicker, not longer).
	local reach = L.speed * L.time + w.radius + Shared.CONTACT_REACH
	if L.length < reach then bad("the line is %g long; the lunge hurts out to %g", L.length, reach) end
	-- The tells: its fan hangs before it flies, the clip plants its feet first, the hedgerow hangs.
	if not (L.snapHang and L.snapHang >= 0.25) then bad("the shears' fan after a lunge flies with no moment to see it (%s)", tostring(L.snapHang)) end
	if not (W.clip.warn and W.clip.warn >= 0.3) then bad("the clip starts with no windup (%s)", tostring(W.clip.warn)) end
	if W.hedgerow.hang < 0.5 then bad("the hedgerow's thorns hang only %g s", W.hedgerow.hang) end
	-- Below rage, lunges come in a row of three; it never waits forever for a clear line.
	if W.rageLunges ~= 3 then bad("below rage its lunges come %s in a row, not 3", tostring(W.rageLunges)) end
	if not (W.hunt and W.hunt > 0 and W.hunt <= 4) then bad("it can wait %s s for a clear line to lunge", tostring(W.hunt)) end
	if Shared.CONTACT_REACH < Shared.PLAYER_RADIUS then bad("a charge's touch reaches less than a player's own size") end
end)

test("the Hedgewarden's fight takes 60 to 90 s for a careful solo Pistol, and under 3 minutes hitting only its front", function(bad)
	-- From its pattern cycle (Shared.HEDGEWARDEN) and the Pistol, on Normal alone, never missing. Careful: hits only while
	-- it's open (stuck after a lunge, its back during a clip, the daze when it kneels), firing all through each opening.
	-- Front only: shoots all the time but never while it's open, every shot at its front share.
	local W, L, w = Shared.HEDGEWARDEN, Shared.HEDGEWARDEN.lunge, Shared.ENEMIES.warden
	local pistol = Shared.ATTACKS.pistol
	local full = pistol.damage / pistol.cooldown
	local sustained = pistol.clip * pistol.damage / (pistol.clip * pistol.cooldown + pistol.reload)
	local backShare = 1 - math.acos(0.35) / math.pi -- (GServer: a shot is blocked when it meets its front within this)
	local function cycle(rage, pace)
		local T, open = 0, 0
		for _, p in ipairs(W.order) do
			T += W.walk / pace
			if p == "lunge" then
				local n = rage and W.rageLunges or 1
				T += n * (L.warn + L.time / pace) + (n - 1) * L.between / pace + L.stuck
				open += L.stuck
			elseif p == "clip" then
				T += W.clip.warn + W.clip.time / pace
				open += backShare * W.clip.time / pace
			else
				T += (W.hedgerow.hang + (W.hedgerow.rows - 1) * W.hedgerow.stagger) / pace
			end
		end
		return T, open
	end
	local function fight(careful)
		local function rate(rage, pace)
			local T, open = cycle(rage, pace)
			return careful and full * open / T or sustained * w.shield * (T - open) / T
		end
		local max = w.hp * Shared.FLOORS[5].hp
		local weak = Shared.weakAt(w, false)
		local kneel = 2.5 + max * (1 - W.rage) / rate(false, 1) + max * (W.rage - weak) / rate(true, 1)
		local daze = Shared.DAZE_TIME * (careful and full or sustained * w.shield)
		return kneel, kneel + Shared.DAZE_TIME + (max * weak - daze) / rate(true, W.risen)
	end
	local kneel, kill = fight(true)
	if kill < 60 or kill > 90 then bad("a careful kill takes %.1f s (kneeling at %.1f s), not 60 to 90", kill, kneel) end
	local fKneel, fKill = fight(false)
	if fKill > 180 then bad("hitting only its front takes %.1f s to kill it (kneeling at %.1f s), over 3 minutes", fKill, fKneel) end
	if fKill <= kill then bad("hitting only its front (%.1f s) is no slower than playing it carefully (%.1f s)", fKill, kill) end
end)

test("a Thistle turns weak, not dead, after one Bone Buster blast or a moment of the Gatling", function(bad)
	-- (On Normal alone. Before, a blast left it just above its weak moment and the next killed it outright.)
	local t = Shared.ENEMIES.thistle
	local hp = t.hp * Shared.FLOORS[5].hp
	local at = hp * Shared.weakAt(t, false)
	local buster = Shared.ATTACKS.buster
	local blast = buster.damage * #buster.angles
	if not (hp - blast > 0 and hp - blast <= at) then bad("after a full blast it has %g of %g, weak at %g", hp - blast, hp, at) end
	if hp - 2 * blast > 0 then bad("two blasts don't kill it: it's tougher than before") end
	if (t.grace or 0) >= buster.cooldown then bad("its grace (%g s) outlasts a Bone Buster's reload between shots (%g s): it would take a third blast", t.grace or 0, buster.cooldown) end
	local vulcan = Shared.ATTACKS.vulcan
	local weakShots, deadShots = math.ceil((hp - at) / vulcan.damage), math.ceil(hp / vulcan.damage)
	local window = math.max((deadShots - weakShots) * vulcan.cooldown, t.grace or 0)
	if window < 0.4 then bad("a Gatling has it weak for only %g s", window) end
	if Shared.weakAt(Shared.ENEMIES.bonehead, false) ~= Shared.WEAK_AT then bad("an ordinary enemy's weak share changed") end
	if Shared.weakAt(Shared.ENEMIES.bonehead, true) ~= 0.6 then bad("the party twist no longer makes it 0.6") end
end)

-- Rules ------------------------------------------------------------------------------------------------------------
test("a saved run survives the save and bad ones are refused", function(bad)
	local attrs = { Cards = "a,b", HP = 4, MaxHP = 8, Blanks = 2, PistolDmg = 2, FireRate = 1, DmgMult = 1, Gun = "pistol", Belt = "pistol,repeater", GunMult = 1.2, Pierce = true }
	local s = Shared.cleanCheckpoint(Shared.checkpointFrom(function(name) return attrs[name] end, 3, 2))
	if not s then bad("a good checkpoint was refused") return end
	if s.floor ~= 3 or s.tier ~= 2 or s.hp ~= 4 or s.belt ~= "pistol,repeater" then bad("the checkpoint changed") end
	if s.stats.GunMult ~= 1.2 or s.stats.Pierce ~= true then bad("a card's effect was lost") end
	if s.stats.SpeedMult ~= Shared.CARD_STATS.SpeedMult then bad("a missing stat should be its default") end
	local function broken(k, v)
		local c = table.clone(s)
		c[k] = v
		return Shared.cleanCheckpoint(c) == nil
	end
	if not Shared.saveStays({ floor = 3 }, nil, 2) then bad("a friend's lower floor overwrote a further save") end
	if Shared.saveStays({ floor = 3 }, nil, 3) then bad("getting as far should replace the save") end
	if Shared.saveStays({ floor = 3 }, true, 2) then bad("a run should keep its own save up to date") end
	if Shared.saveStays(nil, nil, 2) then bad("no save has nothing to keep") end
	local some = Shared.CARDS[1].id
	local kept = table.clone(s)
	kept.hand, kept.bought = { some, "not a card" }, { "heart", 5 }
	local back = Shared.cleanCheckpoint(kept)
	if not back or #back.hand ~= 1 or back.hand[1] ~= some then bad("the card offer wasn't cleaned") end
	if not back or #back.bought ~= 1 or back.bought[1] ~= "heart" then bad("the stall's list wasn't cleaned") end
	if not broken("floor", 1) then bad("floor 1 shouldn't be saved") end
	if not broken("floor", 99) then bad("a floor that doesn't exist got through") end
	if not broken("floor", #Shared.FLOORS + 1) then bad("a floor past the top got through") end
	-- Every floor from 2 to the top can be saved and continued, the new top floor too.
	for f = 2, #Shared.FLOORS do
		local c = Shared.cleanCheckpoint(Shared.checkpointFrom(function(name) return attrs[name] end, f, 1))
		if not c or c.floor ~= f then bad("a checkpoint on floor %d didn't survive the save", f) end
	end
	-- A run saved before the garden was added (floors 2 to 4, without the card offer or the stall's list) still loads,
	-- as it was.
	for f = 2, 4 do
		local old = { floor = f, tier = 3, cards = "heart,hot", hp = 6, maxHp = 8, blanks = 2, pistolDmg = 2, fireRate = 1, dmgMult = 1,
			gun = "repeater", belt = "pistol,repeater", stats = { GunMult = 1.2 } }
		local c = Shared.cleanCheckpoint(old)
		if not c then bad("an old checkpoint on floor %d no longer loads", f)
		elseif c.floor ~= f or c.tier ~= 3 or c.hp ~= 6 or c.cards ~= "heart,hot" or c.belt ~= "pistol,repeater" or c.stats.GunMult ~= 1.2 then
			bad("an old checkpoint on floor %d came back changed", f)
		end
	end
	if not broken("gun", "nonsense") then bad("a gun that doesn't exist got through") end
	if not broken("hp", 0 / 0) then bad("not-a-number hearts got through") end
	if Shared.cleanCheckpoint("nope") ~= nil then bad("a non-table got through") end
end)

test("a saved run from a newer version is carried as it is, never continued, and nonsense is still dropped", function(bad)
	local function good()
		return { floor = 3, tier = 2, cards = "heart,hot", hp = 6, maxHp = 8, blanks = 2, pistolDmg = 2, fireRate = 1, dmgMult = 1,
			gun = "repeater", belt = "pistol,repeater", stats = { GunMult = 1.2, NewStat = 3 }, hand = { "a_new_card" }, bought = { "heart" } }
	end
	local function copy(v: any): any
		if type(v) ~= "table" then return v end
		local t = {}
		for k, x in pairs(v) do t[k] = copy(x) end
		return t
	end
	local function same(a: any, b: any): boolean
		if type(a) ~= "table" or type(b) ~= "table" then return a == b end
		for k, x in pairs(a) do if not same(x, b[k]) then return false end end
		for k in pairs(b) do if a[k] == nil then return false end end
		return true
	end
	-- (A normal one loads exactly as cleanCheckpoint has it, and nothing is carried.)
	local saved, carried = Shared.loadCheckpoint(good())
	if not saved or carried ~= nil or not same(saved, Shared.cleanCheckpoint(good())) then bad("a normal checkpoint loaded differently") end
	local newer = {
		top = function(c) c.floor = #Shared.FLOORS + 1 end,
		gun = function(c) c.gun = "a_new_gun" end,
		belt = function(c) c.belt = "pistol,a_new_gun" end,
		tier = function(c) c.tier = #Shared.DIFFICULTY + 1 end,
	}
	for name, change in pairs(newer) do
		local raw = good()
		change(raw)
		local before = copy(raw)
		local s, keep = Shared.loadCheckpoint(raw)
		-- (What Saves writes back: saved = p.saved or p.savedNewer.)
		local written = s or keep
		if s ~= nil then bad("%s: a newer checkpoint was made continuable here", name) end
		if keep ~= raw or not same(written, before) then bad("%s: a newer checkpoint didn't survive the round trip unchanged", name) end
		-- A fresh run here (party.checkpoint) keeps it unless it gets as far, so one above this server's top floor stays.
		if keep and keep.floor > #Shared.FLOORS and not Shared.saveStays(keep, nil, #Shared.FLOORS) then bad("%s: a run here replaced a save on a higher floor", name) end
	end
	-- Nonsense is still dropped, newer or not: wrong types, not-a-number, negative, past any floor, or stats piled up.
	local nonsense = {
		nan = function(c) c.floor, c.hp = #Shared.FLOORS + 1, 0 / 0 end,
		negative = function(c) c.gun, c.blanks = "a_new_gun", -1 end,
		hearts = function(c) c.floor, c.maxHp, c.hp = #Shared.FLOORS + 1, 5000, 5000 end,
		damage = function(c) c.gun, c.dmgMult = "a_new_gun", 1e9 end,
		far = function(c) c.floor = 1000 end,
		fraction = function(c) c.floor = #Shared.FLOORS + 0.5 end,
		strange = function(c) c.gun = "<b>" end,
		belt = function(c) c.belt = 5 end,
		stats = function(c) c.floor, c.stats = #Shared.FLOORS + 1, "lots" end,
		retired = function(c) c.gun = next(Shared.RETIRED_GUNS) end,
	}
	for name, change in pairs(nonsense) do
		local raw = good()
		change(raw)
		local s, keep = Shared.loadCheckpoint(raw)
		if s ~= nil or keep ~= nil then bad("%s: a nonsense checkpoint was kept", name) end
	end
	local s, keep = Shared.loadCheckpoint("nope")
	if s ~= nil or keep ~= nil then bad("a non-table was kept") end
	-- A gun taken out of the game still sitting in an old belt is no newer: that save plays on as before.
	local old = good()
	old.belt = "pistol,repeater," .. next(Shared.RETIRED_GUNS)
	s, keep = Shared.loadCheckpoint(old)
	if not s or keep ~= nil then bad("an old belt with a retired gun stopped being continuable") end
end)

test("guns, found guns and skins from a newer version are carried through a load and save, never owned, and junk is dropped", function(bad)
	local shopGun, retired = Shared.GUN_SHOP[1].id, next(Shared.RETIRED_GUNS)
	local floorGun
	for id, a in pairs(Shared.ATTACKS) do
		if a.gun and a.floor then floorGun = id break end
	end
	local soulSkin
	for _, c in ipairs(Shared.GUN_SKINS) do
		if c.souls then soulSkin = c.id break end
	end
	if not (floorGun and soulSkin) then bad("no floor gun or soul-bought skin to test with") return end
	local function knownSkin(id) return Shared.COSMETIC_BY_ID[id] ~= nil end
	-- What Saves does: loadProfile keeps the known ones (as before) and carries the rest; saveProfile writes both.
	local function roundTrip(data)
		local guns, found, skins, start = {}, {}, {}, nil
		for _, id in ipairs(Shared.DEFAULT_GUNS) do guns[id] = true end
		for _, id in ipairs(data.guns or {}) do
			if Shared.ATTACKS[id] and Shared.ATTACKS[id].gun then guns[id] = true end
		end
		for _, id in ipairs(data.found or {}) do
			if Shared.ATTACKS[id] then found[id] = true end
		end
		if type(data.start) == "string" and guns[data.start] and Shared.canStartWith(data.start) then start = data.start end
		for _, id in ipairs(data.skins or {}) do
			local c = Shared.COSMETIC_BY_ID[id]
			if c and c.souls then skins[id] = true end
		end
		local gunsNewer, foundNewer = Shared.newerIds(data.guns, Shared.knownGunId), Shared.newerIds(data.found, Shared.knownGunId)
		local skinsNewer, startNewer = Shared.newerIds(data.skins, knownSkin), Shared.newerIds({ data.start }, Shared.knownGunId)[1]
		local owned = { guns = guns, found = found, skins = skins, start = start }
		return { guns = Shared.idList(guns, gunsNewer), found = Shared.idList(found, foundNewer), skins = Shared.idList(skins, skinsNewer), start = start or startNewer }, owned
	end
	-- A normal profile writes back exactly what it did before (sorted known ids, its own starting gun).
	local normal = { guns = { shopGun, "repeater" }, found = { floorGun }, skins = { soulSkin }, start = shopGun }
	local written, owned = roundTrip(normal)
	local before = { guns = { shopGun, "repeater" }, found = { floorGun }, skins = { soulSkin }, start = shopGun }
	table.sort(before.guns)
	if not deepEqual(written, before) then bad("a normal profile is written back differently") end
	if owned.start ~= shopGun or not owned.guns[shopGun] or not owned.found[floorGun] or not owned.skins[soulSkin] then bad("a normal profile lost something it owns") end
	-- One of each from a newer version survives, and is never owned here.
	local newer = { guns = { "repeater", "a_new_gun", shopGun }, found = { floorGun, "a_new_found" }, skins = { soulSkin, "a_new_skin" }, start = "a_new_gun" }
	written, owned = roundTrip(newer)
	if not table.find(written.guns, "a_new_gun") or not table.find(written.guns, shopGun) or not table.find(written.guns, "repeater") then bad("a gun was lost: %s", table.concat(written.guns, ",")) end
	if not table.find(written.found, "a_new_found") or not table.find(written.found, floorGun) then bad("a found gun was lost: %s", table.concat(written.found, ",")) end
	if not table.find(written.skins, "a_new_skin") or not table.find(written.skins, soulSkin) then bad("a skin was lost: %s", table.concat(written.skins, ",")) end
	if written.start ~= "a_new_gun" then bad("the newer starting gun was lost") end
	if owned.guns.a_new_gun or owned.found.a_new_found or owned.skins.a_new_skin or owned.start ~= nil then bad("something from a newer version counts as owned here") end
	-- Written back again, it's still the same (nothing doubles up).
	local again = roundTrip(written)
	if not deepEqual(again, written) then bad("a second load and save changed the lists") end
	-- Junk isn't carried: not strings, not id-like, too long, repeats, known ids (a retired gun is refunded, not carried).
	local junk = Shared.newerIds({ 5, "<b>", "a b", string.rep("x", 41), "a_new_gun", "a_new_gun", retired, shopGun, "pistol", {} }, Shared.knownGunId)
	if not deepEqual(junk, { "a_new_gun" }) then bad("junk was carried: %s", table.concat(junk, ",")) end
	if #Shared.newerIds({ shopGun }, Shared.knownGunId) ~= 0 or #Shared.newerIds({ soulSkin, "bats" }, knownSkin) ~= 0 then bad("a known id was carried") end
	if #Shared.newerIds("a_new_gun", Shared.knownGunId) ~= 0 or #Shared.newerIds(nil, Shared.knownGunId) ~= 0 then bad("a list that isn't one got through") end
	local many = {}
	for k = 1, 500 do many[k] = "new_" .. k end
	if #Shared.newerIds(many, Shared.knownGunId) ~= 200 then bad("more than 200 were carried") end
end)

test("a damaged save's lists load as far as they can, and saving a set with odd keys can't fail", function(bad)
	-- Loading: a list keeps its strings in order, drops the rest; something that isn't a list is an empty one.
	local mixed = Shared.stringIds({ "bonehead", 5, {}, true, "keeper", 2.5, "bonehead" })
	if not deepEqual(mixed, { "bonehead", "keeper", "bonehead" }) then bad("a mixed list loaded as %s", table.concat(mixed, ",")) end
	for _, junk in ipairs({ "bonehead", 7, true, false }) do
		if #Shared.stringIds(junk) ~= 0 then bad("a list that isn't one (%s) got through", tostring(junk)) end
	end
	if #Shared.stringIds(nil) ~= 0 then bad("a missing list should load as an empty one") end
	if #Shared.stringIds({ x = "keeper" }) ~= 0 then bad("a table that isn't a list should load as an empty one") end
	local normal = { "repeater", "pistol", "bonehead_golden" }
	if not deepEqual(Shared.stringIds(normal), normal) then bad("a normal list doesn't load as it was") end
	-- Saving: a set holding numbers and strings both (which a plain sort can't order) still makes a sorted list.
	local ok, list = pcall(Shared.idList, { keeper = true, [3] = true, bonehead = true, [2.5] = true, [true] = true }, { "a_new_one", 9 })
	if not ok then bad("idList failed on a mixed set: %s", tostring(list)) return end
	if not deepEqual(list, { "a_new_one", "bonehead", "keeper" }) then bad("a mixed set saved as %s", table.concat(list, ",")) end
	if not deepEqual(Shared.idList({ repeater = true, pistol = true }, { "a_new_gun" }), { "a_new_gun", "pistol", "repeater" }) then bad("a normal set doesn't save as it did") end
end)

test("a damaged save's souls, daily day and streak load as 0 unless they're a sane number", function(bad)
	local max = Shared.SAVED_MAX
	for _, junk in ipairs({ "nan", "inf", "-inf", "1e400", 0 / 0, math.huge, -math.huge, -1, -0.5, {}, { 5 }, true, "lots", max.souls + 1 }) do
		local n = Shared.savedCount(junk, max.souls)
		if n ~= 0 then bad("souls of %s loaded as %s, not 0", tostring(junk), tostring(n)) end
	end
	if Shared.savedCount(nil, max.souls) ~= 0 then bad("missing souls should load as 0") end
	if Shared.savedCount(1234, max.souls) ~= 1234 or Shared.savedCount("1234", max.souls) ~= 1234 or Shared.savedCount(0, max.souls) ~= 0 then bad("ordinary souls don't load as they were") end
	if Shared.savedCount(max.souls, max.souls) ~= max.souls then bad("the most souls a save can hold doesn't load") end
	local today = Shared.today()
	if Shared.savedCount(today, max.dailyDay) ~= today then bad("today's day number (%d) doesn't fit the daily's range", today) end
	if Shared.savedCount(today + 36500, max.dailyDay) ~= today + 36500 then bad("a day a century from now doesn't fit the daily's range") end
	if Shared.savedCount(365 * 50, max.streak) ~= 365 * 50 then bad("a 50-year streak doesn't fit the streak's range") end
	if Shared.savedCount(1e400, max.dailyDay) ~= 0 or Shared.savedCount(-3, max.streak) ~= 0 then bad("a broken daily day or streak got through") end
end)

test("no gun is both in the game and retired (removing a gun means adding it to RETIRED_GUNS)", function(bad)
	for id, souls in pairs(Shared.RETIRED_GUNS) do
		if Shared.ATTACKS[id] then bad("%s is both in ATTACKS and in RETIRED_GUNS", id) end
		if type(souls) ~= "number" or souls <= 0 then bad("RETIRED_GUNS: %s has no refund", id) end
	end
end)

test("cleanTips keeps known tip ids only, and an old save without any is an empty set", function(bad)
	local set = Shared.cleanTips({ "roll", "nonsense", 5, "ward", "roll", "forge", "leap" })
	if not set.roll or not set.ward or not set.forge or not set.leap then bad("a known tip was dropped") end
	if set.nonsense or set[5] then bad("an unknown tip got through") end
	if next(Shared.cleanTips(nil)) ~= nil then bad("an old save without tips should load as an empty set") end
	if next(Shared.cleanTips("roll")) ~= nil then bad("a list that isn't one got through") end
	local long = {}
	for k = 1, 40 do long[k] = "nonsense" end
	long[40] = "roll"
	if Shared.cleanTips(long).roll then bad("too long a list should be cut short") end
	for id in pairs(Shared.TIPS) do
		if type(id) ~= "string" then bad("tip id %s isn't a string", tostring(id)) end
	end
	-- The shield tip (the first of your shots a shield stops): kept, and a save from before it loads unchanged.
	if not Shared.TIPS.shield or not Shared.cleanTips({ "roll", "shield" }).shield then bad("the shield tip isn't a kept tip id") end
	if not deepEqual(Shared.cleanTips({ "roll", "ward", "forge", "leap", "spirit" }), { roll = true, ward = true, forge = true, leap = true, spirit = true }) then bad("a save from before the shield tip doesn't load as it was") end
	-- The table tip (the first time a table glows to be flipped): kept, and a save from before it loads unchanged.
	if not Shared.TIPS.table or not Shared.cleanTips({ "roll", "table" }).table then bad("the table tip isn't a kept tip id") end
	if not deepEqual(Shared.cleanTips({ "roll", "ward", "forge", "leap", "spirit", "shield" }), { roll = true, ward = true, forge = true, leap = true, spirit = true, shield = true }) then bad("a save from before the table tip doesn't load as it was") end
end)

test("the Hall of Arms and the Soul Forge have room for every gun, a few more, and no two too close", function(bad)
	local gap, half = Shared.GUN_GAP, Shared.GUN_GAP / 2
	local function apart(list, where)
		for i = 1, #list do
			for j = i + 1, #list do
				local d = ((list[i] - list[j]) * Vector3.new(1, 0, 1)).Magnitude
				if d < gap - 1e-6 then bad("%s: stands %d and %d are only %.2f apart", where, i, j, d) end
			end
		end
	end
	local hall = {}
	for _, slot in ipairs(Shared.hallSlots()) do
		local p = slot[1]
		table.insert(hall, p)
		-- (Inside the walls, x -23..23 and z 223..264, by half a stud for the walls' thickness.)
		if math.abs(p.X) + half > 22.5 or p.Z - half < 223.5 or p.Z + half > 263.5 then bad("the hall's stand at %s reaches a wall", tostring(p)) end
		if math.abs(p.X) < 6 + half and p.Z - half < 224 then bad("the hall's stand at %s blocks the door", tostring(p)) end
	end
	if #hall < #Shared.gunList() + 2 then bad("the hall has %d stands for %d guns", #hall, #Shared.gunList()) end
	apart(hall, "the hall")
	local forge = {}
	for _, north in ipairs({ true, false }) do
		local side = Shared.forgeSlots(north)
		if #side < math.ceil(#Shared.GUN_SHOP / 2) + 1 then bad("a side of the Forge has %d stands for %d guns", #side, math.ceil(#Shared.GUN_SHOP / 2)) end
		for _, p in ipairs(side) do
			table.insert(forge, p)
			local o = p - Shared.FORGE
			if o.X - half < -22 or o.X + half > 25 or math.abs(o.Z) + half > 23 then bad("the Forge's stand at %s reaches its railing", tostring(o)) end
			if math.abs(o.Z) - half < 7.5 then bad("the Forge's stand at %s is in the aisle", tostring(o)) end
			for _, post in ipairs({ Vector3.new(7.6, 0, -10.4), Vector3.new(7.6, 0, 10.4), Vector3.new(22.4, 0, -10.4), Vector3.new(22.4, 0, 10.4) }) do
				if ((o - post) * Vector3.new(1, 0, 1)).Magnitude < half + 0.45 then bad("the Forge's stand at %s hits the canopy's post", tostring(o)) end
			end
		end
	end
	apart(forge, "the Forge")
end)

test("aName and bareName never say \"a The\", for any enemy", function(bad)
	if Shared.aName("The Hedgewarden") ~= "the Hedgewarden" then bad("aName(The Hedgewarden) is %s", Shared.aName("The Hedgewarden")) end
	if Shared.bareName("The Hedgewarden") ~= "Hedgewarden" then bad("bareName(The Hedgewarden) is %s", Shared.bareName("The Hedgewarden")) end
	if Shared.aName("Bonehead") ~= "a Bonehead" then bad("aName(Bonehead) is %s", Shared.aName("Bonehead")) end
	if Shared.aName("Orrery Golem") ~= "an Orrery Golem" then bad("aName(Orrery Golem) is %s", Shared.aName("Orrery Golem")) end
	if Shared.bareName("Theorist") ~= "Theorist" then bad("a name that only starts with \"The\" lost it") end
	for kind, def in pairs(Shared.ENEMIES) do
		local said = "You possessed " .. Shared.aName(def.name) .. "! INSIDE " .. string.upper(Shared.aName(def.name)) .. ". You have the " .. Shared.bareName(def.name) .. "'s attack"
		if string.find(said, "a The ", 1, true) or string.find(said, "A THE ", 1, true) or string.find(said, "the The ", 1, true) then bad("%s: %s", kind, said) end
	end
end)

test("beatFirstBoss finds the first floor's boss in the Bestiary list, and nothing else", function(bad)
	local boss = Shared.FLOORS[1].boss
	if not Shared.beatFirstBoss("bonehead," .. boss .. ",wick") then bad("a beaten first boss wasn't found") end
	if not Shared.beatFirstBoss(boss) then bad("a list of just the first boss wasn't found") end
	if Shared.beatFirstBoss("bonehead,wick_golden") then bad("a list without the boss counted") end
	if Shared.beatFirstBoss(boss .. "x,bonehead") then bad("a longer id that starts the same counted") end
	if Shared.beatFirstBoss(nil) or Shared.beatFirstBoss("") then bad("an empty list counted") end
	if Shared.ENEMIES[boss] == nil or not Shared.ENEMIES[boss].boss then bad("the first floor's boss isn't a boss") end
	for _, kind in ipairs(Shared.POSSESSABLE) do
		if kind == boss then bad("the first floor's boss can be possessed, so its entry doesn't mean it was beaten") end
	end
end)

test("cheapestGun is the lowest price the Forge asks from the start", function(bad)
	local cheapest = Shared.cheapestGun()
	if cheapest == math.huge then bad("the Forge sells nothing from the start") return end
	for _, item in ipairs(Shared.GUN_SHOP) do
		if not Shared.ATTACKS[item.id].floor and item.cost < cheapest then bad("%s costs less than cheapestGun", item.id) end
	end
end)

test("cleanRangeShots passes real shots on and drops silly ones", function(bad)
	local speed = Shared.ATTACKS.pistol.speed
	local good = { 1, 2, speed, 0, 100, "pistol" }
	local out = Shared.cleanRangeShots({ good }, 0, 0, 77, 100)
	if #out ~= 1 or out[1][6] ~= "pistol" or out[1][10] ~= 77 or out[1][7] ~= false then bad("a real shot came out wrong") end
	local silly = {
		{ 1, 2, speed, 0, 100, "nonsense" }, { 500, 2, speed, 0, 100, "pistol" }, { 1, 2, speed * 3, 0, 100, "pistol" },
		{ 1, 2, speed, 0, 900, "pistol" }, { 0 / 0, 2, speed, 0, 100, "pistol" }, { "a", 2, speed, 0, 100, "pistol" }, "not a shot",
	}
	if #Shared.cleanRangeShots(silly, 0, 0, 77, 100) ~= 0 then bad("a silly shot got through") end
	if #Shared.cleanRangeShots("nope", 0, 0, 77, 100) ~= 0 then bad("a list that isn't one got through") end
	local long = {}
	for k = 1, 41 do long[k] = good end
	if #Shared.cleanRangeShots(long, 0, 0, 77, 100) ~= 0 then bad("too long a list got through") end
	local charger = Shared.ATTACKS.charger
	local function shot(id, size, pierce)
		return Shared.cleanRangeShots({ { 1, 2, Shared.ATTACKS[id].speed, 0, 100, id, size, pierce } }, 0, 0, 77, 100)[1]
	end
	local big = shot("charger", 99, true)
	if big[7] ~= charger.chargedRadius or big[8] ~= true then bad("a charged shot should keep its piercing and a size the gun can reach") end
	local odd = shot("charger", 0 / 0, "yes")
	if odd[7] ~= false or odd[8] ~= false then bad("a nonsense charged shot should fall back to a plain one") end
	local plain = shot("pistol", 5, true)
	if plain[7] ~= false or plain[8] ~= false then bad("only a charging gun's shots can change size or pierce") end
	if #big ~= 10 or big[10] ~= 77 then bad("a shot should keep every slot filled, or the remote drops who fired it") end
end)

test("shotDamage counts the player's bonuses, the Heartbeat streak and a charge", function(bad)
	local function fake(attrs)
		return { GetAttribute = function(_, name) return attrs[name] end }
	end
	local function same(a, b) return math.abs(a - b) < 0.001 end
	local pistol, rad, charger
	for _, attack in pairs(Shared.ATTACKS) do
		if attack.active then rad = attack end
		if attack.charge then charger = attack end
	end
	pistol = Shared.ATTACKS.pistol
	local plain = Shared.shotDamage(pistol, fake({}))
	if not same(plain, pistol.damage) then bad("a plain pistol does %g, not %g", plain, pistol.damage) end
	local hot = Shared.shotDamage(pistol, fake({ GunMult = 2 }))
	if not same(hot, pistol.damage * 2) then bad("GunMult 2 makes a pistol do %g", hot) end
	local flat = Shared.shotDamage(pistol, fake({ PistolDmg = pistol.damage + 3 }))
	if not same(flat, pistol.damage + 3) then bad("an old saved run's flat +3 (the old Berserker) makes a pistol do %g", flat) end
	-- Berserker (+0.4 GunMult) is the same share for every gun, and adds up with Hot Rounds (+0.2 each).
	for id, attack in pairs(Shared.ATTACKS) do
		if attack.gun then
			local base = Shared.shotDamage(attack, fake({}))
			if not same(Shared.shotDamage(attack, fake({ GunMult = 1.4 })), base * 1.4) then bad("Berserker isn't +40%% on %s", id) end
			if not same(Shared.shotDamage(attack, fake({ GunMult = 1.6, DmgMult = 1.5 })), base * 1.6 * 1.5) then bad("Berserker, Hot Rounds and Cracked Skull don't combine on %s", id) end
		end
	end
	local streak = Shared.shotDamage(rad, fake({ RadLevel = 5 }))
	if not same(streak, rad.damage * Shared.radDamage(5)) then bad("Heartbeat at level 5 does %g", streak) end
	local small = Shared.shotDamage(charger, fake({}), 0.2)
	if not same(small, charger.damage) then bad("an under-quarter charge does %g, not the base %g", small, charger.damage) end
	local full = Shared.shotDamage(charger, fake({}), 1)
	if not same(full, charger.chargedDamage) then bad("a full charge does %g, not %g", full, charger.chargedDamage) end
end)
test("radDamage is 1 at level 0 and never goes down", function(bad)
	if Shared.radDamage(0) ~= 1 then bad("radDamage(0) is %s", tostring(Shared.radDamage(0))) end
	for level = 1, 40 do
		if Shared.radDamage(level) < Shared.radDamage(level - 1) then
			bad("radDamage(%d) = %g is less than radDamage(%d) = %g", level, Shared.radDamage(level), level - 1, Shared.radDamage(level - 1))
		end
	end
end)

test("remix gives the same run for the same seed", function(bad)
	for seed = 1, 20 do
		if not deepEqual(Shared.remix(Random.new(seed)), Shared.remix(Random.new(seed))) then bad("seed %d gave two different remixes", seed) end
	end
	local first, differs = Shared.remix(Random.new(1)), false
	for seed = 2, 20 do differs = differs or not deepEqual(first, Shared.remix(Random.new(seed))) end
	if not differs then bad("20 seeds all gave the same remix") end
end)

test("remix rolls a layout and two different waves for every fight room (a mini boss's room: it alone)", function(bad)
	for seed = 1, 50 do
		local r = Shared.remix(Random.new(seed))
		for _, room in ipairs(Shared.ROOMS) do
			if room.kind == "fight" then
				local layout = r.layouts[room.id]
				if not (layout and Shared.LAYOUTS[room.base][layout]) then bad("seed %d: %s's layout %s doesn't exist", seed, room.id, tostring(layout)) end
				local waves = r.waves[room.id]
				if room.mini then
					if not deepEqual(waves, { { [room.mini] = 1 } }) then bad("seed %d: %s isn't one wave of one %s", seed, room.id, room.mini) end
					if not r.cardRooms[room.id] then bad("seed %d: the mini boss's %s deals no card", seed, room.id) end
				elseif not waves or not waves[1] or not waves[2] then bad("seed %d: %s hasn't two waves", seed, room.id)
				elseif rawequal(waves[1], waves[2]) then bad("seed %d: %s got the same wave twice", seed, room.id) end
			elseif r.layouts[room.id] or r.waves[room.id] then
				bad("seed %d: %s isn't a fight room but got a layout or waves", seed, room.id)
			end
		end
		if type(r.swap) ~= "boolean" then bad("seed %d: swap isn't true or false", seed) end
	end
end)

test("remix deals cards in CARD_ROOMS fight rooms a floor, plus every mini boss's room", function(bad)
	for seed = 1, 50 do
		local r = Shared.remix(Random.new(seed))
		local perFloor = {}
		for id in pairs(r.cardRooms) do
			local room = Shared.ROOM_BY_ID[id]
			if not room or room.kind ~= "fight" then bad("seed %d: card room %s isn't a fight room", seed, id) continue end
			perFloor[room.floor] = (perFloor[room.floor] or 0) + 1
		end
		for f in ipairs(Shared.FLOORS) do
			local fights, minis = 0, 0
			for _, room in ipairs(Shared.ROOMS) do
				if room.kind == "fight" and room.floor == f then
					if room.mini then minis += 1 else fights += 1 end
				end
			end
			local want = math.min(Shared.CARD_ROOMS, fights) + minis
			if (perFloor[f] or 0) ~= want then bad("seed %d: floor %d has %d card rooms, not %d", seed, f, perFloor[f] or 0, want) end
		end
	end
end)

test("daily gives a real twist and gun, the same for the same day", function(bad)
	local starters = {}
	for _, item in ipairs(Shared.GUN_SHOP) do starters[item.id] = true end
	for _, id in ipairs(Shared.DEFAULT_GUNS) do starters[id] = true end
	for day = 20000, 20400 do
		local d = Shared.daily(day)
		if not d.twist or not table.find(Shared.TWISTS, d.twist) then bad("day %d: the twist isn't one of TWISTS", day) end
		local gun = Shared.ATTACKS[d.gun]
		if not (gun and gun.gun) then bad("day %d: %s is no gun", day, tostring(d.gun))
		elseif gun.found or gun.form or gun.floor or d.gun == "pistol" then bad("day %d: %s shouldn't be a daily gun", day, d.gun) end
		if d.day ~= day then bad("day %d: daily says it's day %s", day, tostring(d.day)) end
		local again = Shared.daily(day)
		if again.twist ~= d.twist or again.gun ~= d.gun then bad("day %d: two calls gave different dailies", day) end
	end
end)

-- (This was a known bug until 2026-10-26: the old daily() compared with yesterday's first pick, not its real twist.)
test("daily never has the same twist two days running, and uses every twist", function(bad)
		local seen = {}
		for day = 20000, 21000 do seen[Shared.daily(day).twist.id] = true end
		for _, t in ipairs(Shared.TWISTS) do
			if not seen[t.id] then bad("twist %s never comes up in 1000 days", t.id) end
		end
		local repeats = 0
		for day = 20000, 21000 do
			if Shared.daily(day).twist == Shared.daily(day - 1).twist then
				repeats += 1
				if repeats <= 3 then bad("days %d and %d both have %s", day - 1, day, Shared.daily(day).twist.id) end
			end
		end
		if repeats > 3 then bad("...and %d more", repeats - 3) end
	end)

test("bulletPos with no turn flies straight", function(bad)
	for _, age in ipairs({ 0, 0.5, 1, 2.5 }) do
		local x, z = Shared.bulletPos(3, -4, 10, 20, 0, age)
		if not (near(x, 3 + 10 * age) and near(z, -4 + 20 * age)) then bad("age %g: at (%g, %g)", age, x, z) end
		local x2, z2 = Shared.bulletPos(3, -4, 10, 20, nil, age)
		if x2 ~= x or z2 ~= z then bad("w = nil and w = 0 differ at age %g", age) end
	end
end)

test("bulletPos with a turn keeps its speed and starts off straight", function(bad)
	for _, case in ipairs({ { 30, 0, 2 }, { 0, -40, -3 }, { 25, 25, 0.5 }, { -12, 5, 6 } }) do
		local vx, vz, w = case[1], case[2], case[3]
		local speed = math.sqrt(vx * vx + vz * vz)
		local x0, z0 = Shared.bulletPos(5, 7, vx, vz, w, 0)
		if not (near(x0, 5) and near(z0, 7)) then bad("w = %g: it doesn't start where it was fired", w) end
		-- Over a very short time it covers speed x time, heading the way it was fired.
		local t = 0.001
		local x1, z1 = Shared.bulletPos(5, 7, vx, vz, w, t)
		local dist = math.sqrt((x1 - 5) ^ 2 + (z1 - 7) ^ 2)
		if not near(dist, speed * t, speed * t * 1e-3) then bad("w = %g: went %g in %gs, not %g", w, dist, t, speed * t) end
		if not near(((x1 - 5) * vx + (z1 - 7) * vz) / (dist * speed), 1, 1e-3) then bad("w = %g: it didn't start off the way it was aimed", w) end
		-- And its speed stays the same all the way along the curve.
		for _, age in ipairs({ 0.3, 1, 2.2 }) do
			local ax, az = Shared.bulletPos(5, 7, vx, vz, w, age)
			local bx, bz = Shared.bulletPos(5, 7, vx, vz, w, age + t)
			local v = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) / t
			if not near(v, speed, speed * 1e-3) then bad("w = %g: speed at age %g is %g, not %g", w, age, v, speed) end
		end
	end
end)

test("roomAt finds the room at each room's centre, and nothing far away", function(bad)
	for _, r in ipairs(Shared.ROOMS) do
		local found = Shared.roomAt(Vector3.new(r.x, 3, r.z))
		if found ~= r then bad("the centre of %s is in %s", r.id, found and found.id or "no room") end
		-- Just inside a wall counts, but not with a margin bigger than the gap.
		local edge = Vector3.new(r.x + r.w / 2 - 1, 3, r.z)
		if Shared.roomAt(edge) ~= r then bad("1 stud inside %s's east wall isn't in it", r.id) end
		if Shared.roomAt(edge, 2) == r then bad("1 stud inside %s's east wall counts even with a margin of 2", r.id) end
	end
	for _, p in ipairs({ Vector3.new(0, 0, 5000), Vector3.new(-5000, 0, 0), Vector3.new(500, 0, -150), Shared.LOBBY_SPOT.Position }) do
		local found = Shared.roomAt(p)
		if found then bad("%s is in %s", tostring(p), found.id) end
	end
end)

test("doorSpot is on the room's wall and points out of it", function(bad)
	for _, r in ipairs(Shared.ROOMS) do
		for side in pairs(SIDES) do
			local spot, out = Shared.doorSpot(r, side)
			if not near(out.Magnitude, 1) then bad("%s %s: the way out isn't a unit vector", r.id, side) end
			if Shared.roomAt(spot - out * 1) ~= r then bad("%s %s: a step back from the door isn't in the room", r.id, side) end
			local x, z = math.abs(spot.X - r.x), math.abs(spot.Z - r.z)
			if not (near(x, r.w / 2) or near(z, r.d / 2)) then bad("%s %s: the door isn't on a wall", r.id, side) end
		end
	end
end)

test("floorAt puts every room on its own floor, and floorStart on its floor", function(bad)
	for _, r in ipairs(Shared.ROOMS) do
		for _, dx in ipairs({ -r.w / 2, 0, r.w / 2 }) do
			local f = Shared.floorAt(Vector3.new(r.x + dx, 0, r.z))
			if f ~= r.floor then bad("%s (floor %d) is said to be on floor %d", r.id, r.floor, f) end
		end
	end
	for f in ipairs(Shared.FLOORS) do
		local spot = Shared.floorStart(f).Position
		if Shared.floorAt(spot) ~= f then bad("floor %d's start is on floor %d", f, Shared.floorAt(spot)) end
		if Shared.roomAt(spot) ~= Shared.floorRoom(f, "start") then bad("floor %d's start isn't in its landing", f) end
	end
	if Shared.floorAt(Vector3.new(-99999, 0, 0)) ~= 1 then bad("far west isn't floor 1") end
	if Shared.floorAt(Vector3.new(99999, 0, 0)) ~= #Shared.FLOORS then bad("far east isn't the top floor") end
end)

test("the lobby is south of the dungeon", function(bad)
	if not Shared.inLobby(Shared.LOBBY_SPOT.Position) then bad("LOBBY_SPOT isn't in the lobby") end
	for _, r in ipairs(Shared.ROOMS) do
		if Shared.inLobby(Vector3.new(r.x, 0, r.z + r.d / 2)) then bad("%s reaches into the lobby", r.id) end
	end
end)

test("dailyReward grows with the streak, then stops at a week", function(bad)
	if Shared.dailyReward(1) ~= Shared.DAILY_BASE then bad("a 1-day streak gives %g, not DAILY_BASE", Shared.dailyReward(1)) end
	if Shared.dailyReward(0) ~= Shared.DAILY_BASE then bad("no streak gives %g, not DAILY_BASE", Shared.dailyReward(0)) end
	for streak = 2, Shared.DAILY_STREAK_MAX do
		if Shared.dailyReward(streak) ~= Shared.dailyReward(streak - 1) + Shared.DAILY_STREAK_BONUS then bad("streak %d doesn't add the bonus", streak) end
	end
	local top = Shared.dailyReward(Shared.DAILY_STREAK_MAX)
	for _, streak in ipairs({ Shared.DAILY_STREAK_MAX + 1, 30, 365 }) do
		if Shared.dailyReward(streak) ~= top then bad("streak %d gives %g, not the cap %g", streak, Shared.dailyReward(streak), top) end
	end
end)

test("hasPossessed spots possessable kinds and their golden versions only", function(bad)
	local cases = {
		[""] = false, ["keeper"] = false, ["keeper_master,bell"] = false, ["bonehead"] = true, ["keeper,wick_golden"] = true,
		["bulwark_golden"] = true, ["seer"] = true, ["boneheadx"] = false, ["thistle"] = true, ["heartwood"] = false, ["thornback"] = true, ["heartwood,mourner_golden"] = true,
		-- (Killing the Hedgewarden gives its entry to everyone, so it proves nothing about possessing.)
		["warden"] = false, ["keeper,warden,heartwood"] = false, ["warden,thistle"] = true,
	}
	for list, want in pairs(cases) do
		if Shared.hasPossessed(list) ~= want then bad("hasPossessed(%q) isn't %s", list, tostring(want)) end
	end
	if Shared.hasPossessed(nil) ~= false then bad("hasPossessed(nil) isn't false") end
end)

test("lanternAngles fans n shots evenly, centred, no wider than maxFan", function(bad)
	for _, n in ipairs({ 0, 1 }) do
		if not deepEqual(Shared.lanternAngles(n), { 0 }) then bad("lanternAngles(%d) isn't { 0 }", n) end
	end
	for n = 2, Shared.LANTERN.max do
		local list = Shared.lanternAngles(n)
		if #list ~= n then bad("lanternAngles(%d) has %d angles", n, #list) continue end
		if not near(list[1], -list[n]) then bad("lanternAngles(%d) isn't centred", n) end
		if list[n] - list[1] > Shared.LANTERN.maxFan + 1e-9 then bad("lanternAngles(%d) is %g wide", n, list[n] - list[1]) end
		for k = 3, n do
			if not near(list[k] - list[k - 1], list[2] - list[1]) then bad("lanternAngles(%d) isn't evenly spaced", n) break end
		end
	end
end)

test("attackAngles: rings go evenly all the way round, others use their angles", function(bad)
	for id, a in pairs(Shared.ATTACKS) do
		local list = Shared.attackAngles(a)
		if a.ring then
			if #list ~= a.ring then bad("%s: %d angles for a ring of %d", id, #list, a.ring) end
			for k, angle in ipairs(list) do
				if not near(angle, (k - 1) * 360 / a.ring) then bad("%s: angle %d is %g", id, k, angle) break end
			end
		elseif list ~= a.angles then
			bad("%s: attackAngles isn't its angles", id)
		end
	end
end)

test("gunList shows every gun once, pistol first, and gunSource and gunStats work for each", function(bad)
	local list, seen = Shared.gunList(), {}
	if list[1] ~= "pistol" then bad("the list starts with %s", tostring(list[1])) end
	for _, id in ipairs(list) do
		if seen[id] then bad("%s is listed twice", id) end
		seen[id] = true
		local a = Shared.ATTACKS[id]
		if not (a and a.gun and not a.form) then bad("%s isn't a gun", id) continue end
		if type(Shared.gunSource(id)) ~= "string" then bad("gunSource(%s) isn't a string", id) end
		local s = Shared.gunStats(id)
		for _, key in ipairs({ "damage", "rate", "range" }) do
			local v = s[key]
			if type(v) ~= "number" or v ~= v or v <= 0 or v == math.huge then bad("gunStats(%s).%s is %s", id, key, tostring(v)) end
		end
		-- Found-only guns stay surprises; the pistol and the guns everyone has can always start a run.
		if a.found and Shared.canStartWith(id) then bad("%s is found-only but can be a starting gun", id) end
		if (id == "pistol" or table.find(Shared.DEFAULT_GUNS, id)) and not Shared.canStartWith(id) then bad("%s can't be a starting gun", id) end
	end
	for id, a in pairs(Shared.ATTACKS) do
		if a.gun and not a.form and not seen[id] then bad("%s is missing from the list", id) end
	end
end)

test("every higher floor's gun is sold at the Forge once found, and stays off the daily", function(bad)
	local sold = {}
	for _, item in ipairs(Shared.GUN_SHOP) do sold[item.id] = item.cost end
	for id, a in pairs(Shared.ATTACKS) do
		if a.gun and a.floor and not a.form then
			if not sold[id] then bad("%s is a floor %d gun but not at the Forge", id, a.floor) end
			if a.found then bad("%s is a floor gun and found-only", id) end
			if table.find(Shared.DAILY_GUNS, id) then bad("%s is a floor gun on the daily's list", id) end
		end
	end
end)

test("the garden's guns keep the plan's numbers and prices", function(bad)
	local plan = {
		whirligig = { cost = 100, cooldown = 0.9, speed = 40, damage = 2, radius = 0.7, clip = 3, reload = 1.5, life = 0.6 },
		hummingbird = { cost = 105, cooldown = 0.14, speed = 100, damage = 3.2, radius = 0.4, clip = 12 },
		changeling = { cost = 110, cooldown = 0.55, speed = 90, damage = 5, radius = 0.5, clip = 4, reload = 1.4 },
		graft = { cost = 115, cooldown = 0.3, speed = 80, damage = 2.5, radius = 0.45, clip = 8, reload = 1.2 },
	}
	local sold = {}
	for _, item in ipairs(Shared.GUN_SHOP) do sold[item.id] = item.cost end
	for id, want in pairs(plan) do
		local a = Shared.ATTACKS[id]
		if not a then bad("%s is missing", id) continue end
		if a.floor ~= 5 then bad("%s isn't on floor 5", id) end
		if sold[id] ~= want.cost then bad("%s costs %s, not %d", id, tostring(sold[id]), want.cost) end
		for key, v in pairs(want) do
			if key ~= "cost" and a[key] ~= v then bad("%s.%s is %s, not %s", id, key, tostring(a[key]), tostring(v)) end
		end
		if not (a.desc and a.kick and a.shell and a.color) then bad("%s is missing its desc, kick, shell or colour", id) end
		if #a.angles ~= 1 or a.angles[1] ~= 0 then bad("%s doesn't fire one straight shot", id) end
		if not Shared.rangeGun(id) then bad("%s can't be tried on the Firing Range", id) end
		if not Shared.canStartWith(id) then bad("%s can't be a starting gun once bought", id) end
	end
	local w, s, g = Shared.ATTACKS.whirligig.whirl, Shared.ATTACKS.changeling.swap, Shared.ATTACKS.hummingbird.graze
	if not (w.radius == 10 and w.pull == 9 and w.stop == 1.5 and w.life == 2.5 and w.tick == 0.5 and w.damage == 1.5 and w.max == 2) then bad("the whirl isn't the plan's") end
	if not (s.cooldown == 1.2 and s.invuln == 0.5 and s.daze == 0.8) then bad("the swap isn't the plan's") end
	if not (g.radius == 3.2 and g.trickle == 1.2 and g.rangeTrickle == 0.25) then bad("the graze isn't the plan's") end
	-- A swap's moment unhurt must not outlast the enemy's daze (or it could walk into you while you can't be hit back).
	if s.invuln > s.daze then bad("the swap's invulnerability outlasts the daze") end
	-- The Hummingbird never reloads: a clip, but no reload time, and only its trickle and grazes fill it.
	if Shared.ATTACKS.hummingbird.reload then bad("the Hummingbird has a reload") end
	if g.radius <= Shared.PLAYER_RADIUS + Shared.ENEMY_BULLET_RADIUS then bad("a graze ring no wider than a hit") end
	local gv = Shared.ATTACKS.graft.graft
	if not (gv.weakAt == 0.7 and gv.reach == 30 and gv.leap == true) then bad("the graft isn't the plan's") end
	-- (Risk 2's guard: the plan's suggested 3 s, and it must be there at all or chained leaps keep you in bodies.)
	if gv.gap ~= 3 then bad("the gap after a body taken through the graft is %s, not the plan's 3 s", tostring(gv.gap)) end
	if gv.weakAt <= Shared.WEAK_AT or gv.weakAt >= 1 then bad("a graft doesn't make an enemy weak sooner") end
end)

test("only what can be possessed today can be grafted, never a boss nor the mini boss", function(bad)
	for kind, def in pairs(Shared.ENEMIES) do
		local can = Shared.graftable(kind)
		if (def.boss or def.mini) and can then bad("%s can be grafted", kind) end
		if not table.find(Shared.POSSESSABLE, kind) and can then bad("%s can be grafted but not possessed", kind) end
		if table.find(Shared.POSSESSABLE, kind) and not def.boss and not def.mini and not can then bad("%s can be possessed but not grafted", kind) end
	end
	if not Shared.graftable("bonehead") or Shared.graftable("warden") or Shared.graftable("heartwood") or Shared.graftable("nonsense") then bad("the sample kinds came out wrong") end
end)

test("a graft makes an enemy weak sooner, but never a boss's or the mini boss's", function(bad)
	local gv = Shared.ATTACKS.graft.graft
	local E = Shared.ENEMIES
	if Shared.weakAt(E.bonehead, false, gv.weakAt) ~= gv.weakAt then bad("a grafted bonehead isn't weak at %g", gv.weakAt) end
	if Shared.weakAt(E.bonehead, true, gv.weakAt) ~= math.max(gv.weakAt, 0.6) then bad("the party twist and a graft don't take the larger") end
	if Shared.weakAt(E.warden, false, gv.weakAt) ~= Shared.WEAK_AT then bad("a graft would make the Hedgewarden kneel early") end
	if Shared.weakAt(E.heartwood, false, gv.weakAt) ~= Shared.WEAK_AT then bad("a graft changed a boss's weak share") end
	if Shared.weakAt(E.thistle, false, nil) ~= E.thistle.weakAt then bad("no graft changed the Thistle's own weak share") end
end)

test("a graft's reach: the plan's 30 studs, Long Reach on top, and never less than an ordinary possession", function(bad)
	local function fake(attrs)
		return { GetAttribute = function(_, name) return attrs[name] end }
	end
	local gv = Shared.ATTACKS.graft.graft
	if Shared.graftReach(fake({}), 2) ~= gv.reach then bad("a plain graft reaches %g, not %g", Shared.graftReach(fake({}), 2), gv.reach) end
	if Shared.graftReach(fake({ Reach = 5 }), 2) ~= gv.reach + 5 then bad("Long Reach doesn't reach farther with a graft") end
	if Shared.graftReach(fake({}), 40) < Shared.possessRange(fake({})) + 40 then bad("a graft on a huge enemy reaches less than an ordinary possession") end
	if gv.reach <= Shared.POSSESS_RANGE + 3 then bad("a graft reaches hardly farther than an ordinary possession") end
end)

test("whirlStep drags toward the middle at the pull's speed, stops short, and leaves what's out of reach", function(bad)
	local w = Shared.ATTACKS.whirligig.whirl
	local c = Vector3.new(0, 3, 0)
	local p = Shared.whirlStep(Vector3.new(8, 3, 0), c, w, 0.1)
	if not near(p.X, 8 - w.pull * 0.1) or not near(p.Z, 0) then bad("one step from 8 went to (%g, %g)", p.X, p.Z) end
	if p.Y ~= 3 then bad("it changed the height") end
	p = Shared.whirlStep(Vector3.new(2, 3, 0), c, w, 1)
	if not near(p.X, w.stop) then bad("a long step from 2 went to %g, not %g", p.X, w.stop) end
	p = Shared.whirlStep(Vector3.new(1, 3, 0), c, w, 0.1)
	if p.X ~= 1 then bad("something inside the stop moved") end
	p = Shared.whirlStep(Vector3.new(0, 3, w.radius + 0.5), c, w, 0.1)
	if p.Z ~= w.radius + 0.5 then bad("something out of reach moved") end
	-- Over its whole life, from anywhere in reach, it never passes the middle.
	local q = Vector3.new(-6, 3, 7)
	for _ = 1, math.ceil(w.life * 60) do q = Shared.whirlStep(q, c, w, 1 / 60) end
	if (q - c).Magnitude < w.stop - 1e-6 then bad("it was dragged past the stop, %g from the middle", (q - c).Magnitude) end
end)

test("spotClear keeps a swap inside the room and out of pillars and standing props", function(bad)
	local room = { x = 100, z = 50, w = 40, d = 30, pillars = { { 10, 0, 4 } }, props = { { x = 90, z = 50, hx = 1, hz = 2, dead = false }, { x = 100, z = 60, hx = 1, hz = 1, dead = true } } }
	local function clear(x, z, r) return Shared.spotClear(room, Vector3.new(x, 3, z), r) end
	if not clear(100, 50, 1) then bad("the middle isn't clear") end
	if clear(119.5, 50, 1) or clear(100, 64.5, 1) then bad("a spot against the wall is clear") end
	if clear(150, 50, 1) then bad("a spot outside the room is clear") end
	if clear(110, 50, 1) or clear(112.5, 50, 1) then bad("a spot in or touching the pillar is clear") end
	if not clear(113.2, 50, 1) then bad("a spot just off the pillar isn't clear") end
	if clear(90, 51, 1) then bad("a spot on a standing prop is clear") end
	if not clear(100, 60, 1) then bad("a broken prop still blocks") end
	if clear(117, 50, 2.5) and not clear(117, 50, 1) then bad("a bigger thing fits where a smaller one doesn't") end
end)

test("swapFits: a Changeling swap is a real trade of places, or none", function(bad)
	local r, pr = Shared.ENEMIES.mourner.radius, 1
	local function v(x, z) return Vector3.new(x, 3, z) end
	-- An ordinary swap across the room: fine, and still fine when a wall pushes the enemy in a little.
	if not Shared.swapFits(v(0, 0), v(0, 0), v(20, 0), r, pr) then bad("a plain swap doesn't fit") end
	if not Shared.swapFits(v(0, 0), v(r + 0.9, 0), v(20, 0), r, pr) then bad("a swap pushed off a wall a little doesn't fit") end
	-- Pushed far from where you stood (round a prop), or both of you ending on one spot: no swap.
	if Shared.swapFits(v(0, 0), v(6, 0), v(20, 0), r, pr) then bad("a swap that puts the enemy 6 studs from your spot fits") end
	if Shared.swapFits(v(0, 0), v(0, 0), v(1.5, 0), r, pr) then bad("a point-blank swap that leaves you on top of each other fits") end
	if Shared.swapFits(v(0, 0), v(2, 0), v(3, 0), r, pr) then bad("a swap pushed onto the enemy's own spot fits") end
end)

test("a Graftvine leap needs a weak graft: a grafted Mourner at 90% isn't weak, at 70% it is", function(bad)
	-- (Piper's leap test, 2026-11-10: the grafted Mourner was at 90%, so no leap was due.)
	local m, gv = Shared.ENEMIES.mourner, Shared.ATTACKS.graft.graft
	local at = Shared.weakAt(m, false, gv.weakAt)
	if 0.9 <= at then bad("a grafted Mourner at 90%% is already weak (weak at %g)", at) end
	if 0.7 > at then bad("a grafted Mourner at 70%% isn't weak yet (weak at %g)", at) end
	if 0.5 <= Shared.weakAt(m, false, nil) then bad("an ungrafted Mourner at 50%% is weak") end
	if not Shared.graftable("mourner") or not Shared.graftable("thistle") then bad("a Mourner or a Thistle can't be grafted") end
end)

test("a fight left with nobody inside starts over soon, but not before a moment's grace", function(bad)
	-- (Long enough that a player pulled in at a fight's start is always counted first; short enough not to strand anyone.)
	if not (Shared.EMPTY_FIGHT >= 2 and Shared.EMPTY_FIGHT <= 10) then bad("an empty fight waits %s s to start over", tostring(Shared.EMPTY_FIGHT)) end
end)

test("ammoFollow takes the shots still on their way off the server's count, within the clip", function(bad)
	if Shared.ammoFollow(5, 10, 10, 12) ~= 5 then bad("nothing on its way, and the count isn't the server's") end
	if Shared.ammoFollow(5, 10, 12, 12) ~= 3 then bad("two on their way didn't come off") end
	if Shared.ammoFollow(1, 10, 14, 12) ~= 0 then bad("it went below empty") end
	if Shared.ammoFollow(20, 10, 10, 12) ~= 12 then bad("it went past the clip") end
	if Shared.ammoFollow(5, 12, 10, 12) ~= 5 then bad("a server ahead of the screen took shots off") end
end)

test("turnBullet turns a bullet in place and keeps its speed", function(bad)
	local b = { x = 1, z = 2, vx = 30, vz = 40, t0 = 10 }
	Shared.turnBullet(b, math.pi / 2, 10.5)
	if not (near(b.x, 16) and near(b.z, 22)) then bad("it moved to (%g, %g), not (16, 22)", b.x, b.z) end
	if not (near(b.vx, -40) and near(b.vz, 30)) then bad("velocity is (%g, %g), not (-40, 30)", b.vx, b.vz) end
	if b.t0 ~= 10.5 or b.born ~= 10 then bad("t0/born are %s/%s", tostring(b.t0), tostring(b.born)) end
	Shared.turnBullet(b, 0.3, 11)
	if b.born ~= 10 then bad("a second turn changed born") end
end)

test("steerBullet turns toward the target by at most turn", function(bad)
	local b = { x = 0, z = 0, vx = 10, vz = 0, t0 = 0 }
	Shared.steerBullet(b, 0, 100, 0.1, 0) -- target straight to one side: it turns the most it may
	if not near(math.atan2(b.vz, b.vx), 0.1) then bad("turned %g, not 0.1", math.atan2(b.vz, b.vx)) end
	local c = { x = 0, z = 0, vx = 10, vz = 0, t0 = 0 }
	Shared.steerBullet(c, 100, 5, 1, 0) -- a small turn needed: it turns just that far
	if not near(math.atan2(c.vz, c.vx), math.atan2(5, 100)) then bad("turned %g, not %g", math.atan2(c.vz, c.vx), math.atan2(5, 100)) end
end)

test("guideBullet: a seeker curves toward an enemy ahead, a boomerang comes home", function(bad)
	local seeker = { x = 0, z = 0, vx = 20, vz = 0, t0 = 0, home = 5 }
	Shared.guideBullet(seeker, 0, 0.1, { { pos = Vector3.new(10, 0, 10) } })
	if not (seeker.vz > 0) then bad("the seeker didn't turn toward the enemy") end
	local behind = { x = 0, z = 0, vx = 20, vz = 0, t0 = 0, home = 5 }
	Shared.guideBullet(behind, 0, 0.1, { { pos = Vector3.new(-10, 0, 1) }, { pos = Vector3.new(10, 0, 10), dead = true } })
	if behind.vz ~= 0 then bad("the seeker turned toward an enemy behind it, or a dead one") end
	local boomerang = { x = 0, z = 0, vx = 20, vz = 0, t0 = 0, boomerang = 0.6, curl = 1.5 }
	if Shared.guideBullet(boomerang, 0.1, 0.1, {}, Vector3.new(0, 0, 0)) then bad("the boomerang was caught on its way out") end
	if boomerang.returning then bad("the boomerang turned back too soon") end
	local back = { x = 0, z = 0, vx = 0, vz = 0, t0 = 0, born = 0, boomerang = 0.6 }
	if not Shared.guideBullet(back, 1, 0.1, {}, Vector3.new(1, 0, 1)) then bad("the boomerang wasn't caught next to its thrower") end
	if not back.returning then bad("the boomerang never turned back") end
end)

test("bounceBullet mirrors a bullet off a wall", function(bad)
	local b = { x = 0, z = 0, vx = 10, vz = 5, t0 = 0, bounce = 1 }
	local hit = { Normal = Vector3.new(-1, 0, 0), Position = Vector3.new(20, 3, 10) }
	if not Shared.bounceBullet(b, hit, 2) then bad("it didn't bounce") end
	if not (near(b.vx, -10) and near(b.vz, 5)) then bad("velocity is (%g, %g), not (-10, 5)", b.vx, b.vz) end
	if not (near(b.x, 19.8) and near(b.z, 10)) then bad("it's at (%g, %g), not just off the wall", b.x, b.z) end
	if b.bounce ~= 0 or b.t0 ~= 2 or b.born ~= 0 then bad("bounce/t0/born are %s/%s/%s", tostring(b.bounce), tostring(b.t0), tostring(b.born)) end
	local flat = { x = 0, z = 0, vx = 10, vz = 5, t0 = 0, bounce = 1 }
	if Shared.bounceBullet(flat, { Normal = Vector3.new(0, 1, 0), Position = Vector3.zero }, 1) then bad("it bounced off the floor") end
end)

test("spiritGain: a share of the enemy's health times its worth, a pip every SPIRIT.perPip enemies", function(bad)
	local per = Shared.SPIRIT.perPip
	if not near(Shared.spiritGain(10, 10, 1), 1 / per) then bad("a whole solo enemy gives %g, not %g", Shared.spiritGain(10, 10, 1), 1 / per) end
	if not near(Shared.spiritGain(5, 10, 1), 0.5 / per) then bad("half a solo enemy gives %g", Shared.spiritGain(5, 10, 1)) end
	-- Four players: the enemy has 1 + 0.35 x 3 times the health, and a quarter of it is worth a solo enemy's quarter x 4.
	local hp4 = 10 * (1 + 0.35 * 3)
	if not near(Shared.spiritGain(hp4 / 4, hp4, 4), 1 / per) then bad("a quarter of a four-player enemy gives %g, not %g", Shared.spiritGain(hp4 / 4, hp4, 4), 1 / per) end
	local boss = Shared.SPIRIT.bossWorth
	if not near(Shared.spiritGain(300, 300, boss), boss / per) then bad("a whole solo boss gives %g, not %g", Shared.spiritGain(300, 300, boss), boss / per) end
	if Shared.spiritGain(5, 0, 1) ~= 0 or Shared.spiritGain(5, nil, 1) ~= 0 or Shared.spiritGain(5, -3, 1) ~= 0 then bad("a zero, missing or negative max doesn't give 0") end
	if Shared.spiritGain(-4, 10, 1) ~= 0 then bad("negative damage gives %g", Shared.spiritGain(-4, 10, 1)) end
	-- (Overkill is the caller's: it passes only the health really taken, so this is just the sum.)
	if not near(Shared.spiritGain(3, 10, 1) + Shared.spiritGain(7, 10, 1), Shared.spiritGain(10, 10, 1)) then bad("two hits don't add up to one") end
	local s = Shared.SPIRIT
	if not (s.maxPips >= s.startPips and s.startPips >= s.cost and s.floorPips <= s.maxPips and s.leaveSafe > 0 and s.leaveSafe < Shared.HIT_INVULN) then bad("SPIRIT's numbers don't fit together") end
	if not Shared.TIPS.spirit or not Shared.cleanTips({ "roll", "spirit" }).spirit then bad("the spirit tip isn't a kept tip id") end
	if not deepEqual(Shared.cleanTips({ "roll", "ward", "forge", "leap" }), { roll = true, ward = true, forge = true, leap = true }) then bad("an old save's tips don't load as they were") end
end)

test("spirit meter: worth, clamping, the Spirit attribute's rounding, the floor top-up and paying", function(bad)
	local s = Shared.SPIRIT
	if Shared.spiritWorth(1, false, false) ~= 1 or Shared.spiritWorth(3, false, false) ~= 3 then bad("an enemy isn't worth the players in the run") end
	if Shared.spiritWorth(0, false, false) ~= 1 or Shared.spiritWorth(nil, false, false) ~= 1 then bad("an enemy with nobody counted isn't worth 1") end
	if Shared.spiritWorth(2, true, false) ~= 2 * s.bossWorth then bad("a boss with two players is worth %g", Shared.spiritWorth(2, true, false)) end
	if Shared.spiritWorth(2, true, true) ~= 2 * s.bossWorth * s.partyFill then bad("a Party-day boss is worth %g", Shared.spiritWorth(2, true, true)) end
	if Shared.spiritWorth(1, false, true) ~= s.partyFill then bad("a Party-day enemy is worth %g", Shared.spiritWorth(1, false, true)) end
	if Shared.spiritClamp(s.maxPips + 2) ~= s.maxPips or Shared.spiritClamp(-1) ~= 0 or Shared.spiritClamp(0 / 0) ~= 0 or Shared.spiritClamp(nil) ~= 0 then bad("the meter isn't kept between empty and full") end
	if Shared.spiritShown(1.23456) ~= 1.23 or Shared.spiritShown(0.996) ~= 1 or Shared.spiritShown(s.maxPips + 1) ~= s.maxPips then bad("the shown meter isn't rounded to 0.01 and kept in range") end
	if Shared.spiritFloor(0) ~= s.floorPips or Shared.spiritFloor(0.4) ~= math.max(0.4, s.floorPips) then bad("a low meter isn't topped up on a new floor") end
	if Shared.spiritFloor(s.maxPips) ~= s.maxPips or Shared.spiritFloor(2.5) ~= math.min(s.maxPips, math.max(2.5, s.floorPips)) then bad("the floor top-up lowered a meter") end
	-- Paying: the kneeling mini boss is free, then a free possession, then SPIRIT.cost pips.
	local ok, pips, free = Shared.spiritPay(0, 0, true)
	if not ok or pips ~= 0 or free ~= 0 then bad("the kneeling mini boss isn't free") end
	ok, pips, free = Shared.spiritPay(0.5, 2, true)
	if not ok or pips ~= 0.5 or free ~= 2 then bad("the kneeling mini boss used a free possession or a pip") end
	ok, pips, free = Shared.spiritPay(2, 3, false)
	if not ok or pips ~= 2 or free ~= 2 then bad("a free possession wasn't used first (%s, %g, %g)", tostring(ok), pips, free) end
	ok, pips, free = Shared.spiritPay(2.5, 0, false)
	if not ok or not near(pips, 2.5 - s.cost) or free ~= 0 then bad("a paid possession left %g", pips) end
	ok, pips, free = Shared.spiritPay(s.cost - 0.1, 0, false)
	if ok or not near(pips, s.cost - 0.1) or free ~= 0 then bad("too little spirit paid, or changed the meter") end
	ok, pips = Shared.spiritPay(s.cost - 0.001, 0, false)
	if not ok or pips ~= 0 then bad("a meter that shows a full pip couldn't pay (left %g)", pips) end
	ok, pips, free = Shared.spiritPay(0, nil, false)
	if ok or pips ~= 0 or free ~= 0 then bad("no free possessions and no spirit still paid") end
	-- The pip row: a pip within SPIRIT.near of full draws full, the same line spiritPay pays at.
	if Shared.spiritPip(2.996, 3) ~= 1 or Shared.spiritPip(1 - s.near, 1) ~= 1 then bad("a pip within SPIRIT.near of full doesn't draw full") end
	if not near(Shared.spiritPip(2.5, 3), 0.5) or Shared.spiritPip(1.5, 3) ~= 0 or Shared.spiritPip(3, 1) ~= 1 or Shared.spiritPip(nil, 1) ~= 0 then bad("a pip doesn't draw as full as the meter") end
	if not near(Shared.spiritPip(0.99, 1), 0.99) then bad("a pip 0.01 short of full draws %g", Shared.spiritPip(0.99, 1)) end
	for _, x in ipairs({ 0.98, 0.99, 0.994, 0.995, 0.996, 1, 1.5 }) do
		if (Shared.spiritPip(x, 1) == 1) ~= (Shared.spiritPay(x, 0, false)) then bad("a meter at %g draws its first pip %s but %s pay", x, Shared.spiritPip(x, 1) == 1 and "full" or "not full", Shared.spiritPay(x, 0, false) and "can" or "can't") end
	end
end)

test("shotStats: Double Barrel splits the middle shot by DOUBLE_BARREL_SPLIT, Triple Barrel keeps it between them", function(bad)
	local function fake(attrs)
		return { GetAttribute = function(_, name) return attrs[name] end }
	end
	local d = Shared.DOUBLE_BARREL_SPLIT
	if d ~= 3 then bad("the split is %g, not the plan's 3", d) end
	local want = {
		pistol = { [0] = { 0 }, [1] = { -3, 3 }, [2] = { -3, 0, 3 }, [3] = { -3, 0, 3 } },
		buster = { [0] = { -16, -8, 0, 8, 16 }, [1] = { -16, -8, -3, 3, 8, 16 }, [2] = { -16, -8, -3, 0, 3, 8, 16 } },
		boomerang = { [0] = { -26 }, [1] = { -29, -23 }, [2] = { -29, -26, -23 } },
	}
	for id, byExtra in pairs(want) do
		local a = Shared.ATTACKS[id]
		for extra, angles in pairs(byExtra) do
			local got = Shared.shotStats(a, fake({ ExtraShots = extra }))
			if not deepEqual(got, angles) then bad("%s with ExtraShots %d fires %s", id, extra, table.concat(got, ", ")) end
		end
		if not deepEqual(a.angles, byExtra[0]) then bad("%s's own angles were changed", id) end
	end
	-- (No attribute at all is the same as none.)
	if not deepEqual(Shared.shotStats(Shared.ATTACKS.pistol, fake({})), { 0 }) then bad("a player without ExtraShots doesn't fire one shot") end
	-- On one enemy 10 studs off, even the smallest, Triple Barrel's three pistol shots all hit (as the server counts a
	-- hit: closer than the two radii added up), so it's never worse than Double Barrel's two.
	local smallest = math.huge
	for _, e in pairs(Shared.ENEMIES) do smallest = math.min(smallest, e.radius) end
	local reach = smallest + Shared.ATTACKS.pistol.radius
	for _, extra in ipairs({ 1, 2 }) do
		local hits = 0
		for _, a in ipairs(Shared.shotStats(Shared.ATTACKS.pistol, fake({ ExtraShots = extra }))) do
			if math.abs(10 * math.sin(math.rad(a))) < reach then hits += 1 end
		end
		if hits ~= extra + 1 then bad("with ExtraShots %d, %d shots hit an enemy 10 studs off", extra, hits) end
	end
end)

test("the barrel cards: Triple Barrel only after Double Barrel, and no Double Barrel once you hold either", function(bad)
	local C = Shared.CARD_BY_ID
	local double, triple = C.double, C.triple
	if not (double and triple) then bad("a barrel card is missing") return end
	if not (double.once and triple.once and double.rarity == "legendary" and triple.rarity == "legendary" and triple.needs == "double") then bad("the barrel cards aren't the plan's") end
	if table.find(Shared.CARDS, double) ~= table.find(Shared.CARDS, triple) - 1 then bad("Double Barrel isn't just before Triple Barrel") end
	if not Shared.cardFitsHeld(double, "") or not Shared.cardFitsHeld(double, nil) or not Shared.cardFitsHeld(double, "heart,hot") then bad("Double Barrel can't be dealt to a fresh hand") end
	if Shared.cardFitsHeld(double, "heart,double") then bad("Double Barrel can be dealt twice") end
	if Shared.cardFitsHeld(double, "triple") then bad("Double Barrel can be dealt to someone with Triple Barrel (an old save)") end
	if Shared.cardFitsHeld(triple, "") or Shared.cardFitsHeld(triple, "heart,hot") then bad("Triple Barrel can be dealt without Double Barrel") end
	if not Shared.cardFitsHeld(triple, "heart,double") then bad("Triple Barrel can't be dealt after Double Barrel") end
	if Shared.cardFitsHeld(triple, "double,triple") then bad("Triple Barrel can be dealt twice") end
	-- Every other card keeps today's rule: a once card only once, the rest any number of times.
	for _, c in ipairs(Shared.CARDS) do
		if c.needs and not C[c.needs] then bad("%s needs %s, which is no card", c.id, c.needs) end
		if c ~= double and c ~= triple then
			if not Shared.cardFitsHeld(c, "") then bad("%s can't be dealt to a fresh hand", c.id) end
			local again = Shared.cardFitsHeld(c, "heart," .. c.id)
			if again ~= not c.once then bad("%s already held: can be dealt again is %s", c.id, tostring(again)) end
		end
	end
end)

test("Berserker is +40% gun damage, once a run, and says so", function(bad)
	local b = Shared.CARD_BY_ID.berserk
	if not b then bad("Berserker is missing") return end
	if not (b.once and b.risky and b.rarity == "rare") then bad("Berserker isn't a once-a-run risky rare") end
	if not string.find(b.text, "40%", 1, true) or not string.find(b.text, "0.5s", 1, true) then bad("Berserker's text doesn't say 40%% and 0.5s: %s", b.text) end
	if Shared.cardFitsHeld(b, "berserk") or Shared.cardFitsHeld(b, "hot,berserk,berserk") then bad("Berserker can be dealt to someone who holds it (an old run's two included)") end
	if not Shared.cardFitsHeld(b, "hot,hot") then bad("Berserker can't be dealt after Hot Rounds") end
end)

test("unscathedHeart: one no-hit heart a floor, again on the next floor and in a new run", function(bad)
	local default = Shared.CARD_STATS.NoHitHeart
	if default ~= 0 then bad("a run should start with NoHitHeart 0, not %s", tostring(default)) end
	local heart, mark = Shared.unscathedHeart(default, 1)
	if not heart or mark ~= 1 then bad("the first no-hit room of a run gives no heart") end
	heart, mark = Shared.unscathedHeart(mark, 1)
	if heart or mark ~= 1 then bad("a second no-hit room on floor 1 gives a heart") end
	heart, mark = Shared.unscathedHeart(mark, 2)
	if not heart or mark ~= 2 then bad("the first no-hit room on floor 2 gives no heart") end
	heart = Shared.unscathedHeart(mark, 2)
	if heart then bad("a second no-hit room on floor 2 gives a heart") end
	-- A late joiner (no attribute yet) and a saved run continued on floor 3 (it was saved on arrival, with floor 2's mark).
	if not Shared.unscathedHeart(nil, 3) then bad("someone without a mark gets no heart") end
	if not Shared.unscathedHeart(2, 3) then bad("a continued run on floor 3 gets no heart") end
	-- The mark rides along in a saved run, as every CARD_STATS value does.
	local s = Shared.checkpointFrom(function(name) return name == "NoHitHeart" and 2 or nil end, 3, 1)
	if s.stats.NoHitHeart ~= 2 then bad("a checkpoint doesn't keep NoHitHeart") end
end)

-- Run them --------------------------------------------------------------------------------------------------------
local failed, passed, expected = 0, 0, 0
for _, t in ipairs(tests) do
	local problems = {}
	local function bad(message, ...)
		table.insert(problems, string.format(message, ...))
	end
	local ok, err = pcall(t.fn, bad)
	if not ok then table.insert(problems, "error: " .. tostring(err)) end
	if t.xfail then
		if #problems > 0 then
			expected += 1
			print("XFAIL " .. t.name .. "  (known bug: " .. t.xfail .. ")")
		else
			failed += 1
			print("XPASS " .. t.name .. "  (it passes now: take off its xfail mark in tests/run.luau)")
		end
	elseif #problems > 0 then
		failed += 1
		print("FAIL  " .. t.name)
		for i, p in ipairs(problems) do
			if i > 12 then print("      ...and " .. (#problems - 12) .. " more") break end
			print("      " .. p)
		end
	else
		passed += 1
		print("PASS  " .. t.name)
	end
end
print(string.format("%d tests: %d passed, %d failed, %d known failures", #tests, passed, failed, expected))
if failed > 0 then error("some tests failed", 0) end
