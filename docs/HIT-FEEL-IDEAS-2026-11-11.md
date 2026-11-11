# Hit feel: ideas for what happens when a shot lands on an enemy (Dana, 2026-11-11)

Ideas only. Nothing here is built, and none of it becomes work until the user says yes.

**What a hit does today** (checked in the code): the server sends one "hit" message per enemy at most every 0.08 s
(`Server/Enemies.lua`, `damageEnemy`). Each screen then shows a white glow for 0.07 s, gives the enemy a squash,
and plays one hit sound, the same for every enemy. Each gun also has its own puff where the shot lands (the
`bulletLook.HITS` table in `GClient.client.lua`). A shot stopped by a shield makes a pale burst and a higher-pitched
hit sound. When an enemy turns weak, the "weak" sound plays and a steady purple glow comes on. A death makes a burst
in the enemy's colour, with a death sound picked by what the enemy is made of (`Shared.DEATH_SOUNDS`: Bone, Fire,
Ghoul, Ghost, Metal, Stone, Magic, Bell).

**Something I noticed in the code:** a Shield Knight's or Hedgewarden's shield lets part of the damage through
(35% and 25%). So a shot on the shield makes the "blocked" burst and then the normal white "hit" flash as well.
On screen, a shield hit looks almost the same as a clean hit. Idea 6 below fixes that.

**Where the ideas come from:** the genre's usual "game feel" tools: a short flash, a short freeze on impact, a small
push back, bits flying off, and a sound that matches the material. These go back to the 2013 talk "The Art of
Screenshake" (Jan Willem Nijman, Vlambeer) and the 2012 talk "Juice it or lose it" (Jonasson and Purho), as
described in the web articles listed at the end. Everything below is adapted to Spire of Souls' own enemies and to
possession.

**Rules for every idea:** nothing new may glow like a bullet, fly in a straight line like a bullet, or use a
bullet's colours. Bits that fly off are dull (not glowing), fall to the floor within a third of a second, and stay
inside the enemy's own outline. Everything thins out under "Calmer effects" and on a lower quality level, the same
way the current effects already do.

---

## 1. Universal layers (every enemy shares these)

| # | Layer | What you see and hear | Why it feels good | Risk to reading the screen | Size |
|---|---|---|---|---|---|
| 1 | **Material hit sound** | The one shared hit sound becomes eight short ticks, one per death-sound family: a dry knock for Bone, a hiss for Fire, a wet thud for Ghoul, a glassy chime for Ghost, a clank for Metal, a crack for Stone, a fizz for Magic, a small ding for Bell. | You hear what you're hitting without looking, which matters when your eyes are on the bullets. Builds on the existing `DEATH_SOUNDS` grouping. | None (sound only). Uses the existing 0.08 s limit, so fast guns don't stack the sound. | Small (code); someone has to choose 8 sounds that are allowed in a published game |
| 2 | **Lean back along the shot** | The enemy's model tips and slides about a quarter of a stud away from the shot for a tenth of a second, then settles. Only the picture moves; where the enemy really is doesn't change. Big enemies and bosses lean less. | It shows which way the hit came from and makes guns feel heavy. Today's squash is the same whichever way the shot came. | Tiny: the model can sit up to about a quarter of a stud off its real hit area for a moment. | Medium (the hit message needs to carry the shot's direction) |
| 3 | **Chips in the enemy's own material** | 1 to 3 small dull bits in the enemy's colour (bone flakes, wax, moss, brass) drop to the floor and fade. Only from your own shots, and only one hit in three on fast guns. | The enemy visibly loses something, which turns a health number into a picture. | Medium: bits flying out could be mistaken for bullets. Keep them dull (not glowing), short-lived, falling and inside the enemy's outline. The current gun-hit bits glow, so this needs a dull version. | Small (reuses `hitFx.bits`) |
| 4 | **"Nearly weak" tint** | As an enemy nears its weak point, the white hit flash turns a little more lilac with each hit, so the last hit or two before purple flash clearly lilac. | This is the possession game's own feedback. It tells you "one more and you can take it", so you ease off or switch to a weaker gun. Most games of the kind only show "hurt" or "dead". | Low: it's the same short flash in a different colour. The steady purple glow still means "possessable now". | Small (the flash already takes a colour) |
| 5 | **The weakening hit** | The hit that makes an enemy possessable: a short freeze of its animation (about 0.1 s), a big squash, a purple ring on the floor and a crack under the "weak" sound. | It's the most important hit in the game and today it's marked only by a sound and the glow coming on. It should feel like a stagger. | Low: the purple floor ring already exists for possession and is drawn on the floor. Keep it small (4 studs). | Small |
| 6 | **A blocked hit looks blocked** | A shield hit gets no white flash. The enemy tints grey-blue for a moment, makes a dull clank, and 2 short sparks glance off the shield's face. A full block (Bulwark Knight, stone Gargoyle or Mourner) gets a brighter "ting" and no tint. | It tells you to go round, which is what the shield fights are for. Right now the white flash says "it's working". | Low to medium: keep the sparks to 2, short, and not in a bullet colour. | Small |
| 7 | **The killing blow** | The killed enemy holds still and white for about 0.08 s, then breaks into its own material (bone, wax, stone, brass, leaves) using the floor-debris pieces props already use (`debris.burst`). The other enemies keep moving. | The short pause before the burst is what makes a kill feel final. Today's death burst is the same kind of puff for every enemy. | Low: the debris lies flat on the floor, as it already does for broken props. | Medium |
| 8 | **Freeze on a big hit** | Hits that take off a large share of the enemy's health (a charged Soul Charger, a Lance through a small enemy) freeze that one enemy's animation for about 0.05 s. | The heavy guns feel heavy. | None if only that enemy's picture pauses. The game, the bullets and other players never pause, because this is a co-op game played online. | Small to medium (the hit message needs to carry the damage) |

