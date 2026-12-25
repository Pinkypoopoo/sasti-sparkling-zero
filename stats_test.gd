extends SceneTree

# Gate [27]: every fighter's own numbers and trait (data/fighter_stats.json) reach the fight, for the player and for the rival.
# Run: godot --headless --fixed-fps 60 --path . --script res://stats_test.gd

const FighterStats := preload("res://fighter_stats.gd")
const FighterTraits := preload("res://fighter_traits.gd")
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

func _wear(slot: int, rival_slot: int = 1) -> void:
	player.data_store.tuning["vrm_model"] = float(slot)
	player.data_store.tuning["vrm_rival_model"] = float(rival_slot)
	player.swap_custom_model("res://models/hero.glb")
	combat.seat_rival_slot(-1)
	await _stand()

func _stand(gap: float = 2.2) -> void:
	combat.reset_duel()
	combat.player_habits.clear()
	combat.combo_hits = 0
	combat.combo_timer = 0.0
	combat.tap_combo_step = 0
	combat.ai_mode = combat.AIMode.STATIC_BAG
	player.hp = player.max_hp
	player.velocity = Vector3.ZERO
	player.hitstop_timer = 0.0
	player.hitstun_timer = 0.0
	player.state = PlayerController.MoveState.GROUND
	player.is_locked_on = true
	player.lock_target = rival
	player.global_position = Vector3(0.0, 0.9, gap)
	rival.global_position = Vector3(0.0, 1.0, 0.0)
	player.visual_root.rotation.y = 0.0
	await _ticks(4)

func _damage_of(press: Callable, wait: int = 40) -> float:
	var s: Dictionary = combat.target_stats[rival]
	s["whiff_timer"] = 0.0
	var before: float = float(s["hp"])
	press.call()
	for i in range(wait):
		await physics_frame
		if float(s["hp"]) < before:
			return before - float(s["hp"])
	return 0.0

func _main() -> void:
	await _ticks(40)
	player = scene_node.get_node("Player")
	combat = scene_node.get_node("CombatManager")
	rival = combat.primary_rival()
	var ds: Node = player.data_store
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["cam_view_lock"] = 1
	player.hp_regen = 0.0
	_check_file()
	for slot in RosterInfo.pick_slots(false):
		await _check_numbers(int(slot))
	await _check_traits()
	await _check_counters()
	await _check_net_blows()
	ds.tuning["fighter_stats"] = false
	await _wear(4, 4)
	check(player.stats.is_empty() and is_equal_approx(player.max_hp, 1000.0) and is_equal_approx(float(combat.target_stats[rival]["max_hp"]), 1500.0), "Tab 8 fighter_stats off: everyone has the shared numbers again")
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("STATS_TEST_PASS" if failures.is_empty() else "STATS_TEST_FAIL: %d check(s) failed" % failures.size())
	scene_node.queue_free()
	await _ticks(3)
	quit(0 if failures.is_empty() else 1)

func _check_file() -> void:
	# The bench Redmi goes to LOW once; other phones and later choices are left alone.
	var old: Dictionary = {"schema_version": 11, "tuning": {"quality_tier": 3, "render_scale": 1.0, "quality_user_locked": true}}
	var redmi: Dictionary = CombatData.migrate_profile(old, "M2101K6P")
	var other: Dictionary = CombatData.migrate_profile(old, "I2220")
	redmi["tuning"]["quality_tier"] = 2
	check(int(CombatData.migrate_profile(old, "M2101K6P")["tuning"]["quality_tier"]) == 0 and int(other["tuning"]["quality_tier"]) == 3 and int(CombatData.migrate_profile(redmi, "M2101K6P")["tuning"]["quality_tier"]) == 2, "the Redmi is set to LOW once, nobody else is")
	var seen: Dictionary = {}
	var whole: bool = true
	for slot in RosterInfo.pick_slots(false):
		var st: Dictionary = FighterStats.of(int(slot))
		whole = whole and not st.is_empty() and (st["taps"] as Array).size() == 3 and (st["gaps_f"] as Array).size() == 3 and str(st["trait_text"]) != "" and str(st["name"]) == str(RosterInfo.of(int(slot))["name"])
		seen[str(st.get("trait", ""))] = true
	check(whole and seen.size() == RosterInfo.pick_slots(false).size(), "every selectable fighter has numbers and a trait nobody else has")
	check(FighterStats.checksum().length() == 10 and FighterStats.checksum() == FighterStats.checksum(), "the file has a checksum (%s)" % FighterStats.checksum())
	check(FighterStats.of(0).is_empty() and FighterStats.of(13).is_empty(), "the sample model and the hidden bosses keep the shared numbers")

