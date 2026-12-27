extends SceneTree

# Gate [39]: how the game feels in the hand (block "FEEL FIRST"), measured in the running game.
#   blows   the fist is on the rival when it counts, the rival bends in the same tick and the way the blow went; out of reach it misses; so do the rival's
#   camera  a wild fight in every arena, at the walls and in the air: whole bodies in the picture, the locked rival never gone for more than half a second,
#           the lens in no wall, the view never switched by itself
#   taken   thrown down he is whole in the picture and his own eyes go down with him; the part of the rival that was struck answers; the hammer lays him down
#   dash    each preset goes its metres in its seconds, begins on the next tick, brakes, stands, is seen all the time and ends in front of a rival
const DashRules := preload("res://dash_rules.gd")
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
var _files: Dictionary = {}

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	root.size = Vector2i(1280, 576) # the shape of a phone; without a window it would be a square
	root.add_child(_last)
	_main.call_deferred()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _stick(v: Vector2) -> void:
	player.is_left_dragging = v != Vector2.ZERO
	player.left_touch_id = 5 if v != Vector2.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	player.left_touch_current = player.left_touch_start + v

func _marks(gap: float) -> void:
	_stick(Vector2.ZERO)
	combat.reset_duel()
	player.revive(Vector3(6.0, 1.0, gap * 0.5)) # beside the block in the middle of the arena
	rival.global_position = Vector3(6.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	player.dash_cd_timer = 0.0
	await _ticks(30)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _toward() -> Vector3:
	return _flat(rival.global_position - player.global_position).normalized()

func _main() -> void:
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["rival_hp_mult", 40.0], ["target_taunt_s", 0.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _ticks(30)
	rival = combat.primary_rival()
	if OS.get_cmdline_user_args().has("watch"): # only the camera, longer, the old one too: -- watch
		for old in ([true, false] if OS.get_cmdline_user_args().has("both") else [false]):
			ds.tuning["cam_fight"] = not old
			for region in range(3):
				var w: Dictionary = await _wild(region, 60.0)
				print("WATCH %s arena %d: %s" % ["old" if old else "new", region, str(w)])
				print("WALL %s arena %d: %s" % ["old" if old else "new", region, str(await _along_the_wall(region))])
		_restore()
		quit(0)
		return
	if OS.get_cmdline_user_args().has("clip"): # one wild fight to look at (--write-movie), with the old camera: -- clip old
		ds.tuning["cam_fight"] = not OS.get_cmdline_user_args().has("old")
		studio.visible = false
		await _wild(0, 20.0)
		_restore()
		quit(0)
		return
	await _camera()
	studio.travel_to_region(2)
	await _ticks(30)
	rival = combat.primary_rival()
	await _own_eyes()
	await _ticks(30)
	rival = combat.primary_rival()
	await _dash()
	await _blows()
	await _his_blows()
	await _taken()
	await _size()
	await _court()
	_restore()
	print("FEEL_TEST_PASS" if fails == 0 else "FEEL_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

# One dash: {way, ticks, first, after, seen, gap}
func _one_dash(dir: Vector3, big: bool = false) -> Dictionary:
	var from: Vector3 = player.global_position
	var out: Dictionary = {"seen": true, "ticks": 0, "first": 0.0, "top": 0.0, "last": 0.0}
	if big:
		player.trigger_superdash_pierce()
	else:
		player.trigger_dash(dir)
	var before: Vector3 = from
	for i in range(90):
		await physics_frame
		var moved: float = _flat(player.global_position - before).length()
		before = player.global_position
		if i == 0:
			continue # this signal comes before the tick runs
		out["seen"] = bool(out["seen"]) and player.visual_root.visible and player.visual_root.scale.y > 0.5
		if int(out["ticks"]) == 0:
			out["first"] = moved
		out["ticks"] = int(out["ticks"]) + 1
		out["top"] = maxf(float(out["top"]), moved * 60.0)
		if player.state != PlayerController.MoveState.DASH:
			out["last"] = moved * 60.0
			break
	out["way"] = _flat(player.global_position - from).length()
	out["gap"] = _flat(rival.global_position - player.global_position).length()
	await _ticks(12)
	out["after"] = _flat(player.global_position - from).length() - float(out["way"])
	out["seen"] = bool(out["seen"]) and player.visual_root.visible
	return out

func _dash() -> void:
	var line: PackedStringArray = []
	for k in range(3):
		ds.tuning["dash_preset"] = float(k)
		var want: Array = DashRules.numbers(player)
		for dir_name in ["f", "b", "l", "r"]:
			await _marks(30.0)
			var turn: float = {"f": 0.0, "b": PI, "l": PI * 0.5, "r": -PI * 0.5}[dir_name]
			var d: Dictionary = await _one_dash(_toward().rotated(Vector3.UP, turn))
			check(absf(float(d["way"]) - float(want[0])) < 0.25 and absi(int(d["ticks"]) - int(roundf(float(want[1]) * 60.0))) <= 1, "dash %s %s: %.2f m in %d ticks (wanted %.1f m in %.2f s)" % ["ABC"[k], dir_name, d["way"], d["ticks"], want[0], want[1]])
			check(float(d["first"]) > 0.3 and float(d["after"]) < 0.35 and bool(d["seen"]), "  begins at once (%.2f m on the first tick), stands (%.2f m after it), is seen all the time (%s)" % [d["first"], d["after"], d["seen"]])
			if dir_name == "f":
				line.append("%s %.1f m %.2f s top %.0f m/s" % ["ABC"[k], d["way"], float(d["ticks"]) / 60.0, d["top"]])
	print("DASH ", " | ".join(line))
	ds.tuning["dash_preset"] = 0.0
	for gap in [2.0, 4.0, 7.0]:
		await _marks(gap)
		var d: Dictionary = await _one_dash(_toward())
		check(float(d["gap"]) > 1.2 and float(d["gap"]) < 1.9 and rival.global_position.z < player.global_position.z, "a dash at a rival %.0f m away ends %.2f m in front of him" % [gap, d["gap"]])
	await _marks(9.0)
	var s: Dictionary = await _one_dash(_toward(), true)
	check(float(s["gap"]) > 1.2 and float(s["gap"]) < 1.9 and rival.global_position.z < player.global_position.z, "a superdash too (%.2f m, went %.2f m in %d ticks, planned %.2f m, halted %s)" % [s["gap"], s["way"], s["ticks"], player.dash.length, player.dash.halted])
	await _marks(30.0)
	s = await _one_dash(_toward(), true)
	print("SUPERDASH %.1f m %.2f s top %.0f m/s" % [s["way"], float(s["ticks"]) / 60.0, s["top"]])
	# The pause: a press too early waits for it, it is not lost and does not come sooner.
	await _marks(30.0)
	player.trigger_dash(Vector3.RIGHT)
	await _ticks(25)
	check(player.state != PlayerController.MoveState.DASH and player.dash_cd_timer > 0.0, "a pause after the dash (%.2f s left)" % player.dash_cd_timer)
	player.trigger_dash(Vector3.RIGHT)
	check(player.state != PlayerController.MoveState.DASH, "the next one is not out before it")
	await _ticks(14)
	check(player.state == PlayerController.MoveState.DASH, "a press in the pause goes off right after it")
	# A blow pressed in the dash comes out of its brake.
	await _marks(5.0)
	player.trigger_dash(_toward())
	await _ticks(3)
	combat.contact_log.clear()
	combat.trigger_tap_attack()
	await _ticks(24)
	check(not combat.contact_log.is_empty(), "a blow pressed inside a dash is not lost")
	# Running stays slower than the dash near a rival, the arena is crossed as fast as ever.
	var want_b: Array = DashRules.numbers(player)
	await _marks(6.0)
	_stick(Vector2(76.0, 0.0))
	await _ticks(30)
	var near: float = _flat(player.velocity).length()
	await _marks(60.0)
	_stick(Vector2(76.0, 0.0))
	await _ticks(30)
	var far: float = _flat(player.velocity).length()
	_stick(Vector2.ZERO)
	check(near < float(want_b[0]) / float(want_b[1]) * 0.85 and far > near * 1.3, "sprint beside the rival %.1f m/s, far from him %.1f m/s, the dash %.1f m/s on average" % [near, far, float(want_b[0]) / float(want_b[1])])
	# Linked matches: the same dash on both phones, whatever the sliders say.
	ds.tuning["dash_preset"] = 2.0
	ds.tuning["dash_b_m"] = 15.0
	player.pvp_rules = true
	var linked: Array = DashRules.numbers(player)
	player.pvp_rules = false
	ds.tuning["dash_preset"] = 0.0
	ds.tuning["dash_b_m"] = 8.0
	check(is_equal_approx(float(linked[1]), 0.22) and absf(float(linked[0]) - 6.0) < 0.01, "linked: preset A for everybody (%.1f m, %.2f s)" % linked)

var _look_now: bool = false
var _gap: float = INF

func _on_pose() -> void:
	if _look_now:
		_look_now = false
		_gap = float(Touch.blow(player.active_skeleton, _skeleton(rival))["gap"])

func _skeleton(node: Node3D) -> Skeleton3D:
	for s in node.find_children("*", "Skeleton3D", true, false):
		if (s as Skeleton3D).find_bone("Hand_L") >= 0 and (s as Skeleton3D).is_visible_in_tree():
			return s
	return null

# {hit, gap, bent: the rival's recoil in the tick of the blow}
func _one_blow(what: String, gap: float) -> Dictionary:
	await _marks(gap)
	combat.contact_log.clear()
	var s: Dictionary = combat.target_stats[rival]
	var hp: float = s["hp"]
	s["react_t"] = 0.0
	_gap = INF
	match what:
		"light 1", "light 2", "light 3":
			combat.tap_combo_step = int(what.right(1)) - 1
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		"heavy": combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		"swipe": combat.trigger_fast_swipe(Vector2.RIGHT, 500.0)
		"feint": combat.trigger_feint_break(Vector2.RIGHT, Vector2.LEFT)
	for i in range(40):
		await physics_frame
		if not combat.contact_log.is_empty():
			break
	var out: Dictionary = {"hit": float(s["hp"]) < hp, "bent": float(s.get("react_t", 0.0)) > 0.0}
	_look_now = true
	for i in range(3):
		await process_frame
	out["gap"] = _gap * 100.0
	await _ticks(50)
	return out

func _blows() -> void:
	player.active_skeleton.skeleton_updated.connect(_on_pose)
	for what in ["light 1", "light 2", "light 3", "swipe", "heavy", "feint"]:
		for row in [["near", 1.2], ["middle", 2.2]]:
			var d: Dictionary = await _one_blow(what, row[1])
			check(bool(d["hit"]) and float(d["gap"]) < 10.0 and bool(d["bent"]), "%s, %s: it counts with the fist %.1f cm from the skin, the rival bends at once (%s)" % [what, row[0], d["gap"], d["bent"]])
		var out: Dictionary = await _one_blow(what, 5.0)
		check(not bool(out["hit"]) and float(out["gap"]) > 60.0, "%s from 5 m misses by %.1f m" % [what, float(out["gap"]) / 100.0])
	# Struck in the dash's brake, the rival beside him: he turns to him, but not behind his back.
	player.is_locked_on = false
	player.active_skeleton.skeleton_updated.disconnect(_on_pose)

# The rival's lunge: his blow counts where his fist can be, not metres before it.
func _his_blows() -> void:
	for row in [["close by", 3.0, true], ["out of his lunge", 9.0, false]]:
		await _marks(row[1])
		var s: Dictionary = combat.target_stats[rival]
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		player.hp = player.max_hp
		player.data_store.tuning["immortal_mode"] = false
		combat._begin_telegraph(s, rival)
		s["feint_pending"] = false
		s["combo_left"] = 1
		var at: float = -1.0
		for i in range(150):
			await physics_frame
			if player.hp < player.max_hp and at < 0.0:
				at = _flat(rival.global_position - player.global_position).length()
				break
			if int(s["combo_left"]) < 1:
				break
		check((at > 0.0 and at < 1.6) if row[2] else at < 0.0, "his blow from %s: %s" % [row[0], "lands %.2f m from body to body" % at if at > 0.0 else "misses"])
		combat.ai_mode = combat.AIMode.STATIC_BAG
		player.data_store.tuning["immortal_mode"] = true

# Standing at the wall, all the way round: the rival along it, before it, and him with his back in it. Seconds the rival is gone at the end of each stand.
func _along_the_wall(region: int) -> Dictionary:
	ds.tuning["world_court"] = false # a closed ring; the way through the east gate is tested below
	studio.travel_to_region(region)
	await _ticks(30)
	rival = combat.primary_rival()
	var out: Dictionary = {"stands": 0, "gone": 0, "behind the wall": 0, "where": ""}
	for deg in range(0, 360, 20):
		for how in range(3):
			var out_way := Vector3(cos(deg_to_rad(deg)), 0.0, sin(deg_to_rad(deg)))
			var along: Vector3 = out_way.cross(Vector3.UP)
			var r: float = player.arena_radius() - 0.6
			player.global_position = out_way * r + Vector3.UP
			rival.global_position = out_way * r + Vector3.UP + [along * 2.4, -out_way * 2.6, -out_way * 1.6 + along * 5.0][how]
			player.is_locked_on = true
			player.lock_target = rival
			for i in range(75):
				await _last.done
			out["stands"] = int(out["stands"]) + 1
			var lens: Vector3 = player.camera.global_position
			if Vector2(lens.x, lens.z).length() > player.arena_radius() - 1.0:
				out["behind the wall"] = int(out["behind the wall"]) + 1
			if not _in_picture(rival, false) or not _in_picture(player, false):
				out["gone"] = int(out["gone"]) + 1
				out["where"] = "%d deg, way %d" % [deg, how]
	ds.tuning["world_court"] = true
	return out

# Is he in the picture: soles, middle and crown inside it, nothing solid before his chest.
func _in_picture(who: Node3D, whole: bool) -> bool:
	var cam: Camera3D = player.camera
	var size_px: Vector2 = cam.get_viewport().get_visible_rect().size
	var inside: int = 0
	for h in [-0.9, 0.1, 0.8]:
		var p: Vector3 = who.global_position + Vector3.UP * float(h)
		if not cam.is_position_behind(p) and Rect2(Vector2.ZERO, size_px).has_point(cam.unproject_position(p)):
			inside += 1
	if inside < (3 if whole else 2):
		return false
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, who.global_position + Vector3.UP * 0.4)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or not (hit["collider"] is StaticBody3D)

# Both race, dash, jump, strike and jump behind each other, half of it with a back to the wall.
# Can the two bodies see each other (or could they, with the rival at `at`)?
func _in_sight(at: Vector3 = Vector3.INF) -> bool:
	var a: Vector3 = player.global_position + Vector3.UP * 0.4
	var b: Vector3 = (rival.global_position if at == Vector3.INF else at) + Vector3.UP * 0.4
	for from_him in [false, true]:
		var line := PhysicsRayQueryParameters3D.create(b if from_him else a, a if from_him else b)
		line.exclude = [player.get_rid(), (rival as CollisionObject3D).get_rid()]
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(line)
		if not hit.is_empty() and hit["collider"] is StaticBody3D:
			return false
	return true

func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.45
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, 1.1, at.z))
	for h in player.get_world_3d().direct_space_state.intersect_shape(q, 8):
		if h["collider"] is StaticBody3D and Vector2(at.x, at.z).length() < player.arena_radius() - 0.6:
			return false
	return _in_sight(at)

