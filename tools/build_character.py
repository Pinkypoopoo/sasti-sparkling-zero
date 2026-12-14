#!/usr/bin/env python3
"""Sasti Sparkling Zero — character mesh generator (no Blender required).

Writes models/hero.glb and models/boss_veil.glb straight from Python: vertices,
normals, UVs, the 4-channel NPR vertex colours the cel shader reads, skin
weights, a bone hierarchy and nine baked animations (5 existing full-body
upgrades + 4 new placeholders).

Art direction (locked from the user's reference board): Dark Seinen Ink. Black
ink silhouette, ash-grey cloth, bone-white edge, one crimson accent. Every shape
is chosen to read as a silhouette at 60 m on a phone.

V9 silhouettes:
  * Cosmic Halo Hero  - smooth obsidian void oval, white-gold 4-point starlight
    flare, free-floating matte-black halo, tall upturned collar over a 3-panel
    tattered cloak, ash inner stole, curved void odachi.
  * Gilded Veil boss  - forward-curved gilded mask, 9-spire crown, porcelain
    lily, translucent cathedral veil, slender gilded greaves, crescent halberd.

Engine contract this file must keep (see character_body_3d.gd):
  * joints named Root/Spine/Head/Arm_L/Arm_R/Veil_Back at minimum
      - Arm_R      -> _attach_hitbox_to_skeleton()
      - Veil_Back  -> _update_spring_bone_jiggle()
      - Spine/Head/Arm_R/Arm_L/Veil_Back -> _setup_physical_ragdoll()
  * mesh nodes named Slot_<Slot>_<STYLE> so apply_modular_clothing_slots() can
    hide everything except the active style (HERO / VEIL)
  * animations: idle, slash_up, slash_down, slash_side, guard_sway,
    run_stride, dash_lunge, hit_recoil, ko_collapse
  * material names matched by _apply_seinen_shader_to_glb()
"""

import json
import math
import os
import struct

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "models")

# One material per GLB: each vertex names its colour by index (TEXCOORD_1.x) into
# the palette the engine also reads.
INK_MATERIAL = "InkAtlas"
with open(os.path.join(os.path.dirname(OUT_DIR), "data", "ink_palette.json")) as _f:
    INK_INDEX = {m["name"].lower(): i for i, m in enumerate(json.load(_f)["materials"])}


def merged_node_name(part_name, fold_details=False):
    """Slot_<Slot>_<STYLE> stays; its Slot_<Slot>_<STYLE>_<Extra> parts collapse
    into one ..._Detail node; everything else is Body.

    The engine shows a slot node on an EXACT name match, so detail parts have
    never been drawn. Keeping them separate preserves that look.
    """
    if not part_name.startswith("Slot_"):
        return "Body"
    bits = part_name.split("_")
    base = "_".join(bits[:3])
    # The Void Wanderer folds its accent parts (gold star, halo, clasp, white
    # wraps) into the slot's own mesh: they ride the per-vertex palette index, so
    # they cost no extra draw call and, unlike a ..._Detail node, they are shown.
    return base if (len(bits) == 3 or fold_details) else base + "_Detail"

# ---------------------------------------------------------------------------
#  Palette. Keys are matched case-insensitively against the GLB material name.
#  (r, g, b, a) is the albedo written into the material; the cel shader reads
#  R as shadow bias, G as outline weight, B as spec mask, A as anime-face flag.
# ---------------------------------------------------------------------------
PAL = {
    "obsidiancloak":   ((0.055, 0.055, 0.072, 1.0), (0.35, 1.00, 0.15, 0.0)),
    "ashvestment":     ((0.760, 0.740, 0.700, 1.0), (0.62, 0.80, 0.00, 0.0)),
    "tarnishediron":   ((0.140, 0.145, 0.170, 1.0), (0.50, 1.00, 1.00, 0.0)),
    "voidface":        ((0.010, 0.010, 0.016, 1.0), (0.00, 0.00, 0.00, 0.0)),
    "crimsoneye":      ((1.000, 0.090, 0.130, 1.0), (1.00, 0.00, 0.00, 0.0)),
    "gildedfiligree":  ((0.850, 0.680, 0.240, 1.0), (0.50, 0.35, 1.00, 0.0)),
    "porcelainlily":   ((0.900, 0.880, 0.845, 1.0), (0.60, 0.80, 0.00, 0.0)),
    "cathedralveil":   ((0.820, 0.800, 0.740, 0.86), (0.70, 0.20, 0.00, 0.0)),
    "starlightcore":   ((1.000, 0.920, 0.650, 1.0), (1.00, 0.00, 0.00, 0.0)),
    # The Ink-Vein Oni: corpse-ash pale mask, dark obsidian mantle, bone-ash
    # skeletal/runic emblem, iron-bound greaves, and a notched obsidian cleavage
    # blade with a bone-ash cutting edge (B >= 0.85 so the metallic spec mask stays
    # live under the cel shader).
    "palemask":       ((0.780, 0.760, 0.740, 1.0), (0.50, 0.55, 0.10, 0.0)),
    "obsidianwrap":   ((0.055, 0.055, 0.072, 1.0), (0.35, 1.00, 0.15, 0.0)),
    # The Eclipse Sovereign (Stage 3): tarnished-gold sacred cross/sigil, cathedral
    # mantle, iron helm and a dual crescent eclipse greatsword.
    "eclipsehalo":     ((0.055, 0.055, 0.072, 1.0), (0.35, 1.00, 0.15, 0.0)),
    "tarnishedgold":   ((0.950, 0.760, 0.240, 1.0), (0.50, 0.45, 1.00, 0.0)),
    "apextarnishediron":    ((0.110, 0.110, 0.125, 1.0), (0.50, 1.00, 1.00, 0.0)),
    "apexobsidian":         ((0.055, 0.055, 0.072, 1.0), (0.35, 1.00, 0.15, 0.0)),
    "apexiron":             ((0.130, 0.135, 0.155, 1.0), (0.50, 1.00, 1.00, 0.0)),
    "apexgoldcross":        ((0.900, 0.720, 0.220, 1.0), (0.50, 0.40, 1.00, 0.0)),
    "apexcatalyst":         ((0.620, 0.600, 0.560, 1.0), (0.62, 0.90, 0.92, 0.0)),
    "apexashedge":         ((0.580, 0.560, 0.500, 1.0), (0.62, 0.85, 0.95, 0.0)),
    "apexgodfrey":          ((0.055, 0.055, 0.072, 1.0), (0.35, 1.00, 0.15, 0.0)),
    "apexironedge":         ((0.140, 0.145, 0.170, 1.0), (0.50, 1.00, 1.00, 0.0)),
    "apexcrimsonslit":      ((1.000, 0.090, 0.130, 1.0), (1.00, 0.00, 0.00, 0.0)),
    "apexmantlecloth":      ((0.055, 0.055, 0.072, 1.0), (0.35, 1.00, 0.15, 0.0)),
    "apexcapeknot":         ((0.900, 0.720, 0.220, 1.0), (0.50, 0.45, 1.00, 0.0)),
    "oniemblem":      ((0.580, 0.580, 0.540, 1.0), (0.50, 0.60, 0.00, 0.0)),
    "onifiediron":    ((0.110, 0.110, 0.125, 1.0), (0.50, 1.00, 1.00, 0.0)),
    "oniskirtiron":   ((0.140, 0.145, 0.170, 1.0), (0.50, 1.00, 1.00, 0.0)),
    "ashbladeedge":   ((0.620, 0.600, 0.560, 1.0), (0.62, 0.85, 0.95, 0.0)),
    # Void Wanderer: glossy obsidian orb helmet (sharp B spec glint, light outline)
    # and the thin emissive gold halo ring.
    "wandererglass":  ((0.050, 0.055, 0.130, 1.0), (0.66, 0.55, 1.00, 0.0)),
    "halogold":       ((1.000, 0.800, 0.300, 1.0), (1.00, 0.00, 0.00, 0.0)),
}

# ---------------------------------------------------------------------------
#  Skeleton. Bind pose is a T-pose in metres, feet on y = 0, facing -Z (Godot).
# ---------------------------------------------------------------------------
JOINTS = [
    # name,        parent,        world position
    ("Root",       None,          (0.00, 0.00, 0.00)),
    ("Hips",       "Root",        (0.00, 0.98, 0.00)),
    ("Spine",      "Hips",        (0.00, 1.14, 0.00)),
    ("Chest",      "Spine",       (0.00, 1.40, 0.00)),
    ("Neck",       "Chest",       (0.00, 1.56, 0.00)),
    ("Head",       "Neck",        (0.00, 1.66, 0.00)),
    ("Arm_L",      "Chest",       (0.20, 1.48, 0.00)),
    ("Elbow_L",    "Arm_L",       (0.52, 1.48, 0.00)),
    ("Hand_L",     "Elbow_L",     (0.84, 1.48, 0.00)),
    ("Arm_R",      "Chest",       (-0.20, 1.48, 0.00)),
    ("Elbow_R",    "Arm_R",       (-0.52, 1.48, 0.00)),
    ("Hand_R",     "Elbow_R",     (-0.84, 1.48, 0.00)),
    ("Hip_L",      "Hips",        (0.11, 0.94, 0.00)),
    ("Knee_L",     "Hip_L",       (0.13, 0.52, 0.00)),
    ("Foot_L",     "Knee_L",      (0.13, 0.07, 0.00)),
    ("Hip_R",      "Hips",        (-0.11, 0.94, 0.00)),
    ("Knee_R",     "Hip_R",       (-0.13, 0.52, 0.00)),
    ("Foot_R",     "Knee_R",      (-0.13, 0.07, 0.00)),
    ("Veil_Back",  "Chest",       (0.00, 1.42, 0.10)),
    ("Veil_L",     "Chest",       (0.17, 1.42, 0.07)),
    ("Veil_R",     "Chest",       (-0.17, 1.42, 0.07)),
]
JIDX = {name: i for i, (name, _p, _w) in enumerate(JOINTS)}

# Hero-only 22nd bone. It is APPENDED after the 21 shared bones so every
# existing bone index - and every animation track that resolves through JIDX -
# stays identical. The three boss GLBs never append it: they stay at 21 bones.
HERO_HALO_BONE = "Halo"
HERO_HALO_BONE_PARENT = "Head"
HERO_HALO_PART = "Slot_HeadMask_HERO_Halo"
JIDX[HERO_HALO_BONE] = len(JOINTS)


