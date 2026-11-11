# The Thistle, built in Blender from code: a dandelion clock that walks. A round white seed puff (what the camera above
# sees: a white ball of star-shaped seed-umbrellas over soft fluff) sits on a short green neck over a little green bud with curled-back
# sepals and two black eyes, and the whole thing stands on four spindly stalk legs.
# Pieces (export_pieces.py): Puff (the seed head, role "head": it nods; it is also the piece to shake when it
# trembles before a puff), Body (bud, neck, sepals, eyes), and four legs: FrontLeftLeg and BackRightLeg (role
# "leftLeg"), FrontRightLeg and BackLeftLeg (role "rightLeg"), so they step in diagonal pairs.
# Feet at z 0, facing -Y, about 3.8 studs tall.
# Run: blender -b --factory-startup -P art/blender/thistle.py -- <out dir>
import math
import os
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


def lowball(name, size, loc, mat, segments=8, rings=6):
    """A ball with fewer faces than gunkit's (for eyes and feet this small)."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=loc, segments=segments, ring_count=rings)
    obj = bpy.context.object
    obj.name = name
    obj.scale = [v / 2 for v in size]
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def star(name, centre, d, r_out, r_in, mat, points=6, cup=0.08, twist=0.0):
    """A seed's feathery umbrella: a flat star of points rays, facing d, its tips lifted cup outward."""
    import bmesh
    d = Vector(d).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    c = Vector(centre)
    bm = bmesh.new()
    mid = bm.verts.new(c)
    rim = []
    for k in range(points * 2):
        a = twist + math.pi * k / points
        r = r_out if k % 2 == 0 else r_in
        rim.append(bm.verts.new(c + (u * math.cos(a) + v * math.sin(a)) * r + d * (cup if k % 2 == 0 else cup * 0.3)))
    for k in range(points * 2):
        f = bm.faces.new((mid, rim[k], rim[(k + 1) % (points * 2)]))
        f.normal_update()
        if f.normal.dot(d) < 0:
            f.normal_flip()
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return finish(obj, mat)


def turn_to(d):
    """The rotation that points a cone or cylinder's +Z along d."""
    return Vector((0, 0, 1)).rotation_difference(Vector(d)).to_euler()


SEED = mottled("Seed", srgb(252, 252, 248), srgb(226, 228, 222), scale=10, rough=0.7)
FLUFF = mottled("Fluff", srgb(232, 234, 228), srgb(200, 204, 196), scale=14, rough=0.8)
GREEN = mottled("Stalk", srgb(130, 176, 92), srgb(92, 136, 64), scale=10, rough=0.6)
GREEN_DARK = material("Sepal", srgb(84, 124, 60), rough=0.6)
EYE = material("Eye", srgb(18, 16, 20), rough=0.15)
GLINT = material("Glint", srgb(255, 255, 255), rough=0.2, glow=1.5)

BODY_Z, PUFF_Z, PUFF_R = 1.45, 2.55, 1.25

# Puff: a soft white ball of fluff, covered all over in seeds' star-shaped feathery umbrellas ---------------------
ball("Fluff", (2.1, 2.1, 2.1), (0, 0, PUFF_Z), FLUFF)
N = 130
golden = math.pi * (3 - math.sqrt(5))
for k in range(N):
    z = 1 - 2 * (k + 0.5) / N
    if z < -0.6:
        continue  # (none underneath, where the neck comes in)
    r = math.sqrt(1 - z * z)
    d = Vector((math.cos(golden * k) * r, math.sin(golden * k) * r, z))
    c = Vector((0, 0, PUFF_Z))
    star("Umbrella", tuple(c + d * (PUFF_R - 0.1)), d, 0.3, 0.09, SEED, twist=k * 0.7)
tag("Puff", joint=(0, 0, PUFF_Z - 0.6), role="head")

# Body: a little green bud with sepals curled back, a short neck up into the puff, two black eyes ----------------
ball("Bud", (0.9, 0.9, 0.7), (0, 0, BODY_Z), GREEN)
cyl("Neck", 0.16, 0.9, (0, 0, (BODY_Z + PUFF_Z) / 2 - 0.15), GREEN, rot=(0, 0, 0), verts=10)
for k in range(7):
    a = 2 * math.pi * k / 7 + 0.3
    d = Vector((math.cos(a), math.sin(a), -0.7)).normalized()
    cone("Sepal", 0.1, 0.5, (math.cos(a) * 0.45, math.sin(a) * 0.45, BODY_Z - 0.15), GREEN_DARK, rot=turn_to(d), verts=5)
for sx in (-1, 1):
    lowball("Eye", (0.17, 0.12, 0.2), (sx * 0.17, -0.4, BODY_Z + 0.08), EYE, segments=10, rings=7)
    lowball("Glint", (0.05, 0.03, 0.05), (sx * 0.17 + 0.03, -0.46, BODY_Z + 0.13), GLINT, segments=6, rings=4)
tag("Body")


# Legs: four spindly stalks bending out from under the bud, with a small root-foot ------------------------------
def leg(name, sx, sy, role):
    hip = (sx * 0.22, sy * 0.22, BODY_Z - 0.15)
    tube(name, [hip, (sx * 0.62, sy * 0.62, BODY_Z - 0.2), (sx * 0.85, sy * 0.85, 0.6), (sx * 0.88, sy * 0.88, 0.05)], 0.065, GREEN,
         taper=0.7, smooth=4, round_=1)
    lowball(name + "Foot", (0.22, 0.22, 0.12), (sx * 0.88, sy * 0.88, 0.05), GREEN_DARK)
    tag(name, joint=hip, role=role)


leg("FrontLeftLeg", -1, -1, "leftLeg")
leg("BackRightLeg", 1, 1, "leftLeg")
leg("FrontRightLeg", 1, -1, "rightLeg")
leg("BackLeftLeg", -1, 1, "rightLeg")

tri_counts()
showcase("thistle", (0, 0, 1.9), 4.4)
sheet("thistle")
save("thistle")
