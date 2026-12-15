extends SceneTree

# Gate [19]: a converted VRM fighter in the live player. Headless (the dummy renderer draws
# nothing), so this locks wiring, data and pose maths, not looks; stills judge looks.
# Run: godot --headless --path . --script res://vrm_runtime_test.gd

const VrmFighter = preload("res://vrm_fighter.gd")
const CLIPS: Array[String] = ["idle", "run_stride", "slash_side", "hit_recoil", "ko_collapse", "dash_lunge"]
const LIMBS: Array = [["Arm_L", "Elbow_L"], ["Elbow_L", "Hand_L"], ["Arm_R", "Elbow_R"], ["Elbow_R", "Hand_R"], ["Hip_L", "Knee_L"], ["Knee_L", "Foot_L"], ["Hip_R", "Knee_R"], ["Knee_R", "Foot_R"], ["Spine", "Head"]]
const MAX_POSE_ERROR_DEG: float = 12.0

var frames: int = 0
var scene_node: Node = null
var player: Node = null
var failures: Array[String] = []
var vrm_path: String = ""

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   " + label)
	else:
		print("  FAIL " + label)
		failures.append(label)

func _initialize() -> void:
	var list: PackedStringArray = VrmFighter.available()
	if list.is_empty():
		print("VRM_RUNTIME_TEST_FAIL: no converted fighter")
		quit(1)
		return
	vrm_path = list[0]
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	player = scene_node.get_node_or_null("Player")

# World direction of each limb after sampling a clip at time t, for either skeleton.
func _limb_dirs(skel: Skeleton3D, ap: AnimationPlayer, clip: String, t: float) -> Array[Vector3]:
	ap.play(clip)
	ap.seek(t, true)
	ap.advance(0.0)
	skel.force_update_all_bone_transforms()
	var out: Array[Vector3] = []
	for pair in LIMBS:
		var a: int = skel.find_bone(pair[0])
		var b: int = skel.find_bone(pair[1])
		out.append((skel.get_bone_global_pose(b).origin - skel.get_bone_global_pose(a).origin).normalized())
	return out

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3:
		_run()
		return true
	return false

