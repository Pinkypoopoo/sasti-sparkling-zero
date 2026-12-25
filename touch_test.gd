extends "res://tools/swipe_count.gd"

# Gate [30]: touch. One swipe on the ATK pad is one strike: any length, any speed, with the jitter of a finger, while the left thumb
# steers, at 45 and at 60 fps. Separate quick swipes all count. A tap is one blow, a still hold none, a bent swipe the feint break.
#   godot --headless --path . -s res://touch_test.gd      (real time: gestures are timed on the wall clock)

const AtkGesture := preload("res://atk_gesture.gd")
var failures: Array[String] = []
var _had: bool = false
var _saved := PackedByteArray()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _main() -> void:
	_had = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	for i in range(40):
		await physics_frame
	rng.seed = 11
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["immortal_mode", true], ["cam_view_lock", 1], ["atk_swipe_px", 24.0], ["atk_tap_ms", 220.0], ["atk_bend_deg", 100.0], ["hitstop_scale", 1.0]]:
		player.data_store.tuning[kv[0]] = kv[1]
	combat.reset_duel()
	_check_reading()
	for rate in [45.0, 60.0]:
		fps = rate
		Engine.max_fps = int(rate)
		await _check_pad()
	Engine.max_fps = 0
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("TOUCH_TEST_PASS" if failures.is_empty() else "TOUCH_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)

# --- What a drawn line means ------------------------------------------------------------------------------------------------------
# A finger's line: along the corners in about `steps` points, every point off by up to 1.5 px, rolling back a little as it lifts.
func _finger(corners: Array, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array([corners[0]])
	for c in range(1, corners.size()):
		for i in range(1, steps + 1):
			out.append((corners[c - 1] as Vector2).lerp(corners[c], float(i) / float(steps)) + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5)))
	var last: Vector2 = corners[corners.size() - 1]
	out.append(last + ((corners[corners.size() - 2] as Vector2) - last).normalized() * rng.randf_range(0.0, 4.0))
	return out

func _read(line: PackedVector2Array, ms: float) -> Dictionary:
	return AtkGesture.read(line, ms, 220.0, 24.0, 100.0)

func _check_reading() -> void:
	var at := Vector2(1100.0, 400.0)
	var wrong: Dictionary = {"swipe": 0, "way": 0, "curve": 0, "bent": 0, "legs": 0, "tap": 0, "hold": 0}
	for i in range(400):
		var way := Vector2.from_angle(rng.randf_range(-PI, PI))
		var px: float = rng.randf_range(34.0, 1500.0)
		var steps: int = rng.randi_range(2, 90)
		var g: Dictionary = _read(_finger([at, at + way * px], steps), rng.randf_range(30.0, 4000.0))
		wrong["swipe"] += 0 if int(g["kind"]) == AtkGesture.Kind.SWIPE else 1
		wrong["way"] += 0 if (g["dir"] as Vector2).dot(way) > 0.98 and float(g["speed"]) > 0.0 else 1
		# A swipe that curls by up to 70 degrees is still a swipe, not a feint.
		var turned: Vector2 = way.rotated(deg_to_rad(rng.randf_range(-70.0, 70.0)))
		var arc: Dictionary = _read(_finger([at, at + way * 90.0, at + way * 90.0 + turned * 90.0], maxi(3, steps)), 300.0)
		wrong["curve"] += 0 if int(arc["kind"]) == AtkGesture.Kind.SWIPE else 1
		# Out and sharply back.
		var back: Vector2 = way.rotated(deg_to_rad(rng.randf_range(120.0, 240.0)))
		var legs := Vector2(rng.randf_range(45.0, 300.0), rng.randf_range(45.0, 300.0))
		var bent: Dictionary = _read(_finger([at, at + way * legs.x, at + way * legs.x + back * legs.y], maxi(4, steps)), 300.0)
		wrong["bent"] += 0 if int(bent["kind"]) == AtkGesture.Kind.BENT else 1
		wrong["legs"] += 0 if (bent["from"] as Vector2).dot(way) > 0.95 and (bent["to"] as Vector2).dot(back) > 0.95 else 1
		var still: PackedVector2Array = _finger([at, at + way * rng.randf_range(0.0, 12.0)], steps)
		wrong["tap"] += 0 if int(_read(still, rng.randf_range(10.0, 215.0))["kind"]) == AtkGesture.Kind.TAP else 1
		wrong["hold"] += 0 if int(_read(still, rng.randf_range(225.0, 5000.0))["kind"]) == AtkGesture.Kind.HOLD else 1
	var all_right: bool = true
	for k in wrong:
		all_right = all_right and int(wrong[k]) == 0
	check(all_right, "400 lines of each kind with a finger's jitter are read right: swipe and its way, curve, bend and its legs, tap, hold (wrong: %s)" % str(wrong))

