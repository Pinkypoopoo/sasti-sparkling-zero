"""The pale swordswoman in thorn armour. python thorn.py <out> ; own design: face, plates and sword are made here."""
import sys, os
import numpy as np
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import body, sculpt as S, forge, rags, face_form
from out import Writer, box_uv, weld

Y = "macrodetails/"
SHAPE = {Y + "caucasian-female-young": .5, Y + "asian-female-young": .5, Y + "universal-female-young-averagemuscle-averageweight": .55, Y + "universal-female-young-maxmuscle-averageweight": .45,
         Y + "proportions/female-young-averagemuscle-averageweight-idealproportions": 1, "macrodetails/../breast/female-young-averagemuscle-averageweight-maxcup-averagefirmness": .55, "breast/breast-volume-vert-up": .25, "hip/hip-scale-horiz-incr": .25, "torso/measure-waist-circ-decr": .9,
         "nose/nose-scale-horiz-decr": .6, "nose/nose-scale-vert-decr": .3, "nose/nose-scale-depth-decr": .55, "nose/nose-volume-decr": .5, "nose/nose-point-width-decr": .5, "nose/nose-nostrils-width-decr": .6, "nose/nose-hump-decr": .4, "nose/nose-point-up": .3,
         "chin/chin-width-decr": .8, "chin/chin-triangle": .5, "head/head-fat-decr": .2, "head/head-invertedtriangular": .4, "cheek/l-cheek-bones-incr": .3, "cheek/l-cheek-volume-decr": .2,
         "mouth/mouth-lowerlip-volume-incr": .2, "mouth/mouth-upperlip-volume-incr": .15, "mouth/mouth-scale-horiz-decr": .55, "mouth/mouth-scale-depth-decr": .5, "mouth/mouth-angles-up": .55, "mouth/mouth-scale-vert-incr": .25, "chin/chin-height-decr": .35, "chin/chin-jaw-drop-decr": .4, "eyes/l-eye-corner2-up": .7, "neck/neck-scale-horiz-decr": .5, "ears/l-ear-scale-decr": .6}


def eyes_wide(v, joint, names):
    v = v.copy()
    for s in "lr":
        c = v[sorted(names["helper-%s-eye" % s])].mean(0)
        d = np.linalg.norm((v - c) * [1, 1.15, .7], axis=1)
        f = 1 - np.clip((d - .013) / .026, 0, 1)
        f = f * f * (3 - 2 * f)
        v += f[:, None] * (v - c) * np.array([.42, .60, 0])
    return v


def expression(name):
    e = "expression/units/caucasian/"
    return {"blink": {e + "eye-left-closure": 1, e + "eye-right-closure": 1}, "shout": {e + "mouth-open": .72, e + "eyebrows-left-down": .8, e + "eyebrows-right-down": .8, e + "nose-compression": .5},
            "pain": {e + "eye-left-slit": .55, e + "eye-right-slit": .55, e + "mouth-depression": .9, e + "mouth-open": .16, e + "eyebrows-left-down": .9, e + "eyebrows-right-down": .9, e + "nose-compression": .8}}[name]


class Body:
    """The skin once refined, and how far any point is from it."""
    def __init__(self, shape, skel, face=None, plain=False, drawn=False, **kw):
        b = body.make(shape, skel, face=face, **kw)
        plain_v = b["v"].copy()
        self.raw = b
        keep = b["part"] == "body"
        q = b["quads"][keep]
        used = np.unique(q)
        new = np.full(len(b["v"]), -1)
        new[used] = np.arange(len(used))
        self.used = used
        self.q1 = new[q]
        self.shapes = {}
        for e in ("blink", "shout", "pain"):
            self.shapes[e] = body.make({**shape, **expression(e)}, skel, face=face, **kw)["v"][used] - plain_v[used]
        if drawn:
            at = lambda s: b["v"][np.unique(b["quads"][b["part"] == "helper-%s-eye" % s])].mean(0)
            self.mid = (at("l") + at("r")) / 2
            T = body.split(b["quads"][keep])
            c = b["v"][T].mean(1)
            b["v"] = b["v"] + face_form.shape(b["v"], self.mid, T[(c[:, 1] > 1.42) & (np.abs(c[:, 0]) < 0.25)], (b["v"][:, 1] > 1.42) * 1.0)
        names = list(self.shapes)
        self.q, (self.v, self.W, *d) = S.subdivide(self.q1, [b["v"][used], b["W"][used]] + [self.shapes[k] for k in names])
        self.shapes = dict(zip(names, d))
        self.f = body.split(self.q)
        self.n = body.normals(self.v, self.f)
        if not plain:
            self.dress()
        self.n = body.normals(self.v, self.f)
        self.tree = cKDTree(self.v)
        self.other = {s: [i for i, n in enumerate(skel.names) if s * skel.at[i][0] < -0.01] for s in (1, -1)}

    def dress(self):
        """What only she has: a smooth breastplate form, strong round thighs."""
        from scipy.sparse import coo_matrix
        e = np.concatenate([self.f[:, [0, 1]], self.f[:, [1, 2]], self.f[:, [2, 0]]])
        A = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(self.v),) * 2).tocsr()
        A = ((A + A.T) > 0).astype(float)
        deg = np.asarray(A.sum(1)).ravel()
        plate = (np.clip((self.v[:, 2] - 0.02) / 0.03, 0, 1) * np.clip((self.v[:, 1] - 1.10) / 0.04, 0, 1) * np.clip((1.39 - self.v[:, 1]) / 0.03, 0, 1) * (np.abs(self.v[:, 0]) < 0.17))[:, None]
        for _ in range(45):  # a breastplate is hammered round, no body shows through it
            self.v = self.v + (A @ self.v / deg[:, None] - self.v) * plate * 0.6
        self.v = self.v + self.n * 0.006 * plate
        y = self.v[:, 1]  # strong round thighs
        full = np.exp(-((y - 0.82) / 0.085) ** 2) * (np.abs(self.v[:, 0]) < 0.24) * np.clip(np.abs(self.v[:, 0]) / 0.05, 0, 1)
        self.v = self.v + self.n * [1, 0, 1] * (0.011 * full)[:, None]

    def dist(self, p, side=0):
        s = p.shape[:-1]
        p = p.reshape(-1, 3)
        if side:  # the inside of a thigh must not feel the other one
            own = np.where((self.v[:, 0] * side > -0.004) & (self.W[:, self.other[side]].sum(1) < 0.1))[0]
            d, i = cKDTree(self.v[own]).query(p, k=3, distance_upper_bound=0.12)
            i = own[np.minimum(i, len(own) - 1)]
        else:
            d, i = self.tree.query(p, k=3, distance_upper_bound=0.12)
            i = np.minimum(i, len(self.v) - 1)
        w = 1 / (d + 1e-4)
        w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
        out = (np.einsum("nkj,nkj->nk", p[:, None] - self.v[i], self.n[i]) * w).sum(1)
        out[~np.isfinite(d[:, 0])] = 0.12
        far = d[:, 0] > 0.03
        out[far] = np.where(out[far] > 0, d[far, 0], -d[far, 0])
        return np.nan_to_num(out, nan=0.12).reshape(s)

    def weights(self, p, k=6, side=0):
        if side:  # a limb asks only its own side of the skin
            own = np.where((self.v[:, 0] * side > 0.004) & (self.W[:, self.other[side]].sum(1) < 0.1))[0]
            d, i = cKDTree(self.v[own]).query(p, k=k)
            i = own[i]
        else:
            d, i = self.tree.query(p, k=k)
        w = 1 / (d + 0.004) ** 2
        w /= w.sum(1, keepdims=True)
        return (self.W[i] * w[..., None]).sum(1)


