extends SceneTree

# Block B gate: every region and fighter has a valid look, edits are live and
# round-trip, the arena and fighters share materials, painted shadows bake, and
# no effect covers more than 35% of the screen in a scripted fight.
#   godot --headless --fixed-fps 60 --path . -s res://look_test.gd

const LookLibrary := preload("res://look_library.gd")
const ArenaCel := preload("res://arena_cel.gd")
const LookFx := preload("res://look_fx.gd")
const COVER_LIMIT: float = 0.35

var scene_node: Node = null
var player: CharacterBody3D = null
var studio: Control = null
var combat: Node = null
var failures: Array[String] = []
# The save and its backup: with the save gone the game reads the backup, and this test's own last one has Ink v2 on.
var _saves: Dictionary = {CombatData.SAVE_PATH: null, CombatData.SAVE_PATH + ".bak": null}

func _initialize() -> void:
	for path in _saves:
		if FileAccess.file_exists(path):
			_saves[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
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
	await _check_a5_world()
	await _check_ink_sketch()
	await _check_c1_floor()
	await _check_ink_comic()
	await _check_ink_v2()
	await _check_fight()
	for path in _saves:
		if _saves[path] != null:
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(_saves[path])
			file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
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

# A5 gate (environment layers): pooled mote + debris MultiMeshes, the painted sky and the arena palette uniforms.
func _check_a5_world() -> void:
	var A5Fx = preload("res://a5_fx.gd")
	var fx: Node = studio.look_director.a5_fx
	check(fx != null and is_instance_valid(fx), "the A5 environment layer exists under the arena")
	if fx == null:
		return
	var layers: int = 0
	for n in fx.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		layers += 1
		check(mmi.multimesh.instance_count <= 200 and mmi.material_override is ShaderMaterial, "%s is one pooled MultiMesh with its own material (%d instances)" % [mmi.name, mmi.multimesh.instance_count])
	check(layers == 3, "three pooled layers: motes, foreground debris and the aura flame cards")
	check(not fx.get_node("A5Aura").visible and fx.aura_power < 0.01, "the aura is hidden when nobody is charging")
	await _frames(20)
	var ds: Object = player.data_store
	var motes: MultiMeshInstance3D = fx.get_node("A5Motes")
	var want: int = A5Fx.mote_count(ds.tuning_get("a5_motes", 0.8), ds.tuning_get("a5_mote_count", 110.0), int(ds.quality_tier_index()))
	check(motes.multimesh.visible_instance_count == want and want > 0, "the mote count follows the sliders and the quality tier (%d)" % want)
	check(A5Fx.mote_count(1.0, 160.0, 0) < A5Fx.mote_count(1.0, 160.0, 2) and A5Fx.mote_count(0.0, 160.0, 2) == 0, "LOW draws fewer motes than HIGH, density 0 draws none")
	check(A5Fx.debris_count(1.0, 0) < A5Fx.debris_count(1.0, 3) and A5Fx.debris_count(0.0, 3) == 0, "LOW draws fewer debris chunks, density 0 draws none")
	ds.tuning["fx_lens_clear_m"] = 1.7
	await create_timer(0.4).timeout
	for layer in ["A5Motes", "A5Debris"]:
		var mat: ShaderMaterial = fx.get_node(layer).material_override
		check(is_equal_approx(float(mat.get_shader_parameter("lens_clear")), 1.7) and mat.shader.code.contains("* lens"), "%s keep off the lens (fx_lens_clear_m)" % layer)
	ds.tuning.erase("fx_lens_clear_m")
	var sky: ShaderMaterial = studio.look_director.sky_material
	check(sky != null and float(sky.get_shader_parameter("a5_paint")) > 0.0, "the painted sky (ridge, stars) is on")
	var painted: String = sky.shader.code.get_slice("void sky()", 1)
	check(not painted.contains("moon") and not painted.contains("step(0.998") and not painted.contains("step(0.997"), "the sky shader draws no disc and no ring of its own")
	check(studio.story_mgr.moon_pivot != null and studio.story_mgr.moon_pivot.get_child_count() == 2, "exactly two moons stand in the sky")
	var world: Vector4 = ArenaCel.material(0).get_shader_parameter("a5_world")
	check(world.x > 0.0 and world.z > 0.0, "the arena palette uniforms (desaturate %.2f, flat shadow %.2f) reach the arena material" % [world.x, world.z])
	for key in ["a5_motes", "a5_mote_count", "a5_mote_glow", "a5_wind", "a5_debris", "a5_sky_paint", "a5_world_desat", "a5_flat_shadow"]:
		check(CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key) and studio.tuning_section_of(key) == 2, "slider %s is registered, section VISUALS" % key)

