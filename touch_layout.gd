extends RefCounted

# Every touch control of a fight: where it is, how big, how solid. One place, read by the painter (dev_studio.gd), by both halves of the
# touch code (gesture_combat.gd, character_body_3d.gd), by the edit mode (touch_edit.gd) and by the gate (touch_layout_test.gd).
# What holds on every screen and after every change the player makes: a button is at least `touch_min_dp` on its short side, nothing lies on
# anything else, nothing leaves the part of the screen that is clear of the camera hole and the edges. Who would break it moves to the
# nearest free place.
# The player's changes are {id: {x, y, s, a}}: the middle as a share of the screen, a factor on the size, the opacity. Only what was changed
# is stored (CombatData.touch_layout), so a better default still reaches everybody who left that button alone.

const PC_DP: float = 648.0 / 392.7        # HUD units per dp on the test phone (1080 px at 440 dpi); a PC has no thumbs and pretends to be it
const PAD_REACH: float = 1.45             # the two pads answer this much farther out than they are drawn
# id: [name in the edit mode, kind, size in HUD units before the 48 dp rule]
const SPEC: Dictionary = {
	"atk": ["ATTACK", "pad", Vector2(96.0, 96.0)],
	"weave": ["WEAVE", "pad", Vector2(92.0, 92.0)],
	"jump": ["JUMP", "disc", Vector2(62.0, 62.0)],
	"view": ["VIEW", "disc", Vector2(60.0, 60.0)],
	"weapon": ["WEAPON", "disc", Vector2(60.0, 60.0)],
	"sign": ["HAND SIGNS", "disc", Vector2(60.0, 60.0)],
	"art": ["ART", "box", Vector2(124.0, 44.0)],
	"cleave": ["CLEAVE", "box", Vector2(124.0, 44.0)],
	"awaken": ["AWAKEN", "box", Vector2(124.0, 44.0)],
	"menu": ["MENU", "box", Vector2(116.0, 58.0)],
	"lock": ["LOCK", "box", Vector2(76.0, 44.0)],
	"pierce": ["PIERCE", "box", Vector2(76.0, 44.0)],
	"mana": ["MANA BAR", "bar", Vector2(208.0, 16.0)],
	"radar": ["RADAR", "bar", Vector2(88.0, 88.0)],
	"gate": ["ENTER GATE", "box", Vector2(236.0, 42.0)],
	"tune": ["TUNE", "box", Vector2(84.0, 30.0)],
	"skip": ["SKIP", "box", Vector2(100.0, 44.0)],
	"line": ["LINE", "bar", Vector2(640.0, 58.0)],
	"thumb": ["LEFT THUMB", "bar", Vector2(130.0, 170.0)],
}
# There only now and then: not in the edit mode, they look for a free place themselves. The last three belong to the teaching fight.
const GUESTS: Array[String] = ["gate", "tune", "skip", "line", "thumb"]

# What a phone would say, for stills and tests on a PC: {"dpi": int, "screen": Vector2i, "safe": Rect2i}. Empty = the real screen.
static var pretend: Dictionary = {}

var view: Vector2 = Vector2(1152.0, 648.0)
var inset: Vector4 = Vector4.ZERO         # camera hole and rounded corners: left, top, right, bottom in HUD units
var dp: float = PC_DP                     # HUD units per dp
var min_dp: float = 48.0
var edge_dp: float = 16.0
var gap_dp: float = 8.0
var max_scale: float = 2.0
var min_alpha: float = 0.2
var off: Dictionary = {}                  # controls the current options do not have
var hidden: Dictionary = {}               # controls that are not on the screen right now: touches pass
var clustered: bool = false               # Tab 8 ab_hud_lock_clustered: LOCK down at the thumb instead of beside MENU
var user: Dictionary = {}
var items: Dictionary = {}                # id: {rect (what answers a touch), scale, alpha}
var _seen: Array = []

# --- The screen ----------------------------------------------------------------------------------------------------------

static func screen_facts() -> Dictionary:
	if not pretend.is_empty():
		return pretend
	if not OS.has_feature("mobile"):
		return {} # a desktop "safe area" is the screen without the taskbar
	return {"dpi": DisplayServer.screen_get_dpi(), "screen": DisplayServer.window_get_size(), "safe": DisplayServer.get_display_safe_area()}

static func units_per_dp(facts: Dictionary, view_size: Vector2) -> float:
	var dpi: int = int(facts.get("dpi", 0))
	var screen: Vector2i = facts.get("screen", Vector2i.ZERO)
	return float(dpi) / 160.0 * view_size.y / float(screen.y) if dpi >= 100 and screen.y > 0 else PC_DP

