extends SceneTree

# Gate [43]: the five-fight run. Five different rivals, health that carries over, one bonus of three after a win, a result card, no trace in the save.
var fails: int = 0
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var ds: Node = null
var run: Node = null
var menu: Control = null

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

var _files: Dictionary = {} # his save and its backup, put back at the end

func _initialize() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()
	create_timer(200.0, true, false, true).timeout.connect(func() -> void: # never stand still for good
		print("RUN_TEST_FAIL: no end after 200 s")
		quit(1))

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _tick_past_title() -> void:
	run._at_ms -= 5000
	run.tick()

func _ko() -> void:
	var td: Node3D = combat.primary_rival()
	combat.target_stats[td]["hp"] = 1.0
	combat.apply_damage(td, 5000.0, 10.0, Vector3(0.0, 1.0, -2.0))
	await _frames(4)
	if float(combat.target_stats[td]["hp"]) > 0.0 and combat.result_state == "": # a rival with a last stand gets up once
		combat.apply_damage(td, 5000.0, 10.0, Vector3(0.0, 1.0, -2.0))
		await _frames(4)
	run.tick()

func _main() -> void:
	await _frames(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	run = studio.run
	menu = studio.menu
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var before: Dictionary = {}
	for key in ["enemy_damage", "rival_hp_mult", "vrm_rival_model", "immortal_mode", "parry_window", "player_damage_mult"]:
		before[key] = ds.tuning.get(key)
	var full: float = player.max_hp
	menu.open(menu.Page.MAIN)
	await _frames(3) # the page is laid out with the next picture
	check("run" in menu.button_ids() and "teach" in menu.button_ids(), "FIVE FIGHTS and HOW TO FIGHT are in the main menu")
	menu.act("run")
	menu.pick_player = 1
	menu.act("next")
	await _frames(3)
	check(menu.page == menu.Page.LEVEL and "level:hard" in menu.button_ids(), "fighter, then level")
	menu.act("level:easy")
	menu.act("next")
	await _frames(10)
	check(run.on and not menu.is_open() and run.level == "easy" and run.stage == 0, "FIGHT starts the first of five")
	var seen: Dictionary = {}
	for r in run.rivals:
		seen[r] = true
	check(run.rivals.size() == 5 and seen.size() == 5 and not seen.has(1), "five different rivals, never himself")
	check(int(ds.tuning_get("vrm_rival_model", 0.0)) == run.rivals[0] and is_equal_approx(ds.tuning_get("enemy_damage"), ds.tuning_get("run_dmg_easy")), "the first rival stands there with the level's numbers")
	check(is_equal_approx(player.hp, player.max_hp), "he starts whole")
	full = player.max_hp
	player.hp = full * 0.4
	await _ko()
	check(run.state == "won" and run.wins == 1, "a KO counts as a win")
	studio._sync_result_overlay()
	check(not studio.result_row.visible, "no REMATCH row inside a run")
	_tick_past_title()
	check(menu.page == menu.Page.BONUS and run.offer.size() == 3 and run.offer[0] != run.offer[1] and run.offer[1] != run.offer[2] and run.offer[0] != run.offer[2], "then three different bonuses")
	menu.back()
	check(menu.page == menu.Page.BONUS and run.on, "the back button does not throw a run away")
	run.offer[0] = "skin"
	menu.act("bonus:skin")
	await _frames(4)
	check(run.stage == 1 and is_equal_approx(player.max_hp, full * 1.2), "THICK SKIN: 20 %% more health (%.0f -> %.0f)" % [full, player.max_hp])
	check(absf(player.hp - (full * 0.4 + full * 1.2 * ds.tuning_get("run_heal_easy"))) < full * 0.05, "health carries over, plus the level's share (%.0f)" % player.hp)
	var hp_was: float = player.hp
	await _frames(60)
	check(player.hp <= hp_was + 0.01, "it does not come back by itself")
	check(ds.tuning_get("enemy_damage") > ds.tuning_get("run_dmg_easy") and studio.region_idx == (run._arena + 1) % 3, "the next one is stronger, in the next arena")
	run.taken.append_array(["edge", "guard", "weight", "calm", "blood"])
	var rules: Dictionary = run.rules(2)
	check(rules["player_damage_mult"] > before["player_damage_mult"] and rules["parry_window"] > before["parry_window"] and rules["posture_damage_mult"] > 1.0, "SHARP EDGE, LONG GUARD and HEAVY HAND change the fight")
	player.hp = 100.0
	run._on_blow(player.FighterStats.Move.SPELL)
	var after_spell: float = player.hp
	run._on_blow(0)
	check(is_equal_approx(after_spell, 100.0) and player.hp > 100.0, "BLOOD PRICE mends per landed blow, not per thrown spell")
	# What is lent never reaches the save.
	ds.save_to_disk(player, combat)
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://dev_profile.json"))
	var kept: Dictionary = doc["tuning"]
	check(is_equal_approx(float(kept["enemy_damage"]), float(before["enemy_damage"])) and is_equal_approx(float(kept["rival_hp_mult"]), float(before["rival_hp_mult"])), "a save made in a run holds his own values")
	for i in range(1, 5):
		combat.duel_damage_taken = 120.0 # what a real fight leaves behind
		combat.duel_parries_landed = 2
		combat.duel_elapsed = 25.0
		await _ko()
		_tick_past_title()
		if i < 4:
			menu.act("bonus:" + run.offer[0])
			await _frames(4)
	check(menu.page == menu.Page.RUN_END and bool(run.summary["won"]) and run.summary["wins"] == 5 and str(run.summary["rank"]) in ["S", "A", "B", "C"], "after the fifth: the result card, rank %s" % run.summary.get("rank"))
	check(is_equal_approx(float(run.summary["damage_taken"]), 480.0) and int(run.summary["parries"]) == 8 and float(run.summary["elapsed"]) >= 100.0 and int(run.summary["score"]) > 900,
		"the card adds up all fights: %.0f damage, %d parries, %.0f s, score %d" % [run.summary["damage_taken"], run.summary["parries"], run.summary["elapsed"], run.summary["score"]])
	var Run: GDScript = load("res://five_run.gd")
	var worst: Array = Run.grade("easy", 5, 400.0, 5000.0, 0, 0)
	var lost: Array = Run.grade("hard", 0, 10.0, 0.0, 10, 5)
	check(int(worst[1]) > int(lost[1]) and int(worst[1]) > 0 and str(Run.grade("easy", 5, 90.0, 0.0, 10, 5)[0]) == "S" and int(Run.grade("hard", 5, 150.0, 2000.0, 9, 3)[1]) > int(Run.grade("easy", 5, 150.0, 2000.0, 9, 3)[1]),
		"the slowest finished run is worth more than any lost one (%d, %d), a clean one is an S, Hard is worth more than Easy" % [worst[1], lost[1]])
	check(int((run.summary["best"] as Dictionary).get("wins", 0)) == 5 and studio.story_mgr.run_best.has("easy"), "the best run per level is kept")
	var same: bool = true
	for key in before:
		same = same and is_equal_approx(float(ds.tuning.get(key)), float(before[key]))
	check(same and not run.on and is_equal_approx(player.run_hp_mult, 1.0) and is_equal_approx(combat.run_warn, 1.0), "everything lent is given back")
	menu.act("run_again")
	await _frames(6)
	check(run.on and run.stage == 0 and run.taken.is_empty(), "AGAIN starts a fresh one")
	combat.result_state = "DEFEAT"
	run.tick()
	_tick_past_title()
	check(menu.page == menu.Page.RUN_END and not bool(run.summary["won"]) and run.summary["wins"] == 0, "a defeat ends it, with its own card")
	check(int((run.summary["best"] as Dictionary).get("wins", 0)) == 5, "a worse run does not beat the best")
	menu.act("run_leave")
	check(menu.page == menu.Page.MAIN, "MAIN MENU")
	menu.act("run")
	menu.act("next")
	menu.act("next")
	await _frames(4)
	menu.to_main()
	check(not run.on and is_equal_approx(float(ds.tuning.get("enemy_damage")), float(before["enemy_damage"])), "leaving on the way ends the run and gives everything back")
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("RUN_TEST_PASS" if fails == 0 else "RUN_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
