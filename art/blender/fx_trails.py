# Textures for the shot styles (Shared.TRAILS), drawn with Blender's shader nodes: for each style a ribbon that
# tiles along a trail (1024x256) and a 64-frame burst for its hits and kills (an 8x8 flipbook, 1024x1024, in
# Roblox's order: left to right, top to bottom). Both are white on transparent with the brightness in grey, so the
# game tints them with the style's colours. Drawn bold: from the game's camera a ribbon is only some 30 pixels
# across, so nothing in one is thinner than about a tenth of its height. Then preview.png: each style's ribbon and four of its frames, tinted.
#   blender -b --factory-startup -P fx_trails.py -- <out folder> [style ...]
import math
import os
import random
import sys

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["."]
OUT = os.path.abspath(args[0])
ONLY = args[1:]
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = False
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception as e:
    print("GPU not used:", e)
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.render.dither_intensity = 0
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("Cam", cam_data)
cam.location = (0, 0, 10)
scene.collection.objects.link(cam)
scene.camera = cam


# A small language for node graphs: numbers or sockets in, a socket out ----------------------------------------
class G:
    def __init__(self, mat):
        mat.use_nodes = True
        self.nt = mat.node_tree
        self.nt.nodes.clear()

    def node(self, kind, **props):
        n = self.nt.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def put(self, sock, v):
        if isinstance(v, (int, float)):
            sock.default_value = v
        else:
            self.nt.links.new(v, sock)

    def math(self, op, a, b=0.0, clamp=False):
        n = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.put(n.inputs[0], a)
        self.put(n.inputs[1], b)
        return n.outputs[0]

    def add(self, a, b): return self.math("ADD", a, b)
    def sub(self, a, b): return self.math("SUBTRACT", a, b)
    def mul(self, a, b): return self.math("MULTIPLY", a, b)
    def mx(self, *xs):
        out = xs[0]
        for x in xs[1:]:
            out = self.math("MAXIMUM", out, x)
        return out
    def pw(self, a, b): return self.math("POWER", a, b)
    def ab(self, a): return self.math("ABSOLUTE", a)
    def sin(self, a): return self.math("SINE", a)
    def cos(self, a): return self.math("COSINE", a)
    def atan2(self, y, x): return self.math("ARCTAN2", y, x)
    def clamp(self, a): return self.math("ADD", a, 0.0, clamp=True)

    # Smoothly from c (at a) to d (at b), held past both ends.
    def ramp(self, v, a, b, c, d):
        n = self.node("ShaderNodeMapRange", data_type="FLOAT", interpolation_type="SMOOTHSTEP", clamp=True)
        for i, x in enumerate((v, a, b, c, d)):
            self.put(n.inputs[i], x)
        return n.outputs[0]

    def vec(self, x, y, z=0.0):
        n = self.node("ShaderNodeCombineXYZ")
        for i, a in enumerate((x, y, z)):
            self.put(n.inputs[i], a)
        return n.outputs[0]

    def noise(self, v, scale=2.0, detail=4.0, rough=0.55, w=0.0, distort=0.0):
        n = self.node("ShaderNodeTexNoise", noise_dimensions="4D")
        self.put(n.inputs["Vector"], v)
        for k, x in (("W", w), ("Scale", scale), ("Detail", detail), ("Roughness", rough), ("Distortion", distort)):
            self.put(n.inputs[k], x)
        return n.outputs["Fac"]

    # Voronoi cells: (distance, a random 0-1 for the cell). feature F1 (to the nearest point) or DISTANCE_TO_EDGE.
    def cells(self, v, scale=4.0, feature="F1", w=0.0, rand=1.0):
        n = self.node("ShaderNodeTexVoronoi", voronoi_dimensions="4D", feature=feature)
        self.put(n.inputs["Vector"], v)
        for k, x in (("W", w), ("Scale", scale), ("Randomness", rand)):
            self.put(n.inputs[k], x)
        tint = n.outputs["Color"] if "Color" in n.outputs else None
        r = None
        if tint is not None:
            s = self.node("ShaderNodeSeparateColor")
            self.nt.links.new(tint, s.inputs[0])
            r = s.outputs[0]
        return n.outputs["Distance"], r

    def uv(self):
        tc = self.node("ShaderNodeTexCoord")
        s = self.node("ShaderNodeSeparateXYZ")
        self.nt.links.new(tc.outputs["UV"], s.inputs[0])
        return s.outputs[0], s.outputs[1]

    def attr(self, name):
        return self.node("ShaderNodeAttribute", attribute_type="OBJECT", attribute_name=name).outputs["Fac"]

    # The finished look: white light, brightness in grey, alpha = mask.
    def out(self, mask, bright=1.0):
        em = self.node("ShaderNodeEmission")
        self.put(em.inputs["Color"], self.vec(bright, bright, bright))
        em.inputs["Strength"].default_value = 1.0
        tr = self.node("ShaderNodeBsdfTransparent")
        mix = self.node("ShaderNodeMixShader")
        self.put(mix.inputs[0], self.clamp(mask))
        self.nt.links.new(tr.outputs[0], mix.inputs[1])
        self.nt.links.new(em.outputs[0], mix.inputs[2])
        o = self.node("ShaderNodeOutputMaterial")
        self.nt.links.new(mix.outputs[0], o.inputs["Surface"])


