extends "res://world_lab/places.gd"

# The two other worlds (Claude's proposal, 12-29), built from the same parts, drawn by the same pens, in colours of their own. One walks there through the two rings beside the
# nave (gate.gd).
#   The Planet of Light: everything is even, whole, clean and ruled with a ruler. Rows of the kneeling, a throne so high that nobody has seen who sits on it. Only
#   behind the walls lies what did not fit. (The story: the Light is the corrupt one.)
#   The Planet of Dark: a shaft between two walls without a top, never finished, no moon but an eclipse. Those who stand there bow to whoever comes, and
#   somebody has lit a lamp for every few steps. (The Dark is the polite one.)
const Field := preload("res://world_lab/field.gd")
const LIGHT: Dictionary = {"pool": [17.0, 30.0], "wall": 126.0, "throne": -330.0}
const DARK: Dictionary = {"canal": [15.0, 21.0], "wall": 31.0, "round": Vector2(0.0, -236.0), "round_r": 58.0, "ring": -322.0}
const LOOKS: Dictionary = {
	"light": {"moon": Vector3(0.0, 0.330, -0.944), "light": Vector3(-0.44, 0.72, -0.54), "size": 0.125, "kind": 1, "air": Vector2(4.35, 1.55), "clouds": 0.0, "home": Vector3(0.62, 0.42, -0.55), "mist": 0.75,
		"rings": [["light_far", 3000.0, 0.62, 3.85, 0.13], ["light_mid", 1500.0, 0.34, 3.6, 0.10]]},
	"dark": {"moon": Vector3(0.0, 0.225, -0.974), "light": Vector3(0.25, 0.74, -0.62), "size": 0.120, "kind": 2, "air": Vector2(2.3, 2.2), "clouds": 0.0, "home": Vector3(0.36, 0.60, -0.72), "mist": 0.60,
		"rings": [["dark_far", 3000.0, 0.62, 2.0, 0.11], ["dark_mid", 1500.0, 0.42, 1.55, 0.09]]}}

func build() -> void:
	if world.plan == "light":
		_light()
	else:
		_dark()

func put(key: String, at: Vector3, size: Vector3 = Vector3.ONE, turn: float = 0.0) -> int:
	return yard.put(key, Transform3D(Basis(Vector3.UP, turn).scaled_local(size), at))

func _cube(key: String, m: ShaderMaterial = null, casts: bool = true) -> void:
	var c := Ink.new()
	c.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Vector3.ONE)
	yard.define(key, c, c, "big", m, casts)

static func ring(r: float, thick: float, rays: int, long: float, n: int = 40) -> Ink: # a ring that stands upright, with rays
	var m := Ink.new()
	var way: Array = []
	for i in range(n + 1):
		var a: float = TAU * float(i) / float(n)
		way.append(Vector3(cos(a), sin(a), 0) * r)
	m.sweep([Vector2(-thick, -thick * 0.8) * 0.5, Vector2(-thick, thick * 0.8) * 0.5, Vector2(thick, thick * 0.8) * 0.5, Vector2(thick, -thick * 0.8) * 0.5], way, Vector3(0, 0, 1))
	for i in range(rays):
		var a: float = TAU * float(i) / float(rays)
		var far: float = long * (1.0 if i % 2 == 0 else 0.5)
		m.box(Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(cos(a), sin(a), 0) * (r + thick * 0.5 + far * 0.5)), Vector3(far, thick * 0.45, thick * 0.45))
	return m

# A robed one from rings along a bent back. how = [[y, z, half width, half depth], ...] from the ground up
static func robed(how: Array, n: int, folds: float) -> Ink:
	var m := Ink.new()
	m.crease_deg = 30.0
	m.smooth_deg = 26.0
	var rings: Array = []
	for q in how:
		var row: Array[Vector3] = []
		for i in range(n):
			var a: float = TAU * float(i) / float(n)
			var k: float = 1.0 + folds * float(q[4]) * (absf(sin(a * 3.5 + 0.4)) - 0.6)
			row.append(Vector3(cos(a) * float(q[2]) * k, float(q[0]) + sin(a) * float(q[5]), float(q[1]) + sin(a) * float(q[3]) * k))
		rings.append(row)
	m.loft(rings, false, true)
	return m

