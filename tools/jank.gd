extends "res://steps_test.gd"

# Why does a move look janky? Plays it as the game does and measures the poses that are really shown, both fighters, every picture:
#   POP    a joint changes its speed by so many cm from one picture to the next (a clean blow does that once, on the drawing that lands)
#   SLIDE  a foot on the floor that travels (cm in the whole phase)
#   HAND   how far the holding hands are from what they hold (worst and mean, cm)
#   IN     how deep limbs of one stand in the trunk of the other (cm)
#   STILL  pictures in which nothing moves although the game runs
#   godot --headless --path . --fixed-fps 60 --script res://tools/jank.gd -- [only=side,knee] [line=1] [set=motion_fps:60]
const JOINTS: Array[String] = ["Hips", "Chest", "Head", "Hand_L", "Hand_R", "Elbow_L", "Elbow_R", "Knee_L", "Knee_R", "Foot_L", "Foot_R"]
const MOVES: Array[String] = ["loose", "knee", "side", "side_b", "down", "up", "caught", "tossed", "spin", "spin_b", "kick", "answer", "answer_leg", "heavy", "light", "step", "leap", "about", "sweep", "rise", "air", "higher", "away", "dive"]
var _now: Dictionary = {}
var _rows: Array[Dictionary] = []
var opt: Dictionary = {}

func _main() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	await _ready_two()
	for pair in str(opt.get("set", "")).split("+", false):
		ds.tuning[pair.get_slice(":", 0)] = float(pair.get_slice(":", 1))
	player.active_skeleton.skeleton_updated.connect(_take.bind("me"))
	_skel(rival).skeleton_updated.connect(_take.bind("he"))
	for m in (str(opt["only"]).split(",") if opt.has("only") else PackedStringArray(MOVES)):
		_rows.clear()
		await _go(m)
		_tell(m)
	_restore()
	quit()

func _take(who: String) -> void:
	var skel: Skeleton3D = player.active_skeleton if who == "me" else _skel(rival)
	var out: Dictionary = {}
	for n in JOINTS:
		out[n] = skel.global_transform * skel.get_bone_global_pose(skel.find_bone(n)).origin
	if who == "me":
		out["fist_L"] = Touch.fist(skel, "L")
		out["fist_R"] = Touch.fist(skel, "R")
	else:
		out["Neck"] = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Neck")).origin
	_now[who] = out

func _log(pictures: int) -> void:
	for _i in range(pictures):
		await physics_frame
		await process_frame
		if not _now.has("me") or not _now.has("he"):
			continue
		var s: Dictionary = combat.target_stats[rival]
		var ap: AnimationPlayer = s["anim"]
		_rows.append({"me": _now["me"], "he": _now["he"], "phase": combat.close.phase, "clip": player.current_anim_clip, "at": player.active_anim_player.current_animation_position * 24.0, "his": str(ap.assigned_animation), "stop": player.hitstop_timer > 0.0, "tilt": rad_to_deg(combat._rival_model_root(rival).global_basis.y.angle_to(Vector3.UP)), "y": rival.global_position.y, "state": int(s["ai_state"])})

func _go(m: String) -> void:
	var s: Dictionary = combat.target_stats[rival]
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.close.luck = 0.99
	await _marks(1.0 if m in ["caught", "tossed"] else (4.6 if m == "dive" else 1.9))
	combat.close.reset(combat)
	if m in ["loose", "knee", "side", "side_b", "down", "up"]:
		combat.close.reach(combat)
		await _log(24)
		if m != "loose":
			combat.close.gesture(combat, {"knee": Vector2.ZERO, "side": Vector2.RIGHT, "side_b": Vector2.LEFT, "down": Vector2.DOWN, "up": Vector2.UP}[m])
		await _log(110)
	elif m in ["caught", "tossed"]:
		combat.close.his_hands(combat, rival, s)
		await _log(18)
		if m == "caught":
			combat.close.gesture(combat, Vector2.ZERO)
		await _log(100)
	elif m.begins_with("spin"):
		combat.half.key(combat, 1 if m == "spin_b" else -1)
		await _log(80)
	elif m in ["step", "leap"]:
		for _i in range(1 if m == "step" else 3):
			_flick(Vector2.DOWN)
			await _log(9)
		await _log(60)
	elif m == "about":
		player.steps.turn(player)
		await _log(40)
	elif m in ["sweep", "rise"]:
		combat.half.key_level(combat, -1 if m == "sweep" else 1)
		await _log(100)
	elif m in ["air", "higher", "away"]:
		combat.trigger_fast_swipe(Vector2.UP, 700.0)
		await _log(24)
		if m != "air":
			combat.trigger_fast_swipe(Vector2.UP if m == "higher" else Vector2.LEFT, 700.0)
		for i in range(130):
			if i % 14 == 0 and m == "air" and i < 50:
				combat.trigger_tap_attack()
			await _log(1)
	elif m == "dive":
		player._trigger_jump()
		await _log(18)
		combat.trigger_tap_attack()
		await _log(60)
	elif m in ["heavy", "light"]:
		_do("heavy" if m == "heavy" else "light 1")
		await _log(70)
	else: # his blows
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		s["feint_cd"] = 99.0
		s["telegraph_seq"] = 0
		s["combo_left"] = 1
		s["blows"] = int(ds.tuning["rival_kick_every"]) - 1 if m in ["kick", "answer_leg"] else 0
		combat._begin_telegraph(s, rival)
		s["state_timer"] = 0.3
		combat._rival_windup(s, str(s["swing_clip"]), 0.3)
		if m.begins_with("answer"):
			combat.parry_window_timer = 0.6
		await _log(80)
	combat.ai_mode = combat.AIMode.STATIC_BAG

