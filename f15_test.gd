extends SceneTree

# F1.5 gate: shared cel arena + one static batch, ring rules, Player/Dev HUD,
# combat framing, shader warm-up and the draw-call breakdown.
#   godot --headless --path . -s res://f15_test.gd

const ArenaCel := preload("res://arena_cel.gd")
const PerfHud := preload("res://perf_hud.gd")

class ErrorTrap extends Logger:
	var hits: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		# The headless dummy renderer has no material storage to query.
		if not function.begins_with("material_get_instance_shader_parameters"):
			hits.append("%s:%d %s() %s %s" % [file, line, function, code, rationale])

var scene_node: Node = null
var player: Node3D = null
var studio: Control = null
var combat: Node = null
var failures: Array[String] = []
var trap := ErrorTrap.new()
var _profile := PackedByteArray()
var _had_profile: bool = false

func _initialize() -> void:
	OS.add_logger(trap)
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	root.size = Vector2i(1280, 720)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func frames(n: int) -> void:
	for i in range(n):
		await process_frame

func wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func _main() -> void:
	await wait(1.0)
	player = scene_node.get_node("Player")
	studio = scene_node.get_node("DevStudio")
	combat = scene_node.get_node("CombatManager")
	combat.ai_mode = combat.AIMode.STATIC_BAG
	await _check_arena()
	await _check_rings()
	await _check_framing()
	_check_tiers()
	_check_hud()
	await _check_warmup()
	_finish()

func _check_arena() -> void:
	var arena: Node = studio.arena_batch
	for region in [0, 1, 2]:
		studio.travel_to_region(region)
		await frames(4)
		var shared: ShaderMaterial = ArenaCel.material(region)
		check(arena.batch.material_override == shared and shared.next_pass != null, "region %d: the batch uses the one shared cel material with an ink outline" % region)
		var own := true
		for child in studio.story_mgr.landmark_root.get_children():
			own = own and (child as MeshInstance3D).material_override == shared and (child as MeshInstance3D).layers == 0
		check(own, "region %d: every landmark shares it and is drawn only by the batch" % region)
		check(arena.source_count > 20 and arena.batch.mesh.get_surface_count() == 1, "region %d: %d static meshes draw as one surface" % [region, arena.source_count])
		var hud_scene: Dictionary = studio.perf_hud.scene_breakdown()
		check(int(hud_scene["invisible_alpha"]) == 0, "region %d: no fully transparent mesh is left visible" % region)
	var vfx: Node = player.dash_vfx
	vfx.reset_destructibles()
	await frames(3)
	var before: int = arena.source_count
	var rebuilt: int = arena.rebuild_count
	var walked: int = arena.walk_count
	await frames(5)
	check(arena.rebuild_count == rebuilt and arena.walk_count == walked, "an unchanged arena is neither re-read nor re-merged")
	var baked: int = arena.bake_count
	var breakable: int = 0
	for entry in vfx.destructible_pillars:
		if not (entry["upper"] as Node3D).find_children("*", "MeshInstance3D", true, false).is_empty():
			breakable += 1
		(entry["upper"] as Node3D).visible = false
	await frames(3)
	var smashed: int = arena.hidden_pieces()
	check(smashed == breakable and smashed > 0, "smashed blocks are hidden by the shader (%d pieces)" % smashed)
	check(arena.bake_count == baked and arena.rebuild_count == rebuilt and arena.source_count == before, "smashing every block never re-bakes the arena")
	vfx.reset_destructibles()
	await frames(3)
	check(arena.hidden_pieces() == 0, "a reset shows every block again")

func _check_rings() -> void:
	var vfx: Node = player.dash_vfx
	# The HUD rewrites ring_reserved on every draw, racing the values set here.
	studio.visible = false
	player.data_store.tuning["fx_sparkle"] = 1.0 # the small ones too; fewer effects draws only the strong rings (sprite-lab)
	vfx.ring_reserved = 0
	for i in range(6):
		vfx.spawn_step_sigil(player.global_position + Vector3(6.0 + i, 0.5, 0.0), Color.RED, 4.5)
	check(vfx.active_sigil_count() <= 2, "never more than two rings")
	vfx.ring_reserved = 1
	vfx.spawn_step_sigil(player.global_position + Vector3(9.0, 0.5, 0.0), Color.RED, 1.0)
	check(vfx.active_sigil_count() <= 1, "the telegraph ring takes one of the two places")
	vfx.ring_reserved = 0
	await wait(0.6)
	vfx.spawn_step_sigil(player.global_position + Vector3(6.0, 0.5, 0.0), Color.RED, 1.0)
	vfx.spawn_step_sigil(player.global_position + Vector3(8.0, 0.5, 0.0), Color.RED, 1.0)
	vfx.ring_reserved = 1
	await frames(8)
	check(vfx.active_sigil_count() <= 1, "a telegraph that starts later still trims to two rings")
	vfx.ring_reserved = 0
	studio.visible = true
	vfx.ring_reserved = 0
	await wait(0.6)
	var slot: int = vfx.sigil_idx
	vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 0.5, 0.0), Color.RED, 1.0)
	check(vfx.sigil_mats[slot].albedo_color.a < 0.25 and vfx.sigil_mats[slot].next_pass != null, "the player's own ring is dimmed and ink bordered")

