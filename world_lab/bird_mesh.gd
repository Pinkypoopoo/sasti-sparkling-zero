extends RefCounted

# Birds made of feathers. Every feather is a blade of its own and carries its own coordinates, so that bird.gdshader can draw its shaft and its edge; the wing has a
# shoulder and a wrist, and both beat in the shader. Drawn once each: sitting and flying.
#   COLOR r = tone / 5, g = 1 for a feather (it gets shaft and edge), b = how far out on the wing (0 shoulder, 1 tip)     UV = across, along the feather
#   UV2 x = -1 / 1 which wing, 0 the body     y = metres from the shoulder to the wrist
static var plain: bool = false     # a phone's feathers have half the corners
var st := SurfaceTool.new()
var tone: float = 0.5
var side: float = 0.0
var wrist: float = 0.0
var span: float = 1.0

func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func _p(v: Vector3, n: Vector3, uv: Vector2, plumed: float) -> void:
	st.set_normal(n)
	st.set_color(Color(tone / 5.0, plumed, clampf(absf(v.x) / span, 0.0, 1.0)))
	st.set_uv(uv)
	st.set_uv2(Vector2(side, wrist))
	st.add_vertex(v)

# One feather: root, tip, half width, which way is up. A blade with a round end, a little hollow.
func feather(root: Vector3, tip: Vector3, wide: float, up: Vector3, blunt: float = 0.8) -> void:
	var go: Vector3 = tip - root
	var out: Vector3 = go.cross(up).normalized() * wide
	var rows: Array = [[0.0, 0.5], [blunt, 1.0], [1.0, 0.0]] if plain else [[0.0, 0.45], [0.30, 1.0], [blunt, 0.92], [0.94, 0.45], [1.0, 0.0]]
	var droop: Vector3 = up.normalized() * -wide * 0.35
	for i in range(rows.size() - 1):
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for s in [-1.0, 1.0]:
			var q: Array = []
			for c in [[a, 0.0], [a, s], [b, s], [b, 0.0]]:
				var t: float = c[0][0]
				var w: float = float(c[0][1]) * float(c[1])
				q.append([root + go * t + out * w + droop * absf(w), Vector2(w, t)])
			var n: Vector3 = (up.normalized() + out.normalized() * float(s) * 0.35).normalized()
			for k in [0, 1, 2, 0, 2, 3]:
				_p(q[k][0], n, q[k][1], 1.0)

# A round body: rings along a way, [x, y, z, half width, half height, tone]
func body(rings: Array, n: int = 9) -> void:
	var all: Array = []
	for r in rings.size():
		var before: Array = rings[maxi(r - 1, 0)]
		var after: Array = rings[mini(r + 1, rings.size() - 1)]
		var go: Vector3 = (Vector3(after[0], after[1], after[2]) - Vector3(before[0], before[1], before[2])).normalized()
		var right := Vector3.RIGHT
		var up: Vector3 = go.cross(right).normalized()
		var ring: Array = []
		for i in range(n):
			var a: float = TAU * float(i) / float(n)
			var d: Vector3 = right * cos(a) * float(rings[r][3]) + up * sin(a) * float(rings[r][4])
			ring.append([Vector3(rings[r][0], rings[r][1], rings[r][2]) + d, (right * cos(a) / maxf(float(rings[r][3]), 0.001) + up * sin(a) / maxf(float(rings[r][4]), 0.001)).normalized(), float(rings[r][5])])
		all.append(ring)
	for r in range(all.size() - 1):
		for i in range(n):
			var j: int = (i + 1) % n
			for v in [all[r][i], all[r][j], all[r + 1][j], all[r][i], all[r + 1][j], all[r + 1][i]]:
				tone = v[2]
				_p(v[0], v[1], Vector2.ZERO, 0.0)

func ball(at: Vector3, r: float, t: float) -> void:
	body([[at.x, at.y, at.z - r, 0.001, 0.001, t], [at.x, at.y, at.z - r * 0.6, r * 0.8, r * 0.8, t], [at.x, at.y, at.z + r * 0.6, r * 0.8, r * 0.8, t], [at.x, at.y, at.z + r, 0.001, 0.001, t]], 6)

func leg(way: Array, r: float, t: float) -> void:
	var rings: Array = []
	for p in way:
		rings.append([p.x, p.y, p.z, r, r, t])
	body(rings, 4)