func _wild(region: int, seconds: float) -> Dictionary:
	studio.travel_to_region(region)
	await _ticks(30)
	rival = combat.primary_rival()
	var dice := RandomNumberGenerator.new()
	dice.seed = 41 + region
	var out: Dictionary = {"rival gone": 0.0, "me gone": 0.0, "cut": 0.0, "in wall": 0, "switched": 0, "behind cover": 0.0, "worst at": "", "share": 0.0}
	var gone: float = 0.0
	var lost: float = 0.0
	var seen_as: bool = player.fpp_view_active
	await _marks(6.0)
	var point := PhysicsPointQueryParameters3D.new()
	for i in range(int(seconds * 60.0)):
		if i % 240 == 0: # another corner: the open floor, or close to the wall
			for _k in range(40): # nobody stands inside a block
				var a: float = dice.randf() * TAU
				var far: float = dice.randf_range(4.0, 30.0) if i % 480 == 0 else 86.0
				player.global_position = player.keep_inside_arena(Vector3(cos(a) * far, 1.2, sin(a) * far))
				var b: float = dice.randf() * TAU
				rival.global_position = player.keep_inside_arena(player.global_position + Vector3(cos(b), 0.0, sin(b)) * dice.randf_range(1.5, 7.0))
				if _free(rival.global_position) and _free(player.global_position):
					break
			player.is_locked_on = true
			player.lock_target = rival
			gone = 0.0
			lost = 0.0
		if i % 60 == 20:
			_stick(Vector2.from_angle(dice.randf() * TAU) * 90.0)
		if i % 60 == 50:
			_stick(Vector2.ZERO)
		if i % 45 == 10:
			match dice.randi() % 5:
				0, 1: player.trigger_dash(Vector3.RIGHT.rotated(Vector3.UP, dice.randf() * TAU))
				2: player.request_jump()
				3: combat.trigger_tap_attack()
				4: # a jump behind his back
					var behind: Vector3 = player.keep_inside_arena(player.global_position - player.stick_ahead() * 2.2)
					if _free(behind):
						rival.global_position = behind
		await _last.done # the picture as it is drawn: after everybody's own tick
		if i % 240 < 20:
			continue
		# Behind a ruin that stands between the two no lens beside him can show the rival: that is cover, counted apart.
		if _in_picture(rival, false):
			gone = 0.0
		elif _in_sight():
			gone += 1.0 / 60.0
		else:
			out["behind cover"] = float(out["behind cover"]) + 1.0 / 60.0
		if gone > float(out["rival gone"]):
			out["rival gone"] = gone
			out["worst at"] = "%.0f s, him %s, rival %s, lens %s" % [i / 60.0, player.global_position.snappedf(0.1), rival.global_position.snappedf(0.1), player.camera.global_position.snappedf(0.1)]
		lost = 0.0 if _in_picture(player, false) else lost + 1.0 / 60.0
		out["me gone"] = maxf(float(out["me gone"]), lost)
		out["cut"] = float(out["cut"]) + (0.0 if _in_picture(player, true) else 1.0)
		point.position = player.camera.global_position
		for h in player.get_world_3d().direct_space_state.intersect_point(point, 4):
			if h["collider"] is StaticBody3D:
				out["in wall"] = int(out["in wall"]) + 1
				break
		if player.fpp_view_active != seen_as:
			seen_as = player.fpp_view_active
			out["switched"] = int(out["switched"]) + 1
	out["cut"] = snappedf(float(out["cut"]) / (seconds * 60.0) * 100.0, 0.1)
	var cam: Camera3D = player.camera
	out["share"] = snappedf(1.85 / (2.0 * tan(deg_to_rad(cam.fov) * 0.5) * maxf(0.1, (player.global_position - cam.global_position).dot(-cam.global_basis.z))), 0.01)
	_stick(Vector2.ZERO)
	return out

