extends "res://close_test.gd"

# Gate [47]: the newer moves of the solo fight.
#   half_swipe.gd   up and back = looks high, sweeps the feet; down and back = looks low, up under the chin
#   air_fight.gd    blows, the axe, the kick up and aside while both are in the air; jump after him; a kick down at one who stands
#   swipe_steps.gd  one flick back is a step, two a dash, three a leap over backwards; ahead he runs on by himself; out and straight back turns him round
#   borrowed_moves.gd  the other ten fighters have all of this in their own bodies, with their own stance and blows

func _main() -> void:
	await _ready_two()
	await _flicks()
	await _runs_on()
	await _turns()
	await _signs()
	await _levels()
	await _aloft()
	await _dives()
	await _for_all()
	_restore()
	print("STEPS_TEST_PASS" if fails == 0 else "STEPS_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

# The left thumb, through the game's own way for touches.
func _left(points: Array, seconds: float) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 3
	down.position = points[0]
	down.pressed = true
	player._unhandled_input(down)
	for i in range(1, points.size()):
		var drag := InputEventScreenDrag.new()
		drag.index = 3
		drag.position = points[i]
		player._unhandled_input(drag)
	player.left_touch_start_time -= seconds
	var up := InputEventScreenTouch.new()
	up.index = 3
	up.position = points[points.size() - 1]
	up.pressed = false
	player._unhandled_input(up)

func _flick(way: Vector2) -> void:
	var from := Vector2(260.0, 460.0)
	_left([from, from + way * 45.0, from + way * 90.0], 0.07)

func _marks(gap: float) -> void:
	await super(gap)
	await _ticks(24) # no dash of before still cools down
	player.left_flick_times.clear() # counted by the clock on the wall, which these tests outrun

func _gap() -> float:
	var to: Vector3 = rival.global_position - player.global_position
	return Vector2(to.x, to.z).length()

func _flicks() -> void:
	await _marks(3.0)
	var start: float = _gap()
	_flick(Vector2.DOWN)
	await _ticks(2)
	var evades: bool = player.dash_evades()
	var clip: String = player.current_anim_clip
	await _ticks(26)
	var one: float = _gap() - start
	check(clip.begins_with("step_b") and evades and one > 1.2 and one < 3.2, "one flick back: a step of %.1f m that slips a blow" % one)
	await _marks(3.0)
	start = _gap()
	_flick(Vector2.DOWN)
	await _ticks(9)
	_flick(Vector2.DOWN)
	await _ticks(3)
	clip = player.current_anim_clip
	await _ticks(36)
	var two: float = _gap() - start
	check(clip.begins_with("dash_b") and two > one + 2.0, "two: a dash back, %.1f m in all" % two)
	await _marks(3.0)
	start = _gap()
	var high: float = 0.0
	var turned: float = 0.0
	var floor_y: float = player.global_position.y
	for _i in range(3):
		_flick(Vector2.DOWN)
		await _ticks(9)
	clip = player.current_anim_clip
	var slips: bool = player.dash_evades()
	for _i in range(60):
		high = maxf(high, player.global_position.y - floor_y)
		var up: float = (player.active_skeleton.global_basis * player.active_skeleton.get_bone_global_pose(player.active_skeleton.find_bone("Hips")).basis.orthonormalized()).y.normalized().y
		turned = minf(turned, up)
		await _ticks(1)
	check(clip.begins_with("leap_b") and slips and high > 1.0 and high < 2.6 and turned < -0.8, "three: a leap over backwards, %.1f m high, head down on the way, %.1f m from him" % [high, _gap()])
	check(not player.steps.leaping and player.is_on_floor() and player.is_locked_on, "... and he stands again and has never let go of him")
	await _marks(3.0)
	_flick(Vector2.DOWN)
	await _ticks(50)
	_flick(Vector2.DOWN)
	await _ticks(2)
	check(player.current_anim_clip.begins_with("step_b"), "a flick after a pause is a step again")
	await _marks(3.0)
	_flick(Vector2.RIGHT)
	await _ticks(2)
	check(player.current_anim_clip.begins_with("dash_") and not player.dash.short, "a flick aside is the dash it was (%s)" % player.current_anim_clip)
	ds.tuning["swipe_steps"] = false
	await _marks(3.0)
	_flick(Vector2.DOWN)
	await _ticks(2)
	check(player.current_anim_clip.begins_with("dash_b"), "switched off, a flick back is the dash back (%s, %d, %.2f)" % [player.current_anim_clip, player.state, player.dash_cd_timer])
	ds.tuning["swipe_steps"] = true

func _runs_on() -> void:
	await _marks(16.0)
	_flick(Vector2.UP)
	await _ticks(36)
	var fast: float = Vector2(player.velocity.x, player.velocity.z).length()
	check(player.steps.running and fast > 5.0, "a flick ahead: after the dash he runs on by himself (%.1f m/s)" % fast)
	for _i in range(200):
		await _ticks(1)
		if not player.steps.running:
			break
	await _ticks(30)
	check(not player.steps.running and _gap() > 1.4 and _gap() < 4.2, "... and stops before the rival (%.1f m)" % _gap())
	await _marks(16.0)
	_flick(Vector2.UP)
	await _ticks(40)
	_left([Vector2(260.0, 460.0), Vector2(262.0, 460.0)], 0.5)
	await _ticks(2)
	check(not player.steps.running, "a touch of the left half ends it")

# Hand signs ask for both thumbs: no step, no turn and no running on out of them.
func _signs() -> void:
	await _marks(12.0)
	_flick(Vector2.UP)
	await _ticks(20)
	var ran: bool = player.steps.running
	while not player.is_on_floor() or player.state == player.MoveState.DASH:
		await _ticks(1)
	var began: bool = combat.signs.begin(combat)
	await _ticks(30)
	var at: Vector3 = player.global_position
	for way: Vector2 in [Vector2.DOWN, Vector2.DOWN, Vector2.UP]:
		_flick(way)
		await _ticks(4)
	var still: bool = (player.global_position - at).length() < 0.3 and player.state != player.MoveState.DASH and player.steps.turning == 0.0
	combat.signs.toggle(combat)
	await _ticks(20)
	check(ran and began and still and not player.steps.running and (player.global_position - at).length() < 0.4, "while he signs the left thumb makes no step, and he does not run on afterwards")

func _turns() -> void:
	await _marks(4.0)
	var yaw: float = player.cam_rot_y
	var a := Vector2(260.0, 460.0)
	var jumped: bool = false
	_left([a, a + Vector2(0, -50), a + Vector2(2, -100), a + Vector2(4, -50), a + Vector2(5, 0)], 0.22)
	var most: float = 0.0
	var before: float = player.cam_rot_y
	for _i in range(40):
		await _ticks(1)
		jumped = jumped or player.velocity.y > 1.0
		most = maxf(most, absf(player.cam_rot_y - before))
		before = player.cam_rot_y
	var to: Vector3 = (rival.global_position - player.global_position).normalized()
	check(absf(absf(rad_to_deg(angle_difference(deg_to_rad(yaw), deg_to_rad(player.cam_rot_y)))) - 180.0) < 12.0 and not jumped and not player.is_locked_on, "out and straight back in one stroke: he has turned round (view by %.0f degrees, at most %.0f in a picture), no jump" % [player.cam_rot_y - yaw, most])
	check((player.visual_root.global_basis * Vector3(0, 0, -1)).dot(to) < -0.6 or (player.visual_root.global_basis * Vector3(0, 0, 1)).dot(to) < -0.6, "... the body with it (%.2f)" % (player.visual_root.global_basis * Vector3(0, 0, -1)).dot(to))
	_left([a, a + Vector2(0, -50), a + Vector2(2, -100), a + Vector2(4, -50), a + Vector2(5, 0)], 0.22)
	await _ticks(40)
	check(player.is_locked_on and player.lock_target == rival, "once more: he faces the rival and has him in his eye again")

# ---- high and low
func _half(way: float) -> void: # the right thumb: out, back, off
	var a := Vector2(900.0, 460.0)
	_press(a)
	await _move(a, a + Vector2(0.0, way * 60.0), 5)
	await _move(a + Vector2(0.0, way * 60.0), a, 4)
	_lift(a)

func _levels() -> void:
	for believes: bool in [true, false]:
		for way: float in [-1.0, 1.0]:
			await _marks(1.7)
			combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
			var s: Dictionary = combat.target_stats[rival]
			s["state_timer"] = 9.0
			combat.half.luck = 0.99 if believes else 0.0
			combat.half.seen_through = 1 # the next one he covers
			var hp: float = s["hp"]
			await _half(way)
			var fake: String = ""
			var blow: String = ""
			var his: Array[String] = []
			var top: float = 0.0
			var lay: bool = false
			for _i in range(70):
				await _ticks(1)
				s["gap_cd"] = 9.0
				if int(s["ai_state"]) in [combat.AIState.IDLE, combat.AIState.PURSUIT]:
					s["state_timer"] = maxf(float(s["state_timer"]), 1.0)
				var mine: String = player.current_anim_clip.trim_suffix("_fpp")
				fake = mine if mine.begins_with("fake") else fake
				blow = mine if mine in ["sweep", "rise"] else blow
				var clip: String = str((s["anim"] as AnimationPlayer).assigned_animation)
				if his.is_empty() or his[-1] != clip:
					his.append(clip)
				top = maxf(top, rival.global_position.y)
				lay = lay or s.has("on_floor")
			var lost: float = hp - float(s["hp"])
			if way < 0.0:
				check(fake == "fake_high" and blow == "sweep" and (lay == believes) and (lost > 40.0) == believes, "up and back, he %s: %s, then the %s, %.0f lost, on his back: %s (he: %s)" % ["looks high" if believes else "sees through it", fake, blow, lost, lay, his])
			else:
				check(fake == "fake_low" and blow == "rise" and (top > 2.4) == believes and (lost > 40.0) == believes, "down and back, he %s: %s, then the %s, %.0f lost, thrown up to %.1f m (he: %s)" % ["looks low" if believes else "sees through it", fake, blow, lost, top - 1.0, his])
			combat.half.luck = -1.0
			combat.ai_mode = combat.AIMode.STATIC_BAG
	await _marks(1.7)
	var a := Vector2(900.0, 460.0)
	_press(a)
	await _move(a, a + Vector2(0.0, -110.0), 5)
	_lift(a + Vector2(0.0, -110.0))
	var seen: String = ""
	for _i in range(12):
		await _ticks(1)
		seen = "fake" if player.current_anim_clip.begins_with("fake") else seen
	check(seen == "" and rival.global_position.y > 1.05, "a plain swipe up shows no fake and still throws him up")
	await _marks(1.7)
	ds.tuning["level_fakes"] = false
	await _half(-1.0)
	await _ticks(20)
	check(player.current_anim_clip != "sweep", "switched off there is no sweep (%s)" % player.current_anim_clip)
	ds.tuning["level_fakes"] = true

# ---- in the air
func _up() -> void:
	await _marks(1.7)
	combat.trigger_fast_swipe(Vector2.UP, 700.0)
	for _i in range(30):
		await _ticks(1)
		if combat.air.paired(combat):
			return

func _aloft() -> void:
	await _up()
	var s: Dictionary = combat.target_stats[rival]
	check(combat.air.paired(combat), "the launcher: both are in the air (%.1f and %.1f m)" % [player.global_position.y - 1.0, rival.global_position.y - 1.0])
	var clips: Array[String] = []
	var his: Array[String] = []
	var lows: float = 9.0
	var hits: int = 0
	var hp: float = s["hp"]
	var apart: float = 0.0
	var ended: bool = false
	for i in range(150):
		ended = ended or combat.air.over
		if i % 14 == 0 and not ended:
			combat.trigger_tap_attack()
		await _ticks(1)
		var mine: String = player.current_anim_clip.trim_suffix("_fpp")
		if mine.begins_with("air_") and (clips.is_empty() or clips[-1] != mine):
			clips.append(mine)
		var clip: String = str((s["anim"] as AnimationPlayer).assigned_animation)
		if his.is_empty() or his[-1] != clip:
			his.append(clip)
		if float(s["hp"]) < hp:
			hp = s["hp"]
			hits += 1
			lows = minf(lows, rival.global_position.y - 1.0)
			apart = maxf(apart, absf(rival.global_position.y - player.global_position.y))
	check(clips == (["air_1", "air_2", "air_3", "air_down"] as Array[String]) and hits == 4, "four taps up there: %s, %d hits, the lowest at %.1f m, never more than %.2f m over each other" % [clips, hits, lows, apart])
	check(his.has("air_hurt") and his.has("air_hurt_b") and his.has("air_hurt_c") and his.has("air_fall") and his.has("down") and his.has("getup"), "he has a body for each of them and gets up from the floor: %s" % [his])
	await _ticks(40)
	check(player.is_on_floor() and combat.air.count == 0 and not combat.air.over, "back on the floor the row is ready again")
	await _up()
	var y: float = rival.global_position.y
	combat.trigger_fast_swipe(Vector2.UP, 700.0)
	var top: float = 0.0
	for _i in range(50):
		await _ticks(1)
		top = maxf(top, rival.global_position.y)
	check(combat.air.lifted and top > y + 0.8, "a swipe up kicks him higher (%.1f m more)" % (top - y))
	await _up()
	var from: Vector3 = rival.global_position
	combat.trigger_fast_swipe(Vector2.LEFT, 700.0)
	await _ticks(70)
	var went: Vector3 = (rival.global_position - from) * Vector3(1, 0, 1)
	var left: Vector3 = ((from - player.global_position) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP) * -1.0
	check(combat.air.said == "side" and went.length() > 2.5 and went.normalized().dot(left) > 0.3, "a swipe to the side: he flies that way (%.1f m)" % went.length())
	await _up()
	combat.trigger_fast_swipe(Vector2.DOWN, 700.0)
	await _ticks(45)
	check(combat.air.said == "down" and s.has("on_floor") and rival.global_position.y < 1.1, "a swipe down: the axe, he lies on the floor")
	# Thrown up alone: after him.
	await _marks(2.6)
	s["vel"] = Vector3(0.0, 13.0, 0.0)
	s["ai_state"] = combat.AIState.LAUNCHED
	s["state_timer"] = 1.2
	rival.global_position.y = 1.2
	await _ticks(14)
	player._trigger_jump()
	await _ticks(20)
	check(combat.air.paired(combat) and _gap() < 1.7, "jump, while he hangs up there: up to him (%.1f m apart, %.1f m high)" % [_gap(), player.global_position.y - 1.0])
	combat.trigger_tap_attack()
	await _ticks(14)
	check(combat.air.said == "1", "... and the first blow lands")
	ds.tuning["air_fight"] = false
	await _up()
	combat.trigger_tap_attack()
	await _ticks(3)
	check(not player.current_anim_clip.begins_with("air_"), "switched off the string of the floor is used (%s)" % player.current_anim_clip)
	ds.tuning["air_fight"] = true

func _dives() -> void:
	await _marks(4.6)
	player._trigger_jump()
	await _ticks(18)
	var high: float = player.global_position.y - 1.0
	var s: Dictionary = combat.target_stats[rival]
	var hp: float = s["hp"]
	combat.trigger_tap_attack()
	var near: float = 9.0
	var clips: Array[String] = []
	for _i in range(50):
		await _ticks(1)
		near = minf(near, _gap())
		if clips.is_empty() or clips[-1] != player.current_anim_clip:
			clips.append(player.current_anim_clip)
	check(float(s["hp"]) < hp and clips.has("dive_kick") and clips.has("dive_off") and _gap() > near + 0.8, "from %.1f m up in the air a tap is a kick down at him, and off again (%.1f, then %.1f m; %s)" % [high, near, _gap(), clips])

func _wear(slot: int, his: int) -> void:
	ds.tuning["vrm_model"] = float(slot)
	ds.tuning["vrm_rival_model"] = float(his)
	player.swap_custom_model("res://models/hero.glb")
	combat.seat_rival_slot(-1)
	rival = combat.primary_rival()
	await _ticks(8)
	combat.ai_mode = combat.AIMode.STATIC_BAG

# How far a foot of his stands from the floor in a drawing.
func _soles(clip: String) -> float:
	var sk: Skeleton3D = player.active_skeleton
	var a: Animation = player.active_anim_player.get_animation(clip)
	var low: float = 9.0
	for t in range(a.get_track_count()):
		var b: int = sk.find_bone(a.track_get_path(t).get_subname(0))
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			sk.set_bone_pose_rotation(b, a.rotation_track_interpolate(t, a.length * 0.5))
		else:
			sk.set_bone_pose_position(b, a.position_track_interpolate(t, a.length * 0.5))
	for foot in ["Foot_L", "Foot_R"]:
		low = minf(low, sk.get_bone_global_pose(sk.find_bone(foot)).origin.y - sk.get_bone_global_rest(sk.find_bone(foot)).origin.y)
	return low

func _for_all() -> void:
	var bad: Array[String] = []
	for slot in [2, 3, 4, 5, 6, 7, 8, 9, 10, 15]:
		await _wear(slot, 1)
		var ap: AnimationPlayer = player.active_anim_player
		var whole: bool = player.has_own_library() and player.active_skeleton.has_node("TargetBody")
		for clip in ["step_b", "leap_b", "sweep", "rise", "air_1", "air_down", "dive_kick", "down", "getup", "has_him", "hook_heavy"]:
			whole = whole and ap.has_animation(clip)
		var own: bool = whole and ap.get_animation("light_1") == ap.get_animation("jab_l") and ap.get_animation("light_1").has_meta("in")
		var high: float = _soles("step_b") if whole else 9.0
		if not own or absf(high) > 0.06:
			bad.append("%d (%s, %.2f m)" % [slot, own, high])
	check(bad.is_empty(), "the other ten have the moves, their own blows and their feet on the floor%s" % ("" if bad.is_empty() else ": not " + str(bad)))
	await _wear(4, 2)
	await _levels()
	await _aloft()
	ds.tuning["moves_for_all"] = false
	await _ticks(20)
	check(not player.has_own_library() and not player.active_skeleton.has_node("TargetBody") and player.active_anim_player.has_animation("jab_l"), "with the switch off they move as before")
	ds.tuning["moves_for_all"] = true
	await _ticks(20)
	check(player.has_own_library(), "... and on again")
