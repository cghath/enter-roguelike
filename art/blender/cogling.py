# The Cogling, built in Blender from code: a brass pocket watch lying face up (the camera above sees its face)
# inside a ring of gear teeth, two glowing eyes on its front rim, its winding crown for a nose, scurrying on four
# thin brass legs (the front pair are its "arms" to the rig, so they swing opposite the back pair).
# Pieces (export_pieces.py): Body, and LeftLeg/RightLeg/LeftArm/RightArm with their joints. Feet at z 0, facing -Y.
# Run: blender -b --factory-startup -P art/blender/cogling.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

BRASS = mottled("Brass", srgb(214, 164, 80), srgb(150, 104, 46), scale=6, rough=0.35)
BRASS_DARK = material("BrassDark", srgb(128, 90, 44), rough=0.4, metal=1.0)
IVORY = mottled("Ivory", srgb(240, 230, 204), srgb(214, 198, 166), scale=4, rough=0.4)
INK = material("Ink", srgb(26, 20, 18), rough=0.6)
BLUED = material("BluedSteel", srgb(36, 44, 78), rough=0.3, metal=1.0)
EYES = material("Eyes", srgb(255, 200, 90), rough=0.3, glow=4.0)

Z = 1.5  # the watch's middle

# Body: the watch case, a ring of teeth round it, the face on top, eyes and crown at the front ---------------------
cyl("Case", 1.0, 0.6, (0, 0, Z), BRASS, rot=(0, 0, 0), verts=32, bevel=0.06)
gear_shape("Teeth", 1.32, 0.32, 14, BRASS_DARK, loc=(0, 0, Z))
cyl("Back", 0.9, 0.2, (0, 0, Z - 0.38), BRASS_DARK, rot=(0, 0, 0), verts=24)
cyl("Face", 0.84, 0.06, (0, 0, Z + 0.31), IVORY, rot=(0, 0, 0), verts=32)
torus("Bezel", 0.88, 0.07, (0, 0, Z + 0.33), BRASS, rot=(0, 0, 0))
for h in range(12):
    a = math.radians(h * 30)
    big = h % 3 == 0
    box("Mark", (0.05, 0.16 if big else 0.09, 0.03), (-math.sin(a) * 0.68, -math.cos(a) * 0.68, Z + 0.35), INK, rot=(0, 0, -a))
box("Hour", (0.08, 0.42, 0.03), (0.1, -0.15, Z + 0.37), BLUED, rot=(0, 0, math.radians(-35)))
box("Minute", (0.06, 0.6, 0.03), (-0.12, -0.26, Z + 0.38), BLUED, rot=(0, 0, math.radians(25)))
cyl("Pin", 0.07, 0.06, (0, 0, Z + 0.4), BRASS, rot=(0, 0, 0), verts=10)
# (The crown and its bow, sticking out the front like a nose; the eyes either side of it, glowing.)
cyl("Stem", 0.12, 0.35, (0, -1.15, Z + 0.05), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
cyl("Crown", 0.2, 0.2, (0, -1.38, Z + 0.05), BRASS_DARK, rot=(math.pi / 2, 0, 0), verts=14)
torus("Bow", 0.18, 0.04, (0, -1.25, Z + 0.32), BRASS, rot=(math.pi / 2, 0, 0))
for sx in (-1, 1):
    ball("Eye", (0.32, 0.18, 0.28), (sx * 0.42, -1.02, Z + 0.1), EYES)
    ball("Lid", (0.36, 0.14, 0.1), (sx * 0.42, -1.0, Z + 0.27), BRASS_DARK)
# A little spring sticking up at the back, like a tail.
coil = [(math.cos(a) * 0.12, 0.85 + math.sin(a) * 0.12 + a * 0.012, Z + 0.2 + a * 0.05) for a in [k * 0.5 for k in range(26)]]
tube("Tail", coil, 0.03, BRASS, smooth=3, round_=1)
tag("Body")


# Legs: a thin bent brass rod from the underside out to a little ball foot ----------------------------------------
def leg(name, sx, sy, role):
    hip = (sx * 0.45, sy * 0.4, Z - 0.35)
    knee = (sx * 0.95, sy * 0.65, Z - 0.1)
    foot = (sx * 1.05, sy * 0.7, 0.12)
    tube(name, [hip, knee, foot], 0.07, BRASS_DARK)
    ball(name + "Knee", (0.17, 0.17, 0.17), knee, BRASS)
    ball(name + "Foot", (0.24, 0.3, 0.16), foot, BRASS)
    tag(name, joint=hip, role=role)


leg("LeftLeg", -1, 1, "leftLeg")
leg("RightLeg", 1, 1, "rightLeg")
leg("LeftArm", -1, -1, "leftArm")
leg("RightArm", 1, -1, "rightArm")

showcase("cogling", (0, 0, 1.2), 4)
save("cogling")
