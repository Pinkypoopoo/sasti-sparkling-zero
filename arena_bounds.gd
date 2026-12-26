extends Node3D

# The edge of an arena is something you can see: a ring of ruined walls,
# megastructure slabs or obsidian cliffs with box colliders you can wall-run on.
# There is no invisible clamp for the player. The meshes are drawn by
# arena_batch.gd; this node only owns the pieces and the colliders.

const ArenaCel := preload("res://arena_cel.gd")
const Court := preload("res://arena_court.gd")
const SEGMENTS: int = 56
# The wall cannot be run above CLIMB_CEILING, so kick-offs and air jumps from
# there still fall short of the top.
const WALL_HEIGHT: float = 30.0
const CLIMB_CEILING: float = 12.0
const WALL_THICK: float = 4.0
const DEFAULT_RADIUS: float = 92.0
# Props inside this stay where they were authored; the rest spread with the wall.
const SPREAD_INNER: float = 14.0
const AUTHORED_RADIUS: float = 46.0
const GROUP: String = "arena_boundary"

var region: int = -1
var radius: float = 0.0
var revision: int = 0
var pieces: Array[MeshInstance3D] = []
var body: StaticBody3D = null
var _unit: BoxMesh = null
var with_gate: bool = false # the block of the wall in the east gate is left out, one can see through (target_gate.gd)
var _gate: CollisionShape3D = null # the east gate of the Gothic Eclipse (arena_court.gd), shut until somebody opens it

# Pushes an authored landmark position outward to fill a bigger arena.
static func spread(p: Vector3, arena_radius: float) -> Vector3:
	var flat := Vector2(p.x, p.z)
	var d: float = flat.length()
	if d <= SPREAD_INNER:
		return p
	var k: float = (arena_radius - SPREAD_INNER) / (AUTHORED_RADIUS - SPREAD_INNER)
	var out: Vector2 = flat * ((SPREAD_INNER + (d - SPREAD_INNER) * k) / d)
	return Vector3(out.x, p.y, out.y)

# Keeps a point `margin` metres inside the wall. Height is left alone.
static func keep_inside(p: Vector3, arena_radius: float, margin: float) -> Vector3:
	var flat := Vector2(p.x, p.z)
	var limit: float = maxf(1.0, arena_radius - margin)
	if flat.length() <= limit:
		return p
	flat = flat.normalized() * limit
	return Vector3(flat.x, p.y, flat.y)

func build(region_idx: int, arena_radius: float) -> void:
	clear()
	revision += 1
	region = region_idx
	radius = arena_radius
	if _unit == null:
		_unit = BoxMesh.new()
		_unit.size = Vector3.ONE
	body = StaticBody3D.new()
	body.name = "ArenaBoundary"
	body.add_to_group(GROUP)
	add_child(body)
	# Chords of the circle whose inner faces touch the radius.
	var width: float = 2.0 * (radius + WALL_THICK) * tan(PI / float(SEGMENTS))
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, WALL_HEIGHT, WALL_THICK)
	for i in range(SEGMENTS):
		var ang: float = TAU * float(i) / float(SEGMENTS)
		var out := Vector3(sin(ang), 0.0, cos(ang))
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = out * (radius + WALL_THICK * 0.5) + Vector3(0.0, WALL_HEIGHT * 0.5, 0.0)
		col.rotation.y = ang
		body.add_child(col)
		if region == Court.REGION and out.dot(Court.OUT) > 0.9999: # this one is the gate
			_gate = col
		match region:
			0: _ruined_wall(i, ang, out, width)
			1: _megastructure_wall(i, ang, out, width)
			_:
				if not (with_gate and out.dot(Court.OUT) > 0.9999):
					_cliff(i, ang, out, width)
	if region == Court.REGION:
		var court := StaticBody3D.new()
		court.name = "CourtBoundary"
		court.add_to_group(GROUP)
		add_child(court)
		for b in Court.boxes(radius, width, WALL_HEIGHT, WALL_THICK):
			var box := BoxShape3D.new()
			box.size = b["size"]
			var solid := CollisionShape3D.new()
			solid.shape = box
			solid.position = b["at"]
			solid.rotation.y = b["turn"]
			court.add_child(solid)

