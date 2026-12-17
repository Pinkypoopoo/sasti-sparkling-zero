"""Build the modular "Void Wanderer" demo fighter.

    blender -b --factory-startup --python-exit-code 1 --python tools/build_demo_fighter.py

Writes art/demo_fighter.blend (editable source) and models/demo_fighter.glb.
Authoring space is Blender's: +X side, +Y FORWARD, +Z up. With export_yup that
is glTF/Godot forward -Z, the same as models/hero.glb, where Arm_L sits on +X.
"""

import json
import math
import os
import struct

import bpy
from bpy_extras import anim_utils
from mathutils import Euler, Matrix, Vector

assert bpy.app.version >= (5, 2, 0), "needs Blender 5.2+"
bpy.ops.wm.read_factory_settings(use_empty=True)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLEND_PATH = os.path.join(ROOT, "art", "demo_fighter.blend")
GLB_PATH = os.path.join(ROOT, "models", "demo_fighter.glb")
FPS = 24
TRI_BUDGET = 6000
BONE_BUDGET = 24


def V(x, y, z):
    return Vector((x, y, z))


def clamp(v, lo=0.0, hi=1.0):
    return max(lo, min(hi, v))


def smooth(v):
    v = clamp(v)
    return v * v * (3.0 - 2.0 * v)


def lerp(a, b, t):
    return a + (b - a) * t


# ---------------------------------------------------------------------------
# Rig
# ---------------------------------------------------------------------------
# name, parent, head, tail
BONES = [
    ("Root", None, (0, 0, 0), (0, 0, 0.15)),
    ("Hips", "Root", (0, 0, 0.96), (0, 0, 1.09)),
    ("Spine", "Hips", (0, 0, 1.09), (0, 0, 1.28)),
    ("Chest", "Spine", (0, 0, 1.28), (0, 0, 1.50)),
    ("Neck", "Chest", (0, 0, 1.50), (0, 0, 1.58)),
    ("Head", "Neck", (0, 0, 1.58), (0, 0, 1.76)),
    ("Halo", "Head", (0, 0, 1.90), (0, 0, 1.97)),
]
for _s, _k in (("L", 1.0), ("R", -1.0)):
    BONES += [
        ("Arm_" + _s, "Chest", (0.18 * _k, 0, 1.43), (0.46 * _k, -0.012, 1.43)),
        ("Elbow_" + _s, "Arm_" + _s, (0.46 * _k, -0.012, 1.43), (0.72 * _k, 0, 1.43)),
        ("Hand_" + _s, "Elbow_" + _s, (0.72 * _k, 0, 1.43), (0.82 * _k, 0, 1.43)),
        ("Hip_" + _s, "Hips", (0.10 * _k, 0, 0.92), (0.115 * _k, 0.015, 0.50)),
        ("Knee_" + _s, "Hip_" + _s, (0.115 * _k, 0.015, 0.50), (0.13 * _k, 0, 0.085)),
        ("Foot_" + _s, "Knee_" + _s, (0.13 * _k, 0, 0.085), (0.13 * _k, 0.14, 0.025)),
    ]
BONES += [
    ("Veil_Back", "Chest", (0, -0.13, 1.40), (0, -0.19, 1.00)),
    ("Veil_L", "Chest", (0.19, -0.05, 1.40), (0.25, -0.08, 1.00)),
    ("Veil_R", "Chest", (-0.19, -0.05, 1.40), (-0.25, -0.08, 1.00)),
]
HEAD_POS = {b[0]: Vector(b[2]) for b in BONES}
PARENT = {b[0]: b[1] for b in BONES}


