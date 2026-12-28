extends RefCounted

# Decides which view it is: first or third person. Only the decision, no camera and no scene, so thousands of fights can be tried in a second.
#   an invisible sphere round the player: a rival inside it = first person, at once; he leaves the larger one = third person
#   somebody in the blind spot begins a blow (or comes flying) = third person, at once, even while the player is hitting
#   never while a grab, a parry or the freeze of a hit holds the picture; the player's own swing is waited for, but only shortly
#   whoever dances on the edge does not make it flicker: every quick return makes the way out longer
var enter_m: float = 3.5          # the sphere
var leave_m: float = 5.0          # and the larger one for leaving
var slack_step_m: float = 1.6     # a return within `again_s` pushes the way out this much farther ...
var slack_most_m: float = 3.2     # ... up to this
var again_s: float = 3.0
var hold_in_s: float = 0.45       # first person stays at least so long (the blind spot does not wait for it)
var hold_out_s: float = 0.45
var brush_s: float = 0.08         # somebody faster than brush_speed has to be inside for so long: a dash past him is no visit
var brush_speed: float = 12.0
var gone_soon_s: float = 0.20      # and who will be out again so soon is none either
var whirl_speed: float = 6.0      # radians a second round the player: while he is whirled round so fast the way in waits ...
var whirl_wait_s: float = 0.30    # ... but not longer than this
var swing_wait_s: float = 0.35    # his own swing holds the view for this long at most
var parry_wait_s: float = 0.40    # one parry after the other does not either
var grab_wait_s: float = 4.0      # a grab that never ends does not hold it for ever
var blind_deg: float = 48.0       # farther than this from the middle of the view = not seen in first person
var danger_m: float = 7.5         # a blow begun this near counts
var rush_s: float = 0.45          # or he will be here so soon
var rush_speed: float = 7.0
var steep_in_deg: float = 32.0    # a rival higher or lower than this is seen better from outside: first person only begins below it ...
var steep_out_deg: float = 48.0   # ... and ends above it (looking down it is a little less), before he is over his head and out of the picture
var steep_far_m: float = 2.4      # nearer than this he is seen at any angle
var steep_top_deg: float = 78.0   # straight above or below: at no distance
var level_wait_s: float = 0.35    # so long after that before first person comes back
var level_most_s: float = 1.4     # doubles with every time, up to this
var steep_s: float = 0.12         # looks so far ahead
var lost_wait_s: float = 0.30     # the eyes get this long to find a rival who vanished from the picture, then third person shows him
var calm_s: float = 1.0           # quiet this long after a danger before first person comes back; doubles with every further one, up to calm_most_s
var calm_most_s: float = 4.0
var mark_m: float = 11.0          # an unseen rival this near gets a mark at the edge of the picture

enum Hold { NONE, SWING, GRAB, PARRY }

var fpp: bool = false
var focus: int = 0                # whom first person looks at
var danger: int = 0               # who forced third person, 0 = nobody
var why: String = "start"
var steep: bool = false           # the one who matters is far above or below: third person shows both, one over the other
var marks: Array[Dictionary] = [] # {id, angle (radians, + = right), near 0..1, hot}
var slack: float = 0.0
var changes: int = 0
var urgent: bool = false          # the last change was for a danger
var _since: float = 9.0           # since the last change
var _inside: Dictionary = {}      # id: seconds in the sphere
var _asked_s: float = 0.0         # how long a change has been waiting
var _grab_s: float = 0.0
var _calm_left: float = 0.0
var _calm_now: float = 0.0
var _last_danger: float = 99.0
var _threats: Dictionary = {}
var _was_in: bool = false
var _still_s: float = 0.0         # since somebody last crossed the sphere
var _lost_s: float = 0.0
var _level_s: float = 9.0
var _level_now: float = 0.0
var _behind_s: float = 0.0        # the one he looks at is suddenly behind him

func reset() -> void:
	fpp = false
	focus = 0
	danger = 0
	marks.clear()
	steep = false
	slack = 0.0
	changes = 0
	urgent = false
	_since = 9.0
	_inside.clear()
	_asked_s = 0.0
	_grab_s = 0.0
	_calm_left = 0.0
	_calm_now = 0.0
	_last_danger = 99.0
	_was_in = false
	_still_s = 0.0
	_lost_s = 0.0
	_level_s = 9.0
	_level_now = 0.0
	_behind_s = 0.0

