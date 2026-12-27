extends SceneTree

# A launcher-icon bust at 1024x1024 (run with --resolution 1024x1024; _hide=1 gives the empty background for the mask). Derived from anime_stills: A1 stills at 2400x1080: procedural hero vs VRM fighter (and extra heroes), same views, same light, TPP only.
# Needs a real display. Run:
#   godot --path . --resolution 1200x540 -s res://tools/anime_stills.gd -- <label> <quality_tier 0..3>  [key=value ...]  (_expr=0..7 freezes an expression key)
# PNGs and counts.txt land in ~/.cache/ssz-work/stills/<label>/ (<model>_<view>.png).

const SHOT_SIZE := Vector2i(1024, 1024)
const WATCHDOG_MS: int = 120000
# [name, yaw around the fighter in degrees (0 = in front), distance, height above the feet, look-at height, fov]
const VIEWS: Array = [
	["icon", 35.0, 1.7, 1.7, 1.64, 21.0],
]

var scene_node: Node = null
var out_dir: String = ""
var user_args: PackedStringArray = PackedStringArray()
var saved_profile := PackedByteArray()
var had_profile: bool = false
var lines: PackedStringArray = PackedStringArray()

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("ANIME_STILLS_FAIL: needs a real display")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	user_args = args
	out_dir = OS.get_cache_dir() + "/ssz-work/stills/%s" % (args[0] if not args.is_empty() else "vrm")
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("ANIME_STILLS_FAIL: watchdog")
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
	var tier: int = int(user_args[1]) if user_args.size() > 1 else 2
	ds.tuning["quality_tier"] = tier
	ds.tuning["trailer_minimal_hud"] = true
	ds.tuning["cam_view_lock"] = 1
	# Extra args after <label> <tier>: key=value tuning overrides (e.g. npr_outline_px=0).
	for extra in user_args.slice(2):
		if "=" in extra:
			ds.tuning[extra.get_slice("=", 0)] = float(extra.get_slice("=", 1))
	studio.travel_to_region(0)
	combat.reset_duel()
	await _wait(1.0)
	var cam := Camera3D.new()
	cam.far = 300.0
	root.add_child(cam)
	# _tonemap=0..4 swaps the world environment's tonemap (0 linear, 3 aces) for the tonemap check.
	if ds.tuning.has("_tonemap"):
		var we: Node = scene_node.get_node_or_null("WorldEnvironment")
		if we is WorldEnvironment and (we as WorldEnvironment).environment != null:
			(we as WorldEnvironment).environment.tonemap_mode = int(ds.tuning["_tonemap"]) as Environment.ToneMapper
	# _fpp=1: first-person stills only (hands close to the lens), for the ink pushback.
	if ds.tuning.get("_fpp", 0.0) > 0.5:
		ds.tuning["fighter_model"] = 1.0
		player.swap_custom_model("res://models/hero.glb")
		await _wait(1.0)
		studio.visible = false
		await _first_person(player, combat, studio, "vrm")
		_restore()
		print("ANIME_STILLS_PASS " + out_dir)
		quit(0)
		return
	for mode in [["procedural", 0.0, 0.0], ["vrm", 1.0, 0.0]]:
		ds.tuning["fighter_model"] = mode[1]
		ds.tuning["vrm_albedo"] = mode[2]
		player.swap_custom_model("res://models/hero.glb")
		await _wait(1.0)
		if ds.tuning.has("_expr") and mode[1] > 0.5:
			# Freeze one expression key for the stills (the ticker is parked).
			var key: int = int(ds.tuning["_expr"])
			var e: Vector3 = player.VrmFighter.EXPRESSIONS[key]
			player.custom_model_root.set_meta("vrm_expr_timer", 1.0e9)
			var head: Node = player.custom_model_root.find_child("Slot_HeadMask_HERO", true, false)
			(head as MeshInstance3D).set_instance_shader_parameter("expr", Vector4(e.x, e.y, e.z, 0.0))
			(head as MeshInstance3D).set_instance_shader_parameter("look", Vector4(float(ds.tuning.get("_lookx", 0.0)), float(ds.tuning.get("_looky", 0.0)), 0.0045, 0.0))
		studio.visible = false
		combat.primary_rival().visible = false
		if ds.tuning.get("_hide", 0.0) > 0.5:
			player.custom_model_root.visible = false # background-only reference for the shadow-share measure
		if OS.has_environment("SSZ_DUMP"):
			for g in player.find_children("*", "GeometryInstance3D", true, false):
				var gi := g as GeometryInstance3D
				if gi.is_visible_in_tree():
					print("GI ", player.get_path_to(gi), " ", gi.get_class(), " mat=", gi.material_override, " fpp=", gi.get_instance_shader_parameter("fpp_near") if gi is MeshInstance3D else "")
		for view in VIEWS:
			var forward: Vector3 = -player.tilt_pivot.global_basis.z
			forward.y = 0.0
			forward = forward.normalized().rotated(Vector3.UP, deg_to_rad(float(view[1])))
			var feet: Vector3 = player.global_position
			feet.y = player.custom_model_root.global_position.y
			cam.global_position = feet + forward * float(view[2]) + Vector3.UP * float(view[3])
			cam.look_at(feet + Vector3.UP * float(view[4]), Vector3.UP)
			cam.fov = float(view[5])
			free_cam = cam
			cam.make_current()
			player.light_rig._primed = false
			player.light_rig.tick(1.0)
			await _wait(0.3)
			await _count("%s %s" % [mode[0], view[0]])
			await _shot("%s_%s" % [mode[0], view[0]])
		# A punch seen from the side while it lands.
		combat.primary_rival().visible = true
		combat.trigger_tap_attack()
		await _wait(0.14)
		var punch_forward: Vector3 = -player.tilt_pivot.global_basis.z
		punch_forward.y = 0.0
		punch_forward = punch_forward.normalized().rotated(Vector3.UP, deg_to_rad(70.0))
		var punch_feet: Vector3 = player.global_position
		punch_feet.y = player.custom_model_root.global_position.y
		cam.global_position = punch_feet + punch_forward * 2.6 + Vector3.UP * 1.2
		cam.look_at(punch_feet + Vector3.UP * 1.1, Vector3.UP)
		cam.fov = 38.0
		free_cam = cam
		await _shot("%s_tpp_punch" % mode[0])
		combat.primary_rival().visible = false
		studio.visible = true
		free_cam = null
		combat.primary_rival().visible = true
	var f := FileAccess.open("%s/counts.txt" % out_dir, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("\n".join(lines))
	_restore()
	print("ANIME_STILLS_PASS " + out_dir)
	quit(0)

func _first_person(player: Node3D, combat: Node, studio: Control, label: String) -> void:
	studio.travel_to_region(0)
	combat.reset_duel()
	player.data_store.tuning["cam_view_lock"] = 2
	var rival: Node3D = combat.primary_rival()
	rival.global_position = Vector3(0.0, rival.global_position.y, -4.0)
	player.global_position = Vector3(0.0, 1.6, -1.4)
	player.cam_rot_y = 0.0
	if not player.is_locked_on:
		player.toggle_lock_on()
	player.camera.make_current()
	await _wait(1.2)
	_count("%s fpp idle" % label)
	await _shot("%s_fpp_idle" % label)
	combat.trigger_tap_attack()
	await _wait(0.12)
	await _shot("%s_fpp_punch" % label)
	player.data_store.tuning["cam_view_lock"] = 0
	await _wait(0.5)