def only(W, sk, side):
    """A limb never listens to the bones of the other side."""
    W = W.copy()
    for i, n in enumerate(sk.names):
        if side * sk.at[i][0] < -0.01 and n not in ("Hips", "Spine", "Chest", "ChestLow", "Neck", "Head"):
            W[:, i] = 0
    W[W.sum(1) < 0.05, sk.index["Hips" if sk.names else 0]] = 1
    return W


def rigid(skel, m, bone):
    W = np.zeros((len(m["v"]), len(skel.names)))
    W[:, skel.index[bone]] = 1
    return W


def colours(m, kind=0.0, mark=None):
    """r = open to the light, g = edge, b = free mark, a = kind"""
    n = len(m["v"])
    m["col"] = np.stack([m["ao"], m["edge"], np.zeros(n) if mark is None else mark, np.full(n, kind)], 1)
    return m


def lames(s, angle, p, wide, high, seed):
    """Plates laid over each other along a limb, torn along their edge."""
    j = s / wide + 0.35 * S.noise(np.stack([angle * 0.6, s * 0, s * 0], -1), 1.7, seed) + 0.25 * S.noise(p, 22, seed + 1)
    return high * (j - np.floor(j)) ** 1.6


def arm(B, sk, side, rng):
    a = side > 0
    lo = (0.10, 1.33, -0.12) if a else (-0.78, 1.33, -0.12)
    hi = (0.78, 1.56, 0.14) if a else (-0.10, 1.56, 0.14)
    F = S.Field(lo, hi, 0.0028)
    d = B.dist(F.p)
    s = np.abs(F.p[..., 0])
    ang = np.arctan2(F.p[..., 1] - 1.455, F.p[..., 2])
    hand = np.clip((s - 0.585) / 0.03, 0, 1)
    fore = np.clip((s - 0.34) / 0.06, 0, 1) * (1 - hand)
    thick = 0.002 + 0.003 * fore + lames(s, ang, F.p, 0.052, 0.0095, 3 + a) * (1 - hand) + hand * (-0.0015 + lames(s, ang, F.p, 0.022, 0.0035, 9))
    F.d = np.maximum(d - thick, 0.128 - s)
    F.gnarl(0.0034, 46, 5 + a, (0.45, 1, 1))
    # thorns: rows along the outside, long ones at the elbow
    for x in np.arange(0.17, 0.57, 0.030):
        for th in (1.9, 2.75, 1.05):
            if rng.random() < 0.25:
                continue
            t = th + rng.normal(0, 0.25)
            way = np.array([side * 0.75, np.sin(t), np.cos(t) * -1.0])
            c = np.array([side * x, 1.452, 0.0])
            r = 0.036 + 0.012 * (x > 0.38)
            F.spike(c + way * [0, r, r], way, rng.uniform(0.028, 0.062) * (1.35 if 0.34 < x < 0.42 else 1), 0.0075, (side * 0.35, 0.1, 0))
    F.spike((side * 0.365, 1.45, -0.035), (side * -0.25, 0.1, -1), 0.13, 0.014, (0, 0.35, 0))
    F.spike((side * 0.40, 1.47, -0.03), (side * -0.1, 0.5, -1), 0.09, 0.011, (0, 0.35, 0))
    pre = "Left" if a else "Right"
    for fg in ("Index", "Middle", "Ring", "Little", "Thumb"):  # claws
        e = sk["J_Bip_%s_%s3_end" % ("L" if a else "R", fg)]
        d0 = e - sk[pre + fg + "Distal"]
        F.spike(e - d0 * 0.55, d0, 0.045, 0.0072, (0, -0.35, 0), k=0.003)
    m = F.mesh(13000)
    return colours(m), only(B.weights(m["v"], side=side), sk, side)


