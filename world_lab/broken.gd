extends Node3D

# What the fight breaks stays broken until the round ends: stones, drums of pillars, torn earth, craters, mown grass. Pieces are pictures without bodies
# (nobody trips over them, a match needs nothing sent); they fly, bounce, roll out and lie still, and then cost nothing but their triangles.
const Ink := preload("res://world_lab/ink_mesh.gd")
const GRAVITY: float = 22.0
const KINDS: Array = [["stone_a", 110], ["stone_b", 110], ["slab", 90], ["drum", 36], ["block", 60]]
const PUFFS: int = 72
const BITS: int = 420

class Piece extends RefCounted:
	var kind: String
	var slot: int
	var at: Vector3
	var vel: Vector3
	var spin: Vector3
	var turn: Quaternion
	var size: float
	var goal: Quaternion
	var lying: bool = false
	var settle: float = 0.0
	var bounces: int = 0

var world: Node3D = null
var hangs: Array[Dictionary] = []  # ribs that rest on a pillar: {"id" in the yard, "on": [solid numbers], "way": points in the world}
var moving: Array[Piece] = []
var craters: Array[Dictionary] = []
var _sets: Dictionary = {}         # kind -> {"mm": [faces, lines], "next", "most", "rest"}
var _rng := RandomNumberGenerator.new()
var _puffs: MultiMesh = null
var _puff_mat: ShaderMaterial = null
var _puff_next: int = 0
var _bits: MultiMesh = null
var _bit_mat: ShaderMaterial = null
var _bit_next: int = 0
var _was: Array[Dictionary] = []   # what stood before the round

func _ready() -> void:
	_rng.seed = 9
	var kit: RefCounted = world.kit
	var drum := Ink.new()
	var rings: Array = []
	for y in [-0.75, -0.7, 0.0, 0.7, 0.75]:
		rings.append(kit.bundle(1.02 if absf(y) < 0.72 else 0.92, y + 0.0))
	for i in range((rings[-1] as Array).size()):
		rings[-1][i] += Vector3.UP * _rng.randf_range(-0.05, 0.16)
	drum.loft(rings, true, false)
	drum.torn(rings[-1])
	var makes: Dictionary = {
		"stone_a": kit.rock(Vector3(0.62, 0.46, 0.5)), "stone_b": kit.rock(Vector3(0.40, 0.34, 0.52), 6),
		"slab": kit.rock(Vector3(1.15, 0.22, 0.85), 5), "drum": drum, "block": kit.rock(Vector3(1.5, 0.95, 1.0), 4)}
	var rest: Dictionary = {"stone_a": 0.16, "stone_b": 0.11, "slab": 0.07, "drum": 0.88, "block": 0.36}
	for k in KINDS:
		var none: Array = []
		for i in range(k[1]):
			none.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))
		var nodes: Array[MultiMeshInstance3D] = world.many((makes[k[0]] as Ink).commit(), none)
		for n in nodes:
			n.custom_aabb = AABB(Vector3(-520, -10, -520), Vector3(1040, 90, 1040))
		_sets[k[0]] = {"mm": [nodes[0].multimesh, nodes[1].multimesh], "next": 0, "most": k[1], "rest": rest[k[0]], "nodes": nodes}
	_puffs = _pool("puff", PUFFS, 1.0)
	_bits = _pool("bit", BITS, 0.0)

func _pool(shader: String, n: int, _x: float) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mm.mesh = q
	mm.instance_count = n
	for i in range(n):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -60, 0)))
		mm.set_instance_custom_data(i, Color(-99.0, 1.0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-520, -10, -520), Vector3(1040, 90, 1040))
	var m: ShaderMaterial = world.mat(shader, true)
	mi.material_override = m
	add_child(mi)
	return mm

func puff(at: Vector3, way: Vector3, size: float, life: float, tone: float, delay: float = 0.0) -> void:
	if world.look["dust"] < 0.05:
		return
	_puffs.set_instance_transform(_puff_next, Transform3D(Basis.IDENTITY, at))
	_puffs.set_instance_color(_puff_next, Color(way.x, way.y, way.z, tone))
	_puffs.set_instance_custom_data(_puff_next, Color(world.clock + delay, life, size, _rng.randf()))
	_puff_next = (_puff_next + 1) % PUFFS

