extends RefCounted

# Rubber: bends the 3D mesh of a fighter for a few drawings, as an animator would (long on a dash, flat on a stop, the jaw carried away by a fist).
# The skeleton is never touched, so reach, contact and online play stay exactly as they are: this is picture only.
# It works by adding a few lines to the start of vertex() in the shaders the fighter wears already (skin, cloth, ink shell, face), fed by two numbers per fighter.
# Slots 14 and 15 of the per-instance shader values were the last free ones on 2026-12-27.
const HEAD: String = """
instance uniform vec4 rubber_at : instance_index(14) = vec4(0.0); // xyz middle in the world, w how much: > 0 longer, < 0 flatter; or the strength of a blow
instance uniform vec4 rubber_way : instance_index(15) = vec4(0.0); // xyz direction x (1 + how far the back edge trails); w = radius of a blow, 0 = the whole body
"""
const BODY: String = """
	if (rubber_at.w != 0.0) {
		vec3 rb_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 rb_d = normalize(rubber_way.xyz);
		vec3 rb_r = rb_p - rubber_at.xyz;
		float rb_a = dot(rb_r, rb_d);
		vec3 rb_s = rb_r - rb_d * rb_a;
		if (rubber_way.w <= 0.0) {
			float rb_k = 1.0 + rubber_at.w;
			float rb_trail = length(rubber_way.xyz) - 1.0;
			vec3 rb_c = floor(rb_s * 11.0);
			float rb_h = fract(sin(dot(rb_c, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			float rb_back = smoothstep(0.15, -0.75, rb_a);
			rb_p = rubber_at.xyz + rb_d * (rb_a * rb_k - rb_trail * rb_back * (0.25 + 0.75 * rb_h * rb_h)) + rb_s / sqrt(rb_k);
		} else {
			float rb_q = exp(-(rb_a * rb_a * 0.6 + dot(rb_s, rb_s)) / (rubber_way.w * rubber_way.w));
			rb_p += rb_d * rubber_way.w * rubber_at.w * rb_q + rb_s * 0.35 * rubber_at.w * rb_q;
		}
		VERTEX = (inverse(MODEL_MATRIX) * vec4(rb_p, 1.0)).xyz;
	}
"""
# One line per drawing (24 a second): [longer or flatter, trail in metres]. The last one is always rest.
const MOVES: Dictionary = {
	"dash": [[-0.22, 0.0], [0.85, 0.9], [0.65, 1.2], [0.40, 0.7], [0.18, 0.25], [-0.20, 0.0], [-0.10, 0.0], [0.05, 0.0], [0.0, 0.0]],
	"heavy": [[-0.12, 0.0], [0.32, 0.35], [0.45, 0.5], [-0.14, 0.0], [-0.14, 0.0], [0.05, 0.0], [0.0, 0.0]],
	"thrown": [[-0.30, 0.0], [-0.30, 0.0], [0.40, 0.5], [0.28, 0.3], [0.12, 0.1], [0.0, 0.0]],
	"jaw_heavy": [[1.25, 0.0], [1.35, 0.0], [1.0, 0.0], [0.55, 0.0], [-0.30, 0.0], [0.15, 0.0], [0.0, 0.0]],
	"jaw_light": [[0.55, 0.0], [0.45, 0.0], [0.15, 0.0], [-0.08, 0.0], [0.0, 0.0]],
}
var model: Node3D = null
var amount: float = 1.0             # one slider for all of it
var now := Vector2.ZERO             # what stands this drawing (the camera needs more room for a long one)
var _keys: Array = []
var _t: float = 0.0
var _step: int = -1
var _way := Vector3.FORWARD
var _radius: float = 0.0
var _at: Callable

static func teach_text(text: String) -> String:
	return text if text.contains("rubber_at") else text.replace("void vertex() {", HEAD + "\nvoid vertex() {" + BODY)

static func teach(root: Node) -> int:
	var done: int = 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			while mat is ShaderMaterial:
				var sh: Shader = (mat as ShaderMaterial).shader
				if sh != null and not sh.code.contains("rubber_at") and sh.code.contains("void vertex() {"):
					sh.code = teach_text(sh.code)
					done += 1
				mat = mat.next_pass
	return done

func setup(p_model: Node3D) -> void:
	model = p_model
	teach(model)

# `at` gives the place while the move runs (he keeps moving), `way` is the direction in the world.
func play(move: String, at: Callable, way: Vector3, radius: float = 0.0) -> void:
	_keys = MOVES[move]
	_at = at
	_way = way.normalized()
	_radius = radius
	_t = 0.0
	_step = -1
	tick(0.0)

func busy() -> bool:
	return not _keys.is_empty()

func stop() -> void:
	_keys = []
	for n in model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).set_instance_shader_parameter("rubber_at", Vector4.ZERO)

func tick(delta: float) -> void:
	if _keys.is_empty():
		return
	_t += delta
	_step = mini(int(_t * 24.0 + 0.001), _keys.size() - 1)
	now = Vector2(_keys[_step][0], _keys[_step][1]) * amount
	var at: Vector3 = _at.call()
	var way: Vector3 = _way * (1.0 + now.y)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).set_instance_shader_parameter("rubber_at", Vector4(at.x, at.y, at.z, now.x))
		(n as MeshInstance3D).set_instance_shader_parameter("rubber_way", Vector4(way.x, way.y, way.z, _radius))
	if _step == _keys.size() - 1:
		_keys = []
