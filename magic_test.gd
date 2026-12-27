extends SceneTree

# Elemental WEAVE magic gate: 4 elements x low / mid / max intensity spawn the right
# size and speed, charge the right mana, change form at the three thresholds, do
# their own thing on a hit, and leave nothing behind.
#   godot --headless --fixed-fps 60 --path . -s res://magic_test.gd

class ErrorTrap extends Logger:
	var hits: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		hits.append("%s:%d %s() %s %s" % [file, line, function, code, rationale])

var scene_node: Node = null
var player: Node3D = null
var combat: Node = null
var studio: Control = null
var magic: Node3D = null
var failures: Array[String] = []
var trap := ErrorTrap.new()
var _saved := PackedByteArray()
var _had_profile: bool = false

func _initialize() -> void:
	OS.add_logger(trap)
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _physics(n: int) -> void:
	for i in range(n):
		await physics_frame

func tune(key: String) -> float:
	return player.data_store.tuning_get(key)

func _main() -> void:
	await _frames(20)
	player = scene_node.get_node("Player")
	combat = scene_node.get_node("CombatManager")
	studio = scene_node.get_node("DevStudio")
	magic = combat.magic
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	player.data_store.tuning["immortal_mode"] = true
	_check_data()
	await _check_casts()
	_check_mana()
	await _check_effects()
	await _check_input()
	await _check_orb()
	_finish()

func _check_data() -> void:
	check(magic != null and magic.active(), "the elements are the default magic (magic_mode 1)")
	for e in magic.ELEMENTS:
		for suffix in ["size", "size_max", "speed", "speed_max", "dmg", "mana"]:
			var key: String = "magic_%s_%s" % [e, suffix]
			check(CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key), "slider %s" % key)
	for key in magic.THRESHOLD_KEYS:
		check(CombatData.TUNING_SPEC.has(key), "threshold %s is a slider" % key)
	check(tune("magic_th1") < tune("magic_th2") and tune("magic_th2") < tune("magic_th3"), "the three thresholds rise")
	check(magic.stage_for(0.0) == 0 and magic.stage_for(0.5) == 1 and magic.stage_for(0.8) == 2 and magic.stage_for(1.0) == 3, "stages 0-3 across the thresholds")
	check(is_equal_approx(magic.intensity_for(0.0), 0.0) and is_equal_approx(magic.intensity_for(99.0), 1.0), "the hold runs from 0 to 1")
	for id in ["magic_fire", "magic_water", "magic_air", "magic_stone"]:
		check(Grade_has_moment(id), "moment %s names a grade" % id)

func Grade_has_moment(id: String) -> bool:
	var spec: Dictionary = (load("res://grade.gd") as GDScript).moments().get(id, {})
	return str(spec.get("grade", "")) != ""

func _free_projectiles() -> void:
	for p in combat.projectiles:
		p["timer"] = 0.0
		(p["mesh"] as MeshInstance3D).visible = false

func _check_casts() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var children_before: int = combat.get_child_count()
	var pool_before: int = combat.projectiles.size()
	for e in magic.ELEMENTS:
		var last_size: float = 0.0
		var last_speed: float = 0.0
		var last_mana: float = 0.0
		for i in [0.0, 0.5, 1.0]:
			_free_projectiles()
			player.mana = player.max_mana
			check(magic.cast(e, i), "%s at %.1f casts" % [e, i])
			var got: Dictionary = magic.last_cast
			var want_size: float = lerpf(tune("magic_%s_size" % e), tune("magic_%s_size_max" % e), i)
			var want_speed: float = lerpf(tune("magic_%s_speed" % e), tune("magic_%s_speed_max" % e), i)
			var want_mana: float = tune("magic_%s_mana" % e) * (1.0 + tune("magic_mana_growth") * i)
			check(is_equal_approx(got["size"], want_size) and is_equal_approx(got["speed"], want_speed), "%s %.1f: size %.2f, speed %.1f" % [e, i, got["size"], got["speed"]])
			check(is_equal_approx(player.max_mana - player.mana, want_mana), "%s %.1f: costs %.1f mana" % [e, i, want_mana])
			var flying: Dictionary = {}
			for p in combat.projectiles:
				if p["timer"] > 0.0:
					flying = p
			check(not flying.is_empty() and absf((flying["vel"] as Vector3).length() - want_speed) < 0.01 and flying["element"] == e, "%s %.1f: the projectile flies at that speed" % [e, i])
			check(got["size"] > last_size and got["speed"] > last_speed and got["mana"] > last_mana, "%s grows with intensity" % e)
			last_size = got["size"]
			last_speed = got["speed"]
			last_mana = got["mana"]
	check(magic.last_cast["stage"] == 3, "full intensity is stage 3")
	_free_projectiles()
	await _frames(2)
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= orphans_before and combat.get_child_count() == children_before and combat.projectiles.size() == pool_before, "twelve casts leave no orphans and the pool stays %d" % pool_before)

