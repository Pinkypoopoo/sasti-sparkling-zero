extends RefCounted

# Third person with more than one rival: the lens goes where the player and all who matter stand in one picture, beside each other and not
# behind each other, with as little turning as possible. The fitting itself is the game's own (fight_camera.gd).
const FightCamera := preload("res://fight_camera.gd")
const LOW: float = -0.98
const HIGH: float = 1.05

var yaw: float = 0.0
var pitch: float = 0.0
var off := Vector3.ZERO           # of the lens from the player, in the axes of its own view
var goal_yaw: float = 0.0
var pitch_deg: float = -13.0
var far_m: float = 8.5
var near_m: float = 3.0
var quick: float = 9.0
var _yaw_v: float = 0.0
var _off_v := Vector3.ZERO
var _look_s: float = 0.0
var live: bool = false

func start(from_yaw: float) -> void:
	yaw = from_yaw
	_yaw_v = 0.0
	live = false
	_look_s = 0.0

static func _spring(x: float, v: float, goal: float, k: float, dt: float) -> Vector2:
	var fade: float = exp(-k * dt)
	var gone: float = x - goal
	var c: float = (v + k * gone) * dt
	return Vector2(goal + (gone + c) * fade, (v - k * c) * fade)

func _numbers(v: Dictionary) -> Dictionary:
	return {"wide": 0.80, "top": 0.78, "low": 0.90, "near": near_m, "far": far_m, "fov": v["fov"], "aspect": v["aspect"]}

func _fit(at_yaw: float, me: Vector3, bodies: Array, n: Dictionary) -> Vector3:
	var view: Basis = Basis(Vector3.UP, at_yaw) * Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
	var at: Vector3 = FightCamera.fit(view, bodies, n["fov"], n["aspect"], n)
	return Vector3(at.x - me.dot(view.x), at.y - me.dot(view.y), -(at.z - me.dot(-view.z)))

# The best side: little turning, near, nobody before anybody else, no wall between.
func _choose(me: Vector3, others: Array[Vector3], bodies: Array, n: Dictionary, space: PhysicsDirectSpaceState3D, skip: Array[RID]) -> float:
	var best: float = goal_yaw
	var least: float = INF
	for i in range(-12, 13):
		var a: float = yaw + deg_to_rad(float(i) * 15.0)
		var o: Vector3 = _fit(a, me, bodies, n)
		var view: Basis = Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
		var lens: Vector3 = me + view * o
		var cost: float = absf(float(i)) * 0.085 + o.z * 0.09
		var wide: float = tan(deg_to_rad(float(n["fov"])) * 0.5) * float(n["aspect"])
		var ok: bool = true
		var seen: Array[Vector2] = []
		for p: Vector3 in [me] + others:
			var s: Vector3 = view.inverse() * (p - lens)
			ok = ok and s.z < -0.8 and absf(s.x) < -s.z * wide * 0.95
			seen.append(Vector2(s.x / maxf(0.3, -s.z), 0.55 / maxf(0.3, -s.z)))
		for k in range(seen.size()):
			for m in range(k):
				cost += 1.2 * clampf(1.0 - absf(seen[k].x - seen[m].x) / (seen[k].y + seen[m].y), 0.0, 1.0)
		if not ok:
			cost += 4.0
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(me + Vector3.UP * 0.5, lens)
			q.exclude = skip
			var h: Dictionary = space.intersect_ray(q)
			if not h.is_empty() and h["collider"] is StaticBody3D:
				cost += 2.5 * (1.0 - (h["position"] as Vector3).distance_to(q.from) / maxf(0.1, q.from.distance_to(lens)))
		if absf(wrapf(a - goal_yaw, -PI, PI)) < 0.14 and live:
			cost -= 0.35 # it does not change its mind for a trifle
		if cost < least:
			least = cost
			best = a
	return best

func step(dt: float, me: Vector3, others: Array[Vector3], v: Dictionary, space: PhysicsDirectSpaceState3D, skip: Array[RID]) -> void:
	var n: Dictionary = _numbers(v)
	var bodies: Array = [[me, LOW, HIGH]]
	for p in others:
		bodies.append([p, LOW, HIGH])
	_look_s -= dt
	if _look_s <= 0.0:
		_look_s = 0.25
		goal_yaw = _choose(me, others, bodies, n, space, skip)
	var up: float = 0.0
	for p in others:
		up = maxf(up, absf(p.y - me.y))
	pitch_deg = lerpf(pitch_deg, lerpf(-13.0, 4.0, smoothstep(1.5, 6.0, up)), 1.0 - exp(-8.0 * dt)) # one high above the other: straight at them
	pitch = deg_to_rad(pitch_deg)
	if not live:
		live = true
		yaw = goal_yaw
		off = _fit(yaw, me, bodies, n)
		_off_v = Vector3.ZERO
		_yaw_v = 0.0
		return
	var s: Vector2 = _spring(0.0, _yaw_v, wrapf(goal_yaw - yaw, -PI, PI), quick * 0.7, dt)
	yaw = wrapf(yaw + s.x, -PI, PI)
	_yaw_v = s.y
	var want: Vector3 = _fit(yaw, me, bodies, n)
	for k in range(3):
		var o: Vector2 = _spring(off[k], _off_v[k], want[k], quick, dt)
		off[k] = o.x
		_off_v[k] = o.y
