"""Her face brought onto the drawing Pumpkin chose (face 2): places on the plain head are pulled to where the front and the side drawing have them.
All places in pixels of the front drawing (864 x 1152): x 432 = the middle, y 508 = the eyes, PX metres each; z in millimetres before the middle of the eyes."""
import numpy as np
from scipy.interpolate import RBFInterpolator, LinearNDInterpolator
PX = 2.12e-4
SHOW = False
RING = np.array([[0, 0]] + [[r * np.cos(t), r * np.sin(t)] for r in (0.0012, 0.0022) for t in np.linspace(0, 5.5, 8)])
# on the plain head -> in the drawing, new depth (None = as it is); left half, the right one is the mirror image
MIDDLE = [((432, 300), (432, 300), 16.5), ((432, 425), (432, 430), 18.5), ((432, 480), (432, 492), 14.6), ((432, 560), (432, 580), 20.8), ((432, 625), (432, 655), 27.6), ((432, 655), (432, 683), 21.5), ((432, 676), (432, 697), 16.4),
          ((432, 735), (432, 720), 16.8), ((432, 751), (432, 730), 15.4), ((432, 762), (432, 737), 13.2), ((432, 785), (432, 752), 14.4), ((432, 812), (432, 768), 11.0), ((432, 832), (432, 784), 8.0), ((432, 872), (432, 826), 8.2), ((432, 905), (432, 842), 3.0), ((432, 922), (432, 853), -5.0)]
SIDE = [((387, 655), (405, 674), 12.0), ((402, 560), (413, 585), None), ((410, 625), (418, 655), 21.0),                   # nose
        ((357, 757), (364, 731), 0.5), ((395, 757), (398, 734), 10.8), ((395, 790), (398, 755), 9.6), ((395, 738), (404, 721), 13.6), ((395, 870), (402, 824), 4.5),  # mouth, chin
        ((232, 510), (243, 501), 1.0), ((270, 492), (272, 491), 6.5), ((307, 485), (307, 491), 10.0), ((345, 492), (345, 507), 10.8), ((372, 513), (372, 531), 9.5), ((262, 532), (262, 528), 3.5), ((307, 541), (307, 540), 9.0), ((345, 535), (345, 538), 10.2),  # lids
        ((270, 420), (270, 430), 6.0), ((350, 420), (350, 440), 14.0), ((300, 300), (300, 300), None), ((290, 640), (290, 625), -2.0), ((340, 640), (340, 632), 5.0), ((300, 760), (308, 705), -6.0),
        ((215, 440), (222, 440), -13.0), ((210, 570), (222, 565), -13.0)]  # the cheek runs smoothly back
LIDS = [(243, 501, 1.0), (272, 491, 6.5), (307, 491, 10.0), (345, 507, 10.8), (372, 531, 9.5), (262, 528, 3.5), (307, 540, 9.0), (345, 538, 10.2)]
IRIS = (304.4, 507.0)  # its middle, 30 px wide round
UNIT = 0.0235          # metres of one step of the eye's own map (ink_body.gdshader: the iris is 0.272 of it)
# the outline: height on the plain head, (half width, height) in the drawing
RIM = [(600, (238, 585)), (670, (211, 642)), (755, (172, 702)), (820, (138, 752)), (870, (86, 800)), (908, (36, 840))]
JAW = [(600, 0), (650, 205), (680, 195), (700, 186), (720, 174), (737, 160), (755, 141), (775, 116), (795, 92), (815, 68), (832, 46)]  # (height, half width; 0 = as it is)
WIDE = [(508, (264, 508)), (400, (292, 400)), (300, (286, 300)), (200, (240, 195))]


