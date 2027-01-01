"""Everything soft she wears below the waist, and her silk hair."""
import numpy as np
from scipy.interpolate import CubicSpline
import body, sculpt as S
from plates import plate, join, Limb


def _grid(P, uv, col, W):
    n, m = P.shape[:2]
    N = np.cross(np.gradient(P, axis=1), np.gradient(P, axis=0))
    N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-12
    if (N * P * [1, 0, 1]).sum() < 0:
        N = -N
    i = np.arange(n * m).reshape(n, m)
    f = np.concatenate([np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 3)])
    v, nn = P.reshape(-1, 3), N.reshape(-1, 3)
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    bad = (g * nn[f].sum(1)).sum(1) < 0
    f[bad] = f[bad][:, ::-1]
    return {"v": v, "n": nn, "f": f, "uv": uv.reshape(-1, 2), "col": col.reshape(-1, 4), "W": W.reshape(n * m, -1)}


RING = ["Lb", "La", "Bc", "Bb", "Ba", "Rc", "Rb", "Ra"]  # from her left thigh round the back to the right of the flap


def drape(sk, names, fold, long, wide, out, seed, cols, rows=30, pre="CoatSkirt_%s_%d"):
    """Cloth hung on chains of joints; `long` in joint steps over the width, `fold` its depth."""
    J = np.array([[sk[pre % (n, k)] for k in range(3)] for n in names])
    r = np.random.default_rng(seed)
    u = np.linspace(0, len(names) - 1, cols)
    at = lambda k: np.stack([CubicSpline(range(len(names)), J[:, k, c])(u) if len(names) > 2 else np.interp(u, range(len(names)), J[:, k, c]) for c in range(3)], -1)
    A, M, L = at(0), at(1), at(2)
    o = A * [1, 0, 1]
    o /= np.linalg.norm(o, axis=1, keepdims=True)
    ph = u * wide
    wave = np.sin(ph * 6.1 + r.uniform(0, 6)) * 0.55 + np.sin(ph * 11.3 + r.uniform(0, 6)) * 0.35 + np.sin(ph * 21 + r.uniform(0, 6)) * 0.16
    end = long(u / (len(names) - 1))
    P, uv, col, W = [], [], [], []
    for i in range(rows):
        k = i / (rows - 1)
        t = (k * end)[:, None]
        q = A + (M - A) * np.minimum(t, 1) + (L - M) * np.maximum(t - 1, 0)
        amp = fold * np.minimum(t, 1.6) ** 0.7
        sway = np.sin(ph * 2.3 + t[:, 0] * 2.0 + seed)[:, None] * 0.010 * t
        q = q + o * (out - 0.030 * (1 - np.minimum(t * 3, 1)) + amp * wave[:, None] + sway)
        P.append(q)
        uv.append(np.stack([ph * 0.33 + seed * 0.31, t[:, 0] * 0.42], -1))
        col.append(np.stack([np.clip(0.62 + 0.5 * wave, 0.15, 1), np.full(cols, k), np.full(cols, 0.0) + 0.42 * np.clip(k - 0.35, 0, 1), np.ones(cols)], -1))
        w = np.zeros((cols, len(sk.names)))
        j = np.minimum(u.astype(int), len(names) - 2)
        f = u - j
        kk = np.minimum(t[:, 0], 2.0)
        a = np.minimum(kk.astype(int), 1)
        for c in range(cols):
            for n, g in ((names[j[c]], 1 - f[c]), (names[j[c] + 1], f[c])):
                w[c, sk.index[pre % (n, a[c])]] += g * (1 - (kk[c] - a[c]))
                w[c, sk.index[pre % (n, a[c] + 1)]] += g * (kk[c] - a[c])
        hold = np.clip(1 - t[:, 0] * 4, 0, 1)
        w *= (1 - hold)[:, None]
        w[:, sk.index["Hips"]] += hold
        W.append(w)
    return _grid(np.array(P), np.array(uv), np.array(col), np.array(W))


