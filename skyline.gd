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
uniform float stir = 0.0;
//FADE_UNIFORM
void fragment() {
//FADE_FRAG
	vec3 col = COLOR.rgb;
	if (COLOR.a < 0.95) { // TARGET: light behind glass. Fire: it breathes, and now and then it ducks
		float t = floor(TIME * 12.0) / 12.0;
		float p = COLOR.a * 61.0;
		float breath = sin(t * 2.1 + p) * 0.5 + sin(t * 5.3 + p * 1.7) * 0.3 + sin(t * 11.0 + p * 2.3) * 0.2;
		float duck = step(0.93, sin(t * 0.9 + p * 3.1)) * step(0.0, sin(t * 17.0 + p));
		col *= 1.0 + 0.13 * breath - 0.30 * duck - 0.35 * stir * (0.5 + 0.5 * sin(t * 23.0 + p));
	}
	ALBEDO = GRADE_VIEW(col);
}
"""

# TARGET: what is drawn on the wall stands up to a metre before the solid one, so a column can come between the lens and a fighter. There it dissolves
# behind a torn edge round him: `cover` = where a fighter is on the picture (uv), how far away (m) and how far round him it dissolves (picture heights, 0 = nowhere).
const FADE_UNIFORM: String = "uniform vec4 cover_a = vec4(0.0);\nuniform vec4 cover_b = vec4(0.0);\nuniform float cover_max = 0.9;"
const FADE_FRAG: String = """
	for (int i = 0; i < 2; i++) {
		vec4 c = i == 0 ? cover_a : cover_b;
		vec2 d = (SCREEN_UV - c.xy) * vec2(1.5 * VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0); // a man is taller than wide
		float turn = atan(d.y, d.x) * 1.75; // eleven teeth, no two alike: torn paper, one clean line for the finish to find (a dither gave it a thousand)
		float tooth = abs(fract(turn) - 0.5) * (0.12 + 0.10 * sin(floor(turn) * 2.4));
		if (c.w > 0.0 && -VERTEX.z < c.z - 0.05 && length(d) < c.w * cover_max * (0.80 + tooth)) {
			discard;
		}
	}