def shape(v, mid, tris, head):
    """v: all corners, tris: triangles of the skin, head: how much a corner belongs to the head (0..1). Returns what is to be added."""
    n = np.zeros_like(v)
    g = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], g)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    u = np.unique(tris)
    p = v[u] - mid
    up = lambda y: (508 - y) * PX
    front = p[(n[u][:, 2] > 0.15) & (p[:, 2] > -0.03) & (p[:, 1] > -0.10) & (np.abs(p[:, 0]) < 0.07)]
    depth = LinearNDInterpolator(front[:, :2], front[:, 2])
    a, b = [], []

    def pair(s, t, z):
        q = np.array([s[0], s[1]], float)
        w = float(depth(q)[0]) if np.isfinite(depth(q)[0]) else 0.0
        if 400 < 508 - s[1] / PX < 546 and abs(s[0]) > 0.009:  # the rim of a lid, not what lies behind it
            w = float(np.nanmax(depth(q + RING)))
        a.append([q[0], q[1], w])
        b.append([t[0], t[1], w if z is None else z / 1000])
        if SHOW:
            print(np.round(s[0] / PX + 432), np.round(508 - s[1] / PX), 'z', round(w * 1000, 1), '->', z)
    for s, t, z in MIDDLE:
        pair((0, up(s[1])), (0, up(t[1])), z)
    for s, t, z in SIDE:
        for m in (1, -1):
            pair((m * (s[0] - 432) * PX, up(s[1])), (m * (t[0] - 432) * PX, up(t[1])), z)
    skull = p[(p[:, 1] > -0.14)]
    for rows, jaw in ((RIM, True), (WIDE, False)):
        for y, (w, to) in rows:
            row = skull[(np.abs(skull[:, 1] - up(y)) < 0.005) & (skull[:, 0] > 0) & (skull[:, 2] > (-0.045 if jaw else -0.075)) & (skull[:, 0] < 0.070)]
            q = row[np.argmax(row[:, 0])]
            for m in (1, -1):
                a.append([m * q[0], q[1], q[2]])
                b.append([m * w * PX, up(to) + (q[1] - up(y)), q[2] - (0.004 if jaw else 0)])
    a += [[0, -0.085, -0.0246], [0.036, -0.083, -0.040], [-0.036, -0.083, -0.040]]
    b += [[0, -0.071, -0.0250], [0.034, -0.080, -0.041], [-0.034, -0.078, -0.042]]
    for q in ((0, 0.089, -0.05), (0, 0.06, -0.14), (0.06, 0.03, -0.11), (-0.06, 0.03, -0.11), (0, -0.05, -0.12), (0, -0.14, -0.03), (0.04, -0.13, -0.05), (-0.04, -0.13, -0.05), (0, -0.13, -0.10), (0, 0.075, 0.0)):
        a.append(q)
        b.append(q)
    a, b = np.array(a, float), np.array(b, float)
    f = RBFInterpolator(a * 20, b - a, kernel="thin_plate_spline", smoothing=0.0004)
    d = np.zeros_like(v)
    w = head * np.clip((v[:, 1] - mid[1] + 0.155) / 0.05, 0, 1)
    on = w > 0
    d[on] = f((v[on] - mid) * 20) * w[on][:, None]
    # the outline from cheek to chin exactly as drawn
    now = v + d - mid
    skin = now[u][(now[u][:, 2] > -0.050) & (np.abs(now[u][:, 0]) < 0.060)]
    ys = up(np.array([q[0] for q in JAW], float))
    have = np.array([np.abs(skin[np.abs(skin[:, 1] - h) < 0.0035][:, 0]).max() for h in ys])
    k = np.array([q[1] for q in JAW]) * PX / have
    k = np.clip(np.where(k == 0, 1, k), 0.74, 1.1)
    k[1:-1] = (k[:-2] + 2 * k[1:-1] + k[2:]) / 4
    if SHOW:
        print("jaw", k.round(3))
    k = np.interp(-now[:, 1], -ys, k, left=1.0, right=k[-1])
    have = np.interp(-now[:, 1], -ys, have)
    far = np.clip(np.abs(now[:, 0]) / have, 0, 1) ** 1.5 * (now[:, 2] > -0.075) * (now[:, 1] > up(862)) * on * (now[:, 1] < ys[0])
    d[:, 0] += now[:, 0] * (k - 1) * far
    ears = np.clip((np.abs(v[:, 0]) - 0.066) / 0.008, 0, 1) * (w > 0)  # the ears lie close, under the hair
    d[:, 0] -= np.sign(v[:, 0]) * ears * (np.abs(v[:, 0]) - 0.066) * 0.6
    return d


def eyes(mid):
    """A drawn eye is no ball: a shallow bowl behind each lid, the iris is painted on it. Returns v, n, f, uv."""
    L = np.array(LIDS, float)
    x, y, z = (L[:, 0] - 432) * PX, (508 - L[:, 1]) * PX, L[:, 2] / 1000
    basis = lambda x, y: np.stack([np.ones_like(x), x, y, x * x], -1)
    k = np.linalg.lstsq(basis(x, y), z, rcond=None)[0]
    gx, gy = np.meshgrid(np.linspace(236, 382, 25), np.linspace(480, 550, 13))
    X, Y = (gx.ravel() - 432) * PX, (508 - gy.ravel()) * PX
    r, c = 13, 25
    i = (np.arange(r - 1)[:, None] * c + np.arange(c - 1)).ravel()
    quad = np.concatenate([np.stack([i, i + c, i + c + 1], 1), np.stack([i, i + c + 1, i + 1], 1)])
    hole = np.array([(246, 499), (262, 494), (285, 490), (307, 491), (329, 498), (348, 509), (366, 529), (357, 535), (333, 540), (307, 542), (281, 538), (262, 526), (251, 513)], float)
    mid_ = hole.mean(0)
    hull = hole + (hole - mid_) / np.linalg.norm(hole - mid_, axis=1, keepdims=True) * 9
    import cv2
    inside = np.array([cv2.pointPolygonTest(np.float32(hull), (float(p), float(q)), False) > 0 for p, q in zip(gx.ravel(), gy.ravel())])
    quad = quad[inside[quad].any(1)]  # only as far as the lids need it
    out = []
    for m in (1, -1):
        v = np.stack([X * m, Y, basis(X, Y) @ k - 0.0014 - 0.007 * np.clip((268 - gx.ravel()) / 30, 0, 1)], 1)
        f = quad if m == 1 else quad[:, ::-1]
        u = np.stack([(gx.ravel() - IRIS[0]) * m, gy.ravel() - IRIS[1]], 1) * PX / UNIT + 0.5
        g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        if g[:, 2].mean() < 0:
            f = f[:, ::-1]
        out.append({"v": v + mid, "n": np.tile([0.0, 0.0, 1.0], (len(v), 1)), "f": f, "uv": u, "uv2": flat(v + mid, mid), "col": np.tile([1, .5, 0, 4.0], (len(v), 1))})
    return out