# First person: his own hands stand beside the rival, not before him, and a change of model in it does not hang his shoulders before the lens.
func _own_eyes() -> void:
	ds.tuning["cam_view_lock"] = 2.0
	await _marks(3.0)
	await _ticks(40)
	player.swap_custom_model("res://models/hero.glb")
	await _ticks(60)
	check(player.fpp_view_active and player.near_cut_worn(player.custom_model_root), "first person: after a change of model the parts at the lens are cut away again")
	var hidden: PackedStringArray = []
	var before: float = 0.0
	for what in ["stand", "walk", "guard", "dash"]:
		await _marks(3.0)
		match what:
			"walk": _stick(Vector2(26.0, 0.0))
			"guard": combat.set_pc_guard(true)
			"dash": player.trigger_dash(_toward().rotated(Vector3.UP, PI * 0.5))
		for i in range(30):
			await _last.done
			var cam: Camera3D = player.camera
			var chest: Vector2 = cam.unproject_position(rival.global_position + Vector3.UP * 0.3)
			var half: float = cam.unproject_position(rival.global_position + Vector3.UP * 0.3 + cam.global_basis.x * 0.32).distance_to(chest)
			for s in ["L", "R"]:
				var hand: Vector3 = Touch.fist(player.active_skeleton, s)
				if not cam.is_position_behind(hand) and i > 8:
					var at: Vector2 = cam.unproject_position(hand)
					var high: bool = at.y < cam.unproject_position(rival.global_position + Vector3.DOWN * 0.5).y
					if absf(at.x - chest.x) < half and high:
						before += 1.0
						if not hidden.has(what):
							hidden.append(what)
		combat.set_pc_guard(false)
		_stick(Vector2.ZERO)
	check(before == 0.0, "first person: standing, walking, guarding, dashing no hand is before the rival (%s)" % str(hidden))
	ds.tuning["cam_view_lock"] = 1.0
	await _ticks(60)

