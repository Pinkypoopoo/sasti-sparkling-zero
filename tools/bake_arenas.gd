extends SceneTree

# Bakes each region's arena mesh (paint, shadows, merged geometry) on the PC so
# the phone only loads it. Run after changing an arena layout, a region look or
# the baking code:
#   godot --headless --path . -s res://tools/bake_arenas.gd
# Add "-- --check" to fail when a committed bake is out of date.

const Court := preload("res://arena_court.gd")
const ArenaBatch := preload("res://arena_batch.gd")
const WATCHDOG_MS: int = 90000

var scene_node: Node = null
# The profile and its backup (the loader falls back to it), set aside while baking.
var saved: Dictionary = {}

func _initialize() -> void:
	# Headless also keeps your unsaved look edits (user://looks) out of the bake.
	if DisplayServer.get_name() != "headless":
		print("BAKE_FAIL: run with --headless")
		quit(1)
		return
	for path in [CombatData.SAVE_PATH, CombatData.SAVE_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			saved[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("BAKE_FAIL: watchdog")
		_restore()
		quit(1)
		return true
	return false

func _restore() -> void:
	for path in [CombatData.SAVE_PATH, CombatData.SAVE_PATH + ".bak"]:
		if saved.has(path):
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(saved[path])
			file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _main() -> void:
	await _frames(30)
	var check_only: bool = OS.get_cmdline_user_args().has("--check")
	var studio: Node = scene_node.get_node("DevStudio")
	var arena: Node = studio.arena_batch
	DirAccess.make_dir_recursive_absolute("res://data/baked")
	var stale: PackedStringArray = PackedStringArray()
	for one in [[0, false], [1, false], [2, false], [Court.REGION, true]]:
		var region: int = one[0]
		# On TARGET one block of the wall gives way to the gate: a mesh of its own.
		studio.player.data_store.tuning["quality_tier"] = 4.0 if one[1] else 1.0
		studio.player.apply_quality_tier()
		await _frames(6)
		studio.travel_to_region(region)
		await _frames(6)
		var path: String = (ArenaBatch.GATE_PATH if one[1] else ArenaBatch.BAKED_PATH) % region
		if studio.arena_bounds.with_gate != one[1]:
			stale.append("%s (the gate is not as it should be)" % path)
			continue
		var key: String = str(arena.current_key())
		if check_only:
			var found: ArrayMesh = load(path) as ArrayMesh if ResourceLoader.exists(path) else null
			if found == null or str(found.get_meta("bake_key", "")) != key or (found.get_meta("bake_nums", PackedInt64Array()) as PackedInt64Array).is_empty():
				stale.append(path)
			continue
		var mesh: ArrayMesh = arena.batch.mesh.duplicate()
		mesh.set_meta("bake_key", key)
		mesh.set_meta("bake_nums", arena.content_mm())
		mesh.set_meta("shadow_count", arena.shadow_count)
		var err: int = ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			stale.append("%s (save error %d)" % [path, err])
		else:
			print("  baked %s  key %s  %d sources  %d KB" % [path, key, arena.source_count, int(FileAccess.get_file_as_bytes(path).size() / 1024.0)])
	_restore()
	scene_node.queue_free()
	await _frames(5)
	if stale.is_empty():
		print("BAKE_PASS")
		quit(0)
	else:
		print("BAKE_FAIL: out of date, run tools/bake_arenas.gd: %s" % ", ".join(stale))
		quit(1)
