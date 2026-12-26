extends SceneTree

# Last step of build_target.sh: gives every vertex of the TARGET fighter his place in the rest pose (CUSTOM0 xyz, metres) and how much of an edge it is
# (w, 0 flat .. 1 corner). The metal in the shader hangs its scratches, dents and worn edges on these, so they stay on the plate however he moves.
#   godot --headless --path . -s res://tools/roster/mark_metal.gd -- res://models/vrm/target/Varkhen_B.fighter.scn
const FLAGS: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

const PLATES: Array[Color] = [Color("5a5857"), Color("979491")] # the breastplate and its lips: metal too, though the older looks know them as cloth
var _plates: Array[int] = []

func _initialize() -> void:
	var path: String = OS.get_cmdline_user_args()[0]
	var model: Node = (load(path) as PackedScene).instantiate()
	var done: Dictionary = {}
	var palette: PackedColorArray = (model.get_meta("vrm_fighter") as Dictionary).get("palette", PackedColorArray())
	for i in range(palette.size()):
		for plate in PLATES:
			if absf(palette[i].r - plate.r) + absf(palette[i].g - plate.g) + absf(palette[i].b - plate.b) < 0.02:
				_plates.append(i)
	print("PLATE SLOTS ", _plates)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh is ArrayMesh and not done.has(mi.mesh):
			done[mi.mesh] = _marked(mi.mesh, 0.0 if String(mi.name).begins_with("Prop_") else 1.0) # a blade is all corners, and has a honed edge of its own
		mi.mesh = done.get(mi.mesh, mi.mesh)
	var scene := PackedScene.new()
	scene.pack(model)
	var err: int = ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
	print("METAL_MARKS %s: %d meshes, %s, %d bytes" % [path, done.size(), error_string(err), FileAccess.get_file_as_bytes(path).size()])
	model.free()
	quit(err)

func _marked(src: ArrayMesh, edges: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.resource_name = src.resource_name
	out.blend_shape_mode = src.blend_shape_mode
	for b in range(src.get_blend_shape_count()):
		out.add_blend_shape(src.get_blend_shape_name(b))
	for s in range(src.get_surface_count()):
		var arrays: Array = src.surface_get_arrays(s)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var way: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var sum: Dictionary = {} # place -> every normal that meets there
		for i in range(at.size()):
			var key := Vector3i((at[i] * 4000.0).round())
			if not sum.has(key):
				sum[key] = []
			(sum[key] as Array).append(way[i])
		var marks: PackedFloat32Array = []
		marks.resize(at.size() * 4)
		for i in range(at.size()):
			var least: float = 1.0
			for other: Vector3 in sum[Vector3i((at[i] * 4000.0).round())]:
				least = minf(least, way[i].dot(other))
			marks[i * 4] = at[i].x
			marks[i * 4 + 1] = at[i].y
			marks[i * 4 + 2] = at[i].z
			marks[i * 4 + 3] = smoothstep(0.90, 0.35, least) * edges
		if arrays[Mesh.ARRAY_COLOR] != null and arrays[Mesh.ARRAY_TEX_UV2] != null and not _plates.is_empty():
			var mask: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for i in range(mask.size()):
				if _plates.has(int(roundf((arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[i].x))):
					mask[i].b = 0.5
			arrays[Mesh.ARRAY_COLOR] = mask
		arrays[Mesh.ARRAY_CUSTOM0] = marks
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, src.surface_get_blend_shape_arrays(s) if src.get_blend_shape_count() > 0 else [], {}, FLAGS)
		out.surface_set_material(s, src.surface_get_material(s))
		out.surface_set_name(s, src.surface_get_name(s))
	out.custom_aabb = src.custom_aabb
	return out
