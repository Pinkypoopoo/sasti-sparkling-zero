extends SceneTree

# Many short fights in the real game, each with another seed, judged by the same ruler. No screen needed:
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --fixed-fps 60 -s res://camera_lab/many_runs.gd -- from=0 runs=40 new=1 [kind=blind] [rate=60] [say=1]
# new=0 judges the switch the game has today. camera_lab/all_runs.sh starts four at once and adds them up.
const LabScene := preload("res://camera_lab/lab_scene.gd")
const Recorder := preload("res://camera_lab/recorder.gd")
const KINDS: Array[String] = ["walk", "rush", "edge", "pass", "fight", "blind", "duo", "grab", "wall", "up", "stick", "turnback"]

class Last extends Node:
	signal done
	func _init() -> void:
		process_priority = 100000
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(_d: float) -> void:
		done.emit()
var last := Last.new()
var opt: Dictionary = {"new": "1", "from": "0", "runs": "12", "kind": "", "rate": "60", "say": "0", "tier": "4"}
var lab := LabScene.new()
var rng := RandomNumberGenerator.new()
var player: CharacterBody3D = null
var combat: Node = null
var rec: Recorder = null
var fresh: bool = true
var dt: float = 1.0 / 60.0
var plan: Array[Dictionary] = []     # one for each rival: {at(t) -> Vector3} moved by hand, empty = his own mind
var t: float = 0.0
var faults: Array[String] = []
var notes: Dictionary = {}
var totals: Dictionary = {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	fresh = opt["new"] == "1"
	dt = 1.0 / float(opt["rate"])
	lab.build(self, fresh)
	_main.call_deferred()

func _main() -> void:
	await lab.ready_up(self, int(opt["tier"]), 2)
	player = lab.player
	combat = lab.combat
	physics_frame.connect(_puppets)
	root.add_child(last)
	var bad: int = 0
	for i in range(int(opt["from"]), int(opt["from"]) + int(opt["runs"])):
		var kind: String = opt["kind"] if opt["kind"] != "" else KINDS[i % KINDS.size()]
		faults.clear()
		notes.clear()
		var clock: int = Time.get_ticks_msec()
		await _one(kind, i)
		notes["clock_ms"] = Time.get_ticks_msec() - clock
		print("RUN %d %s %s %s" % [i, kind, "ok" if faults.is_empty() else "FAULT " + "; ".join(faults), JSON.stringify(notes)])
		bad += 0 if faults.is_empty() else 1
	print("RUNS_END %d faults %d" % [int(opt["runs"]), bad])
	quit()

func _puppets() -> void:
	for i in range(mini(plan.size(), lab.foes.size())):
		if plan[i].has("way"):
			var to: Vector3 = (plan[i]["way"] as Callable).call(t)
			lab.foes[i].global_position = to
			combat.target_stats[lab.foes[i]]["vel"] = Vector3.ZERO

func _place(at: Vector3, foe_at: Array[Vector3], locked: bool) -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)
	plan.clear()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.thinkers.clear()
	if (lab.foes.size() > 1) != (foe_at.size() > 1):
		lab.second(foe_at.size() > 1)
	combat.reset_duel()
	player.revive(at)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	for i in range(foe_at.size()):
		lab.foes[i].global_position = foe_at[i]
		lab.foes[i].reset_physics_interpolation()
		var s: Dictionary = combat.target_stats[lab.foes[i]]
		s["vel"] = Vector3.ZERO
		s["ai_state"] = combat.AIState.IDLE
		s["state_timer"] = 0.6
		s["hp"] = s["max_hp"]
	var to: Vector3 = foe_at[0] - at
	player.cam_rot_y = rad_to_deg(atan2(-to.x, -to.z))
	player.is_locked_on = locked
	player.lock_target = lab.foes[0] if locked else null
	if fresh:
		player.grab_holds = false
		player.view_afresh()
	else:
		player.view_hold_left = 0.0
		player.view_calm_left = 0.0
	for _i in range(int(1.2 / dt)):
		await process_frame

func _w() -> float:
	return player.path.w if fresh else player.fpp_blend

func _in() -> bool:
	return player.brain.fpp if fresh else player.fpp_view_active