def trunk(B, sk, rng):
    F = S.Field((-0.21, 0.86, -0.20), (0.21, 1.50, 0.21), 0.0032)
    p = F.p
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    d = B.dist(p)
    ax = np.abs(x)
    ang = np.arctan2(x, z)
    rib = np.clip((1.31 - y) / 0.03, 0, 1) * np.clip((y - 1.10) / 0.03, 0, 1)
    sweep = y + ax * 0.55 * np.sign(z + 0.02)
    thick = 0.004 + rib * lames(sweep, ang, p, 0.034, 0.0075, 21) + np.clip((y - 1.31) / 0.02, 0, 1) * (0.005 + lames(-sweep, ang, p, 0.110, 0.006, 22))
    thick += np.clip((1.10 - y) / 0.03, 0, 1) * (0.004 + lames(-y, ang, p, 0.05, 0.013, 23))
    neck = 1.402 + 0.55 * np.maximum(ax - 0.035, 0) + np.where(z < 0, 0.06, 0)  # open at the collarbones
    low = 0.915 + 0.62 * np.maximum(ax - 0.015, 0) * (1 + 0.0 * z)  # cut high at the hips, closed below
    F.d = np.maximum(np.maximum(d - thick, y - neck), low - y)
    F.d = np.maximum(F.d, ax - 0.175)
    F.gnarl(0.0030, 34, 31, (1, 0.6, 1))
    # collar of thorns and a keel down the breastbone
    for i, a in enumerate(np.linspace(-2.6, 2.6, 15)):
        if abs(a) < 3:
            continue
        c = np.array([np.sin(a) * 0.105, 1.435 + 0.035 * (abs(a) > 1.6), np.cos(a) * 0.085 - 0.012])
        F.spike(c, (np.sin(a), 0.7 + 0.5 * (abs(a) > 1.4), np.cos(a) * 0.9), rng.uniform(0.03, 0.06), 0.008, (0, 0.5, 0))
    for yy in np.arange(1.14, 1.34, 0.036):
        for sx in (-1, 1):
            F.spike((sx * 0.115, yy, 0.03), (sx * 1.0, 0.45, 0.1), rng.uniform(0.02, 0.045), 0.007, (0, 0.4, 0))
    for yy in np.arange(1.12, 1.46, 0.042):  # along the spine
        F.spike((0, yy, -0.10 if yy > 1.2 else -0.075), (0, 0.55, -1), 0.05 + 0.05 * (yy > 1.33), 0.010, (0, 0.5, 0))
    m = F.mesh(17000)
    W = B.weights(m["v"])
    far = np.clip((np.abs(m["v"][:, 0]) - 0.045) / 0.07, 0, 1) * 0.55  # the belt stays with the hips, only its sides go with a thigh
    for n in ("Hip_L", "Hip_R", "Knee_L", "Knee_R"):
        i = sk.index[n]
        W[:, sk.index["Hips"]] += W[:, i] * (1 - far)
        W[:, i] *= far
    return colours(m), W


def pauldron(sk, side, rng):
    """Left: a horned skull. Right: a crown of blades."""
    c = np.array([side * 0.165, 1.500, -0.005])
    F = S.Field(c - 0.21, c + [0.21, 0.27, 0.21], 0.0034)
    p = F.p - c
    q = p * [side, 1, 1]
    if side > 0:  # a dead beast looks ahead over her arm: long brow, deep sockets, a snout, a row of fangs
        q = q / 1.16
        m = q * [1, 1, 1] - [0.030, 0, 0]  # its own middle
        mx = np.abs(m[..., 0])
        sq = np.stack([mx, m[..., 1], m[..., 2]], -1)
        out = S.ball(m, (-0.010, 0.012, -0.020), (0.090, 0.066, 0.092))
        out = S.smin(out, S.cone(m, (0, -0.002, 0.040), (0, -0.034, 0.128), 0.046, 0.026), 0.022)          # snout
        out = S.smin(out, S.cone(sq, (0.012, 0.030, 0.098), (0.074, 0.040, 0.030), 0.010, 0.017), 0.008)     # brows, drawn down to the nose
        out = S.smin(out, S.cone(sq, (0.026, -0.034, 0.098), (0.076, -0.022, 0.012), 0.010, 0.014), 0.009)   # cheekbone
        out = S.smin(out, S.cone(sq, (0.072, -0.022, 0.012), (0.066, -0.080, 0.000), 0.014, 0.009), 0.010)   # hinge of the jaw
        F.d = out * 1.16
        F.carve(S.ball(sq, (0.043, 0.006, 0.074), (0.025, 0.018, 0.040)) * 1.16, 0.004)
        F.carve(S.ball(sq, (0.010, -0.016, 0.138), (0.0065, 0.013, 0.020)) * 1.16, 0.003)
        F.carve(S.ball(sq, (0.050, -0.060, 0.045), (0.022, 0.026, 0.040)) * 1.16, 0.005)
        F.gnarl(0.0030, 30, 41)
        for i, a in enumerate(np.linspace(-1.35, 1.35, 13)):  # fangs along the gum
            g = np.array([0.030 + 0.044 * np.sin(a), -0.046 + 0.006 * abs(a), 0.052 + 0.078 * np.cos(a)]) * 1.16
            F.spike(c + g * [side, 1, 1], (0.25 * np.sin(a) * side, -1, 0.16 * np.cos(a)), 0.030 + 0.026 * (i in (3, 9)) + 0.010 * (i % 2), 0.0085, (0, 0, -0.12), k=0.004)
        horns = [((0.045, 0.060, 0.030), (0.45, 1, 0.1), 0.17, 0.020, (0.1, 0.5, -0.1)), ((0.085, 0.030, 0.000), (1, 0.75, 0.0), 0.15, 0.019, (0, 0.6, -0.1)),
                 ((0.000, 0.070, -0.010), (0.0, 1, -0.1), 0.13, 0.017, (0.25, 0.2, -0.2)), ((0.095, -0.010, -0.040), (1, 0.25, -0.4), 0.12, 0.016, (0, 0.5, 0)),
                 ((0.040, 0.055, -0.060), (0.4, 0.9, -0.8), 0.13, 0.016, (0, 0.3, 0)), ((0.090, 0.000, 0.050), (1, 0.2, 0.5), 0.08, 0.012, (0, 0.6, 0)), ((0.030, 0.045, 0.080), (0.1, 0.8, 0.9), 0.06, 0.010, (0, 0.7, 0))]
    else:
        F.d = np.minimum.reduce([np.maximum(S.ball(q, (0.012 + 0.030 * i, 0.004 - 0.030 * i, 0), (0.088 - 0.004 * i, 0.066, 0.084 - 0.005 * i)), -(q[..., 0] * 0.7 + q[..., 1] + 0.004 * i) - 0.012) for i in range(3)])
        F.gnarl(0.0052, 32, 43, (0.7, 1, 1))
        horns = [((0.040 + 0.028 * i, 0.055 - 0.022 * i, 0.05 * np.cos(a)), (0.6 + 0.25 * i, 1 - 0.25 * i, 0.55 * np.cos(a)), 0.12 - 0.022 * i, 0.0135, (0.1, 0.5, 0)) for i in range(3) for a in (0.3, 1.57, 2.8)]
    for at, way, long, r, bend in horns:
        F.spike(c + np.array(at) * [side, 1, 1], np.array(way) * [side, 1, 1], long, r, np.array(bend) * [side, 1, 1], k=0.014)
    for _ in range(26):
        w = rng.normal(0, 1, 3)
        w /= np.linalg.norm(w)
        if w[1] < 0.0 or w[2] > 0.72 and side > 0:
            continue
        F.spike(c + w * [0.092, 0.068, 0.085], w + [0, 0.35, 0], rng.uniform(0.018, 0.045), 0.0065, (0, 0.5, 0))
    m = F.mesh(11000)
    W = np.zeros((len(m["v"]), len(sk.names)))
    W[:, sk.index["Arm_R" if side > 0 else "Arm_L"]] = 0.62
    W[:, sk.index["LeftShoulder" if side > 0 else "RightShoulder"]] = 0.38
    return colours(m), W


