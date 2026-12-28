extends Node3D

# Wall slams and ink blood. Three pooled MultiMeshes (cracks, floor splats,
# flying drops), so the whole lot is three draw calls however busy the fight is.
# Concrete chunks and dust come from the existing dash_vfx pools and their caps.

const StallLog := preload("res://stall_log.gd")
const CRACK_POOL: int = 6
const SPLAT_POOL: int = 24
const DROP_POOL: int = 40
const DROP_LIFE: float = 0.7
const DROP_GRAVITY: float = 20.0
const INK: Color = Color(0.02, 0.012, 0.03)
const CRIMSON: Color = Color(0.45, 0.005, 0.03)

var player: Node3D = null
var slam_count: int = 0
var ground_crack_count: int = 0
var _last_slam_frame: int = -1000
var cracks: Array[Dictionary] = []
var splats: Array[Dictionary] = []
var drops: Array[Dictionary] = []

var _crack_mm: MultiMeshInstance3D = null
var _splat_mm: MultiMeshInstance3D = null
var _drop_mm: MultiMeshInstance3D = null
var _blood_mats: Array[ShaderMaterial] = []
var _next_crack: int = 0
var _next_splat: int = 0
var _next_drop: int = 0
var _rng := RandomNumberGenerator.new()

func setup(p_player: Node3D) -> void:
	player = p_player
	name = "ImpactFx"
	_rng.seed = 7
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var floor_quad := PlaneMesh.new()
	floor_quad.size = Vector2(1.0, 1.0)
	var streak: ArrayMesh = _tear()
	var crack_mat := _material("res://wall_crack.gdshader", 1)
	var splat_mat := _material("res://blood.gdshader", 1)
	var drop_mat := _material("res://blood.gdshader", 2)
	drop_mat.set_shader_parameter("solid", 1.0)
	_blood_mats = [splat_mat, drop_mat]
	_crack_mm = _multi("Cracks", quad, crack_mat, CRACK_POOL, cracks)
	_splat_mm = _multi("BloodSplats", floor_quad, splat_mat, SPLAT_POOL, splats)
	_drop_mm = _multi("BloodDrops", streak, drop_mat, DROP_POOL, drops)

# A flying drop: round in front, drawn out to a point behind it (it flies toward -Z).
func _tear() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = [[-0.045, 0.0], [-0.030, 0.019], [-0.005, 0.024], [0.040, 0.013], [0.135, 0.0]] # along, how thick
	for r in range(rings.size() - 1):
		for k in range(6):
			var corner: Callable = func(ring: int, step: int) -> Vector3:
				var a: float = TAU * float(step) / 6.0
				return Vector3(cos(a) * float(rings[ring][1]), sin(a) * float(rings[ring][1]), float(rings[ring][0]))
			for at in [[r, k], [r + 1, k], [r, k + 1], [r, k + 1], [r + 1, k], [r + 1, k + 1]]:
				st.add_vertex(corner.call(at[0], at[1]))
	return st.commit()

