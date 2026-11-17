-- Enter: settings shared by the server (GServer) and each player's screen (GClient): the floor layout,
-- enemies, attacks and numbers to tune.

local Shared = {}

-- Player ---------------------------------------------------------------------
Shared.BULLET_Y = 3 -- every bullet flies at this height above the floor
Shared.PLAYER_RADIUS = 0.9 -- a small hitbox
Shared.START_HP = 6 -- in half-hearts, so 3 hearts
Shared.START_BLANKS = 2 -- wards (called blanks in the code): clear every enemy bullet on screen
Shared.HIT_INVULN = 1 -- seconds you can't be hit again after a hit
Shared.WALK = 18
Shared.ROLL_TIME = 0.34 -- you can't be hit while rolling
Shared.ROLL_SPEED = 44
Shared.ROLL_COOLDOWN = 0.15
Shared.WEAK_AT = 0.4 -- enemies at 40% health or less are weakened and can be possessed
Shared.DAZE_TIME = 2.5 -- a newly weakened enemy is stunned this long
Shared.NEWBIE_DAZE_TIME = 7 -- ...or this long while someone in the game has never possessed anything yet
Shared.POSSESSABLE = { "bonehead", "wick", "brute", "digger", "banshee", "knight", "bulwark", "chorister", "gargoyle", "bellringer", "wisp", "golem", "seer", "cogling", "cuckoo", "soldier", "thistle", "thornback", "mourner", "warden" }
-- The share of its health at or below which an enemy is weak (def.weakAt for one that turns weak sooner; the daily's
-- party twist makes it 0.6 for all). graft: the share from a Graftvine graft on it, if it has one (only counted on an
-- enemy that can be grafted, see Shared.graftable).
function Shared.weakAt(def, party, graft)
	return math.max(def.weakAt or Shared.WEAK_AT, party and 0.6 or 0, graft and not def.boss and not def.mini and graft or 0)
