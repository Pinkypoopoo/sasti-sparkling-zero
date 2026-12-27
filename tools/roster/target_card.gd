extends "res://tools/target_clips.gd"

# The portrait of a TARGET fighter for the fighter grid, taken in the game: once in the arena's light, once alone in black on white, which cuts him out.
#   godot --path . --resolution 768x960 --fixed-fps 60 -s res://tools/roster/target_card.gd -- <dir>      then: python3 -I tools/roster/cut_target_card.py <dir> ui/roster/varkhen_target.png
func _main() -> void:
	await _ready_scene()
	var dir: String = OS.get_cmdline_user_args()[0]
	player.data_store.tuning["target_grain"] = 0.0
	player.data_store.tuning["target_vignette"] = 0.0
	player.data_store.tuning["target_part_0"] = 0.0
	player.data_store.tuning["target_life"] = 0.0
	player.data_store.tuning["vrm_blink_s"] = 60.0
	player.data_store.tuning["a5_motes"] = 0.0
	player.data_store.tuning["fighter_back_blades"] = false # cut off by the frame they read as horns
	await _marks(6.0)
	rival.visible = false
	# He holds one drawing of his stance until cloth and hair hang still (a paused tree would catch them in the middle of a swing).
	player.slash_anim_lock = 999.0
	player.p5_camera_override = true
	player.active_anim_player.play("idle")
	player.current_anim_clip = "idle"
	player.active_anim_player.seek(0.0, true)
	player.active_anim_player.pause()
	await _wait(1.2)
	var skel: Skeleton3D = player.active_skeleton
	var head: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head")).origin + Vector3.UP * 0.02
	var ahead: Vector3 = -player.visual_root.global_basis.z.normalized()
	_look_from(head + ahead.rotated(Vector3.UP, deg_to_rad(float(opt.get("turn", "34")))) * 1.42 + Vector3.UP * 0.05, head + Vector3.DOWN * 0.03, 36.0, 0.0)
	await _wait(0.4)
	await _shot(dir, "with")
	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	for m in player.custom_model_root.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers = 1 << 19
		(m as MeshInstance3D).material_override = black
	own_cam.cull_mask = 1 << 19
	own_cam.environment = Environment.new()
	own_cam.environment.background_mode = Environment.BG_COLOR
	own_cam.environment.background_color = Color.WHITE
	await _shot(dir, "mask")
	print("CARD done")
	quit()

func _shot(dir: String, what: String) -> void:
	for i in range(4):
		own_cam.make_current()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/card_%s.png" % [dir, what])
