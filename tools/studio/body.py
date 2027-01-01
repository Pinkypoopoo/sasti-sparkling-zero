"""An adult body out of the MakeHuman base mesh (CC0, from the MPFB 2.0.18 archive), brought onto the game's own skeleton in its T pose.
MPFB = path of the unpacked archive (extensions.blender.org, add-on mpfb). Nothing of the add-on's code is used, only its CC0 data."""
import gzip, json, os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(os.environ.get("MPFB", "/tmp/mpfb/x"), "data")
BONES = {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "ChestLow", "spine_03": "Chest", "neck_01": "Neck", "head": "Head"}
for s, a, side in (("l", "R", "Left"), ("r", "L", "Right")):  # the game's Arm_R stands at +x, where MakeHuman says left
    BONES.update({"clavicle_" + s: side + "Shoulder", "upperarm_" + s: "Arm_" + a, "lowerarm_" + s: "Elbow_" + a, "hand_" + s: "Hand_" + a,
                  "thigh_" + s: "Hip_" + a, "calf_" + s: "Knee_" + a, "foot_" + s: "Foot_" + a, "ball_" + s: side + "Toes"})
    for f, g in (("index", "Index"), ("middle", "Middle"), ("ring", "Ring"), ("pinky", "Little")):
        for k, n in ((1, "Proximal"), (2, "Intermediate"), (3, "Distal")):
            BONES["%s_0%d_%s" % (f, k, s)] = side + g + n
    for k, n in ((1, "Metacarpal"), (2, "Proximal"), (3, "Distal")):
        BONES["thumb_0%d_%s" % (k, s)] = side + "Thumb" + n


class Skeleton:
    def __init__(self, path=None, move=None):
        raw = json.load(open(path or os.path.join(HERE, "skeleton.json")))
        self.names = [b[0] for b in raw]
        self.index = {n: i for i, n in enumerate(self.names)}
        self.parent = [b[1] for b in raw]
        self.at = np.array([b[2] for b in raw], float)
        for name, d in (move or {}).items():  # a joint that stands elsewhere takes all below it along
            for i in range(len(raw)):
                k = i
                while k >= 0:
                    if k == self.index[name]:
                        self.at[i] += d
                        break
                    k = self.parent[k]

    def __getitem__(self, name):
        return self.at[self.index[name]]


