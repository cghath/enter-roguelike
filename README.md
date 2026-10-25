# Enter (working title)

A co-op, top-down bullet-hell roguelike for Roblox, in the spirit of Enter the Gungeon, with one twist: shoot an
enemy until it glows purple and you can **possess** it, firing its attack from inside its body until the body wears
out.

Runs climb a three-floor tower. Each floor ends in a boss; beating it raises stairs to the next floor's landing,
where everyone heals, picks an upgrade card and can shop at the ghost merchant. A team wipe keeps half the run's
souls. Souls unlock guns at the Soul Forge in the lobby.

| Floor | Theme | Boss | Its own enemies | Its own guns |
| --- | --- | --- | --- | --- |
| 1 | The Crypt | The Crypt Keeper | Bonehead, Wick, Grave Brute, Bomb Digger, Banshee, Shield Knight | (the Forge's guns) |
| 2 | The Hollow Cathedral | The Great Bell | Chorister, Gargoyle, Bellringer, Bulwark Knight | Bell Blunderbuss, Rose Window, Holy Water Sprayer, Censer Flail |
| 3 | The Starlit Observatory | The Eclipse | Star Wisp, Orrery Golem, Void Seer | Meteor Mortar, Starcaller |

Floor guns are found on their floor first (chests and the Armory), then go on sale at the Forge.
Runs come in three difficulty tiers, picked at the normal portal: Normal, Hard and Nightmare (Shared.DIFFICULTY).
Beating the Eclipse on a tier unlocks the next one and earns its trophy in the Hall of Souls. Harder tiers have
tougher, more numerous enemies and faster bullets, and drop more souls. The daily is always Normal.
Cosmetics (looks only) live in the STYLE panel: bullet trails and possession effects, sold as Game Passes or
earned with trophies, plus a VIP pass and a tip jar (Shared.TRAILS, Shared.POSSESS_FX, Shared.VIP, Shared.TIP;
a pass number of 0 shows as coming soon).
Each floor has its own music track and each boss fight its own (Shared.MUSIC in GShared; the ♪ button or M mutes it).
Floors 2 and 3 each hide two secrets: a cracked wall a ward or blast breaks open, plus a hidden lever (floor 2) or
three floor stars to stand on (floor 3).

## What's in this repo

The place itself (models, maps, UI) lives on Roblox. This repo holds every script in it, exported from Studio:

```
src/
  ReplicatedStorage/GShared.lua                       shared settings: floors, rooms, enemies, guns, cards, props
  ServerScriptService/GServer.server.lua              the whole server: runs, rooms, enemies, bullets, saves, shop
  StarterPlayer/StarterPlayerScripts/GClient.client.lua  the player's screen: input, camera, HUD, effects, animation
  ServerStorage/Builders/Cathedral.lua                builds floor 2's map in Edit mode (not used in play)
  ServerStorage/Builders/Observatory.lua              builds floor 3's map in Edit mode (not used in play)
tools/
  bridge.py     a local file bridge Studio can read from and write to (127.0.0.1 only)
  export.lua    paste into Studio's command bar to copy every script into src/ through the bridge
  backup.lua    paste into Studio's command bar to back up every model and map into backup/place/
assets/badges/  the badge icons
assets/passes/  the shop icons for the Game Passes and the tip jar (drawn by tools/make_passes.py)
docs/AUDIT.md   the 2026-10-23 audit: every finding, fixed or open
```

## Updating the export

1. From this folder, run `python tools/bridge.py .`
2. In Studio (Edit mode), paste `tools/export.lua` into the command bar and run it.
3. Commit the changes.

## Backing up the models and maps

Scripts are only part of the place: the maps, enemy models, gun meshes, statues and trophies live in Studio. To copy
them into `backup/place/` (one `.rbxm` model file per service, plus `settings.json` for Lighting's settings):

1. From this folder, run `python tools/bridge.py .`
2. In Studio (Edit mode), paste `tools/backup.lua` into the command bar and run it.
3. Commit the changes.

To restore, drag a `.rbxm` into Studio (or use Import) and move its contents back into the matching service.

## Notes for working on it

- `GServer` is over 200,000 characters, the most a script's `Source` can be set to directly. Edit it in Studio's
  script editor, or from a plugin with `ScriptEditorService:UpdateSourceAsync`.
- `GServer` sits near Luau's limit of 200 local variables in one scope, so new server code goes inside the existing
  tables (`tower`, `special`, `cards`) rather than new top-level locals.
- To rebuild a floor's map after changing its rooms in `GShared`, run its builder in Edit mode:
  `loadstring(game.ServerStorage.Builders.Observatory.Source)().build()`
- In Studio playtests, the red DEV button and the Dev remote help: `gun` (any gun), `god`, `boss` (to this floor's
  boss door), `floor` (jump the run to floor N's landing) and `killall`.
