extends Node3D

# Every body you ever left here. The newest one is a full copy of your fighter (old_body.gd); the older ones are plain baked meshes drawn by a few MultiMeshes, so a
# hundred of them cost no more draw calls than four. Three meshes by distance, and what the lens cannot see is left out. They are real weights: they fall, stack, get kicked aside, and sleep (cost nothing) once they lie still.
const OldBody := preload("res://loop_lab/old_body.gd")
const LAYER: int = 1 << 11         # bodies touch the ground and each other, never you or him
const LIVE_MAX: int = 48           # weights; older bodies than that stay where they lie
const NEAR_MAX: Array[int] = [2, 3, 5, 8, 8] # drawn with the finer mesh, LOW .. TARGET
const MID_MAX: Array[int] = [10, 14, 20, 40, 40] # drawn with the middle mesh; all others with the plain one
const NEAR_M: float = 5.0
const MID_M: float = 9.0           # from here on nobody can tell the plain mesh from the middle one
const DRAWN_MAX: Array[int] = [40, 60, 100, 250, 250] # the farthest ones are left out first
const FULL_M: float = 8.0          # ULTRA and TARGET: farther than this the lying newest body is a light one too
const KEEPS_FRESH: int = 3         # below this tier the full body becomes a light one as soon as it lies still
const ROOM: int = 256

var lab: Node = null
var player: Node3D = null
var fresh: OldBody = null          # the one in full detail
var fresh_of: int = -1             # whose turn it is to be that one
var fresh_on := Transform3D.IDENTITY # where a scene holds it, while it hangs
var hanging: bool = false
var bodies: Array[Dictionary] = [] # {rb, kind, held, flying, ash, at}
var shield: int = -1
var falling_s: float = -1.0        # the end: all of them turn to ash
var _still_s: float = 0.0
var _fresh_light: bool = false
var _lifts: PackedFloat32Array = []
var _near: Array[MultiMesh] = []
var _far: Array[MultiMesh] = []
var _heap: Array[MultiMesh] = []
var _drawn_from := Transform3D(Basis.IDENTITY, Vector3.INF)
var _blades: MultiMesh = null      # those near you
var _blades_far: MultiMesh = null
var _nodes: Array[MultiMeshInstance3D] = []
var _dirty: float = 0.0
var _stood := Vector3.ZERO
var _torso := BoxShape3D.new()
var _legs := BoxShape3D.new()
var _rng := RandomNumberGenerator.new()

func setup(p_lab: Node) -> void:
	lab = p_lab
	player = lab.player
	name = "Pile"
	_rng.seed = 11
	process_physics_priority = 95
	process_priority = 120 # after the scene has set its lens: what it does not see is not drawn
	_torso.size = Vector3(0.48, 0.30, 0.86)
	_legs.size = Vector3(0.36, 0.24, 0.84)
	fresh = OldBody.new()
	add_child(fresh)
	fresh.build(player)
	fresh.visible = false
	var res: Resource = load(baked_for(player.active_model_path))
	_lifts = res.get_meta("lift")
	var wear: Material = _wear(true)
	var plain: Material = _wear(false)
	for kind in range(4):
		_near.append(_many(res.get_meta("near")[kind], wear, true))
		_far.append(_many(res.get_meta("far")[kind], wear, false))
		_heap.append(_many(res.get_meta("heap")[kind], plain, false))
	var blade: Mesh = null
	for n in fresh.skel.get_children():
		if n is MeshInstance3D and String(n.name).ends_with("Prop_Blade_R"):
			blade = _upright((n as MeshInstance3D).mesh)
	if blade == null: # the blades are only cut out once somebody draws them
		for n in player.active_skeleton.get_children():
			if n is MeshInstance3D and String(n.name).ends_with("Prop_Blade_R"):
				blade = _upright((n as MeshInstance3D).mesh)
	if blade != null:
		_blades = _many(blade, wear, true)
		_blades_far = _many(_lighter(blade, 70), plain, false)

# TARGET draws another Varkhen than the tiers below it, with a picture of its own (bake_bodies.gd makes both sets).
static func baked_for(model_path: String) -> String:
	return "res://loop_lab/bodies_varkhen%s.res" % ("" if model_path.contains("/target/") else "_light")

