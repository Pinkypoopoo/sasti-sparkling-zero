extends Node3D

# Water that is thrown up, from somebody who jumps in to a dragon that breaks through: crowns (splash.gdshader) and single drops (drop.gdshader), a fixed number of
# each that is used again and again. Everything moves in the shaders; here only begins something.
const CROWNS: int = 26
const DROPS: int = 260
var world: Node3D = null
var _crowns: MultiMesh
var _drops: MultiMesh
var _next: int = 0
var _next_drop: int = 0
var _rng := RandomNumberGenerator.new()
var _busy: float = 0.0
var _nodes: Array[MultiMeshInstance3D] = []

func _ready() -> void:
	_rng.seed = 23
	_crowns = _pool(_ring(44 if world.phone else 72, 5), "splash", CROWNS)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_drops = _pool(q, "drop", DROPS)

func _pool(mesh: Mesh, shader: String, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in range(n):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -90, 0)))
		mm.set_instance_custom_data(i, Color(-1000.0, 0.01, 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = world.mat(shader, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-900, -100, -900), Vector3(1800, 300, 1800))
	add_child(mi)
	_nodes.append(mi)
	return mm

func _ring(n: int, rows: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in range(rows + 1):
		for i in range(n + 1):
			v.append(Vector3(float(i), float(j), 0.0))
			uv.append(Vector2(float(i) / float(n), pow(float(j) / float(rows), 0.8)))
			if i < n and j < rows:
				var k: int = j * (n + 1) + i
				idx.append_array([k, k + 1, k + n + 1, k + 1, k + n + 2, k + n + 1])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func crown(at: Vector3, wide: float, high: float, life: float, lean: float = 0.45, delay: float = 0.0) -> void:
	_crowns.set_instance_transform(_next, Transform3D(Basis.IDENTITY, at))
	_crowns.set_instance_color(_next, Color(lean, 0.0, 0.0, _rng.randf()))
	_crowns.set_instance_custom_data(_next, Color(world.clock + delay, life, wide, high))
	_next = (_next + 1) % CROWNS
	_busy = maxf(_busy, life + delay)

func drop(at: Vector3, vel: Vector3, size: float, life: float, delay: float = 0.0) -> void:
	var c: Vector3 = vel.limit_length(29.0) / 60.0 + Vector3.ONE * 0.5
	_drops.set_instance_transform(_next_drop, Transform3D(Basis.IDENTITY, at))
	_drops.set_instance_color(_next_drop, Color(c.x, c.y, c.z, 1.0))
	_drops.set_instance_custom_data(_next_drop, Color(world.clock + delay, life, size, _rng.randf()))
	_next_drop = (_next_drop + 1) % DROPS
	_busy = maxf(_busy, life + delay)

# strength 0.3 = a foot, 1 = a heavy blow, 6 = something as big as a house
func burst(at: Vector3, strength: float, way: Vector3 = Vector3.ZERO) -> void:
	var wide: float = 0.55 + 0.85 * strength
	var high: float = 1.0 + 2.6 * strength
	var life: float = 0.55 + 0.28 * sqrt(strength) * 1.6
	var top := Vector3(at.x, maxf(at.y, 0.0), at.z)
	crown(top, wide, high, life, 0.5)
	if strength > 0.7:
		crown(top, wide * 0.55, high * 1.5, life * 1.1, 0.12, 0.04)
	for i in range(clampi(int(8.0 + 14.0 * strength), 8, 60)):
		var a: float = _rng.randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a))
		var up: float = sqrt(2.0 * 9.8 * high) * _rng.randf_range(0.55, 1.15)
		drop(top + o * wide * _rng.randf_range(0.3, 0.9), o * up * _rng.randf_range(0.15, 0.55) + Vector3.UP * up + way * 0.2, _rng.randf_range(0.05, 0.13) * (0.7 + 0.8 * sqrt(strength)), up / 4.9, _rng.randf() * 0.08)

func step(delta: float) -> void:
	_busy -= delta
	for n in _nodes:
		n.visible = _busy > 0.0 and not world.drawn_over