static func insets(facts: Dictionary, view_size: Vector2) -> Vector4:
	var screen: Vector2i = facts.get("screen", Vector2i.ZERO)
	var safe: Rect2i = facts.get("safe", Rect2i())
	if screen.x <= 0 or screen.y <= 0 or safe.size.x <= 0:
		return Vector4.ZERO
	var k := Vector2(view_size.x / float(screen.x), view_size.y / float(screen.y))
	return Vector4(maxf(0.0, float(safe.position.x)) * k.x, maxf(0.0, float(safe.position.y)) * k.y,
		maxf(0.0, float(screen.x - safe.end.x)) * k.x, maxf(0.0, float(screen.y - safe.end.y)) * k.y)

# Works everything out again when the screen, a slider, an option or a change of the player is new. True = something moved.
func update(view_size: Vector2, facts: Dictionary, tune: Callable, options: Dictionary) -> bool:
	var now: Array = [view_size, facts, options, tune.call("touch_min_dp", 48.0), tune.call("touch_edge_dp", 16.0), tune.call("touch_gap_dp", 8.0),
		tune.call("touch_max_scale", 2.0), tune.call("touch_min_alpha", 0.2), user.hash()]
	if now == _seen:
		return false
	_seen = now
	view = view_size
	inset = insets(facts, view_size)
	dp = units_per_dp(facts, view_size)
	min_dp = now[3]
	edge_dp = now[4]
	gap_dp = now[5]
	max_scale = now[6]
	min_alpha = now[7]
	clustered = bool(options.get("clustered", false))
	off = {}
	for id in ["art"] if bool(options.get("split", false)) else ["cleave", "awaken"]:
		off[id] = true
	if not bool(options.get("pierce", false)):
		off["pierce"] = true
	if not bool(options.get("weapon", false)):
		off["weapon"] = true
	if not bool(options.get("sign", false)):
		off["sign"] = true
	if not bool(options.get("radar", true)):
		off["radar"] = true
	if not bool(options.get("teach", false)):
		for id in ["skip", "line", "thumb"]:
			off[id] = true
	solve()
	return true

# The shortest side a button may have, in HUD units.
func thumb() -> float:
	return min_dp * dp

# The part of the screen buttons may use.
func area() -> Rect2:
	var edge: float = edge_dp * dp
	return Rect2(inset.x + edge, inset.y + edge, view.x - inset.x - inset.z - edge * 2.0, view.y - inset.y - inset.w - edge * 2.0)

# The health bars (and the combo counter under the player's): fixed, and never under a button.
func walls() -> Array[Rect2]:
	var bar: float = minf(440.0, view.x * 0.42)
	return [Rect2(22.0, 16.0, minf(300.0, view.x * 0.24), 82.0), Rect2((view.x - bar) * 0.5, 8.0, bar, 74.0)]

# --- Sizes and places ----------------------------------------------------------------------------------------------------

func kind(id: String) -> String:
	return SPEC[id][1]

func is_round(id: String) -> bool:
	return kind(id) in ["pad", "disc"]

# What answers a touch at size 100 %.
func base_size(id: String) -> Vector2:
	var design: Vector2 = SPEC[id][2]
	if kind(id) == "bar":
		return design
	return (design * (PAD_REACH if kind(id) == "pad" else 1.0)).max(Vector2.ONE * thumb())

func scale_limits(id: String) -> Vector2:
	var base: Vector2 = base_size(id)
	return Vector2(0.6 if kind(id) == "bar" else minf(1.0, thumb() / minf(base.x, base.y)), max_scale)

func scale_of(id: String) -> float:
	var limits: Vector2 = scale_limits(id)
	return clampf(float((user.get(id, {}) as Dictionary).get("s", 1.0)), limits.x, limits.y)

func alpha_of(id: String) -> float:
	return clampf(float((user.get(id, {}) as Dictionary).get("a", 1.0)), min_alpha, 1.0)

