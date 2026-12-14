extends RefCounted

# Baked paint for the arena batch: hard-edged sun shadows projected from each
# prop onto the floor and boundary wall, ambient occlusion around footings and
# floor line patterns. All of it is triangles in the one batch mesh, so 0 draws.
# COLOR.a tells the shader what a vertex is (below 0.9 it also gets no outline).

const SHADOW_A: float = 0.4
const FLAT_A: float = 0.8
const AO_Y: float = 0.015
const SHADOW_Y: float = 0.028
const LINE_Y: float = 0.042
const WALL_LIFT: float = 0.06
const AO_REACH: float = 1.4
const AO_DARK: float = 0.5
const MAX_CASTER_SPAN: float = 60.0
const WALL_SHADOW_RANGE: float = 45.0
const LINES_PER_UNIT: int = 40

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()
var shadow_count: int = 0

# Which smashable piece each painted vertex belongs to (0 = permanent).
var ids := PackedInt32Array()

# The paint as a list of small steps, so a bake can be spread over frames.
# records: what arena_batch.gd collected, one per source mesh.
func units(records: Array, to_sun: Vector3, floor_tint: Color, pattern: int, radius: float) -> Array[Callable]:
	var light: Vector3 = -to_sun.normalized()
	var walls: Array = []
	for rec in records:
		if rec["wall"]:
			walls.append(rec)
	var out: Array[Callable] = []
	for rec in records:
		if not rec["wall"] and not rec["no_ao"]:
			out.append(_caster.bind(rec, walls, light, floor_tint))
	var lines: Array = _pattern(pattern, radius)
	var col := Color(floor_tint.r * 0.45, floor_tint.g * 0.45, floor_tint.b * 0.45, FLAT_A)
	for from in range(0, lines.size(), LINES_PER_UNIT):
		out.append(_lines.bind(lines.slice(from, from + LINES_PER_UNIT), col))
	return out

# Every step at once (the bake tool and headless tests).
func build(records: Array, to_sun: Vector3, floor_tint: Color, pattern: int, radius: float) -> void:
	for unit in units(records, to_sun, floor_tint, pattern, radius):
		unit.call()

func _caster(rec: Dictionary, walls: Array, light: Vector3, floor_tint: Color) -> void:
	var points: PackedVector3Array = _points(rec)
	if points.is_empty():
		return
	var box: AABB = (rec["xf"] as Transform3D) * (rec["mesh"] as Mesh).get_aabb()
	if box.size.x > MAX_CASTER_SPAN or box.size.z > MAX_CASTER_SPAN or box.end.y < 0.5:
		return
	if box.position.y < 0.6:
		_ao(points, floor_tint)
	var flat := PackedVector2Array()
	for p in points:
		var lifted: float = maxf(p.y, 0.0)
		var hit: Vector3 = p + light * (lifted / maxf(0.05, -light.y))
		flat.append(Vector2(hit.x, hit.z))
	_floor_poly(Geometry2D.convex_hull(flat), SHADOW_Y, Color(floor_tint.r, floor_tint.g, floor_tint.b, SHADOW_A))
	shadow_count += 1
	for wall in walls:
		_wall_shadow(wall, points, box.get_center(), light)
	_tag(rec["piece"])

func _tag(piece: int) -> void:
	while ids.size() < verts.size():
		ids.append(piece)