# Helpers both kinds share -----------------------------------------------------------------------------------
# Ribbon space: u runs along the trail (0-1, tiling), v across it (0.5 the middle). A point on a circle stands in
# for u, so noise and cells wrap round seamlessly; k stretches v against it.
def ring(g, u, R, z=0.0):
    a = g.mul(u, 2 * math.pi)
    return g.mul(g.cos(a), R), g.mul(g.sin(a), R), z


def tiled(g, u, v, R=1.5, k=1.0):
    x, y, _ = ring(g, u, R)
    return g.vec(x, y, g.mul(g.sub(v, 0.5), k))


def across(g, v):
    return g.ab(g.sub(v, 0.5))


# Burst space: p from -1 to 1 across the frame, r its distance out, ang its angle; t the frame's time (0-1).
def burst_space(g):
    u, v = g.uv()
    px, py = g.mul(g.sub(u, 0.5), 2), g.mul(g.sub(v, 0.5), 2)
    r = g.pw(g.add(g.mul(px, px), g.mul(py, py)), 0.5)
    ang = g.atan2(py, px)
    t = g.attr("t")
    om = g.sub(1.0, t)
    grow = g.sub(1.0, g.pw(om, 3.0))
    return px, py, r, ang, t, om, grow


def spoke(g, ang, k, R=1.0, r=None):
    return g.vec(g.mul(g.cos(ang), k), g.mul(g.sin(ang), k), 0.0 if r is None else r)


# Sprites: crisp little shapes laid over the shader (stars, embers, droplets), scattered from Python. Each style
# can say where in sprites_ribbon(add, rng) (x -2 to 2 along, y -0.5 to 0.5 across) and sprites_burst(add, rng, t)
# (x, y -0.5 to 0.5 in the frame). add(kind, x, y, size, bright=1, rot=0, stretch=1): kind "star" (four points)
# or "dot" (soft round; stretch it into a droplet or a streak).
SPRITES = {}


def sprite_mat(kind):
    if kind not in SPRITES:
        m = bpy.data.materials.new("sprite_" + kind)
        g = G(m)
        u, v = g.uv()
        px, py = g.mul(g.sub(u, 0.5), 2), g.mul(g.sub(v, 0.5), 2)
        r = g.pw(g.add(g.mul(px, px), g.mul(py, py)), 0.5)
        if kind == "star":
            ax, ay = g.ab(px), g.ab(py)
            shape = g.mx(g.ramp(r, 0, 0.36, 1, 0), g.mul(g.ramp(ay, 0, 0.13, 1, 0), g.ramp(ax, 0, 1, 1, 0)), g.mul(g.ramp(ax, 0, 0.13, 1, 0), g.ramp(ay, 0, 1, 1, 0)))
        else:
            shape = g.ramp(r, 0.15, 1, 1, 0)
        b = g.attr("b")
        g.out(g.mul(shape, b), g.math("MINIMUM", g.add(b, 0.3), 1.0))
        SPRITES[kind] = m
    return SPRITES[kind]


