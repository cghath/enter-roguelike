# The Dawnlit Garden's (floor 5's) "stop and look" props, built in Blender from code, the way garden_kit.py builds
# its room pieces (each its own piece; export_pieces.py makes each one mesh with its own texture), standing on z = 0,
# front to -Y (Roblox's -Z), flat things lying flat:
#   Fountain            the Fountain Court's middle, 9 across: a stone basin, a hooded statue holding a sapling up
#   Sundial             the Rose Terrace's bronze dial in the floor, 12 across, its rim lettered (Cinzel) with
#                       I COUNT ONLY THE HOURS THAT BLOOM, the words over its north side, its gnomon pointing north,
#                       turned to read from Roblox's camera
#   TopiaryKeeper, TopiaryBell, TopiaryEclipse, TopiaryAutomaton   the four old bosses clipped in hedge, on planters
#   TopiaryClimber      the Hedge Court's half-clipped climber holding a gun (the lower half still rough hedge)
#   FlowerbedWilted, FlowerbedBloom   the secret's flowerbed, the same bed in its two states (swap one for the other)
#   SlatePost, DeskJournal, SpecimenCase, ToolWall, SeedDrawers     the small prompt props
# Run: blender -b --factory-startup -P art/blender/garden_props.py -- <out dir>
#      then blender -b <out dir>/garden_props.blend -P art/blender/export_pieces.py -- art/export/garden garden_props 512 Fountain=1024 Sundial=1024
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunkit  # noqa: E402
from gunkit import *  # noqa: E402,F403
from garden_common import *  # noqa: E402,F403

X = [0.0]
SPOTS = {}


def next_spot(name, width):
    x = X[0] + width / 2
    X[0] += width + 4
    SPOTS[name] = (x, 0, 0)
    return (x, 0, 0)


def since(mark):
    return [p for p in gunkit.parts[mark:] if p.name in bpy.data.objects]


def line(name, pts, w, mat, z, h=0.03):
    """A chalk or ink line through points (x, y) lying flat at height z: thin boxes end to end."""
    out = []
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        length = math.hypot(bx - ax, by - ay)
        out.append(box(name, (length + w, w, h), ((ax + bx) / 2, (ay + by) / 2, z), mat, rot=(0, 0, math.atan2(by - ay, bx - ax))))
    return out


