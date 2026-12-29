#!/usr/bin/env python3
# Second step of bake_shade.gd: from the country as the moon sees it to "up to which height does the shade reach here".
import json, sys
import numpy as np
from PIL import Image
d = sys.argv[1]
info = json.load(open(f"{d}/info.json"))
X, Y, W = (np.array(info[k], dtype=np.float32) for k in ("x", "y", "way"))
PX, WIDE, TILE = info["px"], info["wide"], info["tile"]
land = np.frombuffer(open(f"{d}/land.raw", "rb").read(), dtype=np.float32).reshape(1024, 1024)
STEP, N = 0.5, int(TILE / 0.5)
out = np.zeros((N * 4, N * 4), dtype=np.float32)
for j in range(4):
    for i in range(4):
        raw = np.frombuffer(open(f"{d}/tile_{i}_{j}.raw", "rb").read(), dtype=np.float32).reshape(PX, PX, 2)
        first = raw[..., 0] * 4096.0 + raw[..., 1] * 4.0 - 1000.0   # how far toward the moon the first stone on this ray lies
        first[raw[..., 0] <= 0.0] = -9999.0
        mid = np.array([(i - 1.5) * TILE, 0.0, (j - 1.5) * TILE], dtype=np.float32)
        gx, gz = np.meshgrid((np.arange(N) + 0.5) * STEP - TILE / 2, (np.arange(N) + 0.5) * STEP - TILE / 2)
        wx, wz = gx + mid[0], gz + mid[2]
        u, v = np.clip(wx + 512 - 0.5, 0, 1022.99), np.clip(wz + 512 - 0.5, 0, 1022.99)
        a, b = u.astype(int), v.astype(int)
        fu, fv = u - a, v - b
        low = (land[b, a] * (1 - fu) + land[b, a + 1] * fu) * (1 - fv) + (land[b + 1, a] * (1 - fu) + land[b + 1, a + 1] * fu) * fv
        low = np.maximum(low, -0.05)
        top = np.zeros((N, N), dtype=np.float32)       # 0 = in the light
        on = np.ones((N, N), dtype=bool)               # still in the shade that began at the ground
        base = np.stack([gx, gz])
        for k in range(100):
            h = low + 0.06 + 0.5 * k
            px = (gx * X[0] + h * X[1] + gz * X[2]) / WIDE + 0.5
            py = 0.5 - (gx * Y[0] + h * Y[1] + gz * Y[2]) / WIDE
            here = wx * W[0] + h * W[1] + wz * W[2]
            xi, yi = np.clip((px * PX).astype(int), 0, PX - 1), np.clip((py * PX).astype(int), 0, PX - 1)
            dark = first[yi, xi] > here + 0.25
            on &= dark
            top = np.where(on, h + 0.5, top)
            if not on.any():
                break
        out[j * N:(j + 1) * N, i * N:(i + 1) * N] = np.where(top != 0, np.clip((top + 2) / 52, 0.02, 1), 0)
# how far the next stone stands
near = np.full((N * 4, N * 4), 4.0, dtype=np.float32)
for s in info["solid"]:
    x, y, z, ax, az, bx, bz, hx, hz, kind, big = s
    if y > 1.5:
        continue
    r = (np.hypot(hx, hz) if kind == 0 else (26 * 0.30 * big if kind == 1 else hx)) + 4.5
    if r > 70:
        continue
    i0, i1 = (int(np.clip((q + 512) / STEP, 0, N * 4)) for q in (x - r, x + r))
    j0, j1 = (int(np.clip((q + 512) / STEP, 0, N * 4)) for q in (z - r, z + r))
    if i1 <= i0 or j1 <= j0:
        continue
    px, pz = np.meshgrid((np.arange(i0, i1) + 0.5) * STEP - 512 - x, (np.arange(j0, j1) + 0.5) * STEP - 512 - z)
    if kind == 0:
        qx, qz = np.abs(px * ax + pz * az) - hx, np.abs(px * bx + pz * bz) - hz
        dist = np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0)
    else:
        dist = np.hypot(px, pz) - (26 * 0.295 * big if kind == 1 else hx + 0.55)
    near[j0:j1, i0:i1] = np.minimum(near[j0:j1, i0:i1], np.maximum(dist, 0))
img = np.stack([out * 255, near / 4 * 255, near * 0], axis=-1)
Image.fromarray(np.round(img).astype(np.uint8)).save(f"{d}/shade.png")
print("shade: %.1f %% of the land" % (100 * (out > 0).mean()))
