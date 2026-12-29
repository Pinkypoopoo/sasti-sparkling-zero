extends RefCounted

# The parts the ruin and the far city are made of. All our own, from numbers. Metres, foot at y = 0, front toward +z.
const Ink := preload("res://world_lab/ink_mesh.gd")
var rng := RandomNumberGenerator.new()

func _at(p: Vector3, turn: float = 0.0, s: Vector3 = Vector3.ONE) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn).scaled_local(s), p)

# A bundle of round shafts in plan: what makes a pillar gothic.
static func bundle(r: float, y: float, lobes: int = 8, per: int = 4, deep: float = 0.20) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n: int = lobes * per
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		var k: float = absf(sin(a * float(lobes) * 0.5))
		var big: float = 1.0 if int(float(i) / float(per)) % 2 == 0 else 0.82
		var q: float = r * (1.0 - deep + deep * pow(k, 0.55)) * big
		out.append(Vector3(cos(a) * q, y, sin(a) * q))
	return out

# whole = height up to the capital; broken: it ends in a torn stump instead
func pier(high: float, r: float, broken: bool) -> Ink:
	var m := Ink.new()
	for s in [[r * 2.1, 0.0, 0.55], [r * 1.75, 0.55, 0.45]]:
		m.lathe(Transform3D(Basis.IDENTITY, Vector3(0, s[1], 0)), [Vector2(s[0], 0.0), Vector2(s[0], s[2] - 0.12), Vector2(s[0] - 0.12, s[2])], 8, true, PI / 8.0)
	m.lathe(_at(Vector3(0, 1.0, 0)), [Vector2(r * 1.45, 0.0), Vector2(r * 1.5, 0.12), Vector2(r * 1.38, 0.26), Vector2(r * 1.16, 0.34)], 24)
	var rings: Array = []
	var top: float = high - (0.0 if broken else 1.5)
	var steps: int = maxi(3, int(top / 1.6))
	for i in range(steps + 1):
		rings.append(bundle(r, lerpf(1.3, top, float(i) / float(steps))))
	if broken:
		var last: Array = rings[-1]
		var lean: float = rng.randf() * TAU
		for i in range(last.size()):
			var a: float = TAU * float(i) / float(last.size())
			last[i] += Vector3.UP * (sin(a + lean) * r * 1.3 + rng.randf_range(-0.55, 0.55))
	m.loft(rings, false, not broken)
	if broken:
		m.torn(rings[-1])
	else: # a capital of leaves and the slab the ribs stand on
		m.lathe(_at(Vector3(0, top - 0.10, 0)), [Vector2(r * 1.0, 0.0), Vector2(r * 1.12, 0.08), Vector2(r * 1.0, 0.18)], 24)
		for i in range(12):
			var a: float = TAU * float(i) / 12.0
			var out := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-out.z, 0, out.x)
			var foot: Vector3 = out * r * 0.86 + Vector3.UP * (top + 0.06)
			var tip: Vector3 = out * r * 1.62 + Vector3.UP * (top + 0.95)
			var knee: Vector3 = out * r * 1.12 + Vector3.UP * (top + 0.78)
			m.tri(foot - side * r * 0.24, knee - side * r * 0.26, tip)
			m.tri(foot + side * r * 0.24, tip, knee + side * r * 0.26)
			m.tri(foot - side * r * 0.24, tip, foot + side * r * 0.24)
			m.tri(knee - side * r * 0.26, knee + side * r * 0.26, tip)
		m.lathe(_at(Vector3(0, top + 0.9, 0)), [Vector2(r * 1.3, 0.0), Vector2(r * 1.7, 0.18), Vector2(r * 1.7, 0.42), Vector2(r * 1.55, 0.6)], 8, true, PI / 8.0)
	return m

# Half of a pointed arch, from the pillar (x = 0) to the tip (x = span / 2), the centre of its circle on the other side.
static func rib_way(span: float, rise: float, until: float = 1.0, n: int = 18) -> Array[Vector3]:
	var half: float = span * 0.5
	var r: float = (half * half + rise * rise) / (2.0 * half)
	var whole: float = asin(clampf(rise / r, -1.0, 1.0))
	if rise > r:
		whole = PI - whole
	var out: Array[Vector3] = []
	for i in range(n + 1):
		var a: float = whole * until * float(i) / float(n)
		out.append(Vector3(r - cos(a) * r, sin(a) * r, 0.0))
	return out

const RIB: Array = [Vector2(-0.42, 0.0), Vector2(-0.42, -0.30), Vector2(-0.24, -0.42), Vector2(-0.16, -0.72), Vector2(0.16, -0.72), Vector2(0.24, -0.42), Vector2(0.42, -0.30), Vector2(0.42, 0.0)]

func rib(span: float, rise: float, until: float, thick: float = 1.0) -> Ink:
	var m := Ink.new()
	var way: Array[Vector3] = rib_way(span, rise, until)
	if until < 1.0:
		way[-1] += Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.3), 0.0)
	var sec: Array = []
	for p in RIB:
		sec.append(p * thick)
	m.sweep(sec, way, Vector3(0, 0, 1))
	return m

# The outline of a pointed window, counter-clockwise from the lower left.
static func lancet(w: float, spring: float, rise: float, n: int = 7) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(w * 0.5, 0.0)])
	var side: Array[Vector3] = rib_way(w, rise, 1.0, n)
	for p in side:
		out.append(Vector2(w * 0.5 - p.x, spring + p.y))
	for i in range(side.size() - 2, -1, -1):
		out.append(Vector2(-w * 0.5 + side[i].x, spring + side[i].y))
	out.append(Vector2(-w * 0.5, 0.0))
	return out

