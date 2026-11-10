# Gun review, 2026-11-10 (Dana)

A list for you to decide from. Nothing in the game has been changed. I can't play the game, so every verdict here
comes from reading the numbers in `GShared.lua` and the code that runs each gun (`Server/Guns.lua`, the bullet loop in
`GServer.server.lua`, `Shared.guideBullet`/`stickBullet`/`recallBullet`, and the firing and holding code in
`GClient.client.lua`). How guns feel in the hand is for Piper or a real playtest to confirm.

## The short list

**Improve**
- **Coffin Nailer**: costs 30 souls, does the same thing as the free Ecto Repeater (hold fire, aim), does less with it (10.2 vs 10.0 damage a second, but the Repeater also pierces).
- **Bone Buster**: the same five-pellet fan as the Bell Blunderbuss with the same damage a second (11.4 each), and the Blunderbell also wipes bullets every fourth shot.
- **Grave Lance**: a heavy piercing shot, but a fully charged Soul Charger is a bigger, harder (16 vs 9) heavy piercing shot that also does more damage a second (12.2 vs 7.5).
- **Rose Window**: "hit the front enemy, the pieces hit the ones behind." The Starcaller does exactly that, better (5 homing motes vs 3 straight shards, 8.4 vs 7.0 damage a second on one target).
- **Second Hand**: strong (13.3, the best Forge gun on one target) but you play it like a Pistol that hits twice. The echo looks special and asks nothing of you.

**Cut**: none. No gun is weak enough to remove, and all five above can be fixed with a small change. If you'd rather not build
the Rose Window change, it is the one I'd cut (see below).

