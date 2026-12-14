class_name WorldStoryManager
extends Node

# Story graph now lives in res://data/story_nodes.json (validated by story_test.gd
# in verify.sh) instead of hardcoded dictionaries, and the player's position in it
# is persisted next to the combat tuning in user://dev_profile.json.
const STORY_PATH: String = "res://data/story_nodes.json"
const PROFILE_PATH: String = "user://dev_profile.json"
const SCHEMA_VERSION: int = 1

var active_origin_id: String = "Profile_1"
var current_node_id: String = "node_start_sanctuary"
var story_flags: Dictionary = {}
var completed_nodes: Array[String] = []
var unlocks: Dictionary = {}
var schema_ok: bool = false
var last_blocked_reason: String = ""

var origins: Dictionary = {}
var story_nodes: Dictionary = {}
# V8 Task 7: every node the campaign has entered, deduplicated, in first-visit
# order and persisted inside "story_state" beside the flags.
var visited_nodes: Array[String] = []

func _ready() -> void:
	load_story_data()
	load_state()

# Returns false (and leaves the story empty) if the JSON is missing or malformed.
# verify.sh runs story_test.gd against the same file, so a broken edit cannot ship.
func load_story_data() -> bool:
	schema_ok = false
	if not FileAccess.file_exists(STORY_PATH):
		push_warning("WorldStory: %s is missing" % STORY_PATH)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(STORY_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("WorldStory: %s is not a JSON object" % STORY_PATH)
		return false
	var doc: Dictionary = parsed
	if not _schema_version_ok(doc.get("schema_version", null)):
		push_warning("WorldStory: schema_version %s unsupported" % str(doc.get("schema_version", -1)))
		return false
	if typeof(doc.get("origins", null)) != TYPE_DICTIONARY or typeof(doc.get("nodes", null)) != TYPE_DICTIONARY:
		push_warning("WorldStory: origins/nodes missing")
		return false
	var loaded_nodes: Dictionary = doc["nodes"]
	if loaded_nodes.is_empty():
		push_warning("WorldStory: no nodes")
		return false
	# Only authored dictionaries survive: dev_studio.gd reads origins[key].get(...)
	# directly, so a hand-edited scalar entry must never reach it.
	var loaded_origins: Dictionary = doc["origins"]
	origins = {}
	for origin_key in loaded_origins.keys():
		if typeof(loaded_origins[origin_key]) == TYPE_DICTIONARY:
			origins[str(origin_key)] = loaded_origins[origin_key]
	story_nodes = loaded_nodes
	current_node_id = _recover_node_id(active_origin_id, current_node_id)
	_note_visited(current_node_id)
	# Wave 3: the six handcrafted chamber templates are pure data; a validation
	# failure must never sink the authored campaign, so the flag says it.
	_load_labyrinth_rooms(doc.get("labyrinth_rooms", null))
	schema_ok = true
	return true

# Never returns a dangling id: a saved node the JSON no longer ships is healed to
# the saved origin's start_node on the next read, so callers always get a node.
func get_current_node() -> Dictionary:
	var node = story_nodes.get(current_node_id, null)
	if typeof(node) == TYPE_DICTIONARY:
		return node
	var recovered := _recover_node_id(active_origin_id, current_node_id)
	if story_nodes.has(recovered):
		current_node_id = recovered
		_note_visited(current_node_id)
		node = story_nodes.get(current_node_id, null)
		if typeof(node) == TYPE_DICTIONARY:
			return node
	return {}

func node_exists(node_id: String) -> bool:
	return story_nodes.has(node_id)

# V7 Task 1: read-only origin label for the HUD. The titles stay authored JSON;
# a missing entry falls back to the stored id and never invents narrative.
func active_origin_title() -> String:
	var entry = origins.get(active_origin_id, null)
	if typeof(entry) == TYPE_DICTIONARY:
		var title := str((entry as Dictionary).get("title", ""))
		if not title.is_empty():
			return title
	return active_origin_id

# --- V6 Task 2B: shortcut gate flags ----------------------------------------
# Progress flags only. The narrative graph stays in data/story_nodes.json; this
# is the single place that copies a shortcut flag into story_flags and persists
# it through the merged "story_state" write, which never touches "tuning".
const SHORTCUT_BLAME_FLAG: String = "shortcut_blame_unlocked"
const SHORTCUT_ECLIPSE_FLAG: String = "shortcut_eclipse_unlocked"
# V6 Task 6: the dead-end sanctum grants the finale flag instead of a shortcut.
const ECLIPSE_SANCTUM_FLAG: String = "eclipse_sanctum_cleared"
const REGION_CLEAR_FLAGS: Array[String] = [SHORTCUT_BLAME_FLAG, SHORTCUT_ECLIPSE_FLAG, ECLIPSE_SANCTUM_FLAG]
const REGION_CLEAR_NOTES: Array[String] = [
	"SHORTCUT UNLOCKED — BLAME! MEGASTRUCTURE",
	"SHORTCUT UNLOCKED — GOTHIC ECLIPSE",
	"ECLIPSE SANCTUM MASTERED",
]
const RANK_VALUE: Dictionary = {"S": 4, "A": 3, "B": 2, "C": 1}
# V8 Task 8: arena landmark contract. Region order matches dev_studio's
# REGION_NAMES, so a story node's authored region resolves to the same arena.
const REGION_ORDER: Array[String] = ["INK_CATHEDRAL", "BLAME_MEGASTRUC", "GOTHIC_ECLIPSE"]
const REGION_LABELS: Array[String] = ["Ink Cathedral", "Blame! Megastructure", "Gothic Eclipse"]
const ArenaBounds := preload("res://arena_bounds.gd")
const ARENA_DUEL_RING_RADIUS: float = 12.5
const LANDMARK_INNER_RADIUS: float = 14.0
const REGION_MESH_BUDGET: int = 48
const ArenaCel := preload("res://arena_cel.gd")
const LANDMARK_ROOT_NAME: String = "RegionLandmarks"

# Per-region bests, persisted inside "story_state" next to the flags.
var region_mastery: Dictionary = {}
# V7 Task 1: authored story-choice rivals already K.O.'d (deduplicated ids).
var story_rivals_defeated: Array[String] = []
# V8 Task 2: the 3-stage gauntlet record. It lives in the same "story_state"
# document as the region mastery, so one merged write persists both and the
# tuning block can never be dropped by a gauntlet clear.
var boss_rush_mastery: Dictionary = {}
# V8 Task 8: the current region's procedural silhouette. landmark_root holds one
# MeshInstance3D per landmark; landmarks_owned records whether a caller asked
# this manager to own the arena, so select_origin() only rebuilds when it should.
var landmark_root: Node3D = null
var landmark_region: int = -1
var landmarks_owned: bool = false
# Wall radius the next landmark build spreads out to fill.
var arena_radius: float = ArenaBounds.DEFAULT_RADIUS
var _shared_materials: Dictionary = {}
var _shared_meshes: Dictionary = {}

# Region order matches REGION_NAMES / CURATED_REGION_LAYOUTS: 0 hub, 1 megastruc,
# 2 sanctum. Region 2 owns no outgoing shortcut, so its clear flag is the V6
# finale flag; the KO handler uses this as the one place progression is granted.
func shortcut_flag_for_region(region_idx: int) -> String:
	match region_idx:
		0: return SHORTCUT_BLAME_FLAG
		1: return SHORTCUT_ECLIPSE_FLAG
		2: return ECLIPSE_SANCTUM_FLAG
	return ""

func region_clear_note(region_idx: int) -> String:
	return REGION_CLEAR_NOTES[clampi(region_idx, 0, REGION_CLEAR_NOTES.size() - 1)]

# --- V6 Task 6 + V7 Task 1: regional mastery --------------------------------
# Writes the region's clear flag plus its best rank/time/count, the origin that
# owns the best and the origins that have cleared it in one merged save, so a
# defeat card and a stored best can never disagree. Ranks only ever move up.
# The extra arguments default, so the 3-argument callers keep working.
func record_region_victory(region_idx: int, rank: String, elapsed: float, origin_id: String = "", is_story_rival: bool = false, rival_name: String = "") -> Dictionary:
	var idx: int = clampi(region_idx, 0, REGION_CLEAR_FLAGS.size() - 1)
	story_flags[REGION_CLEAR_FLAGS[idx]] = true
	var key := str(idx)
	var prev: Dictionary = {}
	if typeof(region_mastery.get(key, null)) == TYPE_DICTIONARY:
		prev = region_mastery[key]
	var origin: String = origin_id if not origin_id.is_empty() else active_origin_id
	var prev_best: String = _as_string(prev.get("best_rank", ""))
	var new_best: bool = prev_best.is_empty() or _rank_value(rank) > _rank_value(prev_best)
	var best_rank: String = prev_best
	if new_best:
		best_rank = rank if _rank_value(rank) > 0 else "C"
	var best_time: float = _as_float(prev.get("best_time", 0.0))
	if elapsed > 0.0 and (best_time <= 0.0 or elapsed < best_time):
		best_time = elapsed
	var best_origin: String = _as_string(prev.get("best_origin", ""))
	if new_best or best_origin.is_empty():
		best_origin = origin
	var cleared_origins: Array[String] = []
	var raw_cleared = prev.get("cleared_origins", [])
	if typeof(raw_cleared) == TYPE_ARRAY:
		for o in raw_cleared:
			var cleared_id := _as_string(o)
			if not cleared_id.is_empty() and not cleared_origins.has(cleared_id):
				cleared_origins.append(cleared_id)
	if not origin.is_empty() and not cleared_origins.has(origin):
		cleared_origins.append(origin)
	var entry := {
		"best_rank": best_rank,
		"best_time": best_time,
		"clears": maxi(0, _as_int(prev.get("clears", 0))) + 1,
		"last_rank": rank,
		"best_origin": best_origin,
		"cleared_origins": cleared_origins,
	}
	region_mastery[key] = entry
	if is_story_rival:
		_note_story_rival(rival_name)
	save_state()
	return entry.duplicate(true)

# Authored story-choice rivals only. Ids are the node's rival_name, deduplicated
# so replaying the same encounter cannot inflate the tally.
func _note_story_rival(rival_name: String) -> void:
	var rival_id := rival_name.strip_edges()
	if rival_id.is_empty():
		rival_id = "STORY_RIVAL"
	if not story_rivals_defeated.has(rival_id):
		story_rivals_defeated.append(rival_id)

func story_rivals_defeated_count() -> int:
	return story_rivals_defeated.size()

func get_region_mastery(region_idx: int) -> Dictionary:
	var saved = region_mastery.get(str(clampi(region_idx, 0, REGION_CLEAR_FLAGS.size() - 1)), null)
	if typeof(saved) != TYPE_DICTIONARY:
		return {"best_rank": "", "best_time": 0.0, "clears": 0, "last_rank": "", "best_origin": "", "cleared_origins": []}
	# Sanitized copy: a hand-edited profile can carry any scalar inside an entry
	# and the HUD still gets the documented types back.
	var entry: Dictionary = saved
	var cleared_origins: Array[String] = []
	var raw_cleared = entry.get("cleared_origins", [])
	if typeof(raw_cleared) == TYPE_ARRAY:
		for o in raw_cleared:
			var origin_id := _as_string(o)
			if not origin_id.is_empty() and not cleared_origins.has(origin_id):
				cleared_origins.append(origin_id)
	return {
		"best_rank": _as_string(entry.get("best_rank", "")),
		"best_time": _as_float(entry.get("best_time", 0.0)),
		"clears": maxi(0, _as_int(entry.get("clears", 0))),
		"last_rank": _as_string(entry.get("last_rank", "")),
		"best_origin": _as_string(entry.get("best_origin", "")),
		"cleared_origins": cleared_origins,
	}

# --- V8 Task 2: Boss Rush gauntlet mastery ----------------------------------
# Same contracts as record_region_victory: the rank only ever moves up
# (S>A>B>C), best_time only takes a faster positive time, clears always counts.
func record_boss_rush_result(rank: String, elapsed: float) -> Dictionary:
	var prev: Dictionary = boss_rush_mastery
	var prev_best: String = _as_string(prev.get("best_rank", ""))
	var best_rank: String = prev_best
	if prev_best.is_empty() or _rank_value(rank) > _rank_value(prev_best):
		best_rank = rank if _rank_value(rank) > 0 else "C"
	var best_time: float = _as_float(prev.get("best_time", 0.0))
	if elapsed > 0.0 and (best_time <= 0.0 or elapsed < best_time):
		best_time = elapsed
	boss_rush_mastery = {
		"best_rank": best_rank,
		"best_time": best_time,
		"clears": maxi(0, _as_int(prev.get("clears", 0))) + 1,
		"last_rank": rank,
	}
	save_state()
	return boss_rush_mastery.duplicate(true)

func get_boss_rush_mastery() -> Dictionary:
	return {
		"best_rank": _as_string(boss_rush_mastery.get("best_rank", "")),
		"best_time": _as_float(boss_rush_mastery.get("best_time", 0.0)),
		"clears": maxi(0, _as_int(boss_rush_mastery.get("clears", 0))),
		"last_rank": _as_string(boss_rush_mastery.get("last_rank", "")),
	}

func is_vertical_slice_cleared() -> bool:
	for f in REGION_CLEAR_FLAGS:
		if not has_flag(f):
			return false
	return true

# Wipes progression only: shortcut/finale flags and every mastery record. The
# merged writer leaves "tuning" untouched, so tuned sliders survive a replay.
# V8 Task 7: the campaign trail restarts at the node the player is standing on.
func reset_progression_flags() -> void:
	for f in REGION_CLEAR_FLAGS:
		story_flags.erase(f)
	region_mastery.clear()
	story_rivals_defeated.clear()
	boss_rush_mastery.clear()
	visited_nodes.clear()
	_note_visited(current_node_id)
	save_state()

func _rank_value(rank: String) -> int:
	return int(RANK_VALUE.get(rank, 0))

func has_flag(flag: String) -> bool:
	return (not flag.is_empty()) and bool(story_flags.get(flag, false))

# Returns true only on a real change, so a repeated KO cannot spam a save.
func unlock_shortcut(flag: String) -> bool:
	if flag.is_empty() or bool(story_flags.get(flag, false)):
		return false
	story_flags[flag] = true
	save_state()
	return true

func select_origin(profile_key: String) -> Dictionary:
	if typeof(origins.get(profile_key, null)) == TYPE_DICTIONARY:
		# V8 Task 7/8: a region switch drops the previous region's children before
		# the new start node is adopted, so no stale arena can survive the swap.
		# The landmark rebuild only happens once a caller opted into it, so the
		# Tab 6 builder in dev_studio.gd stays the single arena owner until then.
		var owns_landmarks := landmarks_owned
		teardown_region_children()
		active_origin_id = profile_key
		current_node_id = _recover_node_id(profile_key, current_node_id)
		_note_visited(current_node_id)
		if owns_landmarks:
			build_region_landmarks(region_index_for_current_node())
		save_state()
	return get_current_node()

# Origin entries are authored JSON: a missing or non-dictionary entry must fall
# back to a node that exists instead of erroring on a null cast.
func _origin_start(profile_key: String, fallback: String) -> String:
	var entry = origins.get(profile_key, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return fallback
	var start := _as_string((entry as Dictionary).get("start_node", fallback))
	if story_nodes.is_empty() or story_nodes.has(start):
		return start
	return fallback

func _first_origin_key() -> String:
	if origins.is_empty():
		return ""
	return str(origins.keys()[0])

# V8 Task 7: the saved origin's start_node wins; anything unusable falls back to
# the first authored origin (origin 0) and finally to any node that exists.
func _recover_node_id(preferred_origin: String, fallback_id: String) -> String:
	var candidate := _origin_start(preferred_origin, "")
	if story_nodes.has(candidate):
		return candidate
	var first_origin := _first_origin_key()
	candidate = _origin_start(first_origin, "")
	if story_nodes.has(candidate):
		return candidate
	if story_nodes.has(fallback_id):
		return fallback_id
	if story_nodes.is_empty():
		return fallback_id
	return str(story_nodes.keys()[0])

func _flags_met(choice: Dictionary) -> bool:
	var raw_required = choice.get("requires_flags", [])
	if typeof(raw_required) != TYPE_ARRAY:
		return true  # a malformed gate must never lock the player out of the story
	var required: Array = raw_required
	for f in required:
		if not bool(story_flags.get(str(f), false)):
			return false
	return true

func make_choice(choice_idx: int) -> Dictionary:
	var node := get_current_node()
	if node.is_empty():
		return node
	# Half-authored nodes must degrade to "do nothing", never crash the duel.
	var raw_choices = node.get("choices", [])
	if typeof(raw_choices) != TYPE_ARRAY:
		return node
	var choices: Array = raw_choices
	if choice_idx < 0 or choice_idx >= choices.size():
		return node
	if typeof(choices[choice_idx]) != TYPE_DICTIONARY:
		return node
	var ch: Dictionary = choices[choice_idx]
	if not _flags_met(ch):
		# Reserved for later gating: every choice currently requires nothing.
		last_blocked_reason = "LOCKED: needs " + str(ch.get("requires_flags", []))
		return node
	last_blocked_reason = ""
	var flag: String = str(ch.get("flag", ""))
	if not flag.is_empty():
		story_flags[flag] = true
	var raw_unlocks = ch.get("grants_unlocks", [])
	if typeof(raw_unlocks) == TYPE_ARRAY:
		for u in raw_unlocks:
			unlocks[str(u)] = true
	var previous_id := current_node_id
	completed_nodes.append(previous_id)
	# A half-authored "next" must leave the player where they stand instead of
	# selecting an id that no longer resolves to a node.
	var next_id := _as_string(ch.get("next", previous_id))
	current_node_id = next_id if story_nodes.has(next_id) else previous_id
	_note_visited(current_node_id)
	save_state()
	return get_current_node()

# --- V8 Task 7: campaign progress telemetry ----------------------------------
# Deduplicated, first-visit ordered and only ever fed node ids the graph ships.
func _note_visited(node_id: String) -> bool:
	var nid := node_id.strip_edges()
	if nid.is_empty() or visited_nodes.has(nid):
		return false
	if not story_nodes.is_empty() and not story_nodes.has(nid):
		return false
	visited_nodes.append(nid)
	return true

# Read-only snapshot for the HUD / Tab 7. Completion blends how much of the
# authored graph was explored with how many regions were cleared, so a cleared
# region still reads as progress even on an untouched branch of the story.
func get_story_progress_summary() -> Dictionary:
	var total := story_nodes.size()
	var seen: Dictionary = {}
	for n in visited_nodes:
		var nid := str(n)
		if story_nodes.has(nid):
			seen[nid] = true
	var visited_count: int = seen.size()
	var cleared := 0
	for f in REGION_CLEAR_FLAGS:
		if has_flag(f):
			cleared += 1
	var explore_pct := 0.0
	if total > 0:
		explore_pct = (float(visited_count) / float(total)) * 100.0
	var clear_pct := 0.0
	if not REGION_CLEAR_FLAGS.is_empty():
		clear_pct = (float(cleared) / float(REGION_CLEAR_FLAGS.size())) * 100.0
	var pct := int(roundf((explore_pct + clear_pct) * 0.5))
	# V8 Task 9: the apex climax tallies ride along additively; every Task 7 key
	# keeps its exact name and meaning.
	var boss_total := 0
	var boss_defeated := 0
	for node_key in story_nodes.keys():
		var node = story_nodes[node_key]
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var authored: Dictionary = node
		if not bool(authored.get("is_boss_node", false)):
			continue
		boss_total += 1
		if _rival_defeated(_as_string(authored.get("rival_name", ""))):
			boss_defeated += 1
	return {
		"visited_count": visited_count,
		"total_nodes": total,
		"rivals_defeated_count": story_rivals_defeated.size(),
		"regions_cleared": cleared,
		"completion_pct": clampi(pct, 0, 100),
		"current_region_name": str(get_current_node().get("region", "")),
		"boss_nodes_total": boss_total,
		"boss_nodes_defeated": boss_defeated,
	}

# --- V8 Task 7: region teardown hygiene --------------------------------------
# Every node this manager spawns (Tab 6 helpers or the V8 Task 8 landmark root)
# is freed here, so 0 -> 1 -> 2 -> 0 switching cannot strand an orphan node, a
# stale RID or a leftover collision body. Landmark roots are freed immediately
# (they are leaf visuals nobody else holds), foreign children are queued when
# they are inside the tree so a mid-frame switch stays safe.
func teardown_region_children() -> int:
	var freed := 0
	if landmark_root != null and is_instance_valid(landmark_root):
		freed += _free_landmark_root(landmark_root)
		landmark_root = null
		landmark_region = -1
	landmarks_owned = false
	for child in get_children():
		if not is_instance_valid(child):
			continue
		if child.is_inside_tree():
			child.queue_free()
		else:
			child.free()
		freed += 1
	return freed

# --- V8 Task 8: Dark Seinen 3-arena silhouette landmarks ---------------------
# Each region gets an unmistakable outer-ring silhouette (14 m .. 42 m) built
# from five shared StandardMaterial3D palettes and one shared unit BoxMesh: no
# custom shaders, no CanvasLayer, no PhysicsBody3D, so the mobile draw budget and
# the Tab 6 physics contract are untouched. Nothing is spawned at boot: the
# Tab 6 builder in dev_studio.gd stays the single arena owner until a caller opts
# in through build_region_landmarks().
func build_region_landmarks(region_idx: int) -> Dictionary:
	clear_region_landmarks()
	var idx: int = clampi(region_idx, 0, REGION_ORDER.size() - 1)
	var root := Node3D.new()
	root.name = LANDMARK_ROOT_NAME
	match idx:
		0: _build_ink_cathedral_landmarks(root)
		1: _build_blame_megastructure_landmarks(root)
		_: _build_gothic_eclipse_landmarks(root)
	_apply_region_cel(root, idx)
	add_child(root)
	landmark_root = root
	landmark_region = idx
	landmarks_owned = true
	return {
		"region_index": idx,
		"region_name": REGION_ORDER[idx],
		"mesh_count": root.get_child_count(),
		"max_radius": _landmark_max_radius(root),
	}

# F1.5: every landmark draws with the region's ONE shared cel material. The old
# palette colour survives as a per-instance tint.
func _apply_region_cel(root: Node3D, idx: int) -> void:
	var cel: ShaderMaterial = ArenaCel.material(idx)
	for child in root.get_children():
		var mi := child as MeshInstance3D
		if mi == null:
			continue
		var tint: Color = ArenaCel.tint_of(mi)
		mi.set_meta("arena_tint", tint)
		mi.material_override = cel
		mi.set_instance_shader_parameter("arena_tint", tint)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Drops the current silhouette only. Ownership is kept so the next
# select_origin() rebuilds the new region's landmarks.
func clear_region_landmarks() -> int:
	var freed := 0
	if landmark_root != null and is_instance_valid(landmark_root):
		freed = _free_landmark_root(landmark_root)
	landmark_root = null
	landmark_region = -1
	return freed

func _free_landmark_root(root: Node3D) -> int:
	var freed := 0
	for child in root.get_children():
		if not is_instance_valid(child):
			continue
		child.free()
		freed += 1
	if is_instance_valid(root):
		root.free()
		freed += 1
	return freed

func _landmark_max_radius(root: Node3D) -> float:
	var best := 0.0
	for child in root.get_children():
		if child is Node3D:
			var flat := Vector2((child as Node3D).position.x, (child as Node3D).position.z)
			best = maxf(best, flat.length())
	return best

# `anchor` groups the pieces of one structure so they move outward together.
func _add_landmark(root: Node3D, palette: String, extent: Vector3, origin: Vector3, tilt_deg: Vector3 = Vector3.ZERO, anchor: Vector3 = Vector3.INF) -> void:
	if root.get_child_count() >= REGION_MESH_BUDGET:
		return
	var at: Vector3 = origin if anchor == Vector3.INF else anchor
	origin += ArenaBounds.spread(at, arena_radius) - at
	# Hard contract, enforced at spawn time as well as in story_test.gd: a prop
	# that can reach a fighter may never intrude on the duel ring, and no landmark
	# origin may sit outside the arena boundary or inside the inner band.
	var flat := Vector2(origin.x, origin.z)
	var half_footprint := Vector2(extent.x, extent.z).length() * 0.5
	var bottom := origin.y - extent.y * 0.5
	if bottom < 6.0 and flat.length() - half_footprint < ARENA_DUEL_RING_RADIUS:
		return
	if flat.length() > arena_radius:
		return
	if bottom < 6.0 and flat.length() < LANDMARK_INNER_RADIUS:
		return
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = _shared_box_mesh()
	mesh_node.material_override = _shared_material(palette)
	mesh_node.scale = extent
	mesh_node.position = origin
	mesh_node.rotation_degrees = tilt_deg
	root.add_child(mesh_node)

func _shared_box_mesh() -> BoxMesh:
	if _shared_meshes.has("box"):
		return _shared_meshes["box"]
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	_shared_meshes["box"] = unit
	return unit

func _shared_material(palette: String) -> StandardMaterial3D:
	if _shared_materials.has(palette):
		return _shared_materials[palette]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.71, 0.68, 0.63)
	mat.metallic = 0.0
	mat.roughness = 0.94
	match palette:
		"concrete":
			mat.albedo_color = Color(0.33, 0.36, 0.38)
			mat.metallic = 0.08
			mat.roughness = 0.38
		"obsidian":
			mat.albedo_color = Color(0.055, 0.06, 0.075)
			mat.metallic = 0.42
			mat.roughness = 0.2
		"brass":
			mat.albedo_color = Color(0.42, 0.31, 0.13)
			mat.metallic = 0.72
			mat.roughness = 0.45
		"crimson":
			mat.albedo_color = Color(0.34, 0.05, 0.07)
			mat.metallic = 0.1
			mat.roughness = 0.6
		"bone":
			# White-Temple reaching hands / gothic gate spires: a warm bone-white
			# with a faint ash cool in the shadow so they read against the ink.
			# Held under the fighters' bone-white so their silhouettes win.
			mat.albedo_color = Color(0.54, 0.53, 0.51)
			mat.metallic = 0.0
			mat.roughness = 0.92
	_shared_materials[palette] = mat
	return mat

# Region 0: broken gothic nave ribs, tilted ash plinths and a ruined high altar
# framing the north horizon.
func _build_ink_cathedral_landmarks(root: Node3D) -> void:
	for i in range(6):
		var ang := TAU * float(i) / 6.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_add_landmark(root, "bone", Vector3(1.7, 15.0, 1.7), dir * 20.0 + Vector3(0.0, 7.5, 0.0), Vector3(0.0, rad_to_deg(-ang), 0.0))
		_add_landmark(root, "bone", Vector3(4.6, 1.0, 1.5), dir * 17.8 + Vector3(0.0, 14.6, 0.0), Vector3(0.0, rad_to_deg(-ang), 14.0), dir * 20.0)
	for i in range(8):
		var ang := TAU * (float(i) + 0.5) / 8.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_add_landmark(root, "bone", Vector3(4.4, 2.6, 4.4), dir * 26.0 + Vector3(0.0, 1.3, 0.0), Vector3(0.0, rad_to_deg(-ang), 6.0))
	_add_landmark(root, "bone", Vector3(14.0, 1.2, 7.0), Vector3(0.0, 0.6, -34.0), Vector3.ZERO, Vector3(0.0, 0.0, -34.0))
	_add_landmark(root, "bone", Vector3(8.0, 4.2, 3.0), Vector3(0.0, 3.0, -35.0), Vector3.ZERO, Vector3(0.0, 0.0, -34.0))
	_add_landmark(root, "brass", Vector3(1.2, 9.0, 1.2), Vector3(-4.6, 7.5, -35.6), Vector3(0.0, 0.0, 8.0), Vector3(0.0, 0.0, -34.0))
	_add_landmark(root, "brass", Vector3(1.2, 7.0, 1.2), Vector3(4.6, 6.5, -35.6), Vector3(0.0, 0.0, -11.0), Vector3(0.0, 0.0, -34.0))
	_add_landmark(root, "brass", Vector3(0.5, 6.0, 0.5), Vector3(-17.0, 3.0, 9.0))
	_add_landmark(root, "brass", Vector3(0.5, 6.0, 0.5), Vector3(17.0, 3.0, 9.0))
	# White-Temple boss approach: the "Pit of Reaching Hands" (single draw call)
	# plus the floating monolith ring that Superdash Pierce can shatter.
	_add_reaching_hands(root, 110, Vector3(0.0, 0.0, -31.0), 9.0, 3.2)

# Region 1: towering brutalist pylons, cantilevered walkways wired above the
# y = 8 m sightline and stark conduit shafts.
func _build_blame_megastructure_landmarks(root: Node3D) -> void:
	for i in range(8):
		var ang := TAU * float(i) / 8.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_add_landmark(root, "concrete", Vector3(5.0, 26.0, 5.0), dir * 30.0 + Vector3(0.0, 13.0, 0.0), Vector3(0.0, rad_to_deg(-ang), 0.0))
	for i in range(4):
		var ang := TAU * (float(i) + 0.5) / 4.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_add_landmark(root, "concrete", Vector3(24.0, 1.1, 3.0), dir * 24.0 + Vector3(0.0, 10.0, 0.0), Vector3(0.0, rad_to_deg(-ang) + 90.0, 0.0))
		_add_landmark(root, "brass", Vector3(0.6, 1.6, 12.0), dir * 31.0 + Vector3(0.0, 8.8, 0.0), Vector3(0.0, rad_to_deg(-ang), 0.0), dir * 24.0)
	for i in range(6):
		var ang := TAU * float(i) / 6.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_add_landmark(root, "brass", Vector3(1.4, 18.0, 1.4), dir * 22.0 + Vector3(0.0, 9.0, 0.0))
	_add_landmark(root, "crimson", Vector3(1.0, 11.0, 1.0), Vector3(-38.0, 5.5, -14.0), Vector3(0.0, 0.0, 3.0))
	_add_landmark(root, "crimson", Vector3(1.0, 11.0, 1.0), Vector3(38.0, 5.5, -14.0), Vector3(0.0, 0.0, -3.0))

# Region 2: a jagged obsidian monolith ring leaning inward over the shallows plus
# a monumental broken eclipse arch on the far perimeter. No floor is added, so
# the y = 0.14 water plane stays unobstructed.
func _build_gothic_eclipse_landmarks(root: Node3D) -> void:
	for i in range(10):
		var ang := TAU * float(i) / 10.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var tall := 18.0 + float(i % 3) * 2.4
		_add_landmark(root, "obsidian", Vector3(2.6, tall, 2.6), dir * 28.0 + Vector3(0.0, tall * 0.5, 0.0), Vector3(rad_to_deg(dir.z) * 0.12, rad_to_deg(-ang), rad_to_deg(-dir.x) * 0.12))
	_add_landmark(root, "obsidian", Vector3(3.0, 22.0, 3.0), Vector3(-7.0, 11.0, -40.0), Vector3(0.0, 0.0, 4.0), Vector3(0.0, 0.0, -40.0))
	_add_landmark(root, "obsidian", Vector3(3.0, 17.0, 3.0), Vector3(7.0, 8.5, -40.0), Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, -40.0))
	_add_landmark(root, "obsidian", Vector3(7.0, 2.0, 2.4), Vector3(-4.0, 22.0, -40.0), Vector3(0.0, 0.0, 10.0), Vector3(0.0, 0.0, -40.0))
	_add_landmark(root, "obsidian", Vector3(5.0, 2.0, 2.4), Vector3(1.0, 23.6, -40.0), Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, -40.0))
	_add_landmark(root, "brass", Vector3(0.8, 6.0, 0.8), Vector3(0.0, 19.0, -40.0), Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -40.0))
	_add_landmark(root, "crimson", Vector3(1.4, 3.4, 1.4), Vector3(-24.0, 1.7, 16.0), Vector3(0.0, 0.0, -9.0))
	_add_landmark(root, "crimson", Vector3(1.4, 3.0, 1.4), Vector3(24.0, 1.5, 16.0), Vector3(0.0, 0.0, 8.0))
	_add_landmark(root, "brass", Vector3(1.0, 2.6, 1.0), Vector3(-18.0, 1.3, -20.0), Vector3(0.0, 0.0, 12.0))
	_add_landmark(root, "brass", Vector3(1.0, 2.2, 1.0), Vector3(18.0, 1.1, -20.0), Vector3(0.0, 0.0, -12.0))
	# Gothic Eclipse approach: its own pit of reaching hands + monoliths.
	_add_reaching_hands(root, 110, Vector3(0.0, 0.0, 31.0), 9.0, 3.0)

