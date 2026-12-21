extends Node3D

# A5 environment layers, all pooled MultiMeshes (one draw call each), no particles, no post-processing:
#   motes  = floating dust / ash / embers (billboard dots, wind sway, wrap around the player)
#   debris = foreground chunks drifting close to the camera (flat dark silhouettes)
# Everything is positioned in the vertex shader from TIME (no CPU per instance); the only per-frame work is
# one `center` uniform. Sliders (Tab 8, VISUALS): a5_motes, a5_mote_count, a5_wind, a5_debris.

const MOTE_MAX: int = 160
const DEBRIS_MAX: int = 28
const VOLUME: Vector3 = Vector3(26.0, 9.0, 26.0)

const MOTE_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
uniform vec3 center = vec3(0.0);
uniform vec3 volume = vec3(26.0, 9.0, 26.0);
uniform vec3 wind = vec3(0.6, 0.15, 0.2);
uniform vec3 tint : source_color = vec3(1.0, 0.7, 0.4);
uniform float strength = 0.7;
uniform float size = 0.07;
varying float v_flick;
float h11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float id = base.x * 13.7 + base.z * 7.3 + base.y * 3.1;
	float rise = 0.18 + 0.25 * h11(id);
	vec3 drift = vec3(sin(TIME * 0.7 + id) * 0.35, rise * TIME, cos(TIME * 0.6 + id * 1.7) * 0.35) + wind * TIME;
	vec3 rel = base + drift;
	rel = mod(rel + volume * 0.5, volume) - volume * 0.5;
	// Fade at the wrap edges so nothing pops.
	vec3 edge = abs(rel) / (volume * 0.5);
	v_flick = (1.0 - smoothstep(0.82, 1.0, max(max(edge.x, edge.y), edge.z))) * (0.55 + 0.45 * step(0.5, fract(TIME * 6.0 + id)));
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = center + rel + (right * VERTEX.x + up * VERTEX.y) * size * (0.6 + h11(id + 3.0));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}
void fragment() {
	// Hard round dot, never a soft sprite.
	float dot_mask = step(length(UV - vec2(0.5)), 0.5);
	ALBEDO = grade_glow(tint * strength * v_flick);
	ALPHA = dot_mask;
}
"""

const DEBRIS_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
uniform vec3 center = vec3(0.0);
uniform vec3 volume = vec3(26.0, 9.0, 26.0);
uniform vec3 wind = vec3(0.6, 0.15, 0.2);
uniform vec3 ink : source_color = vec3(0.05, 0.04, 0.05);
uniform vec3 accent : source_color = vec3(0.9, 0.6, 0.3);
varying float v_top;
float h11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float id = base.x * 11.3 + base.z * 5.7 + base.y * 2.3;
	vec3 axis = normalize(vec3(h11(id) - 0.5, h11(id + 1.0) - 0.5, h11(id + 2.0) - 0.5) + vec3(0.001));
	float ang = TIME * (0.15 + 0.3 * h11(id + 4.0)) + id;
	float c = cos(ang);
	float s = sin(ang);
	vec3 v = VERTEX * (0.5 + 1.4 * h11(id + 5.0));
	vec3 n = NORMAL;
	vec3 rv = v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
	vec3 rn = n * c + cross(axis, n) * s + axis * dot(axis, n) * (1.0 - c);
	vec3 rel = base + vec3(sin(TIME * 0.2 + id), TIME * 0.05 + sin(TIME * 0.3 + id * 2.0) * 0.4, cos(TIME * 0.25 + id)) * 0.6 + wind * TIME * 0.35;
	rel = mod(rel + volume * 0.5, volume) - volume * 0.5;
	v_top = step(0.55, rn.y);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(center + rel + rv, 1.0);
}
void fragment() {
	// Flat black silhouette with one accent-lit top face: a painted foreground layer.
	ALBEDO = GRADE_VIEW(mix(ink, accent * 0.5, v_top * 0.35));
}
"""

