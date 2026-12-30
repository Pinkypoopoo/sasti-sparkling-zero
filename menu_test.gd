extends SceneTree

# Gate [25] (Block U): boot > main menu > pick each built fighter > fight > result card > menu, through the real boot scene and
# real touches. No script errors (verify.sh scans the log), no leaked nodes, one live 3D fighter in the menus, Android back
# works on every screen, the choice lands in the profile.
# Run: godot --headless --path . --script res://menu_test.gd        (the user's profile is restored)

const RosterInfo := preload("res://roster_info.gd")
const MainMenu := preload("res://main_menu.gd")

var failures: Array[String] = []
var studio: Control = null
var menu: Control = null
var player: Node3D = null
var combat: Node = null
var saved_profile := PackedByteArray()
var had_profile: bool = false
var saved_bak := PackedByteArray()
var had_bak: bool = false

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _initialize() -> void:
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	# The menu saves for real, and each save leaves the one before as .bak, which the next "new player" start would load.
	had_bak = FileAccess.file_exists(CombatData.SAVE_PATH + ".bak")
	saved_bak = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH + ".bak") if had_bak else PackedByteArray()
	if had_bak:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH + ".bak"))
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH)) # a new player's first start
	_main.call_deferred()

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())

# A finger tap in the middle of a button, through the viewport like a real one.
func _tap(id: String) -> void:
	await _frames(2)
	var r: Rect2 = menu.button_rect(id)
	if r.size == Vector2.ZERO:
		check(false, "button '%s' is on page %d (%s)" % [id, menu.page, ", ".join(menu.button_ids())])
		return
	for down in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.position = root.get_screen_transform() * r.get_center()
		ev.pressed = down
		root.push_input(ev)
		await process_frame

func _back() -> void:
	studio.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(2)

func _live_fighters() -> int:
	var n: int = 0
	# The player's model and the rival's, converted or original.
	var models: Array[Node] = [player.custom_model_root]
	for t in combat.target_stats.keys():
		if is_instance_valid(t):
			models.append((t as Node).get_node_or_null("BossVeilModel"))
	for node in root.find_children("*", "Node3D", true, false):
		if player.VrmFighter.is_fighter(node) and not models.has(node):
			models.append(node)
	for node in models:
		if node != null and not node.is_queued_for_deletion() and (node as Node3D).is_visible_in_tree():
			n += 1
	return n

# The file a slot really loads (the hero's name leads to the newer Void Wanderer build).
func _model_of(slot: int) -> String:
	return player._resolve_model_path(str(RosterInfo.of(slot)["path"]))

# An original fighter shows exactly his own outfit: no piece of another style is left on.
func _dressed(model: Node, slot: int) -> bool:
	if not {11: 1, 12: 1, 13: 1, 14: 1}.has(slot): # a converted fighter has one outfit
		return true
	var style: String = {11: "HERO", 12: "VEIL", 13: "ONI", 14: "APEX"}[slot]
	var worn: int = 0
	for mi in model.find_children("Slot_*", "MeshInstance3D", true, false):
		if (mi as Node3D).visible and not str(mi.name).begins_with("Slot_Weapon_"):
			if not str(mi.name).ends_with("_" + style):
				return false
			worn += 1
	return worn >= 3

func _restore() -> void:
	if had_profile:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH))
	if had_bak:
		var b := FileAccess.open(CombatData.SAVE_PATH + ".bak", FileAccess.WRITE)
		b.store_buffer(saved_bak)
		b.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH + ".bak"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH + ".bak"))

