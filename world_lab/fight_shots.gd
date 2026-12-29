extends "res://tools/target_clips.gd"

# The real game standing in the drowned nave: stills of Varkhen and his rival with the game's own camera and from the side.
#   env XDG_DATA_HOME=(mktemp -d) godot --path . --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy -s res://world_lab/fight_shots.gd -- <dir> [only=stand,side,...] [nave=slider:value+...]
const Guest := preload("res://world_lab/guest.gd")
var guest: Guest = null
var _rolling: bool = false
var _reel_n: int = 0

func _main() -> void:
	opt["only"] = opt.get("only") if str(opt.get("only", "")) != "face,idle,heavy,dash,spell,wide" else "stand,side,heavy,blast"
	opt["arena"] = "0" # its lights are pale; the picture of it is hidden
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.data_store.tuning["vrm_blink_s"] = 60.0
	guest = Guest.new()
	guest.phone = str(opt.get("phone", "0")) == "1"
	root.add_child(guest)
	guest.move_in(studio)
	for pair in str(opt.get("nave", "")).split("+", false):
		guest.world.tune(pair.get_slice(":", 0), float(pair.get_slice(":", 1)))
	for part in str(opt["only"]).split(",", false):
		await call("_do_" + part)
		_own_cam_off()
	print("NAVE_END")
	quit()

# nothing is drawn while nobody looks: on a machine without a graphics card that is the difference between minutes and seconds
# reel=N keeps every Nth picture instead, for ffmpeg: r_00001.jpg, r_00002.jpg ...
func _frames(n: int) -> void:
	if not _rolling:
		root.disable_3d = true
		await super._frames(n)
		return
	for _i in range(n):
		_reel_n += 1
		var kept: bool = _reel_n % int(opt["reel"]) == 0
		root.disable_3d = not kept
		await super._frames(1)
		if kept:
			await RenderingServer.frame_post_draw
			@warning_ignore("integer_division")
			root.get_texture().get_image().save_jpg("%s/r_%05d.jpg" % [out, _reel_n / int(opt["reel"])], 0.93)

func _marks(gap: float) -> void:
	_rolling = false
	await super._marks(gap)
	if int(opt.get("place", "0")) != 0:
		guest.place = int(opt["place"])
		guest._seat_both(gap)
		await super._frames(60)
	_rolling = opt.has("reel")

func _shot(what: String) -> void:
	if _rolling:
		@warning_ignore("integer_division")
		print("CUT %s %d" % [what, _reel_n / int(opt["reel"])])
		return
	root.disable_3d = false
	await super._frames(2)
	await _save("w_f_" + what)

func _do_stand() -> void: # the game's own shoulder camera
	await _marks(5.0)
	await _shot("stand")

func _do_side() -> void:
	await _marks(3.4)
	_look_from(Vector3(5.2, 1.0, 1.6), Vector3(0.0, 1.35, -0.2), 50.0, 0.0)
	await _frames(8)
	await _shot("side")
	_look_from(Vector3(-2.4, 0.5, -5.6), Vector3(0.3, 1.9, 0.6), 56.0, 0.0)
	await _frames(8)
	await _shot("back")

func _do_close() -> void:
	await _marks(9.0)
	var h: Vector3 = _head()
	_look_from(h + _ahead().rotated(Vector3.UP, deg_to_rad(33.0)) * 1.25 + Vector3(0.0, -0.10, 0.0), h + Vector3(0.0, -0.08, 0.0), 40.0, 0.0)
	await _frames(8)
	await _shot("close")

func _do_heavy() -> void:
	await _marks(2.4)
	var landed: Array = [false]
	var note := func(_m: int) -> void: landed[0] = true
	combat.blow_landed.connect(note)
	combat.trigger_heavy_attack()
	var after: int = 0
	for i in range(90):
		if landed[0]:
			after += 1
		await _frames(1)
		if after in [2, 12, 30]:
			await _shot("heavy_%02d" % after)
		if after > 30:
			break
	combat.blow_landed.disconnect(note)
	await _wait(1.6)
	await _shot("heavy_after")