def leg(B, sk, side, rng):
    lo, hi = (min(side * -0.02, side * 0.24), -0.005, -0.16), (max(side * -0.02, side * 0.24), 1.02, 0.21)
    F = S.Field(lo, hi, 0.0033)
    p = F.p
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    d = B.dist(p, side)
    cx = np.interp(y, [0.1, 0.6, 1.0], [0.04, 0.053, 0.075]) * side
    ang = np.arctan2(z + 0.005, (x - cx) * side)
    # shin and foot: plates; thigh: a net of black sinew over bare skin
    thick = 0.003 + lames(-y, ang, p, 0.070, 0.0095, 51) * np.clip((y - 0.11) / 0.05, 0, 1) + lames(z, ang, p, 0.035, 0.007, 52) * np.clip((0.12 - y) / 0.04, 0, 1)
    top = 0.665 + 0.035 * np.sin(ang) + 0.02 * S.noise(p, 20, 53)
    plate = np.maximum(d - thick, y - top)
    cells = S.Cells((-0.25, 0.5, -0.2), (0.25, 1.1, 0.25), 0.053, 4)
    q = p + 0.010 * np.stack([S.noise(p, 25, 61), S.noise(p, 25, 62), S.noise(p, 25, 63)], -1)
    near = np.abs(d) < 0.02
    wall = np.full(d.shape, 0.05)
    wall[near] = cells.wall(q[near] * [-side, 0.72, 1])
    h = np.clip(np.abs(y - 0.81) / 0.17, 0, 1)
    outer = np.clip(np.cos(ang) * 0.5 + 0.2, 0, 1)
    w = 0.0030 + 0.0036 * h ** 3
    net = np.maximum(d - 0.0070 * np.clip(1.25 - wall / np.maximum(w, 1e-4), 0, 1.0), (wall - w) * 0.8)
    F.d = S.smin(plate, net, 0.006)
    inner = np.maximum(0.0, 0.0)
    F.d = np.maximum(F.d, y - 1.0 + inner)
    F.d = np.maximum(F.d, np.where(y > 0.93, 0.004, -0.014) - x * side)
    F.gnarl(0.0026, 38, 55, (1, 0.45, 1))
    knee = np.array([side * 0.052, 0.625, 0.045])
    F.spike(knee, (side * 0.1, 0.55, 1), 0.12, 0.024, (0, 0.6, 0), k=0.02)
    F.spike(knee + [side * 0.035, 0.0, -0.01], (side * 0.8, 0.5, 0.7), 0.085, 0.015, (0, 0.6, 0), k=0.012)
    F.spike(knee + [side * 0.0, -0.05, 0.005], (0, 0.2, 1), 0.06, 0.013, (0, 0.7, 0), k=0.012)
    for yy in np.arange(0.16, 0.58, 0.040):
        for a in (0.2, 0.95, -0.7, -1.4):
            if rng.random() < 0.35:
                continue
            t = a + rng.normal(0, 0.15)
            r = np.interp(yy, [0.12, 0.35, 0.6], [0.034, 0.052, 0.050])
            way = np.array([side * np.cos(t), 0.55, np.sin(t)])
            c = np.array([side * np.interp(yy, [0.1, 0.6], [0.04, 0.053]), yy, np.interp(yy, [0.12, 0.4, 0.6], [-0.03, -0.018, -0.005])])
            F.spike(c + way * [r, 0, r], way, rng.uniform(0.025, 0.06), 0.0078, (0, 0.5, 0))
    toe = np.array([side * 0.045, 0.030, 0.13])
    F.d = S.smin(F.d, S.ball(p, (side * 0.045, 0.034, 0.085), (0.036, 0.030, 0.075)), 0.02)
    F.spike(toe - [0, 0.002, 0.01], (side * 0.05, 0.03, 1), 0.10, 0.021, (0, 0.10, 0), k=0.03)
    F.spike((side * 0.04, 0.07, -0.075), (0, 0.35, -1), 0.09, 0.013, (0, 0.4, 0), k=0.012)
    m = F.mesh(18000)
    return colours(m), only(B.weights(m["v"], side=side), sk, side)


def hips(sk, rng):
    """Thorny leaves round the hips, each swings with one of the coat's joints."""
    out = []
    for name in ("Ba", "Bb", "Bc", "La", "Lb", "Ra", "Rb"):
        if name == "Ra":
            name = "Rc"
        a, b = sk["CoatSkirt_%s_0" % name], sk["CoatSkirt_%s_1" % name]
        way = (b - a) / np.linalg.norm(b - a)
        o = np.array([a[0], 0, a[2]])
        o /= np.linalg.norm(o)
        side = np.cross(way, o)
        side /= np.linalg.norm(side)
        o = np.cross(side, way)
        for layer in range(2):
            long = (0.27 if name[0] == "B" else 0.19) - 0.08 * layer
            c = a * [0.80, 1, 0.80] + o * (0.004 + 0.018 * layer) + way * (-0.02 + 0.03 * layer)
            corners = np.array([c + side * i * 0.12 + way * j + o * k for i in (-1, 1) for j in (-0.05, long + 0.12) for k in (-0.07, 0.12)])
            F = S.Field(corners.min(0), corners.max(0), 0.0036)
            p = F.p - c
            s, t, h = p @ side, p @ way / long, p @ o
            w = 0.064 * np.clip(1 - np.maximum(t, 0) ** 1.7, 0, 1) * np.clip(0.55 + (t + 0.06) * 2.2, 0, 1) + 0.006 * S.noise(F.p, 45, 71)
            bulge = 0.030 * (1 - (s / 0.07) ** 2) + 0.030 * np.maximum(t, 0) ** 2 + 0.008 * np.exp(-(s / 0.006) ** 2)
            F.d = np.maximum(np.maximum(np.abs(h - bulge) - 0.0045, np.abs(s) - w), np.maximum(-t - 0.06, t - 1) * long) * 0.75
            F.gnarl(0.0042, 36, 73 + layer)
            for k in range(7):
                tt = 0.12 + 0.13 * k
                sg = -1 if k % 2 else 1
                ww = 0.058 * (1 - tt ** 1.7)
                F.spike(c + side * sg * ww + way * tt * long + o * (0.018 + 0.03 * tt * tt), side * sg + way * 0.8 + o * 0.25, rng.uniform(0.025, 0.055), 0.0075, way * 0.3)
            F.spike(c + way * long * 0.88 + o * 0.05, way + o * 0.15, 0.09, 0.010, o * 0.2)
            m = colours(F.mesh(2600))
            W = np.zeros((len(m["v"]), len(sk.names)))
            f = np.clip((m["v"] - a) @ way / np.linalg.norm(b - a), 0, 1)
            W[:, sk.index["Hips"]] = 0.35 * (1 - f)
            W[:, sk.index["CoatSkirt_%s_0" % name]] = 1 - 0.35 * (1 - f)
            out.append((m, W))
    return out


