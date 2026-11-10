# Floor 5 plan: The Dawnlit Garden

Written by Dana, 2026-11-10, for the team to build on a branch while the user is away. Binding rules are in
`BACKLOG.md`, "The big job in progress". Every number about the existing game has a file and line. `GShared.lua` was
being edited while I read it (lines after about 822 moved down by 6), so the GShared line numbers here are from my
last read. `GShared.lua` means `src/ReplicatedStorage/GShared.lua`. Server parts are in `src/ServerScriptService/Server/`.

**In short:** a sunlit, overgrown roof garden at the top of the spire. It has 13 rooms (floor 4 has 11) and three
enemies of its own. **The Hedgewarden** is the mini boss: a fight with few bullets, where you dodge its lunges, hit
its back, and can end the fight by possessing it. **The Heartwood** is the final boss: a tree that never moves and
fires curtains of bullets. Four guns go with the floor: one swaps you with an enemy, one reloads only from near
misses, one drags enemies into a knot, and one lets you pick your next body and jump straight into it.

---

## 1. Theme

| Option | What it is | Verdict |
|---|---|---|
| **The Ashen Furnace** | The spire's soul-furnace: iron grates, red coals, chains, ash falling. | Too close to what we have. The Belfry is already metal and amber, the Crypt is already candlelit, and the lobby already has a Soul Forge. |
| **The Storm Crown** | Open battlements in a thunderstorm: rain, lightning flashes, broken banners. | A different mood, but its night-blue sky is the Observatory's colour, and lightning is already the Storm Coil's thing (`GShared.lua:96`). |
| **The Dawnlit Garden** (pick) | The roof of the spire, open to the first daylight in the game. Terraces of pale stone are swallowed by clipped hedges, white roses and roots. Petals drift on the wind. In the middle of the top terrace grows the Heartwood, whose roots run down through every floor. | **Picked.** |

Why the garden is the most different from the four floors we have:
- **Look.** Every floor so far is enclosed and dark: green-black stone (Crypt), gold and stone (Cathedral), navy and
  brass (Observatory), amber and wood (Belfry). The garden is the only one in daylight, in pale green, white and rose.
  It's grown things rather than built things.
- **Mood.** The other floors are dread. The garden is eerie calm, which suits an ending: the climb is over and the
  question is what the spire was for.
- **Play.** The cover is living hedge, and the enemies' bullets hang in the air like drifting seeds and petals. That
  look comes from the "hang" bullets we already have (Cuckoo, `GShared.lua:129`; `Enemies.lua:799`), so it costs no new
  bullet code.
- **Cost.** Clipped hedges are boxes and balls. The Blender pipeline already builds shapes like that by script
  (`gunkit` `box`/`cyl`, and the `LEAF` material in `art/blender/cuckoo.py:18`), so the floor's art is cheap.
- **Story.** The spire collected the dead and fed them to the tree at its top. The bosses below kept climbers away
  from it. Beating it lets the souls go. That gives the new ending a reason to exist.

Names are generic words (garden, hedge, thistle, heartwood). I avoided "Pale Garden" on purpose, because it's a
known biome name in another game.

---

## 2. The floor

Floor 5 sits at x = 4000. The floors are 1000 apart (`GShared.lua:337,370,405`), and `Shared.floorAt` handles a 5th
floor without changes (`GShared.lua:500-502`). Enemy health on the floor is ×1.6, continuing 1 / 1.15 / 1.3 / 1.45
(`GShared.lua:336,337,370,405`).

The layout keeps floor 4's proven grid for the first two rows (`GShared.lua:406-436`). That way door spacing, the
secret-room spots and the stars positions are already known to work. Two new rooms go on the north end: the mini
boss's **Hedge Court** and the **Long Pergola**. That makes **13 rooms against floor 4's 11**: 7 fight rooms against
6, and 2 secrets against 1.

| id | Name | Centre (x, z) | Size w×d | Kind | Purpose |
|---|---|---|---|---|---|
| start | Stairwell Landing | 0, 0 | 44×44 | landing | Heal, a card, the merchant. First daylight. |
| terrace | Rose Terrace | 0, -100 | 70×56 | fight (tier 1) | The first fight. Sundial. |
| topiary | Topiary Walk | -110, -100 | 64×64 | fight (tier 1) | Hedge statues of the four old bosses, and the flowerbed secret (W wall). |
| glasshouse | The Glasshouse | 110, -100 | 64×56 | fight (tier 1) | Soul-flowers with labels. Unlocks the Potting Shed. |
| armory | Potting Shed | 190, -100 | 36×36 | armory, lockedBy glasshouse | One of the floor-5 guns (automatic, `Runs.lua:188-195`). |
| fountain | Fountain Court | 0, -220 | 72×72 | fight (tier 2) | The hub. The wishing fountain sits in the middle (fixed 9). |
| mourning | Mourners' Garden | -110, -220 | 64×64 | fight (tier 2) | Veiled statues. The cracked wall (W) leads to the shrine. |
| reliquary | Gardener's Lodge | 110, -220 | 40×40 | chest | The chest and the gardener's journal. |
| hedgecourt | The Hedge Court | 0, -335 | 80×76 | fight, `mini = "warden"` | **The mini boss.** Fight 6 of 7, on the only path to the boss. |
| pergola | The Long Pergola | 0, -450 | 48×88 | fight (tier 3) | The last fight. Floor mosaics of each floor. |
| crypt | The Crown | 0, -600 | 104×100 | boss | The Heartwood. |
| shrine | Bramble Shrine | -186, -220 | 26×26 | secret | Behind the Mourners' cracked wall. The normal shrine. |
| vault | Seed Vault | -186, -100 | 24×24 | secret | Behind the Topiary hedge. The normal vault loot. |

The gaps between rooms stay between 33 and 56 studs, which is within floor 4's range: Fountain to Hedge Court 41,
Hedge Court to Pergola 33, Pergola to Crown 56. The secret rooms sit exactly where floor 3 put its own
(`GShared.lua:386-387`).

The path: Landing → Rose Terrace → (side rooms) → Fountain Court → **Hedge Court (mini boss)** → Long Pergola → The
Crown. The mini boss can't be skipped: it is the only door north.

In GShared's own shape (Mason copies this into `Shared.FLOORS` after the Belfry entry at `GShared.lua:437`):

```lua
-- The Dawnlit Garden, the top of the spire: a roof garden open to the dawn, all clipped hedge, white roses and roots.
{ name = "The Dawnlit Garden", x = 4000, hp = 1.6, boss = "heartwood",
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
		-- (The mini boss's room: one wave, the Hedgewarden alone. See Shared.remix.)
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
```

