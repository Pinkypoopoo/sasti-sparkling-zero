# Block H: shared part builders for the roster fighters (build_<id>.py), run inside Blender by build_fighter.sh:
#   blender -b --factory-startup --python-exit-code 1 --python tools/roster/build_<id>.py -- <rig.json> <out.glb> <roster.json>
# <rig.json> comes from tools/roster/dump_rig.gd (the base VRM on this fighter's own body; Y up, facing +Z, T-pose).
# Everything is authored in that rest space and weighted to bones BY NAME; vrm_converter.gd grafts it onto the base.
# (build_varkhen.py is older and stands alone: he is approved, and sharing code would reshuffle his random hair.)
#
# Placement is by surface: surf(u degrees, v, h metres off the body) -> point. trunk_surf wraps the torso (0 = the
# model's left, 90 = front, v = height); limb() wraps an arm or leg (v = 0..1 along the bone).
import bpy
import bmesh
import json
import math
import os
import random
import sys
from mathutils import Vector

assert bpy.app.version >= (5, 2, 0), "Blender 5.2+ required"
bpy.ops.wm.read_factory_settings(use_empty=True)

argv = sys.argv[sys.argv.index("--") + 1:]
RIG = json.load(open(argv[0]))
OUT = argv[1]
SPEC = json.load(open(argv[2]))
ID = SPEC["id"]
PAL = SPEC["palette"]
B = {k: Vector(v) for k, v in RIG["bones"].items()}
BB = {k: Vector(v) for k, v in RIG.get("bones_base", RIG["bones"]).items()}
R = RIG["radius"]
SIDES = (("Left", 1.0), ("Right", -1.0))
random.seed(ID)

_CHAIN = sorted({(0.0, 0.0)} | {(BB[k].y, B[k].y) for k in ("LeftFoot", "LeftLowerLeg", "LeftUpperLeg", "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head")})


def Y(y):
	"""A height on the base model -> the same place on this fighter's body."""
	for (a0, b0), (a1, b1) in zip(_CHAIN, _CHAIN[1:]):
		if y <= a1:
			return b0 + (b1 - b0) * (y - a0) / max(a1 - a0, 1e-6)
	return y + _CHAIN[-1][1] - _CHAIN[-1][0]


def G(p):
	"""Rig space (Y up, +Z forward) -> Blender (Z up). The glTF exporter's +Y up maps it back."""
	return Vector((p[0], -p[2], p[1]))


def srgb(hexstr):
	h = hexstr.lstrip("#")
	c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
	return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


_MATS = {}


def mat(name, key):
	"""A material in palette colour `key`. The converter reads the role from the name: *_HAIR = hair, Metal/Armor/Belt/
	Boot... = gloss mask (vrm_map.gd is_gloss_material), *Scar* = inkless decal, anything else = matte cloth / stone."""
	full = "%s_%s" % (ID.capitalize(), name)
	if full not in _MATS:
		m = bpy.data.materials.new(full)
		bsdf = m.node_tree.nodes.get("Principled BSDF")
		bsdf.inputs["Base Color"].default_value = srgb(PAL[key])
		bsdf.inputs["Roughness"].default_value = 0.8
		_MATS[full] = m
	return _MATS[full]


