extends RefCounted

# The dragon of the deep, in two pieces: a body that has no shape of its own (beast.gdshader bends it along 64 points that beast.gd lays out every picture)
# and a head with a jaw that opens in the shader.
#   body: VERTEX.xy = metres from the middle of the body, z = which of the 64 points (0 behind the head, 63 tail)     UV = turn round the body (0.5 = back), row of scales
#   head: VERTEX in metres, the neck at 0, the snout toward -z, y up                                                   UV = metres on the skin
#   COLOR r = tone / 5, g = what it is (see KIND), b = how far out on a fin or a tooth, a = how loosely it hangs       UV2 = x 1: belongs to the jaw, y: a number of its own
const KIND: Dictionary = {"skin": 0.0, "belly": 0.15, "web": 0.35, "bone": 0.55, "eye": 0.75, "mouth": 0.9, "hair": 1.0}
const LONG: float = 236.0          # m, neck to tail
const POINTS: int = 64
const ROUND: float = 30.0          # scales round the body
var st := SurfaceTool.new()
var tone: float = 2.0
var kind: float = 0.0
var jaw: float = 0.0
var own: float = 0.0
var fine: bool = true

func _init(all: bool = true) -> void:
	fine = all
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func _p(v: Vector3, n: Vector3, uv: Vector2, out: float = 0.0, loose: float = 0.0) -> void:
	st.set_normal(n)
	st.set_color(Color(tone / 5.0, kind, clampf(out, 0.0, 1.0), clampf(loose, 0.0, 1.0)))
	st.set_uv(uv)
	st.set_uv2(Vector2(jaw, own))
	st.add_vertex(v)

func _quad(a: Array, b: Array, c: Array, d: Array) -> void: # each: place, normal, uv, out, loose
	for q in [a, b, c, a, c, d]:
		_p(q[0], q[1], q[2], q[3], q[4])

func mesh() -> ArrayMesh:
	st.index()
	return st.commit()

static func thick(t: float) -> float: # radius of the body, 0 = neck, 1 = tail
	return lerpf(4.7, 8.4, smoothstep(0.02, 0.36, t)) * pow(1.0 - pow(t, 2.6), 0.62) + 0.35

# --- the body
func body() -> void:
	var rings: int = 230 if fine else 96
	var round_n: int = 28 if fine else 16
	var row: float = 0.0
	var last: Array = []
	kind = KIND["skin"]
	tone = 2.0
	for i in range(rings + 1):
		var t: float = float(i) / float(rings)
		var r: float = thick(t)
		if i > 0:
			row += LONG / float(rings) / (TAU * r / ROUND * 0.92)
		var ring: Array = []
		for k in range(round_n + 1):
			var u: float = float(k) / float(round_n)
			var a: float = TAU * u - PI * 0.5 # 0 and 1 = belly
			var back: float = maxf(sin(a), 0.0)
			var n := Vector3(cos(a), sin(a), 0.0)
			var v := Vector3(cos(a) * r * 0.90, sin(a) * r * (1.0 + 0.10 * back * back), 0.0) # a ridge along the back
			ring.append([Vector3(v.x, v.y, t * float(POINTS - 1)), n, Vector2(u, row), 0.0, 0.0])
		if not last.is_empty():
			for k in range(round_n):
				_quad(last[k], last[k + 1], ring[k + 1], ring[k])
		last = ring
	_sail()
	for f in [[0.13, 21.0, 7, -0.25], [0.46, 15.0, 6, -0.35], [0.74, 9.0, 5, -0.30]]:
		for s in [-1.0, 1.0]:
			_side_fin(float(f[0]), s, float(f[1]), int(f[2]), float(f[3]))
	# the tail: two great leaves, one up, one down
	for s in [1.0, -1.0]:
		var foot := Vector3(0, 0.4 * s, 60.8)
		_fan(foot, [Vector3(0, 5.0 * s, 61.3), Vector3(0, 12.0 * s, 62.8), Vector3(0, 15.5 * s, 65.6), Vector3(0, 13.0 * s, 67.4), Vector3(0, 8.0 * s, 67.0), Vector3(0, 3.0 * s, 66.0), Vector3(0, 0.2 * s, 65.0)], Vector3(1, 0, 0), 0.35)

