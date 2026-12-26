extends MeshInstance3D

# The stroke a fist leaves behind it when it lands (target_body.gd): one brush mark through its last three drawings, white inside, his colour round it, ink
# at the rim, torn at the tail. It stands for two drawings, the second one thinner, and is gone.
const SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://grade.gdshaderinc"
uniform vec4 accent : source_color = vec4(1.0, 0.28, 0.12, 1.0);
uniform float thin = 0.0;
uniform float seed = 0.0;
float h1(float n) { return fract(sin(n * 78.233 + seed) * 43758.5453); }
void fragment() {
	float u = UV.x;
	float y = UV.y * 2.0 - 1.0;
	float body = pow(clamp(u, 0.0, 1.0), 0.75) * smoothstep(1.0, 0.93, u) * (1.0 - 0.55 * thin);
	float hair = floor((y + 1.0) * 6.0);
	float torn = 0.10 + 0.62 * h1(hair) + 0.25 * thin;                     // every bristle starts somewhere else
	if (abs(y) > body || u < torn * (1.0 - abs(y) * 0.2)) { discard; }
	if (thin > 0.5 && h1(hair + floor(u * 9.0) * 3.1) > 0.62) { discard; }
	float r = abs(y) / max(body, 0.001);
	vec3 c = r < 0.34 ? vec3(1.5, 1.42, 1.28) : (r < 0.74 ? accent.rgb * 1.6 : vec3(0.004, 0.003, 0.004));
	ALBEDO = GRADE_VIEW(c);
}
"""
const DRAW: float = 1.0 / 24.0
static var _shader: Shader = null
var life: float = 0.0
var count: int = 0
var _mesh := ImmediateMesh.new()
var _mat := ShaderMaterial.new()

func _init() -> void:
	name = "TargetSmear"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_mat.shader = _shader
	mesh = _mesh
	material_override = _mat
	visible = false

static func sample() -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var out := MeshInstance3D.new()
	var tri := ImmediateMesh.new()
	tri.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in range(4):
		tri.surface_set_uv(Vector2(k & 1, k >> 1))
		tri.surface_add_vertex(Vector3(k & 1, k >> 1, 0.0))
	tri.surface_end()
	out.mesh = tri
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	out.material_override = mat
	return out

# a, b, c: where the fist was two drawings ago, one ago and now; back = the shoulder, away from it the stroke bulges.
func draw_stroke(a: Vector3, b: Vector3, c: Vector3, back: Vector3, width: float, colour: Color) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or a.distance_to(b) + b.distance_to(c) < 0.25:
		return
	global_transform = Transform3D.IDENTITY
	var bend: Vector3 = b * 2.0 - (a + c) * 0.5 # through b in the middle
	bend += (b - back).normalized() * 0.10
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n: int = 14
	var before: Vector3 = a
	for i in range(n + 1):
		var t: float = float(i) / float(n)
		var p: Vector3 = a.lerp(bend, t).lerp(bend.lerp(c, t), t)
		var along: Vector3 = (p - before) if i > 0 else (bend - a)
		before = p
		var eye: Vector3 = cam.global_position - p
		var side: Vector3 = along.cross(eye)
		side = side.normalized() if side.length_squared() > 1.0e-10 else Vector3.UP
		var half: float = width * clampf(eye.length() / 1.2, 0.3, 1.0) # close before the lens it stays a stroke, not a wall
		_mesh.surface_set_uv(Vector2(t, 0.0))
		_mesh.surface_add_vertex(p + side * half)
		_mesh.surface_set_uv(Vector2(t, 1.0))
		_mesh.surface_add_vertex(p - side * half)
	_mesh.surface_end()
	count += 1
	_mat.set_shader_parameter("accent", colour)
	_mat.set_shader_parameter("seed", float(count) * 1.7)
	_mat.set_shader_parameter("thin", 0.0)
	life = DRAW * 2.6
	visible = true

func _process(delta: float) -> void:
	if not visible:
		return
	life -= delta
	_mat.set_shader_parameter("thin", 1.0 if life < DRAW * 1.2 else 0.0)
	if life <= 0.0:
		visible = false
