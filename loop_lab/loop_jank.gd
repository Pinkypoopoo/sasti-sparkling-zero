extends "res://loop_lab/loop_test.gd"

# Why does he look clunky? Plays each of his moves as the fight does and measures the pose that is really shown, every picture (the boss's own tools/jank.gd):
#   POP     a joint changes its speed by so many cm from one picture to the next. A blow does that once, where it lands; anywhere else it reads as a jerk
#   TORN    a hand or a sole is so many cm from where the drawing wants it (the limb is too short)
#   FLOOR   the blade is so many cm under the ground     SELF  the blade is so many cm inside his own trunk, legs or bell
#   STILL   pictures in which nothing of him moves       TURN  the fastest change of his turning, degrees per picture squared
#   godot --headless --path . --fixed-fps 60 -s res://loop_lab/loop_jank.gd -- [only=reap,walk] [line=1] [top=6]
const JOINTS: Array[String] = ["Hips", "Chest", "Head", "Hand_R", "Hand_L", "Elbow_R", "Elbow_L", "Knee_R", "Knee_L", "Foot_R", "Foot_L"]
const ALL: Array[String] = ["reap", "slam", "thrust", "swat", "whirl", "parried", "kneel", "hurl", "inspect", "run_through", "fling", "fall", "walk", "circle", "chain", "fight"]
var _rows: Array[Dictionary] = []
var _last := Last.new()

class Last extends Node: # speaks after everybody has moved, so what is measured is what is drawn
	signal now
	func _process(_delta: float) -> void:
		now.emit()

func _main() -> void:
	_last.process_priority = 1000
	root.add_child(_last)
	while not lab.ready_now:
		await process_frame
	await _till(func() -> bool: return lab.part == "fight", 2.0)
	lab.keeper._rng.seed = int(opt["seed"])
	lab.rules["boss_damage"] = 0.0001
	var sum: Dictionary = {}
	for m in (str(opt["only"]).split(",") if opt.has("only") else PackedStringArray(ALL)):
		_rows.clear()
		await _go(m)
		sum[m] = _tell(m)
	print("== ALL  pops %d   worst %s" % [sum.values().reduce(func(a: int, r: Array) -> int: return a + int(r[0]), 0), str(sum.keys().map(func(k: String) -> String: return "%s %.0f" % [k, sum[k][1]]))])
	quit()

func _ready_him(far: float) -> void:
	var k: Node = lab.keeper
	k.on = true
	k.held = -1
	k.fooled = -1
	k.stop_move()
	k.pause_s = 99.0
	k.place(Vector3(0, 0, 3), PI)
	lab.player.revive(k.pos + k.ahead() * far + Vector3.UP * 0.9)
	for _i in range(50):
		await physics_frame
		k.pause_s = 99.0

func _log(pictures: int) -> void:
	var k: Node = lab.keeper
	for _i in range(pictures):
		await _last.now
		var r: Dictionary = {"move": k.move, "t": k.t, "yaw": k.yaw, "stop": lab.player.hitstop_timer > 0.0, "tip": k.body.blade_at(1.0), "guard": k.body.blade_at(0.0)}
		for n in JOINTS:
			r[n] = k.body.bone_at(n).origin
		var m: Dictionary = k.spec()
		r["hit"] = m.has("hit") and k.t > float(m["hit"][0]) - 0.10 and k.t < float(m["hit"][1]) + 0.12 or k.move == "parried" and k.t < 0.12
		var torn: float = 0.0
		for i in range(2): # a heel may come up; the toes may not
			torn = maxf(torn, k.body.torn[i])
		r["foot"] = torn
		var place: Transform3D = k.body.global_transform
		r["hand"] = (place * k.body.dir(k.body.of("hr"))).distance_to(r["Hand_R"])
		if float(k.body.of("two")) < 0.05:
			r["hand"] = maxf(r["hand"], (place * k.body.dir(k.body.of("hl"))).distance_to(r["Hand_L"]))
		_rows.append(r)

func _go(m: String) -> void:
	var k: Node = lab.keeper
	var p: CharacterBody3D = lab.player
	match m:
		"walk", "circle":
			await _ready_him(9.0)
			p.global_position = k.pos + k.ahead() * (9.0 if m == "walk" else 3.0) + Vector3.UP * 0.9
			for i in range(200):
				if m == "circle":
					p.global_position = k.pos + Vector3(sin(i * 0.03), 0, cos(i * 0.03)) * 3.4 + Vector3.UP * 0.9
				p.velocity = Vector3.ZERO
				k.pause_s = 99.0
				await _log(1)
		"chain":
			await _ready_him(3.4)
			for a: String in ["reap", "thrust", "slam"]:
				k.begin(a)
				k.struck = true
				k.chain = false
				var rest: float = float(k.spec()["rest"])
				while k.t < rest:
					await _log(1)
			await _log(70)
		"fight":
			await _ready_him(6.0)
			k.pause_s = 0.2
			for _i in range(60 * 25):
				if lab.part == "fight":
					_play()
				p.hp = p.max_hp
				k.hp = k.hp_max
				k._write_health()
				await _log(1)
			_let_go()
		_:
			await _ready_him(3.4)
			if m in ["run_through", "fling", "fall"]:
				k.on = false
			if m == "fling": # it follows the picture in which you wake
				k.begin("show")
				await _log(60)
				_rows.clear()
			k.begin(m)
			k.struck = true
			k.chain = false
			await _log(roundi(minf(float(k.spec()["end"]), 3.6) * 60.0) + 40)
	k.stop_move()

