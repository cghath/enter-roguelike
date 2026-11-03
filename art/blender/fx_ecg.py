# The Heartbeat Revolver's heart-monitor trace: one beat of an ECG (a small P bump, the sharp QRS spike, a T bump),
# at five strengths, from a small but clear beat (ecg_0, no streak) to a full spike (ecg_4); white on transparent: a crisp
# line, a soft glow and a faint haze round it, worked out from each pixel's distance to the trace. It meets the middle line at both edges, so beats laid end to end join up. The game tints it and lays
# it behind the gun's shots, stronger with each beat in a row (see bulletLook.ecg in GClient).
#   blender -b --factory-startup -P art/blender/fx_ecg.py -- <out folder>
import os
import sys

import bpy
import numpy as np

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ".")
os.makedirs(OUT, exist_ok=True)
N = 512

# The trace, x from -1 to 1 (the beat's length), y up. Drawn bold: in the game a beat is only ~80 pixels long.
BEAT = np.array([(-1.05, 0), (-0.62, 0), (-0.54, 0.07), (-0.45, 0.13), (-0.36, 0.07), (-0.28, 0), (-0.17, 0), (-0.11, -0.12),
                 (-0.03, 0.8), (0.05, -0.36), (0.11, 0), (0.24, 0), (0.33, 0.15), (0.44, 0.21), (0.55, 0.15), (0.63, 0), (1.05, 0)])

ys, xs = np.mgrid[0:N, 0:N]
px = (xs + 0.5) / N * 2 - 1
py = (ys + 0.5) / N * 2 - 1  # (row 0 is the bottom, as Blender stores images)
for k, amp in enumerate((0.4, 0.52, 0.65, 0.8, 0.95)):
    pts = BEAT * np.array([1.0, amp])  # (the line stays as thick; only the pulse grows)
    d = np.full((N, N), 9.0)
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        vx, vy = bx - ax, by - ay
        t = np.clip(((px - ax) * vx + (py - ay) * vy) / (vx * vx + vy * vy), 0, 1)
        d = np.minimum(d, np.hypot(px - ax - t * vx, py - ay - t * vy))
    core = np.clip((0.05 - d) / 0.014, 0, 1)
    glow = 0.75 * np.exp(-(d / 0.1) ** 2)
    haze = 0.3 * np.exp(-(d / 0.2) ** 2)
    alpha = np.maximum(core, np.maximum(glow, haze))
    grey = np.where(core > 0.5, 1.0, 0.85)
    img = bpy.data.images.new("ecg_%d" % k, N, N, alpha=True)
    img.pixels = np.dstack([grey, grey, grey, alpha]).astype(np.float32).ravel().tolist()
    img.filepath_raw = os.path.join(OUT, "ecg_%d.png" % k)
    img.file_format = "PNG"
    img.save()
print("done")
