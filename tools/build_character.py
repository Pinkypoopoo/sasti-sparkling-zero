#!/usr/bin/env python3
"""Sasti Sparkling Zero — character mesh generator (no Blender required).

Writes models/hero.glb and models/boss_veil.glb straight from Python: vertices,
normals, UVs, the 4-channel NPR vertex colours the cel shader reads, skin
weights, a bone hierarchy and nine baked animations (5 existing full-body
upgrades + 4 new placeholders).

Art direction (locked from the user's reference board): Dark Seinen Ink. Black
ink silhouette, ash-grey cloth, bone-white edge, one crimson accent. Every shape
is chosen to read as a silhouette at 60 m on a phone.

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
    def __init__(self, name, mat):
        self.name = name
        self.mat = mat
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
CREASE_R_DELTA_MIN = -0.25
CREASE_R_FLOOR = 0.05


def npr_vertex_colors(part, rule, grease_pens=None):
    """Compute per-vertex 4-channel NPR vertex colors from geometry.

    R = cel shadow bias. Top-facing surfaces keep their authored rim-lit value;
    cavity/crease surfaces are darkened by the grease pens so articulated limbs
    read like hand-inked comic linework under flat 2-band cel shading.
    G = outline weight: stronger at silhouette extremities.
    B = spec mask: metallic edge boost, cloth stays matte.
    A = 0.0 (masked/veiled characters stay off the SDF face path).
    """
    base_r, base_g, base_b, _base_a = rule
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
    tube(parts(ash, "yoke"), (0, 1.55, 0.0), (0, 1.395, 0.0), 0.135, 0.245,
         w1("Chest"), w1("Chest"), seg=12, squash=0.72, cap0=False, cap1=False)

    # Arms (bind = T-pose).
    for side, sx, arm, elb, hand in (
            ("L", 1.0, "Arm_L", "Elbow_L", "Hand_L"),
            ("R", -1.0, "Arm_R", "Elbow_R", "Hand_R")):
        tube(parts(iron, "upperarm_" + side), (sx * 0.20, 1.48, 0), (sx * 0.52, 1.48, 0),
             0.078, 0.062, w1(arm), w1(elb), seg=8)
        tube(parts(iron, "forearm_" + side), (sx * 0.52, 1.48, 0), (sx * 0.80, 1.48, 0),
             0.062, 0.046, w1(elb), w1(hand), seg=8)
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
        p = Part("Slot_HeadMask_HERO", "ObsidianCloak")
        # Low hood with a crest swept BACK, not a wizard cone: the peak sits
        # behind the skull so the face stays in shadow from the front.
        tube(p, (0, 1.60, 0.015), (0, 1.83, 0.035), 0.128, 0.098, w1("Head"), w1("Head"),
             seg=12, squash=0.95, cap0=False)
        tube(p, (0, 1.80, 0.05), (0, 1.855, 0.235), 0.080, 0.012, w1("Head"), w1("Head"), seg=8)
        # Ragged brim, angled down over the eyes.
        box(p, (0.0, 1.712, -0.088), (0.200, 0.026, 0.095), w1("Head"))
        q = Part("Slot_HeadMask_HERO_Brim", "AshVestment")
        quad_face(q, (-0.125, 1.700, -0.140), (0.125, 1.700, -0.140),
                  (0.095, 1.730, -0.140), (-0.095, 1.730, -0.140), w1("Head"))
        # Split iron-slit mask: brow bar, cheek plate and chin bar with three
        # recessed slits between them. From the over-the-shoulder camera the
        # slits + brow bar are the only thing telling the player which way Hero
        # faces, so they are geometry, not a texture.
        m = Part("Slot_HeadMask_HERO_Mask", "TarnishedIron")
        box(m, (0.0, 1.744, -0.100), (0.132, 0.022, 0.026), w1("Head"))
        box(m, (0.0, 1.636, -0.104), (0.104, 0.034, 0.024), w1("Head"))
        for sx in (-1.0, 1.0):
            box(m, (sx * 0.062, 1.700, -0.102), (0.020, 0.062, 0.024), w1("Head"))
        s = Part("Slot_HeadMask_HERO_Slit", "VoidFace")
        for k in range(3):
            box(s, (0.0, 1.668 + k * 0.020, -0.116), (0.098, 0.007, 0.012), w1("Head"))
        # Standing collar: two flared plates behind the neck, the silhouette
        # cue that survives when the camera sits directly behind the shoulder.
        c = Part("Slot_HeadMask_HERO_Collar", "TarnishedIron")
        for sx in (-1.0, 1.0):
            box(c, (sx * 0.104, 1.556, 0.018), (0.146, 0.078, 0.175), w1("Chest"))
        box(c, (0.0, 1.586, 0.088), (0.236, 0.092, 0.072), w1("Chest"))
        return [(p.mat, p), (q.mat, q), (m.mat, m), (s.mat, s), (c.mat, c)]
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
    return [(p.mat, p), (v.mat, v), (a.mat, a)]


def slot_veil(style):
    if style == "HERO":
        p = Part("Slot_VeilCloak_HERO", "ObsidianCloak")
        # High collar first: it frames the head in silhouette.
        tube(p, (0, 1.46, 0.02), (0, 1.62, 0.06), 0.155, 0.195, w1("Chest"), w1("Chest"),
             seg=12, squash=0.80, cap0=False, cap1=False)
        # Six ragged panels, alternating length, so the hem is torn not cut.
        panels = [
            ("Veil_Back", [(0.00, 1.50, 0.13), (0.02, 1.10, 0.17), (0.03, 0.62, 0.20), (0.02, 0.26, 0.22), (0.04, 0.12, 0.24)], 0.20),
            ("Veil_Back", [(-0.13, 1.48, 0.12), (-0.17, 1.06, 0.15), (-0.20, 0.56, 0.18), (-0.19, 0.36, 0.20), (-0.22, 0.14, 0.22)], 0.10),
            ("Veil_Back", [(0.14, 1.48, 0.11), (0.18, 1.02, 0.14), (0.21, 0.50, 0.17), (0.20, 0.30, 0.19), (0.23, 0.10, 0.21)], 0.10),
            ("Veil_L", [(0.17, 1.46, 0.06), (0.24, 1.04, 0.08), (0.27, 0.60, 0.09), (0.25, 0.42, 0.10), (0.28, 0.20, 0.12)], 0.12),
            ("Veil_R", [(-0.17, 1.46, 0.06), (-0.24, 1.04, 0.08), (-0.27, 0.58, 0.09), (-0.25, 0.46, 0.10), (-0.28, 0.22, 0.12)], 0.12),
        ]
        for j, pts, hw in panels:
            widths = [hw, hw * 1.25, hw * 1.45, hw * 1.30, hw * 0.90]
            ribbon(p, pts, widths, 0.020, "Chest", j)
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


def q_crimson_sash() -> Part:
    """The one saturated accent on the whole character: a crimson obi."""
    p = Part("Slot_UpperGarb_HERO_Sash", "CrimsonEye")
    box(p, (0.0, 1.02, -0.120), (0.215, 0.055, 0.030), w1("Hips"))
    box(p, (0.0, 1.02, 0.120), (0.215, 0.055, 0.030), w1("Hips"))
    return p


def slot_upper(style):
    if style == "HERO":
        p = Part("Slot_UpperGarb_HERO", "AshVestment")
        # Two narrow chest straps, not a sandwich board.
        for y in (1.32, 1.24):
            box(p, (0.0, y, -0.118), (0.235, 0.020, 0.018), w1("Chest"))
        # Asymmetric pauldron (read as a hand-me-down plate).
        box(p, (0.235, 1.495, 0.0), (0.15, 0.09, 0.19), w1("Arm_L"))
        e = Part("Slot_UpperGarb_HERO_Coat", "ObsidianCloak")
        for sx in (-1.0, 1.0):
            ribbon(e, [(sx * 0.105, 1.46, -0.108), (sx * 0.115, 1.06, -0.128),
                       (sx * 0.125, 0.70, -0.138), (sx * 0.115, 0.40, -0.144)],
                   [0.055, 0.062, 0.058, 0.048], 0.012, "Chest", "Hips")
        q = q_crimson_sash()
        return [(p.mat, p), (q.mat, q), (e.mat, e)]
    p = Part("Slot_UpperGarb_VEIL", "GildedFiligree")
    box(p, (0.0, 1.26, -0.10), (0.30, 0.34, 0.05), w1("Chest"))
    box(p, (-0.26, 1.50, 0.0), (0.24, 0.14, 0.28), w1("Arm_R"))
    box(p, (0.26, 1.50, 0.0), (0.24, 0.14, 0.28), w1("Arm_L"))
    return [(p.mat, p)]


def slot_lower(style):
    if style == "HERO":
        p = Part("Slot_LowerSkirt_HERO", "ObsidianCloak")
        # Short hakama: hem above the knee so the wrapped shins read as legs.
        for side, sx, hip, knee in (("L", 1.0, "Hip_L", "Knee_L"), ("R", -1.0, "Hip_R", "Knee_R")):
            tube(p, (sx * 0.11, 0.98, 0.0), (sx * 0.155, 0.60, 0.01), 0.140, 0.195,
                 w1(hip), w1(knee), seg=10, cap0=False, cap1=False)
        return [(p.mat, p)]
    p = Part("Slot_LowerSkirt_VEIL", "PorcelainLily")
    for side, sx, hip, knee in (("L", 1.0, "Hip_L", "Knee_L"), ("R", -1.0, "Hip_R", "Knee_R")):
        tube(p, (sx * 0.11, 0.98, 0.0), (sx * 0.17, 0.40, 0.01), 0.150, 0.230,
             w1(hip), w1(knee), seg=12, cap0=False, cap1=False)
    return [(p.mat, p)]


def slot_weapon(style):
    if style == "HERO":
        iron = Part("Slot_Weapon_HERO", "TarnishedIron")
        box(iron, (-0.90, 1.48, 0.0), (0.20, 0.042, 0.042), w1("Hand_R"))      # grip wrap
        box(iron, (-0.772, 1.48, 0.0), (0.058, 0.072, 0.072), w1("Hand_R"))    # pommel
        box(iron, (-1.012, 1.552, 0.0), (0.078, 0.108, 0.032), w1("Hand_R"))
        box(iron, (-1.012, 1.408, 0.0), (0.078, 0.108, 0.032), w1("Hand_R"))
        box(iron, (-1.030, 1.480, 0.0), (0.050, 0.150, 0.062), w1("Hand_R"))   # collar
        quill = Part("Slot_Weapon_HERO_Quillon", "GildedFiligree")
        box(quill, (-1.020, 1.624, 0.0), (0.042, 0.052, 0.026), w1("Hand_R"))
        box(quill, (-1.020, 1.336, 0.0), (0.042, 0.052, 0.026), w1("Hand_R"))
        blade = Part("Slot_Weapon_HERO_Blade", "AshVestment")
        tube(blade, (-1.05, 1.48, 0.0), (-1.70, 1.48, 0.0), 0.062, 0.030,
             w1("Hand_R"), w1("Hand_R"), seg=6, squash=0.24)
        box(blade, (-1.375, 1.48, 0.0), (0.300, 0.016, 0.021), w1("Hand_R"))
        tip = Part("Slot_Weapon_HERO_Tip", "TarnishedIron")
        box(tip, (-1.742, 1.48, 0.0), (0.104, 0.046, 0.015), w1("Hand_R"))
        notch = Part("Slot_Weapon_HERO_Notch", "ObsidianCloak")
        box(notch, (-1.292, 1.508, 0.0), (0.054, 0.030, 0.023), w1("Hand_R"))
        box(notch, (-1.512, 1.508, 0.0), (0.038, 0.024, 0.023), w1("Hand_R"))
        return [(iron.mat, iron), (quill.mat, quill), (blade.mat, blade),
                (tip.mat, tip), (notch.mat, notch)]
    iron = Part("Slot_Weapon_VEIL", "TarnishedIron")
    box(iron, (-0.90, 1.48, 0.0), (0.28, 0.050, 0.050), w1("Hand_R"))          # grip wrap
    box(iron, (-1.28, 1.48, 0.0), (0.52, 0.042, 0.042), w1("Hand_R"))          # haft
    box(iron, (-0.678, 1.48, 0.0), (0.062, 0.086, 0.086), w1("Hand_R"))        # butt cap
    box(iron, (-1.055, 1.480, 0.0), (0.052, 0.184, 0.132), w1("Hand_R"))       # socket
    head = Part("Slot_Weapon_VEIL_Head", "GildedFiligree")
    box(head, (-1.588, 1.618, 0.0), (0.150, 0.190, 0.033), w1("Hand_R"))
    box(head, (-1.640, 1.480, 0.0), (0.132, 0.300, 0.033), w1("Hand_R"))
    box(head, (-1.588, 1.342, 0.0), (0.150, 0.190, 0.033), w1("Hand_R"))
    box(head, (-1.612, 1.762, 0.0), (0.048, 0.208, 0.031), w1("Hand_R"))
    box(head, (-1.560, 1.982, 0.0), (0.036, 0.108, 0.027), w1("Hand_R"))
    box(head, (-1.700, 1.506, 0.0), (0.220, 0.052, 0.027), w1("Hand_R"))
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
        "Hips": [(0.0, (0, 0, 0)), (0.12, (0, 0, -4)), (0.19, (0, 0, 8)), (0.28, (0, 0, 4)), (0.44, (0, 0, 1)), (0.58, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.12, (6, -12, 0)), (0.19, (10, -14, 0)), (0.28, (6, -12, 0)), (0.58, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.12, (-7, -12, 0)), (0.19, (-11, -12, 0)), (0.28, (-7, -12, 0)), (0.58, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.12, (0, 8, 0)), (0.19, (0, 14, 0)), (0.28, (0, 10, 0)), (0.58, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.12, (0, 12, 0)), (0.19, (0, 20, 0)), (0.28, (0, 14, 0)), (0.58, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.12, (0, 0, 0)), (0.19, (0, 0, 0)), (0.28, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.12, (0, 0, 0)), (0.19, (0, 0, 0)), (0.28, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Spine": [(0.0, (14, 0, -10)), (0.12, (18, 0, -20)), (0.19, (-22, 0, 20)),
                  (0.28, (-12, 0, 12)), (0.44, (2, 0, 2)), (0.58, (3, 0, 0))],
        "Chest": [(0.0, (10, -14, 0)), (0.12, (14, -22, -4)), (0.19, (-18, 16, 0)),
                  (0.28, (-10, 10, 0)), (0.44, (-2, 2, 0)), (0.58, (0, 0, 0))],
        "Head": [(0.0, (-6, 0, 6)), (0.12, (-4, 10, 8)), (0.19, (10, -8, -6)),
                 (0.28, (6, -4, -3)), (0.58, (-2, 0, 0))],
        "Arm_R": [(0.0, (0, 0, 90)), (0.12, (44, 0, 112)), (0.19, (-74, 0, 26)),
                  (0.28, (-34, 0, 48)), (0.44, (0, 0, 78)), (0.58, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 34)), (0.12, (0, 0, 46)), (0.19, (0, 0, 4)),
                    (0.28, (0, 0, 20)), (0.58, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.12, (-16, 0, 10)), (0.19, (20, 0, -14)),
                   (0.28, (8, 0, -6)), (0.58, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -58)), (0.12, (0, 0, -42)), (0.19, (0, 0, -104)),
                  (0.28, (0, 0, -88)), (0.44, (0, 0, -76)), (0.58, (0, 0, -72))],
        "Elbow_L": [(0.0, (0, 0, -30)), (0.12, (0, 0, -20)), (0.19, (0, 0, -48)),
                    (0.28, (0, 0, -36)), (0.58, (0, 0, -14))],
        "Veil_Back": [(0.0, (6, 0, 0)), (0.12, (12, 0, 0)), (0.30, (-28, 0, 0)),
                      (0.40, (4, 0, 0)), (0.58, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 4)), (0.19, (0, 0, -8)), (0.34, (0, 0, 18)),
                   (0.46, (0, 0, 9)), (0.58, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -4)), (0.19, (0, 0, 6)), (0.34, (0, 0, -16)),
                   (0.46, (0, 0, -8)), (0.58, (0, 0, -4))],
    },
    # --- slash_down: overhead cut. 0.58s.
    # 0.00->0.12 settle into deep cock
    # 0.12->0.19 front-leg lunge + rear-leg drive + hip twist
    # 0.19->0.58 recovery to neutral
    "slash_down": {
        "Hips": [(0.0, (0, 0, 0)), (0.12, (0, 0, 2)), (0.19, (0, 0, -4)), (0.28, (0, 0, -2)), (0.58, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.0, (2, -10, 0)), (0.12, (8, -14, 0)), (0.19, (12, -16, 0)), (0.28, (8, -14, 0)), (0.58, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.12, (-9, -12, 0)), (0.19, (-13, -12, 0)), (0.28, (-9, -12, 0)), (0.58, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.12, (0, 10, 0)), (0.19, (0, 16, 0)), (0.28, (0, 12, 0)), (0.58, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.12, (0, 14, 0)), (0.19, (0, 22, 0)), (0.28, (0, 16, 0)), (0.58, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.12, (0, 0, 0)), (0.19, (0, 0, 0)), (0.28, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.12, (0, 0, 0)), (0.19, (0, 0, 0)), (0.28, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Spine": [(0.0, (-16, 0, 0)), (0.12, (-22, 0, 4)), (0.19, (28, 0, -4)),
                  (0.28, (16, 0, -2)), (0.44, (2, 0, 0)), (0.58, (3, 0, 0))],
        "Chest": [(0.0, (-12, 10, 0)), (0.12, (-18, 14, 0)), (0.19, (18, -10, 0)),
                  (0.28, (10, -6, 0)), (0.58, (0, 0, 0))],
        "Head": [(0.0, (10, 0, 0)), (0.12, (14, -6, 0)), (0.19, (-16, 4, 0)),
                 (0.28, (-8, 2, 0)), (0.58, (-2, 0, 0))],
        "Arm_R": [(0.0, (-96, 0, 24)), (0.12, (-112, 0, 18)), (0.19, (54, 0, 94)),
                  (0.28, (30, 0, 84)), (0.44, (0, 0, 77)), (0.58, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 6)), (0.12, (0, 0, 0)), (0.19, (0, 0, 30)),
                    (0.28, (0, 0, 22)), (0.58, (0, 0, 16))],
        "Hand_R": [(0.0, (-18, 0, 0)), (0.12, (-24, 0, 0)), (0.19, (22, 0, 0)),
                   (0.28, (10, 0, 0)), (0.58, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -98)), (0.12, (0, 0, -106)), (0.19, (0, 0, -44)),
                  (0.28, (0, 0, -58)), (0.58, (0, 0, -72))],
        "Elbow_L": [(0.0, (0, 0, -36)), (0.19, (0, 0, -22)), (0.58, (0, 0, -14))],
        "Veil_Back": [(0.0, (-18, 0, 0)), (0.12, (-24, 0, 0)), (0.30, (20, 0, 0)),
                      (0.40, (-10, 0, 0)), (0.58, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, -6)), (0.19, (0, 0, 10)), (0.34, (0, 0, -12)),
                   (0.46, (0, 0, -6)), (0.58, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, 6)), (0.19, (0, 0, -8)), (0.34, (0, 0, 14)),
                   (0.46, (0, 0, 7)), (0.58, (0, 0, -4))],
    },
    # --- slash_side: horizontal cut. 0.58s.
    # 0.00->0.12 settle into deep cock
    # 0.12->0.19 front-leg lunge + rear-leg drive + hip twist
    # 0.19->0.58 recovery to neutral
    "slash_side": {
        "Hips": [(0.0, (0, 0, 0)), (0.12, (0, 0, 3)), (0.19, (0, 0, -6)), (0.28, (0, 0, -3)), (0.58, (0, 0, 0))],
        "Hip_L": [(0.0, (2, -10, 0)), (0.12, (8, -12, 0)), (0.19, (12, -12, 0)), (0.28, (8, -12, 0)), (0.58, (2, -10, 0))],
        "Hip_R": [(0.0, (-3, -12, 0)), (0.12, (-9, -14, 0)), (0.19, (-13, -14, 0)), (0.28, (-9, -14, 0)), (0.58, (-3, -12, 0))],
        "Knee_L": [(0.0, (0, 3, 0)), (0.12, (0, 9, 0)), (0.19, (0, 15, 0)), (0.28, (0, 11, 0)), (0.58, (0, 3, 0))],
        "Knee_R": [(0.0, (0, 5, 0)), (0.12, (0, 13, 0)), (0.19, (0, 21, 0)), (0.28, (0, 15, 0)), (0.58, (0, 5, 0))],
        "Foot_L": [(0.0, (0, 0, 0)), (0.12, (0, 0, 0)), (0.19, (0, 0, 0)), (0.28, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Foot_R": [(0.0, (0, 0, 0)), (0.12, (0, 0, 0)), (0.19, (0, 0, 0)), (0.28, (0, 0, 0)), (0.58, (0, 0, 0))],
        "Spine": [(0.0, (4, 0, -26)), (0.12, (6, 0, -34)), (0.19, (8, 0, 30)),
                  (0.28, (6, 0, 18)), (0.58, (3, 0, 0))],
        "Chest": [(0.0, (0, -26, 0)), (0.12, (0, -34, 0)), (0.19, (0, 28, 0)),
                  (0.28, (0, 16, 0)), (0.58, (0, 0, 0))],
        "Head": [(0.0, (0, 18, 0)), (0.12, (0, 24, 0)), (0.19, (0, -22, 0)),
                 (0.28, (0, -12, 0)), (0.58, (-2, 0, 0))],
        "Arm_R": [(0.0, (10, 40, 108)), (0.12, (12, 56, 118)), (0.19, (-18, -52, 44)),
                  (0.28, (-6, -24, 56)), (0.44, (0, 0, 74)), (0.58, (0, 0, 74))],
        "Elbow_R": [(0.0, (0, 0, 40)), (0.12, (0, 0, 48)), (0.19, (0, 0, 8)),
                    (0.28, (0, 0, 18)), (0.58, (0, 0, 16))],
        "Hand_R": [(0.0, (0, 0, 0)), (0.12, (0, -18, 0)), (0.19, (0, 24, 0)),
                   (0.28, (0, 10, 0)), (0.58, (0, 0, 0))],
        "Arm_L": [(0.0, (0, 0, -86)), (0.12, (0, 0, -70)), (0.19, (0, 0, -52)),
                  (0.28, (0, 0, -62)), (0.58, (0, 0, -72))],
        "Elbow_L": [(0.0, (0, 0, -34)), (0.19, (0, 0, -18)), (0.58, (0, 0, -14))],
        "Veil_Back": [(0.0, (-6, 0, 20)), (0.12, (-6, 0, 26)), (0.34, (-10, 0, -24)),
                      (0.46, (-4, 0, -6)), (0.58, (-4, 0, 0))],
        "Veil_L": [(0.0, (0, 0, 6)), (0.19, (0, 0, 12)), (0.34, (0, 0, -14)),
                   (0.46, (0, 0, -4)), (0.58, (0, 0, 4))],
        "Veil_R": [(0.0, (0, 0, -6)), (0.19, (0, 0, -12)), (0.34, (0, 0, 18)),
                   (0.46, (0, 0, 8)), (0.58, (0, 0, -4))],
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


def build_glb(path, parts, style, grease_pens_map):
    g = Glb()
    materials = []
    mat_index = {}
    mesh_defs = []
    all_colors = []

    for mat_name, part in parts:
        part.finish_normals()
        key = mat_name
        if key not in mat_index:
            rgb, vcol = PAL[key.lower()]
            materials.append({
                "name": key,
                "pbrMetallicRoughness": {
                    "baseColorFactor": [rgb[0], rgb[1], rgb[2], rgb[3]],
                    "metallicFactor": 0.0,
                    "roughnessFactor": 0.85,
                },
                "alphaMode": "BLEND" if rgb[3] < 1.0 else "OPAQUE",
                "doubleSided": False,
            })
            mat_index[key] = len(materials) - 1

        pos = [c for p in part.pos for c in p]
        nrm = [c for n in part.nor for c in n]
        uvs = [t[0] for t in part.uv] + [t[1] for t in part.uv]
        _rgb, rule = PAL[part.mat.lower()]
        pens = grease_pens_map.get(part.mat.lower()) if isinstance(grease_pens_map, dict) else []
        pens = pens if pens is not None else []
        colors = npr_vertex_colors(part, rule, pens)
        col = [c for color in colors for c in color]
        all_colors.extend(colors)
        joints = []
        weights = []
        for w in part.weights:
            js = [0, 0, 0, 0]
            ws = [0.0, 0.0, 0.0, 0.0]
            for i, (j, ww) in enumerate(w[:4]):
                js[i] = j
                ws[i] = ww
            total = sum(ws) or 1.0
            joints += js
            weights += [w / total for w in ws]
        idx = part.idx
        use32 = max(idx) > 65535
        idx_raw = b"".join(struct.pack("<I" if use32 else "<H", i) for i in idx)

        mins = [min(pos[i::3]) for i in range(3)]
        maxs = [max(pos[i::3]) for i in range(3)]
        prim = {
            "attributes": {
                "POSITION": g.accessor(b"".join(struct.pack("<3f", *p) for p in part.pos),
                                       FLOAT, len(part.pos), "VEC3", 34962, (mins, maxs)),
                "NORMAL": g.accessor(b"".join(struct.pack("<3f", *n) for n in part.nor),
                                     FLOAT, len(part.nor), "VEC3", 34962),
                "TEXCOORD_0": g.accessor(b"".join(struct.pack("<2f", *t) for t in part.uv),
                                         FLOAT, len(part.uv), "VEC2", 34962),
                "COLOR_0": g.accessor(b"".join(struct.pack("<4f", *c) for c in
                                               [col[i:i + 4] for i in range(0, len(col), 4)]),
                                      FLOAT, len(part.pos), "VEC4", 34962),
                "JOINTS_0": g.accessor(b"".join(struct.pack("<4H", *j) for j in
                                                [joints[i:i + 4] for i in range(0, len(joints), 4)]),
                                       USHORT, len(part.pos), "VEC4", 34962),
                "WEIGHTS_0": g.accessor(b"".join(struct.pack("<4f", *w) for w in
                                                 [weights[i:i + 4] for i in range(0, len(weights), 4)]),
                                        FLOAT, len(part.pos), "VEC4", 34962),
            },
            "indices": g.accessor(idx_raw, UINT if use32 else USHORT, len(idx), "SCALAR", 34963),
            "material": mat_index[key],
        }
        mesh_defs.append({"name": part.name, "primitives": [prim]})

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

    # Node graph: skeleton root with joints, then one mesh node per part.
    # JOINTS holds WORLD positions; glTF node translation is relative to parent.
    world = {name: pos for name, _p, pos in JOINTS}
    nodes = []
    joint_node = {}
    for name, parent, worldpos in JOINTS:
        local = worldpos if parent is None else vsub(worldpos, world[parent])
        joint_node[name] = len(nodes)
        nodes.append({"name": name, "translation": [round(c, 6) for c in local]})
    for name, parent, _l in JOINTS:
        if parent is not None:
            nodes[joint_node[parent]].setdefault("children", []).append(joint_node[name])

    ibm = []
    for name, _p, _w in JOINTS:
        wp = world[name]
        # column-major 4x4 identity with translation = -world position
        ibm += [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -wp[0], -wp[1], -wp[2], 1]
    ibm_acc = g.accessor(b"".join(struct.pack("<16f", *ibm[i:i + 16]) for i in range(0, len(ibm), 16)),
                         FLOAT, len(JOINTS), "MAT4")
    skin_idx = 0
    skins = [{
        "name": style + "Skin",
        "joints": [joint_node[n] for n, _p, _w in JOINTS],
        "inverseBindMatrices": ibm_acc,
        "skeleton": joint_node["Root"],
    }]

    mesh_nodes = []
    for part_i, part in enumerate(parts):
        mesh_nodes.append(len(nodes))
        nodes.append({"name": part[1].name, "mesh": part_i, "skin": skin_idx})

    root_children = [joint_node["Root"]] + mesh_nodes
    nodes.append({"name": style.title() + "Rig", "children": root_children})

    # Animations.
    animations = []
    for name, tracks in ANIMS.items():
        samplers = []
        channels = []
        for jname, keys in tracks.items():
            times = [k[0] for k in keys]
            quats = [euler_to_quat(k[1]) for k in keys]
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
    print("wrote %s (%d parts, %d verts, %.0f KB)" % (
        path, len(parts), sum(len(p.pos) for _m, p in parts), kb))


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
    build_glb(path, parts, style, grease_pens_map)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    build("HERO", os.path.join(OUT_DIR, "hero.glb"))
    build("VEIL", os.path.join(OUT_DIR, "boss_veil.glb"))


if __name__ == "__main__":
    main()
