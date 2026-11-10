# Floor 5's (the Dawnlit Garden's) bullet looks, built in Blender from code in bullets.py's layered style: each shot as
# a few layered meshes (the game draws them in Neon, so what reads is the outline seen from above, and the layers: a
# bright core, the body, a see-through aura). Sizes are the game's look units (about a bullet's radius); +X is
# forward, +Z up.
#   changeling       the Changeling's seed bolt
#   hummingbird      the Hummingbird's needle
#   whirligig        the Whirligig's maple seed (in flight)
#   whirligig_whirl  the whirl it plants (lying flat, about 1 across in look units: the game sizes it to the pull)
#   graft            the Graftvine's vine sprout
#   graft_mark       the graft mark on a grafted enemy (lying flat: a little wreath of vine round a bud)
#   blender -b --factory-startup -P art/blender/garden_bullets.py -- <out dir> [--export] [bullet ...]
# Writes bullets_top.png and bullets_3q.png; with --export, <bullet>.glb instead (one mesh per layer) and a LAYER line
# per layer giving its size and offset in look units, in Roblox's axes (forward -Z), to put on the imported parts.
# (bullets.py builds and renders as soon as it's loaded, so it can't be imported: the few helpers used here, neon,
# flat_outline, drop and export, are copied from it unchanged.)
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

ARGS = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
EXPORT = "--export" in ARGS
ONLY = [a for a in ARGS if a != "--export"]
BULLETS = {}