# The comb along the back: long thorns and torn skin between them.
func _sail() -> void:
	var n: int = 46 if fine else 30
	var steps: int = 3 if fine else 2
	for j in range(n):
		var t0: float = lerpf(0.012, 0.93, float(j) / float(n))
		var t1: float = lerpf(0.012, 0.93, float(j + 1) / float(n))
		var rows: Array = []
		for i in range(steps + 1):
			var k: float = float(i) / float(steps)
			var t: float = lerpf(t0, t1, k)
			var h: float = lerpf(_thorn(j, n), _thorn(j + 1, n), k) * (1.0 - 0.34 * sin(PI * k)) # the skin hangs through between two thorns
			var col: Array = []
			for q in range(4):
				var o: float = float(q) / 3.0
				var r: float = thick(t) * 1.06
				col.append([Vector3(0.0, r + h * o, (t + 0.018 * o * o) * float(POINTS - 1)), Vector3(1, 0, 0), Vector2(k, o * h), o, o * 0.45])
			rows.append(col)
		kind = KIND["web"]
		tone = 1.6
		own = float(j) * 1.7
		for i in range(steps):
			for q in range(3):
				_quad(rows[i][q], rows[i + 1][q], rows[i + 1][q + 1], rows[i][q + 1])
		# the thorn itself, a blade that stands out over the skin
		kind = KIND["bone"]
		tone = 3.4
		var r0: float = thick(t0) * 1.0
		var hi: float = _thorn(j, n) * 1.22
		_blade(Vector3(0, r0, t0 * 63.0), Vector3(0, r0 + hi, (t0 + 0.024) * 63.0), 0.55 + 0.05 * hi, 0.20)

func _thorn(j: int, n: int) -> float:
	var t: float = float(j) / float(n)
	return (3.0 + 7.2 * pow(sin(PI * pow(t * 0.94 + 0.03, 0.75)), 1.3)) * (1.0 if j % 3 != 1 else 0.80)

func _blade(a: Vector3, b: Vector3, wide: float, along: float) -> void: # four-sided thorn from a to b; wide in x (m), along in points
	var ring: Array = [Vector3(wide * 0.5, 0, 0), Vector3(0, 0, along), Vector3(-wide * 0.5, 0, 0), Vector3(0, 0, -along)]
	for k in range(4):
		var p: Vector3 = ring[k]
		var q: Vector3 = ring[(k + 1) % 4]
		var n := Vector3(signf(p.x + q.x), 0.35, 0.0).normalized()
		for v in [[a + p, 0.0], [a + q, 0.0], [b, 1.0]]:
			_p(v[0], n, Vector2(float(k), float(v[1])), v[1], float(v[1]) * 0.45)

func _side_fin(t: float, s: float, long: float, rays: int, low: float) -> void:
	var r: float = thick(t)
	var foot := Vector3(s * r * 0.80, r * low, t * 63.0)
	var tips: Array = []
	for i in range(rays):
		var k: float = float(i) / float(rays - 1)
		var a: float = lerpf(0.10, 1.35, k) # from straight out to back along the body
		var l: float = long * (1.0 - 0.42 * k * k)
		tips.append(foot + Vector3(s * cos(a) * l, -0.10 * l + 0.05 * l * k, sin(a) * l / (LONG / 63.0)))
	_fan(foot, tips, Vector3(0, 1, 0), 1.0)

