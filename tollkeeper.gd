extends Node3D

# The Tollkeeper (hand_signs.gd calls it): a tall thing of ink in a torn robe, a cracked bell instead of a head, the open mouth of the bell looks at you and in it
# swings a tongue with a coal at its end. Arms too long for it. It drags itself behind the rival and lets a hand fall where he stands: the bell tolls first,
# a ring on the floor shows the place, and for the last part of the way the place stays: whoever moves is not hit. Own design, made of numbers, no model file.
const SHADER: Shader = preload("res://tollkeeper.gdshader")
const UPPER_M: float = 1.15
const FORE_M: float = 1.10
const HAND_M: float = 0.55
const TALL_M: float = 3.8
const REACH_M: float = 2.5       # so far before its feet a hand comes down
enum { AWAY, RISING, WALKS, RAISES, FALLS, STAYS, SINKS }

var signs: RefCounted = null
var fx: Node3D = null
var stage: int = AWAY
var t: float = 0.0
var left_s: float = 0.0          # so long it stays
var mark := Vector3.ZERO         # where the hand comes down
var blows: int = 0
var landed: int = 0
var _hand: int = 0               # which one: 0 its right, 1 its left, 2 both
var _rise_s: float = 1.2
var _free: bool = false
var _floor: float = 0.0
var _deep: float = 1.0           # 0 = it stands on the floor, 1 = all of it is under it
var _lean: float = 0.0
var _bell_x: float = -0.95
var _to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _clock: float = 0.0
var _drawn: float = -1.0
var _swing: float = 0.0
var _swing_v: float = 0.0
var _anger: float = 0.0
var _body := Node3D.new()
var _bell := Node3D.new()
var _tongue := Node3D.new()
var _arms: Array = []            # [[upper, fore], [upper, fore]]
var _mats: Array[ShaderMaterial] = []

func _init() -> void:
	name = "Tollkeeper"
	top_level = true
	visible = false
	add_child(_body)
	_body.add_child(_part(_robe(), 0))
	_body.add_child(_part(_mantle(), 0))
	_body.add_child(_part(_cords(), 2))
	_body.add_child(_bell)
	_bell.position = Vector3(0.0, 2.96, 0.36)
	_bell.add_child(_part(_bell_mesh(), 1))
	_bell.add_child(_tongue)
	_tongue.position = Vector3(0.0, 0.42, 0.0)
	_tongue.add_child(_part(_tube([Vector3.ZERO, Vector3(0.0, -0.62, 0.0)], [0.035, 0.05], 7), 2))
	var coal := _part(_lathe([Vector2(0.0, -0.86), Vector2(0.11, -0.82), Vector2(0.165, -0.70), Vector2(0.11, -0.58), Vector2(0.0, -0.54)], 12, Vector2.ONE, 0.0, 0.0, 0.0), 4)
	_tongue.add_child(coal)
	for i in range(2):
		var upper := _part(_arm_mesh(), 2)
		upper.add_child(_part(_sleeve(), 0))
		var fore := _part(_fore_mesh(i), 2)
		_body.add_child(upper)
		_body.add_child(fore)
		_arms.append([upper, fore])

func here() -> bool:
	return stage != AWAY

func parts() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n in find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out

func _part(mesh: Mesh, part: int) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 1.0
	while _mats.size() <= part:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("part", _mats.size())
		_mats.append(m)
	n.material_override = _mats[part]
	return n

# --- Its life ------------------------------------------------------------------------------------------------------------------------

func call_up(c: Node, at: Vector3, rise_s: float) -> void:
	_stage(RISING)
	_rise_s = rise_s
	_free = false
	_floor = at.y
	_deep = 1.0
	_lean = 0.0
	_anger = 0.0
	blows = 0
	landed = 0
	global_position = at
	_turn(c, 1.0)
	for i in range(2):
		_at[i] = Vector3(-0.5 if i == 0 else 0.5, 3.3, 0.5) # both hands come up first
		_to[i] = _at[i]
	_drawn = -1.0
	visible = true
	_pose()
	reset_physics_interpolation()