func default_centre(id: String) -> Vector2:
	var a: Rect2 = area()
	var gap: float = gap_dp * dp
	var half: Vector2 = base_size(id) * 0.5
	var atk := Vector2(view.x * 0.82, view.y * 0.64)
	var weave := Vector2(view.x * 0.18, view.y * 0.56)
	var menu: Vector2 = base_size("menu")
	var art_top: float = a.end.y - base_size("art").y
	match id:
		"atk":
			return atk
		"weave":
			return weave
		"jump": # the right thumb's arc: up and left of ATK
			return atk - Vector2.ONE * (base_size("atk").x * 0.5 + half.x + gap)
		"weapon": # the same arc, down and left of ATK
			return atk + Vector2(-1.0, 1.0) * (base_size("atk").x * 0.5 + half.x + gap)
		"sign": # the left thumb's arc: up and right of WEAVE
			return weave + Vector2(1.0, -1.0) * (base_size("weave").x * 0.5 + half.x + gap)
		"view":
			return weave + Vector2(0.0, base_size("weave").y * 0.5 + half.y + gap)
		"menu":
			return Vector2(a.end.x - half.x, a.position.y + half.y)
		"lock":
			if clustered:
				return Vector2(a.end.x - base_size("pierce").x - gap - half.x, a.end.y - half.y)
			return Vector2(a.end.x - menu.x - gap - half.x, a.position.y + menu.y * 0.5)
		"art":
			return Vector2(view.x * 0.5, a.end.y - half.y)
		"cleave":
			return Vector2(view.x * 0.5 - half.x - gap * 0.5, a.end.y - half.y)
		"awaken":
			return Vector2(view.x * 0.5 + half.x + gap * 0.5, a.end.y - half.y)
		"mana":
			return Vector2(view.x * 0.5, art_top - gap - half.y)
		"pierce":
			return a.end - half
		"radar":
			return Vector2(minf(view.x - 24.0, a.end.x) - half.x, a.end.y - base_size("pierce").y - gap - half.y)
		"gate":
			return Vector2(view.x * 0.5, art_top - gap * 3.0 - base_size("mana").y - half.y)
		"tune":
			return Vector2(a.end.x - half.x, a.position.y + menu.y + gap + half.y)
		"skip": # under the player's own health
			return Vector2(a.position.x + half.x, walls()[0].end.y + gap + half.y)
		"line": # under the rival's
			return Vector2(view.x * 0.5, walls()[1].end.y + gap * 1.5 + half.y)
		"thumb": # left half, right of WEAVE
			return Vector2(view.x * 0.36, view.y * 0.6)
	return view * 0.5

# What the player placed comes first; everything else stands at its default, or beside it when that place is taken.
func solve() -> void:
	items.clear()
	for own in [true, false]:
		for id in SPEC:
			if off.has(id) or (user.get(id, {}) as Dictionary).has("x") != own:
				continue
			var dims: Vector2 = base_size(id) * scale_of(id)
			var mine: Dictionary = user.get(id, {})
			var want: Vector2 = Vector2(float(mine["x"]), float(mine["y"])) * view if own else default_centre(id)
			# The lesson's line between buttons that stand everywhere: narrower until it fits (its letters shrink with it).
			while GUESTS.has(id) and kind(id) == "bar" and dims.x > 80.0 and blocker(id, _rect(dims, free_spot(id, dims, want))) != "":
				dims *= 0.85
			items[id] = {"rect": _rect(dims, free_spot(id, dims, want)), "scale": scale_of(id), "alpha": alpha_of(id)}

func _rect(size: Vector2, middle: Vector2) -> Rect2:
	return Rect2(middle - size * 0.5, size)

func inside(size: Vector2, middle: Vector2) -> Vector2:
	var a: Rect2 = area()
	return Vector2(clampf(middle.x, a.position.x + size.x * 0.5, maxf(a.position.x + size.x * 0.5, a.end.x - size.x * 0.5)),
		clampf(middle.y, a.position.y + size.y * 0.5, maxf(a.position.y + size.y * 0.5, a.end.y - size.y * 0.5)))

# `want`, or the nearest place where a control of this size lies on nothing.
func free_spot(id: String, size: Vector2, want: Vector2) -> Vector2:
	var first: Vector2 = inside(size, want)
	if blocker(id, _rect(size, first)) == "":
		return first
	var best: Vector2 = first
	var best_d: float = INF
	var ring: float = 8.0
	while ring < view.x and best_d == INF:
		for k in range(32):
			var spot: Vector2 = inside(size, first + Vector2.from_angle(TAU * float(k) / 32.0) * ring)
			if spot.distance_to(first) < best_d and blocker(id, _rect(size, spot)) == "":
				best = spot
				best_d = spot.distance_to(first)
		ring += 8.0
	return best

# Who is in the way of `id` at this place: an id, "bars" for the health bars, "" for nobody.
func blocker(id: String, at: Rect2) -> String:
	for wall in walls():
		if clash(at, is_round(id), wall, false, 0.0):
			return "bars"
	for other in items:
		if other != id and clash(at, is_round(id), items[other]["rect"], is_round(other), gap_dp * dp):
			return other
	return ""

