extends Node3D

# Reference look: one or two hard-edged light shafts falling from wall windows to the floor. Everything is
# plain unshaded geometry (an emissive window quad, a cylindrical-billboard shaft, a bright pool on the floor):
# no post-processing, no particles, no volumetrics. Strength is the Tab 8 slider "ref_shaft_strength".
# The windows sit on the arena wall on the side the sun comes from, so the shaft direction matches the key light.

const SHAFT_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
#include "res://grade.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.75);
uniform float strength = 0.5;
uniform float half_width = 1.4;
uniform float shaft_len = 10.0;
uniform vec3 axis_w = vec3(0.0, -1.0, 0.0); // from the window down to the floor
varying float v_t;
varying float v_s;
void vertex() {
	// UV.y runs window (0) to floor (1), UV.x across (-1..1). Cylindrical billboard around the shaft axis.
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 axis = normalize(axis_w);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - origin);
	vec3 side = normalize(cross(axis, to_cam) + vec3(0.00001, 0.0, 0.0));
	vec3 world = origin + axis * (UV.y * shaft_len) + side * (UV.x * half_width * mix(0.55, 1.0, UV.y));
	v_t = UV.y;
	v_s = UV.x;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}
void fragment() {
	// Hard painted edge, two brightness steps along the length, never a soft gradient.
	float edge = step(abs(v_s), 0.96);
	float lit = mix(1.0, 0.45, step(0.55, v_t)) * (1.0 - step(0.97, v_t));
	ALBEDO = grade_glow(tint * strength * lit * edge * 0.55);
}
"""

const FLAT_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
#include "res://grade.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.75);
uniform float strength = 0.5;
void fragment() {
	ALBEDO = grade_glow(tint * strength);
}
"""

const WINDOW_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.85);
void fragment() {
	// An arched window: a hard-edged bright cut-out in the wall.
	vec2 p = UV * 2.0 - 1.0;
	float arch = step(p.y, 0.45) * step(abs(p.x), 0.9) + step(length(vec2(p.x, (p.y - 0.45) * 0.8)), 0.9) * step(0.45, p.y);
	if (arch < 0.5) {
		discard;
	}
	ALBEDO = grade_glow(tint * 1.4);
}
"""

const WINDOW_SIZE: Vector2 = Vector2(2.2, 5.5)
const SLAB_RADIUS: float = 52.0
const SLAB_SIZE: Vector3 = Vector3(26.0, 17.0, 1.6)
const MAX_SHAFTS: int = 2

var _shader: Shader = null
var _flat: Shader = null
var _window: Shader = null
var _items: Array = [] # per shaft: {window, shaft, pool, shaft_mat, pool_mat}
var _slab: MeshInstance3D = null

func _ready() -> void:
	# A shaft is scenery: it casts and receives nothing.
	_ensure(MAX_SHAFTS)

func _ensure(count: int) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHAFT_CODE
		_flat = Shader.new()
		_flat.code = FLAT_CODE
		_window = Shader.new()
		_window.code = WINDOW_CODE
	if _slab == null:
		# A dark stone slab the windows are cut into: the arena itself is open sky, so the light needs a wall to fall through.
		_slab = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = SLAB_SIZE
		_slab.mesh = box
		var slab_mat: ShaderMaterial = ShaderMaterial.new()
		slab_mat.shader = _flat_dark()
		_slab.material_override = slab_mat
		_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_slab)
	while _items.size() < count:
		var item: Dictionary = {}
		var shaft_mat: ShaderMaterial = ShaderMaterial.new()
		shaft_mat.shader = _shader
		var pool_mat: ShaderMaterial = ShaderMaterial.new()
		pool_mat.shader = _flat
		var window_mat: ShaderMaterial = ShaderMaterial.new()
		window_mat.shader = _window
		var shaft: MeshInstance3D = MeshInstance3D.new()
		shaft.mesh = _ribbon()
		shaft.material_override = shaft_mat
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.extra_cull_margin = 60.0
		add_child(shaft)
		var pool: MeshInstance3D = MeshInstance3D.new()
		var quad: QuadMesh = QuadMesh.new()
		quad.orientation = PlaneMesh.FACE_Y
		quad.size = Vector2(1.0, 1.0)
		pool.mesh = quad
		pool.material_override = pool_mat
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pool)
		var window: MeshInstance3D = MeshInstance3D.new()
		var wq: QuadMesh = QuadMesh.new()
		wq.size = WINDOW_SIZE
		window.mesh = wq
		window.material_override = window_mat
		window.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(window)
		item["shaft"] = shaft
		item["pool"] = pool
		item["window"] = window
		item["shaft_mat"] = shaft_mat
		item["pool_mat"] = pool_mat
		_items.append(item)

func _flat_dark() -> Shader:
	var sh: Shader = Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded;
#include "res://grade.gdshaderinc"
void fragment() {
	// Dark stone: one flat tone with a few hard horizontal courses.
	float course = step(0.5, fract(UV.y * 14.0 + floor(UV.x * 7.0) * 0.5));
	ALBEDO = GRADE_VIEW(pow(vec3(0.075 + course * 0.02, 0.07 + course * 0.02, 0.09 + course * 0.02), vec3(2.2)) * npr_ref2.x * 2.4);
}
"""
	return sh

