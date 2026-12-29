extends RefCounted

# What flicks of the left thumb do beside the dash (switch "swipe_steps", solo fights):
#   back once: one short step out of reach. Again: a dash back. A third time: a leap back over his own head. Each one breaks into the one before it.
#   ahead: the dash, and he runs on by himself as long as the way is free; the other thumb steers with the view. Any touch of the left half, a blow, a guard
#   or the rival in front of him ends it.
#   out ahead and straight back in one stroke (key "turn"): he turns round on the spot. The rival is let go; turned back to him he is locked again.
const AtkGesture := preload("res://atk_gesture.gd")
const FLICK_S: float = 0.24
const TURN_S: float = 0.42         # the whole stroke, out and back
const LEG_PX: float = 36.0         # each half of it
enum Back { NONE, STEP, DASH, LEAP }

var last: Back = Back.NONE         # how far the row of flicks back has come
var leaping: bool = false
var running: bool = false          # he runs on by himself
var turning: float = 0.0           # degrees that are left
var _since: float = 9.0            # seconds since the last flick back
var _line := PackedVector2Array()
var _leap_s: float = 0.0
var _way := Vector3.ZERO
var _stuck_s: float = 0.0
var _back_to_him: bool = false     # the turn ends in front of the rival

static func on(p: Node) -> bool:
	return not p.pvp_rules and p.data_store != null and p.data_store.tuning_bool("swipe_steps", true)

func reset() -> void:
	last = Back.NONE
	leaping = false
	running = false
	turning = 0.0
	_since = 9.0
	_line.clear()

func press(at: Vector2) -> void:
	running = false
	_line = PackedVector2Array([at])

func move(at: Vector2) -> void:
	_line.append(at)

# The finger lifts after `seconds`. True = it was one of these, nothing else may read it.
func lift(p: Node, at: Vector2, seconds: float, flick_px: float, most_px: float) -> bool:
	if not on(p) or _line.is_empty():
		return false
	_line.append(at)
	var drawn: Dictionary = AtkGesture.read(_line, seconds * 1000.0, 0.0, LEG_PX, 140.0)
	var way: Vector2 = at - _line[0]
	_line.clear()
	if int(drawn["kind"]) == AtkGesture.Kind.BENT:
		if seconds <= TURN_S and (drawn["from"] as Vector2).y < -0.8 and (drawn["to"] as Vector2).y > 0.8:
			return turn(p)
		return false
	if seconds > FLICK_S or way.length() < flick_px or way.length() > most_px:
		return false
	if way.normalized().y > 0.75 and (p.is_on_floor() or p.global_position.y - p._floor_y < 0.5): # in the air it stays the boost it was
		back(p)
		return true
	return false

# One more flick back.
func back(p: Node) -> void:
	running = false
	if p.is_defeated or p.is_wall_running:
		return
	var busy: bool = p.state == p.MoveState.HITSTUN or (p.combat != null and p.combat.close.busy())
	last = Back.STEP if busy or _since > p.tune_f("step_gap_s", 0.42) or last == Back.LEAP else ((last + 1) as Back)
	_since = 0.0
	var away: Vector3 = _behind(p)
	if last == Back.LEAP and p.is_on_floor():
		_leap(p, away)
		return
	if last != Back.STEP: # out of the step, without waiting for it
		p.dash_cd_timer = 0.0
	p.step_next = last == Back.STEP
	p.trigger_dash(away)
	p.step_next = false

# Away from the rival he looks at, else towards the lens.
func _behind(p: Node) -> Vector3:
	var ahead: Vector3 = p.stick_ahead()
	if p.is_locked_on and is_instance_valid(p.lock_target):
		var to: Vector3 = ((p.lock_target as Node3D).global_position - p.global_position) * Vector3(1.0, 0.0, 1.0)
		if to.length() > 0.3:
			ahead = to.normalized()
	return -ahead

