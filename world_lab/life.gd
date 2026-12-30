extends Node3D

# What lives in the ruin. Crows sit on the stones and go up in a wave when something breaks; hares listen, bolt through the grass and part it as they run;
# a white stag with a broken ring between its antlers watches from the far aisle and leaves when it gets loud; moths rise from the grass; pale fish turn away in
# the water. Pictures only: each device plays its own.
const Ink := preload("res://world_lab/ink_mesh.gd")
const Map := preload("res://world_lab/map.gd")
const Birds := preload("res://world_lab/bird_mesh.gd")
const NOWHERE := Transform3D(Basis(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001)), Vector3(0, -50, 0))
const CROWS: int = 26
const HARES: int = 5
const SIT: int = 0
const RISE: int = 1
const ROUND: int = 2
const LAND: int = 3

class Crow extends RefCounted:
	var state: int = 0
	var at: Vector3
	var vel: Vector3
	var yaw: float
	var bank: float = 0.0
	var wait: float = 0.0     # until it takes off, or until it wants to come back
	var perch: int = -1
	var beat: float = 0.0     # phase of the wings
	var open: float = 0.0     # 0 folded, 1 spread
	var seed_n: float
	var hop: float = 0.0
	var hard: float = 0.0     # how hard it beats; 0 = it glides
	var turned: float = 0.0
	var home := Vector3.ZERO  # over which place it draws its rounds

class Hare extends RefCounted:
	var body: Node3D
	var ears: Node3D
	var fore: Node3D
	var hind: Node3D
	var at: Vector3
	var yaw: float
	var state: int = 0        # 0 sits, 1 listens, 2 runs
	var goal: Vector3
	var phase: float = 0.0
	var wait: float = 0.0
	var up: float = 0.0

var world: Node3D = null
var perches: Array[Dictionary] = []  # {"at", "taken"}
var crows: Array[Crow] = []
var hares: Array[Hare] = []
var stag: Dictionary = {}
var lens := Vector3.ZERO              # who looks: life goes on round him, wherever he walks
var calm: float = 60.0               # seconds since the last loud thing
var _rng := RandomNumberGenerator.new()
var _parts: Array[MultiMesh] = []    # sitting, flying
var small: Dictionary = {} # moth, fish -> their node
var _nodes: Array[Node3D] = []

func _ready() -> void:
	_rng.seed = 31
	if world.plan == "middle": # the other worlds are empty
		_find_perches()
		_make_crows()
		_make_hares()
		_make_stag()
	_make_small()

func _find_perches() -> void:
	for s in world.solids:
		if s["kind"] == "grave":
			perches.append({"at": s["at"] + Vector3.UP * 1.62, "taken": false, "low": true})
		else:
			perches.append({"at": s["at"] + Vector3.UP * (float(s["high"]) + 0.15), "taken": false, "low": false})
	for h in world.hangs:
		var way: Array = h["way"]
		perches.append({"at": way[-1] + Vector3.UP * 0.1, "taken": false, "low": false})
		perches.append({"at": way[int(way.size() * 0.5)] + Vector3.UP * 0.25, "taken": false, "low": false})
	for p in world.bell_top + world.perch:
		perches.append({"at": p, "taken": false, "low": false})

func _make_crows() -> void:
	for flying in [false, true]:
		Birds.plain = world.phone
		_parts.append(birds_of(Birds.crow(flying), CROWS, Vector3(0.045, 0.055, 0.075), self, _nodes))
	for i in range(CROWS):
		var c := Crow.new()
		c.seed_n = _rng.randf()
		c.perch = _free_perch(Vector3(_rng.randf_range(-20, 20), 0, _rng.randf_range(-30, 25)), 0.0)
		c.at = perches[c.perch]["at"] if c.perch >= 0 else Vector3(0, 20, 0)
		c.yaw = _rng.randf() * TAU
		c.wait = _rng.randf_range(1.0, 9.0)
		crows.append(c)
		if i >= 21: # a few are always on the wing
			c.state = ROUND
			c.wait = 1.0e9
			c.at = Vector3(_rng.randf_range(-30, 30), _rng.randf_range(16, 30), _rng.randf_range(-40, 0))
			if c.perch >= 0:
				perches[c.perch]["taken"] = false
				c.perch = -1

