"""Her armour, skull and sword, put together out of single plates (plates.py)."""
import os
import numpy as np
import body, sculpt as S
import plates as P
from plates import Limb, plate, thorn, rivet, join


class Round(Limb):
    """A limb that is a plain form, not a body: r(s, a) given."""
    def __init__(self, at, front, side, along, r):
        self.at, self.f, self.d, self.l, self.fn = at, np.array(front, float), np.array(side, float), np.array(along, float), r

    def r(self, s, a):
        return self.fn(s, a)


def limbs(B, sk):
    v = B.v
    own = lambda names: B.W[:, [sk.index[n] for n in names]].sum(1)
    arms = own(["Arm_L", "Arm_R", "Elbow_L", "Elbow_R", "Hand_L", "Hand_R"])
    L = {}
    L["torso"] = Limb(v, lambda s: np.stack([s * 0, s, np.interp(s, [0.9, 1.05, 1.2, 1.4, 1.5], [0.0, 0.0, 0.005, -0.005, -0.02])], -1), (0, 0, 1), (1, 0, 0), (0, 1, 0), 0.88, 1.50, (1.3, 1.6), (arms < 0.35) & (np.abs(v[:, 0]) < 0.21))
    L["arm"] = Limb(v, lambda s: np.stack([s, np.interp(s, [0.13, 0.36, 0.60], [1.458, 1.452, 1.450]), np.interp(s, [0.13, 0.36, 0.60], [-0.010, -0.008, 0.016])], -1), (0, 1, 0), (0, 0, 1), (1, 0, 0), 0.12, 0.62, (1.6, 2.0), arms > 0.3)
    leg = own(["Hip_R", "Knee_R", "Foot_R"]) > 0.4
    L["leg"] = Limb(v, lambda s: np.stack([np.interp(s, [0.10, 0.60, 0.95], [0.040, 0.053, 0.082]), s, np.interp(s, [0.10, 0.35, 0.60, 0.95], [-0.036, -0.022, -0.004, 0.004])], -1), (0, 0, 1), (1, 0, 0), (0, 1, 0), 0.08, 0.96, (1.3, 1.8), leg & (v[:, 0] > 0))
    return L


def point(k, deep):
    """An edge that runs out into a point in its middle."""
    return lambda u: k + deep * (1 - np.abs(u * 2 - 1)) ** 1.25


def torn(f, much, seed, freq=7):
    r = np.random.default_rng(seed)
    x = np.linspace(0, 1, freq * 4 + 1)
    y = 1.5 * r.uniform(-1, 1, len(x)) + 1.6 * np.where(np.arange(len(x)) % 2, 1, -1) * r.random(len(x)) ** 1.5  # chipped and jagged, not wavy
    return lambda u: (f(u) if callable(f) else f) + much * np.interp(u, x, y)


