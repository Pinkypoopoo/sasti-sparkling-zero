extends "res://tools/teach_bot.gd"

# Gate [33]: the teaching fight, played with real touches on the test phone's screen. Every step waits for the player (nothing at all, and the
# wrong thing, change nothing), his blow hangs in the air until it is answered, the right gesture goes on, the KO ends in the main menu.
# No damage, no record, no trace: the sliders it borrows are back, also in a save made in the middle. SKIP works at the worst moment, the
# second time works like the first. The line is short and fits, nothing of it lies on a button.
#   godot --headless --path . -s res://teach_test.gd        (real time: gestures and pauses are on the clock)

const Keys := preload("res://keys.gd")
const TouchLayout := preload("res://touch_layout.gd")
const TeachFight := preload("res://teach_fight.gd")
var failures: Array[String] = []
var _had: bool = false
var _saved := PackedByteArray()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _initialize() -> void:
	_had = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	TouchLayout.pretend = {"dpi": 293, "screen": Vector2i(1600, 720), "safe": Rect2i(67, 0, 1533, 720)}
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _main() -> void:
	await rest(0.2)
	root.size = Vector2i(1600, 720)
	await rest(0.8)
	find_parts()
	_check_lines()
	await _check_lesson()
	await _check_skip()
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("TEACH_TEST_PASS" if failures.is_empty() else "TEACH_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)

func _check_lines() -> void:
	var long := PackedStringArray()
	var ids := PackedStringArray()
	for it in TeachFight.STEPS:
		ids.append(it["id"])
		for key in ["say", "keys", "now", "now_keys", "again"]:
			var text: String = str(it.get(key, "")).format(Keys.names({})) # {guard} is the name of a key
			if text.length() > 36 or text.contains("\n") or text.contains("{"):
				long.append(text)
	check(ids == PackedStringArray(["move", "string", "dodge", "guard", "parry", "spell", "ko", "end"]), "it teaches move, 3-tap string, dodge, guard, parry, one spell and the KO (%s)" % ", ".join(ids))
	check(long.is_empty(), "one short line at a time, 36 letters at most%s" % ("" if long.is_empty() else ": " + " | ".join(long)))

func _rival_state() -> int:
	return int(combat.target_stats[combat.primary_rival()]["ai_state"])

# What a lost player does: nothing for a while, then something else than what is asked.
func _get_it_wrong(id: String) -> void:
	var atk: Vector2 = studio.touch.centre("atk")
	match id:
		"move", "spell":
			await press(RIGHT, atk, 0.08)
		"string":
			await stroke(LEFT, thumb(), thumb() + Vector2(0.0, 90.0), 0.1)
		"dodge":
			await press(RIGHT, atk, 0.08)
			await press(RIGHT, atk, 0.5)
		"guard", "parry":
			await stroke(LEFT, thumb(), thumb() + Vector2(90.0, 0.0), 0.1)
		"ko": # the pause menu's REMATCH: full health, but not for long
			combat.reset_duel()
			await rest(0.3)
			var s: Dictionary = combat.target_stats[combat.primary_rival()]
			check(float(s["hp"]) <= float(s["max_hp"]) * player.data_store.tuning_get("teach_ko_share") + 3.0, "a reset in the last step does not make it a long fight (%.0f of %.0f)" % [float(s["hp"]), float(s["max_hp"])])

func _check_lesson() -> void:
	var ds: Node = player.data_store
	ds.tuning["cam_view_lock"] = 2
	ds.tuning["immortal_mode"] = false
	var flags: String = JSON.stringify(studio.story_mgr.story_flags)
	var records: String = JSON.stringify(studio.story_mgr.get("region_mastery"))
	menu.open()
	await rest(0.4)
	await tap_menu("teach")
	check(teach.on and not menu.is_open() and teach.id() == "move", "HOW TO FIGHT in the main menu starts it")
	await until(func() -> bool: return not studio.arena_loading(), 15.0)
	var began: float = now_s()
	var gone := PackedStringArray()
	for id in ["move", "string", "dodge", "guard", "parry", "spell", "ko"]:
		var here: bool = await until(func() -> bool: return teach.on and teach.id() == id, 6.0)
		if not here:
			check(false, "%s: the step comes (it is at '%s')" % [id, teach.id()])
			return
		var swung: bool = id in ["dodge", "guard", "parry"]
		if swung:
			check(await until(func() -> bool: return teach.hanging, 8.0), "%s: he swings and his blow hangs in the air" % id)
		await rest(1.6)
		var hits: int = combat.duel_hits_taken
		var still: bool = teach.id() == id and teach._done_ms == 0
		if swung:
			still = still and teach.hanging and _rival_state() == combat.AIState.TELEGRAPH and Engine.time_scale < 0.1
		check(still, "%s: it waits for him who does nothing" % id)
		await _get_it_wrong(id)
		await rest(0.7)
		check(teach.id() == id and teach._done_ms == 0 and is_equal_approx(player.hp, player.max_hp) and not player.is_defeated, "%s: something else instead costs nothing and changes nothing" % id)
		if id == "guard": # a save in the middle keeps the player's own values
			ds.save_to_disk(player, combat)
			var disk: Dictionary = (CombatData.read_profile() as Dictionary)["tuning"]
			check(not bool(disk["immortal_mode"]) and int(disk["cam_view_lock"]) == 2 and ds.tuning_bool("immortal_mode") and ds.tuning_get("cam_view_lock") == 1.0, "a save in the middle of it stores the player's own rules, not the borrowed ones")
		for again in range(teach.times(teach.step)):
			check(await until(func() -> bool: return still_at(id) and teach.round_no == again, 4.0), "%s: round %d comes" % [id, again + 1])
			await answer(id, 0.2)
			check(await until(func() -> bool: return not still_at(id), 3.0), "%s: the right gesture does it (%d blows of the rival, %d hits taken)" % [id, teach.swings, combat.duel_hits_taken - hits])
		check(is_equal_approx(player.hp, player.max_hp), "%s: no health lost" % id)
		gone.append("%s %.0f s" % [id, now_s() - began])
	check(await until(func() -> bool: return teach.id() == "end", 3.0) and combat.result_state == "VICTORY" and not studio.result_overlay.visible, "the KO is the last thing; no result card, only the line")
	check(await until(func() -> bool: return menu.is_open(), 6.0) and menu.page == menu.Page.MAIN and not teach.on, "then the main menu")
	print("  played with waits and mistakes: %s" % ", ".join(gone))
	_check_no_trace(flags, records)

func _check_no_trace(flags: String, records: String) -> void:
	var ds: Node = player.data_store
	check(int(ds.tuning["cam_view_lock"]) == 2 and not bool(ds.tuning["immortal_mode"]) and bool(ds.tuning.get("boss_phase2_enabled", true)) and not combat.practice and is_equal_approx(Engine.time_scale, 1.0), "the rules it borrowed are back")
	check(JSON.stringify(studio.story_mgr.story_flags) == flags and JSON.stringify(studio.story_mgr.get("region_mastery")) == records, "the KO unlocks nothing and counts for no record")
	check(not combat.blow_landed.is_connected(teach._on_blow) and not studio.touch.has("skip") and not studio.touch.has("line"), "its line and SKIP are gone")

func _check_skip() -> void:
	var flags: String = JSON.stringify(studio.story_mgr.story_flags)
	var records: String = JSON.stringify(studio.story_mgr.get("region_mastery"))
	await tap_menu("teach")
	check(teach.on and teach.id() == "move" and teach._taps == 0, "it can be played again from the menu")
	await until(func() -> bool: return not studio.arena_loading(), 15.0)
	await rest(0.3)
	# Nothing of it lies on a button, and SKIP is a thumb wide.
	var skip: Rect2 = studio.touch.rect("skip")
	var clear: bool = minf(skip.size.x, skip.size.y) >= studio.touch.thumb() - 0.1
	for mine in ["skip", "line", "thumb"]:
		for other in studio.touch.items:
			if other != mine and TouchLayout.clash(studio.touch.rect(mine), false, studio.touch.rect(other), studio.touch.is_round(other), 0.0):
				clear = false
	check(clear, "line, SKIP and the free place for the left thumb lie on no button; SKIP is %d dp" % studio.touch.size_dp("skip"))
	for id in ["move", "string", "string"]:
		await answer(id, 0.1)
		await until(func() -> bool: return not still_at(id), 3.0)
	await until(func() -> bool: return teach.id() == "dodge" and teach.hanging, 10.0)
	check(teach.hanging, "the second time goes like the first (step %s, he: state %d, %.1f m away)" % [teach.id(), _rival_state(), player.global_position.distance_to(combat.primary_rival().global_position)])
	await press(RIGHT, skip.get_center(), 0.06)
	await rest(0.4)
	check(not teach.on and menu.is_open() and menu.page == menu.Page.MAIN and is_equal_approx(Engine.time_scale, 1.0), "SKIP in the middle of a hanging blow: main menu, time runs")
	_check_no_trace(flags, records)
	# And out through the pause menu.
	await tap_menu("teach")
	await until(func() -> bool: return not studio.arena_loading(), 15.0)
	await rest(0.4)
	studio.go_back()
	await rest(0.3)
	var paused_there: bool = studio.fp_mod.p5_pause_active and teach.on
	studio._handle_p5_blade_tap((studio.fp_mod.main_menu_rect(studio.get_viewport_rect().size) as Rect2).get_center())
	await rest(0.4)
	check(paused_there and menu.is_open() and not teach.on, "the pause menu works in it, MAIN MENU there leaves it")
	_check_no_trace(flags, records)
	menu.close()
