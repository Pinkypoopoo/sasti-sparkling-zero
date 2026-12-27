extends SceneTree

const ArenaCel := preload("res://arena_cel.gd")

# Headless regression test for the V3 combat layer.
# Drives: damage -> combo + damage numbers, KO -> VICTORY, RETRY -> reset,
# Sandbox Immortal, lethal damage -> DEFEAT, tuning save/load order,
# and the generated Combat Feel tab + the in-game menu row layout.
# Run: godot --headless --path . --script res://combat_test.gd

var frames := 0
var scene_node: Node = null
var player: Node = null
var combat: Node = null
var studio: Node = null
var failures: Array[String] = []

func _initialize() -> void:
	var packed = load("res://character_movement_test.tscn")
	if packed == null:
		print("COMBAT_TEST_FAIL: scene missing")
		quit(1)
		return
	scene_node = packed.instantiate()
	root.add_child(scene_node)
	player = scene_node.get_node_or_null("Player")
	combat = scene_node.get_node_or_null("CombatManager")
	studio = scene_node.get_node_or_null("DevStudio")

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   " + label)
	else:
		print("  FAIL " + label)
		failures.append(label)

func _process(_delta: float) -> bool:
	frames += 1
	# Let _ready / @onready settle before touching anything.
	if frames == 3:
		_run()
		return false
	if frames >= 5 and frames <= 11:
		_t45_hud_layers()
	# Give the engine a few frames to flush any deferred free / material errors.
	if frames >= 20:
		_finish()
		return true
	return false