func _bit(at: Vector3, vel: Vector3, size: float, tone: float) -> void:
	_bits.set_instance_transform(_bit_next, Transform3D(Basis.IDENTITY, at))
	_bits.set_instance_color(_bit_next, Color(vel.x, vel.y, vel.z, tone))
	_bits.set_instance_custom_data(_bit_next, Color(world.clock, size, world.field.at(at.x + vel.x * 0.6, at.z + vel.z * 0.6), _rng.randf()))
	_bit_next = (_bit_next + 1) % BITS

func throw(kind: String, at: Vector3, vel: Vector3, size: float = 1.0, turn: Quaternion = Quaternion.IDENTITY) -> void:
	var s: Dictionary = _sets[kind]
	var p := Piece.new()
	p.kind = kind
	p.slot = s["next"]
	s["next"] = (int(s["next"]) + 1) % int(s["most"])
	for q in moving: # the oldest one gives its place
		if q.kind == kind and q.slot == p.slot:
			moving.erase(q)
			break
	p.at = at
	p.vel = vel
	p.size = size
	p.turn = turn if turn != Quaternion.IDENTITY else Quaternion(Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized(), _rng.randf() * TAU)
	p.spin = Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * (5.0 if kind != "drum" else 1.6) / maxf(size, 0.5)
	moving.append(p)
	_show(p)

func _show(p: Piece) -> void:
	var t := Transform3D(Basis(p.turn).scaled(Vector3.ONE * p.size), p.at)
	for mm in _sets[p.kind]["mm"]:
		(mm as MultiMesh).set_instance_transform(p.slot, t)

func struck(at: Vector3, push: Vector3, strength: float, r: float, low: float) -> void:
	var way: Vector3 = Vector3(push.x, 0.0, push.z).normalized() if Vector2(push.x, push.z).length() > 0.001 else Vector3.ZERO
	var soil := Vector3(at.x, world.field.at(at.x, at.z), at.z)
	var wet: bool = soil.y < -0.12
	var amount: float = float(world.look["debris"])
	if low < 2.6 + strength and strength > 0.25:
		var cutr: float = 0.7 + 2.2 * strength
		if not wet:
			world.field.hurt(soil, cutr, 0.35 + 0.9 * strength, smoothstep(0.65, 1.0, strength))
			for i in range(int(90.0 * minf(strength, 1.4) * amount)):
				var a: float = _rng.randf() * TAU
				var o := Vector3(cos(a), 0, sin(a)) * cutr * sqrt(_rng.randf())
				_bit(soil + o + Vector3.UP * 0.25, o.normalized() * _rng.randf_range(1.0, 5.0) * strength + way * 3.0 * strength + Vector3.UP * _rng.randf_range(2.0, 7.0) * strength, _rng.randf_range(0.10, 0.26), _rng.randf_range(2.4, 4.4))
		if strength >= 0.75:
			_open(soil, way, strength, amount, wet)
	for i in world.solids_near(at, 6.0 + r * 0.6):
		var s: Dictionary = world.solids[i]
		if s.get("gone", false):
			continue
		var foot: Vector3 = s["at"]
		var d: float = Vector2(foot.x - at.x, foot.z - at.z).length() - float(s["r"])
		var need: float = 0.85 if s["kind"] == "pier" else 0.40
		if strength >= need and d < 0.5 + (strength - need) * r * 0.45 and at.y < float(s["high"]) + 1.0:
			fell(i, (foot - at) * Vector3(1, 0, 1) + way * 2.0, strength)

