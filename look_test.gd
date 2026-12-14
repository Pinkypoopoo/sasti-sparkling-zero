extends SceneTree

# Block B gate: every region and fighter has a valid look, edits are live and
# round-trip, the arena and fighters share materials, painted shadows bake, and
# no effect covers more than 35% of the screen in a scripted fight.
#   godot --headless --fixed-fps 60 --path . -s res://look_test.gd

const LookLibrary := preload("res://look_library.gd")
const LookFx := preload("res://look_fx.gd")
const COVER_LIMIT: float = 0.35

var scene_node: Node = null
var player: CharacterBody3D = null
var studio: Control = null
var combat: Node = null
var failures: Array[String] = []
var _profile := PackedByteArray()
var _had_profile: bool = false

func _initialize() -> void:
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _main() -> void:
	await _frames(30)
	player = scene_node.get_node("Player")
	studio = scene_node.get_node("DevStudio")
	combat = scene_node.get_node("CombatManager")
	_check_data()
	await _check_regions()
	await _check_editor()
	await _check_materials()
	await _check_fight()
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_profile)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("LOOK_TEST_PASS" if failures.is_empty() else "LOOK_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)

func _check_data() -> void:
	for slot in LookLibrary.SLOTS:
		var name: String = LookLibrary.assigned(slot)
		var look: Dictionary = LookLibrary.load_look(name)
		var bad: PackedStringArray = []
		for spec in LookLibrary.spec_for(slot):
			var key: String = spec[0]
			if not look.has(key):
				bad.append(key + " missing")
			elif is_equal_approx(float(spec[1]), float(spec[2])):
				if not Color.html_is_valid(str(look[key])):
					bad.append(key + " is not a colour")
			elif float(look[key]) < float(spec[1]) - 0.0001 or float(look[key]) > float(spec[2]) + 0.0001:
				bad.append(key + " out of range")
		check(bad.is_empty(), "%s uses a valid look '%s' %s" % [slot, name, ", ".join(bad)])

func _check_regions() -> void:
	for region in range(3):
		studio.travel_to_region(region)
		await _frames(10)
		var sky := studio.world_env.environment.sky.sky_material as ShaderMaterial
		var look: Dictionary = LookLibrary.region_look(region)
		check(sky != null and (sky.get_shader_parameter("sky_top") as Color).is_equal_approx(LookLibrary.color(look, "sky_top")), "region %d paints its sky from its look" % region)
		check(studio.arena_batch.shadow_count > 20, "region %d bakes painted shadows (%d casters)" % [region, studio.arena_batch.shadow_count])
		check(studio.arena_batch.to_sun.is_equal_approx(LookLibrary.sun_vector(look)), "region %d bakes along its own sun" % region)
	# Phase 2 shifts the colour script and a retry returns it.
	var sky_before: Color = (studio.world_env.environment.sky.sky_material as ShaderMaterial).get_shader_parameter("sky_horizon")
	var duel: Dictionary = combat.target_stats[combat.primary_rival()]
	duel["boss_phase"] = 2
	combat.boss_phase = 2
	await _frames(100)
	var sky_after: Color = (studio.world_env.environment.sky.sky_material as ShaderMaterial).get_shader_parameter("sky_horizon")
	check(not sky_after.is_equal_approx(sky_before), "boss phase 2 shifts the sky")
	duel["boss_phase"] = 1
	combat.boss_phase = 1
	await _frames(100)
	check(((studio.world_env.environment.sky.sky_material as ShaderMaterial).get_shader_parameter("sky_horizon") as Color).is_equal_approx(sky_before), "phase 1 returns the region colours")

func _check_editor() -> void:
	studio.travel_to_region(0)
	await _frames(10)
	var editor: Control = studio.look_editor
	check(editor != null and editor.get_parent() != null, "the look editor sits in Tab 5")
	editor.slot = "region_0"
	editor.refresh()
	var verts_before: PackedVector3Array = studio.arena_batch.batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	editor.current()["sun_azimuth"] = -120.0
	studio.look_director.apply()
	studio.look_director.rebake()
	# The bake lands on the next frame.
	await _frames(2)
	var verts_after: PackedVector3Array = studio.arena_batch.batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(verts_after != verts_before, "changing the sun angle re-bakes the painted shadows")
	var copy: String = LookLibrary.duplicate_look(editor.current_name(), "gate copy")
	check(copy == "gate_copy" and LookLibrary.names().has(copy), "DUPLICATE makes a new look file")
	LookLibrary.load_look(copy)["sky_top"] = "#123456"
	LookLibrary.save(copy, LookLibrary.load_look(copy))
	LookLibrary.assign("region_0", copy)
	LookLibrary._cache.clear()
	LookLibrary._assign.clear()
	check(LookLibrary.assigned("region_0") == copy and str(LookLibrary.region_look(0).get("sky_top", "")) == "#123456", "SAVE and the region assignment survive a reload")
	LookLibrary.assign("region_0", "ink_cathedral")
	studio.look_director.apply()
	# A Tab 8 lighting slider edits the same active look.
	player.data_store.tuning["npr_rim_width"] = 0.31
	studio.look_director.pull_tuning()
	check(is_equal_approx(float(studio.look_director.look()["npr_rim_width"]), 0.31), "a Tab 8 lighting slider writes into the active look")

func _check_materials() -> void:
	studio.travel_to_region(0)
	await _frames(10)
	var batch: MeshInstance3D = studio.arena_batch.batch
	var strays: int = 0
	for source in studio.arena_batch._sources:
		if source.layers != 0:
			strays += 1
	check(batch.material_override != null and strays == 0, "the whole arena draws through one shared material")
	var materials: Dictionary = {}
	var meshes: int = 0
	for node in player.custom_model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		meshes += 1
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			if mat != null:
				materials[mat] = true
	check(materials.size() <= 4, "the fighter shares materials (%d for %d meshes)" % [materials.size(), meshes])

func _check_fight() -> void:
	var cam: Camera3D = player.camera
	var guard: Node = studio.look_director.fx_guard
	var cap: float = player.data_store.tuning_get("fx_max_screen", 0.3)
	check(cap <= COVER_LIMIT and guard.watched.size() > 10, "effects are under the coverage cap (%d watched)" % guard.watched.size())
	var worst: float = 0.0
	var shown: int = 0
	for tick in range(300):
		if tick % 40 == 0:
			player.mana = player.max_mana
			combat._spawn_spell_projectile(Color(0.5, 0.2, 0.9), 6.0, 1.0, 1.0)
			player.dash_vfx.spawn_cel_smoke(player.global_position + Vector3(0.0, 1.0, 0.0), 6, Vector3.UP, 1.5)
		if tick % 100 == 10:
			studio.fp_mod.trigger_flame_explosion(player.global_position)
		await process_frame
		# Let the guard (which runs last) finish, then measure what would be drawn.
		if tick % 3 == 2:
			# Headless never draws, so run the pre-draw pass by hand.
			guard.apply()
			for mesh in guard.watched:
				if is_instance_valid(mesh) and mesh.is_visible_in_tree():
					shown += 1
					worst = maxf(worst, LookFx.coverage(cam, mesh))
	check(shown > 50, "the scripted fight put effects on screen (%d samples)" % shown)
	check(worst <= COVER_LIMIT, "no effect covered more than 35%% of the screen (worst %.0f%%)" % (worst * 100.0))
	# A shot fired into the lens is pulled back under the cap.
	var shot: MeshInstance3D = combat.projectiles[0]["mesh"]
	combat.projectiles[0]["timer"] = 0.0
	shot.global_position = cam.global_position - cam.global_basis.z * 1.0
	shot.scale = Vector3.ONE * 3.0
	shot.visible = true
	await _frames(20)
	# Nothing is drawn headless, so the per-draw hook is called by hand here.
	check(RenderingServer.frame_pre_draw.is_connected(guard.apply), "the coverage guard runs before every drawn frame")
	guard.apply()
	check(LookFx.coverage(cam, shot) <= COVER_LIMIT, "an oversized shot at the lens is shrunk (%.0f%%)" % (LookFx.coverage(cam, shot) * 100.0))
