extends SceneTree

# Gate [41]: running on walls, played in every arena. Walls and pillars are looked for from many places; he runs and jumps at each of them from four
# angles, keeps the stick where it was, and jumps off. -- film (with --write-movie): a few runs with the rival locked; -- old: the first version, only the numbers; -- list: every single run.
const Touch := preload("res://body_touch.gd")

class Last extends Node: # ticks after everybody else
	signal done
	func _init() -> void:
		process_priority = 4000
	func _process(_dt: float) -> void:
		done.emit()

var _last := Last.new()
var fails: int = 0
var studio: Control = null
var player: PlayerController = null
var combat: Node = null
var ds: Node = null
var rival: Node3D = null
var old: bool = false
var _files: Dictionary = {}
var _soles: float = 0.0 # distance of the nearer sole from the stone, summed over the pictures
var _seen: int = 0
var _stone: Variant = null

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else ("  was  " if old else "  FAIL ")) + what)
	fails += 0 if ok or old else 1

func _initialize() -> void:
	old = OS.get_cmdline_user_args().has("old")
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	root.size = Vector2i(1280, 576)
	root.add_child(_last)
	_main.call_deferred()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

# The stick towards a direction of the world, as the camera stands now.
func _push(dir: Vector3) -> void:
	player.is_left_dragging = dir != Vector3.ZERO
	player.left_touch_id = 5 if dir != Vector3.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	var f: Vector3 = -player.camera.global_basis.z
	f.y = 0.0
	var r: Vector3 = player.camera.global_basis.x
	r.y = 0.0
	player.left_touch_current = player.left_touch_start + Vector2(dir.dot(r.normalized()), -dir.dot(f.normalized())) * 130.0

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)

# Steep stone he can run at: the edge of the arena and what stands in it.
func _spots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ring in [0.0, 0.45, 0.75]:
		for deg in range(0, 360, 45 if ring > 0.0 else 40):
			var from: Vector3 = Vector3(cos(deg_to_rad(deg)), 0.0, sin(deg_to_rad(deg))) * player.arena_radius() * float(ring) + Vector3.UP * 1.2
			for turn in ([0] if ring == 0.0 else [0, 90, 180, 270]):
				var way: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(float(deg + turn)))
				var hit: Dictionary = _ray(from, from + way * 40.0)
				if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.3 or not (hit["collider"] is StaticBody3D):
					continue
				var tall: Dictionary = _ray(from + Vector3.UP * 2.6, from + Vector3.UP * 2.6 + way * 40.0)
				if tall.is_empty() or absf((tall["position"] as Vector3).distance_to(hit["position"]) - 2.6) > 0.6:
					continue # too low to run on
				var near: bool = false
				for s in out:
					near = near or ((s["at"] as Vector3).distance_to(hit["position"]) < 4.0 and (s["normal"] as Vector3).dot(hit["normal"]) > 0.6)
				if not near:
					out.append({"at": hit["position"], "normal": ((hit["normal"] as Vector3) * Vector3(1.0, 0.0, 1.0)).normalized(), "edge": (hit["collider"] as Node).is_in_group(player.ArenaBounds.GROUP)})
	return out

func _on_pose() -> void:
	if not (_stone is Plane):
		return
	var least: float = 2.0
	for bone in ["Foot_L", "Foot_R"]:
		var b: int = player.active_skeleton.find_bone(bone)
		if b >= 0:
			least = minf(least, absf((_stone as Plane).distance_to(player.active_skeleton.global_transform * player.active_skeleton.get_bone_global_pose(b).origin)))
	_soles += least
	_seen += 1

