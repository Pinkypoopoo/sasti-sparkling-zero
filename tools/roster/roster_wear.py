# Shared wardrobe on top of roster_parts.py for the second half of the roster: plate legs and arms, capes, long hair on spring
# chains, feather collars, masks laid on the measured face. Every fighter passes his own outlines, colours and numbers.
from roster_parts import *
from roster_parts import _face, _CHAINS


def legs(PL, ED, INK, knee=0.036, shin_h=0.012, ridge=0.012, heel=0.0, point=0.03, cuff=True, us=12):
	"""Plate boots to the knee: a closed greave, a ridged shin plate, a pointed knee cop, a sabaton."""
	for side, sgn in SIDES:
		sh = shin(side, 0.0, 0.0, 1.0, 0.9)
		calf = lambda t: shin_h + 0.014 * math.sin(math.pi * min(1.0, max(0.0, t * 1.1)))
		shell("Greave", PL, sh, steps(-180, 180, us), [0.04, 0.32, 0.6, 0.98], lambda u, v: calf(v), side + "LowerLeg", 0.0)
		plate("Greave", PL, ED, sh, [(-50, 0.3), (0, 0.4), (50, 0.3), (56, 0.62), (30, 0.92), (0, 0.99), (-30, 0.92), (-56, 0.62)], side + "LowerLeg", None,
			lambda u, v: calf(v) + 0.008 + ridge * math.cos(math.radians(u)) ** 6, 0.008, 0.007)
		plate("Knee", PL, ED, sh, [(-70, 0.1), (-40, -0.04), (0, -0.2), (40, -0.04), (70, 0.1), (44, 0.25), (0, 0.38), (-44, 0.25)], side + "LowerLeg", 0.0,
			lambda u, v: knee + 0.018 * math.cos(math.radians(u)) ** 6, 0.01, 0.009)
		if cuff:
			band("Greave", INK, sh, lambda u: 0.42, 0.012, 0.017, side + "LowerLeg", 10, 0.001, False)
		boot(PL, ED if point > 0.02 else PL, side, 0.048, 0.016, 0.022, point)
		if heel > 0.0:
			cone("Boot_" + side, PL, B[side + "Foot"] + Vector((0, -0.05, -0.05)), Vector((0, -1, -0.15)), heel, 0.02, side + "Foot", 5)


def bracers(PL, ED, WR, wing=0.0, turns=5, hand=True, h=0.018):
	"""Wrapped forearm under a two-piece vambrace; wing > 0 lets its point stand out past the elbow."""
	for side, sgn in SIDES:
		fa = forearm(side)
		if turns:
			wraps("Wraps", WR, fa, 0.1, 0.98, turns, 0.004, side + "LowerArm", 8, 0.006)
		plate("Vambrace", PL, ED, fa, [(-70, 0.3), (-40, 0.06), (0, -0.06 - wing), (40, 0.06), (70, 0.3), (52, 0.54), (0, 0.62), (-52, 0.54)],
			side + "LowerArm", 0.005, lambda u, v: h + 0.008 + 0.05 * wing * max(0.0, 0.3 - v), 0.008, 0.006)
		plate("Vambrace", PL, ED, fa, [(-62, 0.56), (0, 0.6), (62, 0.56), (70, 0.82), (40, 0.98), (0, 1.05), (-40, 0.98), (-70, 0.82)], side + "LowerArm", 0.005, h, 0.007, 0.006)
		if hand:
			glove(side, PL, ED, WR)


def glove(side, PL, ED, WR):
	hd, mp = B[side + "Hand"], B[side + "MiddleProximal"]
	palm = limb(hd, mp, 0.031, 0.036, UP, FRONT, 1.2)
	shell("Glove", WR, palm, steps(0, 360, 10), [-0.1, 0.4, 0.85], 0.0, side + "Hand", 0.0)
	plate("Vambrace", PL, ED, palm, [(-50, 0.0), (0, -0.05), (50, 0.0), (42, 0.62), (0, 0.78), (-42, 0.62)], side + "Hand", 0.0, 0.012, 0.006, 0.005)


