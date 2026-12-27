extends "res://tools/target_clips.gd"

# Head and shoulders of the TARGET fighter in the game's own light and as a black shape, from fixed angles, in any drawing of his moves.
#   godot --path . --resolution 640x640 --fixed-fps 60 --audio-driver Dummy -s res://tools/bust_shots.gd -- <dir> [views=front,q,side,back,above] [poses=idle:0,guard:4] [fov=24]
# A pose is a clip and a drawing (24 a second). Files: <clip>_<drawing>_<view>.png and ..._black.png.
const VIEWS: Dictionary = {"front": [0.0, 0.02], "q": [38.0, 0.06], "side": [90.0, 0.0], "left": [90.0, 0.0], "right": [-90.0, 0.0], "back": [180.0, 0.06], "above": [28.0, 1.7], "qr": [-38.0, 0.06]}
const ONLY_HIM: int = 1 << 19

func _main() -> void:
	await _ready_scene()
	var ds: Node = player.data_store
	for key in ["target_grain", "target_vignette", "target_part_0", "a5_motes"]:
		ds.tuning[key] = 0.0
	ds.tuning["vrm_blink_s"] = 60.0
	await _marks(9.0)
	rival.visible = false
	player.slash_anim_lock = 999.0
	player.p5_camera_override = true
	var skel: Skeleton3D = player.active_skeleton
	var head: int = skel.find_bone("Head")
	var white := Environment.new()
	white.background_mode = Environment.BG_COLOR
	white.background_color = Color.WHITE
	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	var his: Array[Node] = player.custom_model_root.find_children("*", "MeshInstance3D", true, false)
	for pose in str(opt.get("poses", "idle:0")).split(",", false):
		var clip: String = pose.get_slice(":", 0)
		player.active_anim_player.play(clip)
		player.current_anim_clip = clip
		player.active_anim_player.seek(minf(pose.get_slice(":", 1).to_float() / 24.0, player.active_anim_player.get_animation(clip).length - 0.001), true)
		player.active_anim_player.pause()
		await _frames(50)
		for view in str(opt.get("views", "front,q,side,back,above")).split(",", false):
			var h: Vector3 = (skel.global_transform * skel.get_bone_global_pose(head)).origin + Vector3.UP * 0.06
			# Every angle is counted from where his face looks, not from where his feet stand.
			var turn: Basis = (skel.global_transform * skel.get_bone_global_pose(head)).basis.orthonormalized() * skel.get_bone_global_rest(head).basis.orthonormalized().inverse()
			var ahead: Vector3 = turn * Vector3.BACK
			ahead.y = 0.0
			var way: Vector3 = ahead.normalized().rotated(Vector3.UP, deg_to_rad(VIEWS[view][0])) + Vector3.UP * float(VIEWS[view][1])
			_look_from(h + way.normalized() * 2.3, h, float(opt.get("fov", "24")), 0.0)
			await _frames(4)
			var file: String = "%s_%s_%s" % [clip, pose.get_slice(":", 1), view]
			await _save(file)
			if opt.get("black", "1") != "1":
				continue
			var was: Array = []
			for m in his:
				was.append([(m as MeshInstance3D).layers, (m as MeshInstance3D).material_override])
				(m as MeshInstance3D).layers = ONLY_HIM
				(m as MeshInstance3D).material_override = black
			own_cam.cull_mask = ONLY_HIM
			own_cam.environment = white
			await _frames(2)
			await _save(file + "_black")
			own_cam.cull_mask = 0xFFFFF
			own_cam.environment = null
			for i in range(his.size()):
				(his[i] as MeshInstance3D).layers = was[i][0]
				(his[i] as MeshInstance3D).material_override = was[i][1]
	quit()