def turn(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), float(a @ b)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def make(targets, skel, girth=1.0, head_scale=1.0, face=None):
    """targets: {"macrodetails/...": amount}. Returns dict v, quads, uv (per corner), bones, weights (n, bones), group ranges."""
    v, vt, quads, quv, part, names, cur = [], [], [], [], [], {}, ""
    for l in open(os.path.join(DATA, "3dobjs/base.obj")):
        p = l.split()
        if not p:
            continue
        if p[0] == "v":
            v.append([float(x) for x in p[1:4]])
        elif p[0] == "vt":
            vt.append([float(x) for x in p[1:3]])
        elif p[0] == "g":
            cur = p[1]
            names.setdefault(cur, set())
        elif p[0] == "f":
            q = [x.split("/") for x in p[1:]]
            ids = [int(x[0]) - 1 for x in q]
            names[cur].update(ids)
            if not cur.startswith("joint"):
                quads.append(ids if len(ids) == 4 else ids + ids[-1:])
                u = [int(x[1]) - 1 for x in q]
                quv.append(u if len(u) == 4 else u + u[-1:])
                part.append(cur)
    v, vt = np.array(v), np.array(vt)
    for t, much in targets.items():
        for name in ([t, t.replace("/l-", "/r-")] if "/l-" in t else [t]):
            with gzip.open(os.path.join(DATA, "targets", name + ".target.gz"), "rt") as f:
                for l in f:
                    if l[0] != "#" and l.strip():
                        i, x, y, z = l.split()
                        v[int(i)] += much * np.array([float(x), float(y), float(z)])
    v *= 0.1
    joint = lambda n: v[sorted(names[n])].mean(0)
    rig = json.load(open(os.path.join(DATA, "rigs/standard/rig.game_engine.json")))
    w = json.load(open(os.path.join(DATA, "rigs/standard/weights.game_engine.json")))["weights"]
    if face is not None:
        v = face(v, joint, names)
    W = np.zeros((len(v), len(skel.names)))
    for b, pairs in w.items():
        g = BONES.get(b, "Hips")
        for i, x in pairs:
            if i < len(v):
                W[i, skel.index[g]] += x
    # every bone carries its part of the body to where the game has it
    first = lambda b, end="head": joint(rig[b][end]["cube_name"]) if rig[b][end]["strategy"] == "CUBE" else v[rig[b][end].get("vertex_index", rig[b][end].get("vertex_indices", [0]))].reshape(-1, 3).mean(0)
    size = np.linalg.norm(skel["Head"] - skel["Hips"]) / np.linalg.norm(first("head") - first("pelvis"))
    A = {}
    chain = {"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01", "neck_01": "head"}
    for s in "lr":
        chain.update({"clavicle_" + s: "upperarm_" + s, "upperarm_" + s: "lowerarm_" + s, "lowerarm_" + s: "hand_" + s, "hand_" + s: "middle_01_" + s,
                      "thigh_" + s: "calf_" + s, "calf_" + s: "foot_" + s, "foot_" + s: "ball_" + s})
        for f in ("index", "middle", "ring", "pinky", "thumb"):
            chain["%s_01_%s" % (f, s)] = "%s_02_%s" % (f, s)
            chain["%s_02_%s" % (f, s)] = "%s_03_%s" % (f, s)
    turned = {}
    for b, g in BONES.items():
        a0, b0 = first(b), skel[g]
        c = chain.get(b)
        if c:
            d0, d1 = first(c) - a0, skel[BONES[c]] - b0
            R = turn(d0, d1)
            along = np.linalg.norm(d1) / np.linalg.norm(d0)
            ax = d1 / np.linalg.norm(d1)
            if b in ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01"):
                R = np.eye(3)
                ax = np.array([0, 1.0, 0])
                along = d1[1] / d0[1]
            if b.startswith("foot"):
                R, along = np.eye(3), size
        else:
            up = {"3": b.replace("_03_", "_02_")}.get(b[-3]) if b[-4:-1] == "03_" or "_03_" in b else None
            R = turned.get(up, (np.eye(3), size, None))[0]
            along, ax = size, np.array([0, 1.0, 0])
        k = size * (head_scale if b == "head" else girth if not b.startswith(("hand", "index", "middle", "ring", "pinky", "thumb", "foot", "ball")) else 1.0)
        S = k * np.eye(3) + (along - k) * np.outer(ax, ax)
        turned[b] = (R, along, ax)
        M = S @ R
        A[g] = (M, b0 - M @ a0)
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    # the trunk is one smooth piece: heights from joint to joint, no seams between its bones
    ys = [first(b)[1] for b in ("pelvis", "neck_01", "head")]
    zs = [first(b)[2] for b in ("pelvis", "neck_01", "head")]
    gs = [skel[BONES[b]] for b in ("pelvis", "neck_01", "head")]

    def trunk(p):
        y = np.interp(p[:, 1], ys, [g[1] for g in gs])
        y += np.minimum(p[:, 1] - ys[0], 0) * size + np.maximum(p[:, 1] - ys[2], 0) * size
        z = (p[:, 2] - np.interp(p[:, 1], ys, zs)) * size * girth + np.interp(p[:, 1], ys, [g[2] for g in gs])
        return np.stack([p[:, 0] * size * girth, y, z], 1)

    out = np.zeros_like(v)
    body_of = ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "clavicle_l", "clavicle_r")
    base = trunk(v)
    for b in BONES:
        x = W[:, skel.index[BONES[b]]][:, None]
        if b in body_of:
            out += x * base
            if b.startswith("clavicle"):  # reaches out to where the game's arm begins
                s0 = b[-1]
                j0, j1 = first(b), first("upperarm_" + s0)
                f = np.clip((v[:, 0] - j0[0]) / (j1[0] - j0[0]), 0, 1)[:, None]
                out += x * f * (skel[BONES["upperarm_" + s0]] - trunk(j1[None])[0])
        else:
            M, t = A[BONES[b]]
            out += x * (v @ M.T + t)
    lost = W.sum(1) < 0.5
    M, t = A["Head"]
    out[lost] = v[lost] @ M.T + t
    W[lost, skel.index["Head"]] = 1.0
    return {"v": out, "quads": np.array(quads), "quv": np.array(quv), "vt": vt, "part": np.array(part), "W": W, "joint": {n: out[sorted(i)].mean(0) for n, i in names.items() if n.startswith("joint")}, "size": size}


def normals(v, tris):
    n = np.zeros_like(v)
    f = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def split(quads):
    t = np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])
    return t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