func _ring(r: float, a: float) -> Vector3:
	return Vector3(sin(a) * r, 0.0, cos(a) * r)

func _hot() -> bool:
	return fresh and (player.brain.danger != 0 or player.brain.steep or player.brain.why == "just over his head")

var _solid := PhysicsPointQueryParameters3D.new()
func _in_stone() -> bool:
	_solid.position = rec.drawn(player.camera).origin
	for h in player.get_world_3d().direct_space_state.intersect_point(_solid, 4):
		if h["collider"] is StaticBody3D:
			return true
	return false

func _one(kind: String, no: int) -> void:
	rng.seed = 9000 + no
	seed(9000 + no)
	var home := Vector3(rng.randf_range(-6.0, 6.0), 1.0, rng.randf_range(-6.0, 6.0))
	var a0: float = rng.randf_range(-PI, PI)
	var locked: bool = rng.randf() < 0.6
	var length: float = 7.0
	var starts: Array[Vector3] = [home + _ring(8.0, a0)]
	if kind in ["blind", "duo"]:
		starts.append(home + _ring(9.0, a0 + PI))
		locked = true
	if kind == "wall":
		home = _ring(player.arena_radius() - rng.randf_range(1.2, 3.0), a0 + PI) + Vector3.UP
		starts = [home + _ring(7.0, a0 + rng.randf_range(-0.9, 0.9))]
	if kind in ["fight", "duo"]:
		locked = true
		length = 12.0
	await _place(home, starts, locked)
	if kind == "wall" and player.global_position.distance_to(home) > 1.0:
		home = player.global_position
	rec = Recorder.new()
	rec.player = player
	rec.dt = dt
	t = 0.0
	var v: float = rng.randf_range(2.0, 9.0)
	var near: float = rng.randf_range(1.3, 2.6)
	var spin: float = rng.randf_range(-0.8, 0.8)
	var turn: float = rng.randf_range(-2.6, 2.6) if not locked else spin
	var strike_at: float = rng.randf_range(2.2, 3.2)
	var back_a: float = a0 + PI + rng.randf_range(-1.3, 1.3)
	var back_r: float = rng.randf_range(2.6, 5.5)
	var grab := Vector2(rng.randf_range(1.0, 2.0), rng.randf_range(0.5, 1.5))
	match kind:
		"walk", "wall", "stick":
			var stay: float = rng.randf_range(0.6, 2.0)
			var need: float = (8.0 - near) / v
			plan = [{"way": func(s: float) -> Vector3:
				var r: float = maxf(near, 8.0 - v * s) if s < need + stay else minf(9.0, near + v * (s - need - stay))
				return home + _ring(r, a0 + turn * smoothstep(0.0, 2.0, s))}]
			if kind == "stick":
				plan = [{"way": func(s: float) -> Vector3: # he meets a player who runs
					var r: float = maxf(near, 8.0 - v * s)
					return Vector3(player.global_position.x, 1.0, player.global_position.z) + _ring(r, a0 + turn)}]
				Input.action_press(["move_forward", "move_left", "move_right"][rng.randi() % 3])
		"rush":
			var fast: float = rng.randf_range(18.0, 30.0)
			var wait: float = rng.randf_range(0.3, 1.0)
			var stay2: float = rng.randf_range(0.15, 2.0)
			plan = [{"way": func(s: float) -> Vector3:
				var r: float = clampf(8.0 - fast * maxf(0.0, s - wait), near, 8.0)
				var out_t: float = wait + (8.0 - near) / fast + stay2
				if s > out_t:
					r = minf(9.0, near + fast * (s - out_t))
				return home + _ring(r, a0 + turn * 0.5)}]
		"edge", "turnback":
			var mid: float = rng.randf_range(2.8, 5.6) if kind == "edge" else 3.6
			var amp: float = rng.randf_range(0.3, 2.0) if kind == "edge" else 2.0
			var hz: float = rng.randf_range(0.3, 2.5) if kind == "edge" else rng.randf_range(1.2, 2.0)
			length = 10.0
			plan = [{"way": func(s: float) -> Vector3:
				var r: float = lerpf(8.0, mid + amp * sin(TAU * hz * s), smoothstep(0.0, 1.0, s))
				return home + _ring(maxf(1.2, r), a0 + spin * s * 0.6)}]
		"pass":
			var fast3: float = rng.randf_range(16.0, 32.0)
			var miss: float = rng.randf_range(0.9, 3.2)
			plan = [{"way": func(s: float) -> Vector3:
				var way: Vector3 = _ring(1.0, a0)
				var side: Vector3 = way.cross(Vector3.UP)
				var x: float = 8.0 - fast3 * maxf(0.0, s - 0.6)
				return home + way * maxf(x, -12.0) + side * miss}]
		"up":
			plan = [{"way": func(s: float) -> Vector3:
				var r: float = maxf(near, 8.0 - v * s)
				var h: float = maxf(0.0, 9.0 * (s - 3.0) - 12.0 * (s - 3.0) * (s - 3.0)) if s > 3.0 else 0.0
				return home + _ring(r, a0) + Vector3.UP * h * 3.0}]
		"grab":
			plan = [{"way": func(s: float) -> Vector3:
				var r: float = maxf(near, 8.0 - 6.0 * s) if s < grab.x + 0.2 else minf(9.0, near + 8.0 * (s - grab.x - 0.2))
				return home + _ring(r, a0)}]
		"blind":
			plan = [{"way": func(s: float) -> Vector3: return home + _ring(maxf(near, 8.0 - 6.0 * s), a0)},
				{"way": func(s: float) -> Vector3: return home + _ring(maxf(back_r, 9.0 - 4.0 * s), back_a)}]
	if kind in ["fight", "duo"]:
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		if kind == "duo":
			combat.thinkers.assign([lab.foes[1]])
	var asked_in: float = -1.0
	var late_in: float = 0.0
	var act: float = 0.8
	var struck: bool = false
	var strike_t: float = -1.0
	var saved: float = -1.0
	var landed: float = -1.0
	var grab_switch: int = 0
	var stone: int = 0
	var was_in: bool = _in()
	var began: float = -1.0
	var slow: float = 0.0
	var hold_switch: int = 0
	var ways: Array[Vector2] = []
	var unseen_in: int = 0
	var frames_in: int = 0
	var was_frozen: bool = false
	var was_grab: bool = false
	var grabs: int = 0
	var gone_now: int = 0
	var gone_most: int = 0
	while t < length:
		await last.done # after everybody has moved: the picture as it is drawn
		t += dt
		if fresh and kind == "grab":
			player.grab_holds = t > grab.x and t < grab.x + grab.y
		if kind in ["fight", "duo"] and t > act:
			act = t + rng.randf_range(0.12, 0.7)
			_act(rng.randi() % 10)
		if kind == "blind" and t > strike_at and not struck:
			struck = true
			strike_t = t
			combat.thinkers.assign([lab.foes[1]])
			plan[1] = {}
			var s: Dictionary = combat.target_stats[lab.foes[1]]
			s["combo_left"] = 1
			combat.ai_mode = combat.AIMode.COMBO_ATTACKER
			combat._begin_telegraph(s, lab.foes[1])
			player.dash_evades()
		if kind == "blind" and struck and landed < 0.0:
			var b: Dictionary = combat.target_stats[lab.foes[1]]
			var seen_now: bool = rec.in_picture(rec.drawn(player.camera), player.camera.fov, lab.foes[1].global_position + Vector3.UP * 0.4)
			if saved < 0.0 and seen_now:
				saved = t
			elif not seen_now:
				saved = -1.0
			if int(b["ai_state"]) == combat.AIState.STRIKE_ACTIVE and bool(b["strike_hit_done"]) or int(b["ai_state"]) == combat.AIState.IDLE and t - strike_t > 0.1:
				landed = t
				combat.ai_mode = combat.AIMode.STATIC_BAG
		var who: Node3D = lab.foes[0]
		if fresh and player._foe(player.brain.focus) != null:
			who = player._foe(player.brain.focus)
		rec.snap(who, {"own": player.third["pos"] if fresh else Vector3.ZERO, "w": _w(), "in": _in(), "why": _why(who)})
		var now_in: bool = _in()
		if now_in != was_in:
			began = t
			if kind == "grab" and t > grab.x + dt * 2.0 and t < grab.x + grab.y - dt:
				grab_switch += 1
			if player.hitstop_timer > dt * 2.0 and was_frozen: # not when the hit lands in this very picture
				hold_switch += 1
			if fresh and was_grab and player.in_grab():
				grab_switch += 1
		if began >= 0.0 and (_w() >= 1.0 if now_in else _w() <= 0.0):
			slow = maxf(slow, t - began)
			began = -1.0
		was_in = now_in
		was_frozen = player.hitstop_timer > dt * 2.0
		grabs += 1 if fresh and player.in_grab() and not was_grab else 0
		was_grab = fresh and player.in_grab()
		if _w() >= 1.0:
			frames_in += 1
			unseen_in += 0 if rec.rows[-1]["seen"] else 1
		if _w() >= 1.0 or locked and _w() > 0.0: # third person without a lock is led by the finger: nobody has to be in it
			gone_now = 0 if rec.rows[-1]["seen"] else gone_now + 1
			gone_most = maxi(gone_most, gone_now)
		else:
			gone_now = 0
		var close: float = INF
		for f in lab.foes:
			close = minf(close, f.global_position.distance_to(player.global_position))
		if close <= (3.5 if fresh else player.fpp_enter_radius()) - 0.05 and not now_in and not _hot() and player.hitstop_timer <= 0.0 and not (fresh and (player.grab_holds or player.in_grab())):
			asked_in = t if asked_in < 0.0 else asked_in
			late_in = maxf(late_in, t - asked_in)
			if opt["say"] in ["late", "bad"] and t - asked_in > 0.6 and int(rec.rows.size()) % 8 == 0:
				print("   late %d w=%.2f stop %.2f hold %d since %.2f %s" % [rec.rows.size(), _w(), player.hitstop_timer, player._hold_now(), player.brain._since, rec.rows[-1]["why"]])
		else:
			asked_in = -1.0
		if _w() > 0.0 and _in_stone():
			stone += 1
		if kind == "stick":
			var flat := Vector2(player.velocity.x, player.velocity.z)
			ways.append(flat)
	for a in ["move_forward", "move_left", "move_right"]:
		Input.action_release(a)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	notes["grabs"] = grabs
	notes["gone_s"] = snappedf(gone_most * dt, 0.001)
	_judge(kind, late_in, slow, stone, grab_switch, hold_switch, unseen_in, frames_in, locked)
	if kind == "blind":
		notes["warned_s"] = snappedf(landed - saved, 0.001) if saved >= 0.0 else -1.0
		notes["blow_s"] = snappedf(landed - strike_t, 0.001)
		if saved < 0.0 or landed - saved < 0.1:
			faults.append("blind blow: seen %.2f s before it lands" % notes["warned_s"])
	if kind == "stick":
		_judge_stick(ways)

