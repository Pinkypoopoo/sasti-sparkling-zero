extends "res://character_body_3d.gd"

# The player of the camera test: the game's fighter with another view switch. Third person is the game's own camera, worked out every picture,
# also while first person is shown; first person is worked out the same way. view_brain.gd decides, view_lens.gd leads the lens from one to
# the other. The combat code may set `grab_holds` while a grab runs: no switch then.
const Brain := preload("res://camera_lab/view_brain.gd")
const Lens := preload("res://camera_lab/view_lens.gd")
const Crowd := preload("res://camera_lab/crowd_lens.gd")
const HEAD_IN_M: float = 0.70     # nearer than this to his eyes the lens counts as in the head: hands of first person, own body cut away
const HEAD_OUT_M: float = 0.45    # on the way out the body is back before anybody can see hands without one
const HEAD_CLEAR_M: float = 0.22  # out of the walls

var new_view: bool = true         # false = the game's own old switch, to compare
var brain := Brain.new()
var path := Lens.new()
var crowd := Crowd.new()
var grab_holds: bool = false
var quick_in: float = 29.0        # tempo of the glide, 1/s: 9 / tempo = seconds
var quick_out: float = 29.0
var quick_danger: float = 39.0
var far_turn: float = 0.56        # share of the tempo when it has to turn half round on the way ...
var far_way: float = 0.55         # ... and when the lens stands 9.5 m off
var wall_quick: float = 38.0      # 1/s, how fast a wall pushes the lens towards his head
var slowest: float = 0.49         # ... but never less than this
var turn_most: float = 13.5       # radians a second first person turns at most
var third: Dictionary = {"pos": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "fov": 54.0}
var first: Dictionary = {"pos": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "fov": 82.0}
var in_head: bool = false
var foes_seen: Array = []         # what the brain was told (tests, marks)

var _own_pivot := Transform3D.IDENTITY # the game's camera as it left it: it goes on from there, not from where the picture was
var _own_cam := Transform3D.IDENTITY
var _own_fov: float = 54.0
var _own_look := Vector2.ZERO
var _own_live: bool = false
var _wrote := Vector2.ZERO        # cam_rot as this script left it: what differs next time came from the finger or the mouse
var _finger_s: float = 9.0        # since then
var _yaw_v: float = 0.0
var _pitch_v: float = 0.0
var _eye := Vector2.ZERO          # height and speed of the eyes
var _kick: float = 0.0
var _mix := Lens.Soft.new()       # 0 = the game's camera, 1 = the one for several rivals
var _tall: float = 0.0            # one high above the other: a wider picture
var _mix_turn: float = 0.0
var _was_at: Dictionary = {}      # id: place and speed of a rival
var _pull: float = 1.0            # share of the way a wall leaves free
var calm := Lens.Calm.new()
var _aid := Vector2.ZERO          # yaw and pitch that keep the rival in the picture on the way
var _aid_v: float = 0.0
var _roll := Vector2.ZERO
var _turn_v: float = 0.0            # how fast the picture turns
var _yaw_own_was: float = 0.0
var _behind := Vector3.ZERO       # how far the lens still is from where it belongs after a leap of his
var _behind_v := Vector3.ZERO
var _leapt_s: float = 9.0
var _leapt_now: bool = false
var _leap := Vector3.ZERO
var _me_was := Vector3.ZERO
var _at_was := Vector3.ZERO
var _at_step := Vector3.ZERO
var _way_top: float = 1.0         # how far the last way in had come
var _pull_third: float = 1.0
var _shake_t: float = 0.0
var _tempo_was: float = 1.0
var _step_usual: float = 1.0 / 60.0
var _stick_ref: float = 0.0       # where "up" on the stick went last
var _stick_add: float = 0.0       # kept while the thumb stays as it is, so a switch never bends his way
var _stick_was := Vector2.ZERO
var _stick_live: bool = false

var glide_s: float = 0.40         # what the tempo above comes to, for the test's sliders

