"""The hooded scribe: python scribe.py <out>. Own design: a man in a pointed hood, bare chest, cape, and a long blade shaped like the nib of a pen."""
import sys, os
import numpy as np
from scipy.sparse import coo_matrix
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import body, sculpt as S
from out import Writer, box_uv, weld
import thorn as T

Y = "macrodetails/"
SHAPE = {Y + "caucasian-male-young": .6, Y + "asian-male-young": .4, Y + "universal-male-young-maxmuscle-averageweight": 1.0,
         Y + "proportions/male-young-maxmuscle-averageweight-idealproportions": 1, "chin/chin-width-incr": .15, "chin/chin-prominent-incr": .3, "cheek/l-cheek-bones-incr": .4,
         "nose/nose-hump-decr": .3, "nose/nose-scale-horiz-decr": .4, "nose/nose-nostrils-width-decr": .4, "torso/measure-waist-circ-decr": .5, "eyes/l-eye-corner2-up": .5}
CAPE = np.radians([-78, 78, -104, 104, -128, 128, -154, 154, 180])


def sharpen(B, much):
    """Muscles cut deeper: what stands out of the smooth form stands out more."""
    e = np.concatenate([B.f[:, [0, 1]], B.f[:, [1, 2]], B.f[:, [2, 0]]])
    A = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(B.v),) * 2).tocsr()
    A = ((A + A.T) > 0).astype(float)
    deg = np.asarray(A.sum(1)).ravel()[:, None]
    flat = (np.clip((B.v[:, 2] - 0.04) / 0.02, 0, 1) * np.clip((B.v[:, 1] - 1.22) / 0.02, 0, 1) * np.clip((1.36 - B.v[:, 1]) / 0.02, 0, 1) * np.clip((np.abs(B.v[:, 0]) - 0.05) / 0.02, 0, 1))[:, None]
    for _ in range(14):
        B.v = B.v + (A @ B.v / deg - B.v) * 0.6 * flat
    s = B.v.copy()
    for _ in range(40):
        s = s + (A @ s / deg - s) * 0.6
    y, ax = B.v[:, 1], np.abs(B.v[:, 0])
    k = np.clip((1.50 - y) / 0.05, 0, 1) * np.clip((0.56 - ax) / 0.04, 0, 1) * np.clip((y - 0.42) / 0.06, 0, 1)
    d = ((B.v - s) * B.n).sum(1)
    B.cave = np.clip(d / 0.006, -1, 1) * k
    d = np.clip(d, -0.014, 0.014)
    B.v = B.v + B.n * (d * much * k)[:, None]
    B.n = body.normals(B.v, B.f)
    B.tree = cKDTree(B.v)