def grow_of(t):
    return 1 - (1 - t) ** 3


def outward(rng, n, t, reach, speed=(0.5, 1.0), start=0.05):
    # n things flying out from the middle: (x, y, angle) at time t, in burst units (-1 to 1).
    for _ in range(n):
        a = rng.uniform(0, 2 * math.pi)
        d = start + reach * grow_of(t) * rng.uniform(*speed)
        yield math.cos(a) * d, math.sin(a) * d, a


# The styles --------------------------------------------------------------------------------------------------
# Each has ribbon(g) and burst(g), and the colours its preview is tinted with (core, glow, tail).
STYLES = {}


def style(name, core, glow, tail):
    def wrap(cls):
        STYLES[name] = (cls, core, glow, tail)
        return cls
    return wrap


@style("ghostfire", (225, 255, 230), (60, 255, 120), (20, 150, 70))
class Ghostfire:
    # Soul-flame: a wavering core licked by streaming tongues of fire.
    @staticmethod
    def ribbon(g):
        u, v = g.uv()
        x, y, _ = ring(g, u, 1.2)
        wob = g.noise(g.vec(x, y, 0), 1.6, 3, 0.5, 0.3)
        y0 = g.add(0.5, g.mul(g.sub(wob, 0.5), 0.35))
        dy = g.ab(g.sub(v, y0))
        width = g.add(0.11, g.mul(g.noise(g.vec(x, y, 0), 2.2, 2, 0.5, 1.7), 0.18))
        core = g.ramp(dy, 0, width, 1, 0)
        lick = g.noise(tiled(g, u, v, 0.55, 5), 2.0, 4, 0.5, 4.2, 0.3)
        licks = g.mul(g.ramp(lick, 0.46, 0.66, 0, 1), g.ramp(dy, 0.02, 0.42, 1, 0))
        g.out(g.mx(core, licks), g.ramp(dy, 0, 0.3, 1, 0.55))

    @staticmethod
    def burst(g):
        px, py, r, ang, t, om, grow = burst_space(g)
        n = g.noise(g.vec(px, py, 0), 2.5, 6, 0.6, g.mul(t, 2.5))
        rd = g.add(r, g.mul(g.sub(n, 0.5), g.mul(g.add(t, 0.4), 0.55)))
        R = g.add(0.25, g.mul(grow, 0.7))
        body = g.ramp(rd, g.mul(R, 0.25), R, 1, 0)
        hole = g.ramp(rd, 0, g.mul(R, g.add(0.05, g.mul(t, 0.75))), 0, 1)
        tongues = g.noise(spoke(g, ang, 2.0, r=g.sub(g.mul(r, 4), g.mul(t, 6))), 1.5, 4, 0.55, 0.0)
        lick = g.ramp(tongues, 0.35, 0.7, 0.25, 1)
        fade = g.pw(om, 1.4)
        g.out(g.mul(g.mul(g.mul(g.mul(body, hole), lick), fade), 1.5), g.ramp(rd, 0, R, 1, 0.55))

    @staticmethod
    def sprites_ribbon(add, rng):
        for _ in range(12):  # embers drifting off the flame
            add("dot", rng.uniform(-2, 2), rng.gauss(0, 0.2), rng.uniform(0.08, 0.13), rng.uniform(0.6, 1))

    @staticmethod
    def sprites_burst(add, rng, t):
        for x, y, a in outward(rng, 12, t, 0.85, (0.6, 1.1)):  # embers thrown out
            add("dot", x / 2, y / 2, 0.03 * (1 - t) + 0.012, (1 - t) ** 0.7, a, 1.8)