# One run at the wall. deg = off the straight way to it, how = "run" or "jump".
func _one(spot: Dictionary, deg: float, how: String) -> Dictionary:
	var n: Vector3 = spot["normal"]
	var dir: Vector3 = (-n).rotated(Vector3.UP, deg_to_rad(deg))
	var foot := Vector3((spot["at"] as Vector3).x, 1.0, (spot["at"] as Vector3).z)
	var from: Vector3 = foot + n * 0.6 - dir * 5.0
	if not _ray(foot + n * 0.6, from).is_empty() or _ray(from, from + Vector3.DOWN * 3.0).is_empty() or Vector2(from.x, from.z).length() > player.arena_radius() - 0.6:
		return {}
	var along: Vector3 = dir.slide(n)
	if deg != 0.0 and absf(deg) > 40.0: # a pillar is no wall to run along
		for m in [3.0, 7.0, 11.0]:
			var on: Vector3 = foot + along.normalized() * float(m)
			if _ray(on + n * 3.0, on - n * 5.0).is_empty():
				return {}
	_push(Vector3.ZERO)
	combat.reset_duel()
	player.revive(from)
	rival.global_position = Vector3.UP
	if rival.global_position.distance_to(from) < 4.0:
		rival.global_position = Vector3(5.0, 1.0, 5.0)
	player.is_locked_on = false
	player.lock_target = null
	player.cam_rot_y = rad_to_deg(atan2(-dir.x, -dir.z))
	player.camera_pivot.global_rotation.y = deg_to_rad(player.cam_rot_y)
	await _ticks(24)
	_soles = 0.0
	_seen = 0
	_stone = null
	var d: Dictionary = {"near": -1, "in": -1, "times": 0, "on": 0, "metres": 0.0, "roll": 0.0, "lens": 0, "shake": 0.0, "end": "", "off": 0.0, "slow": 0, "lost": 0, "aside": 0, "turned": 0.0, "clip": ""}
	var was: bool = false
	var last_at: Vector3 = player.global_position
	var last_yaw: float = 0.0
	for i in range(210):
		_push(dir)
		if how == "jump" and i == 14:
			player.request_jump()
		await _last.done
		var gap: float = (player.global_position - foot).dot(n)
		if int(d["near"]) < 0 and gap < 1.0:
			d["near"] = i
		if not Rect2(Vector2.ZERO, player.camera.get_viewport().get_visible_rect().size).has_point(player.camera.unproject_position(player.global_position)):
			d["lost"] = int(d["lost"]) + 1
		if player.is_wall_running:
			if not was:
				d["times"] = int(d["times"]) + 1
				d["in"] = i if int(d["in"]) < 0 else d["in"]
				last_yaw = player.camera.global_rotation.y
			var under: Dictionary = _ray(player.global_position, player.global_position - player.wall_run_normal * 2.0)
			_stone = null
			if not under.is_empty() and int(d["on"]) > 12: # the first pictures are the way onto it
				_stone = Plane(under["normal"], under["position"])
			d["on"] = int(d["on"]) + 1
			var share: float = player.camera.unproject_position(player.global_position).x / player.camera.get_viewport().get_visible_rect().size.x
			d["aside"] = int(d["aside"]) + (1 if share < 0.2 or share > 0.8 else 0)
			var gone: Vector3 = player.global_position - last_at
			d["metres"] = float(d["metres"]) + gone.length()
			d["slow"] = int(d["slow"]) + (1 if gone.length() * 60.0 < 4.0 else 0)
			d["roll"] = maxf(float(d["roll"]), absf(rad_to_deg(player.camera.rotation.z)))
			d["turned"] = maxf(float(d["turned"]), absf(rad_to_deg(wrapf(player.camera.global_rotation.y - last_yaw, -PI, PI))) * 60.0)
			d["clip"] = str(player.current_anim_clip)
			last_yaw = player.camera.global_rotation.y
			if Vector2(player.camera.global_position.x, player.camera.global_position.z).length() > player.arena_radius() + 0.1:
				d["lens"] = int(d["lens"]) + 1
		elif was and str(d["end"]) == "":
			d["end"] = "?" if old else player.wall.why
		if not player.is_wall_running:
			_stone = null
		was = player.is_wall_running
		last_at = player.global_position
		if int(d["on"]) == 45: # and off it with a jump
			var before: Vector3 = player.global_position
			_stone = null
			player.request_jump()
			_push(Vector3.ZERO)
			await _ticks(30)
			d["off"] = (player.global_position - before).dot(n)
			d["end"] = "jump"
			break
		if int(d["in"]) >= 0 and not was and i > int(d["in"]) + 40:
			break
	_push(Vector3.ZERO)
	d["soles"] = _soles / _seen if _seen > 0 else 0.0
	return d

func _mean(rows: Array, key: String) -> float:
	var sum: float = 0.0
	for r in rows:
		sum += float(r[key])
	return sum / maxf(1.0, float(rows.size()))

