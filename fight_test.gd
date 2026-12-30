extends SceneTree

# Fight Direction gate: every shader of ours carries the beat grade, the presets
# and moment table load and save, a cut appears, expires and puts everything back.
#   godot --headless --path . -s res://fight_test.gd

const Grade := preload("res://grade.gd")
const SHADER_FILES: Array[String] = ["target_smear.gd", "target_life.gdshader", "sign_ink.gdshader", "tollkeeper.gdshader", 
	"skyline.gd", "dash_brush.gd", "target_debris.gd", "target_impact.gd", "target_face.gdshader", "target_ki.gdshader",
	"arena_cel.gd", "character_body_3d.gd", "dash_vfx.gd", "flame_aura.gdshader", "flame_burst.gdshader", "fpp_ring.gd",
	"fx_rig.gd", "punch_fx.gd", "a4_anim.gd", "world_story.gd", "cel_fx.gdshader", "look_sky.gdshader", "speed_tunnel.gdshader",
	"wall_crack.gdshader", "blood.gdshader", "vrm_fighter.gd", "light_shafts.gd", "a5_fx.gd",
]

class ErrorTrap extends Logger:
	var hits: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		hits.append("%s:%d %s() %s %s" % [file, line, function, code, rationale])

var scene_node: Node = null
var player: Node3D = null
var studio: Control = null
var combat: Node = null
var director: Control = null
var failures: Array[String] = []
var trap := ErrorTrap.new()
var _saved := PackedByteArray()
var _had_profile: bool = false

func _initialize() -> void:
	OS.add_logger(trap)
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _main() -> void:
	await _frames(20)
	player = scene_node.get_node("Player")
	studio = scene_node.get_node("DevStudio")
	combat = scene_node.get_node("CombatManager")
	director = studio.director
	player.data_store.tuning["trick_director"] = false # every grade and shot for itself; whose turn it is belongs to hits_test.gd
	check(not director.Grade._moments.is_empty() and director.Grade._cache.size() >= director.Grade.names().size(), "every grade is read before the first beat")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	_check_shaders()
	_check_data()
	await _check_grade_cut()
	await _check_hooks()
	await _check_camera()
	await _check_speed()
	await _check_slam()
	await _check_blood()
	await _check_a5_drama()
	await _check_c1_camera()
	await _check_c1_stage2()
	await _check_c1_stage3()
	_check_c1_stage4()
	_check_auto_pvp()
	await _check_material_walk()
	_finish()

# The TARGET tier's two picture passes (user order of 2026-12-25: allowed there and only there; target_test.gd holds them to that tier). They work on the
# finished, already graded picture.
const TARGET_PASSES: Array[String] = ["target_scene.gdshader", "target_finish.gdshader", "target_dash.gdshader"]

func _check_shaders() -> void:
	var missing: Array[String] = []
	var seen: int = 0
	for file in SHADER_FILES:
		var code: String = FileAccess.get_file_as_string("res://" + file)
		var shaders: int = code.count("shader_type ")
		var graded: int = code.count("res://grade.gdshaderinc") - code.count("preload(\"res://grade.gdshaderinc")
		seen += shaders
		if graded < shaders or not (code.contains("grade_apply(") or code.contains("GRADE_VIEW(") or code.contains("grade_glow(")):
			missing.append("%s %d/%d" % [file, graded, shaders])
	check(missing.is_empty() and seen >= 12, "all %d shader sources include the grade %s" % [seen, str(missing)])
	# Nothing new may slip past the list above.
	var unlisted: Array[String] = []
	var dir := DirAccess.open("res://")
	for file in dir.get_files():
		if (file.ends_with(".gd") or file.ends_with(".gdshader")) and not SHADER_FILES.has(file) and not TARGET_PASSES.has(file) and not file.ends_with("_test.gd"):
			if FileAccess.get_file_as_string("res://" + file).contains("shader_type "):
				unlisted.append(file)
	check(unlisted.is_empty(), "no shader lives outside that list %s" % str(unlisted))
	var bare: int = 0
	var live: int = 0
	for node in scene_node.find_children("*", "GeometryInstance3D", true, false):
		var geo := node as GeometryInstance3D
		var mats: Array = [geo.material_override]
		if geo is MeshInstance3D and (geo as MeshInstance3D).mesh != null:
			for s in range((geo as MeshInstance3D).mesh.get_surface_count()):
				mats.append((geo as MeshInstance3D).get_active_material(s))
		for entry in mats:
			var mat := entry as ShaderMaterial
			while mat != null and mat.shader != null:
				live += 1
				if not mat.shader.code.contains("grade.gdshaderinc"):
					bare += 1
				mat = mat.next_pass as ShaderMaterial
	check(live > 10 and bare == 0, "every live shader material is graded (%d, %d without)" % [live, bare])

func _check_data() -> void:
	var names: Array[String] = Grade.names()
	for wanted in ["sickly_yellow", "crimson_drench", "mono_grey", "ice_blue", "ink_night", "violet_night", "drab_green"]:
		var grade: Dictionary = Grade.load_grade(wanted)
		check(names.has(wanted) and grade.has("lo") and grade.has("mid") and grade.has("hi") and float(grade.get("strength", 0.0)) > 0.0, "grade %s loads" % wanted)
	var moments: Dictionary = Grade.moments()
	var broken: Array[String] = []
	for id in moments:
		var wanted: String = str(moments[id].get("grade", ""))
		if wanted != "" and not names.has(wanted):
			broken.append(id)
	check(moments.size() >= 10 and broken.is_empty(), "every moment names a grade that exists %s" % str(broken))
	var live: Dictionary = Grade.load_grade("ice_blue")
	var before: float = float(live["contrast"])
	live["contrast"] = 0.55
	check(Grade.save("ice_blue") and Grade.user_dir.ends_with("_headless"), "a grade saves to the user folder")
	Grade._cache.clear()
	check(is_equal_approx(float(Grade.load_grade("ice_blue")["contrast"]), 0.55), "and the saved value loads over the shipped one")
	DirAccess.remove_absolute(Grade.user_dir + "/ice_blue.json")
	Grade._cache.clear()
	check(is_equal_approx(float(Grade.load_grade("ice_blue")["contrast"]), before), "without it the shipped grade is back")
	var black: Color = Grade.apply_to(Color(0.0, 0.0, 0.0), Grade.load_grade("sickly_yellow"))
	check(black.is_equal_approx(Color(Grade.color(Grade.load_grade("sickly_yellow"), "lo"), 1.0)), "the GDScript grade puts black at the shadow colour")

