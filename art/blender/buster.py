# The Bone Buster, built in Blender from code: a double-barrel shotgun whose barrels are two thigh bones lashed
# together (from above, the camera sees two bones side by side), a skull on the breech looking up the barrels with
# glowing eyes, a grip of stacked vertebrae, and two spare red shells riding on its side.
# Run: blender -b --factory-startup -P art/blender/buster.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

BONE = mottled("Bone", srgb(236, 226, 198), srgb(190, 172, 138), scale=8, rough=0.55)
OLD = mottled("OldBone", srgb(206, 190, 156), srgb(150, 130, 98), scale=10, rough=0.6)
LEATHER = mottled("Leather", srgb(92, 58, 40), srgb(58, 36, 26), scale=14, rough=0.7)
IRON = material("Iron", srgb(46, 44, 52), rough=0.45, metal=0.9)
BORE = material("Bore", srgb(18, 12, 12), rough=0.9)
SHELL = material("Shell", srgb(200, 55, 50), rough=0.4)
BRASS = material("Brass", srgb(200, 150, 74), rough=0.35, metal=1.0)
EYES = material("Eyes", srgb(255, 90, 60), rough=0.3, glow=3.0)

# The barrels: two thigh bones, a little bowed, thinner in the middle, knobbly at both ends ---------------------
for side in (-1, 1):
    y = side * 0.14
    # (Flaring out at both ends like a real bone, bowed outward in the middle.)
    tube("Femur", [(0.25, y, 0.4), (0.45, y, 0.39), (0.8, y * 1.15, 0.36), (1.25, y * 1.18, 0.35), (1.65, y * 1.12, 0.37), (1.98, y, 0.4)],
        0.1, BONE, radii=[1.25, 0.95, 0.78, 0.74, 0.85, 1.25])
    # The muzzle end: two knuckles round a dark bore.
    ball("Knuckle", (0.2, 0.17, 0.2), (2.0, y + side * 0.05, 0.45), BONE)
    ball("Knuckle", (0.2, 0.17, 0.2), (2.0, y - side * 0.03, 0.33), BONE)
    cyl("Bore", 0.065, 0.06, (2.09, y, 0.4), BORE, verts=16)
    # The breech end: the bone's ball-shaped head, half sunk in the frame.
    ball("Head", (0.24, 0.22, 0.22), (0.24, y, 0.42), OLD)
# Lashings round both bones, and an iron band near the muzzle.
# (A cylinder turned to lie along the gun: its own x is now height, so that's what's squashed.)
for x in (0.75, 1.35):
    cyl("Wrap", 0.28, 0.16, (x, 0, 0.38), LEATHER, verts=20, bevel=0.02).scale = (0.55, 1, 1)
cyl("Band", 0.27, 0.06, (1.82, 0, 0.4), IRON, verts=20).scale = (0.6, 1, 1)

# The frame and the skull on it --------------------------------------------------------------------------------
side_prism("Frame", [(-0.45, 0.16), (-0.45, 0.48), (-0.3, 0.6), (0.32, 0.6), (0.32, 0.18), (0.1, 0.12)], -0.2, 0.2, IRON, bevel=0.04)
# The skull lies on its back on the breech, chin toward the barrels: the camera above looks it in the face.
sk = (-0.06, 0, 0.66)
ball("Cranium", (0.56, 0.5, 0.36), sk, BONE)
ball("Cheeks", (0.26, 0.4, 0.22), (sk[0] + 0.17, 0, sk[2] + 0.04), BONE)
ball("Jaw", (0.2, 0.3, 0.2), (sk[0] + 0.28, 0, sk[2] - 0.02), OLD)
for sy in (-1, 1):
    ball("Socket", (0.15, 0.14, 0.08), (sk[0] + 0.02, sy * 0.11, sk[2] + 0.165), BORE)
    ball("Eye", (0.07, 0.07, 0.05), (sk[0] + 0.03, sy * 0.11, sk[2] + 0.185), EYES)
cone("Nose", 0.055, 0.04, (sk[0] + 0.15, 0, sk[2] + 0.165), BORE, rot=(0, 0, math.pi / 2), verts=3)
box("Teeth", (0.07, 0.24, 0.05), (sk[0] + 0.25, 0, sk[2] + 0.1), BONE, bevel=0.012)
for k in range(5):
    box("Gap", (0.075, 0.006, 0.055), (sk[0] + 0.25, -0.1 + k * 0.05, sk[2] + 0.1), BORE)
# Two spare shells on each side of the frame, in leather loops.
for sy in (-1, 1):
    for k, x in enumerate((-0.2, 0.08)):
        cyl("Spare", 0.06, 0.26, (x, sy * 0.24, 0.36), SHELL, rot=(0, 0, 0), verts=14)
        cyl("SpareCap", 0.065, 0.06, (x, sy * 0.24, 0.21), BRASS, rot=(0, 0, 0), verts=14)
    box("Loop", (0.5, 0.04, 0.08), (-0.06, sy * 0.25, 0.4), LEATHER, bevel=0.01)

# The grip: vertebrae stacked down and back, ending in a knob -------------------------------------------------
spine = [(-0.32 - 0.1 * k, 0, 0.1 - 0.17 * k) for k in range(6)]
for k, (x, y, z) in enumerate(spine):
    r = 0.15 - 0.008 * k
    cyl("Vertebra", r, 0.12, (x, y, z), OLD if k % 2 else BONE, rot=(0, math.radians(25), 0), verts=16, bevel=0.03)
    box("Spur", (0.16, 0.05, 0.06), (x - 0.15, 0, z + 0.03), OLD, bevel=0.015, rot=(0, math.radians(25), 0))
tube("Cord", [(-0.3, 0, 0.12), (-0.55, 0, -0.35), (-0.84, 0, -0.78)], 0.07, LEATHER)
ball("Knob", (0.26, 0.24, 0.22), (-0.86, 0, -0.84), BONE)
torus("TriggerGuard", 0.17, 0.03, (-0.06, 0, 0.02), IRON, keep=lambda v: v.y <= 0.02)
cone("Trigger", 0.04, 0.2, (-0.04, 0, 0.02), BONE, rot=(math.radians(180) + math.radians(-20), 0, 0), verts=10)

studio(target=(0.6, 0, 0.2))
shoot("buster_side.png", (0.7, -8.6, 1.6), target=(0.6, 0, 0.0))
shoot("buster_top.png", (0.6, -2.8, 8.8), target=(0.6, 0, 0.1))
save("buster")
