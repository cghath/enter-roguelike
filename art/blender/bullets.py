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
FACE_UP = {"rad_heart"}  # (bullets the game turns to face the camera: shown face-up in the previews)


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


# Floor 1's specials ---------------------------------------------------------------------------------------
def star(points, r_out, r_in, turn=0.0):
    """A flat star's outline: points tips r_out out, the dips between them r_in."""
    pts = []
    for k in range(points * 2):
        a = turn + math.pi * k / points
        r = r_out if k % 2 == 0 else r_in
        pts.append((r * math.cos(a), r * math.sin(a)))
    return pts


def drop(name, front, length, mat, flat=0.8, res=0.03):
    """A drop of liquid seen from above: round at the front (radius front about x=0), narrowing to a point length
    behind."""
    els = [((0.0, 0, 0), front, (1, 1, flat))]
    n = 6
    for k in range(1, n + 1):
        t = k / n
        els.append(((-length * t, 0, 0), front * (1 - t) ** 1.3 + 0.02, (1, 1, flat)))
    return blob(name, els, mat, res)


@bullet("charger")
def charger():
    # Soul Charger: a soul-spark: a four-pointed star of teal soul light with a white-hot heart (it spins as it
    # flies), and three motes held round it.
    teal = neon("Soul", srgb(90, 255, 215))
    white = neon("SoulHeart", srgb(235, 255, 250))
    mote = neon("SoulMote", srgb(170, 255, 235))
    aura = neon("SoulAura", srgb(60, 230, 190), alpha=0.16)
    motes = [ball("Mote", (0.1, 0.1, 0.1), (0.5 * math.cos(a), 0.5 * math.sin(a), 0.02), mote) for a in (0.6, 2.7, 4.8)]
    return [
        ("body", [prism("Spark", star(4, 0.5, 0.13), -0.06, 0.06, teal, bevel=0.02)]),
        ("core", [prism("Heart", star(4, 0.24, 0.08, math.pi / 4), -0.02, 0.12, white, bevel=0.015),
                  ball("Glint", (0.16, 0.16, 0.14), (0, 0, 0.1), white)]),
        ("glow", motes),
        ("aura", [prism("Aura", star(4, 0.62, 0.3), -0.14, -0.1, aura, bevel=0.02)]),
    ]


def skull(prefix, s, bone, dark, x=0.0):
    """A skull facing forward (+X), s across: cranium, cheekbones, a jaw with teeth; and its eye holes, nose and the
    line of its mouth, apart (they're another colour)."""
    head = blob(prefix + "Cranium", [((x - 0.05 * s, 0, 0.05 * s), 0.45 * s, (1.05, 1, 0.95)),
                                      ((x + 0.18 * s, 0.17 * s, -0.12 * s), 0.17 * s), ((x + 0.18 * s, -0.17 * s, -0.12 * s), 0.17 * s),
                                      ((x + 0.2 * s, 0, -0.28 * s), 0.2 * s, (1, 1.3, 0.8))], bone, 0.035 * s)
    holes = [ball(prefix + "Eye", (0.2 * s, 0.2 * s, 0.22 * s), (x + 0.36 * s, k * 0.15 * s, -0.02 * s), dark) for k in (1, -1)]
    holes.append(prism(prefix + "Nose", [(0.0, 0.0), (-0.09 * s, 0.05 * s), (-0.09 * s, -0.05 * s)], -0.1 * s, 0.05 * s, dark))
    holes[-1].rotation_euler = (0, math.pi / 2, 0)
    holes[-1].location = (x + 0.43 * s, 0, -0.08 * s)
    holes.append(box(prefix + "Mouth", (0.06 * s, 0.22 * s, 0.035 * s), (x + 0.36 * s, 0, -0.3 * s), dark))
    # (Its face turned up toward the sky: the camera looks down on the shots, and a skull facing straight ahead shows
    # only its crown.)
    bpy.context.view_layer.update()
    turn = Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(-math.radians(55), 4, "Y") @ Matrix.Translation((-x, 0, 0))
    for o in [head] + holes:
        o.matrix_world = turn @ o.matrix_world
    return head, holes


