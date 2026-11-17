-- The server's part for upgrade cards.
-- GServer requires the parts in order. What one shares with the others goes through G (see State): what it
-- uses comes in at the top, and what the others use from it goes out at the bottom.
local G = require(script.Parent.State)
local Shared, remote, FxRemote, gameState, tower, rooms = G.Shared, G.remote, G.FxRemote, G.gameState, G.tower, G.rooms
local phantoms, runners, fx, onboardingStep, runStep, stats = G.phantoms, G.runners, G.fx, G.onboardingStep, G.runStep, G.stats
local setWalk, revive, setDoors, dropHeart = G.setWalk, G.revive, G.setDoors, G.dropHeart

-- Upgrade cards ---------------------------------------------------------------------------------
-- After a few fight rooms a floor (Shared.CARD_ROOMS, picked by the remix) and at each landing, everyone in the run
-- picks one of three cards (Shared.CARDS) while the doors stay shut.
-- A room cleared without a hit (unscathed) deals better odds. The cards' effects are player attributes
-- (Shared.CARD_STATS) that the rest of this script reads; resetPlayer clears them for the next run.
-- (All in one table, to keep the number of local names down.)
local cards = {
	remote = remote("Card"),
	hands = {}, -- player -> { cards = { id, id, id }, run } while they're choosing
}
-- (limit: how far a card taken again can push it, a floor when k shrinks it and a ceiling when k grows it.)
local function mult(player, name, k, limit)
	local v = (player:GetAttribute(name) or 1) * k
	if limit then v = k < 1 and math.max(v, limit) or math.min(v, limit) end
	player:SetAttribute(name, v)
end
local function add(player, name, n)
	player:SetAttribute(name, (player:GetAttribute(name) or 0) + n)
