extends SceneTree

# Headless gate for the anime lighting pass. Looks cannot be judged here (the
# dummy renderer draws nothing); this locks the data, wiring and key-light math.
# Triangle / bone / clip budgets stay in character_test.gd.
# Run: godot --headless --path . --script res://lighting_test.gd

const LightRig := preload("res://light_rig.gd")
const SLIDERS: Array[String] = [
	"light_cam_follow", "light_key_yaw_offset", "light_key_pitch", "light_key_smooth", "light_backlit_boost",
	"npr_shadow_floor", "npr_band_softness", "npr_terminator_width", "npr_rim_width", "npr_rim_strength",
	"npr_mid_tone", "npr_rim_flat_guard", "npr_hair_ring_width", "npr_hair_ring_strength", "npr_hair_ring_pos", "ref_saturation", "ref_shadow_flat", "ref_shadow_tone", "ref_shadow_blue", "ref_arena_bright", "ref_shaft_strength", "ref_fold_strength", "ref_fold_thr", "strive_threshold", "strive_bias_strength", "npr_outline_px", "npr_outline_min_px", "npr_outline_max_px", "npr_outline_tint",
]
const BOOLS: Array[String] = ["npr_terminator_enabled"]
const FxRig := preload("res://fx_rig.gd")
const ArenaCelScript := preload("res://arena_cel.gd")
const FX_SLIDERS: Array[String] = [
	"fx_max_screen", "fx_step_fps", "fx_speed_strength", "fx_speed_line_ms", "fx_speed_flash_s", "fx_speed_width", "fx_speed_margin", "fx_puff_scale", "fx_hit_shards", "fx_onebit_heavy_f", "fx_onebit_parry_f", "fx_hud_shards", "hud_atk_ring_px", "c1_occlude", "c1_occlude_radius", "c1_occlude_max",
	"fx_blood_level", "fx_blood_pool_s", "fx_dome_max_scale", "fx_flame_aura_width", "fx_word_floor_px", "fx_sparkle", "fx_lens_clear_m", "fpp_sleeve_cap_m", "fpp_outline_taper_m", "fpp_outline_taper_min",
	"fx_slam_speed", "fx_slam_hold", "fx_slam_crack_s", "fx_slam_crack_size", "fx_slam_chunks",
	"fx_light_strength", "fx_light_radius", "fx_light_attack_ms", "fx_light_decay_ms",
	"fx_hit_flash_strength", "fx_blob_shadow_alpha", "fx_blob_shadow_size",
]
const FX_BOOLS: Array[String] = ["fx_lights_enabled", "fx_hit_flash_enabled", "fx_blob_shadow_enabled"]
const GLOBALS: Array[String] = [
	"anime_key_dir", "anime_key_color", "anime_shadow_tint", "anime_rim_color",
	"anime_terminator_color", "anime_backlit", "npr_band", "npr_rim", "npr_cel", "npr_ref", "npr_ref2", "npr_strive", "npr_outline",
	"fx_light0_pos", "fx_light0_col", "fx_light1_pos", "fx_light1_col",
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
			var dev: Node = scene_node.get_node("DevStudio")
			var misfiled: Array = []
			for key in player.data_store.TUNING_SPEC.keys() + player.data_store.TUNING_BOOLS.keys():
				if (str(key).begins_with("light_") or str(key).begins_with("npr_") or str(key).begins_with("fx_")) and dev.tuning_section_of(str(key)) != 2:
					misfiled.append(key)
			check(misfiled.is_empty(), "lighting knobs sit under SHADERS & ANIME LOOK %s" % str(misfiled))
			_check_wiring()
			_check_key_math()
			_check_tiers()
			_check_fighter_draws()
			_check_rig_behaviour()
			_check_fx_rig()
			_check_strive()
			_check_strive_part2()
			_check_damage_flash_paths()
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
	for key in FX_SLIDERS:
		var fx_ok: bool = CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key)
		if fx_ok:
			var fx_spec: Array = CombatData.TUNING_SPEC[key]
			var fx_value: float = float(CombatData.TUNING_DEFAULTS[key])
			fx_ok = fx_spec[0] < fx_spec[1] and fx_spec[2] > 0.0 and fx_value >= fx_spec[0] and fx_value <= fx_spec[1]
		check(fx_ok, "slider %s exists with an in-range default" % key)
	for key in FX_BOOLS:
		check(CombatData.TUNING_BOOLS.has(key) and CombatData.TUNING_DEFAULTS.get(key) is bool, "toggle %s exists" % key)
	for key in CombatData.TUNING_SPEC.keys():
		if str(key).begins_with("fx_"):
			check(key in FX_SLIDERS, "slider %s is covered by this test" % key)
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
	data.tuning["fx_light_strength"] = 1.45
	data.tuning["fx_blob_shadow_enabled"] = false
	check(data.save_to_disk(player), "lighting values save")
	data.reset_tuning()
	data.load_from_disk(player)
	check(is_equal_approx(data.tuning_get("light_cam_follow"), 0.35) and is_equal_approx(data.tuning_get("npr_outline_px"), 3.25) and not data.tuning_bool("npr_terminator_enabled", true), "lighting values load back")
	check(is_equal_approx(data.tuning_get("fx_light_strength"), 1.45) and not data.tuning_bool("fx_blob_shadow_enabled", true), "fx values load back")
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
	# Schema 6 (A1/D look): old look defaults move, a user's own values stay.
	var m6: Dictionary = CombatData.migrate_profile({"schema_version": 5, "tuning": {"fighter_model": 0.0, "npr_rim_width": 0.5, "npr_outline_px": 2.0, "vrm_hair_rim": 3.0}})
	var t6: Dictionary = m6["tuning"]
	check(is_equal_approx(float(t6["fighter_model"]), 1.0) and is_equal_approx(float(t6["npr_outline_px"]), 1.4), "schema 6: look values on the old default move to the A1/D defaults")
	check(is_equal_approx(float(t6["npr_rim_width"]), 0.5) and is_equal_approx(float(t6["vrm_hair_rim"]), 3.0), "schema 6: values the user changed are kept")
	check(is_equal_approx(float(CombatData.migrate_profile({"schema_version": 6, "tuning": {"fighter_model": 0.0}})["tuning"]["fighter_model"]), 0.0), "a schema 6 save that chose the procedural fighter stays")
	var LL: Script = load("res://look_library.gd")
	LL.use_scratch_dir()
	LL._write("%s/ink_cathedral.json" % LL.user_dir, {"light_cam_follow": 0.7, "sun_azimuth": 80, "npr_outline_px": 3.0})
	LL._migrated = false
	LL._cache.clear()
	var migrated_look: Dictionary = LL.load_look("ink_cathedral")
	check(is_zero_approx(float(migrated_look["light_cam_follow"])) and is_equal_approx(float(migrated_look["sun_azimuth"]), 80.0) and is_equal_approx(float(migrated_look["npr_outline_px"]), 3.0), "look version 2: an untouched old value takes the new shipped one, user edits stay")
	check(not LL.names().has("_look_version"), "the look version marker is not a look")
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
			if not (file_name.ends_with(".gd") or file_name.ends_with(".gdshader")) or file_name == "lighting_test.gd" or file_name in ["target_scene.gdshader", "target_finish.gdshader", "target_dash.gdshader"]: # the TARGET tier only (target_test.gd)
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
	check(player.anime_mat.next_pass != null, "LOW keeps the ink pass on fighters (low_fighter_ink, 2026-12-22)")
	data.tuning["low_fighter_ink"] = false
	player.apply_quality_tier()
	check(player.anime_mat.next_pass == null, "LOW drops the fighter ink when low_fighter_ink is off")
	data.tuning["low_fighter_ink"] = true
	player.apply_quality_tier()
	check(ArenaCelScript.material(0).next_pass == null, "LOW has no ink hull on the arena")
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
	data.tuning["fighter_model"] = 0.0 # the rig checks are about the procedural fighter (VRM has gates [18] and [19])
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

