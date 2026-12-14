extends Node3D

# The camera zones of the current region, edited in Tab 6 and saved per region.

const CameraZone := preload("res://camera_zone.gd")
const SAVE_PATH: String = "user://camera_zones.json"

var save_path: String = SAVE_PATH
var region: int = 0
var selected: int = -1
var zones: Array[CameraZone] = []
var outlines_on: bool = false

func load_region(idx: int) -> void:
	region = idx
	_clear()
	var list: Variant = _read_doc().get("regions", {}).get(str(region), [])
	if list is Array:
		for d in list:
			if d is Dictionary:
				_spawn().from_dict(d)
	selected = 0 if not zones.is_empty() else -1
	_refresh_outlines()

func save() -> void:
	var doc: Dictionary = _read_doc()
	var list: Array = []
	for z in zones:
		list.append(z.to_dict())
	doc["regions"][str(region)] = list
	doc["version"] = 1
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(doc, "\t"))
		f.close()

func _read_doc() -> Dictionary:
	var doc: Variant = null
	if FileAccess.file_exists(save_path):
		doc = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not (doc is Dictionary) or not (doc.get("regions") is Dictionary):
		return {"regions": {}}
	return doc

func _spawn() -> CameraZone:
	var z := CameraZone.new()
	add_child(z)
	zones.append(z)
	return z

func _clear() -> void:
	for z in zones:
		remove_child(z)
		z.free()
	zones.clear()
	selected = -1

func add_zone(kind: CameraZone.Kind, at: Vector3, size: float, blend: float) -> CameraZone:
	var z := _spawn()
	z.shape_kind = kind
	z.position = at
	z.extent = Vector3(size, size if kind == CameraZone.Kind.SPHERE else size * 0.5, size)
	z.blend_time = blend
	selected = zones.size() - 1
	changed()
	return z

func current() -> CameraZone:
	return zones[selected] if selected >= 0 and selected < zones.size() else null

func select_next(step: int = 1) -> void:
	if not zones.is_empty():
		selected = posmod(selected + step, zones.size())
	_refresh_outlines()

func remove_current() -> void:
	var z := current()
	if z == null:
		return
	zones.remove_at(selected)
	remove_child(z)
	z.free()
	selected = mini(selected, zones.size() - 1)
	changed()

# Call after editing a zone.
func changed() -> void:
	_refresh_outlines()
	save()

# Highest priority wins; among equals the newest. `held` gets `margin` of slack
# so standing on an edge does not flicker.
func zone_at(point: Vector3, held: CameraZone = null, margin: float = 0.0) -> CameraZone:
	var best: CameraZone = null
	for z in zones:
		if z.contains(point, margin if z == held else 0.0) and (best == null or z.priority_rank >= best.priority_rank):
			best = z
	return best

func set_outlines(on: bool) -> void:
	if on == outlines_on:
		return
	outlines_on = on
	_refresh_outlines()

func _refresh_outlines() -> void:
	for i in range(zones.size()):
		zones[i].set_outline(outlines_on, i == selected)
