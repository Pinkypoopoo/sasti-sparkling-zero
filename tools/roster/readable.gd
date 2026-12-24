extends SceneTree

# How well a fighter stands out from each arena, as the phone draws it: picture pairs for tools/roster/readable.py.
#   godot --audio-driver Dummy --path . --resolution 2400x1080 -s res://tools/roster/readable.gd -- <out dir> <tier 0..3> <label> [key=value ...] -- <fighter ids...>
# <label>_<arena>_<fighter>_<view>.png is the game's own camera without the HUD, ..._mask.png the same frame with both fighters in flat
# magenta. key=value are Tab 8 values (ink_v2=1 ic2_rim_px=3). Needs a display. The profile stays as it is: give it an empty XDG_DATA_HOME.

const RosterInfo := preload("res://roster_info.gd")
const SPOTS: Array = [Vector3(0.0, 0.9, 6.0), Vector3(-14.0, 0.9, -12.0), Vector3(16.0, 0.9, 10.0)]

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout

func _shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for m in node.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).is_visible_in_tree():
			out.append(m)
	return out

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(1.2)
	var player: Node3D = root.find_child("Player", true, false)
	var combat: Node = root.find_child("CombatManager", true, false)
	var studio: Control = root.find_child("DevStudio", true, false)
	var ds: Node = player.data_store
	var ids := PackedStringArray()
	ds.tuning["auto_quality"] = false
	ds.tuning["quality_tier"] = float(args[1])
	ds.tuning["render_scale"] = float(ds.tier_profile(int(args[1]))["scale"])
	ds.tuning["cam_view_lock"] = 1
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["fx_blood_level"] = 0.0
	ds.tuning["a5_debris"] = 0.0
	ds.tuning["immortal_mode"] = true
	for word in args.slice(3):
		if word.contains("="):
			var key: String = word.get_slice("=", 0)
			if CombatData.TUNING_BOOLS.has(key):
				ds.tuning[key] = word.get_slice("=", 1) == "1"
			else:
				ds.tuning[key] = float(word.get_slice("=", 1))
		else:
			ids.append(word)
	player.apply_quality_tier()
	studio.look_director.apply()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	studio.visible = false
	var magenta := StandardMaterial3D.new()
	magenta.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	magenta.albedo_color = Color(1.0, 0.0, 1.0)
	for region in range(3):
		studio.travel_to_region(region)
		await _wait(0.8)
		while studio.arena_loading():
			await process_frame
		for id in ids:
			var slot: int = 0
			for e in RosterInfo.all():
				if e["id"] == id:
					slot = int(e["slot"])
			ds.tuning["vrm_model"] = float(slot)
			ds.tuning["vrm_rival_model"] = float(slot)
			player.swap_custom_model("res://models/hero.glb")
			combat.seat_rival_slot(-1)
			combat.reset_duel()
			var rival: Node3D = combat.primary_rival()
			for view in range(SPOTS.size()):
				var at: Vector3 = SPOTS[view]
				player.global_position = at
				player.velocity = Vector3.ZERO
				rival.global_position = Vector3(at.x, 1.0, at.z) + Vector3(1.4, 0.0, -3.4).rotated(Vector3.UP, float(view) * 2.1)
				player.is_locked_on = true
				player.lock_target = rival
				player.snap_view_to(rival.global_position)
				await _wait(1.1)
				get_root().get_tree().paused = true
				var name: String = "%s/%s_%d_%s_%d" % [out, args[2], region, id, view]
				await _shot(name + ".png")
				var dressed: Array[MeshInstance3D] = _meshes(player.custom_model_root)
				var body: Node = rival.get_node_or_null("BossVeilModel")
				if body != null:
					dressed += _meshes(body)
				for m in dressed:
					m.material_override = magenta
				await _shot(name + "_mask.png")
				for m in dressed:
					m.material_override = null
				get_root().get_tree().paused = false
	print("READABLE_SHOTS " + out)
	quit()