end
-- Where an enemy of this kind has the notch on its health bar (and the mini boss on the HUD's): the share of its
-- health at which it turns weak, Shared.weakAt with the same party and graft, or nil for one that can't be possessed
-- (a boss), which has none.
function Shared.weakNotch(kind, party, graft)
	local def = Shared.ENEMIES[kind]
	if not def or def.boss or not table.find(Shared.POSSESSABLE, kind) then return nil end
	return Shared.weakAt(def, party, graft)
end

-- True if this Bestiary list ("bonehead,wick_golden,...") shows the player has possessed something before. (Not a mini
-- boss's entry: killing one gives it too, as a boss's kill does.)
function Shared.hasPossessed(collected)
	for _, kind in ipairs(Shared.POSSESSABLE) do
		local def = Shared.ENEMIES[kind]
		if not (def and def.mini) and string.find("," .. (collected or "") .. ",", "," .. kind .. "[,_]") then return true end
	end
	return false
end
-- An enemy's name as words say it: bareName drops a name's own "The " (for "the Hedgewarden's attack"); aName puts
-- "a" or "an" before it, or "the" for one that had its own ("You possessed the Hedgewarden!", never "a The ...").
function Shared.bareName(name)
	return (string.gsub(name, "^The ", ""))
end
function Shared.aName(name)
	local bare = Shared.bareName(name)
	if bare ~= name then return "the " .. bare end
	return (string.find(name, "^[AEIOUaeiou]") and "an " or "a ") .. name
end
Shared.POSSESS_RANGE = 9
Shared.EJECT_RADIUS = 12 -- leaving a body clears enemy bullets this close
Shared.ENEMY_BULLET_LIFE = 7
Shared.PLAYER_BULLET_LIFE = 1.4
Shared.ENEMY_BULLET_RADIUS = 0.6
Shared.CONTACT_REACH = 1.2 -- a charging enemy hurts a player whose middle comes within its radius plus this
Shared.EMPTY_FIGHT = 4 -- seconds a fight can go on with nobody up inside its room before it starts over (see checkRooms)

-- Spirit: the meter that pays for possessing (shown as pips; never called souls, which are the money). It fills from
-- the damage your own gun does while you're not in a body, as a share of each enemy's health (Shared.spiritGain).
-- The two dials to turn first: perPip (too stingy: 2 -> 1.5, too generous: 2 -> 2.5), then startPips (stingy: up to
-- 2) or maxPips (generous: down to 2).
Shared.SPIRIT = {
	perPip = 2, -- enemies' worth of your gun's damage for one pip
	maxPips = 3, -- most pips you can bank (anything past a full meter is lost)
	startPips = 1, -- pips at the start of a run
	floorPips = 1, -- arriving on a new floor tops you up to at least this (never lowers it)
	cost = 1, -- pips one possession costs
	bossWorth = 6, -- a whole boss or mini boss counts as this many enemies
	partyFill = 2, -- fill multiplier on the daily's Possession Party days
	freeFirst = 3, -- free possessions for a player who has never possessed anything
	leaveSafe = 0.3, -- seconds of safety after leaving a body on purpose
	near = 0.005, -- a pip this close to full counts as full, to pay with (spiritPay) and on screen (spiritPip)
}
-- Pips gained for taking dealt health off an enemy that started with max, worth enemies (the players in the run when
-- it appeared; bosses SPIRIT.bossWorth times that). Damage past its last health point is the caller's to leave out.
function Shared.spiritGain(dealt, max, worth)
	if type(max) ~= "number" or max <= 0 or type(dealt) ~= "number" then return 0 end
	return math.max(0, dealt / max * (worth or 1) / Shared.SPIRIT.perPip)
end
-- An enemy's worth for spiritGain, set when it appears: the players in the run then (at least 1), times
-- SPIRIT.bossWorth for a boss or the mini boss, times SPIRIT.partyFill on the Possession Party twist.
function Shared.spiritWorth(players, boss, party)
	local worth = math.max(1, tonumber(players) or 1)
	if boss then worth *= Shared.SPIRIT.bossWorth end
	if party then worth *= Shared.SPIRIT.partyFill end
	return worth
end
-- A meter kept between empty and full (anything past full is lost; not a number counts as empty).
function Shared.spiritClamp(pips)
	pips = tonumber(pips) or 0
	if pips ~= pips then return 0 end
	return math.clamp(pips, 0, Shared.SPIRIT.maxPips)
end
-- The meter as the Spirit attribute shows it: rounded to 0.01.
function Shared.spiritShown(pips)
	return math.floor(Shared.spiritClamp(pips) * 100 + 0.5) / 100
end
-- Arriving on a new floor: topped up to at least SPIRIT.floorPips, never lowered.
function Shared.spiritFloor(pips)
	return Shared.spiritClamp(math.max(Shared.spiritClamp(pips), Shared.SPIRIT.floorPips))
end
-- Paying for a possession with pips on the meter and free possessions left (SpiritFree). A kneeling mini boss is
-- free; else a free one is used if there is one; else SPIRIT.cost pips (a meter within SPIRIT.near of that, so one
-- that shows full to 0.01, is enough). Returns whether it's paid, and the pips and free possessions after.
function Shared.spiritPay(pips, free, kneeling)
	pips, free = Shared.spiritClamp(pips), math.max(0, math.floor(tonumber(free) or 0))
	if kneeling then return true, pips, free end
	if free > 0 then return true, pips, free - 1 end
	local cost = Shared.SPIRIT.cost
	if pips < cost - Shared.SPIRIT.near then return false, pips, free end
	return true, math.max(0, pips - cost), free
end
-- How full pip k (from 1) of a meter at pips is drawn, 0 to 1: one within SPIRIT.near of full is full, as spiritPay
-- counts it.
function Shared.spiritPip(pips, k)
	local full = math.clamp(Shared.spiritClamp(pips) - (k - 1), 0, 1)
	return full >= 1 - Shared.SPIRIT.near and 1 or full
end

-- Attacks: your guns, plus the attack you get inside each kind of enemy.
-- angles are degrees either side of where you aim; ring fires evenly all the way round;
-- pierce shots go through enemies, hitting each one once.
-- Guns also have: clip (shots before reloading; none = never reloads) and reload (seconds); kick (how hard the
-- gun jumps back in your hand) and shell (the colour of the casings it throws out, shells of them a shot).
-- life overrides how long the bullets last. Special guns: burst (shots a trigger pull, burstGap apart),
-- home (shots curve toward enemies at this many radians a second), boomerang (seconds out before it comes
-- back), charge (seconds to charge fully; chargedDamage and chargedRadius at full charge).
Shared.ATTACKS = {
	pistol = { name = "Pistol", gun = true, cooldown = 0.2, speed = 75, damage = 2, radius = 0.45, angles = { 0 }, clip = 10, reload = 0.9, kick = 0.5, shell = Color3.fromRGB(230, 185, 90), color = Color3.fromRGB(255, 230, 120), desc = "Quick, steady candle-fire shots. Every run starts with it" },
	repeater = { name = "Ecto Repeater", gun = true, cooldown = 0.11, speed = 85, damage = 2, radius = 0.5, angles = { 0 }, pierce = true, clip = 20, reload = 1.8, kick = 0.3, shell = Color3.fromRGB(120, 255, 170), color = Color3.fromRGB(120, 255, 170), desc = "Fast shots that pierce through enemies" },
	buster = { name = "Bone Buster", gun = true, cooldown = 0.55, speed = 65, damage = 2, radius = 0.45, angles = { -16, -8, 0, 8, 16 }, clip = 4, reload = 1.3, kick = 1.1, shell = Color3.fromRGB(200, 55, 50), shells = 2, breakOpen = true, color = Color3.fromRGB(240, 230, 200), desc = "A five-shot spread that shreds up close" },
	lance = { name = "Grave Lance", gun = true, cooldown = 0.7, speed = 120, damage = 9, radius = 0.6, angles = { 0 }, pierce = true, clip = 3, reload = 1.5, kick = 1.3, shell = Color3.fromRGB(200, 140, 255), color = Color3.fromRGB(200, 140, 255), desc = "Slow, heavy shots that pierce everything" },
	nailer = { name = "Coffin Nailer", gun = true, cooldown = 0.42, burst = 3, burstGap = 0.07, speed = 95, damage = 2, radius = 0.35, angles = { 0 }, clip = 6, reload = 1.0, kick = 0.45, shell = Color3.fromRGB(150, 150, 165), color = Color3.fromRGB(215, 215, 228), desc = "Fires bursts of three fast nails" },
	seeker = { name = "Wisp Seeker", gun = true, cooldown = 0.3, speed = 34, damage = 3, radius = 0.6, angles = { 0 }, home = 5, life = 2.4, clip = 12, reload = 1.2, kick = 0.35, color = Color3.fromRGB(150, 230, 255), desc = "Slow wisps that curve toward enemies" },
	-- Thrown a little to one side (angles), it curls back across your aim on the way out (curl, radians a second),
	-- so the far end of its loop is where you aimed, then homes back to you.
	boomerang = { name = "Bone Boomerang", gun = true, found = true, cooldown = 0.8, speed = 58, damage = 5, radius = 1.1, angles = { -26 }, pierce = true, boomerang = 0.6, curl = 1.5, life = 2.8, kick = 0.8, color = Color3.fromRGB(240, 232, 205), desc = "Flies out in a loop and comes back, hitting enemies both ways" },
	charger = { name = "Soul Charger", gun = true, cooldown = 0.22, speed = 85, damage = 2, radius = 0.4, angles = { 0 }, charge = 1.1, chargedDamage = 16, chargedRadius = 1.1, clip = 6, reload = 1.3, kick = 0.4, color = Color3.fromRGB(120, 255, 220), desc = "Tap for quick shots, or hold to charge a huge piercing blast" },
	-- Three odd ones. spread: each trigger pull goes up to this many degrees off your aim (picked on the shooter's
	-- screen, so everyone sees the same shots); bounce: wall bounces it always has. (Their ids are older than their
	-- names; saves hold the ids, so they stay.)
	-- Heartbeat Revolver (active): reload on the beat of its heart, see Shared.RAD.
	rad = { name = "Heartbeat Revolver", gun = true, cooldown = 0.16, speed = 72, damage = 1.7, radius = 0.4, angles = { 0 }, clip = 10, reload = 1, active = true, kick = 0.5, shell = Color3.fromRGB(150, 30, 45), color = Color3.fromRGB(255, 70, 100), desc = "Press R again on the heartbeat as it reloads: every beat in a row makes it hit harder" },
	-- Two-Faced Revolver: every reload turns its face (trick: its other form), from weeping to wailing and back.
	trick = { name = "Two-Faced Revolver", gun = true, cooldown = 0.17, speed = 70, damage = 2.6, radius = 0.4, angles = { 0 }, spread = 2, bounce = 3, clip = 7, reload = 1.1, trick = "trick_shotgun", kick = 0.6, shell = Color3.fromRGB(170, 200, 235), color = Color3.fromRGB(150, 205, 255), desc = "Every reload turns its face: weeping tears that bounce off walls, or a wailing blast of embers" },
	trick_shotgun = { name = "Two-Faced Revolver", gun = true, form = true, cooldown = 0.7, speed = 60, damage = 2.2, radius = 0.5, angles = { -9, 0, 9 }, spread = 4, life = 0.3, clip = 7, reload = 1.1, kick = 1.1, shell = Color3.fromRGB(200, 70, 40), shells = 3, color = Color3.fromRGB(255, 120, 60) },
	-- Bone Gatling: a crank-handled hose of bone splinters with a huge drum. Too strong to sell; it turns up in chests.
	vulcan = { name = "Bone Gatling", gun = true, found = true, cooldown = 0.06, speed = 82, damage = 1.8, radius = 0.4, angles = { 0 }, spread = 10, clip = 600, reload = 0.8, kick = 0.25, shell = Color3.fromRGB(235, 225, 195), color = Color3.fromRGB(240, 232, 205), desc = "Cranks out a storm of bone splinters and almost never reloads" },
	-- Crypt specials (see the Special guns rules below the attacks).
	-- Crow Caller (crow): each shot is a crow flying out that joins the flock circling you.
	crow = { name = "Crow Caller", gun = true, cooldown = 0.55, speed = 55, damage = 2, radius = 0.6, angles = { 0 }, pierce = true, life = 0.45, crow = true, kick = 0.5, color = Color3.fromRGB(160, 120, 255), desc = "Every shot adds a crow to your flock, and crows dive at whatever you aim at" },
	-- Lich's Lantern (lantern): hold to open it (for a moment), let go to fire. Its shots are the bullets it swallowed.
	lantern = { name = "Lich's Lantern", gun = true, cooldown = 0.3, speed = 70, damage = 2.5, radius = 0.5, angles = { 0 }, lantern = true, kick = 0.6, color = Color3.fromRGB(140, 255, 160), desc = "Hold to open it for two seconds and swallow enemy bullets in front of you; let go to fire them all back" },
	-- Revenant Blades (recall): ghostly blades that fly a little way (recall.stick seconds) and stick where they stop,
	-- or in the wall they hit, cutting enemies that walk over them. Reloading (R, or emptying the clip) calls every
	-- one back at once, flying home through everything in its way at recall.mult times the damage. See
	-- Shared.stickBullet and Shared.recallBullet.
	revenant = { name = "Revenant Blades", gun = true, cooldown = 0.28, speed = 85, damage = 2.2, radius = 0.5, angles = { 0 }, pierce = true, life = 10,
		recall = { stick = 0.42, speed = 95, mult = 1.2 }, clip = 5, reload = 0.9, kick = 0.4, color = Color3.fromRGB(150, 230, 255),
		desc = "Throws ghostly blades that stick where they land. Reload to call them all back, cutting through everything in their way" },
	-- The Hollow Cathedral's guns (floor = 2): only its chests and Armory hold them at first; finding one puts it up
	-- for sale at the Soul Forge. (Special guns rules below.)
	-- Bell Blunderbuss (toll): every toll-th trigger pull also rings out, wiping enemy bullets within tollRadius.
	blunderbell = { name = "Bell Blunderbuss", gun = true, floor = 2, cooldown = 0.6, speed = 58, damage = 2, radius = 0.55, angles = { -18, -9, 0, 9, 18 }, spread = 4, life = 0.6, clip = 5, reload = 1.4, toll = 4, tollRadius = 9, kick = 1.2, shell = Color3.fromRGB(200, 150, 70), shells = 2, color = Color3.fromRGB(245, 195, 95), desc = "A blast of ringing notes. Every 4th shot tolls, wiping out enemy bullets around you" },
	-- Rose Window (split): a glass shard that shatters into its split attack where it hits an enemy.
	rose = { name = "Rose Window", gun = true, floor = 2, cooldown = 0.42, speed = 80, damage = 4, radius = 0.55, angles = { 0 }, split = "rose_shard", clip = 8, reload = 1.2, kick = 0.6, shell = Color3.fromRGB(255, 120, 180), color = Color3.fromRGB(255, 110, 170), desc = "Fires a stained-glass shard that shatters into three more when it hits" },
	rose_shard = { name = "Rose Window", gun = true, form = true, cooldown = 1, speed = 62, damage = 2, radius = 0.4, angles = { -30, 0, 30 }, life = 0.35, color = Color3.fromRGB(120, 200, 255) },
	-- Holy Water Sprayer (puddle): where each drop lands it leaves a burning puddle (Shared.PUDDLE).
	holy = { name = "Holy Water Sprayer", gun = true, floor = 2, cooldown = 0.08, speed = 46, damage = 0.9, radius = 0.5, angles = { 0 }, spread = 7, life = 0.36, pierce = true, puddle = true, clip = 40, reload = 1.6, kick = 0.15, color = Color3.fromRGB(150, 225, 255), desc = "A short stream of holy water that soaks through enemies and leaves puddles that burn them" },
	-- Censer Flail (smoke): a swing all the way round you, and every third a puff of smoke there that swallows enemy
	-- bullets (Shared.SMOKE).
	censer = { name = "Censer Flail", gun = true, floor = 2, cooldown = 0.55, speed = 26, damage = 4, radius = 1.3, ring = 10, life = 0.28, pierce = true, smoke = true, kick = 0.9, color = Color3.fromRGB(215, 200, 170), desc = "Swings a smoking censer all around you. Every third swing puffs smoke that swallows enemy bullets" },
	-- The Starlit Observatory's guns (floor = 3).
	-- Meteor Mortar (lob): a meteor that arcs over cover to where you aim and bursts there (like a Digger's bombs).
	-- (speed is only for the bestiary's range bar: range / flight.)
	mortar = { name = "Meteor Mortar", gun = true, floor = 3, cooldown = 0.75, lob = true, range = 40, flight = 0.7, speed = 57, life = 0.7, damage = 9, blast = 7, radius = 0.8, angles = { 0 }, clip = 4, reload = 1.5, kick = 1.3, shell = Color3.fromRGB(120, 90, 80), color = Color3.fromRGB(255, 140, 70), desc = "Lobs a meteor over cover to where you aim. It bursts, hitting everything close by" },
	-- Starcaller (split): a slow star that bursts into stardust where it hits an enemy; the stardust hunts the rest.
	starcaller = { name = "Starcaller", gun = true, floor = 3, cooldown = 0.5, speed = 48, damage = 6, radius = 0.75, angles = { 0 }, split = "stardust", clip = 6, reload = 1.3, kick = 0.6, shell = Color3.fromRGB(150, 170, 255), color = Color3.fromRGB(255, 235, 140), desc = "Calls a star that bursts into five motes of stardust when it hits, and the stardust hunts other enemies" },
	-- Storm Coil (chain): a bolt that arcs on from the enemy it hits to the nearest enemy it hasn't touched within
	-- chainRange studs (not through walls), chain more times, each hit doing chainFalloff of the last. The first time
	-- its lightning touches an enemy, that enemy is stunned (dazed) for stun seconds; bosses shrug it off.
	storm = { name = "Storm Coil", gun = true, floor = 3, cooldown = 0.45, speed = 140, damage = 4.5, radius = 0.5, angles = { 0 }, life = 0.35, chain = 3, chainRange = 20, chainFalloff = 0.75, stun = 1,
		clip = 8, reload = 1.4, kick = 0.6, color = Color3.fromRGB(140, 220, 255), desc = "A bolt of lightning that arcs through up to three more enemies, stunning each one the first time it's hit" },
	-- The Clockwork Belfry's guns (floor = 4).
	-- Second Hand (echo): each shot leaves its echo hanging where it was fired, and echo seconds later the echo flies
	-- off after it (a hanging shot is a bullet whose start time is still to come: see Shared.bulletPos).
	secondhand = { name = "Second Hand", gun = true, floor = 4, cooldown = 0.24, speed = 95, damage = 2.2, radius = 0.45, angles = { 0 }, echo = 0.5, clip = 12, reload = 1.1, kick = 0.45, shell = Color3.fromRGB(220, 190, 120),
		color = Color3.fromRGB(255, 228, 150), desc = "Every shot leaves its echo hanging in the air, and half a second later the echo fires too" },
	-- Gear Grinder (wallSplit): a slow sawtooth gear that cuts through enemies, and breaks into three smaller gears
	-- where it hits a wall (gear_shard), flying on off the wall and bouncing round the room.
	gear = { name = "Gear Grinder", gun = true, floor = 4, cooldown = 0.65, speed = 48, damage = 6, radius = 1, angles = { 0 }, pierce = true, wallSplit = "gear_shard", life = 3.2, clip = 5, reload = 1.4, kick = 0.9, shell = Color3.fromRGB(150, 120, 80),
		color = Color3.fromRGB(225, 185, 100), desc = "Flings a spinning sawtooth gear that cuts through enemies and breaks into three bouncing gears when it hits a wall" },
	gear_shard = { name = "Gear Grinder", gun = true, form = true, cooldown = 1, speed = 52, damage = 2.5, radius = 0.6, angles = { -35, 0, 35 }, pierce = true, bounce = 2, life = 1.5, color = Color3.fromRGB(225, 185, 100) },
	-- The Dawnlit Garden's guns (floor = 5).
	-- Whirligig (whirl): a seed that flies for its life (or until it hits something), then becomes a whirl there for
	-- whirl.life seconds: every enemy within whirl.radius that can be moved (not a boss, the mini boss, nor one that never
	-- moves or sits as stone) is dragged toward its middle at whirl.pull studs a second, stopping whirl.stop short, and
	-- everything in it takes whirl.damage every whirl.tick seconds. At most whirl.max of yours at once (a new one ends
	-- your oldest). See Shared.whirlStep, and special.addWhirl on the server.
	whirligig = { name = "Whirligig", gun = true, floor = 5, cooldown = 0.9, speed = 40, damage = 2, radius = 0.7, angles = { 0 }, life = 0.6,
		whirl = { radius = 10, pull = 9, stop = 1.5, life = 2.5, tick = 0.5, damage = 1.5, max = 2 }, clip = 3, reload = 1.5, kick = 0.7, shell = Color3.fromRGB(170, 130, 80),
		color = Color3.fromRGB(190, 235, 140), desc = "Plants a whirl that drags enemies together (not bosses)" },
	-- Changeling (swap): the first enemy a shot hits trades places with you (not a boss, the mini boss, nor one that
	-- never moves or sits as stone; a shield that stops the shot stops the swap). You can't be hit for swap.invuln
	-- seconds after, the enemy is dazed for swap.daze, and you swap at most once every swap.cooldown. See
	-- special.swapWith on the server.
	changeling = { name = "Changeling", gun = true, floor = 5, cooldown = 0.55, speed = 90, damage = 5, radius = 0.5, angles = { 0 },
		swap = { cooldown = 1.2, invuln = 0.5, daze = 0.8 }, clip = 4, reload = 1.4, kick = 0.8, shell = Color3.fromRGB(200, 150, 235),
		color = Color3.fromRGB(235, 150, 255), desc = "Hit an enemy to swap places with it (not bosses)" },
	-- Hummingbird (graze): never reloads. Each enemy bullet that comes within graze.radius of you without hitting you
	-- adds a shot, once a bullet (judged on the server, from its own bullet paths), and a shot trickles back every
	-- graze.trickle seconds (graze.rangeTrickle on the Firing Range, where there are no enemy bullets). See
	-- special.updateGraze on the server.
	hummingbird = { name = "Hummingbird", gun = true, floor = 5, cooldown = 0.14, speed = 100, damage = 3.2, radius = 0.4, angles = { 0 },
		graze = { radius = 3.2, trickle = 1.2, rangeTrickle = 0.25 }, clip = 12, kick = 0.3, shell = Color3.fromRGB(120, 200, 140),
		color = Color3.fromRGB(110, 235, 160), desc = "Never reloads. Let enemy bullets brush past you to refill it" },
	-- Graftvine (graft): the first enemy a shot hits is grafted, yours, one at a time (a new graft moves it; never a
	-- boss, the mini boss, nor anything that can't be possessed; a shield that stops the shot, or stone it bounces off,
	-- stops the graft). A grafted enemy turns weak at graft.weakAt of its health instead of Shared.WEAK_AT, for
	-- everyone. Once it's weak you can possess it from graft.reach studs (in the same room), and with graft.leap, leaving
	-- a body on purpose (not one breaking or wearing out) jumps you straight into it. gap: risk 2 of docs/FLOOR5-PLAN.md, so chained leaps can't
	-- keep you in bodies: for gap seconds after you come out of a body you took that way (leaping, or from beyond an
	-- ordinary reach), your graft can only be possessed up close. See special.graftCan on the server.
	graft = { name = "Graftvine", gun = true, floor = 5, cooldown = 0.3, speed = 80, damage = 2.5, radius = 0.45, angles = { 0 },
		graft = { weakAt = 0.7, reach = 30, leap = true, gap = 3 }, clip = 8, reload = 1.2, kick = 0.4, shell = Color3.fromRGB(120, 150, 70),
		color = Color3.fromRGB(150, 230, 120), desc = "Graft an enemy: possess it early, from afar, and leap into it when you leave a body" },
	-- A belfry mantel clock's two hands, flung out as it breaks (see Shared.PROPS): heavy, spinning, piercing.
	clockhand = { name = "Clock hand", gun = true, form = true, cooldown = 1, speed = 50, damage = 6, radius = 0.8, angles = { 0 }, pierce = true, life = 0.9, color = Color3.fromRGB(70, 80, 140) },
	stardust = { name = "Starcaller", gun = true, form = true, cooldown = 1, speed = 40, damage = 2, radius = 0.45, angles = { -70, -35, 0, 35, 70 }, home = 7, life = 0.9, color = Color3.fromRGB(190, 220, 255) },
	bonehead = { name = "Triple shot", cooldown = 0.42, speed = 70, damage = 3, radius = 0.5, angles = { -7, 0, 7 }, color = Color3.fromRGB(240, 235, 210) },
	wick = { name = "Flame ring", cooldown = 0.6, speed = 55, damage = 3, radius = 0.6, ring = 8, color = Color3.fromRGB(255, 150, 60) },
	brute = { name = "Bone shotgun", cooldown = 0.75, speed = 62, damage = 4, radius = 0.6, angles = { -20, -10, 0, 10, 20 }, color = Color3.fromRGB(150, 230, 120) },
	-- lob: thrown in an arc to where you aim (up to range), bursting for damage in a blast radius. Goes over cover.
	digger = { name = "Bone bombs", cooldown = 0.85, lob = true, range = 34, flight = 0.65, damage = 7, blast = 6.5, radius = 0.7, angles = { 0 }, color = Color3.fromRGB(255, 170, 90) },
	-- blink: your roll becomes a short teleport.
	banshee = { name = "Wail + blink", cooldown = 0.5, speed = 42, damage = 3, radius = 0.9, angles = { -9, 9 }, pierce = true, blink = true, color = Color3.fromRGB(170, 220, 255) },
	-- shield: enemy bullets from in front of you are blocked.
	knight = { name = "Spear + shield", cooldown = 0.3, speed = 80, damage = 3, radius = 0.5, angles = { 0 }, shield = true, color = Color3.fromRGB(205, 210, 225) },
	bulwark = { name = "Heavy spear + tower shield", cooldown = 0.45, speed = 80, damage = 5, radius = 0.6, angles = { 0 }, shield = true, color = Color3.fromRGB(230, 200, 120) },
	chorister = { name = "Hymn", cooldown = 0.45, speed = 46, damage = 3, radius = 0.6, angles = { -16, 0, 16 }, color = Color3.fromRGB(205, 225, 255) },
	gargoyle = { name = "Stone shards", cooldown = 0.35, speed = 72, damage = 3, radius = 0.5, angles = { -8, 8 }, color = Color3.fromRGB(170, 170, 180) },
	bellringer = { name = "Toll", cooldown = 0.85, speed = 34, damage = 3, radius = 0.65, ring = 12, pierce = true, color = Color3.fromRGB(235, 185, 90) },
	wisp = { name = "Twinkle", cooldown = 0.32, speed = 72, damage = 2, radius = 0.45, angles = { -10, 0, 10 }, color = Color3.fromRGB(255, 240, 170) },
	golem = { name = "Planet shot", cooldown = 0.7, speed = 40, damage = 6, radius = 1.1, angles = { 0 }, pierce = true, color = Color3.fromRGB(230, 170, 90) },
	seer = { name = "Void beam", cooldown = 0.55, speed = 115, damage = 5, radius = 0.55, angles = { 0 }, pierce = true, color = Color3.fromRGB(190, 110, 255) },
	cogling = { name = "Gear spin", cooldown = 0.5, speed = 60, damage = 2.5, radius = 0.5, ring = 6, color = Color3.fromRGB(225, 185, 100) },
	-- hang: the shots wait this long where they were fired, then fly (time stops for a moment).
	cuckoo = { name = "Frozen call", cooldown = 0.45, speed = 85, damage = 3, radius = 0.5, angles = { -12, 0, 12 }, hang = 0.3, color = Color3.fromRGB(255, 225, 160) },
	soldier = { name = "Clockwork rifle", cooldown = 0.5, burst = 3, burstGap = 0.08, speed = 92, damage = 2.5, radius = 0.45, angles = { 0 }, color = Color3.fromRGB(235, 90, 80) },
	-- The Dawnlit Garden's bodies. Thistle: a ring of seeds that hangs a moment, and the roll becomes a blink.
	thistle = { name = "Seed puff", cooldown = 0.5, speed = 55, damage = 2.5, radius = 0.5, ring = 8, hang = 0.2, blink = true, color = Color3.fromRGB(245, 245, 230) },
	-- Thornback: a tough body with a front shield. Mourner: tears lobbed over cover (the Bomb Digger's, a little weaker).
	thornback = { name = "Bramble shot", cooldown = 0.55, speed = 72, damage = 3.5, radius = 0.55, angles = { -12, 0, 12 }, shield = true, color = Color3.fromRGB(150, 175, 95) },
	mourner = { name = "Tears", cooldown = 0.85, lob = true, range = 32, flight = 0.7, damage = 6, blast = 5.5, radius = 0.7, angles = { 0 }, color = Color3.fromRGB(175, 220, 255) },
	-- The Hedgewarden: a short-reaching fan from its great shears, behind a front shield.
	warden = { name = "Great shears", cooldown = 0.6, speed = 68, damage = 3, radius = 0.55, angles = { -24, -16, -8, 0, 8, 16, 24 }, life = 0.5, shield = true, color = Color3.fromRGB(190, 200, 170) },
}

-- The split attacks (a Rose Window's shards, a Starcaller's stardust, a Gear Grinder's broken gears): shots that come
-- from a hit, not a trigger pull.
Shared.SPLIT_FORMS = {}
for _, a in pairs(Shared.ATTACKS) do
	if a.split then Shared.SPLIT_FORMS[a.split] = true end
	if a.wallSplit then Shared.SPLIT_FORMS[a.wallSplit] = true end
end

-- The Heartbeat Revolver's active reload: while it reloads, press reload again while the bar is inside the beat
-- (mark, as a share of the bar). Each beat hit in a row multiplies its damage (damage[level + 1], staying at the
-- last past the list), makes the next reload quicker (reload) and its shots 10% bigger a level (up to 8). A miss, or
-- letting a reload finish by itself, starts the count over, and so does a reload after max beats in a row.
-- (A perfect streak tops out at x2.5, about 17 damage a second: best in its shop row for the skill, not x8 of it.)
Shared.RAD = {
	damage = { 1, 1.2, 1.4, 1.6, 1.8, 2, 2.2, 2.4, 2.5 },
	-- (The beat is 40% of the bar, and quicker reloads stop at 0.6 s, so even a long streak leaves a quarter second to hit it.)
	reload = { 1, 0.9, 0.8, 0.75, 0.7, 0.65, 0.6 },
	mark = { 0.35, 0.75 },
	max = 10,
	words = { "BEAT", "PULSE", "ALIVE!" },
	miss = "FLATLINE",
	-- Its shots lay a heart monitor's trace behind them, one beat after another: a weak flutter with no streak, the
	-- pulse stronger (these images, made in Blender: art/blender/fx_ecg.py), longer and brighter with each beat in a row.
	ecg = { 81875687851394, 99390523447793, 102407475238264, 126340637981496, 78397358768560 },
}
function Shared.radDamage(level)
	local list = Shared.RAD.damage
	return list[math.min(level + 1, #list)]
end
-- What one shot of an attack does, for this player right now (charge: how far a Soul Charger's was charged, 0 to 1).
-- Hot Rounds (the card or the chest's) and Berserker add to GunMult, a share of whichever gun you hold, and Cracked
-- Skull multiplies it all. (PistolDmg over the pistol's damage is a flat bonus only a run saved under the old
-- Berserker, +2 a card, still carries.) The server's shots and the Firing Range's both use this, so a dummy takes
-- what an enemy would.
function Shared.shotDamage(attack, player, charge)
	local base = Shared.ATTACKS.pistol.damage
	local damage = attack.gun and attack.damage + (player:GetAttribute("PistolDmg") or base) - base or attack.damage
	damage *= player:GetAttribute("DmgMult") or 1
	if attack.gun then damage *= player:GetAttribute("GunMult") or 1 end
	if attack.active then damage *= Shared.radDamage(player:GetAttribute("RadLevel") or 0) end -- Heartbeat Revolver beats in a row
	if not attack.gun then damage *= player:GetAttribute("HostDmg") or 1 end -- Brutal / Hungry Hosts cards
	if attack.charge and charge and charge >= 0.25 then damage *= 1 + (attack.chargedDamage / attack.damage - 1) * charge end
	return damage
end

-- Special guns -----------------------------------------------------------------------------------
-- Crow Caller: each shot adds a crow; up to max crows circle you (orbit studs out) for life seconds each, and a shot
-- that misses everything sends one more up from where it landed (it joins after rise seconds). A crow dives (out
-- seconds there) at the enemy nearest where you aim, within reach of you, and is spent; dives are at least `every`
-- seconds apart.
Shared.CROWS = { max = 6, life = 12, every = 0.25, orbit = 3.4, damage = 4, reach = 40, out = 0.22, rise = 0.5 }
-- Lich's Lantern: while open, it swallows enemy bullets within radius of a point ahead studs in front of you
-- (up to max), and you walk at walk x speed. Let go and they all fly back in a fan, fan degrees apart. It stays
-- open at most open seconds (then fires by itself), and after closing needs cooldown seconds before it opens again.
Shared.LANTERN = { radius = 4.6, ahead = 2.4, max = 30, fan = 4, maxFan = 70, walk = 0.6, open = 2, cooldown = 4 }
function Shared.lanternAngles(n)
	if n <= 1 then return { 0 } end
	local spread = math.min(Shared.LANTERN.maxFan, Shared.LANTERN.fan * (n - 1))
	local list = {}
	for k = 0, n - 1 do
		table.insert(list, -spread / 2 + spread * k / (n - 1))
	end
	return list
end
-- Co-op: when two players' bullets meet, they pop in a soul burst that hurts enemies within radius (both
-- bullets' damage, times mult) and wipes out enemy bullets there. The same two players can't burst again for
-- cooldown seconds (or two teammates shooting at each other made a bullet-proof zone).
Shared.CLASH = { radius = 7, mult = 1, cooldown = 1.5 }
-- Holy Water Sprayer puddles: each lasts life seconds and burns enemies within radius for damage every tick
-- seconds (at most max at once a player). Censer Flail smoke: every few swings (every), swallows enemy bullets
-- within radius for life seconds. (A puff a swing for longer than the gap between swings was a bullet-proof bubble.)
Shared.PUDDLE = { radius = 3.4, life = 3, tick = 0.4, damage = 1.4, max = 10 }
Shared.SMOKE = { radius = 4.5, life = 0.8, every = 3 }
-- Whirligig: where a whirl (w: the gun's whirl table) drags something at pos over dt seconds, before it's kept in its
-- room: toward the middle, never past w.stop short of it, and nothing once it's w.radius or more away.
function Shared.whirlStep(pos, center, w, dt)
	local to = Vector3.new(center.X - pos.X, 0, center.Z - pos.Z)
	local d = to.Magnitude
	if d >= w.radius or d <= w.stop then return pos end
	return pos + to.Unit * math.min(w.pull * dt, d - w.stop)
end
-- Whether something r studs across (its radius) can stand at pos in room: inside the room with a stud to spare, clear
-- of its pillars and of its props still standing. (A Changeling swap goes nowhere that isn't.)
function Shared.spotClear(room, pos, r)
	if math.abs(pos.X - room.x) > room.w / 2 - r - 1 or math.abs(pos.Z - room.z) > room.d / 2 - r - 1 then return false end
	for _, p in ipairs(room.pillars or {}) do
		local reach = (p[3] or 4) / 2 + r - 0.01
		if math.abs(pos.X - room.x - p[1]) < reach and math.abs(pos.Z - room.z - p[2]) < reach then return false end
	end
	for _, q in ipairs(room.props or {}) do
		if not q.dead and math.abs(pos.X - q.x) < q.hx + r - 0.01 and math.abs(pos.Z - q.z) < q.hz + r - 0.01 then return false end
	end
	return true
end
-- Changeling: whether a swap is a real trade of places, all or nothing. from: where the player stands; mine: where the
-- enemy would go (from, pushed out of walls, pillars and props for its radius r); yours: where the player would go (the
-- enemy's spot). The enemy must land about where the player was (pushed no more than r + 1), and the two must not end
-- up on top of each other (at least r + playerR apart).
function Shared.swapFits(from, mine, yours, r, playerR)
	local function gap(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2) end
	return gap(mine, from) <= r + 1 and gap(mine, yours) >= r + playerR
end
-- Hummingbird: what a screen's clip should read when the server says it holds `count` after `heard` shots from that
-- screen, which has sent `sent` (the shots still on their way will each take one).
function Shared.ammoFollow(count, heard, sent, clip)
	return math.clamp(count - math.max(0, sent - heard), 0, clip)
end

-- The gun a player is firing right now and its attack id: the Two-Faced Revolver's wailing face while TrickForm is set.
-- (Bodies' attacks are separate; clips always go by the Gun attribute.)
function Shared.gunAttack(player)
	local id = player:GetAttribute("Gun") or "pistol"
	local attack = Shared.ATTACKS[id]
	if not attack then return Shared.ATTACKS.pistol, "pistol" end
	if attack.trick and player:GetAttribute("TrickForm") then return Shared.ATTACKS[attack.trick], attack.trick end
	return attack, id
end

-- The gun belt: the guns a player carries through a run (their Belt attribute, ids joined by commas; Gun is the
-- one in hand). A Gun Rack in each floor's first room holds up to RACK_SLOTS more.
Shared.BELT_SLOTS = 4
Shared.RACK_SLOTS = 6
-- A list of gun ids from "a,b,c" (unknown ids are left out).
function Shared.gunsIn(csv)
	local list = {}
	for id in string.gmatch(csv or "", "[^,]+") do
		if Shared.ATTACKS[id] and Shared.ATTACKS[id].gun then table.insert(list, id) end
	end
	return list
end
function Shared.beltOf(player)
	local list = Shared.gunsIn(player:GetAttribute("Belt"))
	if #list == 0 then list = { player:GetAttribute("Gun") or "pistol" } end
	return list
end

function Shared.attackAngles(attack)
	if attack.ring then
		local list = {}
		for i = 0, attack.ring - 1 do
			table.insert(list, i * 360 / attack.ring)
		end
		return list
	end
	return attack.angles
end

-- Enemies. bodyHP and decay are for when you possess one: the body wears out over time and from hits.
Shared.ENEMIES = {
	bonehead = { name = "Bonehead", hp = 10, radius = 1.6, speed = 8, bodyHP = 7, decay = 0.3, walk = 18, attack = "bonehead", color = Color3.fromRGB(235, 230, 205) },
	wick = { name = "Wick", hp = 9, radius = 1.5, speed = 4, bodyHP = 6, decay = 0.3, walk = 16, attack = "wick", color = Color3.fromRGB(255, 150, 60) },
	brute = { name = "Grave Brute", hp = 24, radius = 2.4, speed = 9, bodyHP = 10, decay = 0.35, walk = 19, attack = "brute", color = Color3.fromRGB(130, 170, 110) },
	-- Lobs bone-bombs that land and burst into rings of bullets (a warning circle shows where).
	digger = { name = "Bomb Digger", hp = 14, radius = 1.7, speed = 6, bodyHP = 7, decay = 0.32, walk = 17, attack = "digger", color = Color3.fromRGB(170, 120, 75) },
	-- Blinks around the room and fires slow orbs that curve.
	banshee = { name = "Banshee", hp = 11, radius = 1.5, speed = 7, bodyHP = 6, decay = 0.3, walk = 20, attack = "banshee", color = Color3.fromRGB(170, 220, 255) },
	-- Its shield soaks up shots from the front (shield = the share of damage that still gets through), so it's
	-- best to get around it. It turns slowly.
	knight = { name = "Shield Knight", hp = 18, radius = 1.9, speed = 6, bodyHP = 9, decay = 0.3, walk = 16, attack = "knight", shield = 0.35, color = Color3.fromRGB(170, 175, 190) },
	-- The cathedral's guard (floor = 2: where it first turns up): bigger, with a tower shield that blocks
	-- completely (shield = 0).
	bulwark = { floor = 2, name = "Bulwark Knight", hp = 26, radius = 2.2, speed = 5, bodyHP = 12, decay = 0.3, walk = 15, attack = "bulwark", shield = 0, color = Color3.fromRGB(200, 180, 120) },
	keeper = { name = "The Crypt Keeper", hp = 240, radius = 4.2, speed = 5, boss = true, color = Color3.fromRGB(120, 255, 150) },
	-- The Hollow Cathedral's enemies.
	-- Sings fans of notes whose outer ones weave across each other.
	chorister = { floor = 2, name = "Chorister", hp = 12, radius = 1.6, speed = 6, bodyHP = 7, decay = 0.3, walk = 19, attack = "chorister", color = Color3.fromRGB(200, 220, 255) },
	-- Dives at you, sprays stone shards, then turns to stone for a moment (shots bounce off).
	gargoyle = { floor = 2, name = "Gargoyle", hp = 16, radius = 1.8, speed = 9, bodyHP = 9, decay = 0.3, walk = 20, attack = "gargoyle", color = Color3.fromRGB(150, 150, 165) },
	-- Rings its handbell: a ring of slow bullets with a gap to slip through.
	bellringer = { floor = 2, name = "Bellringer", hp = 20, radius = 1.9, speed = 5, bodyHP = 10, decay = 0.3, walk = 16, attack = "bellringer", color = Color3.fromRGB(205, 160, 80) },
	-- The cathedral's boss: swings, tolls, slams down and wakes the gargoyles.
	bell = { floor = 2, name = "The Great Bell", hp = 300, radius = 4.6, speed = 6, boss = true, color = Color3.fromRGB(235, 185, 85) },
	-- The Starlit Observatory's enemies.
	-- Darts about in quick hops, then twinkles: a spinning cross of stars, and one straight at you.
	wisp = { floor = 3, name = "Star Wisp", hp = 9, radius = 1.3, speed = 10, bodyHP = 6, decay = 0.3, walk = 22, attack = "wisp", color = Color3.fromRGB(255, 235, 150) },
	-- A walking brass orrery: flings its planets in looping arcs, and now and then a whole spinning system.
	golem = { floor = 3, name = "Orrery Golem", hp = 28, radius = 2.3, speed = 4.5, bodyHP = 12, decay = 0.3, walk = 15, attack = "golem", color = Color3.fromRGB(205, 160, 80) },
	-- Keeps its distance and stares: a line shows where it's looking, then a beam of void-light fires down it.
	seer = { floor = 3, name = "Void Seer", hp = 15, radius = 1.7, speed = 6, bodyHP = 8, decay = 0.3, walk = 18, attack = "seer", color = Color3.fromRGB(150, 90, 230) },
	-- The observatory's boss: a dark moon in a burning corona. Rains stars, spins its corona, throws crescents.
	eclipse = { floor = 3, name = "The Eclipse", hp = 340, radius = 5, speed = 5, boss = true, color = Color3.fromRGB(255, 190, 90) },
	-- The Clockwork Belfry's enemies.
	-- A little brass gear on legs: scurries about fast and spins out a turning cog of bullets.
	cogling = { floor = 4, name = "Cogling", hp = 10, radius = 1.3, speed = 11, bodyHP = 6, decay = 0.3, walk = 22, attack = "cogling", color = Color3.fromRGB(205, 160, 80) },
	-- A clockwork cuckoo: keeps its distance, then stops time: a fan of bullets hangs frozen in the air, then all fly.
	cuckoo = { floor = 4, name = "Cuckoo", hp = 13, radius = 1.5, speed = 6, bodyHP = 7, decay = 0.3, walk = 19, attack = "cuckoo", color = Color3.fromRGB(150, 100, 70) },
	-- A toy soldier with a key in its back: marches at you firing bursts until its spring runs down, then stands
	-- still (taking extra damage) while it winds back up.
	soldier = { floor = 4, name = "Windup Soldier", hp = 22, radius = 1.8, speed = 7, bodyHP = 10, decay = 0.3, walk = 17, attack = "soldier", color = Color3.fromRGB(190, 60, 60) },
	-- The belfry's boss: a towering clockwork figure with a clock for a face.
	automaton = { floor = 4, name = "The Grand Automaton", hp = 380, radius = 5.5, speed = 4.5, boss = true, color = Color3.fromRGB(230, 180, 90) },
	-- The Dawnlit Garden's enemies.
	-- A white dandelion clock on spindly stalk legs: darts to a spot near you, trembles, then puffs a ring of seeds
	-- that hang frozen a moment and drift outward. Each puff turns the ring, so the gaps move.
	-- (So little health that a shotgun blast or a gatling went straight past its weak moment: it turns weak sooner,
	-- weakAt, and for grace seconds after that no hit can finish it. See damageEnemy.)
	thistle = { floor = 5, name = "Thistle", hp = 11, radius = 1.3, speed = 10, bodyHP = 6, decay = 0.3, walk = 21, attack = "thistle", weakAt = 0.6, grace = 0.5, color = Color3.fromRGB(245, 245, 230) },
	-- A boar-sized ball of bramble: walks at you, charges (as a Grave Brute does) dropping pairs of thorns that hang
	-- a moment and then fly out sideways, and ends the charge with three shots at you.
	thornback = { floor = 5, name = "Thornback", hp = 26, radius = 2.2, speed = 6, bodyHP = 11, decay = 0.3, walk = 16, attack = "thornback", color = Color3.fromRGB(110, 95, 60) },
	-- A veiled stone garden statue: keeps its distance (as a Bomb Digger does), kneels and lobs three tears that
	-- burst into rings, and every third time turns to stone a moment (shots bounce off, as off a Gargoyle).
	mourner = { floor = 5, name = "Mourner", hp = 16, radius = 1.7, speed = 5, bodyHP = 8, decay = 0.3, walk = 17, attack = "mourner", color = Color3.fromRGB(200, 205, 215) },
	-- The garden's mini boss (mini: the one enemy of the Hedge Court, never golden, with the boss bar, but not the
	-- floor's boss: beating it clears its room like any fight). A hulking knight of clipped hedge whose shield guards
	-- its front; it lunges, and is open all round while stuck after one. See Shared.HEDGEWARDEN and Server/Enemies.
	-- (hp and shield tuned 2026-11-10 from 160 and 0.2, so a careful solo Pistol kill takes 60 to 90 s and one that
	-- only ever hits its front under 3 minutes: see the test "the Hedgewarden's fight takes...".)
	warden = { floor = 5, name = "The Hedgewarden", mini = true, hp = 130, radius = 3.2, speed = 8, bodyHP = 18, decay = 0.3, walk = 15, attack = "warden", shield = 0.25, color = Color3.fromRGB(80, 130, 70) },
	-- The garden's boss, the top of the spire: a vast white tree that never moves. Cycles curtains of bullets (roots
	-- breaking along lines, petals that hang then ride the wind, seed pods), adds a petal spiral below half health,
	-- and at a third its heart opens: it takes more damage, and fires a root in every rest. See Server/Enemies.
	heartwood = { floor = 5, name = "The Heartwood", hp = 420, radius = 7, speed = 0, boss = true, color = Color3.fromRGB(200, 120, 255) },
}

-- Whether a shot going (dx, dz) hits the front of a shield facing (fx, fz, a unit vector): within about 70 degrees
-- either side of head on. (The server's hit loop and every screen judge it this one way.)
function Shared.hitsShield(dx, dz, fx, fz)
	local len = math.sqrt(dx * dx + dz * dz)
	return len > 0 and (dx * fx + dz * fz) / len < -0.35
end
-- What kind of blocked hit an enemy (def) took, for the "block" effect every screen shows: "stone" off a Gargoyle or
-- Mourner sitting as stone, "full" off a shield that lets nothing through (shield = 0: the Bulwark Knight's),
-- "reduced" off one that lets part through (the Shield Knight's, the Hedgewarden's).
function Shared.blockKind(def, stone)
	if stone then return "stone" end
	return (def.shield or 0) > 0 and "reduced" or "full"
end

-- A limit on how often something may happen: about rate times a second, and up to burst at once (hit sounds, see
-- GClient's hitSound, so four fast guns on one enemy don't stack into noise). limiterTake: whether one may happen
-- now, counting it if so.
function Shared.newLimiter(rate, burst)
	return { rate = rate, burst = burst, left = burst, at = nil :: any }
end
function Shared.limiterTake(lim, now)
	lim.left = lim.at and math.min(lim.burst, lim.left + math.max(0, now - lim.at) * lim.rate) or lim.burst
	lim.at = now
	if lim.left < 1 then return false end
	lim.left -= 1
	return true
end

-- Rolls, as the server judges them (each screen rolls by itself and tells the server, so a cheat could tell it of
-- rolls never made). A real roll goes ROLL_SPEED * ROLL_TIME (about 15 studs) in ROLL_TIME. The server sees it as a
-- roll ("ok") once the character, elapsed seconds after the roll arrived, has gone ROLL_PROOF studs further from where
-- it stood then than ROLL_WALK_SHARE of its walking speed (walk, counted as no more than ROLL_WALK_CAP times the
-- base WALK, as Quick Feet stack without limit) would take it. Or, after ROLL_WALL_AFTER, if a wall or another
-- player is right beside it (rolled into one). Nothing by ROLL_JUDGE: "fake". Until then "wait". (A standing roll
-- passes even with the server seeing its position about 0.28 s later than the roll's message at walking speed, and
-- 0.26 s at the cap or above. The price: walking faster than about 10.7 studs a second passes too, so only a fake
-- roll made standing still, or nearly, is caught.)
Shared.ROLL_PROOF = 3
Shared.ROLL_WALK_SHARE = 0.3
Shared.ROLL_WALK_CAP = 1.35
Shared.ROLL_WALL_AFTER = 0.1
Shared.ROLL_JUDGE = 0.4
function Shared.rollVerdict(moved, elapsed, walk, wallNear)
	walk = math.min(walk, Shared.WALK * Shared.ROLL_WALK_CAP)
	if moved >= Shared.ROLL_PROOF + Shared.ROLL_WALK_SHARE * walk * elapsed then return "ok" end
	if wallNear and elapsed >= Shared.ROLL_WALL_AFTER then return "ok" end
	return elapsed >= Shared.ROLL_JUDGE and "fake" or "wait"
end
-- A count that forgets one every `every` seconds (fake rolls, see Guns' Roll remote), `since` seconds after it
-- was last added to. A player with ROLL_DOUBT or more fake rolls on it is safe only once a roll is seen to move.
Shared.ROLL_FORGIVE = 20
Shared.ROLL_DOUBT = 1.5
function Shared.decayCount(count, since, every)
	return math.max(0, (count or 0) - math.max(0, since) / every)
end
-- The server's backup hit check (see GServer): a bullet through a player counts as unreported if its path came
-- within BACKUP_REACH of them both where the server sees them and where their own screen may already have them
-- (BACKUP_LEAD seconds on at the speed they're going, as the server sees players a moment late). Below the real hit
-- radius, so a bullet dodged on screen by a hair is never counted against a player moving at that lag or less.
Shared.BACKUP_REACH = 1.2
Shared.BACKUP_LEAD = 0.08
-- The speed that look-ahead uses (vx, vz: the character's, as their own screen sends it): its direction, but no
-- faster than BACKUP_SPEED_SLACK times the walking speed the server set (walk), so a faked speed can't move the
-- point further than a real walk could. None without a walking speed.
Shared.BACKUP_SPEED_SLACK = 1.1
function Shared.leadVelocity(vx, vz, walk)
	local speed = math.sqrt(vx * vx + vz * vz)
	local most = (walk or 0) * Shared.BACKUP_SPEED_SLACK
	if not (most > 0 and speed > 0 and speed < math.huge) then return 0, 0 end -- (and nothing for a speed that's not a number)
	if speed <= most then return vx, vz end
	return vx / speed * most, vz / speed * most
end
-- A hit reported while it can't count (rolling, just hit) leaves that bullet out of the backup check for them till
-- NEAR_HOLDS seconds after they can be hit again (their screen dropped it): not for good, or spamming hits while
-- safe would make every bullet near them harmless.
Shared.NEAR_HOLDS = 0.5

-- The Heartwood's fight (docs/FLOOR5-PLAN.md, part 4), its numbers in one place. Times are seconds, speeds studs a
-- second, angles degrees. It cycles rootbreak, petalfall and seedfall, with bloom added below rage (a share of its
-- health), resting between patterns. Below heart its heart is open: it takes heartDamage times the damage and fires
-- one root at you in every rest.
-- rootbreak: roots at your angle and spread either side (rageRoots, rageSpread below rage), gap apart; each warns
--   with a line for warn, then from `from` to `to` studs out along it (or short of a wall), every `every` studs, two
--   bullets fly out at right angles to it.
-- petalfall: casts, gap apart, of petals at random within `within` studs of you (never within clear of a player);
--   each hangs where it is, then every petal in a cast rides the same wind, which turns 90 degrees a cast.
-- seedfall: pods lobbed gap apart (rageGap below rage), the first on you and the rest near to far studs off; each
--   bursts into the usual ring of eight.
-- bloom: every `every` seconds, arms bullets evenly round, the curl flipping sign each volley and the spin turning.
-- summons: at each share of health, a banner and the enemies it wakes (spread across the room's north side).
Shared.HEARTWOOD = {
	rest = 1.2, rage = 0.5, heart = 0.33, heartDamage = 1.25,
	rootbreak = { length = 2.6, roots = 3, spread = 30, rageRoots = 5, rageSpread = 22, gap = 0.25, warn = 0.9, from = 8, to = 60, every = 4, speed = 12, rageSpeed = 14 },
	petalfall = { length = 2.4, casts = 3, gap = 0.6, petals = 14, within = 20, clear = 3, hang = 0.9, speed = 11, curl = 0.3 },
	seedfall = { length = 2.4, pods = 6, gap = 0.4, rageGap = 0.3, near = 5, far = 14, flight = 1.1 },
	bloom = { length = 3.2, every = 0.12, arms = 5, speed = 17, curl = 0.5, turn = 9 },
	summons = {
		{ at = 0.66, banner = "The Heartwood wakes its garden!", kinds = { "thistle", "mourner", "thistle" } },
		{ at = 0.33, banner = "The heart opens! Hit it now!", kinds = { "thistle", "thornback", "thistle" } },
	},
}
-- How far out along a root its bullets start, for a root that can reach `reach` studs before a wall.
function Shared.rootSpots(reach)
	local r = Shared.HEARTWOOD.rootbreak
	local list = {}
	for d = r.from, math.min(r.to, reach), r.every do
		table.insert(list, d)
	end
	return list
end
-- The angles of a rootbreak's roots, aimed at `aim` (below rage there are more, closer together).
function Shared.rootAngles(aim, rage)
	local r = Shared.HEARTWOOD.rootbreak
	local n, spread = rage and r.rageRoots or r.roots, rage and r.rageSpread or r.spread
	local list = {}
	for i = 0, n - 1 do
		table.insert(list, aim + (i - (n - 1) / 2) * spread)
	end
	return list
end

-- The Hedgewarden's duel (docs/FLOOR5-PLAN.md, part 4), its numbers in one place. Times are seconds, speeds studs a
-- second, angles degrees. It walks at you for `walk` (turning at most `turn` radians a second, so you can get round
-- its guard), then does the next pattern of `order`, and walks again. Below rage (a share of its health) it walks at
-- rageSpeed and each lunge is rageLunges in a row. Once it has knelt (weak) and got up, it moves, turns and fires
-- `risen` times as fast; the lunge's warning and the time it's stuck stay the same, as they're the player's.
-- It only lunges at you down a clear line: with a hedge or a prop between, it walks round it first (for at most `hunt`
-- seconds of not seeing you, then it does its next pattern that isn't a lunge instead).
-- lunge: a warning line (`length` long, as wide as what it hurts, Shared.lungeWarnWidth) shows for warn; then it
--   dashes down it for `time` at `speed`, hurting whoever it touches, and its shears snap: `snap` bullets `snapGap`
--   apart, aimed at you, that hang for snapHang (so they're seen) and then fly at snapSpeed. Then it's stuck for
--   `stuck`, shears in the ground, its guard down (open from every side). In a row of lunges it pauses `between`
--   before the next warning instead, and is stuck after the last. Anything in its way (a wall, a hedge, a prop) ends
--   that lunge where it is; the row carries on unless it can't see you any more.
-- clip: it plants its feet for `warn` (the windup), then one full turn on the spot in `time`, its guard turning with
--   it; every `every`, a bullet from each blade tip (`tip` studs out, on opposite sides) at `speed`: a two-armed spiral.
-- hedgerow: `rows` rows of thorns across the whole room, `apart` studs apart, on its side of you; a thorn every
--   `every` studs but for one `gap`-stud gap a row (never within `clear` of where you stand). They hang for hang (the
--   rows `stagger` apart), then roll across the room at you at `speed`.
Shared.HEDGEWARDEN = {
	order = { "lunge", "lunge", "clip", "lunge", "hedgerow" },
	walk = 1.1, turn = 1.6, rage = 0.66, rageSpeed = 10, rageLunges = 3, risen = 1.25, hunt = 2.5,
	lunge = { warn = 0.7, length = 30, time = 0.45, speed = 42, snap = 7, snapGap = 12, snapSpeed = 22, snapHang = 0.35, stuck = 1.4, between = 0.35 },
	clip = { warn = 0.4, time = 1.6, every = 0.07, speed = 18, tip = 4.5 },
	hedgerow = { rows = 3, apart = 8, every = 4, gap = 9, clear = 10, hang = 0.8, stagger = 0.6, speed = 10 },
}
-- How wide a lunge's warning line is drawn, for an enemy `radius` across: all of what its touch hurts (a player whose
-- middle comes within radius + Shared.CONTACT_REACH of its middle, either side), so a player whose body is clear of the
-- line is never hit.
function Shared.lungeWarnWidth(radius)
	return 2 * (radius + Shared.CONTACT_REACH)
end
-- Where a hedgerow's rows lie along the way they roll (sign: +1 or -1, toward you), between lo and hi: the first at
-- `at` (where the Hedgewarden is), the rest behind it, all moved up together if that would put any past the wall.
function Shared.hedgerowRows(at, sign, lo, hi)
	local R = Shared.HEDGEWARDEN.hedgerow
	local reach = (R.rows - 1) * R.apart
	at = sign > 0 and math.clamp(at, lo + reach, hi) or math.clamp(at, lo, hi - reach)
	local list = {}
	for k = 0, R.rows - 1 do
		table.insert(list, at - sign * k * R.apart)
	end
	return list
end
-- Where a row's thorns lie across the room (from lo to hi), leaving the gap round gapAt.
function Shared.hedgerowSpots(lo, hi, gapAt)
	local R = Shared.HEDGEWARDEN.hedgerow
	local list = {}
	for c = lo, hi, R.every do
		if math.abs(c - gapAt) >= R.gap / 2 then table.insert(list, c) end
	end
	return list
end

-- How many of an enemy a wave spawns: n of it, times the tier's count, plus a random share of one (roll, 0 to 1).
-- A mini boss is always exactly one, on every tier.
function Shared.spawnCount(def, n, count, roll)
	if def.mini then return 1 end
	return math.floor(n * count + roll)
end
-- Whether an enemy can turn up golden: never a boss or a mini boss.
function Shared.canBeGolden(def)
	return not def.boss and not def.mini
end

-- The floor --------------------------------------------------------------------
-- North is -Z. Room sizes are inside the walls. doors lists the sides with a doorway.
-- pillars are { x, z, size } from the room's centre; waves list how many of each enemy.
Shared.WALL_HEIGHT = 8
Shared.DOOR_WIDTH = 12
Shared.ROOMS = {
	{ id = "start", name = "Entrance", x = 0, z = 0, w = 40, d = 40, kind = "start", doors = { "N" } },
	-- A safe room showing off every enemy.
	{ id = "hall", name = "Bone Hall", x = 0, z = -90, w = 60, d = 52, kind = "fight", doors = { "S", "E", "W" },
		pillars = { { -14, -8 }, { 14, 8 } },
		waves = { { bonehead = 3 }, { bonehead = 2, wick = 1 } } },
	{ id = "chapel", name = "Candle Chapel", x = 100, z = -90, w = 60, d = 60, kind = "fight", doors = { "W", "E", "N" },
		pillars = { { -15, -15 }, { 15, -15 }, { -15, 15 }, { 15, 15 } },
		waves = { { wick = 3 }, { bonehead = 2, wick = 2 } } },
	{ id = "reliquary", name = "Reliquary", x = 190, z = -90, w = 36, d = 36, kind = "chest", doors = { "W" } },
	-- Sealed until the Bone Hall is cleared; holds a new gun.
	{ id = "armory", name = "Armory", x = -84, z = -90, w = 32, d = 32, kind = "armory", doors = { "E" }, lockedBy = "hall" },
	{ id = "ossuary", name = "Ossuary", x = 100, z = -190, w = 64, d = 56, kind = "fight", doors = { "S", "W" },
		pillars = { { -16, 0 }, { 16, 0 } },
		waves = { { brute = 1, bonehead = 2 }, { brute = 2, wick = 1 } } },
	{ id = "gate", name = "Grave Gate", x = 0, z = -190, w = 60, d = 60, kind = "fight", doors = { "E", "N" },
		pillars = { { 0, 0, 6 } },
		waves = { { bonehead = 3, wick = 1 }, { brute = 1, wick = 2, bonehead = 1 } } },
	{ id = "crypt", name = "Keeper's Crypt", x = 0, z = -300, w = 84, d = 76, kind = "boss", doors = { "S" },
		pillars = { { -24, -18 }, { 24, -18 }, { -24, 18 }, { 24, 18 } } },
}
-- Corridors join a door of one room to a door of the next.
Shared.CORRIDORS = {
	{ "start", "N", "hall", "S" },
	{ "hall", "E", "chapel", "W" },
	{ "hall", "W", "armory", "E" },
	{ "chapel", "E", "reliquary", "W" },
	{ "chapel", "N", "ossuary", "S" },
	{ "ossuary", "W", "gate", "E" },
	{ "gate", "N", "crypt", "S" },
}

-- The tower: floors you climb one after another. Beating a floor's boss raises stairs to the next floor's
-- landing (its first room: heal, a card and the merchant), and beating the top floor wins the run. The floors
-- really sit side by side, x studs east of the Crypt, since the camera looks straight down; the climb up the
-- stairs sells the height. hp: enemies' health on that floor, times the Crypt's.
-- boss: the floor's boss kind. A room's fixed list is built-in obstacles that every layout keeps. rooms/corridors: the floor's own layout (ids and x from the floor's middle; a
-- room's id gets the floor's number added). A floor without one is a copy of the Crypt for now (floor 3).
-- Every floor needs a landing ("start"), an "armory", a chest room ("reliquary") and a boss room ("crypt").
-- kind "secret" rooms are hidden behind a cracked wall or a lever (Shared.SECRETS).
Shared.FLOORS = {
	{ name = "The Crypt", x = 0, hp = 1, boss = "keeper" },
	{ name = "The Hollow Cathedral", x = 1000, hp = 1.15, boss = "bell",
		rooms = {
			{ id = "start", name = "Stairwell Landing", x = 0, z = 0, w = 44, d = 44, kind = "landing", doors = { "N" } },
			{ id = "nave", name = "The Nave", x = 0, z = -110, w = 64, d = 96, kind = "fight", doors = { "S", "N", "E", "W" } },
			{ id = "armory", name = "Armory", x = -100, z = -110, w = 36, d = 36, kind = "armory", doors = { "E" }, lockedBy = "nave" },
			{ id = "baptistery", name = "Baptistery", x = 110, z = -110, w = 60, d = 60, kind = "fight", doors = { "W", "N", "E" },
				fixed = { { 0, 0, 7.6 } } }, -- (the font: kept clear in every layout, like a pillar)
			{ id = "reliquary", name = "Sacristy", x = 190, z = -110, w = 36, d = 36, kind = "chest", doors = { "W" } },
			{ id = "choir", name = "Choir Loft", x = 0, z = -220, w = 64, d = 60, kind = "fight", doors = { "S", "N", "E", "W" } },
			{ id = "cloister", name = "Cloister", x = 110, z = -220, w = 70, d = 70, kind = "fight", doors = { "W", "S" } },
			{ id = "scriptorium", name = "Scriptorium", x = -105, z = -220, w = 62, d = 56, kind = "fight", doors = { "E" } },
			{ id = "belfry", name = "Belfry", x = 0, z = -335, w = 72, d = 72, kind = "fight", doors = { "S", "N" } },
			{ id = "crypt", name = "The Bell Tower", x = 0, z = -465, w = 96, d = 90, kind = "boss", doors = { "S" },
				pillars = { { -30, -22 }, { 30, -22 }, { -30, 22 }, { 30, 22 } } },
			{ id = "shrine", name = "Hidden Shrine", x = 186, z = -220, w = 26, d = 26, kind = "secret", doors = {} },
			{ id = "vault", name = "Hidden Vault", x = -162, z = -220, w = 24, d = 24, kind = "secret", doors = {} },
		},
		corridors = {
			{ "start", "N", "nave", "S" },
			{ "nave", "W", "armory", "E" },
			{ "nave", "E", "baptistery", "W" },
			{ "baptistery", "E", "reliquary", "W" },
			{ "baptistery", "N", "cloister", "S" },
			{ "nave", "N", "choir", "S" },
			{ "choir", "E", "cloister", "W" },
			{ "choir", "W", "scriptorium", "E" },
			{ "choir", "N", "belfry", "S" },
			{ "belfry", "N", "crypt", "S" },
		},
		-- Props in each fight room and the boss room (in place of PROP_COUNTS).
		props = { fight = { table = 1, barrel = 1, bell = 2, pew = 3, candelabra = 3, urn = 2 }, boss = { barrel = 2, bell = 2, candelabra = 4, urn = 2 } },
	},
	-- The Starlit Observatory: brass and glass platforms adrift among the stars, joined by glass bridges.
	{ name = "The Starlit Observatory", x = 2000, hp = 1.3, boss = "eclipse",
		rooms = {
			{ id = "start", name = "Stairwell Landing", x = 0, z = 0, w = 44, d = 44, kind = "landing", doors = { "N" } },
			{ id = "starhall", name = "Star Hall", x = 0, z = -100, w = 70, d = 56, kind = "fight", doors = { "S", "W", "E", "N" } },
			{ id = "orrery", name = "The Orrery", x = -110, z = -100, w = 64, d = 64, kind = "fight", doors = { "E", "N" },
				fixed = { { 0, 0, 9 } } }, -- (the great orrery in the middle)
			{ id = "gallery", name = "Lens Gallery", x = 110, z = -100, w = 64, d = 56, kind = "fight", doors = { "W", "E", "N" } },
			{ id = "armory", name = "Armory", x = 190, z = -100, w = 36, d = 36, kind = "armory", doors = { "W" }, lockedBy = "gallery" },
			{ id = "planetarium", name = "Planetarium", x = 0, z = -220, w = 72, d = 72, kind = "fight", doors = { "S", "W", "E", "N" },
				fixed = { { 0, 0, 7 } } }, -- (the star projector)
			{ id = "garden", name = "Moon Garden", x = -110, z = -220, w = 64, d = 64, kind = "fight", doors = { "S", "E" },
				fixed = { { 0, 0, 8 } } }, -- (the moon pool)
			{ id = "reliquary", name = "Chart Room", x = 110, z = -220, w = 40, d = 40, kind = "chest", doors = { "S", "W" } },
			{ id = "bridge", name = "Star Bridge", x = 0, z = -330, w = 48, d = 80, kind = "fight", doors = { "S", "N" } },
			{ id = "crypt", name = "The Dome", x = 0, z = -470, w = 100, d = 96, kind = "boss", doors = { "S" },
				pillars = { { -32, -24 }, { 32, -24 }, { -32, 24 }, { 32, 24 } } },
			{ id = "shrine", name = "Moon Shrine", x = -186, z = -220, w = 26, d = 26, kind = "secret", doors = {} },
			{ id = "vault", name = "Star Vault", x = -186, z = -100, w = 24, d = 24, kind = "secret", doors = {} },
		},
		corridors = {
			{ "start", "N", "starhall", "S" },
			{ "starhall", "W", "orrery", "E" },
			{ "starhall", "E", "gallery", "W" },
			{ "gallery", "E", "armory", "W" },
			{ "starhall", "N", "planetarium", "S" },
			{ "orrery", "N", "garden", "S" },
			{ "garden", "E", "planetarium", "W" },
			{ "gallery", "N", "reliquary", "S" },
			{ "planetarium", "E", "reliquary", "W" },
			{ "planetarium", "N", "bridge", "S" },
			{ "bridge", "N", "crypt", "S" },
		},
		props = { fight = { table = 1, urn = 2, telescope = 2, orb = 3 }, boss = { orb = 4, telescope = 2 } },
	},
	-- The Clockwork Belfry: inside the great clock, all brass gears, dark wood and amber light.
	{ name = "The Clockwork Belfry", x = 3000, hp = 1.45, boss = "automaton",
		rooms = {
			{ id = "start", name = "Stairwell Landing", x = 0, z = 0, w = 44, d = 44, kind = "landing", doors = { "N" } },
			{ id = "gearhall", name = "Gear Hall", x = 0, z = -100, w = 70, d = 56, kind = "fight", doors = { "S", "W", "E", "N" } },
			-- (The stopped clock, the clue to the Chime Loft's puzzle, is set in this floor under the pendulum.)
			{ id = "pendulum", name = "Pendulum Hall", x = -110, z = -100, w = 64, d = 64, kind = "fight", doors = { "E", "N" } },
			{ id = "workshop", name = "Tinker's Workshop", x = 110, z = -100, w = 64, d = 56, kind = "fight", doors = { "W", "E", "N" } },
			{ id = "armory", name = "Armory", x = 190, z = -100, w = 36, d = 36, kind = "armory", doors = { "W" }, lockedBy = "workshop" },
			{ id = "escapement", name = "The Escapement", x = 0, z = -220, w = 72, d = 72, kind = "fight", doors = { "S", "W", "E", "N" },
				fixed = { { 0, 0, 9 } } }, -- (the hub of the great escapement wheel)
			-- (The great floor clock of the puzzle is in this floor's middle.)
			{ id = "chime", name = "Chime Loft", x = -110, z = -220, w = 64, d = 64, kind = "fight", doors = { "S", "E" } },
			{ id = "reliquary", name = "Winding Room", x = 110, z = -220, w = 40, d = 40, kind = "chest", doors = { "S", "W" } },
			{ id = "clockface", name = "Clock Face Walk", x = 0, z = -330, w = 48, d = 80, kind = "fight", doors = { "S", "N" } },
			{ id = "crypt", name = "The Great Mechanism", x = 0, z = -470, w = 100, d = 96, kind = "boss", doors = { "S" },
				pillars = { { -32, -24 }, { 32, -24 }, { -32, 24 }, { 32, 24 } } },
			{ id = "vault", name = "Clockmaker's Vault", x = -186, z = -220, w = 24, d = 24, kind = "secret", doors = {} },
		},
		corridors = {
			{ "start", "N", "gearhall", "S" },
			{ "gearhall", "W", "pendulum", "E" },
			{ "gearhall", "E", "workshop", "W" },
			{ "workshop", "E", "armory", "W" },
			{ "gearhall", "N", "escapement", "S" },
			{ "pendulum", "N", "chime", "S" },
			{ "chime", "E", "escapement", "W" },
			{ "workshop", "N", "reliquary", "S" },
			{ "escapement", "E", "reliquary", "W" },
			{ "escapement", "N", "clockface", "S" },
			{ "clockface", "N", "crypt", "S" },
		},
		props = { fight = { table = 1, barrel = 2, crate = 1, grandclock = 1, mantelclock = 2, gearbox = 1 }, boss = { barrel = 2, grandclock = 1, mantelclock = 2, gearbox = 2 } },
	},
	-- The Dawnlit Garden, the top of the spire: a roof garden open to the dawn, all clipped hedge, white roses and roots.
	-- (daylight: each player's screen lights it as day while their camera is over it; see GClient's lob.setLighting.)
	{ name = "The Dawnlit Garden", x = 4000, hp = 1.6, boss = "heartwood", daylight = true,
		rooms = {
			{ id = "start", name = "Stairwell Landing", x = 0, z = 0, w = 44, d = 44, kind = "landing", doors = { "N" } },
			{ id = "terrace", name = "Rose Terrace", x = 0, z = -100, w = 70, d = 56, kind = "fight", doors = { "S", "W", "E", "N" } },
			{ id = "topiary", name = "Topiary Walk", x = -110, z = -100, w = 64, d = 64, kind = "fight", doors = { "E", "N" } },
			{ id = "glasshouse", name = "The Glasshouse", x = 110, z = -100, w = 64, d = 56, kind = "fight", doors = { "W", "E", "N" } },
			{ id = "armory", name = "Potting Shed", x = 190, z = -100, w = 36, d = 36, kind = "armory", doors = { "W" }, lockedBy = "glasshouse" },
			{ id = "fountain", name = "Fountain Court", x = 0, z = -220, w = 72, d = 72, kind = "fight", doors = { "S", "W", "E", "N" },
				fixed = { { 0, 0, 9 } } }, -- (the wishing fountain)
			{ id = "mourning", name = "Mourners' Garden", x = -110, z = -220, w = 64, d = 64, kind = "fight", doors = { "S", "E" } },
			{ id = "reliquary", name = "Gardener's Lodge", x = 110, z = -220, w = 40, d = 40, kind = "chest", doors = { "S", "W" } },
			-- (The mini boss's room: one wave, the Hedgewarden alone, and it always deals a card. See Shared.remix.)
			{ id = "hedgecourt", name = "The Hedge Court", x = 0, z = -335, w = 80, d = 76, kind = "fight", mini = "warden", doors = { "S", "N" } },
			{ id = "pergola", name = "The Long Pergola", x = 0, z = -450, w = 48, d = 88, kind = "fight", doors = { "S", "N" } },
			{ id = "crypt", name = "The Crown", x = 0, z = -600, w = 104, d = 100, kind = "boss", doors = { "S" },
				pillars = { { -32, -26 }, { 32, -26 }, { -32, 26 }, { 32, 26 } } },
			{ id = "shrine", name = "Bramble Shrine", x = -186, z = -220, w = 26, d = 26, kind = "secret", doors = {} },
			{ id = "vault", name = "Seed Vault", x = -186, z = -100, w = 24, d = 24, kind = "secret", doors = {} },
		},
		corridors = {
			{ "start", "N", "terrace", "S" },
			{ "terrace", "W", "topiary", "E" },
			{ "terrace", "E", "glasshouse", "W" },
			{ "glasshouse", "E", "armory", "W" },
			{ "terrace", "N", "fountain", "S" },
			{ "topiary", "N", "mourning", "S" },
			{ "mourning", "E", "fountain", "W" },
			{ "glasshouse", "N", "reliquary", "S" },
			{ "fountain", "E", "reliquary", "W" },
			{ "fountain", "N", "hedgecourt", "S" },
			{ "hedgecourt", "N", "pergola", "S" },
			{ "pergola", "N", "crypt", "S" },
		},
		-- (Existing prop kinds only: urns read as stone planters. A garden prop can come later.)
		props = { fight = { table = 1, barrel = 1, crate = 1, urn = 3 }, boss = { urn = 4, barrel = 2 } },
	},
}
for _, r in ipairs(Shared.ROOMS) do r.floor, r.base = 1, r.id end
local cryptRooms, cryptCorridors = table.clone(Shared.ROOMS), table.clone(Shared.CORRIDORS)
for f = 2, #Shared.FLOORS do
	local floor = Shared.FLOORS[f]
	for _, r in ipairs(floor.rooms or cryptRooms) do
		local c = table.clone(r)
		c.id, c.floor, c.base = r.id .. f, f, r.id
		c.x = r.x + floor.x
		c.lockedBy = r.lockedBy and r.lockedBy .. f
		if r.kind == "start" then c.kind, c.name = "landing", "Stairwell Landing" end
		table.insert(Shared.ROOMS, c)
	end
	for _, c in ipairs(floor.corridors or cryptCorridors) do
		table.insert(Shared.CORRIDORS, { c[1] .. f, c[2], c[3] .. f, c[4] })
	end
end
-- Secrets, each a gap in a room's wall (on side) to a hidden room (to), shut by kind:
-- "crack": a cracked wall that a ward or a blast breaks open; "lever": an odd candelabra (at lever, from the
-- room's middle) that swings a bookshelf aside; "stars": three dim stars set in the floor (stars, from the room's
-- middle) that light up as someone stands on each, and with all three lit the wall panel sinks away;
-- "clock": a great clock set in the floor (dial, from the room's middle, radius dialR) with two cranks beside it, one
-- for each hand. A stopped clock in another room (clue: its room, spot and radius) shows a time that changes every
-- run; turn the hands to that time and the gear in the wall rolls aside.
-- The cathedral: the Cloister's cracked wall (to the shrine) and the Scriptorium's candelabra (to the vault).
-- The observatory: the Moon Garden's cracked glass (to the shrine) and the Orrery's constellation (to the vault).
-- The belfry: the Chime Loft's great clock (to the vault), its time shown by the Pendulum Hall's stopped clock.
-- The garden: the Mourners' Garden's brambled hedge (to the shrine) and the Topiary Walk's three wilted flowerbeds (to
-- the vault), floor 3's two kinds in floor 3's places. look: how a kind is dressed there ("brambles": a hedge split by
-- brambles; "beds": flowerbeds that bloom, and a hedge that parts); hint: what shooting a cracked wall says; lit: what
-- everyone is told as each star (bed) lights, before "(n of 3)".
Shared.SECRETS = {
	{ id = "crack", kind = "crack", room = "cloister2", side = "E", to = "shrine2" },
	{ id = "lever", kind = "lever", room = "scriptorium2", side = "W", to = "vault2", lever = Vector3.new(-24, 0, 21) },
	{ id = "moon", kind = "crack", room = "garden3", side = "W", to = "shrine3" },
	{ id = "stars", kind = "stars", room = "orrery3", side = "W", to = "vault3", stars = { Vector3.new(-12, 0, -26), Vector3.new(26, 0, -12), Vector3.new(-26, 0, 12) } },
	{ id = "clock", kind = "clock", room = "chime4", side = "W", to = "vault4", dial = Vector3.new(0, 0, 0), dialR = 9,
		clue = { room = "pendulum4", at = Vector3.new(0, 0, 0), r = 6 } },
	{ id = "thorns", kind = "crack", room = "mourning5", side = "W", to = "shrine5", look = "brambles",
		hint = "Brambles have split this wall... a ward or a blast might clear it." },
	{ id = "beds", kind = "stars", room = "topiary5", side = "W", to = "vault5", look = "beds", lit = "A flowerbed blooms",
		stars = { Vector3.new(-12, 0, -26), Vector3.new(26, 0, -12), Vector3.new(-26, 0, 12) } },
}
-- The clock puzzle's hands: the hour hand points at a whole hour, the minute hand at a quarter (0, 15, 30, 45).
Shared.CLOCK_QUARTERS = 4
Shared.SECRET_GAP = 10 -- how wide the hidden passages are
-- The shrine: give up a max heart to choose one of three rare-or-better cards.
Shared.SHRINE_COST = 2 -- half-hearts of max health
Shared.ROOM_BY_ID = {}
for _, r in ipairs(Shared.ROOMS) do
	Shared.ROOM_BY_ID[r.id] = r
end

-- Things worth stopping for, on the Dawnlit Garden (docs/FLOOR5-PLAN.md, part 6): the words of each, and where it is
-- (room: its id; at: from the room's middle). Words laid in a floor are drawn there by the floor's builder: lines in a
-- patch w by d studs, or a ring of radius r. A piece with a prompt (its action and object words; range: how close, 7
-- if not given) can be read: its words (a ring's too) show on a small card on the reader's own screen only (GClient's hud.readCard),
-- once the room's fight is over. lines: one card; pages: the next one at each press; fortunes: one picked at random
-- for each player, once a run (pressing again shows the same one), after intro. clear: how far round the piece the
-- room's props keep away. The server only ever sends a piece's id and which page: every word is here.
Shared.LORE = {
	{ id = "laststep", room = "start5", at = Vector3.new(0, 0, -20.4), w = 13.6, d = 2.6, prompt = { "Read", "The last step" },
		lines = { "WHAT CLIMBS THE SPIRE FEEDS THE SPIRE.", "WHAT REACHES THE TOP MAY YET GO HOME." } },
	{ id = "sundial", room = "terrace5", at = Vector3.new(0, 0, 0), r = 8.2, clear = 10, range = 10, prompt = { "Read", "Sundial" },
		ring = "I COUNT ONLY THE HOURS THAT BLOOM" },
	{ id = "slate", room = "topiary5", at = Vector3.new(27, 0, 9), clear = 2.5, prompt = { "Read", "Gardener's slate" },
		lines = { "Three beds he never let go dry.", "Stand in each, and the hedge will let you through." } },
	{ id = "labels", room = "glasshouse5", at = Vector3.new(0, 0, 23), clear = 2.5, prompt = { "Read label", "Specimen case" },
		pages = {
			"No. 1,206: a Bonehead of the Crypt. Rattles when watered.",
			"No. 2,840: a Chorister of the Hollow Cathedral. Still humming.",
			"No. 3,311: a Star Wisp. Keep out of moonlight.",
			"No. 4,019: a Windup Soldier. Wilts when its spring runs down.",
			"No. 4,108: a climber. Name unknown. Reached the fourth floor.",
			"(Blank. Kept for the next one up the stairs.)",
		} },
	{ id = "toolwall", room = "armory5", at = Vector3.new(0, 0, -12.5), w = 24, d = 5, prompt = { "Read", "Chalk words" },
		lines = { "SHEARS: LENT TO THE WARDEN.", "NEVER RETURNED." } },
	{ id = "fountain", room = "fountain5", at = Vector3.new(0, 0, 0), range = 8.5, prompt = { "Make a wish", "The fountain" },
		intro = "You lean over the water. It whispers:",
		fortunes = {
			"\"When the petals hang still, the wind is about to turn.\"",
			"\"Roots run under the ground before they break it. Watch the lines.\"",
			"\"The tree cannot walk. Do not stand where it is looking.\"",
			"\"What the garden wakes, you may wear.\"",
			"\"The Warden guards its front. Nothing guards its back.\"",
			"\"The heart opens last. Strike it then.\"",
		} },
	{ id = "journal", room = "reliquary5", at = Vector3.new(-6, 0, -18.4), prompt = { "Read", "Gardener's journal" },
		pages = {
			"Day 1. I planted it at the top, where the dead pass by. A tree to hold them a while. Only a while.",
			"Day 900. It will not let them go. The bell, the stars, the clocks below: all set to keep climbers away from it.",
			"Last page. I gave the Warden my shears. If you read this, it failed. Empty the heart. Let them go home.",
		} },
	{ id = "mosaic", room = "pergola5", at = Vector3.new(0, 0, -32), clear = 4, prompt = { "Look closer", "Unfinished mosaic" },
		lines = { "The last tiles are missing.", "Scratched beside them: IT CANNOT BE CUT DOWN. IT CAN ONLY BE EMPTIED." } },
	{ id = "spring", room = "vault5", at = Vector3.new(0, 0, 7), w = 20, d = 3.2, prompt = { "Read", "Seed drawers" }, lines = { "FOR NEXT SPRING" } },
}
Shared.LORE_BY_ID = {}
for _, piece in ipairs(Shared.LORE) do
	Shared.LORE_BY_ID[piece.id] = piece
end
-- What a piece's card says at page n (a page, or a fortune; 1 for the rest): its title and its words, or nil for a
-- piece or page that doesn't exist (or one that can't be read).
function Shared.loreText(piece, n)
	if type(piece) ~= "table" or not piece.prompt or type(n) ~= "number" then return nil end
	if piece.pages then
		local page = piece.pages[n]
		return page and (piece.prompt[2] .. "  ·  " .. n .. " of " .. #piece.pages), page
	elseif piece.fortunes then
		local line = piece.fortunes[n]
		return line and piece.prompt[2], line and (piece.intro .. "\n" .. line)
	elseif piece.lines and n == 1 then
		return piece.prompt[2], table.concat(piece.lines, "\n")
	elseif type(piece.ring) == "string" and n == 1 then
		return piece.prompt[2], piece.ring
	end
	return nil
end
Shared.STAIRS_WAIT = 25 -- seconds the others get once someone is up the stairs, before they're pulled up too
Shared.LANDING_HEAL = 4 -- half-hearts back on reaching a landing
-- The ghost merchant on each landing: one of each per player per landing, paid in souls.
Shared.MERCHANT = {
	{ id = "mend", name = "Ghost Broth", text = "Heals 1 heart", cost = 12, color = Color3.fromRGB(140, 255, 160) },
	{ id = "ward", name = "Spare Ward", text = "+1 ward", cost = 10, color = Color3.fromRGB(150, 210, 255) },
	{ id = "heart", name = "Bone Heart", text = "+1 max heart", cost = 35, costs = { 35, 35, 60, 90, 120 }, color = Color3.fromRGB(255, 90, 110) },
}
-- A ware's price on a floor's landing (costs: by floor, so a Bone Heart costs more the higher you are and the more
-- souls you've had the chance to pick up).
function Shared.merchantCost(item, floor)
	return item.costs and item.costs[floor] or item.cost
end
-- A floor's room by its Crypt id ("armory" on floor 2 is "armory2").
function Shared.floorRoom(floor, id)
	return Shared.ROOM_BY_ID[floor == 1 and id or id .. floor]
end
-- Which floor a spot is on, and where players arrive on a floor.
function Shared.floorAt(pos)
	return math.clamp(math.floor((pos.X + 500) / 1000) + 1, 1, #Shared.FLOORS)
end
function Shared.floorStart(floor)
	return CFrame.new(Shared.FLOORS[floor].x, 4, 6)
end

-- The remix: every run, each fight room (on every floor) rolls one of its layouts (pillars as { x, z, size } from the
-- room's centre) and two waves from its tier's pool, and the side rooms may swap the chest and the gun.
Shared.LAYOUTS = {
	hall = {
		{ { -14, -8 }, { 14, 8 } },
		{ { 0, 0, 7 } },
		{ { -18, -10 }, { 18, -10 }, { -18, 10 }, { 18, 10 } },
		{ { -9, 0 }, { 9, 0 }, { 0, -12 }, { 0, 12 } },
	},
	chapel = {
		{ { -15, -15 }, { 15, -15 }, { -15, 15 }, { 15, 15 } },
		{ { 0, 0, 8 } },
		{ { -12, 0 }, { 12, 0 }, { 0, -14 }, { 0, 14 } },
		{ { -18, -18 }, { 18, 18 }, { 0, 0, 5 } },
	},
	ossuary = {
		{ { -16, 0 }, { 16, 0 } },
		{ { -20, -12 }, { 0, 12 }, { 20, -12 } },
		{ { -10, -10 }, { 10, 10 }, { -10, 10 }, { 10, -10 } },
		{ { -24, 0, 3 }, { 24, 0, 3 } },
	},
	gate = {
		{ { 0, 0, 6 } },
		{ { -16, -16 }, { 16, 16 } },
		{ { -14, 0 }, { 14, 0 }, { 0, -16 } },
		{ { -18, -18 }, { 18, -18 }, { -18, 18 }, { 18, 18 } },
	},
}
-- The cathedral's fight rooms (bigger, so more room for pillars).
Shared.LAYOUTS.nave = {
	{ { -16, -30 }, { 16, -30 }, { -16, 0 }, { 16, 0 }, { -16, 30 }, { 16, 30 } },
	{ { 0, -24, 6 }, { 0, 24, 6 } },
	{ { -18, -18 }, { 18, 18 }, { -18, 18 }, { 18, -18 }, { 0, 0, 5 } },
	{ { -12, -34 }, { 12, -34 }, { -20, 0 }, { 20, 0 }, { -12, 34 }, { 12, 34 } },
}
Shared.LAYOUTS.baptistery = {
	{ { -16, -16 }, { 16, -16 }, { -16, 16 }, { 16, 16 } },
	{ { -20, 0 }, { 20, 0 } },
	{ { 0, -18 }, { -18, 10 }, { 18, 10 } },
	{ { -10, -10 }, { 10, 10 } },
}
Shared.LAYOUTS.choir = {
	{ { -20, -12 }, { 20, -12 }, { -20, 12 }, { 20, 12 } },
	{ { 0, 0, 7 } },
	{ { -12, 0 }, { 12, 0 } },
	{ { -22, 0 }, { 0, -14 }, { 22, 0 }, { 0, 14 } },
}
Shared.LAYOUTS.cloister = {
	{ { -18, -18 }, { 18, -18 }, { -18, 18 }, { 18, 18 } },
	{ { 0, 0, 8 } },
	{ { -22, 0 }, { 22, 0 }, { 0, -22 }, { 0, 22 } },
	{ { -12, -12 }, { 12, 12 }, { -24, 20 }, { 24, -20 } },
}
Shared.LAYOUTS.scriptorium = {
	{ { -14, -10 }, { 14, -10 }, { -14, 10 }, { 14, 10 } },
	{ { 0, -12 }, { 0, 12 } },
	{ { -18, 0 }, { 0, 0 }, { 18, 0 } },
	{ { -16, -14 }, { 16, 14 } },
}
Shared.LAYOUTS.belfry = {
	{ { -20, -20 }, { 20, -20 }, { -20, 20 }, { 20, 20 } },
	{ { 0, 0, 9 } },
	{ { -24, 0 }, { 24, 0 }, { 0, -24 } },
	{ { -14, -14 }, { 14, 14 }, { -26, 14 }, { 26, -14 } },
}
-- The observatory's (the orrery, projector and moon pool in the middle are kept clear: see their rooms' fixed).
Shared.LAYOUTS.starhall = {
	{ { -18, -12 }, { 18, -12 }, { -18, 12 }, { 18, 12 } },
	{ { 0, 0, 7 } },
	{ { -24, 0 }, { 24, 0 }, { 0, -14 } },
	{ { -12, -10 }, { 12, 10 }, { -26, 12 }, { 26, -12 } },
}
Shared.LAYOUTS.orrery = {
	{ { -20, -20 }, { 20, 20 } },
	{ { -20, 20 }, { 20, -20 } },
	{ { -22, 0 }, { 22, 0 } },
	{ { 0, -22 }, { 0, 22 }, { -22, 0 } },
}
Shared.LAYOUTS.gallery = {
	{ { -14, -10 }, { 14, -10 }, { -14, 10 }, { 14, 10 } },
	{ { 0, 0, 6 } },
	{ { -20, 0 }, { 0, 0 }, { 20, 0 } },
	{ { -18, -12 }, { 18, 12 } },
}
Shared.LAYOUTS.planetarium = {
	{ { -22, -22 }, { 22, -22 }, { -22, 22 }, { 22, 22 } },
	{ { -24, 0 }, { 24, 0 }, { 0, -24 }, { 0, 24 } },
	{ { -16, -16 }, { 16, 16 }, { -26, 16 }, { 26, -16 } },
	{ { -20, 0 }, { 20, 0 } },
}
Shared.LAYOUTS.garden = {
	{ { -18, -18 }, { 18, 18 } },
	{ { -20, 16 }, { 20, -16 }, { 0, -22 } },
	{ { -22, 0 }, { 22, 0 } },
	{ { -16, -20 }, { 16, -20 }, { -16, 20 }, { 16, 20 } },
}
Shared.LAYOUTS.bridge = {
	{ { -12, -20 }, { 12, 0 }, { -12, 20 } },
	{ { 0, -24, 5 }, { 0, 24, 5 } },
	{ { -12, -12 }, { 12, -12 }, { -12, 12 }, { 12, 12 } },
	{ { -14, -26 }, { 14, 26 }, { 0, 0, 6 } },
}
-- The belfry's (the Pendulum Hall's stopped clock and the Chime Loft's great clock in their middles are kept clear).
Shared.LAYOUTS.gearhall = {
	{ { -18, -12 }, { 18, -12 }, { -18, 12 }, { 18, 12 } },
	{ { 0, 0, 7 } },
	{ { -24, 0 }, { 24, 0 }, { 0, -14 } },
	{ { -12, -10 }, { 12, 10 }, { -26, 12 }, { 26, -12 } },
}
Shared.LAYOUTS.pendulum = {
	{ { -20, -20 }, { 20, -20 }, { -20, 20 }, { 20, 20 } },
	{ { -22, 0 }, { 22, 0 } },
	{ { 0, -22 }, { -20, 16 }, { 20, 16 } },
	{ { -16, -20 }, { 16, 20 } },
}
Shared.LAYOUTS.workshop = {
	{ { -14, -10 }, { 14, -10 }, { -14, 10 }, { 14, 10 } },
	{ { 0, 0, 6 } },
	{ { -20, 0 }, { 0, 0 }, { 20, 0 } },
	{ { -18, -12 }, { 18, 12 } },
}
Shared.LAYOUTS.escapement = {
	{ { -22, -22 }, { 22, -22 }, { -22, 22 }, { 22, 22 } },
	{ { -24, 0 }, { 24, 0 }, { 0, -24 }, { 0, 24 } },
	{ { -16, -20 }, { 16, 20 }, { -26, 16 }, { 26, -16 } },
	{ { -20, 0 }, { 20, 0 } },
}
Shared.LAYOUTS.chime = {
	{ { -20, -20 }, { 20, 20 } },
	{ { -20, 20 }, { 20, -20 } },
	{ { 0, -22 }, { 0, 22 } },
	{ { -22, -18 }, { 22, -18 }, { 0, 22 } },
}
Shared.LAYOUTS.clockface = {
	{ { -12, -20 }, { 12, 0 }, { -12, 20 } },
	{ { 0, -24, 5 }, { 0, 24, 5 } },
	{ { -12, -12 }, { 12, -12 }, { -12, 12 }, { 12, 12 } },
	{ { -14, -26 }, { 14, 26 }, { 0, 0, 6 } },
}
-- The garden's: copies of the floor 3 and 4 rooms of the same size (those already keep the secrets' spots and the
-- fountain clear), and the Hedge Court's own, an open duelling ground with low hedges.
Shared.LAYOUTS.terrace = { -- (the Gear Hall's)
	{ { -18, -12 }, { 18, -12 }, { -18, 12 }, { 18, 12 } },
	{ { 0, 0, 7 } },
	{ { -24, 0 }, { 24, 0 }, { 0, -14 } },
	{ { -12, -10 }, { 12, 10 }, { -26, 12 }, { 26, -12 } },
}
Shared.LAYOUTS.topiary = { -- (the Orrery's: the flowerbeds of its secret sit clear of these)
	{ { -20, -20 }, { 20, 20 } },
	{ { -20, 20 }, { 20, -20 } },
	{ { -22, 0 }, { 22, 0 } },
	{ { 0, -22 }, { 0, 22 }, { -22, 0 } },
}
Shared.LAYOUTS.glasshouse = { -- (the Tinker's Workshop's)
	{ { -14, -10 }, { 14, -10 }, { -14, 10 }, { 14, 10 } },
	{ { 0, 0, 6 } },
	{ { -20, 0 }, { 0, 0 }, { 20, 0 } },
	{ { -18, -12 }, { 18, 12 } },
}
Shared.LAYOUTS.fountain = { -- (the Escapement's: the fountain in the middle is kept clear)
	{ { -22, -22 }, { 22, -22 }, { -22, 22 }, { 22, 22 } },
	{ { -24, 0 }, { 24, 0 }, { 0, -24 }, { 0, 24 } },
	{ { -16, -20 }, { 16, 20 }, { -26, 16 }, { 26, -16 } },
	{ { -20, 0 }, { 20, 0 } },
}
Shared.LAYOUTS.mourning = { -- (the Moon Garden's)
	{ { -18, -18 }, { 18, 18 } },
	{ { -20, 16 }, { 20, -16 }, { 0, -22 } },
	{ { -22, 0 }, { 22, 0 } },
	{ { -16, -20 }, { 16, -20 }, { -16, 20 }, { 16, 20 } },
}
Shared.LAYOUTS.hedgecourt = {
	{ { -22, 0 }, { 22, 0 } },
	{ { 0, -20, 5 }, { 0, 20, 5 } },
	{ { -20, -18 }, { 20, 18 } },
	{ { -24, -20 }, { 24, -20 }, { 0, 22 } },
}
Shared.LAYOUTS.pergola = { -- (the Clock Face Walk's)
	{ { -12, -20 }, { 12, 0 }, { -12, 20 } },
	{ { 0, -24, 5 }, { 0, 24, 5 } },
	{ { -12, -12 }, { 12, -12 }, { -12, 12 }, { 12, 12 } },
	{ { -14, -26 }, { 14, 26 }, { 0, 0, 6 } },
}
Shared.ROOM_TIER = { hall = 1, chapel = 2, ossuary = 3, gate = 3, nave = 1, baptistery = 1, choir = 2, scriptorium = 2, cloister = 2, belfry = 3,
	starhall = 1, orrery = 1, gallery = 1, planetarium = 2, garden = 2, bridge = 3,
	gearhall = 1, pendulum = 1, workshop = 1, escapement = 2, chime = 2, clockface = 3,
	terrace = 1, topiary = 1, glasshouse = 1, fountain = 2, mourning = 2, hedgecourt = 3, pergola = 3 }
-- The cathedral's waves (bigger rooms, bigger waves), by tier.
Shared.FLOORS[2].waves = {
	{ { chorister = 2, bonehead = 2 }, { bellringer = 1, bonehead = 2 }, { gargoyle = 2, wick = 1 }, { chorister = 1, knight = 1, bonehead = 1 }, { bellringer = 1, chorister = 2 } },
	{ { gargoyle = 2, chorister = 2 }, { bellringer = 2, bonehead = 2 }, { bulwark = 1, chorister = 2 }, { gargoyle = 3 }, { bellringer = 1, gargoyle = 1, banshee = 1 }, { knight = 1, bellringer = 1, chorister = 1 } },
	{ { bulwark = 1, gargoyle = 2, chorister = 1 }, { bellringer = 2, gargoyle = 2 }, { bulwark = 2, chorister = 1 }, { gargoyle = 2, bellringer = 1, digger = 1 }, { brute = 1, bellringer = 1, chorister = 2 }, { bulwark = 1, bellringer = 1, gargoyle = 1 } },
}
-- The observatory's: its own three, with the odd guest from below.
Shared.FLOORS[3].waves = {
	{ { wisp = 3 }, { wisp = 2, chorister = 1 }, { seer = 1, wisp = 2 }, { golem = 1, wisp = 1 }, { seer = 1, bonehead = 2 } },
	{ { golem = 1, wisp = 2 }, { seer = 2, wisp = 1 }, { golem = 1, seer = 1 }, { wisp = 3, gargoyle = 1 }, { seer = 1, bellringer = 1, wisp = 1 }, { golem = 2 } },
	{ { golem = 1, seer = 2, wisp = 1 }, { golem = 2, wisp = 2 }, { seer = 2, gargoyle = 2 }, { bulwark = 1, seer = 1, wisp = 2 }, { golem = 1, bellringer = 1, seer = 1 } },
}
-- The belfry's: its own three, with guests from the floors below.
Shared.FLOORS[4].waves = {
	{ { cogling = 3 }, { cogling = 2, cuckoo = 1 }, { soldier = 1, cogling = 2 }, { cuckoo = 2, wisp = 1 }, { soldier = 1, cuckoo = 1 } },
	{ { soldier = 1, cogling = 3 }, { cuckoo = 2, cogling = 2 }, { soldier = 2, cuckoo = 1 }, { cogling = 3, seer = 1 }, { cuckoo = 2, golem = 1 }, { soldier = 1, gargoyle = 2 } },
	{ { soldier = 2, cuckoo = 2 }, { cogling = 4, soldier = 1 }, { cuckoo = 3, cogling = 2 }, { bulwark = 1, cuckoo = 2, cogling = 1 }, { soldier = 2, golem = 1 }, { seer = 1, soldier = 1, cogling = 2 } },
}
-- The garden's (a little bigger than the belfry's), with guests from the floors below.
Shared.FLOORS[5].waves = {
	{ { thistle = 3 }, { thistle = 2, mourner = 1 }, { thornback = 1, thistle = 2 }, { mourner = 2, cogling = 1 }, { thistle = 2, cuckoo = 1 } },
	{ { thornback = 1, thistle = 3 }, { mourner = 2, thistle = 2 }, { thornback = 2, mourner = 1 }, { thistle = 3, seer = 1 }, { mourner = 1, soldier = 1, thistle = 1 }, { thornback = 1, gargoyle = 2 } },
	{ { thornback = 2, mourner = 2 }, { thistle = 4, thornback = 1 }, { mourner = 3, thistle = 2 }, { bulwark = 1, mourner = 2, thistle = 1 }, { thornback = 2, soldier = 1 }, { golem = 1, thornback = 1, thistle = 2 } },
}
Shared.WAVE_POOLS = {
	{ { bonehead = 3 }, { bonehead = 2, wick = 1 }, { bonehead = 2, knight = 1 }, { wick = 2, knight = 1 }, { bonehead = 1, wick = 2 } },
	{ { wick = 3 }, { bonehead = 2, wick = 2 }, { digger = 2, bonehead = 1 }, { banshee = 2, wick = 1 }, { knight = 2, bonehead = 1 }, { digger = 1, banshee = 1, bonehead = 1 } },
	{ { brute = 1, bonehead = 2 }, { brute = 2, wick = 1 }, { bonehead = 3, wick = 1 }, { brute = 1, wick = 2, bonehead = 1 }, { digger = 2, knight = 1, banshee = 1 }, { brute = 1, banshee = 2 }, { knight = 1, digger = 2 }, { knight = 1, bonehead = 2, wick = 1 } },
}

-- Rolls a run's remix with rng (a seeded Random for the daily, so everyone gets the same one).
function Shared.remix(rng)
	local r = { layouts = {}, waves = {}, swap = rng:NextNumber() < 0.5 }
	for _, room in ipairs(Shared.ROOMS) do
		if room.kind == "fight" then
			r.layouts[room.id] = rng:NextInteger(1, #Shared.LAYOUTS[room.base])
			-- (A floor with waves of its own uses those; a Crypt copy draws from a tougher Crypt pool each floor up.)
			local own = Shared.FLOORS[room.floor].waves
			local pool = own and own[Shared.ROOM_TIER[room.base]] or Shared.WAVE_POOLS[math.min(#Shared.WAVE_POOLS, Shared.ROOM_TIER[room.base] + room.floor - 1)]
			if room.mini then
				r.waves[room.id] = { { [room.mini] = 1 } } -- (a mini boss's room: one wave, it alone)
			else
				local a = rng:NextInteger(1, #pool)
				local b = rng:NextInteger(1, #pool - 1)
				if b >= a then b += 1 end
				r.waves[room.id] = { pool[a], pool[b] }
			end
		end
	end
	-- Which fight rooms deal a card when cleared: Shared.CARD_ROOMS of each floor's (the rest just open), and every mini
	-- boss's room as well.
	r.cardRooms = {}
	for f = 1, #Shared.FLOORS do
		local list = {}
		for _, room in ipairs(Shared.ROOMS) do
			if room.kind == "fight" and room.floor == f then
				if room.mini then r.cardRooms[room.id] = true else table.insert(list, room.id) end
			end
		end
		for _ = 1, math.min(Shared.CARD_ROOMS, #list) do
			r.cardRooms[table.remove(list, rng:NextInteger(1, #list))] = true
		end
	end
	return r
end

-- Where a bullet is age seconds after it was fired. w (radians a second) makes it curve. A bullet whose start
-- time hasn't come yet (age below 0: a hanging shot, frozen in time) waits where it was fired.
function Shared.bulletPos(x, z, vx, vz, w, age)
	if age < 0 then age = 0 end
	if not w or w == 0 then
		return x + vx * age, z + vz * age
	end
	-- A velocity turning at a steady rate traces an arc of a circle.
	local s, c = math.sin(w * age), math.cos(w * age)
	return x + (vx * s - vz * (1 - c)) / w, z + (vz * s + vx * (1 - c)) / w
end

-- Which room a position is inside. margin shrinks each room, so standing in a doorway doesn't count.
function Shared.roomAt(pos, margin)
	margin = margin or 0
	for _, r in ipairs(Shared.ROOMS) do
		if math.abs(pos.X - r.x) < r.w / 2 - margin and math.abs(pos.Z - r.z) < r.d / 2 - margin then
			return r
		end
	end
	return nil
end

-- The middle of a room's doorway on one side, and the direction out of the room.
function Shared.doorSpot(room, side)
	if side == "N" then
		return Vector3.new(room.x, 0, room.z - room.d / 2), Vector3.new(0, 0, -1)
	elseif side == "S" then
		return Vector3.new(room.x, 0, room.z + room.d / 2), Vector3.new(0, 0, 1)
	elseif side == "E" then
		return Vector3.new(room.x + room.w / 2, 0, room.z), Vector3.new(1, 0, 0)
	end
	return Vector3.new(room.x - room.w / 2, 0, room.z), Vector3.new(-1, 0, 0)
end

-- Saved progress ----------------------------------------------------------------------------------
-- Souls drop from enemies and are kept for good, except that a wipe (everyone down) loses half of the run's. Spend them at the Soul Forge in the
-- Entrance to unlock guns; each run the Armory offers a random gun you've unlocked.
Shared.SOULS = { bonehead = 1, wick = 1, brute = 3, digger = 2, banshee = 2, knight = 2, bulwark = 3, keeper = 25, chorister = 2, gargoyle = 3, bellringer = 3, bell = 40, wisp = 2, golem = 4, seer = 3, eclipse = 60, cogling = 2, cuckoo = 3, soldier = 4, automaton = 80, thistle = 2, thornback = 4, mourner = 3, heartwood = 100, warden = 30 }
Shared.DEFAULT_GUNS = { "repeater" }
Shared.GUN_SHOP = {
	{ id = "nailer", cost = 30 },
	{ id = "buster", cost = 40 },
	{ id = "seeker", cost = 50 },
	{ id = "lance", cost = 60 },
	{ id = "charger", cost = 80 },
	{ id = "trick", cost = 45 },
	{ id = "rad", cost = 70 },
	{ id = "crow", cost = 55 },
	{ id = "lantern", cost = 75 },
	{ id = "revenant", cost = 80 },
	-- The cathedral's guns: for sale only once you've found one up there (the profile's found list).
	{ id = "holy", cost = 60 },
	{ id = "blunderbell", cost = 65 },
	{ id = "rose", cost = 70 },
	{ id = "censer", cost = 75 },
	-- The observatory's.
	{ id = "starcaller", cost = 80 },
	{ id = "mortar", cost = 90 },
	{ id = "storm", cost = 85 },
	-- The belfry's.
	{ id = "secondhand", cost = 85 },
	{ id = "gear", cost = 95 },
	-- The garden's.
	{ id = "whirligig", cost = 100 },
	{ id = "hummingbird", cost = 105 },
	{ id = "changeling", cost = 110 },
	{ id = "graft", cost = 115 },
}
-- The gun bestiary (the GUNS book and the Hall of Arms in the lobby) --------------------------------------
-- Every gun in the order they're shown: the pistol, the guns everyone has, the Forge's (cheapest first), then
-- the ones only found in chests.
function Shared.gunList()
	local list, seen = { "pistol" }, { pistol = true }
	for _, id in ipairs(Shared.DEFAULT_GUNS) do
		if not seen[id] then table.insert(list, id) seen[id] = true end
	end
	local shop = table.clone(Shared.GUN_SHOP)
	table.sort(shop, function(a, b) return a.cost < b.cost end)
	for _, item in ipairs(shop) do
		if not seen[item.id] then table.insert(list, item.id) seen[item.id] = true end
	end
	local found = {}
	for id, a in pairs(Shared.ATTACKS) do
		if a.gun and not a.form and not seen[id] then table.insert(found, id) end
	end
	table.sort(found, function(a, b) return Shared.ATTACKS[a].name < Shared.ATTACKS[b].name end)
	for _, id in ipairs(found) do table.insert(list, id) end
	return list
end
-- How a gun is got, in words.
function Shared.gunSource(id)
	if id == "pistol" then return "Everyone's first gun" end
	if table.find(Shared.DEFAULT_GUNS, id) then return "Yours from the start" end
	local floor = Shared.ATTACKS[id].floor
	for _, item in ipairs(Shared.GUN_SHOP) do
		if item.id == id then
			return floor and "Find it on " .. Shared.FLOORS[floor].name .. ", then the Forge: " .. item.cost .. " souls" or "Soul Forge: " .. item.cost .. " souls"
		end
	end
	return "Found in crypt chests"
end
-- Whether a player has unlocked a gun (their Guns attribute lists them; everyone has the pistol).
function Shared.ownsGun(player, id)
	return id == "pistol" or string.find("," .. (player:GetAttribute("Guns") or "") .. ",", "," .. id .. ",", 1, true) ~= nil
end
-- Whether a gun can be your starting gun (picked at its pedestal in the Hall of Arms): the pistol, the guns
-- everyone has and the Forge's. Guns only found in chests stay surprises.
function Shared.canStartWith(id)
	if id == "pistol" or table.find(Shared.DEFAULT_GUNS, id) then return true end
	for _, item in ipairs(Shared.GUN_SHOP) do
		if item.id == id then return true end
	end
	return false
end
-- What the cheapest gun the Forge sells from the start costs (the higher floors' guns are only for sale once found).
function Shared.cheapestGun()
	local cheapest = math.huge
	for _, item in ipairs(Shared.GUN_SHOP) do
		local a = Shared.ATTACKS[item.id]
		if a and not a.floor then cheapest = math.min(cheapest, item.cost) end
	end
	return cheapest
end

-- Tutorial tips each player sees once for good (the profile keeps the ones they've seen, as tips; their screen
-- tells the server through the TipSeen remote). Only these ids are kept. (forge: they've stood at the Soul Forge
-- while the lobby's gold line led there, so the returning player's guide is done. leap: their first Graftvine leap.
-- spirit: their first possession that spends a pip of Shared.SPIRIT. shield: the first of their shots a shield stops.
-- table: the first time a table near them glows to be flipped.)
Shared.TIPS = { roll = true, ward = true, forge = true, leap = true, spirit = true, shield = true, table = true }
-- The saved list of seen tips as a set: known ids only (an old save without one is an empty set).
function Shared.cleanTips(list)
	local set = {}
	if type(list) ~= "table" then return set end
	for k = 1, math.min(#list, 32) do
		local id = list[k]
		if type(id) == "string" and Shared.TIPS[id] then set[id] = true end
	end
	return set
end
-- True if this Bestiary list ("bonehead,keeper,...") shows the first floor's boss has been beaten (a boss's entry
-- only comes from beating it: bosses can't be possessed).
function Shared.beatFirstBoss(collected)
	return string.find("," .. (collected or "") .. ",", "," .. Shared.FLOORS[1].boss .. ",", 1, true) ~= nil
end
-- A gun's numbers for the bestiary's bars: damage a trigger pull, trigger pulls a second, range in studs, and
-- its clip (nil: it never reloads).
function Shared.gunStats(id)
	local a = Shared.ATTACKS[id]
	return { damage = a.damage * #Shared.attackAngles(a) * (a.burst or 1), rate = 1 / a.cooldown, range = a.speed * (a.life or Shared.PLAYER_BULLET_LIFE), clip = a.clip }
end

-- Guns taken out of the game, and what they cost: anyone who had bought one gets the souls back when they load.
-- Removing a gun from ATTACKS means adding it here. A gun in a save that's in neither is taken for one from a newer
-- version: kept aside in the profile, never refunded, and a saved run holding it can't be continued on any server.
Shared.RETIRED_GUNS = { siphon = 60, puppet = 65 }
-- Guns that aren't for sale (found = true): the chest sometimes holds one you haven't found yet, which
-- unlocks it for good.
Shared.FOUND_GUN_CHANCE = 0.25
-- Rare golden enemies: tougher, sparkly, worth 5x souls, and their own Bestiary entry.
Shared.GOLDEN_CHANCE = 0.04
Shared.GOLDEN_SOULS = 5
-- Everything the Bestiary can hold: each enemy (possess it, or beat the boss) plus golden versions.
Shared.COLLECTION = { "bonehead", "wick", "brute", "digger", "banshee", "knight", "keeper",
	"bulwark", "chorister", "gargoyle", "bellringer", "bell", "wisp", "golem", "seer", "eclipse",
	"cogling", "cuckoo", "soldier", "automaton", "cogling_golden", "cuckoo_golden", "soldier_golden",
	"thistle", "thornback", "mourner", "heartwood", "warden", "thistle_golden", "thornback_golden", "mourner_golden",
	"wisp_golden", "golem_golden", "seer_golden",
	"bulwark_golden", "chorister_golden", "gargoyle_golden", "bellringer_golden",
	"bonehead_golden", "wick_golden", "brute_golden", "digger_golden", "banshee_golden", "knight_golden", "keeper_master" }

-- Unscathed: clear a fight room without getting hit (hearts or a body you're in) for luckier cards (if it deals
-- any), and the first such room on each floor also gives +1 max heart this run. Beating a boss without a hit gives
-- bonus souls instead (no heart), and the Keeper's earns the Unscathed trophy in the Hall of Souls (Bestiary entry
-- "keeper_master").
Shared.MASTER_SOULS = 20
-- Whether a no-hit fight room on this floor gives the +1 max heart. mark: the player's NoHitHeart, the floor they last
-- had it on (0 or nil for none; each run starts at 0, see CARD_STATS). Returns that and the mark to keep.
function Shared.unscathedHeart(mark, floor)
	if mark == floor then return false, mark end
	return true, floor
end

-- Props: a fresh scatter in every fight room (and the Keeper's Crypt) each run. Barrels explode, hurting
-- everyone close (you too); crates break and sometimes drop something; tables flip into cover you can hide
-- behind until they're shot to pieces. Urns shatter (sometimes with a soul inside), bone piles just burst, and
-- coffins burst open with loot or a surprise Bonehead. Props only take damage while they stop bullets (a table
-- once flipped).
Shared.PROPS = {
	barrel = { hp = 3, blast = 7, damage = 12 },
	crate = { hp = 6 },
	table = { hp = 20 },
	urn = { hp = 2 },
	bones = { hp = 1 },
	coffin = { hp = 8 },
	-- The cathedral's: a bronze bell on a frame (tolls when it breaks: a ring that hurts enemies and wipes enemy
	-- bullets close by), a pew (cover that splinters) and a tall candelabra (falls over with a shower of sparks).
	bell = { hp = 9, blast = 10, damage = 8 },
	pew = { hp = 14 },
	candelabra = { hp = 2 },
	-- The observatory's: a star orb on a brass stand (bursts in a flash of starlight that hurts enemies and wipes
	-- enemy bullets close by, like a bell's toll) and a telescope on its tripod (cover that comes apart).
	orb = { hp = 3, blast = 8, damage = 7 },
	telescope = { hp = 12 },
	-- The belfry's: a grandfather clock (cover that comes apart in a burst of gears and springs), a mantel clock on
	-- its stand (its two hands fly out at the nearest enemies, spinning, piercing: Shared.ATTACKS.clockhand) and a
	-- gearbox, a brass drum full of gears (bursts into a ring of bouncing gears: Shared.ATTACKS.gear_shard). Neither
	-- hurts players; both set off other props they hit. (yours: only players' shots and blasts break those two, or
	-- the Automaton's bullets and bombs would set them off at itself.)
	grandclock = { hp = 12 },
	mantelclock = { hp = 3, yours = true },
	gearbox = { hp = 5, gears = 8, yours = true },
}
Shared.PROP_COUNTS = { barrel = 2, crate = 2, table = 2, coffin = 1, urn = 4, bones = 2 } -- per room (the Crypt gets no crates or coffins)
Shared.URN_SOUL = 0.35 -- chance an urn holds a soul
Shared.COFFIN_DROPS = { bonehead = 0.25, heart = 0.2, blank = 0.15 } -- checked in that order; otherwise 2-4 souls
Shared.PROP_ENEMY_HIT = 1 -- what one enemy bullet does to a crate or table (barrels only stop them; bombs set them off)
Shared.CRATE_DROPS = { heart = 0.12, blank = 0.06, soul = 0.5 } -- chances, checked in that order
-- Every kind shown in the Hall of Souls, in order.
-- What each enemy sounds like as it dies, by what it's made of (the client's SOUNDS has a "die<family>" for each).
Shared.DEATH_SOUNDS = {
	bonehead = "Bone", digger = "Bone", keeper = "Bone",
	wick = "Fire",
	brute = "Ghoul", thornback = "Ghoul", warden = "Ghoul",
	banshee = "Ghost", chorister = "Ghost", bellringer = "Ghost", wisp = "Ghost", thistle = "Ghost",
	knight = "Metal", bulwark = "Metal", cogling = "Metal", cuckoo = "Metal", soldier = "Metal",
	gargoyle = "Stone", golem = "Stone", mourner = "Stone",
	seer = "Magic", eclipse = "Magic",
	bell = "Bell", automaton = "Bell", heartwood = "Bell",
}
Shared.BESTIARY_KINDS = { "bonehead", "wick", "brute", "digger", "banshee", "knight", "bulwark", "keeper", "chorister", "gargoyle", "bellringer", "bell", "wisp", "golem", "seer", "eclipse", "cogling", "cuckoo", "soldier", "automaton", "thistle", "thornback", "mourner", "warden", "heartwood" }

-- What the chest can hold.
Shared.CHEST_LOOT = {
	{ id = "heart", name = "Heart container", text = "+1 heart" },
	{ id = "blank", name = "Spare ward", text = "+1 ward" },
	{ id = "hot", name = "Hot rounds", text = "your gun hits harder" },
	{ id = "rapid", name = "Rapid trigger", text = "your gun shoots faster" },
}

-- Upgrade cards: after each fight room everyone picks one of three (dealt by the server, applied in its Cards
-- section) and keeps it for the rest of the run. once = can only be taken once a run; risky = a catch comes with it.
Shared.CARDS = {
	-- Common
	{ id = "heart", rarity = "common", icon = "♥", name = "Bone Heart", text = "+1 max heart, filled" },
	{ id = "mend", rarity = "common", icon = "✚", name = "Second Wind", text = "Heal all your hearts" },
	{ id = "blank", rarity = "common", icon = "◎", name = "Spare Wards", text = "+2 wards" },
	{ id = "hot", rarity = "common", icon = "🔥", name = "Hot Rounds", text = "Your gun does 20% more damage" },
	{ id = "rapid", rarity = "common", icon = "⚡", name = "Rapid Trigger", text = "Your gun fires 15% faster" },
	{ id = "big", rarity = "common", icon = "⬤", name = "Big Shots", text = "Your gun's shots are 40% bigger" },
	{ id = "swift", rarity = "common", icon = "👟", name = "Quick Feet", text = "Move 15% faster" },
	{ id = "longroll", rarity = "common", icon = "🌀", name = "Long Roll", text = "Your roll carries you 35% farther", once = true },
	{ id = "sturdy", rarity = "common", icon = "🛡", name = "Sturdy Hosts", text = "Bodies you possess last 50% longer" },
	{ id = "reach", rarity = "common", icon = "🖐", name = "Long Reach", text = "Possess enemies from farther away", once = true },
	{ id = "burst", rarity = "common", icon = "💥", name = "Bursting Out", text = "Leaving a body hits nearby enemies much harder" },
	{ id = "quickhands", rarity = "common", icon = "✋", name = "Quick Hands", text = "Reload 40% faster" },
	{ id = "pockets", rarity = "common", icon = "🎒", name = "Deep Pockets", text = "Your gun holds 50% more shots" },
	-- Rare
	{ id = "pierce", rarity = "rare", icon = "»", name = "Piercing Rounds", text = "Your gun's shots go through enemies", once = true },
	{ id = "bounce", rarity = "rare", icon = "🏓", name = "Ricochet", text = "Your gun's shots bounce off walls once more" },
	{ id = "siphon", rarity = "rare", icon = "💜", name = "Soul Siphon", text = "Leaving a body heals half a heart" },
	{ id = "brutal", rarity = "rare", icon = "💪", name = "Brutal Hosts", text = "Possessed bodies' attacks do 50% more damage" },
	-- Risky: strong, with a catch
	{ id = "cracked", rarity = "rare", risky = true, icon = "💀", name = "Cracked Skull", text = "All your damage x1.5, but -1 max heart", once = true },
	{ id = "berserk", rarity = "rare", risky = true, icon = "😠", name = "Berserker", text = "Gun does 40% more damage, but rolls recharge 0.5s slower", once = true },
	{ id = "hungry", rarity = "rare", risky = true, icon = "🍖", name = "Hungry Hosts", text = "Bodies hit twice as hard, but wear out twice as fast", once = true },
	-- Legendary (needs = only dealt once you hold that card; and a card isn't dealt once you hold one that needs it)
	{ id = "double", rarity = "legendary", icon = "=", name = "Double Barrel", text = "Your gun fires two shots side by side", once = true },
	{ id = "triple", rarity = "legendary", icon = "≡", name = "Triple Barrel", text = "Your Double Barrel gets a third shot, between the two", once = true, needs = "double" },
	{ id = "phoenix", rarity = "legendary", icon = "🕊", name = "Phoenix Feather", text = "The next time you'd go down, you get back up with a heart" },
	{ id = "everlasting", rarity = "legendary", icon = "♾", name = "Everlasting Host", text = "Possessed bodies never wear out (only hits hurt them)", once = true },
}
Shared.CARD_BY_ID = {}
for _, c in ipairs(Shared.CARDS) do
	Shared.CARD_BY_ID[c.id] = c
end
-- Whether the cards someone holds (their Cards list, "heart,double") let this card be dealt: a once card only if they
-- don't hold it, a card that needs another only once they hold that, and never a card they've already gone past
-- (one they hold needs it: no Double Barrel for someone with Triple Barrel).
function Shared.cardFitsHeld(card, held)
	local list = string.split(held or "", ",")
	if card.once and table.find(list, card.id) then return false end
	if card.needs and not table.find(list, card.needs) then return false end
	for _, id in ipairs(list) do
		local had = Shared.CARD_BY_ID[id]
		if had and had.needs == card.id then return false end
	end
	return true
end
Shared.CARD_ODDS = { common = 62, rare = 32, legendary = 6 } -- how likely each card in a hand is to be each rarity
Shared.CARD_ODDS_MASTER = { common = 40, rare = 42, legendary = 18 } -- ...after a room cleared without a hit
Shared.CARD_TIME = 20 -- seconds to choose before a random card is picked for you
Shared.CARD_ROOMS = 2 -- fight rooms on each floor that deal a card when cleared (picked each run, see Shared.remix); the
-- landing between floors and the shrines always deal one
-- What the cards change, as player attributes: each run starts with these.
Shared.CARD_STATS = {
	SpeedMult = 1, RollMult = 1, RollDelay = 0, ShotSize = 1, Pierce = false, Bounce = 0, ExtraShots = 0, ReloadMult = 1, ClipMult = 1,
	BodyMult = 1, Reach = 0, EjectHeal = 0, EjectPower = 1, HostDmg = 1, DecayMult = 1, Phoenix = false,
	GunMult = 1, -- (Hot Rounds: +20% gun damage each, Berserker +40%, added up, so they help a shotgun no more than a rifle)
	NoHitHeart = 0, -- (not a card: the floor whose Unscathed heart they've had, see Shared.unscathedHeart)
}
-- Double Barrel (ExtraShots = 1): the shot nearest straight ahead becomes two, this many degrees either side of it.
-- Triple Barrel (ExtraShots = 2): the same two, and the shot itself between them.
Shared.DOUBLE_BARREL_SPLIT = 3

-- How an attack's shots come out once a player's cards are counted: the angles, bullet size, whether they
-- pierce, and how many wall bounces. The gun cards only change guns, not possessed bodies' attacks.
function Shared.shotStats(attack, player)
	local angles = Shared.attackAngles(attack)
	if attack.lantern then angles = Shared.lanternAngles(player:GetAttribute("Lantern") or 0) end -- (what it swallowed)
	if not attack.gun then
		return angles, attack.radius, attack.pierce == true, 0
	end
	local extra = player:GetAttribute("ExtraShots") or 0
	if extra > 0 and #angles > 0 then
		-- (Double Barrel: the shot nearest straight ahead splits in two, in its place in the list. Triple Barrel, or
		-- more, which no card gives: the shot stays between the two, so all three can hit one enemy.)
		local best = 1
		for k, a in ipairs(angles) do
			if math.abs((a + 180) % 360 - 180) < math.abs((angles[best] + 180) % 360 - 180) then best = k end
		end
		local mid = angles[best]
		angles = table.clone(angles)
		angles[best] = mid - Shared.DOUBLE_BARREL_SPLIT
		if extra >= 2 then
			table.insert(angles, best + 1, mid)
			best += 1
		end
		table.insert(angles, best + 1, mid + Shared.DOUBLE_BARREL_SPLIT)
	end
	local radius = attack.radius * (player:GetAttribute("ShotSize") or 1)
	if attack.active then radius *= 1 + 0.1 * math.min(player:GetAttribute("RadLevel") or 0, 8) end -- (Heartbeat Revolver shots grow)
	return angles, radius, attack.pierce == true or player:GetAttribute("Pierce") == true, (attack.bounce or 0) + (player:GetAttribute("Bounce") or 0)
end

-- A gun's clip and reload time for this player (with their Deep Pockets / Quick Hands cards).
function Shared.clipOf(attack, player)
	return attack.clip and math.max(1, math.floor(attack.clip * (player:GetAttribute("ClipMult") or 1) + 0.5))
end
function Shared.reloadTime(attack, player)
	local t = attack.reload or 1
	if attack.active then
		local list = Shared.RAD.reload
		t = list[math.min((player:GetAttribute("RadLevel") or 0) + 1, #list)]
	end
	return t * (player:GetAttribute("ReloadMult") or 1)
end

-- Turns a bullet's heading by angle radians, carrying on from where it is now (b.born keeps its age).
function Shared.turnBullet(b, angle, now)
	local age = now - b.t0
	local x, z = b.x + b.vx * age, b.z + b.vz * age
	local speed = math.sqrt(b.vx * b.vx + b.vz * b.vz)
	local a = math.atan2(b.vz, b.vx) + angle
	b.born = b.born or b.t0
	b.x, b.z, b.t0 = x, z, now
	b.vx, b.vz = math.cos(a) * speed, math.sin(a) * speed
end

-- Turns a bullet toward (tx, tz) by at most turn radians.
function Shared.steerBullet(b, tx, tz, turn, now)
	local age = now - b.t0
	local x, z = b.x + b.vx * age, b.z + b.vz * age
	local diff = (math.atan2(tz - z, tx - x) - math.atan2(b.vz, b.vx) + math.pi) % (2 * math.pi) - math.pi
	Shared.turnBullet(b, math.clamp(diff, -turn, turn), now)
end

-- Guided shots, steered the same way on the server and every screen. A Wisp Seeker's wisp (b.home) curves
-- toward the nearest enemy ahead of it (targets: a list of { pos }); a Bone Boomerang (b.boomerang) turns back
-- to its thrower (ownerPos) and returns true once it's caught.
function Shared.guideBullet(b, now, dt, targets, ownerPos)
	local age = now - b.t0
	local x, z = b.x + b.vx * age, b.z + b.vz * age
	if b.boomerang or b.returning then -- (a boomerang, or a recalled Revenant Blade)
		if b.boomerang and not b.returning and now - (b.born or b.t0) > b.boomerang then
			b.returning = true
			b.hits = {} -- it can hit everything again on the way back
		end
		if not b.returning then
			-- On the way out a boomerang curls steadily, like a real one...
			Shared.turnBullet(b, (b.curl or 0) * dt, now)
		elseif ownerPos then
			b.returnAt = b.returnAt or now
			if Vector3.new(ownerPos.X - x, 0, ownerPos.Z - z).Magnitude < 3.5 then return true end
			-- ...then swings round back to its thrower, turning harder the longer it's been coming back (so it
			-- can never circle you).
			Shared.steerBullet(b, ownerPos.X, ownerPos.Z, (4 + 30 * (now - b.returnAt)) * dt, now)
		end
	elseif b.home then
		local best, bestD
		local fx, fz = b.vx, b.vz
		for _, t in ipairs(targets) do
			if not t.dead then
				local dx, dz = t.pos.X - x, t.pos.Z - z
				local d = math.sqrt(dx * dx + dz * dz)
				-- (Only enemies within 30 studs and not behind it.)
				if d < 30 and dx * fx + dz * fz > -0.2 * d * math.sqrt(fx * fx + fz * fz) and (not bestD or d < bestD) then best, bestD = t, d end
			end
		end
		if best then Shared.steerBullet(b, best.pos.X, best.pos.Z, b.home * dt, now) end
	end
	return false
end

-- How far away a player can possess a weakened enemy from (plus the enemy's size).
function Shared.possessRange(player)
	return Shared.POSSESS_RANGE + (player:GetAttribute("Reach") or 0)
end
-- Graftvine: whether an enemy of this kind can be grafted (one that can be possessed at all, never a boss nor the mini
-- boss, which must still kneel first).
function Shared.graftable(kind)
	local def = Shared.ENEMIES[kind]
	return def ~= nil and not def.boss and not def.mini and table.find(Shared.POSSESSABLE, kind) ~= nil
end
-- How far (to its middle) a player can possess the enemy they've grafted from, radius across, once it's weak: the
-- graft's reach, plus Long Reach as for any possession, and never less than an ordinary possession reaches. (It must
-- also be in their room: see the server's special.graftCan.)
function Shared.graftReach(player, radius)
	return math.max(Shared.ATTACKS.graft.graft.reach + (player:GetAttribute("Reach") or 0), Shared.possessRange(player) + radius)
end

-- A Ricochet bounce: the bullet carries on from the wall it hit (hit is a RaycastResult), mirrored off it.
-- b.born keeps its age, so a bouncing bullet still lives only PLAYER_BULLET_LIFE in all.
function Shared.bounceBullet(b, hit, now)
	local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
	if n.Magnitude < 0.01 then return false end
	n = n.Unit
	local v = Vector3.new(b.vx, 0, b.vz)
	v -= 2 * v:Dot(n) * n
	b.born = b.born or b.t0
	b.x, b.z = hit.Position.X + n.X * 0.2, hit.Position.Z + n.Z * 0.2
	b.vx, b.vz, b.t0 = v.X, v.Z, now
	b.bounce -= 1
	return true
end

-- Revenant Blades: a blade stops and sticks at x, z (in the floor, or a wall it hit) and stays put until it's
-- recalled or its life runs out.
function Shared.stickBullet(b, x, z, now)
	b.born = b.born or b.t0
	b.x, b.z, b.vx, b.vz, b.t0 = x, z, 0, 0, now
	b.stuck = true
end
-- ...and flies home when recalled: from wherever it is now straight at its thrower (guideBullet steers it in from
-- there, like a returning boomerang), able to hit everything again, with a fresh life to get there in.
function Shared.recallBullet(b, ownerPos, now)
	local age = math.max(0, now - b.t0)
	local x, z = b.x + b.vx * age, b.z + b.vz * age
	local dir = Vector3.new(ownerPos.X - x, 0, ownerPos.Z - z)
	dir = dir.Magnitude > 0.01 and dir.Unit or Vector3.zAxis
	b.x, b.z, b.t0, b.born = x, z, now, now
	b.vx, b.vz = dir.X * b.recall.speed, dir.Z * b.recall.speed
	b.stuck, b.returning, b.hits = false, true, {}
end

-- The lobby: the walled courtyard at the foot of the Spire, south of the dungeon (Workspace.Lobby; built by
-- src/ServerStorage/Builders/Courtyard.lua), with the Soul Forge, the Firing Range, the Hall of Souls, the Hall of
-- Arms and two portals at the Spire's doors. Stand in a portal's circle and a countdown starts; everyone standing in
-- it goes down together.
Shared.LOBBY_SPOT = CFrame.new(0, 4, 206)
Shared.LOBBY_Z = 60 -- everything south of this line is the lobby (the courtyard's north wall; the dungeon ends at z 55)
function Shared.inLobby(pos)
	return pos.Z > Shared.LOBBY_Z
end
Shared.PORTAL_COUNTDOWN = 5
Shared.PARTY_SIZE = 4 -- the most players one portal takes down together (more start the next countdown)
Shared.LOBBY_SPRINT = 28 -- walk speed while holding Shift in the lobby (phones always get it there)
Shared.LOBBY_JUMP = 45 -- jumping is allowed in the lobby only
Shared.PORTAL_RADIUS = 6.5
-- The Soul Forge's brazier, in the courtyard's north-east corner (its stands are set round it, see Cosmetics.lua).
Shared.FORGE = Vector3.new(88, 0, 140)
-- Where the lobby's guns stand (Server/Cosmetics builds them), here so a test can check that none overlap. Each gun
-- turns on the spot over its stand, about 5 studs long at most (Length 2.5, shown at twice its held size), so
-- stands are at least GUN_GAP apart and their middles GUN_GAP / 2 inside any wall.
Shared.GUN_GAP = 5.5
-- The Hall of Arms (Halls.lua: walls at x -23..23 and z 223..264, its door in the north wall at x -6..6): { spot, the
-- way its plaque faces }, in the order guns take them. Down both side walls; an island of two back-to-back rows up
-- the middle; across the back wall from its middle out; then the front corners. 31 for 27 guns.
function Shared.hallSlots()
	local gap, slots = Shared.GUN_GAP, {}
	for k = 0, 6 do
		local z = 226.5 + k * gap
		table.insert(slots, { Vector3.new(-18.5, 0, z), Vector3.new(1, 0, 0) })
		table.insert(slots, { Vector3.new(18.5, 0, z), Vector3.new(-1, 0, 0) })
	end
	for k = 0, 4 do
		local z = 230 + k * gap
		table.insert(slots, { Vector3.new(-3, 0, z), Vector3.new(-1, 0, 0) })
		table.insert(slots, { Vector3.new(3, 0, z), Vector3.new(1, 0, 0) })
	end
	for _, x in ipairs({ 0, -gap, gap, -2 * gap, 2 * gap }) do
		table.insert(slots, { Vector3.new(x, 0, 260.5), Vector3.new(0, 0, -1) })
	end
	for _, x in ipairs({ -12, 12 }) do
		table.insert(slots, { Vector3.new(x, 0, 226.5), Vector3.new(0, 0, 1) })
	end
	return slots
end
-- The Soul Forge's stands on one side of its aisle (north: the north side), west to east, in the order guns take
-- them: two rows a side, staggered, so each stand shows between the two in front. Its yard (Courtyard.lua) runs x -22..25
-- and z -23..23 from Shared.FORGE, the gate in the middle of the west side, and the canopy over the hearth at the east
-- end of the aisle stands on posts at x 7.6 and 22.4, z -10.4 and 10.4. 14 a side, for 23 guns.
function Shared.forgeSlots(north)
	local s, slots = north and -1 or 1, {}
	for k = 0, 6 do
		table.insert(slots, Shared.FORGE + Vector3.new(-18 + k * 6, 0, s * 13.5))
		table.insert(slots, Shared.FORGE + Vector3.new(-15 + k * 6, 0, s * 19.5))
	end
	return slots
end
-- The Firing Range, in the courtyard's east side by the Soul Forge: stand on it and you aim and shoot as
-- in a run, at straw dummies, with any gun you own and any shot style (owned or not, to try it). It's all on your
-- own screen: nobody else sees those shots, and the server only swaps the gun in your hand. guns: the ones that
-- can't fire there (the server draws their shots) are left out.
Shared.RANGE = {
	x1 = 66, x2 = 124, z1 = 180, z2 = 256, -- the floor
	dummies = { Vector3.new(106, 0, 193), Vector3.new(113, 0, 205), Vector3.new(106, 0, 218), Vector3.new(113, 0, 231), Vector3.new(106, 0, 243) },
	hp = 40, -- a dummy's health, then it falls and stands back up
	respawn = 1.4,
	radius = 1.7,
}
function Shared.inRange(pos)
	local r = Shared.RANGE
	return pos.X > r.x1 and pos.X < r.x2 and pos.Z > r.z1 and pos.Z < r.z2
end
-- A run saved at the start of a floor (the player's profile keeps one, as saved): their cards, guns, hearts and blanks
-- as they arrived, so continuing can't be used to pile up what that floor hands out. attr(name) reads a player attribute.
function Shared.checkpointFrom(attr, floor, tier)
	local s = { floor = floor, tier = tier, cards = attr("Cards"), hp = attr("HP"), maxHp = attr("MaxHP"), blanks = attr("Blanks"),
		pistolDmg = attr("PistolDmg"), fireRate = attr("FireRate"), dmgMult = attr("DmgMult"), gun = attr("Gun"), belt = attr("Belt"), stats = {} }
	for name in pairs(Shared.CARD_STATS) do s.stats[name] = attr(name) end
	return s
end
-- A checkpoint from the save (or just made), or nil if it doesn't make sense.
function Shared.cleanCheckpoint(s)
	if type(s) ~= "table" then return nil end
	local function number(v, lo, hi) return type(v) == "number" and v == v and v >= lo and v <= hi end
	if not (number(s.floor, 2, #Shared.FLOORS) and number(s.tier, 1, #Shared.DIFFICULTY) and number(s.maxHp, 1, 200) and number(s.hp, 0, 200)
		and number(s.blanks, 0, 99) and number(s.pistolDmg, 0, 1000) and number(s.fireRate, 0, 100) and number(s.dmgMult, 0, 100)) then return nil end
	local gun = Shared.ATTACKS[type(s.gun) == "string" and s.gun or ""]
	if not (gun and gun.gun) or type(s.belt) ~= "string" or type(s.cards) ~= "string" or type(s.stats) ~= "table" then return nil end
	local stats = {}
	for name, default in pairs(Shared.CARD_STATS) do
		local v = s.stats[name]
		if type(v) ~= type(default) then v = default end
		stats[name] = v
	end
	-- (hand: the card offer this floor's landing dealt; bought: what they've bought at its stall.)
	local function strings(list: any, known: any)
		if type(list) ~= "table" then return nil end
		local out = {}
		for k = 1, math.min(#list, 8) do
			local v = list[k]
			if type(v) == "string" and (not known or known[v]) then table.insert(out, v) end
		end
		return #out > 0 and out or nil
	end
	return { floor = math.floor(s.floor), tier = math.floor(s.tier), cards = s.cards, hp = math.min(s.hp, s.maxHp), maxHp = s.maxHp, blanks = s.blanks,
		pistolDmg = s.pistolDmg, fireRate = s.fireRate, dmgMult = s.dmgMult, gun = s.gun, belt = s.belt, stats = stats,
		hand = strings(s.hand, Shared.CARD_BY_ID), bought = strings(s.bought) }
end
-- A checkpoint made by a newer version of the game (a floor, difficulty or gun this server doesn't know yet), sound in
-- every other way. While an update rolls out, older servers stay up for a while: one of those can't run it, but mustn't
-- lose it either. A gun taken out of the game (RETIRED_GUNS) isn't a newer one, and anything else unsound is nonsense.
function Shared.newerCheckpoint(s)
	if type(s) ~= "table" then return false end
	local function count(v, lo, hi) return type(v) == "number" and v == v and v >= lo and v <= hi and v == math.floor(v) end
	local function gunId(v) return type(v) == "string" and #v <= 40 and string.match(v, "^[%w_]+$") ~= nil end
	local function known(id) return (Shared.ATTACKS[id] and Shared.ATTACKS[id].gun) and true or false end
	if not (count(s.floor, 2, 99) and count(s.tier, 1, 20) and gunId(s.gun) and type(s.belt) == "string") or Shared.RETIRED_GUNS[s.gun] then return false end
	local newer = s.floor > #Shared.FLOORS or s.tier > #Shared.DIFFICULTY or not known(s.gun)
	for id in string.gmatch(s.belt, "[^,]+") do
		if not gunId(id) then return false end
		if not known(id) and not Shared.RETIRED_GUNS[id] then newer = true end
	end
	if not newer then return false end
	-- (Everything else must be as sound as a checkpoint this server could run.)
	local probe = table.clone(s)
	probe.floor, probe.tier, probe.gun = math.min(s.floor, #Shared.FLOORS), math.min(s.tier, #Shared.DIFFICULTY), "pistol"
	return Shared.cleanCheckpoint(probe) ~= nil
end
-- A save's checkpoint, as loaded: the one this server can run (or nil), and one from a newer version that it only
-- carries (or nil). The carried one is the save's own table, untouched, written back while there's no other (see Saves).
-- It's never continued here: only the first is ever played.
function Shared.loadCheckpoint(raw)
	if Shared.newerCheckpoint(raw) then return nil, raw end
	return Shared.cleanCheckpoint(raw), nil
end
-- The same for a save's lists of guns, found guns and soul-bought skins (and its starting gun): ids a newer version
-- wrote, which this server doesn't know (a gun or skin bought on an updated server), are kept aside as they are and
-- written back with the list (idList), so landing on an older server during an update never loses them. They're never
-- owned, shown or sent to anyone's screen here. known(id): this server knows the id, kept or not (a retired gun is
-- known: refunded, not carried). Only what looks like an id is carried, each once, 200 at most.
function Shared.newerIds(list, known)
	local out, seen = {}, {}
	if type(list) ~= "table" then return out end
	for _, id in ipairs(list) do
		if #out >= 200 then break end
		if type(id) == "string" and #id <= 40 and string.match(id, "^[%w_]+$") and not seen[id] and not known(id) then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return out
end
-- Whether a save's gun id (in guns, found or start) is one this server knows: a gun or attack in the game, or retired.
function Shared.knownGunId(id)
	return Shared.ATTACKS[id] ~= nil or Shared.RETIRED_GUNS[id] ~= nil
end
-- A set of ids as a save's list, sorted, with the ones carried for a newer version (newerIds) put back. (Only string
-- ids: anything else is dropped, so the sort can't fail and stop the save.)
function Shared.idList(set, newer)
	local list = {}
	for id in pairs(set) do
		if type(id) == "string" then table.insert(list, id) end
	end
	for _, id in ipairs(newer or {}) do
		if type(id) == "string" and not set[id] then table.insert(list, id) end
	end
	table.sort(list)
	return list
end
-- A save's list (guns, seen, found, skins) as the strings in it, in order: anything else in it is dropped, and something
-- that isn't a list at all loads as an empty one, so a damaged save loads as far as it can instead of stopping the load.
function Shared.stringIds(list)
	local out = {}
	if type(list) ~= "table" then return out end
	for _, id in ipairs(list) do
		if type(id) == "string" then table.insert(out, id) end
	end
	return out
end
-- A save's count (souls, the daily's day and streak) as a number from 0 to max: anything else (missing, not a number,
-- NaN, infinite, negative or past max) loads as 0, so a damaged save can't stop every later save being written.
Shared.SAVED_MAX = { souls = 1e9, dailyDay = 1e6, streak = 1e5 }
function Shared.savedCount(v, max)
	local n = tonumber(v)
	if n and n == n and n >= 0 and n <= max then return n end
	return 0
end
-- Does a save stay as it is when a run reaches this floor? A run the save doesn't belong to (a new one, or a friend's
-- you've joined) only replaces it by getting at least as far.
function Shared.saveStays(saved, ours, floor)
	return saved ~= nil and not ours and floor < saved.floor
end

-- Firing Range shots a player's screen passes on for others in the range to see: the ones that make sense, in the form
-- the Bullets remote sends (false in place of the size, piercing and bounces, which only a charged shot changes here).
-- For show only, so it's just kept from being silly: real guns, near the shooter, at the gun's speed, about now.
function Shared.cleanRangeShots(list, x0, z0, userId, now)
	local clean = {}
	if type(list) ~= "table" or #list > 40 then return clean end
	for _, t in ipairs(list) do
		if type(t) == "table" and type(t[6]) == "string" then
			local attack = Shared.ATTACKS[t[6]]
			local x, z, vx, vz, t0 = t[1], t[2], t[3], t[4], t[5]
			if attack and attack.gun and type(x) == "number" and type(z) == "number" and type(vx) == "number" and type(vz) == "number" and type(t0) == "number" then
				local near = math.sqrt((x - x0) ^ 2 + (z - z0) ^ 2) <= 14
				local fast = math.sqrt(vx * vx + vz * vz) <= attack.speed * 1.05
				if near and fast and math.abs(t0 - now) <= 3 then
					local size = attack.charge and type(t[7]) == "number" and t[7] == t[7] and math.clamp(t[7], attack.radius, attack.chargedRadius) or false
					table.insert(clean, { x, z, vx, vz, t0, t[6], size, attack.charge ~= nil and t[8] == true, false, userId })
				end
			end
		end
	end
	return clean
end
function Shared.rangeGun(id)
	local a = Shared.ATTACKS[id]
	return a ~= nil and a.gun and not a.form and not a.lob and not a.lantern and not a.crow
end

-- The daily challenge: a twist and a fixed setup that change every day (days are counted in UTC).
Shared.TWISTS = {
	{ id = "golden", name = "Golden Hour", desc = "1 in 4 enemies is golden (5x souls)" },
	{ id = "glass", name = "Glass Cannon", desc = "You have 1 heart, but your shots do double damage" },
	{ id = "party", name = "Possession Party", desc = "Enemies weaken at 60% health, and bodies last twice as long" },
	{ id = "storm", name = "Bullet Storm", desc = "Enemy bullets fly 30% faster" },
	{ id = "blanks", name = "Warded", desc = "Start with 5 wards, but no hearts drop" },
}
Shared.DAILY_BASE = 30 -- souls for beating the daily...
Shared.DAILY_STREAK_BONUS = 10 -- ...plus this much per day in a row...
Shared.DAILY_STREAK_MAX = 7 -- ...counting up to a week

function Shared.today()
	return math.floor(os.time() / 86400)
end

-- A day's twist (its index in Shared.TWISTS), never the same two days running. They come in blocks of #TWISTS days,
-- each block a shuffle of all of them, so inside a block they all differ; if a block would start with the twist the
-- one before it ended on, its first two days swap. (A block's swap never moves its last day, so a day only ever needs
-- the block before it.)
function Shared.dailyTwist(day)
	local n = #Shared.TWISTS
	local function block(b)
		local rng = Random.new(b * 7919 + 13)
		local order = {}
		for i = 1, n do order[i] = i end
		for i = n, 2, -1 do
			local j = rng:NextInteger(1, i)
			order[i], order[j] = order[j], order[i]
		end
		return order
	end
	local b = day // n
	local order = block(b)
	if order[1] == block(b - 1)[n] then order[1], order[2] = order[2], order[1] end
	return order[day % n + 1]
end

-- The guns a daily can hand out (not found ones, nor higher floors': those stay a surprise). A fixed list, not worked
-- out from ATTACKS, so a new gun doesn't change which gun today's daily gives halfway through the day: add one only
-- when an update goes out right at the daily rollover (midnight UTC).
Shared.DAILY_GUNS = { "buster", "charger", "crow", "lance", "lantern", "nailer", "rad", "repeater", "revenant", "seeker", "trick" }
-- Today's (or any day's) daily: its twist and the gun everyone starts with.
function Shared.daily(day)
	local i = Shared.dailyTwist(day)
	local guns = Shared.DAILY_GUNS
	return { day = day, twist = Shared.TWISTS[i], gun = guns[Random.new(day * 31 + 5):NextInteger(1, #guns)] }
end

function Shared.dailyReward(streak)
	return Shared.DAILY_BASE + Shared.DAILY_STREAK_BONUS * (math.clamp(streak, 1, Shared.DAILY_STREAK_MAX) - 1)
end

-- Difficulty tiers, picked at the normal portal (the daily is always Normal). Beating the top floor's boss on a tier
-- unlocks the next one and earns that tier's trophy in the Hall of Souls (saved as "beat_<id>": never rename an id, or
-- the unlocks and trophies players have earned are lost; the Grand Automaton gave them until the garden was added,
-- and those who have them keep them). hp and count multiply enemy
-- health and wave sizes, speed the enemy bullets' speed, fire how fast enemies get to their next attack, and souls
-- the souls they drop.
Shared.DIFFICULTY = {
	{ id = "normal", name = "Normal", color = Color3.fromRGB(150, 220, 255), hp = 1, count = 1, speed = 1, fire = 1, souls = 1,
		desc = "The spire as it was built", trophy = "Conquer the Spire on Normal" },
	{ id = "hard", name = "Hard", color = Color3.fromRGB(255, 170, 80), unlock = "beat_normal", hp = 1.35, count = 1.25, speed = 1.15, fire = 1.15, souls = 1.5,
		desc = "Tougher enemies, more of them, faster bullets. Souls x1.5", trophy = "Conquer the Spire on Hard" },
	{ id = "nightmare", name = "Nightmare", color = Color3.fromRGB(255, 70, 90), unlock = "beat_hard", hp = 1.75, count = 1.5, speed = 1.3, fire = 1.3, souls = 2,
		desc = "Far tougher enemies, many more, much faster bullets. Souls x2", trophy = "Conquer the Spire on Nightmare" },
}

-- Cosmetics: looks only, never power. Most are Game Passes: pass is its number from the Creator Hub (0 = not made yet,
-- so the Style panel shows it as coming soon) and robux the price the panel shows (set the same price on the Hub). A
-- few are earned instead (earn = the saved key of the trophy that unlocks it; how = what to do), and Regal comes with
-- VIP. The tip jar can be a Developer Product (product, bought again and again) or a Game Pass (pass, bought once);
-- the product wins if both are set.
Shared.VIP = { name = "VIP", pass = 2053631485, robux = 199, desc = "A gold VIP tag over your head and in chat, plus the Regal trail" }
Shared.TIP = { name = "Tip jar", product = 0, pass = 2054213420, robux = 25, desc = "Just a tip to support the developer. It gives no items or perks" }
-- Shot styles, for your shots as everyone sees them: core is a shot's bright centre, glow the rest of it, and tail
-- what its streak fades to. Each leaves a thin line (line studs across) with its own pattern of strands round it
-- (r studs out, w across, life seconds long, phase radians round, rolling roll radians a second round the way it
-- flies, or still), and its burst: a 64-frame flipbook made in Blender (art/blender/fx_trails.py, uploaded as an
-- image) that plays where it hits, at the muzzle, big over what it finishes, and small along the way (drops: rate a
-- second, size studs). kill adds something more over what it finishes; dark keeps it from glowing (smoke, blood).
-- (A thin line and strands stay sharp from up where the camera is; a texture laid along a streak blurs away.)
Shared.TRAILS = {
	{ id = "ghostfire", name = "Ghostfire", pass = 2052359478, robux = 49, kill = "ghost",
		burst = 71920849737613, line = 0.4, drops = { rate = 18, size = 1.8 },
		strands = { { r = 1.7, roll = 55 }, { r = 1.7, roll = 55, phase = math.pi } }, desc = "Soul-flame shots that burst on hit. Your kills rise as ghosts",
		core = Color3.fromRGB(225, 255, 230), glow = Color3.fromRGB(60, 255, 120), tail = Color3.fromRGB(20, 150, 70) },
	{ id = "bloodmoon", name = "Blood Moon", pass = 2052413480, robux = 49, desc = "Beaded blood that splashes on every hit",
		burst = 132109101255384, line = 0.7, drops = { rate = 28, size = 1.6 }, dark = true,
		core = Color3.fromRGB(255, 215, 205), glow = Color3.fromRGB(210, 25, 45), tail = Color3.fromRGB(80, 0, 15) },
	{ id = "starlight", name = "Starlight", pass = 2052581521, robux = 79, desc = "A trail of stars that flares on every hit", sparkle = 10,
		burst = 87749317709778, line = 0.3, drops = { rate = 24, size = 2.2 },
		core = Color3.fromRGB(255, 255, 255), glow = Color3.fromRGB(255, 225, 140), tail = Color3.fromRGB(140, 170, 255) },
	{ id = "prism", name = "Prism", pass = 2055377414, robux = 99, desc = "Cut crystal in every colour, shattering on hit", rainbow = true,
		burst = 105157343053650, line = 0.35, drops = { rate = 12, size = 1.8 },
		strands = { { r = 0.7, w = 0.22, life = 0.35 }, { r = 0.7, w = 0.22, life = 0.35, phase = math.pi } } },
	{ id = "regal", name = "Regal", vip = true, desc = "A golden braid that bursts into a starburst", sparkle = 8,
		burst = 75802806405087, line = 0.35, drops = { rate = 10, size = 1.8 },
		strands = { { r = 1.4, roll = 40, w = 0.24 }, { r = 1.4, roll = 40, w = 0.24, phase = math.pi * 2 / 3 }, { r = 1.4, roll = 40, w = 0.24, phase = math.pi * 4 / 3 } },
		core = Color3.fromRGB(255, 250, 225), glow = Color3.fromRGB(255, 195, 50), tail = Color3.fromRGB(190, 110, 10) },
	{ id = "untouchable", name = "Untouchable", earn = "keeper_master", how = "Beat the Keeper without a hit", desc = "Speed lines, and a shockwave on every hit",
		burst = 103503514883913, line = 0.5, drops = { rate = 10, size = 2 },
		strands = { { r = 1, w = 0.18, life = 0.22 }, { r = 1, w = 0.18, life = 0.22, phase = math.pi } },
		core = Color3.fromRGB(255, 255, 255), glow = Color3.fromRGB(200, 230, 255), tail = Color3.fromRGB(110, 150, 255) },
	{ id = "nightmare", name = "Nightmare", earn = "beat_nightmare", how = "Conquer Nightmare", desc = "Coiling smoke. Watch for the eyes",
		burst = 105318391941927, line = 0.5, drops = { rate = 22, size = 2.6 }, dark = true,
		strands = { { r = 2.2, roll = 18, w = 0.35, life = 0.5 } },
		core = Color3.fromRGB(255, 130, 150), glow = Color3.fromRGB(150, 0, 40), tail = Color3.fromRGB(25, 0, 10) },
}
-- Possession effects play when you take a body, over the usual purple ring. icon is the Style panel's picture.
Shared.POSSESS_FX = {
	{ id = "bats", name = "Bat Swarm", pass = 2053889446, robux = 79, icon = "🦇", desc = "Bats burst out as you take the body" },
	{ id = "lightning", name = "Lightning Strike", pass = 2053337455, robux = 99, icon = "⚡", desc = "A bolt from above and a flash" },
	{ id = "vortex", name = "Soul Vortex", pass = 2052785453, robux = 149, icon = "🌀", desc = "Souls spiral into the body" },
	{ id = "embers", name = "Embers", earn = "beat_hard", how = "Conquer Hard", icon = "🔥", desc = "A burst of rising embers" },
}
-- Gun skins: a finish on whichever gun you hold, as everyone sees it. A skin with a tint keeps the gun's paint under
-- a see-through glowing shell; one without takes the paint off for a solid colour and material. drip: blood runs off
-- it. souls: bought with souls in the Style panel (and saved), rather than a pass or a trophy.
Shared.GUN_SKINS = {
	{ id = "bone", name = "Bone", souls = 150, icon = "🦴", desc = "Pale carved bone, every gun",
		color = Color3.fromRGB(235, 225, 200), material = "Limestone" },
	{ id = "gilded", name = "Gilded", souls = 500, icon = "👑", desc = "Solid gold, every gun",
		color = Color3.fromRGB(212, 160, 40), material = "Metal" },
	{ id = "haunted", name = "Haunted", earn = "beat_normal", how = "Conquer the Spire", icon = "👻", desc = "Washed in ghost-green light",
		tint = Color3.fromRGB(40, 255, 110), shell = 0.5 },
	{ id = "blood", name = "Bloodsoaked", pass = 0, robux = 99, icon = "🩸", desc = "Soaked red, and dripping",
		tint = Color3.fromRGB(120, 0, 15), shell = 0.4, drip = Color3.fromRGB(140, 0, 15) },
}
-- What can be worn at once: one of each list.
Shared.STYLE_SLOTS = { trail = Shared.TRAILS, possess = Shared.POSSESS_FX, skin = Shared.GUN_SKINS }
Shared.COSMETIC_BY_ID = {}
for _, list in ipairs({ Shared.TRAILS, Shared.POSSESS_FX, Shared.GUN_SKINS }) do
	for _, c in ipairs(list) do Shared.COSMETIC_BY_ID[c.id] = c end
end
-- Puts a gun skin on one piece of a gun (its mesh, or one block of a gun built from blocks). The shell and the drips
-- go inside the piece, so they move and go with it.
function Shared.wearSkin(part, skin)
	if not skin then return end
	if skin.tint then
		local shell = part:Clone()
		shell:ClearAllChildren()
		shell.Name = "SkinShell"
		if shell:IsA("MeshPart") then shell.TextureID = "" end
		shell.Color = skin.tint
		shell.Material = Enum.Material.Neon
		shell.Transparency = skin.shell
		shell.Size = part.Size * 1.04
		shell.CFrame = part.CFrame
		shell.Massless = true
		shell.CanCollide, shell.CanQuery, shell.CanTouch, shell.CastShadow = false, false, false, false
		if not part.Anchored then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = part, shell
			weld.Parent = shell
		end
		shell.Parent = part
	else
		if part:IsA("MeshPart") then part.TextureID = "" end
		part.Color = skin.color
		part.Material = Enum.Material[skin.material]
	end
	if skin.drip then
		local drips = Instance.new("ParticleEmitter")
		drips.Name = "SkinDrips"
		drips.Texture = "rbxasset://textures/particles/smoke_main.dds"
		drips.Color = ColorSequence.new(skin.drip)
		drips.LightEmission = 0
		drips.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.12) })
		drips.Squash = NumberSequence.new(0.9) -- (drawn tall, like a falling drop)
		drips.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0), NumberSequenceKeypoint.new(1, 1) })
		drips.Lifetime = NumberRange.new(0.5, 0.8)
		drips.Rate = 10
		drips.Speed = NumberRange.new(0, 0.5)
		drips.Acceleration = Vector3.new(0, -30, 0)
		drips.EmissionDirection = Enum.NormalId.Bottom
		drips.Shape = Enum.ParticleEmitterShape.Box
		drips.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		drips.Parent = part
	end
end

-- Music: the lobby's track, a hype track for each floor and one for each boss fight. All are licensed APM Music tracks
-- from the Creator Store; to swap one, change its id.
Shared.MUSIC = {
	lobby = { id = 9043602056, volume = 0.22 }, -- "Ghost Ship": spooky, swashbuckling gothic orchestra
	floors = {
		{ id = 9045744403, volume = 0.32 }, -- The Crypt: "Night on the Bare Mountain", orchestra and rock
		{ id = 9046503137, volume = 0.32 }, -- The Hollow Cathedral: "Imminent Closure", organ into driving strings and brass
		{ id = 1839889717, volume = 0.32 }, -- The Starlit Observatory: "Get Ahead", otherworldly electronica
		{ id = 9041776401, volume = 0.32 }, -- The Clockwork Belfry: "Pulsating Countdown" (picked by its name: a countdown pulse)
		{ id = 1839889717, volume = 0.32 }, -- The Dawnlit Garden: TEMPORARY, the Observatory's "Get Ahead" until it has a track of its own
	},
	bosses = {
		keeper = { id = 9045953483, volume = 0.38 }, -- "Last Man Standing": huge trailer orchestra and choir
		bell = { id = 9042559426, volume = 0.38 }, -- "Destiny War": menacing horns and big percussion
		eclipse = { id = 9043171470, volume = 0.38 }, -- "Edge Of Extinction": pulsing synths into orchestra and choir
		automaton = { id = 9040111018, volume = 0.38 }, -- "Large Scale Maneuvers": an imposing, martial drum theme
		heartwood = { id = 9045953483, volume = 0.38 }, -- TEMPORARY: the Keeper's "Last Man Standing" until it has a track of its own
	},
}

return Shared
