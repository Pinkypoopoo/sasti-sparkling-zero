extends SceneTree

# Works out the lie of the whole land once, on the PC, and keeps it as one picture of 1024 x 1024 numbers (one per metre):
# r height, g how high grass grows, b old paving, a red flowers. And a small one with least height, most height, most grass, most red per 8 m.
#   godot --headless --path . -s res://world_lab/bake_land.gd [-- plan=light | plan=dark]      the two other worlds (planets.gd)
const Map := preload("res://world_lab/map.gd")
const Planets := preload("res://world_lab/planets.gd")
const RING: float = 9.0
var plan: String = "middle"
var fine := FastNoiseLite.new()
var wide := FastNoiseLite.new()

func _initialize() -> void:
	var t0: int = Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("plan="):
			plan = a.trim_prefix("plan=")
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
	ResourceSaver.save(img, Planets.Field.pic("land", plan), ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(Image.create_from_data(m, m, false, Image.FORMAT_RGBAF, sums.to_byte_array()), Planets.Field.pic("land_cells", plan), ResourceSaver.FLAG_COMPRESS)
	# a map to look at
	var show := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	for j in range(n):
		for i in range(n):
			var k: int = (j * n + i) * 4
			var h: float = all[k]
			var c := Color("#0c2429").lerp(Color("#1b4a4e"), clampf(1.0 + h * 1.2, 0.0, 1.0)) if h < -0.03 else Color("#4f8f88").lerp(Color("#f3f0dc"), clampf(h / 24.0, 0.0, 1.0)).lerp(Color("#0c2429"), 0.45 - 0.45 * all[k + 1])
			c = c.lerp(Color("#d9d6c4"), all[k + 2] * 0.9).lerp(Color("#d2321c"), all[k + 3] * 0.7)
			show.set_pixel(i, j, c)
	show.save_png("/tmp/w/map%s.png" % ("" if plan == "middle" else "_" + plan))
	print("land in %d ms" % (Time.get_ticks_msec() - t0))
	quit()

var rows: Array = []

func _row(j: int) -> void:
	var n: int = Map.N
	var row := PackedFloat32Array()
	row.resize(n * 4)
	var z: float = float(j) + 0.5 - Map.SPAN * 0.5
	for i in range(n):
		var x: float = float(i) + 0.5 - Map.SPAN * 0.5
		var v: Vector4 = land(x, z) if plan == "middle" else (light(x, z) if plan == "light" else dark(x, z))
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
	var gate: float = minf(p.distance_to(Map.LIGHT_GATE), p.distance_to(Map.DARK_GATE)) # level, dry ground before the two gates
	h = lerpf(0.16, h, smoothstep(10.0, 20.0, gate))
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
	paved = maxf(paved, (1.0 - smoothstep(8.0, 11.0, gate + a * 2.5)) * (0.4 + 0.6 * worn))
	paved *= smoothstep(-0.32, -0.05, h) * (1.0 - smoothstep(0.8, 3.0, h))
	# --- red
	var red: float = (1.0 - smoothstep(34.0, 88.0, p.distance_to(Map.GIANT) + 40.0 * b + 14.0 * a)) * smoothstep(0.02, 0.14, h)
	red = maxf(red, (1.0 - smoothstep(26.0, 84.0, p.distance_to(Map.SWORDS + Vector2(-26.0, 30.0)) + 40.0 * b + 14.0 * a)) * smoothstep(0.02, 0.14, h))
	var spots: float = smoothstep(0.30, 0.46, wide.get_noise_2d(x * 1.7 - 400.0, z * 1.7 + 150.0)) * out * smoothstep(0.02, 0.14, h) * 0.8
	red = maxf(red, spots) * (1.0 - paved)
	return Vector4(h, clampf(grass, 0.0, 1.4), clampf(paved, 0.0, 1.0), clampf(red, 0.0, 1.0))

# The Planet of Light: ruled with a ruler. A paved way, two basins, lawns all of one height with red beds stamped into them; behind the walls nobody has mown and
# nobody looks.
func light(x: float, z: float) -> Vector4:
	var p := Vector2(x, z)
	var ax: float = absf(x)
	var a: float = fine.get_noise_2d(x, z)
	var b: float = wide.get_noise_2d(x, z)
	var l: Dictionary = Planets.LIGHT
	var behind: float = smoothstep(float(l["wall"]) + 2.0, float(l["wall"]) + 9.0, ax)
	var h: float = 0.12
	var pool: bool = ax > float(l["pool"][0]) and ax < float(l["pool"][1]) and z < 104.0 and z > -262.0 and absf(fposmod(z, 72.0) - 36.0) > 4.0
	if pool:
		h = -0.55
	h = lerpf(h, 0.20 + 0.50 * b + 0.12 * a, behind)
	var paved: float = 1.0 if ax < float(l["pool"][0]) - 0.5 else 0.0
	if ax < 126.0 and (absf(fposmod(z, 72.0) - 36.0) < 3.5 or z > 104.0 and z < 162.0):
		paved = 1.0
	if ax < 90.0 and z < -262.0 and z > -400.0:
		paved = 1.0
	var grass: float = lerpf(0.42, 1.25 * clampf(0.75 + 0.5 * a + 0.5 * b, 0.0, 1.2), behind) * (1.0 - paved)
	var bed: Vector2 = Vector2(fposmod(ax - 38.0, 36.0), fposmod(z, 36.0)) # a bed before every second row
	var red: float = 1.0 if ax > 36.0 and ax < 112.0 and bed.x < 7.0 and bed.y > 7.0 and bed.y < 29.0 else 0.0
	red = maxf(red * (1.0 - behind), behind * smoothstep(-0.25, 0.15, b + 0.4 * a))
	if z > 170.0 or z < -420.0:
		red = 0.0
	h = lerpf(h, -1.9, smoothstep(436.0, 486.0, p.length() + 10.0 * b * behind))
	return Vector4(h, clampf(grass, 0.0, 1.4) * smoothstep(-0.05, 0.05, h), paved * smoothstep(-0.2, 0.0, h), red)

# The Planet of Dark: the floor of a shaft between two walls. Plates, two channels of black water, a flooded round before the great ring.
func dark(x: float, z: float) -> Vector4:
	var p := Vector2(x, z)
	var ax: float = absf(x)
	var a: float = fine.get_noise_2d(x, z)
	var b: float = wide.get_noise_2d(x, z)
	var d: Dictionary = Planets.DARK
	var h: float = 0.14 + 0.05 * a
	if ax > float(d["canal"][0]) and ax < float(d["canal"][1]) and z < 116.0 and z > -170.0 and absf(fposmod(z + 24.0, 48.0) - 24.0) > 3.0:
		h = -0.62
	var out: float = smoothstep(58.0, 74.0, ax)
	h = lerpf(h, -0.30 + 0.45 * b + 0.15 * a, out)
	var gone: float = smoothstep(0.30, 0.42, b + 0.3 * a) * smoothstep(9.0, 12.0, ax) # where plates are missing it is wet
	h = minf(h, lerpf(h, -0.22, gone * (1.0 - out)))
	var off: float = p.distance_to(d["round"])
	h = lerpf(-0.13 - 0.05 * absf(a), h, smoothstep(float(d["round_r"]) - 1.5, float(d["round_r"]) + 1.5, off))
	var paved: float = (1.0 - out) * (1.0 - gone * 0.9)
	var grass: float = lerpf(0.0, 0.75 * clampf(0.5 + a + b, 0.0, 1.2), maxf(out, gone * 0.7)) * smoothstep(-0.32, -0.02, h)
	h = lerpf(h, -1.9, smoothstep(436.0, 486.0, p.length() + 10.0 * b))
	return Vector4(h, clampf(grass, 0.0, 1.4), paved * smoothstep(-0.2, 0.0, h), 0.0)
