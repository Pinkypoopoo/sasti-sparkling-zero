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
	"sky": [Vector3(0.0, 1.8, 0.0), Vector3(-3.0, 6.0, -10.0), 75.0]}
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
	for key in str(opt["only"]).split(","):
		if has_method("_do_" + key):
			await call("_do_" + key)
			continue
		var e: Array = EYE[key]
		cam.fov = e[2]
		cam.look_at_from_position(e[0], e[1])
		await _save(key)
	quit()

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
