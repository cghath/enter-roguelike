# The Long Pergola's five floor mosaics (floor 5, the Dawnlit Garden), made as flat images by script: square tiles
# on pale grout, each picture one floor below: a skull (the Crypt), a bell (the Hollow Cathedral), a crescent moon
# and stars (the Starlit Observatory), a clock face (the Clockwork Belfry), and the unfinished fifth, a bare tree with
# its last tiles missing (the top right is bare mortar, a few loose tiles lying in it).
# Each is drawn tile by tile from simple shapes (no textures or fonts): the tiles' colours wander a little, as real
# tiles do. Seen from above, north (the picture's top) toward the Crown.
# Run: blender -b --factory-startup -P art/blender/garden_mosaics.py -- <out dir>
# Writes mosaic_skull.png, mosaic_bell.png, mosaic_moon.png, mosaic_clock.png, mosaic_tree.png (1024 x 1024 each)
# and mosaics_preview.png (all five in a row, as they lie along the path).
import math
import os
import random
import sys

import bpy

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
os.makedirs(OUT, exist_ok=True)
SIZE = 1024
N = 32  # tiles across
TILE = SIZE // N
GROUT = 3


def lin(c):
    # (A new image's pixels are its own sRGB values, so the colour goes in as it is.)
    return tuple(v / 255 for v in c)


def seg(px, py, ax, ay, bx, by):
    """Distance from a point to a line segment."""
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


# Each picture: f(x, y) -> a colour, or None for the background, with x, y from -1 to 1 (y up).
STONE = (170, 160, 136)
BORDER = (150, 170, 120)


def skull(x, y):
    bone, dark = (236, 230, 200), (40, 60, 44)
    if math.hypot((x + 0.22) / 0.16, (y - 0.02) / 0.19) < 1 or math.hypot((x - 0.22) / 0.16, (y - 0.02) / 0.19) < 1:
        return dark
    if abs(x) < 0.08 and -0.26 < y < -0.1 and abs(x) < (y + 0.26) * 0.6:
        return dark
    if -0.62 < y < -0.4 and abs(x) < 0.3 and (abs(x * 10) % 1.4) < 0.25:
        return dark
    if math.hypot(x / 0.6, (y - 0.08) / 0.55) < 1 or (abs(x) < 0.36 and -0.66 < y < -0.2):
        return bone
    return None


def bell(x, y):
    gold, deep = (232, 180, 70), (150, 100, 40)
    if math.hypot(x, y + 0.72) < 0.12:
        return deep
    if math.hypot(x, y - 0.68) < 0.16 and math.hypot(x, y - 0.68) > 0.07:
        return deep
    if -0.58 < y < 0.58:
        t = (y + 0.58) / 1.16
        w = 0.7 - 0.36 * t ** 0.6
        if y < -0.48:
            w += 0.1
        if abs(x) < w:
            return deep if (-0.58 < y < -0.48 or 0.1 < y < 0.16) else gold
    return None


def moon(x, y):
    silver, star = (220, 226, 240), (255, 230, 150)
    sky = (40, 52, 100)
    for sx, sy, r in ((0.55, 0.55, 0.07), (0.7, -0.15, 0.05), (-0.6, -0.6, 0.06), (0.35, -0.65, 0.04), (-0.7, 0.6, 0.05)):
        if abs(x - sx) + abs(y - sy) < r * 1.6:
            return star
    if math.hypot(x + 0.05, y) < 0.6 and math.hypot(x - 0.22, y - 0.12) > 0.5:
        return silver
    if math.hypot(x, y) < 0.92:
        return sky
    return None


def clock(x, y):
    face, ink, brass = (240, 228, 196), (50, 36, 26), (210, 150, 70)
    r = math.hypot(x, y)
    if r < 0.07:
        return brass
    if seg(x, y, 0, 0, 0.0, 0.62) < 0.045 or seg(x, y, 0, 0, 0.36, -0.2) < 0.06:
        return ink
    a = math.atan2(y, x)
    if 0.66 < r < 0.78 and min(abs(a - math.pi / 6 * k) for k in range(-6, 7)) < 0.07:
        return ink
    if r < 0.8:
        return face
    if r < 0.92:
        return brass
    return None


def tree(x, y, missing=False):
    bark, leaf = (246, 242, 232), (130, 170, 110)
    branches = [((0, -0.85), (0, -0.1)), ((0, -0.1), (-0.45, 0.35)), ((0, -0.1), (0.5, 0.4)), ((-0.45, 0.35), (-0.6, 0.7)),
                ((-0.45, 0.35), (-0.15, 0.65)), ((0.5, 0.4), (0.35, 0.75)), ((0.5, 0.4), (0.8, 0.6)), ((0, -0.1), (0.05, 0.6))]
    for (ax, ay), (bx, by) in branches:
        w = 0.09 if ay < -0.2 else 0.05
        if seg(x, y, ax, ay, bx, by) < w:
            return bark
    if y < -0.85 and abs(x) < 0.7:
        return leaf
    return None


PICTURES = {"skull": skull, "bell": bell, "moon": moon, "clock": clock, "tree": tree}


def paint(name, fn):
    rng = random.Random(name)
    px = [0.0] * (SIZE * SIZE * 4)
    grout = lin((132, 124, 106))
    for ty in range(N):
        for tx in range(N):
            x = (tx + 0.5) / N * 2 - 1
            y = (ty + 0.5) / N * 2 - 1
            edge = tx in (0, N - 1) or ty in (0, N - 1)
            c = BORDER if edge else (fn(x, y) or STONE)
            # (The unfinished tree: the top right corner is bare mortar, its last tiles missing.)
            gone = name == "tree" and not edge and (x > 0.25 and y > 0.2 and (x - 0.25) + (y - 0.2) > 0.12)
            if gone and rng.random() < 0.92:
                c = None
            j = rng.uniform(0.88, 1.06)
            col = lin(tuple(min(255, v * j) for v in c)) if c else grout
            for py in range(ty * TILE, ty * TILE + TILE):
                for pxx in range(tx * TILE, tx * TILE + TILE):
                    g = (pxx - tx * TILE) < GROUT or (py - ty * TILE) < GROUT
                    i = (py * SIZE + pxx) * 4
                    v = grout if (g or c is None) else col
                    px[i], px[i + 1], px[i + 2], px[i + 3] = v[0], v[1], v[2], 1.0
    img = bpy.data.images.new("mosaic_" + name, SIZE, SIZE)
    img.pixels.foreach_set(px)
    img.filepath_raw = os.path.join(OUT, "mosaic_" + name + ".png")
    img.file_format = "PNG"
    img.save()
    return px


bpy.ops.wm.read_factory_settings(use_empty=True)
rows = []
for name, fn in PICTURES.items():
    rows.append(paint(name, fn))
    print("wrote", "mosaic_" + name + ".png")

# The preview: the five side by side at a quarter size, in path order (south to north reads left to right).
S = SIZE // 4
W = S * 5 + 16 * 6
prev = [0.3] * (W * (S + 32) * 4)
for k, px in enumerate(rows):
    ox = 16 + k * (S + 16)
    for y in range(S):
        for x in range(S):
            i = ((y * 4) * SIZE + x * 4) * 4
            o = ((y + 16) * W + ox + x) * 4
            prev[o:o + 4] = px[i:i + 4]
img = bpy.data.images.new("preview", W, S + 32)
img.pixels.foreach_set(prev)
img.filepath_raw = os.path.join(OUT, "mosaics_preview.png")
img.file_format = "PNG"
img.save()
print("done mosaics")
