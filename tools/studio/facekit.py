"""Pens and brushes for the faces, on the flat map of thorn.py face_uv."""
import sys
import numpy as np, cv2
N, K = 2048, 2
Z = N * K / 1400.0
rgb, al = np.zeros((N * K, N * K, 3), np.float32), np.zeros((N * K, N * K), np.float32)
R = np.random.default_rng(11)


def curve(pts, n=90):
    p = np.array(pts, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    m = len(p) - 3
    for i in range(m):
        t = np.linspace(0, 1, n // m, endpoint=i == m - 1)[:, None]
        a, b, c, d = p[i:i + 4]
        out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (-a + 3 * b - 3 * c + d) * t ** 3))
    return np.vstack(out)


def lay(mask, col, a=1.0):
    m = mask.astype(np.float32) / 255 * a
    c = np.array([int(col[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)
    na = m + al * (1 - m)
    rgb[:] = (c * m[..., None] + rgb * (al * (1 - m))[..., None]) / np.maximum(na, 1e-5)[..., None]
    al[:] = na


def fill(poly, col, a=1.0, both=True):
    for s in ((1, -1) if both else (1,)):
        q = np.array(poly, float)
        if s < 0:
            q[:, 0] = 1400 - q[:, 0]
        m = np.zeros(al.shape, np.uint8)
        cv2.fillPoly(m, [np.int32(q * Z * 16)], 255, cv2.LINE_AA, 4)
        lay(m, col, a)


def stroke(pts, w, col, a=1.0, both=True, ends=(0.05, 0.05)):
    c = curve(pts)
    t = np.linspace(0, 1, len(c))
    d = np.gradient(c, axis=0)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    o = np.stack([-d[:, 1], d[:, 0]], 1)
    prof = np.interp(t, np.linspace(0, 1, len(w)), w) * 0.5
    fill(np.vstack([c + o * prof[:, None], (c - o * prof[:, None])[::-1]]), col, a, both)


BLACK = "0b090c"


def smoke(cx, cy, rx, ry, col, a, both=True):
    """Charcoal rubbed with a finger: dark in the middle, nothing at the rim."""
    y, x = np.mgrid[0:N * K, 0:N * K].astype(np.float32) / Z
    for sx in ((cx, 1400 - cx) if both else (cx,)):
        d = np.sqrt(((x - sx) / rx) ** 2 + ((y - cy) / ry) ** 2)
        lay(np.clip(1 - d, 0, 1) ** 0.8 * 255, col, a)



def save(path):
    out = np.dstack([cv2.resize(rgb * al[..., None], (N, N), interpolation=cv2.INTER_AREA), cv2.resize(al, (N, N), interpolation=cv2.INTER_AREA)])
    out[..., :3] /= np.maximum(out[..., 3:], 1e-4)
    cv2.imwrite(path, (np.clip(out[..., [2, 1, 0, 3]], 0, 1) * 255).astype(np.uint8))