# --- the Planet of Light -------------------------------------------------------------------------------------------------------------------------------------------------

func _light() -> void:
	const Z0: float = 131.0
	yard.define("pier22", kit.pier(22.0, 1.25, false), kit.far_pier(22.0, 1.25), "small")
	for h in [4.0, 8.0]:
		yard.define("stump%d" % h, kit.pier(h, 1.25, true), kit.far_stump(h, 1.25), "small")
	yard.define("front", kit.bay(12.0, 27.0, 2.2, 6.0, 5.5, 9.5, 6.6, 3), kit.far_bay(12.0, 27.0, 2.2, 6.0, 5.5, 9.5, 6.6, 3), "big")
	yard.define("door", kit.bay(12.0, 27.0, 2.2, 7.4, 0.12, 12.0, 8.2, 1), kit.far_bay(12.0, 27.0, 2.2, 7.4, 0.12, 12.0, 8.2), "big")
	yard.define("pin_big", kit.pinnacle(12.0, 2.2), kit.far_pinnacle(12.0, 2.2), "big")
	yard.define("spire", kit.spire(true), kit.spire(false), "big")
	_cube("cube")
	for i in range(2):
		yard.define("tree%d" % i, kit.tree(9.0 + 5.0 * float(i)), kit.tree(9.0 + 5.0 * float(i), 2), "small", world.void_mat)
	_figure = kit.figure(26.0, false, 48)[0]
	yard.define("guard", _figure, kit.figure(26.0, false, 18)[0], "big", world.carved)
	var hood: Ink = kit.figure(26.0, false, 48)[1]
	yard.define("hood", hood, hood, "big", world.void_mat, false)
	yard.define("halo", ring(24.0, 1.1, 36, 5.0, 64), ring(24.0, 1.3, 0, 0.0, 28), "big", world.carved, false)
	yard.define("crown", ring(1.9, 0.16, 12, 0.7, 24), ring(1.9, 0.2, 0, 0.0, 10), "small", world.carved, false)
	# the kneeling: every one the same one
	var kneel: Array = [[0.0, 0.0, 0.74, 0.98, 1.0, 0.0], [0.30, -0.02, 0.70, 0.92, 1.0, 0.0], [0.82, -0.20, 0.50, 0.58, 0.8, 0.0], [1.38, -0.05, 0.40, 0.38, 0.5, 0.05], [1.82, 0.16, 0.42, 0.30, 0.3, 0.10], [2.02, 0.34, 0.20, 0.20, 0.0, 0.10], [2.18, 0.46, 0.21, 0.24, 0.0, 0.12], [2.42, 0.50, 0.17, 0.20, 0.0, 0.08], [2.58, 0.44, 0.05, 0.06, 0.0, 0.0]]
	var one: Ink = robed(kneel, 14 if not world.phone else 10, 0.30)
	for s in [-1.0, 1.0]:
		one.box(Transform3D(Basis(Vector3.UP, -s * 0.35) * Basis(Vector3.RIGHT, 0.5), Vector3(s * 0.20, 1.50, 0.56)), Vector3(0.20, 0.20, 0.72))
	var few: Ink = robed([kneel[0], kneel[2], kneel[4], kneel[7], kneel[8]], 6, 0.0)
	yard.define("kneeling", one, few, "small", world.carved)
	# the way and the basins
	for i in range(21):
		var z: float = 104.0 - 18.0 * float(i)
		for s: float in [-1.0, 1.0]:
			var id: int = pillar("pier22", Vector2(s * 13.6, z), 22.0, 1.25, 0.0, "stump%d" % (4 if i % 2 == 0 else 8))
			world.solids[-1]["id"] = id
			put("crown", Vector3(s * 13.6, 24.3, z))
	# the rows of the kneeling; they look at the throne and at nothing else
	for r in range(8):
		var x: float = 34.0 + 10.0 * float(r)
		for i in range(31):
			var z: float = 98.0 - 12.0 * float(i)
			for s: float in [-1.0, 1.0]:
				if absf(fposmod(z, 72.0) - 36.0) < 4.5:
					continue
				var t := Transform3D(Basis(Vector3.UP, PI).scaled_local(Vector3.ONE * 1.25), Vector3(s * x, world.field.at(s * x, z) - 0.05, z))
				world.solid({"at": t.origin, "r": 1.0, "high": 3.2, "id": yard.put("kneeling", t), "swap": "", "kind": "grave"})
	# the walls, bay after bay
	var w: float = LIGHT["wall"]
	for i in range(35):
		var z: float = Z0 - 6.0 - 12.0 * float(i)
		var door: bool = i in [8, 17, 26]
		for s: float in [-1.0, 1.0]:
			yard.put("door" if door else "front", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * w, -0.3, z)))
			if i % 2 == 0:
				put("pin_big", Vector3(s * w, 26.6, z + 6.0), Vector3(1.0, 1.25, 1.0))
			if door:
				for k: float in [-1.0, 1.0]:
					box(Transform3D(Basis.IDENTITY, Vector3(s * w, 13.0, z + k * 4.85)), Vector3(2.2, 27.0, 2.3))
			else:
				box(Transform3D(Basis.IDENTITY, Vector3(s * w, 13.0, z)), Vector3(2.2, 27.0, 12.0))
	for i in range(7): # towers behind it, one like the other
		var z: float = 96.0 - 60.0 * float(i)
		for s: float in [-1.0, 1.0]:
			var at := Vector3(s * (w + 26.0), -0.5, z)
			put("cube", at, Vector3(15.0, 46.0, 15.0))
			put("cube", at + Vector3.UP * 46.0, Vector3(16.4, 1.6, 16.4))
			put("cube", at + Vector3.UP * 47.6, Vector3(11.0, 16.0, 11.0))
			put("spire", at + Vector3.UP * 63.6, Vector3(13.0, 34.0, 13.0))
			box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 23.0), Vector3(15.0, 46.0, 15.0))
	# rings that hang on nothing
	for z in [58.0, -66.0, -190.0]:
		yard.put("halo", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 47.0, z)))
	_throne()
	# what lies behind the walls: the ones that were not alike, thrown there, and everything that grows wild
	for i in range(26):
		var s: float = -1.0 if i % 2 == 0 else 1.0
		var p := Vector2(s * rng.randf_range(w + 44.0, w + 120.0), rng.randf_range(-250.0, 110.0))
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -1.36) * Basis(Vector3.UP, rng.randf_range(-1.2, 1.2)).scaled_local(Vector3.ONE * rng.randf_range(0.30, 0.55)), on(p, 0.5) + Vector3.UP * 1.6)
		yard.put("guard", t)
		yard.put("hood", t)
	for i in range(34):
		var s: float = -1.0 if i % 2 == 0 else 1.0
		var p := Vector2(s * rng.randf_range(w + 40.0, w + 150.0), rng.randf_range(-260.0, 120.0))
		yard.put("tree%d" % ((i >> 1) % 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), on(p)))
		if i % 5 == 0:
			var q := p + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14))
			yard.put("halo", Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.2, 0.7)).scaled_local(Vector3.ONE * 0.4), on(q) + Vector3.UP * 3.0))
	world._gates()

