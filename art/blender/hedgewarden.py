# The Hedgewarden, the Dawnlit Garden's mini boss, built in Blender from code: a hulking knight grown from clipped
# hedge. Everything that marks its FRONT is at the front: a rusted pig-snouted helm set forward on its shoulders, a
# rusted breastplate, a caged soul-lantern glowing on its chest, rusted toe-caps, and a pair of garden shears as long
# as it is tall held out in front, blades forward. Its BACK is bare clipped hedge: a flat-topped hump with nothing on
# it, so from the camera above the guarded front and the open back can't be mixed up.
# Pieces (export_pieces.py): Body (hedge torso, shoulders, back hump, breastplate), Head (the helm, role "head"),
# Lantern (the chest lantern, no role: weld it still; its glass is the glowing part), Arm (both arms and the shears
# in one piece, role "rightArm": it turns about the shoulder line, so the shears swing up and down), LeftLeg/RightLeg.
# Feet at z 0, facing -Y, about 9 studs tall, the shear tips about 9 studs in front of its middle.
# Run: blender -b --factory-startup -P art/blender/hedgewarden.py -- <out dir>
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunkit  # noqa: E402
from gunkit import *  # noqa: E402,F403


# Helpers kept in this script (gunkit is shared and is left as it is) ------------------------------------------
def icoball(name, r, loc, mat, subdiv=1, lump=0.0, seed=0, scale=(1, 1, 1)):
    """A low ball (a leaf clump, a rose) with an optional lumpy surface."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=r, location=loc)
    obj = bpy.context.object
    obj.name = name
    rng = random.Random(seed)
    for v in obj.data.vertices:
        v.co *= 1 + rng.uniform(-lump, lump)
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def tri_counts():
    """Prints each piece's triangles, with modifiers applied (what the export will have)."""
    dg = bpy.context.evaluated_depsgraph_get()
    counts = {}
    for p in parts:
        if "piece" not in p:
            continue
        ev = p.evaluated_get(dg)
        m = ev.to_mesh()
        m.calc_loop_triangles()
        counts[p["piece"]] = counts.get(p["piece"], 0) + len(m.loop_triangles)
        ev.to_mesh_clear()
    for k, v in counts.items():
        print("TRIS %s %d" % (k, v))
    print("TRIS total %d" % sum(counts.values()))


def sheet(prefix, tile=450):
    """The four showcase shots side by side (3/4, front, side, top), as the floor-4 sheets are."""
    tiles = []
    for view in ("3q", "front", "side", "top"):
        img = bpy.data.images.load(os.path.join(OUT, "%s_%s.png" % (prefix, view)))
        img.scale(tile, tile)
        px = np.empty(tile * tile * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(tile, tile, 4))
    s = np.concatenate(tiles, axis=1)
    out = bpy.data.images.new(prefix + "_sheet", tile * 4, tile, alpha=True)
    out.pixels.foreach_set(s.ravel())
    out.filepath_raw = os.path.join(OUT, prefix + "_sheet.png")
    out.file_format = "PNG"
    out.save()


def far_lights(k):
    """gunkit's studio puts its lamps a few studs from the middle, which is inside a model this big: this moves them
    k times further out (and brighter to match) for this script's showcase."""
    base = gunkit.studio

    def studio(target=(0, 0, 0)):
        base(target=target)
        t = Vector(target)
        for o in scene.objects:
            if o.type == "LIGHT" and o.data.type == "AREA":
                o.location = t + Vector(o.location) * k
                o.data.energy *= k * k
                o.data.size *= k
                o.rotation_euler = (t - o.location).to_track_quat("-Z", "Y").to_euler()

    gunkit.studio = studio


HEDGE = mottled("Hedge", srgb(92, 138, 70), srgb(48, 84, 40), scale=16, rough=0.85)
HEDGE_DARK = mottled("HedgeDark", srgb(66, 106, 54), srgb(36, 64, 32), scale=16, rough=0.85)
RUST = mottled("Rust", srgb(166, 88, 44), srgb(92, 50, 32), scale=9, rough=0.7)
RUST_DARK = mottled("RustDark", srgb(104, 58, 36), srgb(62, 36, 26), scale=9, rough=0.7)
STEEL = mottled("Blade", srgb(206, 206, 198), srgb(150, 112, 80), scale=5, rough=0.35)
WOOD = material("Wood", srgb(116, 78, 48), rough=0.6, grain=True)
BRASS = mottled("Brass", srgb(204, 160, 84), srgb(140, 100, 50), scale=6, rough=0.4)
SOUL = material("SoulLight", srgb(255, 232, 160), rough=0.3, glow=6.0)
DARK = material("Dark", srgb(18, 16, 14), rough=0.9)
ROSE = mottled("WhiteRose", srgb(250, 246, 236), srgb(226, 214, 204), scale=8, rough=0.6)

