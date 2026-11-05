# The Soul Forge's set pieces, for the lobby courtyard (placed by src/ServerStorage/Builders/Courtyard.lua, and the
# pedestals by the Forge's own code, Cosmetics.lua): the hearth (a stone furnace burning soul-fire, its hood and
# chimney, bellows, a quench trough, an anvil and a rack of tools), the timber canopy over it, the iron-and-stone
# pedestal each gun for sale rests on, and the gateway with its hanging sign (the sign board is its own piece, so a
# SurfaceGui can go on it). The glowing bits (ForgeFire, ForgeIngot) are their own pieces, for Neon.
# In studs, standing on z = 0, the front -Y (Roblox's -Z).
# Run: blender -b --factory-startup -P art/blender/lobby_forge.py -- <out dir> [--render]
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunkit import *  # noqa: E402,F403

STONE = mottled("Stone", srgb(112, 106, 126), srgb(72, 68, 86), scale=3, rough=0.8)
STONE_DARK = mottled("StoneDark", srgb(74, 70, 88), srgb(48, 45, 58), scale=3, rough=0.85)
TRIM = mottled("Trim", srgb(150, 144, 160), srgb(108, 102, 120), scale=4, rough=0.7)
SOOT = mottled("Soot", srgb(52, 46, 50), srgb(28, 24, 28), scale=5, rough=0.9)
SLATE = mottled("Slate", srgb(48, 54, 76), srgb(30, 34, 50), scale=8, rough=0.6)
IRON = material("Iron", srgb(46, 44, 52), rough=0.4, metal=0.9)
STEEL = material("Steel", srgb(120, 124, 136), rough=0.3, metal=1.0)
BRASS = mottled("Brass", srgb(214, 164, 80), srgb(150, 104, 46), scale=5, rough=0.35)
WOOD = material("Wood", srgb(104, 70, 46), rough=0.6, grain=True)
WOOD_DARK = material("WoodDark", srgb(62, 42, 30), rough=0.6, grain=True)
LEATHER = mottled("Leather", srgb(110, 66, 40), srgb(70, 40, 26), scale=4, rough=0.7)
WATER = material("Water", srgb(20, 40, 46), rough=0.05)
FIRE = material("SoulFire", srgb(90, 240, 220), rough=0.3, glow=7.0)
INGOT = material("Ingot", srgb(255, 150, 60), rough=0.3, glow=5.0)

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


# The hearth: 16 wide, 10 deep, chimney to 24 ----------------------------------------------------------------
hx, hy, _ = place(18)
box("HearthBase", (16, 10, 1.0), (0, 0, 0.5), STONE_DARK)
box("Furnace", (9, 7, 6.5), (0, 1, 4.25), STONE)
box("FurnaceBand", (9.4, 7.4, 0.6), (0, 1, 7.6), TRIM)
cone("Hood", 6.3, 3.4, (0, 1, 9.6), SOOT, rot=(0, 0, math.pi / 4), r2=2.4, verts=4)
box("Chimney", (3.2, 3.2, 13), (0, 1.6, 17.2), STONE)
for z in (13.5, 18, 22.5):
    box("ChimneyBand", (3.5, 3.5, 0.4), (0, 1.6, z), IRON)
box("ChimneyCap", (4.0, 4.0, 0.7), (0, 1.6, 24.0), TRIM)
side_prism("MouthFrame", arch(0, 1.0, 5.4, 1.8), -2.75, -2.35, TRIM)
box("Hearthstone", (6.4, 1.4, 0.5), (0, -3.0, 1.25), TRIM)
# The bellows on the left: two boards and a leather middle, a nozzle into the furnace.
side_prism("BellowsLeather", [(-9.8, 1.6), (-6.0, 2.1), (-6.0, 2.9), (-9.8, 4.0)], -1.2, 1.2, LEATHER)
side_prism("BellowsBoard", [(-10.0, 3.9), (-6.0, 2.85), (-6.0, 3.15), (-10.0, 4.35)], -1.4, 1.4, WOOD)
side_prism("BellowsBoard", [(-10.0, 1.3), (-6.0, 1.85), (-6.0, 2.15), (-10.0, 1.7)], -1.4, 1.4, WOOD)
cyl("Nozzle", 0.25, 2.0, (-5.2, 0, 2.5), BRASS, verts=10)
box("BellowsStand", (3.6, 2.2, 0.6), (-8, 0, 1.3), WOOD_DARK)
# The quench trough on the right.
box("Trough", (4.6, 2.4, 1.8), (7.0, -0.8, 1.9), WOOD_DARK)
box("TroughWater", (4.0, 1.8, 0.2), (7.0, -0.8, 2.6), WATER)
for x in (5.0, 9.0):
    box("TroughBand", (0.2, 2.6, 2.0), (x, -0.8, 1.9), IRON)
