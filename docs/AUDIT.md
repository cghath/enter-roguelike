# Audit, 2026-10-23

A workflow audit of every script in `src/`, run after floor 3 was added. Four reviewers each covered one area (server gameplay, security and saves, client correctness and performance, data consistency and workflow). An independent skeptic then re-checked each reviewer's findings against the code. Every finding below was confirmed in the code, except two marked *plausible*, which depend on runtime behaviour.

Status: **Fixed** means it was fixed and smoke-tested in Studio the same day. **Open** means it is waiting on a decision or a later session.

## Summary by area

- **gameplay**: The core loop (run reset, runId guards on delayed callbacks, wave/door flow, boss death, landing/merchant) mostly holds together. The serious problems are at the edges between systems. The worst one: fight rooms on a floor the group is leaving can still start during the 25-second stairs wait, and that can strand players who already climbed. Floor 3 adds two concrete problems. Orbs are worn down by enemy bullets, so the Eclipse and the floor's enemies pop them on their own. Secret passages give a spot where enemies stop targeting you. There is also a card-hand clash between the shrine and room cards.
- **security**: The remote handlers are in good shape for a beginner project. Every handler type-checks or bounds its inputs. Shots are limited by cooldown and clip, rolls and blanks are rate-limited, card and merchant picks are tied to a server-side hand or key, and possession range, hit distance and charge are all worked out from server state. The real risks are in saving: concurrent fire-and-forget saves whose data is captured before retries, a leave-time save that is skipped while another save is still in flight, and no session lock or version check across servers. Two cheap economy exploits also stand out: leaving before a wipe keeps all of the run's souls, and the hit-report backup check can be dodged. A few smaller trust gaps remain: the shot origin slack, the lantern soak radius, and the CreatorId dev check.
- **client**: The client mostly holds up: per-frame work is batched (BulkMoveTo, enemy targets gathered once per frame, flames limited by distance), effect connections disconnect themselves, and the bullet and casing pools are capped or reused. The serious problem is UI state: after you pick a card at the Hidden Shrine, nothing ever closes the full-screen card overlay. That blocks mouse and touch shooting, so a solo run is effectively over. The new floor-3 code has two concrete bugs: the orrery arms spin around a horizontal axis instead of a vertical one, and enemy bullets set off the star orbs. The rest are smaller costs and visual issues: lobby animations still run during fights, the mirror map is wrong above floor 1, split shots kick the owner's gun, the beam warning line goes through walls, and the GUNS button sits where the left thumb rests on phones.
- **consistency**: The shared tables mostly line up. Every fight room on all three floors has LAYOUTS, ROOM_TIER and a wave pool. Every corridor joins real doors that line up. SECRETS point at real rooms and sides. Floor-3 pillars stay clear of the fixed orrery, projector and pool, the star tiles and the doorways. Every possessable kind has an ATTACKS entry, SOULS, a POSSESSABLE and COLLECTION entry, a bullet look, an animation branch and a working EnemyModels rig (checked in Studio). The real problems are floor-2/3 content the older code or Studio assets never caught up with: orbs left out of the enemy-bullet exclusion, the Hall of Souls missing 8 of 16 displays (confirmed in Studio), a Crypt-only mirror map, a mis-numbered run funnel, a meaningless armory seal on floor 3, and a Hall of Arms that is exactly full. The workflow is the bigger risk: a 205,676-character, 191-top-level-local GServer that can't be restored from the repo by setting Source, a one-way script-only export that leaves every model and map out of git, and no automated checks at all.

## Findings

| # | Status | Severity | Area | Finding | Where |
|---|---|---|---|---|---|
| 5 | Fixed | medium | consistency | GServer has outgrown both hard limits (205,676 chars, 191/200 top-level locals): split it into ModuleScripts by area | `src/ServerScriptService/GServer.server.lua:681` |
| 17 | Open | low | consistency | The repo is a one-way export of scripts only: models and maps aren't versioned, deleted scripts linger, and GServer can't be restored from git | `tools/export.lua:13` |
| 18 | Open | low (plausible) | consistency | No automated checks: add a GShared consistency test plus a Studio smoke run (it would have caught the orb, Bestiary, armory and Hall findings) | `src/ReplicatedStorage/GShared.lua:320` |
| 1 | Fixed | medium | security | Concurrent saves can be lost or land out of order; leave-time save is skipped when another save is in flight | `src/ServerScriptService/GServer.server.lua:307` |
| 2 | Fixed | medium (plausible) | security | No session lock or version check: a quick server hop can overwrite newer progress with a stale load | `src/ServerScriptService/GServer.server.lua:314` |
| 3 | Fixed | medium | security | Leaving the game before a wipe keeps 100% of the run's souls, dodging the half-souls penalty | `src/ServerScriptService/GServer.server.lua:3390` |
| 4 | Fixed | medium | client | Bestiary models and lobby gun pickups are animated every frame even during runs | `src/StarterPlayer/StarterPlayerScripts/GClient.client.lua:1584` |
| 6 | Fixed | medium | consistency | Hall of Souls has displays for only 8 of the 16 BESTIARY_KINDS; floor-2/3 enemies never appear and the client skips them without a warning | `src/StarterPlayer/StarterPlayerScripts/GClient.client.lua:1614` |
| 7 | Fixed | low | gameplay | Player damage still lands after a wipe: a boss can die after runOver, showing victory or stairs, reviving everyone and even paying the daily | `src/ServerScriptService/GServer.server.lua:3106` |
| 8 | Fixed | low | security | Hit-report backup check can be dodged: tiny 0.5-stud reach, a miss count that resets, and selective reporting | `src/ServerScriptService/GServer.server.lua:4789` |
| 9 | Fixed | low | security | Shot origin accepted up to 8 studs from the player with no line-of-sight check (shoot past walls and cover) | `src/ServerScriptService/GServer.server.lua:3772` |
| 10 | Fixed | low | security | Lich's Lantern soak accepts any bullet within ~12 studs in any direction | `src/ServerScriptService/GServer.server.lua:3579` |
| 11 | Fixed | low | security | Dev powers granted by matching UserId against game.CreatorId (wrong for group-owned games) | `src/ServerScriptService/GServer.server.lua:3972` |
| 12 | Fixed | low | client | Scrying mirror draws only the Crypt's layout; runners on floors 2 and 3 show at wrong or off-map spots | `src/StarterPlayer/StarterPlayerScripts/GClient.client.lua:3073` |
| 13 | Fixed | low | client | Void Seer warning line always 70 studs long, drawn through walls into other rooms | `src/StarterPlayer/StarterPlayerScripts/GClient.client.lua:1144` |
| 14 | Fixed | low (plausible) | client | GUNS [G] button stays visible during runs on phones, in the left-thumb movement area | `src/StarterPlayer/StarterPlayerScripts/GClient.client.lua:2654` |
| 15 | Fixed | low | consistency | Run analytics funnel steps collide once a run goes past the Crypt | `src/ServerScriptService/GServer.server.lua:2491` |
| 16 | Fixed | low | consistency | Hall of Arms is exactly full (19 guns, 19 pedestal slots); the next gun added gets no pedestal | `src/ServerScriptService/GServer.server.lua:4153` |
| 19 | Fixed | high | gameplay | Fight rooms on the old floor can start during the stairs wait, pulling already-climbed players back down and stranding them | `src/ServerScriptService/GServer.server.lua:2336` |
| 20 | Fixed | high | client | Shrine card overlay never closes after you pick: blocks the screen and shooting for the rest of the room or floor | `src/ServerScriptService/GServer.server.lua:3055` |
| 21 | Fixed | medium | gameplay | Enemy bullets wear down floor-3 star orbs, so enemies (and the Eclipse) set them off on their own | `src/ServerScriptService/GServer.server.lua:2842` |
| 22 | Fixed | medium | gameplay | Standing in an opened secret passage or secret room makes the attached fight room's enemies freeze completely | `src/ServerScriptService/GServer.server.lua:667` |
| 23 | Fixed | medium | gameplay | Shrine card hand and room-clear card hand overwrite each other; the paid max heart or the room's card is lost | `src/ServerScriptService/GServer.server.lua:3055` |
| 24 | Fixed | medium | client | Orrery arm spinners rotate about a horizontal axis (planets swing through the floor) | `src/StarterPlayer/StarterPlayerScripts/GClient.client.lua:3578` |
| 25 | Fixed | low | gameplay | A Void Seer weakened mid-stare fires its beam down a stale line with no fresh warning after the daze | `src/ServerScriptService/GServer.server.lua:1118` |
| 26 | Fixed | low | client | Split shots (stardust, rose shards) make the owner's gun kick and flash | `src/StarterPlayer/StarterPlayerScripts/GClient.client.lua:639` |
| 27 | Fixed | low | consistency | Floor-3 Armory is 'lockedBy' starhall3 but its only doorway is from gallery3, so the seal does nothing useful and resetRun never shuts the outer door | `src/ReplicatedStorage/GShared.lua:292` |
| 28 | Fixed | low | consistency | Meteor Mortar (a lob gun) ignores Hot Rounds, Berserker and every other gun card | `src/ServerScriptService/GServer.server.lua:3766` |
| 29 | Fixed | low | consistency | Room-name override replaces 'Sacristy' and 'Chart Room' with 'Reliquary' on every floor | `src/ServerScriptService/GServer.server.lua:2274` |