HIP, SHOULDER, NECK = 3.0, 6.5, 7.0

# Body: the hedge torso, clipped flat; a taller clipped hump behind (the bare back); rusted plate on the front only --
box("Torso", (4.4, 3.2, 3.8), (0, 0.2, 5.0), HEDGE, bevel=0.7)
box("BackHedge", (4.8, 2.0, 4.3), (0, 1.2, 5.45), HEDGE, bevel=0.8)
box("Hips", (4.0, 3.0, 1.0), (0, 0.2, 3.1), HEDGE_DARK, bevel=0.4)
for sx in (-1, 1):
    ball("Shoulder", (2.0, 2.2, 1.9), (sx * 2.3, 0.2, SHOULDER + 0.1), HEDGE)
box("Breastplate", (3.0, 0.4, 2.6), (0, -1.38, 5.5), RUST, bevel=0.15, rot=(math.radians(-12), 0, 0))
box("Gorget", (2.6, 1.0, 0.5), (0, -1.0, 6.85), RUST_DARK, bevel=0.15)
box("Belt", (4.1, 0.3, 0.45), (0, -1.15, 3.95), RUST_DARK, bevel=0.08)
for sx in (-1, 1):
    for k in range(3):
        ball("Rivet", (0.2, 0.14, 0.2), (sx * 1.25, -1.62 + k * 0.08, 4.65 + k * 0.75), RUST_DARK)
# (A few white roses in the hedge at its front shoulders, and leafy tufts breaking up the clipped edges.)
for sx in (-1, 1):
    for k, (x, y, z) in enumerate(((2.0, -0.9, 6.9), (2.7, -0.6, 6.4), (1.7, -1.1, 6.3))):
        icoball("Rose", 0.26, (sx * x, y, z), ROSE, subdiv=1, lump=0.15, seed=k + (sx > 0) * 5)
rng = random.Random(4)
for k in range(14):
    sx = rng.choice((-1, 1))
    icoball("Tuft", rng.uniform(0.25, 0.4), (sx * rng.uniform(2.0, 2.5), rng.uniform(-0.8, 2.0), rng.uniform(3.4, 6.2)),
            HEDGE_DARK, subdiv=1, lump=0.25, seed=k)
tag("Body")

# Head: a rusted great helm with a pointed snout visor jutting forward, glowing eye slits, a comb along the top ----
box("HelmNeck", (1.6, 1.6, 0.4), (0, -0.7, NECK + 0.15), RUST_DARK, bevel=0.1)
cyl("Helm", 1.05, 1.4, (0, -0.7, NECK + 0.75), RUST, rot=(0, 0, 0), verts=20, bevel=0.08)
ball("HelmDome", (2.1, 2.1, 1.5), (0, -0.7, NECK + 1.45), RUST)
cone("Visor", 0.78, 1.6, (0, -2.0, NECK + 0.6), RUST, rot=(math.radians(90), 0, 0), verts=12)
for sx in (-1, 1):
    box("EyeSlit", (0.5, 0.12, 0.12), (sx * 0.4, -1.72, NECK + 1.05), SOUL, rot=(0, 0, sx * math.radians(-12)))