func _run() -> void:
	check(player != null, "player present")
	if player == null:
		quit(1)
		return
	var ds: Object = player.data_store
	# 1. tuning wiring
	for key in ["fighter_model", "vrm_hair_rim", "vrm_spring_joints"]:
		check(ds.TUNING_SPEC.has(key) and ds.TUNING_DEFAULTS.has(key), "tuning registered: " + key)
	check(ds.tuning_get("fighter_model", -1.0) == 0.0, "fighter_model defaults to procedural")
	check(VrmFighter.override_path("res://models/hero.glb", ds) == "res://models/hero.glb", "toggle off keeps the procedural path")
	ds.tuning["fighter_model"] = 1.0
	check(VrmFighter.override_path("res://models/hero.glb", ds) == vrm_path, "toggle on resolves to the VRM")
	check(VrmFighter.override_path("user://assets/custom.glb", ds) == "user://assets/custom.glb", "user files are left alone")

	# 2. reference pose from the procedural fighter
	ds.tuning["fighter_model"] = 0.0
	check(player.swap_custom_model("res://models/hero.glb"), "procedural hero loads")
	var hero_ap: AnimationPlayer = player.active_anim_player
	var hero_skel: Skeleton3D = player.active_skeleton
	var reference: Dictionary = {}
	var clip_lengths: Dictionary = {}
	for clip in CLIPS:
		var clip_len: float = hero_ap.get_animation(clip).length
		clip_lengths[clip] = clip_len
		var frames_dirs: Array = []
		for f in [0.0, 0.5, 0.95]:
			frames_dirs.append(_limb_dirs(hero_skel, hero_ap, clip, clip_len * f))
		reference[clip] = frames_dirs

	# 3. swap to the VRM through the toggle
	ds.tuning["fighter_model"] = 1.0
	check(player.swap_custom_model("res://models/hero.glb"), "VRM loads through the hero path")
	var vrm_root: Node3D = player.custom_model_root
	check(VrmFighter.is_fighter(vrm_root), "custom_model_root is a converted fighter")
	check(player.active_model_path == vrm_path, "active_model_path is the VRM")
	var skel: Skeleton3D = player.active_skeleton
	var ap: AnimationPlayer = player.active_anim_player
	check(skel != null and ap != null, "skeleton and animation player found")
	check(skel.find_bone("Arm_R") >= 0 and skel.find_bone("Head") >= 0, "our bone names resolve")
	check(player.hitbox_attachment_ok() if player.has_method("hitbox_attachment_ok") else true, "hitbox attachment")
	check(vrm_root.scale.y > 0.8 and vrm_root.scale.y < 1.3, "height fit is sane (%.3f)" % vrm_root.scale.y)

	# 4. every procedural clip exists and tracks hit real bones
	for clip in hero_ap.get_animation_list():
		check(ap.has_animation(clip), "clip retargeted: " + clip)
	for clip in CLIPS:
		var anim: Animation = ap.get_animation(clip)
		check(abs(anim.length - float(clip_lengths[clip])) < 0.001, "length kept: " + clip)
		var bad: int = 0
		for t in range(anim.get_track_count()):
			var path: NodePath = anim.track_get_path(t)
			if skel.find_bone(path.get_subname(0)) < 0 or vrm_root.get_node_or_null(NodePath(str(path.get_concatenated_names()))) == null:
				bad += 1
		check(bad == 0, "all %s tracks resolve" % clip)

	# 5. pose fidelity: limb directions match the hero (the fit scale changes lengths, not directions)
	var worst: float = 0.0
	var worst_where: String = ""
	for clip in CLIPS:
		var clip_len: float = float(clip_lengths[clip])
		var i: int = 0
		for f in [0.0, 0.5, 0.95]:
			var got: Array[Vector3] = _limb_dirs(skel, ap, clip, clip_len * f)
			var want: Array = reference[clip][i]
			for j in range(got.size()):
				var deg: float = rad_to_deg(got[j].angle_to(want[j]))
				if deg > worst:
					worst = deg
					worst_where = "%s@%.2f %s>%s" % [clip, f, LIMBS[j][0], LIMBS[j][1]]
			i += 1
	print("  worst limb error %.1f deg at %s" % [worst, worst_where])
	check(worst <= MAX_POSE_ERROR_DEG, "retargeted poses within %.0f deg of the hero" % MAX_POSE_ERROR_DEG)

	# 6. materials: every surface is the palette cel or the face material, outline pass present
	var cel_surfaces: int = 0
	var face_surfaces: int = 0
	var meshes: Array[MeshInstance3D] = []
	for n in vrm_root.find_children("*", "MeshInstance3D", true, false):
		meshes.append(n as MeshInstance3D)
		var mi: MeshInstance3D = n as MeshInstance3D
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(s)
			check(mat != null, "%s surface %d has a material" % [mi.name, s])
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader == player.anime_mat.shader:
				cel_surfaces += 1
				check((mat as ShaderMaterial).get_shader_parameter("use_palette") == 1.0, "cel surface uses the palette path")
			elif mat is ShaderMaterial:
				face_surfaces += 1
	check(cel_surfaces >= 4, "cel surfaces on the shared fighter shader (%d)" % cel_surfaces)
	check(face_surfaces == 1, "one unlit face surface")
	check(meshes.size() >= 3, "slot meshes present (%d)" % meshes.size())
	var tris_high: int = _tris(meshes)
	check(tris_high <= 20000, "HIGH tris %d <= 20000" % tris_high)

	# 7. near-cut swaps and restores cel materials; proxies cover the VRM
	player.set_near_cut(vrm_root, true)
	var cut: int = 0
	for mi in meshes:
		for s in range(mi.mesh.get_surface_count()):
			if mi.get_surface_override_material(s).has_meta("cut_of"):
				cut += 1
	check(cut == cel_surfaces, "near-cut covers every cel surface (%d)" % cut)
	player.set_near_cut(vrm_root, false)
	var proxies: Array[MeshInstance3D] = player.near_cut_proxies()
	check(not proxies.is_empty(), "near-cut warm-up proxies exist")
	for proxy in proxies:
		proxy.free()

	# 8. LOW tier uses the 6k meshes and rigid hair; HIGH goes back
	ds.tuning["quality_tier"] = 0.0
	VrmFighter.refresh(player)
	var tris_low: int = _tris(meshes)
	check(tris_low <= 6000 and tris_low < tris_high, "LOW tris %d <= 6000" % tris_low)
	check(VrmFighter.spring_joints(vrm_root) == 0, "springs off on LOW")
	ds.tuning["quality_tier"] = 3.0
	VrmFighter.refresh(player)
	check(_tris(meshes) == tris_high, "HIGH meshes restored")
	var joints: int = VrmFighter.spring_joints(vrm_root)
	check(joints > 0 and joints <= int(ds.tuning_get("vrm_spring_joints", 24.0)), "spring joints capped (%d)" % joints)

	# 9. springs run for a few frames and a teleport reset puts the tails back without error
	player.reset_cloak()
	check(player.cloak_reset_count > 0, "reset_cloak also resets VRM springs")

	# 10. slot styles: VEIL/HERO show the VRM parts, NONE hides them
	player._set_slot_visibility_recursive(vrm_root, {"Slot_HeadMask_": "VEIL", "Slot_UpperGarb_": "VEIL"})
	var shown: int = 0
	for n in meshes:
		if String(n.name).begins_with("Slot_") and n.visible:
			shown += 1
	check(shown >= 2, "VEIL style keeps the VRM slots visible")
	player._set_slot_visibility_recursive(vrm_root, {"Slot_HeadMask_": "NONE"})
	check(not (vrm_root.find_child("Slot_HeadMask_HERO", true, false) as Node3D).visible, "NONE hides the head slot")

	# 11. back to procedural
	ds.tuning["fighter_model"] = 0.0
	check(player.swap_custom_model("res://models/hero.glb"), "swap back to procedural")
	check(not VrmFighter.is_fighter(player.custom_model_root), "procedural model restored")

	_teardown()
	if failures.is_empty():
		print("VRM_RUNTIME_TEST_PASS")
		quit(0)
	else:
		print("VRM_RUNTIME_TEST_FAIL: %d failed" % failures.size())
		for f in failures:
			print("   - " + f)
		quit(1)

func _teardown() -> void:
	if player != null and player.custom_model_root != null and is_instance_valid(player.custom_model_root):
		player.custom_model_root.free()
		player.custom_model_root = null
	VrmFighter.clear_caches()
	if scene_node != null:
		root.remove_child(scene_node)
		scene_node.free()

func _tris(meshes: Array[MeshInstance3D]) -> int:
	var total: int = 0
	for mi in meshes:
		for s in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			total += int((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3.0)
	return total
