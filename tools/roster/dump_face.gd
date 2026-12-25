extends SceneTree

# The base VRM's face skin after the roster body reshape, before any face shaping: the raw material of head A (tools/roster/head_varkhen.py).
#   godot --headless --path . -s res://tools/roster/dump_face.gd -- <base_vrm_name> <out.json> res://data/roster/<id>.json
const RosterShape = preload("res://roster_shape.gd")

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var vrm: Node = (load("res://models/vrm/%s.vrm" % args[0]) as PackedScene).instantiate()
	var skel: Skeleton3D = vrm.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var shape: Dictionary = RosterShape.plan(skel, JSON.parse_string(FileAccess.get_file_as_string(args[2])))
	var out: Dictionary = {"v": [], "f": [], "boxes": {}}
	for node in vrm.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			var mname: String = mat.resource_name if mat != null else ""
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var bw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per: int = int(float(bi.size()) / float(maxi(verts.size(), 1)))
			var moved := PackedVector3Array()
			for v in range(verts.size()):
				var ids := PackedInt32Array()
				var ws := PackedFloat32Array()
				for k in range(per):
					ids.append(skel.find_bone(mi.skin.get_bind_name(bi[v * per + k])))
					ws.append(bw[v * per + k])
				moved.append(RosterShape.move(shape, verts[v], ids, ws))
			if mname.contains("Face") or mname.contains("Eye"):
				var box := AABB(moved[0], Vector3.ZERO)
				for p in moved:
					box = box.expand(p)
				out["boxes"]["%s/%d" % [mname, s]] = [box.position.x, box.position.y, box.position.z, box.end.x, box.end.y, box.end.z]
			if mname.contains("Face") and mname.contains("SKIN"):
				var base: int = (out["v"] as Array).size()
				for p in moved:
					out["v"].append([p.x, p.y, p.z])
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				for i in range(0, idx.size(), 3):
					out["f"].append([idx[i] + base, idx[i + 1] + base, idx[i + 2] + base])
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("DUMP_FACE_OK verts=%d tris=%d %s" % [(out["v"] as Array).size(), (out["f"] as Array).size(), str(out["boxes"])])
	vrm.free()
	quit()
