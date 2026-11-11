# The Thornback, built in Blender from code: a boar-sized ball of bramble. Thick red-brown canes wind round and round a
# dark tangled core, pale thorns bristle out of it all over (what the camera above sees: a round thorny ball), a few
# bramble leaves cling to it, and out of the front pushes a mossy boar's snout with a pink-brown nose, thorn tusks,
# leafy ears and small ember eyes. It trots on four short root legs with dark hooves.
# Pieces (export_pieces.py): Body (the bramble ball), Head (the snout, role "head"), and four legs: FrontLeftLeg and
# BackRightLeg (role "leftLeg"), FrontRightLeg and BackLeftLeg (role "rightLeg"), so they trot in diagonal pairs.
# Feet at z 0, facing -Y, about 4 studs tall and 5.6 long.
# Run: blender -b --factory-startup -P art/blender/thornback.py -- <out dir>
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403


# Helpers kept in this script (gunkit is shared and is left as it is) ------------------------------------------
def tri_counts():
    """Prints each piece's triangles, with modifiers applied (what the export will have)."""
    dg = bpy.context.evaluated_depsgraph_get()
    counts = {}
    for p in parts:
        if "piece" not in p:
            continue
        ev = p.evaluated_get(dg)
        m = ev.to_mesh()
        m.calc_loop_triangles()
        counts[p["piece"]] = counts.get(p["piece"], 0) + len(m.loop_triangles)
        ev.to_mesh_clear()
    for k, v in counts.items():
        print("TRIS %s %d" % (k, v))
    print("TRIS total %d" % sum(counts.values()))


def sheet(prefix, tile=450):
    """The four showcase shots side by side (3/4, front, side, top), as the floor-4 sheets are."""
    tiles = []
    for view in ("3q", "front", "side", "top"):
        img = bpy.data.images.load(os.path.join(OUT, "%s_%s.png" % (prefix, view)))
        img.scale(tile, tile)
        px = np.empty(tile * tile * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(tile, tile, 4))
    s = np.concatenate(tiles, axis=1)
    out = bpy.data.images.new(prefix + "_sheet", tile * 4, tile, alpha=True)
    out.pixels.foreach_set(s.ravel())
    out.filepath_raw = os.path.join(OUT, prefix + "_sheet.png")
    out.file_format = "PNG"
    out.save()


def lowball(name, size, loc, mat, segments=10, rings=7, rot=(0, 0, 0)):
    """A ball with fewer faces than gunkit's."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=loc, rotation=rot, segments=segments, ring_count=rings)
    obj = bpy.context.object
    obj.name = name
    obj.scale = [v / 2 for v in size]
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def turn_to(d):
    """The rotation that points a cone's +Z along d."""
    return Vector((0, 0, 1)).rotation_difference(Vector(d)).to_euler()


CANE = mottled("Cane", srgb(158, 78, 52), srgb(110, 52, 36), scale=8, rough=0.55)
TANGLE = mottled("Tangle", srgb(78, 64, 40), srgb(44, 38, 26), scale=14, rough=0.8)
THORN = material("Thorn", srgb(232, 214, 176), rough=0.4)
LEAF = mottled("BrambleLeaf", srgb(96, 140, 66), srgb(60, 96, 44), scale=8, rough=0.6)
MOSS = mottled("Moss", srgb(128, 168, 82), srgb(80, 118, 52), scale=18, rough=0.9)
NOSE = mottled("Nose", srgb(176, 116, 104), srgb(130, 82, 74), scale=6, rough=0.4)
TUSK = material("Tusk", srgb(244, 236, 214), rough=0.35)
EYE = material("Ember", srgb(255, 150, 70), rough=0.3, glow=4.0)
ROOT = mottled("Root", srgb(110, 80, 54), srgb(74, 52, 36), scale=8, rough=0.7)
HOOF = material("Hoof", srgb(34, 26, 22), rough=0.4)

C = Vector((0, 0.15, 2.3))  # the middle of the bramble ball
RX, RY, RZ = 1.8, 2.25, 1.6  # ...and its half-sizes


def on_ball(d, out=0.0):
    """The point on the ball's surface in direction d, pushed out by out."""
    d = Vector(d).normalized()
    k = 1 / math.sqrt((d.x / RX) ** 2 + (d.y / RY) ** 2 + (d.z / RZ) ** 2)
    return C + d * (k + out)