# Block 1 fix: EVERY damage source must flash its victim. The player side funnels
# through take_damage(), the rival side through apply_damage() -> _dent_rival().
# Behaviour is tested live; a source scan fails if any new HP write appears in a
# function that never reaches a flash, so a future damage path cannot skip it.
func _check_damage_flash_paths() -> void:
	var rig: Node = player.fx_rig
	var data: Node = player.data_store
	var tuning_backup: Dictionary = data.tuning.duplicate(true)
	data.tuning["fx_hit_flash_enabled"] = true
	data.tuning["trick_director"] = false # every path for itself; whose turn it is belongs to hits_test.gd
	data.tuning["immortal_mode"] = false
	player.revive(player.global_position)
	for event_id in ["light_hit", "heavy_hit"]:
		check(FxRig.flash_wanted(str(CombatData.get_feel_event(event_id).get("flash_kind", "none"))), "%s has a flash_kind, so the flash can fire" % event_id)
	rig.clear_flashes()
	var lethal: bool = player.take_damage(10.0)
	check(not lethal and rig.active_flash_count() > 0, "default take_damage flashes the player")
	rig.clear_flashes()
	player.take_damage(10.0, "heavy_hit")
	check(rig.active_flash_count() > 0, "take_damage with an explicit event flashes the player")
	rig.clear_flashes()
	data.tuning["immortal_mode"] = true
	player.take_damage(10.0)
	check(rig.active_flash_count() > 0, "the immortal sandbox still flashes on a hit")
	data.tuning["immortal_mode"] = false
	rig.clear_flashes()
	player.take_damage(0.0)
	check(rig.active_flash_count() == 0, "a zero-damage call does not flash")
	player.hp = 1.0
	lethal = player.take_damage(50.0)
	check(lethal and rig.active_flash_count() > 0, "a killing blow flashes the player")
	player.revive(player.global_position)
	rig.clear_flashes()
	data.tuning = tuning_backup
	# Source scan: every function that writes HP must reach a flash call.
	var hp_site := RegEx.create_from_string("(\\bhp\\s*(-=|=\\s*maxf\\([^,]+,\\s*hp\\s*-)|\\[\"hp\"\\]\\s*(-=|=\\s*maxf\\([^,]+,\\s*[^)]*\\[\"hp\"\\]\\s*-))")
	var sites := 0
	var unflashed: Array = []
	for file_name in DirAccess.get_files_at("res://"):
		if not file_name.ends_with(".gd") or file_name.ends_with("_test.gd"):
			continue
		var fn_name := ""
		var body := ""
		var lines: PackedStringArray = FileAccess.get_file_as_string("res://" + file_name).split("\n")
		lines.append("func __end__")
		for line in lines:
			if line.begins_with("func ") or line.begins_with("static func "):
				if fn_name != "" and hp_site.search(body) != null:
					sites += 1
					if body.find("fx_hit_flash(") == -1 and body.find("_dent_rival(") == -1:
						unflashed.append(file_name + ":" + fn_name)
				fn_name = line.get_slice("(", 0).get_slice("func ", 1)
				body = ""
			body += line + "\n"
	check(sites >= 2, "damage-path scan found the player and rival HP writes (%d)" % sites)
	check(unflashed.is_empty(), "every HP-writing function reaches a hit flash %s" % str(unflashed))
	var dent_src: String = FileAccess.get_file_as_string("res://gesture_combat.gd")
	var dent_body: String = dent_src.substr(dent_src.find("func _dent_rival("), 900)
	check(dent_body.count("fx_hit_flash(") >= 2, "_dent_rival flashes on both its model paths")