func _free_perch(from: Vector3, safe: float) -> int:
	var best: int = -1
	var least: float = 1.0e9
	for i in range(perches.size()):
		if perches[i]["taken"] or perches[i].get("gone", false):
			continue
		var p: Vector3 = perches[i]["at"]
		if perches[i]["low"] and Vector2(p.x - lens.x, p.z - lens.z).length() < safe:
			continue
		var d: float = p.distance_to(from) + _rng.randf() * 26.0
		if d < least:
			least = d
			best = i
	if best >= 0:
		perches[best]["taken"] = true
	return best

func lost(p: Vector3, r: float) -> void: # that stone does not stand any more
	for i in range(perches.size()):
		if Vector2(perches[i]["at"].x - p.x, perches[i]["at"].z - p.z).length() < r:
			perches[i]["gone"] = true
			for c in crows:
				if c.perch == i and c.state != ROUND:
					c.wait = 0.0
					if c.state == SIT:
						_leave(c, p)

func scare(at: Vector3, strength: float, r: float) -> void:
	if strength > 0.55:
		calm = 0.0
	var up: int = 0
	var mid := Vector3.ZERO
	for c in crows:
		var d: float = c.at.distance_to(at)
		if c.state == SIT and d < 6.0 + 34.0 * strength * strength:
			c.wait = minf(c.wait, d * 0.018 + _rng.randf() * 0.35) # the alarm runs outward
			c.hop = 1.0
			up += 1
			mid += c.at
	world.flock.scare(at, strength)
	if up > 1 and calm < 1.2:
		world.sound.crows_up(mid / float(up), up)
	for h in hares:
		var d: float = h.at.distance_to(at)
		if d < r * 1.6 + 5.0 and strength > 0.2:
			_bolt(h, at)
		elif h.state == 0:
			h.state = 1
			h.wait = 2.5
	if not stag.is_empty() and strength > 0.9 and stag["state"] == 0:
		stag["state"] = 1
		stag["t"] = 0.0
		world.sound.stag_leaves(stag["home"] + Vector3.UP * 2.0)

func _leave(c: Crow, from: Vector3) -> void:
	c.state = RISE
	c.beat = 0.0
	var away: Vector3 = (c.at - from) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.5 else Vector3(cos(c.seed_n * TAU), 0, sin(c.seed_n * TAU))
	c.vel = (away.rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7)) * 5.0 + Vector3.UP * _rng.randf_range(3.5, 6.0))
	c.wait = _rng.randf_range(7.0, 15.0)
	if c.perch >= 0:
		perches[c.perch]["taken"] = false
		c.perch = -1

func _fly(c: Crow, dt: float) -> void:
	c.open = move_toward(c.open, 1.0, dt * 7.0)
	var want: Vector3
	if c.state == LAND:
		var goal: Vector3 = perches[c.perch]["at"]
		if perches[c.perch].get("gone", false):
			perches[c.perch]["taken"] = false
			c.perch = -1
			c.state = ROUND
			c.wait = 2.0
			return
		var left: Vector3 = goal - c.at
		var d: float = left.length()
		want = left.normalized() * minf(9.0, 1.2 + d * 1.6) + Vector3.UP * clampf(d * 0.12, 0.0, 1.5)
		if d < 0.35:
			c.at = goal
			c.state = SIT
			c.vel = Vector3.ZERO
			c.wait = _rng.randf_range(4.0, 20.0)
			return
	else: # a wide, uneven round above the nave
		var mid := c.home + Vector3(sin(c.seed_n * 40.0) * 9.0, 15.0 + 13.0 * c.seed_n, -10.0 + 8.0 * cos(c.seed_n * 23.0))
		var r: float = 15.0 + 14.0 * fposmod(c.seed_n * 7.0, 1.0)
		var off: Vector3 = (c.at - mid) * Vector3(1, 0, 1)
		var turn: float = 1.0 if c.seed_n > 0.3 else -1.0
		var tang: Vector3 = Vector3(-off.z, 0, off.x).normalized() * turn
		want = tang * 9.5 + off.normalized() * (r - off.length()) * 0.7 + Vector3.UP * (mid.y - c.at.y) * 0.7
		c.wait -= dt
		if c.state == RISE and c.at.y > 9.0:
			c.state = ROUND
		if c.state == ROUND and c.wait < 0.0 and calm > 4.0:
			c.perch = _free_perch(c.at, 11.0)
			c.wait = 3.0
			if c.perch >= 0:
				c.state = LAND
	var before: float = atan2(c.vel.x, c.vel.z)
	c.vel = c.vel.lerp(want, clampf(dt * (2.0 if c.state != LAND else 3.4), 0.0, 1.0))
	c.at += c.vel * dt
	var now: float = atan2(c.vel.x, c.vel.z)
	c.bank = lerpf(c.bank, clampf(wrapf(now - before, -PI, PI) / maxf(dt, 0.001) * 0.45, -0.9, 0.9), dt * 5.0)
	c.yaw = now
	var works: float = 1.0 if c.state != ROUND or sin(world.clock * 0.7 + c.seed_n * 30.0) > 0.1 else 0.0 # beats, then glides
	c.hard = lerpf(c.hard, works * (1.15 if c.state == RISE else (1.0 if c.state == LAND else 0.75)), clampf(dt * 4.0, 0.0, 1.0))
	c.beat += dt * (17.0 if c.state == RISE else 11.0) * maxf(works, (1.0 if c.hard > 0.05 else 0.0) * 0.5)

