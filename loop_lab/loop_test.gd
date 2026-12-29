extends SceneTree

# Plays the loop boss without a screen, with a simple player of a chosen skill, and checks what must hold whatever happens.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --fixed-fps 60 -s res://loop_lab/loop_test.gd -- mode=stand|fight|ideas|cost|reach [skill=0.6] [seed=1] [lives=6] [tier=4]
# stand = you do nothing and die again and again; fight = you fight until the loop breaks; ideas = each idea once; cost = physics time of a growing pile
# reach = where each of his blows really lands on somebody who stands still
var opt: Dictionary = {"mode": "stand", "skill": "0.6", "seed": "1", "lives": "6", "tier": "4", "most_s": "420"}
var lab: Node3D = null
var fails: int = 0
var rng := RandomNumberGenerator.new()
var _chosen: int = -1
var _answer: String = ""
var _tap: float = 0.0
var _guard: float = 0.0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	rng.seed = int(opt["seed"])
	seed(int(opt["seed"]))
	lab = (load("res://loop_lab/loop.tscn") as PackedScene).instantiate()
	root.add_child(lab)
	_main.call_deferred()

func _main() -> void:
	while not lab.ready_now:
		await process_frame
	lab.keeper._rng.seed = int(opt["seed"]) * 31 + 7
	match opt["mode"]:
		"stand":
			await _stand(int(opt["lives"]))
		"fight":
			await _fight_it_out()
		"ideas":
			await _ideas()
		"cost":
			await _cost()
		"reach":
			await _reach()
	print("LOOP_TEST_%s %s" % ["PASS" if fails == 0 else "FAIL", opt["mode"]])
	quit(0 if fails == 0 else 1)

func _stand(lives: int) -> void:
	var clock: float = 0.0
	var died_at: float = -1.0
	var gone: Array[float] = []
	var last: String = "fight"
	var worst_jump: float = 0.0
	var was: Transform3D = lab.lens.global_transform
	while (lab.deaths < lives or lab.part != "fight") and clock < 60.0 * lives:
		await process_frame
		clock += 1.0 / 60.0
		if lab.part != last:
			if lab.part == "kill":
				died_at = clock
			if lab.part == "back":
				gone.append(clock - died_at)
				var p: Vector3 = lab.player.global_position
				check(p.distance_to(Vector3(lab.keeper.pos.x, p.y, lab.keeper.pos.z)) > 4.0, "death %d: you wake %.1f m from him" % [lab.deaths, p.distance_to(lab.keeper.pos)])
				check(lab.player.keep_inside_arena(p, 1.0).distance_to(p) < 0.01, "  and inside the arena")
				check(lab.pile.count() == lab.deaths, "  %d bodies for %d deaths" % [lab.pile.count(), lab.deaths])
				check(lab.player.hp > lab.player.max_hp * 0.98, "  with full health")
			last = lab.part
		elif lab.part in ["kill", "wake", "back"] and lab.part_s > (0.5 if lab.part == "kill" else 0.3): # the one cut of the scene falls on the stab
			worst_jump = maxf(worst_jump, lab.lens.global_position.distance_to(was.origin))
		was = lab.lens.global_transform
	check(lab.deaths == lives, "died %d times in %.0f s" % [lab.deaths, clock])
	print("  seconds until you can move again: ", gone.map(func(x: float) -> String: return "%.1f" % x))
	check(worst_jump < 0.35, "the scene camera never jumps inside a shot (%.2f m in one picture)" % worst_jump)
	await _rest()
	var low: float = 9.0
	var high: float = 0.0
	for i in range(lab.pile.bodies.size()):
		low = minf(low, lab.pile.at(i).y)
		high = maxf(high, lab.pile.at(i).y)
	check(low > 0.0 and high < 1.6, "all bodies lie on the ground (%.2f to %.2f m)" % [low, high])

func _rest() -> void:
	lab.keeper.on = false
	for _i in range(240):
		await physics_frame

func _fight_it_out() -> void:
	var clock: float = 0.0
	var hp: Array[String] = []
	var died: int = 0
	while lab.part != "end" and clock < float(opt["most_s"]):
		await physics_frame
		clock += 1.0 / 60.0
		if lab.part == "fight":
			_play()
		else:
			_let_go()
		if lab.deaths != died:
			died = lab.deaths
			hp.append("%.0f s: he has %d %%" % [clock, int(100.0 * lab.keeper.hp / lab.keeper.hp_max)])
	_let_go()
	check(lab.part == "end", "the loop broke after %.0f s and %d deaths" % [clock, lab.deaths])
	print("  deaths at ", hp)
	var seen: Dictionary = {}
	for what: String in lab.keeper.log:
		seen[what] = int(seen.get(what, 0)) + 1
	print("  what happened: ", seen)
	if lab.part != "end":
		return
	for _i in range(60 * 8):
		await process_frame
	var left: int = 0
	for b: Dictionary in lab.pile.bodies:
		left += 1 if float(b["ash"]) < 1.0 else 0
	check(left == 0, "every body turned to ash")
	check(lab.hud.told != "", "it says so")
	lab.begin_fight()
	for _i in range(10):
		await physics_frame
	check(lab.part == "end" or lab.pile.count() == 0 and lab.keeper.hp == lab.keeper.hp_max, "R starts afresh")

