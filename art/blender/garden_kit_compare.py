# Before-and-after sheets for remade kit pieces: the same pieces from two exported .glb files (their baked textures,
# as Studio shows them), in a row on a grassy ground, seen from the game's camera (high, from behind: Roblox's
# (0, 64, 26) offset) and from eye level in front. The top half of each sheet is "before", the bottom half "after".
# Run: blender -b --factory-startup -P art/blender/garden_kit_compare.py -- <out dir> <name> <before .glb> <after .glb>
#      [<piece> ...] (piece names as exported, without a Kit_ prefix; default: the 2026-11-12 smoothed pieces)
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunkit  # noqa: E402
from garden_common import daylight, letter_mesh, material, srgb  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:]
OUT, NAME, BEFORE, AFTER = os.path.abspath(args[0]), args[1], os.path.abspath(args[2]), os.path.abspath(args[3])
PIECES = args[4:] or ["HedgeBlockS", "HedgeBlockM", "HedgeBlockL", "HedgePillar", "RootTangle"]
GAP = 2.5
scene = bpy.context.scene
for o in list(scene.objects):
    bpy.data.objects.remove(o)


def load(path):
    """The pieces from one file, set in a row from x = 0, standing on z = 0, centred on y = 0."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    found = {}
    for o in set(bpy.data.objects) - before:
        name = o.name.split("_", 1)[1] if o.name.startswith("Kit_") else o.name
        name = name.split(".")[0]
        if o.type == "MESH" and name in PIECES and name not in found:
            found[name] = o
        else:
            bpy.data.objects.remove(o)
    bpy.context.view_layer.update()
    x = 0.0
    row = []
    for name in PIECES:
        o = found[name]
        cs = [o.matrix_world @ Vector(c) for c in o.bound_box]
        lo = Vector([min(c[i] for c in cs) for i in range(3)])
        hi = Vector([max(c[i] for c in cs) for i in range(3)])
        o.location += Vector((x - lo.x, -(lo.y + hi.y) / 2, -lo.z))
        x += hi.x - lo.x + GAP
        row.append(o)
    return row, x - GAP


rows = [load(BEFORE), load(AFTER)]
width = rows[0][1]
ground = material("Ground", srgb(150, 172, 112), rough=0.9)
bpy.ops.mesh.primitive_plane_add(size=1, location=(width / 2, 0, -0.01))
plane = bpy.context.object
plane.scale = (width + 40, 60, 1)
plane.data.materials.append(ground)
labels = []
for word in ("BEFORE", "AFTER"):
    lab, _ = letter_mesh("Label" + word, word, 0.9, material("LabelInk", srgb(60, 70, 50)), depth=0.04)
    lab.location = (width / 2, -4.2, 0.0)
    lab.visible_shadow = False
    labels.append(lab)
daylight(target=(width / 2, 0, 1), sky=(150, 170, 178))
# (Only the sun and the sky: the studio's lamps sit near x = 0 and would light one end of the row more than the other.)
for o in list(scene.objects):
    if o.type == "LIGHT" and o.data.type == "AREA":
        bpy.data.objects.remove(o)
cam = scene.camera
scene.cycles.samples = 64
scene.render.resolution_x, scene.render.resolution_y = 1800, 640
shots = (("game", Vector((0, 26, 64)), width + 4, 2.0), ("eye", Vector((0, -60, 5.5)), width + 4, 2.4))
for shot, offset, scale, aim_z in shots:
    halves = []
    for k, (row, _) in enumerate(rows):
        for j, (other, _) in enumerate(rows):
            for o in other:
                o.hide_render = j != k
        for j, lab in enumerate(labels):
            lab.hide_render = j != k
            # (The label lies in front of the row for the camera above, stands up for the one at eye level.)
            # (From above the camera looks from behind, so the flat label is turned half round to read.)
            lab.rotation_euler = (math.pi / 2, 0, 0) if shot == "eye" else (0, 0, math.pi)
            lab.location = (width / 2, -4.2, 9.2) if shot == "eye" else (width / 2, -5.2, 0.0)
        aim = Vector((width / 2, 0, aim_z))
        cam.data.ortho_scale = scale
        cam.location = aim + offset
        cam.rotation_euler = (aim - cam.location).to_track_quat("-Z", "Y").to_euler()
        path = os.path.join(OUT, "%s_%s_%s.png" % (NAME, shot, "before" if k == 0 else "after"))
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        halves.append(path)
    # (The two stacked into one sheet, before above after; the halves are removed.)
    imgs = [bpy.data.images.load(p) for p in halves]
    w, h = imgs[0].size
    px = [np.array(i.pixels[:], dtype=np.float32).reshape(h, w, 4) for i in imgs]
    sheet = np.concatenate([px[1], np.ones((6, w, 4), np.float32), px[0]], axis=0)  # (Blender's rows run bottom-up.)
    out = bpy.data.images.new(NAME + shot, w, sheet.shape[0])
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = os.path.join(OUT, "%s_%s.png" % (NAME, shot))
    out.file_format = "PNG"
    out.save()
    for p in halves:
        os.remove(p)
    print("SHEET", out.filepath_raw)