# One kind of bird in one posture, all of them in one go (bird_mesh.gd, bird.gdshader).
func birds_of(mesh: ArrayMesh, many: int, shoulder: Vector3, on: Node3D, nodes: Array[Node3D]) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = many
	for i in range(many):
		mm.set_instance_transform(i, NOWHERE)
	var m: ShaderMaterial = world.mat("bird")
	m.set_shader_parameter("shoulder", shoulder)
	m.set_shader_parameter("moon_way", world.light_way)
	m.set_shader_parameter("disc_way", world.moon_way)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-600, -5, -600), Vector3(1200, 160, 1200))
	on.add_child(mi)
	nodes.append(mi)
	return mm

func _draw_crows() -> void:
	const S: float = 1.7
	var many: Array[int] = [0, 0]
	for c: Crow in crows:
		var sits: bool = c.state == SIT
		var i: int = many[0 if sits else 1]
		many[0 if sits else 1] += 1
		if sits: # it looks about in small jerks and hops when it is startled
			var look: float = c.yaw + 0.35 * roundf(sin(world.clock * 0.9 + c.seed_n * 50.0) * 1.6)
			c.turned = lerp_angle(c.turned, look, 0.25)
			_parts[0].set_instance_transform(i, Transform3D(Basis(Vector3.UP, c.turned).scaled_local(Vector3.ONE * S), c.at + Vector3.UP * maxf(0.0, sin(c.hop * PI)) * 0.12))
			continue
		c.turned = c.yaw
		var pitch: float = clampf(-c.vel.y * 0.07, -0.8, 0.5)
		var b := Basis(Vector3.UP, c.yaw) * Basis(Vector3(0, 0, 1), -c.bank) * Basis(Vector3(1, 0, 0), pitch)
		_parts[1].set_instance_transform(i, Transform3D(b.scaled_local(Vector3.ONE * S), c.at + Vector3.UP * 0.2))
		_parts[1].set_instance_custom_data(i, Color(fposmod(c.beat, TAU), c.hard, c.open, 0.0))
	for k in range(2): # only as many as there are
		_parts[k].visible_instance_count = many[k]

# --- hares ------------------------------------------------------------------------------------------------------------------------------------------

func _egg(m: Ink, at: Transform3D, r: Vector3, n: int = 10, rows: int = 7) -> void:
	var rings: Array = []
	for k in range(rows + 1):
		var a: float = -PI * 0.5 + PI * (0.04 + 0.92 * float(k) / float(rows))
		var ring: Array[Vector3] = []
		for i in range(n):
			var q: float = -TAU * float(i) / float(n)
			ring.append(at * (Vector3(cos(q) * cos(a), sin(q) * cos(a), sin(a)) * r))
		rings.append(ring)
	m.loft(rings, true, true)

# One skin from tail to nose: points of the back line [y, z, half as wide, half as high], rounded out between them.
func _skin(m: Ink, spine: Array, n: int = 12) -> void:
	var pts: Array[Vector4] = []
	for p in spine:
		pts.append(Vector4(p[0], p[1], p[2], p[3]))
	var fine: Array[Vector4] = []
	for i in range(pts.size() - 1):
		for k in range(3):
			var q: Vector4 = pts[i].cubic_interpolate(pts[i + 1], pts[maxi(i - 1, 0)], pts[mini(i + 2, pts.size() - 1)], float(k) / 3.0)
			fine.append(Vector4(q.x, q.y, maxf(q.z, 0.002), maxf(q.w, 0.002)))
	fine.append(pts[-1])
	var rings: Array = []
	for i in range(fine.size()):
		var c: Vector4 = fine[i]
		var go: Vector4 = fine[mini(i + 1, fine.size() - 1)] - fine[maxi(i - 1, 0)]
		var up := Vector3(0.0, go.y, -go.x).normalized()
		var ring: Array[Vector3] = []
		for k in range(n):
			var a: float = -TAU * float(k) / float(n)
			ring.append(Vector3(cos(a) * c.z, c.x, c.y) + up * sin(a) * c.w)
		rings.append(ring)
	m.loft(rings, true, true)

