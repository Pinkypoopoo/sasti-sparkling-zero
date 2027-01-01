"""The smithy: thin plates bent round a limb, with true edges, rolled rims, keels, dents, rivets and thorns. Every piece is its own sheet of metal."""
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree
import sculpt as S


class Limb:
    """How far the skin stands from a line inside it: r(s, a). s runs along the limb, a = 0 looks at `front`, + goes to `side`."""
    def __init__(self, v, at, front, side, along, s0, s1, soft=(1.6, 2.0), pick=None):
        self.at, self.f, self.d, self.l = at, np.array(front, float), np.array(side, float), np.array(along, float)
        p = v if pick is None else v[pick]
        s = p @ self.l
        p = p[(s > s0 - 0.03) & (s < s1 + 0.03)]
        s = p @ self.l
        q = p - self.mid(s)
        a = np.arctan2(q @ self.d, q @ self.f)
        r = np.hypot(q @ self.d, q @ self.f)
        self.s0, self.s1, self.n, self.m = s0, s1, 60, 72
        k = 0.055
        P = np.concatenate([np.stack([s, (a + t) * k], 1) for t in (-2 * np.pi, 0, 2 * np.pi)])
        rr = np.tile(r, 3)
        gs, ga = np.meshgrid(np.linspace(s0, s1, self.n), np.linspace(-np.pi, np.pi, self.m, endpoint=False), indexing="ij")
        d, i = cKDTree(P).query(np.stack([gs.ravel(), ga.ravel() * k], 1), k=6)
        w = 1 / (d + 0.003) ** 2
        g = ((rr[i] * w).sum(1) / w.sum(1)).reshape(gs.shape)
        self.g = gaussian_filter(g, soft, mode=("nearest", "wrap"))

    def mid(self, s):
        return self.at(np.asarray(s, float))

    def r(self, s, a):
        return map_coordinates(self.g, [np.clip((s - self.s0) / (self.s1 - self.s0), 0, 1) * (self.n - 1), (a + np.pi) / (2 * np.pi) * self.m], order=1, mode="grid-wrap")

    def point(self, s, a, out):
        r = self.r(s, a) + out
        return self.mid(s) + self.l * 0 + np.cos(a)[..., None] * r[..., None] * self.f + np.sin(a)[..., None] * r[..., None] * self.d


def _steps(length, n, rim):
    """Places from edge to edge, close together at both rims."""
    e = np.array([0, 0.0010, 0.0032, 0.0056, 0.0080]) * rim
    e = np.minimum(e / length, 0.45)
    return np.unique(np.round(np.r_[e, np.linspace(e[-1], 1 - e[-1], n), 1 - e[::-1]], 6))