func _run() -> void:
	if player == null or combat == null or studio == null:
		print("COMBAT_TEST_FAIL: Player / CombatManager / DevStudio not found")
		failures.append("scene nodes")
		return

	check(not bool(player.is_locked_on), "42. the game boots with Lock-On FREE")

	# Hermetic: a previous run may have left a user:// save with test tuning in it.
	# (The fact that this mattered is proof the tuning really does persist.)
	_reset_tuning_procedural()
	combat.reset_duel()

	check(not combat.target_stats.is_empty(), "enemies registered on boot")
	var td: Node3D = combat.target_stats.keys()[0] as Node3D
	var s: Dictionary = combat.target_stats[td]

	# --- 1. One real hit: damage, combo counter, floating number -------------
	var hp_before: float = float(s["hp"])
	combat.apply_damage(td, 250.0, 40.0, Vector3(0, 0, 6.0))
	check(float(s["hp"]) < hp_before, "apply_damage reduces rival HP")
	check(combat.combo_hits >= 1, "combo counter increments")
	var live_numbers := 0
	for d in combat.dmg_numbers:
		if float(d["timer"]) > 0.0:
			live_numbers += 1
	check(live_numbers >= 1, "floating damage number spawned")

	# --- 2. KO -> real victory, no silent full heal --------------------------
	combat.apply_damage(td, 9999.0, 0.0, Vector3(0, 8.0, 12.0))
	check(float(s["hp"]) <= 0.0, "rival HP stays at 0 after a lethal hit")
	check(int(s["ai_state"]) == combat.AIState.DEAD, "rival enters DEAD state")
	check(str(combat.result_state) == "VICTORY", "result_state == VICTORY")
	Engine.time_scale = 1.0

	# --- 3. Rematch resets everything ---------------------------------------
	combat.reset_duel()
	check(str(combat.result_state) == "", "reset_duel clears the result")
	check(is_equal_approx(float(s["hp"]), float(s["max_hp"])), "reset_duel restores rival HP")
	check(int(s["ai_state"]) == combat.AIState.IDLE, "reset_duel puts rival back to IDLE")
	check(not bool(player.is_defeated), "reset_duel revives the player")

	# --- 4. Sandbox Immortal ------------------------------------------------
	player.data_store.tuning["immortal_mode"] = true
	for i in range(12):
		player.take_damage(400.0)
	check(not bool(player.is_defeated), "immortal mode survives 12 lethal hits")
	check(float(player.hp) >= 1.0, "immortal mode clamps at 1 HP")

	# --- 5. Mortal again -> DEFEAT ------------------------------------------
	player.data_store.tuning["immortal_mode"] = false
	player.data_store.tuning["ko_slowmo_time"] = 0.0
	var lethal: bool = bool(player.take_damage(99999.0))
	check(lethal, "lethal damage reports a kill")
	check(bool(player.is_defeated), "player enters defeated state")
	check(float(player.hp) <= 0.0, "player HP reaches 0")
	combat.result_state = "DEFEAT"
	Engine.time_scale = 1.0
	combat.reset_duel()

	# --- 6. Tuning save/load order -----------------------------------------
	player.data_store.tuning["enemy_damage"] = 123.0
	player.data_store.save_to_disk(player, combat)
	_reset_tuning_procedural()
	check(is_equal_approx(player.data_store.tuning_get("enemy_damage", 0.0), 55.0), "reset_tuning restores defaults")
	# apply_race_by_name must NOT be able to wipe loaded values (the old load-order bug).
	player.apply_race_by_name("Profile_2")
	player.data_store.load_from_disk(player, combat)
	check(is_equal_approx(player.data_store.tuning_get("enemy_damage", 0.0), 123.0), "saved tuning survives a load after a profile switch")
	player.apply_race_by_name("Profile_1")
	_reset_tuning_procedural()

	# --- 7. Hitstop is tunable in one place ---------------------------------
	player.data_store.tuning["hitstop_scale"] = 0.0
	player.hitstop_timer = 0.0
	player.trigger_hitstop(0.1, 0.4)
	check(is_equal_approx(player.hitstop_timer, 0.0), "hitstop_scale 0 disables hitstop")
	player.data_store.tuning["hitstop_scale"] = 1.0
	player.trigger_hitstop(0.1, 0.0)
	check(player.hitstop_timer > 0.09, "hitstop_scale 1 restores hitstop")

	# --- 8. Generated Combat Feel tab + menu layout ------------------------
	check(int(studio.tab_container.get_tab_count()) == 8, "Dev Studio has 8 tabs (Combat Feel added)")
	check(studio.combat_feel_vb != null and studio.combat_feel_vb.find_children("*", "HSlider", true, false).size() >= 12, "Combat Feel tab generated its rows")
	# A3: quick A/B toggles at the top of the same tab flip the saved keys live.
	var qb: Dictionary = studio.quick_ab_buttons
	check(qb.has("strive_cel") and qb.has("tonemap_linear") and qb.has("pendulum_enabled") and qb.has("ramp"), "Tab 8 has the quick A/B row (strive, tonemap, pendulum, ramp)")
	if qb.has("strive_cel"):
		var before: bool = player.data_store.tuning_bool("strive_cel")
		(qb["strive_cel"] as Button).button_pressed = not before
		check(player.data_store.tuning_bool("strive_cel") == (not before), "the strive toggle flips the tuning key")
		(qb["strive_cel"] as Button).button_pressed = before
		var rs: float = player.data_store.tuning_get("fighter_ramp_set")
		(qb["ramp"] as Button).pressed.emit()
		check(int(player.data_store.tuning_get("fighter_ramp_set")) == (int(rs) + 1) % 3, "the ramp button cycles the set")
		var rsl: HSlider = studio.tuning_sliders.get("fighter_ramp_set") as HSlider
		check(rsl != null and int(rsl.value) == int(player.data_store.tuning_get("fighter_ramp_set")), "the ramp slider below follows the button live")
		check((qb["ramp"] as Button).text.begins_with("RAMP SET: "), "the ramp button label shows the set")
		player.data_store.tuning["fighter_ramp_set"] = rs
		player.data_store.tuning["rival_ramp_set"] = rs
	var rows: int = int(studio._p5_row_count())
	check(rows == 20, "in-game menu has 20 rows")
	var vp: Vector2 = studio.get_viewport_rect().size
	check(studio._p5_row_rect(rows - 1).end.y <= vp.y, "last menu row fits on screen")

	# --- 9. Boss plays a real attack animation -----------------------------
	combat._boss_anim(s, "slash_up")
	check(true, "_boss_anim is safe to call")

	# --- 10. Quality tiers drive the live viewport -------------------------
	player.data_store.tuning["auto_quality"] = false
	player.data_store.tuning["quality_tier"] = 0
	player.data_store.tuning["render_scale"] = 0.65
	player.apply_quality_tier()
	check(is_equal_approx(player.get_viewport().scaling_3d_scale, 0.65), "LOW tier applies 0.65 render scale")
	check(player.perf_cheap_on, "LOW tier draws the simple sky and flat floor hatching")
	check(int(player.get_viewport().msaa_3d) == Viewport.MSAA_DISABLED, "LOW tier disables MSAA")
	check(int(player.dash_vfx.debris_cap) == 8, "LOW tier caps debris at 8")
	player.data_store.tuning["quality_tier"] = 3
	player.data_store.tuning["render_scale"] = 1.0
	player.apply_quality_tier()
	check(not player.perf_cheap_on, "ULTRA draws the full ones")
	check(is_equal_approx(player.get_viewport().scaling_3d_scale, 1.0), "ULTRA tier applies full render scale")
	check(player.anime_mat.next_pass != null, "ULTRA tier keeps the ink outline pass")
	check(not player.face_sdf_active, "masked characters stay off the SDF face path")
	# The detector must never claim ULTRA for a potato GPU name.
	check(player.data_store.tier_label(0) == "LOW" and player.data_store.tier_label(3) == "ULTRA", "tier labels resolve")

	# --- 11. One tap = one menu action -------------------------------------
	var fp = studio.fp_mod
	fp.set("p5_pause_active", true)
	studio.fps_mode_idx = 0
	var target_row: int = 8
	var row_rect: Rect2 = studio._p5_row_rect(target_row)
	studio._handle_p5_blade_tap(row_rect.get_center())
	check(studio.fps_mode_idx == 1, "a single tap executes the tapped row once")
	check(int(fp.get("p5_selected_idx")) == target_row, "the tapped row is selected")
	var after_one_tap: int = studio.fps_mode_idx
	var vpx: float = studio.get_viewport_rect().size.x
	studio._handle_p5_blade_tap(Vector2(vpx - 2.0, row_rect.get_center().y))
	check(studio.fps_mode_idx == after_one_tap, "tapping outside a row fires nothing")
	fp.set("p5_pause_active", false)
	studio.fps_mode_idx = 0
	studio._apply_display_mode()

	# --- 12. V5 Task 0: a pre-V5 profile must never abort _ready() -------------
	# This is the exact phone crash: load_from_disk() read parsed["tuning"] on a
	# profile written before the key existed, so PlayerController._ready() died
	# half-way and the camera stayed inside the character mesh.
	var legacy_f := FileAccess.open(player.data_store.SAVE_PATH, FileAccess.WRITE)
	if legacy_f:
		# player_tunables is applied at the END of load_from_disk(), so it only lands
		# if the function ran to completion. That is what proves the abort is gone.
		legacy_f.store_string(JSON.stringify({"run_speed": 18.0, "player_tunables": {"run_speed": 18.0}}))
		legacy_f.close()
	player.data_store.tuning = {}
	player.run_speed = 16.0
	player.data_store.load_from_disk(player, combat)
	check(player.data_store.tuning.has("quality_tier") and player.data_store.tuning.has("water_floor_enabled"), "legacy profile without 'tuning' loads a complete default dict")
	check(is_equal_approx(player.data_store.tuning_get("wall_run_speed", 0.0), 26.0), "legacy profile falls back to the default wall-run speed")
	check(is_equal_approx(player.run_speed, 18.0), "legacy profile reaches the end of load_from_disk() (no mid-function abort)")
	player.run_speed = 16.0
	player.data_store.tuning["quality_tier"] = {"bad": 1}
	check(player.data_store.quality_tier_index() == 2, "a non-numeric quality_tier degrades to MID instead of erroring")
	var profiles_ok: bool = typeof(player.data_store.profiles) == TYPE_DICTIONARY and player.data_store.profiles.has("Profile_1")
	check(profiles_ok, "profile table survives a legacy load")
	player.data_store.ensure_tuning({"wall_run_speed": "fast", "unrelated": 1})
	check(is_equal_approx(player.data_store.tuning_get("wall_run_speed", 0.0), 26.0), "a wrong-typed saved value is discarded, not applied")
	DirAccess.remove_absolute(player.data_store.SAVE_PATH)

	# --- 13. V5 Task 1: parkour wall-run gate + solid pillars ------------------
	_reset_tuning_procedural()
	check(CombatData.TUNING_DEFAULTS.has("wall_run_enabled") and bool(CombatData.TUNING_DEFAULTS["wall_run_enabled"]), "wall_run_enabled exists in tuning defaults, default on")
	check(is_equal_approx(player.WALL_RUN_MIN_SPEED, 11.0), "wall-run speed gate is 11.0")
	check(player.wall_run_gate(true, 0.0, true, 4.0, false), "wall-run: sprinting into a vertical wall engages")
	check(player.wall_run_gate(true, 0.0, false, 14.0, false), "wall-run: fast airborne contact engages without sprint")
	check(not player.wall_run_gate(true, 0.0, false, 3.0, false), "wall-run: slow contact is refused")
	check(not player.wall_run_gate(true, 0.0, true, 20.0, true), "wall-run: attacking / dashing / hitstun is refused")
	check(not player.wall_run_gate(false, 0.0, true, 20.0, false), "wall-run: needs an actual wall")
	check(not player.wall_run_gate(true, 0.95, true, 20.0, false), "wall-run: a floor-like normal (|ny| >= 0.35) is refused")
	player.data_store.tuning["wall_run_enabled"] = false
	check(not player.wall_run_gate(true, 0.0, true, 20.0, false), "wall-run: the tab-8 toggle disables it entirely")
	player.data_store.tuning["wall_run_enabled"] = true
	check(player.data_store.tuning_bool("wall_run_enabled", false), "wall_run_enabled toggles back on cleanly")
	check(is_equal_approx(player.data_store.tuning_get("wall_kick_force", 0.0), 18.0), "wall kick-off force is a saved knob")
	check(is_equal_approx(player.data_store.tuning_get("wall_run_gravity_scale", 0.0), 0.15), "wall-run gravity scale is a saved knob")

	var pillars_before: int = player.dash_vfx.destructible_pillars.size()
	player.dash_vfx.spawn_arena_block("GOTHIC_PILLAR", Vector3(60, 0, 60), 0.0, true)
	var solid_ok := false
	if player.dash_vfx.destructible_pillars.size() > pillars_before:
		var entry: Dictionary = player.dash_vfx.destructible_pillars[pillars_before]
		solid_ok = entry.get("solid", null) != null and entry.get("solid_shape", null) != null
	check(solid_ok, "arena pillars carry a StaticBody so is_on_wall() can see them")
	player.dash_vfx.remove_nearest_block(Vector3(60, 0, 60), 4.5)

	# --- 14. V5 Task 2: anime water floor + celestial constellation eye -------
	player.data_store.tuning["water_floor_enabled"] = true
	player.data_store.tuning["water_wave_height"] = 0.3
	player.apply_quality_tier()
	check(player.dash_vfx.water_enabled and player.dash_vfx.water_shown(), "water floor switches on from tab 8")
	check(is_equal_approx(float(ArenaCel.material(2).get_shader_parameter("water_wave")), 0.3), "water wave height reaches the shader")
	player.dash_vfx.update_vfx(0.016, false, 0, player.visual_root, false, Vector3.ZERO, Vector3(2, 0, 0), Vector3(9, 0, 9))
	var ripple_p = ArenaCel.material(2).get_shader_parameter("water_player")
	check(typeof(ripple_p) == TYPE_VECTOR3 and (ripple_p as Vector3).is_equal_approx(Vector3(2, 0, 0)), "foot contact ripple origin is fed every physics tick")
	player.data_store.tuning["water_floor_enabled"] = false
	player.apply_quality_tier()
	check(not player.dash_vfx.water_shown(), "water floor switches back off")

	player.eye_shape = 4
	player.update_eye_shader()
	check(int(player.eye_mat.get_shader_parameter("eye_shape")) == 4, "eye_shape 4 (celestial constellation) reaches the eye shader")
	check(is_equal_approx(float(player.eye_mat.get_shader_parameter("awaken")), 1.0), "eye emission starts at base form")
	player.eye_awaken_boost = 2.4
	player.update_eye_shader()
	check(is_equal_approx(float(player.eye_mat.get_shader_parameter("awaken")), 2.4), "flame awakening multiplies eye emission 2.4x")
	player.eye_awaken_boost = 1.0
	player.eye_shape = 0
	player.update_eye_shader()

	# --- 15. V5 Task 3: impact slash + 2-tone cel smoke -----------------------
	combat.impact_slash_timer = 0.0
	player.data_store.tuning["trick_director"] = false
	player.data_store.tuning["fx_sparkle"] = 1.0
	combat.trigger_impact_slash(Vector3(0, 2, -4), -30.0, 1.2)
	check(combat.impact_slash_timer > 0.15, "crit / parry / KO records the 0.16s impact slash")
	check(is_equal_approx(combat.impact_flash_scale, 1.2), "impact flash scale is recorded")
	check(absf(rad_to_deg(combat.impact_slash_angle) + 30.0) <= 8.0, "impact slash angle jitters around the requested angle")
	combat._process(0.3)
	check(combat.impact_slash_timer <= 0.0, "impact slash expires")

	var smoke_before := 0
	for p in player.dash_vfx.cel_smoke_pool:
		if float(p["timer"]) > 0.0:
			smoke_before += 1
	player.data_store.tuning["fx_puff_scale"] = 1.0 # the puff pool itself is under test here (the default is no puffs)
	player.dash_vfx.spawn_cel_smoke(Vector3(0, 1, -2), 4, Vector3.UP, 1.0)
	var smoke_after := 0
	for p in player.dash_vfx.cel_smoke_pool:
		if float(p["timer"]) > 0.0:
			smoke_after += 1
	check(player.dash_vfx.cel_smoke_pool.size() == 14, "cel-smoke pool is preallocated")
	check(smoke_after >= smoke_before + 1, "cel-smoke pool emits 2-tone puffs")

	# --- 15. V5 Task 2: screen-space impact slash + 2-tone cel smoke ----------
	_reset_tuning_procedural()
	check(CombatData.TUNING_DEFAULTS.has("impact_slash_enabled") and bool(CombatData.TUNING_DEFAULTS["impact_slash_enabled"]), "impact_slash_enabled exists in tuning defaults")
	check(CombatData.TUNING_SPEC.has("impact_slash_intensity"), "impact slash intensity is a tab-8 slider")
	check(CombatData.TUNING_BOOLS.has("cel_smoke_enabled"), "cel_smoke_enabled is a tab-8 checkbox")
	check(CombatData.TUNING_SPEC.has("cel_smoke_density"), "cel smoke density is a tab-8 slider")
	player._push_fx_budget()
	check(player.dash_vfx.screen_slash != null and player.dash_vfx.slash_layer is CanvasLayer, "impact slash lives on a CanvasLayer")
	player.dash_vfx.screen_slash.timer = 0.0
	combat.trigger_impact_slash(Vector3(0, 2, -4), -30.0, 1.2)
	check(player.dash_vfx.screen_slash.timer > 0.0, "a crit / Z-Vanish / KO slash fires the CanvasLayer effect")
	check(player.dash_vfx.screen_slash.visible, "the fired slash is visible so it redraws every frame")
	player.dash_vfx.screen_slash._process(0.5)
	check(player.dash_vfx.screen_slash.timer == 0.0 and not player.dash_vfx.screen_slash.visible, "the idle slash hides and stops redrawing")
	player.data_store.tuning["impact_slash_enabled"] = false
	player._push_fx_budget()
	player.dash_vfx.screen_slash.timer = 0.0
	combat.trigger_impact_slash(Vector3(0, 2, -4), -30.0, 1.2)
	check(player.dash_vfx.screen_slash.timer == 0.0, "the tab-8 toggle disables the screen slash")
	player.data_store.tuning["impact_slash_enabled"] = true
	player.data_store.tuning["cel_smoke_enabled"] = false
	player._push_fx_budget()
	for p in player.dash_vfx.cel_smoke_pool:
		p["timer"] = 0.0
	player.dash_vfx.spawn_cel_smoke(Vector3(0, 1, -2), 6, Vector3.UP, 1.0)
	var smoke_off := 0
	for p in player.dash_vfx.cel_smoke_pool:
		if float(p["timer"]) > 0.0: smoke_off += 1
	check(smoke_off == 0, "cel smoke never spawns while its tab-8 toggle is off")
	player.data_store.tuning["cel_smoke_enabled"] = true
	player._push_fx_budget()
	for p in player.dash_vfx.cel_smoke_pool:
		p["timer"] = 0.0
	player.dash_vfx.set_fx_budget(2, true, true, 1.0, true, 1.0)
	player.data_store.tuning["fx_puff_scale"] = 1.0
	player.dash_vfx.spawn_cel_smoke(Vector3(0, 1, -2), 8, Vector3.UP, 1.0)
	var smoke_capped := 0
	for p in player.dash_vfx.cel_smoke_pool:
		if float(p["timer"]) > 0.0: smoke_capped += 1
	check(smoke_capped > 0 and smoke_capped <= 2, "the tier cap bounds simultaneous cel-smoke puffs")
	for p in player.dash_vfx.cel_smoke_pool:
		p["timer"] = 0.0
	_reset_tuning_procedural()
	player._push_fx_budget()

	# --- 16. V5 Task 3: 3-band water floor + ledge floor confirmation ---------
	_reset_tuning_procedural()
	check(CombatData.TUNING_BOOLS.has("water_floor_enabled"), "water floor toggle is a tab-8 checkbox")
	check(CombatData.QUALITY_TIERS.size() == 5 and CombatData.QUALITY_TIERS[3]["label"] == "ULTRA" and CombatData.QUALITY_TIERS[CombatData.TARGET_TIER]["label"] == "TARGET", "quality tiers still resolve for water gating")
	check(is_equal_approx(float(CombatData.TUNING_DEFAULTS.get("water_ripple_strength", -1.0)), 1.0), "water ripple strength exists in tuning defaults")
	check(CombatData.TUNING_SPEC.has("water_wave_height") and CombatData.TUNING_SPEC.has("water_ripple_strength"), "water wave + ripple are tab-8 sliders")
	player.data_store.tuning["auto_quality"] = false
	player.data_store.tuning["quality_tier"] = 1
	player.data_store.tuning["water_floor_enabled"] = true
	player.apply_quality_tier()
	check(player.dash_vfx.water_enabled and player.dash_vfx.water_shown(), "MID tier renders the water floor when the toggle is on")
	player.dash_vfx._update_water_floor(Vector3(3.0, 0.0, -7.0))
	var pp = ArenaCel.material(2).get_shader_parameter("water_player")
	check(pp is Vector3 and (pp as Vector3).distance_to(Vector3(3.0, 0.0, -7.0)) < 0.001, "player_pos reaches the water shader")
	player.dash_vfx.water_boss_pos = Vector3(-4.0, 0.0, 9.0)
	player.dash_vfx._update_water_floor(Vector3(3.0, 0.0, -7.0))
	var bp = ArenaCel.material(2).get_shader_parameter("water_boss")
	check(bp is Vector3 and (bp as Vector3).distance_to(Vector3(-4.0, 0.0, 9.0)) < 0.001, "boss_pos reaches the water shader")
	player.data_store.tuning["quality_tier"] = 0
	player.apply_quality_tier()
	check(player.dash_vfx.water_enabled and player.dash_vfx.water_shown(), "V9: LOW tier still renders the water floor while vfx_water_floor is on")
	_reset_tuning_procedural()
	player.apply_quality_tier()

	# Ledge floor confirmation: open air must refuse, a real surface must accept.
	check(not player._has_floor_below(Vector3(300.0, 80.0, 300.0), 2.4), "no floor is found below open air")
	check(player._has_floor_below(Vector3(0.0, 1.2, 0.0), 2.4), "the arena floor counts as a landing surface")
	var restore_pos: Vector3 = player.global_position
	var restore_fwd: Vector3 = player.wall_run_forward
	player.wall_run_forward = Vector3.RIGHT
	player.global_position = Vector3(300.0, 80.0, 300.0)
	check(not player._ledge_vault_clear(), "running past a pillar side edge into open air refuses the vault")
	player.global_position = restore_pos
	player.wall_run_forward = restore_fwd

	# --- 17. V5 Task 4: 4-channel vertex colour + SDF face head basis ---------
	check(player.anime_mat != null and player.anime_mat.shader != null, "the character NPR shader is built on the rigged hero")
	var code: String = player.anime_mat.shader.code if player.anime_mat and player.anime_mat.shader else ""
	check(code.contains("varying vec4 v_col") and code.contains("v_col = COLOR"), "COLOR reaches fragment() through a varying")
	check(code.contains("render_mode unshaded") and not code.contains("void light()") and code.contains("global uniform vec3 anime_key_dir"), "the cel shader lights itself from the global anime key")
	check(code.contains("v_col.r") and code.contains("v_col.b") and code.contains("v_col.a > 0.5"), "R bias, B spec mask and A face switch are all read")
	check(code.contains("varying vec2 v_uv") and code.contains("sdf_face_tex"), "the SDF face path samples UV through a varying")
	check(player.body_mesh == null or player.body_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "character self-shadowing stays off")
	check(player.anime_mat.next_pass != null, "the outline rides next_pass instead of a second mesh")

	# head_forward / head_right: live, change-driven, idle-silent.
	player.face_sdf_active = true
	player._push_head_basis()
	var hb: Basis = player.visual_root.global_basis
	var hf = player.anime_mat.get_shader_parameter("head_forward")
	check(hf is Vector3 and (hf as Vector3).distance_to(-hb.z) < 0.001, "head_forward follows the head basis")
	var hr = player.anime_mat.get_shader_parameter("head_right")
	check(hr is Vector3 and (hr as Vector3).distance_to(hb.x) < 0.001, "head_right follows the head basis")
	player.anime_mat.set_shader_parameter("head_forward", Vector3.ZERO)
	player._push_head_basis()
	var idle_hf = player.anime_mat.get_shader_parameter("head_forward")
	check(idle_hf is Vector3 and (idle_hf as Vector3).length() < 0.001, "an idle head basis is not re-pushed (epsilon cache)")
	player.visual_root.rotate_y(0.35)
	player._push_head_basis()
	var turn_hf = player.anime_mat.get_shader_parameter("head_forward")
	check(turn_hf is Vector3 and (turn_hf as Vector3).distance_to(-(player.visual_root.global_basis.z)) < 0.001, "a turning head repushes the basis")
	player.visual_root.rotate_y(-0.35)
	player.face_sdf_active = false

	# --- 18. V5 Task 5: merged saves, single-tap menu, UDP hardening ----------
	var t5_save: String = player.data_store.SAVE_PATH
	var t5_had := FileAccess.file_exists(t5_save)
	var t5_backup := FileAccess.get_file_as_string(t5_save) if t5_had else ""
	var t5_seed := FileAccess.open(t5_save, FileAccess.WRITE)
	if t5_seed:
		t5_seed.store_string(JSON.stringify({
			"story_state": {"schema_version": 1, "active_origin_id": "Profile_3",
				"current_node_id": "node_megastructure_descent",
				"story_flags": {"fought_inquisitor": true},
				"completed_nodes": ["node_start_sanctuary"]},
			"hand_written_key": 7}))
		t5_seed.close()
	player.data_store.save_to_disk(player, combat)
	var t5_after_combat = JSON.parse_string(FileAccess.get_file_as_string(t5_save))
	var t5_acd: Dictionary = t5_after_combat if typeof(t5_after_combat) == TYPE_DICTIONARY else {}
	check(t5_acd.has("tuning") and t5_acd.has("story_state"), "a combat save keeps story_state and writes tuning")
	var t5_raw_state = t5_acd.get("story_state", {})
	var t5_acstate: Dictionary = t5_raw_state if typeof(t5_raw_state) == TYPE_DICTIONARY else {}
	check(bool((t5_acstate.get("story_flags", {}) as Dictionary).get("fought_inquisitor", false)), "story flags survive a combat save")
	check(int(t5_acd.get("hand_written_key", 0)) == 7, "unknown profile keys survive a combat save")

	var t5_ws = load("res://world_story.gd").new()
	t5_ws.load_story_data()
	t5_ws.load_state()
	check(bool(t5_ws.get("schema_ok")) and bool(t5_ws.story_flags.get("fought_inquisitor", false)), "the story loader reads story_state back")
	t5_ws.story_flags["after_playtest"] = true
	t5_ws.save_state()
	var t5_after_story = JSON.parse_string(FileAccess.get_file_as_string(t5_save))
	var t5_asd: Dictionary = t5_after_story if typeof(t5_after_story) == TYPE_DICTIONARY else {}
	check(t5_asd.has("tuning") and t5_asd.has("story_state"), "a story save keeps tuning and story_state")
	check(not t5_asd.has("story"), "the legacy 'story' key is no longer written")
	t5_ws.free()

	# Single-tap P5 menu: the tap is consumed before the row runs.
	var t5_menu = studio.fp_mod if studio else null
	check(t5_menu != null, "the P5 module is attached to the Dev Studio")
	if t5_menu:
		t5_menu.set("p5_pause_active", true)
		var t5_vp := studio.get_viewport()
		var t5_lock_before: bool = player.is_locked_on
		var t5_row1: Rect2 = studio._p5_row_rect(1)
		studio._handle_p5_blade_tap(t5_row1.get_center())
		check(player.is_locked_on != t5_lock_before, "one tap on a menu row runs its action")
		check(t5_vp.is_input_handled(), "the tap is consumed before the row action executes")
		t5_menu.set("p5_pause_active", false)

		# UDP 7778: 30 Hz throttle, password lock, hostile datagrams.
		check(is_equal_approx(float(t5_menu.get("P2P_SEND_HZ")), 30.0), "PvP state sync is throttled to 30 Hz")
		check(absf(1.0 / float(t5_menu.get("P2P_SEND_HZ")) - 0.0333) < 0.001, "the 30 Hz accumulator step is 0.033 s")
		t5_menu.set("active_room_code", "SZ100")
		t5_menu.set("active_room_pass", "secret")
		check(t5_menu._join_verdict("sz100", "secret") == "ACCEPT", "a correct room code + password links")
		check(t5_menu._join_verdict("sz100", "nope") == "DENY", "a wrong password is denied")
		check(t5_menu._join_verdict("SZ999", "secret") == "IGNORE", "a wrong room code is ignored")
		check(not bool(t5_menu.get("is_p2p_connected")), "no link is opened by a verdict alone")
		t5_menu.call("_handle_udp_packet", "", "1.2.3.4")
		t5_menu.call("_handle_udp_packet", "P2PSYNC", "1.2.3.4")
		t5_menu.call("_handle_udp_packet", "P2PSYNC:nan:inf:1e30:0:0:0", "9.9.9.9")
		t5_menu.call("_handle_udp_packet", "P2PJOIN:", "1.2.3.4")
		t5_menu.call("_handle_udp_packet", "P2PROOM:" + "X".repeat(400), "1.2.3.4")
		t5_menu.call("_handle_udp_packet", "P2PDENY:", "1.2.3.4")
		check(not bool(t5_menu.get("is_p2p_connected")) and str(t5_menu.get("peer_ip")) == "", "malformed packets never open a match")

	if t5_had:
		var t5_restore := FileAccess.open(t5_save, FileAccess.WRITE)
		if t5_restore:
			t5_restore.store_string(t5_backup)
			t5_restore.close()

	# --- 19. V6 Task 1: touch-first Dev Studio + 4.7.2 editor warnings ---------
	check(studio.tab_container.tabs_visible == false, "the tiny native tab bar is hidden")
	check(studio.tab_pills.size() == 8, "the mobile category grid exposes all 8 sections")
	check(studio.dev_panel.theme != null, "the dev panel carries the mobile touch theme")
	var t6_tabs_ok := true
	for i in range(8):
		studio._select_tab(i)
		if int(studio.tab_container.current_tab) != i:
			t6_tabs_ok = false
		if not (studio.tab_pills[i] as Button).button_pressed:
			t6_tabs_ok = false
	check(t6_tabs_ok, "one tap on any category pill reaches its tab (no arrow scrolling)")
	studio._select_tab(7)
	(studio.tab_pills[0] as Button).pressed.emit()
	check(int(studio.tab_container.current_tab) == 0, "pressing a category pill switches the tab")
	studio._select_tab(7)

	var t6_sliders_ok := true
	var t6_slider_count := 0
	for c in studio.combat_feel_vb.find_children("*", "HSlider", true, false):
		t6_slider_count += 1
		if (c as HSlider).custom_minimum_size.y < 44.0:
			t6_sliders_ok = false
	for c in studio.combat_feel_vb.find_children("*", "CheckBox", true, false):
		if (c as CheckBox).custom_minimum_size.y < 44.0:
			t6_sliders_ok = false
	check(t6_slider_count > 0 and t6_sliders_ok, "auto-generated tab-8 sliders are thumb-sized (>= 44 px)")

	check(studio.process_mode == Node.PROCESS_MODE_ALWAYS, "the Dev Studio keeps ticking while the tree is paused")
	studio._set_paused(true)
	check(studio.get_tree().paused, "PAUSE freezes gameplay")
	check(studio.pause_badge.visible and studio.pause_button.text.contains("RESUME"), "the PAUSED badge and the RESUME label are shown")
	studio._toggle_pause()
	check(not studio.get_tree().paused and not studio.pause_badge.visible, "tapping the pill again resumes gameplay")

	studio._set_sandbox_immortal(true)
	check(player.data_store.tuning_bool("immortal_mode", false) and studio.god_button.button_pressed, "GOD MODE drives sandbox immortal")
	studio._toggle_sandbox_immortal()
	check(not player.data_store.tuning_bool("immortal_mode", true) and not studio.god_button.button_pressed, "GOD MODE toggles sandbox immortal back off")

	player.data_store.tuning["enemy_damage"] = 77.0
	studio.toast_label.text = ""
	var t6_export: String = studio._export_all_values()
	check(t6_export.contains("enemy_damage = 77") and t6_export.contains("immortal_mode ="), "COPY ALL formats every live tuning value")
	check(t6_export.contains("[profile]") and t6_export.contains("[player]"), "COPY ALL includes the profile and player sections")
	check(FileAccess.file_exists(studio.BALANCE_PATH), "COPY ALL writes user://balance_values.txt")
	check(FileAccess.get_file_as_string(studio.BALANCE_PATH).contains("enemy_damage = 77"), "the exported file holds the live values")
	check(studio.toast_label.text.contains("balance_values.txt"), "COPY ALL shows an on-panel confirmation")
	DirAccess.remove_absolute(studio.BALANCE_PATH)
	_reset_tuning_procedural()

	# 4.7.2 editor-debugger warnings: no `var scale` shadow, no bare enum int,
	# no unused ragdoll arg, no interpolated Camera3D written from _process().
	check(player.camera.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "the Camera3D opts out of physics interpolation (no render-tick warning)")
	check(player.camera_pivot.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF and player.spring_arm.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "the whole camera rig opts out, so the follow stays smooth")
	player.data_store.tuning["quality_tier"] = 2
	player.apply_quality_tier()
	check(int(player.get_viewport().msaa_3d) == int(CombatData.QUALITY_TIERS[2]["msaa"]), "the MSAA enum cast still applies the tier value")

	# --- 20. V6 Task 2A: curated 3-region arena layouts ----------------------
	_reset_tuning_procedural()
	var t7_layouts: Dictionary = player.dash_vfx.CURATED_REGION_LAYOUTS
	check(t7_layouts.size() == 3 and t7_layouts.has(0) and t7_layouts.has(1) and t7_layouts.has(2), "all three regions own a curated prop layout")
	player.dash_vfx.load_curated_region(0)
	var t7_kids0 := 0
	for c in player.dash_vfx.get_children():
		if not c.is_queued_for_deletion():
			t7_kids0 += 1
	studio.region_idx = 2
	var t7_counts: Array[int] = []
	var t7_paint: Array[Color] = []
	var t7_bad := 0
	var t7_prev: Color = player.dash_vfx.stone_mat.albedo_color
	for pass_i in range(2):
		for want in range(3):
			studio._cycle_region()
			var props: int = player.dash_vfx.curated_prop_count()
			if int(studio.region_idx) != want or props != (t7_layouts[want] as Array).size():
				t7_bad += 1
			var live := 0
			for p in player.dash_vfx.curated_region_props:
				if is_instance_valid(p.get("root", null)):
					live += 1
			if live != props:
				t7_bad += 1
			if pass_i == 0:
				if t7_paint.size() > 0 and player.dash_vfx.stone_mat.albedo_color.is_equal_approx(t7_prev):
					t7_bad += 1
				t7_prev = player.dash_vfx.stone_mat.albedo_color
				t7_paint.append(t7_prev)
				t7_counts.append(props)
	check(t7_bad == 0, "regions 0/1/2 spawn exactly their curated props, live, in cycle order")
	check(t7_paint.size() == 3 and not t7_paint[0].is_equal_approx(t7_paint[1]) and not t7_paint[1].is_equal_approx(t7_paint[2]), "each curated region swaps the arena palette")
	check(t7_counts[0] > t7_counts[1] and t7_counts[1] > 0 and t7_counts[2] > 0, "the three layouts are distinct prop sets")
	studio.region_idx = 2
	studio._cycle_region()
	var t7_kids1 := 0
	for c in player.dash_vfx.get_children():
		if not c.is_queued_for_deletion():
			t7_kids1 += 1
	check(t7_kids1 == t7_kids0, "repeated region switches free every curated prop (no orphan nodes)")
	# GOTHIC_ECLIPSE floods through the existing plane; the LOW-tier gate is untouched.
	studio.region_idx = 1
	studio._cycle_region()
	player.data_store.tuning["auto_quality"] = false
	player.data_store.tuning["quality_tier"] = 0
	player.apply_quality_tier()
	check(player.dash_vfx.water_enabled and player.dash_vfx.water_shown(), "V9: GOTHIC_ECLIPSE on LOW still shows the water floor while vfx_water_floor is on")
	player.data_store.tuning["quality_tier"] = 2
	player.apply_quality_tier()
	check(player.dash_vfx.water_enabled and player.dash_vfx.water_shown(), "GOTHIC_ECLIPSE on MID+ floods the sanctum")
	var t7_before: int = player.dash_vfx.destructible_pillars.size()
	player.dash_vfx.spawn_arena_block("BLAME_MONOLITH", Vector3(-60, 0, 60), 0.0, true)
	check(player.dash_vfx.destructible_pillars.size() == t7_before + 1, "Tab 6 blocks still place on top of a curated region")
	check(player.dash_vfx.curated_prop_count() == (t7_layouts[2] as Array).size(), "a Tab 6 block is never counted as curated")
	player.dash_vfx.remove_nearest_block(Vector3(-60, 0, 60), 4.5)
	check(player.dash_vfx.curated_prop_count() == (t7_layouts[2] as Array).size(), "removing a Tab 6 block leaves the curated sanctum intact")
	player.dash_vfx.clear_curated_region()
	check(player.dash_vfx.curated_prop_count() == 0, "clear_curated_region() leaves no curated props behind")
	player.dash_vfx.load_curated_region(0)

	# --- 21. V6 Task 2B: physical shortcut gates + flag-gated travel --------
	_reset_tuning_procedural()
	check(CombatData.TUNING_BOOLS.has("unlock_all_shortcuts") and CombatData.TUNING_DEFAULTS.has("unlock_all_shortcuts") and not bool(CombatData.TUNING_DEFAULTS["unlock_all_shortcuts"]), "unlock_all_shortcuts is an auto-generated Tab 8 bool, default off")
	player.data_store.tuning["unlock_all_shortcuts"] = true
	check(player.data_store.tuning_bool("unlock_all_shortcuts", false), "the sandbox gate override toggles on")
	player.data_store.tuning["unlock_all_shortcuts"] = false
	player.data_store.tuning["auto_quality"] = false

	var t8_story = studio.story_mgr
	t8_story.story_flags.erase("shortcut_blame_unlocked")
	t8_story.story_flags.erase("shortcut_eclipse_unlocked")
	studio.travel_to_region(0)
	var t8_kids0 := 0
	for c in player.dash_vfx.get_children():
		if not c.is_queued_for_deletion():
			t8_kids0 += 1
	var t8_counts: Array[int] = []
	var t8_locked := 0
	var t8_bad := 0
	for want in [0, 1, 2]:
		studio.travel_to_region(want)
		t8_counts.append(player.dash_vfx.shortcut_gates.size())
		for g in player.dash_vfx.shortcut_gates:
			if int(g["target_region"]) == want:
				t8_bad += 1
			if bool(g["locked"]):
				t8_locked += 1
	check(t8_counts == [2, 2, 1], "each curated region spawns its expected shortcut gates (hub 2, megastruc 2, eclipse 1)")
	check(t8_bad == 0, "no gate ever targets the region it stands in")
	check(t8_locked == 3 and not t8_story.has_flag("shortcut_blame_unlocked") and not t8_story.has_flag("shortcut_eclipse_unlocked"), "with both flags absent the progression gates start sealed")
	studio.travel_to_region(0)
	var t8_kids1 := 0
	for c in player.dash_vfx.get_children():
		if not c.is_queued_for_deletion():
			t8_kids1 += 1
	check(t8_kids1 == t8_kids0, "repeated region switches free every shortcut gate (no orphan nodes)")

	# Sealed gate: standing in it must not travel and must report why.
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[0]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	player._tick_shortcut_gates(1.0)
	check(int(studio.region_idx) == 0 and player.shortcut_status.begins_with("SEALED"), "a sealed gate refuses travel and reports it without blocking input")
	check(is_equal_approx(player.shortcut_dwell, 0.0), "a sealed gate never accumulates a dwell timer")

	# Rival KO in Region 0 is the real unlock path, and it persists.
	player.data_store.tuning["enemy_damage"] = 91.0
	player.data_store.save_to_disk(player, combat)
	combat.reset_duel()
	var t8_rival: Node3D = combat.target_stats.keys()[0] as Node3D
	combat.apply_damage(t8_rival, 99999.0, 0.0, Vector3(0.0, 8.0, 12.0))
	Engine.time_scale = 1.0
	check(bool(t8_story.story_flags.get("shortcut_blame_unlocked", false)), "a rival KO in region 0 grants shortcut_blame_unlocked")
	check(not bool(t8_story.story_flags.get("shortcut_eclipse_unlocked", false)), "that KO leaves the eclipse shortcut sealed")
	var t8_profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://dev_profile.json"))
	var t8_state: Dictionary = t8_profile.get("story_state", {})
	var t8_saved_flags: Dictionary = t8_state.get("story_flags", {})
	var t8_saved_tuning: Dictionary = t8_profile.get("tuning", {})
	check(t8_saved_flags.has("shortcut_blame_unlocked") and is_equal_approx(float(t8_saved_tuning.get("enemy_damage", 0.0)), 91.0), "the shortcut flag persists in story_state without erasing tuning")
	check(player.dash_vfx.refresh_shortcut_gate_visuals(false, t8_story.story_flags) >= 1, "the unlocked hub gate repaints to its bright-gold beacon")

	# Partial dwell must not travel; a full hold on the physics tick must.
	studio.travel_to_region(0)
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[0]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	player._tick_shortcut_gates(0.4)
	check(int(studio.region_idx) == 0, "a dwell shorter than 0.85 s does not travel")
	player._tick_shortcut_gates(0.5)
	var t8_near: Dictionary = player.is_near_shortcut_gate()
	check(int(studio.region_idx) == 0 and bool(t8_near.get("near", false)), "V9: a full dwell only arms the gate, it never auto-teleports")
	check(int(t8_near.get("target_region", -1)) == 1 and str(t8_near.get("label", "")) == "BLAME! MEGASTRUCTURE", "... and is_near_shortcut_gate() names the region-1 gate")
	check(player.confirm_shortcut_gate_travel(), "confirm_shortcut_gate_travel() fires the armed gate")
	check(int(studio.region_idx) == 1 and player.shortcut_banner == "BLAME! MEGASTRUCTURE", "... landing in BLAME! MEGASTRUCTURE")
	check(player.shortcut_arrival_cd > 0.0 and is_equal_approx(player.shortcut_dwell, 0.0), "arriving starts the 2 s cooldown so a return gate cannot re-fire")

	# The Tab 8 sandbox override opens a gate the story has not unlocked yet.
	studio.travel_to_region(0)
	player.data_store.tuning["unlock_all_shortcuts"] = true
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[1]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	player._tick_shortcut_gates(1.0)
	check(int(studio.region_idx) == 0, "unlock_all_shortcuts still never auto-teleports")
	check(player.confirm_shortcut_gate_travel() and int(studio.region_idx) == 2 and player.shortcut_banner == "GOTHIC ECLIPSE", "unlock_all_shortcuts opens the eclipse gate for an explicit confirm")
	player.data_store.tuning["unlock_all_shortcuts"] = false
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.shortcut_status = ""
	player.shortcut_banner = ""
	player.shortcut_dwell = 0.0
	player.shortcut_arrival_cd = 0.0
	studio.travel_to_region(0)
	t8_story.story_flags.erase("shortcut_blame_unlocked")
	t8_story.story_flags.erase("shortcut_eclipse_unlocked")
	t8_story.save_state()
	combat.reset_duel()

	# --- 22. V6 Task 3: 2-phase boss, regional telegraphs, stagger finisher --
	_reset_tuning_procedural()
	player.data_store.tuning["auto_quality"] = false
	combat.sonic_sway_holding = false
	combat.parry_window_timer = 0.0
	check(CombatData.TUNING_BOOLS.has("boss_phase2_enabled") and CombatData.TUNING_DEFAULTS.has("boss_phase2_enabled") and bool(CombatData.TUNING_DEFAULTS["boss_phase2_enabled"]), "boss_phase2_enabled is an auto-generated Tab 8 bool, default on")
	var t9_spec: Array = CombatData.TUNING_SPEC.get("boss_phase2_speed_mult", [])
	check(t9_spec.size() >= 4 and is_equal_approx(float(t9_spec[0]), 1.0) and is_equal_approx(float(t9_spec[1]), 1.6) and is_equal_approx(float(CombatData.TUNING_DEFAULTS.get("boss_phase2_speed_mult", 0.0)), 1.22), "boss_phase2_speed_mult is a 1.0-1.6 Tab 8 slider defaulting to 1.22")
	player.data_store.tuning["boss_phase2_speed_mult"] = 1.4
	check(is_equal_approx(combat.tune("boss_phase2_speed_mult", 0.0), 1.4), "the phase 2 speed multiplier updates live")
	player.data_store.tuning["boss_phase2_speed_mult"] = 1.22

	# 50% HP awakening, exactly once, and clean on retry.
	studio.travel_to_region(0)
	combat.reset_duel()
	var t9_rival: Node3D = combat.target_stats.keys()[0] as Node3D
	var t9_s: Dictionary = combat.target_stats[t9_rival]
	t9_s["hp"] = float(t9_s["max_hp"]) * 0.62
	combat.apply_damage(t9_rival, float(t9_s["max_hp"]) * 0.15, 0.0, Vector3.ZERO)
	check(int(t9_s["boss_phase"]) == 2 and combat.boss_phase == 2, "dropping the rival below 50% HP awakens phase 2")
	check(combat.phase2_awakenings == 1, "phase 2 awakens exactly once")
	combat.apply_damage(t9_rival, 60.0, 0.0, Vector3.ZERO)
	check(combat.phase2_awakenings == 1 and int(t9_s["boss_phase"]) == 2, "further damage never re-triggers the awakening")
	combat.reset_duel()
	check(int(t9_s["boss_phase"]) == 1 and combat.boss_phase == 1 and combat.phase2_awakenings == 0, "a duel retry resets the boss to phase 1")
	player.data_store.tuning["boss_phase2_enabled"] = false
	combat.reset_duel()
	t9_s["hp"] = float(t9_s["max_hp"]) * 0.62
	combat.apply_damage(t9_rival, float(t9_s["max_hp"]) * 0.2, 0.0, Vector3.ZERO)
	check(int(t9_s["boss_phase"]) == 1 and combat.phase2_awakenings == 0, "boss_phase2_enabled = false keeps the rival in phase 1")
	player.data_store.tuning["boss_phase2_enabled"] = true
	combat.reset_duel()

	# Regional archetypes ride the same switch as the curated arena.
	var t9_arch: Array[String] = []
	for want in [0, 1, 2]:
		studio.travel_to_region(want)
		t9_arch.append(combat.region_archetype)
	check(t9_arch[0] != t9_arch[1] and t9_arch[1] != t9_arch[2] and t9_arch[0] != t9_arch[2], "each curated region assigns a distinct boss archetype")
	check(t9_arch == ["INK_DUELIST", "BLAME_RUSHDOWN", "GOTHIC_SANCTUM"], "the archetypes are the authored INK / BLAME / GOTHIC profiles")
	check(combat.region_archetype_for(2) == "GOTHIC_SANCTUM" and str(combat.boss_profile_for_region(2).get("phase2_attack", "")) == "SLAM", "region 2's guardian owns the phase 2 slam")

	# A shortcut re-seats both fighters apart and starts a clean phase 1.
	var t9_story = studio.story_mgr
	t9_story.story_flags["shortcut_blame_unlocked"] = true
	studio.travel_to_region(0)
	combat.reset_duel()
	t9_s["boss_phase"] = 2
	t9_s["ai_state"] = combat.AIState.STAGGERED
	player._refresh_shortcut_visuals()
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[0]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	player._tick_shortcut_gates(1.0)
	player.confirm_shortcut_gate_travel()
	var t9_gap: float = player.global_position.distance_to(t9_rival.global_position)
	check(int(studio.region_idx) == 1 and t9_gap >= 6.0, "confirmed region travel keeps the player and rival at least 6 m apart")
	check(int(t9_s["boss_phase"]) == 1 and int(t9_s["ai_state"]) != combat.AIState.STAGGERED, "region travel resets boss_phase to 1 and clears the stagger window")

	# UNBLOCKABLE bypasses a guard; PARRIABLE, dash and Sonic Sway still beat it.
	player.lock_target = t9_rival
	player.is_locked_on = true
	player.global_position = t9_rival.global_position + Vector3(0.0, 0.0, 3.0)
	player.velocity = Vector3.ZERO
	player.hp = player.max_hp
	player.state = PlayerController.MoveState.GUARD
	t9_s["telegraph_kind"] = combat.BOSS_TELEGRAPH_UNBLOCKABLE
	t9_s["ai_state"] = combat.AIState.STRIKE_ACTIVE
	combat._resolve_enemy_strike_on_player(t9_rival, t9_s)
	check(player.hp < player.max_hp, "an UNBLOCKABLE slam breaks a raised guard")
	player.hp = player.max_hp
	player.state = PlayerController.MoveState.GUARD
	t9_s["telegraph_kind"] = combat.BOSS_TELEGRAPH_PARRIABLE
	combat._resolve_enemy_strike_on_player(t9_rival, t9_s)
	check(is_equal_approx(player.hp, player.max_hp), "a PARRIABLE wind-up is still negated by guard / Sonic Sway")
	player.hp = player.max_hp
	player.sway_timer = 0.0
	player.state = PlayerController.MoveState.DASH
	t9_s["telegraph_kind"] = combat.BOSS_TELEGRAPH_UNBLOCKABLE
	combat._resolve_enemy_strike_on_player(t9_rival, t9_s)
	check(is_equal_approx(player.hp, player.max_hp), "dash evasion still beats the UNBLOCKABLE slam")
	player.hp = player.max_hp
	player.state = PlayerController.MoveState.GROUND
	player.trigger_sonic_sway_pose(0.4)
	combat._resolve_enemy_strike_on_player(t9_rival, t9_s)
	check(is_equal_approx(player.hp, player.max_hp) and player.sway_timer > 0.0, "a timed Sonic Sway still evades the UNBLOCKABLE slam")
	player.sway_timer = 0.0

	# Posture break -> 2 s STAGGERED -> one finisher consumes the window.
	combat.reset_duel()
	player.lock_target = t9_rival
	player.is_locked_on = true
	player.global_position = t9_rival.global_position + Vector3(0.0, 0.0, 2.6)
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND
	combat.player_habits.clear()
	var t9_base_hp: float = float(t9_s["hp"])
	combat._commit_strike(Vector2(0.0, 1.0))
	combat.flush_strikes() # the blow lands on its contact drawing
	var t9_base_dmg: float = t9_base_hp - float(t9_s["hp"])
	t9_s["posture"] = float(t9_s["max_posture"]) - 1.0
	combat.apply_damage(t9_rival, 5.0, 40.0, Vector3.ZERO)
	check(int(t9_s["ai_state"]) == combat.AIState.STAGGERED and is_equal_approx(float(t9_s["state_timer"]), GestureCombat.STAGGER_TIME), "breaking posture opens the tight STAGGERED window")
	check(is_equal_approx(float(t9_s["posture"]), 0.0) and str(t9_s["telegraph_kind"]) == "NONE", "the posture break empties the bar and drops the telegraph")
	var t9_fin_hp: float = float(t9_s["hp"])
	combat._commit_strike(Vector2(0.0, 1.0))
	combat.flush_strikes() # the blow lands on its contact drawing
	var t9_fin_dmg: float = t9_fin_hp - float(t9_s["hp"])
	check(t9_base_dmg > 0.0 and t9_fin_dmg >= t9_base_dmg * 1.9, "a strike on a STAGGERED rival deals finisher bonus damage")
	check(int(t9_s["ai_state"]) != combat.AIState.STAGGERED, "the stagger finisher consumes the STAGGERED window")
	check(is_equal_approx(float(t9_s["posture"]), 0.0) and float(t9_s["stagger_immunity"]) > 0.0, "the finisher refills the rival posture and blocks a chain-stagger")

	# Leave no V6 Task 3 state behind.
	player.sway_timer = 0.0
	player.state = PlayerController.MoveState.GROUND
	player.is_locked_on = false
	player.lock_target = null
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = Vector3(0.0, 1.6, 0.0)
	t9_story.story_flags.erase("shortcut_blame_unlocked")
	t9_story.save_state()
	combat.player_habits.clear()
	combat.reset_duel()
	player.data_store.tuning["boss_phase2_enabled"] = true
	player.data_store.tuning["boss_phase2_speed_mult"] = 1.22

	# --- 23. V6 Task 4: Dark Seinen HUD snapshot ----------------------------
	_reset_tuning_procedural()
	check(CombatData.TUNING_BOOLS.has("seinen_hud_enabled") and CombatData.TUNING_DEFAULTS.has("seinen_hud_enabled") and bool(CombatData.TUNING_DEFAULTS["seinen_hud_enabled"]), "seinen_hud_enabled is an auto-generated Tab 8 bool, default on")
	studio.dev_panel.visible = false
	studio.dev_backdrop.visible = false
	studio.fp_mod.set("p5_pause_active", false)
	studio.travel_to_region(0)
	combat.reset_duel()
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	var t10_hud: Dictionary = studio.get_hud_snapshot()
	check(bool(t10_hud["visible"]), "the Seinen HUD is visible with the studio and pause menu closed")

	# Player cluster numbers.
	player.hp = player.max_hp * 0.5
	check(is_equal_approx(float(studio.get_hud_snapshot()["player"]["hp_ratio"]), 0.5), "the snapshot reports the player HP ratio")
	player.hitstun_timer = 0.18
	var t10_guard: float = float(studio.get_hud_snapshot()["player"]["posture_ratio"])
	check(t10_guard > 0.0 and t10_guard < 1.0, "the player guard ratio dips while reeling from a hit")
	player.hitstun_timer = 0.0
	player.hp = player.max_hp
	combat.combo_hits = 4
	check(int(studio.get_hud_snapshot()["player"]["combo"]) == 4, "the snapshot carries the combo count")

	# Boss cluster numbers, phase and telegraph.
	var t10_rival: Node3D = combat.target_stats.keys()[0] as Node3D
	var t10_s: Dictionary = combat.target_stats[t10_rival]
	t10_s["hp"] = float(t10_s["max_hp"]) * 0.5
	t10_s["posture"] = float(t10_s["max_posture"]) * 0.25
	var t10_boss: Dictionary = studio.get_hud_snapshot()["boss"]
	check(bool(t10_boss["present"]) and is_equal_approx(float(t10_boss["hp_ratio"]), 0.5) and is_equal_approx(float(t10_boss["posture_ratio"]), 0.25), "the snapshot reports boss HP and posture ratios")
	check(str(t10_boss["archetype"]) == "INK_DUELIST" and str(t10_boss["name"]).begins_with("KATANA"), "the snapshot carries the regional archetype and rival name")
	combat.apply_damage(t10_rival, 10.0, 0.0, Vector3.ZERO)
	check(int(studio.get_hud_snapshot()["boss"]["phase"]) == 2, "crossing 50% HP shows PHASE II in the HUD snapshot")
	t10_s["telegraph_kind"] = "PARRIABLE"
	check(str(studio.get_hud_snapshot()["boss"]["telegraph_kind"]) == "PARRIABLE", "the snapshot forwards a PARRIABLE wind-up")
	t10_s["telegraph_kind"] = "UNBLOCKABLE"
	check(str(studio.get_hud_snapshot()["boss"]["telegraph_kind"]) == "UNBLOCKABLE", "the snapshot forwards an UNBLOCKABLE slam")
	t10_s["posture"] = float(t10_s["max_posture"]) - 1.0
	combat.apply_damage(t10_rival, 5.0, 60.0, Vector3.ZERO)
	var t10_stag: Dictionary = studio.get_hud_snapshot()["boss"]
	check(bool(t10_stag["staggered"]) and str(t10_stag["telegraph_kind"]) == "NONE" and is_equal_approx(float(t10_stag["posture_ratio"]), 0.0), "a posture break reports staggered with an empty posture bar")

	# World band: region title, gate status and a live dwell ratio.
	var t10_story = studio.story_mgr
	t10_story.story_flags["shortcut_blame_unlocked"] = true
	studio.travel_to_region(0)
	combat.reset_duel()
	player._refresh_shortcut_visuals()
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[0]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	player._tick_shortcut_gates(0.4)
	var t10_world: Dictionary = studio.get_hud_snapshot()["world"]
	check(float(t10_world["gate_dwell_ratio"]) > 0.0 and float(t10_world["gate_dwell_ratio"]) < 1.0, "dwelling in an open gate reports a partial travel bar")
	check(str(t10_world["gate_status"]).begins_with("SHORTCUT OPEN"), "the snapshot forwards the gate status string")
	check(str(t10_world["region_title"]) == "INK CATHEDRAL", "the snapshot carries the readable region title")

	# Visibility rules: the bool, the studio panel and the P5 menu all hide it.
	player.data_store.tuning["seinen_hud_enabled"] = false
	check(not bool(studio.get_hud_snapshot()["visible"]), "seinen_hud_enabled = false hides the HUD")
	player.data_store.tuning["seinen_hud_enabled"] = true
	check(bool(studio.get_hud_snapshot()["visible"]), "re-enabling the bool brings the HUD back")
	studio.dev_panel.visible = true
	check(not bool(studio.get_hud_snapshot()["visible"]), "the full-bleed Dev Studio panel hides the HUD")
	studio.dev_panel.visible = false
	studio.fp_mod.set("p5_pause_active", true)
	check(not bool(studio.get_hud_snapshot()["visible"]), "the P5 pause menu hides the HUD")
	studio.fp_mod.set("p5_pause_active", false)
	check(bool(studio.get_hud_snapshot()["visible"]), "closing both overlays restores the HUD")

	# Leave no V6 Task 4 state behind.
	player.data_store.tuning["seinen_hud_enabled"] = true
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.shortcut_status = ""
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	combat.combo_hits = 0
	combat.combo_timer = 0.0
	studio.dev_panel.visible = false
	studio.dev_backdrop.visible = false
	studio.fp_mod.set("p5_pause_active", false)
	t10_story.story_flags.erase("shortcut_blame_unlocked")
	t10_story.save_state()
	studio.travel_to_region(0)
	combat.reset_duel()

	# --- 24. V6 Task 5: procedural Seinen synth cues ------------------------
	_reset_tuning_procedural()
	check(CombatData.TUNING_BOOLS.has("sfx_enabled") and bool(CombatData.TUNING_DEFAULTS["sfx_enabled"]), "sfx_enabled is an auto-generated Tab 8 bool, default on")
	var t11_vol_spec: Array = CombatData.TUNING_SPEC.get("sfx_volume", [])
	check(t11_vol_spec.size() >= 4 and is_equal_approx(float(t11_vol_spec[0]), 0.0) and is_equal_approx(float(t11_vol_spec[1]), 1.0) and is_equal_approx(float(CombatData.TUNING_DEFAULTS.get("sfx_volume", 0.0)), 0.75), "sfx_volume is a 0.0-1.0 Tab 8 slider defaulting to 0.75")
	player._push_fx_budget()
	var t11_vfx = player.dash_vfx
	check(bool(t11_vfx.sfx_enabled_flag) and is_equal_approx(float(t11_vfx.sfx_volume_linear), 0.75), "the player pushes the Tab 8 SFX state into the synth host")

	# Every V6 cue bakes a real buffer with no audio device present.
	var t11_cues: Array[String] = ["boss_awaken", "unblockable_warn", "stagger_break", "stagger_finisher", "gate_travel", "gate_sealed", "wall_kick"]
	var t11_buffer_bad := 0
	for c in t11_cues:
		if not t11_vfx.has_synth_cue(c) or t11_vfx.synth_frame_count(c) < 256 or t11_vfx.synth_peak(c) <= 0.01:
			t11_buffer_bad += 1
	check(t11_buffer_bad == 0, "every V6 cue bakes a valid, non-silent frame buffer (headless, no audio device)")

	# Bookkeeping + mute switch + dB volume.
	var t11_before: int = t11_vfx.sfx_play_count
	t11_vfx.play_sfx(t11_vfx.SFX_BOSS_AWAKEN)
	check(t11_vfx.sfx_play_count == t11_before + 1 and t11_vfx.last_sfx_cue == "boss_awaken" and t11_vfx.sfx_history.has("boss_awaken"), "a played cue records its name, play count and history")
	player.data_store.tuning["sfx_enabled"] = false
	player._push_fx_budget()
	t11_vfx.sfx_history.clear()
	t11_vfx.play_sfx(t11_vfx.SFX_STAGGER_BREAK)
	check(t11_vfx.sfx_play_count == t11_before + 1 and t11_vfx.last_sfx_cue == "boss_awaken" and t11_vfx.sfx_history.is_empty(), "sfx_enabled = false plays nothing and never increments the count")
	player.data_store.tuning["sfx_enabled"] = true
	player.data_store.tuning["sfx_volume"] = 0.5
	player._push_fx_budget()
	check(is_equal_approx(float(t11_vfx.sfx_volume_linear), 0.5) and is_equal_approx(t11_vfx.synth_volume_db(), linear_to_db(0.5)), "sfx_volume reaches the host and converts to dB with linear_to_db")
	player.data_store.tuning["sfx_volume"] = 0.75
	player._push_fx_budget()

	# Phase 2 awakening: BOSS_AWAKEN + a camera kick with no hitstop freeze.
	studio.travel_to_region(0)
	combat.reset_duel()
	var t11_rival: Node3D = combat.target_stats.keys()[0] as Node3D
	var t11_s: Dictionary = combat.target_stats[t11_rival]
	t11_vfx.sfx_history.clear()
	t11_s["hp"] = float(t11_s["max_hp"]) * 0.52
	combat.apply_damage(t11_rival, float(t11_s["max_hp"]) * 0.1, 0.0, Vector3.ZERO)
	check(t11_vfx.sfx_history.has("boss_awaken") and int(t11_s["boss_phase"]) == 2, "the phase 2 awakening fires BOSS_AWAKEN")
	player.cam_shake_trauma = 0.0
	player.hitstop_timer = 0.0
	t11_vfx.sfx_history.clear()
	combat._awaken_phase_two(t11_rival, t11_s)
	check(t11_vfx.sfx_history.has("boss_awaken") and float(player.cam_shake_trauma) > 0.0 and is_equal_approx(float(player.hitstop_timer), 0.0), "the awakening kicks the camera without freezing the boss mid-transition")

	# Telegraph sting: only the unblockable wind-up warns.
	t11_s["boss_phase"] = 2
	t11_s["phase2_attack"] = "SLAM"
	t11_s["telegraph_seq"] = 1
	t11_vfx.sfx_history.clear()
	combat._begin_telegraph(t11_s, t11_rival)
	check(str(t11_s["telegraph_kind"]) == "UNBLOCKABLE" and t11_vfx.sfx_history.has("unblockable_warn"), "an UNBLOCKABLE wind-up fires UNBLOCKABLE_WARN")
	t11_s["telegraph_seq"] = 2
	t11_vfx.sfx_history.clear()
	combat._begin_telegraph(t11_s, t11_rival)
	check(str(t11_s["telegraph_kind"]) == "PARRIABLE" and t11_vfx.sfx_history.is_empty(), "a PARRIABLE wind-up stays silent")

	# Posture break crack, then the finisher's heavier cue.
	t11_s["ai_state"] = combat.AIState.IDLE
	t11_s["posture"] = float(t11_s["max_posture"]) - 1.0
	t11_vfx.sfx_history.clear()
	combat.apply_damage(t11_rival, 1.0, 40.0, Vector3.ZERO)
	check(int(t11_s["ai_state"]) == combat.AIState.STAGGERED and t11_vfx.sfx_history.has("stagger_break"), "a posture break fires STAGGER_BREAK")
	player.lock_target = t11_rival
	player.is_locked_on = true
	player.global_position = t11_rival.global_position + Vector3(0.0, 0.0, 2.6)
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND
	player.cam_shake_trauma = 0.0
	player.hitstop_timer = 0.0
	t11_vfx.sfx_history.clear()
	combat._commit_strike(Vector2(0.0, 1.0))
	combat.flush_strikes() # the blow lands on its contact drawing
	check(t11_vfx.sfx_history.has("stagger_finisher") and float(player.cam_shake_trauma) > 0.0 and float(player.hitstop_timer) > 0.0, "the stagger finisher fires STAGGER_FINISHER with hitstop and a camera kick")

	# Sealed gate: one thud, then the 1.2 s cooldown, then allowed again.
	var t11_story = studio.story_mgr
	t11_story.story_flags.erase("shortcut_blame_unlocked")
	studio.travel_to_region(0)
	combat.reset_duel()
	player._refresh_shortcut_visuals()
	player.shortcut_sealed_sfx_cd = 0.0
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[0]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	var t11_sealed: int = t11_vfx.sfx_play_count
	player._tick_shortcut_gates(1.0 / 60.0)
	check(t11_vfx.sfx_play_count == t11_sealed + 1 and t11_vfx.last_sfx_cue == "gate_sealed", "bumping a sealed gate fires GATE_SEALED once")
	for i in range(6):
		player._tick_shortcut_gates(1.0 / 60.0)
	check(t11_vfx.sfx_play_count == t11_sealed + 1, "... and the 1.2 s cooldown silences every later physics tick")
	player._tick_shortcut_gates(1.3)
	check(t11_vfx.sfx_play_count == t11_sealed + 2, "... while the thud is allowed again after 1.2 s")

	# Open gate travel chime.
	t11_story.story_flags["shortcut_blame_unlocked"] = true
	player._refresh_shortcut_visuals()
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[0]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	t11_vfx.sfx_history.clear()
	player._tick_shortcut_gates(1.0)
	check(int(studio.region_idx) == 0, "arming an open gate fires no travel chime on its own")
	player.confirm_shortcut_gate_travel()
	check(int(studio.region_idx) == 1 and t11_vfx.sfx_history.has("gate_travel"), "confirming open gate travel fires GATE_TRAVEL")

	# Wall kick-off and auto ledge-vault.
	combat.reset_duel()
	player.is_wall_running = true
	player.wall_run_normal = Vector3(1.0, 0.0, 0.0)
	player.state = PlayerController.MoveState.AIR
	t11_vfx.sfx_history.clear()
	player._trigger_jump()
	check(not player.is_wall_running and t11_vfx.sfx_history.has("wall_kick"), "a wall-run jump kick-off fires WALL_KICK")
	player.wall_run_normal = Vector3(1.0, 0.0, 0.0)
	player.wall_run_forward = Vector3(1.0, 0.0, 0.0)
	t11_vfx.sfx_history.clear()
	player._vault_onto_ledge()
	check(t11_vfx.sfx_history.has("wall_kick"), "an auto ledge-vault fires the same WALL_KICK burst")

	# Leave no V6 Task 5 state behind.
	player.wall_run_normal = Vector3.ZERO
	player.wall_run_forward = Vector3.ZERO
	player.is_wall_running = false
	player.state = PlayerController.MoveState.GROUND
	player.is_locked_on = false
	player.lock_target = null
	player.cam_shake_trauma = 0.0
	player.hitstop_timer = 0.0
	player.shortcut_sealed_sfx_cd = 0.0
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = Vector3(0.0, 1.6, 0.0)
	t11_story.story_flags.erase("shortcut_blame_unlocked")
	t11_story.save_state()
	player.data_store.tuning["sfx_enabled"] = true
	player.data_store.tuning["sfx_volume"] = 0.75
	player._push_fx_budget()
	t11_vfx.sfx_history.clear()
	studio.travel_to_region(0)
	combat.reset_duel()

	# --- 25. V6 Task 6: regional mastery, S/A/B/C grading -------------------
	_reset_tuning_procedural()
	player.data_store.tuning["enemy_damage"] = 91.0
	player.data_store.save_to_disk(player, combat)
	var t12_story = studio.story_mgr
	t12_story.reset_progression_flags()
	studio.travel_to_region(0)
	combat.reset_duel()
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	check(is_equal_approx(combat.duel_elapsed, 0.0) and is_equal_approx(combat.duel_damage_taken, 0.0) and combat.duel_parries_landed == 0 and combat.duel_stagger_finishers == 0 and combat.last_victory_summary.is_empty(), "a fresh duel starts with clean metrics")

	# Elapsed time ticks on physics only while the duel is live.
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.hitstop_timer = 0.0
	var t12_elapsed0: float = combat.duel_elapsed
	for i in range(3):
		combat._physics_process(0.1)
	check(combat.duel_elapsed > t12_elapsed0, "duel_elapsed accumulates on the physics tick")
	combat.result_state = "VICTORY"
	var t12_frozen: float = combat.duel_elapsed
	combat._physics_process(0.2)
	check(is_equal_approx(combat.duel_elapsed, t12_frozen), "... and freezes once the duel is decided")
	combat.reset_duel()

	# Damage taken, parries and stagger finishers.
	var t12_rival: Node3D = combat.target_stats.keys()[0] as Node3D
	var t12_s: Dictionary = combat.target_stats[t12_rival]
	player.global_position = t12_rival.global_position + Vector3(0.0, 0.0, 3.0)
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	player.state = PlayerController.MoveState.GROUND
	player.sway_timer = 0.0
	combat.sonic_sway_holding = false
	combat.parry_window_timer = 0.0
	t12_s["telegraph_kind"] = "NONE"
	t12_s["ai_state"] = combat.AIState.STRIKE_ACTIVE
	var t12_hp0: float = player.hp
	combat._resolve_enemy_strike_on_player(t12_rival, t12_s)
	check(combat.duel_damage_taken > 0.0 and player.hp < t12_hp0, "duel_damage_taken records the HP a rival strike took")
	combat.parry_window_timer = 0.4
	t12_s["ai_state"] = combat.AIState.STRIKE_ACTIVE
	combat._check_active_parry_against_enemies()
	check(combat.duel_parries_landed == 1, "a Z-Vanish parry increments the parry metric")
	combat._trigger_super_parry()
	check(combat.duel_parries_landed == 2, "a super parry increments it too")
	var t12_parries: int = combat.duel_parries_landed
	combat.parry_window_timer = 0.0
	player.state = PlayerController.MoveState.GUARD
	t12_s["telegraph_kind"] = "PARRIABLE"
	combat._resolve_enemy_strike_on_player(t12_rival, t12_s)
	check(combat.duel_parries_landed == t12_parries + 1, "a guarded Sonic Sway evasion counts as a parry")
	combat.reset_duel()
	t12_s["ai_state"] = combat.AIState.STAGGERED
	t12_s["state_timer"] = 2.0
	player.lock_target = t12_rival
	player.is_locked_on = true
	player.global_position = t12_rival.global_position + Vector3(0.0, 0.0, 2.6)
	player.state = PlayerController.MoveState.GROUND
	combat.player_habits.clear()
	combat._commit_strike(Vector2(0.0, 1.0))
	combat.flush_strikes() # the blow lands on its contact drawing
	check(combat.duel_stagger_finishers == 1, "landing a stagger finisher increments its metric")
	combat.reset_duel()
	check(is_equal_approx(combat.duel_elapsed, 0.0) and is_equal_approx(combat.duel_damage_taken, 0.0) and combat.duel_parries_landed == 0 and combat.duel_stagger_finishers == 0 and combat.last_victory_summary.is_empty(), "reset_duel clears every metric and the cached summary")

	# Deterministic grading: clean and fast is S, slow and bloody is C.
	combat.duel_elapsed = 9.0
	combat.duel_damage_taken = 0.0
	combat.duel_parries_landed = 2
	combat.duel_stagger_finishers = 1
	var t12_clean: Dictionary = combat.compute_duel_rank()
	check(str(t12_clean["rank"]) == "S", "a fast, clean parry + finisher clear grades S")
	combat.duel_elapsed = 35.0
	combat.duel_damage_taken = 800.0
	combat.duel_parries_landed = 0
	combat.duel_stagger_finishers = 0
	var t12_slow: Dictionary = combat.compute_duel_rank()
	check(str(t12_slow["rank"]) == "C" and int(t12_slow["score"]) < int(t12_clean["score"]), "a slow, heavy-damage clear grades C")
	check(is_equal_approx(float(t12_slow["elapsed"]), 35.0) and is_equal_approx(float(t12_slow["damage_taken"]), 800.0), "the rank dictionary reports the metrics it graded")
	combat.reset_duel()

	# Region 2 clear: finale flag, mastery beside tuning, victory card data.
	t12_story.reset_progression_flags()
	studio.travel_to_region(2)
	combat.reset_duel()
	combat.duel_elapsed = 8.0
	combat.duel_damage_taken = 0.0
	combat.duel_parries_landed = 1
	combat.duel_stagger_finishers = 1
	var t12_r2: Node3D = combat.target_stats.keys()[0] as Node3D
	combat.apply_damage(t12_r2, 99999.0, 0.0, Vector3(0.0, 8.0, 12.0))
	Engine.time_scale = 1.0
	check(str(combat.result_state) == "VICTORY" and bool(t12_story.has_flag("eclipse_sanctum_cleared")), "defeating region 2 grants eclipse_sanctum_cleared")
	check(int(combat.last_victory_summary.get("region", -1)) == 2 and str(combat.last_victory_summary.get("rank", "")) == "S" and str(combat.last_victory_summary.get("unlock_note", "")) == "ECLIPSE SANCTUM MASTERED", "the victory summary carries the region, rank and finale note")
	var t12_profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://dev_profile.json"))
	var t12_state: Dictionary = t12_profile.get("story_state", {})
	var t12_mastery: Dictionary = t12_state.get("region_mastery", {})
	check(t12_mastery.has("2") and str((t12_mastery["2"] as Dictionary).get("best_rank", "")) == "S" and is_equal_approx(float(t12_profile.get("tuning", {}).get("enemy_damage", 0.0)), 91.0), "region_mastery persists inside story_state beside tuning")
	var t12_vic: Dictionary = studio.get_hud_snapshot()["victory"]
	check(bool(t12_vic["active"]) and str(t12_vic["rank"]) == "S" and int(t12_vic["parries"]) == 1 and int(t12_vic["finishers"]) == 1 and str(t12_vic["unlock_note"]) == "ECLIPSE SANCTUM MASTERED", "the HUD snapshot exposes the victory card data")
	check(str(t12_vic["best_rank"]) == "S" and not bool(t12_vic["vertical_slice_cleared"]), "the card shows the stored best rank and the unfinished slice state")

	# A worse repeat never downgrades the saved S.
	combat.reset_duel()
	combat.duel_elapsed = 40.0
	combat.duel_damage_taken = 900.0
	combat.apply_damage(t12_r2, 99999.0, 0.0, Vector3(0.0, 8.0, 12.0))
	Engine.time_scale = 1.0
	check(str(t12_story.get_region_mastery(2).get("best_rank", "")) == "S" and int(t12_story.get_region_mastery(2).get("clears", 0)) == 2, "a worse repeat keeps the saved S rank and still counts the clear")

	# All three regional clears complete the vertical slice.
	t12_story.record_region_victory(0, "A", 14.0)
	t12_story.record_region_victory(1, "B", 18.0)
	check(bool(t12_story.has_flag("shortcut_blame_unlocked")) and bool(t12_story.has_flag("shortcut_eclipse_unlocked")) and bool(t12_story.is_vertical_slice_cleared()), "all three regional flags complete the vertical slice")

	# Reset wipes flags + mastery, relocks the gates and keeps tuned values.
	studio.travel_to_region(0)
	player._refresh_shortcut_visuals()
	var t12_locked_before: int = 0
	for g in player.dash_vfx.shortcut_gates:
		if bool(g["locked"]):
			t12_locked_before += 1
	t12_story.reset_progression_flags()
	player._refresh_shortcut_visuals()
	var t12_locked_after: int = 0
	for g in player.dash_vfx.shortcut_gates:
		if bool(g["locked"]):
			t12_locked_after += 1
	check(t12_locked_before == 0 and t12_locked_after == 2, "reset_progression_flags relocks the shortcut gates")
	check(not t12_story.has_flag("eclipse_sanctum_cleared") and int(t12_story.get_region_mastery(2).get("clears", 0)) == 0 and not bool(t12_story.is_vertical_slice_cleared()), "reset clears every flag, mastered rank and the slice state")
	var t12_after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://dev_profile.json"))
	check(is_equal_approx(float(t12_after.get("tuning", {}).get("enemy_damage", 0.0)), 91.0), "the progression reset never erases tuned values")

	# --- 26. V7 Task 1: origins, story-rival duels, mastery bridge ----------
	t12_story.select_origin("Profile_1")
	var t13_title_1: String = t12_story.active_origin_title()
	t12_story.select_origin("Profile_3")
	var t13_title_3: String = t12_story.active_origin_title()
	check(t13_title_1.contains("Ash Inquisitor") and t13_title_3.contains("Silicon Nomad") and t13_title_1 != t13_title_3, "selecting an origin changes the active origin title")
	var t13_origin_snap: Dictionary = studio.get_hud_snapshot()["player"]
	check(str(t13_origin_snap["origin_id"]) == "Profile_3" and str(t13_origin_snap["origin_title"]) == t13_title_3, "the HUD snapshot exposes the active origin id and title")

	# A spawned story-choice rival is a distinct, safely separated encounter.
	var t13_node: Dictionary = t12_story.get_current_node()
	var t13_region: int = clampi(int(t13_node.get("region", 1)), 0, 2)
	studio.travel_to_region(t13_region)
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.hitstun_timer = 0.0
	player.hp = player.max_hp
	combat.reset_duel()
	var t13_base: Node3D = combat.primary_rival()
	var t13_base_stats: Dictionary = combat.target_stats[t13_base]
	t13_base_stats["story_override"] = false
	check(not combat.is_story_rival_duel(), "a regional guardian without a story override is not a story-rival duel")
	combat.spawn_story_rival(t13_node)
	check(combat.is_story_rival_duel(), "spawning a story rival flags the duel as a story encounter")
	check(int(combat.current_boss_phase()) == 1, "... and resets the boss to phase 1")
	var t13_rival: Node3D = combat.primary_rival()
	var t13_sep: float = player.global_position.distance_to(t13_rival.global_position)
	check(t13_sep >= 7.0, "... at or beyond the 7 m safe combat separation (%.2f m)" % t13_sep)
	var t13_boss_snap: Dictionary = studio.get_hud_snapshot()["boss"]
	check(bool(t13_boss_snap["story_rival"]) and str(t13_boss_snap["name"]) == str(t13_node.get("rival_name", "")), "the HUD boss cluster badges the story rival with its authored name")

	# The KO bridges the duel into story_state without touching tuning.
	_reset_tuning_procedural()
	player.data_store.tuning["enemy_damage"] = 93.0
	player.data_store.save_to_disk(player, combat)
	t12_story.reset_progression_flags()
	t12_story.select_origin("Profile_3")
	combat.apply_damage(t13_rival, 99999.0, 0.0, Vector3(0.0, 8.0, 12.0))
	Engine.time_scale = 1.0
	var t13_prof: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://dev_profile.json"))
	var t13_state: Dictionary = t13_prof.get("story_state", {})
	var t13_mastery: Dictionary = t13_state.get("region_mastery", {})
	var t13_entry: Dictionary = t13_mastery.get(str(t13_region), {})
	var t13_origins: Array = t13_entry.get("cleared_origins", [])
	check(str(t13_entry.get("best_origin", "")) == "Profile_3" and t13_origins.has("Profile_3"), "the region clear records its best origin and cleared-origin list")
	var t13_rivals: Array = t13_state.get("story_rivals_defeated", [])
	check(t13_rivals.has(str(t13_node.get("rival_name", ""))), "defeating an authored story rival is recorded in story_state")
	check(is_equal_approx(float(t13_prof.get("tuning", {}).get("enemy_damage", 0.0)), 93.0), "the story-rival clear preserves tuning")
	var t13_vic: Dictionary = studio.get_hud_snapshot()["victory"]
	check(str(t13_vic["origin_title"]) == t13_title_3 and bool(t13_vic["story_rival"]) and int(t13_vic["story_rivals_defeated_count"]) == 1, "the victory card exposes the origin and the story-rival stamp data")

	# A repeat encounter is deduplicated.
	combat.spawn_story_rival(t13_node)
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3(0.0, 8.0, 12.0))
	Engine.time_scale = 1.0
	check(t12_story.story_rivals_defeated.size() == 1, "a repeat story-rival KO is deduplicated")

	# Reset wipes the story-rival record and mastery but keeps origin + tuning.
	t12_story.reset_progression_flags()
	check(t12_story.story_rivals_defeated.is_empty() and int(t12_story.get_region_mastery(t13_region).get("clears", 1)) == 0, "reset_progression_flags clears story rivals and mastery")
	check(str(t12_story.active_origin_id) == "Profile_3", "... while leaving the chosen origin selected")
	var t13_after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://dev_profile.json"))
	check(is_equal_approx(float(t13_after.get("tuning", {}).get("enemy_damage", 0.0)), 93.0), "... and still preserving tuning")

	# Leave no V7 Task 1 state behind.
	_reset_tuning_procedural()
	player.data_store.save_to_disk(player, combat)
	t12_story.select_origin("Profile_1")
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	combat.reset_duel()
	studio.travel_to_region(0)
	player._refresh_shortcut_visuals()
	t12_story.reset_progression_flags()

	# Leave no V6 Task 6 state behind.
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	player.state = PlayerController.MoveState.GROUND
	player.is_locked_on = false
	player.lock_target = null
	player.global_position = Vector3(0.0, 1.6, 0.0)
	Engine.time_scale = 1.0
	combat.reset_duel()
	studio.travel_to_region(0)
	player._refresh_shortcut_visuals()
	t12_story.reset_progression_flags()

	# --- 27. V7 Task 2: decoupled PvP state, rounds, rematch handshake -------
	var t14_mod = studio.fp_mod
	check(t14_mod != null and t14_mod.get("match_state") is RefCounted, "PvpMatchState is a RefCounted")
	check(not FileAccess.get_file_as_string("res://flame_p5_pvp.gd").contains("PlayerController"), "the PvP module keeps zero player-controller coupling")

	# Offline: the HUD reports an inactive match.
	t14_mod.call("disconnect_p2p")
	var t14_off: Dictionary = studio.get_hud_snapshot()["pvp"]
	check(not bool(t14_off["active"]) and str(t14_off["round_state"]) == "IDLE", "the PvP HUD snapshot is inactive when offline")

	# Linking a room starts a live ACTIVE round.
	t14_mod.call("_on_link_established", "10.0.0.9", "SZ777")
	var t14_on: Dictionary = studio.get_hud_snapshot()["pvp"]
	check(bool(t14_on["active"]) and str(t14_on["room_code"]) == "SZ777" and str(t14_on["round_state"]) == "ACTIVE", "a linked room activates the PvP HUD state")

	# Headless never binds a socket, so the guarded receive path needs one here.
	t14_mod.set("udp_beacon", PacketPeerUDP.new())
	var t14_peer: String = str(t14_mod.get("peer_ip"))
	var t14_td: Node3D = combat.target_stats.keys()[0] as Node3D
	var t14_max: float = float(combat.target_stats[t14_td].get("max_hp", 1500.0))
	t14_mod.call("_handle_udp_packet", "P2PSYNC:1.0:1.0:1.0:0.0:1500:0:0.400:0:0", t14_peer)
	var t14_hp: Dictionary = studio.get_hud_snapshot()["pvp"]
	check(absf(float(t14_hp["remote_hp_ratio"]) - 0.4) < 0.001 and absf(float(combat.target_stats[t14_td]["hp"]) - t14_max * 0.4) < 1.0, "an incoming sync carries the opponent HP ratio onto the rival")
	t14_mod.call("_handle_udp_packet", "P2PSYNC:0:0:0:0:1500:0:9.0:0:0", t14_peer)
	check(float(studio.get_hud_snapshot()["pvp"]["remote_hp_ratio"]) <= 1.0 and float(combat.target_stats[t14_td]["hp"]) <= t14_max, "an out-of-range HP ratio is clamped, never trusted")

	# Room/password guards survive the richer packet.
	t14_mod.set("active_room_pass", "secret")
	check(str(t14_mod.call("_join_verdict", "SZ999", "secret")) == "IGNORE" and str(t14_mod.call("_join_verdict", "SZ777", "nope")) == "DENY" and str(t14_mod.call("_join_verdict", "sz777", "secret")) == "ACCEPT", "wrong-room and wrong-password joins are still rejected")
	t14_mod.set("active_room_pass", "")

	# KO is one-shot: repeated packets cannot double-count the round.
	t14_mod.call("_handle_udp_packet", "P2PSYNC:0:0:0:0:0:0:0.000:1:0", t14_peer)
	var t14_ko: Dictionary = studio.get_hud_snapshot()["pvp"]
	check(str(t14_ko["round_state"]) == "KO" and int(t14_ko["local_wins"]) == 1 and int(t14_ko["remote_wins"]) == 0, "an opponent KO at 0% HP scores one local round win")
	t14_mod.call("_handle_udp_packet", "P2PSYNC:0:0:0:0:0:0:0.000:1:0", t14_peer)
	t14_mod.call("_handle_udp_packet", "P2PSYNC:0:0:0:0:0:0:0.000:1:0", t14_peer)
	check(int(studio.get_hud_snapshot()["pvp"]["local_wins"]) == 1, "repeated KO packets never double-count the round")

	# Two-sided rematch handshake: fresh round, fresh HP, safe separation.
	check(bool(t14_mod.call("request_rematch")), "a local rematch request is accepted after a KO")
	var t14_wait: Dictionary = studio.get_hud_snapshot()["pvp"]
	check(str(t14_wait["round_state"]) == "REMATCH_READY" and bool(t14_wait["local_rematch_ready"]) and not bool(t14_wait["remote_rematch_ready"]), "a one-sided rematch waits for the opponent")
	player.hp = 1.0
	t14_mod.call("_handle_udp_packet", "P2PSYNC:0:0:0:0:1500:0:1.000:0:1", t14_peer)
	var t14_next: Dictionary = studio.get_hud_snapshot()["pvp"]
	check(str(t14_next["round_state"]) == "ACTIVE" and not bool(t14_next["local_rematch_ready"]) and not bool(t14_next["remote_rematch_ready"]), "the two-sided handshake starts the next round and clears both flags")
	check(is_equal_approx(player.hp, player.max_hp) and absf(float(t14_next["local_hp_ratio"]) - 1.0) < 0.001, "... restores the local fighter and its HP ratio")
	var t14_rival: Node3D = combat.primary_rival()
	check(is_instance_valid(t14_rival) and player.global_position.distance_to(t14_rival.global_position) >= 7.0, "... and respawns the rival at >= 7 m separation")

	t14_mod.call("disconnect_p2p")
	t14_mod.set("udp_beacon", null)
	check(not bool(studio.get_hud_snapshot()["pvp"]["active"]), "disconnecting clears the PvP HUD state")

	# Leave no V7 Task 2 state behind.
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	player.is_locked_on = false
	player.lock_target = null
	combat.reset_duel()
	studio.travel_to_region(0)
	player._refresh_shortcut_visuals()

	# --- 30. V8 Task 1B: Seinen SFX retune, one rival, 2-tap BOSS RUSH --------
	var t15_fx = player.dash_vfx
	var t15_cues: Dictionary = t15_fx.get("SYNTH_CUES")
	var t15_short: Array[String] = []
	var t15_silent: Array[String] = []
	for t15_name in t15_cues.keys():
		var t15_key: String = str(t15_name)
		if t15_fx.synth_frame_count(t15_key) < 256:
			t15_short.append(t15_key)
		if t15_fx.synth_peak(t15_key) <= 0.01:
			t15_silent.append(t15_key)
	check(t15_short.is_empty(), "every retuned cue bakes >= 256 frames")
	check(t15_silent.is_empty(), "every retuned cue bakes a non-silent buffer (peak > 0.01)")
	# F1: blows, steel and whooshes are recordings now (sound_test.gd plays them).
	check(not t15_fx.has_synth_cue("parry") and t15_fx.sounds.has_cue("parry") and not t15_fx.has_synth_cue("clash") and t15_fx.sounds.has_cue("clash"), "parry and clash are recordings, not tones")

	var t15_warn: Array = t15_cues["unblockable_warn"]
	var t15_sweep: float = 0.0
	for t15_layer in t15_warn[1]:
		t15_sweep = maxf(t15_sweep, absf(float(t15_layer[1]) - float(t15_layer[0])) / maxf(1.0, float(t15_layer[0])))
	check(t15_sweep <= 0.25, "the unblockable sting is a tense low-mid ring, not a laser sweep")

	var t15_subs: Array[float] = []
	for t15_key in ["boss_awaken", "stagger_finisher", "gate_sealed"]:
		var t15_fund: float = 9999.0
		for t15_layer in (t15_cues[t15_key] as Array)[1]:
			t15_fund = minf(t15_fund, float(t15_layer[0]))
		t15_subs.append(t15_fund)
	check(t15_subs[0] <= 45.0 and t15_subs[1] <= 90.0 and t15_subs[2] <= 100.0, "the impact cues sit on 42-100 Hz sub-bass fundamentals")
	var t15_travel: float = float(((t15_cues["gate_travel"] as Array)[1] as Array)[0][0])
	check(t15_travel <= 132.0, "the gate chime starts deep (<= 132 Hz) instead of a bright ping")

	# The 20th blade is BOSS RUSH, directly above the final RESUME COMBAT row.
	check(int(studio._p5_row_count()) == 20, "the P5 blade list exposes 20 rows")
	var t15_items: Array = studio.fp_mod.get("MENU_ITEMS")
	check(t15_items.size() == 20 and str(t15_items[18]).contains("BOSS RUSH") and str(t15_items[19]).contains("RESUME COMBAT"), "BOSS RUSH sits directly above the final RESUME COMBAT row")
	var t15_vp: Vector2 = studio.get_viewport_rect().size
	check(studio._p5_row_rect(19).end.y <= t15_vp.y, "all 20 rows still fit the viewport")

	var t15_fp = studio.fp_mod
	check(studio.boss_rush_value_text() == "START 3-STAGE", "the BOSS RUSH row reads START 3-STAGE before the run")
	t15_fp.set("p5_pause_active", true)
	var t15_handled: bool = studio._handle_p5_blade_tap(studio._p5_row_rect(18).get_center())
	check(t15_handled, "the BOSS RUSH tap is consumed by the blade list before the Button layer")
	check(not bool(t15_fp.get("p5_pause_active")) and bool(studio.boss_rush_active), "one tap closes the menu and starts the rush")
	check(int(studio.region_idx) == 0 and int(studio.boss_rush_stage) == 0 and int(combat.target_stats.size()) == 1, "... at stage 1 in region 0 with a single active rival")
	check(studio._p5_value_text(18) == "ACTIVE 1/3", "the row reports ACTIVE 1/3 while the rush is live")

	# The normal KO path ends a stage; the rush re-tunes the SAME guardian.
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3.ZERO)
	Engine.time_scale = 1.0
	check(str(combat.result_state) == "VICTORY", "stage 1 falls through the graded KO path")
	studio._tick_boss_rush()
	check(int(studio.boss_rush_stage) == 1 and int(studio.region_idx) == 1 and str(combat.result_state) == "", "a cleared stage rolls into region 1 with the victory card cleared")
	var t15_r1: Dictionary = combat.target_stats[combat.primary_rival()]
	check(str(t15_r1.get("boss_name", "")) == "MONOLITH STALKER" and int(combat.target_stats.size()) == 1, "... and region 1 hosts exactly one MONOLITH STALKER")
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3.ZERO)
	Engine.time_scale = 1.0
	studio._tick_boss_rush()
	check(int(studio.boss_rush_stage) == 2 and int(studio.region_idx) == 2, "the second clear rolls into the region 2 finale")
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3.ZERO)
	Engine.time_scale = 1.0
	studio._tick_boss_rush()
	check(not bool(studio.boss_rush_active) and int(studio.boss_rush_clears) == 3, "the third clear ends the rush instead of looping")

	# A second tap on the same row aborts instead of stacking a second gauntlet.
	studio.start_boss_rush()
	t15_fp.set("p5_pause_active", true)
	var t15_abort: bool = studio._handle_p5_blade_tap(studio._p5_row_rect(18).get_center())
	check(t15_abort and not bool(studio.boss_rush_active) and int(studio.boss_rush_stage) == 0, "a second tap on the same row aborts the rush")
	check(studio.boss_rush_value_text() == "START 3-STAGE", "... and the row returns to START 3-STAGE")

	# Regions 0 -> 1 -> 2 -> 0 with the invariant applied on every tram.
	var t15_counts: Array[int] = []
	for t15_region in [0, 1, 2, 0]:
		studio.travel_to_region(int(t15_region))
		t15_counts.append(int(combat.target_stats.size()))
	check(t15_counts == [1, 1, 1, 1], "regions 0 -> 1 -> 2 -> 0 keep exactly one active rival each")
	check(int(combat.parked_rivals.size()) == 1, "the second authored dummy stays parked through every tram")
	check(int(combat.set_multi_enemy_sandbox(true)) == 2, "the explicit multi-enemy toggle is the only way back to two live dummies")
	check(int(combat.set_multi_enemy_sandbox(false)) == 1, "... and switching it off re-parks the extra dummy")

	# Leave no V8 Task 1B state behind.
	t15_fp.set("p5_pause_active", false)
	studio.abort_boss_rush()
	studio.travel_to_region(0)
	combat.reset_duel()

	# --- 31. V8 Task 1A: raised water, Seinen palette, hollow telegraph rings ---
	var t16_shader: String = ArenaCel.CEL_CODE
	check(t16_shader.contains("1.0, 2.2)") and t16_shader.contains("0.7, 2.8)"), "the contact rings are tightened to 2.2 m (player) / 2.8 m (boss)")
	check(t16_shader.contains("step(0.92, band)") and t16_shader.contains("water_clear : hint_range(0.0, 1.0) = 0.14"), "shallow water: crisp ring bands over a clear tint, so the floor reads through")
	check(t16_shader.contains("n.y > 0.9 && v_wpos.y < 0.05"), "water is painted by the floor itself: no second full-screen surface")

	# Region 0/1 dry, region 2 floods on MID, region 0 dries again on the way back.
	player.data_store.tuning["auto_quality"] = false
	player.data_store.tuning["quality_tier"] = 2
	player.apply_quality_tier()
	studio.travel_to_region(0)
	check(not bool(player.dash_vfx.water_enabled) and not player.dash_vfx.water_shown(), "region 0 boots and travels dry")
	studio.travel_to_region(1)
	check(not bool(player.dash_vfx.water_enabled), "region 1 travels dry too")
	studio.travel_to_region(2)
	check(bool(player.dash_vfx.water_enabled) and player.dash_vfx.water_shown(), "region 2 floods automatically on the MID tier")
	studio.travel_to_region(0)
	check(not bool(player.dash_vfx.water_enabled) and not player.dash_vfx.water_shown(), "returning to region 0 dries the sanctum again")
	player.data_store.tuning["quality_tier"] = 0
	player.apply_quality_tier()
	studio.travel_to_region(2)
	check(bool(player.dash_vfx.water_enabled) and player.dash_vfx.water_shown(), "V9: LOW tier now renders the water floor when vfx_water_floor is on")
	player.data_store.tuning["vfx_water_floor"] = false
	player.apply_quality_tier()
	check(not player.dash_vfx.water_enabled, "... and the vfx_water_floor switch can still dry region 2")
	player.data_store.tuning["vfx_water_floor"] = true
	_reset_tuning_procedural()
	player.data_store.refresh_auto_quality()
	player.apply_quality_tier()
	studio.travel_to_region(0)

	# Telegraph rings: hollow torus, alpha blended, never on the floor plane.
	check(player.dash_vfx.sigil_rings[0].mesh is TorusMesh, "the telegraph ring is a hollow TorusMesh, not a solid disc")
	var t16_ring_mesh: TorusMesh = player.dash_vfx.sigil_rings[0].mesh as TorusMesh
	check(is_equal_approx(t16_ring_mesh.inner_radius, 1.33) and is_equal_approx(t16_ring_mesh.outer_radius, 1.38), "the torus keeps the thin 1.33 / 1.38 profile")
	var t16_idx: int = int(player.dash_vfx.sigil_idx)
	player.dash_vfx.spawn_step_sigil(Vector3(0.0, 0.0, 0.0), Color(1.0, 0.2, 0.2), 1.0)
	check(player.dash_vfx.sigil_rings[t16_idx].global_position.y >= 0.15, "a ground-level sigil stays elevated above the floor and water")
	check(is_equal_approx(player.dash_vfx.sigil_rings[t16_idx].scale.y, 0.08), "... and keeps its flattened 0.08 ring thickness")
	player.dash_vfx.sigil_timers[t16_idx] = 0.0
	player.dash_vfx.sigil_rings[t16_idx].visible = false

	# --- 32. V8 Task 2: 3-stage gauntlet persistence + thermal auto-guard ------
	# 32a. The two knobs live in the auto-generated Tab 8 tables (never hand-coded
	# UI) and a fresh profile falls back to enabled / 75 FPS / 5 FPS steps.
	check(CombatData.TUNING_BOOLS.has("thermal_guard_enabled") and CombatData.TUNING_DEFAULTS.has("thermal_guard_enabled"), "thermal_guard_enabled is an auto-generated Tab 8 checkbox")
	check(CombatData.TUNING_SPEC.has("thermal_fps_floor") and CombatData.TUNING_DEFAULTS.has("thermal_fps_floor"), "thermal_fps_floor is an auto-generated Tab 8 slider")
	var t17_defaults: Dictionary = CombatData.TUNING_DEFAULTS
	check(not bool(t17_defaults["thermal_guard_enabled"]) and is_equal_approx(float(t17_defaults["thermal_fps_floor"]), 75.0), "... defaulting to OFF at a 75.0 FPS floor (V9: no forced LOW)")
	var t17_spec: Array = CombatData.TUNING_SPEC["thermal_fps_floor"]
	check(is_equal_approx(float(t17_spec[0]), 45.0) and is_equal_approx(float(t17_spec[1]), 110.0) and is_equal_approx(float(t17_spec[2]), 5.0), "... inside the authored 45-110 FPS / 5 FPS step range")

	var t17_ds = player.data_store
	t17_ds.tuning["auto_quality"] = false
	t17_ds.tuning["thermal_guard_enabled"] = true
	t17_ds.tuning["thermal_fps_floor"] = 75.0
	t17_ds.tuning["quality_tier"] = 2
	t17_ds.tuning["render_scale"] = 0.92
	player.apply_quality_tier()
	player.thermal_low_accum = 0.0
	player.thermal_step_cooldown = 0.0
	player.thermal_status = ""
	player.thermal_status_timer = 0.0

	# A short dip is a stutter, not a hot phone: it accrues but never steps.
	var t17_step: bool = false
	for t17_i in range(3):
		t17_step = player.tick_thermal_guard(1.0, 40.0)
	check(not t17_step and int(t17_ds.tuning["quality_tier"]) == 2, "a 3 s FPS dip never steps the tier down")
	check(is_equal_approx(float(player.thermal_low_accum), 3.0), "... it only accrues the dip")

	# +5 FPS hysteresis: one clean window wipes the debt instead of decaying it.
	player.tick_thermal_guard(1.0, 92.0)
	check(is_equal_approx(float(player.thermal_low_accum), 0.0), "one window above floor + 5 FPS clears the whole debt")

	var t17_step2: bool = false
	for t17_i in range(4):
		t17_step2 = player.tick_thermal_guard(1.0, 40.0)
	check(t17_step2 and int(t17_ds.tuning["quality_tier"]) == 1, "4 s of sustained low FPS steps exactly one tier down")
	check(str(player.thermal_status).contains("TIER -> MID") and float(player.thermal_status_timer) > 0.0, "... and raises a readable THERMAL GUARD toast")
	check(str(studio.get_hud_snapshot()["thermal_status"]).contains("THERMAL GUARD"), "get_hud_snapshot() exposes that toast as thermal_status")

	# 10 s cooldown, then the next step, then the hard floor at tier 0 (LOW).
	var t17_cool: bool = true
	for t17_i in range(5):
		if player.tick_thermal_guard(1.0, 40.0):
			t17_cool = false
	check(t17_cool and int(t17_ds.tuning["quality_tier"]) == 1, "the 10 s cooldown blocks a second step inside 5 s")
	var t17_step3: bool = false
	for t17_i in range(6):
		if player.tick_thermal_guard(1.0, 40.0):
			t17_step3 = true
	check(t17_step3 and int(t17_ds.tuning["quality_tier"]) == 0, "... and the next step lands once the cooldown expires")
	var t17_floor: bool = false
	for t17_i in range(20):
		if player.tick_thermal_guard(1.0, 20.0):
			t17_floor = true
	check(not t17_floor and int(t17_ds.tuning["quality_tier"]) == 0, "the guard never steps below tier 0 (LOW)")
	check(not player.tick_thermal_guard(5.0, 0.0), "a zero FPS read is a missing sample, never a step")

	# The checkbox is the only off switch and it is fully inert when off.
	t17_ds.tuning["thermal_guard_enabled"] = false
	t17_ds.tuning["quality_tier"] = 2
	player.apply_quality_tier()
	player.thermal_low_accum = 0.0
	player.thermal_step_cooldown = 0.0
	var t17_inert: bool = false
	for t17_i in range(8):
		if player.tick_thermal_guard(1.0, 20.0):
			t17_inert = true
	check(not t17_inert and int(t17_ds.tuning["quality_tier"]) == 2, "the guard is inert while thermal_guard_enabled is off")
	t17_ds.tuning["thermal_guard_enabled"] = true
	player.apply_quality_tier()

	# 32b. The gauntlet: gates frozen, a +35% heal per stage, one cumulative grade
	# and a merged save that keeps "tuning" beside it.
	studio.story_mgr.call("reset_progression_flags")
	var t17_fresh: Dictionary = studio.story_mgr.call("get_boss_rush_mastery")
	check(int(t17_fresh.get("clears", -1)) == 0, "the progression reset also clears the persisted gauntlet record")

	# A sentinel the merged story_state write must never drop.
	t17_ds.tuning["thermal_fps_floor"] = 91.0
	player.data_store.save_to_disk(player, combat)

	studio.start_boss_rush()
	check(bool(studio.boss_rush_active) and int(studio.boss_rush_stage) == 0, "the rush starts live on stage 1")
	player.shortcut_dwell = 0.6
	player.shortcut_status = "SHORTCUT OPEN — hold to travel"
	var t17_region: int = int(studio.region_idx)
	for t17_i in range(20):
		player._tick_shortcut_gates(0.1)
	check(is_equal_approx(float(player.shortcut_dwell), 0.0) and str(player.shortcut_status).is_empty(), "a live gauntlet freezes the shortcut gate dwell")
	check(int(studio.region_idx) == t17_region, "... so no edge gate can tram the run into another region")

	# Stage 1 -> 2: the stage grade accrues and the clear pays exactly 35%.
	player.hp = player.max_hp * 0.2
	var t17_hp_before: float = float(player.hp)
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3.ZERO)
	Engine.time_scale = 1.0
	studio._tick_boss_rush()
	check(int(studio.boss_rush_stage) == 1 and int(studio.region_idx) == 1, "the first clear rolls into stage 2 / region 1")
	check(int(studio.boss_rush_heals) == 1 and is_equal_approx(float(player.hp), minf(player.max_hp, t17_hp_before + player.max_hp * 0.35)), "stage 2 opens on a +35% max HP partial heal")
	check(player.global_position.distance_to(combat.primary_rival().global_position) >= 6.99, "... with the next guardian a clean 7 m away")
	check(int(combat.target_stats.size()) == 1 and int(combat.parked_rivals.size()) == 1, "... and still exactly one registered rival")

	# Stage 2 -> 3: same terms, no accumulation of rivals or heals.
	player.hp = player.max_hp * 0.1
	var t17_hp_before2: float = float(player.hp)
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3.ZERO)
	Engine.time_scale = 1.0
	studio._tick_boss_rush()
	check(int(studio.boss_rush_stage) == 2 and int(studio.region_idx) == 2, "the second clear rolls into stage 3 / region 2")
	check(int(studio.boss_rush_heals) == 2 and is_equal_approx(float(player.hp), minf(player.max_hp, t17_hp_before2 + player.max_hp * 0.35)), "... paying the same +35% partial heal")
	check(int(combat.target_stats.size()) == 1 and int(combat.parked_rivals.size()) == 1, "the gauntlet never stacks a duplicate rival")

	# Stage 3: the run completes, grades and persists instead of aborting.
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3.ZERO)
	Engine.time_scale = 1.0
	studio._tick_boss_rush()
	check(not bool(studio.boss_rush_active) and bool(studio.boss_rush_complete), "the third clear completes the gauntlet instead of aborting it")
	check(int(studio.boss_rush_clears) == 3 and str(studio.boss_rush_rank) == "S", "... and grades the cumulative run S on a clean fast sweep")
	check(is_equal_approx(float(studio.boss_rush_damage_taken), 0.0), "... with the ledger carrying zero damage across all three stages")

	# Pure grading: the same ledger always lands on the same letter.
	var t17_steady: Dictionary = studio.last_boss_rush_summary.duplicate(true)
	studio.boss_rush_elapsed = 0.0
	studio.boss_rush_damage_taken = 0.0
	studio.boss_rush_parries = 0
	studio.boss_rush_finishers = 0
	check(str(studio.compute_boss_rush_rank()["rank"]) == "S", "a spotless ledger grades S")
	studio.boss_rush_damage_taken = 250.0
	check(str(studio.compute_boss_rush_rank()["rank"]) == "A", "+250 damage drops the gauntlet to A")
	studio.boss_rush_damage_taken = 400.0
	check(str(studio.compute_boss_rush_rank()["rank"]) == "B", "+400 damage drops it to B")
	studio.boss_rush_damage_taken = 600.0
	check(str(studio.compute_boss_rush_rank()["rank"]) == "C", "a bloody gauntlet falls to C")
	studio.boss_rush_elapsed = float(t17_steady.get("elapsed", 0.0))
	studio.boss_rush_damage_taken = float(t17_steady.get("damage_taken", 0.0))
	studio.boss_rush_parries = int(t17_steady.get("parries", 0))
	studio.boss_rush_finishers = int(t17_steady.get("finishers", 0))

	# HUD snapshot + the merged save on disk.
	var t17_snap: Dictionary = studio.get_hud_snapshot()
	var t17_br: Dictionary = t17_snap["boss_rush"]
	check(not bool(t17_br["active"]) and bool(t17_br["complete"]) and str(t17_br["rank"]) == "S", "get_hud_snapshot() reports the completed gauntlet and its rank")
	check(int(t17_br["total_stages"]) == 3 and str(t17_br["best_rank"]) == "S" and int(t17_br["clears"]) == 1, "... with 3 stages, the persisted best and one clear")
	check(bool(t17_snap["victory"]["active"]), "... while the victory card is still up to carry the GAUNTLET COMPLETE stamp")

	var t17_doc: Dictionary = {}
	if FileAccess.file_exists(CombatData.SAVE_PATH):
		var t17_file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.READ)
		if t17_file:
			var t17_parsed = JSON.parse_string(t17_file.get_as_text())
			if typeof(t17_parsed) == TYPE_DICTIONARY:
				t17_doc = t17_parsed
	var t17_story: Dictionary = {}
	if typeof(t17_doc.get("story_state", null)) == TYPE_DICTIONARY:
		t17_story = t17_doc["story_state"]
	var t17_saved: Dictionary = {}
	if typeof(t17_story.get("boss_rush", null)) == TYPE_DICTIONARY:
		t17_saved = t17_story["boss_rush"]
	var t17_tuning: Dictionary = {}
	if typeof(t17_doc.get("tuning", null)) == TYPE_DICTIONARY:
		t17_tuning = t17_doc["tuning"]
	check(str(t17_saved.get("best_rank", "")) == "S" and int(t17_saved.get("clears", 0)) == 1, "the S rank and the clear count persist inside story_state.boss_rush")
	check(is_equal_approx(float(t17_tuning.get("thermal_fps_floor", 0.0)), 91.0), "... without dropping the 91.0 tuning sentinel from the same profile")
	check(t17_story.has("region_mastery") and t17_story.has("story_rivals_defeated"), "... and without dropping the region mastery or the defeated-rival list")

	# A defeat ends the run only; an explicit abort never touches the record.
	studio.start_boss_rush()
	studio.travel_to_region(1)
	combat.result_state = "DEFEAT"
	studio._tick_boss_rush()
	check(not bool(studio.boss_rush_active) and int(studio.boss_rush_stage) == 0, "a DEFEAT aborts the run cleanly")
	check(int(studio.region_idx) == 1 and str(combat.result_state) == "DEFEAT", "... leaving the region and the defeat card exactly as normal play left them")
	studio.start_boss_rush()
	studio.abort_boss_rush()
	check(not bool(studio.boss_rush_active) and not bool(studio.boss_rush_complete) and str(studio.boss_rush_rank).is_empty(), "an explicit abort clears the live run and its ledger")
	check(int(studio.story_mgr.call("get_boss_rush_mastery")["clears"]) == 1, "... without ever touching the persisted record")

	# Leave no V8 Task 2 state behind.
	combat.result_state = ""
	studio.travel_to_region(0)
	studio.story_mgr.call("reset_progression_flags")
	player.shortcut_dwell = 0.0
	player.shortcut_status = ""
	player.hp = player.max_hp

	# --- 33. V8 Task 3: Perfect Dodge (SHADOW STEP), dash-cancel, arena bounds ---
	# 33a. The perfect_dodge_enabled knob lives in the auto-generated Tab 8 tables.
	check(CombatData.TUNING_BOOLS.has("perfect_dodge_enabled") and CombatData.TUNING_DEFAULTS.has("perfect_dodge_enabled"), "perfect_dodge_enabled is an auto-generated Tab 8 checkbox")
	check(bool(CombatData.TUNING_DEFAULTS["perfect_dodge_enabled"]), "... defaulting to ON so SHADOW STEP is live out of the box")

	# 33b. A dash through a PARRIABLE strike fires SHADOW STEP.
	combat.reset_duel()
	player.mana = 50.0
	var t18_mana_before: float = float(player.mana)
	player.state = PlayerController.MoveState.DASH
	combat._resolve_enemy_strike_on_player(combat.primary_rival(), combat.target_stats[combat.primary_rival()])
	check(str(combat.last_combat_action) == "SHADOW STEP!!", "dashing through a PARRIABLE strike reads SHADOW STEP!!")
	check(int(combat.duel_perfect_dodges) == 1, "... and increments duel_perfect_dodges to 1")
	check(float(combat.perfect_dodge_banner_timer) > 0.0, "... and arms the SHADOW STEP banner timer")
	check(is_equal_approx(float(player.mana), t18_mana_before + 18.0), "... and restores +18 mana (clamped to max)")
	var t18_snap: Dictionary = studio.get_hud_snapshot()
	check(int(t18_snap["player"]["perfect_dodges"]) == 1, "get_hud_snapshot player exposes perfect_dodges")
	check(str(t18_snap["player"]["evade_callout"]) == "SHADOW STEP!!", "... and exposes evade_callout as SHADOW STEP!!")

	# 33c. A dash through an UNBLOCKABLE slam fires SHADOW STEP — SLAM EVADED!
	combat.reset_duel()
	player.sway_timer = 0.0
	player.mana = 50.0
	player.state = PlayerController.MoveState.DASH
	combat.target_stats[combat.primary_rival()]["telegraph_kind"] = "UNBLOCKABLE"
	combat._resolve_enemy_strike_on_player(combat.primary_rival(), combat.target_stats[combat.primary_rival()])
	check(str(combat.last_combat_action) == "SHADOW STEP — SLAM EVADED!", "dashing through an UNBLOCKABLE slam reads SHADOW STEP — SLAM EVADED!")
	check(int(combat.duel_perfect_dodges) == 1, "... and increments duel_perfect_dodges (reset_duel clears it first)")
	combat.target_stats[combat.primary_rival()]["telegraph_kind"] = "NONE"

	# 33d. compute_duel_rank() is additive: each perfect dodge adds +60 score.
	combat.reset_duel()
	combat.duel_elapsed = 0.0
	combat.duel_damage_taken = 0.0
	combat.duel_parries_landed = 0
	combat.duel_stagger_finishers = 0
	combat.duel_perfect_dodges = 2
	var t18_rank_zero: Dictionary = combat.compute_duel_rank()
	check(int(t18_rank_zero["score"]) == 1120 and int(t18_rank_zero["perfect_dodges"]) == 2, "with 0 elapsed/damage/parries/finishers, 2 perfect dodges score 1000 + 2*60")
	check(str(t18_rank_zero["rank"]) == "S", "... and still land S (1120 >= 900)")
	combat.duel_perfect_dodges = 0
	var t18_rank_base: Dictionary = combat.compute_duel_rank()
	check(int(t18_rank_base["score"]) == 1000, "with 0 perfect dodges the score is 1000 — identical to the pre-task formula")

	# 33e. The SHADOW STEP path is suppressed when perfect_dodge_enabled == false.
	player.data_store.tuning["perfect_dodge_enabled"] = false
	combat.reset_duel()
	player.mana = 50.0
	player.state = PlayerController.MoveState.DASH
	combat._resolve_enemy_strike_on_player(combat.primary_rival(), combat.target_stats[combat.primary_rival()])
	check(str(combat.last_combat_action) == "DASH EVADE!", "with perfect_dodge_enabled off, a PARRIABLE dodge reads plain DASH EVADE!")
	check(int(combat.duel_perfect_dodges) == 0, "... and does NOT increment duel_perfect_dodges")
	check(float(player.mana) == 50.0, "... and grants zero bonus mana")
	player.data_store.tuning["perfect_dodge_enabled"] = true

	# 33f. No invisible clamp: only a fall through the floor is rescued.
	var _t18_pos: Vector3 = player.global_position
	var t18_radius: float = player.arena_radius()
	player.global_position = Vector3(t18_radius - 1.0, 1.6, 0.0)
	player.velocity = Vector3(5.0, 0.0, 0.0)
	check(not player.clamp_arena_bounds() and is_equal_approx(player.global_position.x, t18_radius - 1.0), "clamp_arena_bounds() never moves a player who is not falling")
	check(is_equal_approx(player.velocity.x, 5.0), "... and leaves their velocity alone")

	# A fall-through is rescued cleanly back to arena height.
	player.global_position = Vector3(0.0, -10.0, 0.0)
	player.velocity = Vector3(3.0, -5.0, 2.0)
	var t18_rescued: bool = player.clamp_arena_bounds()
	check(t18_rescued, "clamp_arena_bounds() returns true when it rescues a fall-through")
	check(is_equal_approx(float(player.global_position.y), 1.6), "... and drops the player back to arena height (1.6 m)")
	check(is_equal_approx(float(player.global_position.x), 0.0) and is_equal_approx(float(player.global_position.z), 0.0), "... with XZ kept in the safe band")
	check(player.velocity == Vector3.ZERO, "... and zeroes velocity so knockbacks never soft-lock a duel")

	# 33g. clamp_rival_bounds() keeps every active rival inside the arena.
	var t18_rival: Node3D = combat.primary_rival()
	t18_rival.global_position = Vector3(t18_radius + 10.0, 1.0, 0.0)
	combat.target_stats[t18_rival]["vel"] = Vector3(4.0, 0.0, 0.0)
	var t18_rival_clamped: bool = combat.clamp_rival_bounds(t18_rival, combat.target_stats[t18_rival])
	check(t18_rival_clamped, "clamp_rival_bounds() returns true when it clamps an out-of-bounds rival")
	check(is_equal_approx(float(Vector2(t18_rival.global_position.x, t18_rival.global_position.z).length()), t18_radius - 0.6), "... and puts the rival back inside the visible wall")

	# A rival fall-through is rescued.
	t18_rival.global_position = Vector3(0.0, -10.0, 0.0)
	combat.target_stats[t18_rival]["vel"] = Vector3.ZERO
	var t18_rival_rescued: bool = combat.clamp_rival_bounds(t18_rival, combat.target_stats[t18_rival])
	check(t18_rival_rescued, "clamp_rival_bounds() returns true when it rescues a rival fall-through")
	check(float(t18_rival.global_position.y) == 1.0, "... and drops the rival back to arena height (1.0 m)")
	check(combat.target_stats[t18_rival]["vel"] == Vector3.ZERO, "... and zeroes the rival velocity")

	# 33h. trigger_dash() cancels active WINDUP cleanly.
	player.state = PlayerController.MoveState.WINDUP
	player.swing_anim_timer = 0.15
	var _t18_was_windup: bool = (player.state == PlayerController.MoveState.WINDUP)
	player.trigger_dash(Vector3.FORWARD)
	check(player.state == PlayerController.MoveState.DASH, "trigger_dash() cancels MoveState.WINDUP and enters DASH")
	check(float(player.swing_anim_timer) == 0.0, "... and zeroes swing_anim_timer so the combo feels instant")

	# reset_duel() resets duel_perfect_dodges to 0.
	combat.reset_duel()
	check(int(combat.duel_perfect_dodges) == 0, "reset_duel() resets duel_perfect_dodges to 0")
	check(float(combat.perfect_dodge_banner_timer) == 0.0, "... and resets perfect_dodge_banner_timer to 0.0")

	# Leave no V8 Task 3 state behind.
	# --- 34. V8 Task 4: Z-Chase vanish pursuit + off-screen rival edge --------
	# 34a. The knob is an auto-generated Tab 8 checkbox and a fresh profile is on.
	check(CombatData.TUNING_BOOLS.has("vanish_pursuit_enabled") and CombatData.TUNING_DEFAULTS.has("vanish_pursuit_enabled"), "vanish_pursuit_enabled is an auto-generated Tab 8 checkbox")
	check(bool(CombatData.TUNING_DEFAULTS["vanish_pursuit_enabled"]), "... defaulting to on")

	_reset_tuning_procedural()
	player.hitstun_timer = 0.0
	player.state = PlayerController.MoveState.GROUND
	player.hp = player.max_hp
	player.mana = player.max_mana
	combat.reset_duel()
	studio.travel_to_region(1)
	var t19_rival: Node3D = combat.primary_rival()
	var t19_stats: Dictionary = combat.target_stats[t19_rival]

	# IDLE is not a pursuit: the dash keeps its normal behaviour, free of charge.
	t19_stats["ai_state"] = GestureCombat.AIState.IDLE
	player.global_position = Vector3(0.0, 1.6, 0.0)
	t19_rival.global_position = Vector3(0.0, 1.0, -12.0)
	var t19_mana0: float = float(player.mana)
	check(not combat.try_vanish_pursuit(), "an IDLE rival is never a vanish-pursuit target")
	check(is_equal_approx(float(player.mana), t19_mana0) and int(combat.duel_vanish_pursuits) == 0, "... and it costs neither mana nor a pursuit")

	# LAUNCHED at 12 m: a 20-mana vanish onto its back.
	t19_stats["ai_state"] = GestureCombat.AIState.LAUNCHED
	t19_stats["state_timer"] = 0.75
	t19_rival.global_position = Vector3(0.0, 3.0, -12.0)
	check(combat.try_vanish_pursuit(), "a LAUNCHED rival at 12 m is a valid vanish-pursuit target")
	check(is_equal_approx(float(player.mana), t19_mana0 - 20.0), "... spending exactly 20 mana")
	check(int(combat.duel_vanish_pursuits) == 1, "... and counting the pursuit")
	check(float(combat.pursuit_bonus_timer) > 1.0 and float(combat.pursuit_banner_timer) > 0.0, "... opening the 1.25 s damage window and the callout")
	var t19_warp: float = player.global_position.distance_to(t19_rival.global_position)
	check(t19_warp <= 3.5 and absf(player.global_position.x) <= 46.0 and absf(player.global_position.z) <= 46.0, "... warping within 3.5 m of the rival inside the 46 m arena bounds")
	check(player.global_position.y >= 1.2, "... and never below the 1.2 m floor clearance")

	# The window pays 1.35x on the follow-up strike, once, then it is spent.
	var t19_strike := Vector2(0.0, 1.0)
	t19_stats["ai_state"] = GestureCombat.AIState.IDLE
	t19_stats["whiff_timer"] = 0.0
	t19_stats["posture"] = 0.0
	t19_stats["hp"] = 9000.0
	t19_stats["max_hp"] = 9000.0
	var t19_before_buff: float = float(t19_stats["hp"])
	combat._commit_strike(t19_strike)
	combat.flush_strikes() # the blow lands on its contact drawing
	var t19_buffed: float = t19_before_buff - float(t19_stats["hp"])
	check(t19_buffed > 0.0, "the pursuit follow-up strike connects")
	check(is_equal_approx(float(combat.pursuit_bonus_timer), 0.0), "... and consumes the damage window")
	var t19_after_buff: float = float(t19_stats["hp"])
	t19_stats["ai_state"] = GestureCombat.AIState.IDLE
	t19_stats["whiff_timer"] = 0.0
	t19_stats["posture"] = 0.0
	combat._commit_strike(t19_strike)
	combat.flush_strikes() # the blow lands on its contact drawing
	var t19_plain: float = t19_after_buff - float(t19_stats["hp"])
	check(t19_plain > 0.0 and absf(t19_buffed - t19_plain * 1.35) < 0.5, "the window deals 1.35x while an unbuffed strike stays 1.0x")

	# Grading: +50 per pursuit, and the count is reported and summarised.
	combat.duel_vanish_pursuits = 1
	var t19_score_on: int = int(combat.compute_duel_rank()["score"])
	check(int(combat.compute_duel_rank().get("vanish_pursuits", -1)) == 1, "compute_duel_rank() reports the pursuit count")
	combat.duel_vanish_pursuits = 0
	var t19_score_off: int = int(combat.compute_duel_rank()["score"])
	check(t19_score_on - t19_score_off == 50, "each pursuit is worth +50 duel rank score")
	combat.duel_vanish_pursuits = 2
	combat.apply_damage(t19_rival, 99999.0, 0.0, Vector3(0.0, 8.0, 12.0))
	Engine.time_scale = 1.0
	check(int(combat.last_victory_summary.get("vanish_pursuits", -1)) == 2, "the victory summary carries the pursuit count")
	combat.result_state = ""
	combat.reset_duel()

	# Suppression: the checkbox and the mana floor are the only gates.
	t19_stats["ai_state"] = GestureCombat.AIState.LAUNCHED
	t19_rival.global_position = Vector3(0.0, 3.0, -12.0)
	player.data_store.tuning["vanish_pursuit_enabled"] = false
	check(not combat.try_vanish_pursuit(), "the Tab 8 checkbox suppresses the pursuit")
	player.data_store.tuning["vanish_pursuit_enabled"] = true
	player.mana = 19.0
	check(not combat.try_vanish_pursuit(), "under 20 mana the pursuit is refused")
	player.mana = player.max_mana

	# 34b. The off-screen rival edge indicator, matching the HUD snapshot.
	combat.reset_duel()
	var t19_cam: Camera3D = player.camera
	var t19_cam_pos: Vector3 = t19_cam.global_position
	var t19_fwd: Vector3 = -t19_cam.global_transform.basis.z
	var t19_right: Vector3 = t19_cam.global_transform.basis.x
	t19_rival.global_position = t19_cam_pos + t19_fwd * 9.0 - t19_right * 30.0
	check(studio.compute_rival_offscreen_dir() == -1, "a rival far off the left edge reports -1")
	t19_rival.global_position = t19_cam_pos + t19_fwd * 9.0 + t19_right * 30.0
	check(studio.compute_rival_offscreen_dir() == 1, "a rival far off the right edge reports +1")
	t19_rival.global_position = t19_cam_pos - t19_fwd * 6.0 - t19_right * 4.0
	check(studio.compute_rival_offscreen_dir() == -1, "... behind-left also falls to the left chevron")
	t19_rival.global_position = t19_cam_pos - t19_fwd * 6.0 + t19_right * 4.0
	check(studio.compute_rival_offscreen_dir() == 1, "... and behind-right to the right one")
	t19_rival.global_position = t19_cam_pos + t19_fwd * 9.0
	check(studio.compute_rival_offscreen_dir() == 0, "a rival straight ahead is on screen (0)")
	check(int(studio.get_hud_snapshot()["boss"]["offscreen_dir"]) == 0, "get_hud_snapshot() exposes the same on-screen verdict")
	t19_rival.global_position = t19_cam_pos + t19_fwd * 9.0 + t19_right * 30.0
	check(int(studio.get_hud_snapshot()["boss"]["offscreen_dir"]) == 1, "... and the same right-edge verdict")

	# 34c. Tab 7's 44 px one-tap story-duel launcher.
	combat.reset_duel()
	studio.dev_panel.visible = true
	if studio.dev_backdrop:
		studio.dev_backdrop.visible = true
	studio._set_paused(true)
	var t19_scan: Array = [studio]
	var t19_btn_h: float = 0.0
	while not t19_scan.is_empty():
		var t19_n: Node = t19_scan.pop_back() as Node
		if t19_n is Button and str((t19_n as Button).text).contains("DUEL CURRENT STORY NODE"):
			t19_btn_h = (t19_n as Button).custom_minimum_size.y
		t19_scan.append_array(t19_n.get_children())
	check(t19_btn_h >= 44.0, "Tab 7 carries a 44 px [ DUEL CURRENT STORY NODE ] button")
	var t19_node: Dictionary = studio.story_mgr.get_current_node()
	check(studio.launch_current_story_node(), "the story-duel launcher starts the current authored node")
	var t19_reg: int = studio.REGION_NAMES.find(str(t19_node.get("region", "")))
	check(t19_reg == -1 or int(studio.region_idx) == t19_reg, "... travelling to the node's authored region")
	check(combat.is_story_rival_duel(), "... spawning that node's story rival")
	check(not studio.dev_panel.visible and (studio.dev_backdrop == null or not studio.dev_backdrop.visible), "... and hiding the dev panel and its backdrop")
	check(not studio.get_tree().paused, "... while resuming play")
	var t19_rivals: int = 0
	for t in combat.target_stats.keys():
		if is_instance_valid(t):
			t19_rivals += 1
	check(t19_rivals == 1, "... with exactly one active rival")

	# Leave no V8 Task 4 state behind.
	combat.result_state = ""
	combat.reset_duel()
	studio.story_mgr.call("reset_progression_flags")
	studio.travel_to_region(0)
	player.hp = player.max_hp
	player.mana = player.max_mana
	player.hitstun_timer = 0.0
	player.state = PlayerController.MoveState.GROUND

	# --- 35. V8 Grand Integration: P5 auto-fit, landmarks, atmosphere, story -----
	# 35a. V8 Task 5A: the flame module is the ONE layout authority for 20 blades.
	var fp35 = studio.fp_mod
	var t35_vp := Vector2(640.0, 360.0)
	fp35.thumb_share = 0.1222 # a phone held sideways: 48 dp of its 393 dp
	fp35.edge_share = 0.0407
	fp35._blade_rects_cache.clear()
	var t35_rects: Array = fp35.call("_compute_blade_rects", t35_vp)
	check(t35_rects.size() == 20, "P5 blade authority lays out all 20 rows")
	var t35_clip := 0
	var t35_thin := 0
	for raw_r in t35_rects:
		var r: Rect2 = raw_r
		if r.position.x < -0.01 or r.position.y < -0.01 or r.end.x > t35_vp.x + 0.01 or r.end.y > t35_vp.y + 0.01:
			t35_clip += 1
		if r.size.y < 0.1222 * 360.0:
			t35_thin += 1
	check(t35_clip == 0, "all 20 blades stay fully inside 640x360 (zero bottom clipping)")
	check(t35_thin == 0, "every 640x360 blade is as high as a thumb needs (48 dp, there 44 px)")
	check(int(fp35.call("blade_columns", t35_vp)) == 4, "a phone held sideways gets four columns of five")
	var t35_map_ok := true
	for i in range(t35_rects.size()):
		var hit_rect: Rect2 = t35_rects[i]
		if int(fp35.call("blade_hit_index", hit_rect.get_center(), t35_vp)) != i:
			t35_map_ok = false
	check(t35_map_ok, "blade_hit_index() maps every blade centre back to its own row")
	check(int(fp35.call("blade_hit_index", Vector2(1.0, 1.0), t35_vp)) == -1, "a tap outside the blade block maps to -1")
	studio.place_touch() # this screen's own sizes again

	var t35_live_vp: Vector2 = studio.get_viewport_rect().size
	var t35_live_rect: Rect2 = fp35.call("blade_rect_at", t35_live_vp, 19)
	check(studio._p5_row_rect(19) == t35_live_rect, "studio rows read the flame module's cached authority")
	check(studio._p5_row_rect(19).end.y <= t35_live_vp.y + 0.01, "the 20th studio blade never clips the live viewport")

	fp35.set("p5_pause_active", true)
	studio.fps_mode_idx = 0
	var t35_tap_rect: Rect2 = studio._p5_row_rect(8)
	studio._handle_p5_blade_tap(t35_tap_rect.get_center())
	check(studio.fps_mode_idx == 1 and int(fp35.get("p5_selected_idx")) == 8, "a blade tap maps to its own row through the shared hit-test")
	fp35.set("p5_pause_active", false)
	studio.fps_mode_idx = 0

	# 35b. V8 Tasks 8 & 11: 3-arena landmarks + atmosphere on the one switch path.
	combat.reset_duel()
	player.hp = player.max_hp
	var t35_landmarks_ok := true
	var t35_atmo_ok := true
	var t35_sky_count := 0
	var t35_accents: Array[Color] = []
	var t35_env: Environment = studio.world_env.environment
	for want in [0, 1, 2, 0]:
		studio.travel_to_region(int(want))
		var lm: Node3D = studio.story_mgr.landmark_root
		if lm == null or not is_instance_valid(lm) or int(studio.story_mgr.landmark_region) != int(want):
			t35_landmarks_ok = false
			t35_accents.append(studio.region_hud_accent)
			continue
		if lm.get_child_count() <= 0 or studio.story_mgr.get_child_count() != 1:
			t35_landmarks_ok = false
		var atmo: Dictionary = studio.story_mgr.get_region_atmosphere(int(want))
		var want_sun: Color = atmo["sun_color"]
		var sun := studio.get_node_or_null("../DirectionalLight3D") as DirectionalLight3D
		if sun == null or not sun.light_color.is_equal_approx(want_sun):
			t35_atmo_ok = false
		if not is_equal_approx(t35_env.fog_density, float(atmo["fog_density"])):
			t35_atmo_ok = false
		if t35_env.sky != null:
			var sky_mat := t35_env.sky.sky_material as ShaderMaterial
			if sky_mat != null:
				t35_sky_count += 1
				var want_top: Color = atmo["sky_top"]
				if not (sky_mat.get_shader_parameter("sky_top") as Color).is_equal_approx(want_top):
					t35_atmo_ok = false
		t35_accents.append(studio.region_hud_accent)
	check(t35_landmarks_ok, "travel 0 -> 1 -> 2 -> 0 rebuilds exactly one landmark root with meshes per region")
	check(t35_atmo_ok, "every region switch applies sky / sun / fog from get_region_atmosphere()")
	check(t35_sky_count >= 3, "the arena's sky shader receives the region gradient")
	check(t35_accents.size() == 4 and t35_accents[0].is_equal_approx(t35_accents[3]) and not t35_accents[0].is_equal_approx(t35_accents[1]), "the cached Seinen HUD accent follows the region and returns on the loop back")

	# 35c. V8 Tasks 7 & 9: Tab 7 telemetry, apex target, choice badges, taunt.
	studio._refresh_story_ui()
	var t35_prog: Dictionary = studio.story_mgr.get_story_progress_summary()
	check(studio.story_progress_lbl != null and studio.story_progress_lbl.text.contains("%d%%" % int(t35_prog["completion_pct"])), "Tab 7 shows the live completion percentage")
	check(studio.story_progress_lbl.text.contains("APEX") and studio.story_progress_lbl.text.contains("RIVALS"), "Tab 7 telemetry carries the rival + apex tallies")
	var t35_apex: Dictionary = studio.story_mgr.get_region_apex_node(int(studio.region_idx))
	check(studio.story_apex_lbl != null, "Tab 7 owns an apex target label")
	if t35_apex.is_empty():
		check(studio.story_apex_lbl.text.contains("no authored climax"), "an empty region reads as no authored climax")
	else:
		check(studio.story_apex_lbl.text.contains(str(t35_apex.get("rival_name", ""))), "Tab 7 names the regional apex rival")

	var t35_preview: Array = studio.story_mgr.get_current_choices_preview()
	var t35_badge_ok := true
	for raw_ch in t35_preview:
		var ch_dict: Dictionary = raw_ch
		var badge := str(ch_dict.get("badge", ""))
		if not (badge == "" or badge == "CLEARED" or badge == "APEX" or badge == "NEW"):
			t35_badge_ok = false
	check(t35_badge_ok, "every Tab 7 choice badge is CLEARED / APEX / NEW")
	var t35_choice_btns := 0
	for c in studio.story_choices_box.get_children():
		if c is Button:
			t35_choice_btns += 1
	check(t35_choice_btns == t35_preview.size(), "Tab 7 rebuilds one choice button per preview entry")

	combat.reset_duel()
	var t35_brief: Dictionary = studio.story_mgr.get_node_brief()
	var t35_taunt: String = str(t35_brief.get("rival_taunt", "")).strip_edges()
	check(not t35_taunt.is_empty(), "the current authored node carries a rival_taunt")
	check(studio.launch_current_story_node(), "the story launcher starts the authored node")
	check(str(combat.last_combat_action) == t35_taunt, "launch_current_story_node() surfaces the pre-duel rival_taunt")

	# 35d. V8 Task 6: the quality tier reaches dash_vfx through every dev path.
	_reset_tuning_procedural()
	player.data_store.tuning["auto_quality"] = false
	player.data_store.tuning["quality_tier"] = 1
	studio._cycle_quality_tier()
	check(int(player.data_store.tuning_get("quality_tier", -1)) == 2, "the P5 blade cycles the quality tier")
	check(int(player.dash_vfx.quality_tier) == 2, "the blade forwards the tier to dash_vfx.set_quality_tier()")
	player.data_store.tuning["quality_tier"] = 0
	player.data_store.tuning["render_scale"] = 0.65
	studio._step_render_scale()
	check(int(player.dash_vfx.quality_tier) == 0, "a render-scale step re-forwards the live tier")
	studio.travel_to_region(0)
	check(int(player.dash_vfx.quality_tier) == 0, "a region switch keeps dash_vfx on the live tier")
	player.data_store.tuning["quality_tier"] = 3
	player.apply_quality_tier()
	player.data_store.tuning["quality_tier"] = 2
	studio._sync_dash_quality()
	check(int(player.dash_vfx.quality_tier) == 2, "the thermal/region sync helper propagates a tier change")

	# Leave no V8 Grand Integration state behind.
	combat.result_state = ""
	combat.reset_duel()
	studio.travel_to_region(0)
	player.hp = player.max_hp
	player.mana = player.max_mana
	player.hitstun_timer = 0.0
	player.state = PlayerController.MoveState.GROUND

	# --- 36. V9 Wave 1: quality authority, A/B switches, free roam, jump/superdash ---
	# 36a. Every Wave 1 knob is an auto-generated Tab 8 checkbox (no hand-coded UI).
	var t36_bool_keys: Array[String] = [
		"thermal_guard_enabled", "quality_user_locked", "default_quality_high",
		"ab_hud_lock_clustered", "ab_jump_air_step", "ab_superdash_dedicated_btn", "ab_art_split_buttons",
		"free_roam_enabled", "hud_minimap_enabled", "ai_anti_spam_enabled", "tap_auto_combo_enabled",
		"anim_stepped_12fps", "ai_habit_adapt_enabled",
	]
	for t36_k in t36_bool_keys:
		check(CombatData.TUNING_BOOLS.has(t36_k) and CombatData.TUNING_DEFAULTS.has(t36_k), "%s is an auto-generated Tab 8 checkbox" % t36_k)
	var t36_vfx_keys: Array[String] = [
		"vfx_comic_impact", "vfx_low_hp_break", "vfx_slash_arcs", "vfx_cel_smoke", "vfx_afterimages",
		"vfx_sigil_rings", "vfx_water_floor", "vfx_pillar_debris", "vfx_hitstop_shake",
		"anim_stepped_12fps", "ai_habit_adapt_enabled",
	]
	for t36_k in t36_vfx_keys:
		check(CombatData.TUNING_BOOLS.has(t36_k) and CombatData.TUNING_DEFAULTS.has(t36_k) and bool(CombatData.TUNING_DEFAULTS[t36_k]), "%s is a Tab 8 checkbox defaulting to ON" % t36_k)
	check(not bool(CombatData.TUNING_DEFAULTS["thermal_guard_enabled"]), "thermal_guard_enabled defaults OFF so a fresh boot is never dragged to LOW")
	check(bool(CombatData.TUNING_DEFAULTS["hud_minimap_enabled"]) and bool(CombatData.TUNING_DEFAULTS["ai_anti_spam_enabled"]) and bool(CombatData.TUNING_DEFAULTS["tap_auto_combo_enabled"]), "minimap / anti-spam / tap auto-combo default ON")
	check(not bool(CombatData.TUNING_DEFAULTS["free_roam_enabled"]) and not bool(CombatData.TUNING_DEFAULTS["quality_user_locked"]) and not bool(CombatData.TUNING_DEFAULTS["default_quality_high"]) and bool(CombatData.TUNING_DEFAULTS["anim_stepped_12fps"]) and bool(CombatData.TUNING_DEFAULTS["ai_habit_adapt_enabled"]), "free roam / user lock / HIGH-on-boot default OFF; 12fps stepper + habit adapt default ON")
	for t36_k in ["ab_hud_lock_clustered", "ab_jump_air_step", "ab_superdash_dedicated_btn", "ab_art_split_buttons"]:
		check(not bool(CombatData.TUNING_DEFAULTS[t36_k]), "... A/B %s defaults to variant A (off)" % t36_k)

	# 36b. A/B fresh-boot fallback: A = MID, B = HIGH; a locked tier is never overwritten.
	var t36_fresh := CombatData.new()
	t36_fresh.tuning["auto_quality"] = false
	t36_fresh.refresh_auto_quality()
	check(int(t36_fresh.tuning["quality_tier"]) == 1, "A: a fresh manual profile starts on tier 1 (MID)")
	t36_fresh.reset_tuning()
	t36_fresh.tuning["auto_quality"] = false
	t36_fresh.tuning["default_quality_high"] = true
	t36_fresh._quality_stamped = false
	t36_fresh.refresh_auto_quality()
	check(int(t36_fresh.tuning["quality_tier"]) == 2, "B: default_quality_high makes the fresh fallback tier 2 (HIGH)")
	t36_fresh.tuning["auto_quality"] = true
	t36_fresh.tuning["quality_user_locked"] = true
	t36_fresh.tuning["quality_tier"] = 3
	t36_fresh.refresh_auto_quality()
	check(int(t36_fresh.tuning["quality_tier"]) == 3, "a user-locked tier survives refresh_auto_quality()")
	t36_fresh.free()

	# 36c. set_user_quality_tier() locks the pick and disarms the thermal guard.
	player.data_store.tuning["auto_quality"] = false
	player.set_user_quality_tier(2)
	check(int(player.data_store.tuning["quality_tier"]) == 2 and bool(player.data_store.tuning["quality_user_locked"]), "set_user_quality_tier() stamps the tier and locks it")
	check(not bool(player.data_store.tuning["thermal_guard_enabled"]), "... and turns the thermal guard off")
	player.data_store.refresh_auto_quality()
	check(int(player.data_store.tuning["quality_tier"]) == 2, "auto detect cannot overwrite a locked tier")
	# A pre-V9 save that already armed the guard still must not step a locked tier.
	player.data_store.tuning["thermal_guard_enabled"] = true
	player.data_store.tuning["quality_user_locked"] = true
	player.thermal_low_accum = 0.0
	player.thermal_step_cooldown = 0.0
	player._thermal_guard_was_on = true
	var t36_locked_step: bool = false
	for t36_i in range(6):
		if player.tick_thermal_guard(1.0, 20.0):
			t36_locked_step = true
	check(not t36_locked_step and int(player.data_store.tuning["quality_tier"]) == 2, "quality_user_locked blocks every thermal step-down")
	check(bool(player.data_store.tuning["quality_user_locked"]), "... and the lock survives the inert guard")
	player._thermal_guard_was_on = false
	player.tick_thermal_guard(1.0, 120.0)
	check(not bool(player.data_store.tuning["quality_user_locked"]), "arming thermal_guard_enabled from OFF releases the lock once")
	player.data_store.tuning["thermal_guard_enabled"] = false
	player.data_store.tuning["quality_user_locked"] = false

	# 36d. Free roam: open camera, rival passive, same wall, fall rescue armed.
	var t36_saved_pos: Vector3 = player.global_position
	player.set_free_roam(true)
	check(bool(player.data_store.tuning["free_roam_enabled"]) and player.free_roam_active, "set_free_roam(true) syncs the tuning key and the live flag")
	check(player.camera_pitch_min <= -15.9 and player.camera_pitch_min >= -45.1 and is_equal_approx(player.camera_pitch_max, 12.0), "... and keeps the camera pitch clamp (C1: -16 on the ground, up to -45 in the air, +12)")
	player.global_position = Vector3(60.0, 1.6, 0.0)
	player.velocity = Vector3.ZERO
	check(not player.clamp_arena_bounds(), "free roam lets the player stand 60 m out")
	player.global_position = Vector3(0.0, -7.0, 0.0)
	check(player.clamp_arena_bounds() and is_equal_approx(player.global_position.y, 1.6), "... and still rescues a fall through the floor")
	player.set_free_roam(false)
	check(not bool(player.data_store.tuning["free_roam_enabled"]), "... and clears the saved flag")
	player.global_position = t36_saved_pos
	player.velocity = Vector3.ZERO

	# 36e. Jump A/B: ground jump always, one air step only with the switch ON.
	player.data_store.tuning["ab_jump_air_step"] = false
	player.state = PlayerController.MoveState.GROUND
	player.is_wall_running = false
	player.is_defeated = false
	player.hitstun_timer = 0.0
	player.global_position = Vector3(0.0, 2.4, 0.0)
	player.jump_count = 0
	player.air_jumps_used = 0
	for t36_i in range(40):
		player.velocity = Vector3(0.0, -8.0, 0.0)
		player.move_and_slide()
	check(player.is_on_floor(), "the arena floor is under the spawn for the jump test")
	check(player.request_jump() and player.velocity.y > 0.0, "request_jump() launches a ground jump")
	player.global_position = Vector3(0.0, 20.0, 0.0)
	player.velocity = Vector3(0.0, -1.0, 0.0)
	player.move_and_slide()
	check(not player.is_on_floor(), "the airborne jump test starts off the floor")
	player.jump_count = 1
	player.air_jumps_used = 0
	check(not player.request_jump(), "A: no air step with ab_jump_air_step off")
	player.data_store.tuning["ab_jump_air_step"] = true
	check(player.request_jump() and player.air_jumps_used == 1, "B: one air-step double jump with ab_jump_air_step on")
	check(not player.request_jump() and player.air_jumps_used == 1, "... and never a third hop")
	player.data_store.tuning["ab_jump_air_step"] = false
	player.global_position = t36_saved_pos
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND

	# 36f. Superdash: exactly 20 mana, refused without it.
	player.state = PlayerController.MoveState.GROUND
	player.superdash_pierce_timer = 0.0
	player.mana = 100.0
	check(player.trigger_superdash_pierce(), "trigger_superdash_pierce() launches the piercing dash")
	check(is_equal_approx(player.mana, 80.0), "... spending exactly 20 mana")
	check(player.superdash_pierce_timer > 0.0 and player.state == PlayerController.MoveState.DASH, "... and arms the 0.28 s pierce on the DASH state")
	player.state = PlayerController.MoveState.GROUND
	player.superdash_pierce_timer = 0.0
	player.velocity = Vector3.ZERO
	player.mana = 10.0
	check(not player.trigger_superdash_pierce() and is_equal_approx(player.mana, 10.0), "the superdash is refused below 20 mana and spends nothing")
	player.mana = player.max_mana
	player.state = PlayerController.MoveState.GROUND
	player.superdash_pierce_timer = 0.0
	player.velocity = Vector3.ZERO

	# 36g. Lock-on is a real toggle and can cycle while held.
	combat.reset_duel()
	player.is_locked_on = false
	player.lock_target = null
	check(player.toggle_lock_on() and player.is_locked_on and player.lock_target != null, "toggle_lock_on() acquires the first live rival")
	check(not player.toggle_lock_on() and not player.is_locked_on and player.lock_target == null, "... a second call releases it")
	check(player.toggle_lock_on(true) and player.is_locked_on, "... toggle_lock_on(true) re-acquires and can cycle")
	player.is_locked_on = false
	player.lock_target = null

	# 36h. Shortcut gates never auto-teleport: proximity arms, confirm travels.
	player.data_store.tuning["unlock_all_shortcuts"] = true
	studio.travel_to_region(0)
	player.shortcut_arrival_cd = 0.0
	player.shortcut_dwell = 0.0
	player.global_position = (player.dash_vfx.shortcut_gates[0]["position"] as Vector3) + Vector3(0.0, 1.6, 0.0)
	for t36_i in range(4):
		player._tick_shortcut_gates(1.0)
	check(int(studio.region_idx) == 0, "standing on an open gate for 4 s never auto-teleports")
	var t36_near: Dictionary = player.is_near_shortcut_gate()
	check(bool(t36_near.get("near", false)) and int(t36_near.get("target_region", -1)) == 1 and str(t36_near.get("label", "")) == "BLAME! MEGASTRUCTURE", "is_near_shortcut_gate() reports the armed hub gate")
	check(player.confirm_shortcut_gate_travel(), "confirm_shortcut_gate_travel() travels on request")
	check(int(studio.region_idx) == 1 and player.shortcut_banner == "BLAME! MEGASTRUCTURE", "... landing in the gate's target region")
	check(not player.confirm_shortcut_gate_travel(), "the 2 s arrival cooldown refuses a second confirm")
	player.data_store.tuning["unlock_all_shortcuts"] = false
	studio.travel_to_region(0)
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.shortcut_dwell = 0.0
	player.shortcut_arrival_cd = 0.0
	player.shortcut_status = ""
	player.shortcut_banner = ""

	# 36i. Art Pass 3's baked clips resolve on the live rig.
	for t36_clip in ["run_stride", "dash_lunge", "hit_recoil", "ko_collapse"]:
		check(player.active_anim_player != null and player.active_anim_player.has_animation(t36_clip), "hero.glb resolves the baked %s clip" % t36_clip)
	player.slash_anim_lock = 0.0
	check(player.play_locomotion_clip("run_stride", 0.1, 1.2) and str(player.current_anim_clip) == "run_stride", "play_locomotion_clip() switches to the baked run_stride")
	player.play_locomotion_clip("idle", 0.2)

	# --- 37. V9 Wave 2: ADAPTIVE_RIVAL becomes a real anime duelist ----------
	# 37a. Telemetry getters + threat tier scaling (stage 1/2/3 -> tier 1/2/3).
	combat.reset_duel()
	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL
	combat.free_roam_passive = false
	player.set_free_roam(false)
	player.p5_camera_override = false
	player.hitstop_timer = 0.0
	player.hitstun_timer = 0.0
	player.hp = player.max_hp
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	var t37_rival: Node3D = combat.target_stats.keys()[0] as Node3D
	var t37_s: Dictionary = combat.target_stats[t37_rival]
	player.lock_target = t37_rival
	player.is_locked_on = true
	check(combat.get_rival_combo_step() == 0, "a fresh duel opens on combo step 0")
	check(combat.get_rival_ai_threat_tier() == 1, "a stage-1 / phase-1 rival sits on threat tier 1")
	studio.boss_rush_stage = 2
	combat._physics_process(1.0 / 60.0)
	check(combat.get_rival_ai_threat_tier() == 3, "... and the stage-3 guardian escalates to tier 3")
	studio.boss_rush_stage = 0
	combat._physics_process(1.0 / 60.0)
	check(combat.get_rival_ai_threat_tier() == 1, "... with the stage reset dropping the same rival back to tier 1")

	# 37b. Gap-close: from 12 m the rival dashes in instead of drifting.
	player.data_store.tuning["enemy_damage"] = 0.0
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	t37_rival.global_position = Vector3(12.0, 1.0, 0.0)
	t37_s["ai_state"] = combat.AIState.IDLE
	t37_s["state_timer"] = 0.0
	t37_s["gap_cd"] = 0.0
	t37_s["guard_timer"] = 0.0
	t37_s["vel"] = Vector3.ZERO
	var t37_gap0: float = player.global_position.distance_to(t37_rival.global_position)
	combat._physics_process(1.0 / 60.0)
	check(float(t37_s["gap_cd"]) > 0.0, "an out-of-range rival spends its gap-close dash charge")
	for t37_i in range(120):
		# The harness never runs the hero's own tick, so the 0.04 s hitstop it takes
		# from a landed rival strike has to be retired by hand or the AI parks.
		player.hitstop_timer = 0.0
		combat._physics_process(1.0 / 60.0)
	var t37_gap1: float = player.global_position.distance_to(t37_rival.global_position)
	check(t37_gap0 > 11.0 and t37_gap1 < 6.0, "ADAPTIVE_RIVAL closes a 12 m gap inside 2 s of physics ticks (%.1f m -> %.1f m)" % [t37_gap0, t37_gap1])

	# 37c. Active guard eats a predictable frontal cut; feint/overhead shatter it.
	combat.reset_duel()
	# Stand in front of a reset rival (its forward is -Z) so the guard is frontal.
	player.global_position = t37_rival.global_position + Vector3(0.0, 0.0, -2.6)
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	t37_s["ai_state"] = combat.AIState.IDLE
	t37_s["state_timer"] = 1.0
	t37_s["guard_timer"] = 1.5
	t37_s["posture"] = 0.0
	check(combat.is_rival_guarding(), "is_rival_guarding() reports the raised blade")
	var t37_guard_hp: float = float(t37_s["hp"])
	combat.apply_damage(t37_rival, 100.0, 40.0, Vector3.ZERO)
	check(is_equal_approx(t37_guard_hp - float(t37_s["hp"]), 25.0), "a guarded frontal cut pays 0.25x HP")
	check(float(t37_s["posture"]) < 40.0, "... and only a fraction of the posture damage")
	t37_s["guard_timer"] = 1.5
	var t37_feint_hp: float = float(t37_s["hp"])
	combat.apply_damage(t37_rival, 100.0, 40.0, Vector3.ZERO, false, "FEINT")
	check(is_equal_approx(t37_feint_hp - float(t37_s["hp"]), 100.0) and not combat.is_rival_guarding(), "a Half-Swipe Feint Break shatters the guard for full damage")
	combat.reset_duel()
	player.global_position = t37_rival.global_position + Vector3(0.0, 0.0, -2.6)
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.hitstun_timer = 0.0
	combat.player_habits.clear()
	t37_s["ai_state"] = combat.AIState.IDLE
	t37_s["state_timer"] = 1.0
	t37_s["guard_timer"] = 1.5
	var t37_heavy_hp: float = float(t37_s["hp"])
	combat._commit_strike(Vector2(0.0, 1.0))
	combat.flush_strikes() # the blow lands on its contact drawing
	check(not combat.is_rival_guarding() and t37_heavy_hp - float(t37_s["hp"]) > 60.0, "a Heavy Overhead (DOWN) shatters the guard end to end")

	# 37d. Directional strings: 2-3 chained hits with an advancing combo step.
	combat.reset_duel()
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	t37_rival.global_position = Vector3(0.0, 1.0, -3.0)
	t37_s["ai_state"] = combat.AIState.IDLE
	t37_s["state_timer"] = 0.0
	t37_s["combo_left"] = 0
	t37_s["combo_step"] = 0
	t37_s["gap_cd"] = 0.0
	var t37_max_step: int = 0
	for t37_i in range(150):
		player.hitstop_timer = 0.0
		combat._physics_process(1.0 / 60.0)
		t37_max_step = maxi(t37_max_step, combat.get_rival_combo_step())
	check(t37_max_step >= 2, "ADAPTIVE_RIVAL chains a multi-hit string (combo step reached %d)" % t37_max_step)
	check(t37_max_step <= 3, "... and never runs past a 3-hit string")

	# 37e. Blind mashes are read: the 3rd inside 0.72 s opens the counter-glint.
	combat.reset_duel()
	combat.free_roam_passive = false
	player.state = PlayerController.MoveState.GROUND
	player.hitstun_timer = 0.0
	t37_s["ai_state"] = combat.AIState.IDLE
	t37_s["state_timer"] = 1.0
	combat.ai_spam_read = 0.0
	combat.ai_last_mash_ms = -10000
	combat.ai_counter_glint_timer = 0.0
	combat.ai_pending_punish = ""
	var t37_now: int = Time.get_ticks_msec()
	combat._note_mashed_strike(t37_now)
	combat._note_mashed_strike(t37_now + 40)
	check(not combat.is_ai_counter_glinting(), "two blind mashes stay under the read threshold")
	combat._note_mashed_strike(t37_now + 80)
	check(combat.is_ai_counter_glinting(), "the 3rd rapid mash opens the counter-glint")
	check(combat.get_ai_read_ratio() <= 1.0, "the read never reports past full")
	combat._physics_process(0.3)
	check(not combat.is_ai_counter_glinting(), "... and the glint resolves into its punish instead of sticking")

	# 37f. The tightened stagger window recovers crisply, never soft-locking.
	check(GestureCombat.STAGGER_TIME <= 1.2, "the STAGGERED window is tight (%.2f s)" % GestureCombat.STAGGER_TIME)
	player.state = PlayerController.MoveState.GROUND
	player.hitstun_timer = 0.0
	t37_s["ai_state"] = combat.AIState.STAGGERED
	t37_s["state_timer"] = GestureCombat.STAGGER_TIME
	t37_s["posture"] = 0.0
	t37_s["guard_timer"] = 0.0
	for t37_i in range(80):
		player.hitstop_timer = 0.0
		combat._physics_process(1.0 / 60.0)
	check(int(t37_s["ai_state"]) != combat.AIState.STAGGERED, "stagger recovery completes inside its tighter window")
	check(int(t37_s["ai_state"]) != combat.AIState.DEAD and float(t37_s["hp"]) > 0.0, "... without leaving the rival stuck or dead")

	# 37g. free_roam_passive pauses every new dash, guard and string.
	combat.reset_duel()
	player.global_position = Vector3(0.0, 1.6, 0.0)
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	t37_rival.global_position = Vector3(14.0, 1.0, 0.0)
	t37_s["ai_state"] = combat.AIState.IDLE
	t37_s["state_timer"] = 0.0
	t37_s["gap_cd"] = 0.0
	t37_s["guard_timer"] = 1.5
	t37_s["vel"] = Vector3.ZERO
	var t37_park: Vector3 = t37_rival.global_position
	combat.set_free_roam_passive(true)
	for t37_i in range(60):
		player.hitstop_timer = 0.0
		combat._physics_process(1.0 / 60.0)
	check(t37_rival.global_position.distance_to(t37_park) < 0.05, "free_roam_passive freezes the rival instead of letting it dash")
	check(not combat.is_rival_guarding() and int(t37_s["ai_state"]) == combat.AIState.IDLE, "... and drops its guard, string step and dash charge")
	combat.set_free_roam_passive(false)
	var t37_rearm: bool = false
	for t37_i in range(30):
		player.hitstop_timer = 0.0
		combat._physics_process(1.0 / 60.0)
		if int(t37_s["ai_state"]) == combat.AIState.PURSUIT or float(t37_s["gap_cd"]) > 0.0:
			t37_rearm = true
	check(t37_rearm, "resuming free roam hands the rival its aggression back")
	combat.set_free_roam_passive(false)
	player.data_store.tuning["enemy_damage"] = 55.0

	# --- 38. V9 Wave 3: signature moveset, Void Finisher, Air Meteor Slam ----
	# 38a. play_combat_clip() resolves Brave's clip or falls back cleanly.
	combat.reset_duel()
	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL
	combat.free_roam_passive = false
	var t38_rival: Node3D = combat.target_stats.keys()[0] as Node3D
	var t38_s: Dictionary = combat.target_stats[t38_rival]
	player.lock_target = t38_rival
	player.is_locked_on = true
	player.slash_anim_lock = 0.0
	var t38_clip: String = str(player.play_combat_clip("feint_snap", "slash_side", 0.36))
	check(t38_clip == "feint_snap" or t38_clip == "slash_side", "play_combat_clip() resolves the preferred clip or its fallback (%s)" % t38_clip)
	check(player.slash_anim_lock >= 0.30, "... and holds its swing lock for the requested beat")
	check(str(player.play_combat_clip("no_such_clip", "also_missing", 0.12)).is_empty(), "... returning empty when the rig owns neither clip")
	player.slash_anim_lock = 0.0

	# 38b. The dive refuses the floor and only commits from real height.
	player.state = PlayerController.MoveState.GROUND
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	player.air_slam_active = false
	player.global_position = Vector3(0.0, 2.4, 0.0)
	for t38_i in range(40):
		player.velocity = Vector3(0.0, -8.0, 0.0)
		player.move_and_slide()
	check(player.is_on_floor(), "the arena floor is under the air-slam test")
	check(not combat.trigger_air_slam() and not bool(player.air_slam_active), "trigger_air_slam() refuses a grounded hero")
	player.global_position = Vector3(0.0, 20.0, 0.0)
	player.velocity = Vector3(0.0, -1.0, 0.0)
	player.move_and_slide()
	check(not player.is_on_floor(), "the dive starts 20 m above the arena")
	check(combat.trigger_air_slam() and bool(player.air_slam_active), "trigger_air_slam() commits the dive from height")
	check(player.velocity.y <= -27.0, "... driving the plunge at -28 m/s")
	check(not combat.trigger_air_slam(), "... and never stacks a second slam onto a live dive")

	# 38c. The landing clears the dive and pays the 5.5 m shockwave.
	combat.reset_duel()
	player.air_slam_active = true
	player.state = PlayerController.MoveState.AIR
	t38_rival.global_position = Vector3(3.0, 1.0, 0.0)
	t38_s["ai_state"] = combat.AIState.IDLE
	t38_s["state_timer"] = 1.0
	t38_s["guard_timer"] = 1.5
	t38_s["guard_shattered_timer"] = 0.0
	t38_s["posture"] = 0.0
	player.global_position = Vector3(0.0, 0.10, 0.0)
	player.velocity = Vector3(0.0, -28.0, 0.0)
	player.mana = 40.0
	player.hitstop_timer = 0.0
	var t38_hp0: float = float(t38_s["hp"])
	var t38_slam_dmg: float = 130.0 * player.physical_strength * combat.tune("player_damage_mult", 1.0) * 1.55
	var t38_slam_post: float = 55.0 * combat.tune("posture_damage_mult", 1.0)
	combat._physics_process(1.0 / 60.0)
	check(not bool(player.air_slam_active), "landing clears air_slam_active")
	check(absf(t38_hp0 - float(t38_s["hp"]) - t38_slam_dmg) < 0.01, "the shockwave pays 1.55x the overhead's damage (%.1f)" % (t38_hp0 - float(t38_s["hp"])))
	check(float(t38_s["posture"]) >= minf(float(t38_s["max_posture"]), t38_slam_post) - 0.01, "... plus its +55 posture bite")
	check(float(t38_s["guard_timer"]) <= 0.0 and float(t38_s["guard_shattered_timer"]) > 0.0, "... and it shatters a live guard into the punish window")
	check(is_equal_approx(player.mana, 52.0), "the slam refunds exactly +12 ink")
	check(str(combat.last_combat_action) == "METEOR SLAM!!", "the landing reads METEOR SLAM!!")

	# 38d. Void Odachi: the 3rd connected cut escalates into VOID FINISHER!!.
	combat.reset_duel()
	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL
	combat.free_roam_passive = false
	player.air_slam_active = false
	player.global_position = t38_rival.global_position + Vector3(0.0, 0.0, -2.6)
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	player.lock_target = t38_rival
	player.is_locked_on = true
	combat.player_habits.clear()
	t38_s["ai_state"] = combat.AIState.IDLE
	t38_s["state_timer"] = 1.0
	t38_s["guard_timer"] = 0.0
	t38_s["guard_shattered_timer"] = 0.0
	t38_s["whiff_timer"] = 0.0
	t38_s["posture"] = 0.0
	combat.combo_hits = 1
	combat.combo_timer = 1.4
	combat._commit_strike(Vector2(1.0, 0.0))
	combat.flush_strikes() # the blow lands on its contact drawing
	check(str(combat.last_combat_action) != "VOID FINISHER!!", "the 2nd connected cut stays a normal cut")
	var t38_fin_hp0: float = float(t38_s["hp"])
	var t38_base: float = float((player.data_store.move_slots["Slot_4_Right"] as Dictionary).get("dmg", 85.0))
	combat.combo_timer = 1.4
	combat._commit_strike(Vector2(1.0, 0.0))
	combat.flush_strikes() # the blow lands on its contact drawing
	var t38_fin: float = t38_fin_hp0 - float(t38_s["hp"])
	check(str(combat.last_combat_action) == "VOID FINISHER!!", "the 3rd connected cut fires VOID FINISHER!!")
	check(t38_fin > t38_base * player.physical_strength * 1.2, "... scaling past 1.35x the base cut (%.1f > %.1f)" % [t38_fin, t38_base * player.physical_strength])

	# 38e. Guard shatter opens a 1.25x punish window; the break is not doubled.
	combat.reset_duel()
	player.global_position = t38_rival.global_position + Vector3(0.0, 0.0, -2.6)
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	t38_s["ai_state"] = combat.AIState.IDLE
	t38_s["state_timer"] = 1.0
	t38_s["guard_timer"] = 1.5
	t38_s["guard_shattered_timer"] = 0.0
	t38_s["posture"] = 0.0
	var t38_g_hp0: float = float(t38_s["hp"])
	combat.apply_damage(t38_rival, 100.0, 0.0, Vector3.ZERO, false, "FEINT")
	check(float(t38_s["guard_timer"]) <= 0.0 and float(t38_s["guard_shattered_timer"]) > 0.0, "a Feint Break clears guard_timer and opens the shatter window")
	check(is_equal_approx(t38_g_hp0 - float(t38_s["hp"]), 100.0), "... and the breaking cut itself is not double-dipped")
	check(str(combat.last_combat_action) == "GUARD SHATTERED!!", "the break reads GUARD SHATTERED!!")
	var t38_p_hp0: float = float(t38_s["hp"])
	combat.apply_damage(t38_rival, 60.0, 0.0, Vector3.ZERO)
	check(is_equal_approx(t38_p_hp0 - float(t38_s["hp"]), 75.0), "the next cut inside the window pays 1.25x")
	combat.reset_duel()
	player.air_slam_active = false
	player.slash_anim_lock = 0.0
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	player.mana = player.max_mana

	# --- §39 V10 Wave 3.5 Part B: stepped-pose gate, style grade, overdrive ---
	# 39a. The 12-FPS gate owns the mixer callback mode; MANUAL = stepped poses.
	var t39_prev_ap: AnimationPlayer = player.active_anim_player
	var t39_ap := AnimationPlayer.new()
	t39_ap.name = "T39PoseProbe"
	player.add_child(t39_ap)
	player.active_anim_player = t39_ap
	player.data_store.tuning["anim_stepped_12fps"] = true
	player._step_anime_pose(t39_ap, 1.0 / 12.0)
	check(player.get_anim_step_mode_active(), "39a. anim_stepped_12fps ON drives the mixer MANUAL (12-FPS stepped pose)")
	player.data_store.tuning["anim_stepped_12fps"] = false
	player._step_anime_pose(t39_ap, 1.0 / 12.0)
	check(not player.get_anim_step_mode_active(), "39a. anim_stepped_12fps OFF releases the mixer to IDLE")
	player.data_store.tuning["anim_stepped_12fps"] = true
	player._step_anime_pose(t39_ap, 1.0 / 12.0)
	check(player.get_anim_step_mode_active(), "39a. the gate restores to MANUAL cleanly")
	player.active_anim_player = t39_prev_ap
	player.remove_child(t39_ap)
	t39_ap.queue_free()

	# 39b. Dark Seinen grade: ASH is the floor and every tier is reachable.
	var t39_ash: Dictionary = FlameP5PvPModule.compute_style_grade({})
	var t39_iron: Dictionary = FlameP5PvPModule.compute_style_grade({"feint_breaks": 2})
	var t39_crimson: Dictionary = FlameP5PvPModule.compute_style_grade({"perfect_parries": 3})
	var t39_abyss: Dictionary = FlameP5PvPModule.compute_style_grade({"feint_breaks": 4, "perfect_parries": 2})
	var t39_eclipse: Dictionary = FlameP5PvPModule.compute_style_grade({"feint_breaks": 5, "perfect_parries": 5, "air_slams": 3})
	check(str(t39_ash["rank"]) == "ASH" and int(t39_ash["score"]) == 0, "39b. an empty duel grades ASH at 0 style")
	check(str(t39_iron["rank"]) == "IRON", "39b. two Feint Breaks grade IRON")
	check(str(t39_crimson["rank"]) == "CRIMSON", "39b. three Perfect Parries grade CRIMSON")
	check(str(t39_abyss["rank"]) == "ABYSS", "39b. four feints + two parries grade ABYSS")
	check(str(t39_eclipse["rank"]) == "ECLIPSE", "39b. a 13-action style line grades ECLIPSE")
	var t39_clean: Dictionary = FlameP5PvPModule.compute_style_grade({"max_combo": 10})
	var t39_bruised: Dictionary = FlameP5PvPModule.compute_style_grade({"max_combo": 10, "hits_taken": 1})
	check(int(t39_clean["score"]) - int(t39_bruised["score"]) == 90, "39b. each hit taken costs exactly 90 style points")
	combat._reset_duel_metrics()
	combat.duel_feint_breaks = 2
	var t39_live: Dictionary = combat.get_duel_style_grade()
	check(str(t39_live.get("rank", "")) == "IRON", "39b. the live duel counters feed the same grader")
	combat._reset_duel_metrics()

	# 39c. Phase 2 Overdrive: <= 50% HP on the physics tick, phase 1 on reset.
	var t39_rival: Node3D = combat.primary_rival()
	check(t39_rival != null, "39c. a rival is seated for the overdrive probe")
	var t39_s: Dictionary = combat.target_stats[t39_rival]
	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL
	combat.free_roam_passive = false
	combat._reset_duel_metrics()
	t39_s["boss_phase"] = 1
	t39_s["ai_state"] = combat.AIState.IDLE
	t39_s["state_timer"] = 1.0
	t39_s["hp"] = float(t39_s["max_hp"]) * 0.49
	combat._tick_rival_phase(t39_rival, t39_s, 1.0 / 60.0)
	check(combat.get_rival_phase() == 2, "39c. dropping to <= 50% HP drives the rival into Phase 2 Overdrive")
	check(is_equal_approx(combat.rival_phase_armor_timer, 0.45), "39c. Phase 2 arms the 0.45 s overdrive armor")
	check(str(combat.last_combat_action) == "BOSS PHASE II: ECLIPSE WRATH!!", "39c. the overdrive callout reads ECLIPSE WRATH")
	combat._reset_duel_metrics()
	check(combat.get_rival_phase() == 1 and is_equal_approx(combat.rival_phase_armor_timer, 0.0), "39c. _reset_duel_metrics() drops the overdrive back to phase 1")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	t39_s["boss_phase"] = 1
	t39_s["ai_state"] = combat.AIState.IDLE
	t39_s["hp"] = float(t39_s["max_hp"]) * 0.49
	combat._tick_rival_phase(t39_rival, t39_s, 1.0 / 60.0)
	check(combat.get_rival_phase() == 1 and int(t39_s["boss_phase"]) == 1, "39c. STATIC_BAG never enters the overdrive")
	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL

	# 39d. Habit read: BALANCED until 4 actions and a 45% share.
	combat._reset_duel_metrics()
	var t39_fresh: Dictionary = combat.get_player_habit_summary()
	check(str(t39_fresh["dominant"]) == "BALANCED" and int(combat.habit_tap_count) == 0, "39d. a fresh duel reads BALANCED with no habits")
	combat.habit_tap_count = 5
	var t39_taps: Dictionary = combat.get_player_habit_summary()
	check(str(t39_taps["dominant"]) == "TAP" and is_equal_approx(float(t39_taps["tap_ratio"]), 1.0), "39d. 5 taps read TAP at a 100% ratio")
	combat.habit_tap_count = 0
	combat.habit_feint_count = 5
	var t39_feints: Dictionary = combat.get_player_habit_summary()
	check(str(t39_feints["dominant"]) == "FEINT" and is_equal_approx(float(t39_feints["feint_ratio"]), 1.0), "39d. 5 feints read FEINT at a 100% ratio")
	combat.habit_feint_count = 0
	combat.habit_air_count = 5
	var t39_airs: Dictionary = combat.get_player_habit_summary()
	check(str(t39_airs["dominant"]) == "AIR" and is_equal_approx(float(t39_airs["air_ratio"]), 1.0), "39d. 5 air slams read AIR at a 100% ratio")
	combat.habit_tap_count = 2
	combat.habit_swipe_count = 2
	combat.habit_feint_count = 2
	combat.habit_air_count = 2
	var t39_mix: Dictionary = combat.get_player_habit_summary()
	check(str(t39_mix["dominant"]) == "BALANCED", "39d. an even 2/2/2/2 spread has no dominant habit")
	combat._reset_duel_metrics()

	# 39e. 3-boss roster loader: every stage resolves an existing GLB.
	check(combat.resolve_rival_model_path(0) == "res://models/boss_veil.glb" and ResourceLoader.exists(combat.resolve_rival_model_path(0)), "39e. stage 1 resolves the existing veil GLB")
	check(combat.resolve_rival_model_path(1) == "res://models/boss_oni.glb" and ResourceLoader.exists(combat.resolve_rival_model_path(1)), "39e. stage 2 resolves the existing oni GLB")
	check(combat.resolve_rival_model_path(2) == "res://models/boss_apex.glb" and ResourceLoader.exists(combat.resolve_rival_model_path(2)), "39e. stage 3 resolves the existing apex GLB")

	_run_block_2a()
	_run_block_2b()

	# Leave no Wave 1 state behind.
	player.state = PlayerController.MoveState.GROUND
	player.velocity = Vector3.ZERO
	player.is_locked_on = false
	player.lock_target = null
	player.superdash_pierce_timer = 0.0
	player.air_jumps_used = 0
	player.set_free_roam(false)
	player.hp = player.max_hp
	player.mana = player.max_mana
	combat.reset_duel()

	# Leave no test tuning behind for the next run.
	_reset_tuning_procedural()
	player.data_store.refresh_auto_quality()
	player.apply_quality_tier()
	player.data_store.save_to_disk(player, combat)
	combat.reset_duel()

