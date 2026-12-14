extends SceneTree

# Block A gate. In every region the player walks, sprints and dashes in 8
# directions; nothing may move them except their own input, and the visible wall
# must be what stops them.
#   godot --headless --fixed-fps 60 --path . -s res://arena_test.gd

const ArenaBounds := preload("res://arena_bounds.gd")
const CameraZones := preload("res://camera_zones.gd")
const CameraZone := preload("res://camera_zone.gd")
# Fastest legitimate step in one physics tick (superdash), with head room.
const MAX_STEP_M: float = 1.6
const WALK_TICKS: int = 600

var scene_node: Node = null
var player: CharacterBody3D = null
var studio: Control = null
var combat: Node = null
var failures: Array[String] = []
var _profile := PackedByteArray()
var _had_profile: bool = false

func _initialize() -> void:
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func ticks(n: int) -> void:
	for i in range(n):
		await physics_frame

func _flat(p: Vector3) -> float:
	return Vector2(p.x, p.z).length()

func _release() -> void:
	for a in ["move_left", "move_right", "move_forward", "move_back", "dash"]:
		Input.action_release(a)

func _main() -> void:
	await ticks(30)
	player = scene_node.get_node("Player")
	studio = scene_node.get_node("DevStudio")
	combat = scene_node.get_node("CombatManager")
	combat.ai_mode = combat.AIMode.STATIC_BAG
	# Worst case for getting over the wall: the extra air step is on.
	player.data_store.tuning["ab_jump_air_step"] = true
	for region in range(3):
		studio.travel_to_region(region)
		await ticks(5)
		await _check_walls(region)
		await _check_walk(region)
	await _check_rival_leash()
	await _check_zones()
	_release()
	if _had_profile:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	if failures.is_empty():
		print("ARENA_TEST_PASS")
		quit(0)
	else:
		print("ARENA_TEST_FAIL: " + ", ".join(failures))
		quit(1)

func _check_walls(region: int) -> void:
	var bounds: Node3D = studio.arena_bounds
	check(bounds.region == region and is_equal_approx(bounds.radius, 92.0), "region %d builds its wall at 92 m" % region)
	check(bounds.pieces.size() >= ArenaBounds.SEGMENTS and bounds.body.get_child_count() == ArenaBounds.SEGMENTS, "region %d wall is visible and solid all round" % region)
	var space := player.get_world_3d().direct_space_state
	var holes: int = 0
	for i in range(360):
		var a: float = deg_to_rad(float(i))
		var from := Vector3(sin(a) * 80.0, 23.0, cos(a) * 80.0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(sin(a), 0.0, cos(a)) * 30.0)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not (hit["collider"] as Node).is_in_group(ArenaBounds.GROUP):
			holes += 1
	check(holes == 0, "region %d wall has no gap in 360 rays (%d holes)" % [region, holes])

func _check_walk(region: int) -> void:
	var actions: Array = [["move_forward"], ["move_forward", "move_right"], ["move_right"], ["move_back", "move_right"],
		["move_back"], ["move_back", "move_left"], ["move_left"], ["move_forward", "move_left"]]
	for mode in ["walk", "sprint", "dash", "jump"]:
		var worst_step: float = 0.0
		var farthest: float = 0.0
		var shortest: float = INF
		var highest: float = 0.0
		for dir_actions in actions:
			combat.reset_duel()
			if player.is_locked_on:
				player.toggle_lock_on()
			player.global_position = Vector3(0.0, 1.0, 0.0)
			player.velocity = Vector3.ZERO
			player.cam_rot_y = 0.0
			await ticks(2)
			for a in dir_actions:
				Input.action_press(a)
			if mode == "sprint" or mode == "jump":
				Input.action_press("dash")
			var last: Vector3 = player.global_position
			for t in range(WALK_TICKS):
				if mode == "dash" and t % 45 == 0:
					var v: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
					var cam: Basis = player.camera.global_transform.basis
					var dir: Vector3 = cam.x * v.x - cam.z * -v.y
					player.trigger_dash(Vector3(dir.x, 0.0, dir.z))
				if mode == "jump" and t % 22 == 0:
					player.request_jump()
				await physics_frame
				highest = maxf(highest, player.global_position.y)
				var now: Vector3 = player.global_position
				worst_step = maxf(worst_step, Vector2(now.x - last.x, now.z - last.z).length())
				farthest = maxf(farthest, _flat(now))
				last = now
			shortest = minf(shortest, _flat(player.global_position))
			_release()
		check(worst_step <= MAX_STEP_M, "region %d %s: no jump in position (worst step %.2f m)" % [region, mode, worst_step])
		check(farthest <= 92.5, "region %d %s: the wall holds (farthest %.1f m)" % [region, mode, farthest])
		check(highest < ArenaBounds.WALL_HEIGHT, "region %d %s: nobody climbs over the wall (highest %.1f m)" % [region, mode, highest])
		print("       region %d %s: nearest finishing distance %.1f m" % [region, mode, shortest])
		# Props may stop one heading; ten seconds must still leave the old 46 m disc.
		check(farthest > 60.0, "region %d %s: the player gets well past the old 46 m limit" % [region, mode])