func set_free(stay_s: float) -> void:
	_free = true
	left_s = stay_s
	_stage(WALKS)

func sink() -> void:
	if stage != AWAY and stage != SINKS:
		_stage(SINKS)
		fx.warn_off()

func vanish() -> void:
	_stage(AWAY)
	visible = false

func _stage(now: int) -> void:
	stage = now
	t = 0.0

func _turn(c: Node, share: float) -> void:
	var td: Node3D = c.primary_rival()
	var to: Vector3 = (mark if stage == FALLS or stage == STAYS else (td.global_position if td != null else global_position + Vector3.BACK)) - global_position
	to.y = 0.0
	if to.length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), share)

func tick(c: Node, delta: float) -> void:
	if stage == AWAY or c.player.hitstop_timer > 0.0:
		return
	t += delta
	_clock += delta
	var td: Node3D = c.primary_rival()
	var alive: bool = td != null and c.target_stats.has(td) and int((c.target_stats[td] as Dictionary)["ai_state"]) != c.AIState.DEAD
	if _free and stage != SINKS:
		left_s -= delta
		if not c.result_state.is_empty() or c.player.is_defeated or not alive or (left_s <= 0.0 and stage == WALKS):
			sink()
	match stage:
		RISING:
			_deep = 1.0 - smoothstep(0.0, 1.0, minf(1.0, t / _rise_s))
			var up: float = 1.0 - _deep
			for i in range(2): # out of the floor hands first, then it lets them sink
				_to[i] = Vector3(-0.75 if i == 0 else 0.75, lerpf(3.4, 0.9, smoothstep(0.45, 1.0, up)), 0.6)
			_turn(c, 6.0 * delta)
		WALKS:
			_rest()
			_turn(c, 4.0 * delta)
			if alive:
				_walk(c, td, delta)
				if t > c.tune("sign_toll_gap_s", 0.9) and _flat(td.global_position - global_position) < REACH_M + 1.2:
					_raise(c, td)
		RAISES:
			var all: float = c.tune("sign_toll_warn_s", 0.85)
			if alive and t < all * 0.55: # after that the place stays
				mark = _reachable(td.global_position)
				_turn(c, 6.0 * delta)
			fx.warn(mark, t / all)
			for i in range(2):
				if _hand == 2 or _hand == i:
					_to[i] = Vector3(-0.35 if i == 0 else 0.35, 4.3, -0.5)
			_lean = lerpf(_lean, -0.22, 6.0 * delta)
			_anger = minf(1.0, t / all)
			if t >= all:
				_stage(FALLS)
				c.player.dash_vfx.play_sfx("slash_heavy")
		FALLS:
			var k: float = minf(1.0, t / 0.11)
			_lean = lerpf(-0.22, 0.52, k)
			for i in range(2):
				if _hand == 2 or _hand == i:
					_to[i] = _to_local_flat(mark) + Vector3(0.0 if _hand != 2 else (-0.3 if i == 0 else 0.3), 0.05, 0.0)
			if k >= 1.0:
				_land(c)
				_stage(STAYS)
		STAYS:
			_anger = maxf(0.0, _anger - delta * 2.0)
			if t > c.tune("sign_toll_stay_s", 0.45):
				_stage(WALKS)
		SINKS:
			_deep = minf(1.0, _deep + delta / 0.8)
			_lean = lerpf(_lean, 0.2, 4.0 * delta)
			for i in range(2):
				_to[i] = Vector3(-0.6 if i == 0 else 0.6, 3.6, 0.4) # the hands go last
			if _deep >= 1.0:
				vanish()
				return
	if stage == WALKS:
		_lean = lerpf(_lean, 0.12, 5.0 * delta)
	var quick: float = 40.0 if stage == FALLS else (9.0 if stage == RAISES else 6.0)
	for i in range(2):
		_at[i] = _at[i].lerp(_to[i], minf(1.0, quick * delta))
	_bell_x = lerpf(_bell_x, {RAISES: -1.45, FALLS: -0.35, STAYS: -0.55, RISING: -0.5}.get(stage, -0.95), minf(1.0, (24.0 if stage == FALLS else 7.0) * delta))
	_swing_v += (-_swing * 60.0 - _swing_v * 2.2) * delta
	_swing += _swing_v * delta
	# As many drawings in a second as his body has (Settings, MOTION).
	var step: float = 1.0 / clampf(c.tune("motion_fps", 60.0), 12.0, 60.0)
	if _clock - _drawn >= step - 0.001 or stage == FALLS:
		_drawn = _clock
		_pose()