# The ground opens: stones, slabs that stand up round the hole, dust; from 1.2 a real hole.
func _open(soil: Vector3, way: Vector3, strength: float, amount: float, wet: bool) -> void:
	var big: float = clampf((strength - 1.2) / 0.8, 0.0, 1.0) if strength >= 1.2 else -1.0
	var r: float = 1.2 + 1.2 * (strength - 0.75)
	if big >= 0.0 and float(world.look["craters"]) > 0.5:
		r = lerpf(2.2, 5.2, big)
		world.field.crater(soil, r, lerpf(0.55, 1.65, big))
		world.field.hurt(soil, r * 1.9, 1.3, 1.25)
		craters.append({"at": soil, "r": r})
		world.seep(soil, r)
		world.ground_torn.emit()
	if wet:
		for i in range(int(10.0 + 12.0 * strength)):
			var a: float = TAU * float(i) / (10.0 + 12.0 * strength)
			var o := Vector3(cos(a), 0, sin(a))
			puff(Vector3(soil.x, 0.1, soil.z) + o * r * 0.5, o * 2.2 * strength + Vector3.UP * _rng.randf_range(4.0, 8.5) * strength, _rng.randf_range(0.4, 0.9) * strength, 0.9, 4.8)
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	var lens: Vector3 = ((cam.global_position - soil) * Vector3(1, 0, 1)).normalized() if cam != null else Vector3.ZERO
	var n: int = int(lerpf(9.0, 34.0, maxf(big, 0.0)) * amount)
	for i in range(n):
		var a: float = _rng.randf() * TAU
		var o := Vector3(cos(a), 0, sin(a))
		var far: float = r * _rng.randf_range(0.25, 0.95)
		var up: float = _rng.randf_range(3.0, 7.5) * minf(strength, 1.7) * (1.15 - 0.5 * far / r)
		var before: float = maxf(o.dot(lens), 0.0) # what flies between the lens and the fighters stays small and low
		throw(["stone_a", "stone_b", "stone_b", "slab"][_rng.randi() % 4 if before < 0.35 else 1], soil + o * far + Vector3.UP * 0.2, o * _rng.randf_range(1.0, 5.0) * strength + way * 2.5 * strength + Vector3.UP * up * (1.0 - 0.45 * before), _rng.randf_range(0.45, 1.05) * (0.75 + 0.45 * maxf(big, 0.0)) * (1.0 - 0.6 * before))
	if big >= 0.0: # flags and clods tilted outward on the lip
		var rim: int = int((9.0 + 8.0 * big) * amount)
		for i in range(rim):
			var a: float = TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / float(rim)
			var o := Vector3(cos(a), 0, sin(a))
			var p: Vector3 = soil + o * r * _rng.randf_range(0.98, 1.14)
			var tilt := Basis(o.cross(Vector3.UP).normalized(), _rng.randf_range(0.45, 1.15)) * Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5) - a)
			var q := Piece.new()
			q.kind = "slab" if i % 3 != 0 else "stone_a"
			var s: Dictionary = _sets[q.kind]
			q.slot = s["next"]
			s["next"] = (int(s["next"]) + 1) % int(s["most"])
			q.size = _rng.randf_range(0.9, 1.7) * (0.8 + 0.5 * big)
			q.turn = tilt.orthonormalized().get_rotation_quaternion()
			q.at = Vector3(p.x, world.field.at(p.x, p.z) + 0.12 * q.size, p.z)
			_show(q)
	var clouds: int = int(6.0 + 10.0 * minf(strength, 1.6))
	for i in range(clouds):
		var a: float = TAU * (float(i) + _rng.randf() * 0.6) / float(clouds)
		var o := Vector3(cos(a), 0, sin(a))
		puff(soil + o * r * 0.6 + Vector3.UP * 0.25, o * _rng.randf_range(2.5, 6.0) * strength + Vector3.UP * _rng.randf_range(0.4, 2.2) * strength, _rng.randf_range(0.5, 1.1) * (0.7 + 0.5 * strength), _rng.randf_range(0.7, 1.4), _rng.randf_range(2.0, 3.6), _rng.randf() * 0.05)