func set_glide(seconds: float) -> void:
	glide_s = clampf(seconds, 0.15, 1.2)
	quick_in = 29.0 * 0.40 / glide_s
	quick_out = quick_in

# The new switch or the game's own, also in the middle of a fight.
func set_new_view(on: bool) -> void:
	if on == new_view:
		return
	if new_view:
		_let_go()
	else:
		fpp_blend = 0.0
		fpp_view_active = false
		_own_live = false
	new_view = on
	view_afresh()

func _process(delta: float) -> void:
	super(delta)

func _do_process(delta: float) -> void:
	if not new_view:
		super(delta)
		return
	if p5_camera_override:
		_let_go()
		super(delta)
		return
	var dt: float = _real_step(delta)
	delta = dt * Engine.time_scale # the game's camera works its own time out from this
	_read_finger(dt)
	_look_round(dt)
	_decide(dt)
	_tick_third(delta, dt)
	_tick_first(dt)
	_show(dt)

# Real seconds since the last picture. The freeze of a hit can begin or end between the engine's stopwatch and this script; then `delta` still
# belongs to the old tempo and dividing by the new one would make the lens leap ten pictures at once.
func _real_step(delta: float) -> float:
	var now: float = delta / maxf(0.05, Engine.time_scale)
	var before: float = delta / maxf(0.05, _tempo_was)
	_tempo_was = Engine.time_scale
	var dt: float = now if absf(now - _step_usual) <= absf(before - _step_usual) else before
	_step_usual = lerpf(_step_usual, clampf(dt, 0.004, 0.05), 0.2)
	return dt

# The menu takes the camera: everything back as the game expects it.
func _let_go() -> void:
	if path.w > 0.0:
		camera_pivot.transform = _own_pivot
		path.glide.set_to(0.0)
		path.w = 0.0
	fpp_blend = 0.0
	fpp_view_active = false
	in_head = false
	brain.reset()
	calm = Lens.Calm.new()
	_own_live = false

func _read_finger(dt: float) -> void:
	_finger_s += dt
	var by := Vector2(wrapf(cam_rot_y - _wrote.x, -180.0, 180.0), cam_rot_x - _wrote.y)
	if by.length() > 35.0: # no finger is so fast: the game turned the view itself (a jump behind the rival). The eyes follow him softly anyway.
		return
	if _own_live and by.length() > 0.02:
		_finger_s = 0.0
		if path.w > 0.0 and not _held(brain.focus):
			first["yaw"] = wrapf(float(first["yaw"]) + deg_to_rad(by.x), -PI, PI)
			first["pitch"] = clampf(float(first["pitch"]) + deg_to_rad(by.y), deg_to_rad(-CAMERA_PITCH_DOWN_MAX), deg_to_rad(CAMERA_PITCH_UP_MAX))

# A new round, he was set down somewhere else: a new picture, nothing to melt.
func view_afresh() -> void:
	brain.reset()
	calm = Lens.Calm.new()
	path.glide.set_to(0.0)
	path.w = 0.0
	_mix.set_to(0.0)
	_pull = 1.0
	_pull_third = 1.0
	_aid = Vector2.ZERO
	_behind = Vector3.ZERO
	_me_was = _soft_at(self)
	_aid_v = 0.0
	_turn_v = 0.0
	_yaw_own_was = NAN

func _held(id: int) -> bool:
	return is_locked_on and is_instance_valid(lock_target) and lock_target.get_instance_id() == id

static func _soft_at(who: Node3D) -> Vector3:
	return who.get_global_transform_interpolated().origin

