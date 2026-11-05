# The Spire of Souls, the lobby's landmark: the tower the runs climb, standing at the head of the courtyard. Its four
# stages are the four floors stacked up: the crypt at its foot (the great soul-lit door, with the Normal and Daily
# portal arches either side), the cathedral (stained glass), the observatory drum (a telescope out of its side) and
# the clockwork belfry (a clock on every face), then a needle roof crowned with a soul flame. About 70 wide and
# 180 tall in studs. The front is -Y (Roblox's -Z); the builder turns it to face the courtyard.
# Each glowing part is its own piece (SoulGlow, PortalNormal, PortalDaily, Glass*), so Studio can make it Neon.
# Run: blender -b --factory-startup -P art/blender/lobby_spire.py -- <out dir> [--render]
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

STONE = mottled("Stone", srgb(112, 106, 126), srgb(72, 68, 86), scale=3, rough=0.8)
STONE_DARK = mottled("StoneDark", srgb(74, 70, 88), srgb(48, 45, 58), scale=3, rough=0.85)
TRIM = mottled("Trim", srgb(150, 144, 160), srgb(108, 102, 120), scale=4, rough=0.7)
SLATE = mottled("Slate", srgb(48, 54, 76), srgb(30, 34, 50), scale=8, rough=0.6)
IRON = material("Iron", srgb(36, 34, 42), rough=0.45, metal=0.9)
BRASS = mottled("Brass", srgb(214, 164, 80), srgb(150, 104, 46), scale=5, rough=0.35)
IVORY = mottled("Ivory", srgb(240, 230, 204), srgb(214, 198, 166), scale=3, rough=0.4)
INK = material("Ink", srgb(26, 20, 18), rough=0.6)
BONE = mottled("Bone", srgb(226, 218, 196), srgb(180, 168, 140), scale=4, rough=0.6)
SOUL = material("Soul", srgb(110, 255, 170), rough=0.3, glow=6.0)
PURPLE = material("PortalPurple", srgb(190, 90, 255), rough=0.3, glow=6.0)
GOLD = material("PortalGold", srgb(255, 205, 80), rough=0.3, glow=6.0)
GLASS = {
    "Red": material("GlassRed", srgb(230, 60, 70), rough=0.2, glow=3.0),
    "Blue": material("GlassBlue", srgb(80, 120, 255), rough=0.2, glow=3.0),
    "Amber": material("GlassAmber", srgb(255, 170, 60), rough=0.2, glow=3.0),
    "Star": material("GlassStar", srgb(130, 190, 255), rough=0.2, glow=4.0),
}