# A pillar or a grave goes down, and with a pillar everything that rested on it.
func fell(i: int, away: Vector3, strength: float) -> void:
	var s: Dictionary = world.solids[i]
	s["gone"] = true
	var foot: Vector3 = s["at"]
	var out: Vector3 = away.normalized() if away.length() > 0.01 else Vector3(1, 0, 0)
	world.yard.take(s["id"])
	if s.has("ivy"):
		world.yard.take(s["ivy"])
	if s.has("wall"):
		(s["wall"] as CollisionShape3D).set_deferred("disabled", true)
	world.life.lost(foot, float(s["r"]) + 1.5)
	if s["kind"] == "grave":
		for k in range(6):
			throw(["slab", "stone_a", "stone_b"][k % 3], foot + Vector3(_rng.randf_range(-0.3, 0.3), 0.3 + 0.28 * float(k), 0), out * _rng.randf_range(2.0, 7.0) * strength + Vector3.UP * _rng.randf_range(1.0, 4.5), _rng.randf_range(0.5, 0.8))
		for k in range(4):
			puff(foot + Vector3.UP * 0.6, out * _rng.randf_range(1.0, 4.0) + Vector3(_rng.randf_range(-1, 1), 0.6, _rng.randf_range(-1, 1)), 0.6, 0.8, 3.4)
		world.sound.crumble(foot, 0.4)
		return
	var stump: Node3D = null
	var left: float = 2.6
	if s["swap"] != "":
		stump = world.dressed(world.yard.kinds[s["swap"]]["near"], world.yard.place(s["id"]))
		s["stump"] = stump
	var high: float = float(s["high"])
	var y: float = left + 1.0
	while y < high:
		var k: float = y / high
		throw("drum", foot + Vector3.UP * y + out * 0.3 * k, out * (1.0 + 5.5 * k * strength) + Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.8, 0.8)), 1.0, Quaternion(out.cross(Vector3.UP).normalized(), -0.12 * k))
		for q in range(2):
			throw(["stone_a", "stone_b"][q], foot + Vector3.UP * y, Vector3(_rng.randfn() * 2.0, _rng.randf_range(0.0, 3.0), _rng.randfn() * 2.0) + out * 3.0, _rng.randf_range(0.5, 1.2))
		if _rng.randf() < 0.6: # dust breaks out of a joint here and there, to one side; one ball at every joint looked like a string of beads
			var a: float = _rng.randf() * TAU
			var to_side := Vector3(cos(a), 0.0, sin(a))
			for q in range(_rng.randi_range(1, 3)):
				puff(foot + Vector3.UP * (y + _rng.randf_range(-1.2, 1.2)) + to_side * _rng.randf_range(0.7, 1.7), to_side * _rng.randf_range(0.8, 3.2) + Vector3.DOWN * _rng.randf_range(0.2, 1.6), _rng.randf_range(0.45, 2.1), _rng.randf_range(0.7, 1.7), _rng.randf_range(2.6, 3.8), k * 0.2 + _rng.randf() * 0.25)
		y += 1.5
	for h in hangs:
		if i in h["on"] and not h.get("gone", false):
			h["gone"] = true
			world.yard.take(h["id"])
			for p in h["way"]:
				throw("block", p, Vector3(_rng.randfn(), _rng.randf_range(-1.0, 1.0), _rng.randfn()) + out * 1.2, _rng.randf_range(0.7, 1.0))
				if _rng.randf() < 0.5:
					puff(p, Vector3(_rng.randfn(), -0.5, _rng.randfn()), 0.9, 1.2, 3.2)
	for k in range(14): # the cloud where it comes down
		var a: float = _rng.randf() * TAU
		puff(foot + out * _rng.randf_range(0.0, 9.0) + Vector3(cos(a), 0.2, sin(a)) * 1.4, Vector3(cos(a), 0.25, sin(a)) * _rng.randf_range(2.0, 5.0), _rng.randf_range(1.0, 2.2), _rng.randf_range(1.2, 2.2), _rng.randf_range(2.2, 3.6), _rng.randf_range(0.55, 1.1))
	world.sound.crumble(foot, 1.0)

func chipped(at: Vector3, normal: Vector3, strength: float, way: Vector3) -> void: # out of a wall
	var amount: float = float(world.look["debris"])
	for i in range(int(ceilf(lerpf(60.0, 26.0, minf(strength, 1.0)) * strength * amount))):
		_bit(at + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.5 * strength, normal * _rng.randf_range(0.5, 4.0) + way * _rng.randf_range(0.0, 0.25) + Vector3(_rng.randfn(), _rng.randf_range(-1.0, 2.0), _rng.randfn()) * (0.5 + strength), _rng.randf_range(0.05, 0.12 + 0.10 * strength), _rng.randf_range(0.6, 4.0))
	if strength < 0.45:
		if _rng.randf() < 0.5:
			puff(at, normal * 1.2 + way * 0.06, _rng.randf_range(0.08, 0.20), 0.45, 2.8)
		return
	for i in range(int(12.0 * strength * amount)):
		throw(["stone_a", "stone_b", "stone_b", "slab"][_rng.randi() % 4], at + normal * 0.4, normal * _rng.randf_range(2.0, 8.0) * strength + Vector3(_rng.randfn(), _rng.randf_range(0.0, 4.0), _rng.randfn()) * 1.6, _rng.randf_range(0.3, 0.95) * (0.6 + 0.4 * strength))
	for i in range(int(6.0 * strength) + 2):
		puff(at + normal * 0.3, normal * _rng.randf_range(1.0, 5.0) + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 1.6, _rng.randf_range(0.5, 1.4), _rng.randf_range(0.7, 1.4), _rng.randf_range(2.4, 3.8), _rng.randf() * 0.08)

