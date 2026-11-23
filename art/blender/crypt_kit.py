# The Crypt's (floor 1's) room kit, built in Blender from code the way clockwork_kit.py and garden_kit.py build floors
# 4 and 5's. Eight pieces, each its own mesh (export_pieces.py gives each one its own texture), named Kit_<piece> as
# the placement script looks for them (anywhere inside ServerStorage.CryptKit). Each is built standing on z = 0 at
# its middle; the export moves every origin to the middle of its box, which is where the placement script sets
# Size and CFrame from. Blender's -Y is Roblox's -Z (the "front"), Blender's +Y the side the game's camera is on.
# Sizes (Roblox X x Y x Z, studs), made to sit where today's plain parts are:
#   Kit_WallCap8   8 x 0.55 x 2.6     one repeat of the wall-top edging (two coping stones), running along X; its
#                                     bottom goes at the old Cap's bottom (y 7.95). Laid end to end, stretched a
#                                     little to fill a wall's length plus 0.6.
#   Kit_WallCap16  16 x 0.55 x 2.6    the same, two repeats (half as many pieces on long walls).
#   Kit_Corner     3 x 0.75 x 3       a square capstone with a sloped top, laid where two caps meet at a right
#                                     angle (bottom at 7.95 too): it hides the joint.
#   Kit_Pillar     5 x 8.65 x 5       plinth, octagonal shaft and capital in one: the old PillarBase + Pillar +
#                                     PillarCap. Scaled to 3.6 x 10.1 x 3.6 it is a door Post with its PostCap.
#   Kit_Coffin     3.4 x 1.82 x 6.6   body, lid and gold cross; the head (cross end) toward Roblox -Z.
#   Kit_Bones      about 3.1 x 0.95 x 2.8  three bones and two skulls, the skulls' faces toward Roblox +Z.
#   Kit_Brazier    3 x 2.6 x 3        an unlit stone bowl on a stem. The place keeps its own fire ball (1.8 across,
#                                     centred 3.4 above the floor) and light: the ball sits in the bowl's mouth.
#   Kit_Throne     7 x 7 x 4.95       a stepped dais, seat, arms and a gabled back with two pinnacles; the seat's
#                                     front toward Roblox -Z (turn it half round to face a room from its north wall).
# Run: blender -b --factory-startup -P art/blender/crypt_kit.py -- art/renders/crypt
#      (builds the kit, renders the pictures, saves art/renders/crypt/crypt_kit.blend)
#      then blender -b art/renders/crypt/crypt_kit.blend -P art/blender/export_pieces.py -- art/export crypt_kit
#      (writes art/export/crypt_kit.glb and a crypt_kit_Kit_<piece>.png texture per piece; save the ROBLOX piece lines
#      it prints to art/export/crypt_kit_sizes.txt)
# The pictures: crypt_kit_game.png (all eight in a mock boss room, from the game's camera: 64 up, 26 back, a 70 degree
# tall view) and crypt_kit_close.png (a closer look). The mock room (floor, walls, the place's fire balls) is never
# exported: export_pieces.py keeps only tagged pieces.
# (2026-11-23, step B: the pillar's four side shafts dropped, the bones darkened and made 1.2 times bigger, the 16-stud
# cap, corner block, brazier and throne added, and the pieces renamed Kit_<piece>. No door arch or banner: from the
# overhead camera an arch would hide the doorway's gates and players, and a banner on the far wall shows as a slot.)
import math
import os
import random
import sys

import bmesh
import bpy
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


# The palette the plain parts were recoloured to in step A (2026-11-23); nothing glows, nothing is pale.
CAP_STONE = stone("CapStone", (92, 84, 84))
PILLAR_STONE = stone("PillarStone", (150, 140, 130))
BASE_STONE = stone("BaseStone", (92, 84, 84))
COFFIN_WOOD = wood("CoffinWood", (78, 52, 38))
LID_WOOD = wood("LidWood", (70, 46, 34))
GOLD = material("Gold", srgb(176, 140, 70), rough=0.35, metal=0.8)
IRON = material("Iron", srgb(52, 50, 58), rough=0.5, metal=0.8)
BONE = stone("Bone", (130, 120, 104), spread=0.05, scale=2.0, rough=0.7)
SOCKET = material("Socket", srgb(44, 38, 38), rough=0.9)
SLATE = stone("BrazierSlate", (70, 66, 80), spread=0.06, scale=1.2)
ASH = stone("Ash", (44, 38, 40), spread=0.12, scale=3.0)
THRONE_STONE = stone("ThroneStone", (58, 48, 74), spread=0.06)
BACK_STONE = stone("ThroneBack", (52, 42, 68), spread=0.06)
VELVET = material("Velvet", srgb(70, 34, 58), rough=0.95)
PANEL = material("ThronePanel", srgb(38, 30, 50), rough=0.9)


