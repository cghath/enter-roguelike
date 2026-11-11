# The Whirligig, built in Blender from code: a hand-crank seed launcher (floor 5, the Dawnlit Garden). A stubby drum
# of a barrel painted pale green with brass hoops, a flared mouth, a seed hopper at the back full of seeds, a crank on
# its left side, and on top, on a brass spindle, a maple-seed rotor: two winged seeds joined at the hub (from above:
# a long two-bladed propeller, what the camera sees).
# The rotor is its own mesh, so the game can spin it: this script saves two files, whirligig.blend (the gun, with the
# spindle) and whirligig_rotor.blend (the rotor alone, its hub at its middle).
# Run: blender -b --factory-startup -P art/blender/whirligig.py -- <out dir>
#      then blender -b <out dir>/whirligig.blend -P art/blender/export_gun.py -- art/export whirligig -0.56 0 -0.3 rotor:0.3,0,0.98
#      and  blender -b <out dir>/whirligig_rotor.blend -P art/blender/export_gun.py -- art/export whirligig_rotor 0.3 0 0.98
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403
from gunkit import OUT  # noqa: E402
from garden_common import bake_transforms, low_ball  # noqa: E402

PAINT = mottled("PaleGreenPaint", srgb(176, 214, 170), srgb(140, 180, 136), scale=8, rough=0.5)
PAINT_DARK = material("GreenPaintDark", srgb(92, 140, 104), rough=0.5)
BRASS = mottled("Brass", srgb(222, 176, 92), srgb(166, 120, 58), scale=10, rough=0.3)
WOOD = material("GripWood", srgb(150, 110, 72), rough=0.55, grain=True)
BORE = material("Bore", srgb(24, 18, 14), rough=0.9)
SEED = mottled("Seed", srgb(170, 120, 70), srgb(118, 80, 44), scale=12, rough=0.5)
WING = mottled("SamaraWing", srgb(226, 196, 132), srgb(200, 150, 92), scale=6, rough=0.6)
VEIN = material("SamaraVein", srgb(160, 108, 62), rough=0.6)
ROSE = material("RosePaint", srgb(234, 150, 166), rough=0.5)

# The barrel: a drum with brass hoops and a flared mouth ------------------------------------------------------------
cyl("Drum", 0.3, 1.2, (0.45, 0, 0.32), PAINT, verts=20)
for x in (-0.1, 0.45, 1.0):
    cyl("Hoop", 0.325, 0.07, (x, 0, 0.32), BRASS, verts=20)
cone("Mouth", 0.3, 0.32, (1.2, 0, 0.32), BRASS, r2=0.42, verts=20)
cyl("Bore", 0.3, 0.04, (1.35, 0, 0.32), BORE, verts=20)
# (A ring of painted petals round the drum's middle: it's a garden tool.)
for k in range(6):
    a = 2 * math.pi * k / 6
    low_ball("Petal", (0.12, 0.06, 0.1), (0.72, math.cos(a) * 0.3, 0.32 + math.sin(a) * 0.3), ROSE, seg=8, rings=5)
side_prism("Body", [(-0.72, 0.06), (-0.72, 0.42), (-0.2, 0.5), (0.2, 0.5), (0.2, 0.06)], -0.2, 0.2, PAINT_DARK, bevel=0.03)

# The hopper at the back, full of seeds -------------------------------------------------------------------------------
cone("Hopper", 0.12, 0.34, (-0.45, 0, 0.66), BRASS, rot=(0, 0, 0), r2=0.26, verts=12)
for k, (x, y) in enumerate(((-0.45, 0), (-0.37, 0.1), (-0.52, -0.1), (-0.36, -0.09), (-0.54, 0.09))):
    low_ball("HopperSeed", (0.12, 0.08, 0.08), (x, y, 0.82), SEED, seg=8, rings=5, rot=(0, 0, k * 1.3))

