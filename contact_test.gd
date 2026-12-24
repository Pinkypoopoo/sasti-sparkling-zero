extends SceneTree

# Gate [26]: contact sync. For every selectable fighter and every move the damage, the hitstop and the contact drawing share one
# physics tick (1 frame allowed), the drawing really is the one that reaches the target, and a tap answers within its wind-up.
# Run: godot --headless --fixed-fps 60 --path . --script res://contact_test.gd

const ContactSync := preload("res://contact_sync.gd")
const RosterInfo := preload("res://roster_info.gd")
var failures: PackedStringArray = PackedStringArray()
var scene_node: Node = null
var player: Node3D = null
var combat: Node = null
var rival: Node3D = null
var _saved := PackedByteArray()
var _had: bool = false

func _initialize() -> void:
	_had = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _ticks(n: int) -> void:
	for i in range(n):
		await physics_frame

func _ready_up(gap: float = 2.2) -> void:
	combat.reset_duel()
	combat.combo_hits = 0
	combat.player_habits.clear()
	combat.tap_combo_step = 0
	combat.contact_log.clear()
	player.mana = player.max_mana
	player.velocity = Vector3.ZERO
	player.hitstop_timer = 0.0
	player.hitstun_timer = 0.0
	player.state = PlayerController.MoveState.GROUND
	rival.global_position = Vector3(0.0, 1.0, 0.0)
	player.global_position = Vector3(0.0, 0.9, gap)
	player.is_locked_on = true
	player.lock_target = rival
	player.visual_root.rotation.y = 0.0
	var s: Dictionary = combat.target_stats[rival]
	s["hp"] = 9000.0
	s["max_hp"] = 9000.0
	s["posture"] = 0.0
	s["max_posture"] = 9000.0
	s["vel"] = Vector3.ZERO
	await _ticks(4)

# Presses once and watches: [frames to damage, frames between damage and contact drawing, hitstop on that tick, log entry].
func _watch(press: Callable, limit: int = 60) -> Array:
	var s: Dictionary = combat.target_stats[rival]
	var hp: float = float(s["hp"])
	combat.contact_log.clear()
	press.call()
	for i in range(limit):
		if float(s["hp"]) < hp - 0.01:
			var entry: Dictionary = combat.contact_log[-1] if not combat.contact_log.is_empty() else {}
			return [i, absi(Engine.get_physics_frames() - int(entry.get("frame", -999))), float(player.hitstop_timer) > 0.0, entry]
		await physics_frame
	return [limit, 999, false, {}]

# How close the drawing at `at` comes to the farthest reach of the striking limb over the whole clip (1 = it is the farthest).
func _reach_share(clip: String, at: float) -> float:
	var ap: AnimationPlayer = player.active_anim_player
	var skel: Skeleton3D = player.active_skeleton
	var sign_z: float = 1.0 if player.VrmFighter.is_fighter(player.custom_model_root) else -1.0
	var best: float = 0.0
	for bone in ["Hand_L", "Hand_R", "Foot_L", "Foot_R"]:
		var idx: int = skel.find_bone(bone)
		var top: float = -9.0
		var low: float = 9.0
		var here: float = 0.0
		for k in range(int(ap.get_animation(clip).length * 30.0) + 1):
			ap.play(clip)
			ap.seek(float(k) / 30.0, true)
			var z: float = skel.get_bone_global_pose(idx).origin.z * sign_z
			top = maxf(top, z)
			low = minf(low, z)
		ap.seek(at, true)
		here = skel.get_bone_global_pose(idx).origin.z * sign_z
		if top - low > 0.12:
			best = maxf(best, (here - low) / (top - low))
	return best

func _main() -> void:
	await _ticks(40)
	player = scene_node.get_node("Player")
	combat = scene_node.get_node("CombatManager")
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var ds: Node = player.data_store
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["immortal_mode"] = true
	ds.tuning["cam_view_lock"] = 1
	for slot in [0] + RosterInfo.pick_slots(false):
		await _fighter(int(slot))
	await _rules()
	await _pulses()
	await _buffer()
	await _rival_blows()
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("CONTACT_TEST_PASS" if failures.is_empty() else "CONTACT_TEST_FAIL: %d check(s) failed" % failures.size())
	scene_node.queue_free()
	await _ticks(3)
	quit(0 if failures.is_empty() else 1)

