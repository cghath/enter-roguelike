# The Crypt's (floor 1's) first four kit pieces, built in Blender from code the way clockwork_kit.py and garden_kit.py
# build floors 4 and 5's: a wall-top edging stone (one 8-stud repeat), a clustered stone pillar (one piece for both the
# boss room's Pillar and the door Post, scaled), a coffin, and a pile of bones with two skulls. Each is its own piece
# (export_pieces.py makes each one mesh with its own texture), standing on z = 0 at its middle, its front to +Y (the
# side the game's camera sees: it sits 26 studs toward Roblox +Z), anything long lying along Blender Y (Roblox Z).
# Sizes (Roblox X x Y x Z, studs), made to sit where today's plain parts are:
#   CryptWallCap  8 x 0.55 x 2.6  one repeat; its bottom at the old Cap's bottom (y 7.95). Laid end to end along a
#                                 wall (kitRun in Garden.lua does it), each stretched a little to fill the run.
#   CryptPillar   5 x 8.65 x 5    base, shaft and capital in one: the old PillarBase + Pillar + PillarCap (its top
#                                 0.05 above the old cap's). Scaled to 3.6 x 10.1 x 3.6 it is a door Post with its
#                                 PostCap. The shaft stays inside 4 x 4 (3 x 3 when scaled), so the invisible
#                                 collision part is unchanged.
#   CryptCoffin   3.4 x 1.82 x 6.6  body, lid and gold cross; the head (cross end) toward Roblox -Z.
#   CryptBones    about 3 x 1 x 3 three bones and two skulls.
# Run: blender -b --factory-startup -P art/blender/crypt_kit.py -- art/renders/crypt
#      (builds the kit, renders the preview pictures, saves art/renders/crypt/crypt_kit.blend)
#      then blender -b art/renders/crypt/crypt_kit.blend -P art/blender/export_pieces.py -- art/export crypt_kit
#      (writes art/export/crypt_kit.glb; save the ROBLOX piece lines it prints to art/export/crypt_kit_sizes.txt)
# The preview pictures: crypt_game_compare.png (the game's camera, before | after), crypt_phone.png (the after scene at
# a phone's 4 pixels per stud) and crypt_phone_x4.png (before | after at phone size, blown up 4 times so the pixels
# show), crypt_beauty.png (a closer look). The mock room (floor, walls, plain parts, labels) is never exported:
# export_pieces.py keeps only tagged pieces.
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

random.seed(11)
PREVIEW = "--no-preview" not in sys.argv


# Materials ---------------------------------------------------------------------------------------------------------
def stone(name, rgb, spread=0.07, scale=0.7, rough=0.9):
    """A stone colour blotched a few percent lighter and darker, the blotches sized in studs (not per part)."""
    light = srgb(*[min(255, c * (1 + spread)) for c in rgb])
    dark = srgb(*[c * (1 - spread) for c in rgb])
    m = material(name, srgb(*rgb), rough=rough)
    nt = m.node_tree
    coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 3
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[0].color = (*dark, 1)
    ramp.color_ramp.elements[1].position = 0.7
    ramp.color_ramp.elements[1].color = (*light, 1)
    nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    return m


