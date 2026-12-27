extends "res://tools/target_clips.gd"

# Bakes the light bodies of the pile once, on the PC: your fighter in the four lying poses of old_body.gd, as plain meshes without bones, a near and a far one.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 96x108 --audio-driver Dummy -s res://loop_lab/bake_bodies.gd
const OldBody := preload("res://loop_lab/old_body.gd")
const NEAR: int = 4100             # triangles
const FAR: int = 900
const CORNER: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
const TO: String = "res://loop_lab/bodies_varkhen.res"

func _main() -> void:
	await _ready_scene()
	var out := Resource.new()
	var near: Array = []
	var far: Array = []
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
	out.set_meta("near", near)
	out.set_meta("far", far)
	out.set_meta("lift", lifts)
	print("BAKED %s: %d" % [TO, ResourceSaver.save(out, TO, ResourceSaver.FLAG_COMPRESS)])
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
			rest.append_array(a[Mesh.ARRAY_CUSTOM0])
			for i: int in a[Mesh.ARRAY_INDEX]:
				index.append(first + i)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = at
	out[Mesh.ARRAY_NORMAL] = normal
	out[Mesh.ARRAY_COLOR] = colour
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_TEX_UV2] = uv2
	out[Mesh.ARRAY_CUSTOM0] = rest
	out[Mesh.ARRAY_INDEX] = index
	return out

var _told: Dictionary = {}         # bone -> its pose with cloth and face on top, read at the moment the skin is told
func _shown(skel: Skeleton3D, id: int) -> Transform3D:
	if not _told.has(skel):
		_told[skel] = {}
		skel.skeleton_updated.connect(func() -> void:
			for b in range(skel.get_bone_count()):
				_told[skel][b] = skel.get_bone_global_pose(b))
	return _told[skel].get(id, skel.get_bone_global_pose(id))

# Fewer triangles, same outline: Godot's own simplifier picks which corners stay, the arrays keep only those. It stops where the shape would suffer, so what it
# leaves goes through it again.
func _light(whole: Array, want: int) -> ArrayMesh:
	var now: Array = whole
	for _pass in range(5):
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, now.duplicate(), [], {}, null, "body", CORNER)
		im.generate_lods(60.0, 25.0, [])
		var pick: PackedInt32Array = now[Mesh.ARRAY_INDEX]
		for l in range(im.get_surface_lod_count(0)):
			var tris: PackedInt32Array = im.get_surface_lod_indices(0, l)
			if tris.size() / 3 > want * 0.6 and tris.size() < pick.size():
				pick = tris
		if pick.size() == (now[Mesh.ARRAY_INDEX] as PackedInt32Array).size():
			break
		now = _only(im.get_surface_arrays(0), pick)
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, now, [], {}, CORNER)
	print("  %d triangles -> %d (%d corners)" % [(whole[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, (now[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, (now[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()])
	return out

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
