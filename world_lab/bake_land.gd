extends SceneTree

# Works out the lie of the whole land once, on the PC, and keeps it as one picture of 1024 x 1024 numbers (one per metre):
# r height, g how high grass grows, b old paving, a red flowers. And a small one with least height, most height, most grass, most red per 8 m.
#   godot --headless --path . -s res://world_lab/bake_land.gd
const Map := preload("res://world_lab/map.gd")
const RING: float = 9.0
var fine := FastNoiseLite.new()
var wide := FastNoiseLite.new()

func _initialize() -> void:
	var t0: int = Time.get_ticks_msec()
	for n in [fine, wide]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fine.seed = 4
	fine.frequency = 0.03
	fine.fractal_octaves = 3
	wide.seed = 9
	wide.frequency = 0.0085
	wide.fractal_octaves = 3
	var n: int = Map.N
	rows.resize(n)
	var work := WorkerThreadPool.add_group_task(func(j: int) -> void: _row(j), n)
	WorkerThreadPool.wait_for_group_task_completion(work)
	var bytes := PackedByteArray()
	for r in rows:
		bytes.append_array((r as PackedFloat32Array).to_byte_array())
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, bytes)
	# the summary
	var all: PackedFloat32Array = bytes.to_float32_array()
	var m: int = int(Map.SPAN / Map.CELL)
	@warning_ignore("integer_division")
	var step: int = n / m
	var sums := PackedFloat32Array()
	sums.resize(m * m * 4)
	for j in range(m):
		for i in range(m):
			var lo: float = 99.0
			var hi: float = -99.0
			var g: float = 0.0
			var red: float = 0.0
			for q in range(maxi(0, j * step - 1), mini(n, (j + 1) * step + 1)):
				for p in range(maxi(0, i * step - 1), mini(n, (i + 1) * step + 1)):
					var k: int = (q * n + p) * 4
					lo = minf(lo, all[k])
					hi = maxf(hi, all[k])
					g = maxf(g, all[k + 1] * (1.0 - 0.8 * all[k + 2]))
					red = maxf(red, all[k + 3])
			var k2: int = (j * m + i) * 4
			sums[k2] = lo
			sums[k2 + 1] = hi
			sums[k2 + 2] = g
			sums[k2 + 3] = red
	img.convert(Image.FORMAT_RGBAH)
	ResourceSaver.save(img, "res://world_lab/art/land.res", ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(Image.create_from_data(m, m, false, Image.FORMAT_RGBAF, sums.to_byte_array()), "res://world_lab/art/land_cells.res", ResourceSaver.FLAG_COMPRESS)
	# a map to look at
	var show := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	for j in range(n):
		for i in range(n):
			var k: int = (j * n + i) * 4
			var h: float = all[k]
			var c := Color("#0c2429").lerp(Color("#1b4a4e"), clampf(1.0 + h * 1.2, 0.0, 1.0)) if h < -0.03 else Color("#4f8f88").lerp(Color("#f3f0dc"), clampf(h / 24.0, 0.0, 1.0)).lerp(Color("#0c2429"), 0.45 - 0.45 * all[k + 1])
			c = c.lerp(Color("#d9d6c4"), all[k + 2] * 0.9).lerp(Color("#d2321c"), all[k + 3] * 0.7)
			show.set_pixel(i, j, c)
	show.save_png("/tmp/w/map.png")
	print("land in %d ms" % (Time.get_ticks_msec() - t0))
	quit()

var rows: Array = []

func _row(j: int) -> void:
	var n: int = Map.N
	var row := PackedFloat32Array()
	row.resize(n * 4)
	var z: float = float(j) + 0.5 - Map.SPAN * 0.5
	for i in range(n):
		var v: Vector4 = land(float(i) + 0.5 - Map.SPAN * 0.5, z)
		row[i * 4] = v.x
		row[i * 4 + 1] = v.y
		row[i * 4 + 2] = v.z
		row[i * 4 + 3] = v.w
	rows[j] = row

func land(x: float, z: float) -> Vector4:
	var p := Vector2(x, z)
	var r: float = p.length()
	var inland: float = z - Map.shore(x)
	var a: float = fine.get_noise_2d(x, z)
	var b: float = wide.get_noise_2d(x, z)
	var c: float = wide.get_noise_2d(x + 700.0, z - 300.0)
	var out: float = smoothstep(42.0, 105.0, r) # 0 = the nave as it was, 1 = the open country
	var h: float = 0.0
	if inland < 0.0: # the lake: deep only beside the nave, elsewhere one wades, and bars of sand lie in it
		var bed: float = lerpf(-0.95, -0.26 + 0.46 * b + 0.10 * a, out)
		var lane: float = 1.0 - smoothstep(16.0, 30.0, Map.off_line(p, [Map.AVENUE, Map.AVENUE + Map.MOON_WAY * 330.0]))
		bed = lerpf(bed, -0.20, lane)
		h = maxf(inland * 0.11 + a * 0.10, bed)
	else: # wet meadows: low places hold a mirror
		h = out * smoothstep(0.0, 22.0, inland) * (0.15 + 0.62 * b + 0.10 * a)
		h = maxf(h, -0.30)
	var hill: float = 0.0
	for k in Map.HILLS:
		var d: float = 1.0 - smoothstep(0.0, 1.0, p.distance_to(Vector2(k[0], k[1])) / float(k[2]) * (1.0 + 0.22 * b))
		hill = maxf(hill, d * float(k[3]) * (1.0 + 0.25 * a * d))
	h += hill
	var river: float = 1.0 - smoothstep(3.6, 8.5, Map.off_line(p, Map.RIVER) + a * 2.2)
	h = lerpf(h, minf(h, -0.40), river)
	h = maxf(h, lerpf(-9.0, 0.22, 1.0 - smoothstep(14.0, 26.0, p.distance_to(Map.BELL_ISLE) + a * 4.0)))
	var pit: float = p.distance_to(Map.DEEP) + a * 12.0 # the deep of the north lake: a shelf one can stand on, then it falls away (nobody sinks: guest.gd DEEPEST)
	h = lerpf(h, minf(h, -0.95), 1.0 - smoothstep(Map.DEEP_R - 22.0, Map.DEEP_R, pit))
	h -= 15.0 * (1.0 - smoothstep(20.0, Map.DEEP_R - 14.0, pit + b * 9.0))
	var off: float = p.distance_to(Map.ROUND) # and deep water all round the stone round in it
	h = lerpf(h, minf(h, -0.95), 1.0 - smoothstep(Map.MOAT, Map.MOAT + 10.0, off + a * 6.0))
	h = minf(h, lerpf(-15.0, h, smoothstep(Map.MOAT - 14.0, Map.MOAT, off + b * 6.0)))
	var way: float = Map.off_line(p, Map.ROUND_WAY)
	h = maxf(h, lerpf(-15.0, 0.26 - 0.55 * smoothstep(0.10, 0.34, fine.get_noise_2d(x * 2.6 + 40.0, z * 2.6)), 1.0 - smoothstep(2.4, 4.6, way + a * 1.2)))
	h = maxf(h, lerpf(-15.0, 0.42 + 0.05 * a, 1.0 - smoothstep(Map.ROUND_R, Map.ROUND_R + 2.0, off)))
	# the rim: the land sinks into deep water
	var rim: float = smoothstep(436.0, 486.0, r + 26.0 * b)
	h = lerpf(h, minf(h, 0.0) - 1.9, rim)
	# --- grass
	var near_grass: float = smoothstep(-1.2, 1.5, inland) * lerpf(0.62, 1.0, smoothstep(RING - 4.0, RING + 6.0, r)) * (0.85 + 0.35 * a)
	var far_grass: float = smoothstep(-0.05, 0.10, h) * clampf(0.80 + 0.30 * a + 0.75 * c, 0.34, 1.35)
	var grass: float = lerpf(near_grass, far_grass, out)
	# --- paving
	var worn: float = 0.45 + 0.75 * clampf(fine.get_noise_2d(x * 2.2 + 90.0, z * 2.2) + 0.55, 0.0, 1.0)
	var aisle: float = 1.0 - smoothstep(2.2, 4.2, absf(x) + a * 3.0)
	var paved: float = aisle * smoothstep(-1.0, 3.0, inland) * (1.0 - smoothstep(30.0, 40.0, z)) * worn
	for w in Map.WAYS + Map.PATHS:
		paved = maxf(paved, (1.0 - smoothstep(float(w[0]) - 0.4, float(w[0]) + 1.8, Map.off_line(p, w[1]) + a * 2.6)) * worn)
	var f: Vector2 = (p - Map.FOREST).abs() - Vector2(60.0, 48.0)
	paved = maxf(paved, (1.0 - smoothstep(-6.0, 3.0, maxf(f.x, f.y) + a * 8.0)) * worn * 0.92)
	var s: Vector2 = p - Map.STREET
	paved = maxf(paved, (1.0 - smoothstep(0.0, 6.0, absf(s.dot(Map.STREET_WAY)) - 90.0 + a * 8.0)) * (1.0 - smoothstep(6.0, 9.0, absf(s.dot(Vector2(-Map.STREET_WAY.y, Map.STREET_WAY.x))) + a * 2.0)) * worn)
	paved = maxf(paved, (1.0 - smoothstep(20.0, 34.0, p.distance_to(Map.GATE + Vector2(0, -22)) + a * 9.0)) * worn)
	paved = maxf(paved, (1.0 - smoothstep(Map.ROUND_R - 1.0, Map.ROUND_R + 1.0, off)) * (0.35 + 0.65 * worn))
	paved = maxf(paved, (1.0 - smoothstep(2.2, 3.4, way)) * worn)
	paved *= smoothstep(-0.32, -0.05, h) * (1.0 - smoothstep(0.8, 3.0, h))
	# --- red
	var red: float = (1.0 - smoothstep(34.0, 88.0, p.distance_to(Map.GIANT) + 40.0 * b + 14.0 * a)) * smoothstep(0.02, 0.14, h)
	red = maxf(red, (1.0 - smoothstep(26.0, 84.0, p.distance_to(Map.SWORDS + Vector2(-26.0, 30.0)) + 40.0 * b + 14.0 * a)) * smoothstep(0.02, 0.14, h))
	var spots: float = smoothstep(0.30, 0.46, wide.get_noise_2d(x * 1.7 - 400.0, z * 1.7 + 150.0)) * out * smoothstep(0.02, 0.14, h) * 0.8
	red = maxf(red, spots) * (1.0 - paved)
	return Vector4(h, clampf(grass, 0.0, 1.4), clampf(paved, 0.0, 1.0), clampf(red, 0.0, 1.0))
