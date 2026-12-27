extends SceneTree

# Automated GPU playtest: injects phone + PC input, saves screenshots and audits
# the live audio output. Needs a real display (it renders).
# Run: godot --path . --resolution 960x540 -s res://tools/auto_playtest.gd
# Exit 0 = every assertion passed and the engine logged no error or warning.

var OUT_DIR: String = OS.get_cache_dir() + "/ssz-work/stills/playtest"
const SHOT_SIZE := Vector2i(960, 540)
const WATCHDOG_MS: int = 150000
const NEW_CUES: Array[String] = ["dual_cast_hum", "ink_cut_crack"] # tones; the blows are recordings (sound_test.gd)

class ErrorTrap extends Logger:
	var hits: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		hits.append("%s:%d %s() %s %s" % [file, line, function, code, rationale])

var scene_node: Node = null
var player: PlayerController = null
var combat: GestureCombat = null
var studio: Node = null
var failures: Array[String] = []
var trap := ErrorTrap.new()
var saved_profile := PackedByteArray()
var had_profile: bool = false

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("PLAYTEST_FAIL: needs a real display, not --headless")
		quit(1)
		return
	OS.add_logger(trap)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# The run must never rewrite the player's saved loadout.
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("PLAYTEST_FAIL: watchdog, the run hung")
		quit(1)
		return true
	return false

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func shot(file_name: String) -> void:
	studio.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img.get_size() != SHOT_SIZE:
		img.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
	check(img.save_png("%s/%s.png" % [OUT_DIR, file_name]) == OK, "saved %s.png" % file_name)

# --- Input injection ---------------------------------------------------------
func send(ev: InputEvent) -> void:
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func to_window(p: Vector2) -> Vector2:
	return root.get_final_transform() * p