def skirt(sk, full=False):
    r = np.random.default_rng(3)
    rag = lambda a, b, s: (lambda u: a + b * np.sin(np.pi * u) + 0.16 * np.interp(u, np.linspace(0, 1, 15), np.random.default_rng(s).uniform(-1, 1, 15)))
    out = [drape(sk, RING, 0.020, rag(1.9, 1.0, 1), 1.0, 0.000, 1, 170), drape(sk, RING, 0.017, rag(1.2, 0.8, 2), 1.0, 0.016, 2, 170)]
    if not full:
        out.append(drape(sk, RING, 0.012, rag(0.45, 0.35, 5), 1.0, 0.027, 5, 150, 16))
    J = {n: sk["Flap_%d" % n] for n in range(3)}  # the long rag in front: three layers on the flap's own joints
    for layer, (half, ln, dz) in enumerate(((0.085, 3.4, 0.0), (0.062, 2.7, 0.009), (0.040, 2.0, 0.016))):
        cols, rows = 40, 34
        x = np.linspace(-1, 1, cols)
        P, uv, col, W = [], [], [], []
        wv = np.sin(x * 9 + layer * 2) * 0.55 + np.sin(x * 17 + layer) * 0.3
        for i in range(rows):
            k = i / (rows - 1)
            t = k * ln * (1 + 0.06 * np.sin(x * 5 + layer))
            y = J[0][1] - 0.018 - 0.127 * t
            z = J[0][2] - 0.018 + 0.022 * np.minimum(t, 1) + dz + 0.012 * np.minimum(t, 1.5) * wv
            P.append(np.stack([x * half * (1 + 0.10 * t) - 0.012 * t, y, z - 0.030 * x * x], -1))
            uv.append(np.stack([x * half * 3.2 + layer * 0.37, t * 0.24], -1))
            col.append(np.stack([np.clip(0.65 + 0.5 * wv, 0.15, 1), np.full(cols, k), np.full(cols, 0.35 * max(k - 0.4, 0)), np.ones(cols)], -1))
            w = np.zeros((cols, len(sk.names)))
            kk = np.minimum(t, 2.0)
            a = np.minimum(kk.astype(int), 1)
            hold = np.clip(1 - t * 3, 0, 1)
            for c in range(cols):
                w[c, sk.index["Flap_%d" % a[c]]] = (1 - (kk[c] - a[c])) * (1 - hold[c])
                w[c, sk.index["Flap_%d" % (a[c] + 1)]] = (kk[c] - a[c]) * (1 - hold[c])
                w[c, sk.index["Hips"]] += hold[c]
            W.append(w)
        out.append(_grid(np.array(P), np.array(uv), np.array(col), np.array(W)))
    return out


def legs(B, sk, full=False):
    """Tights of dark cloth, worn through over the thighs."""
    v = B.v
    y = v[:, 1]
    legw = B.W[:, [sk.index[n] for n in ("Hip_L", "Hip_R", "Knee_L", "Knee_R", "Hips", "Foot_L", "Foot_R")]].sum(1)
    on = (y < 1.02) & (y > 0.10) & (legw > 0.5) & (np.abs(v[:, 0]) < 0.3)
    f = B.f[on[B.f].all(1)]
    u, inv = np.unique(f, return_inverse=True)
    v, n, y = v[u], B.n[u], y[u]
    sg = np.sign(v[:, 0])
    cx = np.interp(y, [0.10, 0.60, 0.95], [0.040, 0.053, 0.082]) * sg
    a = np.arctan2((v[:, 0] - cx) * sg, v[:, 2] - np.interp(y, [0.10, 0.35, 0.60, 0.95], [-0.036, -0.022, -0.004, 0.004]))
    # her left thigh is almost bare, the right one torn in fewer places
    worn = np.exp(-((y - 0.80) / 0.115) ** 2) * (0.62 + 0.38 * np.cos(a - 0.5)) * np.where(sg > 0, 1.0, 0.72)
    worn *= np.clip((np.abs(v[:, 0]) - 0.012) / 0.02, 0, 1) * np.clip((0.955 - y) / 0.05, 0, 1)
    worn = worn * (not full)
    uv = np.stack([a * 0.088 * 2.9 + (sg > 0) * 0.43, y * 2.9], 1)
    # where the angle jumps, corners are doubled
    F = inv.reshape(-1, 3)
    aa = a[F]
    jump = aa.max(1) - aa.min(1) > np.pi
    low = (aa < 0) & jump[:, None]
    extra = np.unique(F[low])
    new = np.full(len(v), -1)
    new[extra] = len(v) + np.arange(len(extra))
    F = np.where(low, new[F], F)
    uv2 = uv[extra] + [2 * np.pi * 0.088 * 2.9, 0]
    col = np.stack([np.full(len(v), 0.9), np.zeros(len(v)), np.clip(worn, 0, 1) * 0.97, np.zeros(len(v))], 1)
    P = v + n * 0.0026
    return {"v": np.concatenate([P, P[extra]]), "n": np.concatenate([n, n[extra]]), "f": F, "uv": np.concatenate([uv, uv2]), "col": np.concatenate([col, col[extra]]), "W": np.concatenate([B.W[u], B.W[u][extra]])}