func _points(rec: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf: Transform3D = rec["xf"]
	var mesh: Mesh = rec["mesh"]
	for s in range(mesh.get_surface_count()):
		for v in (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			out.append(xf * v)
	return out

# Triangle facing `normal` (Godot fronts are clockwise).
func _tri(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var first: int = verts.size()
	var flip: bool = (b - a).cross(c - a).dot(normal) > 0.0
	for p in [a, c if flip else b, b if flip else c]:
		verts.append(p)
		norms.append(normal)
	cols.append_array(PackedColorArray([ca, cc if flip else cb, cb if flip else cc]))
	idx.append_array(PackedInt32Array([first, first + 1, first + 2]))

func _floor_poly(hull: PackedVector2Array, y: float, col: Color) -> void:
	# convex_hull repeats the first point at the end.
	for i in range(1, hull.size() - 2):
		_tri(Vector3(hull[0].x, y, hull[0].y), Vector3(hull[i].x, y, hull[i].y), Vector3(hull[i + 1].x, y, hull[i + 1].y), Vector3.UP, col, col, col)

# A ring that is dark at the footprint and matches the floor at its outer edge.
func _ao(points: PackedVector3Array, floor_tint: Color) -> void:
	var foot := PackedVector2Array()
	for p in points:
		if p.y < 1.5:
			foot.append(Vector2(p.x, p.z))
	if foot.size() < 3:
		return
	var hull: PackedVector2Array = Geometry2D.convex_hull(foot)
	if hull.size() < 4:
		return
	var centre := Vector2.ZERO
	for i in range(hull.size() - 1):
		centre += hull[i]
	centre /= float(hull.size() - 1)
	var inner := Color(floor_tint.r * AO_DARK, floor_tint.g * AO_DARK, floor_tint.b * AO_DARK, FLAT_A)
	var outer := Color(floor_tint.r, floor_tint.g, floor_tint.b, FLAT_A)
	for i in range(hull.size() - 1):
		var a: Vector2 = hull[i]
		var b: Vector2 = hull[i + 1]
		var ao_a: Vector2 = a + (a - centre).normalized() * AO_REACH
		var ao_b: Vector2 = b + (b - centre).normalized() * AO_REACH
		var a3 := Vector3(a.x, AO_Y, a.y)
		var b3 := Vector3(b.x, AO_Y, b.y)
		var oa := Vector3(ao_a.x, AO_Y, ao_a.y)
		var ob := Vector3(ao_b.x, AO_Y, ao_b.y)
		_tri(a3, b3, ob, Vector3.UP, inner, inner, outer)
		_tri(a3, ob, oa, Vector3.UP, inner, outer, outer)

# Projects a prop along the light onto the inner face of one wall box.
func _wall_shadow(wall: Dictionary, points: PackedVector3Array, centre: Vector3, light: Vector3) -> void:
	var box := wall["mesh"] as BoxMesh
	if box == null:
		return
	var xf: Transform3D = wall["xf"]
	var normal := Vector3(-xf.origin.x, 0.0, -xf.origin.z).normalized()
	var axis: Vector3 = xf.basis.x.normalized()
	var half_w: float = box.size.x * 0.5
	var half_d: float = box.size.z * 0.5
	if absf(normal.dot(axis)) > 0.7:
		axis = xf.basis.z.normalized()
		half_w = box.size.z * 0.5
		half_d = box.size.x * 0.5
	var face := Vector3(xf.origin.x, 0.0, xf.origin.z) + normal * half_d
	var into: float = light.dot(normal)
	var away: float = (centre - face).dot(normal)
	if into > -0.1 or away < 0.0 or away > WALL_SHADOW_RANGE:
		return
	var flat := PackedVector2Array()
	for p in points:
		var k: float = (face - p).dot(normal) / into
		var hit: Vector3 = p + light * maxf(0.0, k)
		flat.append(Vector2((hit - face).dot(axis), hit.y))
	var hull: PackedVector2Array = Geometry2D.convex_hull(flat)
	if hull.size() < 4:
		return
	hull.remove_at(hull.size() - 1)
	var top: float = xf.origin.y + box.size.y * 0.5
	var rect := PackedVector2Array([Vector2(-half_w, 0.0), Vector2(half_w, 0.0), Vector2(half_w, top), Vector2(-half_w, top)])
	var tint: Color = wall["tint"]
	var col := Color(tint.r, tint.g, tint.b, SHADOW_A)
	for piece in Geometry2D.intersect_polygons(hull, rect):
		var tris: PackedInt32Array = Geometry2D.triangulate_polygon(piece)
		for t in range(0, tris.size(), 3):
			var corner: Array[Vector3] = []
			for j in range(3):
				var q: Vector2 = piece[tris[t + j]]
				corner.append(face + normal * WALL_LIFT + axis * q.x + Vector3.UP * q.y)
			_tri(corner[0], corner[1], corner[2], normal, col, col, col)

func _line(a: Vector2, b: Vector2, width: float, col: Color) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var side: Vector2 = (b - a).normalized().orthogonal() * width * 0.5
	var p0 := Vector3(a.x + side.x, LINE_Y, a.y + side.y)
	var p1 := Vector3(a.x - side.x, LINE_Y, a.y - side.y)
	var p2 := Vector3(b.x - side.x, LINE_Y, b.y - side.y)
	var p3 := Vector3(b.x + side.x, LINE_Y, b.y + side.y)
	_tri(p0, p1, p2, Vector3.UP, col, col, col)
	_tri(p0, p2, p3, Vector3.UP, col, col, col)

func _lines(lines: Array, col: Color) -> void:
	for l in lines:
		_line(l[0], l[1], l[2], col)
	_tag(0)

# 0 flagstone tiles, 1 cracks, 2 ring mosaic, below 0 none. Returns [from, to,
# width] per line.
func _pattern(kind: int, radius: float) -> Array:
	var out: Array = []
	if kind < 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + kind
	if kind == 1:
		for c in range(130):
			var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * (radius - 4.0)
			var heading: float = rng.randf() * TAU
			for s in range(5):
				heading += rng.randf_range(-0.8, 0.8)
				var next: Vector2 = at + Vector2.from_angle(heading) * rng.randf_range(0.8, 2.2)
				out.append([at, next, 0.14 - 0.022 * s])
				at = next
		return out
	if kind == 2:
		var ring: float = 8.0
		while ring < radius - 2.0:
			for i in range(72):
				out.append([Vector2.from_angle(TAU * i / 72.0) * ring, Vector2.from_angle(TAU * (i + 1) / 72.0) * ring, 0.16])
			for i in range(24):
				var dir := Vector2.from_angle(TAU * (i + (0.5 if int(ring / 9.0) % 2 == 1 else 0.0)) / 24.0)
				out.append([dir * ring, dir * minf(ring + 9.0, radius - 2.0), 0.1])
			ring += 9.0
		return out
	var cell: float = 6.0
	var row: int = -int(radius / cell)
	while row * cell < radius:
		var z: float = row * cell
		var half: float = sqrt(maxf(0.0, radius * radius - z * z))
		out.append([Vector2(-half, z), Vector2(half, z), 0.09])
		var x: float = -half + (cell * 0.5 if row % 2 == 0 else 0.0)
		while x < half:
			if rng.randf() < 0.85:
				out.append([Vector2(x, z), Vector2(x, z + cell), 0.09])
			x += cell
		row += 1
	return out
