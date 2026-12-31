extends SkeletonModifier3D

# How a studio fighter carries herself while nobody strikes: her own stance (pose_solver.gd words) laid over the idle clips, breathing, and gone the moment a move begins.
const Solver := preload("res://pose_solver.gd")
const CALM: Array[String] = ["idle", "w_idle", "stand", "fist_idle"]
var stands: Dictionary = {}     # "bare", "armed": pose
var armed: bool = false
var forced: bool = false
var planted: bool = false      # the sword stands in the ground: after a while without a fight
var _still: float = 0.0
const PATIENCE: float = 3.0
var player: AnimationPlayer = null
var _solver: RefCounted = Solver.new()
var _w: float = 0.0
var _t: float = 0.0
var _p: float = 0.0
var _hips: int = -1

func setup(skel: Skeleton3D, ap: AnimationPlayer, poses: Dictionary) -> void:
	player = ap
	stands = poses
	_solver.setup(skel)
	_hips = skel.find_bone("Hips")

func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or stands.is_empty() or player == null:
		return
	var clip: String = str(player.current_animation if player.current_animation != "" else player.assigned_animation)
	var calm: bool = forced
	for c in CALM:
		calm = calm or clip == c or clip.begins_with(c + "_")
	calm = (calm or planted and clip == "taunt") and not clip.ends_with("_fpp")
	_w = move_toward(_w, 1.0 if calm else 0.0, delta * (4.0 if calm else 14.0))
	_still = _still + delta if calm and armed else 0.0
	planted = _still > PATIENCE and stands.has("planted")
	if _w <= 0.0:
		return
	_t += delta
	_p = move_toward(_p, 1.0 if planted else 0.0, delta * 3.0)
	var was: Array = []
	for b in _solver.driven:
		was.append(skel.get_bone_pose_rotation(b))
	var at: Vector3 = skel.get_bone_pose_position(_hips)
	var pose: Dictionary = (stands["armed"] if armed and stands.has("armed") else stands["bare"]).duplicate()
	if _p > 0.0:
		pose = Solver.between(pose, stands["planted"], smoothstep(0.0, 1.0, _p)).duplicate()
	var b1: float = sin(_t * 1.9)
	pose["chest"] = (pose["chest"] as Vector3) + Vector3(-1.6 * b1, 0.0, 0.5 * sin(_t * 0.7))
	pose["hips"] = (pose["hips"] as Vector3) + Vector3(0.006 * sin(_t * 0.7), 0.0, 0.004 * b1)
	pose["look"] = (pose["look"] as Vector3) + Vector3(0.8 * sin(_t * 0.9), 0.0, 2.0 * sin(_t * 0.43))
	_solver.apply(pose)
	if _w < 1.0:
		var k: float = smoothstep(0.0, 1.0, _w)
		for i in range(was.size()):
			var b: int = _solver.driven[i]
			skel.set_bone_pose_rotation(b, (was[i] as Quaternion).slerp(skel.get_bone_pose_rotation(b), k))
		skel.set_bone_pose_position(_hips, at.lerp(skel.get_bone_pose_position(_hips), k))
