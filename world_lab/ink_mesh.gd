extends RefCounted

# Builds a solid from triangles and draws it twice: its faces, and every edge as a pen line (line.gdshader). An edge keeps the directions of its two
# faces, so the round ones show only as the outline, from wherever one looks. Built on the PC by bake.gd, only loaded in the game.
const SNAP: float = 0.002

var pts := PackedVector3Array()
var crease_deg: float = 28.0
var smooth_deg: float = 34.0

func tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).length_squared() > 1e-12:
		pts.append_array([a, b, c])

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tri(a, b, c)
	tri(a, c, d)

# Seen from outside the corners run clockwise (Godot's front).
func box(at: Transform3D, size: Vector3, taper: float = 1.0) -> void:
	var h: Vector3 = size * 0.5
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		lo.append(at * Vector3(s.x * h.x, -h.y, s.y * h.z))
		hi.append(at * Vector3(s.x * h.x * taper, h.y, s.y * h.z * taper))
	loft([lo, hi], true, true)

# Rings of the same count joined to a skin; a ring runs +x to +z (seen from above clockwise).
func loft(rings: Array, cap_low: bool, cap_high: bool, closed: bool = true) -> void:
	var n: int = (rings[0] as Array).size()
	for r in range(rings.size() - 1):
		for i in range(n if closed else n - 1):
			var j: int = (i + 1) % n
			quad(rings[r][i], rings[r][j], rings[r + 1][j], rings[r + 1][i])
	if cap_low:
		_fan(rings[0], true)
	if cap_high:
		_fan(rings[-1], false)

func _fan(ring: Array, down: bool) -> void:
	var mid := Vector3.ZERO
	for p in ring:
		mid += p
	mid /= float(ring.size())
	for i in range(ring.size()):
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % ring.size()]
		if down:
			tri(mid, b, a)
		else:
			tri(mid, a, b)

# A torn top: long splinters from side to side. A fan around the middle would look like a pinwheel on an uneven ring.
func torn(ring: Array) -> void:
	var lo: int = 0
	var hi: int = ring.size() - 1
	while lo + 1 < hi:
		tri(ring[lo], ring[lo + 1], ring[hi])
		lo += 1
		if lo + 1 < hi:
			tri(ring[lo], ring[hi - 1], ring[hi])
			hi -= 1