# The spindle the rotor turns on ------------------------------------------------------------------------------------
cyl("SpindleFoot", 0.12, 0.08, (0.3, 0, 0.64), BRASS, rot=(0, 0, 0), verts=12)
cyl("Spindle", 0.035, 0.36, (0.3, 0, 0.82), BRASS, rot=(0, 0, 0), verts=8)

# The crank on the left (-Y) side ----------------------------------------------------------------------------------------
cyl("CrankBoss", 0.12, 0.08, (-0.25, -0.24, 0.3), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
box("CrankArm", (0.05, 0.04, 0.4), (-0.25, -0.3, 0.12), BRASS, bevel=0.01, rot=(0, math.radians(20), 0))
cyl("CrankKnob", 0.05, 0.16, (-0.32, -0.36, -0.05), WOOD, rot=(math.pi / 2, 0, 0), verts=10)

# The grip and trigger ---------------------------------------------------------------------------------------
side_prism("Grip", [(-0.3, 0.08), (-0.62, 0.08), (-0.86, -0.62), (-0.6, -0.7), (-0.44, -0.26)], -0.12, 0.12, WOOD, bevel=0.05, segments=2)
side_prism("Butt", [(-0.88, -0.6), (-0.58, -0.68), (-0.56, -0.76), (-0.9, -0.68)], -0.13, 0.13, BRASS, bevel=0.02)
torus("TriggerGuard", 0.15, 0.025, (-0.12, 0, 0.02), BRASS, keep=lambda v: v.y <= 0.02)
box("Trigger", (0.05, 0.05, 0.17), (-0.1, 0, 0.0), BRASS, bevel=0.015, rot=(0, math.radians(-18), 0))
body_parts = list(parts)

# The rotor: two maple seeds (samaras) joined at a brass hub, lying flat, turning about the up axis -----------------------
HUB = (0.3, 0, 0.98)
cyl("Hub", 0.08, 0.08, HUB, BRASS, rot=(0, 0, 0), verts=12)
for k in (0, 1):
    a = math.pi * k
    wing_out = [(0.08, 0.06), (0.3, 0.13), (0.56, 0.17), (0.78, 0.15), (0.9, 0.08), (0.92, 0.0), (0.84, -0.06), (0.5, -0.07), (0.2, -0.04), (0.08, -0.02)]
    w = prism("Wing", wing_out, -0.012, 0.012, WING)
    veins = [box("Vein", (0.7, 0.012, 0.03), (0.48, 0.04 + 0.03 * j, 0.0), VEIN, rot=(0, 0, 0.06 - 0.06 * j)) for j in range(3)]
    nut = low_ball("SeedNut", (0.2, 0.14, 0.1), (0.12, 0.02, 0.0), SEED, seg=10, rings=6)
    for p in [w, nut] + veins:
        # (Each blade pitched a little, like a real seed's wing, then turned to its side of the hub.)
        p.data.transform(Matrix.Translation(HUB) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(0.18, 4, "X"))
rotor_parts = [p for p in parts if p not in body_parts]
for p in rotor_parts:
    p["rotor"] = 1

bake_transforms()
studio(target=(0.4, 0, 0.3))
shoot("whirligig_side.png", (0.4, -7.6, 1.5), target=(0.4, 0, 0.1))
shoot("whirligig_top.png", (0.4, -2.4, 7.8), target=(0.4, 0, 0.2))
shoot("whirligig_3q.png", (4.4, -4.6, 3.6), target=(0.4, 0, 0.25))

# Two files: the gun with its spindle, and the rotor alone.
full = os.path.join(OUT, "whirligig_full.blend")
bpy.ops.wm.save_as_mainfile(filepath=full)
for o in list(scene.objects):
    if o.type == "MESH" and "rotor" not in o:
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "whirligig_rotor.blend"))
bpy.ops.wm.open_mainfile(filepath=full)
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and "rotor" in o:
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "whirligig.blend"))
os.remove(full)
print("done whirligig and whirligig_rotor")