# Eyes: ink, with one spark of paper in them. That spark is what makes a drawing look back.
func _eyes(at: Vector3, r: float, on: Node3D, pale: ShaderMaterial) -> void:
	var dark := Ink.new()
	var spark := Ink.new()
	for s in [-1.0, 1.0]:
		var p := Vector3(at.x * s, at.y, at.z)
		_egg(dark, Transform3D(Basis.IDENTITY, p), Vector3(r * 0.7, r, r * 1.25), 8, 5)
		_egg(spark, Transform3D(Basis.IDENTITY, p + Vector3(s * r * 0.55, r * 0.42, r * 0.40)), Vector3.ONE * r * 0.34, 5, 3)
	world._plain(dark.commit()["faces"], world.void_mat).reparent(on, false)
	world._plain(spark.commit()["faces"], pale).reparent(on, false)

func _fur(lit: float, dark: float, hatch: float, grain: float) -> ShaderMaterial:
	var fur: ShaderMaterial = world.mat("stone")
	for kv in [["lit_tone", lit], ["dark_tone", dark], ["moss", 0.0], ["hatch_m", hatch], ["grain", grain], ["back_light", 0.0]]:
		fur.set_shader_parameter(kv[0], kv[1])
	return fur

func _make_hares() -> void:
	var body := Ink.new()
	body.smooth_deg = 70.0
	body.crease_deg = 50.0
	_skin(body, [[0.13, -0.275, 0.030, 0.035], [0.165, -0.245, 0.092, 0.092], [0.205, -0.13, 0.122, 0.150], [0.232, 0.0, 0.108, 0.135], [0.262, 0.10, 0.082, 0.098], [0.320, 0.165, 0.058, 0.066], [0.378, 0.205, 0.054, 0.058], [0.400, 0.262, 0.053, 0.055], [0.380, 0.318, 0.036, 0.038], [0.366, 0.345, 0.016, 0.018]])
	var tail := Ink.new()
	_egg(tail, Transform3D(Basis.IDENTITY, Vector3(0, 0.185, -0.285)), Vector3(0.036, 0.048, 0.034), 7, 4)
	var ears := Ink.new()
	var inside := Ink.new()
	for s in [-1.0, 1.0]:
		var stands := Transform3D(Basis(Vector3(0, 0, 1), -s * 0.15) * Basis(Vector3.UP, s * 0.35), Vector3(s * 0.027, -0.012, 0))
		ears.slab(stands, PackedVector2Array([Vector2(0.013, 0), Vector2(0.027, 0.06), Vector2(0.032, 0.12), Vector2(0.024, 0.20), Vector2(0.004, 0.275), Vector2(-0.018, 0.20), Vector2(-0.027, 0.12), Vector2(-0.023, 0.06), Vector2(-0.013, 0)]), 0.012)
		inside.slab(stands.translated_local(Vector3(0, 0, 0.0055)), PackedVector2Array([Vector2(0.004, 0.035), Vector2(0.015, 0.075), Vector2(0.019, 0.13), Vector2(0.012, 0.19), Vector2(0.002, 0.235), Vector2(-0.008, 0.19), Vector2(-0.012, 0.13), Vector2(-0.008, 0.075)]), 0.006)
	var fore := Ink.new()
	var hind := Ink.new()
	for m in [fore, hind]:
		m.smooth_deg = 70.0
		m.crease_deg = 50.0
	for s in [-1.0, 1.0]:
		_tube(fore, [Vector3(s * 0.030, 0.075, -0.035), Vector3(s * 0.050, -0.03, -0.010), Vector3(s * 0.044, -0.11, 0.0), Vector3(s * 0.042, -0.155, 0.012), Vector3(s * 0.042, -0.165, 0.05)], [0.030, 0.034, 0.022, 0.018, 0.013], 7)
		_egg(hind, Transform3D(Basis(Vector3(1, 0, 0), 0.45), Vector3(s * 0.082, 0.0, 0.01)), Vector3(0.052, 0.098, 0.108), 10, 6)
		_tube(hind, [Vector3(s * 0.092, -0.07, -0.055), Vector3(s * 0.098, -0.118, -0.03), Vector3(s * 0.098, -0.126, 0.05), Vector3(s * 0.098, -0.128, 0.115)], [0.026, 0.024, 0.019, 0.011], 7)
	var parts: Array = [body.commit(), ears.commit(), fore.commit(), hind.commit(), tail.commit()]
	var dark_ear: Mesh = inside.commit()["faces"]
	var fur: ShaderMaterial = _fur(4.6, 2.1, 0.012, 0.22)
	var pale: ShaderMaterial = _fur(5.0, 4.2, 0.02, 0.3)
	for i in range(HARES):
		var h := Hare.new()
		h.body = Node3D.new()
		add_child(h.body)
		_nodes.append(h.body)
		world.dressed(parts[0], Transform3D.IDENTITY, fur, h.body)
		world.dressed(parts[4], Transform3D.IDENTITY, pale, h.body)
		_eyes(Vector3(0.047, 0.408, 0.268), 0.0145, h.body, pale)
		h.ears = world.dressed(parts[1], Transform3D(Basis.IDENTITY, Vector3(0, 0.448, 0.215)), fur, h.body)
		world._plain(dark_ear, world.void_mat).reparent(h.ears, false)
		h.fore = world.dressed(parts[2], Transform3D(Basis.IDENTITY, Vector3(0, 0.17, 0.15)), fur, h.body)
		h.hind = world.dressed(parts[3], Transform3D(Basis.IDENTITY, Vector3(0, 0.14, -0.14)), fur, h.body)
		var a: float = [0.5, 2.4, 3.6, 5.4, 1.4][i]
		h.at = _ground(Vector3(cos(a), 0, sin(a)) * [8.5, 10.0, 15.0, 11.0, 24.0][i])
		h.yaw = _rng.randf() * TAU
		h.wait = _rng.randf_range(1.0, 5.0)
		h.body.scale = Vector3.ONE * _rng.randf_range(1.15, 1.45)
		hares.append(h)