# The whole wing, spread, to the side s. root = shoulder; arm and hand in metres; chord = how deep it is at the shoulder.
# main / cover = tones of the long feathers and of the small ones that lie over them.
func wing(s: float, root: Vector3, arm: float, hand: float, chord: float, fingers: int, main: float, cover: float, tip_tone: float) -> void:
	side = s
	wrist = arm
	span = root.x * 1.0 + arm + hand
	var at := Vector3(root.x * s, root.y, root.z)
	var bend := Vector3(s * arm, 0.0, chord * 0.30) # the wrist lies a little before the shoulder
	var up := Vector3.UP
	var inner: int = fingers + 1
	for i in range(inner): # the long feathers of the arm, one beside the other
		var k: float = float(i) / float(inner)
		tone = main
		var r: Vector3 = at + bend * k + Vector3(0, 0.004 * k, -chord * 0.10)
		feather(r, r + Vector3(s * chord * (0.05 + 0.18 * k), -0.010, -chord * lerpf(0.86, 0.94, k)), arm / float(inner) * 0.82, up)
	for i in range(fingers): # the fingers of the hand, from the body outward; the outer ones stand free
		var k: float = float(i) / float(fingers - 1)
		tone = lerpf(main, tip_tone, k)
		var a: float = lerpf(0.30, 1.42, pow(k, 0.85)) # 0 = straight back, PI / 2 = straight out
		var long: float = hand * (0.86 + 0.34 * sin(k * 2.5)) * (1.0 if k < 0.95 else 0.90)
		var r: Vector3 = at + bend + Vector3(s * hand * 0.16 * k, 0.006 + 0.004 * float(i), chord * 0.03 - chord * 0.10 * (1.0 - k))
		feather(r, r + Vector3(s * sin(a) * long, 0.03 * k * hand, -cos(a) * long), chord * lerpf(0.13, 0.085, k), up, 0.86)
	for row in range(2): # two rows of small ones cover the roots
		var n: int = inner + 2
		for i in range(n):
			var k: float = (float(i) + 0.5) / float(n)
			tone = cover - 0.35 * float(row)
			var x: float = k * (arm + hand * 0.30)
			var fore: Vector3 = at + bend * minf(x / arm, 1.0) + Vector3(s * maxf(x - arm, 0.0), 0.012 + 0.008 * float(row), chord * (0.10 - 0.03 * float(row)))
			feather(fore, fore + Vector3(s * chord * 0.08, -0.004, -chord * [0.62, 0.36][row]), (arm + hand * 0.30) / float(n) * 0.85, up)
	# the front edge: a thin round arm that carries it all
	tone = cover
	for seg in [[at, at + bend], [at + bend, at + bend + Vector3(s * hand * 0.36, 0.0, -chord * 0.03)]]:
		var from: Vector3 = seg[0]
		var to: Vector3 = seg[1]
		var thick: float = chord * 0.075
		for q in [[Vector3(0, thick, 0), Vector3(0, 0, thick * 1.5)], [Vector3(0, 0, thick * 1.5), Vector3(0, -thick, 0)], [Vector3(0, -thick, -thick * 2.0), Vector3(0, thick, -thick * 2.0)], [Vector3(0, thick, -thick * 2.0), Vector3(0, thick, 0)]]:
			var n: Vector3 = ((q[0] as Vector3) + q[1]).normalized()
			for v in [from + q[0], to + q[0] * 0.7, to + q[1] * 0.7, from + q[0], to + q[1] * 0.7, from + q[1]]:
				_p(v, n, Vector2.ZERO, 0.0)
	side = 0.0
	wrist = 0.0
	span = 1.0

func tail(root: Vector3, back: Vector3, n: int, wide: float, open: float, t: float) -> void:
	for i in range(n):
		var k: float = float(i) / float(n - 1) * 2.0 - 1.0
		tone = t - 0.25 * absf(k)
		var r: Vector3 = root + Vector3(k * wide * 0.5, -0.004 * absf(k), 0)
		feather(r, r + back.rotated(Vector3.UP, -k * open) * (1.0 - 0.10 * absf(k)), wide * 0.62, Vector3.UP, 0.88)