def cuirass(B, sk, L, rng):
    T, out = L["torso"], []
    # back and shoulder blades first, then the breast, then the lames that slide over the belly
    out.append(plate(T, 1.25, 2 * np.pi - 1.25, 1.17, lambda u: 1.462 - 0.075 * np.abs(np.cos(u * np.pi)) ** 3, 0.007, 0.0, keel=0.007, keel_w=0.03, nu=46, nv=16, seed=1, under=0.6))
    neck = lambda u: 1.375 + 0.052 * np.abs(u * 2 - 1) ** 1.3
    out.append(plate(T, -1.42, 1.42, 1.205, neck, 0.006, 0.002, nu=54, nv=20, seed=2, under=0.55, dent=0.0006))
    for sg in (-1, 1):  # the breast itself: one smooth hammered bowl each, a rolled rim round it
        a = (0.045, 1.13) if sg > 0 else (-1.13, -0.045)
        lo = lambda u, sg=sg: 1.232 - 0.026 * np.sin(np.pi * u) + 0.014 * (u if sg > 0 else 1 - u)
        hi = lambda u, sg=sg: 1.362 + 0.026 * np.sin(np.pi * u) ** 0.8 + 0.010 * (u if sg > 0 else 1 - u)
        out.append(plate(T, *a, lo, hi, 0.0130, 0.0, bulge=0.0100, nu=34, nv=26, bead=0.0046, dent=0.0019, seed=3 + sg, under=1.0))
    out.append(plate(T, -1.50, 1.50, lambda u: 1.246 - 0.016 * np.abs(np.sin(2 * np.pi * u)), point(1.200, -0.026), 0.0100, 0.0050, keel=0.004, keel_w=0.035, nu=46, nv=8, seed=8, under=0.45))
    for sg in (-1, 1):  # jagged leaves climb round the ribs and hold the bowls from below
        for i in range(3):
            a = (0.52 + 0.20 * i, 1.72) if sg > 0 else (-1.72, -0.52 - 0.20 * i)
            up = lambda u, sg=sg, i=i: 1.262 + 0.022 * i + 0.034 * (u if sg > 0 else 1 - u) ** 1.4
            lo = lambda u, sg=sg, up=up: up(u) - 0.006 - 0.055 * np.minimum(1, 2.2 * (u if sg > 0 else 1 - u))  # runs out into a point in front
            out.append(plate(T, *a, lo, torn(up, 0.0035, 70 + i + 5 * (sg > 0), 5), 0.0245 - 0.0030 * i, 0.0050, nu=26, nv=7, bead=0.0026, dent=0.0016, seed=70 + i + sg, under=0.35))
        for i in range(4):
            q = sg * (0.80 + 0.24 * i)
            out.append(thorn(T.point(np.array([1.262 + 0.012 * i]), np.array([q]), np.array([0.026]))[0], (np.sin(q), 0.9, np.cos(q)), 0.024 + 0.005 * i, 0.0062, (0, 0.6, 0), seed=i))
    for sg in (-1, 1):  # over the collarbones up to the neck, in two leaves
        a = (0.10, 1.22) if sg > 0 else (-1.22, -0.10)
        for i, (lo, hi, k) in enumerate(((1.358, 1.418, 0.0050), (1.392, 1.446, 0.0090))):
            f = lambda u, sg=sg, lo=lo: lo + 0.030 * (u if sg > 0 else 1 - u) ** 1.5
            g = lambda u, sg=sg, hi=hi: hi + 0.006 * np.sin(np.pi * u) + 0.012 * (u if sg > 0 else 1 - u)
            out.append(plate(T, *a, torn(f, 0.0015, 50 + i), g, k, 0.0, nu=24, nv=9, bead=0.0026, seed=50 + i + sg, under=0.8, dent=0.0012))
    out.append(plate(T, -0.17, 0.17, point(1.352, -0.045), 1.432, 0.0165, 0.0, keel=0.0060, keel_w=0.25, nu=14, nv=16, bead=0.0026, seed=56, under=1.0))
    K = Round(lambda s: np.stack([s * 0, s, -0.016 - 0.22 * (s - 1.47)], -1), (0, 0, 1), (1, 0, 0), (0, 1, 0), lambda s, a: 0.0560 + 0.004 * np.abs(np.sin(a)) + 1.1 * np.maximum(1.462 - s, 0) ** 1.35 * 3)
    for i in range(4):
        y = 1.430 + 0.019 * i
        out.append(plate(K, -np.pi, np.pi, y - 0.006, torn(point(y + 0.022, 0.010), 0.0012, 57 + i), 0.0060 - 0.0010 * i, 0.0045, keel=0.003, keel_w=0.04, nu=44, nv=5, bead=0.0016, seed=57 + i, under=0.3))
    for i in range(7):  # belly: each lame lies over the next lower one, points in the middle
        y = 1.232 - 0.043 * i
        out.append(plate(T, -1.72, 1.72, y + 0.022, torn(point(y - 0.030, -0.030), 0.0020, 20 + i), 0.0050 + 0.0006 * i, 0.0070, keel=0.0050, keel_w=0.035, nu=44, nv=7, seed=20 + i, under=0.25))
        out.append(plate(T, 1.62, 2 * np.pi - 1.62, y + 0.022, torn(point(y - 0.030, -0.022), 0.0020, 40 + i), 0.0042 + 0.0006 * i, 0.0070, keel=0.006, keel_w=0.04, nu=36, nv=7, seed=40 + i, under=0.25))
        for a in (-1.62, 1.62, -1.40, 1.40):
            p = T.point(np.array([y - 0.012]), np.array([a]), np.array([0.0125]))[0]
            out.append(rivet(p, [np.sin(a), 0.1, np.cos(a)]))
    for i in range(5):  # thorns along the spine
        y = 1.17 + 0.058 * i
        p = T.point(np.array([y]), np.array([np.pi]), np.array([0.012]))[0]
        out.append(thorn(p, (0, 0.55, -1), 0.055 + 0.012 * i, 0.0085, (0, 0.5, 0), seed=i))
    # a collar of torn standing plates, open in front
    C = Round(lambda s: np.stack([s * 0, s, -0.016 - 0.2 * (s - 1.44)], -1), (0, 0, 1), (1, 0, 0), (0, 1, 0), lambda s, a: 0.086 + 0.030 * np.abs(np.sin(a)) + 0.25 * np.maximum(s - 1.44, 0))
    for i, a in enumerate(np.linspace(1.75, 2 * np.pi - 1.75, 7)):
        h = 0.040 + 0.030 * (abs(a - np.pi) < 1.4)
        out.append(plate(C, a - 0.36, a + 0.36, 1.425, point(1.448, h), 0.002 + 0.003 * (i % 2), 0.006, keel=0.004, keel_w=0.12, nu=12, nv=7, seed=60 + i, under=0.3))
    m = join(out)
    W = B.weights(m["root"], k=10)
    drop = [n for n in ("Hip_L", "Hip_R", "Knee_L", "Knee_R", "Arm_L", "Arm_R", "Elbow_L", "Elbow_R")]
    for n in drop:
        W[:, sk.index["Hips" if "Hip" in n or "Knee" in n else "Chest"]] += W[:, sk.index[n]]
        W[:, sk.index[n]] = 0
    return m, W


