extends MeshInstance3D

# Hair as an animator draws it: besides the solid hair on his head there are loose locks, each one a flat brush shape that always shows the lens its broad
# side, so it is never seen edge on. Every lock is a mesh of its own on four soft joints. Some of them are "phantoms": they lie behind the head, darker, and
# give it depth and an outline that moves. What the locks look like depends on what he does (STYLES): short and still when he stands, long and swept back in
# a dash, wild when he strikes or is struck. Picture only, one draw.
# "Drawn" (drawn > 0): ALL his hair is made of such tufts, and the solid hair is pressed flat onto the skull (CAP) as the dark ground between them. Every tuft
# is laid out anew for the angle he is seen from: an illustrator never draws a spike that points straight at you or away from you, he lets it lie in the
# paper. So the part of a tuft's way that runs along the line of sight is taken out (LIE) and its length is kept: from the front the hair fans out like a
# crown, from the side it sweeps back, and in between one drawing bends into the other.
const Card := preload("res://sprite_lab/card.gd")
const Fit := preload("res://sprite_lab/fit.gd")
const SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://grade.gdshaderinc"
uniform vec4 joint[156];            // four a lock: place in the world; w = half width, how dark (1 = phantom), how far towards the lens, sheen
uniform vec4 lit : source_color = vec4(0.165, 0.129, 0.251, 1.0);
uniform vec4 dark : source_color = vec4(0.039, 0.027, 0.067, 1.0);
uniform vec4 sheen : source_color = vec4(0.40, 0.33, 0.56, 1.0);
uniform vec3 ink : source_color = vec3(0.012, 0.008, 0.016);
uniform vec4 hem : source_color = vec4(0.9, 0.05, 0.02, 1.0);
uniform float tail = 0.0;           // 1 = the coat: torn at the end, with its red lining
uniform float full = 0.0;           // 1 = all his hair: broad at the root, so that it closes to one mass
uniform float line = 0.0042;        // metres of ink along the edge
varying float v_half;
varying float v_far;
varying float v_shine;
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
	v_half = joint[k].w * (full > 0.5 ? (tail > 0.5 ? 0.55 + 0.75 * t : mix(0.42, 1.0, smoothstep(0.0, 0.20, t)) * (0.85 + 1.35 * t * s) * pow(s, 0.88) * 1.22) : (0.45 + 1.9 * t * s * (1.2 - 0.5 * t)) * pow(s, 0.55) * 1.35);
	v_far = joint[k + 1].w;
	v_lock = UV2.x;
	v_shine = joint[k + 3].w;
	VERTEX = at + side * UV.y * v_half + normalize(INV_VIEW_MATRIX[3].xyz - at) * joint[k + 2].w; // the node stands at the origin of the world
	NORMAL = vec3(0.0, 1.0, 0.0);
	TANGENT = vec3(1.0, 0.0, 0.0);