func _seg(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> float:
	var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(a, b, c, d)
	return near[0].distance_to(near[1])

func _tell(m: String) -> Array:
	print("== ", m)
	var pops: Array = []
	var worst: Dictionary = {"hand": [0.0, 0.0], "foot": [0.0, 0.0], "floor": [0.0, 0.0], "self": [0.0, 0.0], "turn": [0.0, 0.0]}
	var still: int = 0
	var fastest: float = 0.0
	for i in range(2, _rows.size()):
		var r: Dictionary = _rows[i]
		var a: Dictionary = _rows[i - 1]
		var b: Dictionary = _rows[i - 2]
		var tag: String = "%s %.2f" % [r["move"], r["t"]]
		var moved: float = 0.0
		var top: Array = [0.0, ""]
		for n in JOINTS + (["tip"] as Array[String]):
			moved = maxf(moved, (r[n] as Vector3).distance_to(a[n]))
			var jerk: float = ((r[n] as Vector3) - (a[n] as Vector3) * 2.0 + (b[n] as Vector3)).length() * 100.0 * (0.35 if n == "tip" else 1.0) # the tip is three metres out
			if jerk > float(top[0]):
				top = [jerk, n]
		fastest = maxf(fastest, (r["tip"] as Vector3).distance_to(a["tip"]) * 60.0)
		var frozen: bool = bool(r["stop"]) or bool(a["stop"]) or bool(b["stop"])
		if float(top[0]) > (30.0 if bool(r["hit"]) else 7.0) and not frozen:
			pops.append([top[0], i, top[1], tag])
		if moved < 0.0015 and not frozen:
			still += 1
		var turn: float = absf(rad_to_deg(angle_difference(b["yaw"], a["yaw"]) - angle_difference(a["yaw"], r["yaw"])))
		var trunk: float = minf(_seg(r["guard"], r["tip"], r["Hips"], r["Chest"]) - 0.20, _seg(r["guard"], r["tip"], r["Head"], (r["Head"] as Vector3) + Vector3.UP * 0.5) - 0.24)
		for s in ["R", "L"]:
			trunk = minf(trunk, minf(_seg(r["guard"], r["tip"], r["Hips"], r["Knee_" + s]), _seg(r["guard"], r["tip"], r["Knee_" + s], r["Foot_" + s])) - 0.10)
		var low: float = minf((r["tip"] as Vector3).y, (r["guard"] as Vector3).y)
		for pair: Array in [["hand", float(r["hand"])], ["foot", float(r["foot"])], ["floor", -low], ["self", -trunk], ["turn", turn / 100.0]]:
			if float(pair[1]) * 100.0 > float(worst[pair[0]][0]):
				worst[pair[0]] = [float(pair[1]) * 100.0, r["t"]]
		if opt.has("line"):
			print("  %3d %-10s %.2f | jerk %4.0f %-7s | tip %5.1f m/s  y %.2f | foot %.0f hand %.0f self %.0f" % [i, r["move"], r["t"], top[0], top[1], (r["tip"] as Vector3).distance_to(a["tip"]) * 60.0, (r["tip"] as Vector3).y, float(r["foot"]) * 100.0, float(r["hand"]) * 100.0, -trunk * 100.0])
	pops.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for p in pops.slice(0, int(opt.get("top", "4"))):
		print("  POP %3.0f cm  picture %d  %s  at %s" % [p[0], p[1], p[2], p[3]])
	print("  POPS %d of %d   TORN hand %.0f @%.2f  sole %.0f @%.2f   FLOOR %.0f @%.2f   SELF %.0f @%.2f   TURN %.1f @%.2f   STILL %d   tip up to %.0f m/s" % [pops.size(), _rows.size(), worst["hand"][0], worst["hand"][1], worst["foot"][0], worst["foot"][1], worst["floor"][0], worst["floor"][1], worst["self"][0], worst["self"][1], worst["turn"][0], worst["turn"][1], still, fastest])
	return [pops.size(), pops[0][0] if not pops.is_empty() else 0.0]
