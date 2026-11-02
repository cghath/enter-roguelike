# The Clockwork Belfry's set pieces, built in Blender from code (the floor builder, src/ServerStorage/Builders/
# Clockwork.lua, places them): a gear, a clock face and its two hands, the great pendulum, a workbench, a bell, the
# tower's winding key, a lamp, a coil spring, and the grandfather clock prop. Each is its own piece (export_pieces.py
# makes each one mesh with its own texture), at the size the builder expects, lying as the builder expects:
# anything round and flat lies flat; the front is -Y (Roblox's -Z); a clock's 12 is toward -Y.
# Run: blender -b --factory-startup -P art/blender/clockwork_kit.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403
from gunkit import _cut  # noqa: E402

BRASS = mottled("Brass", srgb(214, 164, 80), srgb(150, 104, 46), scale=5, rough=0.35)
BRASS_DARK = material("BrassDark", srgb(128, 90, 44), rough=0.4, metal=1.0)
BRONZE = mottled("Bronze", srgb(176, 118, 58), srgb(110, 70, 36), scale=4, rough=0.35)
IRON = material("Iron", srgb(40, 38, 46), rough=0.45, metal=0.9)
BLUED = material("BluedSteel", srgb(36, 44, 78), rough=0.3, metal=1.0)
WOOD = material("Wood", srgb(104, 64, 40), rough=0.55, grain=True)
WOOD_DARK = material("WoodDark", srgb(64, 40, 28), rough=0.55, grain=True)
IVORY = mottled("Ivory", srgb(240, 230, 204), srgb(214, 198, 166), scale=3, rough=0.4)
INK = material("Ink", srgb(26, 20, 18), rough=0.6)
AMBER = material("Amber", srgb(255, 190, 100), rough=0.2, glow=4.0)
COPPER = material("Copper", srgb(196, 110, 66), rough=0.3, metal=1.0)
CLOTH = material("Cloth", srgb(120, 40, 36), rough=0.8)

X = [0.0]  # where the next piece goes along X (pieces sit apart so they don't shade each other in the bake)
SPOTS = {}


def next_spot(width, name=None):
    x = X[0] + width / 2
    X[0] += width + 4
    return (x, 0, 0)


# Gear: 10 across, 1 thick, 24 teeth, six spokes ------------------------------------------------------------
gear_shape("Gear", 5, 1, 24, BRASS, spokes=3, hole=0.7)
torus("Rim", 3.85, 0.14, (0, 0, 0.5), BRASS_DARK, rot=(0, 0, 0))
cyl("HubCap", 0.75, 0.3, (0, 0, 0.62), BRASS_DARK, rot=(0, 0, 0), verts=24)
tag("Gear", next_spot(10))

# Clock face: 10 across, 0.4 thick, roman numerals, minute marks; 12 at -Y, read from above ----------------------
cyl("Face", 4.75, 0.3, (0, 0, 0), IVORY, rot=(0, 0, 0), verts=64)
torus("Bezel", 4.85, 0.22, (0, 0, 0.12), BRASS, rot=(0, 0, 0))
torus("Ring", 3.2, 0.03, (0, 0, 0.16), INK, rot=(0, 0, 0))
torus("Ring", 4.35, 0.03, (0, 0, 0.16), INK, rot=(0, 0, 0))
NUMERALS = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
for h in range(12):
    a = math.radians(h * 30)
    r = 3.78
    # (Upright as seen from Roblox's camera, which sees this face turned half round from Blender's top view.)
    text("Numeral", NUMERALS[h], 0.62, (-math.sin(a) * r, -math.cos(a) * r, 0.15), INK, rot=(0, 0, math.pi))
for m in range(60):
    a = math.radians(m * 6)
    long = m % 5 == 0
    box("Tick", (0.06 if not long else 0.12, 0.28 if not long else 0.42, 0.04), (-math.sin(a) * 4.52, -math.cos(a) * 4.52, 0.16), INK, rot=(0, 0, -a))
tag("ClockFace", next_spot(10))