# ---- armature: the bones the parts use + the fighter's own spring chains -------------------------------------------
USED_BONES = ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"] + [s + b for s in ("Left", "Right")
	for b in ("Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "Toes")]
_PARENT = {"Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest", "Head": "Neck"}
for _s in ("Left", "Right"):
	_PARENT.update({_s + "Shoulder": "UpperChest", _s + "UpperArm": _s + "Shoulder", _s + "LowerArm": _s + "UpperArm", _s + "Hand": _s + "LowerArm",
		_s + "UpperLeg": "Hips", _s + "LowerLeg": _s + "UpperLeg", _s + "Foot": _s + "LowerLeg", _s + "Toes": _s + "Foot"})
arm_obj = None
_CHAINS = {}


def begin(chains):
	"""chains: {name: (parent bone, [points root..tip])} -> bones name_0.. (list them in the json "springs")."""
	global arm_obj
	arm_data = bpy.data.armatures.new(ID.capitalize() + "Rig")
	arm_obj = bpy.data.objects.new("Armature", arm_data)
	bpy.context.scene.collection.objects.link(arm_obj)
	bpy.context.view_layer.objects.active = arm_obj
	bpy.ops.object.mode_set(mode="EDIT")
	child = {v: k for k, v in _PARENT.items()}
	eb = {}
	for name in USED_BONES:
		bone = arm_data.edit_bones.new(name)
		tail = B[child[name]] if name in child else B[name] + Vector((0, 0.06, 0))
		if (tail - B[name]).length < 0.01:
			tail = B[name] + Vector((0, 0.05, 0))
		bone.head, bone.tail = G(B[name]), G(tail)
		eb[name] = bone
	for name, parent in _PARENT.items():
		eb[name].parent = eb[parent]
	for name, (parent, pts) in chains.items():
		_CHAINS[name] = (parent, pts)
		prev = eb[parent]
		for i in range(len(pts) - 1):
			bone = arm_data.edit_bones.new("%s_%d" % (name, i))
			bone.head, bone.tail = G(pts[i]), G(pts[i + 1])
			bone.parent = prev
			prev = bone
	bpy.ops.object.mode_set(mode="OBJECT")


def chain_weight(name, t):
	"""Weights at t = 0 (root) .. 1 (tip) along a chain; the first quarter bone stays on the parent."""
	parent, pts = _CHAINS[name]
	n = len(pts) - 1
	x = max(0.0, min(0.999, t)) * n
	i = int(x)
	f = x - i
	here = "%s_%d" % (name, i)
	if f >= 0.5 and i + 1 < n:
		return {here: 1.5 - f, "%s_%d" % (name, i + 1): f - 0.5}
	if f < 0.5:
		return {here: 0.5 + f, (parent if i == 0 else "%s_%d" % (name, i - 1)): 0.5 - f}
	return {here: 1.0}


# ---- mesh collection: one object per (group, material, smooth) -----------------------------------------------------
_ACC = {}


def add(group, material, verts, faces, weights, smooth=False):
	"""weights: a bone name, one {bone: w}, or a list with one {bone: w} per vertex."""
	if isinstance(weights, str):
		weights = {weights: 1.0}
	acc = _ACC.setdefault((group, material.name, smooth), [material, [], [], []])
	base = len(acc[1])
	acc[1].extend(Vector(v) for v in verts)
	acc[2].extend(tuple(i + base for i in f) for f in faces)
	acc[3].extend(weights if isinstance(weights, list) else [weights] * len(verts))


def outward(verts, faces, out_of):
	"""Flips every face whose normal points against out_of(face centre)."""
	res = []
	for f in faces:
		n = Vector((0, 0, 0))
		for i in range(len(f)):  # Newell, robust for bent quads and n-gons
			a, b = Vector(verts[f[i]]), Vector(verts[f[(i + 1) % len(f)]])
			n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
		c = sum((Vector(verts[i]) for i in f), Vector((0, 0, 0))) / len(f)
		res.append(tuple(f) if n.dot(out_of(c)) >= 0.0 else tuple(reversed(f)))
	return res


def finish():
	tris = 0
	for (group, mname, smooth), (material, verts, faces, weights) in _ACC.items():
		name = group if group.startswith("Prop_") else "%s_%s" % (group, mname.split("_", 1)[1])
		me = bpy.data.meshes.new(name)
		me.from_pydata([G(v) for v in verts], [], faces)
		me.materials.append(material)
		me.update()
		obj = bpy.data.objects.new(name, me)
		bpy.context.scene.collection.objects.link(obj)
		if smooth:
			me.shade_smooth()
			me.set_sharp_from_angle(angle=math.radians(50))
		else:
			me.shade_flat()
		by_bone = {}
		for i, wd in enumerate(weights):
			for bone, w in wd.items():
				if w > 0.001:
					by_bone.setdefault((bone, round(w, 4)), []).append(i)
		for (bone, w), ids in by_bone.items():
			(obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)).add(ids, w, "REPLACE")
		obj.parent = arm_obj
		obj.modifiers.new("Armature", "ARMATURE").object = arm_obj
		me.calc_loop_triangles()
		tris += len(me.loop_triangles)
	bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False, export_skins=True,
		export_animations=False, export_morph=False, export_materials="EXPORT", use_selection=False, export_vertex_color="ACTIVE")
	print("ROSTER_PARTS_OK %s objects=%d tris=%d" % (OUT, len(_ACC), tris))


# ---- surfaces ------------------------------------------------------------------------------------------------------
_TORSO = sorted(RIG["torso"])
TRUNK_CAP = SPEC.get("trunk_cap", 0.2)  # the shoulder rows of the dump include the arm roots

TRUNK_MIN = SPEC.get("trunk_min", [0.0, -9.0, -9.0])  # half width, front, back: bulk for a barrel of a man (cover it with a full vest)


def trunk(y):
	"""Half width, centre z, half depth of the torso at height y."""
	lo = max([t for t in _TORSO if t[0] <= y] or [_TORSO[0]], key=lambda t: t[0])
	hi = min([t for t in _TORSO if t[0] >= y] or [_TORSO[-1]], key=lambda t: t[0])
	k = 0.0 if hi[0] == lo[0] else (y - lo[0]) / (hi[0] - lo[0])
	hw, zf, zb = (lo[i] + (hi[i] - lo[i]) * k for i in (1, 2, 3))
	hw, zf, zb = max(min(hw, TRUNK_CAP), TRUNK_MIN[0]), max(zf, TRUNK_MIN[1]), min(zb, -TRUNK_MIN[2])
	return hw, (zf + zb) * 0.5, (zf - zb) * 0.5


