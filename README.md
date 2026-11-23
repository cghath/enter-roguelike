# Spire of Souls

(Called "Enter" while it was being built; the repo, the save store and some internal names still say so, and the
save store must keep its name or everyone's progress is lost.)

A co-op, top-down bullet-hell roguelike for Roblox, in the spirit of the classic twin-stick dungeon shooters, with one twist: shoot an
enemy until it glows purple and you can **possess** it, firing its attack from inside its body until the body wears
out.

Runs climb a three-floor spire. Each floor ends in a boss; beating it raises stairs to the next floor's landing,
where everyone heals, picks an upgrade card and can shop at the ghost merchant. A team wipe keeps half the run's
souls. Souls unlock guns at the Soul Forge in the lobby.

| Floor | Theme | Boss | Its own enemies | Its own guns |
| --- | --- | --- | --- | --- |
| 1 | The Crypt | The Crypt Keeper | Bonehead, Wick, Grave Brute, Bomb Digger, Banshee, Shield Knight | (the Forge's guns) |
| 2 | The Hollow Cathedral | The Great Bell | Chorister, Gargoyle, Bellringer, Bulwark Knight | Bell Blunderbuss, Rose Window, Holy Water Sprayer, Censer Flail |
| 3 | The Starlit Observatory | The Eclipse | Star Wisp, Orrery Golem, Void Seer | Meteor Mortar, Starcaller |

Floor guns are found on their floor first (chests and the Armory), then go on sale at the Forge.
In the published game every run plays on a private server of its own: a portal's countdown sends its group (up to
Shared.PARTY_SIZE, 4) there, the run starts once they've all arrived, and they come back to the lobby server they
left when it's over. So any number of groups can play at once. Studio can't teleport, so there runs happen in the
same server, one at a time; the test switch EnterTestRunServer = "normal" (with EnterTestTier) makes a Studio test
behave like a run server. Teleports can only be tried for real in the published game.
Runs come in three difficulty tiers, picked at the normal portal: Normal, Hard and Nightmare (Shared.DIFFICULTY).
Beating the Eclipse on a tier unlocks the next one and earns its trophy in the Hall of Souls. Harder tiers have
tougher, more numerous enemies and faster bullets, and drop more souls. The daily is always Normal.
Cosmetics (looks only) live in the STYLE panel: bullet trails, gun skins and possession effects, sold as Game
Passes, bought with souls (some gun skins) or earned with trophies, plus a VIP pass and a tip jar (Shared.TRAILS,
Shared.GUN_SKINS, Shared.POSSESS_FX, Shared.VIP, Shared.TIP; a pass number of 0 shows as coming soon). A gun skin
goes on whichever gun you hold (Shared.wearSkin, from holdGun).
Each floor has its own music track and each boss fight its own (Shared.MUSIC in GShared; the ♪ button or M mutes it).
Floors 2 and 3 each hide two secrets: a cracked wall a ward or blast breaks open, plus a hidden lever (floor 2) or
three floor stars to stand on (floor 3).

## What's in this repo

The files in `src/` are the source of the game's scripts: edit them here and sync them into Studio (see Working on
the scripts). The models and maps live in the place on Roblox, with a backup copy in `backup/place/`.

