extends SceneTree

# Stills of the arena alone (two dark figures stand in for the fighters):
#   godot --path . --resolution 1600x900 -s res://world_lab/shots.gd -- <dir> [only=fight,back,...] [set=slider:value+...]
const World := preload("res://world_lab/world.gd")
const EYE: Dictionary = { # from, to, lens
	"fight": [Vector3(0.9, 1.75, 6.6), Vector3(0.0, 2.1, -3.0), 62.0],
	"low": [Vector3(-2.6, 0.55, 5.0), Vector3(1.0, 2.6, -6.0), 58.0],
	"back": [Vector3(-1.0, 1.8, -6.5), Vector3(0.0, 2.6, 4.0), 62.0],
	"left": [Vector3(6.6, 1.7, 1.5), Vector3(-3.0, 2.4, -1.0), 62.0],
	"right": [Vector3(-6.6, 1.7, 0.5), Vector3(3.0, 2.4, -2.5), 62.0],
	"wide": [Vector3(9.0, 7.5, 24.0), Vector3(-2.0, 6.5, -20.0), 64.0],
	"high": [Vector3(-16.0, 24.0, 30.0), Vector3(0.0, 0.0, -10.0), 58.0],
	"shore": [Vector3(3.5, 1.6, -20.5), Vector3(-4.0, 3.6, -50.0), 62.0],
	"grass": [Vector3(-6.2, 0.62, 3.4), Vector3(-8.6, 0.45, -1.5), 46.0],
	"pillar": [Vector3(-9.6, 1.7, 13.2), Vector3(-13.0, 2.2, 10.0), 55.0],
	"sky": [Vector3(0.0, 1.8, 0.0), Vector3(-3.0, 6.0, -10.0), 75.0],
	"map": [Vector3(0.0, 900.0, 60.0), Vector3(0.0, 0.0, 0.0), 62.0],
	"south": [Vector3(20.0, 1.9, 60.0), Vector3(18.0, 14.0, 400.0), 62.0],
	"above": [Vector3(60.0, 46.0, 150.0), Vector3(-40.0, 10.0, -160.0), 62.0],
	"guards": [Vector3(-36.0, 1.6, -140.0), Vector3(-86.0, 14.0, -330.0), 62.0],
	"aqueduct": [Vector3(196.0, 1.7, -58.0), Vector3(170.0, 14.0, -130.0), 66.0],
	"pillars": [Vector3(-168.0, 1.7, 22.0), Vector3(-230.0, 7.0, 16.0), 62.0],
	"street": [Vector3(-119.0, 1.7, 304.0), Vector3(-170.0, 11.0, 220.0), 62.0],
	"fallen": [Vector3(66.0, 1.9, 232.0), Vector3(178.0, 22.0, 246.0), 66.0],
	"fallen2": [Vector3(196.0, 9.0, 150.0), Vector3(180.0, 14.0, 246.0), 62.0],
	"gate": [Vector3(18.0, 1.7, 330.0), Vector3(18.0, 32.0, 400.0), 70.0],
	"through": [Vector3(20.0, 6.0, 470.0), Vector3(10.0, 28.0, 390.0), 60.0],
	"bell": [Vector3(-262.0, 1.6, -166.0), Vector3(-296.0, 11.0, -196.0), 60.0],
	"belfry": [Vector3(-40.0, 1.7, -44.0), Vector3(-104.0, 40.0, -98.0), 66.0],
	"bones": [Vector3(27.0, 1.9, 100.0), Vector3(-14.0, 6.5, 93.0), 62.0],
	"bones2": [Vector3(-48.0, 1.8, 103.0), Vector3(-90.0, 7.0, 118.0), 74.0],
	"bones3": [Vector3(-58.0, 6.0, 168.0), Vector3(-80.0, 5.0, 116.0), 66.0],
	"swords": [Vector3(-240.0, 2.4, 232.0), Vector3(-300.0, 16.0, 290.0), 62.0],
	"swords2": [Vector3(-318.0, 24.0, 296.0), Vector3(-262.0, 14.0, 254.0), 66.0],
	"stair": [Vector3(34.0, 1.7, -160.0), Vector3(84.0, 20.0, -228.0), 66.0],
	"stair_top": [Vector3(97.0, 33.0, -240.5), Vector3(150.0, 38.0, -306.0), 66.0],
	"wheel": [Vector3(70.0, 1.6, 78.0), Vector3(96.0, 9.0, 112.0), 62.0],
	"tower": [Vector3(210.0, 1.6, -240.0), Vector3(262.0, 40.0, -318.0), 62.0]}