Layouts (`Shared.LAYOUTS`). Most are copies of floor 3 and 4 rooms of the same size, because those already keep the
secrets clear:
- `topiary` = a copy of `orrery` (`GShared.lua:579-584`). Its stars sit clear of those pillars.
- `mourning` = `garden` (`:597-602`).
- `terrace` = `gearhall` (`:610-615`).
- `glasshouse` = `workshop` (`:622-627`).
- `fountain` = `escapement` (`:628-633`).
- `pergola` = `clockface` (`:640-645`).
- `hedgecourt` is new: an open duelling ground with low hedges the Hedgewarden's lunge stops against
  (`clampToRoom`, `Enemies.lua:143-175`):
  `{ { -22, 0 }, { 22, 0 } }`, `{ { 0, -20, 5 }, { 0, 20, 5 } }`, `{ { -20, -18 }, { 20, 18 } }`,
  `{ { -24, -20 }, { 24, -20 }, { 0, 22 } }`.

`ROOM_TIER` (`GShared.lua:646`) gets: `terrace = 1, topiary = 1, glasshouse = 1, fountain = 2, mourning = 2, hedgecourt = 3, pergola = 3`.
The test needs a tier for every fight room (`tests/run.luau:240-241`), even though the mini room doesn't draw from
the pool.

Waves (`Shared.FLOORS[5].waves`). These are slightly bigger than floor 4's (`GShared.lua:662-666`), with guests from
below:
- Tier 1: `{thistle=3}`, `{thistle=2, mourner=1}`, `{thornback=1, thistle=2}`, `{mourner=2, cogling=1}`, `{thistle=2, cuckoo=1}`
- Tier 2: `{thornback=1, thistle=3}`, `{mourner=2, thistle=2}`, `{thornback=2, mourner=1}`, `{thistle=3, seer=1}`, `{mourner=1, soldier=1, thistle=1}`, `{thornback=1, gargoyle=2}`
- Tier 3: `{thornback=2, mourner=2}`, `{thistle=4, thornback=1}`, `{mourner=3, thistle=2}`, `{bulwark=1, mourner=2, thistle=1}`, `{thornback=2, soldier=1}`, `{golem=1, thornback=1, thistle=2}`

**The mini boss room needs four guards.** The current code would get each of these wrong:
1. **`Shared.remix`** (`GShared.lua:674-700`) rolls two pool waves for every fight room. For a room with `mini`, it
   should set `waves = { { [room.mini] = 1 } }`. It should also leave that room out of the random card-room draw
   (`:689-698`) and always set `r.cardRooms[room.id] = true`. The card-room test (`tests/run.luau:479-493`) then needs
   updating.
2. **`nextWave`** multiplies each count by the tier's `count` and adds a random fraction (`GServer.server.lua:691`).
   On Nightmare (`count = 1.5`, `GShared.lua:1263`) that would spawn **two Hedgewardens** half the time. A `mini`
   enemy must always be exactly 1.
3. **Golden rolls** skip only `def.boss` (`Enemies.lua:105`). Add `not def.mini`.
4. **The boss bar.** On spawn, set `BossName`, `BossMax` and `BossHP` the way `startBoss` does
   (`GServer.server.lua:723-725`). Clear them when it dies or is possessed. `Runs.lua:62` only clears them for
   `def.boss`. Also call `markSeen` when it's killed, because only possessing it adds it to the Bestiary today
   (`Guns.lua:536`; kills only count for `def.boss`, `Runs.lua:85`).

It must **not** be `boss = true`. Any `def.boss` death ends the floor and raises the stairs (`Runs.lua:51-79`).

---

## 3. Enemies

Fields as in `Shared.ENEMIES` (`GShared.lua:245-288`). For comparison, floor 4's enemies: Cogling hp 10, speed 11;
Cuckoo 13, 6; Windup Soldier 22, 7 (`GShared.lua:280,282,285`). Souls follow the 2/3/4 pattern (`GShared.lua:740`).

| id | Name | Look | hp | radius | speed | bodyHP | decay | walk | attack | souls |
|---|---|---|---|---|---|---|---|---|---|---|
| thistle | Thistle | A white dandelion clock on spindly stalk legs, seeds trembling | 11 | 1.3 | 10 | 6 | 0.3 | 21 | thistle | 2 |
| thornback | Thornback | A boar-sized ball of bramble with a mossy snout, thorns bristling | 26 | 2.2 | 6 | 11 | 0.3 | 16 | thornback | 4 |
| mourner | Mourner | A veiled stone garden statue, hands over its face, tears of light | 16 | 1.7 | 5 | 8 | 0.3 | 17 | mourner | 3 |

All three have `floor = 5`. Death sounds (`Shared.DEATH_SOUNDS`, `GShared.lua:906`): thistle "Ghost", thornback
"Ghoul", mourner "Stone".

**Thistle** (cannon fodder):
- **What it does to you.** It darts to a spot 10 to 17 studs from you and trembles for 0.55 s. Then it puffs a ring
  of 10 seeds that hang frozen for 0.45 s and drift outward at speed 14. Each puff turns the ring by 18°, so the gaps
  move. It rests 0.6 to 1.1 s, then darts again.
- **Code: reuses, with a short new branch.** The darting is the Star Wisp's (`Enemies.lua:612-640`). The ring is the
  Wick's (`:355-361`). The hanging start is the Cuckoo's `hang` argument to `enemyShot` (`:186-194`, used at `:799`).
  No new bullet code.
- **Possessed.** Attack `thistle` = `{ name = "Seed puff", cooldown = 0.5, speed = 55, damage = 2.5, radius = 0.5, ring = 8, hang = 0.2, blink = true }`.
  You fire a ring that hangs a moment, and **your roll becomes a blink**. That reuses the Banshee's `blink`
  (`GShared.lua:117`) and the body-shot `hang` (`Guns.lua:430`). It's a cheap, fast body that teaches the blink.

**Thornback** (bruiser):
- **What it does to you.** It walks at you. Within 30 studs it winds up for 0.6 s, then charges for 0.5 s at 40, as
  the Grave Brute does (`Enemies.lua:363-401`). During the charge it drops a pair of thorns every 0.1 s, aimed at ±90°
  to its path. They hang for 0.8 s, then fly out sideways at speed 13: a corridor of thorns that bursts open behind
  it (about 10 bullets). At the end of the charge it fires 3 shots at −12°, 0° and +12°, speed 24 (the Brute fires 5,
  `:388`). Then it rests 1.2 s.
