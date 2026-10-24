"""Draws Enter's 9 shop icons (8 Game Passes and the tip jar) as 512x512 PNGs, in the badges' style."""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

S = 1024
C = S // 2
BONE = (238, 232, 208)
GOLD = (236, 190, 80)
GOLD_DARK = (176, 128, 40)
PURPLE = (176, 98, 255)
INK = (28, 18, 44)
IMPACT = "C:/Windows/Fonts/impact.ttf"


def base():
    img = Image.new("RGBA", (S, S), (20, 12, 34, 255))
    d = ImageDraw.Draw(img)
    for r in range(500, 0, -4):
        k = r / 500
        col = (int(26 + 34 * (1 - k)), int(16 + 18 * (1 - k)), int(46 + 52 * (1 - k)), 255)
        d.ellipse((C - r, C - r, C + r, C + r), fill=col)
    d.ellipse((C - 492, C - 492, C + 492, C + 492), outline=GOLD, width=30)
    d.ellipse((C - 444, C - 444, C + 444, C + 444), outline=GOLD_DARK, width=6)
    return img


def glow(img, draw_fn, color, radius=28):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer), color)
    layer = layer.filter(ImageFilter.GaussianBlur(radius))
    img.alpha_composite(layer)


def star(d, cx, cy, r, col, points=5, inner=0.45):
    pts = []
    for i in range(points * 2):
        a = -math.pi / 2 + i * math.pi / points
        rr = r if i % 2 == 0 else r * inner
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=col)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def comet(img, core, glow_col, tail, colour_at=None):
    """A shot streaking up and to the right: a tapering tail that fades from tail to glow, then a bright head."""
    hx, hy = C + 150, C - 150  # the head
    tx, ty = C - 330, C + 330  # the tail's end
    dx, dy = hx - tx, hy - ty
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    glow(img, lambda d, c: d.ellipse((hx - 170, hy - 170, hx + 170, hy + 170), fill=c), glow_col, 60)
    d = ImageDraw.Draw(img)
    steps = 60
    for i in range(steps):
        t0, t1 = i / steps, (i + 1) / steps
        w0, w1 = 12 + 120 * t0, 12 + 120 * t1
        x0, y0 = tx + dx * t0, ty + dy * t0
        x1, y1 = tx + dx * t1, ty + dy * t1
        col = colour_at(t0) if colour_at else lerp(tail, glow_col, t0)
        d.polygon([(x0 + nx * w0, y0 + ny * w0), (x1 + nx * w1, y1 + ny * w1), (x1 - nx * w1, y1 - ny * w1), (x0 - nx * w0, y0 - ny * w0)], fill=col)
    d.ellipse((hx - 135, hy - 135, hx + 135, hy + 135), fill=colour_at(1) if colour_at else glow_col)
    d.ellipse((hx - 80, hy - 80, hx + 80, hy + 80), fill=core)
    return d


def bat(d, cx, cy, s, col):
    """A bat with spread wings: a body, ears, and scalloped wings."""
    wing = [(0, -10), (60, -60), (110, -50), (150, -90), (190, -40), (170, 10), (140, -5), (115, 25), (85, 0), (55, 30), (20, 20)]
    for sx in (-1, 1):
        d.polygon([(cx + sx * x * s, cy + y * s) for x, y in wing], fill=col)
    d.ellipse((cx - 26 * s, cy - 40 * s, cx + 26 * s, cy + 40 * s), fill=col)
    d.polygon([(cx - 22 * s, cy - 30 * s), (cx - 14 * s, cy - 62 * s), (cx - 4 * s, cy - 34 * s)], fill=col)
    d.polygon([(cx + 22 * s, cy - 30 * s), (cx + 14 * s, cy - 62 * s), (cx + 4 * s, cy - 34 * s)], fill=col)
    for sx in (-1, 1):
        d.ellipse((cx + sx * 10 * s - 5 * s, cy - 20 * s, cx + sx * 10 * s + 5 * s, cy - 10 * s), fill=(255, 90, 120))


