extends "res://loop_lab/loop_test.gd"

# Pictures of the loop boss (needs a screen or a software renderer), and what the pile costs to draw.
#   mode=strip only=reap,slam step=5: one sheet of small pictures per move, every so many ticks, to judge how it moves (loop_jank.gd measures the same)
#   godot --path . --resolution 1600x900 --fixed-fps 60 -s res://loop_lab/loop_film.gd -- mode=moves|ideas|end|cost dir=<folder> [tier=4]
#   mode=show is his moves one after the other for a film (add --write-movie), always the same, so an old and a new version can be laid side by side
#   film: add --write-movie <file.avi> and mode=film part=a|b; CLIP_START and CLIP_END in the output are its first and last picture
var full := Vector2i.ZERO
var eye: Camera3D = null
var from := Vector3.ZERO
var to := Vector3.ZERO

func _small(on: bool) -> void: # nobody looks while it waits
	root.disable_3d = on
	if opt["mode"] != "film":
		root.size = Vector2i(128, 72) if on else full

func _shot(what: String) -> void:
	_small(false)
	for _i in range(3):
		if eye != null and eye.is_inside_tree():
			eye.make_current()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [opt.get("dir", "user:/"), what])
	print("SHOT " + what)
	_small(true)

func _see(p_from: Vector3, p_to: Vector3, fov: float = 50.0) -> void:
	if eye == null:
		eye = Camera3D.new()
		root.add_child(eye)
	eye.fov = fov
	eye.global_position = p_from
	eye.look_at(p_to)
	eye.make_current()

func _own_view() -> void:
	if eye != null:
		eye.queue_free()
		eye = null
	lab.player.camera.make_current()

func _main() -> void:
	full = root.size
	_small(true)
	while not lab.ready_now:
		await process_frame
	await _till(func() -> bool: return lab.part == "fight", 2.0)
	lab.keeper._rng.seed = 5
	match opt["mode"]:
		"moves":
			await _moves()
		"strip":
			for m in str(opt["only"]).split(","):
				await _strip(m)
		"ideas":
			await _show_ideas()
		"end":
			await _show_end()
		"cost":
			await _draw_cost()
		"film":
			await _film()
		"show":
			await _show()
	quit()

const PLACE := Vector3(-6.0, 0.0, 9.0) # an open floor

func _moves() -> void:
	var k: Node = lab.keeper
	k.on = false
	lab.studio.visible = false
	for row: Array in [["reap", [0.72, 0.90, 1.05]], ["slam", [0.85, 1.02, 1.5]], ["thrust", [0.68, 0.80]], ["swat", [0.32, 0.45]], ["whirl", [0.55, 0.75, 1.1]], ["parried", [0.3]], ["kneel", [1.0]], ["", [0.0]]]:
		k.stop_move()
		k.place(PLACE, PI)
		lab.player.revive(PLACE + k.ahead() * 3.4 + Vector3.UP * 0.9)
		for _i in range(20):
			await physics_frame
		if row[0] != "":
			k.begin(row[0])
		var n: int = 0
		for at: float in row[1]:
			await _till(func() -> bool: return k.t >= at, 3.0)
			_see(k.pos + Vector3(5.6, 1.7, 1.8), k.pos + Vector3(0.0, 1.5, 1.4))
			await _shot("m_%s%d" % [row[0], n])
			n += 1

func _strip(what: String) -> void:
	var k: Node = lab.keeper
	k.on = false
	k.stop_move()
	k.place(PLACE, PI)
	lab.studio.visible = false
	lab.hud.visible = what == "death"
	lab.player.revive(PLACE + k.ahead() * 3.4 + Vector3.UP * 0.9)
	lab.player.p5_camera_override = true
	for _i in range(40):
		await physics_frame
	if what == "walk":
		k.on = true
		k.pause_s = 99.0
		lab.player.global_position = PLACE + k.ahead() * 9.0 + Vector3.UP * 0.9
	elif what == "death":
		lab.on_you_die()
	else:
		k.begin(what)
	var small: Array[Image] = []
	var wide: Vector2i = full
	var step: int = int(opt.get("step", "5"))
	root.size = wide
	for n in range(int(opt.get("many", "24"))):
		var side: float = 1.0 if opt.get("side", "r") == "r" else -1.0
		if what != "death": # that one has its own lens
			_see(PLACE + Vector3(7.6 * side, 1.9, 3.4), PLACE + Vector3(0.0, 1.8, 1.7), 50.0)
		root.disable_3d = false
		for _i in range(2): # the ticks go on while it draws, so these are part of the step
			await process_frame
		await RenderingServer.frame_post_draw
		small.append(root.get_texture().get_image())
		root.disable_3d = true
		for _i in range(step - 2):
			await process_frame
	var across: int = int(opt.get("across", "8"))
	@warning_ignore("integer_division")
	var sheet := Image.create(wide.x * across, wide.y * ((small.size() + across - 1) / across), false, Image.FORMAT_RGB8)
	for n in range(small.size()):
		small[n].convert(Image.FORMAT_RGB8)
		@warning_ignore("integer_division")
		sheet.blit_rect(small[n], Rect2i(Vector2i.ZERO, wide), Vector2i(wide.x * (n % across), wide.y * (n / across)))
	sheet.save_png("%s/strip_%s.png" % [opt.get("dir", "user:/"), what])
	print("SHOT strip_" + what)

