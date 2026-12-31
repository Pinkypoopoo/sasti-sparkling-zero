"""Sculpting with distance fields: smooth unions, gnarled noise, spikes, plates, and out comes a mesh with soft light on its edges."""
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes
import fast_simplification

_rng = np.random.default_rng(7)
_lat = _rng.random((32, 32, 32)).astype(np.float32)


def noise(p, f, seed=0):
    q = (p * f + seed * 7.31).reshape(-1, 3).T
    return (map_coordinates(_lat, q, order=1, mode="grid-wrap") * 2 - 1).reshape(p.shape[:-1])


def ridged(p, f, seed=0):
    return 1 - np.abs(noise(p, f, seed)) * 2


def fbm(p, f, seed=0, n=3):
    return sum(noise(p, f * 2 ** i, seed + i) * 0.5 ** i for i in range(n))


class Cells:
    """How far to the nearest wall between two cells: a net of sinew."""
    def __init__(self, lo, hi, size, seed=1):
        r = np.random.default_rng(seed)
        n = int(np.prod((np.array(hi) - lo) / size)) + 8
        self.tree = cKDTree(r.uniform(lo, hi, (n, 3)))

    def wall(self, p):
        d, _ = self.tree.query(p.reshape(-1, 3), k=2)
        return ((d[:, 1] - d[:, 0]) * 0.5).reshape(p.shape[:-1])


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def ball(p, c, r):
    r = np.asarray(r, float) * np.ones(3)
    q = (p - c) / r
    n = np.linalg.norm(q, axis=-1)
    return (n - 1) * n / np.maximum(np.linalg.norm(q / r, axis=-1), 1e-9)


def cone(p, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * ab, axis=-1) - (ra + (rb - ra) * t)


