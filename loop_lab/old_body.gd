extends Node3D

# The body you leave behind, in full detail: a second copy of your own fighter without a will. There is only ever this one; older bodies are the light, baked
# meshes of pile.gd. This node stands where his feet are, y up, his front to -z, like the player.
const Solver := preload("res://pose_solver.gd")
const TALL_M: float = 1.8

# Directions as in pose_solver.gd: x = towards his left arm, y = ahead, z = up.
const POSES: Dictionary = {
	"clutch": {"hips": Vector3(0, -0.06, 0.0), "pelvis": Vector3(16, 0, 4), "chest": Vector3(20, 0, -6), "look": Vector3(-12, 6, 0), "al": Vector3(-0.10, 0.62, -0.30), "ar": Vector3(0.10, 0.60, -0.34),
		"el": Vector3(1, -0.2, -0.5), "er": Vector3(-1, -0.2, -0.5), "ll": Vector3(0.16, 0.14, 0.10), "lr": Vector3(-0.12, -0.20, 0.22), "tl": -30.0, "tr": -40.0},
	"hang": {"hips": Vector3(0, -0.03, 0.02), "pelvis": Vector3(4, 0, 6), "chest": Vector3(-14, 3, -8), "look": Vector3(52, 14, -10), "al": Vector3(0.20, -0.16, -0.95), "ar": Vector3(-0.24, 0.02, -0.95),
		"el": Vector3(0.6, -1, 0), "er": Vector3(-0.5, -1, 0), "ll": Vector3(0.09, -0.10, 0.10), "lr": Vector3(-0.10, -0.26, 0.20), "tl": -52.0, "tr": -48.0, "yl": 4.0, "yr": 14.0},
	# lying: made standing up, then the whole of him is laid down (LAID)
	"lie_0": {"pelvis": Vector3(0, 0, 14), "chest": Vector3(6, 6, -18), "look": Vector3(4, 0, 62), "al": Vector3(0.86, 0.04, 0.38), "ar": Vector3(-0.50, 0.0, -0.78), "el": Vector3(0.4, 0, -1), "er": Vector3(-1, 0, 0.2),
		"ll": Vector3(0.34, 0.02, 0.24), "lr": Vector3(-0.14, 0.0, 0.0), "kl": Vector3(1, 0.4, 0), "tl": -50.0, "tr": -50.0},
	"lie_1": {"pelvis": Vector3(0, 0, -6), "chest": Vector3(-6, 0, 10), "look": Vector3(-14, 10, -44), "al": Vector3(0.92, -0.06, -0.16), "ar": Vector3(-0.72, -0.04, 0.58), "el": Vector3(0, 0, -1), "er": Vector3(-0.6, 0, -1),
		"ll": Vector3(0.20, 0.0, 0.03), "lr": Vector3(-0.30, 0.02, 0.16), "kr": Vector3(-1, 0.5, 0), "tl": -30.0, "tr": -34.0},
	"lie_2": {"hips": Vector3(0, -0.10, -0.12), "pelvis": Vector3(26, 0, 0), "chest": Vector3(30, 6, 0), "look": Vector3(52, 0, 0), "al": Vector3(-0.10, 0.72, -0.34), "ar": Vector3(-0.12, 0.50, 0.10), "el": Vector3(0.6, -0.3, -1), "er": Vector3(-0.6, -0.3, -1),
		"ll": Vector3(0.10, 0.22, 0.30), "lr": Vector3(-0.08, 0.02, 0.18), "tl": -36.0, "tr": -40.0},
	"lie_3": {"pelvis": Vector3(4, 0, 34), "chest": Vector3(2, 0, -44), "look": Vector3(-8, 0, 40), "al": Vector3(0.62, 0.10, 0.72), "ar": Vector3(0.14, 0.46, -0.52), "el": Vector3(0.4, 0, -1), "er": Vector3(-1, 0.2, 0),
		"ll": Vector3(0.12, 0.0, 0.0), "lr": Vector3(-0.02, 0.34, 0.34), "kr": Vector3(0.6, 1, 0), "tl": -40.0, "tr": -30.0}}