# Hands: lying flat, pointing -Y, the hub 12% of the length from the tail ------------------------------------------
def hand(name, length, width, mat):
    tail = length * 0.12
    # A spade-tipped hand: a slim shaft, a pierced spade near the tip, and a round boss at the hub.
    box(name + "Shaft", (width * 0.28, length * 0.8, 0.12), (0, -length * 0.3, 0), mat, bevel=0.02)
    spade_y = -length * 0.72
    cone(name + "Tip", width * 0.32, length * 0.2, (0, -length * 0.82, 0), mat, rot=(math.pi / 2, 0, 0), verts=4).scale = (1, 0.25, 1)
    ball(name + "Spade", (width, width * 1.1, 0.12), (0, spade_y, 0), mat)
    torus(name + "Pierce", width * 0.22, width * 0.06, (0, spade_y, 0.07), BRASS, rot=(0, 0, 0))
    cyl(name + "Boss", width * 0.42, 0.16, (0, 0, 0), mat, rot=(0, 0, 0), verts=20)
    ball(name + "Tail", (width * 0.5, tail * 1.4, 0.12), (0, tail * 0.6, 0), mat)


hand("HourHand", 3.2, 0.9, BLUED)
tag("HourHand", next_spot(2))
hand("MinuteHand", 4.6, 0.7, BLUED)
tag("MinuteHand", next_spot(2))

# Pendulum: hangs from a ring at its top (the pivot), a long brass rod, a big lens-shaped bob ----------------------
torus("Hanger", 0.4, 0.1, (0, 0, -0.4), BRASS_DARK, rot=(math.pi / 2, 0, 0))
box("Rod", (0.16, 0.08, 11.6), (0, 0, -6.6), BRASS, bevel=0.02)
box("Rod", (0.16, 0.08, 11.6), (0.32, 0, -6.6), BRASS, bevel=0.02)
box("Rod", (0.16, 0.08, 11.6), (-0.32, 0, -6.6), BRASS, bevel=0.02)
ball("Bob", (3, 1.2, 3), (0, 0, -12.5), BRASS)
torus("BobRim", 1.42, 0.12, (0, 0, -12.5), BRASS_DARK, rot=(math.pi / 2, 0, 0))
cyl("BobBoss", 0.5, 1.3, (0, 0, -12.5), COPPER, rot=(math.pi / 2, 0, 0), verts=16)
tag("Pendulum", next_spot(3))

# Workbench: 6 wide, 3.4 high, 2.6 deep, its working side to -Y; tools and parts lie on the top --------------------
box("Top", (6, 2.6, 0.3), (0, 0, 3.05), WOOD, bevel=0.04)
for sx in (-1, 1):
    for sy in (-1, 1):
        box("Leg", (0.3, 0.3, 2.9), (sx * 2.7, sy * 1.05, 1.45), WOOD_DARK, bevel=0.03)
    box("Rail", (0.24, 2.2, 0.24), (sx * 2.7, 0, 0.5), WOOD_DARK)
box("Shelf", (5.4, 2.1, 0.12), (0, 0, 0.6), WOOD_DARK)
box("Back", (6, 0.2, 1.6), (0, 1.2, 3.9), WOOD_DARK, bevel=0.03)
# A vise at one end, gears and a spring laid out on the top, a magnifier on an arm, tools hung on the back.
box("ViseJaw", (0.5, 0.7, 0.5), (-2.4, -0.9, 3.45), IRON, bevel=0.03)
box("ViseJaw", (0.5, 0.7, 0.5), (-1.7, -0.9, 3.45), IRON, bevel=0.03)
cyl("ViseScrew", 0.06, 1.2, (-2.05, -0.9, 3.45), IRON, rot=(0, math.pi / 2, 0), verts=8)
for (x, y, r) in ((0.2, -0.3, 0.55), (1.0, 0.2, 0.35), (0.6, -0.8, 0.25), (1.8, -0.5, 0.45)):
    gear_shape("LooseGear", r, 0.08, 12, BRASS, loc=(x, y, 3.25))