# Shapes (flat-shaded, hidden undersides left off) ----------------------------------------------------------------------
def _cull_ground(bm):
    """Removes the faces lying flat on the object's lowest level, facing down (it stands on something: never seen)."""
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
    """Rings of points (each counter-clockwise seen from above, the same number in each), joined by quads. Going up and
    out the quads face out; a profile that turns over a rim and back down inside faces in there (it stays one
    surface). A ring the same as the next makes no faces."""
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
    """A regular n-sided ring, its flats facing the axes (for 4, 8 or 12 sides), counter-clockwise from above."""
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


def slab_y(name, outline, y0, y1, mat, back=True):
    """A convex outline of (x, z) points pushed from y0 (its front) back to y1, its bottom left off. back=False leaves
    off the face against a wall too."""
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in outline]
    b = [bm.verts.new((x, y1, z)) for x, z in outline]
    n = len(outline)
    for j in range(n):
        k = (j + 1) % n
        bm.faces.new((a[j], a[k], b[k], b[j]))
    bm.faces.new(a)
    back_face = bm.faces.new(b)
    obj = bm_obj(name, bm, mat, convex=True, cull=False)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    lo = min(v.co.z for v in bm.verts)
    bad = [f for f in bm.faces if (f.normal.z < -0.99 and all(v.co.z <= lo + 1e-4 for v in f.verts))
           or (not back and f.normal.y > 0.99)]
    bmesh.ops.delete(bm, geom=bad, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def spire(name, cx, cy, half, z0, z1, z2, mat):
    """A square shaft from z0 to z1 with a pyramid on top to z2 (open at the bottom: it stands on something)."""
    bm = bmesh.new()
    sq = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    lo = [bm.verts.new((cx + sx * half, cy + sy * half, z0)) for sx, sy in sq]
    hi = [bm.verts.new((cx + sx * half, cy + sy * half, z1)) for sx, sy in sq]
    tip = bm.verts.new((cx, cy, z2))
    for j in range(4):
        k = (j + 1) % 4
        bm.faces.new((lo[j], lo[k], hi[k], hi[j]))
        bm.faces.new((hi[j], hi[k], tip))
    return bm_obj(name, bm, mat, convex=True, cull=False)


def flat_face(name, pts, normal, mat):
    """One flat face through pts, turned to face normal (a painted-on panel)."""
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new(p) for p in pts])
    bm.normal_update()
    if f.normal.dot(Vector(normal)) < 0:
        f.normal_flip()
    return bm_obj(name, bm, mat, cull=False)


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


# Wall cap edging: coping stones 4 long, each with a gabled (weathered) top and a V-shaped joint between them and at
# each end (the feet run the full length, so the piece's size is exact and repeats butt together), overhanging the
# 2-thick wall by 0.3 on each side like the old Cap. The 8 is two stones, the 16 four.
COPING = [(-1.3, 0.0), (1.3, 0.0), (1.3, 0.2), (0.8, 0.38), (0.0, 0.55), (-0.8, 0.38), (-1.3, 0.2)]