# A wall with one pointed opening: the four parts round it, a splayed frame, mullions and a small rose in the head.
func bay(w: float, high: float, deep: float, open_w: float, sill: float, spring: float, rise: float, lights: int = 2, back: bool = false) -> Ink:
	var m := Ink.new()
	var hole: PackedVector2Array = lancet(open_w, spring, rise)
	for i in range(hole.size()):
		hole[i].y += sill
	var h: float = w * 0.5
	m.box(_at(Vector3(0, sill * 0.5, 0)), Vector3(w, sill, deep))
	var right := PackedVector2Array([Vector2(h, sill), Vector2(h, high), Vector2(0.0, high)])
	var left := PackedVector2Array([Vector2(0.0, high), Vector2(-h, high), Vector2(-h, sill)])
	var tip: int = int(float(hole.size() - 1) * 0.5)
	for i in range(tip, -1, -1):
		right.append(hole[i])
	for i in range(hole.size() - 1, tip - 1, -1):
		left.append(hole[i])
	m.slab(_at(Vector3.ZERO), right, deep)
	m.slab(_at(Vector3.ZERO), left, deep)
	for z in ([1.0, -1.0] if not back else [1.0]): # the frame stands out
		var way: Array = []
		for p in hole:
			way.append(Vector3(p.x, p.y, z * deep * 0.5))
		var f: float = clampf(open_w * 0.055, 0.08, 1.4)
		m.sweep([Vector2(-f, -f * 2.2), Vector2(-f, 0.0), Vector2(f, 0.0), Vector2(f, -f)] if z > 0.0 else [Vector2(-f, -f), Vector2(-f, 0.0), Vector2(f, 0.0), Vector2(f, -f * 2.2)], way, Vector3(0, 0, 1))
	if lights > 1:
		var bar: float = clampf(open_w * 0.03, 0.05, 0.8)
		for i in range(1, lights):
			var x: float = -open_w * 0.5 + open_w * float(i) / float(lights)
			m.box(_at(Vector3(x, sill + spring * 0.5 + rise * 0.10, 0)), Vector3(bar * 2.0, spring + rise * 0.20, bar * 2.0))
		for i in range(lights):
			var x: float = -open_w * 0.5 + open_w * (float(i) + 0.5) / float(lights)
			var small: Array = []
			for p in lancet(open_w / float(lights) - bar, 0.0, rise * 0.42, 5):
				small.append(Vector3(p.x + x, p.y + sill + spring, 0.0))
			m.sweep([Vector2(-bar, -bar), Vector2(-bar, bar), Vector2(bar, bar), Vector2(bar, -bar)], small, Vector3(0, 0, 1))
		var rose: Array = []
		var rr: float = open_w * 0.15
		for i in range(17):
			var a: float = TAU * float(i) / 16.0
			rose.append(Vector3(cos(a) * rr, sill + spring + rise * 0.62 + sin(a) * rr, 0.0))
		m.sweep([Vector2(-bar, -bar), Vector2(-bar, bar), Vector2(bar, bar), Vector2(bar, -bar)], rose, Vector3(0, 0, 1))
		for i in range(6):
			var a: float = TAU * float(i) / 6.0
			m.box(Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(0, sill + spring + rise * 0.62, 0) + Vector3(cos(a), sin(a), 0) * rr * 0.5), Vector3(rr, bar * 1.2, bar * 1.2))
	return m

# A slim tower-let with hooks up its edges.
func pinnacle(high: float, w: float) -> Ink:
	var m := Ink.new()
	m.box(_at(Vector3(0, high * 0.19, 0)), Vector3(w, high * 0.38, w))
	m.box(_at(Vector3(0, high * 0.395, 0)), Vector3(w * 1.25, high * 0.03, w * 1.25))
	for i in range(4):
		var a: float = PI * 0.5 * float(i)
		m.slab(Transform3D(Basis(Vector3.UP, a), Basis(Vector3.UP, a) * Vector3(0, high * 0.41, w * 0.53)), PackedVector2Array([Vector2(w * 0.58, 0), Vector2(0, high * 0.17), Vector2(-w * 0.58, 0)]), w * 0.14)
	m.lathe(_at(Vector3(0, high * 0.41, 0)), [Vector2(w * 0.62, 0.0), Vector2(w * 0.03, high * 0.55)], 4, true, PI / 4.0)
	for i in range(4):
		var a: float = PI * 0.5 * float(i) + PI / 4.0
		for k in range(4):
			var t: float = 0.12 + 0.2 * float(k)
			var r: float = lerpf(w * 0.62, w * 0.03, t)
			m.box(Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3(0, 0, 1), 0.7), Vector3(cos(a) * r, high * (0.41 + 0.55 * t), sin(a) * r)), Vector3(w * 0.26, w * 0.12, w * 0.12) * (1.1 - 0.5 * t))
	m.lathe(_at(Vector3(0, high * 0.945, 0)), [Vector2(w * 0.04, 0), Vector2(w * 0.17, high * 0.018), Vector2(w * 0.03, high * 0.036), Vector2(w * 0.01, high * 0.055)], 6)
	return m

# The great bell. Lip at y = 0, 2 r wide, with raised bands, a torn piece out of the lip and a long crack.
func bell(r: float) -> Ink:
	var m := Ink.new()
	m.smooth_deg = 40.0
	var out: Array = [Vector2(0.93, 0.0), Vector2(1.0, 0.02), Vector2(1.02, 0.07), Vector2(0.97, 0.13), Vector2(0.905, 0.17), Vector2(0.91, 0.19), Vector2(0.885, 0.21), Vector2(0.80, 0.34), Vector2(0.735, 0.50), Vector2(0.695, 0.66),
		Vector2(0.71, 0.675), Vector2(0.71, 0.71), Vector2(0.69, 0.725), Vector2(0.675, 0.86), Vector2(0.695, 0.875), Vector2(0.695, 0.905), Vector2(0.67, 0.92), Vector2(0.655, 1.06), Vector2(0.60, 1.17), Vector2(0.48, 1.24), Vector2(0.28, 1.275), Vector2(0.10, 1.285)]
	var n: int = 56
	var rings: Array = []
	for p in out:
		rings.append(Ink.circle(p.x * r, n, p.y * r))
	var inner: Array = []
	for p in [Vector2(0.93, 0.0), Vector2(0.86, 0.10), Vector2(0.72, 0.34), Vector2(0.62, 0.66), Vector2(0.56, 1.02), Vector2(0.30, 1.14), Vector2(0.02, 1.16)]:
		inner.append(Ink.circle(p.x * r, n, p.y * r))
	var bite: Array[float] = []
	for i in range(n): # what broke out of the lip
		var d: float = absf(float(i) - 9.0)
		bite.append(maxf(0.0, 0.30 - d * 0.085) * r + (rng.randf_range(0.0, 0.05) * r if d < 4.0 else 0.0))
	for ring in rings + inner:
		for i in range(n):
			var v: Vector3 = ring[i]
			if v.y < bite[i]:
				ring[i] = Vector3(v.x, bite[i], v.z)
	m.loft(rings, false, true)
	for ring in inner:
		ring.reverse()
	m.loft(inner, false, true)
	for i in range(28): # a ring of eyes shut in relief: small half-moons between the bands
		var a: float = TAU * float(i) / 28.0
		var b := Basis(Vector3.UP, -a + PI * 0.5)
		var at: Vector3 = Vector3(cos(a), 0, sin(a)) * r * 0.69 + Vector3.UP * r * 0.79
		m.slab(Transform3D(b, at), PackedVector2Array([Vector2(-0.055, 0.02) * r, Vector2(-0.03, -0.012) * r, Vector2(0, -0.022) * r, Vector2(0.03, -0.012) * r, Vector2(0.055, 0.02) * r, Vector2(0.0, 0.004) * r]), r * 0.05)
	for i in range(3): # the crown it hung from
		var a: float = PI * float(i) / 3.0
		var way: Array = []
		for k in range(11):
			var t: float = PI * float(k) / 10.0
			way.append(Vector3(cos(a) * cos(t) * r * 0.30, r * 1.26 + sin(t) * r * 0.30, sin(a) * cos(t) * r * 0.30))
		m.sweep([Vector2(-0.05, -0.05) * r, Vector2(-0.05, 0.05) * r, Vector2(0.05, 0.05) * r, Vector2(0.05, -0.05) * r], way, Vector3(-sin(a), 0, cos(a)))
	return m

