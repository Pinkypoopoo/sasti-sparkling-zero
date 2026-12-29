extends MeshInstance3D

# Hair as an animator draws it: besides the solid hair on his head there are loose locks, each one a flat brush shape that always shows the lens its broad
# side, so it is never seen edge on. Every lock is a mesh of its own on four soft joints. Some of them are "phantoms": they lie behind the head, darker, and
# give it depth and an outline that moves. What the locks look like depends on what he does (STYLES): short and still when he stands, long and swept back in
# a dash, wild when he strikes or is struck. Picture only, one draw.
const Card := preload("res://sprite_lab/card.gd")
const SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://grade.gdshaderinc"
uniform vec4 joint[56];             // four a lock: place in the world, w of the first = half width, w of the second = how dark (1 = phantom)
uniform vec4 lit : source_color = vec4(0.165, 0.129, 0.251, 1.0);
uniform vec4 dark : source_color = vec4(0.039, 0.027, 0.067, 1.0);
uniform vec4 sheen : source_color = vec4(0.40, 0.33, 0.56, 1.0);
uniform vec3 ink : source_color = vec3(0.012, 0.008, 0.016);
uniform float line = 0.0042;        // metres of ink along the edge
varying float v_half;
varying float v_far;
varying flat float v_lock;
void vertex() {
	int k = int(UV2.x + 0.5) * 4;
	float t = UV.x;
	float s = 1.0 - t;
	vec3 a = joint[k].xyz;
	vec3 b = joint[k + 1].xyz;
	vec3 c = joint[k + 2].xyz;
	vec3 d = joint[k + 3].xyz;
	vec3 at = s * s * s * a + 3.0 * s * s * t * b + 3.0 * s * t * t * c + t * t * t * d;
	vec3 along = normalize(3.0 * s * s * (b - a) + 6.0 * s * t * (c - b) + 3.0 * t * t * (d - c) + vec3(0.00001));
	vec3 side = normalize(cross(along, INV_VIEW_MATRIX[3].xyz - at) + vec3(0.00001));
	v_half = joint[k].w * (0.45 + 1.9 * t * s * (1.2 - 0.5 * t)) * pow(1.0 - t, 0.55) * 1.35;
	v_far = joint[k + 1].w;
	v_lock = UV2.x;
	VERTEX = at + side * UV.y * v_half; // the node stands at the origin of the world
	NORMAL = vec3(0.0, 1.0, 0.0);
	TANGENT = vec3(1.0, 0.0, 0.0);
//CARD
}
void fragment() {
	float y = UV.y;
	float edge = (1.0 - abs(y)) * v_half;                     // metres to the edge
	float px = max(fwidth(edge), 0.00001);
	float pen = clamp((max(line * (0.55 + 0.45 * step(0.0, y)), px * 1.1) - edge) / px + 0.5, 0.0, 1.0);
	float shade = step(-0.15 + 0.5 * UV.x + 0.12 * sin(UV.x * 17.0 + v_lock * 3.0), -y);   // the lower side lies in shadow, the border is brushed
	vec3 col = mix(lit.rgb, dark.rgb, max(shade, step(0.5, v_far)));
	float shine = step(abs(UV.x - 0.34 - 0.05 * sin(y * 9.0 + v_lock)), 0.045) * step(0.0, y - 0.05) * step(y, 0.75);
	col = mix(col, sheen.rgb, shine * step(v_far, 0.5));
	float vein = step(abs(y - 0.30 + 0.25 * UV.x), px / max(v_half, 0.0001) * 0.7) * step(0.12, UV.x) * step(UV.x, 0.62);
	col = mix(col, ink, max(pen, vein * step(v_far, 0.5)));
	ALBEDO = GRADE_VIEW(col);
}
"""
const N: int = 14
const STEPS: int = 9
# Where a lock grows and which way it points: [round the head in degrees (0 = front, + = his left), up from the ear line in degrees, length in metres,
# half width, phantom]. The head is an egg round (0, 1.685, -0.015) in the rest pose.
const LOCKS: Array = [
	[180.0, 62.0, 0.30, 0.038, 1.0], [150.0, 50.0, 0.29, 0.036, 1.0], [-150.0, 50.0, 0.29, 0.036, 1.0], [180.0, 34.0, 0.28, 0.036, 1.0], [128.0, 34.0, 0.24, 0.031, 1.0], [-128.0, 34.0, 0.24, 0.031, 1.0], [165.0, 14.0, 0.23, 0.028, 1.0], [-165.0, 14.0, 0.23, 0.028, 1.0],
	[165.0, 74.0, 0.25, 0.038, 0.0], [-160.0, 70.0, 0.25, 0.038, 0.0], [118.0, 60.0, 0.20, 0.031, 0.0], [-118.0, 60.0, 0.20, 0.031, 0.0], [34.0, 62.0, 0.12, 0.023, 0.0], [-28.0, 64.0, 0.13, 0.023, 0.0]]
# length, width, how much the locks stream away from where he goes, how wild, how fast they follow
const STYLES: Dictionary = {
	"stand": [1.0, 1.0, 0.02, 0.10, 62.0], "run": [1.12, 1.0, 0.035, 0.25, 48.0], "dash": [1.75, 0.9, 0.060, 0.15, 34.0],
	"strike": [1.25, 1.15, 0.040, 0.55, 40.0], "hurt": [1.35, 1.1, 0.050, 0.8, 34.0], "awake": [1.55, 1.25, 0.03, 1.0, 40.0]}
static var _shader: Shader = null
static var _mesh: ArrayMesh = null
var skel: Skeleton3D = null
var mat := ShaderMaterial.new()
var style: String = "stand"
var amount: float = 1.0               # one slider: 0 = none of it
var _now: Array = [1.0, 1.0, 0.02, 0.1, 60.0]
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _head: int = -1
var _rest := Basis.IDENTITY
var _was := Vector3.INF
var _way := Vector3.ZERO
var _t: float = 0.0

func setup(p_skel: Skeleton3D) -> void:
	name = "LooseLocks"
	skel = p_skel
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_head = skel.find_bone("Head")
	_rest = skel.get_bone_global_rest(_head).basis.orthonormalized().inverse()
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER.replace("//CARD", Card.BODY).replace("void vertex() {", Card.HEAD + "\nvoid vertex() {")
		_mesh = _strips()
	mat.shader = _shader
	mesh = _mesh
	material_override = mat
	_p.resize(N * 4)
	_v.resize(N * 4)

static func close() -> void:
	_shader = null
	_mesh = null

static func _strips() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(N):
		for i in range(STEPS):
			for c in [[0, -1], [1, -1], [1, 1], [0, -1], [1, 1], [0, 1]]:
				st.set_uv(Vector2(float(i + c[0]) / float(STEPS), c[1]))
				st.set_uv2(Vector2(k, 0.0))
				st.set_normal(Vector3.UP)
				st.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
				st.add_vertex(Vector3(float(i), float(c[1]), float(k)) * 0.01)
	return st.commit()

# clip = what he does now, fast = a dash, delta = seconds.
func follow(clip: String, fast: bool, delta: float) -> void:
	visible = amount > 0.01 and skel.is_visible_in_tree()
	if not visible:
		_was = Vector3.INF
		return
	style = "dash" if fast else ("run" if clip.begins_with("run") else ("hurt" if clip.begins_with("hurt") or clip.begins_with("thrown") or clip.begins_with("air") else \
		("stand" if clip.begins_with("idle") or clip.begins_with("guard") or clip.begins_with("walk") or clip.is_empty() or clip.begins_with("taunt") else "strike")))
	var want: Array = STYLES[style]
	for i in range(5): # the other hair is there at once, it goes back slowly
		_now[i] = lerpf(_now[i], want[i], 1.0 - exp(-delta * (30.0 if style != "stand" else 6.0)))
	var pose: Transform3D = skel.get_global_transform_interpolated() * skel.get_bone_global_pose(_head)
	var turn: Basis = pose.basis.orthonormalized() * _rest
	var big: float = skel.global_transform.basis.get_scale().x
	var mid: Vector3 = pose.origin + turn * Vector3(0.0, 0.0895, -0.015) * big
	var jump: bool = _was == Vector3.INF or _was.distance_to(mid) > 1.6
	_way = Vector3.ZERO if jump else _way.lerp((mid - _was) / maxf(delta, 0.001), 1.0 - exp(-delta * 18.0))
	_was = mid
	_t += delta
	var out := PackedVector4Array()
	out.resize(N * 4)
	var stream: Vector3 = (-_way * float(_now[2])).limit_length(0.55)
	for k in range(N):
		var l: Array = LOCKS[k]
		var a: float = deg_to_rad(l[0])
		var up: float = deg_to_rad(l[1])
		var from := Vector3(sin(a) * cos(up), sin(up), cos(a) * cos(up))
		var root: Vector3 = mid + turn * (from * Vector3(0.070, 0.086, 0.088)) * big
		var tip := (from * Vector3(0.9, 0.55, 0.75) + Vector3(0.0, 0.30, -0.75)).normalized() # everything is combed back
		if absf(float(l[0])) < 90.0:
			tip = (from + Vector3(0.0, 0.35, -0.45)).normalized()
		var long: float = float(l[2]) * float(_now[0]) * big
		var out_k: int = k * 4
		_p[out_k] = root
		for j in range(1, 4):
			var u: float = float(j) / 3.0
			var wind := Vector3(sin(_t * 2.1 + k * 1.7 + u * 2.0), sin(_t * 1.7 + k * 2.3 + u * 1.4) * 0.7, cos(_t * 1.9 + k * 1.1 + u * 1.8)) * 0.030 * u
			var wild: Vector3 = Vector3(sin(k * 12.9), sin(k * 7.7 + 1.0), sin(k * 4.3 + 2.0)) * 0.10 * float(_now[3]) * u
			var bend: Vector3 = turn * (Vector3.UP * 0.18 * u * (1.0 - u) - Vector3.UP * 0.05 * u * u) * long
			var goal: Vector3 = root + turn * (tip + wild) * long * u + bend + wind * (1.0 + float(_now[3]) * 2.0) + stream * u * u
			var i: int = out_k + j
			if jump:
				_p[i] = goal
				_v[i] = Vector3.ZERO
			else:
				var stiff: float = float(_now[4]) * (1.35 - 0.5 * u) # an exact spring, so that a long picture does not blow it up
				var damp: float = exp(-delta * stiff * 0.42)
				_v[i] = (_v[i] + (goal - _p[i]) * stiff * stiff * 0.5 * delta) * damp
				_v[i] = _v[i].limit_length(60.0)
				_p[i] += _v[i] * delta
				var off: Vector3 = _p[i] - goal
				if off.length() > 0.35 * long + 0.10:
					_p[i] = goal + off.normalized() * (0.35 * long + 0.10)
			out[i] = Vector4(_p[i].x, _p[i].y, _p[i].z, l[4] if j == 1 else 0.0)
		out[out_k] = Vector4(root.x, root.y, root.z, float(l[3]) * float(_now[1]) * big * minf(amount * 2.0, 1.0))
	mat.set_shader_parameter("joint", out)