def standing(objs, y):
    """Stands flat-made parts up on a wall facing -Y: their XY plane turned to XZ, at depth y."""
    for o in objs:
        o.data.transform(Matrix.Translation((0, y, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X"))


# The fountain: 9 across --------------------------------------------------------------------------------------------
turned("Basin", [(4.5, 0), (4.5, 0.9), (4.2, 1.0), (4.0, 1.0), (4.0, 0.3), (0.0, 0.3)], STONE, steps=32)
torus("BasinLip", 4.3, 0.18, (0, 0, 1.02), STONE_DARK, rot=(0, 0, 0))
cyl("Water", 4.05, 0.06, (0, 0, 0.75), WATER, rot=(0, 0, 0), verts=32)
turned("Pedestal", [(1.5, 0.3), (1.5, 0.7), (1.0, 0.9), (0.8, 1.6), (1.2, 1.8), (1.2, 2.05)], STONE, steps=16)
turned("Bowl", [(0.9, 1.7), (2.0, 2.0), (2.1, 2.25), (1.9, 2.2), (0.0, 2.1)], STONE, steps=20)
cyl("BowlWater", 1.85, 0.04, (0, 0, 2.18), WATER, rot=(0, 0, 0), verts=20)
for k in range(8):
    # (Spouts from the bowl's lip falling into the basin.)
    a = 2 * math.pi * k / 8
    tube("Spill", [(math.cos(a) * 2.05, math.sin(a) * 2.05, 2.2), (math.cos(a) * 2.5, math.sin(a) * 2.5, 1.9), (math.cos(a) * 2.75, math.sin(a) * 2.75, 0.8)], 0.07, WATER, smooth=2, round_=1)
# The hooded figure, on a drum in the bowl's middle: a long robe, the hood bowed, both arms raised, holding a sapling up.
cyl("Drum", 0.7, 0.5, (0, 0, 2.35), STONE_DARK, rot=(0, 0, 0), verts=16)
turned("Robe", [(1.0, 2.55), (0.95, 2.8), (0.72, 3.8), (0.58, 4.8), (0.62, 5.3), (0.5, 5.55), (0.0, 5.62)], STONE, steps=16)
for k in range(6):
    # (Folds down the robe.)
    a = 2 * math.pi * k / 6 + 0.25
    tube("Fold", [(math.cos(a) * 0.62, math.sin(a) * 0.62, 4.6), (math.cos(a) * 0.82, math.sin(a) * 0.82, 3.6), (math.cos(a) * 0.98, math.sin(a) * 0.98, 2.62)], 0.08, STONE, smooth=2, round_=1)
low_ball("Head", (0.6, 0.6, 0.66), (0, -0.08, 5.9), STONE_DARK, seg=10, rings=6)
turned("Hood", [(0.5, 5.45), (0.5, 5.8), (0.42, 6.15), (0.2, 6.38), (0.0, 6.42)], STONE, steps=14)
cyl("HoodOpening", 0.3, 0.12, (0, -0.42, 5.85), INK, rot=(math.pi / 2, 0, 0), verts=10)
for sx in (-1, 1):
    tube("Arm", [(sx * 0.45, 0, 5.3), (sx * 0.62, -0.1, 5.9), (sx * 0.42, -0.15, 6.6), (sx * 0.14, -0.12, 7.0)], 0.15, STONE, taper=0.7, smooth=3, round_=1)
    low_ball("Hand", (0.24, 0.22, 0.2), (sx * 0.12, -0.12, 7.05), STONE_DARK, seg=8, rings=5)
# The sapling: a thin white stem, a few leaves, a few rose blossoms (the only colour on the statue).
tube("Sapling", [(0, -0.12, 6.9), (0.05, -0.12, 7.5), (-0.05, -0.1, 8.0), (0.0, -0.1, 8.4)], 0.07, BARK, taper=0.5, smooth=3, round_=1)
for k, (x, y, z, d) in enumerate(((0, -0.1, 8.55, 1.0), (0.45, -0.05, 8.2, 0.7), (-0.42, -0.2, 8.3, 0.7), (0.1, 0.25, 8.35, 0.6))):
    lump("Canopy", (d, d * 0.9, d * 0.7), (x, y, z), LEAF_PALE, seed=60 + k)
for x, y, z in ((0.2, -0.45, 8.6), (-0.35, -0.4, 8.45), (0.5, -0.25, 8.35)):
    rose("Blossom", 0.32, (x, y, z), ROSE_PINK, ROSE_HEART, tilt=(0.6, 0, 0))
# Lilies on the water.
for k in range(5):
    a = 2 * math.pi * k / 5 + 0.4
    cyl("LilyPad", 0.35, 0.04, (math.cos(a) * 3.2, math.sin(a) * 3.2, 0.8), LEAF, rot=(0, 0, 0), verts=10)
    if k % 2 == 0:
        rose("Lily", 0.3, (math.cos(a) * 3.2, math.sin(a) * 3.2, 0.84), ROSE_WHITE, ROSE_HEART)
tag("Fountain", next_spot("Fountain", 9))

# The sundial: 12 across, lying flat in the floor ---------------------------------------------------------------------
mark = len(gunkit.parts)
cyl("Dial", 6.0, 0.24, (0, 0, 0.12), BRONZE, rot=(0, 0, 0), verts=40)
cyl("Field", 4.5, 0.04, (0, 0, 0.27), VERDIGRIS, rot=(0, 0, 0), verts=36)
# (The words on the rim, between the two rings, centred over +Y: the dial is turned half round below, which puts them
# over Roblox's north, upright for its camera.)
ring_text("Letter", "I COUNT ONLY THE HOURS THAT BLOOM", 5.22, 0.72, INK, 0.25, depth=0.0, gap=1.0, walls=False)
# Hour marks: twelve petals round the field, and a rose at the middle under the gnomon.
for h in range(12):
    a = 2 * math.pi * h / 12
    p = box("Hour", (0.7 if h % 3 else 1.0, 0.16, 0.05), (math.cos(a) * 3.9, math.sin(a) * 3.9, 0.29), BRONZE_DARK, rot=(0, 0, a))
cyl("Boss", 0.5, 0.1, (0, 0, 0.32), BRONZE_DARK, rot=(0, 0, 0), verts=12)
# The gnomon: a bronze blade standing up from the middle, its high end toward +Y (north, after the turn), so its
# shadow line points north.
side_prism("Gnomon", [(0, 0.25), (0, 0.4), (3.4, 1.4), (3.6, 1.4), (3.6, 0.25)], -0.08, 0.08, BRONZE_DARK)
gn = gunkit.parts[-1]
gn.data.transform(Matrix.Translation((0, -0.6, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
for o in since(mark):
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    o.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
tag("Sundial", next_spot("Sundial", 12))


# The topiaries: each about 3 x 3 on a stone planter, 6 to 7 high -------------------------------------------------------
def planter():
    box("Planter", (3.0, 3.0, 0.8), (0, 0, 0.4), STONE, bevel=0.06, segments=1)
    box("PlanterLip", (3.2, 3.2, 0.16), (0, 0, 0.84), STONE_DARK, bevel=0.03, segments=1)
    cyl("Trunk", 0.18, 0.8, (0, 0, 1.2), BARK, rot=(0, 0, 0), verts=8)


# The Crypt Keeper: a hooded, robed figure holding a lantern out in front.
planter()
turned("KeeperRobe", [(1.3, 0.9), (1.2, 1.4), (0.95, 2.8), (0.8, 3.8), (0.9, 4.3), (0.0, 4.4)], LEAF, steps=14)
lump("KeeperHood", (1.3, 1.3, 1.6), (0, 0.05, 4.8), LEAF_DEEP, seed=71, jitter=0.06, subdiv=2)
cyl("KeeperFace", 0.4, 0.2, (0, -0.55, 4.7), INK, rot=(math.pi / 2, 0, 0), verts=10)
tube("KeeperArm", [(0.7, -0.1, 3.9), (1.1, -0.7, 3.7), (1.3, -1.3, 3.6)], 0.22, LEAF, smooth=3, round_=1)
tube("LanternChain", [(1.3, -1.35, 3.5), (1.3, -1.35, 3.0)], 0.04, LEAF_DEEP, smooth=1, round_=1)
lump("Lantern", (0.7, 0.7, 0.85), (1.3, -1.35, 2.6), LEAF_PALE, seed=72, jitter=0.04, subdiv=2)
for k in range(5):
    a = 2 * math.pi * k / 5
    lump("Hem", (0.9, 0.7, 0.6), (math.cos(a) * 1.15, math.sin(a) * 1.15, 1.15), LEAF, seed=73 + k)
tag("TopiaryKeeper", next_spot("TopiaryKeeper", 3.2))

# The Great Bell: a clipped bell on its yoke.
planter()
turned("Bell", [(1.5, 1.6), (1.45, 1.9), (1.15, 2.4), (1.0, 3.4), (0.9, 4.2), (0.6, 4.6), (0.0, 4.7)], LEAF, steps=20)
torus("BellLip", 1.45, 0.16, (0, 0, 1.72), LEAF_DEEP, rot=(0, 0, 0))
torus("BellBand", 1.0, 0.1, (0, 0, 3.3), LEAF_DEEP, rot=(0, 0, 0))
lump("Clapper", (0.6, 0.6, 0.6), (0, 0, 1.6), LEAF_DEEP, seed=80, subdiv=2)
torus("Crown", 0.4, 0.14, (0, 0, 5.0), LEAF_DEEP, rot=(math.pi / 2, 0, 0))
tag("TopiaryBell", next_spot("TopiaryBell", 3.2))

# The Eclipse: a round sun clipped flat, a dark moon across it, a ring of clipped rays.
planter()
cyl("Stem", 0.2, 1.6, (0, 0, 2.0), BARK, rot=(0, 0, 0), verts=8)
lump("Sun", (3.0, 1.0, 3.0), (0, 0, 4.4), LEAF_PALE, seed=90, jitter=0.03, subdiv=2)
lump("Moon", (2.3, 1.1, 2.3), (0.45, -0.1, 4.55), LEAF_DEEP, seed=91, jitter=0.03, subdiv=2)
for k in range(10):
    a = 2 * math.pi * k / 10
    lump("Ray", (0.55, 0.5, 0.55), (math.cos(a) * 1.85, 0, 4.4 + math.sin(a) * 1.85), LEAF, seed=92 + k)
tag("TopiaryEclipse", next_spot("TopiaryEclipse", 4))

# The Grand Automaton: a blocky figure, a round clock face on its chest, its two hands.
planter()
for sx in (-1, 1):
    box("Leg", (0.7, 0.8, 1.4), (sx * 0.5, 0, 1.6), LEAF, bevel=0.15, segments=1)
    box("Arm", (0.6, 0.7, 1.8), (sx * 1.25, 0, 3.2), LEAF, bevel=0.15, segments=1)
    lump("Fist", (0.7, 0.7, 0.7), (sx * 1.25, 0, 2.2), LEAF_DEEP, seed=100 + sx)
box("Chest", (2.0, 1.2, 2.0), (0, 0, 3.3), LEAF, bevel=0.2, segments=1)
box("Head", (1.0, 0.9, 0.9), (0, 0, 4.8), LEAF, bevel=0.15, segments=1)
cyl("ClockFace", 0.7, 0.12, (0, -0.62, 3.35), LEAF_PALE, rot=(math.pi / 2, 0, 0), verts=16)
box("HourHand", (0.08, 0.05, 0.45), (0.08, -0.7, 3.5), LEAF_DEEP, rot=(0, math.radians(-30), 0))
box("MinuteHand", (0.07, 0.05, 0.6), (-0.12, -0.7, 3.55), LEAF_DEEP, rot=(0, math.radians(25), 0))
for sx in (-1, 1):
    lump("Eye", (0.22, 0.12, 0.22), (sx * 0.25, -0.46, 4.9), LEAF_PALE, seed=103)
tag("TopiaryAutomaton", next_spot("TopiaryAutomaton", 3.2))

# The climber: a hedge 4 wide, its top half clipped into a person holding a gun out in front (-Y), the bottom half
# still rough, as if the Warden stopped halfway.
rr = random.Random(5)
box("Rough", (3.8, 2.2, 2.6), (0, 0, 1.3), LEAF_DEEP, bevel=0.3, segments=1)
for k in range(14):
    lump("Unclipped", (rr.uniform(0.8, 1.3), rr.uniform(0.7, 1.0), rr.uniform(0.8, 1.2)), (rr.uniform(-1.8, 1.8), rr.choice((-1, 1)) * rr.uniform(0.8, 1.1), rr.uniform(0.4, 2.6)), LEAF_DEEP, seed=110 + k, jitter=0.22)
for k in range(6):
    # (Shoots sticking up out of the rough part.)
    x = rr.uniform(-1.6, 1.6)
    tube("Shoot", [(x, rr.uniform(-0.6, 0.6), 2.5), (x + rr.uniform(-0.3, 0.3), rr.uniform(-0.6, 0.6), 3.1 + rr.uniform(0, 0.4))], 0.05, LEAF, smooth=1, round_=1)
turned("Torso", [(0.75, 2.5), (0.7, 3.2), (0.8, 4.0), (0.55, 4.4), (0.0, 4.45)], LEAF, steps=12)
lump("Head", (0.8, 0.8, 0.9), (0, 0, 4.9), LEAF, seed=120, jitter=0.04, subdiv=2)
tube("GunArm", [(0.65, 0, 4.1), (0.7, -0.6, 4.0), (0.45, -1.2, 4.0)], 0.2, LEAF, smooth=3, round_=1)
tube("OtherArm", [(-0.65, 0, 4.1), (-0.4, -0.7, 3.95), (0.3, -1.2, 3.95)], 0.18, LEAF, smooth=3, round_=1)
box("Gun", (0.42, 1.4, 0.45), (0.4, -1.8, 4.08), LEAF_PALE, bevel=0.08, segments=1)
box("GunGrip", (0.28, 0.3, 0.6), (0.4, -1.25, 3.78), LEAF_PALE, bevel=0.06, segments=1)
cyl("Muzzle", 0.16, 0.3, (0.4, -2.6, 4.1), LEAF_DEEP, rot=(math.pi / 2, 0, 0), verts=10)
for k in range(5):
    # (Clippings fallen at its foot.)
    lump("Clipping", (0.3, 0.2, 0.08), (rr.uniform(-1.8, 1.8), -1.35 - rr.uniform(0, 0.4), 0.04), LEAF_PALE, seed=130 + k)
tag("TopiaryClimber", next_spot("TopiaryClimber", 4))


# The flowerbed: 5 across, a low ring of stones round soil; wilted and in bloom ----------------------------------------
def bed():
    for k in range(14):
        a = 2 * math.pi * k / 14
        box("EdgeStone", (1.1, 0.42, 0.4), (math.cos(a) * 2.3, math.sin(a) * 2.3, 0.2), STONE if k % 2 else STONE_DARK, rot=(0, 0, a + math.pi / 2))
    cyl("Soil", 2.15, 0.24, (0, 0, 0.12), SOIL, rot=(0, 0, 0), verts=24)


SPOTS_BED = [(0.0, 0.0), (1.1, 0.5), (-1.0, 0.7), (0.6, -1.1), (-0.9, -0.8), (0.0, 1.45), (1.35, -0.4)]
bed()
for k, (x, y) in enumerate(SPOTS_BED):
    a = k * 1.9
    top = (x + math.cos(a) * 0.45, y + math.sin(a) * 0.45, 0.6)
    tube("DeadStem", [(x, y, 0.2), (x + math.cos(a) * 0.1, y + math.sin(a) * 0.1, 0.9), top], 0.04, DEAD, smooth=2, round_=1)
    low_ball("DeadHead", (0.3, 0.3, 0.2), (top[0], top[1], top[2] - 0.05), DEAD_PETAL, seg=8, rings=5)
    leaf_blade("DeadLeaf", 0.5, 0.18, (x, y, 0.3), DEAD, angle=a + 2.0, droop=0.5)
for k in range(3):
    a = k * 2.1
    leaf_blade("FallenPetal", 0.18, 0.14, (math.cos(a) * 1.4, math.sin(a) * 1.2, 0.25), DEAD_PETAL, angle=a)
tag("FlowerbedWilted", next_spot("FlowerbedWilted", 5))

bed()
for k, (x, y) in enumerate(SPOTS_BED):
    a = k * 1.9
    lump("BedLeaves", (1.0, 1.0, 0.6), (x, y, 0.45), LEAF if k % 2 else LEAF_DEEP, seed=140 + k)
    rose("Bloom", 0.62, (x + 0.02, y + 0.03, 0.8), ROSE_WHITE if k % 3 else ROSE_PINK, ROSE_HEART)
tag("FlowerbedBloom", next_spot("FlowerbedBloom", 5))

# The gardener's slate on a post (Topiary Walk): a slate board tipped back to face the sky, chalk lines on it --------
box("Post", (0.3, 0.3, 3.2), (0, 0.2, 1.6), WOOD, bevel=0.03)
mark = len(gunkit.parts)
box("Board", (2.0, 1.4, 0.1), (0, 0, 0), SLATE, bevel=0.02)
box("Frame", (2.16, 1.56, 0.06), (0, 0, -0.06), WOOD_PALE)
for k, w in enumerate((1.5, 1.2, 1.4, 0.8)):
    line("Chalk", [(-0.75, 0.45 - k * 0.28), (-0.75 + w, 0.45 - k * 0.28 + 0.02 * (k % 2))], 0.05, CHALK, 0.06)
line("Sprig", [(0.55, -0.45), (0.65, -0.3), (0.62, -0.15), (0.72, 0.0)], 0.04, CHALK, 0.06)
for o in since(mark):
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    o.data.transform(Matrix.Translation((0, -0.05, 3.3)) @ Matrix.Rotation(math.radians(55), 4, "X"))
box("Ledge", (2.0, 0.18, 0.06), (0, -0.48, 2.72), WOOD_PALE)
box("ChalkStick", (0.25, 0.06, 0.06), (0.5, -0.5, 2.78), CHALK)
tag("SlatePost", next_spot("SlatePost", 2.2))

# The desk and journal (Gardener's Lodge): a small desk, the journal open on it, a quill in an ink pot, a candle ------
box("DeskTop", (3.0, 1.6, 0.16), (0, 0, 2.5), WOOD, bevel=0.03)
for sx in (-1, 1):
    for sy in (-1, 1):
        box("DeskLeg", (0.16, 0.16, 2.42), (sx * 1.35, sy * 0.65, 1.21), WOOD, bevel=0.02, segments=1)
box("Drawer", (1.2, 0.08, 0.3), (0, -0.8, 2.3), WOOD_PALE, bevel=0.02, segments=1)
for sx in (-1, 1):
    # (The open journal: two pages, each tipped up a little from the spine, lines of ink on them.)
    mark = len(gunkit.parts)
    box("Page", (0.62, 0.86, 0.04), (sx * 0.33, 0, 0), PAPER)
    box("Cover", (0.66, 0.9, 0.03), (sx * 0.34, 0, -0.035), ROSE_PINK)
    for k in range(6):
        box("InkLine", (0.44 - 0.08 * (k % 2), 0.025, 0.01), (sx * 0.34, 0.3 - k * 0.12, 0.025), INK)
    for o in since(mark):
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
        o.data.transform(Matrix.Translation((-0.2, 0, 2.64)) @ Matrix.Rotation(-sx * 0.12, 4, "Y"))
cyl("InkPot", 0.12, 0.18, (0.9, 0.35, 2.67), INK, rot=(0, 0, 0), verts=10)
tube("Quill", [(0.9, 0.35, 2.7), (0.95, 0.42, 3.0), (1.05, 0.5, 3.3)], 0.02, PAPER, smooth=1, round_=1)
leaf_blade("Feather", 0.45, 0.12, (0.95, 0.42, 2.95), PAPER, angle=0.8, droop=-1.2)
cyl("Candle", 0.09, 0.35, (-1.1, 0.4, 2.75), PAPER, rot=(0, 0, 0), verts=8)
cyl("Saucer", 0.2, 0.04, (-1.1, 0.4, 2.6), BRASS, rot=(0, 0, 0), verts=12)
low_ball("Flame", (0.1, 0.1, 0.18), (-1.1, 0.4, 3.0), LAMPLIGHT, seg=8, rings=5)
tag("DeskJournal", next_spot("DeskJournal", 3))

# The specimen case (The Glasshouse): a brass-framed glass case on a wooden plinth, a pale flower inside with a soul
# glowing in it, a brass label on the front (the camera sees the flower through the open top) ---------------------------
box("Plinth", (1.4, 1.4, 1.0), (0, 0, 0.5), WOOD, bevel=0.04, segments=1)
box("CaseFloor", (1.2, 1.2, 0.08), (0, 0, 1.04), BRASS)
for sx in (-1, 1):
    for sy in (-1, 1):
        box("Upright", (0.06, 0.06, 1.2), (sx * 0.58, sy * 0.58, 1.68), BRASS)
for sy in (-1, 1):
    box("Rail", (1.22, 0.06, 0.06), (0, sy * 0.58, 2.28), BRASS)
    box("Rail", (0.06, 1.22, 0.06), (sy * 0.58, 0, 2.28), BRASS)
box("BackPane", (1.1, 0.02, 1.1), (0, 0.57, 1.68), GLASS)
cyl("Pot", 0.2, 0.25, (0, 0, 1.2), STONE_DARK, rot=(0, 0, 0), verts=10)
tube("FlowerStem", [(0, 0, 1.3), (0.05, 0, 1.6), (0, 0.02, 1.85)], 0.025, LEAF_DEEP, smooth=2, round_=1)
for k in range(5):
    a = 2 * math.pi * k / 5
    leaf_blade("SoulPetal", 0.28, 0.16, (0, 0.02, 1.9), ROSE_WHITE, angle=a, droop=-0.4)
low_ball("Soul", (0.16, 0.16, 0.16), (0, 0.02, 1.95), SOULLIGHT, seg=8, rings=5)
box("Label", (0.6, 0.04, 0.22), (0, -0.72, 0.75), BRASS, bevel=0.01, segments=1)
for k in range(2):
    box("LabelInk", (0.42 - k * 0.12, 0.01, 0.025), (0, -0.745, 0.79 - k * 0.07), INK)
tag("SpecimenCase", next_spot("SpecimenCase", 1.4))

# The tool wall (Potting Shed): a board 6 wide, 4 high on the wall, tools hung on pegs inside their chalk outlines, and
# one huge empty outline: the shears ------------------------------------------------------------------------------------
box("Board", (6.0, 0.2, 4.0), (0, 0.1, 2.0), WOOD, bevel=0.03, segments=1)
mark = len(gunkit.parts)
# (Drawn flat, then stood up on the board's face. Chalk outlines: a trowel, a rake, a fork; the shears, huge.)
trowel = [(-2.5, 1.4), (-2.2, 1.4), (-2.1, 0.8), (-2.35, 0.5), (-2.6, 0.8), (-2.5, 1.4)]
line("Outline", trowel + [(-2.4, 1.4), (-2.4, 1.8)], 0.04, CHALK, 0)
line("Outline", [(-1.6, -1.6), (-1.6, 1.6)], 0.04, CHALK, 0)
line("Outline", [(-2.0, 1.6), (-1.2, 1.6)], 0.04, CHALK, 0)
line("Outline", [(-2.6, -0.4), (-2.6, -1.7)], 0.04, CHALK, 0)
for x in (-2.75, -2.6, -2.45):
    line("Outline", [(x, -1.7), (x, -1.95)], 0.04, CHALK, 0)
# The shears: two long blades crossed at a pivot, two looped handles, all in chalk, nothing hanging in them.
for s in (-1, 1):
    line("Shears", [(0.2 + s * 0.15, -1.7), (1.3, 0.2), (1.3 - s * 0.15 + 0.25 * s, 1.75), (1.3 - s * 0.05, 0.2)], 0.05, CHALK, 0)
    line("Shears", [(1.3, 0.2), (1.3 + s * 0.9, -0.8), (1.3 + s * 1.1, -1.5), (1.3 + s * 0.7, -1.6), (1.3 + s * 0.55, -0.9), (1.3, 0.2)], 0.05, CHALK, 0)
cyl("ShearsPivot", 0.12, 0.02, (1.3, 0.2, 0), CHALK, rot=(0, 0, 0), verts=10)
standing(since(mark), -0.01)
for o in since(mark):
    o.data.transform(Matrix.Translation((0, 0, 2.0)))
# The hung tools (inside their outlines): a trowel, a rake, a hand fork.
box("Peg", (0.08, 0.3, 0.08), (-2.4, -0.15, 3.9), WOOD_PALE)
box("TrowelHandle", (0.1, 0.1, 0.45), (-2.4, -0.1, 3.6), WOOD_PALE, bevel=0.02, segments=1)
side_prism("TrowelBlade", [(-2.5, 3.38), (-2.2, 3.38), (-2.12, 2.85), (-2.35, 2.55), (-2.58, 2.85)], -0.04, 0.0, IRON_WHITE)
box("RakeHandle", (0.08, 0.08, 3.2), (-1.6, -0.1, 2.0), WOOD_PALE)
box("RakeHead", (0.8, 0.08, 0.1), (-1.6, -0.1, 3.6), IRON_WHITE)
box("ForkHandle", (0.1, 0.1, 1.2), (-2.6, -0.1, 1.0), WOOD_PALE)
for x in (-2.75, -2.6, -2.45):
    box("Tine", (0.05, 0.05, 0.28), (x, -0.1, 0.18), IRON_WHITE)
box("Peg", (0.08, 0.3, 0.08), (1.3, -0.15, 2.2), WOOD_PALE)
tag("ToolWall", next_spot("ToolWall", 6))

# The seed drawers (Seed Vault): a cabinet of little drawers, brass pulls and paper labels, one drawer pulled out with
# seeds in it --------------------------------------------------------------------------------------------------------
box("Cabinet", (3.0, 1.2, 3.0), (0, 0, 1.5), WOOD, bevel=0.04, segments=1)
box("CabinetTop", (3.2, 1.3, 0.12), (0, 0, 3.06), WOOD_PALE, bevel=0.02, segments=1)
for r in range(4):
    for c in range(4):
        x, z = -1.05 + c * 0.7, 0.45 + r * 0.7
        out = (r, c) == (1, 2)
        dy = -0.35 if out else 0.0
        box("Drawer", (0.62, 0.06, 0.6), (x, -0.6 + dy, z), WOOD_PALE, bevel=0.015, segments=1)
        box("Pull", (0.16, 0.05, 0.05), (x, -0.65 + dy, z - 0.12), BRASS)
        box("SeedLabel", (0.32, 0.01, 0.14), (x, -0.635 + dy, z + 0.1), PAPER)
        if out:
            box("DrawerBox", (0.58, 0.34, 0.3), (x, -0.78, z - 0.12), WOOD_PALE)
            for k in range(5):
                low_ball("Seed", (0.12, 0.08, 0.07), (x - 0.2 + k * 0.1, -0.78 + 0.05 * (k % 2), z + 0.05), SOIL, seg=6, rings=4)
tag("SeedDrawers", next_spot("SeedDrawers", 3.2))

# Previews -----------------------------------------------------------------------------------------------------------
daylight(target=(X[0] / 2, 0, 2))
cam = scene.camera
cam.data.ortho_scale = X[0] + 4
scene.render.resolution_x, scene.render.resolution_y = 1800, 300
shoot_roblox_top("garden_props_top.png", (X[0] / 2, 0))
scene.render.resolution_x, scene.render.resolution_y = 1000, 1000
for name, scale, h in (("Fountain", 11, 4), ("Sundial", 13, 0), ("TopiaryKeeper", 13, 3), ("TopiaryEclipse", 13, 3), ("TopiaryClimber", 7, 3), ("FlowerbedWilted", 13, 1), ("SlatePost", 10, 2), ("SpecimenCase", 12, 2), ("SeedDrawers", 7, 2)):
    x = SPOTS[name][0]
    cam.data.ortho_scale = scale
    if name == "Sundial":
        shoot_roblox_top("garden_props_sundial.png", (x, 0))
    else:
        tgt = (x + scale * 0.32, 0, h) if name in ("TopiaryKeeper", "TopiaryEclipse", "FlowerbedWilted", "SlatePost", "SpecimenCase") else (x, 0, h)
        shoot("garden_props_%s.png" % name.lower(), (tgt[0] + 22, -30, tgt[2] + 20), target=tgt)
save("garden_props")