def neon(name, color, alpha=1.0, strength=2.5):
    """How a Neon part looks: flat light in its colour; alpha below 1 for a see-through layer."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (*color, 1)
    em.inputs["Strength"].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if alpha < 1:
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mix = nt.nodes.new("ShaderNodeMixShader")
        mix.inputs[0].default_value = alpha
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
    else:
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def bullet(name):
    def wrap(fn):
        BULLETS[name] = fn
        return fn
    return wrap


def flat_outline(front_r, length, wave, phase=0.0, steps=26, tongues=3):
    """A flame or a wisp seen from above: a round front (radius front_r about x=0) narrowing to a tip length behind,
    its two sides wavering out of step (wave: how much, phase: where) in tongues."""
    pts = [(front_r * math.cos(a), front_r * math.sin(a)) for a in (math.pi / 2 - math.pi * k / 10 for k in range(11))]

    def side(t, ph):
        return front_r * (1 - t) ** 1.2 * (1 + wave * math.sin(t * math.pi * tongues + ph))
    pts += [(-length * k / steps, -max(side(k / steps, phase + 1.7), 0.01)) for k in range(1, steps)]
    pts.append((-length, 0.0))
    pts += [(-length * k / steps, max(side(k / steps, phase), 0.01)) for k in range(steps - 1, 0, -1)]
    return pts


def layer(name, objs):
    for o in objs:
        o["layer"] = name
    return objs


def leaf(name, length, width, at, angle, mat, thick=0.03):
    """A flat leaf seen from above, its stalk at `at`, pointing along angle."""
    pts = [(length * k / 8, width / 2 * math.sin(math.pi * k / 8) ** 0.7) for k in range(9)]
    pts += [(length * k / 8, -width / 2 * math.sin(math.pi * k / 8) ** 0.7) for k in range(7, 0, -1)]
    obj = prism(name, pts, -thick / 2, thick / 2, mat)
    obj.data.transform(Matrix.Translation((at[0], at[1], at[2] if len(at) > 2 else 0)) @ Matrix.Rotation(angle, 4, "Z"))
    return obj


def lowball(name, size, loc, mat, seg=10, rings=6):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=loc, segments=seg, ring_count=rings)
    obj = bpy.context.object
    obj.name = name
    obj.scale = [s / 2 for s in size]
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, mat)


def samara(name, mat, scale=1.0):
    """A maple seed's wing seen from above: broad and rounded at the far end, one edge straight, one curved, its
    root at the origin running out along +X."""
    pts = [(0.0, 0.0), (0.18, -0.06), (0.5, -0.1), (0.8, -0.1), (0.98, -0.04), (1.02, 0.06), (0.94, 0.17), (0.72, 0.22),
           (0.46, 0.2), (0.22, 0.12), (0.06, 0.06)]
    return prism(name, [(x * scale, y * scale) for x, y in pts], -0.02, 0.02, mat)


# The bullets ----------------------------------------------------------------------------------------------
@bullet("changeling")
def changeling():
    # Changeling: a seed bolt: a long pale seed for a head, a slim shaft, two leaves for fletching, a bright stripe
    # down the seed.
    seed = neon("SeedHead", srgb(236, 196, 120))
    shaft = neon("BoltShaft", srgb(226, 214, 176))
    green = neon("Fletch", srgb(140, 236, 120))
    bright = neon("SeedGlint", srgb(255, 248, 220))
    aura = neon("SeedAura", srgb(190, 240, 140), alpha=0.15)
    body = [lowball("Seed", (0.5, 0.24, 0.2), (0.32, 0, 0), seed, seg=12, rings=7),
            cone("Point", 0.08, 0.16, (0.62, 0, 0), seed, verts=8),
            cyl("Shaft", 0.035, 0.85, (-0.3, 0, 0), shaft, verts=8)]
    return [
        ("body", body),
        ("glow", [leaf("Fletch", 0.38, 0.17, (-0.42, 0.02), math.pi - 0.45, green), leaf("Fletch", 0.38, 0.17, (-0.42, -0.02), math.pi + 0.45, green)]),
        ("core", [prism("Stripe", [(0.52, 0.0), (0.3, 0.035), (0.12, 0.0), (0.3, -0.035)], 0.06, 0.11, bright)]),
        ("aura", [lowball("Aura", (1.5, 0.5, 0.15), (0.0, 0, -0.1), aura, seg=16, rings=6)]),
    ]


@bullet("hummingbird")
def hummingbird():
    # Hummingbird: a needle: a long slim steel-white sliver, a bright point, a short shimmer of green and rose
    # streaming off its back (the bird's colours).
    steel = neon("Needle", srgb(225, 240, 245))
    point = neon("NeedlePoint", srgb(255, 255, 255))
    green = neon("Shimmer", srgb(90, 235, 170), alpha=0.85)
    rose = neon("ShimmerRose", srgb(255, 120, 170), alpha=0.85)
    aura = neon("NeedleAura", srgb(120, 240, 200), alpha=0.14)
    return [
        ("body", [prism("Needle", [(0.7, 0.0), (0.4, 0.035), (-0.5, 0.045), (-0.55, 0.0), (-0.5, -0.045), (0.4, -0.035)], -0.04, 0.04, steel)]),
        ("core", [prism("Point", [(0.72, 0.0), (0.45, 0.025), (0.45, -0.025)], -0.02, 0.06, point)]),
        ("glow", [prism("Shimmer", flat_outline(0.07, 0.7, 0.3, 0.4, steps=12), -0.03, 0.0, green),
                  prism("ShimmerRose", [(x - 0.45, y * 0.6) for x, y in flat_outline(0.05, 0.45, 0.3, 1.4, steps=10)], 0.0, 0.02, rose)]),
        ("aura", [lowball("Aura", (1.5, 0.22, 0.1), (0.05, 0, -0.08), aura, seg=16, rings=6)]),
    ]


@bullet("whirligig")
def whirligig():
    # Whirligig: a flying maple seed (it spins flat as it flies): a pair of winged seeds joined at their nuts, the
    # wings veined, a bright heart where they join.
    wing = neon("Samara", srgb(240, 200, 120), alpha=0.9)
    vein = neon("SamaraVein", srgb(200, 130, 60))
    nut = neon("SamaraNut", srgb(210, 140, 70))
    heart = neon("SamaraHeart", srgb(255, 240, 190))
    aura = neon("SamaraAura", srgb(240, 200, 120), alpha=0.15)
    wings, veins, nuts = [], [], []
    for k in (0, 1):
        a = math.pi * k
        w = samara("Wing", wing, 0.62)
        v = [box("Vein", (0.48, 0.018, 0.05), (0.3, 0.02 + j * 0.035, 0.0), vein, rot=(0, 0, 0.12 - j * 0.07)) for j in range(3)]
        n = lowball("Nut", (0.2, 0.14, 0.1), (0.08, 0.02, 0.0), nut, seg=10, rings=6)
        for o in [w, n] + v:
            o.data.transform(Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((0.04, 0, 0)))
        wings.append(w)
        veins += v
        nuts.append(n)
    return [
        ("body", wings),
        ("detail", veins + nuts),
        ("core", [lowball("Heart", (0.12, 0.12, 0.12), (0, 0, 0.04), heart, seg=10, rings=6)]),
        ("aura", [cyl("Aura", 0.68, 0.03, (0, 0, -0.1), aura, rot=(0, 0, 0), verts=24)]),
    ]


@bullet("whirligig_whirl")
def whirligig_whirl():
    # The whirl a Whirligig seed plants (the game spins it and sizes it to the pull, 10 studs): lying flat, three
    # arms of wind curling in toward the middle, each carrying a tumbling seed, inside a faint ring, a bright eye.
    arm = neon("WhirlArm", srgb(200, 240, 180), alpha=0.85)
    ring = neon("WhirlRing", srgb(170, 230, 150), alpha=0.7)
    seed = neon("WhirlSeed", srgb(240, 200, 120))
    eye = neon("WhirlEye", srgb(250, 255, 235))
    aura = neon("WhirlAura", srgb(160, 230, 150), alpha=0.12)
    arms, seeds = [], []
    for k in range(3):
        a0 = 2 * math.pi * k / 3
        pts = []
        for j in range(8):
            t = j / 7
            r = 0.95 - 0.8 * t
            a = a0 + t * 2.4
            pts.append((r * math.cos(a), r * math.sin(a), 0.0))
        arms.append(tube("Arm", pts, 0.06, arm, taper=0.25, smooth=2, round_=1))
        s = samara("Seed", seed, 0.22)
        s.data.transform(Matrix.Translation((pts[2][0], pts[2][1], 0.03)) @ Matrix.Rotation(a0 + 2.4 * 2 / 7 + math.pi / 2, 4, "Z"))
        seeds.append(s)
    return [
        ("body", arms),
        ("detail", seeds),
        ("glow", [torus("Ring", 1.0, 0.03, (0, 0, 0), ring, rot=(0, 0, 0))]),
        ("core", [lowball("Eye", (0.18, 0.18, 0.1), (0, 0, 0.02), eye, seg=10, rings=6)]),
        ("aura", [cyl("Aura", 1.05, 0.02, (0, 0, -0.08), aura, rot=(0, 0, 0), verts=32)]),
    ]


@bullet("graft")
def graft():
    # Graftvine: a vine sprout flying tip first: a curling green stem, two leaves off it, a rose-pink bud at the tip,
    # a tendril curling off the back.
    stem = neon("Sprout", srgb(120, 230, 100))
    green = neon("SproutLeaf", srgb(170, 250, 130))
    bud = neon("SproutBud", srgb(255, 160, 190))
    aura = neon("SproutAura", srgb(130, 240, 110), alpha=0.15)
    path = [(0.5, 0.0, 0), (0.25, 0.08, 0), (0.0, -0.06, 0), (-0.25, 0.07, 0), (-0.5, -0.02, 0)]
    tendril = [(-0.5, -0.02, 0), (-0.66, 0.08, 0), (-0.76, 0.0, 0), (-0.7, -0.07, 0), (-0.64, -0.02, 0)]
    return [
        ("body", [tube("Stem", path, 0.06, stem, taper=0.6, smooth=3, round_=1), tube("Tendril", tendril, 0.025, stem, smooth=3, round_=1)]),
        ("glow", [leaf("Leaf", 0.36, 0.2, (0.12, 0.05), 2.2, green), leaf("Leaf", 0.3, 0.17, (-0.15, -0.02), -2.1, green)]),
        ("core", [lowball("Bud", (0.22, 0.16, 0.16), (0.58, 0, 0.01), bud, seg=10, rings=6),
                  cone("BudTip", 0.06, 0.1, (0.72, 0, 0.01), bud, verts=8)]),
        ("aura", [lowball("Aura", (1.5, 0.5, 0.12), (0.0, 0, -0.1), aura, seg=16, rings=6)]),
    ]


@bullet("graft_mark")
def graft_mark():
    # The graft mark, on a grafted enemy (lying flat on its head or at its feet; the game may spin it slowly): a ring of
    # vine with leaves round it and one rose-pink bud on top, a soft green glow under it.
    vine = neon("MarkVine", srgb(120, 230, 100))
    green = neon("MarkLeaf", srgb(170, 250, 130))
    bud = neon("MarkBud", srgb(255, 160, 190))
    aura = neon("MarkAura", srgb(130, 240, 110), alpha=0.14)
    pts = [(0.5 * math.cos(2 * math.pi * k / 12), 0.5 * math.sin(2 * math.pi * k / 12), 0.03 * math.sin(k * 2.1)) for k in range(13)]
    leaves = [leaf("Leaf", 0.26, 0.14, (0.5 * math.cos(a), 0.5 * math.sin(a)), a + (0.6 if k % 2 else -0.6), green) for k, a in enumerate(2 * math.pi * j / 6 + 0.3 for j in range(6))]
    return [
        ("body", [tube("Vine", pts, 0.05, vine, smooth=3, round_=1)]),
        ("glow", leaves),
        ("core", [lowball("Bud", (0.2, 0.2, 0.16), (0.0, 0.5, 0.08), bud, seg=10, rings=6)]),
        ("aura", [cyl("Aura", 0.72, 0.02, (0, 0, -0.08), aura, rot=(0, 0, 0), verts=32)]),
    ]


# Export (bullets.py's, unchanged) --------------------------------------------------------------------------
def export(name, layers):
    """One .glb: each layer's pieces made into one mesh named for the layer, turned so forward (+X) comes out as
    Roblox's -Z, and each layer's middle and size printed in those axes."""
    turn = Matrix.Rotation(-math.pi / 2, 4, "Z")
    keep = []
    for lname, objs in layers:
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.convert(target="MESH")
        if len(objs) > 1:
            bpy.ops.object.join()
        obj = bpy.context.view_layer.objects.active
        obj.name = obj.data.name = lname
        obj.data.transform(obj.matrix_world)
        obj.matrix_world = Matrix.Identity(4)
        obj.data.transform(turn)
        pts = [v.co for v in obj.data.vertices]
        lo = Vector([min(v[k] for v in pts) for k in range(3)])
        hi = Vector([max(v[k] for v in pts) for k in range(3)])
        mid, size = (lo + hi) / 2, hi - lo
        rb = lambda v: (-v.x, v.z, v.y)  # noqa: E731
        tris = sum(len(f.vertices) - 2 for f in obj.data.polygons)
        print("LAYER %s %s size %.3f %.3f %.3f offset %.3f %.3f %.3f tris %d" % ((name, lname) + tuple(abs(c) for c in rb(size)) + rb(mid) + (tris,)))
        # (What Roblox's importer wants to see: UVs and a material on every mesh, and nothing tiny: ten times the
        # size. The game sizes each layer from the numbers above, not from the import.)
        obj.data.transform(Matrix.Scale(10, 4))
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.01)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.data.materials.clear()
        obj.data.materials.append(bpy.data.materials.get("Plain") or material("Plain", (1, 1, 1)))
        keep.append(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for o in keep:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True)


if EXPORT:
    for n in [n for n in BULLETS if not ONLY or n in ONLY]:
        for o in list(scene.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        export(n, BULLETS[n]())
    print("exported")
    sys.exit(0)


# Previews (as bullets.py's: a column, first at the top, auras as faint as the game draws them) ----------------------
names = [n for n in BULLETS if not ONLY or n in ONLY]
for i, n in enumerate(names):
    before = set(scene.objects)
    layers = BULLETS[n]()
    for lname, objs in layers:
        layer(lname, objs)
        if lname == "aura":
            for o in objs:
                for m in o.data.materials:
                    mix = next((x for x in m.node_tree.nodes if x.type == "MIX_SHADER"), None) if m.node_tree else None
                    if mix:
                        mix.inputs[0].default_value = 0.07
    for o in [o for o in scene.objects if o not in before]:
        o.location.y += -i * 2.6
studio(target=(0, -(len(names) - 1) * 1.3, 0))
for o in list(scene.objects):
    if o.type == "LIGHT":
        o.data.energy *= 0.35
H = len(names) * 2.6 + 0.5
# (A dark garden floor under them: the glow reads best on dark, as in bullets.py.)
box("Floor", (8, H + 2, 0.1), (0, -(len(names) - 1) * 1.3, -0.5), material("GardenFloor", srgb(44, 52, 44), rough=0.9))
cam = scene.camera
cam.data.type = "ORTHO"
cam.data.ortho_scale = max(5, H)
scene.render.resolution_x, scene.render.resolution_y = 1000, int(1000 * H / 5)
mid = (0, -(len(names) - 1) * 1.3, 0)
shoot("bullets_top.png", (mid[0], mid[1], 30), target=(mid[0], mid[1] + 0.001, 0))
shoot("bullets_3q.png", (mid[0] + 9, mid[1] - 9, 12), target=mid)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "bullets.blend"))
print("done", names)