# A folded wing lies along the flank: three layers of long feathers that run back and cross over the tail.
func shut(s: float, root: Vector3, back: Vector3, deep: float, main: float, cover: float) -> void:
	var out := Vector3(s, 0.28, 0).normalized()
	var down: Vector3 = back.cross(out).normalized() * (1.0 if back.cross(out).y < 0.0 else -1.0)
	for row in range(3):
		var n: int = [5, 5, 4][row]
		for i in range(n):
			var k: float = float(i) / float(n - 1)
			tone = lerpf(main, cover, 0.5 * float(row)) - 0.2 * k
			var r: Vector3 = root + down * deep * k * [0.62, 0.72, 0.80][row] + out * (0.006 * float(row) + 0.012 * sin(k * PI)) + back * 0.05 * float(2 - row)
			var long: float = [1.0, 0.70, 0.40][row] * (1.0 - 0.30 * k)
			feather(r, r + back * long - out * 0.02 * long - down * deep * 0.30 * k * long, deep * 0.20, out, 0.84)

func done() -> ArrayMesh:
	st.index()
	return st.commit()

# --- the two kinds --------------------------------------------------------------------------------------------------------------------------------

static func crow(flying: bool) -> ArrayMesh: # looks along +z; about 0.6 m long
	var b: RefCounted = (load("res://world_lab/bird_mesh.gd") as GDScript).new()
	if flying:
		b.body([[0, 0.015, -0.20, 0.012, 0.008, 0.5], [0, 0.02, -0.14, 0.040, 0.028, 0.5], [0, 0.025, -0.04, 0.066, 0.058, 0.5], [0, 0.03, 0.07, 0.066, 0.064, 0.6], [0, 0.042, 0.155, 0.046, 0.048, 0.7], [0, 0.060, 0.205, 0.040, 0.042, 0.7], [0, 0.064, 0.250, 0.034, 0.034, 0.6], [0, 0.056, 0.278, 0.018, 0.018, 1.5], [0, 0.048, 0.325, 0.011, 0.012, 1.7], [0, 0.034, 0.358, 0.002, 0.002, 1.5]])
		b.tail(Vector3(0, 0.02, -0.13), Vector3(0, -0.01, -0.22), 7, 0.075, 0.42, 0.5)
		for s in [-1.0, 1.0]:
			b.wing(s, Vector3(0.045, 0.055, 0.075), 0.22, 0.34, 0.20, 7, 0.4, 0.8, 0.3)
			b.ball(Vector3(s * 0.027, 0.074, 0.250), 0.007, 4.6)
	else:
		b.body([[0, 0.105, -0.17, 0.014, 0.010, 0.5], [0, 0.120, -0.10, 0.045, 0.036, 0.5], [0, 0.145, -0.01, 0.068, 0.066, 0.5], [0, 0.185, 0.065, 0.064, 0.068, 0.6], [0, 0.240, 0.105, 0.046, 0.048, 0.7], [0, 0.275, 0.125, 0.040, 0.042, 0.7], [0, 0.290, 0.160, 0.034, 0.034, 0.6], [0, 0.284, 0.188, 0.018, 0.019, 1.5], [0, 0.270, 0.232, 0.011, 0.012, 1.7], [0, 0.252, 0.262, 0.002, 0.002, 1.5]])
		b.tail(Vector3(0, 0.105, -0.12), Vector3(0, -0.075, -0.21), 5, 0.045, 0.10, 0.5)
		for s in [-1.0, 1.0]:
			b.shut(s, Vector3(s * 0.050, 0.215, 0.060), Vector3(0, -0.135, -0.30), 0.105, 0.35, 0.8)
			b.ball(Vector3(s * 0.027, 0.298, 0.158), 0.007, 4.6)
			b.leg([Vector3(s * 0.028, 0.10, 0.00), Vector3(s * 0.030, 0.045, -0.015), Vector3(s * 0.030, 0.0, 0.0)], 0.007, 0.8)
			for a in [-0.5, 0.0, 0.5, PI]:
				b.leg([Vector3(s * 0.030, 0.004, 0.0), Vector3(s * 0.030 + sin(a) * 0.045, 0.003, cos(a) * 0.045)], 0.005, 0.8)
	return b.done()

