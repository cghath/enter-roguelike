# What floor 5's (the Dawnlit Garden's) Blender scripts share, on top of gunkit: the garden's palette (pale green,
# white and rose, pale stone, white bark), leafy lumps for hedges, flowers, flat Cinzel lettering, and a daylight
# preview. Imported by garden_kit.py and garden_props.py (`from garden_common import *`, after gunkit).
# Axes and conventions are gunkit's and clockwork_kit.py's: +Z up, a piece's front is -Y (Roblox's -Z), sizes in studs.
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

from gunkit import ball, box, cone, cyl, finish, material, mottled, prism, scene, shoot, srgb, studio, tube  # noqa: F401

HERE = os.path.dirname(os.path.abspath(__file__))
# Cinzel (SIL Open Font License: art/fonts/cinzel/OFL.txt), the only font used.
FONT_PATH = os.path.join(HERE, "..", "fonts", "cinzel", "Cinzel[wght].ttf")

# The palette ---------------------------------------------------------------------------------------------------
LEAF = mottled("GardenLeaf", srgb(124, 168, 96), srgb(70, 112, 58), scale=7, rough=0.7)
LEAF_DEEP = mottled("GardenLeafDeep", srgb(84, 128, 70), srgb(48, 84, 44), scale=9, rough=0.7)
LEAF_PALE = mottled("GardenLeafPale", srgb(176, 206, 140), srgb(126, 166, 102), scale=8, rough=0.7)
STONE = mottled("PaleStone", srgb(232, 226, 210), srgb(196, 188, 170), scale=4, rough=0.8)
STONE_DARK = mottled("StoneShade", srgb(186, 178, 160), srgb(150, 142, 126), scale=5, rough=0.85)
MOSS = mottled("Moss", srgb(140, 170, 92), srgb(96, 128, 66), scale=12, rough=0.9)
ROSE_WHITE = material("RoseWhite", srgb(250, 246, 240), rough=0.5)
ROSE_PINK = material("RosePink", srgb(238, 162, 176), rough=0.5)
ROSE_HEART = material("RoseHeart", srgb(250, 214, 140), rough=0.5)
BARK = mottled("WhiteBark", srgb(236, 230, 218), srgb(184, 176, 162), scale=6, rough=0.7)
IRON_WHITE = mottled("WhiteIron", srgb(236, 238, 232), srgb(204, 208, 200), scale=10, rough=0.4)
GLASS = material("GlassPane", srgb(196, 228, 222), rough=0.1)
BRASS = mottled("GardenBrass", srgb(220, 176, 96), srgb(166, 120, 58), scale=8, rough=0.35)
BRONZE = mottled("GardenBronze", srgb(184, 132, 76), srgb(126, 86, 48), scale=5, rough=0.4)
BRONZE_DARK = material("BronzeDark", srgb(92, 62, 38), rough=0.5, metal=0.8)
VERDIGRIS = mottled("Verdigris", srgb(126, 186, 160), srgb(84, 140, 118), scale=6, rough=0.6)
SOIL = mottled("Soil", srgb(104, 78, 56), srgb(70, 50, 36), scale=10, rough=0.95)
WOOD_PALE = material("PaleWood", srgb(204, 178, 138), rough=0.55, grain=True)
WOOD = material("GardenWood", srgb(140, 100, 66), rough=0.55, grain=True)
SLATE = mottled("Slate", srgb(70, 78, 82), srgb(50, 56, 60), scale=8, rough=0.8)
CHALK = material("Chalk", srgb(240, 240, 232), rough=0.9)
PAPER = mottled("Paper", srgb(244, 236, 214), srgb(222, 210, 182), scale=6, rough=0.8)
INK = material("GardenInk", srgb(40, 34, 30), rough=0.7)
WATER = material("Water", srgb(150, 206, 214), rough=0.05, glow=0.4)
SOULLIGHT = material("SoulLight", srgb(210, 240, 255), rough=0.2, glow=3.0)
LAMPLIGHT = material("Lamplight", srgb(255, 236, 190), rough=0.2, glow=3.0)
DEAD = mottled("Wilted", srgb(150, 128, 92), srgb(104, 86, 62), scale=9, rough=0.9)
DEAD_PETAL = material("WiltedPetal", srgb(186, 164, 140), rough=0.8)


