extends RefCounted

# The way of the lens between the two views. Both views are always worked out, also the one that is not shown, and `w` (0 = third, 1 = first
# person) is how far it has gone. `w` runs through four soft followers, so it never jumps, never kinks and can turn round at any moment.
# Places are relative to the player: his running never makes the lens lag.
const STEP: float = 1.0 / 240.0

class Soft extends RefCounted: # four followers in a row: a start and an end without a jerk, and always between the old and the new value
	var a: float = 0.0
	var b: float = 0.0
	var c: float = 0.0
	var out: float = 0.0
	var pace: float = 30.0
	func to(goal: float, quick: float, dt: float) -> float:
		var left: float = dt
		while left > 0.00001:
			var h: float = minf(STEP, left)
			left -= h
			pace += (quick - pace) * (1.0 - exp(-40.0 * h)) # also the tempo changes softly
			var k: float = 1.0 - exp(-pace * h)
			a += (goal - a) * k
			b += (a - b) * k
			c += (b - c) * k
			out += (c - out) * k
		if absf(goal - out) < 0.0015 and absf(goal - a) < 0.0015:
			set_to(goal)
		return out
	func set_to(v: float) -> void:
		a = v
		b = v
		c = v
		out = v

# Third person as the glide sees it. On the way in it is let go: it drifts out where it was heading, whatever the game's camera does behind his
# back. On the way out it is the real one, and if that jumps (its own cut round a wall) the jump is melted away.
class Calm extends RefCounted:
	var v: Array[float] = []       # yaw, pitch, right, up, back, fov
	var speed: Array[float] = []
	var off: Array[float] = []
	var off_v: Array[float] = []
	var last: Array[float] = []
	var last_v: Array[float] = []
	var held: bool = false
	const FASTEST: Array[float] = [18.0, 8.0, 30.0, 30.0, 30.0, 200.0]
	const JUMP: Array[float] = [0.09, 0.09, 0.20, 0.20, 0.25, 3.0] # more than this from one picture to the next is a cut of the game's camera
	func see(now: Array[float], let_go: bool, visible: bool, dt: float) -> Array[float]:
		if v.is_empty() or not visible:
			if v.is_empty() or last.is_empty():
				speed.assign([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
			else:
				for i in range(6):
					var there: float = _gap(i, now[i], last[i]) / dt
					speed[i] = clampf(there, -FASTEST[i], FASTEST[i]) if absf(there - last_v[i]) * dt <= JUMP[i] else 0.0 # a jump is no speed
			v.assign(now)
			off.assign([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
			off_v.assign(off)
			last.assign(now)
			last_v.assign(speed)
			held = false
			return v
		if let_go:
			var fade: float = exp(-dt / 0.10)
			for i in range(6):
				v[i] += speed[i] * dt
				if i == 0: # round him it brakes as hard as it may, or it swings on past the rival
					speed[0] = move_toward(speed[0], 0.0, 0.7 * _hard() * dt)
				else:
					speed[i] *= fade
				var pace_there: float = _gap(i, now[i], last[i]) / dt
				last_v[i] = pace_there if absf(pace_there - last_v[i]) * dt < 0.2 else last_v[i]
			held = true
		else:
			_swing_round(now[0], dt)
			for i in range(1, 6):
				var pace_now: float = _gap(i, now[i], last[i]) / dt
				var cut: bool = absf(pace_now - last_v[i]) * dt > JUMP[i]
				if cut:
					pace_now = last_v[i]
				if held or cut:
					off[i] = _gap(i, v[i], now[i] - pace_now * dt)
					off_v[i] = speed[i] - pace_now
				last_v[i] = pace_now
				var k: float = 10.0
				var fade: float = exp(-k * dt)
				var c: float = (off_v[i] + k * off[i]) * dt
				off_v[i] = (off_v[i] - k * c) * fade
				off[i] = (off[i] + c) * fade
				var shown: float = now[i] + off[i]
				speed[i] = _gap(i, shown, v[i]) / dt
				v[i] = shown
			held = false
		last.assign(now)
		return v
	# Round the player the lens hangs on a long arm: a turn that starts too hard throws it metres in one picture. So its speed only grows and
	# shrinks as fast as `HARD_M` allows, and it brakes in time.
	const HARD_M: float = 0.14 # metres one step at 60 pictures a second may differ from the step before
	const ROUND_MOST: float = 8.0 # radians a second
	func _swing_round(goal: float, dt: float) -> void:
		var pace_now: float = _gap(0, goal, last[0]) / dt
		var left: float = _gap(0, goal, v[0])
		var hard: float = _hard()
		var want: float = clampf(pace_now, -ROUND_MOST, ROUND_MOST) + signf(left) * minf(10.0 * absf(left), 0.8 * sqrt(2.0 * hard * absf(left)))
		speed[0] = move_toward(speed[0], clampf(want, -ROUND_MOST, ROUND_MOST), hard * dt)
		v[0] = wrapf(v[0] + speed[0] * dt, -PI, PI)
		off[0] = _gap(0, v[0], goal)
		last_v[0] = pace_now
	func _hard() -> float: # radians a second, a second
		return HARD_M * 3600.0 / clampf(Vector3(v[2], v[3], v[4]).length(), 2.5, 12.0)
	func melting() -> bool:
		if off.is_empty() or not held and absf(off[0]) < 0.002 and absf(off[1]) < 0.002 and Vector3(off[2], off[3], off[4]).length() < 0.004 and absf(off[5]) < 0.05:
			return false
		return true
	static func _gap(i: int, a: float, b: float) -> float:
		return wrapf(a - b, -PI, PI) if i == 0 else a - b

var glide := Soft.new()
var w: float = 0.0
var pos := Vector3.ZERO           # of the lens, from the middle of the player
var yaw: float = 0.0
var pitch: float = 0.0
var fov: float = 54.0
var bow_side_m: float = 0.42      # the way in goes past the shoulder, not through the back of the head
var bow_back_m: float = 0.50
var bow_early: float = 0.75       # 1 = most of the way is done early and the arrival is slow, 0 = even
var _turn: float = 0.0            # yaw from the third to the first person, never taking the other way round in the middle
var _side: float = 1.0
var _moving: bool = false

static func forward(at_yaw: float) -> Vector3:
	return Vector3(-sin(at_yaw), 0.0, -cos(at_yaw))

# third / first: {pos, yaw, pitch, fov}. quick = tempo of the followers, 1/s: about 7.5 / quick seconds for the whole way.
func step(dt: float, inside: bool, quick: float, third: Dictionary, first: Dictionary) -> void:
	var raw: float = wrapf(float(first["yaw"]) - float(third["yaw"]), -PI, PI)
	w = glide.to(1.0 if inside else 0.0, quick, dt)
	var away: Vector3 = forward(first["yaw"])
	var right := Vector3(-away.z, 0.0, away.x)
	if not _moving:
		_turn = raw
		var s: float = ((third["pos"] as Vector3) - (first["pos"] as Vector3)).dot(right)
		_side = _side if absf(s) < 0.05 else signf(s)
	else:
		_turn += wrapf(raw - _turn, -PI, PI)
	_moving = w > 0.0 and w < 1.0
	var a: Vector3 = third["pos"]
	var c: Vector3 = first["pos"]
	var b: Vector3 = a.lerp(c, 0.5 + 0.5 * bow_early) + right * _side * bow_side_m - away * bow_back_m + Vector3.UP * 0.06
	pos = a.lerp(b, w).lerp(b.lerp(c, w), w)
	yaw = wrapf(float(third["yaw"]) + _turn * w, -PI, PI)
	pitch = lerpf(third["pitch"], first["pitch"], w)
	fov = lerpf(third["fov"], first["fov"], w)