def skull(d, cx, cy, s, eye):
    d.ellipse((cx - 150 * s, cy - 170 * s, cx + 150 * s, cy + 110 * s), fill=BONE)
    d.rounded_rectangle((cx - 92 * s, cy + 40 * s, cx + 92 * s, cy + 170 * s), radius=26 * s, fill=BONE)
    for sx in (-1, 1):
        d.ellipse((cx + sx * 62 * s - 44 * s, cy - 40 * s, cx + sx * 62 * s + 44 * s, cy + 46 * s), fill=eye)
    d.polygon([(cx, cy + 62 * s), (cx - 20 * s, cy + 100 * s), (cx + 20 * s, cy + 100 * s)], fill=INK)
    for k in range(-2, 3):
        x = cx + k * 34 * s
        d.line((x, cy + 120 * s, x, cy + 168 * s), fill=INK, width=int(8 * s))


def save(img, name):
    img.resize((512, 512), Image.LANCZOS).convert("RGB").save(os.path.join(OUT, name + ".png"))


# 1. Ghostfire Trail: a green soul-flame shot with flickering flames along its tail.
img = base()
d = comet(img, (235, 255, 238), (60, 255, 120), (20, 120, 60))
for k in range(5):
    t = 0.2 + k * 0.15
    x, y = C - 330 + 480 * t, C + 330 - 480 * t
    r = 30 + 40 * t
    d.polygon([(x - r, y + r * 0.2), (x + r * 0.2, y - r * 1.6), (x + r, y + r * 0.2)], fill=(120, 255, 160))
save(img, "1 Ghostfire Trail")

# 2. Blood Moon Trail: a red shot crossing a blood-red moon.
img = base()
glow(img, lambda d, c: d.ellipse((C - 380, C - 380, C - 80, C - 80), fill=c), (200, 30, 50), 40)
d = ImageDraw.Draw(img)
d.ellipse((C - 370, C - 370, C - 90, C - 90), fill=(150, 20, 35))
d.ellipse((C - 300, C - 330, C - 220, C - 250), fill=(120, 12, 26))
d.ellipse((C - 200, C - 220, C - 150, C - 170), fill=(120, 12, 26))
comet(img, (255, 220, 210), (215, 30, 50), (70, 0, 15))
save(img, "2 Blood Moon Trail")

# 3. Starlight Trail: a white-gold shot shedding stars.
img = base()
d = comet(img, (255, 255, 255), (255, 220, 130), (130, 160, 255))
for (x, y, r) in ((C - 230, C + 60, 40), (C - 60, C + 230, 34), (C - 300, C - 120, 28), (C + 120, C + 220, 30), (C + 300, C + 60, 44), (C + 30, C - 330, 30)):
    star(d, x, y, r, (255, 240, 180), 4, 0.35)
save(img, "3 Starlight Trail")

# 4. Prism Trail: a rainbow shot.
img = base()
comet(img, (255, 255, 255), (255, 120, 220), (255, 60, 60), colour_at=lambda t: tuple(int(v * 255) for v in __import__("colorsys").hsv_to_rgb(t * 0.85, 0.85, 1)))
save(img, "4 Prism Trail")

# 5. Bat Swarm: bats bursting out of a purple soul.
img = base()
glow(img, lambda d, c: d.ellipse((C - 120, C - 60, C + 120, C + 180), fill=c), PURPLE, 50)
bats = ((C, C - 190, 1.0), (C - 215, C - 30, 0.8), (C + 215, C - 50, 0.85), (C - 150, C + 230, 0.7), (C + 160, C + 220, 0.72), (C - 120, C - 330, 0.5), (C + 130, C - 320, 0.55))
# (A pale glow behind each bat, so the dark silhouettes stand out against the dark disc.)
glow(img, lambda d, c: [bat(d, x, y, s * 1.15, c) for (x, y, s) in bats], (220, 180, 255), 22)
d = ImageDraw.Draw(img)
d.ellipse((C - 100, C - 40, C + 100, C + 160), fill=(205, 160, 255))
for (x, y, s) in bats:
    bat(d, x, y, s, (30, 12, 50))
save(img, "5 Bat Swarm")

