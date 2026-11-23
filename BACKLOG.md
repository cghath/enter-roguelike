# Spire of Souls: backlog

What to work on next, ranked by what matters most to players. The Manager keeps this up to date: new items go in
when they're found, and finished ones move to "Done recently" at the bottom. Started 2026-11-10 from what was
already known to be open; the older audit notes in `docs/` weren't re-checked line by line.

How it's ranked:

1. **Could cost a player their progress or break a session.**
2. **New players and phones.** Most Roblox players are both.
3. **Feel and polish.** Things a regular would notice.
4. **Housekeeping.** Players never see it, but it keeps the project healthy.

Who: the team member who'd do it (see `TEAM.md`). "You" means the user.

---

## The big job: a new level, four new guns and a gun review

**Merged into main on 2026-11-11 on the user's say-so, together with the spirit meter (item 29) and the first hit
effects (item 28), before the user's first playtest of any of them. Publishing is the user's step: Ctrl+S, then File →
Publish to Roblox, then restart all servers (see `docs/REPORT-2026-11-10.md`, section 5).**

**Where it stood at the end of 2026-11-10: built, reviewed, played in Studio by one tester, and committed on the branch
`floor-5-dawnlit-garden`. Not merged, not pushed, not published. The models were imported and filed in Studio on
2026-11-10 (see the end of `docs/FLOOR5-ART-NOTES.md`), and so were the five mosaic pictures. It is waiting on
the user: play it, decide. The full account is in `docs/REPORT-2026-11-10.md`, and what only people can test is in
`PLAYTEST.md`.**

