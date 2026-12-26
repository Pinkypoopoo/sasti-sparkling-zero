extends "res://wall_test.gd"

# One fight of about 15 seconds as a player would fight it: the game's own inputs, its own camera, its HUD. Nothing is posed and nobody is moved by hand after
# it has begun. So that every beat comes up in 15 seconds the rival does not roam: he takes the blows, strikes when he is told to and falls to the last blast.
#   godot --path . --resolution 1280x576 --fixed-fps 60 --write-movie <file.avi> -s res://tools/anime_fight.gd -- <dir> [arena=2] [hud=1] [spot=1]
# Dash in, three light blows, parry and answer, heavy, along the wall and off it with a blow, blades drawn, a cut, the full blast, knocked down.
# Prints BEAT <name> <frame>.
var opt: Dictionary = {}

func _beat(what: String) -> void:
	if player != null and rival != null:
		print("  gap %.1f, his height %.1f, on the wall %s, side of the lens %d, blocked %.2f" % [_gap().length(), player.global_position.y, player.is_wall_running, player.fight_cam.side, player.fight_cam.blocked_s])
	print("BEAT %s %d" % [what, Engine.get_process_frames()])

func _gap() -> Vector3:
	return (rival.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)

func _calm(most: float) -> void: # until both stand again
	for _i in range(int(most * 60.0)):
		await physics_frame
		if player.is_on_floor() and rival.global_position.y < 1.4 and player.slash_anim_lock <= 0.0 and player.state == player.MoveState.GROUND and not combat.strike_pending():
			return

# Nothing stands in the way of twenty-odd metres along the wall.
func _open(s: Dictionary) -> bool:
	var n: Vector3 = s["normal"]
	var foot := Vector3((s["at"] as Vector3).x, 1.6, (s["at"] as Vector3).z)
	var along: Vector3 = Vector3.UP.cross(n)
	for far: float in [2.5, 5.0, 7.0, 9.5, 12.0]:
		if not _ray(foot + n * far - along * 15.0, foot + n * far + along * 15.0).is_empty():
			return false
	return true

func _near(metres: float) -> void: # he runs or dashes up to him
	for _i in range(50):
		if _gap().length() <= metres:
			break
		if _gap().length() > 5.5 and player.dash_cd_timer <= 0.0:
			player.trigger_dash(_gap().normalized())
		_push(_gap().normalized())
		await _last.done
	_push(Vector3.ZERO)

func _main() -> void:
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	seed(20261227)
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 15.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["teach_seen", true],
			["boss_phase2_enabled", false], ["rival_hp_mult", 6.0], ["perf_auto_bench", false]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(int(opt.get("arena", "2")))
	studio.fingers = false
	studio.visible = opt.get("hud", "1") == "1"
	combat.seat_rival_slot(-1)
	await _ticks(60)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var good: Array[Dictionary] = _spots().filter(func(place: Dictionary) -> bool: return bool(place["edge"]) and _open(place))
	print("PLACES %d" % good.size())
	var spot: Dictionary = good[int(opt.get("spot", "1")) % good.size()]
	var n: Vector3 = spot["normal"]
	var foot := Vector3((spot["at"] as Vector3).x, 1.0, (spot["at"] as Vector3).z)
	var along: Vector3 = Vector3.UP.cross(n)
	combat.reset_duel()
	player.revive(foot + n * 7.5 - along * 11.0)
	rival.global_position = foot + n * 6.5
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	await _ticks(100)
	var s: Dictionary = combat.target_stats[rival]
	_beat("start")
	await _ticks(30)

	_beat("dash")
	player.trigger_dash(_gap().normalized())
	await _ticks(20)
	await _near(2.3)
	_beat("light")
	for _i in range(3):
		combat.tap_combo_last_ms = Time.get_ticks_msec() # a movie is written slower than it is played
		combat.trigger_tap_attack()
		await _ticks(21)
	await _calm(1.6)

	_beat("parry")
	if _gap().length() > 3.0:
		await _near(2.6)
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL # his own mind for this exchange
	s["guard_timer"] = 0.0
	combat._begin_telegraph(s, rival)
	s["telegraph_kind"] = "PARRIABLE"
	s["feint_pending"] = false
	s["feint_done"] = true
	s["combo_left"] = 1
	for _i in range(90):
		await physics_frame
		if int(s["ai_state"]) == combat.AIState.STRIKE_ACTIVE or float(s["state_timer"]) < 0.04:
			break
	combat.set_pc_guard(true)
	for _i in range(26):
		await physics_frame
		if str(player.current_anim_clip).begins_with("parry"):
			break
	combat.set_pc_guard(false)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	await _ticks(66)

	_beat("heavy")
	await _near(2.4)
	combat.trigger_heavy_attack()
	await _ticks(56)

	_beat("wall")
	s["state_timer"] = 6.0
	var past: Vector3 = along * (-1.0 if _gap().dot(along) > 0.0 else 1.0) # away from him to the wall, a stretch along it, then back at him
	for i in range(110):
		var go: Vector3 = (past * 0.45 - n).normalized() if not player.is_wall_running else (past - n * 0.3).normalized()
		_push(go)
		await _last.done
		if player.is_wall_running and player.wall_run_timer > 0.42:
			break
	_beat("wall_strike")
	combat.tap_combo_step = 0
	combat.trigger_tap_attack()
	_push(Vector3.ZERO)
	await _ticks(46)

	_beat("blades")
	player.toggle_weapon()
	await _ticks(34)
	await _near(2.8)
	combat.tap_combo_step = 0
	combat.trigger_tap_attack()
	await _ticks(36)

	_beat("blast")
	player.trigger_dash(-_gap().normalized())
	await _ticks(16)
	s["ai_state"] = combat.AIState.IDLE
	s["state_timer"] = 4.0
	player.mana = player.max_mana
	s["hp"] = minf(float(s["hp"]), 60.0)
	combat.left_weave_touch_id = 77
	combat.magic.pick("UP")
	for i in range(104):
		combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(i) / 60.0
		await physics_frame
	combat.magic.release()
	combat.left_weave_touch_id = -1
	_beat("release")
	await _ticks(210)
	_beat("end")
	_restore()
	print("BEAT_RESULT %s, rival hp %.0f" % [combat.result_state, float(s["hp"])])
	quit()