@style("bloodmoon", (255, 215, 205), (210, 25, 45), (80, 0, 15))
class BloodMoon:
    # Thick blood: a heavy core strung with beads, drips running off its lower edge.
    @staticmethod
    def ribbon(g):
        u, v = g.uv()
        x, y, _ = ring(g, u, 1.0)
        n = g.noise(g.vec(x, y, 0), 2.0, 3, 0.5, 2.0)
        core = g.ramp(across(g, v), 0, g.add(0.12, g.mul(n, 0.08)), 1, 0)
        bx, by, _ = ring(g, u, 1.8)
        d, _ = g.cells(g.vec(bx, by, g.mul(g.sub(v, 0.5), 1.2)), 2.0, w=0.7)
        beads = g.mul(g.ramp(d, 0.07, 0.2, 1, 0), g.ramp(across(g, v), 0, 0.3, 1, 0))
        dx, dyy, _ = ring(g, u, 1.4)
        drip = g.noise(g.vec(dx, dyy, g.mul(v, 0.5)), 4.0, 2, 0.4, 5.0)
        drips = g.mul(g.mul(g.ramp(drip, 0.56, 0.66, 0, 1), g.ramp(v, 0.1, 0.5, 0, 1)), g.ramp(v, 0.5, 0.62, 1, 0))
        g.out(g.mx(core, beads, g.mul(drips, 0.8)), g.ramp(v, 0.4, 0.5, 1, 0.7))

    @staticmethod
    def sprites_ribbon(add, rng):
        for _ in range(9):  # beads of blood along the core
            add("dot", rng.uniform(-2, 2), rng.gauss(0, 0.03), rng.uniform(0.2, 0.32), 0.95)
        for _ in range(7):  # drops falling from it
            add("dot", rng.uniform(-2, 2), -rng.uniform(0.2, 0.36), rng.uniform(0.09, 0.12), 0.9, math.pi / 2, 1.8)

    @staticmethod
    def burst(g):
        px, py, r, ang, t, om, grow = burst_space(g)
        R = g.add(0.2, g.mul(grow, 0.75))
        n = g.noise(g.vec(px, py, 0), 2.0, 4, 0.55, 3.3)
        blot = g.ramp(g.add(r, g.mul(g.sub(n, 0.5), 0.35)), g.mul(R, 0.3), g.mul(R, 0.55), 1, 0)
        s = g.noise(spoke(g, ang, 3.0), 2.5, 2, 0.5, 1.1)
        reach = g.mul(R, g.add(0.55, g.mul(g.ramp(s, 0.45, 0.75, 0, 1), 0.6)))
        spikes = g.mul(g.ramp(s, 0.5, 0.68, 0, 1), g.ramp(r, g.mul(reach, 0.85), reach, 1, 0))
        d, _ = g.cells(g.vec(px, py, 0), 7.0, w=0.4)
        drops = g.mul(g.ramp(d, 0.05, 0.12, 1, 0), g.ramp(g.ab(g.sub(r, g.mul(R, 1.05))), 0, 0.18, 1, 0))
        fade = g.pw(om, 0.9)
        g.out(g.mul(g.mx(blot, spikes, drops), fade), g.ramp(r, 0, R, 0.95, 0.6))

    @staticmethod
    def sprites_burst(add, rng, t):
        for x, y, a in outward(rng, 16, t, 0.95, (0.75, 1.15), 0.15):  # droplets flung out, stretched as they fly
            add("dot", x / 2, y / 2, 0.035 * (1 - 0.5 * t), (1 - t) ** 0.6, a, 1.4 + 1.2 * (1 - t))