func _act(what: int) -> void:
	match what:
		0, 1, 2:
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		3:
			combat.trigger_heavy_attack()
		4:
			combat.set_pc_guard(true)
			create_timer(0.2).timeout.connect(func() -> void: combat.set_pc_guard(false))
		5:
			var way: Vector3 = lab.foes[0].global_position - player.global_position
			player.trigger_dash(way.normalized().rotated(Vector3.UP, [0.0, 0.0, PI, PI * 0.5][rng.randi() % 4]))
		6:
			Input.action_press("move_left")
			Input.action_release("move_right")
		7:
			Input.action_press("move_right")
			Input.action_release("move_left")
		9:
			combat.trigger_key_grab() # and once he has him: a throw
		8:
			Input.action_release("move_left")
			Input.action_release("move_right")

func _why(who: Node3D) -> String:
	if opt["say"] == "0" or not fresh:
		return ""
	var third: Dictionary = player.third
	var first: Dictionary = player.first
	var to: Vector3 = who.global_position - player.global_position
	return "%s %s up %.1f flat %.1f at %.0f d=%.1f third %s y%.0f p%.0f first %s y%.0f p%.0f mix %.2f pull %.2f danger %s wait %s state %d vel %.0f me_y %.1f" % [who.name.right(3), player.brain.why, to.y, Vector2(to.x, to.z).length(), rad_to_deg(atan2(-to.x, -to.z)), who.global_position.distance_to(player.global_position), (third["pos"] as Vector3).snapped(Vector3.ONE * 0.01), rad_to_deg(third["yaw"]), rad_to_deg(third["pitch"]),
		(first["pos"] as Vector3).snapped(Vector3.ONE * 0.01), rad_to_deg(first["yaw"]), rad_to_deg(first["pitch"]), player._mix.out, player._pull, player.brain.danger != 0, player.brain.waiting(), player.state, player.velocity.length(), player.global_position.y]