- **Code: reuses, with a small change.** It's the Brute's branch plus thorn drops through `enemyShot` with `hang`.
- **Possessed.** Attack `thornback` = `{ name = "Bramble shot", cooldown = 0.55, speed = 72, damage = 3.5, radius = 0.55, angles = { -12, 0, 12 }, shield = true }`.
  A tough body with a **front shield**, reusing the knight's `shield` (`GShared.lua:119`; bodies block bullets from
  the front at `GServer.server.lua:1104`).

**Mourner** (artillery):
- **What it does to you.** It keeps 14 to 24 studs away, as the Bomb Digger does (`Enemies.lua:404`). Every 3.0 to
  3.6 s it kneels for 0.6 s (the `windup` effect), then lobs 3 tears with a 1.2 s flight. One lands where you'll be
  (the Digger's half-second lead, `:410`). The other two land 7 studs to either side, across its line to you. Each
  tear bursts into the usual ring of 8 (`lobBomb`, `:288-307`), so 24 bullets in a fan you have to read. Every third
  time, after weeping, it covers its face and **turns to stone for 1.2 s**: shots bounce off, like a Gargoyle
  (`:508-517`, `damageEnemy` `:229-236`).
- **Code: reuses.** Digger positioning, `lobBomb`, and the Gargoyle's `stone` flag. A new branch of about 30 lines.
- **Possessed.** Attack `mourner` = `{ name = "Tears", cooldown = 0.85, lob = true, range = 32, flight = 0.7, damage = 6, blast = 5.5, radius = 0.7, angles = { 0 } }`.
  You lob over cover. That's the Digger's attack shape (`GShared.lua:115`: 0.85, 34, 0.65, 7, 6.5), a little weaker.

Add all three to `POSSESSABLE` (`GShared.lua:19`), `COLLECTION` with their `_golden` entries (`:857`),
`BESTIARY_KINDS` (`:916`) and `SOULS` (`:740`). Give them block stand-ins in `LOOKS`, as floor 4 had until its models
came in (`GServer.server.lua:329-349`).

Honest note: none of these three is a new kind of enemy. Each is a fresh combination of moves we already have, and
that is why they're cheap. The new *play* on this floor comes from the two bosses and the guns.

---

## 4. The mini boss and the final boss

### How their health scales (checked)

Health = `def.hp × (1 + 0.35 × (players − 1)) × floor hp × tier hp` (`Enemies.lua:93-97`). The tier multipliers are
1 / 1.35 / 1.75 (`GShared.lua:1259-1264`). The bosses' own `hp` goes 240, 300, 340, 380 (`GShared.lua:259,268,277,287`),
so the next step is **420**.

| | def hp | Normal (solo) | Hard (solo) | Nightmare (solo) | ×2 players | ×4 players |
|---|---|---|---|---|---|---|
| Grand Automaton (for reference) | 380 | 551 | 744 | 964 | ×1.35 | ×2.05 |
| The Hedgewarden (mini) | 160 | 256 | 346 | 448 | ×1.35 | ×2.05 |
| The Heartwood | 420 | 672 | 907 | 1176 | ×1.35 | ×2.05 |

On Normal solo, the Hedgewarden has about the Crypt Keeper's health (240, `GShared.lua:259`).

### The Hedgewarden (mini boss): a duel

`ENEMIES.warden = { floor = 5, name = "The Hedgewarden", mini = true, hp = 160, radius = 3.2, speed = 8, bodyHP = 18, decay = 0.3, walk = 15, attack = "warden", shield = 0.2, color = Color3.fromRGB(80, 130, 70) }`
- **Look.** A hulking knight grown from clipped hedge, taller than a Brute. A rusted helm sits on top, a pair of
  garden shears as long as it is tall is in its hands, and a caged soul-lantern glows in its chest.
- **Souls.** 30.
- **Code: needs new code** (a new branch, about 120 lines), built on reused parts: the Brute's charge, the shield,
  `fx` warnings and the `hang` bullets.

**What kind of fight it is.** It's a duel of movement and timing, with few bullets. It **guards its front**: with
`shield = 0.2`, 80% of front damage is blocked, using the Shield Knight rule (`GServer.server.lua:1040-1045`; the
Knight lets 35% through, `GShared.lua:255`). It **hunts you** across the room. Each time it lunges, its back is open,
and the fight **ends with the game's hook**: at 40% it kneels and can be possessed.

Patterns, in a loop (`lunge`, `lunge`, `clip`, `lunge`, `hedgerow`, then repeat):

| Pattern | Exactly what happens |
|---|---|
| **Lunge** | It faces you. A lunge line warns for 0.7 s (the Seer's `beamwarn`, length 30, `Enemies.lua:685`) and the `windup` effect plays. Then it lunges for 0.45 s at 42 studs/s (about 19 studs) in that fixed direction, hurting anyone it touches by 1 (`contactDamage`, `:276-284`). At the end the shears snap: 7 bullets 12° apart, speed 22, aimed at you. **Then it's stuck for 1.4 s**, shears in the ground: `e.guardDown = true`, so the shield is off and every side takes full damage. A pillar stops the lunge short, which also means it's stuck. |
| **Clip** | It plants its feet and swings the shears through one full turn in 1.6 s, firing 2 bullets every 0.07 s from the blade tips, on opposite sides, at speed 18. That's a two-armed spiral of about 46 bullets with wide gaps. Its guard turns with it, so its back passes you twice. |
| **Hedgerow** | It stabs the ground. Three rows of thorns appear across the full width of the room on its side, 8 studs apart. Each row is a bullet every 4 studs, with one 9-stud gap (a random spot, never in line with you). They hang for 0.8 s, then roll across the room at speed 10, the rows 0.6 s apart. That's about 3 × 17 bullets. You thread three moving hedges. |

- **Below 66% health.** Speed goes to 10, and its lunges come in threes.
- **At 40%** (weak, `GShared.lua:16`). It kneels, dazed for 2.5 s, or 7 s while anyone in the game hasn't possessed
  anything yet (`GShared.lua:17-18`; `Enemies.lua:252-272`). While dazed, its shield doesn't count
  (`GServer.server.lua:1040` checks `now >= e.dazedUntil`). Banner: **"The Hedgewarden kneels! Possess it!"**. If
  nobody possesses it, it rises and fights on with everything 25% faster until it dies.
- **Intro.** `fx("boss", "The Hedgewarden", "warden")` with the hint **"Its front is guarded. Dodge the lunge, then
  strike its back!"**. This needs a line in the client's `hints` table (`GClient.client.lua:2510-2516`).

**What beating it gives:**
- The room **always deals a card**. That's outside the 2 random card rooms (`GShared.lua:964`).
- **30 souls**, paid even when it's possessed (`Runs.lua:42-43`), and a **guaranteed heart** drop where it fell
  (`dropHeart`).
- **If you possess it, you keep its body.** That body is the attack
  `warden = { name = "Great shears", cooldown = 0.6, speed = 68, damage = 3, radius = 0.55, angles = { -24, -16, -8, 0, 8, 16, 24 }, life = 0.5, shield = true }`
  with a front shield. Its 18 body HP at 0.3 decay last about 60 s (body decay is per second,
  `GServer.server.lua:1237`), enough to carry it through the Long Pergola. Possessing a weak enemy already removes it
  and clears the room (`Guns.lua:515-541`, `Party.lua:682-692`), so no new code is needed for that part.

### The Heartwood (final boss): a stationary curtain fight

`ENEMIES.heartwood = { floor = 5, name = "The Heartwood", hp = 420, radius = 7, speed = 0, boss = true, color = Color3.fromRGB(200, 120, 255) }`
- **Look.** A vast white-barked tree with faint faces in its bark, roots spread across the terrace, and a canopy of
  pale blossom. In its trunk is a violet soul-heart, shuttered behind bark until the last phase.
- **Souls.** 100, following 25/40/60/80 (`GShared.lua:740`). Death sound "Bell" or a new "Wood" family.
- **Code: needs new code** (a new boss branch, about 150 lines). It reuses `lobBomb`, `beamwarn`, the `hang` bullets,
  the summons, and the boss bar. It spawns where every boss does (`GServer.server.lua:720`) and never moves:
  `speed = 0` makes `step` a no-op, and it still turns to face you.

**What kind of fight it is.** It's the opposite of the duel. It can't move, can't be possessed (`not e.def.boss` at
`Enemies.lua:252`), and has no front or back. The challenge is reading telegraphed curtains and using the four
pillars, and the adds it grows are bodies you're meant to steal.

Pattern cycle (`rootbreak` → `petalfall` → `seedfall`, with `bloom` added below 50% as the Automaton adds `midnight`,
`Enemies.lua:851`), with a 1.2 s rest between patterns:

| Pattern | Length | Exactly what happens |
|---|---|---|
| **Rootbreak** | 2.6 s | 3 roots at your angle −30°, 0° and +30°, starting 0.25 s apart. Each first shows a warning line for 0.9 s (`fx("beamwarn", pos, angle, 60, 0.9)`). Then along the line, from 8 to 60 studs out, every 4 studs (14 points), 2 bullets fly out at ±90° to the line at speed 12. That's 28 a root and 84 in all. Below 50%: 5 roots 22° apart, at speed 14. |
| **Petalfall** | 2.4 s | 3 waves, 0.6 s apart, each of 14 petals placed at random within 20 studs of you. Each petal **hangs for 0.9 s** (it shows where it is: that's the warning) and then rides the wind: every petal in a cast flies the same way, at speed 11 with curl `w = 0.3`. The wind turns 90° each cast (N, E, S, W). That's 42 bullets. You read the wind and step upwind of the petals. |
| **Seedfall** | 2.4 s | 6 seed pods lobbed one every 0.4 s (0.3 s below 50%). The first lands on you, the rest 5 to 14 studs off. Flight 1.1 s. Each bursts into the ring of 8 (`lobBomb`). This is the Eclipse's starfall in a new skin (`Enemies.lua:704-714`). |
| **Bloom** (below 50% only) | 3.2 s | A petal spiral: every 0.12 s, 5 bullets 72° apart at speed 17, curl alternating +0.5/−0.5 each volley, the spin turning 9° a volley. About 135 bullets. |

- **At 66%.** Banner **"The Heartwood wakes its garden!"**: 2 Thistles and 1 Mourner, using the Automaton's
  summoning code (`Enemies.lua:913-921`).
- **At 33%.** Banner **"The heart opens!"**: 1 Thornback and 2 Thistles. From then on the bark shutters open. It
  takes ×1.25 damage, the same kind of line as the Windup Soldier's ×1.6 (`Enemies.lua:238`). It also fires one root
  at you during every rest. Possessing the Thornback gives you a shielded body for the last phase, which is the
  intended play.
- **Intro hint** (`GClient.client.lua:2510-2516`): **"Roots break along the lines. Petals hang, then ride the
  wind!"**.
- **Ending.** The existing victory (`Runs.lua:74-75`), then the banner **"The Heartwood falls quiet. Every soul it
  held goes home."**. The client can add petals and rising souls. That's small and can wait.

**Beating it is the new end of the game. Almost no code is needed for that.** The run is won by the top floor's boss,
because `top = floor >= #Shared.FLOORS` (`Runs.lua:69`), and `tower.conquer` gives that tier's trophy and opens the
next tier (`Runs.lua:87`, `Party.lua:619-631`). Adding the 5th floor moves both up automatically. Unlocks are saved as
`seen["beat_" .. id]` (`Party.lua:622-623`) and are never taken away, so anyone who already has Hard or Nightmare
keeps it. Only the words change: the three `trophy` texts (`GShared.lua:1260,1262,1264`) and the comment
(`:1254`) still say "Beat the Grand Automaton". Change them to "Conquer the Spire on Normal/Hard/Nightmare". Don't
touch the tier ids.

---

## 5. Four guns

I checked them against every gun in `Shared.ATTACKS` (`GShared.lua:42-131`) and against the "what the armoury is
missing" list in `docs/GUN-REVIEW-2026-11-10.md:99-114`. Each one fills a gap from that list. **None of them needs an
extra button**, which matters most on phones: you aim and fire as normal.

| id | Name | What the player does that no gun asks of them | Closest existing gun, and the difference | Fills the gap (review line) |
|---|---|---|---|---|
| changeling | **Changeling** | **Shoots an enemy to trade places with it.** You move by firing. | No gun moves you (`GUN-REVIEW:111`). The nearest is the Bone Boomerang (`GShared.lua:51`), whose shot comes back to you; here *you* go out to where the shot landed. Outside guns, the Banshee body's blink (`:117`) moves you, but blindly and without picking a spot. | Moves you |
| hummingbird | **Hummingbird** | **Reloads only from near misses:** you have to let enemy bullets brush past you. | Lich's Lantern (`:67`) also turns enemy bullets into ammo, but it swallows them in front of you while you hold it open, which is safe. The Hummingbird leaves every bullet flying, and pays you only for being close to it without getting hit. | Self-risk |
| whirligig | **Whirligig** | **Plants a whirl that drags enemies into a knot**, setting up your other shots. | Holy Water Sprayer (`:83`, puddles `:202`) leaves an area that hurts what walks into it. The whirl pulls enemies in, and it doesn't touch bullets (the review says no fourth bullet-wiper, `:113`). | Pulling and grouping (sets up Storm Coil, Starcaller, Mortar, Rose Window) |
| graft | **Graftvine** | **Picks your next body:** you graft an enemy, then jump into it from across the room, or straight from the body you're leaving. | No gun touches possession (`GUN-REVIEW:102`). The nearest gun in spirit is the Crow Caller (`:65`), whose crows go after what you aim at, and it isn't close. Outside guns, the Long Reach card (`:939`) and the Possession Party twist (`:1205`) change range and threshold for *every* enemy all the time. Graftvine does it for one enemy you choose, and adds the leap. | Possession: "the biggest gap" |

### Numbers (the table's own fields; `floor = 5` on all four)

For comparison, the Pistol does 2 damage every 0.2 s, 10 a second (`GShared.lua:43`). The Second Hand and Gear
Grinder are at `:101-107`.

| id | cooldown | speed | damage | radius | angles | clip | reload | life | New field |
|---|---|---|---|---|---|---|---|---|---|
| changeling | 0.55 | 90 | 5 | 0.5 | {0} | 4 | 1.4 | — | `swap = { cooldown = 1.2, invuln = 0.5, daze = 0.8 }` |
| hummingbird | 0.14 | 100 | 3.2 | 0.4 | {0} | 12 | (none: see graze) | — | `graze = { radius = 3.2, trickle = 1.2, rangeTrickle = 0.25 }` |
| whirligig | 0.9 | 40 | 2 | 0.7 | {0} | 3 | 1.5 | 0.6 | `whirl = { radius = 10, pull = 9, life = 2.5, tick = 0.5, damage = 1.5, max = 2 }` |
| graft | 0.3 | 80 | 2.5 | 0.45 | {0} | 8 | 1.2 | — | `graft = { weakAt = 0.7, reach = 30, leap = true }` |

Each needs a `kick`, `shell`, `color` and `desc` like the others. Here are the descs:
- **Changeling:** "Hit an enemy to swap places with it"
- **Hummingbird:** "Never reloads. Let enemy bullets brush past you to refill it"
- **Whirligig:** "Plants a whirl that drags enemies together"
- **Graftvine:** "Graft an enemy, then possess it early and from afar"

**Changeling.** Needs new code (about 60 lines, server side in `Guns.lua`/GServer's player-bullet hit loop).
- On its first hit on a non-boss, non-`mini` enemy, the server swaps the shooter's root and the enemy's position. Both
  spots are already inside the room, and the enemy's is clamped (`clampToRoom`). The shooter gets 0.5 s of
  invulnerability (the same `invulnUntil` that possessing sets, `Guns.lua:541`), and the enemy is dazed for 0.8 s.
  There's at most one swap every 1.2 s.
- A boss or the Hedgewarden just takes damage. Teammates are never swapped, so it can't be used to grief.
- The server moving a player's root already works: `startFight` pulls players in that way
  (`GServer.server.lua:739-744`).
- Damage is 9.1 a second, deliberately low: the value is in where it puts you.
- **Touch, controller and mouse:** just fire. **Firing Range:** dummies don't move, so on your own screen you're moved
  beside the dummy you hit.

**Hummingbird.** Needs new code (about 70 lines).
- It has no reload. Each enemy bullet that comes within 3.2 studs of you without hitting you adds 1 shot, up to the
  clip, counted once per bullet. The server works it out from its own bullet paths (`special.pathGap`,
  `Enemies.lua:219-225`), never from the player's screen. Rolling through a bullet counts, so the roll becomes the way
  to reload. A trickle of 1 shot every 1.2 s means a quiet room never leaves you empty.
- Pressing reload shows **"Graze bullets to refill!"**.
- Damage: 22.9 a second while it has shots. On the trickle alone it's 2.7 a second, so you have to play close.
- **Touch, controller and mouse:** no extra input. A faint ring of the graze radius around you and a clip that fills
  on each graze show it working. **Firing Range:** there are no enemy bullets, so the trickle is 0.25 s there, with a
  line under the gun: **"In a run it only refills from near misses."**

**Whirligig.** Needs new code (about 80 lines).
- The seed flies for 0.6 s (24 studs) or until it hits something, then becomes a whirl for 2.5 s. Every non-boss,
  non-`mini` enemy within 10 studs is pulled toward its middle at 9 studs/s (through `clampToRoom`, so never through
  walls), stopping 1.5 studs short. It ticks 1.5 damage every 0.5 s. You can have at most 2 whirls.
- It doesn't affect bullets. It's damage-light on purpose; it's a setup gun.
- **Touch, controller and mouse:** just fire. **Firing Range:** the whirl shows and ticks; the dummies don't move.

**Graftvine.** Needs new code (about 90 lines). This is the strongest of the four and the one I'm most sure is worth
it.
- The first enemy a shot hits is grafted, and a sprouting vine marks it. Each player has one graft at a time; a new
  hit moves it. Bosses and the Hedgewarden can't be grafted.
- A grafted enemy turns weak at 70% health instead of 40%. That's a new check beside `Enemies.lua:252`; once weak,
  it's weak for everyone, as normal.
- The grafter can possess it from up to 30 studs instead of 9 plus its size (`GShared.lua:28`, `Guns.lua:518`).
- **The leap.** When the grafter leaves a body (`G.eject`, `GServer.server.lua:475`) or the body wears out, and the
  graft qualifies, they jump straight into the graft. That's the existing possess path, called from eject.
- Damage: 8.3 a second, the price of the possession power.
- **Touch, controller and mouse:** the existing possess button. The phone's possess button is already on screen; its
  reach is just longer for your graft. The vine is drawn as a beam from you to the graft, so you can see who you've
  marked. **Firing Range:** the graft mark shows on a dummy (dummies can't be possessed).

**Prices** (`Shared.GUN_SHOP`, `GShared.lua:742-765`). The floor tiers so far: floor 2 sells for 60 to 75
(`:754-757`), floor 3 for 80 to 90 (`:759-761`), and floor 4 for 85 and 95 (`:763-764`). Floor 5 continues the curve:
**Whirligig 100, Hummingbird 105, Changeling 110, Graftvine 115.**
- They're found in the Potting Shed. The Armory on a floor with its own guns always offers one of them
  (`Runs.lua:188-195`).
- **Don't** add them to `DAILY_GUNS`. The comment there says to add only at a rollover, and higher floors' guns stay a
  surprise (`GShared.lua:1238-1242`).
- `Shared.rangeGun` (`:1196`) shuts out guns the Range can't draw. All four must be drawn there, so none of them
  should be marked `lob`, `lantern` or `crow`.

The ones I dropped, in case one of these four fails its playtest: a **Briar Line** (seeds that stick, with thorn
vines between them; too close to Revenant Blades, `GShared.lua:68-74`) and a **Gale Fan** (a shove into walls;
it spreads enemies out, which works against the guns that want them bunched).

---

## 6. Things worth stopping for

**The camera looks straight down.** So words on a wall can't be read. Every message is either laid in the floor
large, or shown by a prompt.

**The interactive ones** reuse the Clockwork clue's "Read" prompt (`Secrets.lua:159-171`): a `ProximityPrompt`
(F key; Roblox gives it the X button on a controller and a tap target on a phone by itself),
`RequiresLineOfSight = false` and `MaxActivationDistance = 7`. They're listed in a new `Shared.LORE` table:
`{ id, room, at, title, lines | pages | fortunes }`, with a test that every room exists. `tower.buildLore()` in
`Secrets.lua` builds them.

**Keeping players safe while they read:**
- A prompt in a fight room is **disabled until that room is cleared**. Its part carries the room id, and `clearRoom`
  (`Cards.lua:155`) turns it on. The landing, the Lodge, the Shed and the secret rooms have no fights.
- The words show in a **new small "read" card**. The existing toast lasts only 1.4 s (`GClient.client.lua:2620-2621`),
  too short to read, and the room-name toast overwrites it (`BACKLOG.md` 5b). The card stays 6 s, or until you move 8
  studs away, get hurt, or a fight starts. Nothing pauses, and it shows only on the reader's screen. Three lines at
  most, so it fits a landscape phone. Nico checks it.

| # | Room | What you see | Interactive? | The exact words |
|---|---|---|---|---|
| 1 | Stairwell Landing | Daylight falls through the doorway north: the first sky in the spire. Words are cut into the top step. | **Yes.** "Read", object "The last step" | **WHAT CLIMBS THE SPIRE FEEDS THE SPIRE.** / **WHAT REACHES THE TOP MAY YET GO HOME.** |
| 2 | Rose Terrace | A sundial in the floor. Its shadow always points north, toward the Crown, whatever the light. Words are laid in its rim in the floor, big enough to read from above. | No (look) | Ring text: **I COUNT ONLY THE HOURS THAT BLOOM** |
| 3 | Topiary Walk | Four hedges clipped into the shapes of the Crypt Keeper, the Great Bell, the Eclipse and the Grand Automaton, the bosses you beat on the way up. There's a gardener's slate on a post, and three wilted flowerbeds in the floor (the secret). | **Yes.** Slate: "Read", object "Gardener's slate" | **Three beds he never let go dry.** / **Stand in each, and the hedge will let you through.** |
| 4 | The Glasshouse | Rows of pale flowers in glass cases, each with a faint soul-light inside, and a brass label on each case. | **Yes.** "Read label". Each press shows the next label, 6 in turn | 1. **No. 1,206: a Bonehead of the Crypt. Rattles when watered.** / 2. **No. 2,840: a Chorister of the Hollow Cathedral. Still humming.** / 3. **No. 3,311: a Star Wisp. Keep out of moonlight.** / 4. **No. 4,019: a Windup Soldier. Wilts when its spring runs down.** / 5. **No. 4,108: a climber. Name unknown. Reached the fourth floor.** / 6. **(Blank. Kept for the next one up the stairs.)** |
| 5 | Potting Shed | A tool wall with chalk outlines. One huge outline is empty: the shears. Chalk words on the floor beneath it. | No (look) | **SHEARS: LENT TO THE WARDEN. NEVER RETURNED.** (a hint at the mini boss) |
| 6 | Fountain Court | A fountain with a statue of a hooded figure holding a sapling up to the sky. | **Yes.** "Make a wish", object "The fountain". Once per player per run: a random line of the six. Free (no souls, so nothing to exploit) | Shown as **"You lean over the water. It whispers:"** and then one of: **"When the petals hang still, the wind is about to turn."** / **"Roots run under the ground before they break it. Watch the lines."** / **"The tree cannot walk. Do not stand where it is looking."** / **"What the garden wakes, you may wear."** / **"The Warden guards its front. Nothing guards its back."** / **"The heart opens last. Strike it then."** (each one is a real tip for a boss) |
| 7 | Mourners' Garden | Rows of veiled statues, all facing north toward the Crown, except one, which faces the west wall. The wall behind it is split by brambles. | No (look; the statue is the hint) | The cracked wall's hint, shown when it's shot (it reuses `Hint`, `Secrets.lua:90`): **"Brambles have split this wall... a ward or a blast might clear it."** |
| 8 | Gardener's Lodge | A desk with an open journal by the chest. | **Yes.** "Read". Each press turns the page, 3 pages | p1: **"Day 1. I planted it at the top, where the dead pass by. A tree to hold them a while. Only a while."** / p2: **"Day 900. It will not let them go. The bell, the stars, the clocks below: all set to keep climbers away from it."** / p3: **"Last page. I gave the Warden my shears. If you read this, it failed. Empty the heart. Let them go home."** |
| 9 | The Hedge Court | A hedge on the north side is half clipped into the shape of a climber holding a gun, as if the Warden had been expecting you. After the fight, the Warden's chest-lantern lies in the grass, still glowing (unless you're wearing it). | No (look) | none |
| 10 | The Long Pergola | Five mosaics set in the path, one after another: a skull (Crypt), a bell (Cathedral), a moon (Observatory), a clock (Belfry), and an unfinished fifth: a bare tree, its last tiles missing. | **Yes.** "Look closer", object "Unfinished mosaic" | **The last tiles are missing.** / **Scratched beside them: IT CANNOT BE CUT DOWN. IT CAN ONLY BE EMPTIED.** |
| 11 | The Crown | Before the fight, faces in the Heartwood's bark. After it, the whole canopy bursts into blossom and souls rise out of it. | No (look) | The victory banner (part 4) |
| 12 | Bramble Shrine | The normal shrine altar, wound in roses. | No (it uses the shrine's own prompt) | none (the shrine's own text) |
| 13 | Seed Vault | Seed drawers. Words in the floor. | No (look) | **FOR NEXT SPRING** |

That's **11 of 13 rooms** with something to look at (the two secret rooms only have their usual dressing), and **6
interactive** pieces (1, 3, 4, 6, 8, 10).

What they reward:
- **Hints for a boss:** 5, 6, 10.
- **The spire's story:** 1, 4, 8, 10.
- **Something hidden:** 3 and 7 point at the two secrets.
- **Regulars:** the topiaries and the labels refer back to the floors they've played.

**The secrets** reuse the existing kinds (`GShared.lua:465-472`):
```lua
{ id = "thorns", kind = "crack", room = "mourning5", side = "W", to = "shrine5" },
{ id = "beds", kind = "stars", room = "topiary5", side = "W", to = "vault5",
	stars = { Vector3.new(-12, 0, -26), Vector3.new(26, 0, -12), Vector3.new(-26, 0, 12) } },
```
- The bed spots are floor 3's star spots (`GShared.lua:469`), already clear of the copied layouts.
- `Secrets.lua:110-132` gets a floor-5 look: a flowerbed instead of a brass star ring, with the panel a hedge that
  parts.
- The message at `:384` reads **"A flowerbed blooms (n of 3)"** on floor 5.
- The crack gets the bramble `Hint` beside the glass one (`:83-92`). The opening code is unchanged.

---

## 7. Art list for Clay

I couldn't find floor 4's enemy triangle counts in the repo. Only the bullets are logged (`art/export/bullets/layers.txt`:
the Second Hand's bullet is 596 + 12 + 44, `:82-84`; the gear's 548 + 124 + 124 + 60, `:87-90`). The budgets below are
my estimate. Clay should compare them with what `cuckoo.py` and `automaton.py` actually export, and keep every mesh
under Roblox's per-mesh limit (I believe 20,000 triangles; check this).

**Nothing on this list blocks play.** Enemies fall back to block `LOOKS` (`GServer.server.lua:351-379`), guns to
`GUN_LOOKS` (`Hearts.lua:233-236`), and the floor builder uses plain parts when a kit piece is missing (as
`Builders/Clockwork.lua:3-5` does). Mason must make the stand-ins. **"Needed before publish"** marks what would make
the floor read wrongly or look broken to players if left as blocks.

| Model | One-line look | Budget (tris) | Needed before publish? |
|---|---|---|---|
| Thistle | A dandelion clock on stalk legs, white seed puff on top (what the camera sees) | ≤ 4k | Yes |
| Thornback | A bramble ball boar, a mossy snout, thorns, short legs (Body/Head/Legs pieces like `cuckoo.py:5`) | ≤ 6k | Yes |
| Mourner | A veiled stone statue, hands over its face, glowing tears; plus a static "asleep" copy for room 7 | ≤ 5k | Yes |
| The Hedgewarden | A hedge-grown knight, rusted helm, huge shears (a separate Arm piece so they swing), a chest lantern | ≤ 10k | **Yes.** Its front and back must be readable from above (helm and lantern at the front, bare hedge at the back), or the duel doesn't work |
| The Heartwood | A white tree with a bark face, a violet heart behind bark shutters (separate pieces that open), a blossom canopy | ≤ 20k, split into pieces | **Yes.** The heart opening at 33% has to be visible |
| Changeling (gun) | A pale-wood hand crossbow with a seed bolt | ≤ 3k | No |
| Hummingbird (gun) | A slim needle pistol shaped like a hummingbird, beak barrel, wings as the grip guard | ≤ 3k | No |
| Whirligig (gun) | A hand-crank seed launcher with a maple-seed rotor on top that spins | ≤ 3k | No |
| Graftvine (gun) | A brass grafting gun with a coiled vine magazine and a knife-like muzzle | ≤ 3k | No |
| Bullets ×4 + forms | A seed bolt; a needle; a maple seed plus the whirl ring; a vine sprout plus the graft mark (in `bullets.py`'s layered style) | ≤ 700 each layer | No |
| `garden_kit.py` room pieces | Clipped hedge block (3 sizes), hedge pillar (`PillarTemplate5`, `GServer.server.lua:655`), stone balustrade, flagstone tile, rose bush, pergola arch and beam, glasshouse frame panel, lantern post, root tangle | ≤ 2k each | Hedge pillar yes (it's the floor's cover); the rest no |
| Fountain with hooded statue | The Fountain Court's middle (fixed, 9 across) | ≤ 6k | No |
| Sundial (floor ring with text) | A flat bronze dial with rim lettering | ≤ 2k | No |
| 4 boss topiaries | Hedge versions of the Keeper, Bell, Eclipse and Automaton silhouettes | ≤ 3k each | No |
| Climber topiary | A half-clipped hedge person holding a gun | ≤ 3k | No |
| Flowerbed (secret) | A wilted bed that blooms (two states) | ≤ 1.5k | No |
| Slate on post, desk and journal, specimen case with label, tool wall with outlines, seed drawers | The prompt props | ≤ 1.5k each | No |
| 5 pergola mosaics | Flat images (skull, bell, moon, clock, unfinished tree), rendered by script | images | No (the user must upload them) |

---

## 8. Build order and cost

Mason builds in this order. The floor is playable from step 3.

| Step | What | Size | Tables and files touched |
|---|---|---|---|
| 1 | Floor data: the `FLOORS[5]` block above, LAYOUTS, ROOM_TIER, waves. Thistle only at first (every wave = thistles plus guests). SOULS, ENEMIES, ATTACKS, POSSESSABLE, COLLECTION, BESTIARY_KINDS, DEATH_SOUNDS. `MUSIC.floors[5]`, using an existing track id for now, because the test needs one per floor (`tests/run.luau:320`). Tests. | Small | `GShared.lua`, `tests/run.luau` |
| 2 | The map builder `Builders/Garden.lua`, modelled on `Builders/Clockwork.lua` (plain-part stand-ins). Then run Doors and Atmosphere for the new floor. A floor-5 daylight preset beside the lobby/dungeon lighting switch (`GClient.client.lua:6004-6011`). | Large | `src/ServerStorage/Builders/Garden.lua`, `Doors.lua`, `Atmosphere.lua`, `GClient.client.lua` |
| 3 | The Thistle behaviour and its stand-in look. **Playable: landing to boss door.** | Small | `Enemies.lua`, `GServer.server.lua` (LOOKS) |
| 4 | The Heartwood: its boss branch, summons, heart phase, intro hint, victory line, trophy texts. **Playable: landing to the end of the game.** | Medium | `Enemies.lua`, `GServer.server.lua`, `GClient.client.lua` (hints), `GShared.lua:1254-1264` |
| 5 | Thornback and Mourner, then the real waves. | Small | `Enemies.lua`, `GShared.lua` |
| 6 | The mini boss: the `mini` rules (remix waves and card, count of exactly 1, no golden, boss bar, markSeen), the Hedgewarden branch, `guardDown`, its body. | Medium-large | `GShared.lua` (remix), `GServer.server.lua` (nextWave :691, shield :1040), `Enemies.lua`, `Runs.lua`, `tests/run.luau:479` |
| 7 | Guns, one at a time, each in a run and in the Range, each with GUN_SHOP, GUN_LOOKS, sounds (`GClient.client.lua:250`), bullet look and hit effect: Whirligig (medium), Changeling (medium), Hummingbird (medium), Graftvine (medium-large: it touches possession and eject). | 4 × Medium | `GShared.lua`, `Guns.lua`, `GServer.server.lua`, `Enemies.lua`, `Hearts.lua`, `GClient.client.lua` |
| 8 | Stop-and-look: `Shared.LORE`, `tower.buildLore`, prompts enabled on clear, the read card, the floor-5 looks for both secrets. | Medium | `GShared.lua`, `Secrets.lua`, `Cards.lua` (enable on clear), `GClient.client.lua` |
| 9 | Lobby follow-ups: a Hall of Souls wing for the five new statues (later; a missing one only warns once, `GClient.client.lua:3069-3071`). Check the Forge and Hall of Arms spacing. | Medium (can wait) | a `GardenWing.lua` builder like `ClockworkWing.lua`, `Cosmetics.lua` |

Clay works in parallel from step 1. Quinn reviews after steps 4, 6 and 7. Piper plays after 4, 6 and 8. Nico checks
the read card, the mini boss banner and the Hummingbird's Range line.

Rough total: about 2 large days of Mason's work for steps 1 to 8, plus Clay's models. That's bigger than floor 4,
because the mini boss and four new mechanics each touch code the Belfry didn't.

### Risks to saves and unlocks (flagged)

1. **This is the big one: old servers can delete new things from a save.** On load, `Saves.lua:108-116` keeps only gun
   ids found in `Shared.ATTACKS`, and the next save writes the list without the rest. `found` is filtered the same
   way (`:118-119`). A floor-5 checkpoint fails `cleanCheckpoint` on code with 4 floors (`GShared.lua:1144`), so it
   becomes nil (`Saves.lua:133`). So a player who buys a floor-5 gun, or saves a run on floor 5, and then joins a
   lobby server still running the old version **can lose that gun or that saved run**. The fix is a step when
   publishing, not code: after **File → Publish**, use the Creator Hub's restart or update-all-servers option so no
   old servers are left. Reed must tell the user this with the publish reminder. `seen` (unlocks, Bestiary) is kept
   whatever its ids (`Saves.lua:117`), so tier unlocks aren't at risk.
2. **Runs that are already saved:** a checkpoint on floors 2 to 4 still loads (`GShared.lua:1144` allows up to
   `#Shared.FLOORS`). It now ends at floor 5 instead of 4, which is a change but not a loss.
3. **Don't rename** the tier ids or `beat_*` keys, or the save store. Only the trophy texts change.
4. **Daily runs become a floor longer** (they also end on the top boss, `Runs.lua:80-81`). The reward stays 30 souls plus 10
   a day of streak (`GShared.lua:1209-1211`). The user should know.
5. **Lobby crowding:**
   - The Forge puts `ceil(#GUN_SHOP/2)` stands in each row, 4.2 studs apart from x −16 (`Cosmetics.lua:292-297`). 23
     guns make rows of 12, so a row ends 8.4 studs further east than today.
   - The Hall of Arms grows to `max(7, ceil((#gunList − 5)/2))` rows (`Cosmetics.lua:552`). 27 guns make 11 rows over
     the same 33 studs.
   - I couldn't check either in Studio. Piper looks.

---

## 9. Risks, and what Piper tries first

**Most likely to go wrong:**
1. **The Hedgewarden is unfair or trivial alone.** The shield plus a tracking face (`e.face` follows you every frame,
   `Enemies.lua:324`) means a solo player can only hurt it in the 1.4 s it's stuck, or while it spins. If lunges miss
   too easily, it's trivial; if the line warning is too short on a phone, it's unfair. **Test:** solo on Normal, with
   the Pistol, time the kill (aim for 60 to 90 s) and count hits taken. Then on Nightmare, and check exactly one spawns.
2. **The Graftvine breaks possession balance.** Chain-leaping keeps a player in bodies, and body damage doesn't touch
   their hearts, so it may be too safe. **Test:** a full floor with only the Graftvine; count how much time is spent
   outside a body. If it's under 20%, add a 3 s gap between leaps.
3. **The new curtains are too much for phones.** Rootbreak (84 bullets), Bloom (about 135) and summons together. The
   Automaton's midnight is already about 250 bullets over 3 s (`Enemies.lua:898-911`), so the count is in range, but
   nobody has measured phone frame rate (`BACKLOG.md` item 7). **Test:** the Heartwood below 50%, with a frame-rate
   readout, then on a real phone (goes on `PLAYTEST.md`).
4. **The Hummingbird's grazes, worked out by the server, don't match what the player saw.** Hits are judged on the
   player's screen (`Guns.lua:463-473`), grazes on the server. **Test:** stand where bullets clearly brush past and
   see whether the clip fills, with and without lag.
5. **Changeling swaps into a spot that's unfair** (beside a hanging thorn row). The 0.5 s invulnerability should
   cover it. **Test:** swap repeatedly in the Hedge Court and the Pergola.

**Piper's first checklist:**
1. Studio, `EnterTestRunServer = "normal"`, dev `floor 5`: walk from the landing to the boss door with no errors in
   the output.
2. Beat the Hedgewarden once by killing it and once by possessing it. Each time the room clears, a card is dealt, the
   bar goes away and the doors open.
3. Beat the Heartwood. The run is won and the tier trophy is given. A profile that already has `beat_normal` still has
   Hard.
4. Beat the Grand Automaton. Stairs rise to floor 5; it no longer wins the run.
5. Each of the six prompts: greyed out during the fight, readable after, by key. Note that touch and controller
   can't be tested in Studio alone.
6. Fire each gun in a run and in the Firing Range.
7. Look at the Forge and the Hall of Arms for overlapping stands.
