# Turns a gun's .blend (built by its own script, e.g. nailer.py) into what Roblox's 3D importer takes: one mesh,
# one painted texture (each material's colour, shaded with a little ambient occlusion so it has depth under Roblox's
# lights), barrel along -Z and up along +Y. Gun skins swap the texture, so it's one MeshPart with a TextureID,
# like the other guns in ReplicatedStorage.GunModels.
# Run: blender -b <gun>.blend -P art/blender/export_gun.py -- <out dir> <gun id> <grip x y z (Blender, where the hand goes)>
#      [name:x,y,z ...] (other points the game needs, e.g. heart:0.05,0,0.4 for the Heartbeat Revolver's heart)
# Writes <gun id>.glb and <gun id>_texture.png, and prints the Grip attribute (and one per extra point) to give the
# MeshPart: each a share of its size from its middle, in Roblox's axes.
import os
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT, GUN = os.path.abspath(args[0]), args[1]
GRIP = Vector([float(v) for v in args[2:5]])
POINTS = {a.split(":")[0]: Vector([float(v) for v in a.split(":")[1].split(",")]) for a in args[5:]}
SIZE = 1024
os.makedirs(OUT, exist_ok=True)
scene = bpy.context.scene

# One mesh: every part with its modifiers applied, joined.
for obj in list(scene.objects):
    if obj.type != "MESH":
        bpy.data.objects.remove(obj)
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = scene.objects[0]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
gun = bpy.context.object
gun.name = GUN

# UVs: every face its own space on the texture.
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.01)
bpy.ops.object.mode_set(mode="OBJECT")

scene.render.engine = "CYCLES"
scene.cycles.samples = 64
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception as e:
    print("GPU not used:", e)


def new_image(name):
    img = bpy.data.images.new(name, SIZE, SIZE)
    for m in gun.data.materials:
        nodes = m.node_tree.nodes
        node = nodes.get("BakeTarget") or nodes.new("ShaderNodeTexImage")
        node.name = "BakeTarget"
        node.image = img
        nodes.active = node
    return img


# Colour: each material's base colour sent straight out as light, so the bake is the colour itself (a plain diffuse
# bake turns metal black).
for m in gun.data.materials:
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
color = new_image("color")
bpy.ops.object.bake(type="EMIT", margin=6)
ao = new_image("ao")
bpy.ops.object.bake(type="AO", margin=6)

# Colour x a soft share of the occlusion (the mesh is lit by Roblox too, so not too dark).
n = SIZE * SIZE * 4
c = [0.0] * n
a = [0.0] * n
color.pixels.foreach_get(c)
ao.pixels.foreach_get(a)
for i in range(0, n, 4):
    k = 0.6 + 0.4 * a[i]
    c[i], c[i + 1], c[i + 2] = c[i] * k, c[i + 1] * k, c[i + 2] * k
tex = bpy.data.images.new(GUN + "_texture", SIZE, SIZE)
tex.pixels.foreach_set(c)
tex.filepath_raw = os.path.join(OUT, GUN + "_texture.png")
tex.file_format = "PNG"
tex.save()

# One plain material with the painted texture.
mat = bpy.data.materials.new(GUN)
mat.use_nodes = True
img_node = mat.node_tree.nodes.new("ShaderNodeTexImage")
img_node.image = tex
bsdf = mat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = 0.6
mat.node_tree.links.new(img_node.outputs["Color"], bsdf.inputs["Base Color"])
gun.data.materials.clear()
gun.data.materials.append(mat)

# Muzzle (+X) turned to -Y: the glTF export makes that +Z, and Roblox's importer turns models round (180° about
# up), so it lands on -Z. (The Coffin Nailer and Heartbeat Revolver were exported before this was known and came in
# backwards: their GunModels meshes carry Rot = 0, 180, 0 instead.) The middle of its box at the origin.
turn = Matrix.Rotation(-1.5707963, 4, "Z")
gun.data.transform(turn)
grip = turn @ GRIP
corners = [v.co for v in gun.data.vertices]
lo = Vector([min(v[i] for v in corners) for i in range(3)])
hi = Vector([max(v[i] for v in corners) for i in range(3)])
mid = (lo + hi) / 2
gun.data.transform(Matrix.Translation(-mid))
size = hi - lo
grip -= mid

bpy.ops.object.select_all(action="DESELECT")
gun.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, GUN + ".glb"), export_format="GLB", use_selection=True)

# Blender (x, y, z) is glTF (x, z, -y), which the importer turns round to Roblox (-x, z, y).
def roblox(v):
    return (-v.x, v.z, v.y)


ss = roblox(size)


def share(point):
    p = roblox(point)
    return tuple(p[i] / abs(ss[i]) for i in range(3))


tris = sum(len(p.vertices) - 2 for p in gun.data.polygons)
print("ROBLOX size %.3f %.3f %.3f" % tuple(abs(s) for s in ss))
print("ROBLOX grip %.3f %.3f %.3f" % share(grip))
for name, point in POINTS.items():
    print("ROBLOX %s %.3f %.3f %.3f" % ((name,) + share(turn @ point - mid)))
print("ROBLOX triangles", tris)
