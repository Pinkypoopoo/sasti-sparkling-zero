extends Node3D

# Two things of the open water. White herons stand in the shallows and go up in one long wave when somebody comes near; they settle again somewhere ahead.
# And far out, where nobody can go, something very large rolls through the surface now and then, slowly, without a sound: one never sees all of it.
const Ink := preload("res://world_lab/ink_mesh.gd")
const Map := preload("res://world_lab/map.gd")
const MANY: int = 17
var world: Node3D = null
var birds: Array[Dictionary] = []
var spot := Vector3.INF
var up: bool = false
var _t: float = 0.0
var climb: float = 1.0            # how steeply they go up
var turn: float = 0.5             # rad, which way they go, seen from the walker
var _parts: Array[MultiMesh] = []
var _nodes: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var beast: MeshInstance3D = null
var beast_mat: ShaderMaterial = null
var beast_t: float = -18.0       # s; below 0 = it is still down
const BEAST_S: float = 26.0
var _way := Vector3.ZERO

func _ready() -> void:
	_rng.seed = 71
	var life: Node3D = world.life
	var white: ShaderMaterial = life._fur(5.0, 3.1, 0.03, 0.5)
	var body := Ink.new()
	body.smooth_deg = 60.0
	life._skin(body, [[0.74, -0.40, 0.012, 0.010], [0.76, -0.30, 0.045, 0.035], [0.80, -0.10, 0.088, 0.105], [0.84, 0.08, 0.080, 0.105], [0.90, 0.17, 0.042, 0.060], [1.00, 0.205, 0.026, 0.030], [1.12, 0.17, 0.022, 0.024], [1.24, 0.175, 0.021, 0.023], [1.31, 0.225, 0.028, 0.030], [1.315, 0.29, 0.016, 0.017], [1.30, 0.46, 0.003, 0.003]], 8)
	var flying := Ink.new() # neck drawn in, legs behind
	flying.smooth_deg = 60.0
	life._skin(flying, [[0.0, -0.95, 0.010, 0.008], [0.0, -0.45, 0.014, 0.012], [0.01, -0.34, 0.05, 0.035], [0.03, -0.10, 0.09, 0.10], [0.04, 0.10, 0.075, 0.09], [0.06, 0.24, 0.040, 0.05], [0.10, 0.34, 0.026, 0.028], [0.10, 0.42, 0.015, 0.016], [0.09, 0.58, 0.003, 0.003]], 8)
	var legs := Ink.new()
	for s in [-1.0, 1.0]:
		life._tube(legs, [Vector3(s * 0.035, 0.74, -0.02), Vector3(s * 0.04, 0.38, 0.03), Vector3(s * 0.04, -0.02, 0.0)], [0.012, 0.010, 0.008], 4)
	var meshes: Array = [body.commit()["faces"], flying.commit()["faces"], legs.commit()["faces"]]
	for s in [-1.0, 1.0]:
		var w := Ink.new()
		var line := PackedVector2Array([Vector2(0, 0.12), Vector2(0.30, 0.20), Vector2(0.62, 0.15), Vector2(1.02, -0.03), Vector2(0.92, -0.07), Vector2(0.96, -0.15), Vector2(0.80, -0.13), Vector2(0.82, -0.23), Vector2(0.62, -0.18), Vector2(0.58, -0.28), Vector2(0.38, -0.20), Vector2(0.0, -0.16)])
		for i in range(line.size()):
			line[i].x *= s
		w.slab(Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3.UP), Vector3.ZERO), line, 0.012)
		meshes.append(w.commit()["faces"])
	for k in range(5):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = MANY
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = world.void_mat if k == 2 else white
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-600, -5, -600), Vector3(1200, 160, 1200))
		add_child(mi)
		_parts.append(mm)
		_nodes.append(mi)
	for i in range(MANY):
		birds.append({"at": Vector3(0, -40, 0), "vel": Vector3.ZERO, "yaw": 0.0, "wait": 0.0, "seed": _rng.randf(), "beat": 0.0, "up": false, "bow": 0.0, "size": _rng.randf_range(0.95, 1.25)})
	_make_beast()

func _shallow(p: Vector3) -> bool:
	var h: float = world.field.at(p.x, p.z)
	return h < -0.06 and h > -0.42