func _look_round(dt: float) -> void:
	foes_seen.clear()
	if combat == null:
		return
	var lens: Transform3D = camera.global_transform.affine_inverse()
	var tall: float = tan(deg_to_rad(camera.fov) * 0.5)
	var wide: float = tall * _aspect()
	var gone: Array = _was_at.keys()
	for who: Node3D in combat.target_stats.keys():
		if not is_instance_valid(who):
			continue
		var s: Dictionary = combat.target_stats[who]
		var st: int = int(s.get("ai_state", 0))
		var id: int = who.get_instance_id()
		var at: Vector3 = _soft_at(who)
		var vel := Vector3.ZERO
		if _was_at.has(id):
			var step: Vector3 = at - (_was_at[id][0] as Vector3)
			vel = (_was_at[id][1] as Vector3).lerp(step / maxf(dt, 0.001), 1.0 - exp(-30.0 * dt)) if step.length() < 1.5 else Vector3.ZERO
		_was_at[id] = [at, vel]
		gone.erase(id)
		var p: Vector3 = lens * (at + Vector3.UP * 0.4)
		foes_seen.append({"id": id, "at": at, "vel": vel, "mine": velocity, "blow": st == combat.AIState.TELEGRAPH or st == combat.AIState.STRIKE_ACTIVE,
			"down": st == combat.AIState.DEAD or st == combat.AIState.RAGDOLL_KO, "hidden": p.z > -0.1 or absf(p.x) > -p.z * wide or absf(p.y) > -p.z * tall, "who": who})
	for id in gone:
		_was_at.erase(id)

# close_fight.gd: one has the other, or throws him.
func in_grab() -> bool:
	return combat != null and is_instance_valid(lock_target) and combat.close.owns(lock_target)

func _hold_now() -> Brain.Hold:
	if grab_holds or in_grab() or hitstop_timer > 0.0:
		return Brain.Hold.GRAB
	if combat != null and (combat.deflect_recovery_timer > 0.0 or combat.riposte_timer > 0.0):
		return Brain.Hold.PARRY
	if view_busy() or state == MoveState.HITSTUN or combat != null and (combat.strike_pending() or combat.parry_window_timer > 0.0):
		return Brain.Hold.SWING
	return Brain.Hold.NONE

func _decide(dt: float) -> void:
	var look: Vector3 = Lens.forward(first["yaw"] if path.w > 0.5 or brain.fpp else third["yaw"])
	var lock: int = view_lock()
	var me: Vector3 = _soft_at(self)
	var held: int = lock_target.get_instance_id() if is_locked_on and is_instance_valid(lock_target) else 0
	if lock == ViewLock.FPP and not posing_win(): # chosen by hand: nothing but the marks
		brain.fpp = true
		brain.step(dt, me, look, foes_seen, held, Brain.Hold.GRAB)
		brain.fpp = true
	elif brain.step(dt, me, look, foes_seen, held, _hold_now(), lock == ViewLock.AUTO and not posing_win()):
		if brain.fpp and is_locked_on and held != brain.focus: # the one who came near is the one he fights
			var him: Node3D = _foe(brain.focus)
			if him != null:
				lock_target = him

func _foe(id: int) -> Node3D:
	for f: Dictionary in foes_seen:
		if f["id"] == id:
			return f["who"]
	return null

# --- third person: the game's own camera, as if first person did not exist
func tick_camera_mode(real_delta: float) -> void:
	if not new_view:
		super(real_delta)
		return
	_measure_rival()
	view_source = "lock" if view_lock() != ViewLock.AUTO else "sphere"
	whip_timer = 0.0

func _tick_third(delta: float, dt: float) -> void:
	var held: bool = is_locked_on and is_instance_valid(lock_target)
	_kick = move_toward(maxf(_kick, punch_kick), 0.0, dt * 18.0)
	if _own_live:
		camera_pivot.transform = _own_pivot
		camera.transform = _own_cam
		camera.fov = _own_fov
		if held or path.w > 0.0 and path.w < 1.0:
			cam_rot_y = _own_look.x
			cam_rot_x = _own_look.y
		elif path.w >= 1.0: # nobody locked: it waits behind his eyes
			cam_rot_y = rad_to_deg(first["yaw"])
			cam_rot_x = clampf(rad_to_deg(first["pitch"]), camera_pitch_min, camera_pitch_max)
	fpp_blend = 0.0
	if path.w >= 1.0:
		fight_cam._cut = true # nobody sees it: it stands where it wants to be, so the way out never starts from an old place
	super._do_process(delta)
	_own_pivot = camera_pivot.transform
	_own_cam = camera.transform
	_own_fov = camera.fov
	_own_look = Vector2(cam_rot_y, cam_rot_x)
	_own_live = true
	var turn: Vector3 = camera_pivot.global_rotation
	var lens: Vector3 = _own_pivot.origin + Basis.from_euler(turn) * _own_cam.origin
	third = {"pos": lens, "yaw": turn.y, "pitch": turn.x, "fov": _own_fov}
	_tick_crowd(dt)

