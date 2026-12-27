extends SceneTree

# A4 stills: each key clip at its anticipation, strike and follow-through drawing, from the side, 800x360 PNGs.
# Needs a real display. Run:
#   godot --path . --resolution 1600x720 -s res://tools/a4_stills.gd -- <label> <quality_tier> [key=value ...]

const WATCHDOG_MS: int = 120000
var scene_node: Node = null
var out_dir: String = ""
var user_args: PackedStringArray = PackedStringArray()
var saved_profile := PackedByteArray()
var had_profile: bool = false
var free_cam: Camera3D = null

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("A4_STILLS_FAIL: needs a real display")
		quit(1)
		return
	user_args = OS.get_cmdline_user_args()
	out_dir = OS.get_cache_dir() + "/ssz-work/stills/%s/a4" % (user_args[0] if not user_args.is_empty() else "punch")
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("A4_STILLS_FAIL: watchdog")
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
		if "=" in extra:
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
	var ap: AnimationPlayer = player.active_anim_player
	for clip in ["jab_l", "cross_r", "hook_heavy", "cleave_arc"]:
		for u in [0.2, 0.5, 0.75]:
			ap.play(clip)
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			ap.seek(ap.current_animation_length * u, true)
			var forward: Vector3 = -player.tilt_pivot.global_basis.z
			forward.y = 0.0
			forward = forward.normalized().rotated(Vector3.UP, deg_to_rad(80.0))
			var feet: Vector3 = player.global_position
			feet.y = player.custom_model_root.global_position.y
			cam.global_position = feet + forward * 3.2 + Vector3.UP * 1.2
			cam.look_at(feet + Vector3.UP * 1.05, Vector3.UP)
			cam.fov = 36.0
			cam.make_current()
			for i in range(4):
				ap.seek(ap.current_animation_length * u, true)
				await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			img.resize(800, 360, Image.INTERPOLATE_BILINEAR)
			img.save_png("%s/%s_%d.png" % [out_dir, clip, int(u * 100.0)])
	_restore()
	print("A4_STILLS_PASS ", out_dir)
	quit(0)
