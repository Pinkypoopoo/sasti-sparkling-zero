extends Node

# B5 rule: apart from the 2-3 frame hit flash, no effect may cover more than
# fx_max_screen of the view. Watched effect meshes are shrunk when they would.

var player: Node = null
var watched: Array[MeshInstance3D] = []
var shrink_count: int = 0

func setup(p_player: Node) -> void:
	player = p_player
	# After the effects have scaled themselves for this frame.
	process_priority = 900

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
	# Straddling the lens: the effect is around or against the camera.
	if behind > 0 and box.grow(0.5).has_point(cam.global_position):
		return 1.0
	var clipped: Rect2 = rect.intersection(Rect2(Vector2.ZERO, view))
	return clipped.get_area() / maxf(1.0, view.x * view.y)

func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or player == null or player.data_store == null:
		return
	var cap: float = player.data_store.tuning_get("fx_max_screen", 0.3)
	for mesh in watched:
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree():
			continue
		var share: float = coverage(cam, mesh)
		if share > cap:
			# A camera inside the shell cannot be shrunk out of the way in one step.
			mesh.scale *= maxf(0.25, sqrt(cap / share))
			shrink_count += 1
