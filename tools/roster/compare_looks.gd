extends SceneTree

# The menu's own COMPARE LOOKS page (Current left, Ink v2 right) as a still, for every built fighter or the ids given.
#   godot --path . --resolution 1600x720 -s res://tools/roster/compare_looks.gd -- <out dir> <tier 0..3> [ids...]
# Needs a real display. The user's profile (and its .bak) is restored afterwards.

const RosterInfo := preload("res://roster_info.gd")

var saved: Dictionary = {}

func _initialize() -> void:
	for path in [CombatData.SAVE_PATH, CombatData.SAVE_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			saved[path] = FileAccess.get_file_as_bytes(path)
	_main.call_deferred()

func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_cache_dir() + "/ssz-work/stills/looks"
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://boot.tscn")
	while current_scene == null or not current_scene.has_node("DevStudio") or not current_scene.get_node("DevStudio").is_node_ready():
		await process_frame
	var studio: Control = current_scene.get_node("DevStudio")
	await _wait(1.0)
	while studio.arena_loading():
		await process_frame
	var ds: Object = studio.player.data_store
	ds.tuning["auto_quality"] = false
	ds.tuning["quality_tier"] = float(args[1]) if args.size() > 1 else 2.0
	ds.tuning["ink_v2"] = false
	studio.player.apply_quality_tier()
	studio.look_director.apply()
	for e in RosterInfo.all():
		var slot: int = int(e["slot"])
		if not RosterInfo.can_pick(slot, false) or (args.size() > 2 and not args.slice(2).has(str(e["id"]))):
			continue
		studio.menu.pick_player = slot
		studio.menu._go(studio.menu.Page.PLAYER)
		await _wait(0.6)
		studio.menu._go(studio.menu.Page.COMPARE)
		await _wait(1.0)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, e["id"]])
		print("LOOKS %s draws=%d tris=%d" % [e["id"], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	for path in [CombatData.SAVE_PATH, CombatData.SAVE_PATH + ".bak"]:
		if not saved.has(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		else:
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(saved[path])
			f.close()
	print("LOOKS_PASS " + out)
	quit(0)