@bullet("charger_charged")
def charger_charged():
    # A charged Soul Charger shot: a grinning skull of soul light, teal fire streaming back off its crown.
    bone = neon("SoulSkull", srgb(200, 250, 235))
    dark = material("SoulSocket", srgb(10, 25, 25), rough=0.4)
    fire = neon("SoulFire", srgb(70, 240, 195), alpha=0.85)
    hot = neon("SoulFireHot", srgb(200, 255, 240))
    aura = neon("SoulSkullAura", srgb(60, 230, 190), alpha=0.14)
    head, holes = skull("Skull", 1.5, bone, dark, x=0.15)
    fire_hot = prism("FireHot", flat_outline(0.24, 0.9, 0.25, 1.3), -0.3, 0.1, hot, bevel=0.03)
    fire_hot.location = (-0.55, 0, 0)
    flames = [prism("Fire", flat_outline(0.45, 1.5, 0.3, 0.6, tongues=4), -0.35, 0.05, fire, bevel=0.05)]
    flames[0].location = (-0.45, 0, 0)
    return [
        ("glow", flames),
        ("body", [head]),
        ("detail", holes),
        ("core", [fire_hot]),
        ("aura", [ball("Aura", (1.9, 1.4, 0.3), (-0.1, 0, -0.45), aura)]),
    ]


@bullet("rad")
def rad():
    # Heartbeat Revolver: a drop of blood: round at the front, drawn to a point behind, a bright glint on it and two
    # little drops shaken off behind.
    blood = neon("Blood", srgb(255, 45, 75))
    deep = neon("BloodDeep", srgb(190, 15, 45))
    glint = neon("BloodGlint", srgb(255, 225, 230))
    aura = neon("BloodAura", srgb(255, 40, 70), alpha=0.15)
    drops = [ball("Drop", (d, d, d * 0.8), (x, y, 0), deep) for x, y, d in ((-0.85, 0.06, 0.13), (-1.05, -0.05, 0.08))]
    return [
        ("body", [drop("Drop", 0.27, 0.62, blood)]),
        ("glow", drops),
        ("core", [ball("Glint", (0.16, 0.09, 0.08), (0.08, 0.1, 0.18), glint, rot=(0, 0, 0.5)),
                  ball("Glint2", (0.06, 0.06, 0.05), (-0.05, 0.16, 0.15), glint)]),
        ("aura", [drop("Aura", 0.36, 0.8, aura, flat=0.3)]),
    ]


def heart(name, s, mat, x=0.0, thick=0.3):
    """A heart standing up and facing forward (+X): its lobes up (+Z), its point down, s across, thick deep."""
    pts = []
    for k in range(48):
        t = 2 * math.pi * k / 48
        u = 16 * math.sin(t) ** 3
        v = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((-(v + 2.5) * s / 34, u * s / 34))  # (lying flat: x is up the heart, y across; stood up below)
    obj = prism(name, pts, -thick * s / 2, thick * s / 2, mat, bevel=0.035 * s)
    obj.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    obj.location.x = x
    return obj


@bullet("rad_heart")
def rad_heart():
    # Four beats in a row: a glowing heart (the game turns it to face you, so it's made standing up, facing
    # forward), with a white glint and a soft halo. Eight in a row: the same heart, white-hot (only the colours change).
    red = neon("Heart", srgb(255, 45, 80))
    glint = neon("HeartGlint", srgb(255, 235, 240))
    aura = neon("HeartAura", srgb(255, 90, 120), alpha=0.2)
    return [
        ("body", [heart("Heart", 1.05, red, thick=0.22)]),
        ("core", [ball("Glint", (0.08, 0.2, 0.13), (0.14, 0.24, 0.2), glint, rot=(0.6, 0, 0))]),
        ("aura", [heart("Aura", 1.35, aura, x=-0.12, thick=0.05)]),
    ]


