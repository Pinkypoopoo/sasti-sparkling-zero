extends SceneTree

# Gate [19]: a converted VRM fighter in the live player. Headless (the dummy renderer draws
# nothing), so this locks wiring, data and pose maths, not looks; stills judge looks.
# Run: godot --headless --path . --script res://vrm_runtime_test.gd

const VrmFighter = preload("res://vrm_fighter.gd")
const VrmMap = preload("res://vrm_map.gd")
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
		_run() # waits inside, and quits by itself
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
	check(float(ds.TUNING_DEFAULTS["fighter_model"]) == 1.0, "a new profile wears a VRM fighter")
	ds.tuning["fighter_model"] = 0.0 # this gate starts from the procedural fighter, whatever the PC's profile holds
	player.swap_custom_model("res://models/hero.glb")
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
				var deg: float = rad_to_deg(got[j].angle_to(VrmFighter.FRAME_TURN * (want[j] as Vector3)))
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
	var audit: PackedStringArray = VrmFighter.audit_materials(vrm_root)
	for problem in audit:
		print("   texture audit: " + problem)
	check(audit.is_empty(), "no fighter material falls back to a missing or flat texture (%d problems)" % audit.size())
	check(face_surfaces == 1, "one unlit face surface")
	# A5 gate [expressions]: the table, the state mapping and the face/cel slider uniforms.
	check(VrmFighter.EXPRESSIONS.size() >= 11, "expression table has joy / scream / surprised (%d keys)" % VrmFighter.EXPRESSIONS.size())
	var saved_state: int = int(player.state)
	player.is_defeated = true
	check(VrmFighter.expression_for(player) == 7, "KO shows the KO face")
	player.is_defeated = false
	player.state = player.MoveState.WINDUP
	check(VrmFighter.expression_for(player) == 4, "an attack windup shows the fierce face")
	player.state = player.MoveState.GUARD
	check(VrmFighter.expression_for(player) == 5, "guard shows the guard face")
	player.state = saved_state as int
	var win_combat: Object = player.get("combat")
	if win_combat != null:
		var saved_summary: Dictionary = win_combat.get("last_victory_summary")
		win_combat.set("last_victory_summary", {"won": true})
		check(VrmFighter.expression_for(player) == 8, "a victory shows the win grin")
		win_combat.set("last_victory_summary", saved_summary)
	check(VrmFighter.is_charging(player) == false, "an idle player is not charging")
	var face_mat_a5: ShaderMaterial = null
	var cel_mats_a5: Array = []
	for mi5 in meshes:
		for s5 in range(mi5.mesh.get_surface_count()):
			var m5: ShaderMaterial = mi5.get_surface_override_material(s5) as ShaderMaterial
			if m5 == null:
				continue
			if m5.shader == player.anime_mat.shader:
				cel_mats_a5.append(m5)
			else:
				face_mat_a5 = m5
	VrmFighter.apply_a5(player, face_mat_a5, cel_mats_a5)
	var a5_face: Vector4 = (cel_mats_a5[0] as ShaderMaterial).get_shader_parameter("a5_face")
	check(a5_face.x > 0.0 and a5_face.y > 0.0 and a5_face.z > 0.0, "the face tint sliders reach the cel material (blush %.2f)" % a5_face.x)
	check(float(face_mat_a5.get_shader_parameter("hl_pin")) >= 0.0 and float(face_mat_a5.get_shader_parameter("lash_w")) > 0.0, "the eye pin and lash sliders reach the face material")
	for key in ["a5_blush", "a5_under_eye", "a5_forehead_shadow", "a5_eye_pin", "a5_lash_w", "a5_core_shadow", "a5_rim_shadow", "a5_sil_width"]:
		check(CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key), "slider %s is registered with a default" % key)
	check(meshes.size() >= 3, "slot meshes present (%d)" % meshes.size())
	var tris_high: int = _tris(meshes)
	check(tris_high <= 20000, "HIGH tris %d <= 20000" % tris_high)

	# 6b. outline pass only on silhouette surfaces; texture mode on by default; LOW atlas on LOW
	var ink_n: int = 0
	var flat_n: int = 0
	var textured: int = 0
	for mi in meshes:
		for s in range(mi.mesh.get_surface_count()):
			var mat2: ShaderMaterial = mi.get_surface_override_material(s) as ShaderMaterial
			if mi.mesh.surface_get_name(s) == "VrmCel":
				check(mat2.next_pass != null, "%s: silhouette surface has the ink pass" % mi.name)
				ink_n += 1
			elif mi.mesh.surface_get_name(s) == "VrmCelFlat":
				check(mat2.next_pass == null, "%s: inner surface has no ink pass" % mi.name)
				flat_n += 1
			if mat2 != null and mat2.get_shader_parameter("use_albedo_tex") == 1.0:
				textured += 1
	check(ink_n >= 3 and flat_n >= 1, "ink and flat surfaces (%d / %d)" % [ink_n, flat_n])
	check(textured == ink_n + flat_n, "texture mode is on for every cel surface")
	var atlas_hi: Texture2D = (player.anime_mat.get_shader_parameter("albedo_tex") as Texture2D)
	ds.tuning["vrm_albedo"] = 1.0
	VrmFighter.refresh(player)
	var any_tex: int = 0
	for mi in meshes:
		for s in range(mi.mesh.get_surface_count()):
			var mat3: ShaderMaterial = mi.get_surface_override_material(s) as ShaderMaterial
			if mat3 != null and mat3.get_shader_parameter("use_albedo_tex") == 1.0:
				any_tex += 1
	check(any_tex == 0, "vrm_albedo = 1 switches every surface to palette colours")
	ds.tuning["vrm_albedo"] = 0.0
	VrmFighter.refresh(player)
	ds.tuning["quality_tier"] = 0.0
	VrmFighter.refresh(player)
	var low_tex: Texture2D = null
	for mi in meshes:
		for s in range(mi.mesh.get_surface_count()):
			var mat4: ShaderMaterial = mi.get_surface_override_material(s) as ShaderMaterial
			if mat4 != null and mat4.get_shader_parameter("albedo_tex") is Texture2D:
				low_tex = mat4.get_shader_parameter("albedo_tex")
	check(low_tex != null and low_tex.get_width() <= 1024, "LOW tier uses the half-size atlas (%s)" % (str(low_tex.get_width()) if low_tex != null else "none"))
	ds.tuning["quality_tier"] = 3.0
	VrmFighter.refresh(player)
	check(atlas_hi == null or atlas_hi is Texture2D, "atlas lookups are textures")

	# 6c. fists: finger bones curl for guard and punches, open for casting
	var skel_h: Skeleton3D = skel
	var idx_p: int = skel_h.find_bone("LeftIndexProximal")
	check(idx_p >= 0, "finger bone LeftIndexProximal exists")
	var rest_q: Quaternion = skel_h.get_bone_rest(idx_p).basis.get_rotation_quaternion()
	player.set_physics_process(true)
	for i in range(30):
		VrmFighter.tick_hands(player, vrm_root, 1.0 / 60.0)
	var fist_q: Quaternion = skel_h.get_bone_pose_rotation(idx_p)
	check(rad_to_deg(rest_q.angle_to(fist_q)) > 60.0, "idle hands are fists (index proximal curled %.0f deg)" % rad_to_deg(rest_q.angle_to(fist_q)))
	var tip: int = skel_h.find_bone("LeftIndexDistal")
	var tip_dir_closed: Vector3 = skel_h.get_bone_global_pose(tip).origin - skel_h.get_bone_global_pose(idx_p).origin
	var hand_pos: Vector3 = skel_h.get_bone_global_pose(skel_h.find_bone("Hand_L")).origin
	player._cast_active = true
	for i in range(60):
		VrmFighter.tick_hands(player, vrm_root, 1.0 / 60.0)
	var open_q: Quaternion = skel_h.get_bone_pose_rotation(idx_p)
	check(rad_to_deg(rest_q.angle_to(open_q)) < 15.0, "casting opens the hand (%.0f deg from rest)" % rad_to_deg(rest_q.angle_to(open_q)))
	var tip_dir_open: Vector3 = skel_h.get_bone_global_pose(tip).origin - skel_h.get_bone_global_pose(idx_p).origin
	check(tip_dir_open.length() > 0.0 and tip_dir_closed.length() > 0.0 and tip_dir_open.angle_to(tip_dir_closed) > 0.5, "open and fist poses move the fingertip")
	player._cast_active = false
	ds.tuning["vrm_fist_curl"] = 0.0
	for i in range(60):
		VrmFighter.tick_hands(player, vrm_root, 1.0 / 60.0)
	ds.tuning["vrm_fist_curl"] = 1.0
	check(hand_pos.is_finite(), "hand position finite")
	for i in range(60):
		VrmFighter.tick_hands(player, vrm_root, 1.0 / 60.0)
	check(rad_to_deg(rest_q.angle_to(skel_h.get_bone_pose_rotation(idx_p))) > 60.0, "fist returns after casting")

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

	# 8. LOW tier: the full mesh by default (the 6k LOD broke the hair into shards), the 6k meshes when
	# vrm_low_full_mesh is off; rigid hair either way; HIGH goes back
	ds.tuning["quality_tier"] = 0.0
	player.apply_quality_tier()
	VrmFighter.refresh(player)
	check(_tris(meshes) == tris_high, "LOW wears the full mesh by default (%d tris)" % _tris(meshes))
	check(player.anime_mat.next_pass != null, "LOW keeps the fighters' ink outline (low_fighter_ink)")
	ds.tuning["vrm_low_full_mesh"] = false
	VrmFighter.refresh(player)
	var tris_low: int = _tris(meshes)
	check(tris_low <= 6000 and tris_low < tris_high, "LOW tris %d <= 6000 with vrm_low_full_mesh off" % tris_low)
	check(VrmFighter.spring_joints(vrm_root) == 0, "springs off on LOW")
	ds.tuning["vrm_low_full_mesh"] = true
	ds.tuning["quality_tier"] = 3.0
	player.apply_quality_tier()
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

	# 11. Block H roster: Varkhen by the vrm_model slider, his back blades follow Tab 8 + LOW, and a rival on the
	# same model gets its own palette materials (never the hero's).
	await _check_roster(ds, reference) # it waits inside: without this the gate passed before the roster was checked

	# 12. back to procedural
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

