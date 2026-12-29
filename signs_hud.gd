extends Control

# What the screen says while he signs (hand_signs.gd): which arts there are and which can still come, how both hands go for the next sign, the signs so far, the two
# lines the fingers draw. Outside the mode only two short lines: how long the weapon burns, how long the Tollkeeper stays.
const HudBatch := preload("res://hud_batch.gd")
const Keys := preload("res://keys.gd")
const BONE := Color(0.96, 0.94, 0.88)
const RED := Color(0.92, 0.16, 0.18)
const INK := Color(0.035, 0.025, 0.045)
const WAYS: Dictionary = {"RISE": [Vector2.UP, Vector2.UP], "ROOT": [Vector2.DOWN, Vector2.DOWN], "OPEN": [Vector2.LEFT, Vector2.RIGHT], "CLOSE": [Vector2.RIGHT, Vector2.LEFT], "TURN": [Vector2.UP, Vector2.DOWN]}
const ROW: Vector2 = Vector2(316.0, 47.0)

var studio: Control = null
var rows: Dictionary = {}       # art -> how it was shown last ("open", "shut", "dry"), for the gate
var _hb := HudBatch.new()
var _was: bool = false

func setup(p_studio: Control) -> void:
	name = "SignsHud"
	studio = p_studio
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func wanted() -> bool:
	var c: Node = studio.combat
	if c == null or studio.player == null or not studio.hud_chrome_visible() or c.result_state != "" or studio.menu.is_open():
		return false
	var s: RefCounted = c.signs
	return s.holds_still() or s.edge_s > 0.0 or s.told_s > 0.0 or (is_instance_valid(s.fx) and s.fx.keeper.here())

func _process(_delta: float) -> void:
	var now: bool = wanted()
	if now or _was:
		queue_redraw()
	_was = now

func _draw() -> void:
	if not wanted():
		return
	_hb.begin()
	var c: Node = studio.combat
	var s: RefCounted = c.signs
	var view: Vector2 = get_viewport_rect().size
	if s.on:
		_draw_arts(c, s, view)
		_draw_hands(s, view)
		_draw_row(s, view)
	_draw_told(s, view)
	_draw_lasting(s, view)
	_hb.flush(self)

