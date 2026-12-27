extends Control

# What the view test writes on the screen: the ink marks for enemies nobody sees, and a short help.
const PAPER := Color(0.96, 0.90, 0.80)
const INK := Color(0.02, 0.0, 0.01)
const HOT := Color(0.86, 0.06, 0.07)

var play: Node = null
var marks_on: bool = true
var _font: Font = null
var _big: String = ""
var _small: String = ""
var _say_s: float = 0.0
var _shown: Dictionary = {}       # id: [angle, strength, heat], eased

func setup(p_play: Node) -> void:
	play = p_play
	name = "CameraLabHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = play.lab.studio.get_theme_default_font()

func say(big: String, small: String) -> void:
	_big = big
	_small = small
	_say_s = 3.0

func _process(delta: float) -> void:
	_say_s = maxf(0.0, _say_s - delta)
	var here: Dictionary = {}
	if marks_on and not play.old_way:
		for m: Dictionary in play.player.brain.marks:
			here[m["id"]] = m
	for id in here:
		var m: Dictionary = here[id]
		if not _shown.has(id):
			_shown[id] = [m["angle"], 0.0, 0.0]
		var s: Array = _shown[id]
		s[0] = lerp_angle(s[0], m["angle"], 1.0 - exp(-22.0 * delta))
		s[1] = move_toward(s[1], 0.35 + 0.65 * float(m["near"]), delta * 7.0)
		s[2] = move_toward(s[2], 1.0 if m["hot"] else 0.0, delta * 9.0)
	for id in _shown.keys():
		if not here.has(id):
			_shown[id][1] = move_toward(_shown[id][1], 0.0, delta * 6.0)
			if _shown[id][1] <= 0.0:
				_shown.erase(id)
	queue_redraw()

func _line(text: String, at: Vector2, high: int, colour: Color, middle: bool = false) -> void:
	var way: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER if middle else HORIZONTAL_ALIGNMENT_LEFT
	draw_string_outline(_font, at, text, way, size.x - at.x, high, int(high * 0.28), Color(INK, colour.a))
	draw_string(_font, at, text, way, size.x - at.x, high, colour)

func _draw() -> void:
	if play == null or _font == null or size.y < 64.0:
		return
	var unit: float = size.y / 720.0
	for id in _shown:
		_mark(_shown[id][0], _shown[id][1], _shown[id][2], unit)
	if _say_s > 0.0:
		var a: float = minf(1.0, _say_s)
		_line(_big, Vector2(0, size.y * 0.24), int(38 * unit), Color(PAPER, a), true)
		_line(_small, Vector2(0, size.y * 0.24 + 30 * unit), int(19 * unit), Color(PAPER, a), true)
	if play.help:
		_help(unit)

# One stroke of a wet brush on the rim of the picture, on the side he is on: below = behind. Black with a pale edge, red when he strikes.
func _mark(angle: float, strong: float, heat: float, unit: float) -> void:
	var mid: Vector2 = size * 0.5
	var arm := Vector2(size.x * 0.46, size.y * 0.45)
	var half: float = lerpf(0.10, 0.20, strong) * (1.0 + 0.35 * heat)
	var thick: float = lerpf(14.0, 34.0, strong) * (1.0 + 0.5 * heat) * unit
	for layer in range(3):
		var grow: float = [4.0 * unit, 0.0, 0.0][layer]
		var full: float = [1.0, 1.0, 0.62][layer]
		var colour: Color = [Color(PAPER, 0.75 * strong), Color(INK, minf(1.0, strong * 1.6)), Color(HOT, heat)][layer]
		if colour.a < 0.02 or layer == 2 and heat <= 0.0:
			continue
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for k in range(17):
			var x: float = float(k) / 8.0 - 1.0
			var a: float = angle + x * (half * (0.4 + 0.6 * full) + grow / size.y * 0.8)
			var on: Vector2 = mid + Vector2(sin(a) * arm.x, -cos(a) * arm.y)
			var out: Vector2 = Vector2(sin(a), -cos(a))
			var body: float = full * pow(1.0 - absf(x), 0.55) * (1.0 + 0.16 * sin(x * 9.0 + angle * 3.0))
			outer.append(on + out * (thick * 0.55 * body + grow * 0.5))
			inner.append(on - out * (thick * 0.45 * body + grow * 0.5))
		inner.reverse()
		var shape: PackedVector2Array = outer + inner
		if not Geometry2D.triangulate_polygon(shape).is_empty():
			draw_colored_polygon(shape, colour)

func _help(unit: float) -> void:
	var p: CharacterBody3D = play.player
	var rows: Array[String] = ["1  one enemy     2  two enemies     3  edge dancer     4  backstab",
		"F3  %s switch     C  automatic / by hand     M  ink marks %s     F4  show the sphere" % ["OLD" if play.old_way else "NEW", "on" if marks_on else "off"],
		"[ ]  sphere %.2f m in, %.2f m out     - =  glide %.2f s     F2  hide this" % [p.brain.enter_m, p.brain.leave_m, p.glide_s]]
	for i in range(rows.size()):
		_line(rows[i], Vector2(24 * unit, size.y - (74 - i * 24) * unit), int(15 * unit), Color(PAPER, 0.9))
