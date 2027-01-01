"""Paints the storm's clouds once: heaps of round heads, lit from the upper left, for half the sky (the other half repeats it). python clouds.py out.png"""
import sys
import numpy as np, cv2
W, H = 4096, 2048
R = np.random.default_rng(12)
z = np.full((H, W), -1e4, np.float32)


def noise(f, seed):
    g = np.random.default_rng(seed).random((max(2, int(f / 2)), int(f))).astype(np.float32)
    g = np.pad(g, ((3, 3), (3, 3)), mode="wrap")
    s = W / f
    b = cv2.resize(g, (int(g.shape[1] * s), int(g.shape[0] * s)), interpolation=cv2.INTER_CUBIC)
    o = int(3 * s)
    return b[o:o + H, o:o + W] * 2 - 1


def ball(cx, cy, cz, r):
    for ox in (-W, 0, W):
        x0, x1 = int(max(0, cx + ox - r)), int(min(W, cx + ox + r + 1))
        y0, y1 = int(max(0, cy - r)), int(min(H, cy + r + 1))
        if x0 >= x1 or y0 >= y1:
            continue
        y, x = np.mgrid[y0:y1, x0:x1].astype(np.float32)
        d = r * r - (x - cx - ox) ** 2 - (y - cy) ** 2
        q = np.where(d > 0, cz + np.sqrt(np.maximum(d, 0)), -1e4)
        z[y0:y1, x0:x1] = np.maximum(z[y0:y1, x0:x1], q)


def heap(cx, cy, cz, r, deep):
    ball(cx, cy, cz, r)
    if deep == 0 or r < 9:
        return
    for _ in range(9 if deep > 2 else 8):
        a = R.uniform(-0.25, np.pi + 0.25)          # heads grow upwards and sideways
        t = R.uniform(-0.3, 1.0)
        k = R.uniform(0.34, 0.56)
        c = np.sqrt(max(0, 1 - t * t))
        heap(cx + np.cos(a) * r * 0.92 * c, cy - np.sin(a) * r * 0.92 * c, cz + t * r * 0.75, r * k, deep - 1)


# y = 0 is overhead, H the horizon
for x, top, wide in ((560, 520, 620), (1650, 1240, 420), (2500, 800, 560), (3500, 330, 700)):
    n = int(wide / 70)
    for i in range(n * 7):
        u = R.normal(0, 0.62)
        lift = max(0.0, 1 - (u / 0.9) ** 2)
        y = H * 0.99 - (H * 0.99 - top) * lift * R.uniform(0.0, 1.0) ** 0.8
        r = R.uniform(0.16, 0.30) * wide * (0.55 + 0.45 * lift)
        heap(x + u * wide, y + r, R.uniform(-1, 1) * wide * 0.25, r, 3)
warpx, warpy = noise(60, 1) * 11 + noise(150, 2) * 6 + noise(400, 3) * 2.6, noise(60, 4) * 11 + noise(150, 5) * 6 + noise(400, 6) * 2.6
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
pad = cv2.copyMakeBorder(cv2.copyMakeBorder(z, 0, 0, 64, 64, cv2.BORDER_WRAP), 64, 64, 0, 0, cv2.BORDER_REPLICATE)
inside = cv2.remap((pad > -9e3).astype(np.float32), xx + warpx + 64, yy + warpy + 64, cv2.INTER_LINEAR)
low = z[z > -9e3].min()
zz = cv2.remap(np.where(pad > -9e3, pad, low), xx + warpx + 64, yy + warpy + 64, cv2.INTER_LINEAR)
blur = lambda a, s: cv2.GaussianBlur(cv2.copyMakeBorder(a, 0, 0, 512, 512, cv2.BORDER_WRAP), (0, 0), s)[:, 512:-512]
L = np.array([-0.50, -0.72, 0.48])
tone = 0
for s, w in ((4, 0.24), (12, 0.38), (46, 0.38)):       # small heads, heads, whole masses
    q = blur(zz, s)
    gx, gy = cv2.Sobel(q, cv2.CV_32F, 1, 0, scale=1 / 8), cv2.Sobel(q, cv2.CV_32F, 0, 1, scale=1 / 8)
    n = 1 / np.sqrt(gx ** 2 + gy ** 2 + 1)
    tone = tone + w * np.clip((-gx * L[0] - gy * L[1] + L[2]) * n, 0, 1)
hollow = np.clip((blur(zz, 26) - zz) / 60, 0, 1)
height = np.clip((yy / H - 0.25) / 0.75, 0, 1)
tone = tone * (1 - 0.45 * hollow) * (1.0 - 0.38 * height) + 0.04 * noise(90, 9) + 0.02 * noise(700, 10)
soft = blur(inside, 16) + 0.22 * noise(120, 21) + 0.14 * noise(330, 22)  # bellies fray out, heads stay cut
belly = np.clip((0.42 - tone) / 0.22, 0, 1)
a = blur(inside, 1.6) * (1 - belly * (1 - np.clip((soft - 0.45) / 0.40, 0, 1)))
tone = np.clip((tone - 0.10) / 0.72, 0, 1)
cv2.imwrite(sys.argv[1], np.dstack([tone * 255, tone * 0, a * 255]).astype(np.uint8)[..., [0, 1, 2]])
