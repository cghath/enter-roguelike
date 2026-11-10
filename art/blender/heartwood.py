# The Heartwood, the Dawnlit Garden's final boss, built in Blender from code: a vast white-barked tree that never
# moves. A face is worn into the front of its trunk (hollow eyes with a faint violet light, a knot of a nose, a
# gaping mouth); roots spread out across the terrace; six branches spread from the top of the trunk and carry a ring
# of pale rose blossom. The middle of the ring is left open, so the camera above looks straight down into the top of
# the trunk: there a violet soul-heart sits in a hollow, closed in by four bark shutters that meet like a bud. When
# the heart opens, each shutter swings outward on its hinge and the heart shows to the sky.
# Pieces (export_pieces.py): Trunk (trunk, face, bark ridges, roots, branches, the dark hollow), Canopy (the
# blossom), Heart (glows), Eyes (the faint glow in the face's eye hollows), ShutterFront/ShutterRight/ShutterBack/
# ShutterLeft (role "shutter": each turns about a level hinge at its foot, the line through its joint at right angles
# to the way it faces; a positive turn of about 110 degrees swings its top outward and opens it). Ground at z 0,
# face toward -Y, about 15 studs tall and 23 across the roots.
# Run: blender -b --factory-startup -P art/blender/heartwood.py -- <out dir>
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunkit  # noqa: E402
from gunkit import *  # noqa: E402,F403


