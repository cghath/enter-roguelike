# The Revenant Blades, built in Blender from code: a dark iron hilt-frame like a crossbow's stock with three ghostly
# throwing blades laid in a cradle on top (the middle one longest, the outer two splayed, what the camera above sees),
# a caged soul-glass orb at the back that calls them home, wisps of soul-light trailing from it to the blades, and a
# wrapped grip.
# Run: blender -b --factory-startup -P art/blender/revenant.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

IRON = mottled("Iron", srgb(64, 58, 76), srgb(36, 32, 44), scale=9, rough=0.4)
STEEL = material("Steel", srgb(120, 126, 146), rough=0.3, metal=1.0)
SPECTRE = material("Spectre", srgb(150, 215, 245), rough=0.2, glow=0.9)
FULLER = material("Fuller", srgb(70, 120, 170), rough=0.3, glow=0.4)
SOUL = material("Soul", srgb(110, 210, 255), rough=0.1, glow=4.0)
WISP = material("Wisp", srgb(140, 225, 255), rough=0.3, glow=1.6)
WRAP = mottled("Wrap", srgb(70, 46, 82), srgb(40, 26, 50), scale=14, rough=0.8)
HILT = material("BladeHilt", srgb(44, 32, 52), rough=0.6)

# The frame: a long stock with a raised cradle for the blades ----------------------------------------------
side_prism("Frame", [(-0.7, 0.05), (-0.7, 0.3), (-0.2, 0.36), (1.05, 0.36), (1.2, 0.26), (1.2, 0.12), (-0.25, 0.05)], -0.18, 0.18, IRON, bevel=0.04)
# (Its rails splay out toward the front, like the blades they carry.)
for sy in (-1, 1):
    box("CradleRail", (1.3, 0.05, 0.08), (0.45, sy * 0.27, 0.42), STEEL, bevel=0.015, rot=(0, 0, sy * math.radians(5)))
    box("Prong", (0.08, 0.05, 0.24), (1.1, sy * 0.33, 0.43), STEEL, bevel=0.015)
for x in (0.0, 0.55, 1.0):
    box("Strap", (0.06, 0.58 + x * 0.14, 0.06), (x, 0, 0.42), IRON, bevel=0.01)
for x in (-0.45, 0.3, 0.85):
    box("Band", (0.07, 0.4, 0.34), (x, 0, 0.21), STEEL, bevel=0.015)


# The three blades in the cradle -------------------------------------------------------------------------------
def blade(name, length, angle, y, z):
    """A flat throwing blade, hilt at the back, pointing along +X turned angle degrees about Z, at (_, y, z)."""
    w = 0.09
    outline = [(0, -w), (length * 0.7, -w * 1.25), (length, 0), (length * 0.7, w * 1.25), (0, w)]
    edge = prism(name, outline, -0.018, 0.018, SPECTRE, bevel=0.008)
    fuller = box(name + "Fuller", (length * 0.72, 0.03, 0.044), (length * 0.38, 0, 0), FULLER)
    guard = box(name + "Guard", (0.05, 0.3, 0.05), (0, 0, 0), STEEL, bevel=0.01)
    grip = box(name + "Hilt", (0.32, 0.07, 0.07), (-0.18, 0, 0), HILT, bevel=0.015)
    pommel = ball(name + "Pommel", (0.09, 0.09, 0.09), (-0.36, 0, 0), SOUL)
    turn = Matrix.Translation((0.05, y, z)) @ Matrix.Rotation(math.radians(angle), 4, "Z")
    for p in (edge, fuller, guard, grip, pommel):
        p.matrix_world = turn @ p.matrix_world


# (Fanned: each outer blade turns away from the middle, so from above they read as three.)
blade("BladeM", 1.45, 0, 0, 0.53)
blade("BladeL", 1.15, -12, -0.1, 0.48)
blade("BladeR", 1.15, 12, 0.1, 0.48)

# The soul orb at the back, in an iron cage, and the wisps it sends to the blades ------------------------------
ORB = (-0.48, 0, 0.55)
ball("Orb", (0.4, 0.4, 0.4), ORB, SOUL)
for k in range(3):
    torus("Cage", 0.24, 0.018, ORB, IRON, rot=(math.pi / 2, 0, k * math.pi / 3))
cyl("CageFoot", 0.12, 0.1, (ORB[0], 0, 0.36), IRON, rot=(0, 0, 0), verts=12)
for sy, end in ((-1, (-0.1, -0.13, 0.48)), (0, (-0.1, 0, 0.52)), (1, (-0.1, 0.13, 0.48))):
    mid = ((ORB[0] + end[0]) / 2, (sy * 0.1 + end[1]) / 2, 0.66)
    tube("Wisp", [(ORB[0] + 0.15, sy * 0.05, 0.58), mid, end], 0.025, WISP, taper=0.3)

# The grip and trigger ---------------------------------------------------------------------------------------
side_prism("Grip", [(-0.3, 0.08), (-0.6, 0.08), (-0.85, -0.62), (-0.6, -0.7), (-0.44, -0.26)], -0.12, 0.12, WRAP, bevel=0.05, segments=3)
for k in range(4):
    t = 0.15 + k * 0.2
    box("Binding", (0.05, 0.27, 0.05), (-0.45 - t * 0.35, 0, 0.0 - t * 0.75), STEEL, rot=(0, math.radians(-28), 0), bevel=0.01)
side_prism("Butt", [(-0.87, -0.6), (-0.57, -0.68), (-0.55, -0.76), (-0.89, -0.68)], -0.13, 0.13, IRON, bevel=0.02)
torus("TriggerGuard", 0.15, 0.025, (-0.12, 0, 0.02), IRON, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.05, 0.05, 0.17), (-0.1, 0, 0.0), STEEL, bevel=0.015, rot=(0, math.radians(-18), 0))

studio(target=(0.3, 0, 0.2))
shoot("revenant_side.png", (0.3, -7.4, 1.4), target=(0.3, 0, 0.0))
shoot("revenant_top.png", (0.3, -2.4, 7.6), target=(0.3, 0, 0.1))
shoot("revenant_3q.png", (4.2, -4.6, 3.2), target=(0.3, 0, 0.15))
save("revenant")
