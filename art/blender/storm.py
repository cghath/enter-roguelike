# The Storm Coil, built in Blender from code: a brass-and-iron gun whose barrel is a copper coil held on white
# insulators, a glass jar on top with a ball of captured lightning in it (the camera above sees it glow), a wire from
# the jar's terminal to the coil, forked electrode prongs at the muzzle, and a dark wooden grip.
# Run: blender -b --factory-startup -P art/blender/storm.py -- <out dir>
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

IRON = material("Iron", srgb(42, 42, 52), rough=0.4, metal=0.9)
BRASS = material("Brass", srgb(206, 156, 76), rough=0.3, metal=1.0)
COPPER = material("Copper", srgb(214, 118, 70), rough=0.3, metal=1.0)
WOOD = material("GripWood", srgb(78, 48, 34), rough=0.55, grain=True)
CERAMIC = material("Ceramic", srgb(236, 234, 224), rough=0.25)
GLASS = material("Glass", srgb(150, 205, 230), rough=0.08)
ORB = material("Orb", srgb(130, 210, 255), rough=0.2, glow=3.0)  # (the game draws a flickering glow on it too: the Orb point)

# The frame ------------------------------------------------------------------------------------------------
side_prism("Frame", [(-0.72, 0.06), (-0.72, 0.42), (-0.58, 0.52), (0.5, 0.52), (0.62, 0.42), (0.62, 0.12), (-0.3, 0.06)], -0.16, 0.16, IRON, bevel=0.035)
box("Trim", (1.2, 0.34, 0.04), (-0.06, 0, 0.5), BRASS, bevel=0.012)
for sy in (-1, 1):
    for x in (-0.5, -0.1, 0.3):
        cyl("Rivet", 0.03, 0.03, (x, sy * 0.165, 0.3), BRASS, rot=(math.pi / 2, 0, 0), verts=10)
# The rail under the coil, on three white insulators.
box("Rail", (1.15, 0.12, 0.07), (1.12, 0, 0.1), IRON, bevel=0.02)
for x in (0.8, 1.15, 1.5):
    for k in range(3):
        cyl("Insulator", 0.07 - 0.008 * k, 0.045, (x, 0, 0.16 + k * 0.05), CERAMIC, rot=(0, 0, 0), verts=14)

# The coil: copper wire wound round a rod, between two brass end plates --------------------------------------
cyl("Rod", 0.07, 1.4, (1.18, 0, 0.36), COPPER)
turns, steps = 13, 10
x0, x1, r = 0.66, 1.62, 0.16
helix = []
for i in range(turns * steps + 1):
    t = i / (turns * steps)
    a = t * turns * 2 * math.pi
    helix.append((x0 + (x1 - x0) * t, math.cos(a) * r, 0.36 + math.sin(a) * r))
tube("Coil", helix, 0.032, COPPER, smooth=2, round_=1)  # (130 points already: a smooth tube would be 24,000 triangles)
for x in (x0 - 0.04, x1 + 0.04):
    cyl("EndPlate", 0.22, 0.05, (x, 0, 0.36), BRASS, verts=20)

# The electrode prongs at the muzzle, forking out, a brass ball on each tip ---------------------------------
for sy in (-1, 1):
    tube("Prong", [(1.66, sy * 0.05, 0.36), (1.9, sy * 0.1, 0.38), (2.12, sy * 0.24, 0.4)], 0.035, BRASS, taper=0.8)
    ball("Tip", (0.12, 0.12, 0.12), (2.14, sy * 0.25, 0.4), BRASS)

# The ball of captured lightning on top, in an open brass cage (glass can't be seen through once it's baked into
# the texture, so the cage keeps the glowing ball in view, from above most of all) ---------------------------------
jx, jz = -0.12, 0.54
cyl("Base", 0.24, 0.1, (jx, 0, jz + 0.05), COPPER, rot=(0, 0, 0), verts=24)
ball("Orb", (0.4, 0.4, 0.4), (jx, 0, jz + 0.3), ORB)
ball("OrbCore", (0.22, 0.22, 0.22), (jx, 0, jz + 0.36), material("Core", srgb(250, 255, 255), rough=0.2, glow=6.0))
for k in range(6):
    a = k * math.pi / 3
    tube("Bar", [(jx + math.cos(a) * 0.23, math.sin(a) * 0.23, jz + 0.08), (jx + math.cos(a) * 0.27, math.sin(a) * 0.27, jz + 0.3), (jx + math.cos(a) * 0.2, math.sin(a) * 0.2, jz + 0.52)], 0.018, BRASS)
torus("Rim", 0.2, 0.025, (jx, 0, jz + 0.53), BRASS, rot=(0, 0, 0))
box("CrossA", (0.4, 0.035, 0.035), (jx, 0, jz + 0.54), BRASS)
box("CrossB", (0.035, 0.4, 0.035), (jx, 0, jz + 0.54), BRASS)
cyl("Terminal", 0.025, 0.16, (jx, 0, jz + 0.62), BRASS, rot=(0, 0, 0), verts=10)
ball("TerminalBall", (0.12, 0.12, 0.12), (jx, 0, jz + 0.72), BRASS)
# A wire from the terminal down to the coil.
tube("Wire", [(jx, 0, jz + 0.72), (0.2, 0.05, jz + 0.75), (0.5, 0.06, 0.62), (0.68, 0.04, 0.52)], 0.025, COPPER)

# The grip and trigger ---------------------------------------------------------------------------------------
side_prism("Grip", [(-0.32, 0.08), (-0.7, 0.08), (-0.96, -0.66), (-0.7, -0.74), (-0.5, -0.3)], -0.14, 0.14, WOOD, bevel=0.06, segments=3)
side_prism("ButtCap", [(-0.98, -0.64), (-0.68, -0.72), (-0.66, -0.8), (-1.0, -0.72)], -0.15, 0.15, BRASS, bevel=0.02)
torus("TriggerGuard", 0.17, 0.03, (-0.12, 0, 0.02), IRON, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.06, 0.06, 0.2), (-0.1, 0, 0.0), BRASS, bevel=0.02, rot=(0, math.radians(-18), 0))

studio(target=(0.6, 0, 0.2))
shoot("storm_side.png", (0.6, -8.4, 1.6), target=(0.6, 0, 0.0))
shoot("storm_top.png", (0.6, -2.8, 8.6), target=(0.6, 0, 0.1))
save("storm")