@bullet("trick")
def trick():
    # Two-Faced Revolver, weeping: a tear, pale blue and clear, with a star of light glinting in it.
    tear = neon("Tear", srgb(170, 215, 255), alpha=0.85)
    clear = neon("TearInside", srgb(220, 240, 255))
    glint = neon("TearGlint", srgb(255, 255, 255))
    aura = neon("TearAura", srgb(110, 175, 255), alpha=0.15)
    g = prism("Glint", star(4, 0.15, 0.035), 0.12, 0.17, glint)
    g.location = (0.07, 0.08, 0)
    return [
        ("body", [drop("Tear", 0.25, 0.75, tear, flat=0.75)]),
        ("glow", [drop("Inside", 0.15, 0.45, clear, flat=0.6)]),
        ("core", [g]),
        ("aura", [drop("Aura", 0.33, 0.95, aura, flat=0.3)]),
    ]


@bullet("trick_shotgun")
def trick_shotgun():
    # Two-Faced Revolver, wailing: a chunk of burning coal (it tumbles): a dark faceted crust, split by glowing seams.
    crust = neon("Coal", srgb(115, 25, 10))
    crack = neon("CoalCrack", srgb(255, 190, 70))
    aura = neon("CoalAura", srgb(255, 90, 20), alpha=0.22)
    # (A chunk, not a ball: the hull of a scatter of points, all flat faces and edges.)
    rng = __import__("random").Random(7)
    corners = []
    for k, r in enumerate((0.4, 0.22, 0.3, 0.2, 0.34, 0.18, 0.27)):
        a = 2 * math.pi * k / 7 + rng.uniform(-0.2, 0.2)
        corners += [(r * math.cos(a), 0.85 * r * math.sin(a), rng.uniform(-0.18, -0.05)),
                    (0.75 * r * math.cos(a + 0.35), 0.75 * 0.85 * r * math.sin(a + 0.35), rng.uniform(0.06, 0.2))]
    corners += [(0.05, -0.02, 0.24), (-0.08, 0.06, 0.22)]
    mesh = bpy.data.meshes.new("Lump")
    bm = bmesh.new()
    for c in corners:
        bm.verts.new(c)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    lump = bpy.data.objects.new("Lump", mesh)
    scene.collection.objects.link(lump)
    lump = finish(lump, crust, smooth=False)
    # Glowing seams across its top, splitting off at the edges.
    web = [((-0.26, 0.05), (0.0, 0.02), (0.27, 0.08)), ((0.0, 0.02), (-0.04, 0.17), (0.02, 0.28)), ((0.0, 0.02), (0.07, -0.14), (0.02, -0.28)),
           ((0.14, 0.05), (0.22, -0.08)), ((-0.12, 0.04), (-0.2, -0.16))]
    cracks = [tube("Crack", [(x, y, 0.21 - 0.08 * (x * x + y * y) / 0.09) for x, y in line], 0.036, crack, taper=0.5) for line in web]
    return [
        ("body", [lump]),
        ("core", cracks),
        ("aura", [ball("Aura", (0.75, 0.6, 0.25), (0, 0, -0.2), aura)]),
    ]


@bullet("vulcan")
def vulcan():
    # Bone Gatling: a thin splinter of bone, split at the back, a dark marrow line along it. (Hundreds fly at once:
    # kept to a few dozen triangles.)
    bone = material("GatBone", srgb(240, 232, 205), rough=0.55)
    marrow = material("GatMarrow", srgb(150, 105, 80), rough=0.8)
    shard = [(0.6, 0.0), (0.3, 0.07), (0.05, 0.06), (-0.15, 0.1), (-0.42, 0.13), (-0.36, 0.03), (-0.5, -0.02), (-0.34, -0.11),
             (-0.1, -0.08), (0.2, -0.06)]
    return [
        ("body", [prism("Splinter", shard, -0.07, 0.07, bone)]),
        ("detail", [prism("Marrow", [(0.35, 0.0), (-0.3, 0.035), (-0.3, -0.025)], 0.07, 0.09, marrow)]),
    ]