func _show() -> void:
	var k: Node = lab.keeper
	var p: CharacterBody3D = lab.player
	lab.studio.visible = false
	lab.hud.visible = false
	p.p5_camera_override = true
	k.on = true
	k.pause_s = 99.0
	k.place(PLACE + Vector3(0, 0, -7.0), PI)
	p.revive(PLACE + Vector3(0, 0.9, 3.4))
	var at: Vector3 = k.pos
	root.size = full
	root.disable_3d = false
	print("CLIP_START %d" % Engine.get_process_frames())
	for row: Array in [["", 2.3], ["reap", 2.2], ["slam", 2.5], ["thrust", 2.0], ["", 0.9], ["whirl", 2.1], ["parried", 1.4], ["kneel", 2.8]]:
		if row[0] != "":
			k.begin(row[0])
			k.struck = true
			k.chain = false
		for _i in range(int(float(row[1]) * 60.0)):
			k.pause_s = 99.0
			p.velocity = Vector3.ZERO
			at = at.lerp(k.pos, 0.05)
			_see(at + Vector3(6.6, 1.5, 3.6), at + Vector3(0.0, 1.75, 1.2), 50.0)
			await physics_frame
	print("CLIP_END %d" % Engine.get_process_frames())

func _die(times: int) -> void:
	lab.rules["first_scene_s"] = 1.0
	lab.rules["next_scene_s"] = 1.0
	for _i in range(times):
		await _till(func() -> bool: return lab.part == "fight", 9.0)
		lab.on_you_die()
		await _till(func() -> bool: return lab.part == "fight", 9.0)

func _show_ideas() -> void:
	var k: Node = lab.keeper
	var p: CharacterBody3D = lab.player
	k.pause_s = 99.0
	for idea in lab.IDEAS:
		lab.rules[idea[0]] = 1.0
	await _die(4)
	k.on = true
	k.pause_s = 99.0
	for _i in range(90):
		await physics_frame
	var i: int = lab.pile.near(lab.pile.at(3), 9.0)
	p.global_position = lab.pile.at(i) + Vector3(0.9, 0.8, 0.9)
	for _i in range(40):
		await physics_frame
	await _shot("i_blades")
	_see(lab.pile.at(i) + Vector3(2.0, 1.5, -1.6), lab.pile.at(i) + Vector3.UP * 0.3)
	await _shot("i_planted")
	_own_view()
	lab.hud.menu = true
	await _shot("i_menu")
	lab.hud.menu = false
	lab.act()
	for _i in range(14):
		await physics_frame
	await _shot("i_pulled")
	i = lab.pile.near(p.global_position, 9.0)
	p.global_position = lab.pile.at(i) + Vector3(0.6, 0.8, 0.4)
	await physics_frame
	while not lab.offer().is_empty() and str(lab.offer()[0]) == "pull":
		lab.act()
		await physics_frame
	lab.act()
	for _i in range(30):
		await physics_frame
	await _shot("i_shield")
	lab.act()
	for _i in range(6):
		await physics_frame
	await _shot("i_hurled")
	await _till(func() -> bool: return k.move == "", 4.0)
	k.pause_s = 99.0
	k.held = lab.pile.near(k.pos, 9.0)
	k.place(lab.pile.at(k.held) * Vector3(1, 0, 1) + Vector3(0, 0, -0.8), PI)
	p.global_position = k.pos + k.ahead() * 7.0 + Vector3.UP * 0.9
	k.begin("hurl")
	await _till(func() -> bool: return k.t > 1.05, 3.0)
	await _shot("i_hurl")
	await _till(func() -> bool: return k.move == "", 4.0)
	for _i in range(60):
		await physics_frame
	k.pause_s = 0.0
	lab._play_dead(true)
	await _till(func() -> bool: return k.move == "inspect" and k.t > 2.6, 12.0)
	await _shot("i_dead")
	_see(k.pos + Basis(Vector3.UP, k.yaw) * Vector3(3.6, 1.7, -3.2), k.pos + Vector3.UP * 1.7)
	await _shot("i_inspect")