# The lip of the bell and the tongue in it. down = where the ground is, seen from the bell.
func bell_mouth(r: float, down: Vector3) -> Ink:
	var m := Ink.new()
	m.smooth_deg = 50.0
	var rings: Array = []
	for p in [Vector2(0.86, 0.075), Vector2(0.925, -0.012), Vector2(1.0, 0.004), Vector2(1.036, 0.05), Vector2(1.03, 0.085)]:
		rings.append(Ink.circle(p.x * r, 56, p.y * r))
	for ring in rings: # the piece that broke out
		for i in range(56):
			var d: float = absf(float(i) - 9.0)
			if d < 4.0:
				ring[i] = Vector3(ring[i].x, ring[i].y + maxf(0.0, 0.30 - d * 0.085) * r, ring[i].z)
	m.loft(rings, false, true)
	var go: Vector3 = (Vector3.DOWN * 0.9 + down * 0.42).normalized()
	var top := Vector3(0, r * 1.05, 0)
	var way: Array = []
	for t in [0.0, 0.35, 0.66, 0.80, 0.86, 0.94, 1.02, 1.06, 1.16]:
		way.append(top + go * r * 1.02 * float(t))
	var sec: Array = []
	for i in range(12):
		sec.append(Vector2.from_angle(-TAU * float(i) / 12.0))
	var wide: Array = [0.035, 0.040, 0.050, 0.075, 0.135, 0.165, 0.135, 0.07, 0.045]
	m.sweep(sec, way, Vector3(1, 0, 0), func(t: float) -> float: return float(wide[clampi(int(roundf(t * 8.0)), 0, 8)]) * r)
	return m

# Grave stones of this place: 0 slab with a pointed head, 1 a ring on a stake (a fallen halo), 2 a cross in a ring, 3 a small bell gable
func grave(kind: int) -> Ink:
	var m := Ink.new()
	match kind:
		0:
			m.slab(_at(Vector3(0, -0.3, 0)), lancet(0.9, 1.05, 0.62, 6), 0.20)
			var f: Array = []
			for p in lancet(0.62, 0.85, 0.44, 6):
				f.append(Vector3(p.x, p.y, 0.10))
			m.sweep([Vector2(-0.03, -0.03), Vector2(-0.03, 0.03), Vector2(0.03, 0.03), Vector2(0.03, -0.03)], f, Vector3(0, 0, 1))
		1, 2:
			m.box(_at(Vector3(0, 0.75, 0)), Vector3(0.20, 2.1, 0.16), 0.8)
			var ring: Array = []
			var gap: int = 13 if kind == 1 else 17
			for i in range(gap):
				var a: float = TAU * float(i) / 16.0 + 0.6
				ring.append(Vector3(cos(a) * 0.52, 1.95 + sin(a) * 0.52, 0))
			m.sweep([Vector2(-0.07, -0.08), Vector2(-0.07, 0.08), Vector2(0.07, 0.08), Vector2(0.07, -0.08)], ring, Vector3(0, 0, 1))
			if kind == 2:
				m.box(_at(Vector3(0, 1.95, 0)), Vector3(1.7, 0.17, 0.14))
				m.box(_at(Vector3(0, 2.2, 0)), Vector3(0.17, 1.4, 0.14))
			m.box(_at(Vector3(0, 0.0, 0)), Vector3(0.7, 0.35, 0.6), 0.8)
		_:
			for x in [-0.55, 0.55]:
				m.box(_at(Vector3(x, 1.0, 0)), Vector3(0.24, 2.4, 0.3), 0.9)
			m.slab(_at(Vector3(0, 2.15, 0)), PackedVector2Array([Vector2(0.85, 0), Vector2(0, 0.95), Vector2(-0.85, 0)]), 0.34)
			m.lathe(_at(Vector3(0, 1.45, 0)), [Vector2(0.24, 0), Vector2(0.20, 0.10), Vector2(0.15, 0.32), Vector2(0.05, 0.42)], 12)
	return m

# A stone with flat broken sides.
func rock(size: Vector3, cuts: int = 9) -> Ink:
	var m := Ink.new()
	m.crease_deg = 12.0
	m.smooth_deg = 8.0
	var planes: Array[Plane] = []
	for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		planes.append(Plane((d + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.25, 0.25))).normalized(), rng.randf_range(0.36, 0.5)))
	for i in range(cuts):
		planes.append(Plane(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf_range(0.42, 0.58)))
	hull(m, planes, size)
	return m

# The solid inside a set of planes.
static func hull(m: Ink, planes: Array[Plane], size: Vector3) -> void:
	for i in range(planes.size()):
		var p: Plane = planes[i]
		var u: Vector3 = p.normal.cross(Vector3.UP if absf(p.normal.y) < 0.9 else Vector3.RIGHT).normalized()
		var w: Vector3 = p.normal.cross(u)
		var poly: Array[Vector3] = []
		for q in [Vector2(-9, -9), Vector2(9, -9), Vector2(9, 9), Vector2(-9, 9)]:
			poly.append(p.normal * p.d + u * q.x + w * q.y)
		for j in range(planes.size()):
			if j == i or poly.is_empty():
				continue
			var cut: Array[Vector3] = []
			for k in range(poly.size()):
				var a: Vector3 = poly[k]
				var b: Vector3 = poly[(k + 1) % poly.size()]
				var da: float = planes[j].distance_to(a)
				var db: float = planes[j].distance_to(b)
				if da <= 0.0:
					cut.append(a)
				if (da <= 0.0) != (db <= 0.0):
					cut.append(a.lerp(b, da / (da - db)))
			poly = cut
		for k in range(1, poly.size() - 1):
			m.tri(poly[0] * size, poly[k + 1] * size, poly[k] * size)