def vsub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vadd(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vmul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def vlen(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def vnorm(a):
    n = vlen(a) or 1.0
    return (a[0] / n, a[1] / n, a[2] / n)


def vcross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def basis_from(axis):
    """Two unit vectors perpendicular to `axis`.

    For a vertical axis u is +X and v is +Z, so `squash` flattens a torso
    front-to-back instead of shrinking shoulder width.
    """
    a = vnorm(axis)
    if abs(a[1]) > 0.9:
        u = (1.0, 0.0, 0.0)
        return u, vnorm(vcross(a, u))
    up = (0.0, 1.0, 0.0)
    u = vnorm(vcross(up, a))
    v = vnorm(vcross(a, u))
    return u, v


# ---------------------------------------------------------------------------
#  A tiny mesh accumulator. One Part == one primitive == one material.
# ---------------------------------------------------------------------------
class Part:
    def __init__(self, name, mat, vcol=None):
        self.name = name
        self.mat = mat
        # Optional exact NPR rule (r, g, b, a). It bypasses the normal-driven
        # modulation so authored accents (halo, starlight flare, ash blade edge)
        # keep the precise channels the art direction calls for.
        self.vcol = vcol
        self.pos = []
        self.nor = []
        self.uv = []
        self.weights = []   # list of ((joint, weight), ...) per vertex
        self.idx = []

    def vert(self, p, w, uv=(0.0, 0.0)):
        self.pos.append(p)
        self.nor.append([0.0, 0.0, 0.0])
        self.uv.append(uv)
        self.weights.append(w)
        return len(self.pos) - 1

    def tri(self, a, b, c):
        self.idx += [a, b, c]

    def quad(self, a, b, c, d):
        self.idx += [a, b, c, a, c, d]

    def finish_normals(self):
        acc = [[0.0, 0.0, 0.0] for _ in self.pos]
        for i in range(0, len(self.idx), 3):
            a, b, c = self.idx[i], self.idx[i + 1], self.idx[i + 2]
            n = vcross(vsub(self.pos[b], self.pos[a]), vsub(self.pos[c], self.pos[a]))
            for v in (a, b, c):
                acc[v][0] += n[0]
                acc[v][1] += n[1]
                acc[v][2] += n[2]
        for i, n in enumerate(acc):
            self.nor[i] = vnorm(n) if vlen(n) > 1e-9 else (0.0, 1.0, 0.0)


# ---------------------------------------------------------------------------
#  NPR vertex colors. Dark Seinen ink: shadow R at joint creases, metallic G/B
#  on armor, matte cloth, and A = 0.0 everywhere (masked/veiled characters stay
#  off the SDF face path).
#
#  GREASE_PENS: each crease row is (joint_angle_fn, delta) where delta is a
#  negative R nudge applied through the rule (delta clamped so R stays >= 0.05).
# ---------------------------------------------------------------------------
CREASE_R_DELTA_MIN = -0.20
CREASE_R_FLOOR = 0.05


def npr_vertex_colors(part, rule, grease_pens=None, exact=False):
    """Compute per-vertex 4-channel NPR vertex colors from geometry.

    R = cel shadow bias. Top-facing surfaces keep their authored rim-lit value;
    cavity/crease surfaces are darkened by the grease pens so articulated limbs
    read like hand-inked comic linework under flat 2-band cel shading.
    G = outline weight: stronger at silhouette extremities.
    B = spec mask: metallic edge boost, cloth stays matte.
    A = 0.0 (masked/veiled characters stay off the SDF face path).
    """
    base_r, base_g, base_b, _base_a = rule
    if exact:
        return [(base_r, base_g, base_b, 0.0) for _p in part.pos]
    colors = []
    if grease_pens is None:
        grease_pens = []
    for i in range(len(part.pos)):
        n = part.nor[i]
        p = part.pos[i]
        # R: top-facing (positive normal.y) is rim-lit, bottom-facing is cavity.
        if base_r <= 0.01 or base_r >= 0.99:
            r = base_r
        else:
            r = max(0.05, min(1.0, base_r + 0.45 * n[1]))
        # grease pens darken creases (hips, knees, ankles, elbows, belt, collar).
        for angle_fn, delta in grease_pens:
            d = angle_fn(p, n, base_r)
            if d > 1e-3:
                r = max(CREASE_R_FLOOR, r + delta)
        # G: silhouette extremities (far from Y axis) get stronger outline.
        dist = math.hypot(p[0], p[2])
        g = max(0.0, min(1.0, base_g * (0.70 + 0.30 * min(1.0, dist / 0.5))))
        # B: metallic parts get a slight edge spec boost; cloth stays flat.
        if base_b > 0.5:
            b = min(1.0, base_b + 0.10 * max(0.0, n[1]))
        else:
            b = base_b
        a = 0.0
        colors.append((r, g, b, a))
    return colors


def w1(joint):
    return ((JIDX[joint], 1.0),)


def w2(ja, jb, t):
    t = max(0.0, min(1.0, t))
    return ((JIDX[ja], 1.0 - t), (JIDX[jb], t))


def tube(part, p0, p1, r0, r1, wa, wb, seg=10, cap0=True, cap1=True, squash=1.0):
    """Tapered cylinder from p0 to p1. Squash flattens the cross-section."""
    axis = vsub(p1, p0)
    u, v = basis_from(axis)
    ring0, ring1 = [], []
    for i in range(seg):
        ang = 2.0 * math.pi * i / seg
        d = vadd(vmul(u, math.cos(ang)), vmul(v, math.sin(ang) * squash))
        ring0.append(part.vert(vadd(p0, vmul(d, r0)), wa))
        ring1.append(part.vert(vadd(p1, vmul(d, r1)), wb))
    for i in range(seg):
        n = (i + 1) % seg
        part.quad(ring0[i], ring0[n], ring1[n], ring1[i])
    if cap0:
        c = part.vert(p0, wa)
        for i in range(seg):
            part.tri(c, ring0[(i + 1) % seg], ring0[i])
    if cap1:
        c = part.vert(p1, wb)
        for i in range(seg):
            part.tri(c, ring1[i], ring1[(i + 1) % seg])
    return ring0, ring1


def box(part, center, size, w, rot_y=0.0):
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    ca, sa = math.cos(rot_y), math.sin(rot_y)
    pts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                x, y, z = sx * hx, sy * hy, sz * hz
                pts.append((center[0] + x * ca - z * sa, center[1] + y, center[2] + x * sa + z * ca))
    # index order: (sx,sy,sz) -> 0..7
    def p(sx, sy, sz):
        return pts[(sx + 1) // 2 * 4 + (sy + 1) // 2 * 2 + (sz + 1) // 2]
    v = {k: part.vert(pt, w) for k, pt in zip(
        [(sx, sy, sz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)], pts)}
    part.quad(v[(-1, -1, 1)], v[(1, -1, 1)], v[(1, 1, 1)], v[(-1, 1, 1)])    # +Z
    part.quad(v[(1, -1, -1)], v[(-1, -1, -1)], v[(-1, 1, -1)], v[(1, 1, -1)])  # -Z
    part.quad(v[(1, -1, 1)], v[(1, -1, -1)], v[(1, 1, -1)], v[(1, 1, 1)])    # +X
    part.quad(v[(-1, -1, -1)], v[(-1, -1, 1)], v[(-1, 1, 1)], v[(-1, 1, -1)])  # -X
    part.quad(v[(-1, 1, 1)], v[(1, 1, 1)], v[(1, 1, -1)], v[(-1, 1, -1)])    # +Y
    part.quad(v[(-1, -1, -1)], v[(1, -1, -1)], v[(1, -1, 1)], v[(-1, -1, 1)])  # -Y
    return v


def quad_face(part, p0, p1, p2, p3, w, uv_scale=1.0):
    """A single double-sided-looking quad (drawn twice, flipped) with real UVs."""
    a = part.vert(p0, w, (0.0, 0.0))
    b = part.vert(p1, w, (uv_scale, 0.0))
    c = part.vert(p2, w, (uv_scale, uv_scale))
    d = part.vert(p3, w, (0.0, uv_scale))
    part.quad(a, b, c, d)
    a2 = part.vert(p0, w, (0.0, 0.0))
    b2 = part.vert(p1, w, (uv_scale, 0.0))
    c2 = part.vert(p2, w, (uv_scale, uv_scale))
    d2 = part.vert(p3, w, (0.0, uv_scale))
    part.quad(d2, c2, b2, a2)


def ribbon(part, pts, half_widths, thickness, wa, wb, taper_tip=True):
    """A hanging cloth panel: a thin slab following a polyline of (x, y, z)."""
    top, bot = [], []
    for i, p in enumerate(pts):
        t = i / max(1, len(pts) - 1)
        # Width runs tangentially around the body; thickness runs outward along
        # the panel's own radius, so neighbouring panels never intersect.
        out = (p[0], 0.0, p[2])
        if vlen(out) < 1e-6:
            out = (0.0, 0.0, 1.0)
        out = vnorm(out)
        u = vcross((0.0, 1.0, 0.0), out)
        if vlen(u) < 1e-6:
            u = (1.0, 0.0, 0.0)
        u = vnorm(u)
        hw = half_widths[i]
        w = w2(wa, wb, t)
        d = vmul(out, thickness)
        top.append((part.vert(vadd(p, vmul(u, -hw)), w), part.vert(vadd(p, vmul(u, hw)), w)))
        bot.append((part.vert(vadd(vadd(p, vmul(u, -hw)), d), w),
                    part.vert(vadd(vadd(p, vmul(u, hw)), d), w)))
    for i in range(len(pts) - 1):
        part.quad(top[i][0], top[i][1], top[i + 1][1], top[i + 1][0])
        part.quad(bot[i + 1][0], bot[i + 1][1], bot[i][1], bot[i][0])
        part.quad(top[i][0], top[i + 1][0], bot[i + 1][0], bot[i][0])
        part.quad(bot[i][1], bot[i + 1][1], top[i + 1][1], top[i][1])
    if taper_tip:
        part.quad(top[-1][0], top[-1][1], bot[-1][1], bot[-1][0])


# ---------------------------------------------------------------------------
#  V9 silhouette kit: the shapes the two character reads are built from.
# ---------------------------------------------------------------------------
def ellipsoid(part, center, radii, w, lon=14, lat=6):
    """Smooth oval shell (the Cosmic Halo Hero head): pole fans + rings."""
    cx, cy, cz = center
    rx, ry, rz = radii
    top = part.vert((cx, cy + ry, cz), w)
    bot = part.vert((cx, cy - ry, cz), w)
    rings = []
    for j in range(1, lat):
        phi = math.pi * j / lat
        sr = math.sin(phi)
        yy = cy + ry * math.cos(phi)
        ring = []
        for i in range(lon):
            a = 2.0 * math.pi * i / lon
            ring.append(part.vert((cx + rx * sr * math.cos(a), yy, cz + rz * sr * math.sin(a)), w))
        rings.append(ring)
    for i in range(lon):
        n = (i + 1) % lon
        part.tri(top, rings[0][i], rings[0][n])
        part.tri(bot, rings[-1][n], rings[-1][i])
    for j in range(len(rings) - 1):
        for i in range(lon):
            n = (i + 1) % lon
            part.quad(rings[j][i], rings[j + 1][i], rings[j + 1][n], rings[j][n])


def star4(part, center, arm_x, arm_y, waist, w):
    """Four-point starlight '+' flare: two tapered diamonds crossing."""
    cx, cy, cz = center
    a = part.vert((cx, cy + arm_y, cz), w)
    b = part.vert((cx + waist, cy, cz), w)
    c = part.vert((cx, cy - arm_y, cz), w)
    d = part.vert((cx - waist, cy, cz), w)
    part.quad(a, b, c, d)
    e = part.vert((cx + arm_x, cy, cz), w)
    f = part.vert((cx, cy + waist, cz), w)
    g = part.vert((cx - arm_x, cy, cz), w)
    h = part.vert((cx, cy - waist, cz), w)
    part.quad(e, h, g, f)


def elliptical_ring(part, cy, rx_out, rz_out, rx_in, rz_in, half_thick, w, seg=20):
    """Flat hovering halo: a thin elliptical annulus lying in the XZ plane."""
    outer, inner = [], []
    y0, y1 = cy - half_thick, cy + half_thick
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        ca, sa = math.cos(a), math.sin(a)
        outer.append((part.vert((rx_out * ca, y0, rz_out * sa), w),
                      part.vert((rx_out * ca, y1, rz_out * sa), w)))
        inner.append((part.vert((rx_in * ca, y0, rz_in * sa), w),
                      part.vert((rx_in * ca, y1, rz_in * sa), w)))
    for i in range(seg):
        n = (i + 1) % seg
        o0, o1 = outer[i], outer[n]
        i0, i1 = inner[i], inner[n]
        part.quad(o0[0], o0[1], o1[1], o1[0])
        part.quad(o0[1], i0[1], i1[1], o1[1])
        part.quad(i0[1], i0[0], i1[0], i1[1])
        part.quad(o0[0], o1[0], i1[0], i0[0])


def collar_shell(part, cy0, cy1, r0, r1, w, seg=16, thick=0.016, start=-142.0, end=142.0):
    """Tall structured collar, open at the throat, flaring upward."""
    ob, ib, ot, it = [], [], [], []
    for i in range(seg + 1):
        a = math.radians(start + (end - start) * i / seg)
        sa, ca = math.sin(a), math.cos(a)
        ob.append(part.vert((sa * (r0 + thick), cy0, ca * (r0 + thick)), w))
        ib.append(part.vert((sa * (r0 - thick), cy0, ca * (r0 - thick)), w))
        ot.append(part.vert((sa * (r1 + thick), cy1, ca * (r1 + thick)), w))
        it.append(part.vert((sa * (r1 - thick), cy1, ca * (r1 - thick)), w))
    for i in range(seg):
        j = i + 1
        part.quad(ob[i], ob[j], ot[j], ot[i])
        part.quad(it[i], it[j], ib[j], ib[i])
        part.quad(ot[i], ot[j], it[j], it[i])
    part.quad(ob[0], ot[0], it[0], ib[0])
    part.quad(ib[-1], it[-1], ot[-1], ob[-1])


def spike(part, base_center, base_size, tip, w):
    """Four-sided pyramid for the sharp shoulder trim / pointed toes."""
    cx, cy, cz = base_center
    hx, hz = base_size[0] * 0.5, base_size[1] * 0.5
    b = [part.vert((cx - hx, cy, cz - hz), w), part.vert((cx + hx, cy, cz - hz), w),
         part.vert((cx + hx, cy, cz + hz), w), part.vert((cx - hx, cy, cz + hz), w)]
    t = part.vert(tip, w)
    for i in range(4):
        part.tri(b[i], b[(i + 1) % 4], t)
    part.quad(b[3], b[2], b[1], b[0])


def axis_disc(part, center, ry, rz, half_thick, w, seg=12):
    """Flat elliptical disc facing along X (an odachi tsuba)."""
    cx, cy, cz = center
    rim = []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        ca, sa = math.cos(a), math.sin(a)
        rim.append((part.vert((cx - half_thick, cy + ry * ca, cz + rz * sa), w),
                    part.vert((cx + half_thick, cy + ry * ca, cz + rz * sa), w)))
    front = part.vert((cx - half_thick, cy, cz), w)
    back = part.vert((cx + half_thick, cy, cz), w)
    for i in range(seg):
        n = (i + 1) % seg
        part.tri(front, rim[i][0], rim[n][0])
        part.tri(back, rim[n][1], rim[i][1])
        part.quad(rim[i][0], rim[n][0], rim[n][1], rim[i][1])


def blade_strip(part, pts, half_heights, half_thick, w):
    """Curved diamond-section blade: spine = +Y, cutting edge = -Y."""
    rings = []
    for p, hh in zip(pts, half_heights):
        rings.append((part.vert((p[0], p[1] + hh, p[2]), w),
                      part.vert((p[0], p[1], p[2] + half_thick), w),
                      part.vert((p[0], p[1] - hh, p[2]), w),
                      part.vert((p[0], p[1], p[2] - half_thick), w)))
    for i in range(len(rings) - 1):
        a0, a1 = rings[i], rings[i + 1]
        for k in range(4):
            n = (k + 1) % 4
            part.quad(a0[k], a1[k], a1[n], a0[n])
    c0 = part.vert(pts[0], w)
    c1 = part.vert(pts[-1], w)
    for k in range(4):
        n = (k + 1) % 4
        part.tri(c0, rings[0][n], rings[0][k])
        part.tri(c1, rings[-1][k], rings[-1][n])


def crescent(part, center, r_out, r_in, a0, a1, half_thick, w, seg=20):
    """Executioner crescent: an extruded moon blade in the XY plane."""
    rings = []
    for i in range(seg + 1):
        a = math.radians(a0 + (a1 - a0) * i / seg)
        ca, sa = math.cos(a), math.sin(a)
        ox, oy = center[0] + r_out * ca, center[1] + r_out * sa
        ix, iy = center[0] + r_in * ca, center[1] + r_in * sa
        rings.append((part.vert((ox, oy, center[2] - half_thick), w),
                      part.vert((ox, oy, center[2] + half_thick), w),
                      part.vert((ix, iy, center[2] + half_thick), w),
                      part.vert((ix, iy, center[2] - half_thick), w)))
    for i in range(seg):
        a0r, a1r = rings[i], rings[i + 1]
        for k in range(4):
            n = (k + 1) % 4
            part.quad(a0r[k], a1r[k], a1r[n], a0r[n])
    part.quad(rings[0][0], rings[0][1], rings[0][2], rings[0][3])
    part.quad(rings[-1][3], rings[-1][2], rings[-1][1], rings[-1][0])


def curved_mask(part, y0, y1, half_w, w, rows=3, cols=4, z_front=-0.100, bulge=0.052, drop=0.026):
    """Forward-curved ornate mask: narrow chin widening into a brow."""
    grid = []
    for j in range(rows + 1):
        t = j / rows
        yy = y0 + (y1 - y0) * t
        hw = half_w * (0.52 + 0.62 * t)
        row = []
        for i in range(cols + 1):
            u = i / cols * 2.0 - 1.0
            zz = z_front - bulge * (1.0 - u * u) - drop * math.sin(math.pi * t)
            row.append(part.vert((hw * u, yy, zz), w))
        grid.append(row)
    for j in range(rows):
        for i in range(cols):
            part.quad(grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i])


def lily(part, center, radius, w, petals=6):
    """Porcelain lily accent: six tapered petals around a raised core."""
    cx, cy, cz = center
    for i in range(petals):
        a = 2.0 * math.pi * i / petals
        tip = part.vert((cx + radius * math.cos(a), cy + radius * math.sin(a), cz), w)
        pl = part.vert((cx + radius * 0.34 * math.cos(a - 0.55),
                        cy + radius * 0.34 * math.sin(a - 0.55), cz - 0.004), w)
        pr = part.vert((cx + radius * 0.34 * math.cos(a + 0.55),
                        cy + radius * 0.34 * math.sin(a + 0.55), cz - 0.004), w)
        core = part.vert((cx, cy, cz + 0.006), w)
        part.tri(core, pl, tip)
        part.tri(core, tip, pr)


def crease_at_angle(body_y, body_z, knee_side, foot_y, foot_z, head_y, normal):
    """Body-to-foot knee crease: strongest where the thigh mass sits above the
    knee and the shin drops away. Guards read as saturated bent plates."""
    dx = 0.13 if knee_side > 0 else -0.13
    knee_y = 0.52
    foot_y = 0.07
    # depth along the thigh axis
    thigh_axis_y = (knee_y - body_y)
    thigh_axis_z = 0.0
    thigh_axis_len = abs(thigh_axis_y) or 1.0
    proj_on_thigh = (head_y - knee_y) * thigh_axis_y / thigh_axis_len
    thigh_depth = max(0.0, -proj_on_thigh)
    # shin hangs below the knee
    shin_below = max(0.0, knee_y - foot_y)
    # silhouette proximity to the knee
    sil_depth = max(0.0, -normal[1]) * 0.6
    return thigh_depth * shin_below * sil_depth


# ---------------------------------------------------------------------------
#  Body. Shared by both characters; the slots carry the identity.
# ---------------------------------------------------------------------------
def build_fist(parts, side, sx, hand, elb):
    """A closed fist that reads close up: cuff, wrapped palm, knuckle ridge, curled
    finger block and thumb. Bind pose is palm down, knuckles leading along X, so
    the thumb sits on the front (-Z) face and ends up inboard when punching."""
    w = w1(hand)
    glove = parts("TarnishedIron", "fist_" + side)
    wrap = parts("AshVestment", "fistwrap_" + side)
    cuff = parts("GildedFiligree", "cuff_" + side)
    tube(cuff, (sx * 0.785, 1.48, 0), (sx * 0.822, 1.48, 0), 0.058, 0.054, w1(elb), w, seg=8)
    tube(wrap, (sx * 0.820, 1.48, 0), (sx * 0.842, 1.48, 0), 0.047, 0.050, w, w, seg=8, cap0=False, cap1=False)
    # Palm, then the finger block curled under its front edge.
    box(glove, (sx * 0.872, 1.487, 0.004), (0.066, 0.094, 0.112), w)
    box(glove, (sx * 0.918, 1.463, 0.008), (0.038, 0.062, 0.106), w)
    # Two bandage bands across the palm.
    box(wrap, (sx * 0.858, 1.488, 0.004), (0.017, 0.101, 0.119), w)
    box(wrap, (sx * 0.886, 1.488, 0.004), (0.014, 0.101, 0.119), w)
    # Knuckle ridge: four rounded caps with gaps the outline can draw between.
    for k in range(4):
        z = -0.036 + 0.028 * k
        drop = 0.004 * abs(k - 1)
        box(glove, (sx * 0.915, 1.512 - drop, z + 0.008), (0.040, 0.030, 0.022), w)
    # Thumb: base on the front face, tip folded over the fingers.
    tube(glove, (sx * 0.853, 1.466, -0.052), (sx * 0.900, 1.452, -0.066), 0.024, 0.019, w, w, seg=6)
    tube(glove, (sx * 0.900, 1.452, -0.066), (sx * 0.930, 1.452, -0.038), 0.019, 0.015, w, w, seg=6)


def build_body(parts, style):
    cloak = "ObsidianCloak"
    ash = "AshVestment"
    iron = "TarnishedIron"
    dark = "VoidFace"

    # Torso: hips -> chest loft.
    tube(parts(cloak, "torso_lo"), (0, 0.92, 0), (0, 1.16, 0), 0.155, 0.170,
         w1("Hips"), w2("Hips", "Spine", 0.5), seg=12, squash=0.62)
    tube(parts(cloak, "torso_hi"), (0, 1.16, 0), (0, 1.46, 0), 0.170, 0.195,
         w2("Hips", "Spine", 0.5), w1("Chest"), seg=12, squash=0.62, cap0=False)
    tube(parts(cloak, "torso_neck"), (0, 1.46, 0), (0, 1.58, 0), 0.115, 0.075,
         w1("Chest"), w1("Neck"), seg=10, squash=0.85, cap0=False)

    # Shoulder yoke: flares out over the deltoids, which is what stops the
    # silhouette reading as a bell with no shoulders.
    # The Void Wanderer's shoulders are plain dark cloak; the boss/oni/apex keep the ash yoke.
    tube(parts(cloak if style == "HERO" else ash, "yoke"), (0, 1.55, 0.0), (0, 1.395, 0.0), 0.135, 0.245,
         w1("Chest"), w1("Chest"), seg=12, squash=0.72, cap0=False, cap1=False)

    # Arms (bind = T-pose).
    for side, sx, arm, elb, hand in (
            ("L", 1.0, "Arm_L", "Elbow_L", "Hand_L"),
            ("R", -1.0, "Arm_R", "Elbow_R", "Hand_R")):
        tube(parts(iron, "upperarm_" + side), (sx * 0.20, 1.48, 0), (sx * 0.52, 1.48, 0),
             0.078, 0.062, w1(arm), w1(elb), seg=8)
        tube(parts(iron, "forearm_" + side), (sx * 0.52, 1.48, 0), (sx * 0.80, 1.48, 0),
             0.062, 0.046, w1(elb), w1(hand), seg=8)
        if style == "HERO":
            build_fist(parts, side, sx, hand, elb)
        else:
            box(parts(dark, "hand_" + side), (sx * 0.865, 1.48, 0), (0.085, 0.10, 0.075), w1(hand))

    # Legs: articulated — thigh plates (Hip_L/R), knee guards + shin greaves
    # (Knee_L/R), and planted armored boots (Foot_L/R, soles at y = 0.0 in rest pose).
    for side, sx, hip, knee, foot in (
            ("L", 1.0, "Hip_L", "Knee_L", "Foot_L"),
            ("R", -1.0, "Hip_R", "Knee_R", "Foot_R")):
        # Thigh plate: ties to the hip, visible in silhouette as a separated mass.
        tube(parts(cloak, "thigh_" + side), (sx * 0.11, 0.96, 0), (sx * 0.13, 0.52, 0),
             0.105, 0.080, w1(hip), w1(knee), seg=10)
        # Knee guard: angled plate over the knee, stronger on the front face.
        tube(parts(iron, "knee_" + side), (sx * 0.13, 0.52, 0), (sx * 0.13, 0.40, 0),
             0.090, 0.072, w1(knee), w1(knee), seg=9, squash=0.95, cap0=False, cap1=False)
        # Shin greave: slender plate wrapping the shin, terminates above the boot.
        tube(parts(iron, "shin_" + side), (sx * 0.13, 0.40, 0), (sx * 0.13, 0.10, 0),
             0.072, 0.058, w1(knee), w1(foot), seg=9, cap0=False, cap1=False)
        # Boot: torso at the knee height, sole at y = 0.0.
        box(parts(iron, "boot_" + side), (sx * 0.13, 0.055, -0.035), (0.15, 0.11, 0.30), w1(foot))

    # The Void Wanderer's head is the glossy orb in Slot_HeadMask_HERO; the shared
    # skull, jaw and eye slit would poke out of it as a black cylinder.
    if style == "HERO":
        return

    # Head core: a faceless void, jaw slightly narrower than the cranium.
    tube(parts(dark, "skull"), (0, 1.60, 0.01), (0, 1.86, 0.005), 0.098, 0.092,
         w1("Head"), w1("Head"), seg=12, squash=0.90)
    box(parts(dark, "jaw"), (0.0, 1.635, -0.045), (0.115, 0.11, 0.10), w1("Head"))

    # The single crimson eye slit — the only saturated thing on the character.
    quad_face(parts("CrimsonEye", "eye_L"), (-0.045, 1.70, -0.093), (-0.012, 1.70, -0.093),
              (-0.012, 1.722, -0.093), (-0.045, 1.722, -0.093), w1("Head"), 1.0)
    quad_face(parts("CrimsonEye", "eye_R"), (0.012, 1.70, -0.093), (0.045, 1.70, -0.093),
              (0.045, 1.722, -0.093), (0.012, 1.722, -0.093), w1("Head"), 1.0)


# ---------------------------------------------------------------------------
#  Slots. Each returns a list of (material, Part).
# ---------------------------------------------------------------------------
def slot_head(style):
    if style == "HERO":
        # Cosmic Halo Hero: one smooth featureless obsidian void oval with zero
        # outline (VoidFace R/G/B/A = 0), a white-gold four-point starlight
        # flare across the face and a flat matte-black halo hovering free above
        # the crown.
        p = Part("Slot_HeadMask_HERO", "WandererGlass")
        ellipsoid(p, (0.0, 1.725, 0.004), (0.108, 0.146, 0.112), w1("Head"), lon=18, lat=8)
        star = Part("Slot_HeadMask_HERO_Star", "StarlightCore")
        star4(star, (0.0, 1.716, -0.120), 0.086, 0.124, 0.019, w1("Head"))
        star4(star, (0.0, 1.716, -0.126), 0.040, 0.058, 0.030, w1("Head"))
        halo = Part("Slot_HeadMask_HERO_Halo", "HaloGold", vcol=(1.0, 0.0, 0.0, 0.0))
        # 100% weighted to the dedicated Halo bone (not Head) so the accessory
        # overlay can spin and droop the ring around its own centre. Thin
        # emissive gold, as on the sheet.
        elliptical_ring(halo, 2.035, 0.275, 0.178, 0.250, 0.154, 0.007, w1(HERO_HALO_BONE), seg=24)
        return [(p.mat, p), (star.mat, star), (halo.mat, halo)]
    if style == "APEX":
        # The Eclipse Sovereign: faceless tall angular Gothic iron helm/visor
        # (TarnishedIron, B>=0.75 razor specular) with a single blazing horizontal
        # crimson-gold visor slit (CrimsonEye), topped by a sharp spiked iron crown
        # AND a large vertical floating geometric/spiked Eclipse Halo hovering behind
        # the head & shoulders (ObsidianCloak + tarnished-gold inner ring, R=0.85,
        # G=0.0 on glow core).
        p = Part("Slot_HeadMask_APEX", "ApexTarnishedIron")
        # Faceless tall angular Gothic iron mask/visor block.
        tube(p, (0.0, 1.690, -0.060), (0.0, 1.900, -0.060), 0.118, 0.112,
             w1("Head"), w1("Head"), seg=12, squash=0.90, cap1=True)
        box(p, (0.0, 1.628, -0.040), (0.130, 0.110, 0.120), w1("Head"))
        # A sharp spiked iron crown of downward-facing iron spikes.
        crown = Part("Slot_HeadMask_APEX_Crown", "ApexTarnishedIron")
        for i in range(7):
            a = math.radians(-90.0 + i * (180.0 / 6.0))
            base = (0.100 * math.cos(a), 1.905, 0.100 * math.sin(a) - 0.040)
            tip = (0.130 * math.cos(a), 1.980, 0.130 * math.sin(a) - 0.040)
            tube(crown, base, tip, 0.014, 0.002, w1("Head"), w1("Head"), seg=4, cap0=False)
        # Blazing horizontal crimson-gold visor slit.
        slit = Part("Slot_HeadMask_APEX_Visor", "ApexCrimsonSlit")
        quad_face(slit, (-0.086, 1.810, -0.116), (0.086, 1.810, -0.116),
                  (0.086, 1.828, -0.116), (-0.086, 1.828, -0.116), w1("Head"), 1.0)
        # Large vertical floating Eclipse Halo behind head & shoulders.
        halo = Part("Slot_HeadMask_APEX_Halo", "EclipseHalo", vcol=(0.85, 0.0, 0.10, 0.0))
        elliptical_ring(halo, 1.980, 0.400, 0.260, 0.320, 0.120, 0.012, w1("Head"), seg=22)
        # Tarnished-gold inner ring on the halo.
        inner = Part("Slot_HeadMask_APEX_HaloInner", "TarnishedGold", vcol=(0.85, 0.15, 0.0, 0.0))
        elliptical_ring(inner, 1.985, 0.365, 0.230, 0.292, 0.050, 0.006, w1("Head"), seg=24)
        return [(p.mat, p), (crown.mat, crown), (slit.mat, slit), (halo.mat, halo), (inner.mat, inner)]
    if style == "ONI":
        # The Ink-Vein Oni: elongated pale corpse-ash face (PaleMask), dark weeping
        # vertical ink-vein ridges beneath sunken void-black eye pits, a dark obsidian
        # faceted forehead jewel, a wide jagged crimson grin accent (CrimsonEye), a
        # shaggy pitch-black mane framing the temples, and two massive sweeping
        # fractured obsidian horns curling backward and upward from the temples.
        p = Part("Slot_HeadMask_ONI", "PaleMask")
        # Elongated corpse-ash face, taller and narrower than the void oval.
        ellipsoid(p, (0.0, 1.760, 0.004), (0.120, 0.180, 0.132), w1("Head"), lon=16, lat=7)
        # Sunken void-black eye pits: two deep flat black ovals set low.
        eye = Part("Slot_HeadMask_ONI_EyePits", "ObsidianCloak")
        for sx in (-1.0, 1.0):
            ellipsoid(eye, (sx * 0.086, 1.745, -0.118), (0.050, 0.028, 0.120), w1("Head"), lon=10, lat=4)
        # Dark obsidian faceted forehead jewel: a small triangular facet cluster.
        jewel = Part("Slot_HeadMask_ONI_Jewel", "TarnishedIron")
        box(jewel, (0.0, 1.852, -0.118), (0.054, 0.034, 0.040), w1("Head"))
        box(jewel, (0.0, 1.858, -0.122), (0.030, 0.010, 0.020), w1("Head"))
        # Wide jagged crimson grin accent across the lower face (CrimsonEye).
        grin = Part("Slot_HeadMask_ONI_Grin", "CrimsonEye")
        rows = 3
        cols = 7
        u0 = -0.092
        u1 = 0.092
        y0 = 1.682
        y1 = 1.712
        for j in range(rows):
            for i in range(cols):
                uu = u0 + (u1 - u0) * i / cols
                vv = u0 + (u1 - u0) * (i + 1) / cols
                yy = y0 + (y1 - y0) * j / rows
                yy2 = y0 + (y1 - y0) * (j + 1) / rows
                zz = -0.130 - 0.010 * (1.0 - (uu + 0.092) / 0.184)
                a = grin.vert((uu, yy, zz), w1("Head"))
                b = grin.vert((vv, yy, zz), w1("Head"))
                c = grin.vert((vv, yy2, zz - 0.004), w1("Head"))
                d = grin.vert((uu, yy2, zz - 0.004), w1("Head"))
                grin.tri(a, b, c)
                grin.tri(a, c, d)
        # Shaggy pitch-black mane strips framing the temples.
        mane = Part("Slot_HeadMask_ONI_Mane", "ObsidianCloak")
        mane_pts = [(0.0, 1.720, 0.044), (0.0, 1.660, 0.050), (0.0, 1.590, 0.052)]
        ribbon(mane, mane_pts, [0.082, 0.108, 0.128], 0.020, "Chest", "Head")
        mane_pts = [(0.0, 1.720, -0.044), (0.0, 1.660, -0.050), (0.0, 1.590, -0.052)]
        ribbon(mane, mane_pts, [0.082, 0.108, 0.128], 0.020, "Chest", "Head")
        # TWO massive sweeping fractured obsidian horns curving backward and upward
        # from the temples — the dramatic horned silhouette.
        horn = Part("Slot_HeadMask_ONI_Horns", "TarnishedIron")
        for sx in (-1.0, 1.0):
            base = (sx * 0.118, 1.832, 0.040)
            # A fractured swept horn: three tapering segments twisting up-and-back.
            segs = [
                (sx * 0.205, 1.930, 0.082),
                (sx * 0.310, 2.038, 0.134),
                (sx * 0.430, 2.128, 0.192),
            ]
            for k in range(len(segs)):
                ss = 0.030 * (1.0 - 0.25 * k)
                ee = 0.006
                tube(horn, base, segs[k], ss, ee, w1("Head"), w1("Head"), seg=6, cap0=False)
        return [(p.mat, p), (eye.mat, eye), (jewel.mat, jewel), (grin.mat, grin), (mane.mat, mane), (horn.mat, horn)]
    p = Part("Slot_HeadMask_VEIL", "GildedFiligree")
    # Nine-spire cathedral crown: the centre spire is tallest and every pair
    # outboard steps down, so the rival's head reads as a gothic skyline at
    # 15-20 m instead of a ring of identical pins.
    for i in range(9):
        ang = math.radians(-90.0 + i * 22.5)
        tier = abs(i - 4)
        base_r = 0.070 + 0.007 * tier
        base = (base_r * math.sin(ang), 1.775, base_r * math.cos(ang) - 0.01)
        top_r = 0.150 + 0.012 * tier
        height = 0.310 - 0.048 * tier
        tip = (top_r * math.sin(ang), 1.895 + height, top_r * math.cos(ang) - 0.02)
        tube(p, base, tip, 0.024, 0.0025, w1("Head"), w1("Head"), seg=5)
    # Temple horns: a second, wider tier that brackets the crown.
    for sx in (-1.0, 1.0):
        tube(p, (sx * 0.104, 1.842, 0.012), (sx * 0.196, 1.982, 0.034), 0.020, 0.003,
             w1("Head"), w1("Head"), seg=5)
    v = Part("Slot_HeadMask_VEIL_Dome", "CathedralVeil")
    tube(v, (0, 1.60, 0.035), (0, 1.92, -0.015), 0.130, 0.088, w1("Head"), w1("Head"),
         seg=12, squash=0.92, cap1=True)
    # Arch band over the void: three thin cathedral eyebrows in the veil tone.
    a = Part("Slot_HeadMask_VEIL_Arch", "CathedralVeil")
    for sx in (-1.0, 1.0):
        box(a, (sx * 0.090, 1.736, -0.098), (0.076, 0.020, 0.028), w1("Head"))
    box(a, (0.0, 1.764, -0.100), (0.098, 0.018, 0.026), w1("Head"))
    # Forward-curved ornate mask over the void face, with raised brow bands.
    m = Part("Slot_HeadMask_VEIL_Mask", "GildedFiligree")
    curved_mask(m, 1.612, 1.800, 0.108, w1("Head"), rows=3, cols=4)
    box(m, (0.0, 1.745, -0.186), (0.150, 0.020, 0.024), w1("Head"))
    box(m, (0.0, 1.690, -0.192), (0.120, 0.014, 0.022), w1("Head"))
    # Porcelain lily accent on the brow.
    l = Part("Slot_HeadMask_VEIL_Lily", "PorcelainLily")
    lily(l, (0.0, 1.845, -0.118), 0.046, w1("Head"))
    return [(p.mat, p), (v.mat, v), (a.mat, a), (m.mat, m), (l.mat, l)]


def slot_veil(style):
    if style == "HERO":
        p = Part("Slot_VeilCloak_HERO", "ObsidianCloak")
        # Tall structured upturned collar, open at the throat so the mask and
        # the starlight flare stay readable from the front.
        collar_shell(p, 1.452, 1.665, 0.200, 0.236, w1("Chest"), seg=16, thick=0.016)
        # Wide centre back cape (Veil_Back) in three ragged strips, then two
        # ragged side mantles on Veil_L / Veil_R kept behind the arms so the
        # limb silhouette never gets swallowed by the cloak.
        ribbon(p, [(0.00, 1.52, 0.15), (0.02, 1.06, 0.20), (0.03, 0.56, 0.23), (0.01, 0.05, 0.26)],
               [0.26, 0.31, 0.29, 0.16], 0.020, "Chest", "Veil_Back")
        ribbon(p, [(-0.21, 1.50, 0.14), (-0.25, 1.04, 0.19), (-0.27, 0.60, 0.22), (-0.28, 0.18, 0.24)],
               [0.13, 0.16, 0.15, 0.07], 0.018, "Chest", "Veil_Back")
        ribbon(p, [(0.21, 1.50, 0.14), (0.26, 1.05, 0.19), (0.28, 0.54, 0.22), (0.29, 0.13, 0.24)],
               [0.12, 0.15, 0.14, 0.06], 0.018, "Chest", "Veil_Back")
        ribbon(p, [(0.22, 1.47, 0.09), (0.31, 1.04, 0.12), (0.35, 0.60, 0.15), (0.34, 0.24, 0.17)],
               [0.10, 0.13, 0.12, 0.05], 0.016, "Chest", "Veil_L")
        ribbon(p, [(0.30, 1.40, 0.11), (0.36, 1.02, 0.14), (0.38, 0.66, 0.16), (0.40, 0.36, 0.18)],
               [0.07, 0.09, 0.08, 0.04], 0.014, "Chest", "Veil_L")
        ribbon(p, [(-0.22, 1.47, 0.09), (-0.31, 1.04, 0.12), (-0.35, 0.58, 0.15), (-0.34, 0.21, 0.17)],
               [0.10, 0.13, 0.12, 0.05], 0.016, "Chest", "Veil_R")
        ribbon(p, [(-0.30, 1.40, 0.11), (-0.36, 1.02, 0.14), (-0.38, 0.64, 0.16), (-0.40, 0.33, 0.18)],
               [0.07, 0.09, 0.08, 0.04], 0.014, "Chest", "Veil_R")
        # Ragged hem: torn teeth along the back-cape hem and both side mantles.
        hem = Part("Slot_VeilCloak_HERO_Tatters", "ObsidianCloak")
        for i, (x, drop) in enumerate(((-0.25, 0.10), (-0.17, 0.15), (-0.09, 0.08), (0.0, 0.17),
                                       (0.09, 0.09), (0.17, 0.14), (0.25, 0.10))):
            spike(hem, (x, 0.16, 0.255), (0.075, 0.030), (x + 0.015 * (i % 3 - 1), 0.16 - drop, 0.262), w1("Veil_Back"))
        for sx, vb in ((1.0, "Veil_L"), (-1.0, "Veil_R")):
            for k, y in enumerate((1.12, 0.92, 0.74, 0.56, 0.40, 0.26)):
                out = 0.33 + 0.012 * k
                spike(hem, (sx * out, y, 0.150), (0.090, 0.030),
                      (sx * (out + 0.075 + 0.014 * (k % 2)), y - 0.150 - 0.020 * (k % 3), 0.175), w1(vb))
        # White cloth sash: a front tail hanging off the knot and a long tail that
        # trails behind. Bone-white, on the Veil bones so it streams when he runs.
        sash = Part("Slot_VeilCloak_HERO_Sash", "AshVestment")
        ribbon(sash, [(0.115, 1.015, -0.150), (0.150, 0.760, -0.178), (0.130, 0.500, -0.190), (0.165, 0.300, -0.182)],
               [0.050, 0.062, 0.058, 0.040], 0.012, "Hips", "Veil_L")
        ribbon(sash, [(-0.060, 1.010, 0.165), (-0.115, 0.700, 0.290), (-0.070, 0.420, 0.400), (-0.150, 0.150, 0.470)],
               [0.062, 0.074, 0.066, 0.040], 0.012, "Hips", "Veil_Back")
        ribbon(sash, [(0.075, 1.010, 0.165), (0.140, 0.760, 0.280), (0.100, 0.540, 0.370)],
               [0.045, 0.052, 0.034], 0.010, "Hips", "Veil_R")
        # Gold knot clasp at the collar (the zip's end on the sheet): a small
        # four-lobed knot, not a plate.
        clasp = Part("Slot_VeilCloak_HERO_Clasp", "GildedFiligree")
        box(clasp, (0.0, 1.492, -0.172), (0.034, 0.034, 0.030), w1("Chest"))
        box(clasp, (-0.030, 1.492, -0.166), (0.028, 0.020, 0.022), w1("Chest"))
        box(clasp, (0.030, 1.492, -0.166), (0.028, 0.020, 0.022), w1("Chest"))
        box(clasp, (0.0, 1.462, -0.166), (0.018, 0.034, 0.020), w1("Chest"))
        return [(p.mat, p), (hem.mat, hem), (sash.mat, sash), (clasp.mat, clasp)]
    if style == "APEX":
        # Heavy cathedral paladin mantle with broad layered shoulder pauldrons and
        # 3 dramatic sweeping tattered royal cape ribbons weighted to Veil_Back,
        # Veil_L and Veil_R.
        p = Part("Slot_VeilCloak_APEX", "ApexMantleCloth")
        collar_shell(p, 1.410, 1.740, 0.246, 0.320, w1("Chest"), seg=20, thick=0.020)
        # Broad layered shoulder pauldrons.
        pauldron = Part("Slot_VeilCloak_APEX_Pauldron", "ApexTarnishedIron")
        for sx in (-1.0, 1.0):
            tube(pauldron, (sx * 0.220, 1.460, 0.040), (sx * 0.230, 1.400, 0.045),
                 0.140, 0.118, w1("Chest"), w1("Chest"), seg=12, squash=0.72, cap0=False, cap1=False)
            spike(pauldron, (sx * 0.230, 1.470, 0.050), (0.100, 0.070), (sx * 0.320, 1.520, 0.070), w1("Chest"))
        # Three dramatic sweeping tattered royal cape ribbons.
        ribbon(p, [(0.00, 1.610, 0.18), (0.02, 1.060, 0.24), (0.04, 0.560, 0.28), (-0.02, 0.060, 0.30)],
               [0.42, 0.50, 0.46, 0.22], 0.026, "Chest", "Veil_Back")
        ribbon(p, [(-0.32, 1.610, 0.16), (-0.39, 1.060, 0.22), (-0.43, 0.560, 0.26), (-0.45, 0.100, 0.28)],
               [0.20, 0.26, 0.24, 0.12], 0.022, "Chest", "Veil_L")
        ribbon(p, [(0.32, 1.610, 0.16), (0.39, 1.060, 0.22), (0.43, 0.560, 0.26), (0.45, 0.100, 0.28)],
               [0.20, 0.26, 0.24, 0.12], 0.022, "Chest", "Veil_R")
        # Royal cape knot at the chest.
        knot = Part("Slot_VeilCloak_APEX_Knot", "ApexCapeKnot")
        box(knot, (0.0, 1.496, -0.148), (0.090, 0.056, 0.050), w1("Chest"))
        box(knot, (0.0, 1.522, -0.130), (0.050, 0.048, 0.036), w1("Chest"))
        return [(p.mat, p), (pauldron.mat, pauldron), (knot.mat, knot)]
    if style == "ONI":
        # Architectural high-shouldered pitch-black obsidian mantle rising to meet
        # the horn base, splitting into heavy ragged trailing panels weighted to
        # Veil_Back, Veil_L and Veil_R.
        p = Part("Slot_VeilCloak_ONI", "ObsidianWrap")
        collar_shell(p, 1.390, 1.712, 0.296, 0.368, w1("Chest"), seg=20, thick=0.022)
        ribbon(p, [(0.00, 1.620, 0.18), (0.02, 1.100, 0.24), (0.04, 0.560, 0.28), (-0.02, 0.060, 0.30)],
               [0.42, 0.50, 0.46, 0.22], 0.026, "Chest", "Veil_Back")
        ribbon(p, [(-0.30, 1.620, 0.16), (-0.37, 1.100, 0.22), (-0.41, 0.560, 0.26), (-0.43, 0.100, 0.28)],
               [0.20, 0.26, 0.24, 0.12], 0.022, "Chest", "Veil_L")
        ribbon(p, [(0.30, 1.620, 0.16), (0.37, 1.100, 0.22), (0.41, 0.560, 0.26), (0.43, 0.100, 0.28)],
               [0.20, 0.26, 0.24, 0.12], 0.022, "Chest", "Veil_R")
        return [(p.mat, p)]
    p = Part("Slot_VeilCloak_VEIL", "CathedralVeil")
    # Long cathedral veil: three broad translucent panels.
    ribbon(p, [(0.00, 1.52, 0.14), (0.00, 1.10, 0.19), (0.00, 0.66, 0.22), (0.00, 0.08, 0.24)],
           [0.26, 0.34, 0.40, 0.34], 0.012, "Chest", "Veil_Back")
    ribbon(p, [(-0.16, 1.48, 0.12), (-0.26, 1.06, 0.15), (-0.32, 0.62, 0.17), (-0.30, 0.08, 0.18)],
           [0.14, 0.18, 0.22, 0.18], 0.012, "Chest", "Veil_Back")
    ribbon(p, [(0.16, 1.48, 0.12), (0.26, 1.06, 0.15), (0.32, 0.60, 0.17), (0.30, 0.12, 0.18)],
           [0.14, 0.18, 0.22, 0.18], 0.012, "Chest", "Veil_Back")
    return [(p.mat, p)]


def slot_upper(style):
    if style == "HERO":
        # Fitted dark layered combat surcoat: two overlapping shells.
        p = Part("Slot_UpperGarb_HERO", "ObsidianCloak")
        tube(p, (0.0, 1.44, 0.010), (0.0, 1.04, 0.015), 0.205, 0.176,
             w1("Chest"), w1("Hips"), seg=12, squash=0.70, cap0=False, cap1=False)
        tube(p, (0.0, 1.53, 0.005), (0.0, 1.31, 0.010), 0.148, 0.216,
             w1("Chest"), w1("Chest"), seg=12, squash=0.68, cap0=False, cap1=False)
        # Wrapped forearms: five bone-white cloth bands per arm, alternately wider,
        # so the wrap reads as a spiral binding. Dark knuckle wraps on the hand.
        wraps = Part("Slot_UpperGarb_HERO_Wraps", "AshVestment")
        binds = Part("Slot_UpperGarb_HERO_Bindings", "TarnishedIron")
        for sx, elb, hand in ((1.0, "Elbow_L", "Hand_L"), (-1.0, "Elbow_R", "Hand_R")):
            for k in range(5):
                x0 = 0.480 + 0.064 * k
                r = 0.070 - 0.004 * k + (0.004 if k % 2 == 0 else 0.0)
                wa = w1(elb) if k < 2 else w2(elb, hand, 0.3 + 0.15 * k)
                tube(wraps, (sx * x0, 1.48, 0.0), (sx * (x0 + 0.056), 1.48, 0.0), r, r - 0.004,
                     wa, wa, seg=8, cap0=False, cap1=False)
        return [(p.mat, p), (wraps.mat, wraps)]
    if style == "APEX":
        # Sculpted gothic ribbed breastplate with a tarnished-gold sacred cross/sigil
        # chest relief and sharp plated vambraces/gauntlets on Arm/Elbow/Hand_L/R.
        p = Part("Slot_UpperGarb_APEX", "ApexTarnishedIron")
        tube(p, (0.0, 1.52, 0.000), (0.0, 1.06, 0.004), 0.312, 0.268,
             w1("Chest"), w1("Hips"), seg=14, squash=0.74, cap0=False, cap1=False)
        tube(p, (0.0, 1.62, 0.006), (0.0, 1.40, 0.008), 0.256, 0.292,
             w1("Chest"), w1("Chest"), seg=14, squash=0.72, cap0=False, cap1=False)
        # Gothic ribbed breastplate ribs.
        ribs = Part("Slot_UpperGarb_APEX_Ribs", "ApexTarnishedIron")
        for i in range(8):
            a = math.radians(-90.0 + i * (180.0 / 7.0))
            tube(ribs, (0.160 * math.cos(a), 1.460 + 0.050 * math.sin(a), -0.140),
                 (0.200 * math.cos(a), 1.280 + 0.070 * math.sin(a), -0.140),
                 0.012, 0.006, w1("Chest"), w1("Chest"), seg=4, cap0=False, cap1=False)
        # Tarnished-gold sacred cross/sigil chest relief.
        cross = Part("Slot_UpperGarb_APEX_Cross", "ApexGoldCross")
        quad_face(cross, (0.020, 1.300, -0.130), (0.020, 1.380, -0.130),
                  (0.040, 1.380, -0.130), (0.040, 1.300, -0.130), w1("Chest"))
        quad_face(cross, (-0.060, 1.340, -0.130), (0.060, 1.340, -0.130),
                  (0.060, 1.360, -0.130), (-0.060, 1.360, -0.130), w1("Chest"))
        quad_face(cross, (-0.040, 1.350, -0.130), (0.040, 1.350, -0.130),
                  (0.040, 1.370, -0.130), (-0.040, 1.370, -0.130), w1("Chest"))
        box(cross, (0.0, 1.300, -0.130), (0.080, 0.020, 0.020), w1("Chest"))
        box(cross, (0.0, 1.380, -0.130), (0.080, 0.020, 0.020), w1("Chest"))
        # Sharp plated vambraces/gauntlets on Arm/Elbow/Hand_L/R.
        gauntlets = Part("Slot_UpperGarb_APEX_Gauntlets", "ApexTarnishedIron")
        for sx, arm, elb, hand in ((1.0, "Arm_L", "Elbow_L", "Hand_L"), (-1.0, "Arm_R", "Elbow_R", "Hand_R")):
            tube(gauntlets, (sx * 0.470, 1.48, 0.0), (sx * 0.540, 1.48, 0.0), 0.088, 0.080,
                 w1(elb), w1(elb), seg=8, cap0=False, cap1=False)
            tube(gauntlets, (sx * 0.565, 1.48, 0.0), (sx * 0.640, 1.48, 0.0), 0.084, 0.076,
                 w1(elb), w2(elb, hand, 0.5), seg=8, cap0=False, cap1=False)
            tube(gauntlets, (sx * 0.680, 1.48, 0.0), (sx * 0.760, 1.48, 0.0), 0.076, 0.064,
                 w2(elb, hand, 0.6), w1(hand), seg=8, cap0=False, cap1=False)
            outer = (sx * 0.760, 1.48, 0.0)
            box(gauntlets, (sx * 0.842, 1.48, 0.0), (0.130, 0.116, 0.110), w1(hand))
            claw = Part("Slot_UpperGarb_APEX_Claws_" + ("L" if sx > 0 else "R"), "ApexTarnishedIron")
            claw_pts = [(0.0, 1.48, 0.0), (sx * 0.100, 1.48, 0.0), (sx * 0.124, 1.440, -0.030), (0.0, 1.440, -0.020)]
            for k in range(2):
                for i in range(4):
                    claw.quad(claw_pts[i], claw_pts[(i+1)%4], claw_pts[(i+1)%4], claw_pts[i])
        return [(p.mat, p), (ribs.mat, ribs), (cross.mat, cross), (gauntlets.mat, gauntlets)]
    if style == "ONI":
        # Broad dark armored torso with a stark bone-ash skeletal/runic emblem plate
        # centered on the lower chest/sternum for instant readability, plus heavy
        # wrapped forearms and clawed gauntlets on Arm/Elbow/Hand_L/R.
        p = Part("Slot_UpperGarb_ONI", "ObsidianWrap")
        tube(p, (0.0, 1.52, 0.000), (0.0, 1.06, 0.004), 0.312, 0.268,
             w1("Chest"), w1("Hips"), seg=14, squash=0.74, cap0=False, cap1=False)
        tube(p, (0.0, 1.62, 0.006), (0.0, 1.40, 0.008), 0.256, 0.292,
             w1("Chest"), w1("Chest"), seg=14, squash=0.72, cap0=False, cap1=False)
        # Broad high-shouldered cape shoulder yoke that the mantle rises to meet.
        yoke = Part("Slot_UpperGarb_ONI_Yoke", "TarnishedIron")
        tube(yoke, (0.0, 1.642, 0.000), (0.0, 1.430, 0.000), 0.170, 0.302,
             w1("Chest"), w1("Chest"), seg=14, squash=0.78, cap0=False, cap1=False)
        # Bone-ash skeletal/runic emblem plate on the lower chest/sternum.
        emblem = Part("Slot_UpperGarb_ONI_Emblem", "OniEmblem")
        emblem_pts = []
        for i in range(9):
            a = math.radians(-90.0 + i * 45.0)
            emblem_pts.append(emblem.vert((0.118 * math.cos(a), 1.250 + 0.070 * math.sin(a), -0.150), w1("Chest")))
        center = emblem.vert((0.0, 1.240, -0.148), w1("Chest"))
        for i in range(9):
            n = (i + 1) % 9
            emblem.tri(center, emblem_pts[i], emblem_pts[n])
        # Runic border band around the emblem.
        border = Part("Slot_UpperGarb_ONI_EmblemBorder", "OniEmblem")
        for i in range(9):
            a = math.radians(-90.0 + i * 45.0)
            tube(border, (0.118 * math.cos(a), 1.250 + 0.070 * math.sin(a), -0.150),
                 (0.156 * math.cos(a), 1.250 + 0.090 * math.sin(a), -0.150),
                 0.008, 0.004, w1("Chest"), w1("Chest"), seg=4, cap0=False, cap1=False)
        # Heavy wrapped forearms + clawed gauntlets on Arm/Elbow/Hand_L/R.
        gauntlets = Part("Slot_UpperGarb_ONI_Gauntlets", "OnifiedIron")
        for sx, arm, elb, hand in ((1.0, "Arm_L", "Elbow_L", "Hand_L"), (-1.0, "Arm_R", "Elbow_R", "Hand_R")):
            tube(gauntlets, (sx * 0.470, 1.48, 0.0), (sx * 0.540, 1.48, 0.0), 0.088, 0.080,
                 w1(elb), w1(elb), seg=8, cap0=False, cap1=False)
            tube(gauntlets, (sx * 0.565, 1.48, 0.0), (sx * 0.640, 1.48, 0.0), 0.084, 0.076,
                 w1(elb), w2(elb, hand, 0.5), seg=8, cap0=False, cap1=False)
            tube(gauntlets, (sx * 0.680, 1.48, 0.0), (sx * 0.760, 1.48, 0.0), 0.076, 0.064,
                 w2(elb, hand, 0.6), w1(hand), seg=8, cap0=False, cap1=False)
            outer = (sx * 0.760, 1.48, 0.0)
            # Clawed gauntlet: a blocky knuckle block + two drooping claw strips.
            box(gauntlets, (sx * 0.842, 1.48, 0.0), (0.130, 0.116, 0.110), w1(hand))
            claw = Part("Slot_UpperGarb_ONI_Claws_" + ("L" if sx > 0 else "R"), "OnifiedIron")
            claw_pts = [(0.0, 1.48, 0.0), (sx * 0.100, 1.48, 0.0), (sx * 0.124, 1.440, -0.030), (0.0, 1.440, -0.020)]
            for k in range(2):
                for i in range(4):
                    claw.quad(claw_pts[i], claw_pts[(i+1)%4], claw_pts[(i+1)%4], claw_pts[i])
            # simpler claw strips as tapered tubes
        return [(p.mat, p), (yoke.mat, yoke), (emblem.mat, emblem), (border.mat, border), (gauntlets.mat, gauntlets)]
    p = Part("Slot_UpperGarb_VEIL", "GildedFiligree")
    box(p, (0.0, 1.26, -0.10), (0.30, 0.34, 0.05), w1("Chest"))
    box(p, (-0.26, 1.50, 0.0), (0.24, 0.14, 0.28), w1("Arm_R"))
    box(p, (0.26, 1.50, 0.0), (0.24, 0.14, 0.28), w1("Arm_L"))
    return [(p.mat, p)]


def slot_lower(style):
    if style == "HERO":
        p = Part("Slot_LowerSkirt_HERO", "ObsidianCloak")
        # Structured dark waist obi with a front knot.
        tube(p, (0.0, 0.980, 0.0), (0.0, 1.070, 0.0), 0.184, 0.188,
             w1("Hips"), w1("Hips"), seg=12, squash=0.66, cap0=False, cap1=False)
        box(p, (0.0, 1.020, -0.132), (0.155, 0.080, 0.045), w1("Hips"))
        # Split hanging waist panels, gapped at the centre so the dark combat
        # thighs stay visibly articulated.
        for sx, hip in ((1.0, "Hip_L"), (-1.0, "Hip_R")):
            ribbon(p, [(sx * 0.080, 1.000, -0.134), (sx * 0.098, 0.870, -0.144), (sx * 0.110, 0.735, -0.150)],
                   [0.062, 0.070, 0.050], 0.014, "Hips", hip)
            ribbon(p, [(sx * 0.105, 0.995, 0.130), (sx * 0.125, 0.850, 0.140), (sx * 0.142, 0.700, 0.148)],
                   [0.072, 0.078, 0.055], 0.014, "Hips", hip)
        # Dark hakama-style trousers: wide at the hip, gathered at the shin, and
        # bone-white wraps binding the shin above each boot.
        hakama = Part("Slot_LowerSkirt_HERO_Hakama", "ObsidianCloak")
        greaves = Part("Slot_LowerSkirt_HERO_Wrap", "AshVestment")
        for sx, hip, knee, foot in ((1.0, "Hip_L", "Knee_L", "Foot_L"), (-1.0, "Hip_R", "Knee_R", "Foot_R")):
            tube(hakama, (sx * 0.120, 0.990, 0.0), (sx * 0.130, 0.500, 0.0), 0.128, 0.138,
                 w1(hip), w1(knee), seg=10, squash=0.88, cap0=False, cap1=False)
            tube(hakama, (sx * 0.130, 0.500, 0.0), (sx * 0.130, 0.250, 0.0), 0.132, 0.092,
                 w1(knee), w1(knee), seg=10, squash=0.90, cap0=False, cap1=False)
            for k in range(3):
                y0 = 0.250 - k * 0.058
                tube(greaves, (sx * 0.130, y0, 0.0), (sx * 0.130, y0 - 0.052, 0.0), 0.094 - 0.004 * k, 0.090 - 0.004 * k,
                     w2(knee, foot, 0.5 + 0.2 * k), w2(knee, foot, 0.6 + 0.2 * k), seg=8, cap0=False, cap1=False)
        # Sleek gothic-armoured dark boots, soles planted on y = 0.0.
        boots = Part("Slot_LowerSkirt_HERO_Boots", "ObsidianCloak")
        for sx, foot in ((1.0, "Foot_L"), (-1.0, "Foot_R")):
            tube(boots, (sx * 0.130, 0.220, 0.0), (sx * 0.130, 0.080, -0.012), 0.084, 0.072,
                 w1(foot), w1(foot), seg=10, squash=0.90, cap0=False, cap1=False)
            box(boots, (sx * 0.130, 0.0575, -0.040), (0.172, 0.115, 0.322), w1(foot))
            spike(boots, (sx * 0.130, 0.042, -0.198), (0.104, 0.072), (sx * 0.130, 0.010, -0.322), w1(foot))
        return [(p.mat, p), (hakama.mat, hakama), (greaves.mat, greaves), (boots.mat, boots)]
    if style == "APEX":
        # Layered gothic armoured faulds/split tabard over tall articulated leg greaves
        # (Hip_L/R, Knee_L/R) and sharp armored sabatons planted cleanly at y = 0.0.
        p = Part("Slot_LowerSkirt_APEX", "ApexTarnishedIron")
        tube(p, (0.0, 1.070, 0.0), (0.0, 0.920, 0.0), 0.300, 0.278,
             w1("Hips"), w1("Hips"), seg=14, squash=0.74, cap0=False, cap1=False)
        box(p, (0.0, 1.040, -0.150), (0.170, 0.100, 0.060), w1("Hips"))
        # Split heavy ragged fauld panels, gapped at centre.
        for sx, hip in ((1.0, "Hip_L"), (-1.0, "Hip_R")):
            ribbon(p, [(sx * 0.110, 1.020, -0.152), (sx * 0.132, 0.860, -0.162), (sx * 0.152, 0.700, -0.170)],
                   [0.086, 0.100, 0.082], 0.020, "Hips", hip)
            ribbon(p, [(sx * 0.124, 1.010, 0.150), (sx * 0.150, 0.850, 0.164), (sx * 0.172, 0.690, 0.176)],
                   [0.098, 0.112, 0.092], 0.020, "Hips", hip)
        # Tall articulated leg greaves on Knee bones.
        greaves = Part("Slot_LowerSkirt_APEX_Greaves", "ApexTarnishedIron")
        for sx, knee, foot in ((1.0, "Knee_L", "Foot_L"), (-1.0, "Knee_R", "Foot_R")):
            for k in range(3):
                y0 = 0.540 - k * 0.104
                r0 = 0.104 - k * 0.006
                tube(greaves, (sx * 0.130, y0, 0.0), (sx * 0.130, y0 - 0.090, 0.0), r0, r0 - 0.006,
                     w1(knee), w2(knee, foot, 0.55), seg=10, cap0=False, cap1=False)
        # Sharp armored sabatons planted cleanly at y = 0.0.
        sabatons = Part("Slot_LowerSkirt_APEX_Sabatons", "ApexTarnishedIron")
        for sx, foot in ((1.0, "Foot_L"), (-1.0, "Foot_R")):
            tube(sabatons, (sx * 0.130, 0.240, 0.0), (sx * 0.130, 0.100, -0.008), 0.112, 0.100,
                 w1(foot), w1(foot), seg=12, squash=0.90, cap0=False, cap1=False)
            box(sabatons, (sx * 0.130, 0.060, -0.050), (0.220, 0.120, 0.360), w1(foot))
            spike(sabatons, (sx * 0.130, 0.048, -0.210), (0.150, 0.090), (sx * 0.130, 0.012, -0.400), w1(foot))
        return [(p.mat, p), (greaves.mat, greaves), (sabatons.mat, sabatons)]
    if style == "ONI":
        # Layered dark tassets over sturdy articulated legs (Hip_L/R, Knee_L/R)
        # and heavy iron-bound boots planted cleanly at y = 0.0 (Foot_L/R).
        p = Part("Slot_LowerSkirt_ONI", "ObsidianWrap")
        tube(p, (0.0, 1.070, 0.0), (0.0, 0.920, 0.0), 0.300, 0.278,
             w1("Hips"), w1("Hips"), seg=14, squash=0.74, cap0=False, cap1=False)
        box(p, (0.0, 1.040, -0.150), (0.170, 0.100, 0.060), w1("Hips"))
        # Split heavy ragged tassets, gapped at centre.
        for sx, hip in ((1.0, "Hip_L"), (-1.0, "Hip_R")):
            ribbon(p, [(sx * 0.110, 1.020, -0.152), (sx * 0.132, 0.860, -0.162), (sx * 0.152, 0.700, -0.170)],
                   [0.086, 0.100, 0.082], 0.020, "Hips", hip)
            ribbon(p, [(sx * 0.124, 1.010, 0.150), (sx * 0.150, 0.850, 0.164), (sx * 0.172, 0.690, 0.176)],
                   [0.098, 0.112, 0.092], 0.020, "Hips", hip)
        # Heavy iron-bound articulated greaves along the Knee bones.
        greaves = Part("Slot_LowerSkirt_ONI_Greaves", "OniSkirtIron")
        for sx, knee, foot in ((1.0, "Knee_L", "Foot_L"), (-1.0, "Knee_R", "Foot_R")):
            for k in range(3):
                y0 = 0.540 - k * 0.104
                r0 = 0.104 - k * 0.006
                tube(greaves, (sx * 0.130, y0, 0.0), (sx * 0.130, y0 - 0.090, 0.0), r0, r0 - 0.006,
                     w1(knee), w2(knee, foot, 0.55), seg=10, cap0=False, cap1=False)
        # Heavy iron-bound boots, soles planted on y = 0.0.
        boots = Part("Slot_LowerSkirt_ONI_Boots", "OniSkirtIron")
        for sx, foot in ((1.0, "Foot_L"), (-1.0, "Foot_R")):
            tube(boots, (sx * 0.130, 0.240, 0.0), (sx * 0.130, 0.100, -0.008), 0.112, 0.100,
                 w1(foot), w1(foot), seg=12, squash=0.90, cap0=False, cap1=False)
            box(boots, (sx * 0.130, 0.060, -0.050), (0.220, 0.120, 0.360), w1(foot))
            spike(boots, (sx * 0.130, 0.048, -0.210), (0.150, 0.090), (sx * 0.130, 0.012, -0.400), w1(foot))
        return [(p.mat, p), (greaves.mat, greaves), (boots.mat, boots)]
    p = Part("Slot_LowerSkirt_VEIL", "PorcelainLily")
    for side, sx, hip, knee in (("L", 1.0, "Hip_L", "Knee_L"), ("R", -1.0, "Hip_R", "Knee_R")):
        tube(p, (sx * 0.11, 0.98, 0.0), (sx * 0.17, 0.40, 0.01), 0.150, 0.230,
             w1(hip), w1(knee), seg=12, cap0=False, cap1=False)
    # Tall slender gilded greaves.
    g = Part("Slot_LowerSkirt_VEIL_Greaves", "GildedFiligree")
    for sx, knee, foot in ((1.0, "Knee_L", "Foot_L"), (-1.0, "Knee_R", "Foot_R")):
        for k in range(3):
            y0 = 0.500 - k * 0.092
            r0 = 0.082 - k * 0.004
            tube(g, (sx * 0.130, y0, 0.0), (sx * 0.130, y0 - 0.086, 0.0), r0, r0 - 0.005,
                 w1(knee), w2(knee, foot, 0.6), seg=8, cap0=False, cap1=False)
    # Pointed porcelain sabatons, soles planted on y = 0.0.
    s = Part("Slot_LowerSkirt_VEIL_Sabatons", "PorcelainLily")
    for sx, foot in ((1.0, "Foot_L"), (-1.0, "Foot_R")):
        box(s, (sx * 0.130, 0.059, -0.045), (0.168, 0.118, 0.336), w1(foot))
        spike(s, (sx * 0.130, 0.080, -0.205), (0.100, 0.060), (sx * 0.130, 0.030, -0.400), w1(foot))
    return [(p.mat, p), (g.mat, g), (s.mat, s)]


def slot_weapon(style):
    if style == "HERO":
        # Dark Seinen Void Odachi: oversized slender curved matte blade, a
        # tarnished-brass guard and a stark pale ash edge that keeps a metallic
        # specular mask (B = 0.95).
        grip = Part("Slot_Weapon_HERO", "TarnishedIron")
        tube(grip, (-0.790, 1.480, 0.0), (-1.020, 1.480, 0.0), 0.031, 0.026,
             w1("Hand_R"), w1("Hand_R"), seg=8)
        box(grip, (-0.778, 1.480, 0.0), (0.052, 0.060, 0.060), w1("Hand_R"))
        guard = Part("Slot_Weapon_HERO_Guard", "GildedFiligree")
        axis_disc(guard, (-1.032, 1.480, 0.0), 0.118, 0.076, 0.014, w1("Hand_R"), seg=14)
        body = Part("Slot_Weapon_HERO_Blade", "ObsidianCloak")
        pts, hhs = [], []
        for i in range(11):
            t = i / 10.0
            pts.append((-1.045 - 0.985 * t, 1.480 + 0.155 * t * t, 0.0))
            hhs.append(0.052 * (1.0 - t) ** 0.6 + 0.004)
        blade_strip(body, pts, hhs, 0.015, w1("Hand_R"))
        # Pale ash edge highlight: B = 0.95 keeps the metallic spec mask live.
        edge = Part("Slot_Weapon_HERO_Edge", "AshVestment", vcol=(0.62, 0.85, 0.95, 0.0))
        epts, ehhs = [], []
        for i in range(11):
            t = i / 10.0
            eh = 0.013 * (1.0 - t) ** 0.5 + 0.002
            ehhs.append(eh)
            epts.append((-1.045 - 0.985 * t, 1.480 + 0.155 * t * t - hhs[i] + eh - 0.001, 0.0))
        blade_strip(edge, epts, ehhs, 0.017, w1("Hand_R"))
        return [(grip.mat, grip), (guard.mat, guard), (body.mat, body), (edge.mat, edge)]
    if style == "APEX":
        # Massive Twin-Crescent Eclipse Greatsword / Pole-Blade weighted to Hand_R
        # with dual opposing curved obsidian-and-ash crescent blades (B>=0.90 metallic
        # edge specular) and a tarnished-gold hilt.
        grip = Part("Slot_Weapon_APEX", "ApexTarnishedIron")
        tube(grip, (-0.790, 1.480, 0.0), (-0.960, 1.480, 0.0), 0.040, 0.034,
             w1("Hand_R"), w1("Hand_R"), seg=8)
        # Tarnished-gold hilt.
        hilt = Part("Slot_Weapon_APEX_Hilt", "TarnishedGold")
        box(hilt, (-0.958, 1.480, 0.0), (0.058, 0.070, 0.060), w1("Hand_R"))
        box(hilt, (-0.988, 1.480, 0.0), (0.048, 0.054, 0.050), w1("Hand_R"))
        # Dual opposing curved crescent blades (obsidian + ash) on the greatsword.
        blade_a = Part("Slot_Weapon_APEX_BladeA", "ApexObsidian")
        pts_a, hhs_a = [], []
        for i in range(14):
            t = i / 13.0
            pts_a.append((-0.998 - 0.820 * t, 1.480 + 0.130 * t * t, 0.0))
            hhs_a.append(0.070 * (1.0 - t) ** 0.55 + 0.014)
        blade_strip(blade_a, pts_a, hhs_a, 0.018, w1("Hand_R"))
        edge_a = Part("Slot_Weapon_APEX_EdgeA", "ApexAshEdge")
        epts_a, ehhs_a = [], []
        for i in range(14):
            t = i / 13.0
            eh = 0.018 * (1.0 - t) ** 0.45 + 0.002
            ehhs_a.append(eh)
            epts_a.append((-0.998 - 0.820 * t, 1.480 + 0.130 * t * t - hhs_a[i] + eh - 0.002, 0.0))
        blade_strip(edge_a, epts_a, ehhs_a, 0.020, w1("Hand_R"))
        blade_b = Part("Slot_Weapon_APEX_BladeB", "ApexObsidian")
        pts_b, hhs_b = [], []
        for i in range(14):
            t = i / 13.0
            pts_b.append((-0.998 - 0.820 * t, 1.480 + 0.130 * t * t, 0.0))
            hhs_b.append(0.070 * (1.0 - t) ** 0.55 + 0.014)
        # opposing second crescent (mirrored offset in Z)
        blade_b_mirror_pts = [(-p[0], p[1], -0.020) for p in pts_b]
        blade_strip(blade_b, blade_b_mirror_pts, hhs_b, 0.018, w1("Hand_R"))
        edge_b = Part("Slot_Weapon_APEX_EdgeB", "ApexAshEdge")
        edge_b_mirror_pts = [(-p[0], p[1], -0.020) for p in epts_a]
        blade_strip(edge_b, edge_b_mirror_pts, ehhs_a, 0.020, w1("Hand_R"))
        # Bone-ash jagged cutting-edge teeth on the primary blade.
        teeth = Part("Slot_Weapon_APEX_Teeth", "ApexAshEdge")
        for k in range(8):
            a = 2.0 * math.pi * k / 8.0
            sx = math.cos(a) * 0.024
            sz = math.sin(a) * 0.024
            spike(teeth, (pts_a[-1][0], pts_a[-1][1] - hhs_a[-1] + ehhs_a[-1] - 0.006, 0.0), (0.028, 0.014),
                  (pts_a[-1][0], pts_a[-1][1] - hhs_a[-1] + ehhs_a[-1] - 0.028, 0.0), w1("Hand_R"))
        return [(grip.mat, grip), (hilt.mat, hilt), (blade_a.mat, blade_a), (edge_a.mat, edge_a), (blade_b.mat, blade_b), (edge_b.mat, edge_b), (teeth.mat, teeth)]
    if style == "ONI":
        # Brutal notched obsidian Oni Greatsword / Cleaver weighted to Hand_R with
        # a bone-ash jagged cutting edge (B >= 0.85 metallic specular) and a
        # crimson-wrapped hilt.
        grip = Part("Slot_Weapon_ONI", "OnifiedIron")
        tube(grip, (-0.790, 1.480, 0.0), (-0.960, 1.480, 0.0), 0.038, 0.032,
             w1("Hand_R"), w1("Hand_R"), seg=8)
        # Crimson-wrapped hilt: a box whose material is CrimsonEye.
        hilt = Part("Slot_Weapon_ONI_HiltWrap", "CrimsonEye")
        box(hilt, (-0.958, 1.480, 0.0), (0.060, 0.072, 0.060), w1("Hand_R"))
        box(hilt, (-0.988, 1.480, 0.0), (0.050, 0.056, 0.050), w1("Hand_R"))
        # Wide observidian cleaver head: a chunkier curved blade with a notched back.
        body = Part("Slot_Weapon_ONI_Blade", "TarnishedIron")
        pts, hhs = [], []
        for i in range(13):
            t = i / 12.0
            pts.append((-0.998 - 0.820 * t, 1.480 + 0.130 * t * t, 0.0))
            hhs.append(0.068 * (1.0 - t) ** 0.55 + 0.014)
        blade_strip(body, pts, hhs, 0.018, w1("Hand_R"))
        # Notched obsidian cutting edge with bone-ash jagged rim (B = 0.95).
        edge = Part("Slot_Weapon_ONI_Edge", "AshBladeEdge")
        epts, ehhs = [], []
        for i in range(13):
            t = i / 12.0
            eh = 0.018 * (1.0 - t) ** 0.45 + 0.002
            ehhs.append(eh)
            epts.append((-0.998 - 0.820 * t, 1.480 + 0.130 * t * t - hhs[i] + eh - 0.002, 0.0))
        blade_strip(edge, epts, ehhs, 0.020, w1("Hand_R"))
        # Bone-ash jagged cutting-edge teeth along the edge.
        teeth = Part("Slot_Weapon_ONI_Teeth", "AshBladeEdge")
        for k in range(7):
            a = 2.0 * math.pi * k / 7.0
            sx = math.cos(a) * 0.022
            sz = math.sin(a) * 0.022
            spike(teeth, (pts[-1][0], pts[-1][1] - hhs[-1] + ehhs[-1] - 0.006, 0.0), (0.026, 0.014),
                  (pts[-1][0], pts[-1][1] - hhs[-1] + ehhs[-1] - 0.026, 0.0), w1("Hand_R"))
        return [(grip.mat, grip), (hilt.mat, hilt), (body.mat, body), (edge.mat, edge), (teeth.mat, teeth)]
    iron = Part("Slot_Weapon_VEIL", "TarnishedIron")
    box(iron, (-0.90, 1.48, 0.0), (0.30, 0.052, 0.052), w1("Hand_R"))          # grip wrap
    box(iron, (-1.30, 1.48, 0.0), (0.56, 0.044, 0.044), w1("Hand_R"))          # haft
    box(iron, (-0.672, 1.48, 0.0), (0.060, 0.090, 0.090), w1("Hand_R"))        # butt cap
    box(iron, (-1.700, 1.480, 0.0), (0.090, 0.180, 0.130), w1("Hand_R"))       # socket
    # Executioner crescent: a wide gilded moon blade on the haft.
    head = Part("Slot_Weapon_VEIL_Head", "GildedFiligree")
    crescent(head, (-1.520, 1.480, 0.0), 0.340, 0.245, 70.0, 290.0, 0.026, w1("Hand_R"), seg=20)
    spike(head, (-1.520, 1.800, 0.0), (0.042, 0.028), (-1.524, 2.010, 0.0), w1("Hand_R"))
    return [(iron.mat, iron), (head.mat, head)]


# ---------------------------------------------------------------------------
#  Animation: pose helpers. Degree-based Euler keys, applied about XYZ.
# ---------------------------------------------------------------------------
ARMS_DOWN = {
    "Arm_L": (0, 0, -74), "Arm_R": (0, 0, 74),
    "Elbow_L": (0, 0, -14), "Elbow_R": (0, 0, 14),
}


def degree_keys(times_and_deg):
    """Convert (time, (x, y, z)) -> keep as-is for storage."""
    return times_and_deg


def merged(*dicts):
    out = {}
    for d in dicts:
        out.update(d)
    return out


# ---------------------------------------------------------------------------
#  Animation clips.
# ---------------------------------------------------------------------------
# Each clip is a dict { bone_name: [(t, (x,y,z_deg)), ...] }.
# Times are in seconds; values are Euler degrees about XYZ.
# Bind pose is the T-pose listed in JOINTS.

# ---------- 5 existing full-body upgrades ---------------------------------------
# Grounded: every clip now drives Hips, Hip_L/R, Knee_L/R, Foot_L/R in addition
# to upper body, arms, and a delayed veil whip (0.30-0.34s lag on the three
# veil panels). Movement intervals are named inline as comments.

ANIMS = {
    # --- idle: planted asymmetrical ready stance (knees flexed, subtle Hips
    # breath drop/rise). 2.00s loop.
    	"idle": {
        "Hips": [(0.000000, (0, 0, 0)), (0.550000, (0, 0, 3.0)), (1.100000, (0, 0, 0)), (1.600000, (0, 0, -3.0)), (2.000000, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.55, (2, -10, 0)), (1.10, (2, -10, 0)), (1.60, (2, -10, 0)), (2.00, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.55, (-3, -12, 0)), (1.10, (-3, -12, 0)), (1.60, (-3, -12, 0)), (2.00, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 0, 0)), (0.55, (0, 3, 0)), (1.10, (0, 0, 0)), (1.60, (0, 3, 0)), (2.00, (0, 0, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.55, (0, 5, 0)), (1.10, (0, 5, 0)), (1.60, (0, 5, 0)), (2.00, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.55, (0, 0, 0)), (1.10, (0, 0, 0)), (1.60, (0, 0, 0)), (2.00, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.55, (0, 0, 0)), (1.10, (0, 0, 0)), (1.60, (0, 0, 0)), (2.00, (0, 0, 0))],
        "Spine": [(0.0, (3, 0, 0)), (0.55, (5, 1, 0)), (1.10, (7, 0, 0)), (1.60, (5, -1, 0)), (2.00, (3, 0, 0))],
        "Chest": [(0.0, (0, 0, 0)), (0.50, (2, 0, 0)), (1.05, (4, -1, 0)), (1.65, (2, 1, 0)), (2.00, (0, 0, 0))],
        "Head": [(0.0, (-2, 6, 0)), (0.70, (0, 2, 1)), (1.35, (-1, -7, 0)), (2.00, (-2, 6, 0))],
        "Arm_L": [(0.0, (0, 0, -72)), (1.00, (0, 0, -77)), (2.00, (0, 0, -72))],
        "Arm_R": [(0.0, (0, 0, 72)), (0.85, (3, 0, 77)), (1.70, (1, 0, 75)), (2.00, (0, 0, 72))],
        "Elbow_L": [(0.0, (0, 0, -16)), (1.10, (0, 0, -19)), (2.00, (0, 0, -16))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.90, (0, 0, 20)), (1.80, (0, 0, 17)), (2.00, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.95, (-4, 0, 6)), (1.90, (-2, 0, 2)), (2.00, (0, 0, 0))],
        "Veil_Back": [(0.0, (-4, 0, 0)), (0.65, (-8, 2, 0)), (1.40, (-5, -2, 0)), (2.00, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.75, (0, 0, 9)), (1.55, (0, 0, 5)), (2.00, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.55, (0, 0, -7)), (1.30, (0, 0, -10)), (2.00, (0, 0, -4))],
    },
    # --- slash_up: full-body martial coil. 0.58s.
    # 0.00->0.12 settle into deep cock
    # 0.12->0.19 front-leg lunge + rear-leg drive + hip twist
    # 0.19->0.58 recovery to neutral planted stance
    "slash_up": {
        "Hips": [(0.0, (0, 0, 0)), (0.11, (0, 0, -9)), (0.20, (0, 0, 16)), (0.32, (0, 0, 7)), (0.44, (0, 0, 2)), (0.58, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.11, (9, -16, 0)), (0.20, (14, -18, 0)), (0.32, (8, -14, 0)), (0.44, (4, -12, 0)), (0.58, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.11, (-10, -14, 0)), (0.20, (-15, -13, 0)), (0.32, (-9, -13, 0)), (0.44, (-6, -12, 0)), (0.58, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.11, (0, 24, 0)), (0.20, (0, 18, 0)), (0.32, (0, 12, 0)), (0.44, (0, 6, 0)), (0.58, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.11, (0, 32, 0)), (0.20, (0, 26, 0)), (0.32, (0, 16, 0)), (0.44, (0, 8, 0)), (0.58, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.11, (0, 0, 0)), (0.20, (0, 0, 0)), (0.32, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.11, (0, 0, 0)), (0.20, (0, 0, 0)), (0.32, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Spine": [(0.0, (12, 0, -10)), (0.11, (22, 0, -30)), (0.20, (-34, 0, 30)),
                  (0.32, (-16, 0, 16)), (0.44, (2, 0, 3)), (0.58, (3, 0, 0))],
        "Chest": [(0.0, (8, -16, 0)), (0.11, (18, -38, -6)), (0.20, (-30, 34, 0)),
                  (0.32, (-16, 20, 0)), (0.44, (-2, 2, 0)), (0.58, (0, 0, 0))],
        "Head": [(0.0, (-6, 0, 6)), (0.11, (-2, 20, 12)), (0.20, (16, -18, -10)),
                 (0.32, (8, -8, -4)), (0.44, (0, 0, 0)), (0.58, (-2, 0, 0))],
        "Arm_R": [(0.0, (0, 0, 90)), (0.11, (62, 0, 124)), (0.20, (-104, 0, 18)),
                  (0.32, (-54, 0, 46)), (0.44, (-10, 0, 70)), (0.58, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 34)), (0.11, (0, 0, 58)), (0.20, (0, 0, 2)),
                    (0.32, (0, 0, 18)), (0.44, (0, 0, 16)), (0.58, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.11, (-26, 0, 14)), (0.20, (30, 0, -22)),
                   (0.32, (12, 0, -10)), (0.44, (2, 0, -2)), (0.58, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -58)), (0.11, (0, 0, -36)), (0.20, (0, 0, -118)),
                  (0.32, (0, 0, -96)), (0.44, (0, 0, -78)), (0.58, (0, 0, -72))],
        "Elbow_L": [(0.0, (0, 0, -30)), (0.11, (0, 0, -16)), (0.20, (0, 0, -56)),
                    (0.32, (0, 0, -40)), (0.44, (0, 0, -18)), (0.58, (0, 0, -14))],
        "Veil_Back": [(0.0, (6, 0, 0)), (0.11, (20, 0, 4)), (0.20, (-42, 0, -6)),
                      (0.32, (12, 0, 2)), (0.44, (-6, 0, 0)), (0.58, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.11, (0, 0, -14)), (0.20, (0, 0, 28)),
                   (0.32, (0, 0, -6)), (0.44, (0, 0, 10)), (0.58, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.11, (0, 0, 10)), (0.20, (0, 0, -26)),
                   (0.32, (0, 0, 6)), (0.44, (0, 0, -10)), (0.58, (0, 0, -4))],
    },
    # --- slash_down: overhead cut. 0.58s.
    # 0.00->0.12 settle into deep cock
    # 0.12->0.19 front-leg lunge + rear-leg drive + hip twist
    # 0.19->0.58 recovery to neutral
    "slash_down": {
        "Hips": [(0.0, (0, 0, 0)), (0.11, (0, 0, 5)), (0.20, (0, 0, -8)), (0.32, (0, 0, -4)), (0.44, (0, 0, -1)), (0.58, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.11, (10, -16, 0)), (0.20, (15, -18, 0)), (0.32, (9, -14, 0)), (0.44, (4, -12, 0)), (0.58, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.11, (-11, -14, 0)), (0.20, (-16, -13, 0)), (0.32, (-10, -13, 0)), (0.44, (-6, -12, 0)), (0.58, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.11, (0, 26, 0)), (0.20, (0, 20, 0)), (0.32, (0, 13, 0)), (0.44, (0, 6, 0)), (0.58, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.11, (0, 34, 0)), (0.20, (0, 28, 0)), (0.32, (0, 17, 0)), (0.44, (0, 8, 0)), (0.58, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.11, (0, 0, 0)), (0.20, (0, 0, 0)), (0.32, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.11, (0, 0, 0)), (0.20, (0, 0, 0)), (0.32, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Spine": [(0.0, (-16, 0, 0)), (0.11, (-30, 0, 8)), (0.20, (40, 0, -8)),
                  (0.32, (22, 0, -4)), (0.44, (3, 0, 0)), (0.58, (3, 0, 0))],
        "Chest": [(0.0, (-12, 12, 0)), (0.11, (-24, 26, 0)), (0.20, (28, -22, 0)),
                  (0.32, (15, -12, 0)), (0.44, (2, 0, 0)), (0.58, (0, 0, 0))],
        "Head": [(0.0, (10, 0, 0)), (0.11, (20, -10, 0)), (0.20, (-22, 8, 0)),
                 (0.32, (-12, 4, 0)), (0.44, (-3, 0, 0)), (0.58, (-2, 0, 0))],
        "Arm_R": [(0.0, (-96, 0, 24)), (0.11, (-138, 0, 8)), (0.20, (76, 0, 96)),
                  (0.32, (38, 0, 88)), (0.44, (4, 0, 77)), (0.58, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 6)), (0.11, (0, 0, -6)), (0.20, (0, 0, 34)),
                    (0.32, (0, 0, 24)), (0.44, (0, 0, 17)), (0.58, (0, 0, 16))],
        "Hand_R": [(0.0, (-18, 0, 0)), (0.11, (-30, 0, 4)), (0.20, (28, 0, 0)),
                   (0.32, (12, 0, 0)), (0.44, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -98)), (0.11, (0, 0, -112)), (0.20, (0, 0, -40)),
                  (0.32, (0, 0, -56)), (0.44, (0, 0, -70)), (0.58, (0, 0, -72))],
        "Elbow_L": [(0.0, (0, 0, -36)), (0.11, (0, 0, -42)), (0.20, (0, 0, -18)),
                    (0.32, (0, 0, -24)), (0.44, (0, 0, -16)), (0.58, (0, 0, -14))],
        "Veil_Back": [(0.0, (-18, 0, 0)), (0.11, (-32, 0, -4)), (0.20, (26, 0, 4)),
                      (0.32, (-12, 0, -2)), (0.44, (-6, 0, 0)), (0.58, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, -6)), (0.11, (0, 0, -16)), (0.20, (0, 0, 22)),
                   (0.32, (0, 0, 12)), (0.44, (0, 0, 6)), (0.58, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, 6)), (0.11, (0, 0, 12)), (0.20, (0, 0, -20)),
                   (0.32, (0, 0, -12)), (0.44, (0, 0, -6)), (0.58, (0, 0, -4))],
    },
    # --- slash_side: horizontal cut. 0.58s.
    # 0.00->0.12 settle into deep cock
    # 0.12->0.19 front-leg lunge + rear-leg drive + hip twist
    # 0.19->0.58 recovery to neutral
    "slash_side": {
        "Hips": [(0.0, (0, 0, 0)), (0.11, (0, 0, 7)), (0.20, (0, 0, -12)), (0.32, (0, 0, -6)), (0.44, (0, 0, -2)), (0.58, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.11, (8, -14, 0)), (0.20, (13, -15, 0)), (0.32, (8, -13, 0)), (0.44, (4, -11, 0)), (0.58, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.11, (-10, -16, 0)), (0.20, (-15, -17, 0)), (0.32, (-9, -15, 0)), (0.44, (-5, -13, 0)), (0.58, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.11, (0, 22, 0)), (0.20, (0, 17, 0)), (0.32, (0, 11, 0)), (0.44, (0, 5, 0)), (0.58, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.11, (0, 30, 0)), (0.20, (0, 24, 0)), (0.32, (0, 15, 0)), (0.44, (0, 8, 0)), (0.58, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.11, (0, 0, 0)), (0.20, (0, 0, 0)), (0.32, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.11, (0, 0, 0)), (0.20, (0, 0, 0)), (0.32, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Spine": [(0.0, (4, 0, -26)), (0.11, (8, 0, -46)), (0.20, (10, 0, 42)),
                  (0.32, (8, 0, 24)), (0.44, (5, 0, 6)), (0.58, (3, 0, 0))],
        "Chest": [(0.0, (0, -26, 0)), (0.11, (0, -48, 0)), (0.20, (0, 44, 0)),
                  (0.32, (0, 26, 0)), (0.44, (0, 6, 0)), (0.58, (0, 0, 0))],
        "Head": [(0.0, (0, 18, 0)), (0.11, (0, 34, 4)), (0.20, (0, -32, -6)),
                 (0.32, (0, -16, -3)), (0.44, (0, -2, 0)), (0.58, (-2, 0, 0))],
        "Arm_R": [(0.0, (10, 40, 108)), (0.11, (16, 76, 124)), (0.20, (-22, -88, 18)),
                  (0.32, (-8, -40, 44)), (0.44, (0, -8, 72)), (0.58, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 40)), (0.11, (0, 0, 56)), (0.20, (0, 0, 2)),
                    (0.32, (0, 0, 14)), (0.44, (0, 0, 16)), (0.58, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.11, (0, -28, 0)), (0.20, (0, 34, 0)),
                   (0.32, (0, 14, 0)), (0.44, (0, 2, 0)), (0.58, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -86)), (0.11, (0, 0, -64)), (0.20, (0, 0, -44)),
                  (0.32, (0, 0, -58)), (0.44, (0, 0, -70)), (0.58, (0, 0, -72))],
        "Elbow_L": [(0.0, (0, 0, -34)), (0.11, (0, 0, -22)), (0.20, (0, 0, -12)),
                    (0.32, (0, 0, -16)), (0.44, (0, 0, -16)), (0.58, (0, 0, -14))],
        "Veil_Back": [(0.0, (-6, 0, 20)), (0.11, (-8, 0, 40)), (0.20, (-12, 0, -38)),
                      (0.32, (-6, 0, -12)), (0.44, (-4, 0, 2)), (0.58, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 6)), (0.11, (0, 0, 18)), (0.20, (0, 0, -20)),
                   (0.32, (0, 0, -8)), (0.44, (0, 0, 0)), (0.58, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -6)), (0.11, (0, 0, -16)), (0.20, (0, 0, 24)),
                   (0.32, (0, 0, 10)), (0.44, (0, 0, 2)), (0.58, (0, 0, -4))],
    },
    # --- guard_sway: deep braced low-hip stance with widened thighs/bent knees
    # absorbing impact. 0.50s.
    	"guard_sway": {
        "Hips": [(0.0, (0, 0, 0)), (0.14, (0, -4, 0)), (0.28, (0, 0, 0)), (0.38, (0, 0, 0)), (0.50, (0, 0, 0))],
        "Hip_L": [(0.0, (4, -18, 0)), (0.14, (14, -22, 0)), (0.28, (4, -18, 0)), (0.38, (4, -18, 0)), (0.50, (4, -18, 0))],
        "Hip_R": [(0.0, (-5, -20, 0)), (0.14, (-15, -24, 0)), (0.28, (-5, -20, 0)), (0.38, (-5, -20, 0)), (0.50, (-5, -20, 0))],
        "Knee_L": [(0.0, (0, 22, 0)), (0.14, (0, 38, 0)), (0.28, (0, 22, 0)), (0.38, (0, 22, 0)), (0.50, (0, 22, 0))],
        "Knee_R": [(0.0, (0, 24, 0)), (0.14, (0, 40, 0)), (0.28, (0, 24, 0)), (0.38, (0, 24, 0)), (0.50, (0, 24, 0))],
        "Foot_L": [(0.0, (2, 0, 0.6)), (0.14, (8, 0, 0.52)), (0.28, (2, 0, 0.6)), (0.38, (2, 0, 0.6)), (0.50, (2, 0, 0.6))],
        "Foot_R": [(0.0, (-2, 0, -0.6)), (0.14, (-8, 0, -0.52)), (0.28, (-2, 0, -0.6)), (0.38, (-2, 0, -0.6)), (0.50, (-2, 0, -0.6))],
        "Spine": [(0.0, (10, 12, -14)), (0.14, (14, 6, -8)), (0.28, (10, 12, -14)), (0.38, (10, 12, -14)), (0.50, (10, 12, -14))],
        "Chest": [(0.0, (4, 10, 0)), (0.14, (6, 4, 0)), (0.28, (4, 10, 0)), (0.38, (4, 10, 0)), (0.50, (4, 10, 0))],
        "Head": [(0.0, (-6, -8, 6)), (0.14, (-10, -2, 2)), (0.28, (-6, -8, 6)), (0.38, (-6, -8, 6)), (0.50, (-6, -8, 6))],
        "Arm_R": [(0.0, (-46, 20, 90)), (0.14, (-38, 14, 98)), (0.28, (-46, 20, 90)), (0.38, (-46, 20, 90)), (0.50, (-46, 20, 90))],
        "Elbow_R": [(0.0, (0, 0, 52)), (0.14, (0, 0, 60)), (0.28, (0, 0, 52)), (0.38, (0, 0, 52)), (0.50, (0, 0, 52))],
        "Hand_R": [(0.0, (-8, 0, 0)), (0.28, (-4, 0, 5)), (0.50, (-8, 0, 0))],
        "Arm_L": [(0.0, (-34, -16, -70)), (0.14, (-28, -10, -78)), (0.28, (-34, -16, -70)), (0.38, (-34, -16, -70)), (0.50, (-34, -16, -70))],
        "Elbow_L": [(0.0, (0, 0, -46)), (0.14, (0, 0, -54)), (0.28, (0, 0, -46)), (0.38, (0, 0, -46)), (0.50, (0, 0, -46))],
        "Veil_Back": [(0.0, (-6, 0, 10)), (0.14, (-10, 0, 2)), (0.28, (-6, 0, 10)), (0.38, (-6, 0, 10)), (0.50, (-6, 0, 10))],
        "Veil_L": [(0.0, (0, 0, 5)), (0.24, (0, 0, 10)), (0.50, (0, 0, 5))],
        "Veil_R": [(0.0, (0, 0, -5)), (0.24, (0, 0, -10)), (0.50, (0, 0, -5))],
    },

    # ---------- 4 new full-body clips (baked into BOTH GLBs) --------------------
    # run_stride: 0.64s seamless cyclic loop. 25 deg forward sprint lean, alt
    # high-knee stride + ankle push-off across Hips/Knee/Foot_L/R, double-freq
    # Hips bounce, trailing sword arm, pumping off-arm, streaming veil.
    	"run_stride": {
        "Hips": [(0.000000, (0, 0, 0)), (0.080000, (0, 0, -25)), (0.160000, (0, 0, 0)), (0.240000, (0, 0, 25)), (0.320000, (0, 0, 0)), (0.400000, (0, 0, -25)), (0.480000, (0, 0, 0)), (0.560000, (0, 0, 25)), (0.640000, (0, 0, 0))],
        "Hip_L": [(0.000000, (0, -10, 0)), (0.080000, (0, -10, 0)), (0.160000, (0, -10, 0)), (0.240000, (0, -10, 0)), (0.320000, (0, -10, 0)), (0.400000, (0, -10, 0)), (0.480000, (0, -10, 0)), (0.560000, (0, -10, 0)), (0.640000, (0, -10, 0))],
        "Hip_R": [(0.000000, (0, -12, 0)), (0.080000, (0, -12, 0)), (0.160000, (0, -12, 0)), (0.240000, (0, -12, 0)), (0.320000, (0, -12, 0)), (0.400000, (0, -12, 0)), (0.480000, (0, -12, 0)), (0.560000, (0, -12, 0)), (0.640000, (0, -12, 0))],
        "Knee_L": [(0.000000, (0, 18, 0)), (0.080000, (0, 40, 0)), (0.160000, (0, 8, 0)), (0.240000, (0, 18, 0)), (0.320000, (0, 40, 0)), (0.400000, (0, 8, 0)), (0.480000, (0, 18, 0)), (0.560000, (0, 40, 0)), (0.640000, (0, 18, 0))],
        "Knee_R": [(0.000000, (0, 20, 0)), (0.080000, (0, 8, 0)), (0.160000, (0, 40, 0)), (0.240000, (0, 20, 0)), (0.320000, (0, 8, 0)), (0.400000, (0, 40, 0)), (0.480000, (0, 20, 0)), (0.560000, (0, 8, 0)), (0.640000, (0, 20, 0))],
        "Foot_L": [(0.000000, (0, 0, 0)), (0.080000, (0, 0, -25)), (0.160000, (0, 0, 25)), (0.240000, (0, 0, -25)), (0.320000, (0, 0, 25)), (0.400000, (0, 0, -25)), (0.480000, (0, 0, 25)), (0.560000, (0, 0, -25)), (0.640000, (0, 0, 0))],
        "Foot_R": [(0.000000, (0, 0, 0)), (0.080000, (0, 0, 25)), (0.160000, (0, 0, -25)), (0.240000, (0, 0, 25)), (0.320000, (0, 0, -25)), (0.400000, (0, 0, 25)), (0.480000, (0, 0, -25)), (0.560000, (0, 0, 25)), (0.640000, (0, 0, 0))],
        "Spine": [(0.000000, (0, 0, -10)), (0.080000, (0, 0, -20)), (0.160000, (0, 0, 10)), (0.240000, (0, 0, -20)), (0.320000, (0, 0, 10)), (0.400000, (0, 0, -20)), (0.480000, (0, 0, 10)), (0.560000, (0, 0, -20)), (0.640000, (0, 0, -10))],
        "Chest": [(0.000000, (0, 0, -6)), (0.080000, (0, 0, -14)), (0.160000, (0, 0, 8)), (0.240000, (0, 0, -14)), (0.320000, (0, 0, 8)), (0.400000, (0, 0, -14)), (0.480000, (0, 0, 8)), (0.560000, (0, 0, -14)), (0.640000, (0, 0, -6))],
        "Head": [(0.000000, (0, 0, -8)), (0.080000, (0, 0, -16)), (0.160000, (0, 0, 6)), (0.240000, (0, 0, -16)), (0.320000, (0, 0, 6)), (0.400000, (0, 0, -16)), (0.480000, (0, 0, 6)), (0.560000, (0, 0, -16)), (0.640000, (0, 0, -8))],
        "Arm_R": [(0.000000, (0, 0, 74)), (0.160000, (20, 0, 90)), (0.320000, (0, 0, 74)), (0.480000, (20, 0, 90)), (0.640000, (0, 0, 74))],
        "Elbow_R": [(0.000000, (0, 0, 16)), (0.160000, (0, 0, 20)), (0.320000, (0, 0, 16)), (0.480000, (0, 0, 20)), (0.640000, (0, 0, 16))],
        "Hand_R": [(0.000000, (0, 0, 0)), (0.160000, (-6, 0, 4)), (0.320000, (0, 0, 0)), (0.480000, (-6, 0, 4)), (0.640000, (0, 0, 0))],
        "Arm_L": [(0.000000, (0, 0, -70)), (0.160000, (14, 0, -78)), (0.320000, (0, 0, -70)), (0.480000, (14, 0, -78)), (0.640000, (0, 0, -70))],
        "Elbow_L": [(0.000000, (0, 0, -14)), (0.160000, (0, 0, -20)), (0.320000, (0, 0, -14)), (0.480000, (0, 0, -20)), (0.640000, (0, 0, -14))],
        "Veil_Back": [(0.000000, (-6, 0, 0)), (0.160000, (-14, 0, 0)), (0.320000, (-6, 0, 0)), (0.480000, (-14, 0, 0)), (0.640000, (-6, 0, 0))],
        "Veil_L": [(0.000000, (0, 0, 4)), (0.320000, (0, 0, 12)), (0.640000, (0, 0, 4))],
        "Veil_R": [(0.000000, (0, 0, -4)), (0.320000, (0, 0, -12)), (0.640000, (0, 0, -4))],
    },
    # dash_lunge: 0.36s non-looping explosive low-hip anime dash. 35 deg forward
    # pitch, lead leg bent forward, rear leg extended straight back, blade tucked
    # low, veil horizontal behind.
    "dash_lunge": {
        "Hips": [(0.0, (0, 0, -12)), (0.10, (0, 0, -22)), (0.18, (0, 0, -35)), (0.26, (0, 0, -30)), (0.36, (0, 0, -18))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.10, (4, -12, 0)), (0.18, (6, -14, 0)), (0.26, (5, -13, 0)), (0.36, (3, -11, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.10, (-5, -12, 0)), (0.18, (-7, -12, 0)), (0.26, (-6, -12, 0)), (0.36, (-4, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.10, (0, 6, 0)), (0.18, (0, 12, 0)), (0.26, (0, 9, 0)), (0.36, (0, 4, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.10, (0, 2, 0)), (0.18, (0, -6, 0)), (0.26, (0, -3, 0)), (0.36, (0, 1, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.10, (0, 0, -8)), (0.18, (0, 0, -14)), (0.26, (0, 0, -10)), (0.36, (0, 0, -4))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.10, (0, 0, 10)), (0.18, (0, 0, 18)), (0.26, (0, 0, 14)), (0.36, (0, 0, 8))],
        "Spine": [(0.0, (6, 0, -12)), (0.10, (10, 0, -22)), (0.18, (16, 0, -35)), (0.26, (14, 0, -30)), (0.36, (8, 0, -18))],
        "Chest": [(0.0, (4, -8, -6)), (0.10, (8, -14, -12)), (0.18, (12, -18, -20)), (0.26, (10, -14, -16)), (0.36, (6, -8, -10))],
        "Head": [(0.0, (-2, 4, -4)), (0.10, (-4, 8, -10)), (0.18, (-6, 12, -18)), (0.26, (-5, 10, -14)), (0.36, (-3, 6, -8))],
        "Arm_R": [(0.0, (0, 0, 74)), (0.10, (-10, 0, 50)), (0.18, (-24, 0, 20)), (0.26, (-18, 0, 30)), (0.36, (-10, 0, 44))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.10, (0, 0, 4)), (0.18, (0, 0, -10)), (0.26, (0, 0, -6)), (0.36, (0, 0, 2))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.10, (-8, 0, -6)), (0.18, (-12, 0, -8)), (0.26, (-8, 0, -6)), (0.36, (-4, 0, -2))],
        "Arm_L": [(0.0, (0, 0, -70)), (0.10, (6, 0, -80)), (0.18, (12, 0, -90)), (0.26, (10, 0, -84)), (0.36, (6, 0, -74))],
        "Elbow_L": [(0.0, (0, 0, -14)), (0.10, (0, 0, -20)), (0.18, (0, 0, -28)), (0.26, (0, 0, -24)), (0.36, (0, 0, -18))],
        "Veil_Back": [(0.0, (-4, 0, 6)), (0.10, (-6, 0, 18)), (0.18, (-8, 0, 30)), (0.26, (-6, 0, 22)), (0.36, (-4, 0, 12))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.10, (0, 0, 8)), (0.18, (0, 0, 12)), (0.26, (0, 0, 10)), (0.36, (0, 0, 6))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.10, (0, 0, -8)), (0.18, (0, 0, -12)), (0.26, (0, 0, -10)), (0.36, (0, 0, -6))],
    },
    # hit_recoil: 0.38s non-looping snappy 0.06-0.10s knockback jolt on Hips/
    # Spine/Head, knees buckling to catch balance, arms thrown wide, recovering
    # toward guard.
    "hit_recoil": {
        "Hips": [(0.0, (0, 0, 0)), (0.06, (0, 0, 6)), (0.10, (0, 0, 12)), (0.16, (0, 0, 6)), (0.24, (0, 0, 0)), (0.38, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.06, (6, -12, 0)), (0.10, (10, -14, 0)), (0.16, (6, -12, 0)), (0.24, (3, -11, 0)), (0.38, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.06, (-7, -14, 0)), (0.10, (-11, -16, 0)), (0.16, (-7, -14, 0)), (0.24, (-4, -13, 0)), (0.38, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.06, (0, 8, 0)), (0.10, (0, 16, 0)), (0.16, (0, 10, 0)), (0.24, (0, 4, 0)), (0.38, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.06, (0, 10, 0)), (0.10, (0, 18, 0)), (0.16, (0, 12, 0)), (0.24, (0, 6, 0)), (0.38, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.06, (0, 0, 0)), (0.10, (0, 0, 0)), (0.16, (0, 0, 0)), (0.24, (0, 0, 0)), (0.38, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.06, (0, 0, 0)), (0.10, (0, 0, 0)), (0.16, (0, 0, 0)), (0.24, (0, 0, 0)), (0.38, (0, 0, 0))],
        "Spine": [(0.0, (4, 0, 0)), (0.06, (16, 0, -12)), (0.10, (24, 0, -20)), (0.16, (12, 0, -10)), (0.24, (4, 0, 0)), (0.38, (3, 0, 0))],
        "Chest": [(0.0, (0, 0, 0)), (0.06, (10, 0, -8)), (0.10, (16, 0, -14)), (0.16, (8, 0, -6)), (0.24, (2, 0, 0)), (0.38, (0, 0, 0))],
        "Head": [(0.0, (-2, 4, 0)), (0.06, (-6, 8, -8)), (0.10, (-10, 12, -14)), (0.16, (-6, 6, -6)), (0.24, (-2, 2, -2)), (0.38, (-2, 4, 0))],
        "Arm_R": [(0.0, (0, 0, 74)), (0.06, (40, 30, 110)), (0.10, (70, 40, 140)), (0.16, (40, 20, 110)), (0.24, (10, 4, 80)), (0.38, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.06, (0, 0, 40)), (0.10, (0, 0, 60)), (0.16, (0, 0, 40)), (0.24, (0, 0, 20)), (0.38, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.06, (20, 10, 6)), (0.10, (30, 16, 12)), (0.16, (20, 10, 8)), (0.24, (6, 2, 2)), (0.38, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -70)), (0.06, (-40, -30, -100)), (0.10, (-70, -40, -130)), (0.16, (-40, -20, -100)), (0.24, (-10, -4, -78)), (0.38, (0, 0, -70))],
        "Elbow_L": [(0.0, (0, 0, -14)), (0.06, (0, 0, -40)), (0.10, (0, 0, -60)), (0.16, (0, 0, -40)), (0.24, (0, 0, -20)), (0.38, (0, 0, -14))],
        "Veil_Back": [(0.0, (-4, 0, 0)), (0.06, (-10, 0, 0)), (0.10, (-16, 0, 0)), (0.30, (-10, 0, 0)), (0.38, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.10, (0, 0, 10)), (0.30, (0, 0, 6)), (0.38, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.10, (0, 0, -10)), (0.30, (0, 0, -6)), (0.38, (0, 0, -4))],
    },
    # ko_collapse: 0.85s non-looping stagger -> drop to both knees (Hips descend,
    # Knee_L/R fold) -> slumped forward torso, bowed head, dropped weapon arm,
    # draped cloak.
    "ko_collapse": {
        "Hips": [(0.0, (0, 0, 0)), (0.10, (0, 0, -6)), (0.22, (0, 0, 4)), (0.34, (0, 0, 8)), (0.48, (0, 0, 0)), (0.64, (0, 0, 0)), (0.85, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.10, (6, -12, 0)), (0.22, (4, -12, 0)), (0.34, (3, -12, 0)), (0.48, (2, -12, 0)), (0.64, (2, -12, 0)), (0.85, (2, -12, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.10, (-7, -14, 0)), (0.22, (-5, -14, 0)), (0.34, (-4, -14, 0)), (0.48, (-3, -14, 0)), (0.64, (-3, -14, 0)), (0.85, (-3, -14, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.10, (0, 6, 0)), (0.22, (0, 12, 0)), (0.34, (0, 18, 0)), (0.48, (0, 26, 0)), (0.64, (0, 28, 0)), (0.85, (0, 28, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.10, (0, 8, 0)), (0.22, (0, 14, 0)), (0.34, (0, 20, 0)), (0.48, (0, 28, 0)), (0.64, (0, 30, 0)), (0.85, (0, 30, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.10, (0, 0, 0)), (0.22, (0, 0, 0)), (0.34, (0, 0, 0)), (0.48, (0, 0, 0)), (0.64, (0, 0, 0)), (0.85, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.10, (0, 0, 0)), (0.22, (0, 0, 0)), (0.34, (0, 0, 0)), (0.48, (0, 0, 0)), (0.64, (0, 0, 0)), (0.85, (0, 0, 0))],
        "Spine": [(0.0, (3, 0, 0)), (0.10, (10, 0, -8)), (0.22, (18, 0, -16)), (0.34, (22, 0, -22)), (0.48, (20, 0, -20)), (0.64, (16, 0, -16)), (0.85, (12, 0, -12))],
        "Chest": [(0.0, (0, 0, 0)), (0.10, (6, 0, -6)), (0.22, (12, 0, -12)), (0.34, (14, 0, -16)), (0.48, (12, 0, -14)), (0.64, (10, 0, -10)), (0.85, (8, 0, -8))],
        "Head": [(0.0, (-2, 6, 0)), (0.10, (-4, 4, -6)), (0.22, (-8, 0, -12)), (0.34, (-12, -6, -16)), (0.48, (-12, -8, -14)), (0.64, (-10, -6, -10)), (0.85, (-8, -4, -8))],
        "Arm_R": [(0.0, (0, 0, 74)), (0.10, (10, 20, 90)), (0.22, (20, 40, 100)), (0.34, (30, 50, 108)), (0.48, (28, 46, 104)), (0.64, (20, 32, 92)), (0.85, (10, 16, 80))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.10, (0, 0, 30)), (0.22, (0, 0, 46)), (0.34, (0, 0, 60)), (0.48, (0, 0, 56)), (0.64, (0, 0, 42)), (0.85, (0, 0, 26))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.10, (8, 4, 4)), (0.22, (12, 8, 8)), (0.34, (16, 12, 12)), (0.48, (14, 10, 10)), (0.64, (10, 6, 6)), (0.85, (6, 2, 2))],
        "Arm_L": [(0.0, (0, 0, -70)), (0.10, (-10, -20, -80)), (0.22, (-20, -40, -90)), (0.34, (-30, -50, -98)), (0.48, (-28, -46, -94)), (0.64, (-20, -32, -82)), (0.85, (-10, -16, -70))],
        "Elbow_L": [(0.0, (0, 0, -14)), (0.10, (0, 0, -30)), (0.22, (0, 0, -46)), (0.34, (0, 0, -60)), (0.48, (0, 0, -56)), (0.64, (0, 0, -42)), (0.85, (0, 0, -26))],
        "Veil_Back": [(0.0, (-4, 0, 0)), (0.10, (-8, 0, 4)), (0.22, (-12, 0, 8)), (0.48, (-16, 0, 12)), (0.85, (-16, 0, 12))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.10, (0, 0, 8)), (0.22, (0, 0, 12)), (0.48, (0, 0, 16)), (0.85, (0, 0, 16))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.10, (0, 0, -8)), (0.22, (0, 0, -12)), (0.48, (0, 0, -16)), (0.85, (0, 0, -16))],
    },

    # ---------- 4 signature dark-anime combat clips (BOTH GLBs) -----------------
    # feint_snap: 0.36s. 0.00->0.10 fake-out shoulder twitch to the left, a
    # 0.10->0.22 reverse-grip cross-cut to the right with a crisp cape whip,
    # 0.22->0.36 recovery. Half-Swipe Feint Breaks.
    "feint_snap": {
        "Hips": [(0.0, (0, 0, 0)), (0.10, (0, 0, 6)), (0.22, (0, 0, -14)), (0.30, (0, 0, -6)), (0.36, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.10, (4, -12, 0)), (0.22, (10, -16, 0)), (0.30, (5, -13, 0)), (0.36, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.10, (-5, -14, 0)), (0.22, (-12, -17, 0)), (0.30, (-6, -14, 0)), (0.36, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.10, (0, 10, 0)), (0.22, (0, 24, 0)), (0.30, (0, 12, 0)), (0.36, (0, 4, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.10, (0, 14, 0)), (0.22, (0, 28, 0)), (0.30, (0, 14, 0)), (0.36, (0, 6, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.10, (0, 0, -4)), (0.22, (0, 0, 10)), (0.30, (0, 0, 4)), (0.36, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.10, (0, 0, 4)), (0.22, (0, 0, -12)), (0.30, (0, 0, -5)), (0.36, (0, 0, 0))],
        "Spine": [(0.0, (3, 0, 0)), (0.10, (6, 26, -12)), (0.22, (8, -30, 14)), (0.30, (5, -10, 5)), (0.36, (3, 0, 0))],
        "Chest": [(0.0, (0, 0, 0)), (0.10, (2, 34, -10)), (0.22, (4, -38, 12)), (0.30, (2, -12, 4)), (0.36, (0, 0, 0))],
        "Head": [(0.0, (-2, 0, 0)), (0.10, (0, 20, 4)), (0.22, (-4, -24, -6)), (0.30, (-2, -6, 0)), (0.36, (-2, 0, 0))],
        "Arm_R": [(0.0, (0, 0, 74)), (0.10, (18, 48, 104)), (0.22, (-30, -86, 26)),
                  (0.30, (-8, -24, 52)), (0.36, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.10, (0, 0, 48)), (0.22, (0, 0, -4)),
                    (0.30, (0, 0, 10)), (0.36, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.10, (-22, 0, 16)), (0.22, (26, 0, -20)),
                   (0.30, (8, 0, -4)), (0.36, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -70)), (0.10, (-6, 0, -96)), (0.22, (10, 0, -38)),
                  (0.30, (4, 0, -58)), (0.36, (0, 0, -70))],
        "Elbow_L": [(0.0, (0, 0, -14)), (0.10, (0, 0, -34)), (0.22, (0, 0, -8)),
                    (0.30, (0, 0, -18)), (0.36, (0, 0, -14))],
        "Veil_Back": [(0.0, (-4, 0, 0)), (0.10, (-6, 0, 14)), (0.22, (-14, 0, -32)),
                      (0.30, (-6, 0, -10)), (0.36, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.10, (0, 0, -10)), (0.22, (0, 0, 24)),
                   (0.30, (0, 0, 8)), (0.36, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.10, (0, 0, 8)), (0.22, (0, 0, -26)),
                   (0.30, (0, 0, -10)), (0.36, (0, 0, -4))],
    },
    # cleave_arc: 0.64s. 0.00->0.16 deep coiled two-handed draw-back, a
    # 0.16->0.32 explosive 220-degree horizontal crescent sweep with full torso
    # torque and a grounded wide stance, 0.32->0.64 ink-anime follow-through hold
    # and cape flare. 50-Mana Resonance Cleave / 3-hit finishers.
    "cleave_arc": {
        "Hips": [(0.0, (0, 0, 0)), (0.16, (0, 0, 10)), (0.32, (0, 0, -22)), (0.44, (0, 0, -18)), (0.54, (0, 0, -8)), (0.64, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.16, (8, -18, 0)), (0.32, (16, -24, 0)), (0.44, (14, -22, 0)), (0.54, (6, -14, 0)), (0.64, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.16, (-9, -16, 0)), (0.32, (-18, -22, 0)), (0.44, (-16, -20, 0)), (0.54, (-7, -15, 0)), (0.64, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.16, (0, 30, 0)), (0.32, (0, 34, 0)), (0.44, (0, 30, 0)), (0.54, (0, 12, 0)), (0.64, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.16, (0, 36, 0)), (0.32, (0, 40, 0)), (0.44, (0, 36, 0)), (0.54, (0, 14, 0)), (0.64, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.16, (0, 0, -10)), (0.32, (0, 0, 16)), (0.44, (0, 0, 12)), (0.54, (0, 0, 4)), (0.64, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.16, (0, 0, 10)), (0.32, (0, 0, -18)), (0.44, (0, 0, -14)), (0.54, (0, 0, -5)), (0.64, (0, 0, 0))],
        "Spine": [(0.0, (3, 0, 0)), (0.16, (14, 62, -18)), (0.32, (6, -64, 26)),
                  (0.44, (4, -48, 18)), (0.54, (4, -16, 6)), (0.64, (3, 0, 0))],
        "Chest": [(0.0, (0, 0, 0)), (0.16, (6, 54, -8)), (0.32, (-4, -58, 10)),
                  (0.44, (-2, -42, 8)), (0.54, (0, -14, 2)), (0.64, (0, 0, 0))],
        "Head": [(0.0, (-2, 0, 0)), (0.16, (2, 30, 6)), (0.32, (-6, -34, -8)),
                 (0.44, (-4, -24, -4)), (0.54, (-3, -8, 0)), (0.64, (-2, 0, 0))],
        "Arm_R": [(0.0, (0, 0, 74)), (0.16, (34, 84, 118)), (0.32, (-46, -92, 34)),
                  (0.44, (-30, -70, 48)), (0.54, (-8, -20, 66)), (0.64, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.16, (0, 0, 62)), (0.32, (0, 0, 8)),
                    (0.44, (0, 0, 18)), (0.54, (0, 0, 18)), (0.64, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.16, (-34, 0, 20)), (0.32, (30, 0, -24)),
                   (0.44, (18, 0, -14)), (0.54, (4, 0, -2)), (0.64, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -70)), (0.16, (-30, -58, -34)), (0.32, (24, 52, -92)),
                  (0.44, (16, 34, -84)), (0.54, (4, 8, -74)), (0.64, (0, 0, -70))],
        "Elbow_L": [(0.0, (0, 0, -14)), (0.16, (0, 0, -58)), (0.32, (0, 0, -24)),
                    (0.44, (0, 0, -28)), (0.54, (0, 0, -18)), (0.64, (0, 0, -14))],
        "Veil_Back": [(0.0, (-4, 0, 0)), (0.16, (-8, 0, 26)), (0.32, (-18, 0, -40)),
                      (0.44, (-16, 0, -30)), (0.54, (-8, 0, -8)), (0.64, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.16, (0, 0, 16)), (0.32, (0, 0, -18)),
                   (0.44, (0, 0, 26)), (0.54, (0, 0, 12)), (0.64, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.16, (0, 0, -14)), (0.32, (0, 0, 22)),
                   (0.44, (0, 0, -24)), (0.54, (0, 0, -12)), (0.64, (0, 0, -4))],
    },
    # air_slam: 0.56s. 0.00->0.16 airborne tucked somersault and overhead hoist,
    # 0.16->0.32 violent vertical plunge driving the blade to the ground into a
    # crouched crater landing, 0.32->0.56 heavy rebound rise. Air Meteor Dive Slam.
    "air_slam": {
        "Hips": [(0.0, (0, 0, 0)), (0.16, (0, 0, -16)), (0.32, (0, 0, 22)), (0.40, (0, 0, 18)), (0.48, (0, 0, 8)), (0.56, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.16, (40, -24, 0)), (0.32, (24, -20, 0)), (0.40, (18, -18, 0)), (0.48, (8, -13, 0)), (0.56, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.16, (-42, -24, 0)), (0.32, (-26, -20, 0)), (0.40, (-20, -18, 0)), (0.48, (-9, -14, 0)), (0.56, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.16, (0, 68, 0)), (0.32, (0, 46, 0)), (0.40, (0, 38, 0)), (0.48, (0, 16, 0)), (0.56, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.16, (0, 72, 0)), (0.32, (0, 50, 0)), (0.40, (0, 42, 0)), (0.48, (0, 18, 0)), (0.56, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.16, (0, 0, 26)), (0.32, (0, 0, -10)), (0.40, (0, 0, -6)), (0.48, (0, 0, -2)), (0.56, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.16, (0, 0, 24)), (0.32, (0, 0, -8)), (0.40, (0, 0, -5)), (0.48, (0, 0, -2)), (0.56, (0, 0, 0))],
        "Spine": [(0.0, (3, 0, 0)), (0.16, (-26, 0, -14)), (0.32, (42, 0, 10)),
                  (0.40, (34, 0, 8)), (0.48, (12, 0, 3)), (0.56, (3, 0, 0))],
        "Chest": [(0.0, (0, 0, 0)), (0.16, (-20, 0, -8)), (0.32, (30, 0, 6)),
                  (0.40, (24, 0, 4)), (0.48, (8, 0, 1)), (0.56, (0, 0, 0))],
        "Head": [(0.0, (-2, 0, 0)), (0.16, (-18, 0, -6)), (0.32, (22, 0, 4)),
                 (0.40, (18, 0, 3)), (0.48, (6, 0, 0)), (0.56, (-2, 0, 0))],
        "Arm_R": [(0.0, (0, 0, 74)), (0.16, (-152, 0, 16)), (0.32, (84, 0, 72)),
                  (0.40, (76, 0, 74)), (0.48, (30, 0, 74)), (0.56, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.16, (0, 0, -10)), (0.32, (0, 0, 40)),
                    (0.40, (0, 0, 34)), (0.48, (0, 0, 22)), (0.56, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.16, (-30, 0, 6)), (0.32, (32, 0, 0)),
                   (0.40, (26, 0, 0)), (0.48, (8, 0, 0)), (0.56, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -70)), (0.16, (-146, 0, -20)), (0.32, (80, 0, -58)),
                  (0.40, (70, 0, -62)), (0.48, (26, 0, -66)), (0.56, (0, 0, -70))],
        "Elbow_L": [(0.0, (0, 0, -14)), (0.16, (0, 0, 8)), (0.32, (0, 0, -38)),
                    (0.40, (0, 0, -32)), (0.48, (0, 0, -20)), (0.56, (0, 0, -14))],
        "Veil_Back": [(0.0, (-4, 0, 0)), (0.16, (18, 0, 0)), (0.32, (-46, 0, 6)),
                      (0.40, (-38, 0, 4)), (0.48, (-14, 0, 2)), (0.56, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.16, (0, 0, -14)), (0.32, (0, 0, 24)),
                   (0.40, (0, 0, 18)), (0.48, (0, 0, 10)), (0.56, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.16, (0, 0, 12)), (0.32, (0, 0, -26)),
                   (0.40, (0, 0, -20)), (0.48, (0, 0, -10)), (0.56, (0, 0, -4))],
    },
    # awaken_roar: 0.68s. 0.00->0.18 crouched power gather, 0.18->0.48 snap into a
    # commanding upright Eclipse stance with the blade raised skyward and all three
    # veil panels flaring wide, 0.48->0.68 settle to combat ready.
    # 100-Mana Eclipse Awakening / boss phase escalation.
    "awaken_roar": {
        "Hips": [(0.0, (0, 0, 0)), (0.18, (0, 0, 14)), (0.36, (0, 0, -6)), (0.48, (0, 0, -8)), (0.58, (0, 0, -6)), (0.68, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.18, (16, -22, 0)), (0.36, (6, -14, 0)), (0.48, (4, -12, 0)), (0.58, (4, -12, 0)), (0.68, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.18, (-18, -24, 0)), (0.36, (-8, -15, 0)), (0.48, (-6, -13, 0)), (0.58, (-6, -13, 0)), (0.68, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.18, (0, 44, 0)), (0.36, (0, 16, 0)), (0.48, (0, 10, 0)), (0.58, (0, 10, 0)), (0.68, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.18, (0, 48, 0)), (0.36, (0, 18, 0)), (0.48, (0, 12, 0)), (0.58, (0, 12, 0)), (0.68, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.18, (0, 0, -6)), (0.36, (0, 0, 2)), (0.48, (0, 0, 4)), (0.58, (0, 0, 4)), (0.68, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.18, (0, 0, 6)), (0.36, (0, 0, -2)), (0.48, (0, 0, -4)), (0.58, (0, 0, -4)), (0.68, (0, 0, 0))],
        "Spine": [(0.0, (3, 0, 0)), (0.18, (32, 0, 10)), (0.36, (-10, 0, -4)),
                  (0.48, (-16, 0, -2)), (0.58, (-12, 0, -1)), (0.68, (3, 0, 0))],
        "Chest": [(0.0, (0, 0, 0)), (0.18, (22, 0, 6)), (0.36, (-10, 0, -2)),
                  (0.48, (-14, 0, 0)), (0.58, (-10, 0, 0)), (0.68, (0, 0, 0))],
        "Head": [(0.0, (-2, 0, 0)), (0.18, (20, 0, 4)), (0.36, (-12, 0, -2)),
                 (0.48, (-18, 0, 0)), (0.58, (-14, 0, 0)), (0.68, (-2, 0, 0))],
        "Arm_R": [(0.0, (0, 0, 74)), (0.18, (26, 0, 40)), (0.36, (-120, 0, 26)),
                  (0.48, (-164, 0, 14)), (0.58, (-158, 0, 16)), (0.68, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 16)), (0.18, (0, 0, 44)), (0.36, (0, 0, -4)),
                    (0.48, (0, 0, -8)), (0.58, (0, 0, -6)), (0.68, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.18, (18, 0, -6)), (0.36, (-24, 0, 4)),
                   (0.48, (-30, 0, 6)), (0.58, (-26, 0, 5)), (0.68, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -70)), (0.18, (-14, 0, -44)), (0.36, (-26, 0, -96)),
                  (0.48, (-34, 0, -112)), (0.58, (-30, 0, -108)), (0.68, (0, 0, -70))],
        "Elbow_L": [(0.0, (0, 0, -14)), (0.18, (0, 0, -46)), (0.36, (0, 0, -26)),
                    (0.48, (0, 0, -20)), (0.58, (0, 0, -22)), (0.68, (0, 0, -14))],
        "Veil_Back": [(0.0, (-4, 0, 0)), (0.18, (6, 0, 0)), (0.36, (-16, 0, 0)),
                      (0.48, (-26, 0, 0)), (0.58, (-22, 0, 0)), (0.68, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.18, (0, 0, -6)), (0.36, (0, 0, 28)),
                   (0.48, (0, 0, 42)), (0.58, (0, 0, 38)), (0.68, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.18, (0, 0, 6)), (0.36, (0, 0, -30)),
                   (0.48, (0, 0, -44)), (0.58, (0, 0, -40)), (0.68, (0, 0, -4))],
    },
}


