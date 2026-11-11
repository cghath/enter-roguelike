# The Mourner, built in Blender from code: a veiled stone garden statue. A long robe falls in folds to a mossy hem; a
# veil is drawn down over its head and shoulders; it holds both hands over its face, and tears of light run from under
# its fingers down the front of its robe (what the camera above sees: the veiled head, the two forearms raised in
# front, and the bright streaks on the robe below them).
# Also makes the "asleep" copy for the Mourners' Garden: the same statue with no light in its tears, standing on a
# plinth, as one still piece.
# Pieces (export_pieces.py):
#   mourner: Body (robe, sleeves' tops, moss), Head (veil, hands, forearms and sleeves, role "head": it bows),
#            Tears (the glowing streaks, drops and the pool at its hem, no role: weld it still).
#   mourner_asleep: Statue (everything but the plinth) and Plinth.
# Feet at z 0 (the asleep copy: the plinth's foot at z 0), facing -Y, about 4.2 studs tall (4.8 on its plinth).
# Run: blender -b --factory-startup -P art/blender/mourner.py -- <out dir>
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunkit  # noqa: E402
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


def draped(name, profile, mat, centre=(0, 0), folds=9, depth=0.0, steps=36, lean=0.0):
    """Cloth falling round an upright axis: profile is (radius, height) points from the bottom up; folds ripple
    round it, depth deep (as a share of the radius) at the bottom, fading to none at the top; lean tips it forward
    (toward -Y) by that much per stud up."""
    bm = bmesh.new()
    z0, z1 = profile[0][1], profile[-1][1]
    rings = []
    for r, z in profile:
        k = (z1 - z) / (z1 - z0)
        ring = []
        for j in range(steps):
            a = 2 * math.pi * j / steps
            rr = r * (1 + depth * k * math.sin(folds * a))
            ring.append(bm.verts.new((centre[0] + rr * math.cos(a), centre[1] - lean * (z - z0) + rr * math.sin(a), z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for j in range(steps):
            bm.faces.new((a[j], a[(j + 1) % steps], b[(j + 1) % steps], b[j]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return finish(obj, mat)


STONE = mottled("Stone", srgb(214, 212, 204), srgb(164, 162, 154), scale=7, rough=0.8)
VEIL = mottled("Veil", srgb(236, 234, 228), srgb(196, 194, 188), scale=9, rough=0.75)
MOSS = mottled("Moss", srgb(136, 170, 96), srgb(88, 120, 62), scale=16, rough=0.9)
TEAR = material("Tears", srgb(170, 220, 255), rough=0.2, glow=2.5)
PLINTH = mottled("Plinth", srgb(190, 186, 176), srgb(140, 136, 128), scale=6, rough=0.85)

ROBE = [(1.35, 0.0), (1.3, 0.25), (1.08, 0.9), (0.86, 1.7), (0.72, 2.3), (0.66, 2.65), (0.5, 2.92), (0.001, 3.0)]
VEIL_PROFILE = [(0.92, 2.5), (0.82, 2.75), (0.64, 3.05), (0.56, 3.35), (0.52, 3.7), (0.36, 4.02), (0.001, 4.15)]
HEAD_C = (0, 0.05)  # the veil's middle, seen from above


def robe_front(z, x=0.0):
    """A point on the front of the robe at height z, x across."""
    for (r0, z0), (r1, z1) in zip(ROBE, ROBE[1:]):
        if z0 <= z <= z1:
            r = r0 + (r1 - r0) * (z - z0) / (z1 - z0)
            return Vector((x, -math.sqrt(max(r * r - x * x, 0.01)), z))
    return Vector((x, -ROBE[0][0], z))


def build(asleep):
    # Body: the robe in folds, a mossy hem ----------------------------------------------------------------------
    draped("Robe", ROBE, STONE, folds=9, depth=0.07)
    for k in range(9):
        a = 2 * math.pi * k / 9 + 0.35
        r = 1.3 + 0.05 * math.sin(k * 2.3)
        lowball("Moss", (0.6, 0.45, 0.28 + 0.1 * (k % 3)), (math.cos(a) * r, math.sin(a) * r, 0.1), MOSS, segments=6, rings=4)
    if not asleep:
        tag("Body")

    # Head: the veil over head and shoulders, both hands held over the face, forearms in wide sleeves -----------------
    draped("VeilCloth", VEIL_PROFILE, VEIL, centre=HEAD_C, folds=7, depth=0.09, lean=0.14)
    for sx in (-1, 1):
        elbow = Vector((sx * 0.78, -0.42, 2.35))
        wrist = Vector((sx * 0.25, -0.62, 3.1))
        tube("Sleeve", [tuple(elbow + Vector((0, 0.15, 0.25))), tuple(elbow), tuple(wrist - Vector((0, 0, 0.12)))], 0.2, STONE,
             radii=[1.0, 1.15, 1.45], smooth=3, round_=1)
        # (Each hand a broad open palm pressed to the face, fingers together, tipped back with the bowed head.)
        tilt = (math.radians(-14), 0, sx * math.radians(-8))
        lowball("Palm", (0.34, 0.2, 0.42), (sx * 0.17, -0.74, 3.36), STONE, rot=tilt)
        box("Fingers", (0.3, 0.13, 0.46), (sx * 0.15, -0.73, 3.72), STONE, bevel=0.06, rot=tilt)
        for f in (-1, 1):
            # (The lines between the fingers, cut into the front.)
            box("FingerLine", (0.012, 0.03, 0.34), (sx * 0.15 + f * 0.075, -0.8, 3.74), PLINTH, rot=tilt)
        lowball("Thumb", (0.11, 0.11, 0.28), (sx * 0.33, -0.68, 3.3), STONE, segments=6, rings=4, rot=(0, sx * math.radians(30), 0))
    if not asleep:
        tag("Head", joint=(0, -0.05, 2.9), role="head")

    # Tears: streaks of light from under the hands down the front of the robe, and drops along them ----------------
    for sx in (-1, 1):
        pts = [Vector((sx * 0.14, -0.8, 3.18)), Vector((sx * 0.17, -0.72, 2.9))]
        for z, x in ((2.5, 0.2), (1.9, 0.24), (1.3, 0.3), (0.75, 0.33)):
            pts.append(robe_front(z, sx * x) + Vector((0, -0.04, 0)))
        tube("Streak", [tuple(p) for p in pts], 0.065, STONE if asleep else TEAR, taper=0.5, smooth=3, round_=1)
        for k, z in enumerate((2.2, 1.55)):
            lowball("Drop", (0.13, 0.1, 0.2), tuple(robe_front(z, sx * (0.22 + k * 0.05)) + Vector((0, -0.07, 0))), STONE if asleep else TEAR,
                    segments=6, rings=4)
    # (Where they fall, a small pool of light at the front of its hem: the tears from straight above.)
    if not asleep:
        lowball("Pool", (1.0, 0.55, 0.06), (0, -1.42, 0.03), TEAR, segments=12, rings=4)
    if asleep:
        tag("Statue", offset=(0, 0, 0.6))
        box("Plinth", (2.9, 2.9, 0.6), (0, 0, 0.3), PLINTH, bevel=0.06)
        box("PlinthCap", (3.1, 3.1, 0.12), (0, 0, 0.56), PLINTH, bevel=0.03)
        box("PlinthFoot", (3.1, 3.1, 0.12), (0, 0, 0.06), PLINTH, bevel=0.03)
        tag("Plinth")
    else:
        tag("Tears")


build(asleep=False)
tri_counts()
showcase("mourner", (0, -0.2, 2.1), 5.0)
sheet("mourner")
save("mourner")

# The asleep copy: a fresh scene (same materials) and its own .blend, renders and export.
for obj in list(bpy.data.objects):
    bpy.data.objects.remove(obj)
parts.clear()
gunkit._tagged[0] = 0
build(asleep=True)
tri_counts()
showcase("mourner_asleep", (0, -0.2, 2.5), 5.6)
sheet("mourner_asleep")
save("mourner_asleep")