# One link of the chains that hold the sky up. Long side along y.
func link(high: float, w: float, thick: float) -> Ink:
	var m := Ink.new()
	var way: Array = []
	for i in range(21):
		var a: float = TAU * float(i) / 20.0
		way.append(Vector3(cos(a) * (w - thick) * 0.5, sin(a) * (w - thick) * 0.5 + signf(sin(a) + 0.0001) * (high - w) * 0.5, 0.0))
	var sec: Array = []
	for i in range(6):
		sec.append(Vector2.from_angle(-TAU * float(i) / 6.0) * thick * 0.5)
	m.sweep(sec, way, Vector3(0, 0, 1))
	return m

# --- the figure that guards the place: a hooded one without a face, wings closed like a pointed arch, both hands on a sword that stands before it.
# Its folds are ridges of the mesh, so the pen draws them. h = height of the hood. -> [stone, the dark in the hood]
func figure(h: float, broken_wing: bool = false, n: int = 64) -> Array:
	var m := Ink.new()
	m.crease_deg = 24.0
	m.smooth_deg = 22.0
	m.lathe(_at(Vector3.ZERO), [Vector2(0.30, 0.0) * h, Vector2(0.30, 0.05) * h, Vector2(0.27, 0.07) * h, Vector2(0.27, 0.10) * h], 8, true, PI / 8.0)
	var prof: Array = [[0.09, 0.235, 0.205, 1.0], [0.14, 0.205, 0.175, 0.9], [0.25, 0.172, 0.145, 0.8], [0.38, 0.150, 0.122, 0.7], [0.50, 0.138, 0.108, 0.6], [0.58, 0.128, 0.098, 0.45], [0.66, 0.142, 0.100, 0.35], [0.73, 0.158, 0.098, 0.25], [0.775, 0.140, 0.086, 0.15], [0.80, 0.085, 0.066, 0.0], [0.82, 0.050, 0.050, 0.0]]
	var rings: Array = []
	var fine: bool = n > 40
	for p in prof:
		var fold_ring: Array[Vector3] = []
		for i in range(n):
			var a: float = TAU * float(i) / float(n)
			var fold: float = absf(sin(a * 5.5 + 0.9 * sin(a * 2.0) + float(p[0]) * 1.8))
			var k: float = 1.0 + 0.20 * float(p[3]) * (pow(fold, 0.6) - 0.7)
			fold_ring.append(Vector3(cos(a) * float(p[1]) * k, p[0], sin(a) * float(p[2]) * k) * h)
		rings.append(fold_ring)
	m.loft(rings, true, true)
	# hood: rings that lean forward and close to a point behind; the opening looks down at whoever stands before it
	var hood: Array = []
	for p in [[-0.095, 0.830, 0.012, 0.020], [-0.075, 0.850, 0.045, 0.060], [-0.035, 0.868, 0.068, 0.085], [0.015, 0.872, 0.074, 0.094], [0.055, 0.862, 0.066, 0.092], [0.085, 0.848, 0.050, 0.082]]:
		var hood_ring: Array[Vector3] = []
		for i in range(20):
			var a: float = TAU * float(i) / 20.0
			var up: float = sin(a)
			hood_ring.append(Vector3(cos(a) * float(p[2]) * (1.0 - 0.25 * maxf(up, 0.0)), float(p[1]) + up * float(p[3]) * (1.25 if up > 0.0 else 0.85), p[0]) * h)
		hood.append(hood_ring)
	for i in range(hood.size()):
		(hood[i] as Array).reverse()
	m.loft(hood, true, false)
	var dark := Ink.new()
	var mouth: Array = []
	for v in hood[-1]:
		mouth.append(v * 1.0 + Vector3(0, 0, -0.006 * h))
	dark._fan(mouth, false)
	# sleeves and hands
	for s in [-1.0, 1.0]:
		var way: Array = [Vector3(s * 0.135, 0.755, 0.0) * h, Vector3(s * 0.178, 0.66, 0.045) * h, Vector3(s * 0.170, 0.585, 0.11) * h, Vector3(s * 0.105, 0.575, 0.165) * h, Vector3(s * 0.035, 0.585, 0.185) * h]
		var sec: Array = []
		for i in range(10):
			var a: float = -TAU * float(i) / 10.0
			sec.append(Vector2(cos(a), sin(a)) * h * 0.042 * (1.0 + 0.18 * float(i % 2)))
		m.sweep(sec, way, Vector3(0, 0, 1) if s > 0.0 else Vector3(0, 0, -1), func(t: float) -> float: return lerpf(1.0, 1.35, t) if t < 0.95 else 1.2)
		m.box(_at(Vector3(s * 0.012, 0.590 + s * 0.016, 0.195) * h), Vector3(0.05, 0.034, 0.045) * h, 0.8)
	# the sword
	m.slab(_at(Vector3(0, 0.075, 0.20) * h), PackedVector2Array([Vector2(0.0, 0.0) * h, Vector2(0.026, 0.05) * h, Vector2(0.030, 0.47) * h, Vector2(-0.030, 0.47) * h, Vector2(-0.026, 0.05) * h]), 0.012 * h)
	m.box(_at(Vector3(0, 0.55, 0.20) * h), Vector3(0.20, 0.022, 0.03) * h)
	m.lathe(_at(Vector3(0, 0.56, 0.20) * h), [Vector2(0.011, 0.0) * h, Vector2(0.011, 0.10) * h, Vector2(0.024, 0.112) * h, Vector2(0.024, 0.128) * h, Vector2(0.005, 0.14) * h], 8)
	# wings: three rows of long feathers, each a leaf of stone, standing closed behind the back
	for s in [-1.0, 1.0]:
		for row in range(3):
			var count: int = [9, 8, 6][row] if fine else [6, 5, 0][row]
			for i in range(count):
				if broken_wing and s > 0.0 and row < 2 and i > (3 if fine else 2):
					continue
				var t: float = float(i) / float(count - 1)
				var long: float = [0.98, 0.70, 0.42][row] * lerpf(1.0, 0.50, t) * h
				var wide: float = [0.052, 0.048, 0.044][row] * h * (1.0 if fine else 1.5)
				var turn: float = lerpf(0.02, 0.62, pow(t, 1.2)) + 0.03 * float(row)
				var leaf := PackedVector2Array([Vector2(wide * 0.35, 0), Vector2(wide * 0.95, long * 0.35), Vector2(wide * 0.90, long * 0.72), Vector2(wide * 0.35, long * 0.94), Vector2(-wide * 0.15, long), Vector2(-wide * 0.55, long * 0.86), Vector2(-wide * 0.75, long * 0.4), Vector2(-wide * 0.35, 0)])
				if s > 0.0:
					for k in range(leaf.size()):
						leaf[k].x *= -1.0
				var root := Vector3(s * (0.055 + 0.13 * t), 0.70 - 0.22 * t, -0.115 - 0.004 * float(i) + 0.022 * float(row)) * h
				var b := Basis(Vector3(0, 0, 1), -s * turn) * Basis(Vector3(0, 1, 0), s * (0.20 - 0.10 * t))
				_feather(m, Transform3D(b, root), leaf, long, 0.013 * h)
	# a ring behind the head, broken
	var ring: Array = []
	for i in range(27):
		var a: float = TAU * float(i) / 32.0 + 1.9
		ring.append(Vector3(cos(a) * 0.17, 0.905 + sin(a) * 0.17, -0.075) * h)
	m.sweep([Vector2(-0.008, -0.010) * h, Vector2(-0.008, 0.010) * h, Vector2(0.008, 0.010) * h, Vector2(0.008, -0.010) * h], ring, Vector3(0, 0, 1))
	return [m, dark]

