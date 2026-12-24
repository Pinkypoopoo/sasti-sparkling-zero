extends SceneTree

# How many fast taps on the ATK pad come to nothing, for one or more input-buffer windows (ms).
#   godot --headless --fixed-fps 45 --path . -s res://tools/tap_loss.gd -- 130 240
# Real touches (press, 70 ms, release) on the pad for 60 s of game time, at 5, 7 and 9 taps a second with a human wobble; every
# window gets the same taps. The rival stands still; first nobody hits back, then about once a second a blow stuns the player like
# the rival's would (0.36 s). Where a tap can end: a blow, "queue full" (one blow runs, two wait), "knocked out" of the hand by
# the hit that stunned the player (the running blow and the waiting taps), or "in a stun" without coming out afterwards.

const RATES: Array[float] = [5.0, 7.0, 9.0]
const LENGTH_S: float = 60.0
const HOLD_S: float = 0.07
const STUN_S: float = 0.36 # _resolve_enemy_strike_on_player
var player: Node3D = null
var combat: Node = null
var rival: Node3D = null

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _touch(down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 3
	e.position = root.get_final_transform() * combat.right_dot_pos
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _calm() -> void:
	var s: Dictionary = combat.target_stats[rival]
	s["hp"] = s["max_hp"]
	s["posture"] = 0.0
	s["vel"] = Vector3.ZERO
	rival.global_position = Vector3(0.0, maxf(1.0, player.global_position.y), 0.0)
	player.global_position = Vector3(0.0, player.global_position.y, 2.2)
	player.mana = 0.0

func _run(rate: float, step: float, hits: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	combat.reset_duel()
	var out: Dictionary = {"taps": 0, "full": 0, "stunned": 0, "stuns": 0, "answered": 0, "blows": 0, "knocked": 0}
	var t: float = 0.0
	var press_at: float = 0.5
	var lift_at: float = INF
	var stun_at: float = 1.0
	var was_stunned: bool = false
	var tapped_in_stun: bool = false
	var free_for: int = 99
	var blows: int = combat.move_count
	while t < LENGTH_S:
		await process_frame
		t += step
		_calm()
		var stunned: bool = player.state == PlayerController.MoveState.HITSTUN
		# A stun is answered when a blow starts within three frames of its end.
		if was_stunned and not stunned and tapped_in_stun:
			free_for = 0
		if free_for < 3:
			free_for += 1
			if combat.strike_pending():
				out["answered"] += 1
				free_for = 99
		was_stunned = stunned
		if hits and t >= stun_at and not stunned:
			stun_at = t + rng.randf_range(0.9, 1.4)
			out["knocked"] += (1 if combat.strike_pending() else 0) + combat._strike_queue.size()
			player.apply_hitstun(STUN_S, Vector3.ZERO)
			out["stuns"] += 1
			tapped_in_stun = false
			stunned = true
			was_stunned = true
		if t >= lift_at:
			lift_at = INF
			out["taps"] += 1
			if stunned:
				out["stunned"] += 1
				tapped_in_stun = true
			elif combat.strike_queue_full():
				out["full"] += 1
			_touch(false)
		if t >= press_at:
			_touch(true)
			lift_at = t + HOLD_S
			press_at = t + rng.randf_range(0.85, 1.15) / rate
	out["blows"] = combat.move_count - blows
	return out

func _main() -> void:
	for i in range(40):
		await physics_frame
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var ds: Node = player.data_store
	ds.tuning["immortal_mode"] = true
	ds.tuning["cam_view_lock"] = 1
	var step: float = root.get_process_delta_time()
	for arg in OS.get_cmdline_user_args():
		ds.tuning["buffer_window_ms"] = float(arg)
		for hits in [false, true]:
			for rate in RATES:
				var r: Dictionary = await _run(rate, step, hits)
				var line: String = "TAPS %.0f fps, buffer %3s ms, %.0f taps/s: %d taps = %d blows + %d queue full" % [1.0 / step, arg, rate, r["taps"], r["blows"], r["full"]]
				if hits:
					var unheard: int = int(r["taps"]) - int(r["blows"]) - int(r["full"]) - int(r["knocked"])
					line += " + %d knocked out by a hit + %d in a stun (of %d made there) | after %d of %d stuns the blow came at once (%.0f%%)" % [
						r["knocked"], unheard, r["stunned"], r["answered"], r["stuns"], 100.0 * float(r["answered"]) / maxf(1.0, float(r["stuns"]))]
				print(line)
	quit()