@bullet("lantern")
def lantern():
    # Lich's Lantern: a swallowed bullet come back as a little skull, wrapped in green ghost fire that streams back
    # off it.
    bone = neon("LichSkull", srgb(215, 255, 225))
    dark = material("LichSocket", srgb(10, 40, 20), rough=0.4)
    fire = neon("LichFire", srgb(80, 255, 130), alpha=0.8)
    hot = neon("LichFireHot", srgb(190, 255, 200))
    aura = neon("LichAura", srgb(60, 255, 120), alpha=0.15)
    head, holes = skull("Lich", 0.75, bone, dark, x=0.1)
    fire = prism("Fire", flat_outline(0.32, 1.2, 0.35, 0.3, tongues=4), -0.2, 0.02, fire, bevel=0.04)
    fire.location = (-0.15, 0, 0)
    fire_hot = prism("FireHot", flat_outline(0.17, 0.75, 0.3, 1.2), -0.15, 0.06, hot, bevel=0.03)
    fire_hot.location = (-0.2, 0, 0)
    return [
        ("glow", [fire]),
        ("core", [fire_hot]),
        ("body", [head]),
        ("detail", holes),
        ("aura", [drop("Aura", 0.4, 1.3, aura, flat=0.3)]),
    ]


@bullet("revenant")
def revenant():
    # Revenant Blades: a ghostly throwing knife (it spins flat as it flies): a leaf blade of pale spirit-steel with a
    # bright fuller, an iron guard, a wrapped grip and a glowing soul-gem pommel.
    steel = neon("Ghoststeel", srgb(215, 245, 255))
    edge = neon("GhostEdge", srgb(255, 255, 255))
    iron = material("Guard", srgb(80, 90, 110), rough=0.4, metal=0.6)
    grip = material("Grip", srgb(55, 40, 66), rough=0.8)
    gem = neon("SoulGem", srgb(150, 230, 255))
    aura = neon("BladeAura", srgb(120, 210, 255), alpha=0.14)
    blade = [(0.95, 0.0), (0.7, 0.1), (0.35, 0.15), (0.05, 0.12), (0.0, 0.08), (0.0, -0.08), (0.05, -0.12), (0.35, -0.15), (0.7, -0.1)]
    wraps = [box("Wrap", (0.03, 0.15, 0.13), (x, 0, 0), iron) for x in (-0.14, -0.26, -0.38)]
    return [
        ("body", [prism("Blade", blade, -0.03, 0.03, steel, bevel=0.012)]),
        ("core", [prism("Fuller", [(0.8, 0.0), (0.4, 0.035), (0.08, 0.03), (0.08, -0.03), (0.4, -0.035)], 0.02, 0.05, edge)]),
        ("detail", [box("Guard", (0.08, 0.5, 0.1), (-0.03, 0, 0), iron, bevel=0.02),
                    cone("Quillon", 0.05, 0.1, (-0.03, 0.27, 0), iron, rot=(-math.pi / 2, 0, 0)),
                    cone("Quillon", 0.05, 0.1, (-0.03, -0.27, 0), iron, rot=(math.pi / 2, 0, 0))] + wraps),
        ("grip", [cyl("Grip", 0.055, 0.4, (-0.27, 0, 0), grip, verts=10)]),
        ("glow", [ball("Gem", (0.17, 0.17, 0.17), (-0.53, 0, 0), gem)]),
        ("aura", [ball("Aura", (1.7, 0.4, 0.15), (0.2, 0, -0.1), aura)]),
    ]


