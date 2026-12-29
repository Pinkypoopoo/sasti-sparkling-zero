extends RefCounted

# Every plant is built from flat drawn shapes ("leaves"): strips that know how far each point is from their edge, so plant.gdshader can put an ink line of
# constant width on the edge at any distance. COLOR = tone / 5, share of the accent colour, how soft it is (moves in the wind), own number.
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _i := PackedInt32Array()
var rng := RandomNumberGenerator.new()

func begin() -> void:
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()
	_i = PackedInt32Array()

func commit() -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	a[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

# way = points along the middle, wide = half width at each, side = the broad direction
func leaf(way: Array, wide: Array, side: Vector3, tone: float, soft: float = 0.5, accent: float = 0.0, vein: float = 0.0) -> void:
	var at: int = _v.size()
	var id: float = rng.randf()
	for k in range(way.size()):
		var go: Vector3 = ((way[mini(k + 1, way.size() - 1)] as Vector3) - (way[maxi(k - 1, 0)] as Vector3)).normalized()
		var s: Vector3 = (side - go * side.dot(go)).normalized()
		var nrm: Vector3 = s.cross(go).normalized()
		for q in [-1.0, 1.0]:
			_v.append((way[k] as Vector3) + s * float(wide[k]) * q)
			_n.append(nrm)
			_c.append(Color(tone / 5.0, accent, soft, id))
			_uv.append(Vector2(q, float(k) / float(way.size() - 1)))
			_uv2.append(Vector2(maxf(float(wide[k]), 0.0005), vein))
		if k > 0:
			_i.append_array([at + k * 2 - 2, at + k * 2 - 1, at + k * 2, at + k * 2 - 1, at + k * 2 + 1, at + k * 2])

func stalk(way: Array, w0: float, w1: float, tone: float, soft: float) -> void:
	var wide: Array = []
	for k in range(way.size()):
		wide.append(lerpf(w0, w1, float(k) / float(way.size() - 1)))
	leaf(way, wide, Vector3(1, 0, 0), tone, soft)
	leaf(way, wide, Vector3(0, 0, 1), tone, soft)

static func bow(from: Vector3, out: Vector3, up: float, n: int) -> Array: # a stem that rises and leans over
	var w: Array = []
	for k in range(n + 1):
		var t: float = float(k) / float(n)
		w.append(from + out * t * t + Vector3.UP * up * (t - 0.25 * t * t * t))
	return w

func reed() -> ArrayMesh:
	begin()
	for j in range(5):
		var a: float = rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var foot: Vector3 = out * rng.randf_range(0.02, 0.22)
		var high: float = rng.randf_range(1.5, 2.3)
		if j < 3:
			var way: Array = bow(foot, out * 0.25, high, 5)
			stalk(way, 0.011, 0.007, 2.6, 0.6)
			var tip: Vector3 = way[-1]
			var go: Vector3 = (tip - (way[-2] as Vector3)).normalized()
			var head: Array = []
			for k in range(5):
				head.append(tip - go * (0.30 - 0.075 * float(k)))
			for s in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
				leaf(head, [0.010, 0.032, 0.036, 0.032, 0.008], s, 1.2, 0.6)
			leaf([tip, tip + go * 0.16], [0.006, 0.001], Vector3(1, 0, 0), 2.6, 0.6)
		for k in range(2):
			var b: float = a + rng.randf_range(-1.2, 1.2)
			var o2 := Vector3(cos(b), 0, sin(b))
			leaf(bow(foot, o2 * rng.randf_range(0.3, 0.8), high * rng.randf_range(0.6, 0.95), 6), [0.020, 0.030, 0.030, 0.026, 0.020, 0.012, 0.001], o2.cross(Vector3.UP), [2.5, 3.1, 3.6][rng.randi() % 3], 0.8, 0.0, 1.0)
	return commit()

func fern() -> ArrayMesh:
	begin()
	for j in range(7):
		var a: float = TAU * float(j) / 7.0 + rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		var side: Vector3 = out.cross(Vector3.UP)
		var way: Array = bow(Vector3.ZERO, out * rng.randf_range(0.65, 0.95), rng.randf_range(0.45, 0.75), 11)
		stalk(way, 0.010, 0.002, 1.6, 0.5)
		var t0: float = [2.6, 3.2, 3.6][rng.randi() % 3]
		for k in range(2, way.size()):
			var t: float = float(k) / float(way.size() - 1)
			var long: float = 0.20 * sin(PI * (0.12 + 0.86 * t)) + 0.02
			var go: Vector3 = ((way[k] as Vector3) - (way[k - 1] as Vector3)).normalized()
			for s in [-1.0, 1.0]:
				var tip: Vector3 = side * s * long + go * long * 0.45 - Vector3.UP * long * 0.18
				leaf([way[k], way[k] + tip * 0.5, way[k] + tip], [0.010, 0.030 * long * 6.0, 0.001], go, t0 + 0.25 * s, 0.6, 0.0, 1.0)
	return commit()

# The flower of this field: a stem with bells that hang down, in the one strong colour of the place.
func bellflower() -> ArrayMesh:
	begin()
	for j in range(3):
		var a: float = rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var foot: Vector3 = out * rng.randf_range(0.02, 0.10)
		var way: Array = bow(foot, out * rng.randf_range(0.16, 0.34), rng.randf_range(0.50, 0.80), 7)
		stalk(way, 0.008, 0.004, 1.4, 0.7)
		for k in range(3, way.size()):
			var hang: Vector3 = way[k]
			var s: float = lerpf(1.0, 0.6, float(k - 3) / 4.0)
			var b: float = a + (0.9 if k % 2 == 0 else -0.9)
			var arm: Vector3 = hang + Vector3(cos(b), 0.05, sin(b)) * 0.07 * s
			leaf([hang, arm], [0.003, 0.003], Vector3.UP, 1.4, 0.7)
			for q in range(5): # five petals make the bell
				var c: float = TAU * float(q) / 5.0
				var o := Vector3(cos(c), 0, sin(c))
				leaf([arm, arm + o * 0.030 * s - Vector3.UP * 0.030 * s, arm + o * 0.036 * s - Vector3.UP * 0.080 * s, arm + o * 0.062 * s - Vector3.UP * 0.112 * s], [0.008 * s, 0.024 * s, 0.026 * s, 0.002], o.cross(Vector3.UP), 3.0, 0.8, 1.0)
	for j in range(4):
		var a: float = rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		leaf(bow(Vector3.ZERO, out * 0.30, 0.22, 4), [0.012, 0.034, 0.036, 0.022, 0.001], out.cross(Vector3.UP), 2.6, 0.5, 0.0, 1.0)
	return commit()

# A thistle taller than the grass: black, thorny, with a pale crown.
func thistle() -> ArrayMesh:
	begin()
	var way: Array = bow(Vector3.ZERO, Vector3(0.10, 0, 0.05), 1.15, 6)
	stalk(way, 0.016, 0.009, 1.0, 0.35)
	for k in range(1, 6):
		for q in range(2):
			var a: float = rng.randf() * TAU
			var o := Vector3(cos(a), 0, sin(a))
			var p: Vector3 = way[k]
			var l: float = 0.38 * (1.0 - 0.12 * float(k))
			leaf([p, p + o * l * 0.35 + Vector3.UP * 0.06, p + o * l * 0.7 + Vector3.UP * 0.05, p + o * l - Vector3.UP * 0.04], [0.008, 0.045, 0.030, 0.001], o.cross(Vector3.UP), 1.8, 0.4, 0.0, 1.0)
			for z in range(3):
				var m: Vector3 = p + o * l * (0.25 + 0.22 * float(z)) + Vector3.UP * 0.05
				for s in [-1.0, 1.0]:
					leaf([m, m + o.cross(Vector3.UP) * s * 0.09 + o * 0.04], [0.018, 0.001], o, 1.8, 0.4)
	var top: Vector3 = way[-1]
	for q in range(26):
		var a: float = float(q) * 2.4
		var e: float = 0.15 + 1.25 * float(q) / 26.0
		var o := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
		leaf([top, top + o * 0.10, top + o * 0.17], [0.016, 0.010, 0.001], o.cross(Vector3(0.3, 1, 0.2)).normalized(), 4.3 if q > 8 else 1.6, 0.4)
	return commit()

# Low brambles that arch over the stones.
func bramble() -> ArrayMesh:
	begin()
	for j in range(6):
		var a: float = TAU * float(j) / 6.0 + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), 0, sin(a))
		var long: float = rng.randf_range(0.7, 1.6)
		var way: Array = []
		for k in range(10):
			var t: float = float(k) / 9.0
			way.append(out * long * t + Vector3.UP * sin(t * 2.7) * 0.75 * long * 0.6 + Vector3(rng.randf_range(-0.03, 0.03), 0, rng.randf_range(-0.03, 0.03)))
		stalk(way, 0.013, 0.004, 0.5, 0.15)
		for k in range(1, 10):
			for s in [-1.0, 1.0]:
				var p: Vector3 = way[k]
				var side: Vector3 = out.cross(Vector3.UP) * s
				if rng.randf() < 0.75:
					var l: float = rng.randf_range(0.10, 0.17)
					leaf([p, p + side * l * 0.5 + Vector3.UP * 0.05, p + side * l + out * 0.03], [0.006, 0.05, 0.001], out, [2.0, 2.7, 3.3][rng.randi() % 3], 0.5, 0.0, 1.0)
				leaf([p, p + (side + Vector3.UP * rng.randf_range(-0.5, 0.8)) * 0.05], [0.006, 0.0005], out, 0.4, 0.1)
	return commit()