@style("starlight", (255, 255, 255), (255, 225, 140), (140, 170, 255))
class Starlight:
    # A soft band of light sown with stars of every size, a bright thread through it.
    @staticmethod
    def ribbon(g):
        u, v = g.uv()
        band = g.ramp(across(g, v), 0, 0.2, 0.4, 0)
        thread = g.ramp(across(g, v), 0, 0.06, 1, 0)
        d, rnd = g.cells(tiled(g, u, v, 2.2, 2), 3.0, w=1.3)
        size = g.add(0.025, g.mul(rnd, 0.06))
        stars = g.mul(g.ramp(d, 0, size, 1, 0), g.ramp(across(g, v), 0.2, 0.45, 1, 0))
        g.out(g.mx(band, thread, stars), 1.0)

    @staticmethod
    def sprites_ribbon(add, rng):
        for _ in range(16):  # stars of every size, most near the thread
            size = math.exp(rng.uniform(math.log(0.16), math.log(0.42)))
            add("star", rng.uniform(-2, 2), max(-0.42, min(0.42, rng.gauss(0, 0.15))), size, rng.uniform(0.55, 1), rng.choice((0, math.pi / 4)))

    @staticmethod
    def burst(g):
        px, py, r, ang, t, om, grow = burst_space(g)
        R = g.add(0.15, g.mul(grow, 0.85))
        ax, ay = g.ab(px), g.ab(py)
        thick = g.add(0.03, g.mul(om, 0.05))
        rays = g.mx(g.mul(g.ramp(ay, 0, thick, 1, 0), g.ramp(ax, 0, R, 1, 0)), g.mul(g.ramp(ax, 0, thick, 1, 0), g.ramp(ay, 0, R, 1, 0)))
        dx, dy = g.mul(g.ab(g.add(px, py)), 0.707), g.mul(g.ab(g.sub(px, py)), 0.707)
        diag = g.mx(g.mul(g.ramp(dy, 0, 0.02, 1, 0), g.ramp(dx, 0, g.mul(R, 0.55), 1, 0)), g.mul(g.ramp(dx, 0, 0.02, 1, 0), g.ramp(dy, 0, g.mul(R, 0.55), 1, 0)))
        core = g.ramp(r, 0, g.add(0.12, g.mul(om, 0.15)), 1, 0)
        d, _ = g.cells(g.vec(px, py, 0), 9.0, w=g.add(g.mul(t, 1.5), 0.2))
        sparks = g.mul(g.ramp(d, 0, 0.06, 1, 0), g.ramp(g.ab(g.sub(r, g.mul(R, 0.8))), 0, 0.3, 1, 0))
        g.out(g.mul(g.mx(core, rays, diag, sparks), g.pw(om, 1.2)), 1.0)

    @staticmethod
    def sprites_burst(add, rng, t):
        for i, (x, y, a) in enumerate(outward(rng, 12, t, 0.85, (0.5, 1.05))):  # little stars thrown out, twinkling
            twinkle = 0.6 + 0.4 * math.sin(t * 22 + i * 1.7)
            add("star", x / 2, y / 2, 0.09 * (1 - t) + 0.03, (1 - t) * twinkle, rng.choice((0, math.pi / 4)))


@style("prism", (255, 255, 255), (170, 210, 255), (120, 90, 255))
class Prism:
    # Cut crystal: facets with bright edges, catching the light down the middle.
    @staticmethod
    def ribbon(g):
        u, v = g.uv()
        d, rnd = g.cells(tiled(g, u, v, 0.9, 1.3), 2.0, "DISTANCE_TO_EDGE", w=0.9)
        edges = g.ramp(d, 0, 0.1, 1, 0)
        face = g.mul(g.add(0.15, g.mul(rnd if rnd is not None else 0.5, 0.25)), 1.0)
        env = g.ramp(across(g, v), 0.2, 0.45, 1, 0)
        line = g.ramp(across(g, v), 0, 0.06, 1, 0)
        g.out(g.mx(g.mul(g.mx(edges, face), env), line), g.mx(edges, 0.55))

    @staticmethod
    def burst(g):
        px, py, r, ang, t, om, grow = burst_space(g)
        sc = g.add(0.35, g.mul(grow, 0.8))
        q = g.vec(g.math("DIVIDE", px, sc), g.math("DIVIDE", py, sc), 0)
        d, _ = g.cells(q, 3.5, "DISTANCE_TO_EDGE", w=0.6)
        _, cr = g.cells(q, 3.5, "F1", w=0.6)
        edges = g.ramp(d, 0, 0.05, 1, 0)
        alive = g.ramp(cr, g.sub(g.mul(t, 1.1), 0.1), g.mul(t, 1.1), 0, 1)
        R = g.add(0.3, g.mul(grow, 0.75))
        within = g.ramp(r, g.mul(R, 0.8), R, 1, 0)
        flash = g.ramp(r, 0, g.mul(g.pw(om, 4.0), 0.5), 1, 0)
        g.out(g.mx(g.mul(g.mul(g.mul(g.mx(edges, 0.35), alive), within), g.pw(om, 0.7)), flash), g.mx(edges, 0.5))

    @staticmethod
    def sprites_burst(add, rng, t):
        for x, y, a in outward(rng, 6, t, 0.8, (0.6, 1.0), 0.2):  # light glinting off the flying shards
            add("star", x / 2, y / 2, 0.07, max(0, math.sin(t * math.pi * 3 + a)) * (1 - t))


