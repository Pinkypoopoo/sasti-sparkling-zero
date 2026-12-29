extends "res://close_test.gd"

# Gate [48]: hand signs (hand_signs.gd, switch "hand_signs").
#   the button and the key open the mode; both thumbs at once are a sign, one alone is none, the way back is none, too fast is none; keys and mouse draw the same
#   he stands still in it, neither steering nor camera answers, a dash key only closes it
#   four arts: the wave pushes, the fang throws him up and can be left, the black weapon hurts 1.35 times and burns out, the Tollkeeper comes after he has stood
#   still, strikes who stays, misses who moves, and goes; a blow breaks signs and call, the mana is gone
#   off, linked and in the teaching fight there is nothing of it; a fighter without drawings of his own can do it too
const LEFT: Vector2 = Vector2(250.0, 470.0)
const RIGHT: Vector2 = Vector2(900.0, 470.0)
const WAYS: Dictionary = {"RISE": [Vector2.UP, Vector2.UP], "ROOT": [Vector2.DOWN, Vector2.DOWN], "OPEN": [Vector2.LEFT, Vector2.RIGHT], "CLOSE": [Vector2.RIGHT, Vector2.LEFT], "TURN": [Vector2.DOWN, Vector2.UP]}
var signs: RefCounted = null

func _main() -> void:
	await _ready_two()
	signs = combat.signs
	player.mana_regen = 0.0
	await _hands_test()
	await _still_test()
	await _keys_test()
	await _quick_arts()
	await _edge_test()
	await _toll_test()
	await _broken_test()
	await _off_test()
	_restore()
	print("SIGNS_TEST_PASS" if fails == 0 else "SIGNS_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

func _touch(id: int, at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = id
	ev.position = at
	ev.pressed = down
	root.push_input(ev, true)

func _drag(id: int, at: Vector2, by: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = id
	ev.position = at
	ev.relative = by
	root.push_input(ev, true)

func _press_key(code: int, down: bool = true) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code as Key
	ev.keycode = code as Key
	ev.pressed = down
	root.push_input(ev, true)

func _tap_button() -> void:
	studio.sync_touch()
	var at: Vector2 = studio.touch.centre("sign")
	_touch(5, at, true)
	_touch(5, at, false)
	await _ticks(2)

func _open(gap: float = 5.0) -> void:
	await _marks(gap)
	signs.rest_s = 0.0
	_press_key(KEY_CTRL)
	_press_key(KEY_CTRL, false)
	await _ticks(2)

func _draw_sign(made: String, apart: int = 1) -> void: # both thumbs, as a hand does it: down, four pictures of way, up
	var way: Array = WAYS[made]
	_touch(1, LEFT, true)
	_touch(2, RIGHT, true)
	for i in range(4 + apart):
		if i < 4:
			_drag(1, LEFT + (way[0] as Vector2) * 25.0 * float(i + 1), (way[0] as Vector2) * 25.0)
		if i >= apart:
			_drag(2, RIGHT + (way[1] as Vector2) * 25.0 * float(i + 1 - apart), (way[1] as Vector2) * 25.0)
		await _ticks(1)
	_touch(1, LEFT + (way[0] as Vector2) * 100.0, false)
	_touch(2, RIGHT + (way[1] as Vector2) * 100.0, false)
	await _ticks(9)

func _art(row: Array) -> void:
	for made: String in row:
		await _draw_sign(made)

func _hp() -> float:
	return float(combat.target_stats[rival]["hp"])

func _hands_test() -> void:
	await _marks(5.0)
	studio.fingers = true
	await _tap_button()
	check(signs.on and player.is_locked_on, "SIGN button opens the mode and looks at the rival")
	for made: String in WAYS:
		signs.chain.clear()
		var before: int = signs.fx.glyphs if signs.fx != null else 0
		var start: Array = [made]
		if signs.open_arts([made] as Array[String]).is_empty(): # it begins no art: after the one that lets it follow
			start = {"OPEN": ["CLOSE", "OPEN"], "TURN": ["RISE", "CLOSE", "TURN"]}[made]
		signs.on = true
		await _art(start)
		check(signs.fx.glyphs == before + start.size(), "%s is read from two thumbs (%s)" % [made, signs.said])
		await _ticks(40)
		combat.reset_duel()
		player.mana = player.max_mana
		await _ticks(4)
		if not signs.on:
			signs.begin(combat)
	signs.reset(combat)
	await _open()
	_touch(1, LEFT, true)
	_drag(1, LEFT + Vector2.UP * 90.0, Vector2.UP * 90.0)
	_touch(1, LEFT + Vector2.UP * 90.0, false)
	await _ticks(30)
	check(signs.chain.is_empty() and signs.on, "one thumb alone is no sign")
	_touch(1, LEFT, true)
	_touch(2, RIGHT, true)
	_drag(1, LEFT + Vector2.UP * 90.0, Vector2.ZERO)
	_drag(2, RIGHT + Vector2.UP * 90.0, Vector2.ZERO)
	await _ticks(14)
	_drag(1, LEFT + Vector2.DOWN * 90.0, Vector2.ZERO)
	_drag(2, RIGHT + Vector2.DOWN * 90.0, Vector2.ZERO)
	await _ticks(14)
	check(signs.chain == ["RISE"], "the way back of a finger that stays down is none (%s)" % str(signs.chain))
	_touch(1, LEFT, false)
	_touch(2, RIGHT, false)
	signs.chain.clear()
	signs._last_sign = -9.0
	for i in range(2):
		signs.flick(combat, "L", "UP" if i == 0 else "RIGHT")
		signs.flick(combat, "R", "UP" if i == 0 else "LEFT")
		await _ticks(3)
	check(signs.chain == ["RISE"], "two signs within 0.2 s: the second does not count")
	await _ticks(14)
	await _draw_sign("ROOT")
	check(signs.chain.is_empty() and signs.said == "wrong", "a sign that leads nowhere drops the row")
	await _ticks(260)
	check(not signs.on, "after 4 s without a sign his hands sink")

func _still_test() -> void:
	await _open()
	var from: Vector3 = player.global_position
	var yaw: float = player.cam_rot_y
	Input.action_press("move_forward")
	_touch(1, LEFT, true)
	for i in range(20):
		_drag(1, LEFT + Vector2(float(i) * 6.0, 0.0), Vector2(6.0, 0.0))
		await _ticks(1)
	Input.action_release("move_forward")
	check(signs.on and player.global_position.distance_to(from) < 0.02, "he stands still: %.3f m" % player.global_position.distance_to(from))
	_touch(1, LEFT, false)
	check(player.left_touch_id == -1 and is_equal_approx(yaw, player.cam_rot_y), "no steering, no camera from the hands")
	check(player.current_anim_clip == "sign_ready" or str(player.current_anim_clip).begins_with("sign_"), "his hands are up (%s)" % player.current_anim_clip)
	_press_key(KEY_SPACE)
	await _ticks(3)
	check(not signs.on and player.is_on_floor(), "another key only closes it, he does not jump")
	await _ticks(40)
	check(not str(player.current_anim_clip).begins_with("sign_"), "and his arms come down (%s)" % player.current_anim_clip)
	await _tap_button()
	await _tap_button()
	check(not signs.on, "SIGN again closes it")
	var jump: Vector2 = studio.touch.centre("jump")
	await _tap_button()
	_touch(3, jump, true)
	await _ticks(3)
	check(signs.on and player.is_on_floor(), "other buttons belong to the hands meanwhile")
	_touch(3, jump, false)
	signs.reset(combat)

func _keys_test() -> void:
	await _open()
	for code: int in [KEY_D, KEY_J]:
		_press_key(code)
	await _ticks(14)
	check(signs.chain == ["CLOSE"], "keys: D and J are CLOSE (%s)" % str(signs.chain))
	_press_key(KEY_A)
	for _i in range(4):
		signs.mouse(combat, Vector2(20.0, 1.0))
	check(signs.said == "burst", "A and a flick of the mouse to the right are OPEN, the wave comes (%s)" % signs.said)
	signs.on = true
	for _i in range(4):
		signs.mouse(combat, Vector2(-30.0, 0.0))
	check((signs._half.get("R", ["RIGHT"]) as Array)[0] == "RIGHT", "the mouse on its way back draws nothing until it has rested")
	for code: int in [KEY_D, KEY_J, KEY_A, KEY_CTRL]:
		_press_key(code, false)
	signs.reset(combat)
	await _ticks(60)

func _quick_arts() -> void:
	await _open(3.0)
	var hp: float = _hp()
	var gap: float = player.global_position.distance_to(rival.global_position)
	var mana: float = player.mana
	await _art(["CLOSE", "OPEN"])
	await _ticks(20)
	var gone: float = player.global_position.distance_to(rival.global_position) - gap
	check(_hp() < hp and gone > 1.0, "INK BURST: %.0f damage, pushed %.1f m" % [hp - _hp(), gone])
	check(absf(mana - player.mana - 14.0) < 1.5, "it cost its mana, no more (%.1f)" % (mana - player.mana))
	check(not signs.on, "after an art he is free again")
	await _open(9.0)
	hp = _hp()
	await _art(["ROOT", "RISE"])
	var top: float = 0.0
	for _i in range(60):
		top = maxf(top, rival.global_position.y)
		await _ticks(1)
	check(_hp() < hp and top > 2.0, "INK FANG from 9 m: %.0f damage, thrown to %.1f m" % [hp - _hp(), top])
	await _open(9.0)
	hp = _hp()
	await _draw_sign("ROOT")
	signs.flick(combat, "L", "UP")
	signs.flick(combat, "R", "UP")
	await _ticks(6)
	rival.global_position += Vector3(2.5, 0.0, 0.0)
	await _ticks(40)
	check(is_equal_approx(_hp(), hp), "who leaves the black spot in time is not hit")

func _blow() -> float: # the same light blow, from the same place
	combat.tap_combo_step = 0
	var hp: float = _hp()
	combat.trigger_tap_attack()
	await _ticks(50)
	return hp - _hp()

func _edge_test() -> void:
	if player.weapon_armed():
		player.toggle_weapon()
		await _ticks(40)
	await _open(1.6)
	await _art(["RISE", "CLOSE", "TURN"])
	await _ticks(50)
	check(signs.edge_s > 8.0 and player.weapon_armed(), "BLACK EDGE burns and his blades are out")
	check(signs.fx._flames.all(func(f: Array) -> bool: return (f[0] as Node3D).visible), "flames on both blades")
	await _marks_keep()
	var hot: float = await _blow()
	signs.edge_s = 0.0
	await _marks_keep()
	var cold: float = await _blow()
	check(cold > 0.0 and absf(hot / maxf(1.0, cold) - 1.35) < 0.03, "his blow: %.0f instead of %.0f" % [hot, cold])
	signs.edge_s = 5.0
	var hp: float = _hp()
	signs.hurt(combat, rival, 50.0, 0.0, Vector3.ZERO)
	check(hp - _hp() < 60.0, "what others do is not made stronger (%.0f)" % (hp - _hp()))
	signs.edge_s = 0.2
	await _ticks(40)
	check(signs.edge_s <= 0.0 and signs.fx._flames.all(func(f: Array) -> bool: return not (f[0] as Node3D).visible), "it burns out")
	player.toggle_weapon()
	await _ticks(40)

func _marks_keep() -> void: # as _marks, but what burns goes on burning
	var kept: float = signs.edge_s
	await _marks(1.5)
	signs.edge_s = kept

func _toll_test() -> void:
	await _open(6.0)
	var mana: float = player.mana
	await _art(["ROOT", "CLOSE", "TURN", "OPEN"])
	var keeper: Node3D = signs.fx.keeper
	check(signs.calling >= 0.0 and keeper.here(), "four signs call the TOLLKEEPER, he hauls the rope (%s)" % player.current_anim_clip)
	var from: Vector3 = player.global_position
	Input.action_press("move_left")
	await _ticks(20)
	check(signs.calling >= 0.0 and player.global_position.distance_to(from) < 0.02, "the price: he stands still")
	Input.action_release("move_left")
	await _ticks(60)
	check(signs.calling < 0.0 and keeper.stage != keeper.RISING, "then it is there and he is free (%.0f mana)" % (mana - player.mana))
	var hp: float = _hp()
	for _i in range(60 * 14):
		await _ticks(1)
		if not keeper.here():
			break
	check(keeper.blows >= 3 and keeper.landed == keeper.blows and _hp() < hp, "who stands there is struck: %d of %d, %.0f damage" % [keeper.landed, keeper.blows, hp - _hp()])
	check(not keeper.here() and signs.rest_s > 0.0, "its time is up, it sinks, and rests")
	await _marks(6.0)
	signs.begin(combat)
	signs.rest_s = 9.0
	mana = player.mana
	await _art(["ROOT", "CLOSE", "TURN", "OPEN"])
	check(signs.calling < 0.0 and not keeper.here(), "while it rests it does not come (%s)" % signs.told)
	# The one who watches the ring.
	await _open(6.0)
	await _art(["ROOT", "CLOSE", "TURN", "OPEN"])
	hp = _hp()
	var side: float = 1.0
	for _i in range(60 * 13):
		await _ticks(1)
		if keeper.stage == keeper.RAISES and keeper.t > 0.55 and rival.global_position.distance_to(Vector3(keeper.mark.x, rival.global_position.y, keeper.mark.z)) < 2.2:
			rival.global_position.x += 0.16 * side # 9 m/s, a run
		elif keeper.stage == keeper.WALKS and keeper.t < 0.03:
			side = -side
		if not keeper.here() and signs.calling < 0.0:
			break
	check(keeper.blows >= 3 and keeper.landed <= 1, "who runs when the bell tolls is missed: hit %d of %d" % [keeper.landed, keeper.blows])
	await _open(6.0)
	await _art(["ROOT", "CLOSE", "TURN", "OPEN"])
	await _ticks(90)
	combat.reset_duel()
	await _ticks(2)
	check(not keeper.here() and signs.calling < 0.0, "a new round: it is gone")

func _broken_test() -> void:
	await _open(3.0)
	await _draw_sign("ROOT")
	var mana: float = player.mana
	player.take_damage(5.0, "light_hit")
	await _ticks(4)
	check(not signs.on and signs.chain.is_empty() and signs.said == "broken" and player.mana <= mana + 0.5, "a hit breaks the signs (%s)" % player.MoveState.keys()[player.state])
	await _ticks(60)
	await _open(3.0)
	await _art(["ROOT", "CLOSE", "TURN", "OPEN"])
	await _ticks(10)
	player.take_damage(5.0, "light_hit")
	await _ticks(4)
	check(signs.calling < 0.0 and signs.fx.keeper.stage == signs.fx.keeper.SINKS, "a hit breaks the call, it sinks back (%s)" % signs.told)
	await _ticks(80)
	check(not signs.fx.keeper.here(), "and is gone")
	await _open(3.0)
	player.mana = 6.0
	await _art(["ROOT", "CLOSE"])
	check(not signs.on and signs.said == "dry", "without mana no sign (%s)" % signs.told)

func _off_test() -> void:
	await _marks(5.0)
	ds.tuning["hand_signs"] = false
	studio.sync_touch()
	check(not studio.touch.has("sign") and not signs.begin(combat), "switched off: no button, no mode")
	ds.tuning["hand_signs"] = true
	player.pvp_rules = true
	studio.sync_touch()
	check(not studio.touch.has("sign") and not signs.begin(combat), "linked: no button, no mode")
	player.pvp_rules = false
	studio.sync_touch()
	ds.tuning["quality_tier"] = 0.0
	ds.tuning["vrm_model"] = 0.0
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	await _ticks(20)
	await _open(5.0)
	check(signs.on and not player.has_own_library(), "a fighter without drawings of his own opens it")
	await _art(["CLOSE", "OPEN"])
	await _ticks(20)
	check(signs.said == "burst", "and his signs work (%s)" % signs.said)
	check(not player._cast_active, "his hands are let go again")
