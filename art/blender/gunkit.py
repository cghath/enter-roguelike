# What every gun script shares: materials, simple shapes, and the little photo studio that renders a gun.
# A gun script does `from gunkit import *` (Blender runs it with this folder on the path, see the top of each one).
# Axes: +X is the muzzle, +Z is up, sizes roughly in studs.
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ".")
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
parts = []


# Materials -----------------------------------------------------------------------------------------
def srgb(r, g, b):
    return tuple(((c / 255) ** 2.2) for c in (r, g, b))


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


def mottled(name, light, dark, scale=6.0, rough=0.35, glow=0.0):
    """A colour blotched with a darker one (flesh, stone): noise between the two."""
    m = material(name, light, rough=rough, glow=glow)
    nt = m.node_tree
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 4
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = (*dark, 1)
    ramp.color_ramp.elements[1].position = 0.65
    ramp.color_ramp.elements[1].color = (*light, 1)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    return m


# Shapes -----------------------------------------------------------------------------------------------
def finish(obj, mat, bevel=0.0, segments=2, smooth=True):
    obj.data.materials.append(mat)
    if bevel:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    obj.modifiers.new("Normals", "WEIGHTED_NORMAL").keep_sharp = True
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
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


def side_prism(name, outline, y0, y1, mat, bevel=0.0, segments=2):
    """An outline in the XZ plane (the gun seen from the side), pushed out from y0 to y1."""
    # (Made flat, from -y1 to -y0 high, then stood up: a quarter turn about X takes y to z and z to -y.)
    obj = prism(name, outline, -y1, -y0, mat, bevel, segments)
    obj.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    return obj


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


def cone(name, r, depth, loc, mat, rot=(0, math.pi / 2, 0), r2=0.0, verts=16):
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot, vertices=verts)
    obj = bpy.context.object
    obj.name = name
    return finish(obj, mat)


def ball(name, size, loc, mat, rot=(0, 0, 0)):
    """A ball stretched to size (x, y, z)."""
    # (16 x 10 is round enough at a gun's size, and keeps a gun full of knuckles and skulls light for phones.)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=loc, rotation=rot, segments=16, ring_count=10)
    obj = bpy.context.object
    obj.name = name
    obj.scale = [s / 2 for s in size]
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def torus(name, major, minor, loc, mat, rot=(math.pi / 2, 0, 0), keep=None):
    """A ring; keep(v) can trim it to an arc (v is a vertex position before the turn)."""
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, location=loc, rotation=rot, major_segments=32, minor_segments=8)
    obj = bpy.context.object
    obj.name = name
    if keep:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(v.co)], context="VERTS")
        bm.to_mesh(obj.data)
        bm.free()
    return finish(obj, mat)


def tube(name, points, r, mat, taper=None, radii=None, smooth=8, round_=3):
    """A smooth round tube through points (a vein, a hose, a bone), made into a mesh. taper: radius at the end, as a
    share; radii: a share for each point instead. smooth (steps between points) and round_ (roundness of its section)
    can come down for a long tube with many points, like a coil, to keep the triangle count low."""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = r
    curve.bevel_resolution = round_
    curve.resolution_u = smooth
    curve.use_fill_caps = True
    spline = curve.splines.new("NURBS")
    spline.points.add(len(points) - 1)
    for k, p in enumerate(points):
        spline.points[k].co = (*p, 1)
        if radii is not None:
            spline.points[k].radius = radii[k]
        elif taper is not None:
            spline.points[k].radius = 1 + (taper - 1) * k / (len(points) - 1)
    spline.use_endpoint_u = True
    spline.order_u = min(4, len(points))
    obj = bpy.data.objects.new(name, curve)
    scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(o == obj)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.object
    return finish(obj, mat)


def blob(name, elements, mat, resolution=0.06):
    """Soft shapes that melt into each other (a heart, a ghost): elements are (centre, radius) or (centre, radius,
    (sx, sy, sz)) for a stretched one. Made into a mesh."""
    mb = bpy.data.metaballs.new(name)
    mb.resolution = resolution
    mb.render_resolution = resolution
    for e in elements:
        el = mb.elements.new()
        el.co = e[0]
        el.radius = e[1]
        if len(e) > 2:
            el.type = "ELLIPSOID"
            el.size_x, el.size_y, el.size_z = e[2]
    obj = bpy.data.objects.new(name, mb)
    scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(o == obj)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.object
    return finish(obj, mat)


def text(name, body, size, loc, mat, rot=(0, 0, 0), depth=0.02, align="CENTER"):
    """Raised lettering (a clock's numerals), made into a mesh: lying flat, reading from above, unless turned."""
    curve = bpy.data.curves.new(name, "FONT")
    curve.body = body
    curve.size = size
    curve.extrude = depth
    curve.align_x = align
    curve.align_y = "CENTER"
    obj = bpy.data.objects.new(name, curve)
    obj.location = loc
    obj.rotation_euler = rot
    scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(o == obj)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.object
    return finish(obj, mat, smooth=False)