def euler_to_quat(deg):
    x, y, z = (math.radians(a) for a in deg)
    cx, sx = math.cos(x * 0.5), math.sin(x * 0.5)
    cy, sy = math.cos(y * 0.5), math.sin(y * 0.5)
    cz, sz = math.cos(z * 0.5), math.sin(z * 0.5)
    return (
        sx * cy * cz + cx * sy * sz,
        cx * sy * cz - sx * cy * sz,
        cx * cy * sz + sx * sy * cz,
        cx * cy * cz - sx * sy * sz,
    )


# ---------------------------------------------------------------------------
#  Hero punch clips. Posed by where each fist should be (model space, facing -Z)
#  rather than by hand-typed angles: a two-bone solve turns that into rotations.
#  Keys sit on 1/12 s so the stepped playback shows exactly these drawings.
# ---------------------------------------------------------------------------
def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
            aw * bw - ax * bx - ay * by - az * bz)


def qinv(q):
    return (-q[0], -q[1], -q[2], q[3])


def qrot(q, v):
    out = qmul(qmul(q, (v[0], v[1], v[2], 0.0)), qinv(q))
    return (out[0], out[1], out[2])


def qarc(a, b):
    """Shortest rotation taking direction a onto direction b."""
    a, b = vnorm(a), vnorm(b)
    c = vcross(a, b)
    w = 1.0 + a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
    n = math.sqrt(c[0] ** 2 + c[1] ** 2 + c[2] ** 2 + w * w) or 1.0
    return (c[0] / n, c[1] / n, c[2] / n, w / n)


