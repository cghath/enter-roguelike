# The Crow Caller's crow: a ragged raven built feather by feather. Each half of each wing is its own mesh, so the game
# can flap it from the shoulder and bend it at the elbow (bulletLook.MESHES in GClient).
# Blender axes while building: +X the way it flies, +Y its left, +Z up, in look units. Shoulder at y 0.25, elbow at 1.08.
# Run: blender -b --factory-startup -P art/blender/crow.py -- <out dir> [--export]
# Renders crow_top.png and crow_3q.png; with --export writes crow.glb and prints LAYER lines (Roblox axes).
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
EXPORT = "--export" in ARGS
os.makedirs(OUT, exist_ok=True)
PI = math.pi
rng = random.Random(7)
Z0 = 0.18  # the shoulders' height


class Layer:
    def __init__(self):
        self.verts, self.faces = [], []

    def add(self, verts, faces):
        base = len(self.verts)
        self.verts += verts
        self.faces += [tuple(i + base for i in f) for f in faces]


def loft(layer, stations, sides=12):
    """A smooth body round a line: stations are (x, y, z, half width, half height)."""
    verts, faces = [], []
    for x, y, z, ry, rz in stations:
        for k in range(sides):
            a = k / sides * 2 * PI
            verts.append((x, y + ry * math.cos(a), z + rz * math.sin(a)))
    for i in range(len(stations) - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, a + sides, b + sides, b))
    faces.append(tuple(range(sides - 1, -1, -1)))
    last = (len(stations) - 1) * sides
    faces.append(tuple(last + k for k in range(sides)))
    layer.add(verts, faces)


def arm(layer, stations, sides=8):
    """Like loft, but its line runs along Y (a wing's leading edge): stations are (x, y, z, half width in x, half height)."""
    verts, faces = [], []
    for x, y, z, rx, rz in stations:
        for k in range(sides):
            a = k / sides * 2 * PI
            verts.append((x + rx * math.cos(a), y, z + rz * math.sin(a)))
    for i in range(len(stations) - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(range(sides)))
    last = (len(stations) - 1) * sides
    faces.append(tuple(last + k for k in range(sides - 1, -1, -1)))
    layer.add(verts, faces)


def feather(layer, root, angle, length, width, thick=0.04, droop=0.0, start=0.0, lift=0.0):
    """One feather from root, pointing along angle (0 = +X, pi/2 = +Y). start > 0 keeps only its outer part (a pale tip)."""
    dx, dy = math.cos(angle), math.sin(angle)
    px, py = -dy, dx
    ts = [start + (1 - start) * t for t in (0, 0.14, 0.32, 0.52, 0.7, 0.84, 0.94, 1)]
    left, right = [], []
    for t in ts:
        half = width / 2 * min(1, (t / 0.16) ** 0.5) * (1 - max(0, (t - 0.68) / 0.32) ** 1.7)
        cx, cy = root[0] + dx * length * t, root[1] + dy * length * t
        z = root[2] + droop * t * t + lift
        left.append((cx + px * half, cy + py * half, z))
        right.append((cx - px * half, cy - py * half, z))
    n = len(ts)
    verts = [(x, y, z + thick / 2) for x, y, z in left] + [(x, y, z + thick / 2) for x, y, z in right]
    verts += [(x, y, z - thick / 2) for x, y, z in left] + [(x, y, z - thick / 2) for x, y, z in right]
    faces = []
    for i in range(n - 1):
        faces.append((i + n, i + 1 + n, i + 1, i))  # top
        faces.append((i + 2 * n, i + 1 + 2 * n, i + 1 + 3 * n, i + 3 * n))  # underside
    # (No side walls: far too thin to see in the game, and six crows each is a lot of triangles.)
    layer.add(verts, faces)


def jig(a):
    return a * (1 + rng.uniform(-0.09, 0.09))


inner, outer, tip = Layer(), Layer(), Layer()

# The inner wing: the arm, two rows of short covert feathers over the long secondaries.
arm(inner, [(0.3, 0.2, Z0 + 0.02, 0.2, 0.09), (0.36, 0.65, Z0 + 0.03, 0.2, 0.09), (0.36, 1.1, Z0 + 0.02, 0.16, 0.08)])
for k in range(7):
    t = k / 6
    y = 0.3 + 0.78 * t
    feather(inner, (0.15, y, Z0 - 0.05), PI - 0.08 - 0.16 * t, jig(1.3 + 0.15 * t), 0.3, droop=-0.06)
for k in range(8):
    t = k / 7
    y = 0.26 + 0.84 * t
    feather(inner, (0.3, y, Z0 + 0.03), PI - 0.08 - 0.18 * t, jig(0.72), 0.27, droop=-0.02, lift=0.03)