# Ink sketch experiment gate: off by default (zero uniforms), on = boiling uneven outline that holds during A4 held drawings,
# arena paper grain + sketch lines + muted palette; sliders registered in VISUALS.
# get_shader_parameter returns null for a never-set uniform: read it as a zero vector.
func _v4(mat: ShaderMaterial, key: String) -> Vector4:
	var v: Variant = mat.get_shader_parameter(key)
	return v if v is Vector4 else Vector4.ZERO

func _check_ink_sketch() -> void:
	var ds: Object = player.data_store
	check(CombatData.TUNING_BOOLS.has("ink_sketch") and CombatData.TUNING_DEFAULTS.get("ink_sketch", true) == false, "the ink sketch switch exists and is off by default")
	for key in ["sketch_boil_amp", "sketch_boil_fps", "sketch_line_noise", "sketch_grain", "sketch_lines", "sketch_sat"]:
		check(CombatData.TUNING_SPEC.has(key) and CombatData.TUNING_DEFAULTS.has(key) and studio.tuning_section_of(key) == 2, "slider %s is registered, section VISUALS" % key)
	var arena: ShaderMaterial = ArenaCel.material(0)
	var base_world: Vector4 = _v4(arena, "a5_world")
	check(_v4(arena, "sketch_world") == Vector4.ZERO, "off: the arena sketch uniforms are zero")
	check(_v4(player.outline_mat, "sketch_ink") == Vector4.ZERO, "off: the outline sketch uniforms are zero")
	check(not arena.shader.code.contains("Pencil tooth"), "off: the sketch code is not even compiled into the arena shader (a uniform if still costs GPU)")
	ds.tuning["ink_sketch"] = true
	await create_timer(0.7).timeout
	check(arena.shader.code.contains("Pencil tooth"), "on: the sketch code is compiled in")
	var paper: Vector4 = _v4(arena, "sketch_world")
	check(paper.x > 0.0 and paper.y > 0.0, "on: paper grain and sketch lines reach the arena material (%.2f, %.2f)" % [paper.x, paper.y])
	check(_v4(arena, "a5_world").x >= 0.7 - 0.001, "on: the palette is muted (desaturation %.2f)" % _v4(arena, "a5_world").x)
	var ink: Vector4 = _v4(player.outline_mat, "sketch_ink")
	check(ink.x > 0.0 and ink.y > 0.0, "on: the outline gets uneven weight and boil (%.2f, %.4f)" % [ink.x, ink.y])
	var A4 = preload("res://a4_anim.gd")
	A4.freeze_until_ms = Time.get_ticks_msec() + 60000
	await create_timer(0.3).timeout
	var held: float = _v4(player.outline_mat, "sketch_ink").z
	await create_timer(0.6).timeout
	check(is_equal_approx(_v4(player.outline_mat, "sketch_ink").z, held), "the line boil stands still during a held drawing")
	A4.freeze_until_ms = 0
	await create_timer(0.8).timeout
	check(_v4(player.outline_mat, "sketch_ink").z > held, "and boils again once the hold ends")
	ds.tuning["ink_sketch"] = false
	await create_timer(0.7).timeout
	check(not arena.shader.code.contains("Pencil tooth"), "switching it off takes the sketch code out again")
	check(_v4(arena, "sketch_world") == Vector4.ZERO and _v4(player.outline_mat, "sketch_ink") == Vector4.ZERO, "switching it off restores zero uniforms")
	check(is_equal_approx(_v4(arena, "a5_world").x, base_world.x), "and the A5 palette")
	ds.tuning.erase("ink_sketch")

