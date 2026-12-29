extends RefCounted

# Hand signs (switch "hand_signs", solo fights). A mode of its own: SIGN on the screen or its key opens it, he stands still, and now each half of the screen
# is one hand. Both thumbs flick at the same moment = one sign. Signs in a row are an art: two are quick and weak, three black his weapon, four call the
# Tollkeeper, and until it stands he may not move. A hit breaks everything, and the mana of the signs is gone.
#   both up RISE, both down ROOT, away from each other OPEN, to each other CLOSE, one up and one down TURN
#   keyboard: the left hand is the run keys, the right hand the arrows, I J K L or a flick of the mouse. Same signs, same shortest time between two of them,
#   and leaving costs a press of its own there too, so nobody is faster than a thumb.
# The rules are here; sign_fx.gd draws, tollkeeper.gd is the one who is called, signs_hud.gd shows the way, varkhen_signs.gd has the poses.
const Keys := preload("res://keys.gd")
const ARTS: Array[Dictionary] = [ # none is the beginning of another: the last sign lets it go, nothing has to be confirmed
	{"id": "burst", "name": "INK BURST", "say": "PUSHES HIM AWAY", "signs": ["CLOSE", "OPEN"]},
	{"id": "fang", "name": "INK FANG", "say": "THROWS HIM UP", "signs": ["ROOT", "RISE"]},
	{"id": "edge", "name": "BLACK EDGE", "say": "HARDER BLOWS", "signs": ["RISE", "CLOSE", "TURN"]},
	{"id": "toll", "name": "TOLLKEEPER", "say": "FIGHTS FOR YOU", "signs": ["ROOT", "CLOSE", "TURN", "OPEN"]},
]
const CLIPS: Dictionary = {"RISE": "sign_rise", "ROOT": "sign_root", "OPEN": "sign_open", "CLOSE": "sign_close", "TURN": "sign_turn"}
# For a fighter without drawings of his own: how far apart his hands are and where they are held (character_body_3d.gd set_dual_cast_pose).
const PLAIN: Dictionary = {"RISE": [0.0, Vector2(0.0, -1.0)], "ROOT": [0.0, Vector2(0.0, 1.0)], "OPEN": [1.0, Vector2.ZERO], "CLOSE": [-1.0, Vector2.ZERO], "TURN": [-0.6, Vector2(0.7, -0.4)], "": [-0.3, Vector2.ZERO]}
const ARROWS: Dictionary = {KEY_UP: "UP", KEY_DOWN: "DOWN", KEY_LEFT: "LEFT", KEY_RIGHT: "RIGHT", KEY_I: "UP", KEY_K: "DOWN", KEY_J: "LEFT", KEY_L: "RIGHT"}
const MOUSE_PX: float = 46.0
const MOUSE_REST_S: float = 0.09   # the mouse lies still so long before it can flick again: the way back is no sign

var on: bool = false
var calling: float = -1.0          # seconds into the call of the Tollkeeper, -1 = nobody is called
var chain: Array[String] = []
var hands: Dictionary = {}         # "L" / "R": {"id", "from", "at", "spent"}, the fingers that are down
var edge_s: float = 0.0            # so long his weapon stays black
var rest_s: float = 0.0            # before the Tollkeeper hears him again
var by_hand: bool = false          # the damage that is being dealt comes from his own blow
var foreign: bool = false          # ... or from something he has called: his own picture does not stop for it
var said: String = ""              # the last thing that came of it, for the gate and the screen
var told: String = ""              # the line on the screen
var told_s: float = 0.0
var count: Dictionary = {}         # art -> how often, "broken" -> how often
var fx: Node3D = null
var _clock: float = 0.0
var _half: Dictionary = {}         # "L" / "R": [direction, when]: a flick that waits for the other hand
var _last_sign: float = -9.0
var _since: float = 0.0            # since anything happened
var _show: String = ""             # the sign whose pose stands
var _mouse := Vector2.ZERO
var _mouse_rest: float = 0.0
var _mouse_done: bool = false
var _down_s: float = 0.0           # then his arms sink
var _hp: float = 0.0               # what he had when it began: less is a hit
var _fang: Dictionary = {}         # {"at", "t"}: it is on its way up