# 6. Lightning Strike: a bolt striking a glowing skull.
img = base()
bolt = [(C + 40, C - 370), (C - 120, C - 120), (C + 10, C - 120), (C - 140, C + 120), (C + 160, C - 180), (C + 20, C - 180), (C + 140, C - 370)]
glow(img, lambda d, c: d.polygon(bolt, fill=c), (170, 210, 255), 40)
d = ImageDraw.Draw(img)
skull(d, C - 10, C + 170, 0.95, (120, 200, 255))
d.polygon(bolt, fill=(235, 245, 255))
for (x, y, r) in ((C - 300, C - 40, 30), (C + 300, C + 40, 26), (C - 260, C + 300, 22)):
    star(d, x, y, r, (190, 220, 255), 4, 0.3)
save(img, "6 Lightning Strike")

# 7. Soul Vortex: a spiral of souls pouring into a bright centre.
img = base()
glow(img, lambda d, c: d.ellipse((C - 140, C - 140, C + 140, C + 140), fill=c), PURPLE, 60)
d = ImageDraw.Draw(img)
for arm in range(3):
    for k in range(26):
        t = k / 25
        a = arm * 2 * math.pi / 3 + t * 4.2
        r = 300 * (1 - t) + 40
        size = 12 + 28 * (1 - t)
        col = lerp((150, 255, 230), (210, 140, 255), t)
        x, y = C + math.cos(a) * r, C + math.sin(a) * r
        d.ellipse((x - size, y - size, x + size, y + size), fill=col)
d.ellipse((C - 70, C - 70, C + 70, C + 70), fill=(250, 235, 255))
save(img, "7 Soul Vortex")

# 8. VIP: a crown over big gold letters.
img = base()
glow(img, lambda d, c: d.rectangle((C - 300, C - 60, C + 300, C + 240), fill=c), GOLD, 50)
d = ImageDraw.Draw(img)
crown = [(C - 200, C - 90), (C - 230, C - 330), (C - 110, C - 210), (C, C - 370), (C + 110, C - 210), (C + 230, C - 330), (C + 200, C - 90)]
d.polygon(crown, fill=GOLD)
d.rectangle((C - 200, C - 120, C + 200, C - 75), fill=GOLD_DARK)
for x, col in ((-110, (255, 90, 130)), (0, (120, 200, 255)), (110, (120, 255, 150))):
    d.ellipse((C + x - 24, C - 120, C + x + 24, C - 74), fill=col)
d.text((C, C + 110), "VIP", font=ImageFont.truetype(IMPACT, 330), fill=(255, 220, 120), anchor="mm", stroke_width=12, stroke_fill=INK)
save(img, "8 VIP")

# 9. Tip Jar: a glass jar of glowing souls with a heart on it.
img = base()
glow(img, lambda d, c: d.rounded_rectangle((C - 200, C - 160, C + 200, C + 330), radius=70, fill=c), (120, 255, 220), 40)
d = ImageDraw.Draw(img)
d.rounded_rectangle((C - 210, C - 170, C + 210, C + 330), radius=80, fill=(70, 90, 120))
d.rounded_rectangle((C - 190, C - 150, C + 190, C + 310), radius=70, fill=(36, 44, 70))
for (x, y, r) in ((C - 100, C + 230, 50), (C + 40, C + 250, 56), (C + 120, C + 170, 44), (C - 40, C + 140, 48), (C - 130, C + 110, 36), (C + 80, C + 70, 40)):
    d.ellipse((x - r, y - r, x + r, y + r), fill=(120, 255, 220))
    d.ellipse((x - r * 0.45, y - r * 0.45, x + r * 0.45, y + r * 0.45), fill=(225, 255, 245))
d.rounded_rectangle((C - 160, C - 250, C + 160, C - 160), radius=24, fill=(150, 100, 60))
d.rectangle((C - 170, C - 120, C - 140, C + 260), fill=(140, 170, 210))  # glass shine
hx, hy = C, C - 30
d.ellipse((hx - 90, hy - 60, hx + 6, hy + 36), fill=(255, 90, 130))
d.ellipse((hx - 6, hy - 60, hx + 90, hy + 36), fill=(255, 90, 130))
d.polygon([(hx - 84, hy + 4), (hx + 84, hy + 4), (hx, hy + 110)], fill=(255, 90, 130))
save(img, "9 Tip Jar")

print("saved to", OUT)
