# The Cuckoo, built in Blender from code: a carved wooden cuckoo-clock house walking on two orange bird legs. Its
# steep roof (what the camera above sees) is shingled, with a carved bird on the ridge; a clock face on the front
# gable; the cuckoo itself leans out of the little door above it, beak open; pine-cone weights hang on chains
# underneath; carved wings on its sides flap as it calls.
# Pieces (export_pieces.py): Body, Head (the bird in its door), LeftLeg/RightLeg, LeftArm/RightArm (the wings).
# Feet at z 0, facing -Y.
# Run: blender -b --factory-startup -P art/blender/cuckoo.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

WOOD = material("Wood", srgb(122, 76, 46), rough=0.55, grain=True)
WOOD_DARK = material("WoodDark", srgb(70, 42, 28), rough=0.55, grain=True)
SHINGLE = mottled("Shingle", srgb(96, 56, 34), srgb(60, 34, 22), scale=9, rough=0.7)
LEAF = mottled("Leaf", srgb(90, 120, 60), srgb(50, 76, 36), scale=8, rough=0.6)
IVORY = mottled("Ivory", srgb(240, 230, 204), srgb(214, 198, 166), scale=4, rough=0.4)
INK = material("Ink", srgb(26, 20, 18), rough=0.6)
BRASS = material("Brass", srgb(208, 160, 80), rough=0.35, metal=1.0)
ORANGE = material("Beak", srgb(240, 150, 50), rough=0.45)
FEATHER = mottled("Feather", srgb(150, 110, 70), srgb(100, 70, 44), scale=10, rough=0.6)
CREAM = material("Cream", srgb(236, 214, 170), rough=0.5)
DARK = material("Dark", srgb(20, 14, 12), rough=0.9)
EYE = material("Eye", srgb(255, 230, 140), rough=0.3, glow=3.0)

BOT, TOP = 1.4, 3.2  # the house's walls run from BOT to TOP

# Body: the house, its roof, the gable with the clock, the doorway, carved trim, the weights underneath ------------
box("House", (2.4, 1.8, TOP - BOT), (0, 0, (BOT + TOP) / 2), WOOD, bevel=0.05)
box("Floor", (2.7, 2.1, 0.2), (0, 0, BOT - 0.05), WOOD_DARK, bevel=0.04)
# (The roof: two steep shingled slopes meeting in a ridge along the house, overhanging all round.)
for sx in (-1, 1):
    box("Roof", (1.75, 2.5, 0.16), (sx * 0.72, 0, TOP + 0.62), SHINGLE, rot=(0, sx * math.radians(42), 0), bevel=0.03)
    # (Rows of shingle edges down the slope.)
    for k in range(4):
        t = 0.2 + k * 0.2
        box("Shingles", (0.05, 2.5, 0.05), (sx * (0.07 + t * 1.3), 0, TOP + 1.28 - t * 1.17), WOOD_DARK)
box("Ridge", (0.2, 2.6, 0.2), (0, 0, TOP + 1.22), WOOD_DARK, bevel=0.04)
# The front gable (a triangle filling under the roof) with the clock face and the door above it.
side_prism("Gable", [(-1.2, TOP), (1.2, TOP), (0, TOP + 1.1)], -0.95, -0.85, WOOD)
cyl("Dial", 0.5, 0.06, (0, -0.93, 2.45), IVORY, rot=(math.pi / 2, 0, 0), verts=28)
torus("DialRim", 0.52, 0.05, (0, -0.95, 2.45), BRASS, rot=(math.pi / 2, 0, 0))
for h in range(12):
    a = math.radians(h * 30)
    box("Mark", (0.04, 0.02, 0.1), (math.sin(a) * 0.4, -0.97, 2.45 + math.cos(a) * 0.4), INK, rot=(0, -a, 0))
box("DialHand", (0.05, 0.02, 0.32), (0.08, -0.98, 2.55), INK, rot=(0, math.radians(-30), 0))
box("DialHand", (0.04, 0.02, 0.42), (-0.06, -0.98, 2.63), INK, rot=(0, math.radians(15), 0))
box("Doorway", (0.62, 0.1, 0.7), (0, -0.9, TOP + 0.35), DARK)
for sx in (-1, 1):
    box("Door", (0.32, 0.06, 0.7), (sx * 0.55, -1.05, TOP + 0.35), WOOD_DARK, rot=(0, 0, sx * math.radians(-60)))