# Rays from one foot with skin between them that ends in a hollow bow.
func _fan(foot: Vector3, tips: Array, n: Vector3, loose: float) -> void:
	for i in range(tips.size() - 1):
		var a: Vector3 = tips[i]
		var b: Vector3 = tips[i + 1]
		kind = KIND["web"]
		tone = 1.7
		own = float(i) * 2.3 + foot.z
		var steps: int = 4 if fine else 2
		for k in range(steps):
			var k0: float = float(k) / float(steps)
			var k1: float = float(k + 1) / float(steps)
			for q in range(3):
				var o0: float = float(q) / 3.0
				var o1: float = float(q + 1) / 3.0
				var c: Array = []
				for e in [[k0, o0], [k1, o0], [k1, o1], [k0, o1]]:
					var edge: float = 1.0 - 0.20 * sin(PI * float(e[0]))
					var v: Vector3 = foot + (a.lerp(b, e[0]) - foot) * float(e[1]) * edge
					c.append([v, n, Vector2(e[0], float(e[1]) * 12.0), e[1], loose * float(e[1])])
				_quad(c[0], c[1], c[2], c[3])
	kind = KIND["bone"]
	tone = 3.2
	for t in tips:
		var go: Vector3 = (t as Vector3) - foot
		var side: Vector3 = go.cross(n).normalized() * 0.32
		side.z /= 3.7
		for e in [[foot - side, foot + side, t], [foot - side + n * 0.3, t, foot + side + n * 0.3]]:
			for i in range(3):
				_p(e[i], n, Vector2(0, 0), 1.0 if e[i] == t else 0.0, loose * (1.0 if e[i] == t else 0.0))

# --- the head
static func _track(s: float, keys: Array) -> float: # smooth between [place, value]
	for i in range(keys.size() - 1):
		if s <= float(keys[i + 1][0]):
			return lerpf(keys[i][1], keys[i + 1][1], smoothstep(float(keys[i][0]), float(keys[i + 1][0]), s))
	return keys[-1][1]

const HEAD: float = 27.0
const WIDE: Array = [[0.0, 4.5], [0.17, 6.0], [0.34, 5.2], [0.52, 3.5], [0.70, 2.55], [0.87, 2.75], [0.96, 2.15], [1.0, 1.25]]
const HIGH: Array = [[0.0, 4.6], [0.20, 5.6], [0.36, 5.4], [0.48, 4.0], [0.62, 3.1], [0.78, 2.5], [0.89, 2.9], [0.96, 2.2], [1.0, 1.1]]
const LIP: Array = [[0.0, -3.4], [0.12, -2.6], [0.24, -1.3], [0.42, -0.7], [0.55, -1.25], [0.68, -0.7], [0.82, -1.35], [0.94, -1.25], [1.0, -1.05]]

static func skin(s: float, a: float) -> Vector3: # s from the neck to the snout, a from the right lip (0) over the top to the left lip (PI)
	var w: float = _track(s, WIDE)
	var h: float = _track(s, HIGH)
	var lip: float = _track(s, LIP)
	var c: float = cos(a)
	var up: float = sin(a)
	var v := Vector3(signf(c) * pow(absf(c), 0.72) * w, lip + (h - lip) * pow(maxf(up, 0.0), 0.86), -s * HEAD)
	var side: float = absf(rad_to_deg(PI * 0.5 - a)) # 0 top .. 90 lip
	var out := Vector3(c, up * 0.8, 0).normalized()
	v += out * 1.55 * exp(-pow((side - 40.0) / 9.0, 2.0) - pow((s - 0.405) / 0.075, 2.0))        # the brow
	v += out * 0.8 * exp(-pow((side - 34.0) / 10.0, 2.0) - pow((s - 0.20) / 0.13, 2.0))          # the ridge behind it
	v -= out * 1.35 * exp(-pow((side - 60.0) / 9.5, 2.0) - pow((s - 0.425) / 0.052, 2.0))        # the socket
	v += out * 0.9 * exp(-pow((side - 78.0) / 12.0, 2.0) - pow((s - 0.30) / 0.10, 2.0))          # the cheek
	v += out * 0.85 * exp(-pow((side - 44.0) / 13.0, 2.0) - pow((s - 0.905) / 0.038, 2.0))       # nostrils
	v -= out * 0.95 * exp(-pow((side - 50.0) / 7.0, 2.0) - pow((s - 0.925) / 0.014, 2.0))
	v.y += 0.55 * exp(-pow(side / 7.0, 2.0)) * smoothstep(0.42, 0.60, s) * (0.6 + 0.4 * sin(s * 95.0)) * (1.0 - smoothstep(0.86, 0.94, s)) # knots along the nose
	return v