func _leap(p: Node, away: Vector3) -> void:
	p.end_dash()
	if p.combat != null:
		p.combat._cancel_strike()
	leaping = true
	_leap_s = 0.0
	_way = away * p.tune_f("leap_back_ms", 9.0)
	p.state = p.MoveState.AIR
	p.jump_count = 1
	p.velocity = _way + Vector3.UP * p.tune_f("leap_up_ms", 9.0)
	p.dash_cd_timer = p.tune_f("dash_cd_s", 0.25)
	if p.dash_vfx != null:
		p.dash_vfx.play_sfx("dash")
		p.dash_vfx.spawn_cel_smoke(p.global_position - Vector3.UP * 0.75, 5, -away, 0.9)

# The first part of the leap slips a blow like the first part of a dash.
func slips(p: Node) -> bool:
	return leaping and _leap_s <= p.tune_f("dash_evade_s", 0.2)

# In the air of the leap the stick has little to say.
func grip() -> float:
	return 0.08 if leaping else 1.0

# A dash ahead has begun: he may run on when it ends.
func ahead(p: Node) -> void:
	running = on(p) and p.tune_bool("swipe_run_on", true)
	_stuck_s = 0.0

func runs(p: Node) -> bool:
	return running and p.state in [p.MoveState.GROUND, p.MoveState.AIR, p.MoveState.SPRINT]

func turn(p: Node) -> bool:
	if not on(p) or p.is_defeated or p.state == p.MoveState.HITSTUN or absf(turning) > 0.0 or p.is_wall_running or (p.combat != null and (p.combat.close.busy() or p.combat.strike_pending())):
		return false
	var him: Node3D = p.combat.primary_rival() if p.combat != null else null
	_back_to_him = him != null and not p.is_locked_on and p.combat.result_state.is_empty() and p.stick_ahead().dot((him.global_position - p.global_position) * Vector3(1.0, 0.0, 1.0)) < 0.0
	p.is_locked_on = false
	p.lock_target = null
	running = false
	turning = 180.0
	if p.has_own_library() and p.is_on_floor() and not p.fpp_view_active:
		p.play_combat_clip("about", "", p.tune_f("turn_s", 0.26))
	if p.dash_vfx != null and p.is_on_floor():
		p.dash_vfx.spawn_cel_smoke(p.global_position - Vector3.UP * 0.75, 3, Vector3.UP, 0.6)
	return true

# Every picture, before the camera: the view swings round, quick in the middle and soft at both ends.
func look(p: Node, delta: float) -> void:
	if turning <= 0.0:
		return
	var u: float = 1.0 - turning / 180.0
	var rate: float = 180.0 / maxf(0.08, p.tune_f("turn_s", 0.26))
	var by: float = minf(turning, rate * (0.35 + 1.75 * sqrt(maxf(0.0, u * (1.0 - u)))) * delta)
	turning -= by
	p.cam_rot_y += by
	if p.fpp_blend <= 0.0 and p.visual_root != null:
		p.visual_root.rotation.y += deg_to_rad(by)
	if turning < 0.5:
		p.cam_rot_y += turning
		turning = 0.0
		if _back_to_him and not p.is_locked_on:
			p.toggle_lock_on()

# Every physics tick, before he moves.
func tick(p: Node, delta: float) -> void:
	_since += delta if p.hitstop_timer <= 0.0 else 0.0
	if leaping:
		_leap_s += delta
		if p.state != p.MoveState.AIR or p.air_slam_active or p.is_wall_running or (_leap_s > 0.12 and p.is_on_floor()):
			leaping = false
	if not running:
		return
	var free: bool = on(p) and not p.is_defeated and not p.p5_camera_override and p.state != p.MoveState.HITSTUN and p.state != p.MoveState.GUARD and p.state != p.MoveState.WINDUP
	if free and p.combat != null:
		free = not p.combat.strike_pending() and not p.combat.close.busy() and not p.combat.is_spell_weaving() and p.combat.result_state.is_empty()
		var him: Node3D = p.combat.primary_rival()
		if free and him != null and is_instance_valid(him) and him.visible:
			var to: Vector3 = (him.global_position - p.global_position) * Vector3(1.0, 0.0, 1.0)
			free = to.length() > p.tune_f("run_on_gap_m", 3.4) or to.dot(p.stick_ahead()) < 0.0
	if free and runs(p) and not p.is_wall_running:
		_stuck_s = _stuck_s + delta if Vector2(p.velocity.x, p.velocity.z).length() < 1.5 else 0.0
		free = _stuck_s < 0.3
	running = free