def joint_pos(name):
    return JOINTS[JIDX[name]][2]


def solve_arm(side, fist, pole, chain):
    """Local rotations for Arm/Elbow so the fist centre lands on `fist`.
    `chain` is the world rotation of the chest (the arm's parent)."""
    shoulder = joint_pos("Arm_" + side)
    chest = joint_pos("Chest")
    hips = joint_pos("Hips")
    root_off = qrot(chain, vsub(shoulder, chest))
    start = vadd(chest, root_off)
    upper = 0.32
    lower = 0.32 + 0.06
    to = vsub(fist, start)
    dist = max(0.08, min(vlen(to), upper + lower - 0.002))
    axis = vnorm(to)
    along = (upper * upper - lower * lower + dist * dist) / (2.0 * dist)
    out = math.sqrt(max(0.0, upper * upper - along * along))
    bend = vsub(pole, vmul(axis, pole[0] * axis[0] + pole[1] * axis[1] + pole[2] * axis[2]))
    elbow = vadd(vadd(start, vmul(axis, along)), vmul(vnorm(bend), out))
    rest = (1.0 if side == "L" else -1.0, 0.0, 0.0)
    arm_world = qarc(rest, vsub(elbow, start))
    fore_world = qmul(qarc(qrot(arm_world, rest), vsub(vadd(start, vmul(axis, dist)), elbow)), arm_world)
    return qmul(qinv(chain), arm_world), qmul(qinv(arm_world), fore_world)