func _text(at: Vector2, words: String, wide: float, px: int, col: Color, where: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_hb.draw_string(ThemeDB.fallback_font, at, words, where, wide, px, col)

# The four arts under his health. Whatever cannot come any more goes back into the dark.
func _draw_arts(c: Node, s: RefCounted, view: Vector2) -> void:
	var from := Vector2(maxf(22.0, studio.touch.inset.x + 12.0), 112.0)
	var left: Array = s.open_arts(s.chain)
	var wide: float = minf(ROW.x, view.x * 0.3)
	if studio.pads_shown() and studio.touch.has("sign"): # never under the button that closes it
		var button: Rect2 = studio.touch.rect("sign")
		if button.position.x > from.x + 200.0 and button.position.y < from.y + 4.0 * (ROW.y + 5.0):
			wide = clampf(button.position.x - from.x - 8.0, 236.0, wide)
	var step: float = clampf((wide - 124.0) / 4.0, 28.0, 36.0)
	rows.clear()
	for i in range(s.ARTS.size()):
		var art: Dictionary = s.ARTS[i]
		var at: Vector2 = from + Vector2(0.0, float(i) * (ROW.y + 5.0))
		var can: bool = left.has(art)
		var dry: bool = c.player.mana + s._paid * float(mini(1, s.chain.size())) < s.price(c, art) or (art["id"] == "toll" and s.rest_s > 0.0)
		rows[art["id"]] = "shut" if not can else ("dry" if dry else "open")
		_hb.fade = 0.28 if not can else (0.55 if dry else 1.0)
		_hb.draw_rect(Rect2(at, Vector2(wide, ROW.y)), Color(INK, 0.80))
		_hb.draw_rect(Rect2(at, Vector2(4.0, ROW.y)), RED if can and not s.chain.is_empty() else Color(BONE, 0.5))
		_text(at + Vector2(12.0, 19.0), str(art["name"]), 170.0, 15, BONE)
		var under: String = str(art["say"])
		if art["id"] == "toll" and s.rest_s > 0.0:
			under = "HEARS YOU IN %d s" % ceili(s.rest_s)
		_text(at + Vector2(12.0, 36.0), "%s   %d" % [under, roundi(s.price(c, art))], 170.0, 11, Color(BONE, 0.8))
		var signs: Array = art["signs"]
		for k in range(signs.size()):
			var mid: Vector2 = at + Vector2(wide - step * 0.5 - 2.0 - float(signs.size() - 1 - k) * step, ROW.y * 0.5)
			var done: bool = can and k < s.chain.size()
			_ways(mid, str(signs[k]), 1.0, RED if done else BONE)
	_hb.fade = 1.0
	var bar := Rect2(from + Vector2(0.0, 4.0 * (ROW.y + 5.0) + 2.0), Vector2(wide, 7.0)) # what he has left for it
	_hb.draw_rect(bar, Color(INK, 0.9))
	_hb.draw_rect(Rect2(bar.position, Vector2(wide * clampf(c.player.mana / maxf(1.0, c.player.max_mana), 0.0, 1.0), 7.0)), RED)

# Two small arrows, the left hand's and the right hand's.
func _ways(mid: Vector2, made: String, big: float, col: Color) -> void:
	for h in range(2):
		var way: Vector2 = (WAYS[made] as Array)[h]
		var at: Vector2 = mid + Vector2(-7.0 if h == 0 else 7.0, 0.0) * big
		var side: Vector2 = way.orthogonal()
		var long: float = (10.0 if absf(way.y) > 0.5 else 5.5) * big
		_hb.draw_line(at - way * long, at + way * long * 0.4, col, 2.4 * big)
		_hb.draw_colored_polygon(PackedVector2Array([at + way * long, at + way * (long - 6.0 * big) + side * 4.5 * big, at + way * (long - 6.0 * big) - side * 4.5 * big]), col)

# Which half belongs to which hand, and the line each finger has drawn.
func _draw_hands(s: RefCounted, view: Vector2) -> void:
	if studio.pads_shown():
		for k in range(9):
			var y: float = lerpf(view.y * 0.36, view.y * 0.78, float(k) / 8.0)
			_hb.draw_line(Vector2(view.x * 0.5, y), Vector2(view.x * 0.5, y + 9.0), Color(BONE, 0.30), 2.0)
		for side: String in ["L", "R"]:
			var mid := Vector2(view.x * (0.2 if side == "L" else 0.8), view.y * 0.70)
			if not s.hands.has(side):
				_hb.draw_arc(mid, 46.0, 0.0, TAU, 36, Color(BONE, 0.35), 2.0)
				_text(mid + Vector2(-90.0, 72.0), "LEFT HAND" if side == "L" else "RIGHT HAND", 180.0, 13, Color(BONE, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var b: Dictionary = studio.player.data_store.key_binds
		var run: String = ""
		for id: String in ["move_forward", "move_left", "move_back", "move_right"]:
			run += Keys.key_name(Keys.key_of(b, id)) + " "
		_hb.draw_rect(Rect2(view.x * 0.5 - 330.0, view.y - 102.0, 660.0, 26.0), Color(INK, 0.7))
		_text(Vector2(0.0, view.y - 84.0), "LEFT HAND  %s     RIGHT HAND  MOUSE FLICK OR ARROWS     %s  LEAVES" % [run, Keys.key_name(Keys.key_of(b, "sign"))], view.x, 14, Color(BONE, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	for side: String in s.hands:
		var hand: Dictionary = s.hands[side]
		var from: Vector2 = hand["from"]
		var at: Vector2 = hand["at"]
		var way: Vector2 = at - from
		if way.length() > 4.0: # a brush: thin where it began
			var off: Vector2 = way.normalized().orthogonal()
			var col: Color = RED if bool(hand["spent"]) else BONE
			_hb.draw_colored_polygon(PackedVector2Array([from, at + off * 11.0, at + way.normalized() * 9.0, at - off * 11.0]), INK)
			_hb.draw_colored_polygon(PackedVector2Array([from, at + off * 7.0, at + way.normalized() * 5.0, at - off * 7.0]), col)
		else:
			_hb.draw_arc(at, 30.0, 0.0, TAU, 30, BONE, 2.5)

# The signs so far, large, low in the middle, and how long he still waits for the next.
func _draw_row(s: RefCounted, view: Vector2) -> void:
	var many: int = maxi(2, s.chain.size() + 1)
	for i in range(mini(4, many)):
		var mid := Vector2(view.x * 0.5 + (float(i) - float(mini(4, many) - 1) * 0.5) * 66.0, view.y - 148.0)
		var there: bool = i < s.chain.size()
		_hb.draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -30), mid + Vector2(30, 0), mid + Vector2(0, 30), mid + Vector2(-30, 0)]), Color(INK, 0.85))
		_hb.draw_polyline(PackedVector2Array([mid + Vector2(0, -30), mid + Vector2(30, 0), mid + Vector2(0, 30), mid + Vector2(-30, 0), mid + Vector2(0, -30)]), RED if there else Color(BONE, 0.45), 2.0)
		if there:
			_ways(mid, s.chain[i], 1.35, BONE)
	var rest: float = clampf(1.0 - s._since / maxf(0.1, studio.combat.tune("sign_wait_s", 4.0)), 0.0, 1.0)
	_hb.draw_rect(Rect2(view.x * 0.5 - 90.0 * rest, view.y - 112.0, 180.0 * rest, 3.0), RED if rest < 0.3 else Color(BONE, 0.7))

func _draw_told(s: RefCounted, view: Vector2) -> void:
	if s.calling >= 0.0:
		var k: float = clampf(s.calling / maxf(0.1, studio.combat.tune("sign_call_s", 0.7)), 0.0, 1.0)
		_text(Vector2(0.0, view.y - 150.0), "STAND STILL", view.x, 24, BONE, HORIZONTAL_ALIGNMENT_CENTER)
		_hb.draw_rect(Rect2(view.x * 0.5 - 140.0, view.y - 136.0, 280.0, 7.0), Color(INK, 0.9))
		_hb.draw_rect(Rect2(view.x * 0.5 - 140.0, view.y - 136.0, 280.0 * k, 7.0), RED)
	elif s.told_s > 0.0:
		_hb.fade = clampf(s.told_s * 3.0, 0.0, 1.0)
		_text(Vector2(0.0, view.y - 192.0), s.told, view.x, 24, BONE, HORIZONTAL_ALIGNMENT_CENTER)
		_hb.fade = 1.0

func _draw_lasting(s: RefCounted, view: Vector2) -> void:
	var lines: Array[String] = []
	if s.edge_s > 0.0:
		lines.append("BLACK EDGE  %d" % ceili(s.edge_s))
	if is_instance_valid(s.fx) and s.fx.keeper.here() and s.calling < 0.0 and s.fx.keeper.left_s > 0.0:
		lines.append("TOLLKEEPER  %d" % ceili(s.fx.keeper.left_s))
	if not lines.is_empty() and not s.on:
		var bar: Rect2 = studio.touch.rect("mana")
		_text(Vector2(bar.position.x - 100.0, bar.position.y - 10.0), "     ".join(lines), bar.size.x + 200.0, 15, BONE, HORIZONTAL_ALIGNMENT_CENTER)
