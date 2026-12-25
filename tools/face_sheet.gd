extends "res://tools/look_shots.gd"

# Close-ups of the drawn face in the game's own light: every expression from the angles asked for.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 900x900 --fixed-fps 60 --audio-driver Dummy -s res://tools/face_sheet.gd -- <dir> [faces=calm,rage] [views=front,q,low,side] [arena=2] [far=1]
const TargetFace := preload("res://target_face.gd")
const VIEWS: Dictionary = {"front": [5.0, 0.0], "q": [38.0, 0.02], "side": [86.0, 0.0], "low": [24.0, -0.55], "q2": [-38.0, 0.02]}

func _main() -> void:
	await _frames(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["cam_view_lock", 1.0], ["perf_auto_bench", false], ["render_scale", 1.0], ["fighter_back_blades", opt.get("blades", "1") == "1"]]:
		ds.tuning[kv[0]] = kv[1]
	for pair in str(opt["set"]).split("+", false):
		ds.tuning[pair.get_slice(":", 0)] = pair.get_slice(":", 1).to_float()
	player.apply_quality_tier()
	studio.travel_to_region(int(opt["arena"]))
	combat.ai_mode = combat.AIMode.STATIC_BAG
	studio.visible = false
	await _frames(60)
	rival = combat.primary_rival()
	await _marks(9.0)
	player.slash_anim_lock = 999.0
	player.active_anim_player.play("taunt")
	player.current_anim_clip = "taunt"
	player.p5_camera_override = true
	player.active_anim_player.seek(0.25, true)
	player.active_anim_player.pause()
	var skel: Skeleton3D = player.active_skeleton
	var drawn: SkeletonModifier3D = skel.get_node("TargetFace")
	drawn.material = player.VrmFighter._face_material(player.custom_model_root.get_meta("vrm_fighter"), player)
	var b: int = skel.find_bone("Head")
	var names: PackedStringArray = str(opt.get("faces", "")).split(",", false)
	if names.is_empty():
		names = TargetFace.names()
	var far: float = float(opt.get("far", "0.98"))
	for face_name in names:
		drawn.forced = face_name
		await _frames(24)
		for view in str(opt.get("views", "q")).split(","):
			var hb: Basis = (skel.global_transform * skel.get_bone_global_pose(b)).basis.orthonormalized() * skel.get_bone_global_rest(b).basis.orthonormalized().inverse()
			var ahead: Vector3 = hb * Vector3.BACK
			ahead.y = 0.0
			ahead = ahead.normalized()
			var h: Vector3 = _head()
			var at: Array = VIEWS[view]
			_look_from(h + ahead.rotated(Vector3.UP, deg_to_rad(float(at[0]))) * far + Vector3(0.0, float(at[1]) * far, 0.0), h + Vector3(0.0, 0.015, 0.0), 21.0, 0.0)
			await _frames(4)
			await _save("%s_%s" % [face_name.replace(" ", "_"), view])
	quit()