def pauldron(side, PL, ED, rows, bone=None):
	"""Lames over the shoulder, u = 0 up: rows of (v0, v1, half span degrees, height, point past the edge)."""
	ua = upper_arm(side)
	for v0, v1, span, h, tip in rows:
		plate("Pauldron", PL, ED, ua, [(-span, v0), (0, v0 - 0.05), (span, v0), (span * 0.95, v1 - 0.02), (span * 0.5, v1 + tip * 0.4), (0, v1 + tip), (-span * 0.5, v1 + tip * 0.4), (-span * 0.95, v1 - 0.02)],
			bone or side + "UpperArm", 0.0, h, 0.009, 0.008)


def sheet(group, OUT_M, IN_M, at, chain_u, cols, rows, tear=0.0, trim=None, inside=0.005, t_of=lambda t: t):
	"""Hanging cloth: at(u, t) -> point, u and t in 0..1. chain_u = [(u, chain name)...]: each column follows the two nearest
	chains. OUT_M outside, IN_M lining. tear = share of the length its hem teeth hang down, trim = (material, rows from the hem)."""
	def weigh(u, t):
		lo = max([c for c in chain_u if c[0] <= u] or [chain_u[0]], key=lambda c: c[0])
		hi = min([c for c in chain_u if c[0] >= u] or [chain_u[-1]], key=lambda c: c[0])
		k = 0.0 if hi[0] == lo[0] else (u - lo[0]) / (hi[0] - lo[0])
		out = {}
		for name, share in ((lo[1], 1.0 - k), (hi[1], k)):
			for bone, w in chain_weight(name, t_of(t)).items():
				if w * share > 0.02:
					out[bone] = out.get(bone, 0.0) + w * share
		total = sum(out.values())
		return {b: w / total for b, w in out.items()}
	cut = [1.0 - (random.uniform(0.0, tear) if 0 < c < cols else 0.0) for c in range(cols + 1)]
	verts, ws = [], []
	for r in range(rows + 1):
		for c in range(cols + 1):
			u, t = c / cols, r / rows
			t = t * cut[c] if r == rows else t
			verts.append(at(u, t))
			ws.append(weigh(u, t))
	n = cols + 1
	quads = [(r * n + c, r * n + c + 1, (r + 1) * n + c + 1, (r + 1) * n + c) for r in range(rows) for c in range(cols)]
	teeth = []
	if tear > 0.0:
		for c in range(cols):
			u = (c + random.uniform(0.3, 0.7)) / cols
			verts.append(at(u, 1.0 + random.uniform(0.4, 1.0) * tear))
			ws.append(weigh(u, 1.0))
			teeth.append((rows * n + c, rows * n + c + 1, len(verts) - 1))
	# Outward = away from the body axis at the hips.
	axis = lambda c: Vector((c.x, 0, c.z - HIP_CZ - 0.02))
	faces = outward(verts, quads + teeth, axis)
	k = trim[1] * cols if trim else 0
	body, edge = (faces[: len(quads) - k], faces[len(quads) - k:]) if trim else (faces, [])
	add(group, OUT_M, verts, body, ws, True)
	if edge:
		add(group, trim[0], verts, edge, ws, True)
	back = []
	for v in verts:
		d = axis(v)
		back.append(v - (d.normalized() * inside if d.length > 1e-6 else Vector((0, 0, 0))))
	add(group + "Lining", IN_M, back, [tuple(reversed(f)) for f in faces], ws, True)


