extends Node3D

# A ring of stone one walks through into another world. What one sees in it is that world: its sky, its city, in its own colours, standing where it really stands, so the picture moves
# as if the ring were a window (gate.gdshader). A thin line of the same light goes up into the sky over it, so it is found from far away.
const Ink := preload("res://world_lab/ink_mesh.gd")
const R: float = 6.5              # the opening
const UP: float = 5.7             # its middle, over the ground
var world: Node3D = null
var to: String = ""               # the world on the other side
var goal: String = ""             # and where one arrives there (map.gd STARTS)
var front := Vector3.FORWARD      # out of the ring, toward those who come
var pane: MeshInstance3D = null
var glass: ShaderMaterial = null

static func define(world_of: Node3D) -> void: # its stone, once for each world
	var m := Ink.new()
	var far := Ink.new()
	for one in [[m, 48], [far, 16]]:
		var way: Array = []
		for i in range(int(one[1]) + 1):
			var a: float = TAU * float(i) / float(one[1])
			way.append(Vector3(cos(a), sin(a), 0) * (R + 0.55))
		(one[0] as Ink).sweep([Vector2(-0.6, -0.8), Vector2(-0.6, 0.8), Vector2(0.6, 0.8), Vector2(0.6, -0.8)], way, Vector3(0, 0, 1))
	for i in range(20): # blocks round it, every fifth a long one
		var a: float = TAU * (float(i) + 0.5) / 20.0
		var long: float = 2.6 if i % 5 == 0 else 1.1
		m.box(Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(cos(a), sin(a), 0) * (R + 1.1 + long * 0.5)), Vector3(long, 1.25, 1.9))
	for s: float in [-1.0, 1.0]:
		for k in range(3):
			m.box(Transform3D(Basis.IDENTITY, Vector3(s * (R + 1.6 + 0.8 * float(k)), -UP + 2.6 - 0.8 * float(k), 0)), Vector3(1.8, 6.4 - 1.6 * float(k), 3.0 - 0.4 * float(k)))
	far.box(Transform3D(Basis.IDENTITY, Vector3(-R - 2.0, -UP + 2.4, 0)), Vector3(3.0, 6.0, 2.6))
	far.box(Transform3D(Basis.IDENTITY, Vector3(R + 2.0, -UP + 2.4, 0)), Vector3(3.0, 6.0, 2.6))
	world_of.yard.define("gate", m, far, "big")

func _init(p_world: Node3D, row: Array, look: Dictionary) -> void:
	world = p_world
	to = row[2]
	goal = row[3]
	var at: Vector2 = row[0]
	var way: Vector2 = row[1]
	front = Vector3(way.x, 0, way.y).normalized()
	transform = Transform3D(Basis(Vector3.UP, atan2(front.x, front.z)), Vector3(at.x, world.field.at(at.x, at.y) + UP, at.y))
	world.yard.put("gate", transform)
	for s: float in [-1.0, 1.0]:
		world.bodies.append({"t": transform * Transform3D(Basis.IDENTITY, Vector3(s * (R + 1.0), 0, 0)), "box": Vector3(2.4, UP * 2.0, 1.8)})
	glass = ShaderMaterial.new() # not one of the world's own materials: it wears the colours of the other one
	glass.shader = preload("res://world_lab/gate.gdshader")
	glass.set_shader_parameter("noise_tex", preload("res://world_lab/noise.png"))
	for k in look:
		glass.set_shader_parameter(k, look[k])
	glass.set_shader_parameter("turn", atan2(front.x, front.z)) # whoever walks in looks along -z over there
	glass.set_shader_parameter("mid", transform.origin)
	pane = MeshInstance3D.new()
	pane.mesh = _pane()
	pane.material_override = glass
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.extra_cull_margin = 20.0
	add_child(pane)

func _pane() -> ArrayMesh:
	var v := PackedVector3Array([Vector3.ZERO])
	var uv := PackedVector2Array([Vector2.ZERO])
	var idx := PackedInt32Array()
	for i in range(49):
		var a: float = TAU * float(i) / 48.0
		v.append(Vector3(cos(a), sin(a), 0) * (R + 0.1))
		uv.append(Vector2(cos(a), sin(a)))
		if i > 0:
			idx.append_array([0, i, i + 1])
	for q: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1)]: # the line of light over it
		var k: int = v.size()
		for y in [R + 3.0, 240.0]:
			for s: float in [-0.45, 0.45]:
				v.append(q * s + Vector3.UP * y)
				uv.append(Vector2(s, 10.0 + y))
		idx.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func step(delta: float) -> void:
	_t += delta
	glass.set_shader_parameter("clock", _t)

var _t: float = 0.0

# Did somebody go through it between these two places?
func passed(was: Vector3, now: Vector3) -> bool:
	var a: Vector3 = to_local(was)
	var b: Vector3 = to_local(now)
	if a.z * b.z > 0.0 and absf(b.z) > 0.25 or absf(b.z) > 4.0 or absf(a.z) > 12.0:
		return false
	return Vector2(b.x, b.y).length() < R + 0.2
