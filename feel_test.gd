extends SceneTree

# Gate [39]: how the game feels in the hand (block "FEEL FIRST"), measured in the running game.
#   blows   the fist is on the rival when it counts, the rival bends in the same tick and the way the blow went; out of reach it misses; so do the rival's
#   dash    each preset goes its metres in its seconds, begins on the next tick, brakes, stands, is seen all the time and ends in front of a rival
const DashRules := preload("res://dash_rules.gd")
const Touch := preload("res://body_touch.gd")

var fails: int = 0
var studio: Control = null
var player: PlayerController = null
var combat: Node = null
var ds: Node = null
var rival: Node3D = null
var _files: Dictionary = {}

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _stick(v: Vector2) -> void:
	player.is_left_dragging = v != Vector2.ZERO
	player.left_touch_id = 5 if v != Vector2.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	player.left_touch_current = player.left_touch_start + v

func _marks(gap: float) -> void:
	_stick(Vector2.ZERO)
	combat.reset_duel()
	player.revive(Vector3(6.0, 1.0, gap * 0.5)) # beside the block in the middle of the arena
	rival.global_position = Vector3(6.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	player.dash_cd_timer = 0.0
	await _ticks(30)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _toward() -> Vector3:
	return _flat(rival.global_position - player.global_position).normalized()

func _main() -> void:
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["rival_hp_mult", 40.0], ["target_taunt_s", 0.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _ticks(30)
	rival = combat.primary_rival()
	await _dash()
	await _blows()
	await _his_blows()
	_restore()
	print("FEEL_TEST_PASS" if fails == 0 else "FEEL_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

# One dash: {way, ticks, first, after, seen, gap}
func _one_dash(dir: Vector3, big: bool = false) -> Dictionary:
	var from: Vector3 = player.global_position
	var out: Dictionary = {"seen": true, "ticks": 0, "first": 0.0, "top": 0.0, "last": 0.0}
	if big:
		player.trigger_superdash_pierce()
	else:
		player.trigger_dash(dir)
	var before: Vector3 = from
	for i in range(90):
		await physics_frame
		var moved: float = _flat(player.global_position - before).length()
		before = player.global_position
		if i == 0:
			continue # this signal comes before the tick runs
		out["seen"] = bool(out["seen"]) and player.visual_root.visible and player.visual_root.scale.y > 0.5
		if int(out["ticks"]) == 0:
			out["first"] = moved
		out["ticks"] = int(out["ticks"]) + 1
		out["top"] = maxf(float(out["top"]), moved * 60.0)
		if player.state != PlayerController.MoveState.DASH:
			out["last"] = moved * 60.0
			break
	out["way"] = _flat(player.global_position - from).length()
	out["gap"] = _flat(rival.global_position - player.global_position).length()
	await _ticks(12)
	out["after"] = _flat(player.global_position - from).length() - float(out["way"])
	out["seen"] = bool(out["seen"]) and player.visual_root.visible
	return out

func _dash() -> void:
	var line: PackedStringArray = []
	for k in range(3):
		ds.tuning["dash_preset"] = float(k)
		var want: Array = DashRules.numbers(player)
		for dir_name in ["f", "b", "l", "r"]:
			await _marks(30.0)
			var turn: float = {"f": 0.0, "b": PI, "l": PI * 0.5, "r": -PI * 0.5}[dir_name]
			var d: Dictionary = await _one_dash(_toward().rotated(Vector3.UP, turn))
			check(absf(float(d["way"]) - float(want[0])) < 0.25 and absi(int(d["ticks"]) - int(roundf(float(want[1]) * 60.0))) <= 1, "dash %s %s: %.2f m in %d ticks (wanted %.1f m in %.2f s)" % ["ABC"[k], dir_name, d["way"], d["ticks"], want[0], want[1]])
			check(float(d["first"]) > 0.3 and float(d["after"]) < 0.35 and bool(d["seen"]), "  begins at once (%.2f m on the first tick), stands (%.2f m after it), is seen all the time (%s)" % [d["first"], d["after"], d["seen"]])
			if dir_name == "f":
				line.append("%s %.1f m %.2f s top %.0f m/s" % ["ABC"[k], d["way"], float(d["ticks"]) / 60.0, d["top"]])
	print("DASH ", " | ".join(line))
	ds.tuning["dash_preset"] = 1.0
	for gap in [2.0, 4.0, 7.0]:
		await _marks(gap)
		var d: Dictionary = await _one_dash(_toward())
		check(float(d["gap"]) > 1.2 and float(d["gap"]) < 1.9 and rival.global_position.z < player.global_position.z, "a dash at a rival %.0f m away ends %.2f m in front of him" % [gap, d["gap"]])
	await _marks(9.0)
	var s: Dictionary = await _one_dash(_toward(), true)
	check(float(s["gap"]) > 1.2 and float(s["gap"]) < 1.9 and rival.global_position.z < player.global_position.z, "a superdash too (%.2f m, went %.2f m in %d ticks, planned %.2f m, halted %s)" % [s["gap"], s["way"], s["ticks"], player.dash.length, player.dash.halted])
	await _marks(30.0)
	s = await _one_dash(_toward(), true)
	print("SUPERDASH %.1f m %.2f s top %.0f m/s" % [s["way"], float(s["ticks"]) / 60.0, s["top"]])
	# The pause: a press too early waits for it, it is not lost and does not come sooner.
	await _marks(30.0)
	player.trigger_dash(Vector3.RIGHT)
	await _ticks(25)
	check(player.state != PlayerController.MoveState.DASH and player.dash_cd_timer > 0.0, "a pause after the dash (%.2f s left)" % player.dash_cd_timer)
	player.trigger_dash(Vector3.RIGHT)
	check(player.state != PlayerController.MoveState.DASH, "the next one is not out before it")
	await _ticks(14)
	check(player.state == PlayerController.MoveState.DASH, "a press in the pause goes off right after it")
	# A blow pressed in the dash comes out of its brake.
	await _marks(5.0)
	player.trigger_dash(_toward())
	await _ticks(3)
	combat.contact_log.clear()
	combat.trigger_tap_attack()
	await _ticks(24)
	check(not combat.contact_log.is_empty(), "a blow pressed inside a dash is not lost")
	# Running stays slower than the dash near a rival, the arena is crossed as fast as ever.
	var want_b: Array = DashRules.numbers(player)
	await _marks(6.0)
	_stick(Vector2(76.0, 0.0))
	await _ticks(30)
	var near: float = _flat(player.velocity).length()
	await _marks(60.0)
	_stick(Vector2(76.0, 0.0))
	await _ticks(30)
	var far: float = _flat(player.velocity).length()
	_stick(Vector2.ZERO)
	check(near < float(want_b[0]) / float(want_b[1]) * 0.85 and far > near * 1.3, "sprint beside the rival %.1f m/s, far from him %.1f m/s, the dash %.1f m/s on average" % [near, far, float(want_b[0]) / float(want_b[1])])
	# Linked matches: the same dash on both phones, whatever the sliders say.
	ds.tuning["dash_preset"] = 2.0
	ds.tuning["dash_b_m"] = 15.0
	player.pvp_rules = true
	var linked: Array = DashRules.numbers(player)
	player.pvp_rules = false
	ds.tuning["dash_preset"] = 1.0
	ds.tuning["dash_b_m"] = 8.0
	check(is_equal_approx(float(linked[1]), 0.30) and absf(float(linked[0]) - 8.0) < 0.01, "linked: preset B for everybody (%.1f m, %.2f s)" % linked)

var _look_now: bool = false
var _gap: float = INF

func _on_pose() -> void:
	if _look_now:
		_look_now = false
		_gap = float(Touch.blow(player.active_skeleton, _skeleton(rival))["gap"])

func _skeleton(node: Node3D) -> Skeleton3D:
	for s in node.find_children("*", "Skeleton3D", true, false):
		if (s as Skeleton3D).find_bone("Hand_L") >= 0 and (s as Skeleton3D).is_visible_in_tree():
			return s
	return null

# {hit, gap, bent: the rival's recoil in the tick of the blow}
func _one_blow(what: String, gap: float) -> Dictionary:
	await _marks(gap)
	combat.contact_log.clear()
	var s: Dictionary = combat.target_stats[rival]
	var hp: float = s["hp"]
	s["react_t"] = 0.0
	_gap = INF
	match what:
		"light 1", "light 2", "light 3":
			combat.tap_combo_step = int(what.right(1)) - 1
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		"heavy": combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		"swipe": combat.trigger_fast_swipe(Vector2.RIGHT, 500.0)
		"feint": combat.trigger_feint_break(Vector2.RIGHT, Vector2.LEFT)
	for i in range(40):
		await physics_frame
		if not combat.contact_log.is_empty():
			break
	var out: Dictionary = {"hit": float(s["hp"]) < hp, "bent": float(s.get("react_t", 0.0)) > 0.0}
	_look_now = true
	for i in range(3):
		await process_frame
	out["gap"] = _gap * 100.0
	await _ticks(50)
	return out

func _blows() -> void:
	player.active_skeleton.skeleton_updated.connect(_on_pose)
	for what in ["light 1", "light 2", "light 3", "swipe", "heavy", "feint"]:
		for row in [["near", 1.2], ["middle", 2.2]]:
			var d: Dictionary = await _one_blow(what, row[1])
			check(bool(d["hit"]) and float(d["gap"]) < 10.0 and bool(d["bent"]), "%s, %s: it counts with the fist %.1f cm from the skin, the rival bends at once (%s)" % [what, row[0], d["gap"], d["bent"]])
		var out: Dictionary = await _one_blow(what, 5.0)
		check(not bool(out["hit"]) and float(out["gap"]) > 60.0, "%s from 5 m misses by %.1f m" % [what, float(out["gap"]) / 100.0])
	# Struck in the dash's brake, the rival beside him: he turns to him, but not behind his back.
	player.is_locked_on = false
	player.active_skeleton.skeleton_updated.disconnect(_on_pose)

# The rival's lunge: his blow counts where his fist can be, not metres before it.
func _his_blows() -> void:
	for row in [["close by", 3.0, true], ["out of his lunge", 9.0, false]]:
		await _marks(row[1])
		var s: Dictionary = combat.target_stats[rival]
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		player.hp = player.max_hp
		player.data_store.tuning["immortal_mode"] = false
		combat._begin_telegraph(s, rival)
		s["feint_pending"] = false
		s["combo_left"] = 1
		var at: float = -1.0
		for i in range(150):
			await physics_frame
			if player.hp < player.max_hp and at < 0.0:
				at = _flat(rival.global_position - player.global_position).length()
				break
			if int(s["combo_left"]) < 1:
				break
		check((at > 0.0 and at < 1.6) if row[2] else at < 0.0, "his blow from %s: %s" % [row[0], "lands %.2f m from body to body" % at if at > 0.0 else "misses"])
		combat.ai_mode = combat.AIMode.STATIC_BAG
		player.data_store.tuning["immortal_mode"] = true

func _restore() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