func head() -> void:
	var rows: int = 64 if fine else 34
	var cols: int = 40 if fine else 22
	kind = KIND["skin"]
	tone = 2.0
	jaw = 0.0
	_grid(func(s: float, k: float) -> Vector3: return skin(s, k * PI), rows, cols, 9.0, 13.0, false)
	_muzzle()
	# palate
	kind = KIND["mouth"]
	tone = 0.6
	_grid(func(s: float, k: float) -> Vector3:
		var e: Vector3 = skin(s, 0.0)
		return Vector3(lerpf(e.x, -e.x, k) * 0.98, e.y + 0.9 * sin(PI * k), e.z), 24, 6, 4.0, 13.0, true)
	# the jaw; it turns round the hinge in the shader
	jaw = 1.0
	kind = KIND["skin"]
	tone = 2.0
	_grid(_jaw_skin, 44 if fine else 24, 22 if fine else 14, 7.0, 11.0, true)
	kind = KIND["mouth"]
	tone = 0.6
	_grid(func(s: float, k: float) -> Vector3:
		var e: Vector3 = _jaw_skin(s, 0.0)
		return Vector3(lerpf(e.x, -e.x, k) * 0.98, e.y - 0.7 * sin(PI * k), e.z), 20, 6, 4.0, 11.0, false)
	tone = 2.4 # tongue
	own = 50.0
	_tube([Vector3(0, -2.6, -6.0), Vector3(0, -2.0, -10.0), Vector3(0.3, -1.7, -14.0), Vector3(-0.2, -1.4, -17.5), Vector3(0.2, -0.6, -20.0)], [1.5, 1.7, 1.4, 0.9, 0.1], 8, 0.45, 0.0)
	own = 0.0
	_cheeks()
	# teeth
	kind = KIND["bone"]
	tone = 4.7
	for s in [-1.0, 1.0]:
		var n: int = 17
		for i in range(n):
			var k: float = lerpf(0.30, 0.975, float(i) / float(n - 1))
			var big: float = 0.85 + 0.55 * absf(sin(float(i) * 2.1))
			if i in [6, 13]:
				big = 3.1 if i == 13 else 2.3
			jaw = 0.0
			var at: Vector3 = skin(k, 0.0)
			_tooth(Vector3(at.x * s * 0.94, at.y + 0.25, at.z), Vector3(at.x * s * 0.93 + 0.1 * s, at.y - big, at.z + big * 0.22), 0.20 + big * 0.13)
			if i % 6 != 1:
				jaw = 1.0
				var kj: float = lerpf(0.32, 0.965, (float(i) + 0.5) / float(n))
				var low: Vector3 = _jaw_skin(kj, 0.0)
				var b2: float = 0.7 + 0.5 * absf(sin(float(i) * 1.7 + 1.0)) + (1.6 if i == 15 else 0.0)
				_tooth(Vector3(low.x * s * 0.93, low.y - 0.2, low.z), Vector3(low.x * s * 0.92, low.y + b2, low.z + b2 * 0.18), 0.18 + b2 * 0.13)
	jaw = 0.0
	# eyes
	kind = KIND["eye"]
	tone = 5.0
	for s in [-1.0, 1.0]:
		var at: Vector3 = skin(0.428, PI * (0.5 - 60.0 / 180.0))
		var mid := Vector3(at.x * s * 0.96, at.y + 0.25, at.z - 0.2)
		var look := Vector3(s * 0.74, 0.26, -0.62).normalized()
		var right: Vector3 = look.cross(Vector3.UP).normalized()
		var up: Vector3 = right.cross(look)
		for q in range(5):
			for i in range(12):
				var c: Array = []
				for e in [[q, i], [q, i + 1], [q + 1, i + 1], [q + 1, i]]:
					var r: float = float(e[0]) / 5.0 * 1.35
					var a: float = TAU * float(e[1]) / 12.0
					var d: Vector3 = look * cos(r) + (right * cos(a) + up * sin(a)) * sin(r)
					c.append([mid + d * 1.36, d, Vector2(cos(a), sin(a)) * sin(r), 0.0, 0.0])
				_quad(c[0], c[1], c[2], c[3])
	_horns()
	_mane()