func _do_dash() -> void:
	await _marks(16.0)
	player.trigger_dash(_toward())
	await _frames(8)
	await _shot("dash")

func _do_blast() -> void: # the longest hold, let go, and what is left of the ground
	await _marks(11.0)
	combat.left_weave_touch_id = 77
	var began: int = Engine.get_process_frames()
	combat.magic.pick("UP")
	while Engine.get_process_frames() - began < 130:
		combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(Engine.get_process_frames() - began) / 60.0
		await _frames(1)
	await _shot("blast_hold")
	combat.left_weave_touch_id = -1
	combat.magic.element = ""
	combat.magic.cast("fire", 1.0)
	var before: int = guest.world.broken.craters.size()
	var left: int = -1
	for i in range(150):
		await _frames(1)
		if left < 0 and guest.world.broken.craters.size() > before:
			left = 26
		if left == 20:
			await _shot("blast_hit")
		if left > 0:
			left -= 1
		if left == 0:
			break
	print("CRATERS %d" % guest.world.broken.craters.size())
	await _shot("blast_out")
	await _wait(2.5)
	await _shot("blast_after")

func _heights(what: String) -> void:
	var line: String = "FEET %s" % what
	for who in [player, guest._rival()]:
		var at: Vector3 = who.global_position
		line += "  %.2f over the ground (land %.2f, on floor %s)" % [at.y - guest.world.field.at(at.x, at.z), guest.world.field.at(at.x, at.z), who.is_on_floor() if who.has_method("is_on_floor") else "?"]
	print(line)

func _do_crater() -> void: # stand on the edge of a fresh hole, go down into it, then wade
	await _marks(4.0)
	_heights("before")
	var mid: Vector3 = (player.global_position + guest._rival_at()) * 0.5
	guest.world.hit(mid, Vector3.UP, 1.5)
	await _wait(1.6)
	_heights("after the hit")
	_look_from(Vector3(6.0, 1.9, 2.6), Vector3(0.0, 0.7, -1.6), 50.0, 0.0)
	await _frames(8)
	await _shot("crater_fresh")
	player.global_position = mid + Vector3.UP * 1.5
	await _wait(1.0)
	_heights("player in the middle")
	await _shot("crater_in")
	await _wait(9.0)
	await _shot("crater_wade")
	player.trigger_dash(_toward())
	await _wait(1.0)
	_heights("after a dash out")
	await _shot("crater_out")

func _do_miss() -> void: # a full blast that goes past the rival
	await _marks(14.0)
	combat.left_weave_touch_id = 77
	var began: int = Engine.get_process_frames()
	combat.magic.pick("UP")
	while Engine.get_process_frames() - began < 130:
		combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(Engine.get_process_frames() - began) / 60.0
		await _frames(1)
	combat.left_weave_touch_id = -1
	combat.magic.element = ""
	combat.magic.cast("fire", 1.0)
	_look_from(Vector3(6.5, 4.5, 5.5), Vector3(-6.0, 0.5, -5.0), 66.0, 0.0)
	var seen: int = 0
	for i in range(150):
		await _frames(1)
		var alive: bool = false
		for p in combat.projectiles:
			if p["timer"] > 0.0:
				alive = true
				if seen == 0: # past his shoulder
					p["vel"] = (p["vel"] as Vector3).rotated(Vector3.UP, deg_to_rad(float(opt.get("turn", "62"))))
		seen += 1 if alive else 0
		if seen == 5:
			await _shot("miss_fly")
		if seen > 0 and not alive:
			break
	print("MISS ended after %d pictures, craters %d" % [seen, guest.world.broken.craters.size()])
	await _frames(12)
	await _shot("miss_hit")
	_look_from(Vector3(6.5, 4.5, 5.5), Vector3(-6.0, 0.5, -5.0), 66.0, 0.0)
	await _wait(2.5)
	await _shot("miss_after")