# Body: a dark tangle wound round with bramble canes, bristling with thorns, a few leaves ------------------------
lowball("Tangle", (RX * 2, RY * 2, RZ * 2), tuple(C), TANGLE, segments=16, rings=10)
rng = random.Random(7)
for k in range(10):
    # (Each cane: a loop most of the way round the ball on a tilted great circle, standing off it, since a smooth
    # curve through points on the ball cuts inside it between them.)
    axis = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    a0 = rng.uniform(0, 2 * math.pi)
    pts = [tuple(on_ball(u * math.cos(a0 + t * 4.8 / 8) + v * math.sin(a0 + t * 4.8 / 8), 0.2 + 0.08 * math.sin(t * 2.1 + k)))
           for t in range(9)]
    tube("Cane", pts, 0.16, CANE, taper=0.5, smooth=2, round_=1)
golden = math.pi * (3 - math.sqrt(5))
N = 64
for k in range(N):
    z = 1 - 2 * (k + 0.5) / N
    if z < -0.5:
        continue  # (none underneath, among the legs)
    r = math.sqrt(1 - z * z)
    d = Vector((math.cos(golden * k) * r, math.sin(golden * k) * r, z))
    if d.y < -0.75 and z < 0.4:
        continue  # (none where the snout comes out)
    d2 = (d + Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2) + 0.25, rng.uniform(-0.1, 0.2)))).normalized()
    length = rng.uniform(0.45, 0.75)
    cone("Thorn", 0.11, length, tuple(on_ball(d, length * 0.4)), THORN, rot=turn_to(d2), verts=5)
for k in range(9):
    a = rng.uniform(0, 2 * math.pi)
    d = Vector((math.cos(a), math.sin(a), rng.uniform(-0.2, 0.7)))
    lowball("Leaf", (0.6, 0.9, 0.16), tuple(on_ball(d, 0.12)), LEAF, segments=6, rings=4, rot=turn_to(d))
tag("Body")

# Head: the mossy snout pushing out of the front, a broad nose disc, thorn tusks curving up, leafy ears, ember eyes --
HEAD = Vector((0, -2.25, 1.95))
lowball("Snout", (1.9, 2.0, 1.55), tuple(HEAD), MOSS, segments=14, rings=9)
lowball("Muzzle", (1.3, 1.1, 1.05), tuple(HEAD + Vector((0, -0.8, -0.15))), MOSS, segments=12, rings=8)
cyl("Nose", 0.5, 0.22, tuple(HEAD + Vector((0, -1.35, -0.12))), NOSE, rot=(math.pi / 2, 0, 0), verts=14)
for sx in (-1, 1):
    ball("Nostril", (0.16, 0.08, 0.22), tuple(HEAD + Vector((sx * 0.18, -1.47, -0.12))), HOOF)
    tube("Tusk", [tuple(HEAD + Vector((sx * 0.45, -0.95, -0.4))), tuple(HEAD + Vector((sx * 0.7, -1.25, -0.1))),
                  tuple(HEAD + Vector((sx * 0.72, -1.3, 0.45)))], 0.12, TUSK, taper=0.15, smooth=4, round_=1)
    lowball("Eye", (0.24, 0.16, 0.2), tuple(HEAD + Vector((sx * 0.5, -0.62, 0.42))), EYE, segments=8, rings=5)
    lowball("Brow", (0.5, 0.25, 0.18), tuple(HEAD + Vector((sx * 0.5, -0.55, 0.6))), MOSS, segments=8, rings=5)
    lowball("Ear", (0.5, 0.18, 0.95), tuple(HEAD + Vector((sx * 0.75, 0.15, 0.85))), LEAF, segments=8, rings=5,
            rot=(math.radians(-30), sx * math.radians(35), 0))
tag("Head", joint=tuple(HEAD + Vector((0, 0.7, 0))), role="head")


# Legs: four short knobbly root legs with dark split hooves -------------------------------------------------------
def leg(name, sx, sy, role):
    hip = (sx * 1.05, sy * 1.2 + 0.15, 1.25)
    tube(name, [hip, (sx * 1.15, sy * 1.25 + 0.1, 0.7), (sx * 1.12, sy * 1.25 + 0.05, 0.25)], 0.34, ROOT, taper=0.8, smooth=3, round_=1)
    cyl(name + "Hoof", 0.33, 0.28, (sx * 1.12, sy * 1.25 + 0.0, 0.14), HOOF, rot=(0, 0, 0), verts=10)
    tag(name, joint=hip, role=role)


leg("FrontLeftLeg", -1, -1, "leftLeg")
leg("BackRightLeg", 1, 1, "leftLeg")
leg("FrontRightLeg", 1, -1, "rightLeg")
leg("BackLeftLeg", -1, 1, "rightLeg")

tri_counts()
showcase("thornback", (0, -0.5, 2.0), 6.6)
sheet("thornback")
save("thornback")