def coping_run(length):
    for k in range(int(length // 4)):
        x0 = -length / 2 + 4 * k
        bar_x("Coping", x0, x0 + 4, COPING, CAP_STONE, inset=0.06)


coping_run(8)
file_piece("Kit_WallCap8", 8)
coping_run(16)
file_piece("Kit_WallCap16", 16)

# Corner block: a square capstone a little taller than the cap, its top sloped to a flat like the cap's ridge.
loft("CornerStone", [poly(4, a, z, turn=math.pi / 4) for a, z in ((1.5, 0.0), (1.5, 0.5), (1.0, 0.75))], CAP_STONE, top=True)
file_piece("Kit_Corner", 3)

# Pillar: a square plinth, an octagonal shaft with a moulded foot, a ring halfway, a flared capital and a square
# abacus with a sloped (weathered) cushion on top, which is what the game's camera mostly sees.
block("Plinth", (5, 5, 0.55), (0, 0, 0.275), BASE_STONE, bevel=0.07)
loft("Shaft", [poly(8, a, z) for a, z in (
    (2.15, 0.55), (1.95, 0.85), (1.6, 0.95), (1.6, 3.85), (1.78, 3.95), (1.78, 4.2), (1.6, 4.3), (1.6, 7.0), (2.2, 7.95))],
    PILLAR_STONE)
block("Abacus", (4.9, 4.9, 0.35), (0, 0, 8.125), BASE_STONE, bevel=0.06, cull=False)
loft("Cushion", [poly(4, a, z, turn=math.pi / 4) for a, z in ((2.3, 8.3), (1.45, 8.65))], BASE_STONE, top=True)
file_piece("Kit_Pillar", 5)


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
file_piece("Kit_Coffin", 3.4)


# Bone pile: three long bones (a shaft and a knob at each end), two skulls (a low ball with dark eye sockets and a
# nose, on the facet that faces the camera). Built at the preview's size, then made 1.2 times bigger.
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


_first_bone = len(parts)
bone(1.8, -0.2, -0.45, 0.35)
bone(1.7, 0.55, 0.2, -1.1)
bone(1.6, 0.05, -0.15, 1.35, lift=0.2, tilt=0.08)
skull(-0.75, 0.45, 0.35)
skull(0.75, -0.65, -0.7, size=0.9)
for o in parts[_first_bone:]:
    o.data.transform(Matrix.Scale(1.2, 4))
file_piece("Kit_Bones", 3.8)

# Brazier: a chamfered square foot, a slim octagonal stem with a collar, a twelve-sided stone bowl with an iron rim
# that turns over and down inside to a heap of dark ash. Unlit: the place's own fire ball (1.8 across, its middle 3.4
# up) sits in the mouth, its bottom (2.5 up) 0.1 above the ash heap's top and inside the
# rim (2.6 up, 2.5 across inside).
loft("Foot", [poly(4, a, z, turn=math.pi / 4) for a, z in ((1.2, 0.0), (1.2, 0.22), (1.02, 0.32))], SLATE, top=True)
loft("Stem", [poly(8, a, z) for a, z in ((0.75, 0.32), (0.4, 0.62), (0.5, 1.5))], SLATE)
loft("Collar", [poly(8, 0.58, z) for z in (0.95, 1.12)], IRON, top=True, bottom=True)
loft("Bowl", [poly(12, a, z) for a, z in ((0.55, 1.45), (1.1, 1.92), (1.43, 2.4))], SLATE, bottom=True)
loft("Rim", [poly(12, a, z) for a, z in ((1.43, 2.4), (1.5, 2.4), (1.5, 2.6), (1.25, 2.6), (0.95, 2.25))], IRON)
_ash = bmesh.new()
_ring = [_ash.verts.new(p) for p in poly(12, 0.97, 2.25)]
_peak = _ash.verts.new((0, 0, 2.4))
for j in range(12):
    _ash.faces.new((_ring[j], _ring[(j + 1) % 12], _peak))
bm_obj("Ash", _ash, ASH, cull=False, convex=True)
file_piece("Kit_Brazier", 3)

# Throne: two dais steps, a seat with a velvet cushion between two arms, and a tall back with a pointed gable and a
# dark lancet panel, flanked by two pinnacles. Seat front toward -Y (Roblox -Z); the back stands at +Y.
D = 4.95 / 2  # (half the depth: the box runs y -D to +D)
BACK_Y = D - 1.2  # (the back slab's front face)
block("DaisLow", (7, 2 * D, 0.45), (0, 0, 0.225), THRONE_STONE, bevel=0.05)
block("DaisHigh", (6.2, D + 1.95, 0.45), (0, (D - 1.95) / 2, 0.675), THRONE_STONE, bevel=0.05)
block("Seat", (3.8, BACK_Y + 1.55, 1.0), (0, (BACK_Y - 1.55) / 2, 1.4), THRONE_STONE)
block("Cushion", (3.6, BACK_Y + 1.5 - 0.05, 0.25), (0, (BACK_Y - 1.5 - 0.05) / 2, 2.02), VELVET, bevel=0.08)
for s in (-1, 1):
    block("Arm", (0.75, BACK_Y + 1.6, 2.0), (s * 2.275, (BACK_Y - 1.6) / 2, 1.9), THRONE_STONE)
    block("ArmTop", (0.95, BACK_Y + 1.8, 0.2), (s * 2.275, (BACK_Y - 1.8) / 2, 3.0), BACK_STONE, bevel=0.05)
    spire("ArmFinial", s * 2.275, -1.55, 0.22, 3.1, 3.3, 3.75, BACK_STONE)
    spire("Pinnacle", s * 3.05, BACK_Y + 0.6, 0.42, 0.9, 5.3, 6.4, BACK_STONE)
slab_y("Back", [(-2.65, 0.9), (2.65, 0.9), (2.65, 5.5), (0.0, 7.0), (-2.65, 5.5)], BACK_Y, D, BACK_STONE, back=False)
# (The lancet panel: a pointed arch painted just in front of the back's face, above the cushion.)
# (Each side of the point is an arc about the other side's foot, like a real lancet, squashed to 0.55 of its height.)
_side = [(-1.55 + 3.1 * math.cos(math.radians(a)), 4.6 + 0.55 * 3.1 * math.sin(math.radians(a))) for a in (15, 30, 45)]
_arch = [(1.55, 2.2), (1.55, 4.6)] + _side + [(0.0, 4.6 + 0.55 * 3.1 * math.sin(math.radians(60)))] \
    + [(-x, z) for x, z in reversed(_side)] + [(-1.55, 4.6), (-1.55, 2.2)]
flat_face("Panel", [(x, BACK_Y - 0.015, z) for x, z in _arch], (0, -1, 0), PANEL)
file_piece("Kit_Throne", 7)


# Triangle counts (as exported: modifiers applied) --------------------------------------------------------------------
def tris(col):
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for o in col.objects:
        me = o.evaluated_get(dg).to_mesh()
        n += sum(len(p.vertices) - 2 for p in me.polygons)
        o.evaluated_get(dg).to_mesh_clear()
    return n


def extent(col):
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in col.objects:
        me = o.evaluated_get(dg).to_mesh()
        pts += [o.matrix_world @ v.co for v in me.vertices]
        o.evaluated_get(dg).to_mesh_clear()
    return [max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3)]


for name, col in KIT.items():
    x, y, z = extent(col)
    print("TRIS %s %d  size (Roblox X Y Z) %.3f %.3f %.3f" % (name, tris(col), x, z, y))


# The preview room: a mock boss room on slate tiles, a copy of every piece -------------------------------------------
ROOM = bpy.data.collections.new("PreviewRoom")
scene.collection.children.link(ROOM)


def into(obj):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    ROOM.objects.link(obj)
    if obj in parts:
        parts.remove(obj)  # (preview only: never a piece)
    return obj


def plain(name, size, loc, mat):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.scale = size
    o.data.materials.append(mat)
    o.name = name
    return into(o)


def place(piece, loc, rot=0.0, scale=(1, 1, 1)):
    e = bpy.data.objects.new(piece + "Copy", None)
    e.instance_type = "COLLECTION"
    e.instance_collection = KIT[piece]
    e.location, e.rotation_euler, e.scale = loc, (0, 0, rot), scale
    ROOM.objects.link(e)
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
FIRE = material("PlaceFireBall", srgb(255, 140, 50), rough=0.5, glow=6.0)


def floor(x0, x1, y0, y1):
    plain("Slab", (x1 - x0, y1 - y0, 0.5), ((x0 + x1) / 2, (y0 + y1) / 2, -0.3), SLAB)
    for i in range(int((x1 - x0) // 4)):
        for j in range(int((y1 - y0) // 4)):
            plain("Tile", (3.84, 3.84, 0.1), (x0 + 2 + 4 * i, y0 + 2 + 4 * j, -0.05), TILE)


def caps(a0, a1, at, along_x):
    """Caps over a wall from a0 to a1 (plus 0.3 at each end), as many 16s as fit, an 8 for what's left, all stretched
    to fill (what a placement script would do)."""
    length = a1 - a0 + 0.6
    n16 = int(length // 16)
    n8 = 1 if length - 16 * n16 >= 4 else 0
    if n16 + n8 == 0:
        n8 = 1
    stretch = length / (16 * n16 + 8 * n8)
    pos = a0 - 0.3
    for piece, size in [("Kit_WallCap16", 16)] * n16 + [("Kit_WallCap8", 8)] * n8:
        mid = pos + size * stretch / 2
        pos += size * stretch
        loc = (mid, at, 7.95) if along_x else (at, mid, 7.95)
        place(piece, loc, rot=0 if along_x else math.pi / 2, scale=(stretch, 1, 1))


def wall_x(x0, x1, y):
    plain("Wall", (x1 - x0, 2, 8), ((x0 + x1) / 2, y, 4), WALL)
    caps(x0, x1, y, True)


def wall_y(x, y0, y1):
    plain("Wall", (2, y1 - y0, 8), (x, (y0 + y1) / 2, 4), WALL)
    caps(y0, y1, x, False)


def fire_ball(x, y):
    """The place's own fire ball over a brazier (not part of the kit), and its light."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.9, location=(x, y, 3.4), segments=24, ring_count=14)
    o = bpy.context.object
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.materials.append(FIRE)
    o.name = "PlaceFireBall"
    into(o)
    lamp = bpy.data.lights.new("PlaceFireLight", "POINT")
    lamp.energy = 900
    lamp.color = (1.0, 0.6, 0.3)
    lamp.shadow_soft_size = 0.9
    lo = bpy.data.objects.new("PlaceFireLight", lamp)
    lo.location = (x, y, 3.4)
    ROOM.objects.link(lo)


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
    scene.cycles.samples = 96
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


def render(path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


if PREVIEW:
    # A boss room's north end: the back wall (far from the camera) with the throne against it between two braziers,
    # a side wall each way (the right one with a doorway between two posts), the corner blocks where the caps meet,
    # four pillars, two coffins and two bone piles.
    floor(-28, 28, -20, 20)
    wall_x(-22, 22, -13)
    wall_y(-21, -12, 12)
    wall_y(21, -12, -3)
    wall_y(21, 5, 12)
    for x in (-21, 21):
        place("Kit_Corner", (x, -13, 7.95))
    for y in (-3, 5):
        place("Kit_Pillar", (21, y, 0), scale=(0.72, 0.72, 10.1 / 8.65))  # (a door post)
    for x in (-10, 10):
        for y in (-5, 6):
            place("Kit_Pillar", (x, y, 0))
    place("Kit_Throne", (0, -12 + D, 0), rot=math.pi)  # (half round: facing the room from the north wall)
    for x in (-6, 6):
        place("Kit_Brazier", (x, -9.5, 0))
        fire_ball(x, -9.5)
    place("Kit_Coffin", (-16, 2, 0))
    place("Kit_Coffin", (15, 9, 0), rot=math.pi / 2)
    place("Kit_Bones", (-4.5, 3.5, 0), rot=0.3)
    place("Kit_Bones", (14.5, -7.5, 0), rot=-0.6)

    cam = light_rig()
    # The game's camera: 64 up and 26 back (Roblox +Z, Blender +Y) from the point it looks at, a 70 degree tall view.
    look = Vector((0, -1, 0))
    cam.location = look + Vector((0, 26, 64))
    cam.rotation_euler = (look - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle_y = math.radians(70)
    bpy.context.view_layer.update()
    # (A 1080p screen at twice its size, about 22 pixels a stud; only the room is kept, at the scale the full frame
    # gives.)
    corners = [Vector((x, y, z)) for x in (-23, 23) for y in (-15, 14) for z in (0, 10)]
    pts = [world_to_camera_view(scene, cam, c) for c in corners]
    scene.render.use_border = True
    scene.render.use_crop_to_border = True
    scene.render.border_min_x = max(0, min(p.x for p in pts) - 0.01)
    scene.render.border_max_x = min(1, max(p.x for p in pts) + 0.01)
    scene.render.border_min_y = max(0, min(p.y for p in pts) - 0.01)
    scene.render.border_max_y = min(1, max(p.y for p in pts) + 0.01)
    scene.render.resolution_x, scene.render.resolution_y = 3840, 2160
    render(os.path.join(OUT, "crypt_kit_game.png"))

    # The closer shot: lower, from the camera's side, on the throne end.
    scene.render.use_border = False
    scene.render.resolution_x, scene.render.resolution_y = 1800, 1100
    cam.data.sensor_fit = "AUTO"
    cam.data.lens = 28
    target = Vector((0, -6, 3.0))
    cam.location = Vector((6, 16, 14))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.cycles.samples = 128
    render(os.path.join(OUT, "crypt_kit_close.png"))

save("crypt_kit")
