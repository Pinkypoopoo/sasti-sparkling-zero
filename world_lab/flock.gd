extends Node3D

# Two things of the open water. White herons stand in the shallows and go up in one long wave when somebody comes near; they settle again somewhere ahead.
# And far out, where nobody can go, something very large rolls through the surface now and then, slowly, without a sound: one never sees all of it.
const Ink := preload("res://world_lab/ink_mesh.gd")
const Birds := preload("res://world_lab/bird_mesh.gd")
const Dragon := preload("res://world_lab/beast.gd")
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
var _now: Array[int] = [0, 0]      # how many of them stand, how many fly
var _nodes: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var dragon: Node3D = null
var beast_t: float:                # s since it came up; below 0 = it is still down
	get:
		return dragon.t
	set(v):
		dragon.t = v

func _ready() -> void:
	_rng.seed = 71
	Birds.plain = world.phone
	for flying in [false, true]:
		_parts.append(world.life.birds_of(Birds.heron(flying), MANY, Vector3(0.055, 0.060, 0.120), self, _nodes))
	for i in range(MANY):
		birds.append({"at": Vector3(0, -40, 0), "vel": Vector3.ZERO, "yaw": 0.0, "wait": 0.0, "seed": _rng.randf(), "beat": 0.0, "up": false, "bow": 0.0, "open": 0.0, "hard": 1.0, "size": _rng.randf_range(0.95, 1.25)})
	if world.plan == "middle":
		dragon = Dragon.new()
		dragon.world = world
		add_child(dragon)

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
	if dragon != null and strength >= 1.4 and Vector2(at.x, at.z).distance_to(Map.DEEP) < 430.0: # a giant spell is heard down there
		dragon.call_out()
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
		_now = [0, 0]
		for b in birds:
			_bird(b, dt)
		for k in range(2): # only as many as there are
			_parts[k].visible_instance_count = _now[k]
	if dragon != null:
		dragon.step(dt)

func _bird(b: Dictionary, dt: float) -> void:
	var size := Vector3.ONE * float(b["size"])
	if up and not b["up"]:
		b["wait"] -= dt
		if b["wait"] <= 0.0:
			b["up"] = true
			b["vel"] = ((spot - world.life.lens) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, turn) * 2.0 + Vector3.UP * 2.2 * climb
			b["at"] = (b["at"] as Vector3) + Vector3.UP * 0.8 * size.x
			b["yaw"] = atan2((b["vel"] as Vector3).x, (b["vel"] as Vector3).z)
			b["open"] = 0.0
	if not b["up"]: # it stands, looks, seldom dips its beak; one step now and then
		var slow: float = world.clock * 0.35 + float(b["seed"]) * 40.0
		var dip: float = smoothstep(0.86, 0.97, sin(slow * 1.7)) * 0.20
		_parts[0].set_instance_transform(_now[0], Transform3D(Basis(Vector3.UP, float(b["yaw"]) + 0.5 * sin(slow)) * Basis(Vector3(1, 0, 0), dip) * Basis.from_scale(size), b["at"]))
		_now[0] += 1
		return
	var v: Vector3 = b["vel"]
	var away: Vector3 = ((spot - world.life.lens) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, turn + 0.25 * sin(_t * 0.2))
	var high: float = 9.0 + 9.0 * float(b["seed"])
	var want: Vector3 = away * (6.5 + 2.0 * float(b["seed"])) + Vector3.UP * clampf((high - (b["at"] as Vector3).y) * 0.5, -1.0, 2.4) * climb
	v = v.lerp(want, clampf(dt * 0.9, 0.0, 1.0))
	b["vel"] = v
	b["at"] = (b["at"] as Vector3) + v * dt
	b["open"] = move_toward(float(b["open"]), 1.0, dt * 3.5)
	var early: float = 1.0 - smoothstep(0.0, 3.5, _t - 0.5)
	# slow, deep beats; up in the air now and then a few metres on still wings
	var works: float = 1.0 if early > 0.02 or v.y > 0.7 or sin(world.clock * 0.55 + float(b["seed"]) * 30.0) > -0.45 else 0.0
	b["hard"] = lerpf(float(b["hard"]), works * lerpf(0.72, 1.1, early), clampf(dt * 2.5, 0.0, 1.0))
	b["beat"] = fposmod(float(b["beat"]) + dt * lerpf(5.2, 9.0, early) * maxf(works, 0.4), TAU)
	var yaw: float = atan2(v.x, v.z)
	var lean: float = clampf(wrapf(yaw - float(b["yaw"]), -PI, PI) / maxf(dt, 0.001) * 0.5, -0.5, 0.5)
	b["yaw"] = yaw
	b["bow"] = lerpf(float(b["bow"]), lean, clampf(dt * 3.0, 0.0, 1.0))
	var pitch: float = clampf(-v.y * 0.11, -0.55, 0.3)
	_parts[1].set_instance_transform(_now[1], Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), -float(b["bow"])) * Basis(Vector3(1, 0, 0), pitch) * Basis.from_scale(size), (b["at"] as Vector3)))
	_parts[1].set_instance_custom_data(_now[1], Color(float(b["beat"]), b["hard"], b["open"], 0.0))
	_now[1] += 1

func call_beast(from_deg: float = 1.0e9) -> void: # it goes by far out, now
	dragon.pass_by(from_deg if from_deg < 1.0e8 else _rng.randf_range(-60.0, 45.0))

