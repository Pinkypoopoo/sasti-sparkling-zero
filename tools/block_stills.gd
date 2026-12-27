extends SceneTree

# Fixed-camera stills plus draw/triangle counts, so a block can be compared
# before and after from exactly the same views. Needs a real display.
# Run: godot --path . --resolution 960x540 -s res://tools/block_stills.gd -- <label>
# PNGs and counts.txt land in ~/.cache/ssz-work/stills/<label>/.

const SHOT_SIZE := Vector2i(960, 540)
const WATCHDOG_MS: int = 160000
# [name, eye, target]
const VIEWS: Array = [
	["overview", Vector3(0.0, 70.0, 105.0), Vector3(0.0, 0.0, -5.0)],
	["ring", Vector3(0.0, 3.2, 14.0), Vector3(0.0, 2.0, -20.0)],
	["south", Vector3(0.0, 3.2, 4.0), Vector3(0.0, 4.0, 60.0)],
	["edge", Vector3(34.0, 4.0, 10.0), Vector3(90.0, 5.0, -6.0)],
]

var scene_node: Node = null
var out_dir: String = ""
var saved_profile := PackedByteArray()
var had_profile: bool = false
var lines: PackedStringArray = PackedStringArray()

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("STILLS_FAIL: needs a real display, not --headless")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	out_dir = OS.get_cache_dir() + "/ssz-work/stills/%s" % (args[0] if not args.is_empty() else "shot")
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("STILLS_FAIL: watchdog, the run hung")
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
		await process_frame

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img.get_size() != SHOT_SIZE:
		img.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
	img.save_png("%s/%s.png" % [out_dir, file_name])

func _count(label: String) -> void:
	var vp: RID = root.get_viewport_rid()
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var draws: int = RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var tris: int = RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	lines.append("%s draws=%d tris=%d" % [label, draws, tris])

func _main() -> void:
	await _wait(1.5)
	var player: Node3D = scene_node.get_node("Player")
	var combat: Node = scene_node.get_node("CombatManager")
	var studio: Node = scene_node.get_node("DevStudio")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	player.data_store.tuning["auto_quality"] = false
	var cam := Camera3D.new()
	cam.far = 600.0
	cam.fov = 70.0
	root.add_child(cam)
	for region in range(3):
		studio.travel_to_region(region)
		combat.reset_duel()
		await _wait(1.2)
		player.camera.make_current()
		await _wait(0.6)
		_count("region%d play" % region)
		await _shot("r%d_play" % region)
		studio.visible = false
		cam.make_current()
		for view in VIEWS:
			cam.global_position = view[1]
			cam.look_at(view[2], Vector3.UP)
			await _wait(0.3)
			_count("region%d %s" % [region, view[0]])
			await _shot("r%d_%s" % [region, view[0]])
		studio.visible = true
	await _first_person(player, combat, studio)
	var f := FileAccess.open("%s/counts.txt" % out_dir, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("\n".join(lines))
	_restore()
	print("STILLS_PASS " + out_dir)
	quit(0)

# A locked jab at 2.6 m in first person. Both the old and the new tuning keys
# are set, so the same shot can be taken on a commit before camera zones.
func _first_person(player: Node3D, combat: Node, studio: Control) -> void:
	studio.travel_to_region(0)
	combat.reset_duel()
	player.data_store.tuning["camera_mode"] = 1
	player.data_store.tuning["cam_view_lock"] = 2
	var rival: Node3D = combat.primary_rival()
	rival.global_position = Vector3(0.0, rival.global_position.y, -4.0)
	player.global_position = Vector3(0.0, 1.6, -1.4)
	player.cam_rot_y = 0.0
	if not player.is_locked_on:
		player.toggle_lock_on()
	player.camera.make_current()
	await _wait(1.2)
	_count("fpp idle")
	await _shot("fpp_idle")
	combat.trigger_tap_attack()
	await _wait(0.12)
	await _shot("fpp_punch")
	await _spam(player, combat, "fpp")
	player.data_store.tuning["cam_view_lock"] = 1
	await _wait(1.0)
	await _spam(player, combat, "tpp")

# Rapid jabs, one still per drawn frame, so smears and fist copies are visible.
# The chain window is wall-clock, so it is widened while frames are being saved.
func _spam(player: Node3D, combat: Node, label: String) -> void:
	player.data_store.tuning["punch_chain_s"] = 30.0
	for i in range(24):
		if i % 5 == 0:
			combat.trigger_tap_attack()
		await process_frame
		await _shot("%s_spam_%02d" % [label, i])
		if i == 7:
			_count("%s mid punch spam" % label)
