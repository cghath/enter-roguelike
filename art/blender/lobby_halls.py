# The lobby's two halls (the Hall of Souls and the Hall of Arms), rebuilt in the Spire's gothic stone from bays
# (src/ServerStorage/Builders/Halls.lua lays them along the halls' old walls, which stay as the invisible solid
# walls): a wall bay with a pointed window (outside: plinth, string course, the glass glowing; inside: a panelled
# wainscot), a plain bay for short stretches, the pier between bays (a stepped buttress with a pinnacle outside, an
# engaged column inside), a vault rib that springs from the piers across the room, a pitched slate roof, the grand
# entrance (a pointed doorway of three moulded arches between pinnacle towers, a gable with a rose window, and the
# hall's name board), an iron chandelier and a hanging banner. The glowing bits (HallGlass, PortalRose,
# CandleFlames) are their own pieces, for Neon; the name board too, for a SurfaceGui.
# In studs, standing on z = 0, each wall piece's outside facing -Y (Roblox's -Z), its length along X.
# Run: blender -b --factory-startup -P art/blender/lobby_halls.py -- <out dir> [--render]
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

STONE = mottled("Stone", srgb(112, 106, 126), srgb(72, 68, 86), scale=3, rough=0.8)
STONE_DARK = mottled("StoneDark", srgb(74, 70, 88), srgb(48, 45, 58), scale=3, rough=0.85)
TRIM = mottled("Trim", srgb(150, 144, 160), srgb(108, 102, 120), scale=4, rough=0.7)
SLATE = mottled("Slate", srgb(48, 54, 76), srgb(30, 34, 50), scale=8, rough=0.6)
WOOD_DARK = material("WoodDark", srgb(62, 42, 30), rough=0.6, grain=True)
IRON = material("Iron", srgb(40, 38, 46), rough=0.45, metal=0.9)
BRASS = mottled("Brass", srgb(214, 164, 80), srgb(150, 104, 46), scale=5, rough=0.35)
CLOTH = mottled("Cloth", srgb(120, 34, 44), srgb(80, 22, 30), scale=5, rough=0.9)
WAX = material("Wax", srgb(236, 226, 200), rough=0.6)
GLASS = material("HallGlass", srgb(255, 190, 120), rough=0.2, glow=4.0)
ROSE = material("Rose", srgb(110, 255, 170), rough=0.2, glow=5.0)
FLAME = material("Flame", srgb(255, 200, 110), rough=0.3, glow=6.0)
BOARD = material("Board", srgb(38, 32, 40), rough=0.7)

H, T, BAY = 18.0, 2.0, 11.0  # wall height, thickness, a bay's length
X = [0.0]


def place(width):
    x = X[0] + width / 2
    X[0] += width + 6
    return (x, 0, 0)


