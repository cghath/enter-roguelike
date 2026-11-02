# The Windup Soldier, built in Blender from code: a painted wooden toy soldier: red coat with white cross belts and
# gold buttons, gold epaulettes, blue trousers, black boots, a round face with rosy cheeks and a painted moustache
# under a tall black shako with a gold plate and a red plume (what the camera above sees most of), a musket, and a
# big brass wind-up key in its back that turns as it marches.
# Pieces (export_pieces.py): Body, Head, LeftArm/RightArm (the right holds the musket), LeftLeg/RightLeg, and Key
# (role "key": it turns about its own shaft). Feet at z 0, facing -Y.
# Run: blender -b --factory-startup -P art/blender/soldier.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

RED = mottled("Coat", srgb(196, 44, 40), srgb(150, 30, 30), scale=12, rough=0.45)
WHITE = material("Belts", srgb(236, 232, 220), rough=0.5)
BLUE = mottled("Trousers", srgb(40, 56, 120), srgb(28, 38, 86), scale=12, rough=0.5)
BLACK = material("Boots", srgb(20, 18, 22), rough=0.25)
GOLD = material("Gold", srgb(226, 180, 70), rough=0.3, metal=1.0)
SKIN = mottled("Skin", srgb(246, 214, 184), srgb(232, 192, 160), scale=6, rough=0.5)
ROSY = material("Cheek", srgb(236, 120, 110), rough=0.5)
INK = material("Ink", srgb(26, 20, 18), rough=0.6)
PLUME = material("Plume", srgb(220, 40, 40), rough=0.7)
WOOD = material("Wood", srgb(110, 70, 44), rough=0.55, grain=True)
IRON = material("Iron", srgb(50, 48, 56), rough=0.4, metal=0.9)
BRASS = mottled("Brass", srgb(214, 164, 80), srgb(150, 104, 46), scale=6, rough=0.35)

HIP, SHOULDER, NECK = 2.0, 3.75, 4.0

# Body: the coat, belts, buttons, epaulettes, and the tails of the coat ---------------------------------------
box("Coat", (1.7, 1.1, 1.9), (0, 0, 2.95), RED, bevel=0.18, segments=3)
box("Skirt", (1.8, 1.2, 0.5), (0, 0.02, 2.15), RED, bevel=0.1)
box("Waist", (1.75, 1.15, 0.2), (0, 0, 2.45), WHITE, bevel=0.05)
for sx in (-1, 1):
    box("CrossBelt", (0.2, 0.05, 2.3), (0, -0.56, 3.05), WHITE, rot=(0, sx * math.radians(32), 0))
for k in range(4):
    ball("Button", (0.12, 0.08, 0.12), (0.3, -0.57, 2.65 + k * 0.28), GOLD)
    ball("Button", (0.12, 0.08, 0.12), (-0.3, -0.57, 2.65 + k * 0.28), GOLD)
cyl("Buckle", 0.14, 0.06, (0, -0.6, 3.1), GOLD, rot=(math.pi / 2, 0, 0), verts=12)
for sx in (-1, 1):
    cyl("Epaulette", 0.34, 0.14, (sx * 0.88, 0, SHOULDER + 0.12), GOLD, rot=(0, 0, 0), verts=16)
    for k in range(6):
        a = k * math.pi / 5
        cyl("Fringe", 0.03, 0.22, (sx * 0.88 + math.cos(a) * 0.3 * sx, math.sin(a) * 0.3 - 0.15, SHOULDER - 0.02), GOLD, rot=(0, 0, 0), verts=6)
box("Collar", (0.9, 0.8, 0.2), (0, 0, NECK - 0.08), RED, bevel=0.06)
tag("Body")

# Head: a round painted face, rosy cheeks, moustache, and the tall shako with its plate and plume -------------------
ball("Face", (1.0, 0.95, 1.0), (0, 0, NECK + 0.45), SKIN)
for sx in (-1, 1):
    ball("Cheek", (0.22, 0.08, 0.18), (sx * 0.3, -0.43, NECK + 0.35), ROSY)
    ball("Eye", (0.11, 0.06, 0.13), (sx * 0.18, -0.46, NECK + 0.55), INK)
    ball("Moustache", (0.36, 0.1, 0.12), (sx * 0.15, -0.48, NECK + 0.3), INK, rot=(0, sx * math.radians(-15), 0))