func _judge(kind: String, late_in: float, slow: float, stone: int, grab_switch: int, hold_switch: int, unseen_in: int, frames_in: int, locked: bool) -> void:
	# The pictures in which the lens is on its way, and one more on either side. What the game's own third person does alone is not judged here.
	# More than 90 pictures a second: every second or third one, so that a step always means about 1/60 s and the kick of a blow, which belongs in
	# one picture, is not blown up by the rate.
	var all: Array[Dictionary] = rec.rows
	var every: int = maxi(1, roundi(float(opt["rate"]) / 72.0))
	if every > 1:
		rec.rows = []
		for i in range(0, all.size(), every):
			rec.rows.append(all[i])
	rec.dt = dt * every
	var k: float = 60.0 / float(opt["rate"]) * every
	var jm: float = 0.0
	var raw_jm: float = 0.0
	var jt: float = 0.0
	var turn: float = 0.0
	var turned_at: int = 0
	var deg_at: int = 0
	var step: float = 0.0
	var gone: int = 0
	var on_way: int = 0
	var where: int = 0
	var n: int = rec.rows.size()
	for i in range(2, n):
		var moving: bool = false
		for j in range(maxi(0, i - 2), i + 1):
			var w: float = rec.rows[j]["w"]
			moving = moving or w > 0.0 and w < 1.0
		if not moving:
			continue
		on_way += 1
		gone += 0 if rec.rows[i]["seen"] else 1
		var m: Dictionary = rec.worst(i - 1, i + 1)
		raw_jm = maxf(raw_jm, m["jerk_move"])
		var own: float = 0.0 # the game's third-person camera is thrown about by itself when somebody is dashed through: only what the switch adds counts
		if i > 2 and rec.rows[i]["w"] < 0.15:
			own = ((rec.rows[i]["own"] as Vector3) - 2.0 * (rec.rows[i - 1]["own"] as Vector3) + (rec.rows[i - 2]["own"] as Vector3)).length()
		if m["jerk_move"] - own > jm:
			jm = m["jerk_move"] - own
			if opt.get("look", "") != "deg":
				where = i
		if m["jerk_turn"] > jt:
			jt = m["jerk_turn"]
			deg_at = i
			if opt.get("look", "") == "deg":
				where = i
		if rec.rows[i]["w"] > 0.15: # below that it is still the game's own third person that turns
			if m["turn"] > turn:
				turn = m["turn"]
				turned_at = i
		step = maxf(step, m["move"])
	if opt["say"] == "flips":
		for i in range(1, n):
			if rec.rows[i]["in"] != rec.rows[i - 1]["in"]:
				print("   flip %d %s %s" % [i, "IN " if rec.rows[i]["in"] else "OUT", rec.rows[i]["why"].left(60)])
	if opt["say"] == "1":
		if opt.get("look", "") == "turn":
			where = turned_at
		for i in range(maxi(1, where - int(opt.get("before", "4"))), mini(n, where + 4)):
			print("   %d w=%.3f at=%s fov=%.0f %s" % [i, rec.rows[i]["w"], (rec.rows[i]["at"] as Vector3).snapped(Vector3.ONE * 0.01), rec.rows[i]["fov"], rec.rows[i]["why"]])
		var told: int = -9
		for i in range(1, n):
			if rec.rows[i]["w"] >= 1.0 and not rec.rows[i]["seen"] and i > told + 4:
				told = i
				print("   hidden %d off %.0f fov=%.0f %s" % [i, rec.rows[i]["off"], rec.rows[i]["fov"], rec.rows[i]["why"]])
	if opt["say"] == "bad" and (jm / k / k > 0.20 or jt / k / k > 6.0 or turn / k > 16.0):
		var at_bad: int = where if jm / k / k / 0.20 > maxf(jt / k / k / 6.0, turn / k / 16.0) else (deg_at if jt / k / k / 6.0 > turn / k / 16.0 else turned_at)
		for i in range(maxi(1, at_bad - 4), mini(n, at_bad + 3)):
			print("   %d w=%.3f at=%s fov=%.0f %s" % [i, rec.rows[i]["w"], (rec.rows[i]["at"] as Vector3).snapped(Vector3.ONE * 0.01), rec.rows[i]["fov"], rec.rows[i]["why"]])
	if opt["say"] in ["gone", "bad"]:
		_say_gone(n, locked)
	var flips: int = 0
	for i in range(1, n):
		flips += 1 if rec.rows[i]["in"] != rec.rows[i - 1]["in"] else 0
	notes.merge({"flips": flips, "late_s": snappedf(late_in, 0.001), "glide_s": snappedf(slow, 0.001), "jump_m": snappedf(jm / k / k, 0.001), "jump_raw_m": snappedf(raw_jm / k / k, 0.001), "jump_deg": snappedf(jt / k / k, 0.01),
		"turn_deg": snappedf(turn / k, 0.01), "step_m": snappedf(step / k, 0.001), "hidden_way": snappedf(float(gone) / maxf(1.0, on_way), 0.001), "hidden_in": snappedf(float(unseen_in) / maxf(1.0, frames_in), 0.001), "stone": stone, "locked": locked, "at": where})
	if late_in > (0.10 if kind in ["walk", "wall", "stick", "blind"] else (0.20 if kind == "up" else 0.60)):
		faults.append("late %.2f s" % late_in)
	if jm / k / k > 0.20:
		faults.append("jump %.2f m at %d" % [jm / k / k, where])
	if jt / k / k > 6.0:
		faults.append("jump %.1f deg" % (jt / k / k))
	if turn / k > 16.0:
		faults.append("whirl %.1f deg a picture" % (turn / k))
	if stone > 0:
		faults.append("in stone %d" % stone)
	if grab_switch > 0:
		faults.append("switch in a grab")
	if hold_switch > 0:
		faults.append("switch in a hit")
	if slow > 0.9:
		faults.append("glide %.2f s" % slow)
	if flips > (4 if kind in ["edge", "turnback"] else (12 if kind == "duo" else 8)):
		faults.append("flips %d" % flips)
	if float(notes["gone_s"]) > 0.30: # somebody who dashes through him is behind him for a moment, whatever the lens does
		faults.append("rival out of the picture for %.2f s" % notes["gone_s"])

	rec.rows = all