func _let_go() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)

# A plain player: walks up, strikes, and answers a blow with the chance `skill`.
func _play() -> void:
	var p: CharacterBody3D = lab.player
	var k: Node = lab.keeper
	var far: float = (p.global_position - k.pos).length()
	if p.state == p.MoveState.HITSTUN:
		return
	if _guard > 0.0:
		_guard -= 1.0 / 60.0
		if _guard <= 0.0:
			lab.combat.set_pc_guard(false)
		return
	var m: Dictionary = k.spec()
	if m.has("hit") or k.move == "hurl":
		if _chosen != k.log.size():
			_chosen = k.log.size()
			_answer = ("dash" if str(m["kind"]) == "heavy" or rng.randf() < 0.5 else "parry") if rng.randf() < float(opt["skill"]) else "none"
		var hits: float = float((m["hit"] as Array)[0]) if m.has("hit") else 1.3
		var left: float = (hits - k.t) / k.speed
		if _answer == "dash" and left < 0.10 and left > -0.02:
			_answer = "none"
			p.trigger_dash((p.global_position - k.pos).normalized().rotated(Vector3.UP, 0.9 if rng.randf() < 0.5 else -0.9))
		elif _answer == "parry" and left < 0.11:
			_answer = "none"
			lab.combat.set_pc_guard(true)
			_guard = 0.2
	if not lab.armed_hands and lab.offer().size() > 0 and str(lab.offer()[0]) == "pull":
		lab.act()
	_let_go()
	if far > 2.2:
		Input.action_press("move_forward")
	_tap -= 1.0 / 60.0
	if far < 3.0 and _tap <= 0.0:
		_tap = rng.randf_range(0.26, 0.5)
		if rng.randf() < 0.25:
			lab.combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		else:
			lab.combat.trigger_tap_attack()

func _till(what: Callable, seconds: float) -> bool:
	for _i in range(int(seconds * 60.0)):
		if what.call():
			return true
		await physics_frame
	return false

func _kill_you(times: int) -> void:
	for _i in range(times):
		await _till(func() -> bool: return lab.part == "fight", 3.0)
		lab.on_you_die()
		await _till(func() -> bool: return lab.part == "fight", 9.0)

func _ideas() -> void:
	var k: Node = lab.keeper
	var p: CharacterBody3D = lab.player
	k.pause_s = 99.0
	check(not lab.allowed("blades_stay") and not lab.allowed("he_throws"), "at first none of the ideas is there: just him and you")
	await _kill_you(1)
	k.on = false
	check(not lab.armed_hands, "1 death: your blades stayed in the old body")
	await _till(func() -> bool: return lab.pile.bodies[0]["rb"].sleeping, 5.0)
	p.global_position = lab.pile.at(0) + Vector3(0.6, 0.8, 0.0)
	await physics_frame
	check(not lab.offer().is_empty() and str(lab.offer()[0]) == "pull", "beside it you may pull them out")
	lab.act()
	await _till(func() -> bool: return p.weapon_armed(), 1.5)
	check(lab.armed_hands and p.weapon_armed(), "and hold them")
	k.on = true
	k.pause_s = 99.0
	await _kill_you(1)
	check(lab.allowed("he_throws"), "2 deaths: he throws bodies")
	k.on = true
	k.place(lab.pile.at(0) * Vector3(1, 0, 1), 0.0)
	p.global_position = k.pos + Vector3(0.0, 0.9, 7.0)
	p.hp = p.max_hp
	k.held = lab.pile.near(k.pos, 3.0)
	k.yaw = PI
	k.begin("hurl")
	var before: float = p.hp
	check(await _till(func() -> bool: return "your body hit you" in k.log, 3.0), "a thrown body hits you standing still")
	check(p.hp < before, "and hurts (%.0f)" % (before - p.hp))
	k.pause_s = 99.0
	await _kill_you(1)
	k.on = true
	k.pause_s = 99.0
	var i: int = lab.pile.near(lab.pile.at(1), 9.0)
	p.global_position = lab.pile.at(i) + Vector3(0.5, 0.8, 0.0)
	await physics_frame
	while not lab.offer().is_empty() and str(lab.offer()[0]) == "pull":
		lab.act()
		await physics_frame
	lab.act()
	await physics_frame
	check(lab.pile.shield >= 0, "3 deaths: you lift a body")
	p.global_position = k.pos + k.ahead() * 2.6 + Vector3.UP * 0.9
	p.hp = p.max_hp
	await physics_frame
	k.begin("reap")
	await _till(func() -> bool: return k.move == "", 3.0)
	check(p.hp >= p.max_hp * 0.99 and lab.pile.shield < 0, "it takes one blow for you and is gone")
	k.pause_s = 99.0
	i = lab.pile.near(k.pos, 30.0)
	lab.pile.lift(i)
	p.global_position = k.pos + k.ahead() * 6.0 + Vector3.UP * 0.9
	await physics_frame
	var his: float = k.hp
	lab.act()
	check(await _till(func() -> bool: return k.hp < his, 2.0), "hurled at him it hurts him (%.0f)" % (his - k.hp))
	await _till(func() -> bool: return k.move == "", 4.0)
	k.pause_s = 99.0
	await _kill_you(1)
	k.on = true
	k.pause_s = 0.0
	lab._play_dead(true)
	check(k.fooled >= 0, "4 deaths: you lie down, he goes for another body")
	check(await _till(func() -> bool: return k.move == "inspect", 9.0), "he picks it up")
	his = k.hp
	var hurt: float = 100.0
	await _till(func() -> bool: return k.t > 1.5, 3.0)
	lab.combat.target_stats[k.td]["hp"] -= hurt
	await physics_frame
	await physics_frame
	check(absf(his - k.hp - hurt * 2.0) < 1.0, "a blow from behind hurts twice (%.0f)" % (his - k.hp))