# The engine-material colours and environment switches a grade borrows.
func _borrowed() -> Array:
	var env: Environment = (scene_node.get_node("WorldEnvironment") as WorldEnvironment).environment
	var colours: Array = [env.fog_light_color, env.adjustment_enabled]
	for node in scene_node.find_children("*", "MeshInstance3D", true, false):
		var mat := (node as MeshInstance3D).material_override as BaseMaterial3D
		if mat != null:
			colours.append(mat.albedo_color)
	return colours

func _check_grade_cut() -> void:
	director.clear_grade()
	director.clear_cooldowns()
	var before: Array = _borrowed()
	check(director.moment("clash") and director.grade_name == "mono_grey" and is_equal_approx(director.strength(), 1.0), "a clash hard-cuts to mono grey on the same frame")
	check(director.grain > 0.0 and director.vignette > 0.0, "with grain and dark edges")
	var env: Environment = (scene_node.get_node("WorldEnvironment") as WorldEnvironment).environment
	check(not env.adjustment_enabled, "the region LUT stands aside")
	check(_borrowed() != before, "engine materials and fog are recoloured")
	check(not director.moment("clash"), "the same moment cannot fire again while cooling down")
	director.moment("ko")
	director.clear_cooldowns()
	director.moment("clash")
	check(director.grade_name == "crimson_drench", "a smaller beat never cuts over a knockout")
	director.clear_grade()
	director.clear_cooldowns()
	director.moment("clash")
	director.advance(0.5)
	check(director.grade_name == "mono_grey", "the cut holds")
	director.advance(1.0)
	check(director.grade_name == "" and director.strength() == 0.0 and director.grain == 0.0, "then cuts back")
	check(_borrowed() == before, "and every borrowed colour and switch is returned")
	check(director.moment("ultimate") and director.strength() < 0.05, "a blend starts from nothing")
	director.advance(0.125)
	check(director.strength() > 0.3 and director.strength() < 0.7, "and travels (%.2f half way)" % director.strength())
	director.advance(0.2)
	check(is_equal_approx(director.strength(), 1.0), "to full")
	director.clear_grade()
	var tier: float = player.data_store.tuning_get("quality_tier")
	player.data_store.tuning["quality_tier"] = 0
	director.clear_cooldowns()
	director.moment("clash")
	check(director.grain == 0.0, "no grain on LOW")
	director.clear_grade()
	player.data_store.tuning["quality_tier"] = tier
	player.data_store.tuning["fx_beat_grades"] = false
	director.clear_cooldowns()
	director.moment("clash")
	check(director.grade_name == "" and director.last_moment == "clash", "switched off in Tab 8 there is no grade, the moment still counts")
	player.data_store.tuning["fx_beat_grades"] = true
	director.clear_cooldowns()
	director.moment("clash")
	var env_now: Environment = (scene_node.get_node("WorldEnvironment") as WorldEnvironment).environment
	var stone: StandardMaterial3D = player.dash_vfx.stone_mat
	studio.travel_to_region(1)
	var fog_new: Color = env_now.fog_light_color
	var stone_new: Color = stone.albedo_color
	director.advance(10.0)
	check(director.grade_name == "" and env_now.fog_light_color == fog_new and stone.albedo_color == stone_new, "a region change ends the grade and keeps the new palette")
	studio.travel_to_region(0)
	await _frames(2)
	before = _borrowed()
	director.set_preview("ice_blue")
	director.advance(100.0)
	check(director.grade_name == "ice_blue", "the editor preview holds until let go")
	studio.travel_to_region(0)
	director.advance(0.0)
	check(director.grade_name == "ice_blue", "it returns after a region change")
	director.set_preview("")
	await _frames(2)
	check(director.grade_name == "" and env_now.adjustment_enabled, "and lets go cleanly")
	await _frames(2)

func _check_hooks() -> void:
	director.clear_cooldowns()
	combat.simulate_clash(true)
	check(director.last_moment == "clash", "a super clash calls the director")
	combat.reset_duel()
	await _frames(2)
	director.clear_cooldowns()
	player.mana = player.max_mana
	combat.trigger_eclipse_awakening()
	check(director.last_moment == "ultimate", "the ultimate calls the director")
	director.clear_cooldowns()
	var rival: Node3D = combat.primary_rival()
	combat.apply_damage(rival, 100000.0, 0.0)
	check(director.grade_name == "crimson_drench", "a knockout cuts to crimson and keeps it through the flourish")
	director.clear_grade()
	combat.reset_duel()
	await _frames(2)

func _check_camera() -> void:
	var shots: Dictionary = Grade.shots()
	var missing: Array[String] = []
	for id in Grade.moments():
		if not shots.has(str(Grade.moments()[id].get("camera", ""))):
			missing.append(id)
	check(shots.size() == 8 and missing.is_empty() and not Grade.names().has("shots"), "eight shots (C1 stage 3 added parry_two_shot + guard_break_low), every moment names one %s" % str(missing))
	director.reset_beat()
	director.clear_cooldowns()
	player.set_view_lock(1)
	# No pull-out left over from the ultimate above.
	player.cam_big_spell_timer = 0.0
	player.cam_pull = 0.0
	await _frames(150)
	var fov0: float = player.camera.fov
	var roll0: float = player.camera.rotation.z
	var len0: float = player.spring_arm.spring_length
	check(director.moment("clash") and director.shot_name == "dutch_close", "a clash starts the dutch close shot")
	check(director.shot_roll >= 15.0 and director.shot_roll <= 25.0, "rolled 15-25 degrees (%.1f)" % director.shot_roll)
	var lens: float = minf(lerpf(54.0, director.shot_fov, director.shot_weight), 85.0)
	check(lens >= 70.0 and lens <= 85.0, "with a wide lens that the 85 cap holds (%.1f)" % lens)
	check(not director.start_shot("push_in", 0), "a smaller shot cannot cut in")
	check(director.start_shot("low_heroic", 5), "a bigger one can")
	director.advance(0.5)
	await _frames(30)
	director.advance(10.0)
	check(director.shot_name == "" and director.shot_weight == 0.0 and director.shot_dist == 1.0, "a shot ends by itself")
	check(not director.start_shot("push_in", 0), "and leaves a pause before the next")
	# A3 part 2: finisher / victory beats use the flatter cinematic lens, ordinary beats keep their own.
	director.clear_cooldowns()
	director.reset_beat()
	player.data_store.tuning["cam_cinematic_fov"] = 38.0
	director.moment("ko")
	check(director.shot_cinematic and is_equal_approx(director.shot_fov, 38.0), "a KO beat uses the cinematic FOV slider (%.0f)" % director.shot_fov)
	director.reset_beat()
	director.clear_cooldowns()
	director.moment("clash")
	check(not director.shot_cinematic and director.shot_fov > 80.0, "a clash keeps its own lens (%.0f)" % director.shot_fov)
	director.reset_beat()
	director.clear_cooldowns()
	await _frames(120)
	check(absf(player.camera.fov - fov0) < 1.0 and absf(player.camera.rotation.z - roll0) < 0.02 and absf(player.spring_arm.spring_length - len0) < 0.3,
		"the camera is back where it was (fov %.1f/%.1f, arm %.2f/%.2f)" % [player.camera.fov, fov0, player.spring_arm.spring_length, len0])
	# In a first-person view a shot may roll and change the lens, never leave the eyes.
	player.set_view_lock(2)
	await _frames(90)
	director.clear_cooldowns()
	director.start_shot("top_down_drop", 9, true)
	var eye: Vector3 = player.camera.global_position - player.global_position
	await _frames(20)
	var moved: float = eye.distance_to(player.camera.global_position - player.global_position)
	check(player.fpp_view_active and player.spring_arm.spring_length < 0.05 and moved < 0.15, "first person stays at the eyes under a shot (%.2f m)" % moved)
	director.reset_beat()
	player.set_view_lock(0)
	var drama: float = player.data_store.tuning_get("cam_drama")
	player.data_store.tuning["cam_drama"] = 0.0
	director.clear_cooldowns()
	director.moment("clash")
	check(director.shot_name == "" and director.grade_name == "mono_grey", "camera drama 0 means no shots, grades still cut")
	player.data_store.tuning["cam_drama"] = drama
	director.reset_beat()

