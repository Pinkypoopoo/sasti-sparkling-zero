extends Node

# Contact sheets of the hero and boss from every angle, one PNG per region.
# Needs a real GPU (the headless renderer draws nothing):
#   godot --path . --resolution 960x540 res://tools/lighting_turntable.tscn
# Output: user://turntable/. The saved profile is restored on exit.

const OUT_DIR: String = "user://turntable"
const TILE := Vector2i(240, 270)
const YAWS: int = 8
# Camera elevation seen from the subject: [label, degrees].
const ELEVATIONS: Array = [["LOW", -11.0], ["EYE", 8.0], ["TOP", 65.0]]
const DISTANCE: float = 4.2
const MIN_DISTANCE: float = 0.9
# Half the height of world the lens keeps in frame, whatever the distance.
const FRAME_HALF_HEIGHT: float = 1.35
const REGION_NAMES: Array[String] = ["ink_cathedral", "blame_megastructure", "gothic_eclipse"]

var scene_node: Node = null
var player: Node3D = null
var studio: Node = null
var combat: Node = null
var cam: Camera3D = null
var label: Label = null
var pulled_in: int = 0
var inside_geometry: int = 0
var _saved_profile := PackedByteArray()
var _had_profile: bool = false

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("TURNTABLE: needs a real renderer, run without --headless")
		get_tree().quit(1)
		return
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	add_child(scene_node)
	player = scene_node.get_node("Player")
	studio = scene_node.get_node("DevStudio")
	combat = scene_node.get_node("CombatManager")
	_run()

func _run() -> void:
	await _frames(20)
	player.data_store.tuning["trailer_minimal_hud"] = true
	cam = Camera3D.new()
	add_child(cam)
	var overlay := CanvasLayer.new()
	overlay.layer = 128
	add_child(overlay)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	overlay.add_child(label)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	for region in range(REGION_NAMES.size()):
		await _shoot_region(region)
	_restore_profile()
	print("TURNTABLE_DONE: %d shots pulled in past geometry, %d left inside geometry" % [pulled_in, inside_geometry])
	get_tree().quit(0 if inside_geometry == 0 else 1)

func _shoot_region(region: int) -> void:
	studio.process_mode = Node.PROCESS_MODE_INHERIT
	studio._apply_region(region)
	await _frames(20)
	# Freeze gameplay so poses and positions hold. The light rig runs ALWAYS.
	for node in [player, combat, studio]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	studio.visible = false
	var rival: Node3D = scene_node.find_child("BossVeilModel", true, false).get_parent()
	var columns: int = YAWS + 1
	var sheet := Image.create(columns * TILE.x, 2 * ELEVATIONS.size() * TILE.y, false, Image.FORMAT_RGB8)
	var subjects: Array = [["HERO", player, rival], ["BOSS", rival, player]]
	for s_idx in range(subjects.size()):
		var subject: Node3D = subjects[s_idx][1]
		var other: Node3D = subjects[s_idx][2]
		var home: Vector3 = subject.global_position
		var other_home: Vector3 = other.global_position
		# One fighter at a time, dead centre of the duel ring.
		subject.global_position = Vector3(0.0, home.y, 0.0)
		other.global_position = Vector3(0.0, -200.0, 0.0)
		other.visible = false
		subject.visible = true
		await _frames(4)
		for e_idx in range(ELEVATIONS.size()):
			for column in range(columns):
				var backlit: bool = column == YAWS
				var yaw: float = TAU * float(column) / float(YAWS)
				if backlit:
					# Camera on the far side of the subject from the sun.
					var sun := scene_node.get_node("DirectionalLight3D") as DirectionalLight3D
					var to_sun: Vector3 = sun.global_basis.z
					yaw = atan2(-to_sun.x, -to_sun.z)
				_place_camera(subject, rival, yaw, deg_to_rad(float(ELEVATIONS[e_idx][1])))
				label.text = "%s %s %s" % [subjects[s_idx][0], ELEVATIONS[e_idx][0], "BACKLIT" if backlit else "%d" % int(round(rad_to_deg(yaw)))]
				# Snap the key to this camera instead of waiting for its smoothing.
				player.light_rig._primed = false
				player.light_rig.tick(1.0)
				var tile := await _grab()
				var at := Vector2i(column * TILE.x, (s_idx * ELEVATIONS.size() + e_idx) * TILE.y)
				sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, TILE), at)
		subject.global_position = home
		other.global_position = other_home
		other.visible = true
	var path := "%s/region_%d_%s.png" % [OUT_DIR, region, REGION_NAMES[region]]
	sheet.save_png(path)
	print("TURNTABLE_SHEET: " + ProjectSettings.globalize_path(path))
	player.process_mode = Node.PROCESS_MODE_INHERIT
	combat.process_mode = Node.PROCESS_MODE_INHERIT

