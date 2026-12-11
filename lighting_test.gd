extends SceneTree

# Headless gate for the anime lighting pass. Looks cannot be judged here (the
# dummy renderer draws nothing); this locks the data, wiring and key-light math.
# Triangle / bone / clip budgets stay in character_test.gd.
# Run: godot --headless --path . --script res://lighting_test.gd

const LightRig := preload("res://light_rig.gd")
const SLIDERS: Array[String] = [
	"light_cam_follow", "light_key_yaw_offset", "light_key_pitch", "light_key_smooth", "light_backlit_boost",
	"npr_shadow_floor", "npr_band_softness", "npr_terminator_width", "npr_rim_width", "npr_rim_strength",
	"npr_outline_px", "npr_outline_min_px", "npr_outline_max_px", "npr_outline_tint",
]
const BOOLS: Array[String] = ["npr_terminator_enabled"]
const GLOBALS: Array[String] = [
	"anime_key_dir", "anime_key_color", "anime_shadow_tint", "anime_rim_color",
	"anime_terminator_color", "anime_backlit", "npr_band", "npr_rim", "npr_outline",
]
const FORBIDDEN_EFFECTS: Array[String] = [
	"glow_enabled", "ssao_enabled", "ssr_enabled", "ssil_enabled", "sdfgi_enabled", "volumetric_fog_enabled",
]

var frames := 0
var scene_node: Node = null
var player: Node = null
var studio: Node = null
var failures: Array[String] = []
var orphans_before := 0

func _initialize() -> void:
	var packed = load("res://character_movement_test.tscn")
	if packed == null:
		print("LIGHTING_TEST_FAIL: scene missing")
		quit(1)
		return
	scene_node = packed.instantiate()
	root.add_child(scene_node)
	player = scene_node.get_node_or_null("Player")
	studio = scene_node.get_node_or_null("DevStudio")

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   " + label)
	else:
		print("  FAIL " + label)
		failures.append(label)

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3:
		if player == null or studio == null:
			check(false, "Player / DevStudio present")
		else:
			_check_data()
			_check_save_round_trip()
			_check_migration()
			var studio: Node = scene_node.get_node("DevStudio")
			var misfiled: Array = []
			for key in player.data_store.TUNING_SPEC.keys() + player.data_store.TUNING_BOOLS.keys():
				if (str(key).begins_with("light_") or str(key).begins_with("npr_")) and studio.tuning_section_of(str(key)) != 2:
					misfiled.append(key)
			check(misfiled.is_empty(), "lighting knobs sit under SHADERS & ANIME LOOK %s" % str(misfiled))
			_check_wiring()
			_check_key_math()
			_check_tiers()
			_check_fighter_draws()
			_check_rig_behaviour()
			# One full tour first, so lazily built shared resources exist.
			_tour_regions()
	if frames == 8:
		orphans_before = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		_tour_regions()
	if frames >= 16:
		var orphans_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		check(orphans_after <= orphans_before, "a region tour leaves no new orphan nodes (%d -> %d)" % [orphans_before, orphans_after])
		_check_environment()
		if failures.is_empty():
			print("LIGHTING_TEST_PASS")
			quit(0)
		else:
			print("LIGHTING_TEST_FAIL: %d" % failures.size())
			quit(1)
		return true
	return false

func _tour_regions() -> void:
	for idx in [1, 2, 0]:
		studio._apply_region(idx)

func _check_data() -> void:
	for key in SLIDERS:
		var ok: bool = CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key)
		if ok:
			var spec: Array = CombatData.TUNING_SPEC[key]
			var value: float = float(CombatData.TUNING_DEFAULTS[key])
			ok = spec[0] < spec[1] and spec[2] > 0.0 and value >= spec[0] and value <= spec[1]
		check(ok, "slider %s exists with an in-range default" % key)
	for key in BOOLS:
		check(CombatData.TUNING_BOOLS.has(key) and CombatData.TUNING_DEFAULTS.get(key) is bool, "toggle %s exists" % key)
	for key in CombatData.TUNING_SPEC.keys():
		if str(key).begins_with("light_") or str(key).begins_with("npr_"):
			check(key in SLIDERS, "slider %s is covered by this test" % key)
	for name in GLOBALS:
		check(ProjectSettings.has_setting("shader_globals/" + name), "global shader parameter %s is registered" % name)