//CARD
}
void fragment() {
	float y = UV.y;
	float edge = (1.0 - abs(y)) * v_half;                     // metres to the edge
	float px = max(fwidth(edge), 0.00001);
	float torn = 0.30 * abs(fract(y * 1.5 + v_lock * 0.37) - 0.5) + 0.12 * abs(fract(y * 4.0 + v_lock * 0.61) - 0.5); // the same long teeth as the hem of his coat
	if (tail > 0.5 && UV.x > 0.80 + torn) { discard; }
	float pen = clamp((max(line * (0.55 + 0.45 * step(0.0, y)), px * 1.1) - edge) / px + 0.5, 0.0, 1.0);
	float shade = step(mix(-0.15, 0.08, full) + 0.5 * UV.x + 0.12 * sin(UV.x * 17.0 + v_lock * 3.0), -y);   // the lower side lies in shadow, the border is brushed
	vec3 col = mix(lit.rgb, dark.rgb, max(shade, step(0.5, v_far)));
	float shine = step(abs(UV.x - 0.34 - 0.05 * sin(y * 9.0 + v_lock)), 0.045) * step(0.0, y - 0.05) * step(y, 0.75);
	col = mix(col, sheen.rgb, shine * v_shine * step(v_far, 0.5));
	col = mix(col, hem.rgb * mix(1.0, 0.4, step(0.5, v_far)), tail * step(0.66 + torn * 0.8, UV.x));
	float vein = step(abs(y - 0.30 + 0.25 * UV.x), px / max(v_half, 0.0001) * 0.7) * step(0.12, UV.x) * step(UV.x, 0.62);
	col = mix(col, ink, max(pen, vein * step(v_far, 0.5) * step(mix(-1.0, 0.9, full), v_shine)));
	ALBEDO = GRADE_VIEW(col);
}
"""
const STEPS: int = 16
# Where a lock grows and which way it points: [round the head in degrees (0 = front, + = his left), up from the ear line in degrees, length in metres,
# half width, phantom]. The head is an egg round (0, 1.685, -0.015) in the rest pose.
const LOCKS: Array = [
	[180.0, 62.0, 0.30, 0.038, 1.0], [150.0, 50.0, 0.29, 0.036, 1.0], [-150.0, 50.0, 0.29, 0.036, 1.0], [180.0, 34.0, 0.28, 0.036, 1.0], [128.0, 34.0, 0.24, 0.031, 1.0], [-128.0, 34.0, 0.24, 0.031, 1.0], [165.0, 14.0, 0.23, 0.028, 1.0], [-165.0, 14.0, 0.23, 0.028, 1.0],
	[165.0, 74.0, 0.25, 0.038, 0.0], [-160.0, 70.0, 0.25, 0.038, 0.0], [118.0, 60.0, 0.20, 0.031, 0.0], [-118.0, 60.0, 0.20, 0.031, 0.0], [34.0, 62.0, 0.12, 0.023, 0.0], [-28.0, 64.0, 0.13, 0.023, 0.0]]
# All of his hair: [round the head, up, length, half width, phantom, the way the tip goes (his left, up, forward), gleam].
const TUFTS: Array = [
	# phantoms behind everything
	[180.0, 66.0, 0.31, 0.050, 1.0, 0.0, 0.62, -0.85, 0.0], [140.0, 48.0, 0.30, 0.046, 1.0, 0.45, 0.40, -0.85, 0.0], [-140.0, 48.0, 0.27, 0.046, 1.0, -0.45, 0.45, -0.80, 0.0],
	[125.0, 18.0, 0.25, 0.038, 1.0, 0.55, 0.02, -0.85, 0.0], [-125.0, 18.0, 0.23, 0.038, 1.0, -0.55, 0.05, -0.85, 0.0], [180.0, 28.0, 0.30, 0.046, 1.0, 0.0, 0.10, -1.0, 0.0],
	# nape and back
	[155.0, -20.0, 0.15, 0.032, 0.0, 0.22, -0.60, -0.70, 0.0], [-155.0, -20.0, 0.17, 0.032, 0.0, -0.22, -0.55, -0.75, 0.0], [180.0, -10.0, 0.22, 0.040, 0.0, 0.05, -0.35, -0.90, 0.0],
	[150.0, 8.0, 0.21, 0.040, 0.0, 0.32, -0.08, -0.95, 0.4], [-150.0, 8.0, 0.24, 0.042, 0.0, -0.32, -0.02, -0.95, 0.4], [180.0, 24.0, 0.29, 0.050, 0.0, 0.0, 0.12, -1.0, 0.7],
	[145.0, 42.0, 0.25, 0.046, 0.0, 0.30, 0.32, -0.92, 1.0], [-145.0, 42.0, 0.28, 0.048, 0.0, -0.30, 0.36, -0.90, 1.0], [172.0, 62.0, 0.29, 0.050, 0.0, 0.05, 0.50, -0.88, 1.0],
	# sides, close to the head and long
	[106.0, 4.0, 0.18, 0.026, 0.0, 0.16, -0.20, -0.97, 0.0], [-106.0, 4.0, 0.16, 0.026, 0.0, -0.16, -0.20, -0.97, 0.0],
	[98.0, 24.0, 0.25, 0.034, 0.0, 0.24, 0.06, -0.97, 0.6], [-98.0, 24.0, 0.27, 0.034, 0.0, -0.24, 0.06, -0.97, 0.6],
	[82.0, 45.0, 0.26, 0.038, 0.0, 0.24, 0.28, -0.93, 1.0], [-82.0, 45.0, 0.24, 0.038, 0.0, -0.24, 0.28, -0.93, 1.0],
	[76.0, -6.0, 0.060, 0.012, 0.0, 0.05, -1.0, 0.12, 0.0], [-76.0, -6.0, 0.060, 0.012, 0.0, -0.05, -1.0, 0.12, 0.0],
	# crown
	[100.0, 72.0, 0.24, 0.044, 0.0, 0.16, 0.42, -0.90, 1.0], [-110.0, 70.0, 0.26, 0.044, 0.0, -0.16, 0.44, -0.88, 1.0], [10.0, 80.0, 0.25, 0.046, 0.0, 0.05, 0.50, -0.86, 1.0],
	# front, combed back; the roots stand at uneven heights, so that his hairline is no ruled line
	[62.0, 27.0, 0.18, 0.032, 0.0, 0.34, 0.30, -0.88, 1.0], [-62.0, 25.0, 0.20, 0.032, 0.0, -0.36, 0.28, -0.88, 1.0], [34.0, 29.0, 0.17, 0.034, 0.0, 0.26, 0.58, -0.76, 1.0], [-36.0, 31.0, 0.21, 0.036, 0.0, -0.30, 0.62, -0.72, 1.0],
	[4.0, 30.0, 0.19, 0.034, 0.0, 0.22, 0.66, -0.70, 1.0], [-14.0, 34.0, 0.14, 0.030, 0.0, -0.10, 0.70, -0.68, 0.6], [44.0, 60.0, 0.22, 0.040, 0.0, 0.20, 0.50, -0.84, 1.0], [-44.0, 60.0, 0.24, 0.040, 0.0, -0.20, 0.52, -0.82, 1.0],
	# strands over the forehead
	[18.0, 40.0, 0.130, 0.024, 0.0, 0.50, -0.54, 0.42, 0.0], [-4.0, 41.0, 0.075, 0.019, 0.0, -0.20, -0.72, 0.42, 0.0], [-28.0, 38.0, 0.105, 0.021, 0.0, -0.42, -0.68, 0.30, 0.0], [62.0, 26.0, 0.085, 0.016, 0.0, 0.10, -0.95, 0.05, 0.0], [-60.0, 26.0, 0.075, 0.015, 0.0, -0.08, -0.96, 0.05, 0.0]]
# The other coat: for a dash, a heavy blow or a throw his coat has long torn tails that are not there otherwise. The same strips, grown on the hips.
const TAILS: Array = [
	[180.0, 0.0, 0.88, 0.150, 1.0, 0.04, -0.46, -0.88, 0.0], [146.0, 0.0, 0.76, 0.145, 0.0, 0.26, -0.70, -0.66, 0.0], [-146.0, 0.0, 0.82, 0.145, 0.0, -0.26, -0.66, -0.70, 0.0], [176.0, 0.0, 0.94, 0.120, 0.0, -0.08, -0.56, -0.82, 0.0]]
const TAIL_CLIPS: Array[String] = ["heavy", "slam", "cleave", "kick", "light_3", "feint_spin", "hurt_heavy", "thrown", "flung", "awaken", "throw", "launch", "parry_answer", "knee_him"]
const LIE: float = 0.50              # how far a tuft is laid into the paper: 0 = where it is in the round, 1 = never foreshortened
# The lines that press the solid hair onto the skull, for everything the head is drawn with (gear.gd taught()).
const CAP_HEAD: String = """
uniform float cap_on = 0.0;          // 1 = the solid hair is only the dark ground under the drawn tufts
uniform mat4 cap_pose = mat4(1.0);   // the head's way from the rest pose to now
"""
const CAP_BODY: String = """
	if (cap_on > 0.5 && UV2.x > 3.5 && UV2.x < 7.5) {
		vec3 cp_c = vec3(0.0, 1.680, -0.018);
		vec3 cp_q = CUSTOM0.xyz - cp_c;
		float cp_l = length(cp_q / vec3(0.080, 0.096, 0.100));
		cp_q *= min(1.0, 1.0 / max(cp_l, 0.001));
		VERTEX = (cap_pose * vec4(cp_c + cp_q, 1.0)).xyz;
		NORMAL = normalize(mat3(cap_pose) * cp_q);
		TANGENT = NORMAL;
	}