# Floors 2 to 4's guns ---------------------------------------------------------------------------------------
@bullet("blunderbell")
def blunderbell():
    # Bell Blunderbuss: a golden eighth note (it tumbles): a tilted oval head, its stem, and a flag curling off the top.
    gold = neon("Note", srgb(255, 200, 70))
    shine = neon("NoteShine", srgb(255, 240, 170))
    aura = neon("NoteAura", srgb(255, 190, 60), alpha=0.15)
    # (Drawn as it reads from above, like ♪ on a page: the head low, the stem standing up the page (+Y), the flag
    # curling off to the right.)
    head = ball("Head", (0.4, 0.28, 0.16), (-0.1, -0.3, 0), gold, rot=(0, 0, 0.45))
    stem = prism("Stem", [(0.06, -0.3), (0.06, 0.45), (0.12, 0.45), (0.12, -0.3)], -0.06, 0.06, gold)
    flag = tube("Flag", [(0.09, 0.45, 0), (0.26, 0.34, 0), (0.36, 0.18, 0), (0.32, 0.02, 0)], 0.055, gold, taper=0.4)
    return [
        ("body", [head, stem, flag]),
        ("core", [ball("Shine", (0.13, 0.08, 0.06), (-0.14, -0.25, 0.08), shine, rot=(0, 0, 0.45))]),
        ("aura", [ball("Aura", (0.85, 1.0, 0.15), (0.05, 0.05, -0.1), aura)]),
    ]


@bullet("rose")
def rose():
    # Rose Window: a little round stained-glass window (it spins flat): eight petals of glass, rose and blue by turns,
    # held in gold tracery (a rim, spokes and a ring) round a bright boss.
    pink = neon("RoseGlass", srgb(255, 80, 150), alpha=0.85)
    blue = neon("BlueGlass", srgb(70, 140, 255), alpha=0.85)
    lead = neon("Tracery", srgb(255, 200, 80))
    boss = neon("Boss", srgb(255, 245, 200))
    aura = neon("RoseAura", srgb(255, 110, 180), alpha=0.15)
    petals = {0: [], 1: []}
    for k in range(8):
        a = 2 * math.pi * k / 8
        pts = []
        for j in range(9):
            t = (j / 8 - 0.5) * (2 * math.pi / 8) * 0.8
            rr = 0.4 + 0.05 * math.cos(t * 8)
            pts.append((rr * math.cos(a + t), rr * math.sin(a + t)))
        pts += [(0.12 * math.cos(a + 0.25), 0.12 * math.sin(a + 0.25)), (0.12 * math.cos(a - 0.25), 0.12 * math.sin(a - 0.25))]
        petals[k % 2].append(prism("Petal", pts, -0.03, 0.03, pink if k % 2 == 0 else blue))
    tracery = [torus("Rim", 0.45, 0.035, (0, 0, 0), lead, rot=(0, 0, 0)), torus("Ring", 0.13, 0.025, (0, 0, 0), lead, rot=(0, 0, 0))]
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        tracery.append(box("Spoke", (0.32, 0.035, 0.07), (0.28 * math.cos(a), 0.28 * math.sin(a), 0), lead, rot=(0, 0, a)))
    return [
        ("body", petals[0]),
        ("glow", petals[1]),
        ("detail", tracery),
        ("core", [cyl("Boss", 0.09, 0.1, (0, 0, 0), boss, rot=(0, 0, 0), verts=12)]),
        ("aura", [cyl("Aura", 0.56, 0.04, (0, 0, -0.08), aura, rot=(0, 0, 0), verts=24)]),
    ]


@bullet("rose_shard")
def rose_shard():
    # The shards a Rose Window breaks into: a jagged sliver of blue glass with a strip of gold lead along one edge.
    blue = neon("ShardGlass", srgb(90, 170, 255), alpha=0.85)
    lead = neon("ShardLead", srgb(255, 205, 90))
    shard = [(0.5, 0.0), (0.15, 0.17), (-0.05, 0.12), (-0.35, 0.2), (-0.3, -0.02), (-0.45, -0.12), (0.05, -0.1)]
    return [
        ("body", [prism("Shard", shard, -0.03, 0.03, blue, bevel=0.01)]),
        ("detail", [tube("Lead", [(0.48, 0.02, 0.02), (0.15, 0.18, 0.02), (-0.05, 0.13, 0.02), (-0.34, 0.21, 0.02)], 0.03, lead)]),
    ]