var opt: Dictionary = {"only": "fight,back,left,wide", "set": ""}
var world: Node3D
var cam: Camera3D
var dir: String = "/tmp/lab"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	for i in range(1, args.size()):
		opt[args[i].get_slice("=", 0)] = args[i].substr(args[i].find("=") + 1)
	root.msaa_3d = Viewport.MSAA_4X
	_main.call_deferred()

func _main() -> void:
	world = World.new()
	world.plan = opt.get("plan", "middle") # plan=light, plan=dark: the other worlds, with only=planet
	world.phone = opt.get("phone", "0") == "1"
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.far = 2500.0
	root.add_child(cam)
	cam.make_current()
	for pair in str(opt["set"]).split("+", false):
		world.tune(pair.get_slice(":", 0), float(pair.get_slice(":", 1)))
	for x in [[0.0, 0.0, 2.2], [0.3, 0.0, -2.8]]:
		var man := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = 0.28
		c.height = 1.85
		man.mesh = c
		man.position = Vector3(x[0], 0.92, x[2])
		man.material_override = world.void_mat
		root.add_child(man)
	world.stand(0, Vector3(0, 0, 2.2))
	world.stand(1, Vector3(0.3, 0, -2.8))
	await _takes()
	quit()

func _takes() -> void:
	for key in str(opt["only"]).split(","):
		if has_method("_do_" + key):
			await call("_do_" + key)
			continue
		var e: Array = EYE[key]
		cam.fov = e[2]
		cam.look_at_from_position(e[0], e[1])
		await _save(key)

func _save(shot: String, frames: int = 3) -> void:
	for i in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/w_%s.png" % [dir, shot])
	print("SHOT %s calls %d tris %d" % [shot, RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])

func _pass(seconds: float) -> void:
	for i in range(int(seconds * 60.0)):
		world.step(1.0 / 60.0)

func _eye(a: Vector3, b: Vector3, lens: float) -> void:
	cam.fov = lens
	cam.look_at_from_position(a, b)

func _do_heavy() -> void: # a heavy blow in the grass, then what is left of it
	_eye(Vector3(4.2, 1.7, 5.6), Vector3(-0.6, 0.9, -2.6), 56.0)
	world.hit(Vector3(0.3, 1.0, -2.8), Vector3(0.2, 0, -1), 1.0)
	_pass(0.16)
	await _save("heavy_1", 1)
	_pass(0.3)
	await _save("heavy_2", 1)
	_pass(3.0)
	await _save("heavy_3", 1)

func _do_giant() -> void: # a giant spell: a hole, a pillar down
	_eye(Vector3(-3.5, 2.6, 9.5), Vector3(6.0, 2.2, -5.0), 62.0)
	world.hit(Vector3(8.0, 0.5, -7.0), Vector3(1, 0, -0.6), 2.0, 20.0)
	_pass(0.35)
	await _save("giant_1", 1)
	_pass(0.6)
	await _save("giant_2", 1)
	_pass(2.0)
	await _save("giant_3", 1)
	_pass(9.0)
	_eye(Vector3(2.4, 2.4, -3.2), Vector3(8.0, -0.6, -7.2), 60.0)
	await _save("giant_4", 1)