# Block 0: fake VFX lights, hit flash, blob shadows. Looks cannot be judged on the
# dummy renderer, so this locks the envelope math, slot rules, uniforms and pools.
func _check_fx_rig() -> void:
	var data: Node = player.data_store
	var rig: Node = player.fx_rig
	check(rig != null and is_instance_valid(rig), "fx rig is created by the player")
	if rig == null:
		return
	var tuning_backup: Dictionary = data.tuning.duplicate(true)
	# Envelope: continuous, bounded, ends at zero, and an interrupted pulse does not dip.
	check(is_zero_approx(FxRig.level_at(0.0, 0.0, 1.0, 0.06, 0.06, 0.4)), "light envelope starts at its start level")
	check(is_equal_approx(FxRig.level_at(0.06, 0.0, 1.0, 0.06, 0.06, 0.4), 1.0), "light envelope reaches its peak after the attack")
	check(is_equal_approx(FxRig.level_at(0.09, 0.0, 1.0, 0.06, 0.06, 0.4), 1.0), "light envelope holds the peak")
	check(is_zero_approx(FxRig.level_at(0.52, 0.0, 1.0, 0.06, 0.06, 0.4)), "light envelope ends at zero")
	var worst_step: float = 0.0
	var prev: float = FxRig.level_at(0.0, 0.3, 1.0, 0.06, 0.06, 0.4)
	var monotone_decay: bool = true
	var last_decay: float = 2.0
	for i in range(1, 600):
		var age: float = float(i) * 0.001
		var v: float = FxRig.level_at(age, 0.3, 1.0, 0.06, 0.06, 0.4)
		worst_step = maxf(worst_step, absf(v - prev))
		if age > 0.12:
			monotone_decay = monotone_decay and v <= last_decay + 1e-6
			last_decay = v
		prev = v
	check(worst_step < 0.06, "light envelope never pops (largest 1 ms step %.3f)" % worst_step)
	check(monotone_decay, "light envelope only falls after the hold")
	check(FxRig.light_count_for_tier(0) == 1 and FxRig.light_count_for_tier(1) == 2 and FxRig.light_count_for_tier(3) == 2, "LOW uses 1 light, MID and up use 2")
	# Slots obey the tier.
	data.tuning["quality_tier"] = 0
	data.tuning["fx_lights_enabled"] = true
	rig.tick_lights(10.0)
	var first: int = rig.pulse(Vector3(1, 1, 1), Color.WHITE, 1.0, 0.05)
	var weaker: int = rig.pulse(Vector3(2, 1, 1), Color.RED, 0.2, 0.05)
	check(first == 0 and weaker == -1 and rig.live_light_count() == 1, "LOW holds one light and drops a weak pulse")
	var stronger: int = rig.pulse(Vector3(3, 1, 1), Color.GOLD, 2.5, 0.05)
	check(stronger == 0 and rig.live_light_count() == 1, "LOW lets a stronger pulse take the only slot")
	rig.tick_lights(10.0)
	check(rig.live_light_count() == 0, "pulses end on their own")
	data.tuning["quality_tier"] = 2
	var a: int = rig.pulse(Vector3(1, 1, 1), Color.WHITE, 1.0, 0.05)
	var b: int = rig.pulse(Vector3(2, 1, 1), Color.GOLD, 0.8, 0.05)
	check(a == 0 and b == 1 and rig.live_light_count() == 2, "MID and up hold two lights")
	rig.tick_lights(0.2)
	var col0: Vector4 = rig.pushed_col[0]
	var col1: Vector4 = rig.pushed_col[1]
	check(col0.w > 0.0 and col1.w > 0.0, "live lights reach the global uniforms")
	rig.tick_lights(10.0)
	col0 = rig.pushed_col[0]
	check(is_zero_approx(col0.w), "a finished light clears its uniform")
	data.tuning["fx_lights_enabled"] = false
	check(rig.pulse(Vector3.ZERO, Color.WHITE, 1.0, 0.05) == -1, "the fake lights toggle turns pulses off")
	data.tuning["fx_lights_enabled"] = true
	# Hit flash: flat colour by flash_kind, 2-3 frames, then fully cleared.
	var model: Node3D = player.custom_model_root
	var kids_before: int = rig.get_child_count()
	check(model != null and rig.flash(model, "white", 2), "a white hit flashes the fighter")
	check(rig.active_flash_count() == 1, "one flash is tracked")
	var probe: MeshInstance3D = null
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		probe = mi
		break
	var flashed: Variant = probe.get_instance_shader_parameter("hit_flash") if probe != null else null
	check(flashed is Vector4 and (flashed as Vector4).w > 0.0, "the flash reaches the mesh instance uniform")
	rig.tick_flashes(0.2)
	flashed = probe.get_instance_shader_parameter("hit_flash") if probe != null else null
	check(rig.active_flash_count() == 0 and flashed is Vector4 and is_zero_approx((flashed as Vector4).w), "the flash clears itself")
	check(not rig.flash(model, "none", 2), "flash_kind none does not flash")
	check(FxRig.flash_color("red_white").is_equal_approx(FxRig.CRIMSON) and FxRig.flash_color("white").is_equal_approx(FxRig.BONE_WHITE), "flash colour follows flash_kind")
	check(FxRig.flash_frames(1) == 2 and FxRig.flash_frames(4) == 3 and FxRig.flash_frames(2) == 2, "flash lasts 2-3 frames")
	data.tuning["fx_hit_flash_enabled"] = false
	check(not rig.flash(model, "white", 2), "the hit flash toggle turns flashes off")
	data.tuning["fx_hit_flash_enabled"] = true
	# Blob shadow.
	var near: Vector2 = FxRig.blob_shape(0.0)
	var high: Vector2 = FxRig.blob_shape(3.0)
	check(is_equal_approx(near.x, 1.0) and is_equal_approx(near.y, 1.0) and high.x < near.x and high.y < near.y, "blob shadow shrinks and fades with height")
	rig.tick_blobs()
	check(rig.blobs.size() == FxRig.BLOB_POOL and rig.blobs[0].visible, "the player's blob shadow shows on the ground")
	player.ragdoll_timer = 1.0
	rig.tick_blobs()
	check(not rig.blobs[0].visible, "the blob shadow hides during ragdoll")
	player.ragdoll_timer = 0.0
	player.is_defeated = true
	rig.tick_blobs()
	check(not rig.blobs[0].visible, "the blob shadow hides on KO")
	player.is_defeated = false
	var ink_was: bool = data.tuning_bool("ink_v2", false)
	data.tuning["ink_v2"] = true
	rig.tick_blobs()
	var away: Vector3 = rig.blobs[0].global_basis.z
	check((rig.blobs[0].get_instance_shader_parameter("figure") as Vector2).x > 0.0 and away.dot(FxRig.LightRig.key_now) < 0.0, "Ink v2: a drawn figure falls away from the light")
	data.tuning["ink_v2"] = false
	rig.tick_blobs()
	check((rig.blobs[0].get_instance_shader_parameter("figure") as Vector2) == Vector2.ZERO, "Current look: the ellipse as before")
	data.tuning["ink_v2"] = ink_was
	data.tuning["fx_blob_shadow_enabled"] = false
	rig.tick_blobs()
	check(not rig.blobs[0].visible, "the blob shadow toggle hides it")
	data.tuning["fx_blob_shadow_enabled"] = true
	# Pools: nothing is allocated per effect.
	for i in range(60):
		rig.pulse(Vector3(i, 1, 0), Color.WHITE, 1.0, 0.02)
		rig.flash(model, "red_white", 3)
		rig.tick_lights(0.016)
		rig.tick_flashes(0.016)
		rig.tick_blobs()
	check(rig.get_child_count() == kids_before and rig.blobs.size() == FxRig.BLOB_POOL, "60 effects add no nodes (pooled)")
	rig.tick_lights(10.0)
	rig.tick_flashes(10.0)
	# Shader wiring, and no screen or depth reads.
	var code: String = player.anime_mat.shader.code
	check("fx_lights_total" in code and "hit_flash" in code, "the cel shader reads the fake lights and the hit flash")
	var screen_free: bool = true
	for banned in ["hint_screen_texture", "hint_depth_texture", "SCREEN_TEXTURE", "DEPTH_TEXTURE", "hint_normal_roughness_texture"]:
		screen_free = screen_free and not (banned in code) and not (banned in FxRig.BLOB_SHADER) and not (banned in FxRig.LIGHT_GLSL)
	check(screen_free, "fx shaders read no screen, depth or normal textures")
	data.tuning = tuning_backup