func _camera() -> void:
	for region in range(3):
		var w: Dictionary = await _wild(region, 16.0)
		check(float(w["rival gone"]) <= 0.5 and float(w["me gone"]) <= 0.4 and int(w["in wall"]) == 0 and int(w["switched"]) == 0 and float(w["cut"]) < 6.0,
			"arena %d, a wild fight: the rival out of the picture for %.2f s at most, he for %.2f s, feet or head cut in %.1f %% of the pictures, lens in a wall %d times, view switched %d times (%s)" % [region, w["rival gone"], w["me gone"], w["cut"], w["in wall"], w["switched"], w["worst at"]])
		var stood: Dictionary = await _along_the_wall(region)
		check(int(stood["gone"]) == 0 and int(stood["behind the wall"]) == 0, "arena %d, %d stands with the back at the wall: %d without one of the two in the picture, %d with the lens behind the drawn wall (%s)" % [region, stood["stands"], stood["gone"], stood["behind the wall"], stood["where"]])

# What happens to a body that is struck.
func _taken() -> void:
	# His own fall, from outside: head and both feet in the picture from the floor to the feet again.
	await _marks(4.0)
	player.trigger_ragdoll_ko(1.15, -_toward() * 7.0 + Vector3.UP * 4.0)
	var lay: int = 0
	var cut: int = 0
	var frame := Rect2(Vector2.ZERO, player.camera.get_viewport().get_visible_rect().size)
	for i in range(240):
		await _last.done
		var clip: String = str(player.current_anim_clip).trim_suffix("_fpp")
		if clip != "down" and clip != "getup":
			continue
		lay += 1
		for part: Vector3 in player.own_moves.lying(player):
			if player.camera.is_position_behind(part) or not frame.has_point(player.camera.unproject_position(part)):
				cut += 1
				break
	check(lay > 40 and cut * 12 <= lay, "thrown down: head and feet in the picture, but for %d of %d pictures" % [cut, lay])
	# ... and through his own eyes.
	ds.tuning["cam_view_lock"] = 2.0
	await _marks(4.0)
	await _ticks(40)
	var stands: float = player.camera.global_position.y
	player.trigger_ragdoll_ko(1.15, -_toward() * 7.0 + Vector3.UP * 4.0)
	var lowest: float = stands
	for i in range(260):
		await _last.done
		lowest = minf(lowest, player.camera.global_position.y)
	check(stands - lowest > 0.6 and absf(player.camera.global_position.y - stands) < 0.12, "first person: his eyes go %.2f m down with him and come back to %.2f m of where they were" % [stands - lowest, absf(player.camera.global_position.y - stands)])
	ds.tuning["cam_view_lock"] = 1.0
	await _ticks(60)
	# The rival: a jab moves his head, the uppercut his chin, the hammer folds him.
	for row in [[0, 10, "the jab on his cheek: his head"], [0, 3, "the jab of the old fight: his head"], [1, 4, "the uppercut: his chin"], [2, 6, "the hammer: his whole back"]]:
		ds.tuning["new_hits"] = int(row[1]) != 3
		await _marks(1.3)
		combat.tap_combo_step = int(row[0])
		combat.tap_combo_last_ms = Time.get_ticks_msec()
		combat.trigger_tap_attack()
		await _ticks(16)
		var answers: Array[Node] = rival.find_children("TargetFlinch", "SkeletonModifier3D", true, false)
		check(answers.size() == 1 and int(answers[0].kind) == int(row[1]), "%s answers (%s)" % [row[2], str(answers[0].kind) if not answers.is_empty() else "nothing"])
		await _ticks(120)
		ds.tuning["new_hits"] = true
	# The rival: the hammer from above lays him on the floor, and he comes up again.
	await _marks(1.4)
	combat.tap_combo_step = 2
	combat.tap_combo_last_ms = Time.get_ticks_msec()
	combat.trigger_tap_attack()
	var s: Dictionary = combat.target_stats[rival]
	var flat: float = 0.0
	for i in range(200):
		await physics_frame
		flat = maxf(flat, float(s.get("lie_down", 0.0)))
	check(flat > 0.9 and float(s.get("lie_down", 0.0)) < 0.05 and not s.has("drop_s"), "the hammer lays the rival down (%.2f of 1) and he stands again" % flat)