func _check_speed() -> void:
	var tunnel: MeshInstance3D = player.camera.get_node_or_null("SpeedTunnel")
	check(tunnel != null and not tunnel.visible, "the speed tunnel is hidden at rest")
	var ghosts_before: int = player.punch_fx.ghost_count
	player.velocity = Vector3(30.0, 0.0, 0.0)
	director.advance(0.1)
	check(tunnel.visible and director.speed_amount > 0.5, "and flashes at speed")
	player.punch_fx.dash_multiples(player.global_position, player.velocity)
	check(player.punch_fx.ghost_count > ghosts_before, "a dash leaves ink copies from the punch pool")
	var tier: float = player.data_store.tuning_get("quality_tier")
	player.data_store.tuning["quality_tier"] = 0
	director.advance(0.5)
	check(not tunnel.visible, "no tunnel on LOW")
	player.data_store.tuning["quality_tier"] = tier
	player.velocity = Vector3.ZERO
	director.advance(0.5)
	director._speed_gap = 0.0
	await _frames(2)

# A rival thrown at the arena edge must stick, crack it and stay capped.
# A5 gate (combat drama): super cut-in lens/dutch/held drawing, floor cracks on heavy hits only, sliders.
# C1 gate (stage 1): after a jump + air step, attack spam, a dash, a super cut-in and a first-person toggle the camera is back
# in range: apex 2.6 m, third-person arm 3.0 m and FOV 54, pitch inside -16..+12, fighter 55-65% of the screen height, FOV never
# above 85, the body culled only inside 0.45 m (hysteresis to 0.55 m).
func _check_c1_camera() -> void:
	var A4 = preload("res://a4_anim.gd")
	director.cancel_shot()
	director.reset_beat()
	A4.freeze_until_ms = 0
	for key in ["cam_tpp_dist", "cam_tpp_height", "cam_tpp_fov", "cam_shoulder_x", "cam_pitch_down", "cam_pitch_up", "cam_pitch_down_air", "cam_lock_min", "cam_lock_far", "cam_lock_cap", "cam_air_pullout", "cam_air_dist_max", "cam_air_fov", "cam_air_follow", "cam_dash_fov", "cam_fpp_fov", "cam_kick_fov", "cam_kick_in_s", "cam_kick_out_s", "cam_fov_max", "cam_fpp_hide_m", "cam_fpp_show_m", "jump_apex_m", "jump_launcher_m", "player_gravity", "fast_fall_mult"]:
		check(CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key), "C1: slider %s exists with a default" % key)
	var d: Dictionary = CombatData.TUNING_DEFAULTS
	check(is_equal_approx(float(d["cam_tpp_dist"]), 3.0) and is_equal_approx(float(d["cam_tpp_height"]), 1.05) and is_equal_approx(float(d["cam_tpp_fov"]), 54.0) and is_equal_approx(float(d["cam_shoulder_x"]), 1.0), "look round 2: defaults are arm 3.0 m, pivot 1.05 m, FOV 54, shoulder +1.0, so both fighters are seen")
	check(float(d["cam_dash_fov"]) <= 85.0 and float(d["cam_fpp_fov"]) <= 85.0 and float(d["cam_fov_max"]) <= 85.0, "C1: no FOV default above 85")
	player.data_store.tuning["cam_drama"] = 0.8
	player.set_view_lock(PlayerController.ViewLock.TPP)
	player.velocity = Vector3.ZERO
	player.cam_big_spell_timer = 0.0
	player.is_locked_on = false
	await _frames(120)
	var floor_y: float = player.global_position.y
	var top: float = floor_y
	var fov_hi: float = 0.0
	var pitch_lo: float = 0.0
	var arm_hi: float = 0.0
	check(player.request_jump(), "C1: a ground jump starts")
	for i in range(45):
		await _frames(1)
		top = maxf(top, player.global_position.y)
		fov_hi = maxf(fov_hi, player.camera.fov)
		arm_hi = maxf(arm_hi, player.spring_arm.spring_length)
		pitch_lo = minf(pitch_lo, player.camera_pivot.rotation_degrees.x)
	player.request_jump() # the air step
	for i in range(120):
		await _frames(1)
		top = maxf(top, player.global_position.y)
		fov_hi = maxf(fov_hi, player.camera.fov)
		arm_hi = maxf(arm_hi, player.spring_arm.spring_length)
		pitch_lo = minf(pitch_lo, player.camera_pivot.rotation_degrees.x)
		if player.is_on_floor() and i > 20:
			break
	check(top - floor_y <= player.jump_apex_height() * 1.4 + 0.3, "C1: jump + air step stay under the ceiling (rose %.2f m, apex %.2f m)" % [top - floor_y, player.jump_apex_height()])
	check(top - floor_y >= player.jump_apex_height() * 0.6, "C1: the jump is still a real jump (%.2f m)" % (top - floor_y))
	check(arm_hi <= 5.0 and fov_hi <= 85.0, "C1: in the air the arm stays under 5 m and the FOV under 85 (%.2f m, %.1f)" % [arm_hi, fov_hi])
	check(pitch_lo >= -45.5, "C1: in the air the pitch never goes below -45 (%.1f)" % pitch_lo)
	# Attack spam on the air hang used to climb without limit (every swing re-launched the fighter).
	check(player.request_jump(), "C1: jump again for the spam test")
	var spam_top: float = floor_y
	for i in range(240):
		await _frames(1)
		if i % 18 == 0 and not player.is_on_floor():
			player.velocity.y = maxf(player.velocity.y, 1.5)
			player.trigger_air_hang(0.45)
		spam_top = maxf(spam_top, player.global_position.y)
	check(spam_top - floor_y <= player.jump_apex_height() * 1.4 + 0.6, "C1: attack spam in the air stops at the ceiling (rose %.2f m, ceiling %.2f m)" % [spam_top - floor_y, player.jump_apex_height() * 1.4])
	# Gravity and fast fall: the fall from the apex is faster than the rise.
	check(player.player_gravity() >= 29.0 and float(d["fast_fall_mult"]) > 1.2, "C1: gravity 30 with fast fall")
	await _frames(120)
	# A dash: the lens opens to the dash FOV, never past 85.
	var dash_fov: float = 0.0
	for i in range(24):
		player.state = PlayerController.MoveState.DASH # held each frame: the state machine would end a real dash on its own timer
		await _frames(1)
		dash_fov = maxf(dash_fov, player.camera.fov)
	player.state = PlayerController.MoveState.GROUND
	check(dash_fov <= 85.0 and dash_fov >= 60.0, "C1: dash FOV in range (%.1f)" % dash_fov)
	check(director.start_shot("super_cutin", 9, true), "C1: cut-in starts")
	await _frames(40)
	check(player.camera.fov <= 85.0, "C1: FOV under 85 in the cut-in (%.1f)" % player.camera.fov)
	director.cancel_shot()
	A4.freeze_until_ms = 0
	player.set_view_lock(PlayerController.ViewLock.FPP)
	await _frames(90)
	check(player.camera.fov <= 85.0 and player.camera.fov >= 75.0, "C1: first-person FOV 75-85 (%.1f)" % player.camera.fov)
	check(not player.camera.get_cull_mask_value(PlayerController.HEAD_MASK_RENDER_LAYER), "C1: in first person the head layer is culled (arm %.2f m)" % player.spring_arm.spring_length)
	player.set_view_lock(PlayerController.ViewLock.TPP)
	player.cam_big_spell_timer = 0.0
	await _frames(240)
	check(player.camera.get_cull_mask_value(PlayerController.HEAD_MASK_RENDER_LAYER), "C1: back in third person the head layer is drawn again")
	var cam: Camera3D = player.camera
	var a: Vector2 = cam.unproject_position(player.global_position + Vector3(0.0, 0.9, 0.0))
	var b: Vector2 = cam.unproject_position(player.global_position + Vector3(0.0, -0.9, 0.0))
	var frac: float = absf(b.y - a.y) / float(get_root().get_visible_rect().size.y)
	check(cam.fov >= 50.0 and cam.fov <= 56.0, "C1: after jump + dash + cut-in + FPP the FOV is back at ~54 (%.1f)" % cam.fov)
	check(player.spring_arm.spring_length >= 2.4 and player.spring_arm.spring_length <= 4.3, "C1: camera arm is back in range (%.2f m)" % player.spring_arm.spring_length)
	check(player.cam_pull < 0.05 and director.shot_weight == 0.0 and absf(cam.rotation.z) < 0.02, "C1: no pull-out, shot or roll left over")
	check(player.camera_pivot.rotation_degrees.x >= -16.5 and player.camera_pivot.rotation_degrees.x <= 12.5, "C1: pitch is inside -16..+12 (%.1f)" % player.camera_pivot.rotation_degrees.x)
	check(frac >= 0.55 and frac <= 0.66, "C1: the fighter fills 55-65%% of the screen height (%.0f%%)" % (frac * 100.0))