# More than one rival and one of them dangerous, or one high above: a picture with all of them.
func _tick_crowd(dt: float) -> void:
	var others: Array[Vector3] = []
	var me: Vector3 = _soft_at(self)
	for f: Dictionary in foes_seen:
		if not f["down"] and (f["id"] == brain.danger or f["id"] == brain.focus or (f["at"] as Vector3).distance_to(me) < 6.0):
			others.append((f["at"] as Vector3) + ((f["vel"] as Vector3) - velocity) * (0.12 if brain.steep else 0.0)) # where he will be when the lens is there
	var asked: bool = not brain.fpp and (brain.danger != 0 and (others.size() > 1 or _mix.out > 0.0 and not others.is_empty()) or brain.steep and not others.is_empty())
	if asked and _mix.out <= 0.0:
		crowd.start(first["yaw"] if path.w > 0.5 else third["yaw"])
		if path.w > 0.9:
			_mix.set_to(1.0) # nobody sees third person yet
	if not asked and path.w >= 1.0:
		_mix.set_to(0.0)
	var was: float = _mix.out
	var g: float = _mix.to(1.0 if asked else 0.0, 13.0 * lerpf(1.0, 0.55, smoothstep(deg_to_rad(40.0), deg_to_rad(150.0), absf(_mix_turn))), dt)
	if g <= 0.0:
		return
	if not others.is_empty():
		crowd.far_m = 13.0 if brain.steep else 8.5
		crowd.quick = 14.0 if brain.steep else 9.0
		_tall = move_toward(_tall, 1.0 if brain.steep else 0.0, dt * 4.0)
		crowd.step(dt, me, others, {"fov": lerpf(third["fov"], 68.0, _tall), "aspect": _aspect()}, get_world_3d().direct_space_state, [get_rid()])
	var raw: float = wrapf(crowd.yaw - float(third["yaw"]), -PI, PI)
	_mix_turn = raw if was <= 0.0 or g >= 1.0 else _mix_turn + wrapf(raw - _mix_turn, -PI, PI)
	# Round him, not through him: what is mixed is the place in the view's own axes.
	var own: Vector3 = (Basis(Vector3.UP, third["yaw"]) * Basis(Vector3.RIGHT, third["pitch"])).inverse() * (third["pos"] as Vector3)
	var tilt: float = lerpf(third["pitch"], crowd.pitch, g)
	var round_yaw: float = float(third["yaw"]) + _mix_turn * g
	third["pos"] = Basis(Vector3.UP, round_yaw) * Basis(Vector3.RIGHT, tilt) * own.lerp(crowd.off, g)
	third["yaw"] = wrapf(round_yaw, -PI, PI)
	third["pitch"] = tilt
	third["fov"] = lerpf(third["fov"], 68.0, _tall * g)