def wood(name, rgb):
    """Wood with its grain running along Y (a coffin's length)."""
    m = material(name, srgb(*rgb), rough=0.75)
    nt = m.node_tree
    coord = nt.nodes.new("ShaderNodeTexCoord")
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    wave.inputs["Scale"].default_value = 1.6
    wave.inputs["Distortion"].default_value = 1.5
    wave.inputs["Detail"].default_value = 1
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*srgb(*[c * 0.78 for c in rgb]), 1)
    ramp.color_ramp.elements[1].color = (*srgb(*[min(255, c * 1.08) for c in rgb]), 1)
    nt.links.new(coord.outputs["Object"], wave.inputs["Vector"])
    nt.links.new(wave.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    return m


# The palette the Mason is recolouring the plain parts to (2026-11-23 brief); nothing glows.
CAP_STONE = stone("CapStone", (92, 84, 84))
PILLAR_STONE = stone("PillarStone", (150, 140, 130))
BASE_STONE = stone("BaseStone", (92, 84, 84))
COFFIN_WOOD = wood("CoffinWood", (78, 52, 38))
LID_WOOD = wood("LidWood", (70, 46, 34))
GOLD = material("Gold", srgb(176, 140, 70), rough=0.35, metal=0.8)
IRON = material("Iron", srgb(52, 50, 58), rough=0.5, metal=0.8)
BONE = stone("Bone", (150, 140, 120), spread=0.05, scale=2.0, rough=0.7)
SOCKET = material("Socket", srgb(48, 42, 42), rough=0.9)


# Shapes (flat-shaded, hidden undersides left off) ----------------------------------------------------------------------
def _cull_ground(bm):
    """Removes the faces lying flat on the object's lowest level, facing down (it stands on the floor: never seen)."""
    bm.normal_update()
    lo = min(v.co.z for v in bm.verts)
    bad = [f for f in bm.faces if f.normal.z < -0.99 and all(v.co.z <= lo + 1e-4 for v in f.verts)]
    bmesh.ops.delete(bm, geom=bad, context="FACES")


def _flat(obj):
    for p in obj.data.polygons:
        p.use_smooth = False
    mod = obj.modifiers.get("Normals")
    if mod:
        obj.modifiers.remove(mod)
    return obj


def bm_obj(name, bm, mat, bevel=0.0, smooth=False, cull=True, convex=False):
    if convex:
        # (A convex shape: every face turned to face away from its middle.)
        bm.normal_update()
        mid = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
        for f in bm.faces:
            if (f.calc_center_median() - mid).dot(f.normal) < 0:
                f.normal_flip()
    if cull:
        _cull_ground(bm)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    scene.collection.objects.link(obj)
    finish(obj, mat, bevel=bevel, segments=1, smooth=smooth)
    return obj if smooth else _flat(obj)


def loft(name, rings, mat, top=False, bottom=False, smooth=False, cull=False):
    """Rings of points (each counter-clockwise seen from above, the same number in each), bottom to top, joined by
    quads facing out. A ring the same size as the next at the same height makes a flat step."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for a, b in zip(vs, vs[1:]):
        for j in range(n):
            k = (j + 1) % n
            if (a[j].co - b[j].co).length < 1e-6 and (a[k].co - b[k].co).length < 1e-6:
                continue
            bm.faces.new((a[j], a[k], b[k], b[j]))
    if top:
        bm.faces.new(vs[-1])
    if bottom:
        bm.faces.new(list(reversed(vs[0])))
    return bm_obj(name, bm, mat, smooth=smooth, cull=cull)


def poly(n, apothem, z, cx=0.0, cy=0.0, turn=None):
    """A regular n-sided ring, its flats facing the axes (for 8 sides), counter-clockwise from above."""
    turn = math.pi / n if turn is None else turn
    r = apothem / math.cos(math.pi / n)
    return [(cx + r * math.cos(turn + 2 * math.pi * k / n), cy + r * math.sin(turn + 2 * math.pi * k / n), z) for k in range(n)]


def block(name, size, loc, mat, bevel=0.0, rot=(0, 0, 0), cull=True):
    obj = box(name, size, loc, mat, bevel=bevel, rot=rot, segments=1)
    if cull:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.transform(obj.matrix_world)
        _cull_ground(bm)
        bm.transform(obj.matrix_world.inverted())
        bm.to_mesh(obj.data)
        bm.free()
    return _flat(obj)


def bar_x(name, x0, x1, profile, mat, inset=0.0):
    """A stone bar along X with a cross-section profile of (y, z) points (convex), its bottom left off. inset pulls
    the ends in above the bottom, so two bars laid end to end show a V-shaped joint while their feet still touch."""
    bm = bmesh.new()
    a = [bm.verts.new((x0 + (inset if z > 0 else 0), y, z)) for y, z in profile]
    b = [bm.verts.new((x1 - (inset if z > 0 else 0), y, z)) for y, z in profile]
    n = len(profile)
    for j in range(n):
        k = (j + 1) % n
        bm.faces.new((a[j], a[k], b[k], b[j]))
    bm.faces.new(a)
    bm.faces.new(b)
    return bm_obj(name, bm, mat, convex=True)


def bake_into(obj, m):
    """Moves an object's mesh by a matrix, leaving it at the origin (so later offsets are simple)."""
    obj.data.transform(m @ obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)


# The pieces ------------------------------------------------------------------------------------------------------
KIT = {}
SPOT_X = [0.0]
ROW_Y = -300.0  # the pieces themselves sit in a row far from the preview room; the room shows copies of them


def file_piece(name, width):
    x = SPOT_X[0] + width / 2
    SPOT_X[0] += width + 4
    spot = Vector((x, ROW_Y, -200))  # (below the preview floor, so no camera sees them)
    new = tag(name, tuple(spot))
    col = bpy.data.collections.new(name)
    scene.collection.children.link(col)
    for p in new:
        col.objects.link(p)
        scene.collection.objects.unlink(p)
    col.instance_offset = spot
    KIT[name] = col


# Wall cap edging: two coping stones per 8-stud repeat, each with a gabled (weathered) top and a V-shaped joint
# between them and at each end (the feet run the full 8, so the piece's size is exactly 8 and repeats butt together),
# overhanging the 2-thick wall by 0.3 on each side like the old Cap.
COPING = [(-1.3, 0.0), (1.3, 0.0), (1.3, 0.2), (0.8, 0.38), (0.0, 0.55), (-0.8, 0.38), (-1.3, 0.2)]
for x0, x1 in ((-4.0, 0.0), (0.0, 4.0)):
    bar_x("Coping", x0, x1, COPING, CAP_STONE, inset=0.06)
file_piece("CryptWallCap", 8)

# Pillar: a square plinth, an octagonal shaft with a moulded foot, a ring halfway, a flared capital and a square
# abacus on top; four slim shafts on the diagonal faces make it a clustered gothic column.
block("Plinth", (5, 5, 0.55), (0, 0, 0.275), BASE_STONE, bevel=0.07)
loft("Shaft", [poly(8, a, z) for a, z in (
    (2.15, 0.55), (1.95, 0.85), (1.6, 0.95), (1.6, 3.85), (1.78, 3.95), (1.78, 4.2), (1.6, 4.3), (1.6, 7.0), (2.2, 7.95))],
    PILLAR_STONE)
for k in range(4):
    a = math.pi / 4 + k * math.pi / 2
    cx, cy = math.cos(a) * 1.74, math.sin(a) * 1.74
    loft("Colonette", [poly(6, 0.28, z, cx, cy, turn=0) for z in (0.9, 7.05)], PILLAR_STONE, smooth=True)
block("Abacus", (4.9, 4.9, 0.35), (0, 0, 8.125), BASE_STONE, bevel=0.06, cull=False)
# (The game's camera sees mostly the top, so the top is a sloped, weathered cushion rather than a flat slab.)
loft("Cushion", [poly(4, a, z, turn=math.pi / 4) for a, z in ((2.3, 8.3), (1.45, 8.65))], BASE_STONE, top=True)
file_piece("CryptPillar", 5)


# Coffin: the classic six-sided outline, widest at the shoulders, on a little skirt; a chamfered lid; iron handles;
# a flat gold cross toward the head (-Y).
def coffin_outline(w_sh, w_head, w_foot, length, z, sh=0.28):
    h = length / 2
    ys = -h + length * sh
    return [(w_head / 2, -h, z), (w_sh / 2, ys, z), (w_foot / 2, h, z), (-w_foot / 2, h, z), (-w_sh / 2, ys, z), (-w_head / 2, -h, z)]


BODY = (3.2, 2.3, 2.0, 6.4)
SKIRT = (3.36, 2.44, 2.14, 6.56)
loft("Body", [coffin_outline(*SKIRT, 0.0), coffin_outline(*SKIRT, 0.18), coffin_outline(*BODY, 0.18), coffin_outline(*BODY, 1.4)], COFFIN_WOOD)
LID = (3.4, 2.45, 2.15, 6.6)
LID_TOP = (2.72, 1.96, 1.72, 5.94)
loft("Lid", [coffin_outline(*LID, 1.4), coffin_outline(*LID, 1.55), coffin_outline(*LID_TOP, 1.72)], LID_WOOD, top=True)
block("CrossLong", (0.42, 2.1, 0.1), (0, -1.05, 1.77), GOLD)
block("CrossBar", (1.5, 0.42, 0.1), (0, -1.55, 1.77), GOLD)
# (Handles on the long straight sides, from the shoulders to the foot, turned to follow the taper.)
y_sh, y_ft = -3.2 + 6.4 * 0.28, 3.2
for y in (-0.5, 1.7):
    t = (y - y_sh) / (y_ft - y_sh)
    half = 1.6 + (1.0 - 1.6) * t
    slope = math.atan2(1.6 - 1.0, y_ft - y_sh)
    for s in (-1, 1):
        block("Handle", (0.12, 0.9, 0.12), (s * (half + 0.07), y, 0.85), IRON, rot=(0, 0, s * slope), cull=False)
file_piece("CryptCoffin", 3.4)


# Bone pile: three long bones (a shaft and a knob at each end), two skulls (a low ball with dark eye sockets and a
# nose, on the facet that faces the camera).
def bone(length, x, y, yaw, lift=0.0, tilt=0.0):
    m = Matrix.Translation((x, y, 0.12 + lift)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
    shaft = loft("BoneShaft", [[(0.09 * math.cos(a), 0.09 * math.sin(a), z) for a in (math.pi / 2, math.pi * 7 / 6, math.pi * 11 / 6)]
                              for z in (-length / 2 + 0.15, length / 2 - 0.15)], BONE)
    bake_into(shaft, m @ Matrix.Rotation(-math.pi / 2, 4, "X"))
    for s in (-1, 1):
        knob = block("BoneKnob", (0.36, 0.26, 0.22), (0, s * (length / 2 - 0.1), 0), BONE, cull=False)
        bake_into(knob, m)
        bm = bmesh.new()
        bm.from_mesh(knob.data)
        if lift == 0 and tilt == 0:
            # (Lying flat: its underside is on the floor, never seen.)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < 0.02 and f.normal.z < -0.9], context="FACES")
        bm.to_mesh(knob.data)
        bm.free()


def skull(x, y, yaw, size=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=6, ring_count=4, location=(0, 0, 0))
    head = bpy.context.object
    head.name = "Skull"
    finish(head, BONE)
    _flat(head)
    # (Turned so one column of facets faces +Y straight on.)
    eq = [v.co for v in head.data.vertices if abs(v.co.z) < 1e-4 or abs(abs(v.co.z) - 0.25) < 0.05]
    a0 = min((math.atan2(c.y, c.x) % (math.pi / 3)) for c in eq)
    head.data.transform(Matrix.Rotation(math.pi / 2 - (a0 + math.pi / 6), 4, "Z"))
    head.data.update()
    # The face: the upper facet facing +Y holds the eye sockets.
    vs = [v.co.copy() for v in head.data.vertices]
    face = None
    best = -2.0
    want = Vector((0, math.cos(0.4), math.sin(0.4)))
    for p in head.data.polygons:
        if p.normal.dot(want) > best:
            best, face = p.normal.dot(want), p
    n = face.normal.copy()
    origin = sum((vs[i] for i in face.vertices), Vector()) / len(face.vertices)
    up = (Vector((0, 0, 1)) - n * n.z).normalized()
    side = n.cross(up).normalized()

    def patch(name, pts):
        bm = bmesh.new()
        verts = [bm.verts.new(origin + n * 0.012 + side * u + up * v) for u, v in pts]
        f = bm.faces.new(verts)
        bm.normal_update()
        if f.normal.dot(n) < 0:
            f.normal_flip()
        return bm_obj(name, bm, SOCKET, cull=False)

    features = [head]
    for s in (-1, 1):
        features.append(patch("Eye", [(s * 0.04, -0.06), (s * 0.17, -0.06), (s * 0.17, 0.06), (s * 0.04, 0.06)]))
    features.append(patch("Nose", [(-0.035, -0.12), (0.035, -0.12), (0.0, -0.06)]))
    m = Matrix.Translation((x, y, 0.36 * size)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(0.3, 4, "X") \
        @ Matrix.Diagonal((0.92 * size, 1.05 * size, 0.82 * size, 1))
    for o in features:
        bake_into(o, m)
    bm = bmesh.new()
    bm.from_mesh(head.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z < 0.04 for v in f.verts)], context="FACES")
    bm.to_mesh(head.data)
    bm.free()


bone(1.8, -0.2, -0.45, 0.35)
bone(1.7, 0.55, 0.2, -1.1)
bone(1.6, 0.05, -0.15, 1.35, lift=0.2, tilt=0.08)
skull(-0.75, 0.45, 0.35)
skull(0.75, -0.65, -0.7, size=0.9)
file_piece("CryptBones", 3.2)


# Triangle counts (as exported: modifiers applied) --------------------------------------------------------------------
def tris(col):
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for o in col.objects:
        me = o.evaluated_get(dg).to_mesh()
        n += sum(len(p.vertices) - 2 for p in me.polygons)
        o.evaluated_get(dg).to_mesh_clear()
    return n


for name, col in KIT.items():
    print("TRIS %s %d" % (name, tris(col)))


# The preview room: a corner of a crypt room on slate tiles, today's plain parts beside the kit -----------------------
SHARED = bpy.data.collections.new("PreviewShared")
BEFORE = bpy.data.collections.new("PreviewBefore")
AFTER = bpy.data.collections.new("PreviewAfter")
for c in (SHARED, BEFORE, AFTER):
    scene.collection.children.link(c)


def into(col, obj):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    if obj in parts:
        parts.remove(obj)  # (preview only: never a piece)
    return obj


def plain(col, name, size, loc, mat, rot=(0, 0, 0), shape="box"):
    """One of today's plain Roblox parts."""
    if shape == "ball":
        bpy.ops.mesh.primitive_uv_sphere_add(radius=size[0] / 2, location=loc, segments=24, ring_count=14)
        o = bpy.context.object
        for p in o.data.polygons:
            p.use_smooth = True
        o.data.materials.append(mat)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
        o = bpy.context.object
        o.scale = size
        o.data.materials.append(mat)
    o.name = name
    return into(col, o)


def place(col, piece, loc, rot=0.0, scale=(1, 1, 1)):
    e = bpy.data.objects.new(piece + "Copy", None)
    e.instance_type = "COLLECTION"
    e.instance_collection = KIT[piece]
    e.location, e.rotation_euler, e.scale = loc, (0, 0, rot), scale
    col.objects.link(e)
    return e


SLAB = material("Slab", srgb(66, 62, 78), rough=0.95)
WALL = stone("WallStone", (132, 122, 116), spread=0.08, scale=0.35)
TILE = material("Tile", srgb(100, 96, 114), rough=0.85)
# (Each tile a shade lighter or darker, picked at random, so the floor reads as laid stone.)
_nt = TILE.node_tree
_info = _nt.nodes.new("ShaderNodeObjectInfo")
_ramp = _nt.nodes.new("ShaderNodeValToRGB")
_ramp.color_ramp.elements[0].color = (*srgb(92, 88, 106), 1)
_ramp.color_ramp.elements[1].color = (*srgb(108, 104, 122), 1)
_nt.links.new(_info.outputs["Random"], _ramp.inputs["Fac"])
_nt.links.new(_ramp.outputs["Color"], _nt.nodes["Principled BSDF"].inputs["Base Color"])
INK = material("LabelInk", srgb(200, 196, 210), rough=0.8)
P_PILLAR = material("PlainPillar", srgb(150, 140, 130), rough=0.6)
P_DARK = material("PlainDark", srgb(92, 84, 84), rough=0.6)
P_WOOD = material("PlainWood", srgb(78, 52, 38), rough=0.7)
P_GOLD = material("PlainGold", srgb(176, 140, 70), rough=0.35, metal=0.8)
P_BONE = material("PlainBone", srgb(150, 140, 120), rough=0.6)


def floor(x0, x1, y0, y1):
    o = plain(SHARED, "Slab", (x1 - x0, y1 - y0, 0.5), ((x0 + x1) / 2, (y0 + y1) / 2, -0.3), SLAB)
    for i in range(int((x1 - x0) // 4)):
        for j in range(int((y1 - y0) // 4)):
            plain(SHARED, "Tile", (3.84, 3.84, 0.1), (x0 + 2 + 4 * i, y0 + 2 + 4 * j, -0.05), TILE)
    return o


def wall_x(x0, x1, y, n_caps):
    """A 2-thick, 8-tall wall along X from x0 to x1 centred on y, its edging (after) or plain Cap (before)."""
    plain(SHARED, "Wall", (x1 - x0, 2, 8), ((x0 + x1) / 2, y, 4), WALL)
    for k in range(int((x1 - x0) // 16)):
        plain(BEFORE, "Cap", (16.6, 2.6, 0.5), (x0 + 8 + 16 * k, y, 8.2 + 0.01 * k), P_DARK)  # (no flicker where two meet)
    step = (x1 - x0 + 0.6) / n_caps
    for k in range(n_caps):
        place(AFTER, "CryptWallCap", (x0 - 0.3 + step * (k + 0.5), y, 7.95), scale=(step / 8, 1, 1))


def wall_y(x, y0, y1, n_caps):
    plain(SHARED, "Wall", (2, y1 - y0, 8), (x, (y0 + y1) / 2, 4), WALL)
    for k in range(int((y1 - y0) // 16)):
        plain(BEFORE, "Cap", (2.6, 16.6, 0.5), (x, y0 + 8 + 16 * k, 8.215 + 0.01 * k), P_DARK)
    step = (y1 - y0 + 0.6) / n_caps
    for k in range(n_caps):
        place(AFTER, "CryptWallCap", (x, y0 - 0.3 + step * (k + 0.5), 7.95), rot=math.pi / 2, scale=(step / 8, 1, 1))


def pillar_pair(x, y, post=False):
    if post:
        plain(BEFORE, "Post", (3, 3, 9.5), (x, y, 4.75), P_PILLAR)
        plain(BEFORE, "PostCap", (3.6, 3.6, 0.6), (x, y, 9.8), P_DARK)
        place(AFTER, "CryptPillar", (x, y, 0), scale=(0.72, 0.72, 10.1 / 8.65))
    else:
        plain(BEFORE, "Pillar", (4, 4, 8), (x, y, 4), P_PILLAR)
        plain(BEFORE, "PillarBase", (5, 5, 0.8), (x, y, 0.4), P_DARK)
        plain(BEFORE, "PillarCap", (5, 5, 0.6), (x, y, 8.3), P_DARK)
        place(AFTER, "CryptPillar", (x, y, 0))


def coffin_pair(x, y, rot=0.0):
    r = Matrix.Rotation(rot, 4, "Z")

    def at(dx, dy, z):
        return tuple(Vector((x, y, 0)) + r @ Vector((dx, dy, z)))

    plain(BEFORE, "Coffin", (3.2, 6.4, 1.4), at(0, 0, 0.7), P_WOOD, rot=(0, 0, rot))
    plain(BEFORE, "Lid", (3.4, 6.6, 0.3), at(0, 0, 1.55), P_WOOD, rot=(0, 0, rot))
    plain(BEFORE, "Cross", (0.5, 1.6, 0.1), at(0, -1.2, 1.75), P_GOLD, rot=(0, 0, rot))
    plain(BEFORE, "Cross", (1.6, 0.5, 0.1), at(0, -1.5, 1.75), P_GOLD, rot=(0, 0, rot))
    place(AFTER, "CryptCoffin", (x, y, 0), rot=rot)


def bones_pair(x, y, rot=0.0):
    for k in range(4):
        a = rot + random.uniform(0, math.pi)
        plain(BEFORE, "Bone", (0.3, 1.8, 0.3), (x + random.uniform(-0.9, 0.9), y + random.uniform(-0.9, 0.9), 0.15 + 0.3 * (k == 3)), P_BONE, rot=(0, 0, a))
    for dx, dy in ((-0.7, 0.5), (0.8, -0.5)):
        plain(BEFORE, "Skull", (1.0, 1.0, 1.0), (x + dx, y + dy, 0.5), P_BONE, shape="ball")
    place(AFTER, "CryptBones", (x, y, 0), rot=rot)


def label(word, loc):
    o = text("Label" + word, word, 1.8, loc, INK, rot=(0, 0, math.pi), depth=0.03)
    o.visible_shadow = False
    return o


def light_rig():
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb(74, 74, 96), 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy = 3.0
    sun.angle = math.radians(8)
    sun.color = (1.0, 0.96, 0.9)
    so = bpy.data.objects.new("Sun", sun)
    # (From above and a little toward the camera's side, so the faces the camera sees are lit.)
    so.rotation_euler = (math.radians(-32), 0, math.radians(28))
    scene.collection.objects.link(so)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "Standard"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as e:
        print("GPU not used:", e)
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def show(col, on):
    col.hide_render = not on


def render(path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def pixels(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return a


def write(path, a):
    h, w = a.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.pixels.foreach_set(a.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    return path


def side_by_side(a, b, gap=8):
    sep = np.ones((a.shape[0], gap, 4), np.float32)
    return np.concatenate([a, sep, b], axis=1)


if PREVIEW:
    # The room corner: a back wall the camera faces, a side wall, two pillars, two coffins, two bone piles.
    floor(-28, 20, -16, 20)
    wall_x(-20, 12, -11, 4)
    wall_y(-19, -10, 6, 2)
    pillar_pair(-9, -3)
    pillar_pair(5, -3)
    coffin_pair(-13, 3)
    coffin_pair(1, 6, rot=math.pi / 2)
    bones_pair(-15.5, -7)
    bones_pair(8.5, 3.5, rot=0.8)
    lab_before = into(BEFORE, label("BEFORE", (-4, 12.5, 0.02)))
    lab_after = into(AFTER, label("AFTER", (-4, 12.5, 0.02)))
    # The beauty set, off to the side: a short run of wall, a pillar and a door post, a coffin, a bone pile.
    floor(52, 108, -16, 16)
    wall_x(64, 96, -7, 4)
    pillar_pair(70, -2)
    pillar_pair(76.5, -3.2, post=True)
    coffin_pair(84, 0.5)
    bones_pair(90.5, 1.5, rot=-0.3)
    for o in BEFORE.objects:
        if o.location.x > 40:
            o.hide_render = True  # (the beauty shot shows only the kit)

    cam = light_rig()
    # The game's camera: 64 up and 26 back (Roblox +Z, Blender +Y) from the point it looks at, a 70 degree tall view.
    look = Vector((-4, -1, 0))
    cam.location = look + Vector((0, 26, 64))
    cam.rotation_euler = (look - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle_y = math.radians(70)
    bpy.context.view_layer.update()
    # (Only the room corner is kept from the whole frame, at the scale the full frame gives.)
    corners = [Vector((x, y, z)) for x in (-21, 13) for y in (-13, 14) for z in (0, 9)]
    pts = [world_to_camera_view(scene, cam, c) for c in corners]
    scene.render.use_border = True
    scene.render.use_crop_to_border = True
    scene.render.border_min_x = max(0, min(p.x for p in pts) - 0.01)
    scene.render.border_max_x = min(1, max(p.x for p in pts) + 0.01)
    scene.render.border_min_y = max(0, min(p.y for p in pts) - 0.01)
    scene.render.border_max_y = min(1, max(p.y for p in pts) + 0.01)
    OUTS = {}
    # A 1080p screen at twice its size (about 22 pixels a stud), then a phone (375 tall: about 4 pixels a stud).
    for res, tag_ in (((3840, 2160), "desk"), ((667, 375), "phone")):
        scene.render.resolution_x, scene.render.resolution_y = res
        for which, on in (("before", BEFORE), ("after", AFTER)):
            show(BEFORE, which == "before")
            show(AFTER, which == "after")
            OUTS[(tag_, which)] = render(os.path.join(OUT, "_crypt_%s_%s.png" % (tag_, which)))
    write(os.path.join(OUT, "crypt_game_compare.png"), side_by_side(pixels(OUTS[("desk", "before")]), pixels(OUTS[("desk", "after")])))
    pa = pixels(OUTS[("phone", "after")])
    write(os.path.join(OUT, "crypt_phone.png"), pa)
    big = side_by_side(pixels(OUTS[("phone", "before")]), pa, gap=2)
    write(os.path.join(OUT, "crypt_phone_x4.png"), np.repeat(np.repeat(big, 4, axis=0), 4, axis=1))
    write(os.path.join(OUT, "crypt_game_after.png"), pixels(OUTS[("desk", "after")]))
    for p in OUTS.values():
        os.remove(p)

    # The beauty shot: low and close, from the camera's side.
    scene.render.use_border = False
    show(BEFORE, False)
    show(AFTER, True)
    lab_after.hide_render = True
    scene.render.resolution_x, scene.render.resolution_y = 1800, 1100
    cam.data.sensor_fit = "AUTO"
    cam.data.lens = 30
    target = Vector((80.5, -1.5, 3.4))
    cam.location = Vector((80.5, 23, 12.5))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.cycles.samples = 128
    render(os.path.join(OUT, "crypt_beauty.png"))

save("crypt_kit")