def hood(sk, B):
    """A tall hood close to the head, a narrow night in it, and a mantle in one piece with it: over the left shoulder down to the chest, the right shoulder stays bare."""
    h = sk["Head"]
    F = S.Field((-0.40, 1.24, -0.27), (0.29, 1.98, 0.26), 0.0042)
    p = F.p
    x, y, z = -p[..., 0], p[..., 1], p[..., 2]  # the covered shoulder is at -x, the other arm is the raised one
    q = p - [0, h[1], h[2]]
    head = S.ball(q, (0, 0.100, 0.004), (0.104, 0.160, 0.134))
    peak = S.cone(q, (0, 0.17, 0.004), (0, 0.262, -0.046), 0.070, 0.016)
    chin = S.cone(q, (0, 0.03, 0.050), (0.012, -0.095, 0.052), 0.082, 0.060)
    neck = S.cone(q, (0, 0.02, -0.02), (0, -0.09, -0.03), 0.106, 0.118)
    d = S.smin(S.smin(S.smin(head, peak, 0.06), neck, 0.05), chin, 0.05)
    ang = np.arctan2(x, z)
    skin = np.minimum(B.dist(p), 0.12)
    edge = y - np.interp(x, [-0.20, -0.10, 0.0, 0.10, 0.20, 0.27, 0.33], [1.550, 1.470, 1.392, 1.322, 1.272, 1.270, 1.36])  # where the mantle ends, slanting over the chest
    edge = np.where(z < 0.0, np.maximum(edge, y - 1.36 - 0.1 * np.abs(x)), edge) + 0.007 * np.sin(x * 70 + 1.0)
    roll = 0.006 * np.exp(-(edge / 0.012) ** 2)
    way = y * 0.80 + x * 0.55  # the folds run from the throat over the shoulder
    fold = 0.016 * S.ridged(np.stack([way, (x - y * 0.6) * 0.12, z * 0.25], -1), 17, 5) * np.clip((x + 0.16) / 0.1, 0.2, 1)
    mantle = np.maximum(np.maximum(skin - 0.021 - fold - roll, -edge), np.maximum(x - 0.335, y - 1.545))
    fd = 0.005 * S.ridged(p * [1.0, 0.30, 1.0], 13, 6) + 0.010 * np.clip((1.64 - y) / 0.10, 0, 1) * S.ridged(np.stack([ang * 0.10, y + 0.05 * np.cos(ang) - 0.12 * x, z * 0], -1), 17, 8)
    d = np.maximum(d - fd, -(y - 1.455))
    all_ = S.smin(d, mantle, 0.045)
    cavity = np.maximum(d + 0.0085, -(y - 1.50))
    # the way he looks out: a tall drop, pointed above, closing at the throat
    open_ = S.ball(q, (0, 0.062, 0.160), (0.056, 0.112, 0.150))
    open_ = S.smin(open_, S.cone(q, (0, 0.14, 0.17), (0, 0.205, 0.11), 0.036, 0.004), 0.03)
    open_ = S.smin(open_, S.cone(q, (0, 0.00, 0.16), (0.006, -0.070, 0.16), 0.040, 0.012), 0.03)
    F.d = np.maximum(all_, np.maximum(-cavity, -open_))
    F.d = np.minimum(F.d, np.maximum(S.cone(q, (0, 0.205, -0.010), (0, 0.254, -0.044), 0.040, 0.016), all_))  # the peak is filled, no hole behind
    m = F.mesh(19000)
    k = np.clip((m["v"][:, 1] - 1.505) / 0.075, 0, 1) * np.clip((0.17 - np.abs(m["v"][:, 0])) / 0.03, 0, 1)
    W = B.weights(m["v"])[:, :len(sk.names)]
    for n in ("Head", "Neck"):
        W[:, sk.index["Chest"]] += W[:, sk.index[n]]
        W[:, sk.index[n]] = 0
    W *= (1 - k)[:, None]
    W[:, sk.index["Head"]] = k
    axis = m["v"] - np.stack([m["v"][:, 0] * 0, np.clip(m["v"][:, 1], 1.47, h[1] + 0.12), m["v"][:, 0] * 0 + h[2] - 0.01], 1)
    inside = ((m["n"] * axis).sum(1) < 0.01) & (np.abs(m["v"][:, 0]) < 0.12) & (m["v"][:, 1] > 1.47)  # the night in the hood
    return T.colours(m, 0.0, inside.astype(float)), W


