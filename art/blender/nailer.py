# The Coffin Nailer, built in Blender from code: a little coffin for a body (its outline is what the top-down
# camera sees), iron straps, brass nails, a bone cross on the lid, a nail-gun nose and a strip of nails underneath.
# Run: blender -b --factory-startup -P art/blender/nailer.py -- <out dir>
# Writes nailer.blend plus side and top-down renders. Axes: +X is the muzzle, +Z is up, sizes roughly in studs.
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ".")
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# Materials -----------------------------------------------------------------------------------------
def material(name, color, rough=0.5, metal=0.0, glow=0.0, grain=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = glow
    if grain:
        # Wood: rings round the gun's length, so the grain runs along it on every side, darker in the grooves.
        coord = nt.nodes.new("ShaderNodeTexCoord")
        mapping = nt.nodes.new("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = (0.25, 1, 1.6)
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.wave_type = "RINGS"
        wave.rings_direction = "X"
        wave.inputs["Scale"].default_value = 9
        wave.inputs["Distortion"].default_value = 2.5
        wave.inputs["Detail"].default_value = 2
        wave.inputs["Detail Scale"].default_value = 1.5
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (*[c * 0.55 for c in color], 1)
        ramp.color_ramp.elements[1].color = (*color, 1)
        nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
        nt.links.new(mapping.outputs["Vector"], wave.inputs["Vector"])
        nt.links.new(wave.outputs["Fac"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def srgb(r, g, b):
    return tuple(((c / 255) ** 2.2) for c in (r, g, b))


WOOD = material("CoffinWood", srgb(92, 52, 36), rough=0.65, grain=True)
LID = material("LidWood", srgb(122, 74, 50), rough=0.6, grain=True)
GRIP = material("GripWood", srgb(70, 44, 32), rough=0.55, grain=True)
IRON = material("Iron", srgb(46, 46, 54), rough=0.45, metal=0.9)
STEEL = material("Steel", srgb(200, 200, 215), rough=0.28, metal=1.0)
BRASS = material("Brass", srgb(214, 160, 70), rough=0.35, metal=1.0)
BONE = material("BoneGlow", srgb(236, 228, 200), rough=0.4, glow=1.2)
parts = []


# Shapes -----------------------------------------------------------------------------------------------
def finish(obj, mat, bevel=0.0, segments=2):
    obj.data.materials.append(mat)
    if bevel:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    obj.modifiers.new("Normals", "WEIGHTED_NORMAL").keep_sharp = True
    for poly in obj.data.polygons:
        poly.use_smooth = True
    parts.append(obj)
    return obj


def prism(name, outline, z0, z1, mat, bevel=0.0, segments=2):
    """An outline in the XY plane, pushed up from z0 to z1."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    verts = [bm.verts.new((x, y, z0)) for x, y in outline]
    face = bm.faces.new(verts)
    if face.normal.z > 0:
        face.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in ext["geom"]:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z = z1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return finish(obj, mat, bevel, segments)


def box(name, size, loc, mat, bevel=0.0, rot=(0, 0, 0), segments=2):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat, bevel, segments)


def cyl(name, r, depth, loc, mat, rot=(0, math.pi / 2, 0), verts=24, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
    obj = bpy.context.object
    obj.name = name
    return finish(obj, mat, bevel)


def cone(name, r, depth, loc, mat, rot=(0, math.pi / 2, 0)):
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=0, depth=depth, location=loc, rotation=rot, vertices=16)
    obj = bpy.context.object
    obj.name = name
    return finish(obj, mat)


# The coffin --------------------------------------------------------------------------------------------
# Feet at the muzzle end, shoulders (widest) near the back, head at the back.
FEET, SHOULDER, HEAD = (1.1, 0.2), (-0.7, 0.36), (-1.3, 0.25)
outline = [(FEET[0], -FEET[1]), (FEET[0], FEET[1]), (SHOULDER[0], SHOULDER[1]), (HEAD[0], HEAD[1]), (HEAD[0], -HEAD[1]), (SHOULDER[0], -SHOULDER[1])]
prism("Coffin", outline, 0.0, 0.5, WOOD, bevel=0.035)
lid = [(x * 1.04 + (0.02 if x > 0 else -0.02), y * 1.1) for x, y in outline]
prism("Lid", lid, 0.5, 0.62, LID, bevel=0.03)
# A second, smaller step on the lid, like a carved panel.
panel = [(x * 0.86 - 0.02, y * 0.72) for x, y in outline]
prism("LidPanel", panel, 0.62, 0.67, LID, bevel=0.015)


def half_width(x):
    if x >= SHOULDER[0]:
        t = (x - SHOULDER[0]) / (FEET[0] - SHOULDER[0])
        return SHOULDER[1] + (FEET[1] - SHOULDER[1]) * t
    t = (x - HEAD[0]) / (SHOULDER[0] - HEAD[0])
    return HEAD[1] + (SHOULDER[1] - HEAD[1]) * t


# Iron straps round the coffin and over the lid, each held down with brass nails.
for sx in (0.62, -1.02):
    w = half_width(sx) * 2.2 + 0.05
    box("Strap", (0.09, w, 0.68), (sx, 0, 0.3), IRON, bevel=0.012)
    box("StrapTop", (0.09, half_width(sx) * 1.6, 0.05), (sx, 0, 0.66), IRON, bevel=0.012)
    for sy in (-1, 1):
        cyl("StrapNail", 0.035, 0.03, (sx, sy * w / 2, 0.42), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
# Brass nails round the lid's edge.
for (x, y) in outline:
    cyl("LidNail", 0.032, 0.03, (x * 0.94, y * 0.88, 0.635), BRASS, rot=(0, 0, 0), verts=12)
# The bone cross on the lid, glowing a little so it reads from above.
box("CrossLong", (0.62, 0.1, 0.05), (-0.42, 0, 0.7), BONE, bevel=0.015)
box("CrossBar", (0.1, 0.36, 0.05), (-0.58, 0, 0.7), BONE, bevel=0.015)

# The nail-gun front ------------------------------------------------------------------------------------
cyl("Barrel", 0.12, 0.95, (1.55, 0, 0.3), IRON, bevel=0.01)
cyl("BarrelRing", 0.16, 0.08, (1.2, 0, 0.3), BRASS)
cyl("BarrelRing2", 0.15, 0.06, (1.85, 0, 0.3), BRASS)
box("Nose", (0.32, 0.28, 0.4), (2.12, 0, 0.26), IRON, bevel=0.04, segments=3)
box("Tip", (0.2, 0.14, 0.14), (2.36, 0, 0.18), STEEL, bevel=0.02)
# A nail half out of the tip.
cyl("Nail", 0.024, 0.2, (2.54, 0, 0.18), STEEL, verts=10)
cone("NailPoint", 0.024, 0.07, (2.675, 0, 0.18), STEEL)
cyl("NailHead", 0.05, 0.02, (2.45, 0, 0.18), STEEL, verts=12)
# The strip of nails underneath, slanting back down from the nose, with their heads showing on top.
TILT = math.radians(10)
box("Magazine", (1.15, 0.13, 0.2), (1.45, 0, -0.02), IRON, bevel=0.025, rot=(0, -TILT, 0))
for k in range(9):
    x = 0.98 + k * 0.11
    z = -0.02 + 0.115 + (x - 1.45) * math.tan(TILT)
    cyl("StripNail", 0.03, 0.025, (x, 0, z), STEEL, rot=(0, -TILT, 0), verts=10)
box("Pusher", (0.12, 0.17, 0.26), (0.88, 0, -0.12), BRASS, bevel=0.02, rot=(0, -TILT, 0))

# The grip and trigger ----------------------------------------------------------------------------------
GRIP_TILT = math.radians(18)
box("Grip", (0.42, 0.28, 1.0), (-1.02, 0, -0.42), GRIP, bevel=0.1, rot=(0, GRIP_TILT, 0), segments=4)
box("Pommel", (0.48, 0.32, 0.1), (-1.18, 0, -0.9), IRON, bevel=0.03, rot=(0, GRIP_TILT, 0))
for sy in (-1, 1):
    cyl("GripRivet", 0.04, 0.03, (-1.0, sy * 0.15, -0.35), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
bpy.ops.mesh.primitive_torus_add(major_radius=0.2, minor_radius=0.03, location=(-0.52, 0, -0.06), rotation=(math.pi / 2, 0, 0), major_segments=32, minor_segments=8)
guard = bpy.context.object
guard.name = "TriggerGuard"
bm = bmesh.new()
bm.from_mesh(guard.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > 0.02], context="VERTS")  # (torus turned: local y is up; keep the lower half)
bm.to_mesh(guard.data)
bm.free()
finish(guard, IRON)
box("Trigger", (0.06, 0.06, 0.22), (-0.48, 0, -0.1), STEEL, bevel=0.02, rot=(0, math.radians(-15), 0))

# Lights, camera, renders --------------------------------------------------------------------------------
world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb(60, 52, 48), 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6


def light(name, loc, energy, size, color=(1, 1, 1)):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = energy
    data.size = size
    data.color = color
    obj = bpy.data.objects.new(name, data)
    obj.location = loc
    scene.collection.objects.link(obj)
    direction = Vector((0.4, 0, 0.1)) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


light("Key", (2, -5, 5), 900, 4)
light("Fill", (-4, -3, 2), 250, 5, (0.8, 0.85, 1))
light("Rim", (-1, 5, 4), 600, 3, (1, 0.9, 0.75))

scene.render.engine = "CYCLES"
scene.cycles.samples = 96
scene.cycles.use_denoising = True
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception as e:
    print("GPU not used:", e)
scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
scene.render.film_transparent = False

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 60
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def shoot(name, loc, target=(0.55, 0, 0.0)):
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)


shoot("nailer_side.png", (1.2, -9.5, 2.2))
shoot("nailer_top.png", (0.55, -3.2, 9.5))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "nailer.blend"))
print("done", len(parts), "parts")