@style("regal", (255, 250, 225), (255, 195, 50), (190, 110, 10))
class Regal:
    # Gold filigree: two threads braiding round each other, with glints scattered along them.
    @staticmethod
    def ribbon(g):
        u, v = g.uv()
        wave = g.sin(g.mul(u, 2 * math.pi * 2))
        c1, c2 = g.add(0.5, g.mul(wave, 0.22)), g.sub(0.5, g.mul(wave, 0.22))
        threads = g.mx(g.ramp(g.ab(g.sub(v, c1)), 0, 0.07, 1, 0), g.ramp(g.ab(g.sub(v, c2)), 0, 0.07, 1, 0))
        band = g.ramp(across(g, v), 0, 0.25, 0.3, 0)
        d, rnd = g.cells(tiled(g, u, v, 3.0, 3), 2.0, w=2.1)
        glints = g.mul(g.ramp(d, 0, g.add(0.02, g.mul(rnd, 0.04)), 1, 0), g.ramp(across(g, v), 0.2, 0.4, 1, 0))
        g.out(g.mx(threads, band, glints), g.mx(threads, 0.75))

    @staticmethod
    def sprites_ribbon(add, rng):
        for k in range(5):  # a jewel where the threads cross
            add("star", -2 + k * 1.0, 0, 0.36, 1, math.pi / 4)
        for _ in range(7):
            add("star", rng.uniform(-2, 2), rng.gauss(0, 0.16), rng.uniform(0.14, 0.2), rng.uniform(0.7, 1))

    @staticmethod
    def burst(g):
        px, py, r, ang, t, om, grow = burst_space(g)
        R = g.add(0.2, g.mul(grow, 0.8))
        rays = g.mul(g.ramp(g.ab(g.sin(g.mul(ang, 8))), 0.86, 1, 0, 1), g.ramp(r, 0, R, 1, 0))
        fine = g.mul(g.ramp(g.ab(g.sin(g.add(g.mul(ang, 20), 0.3))), 0.93, 1, 0, 0.6), g.ramp(r, 0, g.mul(R, 0.7), 1, 0))
        ring_ = g.ramp(g.ab(g.sub(r, g.mul(R, 0.85))), 0, 0.045, 1, 0)
        core = g.ramp(r, 0, g.add(0.05, g.mul(om, 0.18)), 1, 0)
        d, _ = g.cells(g.vec(px, py, 0), 10.0, w=g.add(t, 2.0))
        glints = g.mul(g.ramp(d, 0, 0.05, 1, 0), g.ramp(g.ab(g.sub(r, g.mul(R, 0.85))), 0, 0.2, 1, 0))
        g.out(g.mul(g.mx(rays, fine, ring_, core, glints), g.pw(om, 1.1)), 1.0)

    @staticmethod
    def sprites_burst(add, rng, t):
        R = 0.2 + 0.8 * grow_of(t)
        for k in range(12):  # glints riding round the ring
            a = k / 12 * 2 * math.pi + t * 1.2
            add("star", math.cos(a) * R * 0.85 / 2, math.sin(a) * R * 0.85 / 2, 0.05, (1 - t) ** 1.1, a)