func _check_save_round_trip() -> void:
	var data: Node = player.data_store
	var path: String = data.SAVE_PATH
	var had := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_string(path) if had else ""
	var tuning_backup: Dictionary = data.tuning.duplicate(true)
	var seed_file := FileAccess.open(path, FileAccess.WRITE)
	seed_file.store_string(JSON.stringify({"story_state": {"schema_version": 1, "active_origin_id": "KEEP_ME"}}))
	seed_file.close()
	data.tuning["light_cam_follow"] = 0.35
	data.tuning["npr_outline_px"] = 3.25
	data.tuning["npr_terminator_enabled"] = false
	check(data.save_to_disk(player), "lighting values save")
	data.reset_tuning()
	data.load_from_disk(player)
	check(is_equal_approx(data.tuning_get("light_cam_follow"), 0.35) and is_equal_approx(data.tuning_get("npr_outline_px"), 3.25) and not data.tuning_bool("npr_terminator_enabled", true), "lighting values load back")
	var saved: Variant = data.read_profile()
	check(saved is Dictionary and str((saved as Dictionary).get("story_state", {}).get("active_origin_id", "")) == "KEEP_ME", "saving lighting keeps story_state")
	if had:
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_string(backup)
		restore.close()
	else:
		DirAccess.remove_absolute(path)
	data.tuning = tuning_backup

# Writes a profile, loads it through the real path and returns the live bias.
func _load_profile(doc: Dictionary) -> float:
	var data: Node = player.data_store
	var file := FileAccess.open(data.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc))
	file.close()
	data.reset_tuning()
	data.load_from_disk(player)
	return data.tuning_get("vertex_shadow_bias", -1.0)

func _check_migration() -> void:
	var data: Node = player.data_store
	var path: String = data.SAVE_PATH
	var had := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_string(path) if had else ""
	var tuning_backup: Dictionary = data.tuning.duplicate(true)
	var story := {"schema_version": 1, "active_origin_id": "KEEP_ME"}
	check(is_equal_approx(_load_profile({"tuning": {"vertex_shadow_bias": 0.0}, "story_state": story}), 1.0), "an old save on the old default moves to the new one")
	check(data.save_to_disk(player), "the migrated profile saves")
	var saved: Dictionary = data.read_profile()
	check(int(saved.get("schema_version", 0)) == CombatData.PROFILE_SCHEMA_VERSION and is_equal_approx(float(saved["tuning"]["vertex_shadow_bias"]), 1.0), "the save is stamped with the current schema_version")
	check(str(saved.get("story_state", {}).get("active_origin_id", "")) == "KEEP_ME" and int(saved["story_state"]["schema_version"]) == 1, "story_state survives migration and save untouched")
	check(is_equal_approx(_load_profile({"tuning": {"vertex_shadow_bias": 0.35}}), 0.35), "a deliberate tweak is kept")
	check(is_zero_approx(_load_profile({"schema_version": 2, "tuning": {"vertex_shadow_bias": 0.0}})), "a current save that chose 0 stays 0")
	check(is_equal_approx(_load_profile({"story_state": story}), 1.0), "a legacy file with no tuning section loads on defaults")
	check(is_equal_approx(_load_profile({"schema_version": "junk", "tuning": "junk"}), 1.0), "junk types degrade to defaults")
	if had:
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_string(backup)
		restore.close()
	else:
		DirAccess.remove_absolute(path)
	data.tuning = tuning_backup

