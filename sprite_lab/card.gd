extends RefCounted

# Makes a fighter stand in the 3D world like a drawing on a sheet of paper that always looks at the lens. Two things give a solid body away: it swells towards
# a near lens, and it turns a little with every step the lens takes. Here (1) the depth of the body no longer changes its size, only its place does, and
# (2) the drawing is held: while the lens walks round him the same picture stays, until the lens is a step further round and the next picture takes its place.
# Vertex shader only: skeleton, reach, contact and everything on the wire stay as they are. What covers what stays right, because depth is not touched.
const HEAD: String = """
uniform mat3 card_turn = mat3(1.0);   // how far the drawing is turned on its heel to keep facing the lens as it was drawn (world)
uniform vec4 card_at = vec4(0.0);     // where he stands, w = distance at which the drawing has its true size (0 = off)
uniform vec2 card_flat = vec2(0.0);   // 0 = seen as a solid, 1 = seen as a drawing: sideways, up and down
"""
const BODY: String = """
	if (card_at.w > 0.0) {
		vec3 cd_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec4 cd_v = VIEW_MATRIX * vec4(card_at.xyz + card_turn * (cd_p - card_at.xyz), 1.0);
		cd_v.xy *= mix(vec2(1.0), vec2(max(-cd_v.z, 0.05) / card_at.w), card_flat);
		mat3 cd_m = mat3(MODEL_MATRIX);
		float cd_s = 1.0 / dot(cd_m[0], cd_m[0]);
		VERTEX = transpose(cd_m) * ((INV_VIEW_MATRIX * cd_v).xyz - MODEL_MATRIX[3].xyz) * cd_s; // the way back, for a body that is only turned, moved and scaled
		NORMAL = normalize(transpose(cd_m) * (card_turn * (cd_m * NORMAL)));
		TANGENT = normalize(transpose(cd_m) * (card_turn * (cd_m * TANGENT)));
	}
"""
const NEAR: float = 1.1               # metres from the lens at which he is a solid again
const FAR: float = 1.9
var flat := Vector2(0.85, 0.45)       # up and down less: his feet stay on the floor
var step: float = 0.0                 # degrees the lens may walk round him before the next drawing; 0 = every picture is a new one
var turned: float = 0.0               # radians the drawing is turned now (the face and the light need to know)
var depth: float = 0.0
var changed: bool = false             # a new drawing in this picture
var _held: float = INF

static func teach(text: String) -> String:
	if text.contains("card_at"):
		return text
	text = text.replace("dot(face_left, light_w)", "dot(card_turn * face_left, light_w)").replace("dot(face_left, eye_w)", "dot(card_turn * face_left, eye_w)") # target_face.gdshader
	return text.replace("void vertex() {", HEAD + "\nvoid vertex() {" + BODY)

# eye = the lens, at = where he stands (floor), yaw = the way his body looks, free = no holding now (he strikes).
func aim(eye: Camera3D, at: Vector3, yaw: float, free: bool = false) -> void:
	var to: Vector3 = eye.global_position - at
	var seen: float = angle_difference(yaw, atan2(to.x, to.z))
	depth = -(eye.global_transform.affine_inverse() * (at + Vector3(0.0, 1.0, 0.0))).z
	changed = false
	if step <= 0.0 or free or Vector2(to.x, to.z).length() < NEAR:
		_held = seen
		changed = true
	elif _held == INF or absf(angle_difference(_held, seen)) > deg_to_rad(step * 0.62): # a little late, so that he does not flicker between two
		_held = snappedf(seen, deg_to_rad(step))
		changed = true
	turned = angle_difference(_held, seen)

func write(mats: Array, eye: Camera3D, at: Vector3, true_at: float) -> void:
	var near: float = smoothstep(NEAR, FAR, eye.global_position.distance_to(at + Vector3(0.0, 1.0, 0.0)))
	var turn := Basis(Vector3.UP, turned)
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("card_turn", turn)
		(m as ShaderMaterial).set_shader_parameter("card_at", Vector4(at.x, at.y, at.z, maxf(true_at, 0.3) if depth > 0.3 else 0.0))
		(m as ShaderMaterial).set_shader_parameter("card_flat", flat * near)

func off(mats: Array) -> void:
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("card_at", Vector4.ZERO)
	_held = INF
	turned = 0.0
