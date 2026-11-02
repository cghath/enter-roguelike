# The Second Hand, built in Blender from code: a brass pistol built round an open pocket watch lying face up on its
# frame (the camera above sees the watch, its long second hand), a fluted barrel, the watch's crown as the hammer,
# a fob chain looping down to the grip, and a dark wooden grip with a brass butt.
# Run: blender -b --factory-startup -P art/blender/secondhand.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

BRASS = mottled("Brass", srgb(220, 170, 84), srgb(160, 112, 50), scale=10, rough=0.3)
BRASS_DARK = material("BrassDark", srgb(128, 90, 44), rough=0.4, metal=1.0)
IVORY = mottled("Ivory", srgb(242, 232, 208), srgb(218, 202, 170), scale=6, rough=0.4)
INK = material("Ink", srgb(26, 20, 18), rough=0.6)
BLUED = material("BluedSteel", srgb(40, 50, 90), rough=0.3, metal=1.0)
RED = material("SecondHand", srgb(220, 50, 40), rough=0.4)
WOOD = material("GripWood", srgb(70, 42, 30), rough=0.55, grain=True)
BORE = material("Bore", srgb(18, 12, 12), rough=0.9)

# The frame and barrel --------------------------------------------------------------------------------------
side_prism("Frame", [(-0.55, 0.05), (-0.55, 0.36), (0.45, 0.36), (0.55, 0.28), (0.55, 0.08), (-0.25, 0.05)], -0.13, 0.13, BRASS_DARK, bevel=0.03)
cyl("Barrel", 0.12, 1.3, (1.15, 0, 0.27), BRASS, verts=16)
for k in range(6):
    a = k * math.pi / 3
    box("Flute", (1.1, 0.03, 0.03), (1.2, math.cos(a) * 0.12, 0.27 + math.sin(a) * 0.12), BRASS_DARK, rot=(a, 0, 0))
cyl("Muzzle", 0.15, 0.12, (1.8, 0, 0.27), BRASS_DARK, verts=16)
cyl("Bore", 0.07, 0.05, (1.86, 0, 0.27), BORE, verts=12)

# The pocket watch, lying face up on top of the frame -------------------------------------------------------
W = (0.0, 0, 0.5)
cyl("Case", 0.48, 0.16, W, BRASS, rot=(0, 0, 0), verts=32, bevel=0.03)
cyl("Face", 0.42, 0.04, (W[0], 0, W[2] + 0.08), IVORY, rot=(0, 0, 0), verts=32)
torus("Bezel", 0.44, 0.035, (W[0], 0, W[2] + 0.09), BRASS, rot=(0, 0, 0))
for h in range(12):
    a = math.radians(h * 30)
    box("Mark", (0.02, 0.07 if h % 3 else 0.11, 0.02), (W[0] + math.sin(a) * 0.34, math.cos(a) * 0.34, W[2] + 0.11), INK, rot=(0, 0, -a))
box("HourHand", (0.04, 0.18, 0.02), (W[0] + 0.05, 0.07, W[2] + 0.12), BLUED, rot=(0, 0, math.radians(-35)))
box("MinuteHand", (0.03, 0.28, 0.02), (W[0] - 0.08, 0.11, W[2] + 0.125), BLUED, rot=(0, 0, math.radians(35)))
box("Second", (0.02, 0.4, 0.02), (W[0] + 0.15, -0.08, W[2] + 0.13), RED, rot=(0, 0, math.radians(-118)))
cyl("Pin", 0.03, 0.04, (W[0], 0, W[2] + 0.14), BRASS, rot=(0, 0, 0), verts=10)
# (Its crown at the back is the hammer, with the bow ring over it.)
cyl("Stem", 0.05, 0.16, (W[0] - 0.55, 0, W[2]), BRASS, verts=10)
cyl("Crown", 0.09, 0.1, (W[0] - 0.66, 0, W[2]), BRASS_DARK, verts=14)
torus("Bow", 0.1, 0.025, (W[0] - 0.63, 0, W[2] + 0.1), BRASS, rot=(math.pi / 2, 0, 0))

# The grip, trigger and fob chain ---------------------------------------------------------------------------------
side_prism("Grip", [(-0.25, 0.08), (-0.55, 0.08), (-0.82, -0.6), (-0.56, -0.68), (-0.4, -0.25)], -0.11, 0.11, WOOD, bevel=0.05, segments=3)
side_prism("Butt", [(-0.84, -0.58), (-0.54, -0.66), (-0.52, -0.74), (-0.86, -0.66)], -0.12, 0.12, BRASS, bevel=0.02)
torus("TriggerGuard", 0.14, 0.025, (-0.1, 0, 0.02), BRASS_DARK, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.05, 0.05, 0.16), (-0.08, 0, 0.0), BRASS, bevel=0.015, rot=(0, math.radians(-18), 0))
chain = [(-0.66 + 0.02 * k, 0.15 + 0.03 * math.sin(k), 0.5 - 0.09 * k - 0.004 * k * k) for k in range(10)]
for k, p in enumerate(chain):
    torus("Link", 0.04, 0.012, p, BRASS, rot=(math.pi / 2 * (k % 2), 0, 0))

studio(target=(0.5, 0, 0.2))
shoot("secondhand_side.png", (0.5, -7.4, 1.4), target=(0.5, 0, 0.0))
shoot("secondhand_top.png", (0.5, -2.4, 7.6), target=(0.5, 0, 0.1))
save("secondhand")
