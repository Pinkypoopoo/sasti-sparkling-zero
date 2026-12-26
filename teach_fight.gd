extends Control

# The teaching fight: seven things, each learned by doing it, about 90 seconds. Offered at the first start (main_menu.gd, Page.WELCOME), always
# there in the main menu (HOW TO FIGHT), SKIP is on the screen all the time.
# One short line at a time, a gold ring on the control it is about, a fingertip that shows the gesture. It waits: just before his blow lands
# the rival hangs in the air until the player has answered. Nothing can go wrong: no damage, no clock, a wrong move changes nothing.
# Nothing stays behind: the rules it needs are borrowed (CombatData.borrow), the KO counts for no record (combat.practice).

const Keys := preload("res://keys.gd")
const RosterInfo := preload("res://roster_info.gd")
const HudBatch := preload("res://hud_batch.gd")
const TouchLayout := preload("res://touch_layout.gd")
const GOLD: Color = Color(1.0, 0.82, 0.3)
const BONE: Color = Color(0.96, 0.94, 0.88)
const INK: Color = Color(0.03, 0.02, 0.04)
const ARENA: int = 0                 # Ink Cathedral: the plainest floor
const HANG_S: float = 0.1            # his blow stops this long before it lands

# id, line on a phone, line at a keyboard, control with the ring, what the fingertip does. The three blows have a second line for the moment
# the rival hangs in the air. What takes timing is done twice ("times"), the second round with a line of its own ("again").
const STEPS: Array[Dictionary] = [
	{"id": "move", "say": "DRAG YOUR LEFT THUMB TO RUN", "keys": "{move_forward} {move_left} {move_back} {move_right}: RUN", "on": "thumb", "show": "drag"},
	{"id": "string", "say": "TAP ATK THREE TIMES", "keys": "CLICK THREE TIMES", "on": "atk", "show": "tap3", "times": 2, "again": "GOOD. THE SAME AGAIN"},
	{"id": "dodge", "say": "HERE COMES A BLOW...", "keys": "HERE COMES A BLOW...", "now": "NOW FLICK YOUR LEFT THUMB: DODGE", "now_keys": "NOW {dash}: DODGE", "on": "thumb", "show": "flick", "times": 2, "again": "HERE COMES ANOTHER..."},
	{"id": "guard", "say": "HOLD ATK TO BLOCK", "keys": "HOLD {guard} TO BLOCK", "now": "HOLD ATK TO BLOCK", "now_keys": "HOLD {guard} TO BLOCK", "on": "atk", "show": "hold"},
	{"id": "parry", "say": "LET GO. WATCH THE FIST...", "keys": "LET GO. WATCH THE FIST...", "now": "NOW TAP ATK: PARRY", "now_keys": "NOW TAP {guard}: PARRY", "on": "atk", "show": "tap", "times": 2, "again": "WATCH THE FIST..."},
	{"id": "spell", "say": "FLICK UP ON WEAVE: FIRE", "keys": "HOLD {weave_a} AND {weave_b}, LET GO: INK LANCE", "on": "weave", "show": "flick_up"},
	{"id": "ko", "say": "SWIPE ATK: FINISH THE FIGHT", "keys": "RIGHT CLICK: FINISH THE FIGHT", "on": "atk", "show": "swipe"},
	{"id": "end", "say": "YOU ARE READY", "keys": "YOU ARE READY", "on": "", "show": ""},
]
# Third person over the shoulder, so that the raised fist is seen beside the player's own fighter; no second phase, no punished mashing.
const RULES: Dictionary = {"immortal_mode": true, "cam_view_lock": 1, "auto_lock_on": true, "boss_phase2_enabled": false, "ai_anti_spam_enabled": false,
	"ai_habit_adapt_enabled": false, "cam_shoulder_x": 1.2, "cam_tpp_height": 1.7, "cam_lock_min": 3.4, "cam_lock_far": 3.8}

