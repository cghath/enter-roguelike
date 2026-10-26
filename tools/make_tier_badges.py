"""Draws the three "Conquered" badge icons (beat the Eclipse on Normal, Hard, Nightmare) as 512x512 PNGs, in the
other badges' style: a gold-ringed medallion with the spire on it, glowing in the tier's colour (Shared.DIFFICULTY),
the Eclipse behind its peak, and one, two or three stars for the tier.
Run from the repo root:  python tools/make_tier_badges.py assets/badges"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

S = 1024
C = S // 2
GOLD = (236, 190, 80)
GOLD_DARK = (176, 128, 40)
INK = (22, 12, 36)
TIERS = [
    ("7 Spire Conquered", (150, 220, 255), 1),
    ("8 Hard Conquered", (255, 170, 80), 2),
    ("9 Nightmare Conquered", (255, 70, 90), 3),
]


def glow(img, draw_fn, color, radius):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer), color)
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(radius)))


def star(d, cx, cy, r, col):
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=col)


def badge(name, col, stars):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # The medallion: a dark disc shading toward the tier colour, in a gold ring.
    for r in range(500, 0, -4):
        k = r / 500
        dark = (20, 12, 34)
        tint = tuple(int(c * 0.35) for c in col)
        d.ellipse((C - r, C - r, C + r, C + r), fill=tuple(int(dark[i] + (tint[i] - dark[i]) * (1 - k)) for i in range(3)) + (255,))
    # The Eclipse: a dark sun with a burning ring, behind the spire's peak.
    ex, ey = C, C - 120
    glow(img, lambda g, c: g.ellipse((ex - 190, ey - 190, ex + 190, ey + 190), fill=c), col + (255,), 40)
    d = ImageDraw.Draw(img)
    d.ellipse((ex - 150, ey - 150, ex + 150, ey + 150), fill=col + (255,))
    d.ellipse((ex - 132, ey - 140, ex + 140, ey + 132), fill=INK + (255,))
    # The spire: a tall tower with a pointed roof and lit windows, on a hill.
    tower = (34, 22, 56, 255)
    d.ellipse((C - 520, C + 230, C + 520, C + 820), fill=tower)
    d.rectangle((C - 95, C - 120, C + 95, C + 330), fill=tower)
    d.polygon([(C - 125, C - 120), (C + 125, C - 120), (C, C - 400)], fill=tower)
    d.rectangle((C - 150, C + 60, C - 95, C + 330), fill=tower)  # buttresses
    d.rectangle((C + 95, C + 60, C + 150, C + 330), fill=tower)
    for wy in (C - 40, C + 80, C + 200):
        glow(img, lambda g, c: g.rounded_rectangle((C - 26, wy - 36, C + 26, wy + 36), 20, fill=c), col + (220,), 14)
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((C - 18, wy - 28, C + 18, wy + 28), 14, fill=tuple(min(255, c + 60) for c in col) + (255,))
    # The tier's stars along the bottom.
    gap = 150
    for i in range(stars):
        sx = C + (i - (stars - 1) / 2) * gap
        glow(img, lambda g, c: star(g, sx, C + 360, 70, c), GOLD + (255,), 14)
        d = ImageDraw.Draw(img)
        star(d, sx, C + 360, 62, GOLD + (255,))
    # The gold ring, and everything outside it cut away.
    d.ellipse((C - 492, C - 492, C + 492, C + 492), outline=GOLD, width=30)
    d.ellipse((C - 444, C - 444, C + 444, C + 444), outline=GOLD_DARK, width=6)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse((C - 507, C - 507, C + 507, C + 507), fill=255)
    img.putalpha(Image.composite(img.getchannel("A"), Image.new("L", (S, S), 0), mask))
    out = img.resize((512, 512), Image.LANCZOS)
    path = os.path.join(OUT, name + ".png")
    out.save(path)
    print("wrote", path)


for tier in TIERS:
    badge(*tier)
