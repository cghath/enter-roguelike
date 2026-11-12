# Copies only some meshes out of an exported .glb into a small .glb of their own, renamed "<prefix>_<name>" the way
# merge_glb.py names them, so a few remade pieces can be imported into Studio without re-importing the whole bundle.
# (First used for floor 5's smoothed hedges and root tangle, 2026-11-12.)
# Run: blender -b --factory-startup -P art/blender/pick_glb.py -- <out .glb> <in .glb> <prefix> <name> [<name> ...]
import os
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:]
out, path, prefix, names = os.path.abspath(args[0]), os.path.abspath(args[1]), args[2], set(args[3:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
for obj in list(bpy.data.objects):
    if obj.type == "MESH" and obj.name in names:
        names.discard(obj.name)
        obj.name = prefix + "_" + obj.name
    else:
        bpy.data.objects.remove(obj)
if names:
    raise SystemExit("not found in %s: %s" % (path, ", ".join(sorted(names))))
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True)
print("PICKED", len(bpy.data.objects), "meshes into", out)
