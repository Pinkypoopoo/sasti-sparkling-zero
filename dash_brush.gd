extends MeshInstance3D

# The way of a dash as one drawn brush stroke: while the fighter himself is gone (Z-Vanish) ragged ink streaks run from where he stood to where
# he is, a few of them in his accent colour, and the tail catches up when he stops. One quad, redrawn twelve times a second, no particles.

const CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
uniform vec3 from_w = vec3(0.0);
uniform vec3 to_w = vec3(0.0);
uniform float high = 1.7;
uniform float seed = 0.0;
uniform float tail = 0.0; // 0 = whole, 1 = gone, from the start on
uniform float beam = 0.0; // 1 = one solid stroke with a white core (the way of a spell), 0 = streaks (a dash)
uniform vec3 ink : source_color = vec3(0.04, 0.035, 0.045);
uniform vec3 accent : source_color = vec3(0.9, 0.3, 0.15);
uniform vec3 pale : source_color = vec3(0.85, 0.8, 0.74);
varying vec2 v_p;
float h11(float n) {
	return fract(sin(n * 127.1 + seed * 3.7) * 43758.5453);
}
void vertex() {
	v_p = UV;
	vec3 axis = to_w - from_w;
	vec3 side = normalize(cross(axis + vec3(0.0001), CAMERA_POSITION_WORLD - mix(from_w, to_w, 0.5)));
	side = side.y < 0.0 ? -side : side;
	vec3 world = mix(from_w, to_w, UV.x) + side * (0.5 - UV.y) * high;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	if (beam > 0.5) {
		// White core, the spell's colour, an ink edge torn into points; thin at the hands, full behind the orb.
		float side = v_p.y > 0.5 ? 1.0 : 0.0;
		float off = abs(v_p.y - 0.5) * 2.0;
		float long_m = max(length(to_w - from_w), 0.1);
		float cell = v_p.x * long_m * 2.2;
		float jag = fract(cell + side * 0.5);
		float spike = h11(floor(cell + side * 0.5) + side * 31.0);
		float full = mix(0.30, 0.62, smoothstep(0.0, 0.6, v_p.x)) * (1.0 - tail * 0.6) * mix(1.0, clamp((v_p.x - tail * 0.8) / 0.45, 0.0, 1.0), step(0.001, tail));
		float edge = full * (1.0 + 0.55 * spike * (1.0 - jag));
		if (off > edge) {
			discard;
		}
		ALBEDO = GRADE_VIEW(off < full * 0.36 ? mix(accent, vec3(1.0), 0.85) : (off < full * 0.74 ? accent : ink));
	} else {
	// Streaks of uneven height; each begins and ends where it likes and thins toward the tail.
	float bend = v_p.y * 21.0 + sin(v_p.x * 5.0 + seed) * 0.45;
	float row = floor(bend);
	float r = h11(row);
	float begin = max(tail, r * 0.45) + tail * 0.3 * h11(row + 7.0);
	float finish = 1.0 - 0.10 * h11(row + 3.0);
	float along = clamp((v_p.x - begin) / max(finish - begin, 0.01), 0.0, 1.0);
	float body = 1.0 - pow(abs(v_p.y - 0.5) * 2.0, 3.0); // a figure's outline, not a bar
	float thick = (0.25 + 0.75 * h11(row + 11.0)) * smoothstep(0.0, 0.6, along) * body;
	if (v_p.x < begin || v_p.x > finish || abs(fract(bend) - 0.5) * 2.0 > thick) {
		discard;
	}
	float kind = h11(row + 5.0);
	if (length(VERTEX) < 1.6 + h11(row + 9.0) * 1.6) {
		discard; // nothing right at the lens
	}
	ALBEDO = GRADE_VIEW(kind > 0.90 ? accent : (kind > 0.85 ? pale : ink));
	}
}
"""
const LINGER_S: float = 0.18
const BEAM_LINGER_S: float = 0.30
const STEP_S: float = 0.0833

var left: float = 0.0
var _linger: float = LINGER_S
var running: bool = false
var _mat: ShaderMaterial = null
var _step: float = 0.0

func _init() -> void:
	name = "DashBrush"
	mesh = QuadMesh.new()
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = CODE
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	top_level = true
	visible = false

func begin(from: Vector3, accent: Color, as_beam: bool = false, high: float = 1.7) -> void:
	running = true
	left = BEAM_LINGER_S if as_beam else LINGER_S
	_linger = left
	visible = true
	_mat.set_shader_parameter("from_w", from)
	_mat.set_shader_parameter("to_w", from + Vector3(0.0, 0.0, 0.01))
	_mat.set_shader_parameter("accent", accent)
	_mat.set_shader_parameter("tail", 0.0)
	_mat.set_shader_parameter("beam", 1.0 if as_beam else 0.0)
	_mat.set_shader_parameter("high", high)
	_mat.set_shader_parameter("seed", randf() * 10.0)

func follow(delta: float, dashing: bool, at: Vector3) -> void:
	if not visible:
		return
	_step += delta
	if _step >= STEP_S:
		_step = 0.0
		_mat.set_shader_parameter("seed", randf() * 10.0)
	if running:
		_mat.set_shader_parameter("to_w", at)
	if dashing and running:
		return
	running = false
	left -= delta
	_mat.set_shader_parameter("tail", clampf(1.0 - left / _linger, 0.0, 1.0))
	visible = left > 0.0
