extends SkeletonModifier3D

# A face that is right from every side: an illustrator does not draw the same head turned, he draws another shape for the front, the three-quarter view,
# the profile, from above and from below. Here a small table of such corrections is mixed by the lens' two angles and moves the points of the head mesh
# (in its rest pose, before the expression) and a few numbers of the drawn face. Nothing jumps: every row fades into the next.
# Sits behind TargetFace on the skeleton, so it adds to whatever expression is on. Picture only.
const CM: float = 0.0105
const HEAD: String = """
uniform float fa_on = 0.0;          // 0 = the head as it was modelled
uniform vec4 fa_c[8];               // place in the rest pose, w = reach
uniform vec4 fa_o[8];               // way in metres, w = turn round the upright (radians)
uniform mat3 fa_turn = mat3(1.0);
"""
const BODY: String = """
	if (fa_on > 0.0 && (UV2.x < 3.5 || UV2.x > 7.5)) { // not the hair
		vec3 fa_d = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			vec3 q = CUSTOM0.xyz - fa_c[i].xyz;
			float w = exp(-dot(q, q) / (fa_c[i].w * fa_c[i].w));
			float s = sin(fa_o[i].w);
			float c = cos(fa_o[i].w);
			fa_d += w * (vec3(c * q.x + s * q.z, q.y, c * q.z - s * q.x) - q + fa_o[i].xyz);
		}
		VERTEX += fa_turn * fa_d * fa_on;
	}
"""
# Places: [x (for the near side, + = towards the lens' side), y, z, reach] in metres of the rest pose.
const SPOTS: Dictionary = {
	"eye_near": [0.036, 1.661, 0.078, 0.021], "eye_far": [-0.036, 1.661, 0.078, 0.021], "nose": [0.0, 1.622, 0.112, 0.016], "mouth": [0.0, 1.592, 0.097, 0.020],
	"chin": [0.0, 1.553, 0.092, 0.024], "jaw_near": [0.050, 1.575, 0.035, 0.030], "cheek_far": [-0.046, 1.615, 0.062, 0.028], "brow": [0.0, 1.682, 0.098, 0.030]}
# What each view adds: [x, y, z in centimetres, turn in degrees]; "v" = numbers of the drawn face (n = near side, f = far side of a pair).
const TURNED: Array[Dictionary] = [ # by how far he is turned away: 0, 45, 90 degrees
	{},
	{"eye_far": [0.0, 0.0, 0.10, -7.0], "nose": [0.0, 0.10, -0.20, 0.0], "chin": [0.0, 0.0, 0.15, 0.0], "cheek_far": [0.15, 0.0, 0.0, 0.0], "v": {"mouth_x": 0.14}},
	{"eye_near": [0.25, 0.0, 0.25, 24.0], "nose": [0.0, 0.55, -0.35, 0.0], "mouth": [0.0, 0.0, 0.40, 14.0], "chin": [0.0, 0.10, 0.45, 0.0], "brow": [0.0, 0.0, 0.30, 0.0], "v": {"mouth_x": 0.35, "lid_n": 0.08}}]
const ABOVE: Dictionary = {"nose": [0.0, 0.35, -0.60, 0.0], "mouth": [0.0, 0.10, 0.10, 0.0], "chin": [0.0, 0.25, -0.10, 0.0], "jaw_near": [0.30, -0.1, 0.2, 0.0], "cheek_far": [-0.25, 0.0, 0.0, 0.0], "brow": [0.0, 0.25, -0.30, 0.0],
	"v": {"lid_n": 0.22, "lid_f": 0.22, "brow_in_n": 0.30, "brow_in_f": 0.30, "brow_out_n": 0.25, "brow_out_f": 0.25}}
const BELOW: Dictionary = {"nose": [0.0, 0.10, -0.25, 0.0], "chin": [0.0, 0.35, -0.30, 0.0], "mouth": [0.0, 0.15, 0.0, 0.0], "brow": [0.0, 0.0, 0.20, 0.0], "v": {"lid_n": 0.05, "lid_f": 0.05}}

const GOOD: float = 6.4              # degrees; see _favour()
var favour: float = 1.0              # 0 = the head stands exactly as the clip has it
var push: float = 0.0                # how much the expression is overdrawn now (shapes.gd)
var _calm := PackedFloat32Array()
var _least := PackedFloat32Array()
var _most := PackedFloat32Array()
var amount: float = 1.0              # one slider for all of it
var turned: float = 0.0              # radians the whole drawing is turned towards the lens (card.gd)
var face: Node = null                # target_face.gd
var mats: Array[ShaderMaterial] = [] # what the head wears, ink included
var yaw: float = 0.0                 # what he is seen from now, in his own head's terms
var pitch: float = 0.0
var _head: int = -1
var _rest := Basis.IDENTITY

# The lines that bend a head, put into the text of a shader (gear.gd gives the head copies made with this).
static func teach(text: String) -> String:
	return text if text.contains("fa_on") else text.replace("void vertex() {", HEAD + "\nvoid vertex() {" + BODY)

