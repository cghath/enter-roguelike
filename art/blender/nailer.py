# The Coffin Nailer, built in Blender from code: a little coffin for a body (its outline is what the top-down
# camera sees), iron straps, brass nails, a bone cross on the lid, a nail-gun nose and a strip of nails underneath.
# Run: blender -b --factory-startup -P art/blender/nailer.py -- <out dir>
# Writes nailer.blend plus side and top-down renders (export with export_gun.py).
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

WOOD = material("CoffinWood", srgb(92, 52, 36), rough=0.65, grain=True)
LID = material("LidWood", srgb(122, 74, 50), rough=0.6, grain=True)
GRIP = material("GripWood", srgb(70, 44, 32), rough=0.55, grain=True)
IRON = material("Iron", srgb(46, 46, 54), rough=0.45, metal=0.9)
STEEL = material("Steel", srgb(200, 200, 215), rough=0.28, metal=1.0)
BRASS = material("Brass", srgb(214, 160, 70), rough=0.35, metal=1.0)
BONE = material("BoneGlow", srgb(236, 228, 200), rough=0.4, glow=1.2)

# The coffin --------------------------------------------------------------------------------------------
# Feet at the muzzle end, shoulders (widest) near the back, head at the back.
FEET, SHOULDER, HEAD = (1.1, 0.2), (-0.7, 0.36), (-1.3, 0.25)
outline = [(FEET[0], -FEET[1]), (FEET[0], FEET[1]), (SHOULDER[0], SHOULDER[1]), (HEAD[0], HEAD[1]), (HEAD[0], -HEAD[1]), (SHOULDER[0], -SHOULDER[1])]
prism("Coffin", outline, 0.0, 0.5, WOOD, bevel=0.035)
lid = [(x * 1.04 + (0.02 if x > 0 else -0.02), y * 1.1) for x, y in outline]
prism("Lid", lid, 0.5, 0.62, LID, bevel=0.03)
# A second, smaller step on the lid, like a carved panel.
panel = [(x * 0.86 - 0.02, y * 0.72) for x, y in outline]
prism("LidPanel", panel, 0.62, 0.67, LID, bevel=0.015)


def half_width(x):
    if x >= SHOULDER[0]:
        t = (x - SHOULDER[0]) / (FEET[0] - SHOULDER[0])
        return SHOULDER[1] + (FEET[1] - SHOULDER[1]) * t
    t = (x - HEAD[0]) / (SHOULDER[0] - HEAD[0])
    return HEAD[1] + (SHOULDER[1] - HEAD[1]) * t


# Iron straps round the coffin and over the lid, each held down with brass nails.
for sx in (0.62, -1.02):
    w = half_width(sx) * 2.2 + 0.05
    box("Strap", (0.09, w, 0.68), (sx, 0, 0.3), IRON, bevel=0.012)
    box("StrapTop", (0.09, half_width(sx) * 1.6, 0.05), (sx, 0, 0.66), IRON, bevel=0.012)
    for sy in (-1, 1):
        cyl("StrapNail", 0.035, 0.03, (sx, sy * w / 2, 0.42), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
# Brass nails round the lid's edge.
for (x, y) in outline:
    cyl("LidNail", 0.032, 0.03, (x * 0.94, y * 0.88, 0.635), BRASS, rot=(0, 0, 0), verts=12)
# The bone cross on the lid, glowing a little so it reads from above.
box("CrossLong", (0.62, 0.1, 0.05), (-0.42, 0, 0.7), BONE, bevel=0.015)
box("CrossBar", (0.1, 0.36, 0.05), (-0.58, 0, 0.7), BONE, bevel=0.015)

# The nail-gun front ------------------------------------------------------------------------------------
cyl("Barrel", 0.12, 0.95, (1.55, 0, 0.3), IRON, bevel=0.01)
cyl("BarrelRing", 0.16, 0.08, (1.2, 0, 0.3), BRASS)
cyl("BarrelRing2", 0.15, 0.06, (1.85, 0, 0.3), BRASS)
box("Nose", (0.32, 0.28, 0.4), (2.12, 0, 0.26), IRON, bevel=0.04, segments=3)
box("Tip", (0.2, 0.14, 0.14), (2.36, 0, 0.18), STEEL, bevel=0.02)
# A nail half out of the tip.
cyl("Nail", 0.024, 0.2, (2.54, 0, 0.18), STEEL, verts=10)
cone("NailPoint", 0.024, 0.07, (2.675, 0, 0.18), STEEL)
cyl("NailHead", 0.05, 0.02, (2.45, 0, 0.18), STEEL, verts=12)
# The strip of nails underneath, slanting back down from the nose, with their heads showing on top.
TILT = math.radians(10)
box("Magazine", (1.15, 0.13, 0.2), (1.45, 0, -0.02), IRON, bevel=0.025, rot=(0, -TILT, 0))
for k in range(9):
    x = 0.98 + k * 0.11
    z = -0.02 + 0.115 + (x - 1.45) * math.tan(TILT)
    cyl("StripNail", 0.03, 0.025, (x, 0, z), STEEL, rot=(0, -TILT, 0), verts=10)
box("Pusher", (0.12, 0.17, 0.26), (0.88, 0, -0.12), BRASS, bevel=0.02, rot=(0, -TILT, 0))

# The grip and trigger ----------------------------------------------------------------------------------
GRIP_TILT = math.radians(18)
box("Grip", (0.42, 0.28, 1.0), (-1.02, 0, -0.42), GRIP, bevel=0.1, rot=(0, GRIP_TILT, 0), segments=4)
box("Pommel", (0.48, 0.32, 0.1), (-1.18, 0, -0.9), IRON, bevel=0.03, rot=(0, GRIP_TILT, 0))
for sy in (-1, 1):
    cyl("GripRivet", 0.04, 0.03, (-1.0, sy * 0.15, -0.35), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
torus("TriggerGuard", 0.2, 0.03, (-0.52, 0, -0.06), IRON, keep=lambda v: v.y <= 0.02)  # (turned: local y is up; the lower half)
box("Trigger", (0.06, 0.06, 0.22), (-0.48, 0, -0.1), STEEL, bevel=0.02, rot=(0, math.radians(-15), 0))

studio()
shoot("nailer_side.png", (1.2, -9.5, 2.2))
shoot("nailer_top.png", (0.55, -3.2, 9.5))
save("nailer")