# Legs and torso of a boxing stance; `twist` turns the chest (+ = left shoulder back).
def punch_pose(left, right, twist=0.0, lean=-8.0, sink=0.0):
    pose = {
        "Hips": (0.0, twist * 0.3, 0.0),
        "Spine": (lean * 0.6, twist * 0.3, 0.0),
        "Chest": (lean * 0.4, twist * 0.4, 0.0),
        "Head": (-lean * 0.7, -twist * 0.8, 0.0),
        "Hip_L": (22.0 + sink, 0.0, -5.0), "Knee_L": (-24.0 - sink, 0.0, 0.0), "Foot_L": (2.0, 0.0, 3.0),
        "Hip_R": (-14.0 + sink, 0.0, 5.0), "Knee_R": (-18.0 - sink, 0.0, 0.0), "Foot_R": (32.0, 0.0, -3.0),
        "Hand_L": (0.0, 0.0, 0.0), "Hand_R": (0.0, 0.0, 0.0),
    }
    chain = (0.0, 0.0, 0.0, 1.0)
    for bone in ("Hips", "Spine", "Chest"):
        chain = qmul(chain, euler_to_quat(pose[bone]))
    for side, target in (("L", left), ("R", right)):
        sx = 1.0 if side == "L" else -1.0
        arm, elbow = solve_arm(side, target, (sx * 0.8, -1.0, 0.15), chain)
        pose["Arm_" + side] = arm
        pose["Elbow_" + side] = elbow
    return pose


