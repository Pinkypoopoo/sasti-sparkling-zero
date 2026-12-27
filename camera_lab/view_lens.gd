extends RefCounted

# The way of the lens between the two views. Both views are always worked out, also the one that is not shown, and `w` (0 = third, 1 = first
# person) is how far it has gone. `w` runs through three soft followers, so it never jumps, never kinks and can turn round at any moment.
# Places are relative to the player: his running never makes the lens lag.
const STEP: float = 1.0 / 240.0

class Soft extends RefCounted: # three followers in a row: a start and an end without a jerk, and always between the old and the new value
	var a: float = 0.0
	var b: float = 0.0
	var out: float = 0.0
	var pace: float = 24.0
	func to(goal: float, quick: float, dt: float) -> float:
		var left: float = dt
		while left > 0.00001:
			var h: float = minf(STEP, left)
			left -= h
			pace += (quick - pace) * (1.0 - exp(-40.0 * h)) # also the tempo changes softly
			var k: float = 1.0 - exp(-pace * h)
			a += (goal - a) * k
			b += (a - b) * k
			out += (b - out) * k
		if absf(goal - out) < 0.0015 and absf(goal - a) < 0.0015:
			set_to(goal)
		return out
	func set_to(v: float) -> void:
		a = v
		b = v
		out = v

var glide := Soft.new()
var w: float = 0.0
var pos := Vector3.ZERO           # of the lens, from the middle of the player
var yaw: float = 0.0
var pitch: float = 0.0
var fov: float = 54.0
var bow_side_m: float = 0.42      # the way in goes past the shoulder, not through the back of the head
var bow_back_m: float = 0.50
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
	var b: Vector3 = c + right * _side * bow_side_m - away * bow_back_m + Vector3.UP * 0.06
	pos = a.lerp(b, w).lerp(b.lerp(c, w), w)
	yaw = wrapf(float(third["yaw"]) + _turn * w, -PI, PI)
	pitch = lerpf(third["pitch"], first["pitch"], w)
	fov = lerpf(third["fov"], first["fov"], w)