func _throne() -> void:
	var z: float = LIGHT["throne"]
	for i in range(8):
		var size := Vector3(150.0 - 14.0 * float(i), 1.5, 84.0 - 8.0 * float(i))
		var at := Vector3(0, 1.5 * float(i) - 0.4, z - 4.0 * float(i))
		put("cube", at, size)
		box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.75), size)
	var seat := Vector3(0, 11.4, z - 26.0)
	for s: float in [-1.0, 1.0]:
		put("cube", seat + Vector3(s * 27.0, 0, 0), Vector3(9.0, 58.0, 12.0))
		put("spire", seat + Vector3(s * 27.0, 58.0, 0), Vector3(10.0, 32.0, 10.0))
		box(Transform3D(Basis.IDENTITY, seat + Vector3(s * 27.0, 29.0, 0)), Vector3(9.0, 58.0, 12.0))
	var who := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 3.2), seat - Vector3.UP * 2.0)
	yard.put("guard", who)
	yard.put("hood", who)
	box(Transform3D(Basis.IDENTITY, seat + Vector3.UP * 20.0), Vector3(34.0, 40.0, 22.0))
	yard.put("halo", Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 1.5, 1.8)), seat + Vector3(0, 74.0, -13.0)))

# --- the Planet of Dark --------------------------------------------------------------------------------------------------------------------------------------------------