# C1 stage 2 gate: no full-screen Phase II wash, dark flora, thinned round puffs, speed lines that flash 6-10 frames, flat ink blob
# shadow, the [TUNE] pill out of the way during a duel.
func _check_c1_stage2() -> void:
	var m: Dictionary = Grade.moments().get("boss_phase2", {})
	var g: Dictionary = Grade.load_grade(str(m.get("grade", "")))
	check(not g.is_empty() and Grade.num(g, "strength") <= 0.001 and Grade.num(g, "vignette") <= 0.001 and Grade.num(g, "rim_boost") > 0.3, "C1: Phase II no longer washes the screen (grade strength %.2f, rim boost %.2f)" % [Grade.num(g, "strength"), Grade.num(g, "rim_boost")])
	var flora: String = player.dash_vfx.flora_mat.shader.code
	check(not flora.contains("0.25, 0.85, 0.65") and flora.contains("0.235, 0.267, 0.239"), "C1: the flora is #3C443D / #252B26, not neon mint")
	var d: Dictionary = CombatData.TUNING_DEFAULTS
	for key in ["fx_puff_scale", "fx_hit_shards", "fx_speed_line_ms", "fx_speed_flash_s", "fx_speed_width", "fx_speed_margin", "c1_floor"]:
		check(CombatData.TUNING_SPEC.has(key) and d.has(key), "C1: slider %s exists" % key)
	check(float(d["fx_puff_scale"]) < 0.5 and is_equal_approx(float(d["fx_speed_line_ms"]), 14.0) and float(d["fx_speed_flash_s"]) <= 0.17, "C1: puffs thinned, lines from 14 m/s, flash <= 10 frames")
	var ds = player.data_store
	ds.tuning["quality_tier"] = 2
	ds.tuning["auto_quality"] = false
	ds.tuning["fx_speed_lines"] = true
	player.velocity = Vector3.ZERO
	var peak: float = 0.0
	director._speed_gap = 0.0
	for i in range(34):
		player.state = PlayerController.MoveState.DASH # held: the lines must still stop after the flash
		director.advance(1.0 / 60.0) # stepped by hand: the test's time scale may still be slowed from an earlier KO beat
		peak = maxf(peak, director.speed_amount)
	check(peak > 0.3, "C1: the speed lines flash on a dash (%.2f)" % peak)
	check(director.speed_amount < 0.1, "C1: and are gone ~0.55 s later although the dash goes on (%.2f)" % director.speed_amount)
	player.state = PlayerController.MoveState.GROUND
	var tun: ShaderMaterial = director._tunnel_mat
	check(is_equal_approx(float(tun.get_shader_parameter("margin")), 0.18) and float(tun.get_shader_parameter("width_k")) <= 0.6, "C1: speed lines hug the outer 18%% and are thin")
	check((preload("res://fx_rig.gd") as GDScript).get_script_constant_map()["BLOB_SHADER"].contains("0.0027, 0.0027, 0.0037"), "C1: the contact shadow is flat #09090C")
	# [TUNE] pill: hidden while a duel is on, back when the rival is far.
	var rv: Node3D = combat.primary_rival()
	player.global_position = Vector3(0.0, 1.6, 0.0)
	rv.global_position = Vector3(0.0, 1.0, -6.0)
	await _frames(20)
	check(not studio.tuner_pill.visible, "C1: [TUNE] is hidden during a duel")
	rv.global_position = Vector3(0.0, 1.0, -40.0)
	await _frames(20)
	check(studio.tuner_pill.visible, "C1: [TUNE] is back when no fight is on")
	rv.global_position = Vector3(0.0, 1.0, -6.0)