def trunk_surf(deg, y, h):
	hw, cz, rz = trunk(y)
	a = math.radians(deg)
	return Vector((math.cos(a) * (hw + h), y, cz + math.sin(a) * (rz + h)))


trunk_surf.metric = lambda u, v: (math.radians(1.0) * 0.16, 1.0)


def limb(p0, p1, r0, r1, up, side, squash=1.0, flare=None):
	"""Surface round a bone: u = 0 toward `up`, 90 toward `side` (both rest-space hints), v = 0..1 from p0 to p1."""
	axis = p1 - p0
	ax = axis.normalized()
	u = (up - ax * up.dot(ax)).normalized()
	v = ax.cross(u)
	if v.dot(side) < 0.0:
		v = -v

	def surf(deg, t, h):
		r = r0 + (r1 - r0) * t
		if flare:
			r *= flare(t)
		a = math.radians(deg)
		return p0 + axis * t + u * math.cos(a) * (r + h) + v * math.sin(a) * (r + h) * squash
	surf.metric = lambda _u, _v: (math.radians(1.0) * max(r0, r1), axis.length)
	return surf


UP, FRONT = Vector((0, 1, 0)), Vector((0, 0, 1))


def forearm(side, extra=0.0, t0=0.0, t1=1.0, taper=1.0):
	"""u = 0 is the outer side of the lowered arm, 90 its front."""
	la, hd = B[side + "LowerArm"], B[side + "Hand"]
	r = R[side + "LowerArm"] + extra
	return limb(la.lerp(hd, t0), la.lerp(hd, t1), r, r * taper, UP, FRONT)


def upper_arm(side, extra=0.0, t0=0.0, t1=1.0, taper=1.0):
	ua, la = B[side + "UpperArm"], B[side + "LowerArm"]
	r = R[side + "UpperArm"] + extra
	return limb(ua.lerp(la, t0), ua.lerp(la, t1), r, r * taper, UP, FRONT)


def shin(side, extra=0.0, t0=0.0, t1=1.0, taper=0.85):
	"""u = 0 is the front of the leg, 90 its outer side."""
	kn, ft = B[side + "LowerLeg"], B[side + "Foot"]
	r = R[side + "LowerLeg"] + extra
	return limb(kn.lerp(ft, t0), kn.lerp(ft, t1), r, r * taper, FRONT, Vector((1.0 if side == "Left" else -1.0, 0, 0)))


def thigh(side, extra=0.0, t0=0.0, t1=1.0, taper=0.8):
	ul, kn = B[side + "UpperLeg"], B[side + "LowerLeg"]
	r = R[side + "UpperLeg"] + extra
	return limb(ul.lerp(kn, t0), ul.lerp(kn, t1), r, r * taper, FRONT, Vector((1.0 if side == "Left" else -1.0, 0, 0)))


# ---- builders on surfaces ------------------------------------------------------------------------------------------
def _val(h, u, v):
	return h(u, v) if callable(h) else h


