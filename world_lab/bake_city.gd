extends SceneTree

# Draws the far city once, on the PC: three rings of buildings nobody could ever build, inked by the same shaders as the ruin near by, photographed in 64
# narrow upright strips into a picture that goes all the way round. In the game that is three plain cylinders and no geometry at all.
#   godot --path . --resolution 64x64 -s res://world_lab/bake_city.gd -- [scale=1.0] [only=far,mid,near]
# The picture holds tones, not colours: 0 = nothing there, else 0.1 + 0.9 x tone / 5.
const Kit := preload("res://world_lab/kit.gd")
const Ink := preload("res://world_lab/ink_mesh.gd")
const LOW: float = -0.045           # lowest and highest slope the picture holds
const HIGH: float = 0.76
const STRIPS: int = 64
const FULL: Vector2i = Vector2i(16384, 2048)
var kit := Kit.new()
var rng: RandomNumberGenerator
var parts: Dictionary = {}          # name -> {faces, lines}
var put: Dictionary = {}            # name -> Array[Transform3D]
var opt: Dictionary = {"scale": "1.0", "only": "far,mid,near"}
var stone: ShaderMaterial
var carved: ShaderMaterial          # figures, chains, bells
var line: ShaderMaterial
var dark: ShaderMaterial
var lamp: ShaderMaterial

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_go.call_deferred()

static func grey(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	var ramp := PackedColorArray()
	for i in range(6):
		ramp.append(Color.from_hsv(0, 0, 0.1 + 0.9 * float(i) / 5.0))
	m.set_shader_parameter("pal", ramp)
	m.set_shader_parameter("noise_tex", load("res://world_lab/noise.png"))
	m.set_shader_parameter("mist", 0.0)
	return m

func _part(key: String, m: Ink) -> void:
	parts[key] = m.commit()

func _put(key: String, at: Transform3D) -> void:
	if not put.has(key):
		put[key] = []
	(put[key] as Array).append(at)

func _go() -> void:
	rng = kit.rng
	stone = grey("res://world_lab/stone.gdshader")
	stone.set_shader_parameter("moss", 0.0)
	carved = grey("res://world_lab/stone.gdshader")
	for kv in [["moss", 0.0], ["courses", 0.0]]:
		carved.set_shader_parameter(kv[0], kv[1])
	line = grey("res://world_lab/line.gdshader")
	line.set_shader_parameter("px_min", 1.0)
	line.set_shader_parameter("width_m", 0.30)
	line.set_shader_parameter("px_max", 2.6)
	dark = grey("res://world_lab/stone.gdshader")
	for m in [stone, carved, dark]:
		m.set_shader_parameter("round_light", 1.0)
	for key in ["lit_tone", "half_tone", "dark_tone", "courses", "back_light"]:
		dark.set_shader_parameter(key, 0.0)
	lamp = grey("res://world_lab/stone.gdshader")
	lamp.set_shader_parameter("lit_tone", 5.0)
	lamp.set_shader_parameter("dark_tone", 5.0)
	lamp.set_shader_parameter("courses", 0.0)
	lamp.set_shader_parameter("round_light", 1.0)
	rng.seed = 11
	_part("bay2", kit.bay(10, 22, 2.4, 5.4, 3.0, 8.0, 6.4, 2, true))
	_part("bay3", kit.bay(16, 40, 3.4, 10.0, 4.0, 18.0, 12.0, 4, true))
	_part("slit", kit.bay(5, 16, 1.6, 1.7, 2.0, 8.0, 3.0, 1, true))
	_part("pin", kit.pinnacle(12, 2.2))
	_part("rib", kit.rib(40, 30, 1.0, 3.2))
	_part("pier", kit.pier(30, 2.2, false))
	_part("stump", kit.pier(24, 2.2, true))
	var spire := Ink.new()
	spire.lathe(Transform3D.IDENTITY, [Vector2(0.5, 0.0), Vector2(0.54, 0.02), Vector2(0.46, 0.04), Vector2(0.012, 1.0)], 8, true, PI / 8.0)
	for i in range(8):
		var a: float = TAU * float(i) / 8.0 + PI / 8.0
		for k in range(9):
			var t: float = 0.09 + 0.1 * float(k)
			var r: float = lerpf(0.46, 0.012, t)
			spire.box(Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3(0, 0, 1), 0.7), Vector3(cos(a) * r, 0.04 + 0.96 * t, sin(a) * r)), Vector3(0.10, 0.022, 0.05) * (1.0 - 0.5 * t))
	_part("spire", spire)
	var cube := Ink.new()
	cube.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Vector3.ONE)
	_part("cube", cube)
	var fig: Array = kit.figure(100.0, true)
	_part("figure", fig[0])
	_part("dark_hood", fig[1])
	var roof := Ink.new() # a steep gable, one wide, one tall, one long
	roof.slab(Transform3D(Basis.IDENTITY, Vector3.ZERO), PackedVector2Array([Vector2(0.54, 0.0), Vector2(0.0, 1.0), Vector2(-0.54, 0.0)]), 1.0)
	for i in range(5):
		roof.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.02, -0.4 + 0.2 * float(i))), Vector3(0.03, 0.12, 0.03))
	_part("roof", roof)
	_part("link", kit.link(16, 8, 2.2))
	_part("bell", kit.bell(10.0))
	_part("yoke", kit.yoke(10.0))
	var wheel := Ink.new() # a wheel of rings within rings, as in the old visions, standing still in the sky between two towers
	for j in range(3):
		var way: Array = []
		for i in range(49):
			var a: float = TAU * float(i) / 48.0
			way.append(Basis(Vector3(0.3, 1.0, 0.2).normalized(), float(j) * 1.05) * (Vector3(cos(a), sin(a), 0) * (10.0 - 1.4 * float(j))))
		wheel.sweep([Vector2(-0.9, -0.35), Vector2(-0.9, 0.35), Vector2(0.9, 0.35), Vector2(0.9, -0.35)], way, Basis(Vector3(0.3, 1.0, 0.2).normalized(), float(j) * 1.05) * Vector3(0, 0, 1))
	_part("wheel", wheel)
	var halo := Ink.new() # a plain ring with rays, as over the head of a saint
	var way_h: Array = []
	for i in range(49):
		var a: float = TAU * float(i) / 48.0
		way_h.append(Vector3(cos(a), sin(a), 0) * 10.0)
	halo.sweep([Vector2(-0.35, -0.3), Vector2(-0.35, 0.3), Vector2(0.35, 0.3), Vector2(0.35, -0.3)], way_h, Vector3(0, 0, 1))
	for i in range(24):
		var a: float = TAU * float(i) / 24.0
		var far: float = 3.4 if i % 2 == 0 else 1.7
		halo.box(Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(cos(a), sin(a), 0) * (10.9 + far * 0.5)), Vector3(far, 0.22, 0.22))
	_part("halo", halo)
	print("parts ready")
	for layer in str(opt["only"]).split(","):
		put.clear()
		for m in [stone, carved, dark]:
			m.set_shader_parameter("grain", {"far": 16.0, "mid": 9.0, "near": 3.0}[layer.get_slice("_", layer.get_slice_count("_") - 1)])
		call("_" + layer)
		await _photograph(layer)
	quit()

