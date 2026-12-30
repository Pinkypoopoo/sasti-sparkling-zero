extends Node3D

# Where all stones of the country stand. A kind of stone is told once (define), then put down as often as wanted. Near the lens a square of ground shows
# its stones with every line; farther away the whole square is ONE mesh made of plain copies, so a kilometre of ruins costs a few draws. A stone that broke
# is taken out of both. Small things simply end where nobody can see them any more.
const Ink := preload("res://world_lab/ink_mesh.gd")
#                                 side of a square, full drawing up to, seen up to (m; times `reach`)
const SORTS: Dictionary = {"tiny": [48.0, 70.0, 130.0], "small": [64.0, 80.0, 9999.0], "big": [128.0, 230.0, 9999.0]}
var world: Node3D = null
var reach: float = 1.0
var detail: float = 1.0         # share of the way that is drawn in full; a phone draws less of it
var kinds: Dictionary = {}      # key -> {"near": {faces, lines}, "far": arrays, "sort", "mat", "casts"}
var items: Array[Dictionary] = []
var squares: Dictionary = {}    # Vector3i(sort, x, z) -> {"near": [nodes], "far": node, "ids", "mid", "half"}
var _line_far: ShaderMaterial = null
var _at := Vector3(1.0e6, 0, 0)

func define(key: String, near: Ink, far: Ink, sort: String, mat: ShaderMaterial = null, casts: bool = true) -> void:
	if world.phone and far != null and (near.pts.size() > 5000 and key != "skull" or key.begins_with("link") or key.begins_with("bone") or key in ["blade", "yoke"] or key.ends_with("pin") or key.begins_with("pin")): # one drawing for all distances
		near = far
	var drawn: Dictionary = near.commit()
	var plain: Dictionary = _bare(far)
	if world.phone and mat == world.void_mat: # black on black needs no pen
		drawn["lines"] = null
		for k in ["a", "b", "na", "nb", "uv"]:
			if plain.has(k):
				@warning_ignore("incompatible_ternary")
				plain[k] = PackedVector3Array() if k != "uv" else PackedVector2Array()
	kinds[key] = {"near": drawn, "far": plain, "sort": sort, "mat": mat if mat != null else world.stone, "casts": casts}

# A mesh that is there already and has no lines of its own (ivy).
func define_mesh(key: String, mesh: Mesh, mat: ShaderMaterial, sort: String) -> void:
	kinds[key] = {"near": {"faces": mesh, "lines": null}, "far": {}, "sort": sort, "mat": mat, "casts": false}

func put(key: String, t: Transform3D) -> int:
	items.append({"key": key, "t": t, "gone": false})
	return items.size() - 1

func place(id: int) -> Transform3D:
	return items[id]["t"]

# Faces and edges as plain lists that can be moved and joined without looking at every number.
func _bare(m: Ink) -> Dictionary:
	if m == null:
		return {}
	var d: Dictionary = m.commit()
	var st := SurfaceTool.new()
	st.create_from(d["faces"], 0)
	st.deindex()
	var f: Array = st.commit_to_arrays()
	var l: Array = (d["lines"] as ArrayMesh).surface_get_arrays(0)
	var other := PackedVector3Array()
	var na := PackedVector3Array()
	var nb := PackedVector3Array()
	var uv := PackedVector2Array()
	var c0: PackedFloat32Array = l[Mesh.ARRAY_CUSTOM0]
	var c1: PackedFloat32Array = l[Mesh.ARRAY_CUSTOM1]
	var c2: PackedFloat32Array = l[Mesh.ARRAY_CUSTOM2]
	var v: PackedVector3Array = l[Mesh.ARRAY_VERTEX]
	var out := PackedVector3Array()
	for i in (l[Mesh.ARRAY_INDEX] as PackedInt32Array):
		out.append(v[i])
		other.append(Vector3(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2]))
		na.append(Vector3(c1[i * 4], c1[i * 4 + 1], c1[i * 4 + 2]))
		nb.append(Vector3(c2[i * 4], c2[i * 4 + 1], c2[i * 4 + 2]))
		uv.append(Vector2(c0[i * 4 + 3], c1[i * 4 + 3]))
	return {"v": f[Mesh.ARRAY_VERTEX], "n": f[Mesh.ARRAY_NORMAL], "a": out, "b": other, "na": na, "nb": nb, "uv": uv}