@bullet("holy")
def holy():
    # Holy Water Sprayer: a drop of holy water, clear blue with a bright heart, a little gold cross shining on it.
    water = neon("Holy", srgb(90, 170, 255), alpha=0.85)
    heart = neon("HolyHeart", srgb(180, 225, 255))
    gold = neon("HolyCross", srgb(255, 210, 90))
    aura = neon("HolyAura", srgb(110, 190, 255), alpha=0.15)
    cross = [prism("CrossBar", [(0.2, 0.025), (-0.12, 0.025), (-0.12, -0.025), (0.2, -0.025)], 0.16, 0.2, gold),
             prism("CrossArm", [(0.11, 0.1), (0.06, 0.1), (0.06, -0.1), (0.11, -0.1)], 0.16, 0.2, gold)]
    return [
        ("body", [drop("Drop", 0.24, 0.65, water, flat=0.7)]),
        ("glow", [drop("Heart", 0.13, 0.35, heart, flat=0.6)]),
        ("core", cross),
        ("aura", [drop("Aura", 0.32, 0.85, aura, flat=0.3)]),
    ]


@bullet("censer")
def censer():
    # Censer Flail: a smouldering lump of incense resin (it spins): an amber chunk, its glowing tip, and two puffs of
    # smoke rolling off behind.
    resin = neon("Resin", srgb(230, 110, 30))
    hot = neon("ResinHot", srgb(255, 220, 120))
    smoke = material("Smoke", srgb(190, 180, 170), rough=1.0)
    rng = __import__("random").Random(3)
    corners = []
    for k, r in enumerate((0.3, 0.2, 0.26, 0.18, 0.28, 0.22)):
        a = 2 * math.pi * k / 6 + rng.uniform(-0.2, 0.2)
        corners += [(r * math.cos(a), r * math.sin(a), rng.uniform(-0.16, -0.06)), (0.7 * r * math.cos(a + 0.4), 0.7 * r * math.sin(a + 0.4), rng.uniform(0.06, 0.16))]
    corners.append((0.02, 0.0, 0.24))
    mesh = bpy.data.meshes.new("Lump")
    bm = bmesh.new()
    for c in corners:
        bm.verts.new(c)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    lump = bpy.data.objects.new("Lump", mesh)
    scene.collection.objects.link(lump)
    lump = finish(lump, resin, smooth=False)
    puffs = [ball("Puff", (d, d, d * 0.8), (x, y, 0.1), smoke) for x, y, d in ((-0.45, 0.05, 0.42), (-0.8, -0.08, 0.32), (-1.05, 0.06, 0.22))]
    return [
        ("body", [lump]),
        ("core", [ball("Tip", (0.2, 0.2, 0.14), (0.02, 0.0, 0.17), hot), ball("Glow", (0.1, 0.1, 0.08), (0.14, 0.1, 0.12), hot)]),
        ("smoke", puffs),
    ]