static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()

func _to_local_flat(at: Vector3) -> Vector3:
	return global_transform.affine_inverse() * Vector3(at.x, global_position.y, at.z)

func _reachable(at: Vector3) -> Vector3:
	var off: Vector3 = (at - global_position) * Vector3(1.0, 0.0, 1.0)
	off = off.normalized() * clampf(off.length(), 1.5, REACH_M + 0.5)
	return Vector3(global_position.x + off.x, _floor, global_position.z + off.z)

func _rest() -> void:
	var sway: float = sin(_clock * 1.7) * 0.12
	_to[0] = Vector3(-0.85, 0.75 + sway, 0.75 + sway * 0.8)
	_to[1] = Vector3(0.85, 0.75 - sway, 0.75 - sway * 0.8)

func _walk(c: Node, td: Node3D, delta: float) -> void:
	# To the side of the rival, not between him and the one who called: from there both stay in sight.
	var line: Vector3 = ((td.global_position - c.player.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	var across: Vector3 = line.cross(Vector3.UP)
	if across.dot(global_position - td.global_position) < 0.0:
		across = -across
	var to: Vector3 = (td.global_position + across * 2.2 + line * 0.4 - global_position) * Vector3(1.0, 0.0, 1.0)
	var way: Vector3 = to.limit_length(0.5) * 2.0
	var from_him: Vector3 = (global_position - c.player.global_position) * Vector3(1.0, 0.0, 1.0)
	if from_him.length() < 2.0: # it never stands on the one who called it
		way += from_him.normalized() * 1.2
	var next: Vector3 = c.player.keep_inside_arena(global_position + way.limit_length(1.0) * c.tune("sign_toll_speed", 4.0) * delta)
	_floor = lerpf(_floor, fx.floor_at(next).y, minf(1.0, 8.0 * delta))
	global_position = Vector3(next.x, _floor, next.z)

func _raise(c: Node, td: Node3D) -> void:
	_hand = blows % 3
	blows += 1
	mark = _reachable(td.global_position)
	_swing_v = 9.0
	_stage(RAISES)
	c.player.dash_vfx.play_sfx("toll")

func _land(c: Node) -> void:
	fx.warn_off()
	fx.crack(mark)
	fx.splash(mark)
	c.player.cam_shake_trauma = minf(1.0, c.player.cam_shake_trauma + 0.35)
	c.player.dash_vfx.play_sfx("rubble")
	_swing_v = -14.0
	var wide: float = c.tune("sign_toll_wide_m", 1.35) * (1.25 if _hand == 2 else 1.0)
	for other in c.target_stats.keys():
		if is_instance_valid(other) and other is Node3D:
			var off: Vector3 = (other as Node3D).global_position - mark
			if _flat(off) < wide and off.y < 2.4:
				landed += 1
				var push: Vector3 = (off * Vector3(1.0, 0.0, 1.0)).limit_length(1.0) * 5.0
				signs.hurt(c, other, c.tune("sign_toll_dmg", 75.0) * (1.3 if _hand == 2 else 1.0), 30.0, push)

# --- How it stands -------------------------------------------------------------------------------------------------------------------

func _pose() -> void:
	for m in _mats:
		m.set_shader_parameter("floor_y", _floor)
		m.set_shader_parameter("beat", floorf(_clock * 12.0))
		m.set_shader_parameter("anger", _anger)
	_body.position = Vector3(0.0, -_deep * (TALL_M + 1.4), 0.0)
	_body.rotation = Vector3(_lean, 0.0, sin(_clock * 1.3) * 0.035)
	_bell.rotation = Vector3(_bell_x - _lean * 0.5, 0.0, sin(_clock * 0.9) * 0.10)
	_tongue.rotation = Vector3(-_bell_x * 0.10 + _swing * 0.5, 0.0, _swing * 0.35)
	var back: Transform3D = _body.transform.affine_inverse()
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var root := Vector3(0.60 * side, 2.28, 0.12)
		var goal: Vector3 = _at[i]
		if stage == RISING or stage == SINKS: # they belong to a body that is under the floor
			goal.y -= _deep * 2.4
		var hand: Vector3 = back * goal
		var way: Vector3 = hand - root
		var far: float = clampf(way.length(), 0.5, UPPER_M + FORE_M + HAND_M - 0.03)
		way = way.normalized() * far
		var fore: float = FORE_M + HAND_M
		var along: float = (UPPER_M * UPPER_M - fore * fore + far * far) / (2.0 * far)
		var out: float = sqrt(maxf(0.0, UPPER_M * UPPER_M - along * along))
		var pole := Vector3(side * 0.9, 0.35, -0.7)
		pole = (pole - way.normalized() * pole.dot(way.normalized())).normalized()
		var elbow: Vector3 = root + way.normalized() * along + pole * out
		((_arms[i] as Array)[0] as Node3D).transform = _along(root, elbow - root)
		((_arms[i] as Array)[1] as Node3D).transform = _along(elbow, root + way - elbow)

# Y runs along the limb, Z stays ahead of it.
static func _along(at: Vector3, way: Vector3) -> Transform3D:
	var y: Vector3 = way.normalized()
	var x: Vector3 = y.cross(Vector3.BACK)
	x = x.normalized() if x.length() > 0.05 else Vector3.RIGHT
	return Transform3D(Basis(x, y, x.cross(y)), at)

# --- Its shapes ----------------------------------------------------------------------------------------------------------------------

# profile: (radius, height) from below. ragged: how far the first ring hangs down unevenly. loose: how much the first ring drifts.
static func _lathe(profile: Array, round_n: int, wide: Vector2, ragged: float, loose: float, ahead: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var ind := PackedInt32Array()
	for k in range(profile.size()):
		var f: float = float(k) / float(profile.size() - 1)
		var ring: Vector2 = profile[k]
		for i in range(round_n + 1):
			var a: float = TAU * float(i) / float(round_n)
			var tear: float = ragged * pow(1.0 - f, 3.0) * (absf(sin(a * 5.5)) * 0.6 + absf(sin(a * 13.0 + 1.0)) * 0.4)
			var fold: float = 1.0 + (0.10 * sin(a * 9.0) + 0.05 * sin(a * 17.0 + 2.0)) * (1.0 - f) * signf(ragged)
			v.append(Vector3(sin(a) * ring.x * wide.x * fold, ring.y + tear, cos(a) * ring.x * wide.y * fold + ahead * f * f))
			uv.append(Vector2(float(i) / float(round_n), 1.0 - f))
			col.append(Color(loose * pow(1.0 - f, 2.0), 0.0, 0.0))
	for k in range(profile.size() - 1):
		for i in range(round_n):
			var p: int = k * (round_n + 1) + i
			ind.append_array([p, p + round_n + 1, p + 1, p + 1, p + round_n + 1, p + round_n + 2])
	return _mesh(v, uv, col, ind)

static func _mesh(v: PackedVector3Array, uv: PackedVector2Array, col: PackedColorArray, ind: PackedInt32Array) -> ArrayMesh:
	var n := PackedVector3Array()
	n.resize(v.size())
	for i in range(0, ind.size(), 3):
		var face: Vector3 = (v[ind[i + 2]] - v[ind[i]]).cross(v[ind[i + 1]] - v[ind[i]])
		for j in range(3):
			n[ind[i + j]] += face
	var same: Dictionary = {} # the seam of a round shape has each point twice
	for i in range(v.size()):
		var key: Vector3 = v[i].snapped(Vector3.ONE * 0.001)
		same[key] = (same.get(key, Vector3.ZERO) as Vector3) + n[i]
	for i in range(v.size()):
		n[i] = (same[v[i].snapped(Vector3.ONE * 0.001)] as Vector3).normalized()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = ind
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

static func _robe() -> ArrayMesh:
	return _lathe([Vector2(1.10, -0.35), Vector2(0.92, 0.2), Vector2(0.74, 0.75), Vector2(0.60, 1.3), Vector2(0.55, 1.75), Vector2(0.60, 2.1), Vector2(0.56, 2.35), Vector2(0.36, 2.55), Vector2(0.20, 2.75)],
		48, Vector2(1.12, 0.86), 0.55, 1.0, 0.24)

static func _mantle() -> ArrayMesh:
	return _lathe([Vector2(0.92, 1.30), Vector2(0.86, 1.65), Vector2(0.80, 1.98), Vector2(0.70, 2.28), Vector2(0.48, 2.52), Vector2(0.27, 2.68)], 48, Vector2(1.10, 0.84), 0.50, 0.6, 0.24)

# What it was paid: coins on three cords round its neck.
static func _cords() -> ArrayMesh:
	var into: Array = [PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
	for k in range(3):
		var wide: float = 0.30 + 0.09 * float(k)
		var deep: float = 0.42 + 0.30 * float(k)
		var points: Array = []
		for i in range(13):
			var a: float = lerpf(-1.25, 1.25, float(i) / 12.0)
			points.append(Vector3(sin(a) * wide * 1.15, 2.62 - deep * cos(a) + 0.10 * absf(a), 0.40 + 0.42 * cos(a) + 0.05 * float(k)))
		_tube(points, range(13).map(func(_i: int) -> float: return 0.012), 5, into)
		for i in range(1, 12, 2 if k < 2 else 1):
			var at: Vector3 = (points[i] as Vector3) + Vector3(0.0, -0.075, 0.02)
			_tube([at - Vector3(0, 0, 0.012), at - Vector3(0, 0, 0.010), at + Vector3(0, 0, 0.010), at + Vector3(0, 0, 0.012)], [0.0, 0.052, 0.052, 0.0], 9, into)
	return _mesh(into[0], into[1], _black((into[0] as PackedVector3Array).size()), into[2])

static func _bell_mesh() -> ArrayMesh:
	return _lathe([Vector2(0.62, -0.42), Vector2(0.60, -0.36), Vector2(0.50, -0.26), Vector2(0.43, -0.08), Vector2(0.395, 0.15), Vector2(0.37, 0.36), Vector2(0.32, 0.52), Vector2(0.20, 0.62),
		Vector2(0.10, 0.65), Vector2(0.09, 0.74), Vector2(0.13, 0.80), Vector2(0.0, 0.86)], 40, Vector2.ONE, 0.0, 0.0, 0.0)

static func _tube(points: Array, radii: Array, round_n: int, into: Array = []) -> ArrayMesh:
	var v: PackedVector3Array = into[0] if not into.is_empty() else PackedVector3Array()
	var uv: PackedVector2Array = into[1] if not into.is_empty() else PackedVector2Array()
	var ind: PackedInt32Array = into[2] if not into.is_empty() else PackedInt32Array()
	var first: int = v.size()
	for k in range(points.size()):
		var way: Vector3 = ((points[mini(k + 1, points.size() - 1)] as Vector3) - (points[maxi(k - 1, 0)] as Vector3)).normalized()
		var x: Vector3 = way.cross(Vector3.BACK).normalized() if absf(way.z) < 0.9 else Vector3.RIGHT
		var z: Vector3 = x.cross(way)
		for i in range(round_n + 1):
			var a: float = TAU * float(i) / float(round_n)
			v.append((points[k] as Vector3) + (x * cos(a) + z * sin(a)) * float(radii[k]))
			uv.append(Vector2(float(i) / float(round_n), float(k) / float(points.size() - 1)))
	for k in range(points.size() - 1):
		for i in range(round_n):
			var p: int = first + k * (round_n + 1) + i
			ind.append_array([p, p + round_n + 1, p + 1, p + 1, p + round_n + 1, p + round_n + 2])
	if not into.is_empty():
		into[0] = v
		into[1] = uv
		into[2] = ind
		return null
	return _mesh(v, uv, _black(v.size()), ind)

static func _black(n: int) -> PackedColorArray:
	var col := PackedColorArray()
	col.resize(n)
	col.fill(Color(0.0, 0.0, 0.0))
	return col

static func _arm_mesh() -> ArrayMesh:
	return _tube([Vector3.ZERO, Vector3(0, 0.2, 0), Vector3(0, 0.55, 0.02), Vector3(0, 0.95, 0), Vector3(0, UPPER_M, 0), Vector3(0, UPPER_M + 0.08, 0)], [0.10, 0.13, 0.085, 0.07, 0.11, 0.02], 10)

static func _sleeve() -> ArrayMesh:
	var m: ArrayMesh = _lathe([Vector2(0.30, -0.80), Vector2(0.24, -0.5), Vector2(0.20, -0.2), Vector2(0.17, 0.0), Vector2(0.05, 0.10)], 22, Vector2.ONE, 0.34, 0.5, 0.0)
	var arrays: Array = m.surface_get_arrays(0) # the hem lies towards the hand: turned over
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in range(v.size()):
		v[i] = Vector3(v[i].x, -v[i].y, -v[i].z)
	return _mesh(v, arrays[Mesh.ARRAY_TEX_UV], arrays[Mesh.ARRAY_COLOR], arrays[Mesh.ARRAY_INDEX])

# The forearm and a hand with four long fingers and a thumb.
static func _fore_mesh(i: int) -> ArrayMesh:
	var side: float = 1.0 if i == 0 else -1.0
	var into: Array = [PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
	_tube([Vector3.ZERO, Vector3(0, 0.12, 0), Vector3(0, 0.45, -0.02), Vector3(0, 0.95, 0), Vector3(0, FORE_M, 0), Vector3(0, FORE_M + 0.12, 0.01), Vector3(0, FORE_M + 0.22, 0.01)], [0.06, 0.10, 0.075, 0.05, 0.075, 0.115, 0.04], 10, into)
	for f in range(4):
		var x: float = (float(f) - 1.5) * 0.062
		var spread: float = (float(f) - 1.5) * 0.10
		var base := Vector3(x, FORE_M + 0.14, 0.0)
		var long: float = 0.88 if f == 1 or f == 2 else 0.74
		_tube([base, base + Vector3(spread * 0.4, 0.16 * long, -0.05), base + Vector3(spread * 0.9, 0.32 * long, -0.02), base + Vector3(spread * 1.2, 0.46 * long, 0.09), base + Vector3(spread * 1.3, 0.55 * long, 0.22)], [0.030, 0.034, 0.024, 0.020, 0.002], 7, into)
	var root := Vector3(0.09 * side, FORE_M + 0.04, 0.02)
	_tube([root, root + Vector3(0.10 * side, 0.08, 0.05), root + Vector3(0.15 * side, 0.20, 0.13), root + Vector3(0.14 * side, 0.28, 0.24)], [0.03, 0.034, 0.022, 0.002], 7, into)
	return _mesh(into[0], into[1], _black((into[0] as PackedVector3Array).size()), into[2])
