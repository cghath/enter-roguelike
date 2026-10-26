"""Draws the game's icon (512x512 PNG, no title, so it works with any name): a possessed skull under a haunted
spire on a starry night. A ghost has slipped inside the skull: its eyes burn purple and its wisp curls out of the top.
Run from the repo root:  python tools/make_icon.py assets/icon
It also writes icon_150.png, the size Roblox shows it at on phones, to check it still reads."""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

S = 1024
C = S // 2
BONE = (240, 233, 210)
BONE_SHADE = (222, 212, 184)
INK = (24, 14, 38)
PURPLE = (176, 98, 255)
PURPLE_HOT = (226, 190, 255)
GOLD = (255, 200, 90)


def glow(img, draw_fn, color, radius):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer), color)
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(radius)))


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


img = Image.new("RGBA", (S, S), (0, 0, 0, 255))
d = ImageDraw.Draw(img)

# The night: deep purple at the top fading to near-black, with a soft glow behind the skull.
for y in range(S):
    d.line((0, y, S, y), fill=lerp((54, 26, 96), (12, 6, 22), y / S) + (255,))
glow(img, lambda g, c: g.ellipse((C - 420, C - 360, C + 420, C + 480), fill=c), (120, 60, 200, 150), 120)

# Stars.
rng = random.Random(7)
for _ in range(70):
    x, y, r = rng.randint(0, S), rng.randint(0, int(S * 0.55)), rng.choice((2, 2, 3, 4))
    d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 245, 220, rng.randint(120, 255)))

# The spire behind: a tall dark tower with a pointed roof and lit windows, flanked by two smaller ones.
def tower(cx, w, top, roof, windows):
    tower_col = (30, 18, 50, 255)
    d.rectangle((cx - w, top, cx + w, S), fill=tower_col)
    d.polygon([(cx - w - 18, top), (cx + w + 18, top), (cx, top - roof)], fill=tower_col)
    for i in range(windows):
        wy = top + 50 + i * 95
        glow(img, lambda g, c: g.rounded_rectangle((cx - 16, wy - 26, cx + 16, wy + 26), 14, fill=c), GOLD + (200,), 12)
        d.rounded_rectangle((cx - 11, wy - 21, cx + 11, wy + 21), 10, fill=(255, 214, 120, 255))

tower(C - 330, 70, 420, 170, 3)
tower(C + 330, 70, 380, 190, 3)
tower(C, 120, 150, 230, 2)
# The ground: a graveyard ridge.
d.ellipse((-200, S - 230, S + 200, S + 400), fill=(16, 9, 26, 255))

# The ghost's wisp, curling up out of the skull's crown (drawn first so the skull sits over its root).
def wisp(g, c, grow=0):
    pts = []
    for i in range(40):
        t = i / 39
        x = C + math.sin(t * math.pi * 1.6) * 90 * t + 40 * t
        y = C - 150 - t * 330
        pts.append((x, y, max(2, (1 - t) * 95 + 14 + grow)))
    for x, y, r in pts:
        g.ellipse((x - r, y - r, x + r, y + r), fill=c)

glow(img, lambda g, c: wisp(g, c, 30), PURPLE + (230,), 40)
wisp(d, (205, 160, 255, 255))
wisp(d, (240, 225, 255, 255), -24)

# The skull: a big round cranium, cheekbones, and a jaw with teeth, outlined in ink so it reads small.
cx, cy = C, C + 110
glow(img, lambda g, c: g.ellipse((cx - 330, cy - 320, cx + 330, cy + 300), fill=c), PURPLE + (200,), 50)
d.ellipse((cx - 300, cy - 300, cx + 300, cy + 240), fill=INK + (255,))
d.rounded_rectangle((cx - 205, cy + 80, cx + 205, cy + 330), 70, fill=INK + (255,))
d.ellipse((cx - 280, cy - 280, cx + 280, cy + 220), fill=BONE + (255,))
d.rounded_rectangle((cx - 185, cy + 90, cx + 185, cy + 310), 60, fill=BONE + (255,))
# A soft shade low on the cranium, for roundness.
shade = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(shade).ellipse((cx - 250, cy + 40, cx + 250, cy + 230), fill=BONE_SHADE + (255,))
img.alpha_composite(shade.filter(ImageFilter.GaussianBlur(40)))
d = ImageDraw.Draw(img)
# Teeth: a dark mouth line with gaps.
d.rounded_rectangle((cx - 160, cy + 200, cx + 160, cy + 236), 14, fill=INK + (255,))
for i in range(-3, 4):
    x = cx + i * 46
    d.rectangle((x - 5, cy + 160, x + 5, cy + 290), fill=INK + (255,))