def arm(B, sk, L, rng):
    A, out = L["arm"], []
    full = 2 * np.pi
    for i in range(5):  # upper arm: closed rings, each over the next
        x = 0.150 + 0.036 * i
        out.append(plate(A, -np.pi + 0.10, np.pi - 0.10, x, torn(point(x + 0.043, 0.020), 0.002, 80 + i), 0.0040, 0.0085, keel=0.0050, keel_w=0.03, nu=40, nv=7, seed=80 + i, under=0.25))
        for a in (-0.75, 0.75):
            p = A.point(np.array([x + 0.028]), np.array([a]), np.array([0.0090]))[0]
            out.append(rivet(p, [0.1, np.cos(a), np.sin(a)]))
        if i > 1:
            p = A.point(np.array([x + 0.030]), np.array([-0.25]), np.array([0.010]))[0]
            out.append(thorn(p, (0.55, 1, -0.3), 0.036 + 0.006 * i, 0.0075, (0.4, 0, 0), seed=i))
    # elbow: a cop with a long point backwards, wings to both sides
    E = Round(lambda s: np.stack([s, s * 0 + 1.452, s * 0 - 0.006], -1), (0, 0, -1), (0, 1, 0), (1, 0, 0), lambda s, a: np.maximum(0.051 - 7.0 * (s - 0.365) ** 2, 0.040))
    E.d = np.array([0, 1.0, 0])
    out.append(plate(E, -1.75, 1.75, lambda u: 0.322 - 0.016 * np.sin(np.pi * u), lambda u: 0.408 + 0.016 * np.sin(np.pi * u), 0.002, 0.004, keel=0.013, keel_w=0.16, bulge=0.006, nu=34, nv=14, bead=0.0026, seed=90, under=0.9))
    for i, x in enumerate((0.330, 0.352, 0.374, 0.396)):  # narrow rings let the arm bend
        out.append(plate(A, -np.pi + 0.06, np.pi - 0.06, x, x + 0.028, 0.0035, 0.0035, nu=34, nv=3, seed=101 + i, under=0.3, bead=0.0012))
    out.append(thorn((0.366, 1.455, -0.064), (-0.10, 0.25, -1), 0.100, 0.0115, (0, 0.55, 0), 7, 9, seed=1))
    out.append(thorn((0.350, 1.490, -0.046), (-0.15, 0.8, -0.7), 0.055, 0.0085, (0, 0.3, 0), seed=2))
    out.append(thorn((0.392, 1.480, -0.050), (0.25, 0.7, -0.9), 0.045, 0.0080, (0, 0.3, 0), seed=3))
    # forearm: long splints under a gutter plate, a flared cuff
    out.append(plate(A, -np.pi + 0.08, np.pi - 0.08, 0.405, 0.585, 0.0035, 0.0, nu=40, nv=16, seed=92, under=0.4))
    for i, x in enumerate((0.412, 0.452, 0.492, 0.532)):
        out.append(plate(A, -1.75, 1.75, x, torn(point(x + 0.046, 0.026), 0.002, 93 + i), 0.0085, 0.0100, keel=0.0062, keel_w=0.05, nu=32, nv=7, seed=93 + i, under=0.22))
        p = A.point(np.array([x + 0.060]), np.array([0.0]), np.array([0.022]))[0]
        out.append(thorn(p, (0.9, 1, -0.15), 0.036 + 0.004 * i, 0.0072, (0.2, 0.2, 0), seed=i))
        for a in (-1.25, 1.25):
            p = A.point(np.array([x + 0.030]), np.array([a]), np.array([0.0145]))[0]
            out.append(rivet(p, [0.1, np.cos(a), np.sin(a)]))
    out.append(plate(A, -np.pi + 0.3, np.pi - 0.3, 0.560, point(0.606, 0.020), 0.007, 0.012, keel=0.004, keel_w=0.05, nu=34, nv=7, bead=0.0022, seed=99, under=0.3))
    m = join(out)
    W = B.weights(m["root"], side=1)
    # hand: knuckle plates and finger lames, clawed
    far = []
    H = Round(lambda s: np.stack([s, s * 0 + 1.445, s * 0 + 0.020], -1), (0, 1, 0), (0, 0, 1), (1, 0, 0), lambda s, a: 0.0245 + 0.018 * np.abs(np.sin(a)) ** 1.5)
    for i, x in enumerate((0.596, 0.618, 0.640)):
        far.append(plate(H, -1.45, 1.45, x, torn(point(x + 0.026, 0.008), 0.001, 110 + i), 0.0015, 0.005, keel=0.003, keel_w=0.08, nu=16, nv=4, rim=0.6, seed=110 + i, under=0.3))
    for fg, r in (("Index", 0.0092), ("Middle", 0.0095), ("Ring", 0.0092), ("Little", 0.0082), ("Thumb", 0.0105)):
        J = [sk["Left%s%s" % (fg, k)] for k in (("Metacarpal", "Proximal", "Distal") if fg == "Thumb" else ("Proximal", "Intermediate", "Distal"))] + [sk["J_Bip_L_%s3_end" % fg]]
        for k in range(1 if fg == "Thumb" else 0, 3):
            a, b = J[k], J[k + 1]
            way = (b - a) / np.linalg.norm(b - a)
            up = np.array([0, 1.0, 0]) - way * way[1]
            up /= np.linalg.norm(up)
            G = Round(lambda s, a=a, way=way: a + np.asarray(s)[..., None] * way, up, np.cross(way, up), way, lambda s, q, r=r, k=k: s * 0 + r - 0.0007 * k)
            G.d = np.cross(way, up)
            long = np.linalg.norm(b - a)
            far.append(plate(G, -1.7, 1.7, -0.003, point(long * 0.92, 0.005), 0.0008, 0.0022, keel=0.0018, keel_w=0.12, nu=8, nv=3, rim=0.42, bead=0.0006, thick=0.0012, dent=0, seed=120 + k, under=0.35))
        d = J[3] - J[2]
        far.append(thorn(J[3] - d * 0.35 + [0, 0.002, 0], d, 0.040, 0.0072, (0, -0.35, 0), 6, 5, seed=1))
    h = join(far)
    return join([m, h]), np.concatenate([W, B.weights(h["root"], side=1)])


def shoulder(sk, L, rng, plain=False):
    """Layers of plates over the joint, thorns on their keels. plain = only what looks out under the skull."""
    out = []
    D = Round(lambda s: np.stack([s, 1.462 - 0.28 * (s - 0.12), s * 0 - 0.008], -1), (0, 1, 0), (0, 0, 1), (1, 0, 0), lambda s, a: 0.082 - 3.4 * np.maximum(s - 0.125, 0) ** 2 - 2.2 * np.maximum(0.125 - s, 0) ** 2 * 4)
    for i in range(2 if plain else 4):
        x = 0.236 - 0.045 * i
        k = 0.0015 + 0.0060 * i
        wide = 1.95 - 0.06 * i
        out.append(plate(D, -wide, wide, x - 0.014, torn(point(x + 0.040, 0.030), 0.003, 130 + i), k, 0.013, keel=0.010, keel_w=0.07, nu=40, nv=9, bead=0.0026, dent=0.0014, seed=130 + i, under=0.25))
        for a in (-1.2, 1.2):
            out.append(rivet(D.point(np.array([x + 0.022]), np.array([a]), np.array([k + 0.0085]))[0], [0.1, np.cos(a), np.sin(a)], 0.004))
        if plain:
            continue
        for a, lg in ((0.0, 0.125), (-0.80, 0.085), (0.80, 0.085)):
            p = D.point(np.array([x + 0.022]), np.array([a]), np.array([k + 0.010 + 0.006 * (a == 0)]))[0]
            out.append(thorn(p, (0.50, np.cos(a) * 1.1, np.sin(a)), lg * (0.72 + 0.14 * i), 0.0135 if a == 0 else 0.0100, (-0.1, 0.45, 0), 7, 8, seed=i))
    m = join(out)
    W = np.zeros((len(m["v"]), len(sk.names)))
    W[:, sk.index["Arm_R"]] = 0.62
    W[:, sk.index["LeftShoulder"]] = 0.38
    return m, W