func _do_eyes() -> void: # through his own eyes: at rest, in a blow, and standing in the water of a crater
	player.data_store.tuning["cam_view_lock"] = 2
	await _marks(3.0)
	_own_cam_off()
	await _wait(1.2)
	await _shot("eyes")
	combat.trigger_heavy_attack()
	await _frames(26)
	await _shot("eyes_blow")
	await _wait(1.0)
	guest.world.hit(player.global_position + _ahead() * 2.0, Vector3.UP, 1.6)
	await _wait(9.0)
	await _shot("eyes_water")
	player.data_store.tuning["cam_view_lock"] = 0

func _do_fall() -> void: # does the land hold him, whatever is done to it?
	await _marks(6.0)
	for i in range(12): # craters round his feet, their lips come up under him
		var a: float = TAU * float(i) / 12.0
		guest.world.hit(player.global_position + Vector3(cos(a), 0.0, sin(a)) * (1.0 + 0.5 * float(i % 7)), Vector3.UP, 1.7)
		await _frames(20)
	_heights("after twelve craters")
	guest.world.heal() # the land comes back up while he stands in the hole
	await _frames(30)
	_heights("after the ground is whole again")
	player.global_position.y = -2.0
	await _frames(30)
	_heights("after being put under the land")
	print("LIFTED %d" % guest.lifted)

func _do_places() -> void: # the game's own camera at every start place, and whether he stands
	for i in range(guest.Map.STARTS.size()):
		opt["place"] = str(i)
		await _marks(5.0)
		_heights(guest.Map.STARTS[i][0])
		await _shot("place_%d" % i)
	opt["place"] = "0"

# The fight on the round, played by nobody: every attack once, with the game's camera and from the side; then the end and the bell.
func _do_boss() -> void:
	await _marks(5.0)
	player.data_store.tuning["immortal_mode"] = true
	for i in range(guest.Map.STARTS.size()):
		if guest.Map.STARTS[i][0] == "round":
			guest.go_to(i)
	var c: Vector3 = guest.Boss.mid()
	var stand := func(at: Vector3) -> void:
		player.global_position = at + Vector3.UP * 1.4
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
	stand.call(c + Vector3(0, 0, 6))
	var b: Node = guest.boss
	var parts: PackedStringArray = str(opt.get("acts", "rise,bite,sweep,jet,dive,leap,rage,end")).split(",")
	for i in range(40):
		await _frames(1)
		if b.moves:
			break
	print("BOSS ", b.state, " rival ", combat.boss_display_name(), " ", combat.boss_hp_ratio())
	var side := func(on: bool, from: Vector3 = Vector3(-22, 8, 25), to: Vector3 = Vector3(14, 6, 0)) -> void:
		if not on:
			_own_cam_off()
			return
		_look_from(c + from, c + to, 62.0, 0.0)
	for what in parts:
		if what == "bell":
			b.beaten = true
			b._bell_up = 0.96
			await _frames(200)
			for v in [[Vector3(4, 5, -12), 52.0, "near"], [Vector3(-3, 3, 10), 40.0, "far"]]:
				_look_from(c + v[0], b._bell.position + Vector3.UP * 3.0, v[1], 0.0)
				await _shot("bell_" + str(v[2]))
			_own_cam_off()
			continue
		if what == "end":
			b.hp = 5.0
			b._write()
			combat.apply_damage(b.td, 50.0, 0.0)
		elif what != "rise":
			stand.call(c + Vector3(2, 0, 4))
			if what in ["bite", "sweep"]:
				b.dragon.act("bite" if what == "bite" else "hiss")
			elif what == "jet":
				b.dragon.act("spit")
			b._pause = 99.0
			if what == "leap":
				b._leap()
			else:
				b._go(what)
		var at: float = 0.0
		var due: Array = {"rise": [2.2, 3.0, 5.4, 7.5], "bite": [0.7, 1.0, 1.2, 2.4], "sweep": [0.9, 1.3, 1.7], "jet": [1.0, 1.6, 2.6], "dive": [0.7, 1.4], "leap": [0.6, 1.3, 2.2, 3.4, 5.6], "rage": [1.9, 2.8], "end": [4.2, 7.0]}[what]
		for d in due:
			while at < float(d):
				b._pause = 99.0
				await _frames(1)
				at += 1.0 / 60.0
			for v in [false, true]:
				side.call(v)
				await _shot("%s_%03d_%s" % [what, int(float(d) * 100.0), "side" if v else "game"])
				at += 2.0 / 60.0
			side.call(false)
		print("ACT ", what, " state ", b.state, " did ", b.log_of.slice(-5), " hp ", snappedf(player.hp, 1.0))
		while b.on and b.state != "watch" and at < 14.0:
			await _frames(1)
			at += 1.0 / 60.0