func _wear(ink: bool) -> Material: # his own cel and ink, a set of its own so sliders and tiers reach it
	return player.VrmFighter._cel_material(player, fresh.model.get_meta("vrm_fighter"), ink, "fallen")

func _many(mesh: Mesh, wear: Material, shadow: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = ROOM
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-95.0, -3.0, -95.0), Vector3(190.0, 30.0, 190.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = wear
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	_nodes.append(node)
	return mm

# About `want` triangles of a mesh, picked by Godot's own simplifier.
static func _lighter(src: ArrayMesh, want: int) -> ArrayMesh:
	var a: Array = src.surface_get_arrays(0)
	var marks: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if a[Mesh.ARRAY_CUSTOM0] != null else 0
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", marks)
	im.generate_lods(60.0, 60.0, [])
	var pick: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for l in range(im.get_surface_lod_count(0)):
		var tris: PackedInt32Array = im.get_surface_lod_indices(0, l)
		if absf(log(float(tris.size()) / 3.0 / want)) < absf(log(float(pick.size()) / 3.0 / want)):
			pick = tris
	a = im.get_surface_arrays(0)
	a[Mesh.ARRAY_INDEX] = pick
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, marks)
	return out

# A blade as it stands in the ground: longest side up, its lower end at the origin.
static func _upright(src: Mesh) -> ArrayMesh:
	var box: AABB = src.get_aabb()
	var axis: int = box.size.max_axis_index()
	var turn := Basis.IDENTITY
	if axis == 0:
		turn = Basis(Vector3(0, 0, 1), PI * 0.5)
	elif axis == 2:
		turn = Basis(Vector3(1, 0, 0), PI * 0.5)
	var a: Array = src.surface_get_arrays(0)
	var corners: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var mid: Vector3 = box.get_center()
	for i in range(corners.size()):
		corners[i] = turn * (corners[i] - mid) + Vector3.UP * (box.size[axis] * 0.5 - 0.16)
		n[i] = turn * n[i]
	a[Mesh.ARRAY_VERTEX] = corners
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_BONES] = null
	a[Mesh.ARRAY_WEIGHTS] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if a[Mesh.ARRAY_CUSTOM0] != null else 0)
	return out

func count() -> int:
	return bodies.size() + (1 if hanging else 0)

# --- the newest body ----------------------------------------------------------------------------------------------------------------------

# He has you on his blade: the full body hangs there, placed by the scene through hang_at.
func hang(blades: bool) -> void:
	fresh_of = -1 # the one before becomes one of the light ones
	hanging = true
	fresh.visible = true
	fresh.show_blades(blades)
	_dirty = 1.0

func hang_at(chest: Vector3, turn: Basis) -> void:
	fresh.global_basis = turn
	fresh.global_position = chest - turn * fresh.chest()

# Off the blade: from now on it is a weight like the others.
func let_go(speed: Vector3, spin: Vector3, blade: bool) -> int:
	hanging = false
	var kind: int = bodies.size() % 4
	var lies: Transform3D = fresh.global_transform * OldBody.laid(kind, _lifts[kind]).affine_inverse()
	fresh.take("lie_%d" % kind, 0.42)
	if blade:
		fresh.show_blades(false)
	var i: int = add(lies, kind, speed, spin, blade)
	fresh_of = i
	_fresh_light = false
	_still_s = 0.0
	return i

func add(lies: Transform3D, kind: int, speed: Vector3, spin: Vector3, blade: bool) -> int:
	var rb := RigidBody3D.new()
	rb.mass = 60.0
	rb.collision_layer = LAYER
	rb.collision_mask = 1 | LAYER
	rb.linear_damp = 0.15
	rb.angular_damp = 2.4
	var rub := PhysicsMaterial.new()
	rub.friction = 0.85
	rub.bounce = 0.0
	rb.physics_material_override = rub
	rb.continuous_cd = true
	for k in range(2):
		var shape := CollisionShape3D.new()
		shape.shape = _torso if k == 0 else _legs
		shape.position = Vector3(0.0, 0.0, 0.42 if k == 0 else -0.44) * (1.0 if kind != 0 else -1.0) # face down the head points the other way
		rb.add_child(shape)
	add_child(rb)
	rb.global_transform = lies.orthonormalized()
	rb.reset_physics_interpolation()
	rb.linear_velocity = speed
	rb.angular_velocity = spin
	bodies.append({"rb": rb, "kind": kind, "held": false, "flying": 0.0, "blade": blade, "ash": -1.0, "at": rb.global_transform})
	var old: int = bodies.size() - LIVE_MAX - 1
	if old >= 0:
		(bodies[old]["rb"] as RigidBody3D).freeze = true
	_dirty = 1.0
	return bodies.size() - 1