def legs(B, sk, side):
    """Dark trousers, wide above the knee, bound below it, soft boots."""
    lo, hi = (min(side * -0.02, side * 0.27), -0.005, -0.18), (max(side * -0.02, side * 0.27), 1.075, 0.23)
    F = S.Field(lo, hi, 0.0042)
    p = F.p
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    d = B.dist(p, side)
    ang = np.arctan2(z, (x - side * 0.055) * side)
    wide = 0.004 + 0.007 * np.exp(-((y - 0.50) / 0.06) ** 2)
    fold = 0.004 * S.ridged(np.stack([x * 0.4, y + 0.05 * np.sin(ang), z * 0.4], -1), 17, 21) * np.clip((y - 0.40) / 0.06, 0, 1) * np.clip((0.60 - y) / 0.08, 0, 1)
    bind = 0.005 * (1 - np.abs(((y + 0.018 * np.sin(ang * 1.0)) / 0.030) % 1 * 2 - 1)) * np.clip((0.43 - y) / 0.02, 0, 1) * np.clip((y - 0.11) / 0.02, 0, 1)
    F.d = d - wide - fold - bind
    F.d = S.smin(F.d, S.ball(p, (side * 0.045, 0.036, 0.075), (0.040, 0.034, 0.085)), 0.02)
    F.d = np.maximum(F.d, np.maximum(y - 1.045, np.where(y > 0.93, 0.0, -0.014) - x * side))
    m = F.mesh(9000)
    T.colours(m)
    k = np.clip((m["v"][:, 1] - 0.50) / 0.1, 0, 1)  # above the knee the cloth is tight: the muscles are drawn on it
    m["col"][:, 1] = m["col"][:, 1] * (1 - k) + k * (0.5 + 0.5 * np.clip(B.cave[B.tree.query(m["v"])[1]] * 2.2, -1, 1))
    return m, T.only(B.weights(m["v"], side=side), sk, side)


def belt(B, sk):
    F = S.Field((-0.22, 0.93, -0.19), (0.22, 1.12, 0.20), 0.0034)
    p = F.p
    d = B.dist(p)
    y = p[..., 1] - 0.06 * p[..., 0]
    turn_ = ((y + 0.004 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 3)) / 0.019) % 1  # a sash wound three times
    F.d = np.maximum(d - 0.006 - 0.007 * np.sin(np.pi * turn_) ** 0.7, np.abs(y - 1.036) - 0.028)
    F.d = S.smin(F.d, S.ball(p, (0.050, 1.040, 0.128), (0.026, 0.022, 0.020)), 0.006)  # and its knot
    m = F.mesh(5000)
    W = B.weights(m["v"])
    for n in ("Hip_L", "Hip_R", "Knee_L", "Knee_R"):
        W[:, sk.index["Hips"]] += W[:, sk.index[n]]
        W[:, sk.index[n]] = 0
    return T.colours(m), W


def bracer(B, sk, side):
    F = S.Field((min(side * 0.40, side * 0.62), 1.37, -0.08), (max(side * 0.40, side * 0.62), 1.54, 0.10), 0.0030)
    p = F.p
    d = B.dist(p)
    ax = np.abs(p[..., 0])
    a = np.arctan2(p[..., 1] - 1.45, p[..., 2] - 0.01)
    s = ax + 0.010 * np.sin(a + 0.5)
    F.d = np.maximum(d - 0.0035 - 0.0055 * ((s / 0.020) % 1) ** 1.5, np.abs(s - 0.505) - 0.066)
    m = F.mesh(4200)
    return T.colours(m), T.only(B.weights(m["v"]), sk, side)


def cape_bones(sk):
    out = []
    for c, a in enumerate(CAPE):
        for j in range(6):
            r = 0.165 + 0.026 * j
            out.append({"name": "Lock_%d_%d" % (c, j), "parent": "Chest" if j == 0 else "Lock_%d_%d" % (c, j - 1),
                        "at": [float(np.sin(a) * r * 1.15), 1.455 - 0.225 * j, float(np.cos(a) * r - 0.01)]})
    return out