spiral = [(2.3 + math.cos(a) * (0.1 + a * 0.03), 0.3 + math.sin(a) * (0.1 + a * 0.03), 3.24) for a in [k * 0.4 for k in range(40)]]
tube("HairSpring", spiral, 0.015, BRASS, smooth=2, round_=1)
cyl("LensArm", 0.04, 1.4, (-0.6, 0.6, 3.9), IRON, rot=(0.6, 0, 0), verts=8)
torus("Lens", 0.32, 0.05, (-0.6, 0.15, 4.4), BRASS, rot=(math.pi / 2 - 0.4, 0, 0))
cyl("Glass", 0.3, 0.02, (-0.6, 0.15, 4.4), AMBER, rot=(math.pi / 2 - 0.4, 0, 0), verts=16)
for k, x in enumerate((-2, -1.3, 1.4, 2.1)):
    box("Tool", (0.08, 0.06, 0.9 - k * 0.1), (x, 1.08, 4.0), IRON if k % 2 else BRASS_DARK)
tag("Workbench", next_spot(6))

# Bell: bronze, on a short stand, 3 across, 4.6 high ----------------------------------------------------------
cyl("Stand", 1.3, 0.3, (0, 0, 0.15), WOOD_DARK, rot=(0, 0, 0), verts=24)
cyl("Post", 0.18, 0.8, (0, 0, 0.6), IRON, rot=(0, 0, 0), verts=10)
# The bell: a smooth flared profile turned on a lathe, from the lip up to the crown.
lathe("Bell", [(1.5, 1.0), (1.45, 1.2), (1.25, 1.55), (1.06, 2.1), (0.97, 2.8), (0.93, 3.4), (0.8, 3.85), (0.5, 4.08), (0.0, 4.14)], BRONZE)
torus("Lip", 1.48, 0.1, (0, 0, 1.02), BRONZE, rot=(0, 0, 0))
torus("Band", 0.98, 0.07, (0, 0, 2.6), BRASS, rot=(0, 0, 0))
torus("Crown", 0.3, 0.12, (0, 0, 4.35), BRONZE, rot=(math.pi / 2, 0, 0))
ball("Clapper", (0.5, 0.5, 0.5), (0, 0, 1.2), IRON)
tag("Bell", next_spot(3))

# Winding key: the tower's own, lying flat: a shaft and a two-lobed bow, 10 long, 4 across -------------------------
cyl("Shaft", 0.45, 6.2, (1.6, 0, 0), BRASS, verts=20)
cyl("Collar", 0.7, 0.5, (-1.1, 0, 0), BRASS_DARK, verts=20)
box("Bit", (0.9, 1.4, 0.5), (4.5, 0, 0), BRASS, bevel=0.06)
# The bow: a flat figure-eight plate, its two lobes pierced, like a wind-up toy's key.
for sy in (-1, 1):
    disc = cyl("Lobe", 1.3, 0.45, (-3.0, sy * 1.12, 0), BRASS, rot=(0, 0, 0), verts=32)
    _cut(disc, cyl("LobeHole", 0.55, 2, (-3.15, sy * 1.25, 0), BRASS, rot=(0, 0, 0), verts=20))
    torus("LobeRim", 1.3, 0.1, (-3.0, sy * 1.12, 0), BRASS_DARK, rot=(0, 0, 0))
box("Neck", (1.6, 1.4, 0.45), (-2.0, 0, 0), BRASS, bevel=0.1)
cyl("BowBoss", 0.55, 0.9, (-1.6, 0, 0), BRASS_DARK, rot=(0, 0, 0), verts=16)
tag("WindingKey", next_spot(10))

# Lamp: a brass lantern, 1.2 across, 2 high, glowing amber ------------------------------------------------------
cyl("Base", 0.6, 0.2, (0, 0, 0.1), BRASS_DARK, rot=(0, 0, 0), verts=16)
cyl("Glow", 0.42, 1.0, (0, 0, 0.75), AMBER, rot=(0, 0, 0), verts=16)
for k in range(6):
    a = k * math.pi / 3
    box("Cage", (0.07, 0.07, 1.05), (math.cos(a) * 0.48, math.sin(a) * 0.48, 0.75), BRASS)