static func circle(r: float, n: int, y: float = 0.0, turn: float = 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in range(n):
		var a: float = TAU * float(i) / float(n) + turn
		out.append(Vector3(cos(a) * r, y, sin(a) * r))
	return out

# profile: x = radius, y = height, from the bottom up.
func lathe(at: Transform3D, profile: Array, n: int, cap: bool = true, turn: float = 0.0) -> void:
	var rings: Array = []
	for p in profile:
		var ring: Array[Vector3] = []
		for v in circle(p.x, n, p.y, turn):
			ring.append(at * v)
		rings.append(ring)
	loft(rings, cap, cap)

# A flat outline (x, y; counter-clockwise as on paper) made `deep` thick along z.
func slab(at: Transform3D, outline: PackedVector2Array, deep: float) -> void:
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	for i in range(0, tris.size(), 3):
		var a: Vector2 = outline[tris[i]]
		var b: Vector2 = outline[tris[i + 1]]
		var c: Vector2 = outline[tris[i + 2]]
		if (b - a).cross(c - a) > 0.0:
			var t: Vector2 = b
			b = c
			c = t
		tri(at * Vector3(a.x, a.y, deep * 0.5), at * Vector3(b.x, b.y, deep * 0.5), at * Vector3(c.x, c.y, deep * 0.5))
		tri(at * Vector3(a.x, a.y, -deep * 0.5), at * Vector3(c.x, c.y, -deep * 0.5), at * Vector3(b.x, b.y, -deep * 0.5))
	var turn: bool = Geometry2D.is_polygon_clockwise(outline)
	for i in range(outline.size()):
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		if turn:
			var t: Vector2 = a
			a = b
			b = t
		quad(at * Vector3(a.x, a.y, deep * 0.5), at * Vector3(a.x, a.y, -deep * 0.5), at * Vector3(b.x, b.y, -deep * 0.5), at * Vector3(b.x, b.y, deep * 0.5))

# A cross-section (x = sideways, y = out of the curve) carried along a way in space. `up` = the side vector that stays.
func sweep(section: Array, way: Array, side: Vector3, scale_at: Callable = Callable()) -> void:
	var rings: Array = []
	for i in range(way.size()):
		var before: Vector3 = way[maxi(i - 1, 0)]
		var after: Vector3 = way[mini(i + 1, way.size() - 1)]
		var go: Vector3 = (after - before).normalized()
		var out: Vector3 = side.cross(go).normalized()
		var s: float = 1.0 if scale_at.is_null() else float(scale_at.call(float(i) / float(way.size() - 1)))
		var ring: Array[Vector3] = []
		for p in section:
			ring.append((way[i] as Vector3) + (side * p.x + out * p.y) * s)
		rings.append(ring)
	loft(rings, true, true)

func add(other: RefCounted, at: Transform3D) -> void:
	for p in other.pts:
		pts.append(at * p)

# -> {"faces": ArrayMesh, "lines": ArrayMesh}
func commit() -> Dictionary:
	var n: int = pts.size()
	var ids := PackedInt32Array()
	ids.resize(n)
	var known: Dictionary = {}
	var spots := PackedVector3Array()
	for i in range(n):
		var key := Vector3i((pts[i] / SNAP).round())
		if not known.has(key):
			known[key] = spots.size()
			spots.append(pts[i])
		ids[i] = known[key]
	var fn := PackedVector3Array()
	var area := PackedFloat32Array()
	var at_spot: Array = []
	at_spot.resize(spots.size())
	@warning_ignore("integer_division")
	for f in range(n / 3):
		var c: Vector3 = (pts[f * 3 + 2] - pts[f * 3]).cross(pts[f * 3 + 1] - pts[f * 3])
		area.append(c.length())
		fn.append(c.normalized())
		for k in range(3):
			var s: int = ids[f * 3 + k]
			if at_spot[s] == null:
				at_spot[s] = []
			(at_spot[s] as Array).append(f)
	var normals := PackedVector3Array()
	normals.resize(n)
	var soft: float = cos(deg_to_rad(smooth_deg))
	for i in range(n):
		@warning_ignore("integer_division")
		var own: Vector3 = fn[i / 3]
		var sum := Vector3.ZERO
		for f in at_spot[ids[i]]:
			if fn[f].dot(own) > soft:
				sum += fn[f] * area[f]
		normals[i] = sum.normalized() if sum.length_squared() > 0.0 else own
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var raw := SurfaceTool.new()
	raw.create_from_arrays(arrays)
	raw.index()
	var faces: ArrayMesh = raw.commit()
	return {"faces": faces, "lines": _lines(ids, spots, fn)}

func _lines(ids: PackedInt32Array, spots: PackedVector3Array, fn: PackedVector3Array) -> ArrayMesh:
	var edges: Dictionary = {}
	@warning_ignore("integer_division")
	for f in range(ids.size() / 3):
		for k in range(3):
			var a: int = ids[f * 3 + k]
			var b: int = ids[f * 3 + (k + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if edges.has(key):
				(edges[key] as Array).append(f)
			else:
				edges[key] = [f]
	var sharp: float = cos(deg_to_rad(crease_deg))
	var v := PackedVector3Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var c2 := PackedFloat32Array()
	var idx := PackedInt32Array()
	for key in edges:
		var fs: Array = edges[key]
		var na: Vector3 = fn[fs[0]]
		var nb: Vector3 = fn[fs[1]] if fs.size() > 1 else -na
		var d: float = na.dot(nb)
		if d > 0.9995:
			continue
		var crease: float = 1.0 if d < sharp else 0.0
		var a: Vector3 = spots[key.x]
		var b: Vector3 = spots[key.y]
		var parts: int = clampi(ceili(a.distance_to(b) / 0.9), 1, 24) if crease > 0.5 else 1
		for p in range(parts):
			var s: Vector3 = a.lerp(b, float(p) / float(parts))
			var e: Vector3 = a.lerp(b, float(p + 1) / float(parts))
			var at: int = v.size()
			for q in [[s, e, 1.0], [s, e, -1.0], [e, s, -1.0], [e, s, 1.0]]:
				v.append(q[0])
				var o: Vector3 = q[1]
				c0.append_array([o.x, o.y, o.z, q[2]])
				c1.append_array([na.x, na.y, na.z, crease])
				c2.append_array([nb.x, nb.y, nb.z, 0.0])
			idx.append_array([at, at + 1, at + 2, at + 1, at + 3, at + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_CUSTOM0] = c0
	arrays[Mesh.ARRAY_CUSTOM1] = c1
	arrays[Mesh.ARRAY_CUSTOM2] = c2
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	var kind: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, (kind << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (kind << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (kind << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))
	return m
