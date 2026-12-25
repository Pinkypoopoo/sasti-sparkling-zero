extends MeshInstance3D

# Ink v2's drawn horizon: the far part of an arena as flat painted scenery in three depth layers, like the cut-out backgrounds of an animated
# film. One mesh, one draw call, colours in the vertices, no light. The nearest layer stands a hand's breadth in front of the arena's wall
# (which keeps its collider and is folded away by the arena shader while this is up); the towers behind it only show above it.
# Our own drawing, made here from numbers: nothing traced. 0 Ink Cathedral: a choir with rose windows, 1 Megastructure: slabs, bridges and slots of
# light, 2 Gothic Eclipse: towers over an arcade.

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
var colours: String = "" # a change of finish or tier repaints it
var _verts := PackedVector3Array()
var _cols := PackedColorArray()
var _r: float = 90.0
var _rng := RandomNumberGenerator.new()
var _open: Color = Color.BLACK     # what is seen through an arch: ink, or on the TARGET tier the light behind it
var _open_top: Color = Color.BLACK
var _flat: bool = false            # TARGET tier only until the user has seen it: the other tiers keep the picture they have
var _plane: float = INF            # middle of the bay or tower being drawn, metres along the ring

static func has_region(idx: int) -> bool:
	return idx >= 0 and idx <= 2

func build(idx: int, radius: float, look: Dictionary) -> void:
	region = idx
	colours = str(look.get("sk_open", "")) + str(look.get("sk_far", ""))
	ring = radius
	name = "Skyline"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 400.0
	_beams.clear()
	_verts.clear()
	_cols.clear()
	_rng.seed = 7411
	var far: Color = _tone(look, "sk_far", "#74202a")
	var mid: Color = _tone(look, "sk_mid", "#48161f")
	var lit: Color = _tone(look, "sk_lit", "#3d2529")
	var shade: Color = _tone(look, "sk_shade", "#21141a")
	var ink: Color = _tone(look, "sk_ink", "#0b090c")
	var glow: Color = _tone(look, "sk_glow", "#c23a2e")
	_flat = look.has("sk_open")
	_open = _tone(look, "sk_open", str(look.get("sk_ink", "#0b090c")))
	_open_top = _tone(look, "sk_open_top", str(look.get("sk_open", look.get("sk_ink", "#0b090c"))))
	_rng.seed = 7411 + idx * 131
	match idx:
		0:
			_towers(radius + 62.0, 13, far, far.darkened(0.14), far.lightened(0.12), 60.0, 104.0, 15.0)
			_choir(radius + 24.0, 9, mid, mid.darkened(0.22), glow)
			_arcade(radius - 0.35, 36, lit, shade, ink, glow)
		1:
			_slabs(radius + 66.0, 15, far, far.darkened(0.15), far.lightened(0.14), 58.0, 128.0, 17.0)
			_slabs(radius + 26.0, 12, mid, mid.darkened(0.25), glow, 34.0, 78.0, 14.0)
			_bulwark(radius - 0.35, 38, lit, shade, ink, glow)
		_:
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
	_hang_beams(_open)