func _main() -> void:
	# --- 1. Data -------------------------------------------------------------------------------------
	var all: Array[Dictionary] = RosterInfo.all()
	var full: bool = all.size() == 15
	for i in range(all.size()):
		full = full and int(all[i]["slot"]) == i + 1 and str(all[i]["name"]) != "?" and str(all[i]["element"]) != "" and str(all[i]["style"]) != "" and str(all[i]["card"]) != ""
	check(full, "fifteen slots (ten + the five originals), each with name, element, style and a picture")
	check(RosterInfo.built_slots() == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], "built fighters: %s" % str(RosterInfo.built_slots()))
	check(RosterInfo.pick_slots(false) == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 15] and RosterInfo.pick_slots(true) == RosterInfo.built_slots() and RosterInfo.shown(false).size() == 13, "the two rough bosses are out of the select, the two good originals stay")
	var m: Vector4 = MainMenu.margins(Rect2i(100, 0, 2200, 1080), Vector2i(2400, 1080), Vector2(1440.0, 648.0))
	check(m.is_equal_approx(Vector4(60.0, 0.0, 60.0, 0.0)), "safe area: a cut-out on either side moves the buttons in (%s)" % str(m))

	# --- 2. Boot opens the menu ------------------------------------------------------------------------
	change_scene_to_file("res://boot.tscn")
	check(await _until(func() -> bool: return current_scene != null and current_scene.has_node("DevStudio") and current_scene.get_node("DevStudio").is_node_ready(), 20.0), "the boot scene starts the game")
	studio = current_scene.get_node("DevStudio")
	menu = studio.menu
	player = studio.player
	combat = studio.combat
	var opened: bool = await _until(func() -> bool: return menu.is_open(), 5.0)
	await _frames(3)
	check(opened and menu.page == menu.Page.WELCOME and menu.button_ids() == PackedStringArray(["teach", "teach_skip"]), "a new player's first start offers the teaching fight, with a SKIP")
	await _until(func() -> bool: return not studio.arena_loading(), 20.0)
	await _tap("teach_skip")
	check(menu.page == menu.Page.MAIN and not studio.teaching() and bool(CombatData.read_profile()["tuning"]["teach_seen"]), "SKIP goes to the main menu, and that is remembered")
	menu.close()
	studio._open_menu_at_start()
	check(menu.page == menu.Page.MAIN, "it is offered once: the next start opens the main menu")
	await _frames(2)
	check(not quit_on_go_back, "Android back never quits the app by itself")
	check(menu.get_parent() == studio and menu.find_children("*", "CanvasLayer", true, false).is_empty(), "the menu is a Control in the HUD, no CanvasLayer")
	check(_live_fighters() == 1, "one live fighter behind the menu (%d)" % _live_fighters())
	check(player.p5_camera_override, "the fight is frozen behind the menu")
	check(menu.button_rect("fight").size.y >= 44.0, "menu buttons are finger sized (%.0f)" % menu.button_rect("fight").size.y)
	for id in ["fight", "training", "teach", "settings", "quit"]:
		check(menu.button_rect(id).size.y > 0.0, "main menu offers %s" % id)
	check((menu.button_rect("pvp").size.y > 0.0) == (studio.fp_mod.udp_beacon != null), "MULTIPLAYER is offered only with a working socket")
	studio.fp_mod.open_socket(7795)
	menu._go(menu.Page.MAIN)
	await _frames(2)

	# --- 3. Back on every screen ---------------------------------------------------------------------------
	await _back()
	check(menu.page == menu.Page.QUIT, "back on the main page asks before quitting")
	await _back()
	check(menu.page == menu.Page.MAIN, "back again stays")
	await _tap("settings")
	check(menu.page == menu.Page.SETTINGS, "settings open")
	# The newer moves: a page that says how each is done, and one switch for all of them.
	await _tap("moves")
	check(menu.page == menu.Page.MOVES and menu.new_moves(player.data_store), "NEW MOVES opens the list")
	await _tap("set_moves")
	var off: bool = menu.NEW_MOVES.all(func(key: String) -> bool: return not player.data_store.tuning_bool(key, true))
	await _tap("set_moves")
	check(off and menu.new_moves(player.data_store), "one switch: all off, all on again")
	await _back()
	check(menu.page == menu.Page.SETTINGS, "and back to the settings")
	var tier: int = player.data_store.quality_tier_index()
	await _tap("set_quality")
	check(player.data_store.quality_tier_index() != tier, "the graphics row changes the tier")
	await _tap("set_all")
	check(studio.dev_panel.visible and menu.is_open(), "all sliders open over the menu")
	await _back()
	check(not studio.dev_panel.visible and menu.page == menu.Page.SETTINGS, "back closes the sliders first")
	# Send feedback: four facts, nothing personal, nothing sent; without an address no button opens anything.
	var fb: RefCounted = studio.feedback
	await _tap("feedback")
	var lines: PackedStringArray = fb.lines("HIGH")
	check(menu.page == menu.Page.FEEDBACK and "feedback_copy" in menu.button_ids() and ("feedback_open" in menu.button_ids()) == (fb.link() != ""), "SEND FEEDBACK is in the settings; the form opens only when it has an address")
	check(lines.size() == 4 and lines[0].begins_with("Version: ") and lines[1] == "Device: " + OS.get_model_name() and lines[2] == "Graphics: HIGH" and lines[3].begins_with("Frames per second: "), "version, device model, tier and fps, no more (%s)" % " | ".join(lines))
	var whole: String = "\n".join(lines).to_lower()
	check(not whole.contains(OS.get_unique_id().to_lower()) and not whole.contains(OS.get_user_data_dir().to_lower()), "no device number and no path in it")
	for bad in ["", "http://a.example/form", "javascript:alert(1)", "https://a b.example/x", "file:///etc/x"]:
		var f := FileAccess.open("user://fb_probe.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"url": bad}))
		f.close()
		check(fb.link("user://fb_probe.json") == "", "not a link: '%s'" % bad)
	var g := FileAccess.open("user://fb_probe.json", FileAccess.WRITE)
	g.store_string(JSON.stringify({"url": "https://forms.example/abc"}))
	g.close()
	check(fb.link("user://fb_probe.json") == "https://forms.example/abc", "an https address is a link")
	DirAccess.remove_absolute("user://fb_probe.json")
	fb.tick(1.0, false)
	for _i in range(600):
		fb.tick(1.0 / 50.0, true)
	check(absf(fb.fight_fps - 50.0) < 1.5, "the fps are those of the fight (%.1f)" % fb.fight_fps)
	menu.back()
	check(menu.page == menu.Page.SETTINGS, "back to the settings")
	await _back()
	await _tap("pvp")
	check(menu.page == menu.Page.PLAYER and menu.intent == "pvp", "multiplayer picks a fighter first")
	await _tap("next")
	check(menu.page == menu.Page.ROOM and studio.fp_mod.pvp_modal.visible and not paused, "then the Custom Room opens")
	await _back()
	check(menu.page == menu.Page.PLAYER and not studio.fp_mod.pvp_modal.visible, "back closes the room")
	await _back()
	await _tap("fight")
	for e in RosterInfo.all():
		if not bool(e["built"]):
			await _tap("slot:%d" % int(e["slot"]))
			check(menu.pick_player != int(e["slot"]), "a locked fighter cannot be picked")
			break
	menu.act("slot:99")
	check(RosterInfo.is_built(menu.pick_player), "a slot that does not exist cannot be picked")
	check(menu.button_rect("slot:13").size.y == 0.0 and menu.button_rect("slot:14").size.y == 0.0 and menu.button_rect("slot:12").size.y > 0.0, "no card for the hidden bosses")
	menu.act("slot:13")
	check(menu.pick_player != 13, "a hidden boss cannot be picked")
	player.data_store.tuning["menu_show_bosses"] = true
	menu._layout()
	check(menu.button_rect("slot:13").size.y > 0.0, "Tab 8 menu_show_bosses brings their cards back")
	await _tap("compare")
	await _frames(2)
	check(menu.page == menu.Page.COMPARE and menu._twin != null and menu._twin.is_visible_in_tree() and _live_fighters() == 2, "COMPARE LOOKS shows the fighter twice")
	var skels: Array = menu._twin_bones
	check(skels[1] != null and (skels[1] as Skeleton3D).get_bone_pose(3).is_equal_approx((skels[0] as Skeleton3D).get_bone_pose(3)), "both hold the same pose")
	var twin_code: String = ""
	for pair in menu._twin_meshes:
		var worn_mat := (pair[1] as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
		if worn_mat != null and worn_mat.shader.code.contains("ic_band"):
			twin_code = worn_mat.shader.code
	check(twin_code.contains("ic2_black") and not player.anime_mat.shader.code.contains("ic2_black"), "the copy wears Ink v2, the live one the current look")
	check(menu._cam.unproject_position(menu._twin.global_position).x > menu._cam.unproject_position(player.custom_model_root.global_position).x, "Current is left, Ink v2 right")
	await _tap("look_v2")
	await _frames(2)
	check(studio.ink_v2() and player.anime_mat.shader.code.contains("ic2_black") and menu._cam.unproject_position(menu._twin.global_position).x < menu._cam.unproject_position(player.custom_model_root.global_position).x, "USE INK V2 switches the game, the sides stay")
	await _tap("look_current")
	await _back()
	check(menu.page == menu.Page.PLAYER and _live_fighters() == 1 and not studio.ink_v2(), "back to the select with one fighter")
	await _tap("next")
	check(menu.page == menu.Page.RIVAL, "player, then rival")
	await _tap("next")
	check(menu.page == menu.Page.ARENA, "rival, then arena")
	await _back()
	await _back()
	await _back()
	check(menu.page == menu.Page.MAIN, "back walks arena > rival > player > main")

	# --- 4. Every built fighter: pick, fight, KO, back to the menu ------------------------------------------
	var built: Array[int] = RosterInfo.built_slots()
	var nodes_first: int = -1
	var round_no: int = 0
	for _lap in range(2):
		for i in range(built.size()):
			var mine: int = built[i]
			var theirs: int = built[(i + 1) % built.size()] # the same pairs each lap, so the node counts compare exactly
			var arena: int = i % 3
			await _tap("fight")
			await _tap("slot:%d" % mine)
			await _until(func() -> bool: return menu.shown_slot == mine, 2.0)
			var preview_ok: bool = str(player.active_model_path) == _model_of(mine) and _live_fighters() == 1
			await _tap("next")
			await _tap("slot:%d" % theirs)
			await _tap("next")
			await _tap("arena:%d" % arena)
			await _tap("next")
			await _frames(5)
			var rival: Node3D = combat.primary_rival()
			var worn: Node = rival.get_node_or_null("BossVeilModel")
			var worn_path: String = str(worn.get_meta("v10_model_path", "")) if worn != null else ""
			var who: String = str(RosterInfo.of(mine)["name"])
			check(_dressed(player.custom_model_root, mine) and _dressed(worn, theirs), "%s and the rival wear their own outfits" % who)
			check(preview_ok and not menu.is_open() and str(player.active_model_path) == _model_of(mine), "%s: preview, then the fight with that fighter" % who)
			check(worn_path == str(RosterInfo.of(theirs)["path"]) and rival.visible and str(combat.target_stats[rival]["boss_name"]).begins_with(str(RosterInfo.of(theirs)["name"]).to_upper()), "%s: the rival is %s" % [who, RosterInfo.of(theirs)["name"]])
			check(studio.region_idx == arena and not player.p5_camera_override and player.camera.is_current() and player.hp == player.max_hp, "%s: arena %d, fresh round, own camera" % [who, arena])
			var ds: Node = player.data_store
			var doc: Dictionary = CombatData.read_profile()
			check(int(ds.tuning["vrm_model"]) == mine and int(doc["tuning"]["vrm_model"]) == mine and int(doc["tuning"]["vrm_rival_model"]) == theirs, "%s: slots %d / %d are in the profile" % [who, mine, theirs])
			# Win one, lose one.
			if i % 2 == 0:
				combat.target_stats[rival]["hp"] = 0.0
				combat.result_state = "VICTORY"
			else:
				player.is_defeated = true
				combat.result_state = "DEFEAT"
			check(await _until(func() -> bool: return studio.result_overlay.visible, 2.0), "%s: the result card comes up" % who)
			if round_no == 0:
				studio._on_retry_pressed()
				await _frames(5)
				check(combat.result_state == "" and not studio.result_overlay.visible and player.hp == player.max_hp, "Rematch starts a fresh duel")
				combat.result_state = "VICTORY"
				await _frames(5)
				menu.change_fighter()
				await _frames(3)
				check(menu.page == menu.Page.PLAYER and not studio.result_overlay.visible and _live_fighters() == 1, "Change fighter opens the select")
				await _back()
			else:
				menu.to_main()
			round_no += 1
			await _frames(4)
			check(menu.page == menu.Page.MAIN and not studio.result_overlay.visible and combat.result_state == "", "%s: back in the main menu" % who)
		# Same screen, same fighters loaded: the second lap must not leave anything behind.
		await _frames(30)
		var now: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if nodes_first < 0:
			nodes_first = now
		else:
			check(absi(now - nodes_first) <= 1, "no leaked nodes: %d after lap 1, %d after lap 2" % [nodes_first, now])

	# --- 5. Random rival, training, pause > main menu --------------------------------------------------------
	seed(7)
	await _tap("fight")
	await _tap("next")
	await _tap("random")
	check(menu.pick_rival == 0, "RANDOM is a choice")
	await _tap("next")
	await _tap("next")
	await _frames(3)
	var rolled: int = int(player.data_store.tuning["vrm_rival_model"])
	check(RosterInfo.is_built(rolled) and rolled != menu.pick_player and player.data_store.tuning_bool("menu_rival_random"), "random gives a built rival that is not you (slot %d)" % rolled)
	await _back()
	check(studio.fp_mod.p5_pause_active, "back in a fight opens the pause menu")
	var look_at: Vector2 = (studio.fp_mod.look_rect(studio.get_viewport_rect().size) as Rect2).get_center()
	studio._handle_p5_blade_tap(look_at)
	check(studio.ink_v2() and studio.fp_mod.p5_pause_active and bool(CombatData.read_profile()["tuning"]["ink_v2"]), "LOOK in the pause menu: one tap, live, saved")
	studio._handle_p5_blade_tap(look_at)
	check(not studio.ink_v2(), "and back")
	studio._handle_p5_blade_tap((studio.fp_mod.main_menu_rect(studio.get_viewport_rect().size) as Rect2).get_center())
	await _frames(3)
	check(menu.page == menu.Page.MAIN and not studio.fp_mod.p5_pause_active, "MAIN MENU in the pause menu leaves the fight")
	var immortal: bool = player.data_store.tuning_bool("immortal_mode", false)
	var ai: int = combat.ai_mode
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	await _tap("training")
	await _tap("next")
	await _tap("next")
	await _tap("next")
	await _frames(3)
	check(player.data_store.tuning_bool("immortal_mode", false) and combat.ai_mode == combat.AIMode.STATIC_BAG and not menu.is_open(), "training: a still rival and you cannot die")
	player.data_store.save_to_disk(player, combat)
	check(bool(CombatData.read_profile()["tuning"]["immortal_mode"]) == immortal, "a save made in training does not make you immortal for good")
	menu.to_main()
	await _frames(3)
	check(player.data_store.tuning_bool("immortal_mode", false) == immortal and combat.ai_mode == combat.AIMode.ADAPTIVE_RIVAL, "leaving training gives the rules back")
	combat.ai_mode = ai
	for key in ["menu_btn_h", "menu_btn_gap", "menu_pad", "menu_text_scale", "menu_ink_px", "menu_shade", "menu_grid_share", "menu_cam_dist", "menu_select_dist", "menu_cam_yaw", "menu_fade_s", "menu_swap_s"]:
		check(CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key), "slider %s" % key)
	_restore()
	studio = null
	menu = null
	player = null
	combat = null
	if failures.is_empty():
		print("MENU_TEST_PASS")
	else:
		print("MENU_TEST_FAIL: %d" % failures.size())
		for f in failures:
			print("   - " + f)
	quit(0 if failures.is_empty() else 1)
