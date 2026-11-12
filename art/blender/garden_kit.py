# The Dawnlit Garden's (floor 5's) room pieces, built in Blender from code, the way clockwork_kit.py builds floor 4's:
# clipped hedge blocks in three sizes, the hedge pillar (the floor's cover: ServerStorage.PillarTemplate5), a stone
# balustrade, a flagstone tile, a rose bush, a pergola arch and its beam, a glasshouse frame panel, a lantern post and
# a tangle of the Heartwood's white roots. Each is its own piece (export_pieces.py makes each one mesh with its own
# texture), standing on z = 0, its front to -Y (Roblox's -Z); anything flat lies flat.
# Run: blender -b --factory-startup -P art/blender/garden_kit.py -- <out dir>
#      then blender -b <out dir>/garden_kit.blend -P art/blender/export_pieces.py -- art/export garden_kit
# (2026-11-12: the hedge blocks, the pillar's column and the root tangle were remade smooth: one soft leafy skin each
# instead of a box with balls stuck on, and roots grown as one fused mesh. Their sizes were kept: see KEEP below.)
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403
from garden_common import *  # noqa: E402,F403

X = [0.0]  # where the next piece goes along X (pieces sit apart so they don't shade each other in the bake)

# The sizes (Blender x, y, z: wide, deep, high) the pieces had when they were first imported (2026-11-10). The map
# builder reads each piece's size, so the remade ones are fitted back to exactly these.
KEEP = {"HedgeBlockS": (4.211, 2.219, 3.143), "HedgeBlockM": (8.194, 2.667, 4.167), "HedgeBlockL": (12.208, 3.297, 6.235),
        "RootTangle": (5.929, 5.689, 1.130)}


def next_spot(width):
    x = X[0] + width / 2
    X[0] += width + 4
    return (x, 0, 0)