func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world.field.at(p.x, p.z), p.z)

func _bolt(h: Hare, from: Vector3) -> void:
	var away: Vector3 = ((h.at - from) * Vector3(1, 0, 1)).normalized()
	var best := h.at
	var most: float = -1.0e9
	for i in range(8): # away from the noise, onto land, not into a wall of water
		var way: Vector3 = away.rotated(Vector3.UP, _rng.randf_range(-1.3, 1.3))
		var p: Vector3 = h.at + way * _rng.randf_range(12.0, 20.0)
		var good: float = way.dot(away) * 6.0 - maxf(0.0, Vector2(p.x - lens.x, p.z - lens.z).length() - 45.0) * 2.0 + minf(p.distance_to(from), 22.0) * 0.4
		if world.field.at(p.x, p.z) < -0.05:
			good -= 100.0
		if good > most:
			most = good
			best = p
	h.goal = best
	h.state = 2
	h.phase = 0.0

func _step_hare(h: Hare, i: int, dt: float) -> void:
	h.wait -= dt
	var leap: float = 0.0
	var stretch: float = 0.0
	if h.state == 2:
		var to: Vector3 = (h.goal - h.at) * Vector3(1, 0, 1)
		if to.length() < 0.6:
			h.state = 1
			h.wait = 3.0
		else:
			var want: float = atan2(to.x, to.z) + sin(h.phase * 0.9 + float(i)) * 0.5 # it doubles back and forth
			h.yaw = lerp_angle(h.yaw, want, clampf(dt * 8.0, 0.0, 1.0))
			h.at += Vector3(sin(h.yaw), 0, cos(h.yaw)) * 8.8 * dt
			h.phase += dt * 15.0
			leap = maxf(0.0, sin(h.phase)) * 0.30
			stretch = cos(h.phase)
	elif h.wait < 0.0:
		h.state = 0 if h.state == 1 else (1 if _rng.randf() < 0.4 else 0)
		h.wait = _rng.randf_range(1.5, 6.0)
		if h.state == 0 and _rng.randf() < 0.5:
			h.yaw += _rng.randf_range(-0.8, 0.8)
	h.up = move_toward(h.up, 1.0 if h.state == 1 else 0.0, dt * 5.0)
	h.at = _ground(h.at)
	var tilt: float = -0.62 * h.up + 0.35 * stretch * (1.0 if h.state == 2 else 0.0)
	var s: Vector3 = Vector3.ONE * h.body.scale.x
	var long: float = 1.0 + (0.22 * stretch if h.state == 2 else 0.0) # squash and stretch, the way a running animal is drawn
	h.body.transform = Transform3D(Basis(Vector3.UP, h.yaw) * Basis(Vector3(1, 0, 0), tilt), h.at + Vector3.UP * (leap + 0.10 * h.up))
	h.body.basis = h.body.basis.scaled_local(Vector3(s.x, s.x / sqrt(long), s.x))
	h.fore.rotation.x = 0.55 * h.up + (-1.15 * stretch if h.state == 2 else 0.0)
	h.hind.rotation.x = 0.62 * h.up + (1.05 * stretch if h.state == 2 else 0.0)
	h.ears.rotation.x = lerpf(-0.55, 0.45, h.up) + (-0.75 if h.state == 2 else 0.12 * sin(world.clock * 1.3 + float(i) * 2.0))

