extends Node

# F1.5: draws the whole static arena as ONE merged mesh in the region's shared cel
# material (plus its outline). The source meshes stay where they are for physics,
# destruction and tests; they are only moved off every render layer. A source that
# gets hidden, freed or recoloured changes the signature and rebuilds the batch.

const ArenaCel := preload("res://arena_cel.gd")
const ArenaPaint := preload("res://arena_paint.gd")
# Merged meshes by content, so a region and look are baked only once a session.
const CACHE_MAX: int = 8
static var _cache: Dictionary = {}
var cache_hits: int = 0
const SCENE_PROPS: Array[String] = ["Floor", "AbyssalSpire", "SpireSummitPlatform", "RuinedGreatArchLeft",
	"RuinedGreatArchRight", "SkySanctumLow", "SkySanctumHigh"]

var player: Node
var story: Node
var bounds: Node = null
var region: int = 0
var batch: MeshInstance3D = null
var rebuild_count: int = 0
var source_count: int = 0
var _signature: int = 0
var _sources: Array[MeshInstance3D] = []
var to_sun: Vector3 = Vector3(0.45, 0.75, 0.48).normalized()
var floor_pattern: int = 0
var shadow_count: int = 0

func set_paint(p_to_sun: Vector3, p_pattern: int) -> void:
	if p_to_sun.is_equal_approx(to_sun) and p_pattern == floor_pattern:
		return
	to_sun = p_to_sun
	floor_pattern = p_pattern
	# Baked on the next frame, so a region change that also changes the look
	# bakes once, after the old landmarks are gone.
	_signature = 0

func setup(p_player: Node, p_story: Node) -> void:
	player = p_player
	story = p_story
	batch = ArenaCel.make_batch_node("ArenaBatch")
	add_child(batch)

func set_region(idx: int) -> void:
	region = clampi(idx, 0, 2)
	batch.material_override = ArenaCel.material(region)
	_signature = 0

func _process(_delta: float) -> void:
	refresh()

# Cheap when nothing changed: one walk and one hash, no mesh work.
func refresh() -> void:
	if batch == null:
		return
	_collect()
	var sig: int = hash([to_sun, floor_pattern])
	for mi in _sources:
		sig = hash([sig, mi.get_instance_id(), ArenaCel.tint_of(mi)])
	if sig == _signature:
		return
	_signature = sig
	for mi in _sources:
		mi.layers = 0
	var key: int = _content_key()
	if _cache.has(key):
		cache_hits += 1
		batch.mesh = _cache[key][0]
		shadow_count = _cache[key][1]
	else:
		var baked: ArrayMesh = ArenaCel.merge(_sources, _bake_paint())
		batch.mesh = baked
		if _cache.size() >= CACHE_MAX:
			_cache.erase(_cache.keys()[0])
		_cache[key] = [baked, shadow_count]
	batch.global_transform = Transform3D.IDENTITY
	source_count = _sources.size()
	rebuild_count += 1

# Everything the merged mesh depends on: each prop's shape, place and colour, plus
# the sun, floor pattern and wall radius. Node identity changes on every region
# load, so it is deliberately not part of this.
func _content_key() -> int:
	var parts: Array = [to_sun, floor_pattern, bounds.radius if is_instance_valid(bounds) else 46.0]
	for mi in _sources:
		parts.append_array([mi.mesh.get_class(), mi.mesh.get_aabb(), mi.global_transform, ArenaCel.tint_of(mi)])
	return hash(parts)

func _bake_paint() -> RefCounted:
	var casters: Array = []
	var walls: Array = []
	var floor_tint := Color(0.3, 0.3, 0.3)
	for mi in _sources:
		if mi.has_meta("arena_no_ao"):
			floor_tint = ArenaCel.tint_of(mi)
		elif is_instance_valid(bounds) and bounds.is_ancestor_of(mi):
			walls.append(mi)
		else:
			casters.append(mi)
	var paint: RefCounted = ArenaPaint.new()
	var radius: float = bounds.radius if is_instance_valid(bounds) else 46.0
	paint.build(casters, walls, to_sun, floor_tint, floor_pattern, radius)
	shadow_count = paint.shadow_count
	return paint

func _collect() -> void:
	_sources.clear()
	var scene: Node = get_parent()
	for prop in SCENE_PROPS:
		var body: Node = scene.get_node_or_null(NodePath(prop))
		if body != null:
			var mi := body.get_node_or_null("MeshInstance3D") as MeshInstance3D
			if mi != null:
				if prop == "Floor":
					mi.set_meta("arena_no_ao", true)
				_add(mi)
	var vfx: Object = player.get("dash_vfx") if player != null else null
	if vfx != null:
		var entries: Array = []
		entries.append_array(vfx.destructible_pillars)
		entries.append_array(vfx.shortcut_gates)
		for entry in entries:
			var root: Variant = entry.get("root", null)
			if is_instance_valid(root) and not (root as Node).is_queued_for_deletion():
				_walk(root)
	if story != null and is_instance_valid(story.landmark_root):
		_walk(story.landmark_root)
	if is_instance_valid(bounds):
		_walk(bounds)

func _walk(node: Node) -> void:
	if node is MeshInstance3D:
		_add(node as MeshInstance3D)
	for child in node.get_children():
		_walk(child)

func _add(mi: MeshInstance3D) -> void:
	if mi.mesh != null and mi.is_visible_in_tree() and not mi.is_queued_for_deletion():
		_sources.append(mi)