static func bearing(look: Vector3, to: Vector3) -> float:
	var a := Vector2(look.x, look.z)
	var b := Vector2(to.x, to.z)
	return 0.0 if a.length_squared() < 0.0001 or b.length_squared() < 0.0001 else a.angle_to(b)

# foes: [{id, at, vel, blow (he is winding up or striking), down, hidden (third person: outside the picture)}], look = where the view looks,
# locked = id of the locked rival or 0.
func step(dt: float, me: Vector3, look: Vector3, foes: Array, locked: int, hold: Hold, allowed: bool = true) -> bool:
	_since += dt
	_last_danger += dt
	marks.clear()
	_threats.clear()
	var there: Dictionary = {} # id: metres
	var close: int = 0
	for f: Dictionary in foes:
		if not f["down"]:
			there[f["id"]] = ((f["at"] as Vector3) - me).length()
			if close == 0 or there[f["id"]] < there[close]:
				close = f["id"]
	var close_m: float = there.get(close, INF)
	# Whom first person looks at, or would look at: the locked rival while he is near, else the nearest.
	var eye: int = locked if there.get(locked, INF) <= way_out() else close
	var eyes: Vector3 = look if fpp or close == 0 else _place(foes, eye) - me
	for f: Dictionary in foes:
		var id: int = f["id"]
		if f["down"]:
			continue
		var to: Vector3 = (f["at"] as Vector3) - me
		var far: float = there[id]
		_inside[id] = float(_inside.get(id, 0.0)) + dt if far <= enter_m else 0.0
		var towards: float = -(f["vel"] as Vector3).dot(to / maxf(far, 0.01))
		if far - towards * gone_soon_s > way_out() or far > steep_far_m and _height(f, me) > steep_in_deg: # he is only flying through, or over his head
			_inside[id] = 0.0
		var hot: bool = (f["blow"] and far <= danger_m) or (towards > rush_speed and (far - 1.2) / towards < rush_s)
		var unseen: bool = absf(bearing(eyes, to)) > deg_to_rad(blind_deg)
		if hot and unseen:
			_threats[id] = far
		if (unseen if fpp else f.get("hidden", false)) and (far <= mark_m or hot):
			marks.append({"id": id, "angle": bearing(look, to), "near": clampf(1.0 - (far - 2.0) / (mark_m - 2.0), 0.0, 1.0), "hot": hot})
	for id: int in _inside.keys():
		if not there.has(id):
			_inside.erase(id)

	# Somebody unseen strikes. In first person that is everybody but the one he looks at; the marks need the same rule in third person.
	var worst: int = 0
	_behind_s = _behind_s + dt if fpp and _threats.has(focus) and absf(bearing(look, _place(foes, focus) - me)) > deg_to_rad(80.0) else 0.0
	_lost_s = _lost_s + dt if fpp and _since > 0.4 and _hidden(foes, focus) else 0.0
	for id: int in _threats:
		if (not fpp or id != focus or _behind_s > 0.15) and (worst == 0 or _threats[id] < _threats[worst]):
			worst = id
	if worst == 0 and _lost_s > lost_wait_s: # over his head or round him so fast that the eyes cannot follow
		worst = focus
	if worst != 0:
		if danger == 0:
			_calm_now = calm_s if _last_danger > calm_most_s * 2.0 else minf(calm_most_s, maxf(calm_s, _calm_now * 2.0))
		danger = worst
		_last_danger = 0.0
		_calm_left = _calm_now
	else:
		_calm_left = maxf(0.0, _calm_left - dt)
		if _calm_left <= 0.0:
			danger = 0

	var near_now: bool = close_m <= enter_m
	_still_s = 0.0 if near_now != _was_in else _still_s + dt
	_was_in = near_now
	if _since > again_s and _still_s > again_s: # as long as he keeps dancing over the edge, the way out stays long
		slack = maxf(0.0, slack - dt * 0.8)

	for f: Dictionary in foes:
		if f["id"] == (focus if fpp and there.has(focus) else eye):
			var high: float = _height(f, me)
			var far_now: float = there.get(f["id"], 0.0)
			steep = far_now > (steep_far_m if not steep else steep_far_m * 0.8) and high > (steep_in_deg if steep else steep_out_deg) or far_now > 1.5 and high > steep_top_deg
	if close == 0:
		steep = false
	if steep and _level_s > 0.0: # thrown up again and again: longer outside
		_level_now = level_wait_s if _level_s > 5.0 else minf(level_most_s, _level_now * 2.0)
	_level_s = 0.0 if steep else _level_s + dt
	var want: bool = fpp
	if not allowed or close == 0:
		want = false
		why = "nobody" if allowed else "not allowed"
	elif danger != 0:
		want = false
		why = "blind spot"
	elif fpp and steep:
		want = false
		why = "over his head"
	elif fpp:
		want = close_m <= way_out()
		why = "inside" if want else "he left"
	elif _level_s < _level_now:
		why = "just over his head"
	else:
		for id: int in _inside:
			var quick: bool = _speed(foes, id) > brush_speed
			if _inside[id] > (brush_s if quick else 0.0):
				want = true
				why = "he came in"
	var now: bool = want != fpp
	if now:
		_asked_s += dt
		_grab_s = _grab_s + dt if hold == Hold.GRAB else 0.0
		urgent = danger != 0
		if hold == Hold.GRAB and _grab_s < grab_wait_s:
			now = false
		elif not urgent and not (fpp and steep) and allowed and close != 0 and _since < (hold_in_s if fpp else hold_out_s):
			now = false
		elif hold == Hold.PARRY and _asked_s < parry_wait_s:
			now = false
		elif not urgent and hold == Hold.SWING and _asked_s < swing_wait_s:
			now = false
		elif want and _asked_s < whirl_wait_s and _round(foes, eye, me) > whirl_speed:
			now = false
	else:
		_asked_s = 0.0
		_grab_s = 0.0
	if now:
		if want and _since < again_s:
			slack = minf(slack_most_m, slack + slack_step_m)
		fpp = want
		changes += 1
		_since = 0.0
		_asked_s = 0.0
	if fpp and not there.has(focus) or fpp and now or fpp and eye != 0 and there.get(focus, INF) > way_out():
		focus = eye
	elif not fpp:
		focus = eye
	return now

