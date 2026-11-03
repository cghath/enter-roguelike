# Bullet looks, built in Blender from code: each gun's shot as a few layered meshes (the game draws them in Neon, so
# what reads is the outline seen from above, and the layers: a white-hot core, the body, a see-through aura).
# Sizes are the game's look units (bulletLook.styles in GClient: about a bullet's radius); +X is forward, +Z up.
#   blender -b --factory-startup -P art/blender/bullets.py -- <out dir> [--export] [bullet ...]
# Writes bullets_top.png and bullets_3q.png (every bullet in a row, lit as they glow in the game); with --export,
# <bullet>.glb instead for Roblox's 3D importer (one mesh per layer) and a line per layer giving its size and offset
# in look units, in Roblox's axes (forward -Z), to put on the imported parts.
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

ARGS = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
EXPORT = "--export" in ARGS
ONLY = [a for a in ARGS if a != "--export"]
BULLETS = {}  # id -> list of (layer, objects)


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


# The bullets ----------------------------------------------------------------------------------------------
# (Auras stay faint and close: a strong one swallows the shape inside it.)
@bullet("pistol")
def pistol():
    # Candle Pistol: a slug of wax out in front, drips running back down its sides, a curling candle flame streaming
    # off its back with a white-hot heart, and embers thrown off behind.
    wax = neon("Wax", srgb(255, 240, 210))
    drip = neon("WaxDrip", srgb(235, 205, 160))
    flame = neon("Flame", srgb(255, 130, 35), alpha=0.9)
    core = neon("FlameCore", srgb(255, 235, 150))
    ember = neon("Ember", srgb(255, 190, 80))
    aura = neon("FlameAura", srgb(255, 100, 30), alpha=0.18)
    body = [ball("Slug", (0.42, 0.34, 0.32), (0.34, 0, 0.02), wax),
            cyl("Wick", 0.025, 0.16, (0.1, 0, 0.05), neon("Wick", srgb(60, 40, 30)))]
    for x, y, l in ((0.3, 0.15, 0.3), (0.26, -0.15, 0.22), (0.4, 0.12, 0.16)):
        body.append(tube("Drip", [(x, y, 0.02), (x - l * 0.5, y * 1.05, 0.0), (x - l, y * 0.95, -0.02)], 0.035, drip, taper=1.5))
    embers = [ball("Ember", (d, d, d), (x, y, 0.05), ember) for x, y, d in ((-0.95, 0.2, 0.07), (-1.2, -0.12, 0.06), (-1.45, 0.1, 0.045), (-0.75, -0.24, 0.05))]
    return [
        ("body", body),
        ("glow", [prism("Flame", flat_outline(0.24, 1.25, 0.32, 0.4, tongues=4), -0.08, 0.08, flame, bevel=0.05)] + embers),
        ("core", [prism("Core", flat_outline(0.12, 0.65, 0.22, 1.1), -0.02, 0.13, core, bevel=0.03)]),
        ("aura", [prism("Aura", flat_outline(0.36, 1.35, 0.15, 0.2), -0.12, -0.06, aura, bevel=0.05)]),
    ]


@bullet("repeater")
def repeater():
    # Ecto Repeater: a lumpy glob of ectoplasm with bubbles rising in it and a bright heart, stringing out behind
    # into droplets.
    goo = neon("Ecto", srgb(60, 240, 120), alpha=0.8)
    bubble = neon("EctoBubble", srgb(190, 255, 205))
    heart = neon("EctoHeart", srgb(230, 255, 235))
    aura = neon("EctoAura", srgb(40, 220, 100), alpha=0.15)
    glob = blob("Glob", [((0.05, 0, 0), 0.4, (1.15, 1, 0.8)), ((0.18, 0.16, 0.03), 0.17), ((-0.05, -0.18, 0.02), 0.2),
                         ((0.25, -0.1, 0.0), 0.14), ((-0.35, 0.06, 0), 0.19), ((-0.6, -0.03, 0), 0.12), ((-0.8, 0.03, 0), 0.07)], goo, 0.035)
    drops = [ball("Drop", (d, d * 0.9, d * 0.9), (x, y, 0), goo) for x, y, d in ((-1.0, 0.1, 0.15), (-1.22, -0.08, 0.1), (-1.4, 0.05, 0.07))]
    bubbles = [ball("Bubble", (d, d, d), (x, y, 0.18), bubble) for x, y, d in ((0.2, 0.12, 0.08), (-0.12, -0.12, 0.06), (0.1, -0.16, 0.05), (-0.3, 0.06, 0.05))]
    return [
        ("glow", [glob] + drops),
        ("core", [blob("Heart", [((0.08, 0.02, 0.1), 0.15, (1.3, 1, 0.8))], heart, 0.03)] + bubbles),
        ("aura", [ball("Aura", (1.2, 0.8, 0.3), (-0.05, 0, -0.12), aura)]),
    ]


