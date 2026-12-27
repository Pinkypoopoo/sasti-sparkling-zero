extends SceneTree

# A3 clip: a 3 s run of punches from the side, one PNG per rendered frame (800x360), at the pose rate you pass.
# Needs a real display. Run:
#   godot --path . --resolution 1600x720 -s res://tools/punch_clip.gd -- <label> <quality_tier> [key=value ...]
# Frames and frames.txt (wall-clock ms per frame) land in ~/.cache/ssz-work/stills/<label>/clip/; stitch them with PIL.

const WATCHDOG_MS: int = 180000
var scene_node: Node = null
var out_dir: String = ""
var user_args: PackedStringArray = PackedStringArray()
var saved_profile := PackedByteArray()
var had_profile: bool = false
var free_cam: Camera3D = null

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("PUNCH_CLIP_FAIL: needs a real display")
		quit(1)
		return
	user_args = OS.get_cmdline_user_args()
	out_dir = OS.get_cache_dir() + "/ssz-work/stills/%s/clip" % (user_args[0] if not user_args.is_empty() else "punch")
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _secs() -> float:
	for a in user_args:
		if a.begins_with("_secs="):
			return float(a.get_slice("=", 1))
	return 3.0

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("PUNCH_CLIP_FAIL: watchdog")
		_restore()
		quit(1)
		return true
	return false

func _restore() -> void:
	if had_profile:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH))

func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if free_cam != null:
			free_cam.make_current()
		await process_frame

func _main() -> void:
	await _wait(1.5)
	var player: Node3D = scene_node.get_node("Player")
	var combat: Node = scene_node.get_node("CombatManager")
	var studio: Node = scene_node.get_node("DevStudio")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	var ds: Object = player.data_store
	ds.tuning["auto_quality"] = false
	ds.tuning["quality_tier"] = int(user_args[1]) if user_args.size() > 1 else 2
	ds.tuning["trailer_minimal_hud"] = true
	ds.tuning["cam_view_lock"] = 1
	ds.tuning["fighter_model"] = 1.0
	for extra in user_args.slice(2):
		if "=" in extra and not extra.begins_with("_"):
			ds.tuning[extra.get_slice("=", 0)] = float(extra.get_slice("=", 1))
	studio.travel_to_region(0)
	combat.reset_duel()
	player.swap_custom_model("res://models/hero.glb")
	await _wait(1.0)
	studio.visible = false
	var cam := Camera3D.new()
	cam.far = 300.0
	root.add_child(cam)
	free_cam = cam
	var frame_log := FileAccess.open("%s/frames.txt" % out_dir, FileAccess.WRITE)
	var t0: int = Time.get_ticks_msec()
	var next_punch: int = 0
	var n: int = 0
	while Time.get_ticks_msec() - t0 < int(_secs() * 1000.0):
		var now: int = Time.get_ticks_msec() - t0
		if now >= next_punch:
			combat.trigger_tap_attack()
			next_punch = now + 900
		var forward: Vector3 = -player.tilt_pivot.global_basis.z
		forward.y = 0.0
		forward = forward.normalized().rotated(Vector3.UP, deg_to_rad(70.0))
		var feet: Vector3 = player.global_position
		feet.y = player.custom_model_root.global_position.y
		cam.global_position = feet + forward * 2.8 + Vector3.UP * 1.2
		cam.look_at(feet + Vector3.UP * 1.1, Vector3.UP)
		cam.fov = 38.0
		cam.make_current()
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.resize(800, 360, Image.INTERPOLATE_BILINEAR)
		img.save_png("%s/f%03d.png" % [out_dir, n])
		frame_log.store_line(str(Time.get_ticks_msec() - t0))
		n += 1
	frame_log.close()
	_restore()
	print("PUNCH_CLIP_PASS %d frames %s" % [n, out_dir])
	quit(0)