# Head to sole, as a share of the picture's height, and is all of the rival in it?
func _tall() -> float:
	var cam: Camera3D = player.camera
	var skel: Skeleton3D = player.active_skeleton
	var top: float = INF
	var low: float = -INF
	for bone: String in ["Head", "Foot_L", "Foot_R"]:
		var at: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone)).origin + Vector3.UP * (0.22 if bone == "Head" else -0.09)
		top = minf(top, cam.unproject_position(at).y)
		low = maxf(low, cam.unproject_position(at).y)
	return (low - top) / cam.get_viewport().get_visible_rect().size.y

func _size() -> void:
	for gap in [1.4, 1.8, 2.4, 3.2]:
		await _marks(gap)
		await _ticks(90)
		await _last.done
		var share: float = _tall()
		check(share >= 0.55 and share <= 0.65 and _in_picture(player, true) and _in_picture(rival, true), "%.1f m apart he fills %.0f %% of the height, both whole in the picture" % [gap, share * 100.0])

# The court beyond the east gate of the Gothic Eclipse: bars from afar, open from near, the rival comes after him, the lens stays inside, and a linked
# match or a lower tier shuts it with nobody behind it.
func _court() -> void:
	studio.travel_to_region(2)
	await _ticks(60)
	rival = combat.primary_rival()
	var Court: GDScript = player.Court
	var ring: float = player.arena_radius()
	var out_way: Vector3 = Court.OUT
	combat.reset_duel()
	player.is_locked_on = false
	player.lock_target = null
	player.revive(out_way * 50.0 + Vector3.UP)
	rival.global_position = out_way * 40.0 + Vector3.UP
	await _ticks(60)
	check(player.court_open() and not studio.arena_bounds.gate_open(), "the east gate is shut while nobody is near")
	player.cam_rot_y = rad_to_deg(atan2(-out_way.x, -out_way.z))
	var worst: float = 0.0
	var gone: int = 0
	for i in range(420):
		player.camera_pivot.global_rotation.y = deg_to_rad(player.cam_rot_y)
		_stick(Vector2(0.0, -90.0))
		await _last.done
		var lens: Vector3 = player.camera.global_position
		worst = maxf(worst, (Court.inside(lens, ring, 0.6) - lens).length())
		gone += 0 if _in_picture(player, false) else 1
		if player.global_position.dot(out_way) > ring + float(Court.PASSAGE) + 12.0:
			break
	_stick(Vector2.ZERO)
	check(player.global_position.dot(out_way) > ring + float(Court.PASSAGE) + 11.0, "he runs through it into the court (%.0f m from the middle of the arena)" % player.global_position.dot(out_way))
	check(worst < 0.1, "the lens never leaves arena, passage and court (%.2f m at most)" % worst)
	for i in range(90):
		await _last.done
		gone += 0 if _in_picture(player, false) else 1
	check(gone == 0, "through gate, passage and court he is never out of the picture (%d pictures)" % gone)
	check(Court.beyond(rival.global_position, ring) and rival.global_position.distance_to(player.global_position) < 22.0, "the rival comes after him (%.0f m away)" % rival.global_position.distance_to(player.global_position))
	var edge: Vector3 = player.keep_inside_arena(player.global_position + out_way * 90.0, 1.0)
	check(absf(edge.distance_to(Vector3(Court.middle(ring).x, edge.y, Court.middle(ring).z)) - float(Court.COURT) + 1.0) < 0.2, "and the court has an edge of its own")
	player.pvp_rules = true
	await _ticks(20)
	check(not player.court_open() and not studio.arena_bounds.gate_open() and not Court.beyond(player.global_position, ring) and not Court.beyond(rival.global_position, ring), "linked: the gate is shut and both stand in the arena")
	player.pvp_rules = false
	await _ticks(20)

func _restore() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