func swept(from: Vector3, to: Vector3) -> void: # a dash tears a few blades loose
	for i in range(int(from.distance_to(to) * 5.0)):
		var p: Vector3 = from.lerp(to, _rng.randf())
		if world.field.at(p.x, p.z, 1) > 0.2 and p.y - world.field.at(p.x, p.z) < 1.5:
			_bit(p + Vector3(_rng.randf_range(-0.6, 0.6), 0.2, _rng.randf_range(-0.6, 0.6)), (to - from).normalized() * _rng.randf_range(1.0, 5.0) + Vector3(_rng.randfn(), _rng.randf_range(1.0, 3.5), _rng.randfn()), _rng.randf_range(0.08, 0.2), _rng.randf_range(2.6, 4.4))

func step(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	var i: int = 0
	while i < moving.size():
		var p: Piece = moving[i]
		var rest: float = float(_sets[p.kind]["rest"]) * p.size
		if p.lying:
			p.settle += dt * 4.5
			p.turn = p.turn.slerp(p.goal, clampf(dt * 11.0, 0.0, 1.0))
			p.at.y = lerpf(p.at.y, world.field.at(p.at.x, p.at.z) + rest, clampf(dt * 12.0, 0.0, 1.0))
			if p.settle >= 1.0:
				p.turn = p.goal
				_show(p)
				moving.remove_at(i)
				continue
		else:
			p.vel.y -= GRAVITY * dt
			p.at += p.vel * dt
			if p.spin.length_squared() > 0.0001:
				p.turn = (Quaternion(p.spin.normalized(), p.spin.length() * dt) * p.turn).normalized()
			var floor_y: float = world.field.at(p.at.x, p.at.z)
			if p.at.y < floor_y + rest and p.vel.y < 0.0:
				p.at.y = floor_y + rest
				p.bounces += 1
				var fall: float = -p.vel.y
				p.vel = Vector3(p.vel.x * 0.55, fall * (0.26 if p.kind != "drum" else 0.14), p.vel.z * 0.55)
				p.spin *= 0.5
				if fall > 7.0 and p.size > 0.6 and p.kind in ["drum", "block"]:
					world._blow(Vector2(p.at.x, p.at.z), Vector2(p.at.x, p.at.z), 5.0, 0.5, 0.0)
					for k in range(3):
						puff(p.at, Vector3(_rng.randfn(), 0.3, _rng.randfn()) * 2.0, 0.9, 0.9, 3.0)
				if p.bounces >= 4 or p.vel.length() < 1.2:
					p.lying = true
					var up: Vector3 = Basis(p.turn).y
					var goal: Vector3 = Vector3.UP if up.y >= 0.0 else Vector3.DOWN
					if p.kind == "drum": # it lies on its round side
						goal = Vector3(up.x, 0.0, up.z).normalized() if Vector2(up.x, up.z).length() > 0.05 else Vector3.RIGHT
					goal = (goal + Vector3(_rng.randf_range(-0.14, 0.14), _rng.randf_range(-0.05, 0.05), _rng.randf_range(-0.14, 0.14))).normalized()
					p.goal = (Quaternion(up, goal) * p.turn).normalized()
		_show(p)
		i += 1

func clear() -> void:
	moving.clear()
	craters.clear()
	var none := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0))
	for k in _sets:
		for mm in _sets[k]["mm"]:
			for i in range((mm as MultiMesh).instance_count):
				mm.set_instance_transform(i, none)
	for mm in [_puffs, _bits]:
		for i in range((mm as MultiMesh).instance_count):
			mm.set_instance_custom_data(i, Color(-99.0, 1.0, 0, 0))
	for s in world.solids:
		if s.get("gone", false):
			s["gone"] = false
			world.yard.give(s["id"])
			if s.has("ivy"):
				world.yard.give(s["ivy"])
			if s.has("wall"):
				(s["wall"] as CollisionShape3D).set_deferred("disabled", false)
			if s.get("stump") != null:
				(s["stump"] as Node3D).queue_free()
				s["stump"] = null
	for h in hangs:
		if h.get("gone", false):
			h["gone"] = false
			world.yard.give(h["id"])