cone("Cap", 0.62, 0.45, (0, 0, 1.45), BRASS, rot=(0, 0, 0), verts=16)
torus("Loop", 0.16, 0.05, (0, 0, 1.8), BRASS_DARK, rot=(math.pi / 2, 0, 0))
tag("Lamp", next_spot(1.2))

# Spring: a coil 2 across, 4 high, on a little base ------------------------------------------------------------
coil = []
for i in range(9 * 12 + 1):
    t = i / (9 * 12)
    a = t * 9 * 2 * math.pi
    coil.append((math.cos(a) * 0.85, math.sin(a) * 0.85, 0.3 + t * 3.5))
tube("Coil", coil, 0.1, IRON, smooth=2, round_=1)
cyl("Foot", 1.0, 0.25, (0, 0, 0.12), BRASS_DARK, rot=(0, 0, 0), verts=20)
cyl("Top", 0.95, 0.15, (0, 0, 3.9), BRASS_DARK, rot=(0, 0, 0), verts=20)
tag("Spring", next_spot(2))

# Grandfather clock (the prop): 2.4 wide, 7.8 high, 1.6 deep, its face to -Y -----------------------------------------
box("Plinth", (2.6, 1.8, 0.8), (0, 0, 0.4), WOOD_DARK, bevel=0.06)
box("Trunk", (2.1, 1.4, 4.0), (0, 0, 2.8), WOOD, bevel=0.05)
box("Window", (1.2, 0.06, 2.6), (0, -0.72, 2.9), INK)
box("WindowFrame", (1.4, 0.08, 2.8), (0, -0.7, 2.9), BRASS_DARK)
cyl("PendRod", 0.04, 1.6, (0, -0.76, 3.4), BRASS, rot=(0, 0, 0), verts=6)
cyl("PendBob", 0.32, 0.08, (0, -0.78, 2.4), BRASS, rot=(math.pi / 2, 0, 0), verts=20)
box("Hood", (2.5, 1.7, 2.0), (0, 0, 5.85), WOOD_DARK, bevel=0.06)
cyl("Dial", 0.8, 0.06, (0, -0.86, 5.85), IVORY, rot=(math.pi / 2, 0, 0), verts=32)
torus("DialRim", 0.82, 0.06, (0, -0.88, 5.85), BRASS, rot=(math.pi / 2, 0, 0))
box("DialHour", (0.08, 0.04, 0.45), (0.1, -0.92, 5.95), INK, rot=(0, math.radians(-30), 0))
box("DialMin", (0.06, 0.04, 0.65), (-0.12, -0.92, 6.05), INK, rot=(0, math.radians(20), 0))
box("Crest", (2.3, 1.5, 0.5), (0, 0, 7.1), WOOD, bevel=0.08)
for sx in (-1, 0, 1):
    ball("Finial", (0.32, 0.32, 0.45), (sx * 0.9, 0, 7.55), BRASS)
for sx in (-1, 1):
    cyl("Column", 0.14, 1.8, (sx * 1.1, -0.75, 5.85), BRASS, rot=(0, 0, 0), verts=10)
tag("Grandclock", next_spot(2.6))

studio(target=(X[0] / 2, 0, 1))
# (The studio's lamps are placed for one small gun: a sun lights the whole row.)
sun = bpy.data.lights.new("Sun", "SUN")
sun.energy = 3.5
sun_obj = bpy.data.objects.new("Sun", sun)
sun_obj.rotation_euler = (math.radians(40), math.radians(10), math.radians(30))
scene.collection.objects.link(sun_obj)
cam = scene.camera
cam.data.type = "ORTHO"
cam.data.ortho_scale = X[0] + 4
scene.render.resolution_y = 600
shoot("clockwork_kit_top.png", (X[0] / 2, 0, 40), target=(X[0] / 2, 0.01, 0))
cam.data.ortho_scale = X[0] * 0.55
scene.render.resolution_y = 1000
shoot("clockwork_kit_front_a.png", (X[0] * 0.27, -40, 8), target=(X[0] * 0.27, 0, 0))
shoot("clockwork_kit_front_b.png", (X[0] * 0.75, -40, 8), target=(X[0] * 0.75, 0, 0))
save("clockwork_kit")