func open_gate(on: bool) -> void:
	if _gate != null and is_instance_valid(_gate) and _gate.disabled != on:
		_gate.set_deferred("disabled", on)

func gate_open() -> bool:
	return _gate != null and is_instance_valid(_gate) and _gate.disabled

func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	pieces.clear()
	body = null
	_gate = null

# `depth_off` is measured outward from the inner face, so nothing sticks into the
# playable circle except thin trim.
func _piece(tint: Color, box: Vector3, ang: float, out: Vector3, depth_off: float, y: float, side: float = 0.0, roll_deg: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _unit
	var across := Vector3(out.z, 0.0, -out.x)
	mi.transform = Transform3D(Basis.from_euler(Vector3(0.0, ang, deg_to_rad(roll_deg))).scaled_local(box),
		out * (radius + depth_off) + across * side + Vector3(0.0, y, 0.0))
	var linear: Color = tint.srgb_to_linear()
	mi.set_meta("arena_tint", linear)
	mi.material_override = ArenaCel.material(region)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	pieces.append(mi)

func _ruined_wall(i: int, ang: float, out: Vector3, width: float) -> void:
	var stone := Color(0.54, 0.51, 0.48)
	_piece(stone, Vector3(width, WALL_HEIGHT, WALL_THICK), ang, out, WALL_THICK * 0.5, WALL_HEIGHT * 0.5)
	# Broken crown: uneven stumps above the solid wall.
	var crown: float = 2.0 + float((i * 7) % 5) * 1.3
	_piece(stone.darkened(0.12), Vector3(width * 0.45, crown, WALL_THICK * 0.8), ang, out, WALL_THICK * 0.6,
		WALL_HEIGHT + crown * 0.5, width * (0.22 if i % 2 == 0 else -0.2), float((i * 3) % 5 - 2) * 3.0)
	if i % 4 == 0:
		_piece(stone.lightened(0.1), Vector3(2.4, WALL_HEIGHT + 3.0, 1.0), ang, out, -0.1, (WALL_HEIGHT + 3.0) * 0.5, width * 0.5)

func _megastructure_wall(i: int, ang: float, out: Vector3, width: float) -> void:
	var concrete := Color(0.3, 0.34, 0.39) if i % 2 == 0 else Color(0.22, 0.26, 0.32)
	var top: float = WALL_HEIGHT + float((i * 5) % 3) * 4.0
	_piece(concrete, Vector3(width, top, WALL_THICK), ang, out, WALL_THICK * 0.5, top * 0.5)
	_piece(Color(0.52, 0.42, 0.2), Vector3(width, 0.7, 0.5), ang, out, -0.1, 7.0)
	if i % 3 == 0:
		_piece(Color(0.12, 0.14, 0.18), Vector3(2.0, top + 5.0, 1.2), ang, out, -0.15, (top + 5.0) * 0.5, width * 0.5)

func _cliff(i: int, ang: float, out: Vector3, width: float) -> void:
	var rock := Color(0.19, 0.15, 0.18)
	_piece(rock, Vector3(width, WALL_HEIGHT, WALL_THICK), ang, out, WALL_THICK * 0.5, WALL_HEIGHT * 0.5)
	var jag: float = 4.0 + float((i * 11) % 7) * 1.6
	_piece(rock.lightened(0.08), Vector3(width * 0.6, jag, WALL_THICK), ang, out, WALL_THICK * 0.9,
		WALL_HEIGHT + jag * 0.35, width * (0.18 if i % 2 == 0 else -0.18), 24.0 if i % 2 == 0 else -19.0)
	if i % 5 == 2:
		_piece(Color(0.3, 0.07, 0.09), Vector3(0.6, 11.0, 0.3), ang, out, -0.05, 6.0, width * 0.1, 7.0)