for k in range(4):
    ball("BreathHole", (0.1, 0.1, 0.1), (-0.15 + (k % 2) * 0.3, -2.1 - (k // 2) * 0.25, NECK + 0.78), DARK)
box("Comb", (0.16, 1.9, 0.45), (0, -0.75, NECK + 2.2), RUST_DARK, bevel=0.06)
tag("Head", joint=(0, -0.7, NECK), role="head")

# Lantern: a brass cage hanging on the breastplate, its glass glowing, open-topped so the glow shows from above ----
LX, LY, LZ = 0, -2.15, 5.3
cyl("LanternGlass", 0.5, 1.1, (LX, LY, LZ), SOUL, rot=(0, 0, 0), verts=16)
ball("LanternSoul", (0.45, 0.45, 0.6), (LX, LY, LZ + 0.1), SOUL)
cyl("LanternBase", 0.68, 0.2, (LX, LY, LZ - 0.65), BRASS, rot=(0, 0, 0), verts=16)
torus("LanternRim", 0.6, 0.08, (LX, LY, LZ + 0.6), BRASS, rot=(0, 0, 0))
for k in range(6):
    a = k * math.pi / 3
    cyl("LanternBar", 0.05, 1.3, (LX + math.cos(a) * 0.56, LY + math.sin(a) * 0.56, LZ), BRASS, rot=(0, 0, 0), verts=6)
torus("LanternHandle", 0.4, 0.06, (LX, LY, LZ + 0.75), BRASS, rot=(0, math.pi / 2, math.pi / 2), keep=lambda v: v.x > -0.05)
cyl("LanternChain", 0.05, 0.6, (LX, LY + 0.35, LZ + 1.15), BRASS, rot=(math.radians(-35), 0, 0), verts=6)
tag("Lantern", joint=(LX, LY + 0.5, LZ + 1.3))


# Arm: both hedge arms, rusted gauntlets, and the great shears held out in front, blades lying flat, slightly open --
def blade(name, pivot, d, n, length, width, z):
    pts = []
    for k in range(13):
        t = -0.08 + 1.08 * k / 12
        p = pivot + d * (length * t)
        pts.append((p.x, p.y))
    for k in range(12, -1, -1):
        t = -0.08 + 1.08 * k / 12
        w = width * (1 - max(t, 0) ** 1.6) + 0.02
        p = pivot + d * (length * t) + n * w
        pts.append((p.x, p.y))
    return prism(name, pts, z - 0.06, z + 0.06, STEEL, bevel=0.02)


PIVOT = Vector((0, -3.9, 3.95))
OPEN = math.radians(9)
for sx in (-1, 1):
    shoulder = Vector((sx * 2.4, 0.2, SHOULDER - 0.1))
    d = Vector((sx * math.sin(OPEN), -math.cos(OPEN), 0))  # this blade points forward and out to its side
    n = Vector((sx * math.cos(OPEN), math.sin(OPEN), 0))  # ...its back edge is on the outer side
    hand = Vector((sx * 1.0, -2.1, 3.95))
    # (The arm hangs out past the torso to the elbow, then the forearm comes round in front of it to the hand.)
    tube("Arm", [tuple(shoulder), (sx * 3.1, -0.4, 5.1), (sx * 2.4, -1.7, 4.2), tuple(hand + Vector((sx * 0.3, 0.2, 0)))],
         0.55, HEDGE, taper=0.75, smooth=5, round_=2)
    ball("Gauntlet", (0.85, 0.95, 0.8), tuple(hand), RUST)
    tube("Handle", [tuple(hand + Vector((0, -0.2, 0))), tuple(PIVOT - d * 0.4)], 0.15, WOOD, smooth=2, round_=1)
    cyl("Ferrule", 0.2, 0.3, tuple(PIVOT - d * 0.45), RUST_DARK, rot=(math.radians(90), 0, math.atan2(d.x, -d.y)), verts=10)
    blade("Blade", PIVOT, d, n, 5.2, 0.6, PIVOT.z + sx * 0.07)
cyl("PivotBolt", 0.24, 0.36, tuple(PIVOT), RUST_DARK, rot=(0, 0, 0), verts=12)
tag("Arm", joint=(0, 0.2, SHOULDER - 0.1), role="rightArm")


# Legs: clipped hedge pillars on rusted, pointed toe-caps ----------------------------------------------------
def leg(name, sx, role):
    hip = (sx * 1.2, 0.3, HIP)
    box(name + "Hedge", (1.5, 1.7, 2.6), (sx * 1.2, 0.3, 1.65), HEDGE, bevel=0.4)
    box(name + "Sabaton", (1.5, 2.1, 0.6), (sx * 1.2, -0.15, 0.3), RUST, bevel=0.2)
    cone(name + "Toe", 0.5, 0.9, (sx * 1.2, -1.45, 0.3), RUST_DARK, rot=(math.radians(90), 0, 0), verts=8)
    tag(name, joint=hip, role=role)


leg("LeftLeg", -1, "leftLeg")
leg("RightLeg", 1, "rightLeg")

tri_counts()
far_lights(2.0)
showcase("hedgewarden", (0, -3.2, 4.4), 14)
sheet("hedgewarden")
save("hedgewarden")
