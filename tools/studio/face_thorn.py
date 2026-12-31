"""Paints her face on the flat map (thorn.py face_uv): lashes, smudged ink round the eyes, lips, a crack. Coordinates of a 1400 sheet."""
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


# shade under the fringe and beside the cheeks
y, x = np.mgrid[0:N * K, 0:N * K].astype(np.float32) / Z
lay(np.clip((640 - y) / 190, 0, 1) ** 1.2 * 255, "3c3a42", .62)
lay(np.clip((np.abs(x - 700) - 185) / 150, 0, 1) * 255, "35333b", .75)
smoke(583, 592, 125, 78, "1c191f", .95)
smoke(570, 660, 60, 120, "2a262d", .55)
# two clean lines of ink run down, each its own way
stroke([(560, 612), (556, 660), (565, 716), (558, 770), (562, 812)], [9, 7, 4, 5, 1], BLACK, 1, both=False)
stroke([(596, 618), (600, 652), (597, 690)], [6, 4, 1], BLACK, .95, both=False)
stroke([(812, 616), (818, 672), (806, 730), (812, 790), (790, 836), (774, 838)], [10, 8, 6, 8, 5, 2], BLACK, 1, both=False)
stroke([(846, 612), (854, 660), (848, 712)], [6, 4, 1], BLACK, .95, both=False)
# lids and lashes
stroke([(645, 600), (622, 573), (586, 561), (548, 569), (524, 589), (497, 577)], [4, 13, 17, 18, 15, 1], BLACK)
stroke([(640, 575), (600, 545), (556, 547), (522, 566)], [1, 4, 5, 2], BLACK, .9)
stroke([(524, 592), (552, 616), (590, 621), (630, 606)], [8, 6, 4, 1], BLACK)
for x, y, dx, dy, l in ((530, 583, -1, -.75, 24), (541, 573, -.8, -.95, 21), (556, 566, -.55, -1, 17), (536, 606, -.8, .8, 13), (551, 615, -.45, 1, 12), (568, 619, -.25, 1, 10)):
    n = np.hypot(dx, dy)
    stroke([(x, y), (x + dx / n * l * .55, y + dy / n * l * .4), (x + dx / n * l, y + dy / n * l * 0.95)], [7, 4, .5], BLACK)
# brows: thin, calm, a little cruel
stroke([(660, 536), (618, 513), (560, 501), (500, 519)], [3, 11, 9, 1], "2c292e")
# nose
stroke([(681, 741), (688, 734), (696, 739)], [1, 6, 1], "2a1c20")
stroke([(660, 700), (657, 722), (664, 742)], [1, 3, 1], "6c5a5b", .8)
stroke([(692, 700), (700, 696), (708, 700)], [1, 5, 1], "ffffff", .7, both=False)
# lips
up = curve([(628, 837), (655, 822), (684, 807), (700, 813)], 40)
line = curve([(628, 837), (664, 839), (700, 842)], 40)
top = np.vstack([up, [[1400 - x, y] for x, y in up[::-1]]])
mid = np.vstack([line, [[1400 - x, y] for x, y in line[::-1]]])
low = curve([(628, 837), (650, 866), (684, 886), (716, 886), (750, 866), (772, 837)], 80)
fill(np.vstack([top, mid[::-1]]), "2b2228", 1, both=False)
fill(np.vstack([mid, low[::-1]]), "6d5a60", 1, both=False)
stroke([(664, 858), (690, 866), (722, 864)], [1, 9, 1], "b9a9aa", .9, both=False)
stroke([(628, 836), (664, 840), (700, 844), (736, 840), (772, 836)], [3, 8, 7, 8, 3], BLACK, 1, both=False)
stroke([(676, 906), (700, 911), (724, 906)], [1, 5, 1], "8a7672", .8, both=False)
# one crack from the cheek to the jaw, like a fine branch
stroke([(812, 742), (846, 762), (862, 800), (900, 826), (916, 872)], [6, 8, 6, 5, 1], BLACK, 1, both=False)
stroke([(862, 800), (850, 842), (858, 890)], [5, 4, 1], BLACK, 1, both=False)
stroke([(846, 762), (884, 748), (908, 716)], [5, 4, 1], BLACK, 1, both=False)
out = np.dstack([cv2.resize(rgb * al[..., None], (N, N), interpolation=cv2.INTER_AREA), cv2.resize(al, (N, N), interpolation=cv2.INTER_AREA)])
out[..., :3] /= np.maximum(out[..., 3:], 1e-4)
cv2.imwrite(sys.argv[1], (np.clip(out[..., [2, 1, 0, 3]], 0, 1) * 255).astype(np.uint8))