func settle(at: Vector3 = Vector3.INF) -> bool: # find them water to stand in
	var lens: Vector3 = world.life.lens
	for i in range(20):
		var a: float = _rng.randf() * TAU
		var p: Vector3 = at if at != Vector3.INF else lens + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(45.0, 95.0)
		p.y = 0.0
		if Vector2(p.x, p.z).length() > Map.RADIUS - 25.0 or not _shallow(p):
			if at != Vector3.INF:
				break
			continue
		spot = p
		up = false
		for b in birds:
			for tries in range(12):
				var q: Vector3 = p + Vector3(_rng.randfn() * 9.0, 0, _rng.randfn() * 6.0)
				if _shallow(q) and not world.built_on(q, 1.0):
					b["at"] = Vector3(q.x, world.field.at(q.x, q.z), q.z)
					break
			b["up"] = false
			b["yaw"] = _rng.randf() * TAU
			b["bow"] = 0.0
			b["wait"] = 0.0
		return true
	return false

func scare(at: Vector3, strength: float) -> void:
	if not up and spot != Vector3.INF and strength > 0.3 and at.distance_to(spot) < 26.0 + 40.0 * strength:
		_rise(at)

func _rise(from: Vector3) -> void:
	up = true
	_t = 0.0
	for b in birds:
		b["wait"] = clampf((b["at"] as Vector3).distance_to(from) * 0.045 - 0.5, 0.0, 2.5) + _rng.randf() * 0.35 # it runs through the flock
	world.sound.one("wings", spot + Vector3.UP * 2.0, -4.0, 14.0, 0.7)

func step(dt: float) -> void:
	_t += dt
	var shown: bool = float(world.look["animals"]) > 0.02
	for n in _nodes:
		n.visible = shown and spot != Vector3.INF
	var lens: Vector3 = world.life.lens
	if spot == Vector3.INF or (Vector2(spot.x - lens.x, spot.z - lens.z).length() > 170.0 and (not up or _t > 14.0)) or (up and _t > 26.0):
		if Engine.get_process_frames() % 20 == 0:
			settle()
	elif not up and Vector2(spot.x - lens.x, spot.z - lens.z).length() < 17.0:
		_rise(lens)
	if shown and spot != Vector3.INF:
		for i in range(MANY):
			_bird(birds[i], i, dt)
	_step_beast(dt)

func _bird(b: Dictionary, i: int, dt: float) -> void:
	var none := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0))
	var size := Vector3.ONE * float(b["size"])
	if up and not b["up"]:
		b["wait"] -= dt
		if b["wait"] <= 0.0:
			b["up"] = true
			b["vel"] = ((spot - world.life.lens) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, turn) * 2.0 + Vector3.UP * 2.2 * climb
			b["at"] = (b["at"] as Vector3) + Vector3.UP * 0.8 * size.x
	if not b["up"]: # it stands, looks, seldom dips its beak; one step now and then
		var slow: float = world.clock * 0.35 + float(b["seed"]) * 40.0
		var dip: float = smoothstep(0.86, 0.97, sin(slow * 1.7)) * 0.75
		var st := Transform3D(Basis(Vector3.UP, float(b["yaw"]) + 0.5 * sin(slow)).scaled_local(size), b["at"])
		_parts[2].set_instance_transform(i, st)
		_parts[0].set_instance_transform(i, st * Transform3D(Basis(Vector3(1, 0, 0), dip), Vector3(0, 0.78, 0) - Basis(Vector3(1, 0, 0), dip) * Vector3(0, 0.78, 0)))
		_parts[1].set_instance_transform(i, none)
		for k in range(2): # the wing lies along the back
			var side: float = -1.0 if k == 0 else 1.0
			var shut := Basis(Vector3.UP, side * 1.42) * Basis(Vector3(0, 0, 1), side * -1.30)
			_parts[3 + k].set_instance_transform(i, st * Transform3D(shut.scaled_local(Vector3(0.52, 0.8, 0.8)), Vector3(side * 0.075, 0.86, 0.10)))
		return
	var v: Vector3 = b["vel"]
	var away: Vector3 = ((spot - world.life.lens) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, turn + 0.25 * sin(_t * 0.2))
	var high: float = 9.0 + 9.0 * float(b["seed"])
	var want: Vector3 = away * (6.5 + 2.0 * float(b["seed"])) + Vector3.UP * clampf((high - (b["at"] as Vector3).y) * 0.5, -1.0, 2.4) * climb
	v = v.lerp(want, clampf(dt * 0.9, 0.0, 1.0))
	b["vel"] = v
	b["at"] = (b["at"] as Vector3) + v * dt
	b["beat"] = float(b["beat"]) + dt * lerpf(9.5, 5.4, smoothstep(0.0, 3.5, _t))
	var flap: float = sin(float(b["beat"]) + float(b["seed"]) * 6.0)
	var t := Transform3D(Basis(Vector3.UP, atan2(v.x, v.z)).scaled_local(size), (b["at"] as Vector3) + Vector3.UP * flap * -0.10)
	_parts[0].set_instance_transform(i, none)
	_parts[2].set_instance_transform(i, none)
	_parts[1].set_instance_transform(i, t)
	for k in range(2):
		var side: float = -1.0 if k == 0 else 1.0
		_parts[3 + k].set_instance_transform(i, t * Transform3D(Basis(Vector3(0, 0, 1), side * (flap * 0.72 + 0.12)), Vector3(side * 0.05, 0.05, 0.08)))