static func allowed(p: Node) -> bool:
	return p != null and not p.pvp_rules and p.data_store != null and p.tune_bool("hand_signs", true)

func holds_still() -> bool:
	return on or calling >= 0.0

func _say(text: String, what: String = "") -> void:
	told = text
	told_s = 1.2
	said = what if what != "" else text

# --- In and out ----------------------------------------------------------------------------------------------------------------------

func toggle(c: Node) -> bool:
	if calling >= 0.0:
		_break_call(c)
		return true
	if on:
		_leave(c)
		return true
	return begin(c)

func can_begin(c: Node) -> bool:
	var p: Node = c.player
	return not holds_still() and allowed(p) and c._pc_can_act() and not c.is_ink_cut_active() and not c.close.busy() and not c.strike_pending() and c.air.chasing <= 0.0 and p.is_on_floor() and not p.is_wall_running \
		and not p.air_slam_active and not (p.state in [p.MoveState.HITSTUN, p.MoveState.DASH]) and not (c.magic != null and c.magic.charging())

func begin(c: Node) -> bool:
	if not can_begin(c):
		return false
	var p: Node = c.player
	_fx(c)
	on = true
	chain.clear()
	hands.clear()
	_half.clear()
	_since = 0.0
	_show = ""
	_mouse = Vector2.ZERO
	_mouse_done = false
	# What the fingers were doing ends here. The thumb that steered becomes the left hand where it lies.
	c.half.drop()
	c.cancel_aura_flex()
	c.clear_input_buffer()
	c.parry_window_timer = 0.0
	c.sonic_sway_holding = false
	c.pc_guard_held = false
	for held: Array in [["L", p.left_touch_id, p.left_touch_current], ["L", c.left_weave_touch_id, c.left_weave_current], ["R", c.right_touch_id, c.right_touch_current]]:
		if int(held[1]) != -1:
			hands[held[0]] = {"id": int(held[1]), "from": held[2], "at": held[2], "spent": false}
	p.left_touch_id = -1
	p.is_left_dragging = false
	p.right_look_touch_id = -1
	c.left_weave_touch_id = -1
	c.right_touch_id = -1
	c.atk_hold_active = false
	c.is_right_dot_active = c.right_dot_pinned
	c.is_left_dot_active = c.left_dot_pinned
	c.current_swipe_chain.clear()
	if c.magic != null:
		c.magic.cancel()
	if p.state in [p.MoveState.GUARD, p.MoveState.WINDUP, p.MoveState.SPRINT]:
		p.state = p.MoveState.GROUND
	if c.auto_lock_enabled and not p.is_locked_on:
		p.toggle_lock_on()
	_pose(c, "")
	said = "open"
	c.last_combat_action = "HAND SIGNS"
	p.dash_vfx.play_sfx("menu_tap")
	return true

func _leave(c: Node) -> void:
	on = false
	chain.clear()
	hands.clear()
	_half.clear()
	if calling < 0.0:
		_unpose(c, 0.0)
	if said == "open":
		said = "left"

func reset(c: Node) -> void:
	_leave(c)
	calling = -1.0
	edge_s = 0.0
	rest_s = 0.0
	_fang = {}
	told_s = 0.0
	if is_instance_valid(fx):
		fx.clear()

# --- What the hands do ---------------------------------------------------------------------------------------------------------------

# True = the event belongs to the signs, nobody else may read it.
func eats(c: Node, event: InputEvent) -> bool:
	if not holds_still() or c.player.p5_camera_override:
		return false
	if event is InputEventScreenTouch:
		return _touch(c, event)
	if event is InputEventScreenDrag:
		for side: String in hands:
			if int(hands[side]["id"]) == event.index:
				_drag(c, side, event.position)
		return true
	if event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			return false
		mouse(c, event.relative)
		return true
	if event is InputEventMouseButton:
		return Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	return false