# A flat strip: 2 columns x 2 rows of vertices, UV.x across (-1..1), UV.y along (0..1). The vertex shader places it.
func _ribbon() -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var uvs: PackedVector2Array = PackedVector2Array([Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)])
	var idx: PackedInt32Array = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-60.0, -60.0, -60.0), Vector3(120.0, 120.0, 120.0))
	return mesh

# to_sun: unit vector toward the sun. radius: the arena wall. strength 0 hides everything.
func place(to_sun: Vector3, radius: float, tint: Color, strength: float, count: int = MAX_SHAFTS) -> void:
	_ensure(MAX_SHAFTS)
	var flat: Vector3 = Vector3(to_sun.x, 0.0, to_sun.z)
	if flat.length() < 0.01:
		flat = Vector3(0.0, 0.0, 1.0)
	flat = flat.normalized()
	var side: Vector3 = Vector3(-flat.z, 0.0, flat.x)
	var down: Vector3 = -to_sun.normalized()
	var drop: float = maxf(absf(down.y), 0.2)
	var window_y: float = 6.2
	var wall_r: float = minf(radius - 4.0, SLAB_RADIUS)
	_slab.visible = strength > 0.001
	_slab.global_position = Vector3(flat.x * (wall_r + 0.9), SLAB_SIZE.y * 0.5, flat.z * (wall_r + 0.9))
	_slab.look_at(Vector3(0.0, SLAB_SIZE.y * 0.5, 0.0), Vector3.UP)
	for i in range(_items.size()):
		var item: Dictionary = _items[i]
		var on: bool = strength > 0.001 and i < count
		(item["shaft"] as Node3D).visible = on
		(item["pool"] as Node3D).visible = on
		(item["window"] as Node3D).visible = on
		if not on:
			continue
		var lateral: float = (float(i) - 0.5 * float(count - 1)) * 6.0
		var wall_point: Vector3 = flat * (wall_r - 0.0) + side * lateral
		var window: Node3D = item["window"]
		window.global_position = Vector3(wall_point.x, window_y, wall_point.z)
		window.look_at(Vector3(0.0, window_y, 0.0), Vector3.UP)
		var length: float = window_y / drop
		var shaft: Node3D = item["shaft"]
		shaft.global_position = Vector3(wall_point.x, window_y, wall_point.z) - flat * 0.7
		var mat: ShaderMaterial = item["shaft_mat"]
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("strength", strength)
		mat.set_shader_parameter("axis_w", down)
		mat.set_shader_parameter("shaft_len", length)
		mat.set_shader_parameter("half_width", WINDOW_SIZE.x * 0.5)
		var pool: Node3D = item["pool"]
		var land: Vector3 = Vector3(wall_point.x, 0.03, wall_point.z) + down * length - flat * 0.7
		land.y = 0.03
		pool.global_position = land
		pool.rotation = Vector3(0.0, atan2(flat.x, flat.z), 0.0)
		pool.scale = Vector3(WINDOW_SIZE.x * 1.1, 1.0, WINDOW_SIZE.x * 1.1 / maxf(drop, 0.3))
		(item["pool_mat"] as ShaderMaterial).set_shader_parameter("tint", tint)
		(item["pool_mat"] as ShaderMaterial).set_shader_parameter("strength", strength * 0.45)