# --- The pad itself, with real touches --------------------------------------------------------------------------------------------
func _check_pad() -> void:
	await _settle()
	var pad: Vector2 = combat.right_dot_pos
	var said := PackedStringArray()
	var right: bool = true
	# [px, seconds, way, left thumb steering]
	for g in [[30.0, 0.06, Vector2.UP, false], [90.0, 0.1, Vector2.RIGHT, false], [300.0, 0.25, Vector2(0.7, 0.7), false], [600.0, 1.0, Vector2.LEFT, false],
			[200.0, 0.5, Vector2.DOWN, false], [50.0, 0.12, Vector2.RIGHT, true], [250.0, 0.3, Vector2.LEFT, true]]:
		if g[3]:
			_steer_at = 0.0
			_steer_pos = combat.left_dot_pos
			_touch(WEAVE, _steer_pos, true)
			steer = true
			await _rest(0.4)
		var blows: int = await _blows_of(PackedVector2Array([pad, pad + (g[2] as Vector2) * float(g[0])]), g[1])
		if g[3]:
			steer = false
			_touch(WEAVE, _steer_pos, false)
			await _settle()
		right = right and blows == 1
		said.append("%.0f px%s: %d" % [g[0], " steering" if g[3] else "", blows])
	check(right, "%.0f fps: one swipe is one strike, however long (%s)" % [fps, ", ".join(said)])

	# Every station of a press says so (atk_trace.gd), and says nothing in a normal fight.
	var trace: Script = load("res://atk_trace.gd")
	check(not trace.on and trace.lines.is_empty(), "the ATK log sleeps in a normal fight")
	trace.start()
	trace.touch = 1
	await _blows_of(PackedVector2Array([pad, pad]), 0.08)
	var told: String = "\n".join(trace.take())
	trace.on = false
	check("touch=1 pad" in told and "touch=1 lift TAP" in told and "touch=1 swing" in told and not "dropped" in told, "a tap is followed from the pad to the swing")
	var tap: int = await _blows_of(PackedVector2Array([pad, pad]), 0.08)
	var hold: int = await _blows_of(PackedVector2Array([pad, pad]), 0.6)
	var before: int = combat.move_count
	_touch(ATK, pad, true)
	await _rest(0.1)
	var gone := InputEventScreenTouch.new()
	gone.index = ATK
	gone.position = root.get_final_transform() * (pad + Vector2(200.0, 0.0))
	gone.canceled = true
	Input.parse_input_event(gone)
	Input.flush_buffered_events()
	await _settle()
	check(tap == 1 and hold == 0 and combat.move_count == before and combat.right_touch_id == -1, "%.0f fps: a tap is one blow (%d), a guard held and let go none (%d), a touch the system takes away none (%d)" % [fps, tap, hold, combat.move_count - before])

	before = combat.move_count
	_steer_at = 0.0
	_steer_pos = combat.left_dot_pos
	_touch(WEAVE, _steer_pos, true)
	steer = true
	await _rest(0.4)
	_touch(ATK, pad, true)
	await _rest(0.12)
	steer = false
	_touch(WEAVE, _steer_pos, false)
	await _rest(0.2)
	_touch(ATK, pad, false)
	await _settle()
	check(combat.move_count == before, "%.0f fps: the left thumb lifting strikes nothing while ATK is held (%d)" % [fps, combat.move_count - before])

	var feints: int = combat.duel_feint_breaks
	var bent: int = await _blows_of(PackedVector2Array([pad, pad + Vector2(110.0, 0.0), pad + Vector2(10.0, 30.0)]), 0.25)
	check(bent == 1 and combat.duel_feint_breaks == feints + 1, "%.0f fps: a sharply bent swipe is one feint break (%d blow, %d feint)" % [fps, bent, combat.duel_feint_breaks - feints])

	before = combat.move_count
	for k in range(3):
		await _draw_line(PackedVector2Array([pad, pad + Vector2(120.0, 0.0)]), 0.09)
		await _rest(0.07)
	await _settle()
	check(combat.move_count - before == 3, "%.0f fps: three quick swipes are three strikes (%d)" % [fps, combat.move_count - before])