func _make_beast() -> void: # a back with a comb of fins, 170 m from head to tail
	var m := Ink.new()
	m.smooth_deg = 50.0
	m.crease_deg = 40.0
	var rings: Array = []
	var n: int = 46
	for i in range(n + 1):
		var t: float = float(i) / float(n)
		var r: float = 9.0 * pow(sin(PI * pow(t, 0.62)), 0.55) + 0.2
		var ring: Array[Vector3] = []
		for k in range(14):
			var a: float = -TAU * float(k) / 14.0
			ring.append(Vector3(cos(a) * r * 0.82, sin(a) * r * (1.0 if sin(a) < 0.0 else 1.08), 85.0 - 170.0 * t))
		rings.append(ring)
	m.loft(rings, true, true)
	for i in range(25): # the comb
		var t: float = 0.13 + 0.032 * float(i)
		var r: float = 9.0 * pow(sin(PI * pow(t, 0.62)), 0.55)
		var h: float = (3.0 + 6.5 * sin(PI * (t - 0.08))) * (0.75 + 0.35 * float(i % 3) * 0.5)
		m.slab(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, r * 0.95, 85.0 - 170.0 * t)), PackedVector2Array([Vector2(-2.3, 0), Vector2(2.3, 0), Vector2(3.6, h), Vector2(0.4, h * 0.55)]), 0.5)
	for s in [-1.0, 1.0]: # one pair of long side fins
		m.slab(Transform3D(Basis(Vector3(0, 0, 1), s * 0.35), Vector3(s * 6.0, 0.0, 38.0)) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), PackedVector2Array([Vector2(0, -6), Vector2(s * 16, 4), Vector2(s * 30, 22), Vector2(s * 12, 14), Vector2(0, 6)]) if s > 0.0 else PackedVector2Array([Vector2(0, 6), Vector2(s * 12, 14), Vector2(s * 30, 22), Vector2(s * 16, 4), Vector2(0, -6)]), 0.7)
	beast = MeshInstance3D.new()
	beast.mesh = m.commit()["faces"]
	beast_mat = world.mat("beast")
	beast.material_override = beast_mat
	beast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beast.custom_aabb = AABB(Vector3(-200, -40, -400), Vector3(400, 160, 800))
	beast.visible = false
	add_child(beast)

func call_beast(from_deg: float = 1.0e9) -> void: # it comes up now
	var a: float = deg_to_rad(from_deg) if from_deg < 1.0e8 else deg_to_rad(_rng.randf_range(-60.0, 45.0)) # over the lake, in the north
	var p := Vector3(sin(a), 0, -cos(a)) * 520.0
	var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
	_way = Vector3(cos(a), 0, sin(a)) * side
	beast.transform = Transform3D(Basis(Vector3.UP, atan2(_way.x, _way.z)), Vector3(p.x, 0, p.z))
	beast_t = 0.0

func _step_beast(dt: float) -> void:
	beast_t += dt
	if beast_t >= BEAST_S:
		beast_t = -_rng.randf_range(55.0, 120.0)
	if beast_t >= 0.0 and beast_t - dt < 0.0:
		call_beast()
	beast.visible = beast_t >= 0.0 and float(world.look["animals"]) > 0.02 and not world.drawn_over
	if beast.visible:
		beast_mat.set_shader_parameter("gone_by", beast_t / BEAST_S)