func set_size(metres: float) -> void:
	enter_m = clampf(metres, 1.5, 8.0)
	leave_m = enter_m + 1.5

func way_out() -> float:
	return leave_m + slack

func waiting() -> bool:
	return _asked_s > 0.0

# How far above or below the player somebody will be in a moment, degrees; downwards counts more, the eyes cannot look so far down.
func _height(f: Dictionary, me: Vector3) -> float:
	var to: Vector3 = (f["at"] as Vector3) - me + ((f["vel"] as Vector3) - (f.get("mine", Vector3.ZERO) as Vector3)) * steep_s
	var deg: float = rad_to_deg(atan2(absf(to.y), Vector2(to.x, to.z).length()))
	return deg if to.y > 0.0 else deg * 1.25

func _place(foes: Array, id: int) -> Vector3:
	for f: Dictionary in foes:
		if f["id"] == id:
			return f["at"]
	return Vector3.ZERO

func _hidden(foes: Array, id: int) -> bool:
	for f: Dictionary in foes:
		if f["id"] == id:
			return f.get("hidden", false)
	return false

func _speed(foes: Array, id: int) -> float:
	for f: Dictionary in foes:
		if f["id"] == id:
			return (f["vel"] as Vector3).length()
	return 0.0

# How fast somebody goes round the player, radians a second.
func _round(foes: Array, id: int, me: Vector3) -> float:
	for f: Dictionary in foes:
		if f["id"] == id:
			var to := Vector2((f["at"] as Vector3).x - me.x, (f["at"] as Vector3).z - me.z)
			var v := Vector2((f["vel"] as Vector3).x - (f.get("mine", Vector3.ZERO) as Vector3).x, (f["vel"] as Vector3).z - (f.get("mine", Vector3.ZERO) as Vector3).z)
			return absf(to.cross(v)) / maxf(0.2, to.length_squared())
	return 0.0
