# Spire of Souls: your playtest checklist

The things only real people can test: two players, real teleports, a real phone. The Manager adds to this when a
change can't be checked in Studio, and clears items once you've reported on them. Last updated 2026-11-23.

**Before you start**

- [ ] In Studio: **File → Publish to Roblox**, and **Ctrl+S**.
- [ ] Both of you leave and rejoin the game, so you're on the new version.

**Afterwards, tell the Manager** which boxes passed, and for anything that didn't: what you did, what you expected,
what happened instead. A screenshot or a short clip helps a lot.

---

## Two players (about 15 minutes)

### Saved runs and Continue

- [ ] **Make two saves.** Each of you plays a run to at least floor 2, then leaves with ⚙ → LEAVE RUN (press it
  twice). *You should see:* a gold message, "Run saved: continue from floor N at the portal", before you're taken
  back up.
- [ ] **Only one Continue at a time.** Player A presses Continue at the normal portal. Then player B presses it.
  *You should see:* B gets a message that A is continuing their run, and the portal sign still names A.
- [ ] **The sign reads right for each of you.** *A should see:* "Stand in the circle to continue your run".
  *B should see:* "Stand in the circle with A to continue their run".
- [ ] **Continue together.** Both stand in the circle. *You should see:* both arrive on A's saved floor, and A has
  the cards, hearts and gun they left with.
- [ ] **B's save survived.** After that run, B goes back to the portal. *You should see:* B's own Continue is still
  offered, unless the run you just played got at least as far as B's save.
- [ ] **Another group doesn't cancel it.** A presses Continue but stays out of the circle; B goes down alone.
  *You should see:* B starts a new run on floor 1, and A's Continue is still showing on the sign.

### Leaving and watching

- [ ] **Leave, then watch.** Both in a run. A leaves with LEAVE RUN, then uses the mirror (or WATCH A RUN) to watch
  B. *You should see:* A watches B's run. A should **not** be dropped into the dungeon with a starter gun.
- [ ] **The mirror shows the real run.** While B is in a run, A looks at the mirror in the lobby. *You should see:*
  B's run, not the ghost team.
- [ ] **Leaving in a fight costs souls, between fights doesn't.** *You should see:* "-N souls" in the leave
  message only when you left with enemies alive.

### Firing Range (both standing in it)

- [ ] **Revenant Blades come back.** A throws a few blades, then reloads. *B should see:* A's blades fly back to A.
- [ ] **Two-Faced Revolver bounces.** A fires the bouncing face at a wall. *B should see:* the shots bounce.
- [ ] **Soul Charger charges.** A holds to charge fully and fires. *B should see:* one big shot, not a small one.
- [ ] **Whole trail.** *B should see:* A's shots leave from A's gun, not appear partway down the range.

### In a run together

- [ ] **Souls.** Clear a room together. Note whether both soul counts go up, and tell the Manager what you saw.
- [ ] **The table dodge.** On floor 1, spin-dodge over a flipped table next to a wall, a few times. *You should
  see:* you stay inside the room. If you do end up outside, you should be put back on your floor within a moment.
  Say which happened.

---

## On a real phone (about 5 minutes, one player is enough)

- [ ] **Settings fit.** In a run, open ⚙. *You should see:* the whole panel on screen, including LEAVE RUN at the
  bottom, with nothing cut off.
- [ ] **Leave run works by touch.** Press LEAVE RUN twice. *You should see:* the "are you sure" text is readable,
  and the second press takes you out.
- [ ] **Continue by touch.** At the normal portal with a save, the Continue prompt can be tapped.
- [ ] **Smooth in a busy room.** Play to a room with a lot of bullets on screen. Note whether it stutters, and
  which phone it is.
- [ ] **Readable.** Note any text you had to squint at, and check the portal sign ("Going down in 5...") in
  particular.
- [ ] **No jump button in a run.** *You should see:* Roblox's own jump button is gone once you're in the dungeon.
  If it's there, it sits right where ROLL is: say so.
- [ ] **The body panel doesn't block your thumb.** After possessing an enemy, the panel at the bottom centre
  shouldn't get in the way of the move stick.
