extends Control

# F1.5: draws every material, outline pass and pooled FX mesh once while a region
# loads, behind a short ink curtain, so no first-use shader compile lands mid-fight.
# It renders throwaway proxies that share the real resources; nothing in the game is
# moved or shown.

const WARM_FRAMES: int = 3
const PROXY_DISTANCE: float = 3.0
const PROXY_SCALE: float = 0.01

var player: Node3D
var frames_left: int = 0
var warmed_total: int = 0
var _seen: Dictionary = {}
var _proxies: Array[GeometryInstance3D] = []
var _pending: bool = false
var _format: Array = [] # picture settings the warmed pipelines belong to

func setup(player_ref: Node3D) -> void:
	player = player_ref
	name = "ShaderWarmup"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

# Asks for a pass on the next frame, after the region has finished building.
func request() -> void:
	_pending = true

func active() -> bool:
	return frames_left > 0

# Also true while a pass is still waiting to start.
func busy() -> bool:
	return _pending or frames_left > 0

func proxy_count() -> int:
	return _proxies.size()

func _process(_delta: float) -> void:
	if frames_left > 0:
		frames_left -= 1
		if frames_left == 0:
			_clear()
			queue_redraw()
	elif _pending:
		_pending = false
		_start()

func _start() -> void:
	var cam: Camera3D = player.camera if player != null else null
	if cam == null or not cam.is_inside_tree():
		return
	# A pipeline only fits the picture settings it was built for. After a tier or scale change everything counts as new: the old
	# list made the first spell of a fight build its own (150 ms on the Redmi).
	var now: Array = picture_format()
	if now != _format:
		_format = now
		_seen.clear()
	var at: Vector3 = cam.global_transform * Vector3(0.0, 0.0, -PROXY_DISTANCE)
	for node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		_proxy(node as GeometryInstance3D, at)
	# The first-person near-cut materials are not on any mesh until the view
	# changes, which would compile them mid-fight.
	for extra in player.near_cut_proxies():
		extra.position = at
		_proxy(extra, at)
		extra.free()
	# Pieces, strokes and arcs that only exist once somebody strikes: the first blow of the first fight used to build theirs (180 ms).
	for maker in get_tree().get_nodes_in_group("made_late"):
		for extra in maker.warm_meshes():
			extra.position = at
			_proxy(extra, at)
			extra.free()
	if _proxies.is_empty():
		return
	warmed_total += _proxies.size()
	frames_left = WARM_FRAMES
	queue_redraw()

func picture_format() -> Array:
	var vp: Viewport = get_viewport()
	var world: World3D = player.get_world_3d()
	var env: Environment = world.environment if world != null else null
	return [vp.msaa_3d, vp.screen_space_aa, vp.scaling_3d_mode, vp.scaling_3d_scale < 1.0, vp.use_hdr_2d, vp.use_debanding,
		env != null and env.fog_enabled, env != null and env.glow_enabled, env.tonemap_mode if env != null else 0, env != null and env.adjustment_enabled]

# One proxy per distinct (mesh format, materials) pair not warmed yet.
func _proxy(source: GeometryInstance3D, at: Vector3) -> void:
	var copy: GeometryInstance3D = null
	var key: Array = [source.get_class(), source.material_override, source.material_overlay]
	if source is MultiMeshInstance3D:
		var mmi := source as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.multimesh.mesh == null:
			return
		key.append(mmi.multimesh.mesh)
		var multi := MultiMeshInstance3D.new()
		multi.multimesh = _one_instance(mmi.multimesh)
		copy = multi
	elif source is MeshInstance3D:
		var mi := source as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			return
		var mats: Array = []
		for s in range(mi.mesh.get_surface_count()):
			mats.append(mi.get_active_material(s))
		# Meshes sharing a material and vertex layout share a pipeline.
		key.append(mats)
		key.append(mi.mesh.get_class())
		var single := MeshInstance3D.new()
		single.mesh = mi.mesh
		for s in range(mi.mesh.get_surface_count()):
			single.set_surface_override_material(s, mi.get_surface_override_material(s))
		copy = single
	else:
		return
	var id: int = hash(key)
	if _seen.has(id):
		copy.free()
		return
	_seen[id] = true
	copy.material_override = source.material_override
	copy.material_overlay = source.material_overlay
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.get_parent().add_child(copy)
	copy.global_transform = Transform3D(Basis().scaled(Vector3.ONE * PROXY_SCALE), at)
	_proxies.append(copy)

