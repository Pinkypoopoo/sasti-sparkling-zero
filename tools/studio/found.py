"""Parts modelled elsewhere (.ply out of Blender, Z up, face to -Y) made ready for forge.py: lighter, normals with true edges, wear and shadow in the corners.
python found.py in.ply parts/name.npz triangles [min share of a loose piece]"""
import sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.ndimage import gaussian_filter, map_coordinates
import fast_simplification


def load(p):
    b = open(p, "rb").read()
    i = b.index(b"end_header") + len(b"end_header\n")
    kinds = {"float": "<f4", "double": "<f8", "uchar": "u1", "int": "<i4", "uint": "<u4"}
    el, pr = [], {}
    for l in b[:i].decode().split("\n"):
        w = l.split()
        if w and w[0] == "element":
            el.append((w[1], int(w[2])))
            pr[w[1]] = []
        elif w and w[0] == "property":
            pr[el[-1][0]].append(w[1:])
    dt = np.dtype([(x[1], kinds[x[0]]) for x in pr["vertex"]])
    v = np.frombuffer(b, dt, el[0][1], i)
    q = pr["face"][0]
    f = np.frombuffer(b, np.dtype([("c", kinds[q[1]]), ("i", kinds[q[2]], 3)]), el[1][1], i + el[0][1] * dt.itemsize)
    assert (f["c"] == 3).all()
    v = np.stack([v["x"], v["z"], -v["y"]], 1).astype(float)  # y up, face to +z
    return v, f["i"].astype(np.int64)


def pieces(f, n):
    e = np.concatenate([f[:, :2], f[:, 1:]])
    return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)), directed=False)[1]


def main(src, dst, tris, least=0.0):
    v, f = load(src)
    c = pieces(f, len(v))[f[:, 0]]
    share = np.bincount(c) / len(f)
    print("pieces", np.sort(share[share > 0])[::-1][:12].round(4))
    f = f[share[c] >= least]
    v, f = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_count=tris, agg=3)
    v, f = v.astype(float), f.astype(np.int64)
    size = np.ptp(v[:, 0])
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    area = np.linalg.norm(g, axis=1, keepdims=True)
    fn = g / (area + 1e-12)
    # smooth over soft bends, split where two faces meet at more than 38 degrees
    m = len(f)
    corner = f.reshape(-1)
    order = np.argsort(corner, kind="stable")
    n = np.zeros((m * 3, 3))
    start = np.searchsorted(corner[order], np.arange(len(v) + 1))
    for k in range(len(v)):
        cs = order[start[k]:start[k + 1]]
        N = fn[cs // 3]
        near = N @ N.T > 0.788
        n[cs] = near @ (N * area[cs // 3])
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    key = np.concatenate([corner[:, None], np.round(n * 200).astype(int)], 1)
    _, idx, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    V, NN, F = v[corner[idx]], n[idx], inv.reshape(-1, 3)
    # shadow: how much metal stands before a place; wear: how far it stands out
    step = size / 90
    lo = v.min(0) - step * 12
    dim = np.ceil((v.max(0) + step * 12 - lo) / step).astype(int)
    r = np.random.default_rng(1)
    pick = r.choice(m, 400000, p=area[:, 0] / area.sum())
    b = r.random((400000, 2))
    b = np.where(b.sum(1, keepdims=True) > 1, 1 - b, b)
    pts = v[f[pick, 0]] + (v[f[pick, 1]] - v[f[pick, 0]]) * b[:, :1] + (v[f[pick, 2]] - v[f[pick, 0]]) * b[:, 1:]
    grid = np.zeros(dim, np.float32)
    np.add.at(grid, tuple(((pts - lo) / step).astype(int).T), 1)
    grid = np.minimum(grid / np.median(grid[grid > 0]), 1.5)
    ao = np.ones(len(V))
    for s, h, w in ((1.2, 3.0, 1.1), (3.0, 7.0, 1.6), (6.0, 13.0, 1.5)):
        ao -= w * np.maximum(map_coordinates(gaussian_filter(grid, s), ((V + NN * h * step - lo) / step).T, order=1) - 0.02, 0)
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    A = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(v),) * 2).tocsr()
    A = ((A + A.T) > 0).astype(float)
    lap = v - (A @ v) / np.maximum(np.asarray(A.sum(1)).ravel(), 1)[:, None]
    out = np.maximum((lap[corner[idx]] * NN).sum(1), 0) / (size * 0.010)
    np.savez_compressed(dst, v=V.astype(np.float32), n=NN.astype(np.float32), f=F.astype(np.int32), ao=np.clip(ao, 0, 1).astype(np.float32), edge=np.clip(out, 0, 1).astype(np.float32))
    print(len(V), len(F), "ao", np.percentile(ao, [5, 25, 50, 75]).round(2), "edge", np.percentile(out, [50, 75, 90]).round(2), "size", np.ptp(V, 0).round(2))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]), float(sys.argv[4]) if len(sys.argv) > 4 else 0.0)