func _fighter(slot: int) -> void:
	player.data_store.tuning["vrm_model"] = float(slot)
	player.swap_custom_model("res://models/hero.glb")
	await _ticks(6)
	var who: String = "sample" if slot == 0 else str(RosterInfo.of(slot)["name"])
	var light: float = combat.windup_s(false) * 60.0
	var heavy: float = combat.windup_s(true) * 60.0
	var bad := PackedStringArray()
	var said := PackedStringArray()
	# The tap string, one blow at a time.
	await _ready_up()
	for tap in range(3):
		_settle_rival()
		var got: Array = await _watch(func() -> void: combat.trigger_tap_attack())
		_judge("tap %d" % (tap + 1), got, heavy if tap == 2 else light, bad, said)
		await _ticks(36) # past the longest recovery
	var moves: Array = [
		["swipe up", func() -> void: combat.trigger_fast_swipe(Vector2(0.0, -1.0), 600.0), light],
		["swipe side", func() -> void: combat.trigger_fast_swipe(Vector2(1.0, 0.0), 600.0), light],
		["swipe down", func() -> void: combat.trigger_fast_swipe(Vector2(0.0, 1.0), 600.0), heavy],
		["burst", func() -> void: combat._commit_strike(Vector2(-0.7, 0.7)), heavy],
		["feint", func() -> void: combat.trigger_feint_break(Vector2(1.0, 0.0), Vector2(-1.0, 0.0)), light],
		["riposte", func() -> void:
			combat.riposte_target = rival
			combat.riposte_timer = 0.001, light + 1.0],
		["cleave", func() -> void: combat.trigger_resonance_cleave(), heavy],
	]
	for m in moves:
		await _ready_up()
		_judge(str(m[0]), await _watch(m[1]), float(m[2]), bad, said)
	await _ready_up()
	player.global_position.y = 6.0
	await _ticks(2)
	_judge("air slam", await _watch(func() -> void: combat.trigger_air_slam(), 90), 88.0, bad, said)
	check(bad.is_empty(), "%s: every blow lands on its contact drawing (%s)" % [who, ", ".join(said if bad.is_empty() else bad)])
	# The clip table is true for this fighter's own drawings.
	var off := PackedStringArray()
	for clip in ["jab_l", "cross_r", "light_3", "hook_heavy", "uppercut_launch", "slash_side", "slash_down"]:
		if player.active_anim_player.has_animation(clip):
			var share: float = _reach_share(clip, combat._contact_time(player.custom_model_root, clip))
			if share < 0.72:
				off.append("%s %.2f" % [clip, share])
	check(off.is_empty(), "%s: the contact drawing is the one that reaches (%s)" % [who, ", ".join(off)])

func _settle_rival() -> void:
	rival.global_position = Vector3(0.0, 1.0, 0.0)
	combat.target_stats[rival]["vel"] = Vector3.ZERO
	combat.target_stats[rival]["ai_state"] = combat.AIState.IDLE
	player.global_position = Vector3(0.0, 0.9, 2.2)
	player.velocity = Vector3.ZERO
	player.hitstop_timer = 0.0
	player.state = PlayerController.MoveState.GROUND

func _settle_rival_only() -> void:
	rival.global_position = Vector3(0.0, maxf(1.0, player.global_position.y), 0.0)
	combat.target_stats[rival]["vel"] = Vector3.ZERO

func _judge(move: String, got: Array, wind_f: float, bad: PackedStringArray, said: PackedStringArray) -> void:
	var entry: Dictionary = got[3]
	var on_drawing: bool = not entry.is_empty() and absf(float(entry["at"]) - float(entry["contact"])) < 0.02
	said.append("%s %df" % [move, got[0]])
	if int(got[1]) > 1 or not got[2] or not on_drawing or float(got[0]) > wind_f + 2.0:
		bad.append("%s: %s" % [move, str(got)])