SKULL_AT = np.array([0.196, 1.532, 0.012])


def turned(v, yaw, pitch, roll=0.0):
    c, s = np.cos(yaw), np.sin(yaw)
    Y = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    c, s = np.cos(pitch), np.sin(pitch)
    X = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    c, s = np.cos(roll), np.sin(roll)
    Z = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
    return v @ (Y @ X @ Z).T


def beast(sk):
    """The horned helmet of a dead beast (parts/skull.npz, made ready by found.py). Its long snout is pushed back and broadened here."""
    q = np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "parts", "skull.npz"))
    v, n = q["v"].astype(float), q["n"].astype(float)
    front, top = v[:, 2].max(), v[:, 1].max()
    z0 = front - 0.95 * 0.5 * np.ptp(v[:, 2])
    t = np.clip((v[:, 2] - z0) / (front - z0), 0, 1)
    face = t * np.clip((0.42 - v[:, 1]) / 0.25, 0, 1)
    v[:, 2] -= 0.42 * (front - z0) * face ** 1.3 * 1.0
    v[:, 0] *= 1 + 0.55 * face
    v[:, 1] += 0.10 * face
    k = 0.215 / np.ptp(v[:, 0])
    v *= k
    m = {"v": turned(v - [0, 0.02, 0.015], 0.42, 0.10, -0.05) + SKULL_AT, "n": turned(n, 0.42, 0.10, -0.05), "f": q["f"].astype(int), "ao": q["ao"].astype(float), "edge": q["edge"] * 0.75, "uv": np.stack([v[:, 0] + v[:, 2] * 0.6, v[:, 1]], 1) * 3, "bone": np.full(len(v), 0.12)}
    W = np.zeros((len(v), len(sk.names)))
    W[:, sk.index["Arm_R"]] = 0.18
    W[:, sk.index["LeftShoulder"]] = 0.82
    return m, W