# The front of the snout, what somebody sees who stands before it: a blunt plate of skin with a ridge in the middle, two nostrils that open forward, the front teeth.
func _muzzle() -> void:
	var cols: int = 22 if fine else 14
	for low in [false, true]:
		kind = KIND["skin"]
		tone = 2.0
		jaw = 1.0 if low else 0.0
		var tip := Vector3(0, -2.0, -26.75) if low else Vector3(0, -0.10, -27.75)
		var rim: Array = []
		for c in range(cols + 1):
			rim.append(_jaw_skin(1.0, float(c) / float(cols)) if low else skin(1.0, float(c) / float(cols) * PI))
		rim.append(rim[0]) # the lip itself
		for c in range(rim.size() - 1):
			var a: Vector3 = rim[c]
			var b: Vector3 = rim[c + 1]
			var ma: Vector3 = a.lerp(tip, 0.55) + Vector3(0, 0, -0.30)
			var mb: Vector3 = b.lerp(tip, 0.55) + Vector3(0, 0, -0.30)
			for q in [[a, b, mb], [a, mb, ma], [ma, mb, tip]]:
				var n: Vector3 = ((q[1] as Vector3) - q[0]).cross((q[2] as Vector3) - q[0]).normalized()
				if n.z > 0.0:
					n = -n
				for v: Vector3 in q:
					_p(v, n, Vector2(v.x * 1.3 + 4.0, 13.0 + v.y * 0.5))
	jaw = 0.0
	kind = KIND["mouth"]
	tone = 0.0
	for s in [-1.0, 1.0]: # nostrils: a drop on its side, dark, with a rim
		for e in [[1.30, KIND["skin"], 0.0], [1.0, KIND["mouth"], -0.10]]:
			kind = e[1]
			tone = 2.0 if e[2] == 0.0 else 0.0
			var ring: Array = []
			for i in range(11):
				var a: float = TAU * float(i) / 10.0
				var r: float = (0.62 + 0.28 * cos(a - 0.7)) * float(e[0])
				ring.append(Vector3(s * (1.32 + cos(a) * r * 0.95), 0.72 + sin(a) * r * 0.62, -26.72 - 0.35 * (1.0 - cos(a)) * 0.5 + float(e[2]) - 0.20 * absf(sin(a))))
			var c := Vector3(s * 1.32, 0.72, -26.95 + float(e[2]))
			for i in range(10):
				for v: Vector3 in [c, ring[i], ring[i + 1]]:
					_p(v, Vector3(s * 0.4, 0.4, -0.8).normalized(), Vector2(v.x, v.y))
	kind = KIND["bone"]
	tone = 4.7
	for i in range(5): # the front teeth, crooked
		var x: float = (float(i) - 2.0) * 0.46
		var long: float = [1.25, 0.75, 1.0, 0.65, 1.35][i]
		jaw = 0.0
		_tooth(Vector3(x, -0.95, -27.05 + 0.22 * absf(x)), Vector3(x * 1.08, -0.95 - long, -27.25 + 0.22 * absf(x)), 0.26)
		if i < 4:
			jaw = 1.0
			var x2: float = x + 0.23
			_tooth(Vector3(x2, -1.30, -26.0 + 0.2 * absf(x2)), Vector3(x2 * 1.05, -1.30 + long * 0.9, -26.35 + 0.2 * absf(x2)), 0.24)
	jaw = 0.0
	kind = KIND["skin"]
	tone = 2.0