func _rules() -> void:
	# Three taps in three ticks: none is lost, each on its own drawing.
	player.data_store.tuning["vrm_model"] = 3.0
	player.swap_custom_model("res://models/hero.glb")
	await _ready_up()
	for i in range(3):
		combat.trigger_tap_attack()
		await physics_frame
	await _ticks(60)
	check(combat.contact_log.size() == 3, "three taps in 50 ms all land, one after the other (%d)" % combat.contact_log.size())
	# Faster than the blows come out: what the full queue drops does not move the string on, so mashing is 1 2 3 1 2 3, not 3 3 3.
	await _ready_up()
	var order := PackedStringArray()
	var note: Callable = func(move: int) -> void: order.append(str(move))
	combat.blow_landed.connect(note)
	for i in range(30):
		combat.trigger_tap_attack()
		await _ticks(6)
		_settle_rival_only()
	combat.blow_landed.disconnect(note)
	check(" ".join(order).begins_with("1 2 3 1 2 3"), "tapping ten times a second plays the string in order (%s)" % " ".join(order))
	await _ticks(80)
	# A dash or a hit taken stops the arm: no damage from a cancelled strike.
	for stop in ["dash", "hit"]:
		await _ready_up()
		var hp: float = float(combat.target_stats[rival]["hp"])
		combat.trigger_fast_swipe(Vector2(0.0, 1.0), 600.0)
		await _ticks(2)
		if stop == "dash":
			player.trigger_dash(Vector3.BACK)
		else:
			player.apply_hitstun(0.3, Vector3.ZERO)
		await _ticks(30)
		check(is_equal_approx(float(combat.target_stats[rival]["hp"]), hp) and not combat.strike_pending(), "a %s during the wind-up cancels the blow" % stop)
	check(ContactSync.windup_pose(0.0, 0.1, 0.25) == 0.0 and ContactSync.windup_pose(0.09, 0.1, 0.25) < 0.25 - 0.03, "the contact drawing is never shown early")

# F1: the phone is felt on the contact tick, one pulse at a time, and only while VIBRATION is on.
func _pulses() -> void:
	var ds: Node = player.data_store
	var felt: Array[int] = []
	var real: Callable = player.haptics.vibrate
	player.haptics.vibrate = func(ms: int, strength: float) -> void:
		felt.append(ms)
		if strength <= 0.0 or strength > 1.0:
			felt.append(-1)
	var got: Array[String] = []
	for blow in [["light", func() -> void: combat.trigger_tap_attack()], ["heavy", func() -> void: combat.trigger_fast_swipe(Vector2.DOWN, 600.0)]]:
		await _ready_up()
		await _wait_ms(200)
		felt.clear()
		await _watch(blow[1])
		got.append("%s %s" % [blow[0], str(felt)])
	check(got == ["light [18]", "heavy [32]"], "a landed tap pulses 18 ms and a heavy 32 ms, on the tick of the damage (%s)" % ", ".join(got))
	ds.tuning["haptics_enabled"] = false
	await _ready_up()
	await _wait_ms(200)
	felt.clear()
	await _watch(func() -> void: combat.trigger_tap_attack())
	check(felt.is_empty(), "VIBRATION off: silent")
	ds.tuning["haptics_enabled"] = true
	await _ready_up()
	await _wait_ms(200)
	combat.target_stats[rival]["hp"] = 1.0
	felt.clear()
	await _watch(func() -> void: combat.trigger_tap_attack())
	var stop_f: float = player.hitstop_timer * 60.0
	await _wait_ms(200)
	await _ticks(2)
	check(felt == [45, 90] and stop_f > 13.0, "the knockout has its own pulse, short then long, and freezes like a parry (%s, %.0f frames)" % [str(felt), stop_f])
	# The rules on a made-up clock.
	var h: RefCounted = player.haptics
	var beats: Dictionary = {}
	for kind in ["light", "heavy", "parry", "ko"]:
		beats[str(h.pattern(kind, 30))] = true
	check(beats.size() == 3 and h.pattern("parry", 24) == [Vector2i(0, 24), Vector2i(69, 24)], "a hit is one beat, a parry two ticks, a KO short and long")
	var t: int = Time.get_ticks_msec() + 100000
	felt.clear()
	h.play("light", ds, t)
	h.play("light", ds, t + 5)
	h.play("heavy", ds, t + 10)
	h.play("light", ds, t + 30)
	check(felt == [18, 32], "pulses never stack: an equal or weaker one waits its turn out, a stronger one takes over (%s)" % str(felt))
	felt.clear()
	h.play("parry", ds, t + 1000)
	h.play("light", ds, t + 1040)
	h.tick(t + 1069)
	h.play("parry", ds, t + 2000)
	h.play("ko", ds, t + 2030)
	h.tick(t + 2069)
	h.tick(t + 2140)
	check(felt == [24, 24, 24, 45, 90], "nothing fills the pause between a parry's ticks, and a KO ends the parry's pattern (%s)" % str(felt))
	felt.clear()
	h.play("ko", ds, t + 3000)
	h.tick(t + 3400)
	check(felt == [45], "a beat held up by a pause is dropped, not played late")
	player.haptics.vibrate = real
	h._ends_ms = 0
	var loud := PackedStringArray()
	for file in DirAccess.get_files_at("res://"):
		if file.ends_with(".gd") and not file.ends_with("_test.gd") and FileAccess.get_file_as_string("res://" + file).contains("Input.vibrate_handheld"):
			loud.append(file)
	check(loud == PackedStringArray(["haptic_pulse.gd"]), "one file vibrates the phone (%s)" % ", ".join(loud))