def skull(sk, rng, step=0.0023):
    """A real dead head, half man, half beast: brain case, brow, deep slanting sockets, nose hole, cheekbones, two rows of long teeth, an open jaw, horns."""
    F = S.Field((-0.115, -0.165, -0.150), (0.115, 0.125, 0.125), step)
    p = F.p
    q = np.stack([np.sqrt(p[..., 0] ** 2 + 1e-6), p[..., 1], p[..., 2]], -1)
    d = S.ball(p, (0, 0.036, -0.034), (0.076, 0.064, 0.096))
    d = S.smin(d, S.ball(p, (0, 0.002, 0.036), (0.066, 0.046, 0.050)), 0.02)                               # the mass of the face
    d = S.smin(d, S.ball(p, (0, 0.044, 0.030), (0.056, 0.034, 0.044)), 0.02)                              # forehead
    d = S.smin(d, S.cone(p, (0, -0.012, 0.028), (0, -0.044, 0.062), 0.036, 0.033), 0.012)                  # upper jaw
    d = S.smin(d, S.cone(q, (0.009, 0.020, 0.086), (0.066, 0.052, 0.050), 0.0085, 0.0100), 0.012)           # brow, wild
    d = S.smin(d, S.cone(q, (0.066, 0.052, 0.050), (0.076, 0.010, 0.022), 0.0095, 0.0085), 0.014)           # outer frame of the eye
    d = S.smin(d, S.cone(q, (0.020, -0.030, 0.082), (0.073, -0.024, 0.044), 0.0085, 0.0115), 0.014)         # cheekbone
    d = S.smin(d, S.cone(q, (0.068, -0.020, 0.046), (0.084, -0.002, -0.030), 0.0105, 0.0080), 0.012)        # its arch to the ear
    d = S.smin(d, S.cone(p, (0, 0.022, 0.082), (0, -0.004, 0.092), 0.0085, 0.0070), 0.006)                 # bridge of the nose
    jaw = S.cone(q, (0.075, -0.018, -0.022), (0.066, -0.092, -0.010), 0.0125, 0.0130)
    jaw = S.smin(jaw, S.cone(q, (0.066, -0.092, -0.010), (0.030, -0.128, 0.060), 0.0140, 0.0140), 0.010)
    jaw = S.smin(jaw, S.cone(q, (0.030, -0.128, 0.060), (0.0, -0.132, 0.072), 0.0140, 0.0155), 0.008)
    F.d = S.smin(d, jaw, 0.004)
    c, s = np.cos(0.42), np.sin(0.42)
    e = q - [0.041, 0.010, 0.074]
    e = np.stack([e[..., 0] * c + e[..., 1] * s, -e[..., 0] * s + e[..., 1] * c, e[..., 2]], -1)
    F.carve(S.ball(e, (0, 0, 0), (0.0315, 0.0225, 0.055)), 0.0012)                                         # sockets, deep, drawn up to the temple
    F.carve(S.cone(q, (0.0050, -0.002, 0.097), (0.0120, -0.026, 0.094), 0.0045, 0.0085), 0.0008)            # nose
    F.carve(S.ball(q, (0.066, -0.056, 0.030), (0.024, 0.026, 0.040)), 0.002)                               # hollow under the cheek
    F.carve(S.ball(q, (0.088, 0.030, -0.020), (0.012, 0.030, 0.034)), 0.008)                               # temple
    F.carve(np.maximum(S.ball(p, (0, -0.090, 0.030), (0.046, 0.030, 0.060)), -0.02 - p[..., 2]), 0.004)      # inside of the mouth
    # cracks: thin, a few, along the case
    for pts in ([(0.012, 0.100, 0.020), (0.022, 0.082, 0.052), (0.016, 0.066, 0.070), (0.028, 0.052, 0.074)], [(0.070, 0.070, -0.02), (0.074, 0.052, 0.012), (0.064, 0.058, 0.034)], [(-0.050, 0.094, -0.01), (-0.046, 0.080, 0.036), (-0.056, 0.064, 0.048)]):
        for a, b in zip(pts[:-1], pts[1:]):
            F.carve(S.cone(p, a, b, 0.0016, 0.0012), 0.0010)
    near = np.abs(F.d) < 0.01  # bone is not glass: broad facets, fine pores
    F.d[near] += 0.0010 * S.noise(p[near], 42, 5) + 0.0005 * S.noise(p[near], 120, 6)
    m = F.mesh(30000)
    m["uv"] = np.stack([np.arctan2(m["v"][:, 0], m["v"][:, 2]) * 0.09, m["v"][:, 1]], -1) * 3
    m["edge"] = np.clip((m["edge"] - 0.62) * 1.3, 0, 0.7)
    m["bone"] = np.ones(len(m["v"]))
    g = m["v"] * [1, 1, 1]
    g[:, 0] = np.abs(g[:, 0])
    h = g - [0.041, 0.010, 0.074]
    h = np.stack([h[:, 0] * c + h[:, 1] * s, -h[:, 0] * s + h[:, 1] * c, h[:, 2]], -1)
    pit = np.minimum.reduce([S.ball(h, (0, 0, -0.012), (0.0300, 0.0212, 0.050)), S.cone(g, (0.0050, -0.002, 0.093), (0.0120, -0.026, 0.090), 0.0050, 0.0090), S.ball(g, (0, -0.092, 0.020), (0.052, 0.034, 0.052))])
    m["ao"] = m["ao"] * (0.04 + 0.96 * np.clip((pit + 0.0015) / 0.004, 0, 1))  # black sockets, black mouth
    out = [m]
    add = lambda t, b: (t.update(bone=np.full(len(t["v"]), b)), out.append(t))
    R = np.random.default_rng(4)
    for i, a in enumerate(np.linspace(-1.30, 1.30, 11)):  # upper teeth hang, broad at the gum, two long fangs; lower ones stand between them
        g = np.array([0.046 * np.sin(a), -0.064 + 0.008 * a * a * 0.6, 0.040 + 0.051 * np.cos(a)])
        add(thorn(g, (0.10 * np.sin(a), -1, 0.05), (0.022 + 0.020 * (i in (3, 7)) + R.uniform(-0.003, 0.004)), 0.0070, (0, 0, -0.10), 6, 5, 0.9, seed=i), 1.0)
    for i, a in enumerate(np.linspace(-1.12, 1.12, 10)):
        g = np.array([0.041 * np.sin(a), -0.124 + 0.008 * a * a * 0.6, 0.034 + 0.047 * np.cos(a)])
        add(thorn(g, (0.08 * np.sin(a), 1, 0.05), (0.018 + 0.014 * (i in (2, 7)) + R.uniform(-0.003, 0.003)), 0.0064, (0, 0, -0.1), 6, 5, 0.9, seed=i), 1.0)
    for at, way, long, r, bend in [((0.046, 0.088, 0.020), (0.28, 1, 0.05), 0.185, 0.0170, (0.10, 0, -0.10)), ((-0.040, 0.092, 0.010), (-0.18, 1, 0.0), 0.150, 0.0150, (0.05, 0, -0.10)), ((0.076, 0.056, -0.012), (1, 0.75, 0.0), 0.165, 0.0160, (0, 0.50, 0.0)),
                                   ((0.004, 0.104, -0.030), (0.05, 1, -0.3), 0.085, 0.0110, (0.1, 0.2, 0)), ((-0.070, 0.066, -0.030), (-0.8, 0.8, -0.3), 0.085, 0.0110, (0, 0.5, 0)), ((0.084, 0.020, -0.050), (1, 0.15, -0.35), 0.110, 0.0125, (0, 0.55, 0)),
                                   ((0.0, 0.080, -0.100), (0, 0.8, -1), 0.100, 0.0125, (0, 0.4, 0)), ((0.066, -0.098, -0.012), (0.8, -0.8, -0.3), 0.060, 0.0090, (0, -0.2, 0)), ((-0.066, -0.098, -0.012), (-0.8, -0.8, -0.3), 0.045, 0.0085, (0, -0.2, 0)),
                                   ((0.020, -0.140, 0.066), (0.15, -1, 0.15), 0.055, 0.0085, (0, 0, -0.2)), ((-0.018, -0.141, 0.066), (-0.1, -1, 0.15), 0.042, 0.0080, (0, 0, -0.2)), ((0.050, 0.060, 0.056), (0.5, 0.8, 0.5), 0.045, 0.0080, (0, 0.5, 0))]:
        add(thorn(at, way, long, r, bend, 9, 12, seed=long * 9), 0.45)
    keys = ("v", "n", "uv", "edge", "ao", "bone")
    b, f, res = 0, [], {k: np.concatenate([x[k] for x in out]) for k in keys}
    for x in out:
        f.append(x["f"] + b)
        b += len(x["v"])
    res["f"] = np.concatenate(f)
    res["v"] = turned(res["v"] * 1.10, 0.34, 0.10, -0.06) + SKULL_AT
    res["n"] = turned(res["n"], 0.34, 0.10, -0.06)
    W = np.zeros((len(res["v"]), len(sk.names)))
    W[:, sk.index["Arm_R"]] = 0.18  # it rides on the shoulder and hardly nods with the arm
    W[:, sk.index["LeftShoulder"]] = 0.82
    return res, W


