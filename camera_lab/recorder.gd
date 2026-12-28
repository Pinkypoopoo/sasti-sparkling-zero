extends RefCounted

# Writes down what the lens does, picture by picture, and says how smooth it was. Everything is measured relative to the player, so his own
# running does not count as camera movement. The same ruler for the game's old switch and for the new one.
var player: CharacterBody3D = null
var dt: float = 1.0 / 60.0
var rows: Array[Dictionary] = []

func snap(focus: Node3D, more: Dictionary = {}) -> void:
	var cam: Camera3D = player.camera
	var lens: Transform3D = drawn(cam)
	var me: Vector3 = player.get_global_transform_interpolated().origin
	var row: Dictionary = {"at": lens.origin - me, "q": lens.basis.get_rotation_quaternion(), "fov": cam.fov, "fpp": player.fpp_view_active, "me": me, "lens": lens.origin,
		"dist": -1.0, "seen": true, "off": 0.0}
	if focus != null:
		var him: Vector3 = focus.get_global_transform_interpolated().origin
		row["dist"] = Vector2(him.x - me.x, him.z - me.z).length()
		row["off"] = off_axis(lens, him + Vector3.UP * 0.45)
		row["seen"] = in_picture(lens, cam.fov, him + Vector3.UP * 0.45)
	row.merge(more, true)
	rows.append(row)

# Where the lens is in the picture that is about to be drawn: the body smoothed between two steps, the camera on it as it was just set. (Asked for
# the camera itself the engine still answers with the last picture.)
func drawn(cam: Camera3D) -> Transform3D:
	return player.get_global_transform_interpolated() * player.global_transform.affine_inverse() * cam.global_transform

func off_axis(lens: Transform3D, at: Vector3) -> float:
	return rad_to_deg((-lens.basis.z).angle_to(at - lens.origin))

# The chest is inside the picture (16:9, whatever window the test runs in).
func in_picture(lens: Transform3D, fov: float, at: Vector3) -> bool:
	var p: Vector3 = lens.affine_inverse() * at
	if p.z > -0.05:
		return false
	var half: float = tan(deg_to_rad(fov) * 0.5)
	return absf(p.x) <= -p.z * half * 16.0 / 9.0 and absf(p.y) <= -p.z * half

func switches() -> int:
	var n: int = 0
	for i in range(1, rows.size()):
		n += 1 if rows[i]["fpp"] != rows[i - 1]["fpp"] else 0
	return n

# Worst single pictures between a and b. turn = degrees in one picture, jerk_* = how much one step differs from the step before it (a cut or a
# stutter shows here, a quick but even movement does not).
func worst(a: int = 1, b: int = -1) -> Dictionary:
	var end: int = rows.size() if b < 0 else mini(b, rows.size())
	var out: Dictionary = {"move": 0.0, "turn": 0.0, "fov": 0.0, "jerk_move": 0.0, "jerk_turn": 0.0, "jerk_fov": 0.0, "at": 0}
	var was_v := Vector3.ZERO
	var was_w := Vector3.ZERO
	var was_u := Vector3.ZERO
	var was_f: float = 0.0
	for i in range(maxi(1, a), end):
		var v: Vector3 = rows[i]["at"] - rows[i - 1]["at"]
		var dq: Quaternion = (rows[i]["q"] as Quaternion) * (rows[i - 1]["q"] as Quaternion).inverse()
		if dq.w < 0.0:
			dq = -dq
		var w: Vector3 = Vector3.ZERO if dq.get_angle() < 0.00001 else dq.get_axis() * rad_to_deg(dq.get_angle())
		var f: float = float(rows[i]["fov"]) - float(rows[i - 1]["fov"])
		out["move"] = maxf(out["move"], v.length())
		out["turn"] = maxf(out["turn"], w.length())
		out["fov"] = maxf(out["fov"], absf(f))
		# The game sets him down somewhere else in one picture: then the lens may go with him or stay where it was in the world, both are clean.
		var leap: Vector3 = (rows[i]["me"] as Vector3) - (rows[i - 1]["me"] as Vector3)
		var u: Vector3 = v + leap if leap.length() > 90.0 * dt else v
		if i > maxi(1, a):
			var jerk: float = minf((v - was_v).length(), (u - was_u).length())
			if jerk > float(out["jerk_move"]):
				out["at"] = i
			out["jerk_move"] = maxf(out["jerk_move"], jerk)
			out["jerk_turn"] = maxf(out["jerk_turn"], (w - was_w).length())
			out["jerk_fov"] = maxf(out["jerk_fov"], absf(f - was_f))
		was_v = v
		was_u = u
		was_w = w
		was_f = f
	return out

func lost(a: int = 0, b: int = -1) -> int:
	var n: int = 0
	for i in range(a, rows.size() if b < 0 else mini(b, rows.size())):
		n += 0 if rows[i]["seen"] else 1
	return n