func setup(skel: Skeleton3D, p_face: Node, p_mats: Array[ShaderMaterial]) -> void:
	name = "FaceAngles"
	face = p_face
	mats = p_mats
	_head = skel.find_bone("Head")
	_rest = skel.get_bone_global_rest(_head).basis.orthonormalized().inverse()

func off() -> void:
	for m in mats:
		m.set_shader_parameter("fa_on", 0.0)

func _process_modification_with_delta(_delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if skel == null or cam == null or _head < 0:
		return
	var pose: Transform3D = skel.get_bone_global_pose(_head)
	var turn: Basis = pose.basis.orthonormalized() * _rest
	var from: Vector3 = ((skel.global_transform.basis.orthonormalized() * turn).inverse() * (cam.global_position - skel.global_transform * pose.origin).rotated(Vector3.UP, -turned)).normalized()
	yaw = rad_to_deg(atan2(from.x, from.z))
	pitch = rad_to_deg(asin(clampf(from.y, -1.0, 1.0)))
	if favour > 0.0 and absf(pitch) < 60.0: # front, three-quarter, profile, back: the angles an illustrator would choose
		var by_deg: float = GOOD * favour * sin(deg_to_rad(yaw) * 8.0) * (1.0 - smoothstep(35.0, 60.0, absf(pitch)))
		turn = turn * Basis(Vector3.UP, deg_to_rad(by_deg))
		skel.set_bone_global_pose(_head, Transform3D((turn * _rest.inverse()).scaled_local(pose.basis.get_scale()), pose.origin))
		yaw -= by_deg # he stays near them while the lens walks by and passes quickly from one to the next: a drawing that bends, then the next drawing
	var side: float = 1.0 if yaw >= 0.0 else -1.0
	var sum: Dictionary = {}
	var nums: Dictionary = {}
	var away: float = absf(yaw)
	var up: float = 1.0 - smoothstep(60.0, 85.0, absf(pitch)) # straight from above there is no left and right
	for k in range(1, 3):
		_add(sum, nums, TURNED[k], maxf(0.0, 1.0 - absf(minf(away, 90.0) - 45.0 * float(k)) / 45.0) * up)
	var fade: float = 1.0 - smoothstep(60.0, 120.0, away) * 0.6
	_add(sum, nums, ABOVE, smoothstep(5.0, 38.0, pitch) * fade)
	_add(sum, nums, BELOW, smoothstep(5.0, 38.0, -pitch) * fade)
	var at: PackedVector4Array = []
	var by: PackedVector4Array = []
	for spot in SPOTS:
		var s: Array = SPOTS[spot]
		at.append(Vector4(float(s[0]) * side, s[1], s[2], s[3]))
		var o: Vector4 = sum.get(spot, Vector4.ZERO)
		by.append(Vector4(o.x * side * CM, o.y * CM, o.z * CM, deg_to_rad(o.w) * side))
	for m in mats:
		m.set_shader_parameter("fa_on", amount)
		m.set_shader_parameter("fa_c", at)
		m.set_shader_parameter("fa_o", by)
		m.set_shader_parameter("fa_turn", turn)
	_numbers(nums, side)

static func _add(sum: Dictionary, nums: Dictionary, row: Dictionary, w: float) -> void:
	if w <= 0.0:
		return
	for key in row:
		if key == "v":
			for n in row[key]:
				nums[n] = float(nums.get(n, 0.0)) + float(row[key][n]) * w
		else:
			var r: Array = row[key]
			sum[key] = (sum.get(key, Vector4.ZERO) as Vector4) + Vector4(r[0], r[1], r[2], r[3]) * w

func _limits() -> void:
	_calm = face.pack(face.face("calm"))
	for p in face.PARAMS:
		for _k in range(2 if bool(p[4]) else 1):
			_least.append(float(p[1]))
			_most.append(float(p[2]) * 1.15)
	_calm.resize(mini(_calm.size(), 45)) # what comes after has other places in the shader

# The drawn face has just been written by target_face.gd; the same list again with the corrections on it.
func _numbers(nums: Dictionary, side: float) -> void:
	if face == null or face.material == null or nums.is_empty() and push <= 0.0:
		return
	var v: PackedFloat32Array = face.material.get_shader_parameter("v")
	if v.size() < 46 or v[46] > 0.5: # a comic face is one flat drawing already
		return
	if push > 0.0: # the drawing of the blow: the same expression, further from a calm face than any face could go
		if _calm.is_empty():
			_limits()
		for i in range(_calm.size()):
			v[i] = clampf(v[i] + (v[i] - _calm[i]) * push, _least[i], _most[i])
	for n in nums:
		var key: String = n
		var i: int = 0
		if key.ends_with("_n") or key.ends_with("_f"):
			i = face.at(key.left(-2)) + (0 if (side > 0.0) == key.ends_with("_n") else 1)
			if key.begins_with("lid") and v[i] < 0.35: # a shut eye stays shut
				continue
		else:
			i = face.at(key)
		v[i] += float(nums[n]) * amount * (side if key == "mouth_x" else 1.0)
	face.material.set_shader_parameter("v", v)
