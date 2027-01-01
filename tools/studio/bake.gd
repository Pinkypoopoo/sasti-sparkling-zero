extends SceneTree
# Makes a studio fighter's files out of what the sculpting scripts wrote: godot --headless --path . -s res://tools/studio/bake.gd -- <in without ending> <out.res>
# (the folder tools/studio is hidden from the import; run it by its real path)
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0] + ".json"))
	var raw := FileAccess.get_file_as_bytes(a[0] + ".bin")
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var face := ArrayMesh.new() # what moves in the face is a mesh of its own, the rest carries no shapes
	face.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var names: Array = []
	for s in info["surfaces"]:
		for k in s["shapes"]:
			if not names.has(k):
				names.append(k)
	for k in names:
		face.add_blend_shape(k)
	for s in info["surfaces"]:
		var n: int = s["verts"]
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		var vec3 := func(at: int) -> PackedVector3Array: return raw.slice(at, at + n * 12).to_vector3_array()
		var vec2 := func(at: int) -> PackedVector2Array: return raw.slice(at, at + n * 8).to_vector2_array()
		arr[Mesh.ARRAY_VERTEX] = vec3.call(int(s["v"]))
		arr[Mesh.ARRAY_NORMAL] = vec3.call(int(s["n"]))
		arr[Mesh.ARRAY_TEX_UV] = vec2.call(int(s["uv"]))
		arr[Mesh.ARRAY_TEX_UV2] = vec2.call(int(s["uv2"]))
		arr[Mesh.ARRAY_COLOR] = raw.slice(int(s["col"]), int(s["col"]) + n * 16).to_color_array()
		arr[Mesh.ARRAY_BONES] = raw.slice(int(s["b"]), int(s["b"]) + n * 16).to_int32_array()
		arr[Mesh.ARRAY_WEIGHTS] = raw.slice(int(s["w"]), int(s["w"]) + n * 16).to_float32_array()
		arr[Mesh.ARRAY_INDEX] = raw.slice(int(s["f"]), int(s["f"]) + int(s["tris"]) * 12).to_int32_array()
		if s.has("tan"):
			arr[Mesh.ARRAY_TANGENT] = raw.slice(int(s["tan"]), int(s["tan"]) + n * 16).to_float32_array()
		var shapes: Array[Array] = []
		var to: ArrayMesh = mesh if s["shapes"].is_empty() else face
		for k in (names if to == face else []):
			var b: Array = []
			b.resize(Mesh.ARRAY_MAX)
			b[Mesh.ARRAY_VERTEX] = vec3.call(int(s["shapes"].get(k, s["v"])))
			b[Mesh.ARRAY_NORMAL] = arr[Mesh.ARRAY_NORMAL]
			b[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
			shapes.append(b)
		to.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shapes, {}, 0)
		to.surface_set_name(to.get_surface_count() - 1, s["name"])
	if face.get_surface_count() > 0:
		mesh.set_meta("face", face)
	mesh.set_meta("bones", info["bones"])
	mesh.set_meta("extra", info.get("extra", []))
	mesh.set_meta("move", info.get("move", {}))
	mesh.set_meta("marks", info.get("marks", {}))
	mesh.set_meta("rest", info["rest"])
	mesh.set_meta("above", info["above"])
	print("SAVED ", ResourceSaver.save(mesh, a[1], ResourceSaver.FLAG_COMPRESS), " ", mesh.get_aabb())
	quit()
