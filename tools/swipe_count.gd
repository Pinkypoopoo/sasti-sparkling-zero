extends SceneTree

# How many blows one gesture on the ATK pad gives. Real touches in real time (gestures are timed on the wall clock).
#   godot --headless --path . -s res://tools/swipe_count.gd -- 45
#   godot --headless --path . -s res://tools/swipe_count.gd -- 60
# Swipes of 30 to 600 px in 60 ms to 1.5 s, eight directions, with the jitter of a finger; the same while the left thumb steers;
# gestures that are no swipe (tap, still hold, the left thumb lifting); bent swipes; separate swipes in quick succession.
# One line per group: how many blows came out, and what was expected.

const ATK: int = 3
const WEAVE: int = 5
const WAYS: Array[Vector2] = [Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1)]
var player: Node3D = null
var combat: Node = null
var rival: Node3D = null
var rng := RandomNumberGenerator.new()
var fps: float = 60.0
var steer: bool = false
var _steer_at: float = 0.0
var _steer_pos: Vector2 = Vector2.ZERO

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _touch(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _slide(index: int, from: Vector2, to: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * to
	e.relative = root.get_final_transform().basis_xform(to - from)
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

# One drawn frame; the left thumb walks on, slowly, in a small circle.
func _frame() -> float:
	await process_frame
	_calm()
	if steer:
		_steer_at += 1.0 / fps
		var next: Vector2 = combat.left_dot_pos + Vector2.from_angle(_steer_at * 1.5) * 34.0
		_slide(WEAVE, _steer_pos, next)
		_steer_pos = next
	return root.get_process_delta_time()

func _rest(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await _frame()

func _settle() -> void:
	var until: int = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < until:
		await _frame()
		if not combat.strike_pending() and combat._strike_queue.is_empty() and combat._strike_gap <= 0.0 and player.hitstop_timer <= 0.0 and player.is_on_floor():
			break
	await _rest(0.08)

# The finger goes down at the first point, along the line in `seconds` (two events a frame, like a 120 Hz screen), and lifts.
func _draw_line(line: PackedVector2Array, seconds: float) -> void:
	var length: float = 0.0
	for i in range(1, line.size()):
		length += line[i - 1].distance_to(line[i])
	var at: Vector2 = line[0]
	_touch(ATK, at, true)
	var began: int = Time.get_ticks_msec()
	while true:
		await _frame()
		var done: float = clampf(float(Time.get_ticks_msec() - began) / (seconds * 1000.0), 0.0, 1.0)
		for k in range(2):
			var want: float = length * (done - (0.5 / fps / seconds if k == 0 else 0.0))
			var next: Vector2 = line[0]
			for i in range(1, line.size()):
				var leg: float = line[i - 1].distance_to(line[i])
				next = line[i - 1].lerp(line[i], clampf(want / maxf(leg, 0.001), 0.0, 1.0))
				if want <= leg:
					break
				want -= leg
			next += Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
			if length > 0.0 or next.distance_to(at) > 0.5:
				_slide(ATK, at, next)
				at = next
		if done >= 1.0:
			break
	_touch(ATK, at, false)

func _blows_of(line: PackedVector2Array, seconds: float) -> int:
	var before: int = combat.move_count
	await _draw_line(line, seconds)
	await _settle()
	return combat.move_count - before

func _tally(counts: Dictionary, blows: int) -> void:
	counts[blows] = int(counts.get(blows, 0)) + 1

func _say(what: String, counts: Dictionary, expected: String) -> void:
	var parts := PackedStringArray()
	var keys: Array = counts.keys()
	keys.sort()
	for k in keys:
		parts.append("%dx %d blow%s" % [counts[k], k, "" if k == 1 else "s"])
	print("SWIPES %.0f fps | %s | %s | expected %s" % [fps, what, ", ".join(parts), expected])

func _main() -> void:
	for i in range(40):
		await physics_frame
	fps = float(OS.get_cmdline_user_args()[0]) if not OS.get_cmdline_user_args().is_empty() else 60.0
	Engine.max_fps = int(fps)
	rng.seed = 7
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	player.data_store.tuning["immortal_mode"] = true
	player.data_store.tuning["cam_view_lock"] = 1
	combat.reset_duel()
	await _settle()
	var pad: Vector2 = combat.right_dot_pos

	for with_left in [false, true]:
		for px in [30.0, 60.0, 120.0, 300.0, 600.0]:
			var counts: Dictionary = {}
			for seconds in [0.06, 0.15, 0.5, 1.5]:
				for w in range(WAYS.size()):
					if (w + int(seconds * 100.0)) % 2 == 1: # every other direction, the odd ones at the next speed
						continue
					if with_left:
						_steer_at = 0.0
						_steer_pos = combat.left_dot_pos
						_touch(WEAVE, _steer_pos, true)
						steer = true
						await _rest(0.45)
					_tally(counts, await _blows_of(PackedVector2Array([pad, pad + WAYS[w].normalized() * px]), seconds))
					if with_left:
						steer = false
						_touch(WEAVE, _steer_pos, false)
						await _settle()
			_say("one swipe of %3.0f px, 60 ms to 1.5 s%s" % [px, ", left thumb steering" if with_left else ""], counts, "1 each")

	var taps: Dictionary = {}
	for i in range(8):
		_tally(taps, await _blows_of(PackedVector2Array([pad, pad]), 0.07))
	_say("a tap", taps, "1 each")
	var holds: Dictionary = {}
	for seconds in [0.3, 0.4, 0.7, 1.2]:
		_tally(holds, await _blows_of(PackedVector2Array([pad, pad]), seconds))
	_say("a still hold of 0.3 to 1.2 s (guard)", holds, "0")
	var lifts: Dictionary = {}
	for i in range(4):
		var before: int = combat.move_count
		_steer_pos = combat.left_dot_pos
		_touch(WEAVE, _steer_pos, true)
		steer = true
		await _rest(0.45)
		_touch(ATK, pad, true)
		await _rest(0.15)
		steer = false
		_touch(WEAVE, _steer_pos, false)
		await _rest(0.25)
		_touch(ATK, pad, false)
		await _settle()
		_tally(lifts, combat.move_count - before)
	_say("ATK held, the left thumb lifts", lifts, "0")
	var bends: Dictionary = {}
	var feints: int = combat.duel_feint_breaks
	for w in range(WAYS.size()):
		var out: Vector2 = pad + WAYS[w].normalized() * 110.0
		_tally(bends, await _blows_of(PackedVector2Array([pad, out, out - WAYS[w].normalized().rotated(0.3) * 100.0]), 0.25))
	_say("a sharply bent swipe, %d of 8 read as a feint" % (combat.duel_feint_breaks - feints), bends, "1 each")

	# Separate swipes: three in a row, then ten seconds of them.
	for w in [2, 0, 4]:
		var burst: Dictionary = {}
		for i in range(4):
			var before: int = combat.move_count
			for k in range(3):
				await _draw_line(PackedVector2Array([pad, pad + WAYS[w] * 120.0]), 0.09)
				await _rest(0.07)
			await _settle()
			_tally(burst, combat.move_count - before)
		_say("three quick swipes %s, about 5 a second" % ["up", "", "to the side", "", "down"][w], burst, "3 each")
	for rate in [1.5, 2.0, 2.5, 3.0, 4.0]:
		var before: int = combat.move_count
		var made: int = 0
		var began: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 10000:
			var next: int = began + int(1000.0 * float(made + 1) / rate)
			await _draw_line(PackedVector2Array([pad, pad + Vector2(120.0, 0.0)]), 0.09)
			made += 1
			while Time.get_ticks_msec() < next:
				await _frame()
		await _settle()
		print("SWIPES %.0f fps | %.1f swipes a second to the side for 10 s | %d swipes, %d blows" % [fps, rate, made, combat.move_count - before])
	quit()