Asked for by the user on 2026-11-10, to be led by the Manager while the user is away. Standing instructions for it:
commit finished work to a new branch (the user isn't reviewing each step); never merge to main, push or publish.

Decided by the user: it is **floor 5**, above the Clockwork Belfry, with a new final boss. Dana proposes the theme.
It is planned **and built** on a branch, Blender models included (the user imports them on return). The user also
wants **things worth stopping for**: sights in the level that make a player pause and look before moving on, and
possibly things to interact with, such as a painting or a message on a wall.

**What "done" means for this job**

1. Dana's plan is written in `docs/`: the level's theme, rooms, enemies and boss, and the four guns, each with one
   line on what makes it unlike every gun already in the game. It also lists the level's "stop and look" pieces:
   at least one in most rooms, and at least three the player can interact with (a painting, a message on a wall,
   or better ideas), each with what it shows or says.
2. The gun review is written in `docs/`: every existing gun marked keep, improve or cut, with a one-line reason and,
   for "improve", what would fix it. Nothing is cut or changed in the game by this list.
3. The level can be played from its first room to beating its boss in Studio, with its own enemies. Simple shapes
   stand in wherever a Blender model is needed. The "stop and look" pieces from the plan are in the level, and the
   interactive ones work by key, touch and controller.
4. All four guns work in a run and in the Firing Range, by mouse, touch and controller.
5. Quinn has reviewed the code; each finding is fixed or listed as open with a reason.
6. Piper has played the level and fired each gun in Studio and reported what was seen.
7. Nico has checked the new screens, messages and buttons as a phone player.
8. Clay's models are built and exported, with the full import path for each. (Importing needs the user.)
9. `python tools/check.py` passes, and everything is committed on its own branch.
10. A report for the user says what's done, what isn't, and what needs them: imports, a two-player and phone test
    (added to `PLAYTEST.md`), and publishing.

Not done until the user has: imported the models, played it, and published.

**Ground rules for the job** (the Manager's defaults, told to the user on 2026-11-10; the user can change any)

- **Size (changed by the user, 2026-11-10):** floor 5 is slightly bigger than floor 4, a room or two more, and it
  has a **mini boss** partway through as well as the final boss. Three or four enemies of its own, a landing with
  the merchant and a card pick. It's harder than the Belfry. Dana's plan says where the mini boss sits, what makes
  its fight different from the final boss, and what beating it gives the player.
- **A gun counts as unique** only if Dana can say in one sentence what the player does with it that no existing
  gun asks of them, checked against the gun table in `GShared.lua`. A stat change (faster, stronger, more shots)
  doesn't count. Whether it's exciting is the user's call when they play it.
- **The new guns** are found on floor 5 first and then sold at the Forge, like every other floor's guns.
- **Nothing a player has already earned is taken away.** Existing saves must load unchanged. Anyone who already
  unlocked Hard or Nightmare keeps it; from now on the unlock comes from beating the floor 5 boss.
- **At the very end (asked by the user, 2026-11-10): put the PC to sleep.** Sleep, not shutdown: the user chose it
  so Studio stays open and no Studio-only work is lost. Only after everything is committed and the report is
  written to `docs/REPORT-2026-11-10.md`. Stop any playtest first. The report still says how to rebuild the floor 5
  map (which builders to run) and lists every model waiting to be imported, in case Studio closes anyway.
- **When to stop:** each piece gets one build pass and one fix pass. Anything still wrong after that is written
  down as open, not chased. If Quinn finds something that could cost players their progress, that piece stops
  until the user is back.

---

## The full audit, 2026-11-17 (asked by the user)

All seven of the team audited the project from their own seats. The whole thing, with each seat's findings, is in
`docs/AUDIT-2026-11-17.md`. Nothing was changed. What it asks for, in order:

| Step | What | Who | Status |
|---|---|---|---|
| Today | Back up the place (a dated `.rbxl` outside the repo, and re-run `tools/backup.lua`: the copy in `backup/place` is from 2026-10-26, before floors 4 and 5). Confirm the 2026-11-12 batch is published with servers restarted (item 39). Write down which tool and plan made the AI-generated enemies and guns, and its terms | You, with the Manager | Backup saved by you 2026-11-17 with File → Download a Copy (Studio has no "Save to File As" for a place opened from Roblox), and the game published the same day. Do the same before each publish that changes a map or an import. Still yours: the note on the AI tool. Refreshing `backup/place` with `tools/backup.lua` is optional now that a full `.rbxl` exists |
| Batch 1 | Small and safe: error guards in both frame loops and around building a save (audit B); the cheap cheat fixes (D); the three balance fixes: Triple Barrel weaker than Double on one target, Berserker stacking without limit, the no-hit heart uncapped (F); "Loading your save…" on the way home | Mason, Quinn; F needs your yes | Built, reviewed and merged into main 2026-11-17; smoke-tested in Studio on PC by the Manager; published by you 2026-11-17. Your checks are in `PLAYTEST.md`. Left for later from it: retry a failed load every 30 s and keep retrying a failed leave-save (Mason has the plan); the merchant stall still sells on an unloaded save; the phone ROLL button doesn't dim while recharging; a few lobby places still look "locked" while a save loads; a moving cheat's rolls are still trusted, as before (only server-decided hits closes that) |
| Batch 2 | The phone: camera 25% closer on phones with a Near / Normal / Far setting, a dark disc under every enemy, a thicker health bar, screen-edge arrows, floor 5 recolours (A, item 42); the phone screen fixes (H, item 41) | Mason, Clay, Nico; one import | Not started |
| Batch 3 | Phone load, from real numbers: lighter bullets, trees, flagstones and gun textures; less per-frame work (I, items 7 and 36). Decide whether to load one floor at a time | You (numbers), Clay, Mason | Waiting on a phone test |
| Before public | Saving that tells the truth (C); run settings a player can't forge (E); saved runs that resume, not replay (G); the server decides hits; a release routine with a staging place (J, item 3); the store page and the records (K, item 18) | Team | Not started |
| Your call | Friends first, or solo first? It decides whether the ghost revive, Continue catch-up, friend-first WATCH and a kinder daily move up | You | Open question from Dana |

---

## Floor 1 polish (asked by the user, 2026-11-23)

The first level a player sees should look the nicest. Clay and Nico reviewed pictures of three of its eight rooms
from the game camera, beside floor 5. A backup branch was pushed first: `backup/2026-11-23-before-floor-1-polish`
(code and art only; floor 1's map lives in the place, covered by the user's 2026-11-17 Download a Copy).

| Step | What | Who | Status |
|---|---|---|---|
| A | No new art. The door arrow no longer prints through a banner's words; the Gun Rack sign reads whole and is bigger on phones; calm ground outside the rooms (2,301 parts down to 138); warmer walls, posts and pillars against the purple floor; softer tile lines; duller bones; fainter light pools; the boss room no longer flooded green (its four braziers carried strong green lights) | Mason x2, Quinn, the Manager in Studio | Built, reviewed and merged into main 2026-11-23; saved and published by you the same day. Seen working in Studio on PC by the Manager. `CryptPolish` has an `undo()`. Your checks are in `PLAYTEST.md` |
| B | A crypt kit from Blender, looks only: wall-top edging with corner blocks, pillars and door posts, coffins, bone piles, braziers and a throne (eight pieces, 1,148 triangles a set; about 22,000 across the floor). No door arch (it would hide the bar gates from above) and no banners (thin slots from above). New Edit-mode `CryptKit` lays 263 kit pieces over floor 1, keeps the solid posts and pillars for collision but invisible, and moves the 260 replaced plain parts to `ServerStorage.CryptKitHeld` | Clay, Mason, Quinn, the Manager in Studio | Built and reviewed on branch `crypt-kit`, 2026-11-23; imported by you and placed in the open place. Seen in a Studio test run on PC: Bone Hall and the boss room. Build, build again and undo all checked: undo puts floor 1 back exactly. Merged into main 2026-11-23. In the open place, kept once you press Ctrl+S |

Left from step B, small: the one coffin in Bone Hall with its lid knocked askew is now closed like the others; kit door posts are 3.6 wide over a 3-wide solid post, so a bullet sinks 0.3 into one before it stops.

Left from step A, small: the brazier fires are still bright discs from above (orange now, not yellow), and red
barrels with yellow tops sit near them; the "INTO THE CRYPT" sign on the Entrance floor is a hand-placed part and
repeats the banner; nobody has looked at the other five rooms, or at any of this on a phone.

## What the team would do next (asked by the user, 2026-11-11)

Five of the team answered from their own seats. All five said the same thing first: **play what was merged before
building more on top of it.** Floor 5, the spirit meter and the hit effects have been read but barely played.

1. **You play it** (nothing else moves the game forward as much): about 20 minutes alone on PC, 15 on a real phone,
   and one run with a friend from floor 1 to floor 5 with Leave and Continue. The lists are in `PLAYTEST.md`.
2. **A small safe batch while you play** (nothing here changes how the game plays): a dev-only frame-rate readout
   for the phone test (Mason); items 20, 23 and 32; the lobby's GUNS and music buttons moved off the move stick on
   phones (Nico); a save from a newer version kept, not dropped, by an older server (Quinn); and the floor 5 room
   pieces placed so its walls stop being plain boxes (Clay, then Mason: item 25).
3. **After your playtest:** one tuning pass on the spirit meter and the Hedgewarden (Dana, items 19, 29, 31); then
   the rest of hit feel (bold sounds by material, a better kill); then the first slice out of the 7,900-line screen
   script so later changes are safer (Mason).
4. **Before the game goes public:** the server should decide when a player is hit (today the player's own screen
   reports it, so a cheat could be unhurtable: large, Quinn and Mason); tell players when saving is down; a real
   reason to bring a friend, since no card or rule mentions a teammate (Dana); the staging copy (item 3).

Not now, by agreement: floor 6, more guns, more cosmetics, more tutorial tips, the gun review changes (item 15).

---

## 1. Could cost progress or break a session

| # | What | Why it matters | Who | Status |
|---|---|---|---|---|
| 1 | Publish the 2026-11-09 fixes to the live game | The Continue, Watch and Leave run fixes aren't live until published | You | Done: later publishes included these (the user has published and playtested since) |
| 2 | Two-player test of saved runs and Watch | Fixes for losing a save were only tested alone in Studio | You + a friend, from `PLAYTEST.md` | Not started |
| 3 | Start using a staging copy of the game | Changes go straight to the live game today, so a bad publish reaches every player | You (one-time setup, steps in `README.md`), then Reed reminds | Not started |
| 4 | Retry the table dodge that threw a player over the wall | A guard was added but the launch was never reproduced, so it may still happen | You, from `PLAYTEST.md`; Piper if it can be reproduced in Studio | Not confirmed |

## 2. New players and phones

| # | What | Why it matters | Who | Status |
|---|---|---|---|---|
| 5f | The guns book can't be opened during a run on a phone or controller | The big map now opens on a controller (D-pad up); the guns book is still hidden in a run on a phone, and a controller only opens it in the lobby. Decide whether that is on purpose or add a way in | Mason | Half done (checked by Nico 2026-11-11) |
| 42 | Enemies are hard to see on a phone: the camera is too far | A tester's complaint, passed on by the user 2026-11-13. The run camera is one fixed distance on every device (`GClient.client.lua`, offset 0, 64, 26), so everything is about a third the size on a phone. Options given: a closer camera on phones by default, a Near / Normal / Far setting, floor rings under enemies, a camera that fits the room. The Manager's pick is the first two together. Worth asking the tester: size, or enemies blending into the floor, and on which floor? | You decide, then Mason and Nico | Waiting on you (said "not yet" 2026-11-13) |
| 41 | INVITE A FRIEND probably sits over the jump button on phones | Same spot problem WATCH A RUN had; found by Mason on 2026-11-12 after the lobby row was moved | You look on a phone, then Mason | Not checked |
| 6 | Phone and controller check of the new Leave run button and settings panel | Built and tested on PC only | Nico (reading), then you on a real phone | Not started |
| 7 | Frame rate on a phone in the busiest rooms | Bullet-hell rooms are the heaviest thing the game draws; never measured on a phone | You (real phone), then Mason if it's slow | Not started |

## 3. Feel and polish

| # | What | Why it matters | Who | Status |
|---|---|---|---|---|
| 8 | Judge the new gun sounds | Each gun got its own sound; you haven't said yet whether they feel right | You | Waiting on you |
| 9 | Soul Forge sign board is still orange, and the Firing Range plaque is dark | They don't match the new sculpted signs on the other buildings | Clay, then Mason | Not started |
| 28 | Hit feel: what happens when a shot lands on an enemy | Asked by the user 2026-11-11. Ideas, costs and phone notes are in `docs/HIT-FEEL-IDEAS-2026-11-11.md`; section 5 has the combined first pass of five. Two real problems found on the way: blocked and stone hits look like clean hits, and on a low-quality phone most hits draw almost nothing | You pick, then Mason, Nico and Piper | Decided 2026-11-11: no damage numbers, a notch on the existing bar, bold sounds. The first three (blocked hits, visible hits, the turning-weak moment with the notch) are built on branch `hit-feel`, reviewed by Quinn and Nico, not seen on screen by anyone: your checks are in `PLAYTEST.md`. Still to do after you've played them: hit sounds by material (needs about eight sounds picked), a better kill, chips, the per-enemy lines |
| 32 | Older purple hit rings blur what purple means | The Grave Lance's and Changeling's hit rings are purple on every hit, more visible than the new turning-weak ring; purple should mean "take it" (Nico, 2026-11-11) | Mason, a recolour | Done on branch `safe-batch`: the Grave Lance's ring is bone, the Changeling's green. Their sparks, the Changeling's swap effect and the bullets themselves are still purple by design; Nico notes a colour-blind player may still read the Lance's as "weak" |
| 33 | One hit-sound limit is shared by the whole run | A teammate's very fast gun can use up most of it, so your own hit sounds drop out (Quinn, 2026-11-11). Give your own shots their own small limit if it's noticeable | You notice it or not, then Mason | Not confirmed |
| 29 | Possession feels too easy: a possession meter? | Raised by the user 2026-11-11. Today any ordinary enemy under 40% health can be possessed at once, with no cost or wait, and going in and out gives free safety (0.6 s unhurtable going in; coming out clears nearby bullets, hurts nearby enemies and gives 1 s unhurtable). The user chose a meter plus one trim (2026-11-11). Built on branch `soul-meter`: plan in `docs/SOUL-METER-PLAN-2026-11-11.md`, questions for you in `PLAYTEST.md`. Not merged, pushed or published | You play it and say keep, tune or drop | Built, waiting on you |
| 30 | Triple Barrel was too strong to get in one pick | Asked by the user 2026-11-11. Now Double Barrel first, and Triple Barrel only once you hold it. On branch `soul-meter` | You judge it in play | Built, waiting on you |
| 31 | Tough bodies could cost two spirit | Dana's answer to "there's never a choice about which enemy to take": the meter makes you choose when, not which. Not built; decide after playing the meter | You, then Dana and Mason | Idea |
| 19 | The Hedgewarden fight is too long | 161 s to kill with the Pistol shooting only while it's stuck (kneel at 103 s); the design aims for 60 to 90 s. Lower its health again or lengthen the 1.4 s it stays stuck | You judge it first, then Dana and Mason | Open after the fix pass |
| 34 | Tables flip by tapping them, with an outline in place of the button | Asked by the user after the 2026-11-11 phone playtest: the Roblox "Flip Table" bubble was intrusive. Now the nearest table gets a sky-blue outline; a phone tap flips it; F and the controller's X still do; a mouse click doesn't | You, from `PLAYTEST.md` (real phone) | Merged into main 2026-11-12, reviewed, not seen running |
| 35 | Where does the stone balustrade go on floor 5? | The one room piece not placed: a low rail inside a room would look like cover that shots fly through. Ideas: in place of the Landing's south flower beds, or round the Fountain Court's ring | You decide, then Mason | Idea |
| 36 | Floor 5's floor stones are still plain | The Blender flagstone is 664 triangles and there are 744 of them (about 490,000 triangles). One switch in `Garden.lua` (`FLAGSTONES`) turns them on. Wait for a phone frame rate from the new readout, or have Clay make a cheaper stone | You (frame rate), then Clay or the Manager | Waiting on a number |
| 37 | Import the smoother hedges and root tangle | Clay rebuilt five pieces at the same sizes: `C:\Users\My Little Pony\Documents\Roblox\Enter\art\export\garden_kit_smooth.glb`. Import at scale 1, then the Manager files them and rebuilds the map | You import, then the Manager | Waiting on you |
| 38 | The bramble wall secret on floor 5 may stand out now | `Secrets.lua` still builds it as a plain block, between hedges that are now Blender pieces 0.3 thicker and taller (Quinn, Mason) | You look, then Mason | Not checked |
| 20 | "You possessed the Hedgewarden!" never shows | The room-cleared messages took its place, on every floor when the last enemy was possessed | Mason | Fixed and merged 2026-11-12, not seen running |
| 21 | Hall of Souls statues for the five floor 5 creatures | Plan step 9, not built; the game notes it once in the output | Clay, then Mason | Not started |
| 22 | Floor 5 music and gun sounds | The floor and its boss reuse old tracks; the four guns reuse old sounds at new pitches | You (pick tracks), then Mason | Not started |
| 23 | Small floor 5 leftovers | Grave Lance's model reaches into the Hall of Arms wall; Forge name labels pile up from above; the plan's numbers are out of date. (The journal's last-page line is fixed on branch `safe-batch`.) | Mason, Dana | Open |
| 25 | Use the twelve Blender room pieces on floor 5 | Hedge blocks, balustrade, pergola arch and the rest are imported (`ServerStorage.GardenKit`, `Kit_...`) but the map builder still draws walls and hedges as plain parts | Mason (`Garden.lua`), then the Manager re-runs the builder | Done 2026-11-12: eleven of twelve pieces placed, the map rebuilt in Studio and looked over by the Manager (solid parts unchanged at 1,104; the Glasshouse's panels made two-sided so its near wall shows). Needs Ctrl+S and a publish. See 35 to 38 |
| 27 | The Heartwood's blossom ring may hide players near the trunk | The real canopy is about 23 studs across, well past the boss's 7-stud radius; the stand-in was kept inside it | You judge it in play, then Mason or Clay | Not checked |
| 10 | More cosmetics bought with souls | Noted in the 2026-11-03 audit as wanted content, not a fix | Dana (plan first) | Idea |

## 4. Housekeeping

| # | What | Why it matters | Who | Status |
|---|---|---|---|---|
| 24 | Find what asset 73359105122587 is | A warning, "No asset content representation found", three times in one playtest. The same warning showed for many freshly imported floor 5 textures on 2026-11-10 while they still drew correctly, so this is probably a new upload Roblox was still preparing | Piper, only if it keeps appearing | Probably harmless |
| 11 | Find what asset 203785492 is | A "wrong type" warning prints three times on every start; harmless so far, but unidentified | Piper | Not started |
| 39 | Publish this batch before any release that adds a floor, gun or skin | The "older server keeps newer saves, guns and skins" protection only works once it is on every server. Until then an out-of-date server still wipes a newer saved run and newer purchases (Quinn, 2026-11-12) | You (publish), Reed reminds | Published by you 2026-11-17, together with audit batch 1. A server that was already open keeps the old version until it empties; with only testers on, that sorts itself out once everyone has left and rejoined |
| 40 | Small things an older server still loses | What you're wearing (trail, possess style, skin) is taken off if the server doesn't know it, though you still own it; a newer setting goes back to its default; a newer tip can show again. Also a save's `seen` list isn't type-checked and a bad entry could stop a profile saving (Mason, 2026-11-12) | Mason, when next in `Saves.lua` | Low |
| 12 | The last player to leave a run server is sent home twice | Found in the 2026-11-09 audit; no effect a player can see | Mason, when next in that code | Low |
| 13 | Commit the team files | `TEAM.md`, `BACKLOG.md`, `PLAYTEST.md` and `.claude/agents/` aren't in git yet | Reed, on your yes | Done: all are tracked (Reed, 2026-11-17) |
| 15 | Decide on the gun review | `docs/GUN-REVIEW-2026-11-10.md`: Dana recommends improving five guns (Coffin Nailer, Bone Buster, Grave Lance, Rose Window, Second Hand) and cutting none; 18 of 23 are fine. Nothing has been changed | You decide, then Mason | Waiting on you |
| 16 | Crow Caller: a shot that misses gives more damage than one that hits | Found by Dana while reviewing guns; not checked by anyone else yet | Quinn to confirm, then Mason | Not confirmed |
| 17 | Hot Rounds and Berserker cards don't boost crow or holy-water puddle damage | Found by Dana; only Cracked Skull does. May be deliberate | Dana to say if it's a bug | Not confirmed |
| 18 | README is out of date | Says three floors; leaves out floors 4 and 5 and Storm Coil; says the backup in `backup/place` is current (it's from October); no tool versions or new-PC setup. Full list in `docs/AUDIT-2026-11-17.md`, Reed's section | Reed | Not started |
| 14 | Look at where players quit, once there are players | The game already records a run funnel; nobody reads it | Nobody yet (a data role, added when there's data) | Later |

---

## Done recently

- 2026-11-11: backlog items 5a, 5b, 5c, 5d, 5e and 5g (teach ROLL and WARD, keep the possession tip from being
  overwritten, say what souls are for, drop the "Hit!" wording, three wording fixes, the solo "RUN OVER" message).
  Built on 2026-11-10 in the new-player tips change; Nico confirmed each in the code on 2026-11-11. Not yet seen on a
  real phone. Still unchecked from 5g: the welcome banner partly covering the START HERE sign.

- 2026-11-10: Nico's first-five-minutes review as a new phone player (was item 5). Joining, the portal, possession
  and the card pick are in good shape; the problems found are items 5a to 5f above. All from reading the code.

- 2026-11-09: seven audit fixes (one Continue at a time, Watch after leaving, settings cursor, Leave run message,
  Firing Range blades, ricochets and charged shots for viewers, range shot limit). On GitHub; live once published.
- 2026-11-09: saved runs (leave and continue from the floor you reached, same card offer, stall purchases kept).
- 2026-11-09: sculpted building signs, the Blender raven, shared Firing Range shots, Leave run.
