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
	# The gate runs it in parts side by side (`-- walls0`, `walls1`, `walls2` = one arena each, `-- views`); without a word it does everything.
	var words: PackedStringArray = OS.get_cmdline_user_args()
	if not words.has("views"):
		for region in range(3):
			if not words.is_empty() and not words.has("walls%d" % region):
				continue
			studio.travel_to_region(region)
			await ticks(5)
			_check_walls(region)
			await _check_walk(region)
	else: # the views are looked at in the last arena, as after the walk
		studio.travel_to_region(2)
		await ticks(5)
	if words.is_empty() or words.has("views"):
		await _check_rival_leash()
		await _check_zones()
		await _check_proximity()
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
	combat.primary_rival().global_position = Vector3(30.0, 1.0, 30.0)
	await _frames(0.5)
	check(store.zones.is_empty() and not player.fpp_view_active, "no zones and a distant rival means third person")

	var zone: CameraZone = store.add_zone(CameraZone.Kind.SPHERE, Vector3(0.0, 1.0, 30.0), 8.0, 0.22)
	await _frames(0.5)
	check(player.fpp_view_active and is_equal_approx(player.fpp_blend, 1.0), "standing inside an FPP zone is first person")
	check(player.whip_duration > 0.0 and player.whip_amount() >= 0.0 and absf(player.whip_duration - 0.267) < 0.01, "the switch runs the FOV kick, 6 frames out and 10 frames back (no blink)")
	combat.left_weave_touch_id = 7
	check(player.view_action_now(), "a WEAVE charge (left thumb down) holds the view")
	combat.left_weave_touch_id = -1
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
	if player.active_model_path == player.HERO_MODEL_PATH:
		var body: Node = player.custom_model_root.find_child("Body", true, false)
		check(body != null and body.has_meta("torso_flagged"), "the hero's Body torso vertices carry the near-cut torso flag")
	# X2 item 3: no skinned vertex strays far from its dominant bone in FPP, and the smear is short there.
	if player.active_model_path == player.HERO_MODEL_PATH:
		var fx: Node = player.punch_fx
		check(fx != null and is_equal_approx(fx.smear_len_now(), minf(player.data_store.tuning_get("punch_smear_len", 0.8), player.data_store.tuning_get("fpp_smear_len", 0.12))), "the first-person punch smear is clamped (fpp_smear_len)")
		fx.call("_set_smear", Vector3(0.0, 0.0, -1.0) * fx.smear_len_now())
		await _frames(0.2)
		var worst: float = _worst_vertex_from_bone(player.custom_model_root)
		fx.call("_set_smear", Vector3.ZERO)
		check(worst >= 0.0 and worst < 3.0, "no skinned vertex is more than 3 m from its dominant bone in FPP (worst %.2f m)" % worst)
	# Q1: the awakening shells wrap the camera; first person must not see them (flat yellow screen).
	var pvp: Node = studio.fp_mod
	if pvp.is_flame_awakened:
		pvp.toggle_flame_awakening()
	pvp.toggle_flame_awakening()
	# Hold the burst at its largest so a slow frame cannot decide the result.
	pvp.dome_timer = 30.0
	pvp.dome_outer.scale = Vector3.ONE * 2.0
	pvp.dome_outer.global_position = player.camera.global_position - Vector3(0.0, 0.9, 0.0)
	await _frames(0.15)
	var shell: MeshInstance3D = pvp.dome_outer
	# Pin everything again with no await before the two reads: the awakening script moves and scales the
	# shells every frame, and a frame between the pin and the read is what made this check flaky.
	shell.visible = true
	shell.scale = Vector3.ONE * 2.0
	shell.global_position = player.camera.global_position - Vector3(0.0, 0.9, 0.0)
	pvp.flame_aura_mesh.visible = true
	pvp.flame_aura_mesh.global_position = player.camera.global_position - Vector3(0.0, 1.2, 0.0)
	var offenders_before: Array[String] = player.vfx_near_plane_offenders().filter(func(o: String) -> bool: return o.begins_with("Flame"))
	var shells_off: bool = offenders_before.is_empty()
	shell.layers = 1
	pvp.flame_aura_mesh.layers = 1
	var shells_on: Array[String] = player.vfx_near_plane_offenders().filter(func(o: String) -> bool: return o.begins_with("Flame"))
	print("  note  with the shells on layer 1 the assert names: ", shells_on, " | before: ", offenders_before)
	check(shells_off and not shells_on.is_empty(), "awakening dome and flame are out of the first-person lens, and the near-plane assert catches them when they are not (before %s, on %s, fpp %s blend %.2f mask %d)" % [offenders_before, shells_on, player.fpp_view_active, player.fpp_blend, player.camera.cull_mask])
	# A debris chunk on the lens is dropped, not drawn (the stray prism that made the check above flaky).
	var chunk: MeshInstance3D = player.dash_vfx.debris_pool[0]["mesh"]
	chunk.visible = true
	chunk.global_position = player.camera.global_position + Vector3(0.0, 0.0, -0.3)
	var dropped_before: int = player.dash_vfx.lens_dropped
	await _frames(0.1)
	check(not chunk.visible and player.dash_vfx.lens_dropped > dropped_before, "a stone chunk within fx_lens_clear_m of the lens is dropped, not drawn")
	shell.layers = pvp.FPP_CULLED_LAYER
	pvp.flame_aura_mesh.layers = pvp.FPP_CULLED_LAYER
	pvp.toggle_flame_awakening()
	pvp.dome_timer = 0.0
	pvp.dome_outer.visible = false
	pvp.dome_inner.visible = false
	pvp.shock_ring.visible = false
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

	# X2 item 4: the lens never sits inside a pillar, even when the body ends up embedded in it.
	var pil_pos := Vector3(60.0, 0.0, 60.0)
	player.dash_vfx.spawn_arena_block("GOTHIC_PILLAR", pil_pos, 0.0, true)
	await _frames(0.2)
	var saved_mask: int = player.collision_mask
	player.collision_mask = 0 # a dash / vanish can leave the body embedded; the body must not be pushed out for us
	var inside_everywhere: bool = true
	var worst_view: String = ""
	for view_lock in [2, 1]:
		player.set_view_lock(view_lock)
		for offs in [Vector3(1.7, 1.0, 0.0), Vector3(0.6, 1.0, 0.0), Vector3(0.0, 1.0, 0.5)]:
			for yaw in [0.0, 90.0, 180.0, 270.0]:
				player.global_position = pil_pos + offs
				player.velocity = Vector3.ZERO
				player.cam_rot_y = yaw
				# With its collision off the body would also fall through the floor and take the lens with it: held at its height.
				for hold in range(5):
					await _frames(0.05)
					player.global_position = pil_pos + offs
					player.velocity = Vector3.ZERO
				await process_frame
				var pq := PhysicsPointQueryParameters3D.new()
				pq.position = player.camera.global_position
				pq.exclude = [player.get_rid()]
				if not player.get_world_3d().direct_space_state.intersect_point(pq).is_empty():
					inside_everywhere = false
					worst_view = "view %d offset %s yaw %.0f cam %s" % [view_lock, offs, yaw, player.camera.global_position]
	player.collision_mask = saved_mask
	check(inside_everywhere, "the camera is never inside a pillar, first or third person, even with the body embedded (%s)" % worst_view)
	check(player.cam_clear_pushes > 0, "the clearance moved the camera at least once in that sweep")
	player.dash_vfx.remove_nearest_block(pil_pos, 4.5)
	player.set_view_lock(0)

	# X2 item 5: while LOCK is on in first person the rival stays inside the central 60% of the screen.
	player.global_position = Vector3(0.0, 1.0, 30.0)
	player.velocity = Vector3.ZERO
	player.set_view_lock(2)
	await _frames(0.4)
	if not player.is_locked_on:
		player.toggle_lock_on()
	# A plain marker stands in for the rival: the real dummy has its own physics and would add noise.
	var lock_rival := Node3D.new()
	player.get_parent().add_child(lock_rival)
	var real_target: Node3D = player.lock_target
	player.lock_target = lock_rival
	var lock_view: Vector2 = get_root().get_visible_rect().size
	var lock_worst: float = 0.0
	var lock_misses: int = 0
	var lock_samples: int = 0
	var lock_where: String = ""
	var rival_spots: Array[Vector3] = [Vector3(0, 0, -1.2), Vector3(0, 0, -3.0), Vector3(4.0, 0, -1.0), Vector3(-5.0, 0, 2.0), Vector3(0, 2.0, -1.5), Vector3(0, 0, 7.0)]
	for spot in rival_spots:
		for step in range(30):
			# the rival circles / jumps quickly, as in a melee
			lock_rival.global_position = player.global_position + spot.rotated(Vector3.UP, float(step) * 0.35)
			await _frames(0.03)
		var rest_spot: Vector3 = player.global_position + spot.rotated(Vector3.UP, 29.0 * 0.35)
		for step in range(8):
			for hold in range(3):
				lock_rival.global_position = rest_spot
				await _frames(0.016)
			var cam: Camera3D = player.camera
			var chest: Vector3 = lock_rival.global_position + Vector3(0.0, 1.0, 0.0)
			if cam.is_position_behind(chest):
				lock_misses += 1
				lock_where = "behind the lens at spot %s" % spot
				continue
			var sp: Vector2 = cam.unproject_position(chest) / lock_view
			var off: float = maxf(absf(sp.x - 0.5), absf(sp.y - 0.5))
			lock_samples += 1
			if off > 0.3:
				lock_misses += 1
				lock_where = "spot %s at (%.2f, %.2f)" % [spot, sp.x, sp.y]
			lock_worst = maxf(lock_worst, off)
	check(studio.compute_rival_offscreen_dir() == 0, "no off-screen rival arrow while locked on in first person")
	player.lock_target = real_target
	lock_rival.queue_free()
	check(lock_samples > 0 and lock_misses == 0, "first-person lock keeps the rival in the central 60%% of the screen (%d misses of %d, worst offset %.2f; %s)" % [lock_misses, lock_samples, lock_worst, lock_where])
	player.set_view_lock(0)
	if player.is_locked_on:
		player.toggle_lock_on()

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