var studio: Node = null
var player: Node = null
var motes: MultiMeshInstance3D = null
var debris: MultiMeshInstance3D = null
var _mote_mat: ShaderMaterial = null
var _debris_mat: ShaderMaterial = null
var _clock: float = 0.0
var look_data: Dictionary = {}

func setup(p_studio: Node, p_player: Node) -> void:
	name = "A5Fx"
	studio = p_studio
	player = p_player
	motes = _build(MOTE_MAX, QuadMesh.new(), MOTE_CODE)
	motes.name = "A5Motes"
	_mote_mat = motes.material_override as ShaderMaterial
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.32, 0.4)
	debris = _build(DEBRIS_MAX, box, DEBRIS_CODE)
	debris.name = "A5Debris"
	_debris_mat = debris.material_override as ShaderMaterial

func _build(count: int, mesh: Mesh, code: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150 + count
	for i in range(count):
		var p := Vector3(rng.randf_range(-0.5, 0.5) * VOLUME.x, rng.randf_range(-0.2, 0.9) * VOLUME.y, rng.randf_range(-0.5, 0.5) * VOLUME.z)
		mm.set_instance_transform(i, Transform3D(Basis(), p))
	mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.extra_cull_margin = 16384.0
	add_child(inst)
	return inst

func _ds() -> Object:
	return player.data_store if player != null else null

# Colours follow the arena look: embers take the rim colour, debris the outline ink with an accent-lit top.
func apply_look(data: Dictionary) -> void:
	look_data = data
	var rim: Color = Color("#f2d18c")
	var ink: Color = Color("#0d0a0c")
	if data.has("rim_color"):
		rim = Color(str(data["rim_color"]))
	if data.has("outline_color"):
		ink = Color(str(data["outline_color"]))
	if _mote_mat != null:
		_mote_mat.set_shader_parameter("tint", rim)
	if _debris_mat != null:
		_debris_mat.set_shader_parameter("ink", ink.darkened(0.35))
		_debris_mat.set_shader_parameter("accent", rim)

# The counts the sliders ask for, scaled down on the weak tiers (0 LOW ... 3 ULTRA). Pure, for the gate.
static func mote_count(density: float, max_count: float, tier: int) -> int:
	var tier_scale: float = [0.45, 0.75, 1.0, 1.0][clampi(tier, 0, 3)]
	return clampi(int(roundf(clampf(density, 0.0, 1.0) * clampf(max_count, 0.0, float(MOTE_MAX)) * tier_scale)), 0, MOTE_MAX)

static func debris_count(density: float, tier: int) -> int:
	var tier_scale: float = [0.4, 0.7, 1.0, 1.0][clampi(tier, 0, 3)]
	return clampi(int(roundf(clampf(density, 0.0, 1.0) * float(DEBRIS_MAX) * tier_scale)), 0, DEBRIS_MAX)

func _process(delta: float) -> void:
	var ds: Object = _ds()
	if ds == null or motes == null:
		return
	var center: Vector3 = player.global_position
	_mote_mat.set_shader_parameter("center", center)
	_debris_mat.set_shader_parameter("center", center)
	_clock += delta
	if _clock < 0.25:
		return
	_clock = 0.0
	var tier: int = int(ds.quality_tier_index())
	var m_count: int = mote_count(ds.tuning_get("a5_motes", 0.8), ds.tuning_get("a5_mote_count", 110.0), tier)
	var d_count: int = debris_count(ds.tuning_get("a5_debris", 0.6), tier)
	motes.multimesh.visible_instance_count = m_count
	debris.multimesh.visible_instance_count = d_count
	motes.visible = m_count > 0
	debris.visible = d_count > 0
	var wind: float = ds.tuning_get("a5_wind", 1.0)
	var wind_vec: Vector3 = Vector3(0.6, 0.12, 0.25) * wind
	_mote_mat.set_shader_parameter("wind", wind_vec)
	_debris_mat.set_shader_parameter("wind", wind_vec)
	_mote_mat.set_shader_parameter("strength", ds.tuning_get("a5_mote_glow", 0.7))