def skirt(sk, rng):
    """Torn cloth behind and at the sides."""
    order = ["Rb", "Rc", "Ba", "Bb", "Bc", "La", "Lb"]
    out = []
    cols, rows = 60, 22
    top = np.array([sk["CoatSkirt_%s_0" % n] for n in order])
    mid = np.array([sk["CoatSkirt_%s_1" % n] for n in order])
    low = np.array([sk["CoatSkirt_%s_2" % n] for n in order])
    u = np.linspace(0, 6, cols)
    cat = lambda a, t: np.stack([np.interp(t, range(7), a[:, k]) for k in range(3)], -1)
    v, uv, W, tear = [], [], [], []
    for r in range(rows):
        t = r / (rows - 1) * 2.55
        for i, x in enumerate(u):
            A, M, L = cat(top, x), cat(mid, x), cat(low, x)
            q = A + (M - A) * min(t, 1) + (L - M) * np.clip(t - 1, 0, 9)
            o = q * [1, 0, 1]
            o /= np.linalg.norm(o) + 1e-9
            q = q + o * (0.010 + 0.017 * np.sin(x * 7.0) * min(t, 1.4))
            v.append(q)
            uv.append((x / 6, t / 2.55))
            w = np.zeros(len(sk.names))
            j, f = min(int(x), 5), x - min(int(x), 5)
            for n, g in ((order[j], 1 - f), (order[j + 1], f)):
                k = min(t, 2.0)
                a = min(int(k), 1)
                w[sk.index["CoatSkirt_%s_%d" % (n, a)]] += g * (1 - (k - a))
                w[sk.index["CoatSkirt_%s_%d" % (n, a + 1)]] += g * (k - a)
            W.append(w)
    f = []
    for r in range(rows - 1):
        for i in range(cols - 1):
            a = r * cols + i
            f += [[a, a + 1, a + cols + 1], [a, a + cols + 1, a + cols]]
    v, f = np.array(v), np.array(f)
    n = body.normals(v, f)
    if (n * v * [1, 0, 1]).sum(1).mean() < 0:
        f, n = f[:, ::-1], -n
    m = {"v": v, "f": f, "n": n, "uv": np.array(uv), "ao": np.ones(len(v)), "edge": np.full(len(v), 0.5)}
    return colours(m, 2.0), np.array(W)


BLADE_AT = np.array([-0.665, 1.425, 0.03])


def blade_w(m, sk):
    W = np.zeros((len(m["v"]), len(sk.names)))
    W[:, sk.index["Blade"]] = 1
    return W


CHAINS, JOINTS = 9, 6


def hair_bones(sk):
    """Nine chains of six joints hang from the head."""
    head = sk["Head"]
    out = []
    for c in range(CHAINS):
        a = np.radians([-62, 62, -88, 88, -120, 120, -152, 152, 180][c])
        for j in range(JOINTS):
            r = 0.086 + (0.030 if j else 0)
            y = head[1] + 0.055 - j * 0.115
            out.append({"name": "Lock_%d_%d" % (c, j), "parent": "Head" if j == 0 else "Lock_%d_%d" % (c, j - 1), "at": [float(np.sin(a) * r), float(y), float(head[2] + 0.0 + np.cos(a) * r)]})
    return out