def _apply(obj, mod):
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(o == obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def _tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def _cut_bottom(obj, z=0.0):
    """Everything below z pressed flat onto it, and the flat underside taken away (it sits on the ground, never seen)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        if v.co.z < z:
            v.co.z = z
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z <= z + 1e-4 for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def _decimate(obj, tris):
    have = _tris(obj)
    if have > tris:
        mod = obj.modifiers.new("Decimate", "DECIMATE")
        mod.ratio = tris / have
        _apply(obj, mod)


def _fit(obj, size):
    """Stretches the mesh (a few percent at most) so its box is exactly size, centred on x = y = 0, bottom kept."""
    cs = [v.co for v in obj.data.vertices]
    lo = Vector([min(c[i] for c in cs) for i in range(3)])
    hi = Vector([max(c[i] for c in cs) for i in range(3)])
    print("FIT", obj.name, "natural", tuple(round(h - l, 3) for h, l in zip(hi, lo)), "to", size)
    for v in obj.data.vertices:
        v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * size[0] / (hi.x - lo.x),
                       (v.co.y - (lo.y + hi.y) / 2) * size[1] / (hi.y - lo.y),
                       lo.z + (v.co.z - lo.z) * size[2] / (hi.z - lo.z)))


def leafy_block(name, size, bottom, mat, seed=1, clump=0.8, amp=None, tris=600, fit=None):
    """A clipped hedge as one soft skin: a box with well-rounded edges, its surface raised in small leafy clumps
    (clump studs across) so the outline from above is broken and soft, more at the edges than on the flat faces.
    Stands straight on its bottom (bottom: the middle of its underside), no underside. Brought down to about tris
    triangles; fit: an exact (x, y, z) size to stretch it to afterwards."""
    sx, sy, sz = size
    amp = amp if amp is not None else min(sx, sy, sz) * 0.1
    r = min(sx, sy, sz) * 0.24
    rng = random.Random(seed)
    off = Vector((rng.uniform(0, 100), rng.uniform(0, 100), rng.uniform(0, 100)))
    # (Made r taller and r lower, so the rounded bottom edge is cut away and the sides meet the ground square.)
    h = sz - amp + r
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, h / 2 - r))
    obj = bpy.context.object
    obj.name = name
    obj.scale = (sx - 2 * amp, sy - 2 * amp, h)
    bpy.ops.object.transform_apply(location=True, scale=True)
    bev = obj.modifiers.new("Round", "BEVEL")
    bev.width = r
    bev.segments = 5
    _apply(obj, bev)
    # (An even mesh about twice as fine as the triangles allowed, so bringing it down afterwards is gentle: a hard
    # cut-down folds the skin into dark slivers.)
    area = sx * sy + 2 * (sx + sy) * sz
    rem = obj.modifiers.new("Even", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = max(0.12, math.sqrt(2 * area / (tris * 2.2)))
    _apply(obj, rem)
    for v in obj.data.vertices:
        n = v.normal.copy()
        # (Leaf clumps: each cell of a Voronoi pattern a rounded cushion, soft hollows between them. A little more on
        # the rounded edges, where the outline is; not so much that the skin folds over itself.)
        d = noise.voronoi(v.co / clump + off, distance_metric="DISTANCE")[0]
        s = min(1.0, d[0] / 0.75)
        cushion = 1.0 - s * s * (3 - 2 * s)
        fine = noise.noise(v.co * (2.4 / clump) + off)
        edge = 1.0 + 0.6 * (1.0 - max(abs(n.x), abs(n.y), abs(n.z)))
        v.co += n * amp * edge * (0.85 * cushion + 0.15 * fine)
    sm = obj.modifiers.new("Soft", "SMOOTH")
    sm.factor, sm.iterations = 0.4, 1
    _apply(obj, sm)
    _cut_bottom(obj)
    _decimate(obj, tris)
    if fit:
        _fit(obj, fit)
    obj.data.transform(Matrix.Translation(Vector(bottom)))
    return finish(obj, mat)


rng = random.Random(55)

# Clipped hedge blocks: 4 x 2 x 3, 8 x 2.4 x 4 and 12 x 3 x 6 (wide, deep, high), each one soft leafy skin ------------
for name, size, seed, clump, tris in (("HedgeBlockS", (4, 2, 3), 3, 0.7, 560), ("HedgeBlockM", (8, 2.4, 4), 4, 0.8, 900),
                                      ("HedgeBlockL", (12, 3, 6), 5, 0.95, 1400)):
    leafy_block(name, KEEP[name], (0, 0, 0), LEAF, seed=seed, clump=clump, tris=tris, fit=KEEP[name])
    tag(name, next_spot(size[0]))

# The hedge pillar (the cover): 4 x 4 across, 8 high, like the other floors' stone pillars. A pale stone plinth, a
# square clipped hedge column, and a clipped ball on top with white roses tucked in (from above: a round green crown
# on a square, roses on it) ---------------------------------------------------------------------------------------------
box("Plinth", (4, 4, 0.7), (0, 0, 0.35), STONE, bevel=0.08)
box("PlinthLip", (3.7, 3.7, 0.2), (0, 0, 0.8), STONE_DARK, bevel=0.05)
leafy_block("Column", (3.6, 3.6, 5.4), (0, 0, 0.9), LEAF, seed=11, clump=0.75, amp=0.11, tris=800)
leafy_block("Band", (3.78, 3.78, 0.5), (0, 0, 1.35), LEAF_DEEP, seed=13, clump=0.5, amp=0.05, tris=220)
lump("Crown", (3.0, 3.0, 2.0), (0, 0, 6.95), LEAF_DEEP, seed=12, jitter=0.08, subdiv=2)
for k in range(6):
    a = 2 * math.pi * k / 6 + 0.3
    rose("Rose", 0.8, (math.cos(a) * 1.05, math.sin(a) * 1.05, 7.4 + 0.15 * math.sin(3 * a)), ROSE_WHITE if k % 2 == 0 else ROSE_PINK, ROSE_HEART,
         tilt=(math.sin(a) * -0.5, math.cos(a) * 0.5, 0))
for sy, sx in ((-1, 0.6), (1, -0.9), (-1, -1.1), (1, 0.8)):
    rose("Rose", 0.7, (sx, sy * 1.86, 4.6 + sx), ROSE_WHITE, ROSE_HEART, tilt=(-sy * math.pi / 2, 0, 0))
SPOT_PILLAR = next_spot(4)
tag("HedgePillar", SPOT_PILLAR)

# Stone balustrade: 8 long, 1 deep, 3 high: a plinth rail, seven turned balusters, a top rail, ivy over one end -----
box("BaseRail", (8, 1, 0.45), (0, 0, 0.225), STONE, bevel=0.06)
box("TopRail", (8.2, 1.1, 0.4), (0, 0, 2.8), STONE, bevel=0.08)
box("TopLip", (8, 0.9, 0.12), (0, 0, 2.56), STONE_DARK, bevel=0.03)
for sx in (-1, 1):
    box("EndPost", (0.8, 1.0, 2.2), (sx * 3.6, 0, 1.55), STONE, bevel=0.06)
prof = [(0.22, 0), (0.14, 0.3), (0.3, 0.75), (0.24, 1.2), (0.12, 1.5), (0.24, 1.7), (0.24, 1.85)]
for k in range(6):
    turned("Baluster", prof, STONE, loc=(-2.6 + k * 1.04, 0, 0.45), steps=8)
ivy = [(3.9, -0.55, 2.9), (3.2, -0.6, 2.7), (2.6, -0.58, 2.2), (2.3, -0.56, 1.4), (2.5, -0.54, 0.6)]
tube("Ivy", ivy, 0.05, LEAF_DEEP, smooth=3, round_=1)
for k, p in enumerate(ivy[:-1]):
    for s in (-1, 1):
        leaf_blade("IvyLeaf", 0.42, 0.3, (p[0], p[1] - 0.04, p[2] + 0.1 * s), LEAF_DEEP, angle=math.pi + s * 0.9 + k * 0.3, droop=0.4)
lump("IvyTop", (1.6, 1.3, 0.5), (3.4, 0, 3.05), LEAF_DEEP, seed=21)
tag("Balustrade", next_spot(8))

# Flagstone tile: 4 x 4, 0.3 thick, lying flat: four worn pale stones, moss in the joints, a daisy in one crack -------
box("Bed", (4, 4, 0.16), (0, 0, 0.08), MOSS)
stones = [[(-1.96, -1.96), (0.0, -1.96), (0.08, -0.1), (-1.96, 0.05)],
          [(0.12, -1.96), (1.96, -1.96), (1.96, 0.3), (0.2, 0.2)],
          [(-1.96, 0.2), (-0.02, 0.05), (-0.25, 1.96), (-1.96, 1.96)],
          [(0.1, 0.36), (1.96, 0.46), (1.96, 1.96), (-0.1, 1.96)]]
for k, quad in enumerate(stones):
    cx = sum(p[0] for p in quad) / 4
    cy = sum(p[1] for p in quad) / 4
    pts = [(cx + (x - cx) * 0.94, cy + (y - cy) * 0.94) for x, y in quad]
    prism("Stone", pts, 0.1, 0.28 - 0.02 * (k % 2), STONE if k != 2 else STONE_DARK, bevel=0.05)
for x, y in ((0.0, -0.9), (-0.9, 0.12), (1.0, 0.36), (0.06, 1.2)):
    lump("Moss", (0.5, 0.3, 0.12), (x, y, 0.2), MOSS, seed=int(x * 10 + y * 7))
rose("Daisy", 0.3, (0.1, 0.25, 0.24), ROSE_WHITE, ROSE_HEART)
tag("Flagstone", next_spot(4))

# Rose bush: 3 across, 2.6 high: a mound of leaves, white and pale rose blooms all over its top --------------------
for k, (x, y, z, d) in enumerate(((0, 0, 1.1, 2.3), (-0.75, 0.4, 0.8, 1.6), (0.8, -0.3, 0.85, 1.6), (0.3, 0.8, 0.9, 1.4), (-0.4, -0.75, 0.9, 1.4), (0.1, 0.0, 1.75, 1.6))):
    lump("Bush", (d * 1.1, d, d * 0.85), (x, y, z), LEAF if k % 2 else LEAF_DEEP, seed=30 + k, jitter=0.15)
for k in range(9):
    a = k * 2.4
    r = 0.25 + 0.95 * ((k * 0.37) % 1)
    z = 2.35 - 0.6 * r
    rose("Bloom", 0.62 - 0.12 * (k % 3) * 0.5, (math.cos(a) * r, math.sin(a) * r, z), ROSE_WHITE if k % 3 else ROSE_PINK, ROSE_HEART,
         tilt=(-math.sin(a) * r * 0.5, math.cos(a) * r * 0.5, 0))
tag("RoseBush", next_spot(3))

# Pergola arch: 8 wide, 1 deep, 9 high: two pale stone posts on bases, a round white wooden arch over them, a climbing
# rose wound up one post and over the top ------------------------------------------------------------------------------
for sx in (-1, 1):
    box("PostBase", (1.1, 1.1, 0.6), (sx * 3.5, 0, 0.3), STONE, bevel=0.06, segments=1)
    box("Post", (0.8, 0.8, 6.0), (sx * 3.5, 0, 3.6), STONE, bevel=0.06, segments=1)
    box("PostCap", (1.1, 1.1, 0.35), (sx * 3.5, 0, 6.75), STONE_DARK, bevel=0.05, segments=1)
arch = [(math.cos(math.pi * k / 16) * 3.5, 0, 6.9 + math.sin(math.pi * k / 16) * 1.9) for k in range(17)]
tube("Arch", arch, 0.32, WOOD_PALE, smooth=2, round_=1)
for k in (4, 8, 12):
    box("Slat", (0.25, 1.4, 0.2), arch[k], WOOD_PALE, rot=(0, -math.atan2(arch[k + 1][2] - arch[k - 1][2], arch[k + 1][0] - arch[k - 1][0]), 0))
vine = [(-3.5 + 0.5 * math.cos(t * 2.2), 0.5 * math.sin(t * 2.2), 0.6 + t * 0.95) for t in range(7)]
vine += [(arch[k][0], 0.15 * (-1) ** k, arch[k][2] + 0.3) for k in range(15, 3, -3)]
tube("Vine", vine, 0.07, LEAF_DEEP, smooth=2, round_=1)
for k, p in enumerate(vine[1:]):
    lump("VineLeaves", (0.9, 0.8, 0.7), (p[0], p[1] - 0.3 * (k % 2), p[2]), LEAF_DEEP if k % 2 else LEAF, seed=50 + k)
    if k % 3 == 0:
        rose("VineRose", 0.45, (p[0], p[1] - 0.45, p[2] + 0.1), ROSE_WHITE if k % 4 == 0 else ROSE_PINK, ROSE_HEART, tilt=(math.pi / 2.4, 0, 0))
tag("PergolaArch", next_spot(8))

# Pergola beam: the cross beam laid over two arches, 8 long (along X), 0.6 x 0.6, notched ends, a vine trailing on it --
box("Beam", (7.2, 0.6, 0.6), (0, 0, 0.3), WOOD_PALE, bevel=0.05)
for sx in (-1, 1):
    side_prism("BeamEnd", [(sx * 3.6, 0), (sx * 3.6, 0.6), (sx * 4.0, 0.6), (sx * 4.0, 0.35)], -0.3, 0.3, WOOD_PALE, bevel=0.04)
trail = [(-3.0 + k * 0.85, 0.32 * math.sin(k * 1.3), 0.66) for k in range(8)]
tube("Trail", trail, 0.05, LEAF_DEEP, smooth=2, round_=1)
for k, p in enumerate(trail):
    leaf_blade("TrailLeaf", 0.4, 0.26, p, LEAF if k % 2 else LEAF_DEEP, angle=k * 2.1, droop=-0.2)
tag("PergolaBeam", next_spot(8))

# Glasshouse frame panel: 6 wide, 0.4 deep, 8 high: white-painted iron, a round-headed top, small panes of pale glass
# (glass can't be seen through once baked, so it's a pale green tint and the frame does the reading) ------------------
box("Sill", (6.2, 0.5, 0.5), (0, 0, 0.25), STONE, bevel=0.05)
box("Glass", (5.6, 0.06, 5.6), (0, 0, 3.3), GLASS)
side_prism("GlassHead", [(math.cos(math.pi * k / 12) * 2.8, 6.1 + math.sin(math.pi * k / 12) * 1.68) for k in range(13)], -0.03, 0.03, GLASS)
for sx in (-1, 1):
    box("Stile", (0.25, 0.3, 5.9), (sx * 2.9, 0, 3.3), IRON_WHITE, bevel=0.03)
for x in (-1.45, 0, 1.45):
    box("Mullion", (0.1, 0.2, 5.6), (x, 0, 3.3), IRON_WHITE)
for z in (1.9, 3.3, 4.7):
    box("Transom", (5.6, 0.2, 0.1), (0, 0, z), IRON_WHITE)
box("Lintel", (6.0, 0.3, 0.25), (0, 0, 6.1), IRON_WHITE, bevel=0.03)
head = [(math.cos(math.pi * k / 16) * 2.9, 0, 6.1 + math.sin(math.pi * k / 16) * 1.75) for k in range(17)]
tube("Head", head, 0.13, IRON_WHITE, smooth=2, round_=1)
for k in range(5):
    a = math.pi * (k + 1) / 6
    tube("Ray", [(0, 0, 6.1), (math.cos(a) * 2.8, 0, 6.1 + math.sin(a) * 1.68)], 0.05, IRON_WHITE, smooth=1, round_=1)
torus("Rosette", 0.45, 0.06, (0, -0.12, 6.2), IRON_WHITE, rot=(math.pi / 2, 0, 0))
tag("GlasshousePanel", next_spot(6))

# Lantern post: 1 x 1, 6 high: a slim white iron post, a scrolled bracket, a pale glass lantern glowing soft white ---
cyl("Foot", 0.5, 0.3, (0, 0, 0.15), STONE, rot=(0, 0, 0), verts=12)
cyl("Pole", 0.11, 4.6, (0, 0, 2.6), IRON_WHITE, rot=(0, 0, 0), verts=10)
for z in (0.5, 4.8):
    cyl("Collar", 0.18, 0.18, (0, 0, z), IRON_WHITE, rot=(0, 0, 0), verts=10)
cyl("LampBase", 0.38, 0.12, (0, 0, 4.96), IRON_WHITE, rot=(0, 0, 0), verts=8)
cyl("Lamp", 0.3, 0.7, (0, 0, 5.37), LAMPLIGHT, rot=(0, 0, 0), verts=8)
for k in range(4):
    a = k * math.pi / 2 + math.pi / 4
    box("Cage", (0.05, 0.05, 0.74), (math.cos(a) * 0.33, math.sin(a) * 0.33, 5.37), IRON_WHITE)
cone("LampCap", 0.46, 0.38, (0, 0, 5.9), IRON_WHITE, rot=(0, 0, 0), verts=8)
ball("Finial", (0.16, 0.16, 0.2), (0, 0, 6.15), IRON_WHITE)
curl = [(0.1, 0, 4.1), (0.45, 0, 4.3), (0.5, 0, 4.6), (0.3, 0, 4.7), (0.25, 0, 4.5)]
tube("Scroll", curl, 0.04, IRON_WHITE, smooth=3, round_=1)
ivy = [(0.12 * math.cos(t * 1.7), 0.12 * math.sin(t * 1.7), 0.4 + t * 0.55) for t in range(6)]
for k, p in enumerate(ivy):
    leaf_blade("PostIvy", 0.3, 0.2, p, LEAF_DEEP, angle=k * 1.7, droop=0.3)
tag("LanternPost", next_spot(1))

# Root tangle: 6 x 6, 1.1 high, lying on the ground: the Heartwood's white roots coming up through the flagstones. One
# fused mesh: a gnarled knot in the middle, five thick roots flaring out of it (melting into it, the way real root
# flares do), each thinning, forking, diving under the ground and humping up once more before it's gone ------------------
def _top(keys, t):
    for (t0, z0), (t1, z1) in zip(keys, keys[1:]):
        if t <= t1:
            s = (t - t0) / (t1 - t0)
            s = s * s * (3 - 2 * s)
            return z0 + (z1 - z0) * s
    return keys[-1][1]


def _grow(mb, path, rad, steps):
    """Metaball beads along one root: path(t) -> (x, y, top of the root), rad(t) its thickness."""
    for j in range(steps + 1):
        t = j / steps
        x, y, top = path(t)
        r = rad(t)
        el = mb.elements.new()
        el.co = (x, y, top - r)
        el.radius = r * 1.35


rr = random.Random(9)
mb = bpy.data.metaballs.new("Roots")
mb.resolution = mb.render_resolution = 0.07
mb.threshold = 0.6
for p, r in (((0, 0, 0.16), 0.62), ((0.3, -0.2, 0.26), 0.5), ((-0.28, 0.22, 0.2), 0.48), ((0.05, 0.32, 0.02), 0.55)):
    el = mb.elements.new()
    el.co, el.radius = p, r * 1.5
# (Seven roots, thick and thin, not evenly spaced; each bends one way then the other, so neighbours cross and lie
# over each other.)
for k, (a, length, r0) in enumerate(((0.3, 2.75, 0.36), (1.15, 2.0, 0.24), (1.85, 2.8, 0.34), (2.75, 2.3, 0.27),
                                     (3.55, 2.8, 0.35), (4.45, 2.1, 0.25), (5.25, 2.75, 0.32))):
    a += rr.uniform(-0.12, 0.12)
    bend = rr.uniform(0.35, 0.6) * (1 if k % 2 else -1)
    dive = rr.uniform(0.48, 0.6)
    keys = [(0, 1.1 * r0 / 0.36), (0.3, 0.62), (dive, 0.06), (dive + 0.07, -0.08), (dive + 0.18, rr.uniform(0.18, 0.28)), (0.93, 0.08), (1.0, -0.12)]

    def path(t, a=a, length=length, bend=bend, keys=keys):
        aa = a + bend * math.sin(t * math.pi * 0.9)
        d = 0.3 + t * length
        return (math.cos(aa) * d, math.sin(aa) * d, _top(keys, t))

    def rad(t, r0=r0):
        return r0 * (1 - 0.72 * t)

    _grow(mb, path, rad, 28)
    if r0 < 0.3:
        continue
    # (The thick ones fork a little before they dive: the fork thinner, turning away, gone into the ground sooner.)
    tf = 0.38 + rr.uniform(-0.05, 0.05)
    fx, fy, ft = path(tf)
    side = -1 if k % 2 else 1
    fa = a + bend * math.sin(tf * math.pi * 0.9) + side * 0.75
    fl = rr.uniform(1.0, 1.35)
    fk = [(0, ft * 0.9), (0.45, 0.16), (0.6, -0.06), (0.78, 0.12), (1.0, -0.1)]
    fr = rad(tf) * 0.6

    def fpath(t, fx=fx, fy=fy, fa=fa, fl=fl, fk=fk, side=side):
        aa = fa - side * 0.5 * t
        return (fx + math.cos(aa) * fl * t, fy + math.sin(aa) * fl * t, _top(fk, t))

    _grow(mb, fpath, lambda t, fr=fr: fr * (1 - 0.6 * t), 14)
obj = bpy.data.objects.new("Root", mb)
scene.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
for o in scene.objects:
    o.select_set(o == obj)
bpy.ops.object.convert(target="MESH")
roots = bpy.context.object
roots.name = "Root"
# (A little bark: shallow grain stretched along the roots' way out from the middle.)
for v in roots.data.vertices:
    c = v.co
    ang = math.atan2(c.y, c.x)
    v.co += v.normal * 0.035 * noise.noise(Vector((ang * 4.0, math.hypot(c.x, c.y) * 0.6, c.z * 3.0)))
_cut_bottom(roots)
_decimate(roots, 1700)
_fit(roots, KEEP["RootTangle"])
finish(roots, BARK)
for x, y in ((1.0, -0.75), (-1.2, 0.75), (0.35, 1.35)):
    lump("RootMoss", (0.7, 0.5, 0.2), (x, y, 0.11), MOSS, seed=int(x * 9 + y * 3), subdiv=2)
tag("RootTangle", next_spot(6))

# Previews --------------------------------------------------------------------------------------------------------
daylight(target=(X[0] / 2, 0, 1))
cam = scene.camera
cam.data.ortho_scale = X[0] + 4
scene.render.resolution_x, scene.render.resolution_y = 1600, 420
shoot("garden_kit_top.png", (X[0] / 2, 0, 60), target=(X[0] / 2, 0.01, 0))
cam.data.ortho_scale = X[0] * 0.52
scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
shoot("garden_kit_front_a.png", (X[0] * 0.26, -40, 14), target=(X[0] * 0.26, 0, 3))
shoot("garden_kit_front_b.png", (X[0] * 0.74, -40, 14), target=(X[0] * 0.74, 0, 3))
# (A close look at the pillar, the piece that matters most.)
cam.data.ortho_scale = 11
scene.render.resolution_x, scene.render.resolution_y = 1000, 1000
px = SPOT_PILLAR[0]
shoot("garden_kit_pillar.png", (px + 22, -30, 24), target=(px, 0, 4))
save("garden_kit")
