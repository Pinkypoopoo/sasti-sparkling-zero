extends "res://tools/target_clips.gd"

# The portrait of a TARGET fighter for the fighter grid, taken in the game: once with him, once without, so he can be cut out.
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
	await _marks(6.0)
	rival.visible = false
	await _wait(0.8)
	var skel: Skeleton3D = player.active_skeleton
	var head: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head")).origin + Vector3.UP * 0.02
	var ahead: Vector3 = -player.visual_root.global_basis.z.normalized()
	_look_from(head + ahead.rotated(Vector3.UP, deg_to_rad(-24.0)) * 1.55 + Vector3.UP * 0.04, head + Vector3.DOWN * 0.07, 36.0, 0.0)
	await _wait(0.4)
	paused = true
	for with_him in [true, false]:
		player.custom_model_root.visible = with_him
		for i in range(4):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/card_%s.png" % [dir, "with" if with_him else "bare"])
	print("CARD done")
	quit()