def flat(v, mid):
    """The map of her face: seen straight from the front, 500 px of the drawing to one side."""
    u = np.stack([((v[:, 0] - mid[0]) / PX + 250) / 500, (508 - (v[:, 1] - mid[1]) / PX - 340) / 500], 1)
    u[v[:, 2] < mid[2] - 0.045, 0] = np.where(v[v[:, 2] < mid[2] - 0.045, 0] > 0, 1.4, -0.4)  # nothing is drawn on the back of her head
    return u


LINE = [(363, 728), (379, 732), (395, 733), (411, 733.5), (419, 734), (427, 736), (432, 737), (443, 734), (459, 733), (475, 732), (491, 731), (499, 729)]  # where her lips meet in the drawing


def mouth(v, f, open_, uv, mid):
    """Her lips part exactly on the drawn line. open_ = the way each point goes when she shouts. Returns the corrected map and how far a point lies inside the mouth (0..1), and which of them are its walls."""
    import cv2
    x, y = (v[:, 0] - mid[0]) / PX + 432, 508 - (v[:, 1] - mid[1]) / PX
    near = (np.abs(x - 432) < 130) & (np.abs(y - 738) < 60) & (v[:, 2] > mid[2] - 0.045)
    deep = np.full((560, 1120), -9.0)
    T = f[near[f].all(1)]
    bary = np.array([(a, b, 1 - a - b) for a in np.linspace(0, 1, 26) for b in np.linspace(0, 1, 26) if a + b <= 1.0001])
    at = lambda p: (np.clip((p[..., 1] - 668) * 4, 0, 559).astype(int), np.clip((p[..., 0] - 292) * 4, 0, 1119).astype(int))
    q = np.einsum("bk,tkj->tbj", bary, np.stack([x, y, v[:, 2]], 1)[T]).reshape(-1, 3)
    np.maximum.at(deep, at(q), q[:, 2])
    deep = cv2.dilate(deep, np.ones((3, 3)))
    i = np.where(near)[0]
    back = deep[at(np.stack([x[i], y[i]], 1))] - v[i, 2]
    inside = np.zeros(len(v))
    inside[i] = np.clip((back - 0.0006) / 0.0008, 0, 1)
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    e = f[(inside[f] > 0).all(1)]  # one room behind the lips, not the underside of the jaw
    e = np.concatenate([e[:, :2], e[:, 1:]])
    _, room = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(v),) * 2), directed=False)
    c = i[(inside[i] > 0) & (np.abs(x[i] - 432) < 30) & (np.abs(y[i] - 738) < 12)]
    inside *= room == np.bincount(room[c]).argmax()
    wall = np.zeros(len(v))
    wall[i] = np.clip((back - 0.004) / 0.008, 0, 1)
    wall *= inside > 0
    down = -open_[:, 1]
    i = i[inside[i] == 0]
    half = down[i].max() * 0.35
    gx = np.array([p[0] for p in LINE], float)
    seam = []
    for c in gx:
        j = i[np.abs(x[i] - c) < 7]
        low, high = j[down[j] > half], j[down[j] <= half]
        low = low[np.abs(y[low] - 738) < 30]
        seam.append((y[low].min() + y[high][y[high] < y[low].min() + 1].max()) / 2 if len(low) else np.nan)
    seam = np.array(seam)
    if SHOW:
        print("lips meet at", seam.round(1))
    ok = ~np.isnan(seam)
    seam = np.interp(gx, gx[ok], seam[ok])
    want = np.array([p[1] for p in LINE], float)
    s, w = np.interp(x, gx, seam), np.interp(x, gx, want)
    fall = np.exp(-((y - s) / 26) ** 2) * np.clip((112 - np.abs(x - 432)) / 40, 0, 1) * near
    new = y + (w - s) * fall
    lower = down > half
    lips = (np.abs(x - 432) < 68) & near & (np.abs(y - s) < 20)
    new = np.where(lips & lower, np.maximum(new, w + 0.6), np.where(lips, np.minimum(new, w + 0.4), new))
    uv = uv.copy()
    uv[:, 1] = np.where(near, (new - 340) / 500, uv[:, 1])
    return uv, inside, wall
