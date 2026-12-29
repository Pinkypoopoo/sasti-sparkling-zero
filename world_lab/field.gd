extends RefCounted

# The lie of the land, and the damage done to it. One picture of 384 x 384 numbers over 192 m: r height, g how high grass grows, b old paving, a wetness.
# A second one holds what the fight did: r cut grass, g torn earth. Both are read by every shader of the meadow.
const SPAN: float = 192.0
const N: int = 384
const RING: float = 9.0
var height := PackedFloat32Array()
var base := PackedFloat32Array()    # the same as it was before the fight
var data := PackedFloat32Array()    # rgba, as the picture holds it
var scar := PackedByteArray()       # rg
var tex: ImageTexture = null
var scar_tex: ImageTexture = null
var _noise := FastNoiseLite.new()

static func shore(x: float) -> float: # south of this line is land
	return -27.0 - 5.0 * sin(x * 0.07 + 0.8) - 2.0 * sin(x * 0.19)

func build() -> void:
	_noise.seed = 4
	_noise.frequency = 0.03
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_octaves = 3
	height.resize(N * N)
	data.resize(N * N * 4)
	scar.resize(N * N * 2)
	scar.fill(0)
	for j in range(N):
		for i in range(N):
			var x: float = (float(i) + 0.5) / float(N) * SPAN - SPAN * 0.5
			var z: float = (float(j) + 0.5) / float(N) * SPAN - SPAN * 0.5
			var r: float = sqrt(x * x + z * z)
			var land: float = z - shore(x)
			var n: float = _noise.get_noise_2d(x, z)
			var h: float = 0.0
			if land < 0.0:
				h = maxf(land * 0.11 + n * 0.10, -1.6)
			h += smoothstep(38.0, 92.0, r) * smoothstep(4.0, 34.0, land) * (8.5 + 9.0 * n)
			h += smoothstep(26.0, 34.0, r) * smoothstep(2.0, 8.0, land) * maxf(n * 0.8 + 0.1, 0.0)
			var k: int = j * N + i
			height[k] = h
			var grass: float = smoothstep(-1.2, 1.5, land)
			grass *= lerpf(0.62, 1.0, smoothstep(RING - 4.0, RING + 6.0, r))
			var aisle: float = 1.0 - smoothstep(2.2, 4.2, absf(x) + n * 3.0)
			var paved: float = aisle * smoothstep(-1.0, 3.0, land) * (1.0 - smoothstep(30.0, 40.0, z)) * (0.45 + 0.75 * clampf(_noise.get_noise_2d(x * 2.2 + 90.0, z * 2.2) + 0.55, 0.0, 1.0))
			data[k * 4] = h
			data[k * 4 + 1] = grass * (0.85 + 0.35 * n)
			data[k * 4 + 2] = clampf(paved, 0.0, 1.0)
			data[k * 4 + 3] = 1.0 - smoothstep(-0.5, 6.0, absf(land))
	base = height.duplicate()
	tex = ImageTexture.create_from_image(_image())
	scar_tex = ImageTexture.create_from_image(_scars())

func _image() -> Image:
	return Image.create_from_data(N, N, false, Image.FORMAT_RGBAF, data.to_byte_array())

func _scars() -> Image:
	return Image.create_from_data(N, N, false, Image.FORMAT_RG8, scar)

func at(x: float, z: float, what: int = 0) -> float: # 0 height, 1 grass, 2 paving, 3 wet
	var u: float = clampf((x / SPAN + 0.5) * float(N) - 0.5, 0.0, float(N) - 1.01)
	var v: float = clampf((z / SPAN + 0.5) * float(N) - 0.5, 0.0, float(N) - 1.01)
	var i: int = int(u)
	var j: int = int(v)
	var k: int = (j * N + i) * 4 + what
	return lerpf(lerpf(data[k], data[k + 4], u - float(i)), lerpf(data[k + N * 4], data[k + N * 4 + 4], u - float(i)), v - float(j))

# Grass that is mown or burnt; `torn` = the earth itself is open.
func hurt(p: Vector3, r: float, cut: float, torn: float) -> void:
	_around(p, r, func(k: int, d: float, ang: float) -> void:
		var ragged: float = 1.0 - smoothstep(0.55, 1.0, d * (1.0 + 0.22 * sin(ang * 7.0 + p.x) + 0.12 * sin(ang * 17.0 + p.z)))
		scar[k * 2] = maxi(scar[k * 2], int(255.0 * clampf(cut * ragged * 1.3, 0.0, 1.0)))
		scar[k * 2 + 1] = maxi(scar[k * 2 + 1], int(255.0 * clampf(torn * (1.0 - smoothstep(0.35, 0.80, d)) * 1.2, 0.0, 1.0))))
	scar_tex.update(_scars())

# A hole that stays: a bowl with a raised, uneven lip. Under the water it is only cut, never raised.
func crater(p: Vector3, r: float, deep: float) -> void:
	_around(p, r * 1.7, func(k: int, d17: float, ang: float) -> void:
		var d: float = d17 * 1.7 * (1.0 + 0.10 * sin(ang * 5.0 + p.x * 3.0) + 0.06 * sin(ang * 11.0 + p.z))
		var bowl: float = -deep * (1.0 - smoothstep(0.0, 1.0, d)) * (1.0 if d > 0.35 else 0.96)
		var lip: float = deep * 0.30 * smoothstep(0.72, 1.02, d) * (1.0 - smoothstep(1.02, 1.62, d)) * (0.6 + 0.4 * sin(ang * 9.0 + p.z * 2.0))
		var h: float = height[k] + bowl + (lip if base[k] > -0.05 else 0.0)
		h = maxf(h, base[k] - deep * 1.4) # hit twice, it does not become a shaft
		height[k] = h
		data[k * 4] = h
		if d < 1.15:
			data[k * 4 + 2] = 0.0)
	tex.update(_image())

func _around(p: Vector3, r: float, what: Callable) -> void:
	var cell: float = SPAN / float(N)
	var ci: int = int((p.x / SPAN + 0.5) * float(N))
	var cj: int = int((p.z / SPAN + 0.5) * float(N))
	var reach: int = ceili(r / cell)
	for j in range(maxi(0, cj - reach), mini(N, cj + reach + 1)):
		for i in range(maxi(0, ci - reach), mini(N, ci + reach + 1)):
			var x: float = (float(i) + 0.5) * cell - SPAN * 0.5 - p.x
			var z: float = (float(j) + 0.5) * cell - SPAN * 0.5 - p.z
			var d: float = sqrt(x * x + z * z) / r
			if d < 1.0:
				what.call(j * N + i, d, atan2(z, x))

func heal() -> void:
	build()
