"""Paints her face on the flat map (thorn.py face_uv): lashes, brows, lips; clean skin. Coordinates of a 1400 sheet."""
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


# the soft shadow of the fringe, a breath of colour on the cheeks: no marks
y, x = np.mgrid[0:N * K, 0:N * K].astype(np.float32) / Z
lay(np.clip((560 - y) / 120, 0, 1) ** 1.1 * 255, "57535e", .55)
lay(np.clip((np.abs(x - 700) - 215) / 130, 0, 1) * 255, "57535e", .45)
smoke(545, 690, 85, 45, "c98f8c", .26)
smoke(585, 560, 74, 34, "8d7480", .55)  # a veil of colour on the lid
# lids and lashes: one clean line, thick in the middle, drawn out to a point
stroke([(648, 603), (630, 580), (600, 563), (566, 563), (538, 578), (514, 584), (487, 566)], [3, 9, 15, 17, 16, 9, .5], BLACK, ends=(0, 0))
stroke([(636, 566), (602, 541), (562, 541), (522, 562)], [.5, 3, 3.5, 1], "4b3d46", .9)
stroke([(527, 600), (546, 617), (572, 624), (600, 622)], [5, 3.5, 2.5, .5], BLACK, .85)
for x, y, dx, dy, l in ((512, 582, -1, -.35, 20), (522, 577, -1, -.62, 23), (536, 570, -.85, -.9, 21), (553, 563, -.6, -1, 16)):
    n = np.hypot(dx, dy)
    stroke([(x, y), (x + dx / n * l * .55, y + dy / n * l * .42), (x + dx / n * l, y + dy / n * l)], [6, 3.5, .4], BLACK)
# brows: fine, calm, a little proud
stroke([(652, 527), (616, 510), (562, 498), (506, 514)], [5, 8, 6.5, .5], "6f676c")
# nose: a shade under the tip and one light
fill([(712, 716), (728, 738), (716, 748), (700, 746)], "8e8288", .22, both=False)
stroke([(684, 743), (692, 748), (700, 746)], [.5, 4, .5], "7d6467", .85, both=False)
stroke([(708, 747), (716, 748), (722, 742)], [.5, 3, .5], "7d6467", .7, both=False)
stroke([(696, 706), (700, 700), (705, 706)], [.5, 5, .5], "ffffff", .6, both=False)
# lips: closed, soft rose
up = curve([(640, 838), (662, 825), (686, 815), (700, 820)], 40)
line = curve([(640, 838), (668, 840), (700, 843)], 40)
top = np.vstack([up, [[1400 - x, y] for x, y in up[::-1]]])
mid = np.vstack([line, [[1400 - x, y] for x, y in line[::-1]]])
low = curve([(640, 838), (660, 860), (686, 874), (714, 874), (740, 860), (760, 838)], 80)
fill(np.vstack([top, mid[::-1]]), "a5636a", 1, both=False)
fill(np.vstack([mid, low[::-1]]), "c08286", 1, both=False)
stroke([(676, 856), (694, 861), (716, 859)], [.5, 6, .5], "f3d6d3", .85, both=False)
stroke([(640, 837), (668, 841), (700, 845), (732, 841), (760, 837)], [1.5, 4, 4.5, 4, 1.5], "4a2229", 1, both=False)
stroke([(684, 893), (700, 897), (716, 893)], [.5, 4, .5], "a8918d", .7, both=False)
out = np.dstack([cv2.resize(rgb * al[..., None], (N, N), interpolation=cv2.INTER_AREA), cv2.resize(al, (N, N), interpolation=cv2.INTER_AREA)])
out[..., :3] /= np.maximum(out[..., 3:], 1e-4)
cv2.imwrite(sys.argv[1], (np.clip(out[..., [2, 1, 0, 3]], 0, 1) * 255).astype(np.uint8))