func _do_dragon() -> void: # the duel at the stair, and who comes to look at it
	opt["place"] = "10"
	await _marks(5.0)
	var dragon: Node3D = guest.world.flock.dragon
	dragon.rise()
	dragon.t = (dragon._hold - 40.0) / 24.0 + 3.33 + dragon._WAIT * 0.45
	for i in range(40):
		dragon._pose(0.03)
	await _shot("dragon")
	opt["place"] = "0"

func _push(dir: Vector3) -> void: # the stick, held this way
	player.is_left_dragging = dir != Vector3.ZERO
	player.left_touch_id = 5 if dir != Vector3.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	var f: Vector3 = -player.camera.global_basis.z
	f.y = 0.0
	var r: Vector3 = player.camera.global_basis.x
	r.y = 0.0
	player.left_touch_current = player.left_touch_start + Vector2(dir.dot(r.normalized()), -dir.dot(f.normalized())) * 130.0

# Run at the wall that lies `way` of this spot and along it. Gives back how it went.
func _run_wall(what: String, from: Vector3, way: Vector3, picture: bool = false) -> void:
	player.is_locked_on = false
	player.lock_target = null
	player.velocity = Vector3.ZERO
	player.global_position = from
	player.reset_physics_interpolation()
	await _frames(12)
	var eye: Vector3 = player.global_position
	var q := PhysicsRayQueryParameters3D.create(eye, eye + way.normalized() * 70.0)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	for i in range(1, 16):
		if hit.is_empty():
			@warning_ignore("integer_division")
			q.to = eye + way.normalized().rotated(Vector3.UP, 0.12 * float((i + 1) / 2) * (1.0 if i % 2 == 0 else -1.0)) * 70.0
			hit = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		print("WALL %s: none" % what)
		return
	var n: Vector3 = hit["normal"]
	var along: Vector3 = n.cross(Vector3.UP).normalized()
	player.global_position = (hit["position"] as Vector3) + n * 3.5 - along * 1.5
	player.global_position.y = maxf(guest.world.field.at(player.global_position.x, player.global_position.z), -0.8) + 1.0
	player.reset_physics_interpolation()
	await _frames(4)
	var ran: int = 0
	var top: float = 0.0
	var began := Vector3.ZERO
	var ended := Vector3.ZERO
	for i in range(210):
		_push((along * 0.7 - n).normalized() if not player.is_wall_running else (along - n * 0.3).normalized())
		await _frames(1)
		if player.is_wall_running:
			if ran == 0:
				began = player.global_position
			ran += 1
			ended = player.global_position
			top = maxf(top, ended.y)
			if picture and ran == 26:
				_look_from(player.global_position + n * 5.5 - along * 4.5 + Vector3.UP * 0.3, player.global_position + along * 1.2, 62.0, 0.0)
				await _frames(1)
				await _shot("run_" + what)
				_own_cam_off()
		elif ran > 0:
			break
	_push(Vector3.ZERO)
	print("WALL %-9s on it for %.2f s, %.1f m along, up to %.1f m (%s)" % [what, ran / 60.0, began.distance_to(ended), top, player.wall.why])

