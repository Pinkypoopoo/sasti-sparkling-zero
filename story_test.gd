extends SceneTree

# Schema gate for res://data/story_nodes.json.
# Run: godot --headless --path . --script res://story_test.gd
# Prints STORY_SCHEMA_PASS only when every origin, node and choice is loadable
# and every choice points at a node that actually exists.

const ArenaCel := preload("res://arena_cel.gd")
const STORY_PATH := "res://data/story_nodes.json"
const PROFILE_PATH := "user://dev_profile.json"

var failures: Array[String] = []
# V8 Task 7: every world_story.gd instance the test instantiates is tracked so
# the gate can prove none of them survives to quit(0) as an orphan node.
var open_managers: Array = []

func _initialize() -> void:
	var raw := FileAccess.get_file_as_string(STORY_PATH)
	if raw.is_empty():
		print("STORY_SCHEMA_FAIL: %s missing or empty" % STORY_PATH)
		quit(1)
		return
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		print("STORY_SCHEMA_FAIL: %s is not a JSON object" % STORY_PATH)
		quit(1)
		return
	_validate(parsed)
	_check_labyrinth()
	_check_merged_save()
	_check_profile_corruption()
	_check_progress_summary()
	_check_region_teardown()
	_check_arena_geometry()
	_check_climax_arcs()
	_check_arena_atmosphere()
	_check_frame_data_schema()
	_report_leaked_managers()
	if failures.is_empty():
		print("STORY_SCHEMA_PASS")
		quit(0)
	else:
		for f in failures:
			print("  FAIL " + f)
		print("STORY_SCHEMA_FAIL: %d problem(s)" % failures.size())
		quit(1)

func need(d: Dictionary, key: String, label: String) -> bool:
	if not d.has(key):
		failures.append("%s is missing '%s'" % [label, key])
		return false
	return true

func _validate(doc: Dictionary) -> void:
	if not need(doc, "schema_version", "document"): return
	if not (typeof(doc["schema_version"]) == TYPE_INT or typeof(doc["schema_version"]) == TYPE_FLOAT):
		failures.append("schema_version must be a number")
	if int(doc["schema_version"]) != 1:
		failures.append("schema_version %s has no loader (expected 1)" % str(doc["schema_version"]))
	if not need(doc, "origins", "document"): return
	if not need(doc, "nodes", "document"): return

	var nodes: Dictionary = doc["nodes"]
	if nodes.is_empty():
		failures.append("nodes is empty")
		return

	var origins: Dictionary = doc["origins"]
	if origins.size() != 4:
		failures.append("expected 4 origins, found %d" % origins.size())
	for okey in origins.keys():
		var o: Dictionary = origins[okey]
		var olab := "origin '%s'" % str(okey)
		for k in ["title", "start_node", "eye_shape", "eye_hue"]:
			need(o, k, olab)
		if o.has("start_node") and not nodes.has(str(o["start_node"])):
			failures.append("%s start_node '%s' is not in nodes" % [olab, str(o["start_node"])])
		if o.has("eye_shape") and not (int(o["eye_shape"]) >= 0 and int(o["eye_shape"]) <= 4):
			failures.append("%s eye_shape must be 0..4" % olab)
		if o.has("eye_hue") and not (float(o["eye_hue"]) >= 0.0 and float(o["eye_hue"]) <= 1.0):
			failures.append("%s eye_hue must be 0..1" % olab)

	for nkey in nodes.keys():
		var n: Dictionary = nodes[nkey]
		var nlab := "node '%s'" % str(nkey)
		for k in ["title", "region", "rival_name", "rival_slots", "rival_hp", "desc", "choices"]:
			need(n, k, nlab)
		if n["choices"] == null:
			continue
		var choices: Array = n["choices"]
		if choices.is_empty():
			failures.append("%s has no choices (the story would dead-end)" % nlab)
		for i in range(choices.size()):
			var ch: Dictionary = choices[i]
			var clab := "%s choice %d" % [nlab, i]
			for k in ["text", "next"]:
				need(ch, k, clab)
			if ch.has("next") and not nodes.has(str(ch["next"])):
				failures.append("%s points at missing node '%s'" % [clab, str(ch["next"])])
			if ch.has("requires_flags") and typeof(ch["requires_flags"]) != TYPE_ARRAY:
				failures.append("%s requires_flags must be an array" % clab)
			if ch.has("grants_unlocks") and typeof(ch["grants_unlocks"]) != TYPE_ARRAY:
				failures.append("%s grants_unlocks must be an array" % clab)
		if n.has("rival_slots"):
			var slots: Dictionary = n["rival_slots"]
			for s in ["Slot_HeadMask_", "Slot_VeilCloak_", "Slot_UpperGarb_", "Slot_LowerSkirt_", "Slot_Weapon_"]:
				if not slots.has(s):
					failures.append("%s rival_slots is missing %s" % [nlab, s])
				elif not(["HERO", "VEIL", "NONE"].has(str(slots[s]))):
					failures.append("%s rival_slots.%s = '%s' is not HERO/VEIL/NONE" % [nlab, s, str(slots[s])])

		# V8 Lore Pack: every region must be represented and every node must be
		# reachable from at least one origin start_node through the choice graph.
		var regions: Dictionary = {}
		var reachable: Dictionary = {}
		for okey in origins.keys():
			var start := str(origins[okey].get("start_node", ""))
			if not start.is_empty() and nodes.has(start):
				_regions_add(regions, nodes[start].get("region", "UNKNOWN"))
				_reachable_dfs(start, nodes, reachable)
		for nk2 in nodes.keys():
			var nn: Dictionary = nodes[nk2]
			if nn != null:
				_regions_add(regions, nn.get("region", "UNKNOWN"))
			if not reachable.has(nk2):
				failures.append("node '%s' is not reachable from any origin start_node" % str(nk2))
		var wanted_regions: Array[String] = ["INK_CATHEDRAL", "BLAME_MEGASTRUC", "GOTHIC_ECLIPSE"]
		var missing_regions: Array[String] = []
		for rkey in wanted_regions:
			if not regions.has(rkey):
				missing_regions.append(rkey)
		if not missing_regions.is_empty():
			var mr: String = ""
			for i in range(missing_regions.size()):
				if i > 0:
					mr += ", "
				mr += missing_regions[i]
			if not mr.is_empty():
				failures.append("story nodes are missing region(s): " + mr)

func _regions_add(regions: Dictionary, region: String) -> void:
	if region == "":
		return
	regions[region] = true

func _reachable_dfs(start: String, nodes: Dictionary, reachable: Dictionary) -> void:
	if reachable.has(start):
		return
	reachable[start] = true
	var node: Dictionary = nodes.get(start, {})
	if typeof(node) != TYPE_DICTIONARY:
		return
	var choices: Array = node.get("choices", [])
	if typeof(choices) != TYPE_ARRAY:
		return
	for ch in choices:
		if typeof(ch) != TYPE_DICTIONARY:
			continue
		var nxt: String = str(ch.get("next", ""))
		if not nxt.is_empty() and nodes.has(nxt):
			_reachable_dfs(nxt, nodes, reachable)


# Merged-write round trip. The profile is shared by CombatData ("tuning") and
# WorldStoryManager ("story_state"); either side overwriting the file blindly
# would silently delete the other's progress. The real profile is backed up and
# restored, so running the gate never costs a playtester their save.
func _check_merged_save() -> void:
	var had := FileAccess.file_exists(PROFILE_PATH)
	var backup := FileAccess.get_file_as_string(PROFILE_PATH) if had else ""
	var mgr = load("res://world_story.gd").new()
	if not mgr.load_story_data():
		failures.append("world_story could not load res://data/story_nodes.json")
		mgr.free()
		return
	var seed_f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if seed_f:
		seed_f.store_string(JSON.stringify({
			"tuning": {"enemy_damage": 77.0},
			"story_state": {
				"schema_version": 1,
				"active_origin_id": "Profile_4",
				"current_node_id": "node_eclipse_summit",
				"story_flags": {"probe_flag": true},
				"completed_nodes": ["node_start_sanctuary"],
			},
		}))
		seed_f.close()
	mgr.load_state()
	if not bool(mgr.story_flags.get("probe_flag", false)):
		failures.append("story_state did not round-trip through load_state()")
	mgr.story_flags["written_by_story"] = true
	mgr.save_state()
	var after_story = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
	if typeof(after_story) != TYPE_DICTIONARY:
		failures.append("profile unreadable after a story save")
	else:
		var d: Dictionary = after_story
		if not d.has("tuning"):
			failures.append("a story save erased 'tuning'")
		if not d.has("story_state"):
			failures.append("a story save did not write 'story_state'")
		if d.has("story"):
			failures.append("a story save still writes the legacy 'story' key")
	# ... and a combat save over that file must keep the story section.
	var cd = load("res://combat_data.gd").new()
	cd.save_to_disk(null, null)
	var after_combat = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
	if typeof(after_combat) != TYPE_DICTIONARY:
		failures.append("profile unreadable after a combat save")
	else:
		var d2: Dictionary = after_combat
		if not d2.has("tuning"):
			failures.append("a combat save did not write 'tuning'")
		var st = d2.get("story_state", null)
		if typeof(st) != TYPE_DICTIONARY:
			failures.append("a combat save erased 'story_state'")
		else:
			var s: Dictionary = st
			var flags = s.get("story_flags", {})
			if typeof(flags) != TYPE_DICTIONARY or not bool((flags as Dictionary).get("written_by_story", false)):
				failures.append("a combat save lost the story flags")
	cd.free()
	mgr.free()
	if had:
		var rf := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
		if rf:
			rf.store_string(backup)
			rf.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE_PATH))

