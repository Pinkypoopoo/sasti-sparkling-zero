extends SkeletonModifier3D

# The model he wears for a few drawings of a blow and nobody notices: the striking fist (or foot) is half as big again when it lands, and between the drawing
# before and the drawing of the blow stands a third shape, the smear: one bent stroke in the colours of his own arm, from where the fist was to where it is.
# A modifier: the bones the fight measures with are untouched, so reach and contact stay what they are.
const Card := preload("res://sprite_lab/card.gd")
# [drawing counted from the contact, how big]
const BIG: Array = [[-3.0, 1.0], [-1.0, 1.22], [0.0, 1.62], [1.6, 1.55], [3.0, 1.22], [5.5, 1.0]]
const FIST: Array[String] = ["2a2540", "6f6a88", "a7a2ba", "d9c39c", "a97a54", "433955"] # the lanes of the stroke, from the outer side in
const BOOT: Array[String] = ["9691a6", "9691a6", "8c4f2c", "4f4869", "34305a", "14112a"]
const SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://grade.gdshaderinc"
uniform vec4 at[4];                 // the way of the fist, oldest first; w of the first = half width
uniform vec4 lane[6];
uniform vec3 ink = vec3(0.006, 0.004, 0.009);
uniform float thin = 0.0;           // 0 the first drawing of it, 1 the last
varying float v_half;
void vertex() {
	float t = UV.x;
	float s = 1.0 - t;
	vec3 p = s * s * s * at[0].xyz + 3.0 * s * s * t * at[1].xyz + 3.0 * s * t * t * at[2].xyz + t * t * t * at[3].xyz;
	vec3 along = normalize(3.0 * s * s * (at[1].xyz - at[0].xyz) + 6.0 * s * t * (at[2].xyz - at[1].xyz) + 3.0 * t * t * (at[3].xyz - at[2].xyz) + vec3(0.00001));
	vec3 side = normalize(cross(along, INV_VIEW_MATRIX[3].xyz - p) + vec3(0.00001));
	v_half = at[0].w * smoothstep(-0.1, 0.7, t) * (1.0 - 0.45 * smoothstep(0.8, 1.0, t)) * (1.0 - 0.55 * thin);
	VERTEX = p + side * UV.y * v_half;
	NORMAL = vec3(0.0, 1.0, 0.0);
	TANGENT = vec3(1.0, 0.0, 0.0);
//CARD
}
float h1(float n) { return fract(sin(n * 78.233) * 43758.5453); }
void fragment() {
	float y = UV.y * 0.5 + 0.5;
	float hair = floor(y * 11.0);
	float point = (UV.x - 0.04 - 0.50 * h1(hair) - 0.25 * thin) * 3.2;     // the tail is torn: every bristle starts elsewhere and as a point
	if (abs(fract(y * 11.0) - 0.5) * 2.0 > point) { discard; }
	int k = clamp(int(y * 6.0 + 0.35 * sin(UV.x * 7.0)), 0, 5);
	vec3 c = lane[k].rgb;
	float edge = (1.0 - abs(UV.y)) * v_half;
	float px = max(fwidth(edge), 0.00001);
	c = mix(c, ink, clamp((0.006 - edge) / px + 0.5, 0.0, 1.0));
	c = mix(c, ink, step(h1(hair + 4.0), 0.22) * step(abs(fract(y * 11.0) - 0.5), 0.14)); // a few lines of speed run along it
	ALBEDO = GRADE_VIEW(c);
}
"""
static var _shader: Shader = null
var amount: float = 1.0
var player: AnimationPlayer = null
var bare: bool = true                 # fists; with drawn blades the blade has a trail of its own
var smear := MeshInstance3D.new()
var mat := ShaderMaterial.new()
var _trail: Array[Vector3] = []       # the limb in the last pictures, world
var _limb: String = ""
var _left: int = 0

func setup(skel: Skeleton3D, p_player: AnimationPlayer) -> void:
	name = "MoveShapes"
	player = p_player
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER.replace("//CARD", Card.BODY).replace("void vertex() {", Card.HEAD + "\nvoid vertex() {")
	mat.shader = _shader
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(14):
		for c in [[0, -1], [1, -1], [1, 1], [0, -1], [1, 1], [0, 1]]:
			strip.set_uv(Vector2(float(i + c[0]) / 14.0, c[1]))
			strip.set_normal(Vector3.UP)
			strip.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
			strip.add_vertex(Vector3(float(i), float(c[1]), 0.0) * 0.01)
	smear.mesh = strip.commit()
	smear.material_override = mat
	smear.name = "MoveSmear"
	smear.top_level = true
	smear.visible = false
	smear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smear.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	smear.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	skel.add_child(smear)

func off() -> void:
	if is_instance_valid(smear):
		smear.free()

static func close() -> void:
	_shader = null

func _process_modification_with_delta(_delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	smear.visible = false
	if skel == null or player == null or amount <= 0.0 or player.current_animation == "":
		_trail.clear()
		return
	var a: Animation = player.get_animation(player.current_animation)
	if not a.has_meta("contact") or not a.has_meta("limb"):
		_trail.clear()
		return
	var limb: String = str(a.get_meta("limb"))
	var bone: int = skel.find_bone(limb)
	if bone < 0:
		return
	if limb != _limb:
		_limb = limb
		_trail.clear()
	var now: float = player.current_animation_position * 24.0 - float(a.get_meta("contact"))
	var big: float = _curve(now)
	var fist: bool = limb.begins_with("Hand")
	skel.set_bone_pose_scale(bone, Vector3.ONE * (1.0 + (big - 1.0) * amount * (1.0 if fist else 0.6)))
	var body: Transform3D = skel.get_global_transform_interpolated()
	_trail.append(body * skel.get_bone_global_pose(bone).origin)
	if _trail.size() > 7:
		_trail.pop_front()
	if not bare and fist or now < -1.6 or now > 1.1 or _trail.size() < 4:
		return
	var n: int = _trail.size()
	var way: float = 0.0
	for i in range(1, n):
		way += _trail[i].distance_to(_trail[i - 1])
	if way < 0.22:
		return
	var pts := PackedVector4Array()
	for k in range(4): # through the places it really was
		var u: float = float(k) / 3.0 * float(n - 1)
		var i: int = mini(int(u), n - 2)
		pts.append(_v4(_trail[i].lerp(_trail[i + 1], u - float(i)), 0.0))
	pts[1] = pts[1] + (pts[1] - (pts[0] + pts[3]) * 0.5) * 0.9 # a curve has to pull harder than the line it goes through
	pts[2] = pts[2] + (pts[2] - (pts[0] + pts[3]) * 0.5) * 0.4
	pts[0].w = (0.075 if fist else 0.085) * big * skel.global_transform.basis.get_scale().x * amount
	mat.set_shader_parameter("at", pts)
	mat.set_shader_parameter("thin", clampf(now, 0.0, 1.0))
	var lanes := PackedVector4Array()
	for c in FIST if fist else BOOT:
		var col: Color = Color(c).srgb_to_linear()
		lanes.append(Vector4(col.r, col.g, col.b, 1.0))
	mat.set_shader_parameter("lane", lanes)
	smear.visible = true

static func _v4(v: Vector3, w: float) -> Vector4:
	return Vector4(v.x, v.y, v.z, w)

static func _curve(t: float) -> float:
	if t <= BIG[0][0] or t >= BIG[-1][0]:
		return 1.0
	for i in range(1, BIG.size()):
		if t <= BIG[i][0]:
			return lerpf(BIG[i - 1][1], BIG[i][1], (t - BIG[i - 1][0]) / (BIG[i][0] - BIG[i - 1][0]))
	return 1.0