func at(i: int) -> Vector3:
	return (bodies[i]["rb"] as RigidBody3D).global_position

func near(from: Vector3, reach: float, blade: bool = false) -> int:
	var best: int = -1
	for i in range(bodies.size()):
		var b: Dictionary = bodies[i]
		if b["held"] or float(b["ash"]) >= 0.0 or float(b["flying"]) > 0.0 or blade and not b["blade"]:
			continue
		var off: float = ((at(i) - from) * Vector3(1, 0.4, 1)).length()
		if off < reach:
			reach = off
			best = i
	return best

# --- what happens to them -----------------------------------------------------------------------------------------------------------------

func take(i: int) -> void:
	bodies[i]["held"] = true
	bodies[i]["blade"] = false
	(bodies[i]["rb"] as RigidBody3D).freeze = true

func touch() -> void:
	_dirty = maxf(_dirty, 0.1)

func drop(i: int) -> void:
	bodies[i]["held"] = false
	_shove(bodies[i], Vector3.ZERO, Vector3.ZERO)

# Thrown so that it comes down on `goal`.
func throw(i: int, from: Vector3, goal: Vector3, speed: float, at_him: bool = false) -> void:
	var b: Dictionary = bodies[i]
	var rb: RigidBody3D = b["rb"]
	b["held"] = false
	b["flying"] = 1.6
	b["at_him"] = at_him
	rb.freeze = false
	rb.global_position = from
	rb.reset_physics_interpolation()
	var way: Vector3 = goal - from
	var time: float = clampf(way.length() / speed, 0.25, 1.4)
	rb.linear_velocity = way / time + Vector3.UP * 4.9 * time
	rb.angular_velocity = Vector3.UP.cross(way.normalized()) * 7.0 + Vector3.UP * 3.0
	_dirty = 1.0

# A blade went through here, as fast as `speed`.
func swept(a: Vector3, b: Vector3, speed: Vector3) -> void:
	for i in range(bodies.size()):
		var one: Dictionary = bodies[i]
		if one["held"]:
			continue
		var rb: RigidBody3D = one["rb"]
		var p: Vector3 = rb.global_position
		var on: Vector3 = Geometry3D.get_closest_point_to_segment(p, a, b)
		if on.distance_to(p) < 0.75 and rb.linear_velocity.length() < 3.0:
			_shove(one, speed.limit_length(16.0) * 0.42 + Vector3.UP * 2.6, Vector3.UP * signf(_rng.randf() - 0.5) * 5.0)

func blast(from: Vector3, reach: float, power: float) -> void:
	for one in bodies:
		var rb: RigidBody3D = one["rb"]
		var off: Vector3 = rb.global_position - from
		if off.length() < reach and not one["held"]:
			var part: float = 1.0 - off.length() / reach * 0.7
			_shove(one, ((off * Vector3(1, 0, 1)).normalized() * 0.8 + Vector3.UP) * power * part, Vector3(_rng.randf_range(-4, 4), 0, _rng.randf_range(-4, 4)))

func _shove(one: Dictionary, speed: Vector3, spin: Vector3) -> void:
	var rb: RigidBody3D = one["rb"]
	rb.freeze = false
	rb.sleeping = false
	rb.linear_velocity = speed
	rb.angular_velocity = spin
	_dirty = 1.0

# --- your shield --------------------------------------------------------------------------------------------------------------------------

func lift(i: int) -> void:
	take(i)
	shield = i

func stops(from: Vector3) -> bool: # only what comes from in front
	var way: Vector3 = ((from - player.global_position) * Vector3(1, 0, 1)).normalized()
	return way.dot(lab.player_ahead()) > 0.1

func break_shield(speed: Vector3) -> void:
	var i: int = shield
	shield = -1
	bodies[i]["held"] = false
	_shove(bodies[i], speed, Vector3(3, 5, 0))