## 2. Per-enemy flavour (25 kinds, all of `Shared.ENEMIES`)

These sit on top of the universal layers, mostly as the "chips" and "sound" picks.

**The Crypt**
- **Bonehead** (skull and bone body): a tooth or bone flake drops; its jaw snaps shut for a moment.
- **Wick** (wax candle with a flame head): the flame gutters low and flares back; a fleck of wax drops.
- **Grave Brute** (slate-green hulk, red eyes): its red eyes flare brighter for a moment; flecks of grave dirt drop.
- **Bomb Digger** (cloth-wrapped, skull, shovel, glowing bomb): it hugs its glowing bomb closer; a puff of dust.
- **Banshee** (glassy ghost): it thins out, see-through for a moment, and the glass chime plays.
- **Shield Knight** (steel, purple shield): front hits get the blocked look (idea 6); back hits get bright steel sparks and a clank.
- **Bulwark Knight** (gold tower shield): front hits get a solid "ting" and a shield wobble with no flash, since nothing gets through (`shield = 0`).
- **The Crypt Keeper** (boss: robed, skull, green eyes, staff): green eye-glow flares on each hit; every tenth of its health lost, a scrap of robe tears off and drifts down. It never takes reduced damage, so no "resisted" tell is needed. Its kill gets the long white hold and a shower of bone.

**The Hollow Cathedral**
- **Chorister**: its song breaks off with a sour off-key note (a short pitch bend on the hit sound).
- **Gargoyle**: stone chips. While it's stone, shots get the bright "ting" (idea 6) so nobody wastes a clip on it.
- **Bellringer**: its handbell gives a small rattle when it's hit (quiet, so it isn't mistaken for its attack).
- **The Great Bell** (boss): each hit gives a soft low hum, quieter than any attack sound, and a little sway. Every
  quarter of its health it cracks visibly (a dark line on the bronze). It has no reduced-damage state today, so no
  "resisted" tell is needed. If one is ever added, a dead "thunk" in place of the hum is the tell.

**The Starlit Observatory**
- **Star Wisp**: it flickers and dims for a moment; one tiny dull speck drops.
- **Orrery Golem** (walking brass orrery): its little planets wobble on their arms; a brass ping.
- **Void Seer**: its eye squeezes shut for a moment and a fizz plays. It must not cancel or blur its aiming line.
- **The Eclipse** (boss: dark moon, burning corona): the corona ripples away from the hit side. Each quarter of
  health lost dims one section of the corona for good, so you can read its health from the body. Full damage always,
  so no "resisted" tell is needed.

**The Clockwork Belfry**
- **Cogling**: it skips a tooth: a hitch in its spin and a tick.
- **Cuckoo** (wooden clock bird): its little door bangs and a wood chip drops.
- **Windup Soldier**: its key jerks round backward. While it's run down and taking 1.6x damage, hits clang
  brighter and bigger, so players learn "now is the time".
- **The Grand Automaton** (boss: clock-face head): its clock hands jump forward a minute on each hit. Each quarter
  lost, a panel springs open showing gears. Full damage always, so no "resisted" tell is needed.

**The Dawnlit Garden**
- **Thistle** (white seed puff): a few white tufts drift off (dull, slow, falling: never the same look as its seed
  bullets). During its 0.5 s grace, where no hit can finish it, hits show only the lilac flash and no tufts, so it
  reads as "can't die yet".