```
src/
  ReplicatedStorage/GShared.lua                       shared settings: floors, rooms, enemies, guns, cards, props
  ServerScriptService/GServer.server.lua              the server's core (setup, rooms, players, every frame), and
                                                      it requires the parts below in order
  ServerScriptService/Server/State.lua                G, what the server's parts share (see Notes)
  ServerScriptService/Server/*.lua                    the parts: Saves, Enemies, Hearts, Props, Cards, Tower,
                                                      Secrets, Runs, Party, Guns, Cosmetics, Phantoms
  StarterPlayer/StarterPlayerScripts/GClient.client.lua  the player's screen: input, camera, HUD, effects, animation
  ServerStorage/Builders/Cathedral.lua                builds floor 2's map in Edit mode (not used in play)
  ServerStorage/Builders/Observatory.lua              builds floor 3's map in Edit mode (not used in play)
  ServerStorage/Builders/Rock.lua                     fills the space round floors 1 and 2 with rock (Edit mode)
  ServerStorage/Builders/CryptDressing.lua            dresses floor 1: candles, tiles, moss, rugs, cobwebs (Edit mode)
  ServerStorage/Builders/Candles.lua                  gives every other candle and flame the same look (Edit mode)
  ServerStorage/Builders/Doors.lua                    turns every door into a portcullis (Edit mode)
  ServerStorage/Builders/Atmosphere.lua               light pools on floors 2 and 3, the colour grade (Edit mode)
  ServerStorage/Builders/Lobby.lua                    the lobby's forest, hills, moon, portal and mausoleum dressing
tools/
  bridge.py     a local file bridge Studio can read from and write to (127.0.0.1 only)
  check.py      checks every script: Roblox's Luau compiler, Selene (the linter), luau-lsp (the type checker)
  typecheck-baseline.txt  the type checker's known false alarms, which check.py lets through
  sync.lua      paste into Studio's command bar to copy changed scripts from src/ into Studio
  export.lua    the other way: copies every script from Studio into src/ (after editing in Studio)
  backup.lua    paste into Studio's command bar to back up every model and map into backup/place/
backup/place/  the models and maps, one .rbxm per service
default.project.json  the Rojo project: which file is which script (scripts only)
selene.toml    the linter's settings
.luaurc        the type checker's settings
assets/badges/  the badge icons
assets/passes/  the shop icons for the Game Passes and the tip jar (drawn by tools/make_passes.py)
assets/icon/    the game icon, 512x512 with no title (drawn by tools/make_icon.py)
docs/AUDIT.md   the 2026-10-23 audit: every finding, fixed or open
docs/AUDIT-2026-10-25-shop.md  the shop, saves and cheat-path audit
docs/BLIND-SPOTS-2026-10-25.md  launch blind spots, researched with sources
docs/LAUNCH-KIT.md  names, store text, genre, badges, questionnaire answers and the launch checklist
```

## Working on the scripts

The files are the source, and Studio follows them.

1. Edit the files in `src/`.
2. Run `python tools/check.py`. It compiles every script with Roblox's own Luau compiler, runs Selene, and runs
   the luau-lsp type checker (which knows the whole Roblox API, so it catches misspelt fields and properties and
   wrong argument counts); a clean run prints only "All checks passed". The type checker can't follow this code's
   habit of adding fields to a table after making it, so its few dozen false alarms are kept in
   `tools/typecheck-baseline.txt` and only new findings fail. `--lsp` lists them all with line numbers, and
   `--accept` takes the current findings as the new baseline (for when a new one is a false alarm too). The tools
   live outside the repo, in `~/tools/roblox-dev` (see the top of `check.py`).