# --- V8 Task 7: save-file corruption resilience ------------------------------
# A truncated, hand-edited or half-written profile must never crash the loader
# and must never cost the player the sibling "tuning" block.
func _check_profile_corruption() -> void:
	var backup := _backup_profile()

	# 1. Truncated JSON (a save interrupted mid-write).
	_write_profile("{\"tuning\": {\"enemy_damage\": 61.0}, \"story_state\": {")
	var truncated = _new_manager()
	if truncated != null:
		if not truncated.story_flags.is_empty():
			failures.append("a truncated profile leaked entries into story_flags")
		if (truncated.get_current_node() as Dictionary).is_empty():
			failures.append("a truncated profile left get_current_node() without a valid node")
		truncated.save_state()
		var healed = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
		if typeof(healed) != TYPE_DICTIONARY or not (healed as Dictionary).has("story_state"):
			failures.append("a save after a truncated profile did not rewrite 'story_state'")
		_drop_manager(truncated)

	# 2. Well-formed JSON with wrong-typed story_state fields.
	_write_profile(JSON.stringify({
		"tuning": {"enemy_damage": 42.0, "master_volume": 0.5},
		"story_state": {
			"schema_version": 1,
			"active_origin_id": 7,
			"current_node_id": "node_removed_by_author",
			"story_flags": "not-a-dictionary",
			"region_mastery": 12,
			"story_rivals_defeated": "not-an-array",
			"boss_rush": [],
			"completed_nodes": {"not": "an-array"},
			"visited_nodes": "not-an-array",
			"unlocks": 3,
		},
		"hand_written_key": 11,
	}))
	var typed = _new_manager()
	if typed != null:
		if typeof(typed.story_flags) != TYPE_DICTIONARY:
			failures.append("a wrong-typed story_flags did not degrade to an empty Dictionary")
		if typeof(typed.region_mastery) != TYPE_DICTIONARY:
			failures.append("a wrong-typed region_mastery did not degrade to an empty Dictionary")
		if not typed.story_rivals_defeated.is_empty():
			failures.append("a wrong-typed story_rivals_defeated leaked entries into the rival list")
		if not typed.boss_rush_mastery.is_empty():
			failures.append("a wrong-typed boss_rush leaked entries into the gauntlet record")
		var origin_zero := ""
		var origin_zero_start := ""
		if not typed.origins.is_empty():
			origin_zero = str(typed.origins.keys()[0])
			origin_zero_start = str((typed.origins[origin_zero] as Dictionary).get("start_node", ""))
		if typed.current_node_id != origin_zero_start:
			failures.append("an unknown current_node did not recover to origin 0's start_node (got '%s')" % typed.current_node_id)
		if (typed.get_current_node() as Dictionary).is_empty():
			failures.append("the recovered current_node is not a valid node")
		typed.save_state()
		var typed_doc = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
		var typed_root: Dictionary = typed_doc if typeof(typed_doc) == TYPE_DICTIONARY else {}
		var typed_tuning = typed_root.get("tuning", null)
		if typeof(typed_tuning) != TYPE_DICTIONARY:
			failures.append("a malformed story_state erased the sibling 'tuning' block")
		else:
			if not is_equal_approx(float((typed_tuning as Dictionary).get("enemy_damage", 0.0)), 42.0):
				failures.append("a malformed story_state mangled tuning.enemy_damage")
			if not is_equal_approx(float((typed_tuning as Dictionary).get("master_volume", 0.0)), 0.5):
				failures.append("a malformed story_state mangled tuning.master_volume")
		if int(typed_root.get("hand_written_key", 0)) != 11:
			failures.append("a story save dropped an unknown top-level profile key")
		_drop_manager(typed)

	# 3. A valid origin whose saved node id no longer exists in story_nodes.json.
	_write_profile(JSON.stringify({
		"tuning": {"enemy_damage": 91.0},
		"story_state": {
			"schema_version": 1,
			"active_origin_id": "Profile_4",
			"current_node_id": "node_deleted_by_author",
		},
	}))
	var recovered = _new_manager()
	if recovered != null:
		var want_node := str((recovered.origins["Profile_4"] as Dictionary).get("start_node", ""))
		if recovered.active_origin_id != "Profile_4":
			failures.append("a valid saved active_origin_id was not restored")
		if recovered.current_node_id != want_node:
			failures.append("an unknown current_node did not recover to Profile_4's start_node")
		recovered.save_state()
		var rec_doc = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
		var rec_root: Dictionary = rec_doc if typeof(rec_doc) == TYPE_DICTIONARY else {}
		var rec_state = rec_root.get("story_state", null)
		if typeof(rec_state) != TYPE_DICTIONARY:
			failures.append("the recovered profile lost its story_state")
		elif str((rec_state as Dictionary).get("current_node_id", "")) != want_node:
			failures.append("the recovered current_node was not persisted")
		var rec_tuning = rec_root.get("tuning", null)
		if typeof(rec_tuning) != TYPE_DICTIONARY:
			failures.append("node recovery erased the sibling tuning keys")
		elif not is_equal_approx(float((rec_tuning as Dictionary).get("enemy_damage", 0.0)), 91.0):
			failures.append("node recovery mangled the sibling tuning keys")
		_drop_manager(recovered)

	_restore_profile(backup)

# --- V8 Task 7: deduplicated campaign progress telemetry ---------------------
func _check_progress_summary() -> void:
	var backup := _backup_profile()
	_write_profile(JSON.stringify({"tuning": {"enemy_damage": 55.0}}))
	var mgr = _new_manager()
	if mgr == null:
		_restore_profile(backup)
		return
	var total := int(mgr.story_nodes.size())
	var fresh: Dictionary = mgr.get_story_progress_summary()
	_expect_summary(fresh, "a fresh profile")
	if int(fresh.get("total_nodes", -1)) != total:
		failures.append("get_story_progress_summary().total_nodes = %d, expected %d" % [int(fresh.get("total_nodes", -1)), total])
	if int(fresh.get("visited_count", -1)) != 1:
		failures.append("the start node is not the first visited entry (visited_count = %d)" % int(fresh.get("visited_count", -1)))
	if int(fresh.get("rivals_defeated_count", -1)) != 0 or int(fresh.get("regions_cleared", -1)) != 0:
		failures.append("a fresh profile reports rivals/regions as already cleared")
	if str(fresh.get("current_region_name", "")) != str(mgr.get_current_node().get("region", "")):
		failures.append("current_region_name does not match the current node's authored region")

	# A choice records exactly one new node ...
	mgr.make_choice(0)
	var after_choice: Dictionary = mgr.get_story_progress_summary()
	if int(after_choice.get("visited_count", -1)) != mini(2, total):
		failures.append("a choice did not add exactly one visited node (visited_count = %d)" % int(after_choice.get("visited_count", -1)))
	# ... and re-entering an already visited node never duplicates it.
	mgr.select_origin("Profile_2")
	var after_origin: Dictionary = mgr.get_story_progress_summary()
	if int(after_origin.get("visited_count", -1)) != int(after_choice.get("visited_count", -1)):
		failures.append("re-entering a visited node duplicated visited_nodes")
	var seen: Dictionary = {}
	for v in mgr.visited_nodes:
		if seen.has(str(v)):
			failures.append("visited_nodes stored '%s' twice" % str(v))
		seen[str(v)] = true

	# Full graph coverage plus all three clears reads 100%.
	for node_key in mgr.story_nodes.keys():
		if not mgr.visited_nodes.has(str(node_key)):
			mgr.visited_nodes.append(str(node_key))
	for clear_flag in mgr.REGION_CLEAR_FLAGS:
		mgr.story_flags[clear_flag] = true
	var full: Dictionary = mgr.get_story_progress_summary()
	_expect_summary(full, "a fully explored profile")
	if int(full.get("visited_count", -1)) != total:
		failures.append("visited_count = %d, expected every one of the %d authored nodes" % [int(full.get("visited_count", -1)), total])
	if int(full.get("regions_cleared", -1)) != 3:
		failures.append("regions_cleared = %d, expected 3" % int(full.get("regions_cleared", -1)))
	if int(full.get("completion_pct", -1)) != 100:
		failures.append("full coverage + 3 clears reads %d%%, expected 100" % int(full.get("completion_pct", -1)))

	# An untouched campaign reads 0% and is never negative or over 100.
	mgr.visited_nodes.clear()
	for clear_flag in mgr.REGION_CLEAR_FLAGS:
		mgr.story_flags.erase(clear_flag)
	var untouched: Dictionary = mgr.get_story_progress_summary()
	_expect_summary(untouched, "an untouched profile")
	if int(untouched.get("completion_pct", -1)) != 0:
		failures.append("an untouched profile reads %d%%, expected 0" % int(untouched.get("completion_pct", -1)))

	# The trail persists through the merged writer beside "tuning".
	mgr.visited_nodes.append(mgr.current_node_id)
	mgr.save_state()
	var saved_doc = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
	var saved_root: Dictionary = saved_doc if typeof(saved_doc) == TYPE_DICTIONARY else {}
	var saved_visited: Array = []
	var saved_state = saved_root.get("story_state", null)
	if typeof(saved_state) == TYPE_DICTIONARY:
		var raw_visited = (saved_state as Dictionary).get("visited_nodes", null)
		if typeof(raw_visited) == TYPE_ARRAY:
			saved_visited = raw_visited
	if not saved_visited.has(mgr.current_node_id):
		failures.append("visited_nodes was not persisted inside story_state")
	if typeof(saved_root.get("tuning", null)) != TYPE_DICTIONARY:
		failures.append("the progress save erased the sibling tuning block")

	# Authored story rivals stay deduplicated while the summary counts them.
	mgr.record_region_victory(0, "A", 12.0, "Profile_1", true, "INQUISITOR VANGUARD")
	mgr.record_region_victory(0, "S", 9.0, "Profile_1", true, "INQUISITOR VANGUARD")
	if mgr.story_rivals_defeated_count() != 1:
		failures.append("a repeated story-rival clear was not deduplicated (count = %d)" % mgr.story_rivals_defeated_count())
	var rivals_summary: Dictionary = mgr.get_story_progress_summary()
	if int(rivals_summary.get("rivals_defeated_count", -1)) != 1:
		failures.append("get_story_progress_summary() does not report the defeated story rival")
	_expect_summary(rivals_summary, "a cleared region")
	_drop_manager(mgr)
	_restore_profile(backup)