def shell(group, material, surf, us, vs, h, bone, thick=0.008, smooth=False):
	"""A curved plate: grid of us x vs at height h (number or h(u, v)); thick = 0 gives a one-sided skin."""
	closed = abs(us[-1] - us[0]) >= 359.0
	nu, nv = len(us), len(vs)
	verts = [surf(u, v, _val(h, u, v)) for v in vs for u in us]
	core = [surf(u, v, _val(h, u, v) - 0.02) for v in vs for u in us]
	faces = [(r * nu + c, r * nu + c + 1, (r + 1) * nu + c + 1, (r + 1) * nu + c) for r in range(nv - 1) for c in range(nu - 1)]
	mid = {i: verts[i] - core[i] for i in range(len(verts))}
	test = faces[len(faces) // 2]
	flip = outward(verts, [test], lambda _c: mid[test[0]])[0] != test
	if flip:
		faces = [tuple(reversed(f)) for f in faces]
	if thick > 0.0:
		n = len(verts)
		verts += [surf(u, v, _val(h, u, v) - thick) for v in vs for u in us]
		inner = [tuple(reversed([i + n for i in f])) for f in faces]
		edges = [(c, c + 1) for c in range(nu - 1)] + [((nv - 1) * nu + c + 1, (nv - 1) * nu + c) for c in range(nu - 1)]
		if not closed:
			edges += [((r + 1) * nu, r * nu) for r in range(nv - 1)] + [(r * nu + nu - 1, (r + 1) * nu + nu - 1) for r in range(nv - 1)]
		rims = [(b, a, a + n, b + n) if not flip else (a, b, b + n, a + n) for a, b in edges]
		faces += inner + rims
	add(group, material, verts, faces, bone, smooth)


def steps(a, b, n):
	return [a + (b - a) * i / n for i in range(n + 1)]


def _inset(poly, metric, d):
	"""Mitred inset of a uv polygon by d metres."""
	mu, mv = metric
	pts = [Vector((p[0] * mu, p[1] * mv)) for p in poly]
	area = sum(a.x * b.y - b.x * a.y for a, b in zip(pts, pts[1:] + pts[:1]))
	sgn = 1.0 if area > 0 else -1.0
	out = []
	for i, p in enumerate(pts):
		e0, e1 = (p - pts[i - 1]).normalized(), (pts[(i + 1) % len(pts)] - p).normalized()
		n0, n1 = Vector((-e0.y, e0.x)) * sgn, Vector((-e1.y, e1.x)) * sgn
		m = n0 + n1
		q = p + m * (d / max(0.35, 1.0 + n0.dot(n1)))
		out.append((q.x / mu, q.y / mv))
	return out


def _clip(poly, lo, hi):
	for sign, lim in ((1.0, lo), (-1.0, hi)):
		res = []
		for a, b in zip(poly, poly[1:] + poly[:1]):
			da, db = sign * (a[0] - lim), sign * (b[0] - lim)
			if da >= -1e-9:
				res.append(a)
			if (da > 1e-9 and db < -1e-9) or (da < -1e-9 and db > 1e-9):
				k = da / (da - db)
				res.append((lim, a[1] + (b[1] - a[1]) * k))
		poly = [p for i, p in enumerate(res) if i == 0 or abs(p[0] - res[i - 1][0]) + abs(p[1] - res[i - 1][1]) > 1e-7]
		if len(poly) < 3:
			return []
	return poly


def plate(group, material, edge, surf, poly, bone, h0=0.0, h1=0.02, bevel=0.008, drop=0.006, step=20.0):
	"""A bevelled plate with outline `poly` [(u, v)...] (convex-ish): flat top at h1, a lit bevel in `edge`, sides down to
	h0. Split every `step` degrees so it bends round the body. h1 may be a function (u, v) -> metres."""
	metric = surf.metric(0, 0)
	inner = _inset(poly, metric, bevel)
	cuts = [k * step for k in range(int(min(p[0] for p in poly) // step), int(max(p[0] for p in poly) // step) + 2)]
	o2, i2 = [], []
	for i in range(len(poly)):  # both outlines get points where the inner one crosses a cut, so nothing cracks
		a, b, oa, ob = inner[i], inner[(i + 1) % len(poly)], poly[i], poly[(i + 1) % len(poly)]
		ks = sorted((c - a[0]) / (b[0] - a[0]) for c in cuts if min(a[0], b[0]) + 1e-6 < c < max(a[0], b[0]) - 1e-6) if abs(b[0] - a[0]) > 1e-6 else []
		for k in [0.0] + ks:
			i2.append((a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k))
			o2.append((oa[0] + (ob[0] - oa[0]) * k, oa[1] + (ob[1] - oa[1]) * k))
	top_v, top_f = [], []
	for lo, hi in zip(cuts, cuts[1:]):
		piece = _clip(i2, lo, hi)
		if piece:
			top_f.append(tuple(range(len(top_v), len(top_v) + len(piece))))
			top_v += [surf(u, v, _val(h1, u, v)) for u, v in piece]
	cu, cv = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
	core = surf(cu, cv, _val(h1, cu, cv) - 0.04)
	up = surf(cu, cv, 0.05) - surf(cu, cv, 0.0)
	add(group, material, top_v, outward(top_v, top_f, lambda c: up + (c - core)), bone)
	n = len(i2)
	rim = [surf(u, v, _val(h1, u, v)) for u, v in i2] + [surf(u, v, _val(h1, u, v) - drop) for u, v in o2]
	bev = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
	add(group, edge, rim, outward(rim, bev, lambda c: c - core), bone)
	if h0 is not None:
		side = rim[n:] + [surf(u, v, h0) for u, v in o2]
		add(group, material, side, outward(side, bev, lambda c: c - (core + up * ((c - core).dot(up) / up.length_squared))), bone)


def tiles(group, material, edge, surf, us, vs, bone, h=0.02, gap=0.006, jitter=0.18, h_var=0.006, stagger=True, bevel=0.006, h0=0.0, skip=()):
	"""Cracked stone: a jittered brick wall of bevelled plates; put a dark shell under it and the gaps read as ink."""
	mu, mv = surf.metric(0, 0)
	for r in range(len(vs) - 1):
		shift = (us[1] - us[0]) * 0.5 if stagger and r % 2 else 0.0
		cols = list(us)
		if shift:
			cols = [us[0]] + [u + shift for u in us[:-1]] + [us[-1]]
		for c in range(len(cols) - 1):
			if (r, c) in skip:
				continue
			du, dv = cols[c + 1] - cols[c], vs[r + 1] - vs[r]
			j = lambda s: random.uniform(-jitter, jitter) * s * 0.5
			quad = [(cols[c] + j(du) * (c > 0), vs[r] + j(dv)), (cols[c + 1] + j(du) * (c + 2 < len(cols)), vs[r] + j(dv)),
				(cols[c + 1] + j(du) * (c + 2 < len(cols)), vs[r + 1] + j(dv)), (cols[c] + j(du) * (c > 0), vs[r + 1] + j(dv))]
			if random.random() < 0.6:  # a chipped corner, so the stones are not all four-sided
				k = random.randrange(4)
				p, q, s = quad[k], quad[k - 1], quad[(k + 1) % 4]
				quad[k:k + 1] = [tuple(p[i] + (q[i] - p[i]) * 0.3 for i in (0, 1)), tuple(p[i] + (s[i] - p[i]) * 0.3 for i in (0, 1))]
			plate(group, material, edge, surf, _inset(quad, (mu, mv), gap * 0.5), bone, h0, h + random.uniform(-h_var, h_var), bevel, bevel * 0.8, 25.0)


def line(group, material, surf, pts, width, h, bone, taper=True):
	"""A flat stroke along uv points on a surface: ember cracks, ink creases, seams."""
	mu, mv = surf.metric(0, 0)
	dense = []
	for a, b in zip(pts, pts[1:]):
		n = max(1, int(abs(b[0] - a[0]) / 15.0))
		dense += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n)]
	dense.append(pts[-1])
	verts, faces = [], []
	last = len(dense) - 1
	for i, (u, v) in enumerate(dense):
		a, b = dense[max(0, i - 1)], dense[min(last, i + 1)]
		d = Vector(((b[0] - a[0]) * mu, (b[1] - a[1]) * mv)).normalized()
		w = width * 0.5 * (0.25 if taper and i in (0, last) else 1.0)
		for s in (1.0, -1.0):
			uu, vv = u - d.y * w * s / mu, v + d.x * w * s / mv
			verts.append(surf(uu, vv, _val(h, uu, vv)))
	for i in range(last):
		faces.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
	mid = dense[last // 2]
	up = surf(mid[0], mid[1], 0.05) - surf(mid[0], mid[1], 0.0)
	add(group, material, verts, outward(verts, faces, lambda _c: up), bone)


def band(group, material, surf, v_at, width, h, bone, segs=20, bulge=0.004, smooth=True):
	"""A closed strap / wrap round a surface; v_at(deg) = its lower edge, so belts can hang at a slant."""
	mv = surf.metric(0, 0)[1]
	us = steps(0.0, 360.0, segs)
	verts = [surf(u, v_at(u) + width * k / mv, h + dh) for k, dh in ((0.0, -0.006), (0.06, 0.0), (0.5, bulge), (0.94, 0.0), (1.0, -0.006)) for u in us]
	n = segs + 1
	faces = [(r * n + c, r * n + c + 1, (r + 1) * n + c + 1, (r + 1) * n + c) for r in range(4) for c in range(segs)]
	centre = lambda c: c - surf(0.0, 0.0, 0.0).lerp(surf(180.0, 0.0, 0.0), 0.5)
	axis = surf(0.0, 1.0, 0.0) - surf(0.0, 0.0, 0.0)
	flat = lambda c: centre(c) - axis * (centre(c).dot(axis) / axis.length_squared)
	add(group, material, verts, outward(verts, faces, flat), bone, smooth)


def wraps(group, material, surf, v0, v1, n, h, bone, segs=10, slant=0.0):
	"""Overlapping bandage turns from v0 to v1 along a limb."""
	mv = surf.metric(0, 0)[1]
	pitch = (v1 - v0) / n
	for k in range(n):
		tilt = slant * (1 if k % 2 else -1)
		band(group, material, surf, lambda u, k=k, tilt=tilt: v0 + pitch * k + tilt * math.cos(math.radians(u)) / mv, pitch * mv * 1.12, h + 0.003 * (k % 2), bone, segs, 0.002, False)


def hull(group, material, pts, bone, edge=None):
	"""Convex rock through the points (flat shaded)."""
	bm = bmesh.new()
	for p in pts:
		bm.verts.new(p)
	res = bmesh.ops.convex_hull(bm, input=bm.verts)
	bmesh.ops.delete(bm, geom=[g for g in res["geom_interior"] if isinstance(g, bmesh.types.BMVert)], context="VERTS")
	bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(8), verts=bm.verts, edges=bm.edges)
	bm.verts.index_update()
	verts = [v.co.copy() for v in bm.verts]
	faces = [tuple(v.index for v in f.verts) for f in bm.faces]
	bm.free()
	c = sum(verts, Vector((0, 0, 0))) / len(verts)
	add(group, material, verts, outward(verts, faces, lambda q: q - c), bone)


def rock(group, material, centre, axes, bone, chip=0.22, jitter=0.08):
	"""A chipped stone block: a box with half-axes `axes` (3 vectors), its 8 corners cut and jittered."""
	pts = []
	for sx in (-1, 1):
		for sy in (-1, 1):
			for sz in (-1, 1):
				for k in range(3):
					s = [sx, sy, sz]
					s[k] *= 1.0 - chip * random.uniform(0.6, 1.4)
					pts.append(centre + sum((axes[i] * s[i] * (1.0 + random.uniform(-jitter, jitter)) for i in range(3)), Vector((0, 0, 0))))
	hull(group, material, pts, bone)


def cone(group, material, base, direction, length, radius, bone, sides=5, flat=1.0, across=None):
	"""A spike; flat < 1 squashes it across `across` (blade-like fins)."""
	d = direction.normalized()
	ref = across if across is not None else (UP if abs(d.y) < 0.9 else FRONT)
	v = d.cross(ref).normalized()
	u = v.cross(d).normalized()
	verts = [base + (u * math.cos(2 * math.pi * s / sides) * flat + v * math.sin(2 * math.pi * s / sides)) * radius - d * 0.01 for s in range(sides)] + [base + d * length]
	c = base + d * length * 0.3
	add(group, material, verts, outward(verts, [(s, (s + 1) % sides, sides) for s in range(sides)], lambda q: q - c), bone)


# ---- cloth ---------------------------------------------------------------------------------------------------------
HIP_Y = Y(1.0)
_hw, HIP_CZ, _rz = trunk(HIP_Y)
HIP_RX, HIP_RZ = _hw + 0.02, _rz + 0.02


def hip_point(deg, y, flare=1.0, depth=1.0):
	a = math.radians(deg)
	return Vector((math.cos(a) * HIP_RX * flare, y, HIP_CZ + math.sin(a) * HIP_RZ * flare * depth))


def two_sided(group, material, verts, faces, weights, inward, smooth=True):
	"""Cloth: the cel shader culls back faces, so a mirrored copy sits 4 mm inside. inward(p) = unit vector."""
	n = len(verts)
	back = [p + inward(p) * 0.004 for p in verts]
	faces = outward(verts, faces, lambda c: -inward(c))
	add(group, material, list(verts) + back, faces + [tuple(reversed([i + n for i in f])) for f in faces], weights + weights, smooth)


def skirt_chain(deg, top, hem, flare, n=3, depth=1.0):
	"""Joint points for one skirt panel (begin() chains); flare(t) with t = 0 at the top, 1 at the hem."""
	return [hip_point(deg, top + (hem - top) * i / n, flare(i / n), depth) for i in range(n + 1)]


def skirt(group, material, chain, deg, span, top, hem, flare, cols=7, rows=5, tear=0.06, depth=1.0, trim=None, lift=0.0):
	"""A torn cloth panel hanging from the belt on a chain. trim = (material, width): a coloured band above the tears.
	lift raises the panel off the hips so layers never z-fight."""
	verts, w = [], []
	cut = [random.uniform(0.0, tear) if 0 < c < cols else 0.0 for c in range(cols + 1)]

	def at(u, t, drop=0.0):
		y = top + (hem - top) * t - drop
		p = hip_point(u, y, flare(min(1.2, t)), depth)
		d = Vector((p.x, 0, p.z - HIP_CZ)).normalized()
		return p + d * lift
	us = [deg - span * 0.5 + span * c / cols for c in range(cols + 1)]
	band_t = (trim[1] / abs(top - hem)) if trim else 0.0
	ts = [i / rows * (1.0 - band_t) for i in range(rows + 1)]
	for t in ts:
		for c, u in enumerate(us):
			lifted = cut[c] / abs(top - hem) if t == ts[-1] else 0.0
			verts.append(at(u, t - lifted))
			w.append(chain_weight(chain, t))
	n = cols + 1
	faces = [(r * n + c, r * n + c + 1, (r + 1) * n + c + 1, (r + 1) * n + c) for r in range(rows) for c in range(cols)]
	inward = lambda p: Vector((-p.x, 0, HIP_CZ - p.z)).normalized() if abs(p.x) + abs(p.z - HIP_CZ) > 1e-6 else Vector((0, 0, -1))
	last = rows * n
	edge_v, edge_w = [verts[last + c].copy() for c in range(n)], [w[last + c] for c in range(n)]
	base_i = n
	if trim:
		for c, u in enumerate(us):
			edge_v.append(at(u, 1.0 - cut[c] / abs(top - hem)))
			edge_w.append(chain_weight(chain, 1.0))
		band_f = [(c, c + 1, n + c + 1, n + c) for c in range(cols)]
		two_sided(group, trim[0], edge_v, band_f, edge_w, inward)
		edge_v, edge_w = edge_v[n:], edge_w[n:]
	# torn teeth under the hem, uneven
	tv, tw, tf = list(edge_v), list(edge_w), []
	for c in range(cols):
		um = (us[c] + us[c + 1]) * 0.5 + random.uniform(-0.25, 0.25) * span / cols
		tv.append(at(um, 1.0, random.uniform(0.35, 1.0) * tear))
		tw.append(chain_weight(chain, 1.0))
		tf.append((c, c + 1, base_i + c))
	two_sided(group, material, verts, faces, w, inward)
	two_sided(group, material, tv, tf, tw, inward)


def ribbon(group, material, pts, widths, across, weights, inward, tip=None, smooth=True):
	"""A flat cloth strip through pts (first part of a scarf tail); tip = (material, from index) recolours the end."""
	verts, w = [], []
	for p, wd, wt in zip(pts, widths, weights):
		verts += [p - across * wd * 0.5, p + across * wd * 0.5]
		w += [wt, wt]
	quads = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(pts) - 1)]
	cutoff = tip[1] if tip else len(quads)
	inv = lambda _p: inward
	two_sided(group, material, verts, quads[:cutoff], w, inv, smooth)
	if tip:
		two_sided(group, tip[0], verts, quads[cutoff:], w, inv, smooth)