def build_armature():
    data = bpy.data.armatures.new("VoidWandererRig")
    arm = bpy.data.objects.new("Armature", data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, head, tail in BONES:
        eb = data.edit_bones.new(name)
        eb.head = head
        eb.tail = tail
        eb.roll = 0.0
        if parent:
            eb.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


# ---------------------------------------------------------------------------
# Materials. Names are what character_body_3d.gd keys its cel materials on.
# ---------------------------------------------------------------------------
MATERIALS = {
    "ObsidianCloak": (0.055, 0.055, 0.072),
    "ObsidianIndigo": (0.030, 0.026, 0.085),
    "AshVestment": (0.760, 0.740, 0.700),
    "TarnishedIron": (0.130, 0.130, 0.160),
    "GildedFiligree": (0.850, 0.640, 0.220),
    "StarlightCore": (1.000, 0.920, 0.650),
    "AnimeFaceSkin": (0.780, 0.600, 0.500),
    "CrimsonEye": (1.000, 0.090, 0.130),
    "InkAtlas": (1.000, 1.000, 1.000),
}

# One material per GLB: each face corner names its colour by index (second UV
# layer, u) into the palette the engine also reads. The demo's eyes are a flat
# glow, not the procedural iris (their quads carry no UVs).
with open(os.path.join(ROOT, "data", "ink_palette.json")) as _f:
    INK_INDEX = {m["name"]: i for i, m in enumerate(json.load(_f)["materials"])}
INK_ALIAS = {"CrimsonEye": "DemoEye"}


def get_material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        rgb = MATERIALS[name]
        mat.diffuse_color = (*rgb, 1.0)
        if not mat.node_tree:  # Blender < 5 needs the switch
            mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.85
        mat.use_backface_culling = True
    return mat


# Col = (R shadow bias, G outline weight, B MatCap spec, A SDF face switch)
CLOTH = (0.45, 1.0, 0.15, 0.0)
CLOTH_DEEP = (0.28, 1.0, 0.15, 0.0)
CLOTH_INNER = (0.18, 0.6, 0.15, 0.0)
# Void Wanderer cloak: the inside faces carry no ink line (G = 0), so the seams where the capelet
# tiers and strips meet stop reading as black scribbles (Q1 wave 2).
CLOTH_INNER_SEAM = (0.18, 0.0, 0.15, 0.0)
BONE_CLOTH = (0.60, 0.85, 0.15, 0.0)
LACQUER = (0.50, 1.0, 0.95, 0.0)
BRASS = (0.55, 0.45, 0.95, 0.0)
GLOW = (1.00, 0.0, 0.95, 0.0)
FACE = (0.50, 0.0, 0.0, 1.0)
EYE = (1.00, 0.0, 0.0, 0.0)
LEATHER = (0.40, 1.0, 0.15, 0.0)
STEEL = (0.55, 0.9, 0.95, 0.0)
SKIN = (0.50, 0.6, 0.0, 0.0)


# ---------------------------------------------------------------------------
# Mesh builder
# ---------------------------------------------------------------------------
class Part:
    def __init__(self, name):
        self.name = name
        self.verts = []
        self.weights = []
        self.tags = []
        self.faces = []  # (indices, material, [paint per corner], [uv per corner])
        self.dome = {}  # vertex index -> proxy normal

    def v(self, pos, weights, tag=""):
        if isinstance(weights, str):
            weights = {weights: 1.0}
        self.verts.append(Vector(pos))
        self.weights.append(weights)
        self.tags.append(tag)
        return len(self.verts) - 1

    def face(self, idx, mat, paint, out=None, uv=None):
        """Add a face wound so its normal points along `out`."""
        idx = list(idx)
        paints = list(paint) if isinstance(paint, list) else [paint] * len(idx)
        uvs = list(uv) if uv else [(0.0, 0.0)] * len(idx)
        if out is not None:
            pts = [self.verts[i] for i in idx]
            n = Vector((0, 0, 0))
            for a, b in zip(pts, pts[1:] + pts[:1]):
                n += a.cross(b)
            if n.dot(out) < 0:
                idx.reverse()
                paints.reverse()
                uvs.reverse()
        self.faces.append((idx, mat, paints, uvs))

    def tube(self, rings, n, mat, paint, tag="", cap_start=True, cap_end=True):
        """rings: (center, axis_a, axis_b, weights). axis_a/b are radius vectors."""
        loops = []
        for center, a, b, w in rings:
            loop = []
            for j in range(n):
                t = 2 * math.pi * (j + 0.5) / n
                loop.append(self.v(Vector(center) + Vector(a) * math.cos(t) + Vector(b) * math.sin(t), w, tag))
            loops.append(loop)
        for i in range(len(loops) - 1):
            mid = (Vector(rings[i][0]) + Vector(rings[i + 1][0])) * 0.5
            for j in range(n):
                q = [loops[i][j], loops[i][(j + 1) % n], loops[i + 1][(j + 1) % n], loops[i + 1][j]]
                c = sum((self.verts[k] for k in q), Vector()) / 4
                self.face(q, mat, paint, c - mid)
        axis = Vector(rings[-1][0]) - Vector(rings[0][0])
        if cap_start:
            self.face(loops[0], mat, paint, -axis)
        if cap_end:
            self.face(loops[-1], mat, paint, axis)
        return loops

    def zring(self, z, rx, ry, weights, cx=0.0, cy=0.0):
        return ((cx, cy, z), (rx, 0, 0), (0, ry, 0), weights)

    def sheet(self, grid, weights, mat, paint, outward, tag="", thick=0.006, inner=None):
        """Two-sided cloth from grid[row][col] points. outward(point) -> normal hint."""
        inner = inner or CLOTH_INNER
        for side, pt in ((1.0, paint), (-1.0, inner)):
            ids = []
            for r, row in enumerate(grid):
                ids.append([])
                for c, p in enumerate(row):
                    o = outward(Vector(p)).normalized()
                    ids[r].append(self.v(Vector(p) + o * (thick * 0.5 * side), weights[r][c], tag))
            for r in range(len(grid) - 1):
                for c in range(len(grid[r]) - 1):
                    q = [ids[r][c], ids[r][c + 1], ids[r + 1][c + 1], ids[r + 1][c]]
                    mid = sum((self.verts[k] for k in q), Vector()) / 4
                    self.face(q, mat, pt, outward(mid) * side)

    def strip(self, spine, widths, across, weights, mat, paint, outward, tag="", inner=None):
        """A ribbon along `spine` ending in a V point (last width ~0)."""
        grid, wg = [], []
        for p, w, wt in zip(spine, widths, weights):
            half = Vector(across).normalized() * (w * 0.5)
            grid.append([Vector(p) - half, Vector(p) + half])
            wg.append([wt, wt])
        self.sheet(grid, wg, mat, paint, outward, tag, 0.005, inner)

    def box(self, center, size, weights, mat, paint, tag="", rot=None):
        c = Vector(center)
        m = rot or Matrix.Identity(3)
        ids = []
        for dz in (-1, 1):
            for dy in (-1, 1):
                for dx in (-1, 1):
                    off = m @ V(dx * size[0] * 0.5, dy * size[1] * 0.5, dz * size[2] * 0.5)
                    ids.append(self.v(c + off, weights, tag))
        for q in ((0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)):
            f = [ids[i] for i in q]
            mid = sum((self.verts[k] for k in f), Vector()) / 4
            self.face(f, mat, paint, mid - c)

    def torus(self, center, a, b, minor, nu, nv, weights, mat, paint, tag=""):
        c, a, b = Vector(center), Vector(a), Vector(b)
        axis = a.cross(b).normalized()
        loops = []
        for i in range(nu):
            t = 2 * math.pi * i / nu
            ring = a * math.cos(t) + b * math.sin(t)
            radial = ring.normalized()
            loop = []
            for j in range(nv):
                s = 2 * math.pi * j / nv
                loop.append(self.v(c + ring + (radial * math.cos(s) + axis * math.sin(s)) * minor, weights, tag))
            loops.append(loop)
        for i in range(nu):
            t = 2 * math.pi * (i + 0.5) / nu
            core = c + a * math.cos(t) + b * math.sin(t)
            for j in range(nv):
                q = [loops[i][j], loops[(i + 1) % nu][j], loops[(i + 1) % nu][(j + 1) % nv], loops[i][(j + 1) % nv]]
                mid = sum((self.verts[k] for k in q), Vector()) / 4
                self.face(q, mat, paint, mid - core)

    def cone(self, base, tip, radius, n, weights, mat, paint, tag=""):
        base, tip = Vector(base), Vector(tip)
        d = (tip - base).normalized()
        a = d.orthogonal().normalized() * radius
        b = d.cross(a)
        ring = [self.v(base + a * math.cos(2 * math.pi * j / n) + b * math.sin(2 * math.pi * j / n), weights, tag) for j in range(n)]
        apex = self.v(tip, weights, tag)
        for j in range(n):
            f = [ring[j], ring[(j + 1) % n], apex]
            mid = sum((self.verts[k] for k in f), Vector()) / 3
            self.face(f, mat, paint, mid - (base + d * d.dot(mid - base)))


# ---------------------------------------------------------------------------
# Slots
# ---------------------------------------------------------------------------
HEAD_C = V(0, 0.004, 1.668)
HEAD_R = V(0.093, 0.106, 0.115)


def head_point(theta, phi, jaw=False):
    """theta: azimuth from +Y (front), phi: 0 at chin to pi at crown."""
    s, c = math.sin(phi), -math.cos(phi)
    x = HEAD_R.x * s * math.sin(theta)
    y = HEAD_R.y * s * math.cos(theta)
    if jaw and c < -0.1:
        k = clamp((-c - 0.1) / 0.9)
        x *= 1.0 - 0.45 * k
        if y > 0:
            y *= 1.0 + 0.10 * k
    return HEAD_C + V(x, y, HEAD_R.z * c)


def face_y(x, z, lift):
    """Front surface of the head ellipsoid at (x, z), pushed out by `lift`."""
    k = 1.0 - (x / HEAD_R.x) ** 2 - ((z - HEAD_C.z) / HEAD_R.z) ** 2
    return HEAD_C.y + HEAD_R.y * math.sqrt(max(k, 0.0)) + lift


def head_shell(p, mat_paint, jaw, seg=16, rings=10):
    grid = []
    for i in range(1, rings):
        phi = math.pi * i / rings
        row = []
        for j in range(seg):
            theta = 2 * math.pi * j / seg
            pos = head_point(theta, phi, jaw)
            idx = p.v(pos, "Head", "head")
            d = pos - HEAD_C
            p.dome[idx] = V(d.x / HEAD_R.x ** 2, d.y / HEAD_R.y ** 2, d.z / HEAD_R.z ** 2).normalized()
            row.append(idx)
        grid.append(row)
    poles = []
    for z, nz in ((HEAD_C.z - HEAD_R.z, -1.0), (HEAD_C.z + HEAD_R.z, 1.0)):
        idx = p.v((HEAD_C.x, HEAD_C.y, z), "Head", "head")
        p.dome[idx] = V(0, 0, nz)
        poles.append(idx)

    def add(ids):
        mid = sum((p.verts[k] for k in ids), Vector()) / len(ids)
        mat, paint = mat_paint(mid)
        uv = [(0.5 + p.verts[k].x / (2 * HEAD_R.x), 0.5 + (p.verts[k].z - HEAD_C.z) / (2 * HEAD_R.z)) for k in ids]
        p.face(ids, mat, paint, mid - HEAD_C, uv)

    for j in range(seg):
        k = (j + 1) % seg
        add([poles[0], grid[0][k], grid[0][j]])
        for i in range(len(grid) - 1):
            add([grid[i][j], grid[i][k], grid[i + 1][k], grid[i + 1][j]])
        add([grid[-1][j], grid[-1][k], poles[1]])


def neck(p, mat, paint):
    p.tube([p.zring(1.47, 0.048, 0.048, {"Chest": 0.6, "Neck": 0.4}),
            p.zring(1.53, 0.040, 0.042, "Neck"),
            p.zring(1.60, 0.040, 0.042, {"Neck": 0.4, "Head": 0.6})], 8, mat, paint, "neck", False, False)


def star(p, cz, up, side, inner, lift, mat, paint):
    outline = []
    for i in range(16):
        t = math.pi * i / 8
        if i % 4 == 0:
            r = up if i % 8 == 0 else side
        elif i % 2 == 0:
            r = inner
        else:
            r = None
        outline.append((t, r))
    pts = []
    for i in range(16):
        t, r = outline[i]
        if r is None:  # midpoint so long arms follow the dome instead of cutting it
            a, b = outline[i - 1], outline[(i + 1) % 16]
            x = (math.sin(a[0]) * a[1] + math.sin(b[0]) * b[1]) * 0.5
            z = cz + (math.cos(a[0]) * a[1] + math.cos(b[0]) * b[1]) * 0.5
        else:
            x, z = math.sin(t) * r, cz + math.cos(t) * r
        pts.append(p.v((x, face_y(x, z, lift), z), "Head", "head"))
    center = p.v((0, face_y(0, cz, lift + 0.004), cz), "Head", "head")
    for i in range(16):
        p.face([center, pts[i], pts[(i + 1) % 16]], mat, paint, V(0, 1, 0))


def slot_head_hero():
    p = Part("Slot_HeadMask_HERO")
    head_shell(p, lambda _m: ("ObsidianIndigo", LACQUER), jaw=True)
    neck(p, "ObsidianCloak", CLOTH_DEEP)
    star(p, 1.682, 0.070, 0.050, 0.017, 0.008, "GildedFiligree", (0.55, 0.0, 0.95, 0.0))
    star(p, 1.682, 0.052, 0.036, 0.011, 0.013, "StarlightCore", GLOW)
    # Halo: crown is at z 1.783, the ring hovers 12 cm above it.
    p.torus((0, 0, 1.905), (0.125, 0, 0), (0, 0.124, 0.016), 0.0065, 20, 4, "Halo", "GildedFiligree", BRASS, "halo")
    return p


def slot_head_maskless():
    p = Part("Slot_HeadMask_MASKLESS")

    def paint_for(mid):
        if mid.y > 0.035 and mid.z < HEAD_C.z + 0.062:
            return "AnimeFaceSkin", FACE
        return "ObsidianCloak", CLOTH

    head_shell(p, paint_for, jaw=True)
    neck(p, "AnimeFaceSkin", SKIN)
    # Concave eye dishes: 2 x 24 tris, rim proud of the face, centre sunk toward it.
    for k in (1.0, -1.0):
        cx, cz = 0.033 * k, 1.672
        loops = []
        for rw, rh, lift in ((0.021, 0.012, 0.010), (0.012, 0.007, 0.0055)):
            loop = []
            for j in range(8):
                t = 2 * math.pi * j / 8
                x, z = cx + math.cos(t) * rw, cz + math.sin(t) * rh + math.cos(t) * k * 0.003
                loop.append(p.v((x, face_y(x, z, lift), z), "Head", "head"))
            loops.append(loop)
        mid = p.v((cx, face_y(cx, cz, 0.0035), cz), "Head", "head")
        for j in range(8):
            n = (j + 1) % 8
            p.face([loops[0][j], loops[0][n], loops[1][n], loops[1][j]], "CrimsonEye", EYE, V(0, 1, 0))
            p.face([loops[1][j], loops[1][n], mid], "CrimsonEye", EYE, V(0, 1, 0))
    # Jagged hair: spikes swept back and down, two uneven bangs.
    for i in range(14):
        theta = math.radians(55 + i * (250 / 13.0))
        for phi, length in ((2.35, 0.085), (1.75, 0.10)):
            if phi < 2.0 and i % 2:
                continue
            base = head_point(theta, phi) * 1.0
            d = (base - HEAD_C).normalized()
            tip = base + d * (0.030 + 0.012 * (i % 3)) + V(0, -0.025, -length * (0.7 + 0.15 * (i % 4)))
            p.cone(base - d * 0.006, tip, 0.024, 4, "Head", "ObsidianCloak", CLOTH, "head")
    for theta, drop in ((-38, 0.075), (-12, 0.048), (14, 0.062), (40, 0.095)):
        base = head_point(math.radians(theta), 2.45)
        tip = V(base.x * 1.35, face_y(base.x * 0.6, base.z - drop, 0.022), base.z - drop)
        p.cone(base, tip, 0.018, 4, "Head", "ObsidianCloak", CLOTH, "head")
    return p


def veil_weights(theta_deg, z, top=1.42, span=0.34):
    """Chest at the shoulders, handing over to the matching veil bone lower down."""
    a = ((theta_deg + 180) % 360) - 180  # 0 = front, +90 = +X
    veil = clamp((top - z) / span)
    if veil <= 0.0:
        return {"Chest": 1.0}
    back = smooth((abs(a) - 105) / 55.0)
    side = "Veil_L" if a > 0 else "Veil_R"
    w = {"Chest": 1.0 - veil}
    if back > 0:
        w["Veil_Back"] = veil * back
    if back < 1:
        w[side] = veil * (1.0 - back)
    return {k: v for k, v in w.items() if v > 0.001}


def polar(theta_deg, rx, ry, z, cy=-0.008):
    t = math.radians(theta_deg)
    return V(rx * math.sin(t), cy + ry * math.cos(t), z)


def radial_out(p):
    return V(p.x, p.y + 0.008, 0.02)


def mantle_tier(p, a0, a1, cols, top, mid, low, hem, paint, trim=False):
    """One tattered layer from angle a0 to a1. hem(i) -> bottom z of point i."""
    grid, wg = [], []
    n = cols * 2 + 1
    for r in (0, 1, 3):
        row, wrow = [], []
        for c in range(n):
            th = lerp(a0, a1, c / (n - 1))
            tip = hem(c)
            if r == 0:
                pos = polar(th, *top)
            elif r == 1:
                pos = polar(th, *mid)
            else:
                flare = 1.10 if c % 2 else 1.02
                pos = polar(th, low[0] * flare, low[1] * flare, tip)
            row.append(pos)
            wrow.append(veil_weights(th, pos.z))
        grid.append(row)
        wg.append(wrow)
    p.sheet(grid, wg, "ObsidianCloak", paint, radial_out, "cloak", 0.006, CLOTH_INNER_SEAM)
    if trim:
        band, bw = [[], []], [[], []]
        for c in range(n):
            th = lerp(a0, a1, c / (n - 1))
            a, b = grid[1][c], grid[2][c]
            for r, f in enumerate((0.70, 0.92)):
                pos = a.lerp(b, f)
                pos += radial_out(pos).normalized() * 0.007
                band[r].append(pos)
                bw[r].append(veil_weights(th, pos.z))
        p.sheet(band, bw, "GildedFiligree", BRASS, radial_out, "cloak", 0.003, BRASS)


def slot_cloak():
    p = Part("Slot_VeilCloak_HERO")
    # Standing collar, ~10 cm, open at the throat. Two shells so it has an inside.
    n = 13
    grid = []
    for z, rx, ry in ((1.465, 0.108, 0.100), (1.520, 0.106, 0.102), (1.570, 0.130, 0.122)):
        row = []
        for c in range(n):
            th = lerp(16, 344, c / (n - 1))
            peak = 0.018 * smooth((abs(((th + 180) % 360) - 180) - 100) / 60.0) if z > 1.55 else 0.0
            dip = -0.022 if z > 1.55 and (c in (0, n - 1)) else 0.0
            row.append(polar(th, rx, ry, z + peak + dip))
        grid.append(row)
    p.sheet(grid, [[{"Chest": 1.0}] * n for _ in grid], "ObsidianCloak", CLOTH, radial_out, "collar", 0.012, CLOTH_DEEP)
    # Zipper tab and twin-ring brass throat clasp.
    p.box((0, 0.120, 1.436), (0.013, 0.008, 0.040), "Chest", "GildedFiligree", BRASS, "collar_front")
    p.box((0, 0.116, 1.468), (0.052, 0.008, 0.007), "Chest", "GildedFiligree", BRASS, "collar_front")
    for k in (1, -1):
        p.torus((0.026 * k, 0.114, 1.480), (0.019, 0, 0), (0, 0, 0.019), 0.0045, 8, 4, "Chest", "GildedFiligree", BRASS, "collar_front")

    # Tier 1: shoulder capelet with the bronze hem.
    mantle_tier(p, 38, 322, 8, (0.115, 0.102, 1.500), (0.255, 0.150, 1.455), (0.315, 0.180, 0),
                lambda c: (1.205 if c % 4 == 1 else 1.265) if c % 2 else 1.335, CLOTH, trim=True)
    # Tier 2: longer, asymmetric (the +X side hangs lower).
    mantle_tier(p, 58, 302, 6, (0.120, 0.106, 1.470), (0.235, 0.165, 1.330), (0.300, 0.215, 0),
                lambda c: ((0.94 if c < 6 else 1.07) - (0.09 if c % 4 == 1 else 0.0)) if c % 2 else 1.16, CLOTH_DEEP)
    # Tier 3: long pointed V strips to mid-calf.
    strips = [(70, 0.62, 0.085), (96, 0.40, 0.080), (122, 0.52, 0.105), (150, 0.30, 0.115),
              (178, 0.36, 0.125), (206, 0.28, 0.115), (234, 0.48, 0.105), (262, 0.58, 0.080), (290, 0.76, 0.080)]
    for th, tip, width in strips:
        spine, widths, weights = [], [], []
        for t, wf in ((0.0, 0.8), (0.28, 1.15), (0.55, 0.9), (0.78, 0.75), (1.0, 0.02)):
            z = lerp(1.36, tip, t)
            pos = polar(th, 0.17 + 0.17 * t, 0.135 + 0.17 * t, z)
            spine.append(pos)
            widths.append(width * wf)
            weights.append(veil_weights(th, z, 1.38, 0.30))
        t = math.radians(th)
        p.strip(spine, widths, (math.cos(t), -math.sin(t), 0), weights, "ObsidianCloak", CLOTH, radial_out, "cloak", CLOTH_INNER_SEAM)
    return p


def torso_weights(z):
    if z < 1.04:
        return {"Hips": 1.0}
    if z < 1.16:
        t = (z - 1.04) / 0.12
        return {"Hips": 1.0 - t, "Spine": t}
    if z < 1.23:
        return {"Spine": 1.0}
    if z < 1.34:
        t = (z - 1.23) / 0.11
        return {"Spine": 1.0 - t, "Chest": t}
    return {"Chest": 1.0}


# z, half width, half depth
TORSO = [(0.98, 0.132, 0.098), (1.08, 0.120, 0.090), (1.16, 0.128, 0.098), (1.25, 0.150, 0.108),
         (1.34, 0.168, 0.112), (1.42, 0.172, 0.100), (1.47, 0.115, 0.082), (1.50, 0.062, 0.058)]


def torso_front(x, z, lift):
    for (z0, rx0, ry0), (z1, rx1, ry1) in zip(TORSO, TORSO[1:]):
        if z <= z1:
            t = clamp((z - z0) / (z1 - z0))
            rx, ry = lerp(rx0, rx1, t), lerp(ry0, ry1, t)
            return ry * math.sqrt(max(1.0 - (x / rx) ** 2, 0.15)) + lift
    return TORSO[-1][2] + lift


def front_out(_p):
    return V(0, 1, 0)


def slot_upper():
    p = Part("Slot_UpperGarb_HERO")
    p.tube([p.zring(z, rx, ry, torso_weights(z)) for z, rx, ry in TORSO], 12, "ObsidianCloak", CLOTH_DEEP, "torso")
    # Crossed kimono lapels, left over right.
    for k, lift in ((1, 0.016), (-1, 0.010)):
        grid, wg = [], []
        for i in range(5):
            t = i / 4.0
            z = lerp(1.465, 1.09, t)
            x = lerp(0.095 * k, -0.045 * k, t)
            row = [V(x + dx, torso_front(x + dx, z, lift), z) for dx in (-0.024, 0.024)]
            grid.append(row)
            wg.append([torso_weights(z)] * 2)
        p.sheet(grid, wg, "TarnishedIron", LEATHER, front_out, "torso", 0.004)
    # The two pale stole ribbons, chest to obi.
    for k in (1, -1):
        grid, wg = [], []
        for i in range(6):
            t = i / 5.0
            z = lerp(1.455, 1.085, t)
            x = k * lerp(0.082, 0.052, t)
            w = 0.021 + (0.005 if i % 3 == 1 else -0.002 if i % 3 == 2 else 0.0)
            row = [V(x + dx, torso_front(x + dx, z, 0.027), z) for dx in (-w, w)]
            grid.append(row)
            wg.append([torso_weights(z)] * 2)
        p.sheet(grid, wg, "AshVestment", BONE_CLOTH, front_out, "torso", 0.005, BONE_CLOTH)
    # Multi-wrap obi.
    for i, (z, grow, mat) in enumerate(((0.975, 0.028, "TarnishedIron"), (1.012, 0.038, "ObsidianCloak"),
                                        (1.048, 0.030, "TarnishedIron"), (1.082, 0.024, "ObsidianCloak"))):
        rx, ry = 0.124 + grow, 0.092 + grow
        paint = LEATHER if i % 2 == 0 else CLOTH
        p.tube([p.zring(z - 0.021, rx - 0.006, ry - 0.006, torso_weights(z)),
                p.zring(z, rx, ry, torso_weights(z)),
                p.zring(z + 0.021, rx - 0.006, ry - 0.006, torso_weights(z))], 12, mat, paint, "torso", False, False)
    # Upper arms and tattered sleeves.
    for s, k in (("L", 1), ("R", -1)):
        arm, elbow = "Arm_" + s, "Elbow_" + s

        def ring(x, r, w, y=0.0, z=1.43):
            return ((x * k, y, z), (0, r, 0), (0, 0, r), w)

        p.tube([ring(0.135, 0.062, {"Chest": 0.6, arm: 0.4}), ring(0.21, 0.064, arm), ring(0.34, 0.050, arm),
                ring(0.43, 0.043, {arm: 0.7, elbow: 0.3}), ring(0.48, 0.043, {arm: 0.2, elbow: 0.8})],
               8, "ObsidianCloak", CLOTH_DEEP, "arm_" + s, False, False)
        n = 8
        grid, wg = [[], [], []], [[], [], []]
        for c in range(n + 1):
            t = 2 * math.pi * c / n
            hem = 0.455 if c % 2 == 0 else 0.385
            for r, (x, rad) in enumerate(((0.185, 0.074), (0.31, 0.078), (hem, 0.082 if c % 2 == 0 else 0.074))):
                grid[r].append(V(x * k, math.cos(t) * rad, 1.43 + math.sin(t) * rad))
                wg[r].append({arm: 1.0})
        p.sheet(grid, wg, "ObsidianCloak", CLOTH, lambda q: V(0, q.y, q.z - 1.43), "arm_" + s)
    return p


def leg_x(z):
    return lerp(0.130, 0.100, clamp((z - 0.085) / 0.835))


def slot_lower():
    p = Part("Slot_LowerSkirt_HERO")
    p.tube([p.zring(0.855, 0.105, 0.078, "Hips"), p.zring(0.92, 0.140, 0.100, "Hips"),
            p.zring(0.99, 0.128, 0.094, "Hips")], 10, "ObsidianCloak", CLOTH_DEEP, "pelvis")
    for s, k in (("L", 1), ("R", -1)):
        hip, knee, foot = "Hip_" + s, "Knee_" + s, "Foot_" + s
        tag = "leg_" + s

        def ring(z, rx, ry, w, y=0.0):
            return ((leg_x(z) * k, y, z), (rx, 0, 0), (0, ry, 0), w)

        # Tapered baggy trousers.
        p.tube([ring(0.38, 0.056, 0.058, knee), ring(0.43, 0.092, 0.095, knee, 0.006),
                ring(0.50, 0.080, 0.086, {hip: 0.5, knee: 0.5}, 0.012), ring(0.57, 0.092, 0.096, {hip: 0.85, knee: 0.15}, 0.01),
                ring(0.72, 0.098, 0.100, hip), ring(0.86, 0.086, 0.090, hip),
                ring(0.93, 0.068, 0.072, {hip: 0.5, "Hips": 0.5})], 8, "ObsidianCloak", CLOTH, tag, False, False)
        # Tall boot shaft.
        p.tube([ring(0.065, 0.058, 0.064, {knee: 0.4, foot: 0.6}), ring(0.12, 0.052, 0.058, knee),
                ring(0.27, 0.064, 0.070, knee), ring(0.41, 0.071, 0.076, knee)], 8, "TarnishedIron", LEATHER, tag, False, False)
        # Straps with buckles, then the lacing.
        for z in (0.16, 0.255, 0.35):
            rx = lerp(0.060, 0.076, (z - 0.12) / 0.29)
            p.tube([ring(z - 0.011, rx, rx + 0.006, knee), ring(z + 0.011, rx + 0.001, rx + 0.007, knee)],
                   8, "ObsidianCloak", CLOTH_DEEP, tag, False, False)
            p.box(((leg_x(z) + rx) * k, 0.0, z), (0.010, 0.022, 0.018), knee, "GildedFiligree", BRASS, tag)
        for i, z in enumerate((0.19, 0.22, 0.30)):
            tilt = Matrix.Rotation(math.radians(24 if i % 2 else -24), 3, "Y")
            p.box((leg_x(z) * k, lerp(0.064, 0.080, (z - 0.12) / 0.29), z), (0.062, 0.006, 0.008), knee,
                  "AshVestment", BONE_CLOTH, tag, tilt)
        # Foot, sole flat on z = 0.
        x = 0.130 * k
        sections = [(-0.068, 0.044, 0.095), (-0.01, 0.060, 0.115), (0.07, 0.060, 0.080), (0.135, 0.052, 0.058), (0.175, 0.022, 0.036)]
        rows = []
        for y, w, h in sections:
            profile = ((-w, 0.0), (w, 0.0), (w, h * 0.65), (w * 0.55, h), (-w * 0.55, h), (-w, h * 0.65))
            rows.append([p.v((x + dx, y, dz), foot, "foot") for dx, dz in profile])
        for i in range(len(rows) - 1):
            for j in range(6):
                q = [rows[i][j], rows[i][(j + 1) % 6], rows[i + 1][(j + 1) % 6], rows[i + 1][j]]
                mid = sum((p.verts[v] for v in q), Vector()) / 4
                p.face(q, "TarnishedIron", LEATHER, mid - V(x, mid.y, 0.04))
        p.face(rows[0], "TarnishedIron", LEATHER, V(0, -1, 0))
        p.face(rows[-1], "TarnishedIron", LEATHER, V(0, 1, 0))

    def drape(theta, z):
        a = ((theta + 180) % 360) - 180
        side = "L" if a > 0 else "R"
        follow = clamp((0.96 - z) / 0.30) * (0.55 if abs(a) > 150 else 0.85)
        low = clamp((0.56 - z) / 0.16)
        w = {"Hips": 1.0 - follow, "Hip_" + side: follow * (1.0 - low), "Knee_" + side: follow * low}
        return {k: v for k, v in w.items() if v > 0.001}

    # Split jagged robe tails, open at the front.
    tails = [(48, 0.58, 0.105), (80, 0.46, 0.110), (112, 0.60, 0.110), (146, 0.42, 0.120), (180, 0.54, 0.105),
             (214, 0.40, 0.120), (248, 0.57, 0.110), (280, 0.50, 0.110), (312, 0.64, 0.105)]
    for th, tip, width in tails:
        spine, widths, weights = [], [], []
        for t, wf in ((0.0, 0.85), (0.55, 1.1), (1.0, 0.02)):
            z = lerp(0.99, tip, t)
            spine.append(polar(th, 0.155 + 0.085 * t, 0.120 + 0.085 * t, z, 0.0))
            widths.append(width * wf)
            weights.append(drape(th, z))
        t = math.radians(th)
        p.strip(spine, widths, (math.cos(t), -math.sin(t), 0), weights, "ObsidianCloak", CLOTH, radial_out, "skirt")
    # The two bone-white front strips continue to mid-shin.
    for k, tip in ((1, 0.30), (-1, 0.36)):
        spine, widths, weights = [], [], []
        for i, (z, w, y) in enumerate(((0.985, 0.046, 0.140), (0.84, 0.052, 0.150), (0.70, 0.040, 0.152),
                                       (0.57, 0.050, 0.150), (0.45, 0.034, 0.138), (tip, 0.002, 0.130))):
            spine.append(V(k * (0.056 + 0.008 * i + (0.008 if i % 2 else 0)), y, z))
            widths.append(w)
            weights.append(drape(40 * k, z))
        p.strip(spine, widths, (1, 0, 0), weights, "AshVestment", BONE_CLOTH, front_out, "skirt", BONE_CLOTH)
    return p


def slot_gauntlet():
    p = Part("Slot_Weapon_GAUNTLET")
    for s, k in (("L", 1), ("R", -1)):
        elbow, hand, tag = "Elbow_" + s, "Hand_" + s, "arm_" + s

        def ring(x, ry, rz, w, tilt=0.0):
            return ((x * k, 0, 1.43), (tilt, ry, 0), (0, 0, rz), w)

        # Forearm ~8% slimmer (Q1/X2 item 6) and the wrist weights blend over four rings into the glove, so a
        # punched wrist bends smoothly instead of kinking where the tube met the glove box.
        p.tube([ring(0.43, 0.036, 0.036, {"Arm_" + s: 0.5, elbow: 0.5}), ring(0.50, 0.046, 0.046, elbow),
                ring(0.60, 0.038, 0.038, elbow), ring(0.66, 0.033, 0.032, {elbow: 0.75, hand: 0.25}),
                ring(0.71, 0.030, 0.028, {elbow: 0.4, hand: 0.6}), ring(0.74, 0.030, 0.028, hand)],
               8, "TarnishedIron", LEATHER, tag, False, False)
        # Bandage turns: slightly proud, alternately skewed.
        for i in range(4):
            x = 0.495 + i * 0.058
            r = lerp(0.049, 0.035, i / 3.0)
            tilt = 0.012 if i % 2 else -0.012
            p.tube([ring(x - 0.010, r, r, elbow, tilt), ring(x + 0.010, r - 0.002, r - 0.002, elbow, tilt)],
                   8, "ObsidianCloak" if i % 2 else "TarnishedIron", CLOTH_DEEP if i % 2 else LEATHER, tag, False, False)
        # Fingerless glove, bare finger ends.
        p.box((0.752 * k, 0.0, 1.430), (0.064, 0.074, 0.040), hand, "ObsidianCloak", LEATHER, tag)
        p.box((0.756 * k, 0.0, 1.453), (0.040, 0.066, 0.012), hand, "TarnishedIron", STEEL, tag)
        for i in range(3):
            y = -0.024 + i * 0.024
            p.box((0.796 * k, y, 1.432), (0.026, 0.022, 0.026), hand, "ObsidianCloak", LEATHER, tag)
            p.box((0.819 * k, y, 1.424), (0.022, 0.018, 0.018), hand, "AnimeFaceSkin", SKIN, tag)
        yaw = Matrix.Rotation(math.radians(-35 * k), 3, "Z")
        p.box((0.752 * k, 0.048, 1.418), (0.044, 0.020, 0.022), hand, "ObsidianCloak", LEATHER, tag, yaw)
    return p


def slot_odachi():
    p = Part("Slot_Weapon_HERO")
    x, z = -0.765, 1.418

    def ring(y, rx, rz, dz=0.0):
        return ((x, y, z + dz), (rx, 0, 0), (0, 0, rz), "Hand_R")

    p.tube([ring(-0.19, 0.014, 0.018), ring(0.12, 0.014, 0.018)], 8, "TarnishedIron", LEATHER, "weapon")
    for i in range(4):
        y = -0.160 + i * 0.072
        p.tube([ring(y, 0.0165, 0.0205), ring(y + 0.012, 0.0165, 0.0205)], 6, "ObsidianCloak", CLOTH, "weapon", False, False)
    p.tube([ring(-0.215, 0.017, 0.022), ring(-0.19, 0.017, 0.022)], 8, "GildedFiligree", BRASS, "weapon")
    p.torus((x, 0.128, z), (0.040, 0, 0), (0, 0, 0.050), 0.008, 10, 4, "Hand_R", "GildedFiligree", BRASS, "weapon")
    p.tube([ring(0.12, 0.030, 0.040), ring(0.136, 0.030, 0.040)], 8, "TarnishedIron", STEEL, "weapon")
    # Blade: diamond section split into a dark spine and a pale edge.
    stations = [(0.136, 0.034, 0.000), (0.36, 0.032, 0.004), (0.62, 0.030, 0.018), (0.88, 0.028, 0.042),
                (1.10, 0.025, 0.074), (1.24, 0.002, 0.108)]
    rows = []
    for y, h, rise in stations:
        c = z + rise
        rows.append([p.v((x, y, c + h), "Hand_R", "weapon"), p.v((x + 0.0065, y, c), "Hand_R", "weapon"),
                     p.v((x, y, c - h), "Hand_R", "weapon"), p.v((x - 0.0065, y, c), "Hand_R", "weapon")])
    for i in range(len(rows) - 1):
        for j in range(4):
            q = [rows[i][j], rows[i][(j + 1) % 4], rows[i + 1][(j + 1) % 4], rows[i + 1][j]]
            mid = sum((p.verts[v] for v in q), Vector()) / 4
            core = (p.verts[rows[i][0]] + p.verts[rows[i][2]] + p.verts[rows[i + 1][0]] + p.verts[rows[i + 1][2]]) / 4
            edge = j in (1, 2)
            p.face(q, "AshVestment" if edge else "ObsidianIndigo", STEEL if edge else LACQUER, mid - core)
    return p


# ---------------------------------------------------------------------------
# Customization shape keys: offset(position, tag) per key
# ---------------------------------------------------------------------------
def bell(z, lo, hi):
    if z <= lo or z >= hi:
        return 0.0
    return math.sin(math.pi * (z - lo) / (hi - lo))


def morph_shoulder_width(p, tag):
    if tag in ("head", "halo", "neck", "collar", "collar_front"):
        return Vector()
    f = smooth((abs(p.x) - 0.06) / 0.12) * smooth((p.z - 1.18) / 0.18)
    return V(math.copysign(0.030 * f, p.x), 0, 0)


def morph_torso_build(p, tag):
    if tag.startswith("arm") or tag.startswith("leg") or tag in ("head", "halo", "weapon", "foot"):
        return Vector()
    f = 0.16 * bell(p.z, 0.90, 1.52)
    return V(p.x * f * clamp((0.34 - abs(p.x)) / 0.12), p.y * f, 0)


def morph_jaw_sharpness(p, tag):
    if tag != "head" or p.z > 1.665:
        return Vector()
    f = smooth((1.665 - p.z) / 0.09)
    front = clamp(p.y / 0.08)
    return V(-p.x * 0.28 * f, 0.010 * f * front, -0.012 * f * front)


def morph_chest_depth(p, tag):
    if tag.startswith("arm") or tag in ("head", "halo", "neck", "weapon"):
        return Vector()
    f = bell(p.z, 1.14, 1.50) * clamp((0.24 - abs(p.x)) / 0.12)
    return V(0, (0.032 if p.y > 0 else -0.012) * f, 0)


def morph_limb_bulk(p, tag):
    if tag.startswith("arm"):
        f = 0.24 * smooth((abs(p.x) - 0.17) / 0.08) * (1.0 - smooth((abs(p.x) - 0.69) / 0.05))
        return V(0, p.y * f, (p.z - 1.43) * f)
    if tag.startswith("leg"):
        cx = math.copysign(leg_x(p.z), p.x)
        f = 0.20 * smooth((p.z - 0.08) / 0.12) * (1.0 - smooth((p.z - 0.82) / 0.12))
        return V((p.x - cx) * f, p.y * f, 0)
    if tag == "neck":
        return V(p.x * 0.15, p.y * 0.15, 0)
    return Vector()


def morph_collar_flare(p, tag):
    if tag != "collar":
        return Vector()
    f = 0.38 * smooth((p.z - 1.465) / 0.11)
    return V(p.x * f, p.y * f, 0.020 * f)


MORPHS = [
    ("morph_shoulder_width", morph_shoulder_width),
    ("morph_torso_build", morph_torso_build),
    ("morph_jaw_sharpness", morph_jaw_sharpness),
    ("morph_chest_depth", morph_chest_depth),
    ("morph_limb_bulk", morph_limb_bulk),
    ("morph_collar_flare", morph_collar_flare),
]


def make_object(part, arm):
    me = bpy.data.meshes.new(part.name)
    me.from_pydata([tuple(v) for v in part.verts], [], [f[0] for f in part.faces])
    assert not me.validate(), "invalid geometry in " + part.name
    obj = bpy.data.objects.new(part.name, me)
    bpy.context.scene.collection.objects.link(obj)

    me.materials.append(get_material("InkAtlas"))
    me.uv_layers.new(name="UVMap")
    me.uv_layers.new(name="InkIndex")
    # Fetch by name AFTER both exist: adding a layer reallocates the data.
    uv = me.uv_layers["UVMap"]
    ink = me.uv_layers["InkIndex"]
    flat = []
    li = 0
    for poly, (_idx, mat, paints, uvs) in zip(me.polygons, part.faces):
        poly.use_smooth = True
        index = float(INK_INDEX[INK_ALIAS.get(mat, mat)])
        for paint, coord in zip(paints, uvs):
            flat.extend(paint)
            uv.data[li].uv = coord
            ink.data[li].uv = (index, 0.0)
            li += 1
    # Crisp creases first, then proxy normals on the domes, then shape keys.
    me.set_sharp_from_angle(angle=math.radians(38))
    if part.dome:
        me.update()
        normals = [tuple(part.dome.get(loop.vertex_index, (0.0, 0.0, 0.0))) for loop in me.loops]
        me.normals_split_custom_set(normals)

    col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    # `color` (linear), NOT `color_srgb`: glTF COLOR_0 is written from the linear
    # value, so this is the path that lands the raw numbers in the shader.
    col.data.foreach_set("color", flat)
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = me.color_attributes.active_color_index

    groups = {}
    for i, weights in enumerate(part.weights):
        total = sum(weights.values())
        for bone, w in weights.items():
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([i], w / total, "REPLACE")

    obj.shape_key_add(name="Basis", from_mix=False)
    wanted = MORPHS if part.name != "Slot_Weapon_HERO" else []
    for key_name, fn in wanted:
        key = obj.shape_key_add(name=key_name, from_mix=False)
        for i, p in enumerate(part.verts):
            key.data[i].co = p + fn(p, part.tags[i])
        key.value = 0.0
    if not wanted:
        obj.shape_key_clear()

    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return obj


# ---------------------------------------------------------------------------
# Posing: torso is FK (armature-axis degrees), limbs are two-bone IK.
# X- leans forward, Z+ turns the Arm_L (+X) shoulder forward.
# ---------------------------------------------------------------------------
def rot(deg):
    return Euler([math.radians(a) for a in deg], "XYZ").to_matrix()


def frame(direction, pole):
    x = direction.normalized()
    y = pole - x * pole.dot(x)
    if y.length < 1e-5:
        y = x.orthogonal()
    y.normalize()
    return Matrix((x, y, x.cross(y))).transposed()


def solve_pose(arm, pose):
    """Return (local deltas per bone in armature axes, hips offset)."""
    glob = {"Root": Matrix.Identity(3)}
    pos = {"Root": V(0, 0, 0)}
    local = {"Root": Matrix.Identity(3)}
    hips_off = Vector(pose["hips"])

    def place(name):
        par = PARENT[name]
        pos[name] = pos[par] + glob[par] @ (HEAD_POS[name] - HEAD_POS[par])
        if name == "Hips":
            pos[name] += hips_off

    def fk(name, delta):
        place(name)
        local[name] = delta
        glob[name] = glob[PARENT[name]] @ delta

    for name, key in (("Hips", "hips_rot"), ("Spine", "spine"), ("Chest", "chest"), ("Neck", "neck"),
                      ("Head", "head"), ("Halo", "halo"), ("Veil_Back", "veil_b"), ("Veil_L", "veil_l"), ("Veil_R", "veil_r")):
        fk(name, rot(pose[key]))

    def ik(a, b, c, target, pole, pole_rest):
        place(a)
        s = pos[a]
        l1 = (HEAD_POS[b] - HEAD_POS[a]).length
        l2 = (HEAD_POS[c] - HEAD_POS[b]).length
        to = Vector(target) - s
        d = clamp(to.length, abs(l1 - l2) + 0.02, (l1 + l2) * 0.999)
        u = to.normalized()
        p = Vector(pole) - u * Vector(pole).dot(u)
        p = p.normalized() if p.length > 1e-5 else u.orthogonal().normalized()
        along = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        out = math.sqrt(max(l1 * l1 - along * along, 0.0))
        mid = s + u * along + p * out
        end = s + u * d
        ga = frame(mid - s, p) @ frame(HEAD_POS[b] - HEAD_POS[a], pole_rest).inverted()
        gb = frame(end - mid, p) @ frame(HEAD_POS[c] - HEAD_POS[b], pole_rest).inverted()
        glob[a] = ga
        local[a] = glob[PARENT[a]].inverted() @ ga
        place(b)
        glob[b] = gb
        local[b] = ga.inverted() @ gb

    for s in ("L", "R"):
        low = s.lower()
        # Hand targets are relative to the shoulder, in chest-yaw space.
        place("Arm_" + s)
        yaw = rot((0, 0, pose["hips_rot"][2] + pose["spine"][2] + pose["chest"][2]))
        target = pos["Arm_" + s] + yaw @ Vector(pose["hand_" + low])
        ik("Arm_" + s, "Elbow_" + s, "Hand_" + s, target, yaw @ Vector(pose["elbow_" + low]), V(0, -1, 0))
        fk("Hand_" + s, rot(pose["wrist_" + low]))
        ik("Hip_" + s, "Knee_" + s, "Foot_" + s, pose["foot_" + low], pose["knee_" + low], V(0, 1, 0))
        foot_world = rot((pose["toe_" + low], 0, pose["yaw_" + low]))
        fk("Foot_" + s, glob["Knee_" + s].inverted() @ foot_world)
    return local, hips_off


BASE = dict(
    hips=(0, 0, -0.025), hips_rot=(0, 0, 0), spine=(-2, 0, 0), chest=(-2, 0, 0), neck=(2, 0, 0), head=(0, 0, 0),
    halo=(0, 0, 0), veil_b=(0, 0, 0), veil_l=(0, 0, 0), veil_r=(0, 0, 0),
    hand_l=(0.13, 0.05, -0.51), elbow_l=(0.5, -1.0, 0.0), wrist_l=(0, 0, 0),
    hand_r=(-0.13, 0.05, -0.51), elbow_r=(-0.5, -1.0, 0.0), wrist_r=(0, 0, 0),
    foot_l=(0.17, 0.03, 0.085), knee_l=(0.15, 1.0, 0.0), toe_l=0, yaw_l=-10,
    foot_r=(-0.17, -0.03, 0.085), knee_r=(-0.15, 1.0, 0.0), toe_r=0, yaw_r=10,
)


def P(base=None, **kw):
    out = dict(base or BASE)
    out.update(kw)
    return out


def mirror(pose):
    def flip(v):
        return (-v[0], v[1], v[2])

    def flip_rot(v):
        return (v[0], -v[1], -v[2])

    out = {}
    for key in ("hips_rot", "spine", "chest", "neck", "head", "halo", "veil_b"):
        out[key] = flip_rot(pose[key])
    out["hips"] = flip(pose["hips"])
    out["veil_l"], out["veil_r"] = flip_rot(pose["veil_r"]), flip_rot(pose["veil_l"])
    for a, b in (("l", "r"), ("r", "l")):
        for key in ("hand", "elbow", "foot", "knee"):
            out[f"{key}_{a}"] = flip(pose[f"{key}_{b}"])
        out["wrist_" + a] = flip_rot(pose["wrist_" + b])
        out["toe_" + a] = pose["toe_" + b]
        out["yaw_" + a] = -pose["yaw_" + b]
    return out


def clip_table():
    idle = P()
    breathe = P(hips=(0, 0, -0.042), spine=(-3.5, 0, 0), chest=(0, 0, 0), head=(-2, 0, 0), halo=(0, 5, 8),
                veil_b=(-7, 0, 0), veil_l=(0, -6, 0), veil_r=(0, 6, 0),
                hand_l=(0.15, 0.06, -0.50), hand_r=(-0.15, 0.06, -0.50))

    stance = P(hips=(0, 0, -0.12), hips_rot=(0, 0, -12), spine=(-8, 0, 0), chest=(-4, 0, -6), head=(4, 0, 15),
               foot_l=(0.20, 0.22, 0.085), foot_r=(-0.21, -0.20, 0.085), yaw_r=35,
               hand_l=(-0.02, 0.30, -0.20), elbow_l=(0.6, -0.4, -0.7),
               hand_r=(0.05, 0.28, -0.28), elbow_r=(-0.8, -0.4, -0.5), veil_b=(-10, 0, 0))

    # Sword clips drive Arm_R.
    up_wind = P(stance, hips=(0, -0.02, -0.22), chest=(-10, 0, 25), spine=(-12, 0, 10),
                hand_r=(0.34, 0.10, -0.40), elbow_r=(-0.3, -0.2, -1.0), wrist_r=(-30, 0, 20), veil_r=(-15, 12, 0))
    up_hit = P(stance, hips=(0, 0.10, -0.05), chest=(10, 0, -30), spine=(4, 0, -12),
               hand_r=(-0.12, 0.28, 0.42), elbow_r=(-1.0, -0.2, 0.0), wrist_r=(35, 0, 45),
               hand_l=(0.22, -0.18, -0.34), veil_b=(-38, 0, 0), veil_r=(-20, 35, 0), veil_l=(-20, -15, 0))
    up_follow = P(up_hit, hips=(0, 0.11, -0.07), hand_r=(-0.28, 0.14, 0.46), veil_b=(-25, 0, 0))

    down_wind = P(stance, hips=(0, -0.06, -0.08), spine=(8, 0, 0), chest=(10, 0, -8), head=(-12, 0, 8),
                  hand_r=(0.04, -0.06, 0.46), elbow_r=(-1.0, 0.2, 0.2), wrist_r=(55, 0, 0),
                  hand_l=(-0.06, 0.12, 0.30), elbow_l=(1.0, 0.1, 0.0), veil_b=(8, 0, 0), halo=(8, 0, 0))
    down_hit = P(stance, hips=(0, 0.18, -0.30), spine=(-24, 0, 0), chest=(-16, 0, 6), head=(26, 0, 0),
                 foot_l=(0.20, 0.42, 0.085), foot_r=(-0.22, -0.30, 0.085),
                 hand_r=(0.10, 0.46, -0.28), elbow_r=(-1.0, -0.2, 0.0), wrist_r=(-10, 0, 70),
                 hand_l=(-0.08, 0.38, -0.30), veil_b=(-48, 0, 0), veil_l=(-28, -22, 0), veil_r=(-28, 22, 0))

    side_wind = P(stance, chest=(-4, 0, -42), spine=(-8, 0, -18), head=(4, 0, 50),
                  hand_r=(-0.48, -0.16, -0.02), elbow_r=(-0.2, -0.6, -0.8), wrist_r=(0, 0, -35),
                  hand_l=(-0.05, 0.36, -0.14), veil_r=(10, 10, 0))
    side_mid = P(stance, hips=(0, 0.10, -0.18), chest=(-6, 0, 0), spine=(-10, 0, 0), head=(5, 0, 0),
                 hand_r=(-0.05, 0.52, -0.06), elbow_r=(-1.0, -0.1, -0.4), wrist_r=(0, 0, 55),
                 hand_l=(0.30, 0.00, -0.28), veil_b=(-35, 0, 0), veil_r=(-20, 38, 0))
    side_end = P(stance, hips=(0, 0.12, -0.20), chest=(-6, 0, 40), spine=(-10, 0, 20), head=(5, 0, -45),
                 hand_r=(0.45, 0.12, -0.08), elbow_r=(0.0, 0.6, -1.0), wrist_r=(0, 0, 55),
                 hand_l=(0.30, -0.22, -0.30), veil_b=(-30, 0, -25), veil_l=(-10, -30, 0), veil_r=(-25, 20, 0))

    guard = P(stance, hand_r=(0.20, 0.30, -0.12), elbow_r=(-0.7, -0.2, -0.8), wrist_r=(55, 0, 0),
              hand_l=(-0.14, 0.32, -0.06), elbow_l=(0.7, -0.2, -0.8))
    guard_a = P(guard, hips=(0.035, 0, -0.13), spine=(-8, 3, 0), veil_b=(-10, 0, 6), halo=(0, 6, 0))
    guard_b = P(guard, hips=(-0.035, 0, -0.13), spine=(-8, -3, 0), veil_b=(-10, 0, -6), halo=(0, -6, 0))

    # Dual cast: wide low stance, both hands cupped around the orb at the sternum.
    cast = P(hips=(0, -0.02, -0.27), spine=(-12, 0, 0), chest=(-10, 0, 0), neck=(6, 0, 0), head=(12, 0, 0),
             halo=(-28, 0, 0), foot_l=(0.37, 0.10, 0.085), foot_r=(-0.37, -0.08, 0.085),
             knee_l=(0.7, 0.7, 0.0), knee_r=(-0.7, 0.7, 0.0), yaw_l=-35, yaw_r=35,
             hand_l=(-0.085, 0.34, -0.22), elbow_l=(1.0, -0.25, -0.35), wrist_l=(0, -25, 35),
             hand_r=(0.085, 0.34, -0.22), elbow_r=(-1.0, -0.25, -0.35), wrist_r=(0, 25, -35),
             veil_b=(-34, 0, 0), veil_l=(-14, -42, 0), veil_r=(-14, 42, 0))
    cast_in = P(cast, hips=(0, -0.04, -0.20), hand_l=(0.04, 0.24, -0.24), hand_r=(-0.04, 0.24, -0.24),
                veil_l=(-6, -20, 0), veil_r=(-6, 20, 0), halo=(-12, 0, 0))
    cast_tight = P(cast, hips=(0, -0.08, -0.30), chest=(-16, 0, 0), hand_l=(-0.11, 0.24, -0.24),
                   hand_r=(0.11, 0.24, -0.24), veil_b=(-44, 0, 0), veil_l=(-18, -52, 0), veil_r=(-18, 52, 0))
    release = P(cast, hips=(0, 0.17, -0.26), spine=(-14, 0, 0), chest=(-8, 0, 0), head=(18, 0, 0), halo=(-35, 0, 0),
                hand_l=(-0.11, 0.53, -0.12), hand_r=(0.11, 0.53, -0.12), wrist_l=(20, 0, 0), wrist_r=(20, 0, 0),
                veil_b=(-52, 0, 0), veil_l=(-42, -30, 0), veil_r=(-42, 30, 0))

    # Parry: lead forearm sweeps diagonally across the chest, rear fist at the hip.
    parry_load = P(stance, hips=(0, -0.03, -0.18), chest=(-6, 0, 24), spine=(-8, 0, 8), head=(5, 0, -22),
                   hand_l=(-0.33, 0.28, -0.24), elbow_l=(0.4, 0.2, -1.0),
                   hand_r=(0.06, -0.04, -0.43), elbow_r=(-0.3, -1.0, 0.1))
    parry_mid = P(parry_load, chest=(-5, 0, 0), spine=(-8, 0, 0), head=(5, 0, 0),
                  hand_l=(-0.08, 0.40, 0.02), elbow_l=(0.8, 0.0, -0.7), veil_l=(-8, -18, 0))
    parry_wide = P(parry_load, hips=(0.04, 0, -0.20), chest=(-4, 0, -30), spine=(-8, 0, -12), head=(5, 0, 36),
                   hand_l=(0.36, 0.24, 0.13), elbow_l=(0.7, -0.2, -0.7), wrist_l=(0, -20, 0),
                   veil_l=(-12, -40, 0), veil_b=(-22, 0, 14), halo=(0, -12, 0))

    riposte_load = P(parry_wide, hips=(0, -0.05, -0.24), chest=(-8, 0, 22), spine=(-10, 0, 10), head=(6, 0, -25),
                     hand_l=(0.04, 0.34, -0.12), hand_r=(0.02, -0.12, -0.38))
    riposte_hit = P(stance, hips=(0, 0.24, -0.28), spine=(-18, 0, 18), chest=(-10, 0, 30), head=(22, 0, -42),
                    foot_l=(0.20, 0.46, 0.085), foot_r=(-0.20, -0.32, 0.085), toe_r=-28,
                    hand_r=(0.14, 0.57, -0.02), elbow_r=(-1.0, -0.1, -0.2),
                    hand_l=(0.10, -0.08, -0.40), elbow_l=(0.4, -1.0, 0.0),
                    veil_b=(-48, 0, 0), veil_l=(-40, -18, 0), veil_r=(-40, 18, 0), halo=(-20, 0, 0))

    # Strikes.
    box_guard = P(stance, hand_l=(-0.06, 0.27, -0.07), elbow_l=(0.5, -0.2, -1.0),
                  hand_r=(0.08, 0.20, -0.09), elbow_r=(-0.5, -0.2, -1.0))
    jab_hit = P(box_guard, hips=(0, 0.12, -0.14), chest=(-8, 0, -26), spine=(-9, 0, -12), head=(6, 0, 38),
                hand_l=(-0.05, 0.57, 0.01), elbow_l=(1.0, -0.2, -0.3), veil_b=(-30, 0, 0), veil_l=(-24, -10, 0))
    jab_hit = P(jab_hit, hips_rot=(0, 0, -6), chest=(-8, 0, -2), spine=(-9, 0, 4), head=(6, 0, 3))

    cross_load = P(box_guard, hips=(0, -0.08, -0.22), chest=(-4, 0, -26), spine=(-8, 0, -10), head=(5, 0, 46),
                   hand_r=(-0.10, -0.08, -0.22), elbow_r=(-0.6, -1.0, 0.0), veil_b=(-6, 0, 0))
    # Deep low lunge: the whole body drives the straight punch forward.
    lunge = P(hips=(0, 0.32, -0.38), hips_rot=(-6, 0, 12), spine=(-20, 0, 12), chest=(-12, 0, 22),
              neck=(12, 0, -12), head=(24, 0, -32), halo=(-30, 0, 0),
              foot_l=(0.18, 0.78, 0.085), foot_r=(-0.20, -0.36, 0.11), knee_l=(0.2, 1.0, 0.3),
              knee_r=(-0.2, 1.0, 0.0), toe_r=-38, yaw_l=0, yaw_r=28,
              hand_r=(0.15, 0.60, 0.01), elbow_r=(-1.0, -0.1, 0.1), wrist_r=(0, 0, 0),
              hand_l=(0.12, -0.20, -0.30), elbow_l=(0.5, -1.0, 0.2), wrist_l=(0, 0, 0),
              veil_b=(-40, 0, 0), veil_l=(-38, -8, 0), veil_r=(-38, 8, 0))
    lunge_over = P(lunge, hips=(0, 0.36, -0.40), veil_b=(-48, 0, 0), veil_l=(-45, -12, 0), veil_r=(-45, 12, 0))

    hook_load = P(box_guard, hips=(-0.06, -0.12, -0.27), hips_rot=(0, 0, -22), chest=(-8, 0, -34),
                  spine=(-12, 0, -16), head=(8, 0, 68), hand_r=(-0.40, -0.24, -0.06), elbow_r=(-0.3, -0.8, 0.5),
                  hand_l=(-0.10, 0.42, -0.10), veil_b=(-4, 0, 22), veil_r=(8, 26, 0))
    hook_arc = P(box_guard, hips=(0, 0.14, -0.30), chest=(-12, 0, 0), spine=(-15, 0, 0), head=(16, 0, 0),
                 foot_l=(0.19, 0.55, 0.085), foot_r=(-0.20, -0.34, 0.095), toe_r=-20,
                 hand_r=(-0.34, 0.40, 0.02), elbow_r=(-0.9, 0.0, 0.5), hand_l=(0.16, 0.00, -0.28),
                 veil_b=(-45, 0, 22), veil_r=(-35, 35, 0), veil_l=(-35, -8, 0))
    hook_hit = P(lunge, hips=(0.02, 0.35, -0.42), chest=(-14, 0, 30), spine=(-22, 0, 15), head=(26, 0, -45),
                 hand_r=(0.22, 0.58, -0.02))

    upper_load = P(box_guard, hips=(0, 0.02, -0.38), spine=(-26, 0, -10), chest=(-14, 0, -22), head=(30, 0, 30),
                   hand_r=(0.02, 0.12, -0.46), elbow_r=(-0.5, -1.0, -0.2), veil_b=(-5, 0, 0))
    upper_hit = P(box_guard, hips=(0, 0.14, 0.02), spine=(6, 0, 10), chest=(12, 0, 24), head=(-18, 0, -25),
                  foot_r=(-0.19, -0.18, 0.13), toe_r=-40,
                  hand_r=(0.14, 0.22, 0.49), elbow_r=(-0.6, 0.6, -0.3), hand_l=(0.16, -0.06, -0.38),
                  veil_b=(14, 0, 0), veil_l=(0, -28, 0), veil_r=(0, 28, 0), halo=(12, 0, 0))
    upper_peak = P(upper_hit, hips=(0, 0.15, 0.04), hand_r=(0.15, 0.16, 0.52), veil_b=(-16, 0, 0))

    recoil = P(hips=(0, -0.17, -0.10), spine=(16, 0, 8), chest=(14, 6, 14), neck=(8, 0, 0), head=(18, 0, -16),
               halo=(-16, 12, 0), foot_l=(0.18, 0.06, 0.085), foot_r=(-0.20, -0.32, 0.085),
               hand_l=(0.30, 0.24, -0.22), hand_r=(-0.34, 0.06, -0.20),
               veil_b=(-42, 0, 0), veil_l=(-30, -36, 0), veil_r=(-30, 36, 0))
    settle = P(stance, hips=(0, -0.08, -0.16), spine=(-14, 0, 0), head=(2, 0, 6), veil_b=(8, 0, 0))

    # Locomotion. Opposite arm/leg drive; frame 16 repeats frame 0 so it loops.
    contact_l = P(hips=(0, 0.04, -0.10), spine=(-14, 0, -6), chest=(-8, 0, -8), head=(12, 0, 8),
                  foot_l=(0.15, 0.40, 0.085), foot_r=(-0.15, -0.38, 0.22), toe_r=-35,
                  hand_l=(0.14, -0.28, -0.36), hand_r=(-0.12, 0.34, -0.26),
                  veil_b=(-30, 0, 5), veil_l=(-22, -10, 0), veil_r=(-26, 8, 0))
    passing_l = P(contact_l, hips=(0, 0.04, -0.04), spine=(-14, 0, 0), chest=(-8, 0, 0), head=(12, 0, 0),
                  foot_l=(0.15, 0.02, 0.085), foot_r=(-0.15, 0.04, 0.34), toe_r=-20,
                  hand_l=(0.17, 0.00, -0.48), hand_r=(-0.17, 0.00, -0.48), veil_b=(-40, 0, 0))
    contact_r = mirror(contact_l)
    passing_r = mirror(passing_l)

    dash_load = P(stance, hips=(0, -0.04, -0.30), spine=(-22, 0, 0), chest=(-12, 0, 0), head=(26, 0, 0),
                  veil_b=(-12, 0, 0))
    dash_out = P(lunge, hips=(0, 0.28, -0.36), spine=(-28, 0, 0), chest=(-16, 0, 0), head=(38, 0, 0),
                 hips_rot=(-10, 0, 0), hand_l=(0.20, -0.34, -0.20), hand_r=(-0.20, -0.34, -0.20),
                 veil_b=(-62, 0, 0), veil_l=(-55, -14, 0), veil_r=(-55, 14, 0))

    # KO: stagger back, drop to the knees, then sprawl flat on the back.
    ko_knees = P(recoil, hips=(0, -0.12, -0.46), spine=(20, 0, 6), head=(26, 0, -10),
                 foot_l=(0.22, 0.14, 0.085), foot_r=(-0.24, -0.30, 0.085),
                 hand_l=(0.34, 0.10, -0.40), hand_r=(-0.36, 0.02, -0.40))
    ko_flat = P(hips=(0, -0.34, -0.79), hips_rot=(78, 0, 0), spine=(6, 0, 0), chest=(4, 0, 0), head=(-8, 0, 20),
                halo=(30, 0, 0), foot_l=(0.26, 0.36, 0.10), foot_r=(-0.20, 0.50, 0.10), toe_l=35, toe_r=35,
                knee_l=(0.3, 0.2, 1.0), knee_r=(-0.3, 0.2, 1.0),
                hand_l=(0.46, -0.14, -0.06), hand_r=(-0.48, -0.10, -0.04),
                veil_b=(40, 0, 0), veil_l=(20, -30, 0), veil_r=(20, 30, 0))

    # Slam: coil in the air with both fists overhead, then drive them into the floor.
    slam_coil = P(hips=(0, -0.02, 0.06), spine=(10, 0, 0), chest=(12, 0, 0), head=(-14, 0, 0),
                  foot_l=(0.18, 0.12, 0.40), foot_r=(-0.18, -0.20, 0.34), toe_l=-30, toe_r=-30,
                  hand_l=(-0.08, 0.02, 0.48), elbow_l=(1.0, 0.1, 0.0),
                  hand_r=(0.08, 0.02, 0.48), elbow_r=(-1.0, 0.1, 0.0),
                  veil_b=(22, 0, 0), veil_l=(8, -34, 0), veil_r=(8, 34, 0))
    slam_hit = P(stance, hips=(0, 0.14, -0.46), spine=(-30, 0, 0), chest=(-18, 0, 0), head=(36, 0, 0),
                 foot_l=(0.30, 0.34, 0.085), foot_r=(-0.30, -0.30, 0.085),
                 hand_l=(-0.07, 0.40, -0.40), hand_r=(0.07, 0.40, -0.40),
                 veil_b=(-58, 0, 0), veil_l=(-42, -40, 0), veil_r=(-42, 40, 0))

    roar_coil = P(stance, hips=(0, 0, -0.30), spine=(-24, 0, 0), chest=(-14, 0, 0), head=(-8, 0, 0),
                  hand_l=(-0.10, 0.26, -0.16), hand_r=(0.10, 0.26, -0.16), veil_b=(-6, 0, 0))
    roar_burst = P(cast, hips=(0, -0.02, -0.14), spine=(12, 0, 0), chest=(18, 0, 0), neck=(10, 0, 0),
                   head=(22, 0, 0), halo=(-20, 0, 25),
                   hand_l=(0.42, 0.04, -0.28), elbow_l=(0.6, -1.0, 0.0),
                   hand_r=(-0.42, 0.04, -0.28), elbow_r=(-0.6, -1.0, 0.0),
                   veil_b=(-50, 0, 0), veil_l=(-30, -58, 0), veil_r=(-30, 58, 0))

    deflect_l = [(0, box_guard), (2, parry_load), (4, parry_mid), (6, parry_wide), (8, parry_wide), (12, box_guard)]
    return {
        "idle": [(0, idle), (12, breathe), (24, idle)],
        "slash_up": [(0, stance), (4, up_wind), (6, up_hit), (10, up_follow), (14, stance)],
        "slash_down": [(0, stance), (4, down_wind), (6, down_hit), (10, down_hit), (14, stance)],
        "slash_side": [(0, stance), (4, side_wind), (6, side_mid), (8, side_end), (10, side_end), (14, stance)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "dual_cast_charge": [(0, idle), (4, cast_in), (8, cast), (12, cast_tight), (14, cast), (18, cast_tight)],
        "dual_cast_release": [(0, cast_tight), (4, cast_tight), (6, release), (10, release), (14, idle)],
        "parry_deflect_left": deflect_l,
        "parry_deflect_right": [(f, mirror(p)) for f, p in deflect_l],
        "parry_riposte": [(0, parry_wide), (2, riposte_load), (4, riposte_hit), (8, riposte_hit), (12, box_guard)],
        "jab_l": [(0, box_guard), (2, box_guard), (4, jab_hit), (6, jab_hit), (10, box_guard)],
        "cross_r": [(0, box_guard), (4, cross_load), (6, lunge), (8, lunge_over), (10, lunge_over), (14, box_guard)],
        "hook_heavy": [(0, box_guard), (4, hook_load), (6, hook_load), (8, hook_arc), (10, hook_hit),
                       (14, hook_hit), (18, box_guard)],
        "uppercut_launch": [(0, box_guard), (4, upper_load), (6, upper_load), (8, upper_hit), (12, upper_peak), (16, box_guard)],
        "hit_recoil": [(0, box_guard), (2, recoil), (4, recoil), (8, settle), (12, box_guard)],
        "run_stride": [(0, contact_l), (4, passing_l), (8, contact_r), (12, passing_r), (16, contact_l)],
        "dash_lunge": [(0, dash_load), (3, dash_out), (8, dash_out), (10, stance)],
        "ko_collapse": [(0, recoil), (5, recoil), (11, ko_knees), (18, ko_flat), (24, ko_flat)],
        # Frame counts below match Gate 3b's signature lengths at 24 fps (+-0.02 s).
        "feint_snap": [(0, stance), (3, side_wind), (5, side_mid), (6, guard), (9, stance)],
        "cleave_arc": [(0, stance), (5, down_wind), (7, side_wind), (9, side_mid), (11, side_end), (15, stance)],
        "air_slam": [(0, stance), (4, slam_coil), (6, slam_coil), (8, slam_hit), (11, slam_hit), (13, stance)],
        "awaken_roar": [(0, stance), (4, roar_coil), (8, roar_burst), (13, roar_burst), (16, stance)],
    }


def build_clips(arm):
    rest = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
    ad = arm.animation_data_create()
    for name, keys in clip_table().items():
        act = bpy.data.actions.new(name)
        slot = act.slots.new(id_type="OBJECT", name=arm.name)
        ad.action = act
        ad.action_slot = slot
        bag = anim_utils.action_ensure_channelbag_for_slot(act, slot)
        curves = {}

        def key(path, index, frame_no, value, group):
            if (path, index) not in curves:
                curves[(path, index)] = bag.fcurves.new(path, index=index, group_name=group)
            kp = curves[(path, index)].keyframe_points.insert(frame_no, value, options={"FAST"})
            kp.interpolation = "LINEAR"

        previous = {}
        for frame_no, pose in keys:
            local, hips_off = solve_pose(arm, pose)
            for bone, *_ in BONES:
                basis = rest[bone].inverted() @ local[bone] @ rest[bone]
                eul = basis.to_euler("XYZ", previous[bone]) if bone in previous else basis.to_euler("XYZ")
                previous[bone] = eul
                for i in range(3):
                    key(f'pose.bones["{bone}"].rotation_euler', i, frame_no, eul[i], bone)
            loc = rest["Hips"].inverted() @ hips_off
            for i in range(3):
                key('pose.bones["Hips"].location', i, frame_no, loc[i], "Hips")
        for fc in curves.values():
            fc.update()
            arm.path_resolve(fc.data_path)  # raises if a curve targets nothing
        act.use_fake_user = True
        track = ad.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, act)
        strip.action_slot = slot
        track.mute = True
        ad.action = None
    for pb in arm.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
    return list(clip_table().keys())


# ---------------------------------------------------------------------------
# Export + verification
# ---------------------------------------------------------------------------
REQUIRED_BONES = ["Root", "Spine", "Head", "Arm_L", "Arm_R", "Veil_Back"]
SLOT_PREFIXES = ["Slot_HeadMask_", "Slot_VeilCloak_", "Slot_UpperGarb_", "Slot_LowerSkirt_", "Slot_Weapon_"]


def verify_glb(path, clips):
    blob = open(path, "rb").read()
    assert blob[:4] == b"glTF", "not a binary glTF"
    n = struct.unpack_from("<I", blob, 12)[0]
    gltf = json.loads(blob[20:20 + n])
    binary = blob[28 + n:]
    acc = gltf["accessors"]
    nodes = gltf["nodes"]

    tris = 0
    keys = set()
    per_mesh = {}
    low_y = 1e9
    for mesh in gltf["meshes"]:
        count = 0
        assert len(mesh["primitives"]) == 1, "more than one surface on " + mesh["name"]
        for prim in mesh["primitives"]:
            assert "COLOR_0" in prim["attributes"], "no COLOR_0 on " + mesh["name"]
            assert "TEXCOORD_1" in prim["attributes"], "no palette index on " + mesh["name"]
            assert prim.get("mode", 4) == 4, "non-triangle primitive"
            count += acc[prim["indices"]]["count"] // 3
            low_y = min(low_y, acc[prim["attributes"]["POSITION"]]["min"][1])
        per_mesh[mesh["name"]] = count
        tris += count
        keys.update(mesh.get("extras", {}).get("targetNames", []))
    assert tris <= TRI_BUDGET, f"{tris} tris > {TRI_BUDGET}"
    assert abs(low_y) < 0.002, f"feet not on y=0 (lowest {low_y})"

    assert len(gltf["skins"]) >= 1
    joint_sets = {tuple(sorted(s["joints"])) for s in gltf["skins"]}
    assert len(joint_sets) == 1, "meshes do not share one skeleton"
    bones = [nodes[j]["name"] for j in gltf["skins"][0]["joints"]]
    assert len(bones) <= BONE_BUDGET, f"{len(bones)} bones > {BONE_BUDGET}"
    for b in REQUIRED_BONES:
        assert b in bones, "missing bone " + b

    slots = sorted(nd["name"] for nd in nodes if "mesh" in nd and nd["name"].startswith("Slot_"))
    for prefix in SLOT_PREFIXES:
        assert any(s.startswith(prefix) for s in slots), "missing slot " + prefix
    for key_name, _fn in MORPHS:
        assert key_name in keys, "missing shape key " + key_name

    anims = {a["name"]: a for a in gltf.get("animations", [])}
    assert len(clips) == 22, f"expected 22 authored clips, got {len(clips)}"
    assert len(bones) == 22, f"expected 22 bones, got {len(bones)}"
    assert len(slots) == 7, f"expected 7 Slot_ meshes, got {slots}"
    for clip in clips:
        assert clip in anims, f"missing clip {clip} (have {sorted(anims)})"
        assert anims[clip]["channels"] and anims[clip]["samplers"], "empty clip " + clip

    # The raw paint values must survive export: the SDF switch and glossy mask.
    def colors(mesh_name):
        mesh = next(m for m in gltf["meshes"] if m["name"] == mesh_name)
        out = []
        for prim in mesh["primitives"]:
            a = acc[prim["attributes"]["COLOR_0"]]
            view = gltf["bufferViews"][a["bufferView"]]
            fmt, size, scale = {5126: ("f", 4, 1.0), 5123: ("H", 2, 65535.0), 5121: ("B", 1, 255.0)}[a["componentType"]]
            start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
            stride = view.get("byteStride", 4 * size)
            for i in range(a["count"]):
                out.append([v / scale for v in struct.unpack_from("<4" + fmt, binary, start + i * stride)])
        return out

    for name in per_mesh:
        alpha_max = max(c[3] for c in colors(name))
        if name == "Slot_HeadMask_MASKLESS":
            assert alpha_max > 0.99, "maskless face lost its SDF switch"
        else:
            assert alpha_max < 0.01, name + " has stray SDF face alpha"
    mask = colors("Slot_HeadMask_HERO")
    assert any(abs(c[0] - 0.50) < 0.01 and abs(c[2] - 0.95) < 0.01 for c in mask), "Col was gamma-warped"

    print("--- demo_fighter.glb ---")
    for name, count in sorted(per_mesh.items()):
        print(f"  {name:28s} {count:5d} tris")
    print(f"DEMO_FIGHTER_OK tris={tris} bones={len(bones)} clips={len(clips)} slots={len(slots)} shape_keys={len(keys)}")


def main():
    scene = bpy.context.scene
    scene.render.fps = FPS
    arm = build_armature()
    parts = [slot_head_hero(), slot_head_maskless(), slot_cloak(), slot_upper(), slot_lower(),
             slot_gauntlet(), slot_odachi()]
    objects = {p.name: make_object(p, arm) for p in parts}
    clips = build_clips(arm)
    scene.frame_start = 0
    scene.frame_end = 24
    scene.frame_set(0)

    os.makedirs(os.path.dirname(GLB_PATH), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=GLB_PATH, export_format="GLB", export_yup=True, export_apply=False,
        export_morph=True, export_morph_normal=True, export_vertex_color="ACTIVE",
        export_skins=True, export_animations=True, export_animation_mode="ACTIONS",
    )
    # Alternate head hidden in the editable file only; both ship in the GLB.
    objects["Slot_HeadMask_MASKLESS"].hide_set(True)
    objects["Slot_HeadMask_MASKLESS"].hide_render = True
    bpy.context.preferences.filepaths.save_version = 0  # no .blend1 litter
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH, compress=True)
    verify_glb(GLB_PATH, clips)


main()