"""
const EDGE: String = """
	if (hair_flat > 0.5 && v_feat > 12.5) {
		vec2 he = (UV - vec2(0.5)) * 40.0;
		float ha = abs(fract(he.x * 0.42 + 0.13) - 0.5) * 2.0;
		float hb = abs(fract(he.x * 0.95 + 0.61) - 0.5) * 2.0;
		float edge = 7.0 - 1.5 * ha * ha - 0.7 * hb + 0.045 * he.x * he.x * (abs(he.x) > 3.0 ? -1.0 : 0.0);
		c = mix(c, vec3(0.0030, 0.0021, 0.0056), clamp((he.y - edge) / max(fwidth(he.y), 0.002) + 0.5, 0.0, 1.0));
	}
"""
# length, width, how much the locks stream away from where he goes, how wild, how fast they follow
const STYLES: Dictionary = {
	"stand": [1.0, 1.0, 0.02, 0.10, 62.0], "run": [1.12, 1.0, 0.035, 0.25, 48.0], "dash": [1.75, 0.9, 0.060, 0.15, 34.0],
	"strike": [1.25, 1.15, 0.040, 0.55, 40.0], "hurt": [1.35, 1.1, 0.050, 0.8, 34.0], "awake": [1.55, 1.25, 0.03, 1.0, 40.0]}
static var _shader: Shader = null
static var _mesh: Dictionary = {}     # number of locks -> strips
var skel: Skeleton3D = null
var mat := ShaderMaterial.new()
var style: String = "stand"
var amount: float = 1.0               # one slider: 0 = none of it
var drawn: bool = true                # all of his hair, not only the loose locks
var coat: bool = false                # this is the coat's tails, not hair
var _there: float = 0.0               # how much of them is there now
var heads: Array[ShaderMaterial] = [] # what the head is drawn with (the solid hair is pressed flat there)
var _rows: Array = []
var steps: Array = []                 # the arena's colours, [] = none
var much: float = 0.0
var _from := Vector3.ZERO             # where the lens stood
var _now: Array = [1.0, 1.0, 0.02, 0.1, 60.0]
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _head: int = -1
var _rest := Basis.IDENTITY
var _was := Vector3.INF
var _way := Vector3.ZERO
var _t: float = 0.0

func setup(p_skel: Skeleton3D, p_heads: Array[ShaderMaterial] = []) -> void:
	heads = p_heads
	name = "CoatTails" if coat else "LooseLocks"
	skel = p_skel
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_head = skel.find_bone("Hips" if coat else "Head")
	_rest = skel.get_bone_global_rest(_head).basis.orthonormalized().inverse()
	mat.shader = _drawing()
	material_override = mat
	if coat:
		mat.set_shader_parameter("tail", 1.0)

static func _drawing() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER.replace("//CARD", Card.BODY).replace("void vertex() {", Card.HEAD + "\nvoid vertex() {")
	return _shader

# For the warm-up behind the curtain (warm.gd): hair and coat tails are the same strips with the same shader.
static func sample() -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = _strips(1)
	out.material_override = ShaderMaterial.new()
	(out.material_override as ShaderMaterial).shader = _drawing()
	return out

static func close() -> void:
	_shader = null
	_mesh.clear()

static func teach(text: String) -> String:
	if text.contains("cap_on"):
		return text
	if text.contains("MOUTH_Y"): # the drawn face reaches up under his hair: the uneven edge of the hair is drawn on it
		var last: int = text.rfind("	ALBEDO = ")
		text = text.substr(0, last) + EDGE + text.substr(last)
		return text.replace("void vertex() {", "uniform float hair_flat = 0.0;\n" + CAP_HEAD + "\nvoid vertex() {")
	return text.replace("void vertex() {", CAP_HEAD + "\nvoid vertex() {" + CAP_BODY)

# Solid hair or ground.
func _ground(on: bool, pose: Transform3D) -> void:
	for m in heads:
		m.set_shader_parameter("cap_on", 1.0 if on else 0.0)
		m.set_shader_parameter("hair_flat", 1.0 if on else 0.0)
		if on:
			m.set_shader_parameter("cap_pose", pose)

func off() -> void:
	_ground(false, Transform3D.IDENTITY)

func _choose() -> void:
	var want: Array = TAILS if coat else TUFTS if drawn and not heads.is_empty() else LOCKS
	if _rows == want:
		return
	_rows = want
	if not _mesh.has(want.size()):
		_mesh[want.size()] = _strips(want.size())
	mesh = _mesh[want.size()]
	mat.set_shader_parameter("full", 0.0 if want == LOCKS else 1.0)
	_paint()
	_p.resize(want.size() * 4)
	_v.resize(want.size() * 4)
	_was = Vector3.INF

# His own colours, or moved towards those of a drawn arena (fit.gd).
func fit(p_steps: Array, p_much: float) -> void:
	steps = p_steps
	much = p_much
	_paint()

func _paint() -> void:
	var some: bool = _rows == LOCKS
	var own: Dictionary = {"lit": "352b52", "dark": "120d20", "sheen": "4f4869", "hem": "f23a1e"} if coat else \
		{"lit": "2a2140" if some else "342a55", "dark": "0a0711", "sheen": "66558f" if some else "8674b8"} # so much hair needs a lighter light, or it is one black hole in a dark arena
	for key: String in own:
		mat.set_shader_parameter(key, Fit.colour(Color(str(own[key])), steps, much * 0.75))

static func _strips(count: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(count):
		for i in range(STEPS):
			for c in [[0, -1], [1, -1], [1, 1], [0, -1], [1, 1], [0, 1]]:
				st.set_uv(Vector2(1.0 - pow(1.0 - float(i + c[0]) / float(STEPS), 1.35), c[1])) # closer together at the point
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
		_ground(false, Transform3D.IDENTITY)
		return
	_choose()
	var all: bool = _rows != LOCKS
	if coat:
		var on: bool = fast
		for c in TAIL_CLIPS:
			on = on or clip.begins_with(c)
		_there = move_toward(_there, 1.0 if on else 0.0, delta * (14.0 if on else 5.0)) # there in two drawings, gone in five
		if _there <= 0.02:
			visible = false
			_was = Vector3.INF
			return
	style = "dash" if fast else ("awake" if clip.begins_with("awaken") else ("run" if clip.begins_with("run") else ("hurt" if clip.begins_with("hurt") or clip.begins_with("thrown") or clip.begins_with("air") else \
		("stand" if clip.begins_with("idle") or clip.begins_with("guard") or clip.begins_with("walk") or clip.is_empty() or clip.begins_with("taunt") else "strike"))))
	var want: Array = STYLES[style]
	for i in range(5): # the other hair is there at once, it goes back slowly
		_now[i] = lerpf(_now[i], want[i], 1.0 - exp(-delta * (30.0 if style != "stand" else 6.0)))
	var pose: Transform3D = skel.get_global_transform_interpolated() * skel.get_bone_global_pose(_head)
	var turn: Basis = pose.basis.orthonormalized() * _rest
	var big: float = pose.basis.get_scale().x
	var mid: Vector3 = pose.origin + turn * (Vector3(0.0, 0.02, -0.01) if coat else Vector3(0.0, 0.0895, -0.015)) * big
	var egg: Vector3 = Vector3(0.150, 0.0, 0.125) if coat else Vector3(0.070, 0.086, 0.088)
	if not coat:
		_ground(all, skel.get_bone_global_pose(_head) * skel.get_bone_global_rest(_head).affine_inverse())
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye: Vector3 = cam.global_position if cam != null else mid + Vector3.BACK
	var jump: bool = _was == Vector3.INF or _was.distance_to(mid) > 1.6 or (eye - mid).angle_to(_from) > 0.45 # a cut: the next drawing stands at once
	_from = eye - mid
	_way = Vector3.ZERO if jump else _way.lerp((mid - _was) / maxf(delta, 0.001), 1.0 - exp(-delta * (40.0 if all else 18.0)))
	_was = mid
	_t += delta
	var out := PackedVector4Array()
	out.resize(_rows.size() * 4)
	var stream: Vector3 = (-_way * float(_now[2])).limit_length(0.55 if not all or coat else (0.30 if fast else 0.18))
	for k in range(_rows.size()):
		var l: Array = _rows[k]
		var a: float = deg_to_rad(l[0])
		var up: float = deg_to_rad(l[1])
		var from := Vector3(sin(a) * cos(up), sin(up), cos(a) * cos(up))
		var root: Vector3 = mid + turn * (from * egg) * big
		var tip := (from * Vector3(0.9, 0.55, 0.75) + Vector3(0.0, 0.30, -0.75)).normalized() # everything is combed back
		if absf(float(l[0])) < 90.0:
			tip = (from + Vector3(0.0, 0.35, -0.45)).normalized()
		var lock: bool = all and not coat and float(l[6]) < -0.5 # a strand on the forehead stays where it can be read as one
		var long: float = float(l[2]) * (lerpf(1.0, float(_now[0]), 0.0 if lock else 0.55) if all else float(_now[0])) * big * (_there if coat else 1.0)
		var to_eye: Vector3 = (eye - root).normalized()
		var push: float = 0.0
		var grow := Vector3.ZERO
		if all:
			tip = Vector3(l[5], l[6], l[7]).normalized()
			var out_way: Vector3 = turn * from
			var facing: float = out_way.dot(to_eye)
			var w: Vector3 = turn * tip
			var along: float = w.dot(to_eye)
			w = (w - to_eye * along * LIE + turn * Vector3(l[5], float(l[6]) + 0.15, 0.0) * absf(along) * 0.34 + (out_way - to_eye * facing) * 0.12).normalized()
			tip = turn.inverse() * w
			grow = (out_way - to_eye * facing) * 0.40 * long # it leaves the head first and only then sweeps away
			push = lerpf(-0.030, 0.038 if lock else 0.022, smoothstep(-0.35, 0.45, facing)) * big if l[4] < 0.5 else -0.045 * big
		var out_k: int = k * 4
		for j in range(1, 4):
			var u: float = float(j) / 3.0
			var wind := Vector3(sin(_t * 2.1 + k * 1.7 + u * 2.0), sin(_t * 1.7 + k * 2.3 + u * 1.4) * 0.7, cos(_t * 1.9 + k * 1.1 + u * 1.8)) * 0.030 * u
			var wild: Vector3 = Vector3(sin(k * 12.9), sin(k * 7.7 + 1.0), sin(k * 4.3 + 2.0)) * 0.10 * float(_now[3]) * u * (0.2 if lock else 1.0)
			var bend: Vector3 = turn * (Vector3.UP * 0.18 * u * (1.0 - u) - Vector3.UP * 0.05 * u * u) * long
			var goal: Vector3 = turn * (tip + wild) * long * u + grow * u * (1.0 - u) + bend + wind * (1.0 + float(_now[3]) * 2.0) + stream * u * u * (0.15 if lock else 1.0) # from the root: the springs know nothing of where he runs, or a stop after a dash would throw all of it ahead of him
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
				var late: Vector3 = _p[i] - goal
				if late.length() > 0.35 * long + 0.10:
					_p[i] = goal + late.normalized() * (0.35 * long + 0.10)
			if all and not coat and not lock: # when he stops short his hair swings forward, but never like a curtain over his face
				var over: float = _p[i].dot(turn.z) - maxf(goal.dot(turn.z), 0.0) - 0.015
				if over > 0.0:
					_p[i] -= turn.z * over
					_v[i] -= turn.z * maxf(_v[i].dot(turn.z), 0.0)
			out[i] = Vector4(root.x + _p[i].x, root.y + _p[i].y, root.z + _p[i].z, l[4] if j == 1 else (push if j == 2 else (float(l[8]) if all else 1.0)))
		out[out_k] = Vector4(root.x, root.y, root.z, float(l[3]) * float(_now[1]) * big * minf(amount * 2.0, 1.0) * (minf(_there * 1.5, 1.0) if coat else 1.0))
	mat.set_shader_parameter("joint", out)