# --- building blocks. A tower stands at `at`, foot on the water; its faces look along its own axes.
func _face(at: Transform3D, w: float, y: float, high: float, key: String, share: float) -> void:
	# a wall `w` wide and `high` tall filled with windows of one kind; behind the openings there is only dark, seldom a lamp
	var size: Vector2 = {"bay2": Vector2(10, 22), "bay3": Vector2(16, 40), "slit": Vector2(5, 16)}[key]
	var n: int = maxi(1, int(round(w / (size.x * share))))
	var s: float = w / (float(n) * size.x)
	var rows: int = maxi(1, int(round(high / (size.y * s))))
	var sy: float = high / (float(rows) * size.y)
	for r in range(rows):
		for i in range(n):
			var x: float = (float(i) + 0.5) * size.x * s - w * 0.5
			_put(key, at * Transform3D(Basis.IDENTITY.scaled(Vector3(s, sy, s)), Vector3(x, y + float(r) * size.y * sy, 0)))
			if rng.randf() < 0.045:
				_put("lamp", at * Transform3D(Basis.IDENTITY.scaled(Vector3(size.x * s * 0.62, size.y * sy * 0.5, 0.4)), Vector3(x, y + (float(r) + 0.14) * size.y * sy, -1.6 * s)))

func tower(at: Transform3D, w: float, high: float, tiers: int, crown: String) -> void:
	var y: float = 0.0
	var wide: float = w
	for t in range(tiers):
		var h: float = (high * 0.72) * (0.5 if tiers == 1 else [0.42, 0.30, 0.18, 0.10, 0.06][mini(t, 4)]) * (1.0 if tiers > 2 else 1.25)
		_put("dark", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide * 0.93, h, wide * 0.93)), Vector3(0, y, 0)))
		var key: String = ["bay3", "bay2", "slit"][clampi(t + (0 if w > 40.0 else 1), 0, 2)]
		if rng.randf() < 0.25:
			key = "slit"
		for f in range(4):
			_face(at * Transform3D(Basis(Vector3.UP, PI * 0.5 * float(f)), Basis(Vector3.UP, PI * 0.5 * float(f)) * Vector3(0, 0, wide * 0.5)), wide, y, h, key, wide / 40.0 if wide > 60.0 else 1.0)
		for f in range(4): # stepped buttresses at the corners, each with its little spire
			var a: float = PI * 0.5 * float(f) + PI * 0.25
			var c := Vector3(cos(a), 0, sin(a)) * wide * 0.72
			var b: float = wide * 0.15
			for k in range(3):
				var q: float = 1.0 - 0.22 * float(k)
				_put("cube", at * Transform3D(Basis.IDENTITY.scaled(Vector3(b * q, h * 0.36, b * q)), Vector3(c.x, y + h * 0.33 * float(k), c.z)))
			_put("pin", at * Transform3D(Basis.IDENTITY.scaled(Vector3(b / 2.6, h * 0.030, b / 2.6)), Vector3(c.x, y + h * 0.98, c.z)))
		y += h
		_put("cube", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide * 1.10, h * 0.02 + 0.8, wide * 1.10)), Vector3(0, y - 0.4, 0)))
		wide *= rng.randf_range(0.70, 0.93)
	var left: float = high - y
	match crown:
		"spire":
			_put("spire", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide * 1.2, left, wide * 1.2)), Vector3(0, y, 0)))
			for f in range(4):
				var a: float = PI * 0.5 * float(f) + PI * 0.25
				_put("spire", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide * 0.30, left * 0.42, wide * 0.30)), Vector3(cos(a) * wide * 0.62, y, sin(a) * wide * 0.62)))
		"four":
			for f in range(8):
				var a: float = PI * 0.25 * float(f) + PI * 0.25
				_put("spire", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide * 0.26, left * (0.62 if f % 2 == 0 else 0.34), wide * 0.26)), Vector3(cos(a) * wide * 0.6, y, sin(a) * wide * 0.6)))
		_: # broken off: walls of different height
			for f in range(9):
				var a: float = TAU * float(f) / 9.0
				_put("cube", at * Transform3D(Basis(Vector3.UP, -a).scaled_local(Vector3(wide * 0.10, left * rng.randf_range(0.12, 0.75), wide * 0.30)), Vector3(cos(a) * wide * 0.46, y - 1.0, sin(a) * wide * 0.46)))