def drape(group, material, rings, bone, segs=20, folds=0.006, thick=0.012):
	"""A wound scarf: closed rings [(y, rx, rz, cz, front dip)], outside + a turned-in rim, softly creased. Returns its
	surface (u degrees, v = ring index, h), so creases can be inked on it with line()."""
	verts = []
	ph = [random.uniform(0, 6.28) for _ in rings]
	inner = [(rings[-1][0] - 0.02, rings[-1][1] - thick, rings[-1][2] - thick, rings[-1][3], rings[-1][4])]

	def at(ring, a, f, h=0.0):
		y, rx, rz, cz, dip = ring
		hang = math.sin(a) ** 2 * (1.0 if math.sin(a) > 0.0 else 0.5)  # hangs in front, half as low behind, up on the shoulders
		return Vector((math.cos(a) * (rx + f + h), y - dip * hang + f, cz + math.sin(a) * (rz + f + h)))
	fold = lambda k, a: folds * math.sin(3 * a + ph[k])
	for k, ring in enumerate(rings + inner):
		for s in range(segs):
			a = 2 * math.pi * s / segs
			verts.append(at(ring, a, fold(k, a) if k < len(rings) else 0.0))
	faces = [(r * segs + s, r * segs + (s + 1) % segs, (r + 1) * segs + (s + 1) % segs, (r + 1) * segs + s) for r in range(len(rings)) for s in range(segs)]
	cut = (len(rings) - 1) * segs
	mid = Vector((0, 0, rings[0][3]))
	rad = lambda c: Vector((c.x - mid.x, 0, c.z - mid.z))
	add(group, material, verts, outward(verts, faces[:cut], rad) + outward(verts, faces[cut:], lambda c: UP), bone, True)

	def surf(deg, v, h):
		k = max(0, min(len(rings) - 2, int(v)))
		a = math.radians(deg)
		return at(rings[k], a, fold(k, a), h).lerp(at(rings[k + 1], a, fold(k + 1, a), h), v - k)
	surf.metric = lambda _u, _v: (math.radians(1.0) * rings[0][1], 0.035)
	return surf