func _place_camera(subject: Node3D, rival: Node3D, yaw: float, elevation: float) -> void:
	var focus: Vector3 = _body_centre(subject)
	var dir := Vector3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation))
	var distance: float = _clear_distance(focus, dir, [player, rival])
	if distance < DISTANCE - 0.01:
		pulled_in += 1
	cam.global_position = focus + dir * distance
	cam.look_at(focus)
	cam.fov = rad_to_deg(2.0 * atan(FRAME_HALF_HEIGHT / distance))
	cam.make_current()
	for box in _blocking_boxes(focus, [player, rival]):
		if (box as AABB).has_point(cam.global_position):
			inside_geometry += 1
			break

# Middle of the fighter as drawn; the node origin sits at a different height on
# the hero and the boss.
func _body_centre(subject: Node3D) -> Vector3:
	var bounds := AABB()
	var found := false
	for node in subject.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or not (str(mi.name) == "Body" or str(mi.name).begins_with("Slot_")):
			continue
		var box: AABB = mi.global_transform * mi.get_aabb()
		bounds = bounds.merge(box) if found else box
		found = true
	return bounds.get_center() if found else subject.global_position

# World bounds of every visible prop that is not a fighter and does not already
# surround the subject (sky shells, flat water, ground).
func _blocking_boxes(focus: Vector3, fighters: Array) -> Array:
	var boxes: Array = []
	for node in scene_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if fighters.any(func(f: Node) -> bool: return f.is_ancestor_of(mi)):
			continue
		var box: AABB = mi.global_transform * mi.get_aabb()
		if not box.has_point(focus):
			boxes.append(box)
	return boxes

# How far the lens can sit along dir before something solid is in the way. Both a
# physics ray and mesh bounds, because most scenery has no collider.
func _clear_distance(focus: Vector3, dir: Vector3, fighters: Array) -> float:
	var far_end: Vector3 = focus + dir * (DISTANCE + 0.3)
	var nearest: float = DISTANCE + 0.3
	var query := PhysicsRayQueryParameters3D.create(focus, far_end)
	var excluded: Array[RID] = []
	for fighter in fighters:
		if fighter is CollisionObject3D:
			excluded.append((fighter as CollisionObject3D).get_rid())
	query.exclude = excluded
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		nearest = minf(nearest, focus.distance_to(hit["position"]))
	for box in _blocking_boxes(focus, fighters):
		var point: Variant = (box as AABB).intersects_segment(focus, far_end)
		if point != null:
			nearest = minf(nearest, focus.distance_to(point))
	return clampf(nearest - 0.3, MIN_DISTANCE, DISTANCE)

func _grab() -> Image:
	label.position = Vector2((get_viewport().get_visible_rect().size.x - get_viewport().get_visible_rect().size.y * float(TILE.x) / float(TILE.y)) * 0.5 + 10.0, 8.0)
	await _frames(2)
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var width: int = int(img.get_height() * float(TILE.x) / float(TILE.y))
	var crop: Image = img.get_region(Rect2i(int((img.get_width() - width) / 2.0), 0, width, img.get_height()))
	crop.resize(TILE.x, TILE.y)
	return crop

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame

func _restore_profile() -> void:
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_saved_profile)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