# --- first person
func _tick_first(dt: float) -> void:
	var anchor: Vector3 = _fpp_eye_anchor()
	if _eye == Vector2.ZERO:
		_eye = Vector2(anchor.y, 0.0)
	_eye = Crowd._spring(_eye.x, _eye.y, anchor.y, 16.0, dt) # the drawings change twelve times a second, the eyes must not
	var me: Vector3 = _soft_at(self)
	var him: Node3D = _foe(brain.focus)
	var fresh: bool = path.w <= 0.0
	var goal_yaw: float = first["yaw"]
	var goal_pitch: float = first["pitch"]
	var led: bool = him != null and (_held(brain.focus) or _finger_s > 0.5 or fresh)
	if led:
		var to: Vector3 = _soft_at(him) - me
		var flat: float = Vector2(to.x, to.z).length()
		if flat > 0.45:
			goal_yaw = atan2(-to.x, -to.z)
		var high: float = rad_to_deg(atan2(to.y + 1.0 - _eye.x, maxf(0.9, flat)))
		var room: float = rad_to_deg(atan(tan(deg_to_rad(float(first["fov"]) * 0.5)) * _cam_tune("cam_lock_center", 0.6) * 0.9))
		goal_pitch = deg_to_rad(clampf(high + clampf(FPP_PITCH_BIAS, -room, room), -CAMERA_PITCH_DOWN_MAX, FPP_LOCK_PITCH_UP_MAX))
	elif fresh:
		goal_yaw = third["yaw"]
		goal_pitch = 0.0
	if fresh:
		first["yaw"] = goal_yaw
		first["pitch"] = goal_pitch
		_yaw_v = 0.0
		_pitch_v = 0.0
	elif not brain.fpp and led: # on the way out the eyes let go of him, or two turns add up
		var slow: float = exp(-9.0 * dt)
		first["yaw"] = wrapf(float(first["yaw"]) + _yaw_v * dt, -PI, PI)
		first["pitch"] = float(first["pitch"]) + _pitch_v * dt
		_yaw_v *= slow
		_pitch_v *= slow
	elif led:
		var gone: float = wrapf(goal_yaw - float(first["yaw"]), -PI, PI)
		var hurry: float = 1.0 + 0.9 * smoothstep(0.35, 0.9, maxf(absf(gone), absf(goal_pitch - float(first["pitch"])) * 1.4)) # he slips to the edge of the picture
		var most: float = lerpf(3.0 * turn_most, turn_most, smoothstep(0.05, 0.5, path.w))
		gone = clampf(gone, -2.0 * most / (17.0 * hurry), 2.0 * most / (17.0 * hurry)) # the spring's own top speed: a rival who vanishes behind him is found quickly, but it is no whirl
		var a: Vector2 = Crowd._spring(0.0, _yaw_v, gone, 17.0 * hurry, dt)
		first["yaw"] = wrapf(float(first["yaw"]) + a.x, -PI, PI)
		_yaw_v = a.y
		var b: Vector2 = Crowd._spring(first["pitch"], _pitch_v, goal_pitch, 14.0 * hurry, dt)
		first["pitch"] = b.x
		_pitch_v = b.y
	else:
		_yaw_v = 0.0
		_pitch_v = 0.0
	_shake_t += dt
	var shake: float = cam_shake_trauma * cam_shake_trauma * 0.06
	var away: Vector3 = Lens.forward(first["yaw"])
	first["pos"] = Vector3(sin(_shake_t * 71.0) * shake, _eye.x + sin(_shake_t * 93.0 + 1.0) * shake, 0.0) + away * FPP_EYE_FORWARD
	first["fov"] = _cam_tune("cam_fpp_fov", 82.0) - target_push