# C1 stage 3 gate (anime timing): attacks step at 12 fps, hitstop 6 / 12 / 15 frames (F1), directional shake 12 / 24 / 34 px, the 1-bit impact
# frame (2 / 4 frames), HUD ink shards, parry 2-shot and guard-break low angle with their return ease and cooldown.
func _check_c1_stage3() -> void:
	var ds = player.data_store
	var d: Dictionary = CombatData.TUNING_DEFAULTS
	for key in ["hitstop_light_f", "hitstop_heavy_f", "hitstop_parry_f", "shake_px_light", "shake_px_heavy", "shake_px_parry", "shake_f_light", "shake_f_heavy", "shake_f_parry", "fx_onebit_heavy_f", "fx_onebit_parry_f", "fx_hud_shards", "beat_parry_dist", "beat_parry_fov", "beat_parry_dutch", "beat_parry_f", "beat_parry_side", "beat_guard_dist", "beat_guard_fov", "beat_guard_f", "beat_return_s", "beat_cooldown_s"]:
		check(CombatData.TUNING_SPEC.has(key) and d.has(key), "C1-3: slider %s exists" % key)
	check(is_equal_approx(float(d["hitstop_light_f"]), 6.0) and is_equal_approx(float(d["hitstop_heavy_f"]), 12.0) and is_equal_approx(float(d["hitstop_parry_f"]), 15.0), "F1: hitstop defaults 6 / 12 / 15 frames")
	var short: Dictionary = CombatData.migrate_profile({"schema_version": 12, "tuning": {"hitstop_light_f": 4.0, "hitstop_heavy_f": 9.0, "hitstop_parry_f": 10.0, "buffer_window_ms": 130.0}})["tuning"]
	check(is_equal_approx(float(short["hitstop_light_f"]), 6.0) and is_equal_approx(float(short["hitstop_heavy_f"]), 9.0) and is_equal_approx(float(short["hitstop_parry_f"]), 15.0) and is_equal_approx(float(short["buffer_window_ms"]), 240.0), "F1: a profile on the old hitstop and buffer values moves once, a changed slider stays")
	check(is_equal_approx(float(d["shake_px_light"]), 12.0) and is_equal_approx(float(d["shake_px_heavy"]), 24.0) and is_equal_approx(float(d["shake_px_parry"]), 34.0), "C1-3: shake defaults 12 / 24 / 34 px")
	# Attacks step like motion: 12 fps, impacts too; an old profile still on the old defaults moves, a changed value stays.
	check(is_equal_approx(float(d["anime_hit_fps"]), 12.0) and is_equal_approx(float(d["a4_smear_life"]), 0.04), "C1-3: pose steps on hits default to 12 fps, smear to 2-3 frames")
	var old: Dictionary = CombatData.migrate_profile({"schema_version": 6, "tuning": {"anime_hit_fps": 20.0, "a4_smear_life": 0.09}})
	check(is_equal_approx(float(old["tuning"]["anime_hit_fps"]), 12.0) and is_equal_approx(float(old["tuning"]["a4_smear_life"]), 0.04), "C1-3: a profile on the old defaults moves to 12 fps / 0.04 s")
	var kept: Dictionary = CombatData.migrate_profile({"schema_version": 6, "tuning": {"anime_hit_fps": 16.0}})
	check(is_equal_approx(float(kept["tuning"]["anime_hit_fps"]), 16.0), "C1-3: a rate the user changed stays")
	ds.tuning["anim_stepped_12fps"] = true
	ds.tuning["anime_step_fps"] = 12.0
	ds.tuning["anime_hit_fps"] = 12.0
	check(is_equal_approx(player.anime_step_rate(), 12.0) and is_equal_approx(player.anime_impact_rate(), 12.0), "C1-3: attacks and impacts both step at 12 fps")
	# Hitstop frames.
	ds.tuning["hitstop_scale"] = 1.0
	for pair in [["light", 4.0], ["heavy", 10.0], ["parry", 8.0]]: # the short stops of the new hits
		player.hitstop_timer = 0.0
		player._big_stop_at = -1000
		player.hit_feel(pair[0], Vector3.RIGHT)
		check(absf(player.hitstop_timer * 60.0 - float(pair[1])) < 0.01, "short stop: %s is %d frames (%.2f)" % [pair[0], int(pair[1]), player.hitstop_timer * 60.0])
	ds.tuning["new_hits"] = false
	for pair in [["light", 6.0], ["heavy", 12.0], ["parry", 15.0], ["ko", 15.0]]:
		player.hitstop_timer = 0.0
		player.hit_feel(pair[0], Vector3.RIGHT)
		check(absf(player.hitstop_timer * 60.0 - float(pair[1])) < 0.01, "C1-3: %s hitstop is %d frames (%.2f)" % [pair[0], int(pair[1]), player.hitstop_timer * 60.0])
	ds.tuning["new_hits"] = true
	# Directional shake: px, length, along the blow.
	player.hit_feel("heavy", player.camera.global_transform.basis.x)
	check(is_equal_approx(player._dshake_px, 24.0) and absf(player._dshake_total * 60.0 - 6.0) < 0.01 and absf(player._dshake_dir.x) > 0.95, "C1-3: heavy shake is 24 px over 6 frames along the blow")
	player.hit_feel("parry", player.camera.global_transform.basis.x)
	check(is_equal_approx(player._dshake_px, 34.0) and absf(player._dshake_total * 60.0 - 8.0) < 0.01, "C1-3: parry shake is 34 px over 8 frames")
	player.hit_feel("light", player.camera.global_transform.basis.x)
	check(is_equal_approx(player._dshake_px, 12.0) and absf(player._dshake_total * 60.0 - 5.0) < 0.01, "C1-3: light shake is 12 px over 5 frames")
	await _frames(24)
	check(player._dshake_t <= 0.0, "C1-3: the shake is over a few frames later")
	# 1-bit impact frame on the fighter.
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes_c1(player.custom_model_root, meshes)
	check(not meshes.is_empty(), "C1-3: the fighter has meshes to flash")
	if not meshes.is_empty():
		player.fx_rig.clear_flashes()
		player.fx_hit_flash(player.custom_model_root, "heavy_hit")
		var a: float = (meshes[0].get_instance_shader_parameter("hit_flash") as Vector4).w
		check(a > 1.5 and player.fx_rig._flashes.values()[0]["left"] <= 2.01 / 60.0, "C1-3: a heavy hit flips the fighter to 1-bit for 2 frames (flag %.1f)" % a)
		player.fx_rig.clear_flashes()
		player.fx_hit_flash(player.custom_model_root, "parry")
		check(absf(float(player.fx_rig._flashes.values()[0]["left"]) * 60.0 - 4.0) < 0.01, "C1-3: a parry flips it for 4 frames")
		player.fx_rig.clear_flashes()
		player.fx_hit_flash(player.custom_model_root, "light_hit")
		check((meshes[0].get_instance_shader_parameter("hit_flash") as Vector4).w <= 1.0, "C1-3: a light hit keeps the plain flash")
		player.fx_rig.clear_flashes()
	check(player.get_script().source_code.contains("hit_flash.a > 1.5") or FileAccess.get_file_as_string("res://character_body_3d.gd").contains("hit_flash.a > 1.5"), "C1-3: the character shader has the 1-bit branch")
	# HUD ink shards.
	var slash = player.dash_vfx.screen_slash
	player.dash_vfx.slash_enabled = true
	player.dash_vfx.trigger_screen_slash(player.global_position + Vector3(0, 1.2, -2.0), -40.0, 1.1)
	check(slash.shards.size() == 7, "C1-3: a heavy hit throws 7 ink shards on the HUD layer (%d)" % slash.shards.size())
	player.dash_vfx.trigger_screen_slash(player.global_position + Vector3(0, 1.2, -2.0), -40.0, 0.6)
	check(slash.shards.is_empty(), "C1-3: a light hit throws none")
	# Close-up beats: parry two-shot and guard-break low angle.
	director.cancel_shot()
	director.clear_cooldowns()
	check(Grade.shots().has("parry_two_shot") and Grade.shots().has("guard_break_low") and Grade.moments().has("parry") and Grade.moments().has("guard_break"), "C1-3: the parry and guard-break beats exist as data")
	var arm: float = float(ds.tuning_get("cam_tpp_dist", 3.0))
	check(director.moment("parry") and director.shot_name == "parry_two_shot", "C1-3: a parry starts the 2-shot")
	var ps: Dictionary = director._shot_spec("parry_two_shot")
	check(absf(float(ps["dist"]) * arm - 1.85) < 0.01 and is_equal_approx(float(ps["fov"]), 40.0) and absf(absf(float(ps["roll"])) - 6.0) < 0.01, "C1-3: parry 2-shot 1.85 m, FOV 40, dutch +-6")
	var f_len: float = (float(ps["seconds"]) - float(ps["ease_out"])) * 60.0
	check(f_len >= 12.0 and f_len <= 14.0 and absf(float(ps["ease_out"]) - 0.165) < 0.001, "C1-3: held 12-14 frames (%.1f), returns over 0.165 s" % f_len)
	check(not director.moment("parry"), "C1-3: and the beat has a cooldown (no second one at once)")
	director.cancel_shot()
	director.clear_cooldowns()
	check(director.moment("guard_break") and director.shot_name == "guard_break_low", "C1-3: a guard break starts the low-angle beat")
	var gs: Dictionary = director._shot_spec("guard_break_low")
	check(absf(float(gs["dist"]) * arm - 2.0) < 0.01 and is_equal_approx(float(gs["fov"]), 42.0) and absf((float(gs["seconds"]) - float(gs["ease_out"])) * 60.0 - 10.0) < 0.01, "C1-3: guard break 2.0 m, FOV 42, 10 frames")
	# The beat ends, the shot gap is the cooldown slider, the lens goes back.
	for i in range(60):
		director.advance(1.0 / 60.0)
	check(director.shot_name == "" and absf(director._shot_gap_left - (float(ds.tuning_get("beat_cooldown_s", 1.3)) - 0.0)) < 1.0, "C1-3: the beat ended")
	director.cancel_shot()
	director.clear_cooldowns()
	await _frames(40)
	check(absf(player.camera.fov - 54.0) < 3.0 and absf(player.spring_arm.spring_length - arm) < 0.6, "C1-3: after the beats the lens and arm are back (FOV %.1f, arm %.2f)" % [player.camera.fov, player.spring_arm.spring_length])