# Keys come later than touches (a text field has them first), from gesture_combat.gd _unhandled_input.
func eats_key(c: Node, event: InputEventKey) -> bool:
	if not holds_still():
		return event.is_action("sign") and event.is_pressed() and toggle(c)
	return _key(c, event)

# For character_body_3d.gd: its steering, its camera and its own keys rest as long as he signs.
func takes(event: InputEvent) -> bool:
	if not holds_still():
		return false
	if event is InputEventKey:
		return Keys.used(event) and not event.is_action("view") and event.is_pressed()
	return event is InputEventMouseMotion or event is InputEventScreenDrag or (event is InputEventScreenTouch and event.pressed)

func _touch(c: Node, event: InputEventScreenTouch) -> bool:
	if not event.pressed:
		for side: String in hands.keys():
			if int(hands[side]["id"]) == event.index:
				if not event.canceled:
					_drag(c, side, event.position)
				hands.erase(side)
		return true
	var id: String = c.touch.button_at(event.position) if c.touch != null else ""
	if id == "sign" or id == "menu" or c.is_point_in_tuner(event.position):
		return false
	var side: String = "L" if event.position.x < c.get_viewport().get_visible_rect().size.x * 0.5 else "R"
	if not hands.has(side):
		hands[side] = {"id": event.index, "from": event.position, "at": event.position, "spent": false}
	return true

# One flick for one touch: the thumb on its way back is no sign.
func _drag(c: Node, side: String, at: Vector2) -> void:
	var hand: Dictionary = hands.get(side, {})
	if hand.is_empty():
		return
	hand["at"] = at
	var way: Vector2 = at - (hand["from"] as Vector2)
	var far: float = c.tune("sign_flick_dp", 26.0) * (c.touch.dp if c.touch != null else 1.0)
	if not bool(hand["spent"]) and way.length() >= far:
		hand["spent"] = true
		flick(c, side, towards(way))

static func towards(way: Vector2) -> String:
	if absf(way.x) > absf(way.y):
		return "RIGHT" if way.x > 0.0 else "LEFT"
	return "DOWN" if way.y > 0.0 else "UP"

func _key(c: Node, event: InputEventKey) -> bool:
	if not Keys.used(event) and not ARROWS.has(event.physical_keycode):
		return false
	if event.is_action("sign"):
		if event.is_pressed() and not event.is_echo():
			toggle(c)
		return true
	if not event.is_pressed() or event.is_echo():
		return false # a key that goes up may still end something that began before
	if ARROWS.has(event.physical_keycode):
		flick(c, "R", ARROWS[event.physical_keycode])
		return true
	for row: Array in [["move_forward", "UP"], ["move_back", "DOWN"], ["move_left", "LEFT"], ["move_right", "RIGHT"]]:
		if event.is_action(row[0]):
			flick(c, "L", row[1])
			return true
	if on: # any other key: he lets his hands sink, and that is all this press does
		_leave(c)
	return true

func mouse(c: Node, by: Vector2) -> void:
	_mouse_rest = 0.0
	if _mouse_done:
		return
	_mouse += by
	if _mouse.length() >= MOUSE_PX:
		_mouse_done = true
		flick(c, "R", towards(_mouse))
		_mouse = Vector2.ZERO

# One hand has drawn its half. The other one has a moment to do the same.
func flick(c: Node, side: String, way: String) -> void:
	if not on:
		return
	_since = 0.0
	_half[side] = [way, _clock]
	var other: String = "R" if side == "L" else "L"
	if not _half.has(other) or _clock - float((_half[other] as Array)[1]) > c.tune("sign_pair_s", 0.3):
		return
	var made: String = sign_of(str((_half["L"] as Array)[0]), str((_half["R"] as Array)[0]))
	_half.clear()
	if made == "" or _clock - _last_sign < c.tune("sign_gap_s", 0.2):
		return # hands that do not belong together, or faster than hands are: it costs the time, not the row
	_sign(c, made)