def cape(sk):
    cols, rows = 85, 34
    a = np.linspace(np.radians(64), np.radians(296), cols)
    v, uv, W = [], [], []
    ca = CAPE % (2 * np.pi)
    order = np.argsort(ca)
    for r in range(rows):
        t = r / (rows - 1)
        y = 1.490 - 0.035 * min(t * 6, 1) - 1.17 * t
        for i, b in enumerate(a):
            deep = np.sin(b * 11.0 + 0.6 * np.sin(b * 3)) * 0.5 + np.sin(b * 23.0) * 0.18
            R = 0.150 + 0.045 * min(t * 5, 1) + 0.16 * t + deep * 0.050 * min(t * 1.6, 1)
            yy = y + 0.05 * np.sin(b * 5.3) * t * t
            v.append((np.sin(b) * R * 1.22, yy, np.cos(b) * R - 0.012))
            uv.append((i / (cols - 1), t))
            w = np.zeros(len(sk.names))
            k = np.interp(b, ca[order], np.arange(9))
            j = np.clip((1.455 - yy) / 0.225, 0, 4.999)
            for c, g in ((int(k), 1 - k % 1), (min(int(k) + 1, 8), k % 1)):
                for q, h in ((int(j), 1 - j % 1), (int(j) + 1, j % 1)):
                    w[sk.index["Lock_%d_%d" % (order[c], q)]] += g * h
            W.append(w)
    f = []
    for r in range(rows - 1):
        for i in range(cols - 1):
            k = r * cols + i
            f += [[k, k + 1, k + cols + 1], [k, k + cols + 1, k + cols]]
    v, f = np.array(v), np.array(f)
    n = body.normals(v, f)
    if (n * (v - [0, 0, 0]) * [1, 0, 1]).sum(1).mean() < 0:
        f, n = f[:, ::-1], -n
    m = {"v": v, "f": f, "n": n, "uv": np.array(uv), "ao": np.ones(len(v)), "edge": np.full(len(v), .5)}
    return T.colours(m, 2.0), np.array(W)


def with_flap(sk, m, W):
    """A long cloth hangs from the belt in front."""
    import rags
    for f in rags.skirt(sk)[-3:-1]:
        n = len(f["v"])
        k = f["col"][:, 1]
        x = f["v"][:, 0]
        add = {"v": f["v"] + [0, 0, 0.022], "f": f["f"], "n": f["n"], "uv": np.stack([0.5 + x * 0.9, k], 1), "ao": f["col"][:, 0], "edge": np.full(n, .5)}
        add = T.colours(add, 2.0)
        b = len(m["v"])
        m = {**{q: np.concatenate([m[q], add[q]]) for q in ("v", "n", "uv", "col")}, "f": np.concatenate([m["f"], add["f"] + b])}
        W = np.concatenate([W, f["W"]])
    return m, W


def nib():
    """A pole and a blade like the nib of a pen: slit, breathing hole, two shoulders. Grip at the origin, point along +y."""
    F = S.Field((-0.13, -0.62, -0.035), (0.13, 1.42, 0.035), 0.0045)
    p = F.p
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = np.abs(x)
    t = (y - 0.62) / 0.78
    w = np.interp(t, [0, 0.10, 0.30, 0.42, 0.70, 1.0], [0.020, 0.052, 0.092, 0.080, 0.036, 0.002])
    F.d = np.maximum(np.maximum(np.abs(z - 0.10 * x * x / 0.09) - 0.013 * np.clip(1 - ax / np.maximum(w, 1e-3), 0, 1) ** 0.6 - 0.001, (ax - w) * 0.7), np.maximum(-t, t - 1) * 0.6)
    F.carve(np.maximum(np.maximum(ax - 0.0028, 0.98 - y), y - 1.37), 0.001)
    F.carve(np.hypot(x, y - 0.955) - 0.019, 0.002)
    pole = S.cone(p, (0, -0.60, 0), (0, 0.66, 0), 0.0125, 0.0145)
    F.d = S.smin(F.d, pole - 0.003 * (np.abs((y / 0.05) % 1 - 0.5) < 0.08), 0.008)
    F.d = S.smin(F.d, S.ball(p, (0, 0.62, 0), (0.030, 0.040, 0.026)), 0.008)
    F.spike((0, -0.58, 0), (0, -1, 0), 0.04, 0.014)
    return T.colours(F.mesh(6000), 1.0)