# A leaf of stone with a crest along its middle: one half always looks another way than the other, so moon and ink divide it.
func _feather(m: Ink, at: Transform3D, leaf: PackedVector2Array, long: float, high: float) -> void:
	var tip := Vector3(leaf[4].x, leaf[4].y, 0.0)
	for side in [1.0, -1.0]: # front, back
		var crest: Array[Vector3] = []
		for k in [0.0, 0.36, 0.72]:
			crest.append(Vector3(lerpf(0.0, tip.x * 0.8, k), long * k, high * side * (1.0 - 0.45 * k)))
		crest.append(tip)
		for half in [[0, 1, 2, 3], [7, 6, 5, 5]]:
			for i in range(3):
				var a := Vector3(leaf[half[i]].x, leaf[half[i]].y, 0.0)
				var b := Vector3(leaf[half[i + 1]].x, leaf[half[i + 1]].y, 0.0)
				_out(m, at, a, b, crest[i], side)
				_out(m, at, b, crest[i + 1], crest[i], side)
			_out(m, at, Vector3(leaf[half[3]].x, leaf[half[3]].y, 0.0), tip, crest[2], side)

func _out(m: Ink, at: Transform3D, a: Vector3, b: Vector3, c: Vector3, side: float) -> void: # whichever way round, its front looks to +z * side
	if (c - a).cross(b - a).z * side >= 0.0:
		m.tri(at * a, at * b, at * c)
	else:
		m.tri(at * a, at * c, at * b)

# What a bell hangs from: a beam with iron straps that hold its crown, two pins, an eye on top for the chain. Same middle and radius as the bell.
func yoke(r: float) -> Ink:
	var m := Ink.new()
	var beam := PackedVector2Array([Vector2(1.25, 0.10), Vector2(1.10, 0.24), Vector2(0.42, 0.30), Vector2(-0.42, 0.30), Vector2(-1.10, 0.24), Vector2(-1.25, 0.10), Vector2(-1.25, -0.10), Vector2(-0.95, -0.17), Vector2(0.95, -0.17), Vector2(1.25, -0.10)])
	for i in range(beam.size()):
		beam[i] = beam[i] * r
	m.slab(_at(Vector3(0, r * 1.72, 0)), beam, r * 0.36)
	for x in [-0.34, 0.0, 0.34]: # straps down to the loops of the crown
		for z in [-0.195, 0.195]:
			m.box(_at(Vector3(x * r, r * 1.70, z * r)), Vector3(0.11, 0.70, 0.045) * r)
		m.box(_at(Vector3(x * r, r * 1.38, 0)), Vector3(0.13, 0.08, 0.44) * r)
		m.box(_at(Vector3(x * r, r * 2.03, 0)), Vector3(0.13, 0.05, 0.44) * r)
	for s in [-1.0, 1.0]:
		m.lathe(Transform3D(Basis(Vector3(0, 0, 1), -s * PI * 0.5), Vector3(s * 1.22 * r, 1.72 * r, 0)), [Vector2(0.085, 0.0) * r, Vector2(0.085, 0.16) * r, Vector2(0.13, 0.17) * r, Vector2(0.13, 0.22) * r], 10)
	var eye: Array = []
	for i in range(15):
		var a: float = TAU * float(i) / 14.0
		eye.append(Vector3(cos(a) * 0.17, 2.17 + sin(a) * 0.17, 0.0) * r)
	m.sweep([Vector2(-0.045, -0.05) * r, Vector2(-0.045, 0.05) * r, Vector2(0.045, 0.05) * r, Vector2(0.045, -0.05) * r], eye, Vector3(0, 0, 1))
	return m

# --- bones of something that was as long as the nave
func _half(m: Ink, way: Array, r: float, n: int, flat: float, thin: float = 0.25) -> void: # a bone along a way: thick at the root, thinner to the end, a knob where it begins
	var sec: Array = []
	for i in range(n):
		var a: float = -TAU * float(i) / float(n)
		sec.append(Vector2(cos(a) * flat, sin(a)) * r)
	m.sweep(sec, way, Vector3(0, 0, 1), func(t: float) -> float: return lerpf(1.0, thin, pow(t, 1.3)) * (1.35 if t < 0.04 else 1.0))

# One rib of the right side, 15 m high; the middle of the back is at x = 0. whole < 1: it broke off there.
func bone_rib(whole: float, n: int) -> Ink:
	var m := Ink.new()
	m.smooth_deg = 50.0
	m.crease_deg = 46.0
	var way: Array = []
	for i in range(n + 1):
		way.append(Vector3(0.5, 15.0, 0).bezier_interpolate(Vector3(9.5, 16.4, 0), Vector3(13.5, 5.0, 0), Vector3(5.6, -1.2, 0), whole * float(i) / float(n)))
	_half(m, way, 0.78, 9 if n > 10 else 5, 0.62, 0.34 if whole > 0.99 else 0.7)
	return m