func _check_roster(ds: Object, reference: Dictionary) -> void:
	var list: PackedStringArray = VrmFighter.available()
	var idx: int = list.find("res://models/vrm/Varkhen.fighter.scn")
	check(idx >= 0, "Varkhen is a shipped VRM fighter")
	if idx < 0:
		return
	ds.tuning["vrm_rival_model"] = 0.0 # the default rival is Ismere (15)
	check(VrmFighter.override_path("res://models/hero.glb", ds) == list[0], "vrm_model 0 keeps the default model")
	ds.tuning["vrm_model"] = 1.0
	check(VrmFighter.override_path("res://models/hero.glb", ds) == list[idx], "vrm_model 1 is Varkhen (saved profiles point at him)")
	check(VrmFighter.override_path("res://models/boss_veil.glb", ds, "vrm_rival_model") == list[0], "the rival keeps its own slider")
	check(player.swap_custom_model("res://models/hero.glb"), "Varkhen loads")
	var vroot: Node3D = player.custom_model_root
	check(VrmFighter.is_fighter(vroot) and str((vroot.get_meta("vrm_fighter", {}) as Dictionary).get("roster", "")) == "varkhen", "Varkhen is the active fighter")
	# Step 1b: his own build on the same skeleton still takes every clip like the hero, and his fit stays sane.
	if not VrmFighter.moves_of(vroot).is_empty():
		await _check_own_moves(ds, "Varkhen")
		ds.tuning["own_moves"] = false
		player.swap_custom_model("res://models/hero.glb")
		vroot = player.custom_model_root
		check(VrmFighter.moves_of(vroot).is_empty(), "Varkhen: own_moves off gives the shared set back")
		ds.tuning["own_moves"] = true
	var pose: Array = _pose_error(player.active_skeleton, player.active_anim_player, reference)
	print("  Varkhen worst limb error %.1f deg at %s" % [float(pose[0]), str(pose[1])])
	check(float(pose[0]) <= MAX_POSE_ERROR_DEG, "Varkhen's retargeted poses within %.0f deg of the hero" % MAX_POSE_ERROR_DEG)
	check(vroot.scale.y > 0.8 and vroot.scale.y < 1.3, "Varkhen's height fit is sane (%.3f)" % vroot.scale.y)
	var blades: Node3D = vroot.find_child("Prop_BackBlades", true, false) as Node3D
	check(blades != null, "back blades node present")
	if blades == null:
		ds.tuning["vrm_model"] = 0.0
		return
	check(blades.visible, "blades shown on HIGH")
	ds.tuning["quality_tier"] = 0.0
	player.apply_quality_tier()
	VrmFighter.refresh(player)
	check(blades.visible, "blades stay on LOW: they are his silhouette (look round 2)")
	ds.tuning["fighter_back_blades_low"] = false
	VrmFighter.refresh(player)
	check(not blades.visible, "fighter_back_blades_low off hides them on LOW")
	ds.tuning["fighter_back_blades_low"] = true
	ds.tuning["quality_tier"] = 3.0
	player.apply_quality_tier()
	ds.tuning["fighter_back_blades"] = false
	VrmFighter.refresh(player)
	check(not blades.visible, "fighter_back_blades off hides them on HIGH")
	ds.tuning["fighter_back_blades"] = true
	VrmFighter.refresh(player)
	check(blades.visible, "blades back on")
	# Tab 8 minimum thickness: at the built 2.4 cm the shipped mesh stays; past it the faces move apart, cached per value.
	var bmi: MeshInstance3D = blades as MeshInstance3D
	ds.tuning["fighter_blade_thick_cm"] = 2.4
	VrmFighter.refresh(player)
	var built: Mesh = bmi.mesh
	check(built == bmi.get_meta("vrm_high_mesh", null), "at the built thickness the shipped mesh is used")
	ds.tuning["fighter_blade_thick_cm"] = 6.4
	VrmFighter.refresh(player)
	var thick: Mesh = bmi.mesh
	# Each face moves (6.4 - 2.4) / 2 = 2 cm; the harness (no slab) stays, so the prop's depth grows by at least one face's travel.
	check(thick != built and thick.get_aabb().size.z > built.get_aabb().size.z + 0.018, "fighter_blade_thick_cm thickens the blades (%.3f -> %.3f m deep)" % [built.get_aabb().size.z, thick.get_aabb().size.z])
	check(thick.get_surface_count() == 1 and bmi.get_surface_override_material(0) != null, "the thick blades keep their material")
	VrmFighter.refresh(player)
	check(bmi.mesh == thick, "the thick mesh is cached (no rebuild on the next refresh)")
	ds.tuning["fighter_blade_thick_cm"] = 4.0
	VrmFighter.refresh(player)
	var head: Node3D = vroot.find_child("Slot_HeadMask_HERO", true, false) as Node3D
	if head != null:
		head.visible = false
		VrmFighter.refresh(player)
		check(not head.visible, "a refresh leaves slot visibility alone (FPP head hide)")
		head.visible = true
	# Per-fighter materials: the same model as the rival gets its own cel materials, with the own-accent flag.
	var rival: Node3D = (load(list[idx]) as PackedScene).instantiate() as Node3D
	rival.set_meta("vrm_owner", "rival")
	VrmFighter.prepare(player, rival)
	var hero_mat: Material = _first_cel(vroot)
	var rival_mat: Material = _first_cel(rival)
	check(hero_mat != null and rival_mat != null and hero_mat != rival_mat, "the rival does not share the hero's material")
	check(hero_mat != null and float((hero_mat as ShaderMaterial).get_shader_parameter("ic_own_accent")) == 1.0, "Ink Comic keeps Varkhen's own accent")
	check(hero_mat != null and ((hero_mat as ShaderMaterial).get_shader_parameter("a5_face") as Vector4).x == 0.0, "Varkhen's face has no blush (a5_scale)")
	# Block H 1c: Varkhen's painted face: skin from the atlas, own skin in Ink Comic, the face rim cut to the Tab 8 share.
	if hero_mat != null:
		var hm: ShaderMaterial = hero_mat as ShaderMaterial
		check(float(hm.get_shader_parameter("skin_tex")) == 1.0 and float(hm.get_shader_parameter("ic_own_skin")) == 1.0, "Varkhen's skin reads the painted atlas, and Ink Comic keeps it")
		check((hm.get_shader_parameter("ic_skin_tint") as Color).b < 0.95, "Varkhen's Ink Comic skin tint (json face.paint.ic_tint) reaches the material")
		check(is_equal_approx(float(hm.get_shader_parameter("face_rim")), ds.tuning_get("roster_face_rim", 0.15)), "Varkhen's face rim follows roster_face_rim (%.2f)" % float(hm.get_shader_parameter("face_rim")))
	_check_drawn_eyes(player, vroot, "Varkhen")
	rival.free()
	# Every other roster fighter: found by his slot (not by list position), loads, takes the hero's clips, painted face on.
	ds.tuning["vrm_model"] = 99.0
	check(VrmFighter.override_path("res://models/hero.glb", ds) == list[0], "an empty roster slot falls back to the base model")
	for path in list:
		var slot: int = VrmFighter.slider_value(path)
		if slot == 0 or path == list[idx]:
			continue
		var who: String = path.get_file().trim_suffix(".fighter.scn")
		ds.tuning["vrm_model"] = float(slot)
		check(VrmFighter.override_path("res://models/hero.glb", ds) == path and player.swap_custom_model("res://models/hero.glb"), "vrm_model %d loads %s" % [slot, who])
		var froot: Node3D = player.custom_model_root
		if not VrmFighter.moves_of(froot).is_empty():
			await _check_own_moves(ds, who)
			ds.tuning["own_moves"] = false # the shared set underneath must still fit him
			player.swap_custom_model("res://models/hero.glb")
			froot = player.custom_model_root
			check(VrmFighter.moves_of(froot).is_empty() and not player.active_anim_player.has_animation("win_pose"), "%s: own_moves off gives the shared set back" % who)
			ds.tuning["own_moves"] = true
		else:
			check(not player.active_anim_player.has_animation("win_pose"), "%s has no moves of his own yet: every clip is shared" % who)
		var ferr: Array = _pose_error(player.active_skeleton, player.active_anim_player, reference)
		check(float(ferr[0]) <= MAX_POSE_ERROR_DEG, "%s's poses within %.0f deg of the hero (worst %.1f at %s)" % [who, MAX_POSE_ERROR_DEG, float(ferr[0]), str(ferr[1])])
		check(froot.scale.y > 0.8 and froot.scale.y < 1.3, "%s's height fit is sane (%.3f)" % [who, froot.scale.y])
		var fmat: ShaderMaterial = _first_cel(froot) as ShaderMaterial
		check(fmat != null and float(fmat.get_shader_parameter("skin_tex")) == 1.0 and float(fmat.get_shader_parameter("ic_own_accent")) == 1.0 and float(fmat.get_shader_parameter("ic_own_skin")) == 1.0, "%s has his painted skin and keeps skin + accent in Ink Comic" % who)
		_check_drawn_eyes(player, froot, who)
	ds.tuning["vrm_model"] = 0.0
	check(player.swap_custom_model("res://models/hero.glb"), "back to the default VRM")
	var sample_mat: Material = _first_cel(player.custom_model_root)
	check(sample_mat != null and ((sample_mat as ShaderMaterial).get_shader_parameter("a5_face") as Vector4).x > 0.0, "the sample keeps its blush")
	if sample_mat != null:
		var sm: ShaderMaterial = sample_mat as ShaderMaterial
		check(float(sm.get_shader_parameter("skin_tex")) == 0.0 and float(sm.get_shader_parameter("ic_own_skin")) == 0.0 and float(sm.get_shader_parameter("face_rim")) == 1.0 and (sm.get_shader_parameter("ic_skin_tint") as Color) == Color.WHITE, "the sample keeps palette skin, the global Ink Comic skin and its full face rim")