@bullet("buster")
def buster():
    # Bone Buster: a jagged splinter of bone, cracked along it, a dark marrow channel down its middle and a broken
    # knuckle at the back (solid bone, lit by the room).
    bone = material("Bone", srgb(240, 232, 205), rough=0.55)
    old = material("OldBone", srgb(214, 198, 160), rough=0.6)
    marrow = material("Marrow", srgb(140, 96, 78), rough=0.8)
    shard = [(0.6, 0.0), (0.36, 0.11), (0.2, 0.15), (0.05, 0.12), (-0.08, 0.19), (-0.22, 0.14), (-0.36, 0.2), (-0.48, 0.1),
             (-0.44, 0.0), (-0.52, -0.12), (-0.32, -0.19), (-0.14, -0.13), (0.06, -0.18), (0.26, -0.1)]
    return [
        ("body", [prism("Splinter", shard, -0.1, 0.1, bone, bevel=0.03),
                  ball("Knuckle", (0.24, 0.3, 0.2), (-0.46, 0.0, 0.0), old)]),
        ("detail", [prism("Marrow", [(x * 0.6, y * 0.3) for x, y in shard], 0.07, 0.115, marrow, bevel=0.01),
                    prism("Crack", [(0.32, 0.06), (0.16, 0.1), (0.12, 0.07), (0.28, 0.035)], 0.08, 0.12, marrow)]),
    ]


@bullet("lance")
def lance():
    # Grave Lance: a ghostly spear: a barbed leaf-shaped head with a white-hot edge, a cross-guard, a long shaft
    # bound with rings of spirit light, and two wisps winding back along it.
    head = [(1.3, 0), (1.0, 0.15), (0.75, 0.21), (0.66, 0.12), (0.54, 0.24), (0.46, 0.07), (0.46, -0.07), (0.54, -0.24),
            (0.66, -0.12), (0.75, -0.21), (1.0, -0.15)]
    white = neon("Spirit", srgb(255, 255, 255))
    purple = neon("Spear", srgb(165, 105, 255))
    deep = neon("SpearDeep", srgb(110, 60, 220))
    aura = neon("SpearAura", srgb(140, 80, 255), alpha=0.14)
    wisp = neon("SpearWisp", srgb(215, 180, 255), alpha=0.85)
    guard = prism("Guard", [(0.46, 0.3), (0.38, 0.34), (0.32, 0.1), (0.32, -0.1), (0.38, -0.34), (0.46, -0.3), (0.4, 0)], -0.05, 0.05, deep, bevel=0.02)
    shaft = cyl("Shaft", 0.055, 1.7, (-0.5, 0, 0), purple)
    rings = [torus("Ring", 0.09, 0.025, (x, 0, 0), white, rot=(0, math.pi / 2, 0)) for x in (-0.05, -0.6, -1.15)]
    wisps = [tube("Wisp", [(0.35, 0, 0), (0.0, 0.17 * k, 0.03), (-0.45, -0.06 * k, 0.03), (-0.9, 0.15 * k, 0.02), (-1.4, 0.0, 0)], 0.032, wisp, taper=0.2) for k in (1, -1)]
    return [
        ("body", [prism("Head", head, -0.05, 0.05, purple, bevel=0.02), shaft, guard]),
        ("core", [prism("Edge", [(0.5 + (x - 0.5) * 0.92, y * 0.42) for x, y in head], 0.0, 0.09, white, bevel=0.01)] + rings),
        ("glow", wisps),
        ("aura", [ball("Aura", (2.6, 0.5, 0.2), (0.0, 0, -0.12), aura)]),
    ]