# The skin between the jaws, from the hinge to the corner of the mouth: its upper edge stays, its lower edge goes with the jaw, folds run between them.
func _cheeks() -> void:
	var n: int = 9 if fine else 6
	var rows: int = 5 if fine else 3
	kind = KIND["mouth"]
	tone = 1.5
	for s in [-1.0, 1.0]:
		var all: Array = []
		for i in range(n + 1):
			var k: float = float(i) / float(n)
			var line: Array = []
			for q in range(rows + 1):
				var o: float = float(q) / float(rows)
				var back: float = 0.10 * sin(PI * o) * k # its free edge hangs back in a bow
				var at: float = lerpf(0.06, 0.40, k) - back
				var a: Vector3 = skin(at, 0.0)
				var b: Vector3 = _jaw_skin(at, 0.0)
				var v: Vector3 = a.lerp(b, o)
				line.append([Vector3(absf(v.x) * 0.95 * s, v.y, v.z), o])
			all.append(line)
		for i in range(n):
			for q in range(rows):
				for e in [[i, q], [i + 1, q], [i + 1, q + 1], [i, q], [i + 1, q + 1], [i, q + 1]]:
					var p: Array = all[e[0]][e[1]]
					jaw = clampf(float(p[1]), 0.02, 0.98)
					_p(p[0], Vector3(s, 0.0, -0.2).normalized(), Vector2(float(e[1]), float(e[0]) * 1.1))
	jaw = 1.0

func _jaw_skin(s: float, k: float) -> Vector3: # k 0 right lip, under the chin, 1 left lip
	var w: float = _track(s, WIDE) * 0.90
	var lip: float = _track(s, LIP) - 0.15
	var deep: float = _track(s, [[0.0, 3.6], [0.16, 4.2], [0.35, 3.0], [0.6, 2.0], [0.85, 2.3], [0.95, 2.1], [1.0, 1.4]])
	var a: float = PI * k
	var c: float = cos(a)
	return Vector3(signf(c) * pow(absf(c), 0.75) * w, lip - deep * pow(sin(a), 0.8), -s * HEAD * 0.965)

func _grid(at: Callable, rows: int, cols: int, across: float, along: float, flip: bool) -> void:
	var v: Array = []
	for r in range(rows + 1):
		var line: Array = []
		for c in range(cols + 1):
			line.append(at.call(float(r) / float(rows), float(c) / float(cols)))
		v.append(line)
	var all: Array = []
	for r in range(rows + 1):
		var line: Array = []
		for c in range(cols + 1):
			var du: Vector3 = v[r][mini(c + 1, cols)] - v[r][maxi(c - 1, 0)]
			var dv: Vector3 = v[mini(r + 1, rows)][c] - v[maxi(r - 1, 0)][c]
			var n: Vector3 = dv.cross(du).normalized() * (1.0 if flip else -1.0)
			line.append([v[r][c], n, Vector2(float(c) / float(cols) * across, float(r) / float(rows) * along), 0.0, 0.0])
		all.append(line)
	for r in range(rows):
		for c in range(cols):
			_quad(all[r][c], all[r][c + 1], all[r + 1][c + 1], all[r + 1][c])

func _tube(way: Array, r: Array, n: int, squash: float = 1.0, loose: float = 0.0, rings_of: float = 0.0) -> void:
	var all: Array = []
	var run: float = 0.0
	for i in range(way.size()):
		var go: Vector3 = ((way[mini(i + 1, way.size() - 1)] as Vector3) - (way[maxi(i - 1, 0)] as Vector3)).normalized()
		var right: Vector3 = go.cross(Vector3.UP if absf(go.y) < 0.95 else Vector3.RIGHT).normalized()
		var up: Vector3 = right.cross(go)
		if i > 0:
			run += (way[i] as Vector3).distance_to(way[i - 1])
		var k: float = float(i) / float(way.size() - 1)
		var line: Array = []
		for q in range(n + 1):
			var a: float = TAU * float(q) / float(n)
			var d: Vector3 = right * cos(a) + up * sin(a) * squash
			line.append([(way[i] as Vector3) + d * float(r[i]) * (1.0 + (0.10 if rings_of > 0.0 and i % 2 == 1 else 0.0)), d.normalized(), Vector2(float(q) / float(n), run), k, loose * k * k])
		all.append(line)
	for i in range(all.size() - 1):
		for q in range(n):
			_quad(all[i][q], all[i][q + 1], all[i + 1][q + 1], all[i + 1][q])