# --- V8 Task 7: region teardown hygiene --------------------------------------
# Repeated 0 -> 1 -> 2 -> 0 switching must free the previous region's children so
# no orphan node, RID or collision body survives, while the manager itself never
# parents arena geometry inside the 12 m ring or past the 46 m perimeter.
func _check_region_teardown() -> void:
	var backup := _backup_profile()
	_write_profile(JSON.stringify({"tuning": {"enemy_damage": 44.0}}))
	var mgr = _new_manager()
	if mgr == null:
		_restore_profile(backup)
		return
	var probe := Node3D.new()
	probe.name = "RegionProbe"
	mgr.add_child(probe)
	if not mgr.is_ancestor_of(probe):
		failures.append("the teardown probe could not be parented to the story manager")
	var sequence: Array[String] = ["Profile_2", "Profile_3", "Profile_4", "Profile_1"]
	for profile in sequence:
		mgr.select_origin(profile)
		if mgr.get_child_count() != 0:
			failures.append("switching to %s left %d orphan child(ren) behind" % [profile, mgr.get_child_count()])
			break
	if is_instance_valid(probe):
		failures.append("a region switch left the previous region child alive")
	var bodies := 0
	for child in mgr.get_children():
		if child is PhysicsBody3D:
			bodies += 1
	if bodies != 0:
		failures.append("the story manager parented %d collision body/bodies it must not own" % bodies)
	if not mgr.node_exists(mgr.current_node_id):
		failures.append("0 -> 1 -> 2 -> 0 switching left current_node_id pointing at a missing node")
	var sweep_probe := Node3D.new()
	mgr.add_child(sweep_probe)
	if mgr.teardown_region_children() != 1:
		failures.append("teardown_region_children() did not report the freed child")
	if is_instance_valid(sweep_probe):
		failures.append("teardown_region_children() did not actually free the region child")
	if mgr.get_child_count() != 0:
		failures.append("the story manager still owns %d child node(s) after teardown" % mgr.get_child_count())
	_drop_manager(mgr)
	_restore_profile(backup)

func _expect_summary(summary: Dictionary, label: String) -> void:
	for key in ["visited_count", "total_nodes", "rivals_defeated_count", "regions_cleared", "completion_pct", "current_region_name"]:
		if not summary.has(key):
			failures.append("%s: get_story_progress_summary() is missing '%s'" % [label, key])
	if typeof(summary.get("current_region_name", null)) != TYPE_STRING:
		failures.append("%s: current_region_name is not a String" % label)
	if not summary.has("completion_pct"):
		return
	var pct := int(summary["completion_pct"])
	if pct < 0 or pct > 100:
		failures.append("%s: completion_pct %d is outside 0..100" % [label, pct])

# --- V8 Task 8: 3-region geometry + teardown gate -----------------------------
# Builds every authored arena in sequence (0 -> 1 -> 2 -> 0) and proves the
# silhouette landmarks stay inside the mobile budget, never intrude on the
# central duel ring, never add collision, and leave nothing behind on teardown.
func _check_arena_geometry() -> void:
	var backup := _backup_profile()
	_write_profile(JSON.stringify({"tuning": {"enemy_damage": 47.0}}))
	var mgr = _new_manager()
	if mgr == null:
		_restore_profile(backup)
		return
	var sequence: Array[int] = [0, 1, 2, 0]
	var built_regions: Dictionary = {}
	var last_mesh_count := 0
	for region in sequence:
		var stats: Dictionary = mgr.build_region_landmarks(region)
		var landmark_node: Node3D = mgr.landmark_root
		if landmark_node == null:
			failures.append("region %d did not build a landmark root" % region)
			continue
		if mgr.get_child_count() != 1:
			failures.append("region %d left %d manager child node(s), expected the single landmark root" % [region, mgr.get_child_count()])
		var mesh_count := 0
		var low_intruders := 0
		var outside := 0
		var min_radius := 1000.0
		var max_radius := 0.0
		var materials: Dictionary = {}
		for child in landmark_node.get_children():
			if not (child is MeshInstance3D):
				failures.append("region %d spawned a non-MeshInstance3D landmark child" % region)
				continue
			var mesh_node: MeshInstance3D = child
			mesh_count += 1
			if mesh_node.mesh == null:
				failures.append("region %d spawned a MeshInstance3D without a mesh" % region)
				continue
			if not (mesh_node.material_override is ShaderMaterial) or mesh_node.material_override != ArenaCel.material(region):
				failures.append("region %d landmark does not use the region's shared cel material (no unique per-mesh shaders)" % region)
			else:
				materials[mesh_node.material_override] = true
			var flat_radius := Vector2(mesh_node.position.x, mesh_node.position.z).length()
			min_radius = minf(min_radius, flat_radius)
			max_radius = maxf(max_radius, flat_radius)
			if flat_radius > mgr.arena_radius:
				outside += 1
			var prop_aabb: AABB = mesh_node.mesh.get_aabb()
			var footprint := Vector2(prop_aabb.size.x * absf(mesh_node.scale.x), prop_aabb.size.z * absf(mesh_node.scale.z)) * 0.5
			var prop_min_y := mesh_node.position.y + prop_aabb.position.y * mesh_node.scale.y
			if prop_min_y < 6.0 and maxf(0.0, flat_radius - footprint.length()) < 12.0:
				low_intruders += 1
		last_mesh_count = mesh_count
		if mesh_count <= 0:
			failures.append("region %d spawned no landmark meshes" % region)
		if mesh_count > 48:
			failures.append("region %d spawned %d MeshInstance3D nodes (mobile budget is 48)" % [region, mesh_count])
		if low_intruders != 0:
			failures.append("region %d has %d low landmark(s) inside the 12.0 m duel ring" % [region, low_intruders])
		if outside != 0:
			failures.append("region %d has %d landmark origin(s) past the arena wall" % [region, outside])
		if min_radius < 14.0:
			failures.append("region %d places a landmark origin at %.2f m, inside the 14.0 m outer band" % [region, min_radius])
		if max_radius > mgr.arena_radius:
			failures.append("region %d places a landmark origin at %.2f m, past the arena wall" % [region, max_radius])
		if materials.size() > 6:
			failures.append("region %d uses %d distinct materials, expected the shared palette set" % [region, materials.size()])
		if int(stats.get("mesh_count", -1)) != mesh_count:
			failures.append("region %d build stats disagree with the spawned mesh count" % region)
		if float(stats.get("max_radius", -1.0)) > mgr.arena_radius:
			failures.append("region %d build stats report a radius past the arena wall" % region)
		built_regions[str(stats.get("region_name", ""))] = true
		if _count_physics_bodies(mgr) != 0:
			failures.append("region %d added PhysicsBody3D collision traps" % region)
		if _count_canvas_layers(mgr) != 0:
			failures.append("region %d added a CanvasLayer" % region)
	if not (built_regions.has("INK_CATHEDRAL") and built_regions.has("BLAME_MEGASTRUC") and built_regions.has("GOTHIC_ECLIPSE")):
		failures.append("the 3-region geometry gate did not build all three authored regions")

	# Teardown must drop the whole silhouette in one call.
	var removed: int = mgr.teardown_region_children()
	if removed < last_mesh_count:
		failures.append("teardown_region_children() freed %d node(s), fewer than the %d spawned meshes" % [removed, last_mesh_count])
	if mgr.landmark_root != null:
		failures.append("teardown_region_children() left the landmark root attached")
	if mgr.landmark_region != -1:
		failures.append("teardown_region_children() did not reset the landmark region")
	if mgr.get_child_count() != 0:
		failures.append("teardown_region_children() left %d stale child node(s)" % mgr.get_child_count())
	if _count_physics_bodies(mgr) != 0 or _count_canvas_layers(mgr) != 0:
		failures.append("teardown left collision or canvas nodes behind")
	_drop_manager(mgr)
	if is_instance_valid(mgr):
		failures.append("the world_story node survived the geometry gate's free()")
	_restore_profile(backup)