func _check_mana() -> void:
	_free_projectiles()
	player.mana = 3.0
	check(not magic.cast("fire", 0.0) and is_equal_approx(player.mana, 3.0), "without mana for even a quick cast nothing is cast or spent")
	var base: float = magic.mana_for("fire", 0.0)
	player.mana = base * 1.5
	_free_projectiles()
	check(magic.cast("fire", 1.0), "with less mana than full it still casts")
	check(magic.last_cast["intensity"] < 1.0 and player.mana >= -0.001, "at the intensity the mana pays for (%.2f)" % magic.last_cast["intensity"])
	_free_projectiles()
	player.mana = player.max_mana

func _fire_at_rival(e: String, i: float) -> Dictionary:
	_free_projectiles()
	combat.reset_duel()
	await _physics(3)
	var rival: Node3D = combat.primary_rival()
	player.global_position = Vector3(0.0, player.global_position.y, 0.0)
	rival.global_position = Vector3(0.0, rival.global_position.y, -6.0)
	player.cam_rot_y = 0.0
	player.mana = player.max_mana
	player.hitstop_timer = 0.0
	# A clean rival and a clean beat each time.
	var fresh: Dictionary = combat.target_stats[rival]
	fresh["state_timer"] = 0.0
	fresh["ai_state"] = combat.AIState.IDLE
	fresh["burn_t"] = 0.0
	fresh["slow_t"] = 0.0
	studio.director.reset_beat()
	studio.director.clear_cooldowns()
	var hp0: float = combat.target_stats[rival]["hp"]
	magic.cast(e, i)
	var grade_on_cast: String = studio.director.grade_name
	for n in range(90):
		await physics_frame
		if combat.target_stats[rival]["hp"] < hp0:
			break
	return {"rival": rival, "hp0": hp0, "s": combat.target_stats[rival], "grade": grade_on_cast}

func _check_effects() -> void:
	player.data_store.tuning["trick_director"] = false # the grade for itself; whose turn it is belongs to hits_test.gd
	var fire: Dictionary = await _fire_at_rival("fire", 1.0)
	check(fire["s"]["hp"] < fire["hp0"] and float(fire["s"].get("burn_t", 0.0)) > 0.0, "fire hits and sets the rival burning")
	var hp_hit: float = fire["s"]["hp"]
	await _physics(60)
	check(fire["s"]["hp"] < hp_hit, "the burn keeps hurting (%.0f -> %.0f)" % [hp_hit, fire["s"]["hp"]])
	check(magic.explosions >= 1, "a stage 3 fire ball explodes")
	check(fire["grade"] == "crimson_drench", "and flashes the crimson grade when it is cast")
	var small: Dictionary = await _fire_at_rival("fire", 0.0)
	var blasts: int = magic.explosions
	check(small["s"]["hp"] < small["hp0"] and blasts == magic.explosions and magic.last_cast["stage"] == 0, "a quick fire ball does not explode")
	var water: Dictionary = await _fire_at_rival("water", 0.5)
	check(float(water["s"].get("slow_t", 0.0)) > 0.0 and magic.slow_factor(water["s"]) < 1.0, "water slows the rival (x%.2f)" % magic.slow_factor(water["s"]))
	await _physics(240)
	check(is_equal_approx(magic.slow_factor(water["s"]), 1.0), "and the slow wears off")
	var air: Dictionary = await _fire_at_rival("air", 1.0)
	var air_hitstun: float = float(air["s"]["state_timer"])
	check(int(air["s"]["ai_state"]) == combat.AIState.STAGGERED and float(air["s"]["state_timer"]) >= 1.0, "air leaves a long hitstun (%.2f s)" % float(air["s"]["state_timer"]))
	var air_low: Dictionary = await _fire_at_rival("air", 0.0)
	check(float(air_low["s"]["state_timer"]) < air_hitstun and float(air_low["s"]["state_timer"]) >= 0.4, "shorter at low intensity")
	var stone: Dictionary = await _fire_at_rival("stone", 1.0)
	check(int(stone["s"]["ai_state"]) == combat.AIState.LAUNCHED or (stone["s"]["vel"] as Vector3).length() > 12.0, "stone throws the rival hard")
	# A raised guard does not stop it.
	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL
	combat.reset_duel()
	await _physics(3)
	var rival: Node3D = combat.primary_rival()
	var s: Dictionary = combat.target_stats[rival]
	s["guard_timer"] = 5.0
	var posture0: float = s["posture"]
	rival.global_position = Vector3(0.0, rival.global_position.y, -6.0)
	player.global_position = Vector3(0.0, player.global_position.y, 0.0)
	rival.look_at(player.global_position * Vector3(1, 0, 1) + Vector3(0, rival.global_position.y, 0))
	_free_projectiles()
	player.mana = player.max_mana
	magic.cast("stone", 1.0)
	for n in range(90):
		await physics_frame
		if float(s["guard_timer"]) <= 0.0:
			break
	check(float(s["guard_timer"]) <= 0.0 and s["posture"] > posture0, "a stone ball breaks the guard")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	combat.reset_duel()
	studio.director.reset_beat()
	_free_projectiles()
	await _physics(2)

