# The Gear Grinder, built in Blender from code: a stubby launcher with a big sawtooth gear riding in a cage on top
# (what the camera above sees), a wide slot of a muzzle the gear flies out of, a crank on its side that winds it, a
# copper spring drum, and a wooden grip.
# Run: blender -b --factory-startup -P art/blender/gear.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

BRASS = mottled("Brass", srgb(220, 170, 84), srgb(160, 112, 50), scale=10, rough=0.3)
BRASS_DARK = material("BrassDark", srgb(128, 90, 44), rough=0.4, metal=1.0)
STEEL = mottled("Steel", srgb(180, 182, 190), srgb(120, 122, 132), scale=12, rough=0.25)
COPPER = material("Copper", srgb(196, 110, 66), rough=0.3, metal=1.0)
IRON = material("Iron", srgb(46, 44, 52), rough=0.45, metal=0.9)
WOOD = material("GripWood", srgb(84, 52, 34), rough=0.55, grain=True)
BORE = material("Bore", srgb(18, 12, 12), rough=0.9)

# The body: a flat box frame that widens to a slot at the front ------------------------------------------------
side_prism("Frame", [(-0.6, 0.05), (-0.6, 0.42), (1.2, 0.42), (1.45, 0.34), (1.45, 0.12), (-0.25, 0.05)], -0.22, 0.22, IRON, bevel=0.04)
box("Slot", (0.1, 0.36, 0.12), (1.46, 0, 0.26), BORE)
for sy in (-1, 1):
    box("Rail", (1.7, 0.06, 0.08), (0.55, sy * 0.24, 0.44), BRASS_DARK, bevel=0.015)

# The saw gear on top, in a cage of brass hoops ------------------------------------------------------------------
gear_shape("Saw", 0.55, 0.06, 18, STEEL, loc=(0.55, 0, 0.55), tooth=0.12, hole=0.12)
cyl("SawHub", 0.12, 0.12, (0.55, 0, 0.58), BRASS, rot=(0, 0, 0), verts=12)
for k in range(2):
    # (Low arches over the gear: half hoops, squashed down.)
    a = math.radians(-45 + k * 90)
    torus("Cage", 0.64, 0.025, (0.55, 0, 0.46), BRASS, rot=(math.pi / 2, 0, a), keep=lambda v: v.y >= -0.01).scale = (1, 0.45, 1)

# The crank and spring drum on its side ---------------------------------------------------------------------------
cyl("Drum", 0.24, 0.24, (-0.15, 0.32, 0.25), COPPER, rot=(math.pi / 2, 0, 0), verts=20)
box("CrankArm", (0.06, 0.06, 0.42), (-0.15, 0.48, 0.42), BRASS, bevel=0.01)
cyl("CrankKnob", 0.06, 0.18, (-0.15, 0.56, 0.62), WOOD, rot=(math.pi / 2, 0, 0), verts=10)

# Grip and trigger ------------------------------------------------------------------------------------------------
side_prism("Grip", [(-0.3, 0.08), (-0.6, 0.08), (-0.86, -0.62), (-0.6, -0.7), (-0.44, -0.26)], -0.13, 0.13, WOOD, bevel=0.05, segments=3)
side_prism("Butt", [(-0.88, -0.6), (-0.58, -0.68), (-0.56, -0.76), (-0.9, -0.68)], -0.14, 0.14, BRASS, bevel=0.02)
torus("TriggerGuard", 0.15, 0.03, (-0.12, 0, 0.02), IRON, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.06, 0.06, 0.18), (-0.1, 0, 0.0), BRASS, bevel=0.02, rot=(0, math.radians(-18), 0))

studio(target=(0.4, 0, 0.2))
shoot("gear_side.png", (0.4, -7.6, 1.4), target=(0.4, 0, 0.0))
shoot("gear_top.png", (0.4, -2.4, 7.8), target=(0.4, 0, 0.1))
save("gear")
