# Puts several exported .glb files into one, so Roblox's importer only has to be run once. Each file's meshes are
# renamed "<prefix>_<name>" (the prefix is the file's name unless given as prefix=file) and moved apart along Y
# (where they land doesn't matter: the scripts that set them up in Studio place them).
# Run: blender -b --factory-startup -P art/blender/merge_glb.py -- <out .glb> <in .glb or prefix=in .glb> ...
import os
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:]
out, inputs = os.path.abspath(args[0]), args[1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
for k, item in enumerate(inputs):
    prefix, path = item.split("=", 1) if "=" in item else (os.path.splitext(os.path.basename(item))[0], item)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))
    for obj in set(bpy.data.objects) - before:
        if obj.type == "MESH":
            obj.name = prefix + "_" + obj.name
            obj.location.y += k * 30
        else:
            bpy.data.objects.remove(obj)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True)
print("MERGED", len([o for o in bpy.data.objects if o.type == "MESH"]), "meshes into", out)