func _check_numbers(slot: int) -> void:
	await _wear(slot, slot)
	var st: Dictionary = FighterStats.of(slot)
	var who: String = str(st["name"])
	var s: Dictionary = combat.target_stats[rival]
	check(is_equal_approx(player.max_hp, float(st["health"])) and is_equal_approx(player.hp, player.max_hp) and is_equal_approx(float(s["max_hp"]), float(st["health"]) * 1.5), "%s: health %.0f, as the rival %.0f" % [who, player.max_hp, s["max_hp"]])
	check(is_equal_approx(combat.windup_s(false) * 60.0, float(st["wind_light_f"])) and is_equal_approx(combat.windup_s(true) * 60.0, float(st["wind_heavy_f"])), "%s: wind-ups %d / %d frames" % [who, st["wind_light_f"], st["wind_heavy_f"]])
	# The numbers alone: his own skin-deep trait (Dust Veil, Undertow...) is checked by itself.
	var plain: Dictionary = st.duplicate()
	plain["trait"] = ""
	s["stats"] = plain
	var got: Array = []
	for i in range(3):
		s["posture"] = 0.0
		rival.global_position = Vector3(0.0, 1.0, 0.0)
		player.global_position = Vector3(0.0, 0.9, 2.2)
		player.state = PlayerController.MoveState.GROUND
		got.append(snappedf(await _damage_of(func() -> void: combat.trigger_tap_attack()), 0.1))
		await _ticks(20)
	await _stand()
	got.append(snappedf(await _damage_of(func() -> void: combat.trigger_fast_swipe(Vector2.DOWN, 500.0)), 0.1))
	var want: Array = (st["taps"] as Array) + [st["heavy"]]
	var same: bool = true
	for i in range(4):
		same = same and absf(float(got[i]) - float(want[i])) < 0.6
	check(same, "%s: taps and heavy hurt as the file says %s" % [who, str(got)])
	# Reach: his arm and the step it may take, which goes by his own number. Just inside it he has him, just outside not.
	await _stand()
	var far: float = player.StrikeReach.range_of(player, "heavy")
	rival.global_position = Vector3(0.0, 0.9, 2.2 - far + 0.15)
	await _ticks(2)
	var inside: bool = player.is_target_in_blade_arc(rival)
	rival.global_position = Vector3(0.0, 0.9, 2.2 - far - 0.6)
	await _ticks(2)
	check(inside and not player.is_target_in_blade_arc(rival), "%s: reach %.1f m (number %.1f)" % [who, far, st["reach"]])

func _with(id: String) -> Dictionary:
	return {"trait": id}

