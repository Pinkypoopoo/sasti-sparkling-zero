extends MeshInstance3D

# Ink v2's drawn horizon: the far part of an arena as flat painted scenery in three depth layers, like the cut-out backgrounds of an animated
# film. One mesh, one draw call, colours in the vertices, no light. The nearest layer stands a hand's breadth in front of the arena's wall
# (which keeps its collider and is folded away by the arena shader while this is up); the towers behind it only show above it.
# Our own drawing, made here from numbers: nothing traced. Gothic Eclipse has one; other regions get theirs when that look is approved.

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
void fragment() {
	ALBEDO = GRADE_VIEW(COLOR.rgb);
}
"""

var region: int = -1
var ring: float = 0.0
var _verts := PackedVector3Array()
var _cols := PackedColorArray()
var _r: float = 90.0
var _rng := RandomNumberGenerator.new()

static func has_region(idx: int) -> bool:
	return idx == 2

func build(idx: int, radius: float, look: Dictionary) -> void:
	region = idx
	ring = radius
	name = "Skyline"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 400.0
	_verts.clear()
	_cols.clear()
	_rng.seed = 7411
	var far: Color = _tone(look, "sk_far", "#74202a")
	var mid: Color = _tone(look, "sk_mid", "#48161f")
	var lit: Color = _tone(look, "sk_lit", "#3d2529")
	var shade: Color = _tone(look, "sk_shade", "#21141a")
	var ink: Color = _tone(look, "sk_ink", "#0b090c")
	var glow: Color = _tone(look, "sk_glow", "#c23a2e")
	_towers(radius + 62.0, 21, far, far.darkened(0.16), far.lightened(0.10), 74.0, 122.0, 9.0)
	_towers(radius + 28.0, 17, mid, mid.darkened(0.25), glow, 52.0, 88.0, 11.0)
	_arcade(radius - 0.35, 44, lit, shade, ink, glow)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _cols
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = out
	if material_override == null:
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = SHADER_CODE
		material_override = mat

func triangles() -> int:
	return int(float(_verts.size()) / 3.0)

static func _tone(look: Dictionary, key: String, fallback: String) -> Color:
	return Color.from_string(str(look.get(key, fallback)), Color(fallback))

# A flat shape on the ring: u = metres along it, y = height, nearer = metres toward the middle (what is drawn later lies in front).
func _shape(points: PackedVector2Array, col: Color, nearer: float) -> void:
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	var linear: Color = col.srgb_to_linear()
	for i in tris:
		var a: float = points[i].x / _r
		_verts.append(Vector3(sin(a) * (_r - nearer), points[i].y, -cos(a) * (_r - nearer)))
		_cols.append(linear)

func _box(u0: float, u1: float, y0: float, y1: float, col: Color, nearer: float) -> void:
	_shape(PackedVector2Array([Vector2(u0, y0), Vector2(u1, y0), Vector2(u1, y1), Vector2(u0, y1)]), col, nearer)

# A pointed arch standing on y0: straight to `spring`, then two bows that meet in a tip.
func _arch(u: float, half: float, y0: float, spring: float, tip: float, col: Color, nearer: float) -> void:
	var p := PackedVector2Array([Vector2(u - half, y0), Vector2(u + half, y0)])
	for i in range(6):
		var t: float = float(i) / 5.0
		p.append(Vector2(u + half * cos(t * PI * 0.5) * (1.0 - 0.12 * sin(t * PI)), lerpf(spring, tip, sin(t * PI * 0.5) * (0.75 + 0.25 * t))))
	for i in range(4, -1, -1):
		var t: float = float(i) / 5.0
		p.append(Vector2(u - half * cos(t * PI * 0.5) * (1.0 - 0.12 * sin(t * PI)), lerpf(spring, tip, sin(t * PI * 0.5) * (0.75 + 0.25 * t))))
	_shape(p, col, nearer)

func _spire(u: float, half: float, y0: float, y1: float, col: Color, dark: Color, nearer: float) -> void:
	_shape(PackedVector2Array([Vector2(u - half, y0), Vector2(u + half, y0), Vector2(u, y1)]), col, nearer)
	_shape(PackedVector2Array([Vector2(u + half * 0.15, y0), Vector2(u + half, y0), Vector2(u, y1)]), dark, nearer + 0.05)

# A pen stroke: thick in the middle, a point at both ends.
func _stroke(a: Vector2, b: Vector2, width: float, col: Color, nearer: float) -> void:
	var n: Vector2 = (b - a).orthogonal().normalized() * width
	_shape(PackedVector2Array([a, a.lerp(b, 0.35) + n, b, a.lerp(b, 0.6) - n]), col, nearer)

func _towers(r: float, count: int, col: Color, dark: Color, windows: Color, low: float, high: float, wide: float) -> void:
	_r = r
	var step: float = TAU * r / float(count)
	for i in range(count):
		var u: float = step * (float(i) + _rng.randf_range(-0.28, 0.28))
		var half: float = wide * _rng.randf_range(0.6, 1.15)
		var top: float = _rng.randf_range(low, high) * (0.72 if i % 3 == 1 else 1.0)
		var body: float = top * 0.62
		_box(u - half, u + half, 0.0, body, col, 0.0)
		_box(u + half * 0.25, u + half, 0.0, body, dark, 0.1)
		_spire(u, half * 0.92, body - 0.2, top, col, dark, 0.12)
		for side in [-1.0, 1.0]:
			_spire(u + side * half, half * 0.24, body * 0.8, body + top * 0.17, col, dark, 0.2)
			_box(u + side * half - half * 0.2, u + side * half + half * 0.2, 0.0, body * 0.82, col if side < 0.0 else dark, 0.15)
			# Flying buttress down to the roofs beside it.
			_shape(PackedVector2Array([Vector2(u + side * half, body * 0.72), Vector2(u + side * half * 2.5, body * 0.30), Vector2(u + side * half * 2.5, body * 0.24), Vector2(u + side * half, body * 0.58)]), dark, 0.05)
		if i % 2 == 0:
			for k in [-0.42, 0.0]:
				_arch(u + k * half, half * 0.13, body * 0.62, body * 0.80, body * 0.90, windows, 0.25)
		# Low roofs between the towers, so the sky never touches the ground.
		_box(u - step * 0.6, u + step * 0.6, 0.0, body * _rng.randf_range(0.30, 0.44), dark, -0.3)

func _arcade(r: float, bays: int, lit: Color, shade: Color, ink: Color, glow: Color) -> void:
	_r = r
	var w: float = TAU * r / float(bays)
	for i in range(bays):
		var u: float = w * float(i)
		var h: float = 17.0 + 5.0 * sin(float(i) * 1.9) + _rng.randf_range(-2.0, 3.5)
		var broken: bool = i % 7 == 3
		if broken:
			h *= 0.62
		# The wall of the bay, its gable, and the black opening.
		_box(u - w * 0.5, u + w * 0.5, 0.0, h, shade, 0.0)
		if broken:
			_shape(PackedVector2Array([Vector2(u - w * 0.5, h - 0.1), Vector2(u + w * 0.5, h - 0.1), Vector2(u + w * 0.34, h + 1.4), Vector2(u + w * 0.12, h + 3.6), Vector2(u - w * 0.1, h + 1.1), Vector2(u - w * 0.3, h + 4.8)]), shade, 0.0)
		else:
			_shape(PackedVector2Array([Vector2(u - w * 0.40, h - 0.1), Vector2(u + w * 0.40, h - 0.1), Vector2(u, h + 7.5)]), shade, 0.0)
			_stroke(Vector2(u - w * 0.42, h - 0.4), Vector2(u, h + 7.9), 0.28, ink, 0.12)
			_stroke(Vector2(u, h + 7.9), Vector2(u + w * 0.42, h - 0.4), 0.42, ink, 0.12)
		var tip: float = h * _rng.randf_range(0.80, 0.90)
		_arch(u, w * 0.30, 0.0, tip * 0.58, tip, lit, 0.05)
		_arch(u + 0.12, w * 0.255, 0.0, tip * 0.57, tip * 0.945, ink, 0.10)
		if i % 4 == 1 and not broken:
			# Tall lancets with light behind them, split by black bars.
			for k in range(3):
				var x: float = u + (float(k) - 1.0) * w * 0.135
				_arch(x, w * 0.05, tip * 0.30, tip * 0.58, tip * (0.80 if k == 1 else 0.70), glow, 0.15)
				_box(x - w * 0.06, x + w * 0.06, tip * 0.45, tip * 0.465, ink, 0.2)
		# The pier between two bays: a lit face, a black side, a pinnacle.
		var p: float = u + w * 0.5
		var ph: float = h * _rng.randf_range(0.92, 1.12)
		_box(p - 1.25, p + 0.55, 0.0, ph, lit, 0.30)
		_box(p + 0.55, p + 1.35, 0.0, ph * 0.985, ink, 0.28)
		_box(p - 1.55, p + 1.6, 0.0, 1.7, shade, 0.36)
		_box(p - 1.5, p + 1.5, ph * 0.60, ph * 0.60 + 0.5, ink, 0.34)
		_spire(p - 0.1, 1.35, ph - 0.1, ph + _rng.randf_range(4.5, 8.5), lit, ink, 0.32)
		# A few broken pen strokes, low on the shaded wall only.
		for k in range(3):
			var at := Vector2(u + w * _rng.randf_range(-0.42, 0.30), h * _rng.randf_range(0.12, 0.8))
			_stroke(at, at + Vector2(1.3, 2.6) * _rng.randf_range(0.8, 1.7), 0.13, ink, 0.08)
	# The foot of everything lies in shadow, with an uneven upper edge.
	var edge := PackedVector2Array()
	var length: float = TAU * r
	for i in range(90):
		edge.append(Vector2(length * float(i) / 89.0, 1.0 + 0.7 * sin(float(i) * 1.7) + 0.5 * sin(float(i) * 4.1)))
	for i in range(89):
		_shape(PackedVector2Array([Vector2(edge[i].x, 0.0), Vector2(edge[i + 1].x, 0.0), edge[i + 1], edge[i]]), ink, 0.40)