const HERE := Vector3(0.0, 1.0, 30.0)

# Holds the rival `dist` metres east of the player (and `up` above) for a while;
# returns how many times the view switched.
func _hold_rival(rival: Node3D, dist: float, seconds: float, up: float = 0.0) -> int:
	var switches: int = 0
	var was: bool = player.fpp_view_active
	for i in range(int(ceil(seconds * 60.0))):
		rival.global_position = player.global_position + Vector3(dist, up, 0.0)
		await process_frame
		if player.fpp_view_active != was:
			was = player.fpp_view_active
			switches += 1
	return switches

# Walks the rival between two distances at `speed`; returns the distance at which
# the view switched and how long the blend then took.
func _walk_rival(rival: Node3D, from: float, to: float, speed: float) -> Array:
	var was: bool = player.fpp_view_active
	var flipped_at: float = -1.0
	var blend_frames: int = -1
	var since: int = 0
	var dist: float = from
	while not is_equal_approx(dist, to) or since < 30:
		dist = move_toward(dist, to, speed / 60.0)
		rival.global_position = player.global_position + Vector3(dist, 0.0, 0.0)
		await process_frame
		if flipped_at < 0.0 and player.fpp_view_active != was:
			flipped_at = player.view_rival_dist
		if flipped_at >= 0.0 and blend_frames < 0 and is_equal_approx(player.fpp_blend, 1.0 if player.fpp_view_active else 0.0):
			blend_frames = since
		if is_equal_approx(dist, to) or flipped_at >= 0.0:
			since += 1
	return [flipped_at, blend_frames / 60.0]