def arch(cx, z0, w, h):
    """A pointed (gothic) arch's outline in the XZ plane: w wide, straight sides h high, then two arcs to a point."""
    pts = [(cx - w / 2, z0)]
    for i in range(9):  # left arc, centred on the right foot of the arch
        a = math.radians(180 - 60 * i / 8)
        pts.append((cx + w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    for i in range(1, 9):  # right arc, centred on the left foot
        a = math.radians(60 - 60 * i / 8)
        pts.append((cx - w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    pts.append((cx + w / 2, z0))
    return pts


def arch_on(name, face_y, cx, z0, w, h, mat, out, depth=0.4):
    """An arch standing on a wall whose front is at face_y (facing -Y), sticking out by out."""
    return side_prism(name, arch(cx, z0, w, h), face_y - out, face_y - out + depth, mat)


def buttress(x, y, z0, z1, w, mat=STONE):
    """A buttress stepping in as it rises, with a pinnacle on top."""
    steps = 3
    for i in range(steps):
        a = z0 + (z1 - z0) * i / steps
        b = z0 + (z1 - z0) * (i + 1) / steps
        k = 1 - i * 0.22
        box("Buttress", (w * k, w * k, b - a), (x, y, (a + b) / 2), mat)
        box("Ledge", (w * k + 0.6, w * k + 0.6, 0.6), (x, y, b), TRIM)
    cone("Pinnacle", w * 0.5, w * 2.2, (x, y, z1 + w * 1.1), SLATE, rot=(0, 0, math.pi / 4), verts=4)


def crenels(cx, cy, w, d, z, size=1.4, mat=TRIM):
    """Battlements round the top of a block w by d."""
    box("Parapet", (w + 0.8, d + 0.8, 1.0), (cx, cy, z + 0.5), mat)
    n = max(2, int(w / (size * 2)))
    for i in range(n):
        x = cx - w / 2 + (i + 0.5) * w / n
        box("Merlon", (size, size * 0.8, size), (x, cy - d / 2, z + 1 + size / 2), mat)
        box("Merlon", (size, size * 0.8, size), (x, cy + d / 2, z + 1 + size / 2), mat)
    n = max(2, int(d / (size * 2)))
    for i in range(n):
        y = cy - d / 2 + (i + 0.5) * d / n
        box("Merlon", (size * 0.8, size, size), (cx - w / 2, y, z + 1 + size / 2), mat)
        box("Merlon", (size * 0.8, size, size), (cx + w / 2, y, z + 1 + size / 2), mat)


def turn_about_z(objs, angle, centre=(0, 0)):
    """Turns parts round a vertical line through centre (to repeat a face on every side)."""
    c, s = math.cos(angle), math.sin(angle)
    for o in objs:
        x, y = o.location.x - centre[0], o.location.y - centre[1]
        o.location.x, o.location.y = centre[0] + x * c - y * s, centre[1] + x * s + y * c
        o.rotation_euler.z += angle


def since(n):
    return [p for p in parts[n:] if p.name in bpy.data.objects]


# 0. The plinth: broad steps up to the doors -------------------------------------------------------------------
W0, D0 = 76, 54
for i, (w, d, z) in enumerate(((W0, D0, 0.6), (W0 - 4, D0 - 4, 1.2), (W0 - 8, D0 - 8, 1.8))):
    box("Step", (w, d, 0.6), (0, 0, z - 0.3), STONE_DARK)
for i in range(3):  # the grand stair in front of the great door
    box("Stair", (22 - i * 1.0, 1.4, (i + 1) * 0.6), (0, -D0 / 2 - 3.5 + i * 1.4, (i + 1) * 0.3), TRIM)
tag("Plinth")

# 1. The crypt (floor 1): a heavy hall with corner buttresses ----------------------------------------------------
W1, D1, H1 = 60, 40, 34
Z1 = 1.8
FRONT1 = -D1 / 2
box("CryptHall", (W1, D1, H1), (0, 0, Z1 + H1 / 2), STONE)
box("Plinthband", (W1 + 1.2, D1 + 1.2, 2.4), (0, 0, Z1 + 1.2), STONE_DARK)
box("Stringcourse", (W1 + 1.0, D1 + 1.0, 0.8), (0, 0, Z1 + 22), TRIM)
for x in (-W1 / 2, W1 / 2):
    for y in (-D1 / 2, D1 / 2):
        buttress(x, y, Z1, Z1 + H1 + 2, 5.0)
for x in (-10.5, 10.5):  # buttresses either side of the great door
    buttress(x, FRONT1 - 1.2, Z1, Z1 + 26, 3.2)
crenels(0, 0, W1, D1, Z1 + H1)
# Skull keystone over the great door, and a bone frieze along the front.
blob("Skull", [((0, FRONT1 - 2.0, Z1 + 25.0), 2.0, (1, 0.8, 1.1)), ((0, FRONT1 - 2.3, Z1 + 23.4), 1.2, (0.9, 0.7, 0.6))], BONE, 0.12)
for x in (-0.75, 0.75):
    ball("Eye", (0.7, 0.4, 0.75), (x, FRONT1 - 3.6, Z1 + 25.1), INK)
for i in range(-12, 13):
    if abs(i) > 4:
        ball("Frieze", (0.8, 0.4, 0.8), (i * 2.2, FRONT1 - 0.5, Z1 + 28), BONE)
tag("Crypt")

# The great door (soul-lit) and the rose window over it.
arch_on("Frame", FRONT1, 0, Z1 - 0.2, 16, 10, TRIM, 0.8, depth=1.2)
tag("Crypt")
arch_on("Glow", FRONT1, 0, Z1, 13, 10, SOUL, 1.0, depth=0.3)
cyl("RoseGlow", 4.2, 0.4, (0, FRONT1 - 0.7, Z1 + 29.5), SOUL, rot=(math.pi / 2, 0, 0), verts=32)
tag("SoulGlow")
torus("RoseRing", 4.5, 0.55, (0, FRONT1 - 1.0, Z1 + 29.5), TRIM, rot=(math.pi / 2, 0, 0))
for k in range(8):
    a = k * math.pi / 4
    box("RoseSpoke", (0.35, 0.5, 8.4), (0, FRONT1 - 1.0, Z1 + 29.5), TRIM, rot=(0, a, 0))
cyl("RoseHub", 0.9, 0.7, (0, FRONT1 - 1.1, Z1 + 29.5), TRIM, rot=(math.pi / 2, 0, 0), verts=16)
tag("Crypt")

# The two run portals' arches: Normal (purple, west) and Daily (gold, east), and side windows.
arch_on("Frame", FRONT1, -20, Z1 - 0.2, 12, 9, TRIM, 0.8, depth=1.2)
arch_on("Frame", FRONT1, 20, Z1 - 0.2, 12, 9, TRIM, 0.8, depth=1.2)
tag("Crypt")
arch_on("Glow", FRONT1, -20, Z1, 9, 9, PURPLE, 1.0, depth=0.3)
tag("PortalNormal")
arch_on("Glow", FRONT1, 20, Z1, 9, 9, GOLD, 1.0, depth=0.3)
tag("PortalDaily")

# 2. The cathedral (floor 2): a tall nave with stained lancets ------------------------------------------------
W2, D2, H2 = 40, 30, 38
Z2 = Z1 + H1 + 2.4
FRONT2 = -D2 / 2
box("Nave", (W2, D2, H2), (0, 0, Z2 + H2 / 2), STONE)
box("Stringcourse", (W2 + 1.0, D2 + 1.0, 0.8), (0, 0, Z2 + 4), TRIM)
for x in (-W2 / 2, W2 / 2):
    for y in (-D2 / 2, D2 / 2):
        buttress(x, y, Z2, Z2 + H2 + 1, 3.6)
crenels(0, 0, W2, D2, Z2 + H2, size=1.2)
tag("Cathedral")
colours = ["Red", "Blue", "Amber", "Blue", "Red"]
for side in range(4):  # lancets on every face (the faces are 40 or 30 wide)
    n = len(parts)
    wide = side % 2 == 0
    count = 5 if wide else 3
    span = (W2 if wide else D2) - 10
    for i in range(count):
        x = -span / 2 + span * i / (count - 1)
        arch_on("Frame", -(D2 if wide else W2) / 2, x, Z2 + 9, 4.6, 14, TRIM, 0.5, depth=0.8)
    turn_about_z(since(n), side * math.pi / 2)
    tag("Cathedral")
    for i in range(count):
        n = len(parts)
        x = -span / 2 + span * i / (count - 1)
        arch_on("Glass", -(D2 if wide else W2) / 2, x, Z2 + 9.4, 3.0, 13.6, GLASS[colours[i % 5]], 0.6, depth=0.2)
        turn_about_z(since(n), side * math.pi / 2)
        tag("Glass" + colours[i % 5])

# 3. The observatory (floor 3): a round drum ringed with star-glass, a telescope out of its side ------------------
R3, H3 = 13.5, 22
Z3 = Z2 + H2 + 2.0
cyl("Drum", R3, H3, (0, 0, Z3 + H3 / 2), STONE, rot=(0, 0, 0), verts=40)
cyl("DrumBase", R3 + 1.0, 1.6, (0, 0, Z3 + 0.8), TRIM, rot=(0, 0, 0), verts=40)
cyl("DrumCap", R3 + 1.2, 1.2, (0, 0, Z3 + H3 + 0.6), TRIM, rot=(0, 0, 0), verts=40)
torus("ArmillaryA", R3 + 2.6, 0.35, (0, 0, Z3 + 14), BRASS, rot=(math.radians(18), 0, 0))
torus("ArmillaryB", R3 + 2.6, 0.35, (0, 0, Z3 + 14), BRASS, rot=(0, math.radians(-14), math.radians(40)))
# The telescope: a brass tube leaning out of the east side toward the sky.
tilt = math.radians(50)
cyl("Telescope", 1.5, 18, (R3 + 3, 0, Z3 + 16), BRASS, rot=(0, tilt, 0), verts=20)
cyl("TelescopeLens", 1.9, 1.4, (R3 + 3 + 9 * math.sin(tilt), 0, Z3 + 16 + 9 * math.cos(tilt)), BRASS, rot=(0, tilt, 0), verts=20)
cyl("TelescopeMount", 1.0, 5, (R3 + 0.5, 0, Z3 + 12), IRON, rot=(0, math.pi / 2, 0), verts=12)
tag("Observatory")
for k in range(10):  # tall round-headed windows all round
    n = len(parts)
    arch_on("Glass", -R3 - 0.1, 0, Z3 + 5, 2.6, 9, GLASS["Star"], 0.4, depth=0.5)
    turn_about_z(since(n), k * 2 * math.pi / 10)
    tag("GlassStar")

# 4. The clockwork belfry (floor 4): a square stage with a clock on every face ---------------------------------
W4, H4 = 22, 20
Z4 = Z3 + H3 + 1.2
box("Belfry", (W4, W4, H4), (0, 0, Z4 + H4 / 2), STONE_DARK)
for x in (-W4 / 2, W4 / 2):
    for y in (-W4 / 2, W4 / 2):
        box("Corner", (2.2, 2.2, H4 + 1), (x, y, Z4 + H4 / 2), TRIM)
box("BelfryCornice", (W4 + 2, W4 + 2, 1.2), (0, 0, Z4 + H4 + 0.6), TRIM)
tag("Belfry")
for side in range(4):
    n = len(parts)
    cz = Z4 + H4 / 2 + 1
    face = -W4 / 2 - 0.3
    cyl("Bezel", 7.6, 0.8, (0, face - 0.2, cz), BRASS, rot=(math.pi / 2, 0, 0), verts=48)
    turn_about_z(since(n), side * math.pi / 2)
    tag("Belfry")
    n2 = len(parts)
    cyl("Dial", 7.0, 0.4, (0, face - 0.5, cz), IVORY, rot=(math.pi / 2, 0, 0), verts=48)
    for h in range(12):
        a = h * math.pi / 6
        long = h % 3 == 0
        box("Tick", (0.35 if long else 0.22, 0.2, 1.6 if long else 1.0), (5.8 * math.sin(a), face - 0.75, cz + 5.8 * math.cos(a)), INK, rot=(0, a, 0))
    hour, minute = math.radians(-55), math.radians(60)  # ten past ten (the classic clock-face time)
    box("HourHand", (0.6, 0.25, 3.8), (1.9 * math.sin(hour), face - 0.85, cz + 1.9 * math.cos(hour)), INK, rot=(0, hour, 0))
    box("MinuteHand", (0.4, 0.25, 5.6), (2.8 * math.sin(minute), face - 0.95, cz + 2.8 * math.cos(minute)), INK, rot=(0, minute, 0))
    cyl("Pin", 0.5, 0.4, (0, face - 1.05, cz), BRASS, rot=(math.pi / 2, 0, 0), verts=12)
    turn_about_z(since(n2), side * math.pi / 2)
    tag("ClockFaces")

# 5. The needle roof and the soul flame at the very top -------------------------------------------------------
Z5 = Z4 + H4 + 1.2
cone("Needle", 13.5, 52, (0, 0, Z5 + 26), SLATE, rot=(0, 0, math.pi / 8), verts=8)
torus("Crown", 13.2, 0.6, (0, 0, Z5 + 0.4), TRIM, rot=(0, 0, 0))
for x in (-W4 / 2, W4 / 2):
    for y in (-W4 / 2, W4 / 2):
        cone("Spirelet", 1.8, 10, (x, y, Z5 + 5), SLATE, rot=(0, 0, math.pi / 4), verts=4)
        ball("Finial", (0.8, 0.8, 0.8), (x, y, Z5 + 10.3), BRASS)
for k in range(4):  # little dormers (lucarnes) on the needle's sides
    n = len(parts)
    side_prism("Dormer", [(-2.2, Z5 + 10), (2.2, Z5 + 10), (2.2, Z5 + 14), (0, Z5 + 17), (-2.2, Z5 + 14)], 9.0, 12.5, STONE_DARK)
    turn_about_z(since(n), k * math.pi / 2 + math.pi / 4)
# The flame's iron cradle: four claws closing round the orb.
TOP = Z5 + 52
cyl("Spike", 0.5, 6, (0, 0, TOP + 1), IRON, rot=(0, 0, 0), verts=8)
for k in range(4):
    a = k * math.pi / 2
    tube("Claw", [(0, 0, TOP + 3), (2.4 * math.cos(a), 2.4 * math.sin(a), TOP + 5), (2.2 * math.cos(a), 2.2 * math.sin(a), TOP + 8), (1.0 * math.cos(a), 1.0 * math.sin(a), TOP + 9.5)], 0.32, IRON, taper=0.1)
tag("Needle")
blob("Flame", [((0, 0, TOP + 6.2), 2.2), ((0, 0, TOP + 8.6), 1.4), ((0.3, 0, TOP + 10.4), 0.7)], SOUL, 0.15)
tag("SoulFlame")

print("TOP", TOP + 11, "parts", len(parts))
save("lobby_spire")

if "--render" in sys.argv:
    # A night shot from the courtyard: moonlight, a dark sky, the glows lighting the stone.
    world = bpy.data.worlds.new("Night")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb(20, 24, 44), 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    moon = bpy.data.lights.new("Moon", "SUN")
    moon.energy = 3.2
    moon.color = (0.72, 0.8, 1.0)
    moon_obj = bpy.data.objects.new("Moon", moon)
    moon_obj.rotation_euler = (math.radians(55), 0, math.radians(-35))
    scene.collection.objects.link(moon_obj)
    fill = bpy.data.lights.new("Fill", "SUN")
    fill.energy = 0.35
    fill.color = (0.6, 0.5, 0.9)
    fill_obj = bpy.data.objects.new("Fill", fill)
    fill_obj.rotation_euler = (math.radians(70), 0, math.radians(150))
    scene.collection.objects.link(fill_obj)
    for (x, y, z, c, e) in ((0, -26, 8, (0.45, 1, 0.65), 9000), (-20, -26, 6, (0.75, 0.35, 1), 4000), (20, -26, 6, (1, 0.8, 0.3), 4000)):
        l = bpy.data.lights.new("Glow", "POINT")
        l.energy, l.color, l.shadow_soft_size = e, c, 3
        o = bpy.data.objects.new("Glow", l)
        o.location = (x, y, z)
        scene.collection.objects.link(o)
    ground = bpy.data.meshes.new("Ground")
    import bmesh as _bm
    bm = _bm.new()
    _bm.ops.create_grid(bm, x_segments=1, y_segments=1, size=300)
    bm.to_mesh(ground)
    bm.free()
    g = bpy.data.objects.new("Ground", ground)
    g.data.materials.append(mottled("Flagstone", srgb(66, 64, 74), srgb(44, 42, 52), scale=0.4, rough=0.9))
    scene.collection.objects.link(g)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 128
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
    scene.render.resolution_x, scene.render.resolution_y = 1200, 1600
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 28
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    for name, loc, target in (("spire_front.png", (34, -150, 18), (0, 0, 78)), ("spire_close.png", (26, -80, 6), (0, 0, 22))):
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, name)
        bpy.ops.render.render(write_still=True)
