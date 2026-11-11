# The Changeling, built in Blender from code: a pale-wood hand crossbow (floor 5, the Dawnlit Garden). A light ash
# stock, a recurved prod across the front with brass-capped tips (from above: a wide bow over the gun, what the
# camera sees), the string drawn back to a brass nut, a seed bolt laid in the groove (a long seed for a head, two
# leaves for fletching), a carved leaf on the stock, and a pale grip with a brass butt.
# Run: blender -b --factory-startup -P art/blender/changeling.py -- <out dir>
#      then blender -b <out dir>/changeling.blend -P art/blender/export_gun.py -- art/export changeling -0.58 0 -0.3
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403
from garden_common import bake_transforms, leaf_blade  # noqa: E402

ASH = material("Ash", srgb(222, 200, 160), rough=0.5, grain=True)
ASH_DARK = material("AshDark", srgb(170, 140, 100), rough=0.55, grain=True)
BRASS = mottled("Brass", srgb(222, 178, 96), srgb(166, 120, 58), scale=10, rough=0.3)
STRING = material("String", srgb(246, 240, 226), rough=0.7)
SEED = mottled("Seed", srgb(150, 110, 62), srgb(102, 72, 40), scale=14, rough=0.5)
SEED_STRIPE = material("SeedStripe", srgb(236, 220, 176), rough=0.5)
LEAF = mottled("BoltLeaf", srgb(140, 190, 100), srgb(90, 140, 66), scale=12, rough=0.6)
SHAFT = material("Shaft", srgb(200, 190, 150), rough=0.6)

# The stock ------------------------------------------------------------------------------------------------
side_prism("Stock", [(-0.75, 0.05), (-0.75, 0.34), (-0.55, 0.38), (1.3, 0.38), (1.45, 0.3), (1.45, 0.14), (-0.25, 0.05)], -0.13, 0.13, ASH, bevel=0.035)
box("Groove", (1.75, 0.07, 0.03), (0.55, 0, 0.385), ASH_DARK)
for sy in (-1, 1):
    # (A leaf carved into each side of the stock.)
    leaf_blade("Carving", 0.5, 0.18, (-0.35, sy * 0.132, 0.22), LEAF, angle=0, thick=0.012, roll=math.pi / 2)
for x in (-0.45, 0.95):
    box("Band", (0.06, 0.28, 0.36), (x, 0, 0.22), BRASS, bevel=0.012)

# The prod: a recurved bow across the front, a riser block holding it -----------------------------------------
box("Riser", (0.22, 0.34, 0.2), (1.32, 0, 0.36), ASH_DARK, bevel=0.03)
tips = {}
for sy in (-1, 1):
    limb = [(1.36, sy * 0.12, 0.38), (1.42, sy * 0.42, 0.38), (1.34, sy * 0.72, 0.38), (1.18, sy * 0.92, 0.38), (1.22, sy * 1.02, 0.38)]
    tube("Limb", limb, 0.06, ASH, taper=0.55, smooth=4, round_=2)
    ball("Tip", (0.1, 0.1, 0.1), limb[-1], BRASS)
    tips[sy] = limb[-1]
    tube("String", [tips[sy], (0.62, sy * 0.45, 0.4), (0.2, sy * 0.02, 0.42)], 0.012, STRING, smooth=1, round_=1)
box("Nut", (0.16, 0.2, 0.1), (0.18, 0, 0.42), BRASS, bevel=0.02)

# The seed bolt in the groove ---------------------------------------------------------------------------------
cyl("BoltShaft", 0.03, 1.4, (0.95, 0, 0.44), SHAFT, verts=10)
ball("SeedHead", (0.36, 0.15, 0.15), (1.78, 0, 0.44), SEED)
cone("SeedPoint", 0.07, 0.14, (2.01, 0, 0.44), SEED)
for sy in (-1, 1):
    box("SeedStripe", (0.28, 0.02, 0.02), (1.78, sy * 0.068, 0.46), SEED_STRIPE, rot=(sy * 0.4, 0, 0))
    leaf_blade("Fletch", 0.3, 0.14, (0.3, sy * 0.02, 0.47), LEAF, angle=math.pi - sy * 0.35, droop=-0.1)

# The grip, trigger and guard ------------------------------------------------------------------------------------
side_prism("Grip", [(-0.3, 0.08), (-0.62, 0.08), (-0.86, -0.62), (-0.6, -0.7), (-0.44, -0.26)], -0.12, 0.12, ASH, bevel=0.05, segments=3)
side_prism("Butt", [(-0.88, -0.6), (-0.58, -0.68), (-0.56, -0.76), (-0.9, -0.68)], -0.13, 0.13, BRASS, bevel=0.02)
torus("TriggerGuard", 0.15, 0.025, (-0.12, 0, 0.02), BRASS, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.05, 0.05, 0.17), (-0.1, 0, 0.0), BRASS, bevel=0.015, rot=(0, math.radians(-18), 0))

bake_transforms()
studio(target=(0.6, 0, 0.2))
shoot("changeling_side.png", (0.6, -8.0, 1.4), target=(0.6, 0, 0.0))
shoot("changeling_top.png", (0.6, -2.4, 8.2), target=(0.6, 0, 0.1))
shoot("changeling_3q.png", (4.6, -4.8, 3.4), target=(0.6, 0, 0.15))
save("changeling")
