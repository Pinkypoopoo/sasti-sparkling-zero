extends RefCounted

# The lie of the land, and the damage done to it. The land itself is one picture for the whole country (map.gd, bake_land.gd), one number per metre.
# What the fight does to it is kept beside it, in squares of 32 m that are made only where something happened: r how much the ground rose or sank, g cut
# grass, b torn earth, a paving that is gone; one number per half metre. The 192 m round the lens of it are the second picture every shader of the
# meadow reads.
const Map := preload("res://world_lab/map.gd")
const SPAN: float = Map.SPAN
const N: int = Map.N
const SQUARE: float = 32.0
const SN: int = 64                    # numbers along one side of a square
const STEP: float = SQUARE / float(SN)
const WIN: int = 6                    # squares along one side of the picture round the lens
const WIN_M: float = SQUARE * float(WIN)
var data: PackedFloat32Array          # rgba of the land, never changed
var cells: PackedFloat32Array         # per 8 m: least height, most height, most grass, most red
var cells_n: int = int(Map.SPAN / Map.CELL)
var heights: Image = null             # the same heights alone, for the floor one stands on
var hurt_at: Dictionary = {}          # Vector2i -> PackedFloat32Array
var tex: ImageTexture = null
var scar_tex: ImageTexture = null
var scar_mid := Vector2.ZERO          # the middle of the picture of the damage
var changed: Dictionary = {}          # squares whose height is another one since somebody asked (guest.gd)
var _win: Image = null
var _corner := Vector2i(-3, -3)
var _dirty: bool = true

static func shore(x: float) -> float: # south of this line is land
	return Map.shore(x)

static func pic(what: String, plan: String) -> String: # each world has its own pictures (bake_land.gd, bake_shade.gd)
	return "res://world_lab/art/%s%s.res" % [what, "" if plan == "middle" else "_" + plan]

func _init(plan: String = "middle") -> void:
	var img: Image = (load(pic("land", plan)) as Image).duplicate()
	tex = ImageTexture.create_from_image(img)
	img.convert(Image.FORMAT_RGBAF)
	data = img.get_data().to_float32_array()
	img.convert(Image.FORMAT_RF)
	heights = img
	cells = (load(pic("land_cells", plan)) as Image).get_data().to_float32_array()
	_win = Image.create_empty(SN * WIN, SN * WIN, false, Image.FORMAT_RGBAH)
	scar_tex = ImageTexture.create_from_image(_win)

func heal() -> void:
	for k in hurt_at:
		changed[k] = true
	hurt_at.clear()
	_dirty = true

# The picture of the damage goes along with the lens, a square at a time. True = its middle moved.
func follow(lens: Vector3) -> bool:
	@warning_ignore("integer_division")
	var want := Vector2i(roundi(lens.x / SQUARE) - WIN / 2, roundi(lens.z / SQUARE) - WIN / 2)
	var moved: bool = maxi(absi(want.x - _corner.x), absi(want.y - _corner.y)) > 1 or scar_mid == Vector2.ZERO
	if moved:
		_corner = want
		@warning_ignore("integer_division")
		scar_mid = Vector2(_corner + Vector2i.ONE * (WIN / 2)) * SQUARE
		if scar_mid == Vector2.ZERO:
			scar_mid = Vector2(0.001, 0.0)
		_dirty = true
	if _dirty:
		_dirty = false
		_win.fill(Color(0, 0, 0, 0))
		for k in hurt_at:
			_paste(k)
		scar_tex.update(_win)
	return moved

func _paste(k: Vector2i) -> bool:
	var slot: Vector2i = k - _corner
	if slot.x < 0 or slot.y < 0 or slot.x >= WIN or slot.y >= WIN:
		return false
	var img := Image.create_from_data(SN, SN, false, Image.FORMAT_RGBAF, (hurt_at[k] as PackedFloat32Array).to_byte_array())
	img.convert(Image.FORMAT_RGBAH)
	_win.blit_rect(img, Rect2i(0, 0, SN, SN), slot * SN)
	return true

func at(x: float, z: float, what: int = 0) -> float: # 0 height, 1 grass, 2 paving, 3 red
	var u: float = clampf(x + SPAN * 0.5 - 0.5, 0.0, float(N) - 1.01)
	var v: float = clampf(z + SPAN * 0.5 - 0.5, 0.0, float(N) - 1.01)
	var i: int = int(u)
	var j: int = int(v)
	var k: int = (j * N + i) * 4 + what
	var fu: float = u - float(i)
	var most: float = lerpf(lerpf(data[k], data[k + 4], fu), lerpf(data[k + N * 4], data[k + N * 4 + 4], fu), v - float(j))
	if what == 0 and not hurt_at.is_empty():
		most += sunk(x, z)
	return most

func sunk(x: float, z: float) -> float: # how much the fight raised or lowered this spot
	var u: float = x / STEP - 0.5
	var v: float = z / STEP - 0.5
	var i: int = floori(u)
	var j: int = floori(v)
	if not (hurt_at.has(Vector2i(i >> 6, j >> 6)) or hurt_at.has(Vector2i((i + 1) >> 6, (j + 1) >> 6))):
		return 0.0
	var fu: float = u - float(i)
	return lerpf(lerpf(_h(i, j), _h(i + 1, j), fu), lerpf(_h(i, j + 1), _h(i + 1, j + 1), fu), v - float(j))

func _h(i: int, j: int) -> float:
	var key := Vector2i(i >> 6, j >> 6)
	return (hurt_at[key] as PackedFloat32Array)[((j & 63) * SN + (i & 63)) * 4] if hurt_at.has(key) else 0.0

