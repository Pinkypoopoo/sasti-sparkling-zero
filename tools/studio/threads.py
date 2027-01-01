"""Tiles for cloth and hair. python threads.py cloth.png hair.png : cloth r = how deep inside a tear, g = weave and creases, b = fray; hair r = strand, g = its length, b = wide shade."""
import sys
import numpy as np, cv2
from scipy.spatial import cKDTree
R = np.random.default_rng(9)
N = 1024


def rough(f, seed, fy=None):
    g = np.random.default_rng(seed).random((fy or f, f)).astype(np.float32)
    g = np.pad(g, 3, mode="wrap")
    b = cv2.resize(g, (int(g.shape[1] * N / f), int(g.shape[0] * N / (fy or f))), interpolation=cv2.INTER_CUBIC)
    a, o = int(3 * N / (fy or f)), int(3 * N / f)
    return b[a:a + N, o:o + N] * 2 - 1


y, x = np.mgrid[0:N, 0:N] / N
pts = []
while len(pts) < 34:  # tears of unlike size, never side by side
    p = R.random(2)
    if all(np.linalg.norm((p - q + 0.5) % 1 - 0.5) > 0.105 for q in pts):
        pts.append(p)
pts = np.array(pts)
all_ = np.concatenate([pts + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
xx, yy = x + 0.012 * rough(9, 1) + 0.004 * rough(40, 2), y + 0.012 * rough(9, 3) + 0.004 * rough(40, 4)
d, i = cKDTree(all_ * [1, 1.0]).query(np.stack([xx, yy], -1).reshape(-1, 2), k=3)
wall = ((d[:, 1] - d[:, 0]) * 0.5).reshape(N, N)
third = ((d[:, 2] - d[:, 0]) * 0.5).reshape(N, N)
deep = np.clip((wall * (0.55 + 0.45 * np.clip(third / 0.05, 0, 1))) / 0.06, 0, 1)
crease = 0.5 + 0.30 * rough(16, 11, 4) + 0.22 * rough(38, 12, 9) + 0.10 * np.sin(x * np.pi * 2 * 128) * np.sin(y * np.pi * 2 * 128)
fray = 0.5 + 0.5 * rough(180, 13, 24)
cv2.imwrite(sys.argv[1], (np.clip(np.dstack([fray, crease, deep]), 0, 1) * 255).astype(np.uint8))

H = 512
s = np.zeros(N, np.float32)
strand = np.clip(0.5 + 0.30 * R.normal(0, 1, N) , 0, 1)
strand = 0.6 * strand + 0.4 * np.repeat(R.random(N // 4), 4)
length = np.repeat(R.random(N // 3 + 1), 3)[:N]
shade = np.interp(np.arange(N), np.arange(0, N + 1, 32), np.r_[(q := R.random(32)), q[0]])
hair = np.dstack([np.tile(shade, (H, 1)), np.tile(length, (H, 1)), np.tile(strand, (H, 1))])
hair[..., 2] *= 1 + 0.10 * cv2.resize(R.random((8, N)), (N, H))  # b g r
cv2.imwrite(sys.argv[2], (np.clip(hair, 0, 1) * 255).astype(np.uint8))