# ---- head ----------------------------------------------------------------------------------------------------------
_hb = RIG["head"]
SKULL_C = Vector((0.0, _hb[1] + _hb[4] * 0.5 + 0.004, _hb[2] + _hb[5] * 0.5))
SKULL_R = Vector((0.098, _hb[4] * 0.5 + 0.012, _hb[5] * 0.5 + 0.008))


def skull(az_deg, el_deg, h=0.0):
	"""A point on the scalp: az 90 = front, el 90 = crown."""
	a, e = math.radians(az_deg), math.radians(el_deg)
	return SKULL_C + Vector((math.cos(e) * math.cos(a) * (SKULL_R.x + h), math.sin(e) * (SKULL_R.y + h), math.cos(e) * math.sin(a) * (SKULL_R.z + h)))


def hairline(d, side=-0.62, front=0.32):
	k = max(0.0, min(1.0, (d.z + 0.1) / 0.75))
	return side * (1.0 - k) + front * k


def cap(material, line_fn=hairline, h=0.0, rings=9, segs=16, group="HairCap"):
	verts, faces, grid = [], [], {}
	for r in range(rings + 1):
		el = 90.0 - 162.0 * r / rings
		for s in range(segs):
			az = 360.0 * s / segs
			e, a = math.radians(el), math.radians(az)
			d = Vector((math.cos(e) * math.cos(a), math.sin(e), math.cos(e) * math.sin(a)))
			if d.y >= line_fn(d):
				grid[(r, s)] = len(verts)
				verts.append(skull(az, el, h))
	for r in range(rings):
		for s in range(segs):
			k = [(r, s), (r, (s + 1) % segs), (r + 1, (s + 1) % segs), (r + 1, s)]
			if all(q in grid for q in k):
				faces.append(tuple(grid[q] for q in (k[1:] if r == 0 else k)))
	add(group, material, verts, outward(verts, faces, lambda c: c - SKULL_C), "Head", True)


