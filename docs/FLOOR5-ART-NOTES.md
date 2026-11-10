# Floor 5 art notes

What Clay built for floor 5, what the user has to import, and what Mason needs to know to use each model. Kept by
the Manager from Clay's reports, 2026-11-10.

**Imported and filed on 2026-11-10** (the four model files, and the five mosaic pictures on the user's yes). See
"Where everything was filed in Studio" at the bottom. The filed models live only in the Studio place, like floor
4's: saving the place (Ctrl+S) keeps them.

## Files to import (Studio: Import 3D)

| What | Full path |
|---|---|
| All five creatures plus the sleeping Mourner (31 meshes, named `<model>_<piece>`) | `C:\Users\My Little Pony\Documents\Roblox\Enter\art\export\garden_creatures.glb` |

Single-model copies, only needed if one model has to be re-imported on its own: `hedgewarden.glb`, `heartwood.glb`,
`thistle.glb`, `thornback.glb`, `mourner.glb`, `mourner_asleep.glb`, all in
`C:\Users\My Little Pony\Documents\Roblox\Enter\art\export\`.

| Room pieces and props (26 meshes: `Kit_<piece>`, `Prop_<piece>`) | `C:\Users\My Little Pony\Documents\Roblox\Enter\art\export\garden_kit_props.glb` |
| The four guns (`gun_changeling`, `gun_hummingbird`, `gun_whirligig`, `gun_whirligig_rotor`, `gun_graft`) | `C:\Users\My Little Pony\Documents\Roblox\Enter\art\export\garden_guns.glb` |
| Their bullets (meshes named `<bullet>_<layer>`) | `C:\Users\My Little Pony\Documents\Roblox\Enter\art\export\bullets\floor5_bullets.glb` |

Five mosaic pictures for the Long Pergola. These are images to upload, not models:
`mosaic_skull.png`, `mosaic_bell.png`, `mosaic_moon.png`, `mosaic_clock.png`, `mosaic_tree.png`, all in
`C:\Users\My Little Pony\Documents\Roblox\Enter\art\export\garden\mosaics\`.

That makes **four model files to import and five images to upload**.

## Previews

In `C:\Users\My Little Pony\Documents\Roblox\Enter\art\renders\`: `hedgewarden_sheet.png`, `heartwood_sheet.png`,
`heartwood_open_sheet.png`, `thistle_sheet.png`, `thornback_sheet.png`, `mourner_sheet.png`,
`mourner_asleep_sheet.png`. The Manager looked at the two bosses: the Hedgewarden's back is bare green hedge and its
helm, lantern and shears are at the front, clear from above; the Heartwood's open shutters show a violet heart.

## Creatures: pieces and how to use them

All models stand at ground level and face −Z in Roblox. They imported at their real size (only the bullets come in
10 times too big, with `LookSize` and `LookOffset` setting the real size). The export bakes colour only: to make a piece glow, give it Neon
material or a light (Lantern, Heart, Eyes, Tears).

| Model | Triangles | Pieces |
|---|---|---|
| Hedgewarden | 9,014 | Body, Head (helm, role `head`), Arm (both arms and the shears, role `rightArm`, joint at the shoulder line (0, 6.4, 0.2): this is the piece that swings), Lantern (no role: weld still; glass glows; can be cloned to lie in the grass after the fight), LeftLeg, RightLeg |
| Heartwood | 19,772 | Trunk, Canopy, Heart (glows violet), Eyes (faint violet), ShutterFront, ShutterRight, ShutterBack, ShutterLeft (role `shutter`, a new role the screen doesn't handle yet) |
| Thistle | 3,108 | Puff (role `head`: shake it for the tremble), Body, FrontLeftLeg and BackRightLeg (`leftLeg`), FrontRightLeg and BackLeftLeg (`rightLeg`) |
| Thornback | 4,832 | Body, Head (`head`), the same four legs and roles as the Thistle |
| Mourner | 2,540 | Body, Head (veil, hands and forearms, `head`), Tears (glowing; no role: weld still) |
| Mourner asleep | 2,792 | Statue, Plinth (all still, nothing glows) |

- **Hedgewarden:** about 9.7 tall and 6.6 wide; the shear tips are about 9 studs in front of its middle. The
  existing walk cycle only rocks the Arm gently: a lunge or a shear snap needs new code.
- **Heartwood:** about 23 across and 15 tall. Shutter joints are at the hinges: Front (0, 8.3, −2.55), Right
  (−2.55, 8.3, 0), Back (0, 8.3, 2.55), Left (2.55, 8.3, 0). To open at 33% health, turn each shutter about 110°
  about the level line through its joint, at right angles to the line from the trunk's middle to that joint, top
  moving outward. Until that role is coded the shutters stay closed and hide the heart.
- **Possible problem:** the Heartwood's blossom ring sits 4.4 to 11.5 studs out from the trunk at a height of 10.5
  to 14.6, so from the camera above it may hide players standing close to the tree. It may need to fade or shrink.

## Room pieces, guns, bullets and props (Clay's second job)

Previews are in `C:\Users\My Little Pony\Documents\Roblox\Enter\art\renders\garden\` (kit and props), in
`art\renders\` as `<gun>_side.png`, `<gun>_top.png`, `<gun>_3q.png`, and in `art\renders\bullets\floor5\`. The
Manager looked at the kit sheet and the Hummingbird: the hedge blocks, the rose-topped hedge pillar and the white
balustrade read well, and the Hummingbird is clearly a green bird with a long needle beak. Clay's own weakest
pieces: the root tangle looks spidery, the hedge blocks read a little polka-dot, the Graftvine's knife is thin, and
the fountain's water streams look like thin legs.

Everything is under budget. Every piece stands on the ground with its front facing −Z.

**Real sizes in studs (width × height × depth),** for setting each mesh's Size after import:

| Piece | Size | Piece | Size |
|---|---|---|---|
| HedgeBlockS | 4.21 × 3.14 × 2.22 | HedgeBlockM | 8.19 × 4.17 × 2.67 |
| HedgeBlockL | 12.21 × 6.24 × 3.30 | HedgePillar | 4.00 × 7.98 × 4.17 |
| Balustrade | 8.20 × 3.29 × 1.56 | Flagstone | 4.00 × 0.34 × 4.00 |
| RoseBush | 3.27 × 2.29 × 2.85 | PergolaArch | 8.38 × 9.41 × 1.89 |
| PergolaBeam | 8.00 × 0.75 × 1.00 | GlasshousePanel | 6.20 × 7.95 × 0.50 |
| LanternPost | 1.00 × 6.25 × 1.00 | RootTangle | 5.93 × 1.13 × 5.69 |
| Fountain | 9.00 × 8.89 × 9.00 | Sundial | 12.00 × 1.40 × 12.00 |
| TopiaryKeeper | 3.23 × 5.62 × 3.30 | TopiaryBell | 3.22 × 5.54 × 3.22 |
| TopiaryEclipse | 4.23 × 6.41 × 3.20 | TopiaryAutomaton | 3.20 × 5.25 × 3.20 |
| TopiaryClimber | 4.61 × 5.36 × 4.15 | FlowerbedWilted | 5.02 × 0.72 × 5.14 |
| FlowerbedBloom | 5.02 × 1.00 × 5.14 | SlatePost | 2.16 × 3.92 × 1.04 |
| DeskJournal | 3.00 × 3.38 × 1.64 | SpecimenCase | 1.40 × 2.31 × 1.45 |
| ToolWall | 6.00 × 4.00 × 0.50 | SeedDrawers | 3.20 × 3.12 × 1.68 |

- **PillarTemplate5:** the game copies every child of the template, and only the child named "Pillar" blocks
  players and bullets. So the real template needs an invisible "Pillar" part, 4 × 8 × 4 at height 4, plus the
  HedgePillar mesh as a decoration child. `Garden.lua` leaves alone a template it didn't make.
- **Guns:** one mesh per gun id, muzzle along −Z, laid out like the existing guns. Grip points: changeling
  (0, −0.142, 0.394); hummingbird (0, −0.189, 0.395); whirligig (−0.012, −0.241, 0.352); graft
  (−0.139, −0.255, 0.392). Floor 4's `Length` values aren't recorded; the game uses 2 when there is none, and 2 to
  2.5 should match.
- **Whirligig rotor:** `gun_whirligig_rotor` is the piece that spins, about the gun's up axis. Its hub is at its
  middle; place it at the gun's `rotor` point (−0.012, 0.489, −0.028) and scale it by the same factor the held gun
  gets. Needs code.
- **Flowerbed:** `FlowerbedWilted` and `FlowerbedBloom` are the same bed at the same footprint: swap one for the
  other when it blooms.
- **Bullets:** layers and sizes are in `art\export\bullets\floor5_layers.txt`. `whirligig_whirl` is a flat swirl
  about 2 across in bullet-look units, to be sized to the 10-stud pull. `graft_mark` is a flat wreath to lay on or
  under the grafted enemy.
- **Sundial:** already turned for the game's camera; the gnomon points north (−Z), toward the Crown.
- **Not made** (they weren't on the art list): the chalk words under the tool wall, "FOR NEXT SPRING" in the Seed
  Vault, and the words on the top step. Those are drawn by the game as text.

## Where everything was filed in Studio (2026-11-10)

Done by the Manager from the four imported "Scene" models, which were then removed from Workspace.

| What | Where | How |
|---|---|---|
| Creatures | `ServerStorage.EnemyModels`: `thistle`, `thornback`, `mourner`, `warden`, `heartwood` | Rigged like floor 4's: an invisible 1-stud `Core` (the PrimaryPart) 3 studs above the feet; a Weld `Anim` from Core to the main piece (`Body`, or `Trunk` for the Heartwood); each jointed piece on a Weld `Limb` from the main piece, at its joint, with a `Role`; still pieces (Lantern, Tears, Canopy, Heart, Eyes) on a Weld `Fixed`. Numbers from `art/export/garden_creatures_rig.txt`. Every piece sat within 0.001 studs of where that file says. |
| Roles | | Hedgewarden: Head `head`, Arm `rightArm`, LeftLeg `rightLeg`, RightLeg `leftLeg` (floor 4's left-right swap). Thistle and Thornback: FrontLeftLeg and BackRightLeg `rightLeg`, FrontRightLeg and BackLeftLeg `leftLeg`; Puff or Head `head`. Mourner: Head `head`. Heartwood: four shutters `shutter`. |
| Sleeping Mourner | `ServerStorage.GardenKit.MournerAsleep` (Statue and Plinth) | Kept for later (a statue); the game greys the awake model while it sleeps and doesn't use this yet. |
| Guns | `ReplicatedStorage.GunModels`: `changeling`, `hummingbird`, `whirligig`, `graft`, `whirligig_rotor` | One anchored mesh each, with `Grip` as listed above and `Length` 2.5, 2.6, 2.1 and 2.5. The rotor has no attribute: the code's own rotor point is used. |
| Bullets | `ReplicatedStorage.BulletModels`: `whirligig`, `whirligig_whirl`, `changeling`, `hummingbird`, `graft`, `graft_mark` | A model per bullet, a mesh per layer named `body`, `detail`, `core`, `glow` or `aura`, with `LookSize` and `LookOffset` from `floor5_layers.txt`. The file was imported twice; one copy was used and both removed. |
| Room pieces and props | `ServerStorage.GardenKit` (a folder of 26 meshes, `Kit_<piece>` and `Prop_<piece>`) | `Garden.lua` places the twelve props it knows; `Secrets.lua` uses the two flowerbeds. **The twelve `Kit_` room pieces (hedge blocks, balustrade, flagstone, rose bush, pergola arch and beam, glasshouse panel, lantern post, root tangle) are filed but nothing places them yet**: the walls and hedges are still plain parts. |
| Mosaic pictures | `ServerStorage.GardenKit`: Decals `mosaic_skull` (71800643276398), `mosaic_bell` (137028629426653), `mosaic_moon` (123322383547269), `mosaic_clock` (96327846178571), `mosaic_tree` (123387657337536) | Uploaded through Studio to the user's account. `Garden.lua` lays each on its tile in the Long Pergola, turned so its top points north for the camera. The first upload try may have left a spare copy of some of them in the account's images: harmless. |
| Hedge cover | `ServerStorage.PillarTemplate5` | An invisible solid `Pillar` 4 x 8 x 4 with the `Kit_HedgePillar` mesh as its look. No `GardenStandIn` attribute, so `Garden.lua` keeps it. |

After filing, `Garden`, `Doors` and `Atmosphere` were re-run (3,611 parts in the rooms and walks, 102 doors).

**Texture warnings.** For some minutes after an import the output shows "No asset content representation found"
for the new texture ids. The textures still draw (the hedge pillars' roses showed in play). It is Roblox still
preparing the new uploads, and it most likely explains the same warning seen once before (backlog item 24).