const LAID: Array = [Vector3(-90, 0, 0), Vector3(90, 0, 0), Vector3(90, 90, 0), Vector3(90, 24, 0)] # tilt, turn about his own axis first

var player: Node3D = null
var model: Node3D = null
var skel: Skeleton3D = null
var face: SkeletonModifier3D = null
var drawn: Dictionary = {}         # pose name -> [rotations, places] of every bone the solver writes
var _bones: PackedInt32Array = []
var _from: Array = []
var _to: Array = []
var blades: bool = false
var _x: float = 1.0
var _s: float = 0.3

func build(p_player: Node3D) -> void:
	player = p_player
	name = "OldBody"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model = (load(player.active_model_path) as PackedScene).instantiate() as Node3D
	model.set_meta("vrm_owner", "fallen")
	player.VrmFighter.prepare(player, model)
	add_child(model)
	model.transform = Transform3D(player.custom_model_root.transform.basis, Vector3.ZERO)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	var ap: Node = model.get_node_or_null("AnimationPlayer")
	if ap != null:
		(ap as AnimationPlayer).stop()
		(ap as AnimationPlayer).active = false
	for n in skel.get_children():
		if n is SkeletonModifier3D:
			(n as SkeletonModifier3D).active = n.name == "TargetCloth" or n.name == "TargetFace"
	face = skel.get_node_or_null("TargetFace") as SkeletonModifier3D
	if face != null:
		face.set("forced", "knocked out")
	var solver: RefCounted = Solver.new()
	skel.reset_bone_poses()
	solver.setup(skel)
	for b in skel.get_bone_count():
		_bones.append(b)
	for key: String in POSES:
		skel.reset_bone_poses()
		solver.apply(POSES[key])
		_slack_hands()
		drawn[key] = _read()
	take("hang", 0.0)

func _slack_hands() -> void: # fingers half closed, never flat
	for b in skel.get_bone_count():
		var n: String = skel.get_bone_name(b)
		for part in ["Index", "Middle", "Ring", "Little"]:
			if n.contains(part) and not n.contains("Metacarpal"):
				var rest: Quaternion = skel.get_bone_rest(b).basis.get_rotation_quaternion()
				skel.set_bone_pose_rotation(b, rest * Quaternion(Vector3.RIGHT, 0.45))

func _read() -> Array:
	var turns: Array[Quaternion] = []
	var places: PackedVector3Array = []
	for b in _bones:
		turns.append(skel.get_bone_pose_rotation(b))
		places.append(skel.get_bone_pose_position(b))
	return [turns, places]

# Goes over into a pose in `seconds`.
func take(pose: String, seconds: float) -> void:
	_from = _read()
	_to = drawn[pose]
	_x = 0.0
	_s = seconds
	if seconds <= 0.0:
		tick(1.0)

func tick(delta: float) -> void:
	if _x >= 1.0:
		return
	_x = 1.0 if _s <= 0.0 else minf(1.0, _x + delta / _s)
	var e: float = _x * _x * (3.0 - 2.0 * _x)
	for i in range(_bones.size()):
		skel.set_bone_pose_rotation(_bones[i], (_from[0][i] as Quaternion).slerp(_to[0][i], e))
		skel.set_bone_pose_position(_bones[i], (_from[1][i] as Vector3).lerp(_to[1][i], e))

func chest() -> Vector3: # where the blade goes through, in this node's own space
	var at: Vector3 = skel.get_bone_global_pose(skel.find_bone("Chest")).origin
	return global_transform.affine_inverse() * (skel.global_transform * at)

# From standing at the origin to lying in the middle of a box (pile.gd): x across, y up, z along him.
static func laid(kind: int, lift: float) -> Transform3D:
	var turn: Vector3 = LAID[kind]
	var b: Basis = Basis(Vector3.RIGHT, deg_to_rad(turn.x)) * Basis(Vector3.UP, deg_to_rad(turn.y))
	return Transform3D(b, b * Vector3(0.0, -TALL_M * 0.5, 0.0) + Vector3.UP * lift)

func show_blades(on: bool) -> void:
	blades = on
	for n in skel.get_children():
		if n is MeshInstance3D and String(n.name).contains("Blade"):
			(n as MeshInstance3D).visible = on and String(n.name).ends_with("Prop_BackBlades")
