extends SceneTree
# Half of tools/apk_update_rehearsal.sh. Starts a build the way the phone does (the boot scene first), waits until the game runs, then:
#   write  changes a few things as a player does and saves them with that build's own code
#   read   says which of them this build has loaded, saves once itself and looks again
# Run: godot --headless --main-pack <pack.pck> -s <full path of this file> -- write|read
# Works on packs of other commits, so it takes nothing for granted but the node names and the two save functions.

const CHANGED: Dictionary = {"buffer_window_ms": 205.0, "music_volume": 0.35, "vrm_model": 9.0, "haptics_enabled": false}
const FLAG: String = "rehearsal_flag"

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	change_scene_to_file("res://boot.tscn")
	var player: Node = null
	var studio: Node = null
	var until: int = Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < until:
		await process_frame
		if current_scene == null or not current_scene.has_node("DevStudio"):
			continue
		player = current_scene.get_node("Player")
		studio = current_scene.get_node("DevStudio")
		if player.get("data_store") != null and studio.get("story_mgr") != null:
			break
	if studio == null or studio.get("story_mgr") == null:
		print("REHEARSAL_PROBE_FAIL the game did not start within 90 s")
		quit(1)
		return
	# Past the 3 s after which the boot code counts a patch as good.
	await create_timer(4.0, true, false, true).timeout
	var data: Node = player.get("data_store")
	var story: Node = studio.get("story_mgr")
	if OS.get_cmdline_user_args().has("write"):
		for key in CHANGED:
			(data.get("tuning") as Dictionary)[key] = CHANGED[key]
		(story.get("story_flags") as Dictionary)[FLAG] = true
		_save(player, data, story)
		print("REHEARSAL_WROTE %s" % ("ok" if _lost(data, story).is_empty() else "FAIL"))
	else:
		var lost: Array[String] = _lost(data, story)
		_save(player, data, story)
		data.call("load_from_disk", player, current_scene.get_node("CombatManager"))
		story.call("load_state")
		lost.append_array(_lost(data, story))
		print("REHEARSAL_READ %s" % ("ok, %d sliders" % (data.get("tuning") as Dictionary).size() if lost.is_empty() else "LOST " + ", ".join(lost)))
	quit(0)

func _save(player: Node, data: Node, story: Node) -> void:
	data.call("save_to_disk", player, current_scene.get_node("CombatManager"))
	story.call("save_state")

func _lost(data: Node, story: Node) -> Array[String]:
	var out: Array[String] = []
	var tuning: Dictionary = data.get("tuning")
	for key in CHANGED:
		if tuning.get(key) != CHANGED[key]:
			out.append("%s = %s" % [key, str(tuning.get(key))])
	if not bool((story.get("story_flags") as Dictionary).get(FLAG, false)):
		out.append("the story flag")
	return out
