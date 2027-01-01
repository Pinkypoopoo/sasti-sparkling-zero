"""Collects surfaces and writes them as one plain file for bake.gd, which makes the game's mesh out of it."""
import json
import numpy as np


def box_uv(m, scale=1.0):
    """Texture laid on from the side a triangle looks to; corners are doubled where two sides meet."""
    f, v = m["f"], m["v"]
    n = np.abs(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]))
    ax = n.argmax(1)
    key = f * 3 + ax[:, None]
    u, inv = np.unique(key, return_inverse=True)
    vi, a = u // 3, u % 3
    p = v[vi]
    uv = np.where((a == 0)[:, None], p[:, [2, 1]], np.where((a == 1)[:, None], p[:, [0, 2]], p[:, [0, 1]])) * scale
    out = {k: (x[vi] if isinstance(x, np.ndarray) and len(x) == len(v) and k != "f" else x) for k, x in m.items()}
    out["f"], out["uv"] = inv.reshape(-1, 3), uv
    return out


def weld(*ms):
    base, out = 0, {}
    keys = [k for k in ms[0] if k != "f"]
    for k in keys:
        out[k] = np.concatenate([m[k] for m in ms])
    fs = []
    for m in ms:
        fs.append(m["f"] + base)
        base += len(m["v"])
    out["f"] = np.concatenate(fs)
    return out


class Writer:
    def __init__(self, bones):
        self.bones, self.surfaces, self.blob = bones, [], b""

    def add(self, name, m, W):
        """m: v n f uv col(4) uv2; W: (n, bones)"""
        order = np.argsort(-W, 1)[:, :4]
        w = np.take_along_axis(W, order, 1)
        w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
        s = {"name": name, "verts": len(m["v"]), "tris": len(m["f"])}
        uv2 = m.get("uv2", np.zeros((len(m["v"]), 2)))
        for key, arr, t in (("v", m["v"], "<f4"), ("n", m["n"], "<f4"), ("uv", m["uv"], "<f4"), ("uv2", uv2, "<f4"), ("col", m["col"], "<f4"), ("b", order, "<i4"), ("w", w, "<f4"), ("f", m["f"][:, ::-1], "<i4")):
            s[key] = len(self.blob)
            self.blob += np.ascontiguousarray(arr).astype(t).tobytes()
        if "tan" in m:
            s["tan"] = len(self.blob)
            self.blob += np.concatenate([m["tan"], np.ones((len(m["v"]), 1))], 1).astype("<f4").tobytes()
        s["shapes"] = {}
        for k, d in m.get("shapes", {}).items():
            s["shapes"][k] = len(self.blob)
            self.blob += (m["v"] + d).astype("<f4").tobytes()
        self.surfaces.append(s)
        print("%-8s %6d corners %6d triangles" % (name, s["verts"], s["tris"]))

    def save(self, path, extra=None):
        open(path + ".bin", "wb").write(self.blob)
        json.dump({"bones": self.bones, "surfaces": self.surfaces, **(extra or {})}, open(path + ".json", "w"))