func _do_wall() -> void: # every kind of wall out there, then blows into one
	await _marks(5.0)
	var m := guest.Map
	var way := Vector3(m.STREET_WAY.x, 0.0, m.STREET_WAY.y)
	var side := Vector3(-way.z, 0.0, way.x)
	var mid := Vector3(m.STREET.x, 1.0, m.STREET.y)
	await _run_wall("street", mid + way * 40.0, side, true)
	await _run_wall("street2", mid - way * 10.0, -side)
	if opt.has("quick"):
		await _hit_wall(mid, way, side)
		return
	await _run_wall("nave", Vector3(0, 1, 5), Vector3(1, 0, 0.3))
	await _run_wall("aqueduct", Vector3(190, 1, -100), Vector3(0.3, 0, -1), true)
	await _run_wall("guard", Vector3(-38, 1, -146), Vector3(-1, 0, 0.1), true)
	await _run_wall("gate", Vector3(18, 1, 340), Vector3(0.5, 0, 1), true)
	await _run_wall("giant", Vector3(196, 1, 165), Vector3(0.2, 0, 1), true)
	await _run_wall("tower", Vector3(262, 1, -270), Vector3(0, 0, -1), true)
	await _run_wall("pillar", Vector3(-160, 1, 22), Vector3(-1, 0, 0.2))
	await _hit_wall(mid, way, side)

func _hit_wall(mid: Vector3, way: Vector3, side: Vector3) -> void:
	player.global_position = mid + way * 40.0
	await _frames(12)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(mid + way * 40.0 + Vector3.UP * 2.0, mid + way * 40.0 + side * 60.0 + Vector3.UP * 2.0, 0xffffffff, [player.get_rid()]))
	if hit.is_empty():
		return
	var n: Vector3 = hit["normal"]
	var along: Vector3 = n.cross(Vector3.UP).normalized()
	var at: Vector3 = hit["position"]
	guest.world.chip(at, n, 0.9, -n)
	guest.world.chip(at + along * 6.0 + Vector3.UP * 1.5, n, 1.6, -n)
	_look_from(at + n * 10.0 - along * 5.0, at + along * 2.5, 58.0, 0.0)
	for i in range(3):
		await _frames(6)
		await _shot("wall_hit%d" % i)
		print("clock %.2f scale %.2f" % [guest.world.clock, Engine.time_scale])
	await _wait(3.0)
	print("clock %.2f scale %.2f" % [guest.world.clock, Engine.time_scale])
	await _shot("wall_after")

func _do_calm() -> void: # for the film (tall picture): two in high grass under the moon, one crossing, then only the wind
	var spot: Vector3 = guest.world.meadow_spot(Vector3(-140.0, 0.0, 96.0), Vector3(-2.5, 0.0, 2.0), 15.0)
	var go := Vector3(guest.Map.MOON_WAY.x, 0.0, guest.Map.MOON_WAY.y)
	var side := Vector3(-go.z, 0.0, go.x)
	await _marks(9.0)
	_rolling = false
	player.global_position = spot + Vector3.UP + side * 0.4
	rival.global_position = Vector3(spot.x, 1.0, spot.z) + go * 8.5 + side * 0.9
	for who in [player, rival]:
		who.reset_physics_interpolation()
	combat.target_stats[rival]["home_pos"] = rival.global_position
	_look_from(spot - go * 4.6 + side * 0.9 + Vector3.UP * 0.8, spot + go * 6.0 + side * 0.6 + Vector3.UP * 3.0, 58.0, 0.0)
	await super._frames(150)
	print("SPOT %s  player %s rival %s" % [spot, player.global_position, rival.global_position])
	_rolling = opt.has("reel")
	for i in range(int(2.0 * 3.6 * 60.0)):
		var k: float = float(i) / 431.0
		_look_from(spot - go * lerpf(4.8, 4.2, k) + side * lerpf(0.95, 0.80, k) + Vector3.UP * lerpf(0.75, 0.95, k), spot + go * 6.0 + side * 0.7 + Vector3.UP * lerpf(2.9, 3.4, k), 58.0, 0.0)
		if i == 200:
			player.toggle_weapon() # he pulls the blades from his back
		await _frames(1)
		if not _rolling and i in [0, 1, 2, 120, 121, 214, 330, 431]:
			await _shot("calm_%03d" % i)