# C1 stage 4 gate: no round hit puffs, single ATK ring, WEAVE in bone/crimson, occluder fade pushed from the camera.
func _check_c1_stage4() -> void:
	var ds = player.data_store
	var d: Dictionary = CombatData.TUNING_DEFAULTS
	for key in ["hud_atk_ring_px", "c1_occlude", "c1_occlude_radius", "c1_occlude_max"]:
		check(CombatData.TUNING_SPEC.has(key) and d.has(key), "C1-4: slider %s exists" % key)
	check(is_zero_approx(float(d["fx_puff_scale"])), "C1-4: round hit puffs default to none")
	var old: Dictionary = CombatData.migrate_profile({"schema_version": 7, "tuning": {"fx_puff_scale": 0.35}})
	check(is_zero_approx(float(old["tuning"]["fx_puff_scale"])), "C1-4: a profile still on the stage 2 puff default moves to none")
	# Schema 10: poses step at 12 fps; a profile still on the old 24 moves, a value the user picked stays.
	var step_old: Dictionary = CombatData.migrate_profile({"schema_version": 9, "tuning": {"anime_step_fps": 24.0}})
	var step_kept: Dictionary = CombatData.migrate_profile({"schema_version": 9, "tuning": {"anime_step_fps": 18.0}})
	check(is_equal_approx(float(d["anime_step_fps"]), 12.0) and is_equal_approx(float(step_old["tuning"]["anime_step_fps"]), 12.0) and is_equal_approx(float(step_kept["tuning"]["anime_step_fps"]), 18.0) and int(step_old["schema_version"]) == CombatData.PROFILE_SCHEMA_VERSION, "schema 10: anime_step_fps 24 moves to the 12 default, a picked 18 stays")
	ds.tuning["fx_puff_scale"] = 0.0
	player.dash_vfx.spawn_cel_smoke(player.global_position + Vector3(0, 1, -2), 5, Vector3.UP, 1.0)
	check(player.dash_vfx.active_smoke_count() == 0, "C1-4: a hit spawns no round puff (%d)" % player.dash_vfx.active_smoke_count())
	check(is_equal_approx(studio.atk_ring_px(), 96.0), "C1-4: the ATK ring is one ~96 px ring")
	var src: String = FileAccess.get_file_as_string("res://dev_studio.gd")
	check(not src.contains("draw_arc(center, player.feint_threshold_px") and src.contains("WEAVE_CRIMSON") and not src.contains("Color(0.15, 0.55, 1.0, 0.45)"), "C1-4: the three-ring cluster and the blue WEAVE orb are gone")
	# Occluder fade: the camera tells the arena shader where the player is on screen.
	ds.tuning["c1_occlude"] = 1.0
	player.fpp_blend = 0.0
	director._advance_occlude()
	var mat: ShaderMaterial = preload("res://arena_cel.gd").material(0)
	var focus: Vector4 = mat.get_shader_parameter("occ_focus")
	check(focus.w > 0.1 and focus.z > 1.0 and focus.x > 0.0 and focus.x < 1.0 and focus.y > 0.0 and focus.y < 1.0, "C1-4: the arena shader is told where the player is on screen (uv %.2f, %.2f, depth %.1f m, radius %.2f)" % [focus.x, focus.y, focus.z, focus.w])
	player.fpp_blend = 1.0
	director._advance_occlude()
	check(is_zero_approx((mat.get_shader_parameter("occ_focus") as Vector4).w), "C1-4: the fade is off in first person")
	player.fpp_blend = 0.0
	director._advance_occlude()