def strand(HAIR, name, w0, w1, n=8, across=Vector((1, 0, 0)), thick=0.5, group="HairLong", tip=0.1):
	"""A long lock along a spring chain: a flattened diamond tube, wide in the middle, pointed at the end."""
	_parent, pts = _CHAINS[name]
	def along(t):
		x = min(0.9999, t) * (len(pts) - 1)
		return pts[int(x)].lerp(pts[int(x) + 1], x - int(x))
	verts, ws = [], []
	for i in range(n + 1):
		t = i / n
		c = along(t)
		d = (along(min(1.0, t + 0.05)) - along(max(0.0, t - 0.05))).normalized()
		a = (across - d * across.dot(d)).normalized()
		b = d.cross(a)
		w = (w0 + (w1 - w0) * t) * (min(1.0, 0.7 + t * 1.2) if t < 0.6 else max(0.02, 1.0 - ((t - 0.6) / 0.4) ** 1.6 * (1.0 - tip)))
		verts += [c + a * w, c + b * w * thick, c - a * w, c - b * w * thick]
		ws += [chain_weight(name, t)] * 4
	faces = [(4 * i + s, 4 * i + (s + 1) % 4, 4 * i + 4 + (s + 1) % 4, 4 * i + 4 + s) for i in range(n) for s in range(4)]
	mids = [sum((verts[4 * i + s] for s in range(4)), Vector((0, 0, 0))) / 4 for i in range(n + 1)]
	add(group, HAIR, verts, outward(verts, faces, lambda q: q - min(mids, key=lambda m: (m - q).length)), ws, True)


def feather(M, base, d, length, width, bone, up=UP, group="Feathers"):
	"""A flat pointed blade with a raised quill."""
	d = d.normalized()
	side = d.cross(up).normalized()
	n = side.cross(d).normalized()
	v = [base, base + d * length * 0.35 + side * width, base + d * length, base + d * length * 0.35 - side * width, base + d * length * 0.4 + n * width * 0.35, base + d * length * 0.35 - n * width * 0.15]
	f = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (0, 5, 1), (1, 5, 2), (2, 5, 3), (3, 5, 0)]
	c = base + d * length * 0.38 + n * width * 0.08
	add(group, M, v, outward(v, f, lambda q: q - c), bone)


def face_z(x, y, r=0.016):
	near = [p.z for p, _n in _face if (p.x - x) ** 2 + (p.y - y) ** 2 < r * r]
	if near:
		return max(near)
	p = min(_face, key=lambda q: (q[0].x - x) ** 2 + (q[0].y - y) ** 2)[0]
	return p.z - 1.2 * max(0.0, math.hypot(p.x - x, p.y - y) - r)


EYE_Y = B["LeftEye"].y
FX = B["Head"].x


def face_surf(lift):
	"""A surface over the measured face: u = metres left of the nose, v = metres above the eye line."""
	def surf(u, v, h):
		x, y = FX + u, EYE_Y + v
		return Vector((x + u * 6.0 * (lift + h) * 0.5, y, face_z(x, y) + lift + h))
	surf.metric = lambda _u, _v: (1.0, 1.0)
	return surf


