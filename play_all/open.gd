extends SceneTree

# Opens one scene (or one script that is a node) with a way back to the list: F10.
#   godot --path . -s res://play_all/open.gd -- open=res://camera_lab/play.tscn tier=4      without open= it is the list itself
const Tests := preload("res://play_all/tests.gd")
const Back := preload("res://play_all/back.gd")

func _initialize() -> void:
	var what: String = Tests.arg("open", "res://play_all/menu.gd")
	if what != "res://play_all/menu.gd":
		root.add_child.call_deferred(Back.new())
	if what.ends_with(".gd"):
		root.add_child((load(what) as GDScript).new())
	else:
		change_scene_to_file(what)
	if Tests.arg("best") == "1":
		_best_look()

# The whole game has a save of its own here. The first time it is set to the best look; what is changed later in its settings stays.
func _best_look() -> void:
	if FileAccess.file_exists("user://best_look"):
		return
	var studio: Node = null
	while studio == null:
		await process_frame
		studio = root.find_child("DevStudio", true, false)
	for _i in range(20):
		await process_frame
	var tuning: Dictionary = studio.player.data_store.tuning
	tuning["auto_quality"] = false
	tuning["quality_tier"] = 4.0
	tuning["render_scale"] = 1.0
	studio.player.apply_quality_tier()
	studio.player.data_store.save_to_disk(studio.player, studio.combat)
	FileAccess.open("user://best_look", FileAccess.WRITE).store_string("1")