static func sign_of(left: String, right: String) -> String:
	match left + " " + right:
		"UP UP": return "RISE"
		"DOWN DOWN": return "ROOT"
		"LEFT RIGHT": return "OPEN"
		"RIGHT LEFT": return "CLOSE"
		"UP DOWN", "DOWN UP": return "TURN"
	return ""

# --- The signs -----------------------------------------------------------------------------------------------------------------------

func price(c: Node, art: Dictionary) -> float:
	return c.tune("sign_mana_" + str(art["id"]), 12.0)

# The arts that can still come out of what he has drawn.
func open_arts(row: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for art in ARTS:
		if (art["signs"] as Array).slice(0, row.size()) == Array(row):
			out.append(art)
	return out

func _sign(c: Node, made: String) -> void:
	var p: Node = c.player
	_last_sign = _clock
	var row: Array[String] = chain.duplicate()
	row.append(made)
	var left: Array[Dictionary] = open_arts(row)
	if left.is_empty(): # it leads nowhere: his hands fall apart and he may start again
		chain.clear()
		_half.clear()
		_say("THAT IS NO ART", "wrong")
		_pose(c, "")
		p.dash_vfx.play_sfx("guard")
		return
	# Paid as he goes, each sign its share of the cheapest art that is still open: whoever is struck in the middle has lost it.
	var cheapest: float = INF
	for art in left:
		cheapest = minf(cheapest, price(c, art) / float((art["signs"] as Array).size()))
	var whole: Dictionary = left[0] if (left[0]["signs"] as Array).size() == row.size() else {}
	var due: float = cheapest
	if not whole.is_empty():
		due = maxf(0.0, price(c, whole) - _paid)
	if whole.get("id", "") == "toll" and (rest_s > 0.0 or (is_instance_valid(fx) and fx.keeper.here())):
		_say("IT DOES NOT HEAR YOU YET", "rests")
		_leave(c)
		return
	if not c.spend_mana(due):
		_say("NOT ENOUGH MANA", "dry")
		_leave(c)
		return
	_paid = _paid + due if row.size() > 1 else due
	chain = row
	said = made
	_pose(c, made)
	fx.glyph(made)
	p.vibrate("light")
	var cue: String = CLIPS[made] # the sound has the name of the pose
	p.dash_vfx.play_sfx(cue)
	if not whole.is_empty():
		_let_go(c, whole)

var _paid: float = 0.0

func _let_go(c: Node, art: Dictionary) -> void:
	var id: String = art["id"]
	count[id] = int(count.get(id, 0)) + 1
	c.last_combat_action = str(art["name"]) + "!!"
	_say(str(art["name"]), id)
	match id:
		"burst": _burst(c)
		"fang": _send_fang(c)
		"edge": _blacken(c)
		"toll":
			calling = 0.0
			fx.keeper.call_up(c, _place_for(c), c.tune("sign_call_s", 0.7))
			c.player.dash_vfx.play_sfx("toll")
			fx.burst(c.player.global_position, 9.0) # where the floor opens it throws back who is near: that much time he has bought with four signs
			_shove(c, 0.0, c.tune("sign_call_push", 11.0), 0.9, 9.0)
	_leave(c)
	if id == "toll":
		_pose_clip(c, "sign_call", 0.2)
	else:
		_unpose(c, 0.34)

func _power(c: Node) -> float:
	return c.player.base_power * c.tune("player_damage_mult", 1.0) * c.tune("sign_damage", 1.0)

# Whatever is hurt by an art: no fist of his is in it, so his own picture does not stop.
func hurt(c: Node, td: Node3D, dmg: float, posture: float, push: Vector3, kind: String = "NORMAL") -> void:
	foreign = true
	c.apply_damage(td, dmg, posture, push, false, kind)
	foreign = false

func _burst(c: Node) -> void:
	fx.burst(c.player.global_position, c.tune("sign_burst_m", 5.0))
	c.player.dash_vfx.play_sfx("dual_cast_fire")
	_shove(c, 45.0 * _power(c), 13.0, 0.5, c.tune("sign_burst_m", 5.0))

func _shove(c: Node, dmg: float, speed: float, reels_s: float, wide: float) -> void:
	var p: Node = c.player
	for t in c.target_stats.keys():
		if not is_instance_valid(t) or not (t is Node3D):
			continue
		var away: Vector3 = ((t as Node3D).global_position - p.global_position) * Vector3(1.0, 0.0, 1.0)
		if away.length() > wide or absf((t as Node3D).global_position.y - p.global_position.y) > 2.5:
			continue
		var s: Dictionary = c.target_stats[t]
		var guarded: bool = dmg > 0.0 and float(s.get("guard_timer", 0.0)) > 0.0 and c._rival_guards_front(t)
		if dmg > 0.0:
			hurt(c, t, dmg, 20.0, away.normalized() * (speed * 0.55 if guarded else speed))
		if not guarded and int(s["ai_state"]) != c.AIState.DEAD: # whatever he was about to do is over
			c._rival_stand_down(s)
			var reeling: bool = int(s["ai_state"]) == c.AIState.STAGGERED
			s["ai_state"] = c.AIState.STAGGERED
			s["state_timer"] = reels_s if not reeling else maxf(reels_s, float(s["state_timer"]))
			s["vel"] = away.normalized() * speed

func _send_fang(c: Node) -> void:
	var td: Node3D = c.primary_rival()
	if td == null or not c.target_stats.has(td) or td.global_position.distance_to(c.player.global_position) > c.tune("sign_fang_m", 18.0):
		var ahead: Vector3 = c.player.stick_ahead()
		_fang = {"at": c.player.global_position + ahead * 5.0, "t": 0.0}
	else:
		_fang = {"at": td.global_position, "t": 0.0}
	_fang["at"] = fx.floor_at(_fang["at"])
	fx.crack(_fang["at"])

# The floor blackens first: he has that long to be somewhere else.
func _tick_fang(c: Node, delta: float) -> void:
	if _fang.is_empty():
		return
	_fang["t"] = float(_fang["t"]) + delta
	if float(_fang["t"]) < c.tune("sign_fang_s", 0.34):
		return
	var at: Vector3 = _fang["at"]
	_fang = {}
	fx.fang(at)
	c.player.dash_vfx.play_sfx("rubble")
	c.player.cam_shake_trauma = minf(1.0, c.player.cam_shake_trauma + 0.3)
	for t in c.target_stats.keys():
		if is_instance_valid(t) and t is Node3D and int((c.target_stats[t] as Dictionary)["ai_state"]) != c.AIState.DEAD:
			var off: Vector3 = (t as Node3D).global_position - at
			if Vector2(off.x, off.z).length() < 1.5 and off.y < 2.6:
				hurt(c, t, 90.0 * _power(c), 45.0, Vector3(off.x, 0.0, off.z).limit_length(1.0) + Vector3.UP * 8.0)

func _blacken(c: Node) -> void:
	var p: Node = c.player
	edge_s = c.tune("sign_edge_s", 12.0)
	p.dash_vfx.play_sfx("dual_cast_hum")
	if not p.weapon_armed():
		p.slash_anim_lock = 0.0
		p.toggle_weapon()

# By what his own blow is multiplied (gesture_combat.gd apply_damage).
func edge(c: Node) -> float:
	return c.tune("sign_edge_mult", 1.35) if by_hand and edge_s > 0.0 else 1.0

# --- The call ------------------------------------------------------------------------------------------------------------------------

# Beside him, half way to the rival, never on somebody.
func _place_for(c: Node) -> Vector3:
	var p: Node = c.player
	var ahead: Vector3 = p.stick_ahead()
	var td: Node3D = c.primary_rival()
	if td != null:
		ahead = (td.global_position - p.global_position) * Vector3(1.0, 0.0, 1.0)
	var near: float = clampf(ahead.length() * 0.4, 1.0, 3.0)
	ahead = ahead.normalized() if ahead.length() > 0.1 else Vector3.FORWARD
	return fx.floor_at(p.keep_inside_arena(p.global_position + ahead * near + ahead.cross(Vector3.UP) * 2.6))

func _break_call(c: Node) -> void:
	calling = -1.0
	fx.keeper.sink()
	_say("THE CALL IS BROKEN", "call broken")
	_unpose(c, 0.0)

func _broken(c: Node) -> void:
	count["broken"] = int(count.get("broken", 0)) + 1
	if calling >= 0.0:
		_break_call(c)
	else:
		_leave(c)
		_say("SIGN BROKEN", "broken")
	c.player.dash_vfx.play_sfx("shatter")

func tick(c: Node, delta: float) -> void:
	var p: Node = c.player
	told_s = maxf(0.0, told_s - delta)
	if fx == null and allowed(p):
		_fx(c)
	if not is_instance_valid(fx):
		return
	fx.keeper.tick(c, delta)
	fx.edge = edge_s if allowed(p) else 0.0
	if p.hitstop_timer > 0.0:
		return
	_clock += delta
	edge_s = maxf(0.0, edge_s - delta)
	rest_s = maxf(0.0, rest_s - delta)
	_tick_fang(c, delta)
	_mouse_rest += delta
	if _mouse_rest >= MOUSE_REST_S:
		_mouse_done = false
		_mouse = Vector2.ZERO
	if not holds_still():
		_hp = p.hp
		if _down_s > 0.0:
			_down_s -= delta
			if _down_s <= 0.0 and str(p.current_anim_clip).begins_with("sign_"):
				_pose_clip(c, "sign_down", 0.05)
		return
	if p.is_defeated or not c.result_state.is_empty() or not allowed(p):
		if calling >= 0.0:
			_break_call(c)
		_leave(c)
		return
	var struck: bool = p.hp < _hp - 0.5
	_hp = p.hp
	if struck or p.state == p.MoveState.HITSTUN or p.state == p.MoveState.DASH or c.close.busy():
		_broken(c)
		return
	p.slash_anim_lock = maxf(p.slash_anim_lock, 0.12) # the pose stands as long as he does
	if not p.has_own_library():
		var hold: Array = PLAIN[_show]
		p.set_dual_cast_pose(true, 0.7, hold[0], hold[1])
	if calling >= 0.0:
		calling += delta
		if calling >= c.tune("sign_call_s", 0.7):
			calling = -1.0
			rest_s = c.tune("sign_toll_rest_s", 20.0)
			fx.keeper.set_free(c.tune("sign_toll_s", 10.0))
			_unpose(c, 0.2)
		return
	_since += delta
	if _since > c.tune("sign_wait_s", 4.0):
		_leave(c)

# --- The picture ---------------------------------------------------------------------------------------------------------------------

func _fx(c: Node) -> void:
	if is_instance_valid(fx):
		return
	fx = (load("res://sign_fx.gd") as GDScript).new()
	c.add_child(fx)
	fx.setup(c, self)

func _pose(c: Node, made: String) -> void:
	_show = made
	_pose_clip(c, str(CLIPS.get(made, "sign_ready")), 0.12)

func _pose_clip(c: Node, clip: String, lock: float) -> void:
	var p: Node = c.player
	if p.has_own_library() and p.active_anim_player.has_animation(clip):
		p.slash_anim_lock = 0.0
		p.play_combat_clip(clip, "", lock)

# He comes out of it: the last sign stands for a moment more.
func _unpose(c: Node, stay: float) -> void:
	var p: Node = c.player
	if p == null:
		return
	if p.has_own_library():
		_down_s = maxf(stay, 0.01)
	elif bool(p._cast_active):
		p.set_dual_cast_pose(false, 0.0, 0.0, Vector2.ZERO)