func _check_wiring() -> void:
	check(player.light_rig != null and player.light_rig.is_inside_tree(), "the light rig is attached to the player")
	var cel: String = player.anime_mat.shader.code
	check(cel.contains("render_mode unshaded") and cel.contains("global uniform vec3 anime_key_dir"), "characters are lit by the global key")
	var ink: String = player.outline_mat.shader.code
	check(ink.contains("POSITION = clip") and ink.contains("VIEWPORT_SIZE") and ink.contains("COLOR.g"), "the outline is extruded in clip space and weighted by COLOR.g")
	var veil: ShaderMaterial = player._veil_material()
	check(veil.shader == player.anime_mat.shader and veil.next_pass == null, "the veil is opaque cel with no extra ink draw")
	var forbidden: Array[String] = ["hint_screen" + "_texture", "hint_depth" + "_texture"]
	var offenders: Array[String] = []
	for dir_path in ["res://", "res://tools"]:
		for file_name in DirAccess.get_files_at(dir_path):
			if not (file_name.ends_with(".gd") or file_name.ends_with(".gdshader")) or file_name == "lighting_test.gd":
				continue
			var text := FileAccess.get_file_as_string(dir_path.path_join(file_name))
			for token in forbidden:
				if text.contains(token):
					offenders.append(file_name)
	check(offenders.is_empty(), "no shader reads the screen or depth texture %s" % str(offenders))
	for idx in [0, 1, 2]:
		studio._apply_region(idx)
		var atmo: Dictionary = studio.story_mgr.get_region_atmosphere(idx)
		check(player.light_rig.shadow_tint == atmo["light_shadow_tint"] and player.light_rig.rim_color == atmo["light_rim_color"], "region %d pushes its shadow tint and rim colour" % idx)

func _check_key_math() -> void:
	var sun := Vector3(0.58, 0.57, 0.58).normalized()
	var always_lit := true
	var smallest_facing := 1.0
	var biggest_jump := 0.0
	# Every camera angle, including straight down and looking into the sun.
	for pitch in [-89.9, -45.0, 0.0, 25.0]:
		var previous := Vector3.ZERO
		for yaw in range(0, 361, 2):
			var cam := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(float(yaw)), 0.0))
			var key: Vector3 = LightRig.blend_key(sun, LightRig.camera_key_dir(cam, 35.0, 40.0), 0.7)
			always_lit = always_lit and key.is_finite() and key.y > 0.0
			var flat_back := cam.x.cross(Vector3.UP).normalized()
			smallest_facing = minf(smallest_facing, Vector2(key.x, key.z).normalized().dot(Vector2(flat_back.x, flat_back.z)))
			if previous != Vector3.ZERO:
				biggest_jump = maxf(biggest_jump, rad_to_deg(previous.angle_to(key)))
			previous = key
	check(always_lit, "the key stays finite and above the horizon at every camera angle")
	check(smallest_facing > 0.0, "the key never ends up behind the subject (min %.2f)" % smallest_facing)
	check(biggest_jump < 6.0, "orbiting 2 degrees never jumps the key (max %.1f deg)" % biggest_jump)
	var pure_sun: Vector3 = LightRig.blend_key(sun, Vector3.BACK, 0.0)
	check(pure_sun.is_equal_approx(sun), "follow 0 is the pure world sun")
	var flipped: Vector3 = LightRig.smooth_key(Vector3.RIGHT, Vector3.LEFT, 0.5)
	check(flipped.is_finite() and is_equal_approx(flipped.length(), 1.0), "smoothing survives an exact reversal")

func _check_tiers() -> void:
	var data: Node = player.data_store
	var tuning_backup: Dictionary = data.tuning.duplicate(true)
	data.tuning["quality_tier"] = 0
	player.apply_quality_tier()
	check(player.anime_mat.next_pass != null, "LOW keeps the outline")
	check(not data.tuning_bool("npr_terminator_enabled", true), "LOW drops the terminator by default")
	data.tuning["npr_terminator_enabled"] = true
	player.apply_quality_tier()
	check(data.tuning_bool("npr_terminator_enabled", false), "a Tab 8 override survives a re-apply of the same tier")
	data.tuning["quality_tier"] = 3
	player.apply_quality_tier()
	check(data.tuning_bool("npr_terminator_enabled", false), "ULTRA enables the terminator")
	data.tuning = tuning_backup
	player.apply_quality_tier()

# [model file, [slot-suffix choices per loadout]]
const HEROES: Dictionary = {"hero": ["HERO"], "demo_fighter": ["HERO", "MASKLESS", "GAUNTLET"]}
const BOSSES: Dictionary = {"boss_veil": "VEIL", "boss_oni": "ONI", "boss_apex": "APEX"}
const SLOT_NAMES: Array[String] = ["HeadMask", "VeilCloak", "UpperGarb", "LowerSkirt", "Weapon"]
const DRAW_BUDGET: int = 24

# Godot's draw counter ignores next_pass, so count what is submitted: one draw per
# visible surface, plus one for each surface with an ink pass.
func _draws_for(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D and (node as MeshInstance3D).visible:
		var mi := node as MeshInstance3D
		for s_idx in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s_idx)
			total += 2 if mat != null and mat.next_pass != null else 1
	for child in node.get_children():
		total += _draws_for(child)
	return total