# Shapes --------------------------------------------------------------------------------------------------------
def lump(name, size, loc, mat, seed=0, jitter=0.12, subdiv=1):
    """A leafy lump: a rough low ball (80 triangles at subdiv 1), size (x, y, z) across, its surface pushed in and out
    a little so a row of them reads as clipped foliage, not as beads."""
    bpy.ops.mesh.primitive_ico_sphere_add(radius=1, subdivisions=subdiv, location=loc)
    obj = bpy.context.object
    obj.name = name
    rng = random.Random(seed)
    for v in obj.data.vertices:
        v.co *= 1 + rng.uniform(-jitter, jitter)
    obj.scale = [s / 2 for s in size]
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def low_ball(name, size, loc, mat, seg=12, rings=7, rot=(0, 0, 0)):
    """gunkit.ball with fewer faces (12 x 7 is half its triangles), for small or many balls."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=loc, rotation=rot, segments=seg, ring_count=rings)
    obj = bpy.context.object
    obj.name = name
    obj.scale = [s / 2 for s in size]
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def hedge_box(name, size, loc, mat=None, seed=1, lumps=True, bevel=None):
    """A clipped hedge: a box with soft edges (size across, loc its middle), and leafy lumps bulging out of its top and
    sides so it doesn't read as a green brick."""
    mat = mat or LEAF
    sx, sy, sz = size
    b = min(sx, sy, sz)
    core = box(name, (sx * 0.96, sy * 0.96, sz * 0.96), loc, mat, bevel=bevel if bevel is not None else b * 0.18, segments=2)
    if not lumps:
        return [core]
    out = [core]
    rng = random.Random(seed)
    x0, y0, z0 = loc
    # (Along the top: a row, two if it's deep. Down the long sides: a scatter.)
    nx = max(1, round(sx / (b * 0.9)))
    rows = [0.0] if sy < 2.6 else [-0.25, 0.25]
    for k in range(nx):
        for r in rows:
            x = x0 - sx / 2 + sx * (k + 0.5) / nx + rng.uniform(-0.1, 0.1) * b
            d = b * rng.uniform(0.55, 0.7)
            out.append(lump(name + "Top", (min(sx / nx * 1.1, d * 1.3), min(sy * (0.9 if r == 0 else 0.55), d * 1.3), d * 0.5), (x, y0 + r * sy, z0 + sz / 2 - d * 0.1), mat, seed=rng.randint(0, 999)))
    for side in (-1, 1):
        for k in range(nx * 2):
            x = x0 - sx / 2 + sx * (k + 0.5) / (nx * 2) + rng.uniform(-0.1, 0.1) * b
            z = z0 + (0.22 if k % 2 else -0.12) * sz + rng.uniform(-0.08, 0.08) * sz
            d = b * rng.uniform(0.32, 0.42)
            out.append(lump(name + "Side", (d * 1.5, d * 0.45, d * 1.2), (x, y0 + side * sy * 0.47, z), mat, seed=rng.randint(0, 999)))
    return out


def rose(name, r, loc, mat, heart=None, tilt=(0, 0, 0)):
    """A rose seen from above: a ring of five cupped petals round a closed bud and a little heart (about 140
    triangles), r across."""
    out = []
    place = Matrix.Translation(Vector(loc)) @ Matrix.Rotation(tilt[0], 4, "X") @ Matrix.Rotation(tilt[1], 4, "Y")
    for ring, (n, rr, z, s) in enumerate(((5, 0.3, 0.0, 0.42), (1, 0.0, 0.1, 0.36))):
        for k in range(n):
            a = 2 * math.pi * (k + ring * 0.5) / n
            bpy.ops.mesh.primitive_ico_sphere_add(radius=1, subdivisions=1)
            p = bpy.context.object
            p.name = name + "Petal"
            p.scale = (r * s, r * s * 0.8, r * 0.22)
            bpy.ops.object.transform_apply(scale=True)
            p.data.transform(Matrix.Translation((r * rr * math.cos(a), r * rr * math.sin(a), r * z)) @ Matrix.Rotation(a, 4, "Z"))
            p.data.transform(place)
            out.append(finish(p, mat))
    if heart:
        bpy.ops.mesh.primitive_ico_sphere_add(radius=r * 0.12, subdivisions=1)
        h = bpy.context.object
        h.name = name + "Heart"
        h.data.transform(place @ Matrix.Translation((0, 0, r * 0.16)))
        out.append(finish(h, heart))
    return out


def leaf_blade(name, length, width, loc, mat, angle=0.0, droop=0.0, thick=0.03, roll=0.0):
    """A flat leaf lying out from loc along angle (about Z), length long, drooping its tip by droop; roll turns it
    about its own length first (a quarter turn stands it on edge)."""
    pts = []
    for k in range(7):
        t = k / 6
        pts.append((length * t, width * 0.5 * math.sin(math.pi * t) ** 0.8))
    pts += [(length * (k / 6), -width * 0.5 * math.sin(math.pi * k / 6) ** 0.8) for k in range(5, 0, -1)]
    obj = prism(name, pts, -thick / 2, thick / 2, mat)
    obj.data.transform(Matrix.Rotation(roll, 4, "X"))
    obj.data.transform(Matrix.Rotation(droop, 4, "Y"))
    obj.data.transform(Matrix.Translation(Vector(loc)) @ Matrix.Rotation(angle, 4, "Z"))
    return obj