# The tool rack behind the trough: hammers and tongs on pegs.
box("RackPost", (0.3, 0.3, 5), (5.4, 3.4, 3.5), WOOD_DARK)
box("RackPost", (0.3, 0.3, 5), (9.4, 3.4, 3.5), WOOD_DARK)
box("RackBar", (4.4, 0.3, 0.3), (7.4, 3.4, 5.6), WOOD_DARK)
for i, x in enumerate((6.0, 7.4, 8.8)):
    if i == 1:  # tongs
        box("Tong", (0.12, 0.12, 2.4), (x - 0.15, 3.1, 4.3), IRON, rot=(0, 0.12, 0))
        box("Tong", (0.12, 0.12, 2.4), (x + 0.15, 3.1, 4.3), IRON, rot=(0, -0.12, 0))
    else:  # hammers
        box("Haft", (0.15, 0.15, 2.2), (x, 3.1, 4.4), WOOD)
        box("HammerHead", (0.9, 0.4, 0.5), (x, 3.1, 3.3), IRON)
# The anvil, on a stump in front of the furnace.
cyl("Stump", 1.1, 2.0, (-3.6, -5.2, 1.0), WOOD_DARK, rot=(0, 0, 0), verts=14)
side_prism("Anvil", [(-5.4, 2.0), (-1.8, 2.0), (-1.8, 2.3), (-2.6, 2.6), (-2.6, 3.2), (-1.4, 3.3), (-1.0, 3.6), (-5.4, 3.6), (-5.4, 3.2), (-4.6, 3.0), (-4.6, 2.6), (-5.4, 2.3)], -5.75, -4.65, STEEL)
box("AnvilHammer", (0.15, 1.8, 0.15), (-2.4, -5.2, 3.75), WOOD, rot=(0, 0, 0.5))
box("AnvilHammerHead", (0.5, 0.4, 0.4), (-2.85, -5.95, 3.75), IRON)
tag("Hearth", (hx, hy, 0))
# The soul-fire in the furnace's mouth and a glowing ingot on the anvil.
side_prism("Fire", arch(0, 1.1, 4.0, 1.6), -2.95, -2.8, FIRE)
blob("Flames", [((0, -3.15, 1.75), 0.75, (1.6, 0.6, 0.8)), ((-0.7, -3.1, 2.35), 0.45), ((0.6, -3.1, 2.55), 0.4), ((0.1, -3.05, 3.0), 0.3)], FIRE, 0.1)
tag("ForgeFire", (hx, hy, 0))
box("Ingot", (1.6, 0.6, 0.35), (-3.4, -5.2, 3.78), INGOT)
tag("ForgeIngot", (hx, hy, 0))

# The canopy: four timber posts, beams, a pitched slate roof (22 by 16, eaves at 12) ------------------------------
cx, cy, _ = place(22)
W, D, E = 22, 16, 12
for x in (-W / 2 + 0.6, W / 2 - 0.6):
    for y in (-D / 2 + 0.6, D / 2 - 0.6):
        box("Post", (0.9, 0.9, E), (x, y, E / 2), WOOD_DARK)
        box("PostFoot", (1.4, 1.4, 0.8), (x, y, 0.4), STONE)
        box("Brace", (0.4, 0.4, 3.0), (x + (1.0 if x < 0 else -1.0), y, E - 1.4), WOOD_DARK, rot=(0, 0.75 if x < 0 else -0.75, 0))
for y in (-D / 2 + 0.6, D / 2 - 0.6):
    box("Beam", (W, 0.8, 0.9), (0, y, E + 0.45), WOOD_DARK)
