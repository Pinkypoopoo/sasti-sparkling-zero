extends Node

# Draws the whole static arena as ONE merged mesh in the region's shared cel
# material (plus its outline). The source meshes stay where they are for physics,
# destruction and tests; they are only moved off every render layer.
#
# The merged mesh is baked on the PC (tools/bake_arenas.gd) and only loaded here.
# Blocks built in the Tab 6 editor go into a second, small merged mesh, so they
# never put the committed bakes out of date.
#
# It is rebuilt at runtime only when what it depends on really differs (a Tab 5
# sun or look edit, a wall radius), a few milliseconds per frame. Smashed pieces
# are hidden by the shader, so a fight never re-bakes anything.

const ArenaCel := preload("res://arena_cel.gd")
const ArenaPaint := preload("res://arena_paint.gd")
# Bump when the baking code changes what a mesh contains.
const BAKE_VERSION: int = 2
const BAKED_PATH: String = "res://data/baked/arena_%d.res"
const GATE_PATH: String = "res://data/baked/arena_%d_gate.res" # the same arena with the gate in its wall (TARGET)
const USER_PATH: String = "user://baked_arena_%d_%d.res"
const MAX_PIECES: int = 64
const CACHE_MAX: int = 8
const SCENE_PROPS: Array[String] = ["Floor", "AbyssalSpire", "SpireSummitPlatform", "RuinedGreatArchLeft",
	"RuinedGreatArchRight", "SkySanctumLow", "SkySanctumHigh"]
static var _cache: Dictionary = {}

var player: Node
var story: Node
var bounds: Node = null
var region: int = 0
var batch: MeshInstance3D = null
var user_batch: MeshInstance3D = null
var to_sun: Vector3 = Vector3(0.45, 0.75, 0.48).normalized()
var floor_pattern: int = 0
var shadow_count: int = 0
var source_count: int = 0
var rebuild_count: int = 0 # times the drawn mesh was swapped
var bake_count: int = 0 # times it had to be merged here, not just loaded
var walk_count: int = 0
var cache_hits: int = 0
var bake_origin: String = "" # "file", "user", "memory" or "runtime"
var use_files: bool = true
# Headless runs bake at once so tests see the result on the next frame.
var sliced: bool = DisplayServer.get_name() != "headless"

var _sources: Array[MeshInstance3D] = []
var _records: Array = []
var _user_records: Array = []
var _user_key: int = 0
var _pieces: Array[Node3D] = []
var _gone := PackedFloat32Array()
var _dirty: bool = true
var _was_shown: bool = true
var _seen: Vector3i = Vector3i(-1, -1, -1)
var _key: int = 0
var _shown_region: int = -1
var _job: Array[Callable] = []
var _job_next: int = 0
var _job_key: int = 0

func set_paint(p_to_sun: Vector3, p_pattern: int) -> void:
	if p_to_sun.is_equal_approx(to_sun) and p_pattern == floor_pattern:
		return
	to_sun = p_to_sun
	floor_pattern = p_pattern
	_dirty = true

func setup(p_player: Node, p_story: Node) -> void:
	player = p_player
	story = p_story
	_gone.resize(MAX_PIECES)
	batch = ArenaCel.make_batch_node("ArenaBatch")
	add_child(batch)
	user_batch = ArenaCel.make_batch_node("ArenaUserBatch")
	add_child(user_batch)
	# Loaded up front: a region change must not wait on the disk.
	for r in range(3):
		_load_mesh(BAKED_PATH % r)
		_load_mesh(GATE_PATH % r)

func set_region(idx: int) -> void:
	region = clampi(idx, 0, 2)
	batch.material_override = ArenaCel.material(region)
	user_batch.material_override = batch.material_override
	_dirty = true

func mark_dirty() -> void:
	_dirty = true

func baking() -> bool:
	return not _job.is_empty()

# Nothing left to load or merge.
func settled() -> bool:
	return not _dirty and _job.is_empty() and batch != null and batch.mesh != null

func hidden_pieces() -> int:
	var n: int = 0
	for g in _gone:
		n += int(g)
	return n