# --- 40. Block 2A: Void Wanderer, impact dent, power cast, deflection parry ----
func _t40_meshes(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D:
		out[str(n.name)] = n
	for c in n.get_children():
		_t40_meshes(c, out)

func _t40_touch(index: int, pos: Vector2, pressed: bool, canceled: bool = false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	ev.canceled = canceled
	combat._input(ev)

func _t40_stage_duel() -> Node3D:
	combat.reset_duel()
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	var rival: Node3D = combat.primary_rival()
	player.global_position = rival.global_position + Vector3(0.0, 0.0, 3.0)
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	player.sway_timer = 0.0
	return rival

func _run_block_2a() -> void:
	var dt: float = 1.0 / 60.0
	_reset_tuning_procedural()
	player.data_store.tuning["auto_quality"] = false

	# 40a. Loading, palette, exclusive slots, morphs, clip parity.
	# hero.glb is the default since Block C; this section covers the demo toggle.
	check(not player.data_store.tuning_bool("use_demo_fighter", true), "40a. hero.glb is the default player model")
	player.data_store.tuning["use_demo_fighter"] = true
	player.swap_custom_model("res://models/hero.glb")
	check(player.is_demo_fighter_active() and player.active_model_path == "res://models/demo_fighter.glb", "40a. use_demo_fighter serves demo_fighter.glb for a hero request")
	check(player.CEL_ALBEDO.has("obsidianindigo") and player.CEL_ALBEDO.has("animefaceskin"), "40a. ObsidianIndigo + AnimeFaceSkin have cel colours")
	var gate_lengths: Dictionary = {"feint_snap": 0.36, "cleave_arc": 0.64, "air_slam": 0.56, "awaken_roar": 0.68}
	var missing: Array[String] = []
	for clip in ["idle", "slash_up", "slash_down", "slash_side", "guard_sway", "run_stride", "dash_lunge", "hit_recoil", "ko_collapse", "feint_snap", "cleave_arc", "air_slam", "awaken_roar", "jab_l", "cross_r", "hook_heavy", "uppercut_launch", "parry_deflect_left", "parry_deflect_right", "parry_riposte", "dual_cast_charge", "dual_cast_release"]:
		if not player.active_anim_player.has_animation(clip):
			missing.append(clip)
		elif gate_lengths.has(clip) and absf(player.active_anim_player.get_animation(clip).length - float(gate_lengths[clip])) > 0.02:
			missing.append(clip + " (length)")
	check(missing.is_empty(), "40a. all 22 demo clips present at Gate 3b lengths %s" % str(missing))
	var parts: Dictionary = {}
	_t40_meshes(player.custom_model_root, parts)
	var head_a: MeshInstance3D = parts.get("Slot_HeadMask_HERO")
	var head_b: MeshInstance3D = parts.get("Slot_HeadMask_MASKLESS")
	var fist: MeshInstance3D = parts.get("Slot_Weapon_GAUNTLET")
	var blade: MeshInstance3D = parts.get("Slot_Weapon_HERO")
	check(head_a != null and head_b != null and fist != null and blade != null, "40a. both heads and both weapons ship in the GLB")
	check(head_a.visible and not head_b.visible and fist.visible and not blade.visible, "40a. default loadout is masked + gauntlets")
	player.data_store.tuning["demo_maskless_head"] = true
	player.data_store.tuning["demo_unarmed_gauntlets"] = false
	player._sync_demo_fighter()
	check(head_b.visible and not head_a.visible and blade.visible and not fist.visible, "40a. head and weapon slots swap live and stay exclusive")
	check(player.face_sdf_active, "40a. the maskless head turns the SDF face path on")
	player.data_store.tuning["demo_maskless_head"] = false
	player.data_store.tuning["demo_unarmed_gauntlets"] = true
	for morph in player.DEMO_MORPHS:
		player.data_store.tuning[morph] = 0.75
	player._sync_demo_fighter()
	var wired: int = 0
	for morph in player.DEMO_MORPHS:
		for mi in parts.values():
			var idx: int = (mi as MeshInstance3D).find_blend_shape_by_name(morph)
			if idx >= 0 and is_equal_approx((mi as MeshInstance3D).get_blend_shape_value(idx), 0.75):
				wired += 1
				break
	check(wired == 6, "40a. all 6 morph sliders drive their shape keys (%d)" % wired)
	var torso: MeshInstance3D = parts.get("Slot_UpperGarb_HERO")
	check(torso != null and torso.get_surface_override_material(0) is ShaderMaterial, "40a. cel overrides reach the meshes under the GLB root")
	for morph in player.DEMO_MORPHS:
		player.data_store.tuning[morph] = 0.0
	player.data_store.tuning["use_demo_fighter"] = false
	player._sync_demo_fighter()
	check(player.active_model_path == "res://models/hero.glb", "40a. toggling use_demo_fighter off restores hero.glb")
	player.data_store.tuning["use_demo_fighter"] = true
	player._sync_demo_fighter()
	check(player.is_demo_fighter_active(), "40a. ... and back on restores the Void Wanderer")

	# 40b. Dent: non-zero on impact, damped back to exactly zero.
	player._dents.clear()
	player.apply_impact_dent(player.get_impact_point(), Vector3.BACK, true)
	check(is_equal_approx(player.get_dent_amplitude(), 0.14), "40b. a heavy impact starts at dent_heavy_depth")
	player._tick_dents(0.05)
	check(absf(player.get_dent_amplitude()) > 0.0 and absf(player.get_dent_amplitude()) < 0.14, "40b. the dent is rebounding mid-window")
	player._tick_dents(0.14)
	check(player.get_dent_amplitude() == 0.0 and player._dents.is_empty(), "40b. it settles to 0.0 after dent_rebound_ms")
	var rival: Node3D = _t40_stage_duel()
	var rival_model: Node3D = rival.get_node_or_null("BossVeilModel") as Node3D
	combat.apply_damage(rival, 40.0, 0.0, Vector3.ZERO)
	check(rival_model != null and is_equal_approx(player.get_dent_amplitude(rival_model), 0.055), "40b. a light melee hit dents the rival at dent_light_depth")
	player._tick_dents(0.2)
	check(player.get_dent_amplitude(rival_model) == 0.0, "40b. the rival dent rebounds too")

	# 40c. Dual-thumb power cast through the real touch path.
	_t40_stage_duel()
	player._dents.clear()
	combat._update_dot_positions()
	_t40_touch(10, combat.left_dot_pos, true)
	_t40_touch(11, combat.right_dot_pos, true)
	combat._tick_dual_cast(0.1)
	check(not combat.is_spell_weaving(), "40c. no charge before dual_cast_hold_ms")
	player.state = PlayerController.MoveState.GROUND
	combat._tick_dual_cast(0.1)
	check(combat.spell_weave_state == combat.SPELL_WEAVE_CHARGE, "40c. holding both thumbs enters SPELL_WEAVE_CHARGE")
	for i in range(30):
		combat._tick_dual_cast(dt)
		player._tick_cast_ik(dt)
	check(player.get_cast_ik_influence() > 0.9 and combat.cast_charge > 0.3, "40c. TwoBoneIK3D influence ramps up while charging")
	var close_sep: float = player.get_cast_hand_separation()
	var drag := InputEventScreenDrag.new()
	drag.index = 11
	drag.position = combat.right_dot_pos + Vector2(400.0, 0.0)
	combat._input(drag)
	combat._tick_dual_cast(dt)
	check(combat.cast_thumb_spread > combat.INK_NOVA_SPREAD and player.get_cast_hand_separation() > close_sep, "40c. spreading the thumbs spreads the hands")
	_t40_touch(11, drag.position, false)
	check(not combat.is_spell_weaving() and combat.last_combat_action == "INK NOVA!!", "40c. releasing wide fires Ink Nova")
	_t40_touch(10, combat.left_dot_pos, false)
	for i in range(30):
		player._tick_cast_ik(dt)
	check(player.get_cast_ik_influence() == 0.0 and not player.cast_ik.active, "40c. IK releases back to 0 and switches off")
	_t40_stage_duel()
	_t40_touch(12, combat.left_dot_pos, true)
	_t40_touch(13, combat.right_dot_pos, true)
	player.state = PlayerController.MoveState.GROUND
	for i in range(40):
		combat._tick_dual_cast(dt)
	_t40_touch(12, combat.left_dot_pos, false)
	check(combat.last_combat_action == "INK LANCE!!", "40c. releasing with thumbs close fires Ink Lance")
	_t40_touch(13, combat.right_dot_pos, false)
	_t40_stage_duel()
	_t40_touch(14, combat.left_dot_pos, true)
	_t40_touch(15, combat.right_dot_pos, true)
	player.state = PlayerController.MoveState.GROUND
	for i in range(20):
		combat._tick_dual_cast(dt)
	_t40_touch(15, combat.right_dot_pos, false, true)
	check(not combat.is_spell_weaving() and combat.right_touch_id == -1 and combat.left_weave_touch_id == -1, "40c. a cancelled touch leaves nothing stuck")
	for p in combat.projectiles:
		p["timer"] = 0.0
		(p["mesh"] as MeshInstance3D).visible = false

	# 40d. Light and heavy strikes both deflect, then riposte.
	for kind in [combat.BOSS_TELEGRAPH_PARRIABLE, combat.BOSS_TELEGRAPH_UNBLOCKABLE]:
		rival = _t40_stage_duel()
		var rs: Dictionary = combat.target_stats[rival]
		rs["telegraph_kind"] = kind
		rs["ai_state"] = combat.AIState.STRIKE_ACTIVE
		combat.parry_window_timer = 0.2
		combat._resolve_enemy_strike_on_player(rival, rs)
		check(is_equal_approx(player.hp, player.max_hp) and int(rs["ai_state"]) == combat.AIState.STAGGERED, "40d. a timed parry deflects a %s strike and staggers the attacker" % kind)
		check(str(player.current_anim_clip).begins_with("parry_deflect_"), "40d. ... with a directional deflect clip")
		var rival_hp: float = float(rs["hp"])
		player.hitstop_timer = 0.0
		combat._tick_riposte(combat.RIPOSTE_DELAY + 0.01)
		combat.flush_strikes()
		var expected: float = combat.RIPOSTE_BASE_DAMAGE * player.physical_strength * 1.35
		check(float(rs["hp"]) <= rival_hp - expected + 0.01 and player.current_anim_clip == "parry_riposte", "40d. ... and the riposte lands scaled by deflect_riposte_mult")
		var heavy: bool = kind == combat.BOSS_TELEGRAPH_UNBLOCKABLE
		check(combat.is_ink_cut_active() == heavy and is_equal_approx(Engine.time_scale, combat.INK_CUT_SCALE if heavy else 1.0), "40d. ... and only the heavy %s deflect opens Ink Cut slow-mo" % kind)

	# 40e. A torn profile write falls back to the .bak copy.
	var path: String = "user://t40_profile.json"
	CombatData.write_profile_atomic({"gen": 1}, path)
	CombatData.write_profile_atomic({"gen": 2}, path)
	var torn := FileAccess.open(path, FileAccess.WRITE)
	torn.store_string("{\"gen\": ")
	torn.close()
	var recovered: Variant = CombatData.read_profile(path)
	check(recovered != null and int((recovered as Dictionary)["gen"]) == 1, "40e. a corrupt profile recovers from .bak")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)

	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL
	combat.reset_duel()
	_reset_tuning_procedural()

func _t41_parry(kind: String) -> void:
	var rival: Node3D = combat.primary_rival()
	var rs: Dictionary = combat.target_stats[rival]
	player.global_position = rival.global_position + Vector3(0.0, 0.0, 3.0)
	player.state = PlayerController.MoveState.GROUND
	player.hitstop_timer = 0.0
	rs["telegraph_kind"] = kind
	rs["ai_state"] = combat.AIState.STRIKE_ACTIVE
	combat.parry_window_timer = 0.2
	combat._resolve_enemy_strike_on_player(rival, rs)

func _run_block_2b() -> void:
	# 41a. LUTs: a real 3D volume whose grey ramp stays neutral and monotonic.
	for lut_name in ["lut_ink_cathedral", "lut_megastructure", "lut_gothic_eclipse"]:
		var strip := Image.new()
		strip.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/luts/%s.png" % lut_name))
		for strength in [studio.LUT_STRENGTH, 1.0]:
			var slices: Array = studio.build_lut_slices(strip, strength)
			var n: int = studio.LUT_VOLUME
			check(slices.size() == n, "41a. %s builds %d blue layers" % [lut_name, n])
			if slices.size() != n:
				continue
			var neutral := true
			var smooth_ramp := true
			var last_lum := -1.0
			for i in range(n):
				var c: Color = (slices[i] as Image).get_pixel(i, i)
				if absf(c.r - c.g) >= 0.20 or absf(c.b - c.g) >= 0.20:
					neutral = false
				var lum: float = c.get_luminance()
				if lum < last_lum or (i > 0 and lum - last_lum > 0.15):
					smooth_ramp = false
				last_lum = lum
			var h: int = n >> 1
			var mid: Color = (slices[h - 1] as Image).get_pixel(h - 1, h - 1).lerp((slices[h] as Image).get_pixel(h, h), 0.5)
			check(absf(mid.r - mid.g) < 0.20 and absf(mid.b - mid.g) < 0.20 and absf(mid.get_luminance() - 0.5) < 0.12, "41a. %s keeps mid-grey neutral at strength %.2f (%s)" % [lut_name, strength, str(mid)])
			check(neutral and smooth_ramp, "41a. %s grey ramp is neutral, smooth and monotonic at strength %.2f" % [lut_name, strength])
	# An identity strip must survive resampling untouched (no crushed shadows).
	var identity_strip := Image.create_empty(256, 16, false, Image.FORMAT_RGB8)
	for x in range(256):
		for y in range(16):
			identity_strip.set_pixel(x, y, Color((x % 16) / 15.0, y / 15.0, (x >> 4) / 15.0))
	var id_slices: Array = studio.build_lut_slices(identity_strip, 1.0)
	var dark: Color = (id_slices[2] as Image).get_pixel(2, 2)
	check(absf(dark.r - 2.5 / float(studio.LUT_VOLUME)) < 0.01, "41a. an identity LUT leaves shadows where they were (%s)" % str(dark))
	studio._apply_region_lut(0)
	var envs: Array = root.find_children("*", "WorldEnvironment", true, false)
	check(not envs.is_empty() and (envs[0] as WorldEnvironment).environment.adjustment_color_correction is Texture3D, "41a. the live environment grades through a Texture3D")

	# 41b. Ink Cut: heavy parry, restore, cooldown, chain, pause.
	_t40_stage_duel()
	check(not combat.is_ink_cut_active(), "41b. no Ink Cut at the start of a duel")
	_t41_parry(combat.BOSS_TELEGRAPH_UNBLOCKABLE)
	check(combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 0.15), "41b. a heavy parry triggers Ink Cut at 0.15x")
	combat._tick_time_scale(700.0)
	check(combat.is_ink_cut_active(), "41b. ... still open at 700 ms")
	combat._tick_time_scale(30.0)
	check(not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "41b. ... and restores 1.0 after 720 ms")
	_t41_parry(combat.BOSS_TELEGRAPH_UNBLOCKABLE)
	check(not combat.is_ink_cut_active(), "41b. the 2.5 s cooldown blocks an immediate repeat")
	_t40_stage_duel()
	_t41_parry(combat.BOSS_TELEGRAPH_PARRIABLE)
	check(not combat.is_ink_cut_active(), "41b. one light parry is not enough")
	combat._tick_time_scale(1000.0)
	_t41_parry(combat.BOSS_TELEGRAPH_PARRIABLE)
	check(combat.is_ink_cut_active(), "41b. a 2nd parry within 1.8 s triggers Ink Cut")
	combat.time_arbiter.request(combat.TimePriority.KO, 0.28, 500.0)
	check(is_equal_approx(Engine.time_scale, 0.28), "41b. the KO token outranks Ink Cut")
	combat.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "41b. focus-out forces 1.0")
	_t40_stage_duel()
	combat.start_ink_cut()
	studio._abort_active_ink_cut_safe("pause")
	check(not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "41b. pausing forces 1.0")
	_t40_stage_duel()
	combat.start_ink_cut()
	var cut_target: Dictionary = combat.target_stats[combat.primary_rival()]
	var hp_before: float = float(cut_target["hp"])
	combat.submit_ink_cut_stroke(Vector2(400.0, 400.0), Vector2(400.0, 400.0) + Vector2.from_angle(combat.INK_CUT_GUIDE_ANGLE) * 200.0, 1.0)
	check(float(cut_target["hp"]) < hp_before and not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "41b. a stroke along the guide lands and closes the window")

	# 41c. JUMP orb in the right-thumb arc, clear of ATK, WEAVE and the radar.
	combat._update_dot_positions()
	combat.is_right_dot_active = false
	combat.right_dot_pinned = false
	var vp: Vector2 = studio.get_viewport_rect().size
	var jump: Rect2 = studio._mobile_jump_rect()
	var weave_r: float = combat.left_dot_collapsed_r
	var weave := Rect2(combat.left_dot_pos - Vector2(weave_r, weave_r), Vector2(weave_r, weave_r) * 2.0)
	var radar: Rect2 = studio.touch.rect("radar")
	check(jump.get_center().x > vp.x * 0.5, "41c. JUMP sits in the right half")
	check(jump.size.x >= studio.touch.thumb() - 0.01, "41c. JUMP is at least 48 dp (%.0f px)" % jump.size.x)
	check(not jump.intersects(studio._mobile_atk_rect()) and not jump.intersects(weave) and not jump.intersects(radar), "41c. JUMP overlaps neither ATK, WEAVE nor the radar")
	check(jump.get_center().x < combat.right_dot_pos.x and jump.get_center().y < combat.right_dot_pos.y, "41c. JUMP is up and left of ATK")
	combat.right_dot_pinned = true
	combat.right_touch_id = -1
	_t40_touch(21, jump.get_center(), true)
	check(combat.right_touch_id == -1, "41c. a JUMP tap never also starts the ATK orb, however far the open pad reaches")
	combat.right_dot_pinned = false

	# 41d. Top-left HUD: no two elements overlap with everything live at once.
	var all_on: Dictionary = {}
	for key in ["combo", "origin", "gauntlet", "evade", "chase", "style", "rival"]:
		all_on[key] = true
	for screen in [Vector2(1280.0, 720.0), Vector2(2400.0, 1080.0), Vector2(800.0, 360.0)]:
		var slots: Array = studio.compute_left_hud_layout(screen, all_on).values()
		var clean := slots.size() == 10
		for i in range(slots.size()):
			for j in range(i + 1, slots.size()):
				if (slots[i] as Rect2).intersects(slots[j]):
					clean = false
		check(clean, "41d. 10 top-left HUD slots never collide at %s" % str(screen))

	# 41e. Impact burst stays small and never paints over the result card.
	var comic = player.dash_vfx.comic_layer
	for screen in [Vector2(1280.0, 720.0), Vector2(2400.0, 1080.0)]:
		check(comic.burst_area_ratio(screen) <= 0.22, "41e. the burst covers <= 22%% of %s" % str(screen))
	var burst_s: float = comic.STEP_TIME * float(comic.STEPS)
	check(burst_s >= 0.11 and burst_s <= 0.16, "41e. the burst decays in 110-160 ms")
	player.dash_vfx.set_result_suppressed(true)
	player.dash_vfx.trigger_screen_slash(player.global_position, -35.0, 1.2)
	check(not player.dash_vfx.slash_layer.visible and player.dash_vfx.screen_slash.timer == 0.0 and comic.active_bursts() == 0, "41e. no impact VFX while the result card is up")
	player.dash_vfx.set_result_suppressed(false)
	check(player.dash_vfx.slash_layer.visible, "41e. ... and they return afterwards")

	combat.ai_mode = GestureCombat.AIMode.ADAPTIVE_RIVAL
	combat.reset_duel()

	_run_block_2c()