def punch_clips():
    step = 1.0 / 12.0
    # Boxing guard in third person. First person has its own, held further out so
    # the fists frame the view and only the shoulders sit near the lens.
    guard_l, guard_r = (0.17, 1.49, -0.40), (-0.16, 1.46, -0.33)
    guard = punch_pose(guard_l, guard_r)
    fpp_guard = punch_pose((0.22, 1.47, -0.57), (-0.22, 1.45, -0.53))
    fpp_breathe = punch_pose((0.22, 1.455, -0.56), (-0.22, 1.435, -0.52), sink=2.0)
    breathe = punch_pose((0.17, 1.485, -0.39), (-0.16, 1.455, -0.32), sink=2.0)
    jab_load = punch_pose((0.21, 1.47, -0.24), guard_r, twist=10.0, sink=3.0)
    jab_hit = punch_pose((0.04, 1.55, -0.80), (-0.15, 1.46, -0.28), twist=-22.0, lean=-12.0)
    cross_load = punch_pose(guard_l, (-0.30, 1.42, -0.06), twist=-24.0, sink=6.0)
    cross_hit = punch_pose((0.19, 1.46, -0.26), (0.00, 1.55, -0.82), twist=34.0, lean=-18.0, sink=8.0)
    hook_load = punch_pose(guard_l, (-0.52, 1.44, -0.04), twist=-34.0, sink=10.0)
    hook_hit = punch_pose((0.18, 1.45, -0.24), (0.20, 1.55, -0.50), twist=38.0, lean=-12.0, sink=6.0)
    upper_load = punch_pose(guard_l, (-0.22, 1.04, -0.22), twist=-16.0, lean=-20.0, sink=18.0)
    upper_hit = punch_pose((0.18, 1.44, -0.26), (-0.03, 1.82, -0.56), twist=24.0, lean=2.0)

    def clip(*keys):
        bones = keys[0][1].keys()
        return {b: [(frame * step, pose[b]) for frame, pose in keys] for b in bones}

    # First-person punches: the same timing, wound up in front of the eye so the
    # arm never drops behind the lens.
    f_l, f_r = (0.22, 1.47, -0.57), (-0.22, 1.45, -0.53)
    f_jab_load = punch_pose((0.25, 1.47, -0.46), f_r, twist=4.0, sink=2.0)
    f_jab_hit = punch_pose((0.05, 1.55, -0.82), f_r, twist=-10.0, lean=-10.0)
    f_cross_load = punch_pose(f_l, (-0.30, 1.43, -0.42), twist=-8.0, sink=3.0)
    f_cross_hit = punch_pose(f_l, (-0.01, 1.55, -0.84), twist=16.0, lean=-12.0, sink=3.0)
    f_hook_load = punch_pose(f_l, (-0.50, 1.46, -0.40), twist=-10.0, sink=4.0)
    f_hook_hit = punch_pose(f_l, (0.16, 1.55, -0.60), twist=18.0, lean=-10.0, sink=3.0)
    f_upper_load = punch_pose(f_l, (-0.24, 1.24, -0.48), twist=-6.0, lean=-14.0, sink=8.0)
    f_upper_hit = punch_pose(f_l, (-0.03, 1.80, -0.60), twist=10.0, lean=0.0)

    # Anticipation held for a step, then one snap to full extension, held, recover.
    def strikes(suffix, home, poses):
        jab_l0, jab_h, cross_l, cross_h, hook_l, hook_h, up_l, up_h = poses
        return {
            "jab_l" + suffix: clip((0, jab_l0), (1, jab_h), (3, jab_h), (5, home)),
            "cross_r" + suffix: clip((0, cross_l), (1, cross_h), (3, cross_h), (5, home)),
            "hook_heavy" + suffix: clip((0, hook_l), (2, hook_l), (3, hook_h), (5, hook_h), (8, home)),
            "uppercut_launch" + suffix: clip((0, up_l), (2, up_l), (3, up_h), (5, up_h), (8, home)),
        }

    out = {
        "fist_idle": clip((0, guard), (6, breathe), (12, guard)),
        "fist_idle_fpp": clip((0, fpp_guard), (6, fpp_breathe), (12, fpp_guard)),
    }
    out.update(strikes("", guard, (jab_load, jab_hit, cross_load, cross_hit, hook_load, hook_hit, upper_load, upper_hit)))
    out.update(strikes("_fpp", fpp_guard, (f_jab_load, f_jab_hit, f_cross_load, f_cross_hit, f_hook_load, f_hook_hit, f_upper_load, f_upper_hit)))
    return out