@bullet("storm")
def storm():
    # Storm Coil: a bolt of lightning about four long, its bright head where the shot really is and the rest trailing
    # behind: a jagged pale ribbon narrowing as it goes, two forks, inside a wider deep-blue glow. (The game mirrors
    # it at random every frame so it jumps about.)
    pale = neon("Bolt", srgb(150, 215, 255))
    deep = neon("BoltGlow", srgb(40, 110, 255), alpha=0.6)
    head = neon("BoltHead", srgb(190, 235, 255))
    zig = [(0.0, 0.0), (-0.8, 0.4), (-1.7, -0.35), (-2.6, 0.32), (-3.45, -0.25), (-4.2, 0.05)]
    forks = [[(-0.8, 0.4), (-1.4, 0.75), (-1.75, 0.68)], [(-2.6, 0.32), (-3.1, 0.7)]]

    def ribbon(name, pts, w0, w1, mat, z0, z1):
        """A flat jagged band through pts, w0 wide at the start narrowing to w1."""
        out = []
        for k in range(len(pts) - 1):
            (ax, ay), (bx, by) = pts[k], pts[k + 1]
            wa = w0 + (w1 - w0) * k / (len(pts) - 1)
            wb = w0 + (w1 - w0) * (k + 1) / (len(pts) - 1)
            dx, dy = bx - ax, by - ay
            n = math.hypot(dx, dy)
            nx, ny = -dy / n, dx / n
            quad = [(ax + nx * wa / 2, ay + ny * wa / 2), (bx + nx * wb / 2, by + ny * wb / 2), (bx - nx * wb / 2, by - ny * wb / 2), (ax - nx * wa / 2, ay - ny * wa / 2)]
            out.append(prism(name, quad, z0, z1, mat))
            out.append(cyl(name + "Joint", wb / 2, z1 - z0, (bx, by, (z0 + z1) / 2), mat, rot=(0, 0, 0), verts=8))
        return out

    core = ribbon("Bolt", zig, 0.16, 0.06, pale, -0.03, 0.03)
    for f in forks:
        core += ribbon("Fork", f, 0.08, 0.03, pale, -0.03, 0.03)
    glow = ribbon("Glow", zig, 0.45, 0.2, deep, -0.1, -0.05)
    for f in forks:
        glow += ribbon("GlowFork", f, 0.24, 0.1, deep, -0.1, -0.05)
    return [
        ("glow", glow),
        ("body", core),
        ("core", [ball("Head", (0.42, 0.42, 0.3), (0, 0, 0), head)]),
    ]


@bullet("starcaller")
def starcaller():
    # Starcaller: a five-pointed star (its points turn as it flies: the game spins that layer) with a white-hot heart,
    # in a gold halo, trailing a comet's tail that stays pointing back the way it came.
    gold = neon("Star", srgb(255, 195, 50))
    white = neon("StarHeart", srgb(255, 250, 225))
    tail = neon("Comet", srgb(255, 180, 70), alpha=0.8)
    tail2 = neon("CometCore", srgb(255, 230, 150))
    aura = neon("StarAura", srgb(255, 190, 70), alpha=0.15)
    return [
        ("points", [prism("Star", star(5, 0.82, 0.34, math.pi / 2), -0.07, 0.07, gold, bevel=0.03)]),
        ("core", [ball("Heart", (0.42, 0.42, 0.3), (0, 0, 0.06), white)]),
        ("glow", [prism("Tail", flat_outline(0.42, 2.6, 0.12, 0.3, tongues=3), -0.12, -0.08, tail, bevel=0.02)]),
        ("detail", [prism("TailCore", flat_outline(0.2, 2.0, 0.1, 1.0, tongues=3), -0.08, -0.04, tail2, bevel=0.01)]),
        ("aura", [cyl("Halo", 0.75, 0.03, (0, 0, -0.14), aura, rot=(0, 0, 0), verts=32)]),
    ]