def main(path):
    move = {"Arm_R": np.array([0.034, 0.004, 0]), "Arm_L": np.array([-0.034, 0.004, 0])}
    sk = body.Skeleton(move=move)
    B = T.Body(SHAPE, sk, None, head_scale=0.98, girth=1.12, plain=True)
    sharpen(B, 1.9)
    np.savez("/tmp/w/scribe_body.npz", v=B.v, n=B.n, f=B.f)
    parts = [hood(sk, B), legs(B, sk, 1), legs(B, sk, -1), belt(B, sk), bracer(B, sk, 1), bracer(B, sk, -1)]
    extra = cape_bones(sk) + [{"name": "Blade", "parent": "Hand_L", "at": T.BLADE_AT.tolist()}]
    for b in extra:
        sk.index[b["name"]] = len(sk.names)
        sk.names.append(b["name"])
        sk.at = np.vstack([sk.at, b["at"]])
        sk.parent.append(sk.index[b["parent"]])
    wide = lambda W: np.pad(W, ((0, 0), (0, len(sk.names) - W.shape[1])))
    B.W = wide(B.W)
    out = Writer(sk.names)
    boxed = [box_uv({**m, "W": wide(W)}, 3.0) for m, W in parts]
    A = weld(*[{k: b[k] for k in ("v", "n", "f", "uv", "col", "W")} for b in boxed])
    out.add("armour", A, A["W"])
    eye = {s: B.raw["v"][np.unique(B.raw["quads"][B.raw["part"] == "helper-%s-eye" % s])] for s in "lr"}
    mid = (eye["l"].mean(0) + eye["r"].mean(0)) / 2
    y = B.v[:, 1]
    f = B.f[~(y < 1.00)[B.f].all(1)]
    keep, inv = np.unique(f, return_inverse=True)
    head = np.clip((y[keep] - sk["Head"][1] + 0.115) / 0.05, 0, 1)
    m = {"v": B.v[keep], "n": B.n[keep], "f": inv.reshape(-1, 3), "uv": B.v[keep][:, [0, 1]] * 3, "uv2": T.face_uv(B.v[keep], mid),
         "col": np.stack([np.ones(len(keep)), B.cave[keep] * 0.5 + 0.5, head, np.clip(B.n[keep][:, 2] / 0.25, 0, 1)], 1), "shapes": {k: d[keep] for k, d in B.shapes.items()}}
    d = cKDTree(A["v"]).query(m["v"])[0]
    m["col"][:, 0] = np.clip(d / 0.03, 0, 1) * 0.35 + 0.65
    out.add("skin", m, B.W[keep])
    es = []
    for s in "lr":
        q = B.raw["quads"][B.raw["part"] == "helper-%s-eye" % s]
        u, inv = np.unique(q, return_inverse=True)
        v = B.raw["v"][u]
        q, (v,) = S.subdivide(inv.reshape(-1, 4), [v])
        c = (v.max(0) + v.min(0)) / 2
        f = body.split(q)
        r = (v[:, 0].max() - v[:, 0].min()) / 2
        es.append({"v": v, "n": body.normals(v, f), "f": f, "uv": (v[:, :2] - c[:2]) / r * [0.5, -0.5] + 0.5, "col": np.tile([1, .5, 0, 4.0], (len(v), 1))})
    m = weld(*es)
    out.add("eyes", m, wide(T.rigid(body.Skeleton(), m, "Head")))
    m, W = cape(sk)
    m, W = with_flap(sk, m, W)
    out.add("cloth", m, W)
    m = box_uv(nib(), 3.0)
    m["v"], m["n"] = m["v"][:, [2, 0, 1]] + T.BLADE_AT, m["n"][:, [2, 0, 1]]
    out.add("sword", {k: m[k] for k in ("v", "n", "f", "uv", "col")}, T.blade_w(m, sk))
    raw = body.Skeleton()
    out.save(path, {"extra": extra, "rest": {n: raw.at[i].tolist() for i, n in enumerate(raw.names)}, "above": {n: raw.names[raw.parent[i]] if raw.parent[i] >= 0 else "" for i, n in enumerate(raw.names)}, "move": {"Arm_R": [0.034, 0.004, 0], "Arm_L": [-0.034, 0.004, 0]}, "marks": {"mid": mid.tolist()}})


if __name__ == "__main__":
    main(sys.argv[1])
