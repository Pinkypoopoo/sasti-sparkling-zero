extends "res://world_lab/shots.gd"

# What jumps into the picture while one walks? The lens stands still; the country is laid out once for a lens four metres behind and once for this one. Whatever
# differs between the two pictures appeared, vanished or changed its drawing from one step to the next.
#   godot --path . --resolution 960x540 -s res://world_lab/pops.gd -- <dir> phone=1 [walk=nave|lake|street|swords]
const WALKS: Dictionary = {
	"nave": [Vector2(0, 40), Vector2(0, -20), Vector2(-24, -92), Vector2(-60, -210)],
	"lake": [Vector2(-10, -170), Vector2(40, -190), Vector2(70, -214), Vector2(110, -290), Vector2(170, -240), Vector2(200, -96)],
	"street": [Vector2(24, 150), Vector2(-40, 210), Vector2(-108, 302), Vector2(-168, 224), Vector2(-216, 146)],
	"swords": [Vector2(-168, 224), Vector2(-226, 240), Vector2(-262, 254), Vector2(-318, 306)],
	"bones": [Vector2(60, 100), Vector2(-34, 96), Vector2(-84, 116), Vector2(-150, 140)]}
const PACE: float = 4.0

func _snap() -> Image:
	for i in range(2):
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _takes() -> void:
	world.set_process(false)
	cam.fov = 66.0
	for walk in str(opt.get("walk", "nave,lake,street,swords,bones")).split(","):
		var line: Array = WALKS[walk]
		var worst: Array = []
		var sum: float = 0.0
		var n: int = 0
		for leg in range(line.size() - 1):
			var a: Vector2 = line[leg]
			var b: Vector2 = line[leg + 1]
			var way: Vector2 = (b - a).normalized()
			var gone: float = PACE
			while gone < a.distance_to(b):
				var p: Vector2 = a + way * gone
				var here := Vector3(p.x, maxf(world.field.at(p.x, p.y), -0.85) + 2.1, p.y)
				var back: Vector3 = here - Vector3(way.x, 0.0, way.y) * PACE
				gone += PACE
				cam.look_at_from_position(here, here + Vector3(way.x, 0.06, way.y))
				world.travel(back, true)
				var one: Image = await _snap()
				world.travel(here, true)
				var two: Image = await _snap()
				var share: float = _differs(one, two)
				sum += share
				n += 1
				worst.append([share, p, one, two])
				worst.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
				worst.resize(mini(worst.size(), 3))
		print("POPS %-7s %3d steps, on average %.2f %% of the picture, worst %s" % [walk, n, sum / float(n), ", ".join(worst.map(func(w: Array) -> String: return "%.1f %% at %s" % [w[0], w[1]]))])
		for i in range(worst.size()):
			(worst[i][2] as Image).save_png("%s/pop_%s_%d_a.png" % [dir, walk, i])
			(worst[i][3] as Image).save_png("%s/pop_%s_%d_b.png" % [dir, walk, i])

func _differs(a: Image, b: Image) -> float:
	var x: Image = a.duplicate()
	var y: Image = b.duplicate()
	for img: Image in [x, y]:
		img.resize(240, 135, Image.INTERPOLATE_BILINEAR)
		img.convert(Image.FORMAT_L8)
	var p: PackedByteArray = x.get_data()
	var q: PackedByteArray = y.get_data()
	var many: int = 0
	for i in range(p.size()):
		if absi(p[i] - q[i]) > 24:
			many += 1
	return 100.0 * float(many) / float(p.size())