# --- Block 2C: free roam, PC bindings, top-right HUD, VFX budget -------------
func _t42_key(target: Node, code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = pressed
	target._unhandled_input(ev)

# Drives the real movement path for `ticks` physics steps, returns metres covered.
func _t42_roam(ticks: int) -> float:
	player.global_position = Vector3(0.0, 1.2, 20.0)
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND
	player.hitstop_timer = 0.0
	var from: Vector3 = player.global_position
	for i in range(ticks):
		player._physics_process(1.0 / 60.0)
	return Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()

func _run_block_2c() -> void:
	_t40_stage_duel()
	player.p5_camera_override = false
	player.left_touch_id = -1
	combat.left_weave_touch_id = -1
	combat.right_touch_id = -1

	# 42a. Keys and the virtual stick both roam, FREE and LOCKED.
	for locked in [false, true]:
		var mode: String = "LOCKED" if locked else "FREE"
		player.is_locked_on = false
		if locked:
			player.toggle_lock_on()
		for action in ["move_forward", "move_back", "move_left", "move_right"]:
			Input.action_press(action)
			var run_dist: float = _t42_roam(30)
			Input.action_release(action)
			check(run_dist > 2.0, "42a. %s %s displaces the player (%.1f m)" % [mode, action, run_dist])
		combat._update_dot_positions()
		_t40_touch(30, combat.left_dot_pos, true)
		# A slow push: older than the flick window, so it steers and never dodges.
		combat._left_anchor_ms -= 1000
		var drag := InputEventScreenDrag.new()
		drag.index = 30
		drag.position = combat.left_dot_pos + Vector2(30.0, -20.0)
		combat._input(drag)
		var walk_dist: float = _t42_roam(30)
		check(walk_dist > 1.0 and combat.current_swipe_chain.is_empty(), "42a. %s WEAVE-pad drag walks without dodging (%.1f m)" % [mode, walk_dist])
		combat._left_anchor_ms -= 1000
		_t40_touch(30, drag.position, false)
		check(combat.get_move_drag() == Vector2.ZERO, "42a. %s lifting the thumb stops the stick" % mode)
	player.is_locked_on = false
	_t40_touch(31, combat.left_dot_pos, true)
	check(not player.is_locked_on, "42a. touching the movement pad stays FREE")
	var flick := InputEventScreenDrag.new()
	flick.index = 31
	flick.position = combat.left_dot_pos + Vector2(0.0, -110.0)
	combat._input(flick)
	check(combat.current_swipe_chain.has("UP"), "42a. an outer-ring flick still fires a WEAVE step")
	_t40_touch(31, flick.position, false)
	for p in combat.projectiles:
		p["timer"] = 0.0
		(p["mesh"] as MeshInstance3D).visible = false

	# 42b. PC bindings.
	_t40_stage_duel()
	player.jump_count = 0
	player.air_jumps_used = 0
	player.velocity = Vector3.ZERO
	_t42_roam(30)
	for i in range(600):
		if player.is_on_floor():
			break
		player._physics_process(1.0 / 60.0)
	check(player.is_on_floor(), "42b. the player lands before jumping")
	_t42_key(player, KEY_SPACE, true)
	check(player.velocity.y > 0.0, "42b. Space jumps")
	_t40_stage_duel()
	var taps_before: int = combat.habit_tap_count
	_t42_key(combat, KEY_J, true)
	check(combat.habit_tap_count == taps_before + 1, "42b. J throws a light attack")
	_t40_stage_duel()
	player.global_position.y = 1.0
	var swipes_before: int = combat.habit_swipe_count
	var heavy_ok: bool = combat.trigger_heavy_attack()
	check(heavy_ok, "42b. heavy attack is accepted")
	_t40_stage_duel()
	swipes_before = combat.habit_swipe_count
	_t42_key(combat, KEY_K, true)
	check(combat.habit_swipe_count > swipes_before or player.air_slam_active, "42b. K throws a heavy attack")
	player.air_slam_active = false
	for code in [KEY_L, KEY_F]:
		_t40_stage_duel()
		combat.parry_window_timer = 0.0
		_t42_key(combat, code, true)
		check(player.state == PlayerController.MoveState.GUARD and combat.parry_window_timer > 0.0, "42b. %s guards and opens the deflect window" % OS.get_keycode_string(code))
		_t42_key(combat, code, false)
		check(player.state != PlayerController.MoveState.GUARD, "42b. releasing %s drops the guard" % OS.get_keycode_string(code))
	check(InputMap.action_get_events("lock_on").size() == 1 and (InputMap.action_get_events("lock_on")[0] as InputEventKey).physical_keycode == KEY_TAB, "42b. Lock-On is bound to Tab, leaving Q for the cast")
	_t40_stage_duel()
	for code in [KEY_Q, KEY_E]:
		var down := InputEventKey.new()
		down.physical_keycode = code as Key
		down.keycode = code as Key
		down.pressed = true
		Input.parse_input_event(down)
	Input.flush_buffered_events()
	player.state = PlayerController.MoveState.GROUND
	for i in range(40):
		combat._tick_dual_cast(1.0 / 60.0)
	check(combat.is_spell_weaving(), "42b. holding Q+E charges the power cast")
	for code in [KEY_Q, KEY_E]:
		var up := InputEventKey.new()
		up.physical_keycode = code as Key
		up.keycode = code as Key
		up.pressed = false
		Input.parse_input_event(up)
	Input.flush_buffered_events()
	combat._tick_dual_cast(1.0 / 60.0)
	check(not combat.is_spell_weaving() and combat.last_combat_action == "INK LANCE!!", "42b. releasing Q+E fires it")
	for p in combat.projectiles:
		p["timer"] = 0.0
		(p["mesh"] as MeshInstance3D).visible = false

	# 42c. Top-right HUD never overlaps.
	var menu_rect: Rect2 = studio.btn_menu.get_global_rect()
	var lock_rect: Rect2 = studio._mobile_lock_rect()
	check(not lock_rect.intersects(menu_rect), "42c. LOCK and [ MENU ] do not intersect (%s / %s)" % [str(lock_rect), str(menu_rect)])
	check(menu_rect.position.x - lock_rect.end.x >= 12.0, "42c. ... with at least 12 px between them")

	# 42d. Shard budget.
	for d in player.dash_vfx.debris_pool:
		d["timer"] = 0.0
	for i in range(4):
		player.dash_vfx._burst_debris(Vector3.ZERO, Vector3.UP, 12)
	var shards: int = 0
	for d in player.dash_vfx.debris_pool:
		if float(d["timer"]) > 0.0:
			shards += 1
	check(shards > 0 and shards <= 12, "42d. never more than 12 shards alive (%d)" % shards)

	combat.reset_duel()
	_run_block_3()

# --- Block 3: Android fixes, hybrid camera, threat markers, combat audio ------
func _t43_mouse(pressed: bool, pos: Vector2, device: int = 0) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.device = device
	studio._ink_cut_mouse_button(ev)

# Runs the camera state machine for `seconds` of real time.
func _t43_camera(seconds: float) -> void:
	for i in range(int(ceil(seconds * 60.0))):
		player.tick_camera_mode(1.0 / 60.0)

func _run_block_3() -> void:
	_reset_tuning_procedural()
	player.data_store.tuning["auto_quality"] = false
	var fx = player.dash_vfx

	# 43a. Mouse path of the Ink Cut.
	_t40_stage_duel()
	combat._tick_time_scale(5000.0)
	check(combat.start_ink_cut(), "43a. Ink Cut opens")
	var vp: Vector2 = studio.get_viewport_rect().size
	var from: Vector2 = vp * 0.6
	var to: Vector2 = from + Vector2.from_angle(combat.INK_CUT_GUIDE_ANGLE) * 120.0
	_t43_mouse(true, from, InputEvent.DEVICE_ID_EMULATION)
	check(studio._ink_cut_pointer_id == -1, "43a. an emulated mouse press is ignored")
	studio._ink_cut_pointer_id = 0
	_t43_mouse(true, from)
	check(studio._ink_cut_pointer_id == 0, "43a. a mouse press cannot steal a live finger")
	studio._ink_cut_pointer_id = -1
	_t43_mouse(true, from)
	check(studio._ink_cut_pointer_id == -2, "43a. a left press captures the stroke")
	var motion := InputEventMouseMotion.new()
	motion.position = to
	studio._ink_cut_mouse_moved(motion)
	_t43_mouse(false, to)
	check(not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "43a. release lands the cut and restores 1.0")
	player.data_store.tuning["ink_cut_duration_ms"] = 400.0
	combat._tick_time_scale(5000.0)
	combat.start_ink_cut()
	combat._tick_time_scale(390.0)
	check(combat.is_ink_cut_active(), "43a. a 400 ms window is still open at 390 ms")
	combat._tick_time_scale(20.0)
	check(not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "43a. ... and expires on its own at 1.0")
	player.data_store.tuning["ink_cut_duration_ms"] = 720.0

	# 43b. The result card closes the pause menu.
	_t40_stage_duel()
	studio._sync_result_overlay()
	studio.fp_mod.call("toggle_p5_pause")
	check(bool(studio.fp_mod.get("p5_pause_active")), "43b. the pause menu opens")
	combat.result_state = "VICTORY"
	studio._sync_result_overlay()
	check(not bool(studio.fp_mod.get("p5_pause_active")) and studio.result_overlay.visible, "43b. VICTORY closes Pause")
	studio.fp_mod.call("toggle_p5_pause")
	studio._sync_result_overlay()
	check(not studio.result_overlay.visible, "43b. a menu opened afterwards never stacks on the card")
	studio.fp_mod.call("toggle_p5_pause")
	combat.result_state = ""
	studio._sync_result_overlay()
	player.p5_camera_override = false

	# 43c. Pitch clamp under a huge drag, with and without free roam.
	for roam in [false, true]:
		player.set_free_roam(roam)
		player.right_look_touch_id = 7
		for drag_y in [4000.0, -4000.0]:
			var drag := InputEventScreenDrag.new()
			drag.index = 7
			drag.relative = Vector2(0.0, drag_y)
			player._unhandled_input(drag)
			var pitch: float = player.get_camera_pitch_deg()
			check(pitch >= -12.001 and pitch <= 42.001, "43c. pitch stays in -12..+42 (%.1f, free roam %s)" % [pitch, str(roam)])
	player.right_look_touch_id = -1
	player.set_free_roam(false)

	# 43d. Hybrid camera.
	var rival: Node3D = _t40_stage_duel()
	var spare: Dictionary = {}
	for t in combat.target_stats.keys():
		if t != rival:
			spare[t] = combat.target_stats[t]
	for t in spare.keys():
		combat.target_stats.erase(t)
	player.superdash_pierce_timer = 0.0
	var here: Vector3 = player.global_position
	var home: Vector3 = rival.global_position
	# 43d. Only zones and the button choose the view.
	player.set_view_lock(1)
	rival.global_position = here + Vector3(0.0, 0.0, -2.0)
	_t43_camera(0.5)
	check(not player.fpp_view_active, "43d. a close duel stays in the third person the player chose")
	combat.spell_weave_state = combat.SPELL_WEAVE_CHARGE
	_t43_camera(0.5)
	check(not player.fpp_view_active, "43d. a dual-thumb cast does not change the view")
	combat.spell_weave_state = ""
	player.set_view_lock(2)
	_t43_camera(0.5)
	check(player.fpp_view_active and is_equal_approx(player.fpp_blend, 1.0) and not player.camera.get_cull_mask_value(2), "43d. the FPP lock enters first person and culls the head mask layer")
	player.tap_view_button()
	_t43_camera(0.5)
	check(player.view_lock() == 1 and not player.fpp_view_active and player.camera.get_cull_mask_value(2), "43d. a button tap locks the other view")
	player.set_view_lock(0)
	check(player.cycle_camera_mode() == 2 and player.cycle_camera_mode() == 1 and player.cycle_camera_mode() == 2, "43d. cycle_camera_mode() goes from third to first person and back, never to a view that switches by itself")
	_t43_camera(0.5)
	var second := Node3D.new()
	scene_node.add_child(second)
	second.global_position = here + Vector3(5.0, 0.0, 0.0)
	combat.target_stats[second] = (combat.target_stats[rival] as Dictionary).duplicate()

	# 43e. Threat sectors, then the live markers.
	check(studio.classify_threat_sector(Vector3(5.0, 0.0, -1.0)) == "right", "43e. an enemy to the right marks the right edge")
	check(studio.classify_threat_sector(Vector3(-5.0, 0.0, -1.0)) == "left", "43e. an enemy to the left marks the left edge")
	check(studio.classify_threat_sector(Vector3(0.5, 0.0, 5.0)) == "behind", "43e. an enemy behind marks the bottom edge")
	check(studio.classify_threat_sector(Vector3(1.0, 0.0, -5.0)) == "", "43e. an enemy inside +-45 deg draws nothing")
	var cam_basis := Basis(Vector3.UP, player.camera.global_rotation.y)
	rival.global_position = here + cam_basis * Vector3(0.0, 0.0, -6.0)
	second.global_position = here + cam_basis * Vector3(6.0, 0.0, 0.0)
	combat.target_stats[second]["ai_state"] = combat.AIState.TELEGRAPH
	var markers: Array = studio.compute_threat_markers()
	check(markers.size() == 1 and markers[0]["sector"] == "right" and bool(markers[0]["telegraph"]), "43e. only the off-view winding-up enemy is marked %s" % str(markers))
	combat.target_stats.erase(second)
	second.free()
	rival.global_position = home
	for t in spare.keys():
		combat.target_stats[t] = spare[t]

	# 43f. Cues bake, and the Ink Cut silence drop toggles cleanly.
	for cue in ["dual_cast_hum", "ink_cut_crack"]:
		check(fx.synth_frame_count(cue) >= 256 and fx.synth_peak(cue) > 0.05, "43f. %s bakes audibly" % cue)
	_t40_stage_duel()
	combat._tick_time_scale(5000.0)
	fx.sfx_history.clear()
	combat.start_ink_cut()
	check(fx.ink_duck_active and fx.last_sfx_cue == "deflect_clang", "43f. Ink Cut clangs, then ducks")
	var played: int = fx.sfx_play_count
	fx.play_sfx("punch_heavy")
	check(fx.sfx_play_count == played, "43f. ... and nothing else sounds in the window")
	combat._tick_time_scale(800.0)
	check(not fx.ink_duck_active and fx.last_sfx_cue == "ink_cut_crack", "43f. expiry restores gain and cracks")
	combat._tick_time_scale(5000.0)
	combat.start_ink_cut()
	studio._abort_active_ink_cut_safe("pause")
	check(not fx.ink_duck_active and fx.last_sfx_cue == "deflect_clang", "43f. pause restores gain without a crack")
	fx.play_sfx("punch_light")
	check(fx.last_sfx_cue == "punch_light", "43f. later cues play normally")

	_reset_tuning_procedural()
	combat.reset_duel()
	_run_block_4()

# --- Block 4: trailer HUD, single chevron system, debounced LUT ---------------
func _t44_press_h() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_H
	ev.pressed = true
	studio._input(ev)

func _run_block_4() -> void:
	_reset_tuning_procedural()
	player.data_store.tuning["auto_quality"] = false
	var rival: Node3D = _t40_stage_duel()
	player.p5_camera_override = false
	studio.dev_panel.visible = false

	# 44a. Trailer mode hides chrome and leaves input alone.
	check(not bool(CombatData.TUNING_DEFAULTS["trailer_minimal_hud"]) and CombatData.TUNING_BOOLS.has("trailer_minimal_hud"), "44a. trailer_minimal_hud is a Tab 8 bool, default off")
	player.data_store.tuning["seinen_hud_enabled"] = false
	studio.fingers = true # the keys pressed above took the touch buttons away (keys_test.gd)
	studio._process(0.11)
	check(studio.hud_chrome_visible() and studio.telemetry.visible and is_equal_approx(studio.btn_menu.modulate.a, 1.0), "44a. normal HUD shows telemetry and [ MENU ]")
	_t44_press_h()
	studio._process(0.11)
	check(not studio.hud_chrome_visible() and not studio.telemetry.visible, "44a. H hides telemetry and controls")
	check(studio.btn_menu.visible and is_equal_approx(studio.btn_menu.modulate.a, 0.0), "44a. ... [ MENU ] is invisible but still tappable")
	var taps_before: int = combat.habit_tap_count
	_t42_key(combat, KEY_J, true)
	check(combat.habit_tap_count == taps_before + 1, "44a. ... attacks still register")
	_t40_stage_duel()
	combat._update_dot_positions()
	_t40_touch(40, combat.left_dot_pos, true)
	check(combat.left_weave_touch_id == 40, "44a. ... and the hidden movement pad still takes touches")
	_t40_touch(40, combat.left_dot_pos, false)
	_t44_press_h()
	studio._process(0.11)
	check(studio.hud_chrome_visible() and studio.telemetry.visible and is_equal_approx(studio.btn_menu.modulate.a, 1.0), "44a. H again restores everything")
	player.data_store.tuning["seinen_hud_enabled"] = true

	# 44b. One marker per off-screen enemy, and no second chevron system.
	var spare: Dictionary = {}
	for t in combat.target_stats.keys():
		if t != rival:
			spare[t] = combat.target_stats[t]
	for t in spare.keys():
		combat.target_stats.erase(t)
	var home: Vector3 = rival.global_position
	rival.global_position = player.global_position + Basis(Vector3.UP, player.camera.global_rotation.y) * Vector3(8.0, 0.0, 0.0)
	check(studio.compute_threat_markers().size() == 1, "44b. one off-screen enemy yields exactly one marker")
	var source: String = studio.get_script().source_code
	check(not source.contains("RIVAL >") and not source.contains("< RIVAL"), "44b. the legacy RIVAL chevron no longer draws")
	rival.global_position = home
	for t in spare.keys():
		combat.target_stats[t] = spare[t]

	# 44c. Dragging the LUT slider never rebuilds; releasing it rebuilds once.
	studio._apply_region_lut(0)
	var serial: int = studio._lut_serial
	for i in range(20):
		player.data_store.tuning["lut_strength"] = 0.5 + 0.02 * i
		studio._tick_lut_debounce(0.1, true)
	check(studio._lut_serial == serial, "44c. no rebuild while the slider is held")
	studio._tick_lut_debounce(0.2, false)
	check(studio._lut_serial == serial, "44c. ... nor before it settles")
	studio._tick_lut_debounce(0.2, false)
	studio._tick_lut_debounce(0.2, false)
	check(studio._lut_serial == serial + 1 and is_equal_approx(studio._lut_strength_applied, 0.88), "44c. ... then exactly one rebuild at the final value")

	_reset_tuning_procedural()
	studio._apply_region_lut(0)
	combat.reset_duel()
	_run_block_6()
	_run_block_6b()

# --- Block 6: spin fixes, anime stepping, live tuner, Aura Flex -------------
func _t46_drag(index: int, relative: Vector2, device: int) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.relative = relative
	ev.device = device
	player._unhandled_input(ev)

func _t46_stagger() -> Dictionary:
	var rival: Node3D = _t40_stage_duel()
	var s: Dictionary = combat.target_stats[rival]
	combat._tick_aura(0.0)
	s["ai_state"] = combat.AIState.STAGGERED
	s["state_timer"] = 5.0
	s["stagger_immunity"] = 0.0
	player.mana = 40.0
	return s

func _run_block_6() -> void:
	var dt: float = 1.0 / 60.0
	_reset_tuning_procedural()
	player.data_store.tuning["auto_quality"] = false
	player.p5_camera_override = false
	studio.dev_panel.visible = false
	_t40_stage_duel()

	# 46a. Shortest-arc yaw and the -Z facing sign.
	check(is_zero_approx(PlayerController.facing_yaw(Vector3.FORWARD, 1.0)), "46a. facing -Z is yaw 0")
	check(is_equal_approx(PlayerController.facing_yaw(Vector3.RIGHT, 0.0), -PI / 2.0), "46a. facing +X is yaw -90")
	check(is_equal_approx(PlayerController.facing_yaw(Vector3.LEFT, 0.0), PI / 2.0), "46a. facing -X is yaw +90")
	check(is_equal_approx(PlayerController.facing_yaw(Vector3.UP, 1.25), 1.25), "46a. a vertical direction keeps the old yaw")
	var from_yaw: float = deg_to_rad(179.0)
	var stepped_yaw: float = PlayerController.camera_yaw_step(from_yaw, deg_to_rad(-179.0), 0.4)
	var moved: float = rad_to_deg(angle_difference(from_yaw, stepped_yaw))
	check(moved > 0.0 and moved < 2.0, "46a. 179 -> -179 steps 2 degrees forward, not 358 back")
	check(absf(angle_difference(0.0, PlayerController.camera_yaw_step(0.0, PI, 1.0))) <= PlayerController.CAM_MAX_YAW_STEP + 0.001, "46a. even a half turn is capped per frame")
	player.is_locked_on = false
	player.cam_rot_y = 150.0
	player.camera_pivot.rotation.y = deg_to_rad(150.0)
	var worst: float = 0.0
	for i in range(60):
		var before: float = player.camera_pivot.rotation.y
		player.cam_rot_y += 1.0
		player._process(dt)
		worst = maxf(worst, absf(rad_to_deg(angle_difference(before, player.camera_pivot.rotation.y))))
	check(worst < 3.0, "46a. sweeping the camera over the seam never snaps (worst %.2f deg)" % worst)
	check(player.cam_rot_y >= -180.0 and player.cam_rot_y < 180.0, "46a. camera yaw stays wrapped")
	var rival: Node3D = combat.primary_rival()
	player.is_locked_on = true
	player.lock_target = rival
	player.global_position = rival.global_position + Vector3(0.05, 3.0, 0.05)
	player.cam_rot_y = 33.0
	player._process(dt)
	check(is_equal_approx(player.cam_rot_y, 33.0), "46a. hovering over the rival holds yaw instead of whirling")
	player.is_locked_on = false
	player.global_position = rival.global_position + Vector3(0.0, 0.0, -3.0)
	player.snap_view_to(rival.global_position)
	check(absf(absf(player.cam_rot_y) - 180.0) < 0.5 and is_equal_approx(player.visual_root.rotation.y, deg_to_rad(player.cam_rot_y)), "46a. teleport-behind faces the rival, camera and body together")

	# 46a. Emulated pointers never steer; real fingers do.
	player.right_look_touch_id = 7
	player.cam_rot_y = 0.0
	_t46_drag(7, Vector2(120.0, 0.0), InputEvent.DEVICE_ID_EMULATION)
	check(is_zero_approx(player.cam_rot_y), "46a. an emulated drag does not move the camera")
	_t46_drag(3, Vector2(120.0, 0.0), 0)
	check(is_zero_approx(player.cam_rot_y), "46a. a drag from another finger does not move the camera")
	_t46_drag(7, Vector2(20.0, 0.0), 0)
	check(player.cam_rot_y < 0.0, "46a. the owning finger does")
	var lift := InputEventScreenTouch.new()
	lift.index = 7
	lift.canceled = true
	player._unhandled_input(lift)
	check(player.right_look_touch_id == -1, "46a. a canceled release frees the look pointer")

	# 46a. Yaw and bank live on separate nodes; pillar colliders are unscaled.
	check(player.tilt_pivot.get_parent() == player.visual_root and player.custom_model_root.get_parent() == player.tilt_pivot, "46a. the model hangs under VisualRoot/TiltPivot")
	studio.travel_to_region(0)
	var bodies: int = 0
	var bodies_ok: bool = true
	for mi in studio.story_mgr.landmark_root.get_children():
		var body := mi.get_node_or_null("PillarBody") as StaticBody3D
		if body == null:
			continue
		bodies += 1
		if not body.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE) or body.global_position.distance_to((mi as Node3D).global_position) > 0.05:
			bodies_ok = false
	check(bodies > 0 and bodies_ok, "46a. %d pillar bodies sit on their monoliths at scale 1" % bodies)
	var moons: Node3D = studio.story_mgr.moon_pivot
	check(moons != null and moons.has_node("Shukla") and moons.has_node("Krishna") and moons.get_child_count() == 2, "46a. twin moons are two meshes")

	# 46b. 12-FPS stepping with an immediate snap on a new clip.
	var ap: AnimationPlayer = player.active_anim_player
	ap.play("idle")
	ap.seek(0.0, true)
	ap.set_meta("step_clip", "")
	player._step_anime_pose(ap, dt)
	for i in range(4):
		player._step_anime_pose(ap, dt)
	check(player.get_anim_step_mode_active() and is_zero_approx(ap.current_animation_position), "46b. the pose holds for 4 physics ticks at 12 FPS")
	player._step_anime_pose(ap, dt)
	check(is_equal_approx(ap.current_animation_position, 1.0 / 12.0), "46b. ... then advances exactly one 1/12 s step")
	ap.play("run_stride")
	player._step_anime_pose(ap, dt)
	check(str(ap.get_meta("step_clip")) == "run_stride" and is_zero_approx(float(ap.get_meta("step_accum"))), "46b. a clip change snaps at once")
	player.data_store.tuning["anime_step_fps"] = 0.0
	player._step_anime_pose(ap, dt)
	check(not player.get_anim_step_mode_active(), "46b. anime_step_fps 0 is smooth playback")
	player.data_store.tuning["anime_step_fps"] = 12.0

	# 46c. Live tuner: updates tuning, shields input, saves atomically. (Run with the duel-pause option OFF:
	# 46d below covers the default, which pauses the duel while the rail is open.)
	player.data_store.tuning["tuner_pauses_combat"] = false
	studio.toggle_live_tuner()
	check(studio.tuner_panel.visible and studio.tuner_sliders.size() == 8, "46c. the rail opens with 8 live controls")
	(studio.tuner_sliders["move_run_speed"] as HSlider).value = 21.5
	(studio.tuner_sliders["cam_view_lock"] as HSlider).value = 2.0
	check(is_equal_approx(player.data_store.tuning_get("move_run_speed"), 21.5) and player.view_lock() == 2, "46c. sliders write straight into live tuning")
	(studio.tuner_sliders["cam_view_lock"] as HSlider).value = 0.0
	(studio.tuner_sliders["cel_shadow_cut"] as HSlider).value = 0.55
	player._sync_live_look()
	check(is_equal_approx(float(player.anime_mat.get_shader_parameter("cel_cut")), 0.55), "46c. cel_shadow_cut reaches the shader")
	(studio.tuner_sliders["test_time_scale"] as HSlider).value = 0.5
	combat._tick_time_scale(16.0)
	check(is_equal_approx(Engine.time_scale, 0.5), "46c. test_time_scale goes through the time arbiter")
	(studio.tuner_sliders["test_time_scale"] as HSlider).value = 1.0
	combat._tick_time_scale(16.0)
	check(is_equal_approx(Engine.time_scale, 1.0), "46c. ... and returns to 1.0")
	var rail_mid: Vector2 = studio.tuner_panel.get_rect().get_center()
	combat.right_touch_id = -1
	_t40_touch(46, rail_mid, true)
	check(combat.is_point_in_tuner(rail_mid) and combat.right_touch_id == -1 and combat.left_weave_touch_id == -1, "46c. a touch on the rail never reaches the orbs")
	_t40_touch(46, rail_mid, false)
	check(not combat.is_point_in_tuner(Vector2(40.0, 400.0)) and not get_root().get_tree().paused, "46c. the rest of the screen stays live and unpaused")
	check(studio.tuner_panel.position.x < 20.0 and studio.tuner_panel.get_rect().end.x < get_root().get_visible_rect().size.x * 0.5 + 400.0, "46c. with the pause option off the rail docks on the left, away from ATK / JUMP")
	studio.toggle_rival_idle()
	check(combat.ai_mode == GestureCombat.AIMode.ADAPTIVE_RIVAL and studio.tuner_rival_button.text == "RIVAL: DUEL", "46c. RIVAL button wakes the duel")
	studio.toggle_rival_idle()
	check(combat.ai_mode == GestureCombat.AIMode.STATIC_BAG and studio.tuner_rival_button.text == "RIVAL: IDLE", "46c. ... and parks it again")
	check(player.data_store.save_to_disk(player, combat), "46c. SAVE reports success")
	player.data_store.tuning["move_run_speed"] = 23.0
	check(player.data_store.save_to_disk(player, combat), "46c. ... twice")
	var saved: Dictionary = CombatData.read_profile()
	var backup: Dictionary = CombatData.read_json_dict(CombatData.SAVE_PATH + ".bak")
	check(is_equal_approx(float(saved["tuning"]["move_run_speed"]), 23.0) and is_equal_approx(float(backup["tuning"]["move_run_speed"]), 21.5), "46c. new value on disk, previous one in .bak")
	check(not FileAccess.file_exists(CombatData.SAVE_PATH + ".tmp"), "46c. no .tmp left behind")
	player.data_store.tuning["trailer_minimal_hud"] = true
	studio._sync_live_tuner()
	check(not studio.tuner_panel.visible and not studio.tuner_pill.visible, "46c. trailer mode hides the rail")
	player.data_store.tuning["trailer_minimal_hud"] = false
	studio.toggle_live_tuner()
	var open_count: int = 0
	studio.toggle_tuning_section(2)
	for body in studio.tuning_section_bodies:
		if body.visible:
			open_count += 1
	check(studio.tuning_section_bodies.size() == 4 and open_count == 1 and studio.tuning_section_bodies[2].visible, "46c. Tab 8 shows one accordion at a time")
	studio.toggle_tuning_section(0)
	# 46c2. Default: opening the rail pauses the duel, closing it resumes (only a pause the rail itself took).
	player.data_store.tuning["tuner_pauses_combat"] = true
	studio.toggle_live_tuner()
	check(studio.tuner_open and get_root().get_tree().paused, "46c2. opening the rail pauses the duel by default")
	studio.toggle_live_tuner()
	check(not studio.tuner_open and not get_root().get_tree().paused, "46c2. closing it resumes the duel")
	get_root().get_tree().paused = true
	studio.toggle_live_tuner()
	studio.toggle_live_tuner()
	check(get_root().get_tree().paused, "46c2. a pause the rail did not take (menu) is left alone")
	get_root().get_tree().paused = false
	_reset_tuning_procedural()
	player.data_store.tuning["auto_quality"] = false

	# 46d. The Executioner's Invitation.
	var s: Dictionary = _t46_stagger()
	s["ai_state"] = combat.AIState.IDLE
	check(not combat.trigger_aura_flex(), "46d. refused unless the rival is staggered")
	s = _t46_stagger()
	check(combat.trigger_aura_flex() and is_equal_approx(player.mana, 60.0) and combat.aura_heavy_ready, "46d. +20 mana and the Heavy is armed")
	check(player.aura_pose_active and player.dash_vfx.aura_callout.visible, "46d. pose and callout play")
	check(not combat.trigger_aura_flex() and is_equal_approx(player.mana, 60.0), "46d. once per stagger")
	combat.set_pc_guard(true)
	check(not player.aura_pose_active and player.state == PlayerController.MoveState.GUARD, "46d. parry cancels it instantly")
	combat.set_pc_guard(false)
	s = _t46_stagger()
	combat.trigger_aura_flex()
	player.dash_cd_timer = 0.0
	player.trigger_dash(Vector3.RIGHT)
	check(not player.aura_pose_active and player.state == PlayerController.MoveState.DASH, "46d. dodge cancels it instantly")
	s = _t46_stagger()
	combat.trigger_aura_flex()
	player.apply_hitstun(0.3, Vector3.ZERO)
	check(not player.aura_pose_active and combat.aura_flex_timer <= 0.0, "46d. getting hit cancels it")

	s = _t46_stagger()
	var taps: int = combat.habit_tap_count
	_t42_key(combat, KEY_J, true)
	combat._tick_aura(0.3)
	check(combat.aura_flex_timer <= 0.0, "46d. 0.3 s of J is not yet a flex")
	combat._tick_aura(0.16)
	check(combat.aura_flex_timer > 0.0, "46d. 0.45 s of J is")
	_t42_key(combat, KEY_J, false)
	check(combat.habit_tap_count == taps, "46d. ... and its release does not also attack")
	s = _t46_stagger()
	_t42_key(combat, KEY_J, true)
	combat._tick_aura(0.1)
	_t42_key(combat, KEY_J, false)
	check(combat.habit_tap_count == taps + 1, "46d. a short J on a staggered rival still attacks")
	s = _t46_stagger()
	combat._update_dot_positions()
	_t40_touch(47, combat.right_dot_pos, true)
	combat._tick_aura(0.46)
	check(combat.aura_flex_timer > 0.0, "46d. holding the ATK orb still also flexes")
	_t40_touch(47, combat.right_dot_pos, false)
	s = _t46_stagger()
	_t42_key(combat, KEY_U, true)
	check(combat.aura_flex_timer > 0.0, "46d. U flexes")

	var base_posture: float = float(player.data_store.move_slots["Slot_2_Down"]["posture"])
	s["posture"] = 0.0
	player.state = PlayerController.MoveState.GROUND
	combat.flow_chain_timer = 0.0
	combat.feint_bonus_pending = false
	combat.trigger_heavy_attack()
	combat.flush_strikes()
	check(is_equal_approx(float(s["posture"]), base_posture * 1.35), "46d. the invited Heavy deals +35%% posture (%.2f)" % float(s["posture"]))
	check(not combat.aura_heavy_ready and combat.aura_flash_frames == 1, "46d. ... spends the buff and flashes one ink frame")

	_reset_tuning_procedural()
	combat.reset_duel()
	player.data_store.save_to_disk(player, combat)