def arch(cx, z0, w, h, steps=8):
    pts = [(cx - w / 2, z0)]
    for i in range(steps + 1):
        a = math.radians(180 - 60 * i / steps)
        pts.append((cx + w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    for i in range(1, steps + 1):
        a = math.radians(60 - 60 * i / steps)
        pts.append((cx - w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    pts.append((cx + w / 2, z0))
    return pts


def arch_curve(w, z0, h, steps=10):
    """Just the curve of a pointed arch (no sides), for ribs and mouldings: from one foot over the top to the other."""
    pts = [(-w / 2, z0)]
    for i in range(1, steps + 1):
        a = math.radians(180 - 60 * i / steps)
        pts.append((w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    for i in range(1, steps + 1):
        a = math.radians(60 - 60 * i / steps)
        pts.append((-w / 2 + w * math.cos(a), z0 + h + w * math.sin(a)))
    return pts


def wall_core(length, glass):
    """The wall itself, its outside bands and its inside wainscot (outside is -Y)."""
    box("Core", (length, T, H), (0, 0, H / 2), STONE)
    box("Plinth", (length, T + 0.6, 1.6), (0, -0.3, 0.8), STONE_DARK)
    box("String", (length, T + 0.4, 0.5), (0, -0.2, 7.0), TRIM)
    box("Cornice", (length, T + 0.9, 0.9), (0, -0.45, H + 0.15), TRIM)
    box("Wainscot", (length, 0.3, 3.4), (0, T / 2 + 0.15, 1.7), WOOD_DARK)
    box("WainscotRail", (length, 0.5, 0.3), (0, T / 2 + 0.25, 3.5), WOOD_DARK)
    box("InnerString", (length, 0.5, 0.5), (0, T / 2 + 0.25, 14.0), TRIM)


# The bay: 11 long, a tall pointed window in the middle (glass on both faces) --------------------------------------
bx, by, _ = place(BAY)
wall_core(BAY, True)
for y0, y1 in ((-T / 2 - 0.5, -T / 2 + 0.1), (T / 2 - 0.1, T / 2 + 0.5)):
    side_prism("WinFrame", arch(0, 7.6, 4.4, 4.2), y0, y1, TRIM)
side_prism("Sill", [(-2.8, 7.2), (2.8, 7.2), (2.8, 7.7), (-2.8, 7.7)], -T / 2 - 0.9, T / 2 + 0.9, TRIM)
tag("HallBay", (bx, by, 0))
for y0, y1 in ((-T / 2 - 0.65, -T / 2 - 0.5), (T / 2 + 0.5, T / 2 + 0.65)):
    side_prism("Glass", arch(0, 7.9, 3.2, 4.0), y0, y1, GLASS)
for y0, y1 in ((-T / 2 - 0.75, -T / 2 - 0.65), (T / 2 + 0.65, T / 2 + 0.75)):  # tracery: a mullion and a cusp
    side_prism("Mullion", [(-0.12, 7.9), (0.12, 7.9), (0.12, 13.3), (-0.12, 13.3)], y0, y1, IRON)
    side_prism("Transom", [(-1.6, 11.0), (1.6, 11.0), (1.6, 11.24), (-1.6, 11.24)], y0, y1, IRON)
tag("HallGlass", (bx, by, 0))

# A plain bay (no window), for short stretches -------------------------------------------------------------
px, py, _ = place(BAY)
wall_core(BAY, False)
side_prism("Blind", arch(0, 3.6, 4.0, 4.6), -T / 2 - 0.35, -T / 2 + 0.1, TRIM)
side_prism("BlindInner", arch(0, 4.1, 3.0, 4.2), -T / 2 - 0.45, -T / 2 - 0.2, STONE_DARK)
tag("HallBayPlain", (px, py, 0))

# The pier between bays: a stepped buttress outside with a pinnacle, an engaged column inside --------------------
qx, qy, _ = place(4)
for i, (w, d, z0, z1) in enumerate(((2.8, 3.4, 0, 8), (2.4, 2.7, 8, 15), (2.0, 2.0, 15, H + 1.2))):
    box("Buttress", (w, d, z1 - z0), (0, -T / 2 - d / 2 + 0.2, (z0 + z1) / 2), STONE)
    box("Weathering", (w + 0.3, d + 0.2, 0.4), (0, -T / 2 - d / 2 + 0.2, z1), TRIM)
box("PinnacleShaft", (1.6, 1.6, 3.2), (0, -T / 2 - 0.8, H + 2.8), TRIM)
cone("Pinnacle", 1.3, 4.4, (0, -T / 2 - 0.8, H + 6.6), SLATE, rot=(0, 0, math.pi / 4), verts=4)
ball("Finial", (0.6, 0.6, 0.6), (0, -T / 2 - 0.8, H + 8.9), BRASS)
cyl("ColumnBase", 1.15, 1.0, (0, T / 2 + 0.3, 0.5), TRIM, rot=(0, 0, 0), verts=12)
cyl("Column", 0.85, 13.0, (0, T / 2 + 0.35, 7.5), STONE, rot=(0, 0, 0), verts=12)
cyl("Capital", 1.2, 0.8, (0, T / 2 + 0.35, 14.3), TRIM, rot=(0, 0, 0), verts=12)
tag("HallPier", (qx, qy, 0))

# A vault rib, springing from the capitals (z 14.7) across a 34-stud room to just under the ceiling -----------------
rx, ry, _ = place(34)
SPAN, SPRING, RISE = 34.0, 14.7, 3.5
pts = []
for i in range(25):
    u = -1 + 2 * i / 24
    pts.append((u * SPAN / 2, 0, SPRING + RISE * (1 - abs(u)) ** 0.55))
tube("Rib", pts, 0.38, TRIM, smooth=2)
tag("VaultRib", (rx, ry, 0))

# The roof: a pitched slate roof 10 by 10 with a ridge 6 high (stretched to fit each hall); ridge along Y ---------
fx, fy, _ = place(10)
side_prism("RoofPrism", [(-5.6, 0), (5.6, 0), (0, 6)], -5, 5, SLATE)
box("RidgeCap", (0.6, 10.2, 0.5), (0, 0, 6.0), IRON)
box("Eave", (11.6, 10.0, 0.3), (0, 0, 0.0), SLATE)
tag("HallRoof", (fx, fy, 0))

# The grand entrance: 22 wide, the doorway 10 wide and 15.5 to its point, a gable to 28 -------------------------
gx, gy, _ = place(26)
W2 = 11.0
for x in (-W2, W2):  # pinnacle towers either side
    box("Tower", (3.2, 3.6, 22), (x, -1.0, 11), STONE)
    box("TowerBand", (3.5, 3.9, 0.5), (x, -1.0, 7), TRIM)
    box("TowerBand", (3.5, 3.9, 0.5), (x, -1.0, 22), TRIM)
    cone("TowerSpire", 2.4, 7, (x, -1.0, 25.5), SLATE, rot=(0, 0, math.pi / 4), verts=4)
    ball("TowerFinial", (0.8, 0.8, 0.8), (x, -1.0, 29.3), BRASS)
# The face of the portal round the doorway (above it, and either side), stood a little proud of the wall.
side_prism("PortalWall", [(-9.4, 0), (-5.0, 0), (-5.0, 7.5)] + arch_curve(10.0, 7.5, 0)[1:-1] + [(5.0, 7.5), (5.0, 0), (9.4, 0), (9.4, 19), (-9.4, 19)], -2.2, -0.2, STONE)
for k, (w, r) in enumerate(((10.4, 0.45), (11.6, 0.45), (12.8, 0.5))):  # three moulded orders round the arch
    pts = [(p[0], -2.3 - k * 0.15, p[1]) for p in arch_curve(w, 7.5, 0)]
    pts = [(pts[0][0], pts[0][1], 0.6)] + pts + [(pts[-1][0], pts[-1][1], 0.6)]
    tube("Order", pts, r, TRIM, smooth=2)
for x in (-6.4, 6.4):
    box("JambBase", (1.6, 1.6, 0.8), (x, -2.6, 0.4), STONE_DARK)
# The gable over the doorway, its rose window, and a cornice under it.
box("PortalCornice", (19.6, 2.8, 0.7), (0, -1.3, 19.3), TRIM)
side_prism("Gable", [(-9.4, 19.6), (9.4, 19.6), (0, 28)], -2.0, -0.2, STONE)
side_prism("GableEdge", [(-10.0, 19.6), (-9.2, 19.6), (0, 27.6), (9.2, 19.6), (10.0, 19.6), (0, 28.6)], -2.3, -0.1, TRIM)
torus("RoseRing", 2.6, 0.35, (0, -2.25, 23.0), TRIM, rot=(math.pi / 2, 0, 0))
for k in range(6):
    box("RoseSpoke", (0.22, 0.3, 4.8), (0, -2.25, 23.0), TRIM, rot=(0, k * math.pi / 6 * 2 / 2, 0))
blob("Skull", [((0, -2.6, 17.4), 0.9, (1, 0.8, 1.1)), ((0, -2.75, 16.7), 0.55, (0.9, 0.7, 0.6))], TRIM, 0.1)
tag("HallPortal", (gx, gy, 0))
cyl("RoseGlass", 2.4, 0.2, (0, -2.1, 23.0), ROSE, rot=(math.pi / 2, 0, 0), verts=32)
tag("PortalRose", (gx, gy, 0))
box("Board", (11.0, 0.3, 2.4), (0, -2.45, 13.6 + 3.0), BOARD)
tag("HallSignBoard", (gx, gy, 0))

# The chandelier: an iron ring of eight candles on three chains (hangs from 0 down to -6) ---------------------------
cx, cy, _ = place(6)
torus("Ring", 2.2, 0.16, (0, 0, -6), IRON, rot=(0, 0, 0))
torus("InnerRing", 1.0, 0.12, (0, 0, -6.3), IRON, rot=(0, 0, 0))
ball("Boss", (0.8, 0.8, 1.1), (0, 0, -6.6), IRON)
for k in range(3):
    a = k * 2 * math.pi / 3
    tube("Chain", [(2.1 * math.cos(a), 2.1 * math.sin(a), -6), (0.15 * math.cos(a), 0.15 * math.sin(a), -2.4)], 0.06, IRON)
cyl("Drop", 0.08, 2.4, (0, 0, -1.2), IRON, rot=(0, 0, 0), verts=6)
for k in range(8):
    a = k * math.pi / 4
    cyl("Cup", 0.24, 0.2, (2.2 * math.cos(a), 2.2 * math.sin(a), -5.8), BRASS, rot=(0, 0, 0), verts=10)
    cyl("Candle", 0.13, 0.8, (2.2 * math.cos(a), 2.2 * math.sin(a), -5.3), WAX, rot=(0, 0, 0), verts=8)
tag("Chandelier", (cx, cy, 0))
for k in range(8):
    a = k * math.pi / 4
    blob("Flame", [((2.2 * math.cos(a), 2.2 * math.sin(a), -4.6), 0.18, (1, 1, 1.8))], FLAME, 0.05)
tag("CandleFlames", (cx, cy, 0))

# A banner hanging from a pole, its foot cut in a swallowtail (hangs from 0 down to -8) ---------------------------
nx, ny, _ = place(5)
box("Pole", (4.0, 0.25, 0.25), (0, 0, -0.2), IRON)
for x in (-2.1, 2.1):
    ball("PoleKnob", (0.4, 0.4, 0.4), (x, 0, -0.2), BRASS)
side_prism("Cloth", [(-1.7, -0.4), (1.7, -0.4), (1.7, -7.6), (0, -6.6), (-1.7, -7.6)], -0.06, 0.06, CLOTH)
side_prism("Trim", [(-1.7, -1.0), (1.7, -1.0), (1.7, -1.3), (-1.7, -1.3)], -0.09, 0.09, BRASS)
blob("Skull", [((0, -0.12, -3.6), 0.55, (1, 0.5, 1.1)), ((0, -0.14, -4.15), 0.33, (0.9, 0.5, 0.6))], TRIM, 0.08)
tag("Banner", (nx, ny, 0))

print("parts", len(parts))
save("lobby_halls")

if "--render" in sys.argv:
    # A mock-up: a run of bays and piers either side of the entrance, the roof behind, lit by the moon and windows.
    import bmesh as _bm

    def copy_piece(name, loc, rot_z=0.0, scale=(1, 1, 1)):
        for o in [o for o in scene.objects if o.get("piece") == name]:
            c = o.copy()
            c.data = o.data
            c["piece"] = "_mock"
            scene.collection.objects.link(c)
            home = {"HallBay": bx, "HallGlass": bx, "HallBayPlain": px, "HallPier": qx, "HallRoof": fx, "HallPortal": gx,
                    "PortalRose": gx, "HallSignBoard": gx}[name]
            c.location = Vector((c.location.x - home, c.location.y, c.location.z))
            c.location = Vector((c.location.x * scale[0], c.location.y * scale[1], c.location.z * scale[2]))
            c.scale = scale
            c.location = Vector(loc) + c.location
    MX = 400.0
    for i in range(-3, 4):
        if i != 0:
            sx = MX + i * BAY + (6 if i > 0 else -6)
            copy_piece("HallBay", (sx, 0, 0))
            copy_piece("HallGlass", (sx, 0, 0))
    for i in range(-3, 4):
        copy_piece("HallPier", (MX + i * BAY + (6 if i > 0 else -6) + BAY / 2 * (1 if i > 0 else -1), 0, 0))
    copy_piece("HallPortal", (MX, 0, 0))
    copy_piece("PortalRose", (MX, 0, 0))
    copy_piece("HallSignBoard", (MX, 0, 0))
    copy_piece("HallRoof", (MX, 20, H + 0.6), scale=(5.2, 4.0, 1.4))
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
    ground = bpy.data.meshes.new("Ground")
    bm = _bm.new()
    _bm.ops.create_grid(bm, x_segments=1, y_segments=1, size=600)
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
    scene.render.resolution_x, scene.render.resolution_y = 2000, 1100
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 30
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    for name, loc, target in (("halls_front.png", (MX + 18, -70, 14), (MX, 0, 13)), ("halls_kit.png", (X[0] / 2 - 60, -70, 20), (X[0] / 2 - 60, 0, 6))):
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, name)
        bpy.ops.render.render(write_still=True)