def foot(sk, L):
    """A pointed iron shoe: lames from the toe up over the instep, a heel."""
    out = []
    F = Round(lambda s: np.stack([0.041 + 0.03 * np.maximum(s, 0), 0.030 + 0.10 * np.clip(-(s - 0.06), 0, 0.09) , s], -1), (0, 1, 0), (-1, 0, 0), (0, 0, 1),
              lambda s, a: np.minimum(1 / np.sqrt((np.cos(a) / np.interp(s, [-0.09, -0.03, 0.03, 0.09, 0.14, 0.174], [0.056, 0.060, 0.046, 0.031, 0.015, 0.002])) ** 2 + (np.sin(a) / np.interp(s, [-0.09, -0.05, 0.05, 0.10, 0.14, 0.174], [0.029, 0.033, 0.040, 0.035, 0.018, 0.002])) ** 2),
                                      np.where(np.cos(a) < -0.05, (0.024 + 0.10 * np.clip(-(s - 0.06), 0, 0.09)) / np.maximum(-np.cos(a), 0.05), 9.0)))
    out.append(plate(F, -np.pi, np.pi, -0.084, 0.172, 0.0, 0.0, nu=44, nv=26, bead=0, dent=0, thick=0.002, seed=300, under=0.6))
    for i, z in enumerate((0.094, 0.066, 0.038, 0.010, -0.018)):
        out.append(plate(F, -1.60, 1.60, z - 0.012, torn(point(z + 0.036, 0.022 + 0.030 * (i == 0)), 0.0015, 300 + i), 0.0022 + 0.0008 * i, 0.0050, keel=0.0045, keel_w=0.05, nu=26, nv=7, seed=301 + i, under=0.25))
    out.append(plate(F, 1.75, 2 * np.pi - 1.75, -0.090, -0.035, 0.001, 0.006, nu=18, nv=6, seed=307))
    out.append(thorn((0.040, 0.055, -0.088), (0, 0.45, -1), 0.050, 0.0085, (0, 0.4, 0)))
    G = L["leg"]  # an ankle guard closes the shoe
    out.append(plate(G, -np.pi + 0.02, np.pi - 0.02, 0.082, point(0.150, 0.016), 0.0105, 0.0060, keel=0.004, keel_w=0.05, nu=34, nv=8, seed=308, under=0.8))
    out.append(plate(G, -np.pi + 0.02, np.pi - 0.02, 0.125, point(0.182, 0.012), 0.0070, 0.0070, keel=0.004, keel_w=0.05, nu=34, nv=8, seed=309, under=0.3))
    m = join(out)
    W = np.zeros((len(m["v"]), len(sk.names)))
    toe = np.clip((m["root"][:, 2] - 0.060) / 0.04, 0, 1)
    W[:, sk.index["LeftToes"]] = toe
    W[:, sk.index["Foot_R"]] = 1 - toe
    return m, W


def knee(B, sk, L):
    G, out = L["leg"], []
    for y, lo, k, i in ((0.690, 0.655, 0.006, 0), (0.545, 0.585, 0.006, 1), (0.662, 0.572, 0.013, 2)):
        up = y > lo
        out.append(plate(G, -1.25, 1.25, point(y, 0.022 if up else -0.030), lambda u, lo=lo: u * 0 + lo, k, 0.0, bulge=0.012 * (i == 2), keel=0.008, keel_w=0.12, nu=28, nv=10, bead=0.0024, seed=310 + i, under=1.0))
    p = G.point(np.array([0.618]), np.array([0.0]), np.array([0.030]))[0]
    out.append(thorn(p, (0, 0.5, 1), 0.060, 0.0100, (0, 0.5, 0)))
    for a in (-0.95, 0.95):
        out.append(thorn(G.point(np.array([0.630]), np.array([a]), np.array([0.022]))[0], (np.sin(a), 0.4, np.cos(a)), 0.042, 0.0080, (0, 0.5, 0)))
    m = join(out)
    return m, B.weights(m["root"], side=1)


def iron_legs(B, sk, L):
    """The second outfit: thighs and shins shut in plates as well."""
    G, out = L["leg"], []
    for i in range(6):  # thigh: lames, each over the next lower one
        y = 0.905 - 0.040 * i
        out.append(plate(G, -np.pi + 0.55, np.pi - 0.55, y + 0.022, torn(point(y - 0.028, -0.026), 0.002, 320 + i), 0.0050, 0.0080, keel=0.0055, keel_w=0.04, nu=38, nv=7, seed=320 + i, under=0.25))
        out.append(rivet(G.point(np.array([y - 0.010]), np.array([1.7]), np.array([0.0115]))[0], [1, 0.1, 0]))
    out.append(plate(G, -np.pi + 0.05, np.pi - 0.05, 0.565, 0.115, 0.0050, 0.0, keel=0.0075, keel_w=0.05, nu=44, nv=30, seed=330, bead=0.0026, under=0.8))
    for i in range(4):
        y = 0.520 - 0.095 * i
        out.append(plate(G, -1.5, 1.5, point(y, 0.0), point(y - 0.075, -0.030), 0.0100, 0.0070, keel=0.0080, keel_w=0.05, nu=32, nv=9, seed=331 + i, under=0.35))
        for a in (-1.35, 1.35):
            out.append(thorn(G.point(np.array([y - 0.045]), np.array([a]), np.array([0.013]))[0], (np.sin(a), 0.6, np.cos(a) - 0.3), 0.036, 0.0075, (0, 0.5, 0)))
    m = join(out)
    return m, B.weights(m["root"], side=1)


def tassets(sk):
    """Plates that hang from the belt and swing with the coat's joints."""
    res = []
    for name in ("Lb", "La", "Lc"):
        a, b = sk["CoatSkirt_%s_0" % name], sk["CoatSkirt_%s_1" % name]
        way = (b - a) / np.linalg.norm(b - a)
        o = a * [1, 0, 1] / np.linalg.norm(a * [1, 0, 1])
        T = Round(lambda s, a=a, way=way, o=o: a - o * 0.095 + np.asarray(s)[..., None] * way, o, np.cross(way, o), way, lambda s, q: 0.105 + 0 * s)
        T.d = np.cross(way, o)
        out = []
        for i in range(4):
            s = 0.050 * i - 0.035
            w = 0.62 - 0.03 * i
            out.append(plate(T, -w, w, s - 0.010, torn(point(s + 0.050, 0.030 + 0.02 * (i == 3)), 0.002, 340 + i), 0.014 - 0.003 * i, 0.008, keel=0.006, keel_w=0.10, nu=20, nv=7, seed=340 + i, under=0.3))
            for q in (-w * 0.8, w * 0.8):
                out.append(rivet(T.point(np.array([s + 0.025]), np.array([q]), np.array([0.018 - 0.003 * i]))[0], o))
        m = join(out)
        W = np.zeros((len(m["v"]), len(sk.names)))
        f = np.clip((m["v"] - a) @ way / np.linalg.norm(b - a), 0, 1)
        W[:, sk.index["Hips"]] = 0.45 * (1 - f)
        W[:, sk.index["CoatSkirt_%s_0" % name]] = 1 - 0.45 * (1 - f)
        res.append((m, W))
    return res


