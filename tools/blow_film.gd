extends "res://tools/move_film.gd"

# One blow on the rival, picture by picture round the drawing that lands: does the fist meet the face, how does the face bend. A lens stands beside the two.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 640x480 --fixed-fps 60 --audio-driver Dummy -s res://tools/blow_film.gd -- <dir> [blow=heavy] [views=side,quarter,face0,face40,game,eyes] [at=-3,0,4,8,14] [close=1] [wide=70] [rival=1] [set=new_hits:0]
# blow: answer, answer_b (his blow parried and answered, 0 = the touch), light1, light2, light3, swipe, heavy, feint, parry, taken (the rival's blow on him), taken_heavy. at: frames of 60 round the contact (parry: from the parry).
# Writes <blow>_<view>_<nn>.png.
var _landed: int = -1
var _wide := Vector3.ZERO

func _go(blow: String) -> void:
	var s: Dictionary = combat.target_stats[rival]
	match blow:
		"light1", "light2", "light3":
			combat.tap_combo_step = int(blow.right(1)) - 1
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		"swipe": combat.trigger_fast_swipe(Vector2.RIGHT, 500.0)
		"ko":
			s["hp"] = 1.0
			combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		"heavy": combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		"feint": combat.trigger_feint_break(Vector2.RIGHT, Vector2.LEFT)
		"spin": combat.half.key(combat, -1)
		"spin_b": combat.half.key(combat, 1)
		"grab", "grab_side", "grab_side_b", "grab_down", "grab_up", "grab_knee": # 0 = he has him (grab), the throw begins (grab_..), the knee
			combat.close.luck = 0.99
			combat.close._wait = 0.0
			combat.close.reach(combat)
		"grabbed": combat.close.his_hands(combat, rival, s)
		"parry": combat._perform_deflect_parry(rival, s, false)
		"taken", "taken_heavy", "taken_kick", "answer", "answer_b", "answer_leg":
			combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
			s["feint_cd"] = 99.0
			if blow.begins_with("answer"):
				combat.parry_window_timer = 0.6
			s["telegraph_seq"] = 2 if blow in ["taken_heavy", "answer_b"] else 0
			s["combo_left"] = 1
			if blow in ["taken_kick", "answer_leg"]:
				s["blows"] = int(player.data_store.tuning_get("rival_kick_every", 4.0)) - 1
			combat._begin_telegraph(s, rival)
			s["state_timer"] = 0.3
			combat._rival_windup(s, str(s["swing_clip"]), 0.3)

func _lens(view_now: String) -> void:
	if view_now in ["game", "eyes"]: # the game's own camera, behind him or out of his eyes
		player.data_store.tuning["cam_view_lock"] = 2.0 if view_now == "eyes" else 1.0
		_own_cam_off()
		player.camera.make_current()
		return
	if opt.get("wide", "0") != "0": # both of them whole, from one place: throws
		var ahead: Vector3 = -player.visual_root.global_basis.z if _wide == Vector3.ZERO else _wide
		_wide = (ahead * Vector3(1.0, 0.0, 1.0)).normalized()
		_look_from(player.global_position + _wide.rotated(Vector3.UP, deg_to_rad(float(opt["wide"]))) * 5.2 + _wide * 0.6 + Vector3.UP * 0.5, player.global_position + _wide * 0.6 + Vector3.UP * 0.15, 40.0, 0.0)
		return
	var head: Vector3 = _head_of(rival if not str(opt["blow"]).begins_with("taken") else player)
	var way: Vector3 = (player.global_position - rival.global_position) * Vector3(1.0, 0.0, 1.0)
	way = way.normalized() if not str(opt["blow"]).begins_with("taken") else -way.normalized()
	if view_now.begins_with("face"): # before the face, wherever it looks
		var seen: Transform3D = combat.FaceHits.axes(combat.FaceHits.skeleton_of(combat._rival_model_root(rival) if not str(opt["blow"]).begins_with("taken") else player))
		var mid: Vector3 = seen * Vector3(0.0, 0.04, 0.04)
		_look_from(mid + seen.basis * (Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(view_now.trim_prefix("face"))))) * 0.95, mid, 26.0, 0.0)
		return
	var near: bool = opt.get("close", "0") == "1"
	var turn: float = {"side": 88.0, "side_b": -88.0, "quarter": 48.0, "quarter_b": -48.0, "front": 14.0}.get(view_now, 48.0)
	var from: Vector3 = way.rotated(Vector3.UP, deg_to_rad(turn)) * (0.95 if near else 3.1)
	var to: Vector3 = head + (way * 0.05 if near else way * 0.45 + Vector3.DOWN * 0.45)
	_look_from(to + from + Vector3.UP * (0.02 if near else 0.25), to, 32.0 if near else 40.0, 0.0)