func build() -> void:
	_line_far = world.mat("line_far")
	_line_far.set_shader_parameter("width_m", 0.045)
	for id in range(items.size()):
		var it: Dictionary = items[id]
		var sort: String = kinds[it["key"]]["sort"]
		var side: float = SORTS[sort][0] * (0.5 if world.phone else 1.0)
		var o: Vector3 = (it["t"] as Transform3D).origin
		var key := Vector3i(["tiny", "small", "big"].find(sort), floori(o.x / side), floori(o.z / side))
		it["sq"] = key
		if not squares.has(key):
			squares[key] = {"ids": [], "near": [], "far": null, "sort": sort}
		(squares[key]["ids"] as Array).append(id)
	for key in squares:
		_fill(key)
	if OS.has_environment("YARD_COUNT"):
		for k in kinds:
			var n: int = items.filter(func(it: Dictionary) -> bool: return it["key"] == k).size()
			@warning_ignore("integer_division")
			var f: int = (kinds[k]["near"]["faces"] as Mesh).get_faces().size() / 3
			@warning_ignore("integer_division")
			var l: int = (kinds[k]["near"]["lines"] as Mesh).get_faces().size() / 3 if kinds[k]["near"]["lines"] != null else 0
			@warning_ignore("integer_division")
			print("%-14s %4d x  near %6d + %6d lines   far %6d + %6d" % [k, n, f, l, (kinds[k]["far"]["v"] as PackedVector3Array).size() / 3 if kinds[k]["far"].has("v") else 0, (kinds[k]["far"]["a"] as PackedVector3Array).size() / 3 if kinds[k]["far"].has("a") else 0])

