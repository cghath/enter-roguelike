# The Grand Automaton, the Clockwork Belfry's boss, built in Blender from code: a towering brass figure whose head is
# a great clock face tipped back toward the sky (the camera above looks it in the face), its hands turning; a barrel
# chest of riveted plates with a furnace glowing in its belly; gears for shoulder plates, turning; two smokestacks
# on its back; long piston arms ending in bell-hammer fists; thick piston legs on broad feet.
# Pieces (export_pieces.py): Body (with the dial), LeftArm/RightArm, LeftLeg/RightLeg, GearL/GearR (role "orbit":
# they turn flat on its shoulders), HourHand/MinuteHand (role "orbit", turning about the dial's own axis). Feet at
# z 0, facing -Y, about 13 studs tall.
# Run: blender -b --factory-startup -P art/blender/automaton.py -- <out dir>
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

BRASS = mottled("Brass", srgb(214, 164, 80), srgb(150, 104, 46), scale=3, rough=0.35)
BRASS_DARK = mottled("BrassDark", srgb(128, 90, 44), srgb(90, 62, 30), scale=4, rough=0.4)
COPPER = mottled("Copper", srgb(190, 106, 64), srgb(130, 70, 40), scale=4, rough=0.35)
IRON = material("Iron", srgb(44, 42, 50), rough=0.45, metal=0.9)
IVORY = mottled("Ivory", srgb(240, 230, 204), srgb(214, 198, 166), scale=2, rough=0.4)
INK = material("Ink", srgb(26, 20, 18), rough=0.6)
BLUED = material("BluedSteel", srgb(36, 44, 78), rough=0.3, metal=1.0)
FIRE = material("Furnace", srgb(255, 150, 50), rough=0.3, glow=5.0)
EYES = material("Eyes", srgb(255, 210, 110), rough=0.3, glow=5.0)

HIP, SHOULDER = 5.2, 9.6
TILT = math.radians(40)  # how far the dial is tipped back from upright
DIAL_C = Vector((0, -0.9, 12.0))
N = Vector((0, -math.sin(TILT), math.cos(TILT)))  # the dial's face points this way (forward and up)
V = Vector((0, math.cos(TILT), math.sin(TILT)))  # ...and its 12 o'clock this way
R = 2.4


def on_dial(u, v, out=0.0):
    """A spot on the dial: u across (to its right), v up toward 12, out off its face."""
    return tuple(DIAL_C + Vector((u, 0, 0)) + V * v + N * out)


# Body: pelvis, barrel chest, furnace, rivets, smokestacks, the neck and the clock-face head ------------------------
box("Pelvis", (4.4, 2.8, 1.3), (0, 0, HIP + 0.3), BRASS_DARK, bevel=0.3)
box("Chest", (6.2, 3.8, 4.4), (0, 0.1, 8.1), BRASS, bevel=0.7, segments=3)
box("Belt", (6.3, 3.9, 0.4), (0, 0.1, 6.4), COPPER, bevel=0.1)
# (The furnace: a glowing window in its belly behind a grille.)
box("FurnaceFrame", (2.8, 0.3, 1.5), (0, -1.86, 7.2), IRON, bevel=0.08)
box("Furnace", (2.4, 0.2, 1.1), (0, -1.9, 7.2), FIRE)
for k in range(6):
    box("Grille", (0.1, 0.12, 1.2), (-1.0 + k * 0.4, -2.0, 7.2), IRON)
for sx in (-1, 1):
    for k in range(4):
        ball("Rivet", (0.22, 0.22, 0.22), (sx * 2.7, -1.75, 6.9 + k * 0.85), BRASS_DARK)
gear_shape("ChestGear", 1.0, 0.25, 12, COPPER, loc=(1.8, -1.95, 9.2), rot=(math.pi / 2, 0, 0))
# (Smokestacks on its back, seen from above as two black rings.)
for sx in (-1, 1):
    cyl("Stack", 0.5, 3.2, (sx * 1.3, 1.7, 10.4), IRON, rot=(0, 0, 0), verts=20)
    cyl("StackCap", 0.68, 0.4, (sx * 1.3, 1.7, 12.1), BRASS_DARK, rot=(0, 0, 0), verts=20)
    cyl("Soot", 0.4, 0.05, (sx * 1.3, 1.7, 12.32), INK, rot=(0, 0, 0), verts=20)
cyl("Neck", 0.8, 1.2, (0, -0.3, 10.6), IRON, rot=(0, 0, 0), verts=16)
# The head: a clock face tipped back, a ring of gear teeth round it, roman numerals, two glowing eyes at 10 and 2.
cyl("Dial", R, 0.3, tuple(DIAL_C), IVORY, rot=(TILT, 0, 0), verts=48)
gear_shape("DialTeeth", R + 0.55, 0.5, 30, BRASS, loc=tuple(DIAL_C - N * 0.12), rot=(TILT, 0, 0))
torus("Bezel", R + 0.05, 0.16, on_dial(0, 0, 0.16), BRASS_DARK, rot=(TILT, 0, 0))
cyl("DialBack", R + 0.3, 0.5, tuple(DIAL_C - N * 0.45), BRASS_DARK, rot=(TILT, 0, 0), verts=32)
NUMERALS = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
for h in range(12):
    a = math.radians(h * 30)
    text("Numeral", NUMERALS[h], 0.42, on_dial(math.sin(a) * 1.92, math.cos(a) * 1.92, 0.16), INK, rot=(TILT, 0, 0), depth=0.02)