def windings(B, sk, L, full=False):
    """Cloth wound round hips and shins, layer over layer."""
    G, T = L["leg"], L["torso"]
    out = []
    for i in range(0 if full else 10):
        y = 0.560 - 0.047 * i
        s = 0.012 * (1 if i % 2 else -1)
        top = lambda u, y=y, s=s: y + 0.030 + s * np.sin(2 * np.pi * u) + 0.004 * np.sin(6 * np.pi * u + y * 90)
        end = lambda u, y=y, s=s: y - 0.026 + s * np.sin(2 * np.pi * u + 0.5) + 0.004 * np.sin(8 * np.pi * u + y * 50)
        out.append((plate(G, -np.pi, np.pi, top, end, 0.0035 + 0.0012 * (i % 3), 0.0035, nu=34, nv=5, rim=0.6, bead=0.0006, dent=0.0012, thick=0.0016, seed=200 + i, under=0.25), 1))
    for i in range(4):
        y = 1.000 - 0.026 * i
        s = 0.012 * (1 if i % 2 else -1)
        top = lambda u, y=y, s=s: y + 0.022 + s * np.sin(2 * np.pi * u + 1.0)
        end = lambda u, y=y, s=s: y - 0.018 + s * np.sin(2 * np.pi * u + 1.4)
        out.append((plate(T, -np.pi, np.pi, top, end, 0.020 + 0.002 * (i % 2), 0.003, nu=60, nv=5, rim=0.7, bead=0.0008, dent=0.0016, thick=0.0018, seed=220 + i, under=0.3), 0))
    res = []
    for m, leg in out:
        n = len(m["v"])
        m["col"] = np.stack([m["ao"], np.zeros(n), np.zeros(n), np.zeros(n)], 1)
        m["uv"] = m["uv"] * [2.0, 1.2]
        if not leg:
            W = np.zeros((n, len(sk.names)))
            W[:, sk.index["Hips"]] = 1
            res.append({**m, "W": W})
            continue
        W = B.weights(m["v"], side=1)
        res.append({**m, "W": W})
        from forge import mirrored
        o, X = mirrored(m, W, sk)
        res.append({**o, "W": X})
    keys = ("v", "n", "f", "uv", "col", "W")
    return [{k: m[k] for k in keys} for m in res]


def strands(paths, count, rng, wide=0.00095, spread=1.0):
    """Single hairs beside the drawn locks. paths: (centre line, across, outwards, width, depth 0..1, weights). Returns one surface."""
    vs, ns, ts, fs, uvs, cs, Ws = [], [], [], [], [], [], []
    base = 0
    share = np.array([p[3] * len(p[0]) * (0.35 + p[4]) for p in paths])
    pick = rng.choice(len(paths), count, p=share / share.sum())
    for h, i in enumerate(pick):
        c, s, o, w, depth, W, nn = paths[i]
        n = len(c)
        t = np.linspace(0, 1, n)
        q = rng.uniform(-1, 1) * 1.10
        short = c[0, 1] - c[-1, 1] < 0.3
        stop = rng.uniform(0.90, 1.05) if not short else rng.uniform(0.80, 0.97)  # short hair is cut
        k = np.linspace(0, min(stop, 1), 18) * (n - 1)
        at = lambda x: np.stack([np.interp(k, np.arange(n), x[:, j]) for j in range(x.shape[1])], 1)
        C, SS, O, NN = at(c), at(s), at(o), at(nn)
        tt = k / (n - 1)
        fly = rng.random() < 0.10 and c[0, 1] - c[-1, 1] > 0.3
        lift = (0.0026 + 0.0030 * rng.random()) * (1 - 0.3 * abs(q)) + fly * 0.010 * tt ** 1.5 * rng.random() * spread
        wave = 0.0022 * np.sin(tt * rng.uniform(4, 10) + rng.uniform(0, 6)) * tt
        P = C + SS * (q * w * (np.clip((1 - tt) / 0.34, 0, 1) ** 0.65 * 0.9 if short else 0.7 + 0.3 * tt) + wave + fly * 0.018 * rng.normal() * tt ** 2)[:, None] + O * (lift + 0.0035 * np.sqrt(np.maximum(1 - q * q, 0)))[:, None]
        T = np.gradient(P, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        X = np.cross(T, NN)
        X /= np.linalg.norm(X, axis=1, keepdims=True) + 1e-9
        ww = wide * rng.uniform(0.6, 1.35) * np.clip((1 - tt / tt[-1]) / 0.35, 0.06, 1) * np.clip(tt / 0.03 + 0.4, 0, 1)
        m = len(P)
        vs += [P - X * ww[:, None], P + X * ww[:, None]]
        ns += [NN - X * 0.25, NN + X * 0.25]
        ts += [T, T]
        g = rng.random()
        cc = np.stack([np.full(m, depth), tt, np.full(m, g), np.ones(m)], 1)
        cs += [cc, cc]
        uvs += [np.stack([np.zeros(m) + g, tt], 1)] * 2
        r = np.arange(m - 1)
        fs += [np.stack([base + r, base + m + r, base + m + r + 1], 1), np.stack([base + r, base + m + r + 1, base + r + 1], 1)]
        w1 = W[np.clip(np.round(k).astype(int), 0, n - 1)]
        Ws += [w1, w1]
        base += 2 * m
    N = np.concatenate(ns)
    return {"v": np.concatenate(vs), "n": N / np.linalg.norm(N, axis=1, keepdims=True), "tan": np.concatenate(ts), "f": np.concatenate(fs), "uv": np.concatenate(uvs), "col": np.concatenate(cs)}, np.concatenate(Ws)