# The rules of fighter_traits.gd, then the same rules met in a fight by whoever is in the file.
func _check_blow_traits() -> void:
	var t: Dictionary = FighterTraits.fresh()
	check(is_equal_approx(FighterTraits.scale(_with("dust_veil"), {}, t, false, 1.0), 1.0) and is_equal_approx(FighterTraits.scale(_with("dust_veil"), {}, t, false, 1.0), 0.8), "Dust Veil: the second blow of a string hurts a fifth less")
	FighterTraits.tick({}, t, 100.0, 100.0, 1.0)
	check(is_equal_approx(FighterTraits.scale(_with("dust_veil"), {}, t, false, 1.0), 1.0), "Dust Veil: a second later the next one hurts in full")
	check(is_equal_approx(FighterTraits.scale({}, _with("carrion_eye"), t, false, 0.34), 1.2) and is_equal_approx(FighterTraits.scale({}, _with("carrion_eye"), t, false, 0.36), 1.0), "Carrion Eye: harder below 35 % health only")
	check(is_equal_approx(FighterTraits.scale(_with("undertow"), {}, t, true, 1.0), 0.8) and is_equal_approx(FighterTraits.scale(_with("undertow"), {}, t, false, 1.0), 1.0), "Undertow: heavies hurt a fifth less, taps do not")
	FighterTraits.landed(_with("widow_burn"), t, true)
	var hp: float = 100.0
	for i in range(240):
		hp = FighterTraits.tick({}, t, hp, 100.0, 1.0 / 60.0)
	FighterTraits.landed(_with("widow_burn"), t, true)
	var end: float = 5.0
	for i in range(240):
		end = FighterTraits.tick({}, t, end, 100.0, 1.0 / 60.0)
	check(absf(hp - 70.0) < 0.1 and is_equal_approx(end, 1.0), "Widow's Fire: 30 more over 3 s, and never the last point (%.1f, %.1f)" % [hp, end])
	var w: Dictionary = FighterTraits.fresh()
	hp = 200.0
	for i in range(60 * 60):
		hp = FighterTraits.tick(_with("still_water"), w, minf(hp, 200.0), 1000.0, 1.0 / 60.0)
	check(is_equal_approx(float(w["mended"]), 110.0), "Still Water: mends below 30 %, 110 a round at most")
	check(FighterTraits.survives(_with("last_ember"), w) and not FighterTraits.survives(_with("last_ember"), w) and not FighterTraits.survives({}, FighterTraits.fresh()), "Last Ember: one killing blow a round")
	FighterTraits.landed(_with("black_ice"), w, true)
	var slow: float = FighterTraits.speed(w)
	FighterTraits.tick({}, w, 100.0, 100.0, 1.3)
	check(is_equal_approx(slow, 0.6) and is_equal_approx(FighterTraits.speed(w), 1.0), "Black Ice: slowed for 1.2 s")
	# In the fight: the rival with each trait takes the player's blow, the player with it takes the rival's.
	for id in ["undertow", "last_ember"]:
		await _wear(1, 1)
		var s: Dictionary = combat.target_stats[rival]
		var own: Dictionary = FighterStats.of(1).duplicate()
		own["trait"] = id
		s["stats"] = own
		player.stats = own
		s["hp"] = 10.0 if id == "last_ember" else float(s["max_hp"])
		var before: float = float(s["hp"])
		combat.apply_damage(rival, 100.0, 0.0, Vector3.ZERO, false, "HEAVY")
		var took: float = before - float(s["hp"])
		player.hp = 10.0 if id == "last_ember" else player.max_hp
		before = player.hp
		player.data_store.tuning["immortal_mode"] = false
		s["telegraph_kind"] = combat.BOSS_TELEGRAPH_UNBLOCKABLE
		combat._resolve_enemy_strike_on_player(rival, s)
		var mine: float = before - player.hp
		check(is_equal_approx(took, 80.0) and absf(mine - 55.0 * 0.8) < 0.5 if id == "undertow" else (is_equal_approx(float(s["hp"]), 1.0) and is_equal_approx(player.hp, 1.0) and not player.is_defeated), "%s works for the rival and for you (%.0f, %.0f)" % [id, took, mine])
	player.refresh_stats()