# What the weights cost while they fall and once they lie: the whole game for one tick, without drawing (0 bodies = the game alone). Drawing is measured by loop_film.gd mode=cost.
func _cost() -> void:
	var k: Node = lab.keeper
	k.on = false
	var rows: Array[String] = []
	for want: int in [0, 5, 10, 20, 40, 80, 160]:
		while lab.pile.bodies.size() < want:
			var n: int = lab.pile.bodies.size()
			var at := Vector3(sin(n * 2.4) * 2.6, 1.2 + (n % 5) * 0.5, 4.0 + cos(n * 2.4) * 2.6)
			lab.pile.add(Transform3D(Basis(Vector3.UP, n * 1.1), at), n % 4, Vector3.ZERO, Vector3.ZERO, false)
		var fall: float = await _spent(30)
		await _till(func() -> bool: return lab.pile.bodies.all(func(b: Dictionary) -> bool: return b["rb"].sleeping or b["rb"].freeze), 12.0)
		var still: float = await _spent(60)
		var up: int = 0
		for b: Dictionary in lab.pile.bodies:
			up += 0 if b["rb"].sleeping or b["rb"].freeze else 1
		rows.append("%4d bodies   falling %.2f ms   lying %.2f ms   still awake %d" % [want, fall, still, up])
	for r in rows:
		print("  " + r)
	check(true, "measured")

func _spent(ticks: int) -> float: # without a screen every turn of the loop is one tick and one picture, nothing waits
	var each: PackedFloat32Array = []
	for _i in range(ticks):
		var t0: int = Time.get_ticks_usec()
		await process_frame
		each.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	each.sort()
	@warning_ignore("integer_division")
	return each[ticks / 2]

func _reach() -> void:
	var k: Node = lab.keeper
	var p: CharacterBody3D = lab.player
	lab.rules["boss_damage"] = 0.1
	var hits: Dictionary = {}
	for name: String in ["reap", "slam", "thrust", "swat", "whirl"]:
		var row: String = "%-7s" % name
		for far: float in [1.4, 2.0, 3.2, 3.8, 4.4, 5.2, 7.0]:
			var got: int = 0
			for side: float in [-0.5, 0.0, 0.5]: # he turned to you before he lifts the blade
				k.pause_s = 99.0
				k.stop_move()
				k.place(Vector3(0, 0, 3), PI)
				p.revive(k.pos + k.ahead().rotated(Vector3.UP, side) * far + Vector3.UP * 0.9)
				await physics_frame
				k.log.clear()
				k.begin(name)
				k.chain = false
				await _till(func() -> bool: return k.move == "", 4.0)
				got += 1 if "hit you: " + name in k.log else 0
			row += "  %.1f:%d" % [far, got]
			hits["%s %.1f" % [name, far]] = got
		print("  " + row + "   (hits of 3)")
	check(hits["reap 2.0"] == 3 and hits["reap 3.2"] == 3 and hits["slam 2.0"] >= 2 and hits["thrust 4.4"] >= 2 and hits["swat 1.4"] == 3, "standing still in reach gets you hit")
	check(hits["reap 7.0"] + hits["slam 7.0"] + hits["swat 3.8"] == 0, "and far away does not")