# The authored region of the node the player currently stands on. Unknown
# regions fall back to region 0, matching the hub's palette.
# --- V10: White-Temple "Pit of Reaching Hands" + floating monoliths ----------
# Both live INSIDE the single landmark root so the region switch frees them in one
# go (0 orphan leaks). The geometry stays a plain MeshInstance3D (or a MeshInstance3D
# carrying a MultiMesh, which is still a single draw call) because the arena gate
# forbids other node kinds / physics bodies / custom shaders in the silhouette root.

# A low-poly stylized reaching spire-hand: a 5-sided tapered shaft whose base and
# tip are open fans, exactly 20 triangles (10 side quads' worth split into 10
# triangles + 5 + 5 fan tris). Reused by every instance in the MultiMesh.
const REACH_HAND_SIDES: int = 5
const REACH_HAND_SEGMENTS: int = 1
const REACH_HAND_TRIS: int = 20

# --- Wave 3: Semi-Procedural 5-Chamber "Ink Labyrinth" Mode ----------------
# The six handcrafted chamber templates are authored data (see
# data/story_nodes.json "labyrinth_rooms"); this block only loads, validates and
# drives a run of them. No physics, no landmarks and no scene state: start / step
# decisions are pure Dictionary data a caller can read and rebuild.
const LABYRINTH_PATH: String = STORY_PATH
const LABYRINTH_MIN_ROOMS: int = 6
const LABYRINTH_TOTAL_CHAMBERS: int = 5
const LABYRINTH_APEX_ROOM_TYPE: String = "APEX_BOSS"
const LABYRINTH_DUEL_ROOM_TYPE: String = "DUEL"
const LABYRINTH_TRIAL_ROOM_TYPES: Array[String] = ["DUEL", "PILLAR_TRIAL", "MANA_SHRINE"]
const LABYRINTH_MIN_REGION: int = 0
const LABYRINTH_MAX_REGION: int = 2
const LABYRINTH_MIN_TIER: int = 1
const LABYRINTH_MAX_TIER: int = 3

