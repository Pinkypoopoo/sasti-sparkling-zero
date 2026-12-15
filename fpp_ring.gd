extends Node3D

# The proximity camera's two circles on the floor around the player: inside the
# bold one the view turns first person, past the faint one it turns back. One
# mesh, one draw, crimson while the opponent is inside.

const SEGMENTS: int = 72
const FLOOR_LIFT: float = 0.04
const INK := Color(0.035, 0.022, 0.05)
# A bone lip beside the ink, or the line vanishes on the dark floors.
const BONE := Color(0.94, 0.91, 0.84)
const SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float hot = 0.0;
uniform vec4 hot_color : source_color = vec4(0.9, 0.07, 0.15, 1.0);
#include "res://grade.gdshaderinc"

void fragment() {
	ALBEDO = grade_apply(mix(COLOR.rgb, hot_color.rgb, hot));
	ALPHA = COLOR.a;
}
"""

var player: CharacterBody3D = null
var mesh_node: MeshInstance3D = null
var material: ShaderMaterial = null
var built_enter: float = 0.0
var built_exit: float = 0.0
var hot: bool = false
var _ground: float = 0.0

func _ready() -> void:
	top_level = true
	# Placed from the player's interpolated position every frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	material = ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = SHADER
	mesh_node = MeshInstance3D.new()
	mesh_node.material_override = material
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_node)

func _physics_process(_delta: float) -> void:
	if player == null or not visible:
		return
	var from: Vector3 = player.global_position
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.6, from + Vector3.DOWN * 30.0)
	query.exclude = [player.get_rid()]
	query.collide_with_areas = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	_ground = float((hit["position"] as Vector3).y) if not hit.is_empty() else 0.0

func _process(_delta: float) -> void:
	if player == null:
		return
	var enter: float = player.fpp_enter_radius()
	var leave: float = player.fpp_exit_radius()
	var data: Node = player.data_store
	visible = data != null and data.tuning_bool("cam_show_fpp_ring", true) \
		and not data.tuning_bool("trailer_minimal_hud", false) and not player.p5_camera_override
	if not visible:
		return
	if not is_equal_approx(enter, built_enter) or not is_equal_approx(leave, built_exit):
		_build(enter, leave)
	var at: Vector3 = player.get_global_transform_interpolated().origin
	global_position = Vector3(at.x, _ground + FLOOR_LIFT, at.z)
	var inside: bool = player.rival_inside_ring()
	if inside != hot:
		hot = inside
		material.set_shader_parameter("hot", 1.0 if hot else 0.0)

func _build(enter: float, leave: float) -> void:
	built_enter = enter
	built_exit = leave
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	_band(verts, colors, indices, enter - 0.05, enter + 0.05, Color(INK, 0.85))
	_band(verts, colors, indices, enter + 0.05, enter + 0.08, Color(BONE, 0.7))
	_band(verts, colors, indices, leave - 0.025, leave + 0.025, Color(INK, 0.35))
	_band(verts, colors, indices, leave + 0.025, leave + 0.045, Color(BONE, 0.28))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_node.mesh = mesh

func _band(verts: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array, inner: float, outer: float, color: Color) -> void:
	var first: int = verts.size()
	for i in range(SEGMENTS):
		var dir := Vector3(cos(TAU * float(i) / SEGMENTS), 0.0, sin(TAU * float(i) / SEGMENTS))
		verts.append(dir * inner)
		verts.append(dir * outer)
		colors.append(color)
		colors.append(color)
		var a: int = first + i * 2
		var b: int = first + ((i + 1) % SEGMENTS) * 2
		indices.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