# One joint of the back: a drum, a high thorn, two short wings. Looks along z.
func bone_back(fine: bool) -> Ink:
	var m := Ink.new()
	m.smooth_deg = 50.0
	m.lathe(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -1.7)), [Vector2(1.55, 0.0), Vector2(1.62, 0.35), Vector2(1.16, 1.0), Vector2(1.10, 1.9), Vector2(1.16, 2.5), Vector2(1.62, 3.05), Vector2(1.55, 3.4)] if fine else [Vector2(1.6, 0.0), Vector2(1.6, 3.4)], 14 if fine else 7)
	m.slab(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.8, 0)), PackedVector2Array([Vector2(1.2, 0), Vector2(0.75, 2.6), Vector2(-0.6, 5.0), Vector2(-1.35, 5.3), Vector2(-1.0, 3.0), Vector2(-1.2, 0)]), 0.55)
	for s in [-1.0, 1.0]:
		_half(m, [Vector3(s * 0.9, 0.3, 0), Vector3(s * 2.4, 0.9, -0.2), Vector3(s * 3.9, 0.9, -0.7)], 0.62, 7 if fine else 4, 0.8, 0.35)
	return m

# The skull: the head of the living one without its skin (beast_mesh.gd). -> [bone, the dark in its eyes and its nose]
func skull(fine: bool) -> Array:
	const Beast := preload("res://world_lab/beast_mesh.gd")
	var m := Ink.new()
	m.smooth_deg = 40.0
	m.crease_deg = 34.0
	var rows: int = 30 if fine else 12
	var cols: int = 20 if fine else 10
	for part in range(2): # above, jaw
		var rings: Array = []
		for r in range(rows + 1):
			var s: float = float(r) / float(rows)
			var ring: Array[Vector3] = []
			for c in range(cols + 1):
				var a: float = PI * float(c) / float(cols)
				var v: Vector3 = Beast.skin(s, a)
				if part == 0: # sunk in between the ridges
					var hollow: float = exp(-pow((absf(rad_to_deg(PI * 0.5 - a)) - 62.0) / 14.0, 2.0) - pow((s - 0.66) / 0.10, 2.0)) + exp(-pow((absf(rad_to_deg(PI * 0.5 - a)) - 58.0) / 16.0, 2.0) - pow((s - 0.17) / 0.08, 2.0))
					v.x *= 0.92 - 0.26 * hollow
				else:
					var lip: float = Beast._track(s, Beast.LIP) - 0.4
					v = Vector3(v.x * 0.84, lip - 2.3 * pow(sin(a), 0.8) * (1.15 - 0.4 * s), v.z * 0.95)
				ring.append(v)
			rings.append(ring)
		if part == 1: # it hangs open and has sunk into the ground on one side
			for ring in rings:
				for i in range(ring.size()):
					ring[i] = Basis(Vector3.RIGHT, -0.24) * (ring[i] - Vector3(0, -2.6, -3.4)) + Vector3(0.7, -3.2, -3.4)
		for r in range(rows):
			for c in range(cols):
				if part == 0:
					m.quad(rings[r][c], rings[r][c + 1], rings[r + 1][c + 1], rings[r + 1][c])
				else:
					m.quad(rings[r][c], rings[r + 1][c], rings[r + 1][c + 1], rings[r][c + 1])
			if part == 0:
				m.quad(rings[r][0], rings[r + 1][0], rings[r + 1][cols], rings[r][cols])
			else:
				m.quad(rings[r][0], rings[r][cols], rings[r + 1][cols], rings[r + 1][0])
	for s in [-1.0, 1.0]:
		for h in [[Vector3(s * 2.7, 4.6, -6.0), Vector3(s * 4.4, 9.5, -2.0), Vector3(s * 9.0, 11.5, 6.0), Vector3(s * 7.0, 17.5, 15.0), 1.2], [Vector3(s * 4.0, 3.2, -4.4), Vector3(s * 7.2, 5.6, -1.0), Vector3(s * 9.8, 4.6, 5.0), Vector3(s * 9.4, 7.4, 11.0), 0.8]]:
			var way: Array = []
			var n: int = 12 if fine else 5
			for i in range(n + 1 - (4 if s > 0.0 and h[4] > 1.0 and fine else 0)): # one horn is broken
				way.append((h[0] as Vector3).bezier_interpolate(h[1], h[2], h[3], float(i) / float(n)))
			_half(m, way, h[4], 8 if fine else 5, 1.0, 0.5 if way.size() < n else 0.06)
		if fine:
			for i in range(13):
				var k: float = lerpf(0.34, 0.97, float(i) / 12.0)
				var at: Vector3 = Beast.skin(k, 0.0)
				var big: float = 0.9 + 0.6 * absf(sin(float(i) * 2.1)) + (1.9 if i in [5, 10] else 0.0)
				if i != 7:
					_half(m, [Vector3(at.x * s * 0.86, at.y + 0.3, at.z), Vector3(at.x * s * 0.87, at.y - big * 0.5, at.z - 0.1 * big), Vector3(at.x * s * 0.85, at.y - big, at.z + 0.2 * big)], 0.22 + 0.12 * big, 5, 1.0, 0.05)
	var dark := Ink.new()
	dark.smooth_deg = 60.0
	for s in [-1.0, 1.0]:
		for e in [[0.425, 60.0, Vector3(1.0, 1.25, 1.75)], [0.925, 48.0, Vector3(0.7, 0.5, 0.75)], [0.62, 66.0, Vector3(0.8, 0.55, 1.7)]]:
			var at: Vector3 = Beast.skin(e[0], PI * (0.5 - float(e[1]) / 180.0))
			var big: Vector3 = e[2]
			dark.lathe(Transform3D(Basis.from_scale(big), Vector3(at.x * s * 0.84, at.y, at.z)), [Vector2(0.05, -1.0), Vector2(0.7, -0.7), Vector2(1.0, 0.0), Vector2(0.7, 0.7), Vector2(0.05, 1.0)], 10)
	return [m, dark]

# Twenty steps of the great stair, 10 m up and 16 m on; under them a pointed passage.
func stair(wide: float, fine: bool) -> Ink:
	var m := Ink.new()
	var side := PackedVector2Array([Vector2(16.0, 10.0), Vector2(16.0, 8.4), Vector2(0.0, -1.6), Vector2(-0.4, -1.6), Vector2(-0.4, 0.0)])
	var n: int = 20 if fine else 5
	for i in range(n):
		side.append(Vector2(16.0 * float(i) / float(n), 10.0 * float(i + 1) / float(n)))
		side.append(Vector2(16.0 * float(i + 1) / float(n), 10.0 * float(i + 1) / float(n)))
	side.remove_at(side.size() - 1)
	m.slab(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), side, wide)
	for s in [-1.0, 1.0]: # a sloping wall on each side
		m.slab(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * (wide * 0.5 + 0.6), 0, 0)), PackedVector2Array([Vector2(-0.6, -1.8), Vector2(-0.6, 1.5), Vector2(16.0, 11.5), Vector2(16.0, 8.2)]), 1.2)
	return m