@bullet("nailer")
def nailer():
    # Coffin Nailer: a hand-forged coffin nail, square in section with hammer marks, a flat rose head, a bright point.
    iron = neon("NailIron", srgb(165, 165, 185))
    dark = neon("NailDark", srgb(110, 110, 130))
    bright = neon("NailPoint", srgb(240, 240, 255))
    shank = [(0.62, 0), (0.45, 0.05), (-0.45, 0.085), (-0.45, -0.085), (0.45, -0.05)]
    marks = [box("Mark", (0.06, 0.12, 0.02), (x, 0, 0.085), dark) for x in (-0.25, -0.05, 0.15)]
    return [
        ("body", [prism("Shank", shank, -0.085, 0.085, iron, bevel=0.015),
                  cyl("Head", 0.2, 0.08, (-0.5, 0, 0), iron, verts=8, bevel=0.02)]),
        ("detail", marks + [cyl("Rose", 0.11, 0.1, (-0.52, 0, 0), dark, verts=8)]),
        ("core", [prism("Point", [(0.62, 0), (0.3, 0.06), (0.3, -0.06)], -0.05, 0.1, bright, bevel=0.01)]),
    ]


@bullet("seeker")
def seeker():
    # Wisp Seeker: a little ghost hunting: round head, two dark eyes looking ahead, a ragged hem fluttering behind
    # it and a curling tail.
    pale = neon("Wisp", srgb(205, 245, 255))
    blue = neon("WispTail", srgb(120, 205, 255), alpha=0.85)
    aura = neon("WispAura", srgb(90, 170, 255), alpha=0.14)
    eye = material("Eye", srgb(15, 18, 35), rough=0.3)
    head = blob("Head", [((0.05, 0, 0), 0.38, (1, 1, 0.9)), ((-0.2, 0, -0.02), 0.32)], pale, 0.035)
    hem = prism("Hem", [(-0.1, 0.32), (-0.42, 0.36), (-0.5, 0.2), (-0.62, 0.24), (-0.66, 0.06), (-0.78, 0.0), (-0.66, -0.06),
                        (-0.62, -0.24), (-0.5, -0.2), (-0.42, -0.36), (-0.1, -0.32)], -0.06, 0.08, pale, bevel=0.04)
    tail = tube("Tail", [(-0.55, 0, 0), (-0.8, 0.12, 0), (-1.05, -0.1, 0), (-1.25, 0.08, 0), (-1.42, 0, 0)], 0.13, blue, taper=0.15)
    eyes = [ball("Eye", (0.12, 0.13, 0.16), (0.26, k * 0.13, 0.2), eye) for k in (1, -1)]
    return [
        ("body", [head, hem]),
        ("glow", [tail]),
        ("detail", eyes),
        ("aura", [ball("Aura", (1.1, 0.85, 0.3), (-0.15, 0, -0.12), aura)]),
    ]


# Export ---------------------------------------------------------------------------------------------------
def export(name, layers):
    """One .glb: each layer's pieces made into one mesh named for the layer, turned so forward (+X) comes out as
    Roblox's -Z (as export_gun.py: Blender x, y, z is glTF x, z, -y, which the importer turns round to Roblox -x, z,
    y), and each layer's middle and size printed in those axes."""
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


# Previews -------------------------------------------------------------------------------------------------
names = [n for n in BULLETS if not ONLY or n in ONLY]
built = {}
for i, n in enumerate(names):
    before = set(scene.objects)
    layers = BULLETS[n]()
    for lname, objs in layers:
        layer(lname, objs)
    new = [o for o in scene.objects if o not in before]
    for o in new:
        o.location.y += -i * 2.0  # (in a column, first at the top)
    built[n] = layers

studio(target=(0, -(len(names) - 1), 0))
for o in list(scene.objects):
    if o.type == "LIGHT":
        o.data.energy *= 0.35  # (the glow carries it; the lamps only light the bone)
H = len(names) * 2 + 0.5
box("Floor", (8, H + 2, 0.1), (0, -(len(names) - 1), -0.5), material("Crypt", srgb(40, 36, 46), rough=0.9))
cam = scene.camera
cam.data.type = "ORTHO"
cam.data.ortho_scale = max(5, H)
scene.render.resolution_x, scene.render.resolution_y = 1000, int(1000 * H / 5)
mid = (0, -(len(names) - 1), 0)
shoot("bullets_top.png", (mid[0], mid[1], 30), target=(mid[0], mid[1] + 0.001, 0))
shoot("bullets_3q.png", (mid[0] + 9, mid[1] - 9, 12), target=mid)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "bullets.blend"))
print("done", names)