# TARGET tier: light that falls through the arches and lies on the floor, one long sheet per arch, brightest at the opening.
const BEAM_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
uniform vec3 beam : source_color = vec3(1.0, 0.35, 0.15);
uniform float strength = 0.35;
void fragment() {
	float side = 1.0 - pow(abs(UV.x * 2.0 - 1.0), 2.5);
	float bars = 1.0 - 0.55 * (step(abs(UV.x - 0.36), 0.025) + step(abs(UV.x - 0.64), 0.025));
	float dust = 0.85 + 0.15 * sin(UV.y * 9.0 - TIME * 0.35 + UV2.x * 6.0) * sin(UV.x * 11.0 + UV2.x * 3.0);
	ALBEDO = grade_glow(beam * strength * side * bars * dust * pow(1.0 - UV.y, 1.6));
}
"""
var _beams: Array[Vector4] = [] # u, half width, height, ring

func _hang_beams(colour: Color) -> void:
	for c in get_children():
		c.queue_free()
	if _beams.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(_beams.size()):
		var b: Vector4 = _beams[i]
		var turn: float = b.x / b.w
		var out := Vector3(sin(turn), 0.0, -cos(turn))
		var along := Vector3(cos(turn), 0.0, sin(turn))
		var reach: float = b.z * 2.6
		for layer in range(2): # two sheets at different heights, so the light has a body
			var hi: float = b.z * (0.95 if layer == 0 else 0.45)
			var a0: Vector3 = out * (b.w - 0.6) - along * b.y + Vector3.UP * hi
			var a1: Vector3 = out * (b.w - 0.6) + along * b.y + Vector3.UP * hi
			var b0: Vector3 = out * (b.w - reach) - along * b.y * 1.25 + Vector3.UP * 0.06
			var b1: Vector3 = out * (b.w - reach) + along * b.y * 1.25 + Vector3.UP * 0.06
			for v in [[a0, 0.0, 0.0], [a1, 1.0, 0.0], [b1, 1.0, 1.0], [a0, 0.0, 0.0], [b1, 1.0, 1.0], [b0, 0.0, 1.0]]:
				st.set_uv(Vector2(v[1], v[2]))
				st.set_uv2(Vector2(float(i), 0.0))
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "Beams"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BEAM_CODE
	mat.set_shader_parameter("beam", colour)
	mi.material_override = mat
	add_child(mi)

func set_beams(strength: float) -> void:
	for c in get_children():
		((c as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("strength", strength)
		(c as MeshInstance3D).visible = strength > 0.0

func triangles() -> int:
	return int(float(_verts.size()) / 3.0)

static func _tone(look: Dictionary, key: String, fallback: String) -> Color:
	return Color.from_string(str(look.get(key, fallback)), Color(fallback))

# A flat shape on the ring: u = metres along it, y = height, nearer = metres toward the middle (what is drawn later lies in front).
func _shape(points: PackedVector2Array, col: Color, nearer: float) -> void:
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	var linear: Color = col.srgb_to_linear()
	if _flat and _plane < INF:
		# On the flat face of its own bay or tower. Bent round the ring, a wide wall bulged 20 cm in front of the arch that was drawn on it and hid it.
		var turn: float = _plane / _r
		var out: Vector3 = Vector3(sin(turn), 0.0, -cos(turn)) * (_r - nearer)
		var along := Vector3(cos(turn), 0.0, sin(turn))
		for i in tris:
			_verts.append(out + along * (points[i].x - _plane) + Vector3.UP * points[i].y)
			_cols.append(linear)
		return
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
		_plane = u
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

# Great gables with a round window each, a low nave between them.
func _choir(r: float, count: int, col: Color, dark: Color, glow: Color) -> void:
	_r = r
	var step: float = TAU * r / float(count)
	for i in range(count):
		var u: float = step * (float(i) + _rng.randf_range(-0.12, 0.12))
		var half: float = _rng.randf_range(11.0, 15.0)
		var body: float = _rng.randf_range(26.0, 36.0)
		_box(u - step * 0.6, u + step * 0.6, 0.0, body * 0.55, dark, -0.3)
		_shape(PackedVector2Array([Vector2(u - half, 0.0), Vector2(u + half, 0.0), Vector2(u + half, body), Vector2(u, body + half * 1.5), Vector2(u - half, body)]), col, 0.0)
		_shape(PackedVector2Array([Vector2(u + half * 0.3, 0.0), Vector2(u + half, 0.0), Vector2(u + half, body), Vector2(u + half * 0.3, body + half * 1.05)]), dark, 0.05)
		for side in [-1.0, 1.0]:
			_box(u + side * half - 1.7, u + side * half + 1.7, 0.0, body * 1.12, col if side < 0.0 else dark, 0.10)
			_spire(u + side * half, 2.1, body * 1.1, body * 1.1 + 15.0, col, dark, 0.12)
		if i % 2 == 0:
			_rose(Vector2(u, body * 0.98), half * 0.40, glow, dark, 0.2)

func _rose(at: Vector2, rad: float, glow: Color, bars: Color, nearer: float) -> void:
	var rim := PackedVector2Array()
	var pane := PackedVector2Array()
	for i in range(20):
		var d := Vector2.from_angle(TAU * float(i) / 20.0)
		rim.append(at + d * rad * 1.18)
		pane.append(at + d * rad)
	_shape(rim, bars.darkened(0.3), nearer)
	_shape(pane, glow, nearer + 0.05)
	for i in range(6):
		var d := Vector2.from_angle(PI * float(i) / 6.0)
		var n: Vector2 = d.orthogonal() * rad * 0.055
		_shape(PackedVector2Array([at - d * rad + n, at + d * rad + n, at + d * rad - n, at - d * rad - n]), bars, nearer + 0.1)

# Blocks without scale: stepped heads, arms that hang over nothing, bridges from one to the next, rows of lit slots.
func _slabs(r: float, count: int, col: Color, dark: Color, windows: Color, low: float, high: float, wide: float) -> void:
	_r = r
	var step: float = TAU * r / float(count)
	for i in range(count):
		var u: float = step * (float(i) + _rng.randf_range(-0.2, 0.2))
		var half: float = wide * _rng.randf_range(0.55, 1.1)
		var top: float = _rng.randf_range(low, high) * (0.6 if i % 3 == 1 else 1.0)
		var notch: float = half * _rng.randf_range(0.4, 0.9)
		_box(u - step * 0.6, u + step * 0.6, 0.0, low * _rng.randf_range(0.35, 0.5), dark, -0.3)
		_shape(PackedVector2Array([Vector2(u - half, 0.0), Vector2(u + half, 0.0), Vector2(u + half, top * 0.86), Vector2(u + half - notch, top * 0.86), Vector2(u + half - notch, top), Vector2(u - half, top * 0.97)]), col, 0.0)
		_box(u + half * 0.45, u + half, 0.0, top * 0.86, dark, 0.05)
		var arm: float = -1.0 if i % 2 == 0 else 1.0
		var y: float = top * _rng.randf_range(0.5, 0.72)
		_shape(PackedVector2Array([Vector2(u + arm * half * 0.9, y), Vector2(u + arm * half * 2.1, y + 1.0), Vector2(u + arm * half * 2.1, y + top * 0.09), Vector2(u + arm * half * 0.9, y + top * 0.12)]), dark, 0.08)
		_box(u, u + step, low * 0.62, low * 0.62 + 1.6, dark, -0.2)
		for k in range(3):
			var ly: float = top * _rng.randf_range(0.3, 0.8)
			if i % 2 == 0:
				_box(u - half * 0.8, u - half * _rng.randf_range(-0.2, 0.4), ly, ly + 0.9, windows, 0.12)

# The arena's own wall there: plates of uneven height between girders, a few gates with light behind them, crossed braces and cables.
func _bulwark(r: float, bays: int, lit: Color, shade: Color, ink: Color, glow: Color) -> void:
	_r = r
	var w: float = TAU * r / float(bays)
	for i in range(bays):
		var u: float = w * float(i)
		var h: float = 15.0 + 7.0 * sin(float(i) * 2.3) + _rng.randf_range(-2.0, 5.0)
		_shape(PackedVector2Array([Vector2(u - w * 0.5, 0.0), Vector2(u + w * 0.5, 0.0), Vector2(u + w * 0.5, h * 0.86), Vector2(u + w * 0.18, h * 0.86), Vector2(u + w * 0.10, h), Vector2(u - w * 0.5, h)]), shade, 0.0)
		# One plate lies in the light, its seams are ink.
		var y0: float = h * _rng.randf_range(0.30, 0.42)
		_shape(PackedVector2Array([Vector2(u - w * 0.40, y0), Vector2(u + w * 0.30, y0), Vector2(u + w * 0.30, h * 0.74), Vector2(u + w * 0.16, h * 0.80), Vector2(u - w * 0.40, h * 0.80)]), lit, 0.05)
		_box(u - w * 0.5, u + w * 0.5, y0 - 0.55, y0, ink, 0.12)
		if i % 5 == 2:
			_box(u - w * 0.24, u + w * 0.24, 0.0, y0 * 0.92, ink, 0.14)
			_box(u - w * 0.17, u + w * 0.17, y0 * 0.62, y0 * 0.74, glow, 0.2)
			_box(u - w * 0.03, u + w * 0.03, 0.0, y0 * 0.62, glow, 0.2)
		elif i % 5 == 4:
			for k in range(4):
				_box(u - w * 0.34, u - w * 0.34 + w * 0.12 * float(1 + (k + i) % 4), h * 0.46 + float(k) * 1.1, h * 0.46 + float(k) * 1.1 + 0.42, glow, 0.2)
		else:
			_stroke(Vector2(u - w * 0.40, y0), Vector2(u + w * 0.30, h * 0.78), 0.20, ink, 0.15)
			if i % 2 == 0:
				_stroke(Vector2(u + w * 0.30, y0), Vector2(u - w * 0.40, h * 0.78), 0.15, ink, 0.15)
		# The girder between two bays, with its flanges, and a cable that sags to the next.
		var p: float = u + w * 0.5
		var ph: float = h * _rng.randf_range(1.0, 1.35)
		_box(p - 1.5, p + 0.4, 0.0, ph, lit, 0.30)
		_box(p + 0.4, p + 1.3, 0.0, ph, ink, 0.28)
		for k in range(3):
			var fy: float = ph * (0.25 + 0.3 * float(k))
			_box(p - 2.0, p + 1.8, fy, fy + 0.7, shade, 0.34)
			_box(p - 2.0, p + 1.8, fy - 0.25, fy, ink, 0.34)
		_stroke(Vector2(p, ph * 0.98), Vector2(p + w * 0.5, ph * 0.72), 0.10, ink, 0.4)
		_stroke(Vector2(p + w * 0.5, ph * 0.72), Vector2(p + w, ph * 0.90), 0.10, ink, 0.4)
	_foot(r, ink)

func _arcade(r: float, bays: int, lit: Color, shade: Color, ink: Color, glow: Color) -> void:
	_r = r
	var w: float = TAU * r / float(bays)
	for i in range(bays):
		var u: float = w * float(i)
		_plane = u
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
		_arch(u + 0.12, w * 0.255, 0.0, tip * 0.57, tip * 0.945, _open_top, 0.10)
		if not _open.is_equal_approx(_open_top):
			_beams.append(Vector4(u + 0.12, w * 0.255, tip, r))
			# Light behind the arch, brightest at the ground, and two thin columns standing before it.
			_shape(PackedVector2Array([Vector2(u + 0.12 - w * 0.255, 0.0), Vector2(u + 0.12 + w * 0.255, 0.0), Vector2(u + 0.12 + w * 0.255, tip * 0.24), Vector2(u + 0.12, tip * 0.42), Vector2(u + 0.12 - w * 0.255, tip * 0.30)]), _open, 0.12)
			for k in [-0.085, 0.085]:
				_box(u + 0.12 + w * k - 0.16, u + 0.12 + w * k + 0.16, 0.0, tip * 0.84, ink, 0.18)
			_box(u + 0.12 - w * 0.255, u + 0.12 + w * 0.255, tip * 0.56, tip * 0.585, ink, 0.18)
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
	_plane = INF
	_foot(r, ink)

# The foot of everything lies in shadow, with an uneven upper edge.
func _foot(r: float, ink: Color) -> void:
	var edge := PackedVector2Array()
	var length: float = TAU * r
	for i in range(90):
		edge.append(Vector2(length * float(i) / 89.0, 1.0 + 0.7 * sin(float(i) * 1.7) + 0.5 * sin(float(i) * 4.1)))
	for i in range(89):
		_shape(PackedVector2Array([Vector2(edge[i].x, 0.0), Vector2(edge[i + 1].x, 0.0), edge[i + 1], edge[i]]), ink, 0.40)