def clips_for(style):
    out = dict(ANIMS)
    if style == "HERO":
        out.update(punch_clips())
    return out


# ---------------------------------------------------------------------------
#  glTF/GLB writer
# ---------------------------------------------------------------------------
class Glb:
    def __init__(self):
        self.blob = bytearray()
        self.views = []
        self.accessors = []

    def view(self, raw, target=None):
        while len(self.blob) % 4:
            self.blob.append(0)
        off = len(self.blob)
        self.blob += raw
        v = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
        if target:
            v["target"] = target
        self.views.append(v)
        return len(self.views) - 1

    def accessor(self, raw, ctype, count, atype, target=None, minmax=None, normalized=False):
        vid = self.view(raw, target)
        a = {"bufferView": vid, "componentType": ctype, "count": count, "type": atype}
        if minmax:
            a["min"], a["max"] = minmax
        if normalized:
            a["normalized"] = True
        self.accessors.append(a)
        return len(self.accessors) - 1


FLOAT, USHORT, UINT = 5126, 5123, 5125


def halo_rest_center(parts):
    """Ring centre of the Hero's floating halo, MEASURED from the geometry.

    Never a hardcoded offset: the halo is an ellipse, and the bone must sit
    exactly on its spin axis or the accessory overlay wobbles off-centre.
    """
    for _mat, part in parts:
        if part.name != HERO_HALO_PART or not part.pos:
            continue
        xs = [p[0] for p in part.pos]
        ys = [p[1] for p in part.pos]
        zs = [p[2] for p in part.pos]
        return (round((min(xs) + max(xs)) * 0.5, 6),
                round((min(ys) + max(ys)) * 0.5, 6),
                round((min(zs) + max(zs)) * 0.5, 6))
    return None