for m in range(60):
    if m % 5:
        a = math.radians(m * 6)
        box("Tick", (0.05, 0.05, 0.16), on_dial(math.sin(a) * 2.28, math.cos(a) * 2.28, 0.16), INK, rot=(TILT, 0, 0))
for sx in (-1, 1):
    ball("Eye", (0.55, 0.55, 0.3), on_dial(sx * 1.05, 0.75, 0.25), EYES, rot=(TILT, 0, 0))
    ball("Brow", (0.75, 0.3, 0.2), on_dial(sx * 1.05, 1.15, 0.3), IRON, rot=(TILT, 0, sx * math.radians(-12)))
cyl("Pin", 0.22, 0.4, on_dial(0, 0, 0.3), BRASS, rot=(TILT, 0, 0), verts=12)
tag("Body")


# Shoulder gears: big flat gears lying on its shoulders, turning ------------------------------------------------
for name, sx in (("GearL", -1), ("GearR", 1)):
    gear_shape(name, 1.7, 0.45, 16, BRASS, loc=(sx * 3.5, 0.1, SHOULDER + 0.75), spokes=3)
    cyl(name + "Hub", 0.45, 0.6, (sx * 3.5, 0.1, SHOULDER + 0.85), COPPER, rot=(0, 0, 0), verts=16)
    tag(name, joint=(sx * 3.5, 0.1, SHOULDER + 0.75), role="orbit", spin=0.9 * sx)


# The dial's hands: lying on its face, pointing at 12, turning about its middle ---------------------------------
def dial_hand(name, length, width, spin):
    box(name + "Shaft", (width * 0.35, 0.08, length * 0.85), on_dial(0, length * 0.4, 0.4), BLUED, rot=(TILT - math.pi / 2, 0, 0))
    ball(name + "Spade", (width, 0.1, width * 1.2), on_dial(0, length * 0.78, 0.42), BLUED, rot=(TILT - math.pi / 2, 0, 0))
    cyl(name + "Boss", width * 0.45, 0.14, on_dial(0, 0, 0.4), BLUED, rot=(TILT, 0, 0), verts=16)
    tag(name, joint=on_dial(0, 0, 0.4), role="orbit", spin=spin)


dial_hand("HourHand", 1.3, 0.55, -0.12)
dial_hand("MinuteHand", 2.0, 0.42, -1.2)


# Arms: shoulder ball, piston upper arm, elbow, forearm, and a heavy bell-hammer for a fist ----------------------
def arm(name, sx, role):
    shoulder = (sx * 3.4, 0, SHOULDER)
    ball(name + "Shoulder", (1.6, 1.6, 1.6), shoulder, BRASS_DARK)
    cyl(name + "Upper", 0.45, 2.4, (sx * 3.6, 0, SHOULDER - 1.5), IRON, rot=(0, 0, 0), verts=16)
    cyl(name + "Sleeve", 0.6, 1.2, (sx * 3.6, 0, SHOULDER - 1.0), COPPER, rot=(0, 0, 0), verts=16)
    ball(name + "Elbow", (1.0, 1.0, 1.0), (sx * 3.6, 0, SHOULDER - 2.8), BRASS)
    cyl(name + "Fore", 0.55, 2.2, (sx * 3.6, -0.2, SHOULDER - 4.0), BRASS, rot=(0, 0, 0), verts=16)
    # The fist: a bell-hammer head lying across, its striking faces at front and back.
    cyl(name + "Hammer", 0.95, 2.4, (sx * 3.6, -0.3, SHOULDER - 5.4), BRASS_DARK, rot=(math.pi / 2, 0, 0), verts=24)
    for sy in (-1, 1):
        cyl(name + "Face", 1.05, 0.25, (sx * 3.6, -0.3 + sy * 1.2, SHOULDER - 5.4), COPPER, rot=(math.pi / 2, 0, 0), verts=24)
    tag(name, joint=shoulder, role=role)


arm("LeftArm", -1, "leftArm")
arm("RightArm", 1, "rightArm")


# Legs: piston thighs, knee, a broad shin and a big foot with a toe-cap gear ---------------------------------------
def leg(name, sx, role):
    hip = (sx * 2.0, 0, HIP)
    ball(name + "Hip", (1.4, 1.4, 1.4), hip, BRASS_DARK)
    cyl(name + "Thigh", 0.55, 2.2, (sx * 2.0, 0, HIP - 1.2), IRON, rot=(0, 0, 0), verts=16)
    ball(name + "Knee", (1.2, 1.2, 1.2), (sx * 2.0, -0.1, HIP - 2.5), BRASS)
    box(name + "Shin", (1.3, 1.4, 2.0), (sx * 2.0, -0.1, HIP - 3.7), BRASS, bevel=0.3)
    box(name + "Foot", (2.0, 2.8, 0.7), (sx * 2.0, -0.5, 0.35), BRASS_DARK, bevel=0.25)
    gear_shape(name + "Toe", 0.6, 0.2, 10, COPPER, loc=(sx * 2.0, -1.9, 0.5), rot=(math.pi / 2, 0, 0))
    tag(name, joint=hip, role=role)


leg("LeftLeg", -1, "leftLeg")
leg("RightLeg", 1, "rightLeg")

showcase("automaton", (0, 0, 6.8), 15)
save("automaton")