func _do_edge() -> void: # from where the fight ends, outward
	for i in range(3):
		var a: float = TAU * (float(i) + 0.12) / 3.0
		var o := Vector3(sin(a), 0, cos(a))
		_eye(o * 27.0 + Vector3.UP * 1.7, o * 45.0 + Vector3.UP * 1.5, 75.0)
		await _save("edge_%d" % i, 1)

func _do_lamp() -> void: # the light of a blast on what stands round it
	_eye(Vector3(-4.0, 1.7, 7.0), Vector3(-10.5, 1.8, -2.0), 62.0)
	world.lamp(0, Vector3(-8.5, 1.1, 1.0), 10.0, Color(1.0, 0.82, 0.4), Color(0.95, 0.22, 0.05))
	world.lamp(1, Vector3(0.0, 1.1, -9.0), 6.0, Color(0.8, 0.96, 1.0), Color(0.1, 0.45, 0.95))
	await _save("lamp", 1)
	world.lamp(0, Vector3.ZERO, 0.0)
	world.lamp(1, Vector3.ZERO, 0.0)

func _do_dash() -> void:
	_eye(Vector3(-5.5, 1.6, 4.8), Vector3(5.0, 0.6, -2.5), 60.0)
	world.dash(Vector3(-4, 0, 1.5), Vector3(9, 0, -1.5))
	_pass(0.2)
	await _save("dash", 1)

func _do_animals() -> void:
	var h: Vector3 = world.life.hares[0].at
	_eye(h + Vector3(1.5, 0.75, 1.3), h + Vector3(0, 0.32, 0), 40.0)
	world.life.hares[0].state = 1
	world.life.hares[0].wait = 9.0
	_pass(0.6)
	await _save("hare", 1)
	world.life._bolt(world.life.hares[0], h + Vector3(3, 0, 0))
	_pass(0.5)
	h = world.life.hares[0].at
	_eye(h + Vector3(2.0, 0.9, 1.9), h + Vector3(0, 0.35, 0), 44.0)
	await _save("hare_run", 1)
	var s: Vector3 = world.life.stag["home"]
	_eye(s + Vector3(5.2, 1.2, 3.6), s + Vector3(0, 1.75, 0.2), 38.0)
	await _save("stag", 1)
	world.hit(Vector3(-6, 1, -8), Vector3(0, 0, -1), 1.0)
	_pass(1.1)
	_eye(Vector3(3, 1.6, 2), Vector3(-12, 6.5, -14), 62.0)
	await _save("crows", 1)

func _do_page() -> void: # the giant spell that takes the colour away, and its return
	world.heal()
	_eye(Vector3(3.4, 1.7, 9.0), Vector3(-1.5, 2.6, -8.0), 60.0)
	world.hit(Vector3(0, 0.5, -7), Vector3(0, 0, -1), 1.8, 18.0)
	_pass(0.15)
	await _save("page_0")
	_pass(0.22)
	await _save("page_1")
	_pass(0.09)
	await _save("page_2")

func _do_herons() -> void: # they stand, and they rise
	_eye(Vector3(-22.0, 1.4, -150.0), Vector3(-46.0, 2.6, -182.0), 50.0)
	world.travel(cam.global_position, true)
	world.life.lens = cam.global_position
	world.flock.settle(Vector3(-40.0, 0, -172.0))
	_pass(0.5)
	await _save("herons_1")
	world.flock._rise(cam.global_position)
	_pass(1.5)
	await _save("herons_2")
	_pass(1.6)
	await _save("herons_3")