def hair(B, sk, rng):
    head = sk["Head"] + [0, 0.092, 0.004]
    skull = B.v[B.v[:, 1] > sk["Head"][1] + 0.05]
    top = skull[:, 1].max()
    ends = []

    def scalp(a, h):
        """A place on the skull: a = way it looks (0 front), h = 0 crown to 1 hairline."""
        w = np.array([np.sin(a) * np.sin(h * 1.75), np.cos(h * 1.75), np.cos(a) * np.sin(h * 1.75)])
        t = (skull - head) @ w
        near = np.linalg.norm((skull - head) - t[:, None] * w, axis=1)
        k = np.argsort(near + (t < 0) * 9)[:4]
        return head + w * (t[k].mean() + 0.009), w
    vs, fs, uvs, Ws, ns, cs, tans, paths = [], [], [], [], [], [], [], []
    names = sk.names

    def lock(path, wide, thick, seed, shade, blunt=0.30, over=0.007, dark=0.60):
        path = np.array(path)
        k = np.linspace(0, len(path) - 1, int(len(path) * 1.7))
        path = CubicSpline(range(len(path)), path)(k)
        for _ in range(9):  # lies on the skin, never under it
            d = B.dist(path)
            i = B.tree.query(path)[1]
            brow = ((path[:, 2] > 0.045) & (path[:, 1] < B.eye + 0.060))[:, None]  # the fringe hangs before the forehead: pushed forwards only, never aside
            path = path + np.where(brow, [0, 0, 1.0], B.n[i]) * np.maximum(over - d, 0)[:, None] * (path[:, 1] > sk["Neck"][1] + 0.03)[:, None]
            path[1:-1] = (path[:-2] + path[1:-1] * 2 + path[2:]) / 4
        for _ in range(8):
            path[1:-1] = (path[:-2] + path[1:-1] * 2 + path[2:]) / 4
        n = len(path)
        tan = np.gradient(path, axis=0)
        tan /= np.linalg.norm(tan, axis=1, keepdims=True)
        o = path - (head * [1, 0, 1] + path * [0, 1, 0]) * 1.0
        o[:8] = path[:8] - head
        o -= (o * tan).sum(1, keepdims=True) * tan
        o /= np.linalg.norm(o, axis=1, keepdims=True) + 1e-9
        s = np.cross(tan, o)
        base = sum(len(x) for x in vs)
        t = np.linspace(0, 1, n)
        w = wide * np.minimum(1, 0.55 + 2.5 * t) * np.clip((1 - t) / blunt, 0, 1) ** 0.65 + 0.0006
        for k, (su, ou) in enumerate(((-1, 0), (-0.35, 1), (0.35, 1), (1, 0), (0, -0.6))):
            v = path + s * (su * w)[:, None] + o * (ou * thick * np.minimum(1, w / wide * 1.5))[:, None]
            vs.append(v)
            whole = v - (head * [1, 0, 1] + np.minimum(v, head) * [0, 1, 0])  # the light sees one sheet, not a bundle of cords
            whole /= np.linalg.norm(whole, axis=1, keepdims=True) + 1e-9
            nn = whole + (s * su * 0.55 + o * (1 if ou >= 0 else -1)) * 0.16
            ns.append(nn / np.linalg.norm(nn, axis=1, keepdims=True))
            uvs.append(np.stack([np.full(n, seed + (su + 1) * 0.5 * wide / 0.105), t * np.linalg.norm(np.diff(path, axis=0), axis=1).sum()], 1))
            cs.append(np.stack([np.full(n, shade * (0.75 if abs(su) < 1 else dark)), t, np.full(n, seed % 1.0), np.zeros(n)], 1))
            tans.append(tan)
            W = np.zeros((n, len(names)))
            hang = np.clip((sk["Head"][1] + 0.075 - v[:, 1]) / 0.115, 0, JOINTS - 1.001)
            a0 = np.arctan2(path[n // 2][0], path[n // 2][2] - head[2])
            ca = np.radians([-62, 62, -88, 88, -120, 120, -152, 152, 180])
            da = np.abs((ca - a0 + np.pi) % (2 * np.pi) - np.pi)
            i1, i2 = np.argsort(da)[:2]
            g = da[i2] / (da[i1] + da[i2])
            held = np.clip((v[:, 1] - sk["Head"][1] - 0.02) / 0.05, 0, 1)
            for c, gg in ((i1, g), (i2, 1 - g)):
                j = hang.astype(int)
                f = hang - j
                for q in range(n):
                    W[q, names.index("Lock_%d_%d" % (c, j[q]))] += gg * (1 - f[q]) * (1 - held[q])
                    W[q, names.index("Lock_%d_%d" % (c, min(j[q] + 1, JOINTS - 1)))] += gg * f[q] * (1 - held[q])
            W[:, names.index("Head")] += held
            Ws.append(W)
            if k == 1:
                paths.append((path, s, o, wide, shade, W, whole))
        for r in range(n - 1):
            for k in range(5):
                a, b = base + k * n + r, base + ((k + 1) % 5) * n + r
                fs.extend([[a, b, b + 1], [a, b + 1, a + 1]])

    def hang(a, h0, end, wide, lift, seed, shade=1.0, cut=None):
        """From the crown over the skull, then straight down to the height `end`."""
        path = []
        turn = 0.0 if abs(a) > 0.9 else 0
        for h in np.linspace(h0, 0.86, 7):
            q, w = scalp(a + turn, h)
            path.append(q + w * lift)
        q = path[-1]
        o = np.array([np.sin(a), 0, np.cos(a)])
        r0 = np.linalg.norm((q - head)[[0, 2]])
        steps = 15
        for i in range(1, steps + 1):
            t = i / steps
            y = q[1] + (end - q[1]) * t
            # over shoulders and chest, not through them
            o = np.array([np.sin(a), 0, np.cos(a) - 0.40 * np.clip((q[1] - y) / 0.20, 0, 1) * (abs(a) < 1.9)])  # goes behind the shoulder
            o /= np.linalg.norm(o)
            r = r0 + 0.014 * np.sin(min(t * 9, 1.57)) + 0.012 * np.sin(t * 8 + seed * 5) * t - 0.012 * np.clip((t - 0.12) * 6, 0, 1)
            c = np.array([head[0], y, head[2]]) + o * r
            for _ in range(6):
                dd = B.dist(c[None])[0]
                far = 0.026 + 0.022 * np.clip((1.47 - y) / 0.05, 0, 1)
                if dd > far or y > 1.50:
                    break
                c = c + np.array([0, 0, 1.0 if o[2] > 0.0 else -1.0]) * (far + 0.002 - dd)
            path.append(c)
        path = np.array(path)
        for _ in range(3):
            path[4:-1] = (path[3:-2] + path[4:-1] * 2 + path[5:]) / 4
        if cut:
            lock(path, wide, 0.004, seed, shade, cut, 0.008)
            cs[-5:] = [x * [1, 0.78, 1, 1] for x in cs[-5:]]  # cut with a blade: no end runs out
        else:
            lock(path, wide, 0.0055, seed, shade)

    i = 0
    for ring, (h0, lift, count, wide) in enumerate(((0.10, 0.002, 30, 0.026), (0.05, 0.009, 28, 0.022), (0.03, 0.014, 21, 0.014))):
        for a in np.linspace(np.radians(60), np.radians(300), count):
            a += rng.normal(0, 0.03)
            aa = (a + np.pi) % (2 * np.pi) - np.pi
            front = abs(aa) < np.radians(80)
            end = (1.02 if front else 0.98) + rng.normal(0, 0.05) + (0.10 if ring == 2 else 0)
            hang(aa, h0, end, wide * rng.uniform(0.8, 1.2), lift, i * 0.37, 0.55 + 0.25 * ring)
            i += 1
    for ring, (count, lift) in enumerate(((21, 0.004), (15, 0.010))):  # the fringe, cut straight
        for a in list(np.linspace(np.radians(-56), np.radians(56), count)) + ([] if ring else list(np.radians([-9, -3, 3, 9, 14]))):
            path = []
            for h in np.linspace(0.06, 0.60, 7):
                q, w = scalp(a * (0.35 + 0.65 * min(1, h * 1.6)), h)
                path.append(q + w * lift)
            q = path[-1]
            eye = B.eye + 0.0115 + 0.006 * (1 - ring) + 0.003 * min(abs(a) * 1.5, 1) + (rng.uniform(-0.002, 0.007) if ring else rng.normal(0, 0.0016))
            o = np.array([np.sin(a), 0, np.cos(a)])
            for t in np.linspace(0.2, 1, 6):
                path.append(np.array([q[0] * (1 + 0.04 * t), q[1] + (eye - q[1]) * t, q[2]]) + o * 0.014 * np.sin(t * 2.4))
            lock(path, (0.0130 * rng.uniform(0.70, 1.40) if ring else 0.0105 * rng.uniform(0.85, 1.2)), 0.0055 if ring else 0.004, i * 0.37, 0.65 + 0.35 * ring, 0.34 if ring else 0.20, 0.010 + 0.005 * ring, 0.05 if ring else 0.60)
            cs[-5:] = [x * [1, 0.78, 1, 1] for x in cs[-5:]]  # every clump ends in one clean point
            i += 1
    for a in (-102, -94, -86, 86, 94, 102):  # the long hair beside the face
        hang(np.radians(a + rng.normal(0, 1)), 0.04, 1.14 + rng.normal(0, 0.03), 0.0165, 0.013, i * 0.37, 1.0)
        i += 1
    for a, low in ((52, 0.034), (59, 0.032), (66, 0.029), (73, 0.027)):  # two side locks, cut straight on the cheek
        for m in (1, -1):
            path = [scalp(np.radians(m * a * (0.5 + 0.5 * min(1, h * 1.6))), h)[0] + scalp(np.radians(m * a), h)[1] * 0.014 for h in np.linspace(0.06, 0.62, 6)]
            q = path[-1]
            to = B.v[np.argmin(np.abs(B.v[:, 1] - B.eye + low) * 3 + np.abs(B.v[:, 0] - m * (0.0400 + 0.0058 * (a - 52) / 7)) + (B.v[:, 2] < 0.0) * 9)] * [1, 0, 1] + [m * 0.004, B.eye - low, 0.011]
            path += [q + (to - q) * t + np.array([m * 0.006, 0, 0.004]) * np.sin(t * np.pi) for t in np.linspace(0.14, 1, 8)]
            lock(path, 0.0078, 0.003, i * 0.37, 1.0, 0.02, 0.006, 0.15)
            cs[-5:] = [x * [1, 0.78, 1, 1] for x in cs[-5:]]  # cut with a blade: no end runs out
            i += 1
    m = {"v": np.concatenate(vs), "f": np.array(fs), "n": np.concatenate(ns), "uv": np.concatenate(uvs), "col": np.concatenate(cs), "tan": np.concatenate(tans)}
    # the five corners go round against the clock on some: let the outside decide
    f = m["f"]
    g = np.cross(m["v"][f[:, 1]] - m["v"][f[:, 0]], m["v"][f[:, 2]] - m["v"][f[:, 0]])
    bad = (g * m["n"][f].sum(1)).sum(1) < 0
    f[bad] = f[bad][:, ::-1]
    fine, w2 = rags.strands(paths, 1500, rng)
    return weld(m, fine), np.concatenate(Ws + [w2])


def sword():
    """As long as she is tall: grown, not forged. Grip at the origin, blade along +y."""
    F = S.Field((-0.24, -0.36, -0.06), (0.24, 1.42, 0.06), 0.0045)
    p = F.p
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    t = np.clip((y - 0.14) / 1.24, 0, 1)
    w = 0.068 + 0.016 * np.sin(t * 5.0 + 0.4) - 0.075 * np.clip((t - 0.80) / 0.20, 0, 1) ** 1.3
    w = w + 0.010 * S.noise(p * [0, 1, 0], 34, 81) + 0.006 * S.noise(p * [0, 1, 0] + (x > 0)[..., None] * 3.0, 80, 82)
    prof = np.clip(1 - np.abs(x) / np.maximum(w, 1e-3), 0, 1)
    F.d = np.maximum(np.maximum(np.abs(z) - 0.0015 - 0.0125 * prof ** 0.7 + 0.006 * np.exp(-(x / 0.011) ** 2) * (t < 0.72), (np.abs(x) - w) * 0.6), np.maximum(0.10 - y, y - 1.385)) * 0.8
    F.d = S.smin(F.d, S.cone(p, (0, -0.30, 0), (0, 0.10, 0), 0.0155, 0.019), 0.006)
    F.d = S.smin(F.d, S.ball(p, (0, 0.115, 0), (0.085, 0.055, 0.034)), 0.02)
    F.d = S.smin(F.d, S.ball(p, (0, -0.315, 0), (0.028, 0.034, 0.028)), 0.01)
    F.gnarl(0.0045, 30, 83, (1, 0.35, 1))
    for s in (-1, 1):
        F.spike((s * 0.05, 0.115, 0), (s, -0.10, 0), 0.17, 0.027, (0, 0.55, 0), k=0.02)
        F.spike((s * 0.06, 0.135, 0), (s, 0.55, 0), 0.12, 0.017, (0, 0.6, 0), k=0.015)
        F.spike((s * 0.05, 0.095, 0), (s, -0.75, 0), 0.10, 0.015, (0, -0.4, 0), k=0.012)
        F.spike((s * 0.012, -0.325, 0), (s, -0.8, 0), 0.05, 0.011, (0, -0.4, 0), k=0.008)
        for yy in (0.26, 0.43, 0.63, 0.80):
            F.spike((s * 0.066, yy + 0.03 * s, 0), (s, 0.9, 0), 0.055, 0.012, (0, 0.5, 0), k=0.010)
    F.spike((0, -0.33, 0), (0, -1, 0), 0.06, 0.014, k=0.008)
    m = colours(F.mesh(12000), 1.0)
    return m


def face_uv(v, eye):
    """The face laid flat: from the front, sides rolled out a little."""
    x, y, z = v[:, 0], v[:, 1] - eye[1], v[:, 2]
    a = np.arctan2(x, z + 0.06)
    return np.stack([0.5 + a * 0.115 / 0.30, 0.42 - y / 0.30], 1)


FULL = False  # the second outfit, "thorn_full": iron from head to toe


def metal(m):
    """What steel.gdshader reads: r open, g worn edge, b pale, a = iron / blade / ground edge / leather / bone."""
    k = m.get("bone", np.zeros(len(m["v"])))
    kind = np.select([k == 3, k == -2, k == -1, k > 0.9], [0.75, 0.5, 0.25, 1.0], 0.0)
    m["col"] = np.stack([m["ao"], m["edge"], np.clip(k, 0, 1) * (kind != 0.75), kind], 1)
    return m


def padding(B, sk):
    """The dark leather below the plates, so no gap shows skin."""
    y, ax = B.v[:, 1], np.abs(B.v[:, 0])
    on = (ax > 0.108) & (y > 1.36) | (y > 0.90) & (y < 1.385) & (ax < 0.2) | (y > 1.385) & (y < 1.47) & (B.v[:, 2] < -0.01) & (ax < 0.2)
    f = B.f[on[B.f].all(1)]
    u, inv = np.unique(f, return_inverse=True)
    m = {"v": B.v[u] + B.n[u] * 0.0014, "n": B.n[u], "f": inv.reshape(-1, 3), "uv": B.v[u][:, :2] * 6, "ao": np.full(len(u), 0.45), "edge": np.zeros(len(u)), "bone": np.full(len(u), 3.0)}
    return m, B.W[u]


def main(path):
    rng = np.random.default_rng(3)
    sk = body.Skeleton(move={"LeftShoulder": np.zeros(3), "Arm_R": np.array([-0.018, 0, 0]), "Arm_L": np.array([0.018, 0, 0])})
    if os.environ.get("ONLY") == "body":
        pass
    B = Body(SHAPE, sk, eyes_wide, plain=True, drawn=True, head_scale=1.10, girth=1.04)
    L = forge.limbs(B, sk)
    a = forge.arm(B, sk, L, rng)
    steel = [forge.cuirass(B, sk, L, rng), a, forge.mirrored(*a, sk), forge.shoulder(sk, L, rng, True), forge.mirrored(*forge.shoulder(sk, L, rng), sk), (forge.beast(sk) if os.environ.get("SKULL") == "beast" else forge.skull(sk, rng)), padding(B, sk)]
    pair = [forge.foot(sk, L), forge.knee(B, sk, L)] + ([forge.iron_legs(B, sk, L)] + forge.tassets(sk) if FULL else [])
    steel += [q for one in pair for q in (one, forge.mirrored(*one, sk))]
    B0 = B
    extra = hair_bones(sk) + [{"name": "Blade", "parent": "Hand_L", "at": BLADE_AT.tolist()}]
    for b in extra:
        sk.index[b["name"]] = len(sk.names)
        sk.names.append(b["name"])
        sk.at = np.vstack([sk.at, b["at"]])
        sk.parent.append(sk.index[b["parent"]])
    wide = lambda W: np.pad(W, ((0, 0), (0, len(sk.names) - W.shape[1])))
    B.W = wide(B.W)
    B.eye = float(B.mid[1])
    out = Writer(sk.names)
    keys = ("v", "n", "f", "uv", "col", "W")
    A = weld(*[{k: b[k] for k in keys} for b in [{**metal(m), "W": wide(W)} for m, W in steel]])
    out.add("armour", A, A["W"])
    # skin: what the armour hides is cut away
    mid = B.mid
    y, ax = B.v[:, 1], np.abs(B.v[:, 0])
    hidden = (ax > 0.17) & (y > 1.2) | (y < 0.56) | (y < 1.33) & (y > 1.02) & (ax < 0.17)
    f = B.f[~hidden[B.f].all(1)]
    keep, inv = np.unique(f, return_inverse=True)
    head = np.clip((y[keep] - sk["Head"][1] + 0.115) / 0.05, 0, 1)  # face light runs out softly down the neck
    m = {"v": B.v[keep], "n": B.n[keep], "f": inv.reshape(-1, 3), "uv": B.v[keep][:, [0, 1]] * 3, "uv2": face_form.flat(B.v[keep], mid),
         "col": np.stack([np.ones(len(keep)), np.full(len(keep), .5), head, np.zeros(len(keep))], 1), "shapes": {k: d[keep] for k, d in B.shapes.items()}}
    m["uv2"], m["col"][:, 1], deep = face_form.mouth(m["v"], m["f"], m["shapes"]["shout"], m["uv2"], mid)
    deep = deep[:, None]  # the slim face leaves less room: the inside of her mouth draws in, so it never comes through a cheek
    m["v"] = m["v"] + deep * np.stack([(mid[0] - m["v"][:, 0]) * 0.42, np.zeros(len(deep)), np.full(len(deep), -0.005)], 1)
    for d in m["shapes"].values():
        d[:, 0] *= 1 - 0.42 * deep[:, 0]
    egg = (m["v"] - (mid + [0, -0.012, -0.085])) / [0.074, 0.150, 0.100]
    egg /= np.linalg.norm(egg, axis=1, keepdims=True)
    under = np.clip((-m["n"][:, 1] - 0.40) / 0.60, 0, 1) * np.clip((mid[1] - 0.088 - m["v"][:, 1]) / 0.02, 0, 1)  # only what looks down under the chin keeps its own shade
    soft = (head * np.clip((m["v"][:, 1] - mid[1] + 0.185) / 0.05, 0, 1) * (1 - under))[:, None]
    m["n"] = m["n"] * (1 - soft) + egg * soft
    m["n"] /= np.linalg.norm(m["n"], axis=1, keepdims=True)
    # contact shadow where armour lies on skin
    t = cKDTree(A["v"])
    m["col"][:, 0] = np.clip(t.query(m["v"])[0] / 0.022, 0, 1) * 0.16 + 0.84
    out.add("skin", m, B.W[keep])
    # eyes
    m = weld(*face_form.eyes(mid))
    out.add("eyes", m, wide(rigid(body.Skeleton(), m, "Head")))
    m = weld(*rags.skirt(sk, FULL), rags.legs(B0, sk, FULL), *rags.windings(B0, sk, L, FULL))
    out.add("cloth", m, wide(m["W"]))
    m, W = hair(B, sk, rng)
    out.add("hair", m, W)
    m = metal(forge.sword(rng))
    m["v"], m["n"] = (m["v"] * 0.86 + [0, 0.10, 0])[:, [2, 0, 1]] + BLADE_AT, m["n"][:, [2, 0, 1]]  # out of the fist, forwards, edge down
    out.add("sword", {k: m[k] for k in ("v", "n", "f", "uv", "col")}, blade_w(m, sk))
    lm = {"mid": mid.tolist()}
    raw = body.Skeleton()
    out.save(path, {"extra": extra, "rest": {n: raw.at[i].tolist() for i, n in enumerate(raw.names)}, "above": {n: raw.names[raw.parent[i]] if raw.parent[i] >= 0 else "" for i, n in enumerate(raw.names)}, "move": {"Arm_R": [-0.018, 0, 0], "Arm_L": [0.018, 0, 0]}, "marks": lm})
    np.savez("/tmp/w/thorn_body.npz", v=B.v, f=B.f, uv=face_form.flat(B.v, mid), n=B.n)


if __name__ == "__main__":
    FULL = sys.argv[1].endswith("_full")
    main(sys.argv[1])