# --- the stag ---------------------------------------------------------------------------------------------------------------------------------------

func _tube(m: Ink, way: Array, wide: Array, n: int = 8) -> void:
	var sec: Array = []
	for i in range(n):
		sec.append(Vector2.from_angle(-TAU * float(i) / float(n)))
	m.sweep(sec, way, Vector3(1, 0, 0), func(t: float) -> float:
		var u: float = t * float(wide.size() - 1)
		var k: int = mini(int(u), wide.size() - 2)
		return lerpf(wide[k], wide[k + 1], u - float(k)))

func _make_stag() -> void:
	var m := Ink.new()
	m.smooth_deg = 55.0
	m.crease_deg = 50.0
	_skin(m, [[1.20, -0.86, 0.04, 0.05], [1.25, -0.79, 0.150, 0.180], [1.285, -0.56, 0.215, 0.255], [1.25, -0.20, 0.215, 0.245], [1.215, 0.14, 0.225, 0.295], [1.255, 0.42, 0.195, 0.300], [1.42, 0.62, 0.130, 0.215], [1.66, 0.755, 0.100, 0.160], [1.89, 0.85, 0.086, 0.120],
		[2.045, 0.925, 0.082, 0.098], [2.075, 1.04, 0.076, 0.086], [2.01, 1.18, 0.056, 0.064], [1.94, 1.31, 0.040, 0.045], [1.915, 1.37, 0.030, 0.032], [1.905, 1.392, 0.010, 0.012]], 14)
	# a beard of long hair down the throat: tufts that hang from the skin and end in points
	for i in range(9):
		var t: float = float(i) / 8.0
		var root := Vector3(0.035 * sin(float(i) * 2.4), lerpf(1.80, 1.22, t), lerpf(0.90, 0.80, t))
		var long: float = 0.15 + 0.12 * sin(PI * t)
		_tube(m, [root + Vector3(0, 0.07, -0.07), root + Vector3(0, -0.02, 0.0), root + Vector3(root.x * 0.4, -long, 0.035)], [0.030, 0.034, 0.003], 5)
	for s in [-1.0, 1.0]:
		m.slab(Transform3D(Basis(Vector3(0, 0, 1), -s * 1.15) * Basis(Vector3.UP, 0.4), Vector3(s * 0.08, 2.12, 0.93)), PackedVector2Array([Vector2(0.03, 0), Vector2(0.055, 0.10), Vector2(0, 0.22), Vector2(-0.05, 0.10), Vector2(-0.03, 0)]), 0.015)
		# antlers that bend toward each other: between them a ring that does not close
		var beam: Array = []
		for i in range(13):
			var a: float = PI * (0.06 + 0.80 * float(i) / 12.0)
			beam.append(Vector3(s * sin(a) * 0.56, 2.72 - cos(a) * 0.56, 0.86 - 0.10 * sin(a)))
		_tube(m, beam, [0.036, 0.032, 0.026, 0.018, 0.006], 6)
		for q in [2, 4, 6, 8, 10]:
			var p: Vector3 = beam[q]
			var out: Vector3 = (p - Vector3(0, 2.72, 0.86)).normalized()
			_tube(m, [p, p + out * 0.14 + Vector3(0, 0.05, 0.05), p + out * 0.27 + Vector3(0, 0.15, 0.06)], [0.022, 0.015, 0.003], 5)
	var fur: ShaderMaterial = _fur(4.9, 2.7, 0.024, 0.4)
	var top := Node3D.new()
	add_child(top)
	_nodes.append(top)
	world.dressed(m.commit(), Transform3D.IDENTITY, fur, top)
	_eyes(Vector3(0.072, 2.085, 1.07), 0.021, top, _fur(5.0, 5.0, 0.02, 0.3))
	var legs: Array = []
	for l in [[-0.13, 0.42], [0.13, 0.42], [-0.13, -0.60], [0.13, -0.60]]:
		var hip := Node3D.new()
		hip.position = Vector3(l[0], 1.12, l[1])
		top.add_child(hip)
		var u := Ink.new()
		var back: float = 1.0 if float(l[1]) < 0.0 else 0.0
		u.smooth_deg = 60.0
		u.crease_deg = 50.0
		_tube(u, [Vector3(0, 0.26, -0.03 * back), Vector3(0, 0.05, 0.02 * back), Vector3(0, -0.16, 0.03 + 0.01 * back), Vector3(0, -0.34, 0.01 - 0.05 * back), Vector3(0, -0.52, -0.02 - 0.08 * back)], [0.05, 0.105 + 0.045 * back, 0.082 + 0.02 * back, 0.052, 0.040], 9)
		world.dressed(u.commit(), Transform3D.IDENTITY, fur, hip)
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.52, -0.02 - 0.08 * back)
		hip.add_child(knee)
		var d := Ink.new()
		_tube(d, [Vector3.ZERO, Vector3(0, -0.28, 0.02 + 0.03 * back), Vector3(0, -0.52, 0.03 + 0.05 * back), Vector3(0, -0.60, 0.06 + 0.05 * back)], [0.040, 0.026, 0.028, 0.040], 6)
		world.dressed(d.commit(), Transform3D.IDENTITY, fur, knee)
		legs.append([hip, knee, back])
	stag = {"top": top, "legs": legs, "home": _ground(Vector3(-18.6, 0, -16.5)), "state": 0, "t": 0.0, "yaw": 0.75, "away": -2.2}