func _process(_delta: float) -> void:
	refresh()
	_step_job()

# Cheap when nothing changed: three counters and the few smashable pieces.
func refresh() -> void:
	if batch == null:
		return
	var now := Vector3i(_revision(player.get("dash_vfx") if player != null else null, "arena_revision"),
		_revision(story, "landmark_revision"), _revision(bounds, "revision"))
	if now != _seen:
		_seen = now
		_dirty = true
	var shown: bool = batch.is_visible_in_tree()
	if shown and not _was_shown:
		_dirty = true
	_was_shown = shown
	if _dirty:
		_dirty = false
		_collect()
		_resolve()
		_build_user()
	_sync_pieces()

static func _revision(node: Variant, property: String) -> int:
	return int(node.get(property)) if is_instance_valid(node) else 0

func _resolve() -> void:
	var key: int = _content_key()
	if key == _key and batch.mesh != null:
		_job.clear()
		return
	if _job_key == key and not _job.is_empty():
		return
	_job.clear()
	if _cache.has(key):
		cache_hits += 1
		_show(_cache[key], key, "memory")
		return
	if use_files:
		for entry in [[BAKED_PATH % region, "file"], [GATE_PATH % region, "file"], [USER_PATH % [region, key], "user"]]:
			var found: ArrayMesh = _load_mesh(entry[0])
			if found != null and (str(found.get_meta("bake_key", "")) == str(key) or _same(found)):
				_remember(key, found)
				_show(found, key, entry[1])
				return
	if not batch.is_visible_in_tree() and batch.mesh != null: # nobody sees it (the living arena hides it): merged when it is shown again
		return
	_start_job(key)
	if not sliced:
		_run_job(0)
		return
	# Never show another region's arena while baking: this region's committed bake
	# stands in, however old, and only a missing file costs a hitch.
	if _shown_region != region:
		var stand_in: ArrayMesh = _load_mesh(BAKED_PATH % region)
		if stand_in == null:
			_run_job(0)
		else:
			_show(stand_in, 0, "file")

static func _load_mesh(path: String) -> ArrayMesh:
	return load(path) as ArrayMesh if ResourceLoader.exists(path) else null

func _show(mesh: ArrayMesh, key: int, origin: String) -> void:
	batch.mesh = mesh
	batch.global_transform = Transform3D.IDENTITY
	bake_origin = origin
	_key = key
	_shown_region = region
	shadow_count = int(mesh.get_meta("shadow_count", 0))
	rebuild_count += 1
	# The material may still hold the last mesh's smashed pieces.
	_push_pieces()

func _remember(key: int, mesh: ArrayMesh) -> void:
	if _cache.size() >= CACHE_MAX:
		_cache.erase(_cache.keys()[0])
	_cache[key] = mesh

# The bake as a queue of small steps over the collected records.
func _start_job(key: int) -> void:
	var paint: RefCounted = ArenaPaint.new()
	var merger: RefCounted = ArenaCel.Merger.new()
	var floor_tint := Color(0.3, 0.3, 0.3)
	var records: Array = _records.duplicate()
	for rec in records:
		if rec["no_ao"]:
			floor_tint = rec["tint"]
	var steps: Array[Callable] = paint.units(records, to_sun, floor_tint, floor_pattern, _radius())
	for rec in records:
		steps.append(merger.add.bind(rec))
	steps.append(_finish_job.bind(merger, paint, key))
	_job = steps
	_job_next = 0
	_job_key = key
	bake_count += 1

func _step_job() -> void:
	if _job.is_empty():
		return
	var ds: Node = player.get("data_store") if player != null else null
	_run_job(int(1000.0 * (ds.tuning_get("arena_bake_ms", 4.0) if ds != null else 4.0)))

# budget_usec 0 runs everything.
func _run_job(budget_usec: int) -> void:
	var start: int = Time.get_ticks_usec()
	while _job_next < _job.size():
		var step: Callable = _job[_job_next]
		_job_next += 1
		step.call()
		if budget_usec > 0 and Time.get_ticks_usec() - start >= budget_usec:
			return

