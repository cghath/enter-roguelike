# Turns a .blend made of tagged pieces (gunkit.tag: a level kit, or a creature in parts) into what Roblox's 3D
# importer takes: one mesh per piece, each with its own painted texture (each material's colour, shaded with a little
# ambient occlusion so it has depth under Roblox's lights), all in one .glb. Up is +Y and the front is -Z in Roblox.
# Run: blender -b <file>.blend -P art/blender/export_pieces.py -- <out dir> <name> [texture size, default 512]
#      [Piece=size ...] (a bigger texture for a piece that needs one, e.g. ClockFace=1024)
# Writes <name>.glb, and prints for each piece (in Roblox's axes, studs): its size, its middle (from Blender's origin:
# a creature's feet), and for a creature's limbs the joint it turns about, its role and spin.
import os
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT, NAME = os.path.abspath(args[0]), args[1]
SIZE = int(args[2]) if len(args) > 2 and "=" not in args[2] else 512
SIZES = {a.split("=")[0]: int(a.split("=")[1]) for a in args[2:] if "=" in a}
os.makedirs(OUT, exist_ok=True)
scene = bpy.context.scene

# Each piece: its parts with their modifiers applied, joined into one mesh named for the piece.
for obj in list(scene.objects):
    if obj.type not in ("MESH", "CURVE", "FONT", "META") or "piece" not in obj:
        bpy.data.objects.remove(obj)
pieces = {}
for obj in scene.objects:
    pieces.setdefault(obj["piece"], []).append(obj)
joined = {}
for name, objs in pieces.items():
    info = {k: objs[0][k] for k in ("joint", "role", "spin") if k in objs[0]}
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target="MESH")
    if len(objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    # (Its own copy of the mesh with every transform baked in, so the middle can be found from the vertices.)
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    joined[name] = (obj, info)

scene.render.engine = "CYCLES"
scene.cycles.samples = 48
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception as e:
    print("GPU not used:", e)

# Colour: each material's base colour sent straight out as light, so the bake is the colour itself (a plain diffuse
# bake turns metal black). Done once: the materials are shared between pieces.
done = set()
for obj, _ in joined.values():
    for m in obj.data.materials:
        if m.name in done:
            continue
        done.add(m.name)
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        out = nt.nodes["Material Output"]
        emit = nt.nodes.new("ShaderNodeEmission")
        src = bsdf.inputs["Base Color"]
        if src.is_linked:
            nt.links.new(src.links[0].from_socket, emit.inputs["Color"])
        else:
            emit.inputs["Color"].default_value = src.default_value
        nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])


def bake_target(obj, img):
    for m in obj.data.materials:
        nodes = m.node_tree.nodes
        node = nodes.get("BakeTarget") or nodes.new("ShaderNodeTexImage")
        node.name = "BakeTarget"
        node.image = img
        nodes.active = node


def roblox(v):
    # Blender (x, y, z) is glTF (x, z, -y), which the importer turns round to Roblox (-x, z, y).
    return Vector((-v.x, v.z, v.y))


report = []
for name, (obj, info) in joined.items():
    size = SIZES.get(name, SIZE)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    color = bpy.data.images.new(name + "_color", size, size)
    bake_target(obj, color)
    bpy.ops.object.bake(type="EMIT", margin=4)
    ao = bpy.data.images.new(name + "_ao", size, size)
    bake_target(obj, ao)
    bpy.ops.object.bake(type="AO", margin=4)
    n = size * size * 4
    c = [0.0] * n
    a = [0.0] * n
    color.pixels.foreach_get(c)
    ao.pixels.foreach_get(a)
    for i in range(0, n, 4):
        k = 0.6 + 0.4 * a[i]
        c[i], c[i + 1], c[i + 2] = c[i] * k, c[i + 1] * k, c[i + 2] * k
    tex = bpy.data.images.new(name + "_texture", size, size)
    tex.pixels.foreach_set(c)
    tex.filepath_raw = os.path.join(OUT, NAME + "_" + name + ".png")
    tex.file_format = "PNG"
    tex.save()
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    img_node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    img_node.image = tex
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    mat.node_tree.links.new(img_node.outputs["Color"], bsdf.inputs["Base Color"])
    # The middle of its box at its origin (where it's placed from).
    corners = [v.co for v in obj.data.vertices]
    lo = Vector([min(v[i] for v in corners) for i in range(3)])
    hi = Vector([max(v[i] for v in corners) for i in range(3)])
    mid = (lo + hi) / 2
    obj.data.transform(Matrix.Translation(-mid))
    obj.location = mid
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    line = "ROBLOX piece %s size %.3f %.3f %.3f middle %.3f %.3f %.3f tris %d" % ((name,) + tuple(abs(s) for s in roblox(hi - lo)) + tuple(roblox(mid)) + (tris,))
    if "joint" in info:
        line += " joint %.3f %.3f %.3f" % tuple(roblox(Vector(info["joint"])))
    if "role" in info:
        line += " role " + info["role"]
    if "spin" in info:
        line += " spin %.2f" % info["spin"]
    report.append(line)

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True)
for line in report:
    print(line)