# A long steep-roofed hall with windows, buttresses and little spires: what fills the ground between the towers.
func hall(at: Transform3D, w: float, high: float, long: float) -> void:
	_put("dark", at * Transform3D(Basis.IDENTITY.scaled(Vector3(w * 0.9, high, long * 0.96)), Vector3.ZERO))
	for f in [0.0, PI]:
		_face(at * Transform3D(Basis(Vector3.UP, f), Basis(Vector3.UP, f) * Vector3(0, 0, long * 0.5)), w, 0.0, high, "bay3" if w > 26.0 else "bay2", 9.0)
	for f in [PI * 0.5, -PI * 0.5]:
		_face(at * Transform3D(Basis(Vector3.UP, f), Basis(Vector3.UP, f) * Vector3(0, 0, w * 0.5)), long, 0.0, high, "bay2", 1.0)
	_put("roof", at * Transform3D(Basis.IDENTITY.scaled(Vector3(w, high * 0.9, long)), Vector3(0, high, 0)))
	var n: int = maxi(2, int(long / 14.0))
	for i in range(n + 1):
		for s in [-1.0, 1.0]:
			var p := Vector3(s * w * 0.58, 0, (float(i) / float(n) - 0.5) * long)
			_put("cube", at * Transform3D(Basis.IDENTITY.scaled(Vector3(w * 0.10, high * 0.92, 2.4)), p))
			_put("pin", at * Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, high * 0.035, 1.0)), p + Vector3.UP * high * 0.92))

func bridge(a: Vector3, b: Vector3, thick: float) -> void:
	var run: Vector3 = b - a
	var n: int = maxi(1, int(round(run.length() / (thick * 3.4))))
	var turn: float = atan2(-run.z, run.x)
	var span: float = run.length() / float(n)
	for i in range(n):
		var from: Vector3 = a + run * (float(i) / float(n))
		var to: Vector3 = a + run * (float(i + 1) / float(n))
		var s: float = span / 40.0
		_put("rib", Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(s, s * 0.62, s * 1.4)), from - Vector3.UP * (span * 0.47)))
		_put("rib", Transform3D(Basis(Vector3.UP, turn + PI).scaled_local(Vector3(s, s * 0.62, s * 1.4)), to - Vector3.UP * (span * 0.47)))
		_put("cube", Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(span * 1.01, thick * 0.35, thick * 0.7)), (from + to) * 0.5))
		for foot in ([from, to] if i == n - 1 else [from]): # it stands on both its ends too
			_put("cube", Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(thick * 0.5, foot.y + thick * 0.2, thick * 0.6)), Vector3(foot.x, 0, foot.z)))

