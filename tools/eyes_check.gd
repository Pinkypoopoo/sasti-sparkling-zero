extends "res://tools/blow_film.gd"

# First person, blow by blow: is the limb that strikes in the picture, and is it on the rival's skin, when the blow lands? Also without a screen.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --fixed-fps 60 -s res://tools/eyes_check.gd -- <dir> [blow=light1,heavy,..] [stills=1] [rival=15] [set=..] [apart=2.2]
# Prints EYES <blow> <clip> <limb> gap <cm to the skin> at <x,y of the picture, 0..1> hands <L> <R>; with stills=1 one picture at the contact and one 5 later.
const Touch2 := preload("res://body_touch.gd")
const ALL: Array[String] = ["light1", "light2", "light3", "swipe", "swipe_b", "launch", "heavy", "spin", "spin_b", "sweep", "rise", "air", "air_down", "air_up", "air_side", "dive", "answer", "answer_b", "answer_leg", "grab_knee"]
var _tips: Dictionary = {}
var _seen_at: int = 0
var _name: String = ""
var rows: Array[Dictionary] = [] # what was seen: {blow, clip, limb, gap (cm), at} per blow that landed, {blow, shoulders} per look

func _main() -> void:
	opt["set"] = "vrm_rival_model:%s+%s" % ["1" if not opt.has("rival") else str(opt["rival"]), str(opt["set"])]
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.active_skeleton.skeleton_updated.connect(_read)
	for blow in (str(opt["blow"]).split(",") if opt.has("blow") else PackedStringArray(ALL)):
		_name = blow
		opt["blow"] = blow
		combat.ai_mode = combat.AIMode.STATIC_BAG
		player.data_store.tuning["cam_view_lock"] = 2.0
		_own_cam_off()
		player.camera.make_current()
		await _marks(float(opt.get("apart", "2.2")))
		await _eyes(30)
		combat.contact_log.clear()
		_seen_at = 0
		if blow.begins_with("look"): # nobody strikes: he looks so many degrees up or down (look-40)
			player.is_locked_on = false
			for i in range(24):
				player.is_locked_on = false
				player.cam_rot_x = float(blow.trim_prefix("look"))
				await process_frame
			if opt.has("stills"):
				await _save("%s" % blow)
			rows.append({"blow": blow, "shoulders": [_on_picture(_tips["Arm_L"]), _on_picture(_tips["Arm_R"])]})
			print("EYES %s hands %s %s elbows %s %s shoulders %s %s" % [blow, _on_picture(_tips["Hand_L"]), _on_picture(_tips["Hand_R"]), _on_picture(_tips["Elbow_L"]), _on_picture(_tips["Elbow_R"]), _on_picture(_tips["Arm_L"]), _on_picture(_tips["Arm_R"])])
			continue
		await _blow(blow)
	_end()

func _end() -> void:
	quit()

func _read() -> void:
	var sk: Skeleton3D = player.active_skeleton
	for limb: String in ["Hand_L", "Hand_R", "Elbow_L", "Elbow_R", "Foot_L", "Foot_R", "Knee_L", "Knee_R", "Arm_L", "Arm_R"]:
		_tips[limb] = Touch2.tip(sk, limb) if not (limb.begins_with("Knee") or limb.begins_with("Arm")) else sk.global_transform * sk.get_bone_global_pose(sk.find_bone(limb)).origin

func _on_picture(at: Vector3) -> Vector2:
	var cam: Camera3D = player.camera
	if cam.is_position_behind(at):
		return Vector2(-9.0, -9.0)
	return (cam.unproject_position(at) / Vector2(root.get_visible_rect().size)).snappedf(0.01)

func _blow(blow: String) -> void:
	match blow:
		"swipe_b": combat.trigger_fast_swipe(Vector2.LEFT, 500.0)
		"launch": combat.trigger_fast_swipe(Vector2.UP, 700.0)
		"sweep", "rise": combat.half.key_level(combat, -1 if blow == "sweep" else 1)
		"air", "air_down", "air_up", "air_side":
			combat.trigger_fast_swipe(Vector2.UP, 700.0)
			await _eyes(20)
			for _i in range(4 if blow == "air" else 1):
				combat.trigger_tap_attack()
				await _eyes(16)
			if blow != "air":
				combat.trigger_fast_swipe({"air_down": Vector2.DOWN, "air_up": Vector2.UP, "air_side": Vector2.LEFT}[blow], 700.0)
		"dive":
			player._trigger_jump()
			await _eyes(18)
			combat.trigger_tap_attack()
		_: _go(blow)
	if blow == "grab_knee":
		for _i in range(40):
			await _eyes(1)
			if combat.close.holds() and combat.close.t > 0.35:
				combat.close.gesture(combat, Vector2.ZERO)
				break
	await _eyes(70)

func _eyes(frames: int) -> void:
	for _i in range(frames):
		await process_frame
		if combat.contact_log.size() > _seen_at:
			for k in range(_seen_at, combat.contact_log.size()):
				var e: Dictionary = combat.contact_log[k]
				if str(e["who"]) != "player":
					continue
				await process_frame
				var clip: String = str(player.current_anim_clip)
				var ap: AnimationPlayer = player.active_anim_player
				var own: String = clip + "_fpp" if ap.has_animation(clip + "_fpp") else clip
				var limb: String = str(ap.get_animation(own).get_meta("limb", "?")) if ap.has_animation(own) else "?"
				var gap: float = float(Touch2.nearest(combat.FaceHits.skeleton_of(combat._rival_model_root(rival)), _tips.get(limb, Vector3.ZERO))["gap"]) * 100.0 if _tips.has(limb) else -1.0
				rows.append({"blow": _name, "clip": own, "limb": limb, "gap": gap, "at": _on_picture(_tips.get(limb, Vector3.ZERO))})
				print("EYES %s | %s %s | gap %.0f cm | at %s | hands %s %s | feet %s %s | far %.2f" % [_name, own, limb, gap, _on_picture(_tips.get(limb, Vector3.ZERO)), _on_picture(_tips["Hand_L"]), _on_picture(_tips["Hand_R"]), _on_picture(_tips["Foot_L"]), _on_picture(_tips["Foot_R"]),
					player.global_position.distance_to(rival.global_position)])
				if opt.has("more") and _tips.has(limb):
					var cam: Transform3D = player.camera.global_transform.affine_inverse()
					var side: String = limb.right(1)
					var skin: Dictionary = Touch2.nearest(combat.FaceHits.skeleton_of(combat._rival_model_root(rival)), _tips.get(limb, Vector3.ZERO))
					print("  from the lens (right, up, back): shoulder %s elbow %s tip %s skin %s rival head %s cut %.2f mark %s" % [(cam * (_tips["Arm_" + side] as Vector3)).snappedf(0.01), (cam * (_tips["Elbow_" + side] as Vector3)).snappedf(0.01), (cam * (_tips[limb] as Vector3)).snappedf(0.01), (cam * (skin["at"] as Vector3)).snappedf(0.01), (cam * _head_of(rival)).snappedf(0.01), player.data_store.tuning_get("fpp_near_cut", 0.47), player.active_skeleton.get_node("TargetBody")._mark_by])
				if opt.has("stills"):
					await _save("%s_%d_%s_a" % [_name, k, own])
					for _j in range(4):
						await process_frame
					await _save("%s_%d_%s_b" % [_name, k, own])
			_seen_at = combat.contact_log.size()