ball("Nose", (0.14, 0.12, 0.14), (0, -0.5, NECK + 0.44), ROSY)
cyl("Shako", 0.5, 1.15, (0, 0, NECK + 1.4), BLACK, rot=(0, 0, 0), verts=24)
cyl("ShakoTop", 0.56, 0.12, (0, 0, NECK + 2.0), BLACK, rot=(0, 0, 0), verts=24)
cyl("Brim", 0.42, 0.06, (0, -0.32, NECK + 0.86), BLACK, rot=(math.radians(10), 0, 0), verts=20).scale = (1, 0.7, 1)
cyl("Band", 0.52, 0.12, (0, 0, NECK + 0.92), GOLD, rot=(0, 0, 0), verts=24)
cyl("Plate", 0.26, 0.04, (0, -0.5, NECK + 1.35), GOLD, rot=(math.pi / 2, 0, 0), verts=6)
ball("Plume", (0.36, 0.36, 0.75), (0, 0, NECK + 2.4), PLUME)
cyl("Chinstrap", 0.52, 0.04, (0, 0, NECK + 0.4), GOLD, rot=(math.radians(90), 0, math.radians(90)), verts=24).scale = (1, 1, 1)
tag("Head", joint=(0, 0, NECK), role="head")


# Arms: red sleeves, white gloves; the right one holds the musket upright, ready ----------------------------------
def arm(name, sx, role):
    shoulder = (sx * 0.95, 0, SHOULDER)
    box(name + "Sleeve", (0.42, 0.42, 1.3), (sx * 1.0, 0, SHOULDER - 0.6), RED, bevel=0.14)
    box(name + "Cuff", (0.46, 0.46, 0.14), (sx * 1.0, 0, SHOULDER - 1.25), WHITE, bevel=0.04)
    ball(name + "Glove", (0.4, 0.4, 0.42), (sx * 1.0, -0.05, SHOULDER - 1.5), WHITE)
    if sx > 0:
        # The musket: held in front of the right hand, barrel pointing forward and up a little.
        box("Stock", (0.18, 0.9, 0.28), (1.0, -0.2, SHOULDER - 1.45), WOOD, bevel=0.04)
        cyl("Barrel", 0.07, 1.9, (1.0, -1.35, SHOULDER - 1.3), IRON, rot=(math.radians(90 - 6), 0, 0), verts=10)
        cone("Bayonet", 0.05, 0.5, (1.0, -2.5, SHOULDER - 1.18), IRON, rot=(math.radians(90 - 6), 0, 0), verts=6)
        box("Lock", (0.12, 0.2, 0.12), (1.05, -0.62, SHOULDER - 1.38), BRASS)
    tag(name, joint=shoulder, role=role)


arm("LeftArm", -1, "leftArm")
arm("RightArm", 1, "rightArm")


# Legs: blue trousers with a red stripe, shiny black boots --------------------------------------------------------
def leg(name, sx, role):
    hip = (sx * 0.42, 0, HIP)
    box(name + "Trouser", (0.55, 0.6, 1.4), (sx * 0.42, 0, HIP - 0.7), BLUE, bevel=0.12)
    box(name + "Stripe", (0.05, 0.62, 1.2), (sx * 0.7, 0, HIP - 0.7), RED)
    box(name + "Boot", (0.6, 0.85, 0.6), (sx * 0.42, -0.12, 0.3), BLACK, bevel=0.15)
    tag(name, joint=hip, role=role)


leg("LeftLeg", -1, "leftLeg")
leg("RightLeg", 1, "rightLeg")

# Key: a big brass wind-up key in its back, turning about its shaft (pointing straight back) -----------------------
cyl("KeyShaft", 0.1, 0.7, (0, 0.85, 3.0), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
cyl("KeyCollar", 0.16, 0.12, (0, 0.62, 3.0), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
for sx in (-1, 1):
    # (The bow lies flat along the shaft, like a real key's, so the camera above sees its two lobes.)
    cyl("KeyLobe", 0.42, 0.14, (sx * 0.42, 1.3, 3.0), BRASS, rot=(0, 0, 0), verts=24)
    torus("KeyRim", 0.42, 0.05, (sx * 0.42, 1.3, 3.0), BRASS, rot=(0, 0, 0))
box("KeyNeck", (0.6, 0.4, 0.16), (0, 1.1, 3.0), BRASS, bevel=0.04)
tag("Key", joint=(0, 0.6, 3.0), role="key")

showcase("soldier", (0, 0, 3.2), 7.2)
save("soldier")