func chain(a: Vector3, b: Vector3, sag: float, size: float, first: int = 0) -> void:
	var n: int = maxi(1, int(a.distance_to(b) * 1.06 / (11.6 * size)))
	for i in range(n):
		var t: float = (float(i) + 0.5) / float(n)
		var p: Vector3 = a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		var go: Vector3 = ((b - a) - Vector3.UP * sag * 4.0 * (1.0 - 2.0 * t)).normalized()
		var side: Vector3 = go.cross(Vector3.UP).normalized()
		var basis := Basis(side, go, side.cross(go))
		if (i + first) % 2 == 1:
			basis = basis * Basis(Vector3.UP, PI * 0.5)
		_put("link", Transform3D(basis.scaled_local(Vector3.ONE * size), p))

# What a chain ends in: a tower with an iron band round it at that height and a block where the last link goes into the wall. -> the place on its axis
func anchor(at: Vector3, w: float, high: float, y: float, size: float, crown: String = "torn") -> Vector3:
	var t: Transform3D = _turned(at, 0.35)
	tower(t, w, high, 3, crown)
	for s in [0.0, 1.0]:
		_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(w * 1.02, size * 4.0, w * 1.02)), Vector3(0, y - size * (13.0 - 22.0 * s), 0)))
	_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(w * 1.16, size * 13.0, w * 0.42)), Vector3(0, y - size * 6.5, 0)))
	_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(w * 0.42, size * 13.0, w * 1.16)), Vector3(0, y - size * 6.5, 0)))
	return at + Vector3.UP * y

# A bell in its own house: two towers, a pointed arch between them, a cross-beam, a short chain, the yoke, the bell.
func belfry(az: float, r: float, turn: float, size: float) -> void:
	var t: Transform3D = _turned(polar(az, r), turn)
	for s in [-1.0, 1.0]:
		tower(t * Transform3D(Basis.IDENTITY, Vector3(s * 44.0 * size, 0, 0)), 24.0 * size, 215.0 * size, 3, "spire" if s > 0.0 else "torn")
		var side := Basis(Vector3.UP, 0.0 if s < 0.0 else PI)
		for z in [-7.0, 7.0]:
			_put("rib", t * Transform3D(side.scaled_local(Vector3(2.0, 1.35, 1.9) * size), Vector3(-s * -40.0, 118.0, z) * size))
	_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(84.0, 9.0, 20.0) * size), Vector3(0, 156.0 * size, 0)))
	_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(20.0, 16.0, 24.0) * size), Vector3(0, 146.0 * size, 0)))
	var b: Transform3D = t * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.75 * size), Vector3(0, 86.0 * size, 0))
	_put("bell", b)
	_put("yoke", b)
	chain(b * Vector3(0, 22.6, 0), t * (Vector3(0, 148.0, 0) * size), 0.0, 0.62 * size)

static func polar(az_deg: float, r: float) -> Vector3: # 0 = straight ahead (-z), + to the right
	var a: float = deg_to_rad(az_deg)
	return Vector3(sin(a) * r, 0, -cos(a) * r)

func _turned(p: Vector3, extra: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(-p.x, -p.z) + extra), p)

# The farthest: walls of the sky. Few, plain, enormous, some without an end inside the picture.
func _far() -> void:
	rng.seed = 21
	for i in range(38):
		var az: float = float(i) * 9.5 + rng.randf_range(-4.0, 4.0)
		var r: float = rng.randf_range(900.0, 1250.0)
		var w: float = rng.randf_range(60.0, 150.0)
		var high: float = rng.randf_range(260.0, 620.0)
		if i % 7 == 3:
			high = 1300.0
			w = 120.0
		var side: float = fposmod(az + 180.0, 360.0) - 180.0
		if side > -34.0 and side < 27.0: # the two moons stand free there
			high = rng.randf_range(120.0, 230.0)
			w = minf(w, 80.0)
		tower(_turned(polar(az, r), rng.randf_range(0.3, 1.0)), w, high, rng.randi_range(2, 4), ["spire", "four", "torn", "spire"][rng.randi() % 4])
	for i in range(64): # the low far edge
		hall(_turned(polar(float(i) * 5.7 + rng.randf_range(-1.5, 1.5), rng.randf_range(800.0, 890.0)), rng.randf_range(0.0, 1.5)), rng.randf_range(34.0, 60.0), rng.randf_range(50.0, 120.0), rng.randf_range(60.0, 130.0))
	for i in range(7):
		var az: float = float(i) * 51.0 + 14.0
		var y: float = rng.randf_range(90.0, 260.0)
		bridge(polar(az, 1000.0) + Vector3.UP * y, polar(az + rng.randf_range(16.0, 26.0), 1080.0) + Vector3.UP * (y + rng.randf_range(-20.0, 20.0)), 26.0)
	chain(anchor(polar(-61.0, 900.0), 92.0, 900.0, 610.0, 2.6), anchor(polar(-36.0, 960.0), 74.0, 470.0, 300.0, 2.6), 90.0, 2.6)
	chain(anchor(polar(35.0, 900.0), 76.0, 640.0, 420.0, 2.6), anchor(polar(66.0, 950.0), 96.0, 960.0, 660.0, 2.6), 80.0, 2.6)