func _screen_fraction() -> float:
	var cam: Camera3D = player.camera
	var head := cam.unproject_position(player.global_position + Vector3(0.0, 0.95, 0.0))
	var feet := cam.unproject_position(player.global_position - Vector3(0.0, 0.95, 0.0))
	return (feet.y - head.y) / root.get_visible_rect().size.y

func _check_framing() -> void:
	studio.travel_to_region(0)
	combat.reset_duel()
	await wait(2.0)
	var frac: float = _screen_fraction()
	frac *= 1.8 / 1.9 # the measure is a pole of 1.9 m, a fighter stands 1.8 m tall
	check(frac >= 0.55 and frac <= 0.66, "the fighter fills %.0f%% of screen height in normal combat (user, 2026-12-26: 55-65%%)" % (frac * 100.0))
	var rival: Node3D = combat.primary_rival()
	player.is_locked_on = true
	player.lock_target = rival
	await wait(1.5)
	var cam: Camera3D = player.camera
	var rect: Rect2 = root.get_visible_rect()
	check(rect.has_point(cam.unproject_position(player.global_position)) and rect.has_point(cam.unproject_position(rival.global_position)), "lock-on frames both fighters")
	var near: float = player.spring_arm.spring_length
	player.cam_big_spell_timer = 1.5
	await wait(1.0)
	check(player.spring_arm.spring_length > near * 1.1, "a big spell pulls the camera out (C1: 1.15 x, the fighter stays above 25% of the screen)")
	await wait(2.0)
	player.is_locked_on = false

func _check_tiers() -> void:
	var clean := true
	for tier in range(4):
		clean = clean and not bool(player.data_store.tier_profile(tier)["shadow"])
	check(clean, "no tier renders a sun shadow pass")

func _check_hud() -> void:
	check(not player.data_store.tuning_bool("hud_dev", true), "the Player HUD is the default")
	check(CombatData.TUNING_BOOLS.has("hud_dev"), "Dev HUD is a Tab 8 toggle")
	for key in ["cam_tpp_dist", "cam_tpp_height", "cam_tpp_fov", "cam_air_pullout", "cam_lock_spread"]:
		check(CombatData.TUNING_SPEC.has(key), "Tab 8 has a %s slider" % key)

func _check_warmup() -> void:
	var warm: Control = studio.shader_warmup
	check(warm.warmed_total > 0, "loading a region rendered %d warm-up proxies" % warm.warmed_total)
	await frames(10)
	check(not warm.active() and warm.proxy_count() == 0, "the warm-up curtain lifts and frees its proxies")
	var total: int = warm.warmed_total
	warm.request()
	await frames(10)
	check(warm.warmed_total == total, "nothing is warmed twice")
	# Another picture format needs its own pipelines: everything is warmed again, once.
	var vp: Viewport = root.get_viewport()
	var msaa: Viewport.MSAA = vp.msaa_3d
	vp.msaa_3d = Viewport.MSAA_4X if msaa != Viewport.MSAA_4X else Viewport.MSAA_DISABLED
	warm.request()
	await wait(0.3)
	check(warm.warmed_total > total + 20, "a changed picture format is warmed again (%d more)" % (warm.warmed_total - total))
	vp.msaa_3d = msaa
	warm.request()
	await wait(0.3)
	var pool := MultiMesh.new()
	pool.use_custom_data = true
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.mesh = QuadMesh.new()
	pool.instance_count = 8
	var one: MultiMesh = warm._one_instance(pool)
	check(one.instance_count == 1 and one.use_custom_data and one.get_instance_transform(0).basis.get_scale().x > 0.9, "a pool at rest is warmed with one real instance")
	check(PerfHud.top_sources({"a": 1, "b": 5, "c": 3}, 2) == [["b", 5], ["c", 3]], "top draw sources rank by draws")

func _finish() -> void:
	scene_node.queue_free()
	await wait(0.3)
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_profile)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	for hit in trap.hits:
		print("  ENGINE " + hit)
	if failures.is_empty() and trap.hits.is_empty():
		print("F15_TEST_PASS")
		quit(0)
	else:
		print("F15_TEST_FAIL: %d assertion(s), %d engine error(s)/warning(s)" % [failures.size(), trap.hits.size()])
		quit(1)