# Ivy: a sheet of leaves over a curved wall (a pillar of radius r), foot at 0.
func ivy(r: float, high: float) -> ArrayMesh:
	begin()
	for j in range(9):
		var a: float = rng.randf() * TAU
		var y: float = 0.0
		var top: float = high * rng.randf_range(0.35, 1.0)
		var way: Array = []
		while y < top:
			way.append(Vector3(cos(a) * (r + 0.02), y, sin(a) * (r + 0.02)))
			y += 0.28
			a += rng.randf_range(-0.16, 0.16)
		if way.size() > 2:
			var wide: Array = []
			for k in range(way.size()):
				wide.append(0.016 * (1.0 - 0.7 * float(k) / float(way.size())))
			leaf(way, wide, Vector3(-sin(a), 0, cos(a)), 0.4, 0.0)
		for p in way:
			for q in range(5):
				if rng.randf() > 1.15 - float(p.y) / high * 0.6:
					continue
				var b: float = atan2(p.z, p.x) + rng.randf_range(-0.32, 0.32)
				var o := Vector3(cos(b), 0, sin(b))
				var side := Vector3(-o.z, 0, o.x)
				var at: Vector3 = o * (r + rng.randf_range(0.04, 0.14)) + Vector3.UP * (float(p.y) + rng.randf_range(-0.2, 0.2))
				var l: float = rng.randf_range(0.10, 0.19)
				var down: Vector3 = (Vector3.DOWN + side * rng.randf_range(-0.7, 0.7) + o * 0.35).normalized()
				leaf([at, at + down * l * 0.35, at + down * l * 0.7, at + down * l], [0.02, l * 0.42, l * 0.30, 0.001], side, [1.6, 2.4, 3.0, 3.6][rng.randi() % 4], 0.35, 0.0, 1.0)
	return commit()