static func clash(a: Rect2, a_round: bool, b: Rect2, b_round: bool, gap: float) -> bool:
	const TOUCHING: float = 0.05 # rounding
	if a_round and b_round:
		return a.get_center().distance_to(b.get_center()) < (a.size.x + b.size.x) * 0.5 + gap - TOUCHING
	if a_round or b_round:
		var disc: Rect2 = a if a_round else b
		var box: Rect2 = b if a_round else a
		var c: Vector2 = disc.get_center()
		return c.clamp(box.position, box.end).distance_to(c) < disc.size.x * 0.5 + gap - TOUCHING
	return a.grow(gap - TOUCHING).intersects(b)

# --- Questions -----------------------------------------------------------------------------------------------------------

func has(id: String) -> bool:
	return items.has(id)

func rect(id: String) -> Rect2:
	return items[id]["rect"] if items.has(id) else Rect2()

func centre(id: String) -> Vector2:
	return rect(id).get_center()

# Radius a disc or a pad is painted with.
func drawn(id: String) -> float:
	return rect(id).size.x * 0.5 / (PAD_REACH if kind(id) == "pad" else 1.0)

func alpha(id: String) -> float:
	return items[id]["alpha"] if items.has(id) else 1.0

# How much bigger than its design a control is painted: for its lettering.
func zoom(id: String) -> float:
	var design: Vector2 = SPEC[id][2]
	return minf(drawn(id) * 2.0 / design.x if is_round(id) else rect(id).size.x / design.x, rect(id).size.y / design.y)

func answers(id: String, at: Vector2) -> bool:
	if not items.has(id) or hidden.has(id) or kind(id) == "bar":
		return false
	var r: Rect2 = items[id]["rect"]
	return at.distance_to(r.get_center()) <= r.size.x * 0.5 if is_round(id) else r.has_point(at)

# The button (not a pad) under a finger, "" for none. An open pad reaches far out: a button inside its ring stays a button.
func button_at(at: Vector2) -> String:
	for id in items:
		if kind(id) != "pad" and answers(id, at):
			return id
	return ""

func size_dp(id: String) -> int:
	var r: Rect2 = rect(id)
	return roundi(minf(r.size.x, r.size.y) / dp)

# --- The player's changes ------------------------------------------------------------------------------------------------

func editable() -> Array[String]:
	var out: Array[String] = []
	for id in items:
		if not GUESTS.has(id):
			out.append(id)
	return out

# The control nearest to a finger, for picking it up: small ones are found from half a thumb away.
func pick(at: Vector2) -> String:
	var best: String = ""
	var best_d: float = thumb() * 0.5
	for id in editable():
		var r: Rect2 = rect(id)
		var d: float = maxf(0.0, at.distance_to(r.get_center()) - r.size.x * 0.5) if is_round(id) else at.distance_to(at.clamp(r.position, r.end))
		if d < best_d or (d == 0.0 and best_d > 0.0):
			best = id
			best_d = d
	return best

func _own(id: String) -> Dictionary:
	if not user.has(id):
		user[id] = {}
	return user[id]

# Lets go of a control at `at`: there, or at the nearest place where it lies on nothing.
func place(id: String, at: Vector2) -> void:
	var spot: Vector2 = free_spot(id, rect(id).size, at)
	var own: Dictionary = _own(id)
	own["x"] = snappedf(spot.x / view.x, 0.0001)
	own["y"] = snappedf(spot.y / view.y, 0.0001)
	solve()

func resize(id: String, by: float) -> void:
	var limits: Vector2 = scale_limits(id)
	_own(id)["s"] = snappedf(clampf(scale_of(id) + by, limits.x, limits.y), 0.01)
	solve()

func fade(id: String, by: float) -> void:
	_own(id)["a"] = snappedf(clampf(alpha_of(id) + by, min_alpha, 1.0), 0.01)
	solve()

# "" = all of them.
func reset(id: String = "") -> void:
	if id == "":
		user.clear()
	else:
		user.erase(id)
	solve()

# A saved file may be old, damaged or edited by hand: only known controls and sane numbers come through.
static func clean(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	for id in raw:
		if not SPEC.has(id) or not (raw[id] is Dictionary):
			continue
		var own: Dictionary = {}
		for key in ["x", "y", "s", "a"]:
			var value: Variant = (raw[id] as Dictionary).get(key)
			if typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)):
				own[key] = clampf(float(value), 0.0, 4.0 if key == "s" else 1.0)
		if own.has("x") != own.has("y"):
			own.erase("x")
			own.erase("y")
		if not own.is_empty():
			out[id] = own
	return out