func _check_environment() -> void:
	var env: Environment = studio.world_env.environment
	for effect in FORBIDDEN_EFFECTS:
		check(not bool(env.get(effect)), "environment %s is off" % effect)

# A3 Strive method: per-fighter key, threshold + bias cel, impact pose rate, no self shadows.
func _check_strive() -> void:
	var FL: Script = load("res://fighter_light.gd")
	var key: Vector3 = Vector3(0.45, 0.64, 0.62).normalized()
	check(FL.offset_key(key, 0.0, 0.0).is_equal_approx(key), "fighter key with no offset is the arena key")
	var yawed: Vector3 = FL.offset_key(key, 90.0, 0.0)
	check(is_equal_approx(yawed.y, key.y) and is_equal_approx(yawed.length(), 1.0) and absf(Vector2(yawed.x, yawed.z).angle_to(Vector2(key.x, key.z))) > 1.5, "a 90 degree yaw swings the key round, keeps its height")
	check(FL.offset_key(key, 0.0, 30.0).y > key.y, "a positive pitch raises the key")
	check(is_zero_approx(FL.shot_weight(0.0, 1.0)) and is_equal_approx(FL.shot_weight(0.5, 1.0), 1.0) and is_zero_approx(FL.shot_weight(1.0, 1.0)), "a key shot peaks mid-way and ends at zero")
	var data: Node = player.data_store
	var yaw_backup: float = data.tuning_get("fighter_key_yaw", 0.0)
	data.tuning["fighter_key_yaw"] = 90.0
	player.light_rig._primed = false
	player.light_rig.tick(1.0)
	var pk: Vector3 = player.light_rig.fighter_keys["player"]
	check(not pk.is_equal_approx(player.light_rig.key_dir) and pk.is_equal_approx(FL.offset_key(player.light_rig.key_dir, 90.0, 0.0)), "the rig publishes a per-fighter key from the yaw slider")
	var pushed: bool = false
	var shadows_off: bool = true
	var nodes: Array = [player.visual_root]
	var combat: Node = player.get("combat")
	if combat != null:
		for t in combat.target_stats.keys():
			nodes.append(t)
	for root_node in nodes:
		for mi in FL.mesh_nodes(root_node):
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadows_off = false
	for mi in FL.mesh_nodes(player.visual_root):
		var v: Variant = mi.get_instance_shader_parameter("fighter_key")
		if v is Vector4 and (v as Vector4).w > 0.5:
			pushed = true
	check(pushed, "fighter meshes carry the fighter_key instance uniform")
	check(shadows_off, "no fighter mesh (player or rival) casts a shadow: self-shadows off")
	data.tuning["fighter_key_yaw"] = yaw_backup
	data.tuning["fighter_key_enabled"] = false
	player.light_rig._primed = false
	player.light_rig.tick(1.0)
	for mi in FL.mesh_nodes(player.visual_root):
		var v2: Variant = mi.get_instance_shader_parameter("fighter_key")
		if v2 is Vector4:
			check((v2 as Vector4).w < 0.5, "per-fighter key off falls back to the arena key")
			break
	data.tuning["fighter_key_enabled"] = true
	var shader: String = FileAccess.get_file_as_string("res://character_body_3d.gd")
	check(shader.contains("instance uniform vec4 fighter_key") and shader.contains("npr_strive.x + (0.5 - bias_map) * npr_strive.y"), "the cel reads the fighter key and threshold + (bias - 0.5) * strength")
	check(player.anime_impact_rate() >= player.anime_step_rate() and player.anime_step_rate() == 12.0, "impacts hold poses no longer than ordinary motion (12 fps base)")
	check(is_equal_approx(float(player.light_rig.strive_params.x), 0.08), "strive threshold defaults to 0.08")