# --- the same plants for 25 m and more: a few big leaves that keep the shape
func far_reed() -> ArrayMesh:
	begin()
	for j in range(4):
		var a: float = rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var high: float = rng.randf_range(1.5, 2.3)
		var way: Array = bow(out * 0.15, out * 0.30, high, 2)
		leaf(way, [0.018, 0.016, 0.010], out.cross(Vector3.UP), [2.5, 3.1][j % 2], 0.6)
		if j < 3:
			leaf([way[-1] - Vector3.UP * 0.30, way[-1] - Vector3.UP * 0.12, way[-1] + Vector3.UP * 0.05], [0.02, 0.04, 0.01], out.cross(Vector3.UP), 1.2, 0.6)
	return commit()

func far_fern() -> ArrayMesh:
	begin()
	for j in range(6):
		var a: float = TAU * float(j) / 6.0 + rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		leaf(bow(Vector3.ZERO, out * 0.8, 0.6, 3), [0.03, 0.14, 0.13, 0.001], out.cross(Vector3.UP), [2.6, 3.2, 3.6][j % 3], 0.6)
	return commit()

func far_bellflower() -> ArrayMesh:
	begin()
	for j in range(3):
		var a: float = rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var way: Array = bow(out * 0.06, out * 0.25, rng.randf_range(0.50, 0.80), 2)
		leaf(way, [0.012, 0.010, 0.008], out.cross(Vector3.UP), 1.4, 0.7)
		for k in range(3):
			var p: Vector3 = (way[1] as Vector3).lerp(way[2], 0.15 + 0.42 * float(k))
			leaf([p + Vector3.UP * 0.02, p - Vector3.UP * 0.05, p - Vector3.UP * 0.12], [0.015, 0.045, 0.055], out.cross(Vector3.UP), 3.0, 0.8, 1.0)
	return commit()