# The city itself: one cathedral as big as a mountain straight ahead, and round the field what grew out of it.
func _mid() -> void:
	rng.seed = 5
	var c: Transform3D = _turned(polar(3.0, 560.0), 0.62)
	tower(c, 96.0, 380.0, 4, "spire")
	for f in range(4):
		var a: float = PI * 0.5 * float(f) + PI * 0.25
		var foot: Vector3 = c * (Vector3(cos(a), 0, sin(a)) * 118.0)
		tower(Transform3D(c.basis, foot), 40.0, 215.0, 3, "spire" if f != 1 else "torn")
		for k in range(3): # flying buttresses
			var from: Vector3 = foot + Vector3.UP * (62.0 + 34.0 * float(k))
			var to: Vector3 = c * (Vector3(cos(a), 0, sin(a)) * 62.0) + Vector3.UP * (96.0 + 40.0 * float(k))
			var way: Vector3 = to - from
			_put("rib", Transform3D(Basis(Vector3.UP, atan2(-way.z, way.x)).scaled_local(Vector3(way.length() / 20.0, (to.y - from.y) / 30.0, 1.6)), from))
	for i in range(23):
		var az: float = 26.0 + float(i) * 14.0 + rng.randf_range(-3.5, 3.5)
		if az > 334.0:
			break
		var r: float = rng.randf_range(430.0, 640.0)
		tower(_turned(polar(az, r), rng.randf_range(0.2, 1.1)), rng.randf_range(24.0, 62.0), rng.randf_range(110.0, 330.0), rng.randi_range(2, 4), ["spire", "four", "torn", "spire", "torn"][rng.randi() % 5])
	for i in range(58):
		var az: float = 13.0 + float(i) * 6.0 + rng.randf_range(-1.5, 1.5)
		if az < 340.0 and absf(az - 329.0) > 11.0 and absf(az - 118.0) > 11.0 and absf(az - 214.0) > 11.0: # the guards stand free
			hall(_turned(polar(az, rng.randf_range(400.0, 480.0)), rng.randf_range(0.2, 1.4)), rng.randf_range(16.0, 34.0), rng.randf_range(24.0, 62.0), rng.randf_range(34.0, 80.0))
	for s in [[24.0, 40.0, 70.0], [52.0, 88.0, 96.0], [118.0, 150.0, 60.0], [196.0, 236.0, 110.0], [262.0, 290.0, 80.0], [312.0, 340.0, 58.0]]:
		bridge(polar(s[0], 520.0) + Vector3.UP * s[2], polar(s[1], 540.0) + Vector3.UP * (s[2] + 8.0), 16.0)
	for s in [[-31.0, 470.0, 2.1, 0.25], [118.0, 440.0, 1.9, -0.2], [214.0, 420.0, 2.3, 0.15]]: # the guards
		var at: Transform3D = _turned(polar(s[0], s[1]), s[3])
		at.basis = at.basis.scaled_local(Vector3.ONE * float(s[2]))
		_put("figure", at)
		_put("dark_hood", at)
	# the great chain: from the cathedral to the first guard, twice round his breast; he was bound here, not posted
	var heart: Vector3 = c * Vector3(0, 226.0, 0)
	for y in [212.0, 240.0]:
		_put("cube", c * Transform3D(Basis.IDENTITY.scaled(Vector3(66.0, 5.0, 66.0)), Vector3(0, y, 0)))
	var g: Transform3D = _turned(polar(-31.0, 470.0), 0.25)
	for turn_no in range(2):
		var way: Array[Vector3] = []
		for i in range(41):
			var a: float = TAU * float(i) / 40.0
			way.append(g * Vector3(cos(a) * 41.0, 128.0 + 21.0 * float(turn_no) + sin(a + 0.6) * 9.0 * (1.0 if turn_no == 0 else -1.0), sin(a) * 31.0 + 2.0))
		for i in range(40):
			chain(way[i], way[i + 1], 0.0, way[i].distance_to(way[i + 1]) / 11.7, i)
	chain(g * Vector3(39.0, 146.0, -6.0), heart, 46.0, 1.3)
	# the wheels hang between towers, a chain on either side
	for s in [[41.0, 460.0, 182.0, 4.2, 64.0, 190.0], [168.0, 470.0, 150.0, 3.4, 147.0, 189.0]]:
		var hub: Transform3D = _turned(polar(s[0], s[1]) + Vector3.UP * float(s[2]), 0.5).scaled_local(Vector3.ONE * float(s[3]))
		_put("wheel", hub)
		var right: Vector3 = hub * Vector3(-9.6, 1.5, 0) # _turned looks back at the field
		var left: Vector3 = hub * Vector3(9.6, 1.5, 0)
		if right.cross(left).y < 0.0:
			var swap: Vector3 = right
			right = left
			left = swap
		if s[0] < 100.0:
			chain(left, heart, 26.0, 1.3)
			chain(right, anchor(polar(s[4], 500.0), 46.0, 330.0, 232.0, 1.3), 22.0, 1.3)
		else:
			chain(left, anchor(polar(s[4], 500.0), 42.0, 300.0, 205.0, 1.1), 18.0, 1.1)
			chain(right, anchor(polar(s[5], 500.0), 42.0, 270.0, 190.0, 1.1), 18.0, 1.1)
	belfry(72.0, 470.0, 0.35, 1.0)
	belfry(283.0, 450.0, -0.3, 0.92)