# A3 part 2: tone ramp, MatCap, ink pushback, pendulum timing, tonemap.
func _check_strive_part2() -> void:
	var RL: Script = load("res://ramp_library.gd")
	var PT: Script = load("res://pendulum_timing.gd")
	var rows0: PackedFloat32Array = RL.default_rows(0, 1)
	var rows1: PackedFloat32Array = RL.default_rows(1, 1)
	var monotonic: bool = true
	for s in range(3):
		for t in range(4):
			var r: PackedFloat32Array = RL.default_rows(s, t)
			for i in range(1, r.size()):
				if r[i] < r[i - 1]:
					monotonic = false
	check(monotonic and rows0.size() == RL.ROWS, "every tone ramp rises with the light")
	check(is_zero_approx(RL.sample(rows0, 0.4)) and is_equal_approx(RL.sample(rows0, 0.6), 1.0), "the standard ramp's edge sits at half-Lambert 0.5")
	check(is_zero_approx(RL.sample(rows1, 0.55)) and is_equal_approx(RL.sample(rows1, 0.7), 1.0), "the phase 2 ramp grows the shadow (edge later)")
	var img: Image = RL.build_ramp_image()
	check(img.get_width() == 4 and img.get_height() == RL.ROWS * 3, "the ramp atlas is 4 x %d" % (RL.ROWS * 3))
	check(RL.type_of_kind(8) == 0 and RL.type_of_kind(7) == 2 and RL.type_of_kind(1) == 3 and RL.type_of_kind(0) == 1, "palette kinds map to skin / cloth / hair / armour ramps")
	var shader: String = FileAccess.get_file_as_string("res://character_body_3d.gd")
	check(shader.contains("uniform sampler2D tone_ramp : filter_nearest") and shader.contains("dot(n, l) - cut") and shader.contains("matcap_tex") and shader.contains("uniform float ink_push"), "cel shader: nearest tone ramp on half-Lambert, MatCap, ink pushback")
	# Pendulum: the clip's length is unchanged (mean speed 1), anticipation is slow, the burst is fast.
	var mean: float = 0.0
	for i in range(100):
		mean += PT.speed_at((float(i) + 0.5) / 100.0, 0.5, 0.42, 0.12, 0.8) / 100.0
	check(absf(mean - 1.0) < 0.03, "pendulum timing keeps the clip length (mean speed %.3f)" % mean)
	check(PT.speed_at(0.1, 0.5, 0.42, 0.12, 0.8) < 0.8 and PT.speed_at(0.5, 0.5, 0.42, 0.12, 0.8) > 1.4, "slow anticipation, fast burst")
	check(is_zero_approx(PT.pose_at(0.0, 0.5, 0.42, 0.12, 0.8)) and is_equal_approx(PT.pose_at(1.0, 0.5, 0.42, 0.12, 0.8), 1.0), "pendulum pose starts at 0 and ends at 1")
	check(PT.is_attack_clip("punch_light") and PT.is_attack_clip("fpp_punch_cross") and not PT.is_attack_clip("idle") and not PT.is_attack_clip("run_stride"), "only attack clips are retimed")
	# Tonemap report: the world environment's mode and whether fighters ignore ambient and sky.
	var env: Environment = (scene_node.get_node("WorldEnvironment") as WorldEnvironment).environment if scene_node.get_node_or_null("WorldEnvironment") != null else null
	if env != null:
		print("  tonemap_mode = %d (0 linear, 1 reinhard, 2 filmic, 3 aces, 4 agx)" % env.tonemap_mode)
	check(shader.contains("render_mode unshaded;"), "fighter shaders are unshaded: ambient and sky never reach them")
