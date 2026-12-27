extends SceneTree

# Style Match captures: our own fighters and arena from four camera types under
# every beat grade, for tools/style_match.py to measure. Needs a real display.
# Run: godot --path . --resolution 1280x720 -s res://tools/style_match.gd -- <out dir>
# Then: python3 -I tools/style_match.py compare <out dir>

const Grade := preload("res://grade.gd")
const SHOT_SIZE := Vector2i(1280, 720)
const WATCHDOG_MS: int = 200000
# [name, eye, target, roll degrees, fov]
const CAMERAS: Array = [
	["low", Vector3(1.6, 0.45, 2.9), Vector3(-0.2, 1.7, -0.4), 0.0, 74.0],
	["dutch_close", Vector3(1.5, 1.75, 0.9), Vector3(-0.3, 1.45, -1.2), 20.0, 88.0],
	["wide", Vector3(10.0, 4.0, 9.0), Vector3(-1.0, 1.6, -1.0), 0.0, 68.0],
	["top_down", Vector3(0.6, 12.0, 3.0), Vector3(0.0, 0.0, -0.3), 0.0, 60.0],
]

var scene_node: Node = null
var out_dir: String = OS.get_cache_dir() + "/ssz-work/stills/style"
var saved_profile := PackedByteArray()
var had_profile: bool = false

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("STYLE_FAIL: needs a real display, not --headless")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("STYLE_FAIL: watchdog, the run hung")
		_restore()
		quit(1)
		return true
	return false

func _restore() -> void:
	if had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(saved_profile)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)

func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func _main() -> void:
	await _wait(1.5)
	var player: Node3D = scene_node.get_node("Player")
	var combat: Node = scene_node.get_node("CombatManager")
	var studio: Control = scene_node.get_node("DevStudio")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	player.data_store.tuning["auto_quality"] = false
	player.data_store.tuning["quality_tier"] = 2
	player.data_store.tuning["render_scale"] = 1.0
	player.data_store.tuning["trailer_minimal_hud"] = true
	player.data_store.tuning["immortal_mode"] = true
	# Plain shots must be what our shaders draw: tools/style_match.py fits on them.
	player.data_store.tuning["lut_grading_enabled"] = false
	studio.travel_to_region(2)
	combat.reset_duel()
	await _wait(2.0)
	var rival: Node3D = combat.primary_rival()
	player.global_position = Vector3(-0.2, player.global_position.y, 0.5)
	rival.global_position = Vector3(-0.3, rival.global_position.y, -1.4)
	var cam := Camera3D.new()
	cam.far = 600.0
	root.add_child(cam)
	await _wait(0.6)
	var wanted: Array[String] = Grade.names()
	wanted.append("plain")
	for grade_name in wanted:
		studio.director.set_preview("" if grade_name == "plain" else grade_name)
		for view in CAMERAS:
			cam.make_current()
			cam.fov = view[4]
			cam.global_position = view[1]
			cam.look_at(view[2], Vector3.UP)
			cam.rotate_object_local(Vector3.BACK, deg_to_rad(view[3]))
			await _wait(0.25)
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			if img.get_size() != SHOT_SIZE:
				img.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/%s__%s.png" % [out_dir, grade_name, view[0]])
	studio.director.set_preview("")
	_restore()
	print("STYLE_PASS " + out_dir)
	quit(0)