# Near by: what fell long ago. Walls with empty windows, stumps, an aqueduct, one broken spire that leans.
func _near() -> void:
	rng.seed = 8
	var az: float = 24.0
	while az < 338.0:
		var r: float = rng.randf_range(185.0, 260.0)
		var p: Vector3 = polar(az, r)
		var kind: int = rng.randi() % 6
		match kind:
			0, 1:
				var bays: int = rng.randi_range(2, 5)
				var at: Transform3D = _turned(p, rng.randf_range(-0.3, 0.3))
				for i in range(bays):
					var h: float = rng.randf_range(0.65, 1.15)
					_put("bay2" if kind == 0 else "bay3", at * Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, h, 1.0)), Vector3(float(i) * (10.0 if kind == 0 else 16.0), -2.0, 0)))
					_put("cube", at * Transform3D(Basis.IDENTITY.scaled(Vector3(3.0, (30.0 if kind == 0 else 48.0) * h * rng.randf_range(0.6, 1.1), 5.0)), Vector3((float(i) - 0.5) * (10.0 if kind == 0 else 16.0), -2.0, 0)))
				az += float(bays) * (10.0 if kind == 0 else 16.0) / r * 57.3 * 0.9
			2:
				tower(_turned(p, 0.6) * Transform3D(Basis(Vector3(0, 0, 1), rng.randf_range(-0.10, 0.10)), Vector3.ZERO), rng.randf_range(12.0, 20.0), rng.randf_range(60.0, 105.0), 2, ["torn", "spire"][rng.randi() % 2])
				az += 5.0
			3:
				for i in range(rng.randi_range(2, 5)):
					_put("stump" if rng.randf() < 0.6 else "pier", Transform3D(Basis(Vector3.UP, rng.randf()).scaled_local(Vector3.ONE * rng.randf_range(0.7, 1.3)), polar(az + float(i) * 2.6, r) - Vector3.UP * 1.0))
				az += 9.0
			4:
				var to: float = az + rng.randf_range(12.0, 22.0)
				bridge(p + Vector3.UP * 26.0, polar(to, r + 12.0) + Vector3.UP * 24.0, 5.0)
				az = to
			5:
				_put("figure", _turned(p, rng.randf_range(-0.5, 0.5)).scaled_local(Vector3.ONE * rng.randf_range(0.22, 0.40)))
				_put("dark_hood", put["figure"][-1])
				az += 5.0
		az += rng.randf_range(2.0, 7.0)
	for a in [-52.0, -24.0, 20.0, 29.0]:
		_put("stump", Transform3D(Basis(Vector3(0, 0, 1), rng.randf_range(-0.2, 0.2)).scaled_local(Vector3.ONE * 0.8), polar(a, 170.0) - Vector3.UP * 3.0))

# --- the two other worlds (planets.gd). Planet of Light: the same towers again and again, ruled with a ruler, a ring over each. Nothing is broken, nothing differs.
func _light_far() -> void:
	rng.seed = 3
	for i in range(48):
		var az: float = float(i) * 7.5 + 3.75
		var off: float = absf(fposmod(az + 180.0, 360.0) - 180.0)
		var high: float = 250.0 if off < 20.0 else (760.0 if i % 6 == 1 else 430.0)
		_put_light(az, 1050.0, 70.0 if i % 6 != 1 else 104.0, high, i % 2 == 1)
	for i in range(72):
		hall(_turned(polar(float(i) * 5.0, 850.0), 0.0), 58.0, 92.0, 60.0)