func _tooth(a: Vector3, b: Vector3, r: float) -> void:
	_tube([a, a.lerp(b, 0.5) + Vector3(0, 0, -0.12 * a.distance_to(b)), b], [r, r * 0.72, 0.01], 5)

static func _bend(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: int) -> Array:
	var out: Array = []
	for i in range(n + 1):
		out.append(p0.bezier_interpolate(p1, p2, p3, float(i) / float(n)))
	return out

func _horn(way: Array, r: float) -> void:
	var wide: Array = []
	for i in range(way.size()):
		wide.append(r * pow(1.0 - float(i) / float(way.size() - 1), 0.75) + 0.02)
	_tube(way, wide, 9 if fine else 6, 1.0, 0.0, 1.0)

func _horns() -> void:
	kind = KIND["bone"]
	tone = 3.5
	var n: int = 20 if fine else 10
	for s in [-1.0, 1.0]:
		own = s
		_horn(_bend(Vector3(s * 2.7, 5.0, -6.2), Vector3(s * 4.4, 9.5, -2.0), Vector3(s * 9.0, 11.5, 6.0), Vector3(s * 7.0, 17.5, 15.0), n), 1.25)
		_horn(_bend(Vector3(s * 4.2, 3.6, -4.4), Vector3(s * 7.2, 5.6, -1.0), Vector3(s * 9.8, 4.6, 5.0), Vector3(s * 9.4, 7.4, 11.0), n >> 1), 0.80)
		for i in range(5): # thorns down the cheek
			var k: float = float(i) / 4.0
			var foot: Vector3 = skin(0.16 + 0.03 * float(i), PI * lerpf(0.24, 0.0, k))
			foot.x = absf(foot.x) * s
			var l: float = 5.4 - 0.7 * float(i)
			_horn(_bend(foot, foot + Vector3(s * l * 0.45, 0.4, 0.3), foot + Vector3(s * l * 0.7, 0.2 - 0.5 * k, l * 0.5), foot + Vector3(s * l * 0.72, 0.9 - 1.6 * k, l), 5), 0.52)
		for i in range(4): # over the eye
			var foot: Vector3 = skin(0.33 + 0.045 * float(i), PI * (0.5 - 38.0 / 180.0))
			foot.x = absf(foot.x) * s
			var l: float = [2.0, 2.8, 2.2, 1.4][i]
			_horn([foot - Vector3(s * 0.2, 0.3, 0), foot + Vector3(s * l * 0.30, l * 0.45, l * 0.25), foot + Vector3(s * l * 0.35, l * 0.8, l * 0.8)], 0.42)
	own = 0.0
	_horn(_bend(skin(0.875, PI * 0.5) - Vector3(0, 0.3, 0), skin(0.875, PI * 0.5) + Vector3(0, 1.4, -0.6), skin(0.86, PI * 0.5) + Vector3(0, 2.6, 0.2), skin(0.84, PI * 0.5) + Vector3(0, 3.6, 1.6), 7), 0.62)
	jaw = 1.0
	for s in [-1.0, 0.0, 1.0]: # the chin
		var foot: Vector3 = _jaw_skin(0.86, 0.5 + 0.17 * s)
		_horn([foot + Vector3(0, 0.3, 0), foot + Vector3(s * 0.3, -1.3, 0.6), foot + Vector3(s * 0.5, -2.7 + 0.7 * absf(s), 2.0)], 0.42)
	jaw = 0.0