func _head_of(who: Node3D) -> Vector3:
	var sk: Skeleton3D = combat.FaceHits.skeleton_of(who if who == player else combat._rival_model_root(who))
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin + Vector3.UP * 0.05

func _main() -> void:

	opt["set"] = "vrm_rival_model:%s+%s" % ["1" if not OS.get_cmdline_user_args().has("rival=15") else "15", str(opt["set"])] # two of him: the only face with a jaw of its own
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.data_store.tuning["vrm_blink_s"] = 60.0
	for pair in str(opt["set"]).split("+", false):
		if CombatData.TUNING_BOOLS.has(pair.get_slice(":", 0)):
			player.data_store.tuning[pair.get_slice(":", 0)] = pair.get_slice(":", 1) == "1"
	print("RIVAL ", combat._rival_model_root(rival).get_meta("v10_model_path", "?"), " slot ", player.data_store.tuning["vrm_rival_model"])
	var moments: PackedStringArray = str(opt.get("at", "-3,0,4,8,14")).split(",")
	for blow in str(opt.get("blow", "heavy")).split(","):
		opt["blow"] = blow
		for v in str(opt.get("views", "side,quarter")).split(","):
			combat.ai_mode = combat.AIMode.STATIC_BAG
			_lens(v if v in ["game", "eyes"] else "side") # his eyes need a moment to open
			await _marks(2.2 if not blow in ["parry", "grabbed"] else (1.6 if blow == "parry" else 1.0))
			var log_was: int = 0
			combat.contact_log.clear()
			_go(blow)
			var early: int = 0
			for m in moments:
				early = mini(early, int(m))
			var lands: int = 0 if blow == "parry" else (60 if blow.begins_with("grab_") else 18 if blow.begins_with("taken") or blow.begins_with("answer") else (22 if blow.begins_with("spin") else int(round(combat.windup_s(blow in ["heavy", "light3", "ko"]) * 60.0))))
			var began: int = Engine.get_process_frames()
			_landed = 0 if blow in ["parry", "grabbed"] else -1
			var i: int = 0
			while i < moments.size():
				await process_frame
				if _landed < 0 and combat.contact_log.size() > log_was:
					_landed = Engine.get_process_frames() - began
				var now: int = Engine.get_process_frames() - began - (_landed if _landed >= 0 else lands)
				_lens(v)
				if blow.begins_with("grab") and blow != "grabbed" and _landed < 0 and combat.close.holds():
					if blow == "grab" or combat.close.t > 0.25:
						_landed = Engine.get_process_frames() - began
						if blow != "grab":
							combat.close.gesture(combat, {"grab_side": Vector2.RIGHT, "grab_side_b": Vector2.LEFT, "grab_down": Vector2.DOWN, "grab_up": Vector2.UP, "grab_knee": Vector2.ZERO}[blow])

				if now >= int(moments[i]):
					await _save("%s_%s_%02d" % [blow, v, i])
					print("  frame %d after contact, clip %s, rival %s, stop %.2f" % [now, player.current_anim_clip, combat.pose_of(rival) if combat.has_method("pose_of") else "", player.hitstop_timer])
					i += 1
				if Engine.get_process_frames() - began > 200:
					break

	quit()