# --- what is shown
func _show(dt: float) -> void:
	_feel_leap(dt)
	var seen: Dictionary = _calm_third(dt)
	if brain.fpp:
		_way_top = path.w
	var quick: float = lerpf(quick_out, quick_danger, smoothstep(0.7, 0.98, _way_top)) if not brain.fpp and brain.urgent else (quick_in if brain.fpp else quick_out) # turned round halfway in: no hurry, or it is a jolt
	quick *= maxf(slowest, lerpf(1.0, far_turn, smoothstep(deg_to_rad(50.0), deg_to_rad(170.0), absf(path._turn))) * lerpf(1.0, far_way, smoothstep(2.5, 9.0, (seen["pos"] as Vector3).length())))
	path.step(dt, brain.fpp, quick, seen, first)
	var w: float = path.w
	fpp_blend = w
	var own_way: bool = w > 0.0 or _mix.out > 0.0 or calm.melting() # else it is the game's camera, and that one minds the walls itself
	var at: Vector3 = _out_of_walls(path.pos, dt, own_way) if own_way or _pull < 0.995 else path.pos
	if not own_way and _pull >= 0.995:
		_pull = 1.0
	at = _stay_behind(at, dt)
	in_head = w > 0.35 and at.distance_to(first["pos"]) < (HEAD_IN_M if brain.fpp else HEAD_OUT_M)
	fpp_view_active = in_head
	if _arm_mask < 0:
		_arm_mask = spring_arm.collision_mask
	spring_arm.collision_mask = 0
	spring_arm.position = Vector3.ZERO
	spring_arm.spring_length = 0.0
	camera.position = Vector3.ZERO
	camera_pivot.position = at
	_keep_in_picture(at, own_way, dt)
	camera_pivot.global_rotation = Vector3(clampf(path.pitch + _aid.y, -1.45, 1.45), wrapf(path.yaw + _aid.x, -PI, PI), 0.0)
	_roll = Crowd._spring(_roll.x, _roll.y, lerpf(_own_cam.basis.get_euler().z, camera_roll_target + own_moves.eyes.y, w), 20.0, dt) # the lean of a wall run ends in one picture, the picture does not
	camera.rotation = Vector3((deg_to_rad(_kick) + own_moves.eyes.z) * w, 0.0, _roll.x)
	camera.fov = path.fov
	if w > 0.0 and visual_root != null: # the body looks where the eyes do
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, first["yaw"], 1.0 if w >= 1.0 else 1.0 - exp(-60.0 * w * w * dt))
	var unseen: bool = in_head # all at once while the picture moves fastest: his shoulder fills it for a moment and is gone
	camera.set_cull_mask_value(HEAD_MASK_RENDER_LAYER, not unseen)
	camera.set_cull_mask_value(TORSO_RENDER_LAYER, not unseen)
	if w > 0.5 or not (is_locked_on and is_instance_valid(lock_target)):
		cam_rot_y = rad_to_deg(path.yaw if w > 0.0 else _own_look.x * PI / 180.0)
		cam_rot_x = rad_to_deg(path.pitch) if w > 0.0 else _own_look.y
	if w > 0.0:
		camera_pitch_min = -lerpf(-camera_pitch_min, CAMERA_PITCH_DOWN_MAX, w)
		camera_pitch_max = lerpf(camera_pitch_max, CAMERA_PITCH_UP_MAX, w)
	_wrote = Vector2(cam_rot_y, cam_rot_x)