func _material(path: String, priority: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(path)
	mat.render_priority = priority
	return mat

func _multi(node_name: String, mesh: Mesh, mat: Material, count: int, slots: Array[Dictionary]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in range(count):
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		slots.append({"t": 0.0, "life": 1.0, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "size": 1.0, "floor": 0.0, "seed": 0.0})
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.visible = false
	add_child(node)
	return node

func _tune(key: String, fallback: float) -> float:
	if player == null or player.data_store == null:
		return fallback
	return player.data_store.tuning_get(key, fallback)

# 0 off, 1 normal, 2 heavy.
func blood_level() -> int:
	return clampi(int(_tune("fx_blood_level", 1.0)), 0, 2)

# The one slider for how raw it gets (gore.gd): 0 none, 1 as always, more above.
func _much() -> float:
	return player.fight_director.gore.amount() if player != null and player.get("fight_director") != null else 1.0

func _low() -> bool:
	return player != null and player.data_store != null and player.data_store.quality_tier_index() == 0

# --- wall slam ---------------------------------------------------------------
func slam(point: Vector3, normal: Vector3) -> void:
	slam_count += 1
	_last_slam_frame = Engine.get_process_frames()
	var n: Vector3 = normal.normalized()
	var slot: Dictionary = cracks[_next_crack]
	var at: int = _next_crack
	_next_crack = (_next_crack + 1) % CRACK_POOL
	slot["life"] = _tune("fx_slam_crack_s", 10.0)
	slot["t"] = slot["life"]
	slot["seed"] = _rng.randf()
	var side: Vector3 = Vector3.UP.cross(n)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	var span: float = _tune("fx_slam_crack_size", 4.0)
	var turned := Basis(side, n.cross(side), n).scaled_local(Vector3(span, span, 1.0))
	_crack_mm.multimesh.set_instance_transform(at, Transform3D(turned, point + n * 0.06))
	_crack_mm.multimesh.set_instance_custom_data(at, Color(1.0, slot["seed"], 0.0, 0.0))
	_crack_mm.visible = true
	if player.dash_vfx != null:
		player.dash_vfx.spawn_cel_smoke(point + n * 0.4, 6, n, 1.6)
		player.dash_vfx.burst_chunks(point + n * 0.6 + Vector3.DOWN * 1.2, n, int(_tune("fx_slam_chunks", 8.0)))
		player.dash_vfx.play_sfx("rubble")

# --- blood -------------------------------------------------------------------
# A hit from `dir`: a fan of drops, and on heavy hits a pool under the victim.
# A5: a heavy blow that lands near the floor cracks it. Same pooled crack quads as the wall slam, a few chunks, no extra sound.
func ground_crack(point: Vector3) -> void:
	var strength: float = _tune("a5_ground_cracks", 1.0)
	if strength <= 0.0 or point.y > 2.4 or Engine.get_process_frames() - _last_slam_frame < 20:
		return # off, in the air, or the wall slam that just happened already drew its own crack
	ground_crack_count += 1
	var floor_point := Vector3(point.x, _floor_under(point) + 0.02, point.z)
	var slot: Dictionary = cracks[_next_crack]
	var at: int = _next_crack
	_next_crack = (_next_crack + 1) % CRACK_POOL
	slot["life"] = _tune("fx_slam_crack_s", 10.0)
	slot["t"] = slot["life"]
	slot["seed"] = _rng.randf()
	var span: float = _tune("fx_slam_crack_size", 4.0) * 0.55 * strength
	var turned := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP).scaled_local(Vector3(span, span, 1.0)).rotated(Vector3.UP, _rng.randf() * TAU)
	_crack_mm.multimesh.set_instance_transform(at, Transform3D(turned, floor_point))
	_crack_mm.multimesh.set_instance_custom_data(at, Color(1.0, slot["seed"], 0.0, 0.0))
	_crack_mm.visible = true
	if player.dash_vfx != null:
		player.dash_vfx.burst_chunks(floor_point + Vector3.UP * 0.3, Vector3.UP, int(_tune("fx_slam_chunks", 8.0) * 0.5 * minf(strength, 1.5)))

func hit(point: Vector3, dir: Vector3, heavy: bool, ko: bool = false) -> void:
	if heavy:
		ground_crack(point)
	var level: int = blood_level()
	var much: float = _much()
	if level == 0 or much <= 0.0:
		return
	_colour()
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length_squared() > 0.01 else Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
	var count: int = ceili(float((5 if heavy else 2) * level * (2 if ko else 1)) * much)
	if _low():
		count = ceili(count * 0.5)
	var floor_y: float = _floor_under(point)
	for i in range(count):
		var slot: Dictionary = drops[_next_drop]
		_next_drop = (_next_drop + 1) % DROP_POOL
		var spread: Vector3 = flat.rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
		slot["pos"] = point + Vector3(0.0, _rng.randf_range(-0.2, 0.3), 0.0)
		slot["vel"] = spread * _rng.randf_range(3.0, 9.0) + Vector3.UP * _rng.randf_range(0.5, 5.0)
		slot["t"] = DROP_LIFE
		slot["life"] = DROP_LIFE
		slot["size"] = _rng.randf_range(0.7, 1.5)
		slot["floor"] = floor_y
		# A few drops mark the floor where they land.
		slot["seed"] = _rng.randf()
		slot["mark"] = i % 3 == 0
	if heavy or ko:
		var span: float = (2.6 if ko else 1.3) * (1.0 + 0.4 * float(level - 1)) * lerpf(1.0, much, 0.45)
		splat(Vector3(point.x, floor_y, point.z) + flat * 0.6, span)
	_drop_mm.visible = true

func splat(at: Vector3, size: float) -> void:
	if blood_level() == 0 or _much() <= 0.0:
		return
	var slot: Dictionary = splats[_next_splat]
	var index: int = _next_splat
	_next_splat = (_next_splat + 1) % SPLAT_POOL
	slot["life"] = _tune("fx_blood_pool_s", 14.0)
	slot["t"] = slot["life"]
	slot["size"] = size
	# Each pool sits a hair higher than the one before it, so none fight.
	slot["pos"] = at + Vector3(0.0, 0.05 + 0.0015 * float(index), 0.0)
	slot["seed"] = _rng.randf()
	_splat_mm.visible = true
	_place_splat(index)

func _place_splat(index: int) -> void:
	var slot: Dictionary = splats[index]
	var age: float = slot["life"] - slot["t"]
	var grow: float = 0.55 + 0.45 * minf(1.0, age / 0.18)
	var span: float = slot["size"] * grow
	var turned := Basis(Vector3.UP, slot["seed"] * TAU) * Basis.from_scale(Vector3(span, 1.0, span))
	_splat_mm.multimesh.set_instance_transform(index, Transform3D(turned, slot["pos"]))
	_splat_mm.multimesh.set_instance_custom_data(index, Color(minf(1.0, slot["t"] / 2.0), slot["seed"], 0.0, 0.0))

func _floor_under(point: Vector3) -> float:
	if not is_inside_tree():
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * 6.0, 1)
	var found: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return (found["position"] as Vector3).y if not found.is_empty() and found["collider"] is StaticBody3D else 0.0