func far_thistle() -> ArrayMesh:
	begin()
	leaf(bow(Vector3.ZERO, Vector3(0.10, 0, 0.05), 1.15, 2), [0.02, 0.016, 0.012], Vector3(1, 0, 0), 1.0, 0.35)
	for k in range(5):
		var a: float = float(k) * 2.4
		var o := Vector3(cos(a), 0, sin(a))
		var p := Vector3(0.02, 0.2 + 0.16 * float(k), 0.01)
		leaf([p, p + o * 0.16 + Vector3.UP * 0.05, p + o * 0.32], [0.01, 0.06, 0.001], o.cross(Vector3.UP), 1.8, 0.4)
	for q in range(5):
		var a: float = float(q) * 1.257
		var o := Vector3(cos(a) * 0.6, 0.8, sin(a) * 0.6)
		leaf([Vector3(0.10, 0.86, 0.05), Vector3(0.10, 0.86, 0.05) + o * 0.17], [0.03, 0.03], o.cross(Vector3(0.3, 1, 0.2)).normalized(), 4.3, 0.4)
	return commit()

func far_bramble() -> ArrayMesh:
	begin()
	for j in range(4):
		var a: float = TAU * float(j) / 4.0 + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), 0, sin(a))
		var long: float = rng.randf_range(0.8, 1.5)
		var way: Array = []
		for k in range(4):
			var t: float = float(k) / 3.0
			way.append(out * long * t + Vector3.UP * sin(t * 2.7) * 0.45 * long)
		leaf(way, [0.02, 0.016, 0.012, 0.006], out.cross(Vector3.UP), 0.5, 0.15)
		for k in range(1, 4):
			leaf([way[k], (way[k] as Vector3) + out.cross(Vector3.UP) * 0.16 + Vector3.UP * 0.06, (way[k] as Vector3) + out.cross(Vector3.UP) * 0.30], [0.01, 0.10, 0.001], out, [2.0, 2.7, 3.3][k - 1], 0.5)
	return commit()

# All plants of one square in one mesh. what = [[name, kind, how many], ...]; the shader decides which of them the land lets grow.
func square(what: Array, side: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var root := PackedFloat32Array()
	for w in what:
		var kinds: Array = []
		for i in range(3):
			kinds.append((call(w[0]) as ArrayMesh).surface_get_arrays(0))
		for i in range(int(w[2])):
			var a: Array = kinds[i % 3]
			var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.3)), Vector3(rng.randf_range(-0.5, 0.5) * side, 0.0, rng.randf_range(-0.5, 0.5) * side))
			var from: int = v.size()
			var pts: PackedVector3Array = t * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			v.append_array(pts)
			n.append_array(Transform3D(t.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			c.append_array(a[Mesh.ARRAY_COLOR])
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
			uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
			for k in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
				idx.append(k + from)
			var one := PackedFloat32Array([t.origin.x, t.origin.z, float(w[1]), rng.randf()])
			for k in range(pts.size()):
				root.append_array(one)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = root
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m