func _check_proximity() -> void:
	studio.travel_to_region(0)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.reset_duel()
	var store: Node3D = studio.camera_zones
	store.save_path = "user://camera_zones_test.json"
	DirAccess.remove_absolute(store.save_path)
	store.load_region(0)
	player.data_store.tuning["auto_lock_on"] = false
	combat.auto_lock_enabled = false
	if player.is_locked_on:
		player.toggle_lock_on()
	player.set_view_lock(0)
	player.global_position = HERE
	player.velocity = Vector3.ZERO
	var rival: Node3D = combat.primary_rival()
	await _hold_rival(rival, 10.0, 1.5)
	check(not player.fpp_view_active, "prox: a rival 10 m away is third person")

	# 1. Walk in, walk out. Looking away as they arrive.
	player.cam_rot_y = 90.0
	var walked: Array = await _walk_rival(rival, 10.0, 3.0, 4.0)
	check(player.fpp_view_active and walked[0] > 3.2 and walked[0] <= 3.5 and walked[1] >= 0.0 and walked[1] <= player.view_blend_time + 0.05,
		"prox 1: first person at the enter radius (%.2f m), blended in %.2f s" % [walked[0], walked[1]])
	check(not player.camera.is_position_behind(rival.global_position), "prox: without lock-on, entry turns the view to the rival")
	await _hold_rival(rival, 3.0, 1.0)
	walked = await _walk_rival(rival, 3.0, 8.0, 4.0)
	check(not player.fpp_view_active and walked[0] >= 6.5 and walked[0] <= 8.0, "prox 1: third person past the leave radius (%.2f m)" % walked[0])

	# 2. Hover in the band, from both sides.
	var switches: int = 0
	for start_dist in [8.0, 3.0]:
		await _hold_rival(rival, start_dist, 1.5)
		var was: bool = player.fpp_view_active
		for i in range(600):
			rival.global_position = player.global_position + Vector3(5.0 + 0.5 * sin(i * 0.21), 0.0, 0.0)
			await process_frame
			if player.fpp_view_active != was:
				was = player.fpp_view_active
				switches += 1
	check(switches == 0, "prox 2: a rival wavering at 4.5-5.5 m switches nothing in 10 s either way (%d)" % switches)

	# 2b. The footage pattern: a rival oscillating 3-7 m, straight across both circles.
	# Over 30 s the camera may switch at most twice (the old defaults flipped ~every second).
	await _hold_rival(rival, 7.0, 3.0)
	var wob: int = 0
	var seen: bool = player.fpp_view_active
	for i in range(1800):
		rival.global_position = player.global_position + Vector3(5.0 + 2.0 * sin(i / 60.0 * TAU / 3.0), 0.0, 0.0)
		await process_frame
		if player.fpp_view_active != seen:
			seen = player.fpp_view_active
			wob += 1
	check(wob <= 2, "prox 2b: a rival oscillating 3-7 m for 30 s switches the view at most twice (%d)" % wob)
	# Same pattern while locked on: the dwell and the hold keep it at most twice too.
	player.data_store.tuning["auto_lock_on"] = true
	combat.auto_lock_enabled = true
	if not player.is_locked_on:
		player.toggle_lock_on()
	var wob_lock: int = 0
	seen = player.fpp_view_active
	for i in range(1800):
		rival.global_position = player.global_position + Vector3(5.0 + 2.0 * sin(i / 60.0 * TAU / 1.5), 0.0, 0.0)
		await process_frame
		if player.fpp_view_active != seen:
			seen = player.fpp_view_active
			wob_lock += 1
	check(wob_lock <= 2, "prox 2b: the same pattern while locked on switches at most twice (%d)" % wob_lock)
	# Never under an attack: a swing in progress holds the view even with the rival inside.
	if player.is_locked_on:
		player.toggle_lock_on()
	player.data_store.tuning["auto_lock_on"] = false
	combat.auto_lock_enabled = false
	await _hold_rival(rival, 8.0, 3.0)
	player.swing_anim_timer = 0.5
	var before_swing: bool = player.fpp_view_active
	rival.global_position = player.global_position + Vector3(2.0, 0.0, 0.0)
	await _frames(0.3)
	check(player.fpp_view_active == before_swing, "prox 2b: no switch while a swing is in progress")
	await _frames(2.5)
	check(player.fpp_view_active, "prox 2b: it switches once the swing, the hold and the calm have passed")

	# 3. Launched overhead.
	await _hold_rival(rival, 8.0, 1.5)
	switches = await _hold_rival(rival, 1.0, 2.0, 6.0)
	check(switches == 0 and not player.fpp_view_active, "prox 3: a rival 6 m overhead stays third person")

	# 4. A third-person zone beats proximity.
	await _hold_rival(rival, 8.0, 1.0)
	var zone: CameraZone = store.add_zone(CameraZone.Kind.SPHERE, HERE, 8.0, 0.2)
	zone.view = CameraZone.View.TPP
	store.changed()
	switches = await _hold_rival(rival, 2.0, 2.0)
	check(switches == 0 and not player.fpp_view_active, "prox 4: inside a TPP zone a rival at 2 m stays third person")
	store.remove_current()

	# 5. The button lock beats proximity; long-press hands it back.
	player.set_view_lock(2)
	await _hold_rival(rival, 20.0, 1.5)
	check(player.fpp_view_active, "prox 5: locked first person holds with the rival 20 m out")
	studio._view_btn_down_ms = Time.get_ticks_msec() - 2000
	await _hold_rival(rival, 20.0, 1.5)
	check(player.view_lock() == 0 and not player.fpp_view_active, "prox 5: a long press returns to AUTO")

	# 6. The ring.
	var ring: Node3D = player.fpp_ring
	await _hold_rival(rival, 8.0, 0.3)
	var cold: float = float(ring.material.get_shader_parameter("hot"))
	await _hold_rival(rival, 2.0, 0.3)
	var warm: float = float(ring.material.get_shader_parameter("hot"))
	check(ring.visible and ring.mesh_node.mesh != null and ring.mesh_node.mesh.get_surface_count() == 1 and cold == 0.0 and warm == 1.0,
		"prox 6: one ring mesh that turns crimson when the rival is inside")
	player.global_position = HERE + Vector3(6.0, 0.0, -4.0)
	await _frames(0.3)
	check(_flat(ring.global_position - player.global_position) < 0.2 and ring.global_position.y < 0.2, "prox 6: the ring follows the player on the floor")

	# Attacks and dashes hold the view; so does the minimum time between switches.
	player.global_position = HERE
	await _hold_rival(rival, 8.0, 3.2)
	var held: bool = true
	for i in range(90):
		player.swing_anim_timer = 0.2
		rival.global_position = player.global_position + Vector3(2.0, 0.0, 0.0)
		await process_frame
		held = held and not player.fpp_view_active
	player.swing_anim_timer = 0.0
	await _hold_rival(rival, 2.0, 2.6)
	check(held and player.fpp_view_active, "prox: no switch mid-swing, then the rule applies")
	switches = await _hold_rival(rival, 8.0, 0.4)
	check(switches == 0, "prox: a switch is held for the minimum time")
	await _hold_rival(rival, 8.0, 3.2)
	await _hold_rival(rival, 2.0, 3.2)
	combat.target_stats[rival]["ai_state"] = combat.AIState.DEAD
	await _hold_rival(rival, 2.0, 3.2)
	check(not player.fpp_view_active, "prox: a fallen rival gives third person back")

	combat.reset_duel()
	combat.auto_lock_enabled = true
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

