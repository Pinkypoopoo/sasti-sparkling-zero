extends SceneTree

# Block C gate: the hero's fists and punch clips, smears and fist copies from a
# rapid chain, pooled effects, the cloak staying put through a teleport, and the
# screen cap on the 2D comic burst.
#   godot --headless --fixed-fps 60 --path . -s res://punch_test.gd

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
	await _frames(40)
	player = scene_node.get_node("Player")
	studio = scene_node.get_node("DevStudio")
	combat = scene_node.get_node("CombatManager")
	combat.ai_mode = combat.AIMode.STATIC_BAG
	# This gate is about the procedural fighter's punches; a new profile wears a VRM fighter (gates [18] / [19] cover those).
	player.data_store.tuning["fighter_model"] = 0.0
	player.swap_custom_model("res://models/hero.glb")
	await _frames(5)
	_check_model()
	await _check_punches()
	await _check_cloak()
	_check_migration()
	_check_overlay()
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_profile)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("PUNCH_TEST_PASS" if failures.is_empty() else "PUNCH_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)

func _check_model() -> void:
	check(player.active_model_path == "res://models/hero.glb" and player.is_unarmed(), "the procedural fighter plays hero.glb with bare fists")
	var missing: PackedStringArray = []
	for clip in ["fist_idle", "fist_idle_fpp", "jab_l", "cross_r", "hook_heavy", "uppercut_launch", "jab_l_fpp", "cross_r_fpp", "hook_heavy_fpp", "uppercut_launch_fpp"]:
		if not player.active_anim_player.has_animation(clip):
			missing.append(clip)
	check(missing.is_empty(), "hero.glb carries the punch clips %s" % ", ".join(missing))
	var sword: Node = player.custom_model_root.find_child("Slot_Weapon_HERO", true, false)
	check(sword != null and not sword.visible, "the sword is put away while unarmed")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://models/hero.glb")
	var doc: Variant = JSON.parse_string(bytes.slice(20, 20 + bytes.decode_u32(12)).get_string_from_utf8())
	var tris: int = int(doc["extras"]["triangle_count"])
	check(tris <= 6000, "hero.glb stays within 6000 triangles (%d)" % tris)

func _check_punches() -> void:
	var fx: Node = player.punch_fx
	var rival: Node3D = combat.primary_rival()
	player.global_position = rival.global_position + Vector3(0.0, 0.0, 1.8)
	player.cam_rot_y = 0.0
	await _frames(30)
	var nodes_before: int = fx.get_child_count()
	var most_ghosts: int = 0
	var most_smeared: float = 0.0
	for i in range(8):
		combat.trigger_tap_attack()
		for f in range(16):
			await process_frame
			var live: int = 0
			for slot in fx.ghosts:
				if (slot["mi"] as MeshInstance3D).visible:
					live += 1
			most_ghosts = maxi(most_ghosts, live)
			most_smeared = maxf(most_smeared, fx.smear_left)
	check(fx.smear_count >= 4, "punches smear on the snap (%d of 8)" % fx.smear_count)
	check(most_smeared > 0.0 and most_smeared <= 2.0 / 12.0 + 0.001, "a smear lasts no more than two drawn frames (%.3f s)" % most_smeared)
	check(fx.ghost_count >= 6 and most_ghosts >= 2 and most_ghosts <= fx.GHOST_POOL, "a rapid chain leaves pooled fist copies (%d spawned, %d at once)" % [fx.ghost_count, most_ghosts])
	check(fx.burst_count > 0, "a landed punch draws speed lines and a starburst (%d)" % fx.burst_count)
	check(fx.get_child_count() == nodes_before, "nothing is allocated while punching")
	await _frames(40)
	var left: int = 0
	for mesh in fx.meshes():
		if mesh.visible:
			left += 1
	for slot in fx.ghosts:
		if (slot["mi"] as MeshInstance3D).visible:
			left += 1
	check(left == 0 and fx.smear_left <= 0.0, "every copy, burst and smear is gone afterwards")

func _check_cloak() -> void:
	await _frames(30)
	var lift: float = player.data_store.tuning_get("cloak_max_lift", 48.0)
	var resets: int = player.cloak_reset_count
	var worst: float = 0.0
	for i in range(6):
		player.global_position = Vector3(30.0 if i % 2 == 0 else -30.0, 20.0, float(i) * 3.0)
		player.velocity = Vector3(40.0, -60.0, 40.0)
		for f in range(20):
			await process_frame
			worst = maxf(worst, maxf(player.veil_spring_rot.x - lift, absf(player.veil_spring_rot.z) - player.CLOAK_MAX_ROLL))
	check(player.cloak_reset_count > resets, "a position snap resets the cloak spring")
	check(worst <= 0.001, "falls and snaps never stretch the cloak past its limit")

func _check_migration() -> void:
	var old: Dictionary = CombatData.migrate_profile({"schema_version": 2, "tuning": {"use_demo_fighter": true}})
	check(old["tuning"]["use_demo_fighter"] == false, "an old saved profile moves to hero.glb once")
	var chosen: Dictionary = CombatData.migrate_profile({"schema_version": 3, "tuning": {"use_demo_fighter": true}})
	check(chosen["tuning"]["use_demo_fighter"] == true, "choosing the demo fighter again is kept")

func _check_overlay() -> void:
	var comic: Control = player.dash_vfx.comic_layer
	var cap: float = player.data_store.tuning_get("fx_max_screen", 0.3)
	var within: bool = true
	for screen in [Vector2(1280, 720), Vector2(2400, 1080), Vector2(1080, 1080)]:
		within = within and comic.burst_area_ratio(screen) * comic.BURST_SLOTS <= cap + 0.001
	check(within, "both comic burst slots together stay under the screen cap")