def mirrored(m, W, sk):
    pair = {"Arm_R": "Arm_L", "Elbow_R": "Elbow_L", "Hand_R": "Hand_L", "Hip_R": "Hip_L", "Knee_R": "Knee_L", "Foot_R": "Foot_L"}
    to = []
    for n in sk.names:
        o = pair.get(n) or {v: k for k, v in pair.items()}.get(n) or (n.replace("Left", "Right") if "Left" in n else n.replace("Right", "Left") if "Right" in n else n.replace("CoatSkirt_L", "CoatSkirt_R") if "CoatSkirt_L" in n else n)
        to.append(sk.index.get(o, sk.index[n]))
    w = {k: v.copy() for k, v in m.items()}
    w["v"][:, 0] *= -1
    w.pop("root", None)
    w["n"][:, 0] *= -1
    w["f"] = w["f"][:, ::-1]
    X = np.zeros_like(W)
    X[:, to] = W
    return w, X


def sword(rng):
    """Forged steel: a broad blade with a fuller, ground edges and nicks, a clawed guard, a long grip wound with leather. Grip at the origin, blade along +y."""
    out = []
    t = np.unique(np.r_[np.linspace(0, 1, 150), 0.985, 0.992])
    n = len(t)
    y0, L = 0.150, 1.27
    y = y0 + L * t
    base = 0.058 - 0.010 * np.sin(np.pi * np.clip(t / 0.5, 0, 1)) + 0.007 * np.sin(np.pi * np.clip((t - 0.45) / 0.45, 0, 1))
    w = base * np.clip((1 - t) / 0.20, 0, 1) ** 0.72 + 0.0004
    R = np.random.default_rng(12)
    edge = {}
    for sg in (-1, 1):
        cut = np.zeros(n)
        for _ in range(17):  # nicks of old blows: a steep side, a flat one
            c, dp, l = R.uniform(0.06, 0.95), R.uniform(0.0018, 0.0070), R.uniform(0.004, 0.013)
            k = t - c
            cut = np.maximum(cut, dp * np.clip(1 - np.where(k > 0, k / l, -k / (l * 0.35)), 0, 1))
        edge[sg] = np.maximum(w - cut - 0.0008 * R.random(n), 0.0003)
    thin = np.clip((1 - t) / 0.10, 0.05, 1)
    full = np.clip((0.70 - t) / 0.10, 0, 1)  # the fuller runs out before the point
    # across: edge, end of the grinding, flat, lip of the fuller, its floor
    prof = [(-1.0, 0.0002), (-0.66, 0.0052), (-0.655, 0.0055), (-0.30, 0.0074), (-0.285, 0.0076), (-0.20, 0.0050), (0.0, 0.0036), (0.20, 0.0050), (0.285, 0.0076), (0.30, 0.0074), (0.655, 0.0055), (0.66, 0.0052), (1.0, 0.0002)]
    flat = [0.0002, 0.0052, 0.0055, 0.0074, 0.0076, 0.0084, 0.0094, 0.0084, 0.0076, 0.0074, 0.0055, 0.0052, 0.0002]
    x = np.stack([(edge[1] if u > 0 else edge[-1]) * u if abs(u) > 0.99 else w * u for u, _ in prof], 1)
    z = np.stack([(h * full + g * (1 - full)) * thin for (u, h), g in zip(prof, flat)], 1)
    for sg in (1, -1):
        for k in range(len(prof) - 1):  # every ground face is flat and has its own light
            A = np.stack([x[:, k], y, z[:, k] * sg], 1)
            B = np.stack([x[:, k + 1], y, z[:, k + 1] * sg], 1)
            v = np.concatenate([A, B])
            nn = np.cross(B - A, np.gradient(A, axis=0)) * sg
            nn = np.stack([S_smooth(nn[:, i]) for i in range(3)], 1)
            nn /= np.linalg.norm(nn, axis=1, keepdims=True) + 1e-12
            q = np.arange(n - 1)
            f = np.concatenate([np.stack([q, n + q, n + q + 1], 1), np.stack([q, n + q + 1, q + 1], 1)])
            if sg < 0:
                f = f[:, ::-1]
            near = lambda u: np.clip(1 - (1 - abs(u)) / 0.10, 0, 1)
            e = np.r_[np.full(n, near(prof[k][0])), np.full(n, near(prof[k + 1][0]))]
            lip = [0.55 if abs(abs(prof[j][0]) - 0.285) < 0.02 or abs(abs(prof[j][0]) - 0.66) < 0.01 else 0 for j in (k, k + 1)]
            e = np.maximum(e, np.r_[np.full(n, lip[0]), np.full(n, lip[1])])
            ground = 1.0 if min(abs(prof[k][0]), abs(prof[k + 1][0])) > 0.6 else 0.0
            ao = np.full(2 * n, 1.0 if abs(prof[k][0] + prof[k + 1][0]) > 0.5 else 0.72) * np.clip(np.tile(t, 2) / 0.05, 0.4, 1)
            out.append({"v": v, "n": np.concatenate([nn, nn]), "f": f, "uv": np.stack([v[:, 0] * 3 + 0.5 * sg, v[:, 1] * 3], 1), "edge": e, "ao": ao, "bone": np.full(2 * n, -1.0 - ground)})
    # guard: a thick collar whose claws hold the blade, two long arms of thorns
    F = S.Field((-0.215, 0.010, -0.050), (0.215, 0.330, 0.050), 0.0028)
    p = F.p
    ax = np.abs(p[..., 0])
    q = np.stack([ax, p[..., 1], p[..., 2]], -1)
    d = S.cone(p * [1, 1, 1.25], (0, 0.050, 0), (0, 0.150, 0), 0.026, 0.040)
    d = S.smin(d, S.cone(q * [1, 1, 1.35], (0.020, 0.115, 0), (0.115, 0.095, 0), 0.023, 0.014), 0.016)
    d = S.smin(d, S.cone(q * [1, 1, 1.35], (0.115, 0.095, 0), (0.185, 0.130, 0), 0.0145, 0.0080), 0.010)
    for s2, y2 in ((0.034, 0.250), (0.058, 0.205)):  # claws down along the blade
        for sg in (-1, 1):
            d = S.smin(d, S.cone(np.stack([ax, p[..., 1], p[..., 2] * sg], -1), (s2 * 0.6, 0.125, 0.018), (s2, y2, 0.009), 0.0145, 0.0022), 0.008)
    for sg in (-1, 1):
        d = S.smin(d, S.cone(np.stack([p[..., 0], p[..., 1], p[..., 2] * sg], -1), (0, 0.10, 0.026), (0, 0.315, 0.010), 0.015, 0.0022), 0.008)
    band = np.minimum(np.abs(p[..., 1] - 0.058), np.abs(p[..., 1] - 0.078))  # rings turned into the collar
    d = d + 0.0030 * np.clip(1 - band / 0.0035, 0, 1) * (ax < 0.05)
    F.d = d + 0.0009 * S.noise(p, 60, 3)
    m = F.mesh(14000)
    m["uv"] = m["v"][:, :2] * 3
    m["edge"] = np.clip((m["edge"] - 0.56) * 1.9, 0, 0.9)
    m["bone"] = np.zeros(len(m["v"]))
    out.append(m)
    add = lambda k, b=0.0: (k.update(bone=np.full(len(k["v"]), b)), out.append(k))
    for sg in (-1, 1):
        add(thorn((sg * 0.183, 0.129, 0), (sg, 0.55, 0), 0.085, 0.0105, (0, 0.4, 0), 7, 8, 0.8))
        for xx, up, lg in ((0.070, -1, 0.040), (0.105, -1, 0.052), (0.145, -1, 0.040), (0.060, 1, 0.050), (0.095, 1, 0.062), (0.135, 1, 0.050), (0.165, 1, 0.034)):
            yy = np.interp(xx, [0.02, 0.115, 0.185], [0.115, 0.095, 0.130])
            add(thorn((sg * xx, yy + up * 0.010, 0), (sg * 0.55, up, 0.15), lg, 0.0088, (0, 0.1, 0), 6, 6, 0.8, seed=xx))
        for j, yy in enumerate((0.175, 0.225, 0.275)):  # the thorny root of the blade
            add(thorn((sg * 0.052, yy, 0), (sg, 0.55, 0), 0.034 - 0.005 * j, 0.0080, (0, 0.5, 0), 6, 6, 0.6, seed=j))
    # grip: leather wound round and round, its edge standing out
    a, h = np.meshgrid(np.linspace(0, 2 * np.pi, 25), np.linspace(0, 1, 170))
    yy = 0.052 - 0.335 * h
    turn = (yy / 0.0235 + a / (2 * np.pi)) % 1.0
    r = 0.0142 + 0.0024 * turn ** 0.7 * np.clip((1 - turn) / 0.10, 0, 1) + 0.0022 * np.sin(np.pi * h)
    G = np.stack([np.cos(a) * r, yy, np.sin(a) * r], -1)
    out.append({**wrap(G, turn), "bone": np.full(G.shape[0] * G.shape[1], 3.0)})
    # pommel: a cut iron bud
    a, h = np.meshgrid(np.linspace(0, 2 * np.pi, 9), np.array([0, 0.10, 0.12, 0.32, 0.50, 0.52, 0.78, 1.0]))
    r = np.interp(h, [0, 0.10, 0.12, 0.32, 0.50, 0.52, 0.78, 1.0], [0.018, 0.021, 0.017, 0.026, 0.029, 0.023, 0.017, 0.001])
    G = np.stack([np.cos(a) * r, -0.275 - 0.085 * h, np.sin(a) * r], -1)
    m = wrap(G, np.ones_like(a) * 0.9, facets=True)
    out.append({**m, "bone": np.zeros(len(m["v"]))})
    for k in range(6):
        w0 = k / 6 * 2 * np.pi
        add(thorn((np.cos(w0) * 0.024, -0.312, np.sin(w0) * 0.024), (np.cos(w0), -0.75, np.sin(w0)), 0.024, 0.0065, (0, -0.3, 0), 5, 5, seed=k))
    keys = ("v", "n", "uv", "edge", "ao", "bone")
    b, f, res = 0, [], {k: np.concatenate([x_[k] for x_ in out]) for k in keys}
    for x_ in out:
        f.append(x_["f"] + b)
        b += len(x_["v"])
    res["f"] = np.concatenate(f)
    return res