static func heron(flying: bool) -> ArrayMesh: # 1.35 m high when it stands, wings 1.9 m from tip to tip
	var b: RefCounted = (load("res://world_lab/bird_mesh.gd") as GDScript).new()
	if flying: # the neck lies back in an S, the legs trail
		b.body([[0, 0.02, -0.26, 0.016, 0.012, 4.2], [0, 0.02, -0.17, 0.050, 0.042, 4.4], [0, 0.02, -0.03, 0.080, 0.076, 4.6], [0, 0.03, 0.10, 0.072, 0.078, 4.6], [0, 0.02, 0.20, 0.046, 0.058, 4.6], [0, -0.02, 0.265, 0.032, 0.038, 4.5], [0, -0.035, 0.32, 0.028, 0.030, 4.5]], 10)
		b.body([[0, -0.035, 0.31, 0.027, 0.030, 4.5], [0, 0.015, 0.345, 0.026, 0.026, 4.5], [0, 0.070, 0.325, 0.025, 0.025, 4.6], [0, 0.105, 0.345, 0.026, 0.026, 4.7], [0, 0.112, 0.40, 0.031, 0.032, 4.7], [0, 0.106, 0.45, 0.022, 0.022, 4.2], [0, 0.100, 0.475, 0.013, 0.014, 1.4], [0, 0.090, 0.56, 0.007, 0.008, 1.2], [0, 0.080, 0.625, 0.001, 0.001, 1.0]], 8)
		b.tail(Vector3(0, 0.02, -0.20), Vector3(0, -0.01, -0.17), 5, 0.075, 0.30, 4.2)
		for s in [-1.0, 1.0]:
			b.wing(s, Vector3(0.055, 0.060, 0.120), 0.46, 0.50, 0.32, 9, 4.0, 4.7, 3.4)
			b.ball(Vector3(s * 0.024, 0.118, 0.418), 0.007, 0.0)
			b.leg([Vector3(s * 0.025, 0.0, -0.20), Vector3(s * 0.022, -0.01, -0.52), Vector3(s * 0.020, -0.02, -0.78)], 0.0095, 0.9)
			b.leg([Vector3(s * 0.020, -0.02, -0.77), Vector3(s * 0.030, -0.035, -0.90)], 0.006, 0.9)
	else:
		b.body([[0, 0.70, -0.30, 0.014, 0.010, 4.2], [0, 0.73, -0.20, 0.048, 0.042, 4.4], [0, 0.78, -0.06, 0.078, 0.088, 4.6], [0, 0.84, 0.08, 0.072, 0.092, 4.6], [0, 0.89, 0.16, 0.046, 0.062, 4.6], [0, 0.955, 0.195, 0.031, 0.036, 4.6]], 10)
		b.body([[0, 0.93, 0.185, 0.032, 0.038, 4.6], [0, 1.01, 0.205, 0.027, 0.028, 4.6], [0, 1.09, 0.175, 0.024, 0.025, 4.6], [0, 1.17, 0.135, 0.023, 0.024, 4.6], [0, 1.25, 0.125, 0.023, 0.024, 4.7], [0, 1.31, 0.155, 0.027, 0.027, 4.7], [0, 1.328, 0.205, 0.030, 0.031, 4.7], [0, 1.318, 0.25, 0.021, 0.021, 4.2], [0, 1.308, 0.275, 0.013, 0.014, 1.4], [0, 1.285, 0.37, 0.007, 0.008, 1.2], [0, 1.262, 0.44, 0.001, 0.001, 1.0]], 8)
		b.tail(Vector3(0, 0.72, -0.22), Vector3(0, -0.06, -0.17), 5, 0.05, 0.10, 4.2)
		for i in range(5): # long loose plumes on the back
			b.tone = 4.8
			var k: float = float(i) - 2.0
			b.feather(Vector3(k * 0.012, 0.87, 0.02), Vector3(k * 0.045, 0.60 + 0.02 * absf(k), -0.44 - 0.03 * float(i % 2)), 0.013, Vector3.UP, 0.7)
		b.feather(Vector3(0, 1.345, 0.17), Vector3(0.01, 1.29, 0.0), 0.007, Vector3.UP, 0.6)
		for s in [-1.0, 1.0]:
			b.shut(s, Vector3(s * 0.062, 0.915, 0.12), Vector3(0, -0.24, -0.50), 0.17, 4.0, 4.7)
			b.ball(Vector3(s * 0.024, 1.336, 0.222), 0.007, 0.0)
			b.leg([Vector3(s * 0.035, 0.74, -0.02), Vector3(s * 0.038, 0.58, 0.01), Vector3(s * 0.040, 0.38, 0.045), Vector3(s * 0.040, 0.0, 0.0)], 0.0105, 0.9)
			b.ball(Vector3(s * 0.040, 0.38, 0.045), 0.015, 0.9)
			for a in [-0.55, 0.0, 0.55, PI]:
				b.leg([Vector3(s * 0.040, 0.004, 0.0), Vector3(s * 0.040 + sin(a) * 0.085, 0.003, cos(a) * 0.085)], 0.006, 0.9)
	return b.done()