func _seat_stag(least: float, most: float) -> void:
	var p: Vector3 = _free_land(least, most)
	if p == Vector3.INF:
		return
	stag["home"] = p
	stag["state"] = 0
	stag["t"] = 0.0
	stag["yaw"] = atan2(lens.x - p.x, lens.z - p.z) + _rng.randf_range(-0.9, 0.9)
	stag["away"] = atan2(p.x - lens.x, p.z - lens.z) + _rng.randf_range(-0.5, 0.5)

# A dry spot in the grass some way off, nothing standing on it.
func _free_land(least: float, most: float) -> Vector3:
	for i in range(14):
		var a: float = _rng.randf() * TAU
		var p: Vector3 = lens + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(least, most)
		if Vector2(p.x, p.z).length() < Map.RADIUS - 10.0 and world.field.at(p.x, p.z) > 0.02 and world.field.at(p.x, p.z, 1) > 0.3:
			var clear: bool = true
			for k in world.solids_near(p, 3.0):
				clear = clear and Vector2(world.solids[k]["at"].x - p.x, world.solids[k]["at"].z - p.z).length() > 3.0
			if clear:
				return _ground(p)
	return Vector3.INF

# Who walks a kilometre meets life everywhere: what was left far behind him turns up again out of sight ahead.
func _come_along() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	lens = cam.global_position
	var i: int = Engine.get_process_frames() % 30
	if i < crows.size():
		var c: Crow = crows[i]
		if Vector2(c.at.x - lens.x, c.at.z - lens.z).length() > 170.0:
			if c.perch >= 0:
				perches[c.perch]["taken"] = false
				c.perch = -1
			c.home = Vector3(lens.x, 0, lens.z) + Vector3(_rng.randf_range(-30, 30), 0, _rng.randf_range(-30, 30))
			var a: float = _rng.randf() * TAU
			c.at = Vector3(lens.x, 0, lens.z) + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(90.0, 120.0) + Vector3.UP * _rng.randf_range(22.0, 38.0)
			c.state = ROUND
			c.open = 1.0
			if i < 21:
				c.wait = _rng.randf_range(0.0, 4.0)
	if i < hares.size() and Vector2(hares[i].at.x - lens.x, hares[i].at.z - lens.z).length() > 75.0:
		var p: Vector3 = _free_land(24.0, 58.0)
		if p != Vector3.INF:
			hares[i].at = p
			hares[i].state = 0
	if i == 29 and stag["state"] == 0 and Vector2(stag["home"].x - lens.x, stag["home"].z - lens.z).length() > 130.0:
		_seat_stag(60.0, 100.0)