for x in (-W / 2 + 0.6, 0, W / 2 - 0.6):
    box("TieBeam", (0.8, D, 0.9), (x, 0, E + 0.45), WOOD_DARK)
ridge = 5.0
for side in (-1, 1):  # the two slopes of the roof (along X, the ridge along X too)
    slope = math.atan2(ridge, D / 2 + 1)
    length = math.hypot(ridge, D / 2 + 1)
    box("Roof", (W + 2, length, 0.5), (0, side * (D / 2 + 1) / 2, E + 0.9 + ridge / 2), SLATE, rot=(-side * slope, 0, 0))
box("Ridge", (W + 2.4, 0.7, 0.7), (0, 0, E + 0.9 + ridge + 0.1), IRON)
tag("ForgeCanopy", (cx, cy, 0))

# The pedestal each gun rests on: stone base, a banded block, four twisted iron bars up to a forked cradle ------------
px, py, _ = place(3)
box("PedBase", (2.6, 2.6, 0.5), (0, 0, 0.25), STONE_DARK)
box("PedBlock", (2.0, 2.0, 1.6), (0, 0, 1.3), STONE)
box("PedBand", (2.2, 2.2, 0.3), (0, 0, 2.2), TRIM)
box("Plaque", (1.2, 0.08, 0.6), (0, -1.03, 1.3), BRASS)
for k in range(4):
    a = k * math.pi / 2 + math.pi / 4
    pts = []
    for i in range(7):
        t = i / 6
        b = a + t * math.pi * 0.9
        pts.append((0.45 * math.cos(b), 0.45 * math.sin(b), 2.35 + t * 1.3))
    tube("Twist", pts, 0.08, IRON, smooth=4)
cyl("CradleCup", 0.6, 0.25, (0, 0, 3.75), IRON, rot=(0, 0, 0), verts=12)
for x in (-0.4, 0.4):
    tube("Fork", [(x, 0, 3.8), (x * 1.6, 0, 4.1), (x * 1.5, 0, 4.35)], 0.07, IRON, taper=0.04)
tag("GunPedestal", (px, py, 0))

# The gateway: two stone posts, an iron arch, the sign hanging under it on chains (gap 12 wide, 11 tall) -----------
gx, gy, _ = place(16)
for x in (-7, 7):
    box("GatePost", (2.2, 2.2, 9), (x, 0, 4.5), STONE)
    box("GateFoot", (2.8, 2.8, 0.8), (x, 0, 0.4), STONE_DARK)
    box("GateCap", (2.8, 2.8, 0.6), (x, 0, 9.3), TRIM)
    cone("GateFinial", 1.1, 1.6, (x, 0, 10.4), TRIM, rot=(0, 0, math.pi / 4), verts=4)
torus("GateArch", 7, 0.25, (0, 0, 9.0), IRON, rot=(math.pi / 2, 0, 0), keep=lambda v: v.y > -0.1)
for x in (-3.0, 3.0):
    cyl("Chain", 0.07, 3.0, (x, 0, 13.85), IRON, rot=(0, 0, 0), verts=6)
tag("ForgeGate", (gx, gy, 0))
box("Board", (7.4, 0.3, 2.0), (0, 0, 11.4), WOOD, bevel=0.06)
tag("ForgeSignBoard", (gx, gy, 0))

print("parts", len(parts))
save("lobby_forge")

if "--render" in sys.argv:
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
    l = bpy.data.lights.new("FireLight", "POINT")
    l.energy, l.color, l.shadow_soft_size = 2500, (0.4, 1, 0.9), 2
    o = bpy.data.objects.new("FireLight", l)
    o.location = (hx, -5, 3)
    scene.collection.objects.link(o)
    import bmesh as _bm
    ground = bpy.data.meshes.new("Ground")
    bm = _bm.new()
    _bm.ops.create_grid(bm, x_segments=1, y_segments=1, size=300)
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
    scene.render.resolution_x, scene.render.resolution_y = 2000, 1000
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 32
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    mid = X[0] / 2
    for name, loc, target in (("forge_hearth.png", (hx + 9, -27, 11), (hx, 0, 6)), ("forge_kit.png", (mid, -92, 30), (mid, 0, 7))):
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, name)
        bpy.ops.render.render(write_still=True)