func _put_light(az: float, r: float, w: float, high: float, ringed: bool) -> void:
	rng.seed = 3 # every tower is the same tower
	tower(_turned(polar(az, r), 0.0), w, high, 4, "spire")
	if ringed:
		var t: Transform3D = _turned(polar(az, r) + Vector3.UP * high * 0.97, 0.0)
		_put("halo", t.scaled_local(Vector3.ONE * w * 0.062))

func _light_mid() -> void:
	for i in range(30):
		var az: float = float(i) * 12.0 + 6.0
		var off: float = absf(fposmod(az + 180.0, 360.0) - 180.0)
		if off < 12.0:
			continue
		if i % 5 == 2: # a watcher with a ring behind the head
			var at: Transform3D = _turned(polar(az, 470.0), 0.0)
			_put("figure", at.scaled_local(Vector3.ONE * 2.0))
			_put("dark_hood", at.scaled_local(Vector3.ONE * 2.0))
			_put("halo", at * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 4.4), Vector3(0, 176.0, -14.0)))
		else:
			_put_light(az, 560.0, 34.0, 236.0, i % 2 == 0)
	for i in range(60):
		if absf(fposmod(float(i) * 6.0 + 180.0, 360.0) - 180.0) > 8.0:
			bridge(polar(float(i) * 6.0, 430.0) + Vector3.UP * 40.0, polar(float(i + 1) * 6.0, 430.0) + Vector3.UP * 40.0, 9.0)

# Planet of Dark: no city but one thing that was never finished: walls without a top, shelves, shafts, ways that hang between them, and small lamps everywhere.
func block(at: Transform3D, w: float, high: float, deep: float) -> void:
	_put("dark", at * Transform3D(Basis.IDENTITY.scaled(Vector3(w * 0.96, high, deep)), Vector3(0, 0, -deep * 0.5)))
	var y: float = 0.0
	while y < high:
		var h: float = minf(rng.randf_range(22.0, 84.0), high - y + 1.0)
		var x: float = -w * 0.5
		while x < w * 0.5 - 1.0:
			var wide: float = minf(rng.randf_range(10.0, 46.0), w * 0.5 - x)
			var out: float = rng.randf_range(0.0, 16.0)
			var kind: int = rng.randi() % 7
			if kind < 3:
				_put("cube", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide * 0.97, h * 0.97, 10.0 + out)), Vector3(x + wide * 0.5, y, 0)))
				if rng.randf() < 0.5:
					_put("lamp", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide * 0.4, 1.6, 0.6)), Vector3(x + wide * 0.5, y + h * rng.randf_range(0.2, 0.8), 5.2 + out * 0.5)))
			elif kind < 5:
				_face(at * Transform3D(Basis.IDENTITY, Vector3(x + wide * 0.5, 0, 4.0)), wide, y, h, "slit", 1.0)
			else: # ribs of pipes, floor to ceiling
				var n: int = maxi(2, int(wide / 5.0))
				for k in range(n):
					_put("cube", at * Transform3D(Basis.IDENTITY.scaled(Vector3(wide / float(n) * 0.55, h, 6.0)), Vector3(x + wide * (float(k) + 0.5) / float(n), y, 3.0)))
			x += wide
		_put("cube", at * Transform3D(Basis.IDENTITY.scaled(Vector3(w * 1.02, 2.4, 22.0 + rng.randf_range(0.0, 14.0))), Vector3(0, y + h - 1.2, 0)))
		y += h

func _dark_far() -> void:
	rng.seed = 41
	for i in range(44):
		var az: float = float(i) * 8.2 + rng.randf_range(-1.5, 1.5)
		var off: float = absf(fposmod(az + 180.0, 360.0) - 180.0)
		var high: float = rng.randf_range(50.0, 120.0) if off < 22.0 else (1300.0 if i % 3 != 1 else rng.randf_range(380.0, 700.0))
		block(_turned(polar(az, rng.randf_range(880.0, 1150.0)), rng.randf_range(-0.2, 0.2)), rng.randf_range(120.0, 220.0), high, 90.0)
	for i in range(16):
		var az: float = 26.0 + float(i) * 19.0
		var y: float = rng.randf_range(160.0, 520.0)
		shelf(polar(az, 850.0), polar(az + rng.randf_range(9.0, 16.0), 850.0), y, rng.randf_range(14.0, 34.0))

