"""Paints how forged steel looks from every side (a ball), and its scratches, pits and hammer marks (a tile). python steel.py ball.png tile.png"""
import sys
import numpy as np, cv2
N = 512
y, x = np.mgrid[0:N, 0:N].astype(np.float32) / (N - 1) * 2 - 1
y = -y
r = np.sqrt(x * x + y * y)
z = np.sqrt(np.clip(1 - r * r, 0, 1))
# what stands round the metal: a grey sky, a black horizon with a hard upper edge, dull ground; two tall windows of light
rx, ry, rz = 2 * z * x, 2 * z * y, 2 * z * z - 1   # mirrored view
el = np.arcsin(np.clip(ry, -1, 1))
az = np.arctan2(rx, rz)
wob = 0.05 * np.sin(az * 5 + 1) + 0.03 * np.sin(az * 11)
s = lambda a, b, t: (lambda k: k * k * (3 - 2 * k))(np.clip((t - a) / (b - a), 0, 1))
v = 0.13 + 0.17 * s(-0.05, 1.3, el + wob)
v = np.where(True, v * (0.30 + 0.70 * s(0.02, 0.10, el + wob)) + 0.10 * s(-0.12, -0.9, el), v)
key = np.exp(-(((az + 1.05) / 0.21) ** 2)) * s(0.12, 0.22, el + wob) * (1 - s(1.05, 1.25, el))
v += 0.72 * s(0.30, 0.85, key)
fill = np.exp(-(((az - 1.75) / 0.22) ** 2)) * s(-0.35, -0.15, el) * (1 - s(0.75, 0.95, el))
v += 0.34 * s(0.35, 0.75, fill)
rim = s(0.86, 0.985, r) * (0.18 + 0.55 * np.clip(x * 0.6 + y * 0.5, 0, 1))
v += rim
cool = np.stack([v * 1.045, v * 1.005, v * 0.975], -1)   # b g r: a breath of blue
cv2.imwrite(sys.argv[1], (np.clip(cv2.GaussianBlur(cool, (0, 0), 2.6), 0, 1) * 255).astype(np.uint8))

R = np.random.default_rng(5)
M = 1024


def tile(f, seed):
    g = np.random.default_rng(seed).random((f, f)).astype(np.float32)
    g = np.pad(g, 3, mode="wrap")
    b = cv2.resize(g, None, fx=M / f, fy=M / f, interpolation=cv2.INTER_CUBIC)
    o = int(3 * M / f)
    return b[o:o + M, o:o + M] * 2 - 1


h = 0.55 * tile(14, 1) + 0.30 * tile(31, 2)            # hammered
sc = np.zeros((M, M), np.float32)
for _ in range(240):
    a = R.normal(0.6, 0.35) if R.random() < 0.75 else R.uniform(0, 3.14)
    l = R.exponential(60) + 12
    x0, y0 = R.integers(0, M, 2)
    lay = np.zeros((M, M), np.uint8)
    w = 1 if R.random() < 0.88 else 2
    for ox in (-M, 0, M):
        for oy in (-M, 0, M):
            p, q = (int(x0 + ox), int(y0 + oy)), (int(x0 + ox + np.cos(a) * l), int(y0 + oy + np.sin(a) * l))
            if max(p[0], q[0]) >= 0 and max(p[1], q[1]) >= 0 and min(p[0], q[0]) < M and min(p[1], q[1]) < M:
                cv2.line(lay, p, q, 255, w, cv2.LINE_AA)
    sc = np.maximum(sc, lay / 255.0 * R.uniform(0.25, 1.0))
pit = np.clip(tile(170, 7) - 0.62, 0, 1) * 2.2 * np.clip(tile(9, 8) + 0.2, 0, 1)
hh = h * 5.0 - sc * 0.40 - pit * 0.6
gx, gy = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)), (np.roll(hh, -1, 0) - np.roll(hh, 1, 0))
worn = np.clip(0.5 + 0.34 * tile(24, 11) + 0.26 * tile(70, 12), 0, 1)
cv2.imwrite(sys.argv[2], np.dstack([worn * 255, np.clip(gy * 0.5 + 0.5, 0, 1) * 255, np.clip(gx * 0.5 + 0.5, 0, 1) * 255, np.clip(sc, 0, 1) * 255]).astype(np.uint8))
