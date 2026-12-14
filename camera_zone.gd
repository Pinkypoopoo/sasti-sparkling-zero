extends Area3D

# A volume that chooses the view while the player stands inside it. Containment
# is computed from the position (not from physics overlap signals), so it is the
# same on every tick and can be tested without a physics step.

enum Kind { SPHERE, BOX }
enum View { TPP, FPP }

var shape_kind: Kind = Kind.SPHERE
var view: View = View.FPP
var priority_rank: int = 0
var blend_time: float = 0.22
# Sphere: x is the radius. Box: half extents.
var extent: Vector3 = Vector3(8.0, 4.0, 8.0)
var _outline: MeshInstance3D = null

func _init() -> void:
	monitoring = false
	monitorable = false
	collision_layer = 0
	collision_mask = 0

func contains(point: Vector3, margin: float = 0.0) -> bool:
	var d: Vector3 = point - position
	if shape_kind == Kind.SPHERE:
		return d.length() <= extent.x + margin
	return absf(d.x) <= extent.x + margin and absf(d.y) <= extent.y + margin and absf(d.z) <= extent.z + margin

func to_dict() -> Dictionary:
	return {"shape": int(shape_kind), "view": int(view), "priority": priority_rank, "blend": blend_time,
		"pos": [position.x, position.y, position.z], "extent": [extent.x, extent.y, extent.z]}

func from_dict(d: Dictionary) -> void:
	shape_kind = clampi(int(d.get("shape", 0)), 0, 1) as Kind
	view = clampi(int(d.get("view", 1)), 0, 1) as View
	priority_rank = int(d.get("priority", 0))
	blend_time = clampf(float(d.get("blend", 0.22)), 0.0, 2.0)
	position = _vec(d.get("pos"), Vector3.ZERO)
	extent = _vec(d.get("extent"), extent).max(Vector3.ONE)

static func _vec(raw: Variant, fallback: Vector3) -> Vector3:
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return fallback

# Wire outline, only for the builder tab.
func set_outline(on: bool, selected: bool = false) -> void:
	if not on:
		if _outline != null:
			_outline.visible = false
		return
	if _outline == null:
		_outline = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		_outline.material_override = mat
		_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_outline)
	var col := Color(1.0, 0.85, 0.2) if selected else (Color(0.3, 0.9, 1.0) if view == View.FPP else Color(1.0, 0.45, 0.4))
	(_outline.material_override as StandardMaterial3D).albedo_color = col
	_outline.mesh = _wire_mesh()
	_outline.visible = true

func _wire_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	if shape_kind == Kind.SPHERE:
		for axis in range(3):
			for i in range(32):
				for step in [i, i + 1]:
					var a: float = TAU * float(step) / 32.0
					var p := Vector3(cos(a), sin(a), 0.0)
					if axis == 1:
						p = Vector3(cos(a), 0.0, sin(a))
					elif axis == 2:
						p = Vector3(0.0, cos(a), sin(a))
					v.append(p * extent.x)
	else:
		var box := AABB(-extent, extent * 2.0)
		for pair in [[0, 1], [0, 2], [0, 4], [1, 3], [1, 5], [2, 3], [2, 6], [3, 7], [4, 5], [4, 6], [5, 7], [6, 7]]:
			v.append(box.get_endpoint(pair[0]))
			v.append(box.get_endpoint(pair[1]))
	var data: Array = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, data)
	return mesh