func hurl_shield(goal: Vector3) -> void:
	var i: int = shield
	shield = -1
	throw(i, at(i), goal, 20.0, true)

# --- every tick, every picture ------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if fresh == null:
		return
	var you: Vector3 = player.global_position
	var fast: Vector3 = (you - _stood) / maxf(delta, 0.001)
	_stood = you
	if fast.length() > 12.0 and fast.length() < 90.0: # a dash ploughs through them
		swept(you - Vector3.UP * 0.8, you, fast * 0.5)
	if shield >= 0:
		var rb: RigidBody3D = bodies[shield]["rb"]
		var ahead: Vector3 = lab.player_ahead()
		var side: Vector3 = ahead.cross(Vector3.UP)
		# upright before you, his back to you, feet off the ground
		var head_up: float = -1.0 if int(bodies[shield]["kind"]) == 0 else 1.0
		rb.global_transform = Transform3D(Basis(side * head_up, ahead * -1.0, Vector3.UP * head_up).orthonormalized(), you + ahead * 0.62 + Vector3.UP * 0.12)
		_dirty = 1.0
	for i in range(bodies.size()):
		var b: Dictionary = bodies[i]
		if float(b["flying"]) <= 0.0:
			continue
		b["flying"] = float(b["flying"]) - delta
		var p: Vector3 = at(i)
		if bool(b.get("at_him", false)):
			if p.distance_to(lab.keeper.pos + Vector3.UP * 1.7) < 1.35:
				b["flying"] = 0.0
				lab.on_thrown_at_him(p)
		else: # head, feet or middle: whatever of it comes first
			var long: Vector3 = (b["rb"] as RigidBody3D).global_basis.z * 0.70
			var met: PackedVector3Array = Geometry3D.get_closest_points_between_segments(p - long, p + long, you - Vector3.UP * 0.5, you + Vector3.UP * 0.5)
			if met[0].distance_to(met[1]) < 0.85:
				b["flying"] = 0.0
				lab.on_thrown_at_you(met[0], (b["rb"] as RigidBody3D).linear_velocity)
	if falling_s >= 0.0:
		falling_s += delta
		for i in range(bodies.size()):
			var b: Dictionary = bodies[i]
			var from: float = 0.30 * float(bodies.size() - 1 - i) * minf(1.0, 8.0 / float(bodies.size()))
			if falling_s > from and float(b["ash"]) < 0.0:
				b["ash"] = 0.0
				(b["rb"] as RigidBody3D).freeze = true
				lab.ash_at(at(i))
			if float(b["ash"]) >= 0.0:
				b["ash"] = minf(1.0, float(b["ash"]) + delta / 0.9)
		_dirty = 1.0

func _process(delta: float) -> void:
	if fresh == null:
		return
	fresh.tick(delta)
	var awake: bool = _dirty > 0.0
	for b in bodies:
		awake = awake or not (b["rb"] as RigidBody3D).sleeping and not (b["rb"] as RigidBody3D).freeze
	_dirty = maxf(0.0, _dirty - delta)
	if fresh_of >= 0:
		var b: Dictionary = bodies[fresh_of]
		fresh.global_transform = _squash(b, _place(b)) * OldBody.laid(b["kind"], _lifts[b["kind"]])
		var lens: Camera3D = get_viewport().get_camera_3d()
		var off: float = lens.global_position.distance_to(at(fresh_of)) if lens != null else 0.0
		var light: bool = _still_s > 0.5 and off > (FULL_M - 1.0 if _fresh_light else FULL_M)
		if light != _fresh_light:
			_fresh_light = light
			_dirty = 0.05
		fresh.visible = float(b["ash"]) < 1.0 and not light
		_still_s = _still_s + delta if (b["rb"] as RigidBody3D).sleeping else 0.0
		if _still_s > 0.5 and player.data_store.quality_tier_index() < KEEPS_FRESH:
			fresh_of = -1
			fresh.visible = false
			_dirty = 1.0
	elif not hanging:
		fresh.visible = false
	if awake or Engine.get_process_frames() % 20 == 0 or _looks_elsewhere():
		_draw()