def turned(name, profile, mat, loc=(0, 0, 0), steps=12):
    """A solid turned shape (a baluster, a basin): profile is (radius, height) from bottom to top, closed at both
    ends, steps round. Unlike gunkit.lathe it has no shell, so it's half the triangles."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        rings.append([bm.verts.new((max(r, 0.0001) * math.cos(2 * math.pi * k / steps), max(r, 0.0001) * math.sin(2 * math.pi * k / steps), z)) for k in range(steps)])
    for a, b in zip(rings, rings[1:]):
        for k in range(steps):
            bm.faces.new((a[k], a[(k + 1) % steps], b[(k + 1) % steps], b[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    scene.collection.objects.link(obj)
    return finish(obj, mat)


# Flat lettering in Cinzel (after lobby_signs.flat_text: the letters filled flat, then raised a little) ------------
_font = [None]


def font():
    if _font[0] is None:
        _font[0] = bpy.data.fonts.load(FONT_PATH)
    return _font[0]


def letter_mesh(name, text, height, mat, depth=0.06, res=1, bold=0.0, walls=True):
    """One line of capitals lying flat, reading from above (+Y up the page), capitals height tall, centred on the
    origin, raised depth (top face and walls, no bottom). res: curve steps (1 keeps a long line light)."""
    curve = bpy.data.curves.new(name, "FONT")
    curve.body = text
    curve.font = font()
    curve.size = 1
    curve.space_character = 1.06
    curve.align_x = "CENTER"
    curve.resolution_u = res
    curve.offset = bold
    obj = bpy.data.objects.new(name, curve)
    scene.collection.objects.link(obj)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(obj, do_unlink=True)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    ys = [v.co.y for v in bm.verts]
    xs = [v.co.x for v in bm.verts]
    y0, y1 = min(ys), max(ys)
    k = height / (y1 - y0)
    for v in bm.verts:
        v.co = Vector(((v.co.x - (min(xs) + max(xs)) / 2) * k, (v.co.y - (y0 + y1) / 2) * k, 0))
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    # Walls round the outline, up to depth (or, walls=False, just the top face, inlaid flush: half the triangles).
    if walls:
        edges = [e for e in bm.edges if len(e.link_faces) == 1]
        top = bmesh.ops.extrude_edge_only(bm, edges=edges)
        for v in [g for g in top["geom"] if isinstance(g, bmesh.types.BMVert)]:
            v.co.z = -depth
    for v in bm.verts:
        v.co.z += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    width = (max(xs) - min(xs)) * k
    out = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(out)
    return finish(out, mat, smooth=False), width


def ring_text(name, text, radius, height, mat, z, depth=0.06, start=None, gap=1.0, walls=True):
    """Capitals set round a circle, lying flat, their tops outward, reading clockwise as seen from above in Roblox
    (made in Blender's top view: the piece is turned half round afterwards). Each letter is its own little mesh."""
    out = []
    widths = []
    letters = []
    for ch in text:
        if ch == " ":
            letters.append(None)
            widths.append(height * 0.45 * gap)
            continue
        obj, w = letter_mesh(name, ch, height, mat, depth=depth, walls=walls)
        letters.append(obj)
        widths.append(w + height * 0.18 * gap)
    total = sum(widths)
    # (Arc length to angle; the line is centred on the top of the ring, +Y.)
    a = math.pi / 2 + (total / radius) / 2 if start is None else start
    for obj, w in zip(letters, widths):
        mid = a - (w / 2) / radius
        if obj is not None:
            obj.data.transform(Matrix.Translation((radius * math.cos(mid), radius * math.sin(mid), z)) @ Matrix.Rotation(mid - math.pi / 2, 4, "Z"))
            out.append(obj)
        a -= w / radius
    return out


# The daylight preview --------------------------------------------------------------------------------------------
def daylight(target, sky=(150, 170, 178)):
    """The studio's lamps, a strong low sun and a pale sky, for a floor that's the only one in daylight."""
    studio(target=target)
    world = scene.world
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb(*sky), 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy = 4.0
    sun.color = (1, 0.96, 0.88)
    sun_obj = bpy.data.objects.new("Sun", sun)
    sun_obj.rotation_euler = (math.radians(40), math.radians(10), math.radians(30))
    scene.collection.objects.link(sun_obj)
    cam = scene.camera
    cam.data.type = "ORTHO"
    try:
        scene.view_settings.view_transform = "Standard"
    except TypeError:
        pass


def shoot_roblox_top(name, centre, height=60):
    """Straight down, turned so the picture is what Roblox's camera sees: Roblox's north (-Z, Blender's -Y) at the
    top, Roblox's +X (Blender's -X) to the right."""
    cam = scene.camera
    cam.location = (centre[0], centre[1], height)
    cam.rotation_euler = (0, 0, math.pi)
    import gunkit
    scene.render.filepath = os.path.join(gunkit.OUT, name)
    bpy.ops.render.render(write_still=True)


def bake_transforms():
    """Every part's place baked into its mesh, so each sits at the origin. (export_gun.py joins the parts into the
    first one and measures the grip from the vertices, so a first part that isn't at the origin would shift it.)"""
    import gunkit
    bpy.context.view_layer.update()
    for o in gunkit.parts:
        if o.name in bpy.data.objects and o.type == "MESH":
            o.data.transform(o.matrix_world)
            o.matrix_world = Matrix.Identity(4)
