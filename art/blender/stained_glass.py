# The stained glass in the Spire of Souls (lobby): each window drawn pane by pane from code and saved as a PNG with
# the arch cut out, for Builders/Courtyard.lua to hang on the tower's front. Run inside Blender (for its numpy and PNG
# saving): blender -b --factory-startup -P art/blender/stained_glass.py -- <out dir>
# Writes one PNG per window and preview.png (those named after the out dir, or the Spire's, side by side on black).
import math
import os
import sys

import bpy
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
SS = 2  # drawn at twice the size, then averaged down
LEAD = (20, 16, 24)
PI = math.pi


def noise(rng, shape, cells):
    """Smooth random values in 0..1: a coarse grid of random numbers, blended up to shape (rows, columns)."""
    rows, cols = shape
    ny = max(2, int(cells * rows / max(rows, cols)) + 2)
    nx = max(2, int(cells * cols / max(rows, cols)) + 2)
    grid = rng.random_sample((ny, nx))
    v = np.linspace(0, ny - 1.001, rows)
    u = np.linspace(0, nx - 1.001, cols)
    vi, ui = v.astype(int), u.astype(int)
    vf, uf = (v - vi)[:, None], (u - ui)[None, :]
    vf, uf = vf * vf * (3 - 2 * vf), uf * uf * (3 - 2 * uf)
    a = grid[vi][:, ui]
    b = grid[vi][:, ui + 1]
    c = grid[vi + 1][:, ui]
    d = grid[vi + 1][:, ui + 1]
    return (a * (1 - uf) + b * uf) * (1 - vf) + (c * (1 - uf) + d * uf) * vf


def blur(a, r):
    """A box blur of radius r pixels (a float array), through running sums."""
    for axis in (0, 1):
        c = np.cumsum(np.concatenate([np.zeros_like(np.take(a, [0], axis)), a], axis), axis)
        n = a.shape[axis]
        hi = np.clip(np.arange(n) + r + 1, 0, n)
        lo = np.clip(np.arange(n) - r, 0, n)
        size = (hi - lo).reshape([-1 if i == axis else 1 for i in range(2)])
        a = (np.take(c, hi, axis) - np.take(c, lo, axis)) / size
    return a


