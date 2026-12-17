extends SceneTree

# D key art at 2400x1080: two fighters in a dark arena, a light shaft behind them (one shot per region).
# Needs a real display. Run:
#   godot --path . --resolution 1200x540 -s res://tools/key_art.gd -- <label> <quality_tier 0..3>  [key=value ...]
# PNGs and counts.txt land in /tmp/ssz_stills/<label>/ (<model>_<view>.png).

const SHOT_SIZE := Vector2i(2400, 1080)
const WATCHDOG_MS: int = 120000
# [name, yaw around the fighter in degrees (0 = in front), distance, height above the feet, look-at height, fov]

var scene_node: Node = null
var out_dir: String = ""
var user_args: PackedStringArray = PackedStringArray()
var saved_profile := PackedByteArray()
var had_profile: bool = false
var lines: PackedStringArray = PackedStringArray()

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("KEY_ART_FAIL: needs a real display")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	user_args = args
	out_dir = "/tmp/ssz_stills/%s" % (args[0] if not args.is_empty() else "vrm")
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("KEY_ART_FAIL: watchdog")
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

var free_cam: Camera3D = null

func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		# The player's view logic keeps reclaiming the lens; hold ours while shooting a turntable view.
		if free_cam != null:
			free_cam.make_current()
		await process_frame

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	print("  shot size ", img.get_size())
	if img.get_size() != SHOT_SIZE:
		img.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
	img.save_png("%s/%s.png" % [out_dir, file_name])

func _count(label: String) -> void:
	var vp: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu_sum: float = 0.0
	for i in range(30):
		await process_frame
		gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var draws: int = RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var tris: int = RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	lines.append("%s draws=%d tris=%d gpu_ms=%.2f" % [label, draws, tris, gpu_sum / 30.0])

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
	var cam := Camera3D.new()
	cam.far = 300.0
	root.add_child(cam)
	for region in range(3):
		studio.travel_to_region(region)
		combat.reset_duel()
		player.swap_custom_model("res://models/hero.glb")
		await _wait(1.2)
		studio.visible = false
		var rival: Node3D = combat.primary_rival()
		var to_sun: Vector3 = studio.look_director.sun_to_world()
		var flat: Vector3 = Vector3(to_sun.x, 0.0, to_sun.z).normalized()
		var side: Vector3 = Vector3(-flat.z, 0.0, flat.x)
		var anchor: Vector3 = flat * 40.0 + Vector3(0.0, 0.9, 0.0)
		player.global_position = anchor
		rival.visible = false
		# Two copies of the fighter (the live player is hidden): enough for a still, and both stand on the floor.
		var twins: Array[Node3D] = []
		for k in range(2):
			var twin: Node3D = player.custom_model_root.duplicate() as Node3D
			root.add_child(twin)
			var spot: Vector3 = Vector3(anchor.x, 0.0, anchor.z) + side * (-1.7 if k == 0 else 1.7)
			twin.global_position = spot
			twin.look_at(Vector3(anchor.x, 0.0, anchor.z) + side * (1.7 if k == 0 else -1.7), Vector3.UP)
			twin.rotate_y(PI)
			var twin_ap: AnimationPlayer = twin.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if twin_ap != null and twin_ap.has_animation("guard_sway"):
				twin_ap.play("guard_sway")
			twins.append(twin)
		player.custom_model_root.visible = false
		cam.global_position = Vector3(anchor.x, 0.0, anchor.z) - flat * 6.0 + Vector3(0.0, 1.2, 0.0) + side * 0.4
		cam.look_at(Vector3(anchor.x, 0.0, anchor.z) + flat * 6.0 + Vector3(0.0, 2.4, 0.0), Vector3.UP)
		cam.fov = 44.0
		free_cam = cam
		cam.make_current()
		player.light_rig._primed = false
		player.light_rig.tick(1.0)
		await _wait(0.6)
		await _shot("key_art_region%d" % region)
		for t in twins:
			t.queue_free()
		player.custom_model_root.visible = true
		rival.visible = true
		free_cam = null
		studio.visible = true
	_restore()
	print("KEY_ART_PASS ", out_dir)
	quit(0)