func _check_input() -> void:
	# The real flow: thumb down, flick, hold, lift.
	var before: int = magic.cast_count
	player.mana = player.max_mana
	_free_projectiles()
	var now: int = Time.get_ticks_msec()
	combat.left_weave_touch_id = 4
	combat.left_press_time = now / 1000.0 - 1.0
	combat._start_left_orb(Vector2(300, 300))
	combat.left_press_time = now / 1000.0 - 1.0
	combat._register_weave_step(Vector2(0.0, -60.0), now)
	check(magic.element == "fire" and combat.player.state != PlayerController.MoveState.DASH, "an UP flick picks fire and does not step")
	combat._register_weave_step(Vector2(-60.0, 0.0), now + 400)
	check(magic.element == "water", "a later flick changes the element")
	combat._release_left_orb(Vector2(300, 300))
	combat.left_weave_touch_id = -1
	check(magic.cast_count == before + 1 and magic.last_cast["element"] == "water", "lifting the thumb casts it")
	check(absf(magic.last_cast["intensity"] - magic.intensity_for(1.0)) < 0.05, "at the intensity of a one second hold (%.2f)" % magic.last_cast["intensity"])
	for dir_name in ["UP", "DOWN", "LEFT", "RIGHT"]:
		check(magic.BY_FLICK.has(dir_name), "%s picks %s" % [dir_name, magic.BY_FLICK[dir_name]])
	_free_projectiles()
	player.data_store.tuning["magic_mode"] = 0.0
	check(not magic.active(), "magic_mode 0 hands the weave back to the Runic spells")
	player.data_store.tuning["magic_mode"] = 1.0
	await _frames(1)

func _check_orb() -> void:
	var orb: MeshInstance3D = magic._orb
	var now: float = Time.get_ticks_msec() / 1000.0
	combat.left_weave_touch_id = 7
	var sizes: Array[float] = []
	for hold in [0.05, 0.6, 1.6]:
		combat.left_press_time = now - hold
		magic._process(0.016)
		check(orb.visible, "the charge orb shows at %.2f s" % hold)
		sizes.append(orb.scale.x)
	check(sizes[0] < sizes[1] and sizes[1] < sizes[2], "and grows with the hold (%.2f, %.2f, %.2f)" % [sizes[0], sizes[1], sizes[2]])
	var tpp: float = orb.global_position.distance_to(player.global_position + Vector3(0, 1.2, 0))
	player.set_view_lock(2)
	await _frames(90)
	magic._process(0.016)
	var fpp: float = orb.global_position.distance_to(player.camera.global_position)
	check(tpp < 2.0 and fpp < 1.2, "visible beside the hand in third person (%.2f m) and first (%.2f m)" % [tpp, fpp])
	# The orb must not hide the view: its width at full charge, as a share of the screen height (h list, 2026-12-22).
	var orb_r: float = magic.BASE_RADIUS * orb.scale.x
	var share: float = orb_r / maxf(0.05, fpp * tan(deg_to_rad(player.camera.fov) * 0.5))
	check(share < 0.22, "the full charge orb covers under 22%% of the screen height in first person (%.0f%%)" % (share * 100.0))
	player.state = PlayerController.MoveState.HITSTUN
	player.slash_anim_lock = 0.0
	player._update_locomotion_clips()
	check(not player.is_unarmed() or player.current_anim_clip == "fist_idle_fpp", "first person keeps the hands in view when hit (%s)" % player.current_anim_clip)
	player.state = PlayerController.MoveState.GROUND
	check(orb.get_parent() == magic._anchor and player.vfx_near_plane_offenders().is_empty(), "the orb rides the palm anchor and never sits at the near plane (first person)")
	var aim: Vector3 = -player.camera.global_transform.basis.z
	var released: Vector3 = magic.release_origin(player.camera.global_position + aim * 0.2, aim)
	check((released - player.camera.global_position).dot(aim) >= 0.9 - 0.001, "a release starts at least 0.9 m ahead of the eye on the aim ray (%.2f m)" % (released - player.camera.global_position).dot(aim))
	var anchors: int = 0
	for c in magic.get_children():
		anchors += 1 if c.name.begins_with("PalmAnchor") else 0
	magic._process(0.016)
	check(anchors == 1, "one pooled palm anchor, reused")
	player.set_view_lock(0)
	combat.left_weave_touch_id = -1
	magic._process(0.016)
	check(not orb.visible, "and gone when the thumb is up")

func _finish() -> void:
	Engine.time_scale = 1.0
	scene_node.queue_free()
	await _frames(10)
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_saved)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	for hit in trap.hits:
		print("  ENGINE " + hit)
	if failures.is_empty() and trap.hits.is_empty():
		print("MAGIC_TEST_PASS")
		quit(0)
	else:
		print("MAGIC_TEST_FAIL: %d assertion(s), %d engine error(s)/warning(s)" % [failures.size(), trap.hits.size()])
		quit(1)
