extends "res://tools/target_clips.gd"

# Bakes the light bodies of the pile once, on the PC: your fighter in the four lying poses of old_body.gd, as plain meshes without bones: near, far, and one for
# the depth of the heap. The TARGET tier has a Varkhen of its own, so there are two sets: run it once as below and once with `-- x set=quality_tier:3` behind it.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 96x108 --audio-driver Dummy -s res://loop_lab/bake_bodies.gd
const OldBody := preload("res://loop_lab/old_body.gd")
const Pile := preload("res://loop_lab/pile.gd")
const NEAR: int = 2600             # triangles
const FAR: int = 800
const HEAP: int = 400
const CORNER: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

func _main() -> void:
	await _ready_scene()
	var baked := Resource.new()
	var near: Array = []
	var far: Array = []
	var heap: Array = []
	var lifts: PackedFloat32Array = []
	var old := OldBody.new()
	root.add_child(old)
	old.build(player)
	for kind in range(4):
		var laid: Transform3D = OldBody.laid(kind, 0.0)
		old.global_transform = Transform3D(laid.basis, laid.origin + Vector3(0.0, 0.30, 14.0))
		old.take("lie_%d" % kind, 0.0)
		await _frames(24) # the cloth falls
		var whole: Array = _gather(old, Transform3D(Basis.IDENTITY, -Vector3(0.0, 0.30, 14.0)))
		var heights: PackedFloat32Array = []
		for v: Vector3 in whole[Mesh.ARRAY_VERTEX]:
			heights.append(v.y)
		heights.sort()
		var lift: float = -0.15 - heights[int(heights.size() * 0.02)] # what lies under him touches the floor, a finger may dip in
		var v3: PackedVector3Array = whole[Mesh.ARRAY_VERTEX]
		for i in range(v3.size()):
			v3[i].y += lift
		whole[Mesh.ARRAY_VERTEX] = v3
		lifts.append(lift)
		near.append(_light(whole, NEAR))
		far.append(_light(whole, FAR))
		heap.append(_plain(whole, HEAP))
	baked.set_meta("near", near)
	baked.set_meta("far", far)
	baked.set_meta("heap", heap)
	baked.set_meta("lift", lifts)
	var to: String = Pile.baked_for(player.active_model_path)
	print("BAKED %s: %d" % [to, ResourceSaver.save(baked, to, ResourceSaver.FLAG_COMPRESS)])
	quit()

# All his parts as they are posed now, in one set of arrays.
func _gather(old: Node3D, place: Transform3D) -> Array:
	var at := PackedVector3Array()
	var normal := PackedVector3Array()
	var colour := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var rest := PackedFloat32Array()
	var index := PackedInt32Array()
	var skel: Skeleton3D = old.skel
	for mi: MeshInstance3D in old.model.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).contains("Blade"):
			continue
		var bones: Array[Transform3D] = []
		for b in range(mi.skin.get_bind_count()):
			var id: int = mi.skin.get_bind_bone(b)
			if id < 0:
				id = skel.find_bone(mi.skin.get_bind_name(b))
			bones.append(place * skel.global_transform * _shown(skel, id) * mi.skin.get_bind_pose(b))
		for s in range(mi.mesh.get_surface_count()):
			var a: Array = mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var bi: PackedInt32Array = a[Mesh.ARRAY_BONES]
			@warning_ignore("integer_division")
			var each: int = bi.size() / v.size()
			var first: int = at.size()
			for i in range(v.size()):
				var p := Vector3.ZERO
				var q := Vector3.ZERO
				for k in range(each):
					var share: float = w[i * each + k]
					if share > 0.0:
						p += (bones[bi[i * each + k]] * v[i]) * share
						q += (bones[bi[i * each + k]].basis * n[i]) * share
				at.append(p)
				normal.append(q.normalized())
			colour.append_array(a[Mesh.ARRAY_COLOR])
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
			uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
			if a[Mesh.ARRAY_CUSTOM0] != null:
				rest.append_array(a[Mesh.ARRAY_CUSTOM0])
			else: # only the TARGET one carries marks
				rest.resize(rest.size() + v.size() * 4)
			for i: int in a[Mesh.ARRAY_INDEX]:
				index.append(first + i)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = normal
	arrays[Mesh.ARRAY_COLOR] = colour
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays

var _told: Dictionary = {}         # bone -> its pose with cloth and face on top, read at the moment the skin is told
func _shown(skel: Skeleton3D, id: int) -> Transform3D:
	if not _told.has(skel):
		_told[skel] = {}
		skel.skeleton_updated.connect(func() -> void:
			for b in range(skel.get_bone_count()):
				_told[skel][b] = skel.get_bone_global_pose(b))
	return _told[skel].get(id, skel.get_bone_global_pose(id))