# A dead tree: every branch a bent, tapering limb that forks, twigs like cracks in the sky.
func tree(high: float, forks_to: int = 4) -> Ink:
	_forks = forks_to
	var m := Ink.new()
	m.crease_deg = 60.0
	_limb(m, Vector3(0, -0.4, 0), Vector3(0.10, 1, 0.05).normalized(), high * 0.055, high * 0.42, 0)
	for i in range(5): # roots
		var a: float = TAU * float(i) / 5.0 + rng.randf_range(-0.3, 0.3)
		var way: Array = [Vector3(0, high * 0.06, 0), Vector3(cos(a), 0.0, sin(a)) * high * 0.07 + Vector3.UP * high * 0.015, Vector3(cos(a + 0.2), -0.02, sin(a + 0.2)) * high * 0.15 - Vector3.UP * 0.1]
		_round(m, way, high * 0.035, high * 0.006, 6)
	return m

func _round(m: Ink, way: Array, r0: float, r1: float, n: int) -> void:
	var sec: Array = []
	for i in range(n):
		sec.append(Vector2.from_angle(-TAU * float(i) / float(n)))
	var go: Vector3 = ((way[-1] as Vector3) - (way[0] as Vector3)).normalized()
	var side: Vector3 = go.cross(Vector3(0.31, 0.17, 0.93)).normalized()
	m.sweep(sec, way, side, func(t: float) -> float: return lerpf(r0, r1, t))

var _forks: int = 4

func _limb(m: Ink, from: Vector3, go: Vector3, r: float, long: float, depth: int) -> void:
	var way: Array = [from]
	var at: Vector3 = from
	var dir: Vector3 = go
	var bits: int = 5 if depth < 2 else 3
	for i in range(bits):
		dir = (dir + Vector3(rng.randfn(), rng.randfn() * 0.5 + (0.10 if depth < 3 else -0.05), rng.randfn()) * (0.13 + 0.06 * float(depth))).normalized()
		at += dir * long / float(bits)
		way.append(at)
	var end_r: float = r * (0.62 if depth < _forks else 0.12)
	_round(m, way, r, end_r, [9, 7, 5, 4, 3][mini(depth, 4)])
	if depth >= _forks:
		return
	var forks: int = 3 if depth < 2 else 2
	for i in range(forks):
		var a: float = TAU * (float(i) + rng.randf()) / float(forks)
		var out := (Vector3(cos(a), 0.0, sin(a)) - dir * dir.dot(Vector3(cos(a), 0, sin(a)))).normalized()
		_limb(m, at - dir * r * 0.4, (dir * rng.randf_range(0.5, 1.1) + out).normalized(), end_r * rng.randf_range(0.62, 0.95), long * rng.randf_range(0.55, 0.85), depth + 1)
	if depth > 0 and depth < 3:
		var mid: Vector3 = way[2]
		_limb(m, mid, (dir + Vector3(rng.randfn(), 0.3, rng.randfn())).normalized(), r * 0.35, long * 0.5, depth + 2)

# --- the same things as they are drawn from afar: few planes, the same outline (yard.gd) --------------------------------------------------------------

func far_pier(high: float, r: float) -> Ink:
	var m := Ink.new()
	m.lathe(Transform3D.IDENTITY, [Vector2(r * 2.0, 0.0), Vector2(r * 2.0, 0.6), Vector2(r * 1.3, 1.1), Vector2(r * 0.92, 1.4), Vector2(r * 0.92, high - 1.5), Vector2(r * 1.65, high - 0.5), Vector2(r * 1.65, high)], 8, false, PI / 8.0)
	return m

func far_stump(high: float, r: float) -> Ink:
	var m := Ink.new()
	var top: Array[Vector3] = Ink.circle(r * 0.95, 8, high, PI / 8.0)
	for i in range(8):
		top[i].y += [0.9, 0.3, -0.5, -1.0, -0.6, 0.1, 0.8, 1.2][i]
	m.loft([Ink.circle(r * 2.0, 8, 0.0, PI / 8.0), Ink.circle(r * 2.0, 8, 0.6, PI / 8.0), Ink.circle(r * 0.95, 8, 1.4, PI / 8.0), top], false, false)
	m.torn(top)
	return m

func far_rib(span: float, rise: float, until: float, thick: float) -> Ink:
	var m := Ink.new()
	m.sweep([Vector2(-0.36, 0.0) * thick, Vector2(-0.30, -0.66) * thick, Vector2(0.30, -0.66) * thick, Vector2(0.36, 0.0) * thick], rib_way(span, rise, until, 6), Vector3(0, 0, 1))
	return m

func far_bay(w: float, high: float, deep: float, open_w: float, sill: float, spring: float, rise: float, bars: int = 1) -> Ink:
	var m := Ink.new()
	var hole: PackedVector2Array = lancet(open_w, spring, rise, 3)
	for i in range(hole.size()):
		hole[i].y += sill
	var h: float = w * 0.5
	if sill > 0.5:
		m.box(_at(Vector3(0, sill * 0.5, 0)), Vector3(w, sill, deep))
	var right := PackedVector2Array([Vector2(h, sill), Vector2(h, high), Vector2(0.0, high)])
	var left := PackedVector2Array([Vector2(0.0, high), Vector2(-h, high), Vector2(-h, sill)])
	var tip: int = int(float(hole.size() - 1) * 0.5)
	for i in range(tip, -1, -1):
		right.append(hole[i])
	for i in range(hole.size() - 1, tip - 1, -1):
		left.append(hole[i])
	m.slab(_at(Vector3.ZERO), right, deep)
	m.slab(_at(Vector3.ZERO), left, deep)
	for i in range(1, bars):
		var x: float = -open_w * 0.5 + open_w * float(i) / float(bars)
		m.box(_at(Vector3(x, sill + spring * 0.55, 0)), Vector3(open_w * 0.07, spring * 1.1, open_w * 0.07))
	return m

func far_pinnacle(high: float, w: float) -> Ink:
	var m := Ink.new()
	m.box(_at(Vector3(0, high * 0.2, 0)), Vector3(w, high * 0.4, w))
	m.lathe(_at(Vector3(0, high * 0.4, 0)), [Vector2(w * 0.72, 0.0), Vector2(w * 0.03, high * 0.6)], 4, false, PI / 4.0)
	return m

