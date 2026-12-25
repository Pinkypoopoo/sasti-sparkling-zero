extends RefCounted

# The edit mode of the touch layout (main menu > SETTINGS > BUTTONS). Drag a control where the thumb wants it; the picked one can be made
# bigger, smaller, fainter or put back. touch_layout.gd keeps the rules: a control let go on top of another one, under the camera hole or
# at the edge lands on the nearest free place. Every finished change is saved at once.
# main_menu.gd owns the page and hands the fingers over; dev_studio.gd paints the controls exactly as in a fight.

const PANEL_H_GAP: float = 10.0

var touch: RefCounted = null          # TouchLayout
var picked: String = "atk"
var dragging: bool = false
var step: float = 0.1
var _finger: int = -1
var _grab: Vector2 = Vector2.ZERO     # from the finger to the middle of the control
var _before: Dictionary = {}
var changed: bool = false             # something new to save (the menu saves and clears it)

func start(layout: RefCounted) -> void:
	touch = layout
	dragging = false
	_finger = -1
	if not touch.has(picked):
		picked = "atk"

# True = the finger belongs to a control. A finger beside everything lets nothing go: the picked one stays picked.
func press(index: int, at: Vector2) -> bool:
	if _finger != -1:
		return true
	var id: String = touch.pick(at)
	if id == "":
		return false
	picked = id
	_finger = index
	_grab = touch.centre(id) - at
	_before = (touch.user.get(id, {}) as Dictionary).duplicate()
	dragging = false
	return true

func holds(index: int) -> bool:
	return index == _finger

# While it moves the control follows the finger freely (inside the screen); the rules apply when it is let go.
func drag(index: int, at: Vector2) -> void:
	if index != _finger:
		return
	var r: Rect2 = touch.rect(picked)
	var to: Vector2 = touch.inside(r.size, at + _grab)
	if not dragging and to.distance_to(r.get_center()) < 6.0:
		return # a tap that trembles
	dragging = true
	touch.items[picked]["rect"] = Rect2(to - r.size * 0.5, r.size)

func lift(index: int, _at: Vector2, lost: bool) -> void:
	if index != _finger:
		return
	_finger = -1
	if dragging:
		dragging = false
		if lost: # the system took the touch away: nothing was let go anywhere
			if _before.is_empty():
				touch.user.erase(picked)
			else:
				touch.user[picked] = _before
			touch.solve()
			return
		touch.place(picked, touch.centre(picked))
		changed = true

# Who the control in the hand would lie on if it were let go now: painted in red.
func in_the_way() -> String:
	return touch.blocker(picked, touch.rect(picked)) if dragging else ""

func act(id: String) -> bool:
	match id:
		"edit_bigger":
			touch.resize(picked, step)
		"edit_smaller":
			touch.resize(picked, -step)
		"edit_solid":
			touch.fade(picked, step)
		"edit_faint":
			touch.fade(picked, -step)
		"edit_reset":
			touch.reset(picked)
		"edit_reset_all":
			touch.reset()
		_:
			return false
	changed = true
	return true

func title() -> String:
	return str(touch.SPEC[picked][0])

func size_text() -> String:
	return "%d %%" % roundi(touch.scale_of(picked) * 100.0)

func alpha_text() -> String:
	return "%d %%" % roundi(touch.alpha_of(picked) * 100.0)

# Where the tool panel stands: the place that covers the controls least, never the picked one, as near to the middle as possible.
func panel_place(size: Vector2) -> Rect2:
	var a: Rect2 = touch.area()
	var middle: Vector2 = a.get_center()
	var best := Rect2(middle - size * 0.5, size)
	var best_cost: float = INF
	for i in range(9):
		for j in range(9):
			var at := Vector2(lerpf(a.position.x, a.end.x - size.x, float(i) / 8.0), lerpf(a.position.y, a.end.y - size.y, float(j) / 8.0))
			var r := Rect2(at, size)
			var cost: float = r.get_center().distance_to(middle) * 0.01
			for id in touch.items:
				if r.grow(PANEL_H_GAP).intersects(touch.rect(id)):
					cost += 1000.0 if id == picked else 20.0
			if cost < best_cost:
				best_cost = cost
				best = r
	return best