var studio: Control = null
var player: Node3D = null
var combat: Node = null
var on: bool = false
var step: int = 0
var round_no: int = 0                # 0, then 1 for what is done twice
var hanging: bool = false            # his blow waits for the player's answer
var swings: int = 0                  # how often he has struck in this step
var _hb: HudBatch = HudBatch.new()
var _began_ms: int = 0               # this step
var _done_ms: int = 0                # 0 = not done yet
var _swing_ms: int = 0               # when his next blow may begin
var _taps: int = 0                   # of the string, 0 to 3
var _restarts: int = 0               # how often he was too slow for it; the third time it counts anyway
var _cast: bool = false
var _marks: Dictionary = {}          # the fight's counters when the step began
var _ai_before: int = 0

func setup(p_studio: Control) -> void:
	studio = p_studio
	player = studio.player
	combat = studio.combat
	name = "TeachFight"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback)

func id() -> String:
	return STEPS[step]["id"] if on else ""

# --- Begin, end, skip ------------------------------------------------------------------------------------------------------

func start() -> void:
	stop()
	on = true
	player.data_store.borrow(RULES)
	combat.practice = true
	_ai_before = combat.ai_mode
	combat.ai_mode = combat.AIMode.STATIC_BAG
	if studio.region_idx != ARENA:
		studio.travel_to_region(ARENA)
	var partner: int = _partner()
	combat.seat_rival_slot(partner)
	combat.name_rival(RosterInfo.full_name(partner))
	combat.reset_duel()
	# The rival in the middle, where the ground is free for 12 m around: no crate between the lens and the fist.
	player.global_position = Vector3(0.0, 0.95, _tune("teach_start_m", 11.0))
	_rival().global_position = Vector3(0.0, 1.0, 0.0)
	player.is_locked_on = true
	player.lock_target = _rival()
	player.snap_view_to(_rival().global_position)
	combat.blow_landed.connect(_on_blow)
	studio.sync_touch()
	_go(0)

# The first ready fighter who is not the player's own.
func _partner() -> int:
	var mine: int = int(round(_tune("vrm_model", 1.0)))
	for slot in RosterInfo.pick_slots(false):
		if slot != mine:
			return slot
	return 0

# Every way out comes through here: the lesson leaves no trace.
func stop() -> void:
	if not on:
		return
	on = false
	_let_time_run()
	combat.practice = false
	combat.ai_mode = _ai_before
	combat.rival_slot_forced = -1
	if combat.blow_landed.is_connected(_on_blow):
		combat.blow_landed.disconnect(_on_blow)
	player.data_store.give_back()
	studio.sync_touch()
	queue_redraw()

# SKIP, and the end: back to the main menu.
func skip() -> void:
	stop()
	studio.menu.open()

# --- The steps ---------------------------------------------------------------------------------------------------------------

func _rival() -> Node3D:
	return combat.primary_rival()

func times(which: int) -> int:
	return int(STEPS[which].get("times", 1))

func _go(to: int, again: int = 0) -> void:
	step = to
	round_no = again
	_began_ms = Time.get_ticks_msec()
	_done_ms = 0
	_swing_ms = _began_ms + 900
	_taps = 0
	_restarts = 0
	_cast = false
	swings = 0
	hanging = false
	combat.last_combat_action = "" # what counts must happen in this step
	_marks = {"blocks": combat.duel_parries_landed, "dodges": combat.duel_perfect_dodges, "hits": combat.duel_hits_taken, "casts": combat.magic.cast_count if combat.magic != null else 0}
	# He stands still for the first two, then he recovers from blows by himself and keeps near.
	combat.ai_mode = combat.AIMode.STATIC_BAG if step < 2 else combat.AIMode.COMBO_ATTACKER
	queue_redraw()

func _on_blow(move: int) -> void:
	if not on or _done_ms > 0:
		return
	if id() == "string" and move >= player.FighterStats.Move.TAP1 and move <= player.FighterStats.Move.TAP3:
		if move == player.FighterStats.Move.TAP1 and _taps > 0:
			_restarts += 1 # too slow: the string began again
		_taps = move - player.FighterStats.Move.TAP1 + 1
	elif id() == "spell" and move == player.FighterStats.Move.SPELL:
		_cast = true