func _finish_job(merger: RefCounted, paint: RefCounted, key: int) -> void:
	var mesh: ArrayMesh = merger.finish(paint)
	_job = []
	_job_next = 0
	if mesh == null:
		return
	mesh.set_meta("bake_key", str(key))
	mesh.set_meta("shadow_count", paint.shadow_count)
	_remember(key, mesh)
	if sliced and use_files:
		# One saved bake per region: every slider drag would otherwise leave a file.
		for file_name in DirAccess.get_files_at("user://"):
			if file_name.begins_with("baked_arena_%d_" % region):
				DirAccess.remove_absolute("user://" + file_name)
		ResourceSaver.save(mesh, USER_PATH % [region, key], ResourceSaver.FLAG_COMPRESS)
	_show(mesh, key, "runtime")

# For tools/bake_arenas.gd: what the committed file for this region should hold.
func current_key() -> int:
	return _key

func _radius() -> float:
	return bounds.radius if is_instance_valid(bounds) else 46.0

# Everything the merged mesh depends on. Rounded to centimetres so the PC that
# bakes and the phone that loads agree. Visibility is deliberately not part of it.
func _content_key() -> int:
	return hash(_content(100.0))

# A phone's chip rounds the last digit of a sine or a sum otherwise than the PC that baked, so 27.5 cm is 27 here and 28 there and the key above differs
# although the arena is the same. The committed bakes therefore also carry the numbers themselves, in millimetres, and 2 mm more or less is the same arena.
# (Without it the iQOO 12 merged every arena itself: 11.7 s of loading for the Megastructure.)
func _same(baked: ArrayMesh) -> bool:
	var other: PackedInt64Array = baked.get_meta("bake_nums", PackedInt64Array())
	if other.is_empty():
		return false
	var mine: PackedInt64Array = content_mm()
	if other.size() != mine.size():
		return false
	for i in range(mine.size()):
		if absi(other[i] - mine[i]) > 2:
			return false
	return true

func content_mm() -> PackedInt64Array:
	return _content(1000.0)

func _content(unit: float) -> PackedInt64Array:
	var whole: int = 1 if unit < 1000.0 else 1000 # numbers that have to be equal, not near
	var nums := PackedInt64Array([BAKE_VERSION * whole, floor_pattern * whole, _q(_radius(), unit), _q(to_sun.x, unit), _q(to_sun.y, unit), _q(to_sun.z, unit)])
	for rec in _records:
		var box: AABB = (rec["mesh"] as Mesh).get_aabb()
		var xf: Transform3D = rec["xf"]
		var tint: Color = rec["tint"]
		nums.append(hash((rec["mesh"] as Mesh).get_class()))
		nums.append(int(rec["piece"]) * whole)
		for v in [box.position, box.size, xf.origin, xf.basis.x, xf.basis.y, xf.basis.z]:
			nums.append_array(PackedInt64Array([_q(v.x, unit), _q(v.y, unit), _q(v.z, unit)]))
		nums.append_array(PackedInt64Array([_q(tint.r, unit), _q(tint.g, unit), _q(tint.b, unit)]))
	return nums

static func _q(value: float, unit: float) -> int:
	return roundi(value * unit)

func _collect() -> void:
	walk_count += 1
	_sources.clear()
	_records.clear()
	_pieces.clear()
	_gone.fill(0.0)
	_push_pieces()
	var scene: Node = get_parent()
	for prop in SCENE_PROPS:
		var body: Node = scene.get_node_or_null(NodePath(prop))
		if body != null:
			var mi := body.get_node_or_null("MeshInstance3D") as MeshInstance3D
			if mi != null:
				if prop == "Floor":
					mi.set_meta("arena_no_ao", true)
				_add(mi, null, false)
	var vfx: Object = player.get("dash_vfx") if player != null else null
	var built: Array = [] # [root, upper] of the player's own blocks
	if vfx != null:
		for entry in vfx.destructible_pillars:
			var root: Variant = entry.get("root", null)
			if not _alive(root):
				continue
			if bool(entry.get("user_placed", false)):
				built.append([root, entry.get("upper", null)])
			else:
				_walk(root, entry.get("upper", null), null, false)
		for gate in vfx.shortcut_gates:
			var root: Variant = gate.get("root", null)
			if _alive(root):
				# The beacon changes colour in play, so it stays its own mesh.
				_walk(root, null, gate.get("beacon_mat", null), false)
	if story != null and is_instance_valid(story.landmark_root):
		_walk(story.landmark_root, null, null, false)
	if is_instance_valid(bounds):
		_walk(bounds, null, null, true)
	# Last, so they never shift the piece ids the committed bakes were made with.
	var from: int = _records.size()
	for block in built:
		_walk(block[0], block[1], null, false)
	_user_records = _records.slice(from)
	_records.resize(from)
	source_count = _sources.size()

