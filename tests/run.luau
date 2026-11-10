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
		if possessable[kind] and not collected[kind .. "_golden"] then bad("%s has no golden Bestiary entry", kind) end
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

test("cleanTips keeps known tip ids only, and an old save without any is an empty set", function(bad)
	local set = Shared.cleanTips({ "roll", "nonsense", 5, "ward", "roll", "forge" })
	if not set.roll or not set.ward or not set.forge then bad("a known tip was dropped") end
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
	local berserk = Shared.shotDamage(pistol, fake({ PistolDmg = pistol.damage + 3 }))
	if not same(berserk, pistol.damage + 3) then bad("Berserker's +3 makes a pistol do %g", berserk) end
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

test("remix rolls a layout and two different waves for every fight room", function(bad)
	for seed = 1, 50 do
		local r = Shared.remix(Random.new(seed))
		for _, room in ipairs(Shared.ROOMS) do
			if room.kind == "fight" then
				local layout = r.layouts[room.id]
				if not (layout and Shared.LAYOUTS[room.base][layout]) then bad("seed %d: %s's layout %s doesn't exist", seed, room.id, tostring(layout)) end
				local waves = r.waves[room.id]
				if not waves or not waves[1] or not waves[2] then bad("seed %d: %s hasn't two waves", seed, room.id)
				elseif rawequal(waves[1], waves[2]) then bad("seed %d: %s got the same wave twice", seed, room.id) end
			elseif r.layouts[room.id] or r.waves[room.id] then
				bad("seed %d: %s isn't a fight room but got a layout or waves", seed, room.id)
			end
		end
		if type(r.swap) ~= "boolean" then bad("seed %d: swap isn't true or false", seed) end
	end
end)

test("remix deals cards in CARD_ROOMS fight rooms a floor", function(bad)
	for seed = 1, 50 do
		local r = Shared.remix(Random.new(seed))
		local perFloor = {}
		for id in pairs(r.cardRooms) do
			local room = Shared.ROOM_BY_ID[id]
			if not room or room.kind ~= "fight" then bad("seed %d: card room %s isn't a fight room", seed, id) continue end
			perFloor[room.floor] = (perFloor[room.floor] or 0) + 1
		end
		for f in ipairs(Shared.FLOORS) do
			local fights = 0
			for _, room in ipairs(Shared.ROOMS) do
				if room.kind == "fight" and room.floor == f then fights += 1 end
			end
			local want = math.min(Shared.CARD_ROOMS, fights)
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