# On the way between the two views the lens may turn past the rival. Then it is turned back just as far as he needs to stay in the picture.
# The turn that is seen is one single turn with a soft start and end, whoever asked for it: the glide, the eyes or this.
const TURN_HARD: float = 300.0 # radians a second, a second: 4.8 degrees from one step to the next at 60 pictures a second
const TURN_FASTEST: float = 14.0
const AID_HARD: float = 160.0
func _keep_in_picture(at: Vector3, own_way: bool, dt: float) -> void:
	var want := Vector2.ZERO
	var him: Node3D = _foe(brain.focus)
	var led: bool = him != null and own_way and _held(brain.focus)
	if led and path.w < 1.0:
		var to: Vector3 = _soft_at(him) + Vector3.UP * 0.3 - (_soft_at(self) + at)
		var flat: float = Vector2(to.x, to.z).length()
		var tall: float = deg_to_rad(path.fov) * 0.5
		var share: float = 1.0 - smoothstep(0.75, 1.0, path.w)
		var side: float = wrapf(atan2(-to.x, -to.z) - path.yaw, -PI, PI)
		var room: float = atan(tan(tall) * _aspect()) * 0.62
		want.x = (side - clampf(side, -room, room)) * share * smoothstep(0.4, 1.3, flat)
		var up: float = atan2(to.y, maxf(0.3, flat)) - path.pitch
		want.y = (up - clampf(up, -tall * 0.6, tall * 0.6)) * share
	if is_nan(_yaw_own_was):
		_yaw_own_was = path.yaw
	var pace_own: float = wrapf(path.yaw - _yaw_own_was, -PI, PI) / dt
	_yaw_own_was = path.yaw
	if not led and absf(_aid.x) < 0.001: # nobody locked: the finger leads, nothing in between
		_aid.x = 0.0
		_turn_v = clampf(pace_own, -TURN_FASTEST, TURN_FASTEST)
	else:
		var left: float = wrapf(want.x - _aid.x + pace_own * dt, -PI, PI) # from what was seen last to where it should look now
		var ahead: float = left - pace_own * dt
		var pace: float = pace_own + signf(ahead) * minf(minf(14.0 * absf(ahead), absf(ahead) / dt), 0.8 * sqrt(2.0 * TURN_HARD * absf(ahead)))
		_turn_v = move_toward(_turn_v, clampf(pace, -TURN_FASTEST, TURN_FASTEST), TURN_HARD * dt)
		_aid.x = wrapf(_aid.x + (_turn_v - pace_own) * dt, -PI, PI)
	var rise: float = want.y - _aid.y
	_aid_v = move_toward(_aid_v, signf(rise) * minf(minf(14.0 * absf(rise), 0.8 * sqrt(2.0 * AID_HARD * absf(rise))), 8.0), AID_HARD * dt)
	_aid.y += _aid_v * dt

func _calm_third(dt: float) -> Dictionary:
	var own: Vector3 = (Basis(Vector3.UP, third["yaw"]) * Basis(Vector3.RIGHT, third["pitch"])).inverse() * (third["pos"] as Vector3)
	var now: Array[float] = [third["yaw"], third["pitch"], own.x, own.y, own.z, third["fov"]]
	var led: bool = is_locked_on and is_instance_valid(lock_target) or _mix.out > 0.0 # without a lock the finger leads, and nothing may stand between them
	var v: Array[float] = calm.see(now, brain.fpp, path.w < 1.0 and (path.w > 0.0 or led or calm.melting()), dt)
	var at: Vector3 = Basis(Vector3.UP, v[0]) * Basis(Vector3.RIGHT, v[1]) * Vector3(v[2], v[3], v[4])
	if _mix.out > 0.0 or calm.melting() or _pull_third < 0.995: # a wall in front of the place it is going to: it never sets out for there
		var core := Vector3(0.0, _eye.x, 0.0)
		var free: float = _free(core, at - core)
		if path.w >= 0.999 or _leapt_now:
			_pull_third = free
		elif free < _pull_third:
			_pull_third += (free - _pull_third) * (1.0 - exp(-16.0 * dt))
		else:
			_pull_third = minf(free, _pull_third + (1.0 - _pull_third) * (1.0 - exp(-6.0 * dt)))
		at = core + (at - core) * _pull_third
	else:
		_pull_third = 1.0
	return {"yaw": wrapf(v[0], -PI, PI), "pitch": v[1], "pos": at, "fov": v[5]}

# The share of a way from his head that no wall blocks.
func _free(core: Vector3, way: Vector3, me: Vector3 = _soft_at(self)) -> float:
	if way.length() < 0.05:
		return 1.0
	var from: Vector3 = me + core
	var q := PhysicsRayQueryParameters3D.create(from, from + way + way.normalized() * HEAD_CLEAR_M)
	q.exclude = [get_rid()]
	var h: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty() or not h["collider"] is StaticBody3D:
		return 1.0
	return clampf((from.distance_to(h["position"]) - HEAD_CLEAR_M) / way.length(), 0.0, 1.0)

