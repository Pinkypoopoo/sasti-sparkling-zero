extends Node

# B5 rule: apart from the 2-3 frame hit flash, no effect may cover more than
# fx_max_screen of the view. Watched effect meshes are shrunk when they would.

var player: Node = null
var watched: Array[MeshInstance3D] = []
var shrink_count: int = 0
var enabled: bool = true # off only for the benchmark's A/B
# Mesh -> [scale we set, scale it had], so a shrink never sticks to a pooled mesh.
var _held: Dictionary = {}

func setup(p_player: Node) -> void:
	player = p_player
	# Once per frame, just before the draw: effects and their tweens are done.
	RenderingServer.frame_pre_draw.connect(apply)

func watch(mesh: MeshInstance3D) -> void:
	if mesh != null and not watched.has(mesh):
		watched.append(mesh)

# Share of the screen the mesh's bounds cover, 0..1.
static func coverage(cam: Camera3D, mesh: MeshInstance3D) -> float:
	var box: AABB = mesh.global_transform * mesh.get_aabb()
	var view: Vector2 = cam.get_viewport().get_visible_rect().size
	var rect := Rect2()
	var seen: int = 0
	var behind: int = 0
	for i in range(8):
		var corner: Vector3 = box.get_endpoint(i)
		if cam.is_position_behind(corner):
			behind += 1
			continue
		var at: Vector2 = cam.unproject_position(corner)
		rect = Rect2(at, Vector2.ZERO) if seen == 0 else rect.expand(at)
		seen += 1
	if seen == 0:
		return 0.0
	# Straddling the lens: the effect is around or against the camera. The margin
	# follows the mesh's size, so a tiny particle beside the eye is not "100%".
	if behind > 0 and box.grow(minf(0.5, box.get_longest_axis_size())).has_point(cam.global_position):
		return 1.0
	var clipped: Rect2 = rect.intersection(Rect2(Vector2.ZERO, view))
	return clipped.get_area() / maxf(1.0, view.x * view.y)

func apply() -> void:
	if not enabled or not is_inside_tree():
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or player == null or player.data_store == null:
		return
	var cap: float = player.data_store.tuning_get("fx_max_screen", 0.3)
	for mesh in watched:
		if not is_instance_valid(mesh):
			continue
		if _held.has(mesh):
			if mesh.scale.is_equal_approx(_held[mesh][0]):
				mesh.scale = _held[mesh][1]
				mesh.force_update_transform()
			_held.erase(mesh)
		if not mesh.is_visible_in_tree():
			continue
		var share: float = coverage(cam, mesh)
		if share <= cap:
			continue
		var before: Vector3 = mesh.scale
		# A box is not linear in scale up close, so step until it fits.
		for i in range(6):
			mesh.scale *= maxf(0.25, sqrt(cap / share) * 0.98)
			mesh.force_update_transform()
			share = coverage(cam, mesh)
			if share <= cap:
				break
		# Centred on the lens: no shrink fits it, so it sits out this frame.
		if share > cap:
			mesh.scale = before * 0.001
			mesh.force_update_transform()
		_held[mesh] = [mesh.scale, before]
		shrink_count += 1