@style("untouchable", (255, 255, 255), (200, 230, 255), (110, 150, 255))
class Untouchable:
    # Clean speed: a bright centre line and broken streaks of light racing alongside.
    @staticmethod
    def ribbon(g):
        u, v = g.uv()
        lines = [g.ramp(across(g, v), 0, 0.08, 1, 0)]
        for i, (y, th) in enumerate(((0.3, 0.045), (0.7, 0.045), (0.14, 0.035), (0.86, 0.035))):
            x, yy, _ = ring(g, u, 0.9)
            gate = g.ramp(g.noise(g.vec(x, yy, i * 3.1), 2.5, 1, 0.5, i * 0.7), 0.47, 0.53, 0, 1)
            lines.append(g.mul(g.ramp(g.ab(g.sub(v, y)), 0, th, 1, 0), gate))
        g.out(g.mx(*lines), 1.0)

    @staticmethod
    def burst(g):
        px, py, r, ang, t, om, grow = burst_space(g)
        R = g.add(0.1, g.mul(grow, 0.85))
        ring1 = g.ramp(g.ab(g.sub(r, R)), 0, g.add(0.03, g.mul(om, 0.03)), 1, 0)
        ring2 = g.mul(g.ramp(g.ab(g.sub(r, g.mul(R, 0.72))), 0, 0.018, 1, 0), 0.7)
        s = g.noise(spoke(g, ang, 6.0), 3.0, 1, 0.5, 0.8)
        dashes = g.mul(g.mul(g.ramp(s, 0.6, 0.68, 0, 1), g.ramp(r, g.mul(R, 0.35), g.mul(R, 0.5), 0, 1)), g.ramp(r, g.mul(R, 0.9), g.mul(R, 1.1), 1, 0))
        flash = g.ramp(r, 0, g.mul(g.pw(om, 3.0), 0.4), 1, 0)
        g.out(g.mul(g.mx(ring1, ring2, dashes, flash), g.pw(om, 1.1)), 1.0)


@style("nightmare", (255, 130, 150), (150, 0, 40), (25, 0, 10))
class Nightmare:
    # Smoke: a coiling, ragged core that sheds tendrils, dark at the edges.
    @staticmethod
    def ribbon(g):
        u, v = g.uv()
        n = g.noise(tiled(g, u, v, 0.7, 1.5), 2.0, 5, 0.6, 0.6, 0.8)
        band = g.ramp(g.add(across(g, v), g.mul(g.sub(n, 0.5), 0.4)), 0, 0.3, 1, 0)
        wisps = g.mul(g.ramp(n, 0.55, 0.7, 0, 1), g.ramp(across(g, v), 0, 0.48, 1, 0))
        g.out(g.mx(g.mul(band, g.ramp(n, 0.3, 0.7, 0.4, 1)), wisps), g.ramp(n, 0.3, 0.8, 0.3, 1))

    @staticmethod
    def burst(g):
        px, py, r, ang, t, om, grow = burst_space(g)
        R = g.add(0.3, g.mul(grow, 0.65))
        n = g.noise(g.vec(px, py, 0), 3.0, 10, 0.7, g.add(g.mul(t, 1.5), 0.9), 0.6)
        cloud = g.mul(g.ramp(g.add(r, g.mul(g.sub(n, 0.5), 0.7)), g.mul(R, 0.2), R, 1, 0), g.ramp(n, 0.3, 0.7, 0.3, 1))
        tn = g.noise(spoke(g, ang, 2.5, r=g.sub(g.mul(r, 2), g.mul(t, 3))), 2.0, 6, 0.6, 0.0)
        tendrils = g.mul(g.ramp(tn, 0.55, 0.65, 0, 1), g.ramp(r, g.mul(R, 0.5), g.mul(R, 1.4), 1, 0))
        hollow = g.ramp(r, 0, g.mul(R, 0.35), 0.35, 1)
        g.out(g.mul(g.mul(g.mul(g.mx(cloud, tendrils), hollow), g.pw(om, 0.8)), 1.5), g.ramp(n, 0.3, 0.8, 0.35, 1))

    @staticmethod
    def sprites_burst(add, rng, t):
        # A pair of eyes opens in the smoke, stares, and closes again.
        open_ = max(0.0, min(1.0, (t - 0.12) / 0.12, (0.78 - t) / 0.15))
        if open_ > 0:
            for x in (-0.065, 0.065):
                add("dot", x, 0.03, 0.04 * open_ + 0.008, open_, 0.2 if x < 0 else -0.2, 1.7)


# Rendering --------------------------------------------------------------------------------------------------
def clear():
    for o in list(scene.collection.objects):
        if o != cam:
            bpy.data.objects.remove(o, do_unlink=True)


def plane(mat, loc, sx=1.0, sy=1.0, props=None):
    bpy.ops.mesh.primitive_plane_add(size=1, location=loc)
    o = bpy.context.active_object
    o.scale = (sx, sy, 1)
    o.data.materials.append(mat)
    for k, v in (props or {}).items():
        o[k] = v
    return o