def lock(material, base, direction, length, width, bend=Vector((0, 0, 0)), bone="Head", segs=3, flat=0.5, group="HairLocks"):
	"""A curved, tapering strand (diamond section, flattened toward the skull): bend is added along its length (t^2)."""
	d = direction.normalized()
	out = (base - SKULL_C).normalized()
	side = d.cross(out)
	side = side.normalized() if side.length > 0.1 else d.cross(FRONT).normalized()
	out = side.cross(d).normalized()
	verts, rows = [], segs
	for k in range(rows):
		t = k / rows
		c = base + d * length * t + bend * length * t * t
		w = width * (0.75 + 0.55 * t if t < 0.4 else 0.97 * (1.0 - t) / 0.6)
		verts += [c + side * w, c + out * w * flat, c - side * w, c - out * w * flat]
	verts.append(base + d * length + bend * length)
	faces = [(4 * k + s, 4 * k + (s + 1) % 4, 4 * k + 4 + (s + 1) % 4, 4 * k + 4 + s) for k in range(rows - 1) for s in range(4)]
	faces += [(4 * (rows - 1) + s, 4 * (rows - 1) + (s + 1) % 4, 4 * rows) for s in range(4)]

	def axis_out(c):
		t = max(0.0, min(1.0, (c - base).dot(d) / length))
		return c - (base + d * length * t + bend * length * t * t)
	add(group, material, verts, outward(verts, faces, axis_out), bone, True)


