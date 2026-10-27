# The Heartbeat Revolver, built in Blender from code: a dark iron revolver whose cylinder is a heart, lying so the
# top-down camera sees its shape, with arteries running back into the frame, veins on its skin, a barrel banded
# like an artery, a bone grip with a blood-red gem, and a fang for a front sight. The game makes the heart beat (see
# the HEART point below: export_gun.py prints where it is on the mesh).
# Run: blender -b --factory-startup -P art/blender/rad.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403
from mathutils import Vector  # noqa: E402

IRON = material("Iron", srgb(40, 38, 48), rough=0.4, metal=0.9)
DARK = material("DarkIron", srgb(26, 24, 32), rough=0.5, metal=0.8)
BRASS = material("Brass", srgb(196, 146, 72), rough=0.35, metal=1.0)
BONE = mottled("Bone", srgb(236, 226, 200), srgb(196, 180, 148), scale=9, rough=0.5)
FLESH = mottled("Heart", srgb(196, 28, 50), srgb(112, 8, 28), scale=5, rough=0.45, glow=0.08)
ARTERY = material("Artery", srgb(176, 28, 48), rough=0.3)
VEIN = material("Vein", srgb(96, 52, 130), rough=0.35)
GEM = material("Gem", srgb(255, 40, 80), rough=0.1, glow=1.5)

HEART = (0.05, 0, 0.4)  # (the heart's middle: the game's beating glow sits here)

# The frame, seen from the side --------------------------------------------------------------------------
# Open round the heart, like a revolver's round its cylinder: the back of the frame, a bar under the heart, and the
# lug in front that holds the barrel. Nothing over the top, so the camera above sees the whole heart.
side_prism("FrameBack", [(-1.0, 0.12), (-1.0, 0.48), (-0.9, 0.6), (-0.4, 0.6), (-0.36, 0.12)], -0.12, 0.12, IRON, bevel=0.035)
box("FrameBar", (1.05, 0.2, 0.1), (0.08, 0, 0.12), IRON, bevel=0.03)
side_prism("FrameLug", [(0.5, 0.12), (0.5, 0.56), (0.62, 0.62), (0.86, 0.62), (0.86, 0.12)], -0.11, 0.11, IRON, bevel=0.035)
box("Pin", (0.95, 0.06, 0.06), (0.07, 0, 0.17), BRASS, bevel=0.015)
# The hammer, cocked back, and its spur.
side_prism("Hammer", [(-0.9, 0.56), (-0.98, 0.78), (-1.12, 0.84), (-1.1, 0.76), (-1.0, 0.7), (-0.94, 0.52)], -0.05, 0.05, DARK, bevel=0.015)

# The heart, for a cylinder --------------------------------------------------------------------------------
hx, hy, hz = HEART
# (Metaballs show smaller than their radius: these come out about 0.9 across, 0.85 long and 0.5 high.)
heart = blob("Heart", [
    ((hx - 0.17, -0.2, hz + 0.02), 0.5),                    # left lobe
    ((hx - 0.17, 0.2, hz + 0.02), 0.5),                     # right lobe
    ((hx + 0.08, 0, hz - 0.03), 0.55, (1.0, 0.85, 0.62)),   # the body
    ((hx + 0.34, 0, hz - 0.06), 0.3),                       # the point, toward the barrel
], FLESH)
# Arteries out of the top, arching back into the frame, and one feeding the barrel.
tube("Aorta", [(hx - 0.08, 0.08, hz + 0.2), (hx - 0.1, 0.1, hz + 0.42), (hx - 0.4, 0.06, hz + 0.46), (-0.7, 0, 0.56)], 0.08, ARTERY, taper=0.7)
tube("Pulmonary", [(hx - 0.14, -0.14, hz + 0.18), (hx - 0.26, -0.16, hz + 0.36), (-0.62, -0.06, 0.52)], 0.065, VEIN, taper=0.7)
tube("Feed", [(hx + 0.36, 0, hz + 0.02), (0.48, 0, hz + 0.02), (0.6, 0, 0.42)], 0.055, ARTERY, taper=0.8)
# Veins over its skin (on top, where the camera sees them), each point dropped onto the heart from above.
def on_heart(points, r):
    out = []
    for x, y in points:
        hit, loc, _, _ = heart.ray_cast(Vector((hx + x, y, hz + 2)), Vector((0, 0, -1)))
        out.append((hx + x, y, (loc.z if hit else hz) + r * 0.4))
    return out


tube("VeinA", on_heart([(-0.36, -0.24), (-0.18, -0.2), (0.0, -0.15), (0.16, -0.12), (0.32, -0.05)], 0.026), 0.026, VEIN)
tube("VeinB", on_heart([(-0.34, 0.28), (-0.15, 0.22), (0.05, 0.16), (0.2, 0.1)], 0.024), 0.024, VEIN)
tube("VeinC", on_heart([(-0.12, -0.36), (0.0, -0.3), (0.1, -0.24), (0.2, -0.16)], 0.02), 0.02, ARTERY)
tube("VeinD", on_heart([(-0.05, 0.36), (0.08, 0.27), (0.16, 0.2)], 0.02), 0.02, ARTERY)

# The barrel, banded like an artery ------------------------------------------------------------------------
cyl("Barrel", 0.11, 1.0, (1.34, 0, 0.42), IRON, bevel=0.01)
box("Rib", (1.0, 0.06, 0.06), (1.34, 0, 0.54), DARK, bevel=0.015)
for k, x in enumerate((1.0, 1.3, 1.6)):
    cyl("Band", 0.135, 0.05, (x, 0, 0.42), ARTERY if k != 1 else BRASS)
cone("Crown", 0.15, 0.12, (1.88, 0, 0.42), BRASS, r2=0.12, verts=24)
cone("Fang", 0.04, 0.16, (1.74, 0, 0.6), BONE, rot=(0, 0, 0), verts=12)
cyl("Ejector", 0.04, 0.7, (1.2, 0, 0.27), DARK)
cyl("EjectorTip", 0.055, 0.06, (1.55, 0, 0.27), BRASS)

# The bone grip, the gem and the trigger --------------------------------------------------------------------
side_prism("Grip", [(-0.5, 0.12), (-0.98, 0.12), (-1.2, -0.42), (-1.22, -0.72), (-0.9, -0.76), (-0.78, -0.42), (-0.62, -0.12)], -0.15, 0.15, BONE, bevel=0.06, segments=3)
side_prism("ButtCap", [(-1.24, -0.7), (-0.88, -0.74), (-0.87, -0.84), (-1.25, -0.8)], -0.16, 0.16, DARK, bevel=0.02)
for sy in (-1, 1):
    ball("Gem", (0.16, 0.08, 0.2), (-0.96, sy * 0.15, -0.38), GEM)
    torus("GemRim", 0.09, 0.018, (-0.96, sy * 0.155, -0.38), BRASS)
torus("TriggerGuard", 0.18, 0.03, (-0.38, 0, 0.02), IRON, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.06, 0.06, 0.2), (-0.36, 0, 0.0), BRASS, bevel=0.02, rot=(0, math.radians(-18), 0))

studio(target=(0.4, 0, 0.2))
shoot("rad_side.png", (0.5, -8.5, 1.6), target=(0.45, 0, 0.0))
shoot("rad_top.png", (0.45, -2.8, 8.8), target=(0.45, 0, 0.1))
save("rad")
