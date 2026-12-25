extends RefCounted

# The locked camera while a fighter is high up: how much farther back the lens has to stand and how much it has to look up (or down) so
# that both fighters stay in the picture. Only what is missing: near the ground, and while the usual framing shows both, it is all zero.
# The lens stays low on a long arm (just over the floor) and looks up; that shows a high rival from the shortest distance. It does not
# go up and down with the player either: falling with him it would have to swing its view by 25 degrees in a quarter of a second.
# Nothing jumps: arm and tilt sit on springs, the turn has a top speed. So as not to come late they aim at where both will be in a
# moment (a throw: climb, gravity, floor), not at where they are.

const BODY_LO: float = -0.5    # of a fighter, from the middle of his body: hips ...
const BODY_HI: float = 0.85    # ... to the crown
const NEAR_M: float = 0.4      # a point closer to the lens than this counts as beside it
const GRAVITY: float = 24.0    # the rival's fall (gesture_combat.gd)
const VANISH_M: float = 1.5    # farther than this in one picture is a vanish, not a flight
const SIDE_LEAD_M: float = 2.0 # a dash in the air ends at the other fighter: never look farther ahead to the side than this
const CALM_S: float = 0.5      # how long the calm turning lasts after both are down again ...
const ROUND_RAD: float = 0.17  # ... or until the lens looks at him to within 10 degrees ...
const LATE_S: float = 1.0      # ... but no longer than this

var arm: float = 0.0           # metres on top of the usual arm
var tilt: float = 0.0          # degrees the lens looks up on top of the arm's own pitch
var share: float = 0.0         # 1 while somebody is high up, then fading: how much this framing rules over shots and the usual lens
var arm_goal: float = 0.0      # where the two springs are heading (the test and the trace read them)
var tilt_goal: float = 0.0
var _arm_v: float = 0.0
var _tilt_v: float = 0.0
var calm: bool = false         # turn() turns the camera, not the usual quick chase
var _yaw_v: float = 0.0
var _off: float = 0.0
var _late: float = 0.0
var _root_y: float = NAN      # height of the arm's root in the world while `share` rules
var _root_v: float = 0.0
var _vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # player, rival
var _was: Array[Vector3] = [Vector3.INF, Vector3.INF]

# One exact step of a critically damped spring: no overshoot, the same at any frame rate. Returns (place, speed).
static func spring(x: float, v: float, goal: float, quick: float, dt: float) -> Vector2:
	var fade: float = exp(-quick * dt)
	var off: float = x - goal
	var c: float = (v + quick * off) * dt
	return Vector2(goal + (off + c) * fade, (v - quick * c) * fade)

# The pitch (deg, + = looking up, lens under the pivot) an arm of this length may have before the lens is closer than `clear` to the floor.
static func low_pitch(length: float, pivot_h: float, clear: float) -> float:
	return rad_to_deg(asin(clampf((pivot_h - clear) / maxf(length, 0.1), -0.9, 0.9)))

# Lowest and highest angle (rad) of the bodies seen from the lens. bodies: (metres in front of the pivot, height of the middle) each.
static func span(lens: Vector2, bodies: Array[Vector2]) -> Vector2:
	var out := Vector2(INF, -INF)
	for b in bodies:
		var ahead: float = maxf(NEAR_M, b.x - lens.x)
		out.x = minf(out.x, atan2(b.y + BODY_LO - lens.y, ahead))
		out.y = maxf(out.y, atan2(b.y + BODY_HI - lens.y, ahead))
	return out

static func _fits(length: float, bodies: Array[Vector2], pivot_h: float, pitch: float, room: float, clear: float) -> bool:
	var up: float = deg_to_rad(minf(pitch, low_pitch(length, pivot_h, clear)))
	var s: Vector2 = span(Vector2(-cos(up) * length, pivot_h - sin(up) * length), bodies)
	return s.y - s.x <= room

# The shortest arm from `least` to `most` that shows all bodies within an angle of `room` (rad).
static func arm_for(bodies: Array[Vector2], pivot_h: float, pitch: float, room: float, clear: float, least: float, most: float) -> float:
	if _fits(least, bodies, pivot_h, pitch, room, clear):
		return least
	var a: float = least
	var b: float = most
	for i in range(9):
		var mid: float = (a + b) * 0.5
		if _fits(mid, bodies, pivot_h, pitch, room, clear):
			b = mid
		else:
			a = mid
	return b

# How far to tilt from `pitch` (rad) to have the two in the middle of the free part of the picture: `over` above the line of sight (less,
# the rival's health bar hangs there), `under` below it. (Tilting only once one of them reaches the edge comes too late: he is gone
# before the lens is round.)
static func tilt_for(s: Vector2, pitch: float, over: float, under: float) -> float:
	return (s.x + s.y + under - over) * 0.5 - pitch

# Where a body will be in `lead` seconds if nobody touches him: up at most to the top of his climb, down at most to the floor.
static func soon(at: Vector3, vel: Vector3, lead: float, ground_y: float) -> Vector3:
	var t: float = minf(lead, vel.y / GRAVITY) if vel.y > 0.0 else lead
	var side := Vector2(vel.x, vel.z) * lead
	side = side.limit_length(SIDE_LEAD_M)
	return Vector3(at.x + side.x, maxf(minf(at.y, ground_y), at.y + vel.y * t - 0.5 * GRAVITY * t * t), at.z + side.y)