# Carved leaves along the eaves and a carved bird on the ridge.
for sx in (-1, 1):
    for k in range(4):
        ball("CarvedLeaf", (0.42, 0.16, 0.22), (sx * (0.4 + k * 0.3), -1.25, TOP + 0.85 - k * 0.27), LEAF, rot=(0, sx * math.radians(30), 0))
ball("RidgeBird", (0.25, 0.55, 0.3), (0, 0.2, TOP + 1.42), WOOD_DARK)
ball("RidgeBirdHead", (0.2, 0.2, 0.2), (0, -0.2, TOP + 1.55), WOOD_DARK)
# Pine-cone weights on chains, under the floor.
for sx in (-0.6, 0.6):
    cyl("Chain", 0.025, 0.55, (sx, 0.3, BOT - 0.4), BRASS, rot=(0, 0, 0), verts=6)
    ball("Cone", (0.26, 0.26, 0.5), (sx, 0.3, BOT - 0.82), WOOD_DARK)
tag("Body")

# Head: the cuckoo leaning out of its doorway, beak open, eyes bright -------------------------------------------
door = (0, -0.9, TOP + 0.4)
ball("BirdBody", (0.48, 0.7, 0.48), (0, -1.2, TOP + 0.38), FEATHER)
ball("Breast", (0.34, 0.3, 0.36), (0, -1.48, TOP + 0.32), CREAM)
ball("BirdHead", (0.42, 0.42, 0.42), (0, -1.6, TOP + 0.64), FEATHER)
cone("BeakTop", 0.1, 0.38, (0, -1.92, TOP + 0.68), ORANGE, rot=(math.radians(-80), 0, 0), verts=8)
cone("BeakLow", 0.08, 0.3, (0, -1.88, TOP + 0.56), ORANGE, rot=(math.radians(-110), 0, 0), verts=8)
for sx in (-1, 1):
    ball("BirdEye", (0.1, 0.1, 0.1), (sx * 0.14, -1.74, TOP + 0.74), EYE)
box("Crest", (0.06, 0.24, 0.16), (0, -1.5, TOP + 0.88), FEATHER, rot=(math.radians(20), 0, 0))
tag("Head", joint=door, role="head")


# Legs: orange bird legs, three toes forward -------------------------------------------------------------------
def leg(name, sx, role):
    hip = (sx * 0.55, 0.1, BOT)
    tube(name, [hip, (sx * 0.6, 0.0, BOT * 0.5), (sx * 0.58, -0.08, 0.1)], 0.08, ORANGE)
    for a in (-0.5, 0, 0.5):
        cone(name + "Toe", 0.05, 0.4, (sx * 0.58 + math.sin(a) * 0.18, -0.25 - math.cos(a) * 0.1, 0.06), ORANGE, rot=(math.radians(90), 0, a), verts=6)
    ball(name + "Ankle", (0.16, 0.16, 0.16), (sx * 0.58, -0.08, 0.14), ORANGE)
    tag(name, joint=hip, role=role)


leg("LeftLeg", -1, "leftLeg")
leg("RightLeg", 1, "rightLeg")


# Wings: carved wooden wings on the house's sides, pointing back ------------------------------------------------
def wing(name, sx, role):
    root = (sx * 1.22, 0.1, 2.75)
    for k in range(4):
        ball(name + "Feather", (0.16, 0.9 - k * 0.12, 0.3), (sx * (1.26 + k * 0.04), 0.4 + k * 0.12, 2.75 - k * 0.2), WOOD_DARK if k % 2 else WOOD, rot=(math.radians(-25), 0, 0))
    tag(name, joint=root, role=role)


wing("LeftArm", -1, "leftArm")
wing("RightArm", 1, "rightArm")

showcase("cuckoo", (0, 0, 2.3), 5.6)
save("cuckoo")