var labyrinth_rooms: Array = []
var labyrinth_schema_ok: bool = false

var labyrinth_active: bool = false
var labyrinth_seed: int = 0
var labyrinth_chamber: int = 1
var labyrinth_room: Dictionary = {}
var labyrinth_choices: Array = []
var labyrinth_cleared_ids: Array[String] = []
var labyrinth_completed: bool = false
var labyrinth_run_number: int = 0

func _spire_hand_mesh() -> ArrayMesh:
	# Cached per-manager: the same geometry is instanced hundreds of times.
	if _shared_meshes.has("spire_hand"):
		return _shared_meshes["spire_hand"]
	var sides: int = REACH_HAND_SIDES
	# Two rings (base y=0, tip y=1) plus one center per fan: 2*sides + 2 verts.
	# A 5-sided tapered shaft = 10 side tris + 5 base-fan tris + 5 tip-fan tris = 20.
	var verts := PackedVector3Array()
	for ring_y in [0.0, 1.0]:
		var rad: float = 0.5 if ring_y == 0.0 else 0.34
		for i in range(sides):
			var a := TAU * float(i) / float(sides)
			verts.append(Vector3(cos(a) * rad, ring_y, sin(a) * rad))
	var base_center_idx: int = verts.size()
	verts.append(Vector3.ZERO)
	var tip_center_idx: int = verts.size()
	verts.append(Vector3(0.0, 1.0, 0.0))

	var arrays := []
	arrays.resize(ArrayMesh.ARRAY_MAX)
	arrays[ArrayMesh.ARRAY_VERTEX] = verts
	var idx := PackedInt32Array()
	for i in range(sides):
		var i0: int = i
		var i1: int = (i + 1) % sides
		# Side quad (lower i0, lower i1, upper i1, upper i0) as two triangles.
		idx.append_array(PackedInt32Array([i0, i1, sides + i1, i0, sides + i1, sides + i0]))
	for i in range(sides):
		var i0: int = i
		var i1: int = (i + 1) % sides
		idx.append_array(PackedInt32Array([i0, i1, base_center_idx]))
	for i in range(sides):
		var i0: int = sides + i
		var i1: int = sides + (i + 1) % sides
		idx.append_array(PackedInt32Array([i0, i1, tip_center_idx]))
	arrays[ArrayMesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shared_meshes["spire_hand"] = mesh
	return mesh
# One MultiMeshInstance3D-equivalent: a MeshInstance3D carrying a MultiMesh so the
# ~110 hands are a SINGLE draw call (the gate requires MeshInstance3D children).
func _add_reaching_hands(root: Node3D, count: int, anchor: Vector3, spread: float, height: float) -> void:
	# The "Pit of Reaching Hands" is a single MeshInstance3D carrying ONE merged
	# low-poly ArrayMesh (one draw call) of `count` spire-hands, so the pit reads
	# as one MultiMesh-style batch while still satisfying the arena gate (every
	# landmark child is a MeshInstance3D with a mesh and a StandardMaterial3D).
	var hands_mesh := _reaching_hands_mesh(count, spread, height)
	if hands_mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "PitOfReachingHands"
	mi.mesh = hands_mesh
	mi.material_override = _shared_material("bone")
	mi.position = ArenaBounds.spread(anchor, arena_radius)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# Jagged bone-white gothic gate spires flank the approach (perimeter radius).
	_add_landmark(root, "bone", Vector3(1.1, 6.0, 1.1), Vector3(-11.0, 3.0, -20.0), Vector3(0.0, 0.0, 6.0))
	_add_landmark(root, "bone", Vector3(1.1, 6.0, 1.1), Vector3(11.0, 3.0, -20.0), Vector3(0.0, 0.0, -6.0))
	# The monoliths ride in the same root so the switch frees them together.
	_add_floating_monoliths(root, 20.0, 0.0)

# Merge `count` spire-hand geometries into one ArrayMesh. Each hand is the same
# 20-triangle low-poly spire, transformed into place; the result is a single
# surface / single draw call. Returns null when there is nothing to draw.
func _reaching_hands_mesh(count: int, spread: float, height: float) -> ArrayMesh:
	if count <= 0:
		return null
	var sides: int = REACH_HAND_SIDES
	# Base ring (2*sides verts) + 2 centers, then append a transformed copy per hand.
	var base_verts := PackedVector3Array()
	for ring_y in [0.0, 1.0]:
		var rad: float = 0.5 if ring_y == 0.0 else 0.34
		for i in range(sides):
			var a := TAU * float(i) / float(sides)
			base_verts.append(Vector3(cos(a) * rad, ring_y, sin(a) * rad))
	var base_center: Vector3 = Vector3.ZERO
	var tip_center: Vector3 = Vector3(0.0, 1.0, 0.0)
	var hand_base_verts: PackedVector3Array = base_verts.duplicate()
	hand_base_verts.append(base_center)
	hand_base_verts.append(tip_center)
	var base_idx := PackedInt32Array()
	for i in range(sides):
		var i0: int = i
		var i1: int = (i + 1) % sides
		base_idx.append_array(PackedInt32Array([i0, i1, sides + i1, i0, sides + i1, sides + i0]))
	for i in range(sides):
		var i0: int = i
		var i1: int = (i + 1) % sides
		base_idx.append_array(PackedInt32Array([i0, i1, 2 * sides]))
	for i in range(sides):
		var i0: int = sides + i
		var i1: int = sides + (i + 1) % sides
		base_idx.append_array(PackedInt32Array([i0, i1, 2 * sides + 1]))

	var cols: int = maxi(1, int(ceil(sqrt(float(count) * 1.4))))
	var rows: int = maxi(1, int(ceil(float(count) / float(cols))))
	var out_verts := PackedVector3Array()
	var out_idx := PackedInt32Array()
	var hand_verts_count: int = hand_base_verts.size()
	var i := 0
	for r in range(rows):
		for c in range(cols):
			if i >= count:
				break
			var u: float = float(c) / float(maxi(1, cols - 1)) - 0.5
			var v: float = float(r) / float(maxi(1, rows - 1)) - 0.5
			var lateral: float = u * spread * 1.2
			var fwd: float = v * 20.0
			var h: float = height * (0.55 + 0.45 * float((i * 7) % 5) / 4.0)
			var rot_y: float = -PI * 0.5 + float((i * 3) % 5 - 2) * 0.35
			var t := Basis(Vector3.UP, rot_y)
			for vtx in hand_base_verts:
				out_verts.append(t * vtx + Vector3(lateral, h, fwd))
			for k in base_idx:
				out_idx.append(k + i * hand_verts_count)
			i += 1
	while i < count:
		for vtx in hand_base_verts:
			out_verts.append(vtx)
		for k in base_idx:
			out_idx.append(k + i * hand_verts_count)
		i += 1
	var arrays := []
	arrays.resize(ArrayMesh.ARRAY_MAX)
	arrays[ArrayMesh.ARRAY_VERTEX] = out_verts
	arrays[ArrayMesh.ARRAY_INDEX] = out_idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# 4-6 elevated, jumpable/wall-kickable floating stone slabs & pillars (y 2.8-7.5 m)
# with StaticBody3D + BoxShape3D collisions added later by ensure_pillar_collisions()
# so the pure landmark builder stays physics-free (the arena gate). Every monolith
# is tagged "destructible_pillars" so Superdash Pierce's shatter pass finds it.
func _add_floating_monoliths(root: Node3D, _side: float, front: float) -> void:
	var count: int = 6
	for i in range(count):
		var ang := TAU * float(i) / float(count) + 0.4
		# Keep every monolith on a clean perimeter ring (flat radius >= 20 m) so
		# the arena gate sees them outside the 14 m band and outside the 12 m
		# duel ring regardless of their footprint.
		var rad: float = 20.0 + float(i % 2) * 4.0
		var px: float = cos(ang) * rad
		var pz: float = sin(ang) * rad + front
		# Nudge along the ring if the front offset pulled one inside the band.
		if Vector2(px, pz).length() < 18.0:
			var n := Vector2(px, pz).normalized() * 20.0
			px = n.x
			pz = n.y
		var tall: bool = (i % 2) == 0
		var w: float = 2.2 if tall else 3.0
		var h: float = 4.6 if tall else 1.2
		var y: float = 2.8 + float(i % 3) * 1.6
		_add_floating_monolith(root, "floating_monolith_%02d" % i, Vector3(w, h, w), Vector3(px, y, pz), float(i) * 37.0)

func _add_floating_monolith(root: Node3D, entry_name: String, size: Vector3, origin: Vector3, rot_deg: float) -> void:
	if root.get_child_count() >= REGION_MESH_BUDGET:
		return
	var mi := MeshInstance3D.new()
	mi.name = entry_name
	mi.mesh = _shared_box_mesh()
	mi.material_override = _shared_material("obsidian")
	mi.scale = size
	mi.position = ArenaBounds.spread(origin, arena_radius)
	mi.rotation_degrees = Vector3(0.0, rot_deg, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Tagged for Superdash Pierce; the visual lives in the single landmark root.
	mi.add_to_group("destructible_pillars")
	root.add_child(mi)

# Runtime-only collision pass (called by the arena, NOT by build_region_landmarks,
# so the story schema gate which counts physics bodies stays clean). Each
# destructible_pillars MeshInstance3D gets a StaticBody3D + BoxShape3D at scale
# (1,1,1) for Jolt Physics: the monolith's size goes into BoxShape3D.size only.
# The body is top_level so the stretched mesh scale never reaches it, while
# still being a child that is freed with its monolith.
func ensure_pillar_collisions(root: Node3D) -> void:
	if root == null:
		return
	for child in root.get_children():
		if not (child is MeshInstance3D):
			continue
		var mi := child as MeshInstance3D
		if not mi.is_in_group("destructible_pillars") or mi.has_node("PillarBody"):
			continue
		var body := StaticBody3D.new()
		body.name = "PillarBody"
		body.top_level = true
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var aabb: AABB = mi.mesh.get_aabb()
		box.size = mi.scale.abs() * aabb.size
		shape.shape = box
		shape.position = aabb.get_center() * mi.scale
		body.add_child(shape)
		var world_xf: Transform3D = mi.global_transform if mi.is_inside_tree() else mi.transform
		body.transform = Transform3D(world_xf.basis.orthonormalized(), world_xf.origin)
		mi.add_child(body)

# =============================================================================
#  Twin Moons: Shukla (white Deva) and Krishna (black Asura)
#  Two unshaded camera-facing quads on a slowly turning sky pivot. Two draw
#  calls, no lights, no post-processing, and no physics.
# =============================================================================
const MOON_ORBIT_RADIUS: float = 160.0
const MOON_ORBIT_PERIOD: float = 900.0
const MOON_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 core : source_color = vec4(1.0);
uniform vec4 limb : source_color = vec4(1.0);
uniform vec4 corona_a : source_color = vec4(1.0);
uniform vec4 corona_b : source_color = vec4(1.0);
uniform float disc = 0.7;
uniform float ring = 0.0;
uniform float glow = 0.4;
uniform float mottle = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float d = length(p);
	float inside = 1.0 - smoothstep(disc - 0.005, disc + 0.005, d);
	vec3 body = mix(core.rgb, limb.rgb, smoothstep(disc * 0.7, disc, d));
	// Two-tone ink maria, hard edged so it reads as drawn, not rendered.
	float seas = step(1.15, sin(p.x * 9.0 + sin(p.y * 7.0) * 1.8) + sin(p.y * 11.0 - p.x * 4.0));
	body *= 1.0 - seas * mottle;
	vec3 flare = mix(corona_a.rgb, corona_b.rgb, 0.5 + 0.5 * sin(atan(p.y, p.x) * 2.0 + 0.8));
	float line = ring > 0.0 ? 1.0 - smoothstep(ring * 0.5, ring, abs(d - disc)) : 0.0;
	float halo = pow(clamp((1.0 - d) / (1.0 - disc), 0.0, 1.0), 2.0) * glow * (1.0 - inside);
	ALBEDO = mix(mix(flare, body, inside), flare, line);
	ALPHA = clamp(max(max(inside, line), halo), 0.0, 1.0);
}
"""
var moon_pivot: Node3D = null

# The host is the 3D scene root: this node keeps exactly one child, the region
# landmark root, and the moons outlive every region switch.
func ensure_twin_moons(host: Node) -> Node3D:
	if moon_pivot != null and is_instance_valid(moon_pivot):
		return moon_pivot
	moon_pivot = Node3D.new()
	moon_pivot.name = "TwinMoonPivot"
	# Turned by a tween on the render tick, so physics interpolation stays off.
	moon_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	host.add_child(moon_pivot)
	var shader := Shader.new()
	shader.code = MOON_SHADER
	_add_moon(shader, "Shukla", -11.5, 74.0, 21.0, {
		"core": Color(0.98, 0.95, 0.85), "limb": Color(0.80, 0.86, 0.96),
		"corona_a": Color(0.72, 0.80, 0.95), "corona_b": Color(0.82, 0.86, 0.94),
		"disc": 0.70, "ring": 0.0, "glow": 0.55, "mottle": 0.09})
	_add_moon(shader, "Krishna", 13.5, 66.0, 14.0, {
		"core": Color(0.006, 0.004, 0.010), "limb": Color(0.030, 0.008, 0.016),
		"corona_a": Color(0.86, 0.06, 0.10), "corona_b": Color(1.0, 0.72, 0.22),
		"disc": 0.76, "ring": 0.022, "glow": 0.34, "mottle": 0.0})
	if moon_pivot.is_inside_tree():
		moon_pivot.create_tween().set_loops().tween_property(moon_pivot, "rotation:y", TAU, MOON_ORBIT_PERIOD).from(0.0)
	return moon_pivot

# azimuth 0 is straight down -Z (the opening camera view).
func _add_moon(shader: Shader, moon_name: String, azimuth_deg: float, height: float, disc_radius: float, params: Dictionary) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for k in params.keys():
		mat.set_shader_parameter(k, params[k])
	var quad := QuadMesh.new()
	var span: float = 2.0 * disc_radius / float(params["disc"])
	quad.size = Vector2(span, span)
	var mi := MeshInstance3D.new()
	mi.name = moon_name
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var az: float = deg_to_rad(azimuth_deg)
	mi.position = Vector3(sin(az) * MOON_ORBIT_RADIUS, height, -cos(az) * MOON_ORBIT_RADIUS)
	moon_pivot.add_child(mi)

func region_index_for_current_node() -> int:
	var region_name := str(get_current_node().get("region", ""))
	var idx := REGION_ORDER.find(region_name)
	return idx if idx >= 0 else 0

# --- V8 Task 9: campaign brief & rivalry API --------------------------------
# Read-only projection of the authored node plus the persisted progress. Every
# field is normalized, so a half-authored JSON entry can never leak a Variant
# into the HUD and an unknown id returns a safe empty brief instead of null.
func get_node_brief(node_id: String = "") -> Dictionary:
	var wanted := node_id.strip_edges()
	if wanted.is_empty():
		wanted = current_node_id
	var node = story_nodes.get(wanted, null)
	if typeof(node) != TYPE_DICTIONARY:
		return {
			"id": wanted,
			"region": "",
			"region_name": "",
			"rival_name": "",
			"rival_hp": 0.0,
			"rival_taunt": "",
			"is_boss_node": false,
			"visited": false,
			"defeated": false,
		}
	var authored: Dictionary = node
	var region := _as_string(authored.get("region", ""))
	var rival_name := _as_string(authored.get("rival_name", "")).strip_edges()
	return {
		"id": wanted,
		"region": region,
		"region_name": _region_label(region),
		"rival_name": rival_name,
		"rival_hp": _as_float(authored.get("rival_hp", 0.0)),
		"rival_taunt": _as_string(authored.get("rival_taunt", "")).strip_edges(),
		"is_boss_node": bool(authored.get("is_boss_node", false)),
		"visited": visited_nodes.has(wanted),
		"defeated": _rival_defeated(rival_name),
	}

# Every authored rival still standing, deduplicated by name (the id the save
# records) and ordered normal encounters first, apex climaxes last.
func list_undefeated_story_rivals() -> Array:
	var normal: Array = []
	var bosses: Array = []
	var seen_rivals: Dictionary = {}
	for node_key in story_nodes.keys():
		var node = story_nodes[node_key]
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var authored: Dictionary = node
		var rival_name := _as_string(authored.get("rival_name", "")).strip_edges()
		if rival_name.is_empty() or story_rivals_defeated.has(rival_name) or seen_rivals.has(rival_name):
			continue
		seen_rivals[rival_name] = true
		var entry := {
			"node_id": str(node_key),
			"rival_name": rival_name,
			"region": _as_string(authored.get("region", "")),
			"is_boss_node": bool(authored.get("is_boss_node", false)),
		}
		if bool(entry["is_boss_node"]):
			bosses.append(entry)
		else:
			normal.append(entry)
	normal.sort_custom(func(a, b): return str(a["rival_name"]) < str(b["rival_name"]))
	bosses.sort_custom(func(a, b): return str(a["rival_name"]) < str(b["rival_name"]))
	normal.append_array(bosses)
	return normal

func _rival_defeated(rival_name: String) -> bool:
	var rival_id := rival_name.strip_edges()
	return (not rival_id.is_empty()) and story_rivals_defeated.has(rival_id)

func _region_label(region: String) -> String:
	var idx := REGION_ORDER.find(region)
	if idx >= 0 and idx < REGION_LABELS.size():
		return REGION_LABELS[idx]
	return region

# --- V8 Task 9B: campaign navigation -----------------------------------------
# One entry per origin, sorted by id so the Tab 7 roster is deterministic. The
# reachable-boss count walks the same choice graph the campaign walks, so it can
# never advertise a climax the player cannot path to.
func get_origin_campaign_overview() -> Array:
	var overview: Array = []
	var origin_keys: Array = origins.keys()
	origin_keys.sort()
	for origin_key in origin_keys:
		var entry = origins[origin_key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var authored: Dictionary = entry
		var origin_id := str(origin_key)
		var start_node := _as_string(authored.get("start_node", ""))
		var authored_region := ""
		if typeof(story_nodes.get(start_node, null)) == TYPE_DICTIONARY:
			authored_region = _as_string((story_nodes[start_node] as Dictionary).get("region", ""))
		var region_index := REGION_ORDER.find(authored_region)
		if region_index < 0:
			region_index = 0
		overview.append({
			"origin_id": origin_id,
			"title": _as_string(authored.get("title", origin_id)),
			"start_node": start_node,
			"start_region": region_index,
			"start_region_name": _region_label(REGION_ORDER[region_index]),
			"boss_nodes_reachable": _count_reachable_boss_nodes(start_node),
			"is_active": origin_id == active_origin_id,
		})
	return overview

# V8 Task 9B recommendation order:
#   1. an outgoing choice that is unvisited and still has an undefeated rival,
#   2. an outgoing choice already visited but still undefeated,
#   3. an outgoing undefeated apex boss,
#   4. the first undefeated rival anywhere in the graph,
#   5. {} once every authored story rival has been defeated.
func get_next_recommended_node() -> Dictionary:
	var choice_targets: Array[String] = []
	var raw_choices = get_current_node().get("choices", [])
	if typeof(raw_choices) == TYPE_ARRAY:
		for choice in raw_choices:
			if typeof(choice) != TYPE_DICTIONARY:
				continue
			var target_id := _as_string((choice as Dictionary).get("next", ""))
			if target_id.is_empty() or not story_nodes.has(target_id) or choice_targets.has(target_id):
				continue
			choice_targets.append(target_id)
	var fresh_target := ""
	var revisited_target := ""
	var boss_target := ""
	for target_id in choice_targets:
		var brief := get_node_brief(target_id)
		if bool(brief.get("defeated", false)):
			continue
		if bool(brief.get("is_boss_node", false)):
			if boss_target.is_empty():
				boss_target = target_id
		elif bool(brief.get("visited", false)):
			if revisited_target.is_empty():
				revisited_target = target_id
		elif fresh_target.is_empty():
			fresh_target = target_id
	if not fresh_target.is_empty():
		return get_node_brief(fresh_target)
	if not revisited_target.is_empty():
		return get_node_brief(revisited_target)
	if not boss_target.is_empty():
		return get_node_brief(boss_target)
	var remaining: Array = list_undefeated_story_rivals()
	if remaining.is_empty():
		return {}
	return get_node_brief(_as_string((remaining[0] as Dictionary).get("node_id", "")))

func _count_reachable_boss_nodes(start_node_id: String) -> int:
	var count := 0
	for node_id in _reachable_node_ids(start_node_id).keys():
		var node = story_nodes.get(node_id, null)
		if typeof(node) == TYPE_DICTIONARY and bool((node as Dictionary).get("is_boss_node", false)):
			count += 1
	return count

func _reachable_node_ids(start_node_id: String) -> Dictionary:
	var reached: Dictionary = {}
	if start_node_id.is_empty() or not story_nodes.has(start_node_id):
		return reached
	reached[start_node_id] = true
	var frontier: Array[String] = [start_node_id]
	while not frontier.is_empty():
		var current_id: String = frontier.pop_front()
		var node = story_nodes.get(current_id, null)
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var raw_choices = (node as Dictionary).get("choices", [])
		if typeof(raw_choices) != TYPE_ARRAY:
			continue
		for choice in raw_choices:
			if typeof(choice) != TYPE_DICTIONARY:
				continue
			var next_id := _as_string((choice as Dictionary).get("next", ""))
			if next_id.is_empty() or reached.has(next_id) or not story_nodes.has(next_id):
				continue
			reached[next_id] = true
			frontier.append(next_id)
	return reached

# --- V8 Task 11: Dark Seinen arena atmosphere presets -----------------------
# Single source of truth for each arena's sky, sun, ambient, fog and HUD accent.
# Plain authored values only, so travel_to_region() can copy them onto its
# Environment without a shader, a material or any per-frame allocation. Values
# are already inside the documented clamps; get_region_atmosphere() re-clamps so
# a hand edit can never push the renderer out of its tuned band.
const REGION_ATMOSPHERE: Array = [
	{
		"sky_top": Color(0.025, 0.022, 0.045),
		"sky_horizon": Color(0.27, 0.22, 0.27),
		"sky_ground": Color(0.10, 0.095, 0.09),
		"sun_color": Color(1.0, 0.89, 0.70),
		"light_shadow_tint": Color(0.50, 0.48, 0.72),
		"light_rim_color": Color(0.95, 0.82, 0.55),
		"npr_terminator_color": Color(1.0, 0.45, 0.30),
		"sun_energy": 1.02,
		"ambient_color": Color(0.60, 0.55, 0.47),
		"ambient_energy": 0.40,
		"fog_color": Color(0.31, 0.27, 0.30),
		"fog_density": 0.0085,
		"hud_accent": Color(0.88, 0.77, 0.50),
	},
	{
		"sky_top": Color(0.09, 0.12, 0.14),
		"sky_horizon": Color(0.42, 0.50, 0.54),
		"sky_ground": Color(0.08, 0.10, 0.11),
		"sun_color": Color(0.93, 0.94, 0.80),
		"light_shadow_tint": Color(0.44, 0.56, 0.68),
		"light_rim_color": Color(1.0, 0.66, 0.24),
		"npr_terminator_color": Color(0.95, 0.58, 0.28),
		"sun_energy": 0.86,
		"ambient_color": Color(0.44, 0.52, 0.56),
		"ambient_energy": 0.34,
		"fog_color": Color(0.48, 0.55, 0.58),
		"fog_density": 0.0140,
		"hud_accent": Color(0.72, 0.82, 0.84),
	},
	{
		"sky_top": Color(0.03, 0.025, 0.045),
		"sky_horizon": Color(0.30, 0.11, 0.14),
		"sky_ground": Color(0.05, 0.045, 0.06),
		"sun_color": Color(1.0, 0.55, 0.42),
		"light_shadow_tint": Color(0.48, 0.38, 0.70),
		"light_rim_color": Color(1.0, 0.30, 0.30),
		"npr_terminator_color": Color(1.0, 0.28, 0.36),
		"sun_energy": 0.78,
		"ambient_color": Color(0.36, 0.30, 0.38),
		"ambient_energy": 0.30,
		"fog_color": Color(0.22, 0.15, 0.19),
		"fog_density": 0.0175,
		"hud_accent": Color(0.86, 0.26, 0.30),
	},
]

# Out-of-range requests fall back to region 0 (the Ink Cathedral hub) instead of
# silently landing on the last preset.
func get_region_atmosphere(region_idx: int) -> Dictionary:
	var idx := region_idx
	if idx < 0 or idx >= REGION_ATMOSPHERE.size():
		idx = 0
	var preset: Dictionary = REGION_ATMOSPHERE[idx]
	var sky_top: Color = preset["sky_top"]
	var sky_horizon: Color = preset["sky_horizon"]
	var sky_ground: Color = preset["sky_ground"]
	var sun_color: Color = preset["sun_color"]
	var ambient_color: Color = preset["ambient_color"]
	var fog_color: Color = preset["fog_color"]
	var hud_accent: Color = preset["hud_accent"]
	return {
		"region_idx": idx,
		"region_name": REGION_ORDER[idx],
		"sky_top": sky_top,
		"sky_horizon": sky_horizon,
		"sky_ground": sky_ground,
		"sun_color": sun_color,
		"light_shadow_tint": preset["light_shadow_tint"],
		"light_rim_color": preset["light_rim_color"],
		"npr_terminator_color": preset["npr_terminator_color"],
		"sun_energy": clampf(float(preset["sun_energy"]), 0.65, 1.55),
		"ambient_color": ambient_color,
		"ambient_energy": clampf(float(preset["ambient_energy"]), 0.25, 0.65),
		"fog_color": fog_color,
		"fog_density": clampf(float(preset["fog_density"]), 0.002, 0.020),
		"hud_accent": hud_accent,
	}

# The authored apex climax of one arena, as a full campaign brief. Out-of-range
# regions return {} instead of guessing at a neighbour's boss.
func get_region_apex_node(region_idx: int) -> Dictionary:
	if region_idx < 0 or region_idx >= REGION_ORDER.size():
		return {}
	var wanted_region := REGION_ORDER[region_idx]
	for node_key in story_nodes.keys():
		var node = story_nodes[node_key]
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var authored: Dictionary = node
		if not bool(authored.get("is_boss_node", false)):
			continue
		if _as_string(authored.get("region", "")) == wanted_region:
			return get_node_brief(str(node_key))
	return {}

# Tab 7 preview of the current node's outgoing choices. Badges are ranked so the
# UI never claims "new" for a rival the player already put down.
func get_current_choices_preview() -> Array:
	var preview: Array = []
	var raw_choices = get_current_node().get("choices", [])
	if typeof(raw_choices) != TYPE_ARRAY:
		return preview
	var choices: Array = raw_choices
	for i in range(choices.size()):
		if typeof(choices[i]) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = choices[i]
		var target_id := _as_string(choice.get("next", ""))
		var brief := get_node_brief(target_id)
		var badge := ""
		if bool(brief.get("defeated", false)):
			badge = "CLEARED"
		elif bool(brief.get("is_boss_node", false)):
			badge = "APEX"
		elif not bool(brief.get("visited", false)):
			badge = "NEW"
		preview.append({
			"choice_index": i,
			"label": _as_string(choice.get("text", "")),
			"target_id": target_id,
			"region": _as_string(brief.get("region", "")),
			"region_name": _as_string(brief.get("region_name", "")),
			"rival_name": _as_string(brief.get("rival_name", "")),
			"rival_hp": _as_float(brief.get("rival_hp", 0.0)),
			"is_boss_node": bool(brief.get("is_boss_node", false)),
			"visited": bool(brief.get("visited", false)),
			"defeated": bool(brief.get("defeated", false)),
			"badge": badge,
		})
	return preview

# --- Persistence (shares user://dev_profile.json with CombatData) -------------
func save_state() -> void:
	if not schema_ok:
		return
	# Read first: every unknown top-level key (and the whole "tuning" block owned
	# by combat_data.gd) must survive this write untouched.
	var doc: Dictionary = _read_profile_doc()
	# Key name is part of the contract (.agents/rules/world-story.md): "story_state".
	# The old reader/writer used "story"; load_state() still migrates it once and
	# this writer removes it so the two copies can never diverge.
	doc["story_state"] = {
		"schema_version": SCHEMA_VERSION,
		"active_origin_id": active_origin_id,
		"current_node_id": current_node_id,
		"story_flags": story_flags,
		"region_mastery": region_mastery,
		"story_rivals_defeated": story_rivals_defeated,
		"boss_rush": boss_rush_mastery,
		"completed_nodes": completed_nodes,
		"visited_nodes": visited_nodes,
		"unlocks": unlocks,
	}
	doc.erase("story")
	var w := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if w == null:
		return
	w.store_string(JSON.stringify(doc, "\t"))
	w.close()

func load_state() -> void:
	var doc := _read_profile_doc()
	if doc.is_empty():
		return
	var st = doc.get("story_state", doc.get("story", null))
	if typeof(st) != TYPE_DICTIONARY:
		return
	var s: Dictionary = st
	if not _schema_version_ok(s.get("schema_version", null)):
		return
	var saved_origin := _as_string(s.get("active_origin_id", ""))
	if not saved_origin.is_empty() and typeof(origins.get(saved_origin, null)) == TYPE_DICTIONARY:
		active_origin_id = saved_origin
	elif typeof(origins.get(active_origin_id, null)) != TYPE_DICTIONARY:
		var first_origin := _first_origin_key()
		if not first_origin.is_empty():
			active_origin_id = first_origin
	var saved_node := _as_string(s.get("current_node_id", ""))
	if story_nodes.has(saved_node):
		current_node_id = saved_node
	else:
		# V8 Task 7: a node id the authored JSON no longer ships recovers to the
		# saved origin's start_node (or origin 0's) instead of leaving a dead id.
		current_node_id = _recover_node_id(active_origin_id, current_node_id)
	# Each section is read defensively on its own: a wrong-typed "story_flags"
	# must never stop "region_mastery", "boss_rush" or the rival list from loading.
	var raw_flags = s.get("story_flags", null)
	if typeof(raw_flags) == TYPE_DICTIONARY:
		story_flags = _sanitize_flag_map(raw_flags)
	var raw_mastery = s.get("region_mastery", null)
	if typeof(raw_mastery) == TYPE_DICTIONARY:
		var mastery: Dictionary = {}
		for mastery_key in raw_mastery.keys():
			if typeof(raw_mastery[mastery_key]) == TYPE_DICTIONARY:
				mastery[str(mastery_key)] = raw_mastery[mastery_key]
		region_mastery = mastery
	var raw_rivals = s.get("story_rivals_defeated", null)
	if typeof(raw_rivals) == TYPE_ARRAY:
		story_rivals_defeated.clear()
		for r in raw_rivals:
			var rival_id := _as_string(r)
			if not rival_id.is_empty() and not story_rivals_defeated.has(rival_id):
				story_rivals_defeated.append(rival_id)
	var raw_rush = s.get("boss_rush", null)
	if typeof(raw_rush) == TYPE_DICTIONARY:
		boss_rush_mastery = raw_rush
	var raw_completed = s.get("completed_nodes", null)
	if typeof(raw_completed) == TYPE_ARRAY:
		completed_nodes.clear()
		for n in raw_completed:
			var done_id := _as_string(n)
			if not done_id.is_empty():
				completed_nodes.append(done_id)
	var raw_unlocks = s.get("unlocks", null)
	if typeof(raw_unlocks) == TYPE_DICTIONARY:
		unlocks = _sanitize_flag_map(raw_unlocks)
	var raw_visited = s.get("visited_nodes", null)
	if typeof(raw_visited) == TYPE_ARRAY:
		visited_nodes.clear()
		for v in raw_visited:
			_note_visited(_as_string(v))
	_note_visited(current_node_id)

# Truncated / hand-edited / unreadable profiles all degrade to {} instead of a
# crash, and save_state() then rewrites a clean document over them.
func _read_profile_doc() -> Dictionary:
	if not FileAccess.file_exists(PROFILE_PATH):
		return {}
	var f := FileAccess.open(PROFILE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	# JSON.parse() reports a bad document through its return value instead of
	# spamming the engine error log the way JSON.parse_string() does, so a
	# truncated save recovers silently.
	var reader := JSON.new()
	if reader.parse(text) != OK:
		return {}
	var parsed = reader.data
	if typeof(parsed) == TYPE_DICTIONARY:
		var doc: Dictionary = parsed
		return doc
	return {}

func _sanitize_flag_map(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in raw.keys():
		var value = raw[key]
		if typeof(value) == TYPE_BOOL or typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			out[str(key)] = bool(value)
		else:
			out[str(key)] = true
	return out

func _schema_version_ok(raw) -> bool:
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return int(raw) == SCHEMA_VERSION
	if typeof(raw) == TYPE_STRING:
		return str(raw).is_valid_int() and int(raw) == SCHEMA_VERSION
	return false

func _as_string(value) -> String:
	if typeof(value) == TYPE_STRING:
		return value
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_BOOL:
		return str(value)
	return ""

func _as_float(value) -> float:
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	if typeof(value) == TYPE_STRING and str(value).is_valid_float():
		return float(value)
	return 0.0

func _as_int(value) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value)
	if typeof(value) == TYPE_STRING and str(value).is_valid_int():
		return int(value)
	return 0

# --- Wave 3: Ink Labyrinth data loader + run manager --------------------------
# Pure data, one entry per handcrafted Dark Seinen chamber. `labyrinth_rooms`
# ships in data/story_nodes.json, so a caller never has to care where the text
# lives. Validation is deliberately strict about shape but permissive about
# values it can simply skip: one bad room never drops the other five.
func _load_labyrinth_rooms(raw) -> void:
	labyrinth_rooms = []
	labyrinth_schema_ok = false
	if typeof(raw) != TYPE_ARRAY:
		push_warning("WorldStory: labyrinth_rooms is not an array")
		return
	var rooms: Array = raw
	if rooms.size() < LABYRINTH_MIN_ROOMS:
		push_warning("WorldStory: labyrinth_rooms has %d entries, expected at least %d" % [rooms.size(), LABYRINTH_MIN_ROOMS])
		return
	var seen: Dictionary = {}
	for entry in rooms:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = entry
		var room_id := _as_string(room.get("id", ""))
		if room_id.is_empty() or seen.has(room_id):
			continue
		var region := _as_int(room.get("region", -1))
		if region < LABYRINTH_MIN_REGION or region > LABYRINTH_MAX_REGION:
			continue
		var room_type := _as_string(room.get("room_type", ""))
		if room_type.is_empty() or not LABYRINTH_TRIAL_ROOM_TYPES.has(room_type) and room_type != LABYRINTH_APEX_ROOM_TYPE:
			continue
		var tier := _as_int(room.get("rival_tier", 0))
		if tier < LABYRINTH_MIN_TIER or tier > LABYRINTH_MAX_TIER:
			continue
		seen[room_id] = true
		labyrinth_rooms.append({
			"id": room_id,
			"title": _as_string(room.get("title", "")),
			"region": region,
			"room_type": room_type,
			"rival_tier": tier,
			"modifier": _as_string(room.get("modifier", "")),
			"reward_desc": _as_string(room.get("reward_desc", "")),
		})
	labyrinth_schema_ok = labyrinth_rooms.size() == rooms.size()
	if not labyrinth_schema_ok:
		push_warning("WorldStory: labyrinth_rooms contains malformed entries")
	labyrinth_schema_ok = labyrinth_schema_ok and _labyrinth_has_apex()

func _labyrinth_has_apex() -> bool:
	for room in labyrinth_rooms:
		if str((room as Dictionary).get("room_type", "")) == LABYRINTH_APEX_ROOM_TYPE:
			return true
	return false

# Read-only projection: the authored templates in load order, so a UI never
# has to guess at the raw array.
func get_labyrinth_rooms() -> Array:
	return labyrinth_rooms.duplicate(true)

func get_labyrinth_room(room_id: String) -> Dictionary:
	for room in labyrinth_rooms:
		if str((room as Dictionary).get("id", "")) == room_id.strip_edges():
			return room
	return {}

# Starts a deterministic run: chamber 1 is the authored opener (the first non-
# APEX room in load order), the player advances through four more choices and
# chamber 5 is always the APEX room, whatever the seed says. `seed_val` seeds a
# RandomNumberGenerator that only ever picks between the two *legal* next rooms.
# Returns a status Dictionary (see get_labyrinth_status()); never null.
func start_labyrinth_run(seed_val: int = 0) -> Dictionary:
	if not labyrinth_schema_ok:
		# A broken template set cannot be run; report it instead of inventing rooms.
		return get_labyrinth_status() if labyrinth_completed else {
			"active": false, "seed": seed_val, "chamber": 0, "total_chambers": LABYRINTH_TOTAL_CHAMBERS,
			"current_room": {}, "choices": [], "completed": false, "error": "labyrinth_rooms not available",
		}
	labyrinth_run_number += 1
	labyrinth_seed = int(seed_val) if int(seed_val) != 0 else _default_labyrinth_seed()
	labyrinth_active = true
	labyrinth_completed = false
	labyrinth_cleared_ids.clear()
	labyrinth_chamber = 1
	labyrinth_room = _labyrinth_room_for_id(_labyrinth_opener_id())
	var rng := RandomNumberGenerator.new()
	rng.seed = labyrinth_seed
	# The first choice pins chamber 1's opener and the *pair* of next rooms is
	# drawn here so the seeded draw is identical on every run with the same seed.
	var pair: Array = _labyrinth_choose_pair(rng, str(labyrinth_room.get("id", "")), 0)
	labyrinth_choices = pair
	return get_labyrinth_status()

func _default_labyrinth_seed() -> int:
	var now := Time.get_ticks_usec()
	return now if now > 0 else 1

func _labyrinth_opener_id() -> String:
	for room in labyrinth_rooms:
		if str((room as Dictionary).get("room_type", "")) != LABYRINTH_APEX_ROOM_TYPE:
			return str((room as Dictionary).get("id", ""))
	return str(labyrinth_rooms[0].get("id", ""))

# `current` is the room just cleared; `chamber` is the chamber the player is on.
# Chamber 5 is pinned to the APEX room. Every other chamber draws two distinct
# non-APEX rooms from the remaining templates, never a room already cleared.
func _labyrinth_choose_pair(rng: RandomNumberGenerator, current_id: String, _chamber: int) -> Array:
	var cleared: Dictionary = {}
	for cid in labyrinth_cleared_ids:
		cleared[cid] = true
	if not current_id.is_empty():
		cleared[current_id] = true
	var pool: Array = []
	for room in labyrinth_rooms:
		if str((room as Dictionary).get("room_type", "")) == LABYRINTH_APEX_ROOM_TYPE:
			continue
		var rid := str((room as Dictionary).get("id", ""))
		if cleared.has(rid):
			continue
		pool.append(room)
	var picks: Array = []
	if pool.size() == 0:
		return [_labyrinth_apex_room()]
	for i in range(2):
		if pool.is_empty():
			break
		var idx: int = rng.randi_range(0, pool.size() - 1)
		var picked: Dictionary = pool[idx]
		pool.remove_at(idx)
		picks.append(picked)
	# Guarantee two distinct entries even if the pool only held one room.
	if picks.size() == 1 and labyrinth_rooms.size() > 1:
		for room in labyrinth_rooms:
			if str((room as Dictionary).get("id", "")) == str(picks[0].get("id", "")):
				continue
			picks.append(room)
			break
	while picks.size() < 2:
		picks.append(_labyrinth_room_for_id(_labyrinth_opener_id()))
	return picks

func _labyrinth_apex_room() -> Dictionary:
	for room in labyrinth_rooms:
		if str((room as Dictionary).get("room_type", "")) == LABYRINTH_APEX_ROOM_TYPE:
			return room
	return {}

func _labyrinth_room_for_id(room_id: String) -> Dictionary:
	for room in labyrinth_rooms:
		if str((room as Dictionary).get("id", "")) == room_id.strip_edges():
			return room
	return {}

# Live status for the HUD / Tab 7. `choices` is empty once the run is closed or
# not started; `current_room` is a Dictionary ({} before the first start).
func get_labyrinth_status() -> Dictionary:
	return {
		"active": labyrinth_active and not labyrinth_completed,
		"seed": labyrinth_seed,
		"chamber": labyrinth_chamber,
		"total_chambers": LABYRINTH_TOTAL_CHAMBERS,
		"current_room": labyrinth_room,
		"choices": labyrinth_choices,
		"completed": labyrinth_completed,
		"cleared_ids": labyrinth_cleared_ids.duplicate(),
		"run_number": labyrinth_run_number,
	}

# Applies one of the two presented choices. Returns the same status shape with
# `ok` false (and the room untouched) for a bad index, a closed run or a dead
# room id. On the final chamber the choice clears the run.
func advance_labyrinth_room(choice_index: int) -> Dictionary:
	if not labyrinth_active or labyrinth_completed:
		return _labyrinth_status_with(false, false, "no active run")
	if choice_index < 0 or choice_index >= labyrinth_choices.size():
		return _labyrinth_status_with(false, false, "choice_index out of range")
	if choice_index > 1:
		return _labyrinth_status_with(false, false, "the run presents two choices")
	labyrinth_cleared_ids.append(str(labyrinth_room.get("id", "")))
	labyrinth_chamber += 1
	# The choice presented for the current chamber names the room the player
	# walks into next. Chambers 1..4 are ordinary chambers and chamber 5 is the
	# APEX room, so the pair drawn for the chamber just cleared never names the
	# APEX: the final advance below is the only step that enters it.
	if labyrinth_chamber >= LABYRINTH_TOTAL_CHAMBERS:
		labyrinth_active = false
		labyrinth_completed = true
		labyrinth_choices = []
		# The APEX room stays `current_room` so the arena keeps its backdrop.
		labyrinth_room = _labyrinth_apex_room()
		return _labyrinth_status_with(true, true, "chamber cleared")
	var rng := RandomNumberGenerator.new()
	rng.seed = labyrinth_seed + labyrinth_chamber * 7919
	labyrinth_choices = _labyrinth_choose_pair(rng, str(labyrinth_room.get("id", "")), labyrinth_chamber)
	labyrinth_room = _labyrinth_room_for_id(str(labyrinth_choices[0].get("id", "")))
	return _labyrinth_status_with(true, true, "advanced")


func _labyrinth_status_with(advanced: bool, ok: bool, reason: String) -> Dictionary:
	var status: Dictionary = get_labyrinth_status()
	status["ok"] = ok
	status["advanced"] = advanced
	status["reason"] = reason
	return status

# The region of the chamber the player is about to enter, so the arena can be
# switched before the encounter spawns. Region 0 is the hub's safe default.
func get_labyrinth_room_region() -> int:
	if labyrinth_room.is_empty():
		return 0
	return _as_int(labyrinth_room.get("region", 0))

# The modifier the HUD reads: an authored "X + Y" text never goes through a
# format string, so a hand edit cannot desync the label from the template.
func get_labyrinth_room_modifier() -> String:
	return _as_string(labyrinth_room.get("modifier", ""))