3. Get the changes into Studio, either way:
   - **Rojo (live):** run `powershell -ExecutionPolicy Bypass -File "..\tools\start-rojo.ps1"` (the starter sits
     one folder up, in `Documents\Roblox\tools`, outside this repo so switching branches can't remove it). It starts
     `~/tools/roblox-dev/rojo/rojo.exe serve` as its own hidden program on port 34872, and does nothing if Rojo is
     already up. Claude sessions opened in `Documents\Roblox` run it by themselves (a session-start hook in
     `Documents\Roblox\.claude\settings.json`). Don't start Rojo in a terminal tab of the Claude app: those tabs
     close when a session is resumed, and Rojo with them. Stop it with `Stop-Process -Name rojo`.
     Then in Studio open **Plugins → Rojo** and press **Connect**. Every save syncs at once, even GClient at over
     200,000 characters (tested 2026-10-27, both ways). `default.project.json` names only the scripts and tells
     Rojo to leave everything else alone, so it can't touch the models or maps. While connected, Rojo keeps an
     `__Rojo_SessionLock` marker in ServerStorage; it goes when you disconnect.
   - **Sync (on demand):** run `python tools/bridge.py .`, then paste `tools/sync.lua` into Studio's command bar.
     It copies only the scripts that changed, and skips any file that doesn't compile.
4. Playtest, then commit.

If you edit a script in Studio instead, copy it back to the files before anything else: run the bridge and paste
`tools/export.lua` into the command bar.

**Tests.** `check.py` also runs `tests/run.luau`, which tests `GShared.lua` outside Studio with the plain Luau
interpreter (`tests/roblox_stub.luau` stands in for the Roblox types it uses). They check that the data hangs
together (every Bestiary entry, card, attack, wave, room, corridor, door, secret, difficulty tier and cosmetic points
at things that exist) and that the pure rules behave (the remix is the same for the same seed and deals the right
number of card rooms, the daily's twist and gun, bullet paths, `roomAt`, `floorAt`, `doorSpot`, the daily reward,
the Heartbeat Revolver's damage, the lantern fan, bullet steering and bounces). Each prints PASS or FAIL; `check.py`
shows only the failures. A test marked `xfail` is a known bug: it doesn't fail the check until the bug is fixed,
then asks for the mark to come off. GitHub runs the whole check on every push and pull request
(`.github/workflows/check.yml`, with the same tool versions), and shows a red cross on the commit if it fails.

## Backing up the models and maps

Scripts are only part of the place: the maps, enemy models, gun meshes, statues and trophies live in Studio. To copy
them into `backup/place/` (one `.rbxm` model file per service, plus `settings.json` for Lighting's settings):

1. From this folder, run `python tools/bridge.py .`
2. In Studio (Edit mode), paste `tools/backup.lua` into the command bar and run it.
3. Commit the changes.

To restore, drag a `.rbxm` into Studio (or use Import) and move its contents back into the matching service.

## Notes for working on it

- The server is GServer plus its parts in `ServerScriptService/Server`, each a section of the game. They share
  through `G` (`Server/State.lua`): the run's changing state lives there (`G.runActive`, `G.runMode`, `G.daily`,
  `G.runId`...), and each part takes what it uses from G at its top and puts what others use into G at its bottom.
  GServer hands each part what it needs from GServer just before requiring it. Reading a key of G that hasn't been
  set is an error, so a part loaded too early fails when the server starts. Never keep a copy of a changing value
  in a local (`local runActive = G.runActive`): read and write `G.runActive` itself.
- New code can go in the part it belongs to. One that needs something from another part takes it from G at its
  top (if that part loads earlier) or reads `G.name` when it runs (if it loads later).
- To rebuild a floor's map after changing its rooms in `GShared`, run its builder in Edit mode:
  `loadstring(game.ServerStorage.Builders.Observatory.Source)().build()`. Then run the ones that dress the maps,
  in this order, since a floor builder makes its doors and rooms afresh: Rock, CryptDressing (floor 1), Candles,
  Doors, Atmosphere, CryptPolish (floor 1's colours and lights) and last CryptKit (floor 1's Blender pieces from
  `ServerStorage.CryptKit`, laid over its plain parts). Each deletes or redoes what it did before, so any of them can
  be run again. CryptPolish and CryptKit both have an `undo()`; run CryptKit's first, since it holds the plain parts
  it replaced in `ServerStorage.CryptKitHeld`, out of CryptPolish's reach. Then save the place.
- In Studio playtests, the red DEV button and the Dev remote help: `gun` (any gun), `god`, `boss` (to this floor's
  boss door), `floor` (jump the run to floor N's landing) and `killall`.

## The staging place

A test copy of the game, so changes can be played on Roblox before they reach the live game:

1. In Studio, with Enter open: **File → Publish to Roblox As…** → **Create new experience**. Name it
   "Enter (staging)" and keep it private.
2. To test a change on Roblox, publish to the staging experience first and play it there. Only then publish to the
   live Enter.

The Game Pass and badge numbers belong to the live game, so buying in staging won't work; everything else does.
