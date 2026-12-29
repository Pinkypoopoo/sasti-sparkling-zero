extends Control

# What this test writes on the screen: the lids, the toll of deaths, one line of help, and the F2 list with the ideas.
var lab: Node = null
var lid: float = 1.0               # 0 = eyes shut
var told: String = ""
var told_small: String = ""
var menu: bool = false
var all_now: bool = false
var _big: String = ""
var _small: String = ""
var _say_s: float = 0.0
var _hint: String = ""
var _hint_s: float = 0.0
var _toll_s: float = 0.0
var _font: Font = null

func setup(p_lab: Node) -> void:
	lab = p_lab
	name = "LoopHud"
	z_index = 100
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = lab.studio.get_theme_default_font()

func say(big: String, small: String, seconds: float) -> void:
	_big = big
	_small = small
	_say_s = seconds

func hint(text: String) -> void:
	_hint = text
	_hint_s = 6.0

func death(_n: int) -> void:
	_toll_s = 3.2

func _process(delta: float) -> void:
	_say_s = maxf(0.0, _say_s - delta)
	_hint_s = maxf(0.0, _hint_s - delta)
	_toll_s = maxf(0.0, _toll_s - delta)
	size = get_viewport_rect().size
	queue_redraw()

func _line(text: String, y: float, high: int, colour: Color, x: float = -1.0) -> void:
	high = maxi(high, 8)
	var wide: float = size.x
	var at := Vector2(0.0 if x < 0.0 else x, y)
	var way: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER if x < 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	draw_string_outline(_font, at, text, way, wide, high, int(high * 0.28), Color(0.02, 0.0, 0.0, colour.a))
	draw_string(_font, at, text, way, wide, high, colour)

func _draw() -> void:
	if lab == null or _font == null:
		return
	var h: float = size.y
	var unit: float = h / 720.0
	if lid < 0.995:
		_lids()
	if _toll_s > 0.0 and lab.part in ["wake", "back", "fight"]:
		_tally(lab.deaths, h * (0.86 if lab.part == "wake" else 0.67), unit, clampf(_toll_s, 0.0, 1.0))
	if _say_s > 0.0 and lab.part == "fight":
		_line(_big, h * 0.30, int(44 * unit), Color(0.96, 0.90, 0.80, minf(1.0, _say_s)))
		_line(_small, h * 0.35, int(20 * unit), Color(0.96, 0.90, 0.80, minf(1.0, _say_s)))
	if lab.part == "fight":
		var o: Array = lab.offer()
		if not o.is_empty():
			_line(str(o[1]), h * 0.74, int(22 * unit), Color(1.0, 0.80, 0.45))
		elif _hint_s > 0.0:
			_line(_hint, h * 0.74, int(20 * unit), Color(0.96, 0.90, 0.80, minf(1.0, _hint_s)))
	if told != "":
		_line(told, h * 0.84, int(58 * unit), Color(0.98, 0.93, 0.84))
		_line(told_small, h * 0.90, int(21 * unit), Color(0.98, 0.93, 0.84))
	if menu:
		_menu(unit)

func on_prompt(at: Vector2) -> bool: # a finger on the line of help does what it says
	return not lab.offer().is_empty() and absf(at.x - size.x * 0.5) < size.x * 0.18 and absf(at.y - size.y * 0.73) < size.y * 0.05

# Two dark lids, curved like an eye.
func _lids() -> void:
	var w: float = size.x
	var h: float = size.y
	var open: float = h * 0.72 * lid
	for s in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for k in range(25):
			var x: float = float(k) / 24.0
			var bow: float = sin(x * PI)
			pts.append(Vector2(w * x, h * 0.5 + s * open * (0.25 + 0.75 * bow)))
		pts.append(Vector2(w, h * 0.5 + s * h * 0.8))
		pts.append(Vector2(0.0, h * 0.5 + s * h * 0.8))
		draw_colored_polygon(pts, Color(0.012, 0.004, 0.006))