const TALL: float = 36.0   # one storey of the wall
const LONG: float = 24.0

func _wall(kind: int, fine: bool) -> Ink: # one piece, front at z = 0 toward +z
	var m := Ink.new()
	var dice := RandomNumberGenerator.new()
	dice.seed = 90 + kind
	m.box(Transform3D(Basis.IDENTITY, Vector3(0, TALL * 0.5, -5.0)), Vector3(LONG, TALL, 6.0))
	var up: float = 0.0
	while up < TALL - 1.0:
		var h: float = minf(dice.randf_range(6.0, 13.0), TALL - up)
		var x: float = -LONG * 0.5
		while x < LONG * 0.5 - 0.5:
			var w: float = minf(dice.randf_range(3.6, 10.0), LONG * 0.5 - x)
			if LONG * 0.5 - x - w < 2.0:
				w = LONG * 0.5 - x
			var out: float = dice.randf_range(0.3, 2.6)
			match dice.randi() % 5:
				0, 1: # a closed box
					m.box(Transform3D(Basis.IDENTITY, Vector3(x + w * 0.5, up + h * 0.5, -2.0 + out * 0.5)), Vector3(w * 0.97, h * 0.96, out))
				2, 3: # pipes from floor to floor
					if fine:
						var n: int = maxi(2, int(w / 1.3))
						for i in range(n):
							m.box(Transform3D(Basis.IDENTITY, Vector3(x + w * (float(i) + 0.5) / float(n), up + h * 0.5, -1.7)), Vector3(w / float(n) * 0.5, h, 0.6))
				_: # a deep place with a sill
					if fine:
						m.box(Transform3D(Basis.IDENTITY, Vector3(x + w * 0.5, up + h * 0.10, -1.2)), Vector3(w * 0.9, h * 0.2, 1.6))
						for s: float in [-0.44, 0.0, 0.44]:
							m.box(Transform3D(Basis.IDENTITY, Vector3(x + w * (0.5 + s), up + h * 0.5, -1.7)), Vector3(0.35, h, 0.7))
			x += w
		m.box(Transform3D(Basis.IDENTITY, Vector3(0, up + h - 0.25, -1.0)), Vector3(LONG * 1.004, 0.5, 2.4 + dice.randf_range(0.0, 1.8)))
		up += h
	return m

func _shelf(fine: bool) -> Ink: # a way as thick as a house, 24 m of it
	var m := Ink.new()
	for up in [0.6, 7.4]:
		m.box(Transform3D(Basis.IDENTITY, Vector3(0, up, 0)), Vector3(LONG * 1.004, 1.2, 8.0))
	m.box(Transform3D(Basis.IDENTITY, Vector3(0, 4.0, 0)), Vector3(LONG, 5.6, 3.6))
	if fine:
		for i in range(6):
			for s: float in [-1.0, 1.0]:
				m.box(Transform3D(Basis.IDENTITY, Vector3((float(i) - 2.5) * 4.0, 4.0, s * 3.4)), Vector3(0.5, 5.6, 0.5))
		for q in [[-7.0, 6.0, 1.0], [3.0, 11.0, -2.0], [9.0, 4.0, 2.4]]: # what hangs under it
			m.box(Transform3D(Basis.IDENTITY, Vector3(q[0], -float(q[1]) * 0.5, q[2])), Vector3(0.28, q[1], 0.28))
			m.box(Transform3D(Basis.IDENTITY, Vector3(q[0], -float(q[1]), q[2])), Vector3(1.0, 1.4, 1.0))
	return m

func _cable(sag: float, n: int) -> Ink: # from wall to wall, 1 = the whole span
	var m := Ink.new()
	var way: Array = []
	for i in range(n + 1):
		var t: float = float(i) / float(n)
		way.append(Vector3((t - 0.5) * 72.0, -sag * 4.0 * t * (1.0 - t), 0))
	var sec: Array = []
	for i in range(5):
		sec.append(Vector2.from_angle(-TAU * float(i) / 5.0) * 0.26)
	m.sweep(sec, way, Vector3(0, 0, 1))
	return m