# Block S "Ink Comic": a preset that is off by default; its code is compiled into the fighter and arena shaders only while on.
func _check_ink_comic() -> void:
	var ds: Object = player.data_store
	check(CombatData.TUNING_BOOLS.has("ink_comic") and CombatData.TUNING_DEFAULTS.get("ink_comic", true) == false, "Ink Comic: the switch exists and is off by default")
	for key in CombatData.TUNING_SPEC:
		if str(key).begins_with("ic_"):
			check(CombatData.TUNING_DEFAULTS.has(key) and studio.tuning_section_of(key) == 2, "Ink Comic: slider %s is registered, section VISUALS" % key)
	for key in LookLibrary.INK_COMIC_DEFAULTS:
		check(LookLibrary.region_look(0).has(key), "Ink Comic: region looks carry colour %s" % key)
	var arena: ShaderMaterial = ArenaCel.material(0)
	var cel: Shader = player.anime_mat.shader
	var ink: Shader = player.outline_mat.shader
	check(not arena.shader.code.contains("ic_pillar = ") and not cel.code.contains("float ic_band") and not ink.code.contains("ic_ink_px * COLOR.g"), "Ink Comic off: none of its code is compiled into the arena, cel or ink shaders")
	ds.tuning["ink_comic"] = true
	ds.tuning["ic_outline_px"] = 3.1
	await create_timer(0.8).timeout
	check(arena.shader.code.contains("ic_pillar = ") and (arena.next_pass as ShaderMaterial).shader.code.contains("ic_ink_col.rgb"), "Ink Comic on: the arena shader and its ink hull are recompiled with it")
	check(cel.code.contains("float ic_band") and cel.code.contains("ic_band = face_lit") and cel.code.contains("ic_band = step(cut, ndl)"), "Ink Comic on: the fighter cel shader gets the hard two bands (face and body)")
	check(ink.code.contains("ic_ink_px * COLOR.g") and player.vrm_outline_mat.shader.code.contains("ALBEDO = GRADE_VIEW(ic_ink.rgb)"), "Ink Comic on: the ink shells use one constant-width black ink")
	check(is_equal_approx(float(player.outline_mat.get_shader_parameter("ic_ink_px")), 3.1), "Ink Comic: the outline width slider reaches the ink shell")
	var look: Dictionary = LookLibrary.region_look(0)
	check((arena.get_shader_parameter("ic_floor_lit") as Color).is_equal_approx(LookLibrary.color(look, "ic_floor_lit")), "Ink Comic: the region's floor colour reaches the arena material")
	check((player.anime_mat.get_shader_parameter("ic_skin_lit") as Color).is_equal_approx(LookLibrary.color(look, "ic_skin_lit")), "Ink Comic: the region's skin colour reaches the fighter material")
	var synced: int = 0
	for mat in player._cel_mat_cache.values():
		if mat is ShaderMaterial and (mat as ShaderMaterial).get_shader_parameter("ic_skin_lit") is Color and ((mat as ShaderMaterial).get_shader_parameter("ic_skin_lit") as Color).is_equal_approx(LookLibrary.color(look, "ic_skin_lit")):
			synced += 1
	check(synced == player._cel_mat_cache.size(), "Ink Comic: every cached fighter material copy has the palette (%d/%d)" % [synced, player._cel_mat_cache.size()])
	ds.tuning["ink_comic"] = false
	await create_timer(0.8).timeout
	check(not arena.shader.code.contains("ic_pillar = ") and not cel.code.contains("float ic_band") and not ink.code.contains("ic_ink_px * COLOR.g"), "Ink Comic off again: its code is taken out")
	ds.tuning.erase("ink_comic")
	ds.tuning.erase("ic_outline_px")