# Strokes in bundles of five, as on his blade.
func _tally(n: int, y: float, unit: float, a: float) -> void:
	var c := Color(0.97, 0.88, 0.74, a)
	var step: float = 13.0 * unit
	@warning_ignore("integer_division")
	var wide: float = float(n) * step + float((n - 1) / 5) * step
	var x: float = size.x * 0.5 - wide * 0.5
	for i in range(n):
		var fresh: float = 1.0 if i == n - 1 else 0.75
		if i % 5 == 4:
			draw_line(Vector2(x - step * 4.4, y + 12 * unit), Vector2(x - step * 0.4, y - 12 * unit), Color(c, a * fresh), 4.0 * unit)
			x += step * 1.4
			continue
		draw_line(Vector2(x, y - 15 * unit), Vector2(x + 2 * unit, y + 15 * unit), Color(c, a * fresh), 4.0 * unit)
		x += step

func _menu(unit: float) -> void:
	draw_rect(Rect2(40 * unit, 110 * unit, 720 * unit, 340 * unit), Color(0.03, 0.01, 0.015, 0.90))
	var y: float = 146.0 * unit
	_line("LOOP LAB   (F2 closes)", y, int(20 * unit), Color(1.0, 0.8, 0.45), 60 * unit)
	for i in range(lab.IDEAS.size()):
		y += 34.0 * unit
		var from: int = int(lab.rule(lab.IDEAS[i][0]))
		var when: String = "off" if from < 0 else ("from the start" if from == 0 else "after %d %s" % [from, "death" if from == 1 else "deaths"])
		_line("%d   %s:  %s" % [i + 1, lab.IDEAS[i][1], when], y, int(17 * unit), Color(0.96, 0.90, 0.80, 1.0 if from >= 0 else 0.5), 60 * unit)
	y += 34.0 * unit
	_line("5   Everything from the start:  %s" % ("yes" if all_now else "no"), y, int(17 * unit), Color(0.96, 0.90, 0.80), 60 * unit)
	y += 34.0 * unit
	_line("6   His health:  %d" % int(lab.rule("boss_health")), y, int(17 * unit), Color(0.96, 0.90, 0.80), 60 * unit)
	y += 34.0 * unit
	_line("7   His damage:  x%.2f" % lab.rule("boss_damage"), y, int(17 * unit), Color(0.96, 0.90, 0.80), 60 * unit)
	y += 34.0 * unit
	_line("8   Heals per life he takes:  %d %% of what he lost" % int(lab.rule("heals_per_life") * 100.0), y, int(17 * unit), Color(0.96, 0.90, 0.80), 60 * unit)
	y += 34.0 * unit
	_line("R   start again", y, int(17 * unit), Color(0.96, 0.90, 0.80), 60 * unit)

static func _next(list: Array, now: float) -> float:
	for v: float in list:
		if v > now + 0.001:
			return v
	return list[0]

func menu_key(key: int) -> void:
	var r: Dictionary = lab.rules
	match key:
		KEY_1, KEY_2, KEY_3, KEY_4:
			var idea: String = lab.IDEAS[key - KEY_1][0]
			r[idea] = -1.0 if float(r[idea]) >= 0.0 else (0.0 if all_now else lab.USUAL[idea])
		KEY_5:
			all_now = not all_now
			for idea in lab.IDEAS:
				if float(r[idea[0]]) >= 0.0:
					r[idea[0]] = 0.0 if all_now else lab.USUAL[idea[0]]
		KEY_6:
			r["boss_health"] = _next([5000.0, 7000.0, 10000.0, 14000.0], r["boss_health"])
		KEY_7:
			r["boss_damage"] = _next([0.5, 0.75, 1.0, 1.5], r["boss_damage"])
		KEY_8:
			r["heals_per_life"] = _next([0.0, 0.3, 0.6, 1.0], r["heals_per_life"])