func _dark() -> void:
	var plate: ShaderMaterial = world.mat("stone") # not laid stone by stone but cast in plates as large as houses
	for kv in [["block", Vector2(8.0, 4.4)], ["moss", 0.15], ["wet_y", 0.10], ["courses", 0.8]]:
		plate.set_shader_parameter(kv[0], kv[1])
	for k in range(4):
		yard.define("wall%d" % k, _wall(k, true), _wall(k, false), "big", plate)
	yard.define("shelf", _shelf(true), _shelf(false), "big", plate)
	yard.define("cable0", _cable(7.0, 14), _cable(7.0, 6), "big", world.void_mat, false)
	yard.define("cable1", _cable(13.0, 14), _cable(13.0, 6), "big", world.void_mat, false)
	_cube("cube")
	var warm: ShaderMaterial = world.mat("stone")
	for kv in [["lit_tone", 5.0], ["dark_tone", 5.0], ["moss", 0.0], ["courses", 0.0], ["back_light", 0.0]]:
		warm.set_shader_parameter(kv[0], kv[1])
	_cube("glow", warm, false)
	var post := Ink.new() # a lamp: foot, post, four thin bars and a roof
	post.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0)), Vector3(0.9, 0.4, 0.9), 0.8)
	post.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), Vector3(0.22, 2.6, 0.22))
	post.box(Transform3D(Basis.IDENTITY, Vector3(0, 2.95, 0)), Vector3(0.80, 0.12, 0.80))
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		post.box(Transform3D(Basis.IDENTITY, Vector3(c.x * 0.34, 3.4, c.y * 0.34)), Vector3(0.07, 0.8, 0.07))
	post.box(Transform3D(Basis.IDENTITY, Vector3(0, 4.05, 0)), Vector3(1.05, 0.5, 1.05), 0.15)
	yard.define("post", post, null, "tiny")
	var lit := Ink.new()
	lit.box(Transform3D(Basis.IDENTITY, Vector3(0, 3.40, 0)), Vector3(0.46, 0.66, 0.46))
	yard.define("flame", lit, lit, "small", warm, false)
	var pool := Ink.new() # its light on the plates
	pool._fan(Ink.circle(3.6, 20, 0.0), false)
	yard.define("pool", pool, pool, "small", world.mat("pool"), false)
	# those who greet: nine metres, bent from the hip, hands laid together
	var bow: Array = [[0.0, 0.0, 1.55, 1.45, 1.0, 0.0], [0.5, 0.0, 1.45, 1.35, 1.0, 0.0], [2.4, -0.10, 1.12, 1.02, 0.9, 0.0], [4.2, -0.15, 0.98, 0.86, 0.7, 0.0], [5.4, 0.10, 0.98, 0.76, 0.5, 0.35], [6.3, 0.90, 1.05, 0.66, 0.4, 0.62], [6.9, 1.85, 1.12, 0.52, 0.2, 0.75], [7.0, 2.45, 0.60, 0.36, 0.0, 0.60], [6.95, 2.85, 0.52, 0.36, 0.0, 0.62], [6.75, 3.45, 0.44, 0.30, 0.0, 0.55], [6.5, 3.75, 0.12, 0.10, 0.0, 0.10]]
	var fine: Ink = robed(bow, 24, 0.26)
	var plain: Ink = robed(bow, 10, 0.0)
	for m in [fine, plain]:
		for s: float in [-1.0, 1.0]:
			m.box(Transform3D(Basis(Vector3.UP, -s * 0.42) * Basis(Vector3.RIGHT, 0.95), Vector3(s * 0.62, 5.15, 1.95)), Vector3(0.44, 0.44, 2.3))
	yard.define("bowing", fine, plain, "big", world.carved)
	# the two walls
	var w: float = DARK["wall"]
	for s: float in [-1.0, 1.0]:
		for i in range(19):
			var z: float = 154.0 - LONG * float(i)
			var off: float = w + [0.0, 3.0, 7.0, 1.5, 5.0, 0.0, 9.0][(i * 3 + (2 if s > 0.0 else 0)) % 7]
			var by: Vector2 = Vector2(s * off, z) - (DARK["round"] as Vector2)
			if absf(by.y) < float(DARK["round_r"]) + 8.0: # the walls step back round the flooded place
				off = maxf(off, sqrt(maxf(pow(float(DARK["round_r"]) + 13.0, 2.0) - by.y * by.y, 0.0)))
			var turn: float = -s * PI * 0.5
			var high: int = 1 + (i * 5) % 3 if s > 0.0 else 2 + (i * 5 + 3) % 4 # low on the side the light comes from
			var body: Dictionary = {"t": Transform3D(Basis.IDENTITY, Vector3(s * (off + 4.0), TALL * 0.5 * float(mini(high, 2)), z)), "box": Vector3(8.0, TALL * float(mini(high, 2)), LONG), "of": [], "of_at": []}
			world.bodies.append(body)
			for k in range(high):
				var piece: String = "wall%d" % ((i + k * 3 + (1 if s > 0.0 else 0)) % 4)
				var at := Transform3D(Basis(Vector3.UP, turn), Vector3(s * (off + 1.2 * float(k)), TALL * float(k) - 0.4, z))
				yard.put(piece, at)
				if k < 2:
					body["of"].append(piece)
					body["of_at"].append(at)
			for k in range(3): # small warm windows, never two alike
				yard.put("glow", Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(rng.randf_range(0.5, 2.4), rng.randf_range(0.35, 0.9), 0.3)), Vector3(s * (off - 0.55), rng.randf_range(5.0, TALL * float(high) - 4.0), z + rng.randf_range(-9.0, 9.0))))
	# ways that cross over one's head
	for q in [[118.0, 46.0], [82.0, 27.0], [74.0, 74.0], [34.0, 52.0], [-2.0, 31.0], [-34.0, 82.0], [-58.0, 44.0], [-108.0, 26.0], [-126.0, 63.0], [-158.0, 92.0]]:
		for k in range(4):
			yard.put("shelf", Transform3D(Basis.IDENTITY, Vector3((float(k) - 1.5) * LONG, q[1], q[0])))
		for k in range(3):
			yard.put("glow", Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 0.8, 8.2)), Vector3(rng.randf_range(-26.0, 26.0), float(q[1]) + 3.4, q[0])))
	for i in range(18):
		yard.put("cable%d" % (i % 2), Transform3D(Basis(Vector3.UP, rng.randf_range(-0.35, 0.35)), Vector3(0, rng.randf_range(24.0, 78.0), 120.0 - 16.0 * float(i))))
	# lamps along the way, and those who greet between them
	for i in range(23):
		var z: float = 112.0 - 12.0 * float(i)
		for s: float in [-1.0, 1.0]:
			var p := Vector2(s * 8.4, z)
			if i % 3 == 1:
				var at: Vector3 = y(Vector2(s * 11.6, z), 0.1)
				var t := Transform3D(Basis(Vector3.UP, -s * (PI * 0.5 - 0.5)), at)
				yard.put("bowing", t)
				box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 3.4), Vector3(2.2, 6.8, 2.2))
				continue
			var at2: Vector3 = y(p, 0.05)
			world.solid({"at": at2, "r": 0.35, "high": 4.2, "id": yard.put("post", Transform3D(Basis.IDENTITY, at2)), "swap": "", "kind": "grave", "ivy": yard.put("flame", Transform3D(Basis.IDENTITY, at2)), "pool": yard.put("pool", Transform3D(Basis.IDENTITY, at2 + Vector3.UP * 0.15))})
	# the great ring at the end, and through it the eclipse
	var big: Ink = ring(43.0, 6.4, 0, 0.0, 72)
	var small: Ink = ring(43.0, 6.4, 0, 0.0, 28)
	for i in range(36):
		var a: float = TAU * float(i) / 36.0
		big.box(Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(cos(a), sin(a), 0) * (47.5 if i % 3 != 0 else 49.5)), Vector3(4.0 if i % 3 != 0 else 8.0, 3.4, 7.4))
	yard.define("ring", big, small, "big", plate)
	var c := Vector3(0, 38.0, DARK["ring"])
	yard.put("ring", Transform3D(Basis.IDENTITY, c))
	for s: float in [-1.0, 1.0]:
		for k in range(3):
			var at := Vector3(s * (52.0 + 13.0 * float(k)), -1.0, float(DARK["ring"]) - 3.0)
			put("cube", at, Vector3(12.0, 58.0 - 17.0 * float(k), 14.0))
			box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 20.0), Vector3(12.0, 40.0, 14.0))
	world._gates()