func _show_end() -> void:
	var k: Node = lab.keeper
	k.pause_s = 99.0
	await _die(7)
	k.on = true
	k.pause_s = 99.0
	for _i in range(40):
		await physics_frame
	await _shot("e_pile")
	lab.combat.target_stats[k.td]["hp"] = 1.0
	for at: float in [1.2, 2.62, 4.1, 5.2, 7.6]:
		await _till(func() -> bool: return lab.part == "end" and lab.part_s >= at, 5.0)
		await _shot("e_%d" % roundi(at * 100.0))

# Draw calls and triangles of the whole picture with more and more bodies in view.
func _draw_cost() -> void:
	lab.keeper.on = false
	lab.player.p5_camera_override = true
	_see(PLACE + Vector3(0.0, 0.38, 1.0) * float(opt.get("away", "11")), PLACE)
	lab.pile.hang(true) # the newest body, in full detail
	lab.pile.hang_at(PLACE + Vector3(0, 1.4, 0), Basis.IDENTITY)
	root.disable_3d = false
	for _i in range(4):
		await process_frame
	print("  one body in full detail: %d draw calls   %d triangles" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	lab.pile.clear()
	var rows: Array[String] = []
	for want: int in [0, 1, 5, 10, 20, 40, 80, 160]:
		while lab.pile.bodies.size() < want:
			var n: int = lab.pile.bodies.size()
			var ring: float = 1.2 + 0.075 * n
			lab.pile.add(Transform3D(Basis(Vector3.UP, n * 1.1), PLACE + Vector3(sin(n * 2.4) * ring, 0.6 + (n % 4) * 0.4, cos(n * 2.4) * ring)), n % 4, Vector3.ZERO, Vector3.ZERO, n % 3 == 0)
		await _till(func() -> bool: return lab.pile.bodies.all(func(b: Dictionary) -> bool: return b["rb"].sleeping or b["rb"].freeze), 8.0)
		_see(PLACE + Vector3(0.0, 0.38, 1.0) * float(opt.get("away", "11")), PLACE)
		root.disable_3d = false # the counts below are of a drawn picture
		for _i in range(4):
			await process_frame
		var cpu: float = 0.0
		for _i in range(20):
			var t0: int = Time.get_ticks_usec()
			lab.pile._draw()
			cpu += float(Time.get_ticks_usec() - t0) / 1000.0 / 20.0
		rows.append("%4d bodies   %3d draw calls   %7d triangles   placing them %.2f ms" % [want, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), cpu])
		if want in [10, 40, 160] and opt.has("dir"):
			await _shot("c_%d" % want)
		root.disable_3d = true
	for r in rows:
		print("  " + r)

# part=a: he comes, you trade blows, your first death and waking. part=b: the seventh life, one more death over the pile, and the end.
func _film() -> void:
	var k: Node = lab.keeper
	lab.studio.modulate.a = 0.0 # no buttons in the picture
	if opt.get("part", "a") == "b":
		k.pause_s = 99.0
		await _die(6)
		k.hp = k.hp_max * 0.4
		k._write_health()
		lab.rules["next_scene_s"] = 3.1
		k.on = true
		k.pause_s = 0.3
	_small(false)
	print("CLIP_START %d" % Engine.get_process_frames())
	var before: int = lab.deaths
	await _play_for(6.0 if before == 0 else 4.0)
	lab.player.hp = 40.0
	for _i in range(60 * 12):
		if lab.deaths > before:
			break
		await _play_for(0.0)
	await _till(func() -> bool: return lab.part == "fight", 9.0)
	await _play_for(2.5 if before == 0 else 3.0)
	if before > 0:
		k.hp = 30.0
		k._write_health()
		for _i in range(60 * 10):
			if lab.part == "end":
				break
			lab.player.hp = lab.player.max_hp
			await _play_for(0.0)
		await _till(func() -> bool: return lab.part_s > 9.4, 11.0)
	print("CLIP_END %d" % Engine.get_process_frames())

func _play_for(seconds: float) -> void:
	for _i in range(maxi(1, int(seconds * 60.0))):
		if lab.part == "fight":
			_play()
		else:
			_let_go()
		await physics_frame