@bullet("secondhand")
def secondhand():
    # Second Hand: a little gold clock hand flying point first: a slim tapered hand with a red arrow tip, a ring at the
    # pivot and a round counterweight behind.
    gold = neon("Hand", srgb(255, 200, 80))
    red = neon("HandTip", srgb(240, 50, 45))
    brass = neon("HandHub", srgb(255, 235, 160))
    hand = [(0.42, 0.03), (-0.2, 0.05), (-0.2, -0.05), (0.42, -0.03)]
    return [
        ("body", [prism("Hand", hand, -0.03, 0.03, gold), torus("Pivot", 0.1, 0.03, (-0.25, 0, 0), gold, rot=(0, 0, 0)),
                  prism("Tail", [(-0.33, 0.025), (-0.52, 0.025), (-0.52, -0.025), (-0.33, -0.025)], -0.03, 0.03, gold),
                  cyl("Weight", 0.09, 0.06, (-0.58, 0, 0), gold, rot=(0, 0, 0), verts=16)]),
        ("detail", [prism("Tip", [(0.62, 0.0), (0.38, 0.12), (0.42, 0.0), (0.38, -0.12)], -0.04, 0.04, red)]),
        ("core", [cyl("Hub", 0.05, 0.08, (-0.25, 0, 0), brass, rot=(0, 0, 0), verts=12)]),
    ]


@bullet("clockhand")
def clockhand():
    # A broken mantel clock's hand (it whirls): a long blued steel hand with a spade tip and a pierced heart in it, and
    # a brass hub.
    blue = neon("BluedSteel", srgb(70, 85, 170))
    brass = neon("Brass", srgb(240, 190, 90))
    spade = []
    for k in range(25):
        t = math.pi * 2 * k / 24
        x = 0.75 + 0.18 * math.cos(t) * (1 + 0.4 * math.cos(t))
        y = 0.2 * math.sin(t) * (1 - 0.25 * math.cos(t))
        spade.append((x, y))
    spade = spade[:-1]
    return [
        ("body", [prism("Hand", [(0.62, 0.035), (-0.6, 0.06), (-0.6, -0.06), (0.62, -0.035)], -0.04, 0.04, blue),
                  prism("Spade", spade, -0.04, 0.04, blue), prism("Point", [(1.15, 0.0), (0.9, 0.06), (0.9, -0.06)], -0.04, 0.04, blue)]),
        ("core", [cyl("Hub", 0.17, 0.1, (0, 0, 0), brass, rot=(0, 0, 0), verts=16), cyl("Eye", 0.05, 0.1, (0.76, 0, 0.01), brass, rot=(0, 0, 0), verts=10)]),
    ]


@bullet("gear")
def gear():
    # Gear Grinder: a sawtooth steel gear (it turns slowly enough to see its teeth): rim and teeth round six spokes, a
    # brass hub, and a faint gold glow under it so it still shows in the dark.
    steel = material("GearSteel", srgb(160, 165, 180), rough=0.35, metal=0.8)
    dark = material("GearWeb", srgb(50, 52, 62), rough=0.6, metal=0.5)
    brass = neon("GearHub", srgb(240, 190, 90))
    aura = neon("GearGlow", srgb(255, 200, 110), alpha=0.15)
    body = gear_shape("Gear", 1.0, 0.18, 12, steel, spokes=6, tooth=0.17)
    return [
        ("aura", [cyl("Glow", 1.08, 0.03, (0, 0, -0.14), aura, rot=(0, 0, 0), verts=32)]),
        ("detail", [cyl("Web", 0.68, 0.06, (0, 0, -0.04), dark, rot=(0, 0, 0), verts=32)]),
        ("body", body),
        ("core", [cyl("Hub", 0.15, 0.26, (0, 0, 0), brass, rot=(0, 0, 0), verts=16)]),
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
        if lname == "aura":
            # (As faint as the game draws it, 93% see-through, so the picture doesn't oversell it.)
            for o in objs:
                for m in o.data.materials:
                    mix = next((n for n in m.node_tree.nodes if n.type == "MIX_SHADER"), None) if m.node_tree else None
                    if mix:
                        mix.inputs[0].default_value = 0.07
    new = [o for o in scene.objects if o not in before]
    if n in FACE_UP:
        # (Made standing, to face the camera in the game: laid face-up here so the picture shows it.)
        bpy.context.view_layer.update()
        for o in new:
            o.matrix_world = Matrix.Rotation(-math.pi / 2, 4, "Z") @ Matrix.Rotation(-math.pi / 2, 4, "Y") @ o.matrix_world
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