# Nose.
d.polygon([(cx, cy + 60), (cx - 40, cy + 140), (cx + 40, cy + 140)], fill=INK + (255,))

# The eyes: dark sockets with burning purple ghost-light inside (the possession).
for ex in (cx - 125, cx + 125):
    ey = cy - 30
    d.ellipse((ex - 100, ey - 92, ex + 100, ey + 100), fill=INK + (255,))
    glow(img, lambda g, c: g.ellipse((ex - 90, ey - 80, ex + 90, ey + 90), fill=c), PURPLE + (255,), 30)
    d.ellipse((ex - 52, ey - 46, ex + 52, ey + 58), fill=PURPLE + (255,))
    d.ellipse((ex - 28, ey - 22, ex + 28, ey + 30), fill=PURPLE_HOT + (255,))
    d.ellipse((ex - 34, ey - 40, ex - 12, ey - 18), fill=(255, 255, 255, 255))

# Two shots streaking past, for the bullet hell.
def shot(hx, hy, ang, col):
    dx, dy = math.cos(ang), math.sin(ang)
    for k in range(26):
        t = k / 25
        r = 26 * (1 - t) + 4
        x, y = hx - dx * t * 230, hy - dy * t * 230
        a = int(255 * (1 - t))
        d.ellipse((x - r, y - r, x + r, y + r), fill=lerp(col, (255, 255, 255), 0.0) + (a,))
    glow(img, lambda g, c: g.ellipse((hx - 46, hy - 46, hx + 46, hy + 46), fill=c), col + (255,), 18)
    d.ellipse((hx - 22, hy - 22, hx + 22, hy + 22), fill=(255, 250, 235, 255))

shot(860, 300, math.radians(-30), (255, 120, 60))
shot(170, 250, math.radians(215), (110, 230, 255))

out = img.convert("RGB").resize((512, 512), Image.LANCZOS)
out.save(os.path.join(OUT, "icon.png"))
out.resize((150, 150), Image.LANCZOS).save(os.path.join(OUT, "icon_150.png"))
print("wrote", os.path.join(OUT, "icon.png"))

# With the title: one bold gold line across the bottom on a dark band (icon_title.png, and its 150 px check).
from PIL import ImageFont  # noqa: E402

TITLE = "SPIRE OF SOULS"
band = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(band).rectangle((0, S - 250, S, S), fill=(10, 5, 18, 255))
img.alpha_composite(band.filter(ImageFilter.GaussianBlur(30)))
d = ImageDraw.Draw(img)
font = ImageFont.truetype("C:/Windows/Fonts/impact.ttf", 150)
w = d.textlength(TITLE, font=font)
size = 150 * min(1, (S - 90) / w)
font = ImageFont.truetype("C:/Windows/Fonts/impact.ttf", int(size))
w = d.textlength(TITLE, font=font)
x, y = (S - w) / 2, S - 190
glow(img, lambda g, c: g.text((x, y), TITLE, font=font, fill=c), PURPLE + (255,), 16)
d = ImageDraw.Draw(img)
d.text((x, y), TITLE, font=font, fill=GOLD + (255,), stroke_width=9, stroke_fill=INK + (255,))
titled = img.convert("RGB").resize((512, 512), Image.LANCZOS)
titled.save(os.path.join(OUT, "icon_title.png"))
titled.resize((150, 150), Image.LANCZOS).save(os.path.join(OUT, "icon_title_150.png"))
print("wrote", os.path.join(OUT, "icon_title.png"))