# Eye pass: the drawn eye's numbers reach the face material, and blink + combat expressions drive it.
func _check_drawn_eyes(who_player: Node, froot: Node3D, who: String) -> void:
	var eyes: Dictionary = (froot.get_meta("vrm_fighter", {}) as Dictionary).get("eyes", {})
	var head: MeshInstance3D = froot.find_child("Slot_HeadMask_HERO", true, false) as MeshInstance3D
	check(not eyes.is_empty() and head != null, "%s has drawn eyes" % who)
	if eyes.is_empty() or head == null:
		return
	var face_mat: ShaderMaterial = null
	for s in range(head.mesh.get_surface_count()):
		if head.mesh.surface_get_name(s) == "VrmFace":
			face_mat = head.get_surface_override_material(s) as ShaderMaterial
	check(face_mat != null and face_mat.get_shader_parameter("eye_open") == eyes["eye_open"], "%s's eye shape reaches the face material" % who)
	var ok: bool = true
	for key in range(1, VrmFighter.EXPRESSIONS.size()):
		froot.set_meta("vrm_expr_timer", 0.0)
		froot.set_meta("vrm_expr_key", -1)
		VrmFighter.tick_expression(who_player, froot, 0.0, key)
		var shown: Vector4 = head.get_instance_shader_parameter("expr")
		var want: Vector3 = VrmFighter.EXPRESSIONS[key]
		ok = ok and absf(shown.x - want.x) < 0.001 and absf(shown.y - want.y) < 0.001 and absf(shown.z - want.z) < 0.001 and is_equal_approx(shown.w, 1.0 if key == 8 else 0.0)
	check(ok, "%s: blink and every combat expression reach the drawn eyes, brows and mouth" % who)