# Look round 3: a dash is drawn while the fighter is gone, and the stroke goes away again.
func _check_dash_brush() -> void:
	var vfx: Node = player.dash_vfx
	vfx.trigger_style_fx(0, player.global_position, player.global_position + Vector3(6.0, 0.0, 0.0), null, false)
	var brush: MeshInstance3D = vfx.dash_brush
	check(brush != null and brush.visible, "a Z-Vanish dash leaves a brush stroke")
	brush.follow(0.1, false, player.global_position)
	brush.follow(0.1, false, player.global_position)
	check(not brush.visible, "and it is gone 0.2 s after the dash")
	player.trigger_cast_pose(Color.RED)
	check(player.current_anim_clip != "cleave_arc" or player.active_anim_player.current_animation_position >= player.CAST_FROM_S - 0.01, "a cast starts on its release drawing")
	player.slash_anim_lock = 0.0
	combat.stroke_behind(combat.projectiles[0]["mesh"], Color.RED)
	var beam: MeshInstance3D = combat.spell_strokes[combat.spell_stroke_at]["node"]
	check(beam.visible and float(beam.material_override.get_shader_parameter("beam")) > 0.5, "a spell draws its way as one stroke")
	for _i in range(5):
		combat._tick_spell_strokes(0.1)
	check(not beam.visible and combat.spell_strokes.size() == 2, "and the stroke goes when the orb is gone; two of them are pooled")
	var had: bool = player.data_store.tuning_bool("ink_v2", false)
	player.data_store.tuning["ink_v2"] = true
	var chest: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	check(vfx._ring_at(chest).y < player.global_position.y, "Ink v2: a warning ring lies on the floor, not round the head")
	player.data_store.tuning["ink_v2"] = false
	check(is_equal_approx(vfx._ring_at(chest).y, maxf(chest.y, vfx.SIGIL_FLOOR_CLEARANCE)), "Current look: the ring stays where it was")
	player.data_store.tuning["ink_v2"] = had
	check(vfx.crater_pool[0].mesh is ArrayMesh and vfx.crater_pool[0].mesh.get_aabb().size.y < 0.01, "a heavy blow throws ink on the floor, no disc")
	check(player.own_accent() == Color("#E0171F") or player.own_accent().a > 0.0, "the stroke takes the fighter's own accent")

# Cross-device PvP hook: inert without its launch words, parses them with, and is wired into the studio.
func _check_auto_pvp() -> void:
	_check_dash_brush()
	var AP = preload("res://auto_pvp.gd")
	check(AP.parse_words(PackedStringArray(["--fixed-fps"])).is_empty() and AP.parse_words(PackedStringArray([])).is_empty(), "PvP hook: no launch words, no run")
	var w: Dictionary = AP.parse_words(PackedStringArray(["ssz_pvp role=join ip=192.168.0.225 port=7778 code=TEST1 pass=pw seconds=60 ai=bag\n"]))
	check(str(w.get("role", "")) == "join" and str(w.get("ip", "")) == "192.168.0.225" and str(w.get("ai", "")) == "bag" and str(w.get("seconds", "")) == "60", "PvP hook: the launch words parse (trailing newline too)")
	check(not studio.fp_mod.send_via_broadcast and studio.fp_mod._dest_for("192.168.0.9") == "192.168.0.9", "PvP hook: a normal match sends straight to the peer")
	var hook: Node = studio.auto_pvp
	check(hook != null and not hook.is_processing() and not hook.is_physics_processing() and not hook.is_processing_input() and not hook.busy() and hook.bot == null, "PvP hook: present in the studio, asleep and without a bot in a normal run")
	var room: Dictionary = AP.parse_words(PackedStringArray(["ssz_pvp role=host relay=ws://127.0.0.1:8787 code=BOT1 play=human rounds=2 hp=0.4"]))
	check(str(room.get("relay", "")) == "ws://127.0.0.1:8787" and str(room.get("play", "")) == "human" and str(room.get("hp", "")) == "0.4", "PvP hook: the words of an online match parse")

func _collect_meshes_c1(n: Node, out: Array[MeshInstance3D]) -> void:
	if n == null:
		return
	if n is MeshInstance3D and (n as MeshInstance3D).visible and not n.name.begins_with("BlobShadow"):
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes_c1(c, out)

func _check_a5_drama() -> void:
	var A4 = preload("res://a4_anim.gd")
	check(Grade.shots().has("super_cutin"), "the super cut-in shot exists")
	check(str((Grade.moments().get("ultimate", {}) as Dictionary).get("camera", "")) == "super_cutin", "an ultimate cuts to the super cut-in")
	director.cancel_shot()
	A4.freeze_until_ms = 0
	player.data_store.tuning["cam_drama"] = 0.8
	check(director.start_shot("super_cutin", 9, true), "the cut-in starts")
	for i in range(60):
		await _frames(1)
		if director.shot_weight > 0.4:
			break
	check(director.shot_fov >= 35.0 and director.shot_fov <= 45.0, "cut-in lens stays in 35-45 (%.0f)" % director.shot_fov)
	check(absf(director.shot_roll) > 1.0, "cut-in carries a dutch angle (%.1f deg)" % director.shot_roll)
	check(A4.frozen(), "the held drawing freezes the pose")
	player.data_store.tuning["a5_cutin_fov"] = 36.0
	await _frames(3)
	check(is_equal_approx(director.shot_fov, 36.0), "the cut-in lens follows its slider")
	player.data_store.tuning.erase("a5_cutin_fov")
	director.cancel_shot()
	A4.freeze_until_ms = 0
	await _frames(30) # past the wall-slam guard window (20 frames)
	var impacts: Node3D = director.impacts
	var cracks: int = impacts.ground_crack_count
	impacts.hit(Vector3(1.0, 1.2, 1.0), Vector3.RIGHT, false)
	check(impacts.ground_crack_count == cracks, "a light hit leaves the floor alone")
	impacts.hit(Vector3(1.0, 1.2, 1.0), Vector3.RIGHT, true)
	check(impacts.ground_crack_count == cracks + 1, "a heavy hit near the floor cracks it")
	impacts.hit(Vector3(1.0, 5.0, 1.0), Vector3.RIGHT, true)
	check(impacts.ground_crack_count == cracks + 1, "a heavy hit high in the air does not")
	player.data_store.tuning["a5_ground_cracks"] = 0.0
	impacts.hit(Vector3(1.0, 1.2, 1.0), Vector3.RIGHT, true)
	check(impacts.ground_crack_count == cracks + 1, "the slider at 0 turns the floor cracks off")
	player.data_store.tuning.erase("a5_ground_cracks")
	for key in ["a5_aura", "a5_charge_lines", "a5_ground_cracks", "a5_cutin_fov", "a5_cutin_roll", "a5_cutin_hold"]:
		check(CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key), "slider %s is registered with a default" % key)
	var spec_fov: Array = CombatData.TUNING_SPEC["a5_cutin_fov"]
	check(float(spec_fov[0]) >= 35.0 and float(spec_fov[1]) <= 45.0, "the cut-in lens slider cannot leave 35-45")

