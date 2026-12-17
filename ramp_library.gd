extends RefCounted
# A3 part 2 item 8 + 13: the tiny textures the cel shader samples.
#  - Tone ramp: 4 columns (skin, cloth, hair, armour) x SETS stacked blocks of ROWS rows. The shader samples it with nearest
#    filtering at half-Lambert; the red channel is how much of the lit colour shows (0 = shadow tone, 1 = lit). One block per
#    "set" (standard, phase 2, soft), chosen per fighter by the instance uniform `fighter_ramp`.
#    Drop res://data/ramps/ramp_<set>.png (4 x 8, red channel) to replace a set.
#  - MatCap: 32x32, a stepped highlight lobe in view-space normal coordinates.

const COLUMNS: int = 4
const ROWS: int = 8
const SET_NAMES: Array[String] = ["standard", "phase2", "soft"]
const TYPE_SKIN: int = 0
const TYPE_CLOTH: int = 1
const TYPE_HAIR: int = 2
const TYPE_ARMOUR: int = 3

# Shadow/lit weight per row, row 0 = darkest half-Lambert. The standard edge sits at hl 0.5 (row 4), where the strive threshold lands.
static func default_rows(set_index: int, type: int) -> PackedFloat32Array:
	match set_index:
		1: # phase 2: the shadow grows
			return PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0])
		2: # soft: a third tone
			return PackedFloat32Array([0.0, 0.0, 0.2, 0.5, 1.0, 1.0, 1.0, 1.0])
	if type == TYPE_ARMOUR:
		return PackedFloat32Array([0.0, 0.0, 0.0, 0.35, 1.0, 1.0, 1.0, 1.0])
	return PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0])

static func _external_rows(set_index: int, type: int) -> PackedFloat32Array:
	var path: String = "res://data/ramps/ramp_%s.png" % SET_NAMES[set_index]
	if not ResourceLoader.exists(path):
		return PackedFloat32Array()
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return PackedFloat32Array()
	var img: Image = tex.get_image()
	if img == null or img.get_width() < COLUMNS or img.get_height() < ROWS:
		return PackedFloat32Array()
	var out: PackedFloat32Array = PackedFloat32Array()
	for row in range(ROWS):
		out.append(img.get_pixel(type, row).r)
	return out

static func build_ramp_image() -> Image:
	var img: Image = Image.create(COLUMNS, ROWS * SET_NAMES.size(), false, Image.FORMAT_RGBA8)
	for s in range(SET_NAMES.size()):
		for type in range(COLUMNS):
			var rows: PackedFloat32Array = _external_rows(s, type)
			if rows.size() != ROWS:
				rows = default_rows(s, type)
			for row in range(ROWS):
				img.set_pixel(type, s * ROWS + row, Color(rows[row], rows[row], rows[row], 1.0))
	return img

static func build_ramp_texture() -> ImageTexture:
	return ImageTexture.create_from_image(build_ramp_image())

static func ramp_dims() -> Vector2:
	return Vector2(float(COLUMNS), float(SET_NAMES.size()))

# Palette kind (see ink_kind) -> ramp column.
static func type_of_kind(kind: int) -> int:
	if kind == 8:
		return TYPE_SKIN
	if kind == 7:
		return TYPE_HAIR
	if kind == 1:
		return TYPE_ARMOUR
	return TYPE_CLOTH

# The ramp's value for a half-Lambert, the way the shader reads it (nearest row). Used by tests.
static func sample(rows: PackedFloat32Array, hl: float) -> float:
	return rows[clampi(int(clampf(hl, 0.01, 0.99) * float(ROWS)), 0, ROWS - 1)]

static func build_matcap_image() -> Image:
	var px: int = 32
	var img: Image = Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in range(px):
		for x in range(px):
			var p: Vector2 = Vector2((float(x) + 0.5) / float(px), (float(y) + 0.5) / float(px)) * 2.0 - Vector2.ONE
			p.y = -p.y
			var d: float = p.distance_to(Vector2(-0.32, 0.38)) # a lobe up and to the left of centre
			var v: float = 0.0
			if d < 0.2:
				v = 0.85
			elif d < 0.42:
				v = 0.38
			elif d < 0.62:
				v = 0.12
			img.set_pixel(x, y, Color(v, v, v * 0.95, 1.0))
	return img