# The coarsest one. A simplifier stops early at the hundreds of loose pieces he is made of, so here everything inside one cell of a grid becomes one corner, and
# each triangle left takes the one colour of the biggest original triangle behind it. Only for bodies a few fingers tall on the screen.
func _plain(whole: Array, want: int) -> ArrayMesh:
	var cell: float = 0.06
	var got: Dictionary = {}
	for _try in range(12):
		got = _cells(whole, cell)
		var off: float = float((got["tris"] as Dictionary).size()) / float(want)
		if off > 0.9 and off < 1.12:
			break
		cell *= clampf(pow(off, 0.45), 0.6, 1.6)
	var at: Array = got["at"]
	var small: Array = []
	small.resize(Mesh.ARRAY_MAX)
	for key: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var none: Variant = whole[key].duplicate()
		none.clear()
		small[key] = none
	var c := PackedFloat32Array()
	var old: PackedInt32Array = whole[Mesh.ARRAY_INDEX]
	var tris: Dictionary = got["tris"]
	for key: Vector3i in tris:
		var one: Array = tris[key] # [sum of the original faces, biggest area, its first corner]
		var three: Array = [key.x, key.y, key.z]
		var face: Vector3 = (at[key.z] - at[key.x]).cross(at[key.y] - at[key.x])
		if face.dot(one[0]) < 0.0:
			three = [key.x, key.z, key.y]
		var o: int = one[2]
		for v: int in three:
			small[Mesh.ARRAY_VERTEX].append(at[v])
			small[Mesh.ARRAY_NORMAL].append((got["normal"][v] as Vector3).normalized())
			small[Mesh.ARRAY_COLOR].append(whole[Mesh.ARRAY_COLOR][old[o]])
			small[Mesh.ARRAY_TEX_UV].append((whole[Mesh.ARRAY_TEX_UV][old[o]] + whole[Mesh.ARRAY_TEX_UV][old[o + 1]] + whole[Mesh.ARRAY_TEX_UV][old[o + 2]]) / 3.0)
			small[Mesh.ARRAY_TEX_UV2].append(whole[Mesh.ARRAY_TEX_UV2][old[o]])
			for j in range(4):
				c.append(whole[Mesh.ARRAY_CUSTOM0][old[o] * 4 + j])
	small[Mesh.ARRAY_CUSTOM0] = c
	small[Mesh.ARRAY_INDEX] = PackedInt32Array(range(tris.size() * 3))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, small, [], {}, CORNER)
	@warning_ignore("integer_division")
	print("  %d triangles -> %d, plain, cells of %.1f cm" % [old.size() / 3, tris.size(), cell * 100.0])
	return mesh

func _cells(whole: Array, cell: float) -> Dictionary:
	var src: PackedVector3Array = whole[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = whole[Mesh.ARRAY_NORMAL]
	var old: PackedInt32Array = whole[Mesh.ARRAY_INDEX]
	var place: Dictionary = {}
	var of := PackedInt32Array()
	var at: Array = []
	var normal: Array = []
	var many: Array = []
	for i in range(src.size()):
		var k: Vector3i = Vector3i((src[i] / cell).floor())
		if not place.has(k):
			place[k] = at.size()
			at.append(Vector3.ZERO)
			normal.append(Vector3.ZERO)
			many.append(0)
		var v: int = place[k]
		of.append(v)
		at[v] += src[i]
		normal[v] += n[i]
		many[v] += 1
	for v in range(at.size()):
		at[v] /= float(many[v])
	var tris: Dictionary = {}
	for t in range(0, old.size(), 3):
		var three: Array = [of[old[t]], of[old[t + 1]], of[old[t + 2]]]
		if three[0] == three[1] or three[1] == three[2] or three[0] == three[2]:
			continue
		three.sort()
		var key := Vector3i(three[0], three[1], three[2])
		var face: Vector3 = (src[old[t + 2]] - src[old[t]]).cross(src[old[t + 1]] - src[old[t]])
		if not tris.has(key):
			tris[key] = [Vector3.ZERO, -1.0, t]
		tris[key][0] += face
		if face.length() > float(tris[key][1]):
			tris[key][1] = face.length()
			tris[key][2] = t
	return {"at": at, "normal": normal, "tris": tris}

# Fewer triangles, same outline: Godot's own simplifier picks which corners stay, the arrays keep only those. It stops where the shape would suffer, so what it
# leaves goes through it again.
func _light(whole: Array, want: int) -> ArrayMesh:
	var now: Array = whole
	for _pass in range(9):
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, now.duplicate(), [], {}, null, "body", CORNER)
		im.generate_lods(60.0, 25.0, [])
		var pick: PackedInt32Array = now[Mesh.ARRAY_INDEX]
		for l in range(im.get_surface_lod_count(0)): # the one nearest to what is wanted
			var tris: PackedInt32Array = im.get_surface_lod_indices(0, l)
			if tris.size() > 0 and absf(log(float(tris.size()) / 3.0 / want)) < absf(log(float(pick.size()) / 3.0 / want)):
				pick = tris
		if pick.size() == (now[Mesh.ARRAY_INDEX] as PackedInt32Array).size():
			break
		now = _only(im.get_surface_arrays(0), pick)
	@warning_ignore("integer_division")
	if (now[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 < want * 0.7: # it jumped past what was wanted and his arms are gone
		return _plain(whole, want)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, now, [], {}, CORNER)
	@warning_ignore("integer_division")
	print("  %d triangles -> %d (%d corners)" % [(whole[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, (now[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, (now[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()])
	return mesh

func _only(a: Array, pick: PackedInt32Array) -> Array:
	var seen: Dictionary = {}
	var order := PackedInt32Array()
	var index := PackedInt32Array()
	for i in pick:
		if not seen.has(i):
			seen[i] = order.size()
			order.append(i)
		index.append(seen[i])
	var small: Array = []
	small.resize(Mesh.ARRAY_MAX)
	for key: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var kept: Variant = a[key].duplicate()
		kept.resize(order.size())
		for i in range(order.size()):
			kept[i] = a[key][order[i]]
		small[key] = kept
	var c := PackedFloat32Array()
	for i in order:
		for k in range(4):
			c.append(a[Mesh.ARRAY_CUSTOM0][i * 4 + k])
	small[Mesh.ARRAY_CUSTOM0] = c
	small[Mesh.ARRAY_INDEX] = index
	return small