## Details

### 1. Concurrent saves can be lost or land out of order; leave-time save is skipped when another save is in flight
*Fixed (2026-10-24), medium, security*

**What goes wrong:** saveProfile is started with task.spawn from tower.buy, tower.discover, the Forge, Equip, payDaily, the master-souls payout, the wipe penalty and the 60 s autosave, so several saves for one key often overlap. (1) The autosave captures data S1, and its UpdateAsync errors, so withRetries waits 2 s. In that gap the player unlocks a gun at the Forge, which saves S2 and succeeds. The S1 retry then succeeds and overwrites the store with the older data. dirty is now false, so nothing corrects it, and the player leaves without the gun. (2) A save is mid-retry (dirty=false) when the player leaves. PlayerRemoving's saveProfile returns at once because nothing is dirty, and profiles[player] is set to nil. The in-flight save then fails all 3 tries and sets p.dirty=true on a profile nothing references any more, so that session's progress is gone.

**Fix:** Add p.saving and p.pending. If saveProfile is called while p.saving is set, set p.pending = true and return. Otherwise set p.saving, and loop: clear dirty, build data from the current p inside the retry function (so each retry writes the newest state), write, and repeat while p.pending or p.dirty. In PlayerRemoving, wait (with a timeout) while p.saving, call saveProfile again if p.dirty, and only then set profiles[player] = nil. BindToClose already waits on savesInFlight, so leave that as it is.

**Checked:** Verified at GServer 307-321. `data` is captured once before withRetries (229-237, 3 tries with waits of 2 s and 4 s), the UpdateAsync transform ignores the stored value, and `p.dirty = false` is set before the write. saveProfile is started by task.spawn from many places (1385, 2765, 2786, 3086, 3172, 3396, 4090, 4187) plus the 60 s loop (4009), and nothing stops two saves for one player from overlapping. Scenario 1 works as described: an older snapshot whose first try failed can be retried after a newer save has succeeded, overwriting it, and dirty stays false so nothing corrects it. Scenario 2 also holds: PlayerRemoving (3999) returns at once when dirty is false, then clears profiles[player], so a final failure of the in-flight save sets dirty on a profile nothing references. Both need a real DataStore error, because throttled same-key writes are normally queued in order rather than failing. So this is rare, but it is real data loss. Medium is right.

### 2. No session lock or version check: a quick server hop can overwrite newer progress with a stale load
*Fixed (2026-10-24), medium, security*

**What goes wrong:** A player leaves server A, or is kicked there by joining from another device, and joins server B. A's PlayerRemoving save is still queued behind the 6 s per-key write limit, or waiting out a retry. B's GetAsync reads the older value. A's write lands next, and then B's first dirty save (picking up one soul is enough) blindly replaces it, because the transform ignores the stored value. Whatever was unlocked or earned at the end of the session on A is lost for good.

**Fix:** Store a version with the data. On load, remember p.ver = data.ver or 0. In the UpdateAsync transform, read old: if old and (old.ver or 0) > p.ver, return nil (cancel the write) and reload or merge. Otherwise set data.ver = p.ver + 1, update p.ver after success, and return data. A full session lock (write {JobId, os.time()} on load with UpdateAsync, refuse or retry while another fresh JobId holds it, release on the final save) is stronger but more work.

**Checked:** The code matches the claim. The load (270) is a plain GetAsync and the save transform (314) is `function() return data end`, which never reads the old value, and there is no version or lock field anywhere. The realistic case is joining from a second device: Roblox removes the player from server A at the same moment server B loads, so A's final save (3999, possibly queued behind the per-key write limit or waiting out a retry) races B's GetAsync. If B reads first, B's next dirty save, which a single soul pickup (addSouls sets dirty) is enough to cause, replaces A's last progress. A normal leave-then-rejoin usually takes long enough to avoid this. Whether it happens depends on DataStore timing I can't check, so plausible rather than confirmed.

### 3. Leaving the game before a wipe keeps 100% of the run's souls, dodging the half-souls penalty
*Fixed (2026-10-24), medium, security*

**What goes wrong:** Souls are added to the saved profile the moment they are picked up. The wipe penalty is only taken from players still in runners() when everyone is down. A player at 1 HP facing the boss, or the last one standing, quits or leaves. PlayerRemoving saves the full profile, including every run soul, and the penalty never applies. A solo player can repeat this every run so a wipe never costs them anything.

**Fix:** In PlayerRemoving, before saveProfile: if player:GetAttribute("InRun") and runActive and the run was not won, take math.floor((runSouls[player] or 0) / 2) off prof.souls (clamped at 0) and set dirty. Equivalently, apply the same penalty the wipe uses to anyone who leaves mid-run.