func _check_rival_leash() -> void:
	combat.reset_duel()
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	var rival: Node3D = combat.primary_rival()
	rival.global_position = Vector3(70.0, 1.0, 0.0)
	player.global_position = Vector3(80.0, 1.0, 0.0)
	var start: float = _flat(rival.global_position)
	await ticks(120)
	check(_flat(rival.global_position) < start - 10.0, "a rival past the leash radius walks back toward the ring (%.1f m -> %.1f m)" % [start, _flat(rival.global_position)])

func _frames(seconds: float) -> void:
	for i in range(int(ceil(seconds * 60.0))):
		await process_frame

func _check_zones() -> void:
	studio.travel_to_region(0)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.reset_duel()
	var store: Node3D = studio.camera_zones
	store.save_path = "user://camera_zones_test.json"
	DirAccess.remove_absolute(store.save_path)
	store.load_region(0)
	player.set_view_lock(0)
	player.global_position = Vector3(0.0, 1.0, 30.0)
	await _frames(0.5)
	check(store.zones.is_empty() and not player.fpp_view_active, "no zones means third person")

	var zone: CameraZone = store.add_zone(CameraZone.Kind.SPHERE, Vector3(0.0, 1.0, 30.0), 8.0, 0.22)
	await _frames(0.5)
	check(player.fpp_view_active and is_equal_approx(player.fpp_blend, 1.0), "standing inside an FPP zone is first person")
	check(player.blink_duration > 0.0 and player.blink_closure() >= 0.0, "the switch runs a blink")
	if not player.is_locked_on:
		player.toggle_lock_on()
	var rival: Node3D = combat.primary_rival()
	zone.extent = Vector3.ONE * 30.0
	var held: bool = true
	var farthest: float = 0.0
	for i in range(600):
		rival.global_position = player.global_position + Vector3(0.0, 0.0, -3.0)
		if i % 20 == 0:
			combat.trigger_tap_attack()
		if i % 90 == 0:
			player.cam_shake_trauma = 1.0
			player.trigger_dash(Vector3(1.0 if i % 180 == 0 else -1.0, 0.0, 0.0))
		if i % 150 == 0:
			player.global_position = Vector3(0.0, 1.0, 30.0)
		await process_frame
		held = held and player.fpp_view_active
		farthest = maxf(farthest, player.global_position.distance_to(zone.position))
	check(held, "10 s of lock-on, attack and dash spam never leaves first person (at most %.1f m from the zone centre)" % farthest)
	zone.extent = Vector3.ONE * 8.0
	# The spam leaves the hero wherever the last dash ended; stand in the zone again.
	player.global_position = zone.position
	player.velocity = Vector3.ZERO
	await _frames(0.5)
	check(not player.camera.get_cull_mask_value(2), "first person culls the head and mask")
	check(not player.camera.get_cull_mask_value(3), "the torso is out of the lens by default")
	player.data_store.tuning["fpp_show_torso"] = true
	await _frames(0.1)
	check(player.camera.get_cull_mask_value(3) and not player.camera.get_cull_mask_value(2), "Tab 8 fpp_show_torso brings the torso back, still no head")
	player.data_store.tuning["fpp_show_torso"] = false

	# Pause keeps the view exactly.
	studio.fp_mod.call("toggle_p5_pause")
	await _frames(0.4)
	studio.fp_mod.call("toggle_p5_pause")
	await _frames(0.05)
	check(player.fpp_view_active and is_equal_approx(player.fpp_blend, 1.0), "pause restores first person with no re-blend")

	player.global_position = Vector3(0.0, 1.0, 50.0)
	await _frames(zone.blend_time + 0.05)
	check(not player.fpp_view_active and is_equal_approx(player.fpp_blend, 0.0), "leaving the zone is third person within the blend time")

	# Priority, lock, persistence.
	var box: CameraZone = store.add_zone(CameraZone.Kind.BOX, Vector3(0.0, 1.0, 30.0), 6.0, 0.1)
	box.view = CameraZone.View.TPP
	box.priority_rank = 5
	store.changed()
	player.global_position = Vector3(0.0, 1.0, 30.0)
	await _frames(0.5)
	check(not player.fpp_view_active, "the higher-priority zone wins where two overlap")
	player.set_view_lock(2)
	await _frames(0.5)
	check(player.fpp_view_active, "the button lock outranks zones")
	player.set_view_lock(0)

	var before: Array = [zone.to_dict(), box.to_dict()]
	studio.travel_to_region(1)
	check(store.zones.is_empty(), "zones belong to their region")
	studio.travel_to_region(0)
	var after: Array = []
	for z in store.zones:
		after.append(z.to_dict())
	check(JSON.stringify(after) == JSON.stringify(before), "zones round-trip through JSON")
	DirAccess.remove_absolute(store.save_path)
	store.save_path = CameraZones.SAVE_PATH
	store.load_region(0)

func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	if n != null:
		for c in n.get_children():
			out.append_array(_meshes(c))
	return out