func _wait_ms(ms: int) -> void:
	var until: int = Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await physics_frame

# F1: a press made while stunned comes out when the stun ends, if the window (Tab 8 buffer_window_ms) reaches that far.
func _stunned(press: Callable, left_ms: float, freeze_f: int = 0) -> bool:
	await _ready_up()
	player.apply_hitstun(0.36, Vector3.ZERO)
	while player.hitstun_timer > left_ms / 1000.0 + 0.004:
		await physics_frame
	var blows: int = combat.move_count
	press.call()
	if freeze_f > 0:
		player.trigger_hitstop(float(freeze_f) / 60.0, 0.0)
	await _ticks(45 + freeze_f)
	return combat.move_count > blows

func _buffer() -> void:
	var ds: Node = player.data_store
	var tap: Callable = func() -> void: combat.trigger_tap_attack()
	var swipe: Callable = func() -> void: combat.trigger_fast_swipe(Vector2.DOWN, 600.0)
	var feint: Callable = func() -> void: combat.trigger_feint_break(Vector2.RIGHT, Vector2.LEFT)
	check(is_equal_approx(float(CombatData.TUNING_DEFAULTS["buffer_window_ms"]), 240.0) and float(CombatData.TUNING_SPEC["buffer_window_ms"][1]) >= 240.0, "the input buffer keeps its 240 ms, now on the slider")
	var got := PackedStringArray()
	for window in [130.0, 240.0]:
		ds.tuning["buffer_window_ms"] = window
		for press in [["tap", tap], ["swipe", swipe], ["feint", feint]]:
			got.append("%s %d: %s %s" % [press[0], int(window), await _stunned(press[1], 100.0), await _stunned(press[1], 200.0)])
	check(got == PackedStringArray(["tap 130: true false", "swipe 130: true false", "feint 130: true false", "tap 240: true true", "swipe 240: true true", "feint 240: true true"]),
		"a press 100 ms before the stun ends is kept at 130 and 240 ms, one 200 ms before only at 240 (%s)" % ", ".join(got))
	ds.tuning["buffer_window_ms"] = 130.0
	check(await _stunned(tap, 100.0, 15), "the window stands still while the picture is frozen")
	ds.tuning["buffer_window_ms"] = 240.0
	await _ready_up()
	player.apply_hitstun(0.36, Vector3.ZERO)
	combat.trigger_tap_attack()
	player.trigger_dash(Vector3.BACK)
	combat.trigger_tap_attack()
	check(combat.buffered_action_type == "DASH", "one slot: a dash outranks a tap and a later tap does not push it out")
	combat.reset_duel()
	check(combat.input_buffer_timer <= 0.0 and combat.buffered_action_type == "", "a new round starts with an empty buffer")

func _rival_blows() -> void:
	var bad := PackedStringArray()
	var seen: int = 0
	for slot in [0] + RosterInfo.pick_slots(false):
		combat.seat_rival_slot(int(slot))
		await _ticks(4)
		for turn in range(3):
			await _ready_up(3.0)
			player.data_store.tuning["immortal_mode"] = false
			player.hp = 900.0
			combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
			combat.parry_window_timer = 0.0
			var s: Dictionary = combat.target_stats[rival]
			s["telegraph_seq"] = turn
			s["combo_left"] = 1
			combat._begin_telegraph(s, rival)
			var hit: bool = false
			for i in range(90):
				await physics_frame
				if player.hp < 899.0:
					hit = true
					var e: Dictionary = combat.contact_log[-1] if not combat.contact_log.is_empty() else {}
					if e.is_empty() or str(e["who"]) != "rival" or absi(Engine.get_physics_frames() - int(e["frame"])) > 1 or absf(float(e["at"]) - float(e["contact"])) > 0.02:
						bad.append("slot %d blow %d: %s" % [slot, turn, str(e)])
					break
			seen += 1 if hit else 0
			combat.ai_mode = combat.AIMode.STATIC_BAG
			player.data_store.tuning["immortal_mode"] = true
	check(bad.is_empty() and seen >= 12, "the rival's blows hurt on his contact drawing, whoever he is (%d seen) %s" % [seen, "; ".join(bad)])
	combat.seat_rival_slot(-1)