- [ ] **ROLL and WARD.** Before reading anything else: would you have known what these two buttons do? (Asked by
  Nico, who thinks a new player wouldn't.)

---

## Floor 1 polish and the Gun Rack pictures, added 2026-11-23

Floor 1's colours, lights and the ground outside its rooms; the arrival text; the Gun Rack sign; and the Gun Rack
panel's missing pictures. The Manager saw these in Studio on PC: the Entrance, Bone Hall and the boss room with
the new look; a clean "INTO THE CRYPT" banner with the door arrow fading in after it; "GUN RACK" reading whole;
guns left on the rack showing their picture and name. Not seen: the other five rooms, a phone, two players.

### By yourself on PC (about 5 minutes)

- [ ] **Walk every room of floor 1.** *You should see:* warm stone walls on a purple floor, a calm dark ground
  outside the rooms, and nothing poking over a wall top. Tell the Manager about any room that looks wrong.
- [ ] **Enemies and bullets stand out.** In Bone Hall and the boss room: the Boneheads are clearly not bone piles,
  and no light on the floor looks like a bullet.
- [ ] **The Gun Rack.** Pick up a second gun, leave one on a rack, and open the rack again. *You should see:* the
  gun's picture and name under ON THE RACK. Click it. *You should see:* it comes back to your belt.

- [ ] **The crypt kit (step B).** Walk floor 1 again. *You should see:* stone edging along every wall top with a
  block at each corner, shaped door posts, coffin-shaped coffins in Bone Hall, bone piles in the corners, and in
  the boss room four shaped pillars, four braziers with their fires sitting in them, and a throne facing you.
- [ ] **Cover still works.** Stand behind a boss-room pillar and a door post. *You should see:* they block you
  and stop bullets exactly as before.

### On a real phone

- [ ] **Arriving.** *You should see:* "INTO THE CRYPT" with nothing printed through it; the gold arrow and room
  name appear once the banner has gone.
- [ ] **The Gun Rack sign** on floor 1 and on a landing: readable, whole, and not covering the table or the door.
- [ ] **Can you tell what's what on floor 1** at phone size: enemy, cover, barrel, decoration?

---

## Audit batch 1, added 2026-11-17

Crash guards, the cheap cheat fixes, save guards and three balance changes. Built, reviewed by Quinn and Nico, and
merged into main on 2026-11-17. The Manager saw this much work in Studio on PC: a clean start; the loading
messages and the portal refusing a loading player; two floor 1 fights and a floor 2 fight; a deliberately broken
enemy removed with one warning while the room still cleared; a deliberately broken screen stage with the camera
and HUD carrying on; the no-hit heart once per floor with the new words; the Crypt Keeper killed with stairs and
the no-hit bonus paid. Not seen: Triple Barrel and Berserker in play, a boss failing, anything on a phone or
with two players. Published by you on 2026-11-17, with a dated backup of the place saved first.

### By yourself on PC (about 15 minutes)

- [ ] **It plays the same.** A normal run on floors 1 and 2: rolling through bullets still protects you, getting
  hit works as before, bosses die and give the floor, the Keeper's no-hit bonus is still paid. Tell the Manager
  about anything that feels different.
- [ ] **Triple Barrel.** Take Double Barrel, then Triple Barrel. *You should see:* three shots close together,
  the middle one straight ahead, all three hitting one enemy. Do they read as three shots or one fat one?
- [ ] **Berserker.** *You should see:* "Gun does 40% more damage, but rolls recharge 0.5s slower", and once you
  hold it, it's never offered again. Does +40% feel worth the slower roll?
- [ ] **The no-hit heart.** Clear two rooms on one floor without being hit. *You should see:* the first gives
  "+1 max heart"; the second says "better cards" or "next heart on the next floor". On the next floor the first
  no-hit room gives a heart again.
- [ ] **Coming home.** Finish or leave a run and watch the top left as you arrive in the lobby. *You should
  see:* "Loading your save…", then your souls. Never "Souls: 0". If it takes more than 8 seconds it should say
  "Still loading your save (it's safe)".
- [ ] **The portal waits for your save.** Leave a run with a saved run, and walk straight onto the portal as
  you arrive. *You should see:* "Loading your save… one moment" on the sign, no countdown, and then the Continue
  offer once it has loaded.
- [ ] **Shop.** In the style panel, click quickly through several skins, then buy one at once. *You should
  see:* the one you bought stays on.

### On a real phone

- [ ] The "NO HITS!" banner's second line is readable on a small phone.
- [ ] Berserker's text fits inside its card.
- [ ] Rolling feels the same as before, including rolling into a wall.

### With a second player

- [ ] **Rolling into each other** while being shot at: neither of you takes hits you didn't before.
- [ ] **Bullets stay for your teammate.** One of you gets hit, then walks into more bullets during the flash.
  *The other should see:* those bullets still there.
- [ ] **One of you is still loading** at the portal: the other can go down alone; the loading player is not
  taken along.
- [ ] After a long fight, nobody is hit by bullets that clearly missed them (tell the Manager if so: it would
  mean the server has wrongly marked someone as not reporting hits).

### Only on the live game

- [ ] Buy a game pass mid-session. *You should see:* it shows as owned within about 15 seconds; at worst within
  three minutes, without rejoining.

---

## Tap-to-flip tables and the safe batch (branch `safe-batch`), added 2026-11-12

Built, reviewed by Quinn and Nico, and merged. The Manager saw this much work in Studio on PC: the table outline
and "F" label, F flipping a table, the label surviving the start of a run, the FPS READOUT plate, and floor 5's
new walls. Everything on a phone, with a controller or with a second player is still unseen.

### On a real phone (about 10 minutes)

- [ ] **A table glows.** Walk up to a table in a fight room. *You should see:* a sky-blue outline on the nearest
  table and a small "TAP" label above it, and no Roblox "Flip Table" bubble.
- [ ] **Tap flips it.** Tap the glowing table. *You should see:* it flips, and no shot is fired. The "TAP" label
  doesn't come back on later tables.
- [ ] **Tap it while shooting.** Hold your aim thumb down and tap a table with your other thumb, once with the
  table left of you and once right of you. *You should see:* it flips both times.
- [ ] **Sticks and buttons don't flip.** With a table glowing, use the move stick, ROLL, WARD and POSSESS.
  *You should see:* the table stays up.
- [ ] **Dragging from the table aims.** Put a thumb on the glowing table and drag, or hold it. *You should see:*
  you aim and shoot as usual; nothing flips.
- [ ] **Is the tap easy to reach?** The table is always near the middle of the screen. Tell the Manager if it's
  a stretch, or if you flip tables by accident when you meant to shoot.
- [ ] **The tip.** In your second fight room or later you should once see "Tap a glowing table to flip it for
  cover." Did it come at a calm moment?
- [ ] **Can you see the glow** on floor 3 and on floor 5's pale stone? And in a crowded room, does the glow or an
  enemy's purple glow ever fail to draw?
- [ ] **Lobby buttons.** *You should see:* GUNS, ♪, STYLE and ⚙ in one row at the top left, clear of your left
  thumb, in both ways of holding the phone, and WATCH A RUN clear of the jump button. On the Firing Range the row
  sits under the gun bar.
- [ ] **Frame rate.** DEV (bottom left) → FPS READOUT. *You should see:* a small plate at the top centre with the
  frame rate, the lowest in the last 10 seconds, and bullet and enemy counts. Note the numbers in the busiest
  room of floors 4 and 5.

### On PC (about 5 minutes)

- [ ] **F still flips,** with a small "F" above the glowing table. **A mouse click does not flip.**
- [ ] **The "F" is still there after you die and start another run.**
- [ ] **Possess the last enemy in a room** (and the Hedgewarden). *You should see:* "You possessed ...!" in full,
  then "... cleared!".
- [ ] **Grave Lance and Changeling hits** on the Firing Range: the rings are bone-coloured and green, not purple.
- [ ] **Floor 5's journal:** the last page says "Read again to start from page 1".
- [ ] **Floor 5's walls** (after the Manager has rebuilt the map in Studio): hedges, corner pillars, the
  Glasshouse panels, the Long Pergola arches and corridor lanterns are Blender pieces now. Shots and players stop
  exactly where they did. Does anything hide your character or look out of place? The bramble wall secret in the
  Mourners' Garden is still a plain block: does it give itself away now?

### With a controller, if you have one

- [ ] **X flips,** with the button's picture above the table.

### Only during a real update, with old and new servers running at once

- [ ] A player with a saved run from the new version joins an old server. *You should see:* no Continue offer,
  and the message "Your saved run needs the new update. It's safe: rejoin soon to continue it." After rejoining
  a new server the run continues.
- [ ] A gun or skin bought on a new server is still owned after a visit to an old server's lobby.

---

## Spirit meter and barrel cards (branch `soul-meter`), added 2026-11-11

Possessing now costs a "spirit" diamond, filled by shooting enemies with your own gun. Piper checked the rules in
Studio alone. What's left is whether it's any good, which only you can say, and what needs a second player.

### By yourself (about 15 minutes)

- [ ] **Is it still fun?** Play two or three floors. Does being yourself about half the time feel like a good change
  of pace, or like being kept out of the fun part?
- [ ] **Stingy or generous?** Roughly how many enemies could you possess in a normal fight room? The design aims at
  about two. Say if you were often stuck at "no spirit" with purple enemies around, or never short at all.
- [ ] **Leaving a body on purpose** no longer wipes bullets (a body that breaks still does). Fair, or a trap?
- [ ] **The three diamonds** at the bottom centre: can you read them at a glance mid-fight? Too big, too small?
- [ ] **Double Barrel, then Triple Barrel.** If you're dealt Double Barrel (two shots side by side), does it feel
  worth a legendary? Triple Barrel should only ever be offered after it.
- [ ] **The name.** The meter is called "spirit" because "souls" is already the money. Keep it?
- [ ] **Graftvine.** The leap into your graft now only happens when you leave a body on purpose, and costs a diamond.

### Not seen working by anyone yet (Studio stopped drawing during Piper's re-check)

These were built and read through, but nobody has watched them happen. Each takes a minute.

- [ ] **Press E next to a purple enemy, and E again inside the body.** It should possess, then leave, as before.
  (Piper proved the rule by sending the commands directly, but her real key presses landed as Studio froze.)
- [ ] **The kneeling Hedgewarden with no spirit.** Spend your diamonds, then bring the Hedgewarden to its knees:
  you can still possess it, and it costs nothing.
- [ ] **No spirit.** With an empty meter, press possess next to a purple enemy: the diamonds shake with red outlines
  and a message tells you to shoot enemies to fill it. Fill one diamond: the enemy's tag goes back to purple.
- [ ] **Graftvine, body wears out.** Graft an enemy, weaken it, possess a different one and let that body wear out:
  no leap, no diamond spent, and nearby bullets are still cleared.
- [ ] **How the diamonds look** on a bright floor (floor 2's Cloister has a yellow mosaic). Piper measured them but
  couldn't take a picture.

### On a real phone

- [ ] Are the diamonds clear of your thumbs, RELOAD and the aim ring? (On phones the row sits a little left of
  centre to miss the aim ring.)
- [ ] With no spirit, does POSSESS stay dim next to a purple enemy, and does the enemy's tag read "no spirit"?

### With a second player

- [ ] **Each of you has your own diamonds**, and each fills only from your own shooting.
- [ ] **Both press possess on the same purple enemy at once.** One gets it; the other loses nothing.
- [ ] **Press LEAVE just as a body wears out**, a few times. You should end up out of a body with your diamonds
  unchanged, never in a new body you didn't ask for.
- [ ] **A friend joins a run already going.** They start with one diamond.

---

## Hit effects, first three (branch `hit-feel`), added 2026-11-11

Built from the team's ideas after you played another bullet-hell game for inspiration. Nobody has seen these on
screen: Mason built them, and Quinn and Nico reviewed them by reading the code. Everything here is yours to judge.

### On PC (about 10 minutes)

- [ ] **Does shooting an enemy feel better?** Each hit should flash a little longer and tip the enemy away from
  your shot. Too much, too little, or right?
- [ ] **Blocked hits.** Shoot a Shield Knight's shield: a grey-blue tint, a shudder, sparks and a clank, with no
  white flash. Shoot it in the back: the normal white hit. A Bulwark Knight's tower shield: a dark tint and a ting.
  A stone Gargoyle or Mourner: a crack and chips. Can you tell them apart without thinking?
- [ ] **The sounds.** You asked for bold and chunky. Are the clank, ting, crack and the turning-weak crack bold
  enough, too loud, or grating over a long fight? (They are existing sounds pitched and cut short, not new ones.)
- [ ] **The Hedgewarden.** Shoot its front, then its back, then while its shears are stuck. Is it now obvious which
  hits count? Its hint now tells you to hit its back or its stuck shears.
- [ ] **Does its red attack warning still show while you're shooting it?** It must never be hidden by a hit.
- [ ] **The moment an enemy turns purple**: a short freeze and stagger, a ring on the floor and a crack. Does it
  feel like "now it's yours"? With no spirit, the ring is grey.
- [ ] **A purple enemy under a fast gun** stays visibly purple (it should brighten on each hit, never go white).
- [ ] **The notch** on enemy health bars marks where it turns purple. Can you see it? Is it useful?
- [ ] **A fast gun on one enemy**: the flashes should read as separate hits, not one solid white.
- [ ] **Calmer effects** (in settings): everything above should be gentler, and still readable.
- [ ] **A shotgun on Boneheads**: an enemy that is made weak and killed by the same blast should just die, with no
  purple ring on the corpse.

### On a real phone

- [ ] At the lowest graphics setting with sound off, can you tell that you hit an enemy? Does it visibly react?
- [ ] Can you see the notch on an ordinary enemy's small health bar without squinting? And on the Hedgewarden's bar
  at the top?
- [ ] When an enemy turns purple, do you notice the ring and the stagger?
- [ ] Shoot the Hedgewarden from the front and from behind with the sound off. Can you tell which is which?
- [ ] Shoot a Bulwark Knight's shield at the lowest graphics with the sound off. Does it look like a miss?
- [ ] On mobile data: when your shot turns an enemy purple, does the bigger flinch make it feel like yours?

### With a second player

- [ ] On the same enemy, can you tell your hits from theirs? (Yours should tip it about twice as far.)
- [ ] With a teammate firing a very fast gun, do your own hit sounds still play? (All hit sounds share one limit.)
- [ ] Both shooting the Hedgewarden's shield: is the feedback still clear?

---

## On PC (2 minutes)

- [ ] **Cursor on settings.** In a run, open ⚙. *You should see:* the mouse cursor, and no crosshair over the panel.
- [ ] **Gun sounds.** Fire a few different guns in the Firing Range. Note any that sound wrong, too loud or too
  alike.

---

## New-player fixes (branch `new-player-tips`), added 2026-11-10

These were seen working in Studio. What's left needs a real phone or a second player.

### On a real phone

- [ ] **Tips don't cover the hearts.** In your second fight room a tip appears ("Tap ROLL to dodge..."). On a small
  landscape phone, does it sit on top of the hearts or the boss name?
- [ ] **ROLL and WARD glow.** After each tip, the button should have a pulsing gold ring until you press it.
- [ ] **Equip in the Hall of Arms.** The plaque says "Walk up, hold Equip". Does a short hold equip the gun?
- [ ] **Would you have understood ROLL and WARD** from the tips alone?

### With a second player

- [ ] **Each of you gets your own tips.** One player's tip never appears on the other's screen.
- [ ] **"YOU'RE DOWN" still shows** when one of you goes down and the other is still up.

---

## Floor 5, The Dawnlit Garden (branch `floor-5-dawnlit-garden`), added 2026-11-10

Floor 5 was played in Studio by one tester at about 10 frames a second, with plain shapes standing in for the models.
The real models were imported afterwards (2026-11-10) and only checked briefly: they appear, stand on the ground and
fight without errors. Everything below is what that couldn't cover. Use the DEV button's FLOOR 5 in Studio, or play
up to it.

- [ ] **How the new creatures move.** Nobody has watched them closely with the real models: the Hedgewarden's
  shears in its lunge and when it's stuck, the Thistle and Thornback walking, the Heartwood's bark shutters swinging
  open at a third of its health. Say anything that looks wrong.
- [ ] **The Heartwood's blossom.** Its pink canopy is wide. When you stand near the trunk, can you still see
  yourself and the bullets?
- [ ] **The four new guns in your hand.** Do they sit right in the hand and point the way you aim? Does the
  Whirligig's rotor spin in the right place?

### First, by yourself on PC (about 20 minutes)

- [ ] **Is it fun?** Nobody on the team can judge this. Play floor 5 from the landing to the Heartwood.
- [ ] **The Hedgewarden (mini boss).** Is the wide violet line enough warning to dodge its lunge? Were you ever hit
  while standing clear of the line? How long did the fight take, and how many hits? (The design aims for 60 to 90
  seconds.)
- [ ] **Hide from the Hedgewarden** behind the low hedge in its room. It should walk round or attack another way,
  not stand there.
- [ ] **End the Hedgewarden fight by possessing it** when it kneels. The room should clear and the doors open.
- [ ] **The Heartwood (final boss).** Is it readable? Too easy, too hard?
- [ ] **Each new gun, in a run:** Whirligig (drags enemies together), Changeling (swap places), Hummingbird (refills
  from near misses), Graftvine (possess from afar, and leap when you leave a body). Does each feel different from
  every gun you already have? Any that isn't worth keeping?
- [ ] **Graftvine leap.** Graft an enemy, shoot it until it glows purple (at about 70% health), possess a different
  enemy up close, then press E to leave: you should jump straight into the grafted one.
- [ ] **Each new gun in the Firing Range.** Not tested at all: the Studio save doesn't own them. Buy them at the
  Forge or find them on floor 5 first.
- [ ] **The nine things to read.** Walk up after each room is clear. Are they worth stopping for? Too many, too few?
- [ ] **Both secrets:** the three flowerbeds in the Topiary Walk, and the brambled wall in the Mourners' Garden.
- [ ] **The Hall of Arms and the Soul Forge** with four more guns: anything overlapping or stuck in a wall?
- [ ] **Frame rate on floor 5** compared with floor 4. Studio was capped at 10 a second during testing, so nobody
  knows yet.

### On a real phone

- [ ] On the journal, with page 1 showing, can you see and tap "Read" again for page 2?
- [ ] Can you read the sundial ring, the potting-shed chalk and "FOR NEXT SPRING" from where the camera sits? (Each
  also has a Read prompt now.)
- [ ] Can you step out of the Hedgewarden's lunge line in time, especially the three in a row?
- [ ] Is the read card's text comfortable to read, and do you hit its X first time?
- [ ] Can you see the Graftvine's vine and wreath, and did you notice POSSESS lighting up from far away?
- [ ] When you pressed LEAVE near your weak graft and leapt into it, did you understand what happened?
- [ ] With the Hummingbird, did you understand how it refills without a RELOAD button?
- [ ] Tapping a "Read" prompt on the right half of the screen (the aim area): does it register, and does it also
  start shooting?
- [ ] **The Heartwood's last phase** has the most bullets in the game on screen. Does it stutter? Which phone?

### With a second player

- [ ] **The Hedgewarden with two:** who does it chase? Can one of you stand behind it while it faces the other?
- [ ] **One of you leaves the game mid-fight** in the Hedge Court. The other should be able to finish.
- [ ] **Both use the Changeling on the same enemy.** Only one of you should swap; nobody ends up stuck.
- [ ] **Both graft the same enemy** with the Graftvine. Each has their own vine; whoever possesses it first gets it.
- [ ] **Each of you reads on your own screen.** One player's read card never shows for the other.
- [ ] **A real run from floor 1 to the Heartwood on run servers** (the published or staging game, not Studio): the
  stairs from floor 4 up to floor 5, saving on floor 5's landing, leaving, and Continue from floor 5.