# Speeds from the places themselves (online the rival has no speed of his own here), smoothed over a few pictures.
func _watch(i: int, at: Vector3, dt: float) -> void:
	var gone: bool = not _was[i].is_finite() or at.distance_to(_was[i]) > VANISH_M
	if gone:
		_vel[i] = Vector3.ZERO
		if i == 1 and _was[i].is_finite():
			share = 0.0 # he vanished somewhere else: turn to him as fast as ever
			calm = false
			_yaw_v = 0.0
	elif dt > 0.0:
		_vel[i] = _vel[i].lerp((at - _was[i]) / dt, 1.0 - exp(-25.0 * dt))
	_was[i] = at

# Something stands behind the lens and holds the arm at `length`: from there it goes on growing by itself, instead of jumping out to its
# full length the moment the way is clear.
func blocked(length: float) -> void:
	if arm > length:
		arm = maxf(0.0, length)
		_arm_v = minf(0.0, _arm_v)

# Height of the arm's root: usual = where it would be now (with the player), low = over a player who stands on the floor.
func root_height(dt: float, usual: float, low: float, quick: float) -> float:
	if share <= 0.0:
		_root_y = NAN
		return usual
	if is_nan(_root_y):
		_root_y = usual
		_root_v = _vel[0].y
	var r: Vector2 = spring(_root_y, _root_v, lerpf(usual, low, share), quick, dt)
	_root_y = r.x
	_root_v = r.y
	return _root_y

# pivot = the arm's root (where it is heading), ahead = flat unit vector of the view, usual = the usual arm, pitch = the arm's pitch now
# (deg), lens = where the camera is now, v = the numbers: fov, top + edge (how much of the upper and the lower half of the picture is
# free), most, clear, lead, quick, back, from (the rival this many metres above standing height: full force, from 0.6 of it on it fades in).
func follow(dt: float, pivot: Vector3, ahead: Vector3, usual: float, pitch: float, lens: Vector3, me: Vector3, him: Vector3, floor_y: float, v: Dictionary) -> void:
	_watch(0, me, dt)
	_watch(1, him, dt)
	var stand: float = floor_y + 0.95 # the middle of a standing body
	var me_soon: Vector3 = soon(me, _vel[0], v["lead"], stand)
	var him_soon: Vector3 = soon(him, _vel[1], v["lead"], stand)
	var high: float = smoothstep(float(v["from"]) * 0.6, float(v["from"]), maxf(him.y, him_soon.y) - stand)
	share = maxf(high, share - dt / CALM_S)
	# Not back to the usual quick turning before the lens is round, or it catches up in one jerk.
	_late = 0.0 if share > 0.0 else _late + dt
	calm = share > 0.0 or (calm and absf(_off) > ROUND_RAD and _late < LATE_S)
	var half: float = tan(deg_to_rad(float(v["fov"]) * 0.5))
	var over: float = atan(half * float(v["top"]))
	var under: float = atan(half * float(v["edge"]))
	var root := Vector3(pivot.x, floor_y, pivot.z)
	var now: Array[Vector2] = []
	var later: Array[Vector2] = []
	for p: Vector3 in [me, him]:
		now.append(Vector2((p - root).dot(ahead), p.y - floor_y))
	for p: Vector3 in [me_soon, him_soon]:
		later.append(Vector2((p - root).dot(ahead), p.y - floor_y))
	var goal: float = 0.0
	if high > 0.0:
		var pivot_h: float = pivot.y - floor_y
		var most: float = maxf(usual, v["most"])
		goal = maxf(arm_for(now, pivot_h, pitch, over + under, v["clear"], usual, most), arm_for(later, pivot_h, pitch, over + under, v["clear"], usual, most)) - usual
	arm_goal = goal * high
	var a: Vector2 = spring(arm, _arm_v, arm_goal, float(v["quick"]) if arm_goal > arm else float(v["back"]), dt)
	arm = maxf(0.0, a.x)
	_arm_v = a.y
	# The tilt is measured from where the lens really is (a wall behind it may hold the arm short), for now and for in a moment.
	var eye := Vector2((lens - root).dot(ahead), lens.y - floor_y)
	tilt_goal = rad_to_deg(tilt_for(span(eye, now + later), deg_to_rad(pitch), over, under)) * high
	var t: Vector2 = spring(tilt, _tilt_v, tilt_goal, v["quick"], dt)
	tilt = t.x
	_tilt_v = t.y
	if high <= 0.0:
		_settle()

# A spring only ever comes near its goal: the last millimetres are nothing.
func _settle() -> void:
	if arm < 0.002:
		arm = 0.0
		_arm_v = 0.0
	if absf(tilt) < 0.01:
		tilt = 0.0
		_tilt_v = 0.0

# The camera's own turning while it is `calm`. He may pass right overhead, and his bearing flips; from far back that hardly matters, so
# the lens comes round calmly: `aside` = how far he is to the side as a share of the arm, top = degrees a second at most.
func turn(yaw: float, goal: float, aside: float, top: float, dt: float) -> float:
	var off: float = angle_difference(yaw, goal)
	_off = off
	var speed: float = clampf(off * 7.0 * smoothstep(0.02, 0.3, aside), -deg_to_rad(top), deg_to_rad(top))
	_yaw_v = lerpf(_yaw_v, speed, 1.0 - exp(-12.0 * dt))
	return wrapf(yaw + _yaw_v * dt, -PI, PI)

# No lock, first person, a menu: back to nothing on the same springs.
func rest(dt: float, back: float) -> void:
	_was = [Vector3.INF, Vector3.INF]
	_yaw_v = 0.0
	calm = false
	share = maxf(0.0, share - dt / CALM_S)
	var a: Vector2 = spring(arm, _arm_v, 0.0, back, dt)
	var t: Vector2 = spring(tilt, _tilt_v, 0.0, back, dt)
	arm = maxf(0.0, a.x)
	tilt = t.x
	_arm_v = a.y
	_tilt_v = t.y
	_settle()
