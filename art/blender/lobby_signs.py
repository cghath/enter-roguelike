# The lobby's building signs as sculpted letters: each word raised off the wall with bevelled edges, on a dark outline
# so it reads against the stone. One sign is two meshes (<sign>_Letters, <sign>_Outline). Builders/Signs.lua puts them up.
# Made standing, facing -Y (Roblox's -Z), middle at the origin, in studs.
# Run: blender -b --factory-startup -P art/blender/lobby_signs.py -- <out dir> [--export]
# Without --export: renders signs.png.
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
EXPORT = "--export" in ARGS
HERE = os.path.dirname(os.path.abspath(__file__))
# Cinzel (SIL Open Font License: art/fonts/cinzel/OFL.txt). Blender only reads its lightest weight, so BOLD thickens it.
FONT = os.path.join(HERE, "..", "fonts", "cinzel", "Cinzel[wght].ttf")
BOLD = 0.02
os.makedirs(OUT, exist_ok=True)

DEPTH, BEVEL = 0.2, 0.05
# name: lines of (text, width in studs, height of the capitals at most)
SIGNS = {
    "SignSouls": [("HALL OF SOULS", 10.6, 1.7)],
    "SignArms": [("HALL OF ARMS", 10.6, 1.7)],
    "SignForge": [("SOUL FORGE", 7.0, 1.15), ("UNLOCK GUNS WITH SOULS", 6.4, 0.42)],
    "SignRange": [("FIRING RANGE", 9.4, 1.4), ("TRY ANY GUN YOU OWN, AND ANY SHOT STYLE", 9.0, 0.42)],
    "SignDeeper": [("THE DEEPER FLOORS", 6.2, 1.0)],
    "SignCathedral": [("THE HOLLOW CATHEDRAL", 13.4, 1.25)],
    "SignObservatory": [("THE STARLIT OBSERVATORY", 13.4, 1.25)],
    "SignBelfry": [("THE CLOCKWORK BELFRY", 13.4, 1.25)],
}
GAP = 0.3  # between a sign's lines


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def flat_text(text, font):
    """One line of capitals, filled flat: its points (x, y), triangles, and outer edges, each edge running with the
    letter on its left."""
    curve = bpy.data.curves.new("flat", "FONT")
    curve.body = text
    curve.font = font
    curve.size = 1
    curve.space_character = 1.06
    curve.align_x = "CENTER"
    curve.resolution_u = 2
    obj = bpy.data.objects.new("flat", curve)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.curves.remove(curve)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.verts.index_update()
    pts = [Vector((v.co.x, v.co.y)) for v in bm.verts]
    tris, edges = [], []
    for f in bm.faces:
        ids = [v.index for v in f.verts]
        a, b, c = pts[ids[0]], pts[ids[1]], pts[ids[2]]
        if (b - a).cross(c - a) < 0:
            ids.reverse()
        tris.append(ids)
    count = {}
    for t in tris:
        for i in range(3):
            e = (t[i], t[(i + 1) % 3])
            count[e] = count.get(e, 0) + 1
    edges = [e for e in count if (e[1], e[0]) not in count]
    bm.free()
    return pts, tris, edges


def grown(pts, edges, d):
    """Every point of an outline moved out by d. Sharp corners are held back (Blender's own offset turns them into long spikes)."""
    normals = {}
    for a, b in edges:
        along = (pts[b] - pts[a])
        if along.length < 1e-9:
            continue
        along.normalize()
        n = Vector((along.y, -along.x))
        normals.setdefault(a, []).append(n)
        normals.setdefault(b, []).append(n)
    out = [p.copy() for p in pts]
    for i, ns in normals.items():
        mean = sum(ns, Vector((0, 0)))
        if mean.length < 1e-6:
            continue
        mean.normalize()
        turn = max(mean.dot(n) for n in ns)
        out[i] = pts[i] + mean * d * min(1 / max(turn, 0.1), 1.3)
    return out


def solid(name, pts, tris, edges, out, depth, bevel, z0):
    """The letters as a raised mesh: outline grown by out, walls up to depth, the front edge bevelled. Open at the back."""
    base, front = grown(pts, edges, out), grown(pts, edges, out - bevel)
    n = len(pts)
    verts = [(p.x, p.y, z0) for p in base] + [(p.x, p.y, z0 + depth - bevel) for p in base] + [(p.x, p.y, z0 + depth) for p in front]
    faces = [(a + 2 * n, b + 2 * n, c + 2 * n) for a, b, c in tris]
    for a, b in edges:
        faces.append((a, b, b + n, a + n))
        if bevel:
            faces.append((a + n, b + n, b + 2 * n, a + 2 * n))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def bounds(pts):
    return min(p.x for p in pts), max(p.x for p in pts), min(p.y for p in pts), max(p.y for p in pts)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = name
    objs[0].data.name = name
    return objs[0]