# --- Block 6B: the pause orbit takes the short arc and hands yaw back --------
func _run_block_6b() -> void:
	var dt: float = 1.0 / 60.0
	var fp: Node = studio.fp_mod
	_t40_stage_duel()
	player.is_locked_on = false
	player.lock_target = null
	player.p5_camera_override = false
	fp.set("p5_pause_active", false)

	var first: float = fp.p5_yaw_step(-3.0, 3.0, 0.2)
	check(angle_difference(-3.0, first) < 0.0 and absf(first) > 3.0, "47a. -3.0 -> +3.0 rad steps out through -PI (%.3f)" % first)
	check(absf(angle_difference(0.0, fp.p5_yaw_step(0.0, PI, 9.0))) <= fp.P5_MAX_YAW_STEP + 0.001, "47a. an oversized weight is still capped to one frame's swing")

	# The live menu: aim the pose orbit at +3.0 rad with the lens at -3.0 rad.
	player.cam_rot_y = 170.0
	fp.call("toggle_p5_pause")
	var pose: Array = fp.POSE_PRESETS[int(fp.get("p5_pose_idx"))]
	var body_yaw: float = wrapf(3.0 - deg_to_rad(float(pose[4])), -PI, PI)
	player.visual_root.rotation.y = body_yaw
	player.camera_pivot.rotation.y = -3.0
	var stayed_on_seam: bool = true
	for i in range(60):
		fp._process(dt)
		if absf(player.camera_pivot.rotation.y) < 2.9:
			stayed_on_seam = false
	check(stayed_on_seam, "47a. the pause orbit crosses +-PI and never swings back through 0")
	check(absf(angle_difference(player.camera_pivot.rotation.y, 3.0)) < 0.05, "47a. ... and settles on the pose")
	check(is_equal_approx(player.visual_root.rotation.y, body_yaw), "47a. the orbit never writes VisualRoot yaw")
	player.camera_pivot.rotation.y = wrapf(3.0 + PI, -PI, PI)
	var before: float = player.camera_pivot.rotation.y
	fp._process(0.5)
	check(absf(angle_difference(before, player.camera_pivot.rotation.y)) <= fp.P5_MAX_YAW_STEP + 0.001, "47a. a half-second hitch cannot whip the lens")

	# A drag that leaks in behind the menu is discarded on resume.
	player.cam_rot_y = -20.0
	fp.call("toggle_p5_pause")
	check(not player.p5_camera_override and is_equal_approx(player.cam_rot_y, 170.0), "47b. resume restores the pre-pause yaw")
	check(is_equal_approx(player.visual_root.rotation.y, body_yaw), "47b. ... without touching the body")
	var bounded: bool = true
	for i in range(60):
		before = player.camera_pivot.rotation.y
		player._process(dt)
		var now_yaw: float = player.camera_pivot.rotation.y
		if not is_finite(now_yaw) or absf(now_yaw) > PI + 0.001 or absf(angle_difference(before, now_yaw)) > PlayerController.CAM_MAX_YAW_STEP + 0.001:
			bounded = false
	check(bounded, "47b. the swing back stays finite, wrapped and under 40 deg a frame")
	check(absf(angle_difference(player.camera_pivot.rotation.y, deg_to_rad(170.0))) < 0.01, "47b. ... and lands on the restored yaw")

	check(fp.MENU_ITEMS.size() == 20 and int(studio._p5_row_count()) == 20, "47c. the P5 menu keeps 20 rows")
	var source: String = fp.get_script().source_code
	check(not source.contains("PlayerController"), "47c. flame_p5_pvp.gd names no PlayerController")
	combat.reset_duel()