func touch(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = to_window(pos)
	ev.pressed = pressed
	send(ev)

func drag(index: int, pos: Vector2, relative: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = to_window(pos)
	ev.relative = relative
	send(ev)

# What Android adds next to every finger: a mouse event tagged as emulated.
func emulated_mouse(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.device = InputEvent.DEVICE_ID_EMULATION
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = to_window(pos)
	send(ev)

func emulated_motion(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.device = InputEvent.DEVICE_ID_EMULATION
	ev.position = to_window(pos)
	send(ev)

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	send(ev)

# --- Staging -----------------------------------------------------------------
func stage(distance: float, lock: bool) -> Node3D:
	combat.reset_duel()
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	var rival: Node3D = combat.primary_rival()
	rival.global_position = Vector3(0.0, rival.global_position.y, -4.0)
	player.global_position = Vector3(0.0, 1.6, -4.0 + distance)
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND
	player.hp = player.max_hp
	player.mana = player.max_mana
	player.hitstun_timer = 0.0
	player.hitstop_timer = 0.0
	player.cam_rot_y = 0.0
	player.cam_rot_x = -16.0
	player.is_locked_on = false
	player.lock_target = null
	if lock:
		player.toggle_lock_on()
	return rival

func heavy_parry(rival: Node3D) -> void:
	combat._ink_cooldown_ms = 0.0
	combat._perform_deflect_parry(rival, combat.target_stats[rival], true)

func _main() -> void:
	await wait(1.5)
	player = scene_node.get_node("Player") as PlayerController
	combat = scene_node.get_node("CombatManager") as GestureCombat
	studio = scene_node.get_node("DevStudio")
	player.data_store.reset_tuning()
	player.data_store.tuning["auto_quality"] = false
	player.data_store.tuning["quality_tier"] = 2
	player.data_store.tuning["immortal_mode"] = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	await wait(0.5)

	await _scenario_ink_cut()
	await _scenario_fpp()
	await _scenario_roam()
	await _scenario_threats()
	await _scenario_trailer_and_result()
	await _scenario_spin()
	await _scenario_moons_tuner_aura()
	await _scenario_audio()
	await _finish()

# --- 1. Android Ink Cut ------------------------------------------------------
func _scenario_ink_cut() -> void:
	print("[1] Android Ink Cut stress")
	player.data_store.tuning["ink_cut_duration_ms"] = 1200.0
	var rival := stage(3.0, true)
	await wait(0.6)
	heavy_parry(rival)
	check(combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, combat.INK_CUT_SCALE), "heavy parry opens Ink Cut slow-mo")
	await wait(0.2)
	var st: Dictionary = combat.get_ink_cut_state()
	var dir := Vector2.from_angle(float(st["guide_angle_rad"]))
	var mid := Vector2(float(st["guide_origin_x"]), float(st["guide_origin_y"]))
	var from: Vector2 = mid - dir * float(st["guide_length_px"]) * 0.5
	var to: Vector2 = mid + dir * float(st["guide_length_px"]) * 0.5
	var hp_before: float = float(combat.target_stats[rival]["hp"])
	emulated_mouse(from, true)
	touch(0, from, true)
	emulated_mouse(from, true)
	check(studio._ink_cut_pointer_id == 0, "the finger owns the stroke, not its emulated mouse")
	# An unbound key: Shift would dash the fighter out of the shot.
	key(KEY_F9, true)
	key(KEY_F9, false)
	check(studio._ink_cut_pointer_id == 0, "a key press mid-stroke does not drop the finger")
	var last: Vector2 = from
	for i in range(1, 9):
		var p: Vector2 = from.lerp(to, i / 8.0)
		emulated_motion(p)
		drag(0, p, p - last)
		last = p
		await process_frame
		if i == 6:
			await shot("ink_cut")
	emulated_mouse(to, false)
	touch(0, to, false)
	emulated_mouse(to, false)
	await process_frame
	check(not combat.is_ink_cut_active(), "the stroke completes the cut")
	check(float(combat.target_stats[rival]["hp"]) < hp_before, "... and damages the rival")
	await wait(0.5)
	check(is_equal_approx(Engine.time_scale, 1.0), "time scale restored after completion (%.2f)" % Engine.time_scale)

	# Aborted by the pause menu mid-stroke.
	rival = stage(3.0, true)
	await wait(0.3)
	heavy_parry(rival)
	await wait(0.1)
	touch(0, from, true)
	drag(0, mid, mid - from)
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await wait(0.2)
	check(not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "pause aborts the cut and restores 1.0")
	touch(0, mid, false)
	if bool(studio.fp_mod.get("p5_pause_active")):
		studio.fp_mod.call("toggle_p5_pause")
	await wait(0.2)
	check(not paused and is_equal_approx(Engine.time_scale, 1.0), "the game resumes at 1.0")

	# Never drawn: must time out on the wall clock.
	rival = stage(3.0, true)
	heavy_parry(rival)
	await wait(1.6)
	check(not combat.is_ink_cut_active() and is_equal_approx(Engine.time_scale, 1.0), "an ignored cut expires on its own")
	player.data_store.tuning["ink_cut_duration_ms"] = 720.0

# --- 2. First person ---------------------------------------------------------
# Hand positions as rendered. IK modifiers only exist inside skeleton_updated;
# reading the bone pose at any other time returns the un-solved animation.
var _hands_world: Dictionary = {}

func _record_hands() -> void:
	var skel: Skeleton3D = player.active_skeleton
	for i in range(skel.get_bone_count()):
		var bone: String = skel.get_bone_name(i)
		if bone.begins_with("Hand"):
			_hands_world[bone] = skel.global_transform * skel.get_bone_global_pose(i).origin

# Screen position of every hand as a 0..1 fraction of the viewport.
func hand_points(verbose: bool = true) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var vp: Vector2 = root.get_visible_rect().size
	for bone in _hands_world:
		var world: Vector3 = _hands_world[bone]
		var local: Vector3 = player.camera.global_transform.affine_inverse() * world
		if local.z >= -player.camera.near:
			continue
		var p: Vector2 = player.camera.unproject_position(world) / vp
		if verbose:
			print("       %s screen (%.2f, %.2f) depth %.2f m" % [bone, p.x, p.y, -local.z])
		out.append(p)
	return out

func framed(points: Array[Vector2]) -> int:
	var n: int = 0
	for p in points:
		if p.x > 0.05 and p.x < 0.95 and p.y > 0.3 and p.y < 0.98:
			n += 1
	return n

func head_mask_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D and n.name.begins_with("Slot_HeadMask_"):
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		head_mask_meshes(c, out)

func grab() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

# Share of the frame the player's own body paints: render without it, with it, without it
# again. Pixels that already differ between the two bodiless frames (a dash moves the whole
# world) are not the body's, so they are left out of the count.
func own_body_coverage() -> float:
	player.visual_root.visible = false
	var bare_a: Image = await grab()
	player.visual_root.visible = true
	var with_body: Image = await grab()
	player.visual_root.visible = false
	var bare_b: Image = await grab()
	player.visual_root.visible = true
	var changed: int = 0
	var total: int = 0
	for y in range(0, with_body.get_height(), 4):
		for x in range(0, with_body.get_width(), 4):
			var a: Color = with_body.get_pixel(x, y)
			var b: Color = bare_a.get_pixel(x, y)
			var c: Color = bare_b.get_pixel(x, y)
			total += 1
			if absf(b.r - c.r) + absf(b.g - c.g) + absf(b.b - c.b) > 0.15:
				continue
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.15:
				changed += 1
	return float(changed) / float(maxi(1, total))

func check_lens_clear(label: String) -> void:
	var cover: float = await own_body_coverage()
	check(cover < 0.2, "%s: own body leaves the lens clear (%.0f%% of frame)" % [label, cover * 100.0])

# X2 item 2: the own body may never fill the lens, whatever the fighter is doing.
# Punch spam and dashes are sampled every few frames; the worst share must stay <= 20%.
const LENS_LIMIT: float = 0.2

func _lens_sweep() -> void:
	var worst_spam: float = 0.0
	for i in range(36):
		combat.trigger_tap_attack()
		await wait(0.09)
		if i % 3 == 2:
			var c: float = await own_body_coverage()
			if c > worst_spam:
				worst_spam = c
				if c > 0.12:
					await shot("fpp_spam_worst")
	var worst_dash: float = 0.0
	for dir in [Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0)]:
		stage(2.6, true)
		await wait(0.3)
		player.trigger_dash(dir)
		for k in range(6):
			await wait(0.05)
			var dc: float = await own_body_coverage()
			if dc > worst_dash:
				worst_dash = dc
				if dc > 0.2:
					await shot("fpp_dash_worst")
	print("LENS punch spam worst %.0f%%, dash worst %.0f%%" % [worst_spam * 100.0, worst_dash * 100.0])
	check(worst_spam <= LENS_LIMIT, "FPP punch spam: own body stays under %.0f%% of the frame (worst %.0f%%)" % [LENS_LIMIT * 100.0, worst_spam * 100.0])
	check(worst_dash <= LENS_LIMIT, "FPP dashes: own body stays under %.0f%% of the frame (worst %.0f%%)" % [LENS_LIMIT * 100.0, worst_dash * 100.0])
	stage(2.2, true)

func _scenario_fpp() -> void:
	print("[2] FPP hand framing")
	stage(2.2, true)
	player.data_store.tuning["cam_view_lock"] = 2
	player.active_skeleton.skeleton_updated.connect(_record_hands)
	await wait(1.0)
	var masks: Array[MeshInstance3D] = []
	head_mask_meshes(player.custom_model_root, masks)
	var layered: bool = not masks.is_empty()
	for m in masks:
		layered = layered and m.layers == 2
	check(layered and not player.camera.get_cull_mask_value(2), "all %d head mask meshes are culled from the FPP lens" % masks.size())
	# Hitstop makes any single instant unreliable, so watch each whole swing.
	for swing in ["fpp_punch", "fpp_punch_cross"]:
		combat.trigger_tap_attack()
		var started: int = Time.get_ticks_msec()
		var seen: int = 0
		var captured: bool = false
		while Time.get_ticks_msec() - started < 400:
			await process_frame
			if framed(hand_points(false)) >= 1:
				seen += 1
				if not captured and Time.get_ticks_msec() - started >= 80:
					captured = true
					await shot(swing)
		check(seen >= 3 and captured, "%s: a hand is framed during the swing (%d frames)" % [swing, seen])
		await wait(0.15)
	# Punch recovery plus the blend back to guard outlasts the swing loop above.
	await wait(0.35)
	await check_lens_clear("guard after punches")
	await _lens_sweep()

	stage(4.0, true)
	await wait(0.8)
	key(KEY_Q, true)
	key(KEY_E, true)
	await wait(0.9)
	check(combat.is_spell_weaving(), "dual cast is charging")
	var cast_hands: int = framed(hand_points())
	check(cast_hands >= 2, "dual cast frames both hands (%d)" % cast_hands)
	await shot("fpp_dual_cast")
	await check_lens_clear("dual cast")
	key(KEY_Q, false)
	key(KEY_E, false)
	await wait(0.8)
	player.active_skeleton.skeleton_updated.disconnect(_record_hands)
	player.data_store.tuning["cam_view_lock"] = 1
	await wait(0.4)

# --- 3. Free roam soak -------------------------------------------------------
func _scenario_roam() -> void:
	print("[3] free roam + pillar soak")
	stage(6.0, false)
	player.set_free_roam(true)
	await wait(0.4)
	var travelled: float = 0.0
	var last: Vector3 = player.global_position
	var finite: bool = true
	var pitch_lo: float = INF
	var pitch_hi: float = -INF
	var peak_y: float = player.global_position.y
	var moves: Array[String] = ["move_forward", "move_right", "move_back", "move_left"]
	combat._update_dot_positions()
	var pad: Vector2 = combat.left_dot_pos
	var look: Vector2 = root.get_visible_rect().size * Vector2(0.62, 0.22)
	for i in range(120):
		if i < 60:
			if i % 15 == 0:
				for m in moves:
					Input.action_release(m)
				@warning_ignore("integer_division")
				Input.action_press(moves[i / 15])
			if i == 10:
				key(KEY_SPACE, true)
				key(KEY_SPACE, false)
			if i == 40:
				key(KEY_SHIFT, true)
				key(KEY_SHIFT, false)
		else:
			if i == 60:
				for m in moves:
					Input.action_release(m)
				touch(1, pad, true)
				touch(2, look, true)
			# Slow analog circle: inside the flick ring, so it steers.
			var stick: Vector2 = Vector2.from_angle((i - 60) * TAU / 60.0) * 55.0
			drag(1, pad + stick, Vector2.ZERO)
			# Violent vertical look drags, both ways.
			drag(2, look, Vector2(14.0, 220.0 if i < 90 else -220.0))
			if i == 80:
				player.request_jump()
			if i == 100:
				player.trigger_dash(Vector3(1.0, 0.0, 0.0))
		await physics_frame
		await process_frame
		var now: Vector3 = player.global_position
		finite = finite and now.is_finite() and player.camera.global_position.is_finite()
		travelled += Vector2(now.x - last.x, now.z - last.z).length()
		last = now
		peak_y = maxf(peak_y, now.y)
		pitch_lo = minf(pitch_lo, player.get_camera_pitch_deg())
		pitch_hi = maxf(pitch_hi, player.get_camera_pitch_deg())
		if i == 75:
			await shot("tpp_roam")
	touch(1, pad, false)
	touch(2, look, false)
	check(finite, "player and camera positions stay finite")
	check(travelled > 8.0, "keys + stick cover real ground (%.1f m)" % travelled)
	check(peak_y > 2.0, "jump leaves the floor (peak y %.2f)" % peak_y)
	check(pitch_lo >= -12.001 and pitch_hi <= 42.001, "pitch stayed in -12..+42 (%.1f .. %.1f)" % [pitch_lo, pitch_hi])

	# Walk straight into a pillar.
	stage(14.0, false)
	player.global_position = Vector3(12.0, 1.6, 10.0)
	player.dash_vfx.spawn_arena_block("GOTHIC_PILLAR", Vector3(12.0, 0.0, 4.0), 0.0, false)
	await wait(0.5)
	Input.action_press("move_forward")
	var closest: float = INF
	for i in range(90):
		await physics_frame
		closest = minf(closest, Vector2(player.global_position.x - 12.0, player.global_position.z - 4.0).length())
	Input.action_release("move_forward")
	check(closest < 3.0, "the walk reaches the pillar (%.2f m)" % closest)
	check(closest > 0.8, "... and the pillar blocks it (%.2f m)" % closest)
	await shot("pillar")
	player.set_free_roam(false)

# --- 3b. Threat markers ------------------------------------------------------
func _scenario_threats() -> void:
	print("[3b] hybrid threat markers")
	var rival := stage(6.0, false)
	player.global_position = Vector3(0.0, 1.6, 6.0)
	player.data_store.tuning["camera_mode"] = 2
	var offsets: Array[Vector3] = [Vector3(10.0, 0.0, 0.0), Vector3(-10.0, 0.0, 0.0), Vector3(0.0, 0.0, 10.0)]
	var clones: Array[Node3D] = []
	var enemies: Array[Node3D] = [rival]
	for i in range(2):
		var clone := rival.duplicate() as Node3D
		rival.get_parent().add_child(clone)
		combat.target_stats[clone] = (combat.target_stats[rival] as Dictionary).duplicate(true)
		clones.append(clone)
		enemies.append(clone)
	await wait(0.6)
	for i in range(3):
		enemies[i].global_position = Vector3(player.global_position.x, enemies[i].global_position.y, player.global_position.z) + offsets[i]
		combat.target_stats[enemies[i]]["ai_state"] = combat.AIState.TELEGRAPH
		combat.target_stats[enemies[i]]["state_timer"] = 5.0
	await wait(0.15)
	var sectors: Array[String] = []
	for marker in studio.compute_threat_markers():
		sectors.append(str(marker["sector"]))
	sectors.sort()
	check(sectors == ["behind", "left", "right"], "left, right and behind are all marked %s" % str(sectors))
	check(not player.fpp_view_active, "HYBRID stays third person against a crowd")
	await shot("threat_chevrons")
	for c in clones:
		combat.target_stats.erase(c)
		c.queue_free()
	player.data_store.tuning["cam_view_lock"] = 1

# --- 4. Trailer mode + result card -------------------------------------------
func _scenario_trailer_and_result() -> void:
	print("[4] trailer mode + pause / victory")
	var rival := stage(3.0, true)
	await wait(0.6)
	await shot("normal_hud")
	key(KEY_H, true)
	key(KEY_H, false)
	player.data_store.tuning["ink_cut_duration_ms"] = 1200.0
	heavy_parry(rival)
	await wait(0.12)
	await shot("trailer_mode")
	var drawn: Array = studio.drawn_hud_layers.keys()
	for layer in ["health_bars", "nameplates", "gate_prompt", "minimap", "touch_controls"]:
		check(not drawn.has(layer), "trailer mode does not draw %s" % layer)
	check(not studio.telemetry.visible and is_equal_approx(studio.btn_menu.modulate.a, 0.0), "trailer mode hides telemetry and [ MENU ]")
	combat.abort_ink_cut("pause")
	key(KEY_H, true)
	key(KEY_H, false)
	player.data_store.tuning["ink_cut_duration_ms"] = 720.0

	stage(3.0, true)
	await wait(0.3)
	studio.fp_mod.call("toggle_p5_pause")
	await wait(0.4)
	await shot("pause_menu")
	check(studio.drawn_hud_layers.is_empty(), "no HUD layer draws under the pause menu %s" % str(studio.drawn_hud_layers.keys()))
	combat.result_state = "VICTORY"
	await wait(0.5)
	check(not bool(studio.fp_mod.get("p5_pause_active")) and not paused, "VICTORY closes Pause")
	check(studio.result_overlay.visible, "the result card is up")
	await shot("pause_victory")
	check(not studio.drawn_hud_layers.has("touch_controls"), "touch controls clear away for the result card")
	combat.reset_duel()
	await wait(0.3)

# --- 6. Spin regressions -----------------------------------------------------
# Largest single-frame lens swing, in degrees, over `frames` rendered frames.
func worst_swing(frames: int, each: Callable) -> float:
	var worst: float = 0.0
	for i in range(frames):
		var before: float = player.camera_pivot.rotation.y
		each.call(i)
		await process_frame
		worst = maxf(worst, absf(rad_to_deg(angle_difference(before, player.camera_pivot.rotation.y))))
	return worst

func _scenario_spin() -> void:
	print("[6] camera spin regressions")
	stage(6.0, false)
	player.cam_rot_y = 160.0
	await wait(0.8)
	var view: Vector2 = root.get_visible_rect().size
	var pad := Vector2(view.x * 0.62, view.y * 0.30)
	touch(3, pad, true)
	check(player.right_look_touch_id == 3, "a right-half finger owns camera look")
	var start_yaw: float = player.cam_rot_y
	var swing: float = await worst_swing(60, func(_i: int): drag(3, pad, Vector2(-4.0, 0.0)))
	var travelled: float = rad_to_deg(angle_difference(deg_to_rad(start_yaw), deg_to_rad(player.cam_rot_y)))
	check(travelled > 20.0 and player.cam_rot_y < 0.0, "the drag crosses +180 into negative yaw (%.1f deg)" % travelled)
	check(swing < 45.0, "... with no snap spin (worst frame %.1f deg)" % swing)
	var held: float = player.cam_rot_y
	for i in range(10):
		emulated_motion(pad + Vector2(i * 30.0, 0.0))
		var ev := InputEventScreenDrag.new()
		ev.device = InputEvent.DEVICE_ID_EMULATION
		ev.index = 3
		ev.position = to_window(pad)
		ev.relative = Vector2(60.0, 0.0)
		send(ev)
		await process_frame
	check(is_equal_approx(player.cam_rot_y, held), "emulated mouse motion is ignored during a camera drag")
	touch(3, pad, false)
	check(player.right_look_touch_id == -1, "lifting the finger frees the pointer")

	# Circle the locked rival through the seam, then pass right over its head.
	var rival := stage(5.0, true)
	await wait(0.8)
	swing = await worst_swing(90, func(i: int):
		var a: float = TAU * float(i) / 90.0
		player.global_position = rival.global_position + Vector3(sin(a) * 5.0, 0.6, cos(a) * 5.0)
		player.velocity = Vector3.ZERO)
	check(swing < 45.0, "a full lock-on orbit never snaps (worst frame %.1f deg)" % swing)
	player.global_position = rival.global_position + Vector3(0.0, 0.6, 5.0)
	await wait(0.8)
	swing = await worst_swing(30, func(i: int):
		player.global_position = rival.global_position + Vector3(0.02 * (1 if i % 2 == 0 else -1), 3.5, 0.02)
		player.velocity = Vector3.ZERO)
	check(swing < 5.0, "hovering over the rival does not whirl the view (worst frame %.1f deg)" % swing)

# --- 7. Twin moons, live tuner, Aura Flex ------------------------------------
func _scenario_moons_tuner_aura() -> void:
	print("[7] twin moons, live tuner, aura flex")
	studio.travel_to_region(0)
	# A fresh pivot puts the orbit back at its opening angle for the framing shot.
	studio.story_mgr.moon_pivot.free()
	studio.story_mgr.ensure_twin_moons(scene_node)
	var rival := stage(7.0, false)
	player.cam_rot_x = 9.0
	await wait(1.2)
	var view: Vector2 = root.get_visible_rect().size
	await shot("twin_moons")
	var img: Image = Image.load_from_file("%s/twin_moons.png" % OUT_DIR)
	for moon_name in ["Shukla", "Krishna"]:
		var moon := studio.story_mgr.moon_pivot.get_node(moon_name) as Node3D
		var on_screen: Vector2 = player.camera.unproject_position(moon.global_position)
		var on_view: bool = not player.camera.is_position_behind(moon.global_position) and Rect2(Vector2.ZERO, view).has_point(on_screen)
		check(on_view, "%s is framed by the opening view %s" % [moon_name, on_screen])
		if on_view:
			# Read the pixel back: in frame is not the same as unobstructed.
			var px: Vector2i = Vector2i(on_screen / view * Vector2(img.get_size()))
			var lum: float = img.get_pixelv(px).get_luminance()
			var reads: bool = lum > 0.7 if moon_name == "Shukla" else lum < 0.15
			check(reads, "%s disc is visible at its centre (luminance %.2f)" % [moon_name, lum])

	player.cam_rot_x = -16.0
	key(KEY_T, true)
	key(KEY_T, false)
	await wait(0.5)
	check(studio.tuner_panel.visible, "T opens the live tuner")
	var rail: Rect2 = studio.tuner_panel.get_rect()
	check(Rect2(Vector2.ZERO, view).encloses(rail), "the rail is fully on screen %s in %s" % [rail, view])
	for other in [studio._mobile_atk_rect(), studio._mobile_jump_rect(), studio._mobile_lock_rect(), studio.btn_menu.get_rect()]:
		check(not rail.intersects(other), "the rail clears the control at %s" % other)
	check(paused, "the duel stands still while the rail is open (tuner_pauses_combat)")
	await shot("live_tuner")
	key(KEY_T, true)
	key(KEY_T, false)
	await wait(0.3)
	check(not get_root().get_tree().paused, "closing the rail resumes the duel")

	rival = stage(4.0, true)
	await wait(0.8)
	var s: Dictionary = combat.target_stats[rival]
	s["ai_state"] = combat.AIState.STAGGERED
	s["state_timer"] = 5.0
	player.mana = 30.0
	key(KEY_U, true)
	key(KEY_U, false)
	await wait(0.35)
	check(player.aura_pose_active and player.mana >= 50.0, "U on a staggered rival plays the Invitation")
	# The Halo and the aura arm IK belong to the procedural hero; a VRM fighter just plays the pose.
	check(not (player.active_model_path == player.HERO_MODEL_PATH or player.active_model_path == player.DEMO_MODEL_PATH) or (player.aura_ik != null and player.aura_ik.influence > 0.9 and player.halo_tilt != null), "hand extends and the Halo tilts (procedural hero)")
	await shot("aura_flex")
	await wait(0.8)
	check(not player.aura_pose_active, "the pose ends on its own")

# --- 5. Audio ----------------------------------------------------------------
func capture_peak(cap: AudioEffectCapture, seconds: float) -> float:
	cap.clear_buffer()
	var peak: float = 0.0
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
		for fr in cap.get_buffer(cap.get_frames_available()):
			peak = maxf(peak, maxf(absf(fr.x), absf(fr.y)))
	return peak

func _scenario_audio() -> void:
	print("[5] audio PCM audit (driver: %s)" % AudioServer.get_driver_name())
	var fx = player.dash_vfx
	for cue in NEW_CUES:
		var frames: PackedVector2Array = fx._synth_frames_for(cue)
		var peak: float = 0.0
		var sum_sq: float = 0.0
		var clipped: int = 0
		var finite: bool = true
		for fr in frames:
			finite = finite and is_finite(fr.x) and is_finite(fr.y)
			peak = maxf(peak, absf(fr.x))
			sum_sq += fr.x * fr.x
			if absf(fr.x) >= 0.99:
				clipped += 1
		print("       %-15s peak %.3f  rms %.3f  clipped %d / %d" % [cue, peak, sqrt(sum_sq / maxi(1, frames.size())), clipped, frames.size()])
		check(finite, "%s has no NaN / Inf samples" % cue)
		check(peak >= 0.35 and peak <= 0.95 and clipped == 0, "%s peaks in 0.35..0.95 (%.3f)" % [cue, peak])

	# Every recorded cue reaches the output, at 15 fps too, and the loudest pile-up stays under the ceiling.
	var cap := AudioEffectCapture.new()
	AudioServer.add_bus_effect(0, cap)
	Engine.max_fps = 15
	await wait(0.6)
	var quiet := PackedStringArray()
	var heard: String = ""
	for cue in fx.SoundBank.CUES:
		fx.play_sfx(cue)
		var level: float = await capture_peak(cap, 0.35)
		heard += " %s %.2f" % [cue, level]
		if level < 0.03 or level > 0.95:
			quiet.append(cue)
	check(quiet.is_empty(), "every recorded cue sounds at 15 fps (peaks:%s) %s" % [heard, ", ".join(quiet)])
	await wait(0.6)
	for cue in ["punch_heavy", "ko", "shatter", "parry", "deflect_clang", "dual_cast_fire"]:
		fx.play_sfx(cue)
	var pile: float = await capture_peak(cap, 0.6)
	check(pile > 0.3 and pile <= 0.96, "six cues at once stay under the ceiling (%.3f)" % pile)
	Engine.max_fps = 0
	await wait(1.2)
	fx.play_sfx("punch_heavy")
	var normal: float = await capture_peak(cap, 0.3)
	check(normal > 0.05, "the output bus carries a punch (%.3f)" % normal)
	await wait(0.5)
	player.data_store.tuning["ink_cut_duration_ms"] = 1200.0
	stage(3.0, true)
	combat._ink_cooldown_ms = 0.0
	combat.start_ink_cut()
	await wait(0.5)
	fx.play_sfx("punch_heavy")
	var ducked: float = await capture_peak(cap, 0.35)
	check(combat.is_ink_cut_active() and ducked < 0.0001, "Ink Cut window outputs silence after the clang (%.5f)" % ducked)
	var crack: float = await capture_peak(cap, 0.8)
	check(not fx.ink_duck_active and crack > 0.05, "sound returns with the crack (%.3f)" % crack)
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	player.data_store.tuning["ink_cut_duration_ms"] = 720.0

func _finish() -> void:
	Engine.time_scale = 1.0
	scene_node.queue_free()
	await wait(0.5)
	if had_profile:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	for hit in trap.hits:
		print("  ENGINE " + hit)
	if failures.is_empty() and trap.hits.is_empty():
		print("PLAYTEST_PASS")
		quit(0)
	else:
		print("PLAYTEST_FAIL: %d assertion(s), %d engine error(s)/warning(s)" % [failures.size(), trap.hits.size()])
		quit(1)
