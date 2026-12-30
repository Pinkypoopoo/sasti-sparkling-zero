extends RefCounted

# Every key of the game by name. The player's changes are {action: physical key}, saved in the profile like the touch layout (CombatData.key_binds); only
# what was changed is stored. Everybody asks the InputMap for the action, nobody for a key. A key belongs to one action: taking it from another gives that
# one the old key in exchange.
# action, its name on the page, its keys (the first can be changed, the others are spare and give way), a mouse button beside it for the page's text
const ACTIONS: Array = [
	["move_forward", "RUN FORWARD", [KEY_W, KEY_UP], ""], ["move_back", "RUN BACK", [KEY_S, KEY_DOWN], ""],
	["move_left", "RUN LEFT", [KEY_A, KEY_LEFT], ""], ["move_right", "RUN RIGHT", [KEY_D, KEY_RIGHT], ""],
	["jump", "JUMP", [KEY_SPACE], ""], ["dash", "DASH, SPRINT", [KEY_SHIFT], ""], ["lock_on", "LOCK ON", [KEY_TAB], ""], ["turn", "TURN ROUND", [KEY_B], ""],
	["attack", "ATTACK", [KEY_J], "LEFT CLICK"], ["heavy", "HEAVY", [KEY_K], "RIGHT CLICK"],
	["feint", "FEINT", [KEY_N], ""], ["grab", "GRAB, THROW", [KEY_Z], ""],
	["guard", "GUARD, PARRY", [KEY_F, KEY_L], ""], ["weave_a", "WEAVE, LEFT HAND", [KEY_Q], ""], ["weave_b", "WEAVE, RIGHT HAND", [KEY_E], ""],
	["weave_wide", "WEAVE WIDER", [KEY_R], ""], ["art", "ART", [KEY_V], ""], ["aura", "AURA", [KEY_U], ""],
	["weapon", "DRAW, SHEATH", [KEY_X], ""], ["sign", "HAND SIGNS", [KEY_CTRL], ""], ["gate", "ENTER A GATE", [KEY_G], ""], ["view", "FIRST, THIRD PERSON", [KEY_C], ""]]
const FIXED: Array[int] = [KEY_ESCAPE, KEY_F1, KEY_F11, KEY_H, KEY_T, KEY_META, KEY_PRINT] # back, developer panel, full screen, clean picture, sliders, what the system wants

static func ids() -> Array[String]:
	var out: Array[String] = []
	for a in ACTIONS:
		out.append(str(a[0]))
	return out

static func _row(id: String) -> Array:
	for a in ACTIONS:
		if a[0] == id:
			return a
	return []

static func title(id: String) -> String:
	return str(_row(id)[1])

static func key_of(binds: Dictionary, id: String) -> int:
	return int(binds.get(id, (_row(id)[2] as Array)[0]))

# From a save, which may be old, foreign or edited by hand: only known actions, only whole numbers, no key twice.
static func clean(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	for id in ids():
		var code: Variant = (raw as Dictionary).get(id)
		if (code is int or code is float) and int(code) > 0 and not FIXED.has(int(code)):
			out[id] = int(code)
	var seen: Dictionary = {}
	for id in ids():
		var code: int = key_of(out, id)
		if seen.has(code):
			return {}
		seen[code] = true
	return out

# Gives `id` this key; whoever had it gets the old one. Returns that other action, "" = nobody, "fixed" = not to be had.
static func give(binds: Dictionary, id: String, code: int) -> String:
	if FIXED.has(code) or _row(id).is_empty() or code <= 0:
		return "fixed"
	var old: int = key_of(binds, id)
	var other: String = ""
	for a in ids():
		if a != id and key_of(binds, a) == code:
			other = a
	_put(binds, id, code)
	if other != "":
		_put(binds, other, old)
	return other

static func _put(binds: Dictionary, id: String, code: int) -> void:
	if code == int((_row(id)[2] as Array)[0]):
		binds.erase(id)
	else:
		binds[id] = code

static func apply(binds: Dictionary) -> void:
	var first: Dictionary = {}
	for id in ids():
		first[key_of(binds, id)] = id
	for a in ACTIONS:
		var id: String = a[0]
		if not InputMap.has_action(id):
			InputMap.add_action(id)
		InputMap.action_erase_events(id)
		var codes: Array = [key_of(binds, id)]
		for spare: int in (a[2] as Array).slice(1):
			if not first.has(spare):
				codes.append(spare)
		for code: int in codes:
			var ev := InputEventKey.new()
			ev.physical_keycode = code as Key
			InputMap.action_add_event(id, ev)

# Is this a key the game uses? (A volume key on a phone is not a keyboard.)
static func used(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	for id in ids():
		if InputMap.has_action(id) and event.is_action(id):
			return true
	return false

static func key_name(code: int) -> String:
	var shown: int = DisplayServer.keyboard_get_keycode_from_physical(code as Key) if DisplayServer.get_name() != "headless" else code # as it is printed on this keyboard
	var text: String = OS.get_keycode_string(shown if shown != 0 else code)
	return text.to_upper() if text != "" else "KEY %d" % code

# {action: name of its key}, for texts like "HOLD {guard} TO BLOCK".
static func names(binds: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id in ids():
		out[id] = key_name(key_of(binds, id))
	return out