func _do_beast() -> void: # the dragon: far out, then in the deep of the north lake from three places, then its head from close by
	var dragon: Node3D = world.flock.dragon
	_eye(Vector3(60.0, 1.7, -110.0), Vector3(20.0, 30.0, -400.0), 55.0)
	world.travel(cam.global_position, true)
	dragon.pass_by(2.0)
	for i in range(2):
		dragon.t = 9.0 + 6.0 * float(i)
		await _save("beast_far_%d" % i)
	var deep := Vector3(world.Places.Map.DEEP.x, 0.0, world.Places.Map.DEEP.y)
	for e in [["shore", Vector3(24.0, 1.7, -236.0), 24.0, 62.0], ["nave", Vector3(20.0, 1.7, -60.0), 20.0, 40.0], ["stair", Vector3(98.0, 34.0, -243.0), 46.0, 70.0]]:
		_eye(e[1], deep + Vector3.UP * float(e[2]), e[3])
		world.travel(cam.global_position, true)
		world.life.lens = cam.global_position
		dragon.rise()
		for k in ([0.45, 0.8, 1.1, 1.5] if e[0] == "shore" else [1.1]):
			dragon.t = 0.0
			var until: float = (dragon._hold - 40.0) / 24.0 + 3.33 + dragon._WAIT * 0.5
			dragon.t = until * float(k)
			for q in range(40): # let the chains settle
				dragon._pose(0.03)
			await _save("beast_%s_%d" % [e[0], int(float(k) * 100.0)])
	dragon.watched = deep + Vector3(-160.0, 0.0, 120.0)
	world.life.lens = dragon.watched
	dragon.rise()
	dragon.t = (dragon._hold - 40.0) / 24.0 + 3.33 + dragon._WAIT * 0.55
	for q in range(60):
		dragon._pose(0.03)
	var h: Transform3D = dragon.head.global_transform
	for e in [["front", Vector3(22.0, -2.0, -46.0), 46.0], ["side", Vector3(46.0, 5.0, -10.0), 46.0], ["back", Vector3(-34.0, 22.0, 30.0), 52.0]]:
		_eye(h * (e[1] as Vector3), h * Vector3(0, 2.0, -8.0), e[2])
		await _save("beast_head_%s" % e[0])

func _do_cost() -> void: # what every kind of drawing costs, by its shader: triangles and draw calls with all of it, then without one kind at a time
	for view in [["fight", Vector3(1.2, 1.9, 9.0), Vector3(0.0, 2.2, -10.0)], ["street", Vector3(-126.0, 1.9, 293.0), Vector3(-168.0, 5.0, 224.0)], ["south", Vector3(18.0, 1.9, 312.0), Vector3(18.0, 9.0, 398.0)]]:
		_eye(view[1], view[2], 60.0)
		world.travel(cam.global_position, true)
		_pass(0.2)
		world.set_process(false)
		var all: Vector2i = await _count()
		print("COST %-8s everything %d calls, %d triangles" % [view[0], all.x, all.y])
		var kinds: Dictionary = {}
		for n in world.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			var m := g.material_override as ShaderMaterial
			if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
				m = (g as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
			var k: String = ("" if g.material_override != null else "far_") + m.shader.resource_path.get_file().get_basename() if m != null and m.shader != null else "other"
			if g.visible:
				kinds.get_or_add(k, []).append(g)
		for k in kinds:
			for g in kinds[k]:
				g.layers = 0
			var left: Vector2i = await _count()
			for g in kinds[k]:
				g.layers = 1
			print("     %-14s %4d calls %8d triangles" % [k, all.x - left.x, all.y - left.y])

func _count() -> Vector2i:
	for i in range(4):
		await process_frame
	return Vector2i(int(RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME) + RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)),
		int(RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) + RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)))

func _do_felled() -> void: # a pillar goes down, and its shadow with it
	_eye(Vector3(3.0, 5.0, 20.0), Vector3(-6.0, 1.0, 2.0), 62.0)
	await _save("felled_0")
	world.hit(Vector3(-11.5, 1.0, 10.0), Vector3(-1, 0, 0), 1.6)
	_pass(4.0)
	await _save("felled_1")