# The most expensive loadout of one model: one variant visible in each slot.
func _model_draws(file_name: String, suffixes: Array) -> int:
	var model: Node = (load("res://models/%s.glb" % file_name) as PackedScene).instantiate()
	player._apply_seinen_shader_to_glb(model)
	var chosen: Dictionary = {}
	for slot in SLOT_NAMES:
		for suffix in suffixes:
			if model.find_child("Slot_%s_%s" % [slot, suffix], true, false) != null:
				chosen["Slot_%s_" % slot] = suffix
				break
	check(chosen.size() == 5, "%s offers all 5 slots %s" % [file_name, str(chosen.values())])
	player._set_slot_visibility_recursive(model, chosen)
	var draws := _draws_for(model)
	model.free()
	return draws

func _check_fighter_draws() -> void:
	var data: Node = player.data_store
	var tuning_backup: Dictionary = data.tuning.duplicate(true)
	for tier in [0, 1, 2, 3]:
		data.tuning["quality_tier"] = tier
		player.apply_quality_tier()
		var hero_worst := 0
		var boss_worst := 0
		for file_name in HEROES:
			hero_worst = maxi(hero_worst, _model_draws(file_name, HEROES[file_name]))
		for file_name in BOSSES:
			boss_worst = maxi(boss_worst, _model_draws(file_name, [BOSSES[file_name]]))
		check(hero_worst + boss_worst <= DRAW_BUDGET, "tier %d worst duel: hero %d + boss %d draws <= %d" % [tier, hero_worst, boss_worst, DRAW_BUDGET])
		var rival: Node = scene_node.find_child("BossVeilModel", true, false)
		var live := _draws_for(player.custom_model_root) + (_draws_for(rival) if rival != null else 0)
		check(rival != null and live <= DRAW_BUDGET, "tier %d live duel on screen: %d draws, outlines on" % [tier, live])
	data.tuning = tuning_backup
	player.apply_quality_tier()

func _check_rig_behaviour() -> void:
	var data: Node = player.data_store
	var tuning_backup: Dictionary = data.tuning.duplicate(true)
	data.tuning["use_demo_fighter"] = false
	player._sync_demo_fighter()
	var head: MeshInstance3D = player.custom_model_root.find_child("Slot_HeadMask_HERO", true, false)
	var body: MeshInstance3D = player.custom_model_root.find_child("Body", true, false)
	var slot_before: String = player.slot_head
	player.slot_head = "NONE"
	player.apply_modular_clothing_slots()
	check(head != null and body != null and not head.visible and body.visible, "outfit swap hides the merged head and keeps the body")
	player.slot_head = "HERO"
	player.apply_modular_clothing_slots()
	check(head != null and head.visible, "outfit swap shows the merged head again")
	player.slot_head = slot_before
	player.apply_modular_clothing_slots()
	var skel: Skeleton3D = player.active_skeleton
	var veil_idx: int = skel.find_bone("Veil_Back")
	player.veil_bone_idx = -1
	skel.set_bone_pose_rotation(veil_idx, Quaternion.IDENTITY)
	player.velocity = Vector3(0.0, 0.0, -20.0)
	for i in range(6):
		player._update_spring_bone_jiggle(0.05)
	check(skel.get_bone_pose_rotation(veil_idx).angle_to(Quaternion.IDENTITY) > 0.05, "SpringBone veil still jiggles")
	player.velocity = Vector3.ZERO
	var spine_idx: int = skel.find_bone("Spine")
	skel.set_bone_pose_rotation(spine_idx, Quaternion.IDENTITY)
	player.stepped_time = 0.37
	player._update_ragdoll_bones(0.0)
	check(player.ragdoll_bones.size() == 5 and skel.get_bone_pose_rotation(spine_idx).angle_to(Quaternion.IDENTITY) > 0.05, "procedural ragdoll still drives 5 bones")
	data.tuning = tuning_backup
	player._sync_demo_fighter()

func _check_environment() -> void:
	var env: Environment = studio.world_env.environment
	for effect in FORBIDDEN_EFFECTS:
		check(not bool(env.get(effect)), "environment %s is off" % effect)