def mask(M, half_w, top, bottom, lift=0.012, cols=12, rows=14, brow=0.0, rim_mat=None):
	"""A smooth mask: half_w(v) = its half width at height v (metres from the eye line)."""
	srf = face_surf(lift)
	verts = []
	for r in range(rows + 1):
		v = top + (bottom - top) * r / rows
		for c in range(cols + 1):
			k = -1.0 + 2.0 * c / cols
			u = k * half_w(v)
			p = srf(u, v, brow * max(0.0, 1.0 - abs(v - 0.028) / 0.014))
			verts.append(p - Vector((0, 0, 0.012 * abs(k) ** 4)))
	# One smoothing pass keeps the nose and brow, drops the eye sockets.
	n = cols + 1
	z = [p.z for p in verts]
	for r in range(1, rows):
		for c in range(1, cols):
			i = r * n + c
			verts[i].z = max(z[i], (z[i - 1] + z[i + 1] + z[i - n] + z[i + n]) * 0.25)
	faces = [(r * n + c, r * n + c + 1, (r + 1) * n + c + 1, (r + 1) * n + c) for r in range(rows) for c in range(cols)]
	add("Mask", M, verts, outward(verts, faces, lambda _c: FRONT), "Head", True)
	rim = [c for c in range(n)] + [r * n + cols for r in range(1, rows + 1)] + [rows * n + c for c in range(cols - 1, -1, -1)] + [r * n for r in range(rows - 1, 0, -1)]
	ev = [verts[i] for i in rim] + [verts[i] - Vector((0, 0, 0.014)) for i in rim]
	m = len(rim)
	mid = sum(ev, Vector((0, 0, 0))) / len(ev)
	add("Mask", rim_mat or M, ev, outward(ev, [(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)], lambda q: Vector((q.x - mid.x, q.y - mid.y, 0))), "Head")
	if rim_mat: # a drawn edge on the front too, so the mask never melts into the skin beside it
		edge = [verts[i] + Vector((0, 0, 0.0015)) for i in rim]
		inner = [e + (Vector((mid.x, mid.y, e.z)) - e).normalized() * 0.0045 for e in edge]
		add("Mask", rim_mat, edge + inner, outward(edge + inner, [(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)], lambda _c: FRONT), "Head")

	def on(u, v, h=0.0):
		"""The mask's own height at (u, v), for paint on it."""
		best = sorted(verts, key=lambda p: (p.x - (FX + u)) ** 2 + (p.y - (EYE_Y + v)) ** 2)[:3]
		return Vector((FX + u, EYE_Y + v, max(p.z for p in best) + 0.002 + h))
	return on


def paint(M, on, polys, h=0.0, group="MaskPaint"):
	"""Flat shapes on a mask: polygons [(u, v)...], fanned from their middle so they follow it."""
	for poly in polys:
		dense = []
		for a, b in zip(poly, poly[1:] + poly[:1]):
			dense += [((a[0] * (2 - i) + b[0] * i) / 2, (a[1] * (2 - i) + b[1] * i) / 2) for i in range(2)]
		cu, cv = sum(p[0] for p in dense) / len(dense), sum(p[1] for p in dense) / len(dense)
		v = [on(p[0], p[1], h) for p in dense] + [on(cu, cv, h + 0.001)]
		n = len(dense)
		add(group, M, v, outward(v, [(i, (i + 1) % n, n) for i in range(n)], lambda _c: FRONT), "Head")


def stroke(M, on, pts, width, h=0.0, group="MaskPaint"):
	"""A painted line on a mask through [(u, v)...]."""
	for a, b in zip(pts, pts[1:]):
		d = Vector((b[0] - a[0], b[1] - a[1], 0)).normalized()
		s = Vector((-d.y, d.x, 0)) * width * 0.5
		n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.008))
		v = []
		for i in range(n + 1):
			u, w = a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n
			v += [on(u + s.x, w + s.y, h), on(u - s.x, w - s.y, h)]
		add(group, M, v, outward(v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n)], lambda _c: FRONT), "Head")


def mirrored(polys):
	return polys + [[(-u, v) for u, v in p] for p in polys]


def corset(PL, ED, rows, bone_of, h=0.014, group="Corset"):
	"""Rows of pointed lames round the front of the trunk: (y_top, y_bottom, dip at the middle, half span)."""
	for y0, y1, dip, span in rows:
		for flip in (1, -1):
			m = lambda u: 90 + flip * u
			plate(group, PL, ED, trunk_surf, [(m(0), Y(y0 - dip)), (m(span * 0.5), Y(y0)), (m(span), Y(y0 - dip * 0.3)), (m(span), Y(y1)), (m(span * 0.5), Y(y1 - dip * 0.2)), (m(0), Y(y1 - dip))],
				bone_of(y0), 0.0, lambda u, v: h + 0.01 * max(0.0, math.sin(math.radians(u))) ** 10, 0.007, 0.006)
