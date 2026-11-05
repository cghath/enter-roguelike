# The Spire courtyard's set pieces (the lobby builder places them, see src/ServerStorage/Builders/Courtyard.lua):
# a stretch of courtyard wall and its pillar, an iron railing, a lamppost, the soul well at the plaza's heart, a
# bench, three graves and a chest tomb, a mourning statue, an urn and a dead tree. In studs, each lying as the
# builder expects: standing on z = 0, its front -Y (Roblox's -Z), long things along X. The glowing bits are pieces
# of their own (LampGlass, WellPool, WellOrb) so Studio can make them Neon.
# Run: blender -b --factory-startup -P art/blender/lobby_kit.py -- <out dir> [--render]
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

STONE = mottled("Stone", srgb(112, 106, 126), srgb(72, 68, 86), scale=3, rough=0.8)
STONE_DARK = mottled("StoneDark", srgb(74, 70, 88), srgb(48, 45, 58), scale=3, rough=0.85)
TRIM = mottled("Trim", srgb(150, 144, 160), srgb(108, 102, 120), scale=4, rough=0.7)
MOSS = mottled("Moss", srgb(70, 96, 64), srgb(40, 58, 40), scale=6, rough=0.9)
IRON = material("Iron", srgb(36, 34, 42), rough=0.45, metal=0.9)
BARK = mottled("Bark", srgb(70, 58, 52), srgb(40, 32, 30), scale=8, rough=0.9)
BONE = mottled("Bone", srgb(226, 218, 196), srgb(180, 168, 140), scale=4, rough=0.6)
SOUL = material("Soul", srgb(110, 255, 170), rough=0.3, glow=6.0)
FLAME = material("Lamp", srgb(255, 200, 120), rough=0.3, glow=6.0)
rng = random.Random(7)

X = [0.0]


def place(width):
    """Where the next piece goes along X: pieces sit apart so they don't shade each other in the bake."""
    x = X[0] + width / 2
    X[0] += width + 6
    return (x, 0, 0)