- **Thornback** (bramble ball): a twig snaps off and its thorns bristle up for a moment.
- **Mourner** (veiled stone statue): the veil flutters and stone dust drops. While it's stone, hits get the "ting".
- **The Hedgewarden** (mini boss: hedge knight with shears):
  - A front hit (only 25% gets through) shows the blocked look: no flash, a dull leafy thud, its shield shudders.
  - A side, back or "guard down" hit (while it's stuck after a lunge) sends leaves bursting off and makes a crisp
    snip sound, clearly bigger than a front hit. This teaches the fight's rule without any text.
  - When it kneels (weak), clippings drop around it in a ring, along with the purple stagger of idea 5.
- **The Heartwood** (boss: vast white tree):
  - Normal hits: white bark flakes and a creak of wood.
  - Once the heart opens (1.25x damage), hits on it pulse violet light outward, with a deeper, brighter sound.
    "Hit it now" can be heard as well as read from the banner.
  - It never takes reduced damage, so no "resisted" tell is needed. Petals fall from the hit point (dull and slow,
    never the colour or speed of its petal bullets).

Count: 25 kinds in `Shared.ENEMIES` (19 regular enemies, 5 bosses and 1 mini boss), the same list as
`Shared.BESTIARY_KINDS`. Only the Hedgewarden, Shield Knight and Bulwark Knight have a shield. Only the Gargoyle and
Mourner turn to stone. No boss has a reduced-damage state.

## 3. My first pass

Build these five first, in this order:
1. **The blocked hit looks blocked (6).** It fixes a real problem: today a shield hit looks like a clean hit. It
   decides whether the Shield Knight, Bulwark and Hedgewarden fights can be learned at all. Small.
2. **Nearly weak tint (4).** It's cheap and it belongs to this game alone: it serves possession, our main idea.
3. **The weakening hit (5).** Same reason: the best moment in the game should feel like one. Small.
4. **Material hit sounds (1).** The biggest change for the effort, it costs nothing to draw, so phones are fine,
   and it builds on the existing death-sound families.
5. **Lean back along the shot (2).** The universal "oomph". Medium, because the hit message has to carry a
   direction.

Then chips and the killing blow, then per-enemy flavour, a floor at a time (floor 5 first, as it's the newest).

Leave out for good:
- **Real knockback** (actually moving enemies). It changes balance, the Hedgewarden's lunge lines and contact
  damage, and pushes enemies into walls. The visual lean gets most of the feel with none of the risk.
- **Freezing the whole game on a hit.** In online co-op, one player's hit can't pause everyone's bullets.
- **Screen shake on ordinary hits.** Shake is already used for big moments. Shaking on every hit, dozens a second,
  would drown those moments out and make phone players feel sick.
- **Blood or gore.** It doesn't fit the toy-like, candle-lit look, and Roblox's audience is young.

## 4. Questions for the user

1. **Damage numbers floating off enemies: yes, no, or only as a setting (off by default)?** I lean no: health bars
   and the purple glow already say "how hurt", and numbers add clutter on a busy bullet screen.
2. **How loud should hits be?** Material sounds are subtle ticks, or bold, chunky sounds you notice, which might
   tire you over a 30-minute run.
3. **Should the boss "cracks and panels" (Great Bell cracks, Eclipse corona dimming, Automaton panels) count as
   part of this, or is that art work for later?** They need Clay and are the most expensive lines here.

---

**Rough cost:** Mason for all the code, in two or three small jobs (ideas 6, 4 and 5 together; then 1 and 2; then
3, 7 and the per-enemy lines). Someone has to choose about eight licensed hit sounds. Clay is needed only for the
boss damage stages in question 3. Nico checks what the effects look like on a phone, and Piper and a real two-player
session check the whole thing. The first job is small: about a day's work.

**What could go wrong / test first:** (a) a phone with 3 players and 15 enemies under a gatling, checking whether
the frame rate drops and whether any chip is mistaken for a bullet; (b) whether the lilac "nearly weak" flash gets
confused with the steady purple "possessable" glow (show it to someone new); (c) the 8 sounds layered at once under
the Bone Gatling, checking whether it turns into noise.

---

## 5. What Mason and Nico added, and the Manager's combined pick (2026-11-11)

Mason read the code for cost; Nico read it as a new player on a phone. Neither ran the game. Where they change the
plan above:

**Found in the code**
- **Blocked and stone hits look like real hits** (all three agree). A shield hit plays the pale "block" burst and
  then the normal white flash; a stone Gargoyle or Mourner shows your gun's full hit splash. The hit message carries
  no "blocked" or "reduced" flag, and shield and stone send the same thing.
- **On a phone at the lowest quality level, most hits draw nothing** (Nico). The gun splashes are cut to zero there.
  What is left is a white flash lasting 0.07 s (about two frames) on an enemy about 15 points across, a small lean,
  and a sound that may be off. The same splash also plays on walls, so it never proves a hit.
- **The enemy health bar is about 1 point tall on a phone** (Nico), with no mark at the point where it turns weak.
- **The white hit flash may hide the purple "possess me" glow** on an enemy being shot by a fast gun (Nico). Not
  settled from the code: needs a look in Studio.
- **"Calmer effects" doesn't touch hit effects at all**, and each hit makes a new sound with no overall limit
  (Mason). Four fast guns in a full room is 30 to 60 hit sounds a second.
- **Stand-in block enemies can't lean, squash or flinch** (Mason): the server moves their parts every frame. Flashes,
  chips, sounds and rings still work on them. Rigged models can lean and flinch but can't change size.

**Changes to the ideas**
- **Idea 2 (lean along the shot) is small, not medium.** Each screen already knows the shot's direction when it
  lands, so nothing new has to travel (Mason).
- **Idea 4 (lilac "nearly weak" flash): Nico asks for something else.** Purple should mean one thing only, "take
  it". Nico's version: make the health bar thick enough to see, put a notch on it at the weak point, and turn the
  fill purple below the notch. That works with sound off and at any quality level. The user picks; the Manager
  leans to Nico's.
- **Idea 8 and any freeze:** only the hit enemy's pose may hold still, and only on screen. Mason refuses any freeze
  that stops the server or the bullets, and any real knockback without a full rebalance.
- **Damage numbers:** Dana and Nico both say no. To be readable on a phone a number would be taller than most
  enemies are wide.
- **Nico's rules for every new effect:** no pink or white-hot round shapes (enemy bullets), no purple except the
  turning-weak moment, nothing lasting over a quarter of a second per hit, no new Highlights (Roblox shows 31 at
  once and the purple glow needs them), everything readable with sound off, and "Calmer effects" must soften it.
- **Mason's budget per hit:** no new Highlights, at most one sound (with an overall limit of 15 to 20 a second), at
  most two or three small parts at full quality and none at the lowest, no lights. Motion costs almost nothing and
  can run at every quality level.

**The Manager's combined first pass** (nothing is built until the user says yes)

| # | What | Who asked | Size |
|---|---|---|---|
| 1 | **A blocked hit looks blocked.** No white flash on a shield or stone hit; a grey tint, a clank and two short sparks; the hit message says whether it was blocked, reduced or stone. | Dana, Mason, Nico | Small |
| 2 | **A hit you can see on any phone.** A longer flash (about 0.12 s) and a screen-only lean along the shot, stronger for your own shots than a teammate's, at every quality level. "Calmer effects" softens it. | Nico, Mason, Dana | Small |
| 3 | **The "now it's yours" moment.** The hit that makes an enemy possessable gets a purple floor ring, a stagger and a crack, at every quality level; and the health bar gets thicker with a notch at the weak point (or Dana's lilac flash instead). Check the white flash doesn't hide the purple glow. | Dana, Nico | Small |
| 4 | **Hit sounds by what the enemy is made of**, rising a little in pitch on quick hits, with an overall limit. Someone has to pick about eight sounds. | Dana, Mason | Small, plus the sound picks |
| 5 | **A better kill.** The enemy holds white for a blink, then breaks into its own material on the floor. | Dana, Mason | Small to medium |

**Decided by the user, 2026-11-11:** no damage numbers. The health bar stays as it is, with a notch added at the
weak point (so not the lilac flash, and not a thicker bar). Hit sounds are bold and chunky, not subtle ticks. The go-
ahead to build has not been given yet: the user first wants to talk through a possession meter (possessing every
enemy feels too easy), which would touch item 3.

After that: chips in each enemy's material, then the per-enemy lines in section 2 a floor at a time, then the boss
damage stages (which need Clay).

Left out: real knockback, any freeze of the game or bullets, screen shake on ordinary hits, damage numbers, gore,
ragdolls.

Sources (information only): [Making Hits Feel Good in UE5](https://uhiyama-lab.com/en/notes/ue/game-feel-hit-feedback/),
[Unity game feel primer](https://uhiyama-lab.com/en/notes/unity/unity-game-feel-hit-feedback/),
[Where does game feel come from](https://eastondev.com/blog/en/posts/dev/20260521-game-feedback-feel/),
[How to implement knockback that feels good](https://bugnet.io/blog/how-to-implement-knockback-that-feels-good).