func _process(_delta: float) -> void:
	if not on:
		return
	if studio.in_menu() or studio.fp_mod.is_p2p_connected:
		stop()
		return
	if studio.arena_loading() or get_tree().paused:
		return
	var now: int = Time.get_ticks_msec()
	var td: Node3D = _rival()
	var s: Dictionary = combat.target_stats[td]
	_keep_fair(s)
	if _done_ms > 0:
		_hold_back(s)
		var pause: float = _tune("teach_pause_s", 0.9) * (2.0 if id() == "spell" else 1.0) # the fireball has to arrive
		if now - _done_ms >= int(pause * 1000.0):
			if round_no + 1 < times(step):
				_go(step, round_no + 1)
			else:
				_go(step + 1)
	else:
		match id():
			"move":
				_done_if(player.global_position.distance_to(td.global_position) <= 3.6)
			"string":
				_done_if(_taps >= 3 or _restarts >= 3)
			"dodge":
				_swing(s, td, now)
				_done_if(_vanished() or combat.duel_perfect_dodges > int(_marks["dodges"]))
			"guard":
				_swing(s, td, now)
				if _vanished(): # a dash instead: well dodged, but not this lesson
					_marks["blocks"] = combat.duel_parries_landed
					combat.last_combat_action = ""
				_done_if(combat.duel_parries_landed > int(_marks["blocks"]))
			"parry":
				_swing(s, td, now)
				_done_if(combat.deflect_recovery_timer > 0.0)
			"spell":
				_hold_back(s)
				_done_if(_cast or (combat.magic != null and combat.magic.cast_count > int(_marks["casts"])) or combat.last_combat_action == "INK LANCE!!")
			"ko":
				_hold_back(s)
				if combat.result_state == "VICTORY":
					_go(step + 1)
			"end":
				if now - _began_ms >= int(_tune("teach_end_s", 2.8) * 1000.0):
					skip()
					return
	queue_redraw()

# A dash into his raised arm: the player stands behind him.
func _vanished() -> bool:
	return combat.last_combat_action == "Z-VANISH COUNTER!!"

func _done_if(done: bool) -> void:
	if done and _done_ms == 0:
		_let_time_run()
		_done_ms = Time.get_ticks_msec()
		if player.dash_vfx != null:
			player.dash_vfx.play_sfx("menu_tap")

# No damage, always mana, no Ink Cut, and nobody falls before the last lesson.
func _keep_fair(s: Dictionary) -> void:
	player.hp = player.max_hp
	player.mana = player.max_mana
	combat._parry_chain_ms = 0.0
	if combat.result_state == "":
		# In the last step the blows count; nothing brings him back above its share, neither mending nor a reset from the pause menu.
		s["hp"] = minf(float(s["hp"]), float(s["max_hp"]) * _tune("teach_ko_share", 0.12)) if id() == "ko" else float(s["max_hp"])
		if id() != "parry":
			s["posture"] = minf(float(s["posture"]), float(s["max_posture"]) * 0.5)

# He comes near and stands there.
func _hold_back(s: Dictionary) -> void:
	hanging = false
	s["state_timer"] = maxf(float(s["state_timer"]), 0.5) if int(s["ai_state"]) in [combat.AIState.IDLE, combat.AIState.PURSUIT] else float(s["state_timer"])