"""
const BODY_M: float = 1.15 # the circle round a fighter's middle that holds head and feet

# The same sum as in the shader without the teeth, for one point of the picture: 0 = drawn, 1 = gone.
static func gone_at(c: Vector4, uv: Vector2, far: float, aspect: float) -> float:
	if c.w <= 0.0 or far > c.z - 0.05:
		return 0.0
	return 1.0 if ((uv - Vector2(c.x, c.y)) * Vector2(1.5 * aspect, 1.0)).length() < c.w * 0.80 else 0.0

# Where this fighter is on the picture; w = 0 when he is not on it.
static func cover_of(cam: Camera3D, middle: Vector3) -> Vector4:
	var at: Vector3 = cam.global_transform.affine_inverse() * middle
	if at.z > -0.3:
		return Vector4.ZERO
	var view: Vector2 = cam.get_viewport().get_visible_rect().size
	var uv: Vector2 = cam.unproject_position(middle) / view
	return Vector4(uv.x, uv.y, -at.z, BODY_M / (2.0 * -at.z * tan(deg_to_rad(cam.fov) * 0.5)))

func set_cover(a: Vector4, b: Vector4, most: float) -> void:
	var mat := material_override as ShaderMaterial
	mat.set_shader_parameter("cover_a", a)
	mat.set_shader_parameter("cover_b", b)
	mat.set_shader_parameter("cover_max", most)

var region: int = -1
var ring: float = 0.0
var colours: String = "" # a change of finish or tier repaints it
var _verts := PackedVector3Array()
var _cols := PackedColorArray()
var _r: float = 90.0
var _rng := RandomNumberGenerator.new()
var _open: Color = Color.BLACK     # what is seen through an arch: ink, or on the TARGET tier the light behind it
var _open_top: Color = Color.BLACK
const Court := preload("res://arena_court.gd")
var arches: Array[Vector4] = []    # TARGET, arcade: middle along the ring, tip of the arch, width, 1 = a ruin (target_life.gd hangs things there)
var bay_r: float = 90.0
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
	arches.clear()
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
			if _flat: # TARGET: the inside of a nave, light behind the glass
				_towers(radius + 62.0, 13, far, far.darkened(0.3), far.lightened(0.12), 70.0, 116.0, 13.0)
				_nave(radius - 0.35, 15, lit, shade, ink, glow)
				_finish_mesh()
				return
			_towers(radius + 62.0, 13, far, far.darkened(0.14), far.lightened(0.12), 60.0, 104.0, 15.0)
			_choir(radius + 24.0, 9, mid, mid.darkened(0.22), glow)
			_arcade(radius - 0.35, 36, lit, shade, ink, glow)
		1:
			if _flat: # TARGET: the wall of a machine without scale, light in its slots
				_slabs(radius + 70.0, 15, far, far.darkened(0.3), far.lightened(0.2), 70.0, 150.0, 15.0)
				_slabs(radius + 28.0, 12, mid, mid.darkened(0.35), glow, 44.0, 92.0, 12.0)
				_engine(radius - 0.35, 14, lit, shade, ink, glow)
				_finish_mesh()
				return
			_slabs(radius + 66.0, 15, far, far.darkened(0.15), far.lightened(0.14), 58.0, 128.0, 17.0)
			_slabs(radius + 26.0, 12, mid, mid.darkened(0.25), glow, 34.0, 78.0, 14.0)
			_bulwark(radius - 0.35, 38, lit, shade, ink, glow)
		_:
			_towers(radius + 62.0, 21, far, far.darkened(0.16), far.lightened(0.10), 74.0, 122.0, 9.0)
			_towers(radius + 28.0, 17, mid, mid.darkened(0.25), glow, 52.0, 88.0, 11.0)
			_door = Court.bay(Court.OUT, 44) if _flat else -1
			_arcade(radius - 0.35, 44, lit, shade, ink, glow)
			_door = -1
			if _flat:
				_passage(radius, lit, shade, ink, glow)
	_finish_mesh()

func _finish_mesh() -> void:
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
		mat.shader.code = SHADER_CODE.replace("//FADE_UNIFORM", FADE_UNIFORM).replace("//FADE_FRAG", FADE_FRAG) if _flat else SHADER_CODE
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

func set_stir(power: float) -> void:
	(material_override as ShaderMaterial).set_shader_parameter("stir", power)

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
	if _flat and region == 2 and _plane < INF and (col.is_equal_approx(_open) or col.is_equal_approx(_open_top)):
		linear.a = 0.05 + 0.85 * fposmod(_plane * 0.0618, 1.0) # every bay flickers in its own time
	if _flat and _plane < INF:
		# On the flat face of its own bay or tower. Bent round the ring, a wide wall bulged 20 cm in front of the arch that was drawn on it and hid it.
		var turn: float = _plane / _r
		var out: Vector3 = Vector3(sin(turn), 0.0, -cos(turn)) * (_r - nearer)
		var along := Vector3(cos(turn), 0.0, sin(turn))
		for i in tris:
			_verts.append(_shift + out + along * (points[i].x - _plane) + Vector3.UP * points[i].y)
			_cols.append(linear)
		return
	for i in tris:
		var a: float = points[i].x / _r
		_verts.append(_shift + Vector3(sin(a) * (_r - nearer), points[i].y, -cos(a) * (_r - nearer)))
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
		if _flat and region == Court.REGION and absf(wrapf(step * float(i) / r - atan2(Court.OUT.x, -Court.OUT.z), -PI, PI)) < 0.40:
			continue # there lies the court behind the east gate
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
		if i == _door:
			_portal(u, w, lit, shade, ink, glow)
			continue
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
		if _flat and _shift == Vector3.ZERO:
			arches.append(Vector4(u, tip, w, 1.0 if broken else 0.0))
			bay_r = r
		_arch(u, w * 0.30, 0.0, tip * 0.58, tip, lit, 0.05)
		_arch(u + 0.12, w * 0.255, 0.0, tip * 0.57, tip * 0.945, _open_top, 0.10)
		if not _open.is_equal_approx(_open_top):
			if _shift == Vector3.ZERO:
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

var _door: int = -1                # the bay with the gate in it
var _door_u: float = 0.0
var _shift := Vector3.ZERO         # the ring being drawn stands round this place

# A bay that is a way through: a wall with a tall opening, a gable, two lit posts. The gate itself is a part of its own (it can be drawn up).
func _portal(u: float, w: float, lit: Color, shade: Color, ink: Color, glow: Color) -> void:
	_door_u = u
	var h: float = 21.0
	var half: float = Court.HALF
	var top: float = Court.HIGH
	_box(u - w * 0.5, u - half, 0.0, h, shade, 0.0)
	_box(u + half, u + w * 0.5, 0.0, h, shade, 0.0)
	_box(u - half, u + half, top, h, shade, 0.0)
	_shape(PackedVector2Array([Vector2(u - w * 0.44, h - 0.1), Vector2(u + w * 0.44, h - 0.1), Vector2(u, h + 10.0)]), shade, 0.0)
	_stroke(Vector2(u - w * 0.46, h - 0.4), Vector2(u, h + 10.4), 0.30, ink, 0.12)
	_stroke(Vector2(u, h + 10.4), Vector2(u + w * 0.46, h - 0.4), 0.45, ink, 0.12)
	_shape(PackedVector2Array([Vector2(u - half - 0.7, top - 0.1), Vector2(u - half, top - 0.1), Vector2(u, top + 3.4), Vector2(u + half, top - 0.1), Vector2(u + half + 0.7, top - 0.1), Vector2(u, top + 4.6)]), lit, 0.12)
	_wheel(Vector2(u, h - 3.6), 2.3, ink, glow)
	for s in [-1.0, 1.0]:
		var x: float = u + float(s) * (half + 0.62)
		_box(x - 0.62, x + 0.62, 0.0, top + 0.4, lit, 0.30)
		_box(x - 0.85, x + 0.85, 0.0, 1.5, ink, 0.34)
		_box(x - 0.85, x + 0.85, top - 0.2, top + 0.6, ink, 0.34)
		_spire(x, 0.8, top + 0.5, top + 5.5, lit, ink, 0.32)

# Behind the gate: two walls with small lights, and the court, an arcade of its own.
func _passage(radius: float, lit: Color, shade: Color, ink: Color, glow: Color) -> void:
	var across := Vector3(Court.OUT.z, 0.0, -Court.OUT.x)
	for s in [-1.0, 1.0]:
		var foot: Vector3 = Court.OUT * radius + across * float(s) * (Court.HALF - 0.05)
		_flat_wall(foot, Court.OUT, Court.PASSAGE + 0.6, 12.0, -across * float(s), lit, shade, ink, glow)
	_shift = Court.middle(radius)
	_door = Court.bay(-Court.OUT, Court.BAYS)
	_arcade(Court.COURT - 0.35, Court.BAYS, lit, shade, ink, glow)
	_door = -1
	_shift = Vector3.ZERO

func _flat_wall(from: Vector3, along: Vector3, long: float, high: float, face: Vector3, lit: Color, shade: Color, ink: Color, glow: Color) -> void:
	var quad: Callable = func(a: float, b: float, y0: float, y1: float, col: Color, nearer: float) -> void:
		var linear: Color = col.srgb_to_linear()
		if col.is_equal_approx(glow):
			linear.a = 0.05 + 0.85 * fposmod(a * 0.31, 1.0)
		var p: Vector3 = from + face * nearer
		for v in [[a, y0], [b, y0], [b, y1], [a, y0], [b, y1], [a, y1]]:
			_verts.append(p + along * float(v[0]) + Vector3.UP * float(v[1]))
			_cols.append(linear)
	quad.call(0.0, long, 0.0, high, shade, 0.0)
	quad.call(0.0, long, high - 0.5, high, lit, 0.04)
	quad.call(0.0, long, 0.0, 1.1, ink, 0.04)
	var x: float = 2.2
	while x < long - 1.0:
		quad.call(x - 0.62, x + 0.62, 1.7, 5.2, ink, 0.05)
		quad.call(x - 0.44, x + 0.44, 1.9, 5.0, glow, 0.08)
		quad.call(x + 1.5, x + 2.1, 0.0, high + 1.4, lit, 0.10)
		quad.call(x + 2.1, x + 2.4, 0.0, high + 1.2, ink, 0.09)
		x += 4.4

# TARGET, Ink Cathedral: bays as wide as a house between clustered columns, a rose window of nine metres over a row of lancets in every third one, three
# tall lancets in the others, ribs that meet over them, and candles at the foot.
func _nave(r: float, bays: int, lit: Color, shade: Color, ink: Color, ember: Color) -> void:
	_r = r
	var w: float = TAU * r / float(bays)
	for i in range(bays):
		var u: float = w * float(i)
		_plane = u
		var h: float = 47.0 + _rng.randf_range(-3.0, 5.0)
		_box(u - w * 0.52, u + w * 0.52, 0.0, h, shade, 0.0)
		_arch(u, w * 0.43, 0.0, h * 0.60, h * 0.97, lit, 0.04)
		_arch(u, w * 0.40, 0.0, h * 0.60, h * 0.94, shade, 0.08)
		if i % 3 == 0:
			var mid := Vector2(u, h * 0.60)
			_wheel(mid, 9.2, ink, ember)
			for k in range(5):
				_window(u + (float(k) - 2.0) * w * 0.135, w * 0.047, 4.5, h * 0.26, h * 0.32 - absf(float(k) - 2.0) * 0.8, ink)
			_beams.append(Vector4(u, w * 0.20, h * 0.62, r))
		else:
			for k in range(3):
				var x: float = u + (float(k) - 1.0) * w * 0.235
				var tall: float = h * (0.80 if k == 1 else 0.64)
				_window(x, w * 0.082, 5.0, tall * 0.76, tall, ink)
				if k == 1:
					_beams.append(Vector4(x, w * 0.10, tall, r))
			_box(u - w * 0.36, u + w * 0.36, h * 0.335, h * 0.345, ink, 0.30)
		# Ribs that spring from the columns and meet above the glass.
		for side in [-1.0, 1.0]:
			_stroke(Vector2(u + side * w * 0.46, h * 0.52), Vector2(u + side * w * 0.05, h * 0.985), 0.62, ink, 0.32)
			_stroke(Vector2(u + side * w * 0.47, h * 0.46), Vector2(u + side * w * 0.12, h * 0.93), 0.22, lit, 0.36)
		# Clustered column: four shafts, one of them in the light, rings and a heavy foot.
		var p: float = u + w * 0.5
		_box(p - 2.6, p + 2.6, 0.0, h * 1.02, shade.darkened(0.25), 0.40)
		_box(p - 2.2, p - 1.2, 0.0, h, lit, 0.46)
		_box(p - 0.7, p + 0.2, 0.0, h, shade, 0.46)
		_box(p + 0.9, p + 2.4, 0.0, h, ink, 0.46)
		for k in range(3):
			_box(p - 3.0, p + 3.0, h * (0.20 + 0.22 * float(k)), h * (0.20 + 0.22 * float(k)) + 0.9, ink, 0.52)
			_box(p - 3.0, p + 0.4, h * (0.20 + 0.22 * float(k)) + 0.55, h * (0.20 + 0.22 * float(k)) + 0.9, lit, 0.54)
		_box(p - 3.6, p + 3.6, 0.0, 2.6, shade, 0.56)
		_box(p - 3.6, p + 3.6, 2.3, 2.6, lit, 0.58)
		# Candles: a bank of small flames before the wall, never two of one height.
		for k in range(9):
			var x: float = u + w * (float(k) - 4.0) * 0.082 + _rng.randf_range(-0.4, 0.4)
			var y: float = 1.5 + _rng.randf_range(0.0, 1.3)
			_box(x - 0.18, x + 0.18, 0.0, y, lit.lightened(0.25), 0.60)
			_shape(PackedVector2Array([Vector2(x - 0.34, y + 0.35), Vector2(x, y - 0.06), Vector2(x + 0.34, y + 0.35), Vector2(x + 0.05, y + 1.75)]), ember, 0.64)
	_plane = INF
	_foot(r, ink)

# A lancet with light behind it: glass in three tones, brightest low down, lead bars across it.
func _window(u: float, half: float, y0: float, spring: float, tip: float, ink: Color) -> void:
	_arch(u, half * 1.22, y0 - 0.6, spring, tip + half * 0.7, ink, 0.12)
	_arch(u, half, y0, spring, tip, _open_top, 0.16)
	_shape(PackedVector2Array([Vector2(u - half, y0), Vector2(u + half, y0), Vector2(u + half, lerpf(y0, spring, 0.62)), Vector2(u, lerpf(y0, spring, 0.82)), Vector2(u - half, lerpf(y0, spring, 0.70))]), _open_top.lerp(_open, 0.55), 0.18)
	_shape(PackedVector2Array([Vector2(u - half, y0), Vector2(u + half, y0), Vector2(u + half, lerpf(y0, spring, 0.30)), Vector2(u, lerpf(y0, spring, 0.46)), Vector2(u - half, lerpf(y0, spring, 0.36))]), _open, 0.20)
	_box(u - 0.13, u + 0.13, y0, tip * 0.985, ink, 0.24)
	var y: float = y0 + half * 1.6
	while y < spring:
		_box(u - half, u + half, y, y + 0.22, ink, 0.24)
		y += half * 1.9

# The rose window: twelve petals of light round an ember heart.
func _wheel(at: Vector2, rad: float, ink: Color, ember: Color) -> void:
	var rim := PackedVector2Array()
	var pane := PackedVector2Array()
	for i in range(36):
		var d := Vector2.from_angle(TAU * float(i) / 36.0)
		rim.append(at + d * rad * 1.14)
		pane.append(at + d * rad)
	_shape(rim, ink, 0.12)
	_shape(pane, _open_top, 0.16)
	for i in range(12):
		var turn: float = TAU * float(i) / 12.0
		var petal := PackedVector2Array()
		for k in range(12):
			var a: float = TAU * float(k) / 12.0
			petal.append(at + Vector2(rad * (0.64 + 0.27 * cos(a)), rad * 0.150 * sin(a) * (1.0 + 0.45 * cos(a))).rotated(turn))
		_shape(petal, _open if i % 2 == 0 else _open_top.lerp(_open, 0.6), 0.20)
		var n: Vector2 = Vector2.from_angle(turn + TAU / 24.0)
		_shape(PackedVector2Array([at + n * rad * 0.30 + n.orthogonal() * 0.16, at + n * rad + n.orthogonal() * 0.22, at + n * rad - n.orthogonal() * 0.22, at + n * rad * 0.30 - n.orthogonal() * 0.16]), ink, 0.24)
	for ring_k in [[0.34, ink, 0.26], [0.27, ember, 0.28], [0.12, _open, 0.30]]:
		var disc := PackedVector2Array()
		for i in range(20):
			disc.append(at + Vector2.from_angle(TAU * float(i) / 20.0) * rad * float(ring_k[0]))
		_shape(disc, ring_k[1], ring_k[2])

# TARGET, Megastructure: no arch anywhere. Blocks that climb out of the picture, cut by slots of light of every width; a turbine as wide as a house, gates that
# step inward to a burning middle, decks and pipes across it all.
func _engine(r: float, bays: int, lit: Color, shade: Color, ink: Color, glow: Color) -> void:
	_r = r
	var w: float = TAU * r / float(bays)
	for i in range(bays):
		var u: float = w * float(i)
		_plane = u
		var h: float = 44.0 + 16.0 * sin(float(i) * 2.1) + _rng.randf_range(-3.0, 6.0)
		_box(u - w * 0.52, u + w * 0.52, 0.0, h, shade, 0.0)
		_shape(PackedVector2Array([Vector2(u - w * 0.44, h * 0.55), Vector2(u + w * 0.12, h * 0.55), Vector2(u + w * 0.12, h * 0.90), Vector2(u - w * 0.10, h * 0.90), Vector2(u - w * 0.10, h * 0.98), Vector2(u - w * 0.44, h * 0.98)]), lit, 0.04)
		match i % 4:
			0: # slots of every width, floor to sky
				var x: float = u - w * 0.38
				while x < u + w * 0.36:
					var wide: float = [0.5, 1.9, 0.8, 3.0, 0.6][_rng.randi() % 5]
					var top: float = h * _rng.randf_range(0.42, 0.93)
					_box(x - 0.45, x + wide + 0.45, 0.0, top + 0.6, ink, 0.10)
					_box(x, x + wide, 0.0, top, _open_top, 0.14)
					_box(x, x + wide, 0.0, top * 0.55, _open, 0.17)
					if wide > 1.5:
						_beams.append(Vector4(x + wide * 0.5, wide * 0.55, minf(top, 24.0), r))
						var bar: float = _rng.randf_range(2.0, 4.0)
						while bar < top:
							_box(x - 0.3, x + wide + 0.3, bar, bar + 0.5, ink, 0.22)
							bar += _rng.randf_range(3.0, 6.5)
					x += wide + _rng.randf_range(1.6, 3.4)
			1: # plates and rows of small lights
				for k in range(7):
					var y: float = h * (0.12 + 0.115 * float(k))
					var from: float = _rng.randf_range(-0.40, 0.0)
					_box(u + w * from, u + w * (from + _rng.randf_range(0.08, 0.34)), y, y + 0.7, glow, 0.16)
					_box(u - w * 0.46, u + w * 0.46, y - 1.0, y - 0.7, ink, 0.12)
			2: # the turbine
				_turbine(Vector2(u, 17.0), 12.0, ink, shade)
				_beams.append(Vector4(u, 7.0, 24.0, r))
			3: # a gate that steps inward
				for k in range(5):
					var f: float = 1.0 - 0.17 * float(k)
					_shape(PackedVector2Array([Vector2(u - w * 0.40 * f, 0.0), Vector2(u + w * 0.40 * f, 0.0), Vector2(u + w * 0.33 * f, 31.0 * f), Vector2(u - w * 0.33 * f, 31.0 * f)]), [ink, lit, ink, _open_top, _open][k], 0.10 + 0.04 * float(k))
				_box(u - 0.5, u + 0.5, 0.0, 31.0 * 0.45, ink, 0.32)
				_beams.append(Vector4(u, w * 0.13, 16.0, r))
		# Between two bays a pylon that leans out over the ring, with a deck and pipes to the next.
		var p: float = u + w * 0.5
		var ph: float = h * _rng.randf_range(0.9, 1.25)
		_shape(PackedVector2Array([Vector2(p - 3.4, 0.0), Vector2(p + 2.6, 0.0), Vector2(p + 1.5, ph), Vector2(p - 2.0, ph)]), shade.darkened(0.3), 0.40)
		_shape(PackedVector2Array([Vector2(p - 3.4, 0.0), Vector2(p - 1.9, 0.0), Vector2(p - 1.3, ph), Vector2(p - 2.0, ph)]), lit, 0.44)
		for k in range(5):
			_box(p - 3.6, p + 2.9, 4.0 + 8.0 * float(k), 4.9 + 8.0 * float(k), ink, 0.48)
		_box(p - 0.35, p + 0.35, 5.6, 11.0, glow, 0.50)
		var deck: float = _rng.randf_range(22.0, 34.0)
		_box(p - w * 0.30, p + w * 0.36, deck, deck + 1.7, ink, 0.52)
		_box(p - w * 0.30, p + w * 0.36, deck + 1.25, deck + 1.7, lit, 0.55)
		for k in range(3):
			_stroke(Vector2(p - 2.0, deck - 1.0 - 2.4 * float(k)), Vector2(p + w * 0.55, deck - 5.0 - 2.4 * float(k)), 0.26, ink, 0.50)
	_plane = INF
	_foot(r, ink)

func _turbine(at: Vector2, rad: float, ink: Color, shade: Color) -> void:
	for disc_k in [[1.16, ink, 0.10], [1.07, shade, 0.12], [1.0, _open_top, 0.14], [0.80, _open, 0.16]]:
		var disc := PackedVector2Array()
		for i in range(40):
			var q: Vector2 = at + Vector2.from_angle(TAU * float(i) / 40.0) * rad * float(disc_k[0])
			disc.append(Vector2(q.x, maxf(q.y, 0.0)))
		_shape(disc, disc_k[1], disc_k[2])
	for i in range(14):
		var turn: float = TAU * float(i) / 14.0
		_shape(PackedVector2Array([at + Vector2(rad * 0.20, -0.5).rotated(turn), at + Vector2(rad * 0.98, -1.5).rotated(turn), at + Vector2(rad * 0.98, 0.2).rotated(turn), at + Vector2(rad * 0.20, 0.7).rotated(turn)]), ink, 0.20)
	for hub_k in [[0.30, ink, 0.24], [0.20, shade, 0.26], [0.09, _open, 0.28]]:
		var hub := PackedVector2Array()
		for i in range(20):
			hub.append(at + Vector2.from_angle(TAU * float(i) / 20.0) * rad * float(hub_k[0]))
		_shape(hub, hub_k[1], hub_k[2])

# The foot of everything lies in shadow, with an uneven upper edge.
func _foot(r: float, ink: Color) -> void:
	var edge := PackedVector2Array()
	var length: float = TAU * r
	for i in range(90):
		edge.append(Vector2(length * float(i) / 89.0, 1.0 + 0.7 * sin(float(i) * 1.7) + 0.5 * sin(float(i) * 4.1)))
	for i in range(89):
		if _door >= 0 and absf(wrapf((edge[i].x + edge[i + 1].x) * 0.5 - _door_u, -length * 0.5, length * 0.5)) < Court.HALF + length / 178.0:
			continue # the way through the gate
		_shape(PackedVector2Array([Vector2(edge[i].x, 0.0), Vector2(edge[i + 1].x, 0.0), edge[i + 1], edge[i]]), ink, 0.40)