# A way as thick as a house between two walls, hollow, with pillars under its roof.
func shelf(a: Vector3, b: Vector3, y: float, thick: float) -> void:
	var run: Vector3 = b - a
	var t := Transform3D(Basis(Vector3.UP, atan2(-run.z, run.x)), (a + b) * 0.5)
	for k in [0.0, 1.0]:
		_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(run.length(), thick * 0.22, thick)), Vector3(0, y + thick * 0.78 * float(k), 0)))
	_put("dark", t * Transform3D(Basis.IDENTITY.scaled(Vector3(run.length(), thick * 0.8, thick * 0.5)), Vector3(0, y + 1.0, 0)))
	var n: int = maxi(3, int(run.length() / (thick * 0.7)))
	for i in range(n):
		var x: float = ((float(i) + 0.5) / float(n) - 0.5) * run.length()
		_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(thick * 0.10, thick * 0.6, thick * 0.9)), Vector3(x, y + thick * 0.2, 0)))
		if i % 4 == 1:
			_put("lamp", t * Transform3D(Basis.IDENTITY.scaled(Vector3(thick * 0.16, thick * 0.12, thick * 0.55)), Vector3(x + thick * 0.35, y + thick * 0.5, 0)))
			_put("cube", t * Transform3D(Basis.IDENTITY.scaled(Vector3(thick * 0.05, thick * rng.randf_range(1.0, 5.0), thick * 0.05)), Vector3(x, y - thick * 0.9, 0)))

func _dark_mid() -> void:
	rng.seed = 17
	var spots: Array[float] = []
	for i in range(19):
		var az: float = 27.0 + float(i) * 17.0 + rng.randf_range(-3.0, 3.0)
		spots.append(az)
		block(_turned(polar(az, 540.0), rng.randf_range(-0.3, 0.3)), rng.randf_range(50.0, 104.0), rng.randf_range(150.0, 460.0) if i % 4 != 0 else 900.0, 50.0)
	for i in range(18): # they hang from wall to wall
		for k in range(rng.randi_range(1, 3)):
			shelf(polar(spots[i], 520.0), polar(spots[i + 1], 520.0), rng.randf_range(34.0, 150.0) + 70.0 * float(k), rng.randf_range(7.0, 15.0))

func _photograph(layer: String) -> void:
	var k: float = float(opt["scale"])
	var size := Vector2i(int(float(FULL.x) * k), int(float(FULL.y) * k))
	var vp := SubViewport.new()
	@warning_ignore("integer_division")
	vp.size = Vector2i(size.x / STRIPS, size.y)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var tris: int = 0
	for key in put:
		var d: Dictionary = parts["cube" if key in ["dark", "lamp"] else key]
		for kind in ["faces", "lines"]:
			if key in ["dark", "lamp", "dark_hood"] and kind == "lines":
				continue
			var sectors: Dictionary = {} # so that a strip draws only what stands in it
			for at in put[key]:
				var sec: int = int(floor(atan2((at as Transform3D).origin.x, -at.origin.z) / TAU * 48.0))
				if not sectors.has(sec):
					sectors[sec] = []
				(sectors[sec] as Array).append(at)
			for sec in sectors:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = d[kind]
				mm.instance_count = (sectors[sec] as Array).size()
				for i in range(mm.instance_count):
					mm.set_instance_transform(i, sectors[sec][i])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.material_override = line if kind == "lines" else (dark if key in ["dark", "dark_hood"] else (lamp if key == "lamp" else (carved if key in ["figure", "link", "bell", "wheel", "yoke", "halo"] else stone)))
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				vp.add_child(mi)
				@warning_ignore("integer_division")
				tris += (mm.mesh as ArrayMesh).surface_get_array_index_len(0) / 3 * mm.instance_count
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	vp.add_child(we)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.make_current()
	var near: float = 40.0
	cam.near = near
	cam.far = 3000.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.set_frustum(near * (HIGH - LOW), Vector2(0.0, near * (HIGH + LOW) * 0.5), near, 3000.0)
	cam.position = Vector3(0, 2.0, 0)
	var out := Image.create_empty(size.x, size.y, false, Image.FORMAT_L8)
	# seen along the middle of a strip: strips are flat, 5.6 degrees each, so the bend between two is not visible
	for s in range(STRIPS):
		cam.rotation = Vector3(0, -TAU * (float(s) + 0.5) / float(STRIPS), 0)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		var data: PackedByteArray = img.get_data()
		var grey_px := PackedByteArray()
		grey_px.resize(vp.size.x * vp.size.y)
		for i in range(grey_px.size()):
			grey_px[i] = data[i * 4] if data[i * 4 + 3] > 127 else 0
		out.blit_rect(Image.create_from_data(vp.size.x, vp.size.y, false, Image.FORMAT_L8, grey_px), Rect2i(Vector2i.ZERO, vp.size), Vector2i(s * vp.size.x, 0))
	out.save_png(str(opt.get("dir", "res://world_lab/art")) + "/city_%s.png" % layer)
	print("%s: %d triangles, %d kinds" % [layer, tris, put.size()])
	vp.queue_free()
