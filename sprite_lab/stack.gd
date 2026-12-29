extends RefCounted

# Sprite stacking, the trick of the two films Pumpkin sent (12-29): a figure is cut into flat slices, the slices lie on top of each other, and turned a little
# they look solid. There every slice is a small picture. Here every slice is a flat drawn ring that hangs on the bones, so the same stack plays all his moves
# and stays sharp close up. The slices of the arms stand across the arm, all others lie level.
# Seen from the side a flat slice has no height and the figure would fall apart into lines (the films always look down on it), so a slice here is as thick as
# the way to the next one. An experiment to look at, see README.md; not in the game's own switches.
const Gear := preload("res://sprite_lab/gear.gd")
const Card := preload("res://sprite_lab/card.gd")
const SIZES: Dictionary = {"coarse": [0.026, 0.0], "middle": [0.012, 0.0], "fine": [0.004, 0.030]} # between two slices, width of a ring; 0 = slices of square dots, as in the films
const HEAD: String = """
varying float v_in;                   // 0 on the top of a slice, 1 on its side
"""
const TILT: String = """
	v_in = CUSTOM1.x;
"""
# The black edge of the whole stack: the same rings, wider and further back.
const INK: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
uniform float wide = 0.007;
uniform float back = 0.10;
uniform vec3 ink : source_color = vec3(0.045, 0.028, 0.055);
void vertex() {
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	at.xy += n.xy / max(length(n.xy), 0.001) * wide;
	vec4 clip = PROJECTION_MATRIX * at;
	vec4 behind = PROJECTION_MATRIX * vec4(at.xyz + normalize(at.xyz) * back, 1.0);
	clip.z = behind.z / behind.w * clip.w;
	POSITION = clip;
}
void fragment() { ALBEDO = GRADE_VIEW(ink); }
"""
var rings: int = 0
var layers: int = 0
var nodes: Array[MeshInstance3D] = []
var mats: Array[ShaderMaterial] = []
var _hidden: Array[MeshInstance3D] = []
static var _shaders: Dictionary = {}

# After Gear.dress(): he keeps his colours, only the bodies are exchanged.
func build(model: Node3D, size: String) -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not Gear.dresses(mi) or not mi.visible or mi.skin == null: # a drawn blade is a thing in his hand
			continue
		var made := MeshInstance3D.new()
		made.name = "Stack_" + mi.name
		made.mesh = _cut(mi.mesh, 0 if Gear._part(mi.name) == "arms" else 1, SIZES[size]) if SIZES[size][1] > 0.0 else _dots(mi.mesh, SIZES[size][0])
		made.skin = mi.skin
		made.custom_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 5.0)
		mi.get_parent().add_child(made)
		made.skeleton = made.get_path_to(mi.get_node(mi.skeleton)) if not mi.skeleton.is_empty() else NodePath()
		made.transform = mi.transform
		for s in range(mi.mesh.get_surface_count()):
			var mat: ShaderMaterial = (mi.get_active_material(s) as ShaderMaterial).duplicate()
			mat.shader = _taught(mat.shader, size)
			mat.set_shader_parameter("ribbon", -1.0) # no light from behind: it would be painted on every single step
			if SIZES[size][1] <= 0.0: # no pen lines: they are finer than a dot
				mat.set_shader_parameter("drawn", 0.0)
				mat.set_shader_parameter("folds", 0.0)
				mat.set_shader_parameter("shine", 0.0)
			var ink := ShaderMaterial.new()
			ink.shader = _ink()
			mat.next_pass = ink
			made.set_surface_override_material(s, mat)
			mats.append_array([mat, ink])
		made.set_instance_shader_parameter("fighter_key", mi.get_instance_shader_parameter("fighter_key"))
		mi.visible = false
		_hidden.append(mi)
		nodes.append(made)

# Every picture: the light belongs to the mesh the stack stands in for.
func follow() -> void:
	for i in range(nodes.size()):
		nodes[i].set_instance_shader_parameter("fighter_key", _hidden[i].get_instance_shader_parameter("fighter_key"))

func clear() -> void:
	for n in nodes:
		n.free()
	for mi in _hidden:
		mi.visible = true
	nodes.clear()
	mats.clear()
	_hidden.clear()

static func _ink() -> Shader:
	if not _shaders.has("ink"):
		_shaders["ink"] = Shader.new()
		_shaders["ink"].code = Card.teach(INK)
	return _shaders["ink"]

static func _taught(from: Shader, size: String) -> Shader:
	var key: String = "%d %s" % [from.get_instance_id(), size]
	if not _shaders.has(key):
		var text: String = from.code.replace("void vertex() {", HEAD + "\nvoid vertex() {" + TILT)
		if not text.contains("cull_disabled"):
			text = text.replace("render_mode ", "render_mode cull_disabled, ").replace("cull_back, ", "").replace(", cull_back", "")
		var last: int = text.rfind("	ALBEDO = ")
		if SIZES[size][1] <= 0.0: # the side of a slice is a little darker than its top
			text = text.substr(0, last) + "	c *= 1.0 - 0.28 * v_in;\n" + text.substr(last)
		# A slice has no inside: what is lit is said by the body it was cut from. Godot turns the normal round on the back of a triangle; that is undone.
		text = text.replace("FRONT_FACING", "true")
		var first: String = "	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;\n"
		if SIZES[size][1] > 0.0: # the slices of the far side stay out: at thin places they would stand a hair beside the near ones
			first += "	if (dot(NORMAL, VIEW) < -0.35) { discard; }\n"
		text = text.replace("void fragment() {", "void fragment() {\n" + first)
		_shaders[key] = Shader.new()
		_shaders[key].code = text
	return _shaders[key]

const NET: float = 0.003
static func _place(layer: int, p: Vector3, axis: int) -> Vector3i:
	return Vector3i(layer, floori((p.x if axis == 1 else p.y) / NET), floori(p.z / NET))

# Every slice as a net of what its edge touches, to know how thick he is there: a ring wider than half of that would come out on the other side.
static func _net(src: ArrayMesh, axis: int, step: float) -> Dictionary:
	var net: Dictionary = {}
	for s in range(src.get_surface_count()):
		var a: Array = src.surface_get_arrays(s)
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			var c: Array[Vector3] = [p[ix[i]], p[ix[i + 1]], p[ix[i + 2]]]
			var low: int = ceili(minf(c[0][axis], minf(c[1][axis], c[2][axis])) / step - 0.5)
			var high: int = floori(maxf(c[0][axis], maxf(c[1][axis], c[2][axis])) / step - 0.5)
			for layer in range(low, high + 1):
				var at: float = (float(layer) + 0.5) * step
				var ends: Array[Vector3] = []
				for k in range(3):
					var q: Vector3 = c[(k + 1) % 3]
					if (c[k][axis] < at) != (q[axis] < at):
						ends.append(c[k].lerp(q, (at - c[k][axis]) / (q[axis] - c[k][axis])))
				if ends.size() == 2:
					var many: int = ceili(ends[0].distance_to(ends[1]) / NET) + 1
					for k in range(many):
						net[_place(layer, ends[0].lerp(ends[1], float(k) / float(many)), axis)] = nn[ix[i]]
	return net

static func _room(net: Dictionary, layer: int, p: Vector3, way: Vector3, wide: float, axis: int) -> float:
	var d: float = NET * 1.5
	while d < wide * 2.0:
		var hit: Variant = net.get(_place(layer, p - way * d, axis))
		if hit != null and (hit as Vector3).dot(way) < 0.1:
			return d * 0.5
		d += NET
	return wide

# Slices of square dots: what the films show. A dot is as high as its slice is thick; only sides that can be seen are kept.
func _dots(src: ArrayMesh, cell: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	var taken: Dictionary = {}
	var kept: Array = []
	var many: int = src.get_surface_count()
	for s in range(many - 1, -1, -1): # the drawn face comes last in the head's mesh and wins over the skin under it
		var a: Array = src.surface_get_arrays(s)
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var dots: Dictionary = {}
		for i in range(0, ix.size(), 3):
			var u: Vector3 = p[ix[i + 1]] - p[ix[i]]
			var v: Vector3 = p[ix[i + 2]] - p[ix[i]]
			var n: int = ceili(maxf(maxf(u.length(), v.length()), (u - v).length()) / (cell * 0.5)) + 1
			for x in range(n + 1):
				for y in range(n + 1 - x):
					var q: Vector3 = p[ix[i]] + u * (float(x) / n) + v * (float(y) / n)
					var key := Vector3i((q / cell).floor())
					var off: float = q.distance_squared_to((Vector3(key) + Vector3.ONE * 0.5) * cell)
					if a[Mesh.ARRAY_CUSTOM0] != null and a[Mesh.ARRAY_CUSTOM0][ix[i] * 4 + 3] > 1.5 and a[Mesh.ARRAY_NORMAL][ix[i]].dot(Vector3(q.x, 0.0, q.z)) < 0.0:
						off += 1.0 # the coat has an outside and an inside in the same dot
					if taken.get(key, s) == s and off < (dots[key][4] if dots.has(key) else INF):
						taken[key] = s
						dots[key] = [ix[i], ix[i + 1], ix[i + 2], Vector2(float(x) / n, float(y) / n), off]
		kept.push_front([a, dots])
	for s in range(many):
		var a: Array = kept[s][0]
		var made: Array = []
		made.resize(Mesh.ARRAY_MAX)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
			made[k] = PackedVector3Array()
		for k in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_WEIGHTS]:
			made[k] = PackedFloat32Array()
		for k in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			made[k] = PackedVector2Array()
		made[Mesh.ARRAY_COLOR] = PackedColorArray()
		made[Mesh.ARRAY_BONES] = PackedInt32Array()
		made[Mesh.ARRAY_INDEX] = PackedInt32Array()
		for key: Vector3i in kept[s][1]:
			var d: Array = kept[s][1][key]
			var f: Vector2 = d[3]
			var w: Array[float] = [1.0 - f.x - f.y, f.x, f.y]
			var best: int = d[0] if w[0] >= w[1] and w[0] >= w[2] else (d[1] if w[1] >= w[2] else d[2])
			for side: Vector3i in [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.BACK, Vector3i.FORWARD]:
				if taken.has(key + side):
					continue
				var first: int = made[Mesh.ARRAY_VERTEX].size()
				var mid: Vector3 = (Vector3(key) + Vector3.ONE * 0.5 + Vector3(side) * 0.5) * cell
				var e1: Vector3 = Vector3(side.y, side.z, side.x).abs() * cell * 0.5
				var e2: Vector3 = Vector3(side.z, side.x, side.y).abs() * cell * 0.5
				for c: Vector3 in [-e1 - e2, e1 - e2, -e1 + e2, e1 + e2]:
					made[Mesh.ARRAY_VERTEX].append(mid + c)
					made[Mesh.ARRAY_NORMAL].append(a[Mesh.ARRAY_NORMAL][best])
					made[Mesh.ARRAY_TANGENT].append_array([side.x, side.y, side.z, 1.0])
					var uv := Vector2.ZERO
					var uv2 := Vector2.ZERO
					var col := Color(0.0, 0.0, 0.0, 0.0)
					for k in range(3):
						uv += a[Mesh.ARRAY_TEX_UV][d[k]] * w[k]
						uv2 += a[Mesh.ARRAY_TEX_UV2][d[k]] * w[k]
						col += (a[Mesh.ARRAY_COLOR][d[k]] if a[Mesh.ARRAY_COLOR] != null else Color.WHITE) * w[k]
					made[Mesh.ARRAY_TEX_UV].append(uv)
					made[Mesh.ARRAY_TEX_UV2].append(Vector2(a[Mesh.ARRAY_TEX_UV2][best].x, uv2.y))
					made[Mesh.ARRAY_COLOR].append(col)
					for k in range(4):
						made[Mesh.ARRAY_CUSTOM0].append(a[Mesh.ARRAY_CUSTOM0][best * 4 + k] if a[Mesh.ARRAY_CUSTOM0] != null else 0.0)
						made[Mesh.ARRAY_BONES].append(a[Mesh.ARRAY_BONES][best * 4 + k])
						made[Mesh.ARRAY_WEIGHTS].append(a[Mesh.ARRAY_WEIGHTS][best * 4 + k])
					made[Mesh.ARRAY_CUSTOM1].append_array([0.0 if side.y != 0 else 1.0, float(key.y), 0.0, 0.0])
				made[Mesh.ARRAY_INDEX].append_array([first, first + 1, first + 2, first + 2, first + 1, first + 3])
				rings += 1
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		out.surface_set_name(s, src.surface_get_name(s))
	var levels: Dictionary = {}
	for key: Vector3i in taken:
		levels[key.y] = true
	layers += levels.size()
	return out

func _cut(src: ArrayMesh, axis: int, size: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	var step: float = size[0]
	var wide: float = size[1]
	var net: Dictionary = _net(src, axis, step)
	var up := Vector3.UP if axis == 1 else Vector3.RIGHT
	var seen: Dictionary = {}
	for s in range(src.get_surface_count()):
		var a: Array = src.surface_get_arrays(s)
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var u1: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var u2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var rest: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0] if a[Mesh.ARRAY_CUSTOM0] != null else PackedFloat32Array()
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var op := PackedVector3Array()
		var on := PackedVector3Array()
		var ot := PackedFloat32Array()
		var o1 := PackedVector2Array()
		var o2 := PackedVector2Array()
		var oc := PackedColorArray()
		var r0 := PackedFloat32Array()
		var r1 := PackedFloat32Array()
		var ob := PackedInt32Array()
		var ow := PackedFloat32Array()
		var oi := PackedInt32Array()
		for i in range(0, ix.size(), 3):
			var t: Array[int] = [ix[i], ix[i + 1], ix[i + 2]]
			var h: Array[float] = [p[t[0]][axis] / step, p[t[1]][axis] / step, p[t[2]][axis] / step]
			var low: int = ceili(minf(h[0], minf(h[1], h[2])) - 0.5)
			var high: int = floori(maxf(h[0], maxf(h[1], h[2])) - 0.5)
			for layer in range(low, high + 1):
				var at: float = float(layer) + 0.5
				var ends: Array = []
				for k in range(3):
					var h0: float = h[k]
					var h1: float = h[(k + 1) % 3]
					if (h0 < at) != (h1 < at):
						ends.append([t[k], t[(k + 1) % 3], (at - h0) / (h1 - h0)])
				if ends.size() < 2:
					continue
				seen[layer] = true
				rings += 1
				var first: int = op.size()
				for e in ends:
					var i0: int = e[0]
					var i1: int = e[1]
					var f: float = e[2]
					var near: int = i0 if f < 0.5 else i1
					var pos: Vector3 = p[i0].lerp(p[i1], f)
					var n: Vector3 = nn[i0].lerp(nn[i1], f).normalized()
					var way: Vector3 = n - up * n.dot(up)
					way = way / maxf(way.length(), 0.25)
					var room: float = _room(net, layer, pos, way, wide, axis)
					var bones: Dictionary = {}
					for k in range(4):
						bones[bo[i0 * 4 + k]] = float(bones.get(bo[i0 * 4 + k], 0.0)) + we[i0 * 4 + k] * (1.0 - f)
						bones[bo[i1 * 4 + k]] = float(bones.get(bo[i1 * 4 + k], 0.0)) + we[i1 * 4 + k] * f
					var ids: Array = bones.keys()
					ids.sort_custom(func(x: int, y: int) -> bool: return bones[x] > bones[y])
					var sum: float = 0.0
					for k in range(mini(4, ids.size())):
						sum += bones[ids[k]]
					for row in range(3): # the side of the slice, from below to above, then its top (or its underside, where he overhangs)
						var lift: float = (-0.5 if row == 0 else 0.5) * step * (-1.0 if n.dot(up) < -0.05 else 1.0)
						op.append(pos + up * lift - way * (room if row == 2 else 0.0))
						on.append(n)
						ot.append_array([up.x, up.y, up.z, 1.0])
						o1.append(u1[i0].lerp(u1[i1], f))
						o2.append(Vector2(u2[t[0]].x, lerpf(u2[i0].y, u2[i1].y, f)))
						if not col.is_empty():
							oc.append(col[i0].lerp(col[i1], f))
						if not rest.is_empty():
							for k in range(4):
								r0.append(lerpf(rest[i0 * 4 + k], rest[i1 * 4 + k], f) + up[k] * lift if k < 3 else rest[near * 4 + 3])
						r1.append_array([1.0 if row < 2 else 0.0, float(layer), 0.0, 0.0])
						for k in range(4):
							ob.append(ids[k] if k < ids.size() else 0)
							ow.append(bones[ids[k]] / sum if k < ids.size() else 0.0)
				if absf(nn[t[0]].dot(up)) > 0.08:
					oi.append_array([first + 1, first + 2, first + 4, first + 4, first + 2, first + 5])
					rings += 1
				oi.append_array([first, first + 1, first + 3, first + 3, first + 1, first + 4])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = op
		arrays[Mesh.ARRAY_NORMAL] = on
		arrays[Mesh.ARRAY_TANGENT] = ot
		arrays[Mesh.ARRAY_TEX_UV] = o1
		arrays[Mesh.ARRAY_TEX_UV2] = o2
		if not oc.is_empty():
			arrays[Mesh.ARRAY_COLOR] = oc
		if not r0.is_empty():
			arrays[Mesh.ARRAY_CUSTOM0] = r0
		arrays[Mesh.ARRAY_CUSTOM1] = r1
		arrays[Mesh.ARRAY_BONES] = ob
		arrays[Mesh.ARRAY_WEIGHTS] = ow
		arrays[Mesh.ARRAY_INDEX] = oi
		var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
		if not r0.is_empty():
			flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		out.surface_set_name(s, src.surface_get_name(s))
	layers += seen.size()
	return out