_face = [(Vector(p[:3]), Vector(p[3:])) for p in RIG["face"]]


def face_mark(material, strokes, width=0.004, lift=0.002):
	"""Painted strokes on the face ([(x, y) start, end] in rest space): scars (material name must contain "Scar")."""
	def on(x, y):
		return min(_face, key=lambda pn: (pn[0].x - x) ** 2 + (pn[0].y - y) ** 2)
	for (x0, y0), (x1, y1) in strokes:
		side = Vector((y1 - y0, -(x1 - x0), 0)).normalized()
		verts, n0 = [], on(x0, y0)[1]
		for s in range(7):
			t = s / 6
			x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
			p, n = on(x, y)
			w = width * math.sin(math.pi * max(0.08, min(0.92, t)))
			c = Vector((x, y, p.z)) + n.normalized() * lift
			verts += [c + side * w, c - side * w]
		faces = [(2 * s, 2 * s + 1, 2 * s + 3, 2 * s + 2) for s in range(6)]
		add("Scar", material, verts, outward(verts, faces, lambda _c: n0), "Head")


def boot(material, toe_mat, side, sole=0.056, length=0.0, tip=0.03, point=0.0):
	"""Foot and toe armour from the measured shoe box; point > 0 = a pointed sabaton tip."""
	box = RIG["feet"][side + "Foot"]
	fx = box[0] + box[3] * 0.5
	out = Vector((1.0 if side == "Left" else -1.0, 0, 0))
	heel = Vector((fx, box[1] + box[4] * 0.8, box[2] + 0.005))
	toe = Vector((fx, box[1] + 0.028, box[2] + box[5] + length))
	mid = heel.lerp(toe, 0.5)
	us = steps(0.0, 360.0, 10)
	foot = limb(heel, mid, sole, sole * 0.92, UP, out, 0.8)
	shell("Boot_" + side, material, foot, us, [0.0, 0.5, 1.0], 0.0, side + "Foot", 0.006)
	add("Boot_" + side, material, [foot(u, 0.0, 0.0) for u in us[:-1]], outward([foot(u, 0.0, 0.0) for u in us[:-1]], [tuple(range(10))], lambda _c: heel - toe), side + "Foot")
	nose = limb(mid - (toe - heel) * 0.05, toe, sole * 0.98, tip, UP, out, 0.85)
	shell("Boot_" + side, toe_mat, nose, us, [0.0, 0.5, 1.0], 0.002, side + "Toes", 0.006)
	end = [nose(u, 1.0, 0.002) for u in us[:-1]] + [toe + (toe - mid).normalized() * (0.012 + point) + Vector((0, -0.01, 0))]
	add("Boot_" + side, toe_mat, end, outward(end, [(i, (i + 1) % 10, 10) for i in range(10)], lambda c: c - mid), side + "Toes")
