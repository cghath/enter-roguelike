# Soul meter, leaving a body, and the barrel cards: build plan (Dana, 2026-11-11)

Branch `soul-meter`. The user agreed these in outline on 2026-11-11. Mason builds from this; every choice below has a
default. All numbers go in `GShared.lua` as one table, `Shared.SPIRIT` (not `Shared.SOUL`: `Shared.SOULS` already
exists for the souls enemies drop, `Server/Runs.lua` line 43, and the HUD already says "Souls:" for money,
`GClient.client.lua` line 7417). On screen the meter is called **spirit**, so it's never confused with souls.

## Why: what the code does today

- Possessing costs nothing and has no wait (`Server/Guns.lua` 803-826, `special.possess` 571-595). You get 0.6 s of
  safety going in (594), and the enemy dies as a kill (574).
- A body is better than your gun, as well as being spare hearts. Pistol: 2 damage every 0.2 s, 10 a second
  (`GShared.lua` 63). Bonehead body: 3 shots of 3 every 0.42 s, about 21 a second (164).
- A Bonehead body has 7 health and loses 0.3 a second: 23 s with no hits (340). Each hit takes 1.5 (`GServer` 640).
- Leaving, on purpose or because the body broke, does the same thing every time (`GServer` 576-605). It clears every
  enemy bullet within 12 studs (589-592, `EJECT_RADIUS` at `GShared` 47), does 4 damage to enemies within 10 studs
  (593-597), and gives 1 s of safety (602). That is a free ward every time you leave a body.
- Making an enemy weak takes 60% of its health (`WEAK_AT = 0.4`, `GShared` 16). On a Bonehead that's 6 damage, 0.6 s
  of pistol fire.
- A fight room has two waves of about 3 to 4 enemies (`GShared` 524-536 for floor 1, 1032-1046 for floors 2 to 4).

So the loop is: possess, spend about 20 s in a body, leave behind a free bullet wipe, shoot the next enemy for under
a second, and possess again. The user is right that you're almost never yourself.

---

## 1. The spirit meter

**What fills it:** damage **your own gun** does to enemies **while you're not in a body**. It's counted as a share
of each enemy's health, not in raw damage, so it fills at the same pace on every floor, difficulty and gun, and in
the Glass Cannon daily.

- What counts: your gun's bullets and everything they turn into. That means split shards, Storm Coil arcs, Crow
  Caller dives, Holy Water puddles, Whirligig whirls and Meteor Mortar blasts.
- What doesn't count: a possessed body's attacks, a Grave Brute body's charge, the blast when you leave a body,
  co-op bullet clashes, props, phantoms, and anything that hits a Gargoyle while it's stone.
- No extra for a kill. Damage past an enemy's last health point doesn't count.

**The sum** (new Shared function, `Shared.spiritGain(dealt, max, worth)`, tested in `tests/run.luau`):
`pips gained = dealt / max × worth / SPIRIT.perPip`.

- `max` is the enemy's starting health.
- `worth` is the number of players in the run when the enemy appeared (1 to 4), stored on the enemy at spawn
  (`Server/Enemies.lua` 93-100). With more players each enemy has more health (`1 + 0.35 × (players - 1)`, line 94)
  and the damage is shared out. Multiplying by the player count means each player earns pips at about the solo rate.
- For a boss or the mini boss, worth is `SPIRIT.bossWorth` × players.
- On the daily's Possession Party twist the gain is multiplied by `SPIRIT.partyFill`.

**How Mason wires it:**

- `damageEnemy(e, amount)` (`Server/Enemies.lua` 227) gets an optional third argument, `by`, the player whose gun did
  it. It records the health actually removed: health before minus health after the learner and Thistle clamps (240-244).
- It adds to that player only if they are in the run, not down, and not in a body (`Body == ""`) when the hit lands.
- Pass `by` from these places:
  - The bullet hit in `GServer` 1165 and 1174, only when `b.owner` is a Player and `Shared.ATTACKS[b.kind].gun` is
    true. Body attacks don't have `gun`.
  - The crow dive (`Server/Guns.lua` 84), the arc (258), the puddle (313) and the whirl (375), each with its owner.
  - A gun's lobbed bomb: `lobBomb` (`Server/Enemies.lua` 296) gets an owner argument, passed only when `attack.gun`
    (`Server/Guns.lua` 700). Body lobs (Digger, Mourner) pass nothing.
- The server keeps the exact value. The `Spirit` player attribute shows it rounded to 0.01 and is only set when the
  rounded number changes.

