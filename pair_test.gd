extends SceneTree

# Gate [31]: two fighters. Nobody stands on a head (rival on player, player on rival; standing, walking or running below; at the edge of
# the arena). The locked camera keeps both in the picture while one of them is high up, without a jump. Blows the player takes vibrate.
#   godot --headless --fixed-fps 60 --path . -s res://pair_test.gd

const PairCamera := preload("res://pair_camera.gd")
var failures: Array[String] = []
var player: PlayerController = null
var combat: Node = null
var rival: CharacterBody3D = null
var _had: bool = false
var _saved := PackedByteArray()

func _initialize() -> void:
	_had = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	root.size = Vector2i(1600, 720)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _ticks(n: int) -> void:
	for i in range(n):
		await physics_frame

func _main() -> void:
	await _ticks(40)
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	rival = combat.primary_rival()
	for kv in [["immortal_mode", true], ["cam_view_lock", 1], ["auto_quality", false], ["head_slide_s", 0.2]]:
		player.data_store.tuning[kv[0]] = kv[1]
	for key in CombatData.TUNING_DEFAULTS:
		if str(key).begins_with("cam_juggle"):
			player.data_store.tuning[key] = CombatData.TUNING_DEFAULTS[key]
	await _check_heads()
	_check_camera_sums()
	await _check_camera()
	await _check_taken()
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("PAIR_TEST_PASS" if failures.is_empty() else "PAIR_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)

# --- Heads ------------------------------------------------------------------------------------------------------------------------
func _reset(mode: String, at: Vector3) -> void:
	combat.reset_duel()
	combat.ai_mode = combat.AIMode[mode]
	player.revive(at + Vector3(0.0, 0.95, 0.0))
	player.is_locked_on = false
	combat.target_stats[rival]["vel"] = Vector3.ZERO
	rival.velocity = Vector3.ZERO

# Drops one fighter 3 m onto the other. Returns how long he was over the head after touching it, in seconds.
func _drop(up: CharacterBody3D, low: CharacterBody3D, aside: Vector3, walk: Vector3) -> float:
	up.global_position = low.global_position + aside + Vector3(0.0, 4.5, 0.0)
	var s: Dictionary = combat.target_stats[rival]
	if up == rival:
		s["ai_state"] = combat.AIState.LAUNCHED
		s["state_timer"] = 0.3
	else:
		player.state = PlayerController.MoveState.AIR
	var on_head: int = 0
	for i in range(150):
		if low == player:
			player.velocity.x = walk.x
			player.velocity.z = walk.z
		elif walk != Vector3.ZERO:
			s["vel"] = Vector3(walk.x, 0.0, walk.z)
		await physics_frame
		var gap: Vector3 = up.global_position - low.global_position
		if Vector2(gap.x, gap.z).length() < 0.99 and gap.y > 0.95 and gap.y < 1.96:
			on_head += 1
	return float(on_head) / 60.0

func _check_heads() -> void:
	for who in ["rival on player", "player on rival"]:
		for mode in ["STATIC_BAG", "ADAPTIVE_RIVAL"]:
			var worst: float = 0.0
			var where: String = ""
			var tried: int = 0
			for aside in [0.0, 0.05, 0.3, 0.6, 0.9]:
				for walk in [Vector3.ZERO, Vector3(7, 0, 0), Vector3(-7, 0, 0), Vector3(0, 0, 7), Vector3(16, 0, 0), Vector3(-16, 0, 0)]:
					if who == "player on rival" and walk != Vector3.ZERO and mode == "ADAPTIVE_RIVAL":
						continue # he walks by himself
					_reset(mode, Vector3.ZERO)
					if who == "player on rival":
						rival.global_position = Vector3(0.0, 1.0, 0.0)
						player.global_position = Vector3(6.0, 0.95, 0.0)
					await _ticks(2)
					var up: CharacterBody3D = rival if who == "rival on player" else player
					var low: CharacterBody3D = player if who == "rival on player" else rival
					var seconds: float = await _drop(up, low, Vector3(aside, 0.0, 0.0), walk)
					tried += 1
					if seconds > worst:
						worst = seconds
						where = "%.2f m aside, below him %.0f m/s" % [aside, walk.length()]
			check(worst <= 0.3, "%s, %s: off the head within 0.3 s in all %d falls (longest %.2f s: %s)" % [who, "a training dummy" if mode == "STATIC_BAG" else "a live rival", tried, worst, where])
	# At the edge of the arena the way out is blocked: he takes another side.
	_reset("STATIC_BAG", Vector3(player.arena_radius() - 1.3, 0.0, 0.0))
	await _ticks(2)
	var edge: float = await _drop(rival, player, Vector3(0.3, 0.0, 0.0), Vector3.ZERO)
	check(edge <= 0.3 and Vector2(rival.global_position.x, rival.global_position.z).length() < player.arena_radius(), "at the edge of the arena he slides back inside (%.2f s)" % edge)
	check(rival.get_collision_exceptions().is_empty() and player.get_collision_exceptions().is_empty(), "afterwards the two bodies block each other as before")

# --- The camera in a juggle -------------------------------------------------------------------------------------------------------
func _check_camera_sums() -> void:
	var ends := PackedFloat32Array()
	for rate in [30.0, 45.0, 60.0, 120.0]:
		var at := Vector2(0.0, 0.0)
		for i in range(int(rate * 0.4)):
			at = PairCamera.spring(at.x, at.y, 8.0, 15.0, 1.0 / rate)
		ends.append(at.x)
	check(absf(ends[0] - ends[3]) < 0.02 and ends[3] > 7.0 and ends[3] < 8.0, "the pull-out is the same at 30, 45, 60 and 120 fps and never overshoots (%s of 8 m after 0.4 s)" % str(ends))
	var bodies: Array[Vector2] = [Vector2(0.0, 0.95), Vector2(2.0, 9.0)]
	var view: float = deg_to_rad(52.0)
	var need: float = PairCamera.arm_for(bodies, 1.3, 12.0, view, 0.5, 3.0, 14.0)
	var up: float = deg_to_rad(PairCamera.low_pitch(need, 1.3, 0.5))
	var seen: Vector2 = PairCamera.span(Vector2(-cos(up) * need, 1.3 - sin(up) * need), bodies)
	check(need > 4.0 and need < 10.0 and absf((seen.y - seen.x) - view) < 0.01, "a rival 8 m up needs an arm of %.1f m, not more than just enough" % need)
	check(is_equal_approx(PairCamera.arm_for([Vector2(0.0, 0.95), Vector2(3.0, 1.0)] as Array[Vector2], 1.3, 2.0, view, 0.5, 3.0, 14.0), 3.0), "on the ground the usual arm is enough")
	var tilt: float = PairCamera.tilt_for(Vector2(0.0, 0.8), 0.1, 0.35, 0.5) + 0.1 # the line of sight
	check(is_equal_approx((tilt + 0.35) - 0.8, 0.0 - (tilt - 0.5)), "what room is left lies above and below them alike, under his health bar")
	var there: Vector3 = PairCamera.soon(Vector3(0.0, 5.0, 0.0), Vector3(30.0, 6.0, 0.0), 0.4, 0.95)
	check(is_equal_approx(there.x, 2.0) and is_equal_approx(there.y, 5.0 + 36.0 / 48.0), "looking ahead stops at the top of the climb and 2 m to the side (%s)" % str(there))

# One launch: his and my speed, and (optional) a second hit on him after half a second. Adds to `sum`.
func _fly(his: Vector3, mine: Vector3, again: float, sum: Dictionary) -> void:
	_reset("STATIC_BAG", Vector3.ZERO)
	player.is_locked_on = true
	player.lock_target = rival
	rival.global_position = Vector3(0.0, 1.0, -2.6)
	await _ticks(60)
	var s: Dictionary = combat.target_stats[rival]
	s["ai_state"] = combat.AIState.LAUNCHED
	s["state_timer"] = 5.0
	s["vel"] = his
	if mine != Vector3.ZERO:
		player.velocity = mine
		player.state = PlayerController.MoveState.AIR
	var view: Rect2 = root.get_visible_rect().grow(-20.0)
	var cam: Camera3D = player.camera
	var was: Quaternion = cam.global_transform.basis.get_rotation_quaternion()
	var turned: float = 0.0
	var down_for: int = 0
	for i in range(400):
		if i == 30 and again > 0.0:
			s["vel"] = Vector3(0.0, again, 0.0)
		await physics_frame
		var both: bool = true
		for body in [player, rival]:
			var chest: Vector3 = body.global_position + Vector3(0.0, 0.3, 0.0)
			both = both and not cam.is_position_behind(chest) and view.has_point(cam.unproject_position(chest))
		sum["seen"] += 1 if both else 0
		sum["all"] += 1
		var now: Quaternion = cam.global_transform.basis.get_rotation_quaternion()
		var turn: float = rad_to_deg(was.angle_to(now)) * 60.0
		sum["turn"] = maxf(sum["turn"], turn)
		sum["jolt"] = maxf(sum["jolt"], absf(turn - turned))
		sum["arm"] = maxf(sum["arm"], player.spring_arm.spring_length)
		sum["top"] = maxf(sum["top"], rival.global_position.y)
		was = now
		turned = turn
		down_for = down_for + 1 if rival.global_position.y < 1.1 else 0
		if down_for > 90:
			break

func _check_camera() -> void:
	var sum: Dictionary = {"seen": 0, "all": 0, "turn": 0.0, "jolt": 0.0, "arm": 0.0, "top": 0.0}
	for f in [[Vector3(0, 16, 0), Vector3.ZERO, 0.0], [Vector3(0, 18, 9), Vector3.ZERO, 0.0], [Vector3(0, 20, 0), Vector3(0, 12, 0), 0.0], [Vector3(9, 17, 0), Vector3.ZERO, 0.0],
			[Vector3(0, 18, 3), Vector3.ZERO, 18.0], [Vector3(0, 15, -10), Vector3(0, 9, -4), 0.0], [Vector3(-5, 21, 6), Vector3(0, 12, 0), 12.0]]:
		await _fly(f[0], f[1], f[2], sum)
	var share: float = 100.0 * float(sum["seen"]) / float(sum["all"])
	check(share >= 95.0 and float(sum["top"]) > 8.0, "locked on, seven launches up to %.1f m: both fighters in the picture %.1f%% of the time (arm up to %.1f m)" % [sum["top"], share, sum["arm"]])
	check(float(sum["turn"]) < 480.0 and float(sum["jolt"]) < 320.0, "the camera never snaps: at most %.0f degrees a second, %.0f more or less from one picture to the next (the old one: 2400)" % [sum["turn"], sum["jolt"]])
	# On the ground it does not exist.
	_reset("STATIC_BAG", Vector3.ZERO)
	player.is_locked_on = true
	player.lock_target = rival
	await _ticks(150)
	var stirred: float = 0.0
	for i in range(240):
		rival.global_position = Vector3(sin(i * 0.05) * 5.0, 1.0 + maxf(0.0, sin(i * 0.2)) * 0.6, cos(i * 0.05) * 5.0)
		await physics_frame
		stirred = maxf(stirred, maxf(player._pair.arm, maxf(absf(player._pair.tilt), player._pair.share)))
	check(stirred == 0.0 and player.spring_arm.spring_length <= 4.3, "in a fight on the ground the camera is what it was (%.3f, arm %.2f m)" % [stirred, player.spring_arm.spring_length])
	player.data_store.tuning["cam_juggle_max_m"] = 0.0
	rival.global_position = Vector3(0.0, 9.0, -3.0)
	await _ticks(20)
	check(player._pair.arm < 0.01 and player._pair.share == 0.0, "the slider at 0 switches it off")
	player.data_store.tuning["cam_juggle_max_m"] = CombatData.TUNING_DEFAULTS["cam_juggle_max_m"]
	await _ticks(60)

# --- Blows the player takes vibrate -----------------------------------------------------------------------------------------------
func _check_taken() -> void:
	var felt: Array[int] = []
	var h: RefCounted = player.haptics
	var real: Callable = h.vibrate
	h.vibrate = func(ms: int, _strength: float) -> void: felt.append(ms)
	var ds: Node = player.data_store
	for kv in [["haptics_enabled", true], ["haptic_light_ms", 18.0], ["haptic_heavy_ms", 32.0], ["haptic_ko_ms", 90.0]]:
		ds.tuning[kv[0]] = kv[1]
	var got := PackedStringArray()
	for kind in [combat.BOSS_TELEGRAPH_PARRIABLE, combat.BOSS_TELEGRAPH_UNBLOCKABLE]:
		_reset("STATIC_BAG", Vector3.ZERO)
		rival.global_position = Vector3(0.0, 1.0, -2.0)
		await _ticks(2)
		h._ends_ms = 0
		felt.clear()
		combat.parry_window_timer = 0.0
		combat.sonic_sway_holding = false
		var s: Dictionary = combat.target_stats[rival]
		s["telegraph_kind"] = kind
		combat._resolve_enemy_strike_on_player(rival, s)
		got.append("%s %s" % ["light" if kind == combat.BOSS_TELEGRAPH_PARRIABLE else "heavy", str(felt)])
	check(got == PackedStringArray(["light [18]", "heavy [32]"]), "a blow you take is felt: 18 ms light, 32 ms heavy (%s)" % ", ".join(got))
	h._ends_ms = 0
	felt.clear()
	player.take_damage(80.0, "heavy_hit")
	player.take_damage(10.0, "light_hit")
	player.take_damage(80.0, "heavy_hit")
	check(felt == [32], "three blows at once are one pulse (%s)" % str(felt))
	h._ends_ms = 0
	felt.clear()
	ds.tuning["haptics_enabled"] = false
	player.take_damage(80.0, "heavy_hit")
	ds.tuning["haptics_enabled"] = true
	player.take_damage(0.0, "light_hit")
	check(felt.is_empty(), "none with VIBRATION off, none for a blow without damage")
	h.vibrate = real
