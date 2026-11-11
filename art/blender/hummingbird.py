# The Hummingbird, built in Blender from code: a slim needle pistol shaped like a hummingbird (floor 5, the Dawnlit
# Garden). Its body is the frame, iridescent green over a white breast, a rose throat; its long beak is the barrel
# (a steel needle bore at the tip); its two wings sweep down and back from its shoulders round the trigger to the
# grip, as the guard (from above they flare out either side, what the camera sees); its forked tail is the hammer.
# Run: blender -b --factory-startup -P art/blender/hummingbird.py -- <out dir>
#      then blender -b <out dir>/hummingbird.blend -P art/blender/export_gun.py -- art/export hummingbird -0.5 0 -0.3
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403
from garden_common import bake_transforms, low_ball  # noqa: E402

EMERALD = mottled("Emerald", srgb(70, 190, 140), srgb(30, 120, 110), scale=9, rough=0.25)
EMERALD_DARK = mottled("EmeraldDark", srgb(40, 120, 100), srgb(24, 74, 76), scale=12, rough=0.3)
BREAST = mottled("Breast", srgb(242, 240, 228), srgb(214, 216, 200), scale=8, rough=0.5)
THROAT = mottled("Throat", srgb(236, 92, 130), srgb(176, 46, 96), scale=14, rough=0.25)
STEEL = material("NeedleSteel", srgb(196, 200, 210), rough=0.2, metal=1.0)
STEEL_DARK = material("SteelDark", srgb(60, 62, 72), rough=0.35, metal=0.9)
BRASS = material("Brass", srgb(214, 168, 88), rough=0.3, metal=1.0)
EYE = material("Eye", srgb(12, 10, 14), rough=0.15)
GRIP = material("GripWood", srgb(92, 66, 50), rough=0.55, grain=True)
BORE = material("Bore", srgb(18, 12, 12), rough=0.9)

# The bird: body, breast, head, throat, eyes ------------------------------------------------------------------
ball("Body", (1.0, 0.36, 0.42), (0.05, 0, 0.3), EMERALD)
low_ball("Breast", (0.8, 0.3, 0.26), (0.12, 0, 0.18), BREAST)
low_ball("Back", (0.7, 0.24, 0.12), (-0.02, 0, 0.5), EMERALD_DARK)
ball("Head", (0.4, 0.32, 0.36), (0.6, 0, 0.44), EMERALD)
low_ball("Throat", (0.3, 0.27, 0.2), (0.62, 0, 0.32), THROAT)
for sy in (-1, 1):
    low_ball("Eye", (0.08, 0.06, 0.08), (0.7, sy * 0.14, 0.49), EYE, seg=8, rings=5)

# The beak: the barrel, a long tapering needle, a steel bore at its tip ------------------------------------------
cone("Beak", 0.07, 1.25, (1.38, 0, 0.42), STEEL_DARK, r2=0.022, verts=12)
cyl("Bill", 0.075, 0.12, (0.78, 0, 0.42), STEEL, verts=12)
cyl("Needle", 0.018, 0.22, (2.06, 0, 0.42), STEEL, verts=8)
cyl("Bore", 0.012, 0.02, (2.17, 0, 0.42), BORE, verts=6)
for x in (1.0, 1.25):
    torus("BeakBand", 0.06 - (x - 1.0) * 0.05, 0.012, (x, 0, 0.42), BRASS, rot=(0, math.pi / 2, 0))


# The wings: the grip guard. Each a feathered blade from the shoulder, swept down and back round the trigger to the
# foot of the grip, flared a little outward so they show from above ---------------------------------------------
def wing(sy):
    outline = [(0.28, 0.36), (0.2, 0.2), (0.08, 0.02), (-0.06, -0.12), (-0.24, -0.26), (-0.48, -0.42), (-0.62, -0.5),
               (-0.56, -0.38), (-0.62, -0.32), (-0.44, -0.24), (-0.5, -0.16), (-0.3, -0.08), (-0.34, 0.02), (-0.12, 0.14), (0.0, 0.3)]
    w = side_prism("Wing", outline, -0.025, 0.025, EMERALD_DARK)
    # (Its leading edge, the long primaries, in the lighter green.)
    edge = side_prism("WingEdge", [(0.28, 0.36), (0.2, 0.2), (0.08, 0.02), (-0.06, -0.12), (-0.24, -0.26), (-0.48, -0.42), (-0.62, -0.5),
                                   (-0.5, -0.36), (-0.2, -0.16), (0.0, -0.0), (0.14, 0.2)], -0.03, 0.03, EMERALD)
    for p in (w, edge):
        p.data.transform(Matrix.Translation((0, sy * 0.19, 0)) @ Matrix.Rotation(sy * math.radians(-14), 4, "X"))


wing(-1)
wing(1)

# The tail: a forked fan at the back, raised, as the hammer --------------------------------------------------------
for sy in (-1, 1):
    side_prism("Tail", [(-0.4, 0.38), (-0.78, 0.58), (-0.82, 0.5), (-0.44, 0.28)], -0.02, 0.02, EMERALD_DARK).data.transform(
        Matrix.Translation((0, sy * 0.06, 0)) @ Matrix.Rotation(sy * math.radians(-12), 4, "Z"))
side_prism("TailWhite", [(-0.42, 0.36), (-0.66, 0.48), (-0.68, 0.42), (-0.44, 0.3)], -0.03, 0.03, BREAST)

# The grip and trigger ---------------------------------------------------------------------------------------
side_prism("Grip", [(-0.24, 0.12), (-0.52, 0.12), (-0.78, -0.58), (-0.54, -0.66), (-0.38, -0.24)], -0.1, 0.1, GRIP, bevel=0.045, segments=2)
side_prism("Butt", [(-0.8, -0.56), (-0.52, -0.64), (-0.5, -0.72), (-0.82, -0.64)], -0.11, 0.11, BRASS, bevel=0.02)
box("Trigger", (0.05, 0.05, 0.17), (-0.08, 0, 0.02), BRASS, bevel=0.015, rot=(0, math.radians(-18), 0))
box("TriggerPlate", (0.4, 0.12, 0.05), (-0.1, 0, 0.12), STEEL_DARK, bevel=0.01)

bake_transforms()
studio(target=(0.6, 0, 0.2))
shoot("hummingbird_side.png", (0.6, -8.0, 1.4), target=(0.6, 0, 0.0))
shoot("hummingbird_top.png", (0.6, -2.4, 8.2), target=(0.6, 0, 0.1))
shoot("hummingbird_3q.png", (4.6, -4.8, 3.4), target=(0.6, 0, 0.15))
save("hummingbird")