def render(path, w, h, scale):
    scene.render.resolution_x, scene.render.resolution_y = w, h
    cam_data.ortho_scale = scale
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def sprite(kind, x, y, size, bright=1.0, rot=0.0, stretch=1.0):
    o = plane(sprite_mat(kind), (x, y, 0.01), size * stretch, size, props={"b": bright})
    o.rotation_euler[2] = rot


def make(name, cls):
    clear()
    m = bpy.data.materials.new(name + "_ribbon")
    cls.ribbon(G(m))
    plane(m, (0, 0, 0), 4, 1)
    if hasattr(cls, "sprites_ribbon"):
        def add(kind, x, y, size, bright=1.0, rot=0.0, stretch=1.0):
            for dx in (-4, 0, 4):  # (and again a length over, so it tiles)
                if abs(x + dx) < 2 + size * stretch:
                    sprite(kind, x + dx, y, size, bright, rot, stretch)
        cls.sprites_ribbon(add, random.Random(name))
    render(os.path.join(OUT, name + "_ribbon.png"), 1024, 256, 4)
    clear()
    m = bpy.data.materials.new(name + "_burst")
    cls.burst(G(m))
    for i in range(64):
        col, row = i % 8, i // 8
        plane(m, (-3.5 + col, 3.5 - row, 0), props={"t": i / 63})
        if hasattr(cls, "sprites_burst"):
            def add(kind, x, y, size, bright=1.0, rot=0.0, stretch=1.0, cx=-3.5 + col, cy=3.5 - row):
                bright *= max(0.0, min(1.0, (0.46 - max(abs(x), abs(y)) - size * stretch / 2) / 0.05))  # (kept off the next frame)
                if bright > 0.01:
                    sprite(kind, cx + x, cy + y, size, bright, rot, stretch)
            cls.sprites_burst(add, random.Random(name), i / 63)  # (the same seed each frame: the same sparks, moving)
    render(os.path.join(OUT, name + "_burst.png"), 1024, 1024, 8)


def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # (top row first)
    bpy.data.images.remove(img)
    return a


def tint(px, core, glow, tail, along=None):
    # Grey = brightness: tail at the dim end, glow in the middle, core at the brightest.
    c, gl, tl = (np.array(x, np.float32) / 255 for x in (core, glow, tail))
    b = px[..., :1]
    col = np.where(b > 0.75, gl + (c - gl) * ((b - 0.75) / 0.25), tl + (gl - tl) * (b / 0.75))
    if along is not None:
        col = col * (1 - 0.35 * along) + tl * 0.35 * along
    return col, px[..., 3:4]


def preview(names):
    rows = []
    bg = np.array([20, 16, 28], np.float32) / 255
    for name in names:
        _, core, glow, tail = STYLES[name]
        rib = load(os.path.join(OUT, name + "_ribbon.png"))
        sheet = load(os.path.join(OUT, name + "_burst.png"))
        along = np.linspace(0, 1, rib.shape[1], dtype=np.float32)[None, :, None]
        col, a = tint(rib, core, glow, tail, along)
        row = np.ones((256, 2048, 3), np.float32) * bg
        row[:, :1024] = row[:, :1024] * (1 - a) + col * a
        for k, f in enumerate((4, 14, 28, 46)):
            fr = sheet[(f // 8) * 128:(f // 8 + 1) * 128, (f % 8) * 128:(f % 8 + 1) * 128]
            fr = fr.repeat(2, 0).repeat(2, 1)
            c2, a2 = tint(fr, core, glow, tail)
            x0 = 1024 + k * 256
            row[:, x0:x0 + 256] = row[:, x0:x0 + 256] * (1 - a2) + c2 * a2
        rows.append(row)
    out = np.concatenate(rows, 0)
    h, w = out.shape[:2]
    img = bpy.data.images.new("preview", w, h, alpha=True)
    rgba = np.concatenate([out, np.ones((h, w, 1), np.float32)], 2)[::-1]
    img.pixels = rgba.ravel().tolist()
    img.filepath_raw = os.path.join(OUT, "preview.png")
    img.file_format = "PNG"
    img.save()


names = [n for n in STYLES if not ONLY or n in ONLY]
for n in names:
    make(n, STYLES[n][0])
    print("made", n)
preview(names)
print("done")