func _do_time() -> void: # how long one picture takes on this machine; only good for comparing two ways of drawing
	for view in ["fight", "guards", "street"]:
		var e: Array = EYE[view]
		_eye(e[0], e[1], e[2])
		world.travel(cam.global_position, true)
		for i in range(4):
			await process_frame
		var began: int = Time.get_ticks_usec()
		for i in range(12):
			await process_frame
		print("TIME %-8s %.0f ms a picture" % [view, (Time.get_ticks_usec() - began) / 12000.0])

func _spent(n: int) -> float: # ms a picture, the quickest of a few
	var best: float = 1.0e9
	for i in range(n + 2):
		var began: int = Time.get_ticks_usec()
		await process_frame
		if i > 1:
			best = minf(best, (Time.get_ticks_usec() - began) / 1000.0)
	return best

func _do_pixels() -> void: # every kind of drawing alone on the picture, at full and at half size: what its points cost and what its pixels cost (this machine; only good for comparing)
	var big: Vector2i = root.size
	for view in str(opt.get("views", "fight,guards,street")).split(","):
		var e: Array = EYE[view]
		_eye(e[0], e[1], e[2])
		world.travel(cam.global_position, true)
		_pass(0.2)
		world.set_process(false)
		var kinds: Dictionary = {}
		for n in world.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			var m := g.material_override as ShaderMaterial
			if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
				m = (g as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
			if g.is_visible_in_tree():
				kinds.get_or_add(m.shader.resource_path.get_file().get_basename() if m != null and m.shader != null else "other", []).append(g)
		var line: Dictionary = {}
		for scale_now in [1.0, 0.5]:
			root.scaling_3d_scale = scale_now
			line.get_or_add("everything", []).append(await _spent(4))
			for k in kinds:
				for g in kinds[k]:
					g.layers = 0
			var none: float = await _spent(4)
			line.get_or_add("nothing", []).append(none)
			for k in kinds:
				for g in kinds[k]:
					g.layers = 1
				line.get_or_add(k, []).append(await _spent(4) - none)
				for g in kinds[k]:
					g.layers = 0
			for k in kinds:
				for g in kinds[k]:
					g.layers = 1
		root.scaling_3d_scale = 1.0
		for k in line:
			var full: float = line[k][0]
			var half: float = line[k][1]
			print("PIXELS %-7s %-16s %7.1f ms   pixels %7.1f   points %6.1f" % [view, k, full, (full - half) / 0.75, full - (full - half) / 0.75])
	root.size = big

func _do_cpu() -> void: # what the arena asks of the processor in every picture
	_eye(EYE["fight"][0], EYE["fight"][1], 60.0)
	world.travel(cam.global_position, true)
	_pass(1.0)
	for part in [["all of it", func() -> void: world.step(1.0 / 60.0)], ["animals", func() -> void: world.life.step(1.0 / 60.0)], ["flock", func() -> void: world.flock.step(1.0 / 60.0)], ["stones", func() -> void: world.broken.step(1.0 / 60.0)],
			["sound", func() -> void: world.sound.step(1.0 / 60.0)], ["travel", func() -> void: world.travel(cam.global_position)]]:
		var began: int = Time.get_ticks_usec()
		for i in range(300):
			part[1].call()
		print("CPU %-10s %.3f ms" % [part[0], (Time.get_ticks_usec() - began) / 300000.0])
	var t0: int = Time.get_ticks_usec()
	for i in range(100): # a dash of 100 m through new squares
		world.travel(cam.global_position + Vector3(0, 0, float(i)))
	print("CPU running    %.3f ms a metre" % [(Time.get_ticks_usec() - t0) / 100000.0])
	t0 = Time.get_ticks_usec()
	world.hit(Vector3(0, 0.5, 60), Vector3.UP, 1.6)
	print("CPU a crater   %.1f ms" % [(Time.get_ticks_usec() - t0) / 1000.0])

# Somebody runs through the lake, turns, stands, and a heavy blow falls beside him: what the water does.
# The dragon comes up, second by second, with the water worked out all the way: when it breaks through, how it looks and roars, how it goes down.
func _do_rise() -> void:
	world.set_process(false)
	var deep := Vector3(world.Places.Map.DEEP.x, 0.0, world.Places.Map.DEEP.y)
	_eye(Vector3(58.0, 2.4, -272.0), deep + Vector3(-8.0, 11.0, 0.0), 46.0)
	world.travel(cam.global_position, true)
	world.life.lens = cam.global_position
	var dragon: Node3D = world.flock.dragon
	dragon.rise()
	var last: float = -50.0
	var ups: int = 0
	var due: Array = []
	var roars: bool = false
	while dragon.t < 34.0:
		world.step(1.0 / 40.0)
		var y: float = dragon._way[0].y
		var at: float = dragon.t
		if last < -6.0 and y >= -6.0 and at > 1.0:
			ups += 1
			for q in ([0.15, 0.55, 1.1] if ups == 1 else [0.0, 0.35, 0.8, 1.5]):
				due.append([at + float(q), "up%d_%03d" % [ups, int(float(q) * 100.0)], 0])
		if last > 0.0 and y <= 0.0:
			due.append([at + 0.25, "down%d" % ups, 0])
		if dragon.doing == "roar" and not roars:
			roars = true
			for q in [0.05, 0.9, 1.25, 2.2, 3.4]:
				due.append([at + float(q), "roar_%03d" % int(float(q) * 100.0), 1])
		last = y
		var shot: bool = false
		for d in due.duplicate():
			if at >= float(d[0]):
				due.erase(d)
				shot = true
				get_root().disable_3d = false
				var was: Transform3D = cam.global_transform
				if d[2] == 1:
					var h: Transform3D = dragon.head.global_transform
					_eye(h * Vector3(30.0, -4.0, -44.0), h * Vector3(0, -1.0, -10.0), 44.0)
				await _save("rise_" + str(d[1]), 1)
				cam.global_transform = was
				cam.fov = 46.0
				get_root().disable_3d = true
		if not shot:
			await process_frame
	get_root().disable_3d = false
	world.set_process(true)

func _do_round() -> void: # the round in the deep and the way to it
	for e in [["way", Vector3(82.0, 3.4, -262.0), Vector3(92.0, 6.0, -338.0), 62.0], ["on", Vector3(90.0, 2.2, -319.0), Vector3(93.0, 8.0, -366.0), 66.0], ["stair", Vector3(112.0, 33.0, -258.0), Vector3(92.0, 0.0, -338.0), 60.0], ["back", Vector3(104.0, 6.0, -352.0), Vector3(84.0, 1.0, -326.0), 66.0]]:
		_eye(e[1], e[2], e[3])
		world.travel(cam.global_position, true)
		_pass(0.2)
		await _save("round_" + str(e[0]))

func _do_face() -> void: # its face from very near, as somebody sees it who stands before it
	var dragon: Node3D = world.flock.dragon
	var deep := Vector3(world.Places.Map.DEEP.x, 0.0, world.Places.Map.DEEP.y)
	dragon.watched = deep + Vector3(-160.0, 0.0, 120.0)
	world.life.lens = dragon.watched
	dragon.rise()
	dragon._said = 9
	dragon.t = (dragon._hold - 40.0) / 24.0 + 3.33 + dragon._WAIT * 0.55
	for a in ["", "roar"]:
		if a != "":
			dragon.act(a)
		for q in range(50):
			dragon._pose(0.03)
		var h: Transform3D = dragon.head.global_transform
		for e in [["front", Vector3(0.0, 2.0, -44.0), 44.0], ["low", Vector3(6.0, -3.0, -42.0), 50.0], ["near", Vector3(17.0, 2.0, -24.0), 50.0]]:
			_eye(h * (e[1] as Vector3), h * Vector3(0, -0.5, -16.0), e[2])
			await _save("face_%s_%s" % [e[0], a if a != "" else "calm"])

func _do_wade() -> void:
	world.set_process(false)
	var from := Vector3(-30.0, -0.6, -150.0)
	for n in range(150):
		var k: float = float(n) / 60.0
		var at: Vector3 = from + Vector3(minf(k, 1.6) * 6.5 - 5.0, 0.0, 1.6 * sin(minf(k, 1.6) * 2.2))
		at.y = maxf(world.field.at(at.x, at.z), -0.85)
		world.stand(0, at)
		world.stand(1, from + Vector3(9.0, 0.0, -3.0))
		cam.fov = 60.0
		cam.look_at_from_position(from + Vector3(1.0, 2.3, 7.0), from + Vector3(0.0, 0.4, 0.0))
		if n == 118:
			world.hit(from + Vector3(1.0, 0.2, 0.5), Vector3.DOWN, 1.0)
		world.step(1.0 / 60.0)
		if OS.has_environment("WAVES") and n % 20 == 0:
			await RenderingServer.frame_post_draw
			var img: Image = world.waves[0].texture().get_image()
			var lo := Color(9, 9, 9, 9)
			var hi := Color(-9, -9, -9, -9)
			for y in range(0, 256, 3):
				for x in range(0, 256, 3):
					var c: Color = img.get_pixel(x, y)
					lo = Color(minf(lo.r, c.r), minf(lo.g, c.g), minf(lo.b, c.b), minf(lo.a, c.a))
					hi = Color(maxf(hi.r, c.r), maxf(hi.g, c.g), maxf(hi.b, c.b), maxf(hi.a, c.a))
			print("WAVES ", n, " format ", img.get_format(), " ", lo, " ", hi, " ", world.waves[0].window())
		if n in [40, 80, 116, 124, 132, 148]:
			await _save("wade_%d" % n, 1)
		else:
			await process_frame
	world.set_process(true)

func _do_planet() -> void: # the two other worlds
	var eyes: Array = [
		["start", Vector3(0.9, 1.8, 128.0), Vector3(0.0, 9.0, 60.0), 66.0], ["side", Vector3(-9.0, 1.7, 40.0), Vector3(-70.0, 8.0, -20.0), 66.0],
		["far", Vector3(3.0, 1.8, -150.0), Vector3(0.0, 26.0, -330.0), 70.0], ["back", Vector3(3.0, 1.7, 90.0), Vector3(0.0, 7.0, 140.0), 62.0],
		["above", Vector3(-40.0, 60.0, 150.0), Vector3(0.0, 0.0, -60.0), 66.0], ["out", Vector3(150.0, 2.0, -60.0) if world.plan == "light" else Vector3(8.0, 1.6, 20.0), Vector3(190.0, 4.0, -120.0) if world.plan == "light" else Vector3(-20.0, 10.0, -20.0), 66.0]]
	for e in eyes:
		if opt.has("eye") and not str(e[0]) in str(opt["eye"]).split(","):
			continue
		_eye(e[1], e[2], e[3])
		world.travel(cam.global_position, true)
		_pass(0.2)
		await _save("%s_%s" % [world.plan, e[0]])

func _do_rings() -> void: # the two gates beside the nave
	for e in [["light", Vector3(97.0, 1.9, -36.0), Vector3(118.0, 5.6, -43.0), 62.0], ["dark", Vector3(-82.0, 1.9, 11.0), Vector3(-104.0, 5.6, 15.0), 62.0], ["nave", Vector3(0.0, 2.2, 8.0), Vector3(-60.0, 9.0, 10.0), 66.0], ["nave2", Vector3(0.0, 2.2, 8.0), Vector3(60.0, 9.0, -16.0), 66.0]]:
		_eye(e[1], e[2], e[3])
		world.travel(cam.global_position, true)
		_pass(0.2)
		await _save("rings_" + str(e[0]))