# Helpers kept in this script (gunkit is shared and is left as it is) ------------------------------------------
def icoball(name, r, loc, mat, subdiv=1, lump=0.0, seed=0, scale=(1, 1, 1)):
    """A low ball (a blossom clump) with an optional lumpy surface."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=r, location=loc)
    obj = bpy.context.object
    obj.name = name
    rng = random.Random(seed)
    for v in obj.data.vertices:
        v.co *= 1 + rng.uniform(-lump, lump)
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def revolve(name, profile, mat, steps=32):
    """A one-sided surface turned about the up axis: profile is (radius, height) points, and its outside faces the
    way the profile's left side does when walking it in order (up the outside, then down into a cup)."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        rings.append([bm.verts.new((r * math.cos(2 * math.pi * j / steps), r * math.sin(2 * math.pi * j / steps), z)) for j in range(steps)])
    for a, b in zip(rings, rings[1:]):
        for j in range(steps):
            bm.faces.new((a[j], a[(j + 1) % steps], b[(j + 1) % steps], b[j]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return finish(obj, mat)


def dome_quarter(name, centre, r, thick, a_mid, half, mat, steps_a=8, steps_p=8):
    """One bark shutter: the quarter of a dome (centre, radius r) round the direction a_mid, half its width either
    side, from the top down to the level of the centre, thick inward."""
    bm = bmesh.new()
    c = Vector(centre)
    outer, inner = [], []
    for i in range(steps_p + 1):
        p = 0.0001 + (math.pi / 2) * i / steps_p
        ro, ri = [], []
        for j in range(steps_a + 1):
            a = a_mid - half + 2 * half * j / steps_a
            d = Vector((math.sin(p) * math.cos(a), math.sin(p) * math.sin(a), math.cos(p)))
            ro.append(bm.verts.new(c + d * r))
            ri.append(bm.verts.new(c + d * (r - thick)))
        outer.append(ro)
        inner.append(ri)
    for i in range(steps_p):
        for j in range(steps_a):
            bm.faces.new((outer[i][j], outer[i + 1][j], outer[i + 1][j + 1], outer[i][j + 1]))
            bm.faces.new((inner[i][j], inner[i][j + 1], inner[i + 1][j + 1], inner[i + 1][j]))
    for i in range(steps_p):
        for j in (0, steps_a):
            bm.faces.new((outer[i][j], inner[i][j], inner[i + 1][j], outer[i + 1][j]))
    for j in range(steps_a):
        bm.faces.new((outer[steps_p][j], outer[steps_p][j + 1], inner[steps_p][j + 1], inner[steps_p][j]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return finish(obj, mat)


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


def sheet(prefix, views=("3q", "front", "side", "top"), tile=450):
    """Showcase shots side by side (3/4, front, side, top), as the floor-4 sheets are."""
    tiles = []
    for view in views:
        img = bpy.data.images.load(os.path.join(OUT, "%s_%s.png" % (prefix, view)))
        img.scale(tile, tile)
        px = np.empty(tile * tile * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(tile, tile, 4))
    s = np.concatenate(tiles, axis=1)
    out = bpy.data.images.new(prefix + "_sheet", tile * len(views), tile, alpha=True)
    out.pixels.foreach_set(s.ravel())
    out.filepath_raw = os.path.join(OUT, prefix + "_sheet.png")
    out.file_format = "PNG"
    out.save()


def far_lights(k):
    """gunkit's studio puts its lamps a few studs from the middle, which is inside a model this big: this moves them
    k times further out (and brighter to match) for this script's showcase."""
    base = gunkit.studio

    def studio(target=(0, 0, 0)):
        base(target=target)
        t = Vector(target)
        for o in scene.objects:
            if o.type == "LIGHT" and o.data.type == "AREA":
                o.location = t + Vector(o.location) * k
                o.data.energy *= k * k
                o.data.size *= k
                o.rotation_euler = (t - o.location).to_track_quat("-Z", "Y").to_euler()

    gunkit.studio = studio


BARK = mottled("Bark", srgb(238, 234, 222), srgb(196, 190, 178), scale=7, rough=0.7)
BARK_GREY = mottled("BarkGrey", srgb(184, 178, 168), srgb(140, 134, 126), scale=9, rough=0.75)
HOLLOW = material("Hollow", srgb(46, 24, 66), rough=0.9)
BLOSSOM = mottled("Blossom", srgb(252, 228, 234), srgb(236, 176, 196), scale=5, rough=0.6)
ROSE = mottled("Rose", srgb(240, 170, 190), srgb(214, 120, 152), scale=5, rough=0.6)
HEART = material("Heart", srgb(176, 84, 255), rough=0.3, glow=1.6)
EYE = material("EyeGlow", srgb(186, 130, 255), rough=0.3, glow=3.0)

TOP = 8.3  # the middle of the bud of shutters
BUD = 2.55  # ...and its radius
PROFILE = [(4.4, -0.2), (3.5, 0.4), (2.85, 1.2), (2.45, 2.5), (2.3, 4.5), (2.35, 6.2), (2.6, 7.4), (2.9, 8.05),
           (2.98, 8.35), (2.75, 8.55), (2.45, 8.35), (2.2, 7.8), (1.4, 7.25), (0.02, 7.1)]


def trunk_r(z):
    """The trunk's radius at height z (up its outside)."""
    for (r0, z0), (r1, z1) in zip(PROFILE, PROFILE[1:]):
        if z0 <= z <= z1:
            return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return PROFILE[0][0]


# Trunk: the white trunk with a cup in its top, the dark hollow, bark ridges, the face, roots and branches ----------
revolve("Trunk", PROFILE, BARK, steps=32)
cyl("Hollow", 2.25, 0.1, (0, 0, 7.55), HOLLOW, rot=(0, 0, 0), verts=24)
# (Ridges of grey bark twisting up the trunk, leaving the face clear.)
for k in range(11):
    a0 = math.radians(k * 360 / 11 + 8)
    if abs(math.atan2(math.sin(a0 + math.pi / 2), math.cos(a0 + math.pi / 2))) < math.radians(38):
        continue
    pts = []
    for z in (0.5, 1.8, 3.4, 5.0, 6.5, 7.8):
        a = a0 + z * 0.06
        r = trunk_r(z) + 0.04
        pts.append((r * math.cos(a), r * math.sin(a), z))
    tube("Ridge", pts, 0.2, BARK_GREY, taper=0.5, smooth=3, round_=1)
# The face, on the front (-Y): hollow eyes under heavy brows, a knot of a nose, a gaping mouth.
for sx in (-1, 1):
    ball("EyeHollow", (1.0, 0.7, 0.7), (sx * 0.78, -2.12, 5.45), HOLLOW, rot=(0, sx * math.radians(-10), 0))
    tube("Brow", [(sx * 1.45, -1.95, 6.0), (sx * 0.9, -2.3, 6.1), (sx * 0.25, -2.38, 5.8)], 0.22, BARK_GREY, smooth=4, round_=1)
    tube("Cheek", [(sx * 1.4, -1.9, 4.9), (sx * 0.9, -2.3, 4.55), (sx * 0.6, -2.35, 4.0)], 0.16, BARK_GREY, smooth=4, round_=1)
ball("Nose", (0.55, 0.6, 0.95), (0, -2.42, 4.85), BARK_GREY)
ball("Mouth", (1.4, 0.7, 0.65), (0, -2.12, 3.75), HOLLOW)
# Roots spreading across the ground.
rng = random.Random(11)
for k in range(7):
    a = math.radians(k * 360 / 7 + 20) + rng.uniform(-0.15, 0.15)
    w = rng.uniform(-0.12, 0.12)
    pts = []
    for r, z in ((2.2, 1.5), (4.6, 0.75), (7.2, 0.45), (9.6, 0.2), (11.6, -0.1)):
        aa = a + w * r / 4
        pts.append((r * math.cos(aa), r * math.sin(aa), z))
    tube("Root", pts, 0.95, BARK, taper=0.15, smooth=4, round_=1)
# Branches from the rim of the cup, each with a fork.
TIPS = []
for k in range(6):
    a = math.radians(k * 60 + 30)
    u = Vector((math.cos(a), math.sin(a), 0))
    pts = [Vector((0, 0, z)) + u * r for r, z in ((2.4, 7.6), (4.0, 9.5), (6.3, 11.1), (8.8, 11.9))]
    tube("Branch", [tuple(p) for p in pts], 0.62, BARK, taper=0.3, smooth=4, round_=1)
    side = Vector((math.cos(a + 0.42), math.sin(a + 0.42), 0))
    fork = [pts[1] + u * 0.6 + Vector((0, 0, 0.5)), Vector((0, 0, 11.8)) + side * 6.6, Vector((0, 0, 13.0)) + side * 7.8]
    tube("Twig", [tuple(p) for p in fork], 0.34, BARK, taper=0.4, smooth=3, round_=1)
    TIPS.append((pts[3] + Vector((0, 0, 0.4)), 2.1))
    TIPS.append((fork[2] + Vector((0, 0, 0.2)), 1.8))
    TIPS.append((pts[2] + Vector((0, 0, 0.6)), 1.6))
    mid = Vector((math.cos(a + math.radians(30)), math.sin(a + math.radians(30)), 0))
    TIPS.append((Vector((0, 0, 12.2)) + mid * 9.6, 1.8))
tag("Trunk")

# Canopy: clumps of pale rose blossom in a ring, open in the middle over the heart ------------------------------
for k, (p, r) in enumerate(TIPS):
    icoball("Blossom", r, tuple(p), BLOSSOM if k % 3 else ROSE, subdiv=3, lump=0.1, seed=k, scale=(1, 1, 0.8))
# (Smaller sprays between the clumps, so the ring has no holes from above.)
for k in range(12):
    a = math.radians(k * 30 + 12)
    icoball("Spray", 1.1, (math.cos(a) * 7.4, math.sin(a) * 7.4, 12.6 + (k % 2) * 0.5), BLOSSOM, subdiv=2, lump=0.12, seed=40 + k)
tag("Canopy")

# Heart: a violet soul-heart standing in the hollow at the top of the trunk --------------------------------------
blob("Heart", [((-0.75, 0, 8.9), 2.0), ((0.75, 0, 8.9), 2.0), ((0, 0, 7.9), 1.6, (1.0, 0.75, 1.3))], HEART, resolution=0.18)
tag("Heart")

# Eyes: a faint violet light deep in each eye hollow ---------------------------------------------------------
for sx in (-1, 1):
    ball("Eye", (0.36, 0.2, 0.32), (sx * 0.78, -2.38, 5.42), EYE)
tag("Eyes")

# Shutters: four curved bark plates closing over the heart like a bud, each hinged at its foot --------------------
SHUTTERS = []
for name, a in (("ShutterFront", -90), ("ShutterRight", 0), ("ShutterBack", 90), ("ShutterLeft", 180)):
    a = math.radians(a)
    obj = dome_quarter(name, (0, 0, TOP), BUD, 0.28, a, math.radians(44), BARK, steps_a=8, steps_p=7)
    # (A grey seam along the middle of each plate, so the bud reads as four.)
    seam = tube(name + "Seam", [(math.cos(a) * BUD * math.sin(p) * 1.01, math.sin(a) * BUD * math.sin(p) * 1.01, TOP + BUD * math.cos(p) * 1.01)
                                for p in (0.25, 0.7, 1.1, 1.5)], 0.08, BARK_GREY, smooth=3, round_=1)
    hinge = (math.cos(a) * BUD, math.sin(a) * BUD, TOP)
    SHUTTERS.append((tag(name, joint=hinge, role="shutter"), Vector(hinge), a))

tri_counts()
far_lights(3.0)
showcase("heartwood", (0, 0, 6.5), 25)
sheet("heartwood")

# The same tree with its heart open (shutters turned 110 degrees out on their hinges), for the preview only.
for objs, hinge, a in SHUTTERS:
    axis = Vector((-math.sin(a), math.cos(a), 0))
    turn = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(110), 4, axis) @ Matrix.Translation(-hinge)
    for o in objs:
        o["closed"] = [list(r) for r in o.matrix_world]
        o.matrix_world = turn @ o.matrix_world
t = Vector((0, 0, 6.5))
shoot("heartwood_open_top.png", tuple(t + Vector((0, 0, 40))), target=tuple(t + Vector((0, 0.01, 0))))
shoot("heartwood_open_3q.png", tuple(t + Vector((22, -30, 20))), target=tuple(t))
sheet("heartwood_open", views=("3q", "top"))
for objs, hinge, a in SHUTTERS:
    for o in objs:
        o.matrix_world = Matrix(o["closed"])
        del o["closed"]
save("heartwood")