def sheet(P, thick, edge, ao, uv, away=None):
    """A grid of places -> plate with a wall round it and a strip of its inside. P: (n, m, 3), outside = du x dv."""
    n, m = P.shape[:2]
    du, dv = np.gradient(P, axis=1), np.gradient(P, axis=0)
    N = np.cross(du, dv)
    N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-12
    if away is not None and (N * away).sum() < 0:
        N = -N
    idx = np.arange(n * m).reshape(n, m)
    q = np.stack([idx[:-1, :-1], idx[:-1, 1:], idx[1:, 1:], idx[1:, :-1]], -1).reshape(-1, 4)
    v, nn, f = [P.reshape(-1, 3)], [N.reshape(-1, 3)], [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
    loop = np.r_[idx[0, :], idx[1:, -1], idx[-1, -2::-1], idx[-2:0, 0]]
    Pf, Nf = v[0], nn[0]
    mid = P.reshape(-1, 3)
    ins = np.zeros((n, m, 3))
    # the way inwards over the face, for the strip behind the rim
    i2 = np.clip(np.arange(n), 6, n - 7)[:, None].repeat(m, 1)
    j2 = np.clip(np.arange(m), 6, m - 7)[None].repeat(n, 0)
    deep = idx[i2, j2].reshape(-1)[loop]
    a = Pf[loop]
    b = a - Nf[loop] * thick
    c = Pf[deep] - Nf[deep] * thick
    t = np.roll(a, -1, 0) - np.roll(a, 1, 0)
    out = np.cross(t, Nf[loop])
    out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-12
    if (out * (a - Pf[deep])).sum() < 0:
        out = -out
    base = len(Pf)
    k = len(loop)
    v += [a, b, b, c]
    nn += [out, out, -Nf[loop], -Nf[deep]]
    r0 = np.arange(k)
    r1 = (r0 + 1) % k
    A, B_, C, D = base, base + k, base + 2 * k, base + 3 * k
    if len(deep) != k:
        raise ValueError('rim')
    walls = [np.stack([A + r0, B_ + r0, B_ + r1], 1), np.stack([A + r0, B_ + r1, A + r1], 1), np.stack([C + r0, D + r0, D + r1], 1), np.stack([C + r0, D + r1, C + r1], 1)]
    f += walls
    v, nn, f = np.concatenate(v), np.concatenate(nn), np.concatenate(f)
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    bad = (g * nn[f].sum(1)).sum(1) < 0
    f[bad] = f[bad][:, ::-1]
    e, o, u = edge.reshape(-1), ao.reshape(-1), uv.reshape(-1, 2)
    return {"v": v, "n": nn, "f": f, "uv": np.concatenate([u, u[loop], u[loop], u[loop], u[deep]]),
            "edge": np.concatenate([e, np.full(k, 1.0), np.full(k, .8), np.full(k, .3), np.full(k, .2)]), "ao": np.concatenate([o, o[loop], o[loop] * .6, np.full(k, .25), np.full(k, .10)])}


def plate(limb, a0, a1, s0, s1, gap=0.006, flare=0.004, bulge=0.0, keel=0.0, keel_w=0.10, nu=22, nv=8, rim=1.0, bead=0.0016, dent=0.0010, thick=0.0030, seed=0, under=0.35, flip=False, fold=None):
    """a0..a1 angle, s0(u)/s1(u) = its two ends (numbers or functions of u 0..1); at s1 it stands off (`flare`)."""
    f0 = s0 if callable(s0) else (lambda u: u * 0 + s0)
    f1 = s1 if callable(s1) else (lambda u: u * 0 + s1)
    wide = abs(a1 - a0) * 0.07
    long = abs(float(np.mean(f1(np.linspace(0, 1, 9)) - f0(np.linspace(0, 1, 9)))))
    u, w = _steps(wide, nu, rim), _steps(max(long, 0.02), nv, rim)
    if keel:
        u = np.unique(np.r_[u, 0.5 - keel_w * np.array([1, .5, .12]), 0.5, 0.5 + keel_w * np.array([.12, .5, 1])])
    U, V = np.meshgrid(u, w)
    s = f0(U) + (f1(U) - f0(U)) * V
    a = a0 + (a1 - a0) * U
    out = gap + flare * V ** 2 + bulge * np.sin(np.pi * np.clip(V, 0, 1)) * np.sin(np.pi * U) ** 0.5
    if fold is not None:
        out = out + fold(U, V)
    e = np.minimum(np.minimum(U, 1 - U) * wide, np.minimum(V, 1 - V) * long)
    out += bead * np.clip(1 - np.abs(e - 0.0030) / 0.0028, 0, 1) ** 0.6
    k = np.clip(1 - np.abs(U - 0.5) / keel_w, 0, 1) if keel else U * 0
    out += keel * k ** 1.3
    P = limb.point(s, a, out)
    if dent:
        d = S.noise(P, 34, 100 + seed) * 0.7 + S.noise(P, 80, 101 + seed) * 0.3
        hit = np.clip(S.noise(P, 19, 102 + seed) - 0.45, 0, 1) * 5
        P = limb.point(s, a, out + dent * d * np.clip(e / 0.01, 0, 1) - 0.0022 * hit * np.clip(e / 0.012, 0, 1))
    edge = np.clip(1 - e / 0.0042, 0, 1) * 0.95
    edge = np.maximum(edge, 0.62 * np.clip(k * 6 - 5, 0, 1))
    ao = 1 - (1 - under) * np.clip(1 - V / 0.32, 0, 1) ** 1.2
    uv = np.stack([a * 0.075 + seed * 0.37, s + seed * 0.21], -1) * 3
    return sheet(P, thick, edge, ao, uv, P - limb.mid(s))


def thorn(p, way, long, r, bend=(0, 0, 0), sides=7, rings=6, flat=1.0, seed=0):
    """A forged spike: angular, on a collar, bent on its way."""
    p, way, bend = np.array(p, float), np.array(way, float), np.array(bend, float)
    way /= np.linalg.norm(way)
    x = np.cross(way, [0.3, 1, 0.2])
    x /= np.linalg.norm(x)
    y = np.cross(way, x)
    t = np.r_[-0.03, 0.02, 0.05, np.linspace(0.07, 1, rings)]
    rad = r * np.r_[1.45, 1.40, 1.02, (1 - np.linspace(0.0, 1, rings)) ** 0.85 + 0.02]
    c = p + np.outer(t, way) * long + np.outer(np.maximum(t, 0) ** 2, bend) * long
    an = np.arange(sides) / sides * 2 * np.pi + seed
    ring = np.cos(an)[:, None] * x * flat + np.sin(an)[:, None] * y
    v, n, f, e, uv = [], [], [], [], []
    for i in range(sides):  # flat faces, sharp ridges
        j = (i + 1) % sides
        b = len(np.concatenate(v)) if v else 0
        nn = ring[i] + ring[j]
        nn /= np.linalg.norm(nn)
        for side, k in ((0, i), (1, j)):
            v.append(c + ring[k] * rad[:, None])
            n.append(np.tile(nn * 0.86 + ring[k] * 0.30, (len(t), 1)))
            e.append(np.full(len(t), 0.55) + 0.4 * (t > 0.85))
            uv.append(np.stack([np.full(len(t), 0.02 * (i + side)) + seed, t * long + seed], 1) * 3)
        L = len(t)
        q = np.arange(L - 1)
        f += [np.stack([b + q, b + L + q, b + L + q + 1], 1), np.stack([b + q, b + L + q + 1, b + q + 1], 1)]
    m = {"v": np.concatenate(v), "n": np.concatenate(n), "f": np.concatenate(f), "uv": np.concatenate(uv), "edge": np.concatenate(e)}
    m["n"] /= np.linalg.norm(m["n"], axis=1, keepdims=True)
    m["ao"] = np.clip(np.tile(t, sides * 2) * 4 + 0.35, 0, 1)
    m["root"] = np.tile(p, (len(m["v"]), 1))  # it stands on one place and never bends
    g = np.cross(m["v"][m["f"][:, 1]] - m["v"][m["f"][:, 0]], m["v"][m["f"][:, 2]] - m["v"][m["f"][:, 0]])
    bad = (g * m["n"][m["f"]].sum(1)).sum(1) < 0
    m["f"][bad] = m["f"][bad][:, ::-1]
    return m


def rivet(p, n, r=0.0032):
    n = np.array(n, float) / np.linalg.norm(n)
    x = np.cross(n, [0.2, 1, 0.3])
    x /= np.linalg.norm(x)
    y = np.cross(n, x)
    an = np.arange(6) / 6 * 2 * np.pi
    v, nn = [p + n * r * 0.9], [n]
    for h, w in ((0.6, 0.72), (-0.2, 1.0)):
        for a in an:
            o = np.cos(a) * x + np.sin(a) * y
            v.append(p + n * r * h + o * r * w)
            nn.append(o * w + n * h)
    f = [[0, 1 + i, 1 + (i + 1) % 6] for i in range(6)] + [q for i in range(6) for q in ([1 + i, 7 + i, 7 + (i + 1) % 6], [1 + i, 7 + (i + 1) % 6, 1 + (i + 1) % 6])]
    v, nn, f = np.array(v), np.array(nn), np.array(f)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    bad = (g * nn[f].sum(1)).sum(1) < 0
    f[bad] = f[bad][:, ::-1]
    return {"v": v, "n": nn, "f": f, "uv": v[:, :2] * 3, "edge": np.r_[0.9, np.full(6, .7), np.full(6, .2)], "ao": np.r_[1.0, np.full(6, .9), np.full(6, .3)]}


def join(ms):
    b, out = 0, {k: np.concatenate([m[k] for m in ms]) for k in ("v", "n", "uv", "edge", "ao")}
    f = []
    for m in ms:
        f.append(m["f"] + b)
        b += len(m["v"])
    out["f"] = np.concatenate(f)
    out["root"] = np.concatenate([m.get("root", m["v"]) for m in ms])
    return out