static func _alive(node: Variant) -> bool:
	return is_instance_valid(node) and not (node as Node).is_queued_for_deletion()

# holder: the part of this prop that breaks off. skip_mat: a mesh left alone.
func _walk(node: Node, holder: Variant, skip_mat: Variant, wall: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if skip_mat == null or mi.material_override != skip_mat:
			var piece: Node3D = null
			if holder != null and is_instance_valid(holder) and (holder as Node).is_ancestor_of(mi):
				piece = holder
			elif mi.is_in_group("destructible_pillars"):
				piece = mi
			_add(mi, piece, wall)
	for child in node.get_children():
		_walk(child, holder, skip_mat, wall)

func _add(mi: MeshInstance3D, piece: Node3D, wall: bool) -> void:
	if mi.mesh == null or mi.is_queued_for_deletion():
		return
	var id: int = 0
	if piece != null:
		# Baked whole even while smashed or squashed; the shader hides it.
		if piece != mi:
			piece.scale = Vector3.ONE
		var was: bool = piece.visible
		piece.visible = true
		var seen: bool = mi.is_visible_in_tree()
		piece.visible = was
		if not seen:
			return
		id = _pieces.find(piece) + 1
		if id == 0 and _pieces.size() < MAX_PIECES - 1:
			_pieces.append(piece)
			id = _pieces.size()
	elif not mi.is_visible_in_tree():
		return
	mi.layers = 0
	_sources.append(mi)
	_records.append({"mesh": mi.mesh, "xf": mi.global_transform, "tint": ArenaCel.tint_of(mi),
		"piece": id, "no_ao": mi.has_meta("arena_no_ao"), "wall": wall})

# Player-built blocks: merged here and now (only a few boxes), with their painted
# shadows, whenever they or the sun change.
func _build_user() -> void:
	if _user_records.is_empty():
		user_batch.mesh = null
		_user_key = 0
		return
	var parts: Array = [to_sun, _radius()]
	for rec in _user_records:
		parts.append_array([rec["xf"], rec["tint"], rec["piece"]])
	var key: int = hash(parts)
	if key == _user_key and user_batch.mesh != null:
		return
	_user_key = key
	var floor_tint := Color(0.3, 0.3, 0.3)
	var lit: Array = _user_records.duplicate()
	for rec in _records:
		if rec["no_ao"]:
			floor_tint = rec["tint"]
		if rec["wall"]:
			lit.append(rec)
	var paint: RefCounted = ArenaPaint.new()
	paint.build(lit, to_sun, floor_tint, -1, _radius())
	var merger: RefCounted = ArenaCel.Merger.new()
	for rec in _user_records:
		merger.add(rec)
	user_batch.mesh = merger.finish(paint)
	user_batch.global_transform = Transform3D.IDENTITY

func _sync_pieces() -> void:
	var changed: bool = false
	for i in range(_pieces.size()):
		var gone: float = 0.0 if is_instance_valid(_pieces[i]) and _pieces[i].visible else 1.0
		if _gone[i + 1] != gone:
			_gone[i + 1] = gone
			changed = true
	if changed:
		_push_pieces()

func _push_pieces() -> void:
	var mat := batch.material_override as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("piece_gone", _gone)
	if mat.next_pass is ShaderMaterial:
		(mat.next_pass as ShaderMaterial).set_shader_parameter("piece_gone", _gone)