func _do_called() -> void: # the one who is called stands on the land and in the water
	for where in str(opt.get("at", "nave,round_shallow,planet of light")).split(","):
		await _marks(3.0)
		if where == "round_shallow":
			player.global_position = Vector3(-20.0, 1.0, -120.0)
			guest._rival().global_position = Vector3(-24.0, 1.0, -126.0)
			player.reset_physics_interpolation()
			guest._keep_floor()
		else:
			guest.go_to(guest.Map.start(where))
		combat.ai_mode = combat.AIMode.STATIC_BAG
		await _frames(20)
		var one: Node3D = combat.signs.fx.keeper
		var to: Vector3 = combat.signs._place_for(combat)
		one.call_up(combat, to, 0.7)
		await _frames(44)
		one.set_free(12.0)
		for i in range(240):
			await _frames(1)
			if i % 60 == 0 or one.stage == one.STAYS and i % 6 == 0:
				print("  CALLED ", where, " stage ", one.stage, " at ", one.global_position.snappedf(0.01), " land ", snappedf(guest.world.field.at(one.global_position.x, one.global_position.z), 0.01), " deep ", snappedf(one._deep, 0.01), " blows ", one.blows, " landed ", one.landed)
			if i == 60 or one.stage == one.STAYS and one.t < 0.03:
				await _shot("called_%s_%d" % [where.replace(" ", "_"), i])
		one.vanish()

func _do_cross() -> void: # through the ring to the Planet of Light, back, and to the Planet of Dark: he walks, nothing is put there
	for goal in str(opt.get("way", "light,dark")).split(","):
		await _marks(3.0)
		guest.go_to(guest.Map.start(goal + " gate"))
		await _frames(20)
		var g: Node3D = guest.world.gates[0 if goal == "light" else 1]
		player.is_locked_on = false
		player.lock_target = null
		var to: Vector3 = (g.global_position - player.global_position) * Vector3(1, 0, 1)
		player.cam_rot_y = rad_to_deg(atan2(-to.x, -to.z))
		combat.ai_mode = combat.AIMode.STATIC_BAG
		guest._rival().global_position = player.global_position - to.normalized() * 9.0
		await _frames(10)
		await _shot("cross_%s_before" % goal)
		for i in range(260):
			_push((g.global_position - player.global_position) * Vector3(1, 0, 1) if guest.world.plan == "middle" else Vector3.ZERO)
			await _frames(1)
			if i % 40 == 0:
				print("  ", guest.world.plan, " ", player.global_position.snappedf(0.1), " veil ", snappedf(guest._veil_k, 0.01))
			if guest.crossing and guest._veil_k > 0.4 and guest._veil_k < 0.75:
				await _shot("cross_%s_veil" % goal)
			if guest.world.plan != "middle" and not guest.crossing and guest._veil_k <= 0.0:
				break
		_push(Vector3.ZERO)
		print("CROSSED to ", guest.world.plan, " at ", player.global_position.snappedf(0.1), " rival ", guest._rival_at().snappedf(0.1), " floor ", guest._floor.size(), " place ", guest.place)
		await _frames(30)
		await _shot("cross_%s_there" % goal)
		await _frames(60)
		guest._cross(guest.Map.start(guest.world.gates[0].goal))
		await _frames(60)
		print("BACK in ", guest.world.plan, " at ", player.global_position.snappedf(0.1))
		await _shot("cross_%s_back" % goal)