**Checked:** addSouls (323-330) adds to p.souls and sets dirty the moment a soul is picked up. The penalty (3389-3399) loops only over runners() at the moment everyone is down. PlayerRemoving (3994-4002) saves the profile as it stands and nils runSouls, with no InRun or run-lost check. A player who quits while losing (low HP, already Down while teammates fight on, or solo before the last hit) keeps every run soul. It only affects the player's own economy, but it is trivial to repeat, so medium fits.

### 4. Bestiary models and lobby gun pickups are animated every frame even during runs
*Fixed (2026-10-24), medium, client*

**What goes wrong:** During a run the camera is hundreds of studs from the lobby, but every RenderStepped still runs animate() on all 16 Show_ models: several GetAttribute and FindFirstChild calls, then a Weld.C0 write per Anim part and per limb. It also PivotTos every Forge and Hall of Arms gun (about 30 models). That is hundreds of welded-assembly updates per frame that nobody can see, during the floor-3 bullet storms, on phones (the device the code's own comments call the bottleneck).

**Fix:** Wrap the bestiary loop, and the Forge and GunHall entries in `spinning`, in `if Shared.inLobby(camera.CFrame.Position) then ... end`, or reuse the 160-stud camera distance check. Keep the Loot GunPedestal (dungeon Armory) animating unconditionally.

**Checked:** Verified. animateAll (1584-1588) calls animate() on every Show_ model in the lobby Bestiary each frame without checking distance. animate writes Weld.C0 and Part.Size for each Anim part (1565-1568), plus the limb welds. The RenderStepped block (3598-3614) also PivotTos every Forge and GunHall pickup each frame, with no check for where the camera is. Flames (3571) and spinners (3577) already use a 160-stud camera check, so these two loops are simply missing one. The real per-frame cost depends on how many models the place has (I couldn't count them), so this could fairly be medium or low. It is real wasted work during floor-3 fights on phones.

**What was done:** The Bestiary statues, Soul Forge guns and Hall of Arms guns only animate while the camera is in the lobby (Shared.inLobby). The Armory's GunPedestal still spins everywhere.

### 5. GServer has outgrown both hard limits (205,676 chars, 191/200 top-level locals): split it into ModuleScripts by area
*Open, medium, consistency*

**What goes wrong:** The next feature (floor 4, a new boss, a fix that needs a new top-level helper) either fails to compile ('out of local registers') or can't be written in at all by any tool that sets .Source, and that includes an AI working through Studio MCP. Code is already being bent to fit, e.g. Secrets live under `tower`, and global functions (`function eject`, `function killEnemy`) are used to dodge the local count. One bad AI edit to a 4,900-line file can't be checked by reading it, and it can't be rolled back from git (see the export finding).

**Fix:** As proposed: move separate areas into ModuleScripts that take a shared context table (EnemyAI's updateEnemy branches first, then Phantoms, Tower/Secrets, Props, Saves, Looks, Lobby builders, Cards). Keep GServer as the wiring. Drop the 'globals' claim: the forward-declared locals are fine as they are.

**Checked:** Measured src GServer.server.lua at 205,688 chars, and the live Studio GServer.Source is also 205,688. That is over the 200,000 direct-Source limit. A count of names declared at column 0 with `local` gives 191 (counting only top-level lines). GClient is 184,359 chars. One part of the evidence is wrong: `function eject`, `function killEnemy`, `function hurtPlayer`, `function blastProps`, `function resetRun` and `function endRun` are not globals. They fill in locals declared ahead of time (line 681 `local hurtPlayer, killEnemy, eject, blastProps -- defined below` and line 3068 `local resetRun, endRun -- defined below`). So nothing is dodging the local count with globals. This is a maintainability ceiling, not a bug players see, so medium fits better than high.

### 6. Hall of Souls has displays for only 8 of the 16 BESTIARY_KINDS; floor-2/3 enemies never appear and the client skips them without a warning
*Fixed (2026-10-24), medium, consistency*

**What goes wrong:** A player possesses a Star Wisp or beats the Eclipse. The sign's count goes up ('BESTIARY 17/30') but the Hall shows nothing new, and 14 of the 30 COLLECTION entries (8 kinds plus their golden versions) can never be seen there. The 'collector' badge asks for all 30. The 'deeper floor' teaser is dead code.

**Fix:** Add Show_ and Plaque_ displays for chorister, gargoyle, bellringer, bell, wisp, golem, seer and eclipse, or generate them at startup from BESTIARY_KINDS by cloning EnemyModels. Change `.later` to `(Shared.ENEMIES[kind].floor or 1) > 1`. warn() for each kind that has no display.

**Checked:** Checked in the Studio Edit DataModel: Workspace.Lobby.Bestiary holds only Show_ and Plaque_ for banshee, bonehead, brute, bulwark, digger, keeper, knight and wick. BESTIARY_KINDS (GShared 673) lists 16 kinds and COLLECTION has 30 entries. GClient 1614/1625 checks `if show then` and `plaque and ...`, so the other 8 kinds are skipped without a word. Grep finds `.later` only at GClient 1630 and on no ENEMIES entry, so the 'Lurks on a deeper floor...' teaser is dead code. Collection progress is still recorded (the sign count goes up); only the displays are missing.

**What was done:** Built a south wing off the Hall of Souls, through a doorway where the sealed alcove was. The Hollow Cathedral's Chorister, Gargoyle, Bellringer and Great Bell are on the west side. The Starlit Observatory's Star Wisp, Orrery Golem, Void Seer and Eclipse are on the east side. All 16 BESTIARY_KINDS now have a statue and a plaque. Unknown floor-2/3 plaques read "Lurks on a deeper floor..." (it checks ENEMIES[kind].floor > 1, since `.later` never existed). The client warns once for any kind still missing a display. The wing is a Studio model, so it isn't in this repo.

### 7. Player damage still lands after a wipe: a boss can die after runOver, showing victory or stairs, reviving everyone and even paying the daily
*Fixed (2026-10-24), low, gameplay*

**What goes wrong:** The last player goes down while their holy-water puddle or a mortar shell finishes off a low-HP Eclipse. The game shows 'run over' and takes half the run's souls. Then victory fires, everyone is revived, 'runsouls' reports the full amount, and on a daily payDaily gives the daily reward and streak for a lost run. On floors 1-2, the stairs rise and players are revived, but checkRooms stays off (runOver), so nobody can climb before endRun boots them to the lobby.

**Fix:** Change damageEnemy's first line to `if e.dead or runOver then return end`. Also guard the boss branch in killEnemy: `if e.def.boss and not runOver then` (note that the top-floor branch sets runOver itself, so check before setting it).

**Checked:** Verified. The wipe branch (3386-3403) sets runOver and calls endRun after 6 s, but the Heartbeat loop (4680-4749) keeps stepping playerBullets, special.updateFields puddles (3679), and crows. lobBomb (746-760) only checks runId. damageEnemy (684-685) and killEnemy (3095-3136) never check runOver. A boss killed in that 6 s window runs the whole victory or floor-clear branch. That branch revives downed players, fires victory and 'runsouls' with the full amount (the half already deducted is not refunded but is reported wrongly), and on a daily schedules payDaily 3 s later, before the 6 s endRun. On floors 1-2 the stairs rise, but checkRooms (3327) has stopped, so nobody can climb. It needs a precise timing window, so low is correct.

**What was done:** damageEnemy returns once runOver is set, and killEnemy's boss branch requires `not runOver`.

### 8. Hit-report backup check can be dodged: tiny 0.5-stud reach, a miss count that resets, and selective reporting
*Fixed (2026-10-24), low, security*

**What goes wrong:** An exploit client hooks HitRemote and fires it only for the bullets whose centre it can see will come within 0.5 studs of its own centre. The client runs the same bulletPos maths, so it knows. It ignores every glancing hit. The server never records an unreported centre pass, so the player is never marked suspect and takes only a small share of real hits. That keeps Flawless, which gives +2 max HP and better cards per room (clearRoom), plus MASTER_SOULS on every boss, and it lets them farm souls. A cheater who doesn't block reports at all can also avoid being flagged by spacing centre passes more than 30 s apart.

**Fix:** Widen the non-suspect reach to about 0.6 * (ENEMY_BULLET_RADIUS + PLAYER_RADIUS). Test the bullet's path from its previous position to its current one (segDist) instead of one point per frame. Decay i.missed slowly (for example -1 per 60 s) instead of resetting it to 0 after 30 s.

**Checked:** Verified at 4789-4827. Non-suspect reach is 0.5 studs, tested at one point per frame (bulletAt now, not the path between frames). A miss is recorded only for a bullet that came within that reach and was still alive 0.4 s later, and `if now - (i.missedAt or 0) > 30 then i.missed = 0` resets the count after any 30 s gap, so 4 misses are needed inside chained 30 s windows. A client that reports only the near-centre bullets (HitRemote at 3819 accepts any reported id within 12 studs and removes that bullet) is never flagged, while ignoring every glancing hit. The code says it is meant to be loose, but the dodge is real and protects Flawless and the boss soul payouts. Low fits.

**What was done:** The non-suspect reach is 0.75 studs (was 0.5). It is measured along the bullet's path over the last frame (special.pathGap), so fast bullets can't skip past. The miss count now cools off by one every 30 s instead of resetting to zero.

### 9. Shot origin accepted up to 8 studs from the player with no line-of-sight check (shoot past walls and cover)
*Fixed (2026-10-24), low, security*

**What goes wrong:** The real client always sends root.Position + dir * 1.5 (GClient line 1728). A modified client sends an origin up to 8 studs away, on the far side of a 2-stud wall, pillar, closed door or solid prop. The server's raycast starts at origin (from = b.lx or b.x), so the cover in between is never checked. The player can hit enemies from fully behind cover, including the boss arena's pillars, while enemy shots are blocked by that same cover.

**Fix:** Use `if not (offset.Magnitude <= 3) then origin = root.Position end` (this also rejects NaN). Then raycast from root.Position to the flat origin with rayParams, and if anything is hit, fire from root.Position (or from the hit point pulled back slightly).

**Checked:** Line 3772 only clamps the origin's flat distance to 8 studs. volley(origin, dir) makes the bullet start at origin, and the per-frame wall raycast (4700-4705) starts from b.lx or b.x, which is origin on the first frame, so nothing between root and origin is ever checked. A modified client can spawn shots on the far side of thin walls, pillars or doors. Burst follow-up shots (3812) correctly use r.Position + dir * 1.5. Also, a NaN origin passes the check, because NaN > 8 is false; the bullet ends up harmless, but it is a sign the input isn't validated. Low fits, since player positions are client-owned anyway.

**What was done:** The shot origin must be within 5 studs of the player (was 8), with no wall between them (a rayParams raycast). Otherwise the shot starts at the player.

### 10. Lich's Lantern soak accepts any bullet within ~12 studs in any direction
*Fixed (2026-10-24), low, security*

**What goes wrong:** While the lantern is open, a modified client sends 'soak' with every enemy bullet id within 12 studs (2.4 + 4.6 + 5), including bullets behind or beside the player, up to 40 per message and with no rate limit. Each one is deleted for everyone, which works as a full shield around the player. The lantern also fills straight to L.max = 30 for a 30-bullet return volley, even though the real cone is only about 4.6 studs wide and in front.

**Fix:** Measure from the lantern's centre instead of root: local c = root.Position + root.CFrame.LookVector * flat * L.ahead, and accept only if ((pos - c) * flat).Magnitude < L.radius + 2 (slack for lag). Cap the number of accepted soaks per message (for example 8) and per open (for example L.max).

**Checked:** Verified at 3574-3586. While LanternOpen is set, each 'soak' message accepts up to 40 ids, and any of them within L.ahead + L.radius + 5 = 12 studs of the root is deleted for everyone (toAudience GoneRemote) and adds to the count, capped at L.max = 30. There is no direction check and no rate limit, so for the 2 s it is open (every ~6 s with the 4 s cooldown) an exploiter gets a 12-stud bubble that wipes bullets all around, plus a full 30-shot return. One correction to the reviewer: the real soak area is a circle of radius 4.6 centred 2.4 studs ahead (Shared.LANTERN at GShared 130), so it reaches about 2.2 studs behind the player's centre. The suggested `dot > 0` check would wrongly reject legitimate soaks.

**What was done:** Soaks are measured from the lantern's mouth (L.ahead in front of the player) within L.radius + 3. At most 15 are accepted per message (was 40).

### 11. Dev powers granted by matching UserId against game.CreatorId (wrong for group-owned games)
*Fixed (2026-10-24), low, security*

**What goes wrong:** If the experience is ever moved to a group (common when publishing more seriously), game.CreatorId becomes the group's id. Any user whose UserId happens to equal that group id gets the Dev remote. That means any gun, god mode, and the 'boss' / 'floor' / 'killall' actions that teleport and skip everyone in the shared run. Meanwhile the real owner loses dev access unless they are listed in DEV_USERS.

**Fix:** Use `or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)`, or drop the CreatorId check and rely on IsStudio and DEV_USERS.

**Checked:** Line 3972 compares player.UserId with game.CreatorId and never checks game.CreatorType. If the experience is group-owned, CreatorId is a group id, and group ids overlap the (much larger) user-id range, so the user account with that number would get Dev, which allows the dev remote's gun, god mode, boss, floor and killall actions in a shared run. That needs that one user to join, so it is unlikely, and low is right. The reviewer's claim that the real owner would lose dev access is wrong: DEV_USERS at 3930 already lists 168506046, so the owner keeps it.

**What was done:** The CreatorId match only counts when game.CreatorType is User.

### 12. Scrying mirror draws only the Crypt's layout; runners on floors 2 and 3 show at wrong or off-map spots
*Fixed (2026-10-24), low, client*

**What goes wrong:** Floors 2 and 3 now have their own room lists (GShared 253-317). In The Dome (z=-470) or the Star Vault (x=-186), a runner's dot has a map scale above 1 or below 0 and lands outside the mirror, while the Crypt rooms are drawn underneath. The Eclipse and the Great Bell also don't get the big boss dot, and the status line says "Keeper at N%" for every boss.

**Fix:** Build one Map child per floor (with its own bounds, rooms where r.floor == f, and corridors whose first room is on floor f). Show the one for gameState:GetAttribute("Floor") and map each dot with that floor's bounds. Use `Shared.ENEMIES[kind] and Shared.ENEMIES[kind].boss` for the big dot, and gameState BossName in place of "Keeper" in the status line.

**Checked:** Verified. The comment at 3019 ("Every floor has the Crypt's shape for now") is out of date: GShared 252-317 gives the Cathedral and the Observatory their own room and corridor lists. Bounds, rooms and corridors are built only from floor 1 (3026, 3045, 3052). Dots are mapped with `lob.mapPos(pos.X - Shared.FLOORS[Shared.floorAt(pos)].x, pos.Z)` (3073) against the Crypt's bounds, so on floors 2 and 3 they land over the wrong rooms or off the map. Line 3096 makes only `keeper` a big boss dot, and line 3108 always prints "Keeper at %d%%". Lobby display only, so low.

**What was done:** The mirror redraws the layout of whichever floor the run is on (secret rooms left off), with dots at their real positions. The boss dot comes from ENEMIES[kind].boss, and the status line shows the boss's own name ("The Eclipse at 100%").

### 13. Void Seer warning line always 70 studs long, drawn through walls into other rooms
*Fixed (2026-10-24), low, client*

**What goes wrong:** A seer in the 48-wide Star Bridge or the 64-wide Orrery stares at you. The neon line runs 70 studs through the walls and corridors, and from the top-down camera it shows in neighbouring rooms. The beam bullets themselves stop at the first wall, so the warning shows danger where there is none.

**Fix:** Before building the part: `local from = Vector3.new(a.X, Y, a.Z) local hit = workspace:Raycast(from, dir * c, rayParams) if hit then c = (hit.Position - from).Magnitude end`. rayParams (line 236) includes Dungeon.Solid, where the Observatory walls live, and open doors sit at y = -9, so they are not hit.

**Checked:** Verified. The server always sends length 70: `fx("beamwarn", e.pos, e.beamA, 70, 0.75)` (GServer 1138). The client builds a part of exactly that length from the seer (GClient 1143-1148) and never casts a ray. The Observatory's walls are 62% transparent glass in the Solid folder, so the line is visible beyond them, and a seer near the Orrery's east wall can draw it across the gap into the Star Hall. The beam bullets themselves are stopped at walls by the client raycast against rayParams (3415). The effect is only cosmetic and misleading.

**What was done:** The warning line is cut short at the first wall (a raycast with the client's rayParams).

### 14. GUNS [G] button stays visible during runs on phones, in the left-thumb movement area
*Fixed (2026-10-24), low, client*

**What goes wrong:** On a phone mid-fight, the player's left thumb lands on the bottom-left GUNS button while starting to move. The button takes the tap and opens book.panel, which covers 90% of the screen. Nothing pauses while it is open, so they take hits while closing it, and the touch that should have started the thumbstick is lost.

**Fix:** In the RenderStepped HUD block, add `book.button.Visible = not inRun`, or at least `not (inRun and touch.active)`. Optionally call book.toggle(false) when InRun turns true or a card hand opens.

**Checked:** The code part is verified. book.button (2654) sits at the bottom-left at ZIndex 30, nothing ever sets its Visible, and book.update (2847) only toggles book.panel, so the button shows during runs on every device. Tapping it calls book.toggle, which opens the near-full-screen panel. G on a keyboard does the same mid-run, with no pause. Whether a phone player's movement touch really lands on it, and gets swallowed instead of starting Roblox's thumbstick, depends on the touch controls and the ScreenGui order at runtime, which I couldn't check. The button is small (96x32 px), so this is occasional at most.

**What was done:** The GUNS button is hidden during runs when touch controls are active.

### 15. Run analytics funnel steps collide once a run goes past the Crypt
*Fixed (2026-10-24), low, consistency*

**What goes wrong:** On floor 2, clearing the 5th fight room logs step 6 'Cleared 5 rooms' and the 6th logs step 7 'Cleared 6 rooms'. Those step numbers already belong to 'Reached the Keeper' and 'Beat the Keeper', and later rooms log steps 8-17 that don't match the funnel's names. The Bell and the Eclipse also log step 6 again. The Run funnel in Creator Hub (the game's only telemetry) becomes meaningless for exactly the runs that reach floors 2-3.

**Fix:** Number the steps by floor, e.g. step = (floor-1)*10 + clearedOnThisFloor + 1, with 'Reached <def.name>' at +8 and 'Beat <def.name>' at +9. Or log floors 2 and 3 under their own funnel name.

**Checked:** clearRoom (2485-2491) counts cleared fight rooms across all of Shared.ROOMS and logs step 1+cleared. Floor 1 has 4 fight rooms (steps 2-5), then 'Reached the Keeper' is step 6 and 'Beat the Keeper' step 7. Floor 2 has 6 fight rooms, so they log steps 6-11 ('Cleared 5 rooms' = step 6, and so on), clashing with the boss steps. startBoss (2312) logs step 6 'Reached the Keeper' for the Bell and the Eclipse too, and runStep doesn't skip repeats. The Beat step is guarded by `if floor > 1 then continue end`, so only floor 1 logs it. The effect is real but it only distorts telemetry, so low rather than medium.

**What was done:** Steps go by floor: floor N's rooms are (N-1)*10 + 2 and up, its boss is reached at +8 and beaten at +9, and every floor's boss is logged with its own name. "Run started" is still step 1.

### 16. Hall of Arms is exactly full (19 guns, 19 pedestal slots); the next gun added gets no pedestal
*Fixed (2026-10-24), low, consistency*

**What goes wrong:** Adding any gun (e.g. a floor-4 gun or another chest-only gun) leaves the last gun in gunList, sorted by cost and then by name, with no pedestal. If it can be a starting gun it can't be equipped either (the Equip prompt lives on the pedestal). Only a server warn says so.

**Fix:** Work out the slot rows from #Shared.gunList() (add a row or tighten the spacing), and assert #gunList() <= #slots in a data check.

**Checked:** buildGunHall (4143-4150) makes 7 z-values times 2 walls plus 5 back slots, 19 in all. GShared has 19 gun = true entries without a form (pistol, repeater, buster, lance, nailer, seeker, boomerang, charger, rad, trick, vulcan, crow, lantern, blunderbell, rose, holy, censer, mortar, starcaller). Today every gun has a pedestal, so this is a hazard for the next gun added, not a current bug. The overflow only warns and breaks, which leaves the extra gun with no pedestal or Equip prompt.

**What was done:** The side rows are worked out from the gun count: at least 7 per side, spread over z 226-259, plus the back row of 5. Up to about 23 guns fit before the spacing gets tight.

### 17. The repo is a one-way export of scripts only: models and maps aren't versioned, deleted scripts linger, and GServer can't be restored from git
*Open, low, consistency*

**Progress (2026-10-25):** the models and maps are now backed up into `backup/place/` (`tools/backup.lua`, one `.rbxm` per service), and a restore was checked: Workspace, ServerStorage and ReplicatedStorage all rebuilt to the same instance counts as the live place. Scripts are still a one-way export until Rojo is set up.

**Progress (2026-10-25, later):** the files are now the source of the scripts. `default.project.json` maps the five scripts for Rojo (and leaves every other instance alone); `tools/sync.lua` copies changed files into Studio on demand and refuses any that don't compile; `tools/check.py` runs Roblox's Luau compiler and Selene first. Not yet tested: Rojo's live sync with the 220,000-character GServer.

**What goes wrong:** An AI edit in Studio breaks or deletes an EnemyModels rig, a Bestiary display or the floor-1 map. Git has no copy to diff or restore (this is how the missing floor-2/3 Bestiary displays went unnoticed). A bad GServer edit can't be pasted back from src/ through Source either, and an old src/ file for a deleted script would be re-imported by any future Rojo setup.

**Fix:** Commit a place snapshot (.rbxl) or .rbxm exports of the asset folders with each export. Have export.lua write a manifest and delete stale src files. Adopt Rojo later, once the split is done.

**Checked:** tools/export.lua writes only LuaSourceContainer.Source through PostAsync and never deletes or writes a manifest. git ls-files shows only scripts, builders, README, tools and badge PNGs: no .rbxl or .rbxm. The Studio-only instances the code depends on (EnemyModels, the Bestiary displays, PillarTemplate*, GunModels, maps) have no backup in the repo. Restoring a 205k-char GServer means using ScriptEditorService rather than pasting into Source. This is a real process gap but not a code defect, so it is rated lower than medium.

### 18. No automated checks: add a GShared consistency test plus a Studio smoke run (it would have caught the orb, Bestiary, armory and Hall findings)
*Open, low, consistency*

**What goes wrong:** Adding a kind, room, gun or prop means updating 6-10 tables in 3 scripts plus Studio assets by hand. A missed entry is either silent (no Bestiary display, wrong room name, a prop that breaks itself) or a mid-run soft lock: makeLook throws inside nextWave's task.delay, `rs.spawning` stays true and the room's doors never open.

**Fix:** Add a Studio-only DataCheck ModuleScript for the data rules: every lockedBy room shares a corridor with the locked room, every BESTIARY_KIND has Show_ and Plaque_ displays, #gunList() <= Hall slots, corridor sides are in both rooms' doors, and SECRETS rooms exist. Run it at server start when RunService:IsStudio().

**Checked:** There really are no tests in the repo, and a data check would have caught the lockedBy, Bestiary and Hall-capacity issues. It would not reliably catch the orb exclusion, which is a design rule in code and not data. The claimed soft lock (makeLook throwing in nextWave so rs.spawning stays true) is speculation: makeLook (433-447) falls back to building a Core part rather than throwing on an unknown kind. This is a process recommendation, not a specific defect.

### 19. Fight rooms on the old floor can start during the stairs wait, pulling already-climbed players back down and stranding them
*Fixed, high, gameplay*

**What goes wrong:** On floor 2 or 3, the group skips an optional fight room (baptistery2, cloister2, scriptorium2, orrery3, gallery3, garden3). The boss dies and its door opens. Player A climbs to the landing. Player B walks back into the skipped room. startFight teleports A (already in tower.climbed) from the landing back into that room and shuts the doors. After 25 s, `late` teleports B out mid-fight, everyone counts as climbed, and tower.landing() runs with tower.stairs = nil. A is now locked in a live fight room on the old floor with no way up. Resetting the character is the only way out.

**Fix:** In checkRooms, only start fights on the current floor before the stairs are up: `if rs.status == "idle" and room.floor == tower.floor and not tower.stairs then`. In startFight's pull loop, also skip players with `tower.climbed[p]` set or `Shared.floorAt(root.Position) ~= room.floor`.

**Checked:** Verified. checkRooms (GServer 3333-3342) starts a fight in any room whose status is "idle". It has no floor check and no check for raised stairs. Optional fight rooms exist: on floor 2 the route nave -> choir -> belfry -> crypt skips baptistery, cloister and scriptorium, and floor 3 has similar skippable rooms. When the boss dies, killEnemy opens the boss doors (3119), so the old floor can still be walked. startFight (2336-2341) teleports every runner who is not already in the room to the trigger player, and that includes a player standing on the next floor's landing after tower.climb. Once STAIRS_WAIT passes, tower.update (2642-2648) uses `late` to climb the player who is still mid-fight, even though the room is fighting. tower.landing then sets tower.floor = f+1, and tower.stairs is already nil (2655). The player who was pulled back has no gate to reach and no other teleport up, so they stay on the old floor until the run ends. This needs 2+ players, because a solo climb lands at once. It is game-breaking for one player and needs a skipped room plus a backtrack inside the 25 s window, so high is reasonable.

### 20. Shrine card overlay never closes after you pick: blocks the screen and shooting for the rest of the room or floor
*Fixed, high, client*

**What goes wrong:** A player prays at the Cloister shrine or the Moon Shrine and clicks a card. cards.take sets cards.hands[p] = nil, so the delayed check finds h == nil and never sends "cardsdone". The client keeps cards.ui visible: a full-screen Active frame at ZIndex 20 showing TAKEN. Mouse clicks and touches land on that Active frame, so InputBegan arrives with processed = true and `shooting` is never set, and on phones touch.zone never gets the touch. The crosshair stays hidden and the mouse cursor stays on. A solo PC or phone player cannot shoot until the next room's card deal, and that room cannot be cleared without shooting, so the run is soft-locked. In co-op the player is blind and unarmed until teammates clear a room.

**Fix:** Server: create the shrine hand as `cards.hands[p] = { cards = hand, run = runId, shrine = true }`. In cards.take, read the flag before clearing the hand, and at the end add `if hand.shrine then FxRemote:FireClient(player, "cardsdone") end`. The existing timeout path then sends it a second time, which is harmless. Client-only alternative: in cards.show set `cards.solo = (lucky == "shrine")`, and in cards.pick add `if cards.solo then task.delay(0.5, cards.close) end`.

**Checked:** Verified. In the shrine prayer function, GServer 3055 sets cards.hands[p]. cards.take (2431-2441) clears it at 2435 (`cards.hands[player] = nil`), so the delayed check at 3060-3061 (`if myRun == runId and h and h.cards == hand`) is false after a manual pick, and "cardsdone" is never sent. On the client, cards.pick (2557-2564) only sets picked and calls refresh. cards.close (2566) runs only from the cardsdone, victory, floorclear, climb, runover and lobby handlers. cards.ui (2487) is a full-screen frame with Active = true at ZIndex 20, the same ScreenGui as touch.ui (ZIndex 2), so mouse clicks are game-processed. The shoot handler at 2314 (`if processed then return end`) never sets shooting, and touch.zone sits underneath. cards.open stays true, which keeps the crosshair hidden (3253) and the cursor on (3252). The overlay lasts until the next cards.deal ends, or until runover. Gamepad shooting still works because 3287 polls IsGamepadButtonDown. A solo mouse or touch player cannot weaken enemies in the next room, so the run is effectively stuck until they die. High is right.

### 21. Enemy bullets wear down floor-3 star orbs, so enemies (and the Eclipse) set them off on their own
*Fixed, medium, gameplay*

**What goes wrong:** In the Dome, the Eclipse's corona sprays 4-8 bullets every 0.11-0.15 s in every direction. Within seconds, all 4 orbs (props.boss = { orb = 4 }) take 3 enemy hits and burst by themselves. Each burst hurts the boss and wipes its bullets, with no player action. Wisp, golem and seer fire does the same to the 3 orbs in every fight room. The orb, which works like the bell as a 'you set it off' prop, does nothing for the player.

**Fix:** `if q.kind ~= "barrel" and q.kind ~= "bell" and q.kind ~= "orb" then damageProp(q, Shared.PROP_ENEMY_HIT) end`. Orbs still stop enemy bullets, because the bullet is removed before this line.

**Checked:** Verified. At line 4842 only barrel and bell are excluded from damageProp(q, Shared.PROP_ENEMY_HIT). Orbs are solid (makeProp 1990 sets solid = true, and only tables are set to false) and have hp = 3 (GShared 664), so three enemy bullets break one. breakProp's orb branch (1871-1883) wipes enemy bullets within 8 and calls damageEnemy(e, 7) on nearby enemies, the boss included. It also calls tower.blastSecrets. The floor-3 rooms carry orb = 3 and the boss room orb = 4 (GShared 317), and floor-3 enemies plus the Eclipse fire dense patterns, so orbs will pop with no player action. The comment says these props are 'for you to set off', and the orb is described as working 'like a bell's toll', which shows this is unintended.

### 22. Standing in an opened secret passage or secret room makes the attached fight room's enemies freeze completely
*Fixed, medium, gameplay*

**What goes wrong:** In cloister2 or garden3, a player wards during wave 1, which opens the cracked wall (blastSecrets radius 26 + 4). They step into the passage, where roomAt returns nil, or into the shrine, where roomAt returns the secret room. Every enemy in the fighting room loses its target and stands still without shooting, so the player clears the rest from the gap risk-free. They also keep Flawless and get the Master Round heart and better cards. The same applies to scriptorium2 (lever) and orrery3 (stars) once opened.

**Fix:** In nearestPlayer, also accept players who are out of every room or inside a secret room but close to e.room: `local r = Shared.roomAt(root.Position); if r == e.room or ((not r or r.kind == "secret") and math.abs(root.Position.X - e.room.x) < e.room.w/2 + 40 and math.abs(root.Position.Z - e.room.z) < e.room.d/2 + 40) then`. During a fight the normal doors are shut, so this can only reach the secret gaps.

**Checked:** Verified. nearestPlayer (667) only targets players where `Shared.roomAt(root.Position) == e.room`, and updateEnemy (772-774) returns when there is no target, so the enemy neither moves nor shoots. Secrets can open mid-fight. A ward calls tower.blastSecrets(root.Position, 26) at 3852. The lever prompt fires at any time (2904-2908). checkStars runs every frame. Barrel, bell and orb blasts also call blastSecrets. Once open, the gap is never closed, because setDoors only moves room.doors. The passage between the room and the secret room (for example cloister2's east wall at x=1145 and shrine2's west edge at x=1173) returns nil from roomAt, and the shrine returns the secret room. So a solo player, or a whole group, standing in the gap or the shrine turns off every enemy in the host room. Player bullets still fly through the open gap, so they can clear the room safely and keep Flawless.

### 23. Shrine card hand and room-clear card hand overwrite each other; the paid max heart or the room's card is lost
*Fixed, medium, gameplay*

**What goes wrong:** The cloister2 or garden3 cracked wall is commonly broken mid-fight by a ward. Case 1: a player prays mid-fight (loses 1 max heart), and the room clears within 20 s. cards.deal replaces their shrine hand and the shrine's timeout sees h.cards ~= hand, so the heart is spent for nothing. Case 2: during the room's card pick (doors shut, shrine still reachable through the gap), praying replaces the room hand. The player only gets the shrine pick and loses the room card. The client UI can also show one hand while the server holds the other, so clicking index k takes a different card.

**Fix:** In tower.pray, before charging the heart: `if cards.hands[p] then FxRemote:FireClient(p, "pickup", "Finish your card pick first") return end`. Also refuse while the host room (the SECRETS entry whose `to` is this shrine) has rooms[host].status == "fighting". Doing both covers the two cases without changing cards.deal.

**Checked:** Verified. tower.pray (3043-3055) takes the max heart and then sets cards.hands[p] without checking for an existing hand. cards.deal (2458) also overwrites without checking, and at the end (2476) it clears every group member's hand. It also broadcasts fx("cardsdone"), which calls cards.close() on every client (GClient 1133-1134), shrine UI included. The shrine's timeout only auto-picks when `h.cards == hand` (3061). Case 1: pray mid-fight and the room clears within CARD_TIME (20 s). The room hand replaces the shrine hand, so the heart is lost. Case 2: pray during the room's card pick, while doors are shut and the shrine is reachable through an opened gap. The shrine hand replaces the room hand, and taking it sets hands[p]=nil, so cards.deal sees that player as done and the room card is lost. The cracked walls in cloister2 and garden3 sit inside fight rooms and break from a ward, so being in the shrine during a fight or a pick is realistic.

### 24. Orrery arm spinners rotate about a horizontal axis (planets swing through the floor)
*Fixed, medium, client*

**What goes wrong:** The OrreryArms models' pivot is the Hub's CFrame, and the Hub is rotated 90 degrees about Z so the cylinder stands upright. Its local Y axis therefore points along world -X. `base * CFrame.Angles(0, θ, 0)` turns the arms around that horizontal axis like a Ferris wheel. Planets on arms up to 21 studs long, hung at y=10.2, sweep down through the marble floor and up toward the camera (y about 31). They cross the bullet plane and block the view of the fight in The Orrery. ProjectorHead is unaffected because its PrimaryPart has no rotation.

**Fix:** `sp.model:PivotTo(CFrame.new(sp.base.Position) * CFrame.Angles(0, t * sp.spin, 0) * sp.base.Rotation)` (rotates about world Y through the pivot; correct for both the orrery arms and the projector head).

**Checked:** Verified. Observatory.lua 377-378 makes the Hub with `CFrame.new(c + Vector3.new(0, spec.y, 0)) * UP` (UP = CFrame.Angles(0, 0, rad(90)), line 44) and sets it as PrimaryPart. GetPivot therefore returns that rotated CFrame (GClient 1318). Rotating 90 degrees about Z maps the local Y axis to world -X, so `sp.base * CFrame.Angles(0, t * sp.spin, 0)` (GClient 3578) spins the arms like a Ferris wheel around a horizontal axis. Planets up to 21 studs out at y about 10 will sweep through the floor and up toward the camera. ProjectorHead (473-474) has an unrotated Globe as its PrimaryPart, so it spins correctly.

### 25. A Void Seer weakened mid-stare fires its beam down a stale line with no fresh warning after the daze
*Fixed, low, gameplay*

**What goes wrong:** A player shoots a staring seer down to 40%. It is dazed for 2.5 s (7 s for new players), and the 0.75 s warning line fades long before then. When the daze ends, the remaining stare time runs out almost at once and a 14-bullet void beam fires along the old angle with no line shown. The player, who walked up to possess it, is often standing right in that line.

**Fix:** In damageEnemy's weaken block, after setting dazedUntil: `if e.kind == "seer" and e.mode == "stare" then e.mode, e.timer = "walk", 1 end`. The seer then re-aims and sends a fresh beamwarn after the daze.

**Checked:** Verified. The weaken block in damageEnemy (707-727) sets dazedUntil but does not touch e.mode. updateEnemy returns early while dazed (767-771), so mode stays "stare" with modeT and beamA frozen. Nothing elsewhere stops a weak enemy from attacking (e.weak is only read at 707, 3874 and 4555-4556). When the daze ends, at most 0.75 s of stare remains (1119-1124), and then the 12-bullet beam plus 2 side shots fire along the old angle. The beamwarn line (1138) was a single 0.75 s effect sent 2.5-7 s earlier. Players often walk up to a weakened enemy to possess it, which makes the hit likely. The impact is minor.

### 26. Split shots (stardust, rose shards) make the owner's gun kick and flash
*Fixed, low, client*

**What goes wrong:** A Starcaller star hits an enemy 30 studs away. The server's split sends five stardust bullets tagged with the owner's UserId. Every screen, the owner's included, runs gunFx.shot(owner, ATTACKS.stardust). The held gun kicks and a muzzle flash appears at the barrel without a trigger pull. With rapid hits it looks like phantom shots. Rose Window does the same.

**Fix:** Skip only split products. Build the set once on the client: `local splitForm = {} for _, a in pairs(Shared.ATTACKS) do if a.split then splitForm[a.split] = true end end`. Then use `if owner and not splitForm[t[6]] then shooters[owner] = attack end`. Alternatively, mark the outgoingShots entry from special.split (e.g. `{ list = list, noFx = true }`) and pass that through.

**Checked:** Verified. special.split (GServer 3622-3638) adds `{ list = list }` to outgoingShots with no shooter, so the send loop at 4864 (`if s.shooter ~= p`) delivers it to every player, the owner included. Each entry carries the owner's UserId in t[10] (3634). On the client (636-643), shooters[owner] = attack, and gunFx.shot then kicks the held gun and draws a muzzle flash, because stardust and rose_shard have gun = true (GShared 74, 85). The reviewer's fix is wrong, though: trick_shotgun (GShared 60) also has form = true and is a real trigger pull, so `not attack.form` would remove the Trick Gun's kick and flash on other players' screens.

### 27. Floor-3 Armory is 'lockedBy' starhall3 but its only doorway is from gallery3, so the seal does nothing useful and resetRun never shuts the outer door
*Fixed, low, consistency*

**What goes wrong:** Starhall3 is the room every run fights first (start N leads to starhall S), so armory3 unseals ('A sealed door opened...') before anyone has reached the gallery. The 'sealed until cleared' rule never matters on floor 3. gallery3_E stays open at reset, so the corridor leads to a lone shut door. On floors 1 and 2 the lock room is the neighbour, so the bug only shows up here.

**Fix:** Set lockedBy = "gallery" for floor 3's armory, and add a data check that every lockedBy room shares a corridor with its locked room.

**Checked:** GShared 292 has the armory with doors {"W"} and lockedBy = "starhall". The only corridor is { "gallery", "E", "armory", "W" }. resetRun (3206-3214) drops the approach door only when `c[1] == room.lockedBy`, which never matches here, so gallery3_E is never shut. Starhall3 is the first fight room past the landing, so clearRoom's lockedBy loop unseals armory3 before anyone reaches the gallery. The seal has no effect on gameplay.

### 28. Meteor Mortar (a lob gun) ignores Hot Rounds, Berserker and every other gun card
*Fixed, low, consistency*

**What goes wrong:** A player carrying the Mortar picks 'Hot Rounds: Your gun does +1 damage', 'Berserker: +2 damage' or 'Big Shots'. Their meteors do exactly the same damage and blast as before, so the card is wasted. The chest's 'hot' loot is lost the same way.

**Fix:** In the lob branch: `local dmg = attack.damage + (attack.gun and (player:GetAttribute("PistolDmg") - Shared.ATTACKS.pistol.damage) or 0)`, then apply the multipliers. Optionally scale blast by the ShotSize stat, or leave lob-irrelevant cards out of the hand when holding a lob gun.

**Checked:** GServer 3763-3770: the lob branch calls lobBomb with `attack.damage * DmgMult * (attack.gun and 1 or HostDmg)` and returns. The PistolDmg bonus (3774, which the hot/berserk cards and chest hot rounds raise, 2375/2394/1400) and Shared.shotStats are never applied. The mortar is gun = true and lob = true (GShared 82). DmgMult cards still work; the flat +damage and size/extra-shot cards don't. Minor balance problem: low.

### 29. Room-name override replaces 'Sacristy' and 'Chart Room' with 'Reliquary' on every floor
*Fixed, low, consistency*

**What goes wrong:** Walking into the floor-2 Sacristy or the floor-3 Chart Room always shows 'Reliquary' (or 'Armory' or 'Sealed Reliquary'), so the per-floor names in GShared never appear.

**Fix:** Use the floor's own names: `local arm, rel = Shared.floorRoom(f, "armory"), Shared.floorRoom(f, "reliquary")`, then set RoomName_ on arm.id to `remix.swap and ("Sealed " .. rel.name) or arm.name` and on rel.id to `remix.swap and arm.name or rel.name`, or set nil when not swapped.

**Checked:** GServer 2272-2275 sets RoomName_<reliquary id> to `remix.swap and "Armory" or "Reliquary"` (and the armory to 'Sealed Reliquary'/'Armory') for every floor. GClient 3378 shows `gameState:GetAttribute("RoomName_" .. room.id) or room.name`, so floor 2's 'Sacristy' and floor 3's 'Chart Room' (GShared) never show.