for k in range(9):
    t = k / 8
    y = 0.24 + 0.86 * t
    feather(inner, (0.42, y, Z0 + 0.07), PI - 0.1 - 0.2 * t, jig(0.4), 0.2, droop=-0.01, lift=0.05)

# The outer wing: the hand, and the long separate primaries a raven spreads like fingers.
arm(outer, [(0.36, 1.08, Z0 + 0.02, 0.16, 0.08), (0.3, 1.55, Z0 + 0.01, 0.13, 0.07), (0.2, 2.0, Z0 - 0.01, 0.07, 0.05)])
for k in range(4):
    t = k / 3
    feather(outer, (0.22, 1.12 + 0.75 * t, Z0 + 0.03), PI - 0.3 - 0.35 * t, jig(0.62), 0.25, droop=-0.02, lift=0.04)
for k in range(8):
    t = k / 7
    root = (0.16 - 0.02 * k * 0.1 + 0.05 * math.sin(t * PI), 1.12 + 0.86 * t, Z0 - 0.04)
    angle = PI - 0.32 - (PI / 2 - 0.42) * t ** 0.9
    length = jig(1.15 + 0.5 * math.sin(t * PI * 0.62))
    wide = 0.2 - 0.04 * t
    feather(outer, root, angle, length, wide, droop=-0.1)
    feather(tip, root, angle, length, wide * 1.02, droop=-0.1, start=0.84, lift=0.012, thick=0.05)

body, sheen, beak, eyes, aura = Layer(), Layer(), Layer(), Layer(), Layer()

# Torso, a thick neck and a heavy head, tail to bill, rising a little to the head.
loft(body, [(-1.0, 0, 0.1, 0.1, 0.08), (-0.75, 0, 0.12, 0.26, 0.2), (-0.3, 0, 0.14, 0.42, 0.34), (0.2, 0, 0.17, 0.45, 0.37), (0.6, 0, 0.23, 0.36, 0.31),
            (0.88, 0, 0.32, 0.3, 0.28), (1.1, 0, 0.38, 0.31, 0.29), (1.32, 0, 0.38, 0.26, 0.23), (1.5, 0, 0.36, 0.14, 0.13), (1.58, 0, 0.36, 0.05, 0.05)], sides=14)
# The shaggy throat a raven has.
for k in range(7):
    a = -0.5 + k / 6
    feather(body, (1.08, a * 0.42, 0.14), PI + a * 0.9, jig(0.55), 0.16, thick=0.05, droop=-0.08)
# A wedge of tail: the middle feathers longest.
for k in range(9):
    a = (k - 4) / 4
    feather(body, (-0.72, a * 0.22, 0.1), PI + a * 0.42, jig(1.75 - abs(a) * 0.55), 0.3, droop=-0.04)
# A purple shine down the back and the crown of the head.
loft(sheen, [(-0.72, 0, 0.3, 0.05, 0.03), (-0.3, 0, 0.47, 0.22, 0.04), (0.2, 0, 0.53, 0.25, 0.04), (0.6, 0, 0.53, 0.18, 0.04), (0.9, 0, 0.59, 0.14, 0.03)], sides=10)
loft(sheen, [(0.98, 0, 0.665, 0.05, 0.015), (1.12, 0, 0.675, 0.16, 0.025), (1.28, 0, 0.615, 0.1, 0.02), (1.38, 0, 0.56, 0.03, 0.01)], sides=10)
# A heavy bill, hooked at the tip.
loft(beak, [(1.42, 0, 0.36, 0.15, 0.14), (1.65, 0, 0.36, 0.125, 0.115), (1.9, 0, 0.34, 0.085, 0.08), (2.1, 0, 0.29, 0.04, 0.045), (2.2, 0, 0.22, 0.012, 0.015)], sides=10)
# Eyes: small and red.
for s in (-1, 1):
    loft(eyes, [(1.14, s * 0.27, 0.47, 0.01, 0.015), (1.17, s * 0.272, 0.47, 0.04, 0.055), (1.23, s * 0.272, 0.47, 0.042, 0.06), (1.27, s * 0.27, 0.47, 0.01, 0.015)], sides=10)
# A faint violet haze, so the shape shows against a dark floor.
loft(aura, [(-1.4, 0, 0.1, 0.05, 0.03), (-0.9, 0, 0.1, 0.9, 0.08), (0.2, 0, 0.1, 1.3, 0.1), (1.1, 0, 0.2, 0.8, 0.08), (1.9, 0, 0.3, 0.05, 0.03)], sides=16)


