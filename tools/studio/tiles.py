"""The hand of the inker as tiles: gnarled metal (relief + scratches), ink splashes for skin, and the painted face."""
import sys, os
import numpy as np, cv2
OUT = sys.argv[1]
R = np.random.default_rng(5)


def tile_noise(n, f, seed, aspect=1.0):
    r = np.random.default_rng(seed)
    g = r.random((max(int(f), 1), max(int(f * aspect), 1))).astype(np.float32)
    g = np.pad(g, 2, mode="wrap")
    k = n / f
    big = cv2.resize(g, None, fx=n / (g.shape[1] - 4), fy=n / (g.shape[0] - 4), interpolation=cv2.INTER_CUBIC)
    ox, oy = int(2 * n / (g.shape[1] - 4)), int(2 * n / (g.shape[0] - 4))
    return big[oy:oy + n, ox:ox + n] * 2 - 1


def warp(img, dx, dy):
    n = img.shape[0]
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    p = cv2.copyMakeBorder(img, 128, 128, 128, 128, cv2.BORDER_WRAP)
    return cv2.remap(p, (x + dx + 128).astype(np.float32), (y + dy + 128).astype(np.float32), cv2.INTER_LINEAR)


N = 1024
# sinew and hammered metal: long ridges that flow, forks, pits
wx, wy = tile_noise(N, 5, 1) * 60 + tile_noise(N, 13, 2) * 20, tile_noise(N, 5, 3) * 60 + tile_noise(N, 13, 4) * 20
a = 1 - np.abs(warp(tile_noise(N, 9, 5, 2.4), wx, wy)) * 1.6
b = 1 - np.abs(warp(tile_noise(N, 23, 6, 2.2), wx, wy)) * 1.6
c = 1 - np.abs(warp(tile_noise(N, 52, 7, 1.8), wx * .7, wy * .7)) * 1.6
h = np.clip(a, 0, 1) ** 1.5 * 0.55 + np.clip(b, 0, 1) ** 1.6 * 0.32 + np.clip(c, 0, 1) ** 2 * 0.16
h = cv2.GaussianBlur(cv2.copyMakeBorder(h, 16, 16, 16, 16, cv2.BORDER_WRAP), (0, 0), 1.2)[16:-16, 16:-16]
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 9
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 9
nn = np.stack([-gx, -gy, np.ones_like(h)], -1)
nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
sc = np.zeros((N, N), np.uint8)
for _ in range(330):  # scratches of a dry brush
    x, y, l, t = R.integers(0, N), R.integers(0, N), R.exponential(38) + 8, R.normal(0.5, 0.5)
    for ox in (-N, 0, N):
        for oy in (-N, 0, N):
            cv2.line(sc, (int(x + ox), int(y + oy)), (int(x + ox + np.cos(t) * l), int(y + oy + np.sin(t) * l)), int(R.integers(90, 255)), int(R.choice([1, 1, 1, 2])), cv2.LINE_AA)
for _ in range(500):
    x, y = R.integers(4, N - 4, 2)
    cv2.circle(sc, (int(x), int(y)), int(R.choice([0, 1, 1, 2])), int(R.integers(120, 255)), -1, cv2.LINE_AA)
tile = np.stack([nn[..., 0] * .5 + .5, nn[..., 1] * .5 + .5, h / h.max(), sc / 255.0], -1)
t8 = (np.clip(tile, 0, 1) * 255).astype(np.uint8)
cv2.imwrite(os.path.join(OUT, "gnarl.png"), t8[..., [2, 1, 0, 3]])

# ink on skin: splashes, dry-brush hatching, cracks
ink = np.zeros((N, N), np.uint8)
for _ in range(210):
    x, y = R.integers(0, N, 2)
    r = R.exponential(5.5) + 1
    n = 14
    an = np.linspace(0, 2 * np.pi, n, endpoint=False)
    rr = r * R.uniform(0.55, 1.35, n)
    for ox in (-N, 0, N):
        for oy in (-N, 0, N):
            cv2.fillPoly(ink, [np.stack([x + ox + np.cos(an) * rr, y + oy + np.sin(an) * rr * 1.3], 1).astype(np.int32)], 255, cv2.LINE_AA)
    for _ in range(R.integers(0, 7)):
        q, d = R.uniform(0, 6.3), r * R.uniform(1.4, 4)
        cv2.circle(ink, (int(x + np.cos(q) * d) % N, int(y + np.sin(q) * d) % N), int(R.choice([0, 1, 1, 2])), 255, -1, cv2.LINE_AA)
crack = np.zeros((N, N), np.uint8)
for _ in range(34):
    x, y, t = R.uniform(0, N), R.uniform(0, N), R.uniform(0, 6.3)
    for k in range(R.integers(10, 34)):
        t += R.normal(0, 0.45)
        x2, y2 = x + np.cos(t) * 11, y + np.sin(t) * 11
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                cv2.line(crack, (int(x + ox), int(y + oy)), (int(x2 + ox), int(y2 + oy)), 255, 1 if k % 3 else 2, cv2.LINE_AA)
        x, y = x2, y2
strand = np.clip(tile_noise(N, 8, 21, 14) * .5 + tile_noise(N, 4, 22, 34) * .5 + .5, 0, 1)
hatch = np.clip(0.5 + 0.5 * tile_noise(N, 10, 23, 9), 0, 1)
cv2.imwrite(os.path.join(OUT, "ink.png"), np.stack([(strand * 255).astype(np.uint8), crack, ink, (hatch * 255).astype(np.uint8)], -1))