def arch(cx, z0, w, h, steps=8):
    """A pointed arch's outline in the XZ plane (as on the Spire)."""
    pts = [(cx - w / 2, z0)]
    for i in range(steps + 1):
        a = math.radians(180 - 60 * i / steps)
        pts.append((cx + w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    for i in range(1, steps + 1):
        a = math.radians(60 - 60 * i / steps)
        pts.append((cx - w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    pts.append((cx + w / 2, z0))
    return pts


def spike_rail(length, height, x0=0.0, y=0.0):
    """An iron railing along X: two bars, spear-tipped uprights."""
    box("RailBar", (length, 0.25, 0.25), (x0, y, 0.8), IRON)
    box("RailBar", (length, 0.25, 0.25), (x0, y, height - 0.6), IRON)
    n = int(length / 0.9)
    for i in range(n + 1):
        x = x0 - length / 2 + i * length / n
        cyl("Upright", 0.09, height, (x, y, height / 2), IRON, rot=(0, 0, 0), verts=6)
        cone("Spear", 0.2, 0.6, (x, y, height + 0.3), IRON, rot=(0, 0, 0), verts=4)


# Wall: a 24-stud stretch of courtyard wall, 12 high, with a blind arcade and a coping ----------------------------
x, y, _ = place(24)
L, T, H = 24, 2.4, 12
box("Wall", (L, T, H), (0, 0, H / 2), STONE)
box("Footing", (L, T + 0.8, 1.4), (0, 0, 0.7), STONE_DARK)
box("Coping", (L + 0.2, T + 1.0, 0.8), (0, 0, H + 0.4), TRIM)
for i in range(12):  # rough stones along the coping, so the top line isn't ruler-straight
    box("CopeStone", (1.8, T + 1.1, 0.5), (-L / 2 + 1 + i * 2, 0, H + 0.95), TRIM, rot=(0, rng.uniform(-0.04, 0.04), 0))
for cx in (-6, 6):  # two blind arches on each face
    for face in (-1, 1):
        y0 = face * T / 2
        side_prism("Blind", arch(cx, 2.4, 6.4, 4), (y0 - 0.5) if face < 0 else y0 - 0.1, (y0 + 0.1) if face < 0 else y0 + 0.5, TRIM)
        side_prism("Recess", arch(cx, 2.8, 5.0, 3.6), (y0 - 0.6) if face < 0 else y0 + 0.2, (y0 - 0.2) if face < 0 else y0 + 0.6, STONE_DARK)
for i in range(7):  # moss creeping up from the foot
    box("Moss", (rng.uniform(1.5, 3.5), T + 0.9, rng.uniform(0.5, 1.6)), (rng.uniform(-11, 11), 0, 1.6), MOSS)
tag("Wall", (x, y, 0))

# WallPillar: where walls meet or turn: a square pier with a cap and a skull-and-urn finial ----------------------
x, y, _ = place(5)
box("Pier", (4.4, 4.4, 15), (0, 0, 7.5), STONE)
box("PierFoot", (5.2, 5.2, 1.6), (0, 0, 0.8), STONE_DARK)
box("PierBand", (4.9, 4.9, 0.6), (0, 0, 10), TRIM)
box("PierCap", (5.4, 5.4, 1.0), (0, 0, 15.5), TRIM)
cone("PierRoof", 3.6, 2.4, (0, 0, 17.2), TRIM, rot=(0, 0, math.pi / 4), verts=4)
lathe("Urn", [(0.0, 0), (1.1, 0), (1.4, 0.6), (1.0, 1.6), (0.7, 2.0), (0.9, 2.4), (0.0, 2.4)], STONE_DARK, loc=(0, 0, 18.2))
blob("Skull", [((0, -2.3, 12.4), 0.9, (1, 0.8, 1.1)), ((0, -2.45, 11.7), 0.55, (0.9, 0.7, 0.6))], BONE, 0.1)
for xx in (-0.33, 0.33):
    ball("Eye", (0.3, 0.2, 0.32), (xx, -3.05, 12.45), IRON)
tag("WallPillar", (x, y, 0))

# Railing: a 12-stud iron railing on a low stone kerb (round the plaza's beds, the well, the range) --------------
x, y, _ = place(12)
box("Kerb", (12, 1.2, 1.0), (0, 0, 0.5), STONE_DARK)
n = len(parts)
spike_rail(12, 4.2)
for p in parts[n:]:
    p.location.z += 1.0
tag("Railing", (x, y, 0))

# Lamppost: a cast-iron post with a hanging lantern (the glass is its own piece) --------------------------------
x, y, _ = place(5)
cyl("LampBase", 1.0, 1.2, (0, 0, 0.6), IRON, rot=(0, 0, 0), verts=8)
cyl("LampFoot", 0.7, 1.2, (0, 0, 1.8), IRON, rot=(0, 0, 0), verts=8)
cyl("LampPost", 0.28, 11, (0, 0, 7.4), IRON, rot=(0, 0, 0), verts=8)
for k in range(3):
    torus("Collar", 0.36, 0.08, (0, 0, 3 + k * 3.5), IRON, rot=(0, 0, 0))
tube("Crook", [(0, 0, 12.6), (0, 0, 13.6), (0.6, 0, 14.3), (1.6, 0, 14.1), (2.1, 0, 13.4)], 0.16, IRON)
cyl("Hook", 0.06, 0.6, (2.1, 0, 13.0), IRON, rot=(0, 0, 0), verts=6)
cone("LanternRoof", 0.9, 0.8, (2.1, 0, 12.4), IRON, rot=(0, 0, 0), verts=4)
for a in range(4):  # the cage's corners
    ang = a * math.pi / 2 + math.pi / 4
    box("Cage", (0.1, 0.1, 1.6), (2.1 + 0.6 * math.cos(ang), 0.6 * math.sin(ang), 11.2), IRON)
box("LanternFloor", (1.3, 1.3, 0.2), (2.1, 0, 10.4), IRON)
tag("Lamppost", (x, y, 0))
box("Glass", (1.0, 1.0, 1.4), (2.1, 0, 11.2), FLAME)
tag("LampGlass", (x, y, 0))

# The soul well: an eight-sided basin of soul-light, a central column, a bowl holding a floating soul ----------
x, y, _ = place(22)
R = 9
for k in range(8):  # the basin's eight sides
    a = k * math.pi / 4 + math.pi / 8
    seg = 2 * R * math.tan(math.pi / 8)
    box("BasinWall", (seg + 0.3, 1.4, 2.6), (R * math.cos(a), R * math.sin(a), 1.3), STONE, rot=(0, 0, a + math.pi / 2))
    box("BasinLip", (seg + 0.6, 2.0, 0.5), (R * math.cos(a), R * math.sin(a), 2.85), TRIM, rot=(0, 0, a + math.pi / 2))
    box("BasinPost", (1.8, 1.8, 3.6), ((R + 0.2) * math.cos(a + math.pi / 8), (R + 0.2) * math.sin(a + math.pi / 8), 1.8), TRIM, rot=(0, 0, a))
cyl("BasinFloor", R, 0.4, (0, 0, 0.2), STONE_DARK, rot=(0, 0, 0), verts=8)
cyl("ColumnBase", 2.2, 1.4, (0, 0, 1.4), TRIM, rot=(0, 0, 0), verts=8)
cyl("Column", 1.3, 7, (0, 0, 5.4), STONE, rot=(0, 0, 0), verts=12)
lathe("Bowl", [(0.0, 0), (1.0, 0), (1.4, 0.5), (3.2, 1.4), (3.6, 2.0), (3.2, 2.0), (1.6, 1.3), (0.0, 1.3)], TRIM, loc=(0, 0, 8.8))
for k in range(4):  # four skull spouts round the column, pouring into the pool
    a = k * math.pi / 2
    blob("Spout", [((1.5 * math.cos(a), 1.5 * math.sin(a), 6.2), 0.75, (1, 1, 1.1))], BONE, 0.1)
tag("SoulWell", (x, y, 0))
cyl("Pool", R - 0.6, 0.3, (0, 0, 1.9), SOUL, rot=(0, 0, 0), verts=8)
for k in range(4):
    a = k * math.pi / 2
    tube("Pour", [(2.2 * math.cos(a), 2.2 * math.sin(a), 6.0), (3.0 * math.cos(a), 3.0 * math.sin(a), 5.0), (3.4 * math.cos(a), 3.4 * math.sin(a), 2.0)], 0.22, SOUL, taper=0.4)
tag("WellPool", (x, y, 0))
blob("Orb", [((0, 0, 12.6), 1.6), ((0, 0, 13.8), 0.9), ((0.2, 0, 14.6), 0.45)], SOUL, 0.1)
tag("WellOrb", (x, y, 0))

# Bench: a stone bench on two carved legs ---------------------------------------------------------------------
x, y, _ = place(8)
box("Seat", (8, 2.2, 0.6), (0, 0, 2.0), TRIM, bevel=0.1)
for lx in (-3, 3):
    side_prism("Leg", [(lx - 0.8, 0), (lx + 0.8, 0), (lx + 0.6, 1.7), (lx - 0.6, 1.7)], -0.9, 0.9, STONE)
box("Back", (8, 0.5, 2.2), (0, 1.0, 3.4), TRIM, bevel=0.1)
tag("Bench", (x, y, 0))

# Graves: a round-topped headstone, a cross, an obelisk and a chest tomb -------------------------------------
x, y, _ = place(3)
outline = [(-1.2, 0), (1.2, 0), (1.2, 2.6)] + [(1.2 * math.cos(math.radians(a)), 2.6 + 1.2 * math.sin(math.radians(a))) for a in range(15, 180, 15)] + [(-1.2, 2.6)]
side_prism("Headstone", outline, -0.3, 0.3, STONE, bevel=0.05)
box("Mound", (2.6, 0.8, 0.3), (0, 0, 0.15), STONE_DARK)
box("Moss", (1.6, 0.7, 0.4), (0.3, 0, 0.3), MOSS)
tag("Grave", (x, y, 0))
x, y, _ = place(3)
box("CrossFoot", (1.8, 1.0, 0.8), (0, 0, 0.4), STONE_DARK)
box("CrossPost", (0.6, 0.5, 4.2), (0, 0, 2.6), STONE)
box("CrossArm", (2.6, 0.5, 0.6), (0, 0, 3.6), STONE)
torus("CrossRing", 0.75, 0.12, (0, 0, 3.6), STONE, rot=(math.pi / 2, 0, 0))
tag("GraveCross", (x, y, 0))
x, y, _ = place(3)
box("ObeliskBase", (2.2, 2.2, 1.0), (0, 0, 0.5), STONE_DARK)
box("ObeliskStep", (1.7, 1.7, 0.6), (0, 0, 1.3), TRIM)
prism("Obelisk", [(-0.7, -0.7), (0.7, -0.7), (0.7, 0.7), (-0.7, 0.7)], 1.6, 6.4, STONE)
cone("ObeliskTip", 0.98, 1.0, (0, 0, 6.9), STONE, rot=(0, 0, math.pi / 4), verts=4)
tag("GraveObelisk", (x, y, 0))
x, y, _ = place(6)
box("TombBase", (6, 3, 0.6), (0, 0, 0.3), STONE_DARK)
box("TombChest", (5.4, 2.4, 2.0), (0, 0, 1.6), STONE, bevel=0.08)
box("TombLid", (5.8, 2.8, 0.5), (0, 0, 2.85), TRIM, bevel=0.08)
box("LidCross", (3.8, 0.5, 0.2), (0.2, 0, 3.2), STONE)  # a cross carved in relief on the lid
box("LidCross", (0.5, 1.9, 0.2), (-0.8, 0, 3.2), STONE)
tag("Tomb", (x, y, 0))

# Statue: a hooded mourner with a lantern, on a plinth --------------------------------------------------------
x, y, _ = place(6)
box("StatuePlinth", (4.4, 4.4, 2.4), (0, 0, 1.2), STONE_DARK)
box("StatueStep", (3.8, 3.8, 0.6), (0, 0, 2.7), TRIM)
# (A robe flaring to the ground, sloping shoulders, a deep hood with a dark face, one arm holding out a lantern.)
lathe("Robe", [(0.0, 0), (1.8, 0), (1.75, 0.4), (1.45, 2.5), (1.15, 4.6), (1.0, 5.6), (0.55, 6.2), (0.0, 6.2)], TRIM, loc=(0, 0, 3.0), steps=24)
ball("Shoulders", (2.5, 1.7, 1.1), (0, 0, 8.6), TRIM)
ball("Hood", (1.7, 1.8, 2.2), (0, 0.15, 9.9), TRIM)
ball("Face", (0.95, 0.5, 1.2), (0, -0.62, 9.75), IRON)
for k in (-1, 1):  # folds down the robe
    tube("Fold", [(k * 0.7, -1.2, 3.1), (k * 0.6, -1.0, 6.0), (k * 0.45, -0.8, 8.2)], 0.16, TRIM, taper=0.08)
tube("Arm", [(1.0, -0.1, 8.6), (1.5, -0.8, 7.9), (1.7, -1.5, 7.4)], 0.33, TRIM, taper=0.25)
cyl("LanternChain", 0.05, 0.8, (1.7, -1.6, 6.9), IRON, rot=(0, 0, 0), verts=6)
box("StatueLantern", (0.7, 0.7, 0.9), (1.7, -1.6, 6.1), IRON)
tag("Statue", (x, y, 0))

# Urn: a stone urn on a pedestal, a dead shrub in it -------------------------------------------------------
x, y, _ = place(3)
box("UrnPedestal", (1.8, 1.8, 2.2), (0, 0, 1.1), STONE)
lathe("UrnBody", [(0.0, 0), (0.6, 0), (1.2, 0.8), (1.3, 1.4), (0.9, 2.0), (1.1, 2.3), (0.0, 2.3)], TRIM, loc=(0, 0, 2.2))
for k in range(6):
    a = k * math.pi / 3 + 0.3
    tube("Twig", [(0, 0, 4.3), (0.6 * math.cos(a), 0.6 * math.sin(a), 5.4), (1.0 * math.cos(a + 0.4), 1.0 * math.sin(a + 0.4), 6.2)], 0.07, BARK, taper=0.01)
tag("Urn", (x, y, 0))

# DeadTree: a twisted, leafless tree about 20 tall ----------------------------------------------------------
x, y, _ = place(14)


def branch(start, direction, length, r, depth):
    if depth == 0 or r < 0.06:
        return
    pts = [start]
    d = Vector(direction).normalized()
    p = Vector(start)
    for i in range(3):
        d = (d + Vector((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), rng.uniform(-0.1, 0.25)))).normalized()
        p = p + d * (length / 3)
        pts.append(tuple(p))
    tube("Branch", pts, r, BARK, taper=r * 0.45)
    for _ in range(2 if depth > 1 else 3):
        nd = (d + Vector((rng.uniform(-0.9, 0.9), rng.uniform(-0.9, 0.9), rng.uniform(0.0, 0.6)))).normalized()
        branch(tuple(p), tuple(nd), length * 0.62, r * 0.5, depth - 1)


tube("Trunk", [(0, 0, 0), (0.3, 0.1, 3), (-0.2, 0.3, 6), (0.4, -0.1, 9)], 0.9, BARK, taper=0.55)
for k in range(5):  # roots
    a = k * 2 * math.pi / 5 + rng.uniform(-0.3, 0.3)
    tube("Root", [(0, 0, 1.0), (1.2 * math.cos(a), 1.2 * math.sin(a), 0.4), (2.6 * math.cos(a), 2.6 * math.sin(a), -0.1)], 0.45, BARK, taper=0.1)
for a in (0.4, 2.5, 4.4):
    branch((0.4, -0.1, 9), (math.cos(a) * 0.7, math.sin(a) * 0.7, 1), 7, 0.5, 3)
tag("DeadTree", (x, y, 0))

print("parts", len(parts))
save("lobby_kit")

if "--render" in sys.argv:
    # A lineup of every piece, lit by moonlight and its own glows.
    world = bpy.data.worlds.new("Night")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb(26, 30, 52), 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    for rot, e, c in (((55, 0, -35), 3.4, (0.75, 0.82, 1.0)), ((65, 0, 150), 0.8, (0.6, 0.5, 0.9))):
        s = bpy.data.lights.new("Sun", "SUN")
        s.energy, s.color = e, c
        o = bpy.data.objects.new("Sun", s)
        o.rotation_euler = tuple(math.radians(v) for v in rot)
        scene.collection.objects.link(o)
    import bmesh as _bm
    ground = bpy.data.meshes.new("Ground")
    bm = _bm.new()
    _bm.ops.create_grid(bm, x_segments=1, y_segments=1, size=400)
    bm.to_mesh(ground)
    bm.free()
    g = bpy.data.objects.new("Ground", ground)
    g.data.materials.append(mottled("Flagstone", srgb(66, 64, 74), srgb(44, 42, 52), scale=0.4, rough=0.9))
    scene.collection.objects.link(g)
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
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Punchy"
    scene.render.resolution_x, scene.render.resolution_y = 2000, 900
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 35
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    q1, q3 = X[0] * 0.27, X[0] * 0.75
    for name, loc, target in (("kit_lineup_a.png", (q1, -78, 26), (q1, 0, 5)), ("kit_lineup_b.png", (q3, -70, 24), (q3, 0, 5))):
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, name)
        bpy.ops.render.render(write_still=True)