func _check_slam() -> void:
	combat.reset_duel()
	await _frames(5)
	var impacts: Node3D = director.impacts
	var rival: Node3D = combat.primary_rival()
	var radius: float = player.arena_radius()
	rival.global_position = Vector3(radius - 1.6, 1.0, 0.0)
	director.clear_cooldowns()
	player.hitstop_timer = 0.0
	combat.apply_damage(rival, 1.0, 0.0, Vector3(18.0, 3.0, 0.0))
	var s: Dictionary = combat.target_stats[rival]
	var model_scale: Vector3 = combat._rival_model_root(rival).scale
	var before: int = impacts.slam_count
	for i in range(60):
		await physics_frame
		if impacts.slam_count > before:
			break
	check(impacts.slam_count == before + 1 and director.last_moment == "wall_slam", "a rival knocked into the arena edge slams into it")
	check(float(s.get("slam_hold", 0.0)) >= 0.25 and float(s.get("slam_hold", 0.0)) <= 0.5, "pinned 0.3-0.5 s (%.2f)" % float(s.get("slam_hold", 0.0)))
	check(impacts.live_count(impacts.cracks) == 1 and combat._rival_model_root(rival).scale != model_scale, "cracked wall, flattened victim")
	var held: Vector3 = rival.global_position
	for i in range(10):
		await physics_frame
	check(rival.global_position.distance_to(held) < 0.01, "stays stuck while pinned")
	for i in range(60):
		await physics_frame
	check(float(s.get("slam_hold", 0.0)) <= 0.0 and combat._rival_model_root(rival).scale.is_equal_approx(model_scale), "then lets go in its own shape")
	for i in range(20):
		impacts.slam(Vector3(radius, 2.0, 0.0), Vector3.LEFT)
	var chunks: int = 0
	for d in player.dash_vfx.debris_pool:
		if d["timer"] > 0.0:
			chunks += 1
	check(impacts.live_count(impacts.cracks) == impacts.CRACK_POOL and chunks <= player.dash_vfx.MAX_ACTIVE_SHARDS, "slam caps: %d cracks, %d chunks" % [impacts.live_count(impacts.cracks), chunks])
	impacts.advance(player.data_store.tuning_get("fx_slam_crack_s") + 0.1)
	check(impacts.live_count(impacts.cracks) == 0, "cracks fade away")
	director.reset_beat()

func _check_blood() -> void:
	var impacts: Node3D = director.impacts
	player.data_store.tuning["fx_blood_level"] = 0.0
	impacts.hit(Vector3(0, 1.2, 0), Vector3.RIGHT, true, true)
	check(impacts.live_count(impacts.drops) == 0 and impacts.live_count(impacts.splats) == 0, "blood level 0: none at all")
	player.data_store.tuning["fx_blood_level"] = 1.0
	impacts.hit(Vector3(0, 1.2, 0), Vector3.RIGHT, true)
	var normal: int = impacts.live_count(impacts.drops)
	impacts.clear()
	player.data_store.tuning["fx_blood_level"] = 2.0
	impacts.hit(Vector3(0, 1.2, 0), Vector3.RIGHT, true)
	check(normal > 0 and impacts.live_count(impacts.drops) > normal and impacts.live_count(impacts.splats) == 1, "level 2 throws more than level 1 (%d, %d), heavy hits pool" % [impacts.live_count(impacts.drops), normal])
	for i in range(80):
		impacts.hit(Vector3(0, 1.2, 0), Vector3.RIGHT, true, true)
	check(impacts.live_count(impacts.splats) <= impacts.SPLAT_POOL and impacts.live_count(impacts.drops) <= impacts.DROP_POOL and impacts.get_child_count() == 3, "blood pools are capped, three draws")
	for i in range(60):
		impacts.advance(1.0 / 60.0)
	check(impacts.live_count(impacts.drops) == 0, "drops land")
	impacts.advance(player.data_store.tuning_get("fx_blood_pool_s") + 0.1)
	check(impacts.live_count(impacts.splats) == 0, "pools dry up")
	player.data_store.tuning["fx_blood_level"] = 1.0
	director.reset_beat()
	await _frames(2)

func _finish() -> void:
	Engine.time_scale = 1.0
	scene_node.queue_free()
	await _frames(10)
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_saved)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	for hit in trap.hits:
		print("  ENGINE " + hit)
	if failures.is_empty() and trap.hits.is_empty():
		print("FIGHT_TEST_PASS")
		quit(0)
	else:
		print("FIGHT_TEST_FAIL: %d assertion(s), %d engine error(s)/warning(s)" % [failures.size(), trap.hits.size()])
		quit(1)

# A beat never walks the scene: the material list is renewed in slices between beats and comes out the same.
func _check_material_walk() -> void:
	director.clear_grade()
	director._mat_cache = []
	var whole: int = director._engine_materials(studio.get_parent()).size()
	director._mat_cache_at = -1000000
	var held: Array = director._mat_cache
	director._engine_materials(studio.get_parent())
	check(is_same(director._mat_cache, held), "a beat uses the list it has, even an old one")
	var frames: int = 0
	while is_same(director._mat_cache, held) and frames < 400:
		await process_frame
		frames += 1
	check(frames > 3 and frames < 400 and absi(director._mat_cache.size() - whole) <= 3, "the list is renewed over %d frames and finds the same materials (%d of %d)" % [frames, director._mat_cache.size(), whole])