# "Ink Comic v2": a second variant behind its own switch; off, no line of it is in any shader and the current look is what it was.
func _check_ink_v2() -> void:
	var ds: Object = player.data_store
	check(CombatData.TUNING_DEFAULTS.get("ink_v2", true) == false, "Ink v2: off by default")
	for key in CombatData.TUNING_SPEC:
		if str(key).begins_with("ic2_"):
			check(CombatData.TUNING_DEFAULTS.has(key) and studio.tuning_section_of(key) == 2, "Ink v2: slider %s is registered, section VISUALS" % key)
	var arena: ShaderMaterial = ArenaCel.material(0)
	var before: Array[String] = [player.anime_mat.shader.code, player.vrm_outline_mat.shader.code, arena.shader.code]
	check(not before[0].contains("ic2_") and not before[1].contains("ic2_"), "Ink v2 off: none of it is in the fighter shaders")
	check(player.vrm_outline_mat.next_pass == null and player.outline_mat.next_pass == null, "Ink v2 off: the fighters carry no light edge line")
	ds.tuning["ic2_line_px"] = 5.0
	ds.tuning["ic2_rim_px"] = 2.5
	studio.set_look(true)
	await process_frame
	check(player.anime_mat.shader.code.contains("ic2_black") and player.vrm_outline_mat.shader.code.contains("px = ic2_line.x") and arena.shader.code.contains("ic2_floor.z"), "Ink v2 on: cel, ink shell and arena are recompiled")
	check(is_equal_approx(_v4(player.vrm_outline_mat, "ic2_line").x, 5.0), "Ink v2: the line width slider reaches the ink shell")
	check(player.anime_mat.shader.code.contains("floor_k = 0.03") and _v4(player.anime_mat, "ic2_cloth").y > 1.5, "Ink v2: dark tones are not lifted to one value, but lit together")
	check(arena.get_shader_parameter("ic2_brush_tex") is Texture2D and is_equal_approx(float(arena.get_shader_parameter("ic2_brush_m")), ds.tuning_get("ic2_brush_m", 3.0)), "Ink v2: the walls wear the painted brush, its slider reaches them")
	var pale: Vector2 = arena.get_shader_parameter("ic2_light")
	check(arena.shader.code.count("mix(color, ic2_pale_col") == 2 and is_equal_approx(pale.x, ds.tuning_get("ic2_light", 0.14)) and pale.x > 0.0 and pale.y > 0.0, "Ink v2: solid black beside the lens has light strokes, in the edge ink and at the foot of the wall (%.2f, gone at %.0f m)" % [pale.x, pale.y])
	studio.travel_to_region(2)
	await _frames(3)
	var sky: MeshInstance3D = studio.look_director.skyline
	check(sky != null and sky.is_inside_tree() and sky.mesh.get_surface_count() == 1 and sky.triangles() < 9000 and not studio.look_director.shafts.visible, "Ink v2: Gothic Eclipse has its drawn horizon, one draw call (%d triangles), and no window slabs" % (sky.triangles() if sky != null else 0))
	check(float(ArenaCel.material(2).get_shader_parameter("ic2_ring")) > 50.0 and _v4(ArenaCel.material(2), "ic2_depth").y > 0.0 and _v4(ArenaCel.material(0), "ic2_depth").y > 0.0 and _v4(ArenaCel.material(1), "ic2_depth").y > 0.0, "Ink v2: light on the floor and haze in every region")
	for r in range(2):
		studio.travel_to_region(r)
		await _frames(3)
		sky = studio.look_director.skyline
		check(sky != null and sky.region == r and sky.mesh.get_surface_count() == 1 and sky.triangles() < 9000, "Ink v2: region %d has a horizon of its own (%d triangles)" % [r, sky.triangles() if sky != null else 0])
		check(is_equal_approx(float(ArenaCel.material(r).get_shader_parameter("ic2_ring")), player.arena_radius() - 2.0), "and the old wall is folded two metres before it, where no block is cut")
	studio.travel_to_region(2)
	await _frames(3)
	ds.tuning["ink_v2"] = false
	studio.look_director.apply()
	await _frames(3)
	check(studio.look_director.skyline == null and studio.look_director.shafts.visible and float(ArenaCel.material(2).get_shader_parameter("ic2_ring")) == 0.0 and studio.look_director._blended()["sky_horizon"] == LookLibrary.region_look(2)["sky_horizon"], "Current look: old wall, old sky, no horizon")
	ds.tuning["ink_v2"] = true
	studio.travel_to_region(0)
	await _frames(3)
	var edge := player.vrm_outline_mat.next_pass as ShaderMaterial
	check(edge != null and edge.shader.code.contains("px = max(ic2_key.x, 1728.0 / VIEWPORT_SIZE.y)") and is_equal_approx(_v4(edge, "ic2_key").x, 2.5) and player.outline_mat.next_pass != null, "Ink v2: a light line of its own inside the black one, on every contour, at least 1.6 px of the rendered picture")
	check(not player.anime_mat.shader.code.contains("edge_px"), "Ink v2: the edge is no longer read from the normals")
	var arms: ShaderMaterial = player._cut_material(player.anime_mat)
	check(arms.next_pass != null and arms.next_pass.next_pass == null, "Ink v2: one's own arms in first person carry no edge line (its shell is not cut at the lens)")
	check(not player.anime_mat.shader.code.contains("screen_texture"), "Ink v2 reads no screen: no post-processing")
	check(bool(CombatData.read_profile()["tuning"]["ink_v2"]), "LOOK is saved in the profile")
	studio.set_look(false)
	await process_frame
	check(before[0] == player.anime_mat.shader.code and before[1] == player.vrm_outline_mat.shader.code and before[2] == arena.shader.code, "Ink v2 off again: the shaders are exactly the ones from before")
	check(player.vrm_outline_mat.next_pass == null, "... and the edge line is gone, with its draw calls")
	ds.tuning.erase("ic2_line_px")
	ds.tuning.erase("ic2_rim_px")