# One slow blow after the other, each of them waiting in the air for the answer.
func _swing(s: Dictionary, td: Node3D, now: int) -> void:
	var state: int = int(s["ai_state"])
	if state == combat.AIState.IDLE or state == combat.AIState.PURSUIT:
		_hold_back(s)
		if now >= _swing_ms and player.global_position.distance_to(td.global_position) <= 5.0 and player.state != player.MoveState.HITSTUN:
			swings += 1
			s["combo_left"] = 1
			combat._begin_telegraph(s, td)
			s["state_timer"] = _tune("teach_windup_s", 0.9)
			s["swing_wind"] = s["state_timer"]
	elif state == combat.AIState.TELEGRAPH:
		_swing_ms = now + 1100
		if float(s["state_timer"]) > HANG_S:
			return
		if _answered():
			_let_time_run()
			return
		hanging = true
		s["state_timer"] = HANG_S
		s["swing_t"] = minf(float(s["swing_t"]), float(s["swing_wind"]) - HANG_S)
		player.dash_cd_timer = 0.0
		combat.time_arbiter.request(combat.TimePriority.FEEL, _tune("teach_slow", 0.05), 150.0)
	else:
		hanging = false

# Has the player done his part, so that the blow may land?
func _answered() -> bool:
	match id():
		"dodge":
			return player.state == player.MoveState.DASH
		"guard":
			var since: int = combat._atk_down_ms if combat.right_touch_id != -1 else (_keys_down_ms if combat.pc_guard_held else -1)
			if since < 0 or Time.get_ticks_msec() - since < int(_tune("teach_hold_s", 0.35) * 1000.0):
				return false
			combat.parry_window_timer = 0.0 # a held guard, not a lucky parry
			return true
		"parry":
			if combat.parry_window_timer <= 0.0:
				return false
			combat.parry_window_timer = maxf(combat.parry_window_timer, _tune("parry_window", 0.24))
			return true
	return true

var _keys_down_ms: int = 0

func _unhandled_key_input(event: InputEvent) -> void:
	if on and event.is_pressed() and not event.is_echo():
		_keys_down_ms = Time.get_ticks_msec()

func _let_time_run() -> void:
	hanging = false
	combat.time_arbiter.release(combat.TimePriority.FEEL)

# --- What is on the screen -----------------------------------------------------------------------------------------------------

func line() -> String:
	var it: Dictionary = STEPS[step]
	var keys: bool = player.is_desktop_pc() and TouchLayout.pretend.is_empty()
	if id() == "string" and _restarts > 0 and _done_ms == 0:
		return "QUICKER: CLICK, CLICK, CLICK" if keys else "QUICKER: TAP, TAP, TAP"
	if hanging and it.has("now"):
		return str(it["now_keys" if keys else "now"]).format(Keys.names(player.data_store.key_binds))
	return it["again"] if round_no > 0 else str(it["keys" if keys else "say"]).format(Keys.names(player.data_store.key_binds))

func _draw() -> void:
	if not on or studio.arena_loading() or bool(studio.fp_mod.p5_pause_active):
		return
	_hb.begin()
	var t: float = float(Time.get_ticks_msec() - _began_ms) / 1000.0
	var done: bool = _done_ms > 0 or id() == "end"
	var bar: Rect2 = studio.touch.rect("line")
	_hb.draw_rect(bar.grow(3.0), Color(0.0, 0.0, 0.0, 0.7))
	_hb.draw_rect(bar, Color(INK, 0.86))
	_hb.draw_rect(Rect2(bar.position, Vector2(7.0, bar.size.y)), GOLD)
	var words: String = line()
	var font: Font = ThemeDB.fallback_font
	var px: int = int(_tune("teach_text_px", 32.0))
	while px > 14 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > bar.size.x - 40.0:
		px -= 1
	_hb.draw_string(font, Vector2(bar.position.x + 7.0, bar.get_center().y + float(px) * 0.35), words, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x - 7.0, px, GOLD if done or hanging else BONE)
	# One mark for everything that is to be done, under the line; the string has its three taps.
	var marks: int = 0
	var here: int = 0
	for i in range(STEPS.size() - 1):
		if i == step:
			here = marks + round_no
		marks += times(i)
	if id() == "end":
		here = marks
	for i in range(marks):
		var at := Vector2(bar.get_center().x + (float(i) - float(marks - 1) * 0.5) * 22.0, bar.end.y + 14.0)
		var full: bool = i < here or (i == here and _done_ms > 0)
		_hb.draw_circle(at, 6.0, Color(0.0, 0.0, 0.0, 0.7))
		_hb.draw_circle(at, 4.5, GOLD if full else Color(BONE, 0.9 if i == here else 0.3))
	if id() == "string":
		for i in range(3):
			var tap_at: Vector2 = studio.touch.centre("atk") + Vector2((float(i) - 1.0) * 26.0, -studio.touch.rect("atk").size.y * 0.5 - 20.0)
			_hb.draw_circle(tap_at, 9.0, Color(0.0, 0.0, 0.0, 0.7))
			_hb.draw_circle(tap_at, 7.0, GOLD if i < _taps else Color(BONE, 0.35))
	_draw_skip()
	var it: Dictionary = STEPS[step]
	# While he only winds up there is nothing to do yet.
	if not done and (hanging or not words.ends_with("...")):
		_draw_hint(str(it["on"]), str(it["show"]), t)
	_hb.flush(self)