func _main() -> void:
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["target_taunt_s", 0.0], ["wall_run_new", not old], ["world_court", false]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	await _ticks(30)
	player.active_skeleton.skeleton_updated.connect(_on_pose)
	if OS.get_cmdline_user_args().has("film"):
		await _film()
		_restore()
		quit(0)
		return
	for region in range(3):
		studio.travel_to_region(region)
		await _ticks(40)
		rival = combat.primary_rival()
		var spots: Array[Dictionary] = _spots()
		var rows: Array = []
		var by: Dictionary = {}
		for s in range(spots.size()):
			for deg in [0.0, 30.0, 60.0, 78.0]:
				for how in ["run", "jump"]:
					if (s + int(deg)) % 2 == (0 if how == "run" else 1) and not OS.get_cmdline_user_args().has("all"):
						continue # every second one: a chessboard over places, angles and ways
					var side: float = -1.0 if s % 2 == 1 else 1.0
					var d: Dictionary = await _one(spots[s], deg * side, how)
					if d.is_empty() or int(d["near"]) < 0:
						continue
					d["deg"] = deg
					rows.append(d)
					var k: String = "%s %d" % [how, int(deg)]
					by[k] = (by.get(k, []) as Array) + [d]
					if OS.get_cmdline_user_args().has("list"):
						print("RUN %d %s %s %s" % [region, "edge" if spots[s]["edge"] else "pillar", k, str(d)])
		var got: Array = rows.filter(func(r: Dictionary) -> bool: return int(r["in"]) >= 0)
		var jumped: Array = got.filter(func(r: Dictionary) -> bool: return str(r["end"]) == "jump")
		var torn: int = got.filter(func(r: Dictionary) -> bool: return int(r["times"]) > 1).size()
		var lens: int = got.filter(func(r: Dictionary) -> bool: return int(r["lens"]) > 0).size()
		var on_stone: Array = got.filter(func(r: Dictionary) -> bool: return float(r["soles"]) < 0.25)
		print("WALL arena %d: %d places, %d runs, on the wall %d, held 0.75 s and jumped off %d, came off and on again %d" % [region, spots.size(), rows.size(), got.size(), jumped.size(), torn])
		for k in by:
			var g: Array = (by[k] as Array).filter(func(r: Dictionary) -> bool: return int(r["in"]) >= 0)
			var ends: Dictionary = {}
			for r in g:
				ends[r["end"]] = int(ends.get(r["end"], 0)) + 1
			print("  %-8s %d of %d, after %.2f s, %.1f m/s, soles %.2f m, away %.1f m, %s" % [k, g.size(), (by[k] as Array).size(), (_mean(g, "in") - _mean(g, "near")) / 60.0, _mean(g, "metres") * 60.0 / maxf(1.0, _mean(g, "on")), _mean(g, "soles"), _mean(g.filter(func(r: Dictionary) -> bool: return str(r["end"]) == "jump"), "off"), str(ends)])
		check(rows.size() > 15 and got.size() >= rows.size() * 0.95, "arena %d: on the wall in %d of %d runs at it" % [region, got.size(), rows.size()])
		check(jumped.size() >= got.size() * 0.85 and torn == 0, "arena %d: he stays on until the jump in %d of %d, never torn off and on (%d)" % [region, jumped.size(), got.size(), torn])
		check(_mean(jumped, "off") > 2.5, "arena %d: the jump takes him %.1f m off the wall in half a second" % [region, _mean(jumped, "off")])
		check(on_stone.size() >= got.size() * 0.9, "arena %d: his soles are on the stone in %d of %d (%.2f m on average)" % [region, on_stone.size(), got.size(), _mean(got, "soles")])
		var aside: int = 0
		for r in got:
			aside += int(r["aside"])
		check(aside == 0, "arena %d: on the wall he is in the middle 60 %% of the width (%d pictures outside)" % [region, aside])
		var roll: float = 0.0
		var whirl: float = 0.0
		for r in got:
			roll = maxf(roll, float(r["roll"]))
			whirl = maxf(whirl, float(r["turned"]))
		check(lens == 0 and roll < 8.0 and whirl < 300.0, "arena %d: the camera tilts %.1f degrees at most, turns %.0f degrees a second at most, behind the wall in %d runs" % [region, roll, whirl, lens])
	if not old:
		await _blow()
		await _past()
	_restore()
	print("WALL_TEST_PASS" if fails == 0 else "WALL_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

# A blow from the wall flies at the rival and lands.
func _blow() -> void:
	var landed: int = 0
	var struck: int = 0
	var gone: int = 0
	var seen: int = 0
	var tried: int = 0
	for spot in _spots():
		if tried >= 6:
			break
		var n: Vector3 = spot["normal"]
		var foot := Vector3((spot["at"] as Vector3).x, 1.0, (spot["at"] as Vector3).z)
		var there: Vector3 = foot + n * 6.0
		if not _ray(foot + n * 0.7, there).is_empty():
			continue
		combat.reset_duel()
		player.revive(foot + n * 1.6)
		rival.global_position = there
		player.is_locked_on = true
		player.lock_target = rival
		await _ticks(24)
		var along: Vector3 = Vector3.UP.cross(n)
		var hp: float = combat.target_stats[rival]["hp"]
		var on: bool = false
		for i in range(60):
			_push((along - n * 0.9).normalized())
			if i == 4:
				player.request_jump()
			await _last.done
			on = on or player.is_wall_running
			if player.is_wall_running and player.wall.t > 0.2:
				break
		if not player.is_wall_running:
			continue
		tried += 1
		for i in range(50): # on along the wall, past him
			_push((along - n * 0.2).normalized())
			await _last.done
			if not player.is_wall_running:
				break
			seen += 1
			var at: Vector2 = player.camera.unproject_position(player.global_position) / player.camera.get_viewport().get_visible_rect().size
			gone += 0 if at.x >= 0.2 and at.x <= 0.8 and at.y > 0.0 and at.y < 1.0 else 1
			if rival.global_position.distance_to(player.global_position) > 10.0: # a leap goes 12 m
				break
		if not player.is_wall_running or rival.global_position.distance_to(player.global_position) > 11.0:
			continue # out of the leap's 12 m
		combat.tap_combo_step = 0
		combat.trigger_tap_attack()
		_push(Vector3.ZERO)
		await _ticks(50)
		struck += 1
		landed += 1 if float(combat.target_stats[rival]["hp"]) < hp else 0
	check(gone <= 2, "racing past the rival on the wall he leaves the middle 60 %% of the width in %d of %d pictures" % [gone, seen])
	check(struck >= 3 and landed == struck, "a blow from the wall flies at the rival and lands: %d of %d" % [landed, struck])

# To look at: along the edge, up a wall and off it, a blow from it; in every arena.
func _film() -> void:
	studio.visible = false
	for region in range(3):
		studio.travel_to_region(region)
		await _ticks(40)
		rival = combat.primary_rival()
		var spots: Array[Dictionary] = _spots()
		var k: int = 0
		for spot in spots:
			if k >= 3 or not spot["edge"]:
				continue
			var n: Vector3 = spot["normal"]
			var foot := Vector3((spot["at"] as Vector3).x, 1.0, (spot["at"] as Vector3).z)
			var along: Vector3 = Vector3.UP.cross(n) * (1.0 if region != 1 else -1.0)
			combat.reset_duel()
			player.revive(foot + n * 5.0 - along * 5.0)
			rival.global_position = foot + n * 7.0 + along * 5.0
			player.is_locked_on = true
			player.lock_target = rival
			await _ticks(40)
			print("SHOT %d %d %d" % [region, k, Engine.get_process_frames()])
			for i in range(110):
				var go: Vector3 = (along * (0.25 if k == 1 else 1.0) - n).normalized() if not player.is_wall_running else (along - n * (0.3 if k != 1 else 6.0)).normalized()
				_push(go)
				await _last.done
				if player.is_wall_running and player.wall_run_timer > (0.85 if k != 1 else 0.7):
					if k == 2:
						combat.tap_combo_step = 0
						combat.trigger_tap_attack()
					else:
						player.request_jump()
					break
			_push(Vector3.ZERO)
			await _ticks(60)
			k += 1

# Racing past the rival at arm's length, on the floor: the hardest moment for the camera.
func _past() -> void:
	var worst: float = 0.0
	var mine: int = 0
	var frame := Rect2(Vector2.ZERO, player.camera.get_viewport().get_visible_rect().size)
	for region in range(3):
		studio.travel_to_region(region)
		await _ticks(40)
		rival = combat.primary_rival()
		for deg in range(0, 360, 60):
			var way: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(float(deg)))
			var at: Vector3 = way * 14.0 + Vector3.UP
			var side: Vector3 = way.cross(Vector3.UP)
			combat.reset_duel()
			player.revive(at - side * 9.0 + way * 4.0)
			rival.global_position = at
			player.is_locked_on = true
			player.lock_target = rival
			await _ticks(30)
			var gone: int = 0
			for i in range(110):
				_push(side)
				await _last.done
				var cam: Camera3D = player.camera
				gone = gone + 1 if cam.is_position_behind(rival.global_position) or not frame.has_point(cam.unproject_position(rival.global_position)) else 0
				worst = maxf(worst, gone / 60.0)
				mine += 1 if cam.is_position_behind(player.global_position) or not frame.has_point(cam.unproject_position(player.global_position)) else 0
			_push(Vector3.ZERO)
	check(worst <= 0.5 and mine == 0, "racing past the rival 18 times: he is out of the picture for %.2f s at most, the fighter in %d pictures" % [worst, mine])

func _restore() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