func _check_traits() -> void:
	await _check_blow_traits()
	# Second Wind.
	for pair in [[3, 2], [1, 1]]:
		await _wear(int(pair[0]))
		player.is_locked_on = false
		player.global_position = Vector3(0.0, 9.0, 12.0)
		await _ticks(3)
		var dashes: int = 0
		for i in range(4):
			player.dash_cd_timer = 0.0
			player.state = PlayerController.MoveState.AIR
			player.trigger_dash(Vector3.RIGHT)
			dashes += 1 if player.state == PlayerController.MoveState.DASH else 0
			await _ticks(1)
		check(dashes == int(pair[1]), "%s dashes %d time(s) in the air" % [FighterStats.of(int(pair[0]))["name"], dashes])
	# Ember Plate.
	for pair in [[1, true], [3, false]]:
		await _wear(int(pair[0]))
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		await _ticks(2)
		player.apply_hitstun(0.3, Vector3.ZERO)
		var stood: bool = combat.strike_pending() and player.state != PlayerController.MoveState.HITSTUN
		player.apply_hitstun(0.3, Vector3.ZERO)
		await _ticks(2)
		check(stood == bool(pair[1]) and not combat.strike_pending(), "%s: a hit %s his heavy, the second one always does" % [FighterStats.of(int(pair[0]))["name"], "does not stop" if stood else "stops"])
	# Fault Line: out of reach on the floor it hurts, in the air it does not.
	for height in [1.0, 4.0]:
		await _wear(8)
		player.is_locked_on = false
		rival.global_position = Vector3(0.0, float(height), 2.2 - 7.0)
		combat.target_stats[rival]["vel"] = Vector3.ZERO
		var hp: float = float(combat.target_stats[rival]["hp"])
		player.visual_root.rotation.y = 0.0
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		for i in range(50):
			await physics_frame
			rival.global_position = Vector3(0.0, float(height), 2.2 - 7.0)
		var lost: float = hp - float(combat.target_stats[rival]["hp"])
		check(absf(lost - (150.0 * 0.4 if height < 2.0 else 0.0)) < 12.0 and (lost > 0.0) == (height < 2.0), "Fault Line %s (%.0f damage)" % ["reaches 7 m along the floor" if height < 2.0 else "passes under a jump", lost])
	# Grave Grip: the third tap against a raised guard.
	for pair in [[4, true], [1, false]]:
		await _wear(int(pair[0]))
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		var s: Dictionary = combat.target_stats[rival]
		s["state_timer"] = 5.0
		s["guard_timer"] = 5.0
		player.global_position = Vector3(0.0, 0.9, 1.8)
		combat.tap_combo_step = 2
		combat.tap_combo_last_ms = Time.get_ticks_msec()
		combat.trigger_tap_attack()
		combat.flush_strikes()
		check((float(s["guard_timer"]) <= 0.0) == bool(pair[1]), "%s: his third tap %s a guard" % [FighterStats.of(int(pair[0]))["name"], "goes through" if float(s["guard_timer"]) <= 0.0 else "is caught by"])
	# Clean Read and Aureate Cage: a timed parry.
	for slot in [11, 12, 1]:
		await _wear(int(slot))
		player.mana = 10.0
		var s: Dictionary = combat.target_stats[rival]
		var hp: float = float(s["hp"])
		combat._perform_deflect_parry(rival, s, false)
		var mana: float = player.mana - 10.0
		var back: float = hp - float(s["hp"])
		check(is_equal_approx(mana, 50.0 if slot == 11 else 20.0) and (back > 5.0) == (slot == 12), "%s: a parry gives %.0f mana and returns %.0f damage" % [FighterStats.of(int(slot))["name"], mana, back])

