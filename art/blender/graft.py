# The Graftvine (gun id "graft"), built in Blender from code: a brass grafting gun (floor 5, the Dawnlit Garden). A
# brass frame, a coiled vine magazine on top (a green vine wound round a brass spool, leaves and a bud sprouting off
# it, what the camera above sees), the vine's end fed down into a short barrel, and for a muzzle a hooked grafting
# knife, the needle bore under its spine. A dark wood grip with a brass butt.
# Run: blender -b --factory-startup -P art/blender/graft.py -- <out dir>
#      then blender -b <out dir>/graft.blend -P art/blender/export_gun.py -- art/export graft -0.58 0 -0.3
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403
from garden_common import bake_transforms, leaf_blade, low_ball  # noqa: E402

BRASS = mottled("Brass", srgb(226, 180, 92), srgb(168, 120, 56), scale=10, rough=0.28)
BRASS_DARK = material("BrassDark", srgb(140, 98, 46), rough=0.4, metal=1.0)
STEEL = material("KnifeSteel", srgb(206, 210, 216), rough=0.18, metal=1.0)
EDGE = material("KnifeEdge", srgb(244, 246, 250), rough=0.1, metal=1.0)
VINE = mottled("Vine", srgb(110, 160, 80), srgb(70, 116, 54), scale=16, rough=0.6)
LEAF = mottled("GraftLeaf", srgb(140, 196, 104), srgb(90, 146, 70), scale=12, rough=0.6)
BUD = material("Bud", srgb(240, 150, 172), rough=0.45)
WOOD = material("GripWood", srgb(84, 54, 38), rough=0.55, grain=True)
BORE = material("Bore", srgb(18, 12, 12), rough=0.9)

# The frame and barrel ----------------------------------------------------------------------------------------
side_prism("Frame", [(-0.72, 0.06), (-0.72, 0.4), (-0.6, 0.46), (0.75, 0.46), (0.86, 0.38), (0.86, 0.12), (-0.28, 0.06)], -0.14, 0.14, BRASS_DARK, bevel=0.03)
box("Plate", (1.3, 0.3, 0.04), (0.05, 0, 0.47), BRASS, bevel=0.01)
cyl("Barrel", 0.09, 0.6, (1.12, 0, 0.26), BRASS, verts=14)
cyl("BarrelRing", 0.12, 0.08, (0.9, 0, 0.26), BRASS_DARK, verts=14)
cyl("Bore", 0.05, 0.02, (1.42, 0, 0.26), BORE, verts=10)

# The muzzle: a hooked grafting knife riding over the bore, its spine to the top, the edge hooking down at the tip --
blade = [(0.86, 0.34), (1.3, 0.38), (1.62, 0.4), (1.86, 0.36), (2.0, 0.26), (2.02, 0.16), (1.92, 0.2), (1.78, 0.28), (1.5, 0.3), (1.2, 0.3), (0.86, 0.3)]
side_prism("Knife", blade, -0.018, 0.018, STEEL, bevel=0.006)
side_prism("KnifeEdge", [(1.5, 0.3), (1.78, 0.28), (1.92, 0.2), (2.02, 0.16), (1.98, 0.22), (1.8, 0.31), (1.5, 0.33)], -0.024, 0.024, EDGE)
box("KnifeBolster", (0.12, 0.12, 0.16), (0.86, 0, 0.34), BRASS, bevel=0.015)

# The coiled vine magazine on top: a brass spool lying along the gun, the vine wound round it ------------------------
S = (0.02, 0, 0.66)
cyl("Spool", 0.1, 0.9, S, BRASS_DARK, verts=14)
for x in (-0.44, 0.48):
    cyl("SpoolFlange", 0.22, 0.04, (S[0] + x, 0, S[2]), BRASS, verts=16)
for x in (-0.36, 0.38):
    box("SpoolPost", (0.06, 0.06, 0.18), (S[0] + x, 0, 0.53), BRASS)
turns, steps = 5, 7
coil = []
for i in range(turns * steps + 1):
    t = i / (turns * steps)
    a = t * turns * 2 * math.pi
    coil.append((S[0] - 0.38 + 0.78 * t, math.cos(a) * 0.15, S[2] + math.sin(a) * 0.15))
# (Then off the front of the spool and down into the barrel's breech.)
coil += [(0.6, 0.06, 0.62), (0.74, 0.05, 0.5), (0.82, 0.0, 0.36)]
tube("Vine", coil, 0.04, VINE, smooth=2, round_=1)
for k, i in enumerate((5, 12, 18, 24, 30)):
    p = coil[i]
    leaf_blade("Leaf", 0.26, 0.15, (p[0], p[1], p[2] + 0.02), LEAF, angle=(k * 2.3) % (2 * math.pi), droop=-0.25)
# (A bud sprouting off the top of the coil, and a curl of tendril.)
tube("Shoot", [coil[17], (coil[17][0] + 0.02, 0.02, 0.92), (coil[17][0] + 0.08, 0.0, 1.0)], 0.022, VINE, smooth=3, round_=1)
low_ball("Bud", (0.1, 0.1, 0.13), (coil[17][0] + 0.09, 0.0, 1.04), BUD, seg=8, rings=5)
tendril = [(-0.48, 0.0, 0.66), (-0.58, 0.08, 0.72), (-0.62, 0.0, 0.8), (-0.56, -0.06, 0.76), (-0.56, 0.0, 0.72)]
tube("Tendril", tendril, 0.015, VINE, smooth=3, round_=1)

# The grip and trigger ---------------------------------------------------------------------------------------
side_prism("Grip", [(-0.3, 0.08), (-0.62, 0.08), (-0.86, -0.62), (-0.6, -0.7), (-0.44, -0.26)], -0.12, 0.12, WOOD, bevel=0.05, segments=2)
side_prism("Butt", [(-0.88, -0.6), (-0.58, -0.68), (-0.56, -0.76), (-0.9, -0.68)], -0.13, 0.13, BRASS, bevel=0.02)
torus("TriggerGuard", 0.15, 0.025, (-0.12, 0, 0.02), BRASS_DARK, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.05, 0.05, 0.17), (-0.1, 0, 0.0), BRASS, bevel=0.015, rot=(0, math.radians(-18), 0))

bake_transforms()
studio(target=(0.6, 0, 0.2))
shoot("graft_side.png", (0.6, -8.0, 1.4), target=(0.6, 0, 0.0))
shoot("graft_top.png", (0.6, -2.4, 8.2), target=(0.6, 0, 0.1))
shoot("graft_3q.png", (4.6, -4.8, 3.4), target=(0.6, 0, 0.15))
save("graft")