**Fine as they are: 18 of 23.** (The Pistol is plain on purpose: it's the starter and the code falls back to it.)

## Improve: the smallest change for each

- **Coffin Nailer: "drive it home."** If all three nails of one burst hit the same enemy, the third nail does triple
  damage (2, 2, 6). That makes it the gun for tapping in short, accurate bursts, while the Repeater is the hose.
  Accurate play goes from 10.2 to about 17 damage a second; sloppy play stays at 10.2. *Build:* the server tags the
  three nails of one trigger pull with a shared id (the burst loop in `Guns.lua` already creates them together) and
  counts their hits on the same enemy. Mason, small (under an hour). Screen: a "clank" and a bigger hit number on the third.
- **Bone Buster: "point blank."** Pellets do 3 damage for their first 0.12 s of flight (about 8 studs), then 1.5. In an
  enemy's face that's 15 a pull, about 17 damage a second; from across the room it's weaker than now. The Blunderbell
  keeps the safe, defensive job and the Buster becomes the risky one: walk into danger for the payoff. *Build:* a
  `closeDamage`/`closeTime` pair on the attack, checked by bullet age where the server deals damage. Mason, small.
- **Grave Lance: "shield breaker."** Its shots ignore the shields of the Shield Knight (which normally lets only 35%
  through) and the Bulwark Knight (which lets nothing through from the front). Then it has a clear job no other gun
  does: the one you bring for knights, especially lined up behind each other. *Build:* a `breach = true` field, and the
  shield check in the bullet loop (`GServer.server.lua`, the `e.def.shield` test) skips bullets that have it. Mason, tiny.
- **Rose Window: "shatter their shots."** The shard also shatters when it touches an *enemy bullet*. That bullet is
  destroyed and the usual three shards fly on. It would be the only gun you aim at bullets instead of enemies, which
  is a real trick shot in a bullet hell. *Build:* a check each frame of Rose shots only (at most about 8 in the air)
  against nearby enemy bullets, reusing `special.split`. Mason, medium (half a day, plus Quinn on the cost of the
  check during heavy bullet patterns). Cheaper fallback if that's too much: give shards `bounce = 1` and `life = 0.6`
  so they ricochet in tight rooms, though that moves it towards the Gear Grinder.
- **Second Hand: "aim the echo."** Each echo flies toward your crosshair *at the moment it launches*, not along the
  original line. Shoot, step sideways, aim again, and half a second later the echoes cross in on the target from where
  you used to stand. The game's clock theme becomes a skill: placing past shots. *Build:* the server already receives
  the crosshair a few times a second (the Crow Caller's `Aim` remote); send it for this gun too, and launch echoes
  the way split shards are launched (sent to every screen when they fly). Mason, medium; Quinn should look at it for lag.

## Cut, if you'd rather

- **Rose Window (only if its change isn't built).** I'd merge it into the Starcaller rather than delete it outright:
  players who own it get the Starcaller for free (it costs 80, Rose costs 70), and a Rose Window skin for the
  Starcaller if Clay's model can be reused. Anyone who already owns both gets 70 souls back. Floor 2 would drop to three guns.

## Every gun

Damage a second (DPS): one target, every shot hits, no cards, Normal difficulty. Worked out as (damage per trigger pull
x clip) / (clip x cooldown + reload); guns with no clip use damage per pull / cooldown. "Crowd" is the best case with
enemies bunched up. For reference, a floor-1 Bonehead has 10 HP; a floor-4 Windup Soldier has 22 x 1.45 = about 32.

| Gun | Floor | What you do | DPS | Verdict | Closest |
| --- | --- | --- | --- | --- | --- |
| Pistol | starter | hold fire, aim | 6.9 | keep (baseline) | Ecto Repeater |
| Ecto Repeater | free | hose a line, pierces | 10.0 | keep | Coffin Nailer |
| Coffin Nailer | 1 (30) | three-shot bursts | 10.2 | **improve** | Ecto Repeater |
| Bone Buster | 1 (40) | get close, fan of 5 | 11.4 | **improve** | Bell Blunderbuss |
| Wisp Seeker | 1 (50) | fire roughly, wisps curve in | 7.5 | keep (phone- and beginner-friendly) | Starcaller's stardust |
| Grave Lance | 1 (60) | line up one heavy piercing shot | 7.5 | **improve** | Soul Charger (charged) |
| Soul Charger | 1 (80) | hold 1.1 s, release | 12.2 charged / 4.6 tapping | keep | Grave Lance |
| Two-Faced Revolver | 1 (45) | each reload swaps bouncing tears / short blast | 7.9 / 7.7 | keep | Bone Buster (its blast face) |
| Heartbeat Revolver | 1 (70) | press R on the beat while reloading | 6.5, up to about 17-19 on a full streak | keep | none |
| Crow Caller | 1 (55) | shoot to build a flock that dives where you aim | about 11 (2 + one 4-damage crow a shot) | keep | Wisp Seeker |
| Lich's Lantern | 1 (75) | open into bullets, release to fire them back | under 1 with no bullets, up to 12.5 (30 swallowed, every 6 s) | keep | Censer Flail |
| Revenant Blades | 1 (80) | scatter blades, reload to recall through enemies | about 5 out, about 10.5 with the recall | keep | Bone Boomerang |
| Bone Boomerang | chest | throw a loop that hits going out and coming back | 6.3-12.5 | keep (chest-only by design) | Revenant Blades |
| Bone Gatling | chest | hold fire, almost never reload | 29.7 | keep (chest-only jackpot by design) | Ecto Repeater |
| Holy Water Sprayer | 2 (60) | short spray that leaves burning puddles | 7.5 + 3.5 a puddle | keep | none |
| Bell Blunderbuss | 2 (65) | close fan of 5; every 4th clears bullets within 9 studs | 11.4 | keep | Bone Buster |
| Rose Window | 2 (70) | hit the front enemy, 3 shards go on | 7.0 (crowd up to 17.5) | **improve** | Starcaller |
| Censer Flail | 2 (75) | stand in close; ring swing, smoke every 3rd | about 7-15 | keep | Lich's Lantern |
| Meteor Mortar | 3 (90) | lob over cover to the ground spot | 8.0, blast radius 7 | keep | Bomb Digger's body |
| Starcaller | 3 (80) | hit one, 5 homing motes hunt the rest | 8.4 (crowd up to 22) | keep | Rose Window |
| Storm Coil | 3 (85) | hit one in a bunch; arcs to 3 more and stuns | 7.2 (crowd about 19.7) | keep | Starcaller |
| Second Hand | 4 (85) | fire; an echo fires again 0.5 s later | 13.3 | **improve** | Pistol |
| Gear Grinder | 4 (95) | bank a slow gear off walls into 3 bouncers | 6.5, about 12-14 near walls | keep | Rose Window |

That's 23 guns (`gun = true` without `form = true`). Not counted: the five shot forms (Two-Faced's blast face, Rose shards,
Gear shards, stardust, clock hand).

Notes found along the way (not verdicts):
- **Crow Caller:** a shot that misses gives *two* crows (8 damage), and a hit gives 2 + one crow (6). Missing pays
  better than hitting. A small fix: the extra crow only when the flock is empty.
- **Cards:** crows and holy water puddles are only multiplied by Cracked Skull (`DmgMult`). Hot Rounds and Berserker
  don't touch them (`Guns.lua`, crow dives and `addPuddle`). Fine if that's on purpose, but it makes those two guns
  worse picks with damage cards.
- **Soul Charger:** tapping does 4.6 a second, worse than the Pistol. The desc invites tapping, so new players may think it's weak.
- **README.md** is out of date: it says three floors and leaves out Storm Coil and the whole Clockwork Belfry.

## What the armoury is missing

These are kinds of gun that don't exist yet. They're useful for judging the floor-5 picks:
- **Nothing that touches possession**, the game's hook. No gun makes enemies weaken sooner, lets you possess from
  further away, or changes when you leave a body. This is the biggest gap.
- **Nothing for teammates.** No gun heals, shields or powers up a teammate. The co-op soul burst (`Shared.CLASH`) is
  the same for every gun, so no gun is built around it.
- **No pulling or grouping.** Storm Coil, Starcaller, Mortar and Rose Window all want enemies bunched up, and no gun bunches them.
  A gravity-well shot would combo with four existing guns.
- **No slow or freeze, and no "mark this enemy to take more damage".** The only effects on enemies are stun (Storm),
  and burn puddles (Holy).
- **No continuous beam** that you sweep around. The Void Seer has one as an enemy attack, but no gun does.
- **No gun that moves you** (recoil jump, dash strike, grapple). Every gun leaves your movement to the roll.
- **No overheat or self-risk gun**, apart from what the Buster change above would add. Every limit is a clip or a cooldown.
- **Already covered well, so don't add another:** a third bullet-wiper (Blunderbell, Censer and Lantern already do
  it), a fourth "breaks into pieces on hit" gun, or another hold-fire hose.