def mirrored(layer):
    out = Layer()
    out.verts = [(x, -y, z) for x, y, z in layer.verts]
    out.faces = [tuple(reversed(f)) for f in layer.faces]
    return out


LAYERS = {
    "body": body, "sheen": sheen, "beak": beak, "eyes": eyes, "aura": aura,
    "wingL_in": inner, "wingL_out": outer, "wingL_tip": tip,
    "wingR_in": mirrored(inner), "wingR_out": mirrored(outer), "wingR_tip": mirrored(tip),
}
COLOURS = {
    "body": (0.035, 0.03, 0.055), "sheen": (0.1, 0.07, 0.27), "beak": (0.05, 0.05, 0.06), "eyes": (1.0, 0.1, 0.08), "aura": (0.3, 0.18, 0.8),
    "wingL_in": (0.03, 0.025, 0.05), "wingL_out": (0.03, 0.025, 0.05), "wingL_tip": (0.3, 0.2, 0.75),
    "wingR_in": (0.03, 0.025, 0.05), "wingR_out": (0.03, 0.025, 0.05), "wingR_tip": (0.3, 0.2, 0.75),
}


def make(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(LAYERS[name].verts, [], LAYERS[name].faces)
    mesh.update()
    if name in ("sheen", "beak", "eyes", "aura"):
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    elif name == "body":  # (only the torso and head: the first 14-sided rings, not the feathers)
        rings = 10 * 14
        mesh.polygons.foreach_set("use_smooth", [all(i < rings for i in f.vertices) for f in mesh.polygons])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n = mat.node_tree.nodes["Principled BSDF"]
    n.inputs["Base Color"].default_value = (*COLOURS[name], 1)
    n.inputs["Roughness"].default_value = 0.45
    if name == "eyes" or name.endswith("tip"):
        n.inputs["Emission Color"].default_value = (*COLOURS[name], 1)
        n.inputs["Emission Strength"].default_value = 1.2
    if name == "aura":
        mat.surface_render_method = "BLENDED"
        n.inputs["Alpha"].default_value = 0.07
    mesh.materials.append(mat)
    return obj


for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
objs = {n: make(n) for n in LAYERS}

if EXPORT:
    turn = Matrix.Rotation(-PI / 2, 4, "Z")
    for name, obj in objs.items():
        obj.data.transform(turn)
        pts = [v.co for v in obj.data.vertices]
        lo = Vector([min(v[k] for v in pts) for k in range(3)])
        hi = Vector([max(v[k] for v in pts) for k in range(3)])
        mid, size = (lo + hi) / 2, hi - lo
        rb = lambda v: (-v.x, v.z, v.y)  # noqa: E731
        tris = sum(len(f.vertices) - 2 for f in obj.data.polygons)
        print("LAYER crow %s size %.3f %.3f %.3f offset %.3f %.3f %.3f tris %d" % ((name,) + tuple(abs(c) for c in rb(size)) + rb(mid) + (tris,)))
        obj.data.transform(Matrix.Scale(10, 4))
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.01)
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs.values():
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "crow.glb"), export_format="GLB", use_selection=True)
    print("exported")
    sys.exit(0)

# Previews.
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
floor = bpy.data.meshes.new("floor")
floor.from_pydata([(-30, -30, -0.6), (30, -30, -0.6), (30, 30, -0.6), (-30, 30, -0.6)], [], [(0, 1, 2, 3)])
floor.update()
f = bpy.data.objects.new("floor", floor)
scene.collection.objects.link(f)
m = bpy.data.materials.new("floor")
m.use_nodes = True
m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.19, 0.24, 1)
floor.materials.append(m)
for loc, energy in (((-3, 3, 8), 500), ((4, -4, 6), 240)):
    l = bpy.data.lights.new("l", "AREA")
    l.energy, l.size = energy, 8
    o = bpy.data.objects.new("l", l)
    o.location = loc
    scene.collection.objects.link(o)
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.08, 1)
scene.world = world
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1100, 800
cam = bpy.data.cameras.new("c")
c = bpy.data.objects.new("c", cam)
scene.collection.objects.link(c)
scene.camera = c


def shoot(name, at, target, ortho=None):
    cam.type = "ORTHO" if ortho else "PERSP"
    if ortho:
        cam.ortho_scale = ortho
    c.location = at
    c.rotation_euler = (Vector(target) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)


shoot("crow_top.png", (0.001, 0, 20), (0, 0, 0), ortho=9)
shoot("crow_3q.png", (5.5, -5.5, 4.2), (0, 0, 0.1))
print("rendered")