func _fill(key: Vector3i) -> void:
	var sq: Dictionary = squares[key]
	var by: Dictionary = {}
	var lo := Vector3.ONE * 1.0e6
	var hi := -lo
	for id in sq["ids"]:
		var it: Dictionary = items[id]
		if not by.has(it["key"]):
			by[it["key"]] = []
		it["slot"] = (by[it["key"]] as Array).size()
		(by[it["key"]] as Array).append(id)
		var box: AABB = (it["t"] as Transform3D) * (kinds[it["key"]]["near"]["faces"] as Mesh).get_aabb()
		lo = lo.min(box.position)
		hi = hi.max(box.end)
	sq["lo"] = Vector2(lo.x, lo.z)
	sq["hi"] = Vector2(hi.x, hi.z)
	for k in by:
		var kind: Dictionary = kinds[k]
		for what in ["faces", "lines"]:
			if kind["near"][what] == null:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = kind["near"][what]
			mm.instance_count = (by[k] as Array).size()
			for i in range(mm.instance_count):
				mm.set_instance_transform(i, items[by[k][i]]["t"])
				if what == "faces":
					items[by[k][i]]["mm"] = [mm]
				else:
					(items[by[k][i]]["mm"] as Array).append(mm)
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = kind["mat"] if what == "faces" else world.line
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if what == "faces" and kind["casts"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			(sq["near"] as Array).append(mi)
	_join(sq)

# The square from afar: one mesh, one surface per material and one for all pen lines.
func _join(sq: Dictionary) -> void:
	var skins: Dictionary = {}
	var l: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
	for id in sq["ids"]:
		var it: Dictionary = items[id]
		var far: Dictionary = kinds[it["key"]]["far"]
		if it["gone"] or far.is_empty():
			continue
		var t: Transform3D = it["t"]
		var turn := Transform3D(t.basis.orthonormalized(), Vector3.ZERO)
		var m: ShaderMaterial = kinds[it["key"]]["mat"]
		if not skins.has(m):
			skins[m] = [PackedVector3Array(), PackedVector3Array()]
		skins[m][0].append_array(t * (far["v"] as PackedVector3Array))
		skins[m][1].append_array(turn * (far["n"] as PackedVector3Array))
		l[0].append_array(t * (far["a"] as PackedVector3Array))
		l[1].append_array(t * (far["b"] as PackedVector3Array))
		l[2].append_array(turn * (far["na"] as PackedVector3Array))
		l[3].append_array(turn * (far["nb"] as PackedVector3Array))
		l[4].append_array(far["uv"])
	if sq["far"] == null and skins.is_empty():
		return
	if sq["far"] == null:
		var mi := MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		sq["far"] = mi
	var mesh := ArrayMesh.new()
	for m in skins:
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = skins[m][0]
		a[Mesh.ARRAY_NORMAL] = skins[m][1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	if world.phone: # the pen lines are a piece of their own that ends earlier
		if sq.get("pen") == null:
			var pen := MeshInstance3D.new()
			pen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pen.visible = false
			add_child(pen)
			sq["pen"] = pen
		(sq["far"] as MeshInstance3D).mesh = mesh
		mesh = ArrayMesh.new()
	if not (l[0] as PackedVector3Array).is_empty():
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = l[0]
		a[Mesh.ARRAY_TEX_UV] = l[4]
		for i in range(3):
			a[Mesh.ARRAY_CUSTOM0 + i] = (l[i + 1] as PackedVector3Array).to_byte_array().to_float32_array()
		var f: int = Mesh.ARRAY_CUSTOM_RGB_FLOAT
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (f << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (f << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (f << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))
		mesh.surface_set_material(mesh.get_surface_count() - 1, _line_far)
	(sq["pen" if world.phone else "far"] as MeshInstance3D).mesh = mesh

func take(id: int) -> void: # it broke
	_mark(id, true)

func give(id: int) -> void:
	_mark(id, false)

func _mark(id: int, gone: bool) -> void:
	var it: Dictionary = items[id]
	if it["gone"] == gone:
		return
	it["gone"] = gone
	for mm in it["mm"]:
		(mm as MultiMesh).set_instance_transform(it["slot"], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)) if gone else it["t"])
	var sq: Dictionary = squares[it["sq"]]
	if not sq.get("stale", false):
		sq["stale"] = true
		_tidy.call_deferred(sq)

func _tidy(sq: Dictionary) -> void:
	sq["stale"] = false
	_join(sq)

# Which squares show what. Looked at again when the lens has gone a few metres.
func follow(lens: Vector3, now: bool = false) -> void:
	if not now and lens.distance_squared_to(_at) < 16.0:
		return
	_at = lens
	var p := Vector2(lens.x, lens.z)
	for key in squares:
		var sq: Dictionary = squares[key]
		var gap: Vector2 = ((sq["lo"] as Vector2) - p).max(p - (sq["hi"] as Vector2)).max(Vector2.ZERO)
		var d: float = gap.length()
		var sort: Array = SORTS[sq["sort"]]
		var until: float = float(sort[1]) * reach * detail
		if sq["far"] == null: # it has no plain copy: it is there in full until it is small enough to be lost in the grass (on a phone graves and stones used to spring up 16 m before him)
			until = float(sort[2]) * reach * (1.0 if detail > 0.9 else 0.72)
		var full: bool = d < until + (6.0 if sq.get("full", false) else 0.0) # it does not flicker on the border
		if sq.get("pen") != null:
			(sq["pen"] as Node3D).visible = not full and d < 95.0 * reach
		if sq.get("full", null) == full and sq["sort"] != "tiny":
			continue
		sq["full"] = full
		for n in sq["near"]:
			(n as Node3D).visible = full
		if sq["far"] != null:
			(sq["far"] as Node3D).visible = not full and d < float(sort[2]) * reach