# C1 stage 2: the obsidian floor is compiled in only while `c1_floor` is on.
func _check_c1_floor() -> void:
	var ds: Object = player.data_store
	var arena: ShaderMaterial = ArenaCel.material(0)
	ds.tuning["c1_floor"] = 1.0
	await create_timer(0.7).timeout
	check(arena.shader.code.contains("0.0152, 0.0137, 0.0232") and arena.shader.code.contains("&& !(n.y > 0.7 && true)"), "C1: the obsidian floor (#16151C / #211F2A) is compiled in and the floor lip lines are off")
	ds.tuning["c1_floor"] = 0.0
	await create_timer(0.7).timeout
	check(not arena.shader.code.contains("0.0152, 0.0137, 0.0232"), "C1: with c1_floor 0 the look's own floor returns")
	ds.tuning["c1_floor"] = 1.0
	await create_timer(0.7).timeout
	# Occluder fade: one shader covers every arena piece (walls, pillars); the dither is compiled in only while `c1_occlude` is on.
	ds.tuning["c1_occlude"] = 1.0
	await create_timer(0.7).timeout
	check(arena.shader.code.contains("uniform vec4 occ_focus") and arena.shader.code.contains("discard;") and arena.next_pass != null and (arena.next_pass as ShaderMaterial).shader.code.contains("occ_focus"), "C1-4: the occluder dither is in the arena shader and in its ink pass")
	ds.tuning["c1_occlude"] = 0.0
	await create_timer(0.7).timeout
	check(not arena.shader.code.contains("occ_focus") and not (arena.next_pass != null and (arena.next_pass as ShaderMaterial).shader.code.contains("occ_focus")), "C1-4: with c1_occlude 0 neither the arena shader nor its ink pass has the dither")
	ds.tuning["c1_occlude"] = 1.0
	await create_timer(0.7).timeout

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
			player.data_store.tuning["fx_puff_scale"] = 1.0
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
