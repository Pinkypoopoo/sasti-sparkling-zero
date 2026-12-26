extends "res://tools/move_film.gd"

# His face during real moves of the fight (nothing posed, no expression put on by hand): a lens rides before his head while the game plays.
#   godot --path . --resolution 700x700 --fixed-fps 60 --audio-driver Dummy -s res://tools/face_fight.gd -- <dir> [views=front,q,side] [arena=2]
# Writes <moment>_<view>.png and prints FACE <moment> <expression>.
const ANGLE: Dictionary = {"front": 6.0, "q": 40.0, "side": 86.0}
var face_view: String = ""
var _nose := Vector3.ZERO

func _frames(n: int) -> void:
	for _i in range(n):
		if own_cam != null:
			own_cam.make_current()
		await process_frame

# Called when the pose of this picture is finished, so the lens never lags behind a fast head.
func _ride() -> void:
	if face_view == "":
		return
	var skel: Skeleton3D = player.active_skeleton
	var b: int = skel.find_bone("Head")
	var turned: Basis = (skel.get_global_transform_interpolated() * skel.get_bone_global_pose(b)).basis.orthonormalized() * skel.get_bone_global_rest(b).basis.orthonormalized().inverse()
	var ahead: Vector3 = turned * Vector3.BACK
	_nose = ahead
	var h: Vector3 = skel.get_global_transform_interpolated() * skel.get_bone_global_pose(b).origin + turned * Vector3(0.0, 0.07, 0.02)
	var side: Vector3 = ahead.rotated((turned * Vector3.UP).normalized(), deg_to_rad(float(ANGLE[face_view])))
	if own_cam != null:
		own_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_look_from(h + side * 0.92, h + turned * Vector3(0.0, 0.03, 0.0), 26.0, 0.0)

func _shot(moment: String) -> void:
	if opt.has("tell"):
		var sk: Skeleton3D = player.active_skeleton
		print("  before the picture: clip %s at %.2f, head %.2v, lens %.2v, freeze %.2f" % [player.current_anim_clip, player.active_anim_player.current_animation_position, sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin, own_cam.global_position, player.hitstop_timer])
	await _save("%s_%s" % [moment, face_view])
	print("FACE %s %s" % [moment + (" nose %.1v" % _nose if opt.has("tell") else ""), player.active_skeleton.get_node("TargetFace").name_now])

func _main() -> void:
	view = "face"
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.data_store.tuning["fighter_back_blades"] = opt.get("blades", "1") == "1"
	player.data_store.tuning["vrm_blink_s"] = 60.0
	player.active_skeleton.skeleton_updated.connect(_ride)
	for v in str(opt.get("views", "front,q,side")).split(","):
		face_view = v
		await _marks(9.0)
		await _shot("0_calm")
		await _marks(2.2)
		combat.trigger_tap_attack()
		await _frames(20)
		await _shot("1_light")
		await _marks(2.2)
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		await _frames(8)
		await _shot("2_wind_up")
		await _frames(25)
		await _shot("3_heavy")
		await _marks(2.6)
		combat._perform_deflect_parry(rival, combat.target_stats[rival], false)
		await _frames(17)
		await _shot("4_parry")
		await _marks(2.6)
		player.apply_hitstun(0.3, -_toward() * 5.0)
		await _frames(11)
		await _shot("5_hit")
		await _marks(2.6)
		player.apply_hitstun(0.36, -_toward() * 11.0 + Vector3.UP * 3.0)
		await _frames(13)
		await _shot("6_hit_hard")
		await _marks(5.0)
		player.hp = player.max_hp * 0.15
		_stick(Vector2(26.0, 0.0))
		await _frames(30)
		await _shot("7_low_health")
		_stick(Vector2.ZERO)
		await _frames(95)
		await _shot("8_spent")
		player.hp = player.max_hp
		# The rival walks round him: the eyes go along before the head does.
		for at in [["9_eyes_left", 62.0, 0.0], ["9_eyes_right", -62.0, 0.0], ["9_eyes_up", 8.0, 3.2]]:
			await _marks(4.0)
			player.is_locked_on = false
			player.lock_target = null
			rival.global_position = player.global_position + _toward().rotated(Vector3.UP, deg_to_rad(float(at[1]))) * 4.0 + Vector3.UP * float(at[2])
			await _frames(16)
			await _shot(at[0])
	quit()