func far_link(high: float, w: float, thick: float) -> Ink:
	var m := Ink.new()
	var way: Array = []
	for i in range(9):
		var a: float = TAU * float(i) / 8.0
		way.append(Vector3(cos(a) * (w - thick) * 0.5, sin(a) * (w - thick) * 0.5 + signf(sin(a) + 0.0001) * (high - w) * 0.5, 0.0))
	m.sweep([Vector2(0.5, 0.0) * thick, Vector2(0.0, -0.5) * thick, Vector2(-0.5, 0.0) * thick, Vector2(0.0, 0.5) * thick], way, Vector3(0, 0, 1))
	return m

func far_bell(r: float) -> Ink:
	var m := Ink.new()
	m.smooth_deg = 40.0
	m.lathe(Transform3D.IDENTITY, [Vector2(0.95, 0.0) * r, Vector2(1.02, 0.07) * r, Vector2(0.80, 0.34) * r, Vector2(0.69, 0.72) * r, Vector2(0.66, 1.06) * r, Vector2(0.45, 1.24) * r, Vector2(0.10, 1.29) * r], 16, false)
	return m

# --- what stands only in the open country ----------------------------------------------------------------------------------------------------------------

# The sword of the one that fell, point down in the earth. h = from the point to the pommel.
func sword(h: float, fine: bool) -> Ink:
	var m := Ink.new()
	var w: float = h * 0.045
	m.loft([[Vector3(-w * 0.55, 0, 0), Vector3(0, 0, -w * 0.10), Vector3(w * 0.55, 0, 0), Vector3(0, 0, w * 0.10)], [Vector3(-w, h * 0.10, 0), Vector3(0, h * 0.10, -w * 0.24), Vector3(w, h * 0.10, 0), Vector3(0, h * 0.10, w * 0.24)],
		[Vector3(-w * 1.15, h * 0.74, 0), Vector3(0, h * 0.74, -w * 0.28), Vector3(w * 1.15, h * 0.74, 0), Vector3(0, h * 0.74, w * 0.28)]], true, true)
	if fine: # three teeth broken out of one edge, a long groove
		m.box(_at(Vector3(0, h * 0.50, 0)), Vector3(w * 0.34, h * 0.44, w * 0.62))
	for s in [-1.0, 1.0]: # the guard: two wings
		var way: Array = [Vector3(0, h * 0.745, 0), Vector3(s * h * 0.06, h * 0.752, 0), Vector3(s * h * 0.115, h * 0.775, 0), Vector3(s * h * 0.150, h * 0.815, 0)]
		m.sweep([Vector2(-w * 0.34, -w * 0.30), Vector2(-w * 0.34, w * 0.30), Vector2(w * 0.34, w * 0.30), Vector2(w * 0.34, -w * 0.30)], way, Vector3(0, 0, s), func(t: float) -> float: return 1.35 - 1.1 * t)
		if fine:
			for k in range(4):
				var t: float = 0.25 + 0.2 * float(k)
				var root := Vector3(s * h * 0.13 * t, h * (0.752 + 0.03 * t * t), 0)
				m.slab(Transform3D(Basis(Vector3(0, 0, 1), -s * (0.9 + 0.25 * t)), root), PackedVector2Array([Vector2(w * 0.16, 0), Vector2(w * 0.10, -h * 0.05), Vector2(0, -h * 0.075 * (1.2 - 0.6 * t)), Vector2(-w * 0.16, 0)]), w * 0.18)
	m.lathe(_at(Vector3(0, h * 0.755, 0)), [Vector2(w * 0.34, 0.0), Vector2(w * 0.28, h * 0.10), Vector2(w * 0.32, h * 0.195)], 10 if fine else 6)
	var ring: Array = []
	var many_n: int = 24 if fine else 10
	for i in range(many_n + 1):
		var a: float = TAU * float(i) / float(many_n)
		ring.append(Vector3(cos(a) * w * 0.62, h * 0.975 + sin(a) * w * 0.62, 0))
	m.sweep([Vector2(-0.16, -0.16) * w, Vector2(-0.16, 0.16) * w, Vector2(0.16, 0.16) * w, Vector2(0.16, -0.16) * w], ring, Vector3(0, 0, 1))
	return m

# Rings within rings, as in the old visions; it came down out of the sky and stands half in the ground. Eyes shut all round the rims.
func wheel(r: float, fine: bool) -> Ink:
	var m := Ink.new()
	var n: int = 56 if fine else 22
	for j in range(3):
		var b := Basis(Vector3(0.3, 1.0, 0.2).normalized(), float(j) * 1.05 + 0.3)
		var big: float = r * (1.0 - 0.17 * float(j))
		var way: Array = []
		var until: int = n + 1 if j != 1 else int(float(n) * 0.86)
		for i in range(until):
			var a: float = TAU * float(i) / float(n) + 0.8
			way.append(b * (Vector3(cos(a), sin(a), 0) * big))
		m.sweep([Vector2(-0.085, -0.030) * r, Vector2(-0.085, 0.030) * r, Vector2(0.085, 0.030) * r, Vector2(0.085, -0.030) * r], way, b * Vector3(0, 0, 1))
		if fine:
			for i in range(18 - 3 * j):
				var a: float = TAU * float(i) / float(18 - 3 * j) + 0.8
				var o := Vector3(cos(a), sin(a), 0)
				if j == 1 and i > 14:
					continue
				var t := Transform3D(b * Basis(Vector3(0, 0, 1), a - PI * 0.5) * Basis(Vector3(1, 0, 0), -PI * 0.5), b * (o * (big + 0.034 * r)))
				m.slab(t, PackedVector2Array([Vector2(-0.075, 0.0) * r, Vector2(-0.035, -0.030) * r, Vector2(0.035, -0.030) * r, Vector2(0.075, 0.0) * r, Vector2(0.035, 0.012) * r, Vector2(-0.035, 0.012) * r]), 0.022 * r)
	return m

func spire(fine: bool) -> Ink: # one high, one wide
	var m := Ink.new()
	m.lathe(Transform3D.IDENTITY, [Vector2(0.5, 0.0), Vector2(0.54, 0.02), Vector2(0.46, 0.04), Vector2(0.012, 1.0)] if fine else [Vector2(0.5, 0.0), Vector2(0.012, 1.0)], 8 if fine else 6, false, PI / 8.0)
	if fine:
		for i in range(8):
			var a: float = TAU * float(i) / 8.0 + PI / 8.0
			for k in range(9):
				var t: float = 0.09 + 0.1 * float(k)
				var r: float = lerpf(0.46, 0.012, t)
				m.box(Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3(0, 0, 1), 0.7), Vector3(cos(a) * r, 0.04 + 0.96 * t, sin(a) * r)), Vector3(0.10, 0.022, 0.05) * (1.0 - 0.5 * t))
	return m
