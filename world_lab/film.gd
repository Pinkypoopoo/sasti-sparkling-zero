extends "res://world_lab/shots.gd"

# The calm film of the country, tall, for a phone held upright. Every shot is one slow glide; the pictures are drawn one after another, so it does not matter
# how long each takes.
#   godot --path . --resolution 1080x1920 --fixed-fps 60 --audio-driver Dummy -s res://world_lab/film.gd -- <dir> only=<shot>,<shot> [still=1] [from=picture] [to=picture]
# still=1 draws only three pictures of each shot. The shot with the two fighters is in fight_shots.gd (reel).
const BAR: float = 3.6 # s, one bar of the music
const SHOTS: Dictionary = { # bars, eye from, eye to, looks at from, to, lens from, to, seconds of life before it begins
	"01_grass": [1.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 64.0, 64.0, 6.0],
	"02_guards": [1.0, Vector3(-37.0, 1.15, -126.0), Vector3(-39.8, 1.5, -136.5), Vector3(-73.0, 27.0, -270.0), Vector3(-76.0, 30.0, -280.0), 66.0, 66.0, 5.0],
	"03_pillars": [1.0, Vector3(-194.2, 1.5, 27.0), Vector3(-198.8, 1.7, 27.0), Vector3(-222.0, 8.5, -16.0), Vector3(-227.0, 8.5, -16.0), 68.0, 68.0, 9.0],
	"04_herons": [1.5, Vector3(-29.0, 1.15, -146.0), Vector3(-30.0, 1.5, -147.6), Vector3(-36.5, 5.0, -172.0), Vector3(-39.0, 9.0, -176.0), 58.0, 58.0, 3.0],
	"05_street": [1.0, Vector3(-124.0, 1.5, 296.0), Vector3(-127.4, 1.9, 290.2), Vector3(-168.0, 17.0, 224.0), Vector3(-168.0, 19.0, 224.0), 72.0, 72.0, 7.0],
	"06_arches": [1.0, Vector3(176.0, 1.6, -86.0), Vector3(172.5, 1.8, -89.0), Vector3(152.0, 15.0, -146.0), Vector3(148.0, 16.0, -146.0), 72.0, 72.0, 5.0],
	"07_sword": [1.0, Vector3(100.2, 1.00, 225.0), Vector3(102.4, 1.15, 227.6), Vector3(127.0, 23.0, 251.0), Vector3(127.5, 25.0, 251.5), 76.0, 76.0, 8.0],
	"08_bell": [1.0, Vector3(-279.0, 1.0, -174.0), Vector3(-281.0, 1.25, -176.6), Vector3(-296.5, 14.5, -197.0), Vector3(-296.5, 15.3, -197.0), 66.0, 66.0, 4.0],
	"09_gate": [1.0, Vector3(20.5, 1.1, 344.0), Vector3(19.6, 1.35, 348.3), Vector3(18.0, 33.0, 398.0), Vector3(18.0, 35.0, 398.0), 78.0, 78.0, 6.0],
	"10_deep": [1.5, Vector3(52.0, 1.3, -132.0), Vector3(50.2, 1.5, -135.6), Vector3(12.0, 58.0, -520.0), Vector3(8.0, 60.0, -520.0), 50.0, 47.5, 2.0],
	"12_above": [1.75, Vector3(30.0, 9.0, 58.0), Vector3(35.0, 25.0, 78.0), Vector3(-28.0, 24.0, -100.0), Vector3(-34.0, 27.0, -130.0), 70.0, 70.0, 5.0]}
const Map := preload("res://world_lab/map.gd")

func _main() -> void:
	if opt["only"] == "fight,back,left,wide":
		opt["only"] = ",".join(PackedStringArray(SHOTS.keys()))
	for key in str(opt["only"]).split(","):
		opt["_" + key] = "1"
	world = World.new()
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
	world.set_process(false)
	world.look["page"] = 0.0
	for key in SHOTS:
		if opt.has("_" + key):
			await _roll(key)
	quit()

func _roll(key: String) -> void:
	var s: Array = SHOTS[key].duplicate()
	var many: int = int(float(s[0]) * BAR * 60.0)
	seed(5)
	world.life._rng.seed = 9
	world.flock._rng.seed = 12
	world.life.lens = s[1]
	var out := Vector3(-Map.MOON_WAY.x, 0.0, -Map.MOON_WAY.y) # away from the moon
	if key == "01_grass": # low through high grass, toward the moon
		var at: Vector3 = world.meadow_spot(Vector3(-96.0, 0.0, 78.0), Vector3(-2.0, 0.0, 3.0), 9.0)
		s[1] = at + Vector3(0, 0.42, 0)
		s[2] = at - out * 2.6 + Vector3(0, 0.52, 0)
		s[3] = at - out * 20.0 + Vector3(0, 5.2, 0)
		s[4] = at - out * 22.6 + Vector3(0, 6.2, 0)
	_glide(s, 0.0)
	world.travel(cam.global_position, true)
	world.flock.spot = Vector3.INF
	_pass(float(s[7]))
	if key == "04_herons":
		_herons(s[1], ((s[3] - s[1]) * Vector3(1, 0, 1)).normalized())
	if key == "10_deep":
		world.flock.call_beast(1.5)
		world.flock.beast_t = 8.2
	var from: int = int(opt.get("from", "0"))
	var to: int = mini(int(opt.get("to", "99999")), many)
	var stills: Array = [0, many >> 1, many - 1] if opt.get("still", "1") == "1" else range(0, many, int(opt["still"]))
	print("ROLL %s %d pictures" % [key, many])
	for i in range(many):
		if key == "04_herons" and i == 62:
			world.flock._rise(world.flock.spot + (cam.global_position - world.flock.spot) * 0.5)
		world.step(1.0 / 60.0)
		_glide(s, float(i) / float(many - 1))
		var wanted: bool = i >= from and i < to and (not opt.has("still") or i in stills)
		var file: String = "%s/%s_%04d.jpg" % [dir, key, i]
		root.disable_3d = not wanted or FileAccess.file_exists(file)
		if root.disable_3d:
			continue
		world.travel(cam.global_position)
		await process_frame
		await RenderingServer.frame_post_draw
		if opt.has("still"):
			await process_frame
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(file, 0.96)

func _herons(eye: Vector3, ahead: Vector3) -> void: # they stand in the shallows right before the lens
	var flock: Node3D = world.flock
	flock.up = false
	flock.turn = 0.12 # up and across the moon
	flock.climb = 1.7
	flock.spot = eye * Vector3(1, 0, 1) + ahead * 18.0
	var n: int = 0
	for i in range(4000):
		if n == flock.birds.size():
			break
		var p: Vector3 = eye + ahead.rotated(Vector3.UP, randf_range(-0.26, 0.26)) * randf_range(7.5, 17.0)
		var free: bool = flock._shallow(p) and not world.built_on(p, 0.8)
		for k in range(n):
			free = free and (flock.birds[k]["at"] as Vector3).distance_to(p) > 1.3
		if free:
			var b: Dictionary = flock.birds[n]
			b["at"] = Vector3(p.x, world.field.at(p.x, p.z), p.z)
			b["yaw"] = randf() * TAU
			b["up"] = false
			b["wait"] = 0.0
			n += 1
	print("HERONS %d" % n)

func _glide(s: Array, k: float) -> void:
	cam.fov = lerpf(s[5], s[6], k)
	cam.look_at_from_position((s[1] as Vector3).lerp(s[2], k), (s[3] as Vector3).lerp(s[4], k))