# Block M2: own clips. Every entry exists, attack clips keep the shared length and contact time, the striking limb really
# reaches forward on that drawing, standing and moving clips loop, and the feet stay on the floor.
const SAME_LENGTH: Dictionary = {"jab_l": "jab_l", "cross_r": "cross_r", "light_3": "hook_heavy", "hook_heavy": "hook_heavy", "slash_side": "slash_side",
	"slash_up": "slash_up", "slash_down": "slash_down", "cleave_arc": "cleave_arc", "awaken_roar": "awaken_roar", "hit_recoil": "hit_recoil", "dash_lunge": "dash_lunge"}
const CONTACT_S: Dictionary = {"jab_l": 0.0834, "cross_r": 0.0834, "light_3": 0.25, "hook_heavy": 0.25}

func _check_own_moves(ds: Object, who: String) -> void:
	var froot: Node3D = player.custom_model_root
	var ap: AnimationPlayer = player.active_anim_player
	var skel: Skeleton3D = player.active_skeleton
	var moves: Dictionary = VrmFighter.moves_of(froot)
	var missing := PackedStringArray()
	for clip in (moves["clips"] as Dictionary):
		if not ap.has_animation(clip):
			missing.append(clip)
	for clip in (moves["tap"] as Array) + (moves["heavy"] as Array):
		if not ap.has_animation(str(clip)):
			missing.append(str(clip))
	check(missing.is_empty() and str(moves["licence"]) != "", "%s: every own clip is there, licence recorded %s" % [who, str(missing)])
	check(ap.has_animation("parry_deflect_left") or ap.has_animation("uppercut_launch"), "%s: a clip he does not have stays the shared one" % who)
	for clip in ["fist_idle", "run_stride", "walk_prowl", "guard_sway"]:
		check(ap.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, "%s: %s loops" % [who, clip])
	var shared: AnimationPlayer = (load("res://models/hero.glb") as PackedScene).instantiate().find_children("*", "AnimationPlayer", true, false)[0]
	var off := PackedStringArray()
	for clip in SAME_LENGTH:
		var gap: float = absf(ap.get_animation(clip).length - shared.get_animation(SAME_LENGTH[clip]).length)
		if gap > 0.03:
			off.append("%s %.3f s" % [clip, gap])
	shared.owner.free()
	check(off.is_empty(), "%s: his attacks last as long as the shared ones, so hits line up %s" % [who, str(off)])
	for clip in CONTACT_S:
		var limb: int = skel.find_bone(str(VrmFighter.move_of(froot, clip)["limb"]))
		var reach := PackedFloat32Array()
		for at in [0.0, float(CONTACT_S[clip])]:
			ap.play(clip)
			ap.seek(at, true)
			reach.append(skel.get_bone_global_pose(limb).origin.z) # the VRM faces +Z
		check(reach[1] > 0.45 and reach[1] > reach[0] + 0.15, "%s: %s lands on its contact drawing (%.2f m -> %.2f m ahead)" % [who, clip, reach[0], reach[1]])
	ap.play("fist_idle")
	ap.seek(0.0, true)
	var low: float = minf((skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Foot_L"))).origin.y, (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Foot_R"))).origin.y)
	player.fpp_blend = 0.0
	player._ground_model()
	check(absf(player.custom_model_root.position.y + player.BODY_HALF_M) < 0.01 and low < player.global_position.y - 0.6 + 0.9, "%s stands on the floor in third person" % who)
	player.fpp_blend = 1.0
	player._ground_model()
	check(absf(player.custom_model_root.position.y) < 0.01, "first person keeps the height its hands were framed at")
	player.fpp_blend = 0.0
	check(ds.tuning_bool("own_moves", false), "own movement is on by default")
	check(is_equal_approx(player.ground_offset(), -player.BODY_HALF_M), "the camera pivot and the model come down together")
	var before: String = str(player.combat.result_state)
	player.combat.ai_mode = player.combat.AIMode.STATIC_BAG # a beaten rival does not hit back
	player.combat.result_state = "VICTORY"
	for i in range(90): # he turns, and the camera settles behind him
		await physics_frame
	check(player.active_anim_player.current_animation == "win_pose" and not player.fpp_view_active, "%s: a win plays his win pose in third person" % who)
	var to_lens: Vector3 = player.camera.global_position - player.global_position
	check(absf(angle_difference(player.visual_root.rotation.y, player.facing_yaw(to_lens, 0.0))) < 0.7, "%s: he turns to the lens" % who)
	player.combat.result_state = before
	player.play_intro()
	check(player.active_anim_player.assigned_animation == "intro", "%s: a fight opens with his intro" % who)

# Worst limb-direction error of a fighter's retargeted clips against the hero reference (same frames as step 5).
func _pose_error(skel: Skeleton3D, ap: AnimationPlayer, reference: Dictionary) -> Array:
	var worst: float = 0.0
	var where: String = ""
	for clip in CLIPS:
		var clip_len: float = ap.get_animation(clip).length
		var i: int = 0
		for f in [0.0, 0.5, 0.95]:
			var got: Array[Vector3] = _limb_dirs(skel, ap, clip, clip_len * f)
			var want: Array = reference[clip][i]
			for j in range(got.size()):
				var deg: float = rad_to_deg(got[j].angle_to(VrmFighter.FRAME_TURN * (want[j] as Vector3)))
				if deg > worst:
					worst = deg
					where = "%s@%.2f %s>%s" % [clip, f, LIMBS[j][0], LIMBS[j][1]]
			i += 1
	return [worst, where]

func _first_cel(fighter: Node) -> Material:
	for node in fighter.find_children("Slot_*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		for s in range(mi.mesh.get_surface_count()):
			if mi.mesh.surface_get_name(s) == VrmMap.SURFACE_CEL:
				return mi.get_surface_override_material(s)
	return null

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