func _draw_skip() -> void:
	var r: Rect2 = studio.touch.rect("skip")
	_hb.draw_rect(r, Color(0.05, 0.05, 0.08, 0.72))
	_hb.draw_rect(r, Color(0.72, 0.71, 0.7), false, 2.5)
	_hb.draw_string(ThemeDB.fallback_font, Vector2(r.position.x, r.get_center().y + 6.0), "SKIP", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, Color(0.72, 0.71, 0.7))

# The ring on the control, and a fingertip that does it over and over.
func _draw_hint(control: String, gesture: String, t: float) -> void:
	var r: Rect2 = studio.touch.rect(control)
	var middle: Vector2 = r.get_center()
	var breath: float = 0.5 + 0.5 * sin(t * 5.0)
	if control != "thumb":
		_hb.draw_arc(middle, r.size.x * 0.5 + 6.0 + 7.0 * breath, 0.0, TAU, 48, Color(GOLD, 0.95 - 0.45 * breath), 5.0)
	var from: Vector2 = middle
	var to: Vector2 = middle
	var takes: float = 0.0 # the way there
	var every: float = 1.4
	match gesture:
		"drag":
			from = middle + Vector2(0.0, 70.0)
			to = middle + Vector2(0.0, -70.0)
			takes = 0.8
			every = 1.7
		"flick":
			from = middle + Vector2(-60.0, 0.0)
			to = middle + Vector2(60.0, 0.0)
			takes = 0.16
		"flick_up":
			to = middle + Vector2(0.0, -110.0)
			takes = 0.16
		"swipe":
			from = middle + Vector2(-30.0, 10.0)
			to = middle + Vector2(130.0, -30.0)
			takes = 0.2
	var u: float = fmod(t, every)
	var press: float = 1.0
	if gesture == "tap3":
		press = 1.0 if u < 1.05 and fmod(u, 0.35) < 0.16 else 0.0
	elif gesture == "tap":
		press = 1.0 if fmod(t, 0.7) < 0.3 else 0.0
	elif gesture == "hold":
		_hb.draw_arc(middle, 34.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(u / 1.0, 0.0, 1.0), 40, GOLD, 6.0)
	else:
		press = clampf((every - u) / 0.35, 0.0, 1.0) # it lifts and fades, then begins again
	var along: float = clampf((u - 0.25) / maxf(0.01, takes), 0.0, 1.0) if takes > 0.0 else 0.0
	var tip: Vector2 = from.lerp(to, along)
	if takes > 0.0:
		_hb.draw_line(from, tip, Color(GOLD, 0.6 * press), 9.0)
		if along >= 1.0:
			var way: Vector2 = (to - from).normalized()
			_hb.draw_polyline(PackedVector2Array([to - way.rotated(0.6) * 26.0, to, to - way.rotated(-0.6) * 26.0]), Color(GOLD, press), 6.0)
	_hb.draw_circle(tip, 24.0 - 5.0 * press, Color(BONE, 0.25 + 0.45 * press))
	_hb.draw_arc(tip, 24.0 - 5.0 * press, 0.0, TAU, 32, Color(INK, 0.8), 3.0)