# The rival's counters to blind mashing hurt the player, never himself, and can be answered.
func _check_counters() -> void:
	var bad := PackedStringArray()
	for row in [["DEFLECT_RIPOSTE", "open", 1.8, true], ["HYPER_ARMOR_SWING", "open", 1.8, true], ["SHADOW_STEP_COUNTER", "open", 1.8, true], ["DEFLECT_RIPOSTE", "guard", 1.8, false], ["HYPER_ARMOR_SWING", "guard", 1.8, true],
			["DEFLECT_RIPOSTE", "dash", 1.8, false], ["HYPER_ARMOR_SWING", "dash", 1.8, false], ["HYPER_ARMOR_SWING", "parry", 1.8, false], ["DEFLECT_RIPOSTE", "open", 9.0, false]]:
		await _wear(1, 1)
		await _stand(float(row[2]))
		player.data_store.tuning["immortal_mode"] = false
		var s: Dictionary = combat.target_stats[rival]
		player.state = {"open": PlayerController.MoveState.GROUND, "guard": PlayerController.MoveState.GUARD, "dash": PlayerController.MoveState.DASH, "parry": PlayerController.MoveState.GROUND}[row[1]]
		combat.parry_window_timer = 0.2 if str(row[1]) == "parry" else 0.0
		player.sway_timer = 0.0
		var his: float = float(s["hp"])
		var mine: float = player.hp
		combat.ai_pending_punish = str(row[0])
		combat._resolve_counter_glint()
		if (player.hp < mine - 1.0) != bool(row[3]) or (str(row[1]) != "parry" and float(s["hp"]) < his):
			bad.append("%s / %s at %.1f m: you %.0f, he %.0f" % [row[0], row[1], row[2], mine - player.hp, his - float(s["hp"])])
		combat.parry_window_timer = 0.0
	check(bad.is_empty(), "the rival's counters hit you, not him; guard, dash, parry and distance answer them %s" % "; ".join(bad))

# PvP: how a blow of the other phone is judged here (no socket: the function the network module calls).
func _check_net_blows() -> void:
	var m: Dictionary = {"tap": FighterStats.Move.TAP1, "tap3": FighterStats.Move.TAP3, "heavy": FighterStats.Move.HEAVY}
	var varkhen: Dictionary = FighterStats.of(1)
	var bad := PackedStringArray()
	for row in [
			["open", 1, "tap", 2.5, "hit", float(varkhen["taps"][0])], ["out of reach", 1, "tap", 7.5, "miss", 0.0], ["dash", 1, "heavy", 2.5, "evade", 0.0],
			["guard", 1, "tap", 2.5, "block", float(varkhen["taps"][0]) * 0.25], ["guard", 1, "tap3", 2.0, "block", float(varkhen["taps"][2]) * 0.25],
			["guard", 1, "heavy", 2.5, "hit", float(varkhen["heavy"])], ["guard", 4, "tap3", 2.0, "hit", float(FighterStats.of(4)["taps"][2])],
			["parry", 1, "heavy", 2.5, "parry", 0.0]]:
		await _wear(12, int(row[1]))
		player.pvp_rules = true
		player.data_store.tuning["immortal_mode"] = true # Tab 8 must not matter in a linked fight
		player.data_store.tuning["enemy_damage"] = 999.0
		player.refresh_stats()
		player.hp = player.max_hp
		match str(row[0]):
			"dash":
				player.state = PlayerController.MoveState.DASH
			"guard":
				player.state = PlayerController.MoveState.GUARD
			"parry":
				combat.parry_window_timer = 0.2
		var from: Vector3 = player.global_position + Vector3(0.0, 0.0, -float(row[3]))
		var did: String = combat.take_net_blow(rival, FighterStats.of(int(row[1])), int(m[str(row[2])]), from, PI)
		if did != str(row[4]) or absf(player.max_hp - player.hp - float(row[5])) > 0.6:
			bad.append("%s %s from %d: %s, %.1f lost (want %s, %.1f)" % [row[0], row[2], row[1], did, player.max_hp - player.hp, row[4], row[5]])
		player.pvp_rules = false
		player.state = PlayerController.MoveState.GROUND
		combat.parry_window_timer = 0.0
		player.data_store.tuning["immortal_mode"] = false
		player.data_store.tuning["enemy_damage"] = 55.0
	check(bad.is_empty(), "PvP: hit, block, guard break, grip, dash and parry are judged by the file alone %s" % "; ".join(bad))
	await _wear(1, 12)
	player.pvp_rules = true
	player.hp = 20.0
	combat.take_net_cage(FighterStats.Move.HEAVY)
	check(is_equal_approx(player.hp, 1.0), "PvP: Aureate Cage sends a quarter back and never kills")
	player.pvp_rules = false
	player.hp = player.max_hp