# The stick is held all the time: how far his way bends within a tenth of a second.
func _judge_stick(ways: Array[Vector2]) -> void:
	var most: float = 0.0
	var gap: int = int(0.1 / dt)
	for i in range(int(0.6 / dt) + gap, ways.size()):
		if ways[i].length() > 4.0 and ways[i - gap].length() > 4.0 and (rec.rows[i]["w"] > 0.0 and rec.rows[i]["w"] < 1.0):
			most = maxf(most, rad_to_deg(absf(ways[i].angle_to(ways[i - gap]))))
	notes["bend_deg"] = snappedf(most, 0.1)
	if most > 25.0:
		faults.append("his way bends %.0f deg" % most)

# Every loss of the rival over 0.3 s, in few words.
func _say_gone(n: int, locked: bool) -> void:
	var start: int = -1
	for i in range(1, n + 1):
		var off_now: bool = i < n and not rec.rows[i]["seen"] and (rec.rows[i]["w"] >= 1.0 or locked and rec.rows[i]["w"] > 0.0)
		if off_now and start < 0:
			start = i
		elif not off_now and start >= 0:
			if (i - start) * dt > 0.30:
				for j in range(start, i, 5):
					print("   gone %d w=%.2f off=%.0f %s" % [j, rec.rows[j]["w"], rec.rows[j]["off"], rec.rows[j]["why"]])
				print("   ---")
			start = -1