# The game set him down metres away (a jump to the rival) and the lens would now stand in the floor or behind a wall: it stays where it is in
# the world for a moment and flies after him.
const LEAP_SPEED: float = 90.0 # metres a second: no dash is so fast
func _feel_leap(dt: float) -> void:
	var me: Vector3 = _soft_at(self)
	_leap = me - _me_was
	_me_was = me
	_leapt_s += dt
	_leapt_now = false
	if path.w >= 0.8 or _leap.length() < LEAP_SPEED * dt or path.w <= 0.0 and _mix.out <= 0.0 and not calm.melting():
		return
	var core := Vector3(0.0, _eye.x, 0.0)
	_leapt_now = _leapt_s < 0.06 or _free(core, _at_was - core, global_position) < 0.98 # the engine may spread one leap over a few pictures: what counts is where it ends
	if _leapt_now:
		_leapt_s = 0.0

func _stay_behind(at: Vector3, dt: float) -> Vector3:
	if _leapt_now:
		_behind += _at_was + _at_step - _leap - at # and it goes on as fast as it went
		_behind_v = Vector3.ZERO
	else:
		_at_step = (at - _at_was).limit_length(0.5)
	_at_was = at
	if _behind == Vector3.ZERO:
		return at
	for i in range(3):
		var o: Vector2 = Crowd._spring(_behind[i], _behind_v[i], 0.0, 8.0, dt)
		_behind[i] = o.x
		_behind_v[i] = o.y
	if _behind.length() < 0.003:
		_behind = Vector3.ZERO
	return at + _behind

# A wall between his head and the lens: nearer to him, at once; back out softly.
func _out_of_walls(at: Vector3, dt: float, look: bool) -> Vector3:
	var core := Vector3(0.0, _eye.x, 0.0)
	var way: Vector3 = at - core
	var free: float = _free(core, way) if look else 1.0
	if _leapt_now:
		_pull = free
	elif free < _pull: # quickly, but not in one picture
		_pull += (free - _pull) * (1.0 - exp(-wall_quick * dt))
	else:
		_pull = minf(free, _pull + (1.0 - _pull) * (1.0 - exp(-8.0 * dt)))
	return core + way * _pull

func fpp_lens_active() -> bool:
	return in_head if new_view else super()

# --- the stick: a switch never bends the way he runs
func stick_ahead() -> Vector3:
	if not new_view:
		return super()
	return Lens.forward(_stick_ref + _stick_add)

func _stick_now() -> Vector2:
	if left_touch_id != -1 and is_left_dragging:
		return stick_vector(left_touch_current - left_touch_start)
	var drag: Vector2 = combat.get_move_drag() if combat != null else Vector2.ZERO
	return stick_vector(drag) if drag != Vector2.ZERO else Input.get_vector("move_left", "move_right", "move_forward", "move_back")

func _ahead_now() -> float:
	if is_locked_on and is_instance_valid(lock_target):
		var to: Vector3 = lock_target.global_position - global_position
		return atan2(-to.x, -to.z) if Vector2(to.x, to.z).length() > 0.4 else _stick_ref
	return deg_to_rad(cam_rot_y)

func _do_physics(delta: float) -> void:
	if new_view and not p5_camera_override:
		var stick: Vector2 = _stick_now()
		var ref: float = _ahead_now()
		var turned: float = wrapf(ref - _stick_ref, -PI, PI)
		var kept: bool = _stick_live and stick.length() > 0.05 and _stick_was.length() > 0.05 and absf(stick.angle_to(_stick_was)) < deg_to_rad(35.0)
		if not kept:
			_stick_add = 0.0
			_stick_was = stick
		elif path.w > 0.0 and path.w < 1.0 and _finger_s > 0.1 and not _steady(): # the picture turned, not he
			_stick_add = wrapf(_stick_add - turned, -PI, PI)
		_stick_ref = ref
		_stick_live = true
	super(delta)

# Locked on the same rival all the way: "up" is towards him in both views, nothing to keep.
var _lock_was: int = 0
func _steady() -> bool:
	var id: int = lock_target.get_instance_id() if is_locked_on and is_instance_valid(lock_target) else 0
	var same: bool = id != 0 and id == _lock_was
	_lock_was = id
	return same