def lathe(name, profile, mat, loc=(0, 0, 0), steps=40):
    """A round shape turned on a lathe (a bell): profile is (radius, height) points from bottom to top, spun round
    the up axis."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    verts = [bm.verts.new((r, 0, z)) for r, z in profile]
    for a, b in zip(verts, verts[1:]):
        bm.edges.new((a, b))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    scene.collection.objects.link(obj)
    screw = obj.modifiers.new("Lathe", "SCREW")
    screw.angle = 2 * math.pi
    screw.steps = steps
    screw.render_steps = steps
    screw.use_merge_vertices = True
    screw.use_normal_calculate = True
    sol = obj.modifiers.new("Thick", "SOLIDIFY")
    sol.thickness = 0.06
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(o == obj)
    bpy.ops.object.modifier_apply(modifier="Lathe")
    bpy.ops.object.modifier_apply(modifier="Thick")
    return finish(obj, mat)


def gear_shape(name, r, thick, teeth, mat, loc=(0, 0, 0), rot=(0, 0, 0), hole=0.0, spokes=0, tooth=None, bevel=0.0):
    """A gear lying flat (round faces up and down): r to the tips of its teeth, teeth of them. With spokes, the
    middle is cut away to a rim, a hub (hole across, if any) and that many spokes."""
    tooth = tooth or r * 0.14
    pts = []
    for k in range(teeth):
        a0 = 2 * math.pi * k / teeth
        step = 2 * math.pi / teeth
        for frac, rr in ((0.0, r - tooth), (0.18, r), (0.5, r), (0.68, r - tooth)):
            a = a0 + step * frac
            pts.append((math.cos(a) * rr, math.sin(a) * rr))
    body = prism(name, pts, -thick / 2, thick / 2, mat, bevel=bevel)
    everything = [body]
    if spokes:
        # Cut the middle out down to a rim, then a hub and spokes across the hole.
        inner = r - tooth - r * 0.12
        _cut(body, cyl(name + "Cut", inner, thick * 3, (0, 0, 0), mat, rot=(0, 0, 0), verts=48))
        everything.append(cyl(name + "Hub", r * 0.24, thick * 1.3, (0, 0, 0), mat, rot=(0, 0, 0), verts=24))
        for k in range(spokes):
            everything.append(box(name + "Spoke", (inner * 2.04, r * 0.1, thick * 0.8), (0, 0, 0), mat, rot=(0, 0, math.pi * k / spokes)))
    if hole:
        for obj in everything:
            _cut(obj, cyl(name + "Hole", hole / 2, thick * 4, (0, 0, 0), mat, rot=(0, 0, 0), verts=20))
    place = Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4()
    for obj in everything:
        obj.matrix_world = place @ obj.matrix_world
    return everything


def _cut(obj, cutter):
    """Takes cutter's shape out of obj, and throws the cutter away (it was never a part)."""
    parts.remove(cutter)
    mod = obj.modifiers.new("Cut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(o == obj)
    bpy.ops.object.modifier_apply(modifier="Cut")
    bpy.data.objects.remove(cutter)


# Pieces (a level kit, a creature in parts) ----------------------------------------------------------------
# tag(piece) marks every part made since the last tag as belonging to that piece (export_pieces.py joins each piece
# into one mesh). offset moves them over, so a kit's pieces sit apart while they're baked (they'd shade each other).
# joint (where a creature's limb turns, in Blender's axes) and role are passed on to the rig.
_tagged = [0]


def tag(piece, offset=(0, 0, 0), joint=None, role=None, spin=None):
    new = [p for p in parts[_tagged[0]:] if p.name in bpy.data.objects]
    _tagged[0] = len(parts)
    for p in new:
        p["piece"] = piece
        if joint is not None:
            p["joint"] = joint
        if role:
            p["role"] = role
        if spin is not None:
            p["spin"] = spin
        p.location = Vector(p.location) + Vector(offset)
    return new


# The photo studio -------------------------------------------------------------------------------------
def studio(target=(0.4, 0, 0.1)):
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
        obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()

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
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 60
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam


def shoot(name, loc, target=(0.55, 0, 0.0)):
    cam = scene.camera
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)


def save(gun):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, gun + ".blend"))
    print("done", len(parts), "parts")


def showcase(prefix, target, scale):
    """Front, side and top shots of something scale studs tall/wide around target (a creature, a set piece), lit by
    the studio's lamps plus a sun, through a flat (orthographic) lens so sizes read true."""
    studio(target=target)
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy = 3.0
    sun_obj = bpy.data.objects.new("Sun", sun)
    sun_obj.rotation_euler = (math.radians(40), math.radians(10), math.radians(30))
    scene.collection.objects.link(sun_obj)
    cam = scene.camera
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = scale
    scene.render.resolution_x, scene.render.resolution_y = 1000, 1000
    t = Vector(target)
    shoot(prefix + "_front.png", tuple(t + Vector((0, -40, 0))), target=tuple(t))
    shoot(prefix + "_side.png", tuple(t + Vector((40, 0, 0))), target=tuple(t))
    shoot(prefix + "_top.png", tuple(t + Vector((0, 0, 40))), target=tuple(t + Vector((0, 0.01, 0))))
    shoot(prefix + "_3q.png", tuple(t + Vector((22, -30, 20))), target=tuple(t))