| Name | Default | What it does |
|---|---|---|
| `SPIRIT.perPip` | **2** | Enemies' worth of your gun's damage for one pip |
| `SPIRIT.maxPips` | **3** | Most pips you can bank. Anything past a full meter is lost |
| `SPIRIT.startPips` | **1** | Pips at the start of a run (set in `resetPlayer`, `GServer` 663-699) |
| `SPIRIT.floorPips` | **1** | Arriving on a new floor tops you up to at least this, never lowers it (`Server/Tower.lua` 151-155) |
| `SPIRIT.cost` | **1** | Pips one possession costs |
| `SPIRIT.bossWorth` | **6** | A whole boss or mini boss counts as this many enemies |
| `SPIRIT.partyFill` | **2** | Fill multiplier on Possession Party days |
| `SPIRIT.freeFirst` | **3** | Free possessions for a new player (section 4) |
| `SPIRIT.leaveSafe` | **0.3** | Seconds of safety after leaving on purpose (section 2) |

- **Between rooms:** the meter carries over, including a part-filled pip. It is reset only at the start of a run.
- **Target:** about **half of a fight spent in a body** (today it's nearly all of it). That is about **two
  possessions in a normal two-wave room**, roughly one a wave, for a solo player with a starting gun, and about the
  same for each player in a group.
- **The sums behind it:** a floor 1 room is about 7 to 8 enemies. If half the work is done with your gun, that's
  about 4 enemies' worth, or 2 pips. Add the pip you start with, and some rooms allow 3.
- **If it's too stingy:** lower `perPip` (2 → 1.5) first, then raise `startPips` to 2.
- **If it's too generous:** raise `perPip` (2 → 2.5) first, then lower `maxPips` to 2.

**What the player sees and hears:**

- **The pip row:** three small diamonds, about 18 px with a 6 px gap. Empty ones are a dark outline. The pip being
  filled fills purple from the bottom up. Full pips are bright purple (`PURPLE`).
- **A pip fills:** it pops (grows to 1.3× and back over 0.15 s), and the `soul` sound plays pitched up (speed 3,
  `GClient` 149).
- **A pip is spent:** that diamond flashes white and empties.
- **Pressing possess with no pip** while a weak enemy is in reach:
  - The server sends `"nopossess"` with a second value, `"spirit"` (today it sends no reason, `Server/Guns.lua` 822).
  - The pip row shakes for 0.3 s with a red tint.
  - A new sound plays: `nospirit = { id = 94978851787238, volume = 0.35, speed = 0.45 }`, a dull, low version of the
    ward sound's id.
  - A toast shows: **"No spirit left: shoot enemies with your gun to fill it"**. `special.noPossessWords` checks for
    this first (`GClient` 4322).
- **A purple enemy you can't afford:** its tag (`GClient` 7426-7431) reads **"no spirit"** in grey instead of
  "[E] possess" / "POSSESS!". On a phone, the POSSESS button stays dim even when you're in reach (`GClient` 7438-7446).
  A kneeling Hedgewarden and a new player's free possessions always show as takeable.

## 2. The one trim: leaving a body on purpose no longer clears bullets

**What changes:** pressing possess/LEAVE inside a body (`Server/Guns.lua` 807-808) still does the 4-damage blast
(times Bursting Out) and still heals with Soul Siphon. It **no longer clears enemy bullets**, and its safety drops from
1 s to `SPIRIT.leaveSafe` (0.3 s), just enough not to be hit on the frame you appear.

**What stays:** a body that **breaks** (worn out, `GServer` 1373, or shot to pieces, 643) works exactly as today: it
clears bullets within 12 studs, does the blast, heals with Soul Siphon, and gives 1 s of safety. Going into a body
keeps its 0.6 s.

**Why this one:** with the meter, going into a body is now paid for, so the entry is no longer a free escape. What's
still free is the panic button: leave when bullets close in, get a bullet wipe, then hop into the next body. A body
that breaks has already cost you the body, and dropping a player into a bullet field they didn't choose would feel
unfair. So the break keeps its protection.

**How Mason builds it:**

- `G.eject(player, noLeap, onPurpose)`. Only the remote at `Server/Guns.lua` 808 passes `onPurpose = true`.
- When `onPurpose` is true, skip the bullet loop (`GServer` 588-592) and use a new fx kind, `"leave"`, instead of
  `"eject"`. The screens' `"eject"` handler clears bullets locally (`GClient` 2531-2534), so it must not be sent.
  `"leave"` draws the purple ring at **10 studs**, the size the blast really hits, with the eject sound and no bullet
  clearing.
- The phantom crew's own eject (`Server/Phantoms.lua` 150-164) is unchanged.

**The cards afterwards:**

- **Bursting Out** is unchanged in code and text. It becomes the card that makes leaving early worth doing, because
  the blast is now the only reason to.
- **Soul Siphon** is unchanged: half a heart on any exit. Each heal now costs a pip, which keeps it in check.
- **New tip words:** the new-player tip at `GClient` 6192 promises "it blasts away nearby bullets", which would become
  untrue. Change it to **"Tap LEAVE (or press E) to jump out early: it hits enemies close by"**, keeping the
  phone/key wording the code already builds.

## 3. How it meets everything else

- **Graftvine, possessing from afar** (`Server/Guns.lua` 825, `how = "far"`): costs a pip, like any possession.
- **Graftvine leap** (`special.leftBody`, 598-609): costs a pip. With none, there's no leap. You come out normally,
  with the nospirit sound and the row shake, and no toast, because you've just landed in a fight and a toast is noise.
  The 3 s gap (`graft.gap`, `GShared` 159) stays. The meter now limits chains far more than the gap does.
- **Sturdy Hosts** (×1.5 body health, `Cards.lua` 37): unchanged. It gets better, because each pip lasts longer.
  That's fine: it's what the card is for.
- **Everlasting Host** (no wear, `Cards.lua` 55): unchanged. One pip now buys a body that lasts until it's shot to
  pieces (a Bonehead takes about 5 hits). It's strong but limited by pips, and it's legendary. Watch it in testing.
- **Hungry Hosts** (wear ×2, `Cards.lua` 52): unchanged. Its catch now bites harder (twice the pips per second in a
  body), which is honest for a risky card.
- **Long Reach and Brutal Hosts:** unchanged.
- **Cards that give pips:** none in this build. A pip card can come later if tests show the meter is too tight.
- **The Hedgewarden kneeling** (`Server/Enemies.lua` 258-261): possessing a kneeling mini boss is **always free**, so
  nobody is ever stuck at the "Possess it!" banner. (It can also still be shot dead, `Runs.lua` 51.)
- **Thistle** (weak at 60%, `GShared` 387) **and the Possession Party twist** (60% for everything, `GShared` 24 and
  1657): the cost is unchanged. A Thistle stays the quickest body to reach, but it costs the same pip. On Party days
  the meter fills twice as fast (`partyFill`), to suit the theme.
- **Phantom crew** (`Server/Phantoms.lua` 130-164): unchanged and no meter. Phantoms are the lobby's ghost crew,
  nothing they do is saved (line 15), and their bullets aren't owned by a Player, so they fill nobody's meter.
- **Two to four players:** each player has their own meter. Nothing is shared. A down player doesn't fill, and keeps
  their pips when revived. A late joiner starts at `startPips`. Anyone can still take any weak enemy (today's rule).
- **Daily runs:** the same meter. Only the Party twist changes it.
- **Continued saved run:** the meter is **not saved**. It is not added to `Shared.CARD_STATS` (`GShared` 1368), so
  `checkpointFrom` and `cleanCheckpoint` (1586-1619) never see it. A continued run starts its floor with `floorPips`.
- **Existing saves:** nothing new is read from a save, so old saves load unchanged.
- **Hall of Souls, Bestiary and badges:** unchanged. A possession still marks the Bestiary and awards the badge
  (`Server/Guns.lua` 589-592), including a free one.

## 4. New players

- **The exemption:**
  - At run start, `SpiritFree = SPIRIT.freeFirst` (3) if the player has never possessed anything
    (`not Shared.hasPossessed(Collected)`, `GShared` 29-35), or if the test switch `EnterTestNewPlayer` is on.
    Otherwise it's 0.
  - Each possession while `SpiritFree > 0` takes one from it instead of a pip.
  - It isn't saved. After a first run with any possession, the Bestiary shows they've possessed, so the next run has
    none.
  - The long "learner daze" (`Server/Enemies.lua` 262-268) is unchanged.
- **The pip row is hidden** while `SpiritFree > 0`. The meter fills in the background meanwhile, so it is usually 2 or
  3 pips by the time it appears.
- **One tip, once for good:** add `spirit = true` to `Shared.TIPS` (`GShared` 1225).
  - When: the first time a possession actually spends a pip, so the player reads it safely inside a body.
  - Words: **"Taking a body costs 1 spirit ◆. Shoot enemies with your gun to fill it."**
  - Shown as a 4 s purple toast, the same as the possession tip at `GClient` 6215, while the pip row pops into view.
  - Existing players see it once too, on their first paid possession.
- **Where the pips sit, on every device:** bottom centre, just above the body panel. The body panel is anchored at
  the bottom with its top edge 118 px up (`GClient` 324, `1, -48`, 70 tall), so the row is anchored at `0.5, 0` /
  `1, -124`.
  - Thumbs cover the lower corners, not the middle, so it stays visible.
  - It sits right above the body bar when you're in a body.
  - On a 375-tall landscape phone it's about 250 px down, below the character.
  - Nico checks it against toasts and the PC hint line.

## 5. Does this fix "there's never a choice which enemy to take"?

**Only partly, honestly.**

- A scarce pip creates a choice about **when** (now, or save it for the second wave) and **whether** (shoot this
  one dead instead).
- It barely touches **which**:
  - A press always takes the nearest weak enemy in reach (`Server/Guns.lua` 813-819).
  - Usually only one enemy is weak at a time.
  - Every body costs the same pip.
- Most players will still take whatever turns purple first, just less often.

**The smallest addition that would fix it (optional, NOT for this build):** tough bodies cost 2 pips.
- That means Grave Brute, Bulwark Knight, Orrery Golem, Thornback and Windup Soldier, a `spirit = 2` field on each
  enemy.
- The tag would show the price ("possess ◆◆").
- Then "take the cheap Bonehead now, or hold out for the Brute" is a real decision.
- It's one number per enemy plus the tag text. Build it only after the base meter has been played.

## 6. Barrel cards

| Step | id | Name | Text | Rarity | `once` | Effect |
|---|---|---|---|---|---|---|
| 1 | `double` (new) | Double Barrel | "Your gun fires two shots side by side" | legendary | yes | `ExtraShots` +1 |
| 2 | `triple` (kept) | Triple Barrel | "Your Double Barrel gets a third shot" | legendary | yes | `ExtraShots` set to `max(current + 1, 2)` |

**Icons:** `=` for Double Barrel, `≡` (unchanged) for Triple Barrel.

**Order:** step 1 goes in `Shared.CARDS` just before `triple` (`GShared` 1354).

**Dealing** (`Cards.lua` `cards.allowed`, 59-66):
- `triple` gets a new field, `needs = "double"`. It is only dealt if "double" is in your Cards.
- `double` is only dealt if you hold neither `double` nor `triple`.
- `once` stays on both. The existing `once` check (line 61) already stops each one twice.

**Why triple's effect is `max(current + 1, 2)`:** a saved landing hand is offered again without passing through
`allowed` (`Party.lua` 508-511, `Cards.lua` 118). An old save's hand may still hold `triple` for someone without
Double Barrel. They must get the three shots the card promised, not one.

**Odds:** there are three legendaries for a slot (double, phoenix, everlasting).
- Chance of Double Barrel in a normal hand: about 1 - (1 - 0.06/3)³ ≈ 6% (`CARD_ODDS`, `GShared` 1362).
- Over a five-floor climb (about 14 hands: `CARD_ROOMS` 2 a floor plus the landings), there's roughly a 55% chance
  of seeing it, and much less of reaching Triple Barrel.
- Triple Barrel becomes a late treat instead of a first-floor jackpot.

**Angles** (`Shared.shotStats`, `GShared` 1382-1388):
- **ExtraShots = 1:** the gun's shot nearest straight ahead is split into two, at that angle −3° and +3°
  (new constant `Shared.DOUBLE_BARREL_SPLIT = 3`, next to `Shared.CARD_STATS`).
  - Pistol `{0}` becomes `{-3, 3}`.
  - Bone Buster `{-16, -8, 0, 8, 16}` becomes `{-16, -8, -3, 3, 8, 16}`.
  - Bone Boomerang `{-26}` becomes `{-29, -23}`.
  - Why 3°: at 10 studs the two shots are about 1 stud apart, clearly two. At 30 studs each is only 1.6 studs off
    your aim, so both still hit a Bonehead (radius 1.6 + shot 0.45). A wider split would miss small enemies at range,
    because neither shot goes straight down your aim.
- **ExtraShots ≥ 2:** today's loop, unchanged, so it's still 0, +14°, −14° for a pistol. Anyone already holding
  Triple Barrel sees exactly what they saw before.

**Damage per shot:** unchanged, full damage each.

**Everything else that reads them:**

| Thing | What it must do |
|---|---|
| Saved runs | Nothing. They store the `Cards` string and `ExtraShots` in `stats` (`GShared` 1587-1589). Restoring sets the attribute directly (`Party.lua` 485-492) and never re-applies card effects, so a saved Triple Barrel keeps `ExtraShots = 2` and three shots. |
| HUD card list (`GClient` 7374-7394) | Hide `double` when `triple` is also held, so the list shows one "≡ Triple Barrel", not both. |
| Firing Range | Nothing. Cards are cleared on return to the lobby (`resetPlayer` at `Runs.lua` 279 and `Party.lua` 565), and the range uses the same `shotStats`. |
| Daily | Nothing. It deals cards the normal way, and no twist touches `ExtraShots` (`GShared` 1654-1660). |
| Bestiary gun bars | Nothing. `Shared.gunStats` (1243-1246) ignores cards. |
| Analytics | `CardPick` logs `double` as its own id (`Cards.lua` 94). Expected. |

## 7. What to test

**Piper, in Studio** (with `EnterTestRunServer = "normal"`):

1. A new run shows 1 pip. Shooting enemies with the pistol fills it. Shooting while in a body doesn't.
2. With 0 pips, pressing possess next to a weak enemy:
   - doesn't possess;
   - shows "No spirit left…";
   - shakes the row and plays the dull sound;
   - shows the enemy's tag as "no spirit".
3. Possessing spends exactly 1 pip. The row never shows more than 3.
4. Leave a body on purpose next to enemy bullets: the bullets stay, and enemies close by take the blast. Let a body
   wear out next to bullets: the bullets are cleared.
5. Count possessions and roughly time body vs. own form in two floor 1 rooms with the pistol. The target is about 2
   possessions and about half the time in a body. Report the numbers.
6. These guns must fill the meter: Meteor Mortar, Crow Caller, Holy Water Sprayer, Whirligig, Storm Coil, Rose
   Window, Starcaller. Use attributes to stand in for owning them.
7. Graftvine:
   - a far possession costs a pip;
   - with 0 pips, leaving a body doesn't leap;
   - with a pip, it leaps and spends it.
   (The graft must be weak first: lesson from floor 5.)
8. The kneeling Hedgewarden can be possessed with 0 pips.
9. With `EnterTestNewPlayer`:
   - the pip row is hidden;
   - 3 possessions are free;
   - the 4th spends a pip, shows the spirit tip once, and shows the row.
10. Barrel cards (use the Dev tools or attributes to deal them):
    - Double Barrel gives two even shots (pistol ±3°, Buster six shots);
    - Triple Barrel only appears after Double Barrel and gives 0/±14°;
    - the card list shows one entry;
    - a save made with the old Triple Barrel continues with three shots.
11. The Possession Party twist fills the meter about twice as fast.
12. No new errors in the output after each test.

**Only the user can judge:**

- Is it still fun, or does the meter feel stingy? (Two real players, and a phone.)
- Does being yourself half the time feel like a good change of pace, or like being kept out of the fun part?
- Is leaving on purpose without the bullet wipe fair, or does it feel like a trap?
- Are the pips readable at a glance on a real phone mid-fight?
- Does Double Barrel at ±3° feel like a real legendary?

## 8. Open questions for the user (taste only)

1. **The meter's name on screen.** Default: "spirit". It must not be "souls", which is already the money.
2. **Leaving on purpose.** Default: no bullet clearing and 0.3 s of safety. The softer alternative is a small clear
   (6 studs instead of 12).
3. **Tough bodies costing 2 pips** (section 5) after this has been played? Default: not built.

## What it costs to build

- **Mason, in three jobs** (the "two or three steps a job" lesson). About 250 to 350 lines in all, no new files.
  - **Job A:** `Shared.SPIRIT`, `Shared.spiritGain`, the split angles in `shotStats`, the two barrel cards and their
    dealing rule, with tests in `tests/run.luau`.
  - **Job B, the server:** the meter, the `by` argument, the costs, the free cases, the on-purpose leave and the
    `"leave"` fx.
  - **Job C, the screen:** the pip row, the tag, the button dimming, the toast and sounds, the tip, the new LEAVE
    words, and the card list.
- **Quinn** reviews each job, especially co-op credit and the saved-hand edge.
- **Piper** runs section 7.
- **Nico** checks the row and the words at phone size.
- **Clay** isn't needed.

## What could go wrong

- **A gun that doesn't fill the meter:** any damage path missed in section 1. Test 6 covers the odd ones.
- **Feeling stingy on floor 1.** The two dials are named above.
- **Everlasting Host with a full meter** may still mean long stretches in bodies. Watch it.
- **The `"leave"` fx on an older client:** it does nothing (an unknown kind), which is harmless.