func _count_physics_bodies(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is PhysicsBody3D:
			total += 1
		total += _count_physics_bodies(child)
	return total

func _count_canvas_layers(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is CanvasLayer:
			total += 1
		total += _count_canvas_layers(child)
	return total

# --- V8 Task 9: climax arcs, pre-duel taunts & campaign brief gate -----------
# _validate() already fails on any broken choice target, so this gate adds the
# authored climax contract and exercises the new read-only APIs end to end.
func _check_climax_arcs() -> void:
	var backup := _backup_profile()
	_write_profile(JSON.stringify({"tuning": {"enemy_damage": 58.0}}))
	var mgr = _new_manager()
	if mgr == null:
		_restore_profile(backup)
		return
	var total := int(mgr.story_nodes.size())
	if total < 16:
		failures.append("the story graph has %d node(s), expected at least 16" % total)
	var boss_by_region: Dictionary = {}
	var boss_min_hp: Dictionary = {}
	var normal_max_hp: Dictionary = {}
	var boss_total := 0
	var taunt_count := 0
	for node_key in mgr.story_nodes.keys():
		var authored: Dictionary = mgr.story_nodes[node_key]
		var node_id := str(node_key)
		var region := str(authored.get("region", ""))
		var rival_hp := float(authored.get("rival_hp", 0.0))
		if authored.has("rival_taunt"):
			taunt_count += 1
			var taunt := str(authored.get("rival_taunt", ""))
			if taunt.strip_edges().is_empty():
				failures.append("node '%s' has an empty rival_taunt" % node_id)
			if taunt.length() > 80:
				failures.append("node '%s' rival_taunt is %d chars (limit 80)" % [node_id, taunt.length()])
		if not bool(authored.get("is_boss_node", false)):
			normal_max_hp[region] = maxf(float(normal_max_hp.get(region, 0.0)), rival_hp)
			continue
		boss_total += 1
		boss_by_region[region] = int(boss_by_region.get(region, 0)) + 1
		boss_min_hp[region] = minf(float(boss_min_hp.get(region, 1000000.0)), rival_hp)
		if rival_hp < 2200.0 or rival_hp > 3500.0:
			failures.append("apex boss '%s' rival_hp %.1f is outside the authored 2200-3500 band" % [node_id, rival_hp])
		var rival_scale := float(authored.get("rival_scale", 0.0))
		if rival_scale < 1.12 or rival_scale > 1.25:
			failures.append("apex boss '%s' rival_scale %.2f is outside 1.12-1.25" % [node_id, rival_scale])
	if boss_total < 3:
		failures.append("the graph has %d apex boss node(s), expected 3" % boss_total)
	for region_name in ["INK_CATHEDRAL", "BLAME_MEGASTRUC", "GOTHIC_ECLIPSE"]:
		if int(boss_by_region.get(region_name, 0)) < 1:
			failures.append("region %s has no is_boss_node apex encounter" % region_name)
	if taunt_count < 6:
		failures.append("only %d node(s) carry a rival_taunt, expected the authored climax arcs" % taunt_count)
	# V8 Task 9B: an apex climax must out-tank every normal encounter of its region.
	for region_key in boss_min_hp.keys():
		var boss_floor := float(boss_min_hp[region_key])
		var normal_ceiling := float(normal_max_hp.get(region_key, 0.0))
		if boss_floor <= normal_ceiling:
			failures.append("region '%s' apex rival_hp %.1f is not above every non-boss rival_hp %.1f" % [str(region_key), boss_floor, normal_ceiling])

	# Every origin must be able to reach an apex climax, and the full graph must be
	# reachable from the four roots with zero orphans.
	var all_reached: Dictionary = {}
	for origin_key in mgr.origins.keys():
		var start_node := str((mgr.origins[origin_key] as Dictionary).get("start_node", ""))
		if not mgr.node_exists(start_node):
			failures.append("origin '%s' start_node '%s' is missing" % [str(origin_key), start_node])
			continue
		var reached := _bfs_reach(mgr, start_node)
		for node_key in reached.keys():
			all_reached[node_key] = true
		var boss_reached := false
		for node_key in reached.keys():
			if bool((mgr.story_nodes[node_key] as Dictionary).get("is_boss_node", false)):
				boss_reached = true
				break
		if not boss_reached:
			failures.append("origin '%s' can never reach an is_boss_node apex encounter" % str(origin_key))
	for node_key in mgr.story_nodes.keys():
		if not all_reached.has(node_key):
			failures.append("node '%s' is unreachable from every origin start_node" % str(node_key))

	# get_node_brief(): defaults to the current node and normalizes every field.
	var current_brief: Dictionary = mgr.get_node_brief()
	if str(current_brief.get("id", "")) != mgr.current_node_id:
		failures.append("get_node_brief() does not default to the current node")
	for key in ["id", "region", "region_name", "rival_name", "rival_hp", "rival_taunt", "is_boss_node", "visited", "defeated"]:
		if not current_brief.has(key):
			failures.append("get_node_brief() is missing '%s'" % key)
	if typeof(current_brief.get("rival_taunt", null)) != TYPE_STRING:
		failures.append("get_node_brief().rival_taunt is not a String")
	if typeof(current_brief.get("is_boss_node", null)) != TYPE_BOOL:
		failures.append("get_node_brief().is_boss_node is not a bool")
	if typeof(current_brief.get("visited", null)) != TYPE_BOOL or typeof(current_brief.get("defeated", null)) != TYPE_BOOL:
		failures.append("get_node_brief().visited/defeated are not bools")
	if typeof(current_brief.get("rival_hp", null)) != TYPE_FLOAT:
		failures.append("get_node_brief().rival_hp is not a float")
	if not bool(current_brief.get("visited", false)):
		failures.append("get_node_brief() does not mark the current node as visited")
	if str(current_brief.get("region_name", "")).is_empty():
		failures.append("get_node_brief() does not resolve a region_name for a valid node")
	if str(current_brief.get("rival_taunt", "")).strip_edges().is_empty():
		failures.append("get_node_brief() dropped the current node's rival_taunt")
	var missing_brief: Dictionary = mgr.get_node_brief("node_not_in_the_graph")
	if str(missing_brief.get("id", "")) != "node_not_in_the_graph":
		failures.append("get_node_brief() did not echo an unknown id")
	if bool(missing_brief.get("is_boss_node", true)) or bool(missing_brief.get("visited", true)) or bool(missing_brief.get("defeated", true)):
		failures.append("get_node_brief() did not return a safe empty brief for an unknown node")

	# An apex brief must carry the boss flag, the taunt and its rival.
	var apex_id := ""
	for node_key in mgr.story_nodes.keys():
		if bool((mgr.story_nodes[node_key] as Dictionary).get("is_boss_node", false)):
			apex_id = str(node_key)
			break
	if apex_id.is_empty():
		failures.append("no apex boss node was found for the brief test")
	else:
		var apex_brief: Dictionary = mgr.get_node_brief(apex_id)
		if not bool(apex_brief.get("is_boss_node", false)):
			failures.append("get_node_brief() does not surface the apex is_boss_node flag")
		if str(apex_brief.get("rival_taunt", "")).strip_edges().is_empty():
			failures.append("get_node_brief() does not surface an apex rival_taunt")
		if str(apex_brief.get("rival_name", "")).is_empty():
			failures.append("get_node_brief() does not surface an apex rival_name")

	# list_undefeated_story_rivals(): normal rivals first, apex bosses last.
	var undefeated_before: Array = mgr.list_undefeated_story_rivals()
	if undefeated_before.is_empty():
		failures.append("list_undefeated_story_rivals() is empty before any defeat")
	var seen_boss := false
	var ordering_ok := true
	for entry in undefeated_before:
		if typeof(entry) != TYPE_DICTIONARY:
			failures.append("list_undefeated_story_rivals() returned a non-dictionary entry")
			continue
		var rival_entry: Dictionary = entry
		for key in ["node_id", "rival_name", "region", "is_boss_node"]:
			if not rival_entry.has(key):
				failures.append("an undefeated rival entry is missing '%s'" % key)
		if bool(rival_entry.get("is_boss_node", false)):
			seen_boss = true
		elif seen_boss:
			ordering_ok = false
	if not ordering_ok:
		failures.append("list_undefeated_story_rivals() does not list normal rivals before apex bosses")
	if not seen_boss:
		failures.append("list_undefeated_story_rivals() never lists an apex boss")

	var summary_before: Dictionary = mgr.get_story_progress_summary()
	if int(summary_before.get("boss_nodes_total", -1)) != boss_total:
		failures.append("boss_nodes_total = %d, expected %d" % [int(summary_before.get("boss_nodes_total", -1)), boss_total])
	if int(summary_before.get("boss_nodes_defeated", -1)) != 0:
		failures.append("a fresh profile reports an apex boss as already defeated")

	# Recording one normal rival defeat shrinks the list and leaves bosses alone.
	var normal_name := ""
	if not undefeated_before.is_empty():
		normal_name = str((undefeated_before[0] as Dictionary).get("rival_name", ""))
	mgr.record_region_victory(0, "A", 21.0, "Profile_1", true, normal_name)
	mgr.record_region_victory(0, "S", 18.0, "Profile_1", true, normal_name)
	var undefeated_after: Array = mgr.list_undefeated_story_rivals()
	if undefeated_after.size() != undefeated_before.size() - 1:
		failures.append("list_undefeated_story_rivals() went from %d to %d entries after one defeat" % [undefeated_before.size(), undefeated_after.size()])
	for entry in undefeated_after:
		if str((entry as Dictionary).get("rival_name", "")) == normal_name:
			failures.append("a defeated rival is still listed as undefeated")
	if int(mgr.get_story_progress_summary().get("boss_nodes_defeated", -1)) != 0:
		failures.append("a normal-rival defeat was counted as an apex boss clear")

	# Recording an apex clear moves boss_nodes_defeated by exactly one.
	var boss_name := str(mgr.get_node_brief(apex_id).get("rival_name", ""))
	mgr.record_region_victory(0, "S", 30.0, "Profile_1", true, boss_name)
	mgr.record_region_victory(0, "S", 22.0, "Profile_1", true, boss_name)
	var summary_after: Dictionary = mgr.get_story_progress_summary()
	if int(summary_after.get("boss_nodes_defeated", -1)) != 1:
		failures.append("boss_nodes_defeated = %d after an apex clear, expected 1" % int(summary_after.get("boss_nodes_defeated", -1)))
	if int(summary_after.get("boss_nodes_total", -1)) != boss_total:
		failures.append("an apex clear changed boss_nodes_total")
	for key in ["visited_count", "total_nodes", "rivals_defeated_count", "regions_cleared", "completion_pct", "current_region_name"]:
		if not summary_after.has(key):
			failures.append("get_story_progress_summary() dropped the existing '%s' key" % key)

	# --- V8 Task 9B: origin campaign overview --------------------------------
	var overview: Array = mgr.get_origin_campaign_overview()
	if overview.size() != 4:
		failures.append("get_origin_campaign_overview() expected 4 origin entries, got %d" % overview.size())
	var seen_origins: Dictionary = {}
	for entry in overview:
		if typeof(entry) != TYPE_DICTIONARY:
			failures.append("get_origin_campaign_overview() returned a non-dictionary entry")
			continue
		var origin_entry: Dictionary = entry
		var origin_id := str(origin_entry.get("origin_id", ""))
		if seen_origins.has(origin_id):
			failures.append("get_origin_campaign_overview() listed origin '%s' twice" % origin_id)
		seen_origins[origin_id] = true
		if not mgr.origins.has(origin_id):
			failures.append("get_origin_campaign_overview() invented origin '%s'" % origin_id)
			continue
		var authored_origin: Dictionary = mgr.origins[origin_id]
		if str(origin_entry.get("title", "")) != str(authored_origin.get("title", "")):
			failures.append("origin '%s' overview title does not match the authored title" % origin_id)
		if str(origin_entry.get("start_node", "")) != str(authored_origin.get("start_node", "")):
			failures.append("origin '%s' overview start_node does not match the authored start_node" % origin_id)
		if str(origin_entry.get("start_region_name", "")).is_empty():
			failures.append("origin '%s' overview has no start_region_name" % origin_id)
		if typeof(origin_entry.get("start_region", null)) != TYPE_INT:
			failures.append("origin '%s' overview start_region is not an int" % origin_id)
		if typeof(origin_entry.get("boss_nodes_reachable", null)) != TYPE_INT:
			failures.append("origin '%s' overview boss_nodes_reachable is not an int" % origin_id)
		if int(origin_entry.get("boss_nodes_reachable", 0)) < 1:
			failures.append("origin '%s' overview reaches no apex boss" % origin_id)
		if bool(origin_entry.get("is_active", false)) != (origin_id == mgr.active_origin_id):
			failures.append("origin '%s' overview is_active flag is wrong" % origin_id)
	for origin_expected in ["Profile_1", "Profile_2", "Profile_3", "Profile_4"]:
		if not seen_origins.has(origin_expected):
			failures.append("get_origin_campaign_overview() skipped '%s'" % origin_expected)

	# The active flag tracks a real origin switch, and nothing else moves.
	mgr.select_origin("Profile_3")
	if str(mgr.active_origin_id) != "Profile_3":
		failures.append("select_origin() did not adopt Profile_3 for the overview check")
	var switched: Array = mgr.get_origin_campaign_overview()
	var active_count := 0
	for entry in switched:
		var switched_entry: Dictionary = entry
		var switched_active := bool(switched_entry.get("is_active", false))
		if switched_active:
			active_count += 1
		if switched_active != (str(switched_entry.get("origin_id", "")) == "Profile_3"):
			failures.append("the origin overview did not move the active flag to Profile_3")
		if int(switched_entry.get("boss_nodes_reachable", 0)) < 1:
			failures.append("origin '%s' lost its reachable apex boss after a switch" % str(switched_entry.get("origin_id", "")))
	if active_count != 1:
		failures.append("the origin overview reports %d active origins, expected exactly 1" % active_count)

	# --- V8 Task 9B: next recommended node -----------------------------------
	mgr.select_origin("Profile_1")
	var recommendation: Dictionary = mgr.get_next_recommended_node()
	var recommended_id := str(recommendation.get("id", ""))
	if recommended_id.is_empty():
		failures.append("get_next_recommended_node() returned {} while rivals remain")
	elif not mgr.node_exists(recommended_id):
		failures.append("get_next_recommended_node() returned unknown node '%s'" % recommended_id)
	elif bool(recommendation.get("defeated", true)):
		failures.append("get_next_recommended_node() recommended an already defeated rival")
	for key in ["id", "region", "region_name", "rival_name", "rival_hp", "rival_taunt", "is_boss_node", "visited", "defeated"]:
		if not recommendation.has(key):
			failures.append("get_next_recommended_node() is missing the brief field '%s'" % key)
	# Defeating the recommended rival must move the recommendation forward.
	var first_recommended := recommended_id
	mgr.record_region_victory(0, "S", 15.0, "Profile_1", true, str(recommendation.get("rival_name", "")))
	var moved: Dictionary = mgr.get_next_recommended_node()
	if str(moved.get("id", "")) == first_recommended:
		failures.append("get_next_recommended_node() kept recommending defeated node '%s'" % first_recommended)
	if str(moved.get("id", "")).is_empty():
		failures.append("get_next_recommended_node() emptied out before every rival was defeated")
	if bool(moved.get("defeated", true)):
		failures.append("get_next_recommended_node() recommended a defeated rival after an update")
	# With every authored rival defeated the recommendation must collapse to {}.
	for remaining_entry in mgr.list_undefeated_story_rivals():
		var remaining_name := str((remaining_entry as Dictionary).get("rival_name", ""))
		if not remaining_name.is_empty():
			mgr.story_rivals_defeated.append(remaining_name)
	if not mgr.list_undefeated_story_rivals().is_empty():
		failures.append("the gate could not mark every story rival as defeated")
	var exhausted: Dictionary = mgr.get_next_recommended_node()
	if not exhausted.is_empty():
		failures.append("get_next_recommended_node() still recommends something with every rival defeated")
	_drop_manager(mgr)
	_restore_profile(backup)

func _bfs_reach(mgr, start_node: String) -> Dictionary:
	var reached: Dictionary = {}
	if start_node.is_empty() or not mgr.node_exists(start_node):
		return reached
	reached[start_node] = true
	var frontier: Array[String] = [start_node]
	while not frontier.is_empty():
		var current_id: String = frontier.pop_front()
		var authored: Dictionary = mgr.story_nodes.get(current_id, {})
		var choices = authored.get("choices", [])
		if typeof(choices) != TYPE_ARRAY:
			continue
		for choice in choices:
			if typeof(choice) != TYPE_DICTIONARY:
				continue
			var next_id := str((choice as Dictionary).get("next", ""))
			if next_id.is_empty() or reached.has(next_id) or not mgr.node_exists(next_id):
				continue
			reached[next_id] = true
			frontier.append(next_id)
	return reached

# --- V8 Task 11: atmosphere presets, apex lookup & choice previews -----------
func _check_arena_atmosphere() -> void:
	var backup := _backup_profile()
	_write_profile(JSON.stringify({"tuning": {"enemy_damage": 63.0}}))
	var mgr = _new_manager()
	if mgr == null:
		_restore_profile(backup)
		return
	var horizon_colors: Dictionary = {}
	var accent_colors: Dictionary = {}
	for region in range(3):
		var atmosphere: Dictionary = mgr.get_region_atmosphere(region)
		if int(atmosphere.get("region_idx", -1)) != region:
			failures.append("get_region_atmosphere(%d).region_idx is wrong" % region)
		if str(atmosphere.get("region_name", "")) != str(mgr.REGION_ORDER[region]):
			failures.append("get_region_atmosphere(%d).region_name does not match REGION_ORDER" % region)
		for key in ["sky_top", "sky_horizon", "sky_ground", "sun_color", "ambient_color", "fog_color", "hud_accent"]:
			if typeof(atmosphere.get(key, null)) != TYPE_COLOR:
				failures.append("get_region_atmosphere(%d).%s is not a Color" % [region, key])
		for key in ["sun_energy", "ambient_energy", "fog_density"]:
			if typeof(atmosphere.get(key, null)) != TYPE_FLOAT:
				failures.append("get_region_atmosphere(%d).%s is not a float" % [region, key])
		var sun_energy := float(atmosphere.get("sun_energy", -1.0))
		if sun_energy < 0.65 or sun_energy > 1.55:
			failures.append("get_region_atmosphere(%d).sun_energy %.3f is outside 0.65..1.55" % [region, sun_energy])
		var ambient_energy := float(atmosphere.get("ambient_energy", -1.0))
		if ambient_energy < 0.25 or ambient_energy > 0.65:
			failures.append("get_region_atmosphere(%d).ambient_energy %.3f is outside 0.25..0.65" % [region, ambient_energy])
		var fog_density := float(atmosphere.get("fog_density", -1.0))
		if fog_density < 0.002 or fog_density > 0.020:
			failures.append("get_region_atmosphere(%d).fog_density %.4f is outside 0.002..0.020" % [region, fog_density])
		horizon_colors[str(atmosphere.get("sky_horizon", Color.BLACK))] = region
		accent_colors[str(atmosphere.get("hud_accent", Color.BLACK))] = region
	if horizon_colors.size() != 3:
		failures.append("the 3 regions do not have distinct sky_horizon colours")
	if accent_colors.size() != 3:
		failures.append("the 3 regions do not have distinct hud_accent colours")

	# Out-of-range requests must fall back to region 0, never to the last preset.
	var fallback: Dictionary = mgr.get_region_atmosphere(99)
	if int(fallback.get("region_idx", -1)) != 0:
		failures.append("get_region_atmosphere(99) did not fall back to region 0")
	if str(fallback.get("region_name", "")) != str(mgr.get_region_atmosphere(0).get("region_name", "")):
		failures.append("get_region_atmosphere(99) does not match the region 0 preset")
	if int(mgr.get_region_atmosphere(-5).get("region_idx", -1)) != 0:
		failures.append("get_region_atmosphere(-5) did not fall back to region 0")

	# Regional apex lookup: exactly the 3 authored climax bosses.
	var expect_hp: Array[float] = [2450.0, 2750.0, 3100.0]
	for region in range(3):
		var apex: Dictionary = mgr.get_region_apex_node(region)
		if apex.is_empty():
			failures.append("get_region_apex_node(%d) returned {} for an authored region" % region)
			continue
		if not bool(apex.get("is_boss_node", false)):
			failures.append("get_region_apex_node(%d) is not flagged is_boss_node" % region)
		if str(apex.get("region", "")) != str(mgr.REGION_ORDER[region]):
			failures.append("get_region_apex_node(%d) resolved a node from the wrong region" % region)
		if str(apex.get("id", "")).is_empty() or not mgr.node_exists(str(apex.get("id", ""))):
			failures.append("get_region_apex_node(%d) returned an unknown node id" % region)
		var apex_hp := float(apex.get("rival_hp", 0.0))
		if not is_equal_approx(apex_hp, expect_hp[region]):
			failures.append("get_region_apex_node(%d) rival_hp %.1f, expected %.1f" % [region, apex_hp, expect_hp[region]])
		if str(apex.get("rival_taunt", "")).strip_edges().is_empty():
			failures.append("get_region_apex_node(%d) lost its rival_taunt" % region)
	if not (mgr.get_region_apex_node(-1) as Dictionary).is_empty():
		failures.append("get_region_apex_node(-1) must return {}")
	if not (mgr.get_region_apex_node(3) as Dictionary).is_empty():
		failures.append("get_region_apex_node(3) must return {}")

	# Choice previews mirror the current node's outgoing choices.
	mgr.select_origin("Profile_1")
	var current_choices: Array = mgr.get_current_node().get("choices", [])
	var preview: Array = mgr.get_current_choices_preview()
	if preview.size() != current_choices.size():
		failures.append("get_current_choices_preview() returned %d entries for %d choices" % [preview.size(), current_choices.size()])
	var preview_by_target: Dictionary = {}
	for entry in preview:
		if typeof(entry) != TYPE_DICTIONARY:
			failures.append("get_current_choices_preview() returned a non-dictionary entry")
			continue
		var preview_entry: Dictionary = entry
		for key in ["choice_index", "label", "target_id", "region", "region_name", "rival_name", "rival_hp", "is_boss_node", "visited", "defeated", "badge"]:
			if not preview_entry.has(key):
				failures.append("a choice preview is missing '%s'" % key)
		if typeof(preview_entry.get("choice_index", null)) != TYPE_INT:
			failures.append("a choice preview choice_index is not an int")
		if typeof(preview_entry.get("label", null)) != TYPE_STRING or str(preview_entry.get("label", "")).is_empty():
			failures.append("a choice preview has no label")
		if typeof(preview_entry.get("badge", null)) != TYPE_STRING:
			failures.append("a choice preview badge is not a String")
		if typeof(preview_entry.get("rival_hp", null)) != TYPE_FLOAT:
			failures.append("a choice preview rival_hp is not a float")
		if typeof(preview_entry.get("is_boss_node", null)) != TYPE_BOOL:
			failures.append("a choice preview is_boss_node is not a bool")
		var target_id := str(preview_entry.get("target_id", ""))
		if not mgr.node_exists(target_id):
			failures.append("a choice preview points at unknown node '%s'" % target_id)
			continue
		var target_brief: Dictionary = mgr.get_node_brief(target_id)
		if str(preview_entry.get("rival_name", "")) != str(target_brief.get("rival_name", "")):
			failures.append("a choice preview rival_name does not match its target brief")
		if str(preview_entry.get("region_name", "")) != str(target_brief.get("region_name", "")):
			failures.append("a choice preview region_name does not match its target brief")
		if not is_equal_approx(float(preview_entry.get("rival_hp", 0.0)), float(target_brief.get("rival_hp", 0.0))):
			failures.append("a choice preview rival_hp does not match its target brief")
		preview_by_target[target_id] = preview_entry
		var preview_index := int(preview_entry.get("choice_index", -1))
		if preview_index < 0 or preview_index >= current_choices.size():
			failures.append("a choice preview choice_index is out of range")
		elif str((current_choices[preview_index] as Dictionary).get("next", "")) != target_id:
			failures.append("a choice preview choice_index does not match the authored choice order")

	# The badge must flip to CLEARED once that target's rival is recorded.
	var cleared_target := ""
	for target_key in preview_by_target.keys():
		var candidate: Dictionary = preview_by_target[target_key]
		if str(candidate.get("badge", "")) == "NEW":
			cleared_target = str(target_key)
			break
	if cleared_target.is_empty():
		failures.append("no NEW choice preview was available to test the CLEARED badge")
	else:
		var cleared_brief: Dictionary = mgr.get_node_brief(cleared_target)
		mgr.record_region_victory(0, "A", 19.0, "Profile_1", true, str(cleared_brief.get("rival_name", "")))
		var updated: Array = mgr.get_current_choices_preview()
		var found_cleared := false
		for entry in updated:
			var updated_entry: Dictionary = entry
			if str(updated_entry.get("target_id", "")) != cleared_target:
				continue
			found_cleared = true
			if str(updated_entry.get("badge", "")) != "CLEARED":
				failures.append("the choice preview badge did not flip to CLEARED after the defeat")
			if not bool(updated_entry.get("defeated", false)):
				failures.append("the choice preview defeated flag did not follow the recorded defeat")
		if not found_cleared:
			failures.append("the cleared choice preview disappeared from the list")

	# An undefeated apex choice must be badged APEX, not NEW.
	mgr.current_node_id = "node_cathedral_choir_nave"
	var apex_preview: Array = mgr.get_current_choices_preview()
	var apex_badges := 0
	for entry in apex_preview:
		var apex_entry: Dictionary = entry
		if not bool(apex_entry.get("is_boss_node", false)):
			continue
		apex_badges += 1
		if str(apex_entry.get("badge", "")) != "APEX":
			failures.append("a choice preview pointing at an apex boss is not badged APEX")
	if apex_badges < 1:
		failures.append("the choir nave preview does not expose its apex choice")
	_drop_manager(mgr)
	_restore_profile(backup)

# --- Wave 3: Semi-Procedural 5-Chamber "Ink Labyrinth" Mode -------------------
# The six handcrafted chamber templates ship as authored data; this gate checks
# the schema (>= 6 entries, valid regions/room types, at least one APEX room)
# and then runs a deterministic 5-chamber progression from start to completion.
func _check_labyrinth() -> void:
	var rooms: Array = parsed_get_rooms()
	if rooms.is_empty():
		failures.append("labyrinth_rooms is missing from the story document")
		return
	if rooms.size() < 6:
		failures.append("labyrinth_rooms has %d entries, expected at least 6" % rooms.size())
	var valid_types: Array[String] = ["DUEL", "PILLAR_TRIAL", "MANA_SHRINE", "APEX_BOSS"]
	var regions: Dictionary = {}
	var types: Dictionary = {}
	var apex_count := 0
	var seen_ids: Dictionary = {}
	for entry in rooms:
		if typeof(entry) != TYPE_DICTIONARY:
			failures.append("a labyrinth room is not an object")
			continue
		var room: Dictionary = entry
		var room_id := _text(room, "id")
		if room_id.is_empty():
			failures.append("a labyrinth room has no id")
		elif seen_ids.has(room_id):
			failures.append("labyrinth room id '%s' is duplicated" % room_id)
		seen_ids[room_id] = true
		var region := _int(room, "region")
		if region < 0 or region > 2:
			failures.append("labyrinth room '%s' region %d is outside 0..2" % [room_id, region])
		else:
			regions[region] = true
		var room_type := _text(room, "room_type")
		if not valid_types.has(room_type):
			failures.append("labyrinth room '%s' has invalid room_type '%s'" % [room_id, room_type])
		else:
			types[room_type] = true
		var tier := _int(room, "rival_tier")
		if tier < 1 or tier > 3:
			failures.append("labyrinth room '%s' rival_tier %d is outside 1..3" % [room_id, tier])
		# Every required key must be a non-empty string / integer pair.
		for key in ["title", "modifier", "reward_desc"]:
			if not room.has(key) or str(room.get(key, "")).is_empty():
				failures.append("labyrinth room '%s' is missing '%s'" % [room_id, key])
		if room_type == "APEX_BOSS":
			apex_count += 1
	if regions.size() < 1:
		failures.append("labyrinth_rooms do not cover any region 0..2")
	if not types.has("APEX_BOSS"):
		failures.append("labyrinth_rooms has no APEX_BOSS room")
	if apex_count < 1:
		failures.append("labyrinth_rooms has no APEX_BOSS entry")
	# The six authored templates must all be present, in any order.
	var expected: Array[String] = [
		"sunken_eclipse_basin", "white_temple_approach", "blame_pillar_nave",
		"broken_viaduct", "crimson_mana_shrine", "sanctum_gilded_veil",
	]
	for want in expected:
		if not seen_ids.has(str(want)):
			failures.append("labyrinth_rooms is missing the authored chamber '%s'" % str(want))
	# The loader must accept the document and expose exactly the valid rooms.
	var mgr = load("res://world_story.gd").new()
	if not mgr.load_story_data():
		failures.append("world_story.gd could not load the story document")
		_drop_manager(mgr)
		return
	if not bool(mgr.labyrinth_schema_ok):
		failures.append("world_story rejected its own labyrinth_rooms schema")
	if int(mgr.labyrinth_rooms.size()) != rooms.size():
		failures.append("labyrinth_rooms loaded %d, the document has %d" % [mgr.labyrinth_rooms.size(), rooms.size()])
	if not mgr.labyrinth_rooms.any(func(r): return str(r.get("id", "")) == "sanctum_gilded_veil"):
		failures.append("the APEX chamber did not survive labyrinth_rooms loading")
	_drop_manager(mgr)
	_check_labyrinth_progression()

func parsed_get_rooms() -> Array:
	var raw := FileAccess.get_file_as_string(STORY_PATH)
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	var rooms = parsed.get("labyrinth_rooms", [])
	return rooms if typeof(rooms) == TYPE_ARRAY else []

func _text(d: Dictionary, key: String) -> String:
	var v = d.get(key, "")
	return str(v) if typeof(v) == TYPE_STRING else ("" if v == null else str(v))

func _int(d: Dictionary, key: String) -> int:
	var v = d.get(key, 0)
	if typeof(v) == TYPE_INT:
		return int(v)
	if typeof(v) == TYPE_FLOAT:
		return int(v)
	if typeof(v) == TYPE_STRING and str(v).is_valid_int():
		return int(v)
	return -999

# --- Wave 3: deterministic 5-chamber progression ------------------------------
# Start, then exactly 4 advances: chamber 5 must be the APEX room and the run
# must complete with every choice valid and no room skipped or repeated.
func _check_labyrinth_progression() -> void:
	var mgr = load("res://world_story.gd").new()
	if not mgr.load_story_data() or not mgr.labyrinth_schema_ok:
		failures.append("labyrinth progression: the manager could not load the templates")
		_drop_manager(mgr)
		return
	var apex_id := ""
	for r in mgr.labyrinth_rooms:
		if str((r as Dictionary).get("room_type", "")) == "APEX_BOSS":
			apex_id = str((r as Dictionary).get("id", ""))
			break
	var start: Dictionary = mgr.start_labyrinth_run(4242)
	if not bool(start.get("ok", false)) and not start.is_empty() and not start.has("ok"):
		# start_labyrinth_run returns the status; a successful start reports active.
		pass
	if not bool(start.get("active", false)):
		failures.append("start_labyrinth_run() did not open an active run")
		_drop_manager(mgr)
		return
	if int(start.get("chamber", 0)) != 1:
		failures.append("start_labyrinth_run() opened on chamber %d, expected 1" % int(start.get("chamber", -1)))
	if int(start.get("total_chambers", 0)) != 5:
		failures.append("start_labyrinth_run() reports %d chambers, expected 5" % int(start.get("total_chambers", 0)))
	if int(start.get("choices", []).size()) != 2:
		failures.append("chamber 1 presents %d choices, expected 2" % int(start.get("choices", []).size()))
	var path: Array = []
	var chamber := 1
	while true:
		if int(start.get("chamber", 0)) != chamber:
			failures.append("chamber counter drifted to %d while expecting %d" % [int(start["chamber"]), chamber])
			break
		if start["current_room"].is_empty():
			failures.append("chamber %d has no current_room" % chamber)
			break
		var room: Dictionary = start["current_room"]
		if not mgr.labyrinth_rooms.any(func(r): return str((r as Dictionary).get("id", "")) == str(room.get("id", ""))):
			failures.append("chamber %d room '%s' is not in labyrinth_rooms" % [chamber, room.get("id", "")])
		path.append(str(room.get("id", "")))
		if bool(start.get("completed", false)):
			break
		if chamber >= 5:
			failures.append("the run is still active at chamber 5")
			break
		var next: Dictionary = mgr.advance_labyrinth_room(chamber % 2)
		if not bool(next.get("ok", false)):
			failures.append("advance_labyrinth_room(%d) failed at chamber %d: %s" % [chamber % 2, chamber, str(next.get("reason", ""))])
			break
		if bool(next.get("completed", false)) != (chamber == 4):
			failures.append("chamber %d reported completed=%s, expected %s" % [chamber, str(bool(next.get("completed", false))), str(chamber == 4)])
		start = next
		chamber += 1
		if not bool(start.get("active", false)) and not bool(start.get("completed", false)):
			failures.append("the run went inactive without completing at chamber %d" % chamber)
	if int(start.get("chamber", -1)) != 5 and not bool(start.get("completed", false)):
		failures.append("the progression did not reach chamber 5 (stopped at %d)" % int(start.get("chamber", -1)))
	if not bool(start.get("completed", false)):
		failures.append("the deterministic run did not complete after 4 advances")
	if not bool(start.get("completed", false)) and bool(start.get("active", false)):
		failures.append("the run is still active after 4 advances")
	if not str(start.get("current_room", {}).get("room_type", "")) == "APEX_BOSS":
		failures.append("chamber 5 is not the APEX room (got '%s')" % str(start.get("current_room", {}).get("room_type", "")))
	if not str(start.get("current_room", {}).get("id", "")) == apex_id:
		failures.append("chamber 5 is '%s', expected the authored APEX room '%s'" % [str(start.get("current_room", {}).get("id", "")), apex_id])
	# Four non-final chambers are walked into, then the choice that enters
	# chamber 5 closes the run. The run stops as soon as the APEX chamber is
	# entered, so the path is 5 distinct chambers and the APEX room appears
	# exactly once, at the end.
	var cleared: Array = start.get("cleared_ids", [])
	if int(cleared.size()) != 4:
		failures.append("cleared_ids = %d after 5 chambers, expected the 4 pre-apex rooms" % int(cleared.size()))
	if str(start["current_room"].get("id", "")) != apex_id:
		failures.append("the completed run is standing in '%s', expected the APEX room '%s'" % [str(start["current_room"].get("id", "")), apex_id])
	# The path is the 5 chambers the player stood in: chamber 1..5, with the APEX
	# room only at the end and no chamber visited twice.
	if path.size() != 5:
		failures.append("the progression visited %d chambers, expected 5" % path.size())
	else:
		var uniq: Dictionary = {}
		for i in range(path.size()):
			var id: String = str(path[i])
			if uniq.has(id):
				failures.append("the progression visited '%s' twice" % id)
			uniq[id] = true
		if not uniq.has(apex_id):
			failures.append("the progression never reached the APEX room")
	# A bad choice index must be rejected and must not advance the run.
	var frozen: Dictionary = mgr.start_labyrinth_run(99)
	var before: String = str((frozen.get("current_room", {}) as Dictionary).get("id", ""))
	var bad: Dictionary = mgr.advance_labyrinth_room(2)
	if bool(bad.get("ok", false)):
		failures.append("advance_labyrinth_room(2) was accepted on a two-choice chamber")
	if str(frozen["current_room"].get("id", "")) != before:
		failures.append("a rejected choice still changed the current room")
	# Reusing the same seed must reproduce the same first pair.
	var a: Dictionary = mgr.start_labyrinth_run(2024)
	mgr.advance_labyrinth_room(0)
	var first_pair: Array = a["choices"]
	var b: Dictionary = mgr.start_labyrinth_run(2024)
	mgr.advance_labyrinth_room(0)
	if first_pair.size() != 2:
		failures.append("the seeded first pair is not two choices")
	elif str(first_pair[0].get("id", "")) != str(b["choices"][0].get("id", "")) or str(first_pair[1].get("id", "")) != str(b["choices"][1].get("id", "")):
		failures.append("the same seed did not reproduce the same first pair")
	_drop_manager(mgr)

# --- V8 Task 7: profile sandbox helpers --------------------------------------
func _new_manager():
	var mgr = load("res://world_story.gd").new()
	open_managers.append(mgr)
	if not mgr.load_story_data():
		failures.append("world_story could not load res://data/story_nodes.json")
		_drop_manager(mgr)
		return null
	mgr.load_state()
	return mgr

func _drop_manager(mgr) -> void:
	if mgr == null:
		return
	open_managers.erase(mgr)
	if is_instance_valid(mgr):
		mgr.free()

func _report_leaked_managers() -> void:
	if open_managers.is_empty():
		return
	failures.append("%d world_story instance(s) were never freed" % open_managers.size())
	for mgr in open_managers:
		if is_instance_valid(mgr):
			mgr.free()
	open_managers.clear()

func _backup_profile() -> Dictionary:
	var had := FileAccess.file_exists(PROFILE_PATH)
	return {"had": had, "text": FileAccess.get_file_as_string(PROFILE_PATH) if had else ""}

func _restore_profile(backup: Dictionary) -> void:
	if bool(backup.get("had", false)):
		var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(str(backup.get("text", "")))
			f.close()
	elif FileAccess.file_exists(PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE_PATH))

func _write_profile(text: String) -> void:
	var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()

# --- V10 Wave 4: canonical frame-data schema gate ----------------------------
# data/frame_data.json is the shared frame-math source Chrome and Firefox both
# read. This gate proves the file parses, covers all 13 clips, and that every
# derived column (frame advantage + tempo band) is internally consistent - so a
# hand-edited number can never ship a clip whose recovery silently disagrees
# with its own frame advantage.
const FRAME_DATA_PATH := "res://data/frame_data.json"
const FRAME_CLIPS: Array[String] = [
	"idle", "slash_up", "slash_down", "slash_side", "guard_sway", "run_stride",
	"dash_lunge", "hit_recoil", "ko_collapse", "feint_snap", "cleave_arc",
	"air_slam", "awaken_roar",
]
const FRAME_INT_FIELDS: Array[String] = [
	"startup", "active", "recovery", "cancel_start", "cancel_end", "hitstun",
	"blockstun", "frame_adv_hit", "frame_adv_block", "invuln_start", "invuln_end",
	"tempo_band",
]

func _check_frame_data_schema() -> void:
	var raw := FileAccess.get_file_as_string(FRAME_DATA_PATH)
	if raw.is_empty():
		failures.append("data/frame_data.json is missing or empty")
		return
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		failures.append("data/frame_data.json is not a JSON object")
		return
	var doc: Dictionary = parsed
	if not doc.has("schema_version"):
		failures.append("frame_data.json is missing 'schema_version'")
	elif int(doc["schema_version"]) != 1:
		failures.append("frame_data.json schema_version %s has no loader (expected 1)" % str(doc["schema_version"]))
	if not doc.has("tempo_band_ms"):
		failures.append("frame_data.json is missing 'tempo_band_ms'")
	elif int(doc["tempo_band_ms"]) <= 0:
		failures.append("frame_data.json tempo_band_ms must be > 0")
	if not doc.has("clips") or typeof(doc.get("clips", null)) != TYPE_DICTIONARY:
		failures.append("frame_data.json is missing a 'clips' object")
		return
	var clips: Dictionary = doc["clips"]
	if clips.size() != FRAME_CLIPS.size():
		failures.append("frame_data.json has %d clips, expected %d" % [clips.size(), FRAME_CLIPS.size()])
	for wanted in FRAME_CLIPS:
		if not clips.has(wanted):
			failures.append("frame_data.json is missing clip '%s'" % wanted)
	for known in clips.keys():
		if not FRAME_CLIPS.has(str(known)):
			failures.append("frame_data.json has unknown clip '%s'" % str(known))
	for clip_id in FRAME_CLIPS:
		if not clips.has(clip_id):
			continue
		if typeof(clips[clip_id]) != TYPE_DICTIONARY:
			failures.append("frame_data.json clip '%s' is not an object" % clip_id)
			continue
		var entry: Dictionary = clips[clip_id]
		var label := "frame_data.json clip '%s'" % clip_id
		var complete := true
		for fld in FRAME_INT_FIELDS:
			if not entry.has(fld):
				failures.append("%s is missing '%s'" % [label, fld])
				complete = false
			elif not (typeof(entry[fld]) == TYPE_INT or typeof(entry[fld]) == TYPE_FLOAT):
				failures.append("%s.%s must be a number" % [label, fld])
				complete = false
		if not complete:
			continue
		var su := int(entry["startup"])
		var ac := int(entry["active"])
		var rc := int(entry["recovery"])
		var cs := int(entry["cancel_start"])
		var ce := int(entry["cancel_end"])
		var hs := int(entry["hitstun"])
		var bs := int(entry["blockstun"])
		var fah := int(entry["frame_adv_hit"])
		var fab := int(entry["frame_adv_block"])
		var ivs := int(entry["invuln_start"])
		var ive := int(entry["invuln_end"])
		var band := int(entry["tempo_band"])
		if su < 0 or ac < 0 or rc < 0 or hs < 0 or bs < 0:
			failures.append("%s has a negative frame count" % label)
		if cs < 0 or ce < cs:
			failures.append("%s cancel window %d..%d is inverted" % [label, cs, ce])
		if ce > su + ac + rc:
			failures.append("%s cancel_end %d exceeds startup+active+recovery %d" % [label, ce, su + ac + rc])
		if ivs < 0 or ive < ivs:
			failures.append("%s invuln window %d..%d is inverted" % [label, ivs, ive])
		if fah != hs - (ac + rc):
			failures.append("%s frame_adv_hit %d != hitstun %d - (active %d + recovery %d)" % [label, fah, hs, ac, rc])
		if fab != bs - (ac + rc):
			failures.append("%s frame_adv_block %d != blockstun %d - (active %d + recovery %d)" % [label, fab, bs, ac, rc])
		if band != int(round(float(fah) / 7.0)):
			failures.append("%s tempo_band %d != round(frame_adv_hit / 7.0)" % [label, band])