# The height of one square every half metre (66 x 66, first one a quarter metre inside), doubled, because the shape it is for is shrunk to half. These points are
# the ones the damage is kept at, so nothing has to be looked up between them: a crater used to cost 50 ms here, all in one picture.
func fine(k: Vector2i, least: float) -> PackedFloat32Array:
	@warning_ignore("integer_division")
	var from: Vector2i = k * int(SQUARE) + Vector2i.ONE * (N / 2 - 1)
	var h: PackedFloat32Array
	if from.x < 0 or from.y < 0 or from.x + 36 > N or from.y + 36 > N: # the rim of the country
		h.resize(66 * 66)
		for j in range(66):
			for i in range(66):
				h[j * 66 + i] = maxf(at(float(k.x) * SQUARE + 0.25 + 0.5 * float(i), float(k.y) * SQUARE + 0.25 + 0.5 * float(j)), least) * 2.0
		return h
	var land: Image = heights.get_region(Rect2i(from, Vector2i(36, 36)))
	land.resize(72, 72, Image.INTERPOLATE_BILINEAR)
	h = land.get_region(Rect2i(2, 2, 66, 66)).get_data().to_float32_array()
	for sj in range(2):
		for si in range(2):
			var key: Vector2i = k + Vector2i(si, sj)
			if not hurt_at.has(key):
				continue
			var a: PackedFloat32Array = hurt_at[key]
			var wide: int = SN if si == 0 else 2
			for j in range(SN if sj == 0 else 2):
				var to: int = (sj * SN + j) * 66 + si * SN
				var of: int = j * SN * 4
				for i in range(wide):
					h[to + i] += a[of + i * 4]
	for i in range(h.size()):
		h[i] = maxf(h[i], least) * 2.0
	return h

# Grass that is mown or burnt; `torn` = the earth itself is open.
func hurt(p: Vector3, r: float, cut: float, torn: float) -> void:
	_around(p, r, func(a: PackedFloat32Array, k: int, d: float, ang: float, _x: float, _z: float) -> void:
		var ragged: float = 1.0 - smoothstep(0.55, 1.0, d * (1.0 + 0.22 * sin(ang * 7.0 + p.x) + 0.12 * sin(ang * 17.0 + p.z)))
		a[k + 1] = maxf(a[k + 1], clampf(cut * ragged * 1.3, 0.0, 1.0))
		a[k + 2] = maxf(a[k + 2], clampf(torn * (1.0 - smoothstep(0.35, 0.80, d)) * 1.2, 0.0, 1.0)))

# A hole that stays: a bowl with a raised, uneven lip. Under the water it is only cut, never raised.
func crater(p: Vector3, r: float, deep: float) -> void:
	_around(p, r * 1.7, func(a: PackedFloat32Array, k: int, d17: float, ang: float, x: float, z: float) -> void:
		var d: float = d17 * 1.7 * (1.0 + 0.10 * sin(ang * 5.0 + p.x * 3.0) + 0.06 * sin(ang * 11.0 + p.z))
		var bowl: float = -deep * (1.0 - smoothstep(0.0, 1.0, d)) * (1.0 if d > 0.35 else 0.96)
		var lip: float = deep * 0.30 * smoothstep(0.72, 1.02, d) * (1.0 - smoothstep(1.02, 1.62, d)) * (0.6 + 0.4 * sin(ang * 9.0 + p.z * 2.0))
		if lip > 0.001 and data[(clampi(int(z + SPAN * 0.5), 0, N - 1) * N + clampi(int(x + SPAN * 0.5), 0, N - 1)) * 4] < -0.05:
			lip = 0.0
		a[k] = maxf(a[k] + bowl + lip, -deep * 1.4) # hit twice, it does not become a shaft
		if d < 1.15:
			a[k + 3] = 1.0, true)

func _around(p: Vector3, r: float, what: Callable, shapes: bool = false) -> void:
	var lo := Vector2i(floori((p.x - r) / STEP), floori((p.z - r) / STEP))
	var hi := Vector2i(ceili((p.x + r) / STEP), ceili((p.z + r) / STEP))
	var pasted: bool = false
	for sj in range(lo.y >> 6, (hi.y >> 6) + 1):
		for si in range(lo.x >> 6, (hi.x >> 6) + 1):
			var key := Vector2i(si, sj)
			var a: PackedFloat32Array
			if hurt_at.has(key):
				a = hurt_at[key]
			else:
				a = PackedFloat32Array()
				a.resize(SN * SN * 4)
			hurt_at.erase(key) # so that writing does not copy it
			for j in range(maxi(lo.y, sj * SN), mini(hi.y, sj * SN + SN - 1) + 1):
				for i in range(maxi(lo.x, si * SN), mini(hi.x, si * SN + SN - 1) + 1):
					var x: float = (float(i) + 0.5) * STEP
					var z: float = (float(j) + 0.5) * STEP
					var d: float = sqrt((x - p.x) * (x - p.x) + (z - p.z) * (z - p.z)) / r
					if d < 1.0:
						what.call(a, ((j & 63) * SN + (i & 63)) * 4, d, atan2(z - p.z, x - p.x), x, z)
			hurt_at[key] = a
			if shapes:
				changed[key] = true
			pasted = _paste(key) or pasted
	if pasted:
		scar_tex.update(_win)

# What the summary says about the 8 m cell that holds this spot: 0 least height, 1 most height, 2 most grass, 3 most red.
func cell(i: int, j: int) -> Vector4:
	@warning_ignore("integer_division")
	var x: int = i + cells_n / 2
	@warning_ignore("integer_division")
	var y: int = j + cells_n / 2
	if x < 0 or y < 0 or x >= cells_n or y >= cells_n:
		return Vector4(-2.0, -2.0, 0.0, 0.0)
	var k: int = (y * cells_n + x) * 4
	return Vector4(cells[k], cells[k + 1], cells[k + 2], cells[k + 3])