end
cards.effects = {
	heart = function(p) add(p, "MaxHP", 2) add(p, "HP", 2) end,
	mend = function(p) p:SetAttribute("HP", p:GetAttribute("MaxHP")) end,
	blank = function(p) add(p, "Blanks", 2) end,
	hot = function(p) add(p, "GunMult", 0.2) end,
	rapid = function(p) mult(p, "FireRate", 0.85, 0.6) end,
	big = function(p) mult(p, "ShotSize", 1.4) end,
	swift = function(p) mult(p, "SpeedMult", 1.15) end,
	longroll = function(p) mult(p, "RollMult", 1.35) end,
	sturdy = function(p) mult(p, "BodyMult", 1.5) end,
	reach = function(p) add(p, "Reach", 5) end,
	burst = function(p) add(p, "EjectPower", 1.5) end, -- (x2.5 the first time, then +1.5 more each)
	quickhands = function(p) mult(p, "ReloadMult", 0.6) end,
	pockets = function(p) mult(p, "ClipMult", 1.5) end,
	pierce = function(p) p:SetAttribute("Pierce", true) end,
	bounce = function(p) add(p, "Bounce", 1) end,
	siphon = function(p) add(p, "EjectHeal", 1) end,
	brutal = function(p) mult(p, "HostDmg", 1.5, 3) end,
	cracked = function(p)
		mult(p, "DmgMult", 1.5)
		p:SetAttribute("MaxHP", math.max(2, p:GetAttribute("MaxHP") - 2))
		p:SetAttribute("HP", math.min(p:GetAttribute("HP"), p:GetAttribute("MaxHP")))
	end,
	berserk = function(p) add(p, "GunMult", 0.4) add(p, "RollDelay", 0.5) end, -- (+40%, added up with Hot Rounds' 20%s)
	hungry = function(p) mult(p, "HostDmg", 2, 3) mult(p, "DecayMult", 2) end, -- (bodies hit at most 3x as hard, see brutal)
	double = function(p) add(p, "ExtraShots", 1) end,
	-- (At least 2: a saved landing hand can still hold Triple Barrel for someone without Double Barrel.)
	triple = function(p) p:SetAttribute("ExtraShots", math.max((p:GetAttribute("ExtraShots") or 0) + 1, 2)) end,
	phoenix = function(p) p:SetAttribute("Phoenix", true) end,
	everlasting = function(p) p:SetAttribute("DecayMult", 0) end,
}

-- Whether a card can be dealt to this player right now.
function cards.allowed(player, card)
	if not Shared.cardFitsHeld(card, player:GetAttribute("Cards")) then return false end -- (once, and the barrel chain)
	if card.id == "mend" then return player:GetAttribute("HP") < player:GetAttribute("MaxHP") end
	if card.id == "cracked" then return player:GetAttribute("MaxHP") > 2 end
	if card.id == "phoenix" then return not player:GetAttribute("Phoenix") end
	return true
end

-- Three different cards: each slot rolls a rarity first, then a card of that rarity.
function cards.hand(player, lucky)
	local odds = lucky and Shared.CARD_ODDS_MASTER or Shared.CARD_ODDS
	local hand = {}
	for _ = 1, 3 do
		local roll = math.random() * (odds.common + odds.rare + odds.legendary)
		local rarity = roll < odds.legendary and "legendary" or roll < odds.legendary + odds.rare and "rare" or "common"
		local choices, fallback = {}, {}
		for _, card in ipairs(Shared.CARDS) do
			if not table.find(hand, card.id) and cards.allowed(player, card) then
				table.insert(fallback, card.id)
				if card.rarity == rarity then table.insert(choices, card.id) end
			end
		end
		if #choices == 0 then choices = fallback end
		if #choices > 0 then table.insert(hand, choices[math.random(#choices)]) end
	end
	return hand
end

function cards.take(player, index)
	local hand = cards.hands[player]
	local id = hand and hand.run == G.runId and hand.cards[index]
	if not id then return end
	cards.hands[player] = nil
	cards.effects[id](player)
	stats.custom(player, "CardPick", 1, id, Shared.CARD_BY_ID[id] and Shared.CARD_BY_ID[id].rarity, tower.floor)
	local list = player:GetAttribute("Cards") or ""
	player:SetAttribute("Cards", list == "" and id or list .. "," .. id)
	setWalk(player)
	fx("cardpick", player.UserId, player.DisplayName, id)
	if hand.shrine then FxRemote:FireClient(player, "cardsdone") end -- (a shrine's pick has no room waiting on it)
end
cards.remote.OnServerEvent:Connect(function(player, index)
	if type(index) == "number" then cards.take(player, math.floor(index)) end
end)

-- Deals everyone in the run a hand (lucky = the players who cleared the room without a hit), then opens the
-- room once they've all picked, or after Shared.CARD_TIME (a random card for anyone still choosing).
-- landing: a floor's landing, whose offer is kept with a saved run (see Party).
function cards.deal(room, lucky, landing)
	local group = runners()
	if #group == 0 then -- (a phantom crew's run: no cards)
		setDoors(room, false)
		return
	end
	local myRun = G.runId
	task.wait(1) -- let the "cleared" and Unscathed banners show first
	if myRun ~= G.runId then return end
	for _, p in ipairs(group) do
		local hand = landing and G.party.savedHand(p, tower.floor) or cards.hand(p, lucky[p])
		if landing then G.party.rememberHand(p, tower.floor, hand) end
		cards.hands[p] = { cards = hand, run = G.runId }
		FxRemote:FireClient(p, "cards", cards.hands[p].cards, Shared.CARD_TIME, lucky[p] == true)
	end
	local start = os.clock()
	while myRun == G.runId do
		local waiting = false
		for _, p in ipairs(group) do
			if cards.hands[p] and p.Parent and p:GetAttribute("InRun") then waiting = true end
		end
		if not waiting then break end
		if os.clock() - start > Shared.CARD_TIME + 1 then
			for _, p in ipairs(group) do
				if cards.hands[p] then cards.take(p, math.random(#cards.hands[p].cards)) end
			end
			break
		end
		task.wait(0.1)
	end
	for _, p in ipairs(group) do cards.hands[p] = nil end
	if myRun ~= G.runId then return end
	setDoors(room, false)
	fx("cardsdone")
end

-- Which fight and boss rooms are cleared, for the players' maps (GState Cleared).
function tower.publishCleared()
	local list = {}
	for id, rs in pairs(rooms) do
		local r = Shared.ROOM_BY_ID[id]
		if rs.status == "cleared" and r and (r.kind == "fight" or r.kind == "boss") then table.insert(list, id) end
	end
	table.sort(list)
	gameState:SetAttribute("Cleared", table.concat(list, ","))
end

local function clearRoom(room)
	rooms[room.id].status = "cleared"
	tower.publishCleared()
	fx("clear", room.name)
	-- Funnel steps go by floor: floor N's rooms are (N-1)*10 + 2 and up, its boss +8 and +9.
	local cleared = 0
	for _, r in ipairs(Shared.ROOMS) do
		if r.kind == "fight" and r.floor == room.floor and rooms[r.id].status == "cleared" then cleared += 1 end
	end
	for _, p in ipairs(runners()) do
		onboardingStep(p, 4)
		runStep(p, (room.floor - 1) * 10 + 1 + math.min(cleared, 6), Shared.FLOORS[room.floor].name .. ": cleared " .. cleared .. (cleared == 1 and " room" or " rooms"))
	end
	-- Sealed rooms that open once this one is cleared.
	for _, other in ipairs(Shared.ROOMS) do
		if other.lockedBy == room.id then
			setDoors(other, false)
			task.delay(1.2, function()
				fx("banner", "A sealed door opened...", Color3.fromRGB(120, 255, 170), 2)
			end)
		end
	end
	-- Unscathed for everyone who got through without a hit: luckier cards, and +1 max heart for the first such room on
	-- each floor (Shared.unscathedHeart). The banner is told which, and whether this room deals cards.
	local lucky = {}
	local cardRoom = G.remix ~= nil and G.remix.cardRooms[room.id] ~= nil
	for _, p in ipairs(runners()) do
		if p:GetAttribute("Flawless") and not p:GetAttribute("Down") then
			lucky[p] = true
			local heart, mark = Shared.unscathedHeart(p:GetAttribute("NoHitHeart"), room.floor)
			if heart then
				p:SetAttribute("NoHitHeart", mark)
				p:SetAttribute("MaxHP", p:GetAttribute("MaxHP") + 2)
				p:SetAttribute("HP", p:GetAttribute("HP") + 2)
			end
			FxRemote:FireClient(p, "master", room.name, heart, cardRoom)
		end
		p:SetAttribute("Flawless", nil)
	end
	-- The room's last bullets go with it, so none can down someone just revived (or end a won room's run).
	table.clear(G.enemyBullets)
	table.clear(G.outgoing)
	fx("clearbullets")
	for _, p in ipairs(runners()) do
		if p:GetAttribute("Down") then revive(p) end
	end
	for _, ph in ipairs(phantoms) do
		if ph.down then
			ph.down = false
			ph.hp = math.max(ph.hp, 2)
		end
	end
	if math.random() < 0.4 then
		dropHeart(Vector3.new(room.x, 0, room.z))
	end
	-- Only the floor's card rooms deal a hand; the rest open a moment after the "cleared" banner.
	if G.remix and G.remix.cardRooms[room.id] then
		task.spawn(cards.deal, room, lucky)
	else
		local myRun = G.runId
		task.delay(1, function()
			if myRun ~= G.runId then return end
			setDoors(room, false)
			fx("cardsdone")
		end)
	end
end

-- (For the other parts.)
G.cards, G.clearRoom = cards, clearRoom
return true