def S_smooth(a):
    return np.convolve(np.pad(a, 3, mode="edge"), np.ones(7) / 7, "valid")


def wrap(G, tone, facets=False):
    """A closed tube given as rings."""
    n, m = G.shape[:2]
    N = np.cross(np.gradient(G, axis=1), np.gradient(G, axis=0))
    mid = G.mean(1, keepdims=True)
    N[(N * (G - mid)).sum(-1) < 0] *= -1
    N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-12
    i = np.arange(n * m).reshape(n, m)
    f = np.concatenate([np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 3)])
    v, nn, t = G.reshape(-1, 3), N.reshape(-1, 3), tone.reshape(-1)
    if facets:
        v, t = v[f].reshape(-1, 3), t[f].reshape(-1)
        g = np.cross(v[1::3] - v[0::3], v[2::3] - v[0::3])
        g /= np.linalg.norm(g, axis=1, keepdims=True) + 1e-12
        nn = np.repeat(g, 3, 0)
        nn[(nn * (v - [0, 1, 0] * v)).sum(1) < 0] *= -1
        f = np.arange(len(v)).reshape(-1, 3)
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    bad = (g * nn[f].sum(1)).sum(1) < 0
    f = f.copy()
    f[bad] = f[bad][:, ::-1]
    return {"v": v, "n": nn, "f": f, "uv": np.stack([v[:, 0] + v[:, 2], v[:, 1]], 1) * 3, "edge": np.where(facets, 0.25, t * 0.5), "ao": 0.35 + 0.65 * t}