func _mane() -> void:
	# ears: webs between long rays
	for s in [-1.0, 1.0]:
		var foot := Vector3(s * 5.4, 1.4, -3.0)
		var tips: Array = []
		for i in range(6):
			var a: float = lerpf(1.05, -0.75, float(i) / 5.0)
			var l: float = 9.0 - 1.1 * absf(float(i) - 1.5)
			tips.append(foot + Vector3(s * cos(a) * l * 0.72, sin(a) * l, l * 0.62))
		_fan(foot, tips, Vector3(s * -0.5, 0.0, 0.85).normalized(), 0.12)
	# long hair from the back of the skull and down the neck
	kind = KIND["hair"]
	var dice := RandomNumberGenerator.new()
	dice.seed = 9
	for i in range(58 if fine else 26):
		var a: float = dice.randf_range(-0.42, 1.0) * PI * 0.5 * (1.0 if i % 2 == 0 else -1.0)
		var s0: float = dice.randf_range(-0.10, 0.16)
		var foot := Vector3(sin(a) * _track(maxf(s0, 0.0), WIDE) * 0.92, cos(a) * _track(maxf(s0, 0.0), HIGH) * 0.92, -s0 * HEAD)
		var long: float = dice.randf_range(12.0, 25.0)
		var up: float = maxf(cos(a), 0.0)
		var way: Array = _bend(foot, foot + Vector3(sin(a) * 2.5, 2.2 * up, long * 0.25), foot + Vector3(sin(a) * 4.0, 2.8 * up - 1.0, long * 0.6), foot + Vector3(sin(a) * 3.0 + dice.randf_range(-1.5, 1.5), 0.5 * up - long * 0.10, long), 7)
		_strand(way, dice.randf_range(0.55, 1.15), dice.randf_range(0.5, 1.0), float(i))
	for i in range(9): # and a beard
		var s: float = float(i) - 4.0
		var foot := Vector3(s * 0.55, -3.9 + 0.12 * absf(s), -16.0 + 0.35 * absf(s))
		jaw = 1.0
		_strand(_bend(foot, foot + Vector3(s * 0.1, -1.6, 0.4), foot + Vector3(s * 0.25, -3.4, 1.6), foot + Vector3(s * 0.3, -6.4 + 0.5 * absf(s), 4.4), 5), 0.5, 0.35, float(i) + 90.0)
	jaw = 0.0
	# the two long feelers of the snout
	kind = KIND["hair"]
	tone = 3.0
	for s in [-1.0, 1.0]:
		own = 200.0 + s * 3.0
		var way: Array = _bend(Vector3(s * 2.6, 0.7, -24.4), Vector3(s * 9.0, 3.0, -27.0), Vector3(s * 12.0, 1.0, -14.0), Vector3(s * 15.0, -5.0, 6.0), 18 if fine else 10)
		var r: Array = []
		for i in range(way.size()):
			r.append(0.42 * (1.0 - float(i) / float(way.size())) + 0.05)
		_tube(way, r, 5, 1.0, 0.9)

func _strand(way: Array, wide: float, loose: float, number: float) -> void: # a lock: flat, pointed, black on one side
	own = number
	tone = 0.7 if int(number) % 4 != 0 else 2.6
	for i in range(way.size() - 1):
		var c: Array = []
		for e in [[i, -1.0], [i, 1.0], [i + 1, 1.0], [i + 1, -1.0]]:
			var k: float = float(e[0]) / float(way.size() - 1)
			var go: Vector3 = ((way[mini(e[0] + 1, way.size() - 1)] as Vector3) - (way[maxi(e[0] - 1, 0)] as Vector3)).normalized()
			var side: Vector3 = go.cross(Vector3(0.35 * sin(number), 1, 0)).normalized()
			var w: float = wide * (0.55 + 1.2 * k) * (1.0 - k * k) + 0.02
			c.append([(way[e[0]] as Vector3) + side * w * float(e[1]), side.cross(go).normalized(), Vector2(e[1], k), k, loose * k * k])
		_quad(c[0], c[1], c[2], c[3])
