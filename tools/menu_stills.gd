extends SceneTree

# Block U: a still of every menu screen, through the real boot scene. Needs a display. Run:
#   godot --path . --resolution 1200x540 -s res://tools/menu_stills.gd -- <label> <tier 0..3>
# Writes ~/.cache/ssz-work/stills/<label>/{1_main,2_player,3_rival,4_random,5_arena,6_settings,7_room,8_quit,9_fight,10_pause,11_result,12_rank}.png and prints
# draws, tris and GPU ms of the main menu, the select and the fight. The user's profile is restored.

var saved_profile := PackedByteArray()
var had_profile: bool = false
var saved_bak := PackedByteArray()
var had_bak: bool = false
var out_dir: String = ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = OS.get_cache_dir() + "/ssz-work/stills/%s" % (args[0] if args.size() > 0 else "menu")
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	# The menu saves for real, and each save leaves the one before as .bak, which the next "new player" start would load.
	had_bak = FileAccess.file_exists(CombatData.SAVE_PATH + ".bak")
	saved_bak = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH + ".bak") if had_bak else PackedByteArray()
	if had_bak:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH + ".bak"))
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH))
	_main.call_deferred(float(args[1]) if args.size() > 1 else 2.0)

func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, file_name])

func _cost(label: String) -> void:
	var vp: RID = root.get_viewport_rid()
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var canvas := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS
	var total: float = 0.0
	for _i in range(60):
		await RenderingServer.frame_post_draw
		total += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	print("MENU_COST %s draws=%d canvas=%d tris=%d gpu_ms=%.2f" % [label, RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, canvas, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), total / 60.0])

func _main(tier: float) -> void:
	change_scene_to_file("res://boot.tscn")
	while current_scene == null or not current_scene.has_node("DevStudio"):
		await process_frame
	var studio: Control = current_scene.get_node("DevStudio")
	await _wait(1.0)
	var menu: Control = studio.menu
	var ds: Node = studio.player.data_store
	ds.tuning["auto_quality"] = false
	ds.tuning["quality_tier"] = tier
	ds.tuning["render_scale"] = float(ds.tier_profile(int(tier))["scale"])
	studio.player.apply_quality_tier()
	await _wait(2.0)
	await _shot("1_main")
	await _cost("main")
	menu.act("fight")
	menu.act("slot:3")
	await _wait(1.0)
	await _shot("2_player")
	await _cost("select")
	menu.act("next")
	menu.act("slot:8")
	await _wait(1.0)
	await _shot("3_rival")
	menu.act("random")
	await _wait(0.4)
	await _shot("4_random")
	menu.act("slot:8")
	menu.act("next")
	menu.act("arena:2")
	await _wait(2.0)
	await _shot("5_arena")
	menu._go(menu.Page.SETTINGS)
	await _wait(0.6)
	await _shot("6_settings")
	menu.intent = "pvp"
	menu._go(menu.Page.ROOM)
	studio.fp_mod.pvp_modal.visible = true
	await _wait(0.6)
	await _shot("7_room")
	studio.fp_mod.pvp_modal.visible = false
	menu._go(menu.Page.QUIT)
	await _wait(0.6)
	await _shot("8_quit")
	menu.intent = "fight"
	menu._go(menu.Page.ARENA)
	menu.act("arena:0")
	menu.act("next")
	studio.combat.ai_mode = studio.combat.AIMode.STATIC_BAG
	await _wait(3.0)
	await _shot("9_fight")
	await _cost("fight")
	studio.go_back()
	await _wait(1.0)
	await _shot("10_pause")
	studio.go_back()
	studio.combat.result_state = "VICTORY"
	await _wait(1.2)
	await _shot("11_result")
	await _wait(1.6)
	await _shot("12_rank")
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
	print("MENU_STILLS_PASS " + out_dir)
	quit(0)
