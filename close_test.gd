extends "res://hits_test.gd"

# Gate [46]: hand to hand (close_fight.gd, switch "close_fight").
#   the pad rests and goes up: he has him, his hands are on collar and arm; a tap is a knee, a pull throws him to that side, into the floor or up
#   the finger that stays down after a perfect parry keeps the wrist; held too long he bursts loose; out of reach the hands close on nothing
#   the rival reaches too: a dash evades it, a parry turns it round, a swipe in time gets the player out, else he is thrown and hurt
#   the slider "gore": clean, ink, red blood that stays on him, broken bones he sets himself; pulled down it is all gone at once
#   nobody ends inside the other or under the floor, and with the switch off nothing of it exists
var _near: float = 9.0
var _low: float = 9.0

func _main() -> void:
	await _ready_two()
	await _throws()
	await _smooth()
	await _others()
	await _his()
	await _gore()
	_restore()
	print("CLOSE_TEST_PASS" if fails == 0 else "CLOSE_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

func _ready_two() -> void:
	await _ticks(40)
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	studio = root.find_child("DevStudio", true, false)
	ds = player.data_store
	ds.tuning["studio_me"] = 0.0 # his own body and plates are measured here; the studio bodies have studio/studio_test.gd
	ds.tuning["studio_rival"] = 0.0
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["vrm_model"] = 1.0
	ds.tuning["vrm_rival_model"] = 1.0
	ds.tuning["quality_tier"] = 4.0
	ds.tuning["immortal_mode"] = false
	ds.tuning["rival_hp_mult"] = 40.0
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	combat.seat_rival_slot(-1)
	rival = combat.primary_rival()
	await _ticks(20)
	combat.ai_mode = combat.AIMode.STATIC_BAG

# The pad: down, a rest, then the way of the finger in steps of one picture.
func _press(at: Vector2) -> void:
	combat.right_touch_id = 7
	combat._start_right_orb(at)

func _move(from: Vector2, to: Vector2, pictures: int) -> void:
	for i in range(pictures):
		combat._drag_right_orb(from.lerp(to, float(i + 1) / float(pictures)))
		await _ticks(1)

func _lift(at: Vector2) -> void:
	combat.right_touch_id = -1
	combat._release_right_orb(at)

func _grab(gap: float = 1.8) -> bool: # by the finger, as in the game; leaves it down
	await _marks(gap)
	combat.close.luck = 0.99
	_press(Vector2(900.0, 500.0))
	combat._atk_down_ms -= 400 # it has been resting
	await _ticks(4)
	await _move(Vector2(900.0, 500.0), Vector2(900.0, 440.0), 3)
	for _i in range(30):
		if combat.close.holds():
			return true
		await _ticks(1)
	return false

func _watch(pictures: int) -> void:
	for _i in range(pictures):
		var gap: Vector3 = rival.global_position - player.global_position
		if absf(gap.y) < 0.6:
			_near = minf(_near, Vector2(gap.x, gap.z).length())
		_low = minf(_low, minf(rival.global_position.y, player.global_position.y))
		await _ticks(1)

func _throws() -> void:
	var got: bool = await _grab()
	await _ticks(12)
	await player.active_skeleton.skeleton_updated
	var his: Skeleton3D = _skel(rival)
	var collar: Vector3 = his.global_transform * his.get_bone_global_pose(his.find_bone("Neck")).origin
	var arm: Vector3 = his.global_transform * his.get_bone_global_pose(his.find_bone("Elbow_R")).origin
	var on_collar: float = Touch.fist(player.active_skeleton, "R").distance_to(collar) * 100.0
	var on_arm: float = Touch.fist(player.active_skeleton, "L").distance_to(arm) * 100.0
	check(got and on_collar < 17.0 and on_arm < 8.0, "out of the guard and up: he has him, one hand %.0f cm from the neck, one %.0f cm from the elbow" % [on_collar, on_arm])
	_lift(Vector2(900.0, 440.0))
	var s: Dictionary = combat.target_stats[rival]
	var hp: float = s["hp"]
	_press(Vector2(900.0, 500.0))
	_lift(Vector2(900.0, 500.0))
	# The poses as they are shown, which only stand while a skeleton says so.
	var seen: Dictionary = {"cap": Vector3.INF, "gap": INF, "before": 999.0, "bow": -999.0}
	var mine: Skeleton3D = player.active_skeleton
	var my_knee: Callable = func() -> void: seen["cap"] = mine.global_transform * mine.get_bone_global_pose(mine.find_bone("Knee_R")).origin
	var his_belly: Callable = func() -> void:
		if float(s["hp"]) < hp:
			if seen["gap"] == INF:
				seen["gap"] = float(Touch.nearest(his, seen["cap"])["gap"]) * 100.0
				seen["high"] = ((seen["cap"] as Vector3) - his.global_transform * his.get_bone_global_pose(his.find_bone("Hips")).origin).y
			seen["bow"] = maxf(seen["bow"], _bow(his))
		else:
			seen["before"] = _bow(his)
	mine.skeleton_updated.connect(my_knee)
	his.skeleton_updated.connect(his_belly)
	await _watch(28)
	mine.skeleton_updated.disconnect(my_knee)
	his.skeleton_updated.disconnect(his_belly)
	check(seen["gap"] <= 9.0, "the knee is on him in the picture that hurts (%.1f cm from the bone in it, %.2f m over his hips)" % [seen["gap"], seen.get("high", 9.0)])
	check(seen["bow"] - seen["before"] > 25.0, "... and he folds over it (by %.0f degrees)" % (seen["bow"] - seen["before"]))
	check(float(s["hp"]) < hp and combat.close.holds(), "a tap is a knee and he still has him (%.0f)" % (hp - float(s["hp"])))
	for row in [["side", Vector2.RIGHT], ["side", Vector2.LEFT], ["down", Vector2.DOWN], ["up", Vector2.UP]]:
		got = await _grab()
		hp = s["hp"]
		var from := Vector2(900.0, 440.0)
		await _move(from, from + (row[1] as Vector2) * 90.0, 6)
		_lift(from + (row[1] as Vector2) * 90.0)
		var was: Vector3 = player.global_position
		var top: float = 0.0
		var away := Vector3.ZERO
		for _i in range(90):
			await _watch(1)
			top = maxf(top, rival.global_position.y)
			if (rival.global_position - was).length() > away.length():
				away = rival.global_position - was
		var right: float = away.x # he looked along -Z
		var ok: bool = got and str(combat.close.said) == "threw " + str(row[0]) and float(s["hp"]) < hp
		if row[0] == "side":
			ok = ok and right * float(row[1].x) > 3.0
		elif row[0] == "up":
			ok = ok and top > 2.6
		else:
			ok = ok and away.length() < 3.0
		check(ok, "pulled %s: %s, %.0f damage, %.1f m to the right, %.1f m high" % [str(row[1]), combat.close.said, hp - float(s["hp"]), right, top])
		await _ticks(60)
		check(not combat.close.busy() and not s.has("lie_down") and not s.has("model_basis"), "and both stand again")

# Nobody jumps from one picture to the next, sinks into the floor or is tipped over like a plank: thrown, on the floor and up again it is all drawn.
func _smooth() -> void:
	var his: Skeleton3D = combat.FaceHits.skeleton_of(combat._rival_model_root(rival))
	var seen: Dictionary = {}
	var look: Callable = func() -> void:
		if int(seen["frame"]) == Engine.get_physics_frames():
			return
		seen["frame"] = Engine.get_physics_frames()
		for bone: String in ["Hips", "Chest", "Head", "Foot_L", "Foot_R", "Hand_L", "Hand_R"]:
			var at: Vector3 = his.global_transform * his.get_bone_global_pose(his.find_bone(bone)).origin
			seen["low"] = minf(seen["low"], at.y)
			var way: Array = seen.get(bone, [])
			way.append(at)
			if way.size() > 3:
				way.pop_front()
			seen[bone] = way
			if way.size() == 3 and bone in ["Hips", "Chest", "Head"]:
				var jerk: float = ((way[2] as Vector3) - way[1] - ((way[1] as Vector3) - way[0])).length() * 100.0
				if jerk > float(seen["jump"]):
					seen["jump"] = jerk
					seen["who"] = "%s in %s" % [bone, (combat.target_stats[rival]["anim"] as AnimationPlayer).assigned_animation]
		seen["tip"] = maxf(seen["tip"], rad_to_deg(his.global_basis.y.normalized().angle_to(Vector3.UP)))
	for row in [["side", Vector2.RIGHT], ["down", Vector2.DOWN], ["up", Vector2.UP], ["knee", Vector2.ZERO]]:
		var got: bool = await _grab()
		seen.clear()
		seen.merge({"jump": 0.0, "low": 9.0, "tip": 0.0, "frame": -1, "who": ""})
		his.skeleton_updated.connect(look)
		combat.close.gesture(combat, row[1])
		await _watch(150 if str(row[0]) != "knee" else 40)
		his.skeleton_updated.disconnect(look)
		_lift(Vector2(900.0, 440.0))
		check(got and float(seen["jump"]) < 55.0 and float(seen["low"]) > -0.02 and float(seen["tip"]) < 16.0, "%s: he never jumps (%.0f cm from one picture to the next at most, %s), nothing of him is under the floor (%.2f m), no plank (%.0f degrees)" % [row[0], seen["jump"], seen["who"], seen["low"], seen["tip"]])

func _others() -> void:
	var got: bool = await _grab()
	await _ticks(100)
	_lift(Vector2(900.0, 440.0))
	check(got and combat.close.said == "loose" and not combat.close.busy(), "held too long he bursts loose (%s)" % combat.close.said)
	got = await _grab(6.0)
	_lift(Vector2(900.0, 440.0))
	check(not got and combat.close.said == "missed", "from six metres the hands close on nothing (%s)" % combat.close.said)
	await _ticks(40)
	# A swipe without the rest before it is the blow it always was.
	await _marks(1.6)
	combat.close.said = ""
	_press(Vector2(900.0, 500.0))
	await _move(Vector2(900.0, 500.0), Vector2(900.0, 440.0), 3)
	_lift(Vector2(900.0, 440.0))
	await _ticks(20)
	check(combat.close.said == "" and not combat.contact_log.is_empty(), "a quick swipe up is still the uppercut")
	await _ticks(40)
	for stays in [true, false]: # the finger after a perfect parry
		await _met(stays)
		check((combat.close.said == "caught his arm") == stays, "a perfect parry, the finger %s: %s" % ["stays down" if stays else "has lifted", combat.close.said if stays else "the counter"])
		_lift(Vector2(900.0, 500.0))
		await _ticks(60)
	ds.tuning["close_fight"] = false
	got = await _grab()
	_lift(Vector2(900.0, 440.0))
	check(not got and not combat.close.busy(), "switched off there is none of it")
	ds.tuning["close_fight"] = true
	await _ticks(40)

func _met(stays: bool) -> void:
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	ds.tuning["rival_grab"] = 0.0
	await _marks(1.5)
	combat.close.said = ""
	var s: Dictionary = combat.target_stats[rival]
	s["feint_cd"] = 99.0
	s["telegraph_seq"] = 0
	s["combo_left"] = 1
	combat._begin_telegraph(s, rival)
	s["state_timer"] = 0.3
	combat._rival_windup(s, str(s["swing_clip"]), 0.3)
	await _ticks(12)
	_press(Vector2(900.0, 500.0))
	for i in range(40):
		combat.parry_window_timer = maxf(combat.parry_window_timer, 0.05) if combat._answer_td == null else combat.parry_window_timer
		await _ticks(1)
		if player.hitstop_timer > 0.0 and not stays and combat.right_touch_id != -1:
			combat.right_touch_id = -1
		if combat.close.busy():
			break
	combat.ai_mode = combat.AIMode.STATIC_BAG
	ds.tuning["rival_grab"] = 0.16

func _his() -> void:
	var s: Dictionary = combat.target_stats[rival]
	for what in ["nothing", "swipe", "dash", "parry", "blow"]:
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		await _marks(1.5)
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		combat.close.said = ""
		combat.close.luck = 0.0
		combat.close._his_wait = 0.0
		player.hp = player.max_hp
		var began: bool = combat.close.he_reaches(combat, rival, s)
		combat.close.luck = 0.99
		var warned: float = float(s["state_timer"])
		if what == "dash":
			await _ticks(int(warned * 60.0) - 1)
			player.trigger_dash(Vector3.RIGHT)
		elif what == "parry":
			await _ticks(int(warned * 60.0) - 5)
			combat.set_pc_guard(true)
		elif what == "blow":
			await _ticks(4)
			combat.trigger_tap_attack()
		for _i in range(60 if what != "blow" else 30):
			if combat.close.said != "":
				break
			await _watch(1)
		var first: String = combat.close.said
		if what == "swipe":
			await _ticks(10)
			combat.trigger_fast_swipe(Vector2.LEFT, 500.0)
		if what != "blow":
			await _watch(70)
		combat.set_pc_guard(false)
		var hurt: float = player.max_hp - player.hp
		match what:
			"nothing": check(began and first == "caught" and combat.close.said == "tossed" and hurt > 50.0 and player.global_position.y > 0.6, "he reaches, holds and throws (%.2f s of warning, %.0f damage)" % [warned, hurt])
			"swipe": check(began and first == "caught" and combat.close.said == "escaped" and hurt <= 0.0, "a swipe in time gets out of his hands (%s)" % combat.close.said)
			"dash": check(began and first != "caught" and hurt <= 0.0, "a dash slips his hands (%s)" % ("evaded" if first == "evaded" else "out of his reach"))
			"parry": check(began and first == "turned" and hurt <= 0.0, "a parry turns it round (%s)" % first)
			"blow": check(began and first == "" and hurt <= 0.0, "a blow is faster than his hands")
		combat.ai_mode = combat.AIMode.STATIC_BAG
		await _ticks(50)
	check(_near > 0.5 and _low > 0.6, "nobody stands in the other or under the floor (nearest %.2f m, lowest %.2f m)" % [_near, _low])

# One heavy blow on the face, one on the body and a slam, at each step of the slider.
func _gore() -> void:
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var fx: Node3D = player.fight_director.impacts
	var gore: RefCounted = player.fight_director.gore
	var skin: ShaderMaterial = _skel(rival).get_node("TargetFace").material
	var cloth: ShaderMaterial = skin.get_meta("body")
	var rows: Array[Dictionary] = []
	for much: float in gore.STEPS:
		ds.tuning["gore"] = much
		gore.wipe()
		fx.clear()
		await _marks(1.4)
		_do("heavy")
		var drops: int = 0
		for _i in range(40):
			await _ticks(1)
			drops = maxi(drops, fx.live_count(fx.drops))
		var red: Variant = skin.get_shader_parameter("bleed") # the next round begins clean
		await _ticks(40)
		gore.struck(combat._rival_model_root(rival), rival.global_position + Vector3(0.0, 0.3, 0.15), true)
		await _grab()
		combat.close.gesture(combat, Vector2.DOWN)
		_lift(Vector2(900.0, 440.0))
		for _i in range(50):
			await _ticks(1)
			if combat.close.said == "threw down":
				break
		await _ticks(12)
		var bent: float = 0.0
		if gore.broken != "":
			await _skel(rival).skeleton_updated
			bent = _joint(_skel(rival), gore.broken)
		var stain: Variant = cloth.get_shader_parameter("tg_blood")
		rows.append({"drops": drops, "pools": fx.live_count(fx.splats), "face": red != null and red != Vector4.ZERO, "body": stain != null and (stain as Color).a > 0.0, "bone": gore.broken, "bent": bent})
		await _ticks(110)
		if much == 1.0:
			var whole: String = str(_skel(rival).get_node("TargetFlinch").broken_bone)
			check(whole == "", "FULL: he has set the bone again when he stands")
	check(rows[0]["drops"] == 0 and rows[0]["pools"] == 0 and not rows[0]["face"] and not rows[0]["body"] and rows[0]["bone"] == "", "CLEAN: nothing at all (%s)" % str(rows[0]))
	check(rows[1]["drops"] > 0 and rows[1]["pools"] > 0 and not rows[1]["face"] and not rows[1]["body"] and rows[1]["bone"] == "", "INK: drops and pools, nothing on him (%s)" % str(rows[1]))
	check(rows[2]["drops"] > rows[1]["drops"] and rows[2]["face"] and rows[2]["body"] and rows[2]["bone"] == "", "BLOOD: more, and it stays on face and body (%s)" % str(rows[2]))
	check(rows[3]["drops"] > rows[2]["drops"] and rows[3]["bone"] != "" and rows[3]["bent"] > 60.0, "FULL: the slam breaks a bone (%s)" % str(rows[3]))
	ds.tuning["gore"] = 0.0
	await _ticks(3)
	check(fx.live_count(fx.splats) == 0 and skin.get_shader_parameter("bleed") == Vector4.ZERO and (cloth.get_shader_parameter("tg_blood") as Color).a == 0.0, "pulled down in the middle of a fight it is gone at once")
	ds.tuning["gore"] = 0.35

func _joint(skel: Skeleton3D, bone: String) -> float: # degrees between the two halves of the limb
	var up: Vector3 = skel.get_bone_global_pose(skel.find_bone(bone.replace("Elbow", "Arm").replace("Knee", "Hip"))).origin
	var mid: Vector3 = skel.get_bone_global_pose(skel.find_bone(bone)).origin
	var low: Vector3 = skel.get_bone_global_pose(skel.find_bone(bone.replace("Elbow", "Hand").replace("Knee", "Foot"))).origin
	return rad_to_deg((mid - up).angle_to(low - mid))

# How far he is bent toward the player, hips to neck, in degrees.
func _bow(skel: Skeleton3D) -> float:
	var up: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Neck")).origin - skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hips")).origin
	var to_me: Vector3 = ((player.global_position - rival.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	return rad_to_deg(atan2(up.dot(to_me), up.y))