func _tell(m: String) -> void:
	print("== ", m)
	var phases: Array = combat.close.Phase.keys()
	var pops: Array = []
	var slide: Dictionary = {}
	var hand: Dictionary = {}
	var deep: Dictionary = {}
	var still: Dictionary = {}
	for i in range(1, _rows.size()):
		var r: Dictionary = _rows[i]
		var key: String = str(phases[int(r["phase"])])
		var moved: float = 0.0
		for who in ["me", "he"]:
			for n in JOINTS:
				var p1: Vector3 = _rows[i - 1][who][n]
				var p2: Vector3 = r[who][n]
				moved = maxf(moved, p1.distance_to(p2))
				if i > 1 and n in ["Hips", "Chest", "Head", "Hand_L", "Hand_R", "Foot_L", "Foot_R"]:
					var jerk: float = (p2 - p1 * 2.0 + (_rows[i - 2][who][n] as Vector3)).length() * 100.0
					if jerk > 14.0:
						pops.append([jerk, i, who, n, key, r["clip"], r["his"], r["at"]])
				if n.begins_with("Foot") and p1.y < 0.17 and p2.y < 0.17:
					var k: String = "%s %s" % [who, key]
					slide[k] = float(slide.get(k, 0.0)) + Vector2(p2.x - p1.x, p2.z - p1.z).length() * 100.0
		if moved < 0.0015 and not bool(r["stop"]):
			still[key] = int(still.get(key, 0)) + 1
		if key in ["HOLD", "THROW"]:
			var l: float = (r["me"]["fist_L"] as Vector3).distance_to(r["he"]["Elbow_R"]) * 100.0
			var h: float = (r["me"]["fist_R"] as Vector3).distance_to(r["he"]["Neck"]) * 100.0
			var was: Array = hand.get(key, [0.0, 0.0, 0.0, 0])
			hand[key] = [maxf(was[0], l), maxf(was[1], h), was[2] + maxf(l, h), was[3] + 1]
		for pair in [["me", "he"], ["he", "me"]]:
			for n in ["Head", "Knee_L", "Knee_R", "Foot_L", "Foot_R", "Hips", "Chest", "Elbow_L", "Elbow_R"]:
				var on: Vector3 = Geometry3D.get_closest_point_to_segment(r[pair[0]][n], r[pair[1]]["Hips"], r[pair[1]]["Chest"])
				var d: float = (0.15 - on.distance_to(r[pair[0]][n])) * 100.0
				if d > float(deep.get(key, [2.0])[0]):
					deep[key] = [d, "%s's %s @%d" % [pair[0], n, i]]
		if opt.has("line"):
			print("  %3d %-6s %-12s %4.1f | %-10s tilt %3.0f y %.2f st %d%s | hips %.2f %.2f gap %.2f | feet me %.2f %.2f he %.2f %.2f" % [i, key, r["clip"], r["at"], r["his"], r["tilt"], r["y"], r["state"], " STOP" if r["stop"] else "", r["me"]["Hips"].y, r["he"]["Hips"].y, Vector2(r["me"]["Hips"].x - r["he"]["Hips"].x, r["me"]["Hips"].z - r["he"]["Hips"].z).length(), r["me"]["Foot_L"].y, r["me"]["Foot_R"].y, r["he"]["Foot_L"].y, r["he"]["Foot_R"].y])
	var best: Dictionary = {} # the worst joint of each picture
	for p in pops:
		var id: String = "%d %s" % [p[1], p[2]]
		if not best.has(id) or float(best[id][0]) < float(p[0]):
			best[id] = p
	var list: Array = best.values()
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for p in list.slice(0, int(opt.get("top", "7"))):
		print("  POP %3.0f cm  picture %d  %s %s  %s  mine %s @%.1f  his %s" % [p[0], p[1], p[2], p[3], p[4], p[5], p[7], p[6]])
	print("  POPS %d   SLIDE %s   HAND %s   IN %s   STILL %s" % [best.size(), _short(slide), str(hand.keys().map(func(k: String) -> String: return "%s arm %.0f neck %.0f mean %.0f" % [k, hand[k][0], hand[k][1], hand[k][2] / hand[k][3]])), str(deep), str(still)])

func _short(d: Dictionary) -> String:
	var out: PackedStringArray = []
	for k in d:
		if float(d[k]) > 4.0:
			out.append("%s %.0f" % [k, d[k]])
	return ", ".join(out)