class Field:
    def __init__(self, lo, hi, step):
        self.lo, self.step = np.array(lo, float), step
        n = np.ceil((np.array(hi) - lo) / step).astype(int) + 1
        self.p = np.stack(np.meshgrid(*[self.lo[i] + np.arange(n[i]) * step for i in range(3)], indexing="ij"), -1)
        self.d = np.full(n, 1.0)

    def add(self, d, k=0.004):
        self.d = smin(self.d, d, k)

    def _box(self, lo, hi):
        a = np.maximum(((np.array(lo) - self.lo) / self.step).astype(int), 0)
        b = np.maximum(np.minimum(((np.array(hi) - self.lo) / self.step).astype(int) + 2, self.d.shape), a)
        return tuple(slice(x, y) for x, y in zip(a, b))

    def local(self, f, pts, r, k):
        pts = np.atleast_2d(pts)
        s = self._box(pts.min(0) - r - 0.012, pts.max(0) + r + 0.012)
        if 0 in self.d[s].shape:
            return
        self.d[s] = smin(self.d[s], f(self.p[s]), k)

    def spike(self, base, way, length, r, bend=(0, 0, 0), k=0.008, n=6, flat=None):
        """A thorn: thick at the root, needle at the end, bent on its way."""
        base, way, bend = np.array(base, float), np.array(way, float), np.array(bend, float)
        way = way / np.linalg.norm(way)
        t = np.linspace(0, 1, n + 1)
        pts = base + np.outer(t, way) * length + np.outer(t ** 2, bend) * length
        rad = r * (1 - t) ** 0.8 + 0.0006

        def f(p):
            d = np.full(p.shape[:-1], 9.0)
            for i in range(n):
                d = np.minimum(d, cone(p, pts[i], pts[i + 1], rad[i], rad[i + 1]))
            return d
        self.local(f, pts, r, k)
        return pts

    def carve(self, d, k=0.004):
        self.d = smax(self.d, -d, k)

    def keep(self, d, k=0.003):
        self.d = smax(self.d, d, k)

    def gnarl(self, much, f=38.0, seed=0, stretch=(1, 1, 1)):
        near = np.abs(self.d) < 0.03
        p = self.p[near] * np.array(stretch)
        w = np.stack([noise(p, f * 0.4, seed + 11), noise(p, f * 0.4, seed + 12), noise(p, f * 0.4, seed + 13)], -1) * 0.012
        self.d[near] -= much * (ridged(p + w, f, seed) * 0.7 + ridged(p + w, f * 2.3, seed + 3) * 0.3)

    def mesh(self, tris=20000):
        self.d = np.nan_to_num(np.clip(self.d, -1, 1), nan=1.0)
        v, f, _, _ = marching_cubes(self.d.astype(np.float32), 0.0)
        f = f[:, ::-1]
        if len(f) > tris:
            v, f = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_count=tris, agg=7)
        from scipy.sparse import coo_matrix
        from scipy.sparse.csgraph import connected_components
        e = np.concatenate([f[:, :2], f[:, 1:]])
        c = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(v),) * 2), directed=False)[1]
        big = np.bincount(c[f[:, 0]], minlength=c.max() + 1) > 0.03 * len(f)  # crumbs that hang in the air go
        f = f[big[c[f[:, 0]]]]
        u, f = np.unique(f, return_inverse=True)
        v, f = v[u], f.reshape(-1, 3)
        s = gaussian_filter(self.d, 0.7)
        g = [map_coordinates(np.gradient(s, axis=i), v.T, order=1, mode="nearest") for i in range(3)]
        n = np.stack(g, -1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        # turned the right way round?
        a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
        if (np.einsum("ij,ij->i", np.cross(b - a, c - a), n[f[:, 0]]) > 0).mean() < 0.5:
            f = f[:, ::-1]
        soft = gaussian_filter(self.d, 0.006 / self.step)
        edge = map_coordinates(soft, v.T, order=1, mode="nearest") / 0.0035
        ao = np.ones(len(v))
        for h, w in ((0.006, 0.9), (0.014, 0.8), (0.03, 0.6), (0.055, 0.35)):
            q = v + n * h / self.step
            ao -= w * 0.5 * np.clip((h - map_coordinates(self.d, q.T, order=1, mode="constant", cval=1.0)) / h, 0, 1)
        return {"v": v * self.step + self.lo, "f": f, "n": n, "ao": np.clip(ao, 0, 1), "edge": np.clip(edge, -1, 1) * 0.5 + 0.5}


def subdivide(quads, attrs, smooth=0):
    """Catmull-Clark once; quads that are triangles (last corner doubled) are allowed. attrs: list of per-vertex arrays, the first is the place."""
    q = quads
    n = len(attrs[0])
    e = np.stack([q, np.roll(q, -1, 1)], -1).reshape(-1, 2)
    es = np.sort(e, 1)
    good = es[:, 0] != es[:, 1]
    key, inv = np.unique(es[:, 0] * n + es[:, 1], return_inverse=True)
    ev = np.stack([key // n, key % n], 1)
    m = len(q)
    out = []
    cnt = np.zeros(len(key))
    np.add.at(cnt, inv, 1)
    for i, a in enumerate(attrs):
        a = np.asarray(a, float)
        fp = a[q].mean(1)
        mid = a[ev].mean(1)
        if i == 0:
            es_ = np.zeros((len(key), a.shape[1]))
            np.add.at(es_, inv, np.repeat(fp, 4, 0))
            inner = cnt == 2
            ep = mid.copy()
            ep[inner] = mid[inner] * 0.5 + es_[inner] / 4
            F = np.zeros_like(a); nf = np.zeros(n)
            np.add.at(F, q.ravel(), np.repeat(fp, 4, 0)); np.add.at(nf, q.ravel(), 1)
            R = np.zeros_like(a); ne = np.zeros(n)
            ok = ev[:, 0] != ev[:, 1]
            for k in (0, 1):
                np.add.at(R, ev[ok, k], mid[ok]); np.add.at(ne, ev[ok, k], 1)
            nv = np.maximum(ne, 1)[:, None]
            vp = (F / np.maximum(nf, 1)[:, None] + 2 * R / nv + (nv - 3) * a) / nv
            rim = np.zeros(n, bool)
            rim[ev[(cnt == 1) & ok].ravel()] = True
            vp[rim | (nf < 3)] = a[rim | (nf < 3)]
        else:
            ep, vp = mid, a
        out.append(np.concatenate([vp, ep, fp]))
    c = inv.reshape(m, 4)
    fi = n + len(key) + np.arange(m)
    nq = [np.stack([q[:, k], n + c[:, k], fi, n + c[:, k - 1]], 1) for k in range(4)]
    nq = np.concatenate(nq)
    s = np.sort(nq, 1)
    keep = (s[:, 1:] != s[:, :-1]).all(1) | True
    return nq[keep], out
