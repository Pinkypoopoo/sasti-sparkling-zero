extends SceneTree

# Fight Direction gate: every shader of ours carries the beat grade, the presets
# and moment table load and save, a cut appears, expires and puts everything back.
#   godot --headless --path . -s res://fight_test.gd

const Grade := preload("res://grade.gd")
const SHADER_FILES: Array[String] = [
	"arena_cel.gd", "character_body_3d.gd", "dash_vfx.gd", "flame_p5_pvp.gd", "fpp_ring.gd",
	"fx_rig.gd", "punch_fx.gd", "world_story.gd", "cel_fx.gdshader", "look_sky.gdshader",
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
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	_check_shaders()
	_check_data()
	await _check_grade_cut()
	await _check_hooks()
	_finish()

func _check_shaders() -> void:
	var missing: Array[String] = []
	var seen: int = 0
	for file in SHADER_FILES:
		var code: String = FileAccess.get_file_as_string("res://" + file)
		var shaders: int = code.count("shader_type ")
		var graded: int = code.count("res://grade.gdshaderinc") - code.count("preload(\"res://grade.gdshaderinc")
		seen += shaders
		if graded < shaders or not (code.contains("grade_apply(") or code.contains("grade_glow(")):
			missing.append("%s %d/%d" % [file, graded, shaders])
	check(missing.is_empty() and seen >= 12, "all %d shader sources include the grade %s" % [seen, str(missing)])
	# Nothing new may slip past the list above.
	var unlisted: Array[String] = []
	var dir := DirAccess.open("res://")
	for file in dir.get_files():
		if (file.ends_with(".gd") or file.ends_with(".gdshader")) and not SHADER_FILES.has(file) and not file.ends_with("_test.gd"):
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