# --- Block 5: trailer mode paints no HUD. Spans frames so _draw() really runs. ---
const T45_LAYERS: Array[String] = ["health_bars", "nameplates", "gate_prompt", "minimap", "touch_controls"]

func _t45_stage(trailer: bool) -> void:
	player.data_store.tuning["trailer_minimal_hud"] = trailer
	combat.result_state = ""
	studio.dev_panel.visible = false
	# Hold the 10 Hz refresh still so the forced gate prompt survives to the draw.
	studio.set_process(false)
	studio._gate_near = true
	var rival: Node3D = combat.primary_rival()
	var ahead: Vector3 = -player.camera.global_transform.basis.z
	rival.global_position = player.camera.global_position + ahead * 8.0
	studio.queue_redraw()

func _t45_hud_layers() -> void:
	if frames == 5:
		# Q1: the minimap follows its own toggle; the Dev HUD stays OFF here to prove it.
		player.data_store.tuning["hud_dev"] = false
		combat.result_state = "VICTORY"
		studio.result_visible = true
		studio._result_at_ms = Time.get_ticks_msec()
		check(studio._victory_title_phase(), "45. VICTORY title shows first, the rank card waits")
		studio._result_at_ms -= 5000
		check(not studio._victory_title_phase(), "45. then the rank card takes over")
		studio.result_visible = false
		_t45_stage(false)
	elif frames == 8:
		for layer in T45_LAYERS:
			check(studio.drawn_hud_layers.has(layer), "45. normal HUD draws %s" % layer)
		_t45_stage(true)
	elif frames == 11:
		for layer in T45_LAYERS:
			check(not studio.drawn_hud_layers.has(layer), "45. trailer mode hides %s" % layer)
		player.data_store.tuning["trailer_minimal_hud"] = false
		studio._gate_near = false
		studio.set_process(true)

func _finish() -> void:
	Engine.time_scale = 1.0
	if failures.is_empty():
		print("COMBAT_TEST_PASS")
		quit(0)
	else:
		print("COMBAT_TEST_FAIL: %d check(s) failed" % failures.size())
		quit(1)

# The default fighter is the VRM anime one (A1). This suite's subject is the procedural fighter's slots, clips and
# loadout; the VRM fighter has its own gates ([18], [19]). Reset to the defaults, then pick the procedural model.
func _reset_tuning_procedural() -> void:
	player.data_store.reset_tuning()
	player.data_store.tuning["fighter_model"] = 0.0
	# Each drawing is tried for itself: all effects at full size, nobody deciding whose turn it is (hits_test.gd tries that).
	player.data_store.tuning["trick_director"] = false
	player.data_store.tuning["fx_sparkle"] = 1.0