func _step_stag(dt: float) -> void:
	var s: Dictionary = stag
	s["t"] += dt
	var t: float = s["t"]
	var at: Vector3 = s["home"]
	var yaw: float = s["yaw"]
	var run: float = 0.0
	if s["state"] == 1: # one look, then three great leaps into the mist
		if t < 0.45:
			yaw = lerp_angle(yaw, s["away"] + 0.9, t / 0.45)
		else:
			run = t - 0.45
			yaw = s["away"]
			at += Vector3(sin(yaw), 0, cos(yaw)) * run * 10.5
			if run > 3.6:
				s["state"] = 2
				s["t"] = 0.0
	elif s["state"] == 2:
		(s["top"] as Node3D).visible = false
		if calm > 22.0:
			_seat_stag(55.0, 85.0)
		return
	at = _ground(at)
	(s["top"] as Node3D).visible = float(world.look["animals"]) > 0.02
	var ph: float = run * 7.5
	var leap: float = absf(sin(ph * 0.5)) * 0.75 if run > 0.0 else 0.0
	(s["top"] as Node3D).transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3(1, 0, 0), -0.22 * cos(ph * 0.5) * signf(sin(ph * 0.5)) if run > 0.0 else 0.0), at + Vector3.UP * leap)
	for i in range(4):
		var l: Array = s["legs"][i]
		var k: float = sin(ph + (0.5 if i % 2 == 0 else 0.0) + (PI if l[2] > 0.5 else 0.0)) if run > 0.0 else 0.0
		(l[0] as Node3D).rotation.x = k * 0.95 + (0.10 if i == 0 else 0.0)
		(l[1] as Node3D).rotation.x = maxf(0.0, -k) * 1.1 + (0.0 if run > 0.0 else 0.0)

# --- the smallest: worked out in their shaders alone ------------------------------------------------------------------------------------------------

const SQUARE: Dictionary = {"moth": 60.0, "fish": 72.0}

func _make_small() -> void:
	for kind in ["moth", "fish"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var q := PlaneMesh.new() # x -1..1, z -1..1, a few cuts so that it can bend
		q.size = Vector2(2, 2)
		q.subdivide_width = 1 if kind == "moth" else 0
		q.subdivide_depth = 0 if kind == "moth" else 7
		mm.mesh = q
		@warning_ignore("integer_division")
		mm.instance_count = (170 if kind == "moth" else 60) / (3 if world.phone else 1)
		for i in range(mm.instance_count):
			# they are laid out once on a square that repeats all over the country; the shader takes the copy nearest to the lens
			var p := Vector3(_rng.randf() * SQUARE[kind], 0.0, _rng.randf() * SQUARE[kind])
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
			mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
		var mi := MultiMeshInstance3D.new()
		mi.name = kind
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-600, -3, -600), Vector3(1200, 40, 1200))
		mi.material_override = world.mat(kind, true)
		add_child(mi)
		_nodes.append(mi)
		small[kind] = mi

func step(dt: float) -> void:
	var amount: float = float(world.look["animals"])
	for n in _nodes:
		n.visible = amount > 0.02 and not (world.drawn_over and n == small["fish"])
	if amount <= 0.02:
		return
	calm += dt
	_come_along()
	for c in crows:
		if c.state == SIT:
			c.open = move_toward(c.open, 0.0, dt * 6.0)
			c.wait -= dt
			c.hop = maxf(0.0, c.hop - dt * 4.0)
			if c.wait < 0.0:
				if calm < 1.2:
					_leave(c, c.at + Vector3(sin(c.seed_n * 50.0), 0, cos(c.seed_n * 50.0)))
				else:
					c.wait = _rng.randf_range(2.0, 9.0)
					c.hop = 1.0
					c.yaw += _rng.randf_range(-1.2, 1.2)
		else:
			_fly(c, dt)
	_draw_crows()
	var far: Array = []
	for i in range(hares.size()):
		_step_hare(hares[i], i, dt)
		if hares[i].state == 2:
			far.append(hares[i].at)
	for k in range(1 if world.called else 0, 2): # the grass gives way to whoever runs; the first place belongs to a summoned one while it is here
		if k < far.size():
			world.stand(2 + k, far[k], 0.7)
		else:
			world._feet[2 + k] = Vector4.ZERO
	_step_stag(dt)
