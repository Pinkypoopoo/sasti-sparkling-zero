extends Node3D

# The scribe's script: one ribbon winds round him from the ground up over his shoulder, one ring hangs over the raised hand. It trails behind when he moves
# and opens wide on a heavy blow.
const TURN: float = 0.35       # rad/s
var skel: Skeleton3D = null
var player: AnimationPlayer = null
var _coil: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _at := Vector3.ZERO
var _up := Vector3.UP
var _open: float = 0.0
var _t: float = 0.0
var _ready_once: bool = false

func setup(on: Skeleton3D, ap: AnimationPlayer) -> void:
	skel = on
	player = ap
	top_level = true
	_coil = _ribbon(_coil_points(), 0.125, 0.10)
	_ring = _ribbon(_ring_points(), 0.062, -0.07)

func _coil_points() -> Array:
	var out: Array = []
	for i in range(121):
		var t: float = i / 120.0
		var a: float = lerpf(-0.62, 0.50, t) * TAU # low behind him, across the hips, up past his covered shoulder, and out in a point over the hood
		var r: float = 0.74 + 0.06 * sin(t * PI) - 0.16 * smoothstep(0.75, 1.0, t)
		out.append(Vector3(-sin(a) * r, 0.30 + 0.35 * t + 1.70 * pow(t, 2.4), cos(a) * r))
	return out

func _ring_points() -> Array:
	var out: Array = []
	for i in range(97):
		var a: float = i / 96.0 * TAU
		out.append(Vector3(sin(a) * 0.44, 0.0, cos(a) * 0.44))
	return out

func _ribbon(p: Array, wide: float, run: float) -> MeshInstance3D:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var x: float = 0.0
	var closed: bool = (p[0] as Vector3).distance_to(p[-1]) < 0.01
	for i in range(p.size()):
		if i > 0:
			x += (p[i] as Vector3).distance_to(p[i - 1])
		var along: Vector3 = (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		var out_: Vector3 = (p[i] as Vector3) * Vector3(1.0, 0.0, 1.0)
		var up: Vector3 = out_.normalized().cross(along).normalized()
		if up.y < 0.0:
			up = -up
		for s in [-1.0, 1.0]:
			v.append((p[i] as Vector3) + up * wide * s)
			uv.append(Vector2(x, 0.5 + 0.5 * s))
		if i > 0:
			var k: int = i * 2
			idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := ShaderMaterial.new()
	m.shader = load("res://studio/band.gdshader")
	m.set_shader_parameter("glyphs", load("res://studio/art/glyphs.png"))
	m.set_shader_parameter("noise_tex", load("res://world_lab/noise.png"))
	m.set_shader_parameter("wide", wide)
	m.set_shader_parameter("run", run)
	m.set_shader_parameter("long", 1000.0 if closed else x)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	add_child(mi)
	return mi

func live(delta: float, own: bool) -> void:
	_t += delta
	visible = not own and skel.is_visible_in_tree()
	var hips: Vector3 = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hips"))).origin
	var want: Vector3 = hips - Vector3(0.0, 1.07, 0.0)
	if not _ready_once or _at.distance_to(want) > 4.0:
		_at = want
		_ring.position = Vector3(0.0, 2.24, -0.10)
		_ready_once = true
	_at = _at.lerp(want, 1.0 - exp(-delta * 9.0))
	var clip: String = str(player.current_animation) if player != null else ""
	var hard: bool = clip.begins_with("heavy") or clip.begins_with("kick") or clip.contains("cast") or clip.begins_with("air")
	_open = move_toward(_open, 1.0 if hard else 0.0, delta * (7.0 if hard else 2.0))
	var yaw: float = skel.global_basis.get_euler().y
	var chest: Vector3 = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Chest"))).origin
	var spine: Vector3 = (chest - hips).normalized()
	_up = _up.slerp((Vector3.UP if spine.y > 0.75 else spine.lerp(Vector3.UP, 0.35).normalized()), 1.0 - exp(-delta * 6.0)).normalized() # thrown to the ground it goes with him, a little late
	global_transform = Transform3D(Basis(Quaternion(Vector3.UP, _up)) * Basis(Vector3.UP, yaw), _at + Vector3(0.0, 1.07, 0.0) - _up * 1.07)
	var o: float = smoothstep(0.0, 1.0, _open)
	_coil.basis = Basis(Vector3.UP, sin(_t * 0.5) * 0.22 + o * 2.4).scaled(Vector3(1.0 + o * 0.7, 1.0 - o * 0.25, 1.0 + o * 0.7))
	_coil.position.y = 0.03 * sin(_t * 1.1)
	_ring.basis = Basis(Vector3(0.0, 0.0, 1.0), 0.36 + 0.05 * sin(_t * 0.8)) * Basis(Vector3(1.0, 0.0, 0.0), 0.42) * Basis(Vector3.UP, _t * TURN)
	var hand: Vector3 = to_local((skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_R"))).origin)
	var over: Vector3 = Vector3(hand.x * 0.75, maxf(hand.y + 0.30, 2.18), hand.z - 0.10) if hand.y > 1.45 else Vector3(0.0, 2.24, -0.10)
	_ring.position = _ring.position.lerp(over, 1.0 - exp(-delta * 5.0))
	for mi in [_coil, _ring]:
		(mi.material_override as ShaderMaterial).set_shader_parameter("power", 1.0 + 0.8 * o)