func _looks_elsewhere() -> bool:
	var lens: Camera3D = get_viewport().get_camera_3d()
	if lens == null or bodies.is_empty():
		return false
	var now: Transform3D = lens.get_camera_transform() # where the picture is taken from, which may still glide after the node
	return now.origin.distance_squared_to(_drawn_from.origin) > 0.09 or now.basis.z.dot(_drawn_from.basis.z) < 0.9994 # 2 degrees

func _place(b: Dictionary) -> Transform3D:
	var rb: RigidBody3D = b["rb"]
	return rb.global_transform if rb.freeze else rb.get_global_transform_interpolated()

static func _squash(b: Dictionary, t: Transform3D) -> Transform3D:
	var gone: float = maxf(0.0, float(b["ash"]))
	if gone <= 0.0:
		return t
	return Transform3D(Basis.from_scale(Vector3(1.0 - gone * 0.3, maxf(0.02, 1.0 - gone), 1.0 - gone * 0.3)) * t.basis, t.origin - Vector3.UP * gone * 0.16)

func _draw() -> void:
	var lens: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = lens.global_position if lens != null else player.global_position
	var sides: Array[Plane] = []
	if lens != null:
		_drawn_from = lens.get_camera_transform()
		sides = lens.get_frustum()
	var order: Array = []
	for i in range(bodies.size()):
		if (i != fresh_of or _fresh_light) and float(bodies[i]["ash"]) < 1.0:
			var p: Vector3 = at(i)
			if _in_sight(p, sides):
				order.append([p.distance_squared_to(eye), i])
	order.sort()
	var tier: int = clampi(player.data_store.quality_tier_index(), 0, 4)
	var sets: Array = [_near, _far, _heap]
	var n := PackedInt32Array()
	n.resize(12)
	for k in range(mini(order.size(), DRAWN_MAX[tier])):
		var b: Dictionary = bodies[order[k][1]]
		var kind: int = b["kind"]
		var off: float = order[k][0]
		var fine: int = 0 if k < NEAR_MAX[tier] and off < NEAR_M * NEAR_M else (1 if k < NEAR_MAX[tier] + MID_MAX[tier] and off < MID_M * MID_M else 2)
		var slot: int = kind * 3 + fine
		if n[slot] < ROOM:
			(sets[fine][kind] as MultiMesh).set_instance_transform(n[slot], _squash(b, _place(b)))
			n[slot] += 1
	for slot in range(12):
		(_nodes[slot].multimesh as MultiMesh).visible_instance_count = n[slot]
		_nodes[slot].visible = n[slot] > 0
	if _blades == null:
		return
	var close: int = 0
	var off_far: int = 0
	var shown: Array = order.slice(0, DRAWN_MAX[tier]).map(func(o: Array) -> int: return o[1])
	if fresh_of >= 0 and not _fresh_light:
		shown.append(fresh_of)
	for i: int in shown:
		var b: Dictionary = bodies[i]
		if not b["blade"] or float(b["ash"]) >= 0.0:
			continue
		var p: Vector3 = _place(b).origin
		var fine: bool = p.distance_to(eye) < NEAR_M
		var turn: float = float(i) * 1.9
		for s in [-1.0, 1.0]:
			var lean := Basis(Vector3.UP, turn) * Basis(Vector3(0, 0, 1), 0.30 * s)
			var stands := Transform3D(lean, p + lean.x * 0.16 * s)
			if fine and close < ROOM:
				_blades.set_instance_transform(close, stands)
				close += 1
			elif not fine and off_far < ROOM:
				_blades_far.set_instance_transform(off_far, stands)
				off_far += 1
	_blades.visible_instance_count = close
	_blades_far.visible_instance_count = off_far
	_nodes[12].visible = close > 0
	_nodes[13].visible = off_far > 0

# With room to spare: a body is two metres long, may throw a shadow into the picture, and the lens turns up to 2 degrees before this is asked again.
static func _in_sight(p: Vector3, sides: Array[Plane]) -> bool:
	for side: Plane in sides:
		if side.distance_to(p) > 2.6:
			return false
	return true

func clear() -> void:
	for b in bodies:
		(b["rb"] as Node).queue_free()
	bodies.clear()
	fresh_of = -1
	hanging = false
	shield = -1
	falling_s = -1.0
	_fresh_light = false
	_dirty = 1.0