func _colour() -> void:
	var crimson: bool = player.fight_director.gore.red() or player.data_store != null and player.data_store.tuning_bool("fx_blood_crimson", false)
	for mat in _blood_mats:
		mat.set_shader_parameter("blood", CRIMSON if crimson else INK)

func clear() -> void:
	for pair in [[_crack_mm, cracks], [_splat_mm, splats], [_drop_mm, drops]]:
		var node: MultiMeshInstance3D = pair[0]
		var slots: Array = pair[1]
		for i in range(slots.size()):
			slots[i]["t"] = 0.0
			node.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		node.visible = false

func live_count(slots: Array[Dictionary]) -> int:
	var live: int = 0
	for slot in slots:
		if slot["t"] > 0.0:
			live += 1
	return live

func _process(delta: float) -> void:
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("impact effects", t0)

func _do_process(delta: float) -> void:
	if _crack_mm != null:
		advance(delta)

func advance(delta: float) -> void:
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	if _crack_mm.visible:
		var any: bool = false
		for i in range(CRACK_POOL):
			var slot: Dictionary = cracks[i]
			if slot["t"] <= 0.0:
				continue
			slot["t"] -= delta
			if slot["t"] <= 0.0:
				_crack_mm.multimesh.set_instance_transform(i, hidden)
				continue
			any = true
			_crack_mm.multimesh.set_instance_custom_data(i, Color(minf(1.0, slot["t"] / 2.0), slot["seed"], 0.0, 0.0))
		_crack_mm.visible = any
	if _drop_mm.visible:
		var any: bool = false
		for i in range(DROP_POOL):
			var slot: Dictionary = drops[i]
			if slot["t"] <= 0.0:
				continue
			slot["t"] -= delta
			slot["vel"] += Vector3.DOWN * DROP_GRAVITY * delta
			slot["pos"] += slot["vel"] * delta
			var landed: bool = slot["pos"].y <= slot["floor"]
			if landed or slot["t"] <= 0.0:
				slot["t"] = 0.0
				_drop_mm.multimesh.set_instance_transform(i, hidden)
				if landed and slot.get("mark", false):
					splat(Vector3(slot["pos"].x, slot["floor"], slot["pos"].z), 0.35 * slot["size"])
				continue
			any = true
			var vel: Vector3 = slot["vel"]
			var up: Vector3 = Vector3.UP if absf(vel.normalized().y) < 0.95 else Vector3.RIGHT
			var turned := Basis.looking_at(vel, up).scaled_local(Vector3.ONE * slot["size"])
			_drop_mm.multimesh.set_instance_transform(i, Transform3D(turned, slot["pos"]))
			_drop_mm.multimesh.set_instance_custom_data(i, Color(1.0, slot["seed"], 0.0, 0.0))
		_drop_mm.visible = any
	if _splat_mm.visible:
		var any: bool = false
		for i in range(SPLAT_POOL):
			var slot: Dictionary = splats[i]
			if slot["t"] <= 0.0:
				continue
			slot["t"] -= delta
			if slot["t"] <= 0.0:
				_splat_mm.multimesh.set_instance_transform(i, hidden)
				continue
			any = true
			# Only a growing or fading pool needs touching.
			if slot["t"] < 2.0 or slot["life"] - slot["t"] < 0.25:
				_place_splat(i)
		_splat_mm.visible = any