# A pool at rest has every instance scaled to zero, so a proxy sharing it is culled and warms nothing: the cracks then built
# their pipeline when the first spell landed (150 ms on the Redmi). One real instance in the same format is drawn instead.
static func _one_instance(pool: MultiMesh) -> MultiMesh:
	var one := MultiMesh.new()
	one.transform_format = pool.transform_format
	one.use_colors = pool.use_colors
	one.use_custom_data = pool.use_custom_data
	one.mesh = pool.mesh
	one.instance_count = 1
	if pool.transform_format == MultiMesh.TRANSFORM_3D:
		one.set_instance_transform(0, Transform3D.IDENTITY)
	else:
		one.set_instance_transform_2d(0, Transform2D.IDENTITY)
	if pool.use_colors:
		one.set_instance_color(0, Color.WHITE)
	if pool.use_custom_data:
		one.set_instance_custom_data(0, Color(1.0, 0.5, 0.0, 0.0))
	return one

func _clear() -> void:
	for p in _proxies:
		if is_instance_valid(p):
			p.free()
	_proxies.clear()

# The parent is mid-teardown here, so the proxies cannot be removed right now.
func _exit_tree() -> void:
	for p in _proxies:
		if is_instance_valid(p):
			p.queue_free()
	_proxies.clear()

# The letters of the hit words and the combo counter at their own sizes (dash_vfx.gd _draw_word / _draw_break, dev_studio.gd):
# the outlined CLANNG! of the first heavy parry built them on the spot (50 ms on the Redmi, inside the engine).
func _warm_letters(speck: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	var view: Vector2 = get_viewport_rect().size
	var word_px: int = int(clampf(view.y * 0.075, 24.0, 72.0))
	draw_string_outline(font, Vector2(0.0, view.y * 0.3), "CLANG!BREK", HORIZONTAL_ALIGNMENT_LEFT, -1, word_px, 10, speck)
	draw_string(font, Vector2(0.0, view.y * 0.3), "CLANG!BREK", HORIZONTAL_ALIGNMENT_LEFT, -1, word_px, speck)
	draw_string(font, Vector2(0.0, view.y * 0.6), "BREAK", HORIZONTAL_ALIGNMENT_LEFT, -1, int(clampf(view.x * 0.085, 30.0, 96.0)), speck)
	for px in [14, 20, 30, 36, 42, 48]:
		draw_string(font, Vector2(0.0, view.y * 0.9), "0123456789 HIT", HORIZONTAL_ALIGNMENT_LEFT, -1, px, speck)

func _draw() -> void:
	if frames_left > 0:
		draw_rect(get_viewport_rect(), Color(0.02, 0.015, 0.025))
		# One speck of every 2D shape the hit overlays use (dash_vfx.gd ScreenSlash, ComicImpactLayer): the first impact slash of
		# a fight built its canvas pipeline on the spot (74 ms on the Redmi).
		var speck := Color(0.02, 0.015, 0.025)
		var tri := PackedVector2Array([Vector2(2.0, 2.0), Vector2(4.0, 2.0), Vector2(2.0, 4.0)])
		draw_colored_polygon(tri, speck)
		draw_line(tri[0], tri[1], speck, 2.0)
		draw_line(tri[0], tri[1], speck)
		draw_line(tri[0], tri[1], speck, 2.0, true)
		draw_polyline(tri, speck, 2.0)
		draw_polyline(tri, speck, 2.0, true)
		draw_circle(Vector2(3.0, 3.0), 2.0, speck)
		draw_arc(Vector2(3.0, 3.0), 2.0, 0.0, 3.0, 6, speck, 2.0)
		_warm_letters(speck)