class Glass:
    """One window: x runs -w/2..w/2 and y 0..h, in studs. Panes are painted over each other, each with its own number;
    wherever two different panes touch, a line of lead is drawn."""

    def __init__(self, w, h, px_tall, seed):
        self.w, self.h = w, h
        self.rows = px_tall * SS
        self.cols = int(round(self.rows * w / h / 2)) * 2
        xs = (np.arange(self.cols) + 0.5) / self.cols * w - w / 2
        ys = h - (np.arange(self.rows) + 0.5) / self.rows * h
        self.x, self.y = np.meshgrid(xs, ys)
        self.ids = np.zeros((self.rows, self.cols), dtype=np.int32)
        self.colours = [np.array(LEAD, float)]
        self.rng = np.random.RandomState(seed)
        self.alpha = np.ones((self.rows, self.cols), bool)

    def tint(self, colour, jitter):
        return np.array(colour, float) * (1 + self.rng.uniform(-jitter, jitter))

    def paint(self, mask, colour, jitter=0.04):
        self.colours.append(self.tint(colour, jitter))
        self.ids[mask] = len(self.colours) - 1

    def cells(self, mask, cell, palette, alternate=False, jitter=0.1):
        """Paints mask as many panes, one for each different value of cell, from palette."""
        if not mask.any():
            return
        found, which = np.unique(cell[mask], return_inverse=True)
        base = len(self.colours)
        for i in range(len(found)):
            pick = palette[i % len(palette)] if alternate else palette[self.rng.randint(len(palette))]
            self.colours.append(self.tint(pick, jitter))
        self.ids[mask] = base + which

    # Shapes -------------------------------------------------------------------------------------------------------
    def arch(self, w, straight, inset=0.0, cx=0.0, y0=0.0):
        """A pointed arch w wide with straight sides, inset studs in from its edge."""
        x, y = self.x - cx, self.y - y0
        body = (np.abs(x) <= w / 2 - inset) & (y >= inset)
        r2 = (w - inset) ** 2
        top = ((x + w / 2) ** 2 + (y - straight) ** 2 <= r2) & ((x - w / 2) ** 2 + (y - straight) ** 2 <= r2)
        return body & ((y <= straight) | top)

    def disc(self, cx, cy, r):
        return (self.x - cx) ** 2 + (self.y - cy) ** 2 <= r * r

    def poly(self, pts):
        """Everything inside a closed outline."""
        pts = np.array(pts, float)
        px, py = pts[:, 0], pts[:, 1]
        qx, qy = np.roll(px, 1), np.roll(py, 1)
        box = (self.x >= px.min()) & (self.x <= px.max()) & (self.y >= py.min()) & (self.y <= py.max())
        out = np.zeros(self.x.shape, bool)
        x, y = self.x[box], self.y[box]
        inside = np.zeros(x.shape, bool)
        for a, b, c, d in zip(px, py, qx, qy):
            inside ^= ((b > y) != (d > y)) & (x < (c - a) * (y - b) / (d - b + 1e-9) + a)
        out[box] = inside
        return out

    def angle(self, cx, cy):
        """Clockwise from straight up, 0..2 pi, round a point."""
        return np.arctan2(self.x - cx, self.y - cy) % (2 * PI)

    # Pieces -------------------------------------------------------------------------------------------------------
    def quarries(self, mask, a, b, palette):
        """The diamond panes that fill a window behind its pictures."""
        u = np.floor(self.x / a + self.y / b + 5000)
        v = np.floor(self.x / a - self.y / b + 5000)
        self.cells(mask, u * 20000 + v, palette)

    def border(self, mask, step, palette):
        self.cells(mask, np.floor(self.y / step) + (self.x > 0) * 100000, palette, alternate=True, jitter=0.06)

    def medallion(self, cx, cy, r, rim, ground, count=12, rim_width=0.26):
        d = (self.x - cx) ** 2 + (self.y - cy) ** 2
        ring = (d <= r * r) & (d > (r * (1 - rim_width)) ** 2)
        self.cells(ring, np.floor(self.angle(cx, cy) / (2 * PI / count)), rim, alternate=True, jitter=0.05)
        self.paint(d <= (r * (1 - rim_width)) ** 2, ground)

    def flame(self, cx, cy, r, outer, inner):
        for k, colour in ((1.0, outer), (0.52, inner)):
            pts = []
            for i in range(48):
                t = i / 48 * 2 * PI
                pts.append((cx + r * k * 0.72 * math.sin(t) * abs(math.sin(t / 2)) ** 1.4, cy - r * (1 - k) * 0.6 + r * k * math.cos(t)))
            self.paint(self.poly(pts), colour)

    def heart(self, cx, cy, r, left, right):
        pts = []
        for i in range(60):
            t = i / 60 * 2 * PI
            pts.append((cx + r * math.sin(t) ** 3, cy + r / 16 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))))
        shape = self.poly(pts)
        self.paint(shape & (self.x <= cx), left)
        self.paint(shape & (self.x > cx), right)

    def star(self, cx, cy, r, points, light, dark, waist=0.42):
        """A star in one pane, with a smaller darker one set in it."""
        for k, colour in ((1.0, light), (0.46, dark)):
            pts = []
            for i in range(points):
                a0 = i * 2 * PI / points
                pts.append((cx + r * k * math.sin(a0), cy + r * k * math.cos(a0)))
                a1 = a0 + PI / points
                pts.append((cx + r * k * waist * math.sin(a1), cy + r * k * waist * math.cos(a1)))
            if k < 1 and r < 0.5:
                continue  # (too small to hold another)
            self.paint(self.poly(pts), colour, 0.02)

    def crescent(self, cx, cy, r, colour):
        self.paint(self.disc(cx, cy, r) & ~self.disc(cx + r * 0.45, cy + r * 0.12, r * 0.86), colour)

    def wisp(self, cx, cy, r, body, glow, eye):
        self.flame(cx, cy, r, body, glow)
        for s in (-1, 1):
            self.paint(self.disc(cx + s * r * 0.24, cy - r * 0.28, r * 0.13), eye, 0)

    def skull(self, cx, cy, r, bone, shade, hole):
        jaw = [(cx - r * 0.5, cy - r * 0.45), (cx + r * 0.5, cy - r * 0.45), (cx + r * 0.38, cy - r * 1.0), (cx - r * 0.38, cy - r * 1.0)]
        self.paint(self.poly(jaw), shade)
        for i in range(-1, 2):  # the teeth
            x = cx + i * r * 0.24
            self.paint(self.poly([(x - r * 0.1, cy - r * 0.68), (x + r * 0.1, cy - r * 0.68), (x + r * 0.1, cy - r * 0.98), (x - r * 0.1, cy - r * 0.98)]), bone)
        self.paint(self.disc(cx, cy, r * 0.8), bone)
        for s in (-1, 1):
            self.paint(self.disc(cx + s * r * 0.33, cy - r * 0.04, r * 0.23), hole, 0)
        self.paint(self.poly([(cx, cy - r * 0.2), (cx - r * 0.12, cy - r * 0.46), (cx + r * 0.12, cy - r * 0.46)]), hole, 0)

    def sun(self, cx, cy, r, ray, ray2, face):
        self.star(cx, cy, r, 12, ray, ray2, waist=0.62)
        self.paint(self.disc(cx, cy, r * 0.5), face)

    def candle(self, cx, cy, r, wax, shade, flame, heart):
        self.paint(self.poly([(cx - r * 0.24, cy - r), (cx, cy - r), (cx, cy + r * 0.25), (cx - r * 0.24, cy + r * 0.25)]), wax)
        self.paint(self.poly([(cx, cy - r), (cx + r * 0.24, cy - r), (cx + r * 0.24, cy + r * 0.25), (cx, cy + r * 0.25)]), shade)
        self.flame(cx, cy + r * 0.62, r * 0.36, flame, heart)

    def tower(self, cx, y0, r, stone, dark, soul, core):
        """The Spire itself, its soul flame on top."""
        half = [(1.0, 0), (1.0, 1.1), (0.72, 1.1), (0.72, 2.1), (0.5, 2.1), (0.5, 2.8), (0.28, 2.8), (0, 4.1)]
        left = [(cx - a * r, y0 + b * r) for a, b in half]
        right = [(cx + a * r, y0 + b * r) for a, b in reversed(half)]
        self.paint(self.poly(left + right[1:]) & (self.x <= cx), stone)
        self.paint(self.poly(left + right[1:]) & (self.x > cx), dark)
        for a, b, w, h in ((0, 0, 0.3, 0.72), (0, 1.35, 0.22, 0.5)):
            x, y = cx + a * r, y0 + b * r
            self.paint(self.poly([(x - w * r / 2, y), (x + w * r / 2, y), (x + w * r / 2, y + h * r), (x, y + (h + 0.14) * r), (x - w * r / 2, y + h * r)]), core, 0.02)
        self.flame(cx, y0 + 4.75 * r, r * 0.6, soul, core)

    def gear(self, cx, cy, r, teeth, body, hub, hole):
        pts = []
        for i in range(teeth):
            step = 2 * PI / teeth
            for a, rad in ((-0.3, 0.74), (-0.17, 1.0), (0.17, 1.0), (0.3, 0.74)):
                t = (i + a) * step
                pts.append((cx + r * rad * math.sin(t), cy + r * rad * math.cos(t)))
        self.paint(self.poly(pts), body)
        self.paint(self.disc(cx, cy, r * 0.46), hub)
        self.paint(self.disc(cx, cy, r * 0.2), hole, 0)

    def clock(self, cx, cy, r, face, hand, tick):
        self.paint(self.disc(cx, cy, r), face)
        for i in range(4):
            t = i * PI / 2
            self.paint(self.disc(cx + r * 0.78 * math.sin(t), cy + r * 0.78 * math.cos(t), r * 0.09), tick, 0)
        for angle, length, width in ((math.radians(315), 0.56, 0.11), (math.radians(60), 0.76, 0.08)):
            ux, uy = math.sin(angle), math.cos(angle)
            nx, ny = uy * r * width, -ux * r * width
            tip = (cx + ux * r * length, cy + uy * r * length)
            self.paint(self.poly([(cx + nx, cy + ny), (tip[0] + nx * 0.4, tip[1] + ny * 0.4), (tip[0] - nx * 0.4, tip[1] - ny * 0.4), (cx - nx, cy - ny)]), hand, 0)
        self.paint(self.disc(cx, cy, r * 0.13), hand, 0)

    def shield(self, cx, cy, r, left, right, badge, badge2):
        half = []
        for i in range(17):  # from the top corner, down the curved side to the point
            t = i / 16
            half.append((cx + r * 0.8 * math.cos(t * PI / 2) ** 0.7, cy + r * 0.85 - r * 1.85 * t))
        outline = [(cx, cy + r * 0.85)] + half + [(cx, cy - r)]
        self.paint(self.poly([(2 * cx - x, y) for x, y in outline]), left)
        self.paint(self.poly(outline), right)
        self.star(cx, cy + r * 0.05, r * 0.5, 5, badge, badge2, waist=0.42)

    def swords(self, cx, cy, r, blade, shade, guard, grip):
        """Two blades crossed."""
        for sign in (-1, 1):
            a = sign * math.radians(40)
            ux, uy = math.sin(a), math.cos(a)  # along the blade, toward its tip
            nx, ny = uy, -ux
            def at(along, across):
                return (cx + r * (ux * along + nx * across), cy + r * (uy * along + ny * across))
            self.paint(self.poly([at(-0.62, -0.17), at(0.7, -0.17), at(1.0, 0), at(-0.62, 0)]), blade)
            self.paint(self.poly([at(-0.62, 0), at(1.0, 0), at(0.7, 0.17), at(-0.62, 0.17)]), shade)
            self.paint(self.poly([at(-0.72, -0.34), at(-0.6, -0.34), at(-0.6, 0.34), at(-0.72, 0.34)]), guard)
            self.paint(self.poly([at(-1.0, -0.08), at(-0.72, -0.08), at(-0.72, 0.08), at(-1.0, 0.08)]), grip)

    # Finishing ----------------------------------------------------------------------------------------------------
    def finish(self, name, lead, outline, centre_y=0.55):
        """Draws the lead, shades the glass as if lit from behind, cuts the outline and saves it."""
        ids = self.ids
        edges = np.zeros(ids.shape, bool)
        edges[:-1, :] |= ids[:-1, :] != ids[1:, :]
        edges[:, :-1] |= ids[:, :-1] != ids[:, 1:]
        r = max(1, int(round(lead * self.rows / self.h / 2)))
        fat = edges.astype(float)
        fat = blur(fat, r) > 0
        rgb = np.array(self.colours)[ids]
        # Streaks and clouds in the glass, darker next to the lead, brightest in the middle of the window.
        streak = 0.84 + 0.32 * noise(self.rng, ids.shape, 90)
        cloud = 0.88 + 0.24 * noise(self.rng, ids.shape, 7)
        near = blur(fat.astype(float), r * 2)
        glow = 0.74 + 0.36 * np.exp(-((self.x / (self.w * 0.62)) ** 2 + ((self.y - self.h * centre_y) / (self.h * 0.55)) ** 2))
        shade = streak * cloud * glow * (1 - 0.3 * near)
        rgb = rgb * shade[..., None]
        rgb[fat] = LEAD
        rgb = np.clip(rgb, 0, 255) / 255
        # Average down, and cut the window's outline.
        a = outline.astype(float)
        rgb = rgb.reshape(self.rows // SS, SS, self.cols // SS, SS, 3).mean(axis=(1, 3))
        a = a.reshape(self.rows // SS, SS, self.cols // SS, SS).mean(axis=(1, 3))
        save(os.path.join(OUT, name + ".png"), rgb, a)
        return rgb, a


def save(path, rgb, a):
    rows, cols = a.shape
    image = bpy.data.images.new("glass", cols, rows, alpha=True)
    px = np.dstack([rgb, a])[::-1].ravel()
    image.pixels.foreach_set(px.astype(np.float32))
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)
    print("WROTE", os.path.basename(path), cols, rows)


GOLD = [(240, 180, 60), (150, 92, 30)]
PALE = (252, 232, 170)
INK = (24, 18, 30)


def lancet(name, seed, bg, rim, ground, pictures, border=GOLD, w=3.0, straight=13.6, tall=1024, lead=0.065):
    h = straight + w * math.sqrt(3) / 2
    g = Glass(w, h, tall, seed)
    whole = g.arch(w, straight)
    g.quarries(whole, 0.48, 0.74, bg)
    g.border(whole & ~g.arch(w, straight, 0.28), 0.62, border)
    for cy, r, draw in pictures:
        g.medallion(0, cy, r, rim, ground)
        draw(g, 0, cy, r * 0.78)
    return g.finish(name, lead, whole)


made = {}
RUBY = [(150, 22, 42), (182, 30, 50), (120, 16, 36), (168, 40, 40)]
SAPPHIRE = [(24, 44, 150), (32, 66, 186), (18, 34, 120), (40, 84, 170)]
AMBER = [(186, 104, 22), (206, 128, 30), (156, 84, 18), (196, 96, 30)]
TEAL_RIM = [(90, 220, 190), (24, 110, 110)]

# The nave's lancets: red hearts and flames, blue souls and stars, amber suns and candles.
made["lancet_ruby"] = lancet("lancet_ruby", 11, RUBY, GOLD, (70, 12, 34), [
    (2.3, 1.05, lambda g, x, y, r: g.flame(x, y, r, (250, 120, 40), (255, 220, 110))),
    (6.1, 1.2, lambda g, x, y, r: g.heart(x, y, r, (240, 60, 80), (196, 34, 62))),
    (10.0, 1.05, lambda g, x, y, r: g.flame(x, y, r, (250, 120, 40), (255, 220, 110))),
    (13.6, 0.8, lambda g, x, y, r: g.star(x, y, r, 8, PALE, (230, 160, 60))),
])
made["lancet_sapphire"] = lancet("lancet_sapphire", 12, SAPPHIRE, TEAL_RIM, (12, 20, 70), [
    (2.3, 1.05, lambda g, x, y, r: g.star(x, y, r, 8, (230, 240, 255), (130, 180, 255))),
    (6.1, 1.2, lambda g, x, y, r: g.wisp(x, y, r, (150, 225, 255), (225, 250, 255), INK)),
    (10.0, 1.05, lambda g, x, y, r: g.star(x, y, r, 8, (230, 240, 255), (130, 180, 255))),
    (13.6, 0.8, lambda g, x, y, r: g.crescent(x, y, r, (225, 240, 255))),
], border=[(120, 190, 240), (30, 60, 130)])
made["lancet_amber"] = lancet("lancet_amber", 13, AMBER, [(255, 225, 150), (140, 70, 20)], (96, 44, 14), [
    (2.3, 1.05, lambda g, x, y, r: g.candle(x, y, r, (250, 235, 200), (205, 180, 140), (255, 140, 40), (255, 235, 140))),
    (6.1, 1.2, lambda g, x, y, r: g.sun(x, y, r, (255, 210, 90), (230, 140, 40), (255, 240, 180))),
    (10.0, 1.05, lambda g, x, y, r: g.candle(x, y, r, (250, 235, 200), (205, 180, 140), (255, 140, 40), (255, 235, 140))),
    (13.6, 0.8, lambda g, x, y, r: g.star(x, y, r, 8, PALE, (230, 150, 50))),
], border=[(255, 225, 150), (120, 60, 20)])


# The observatory's windows: a night sky with stars scattered in it and a moon.
def starry():
    w, straight = 2.6, 9.0
    h = straight + w * math.sqrt(3) / 2
    g = Glass(w, h, 1024, 21)
    whole = g.arch(w, straight)
    g.quarries(whole, 0.44, 0.68, [(16, 26, 92), (22, 36, 116), (12, 20, 74), (28, 34, 130)])
    g.border(whole & ~g.arch(w, straight, 0.24), 0.56, [(190, 215, 255), (40, 60, 140)])
    for x, y, r in ((-0.5, 1.2, 0.26), (0.45, 2.3, 0.2), (-0.35, 3.6, 0.3), (0.5, 7.3, 0.26), (-0.5, 8.4, 0.2), (0.0, 9.6, 0.3)):
        g.star(x, y, r, 4, (240, 246, 255), (160, 195, 250), waist=0.3)
    g.medallion(0, 5.6, 1.0, [(190, 215, 255), (60, 90, 170)], (10, 14, 56))
    g.crescent(0, 5.6, 0.72, (245, 240, 205))
    return g.finish("star_drum", 0.065, whole)


made["star_drum"] = starry()


def portal(name, seed, bg, rim, ground, border, picture, small):
    w, straight = 9.0, 9.0
    h = straight + w * math.sqrt(3) / 2
    g = Glass(w, h, 1024, seed)
    whole = g.arch(w, straight)
    g.quarries(whole, 0.95, 1.4, bg)
    g.border(whole & ~g.arch(w, straight, 0.5), 1.05, border)
    # (The lower part stays plain dark diamonds: the portal's name stands in front of it.)
    g.medallion(0, 11.6, 2.7, rim, ground, count=16)
    picture(g, 0, 11.6, 2.1)
    for s in (-1, 1):
        g.medallion(s * 2.25, 7.3, 1.12, rim, ground, count=10)
        small(g, s * 2.25, 7.3, 0.86)
    g.finish(name, 0.1, whole, centre_y=0.72)


# Behind the purple words, warm bronze; behind the gold words, deep violet.
BRONZE = [(112, 62, 20), (136, 78, 24), (92, 50, 18), (124, 70, 30)]
VIOLET = [(50, 26, 128), (66, 34, 152), (40, 22, 104), (58, 40, 140)]
portal("portal_normal", 31, BRONZE, [(245, 190, 80), (120, 66, 22)], (44, 24, 14), [(214, 150, 54), (84, 44, 16)],
       lambda g, x, y, r: g.skull(x, y + r * 0.3, r * 0.92, (240, 228, 196), (190, 172, 138), INK),
       lambda g, x, y, r: g.flame(x, y, r, (250, 130, 40), (255, 225, 120)))
portal("portal_daily", 32, VIOLET, [(190, 160, 255), (60, 36, 130)], (20, 12, 62), [(150, 120, 240), (36, 22, 92)],
       lambda g, x, y, r: g.sun(x, y, r, (235, 225, 255), (150, 120, 240), (255, 250, 225)),
       lambda g, x, y, r: g.star(x, y, r, 8, (235, 225, 255), (150, 120, 240)))


def great_door():
    w, straight = 13.0, 10.0
    h = straight + w * math.sqrt(3) / 2
    g = Glass(w, h, 1024, 41)
    whole = g.arch(w, straight)
    g.quarries(whole, 1.25, 1.8, [(12, 96, 92), (16, 122, 110), (10, 78, 84), (20, 108, 124)])
    g.border(whole & ~g.arch(w, straight, 0.7), 1.4, [(120, 255, 200), (10, 80, 80)])
    g.medallion(0, 11.5, 5.0, [(130, 255, 205), (14, 90, 90)], (6, 34, 46), count=20)
    g.tower(0, 7.7, 1.4, (205, 245, 230), (130, 190, 180), (120, 255, 180), (235, 255, 215))
    for s in (-1, 1):
        g.medallion(s * 3.55, 3.7, 1.75, [(130, 255, 205), (14, 90, 90)], (6, 34, 46), count=12)
        g.wisp(s * 3.55, 3.7, 1.35, (120, 255, 190), (225, 255, 235), INK)
    g.paint(g.poly([(-0.09, 0), (0.09, 0), (0.09, 6.3), (-0.09, 6.3)]), LEAD, 0)  # the crack between the two doors
    g.finish("great_door", 0.14, whole, centre_y=0.55)


great_door()


def rose():
    r = 4.25
    g = Glass(r * 2, r * 2, 1024, 51)
    g.y = g.y - r  # (centre it)
    d = g.x ** 2 + g.y ** 2
    a = g.angle(0, 0)
    whole = d <= r * r
    g.paint(whole, (14, 10, 40))
    # Eight great petals between the stone spokes (they lie every 45 degrees), red and blue in turn.
    step = PI / 4
    for k in range(8):
        mid = (k + 0.5) * step
        pts = []
        for i in range(26):  # a pointed petal: narrow at the hub, full near the rim
            t = i / 25
            spread = math.sin(t * PI) ** 0.75 * 0.36
            rad = 1.2 + t * 2.6
            pts.append((rad * math.sin(mid + spread), rad * math.cos(mid + spread)))
        for i in range(25, -1, -1):
            t = i / 25
            spread = math.sin(t * PI) ** 0.75 * 0.36
            rad = 1.2 + t * 2.6
            pts.append((rad * math.sin(mid - spread), rad * math.cos(mid - spread)))
        colour = (214, 36, 70) if k % 2 == 0 else (42, 90, 225)
        centre = (250, 110, 120) if k % 2 == 0 else (120, 180, 255)
        g.paint(g.poly(pts), colour)
        # A small diamond in each petal.
        rad = 2.55
        size = 0.42
        cx, cy = rad * math.sin(mid), rad * math.cos(mid)
        ux, uy = math.sin(mid), math.cos(mid)
        g.paint(g.poly([(cx + ux * size * 1.5, cy + uy * size * 1.5), (cx + uy * size, cy - ux * size),
                        (cx - ux * size * 1.5, cy - uy * size * 1.5), (cx - uy * size, cy + ux * size)]), centre)
    # A ring of gold round the rim, in small panes, and a soul star at the hub.
    g.cells((d <= r * r) & (d > (r * 0.92) ** 2), np.floor(a / (PI / 16)), [(240, 180, 60), (130, 76, 24)], alternate=True, jitter=0.05)
    g.cells((d <= 1.25 ** 2) & (d > 0.95 ** 2), np.floor(a / (PI / 8)), [(240, 190, 80), (130, 76, 24)], alternate=True, jitter=0.05)
    g.paint(d <= 0.95 ** 2, (8, 40, 44))
    g.star(0, 0, 0.9, 8, (160, 255, 215), (60, 200, 170))
    g.finish("rose", 0.075, whole, centre_y=0.5)


rose()

# The lobby's two halls (Builders/Halls.lua hangs these). Hall of Souls: skulls in violet, souls in sea green. Its
# Clockwork Wing's taller windows: gears in brass, clocks in blue. Hall of Arms: shields in crimson, blades in steel.
HALL = dict(w=3.2, straight=4.0, tall=720, lead=0.05)
WING = dict(w=3.2, straight=7.0, tall=1024, lead=0.05)
LILAC = [(205, 180, 255), (70, 42, 140)]
SEA_RIM = [(150, 255, 220), (16, 90, 92)]
BRASS_RIM = [(245, 200, 110), (110, 72, 26)]
STEEL_RIM = [(205, 220, 240), (60, 74, 100)]
BONE = (240, 228, 196)
BONE2 = (190, 172, 138)

lancet("souls_violet", 61, VIOLET, LILAC, (20, 12, 62), [
    (2.6, 1.3, lambda g, x, y, r: g.skull(x, y + r * 0.28, r * 0.92, BONE, BONE2, INK)),
    (5.1, 0.62, lambda g, x, y, r: g.star(x, y, r, 8, (235, 225, 255), (150, 120, 240))),
], border=LILAC, **HALL)
lancet("souls_sea", 62, [(12, 96, 92), (16, 122, 110), (10, 78, 84), (20, 108, 124)], SEA_RIM, (6, 34, 46), [
    (2.6, 1.3, lambda g, x, y, r: g.wisp(x, y, r, (130, 255, 200), (230, 255, 240), INK)),
    (5.1, 0.62, lambda g, x, y, r: g.crescent(x, y, r, (230, 255, 240))),
], border=SEA_RIM, **HALL)
lancet("wing_brass", 63, [(136, 88, 26), (158, 106, 32), (112, 72, 22), (146, 96, 40)], BRASS_RIM, (44, 26, 12), [
    (2.7, 1.35, lambda g, x, y, r: g.gear(x, y, r, 10, (214, 218, 228), (245, 200, 110), INK)),
    (6.1, 1.25, lambda g, x, y, r: g.clock(x, y, r, (248, 238, 210), (32, 28, 40), (120, 80, 36))),
    (8.45, 0.5, lambda g, x, y, r: g.star(x, y, r, 8, PALE, (230, 150, 50))),
], border=BRASS_RIM, **WING)
lancet("wing_blue", 64, [(22, 48, 120), (30, 66, 150), (18, 38, 98), (36, 74, 138)], BRASS_RIM, (10, 18, 56), [
    (2.7, 1.35, lambda g, x, y, r: g.clock(x, y, r, (248, 238, 210), (32, 28, 40), (40, 60, 130))),
    (6.1, 1.25, lambda g, x, y, r: g.gear(x, y, r, 10, (245, 200, 110), (214, 218, 228), INK)),
    (8.45, 0.5, lambda g, x, y, r: g.star(x, y, r, 8, (230, 240, 255), (130, 180, 255))),
], border=BRASS_RIM, **WING)
lancet("arms_crimson", 65, RUBY, GOLD, (60, 10, 26), [
    (2.6, 1.3, lambda g, x, y, r: g.shield(x, y, r, (214, 218, 228), (160, 170, 190), (240, 180, 60), (150, 92, 30))),
    (5.1, 0.62, lambda g, x, y, r: g.star(x, y, r, 8, PALE, (230, 160, 60))),
], border=GOLD, **HALL)
lancet("arms_steel", 66, [(58, 72, 98), (74, 90, 118), (46, 58, 82), (66, 76, 110)], STEEL_RIM, (18, 22, 40), [
    (2.6, 1.3, lambda g, x, y, r: g.swords(x, y, r * 1.05, (235, 240, 250), (170, 182, 205), (240, 180, 60), (110, 60, 30))),
    (5.1, 0.62, lambda g, x, y, r: g.star(x, y, r, 8, PALE, (230, 160, 60))),
], border=STEEL_RIM, **HALL)


def hall_rose(name, seed, ground, first, second, ring, hub):
    """The little rose over a hall's door: twelve petals between its twelve stone spokes."""
    r = 2.4
    g = Glass(r * 2, r * 2, 640, seed)
    g.y = g.y - r
    d = g.x ** 2 + g.y ** 2
    whole = d <= r * r
    g.paint(whole, ground)
    step = PI / 6
    for k in range(12):
        mid = (k + 0.5) * step
        one, other = [], []
        for i in range(21):
            t = i / 20
            spread = math.sin(t * PI) ** 0.75 * 0.205
            rad = r * (0.34 + t * 0.56)
            one.append((rad * math.sin(mid + spread), rad * math.cos(mid + spread)))
            other.append((rad * math.sin(mid - spread), rad * math.cos(mid - spread)))
        g.paint(g.poly(one + other[::-1]), first if k % 2 == 0 else second)
    g.cells(whole & (d > (r * 0.92) ** 2), np.floor(g.angle(0, 0) / (PI / 12)), ring, alternate=True, jitter=0.05)
    g.paint(d <= (r * 0.3) ** 2, ground)
    hub(g, r * 0.26)
    g.finish(name, 0.05, whole, centre_y=0.5)


hall_rose("rose_souls", 67, (14, 10, 44), (130, 70, 235), (40, 200, 175), [(205, 180, 255), (70, 42, 140)],
          lambda g, r: g.wisp(0, 0, r, (130, 255, 200), (230, 255, 240), INK))
hall_rose("rose_arms", 68, (30, 10, 22), (205, 34, 56), (225, 160, 50), [(240, 180, 60), (120, 66, 22)],
          lambda g, r: g.star(0, 0, r, 8, (235, 240, 250), (160, 170, 190)))

# All of them side by side.
names = [n for n in sys.argv[sys.argv.index("--") + 2:]] or ["lancet_ruby", "lancet_sapphire", "lancet_amber", "star_drum", "portal_normal", "portal_daily", "great_door", "rose"]
loaded = []
for n in names:
    im = bpy.data.images.load(os.path.join(OUT, n + ".png"))
    w, h = im.size
    px = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    loaded.append(px[::2, ::2])
tall = max(p.shape[0] for p in loaded)
sheet = np.zeros((tall + 16, sum(p.shape[1] for p in loaded) + 16 * (len(loaded) + 1), 3))
x = 16
for p in loaded:
    y = (tall + 16 - p.shape[0]) // 2
    sheet[y:y + p.shape[0], x:x + p.shape[1]] = p[::-1, :, :3] * p[::-1, :, 3:]
    x += p.shape[1] + 16
save(os.path.join(OUT, "preview.png"), sheet, np.ones(sheet.shape[:2]))