def joints_for(style, parts):
    """21 bones for every silhouette; the Hero adds a 22nd 'Halo' bone under
    'Head'. Boss GLBs stay at exactly 21 bones."""
    joints = list(JOINTS)
    if style == "HERO":
        center = halo_rest_center(parts)
        if center is not None:
            joints.append((HERO_HALO_BONE, HERO_HALO_BONE_PARENT, center))
    return joints


def assert_halo_weighting(parts, joint_list):
    """Build-time proof: every halo-ring vertex rides the Halo bone alone.

    Godot's glTF importer reorders joints into hierarchy order, so the imported
    skin is not a usable oracle. The authored data is.
    """
    if len(joint_list) <= JIDX[HERO_HALO_BONE]:
        raise AssertionError("HERO built without the %s bone" % HERO_HALO_BONE)
    halo_id = JIDX[HERO_HALO_BONE]
    seen = 0
    for _mat, part in parts:
        if part.name != HERO_HALO_PART:
            continue
        for w in part.weights:
            seen += 1
            if len(w) != 1 or w[0][0] != halo_id or abs(w[0][1] - 1.0) > 1e-9:
                raise AssertionError(
                    "%s vertex is not 100%% weighted to %s: %r"
                    % (HERO_HALO_PART, HERO_HALO_BONE, w))
    if seen == 0:
        raise AssertionError("%s mesh missing from the HERO build" % HERO_HALO_PART)
    print("halo weighting: %d verts 100%% on '%s' (bone index %d)"
          % (seen, HERO_HALO_BONE, halo_id))


def build_glb(path, parts, style, grease_pens_map, joint_list=None):
    if joint_list is None:
        joint_list = JOINTS
    g = Glb()
    materials = [{
        "name": INK_MATERIAL,
        "pbrMetallicRoughness": {"baseColorFactor": [1.0, 1.0, 1.0, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.85},
        "alphaMode": "OPAQUE",
        "doubleSided": False,
    }]
    mesh_defs = []
    all_colors = []
    merged = {}   # node name -> vertex streams, in first-seen order

    for mat_name, part in parts:
        part.finish_normals()
        _rgb, rule = PAL[part.mat.lower()]
        pens = grease_pens_map.get(part.mat.lower()) if isinstance(grease_pens_map, dict) else []
        pens = pens if pens is not None else []
        if part.vcol is not None:
            colors = npr_vertex_colors(part, part.vcol, (), exact=True)
        else:
            colors = npr_vertex_colors(part, rule, pens)
        all_colors.extend(colors)
        group = merged.setdefault(merged_node_name(part.name, style == "HERO"), {
            "pos": [], "nor": [], "uv": [], "ink": [], "col": [], "joints": [], "weights": [], "idx": []})
        base = len(group["pos"])
        group["pos"] += part.pos
        group["nor"] += part.nor
        group["uv"] += part.uv
        group["ink"] += [(float(INK_INDEX[mat_name.lower()]), 0.0)] * len(part.pos)
        group["col"] += colors
        for w in part.weights:
            js = [0, 0, 0, 0]
            ws = [0.0, 0.0, 0.0, 0.0]
            for i, (j, ww) in enumerate(w[:4]):
                js[i] = j
                ws[i] = ww
            total = sum(ws) or 1.0
            group["joints"].append(js)
            group["weights"].append([v / total for v in ws])
        group["idx"] += [base + i for i in part.idx]

    for node, group in merged.items():
        count = len(group["pos"])
        idx = group["idx"]
        use32 = max(idx) > 65535
        idx_raw = b"".join(struct.pack("<I" if use32 else "<H", i) for i in idx)
        flat = [c for p in group["pos"] for c in p]
        mins = [min(flat[i::3]) for i in range(3)]
        maxs = [max(flat[i::3]) for i in range(3)]

        def pack(key, fmt, component, kind, bounds=None):
            raw = b"".join(struct.pack(fmt, *v) for v in group[key])
            if bounds is None:
                return g.accessor(raw, component, count, kind, 34962)
            return g.accessor(raw, component, count, kind, 34962, bounds)

        prim = {
            "attributes": {
                "POSITION": pack("pos", "<3f", FLOAT, "VEC3", (mins, maxs)),
                "NORMAL": pack("nor", "<3f", FLOAT, "VEC3"),
                "TEXCOORD_0": pack("uv", "<2f", FLOAT, "VEC2"),
                "TEXCOORD_1": pack("ink", "<2f", FLOAT, "VEC2"),
                "COLOR_0": pack("col", "<4f", FLOAT, "VEC4"),
                "JOINTS_0": pack("joints", "<4H", USHORT, "VEC4"),
                "WEIGHTS_0": pack("weights", "<4f", FLOAT, "VEC4"),
            },
            "indices": g.accessor(idx_raw, UINT if use32 else USHORT, len(idx), "SCALAR", 34963),
            "material": 0,
        }
        mesh_defs.append({"name": node, "primitives": [prim]})

    # --- V8 Art Pipeline: embed mesh metadata for Godot contract test ---
    total_tris = sum(len(p.idx) // 3 for _m, p in parts)
    has_color = len(all_colors) > 0
    nonuniform = False
    if has_color and len(all_colors) > 1:
        first = all_colors[0]
        for c in all_colors[1:]:
            if abs(c[0] - first[0]) > 1e-6 or abs(c[1] - first[1]) > 1e-6 or abs(c[2] - first[2]) > 1e-6 or abs(c[3] - first[3]) > 1e-6:
                nonuniform = True
                break

    # Node graph: skeleton root with joints, then one mesh node per merged group.
    # JOINTS holds WORLD positions; glTF node translation is relative to parent.
    world = {name: pos for name, _p, pos in joint_list}
    nodes = []
    joint_node = {}
    for name, parent, worldpos in joint_list:
        local = worldpos if parent is None else vsub(worldpos, world[parent])
        joint_node[name] = len(nodes)
        nodes.append({"name": name, "translation": [round(c, 6) for c in local]})
    for name, parent, _l in joint_list:
        if parent is not None:
            nodes[joint_node[parent]].setdefault("children", []).append(joint_node[name])

    ibm = []
    for name, _p, _w in joint_list:
        wp = world[name]
        # column-major 4x4 identity with translation = -world position
        ibm += [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -wp[0], -wp[1], -wp[2], 1]
    ibm_acc = g.accessor(b"".join(struct.pack("<16f", *ibm[i:i + 16]) for i in range(0, len(ibm), 16)),
                         FLOAT, len(joint_list), "MAT4")
    skin_idx = 0
    skins = [{
        "name": style + "Skin",
        "joints": [joint_node[n] for n, _p, _w in joint_list],
        "inverseBindMatrices": ibm_acc,
        "skeleton": joint_node["Root"],
    }]

    mesh_nodes = []
    for mesh_i, mesh_def in enumerate(mesh_defs):
        mesh_nodes.append(len(nodes))
        nodes.append({"name": mesh_def["name"], "mesh": mesh_i, "skin": skin_idx})

    root_children = [joint_node["Root"]] + mesh_nodes
    nodes.append({"name": style.title() + "Rig", "children": root_children})

    # Animations.
    animations = []
    for name, tracks in clips_for(style).items():
        samplers = []
        channels = []
        for jname, keys in tracks.items():
            times = [k[0] for k in keys]
            quats = [k[1] if len(k[1]) == 4 else euler_to_quat(k[1]) for k in keys]
            t_acc = g.accessor(b"".join(struct.pack("<f", t) for t in times), FLOAT, len(times), "SCALAR")
            q_acc = g.accessor(b"".join(struct.pack("<4f", *q) for q in quats),
                               FLOAT, len(quats), "VEC4")
            samplers.append({"input": t_acc, "output": q_acc, "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1,
                             "target": {"node": joint_node[jname], "path": "rotation"},
                             "keys": keys})
        animations.append({"name": name, "samplers": samplers, "channels": channels})

    doc = {
        "asset": {"version": "2.0", "generator": "sasti build_character.py"},
        "scene": 0,
        "scenes": [{"nodes": [len(nodes) - 1]}],
        "nodes": nodes,
        "meshes": mesh_defs,
        "materials": materials,
        "skins": skins,
        "animations": animations,
        "accessors": g.accessors,
        "bufferViews": g.views,
                "buffers": [{"byteLength": len(g.blob)}],
        "extras": {"triangle_count": total_tris, "has_vertex_colors": has_color, "vertex_colors_nonuniform": nonuniform},
    }

    js = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    bin_blob = bytes(g.blob)
    while len(bin_blob) % 4:
        bin_blob += b"\x00"
    total = 20 + len(js) + len(bin_blob)
    doc["buffers"][0]["byteLength"] = len(bin_blob)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(bin_blob), 0x004E4942))
        f.write(bin_blob)
    kb = (len(js) + len(bin_blob)) / 1024.0
    print("wrote %s (%d parts, %d verts, %d bones, %.0f KB)" % (
        path, len(parts), sum(len(p.pos) for _m, p in parts), len(joint_list), kb))


def _grease_pens_for_style(style):
    """Grease pens darken R at joint creases so articulated limbs read like
    hand-inked comic linework under flat 2-band cel shading."""
    pens = []
    # Hip crease: thigh mass above knee.
    def hip_crease(p, n, base_r):
        # distance of vertex from hip joint along vertical
        if base_r <= CREASE_R_FLOOR:
            return 0.0
        return max(0.0, min(1.0, (0.96 - p[1]) * (0.52 - p[1])))
    pens.append((hip_crease, CREASE_R_DELTA_MIN))
    # Knee crease: sharp bend where shin hangs below thigh.
    def knee_crease(p, n, base_r):
        if base_r <= CREASE_R_FLOOR:
            return 0.0
        d_knee = max(0.0, (0.52 - p[1]) * (p[1] - 0.40))
        return max(0.0, min(1.0, d_knee))
    pens.append((knee_crease, CREASE_R_DELTA_MIN))
    # Ankle crease: below the knee guard into the boot.
    def ankle_crease(p, n, base_r):
        if base_r <= CREASE_R_FLOOR:
            return 0.0
        d = max(0.0, (0.40 - p[1]) * (p[1] - 0.10))
        return max(0.0, min(1.0, d))
    pens.append((ankle_crease, CREASE_R_DELTA_MIN))
    # Elbow crease: upper arm vs forearm bend.
    def elbow_crease(p, n, base_r):
        if base_r <= CREASE_R_FLOOR:
            return 0.0
        # only on arm bones
        return 0.0
    return pens


def build(style, path):
    parts = []

    def factory(mat, name):
        part = Part(name, mat)
        parts.append((mat, part))
        return part

    build_body(factory, style)
    for slot in (slot_head, slot_veil, slot_upper, slot_lower, slot_weapon):
        for mat, part in slot(style):
            parts.append((mat, part))

    grease_pens_map = _grease_pens_for_style(style)
    joint_list = joints_for(style, parts)
    if style == "HERO":
        assert_halo_weighting(parts, joint_list)
    build_glb(path, parts, style, grease_pens_map, joint_list)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    build("HERO", os.path.join(OUT_DIR, "hero.glb"))
    build("VEIL", os.path.join(OUT_DIR, "boss_veil.glb"))
    build("ONI", os.path.join(OUT_DIR, "boss_oni.glb"))
    build("APEX", os.path.join(OUT_DIR, "boss_apex.glb"))


if __name__ == "__main__":
    main()