# CPU skin every vertex of every skinned mesh under `root` and return the largest distance between a
# vertex and its dominant bone (-1 when nothing could be measured). Positions are in world space.
func _worst_vertex_from_bone(model: Node) -> float:
	var worst: float = -1.0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var skel: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if skel == null:
			skel = player.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel == null:
			continue
		for surf in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(surf)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			if bones.is_empty() or weights.is_empty():
				continue
			var per: int = int(float(bones.size()) / float(verts.size()))
			for i in range(verts.size()):
				var skinned := Vector3.ZERO
				var wsum: float = 0.0
				var top_w: float = -1.0
				var top_bone: int = -1
				for k in range(per):
					var w: float = weights[i * per + k]
					if w <= 0.0:
						continue
					var bind_i: int = bones[i * per + k]
					var bone: int = mi.skin.get_bind_bone(bind_i) if mi.skin.get_bind_bone(bind_i) >= 0 else skel.find_bone(mi.skin.get_bind_name(bind_i))
					if bone < 0:
						continue
					var xf: Transform3D = skel.global_transform * skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind_i)
					skinned += (xf * verts[i]) * w
					wsum += w
					if w > top_w:
						top_w = w
						top_bone = bone
				if wsum <= 0.0 or top_bone < 0:
					continue
				skinned /= wsum
				var bone_pos: Vector3 = skel.global_transform * skel.get_bone_global_pose(top_bone).origin
				worst = maxf(worst, skinned.distance_to(bone_pos))
	return worst
