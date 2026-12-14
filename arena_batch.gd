extends Node

# F1.5: draws the whole static arena as ONE merged mesh in the region's shared cel
# material (plus its outline). The source meshes stay where they are for physics,
# destruction and tests; they are only moved off every render layer. A source that
# gets hidden, freed or recoloured changes the signature and rebuilds the batch.

const ArenaCel := preload("res://arena_cel.gd")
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

func setup(p_player: Node, p_story: Node) -> void:
	player = p_player
	story = p_story
	batch = ArenaCel.make_batch_node("ArenaBatch")
	add_child(batch)

func set_region(idx: int) -> void:
	region = clampi(idx, 0, 2)
	batch.material_override = ArenaCel.material(region)
	_signature = 0
	refresh()

func _process(_delta: float) -> void:
	refresh()

# Cheap when nothing changed: one walk and one hash, no mesh work.
func refresh() -> void:
	if batch == null:
		return
	_collect()
	var sig: int = 17
	for mi in _sources:
		sig = hash([sig, mi.get_instance_id(), ArenaCel.tint_of(mi)])
	if sig == _signature:
		return
	_signature = sig
	for mi in _sources:
		mi.layers = 0
	batch.mesh = ArenaCel.merge(_sources)
	batch.global_transform = Transform3D.IDENTITY
	source_count = _sources.size()
	rebuild_count += 1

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