def sign(name, lines, font):
    """Builds a sign standing up, facing -Y: returns (letters, outline), each one mesh."""
    letters, outline = [], []
    placed = []
    for text, width, cap in lines:
        pts, tris, edges = flat_text(text, font)
        x0, x1, y0, y1 = bounds(pts)
        k = min(width / (x1 - x0), cap / (y1 - y0))
        placed.append((pts, tris, edges, k, x0, x1, y0, y1))
    total = sum((y1 - y0) * k for *_, k, _, _, y0, y1 in placed) + GAP * (len(lines) - 1)
    top = total / 2
    for pts, tris, edges, k, x0, x1, y0, y1 in placed:
        h = (y1 - y0) * k
        scaled = [Vector(((p.x - (x0 + x1) / 2) * k, top + (p.y - y1) * k)) for p in pts]
        top -= h + GAP
        small = h < 0.6
        bold = BOLD * k
        letters.append(solid(name, scaled, tris, edges, bold, DEPTH * (0.6 if small else 1), BEVEL * (0.3 if small else 0.7), 0.05))
        outline.append(solid(name, scaled, tris, edges, bold + (0.05 if small else 0.08), 0.07, 0, 0))
    stand = Matrix.Rotation(math.pi / 2, 4, "X")
    a = join(letters, name + "_Letters")
    b = join(outline, name + "_Outline")
    for o in (a, b):
        o.data.transform(stand)
        o.data.update()
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.002)
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
    return a, b


def paint(obj, colour, metal=0.8, rough=0.35):
    m = bpy.data.materials.new(obj.name)
    m.use_nodes = True
    n = m.node_tree.nodes["Principled BSDF"]
    n.inputs["Base Color"].default_value = (*colour, 1)
    n.inputs["Metallic"].default_value = metal
    n.inputs["Roughness"].default_value = rough
    obj.data.materials.clear()
    obj.data.materials.append(m)


def lit_scene(height, width):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    wall = bpy.data.meshes.new("wall")
    wall.from_pydata([(-200, 2, -200), (200, 2, -200), (200, 2, 200), (-200, 2, 200)], [], [(0, 1, 2, 3)])
    wall.update()
    w = bpy.data.objects.new("wall", wall)
    scene.collection.objects.link(w)
    m = bpy.data.materials.new("stone")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.12, 0.17, 1)
    w.data.materials.append(m)
    w.location.y = -1.6
    for loc, energy, size in (((-width * 0.4, -18, height * 0.6), 2400, 18), ((width * 0.5, -12, -height * 0.2), 700, 16)):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.size = energy, size
        o = bpy.data.objects.new("l", l)
        o.location = loc
        o.rotation_euler = (math.pi / 2, 0, 0)
        scene.collection.objects.link(o)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.03, 0.05, 1)
    scene.world = world
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = max(width, height * 1.9)
    c = bpy.data.objects.new("c", cam)
    c.location = (0, -40, 0)
    c.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(c)
    scene.camera = c
    scene.render.resolution_x, scene.render.resolution_y = 1800, int(1800 * height / max(width, height * 1.9))
    scene.render.film_transparent = False
    try:
        scene.view_settings.view_transform = "Standard"
    except TypeError:
        pass


COLOURS = {
    "SignSouls": (0.62, 0.42, 0.95), "SignArms": (0.95, 0.62, 0.2), "SignForge": (0.25, 0.9, 0.72), "SignRange": (0.95, 0.62, 0.2),
    "SignDeeper": (0.85, 0.65, 0.3), "SignCathedral": (0.85, 0.65, 0.3), "SignObservatory": (0.5, 0.65, 1.0), "SignBelfry": (0.85, 0.55, 0.2),
}
DARK = (0.02, 0.015, 0.03)

font = bpy.data.fonts.load(FONT)
clear()
if EXPORT:
    report = []
    made = []
    for name, lines in SIGNS.items():
        a, b = sign(name, lines, font)
        for o, colour in ((a, COLOURS[name]), (b, DARK)):
            paint(o, colour)
            pts = [v.co for v in o.data.vertices]
            lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
            hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
            mid, size = (lo + hi) / 2, hi - lo
            # (Roblox x, y, z = -x, z, y after the importer's turn: see bullets.py.)
            report.append("SIGN %s size %.3f %.3f %.3f middle %.3f %.3f %.3f tris %d" % (o.name, size.x, size.z, size.y, -mid.x, mid.z, mid.y, sum(len(p.vertices) - 2 for p in o.data.polygons)))
            o.data.transform(Matrix.Scale(10, 4))
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.01)
            bpy.ops.object.mode_set(mode="OBJECT")
            made.append(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in made:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "signs.glb"), export_format="GLB", use_selection=True)
    print("\n".join(report))
    sys.exit(0)

y = 0
for name, lines in SIGNS.items():
    a, b = sign(name, lines, font)
    paint(a, COLOURS[name])
    paint(b, DARK, 0, 0.8)
    for o in (a, b):
        o.location.z = y
    y -= 2.9
lit_scene(26, 16)
for o in bpy.context.scene.objects:
    if o.type == "LIGHT":
        o.location.z += y / 2
        o.data.energy *= 1.6
bpy.context.scene.camera.location.z = y / 2 + 1.4
bpy.context.scene.render.filepath = os.path.join(OUT, "signs.png")
bpy.ops.render.render(write_still=True)
print("rendered", len(SIGNS))
