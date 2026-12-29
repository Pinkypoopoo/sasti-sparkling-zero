extends "res://tools/target_clips.gd"

# Pictures of the hand signs (hand_signs.gd): what=poses|fpp|arts|toll|hud. Give each its own XDG_DATA_HOME.
#   xvfb-run -a godot --path . --resolution 960x540 --fixed-fps 60 --audio-driver Dummy -s res://tools/sign_film.gd -- <dir> what=poses
# Nothing 3D is drawn while it waits, only the pictures themselves. film=1 saves every second picture of the game's own camera instead.
var _no: int = 0
var _dir: String = ""

func _main() -> void:
	root.disable_3d = true
	await _ready_scene()
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	player.mana_regen = 200.0
	match str(opt.get("what", "poses")):
		"poses": await _poses()
		"fpp": await _eyes()
		"arts": await _arts()
		"toll": await _toll()
		"hud": await _screen()
		"film": await _play()
	quit()

func _snap(word: String) -> void:
	root.disable_3d = false
	for _i in range(2):
		if own_cam != null:
			own_cam.make_current()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%02d_%s.png" % [_dir, _no, word])
	_no += 1
	root.disable_3d = true

func _go(gap: float) -> void:
	await _marks(gap)
	await _frames(20)
	combat.signs.rest_s = 0.0
	combat.signs.begin(combat)
	await _frames(12)

func _sign(made: String, wait: int = 14) -> void:
	var ways: Dictionary = {"RISE": ["UP", "UP"], "ROOT": ["DOWN", "DOWN"], "OPEN": ["LEFT", "RIGHT"], "CLOSE": ["RIGHT", "LEFT"], "TURN": ["UP", "DOWN"]}
	combat.signs.flick(combat, "L", ways[made][0])
	combat.signs.flick(combat, "R", ways[made][1])
	await _frames(wait)

func _beside(aside: float, up: float, ahead: float, at_up: float, fov: float) -> void:
	var f: Vector3 = _toward()
	var r: Vector3 = f.cross(Vector3.UP)
	var at: Vector3 = player.global_position
	_look_from(at + f * ahead + r * aside + Vector3.UP * up, at + Vector3.UP * at_up, fov, 0.0)

func _poses() -> void:
	for row: Array in [["ready"], ["RISE"], ["ROOT"], ["ROOT", "CLOSE"], ["ROOT", "CLOSE", "TURN"], ["CLOSE", "OPEN"], ["ROOT", "CLOSE", "TURN", "OPEN"]]:
		await _go(7.0)
		for made: String in row:
			if made != "ready":
				await _sign(made, 14 if made != row[-1] else (8 if row.size() < 4 else 30))
		_beside(1.3, 0.75, 2.6, 0.15, 40.0)
		await _snap("front_" + str(row[-1]))
		if row.size() == 4:
			await _frames(16)
			await _snap("front_haul")

func _eyes() -> void:
	_own_cam_off()
	player.set_view_lock(2)
	for row: Array in [["ready"], ["RISE"], ["ROOT", "CLOSE"], ["ROOT", "CLOSE", "TURN"], ["ROOT", "CLOSE", "TURN", "OPEN"]]:
		await _go(6.0)
		await _frames(30)
		for made: String in row:
			if made != "ready":
				await _sign(made, 13 if made != row[-1] else (8 if row.size() < 4 else 50))
		await _snap("eyes_" + str(row[-1]))

func _arts() -> void:
	await _go(3.5)
	await _sign("CLOSE")
	await _sign("OPEN", 5)
	_beside(4.5, 2.4, -3.0, 0.3, 50.0)
	await _snap("burst_a")
	await _frames(6)
	await _snap("burst_b")
	await _go(8.0)
	await _sign("ROOT")
	await _sign("RISE", 27)
	_beside(5.0, 1.2, 2.0, 0.8, 50.0)
	_look_from(player.global_position + _toward() * 3.5 + _toward().cross(Vector3.UP) * 4.5 + Vector3.UP * 0.8, rival.global_position + Vector3.UP * 0.8, 52.0, 0.0)
	await _snap("fang_a")
	await _frames(8)
	await _snap("fang_b")
	await _go(3.0)
	await _sign("RISE")
	await _sign("CLOSE")
	await _sign("TURN", 60)
	_beside(1.8, 0.8, 2.6, 0.2, 45.0)
	await _snap("edge")

func _toll() -> void:
	await _go(11.0)
	for made: String in ["ROOT", "CLOSE", "TURN", "OPEN"]:
		await _sign(made, 14)
	var k: Node3D = combat.signs.fx.keeper
	var from: Vector3 = k.global_position + _toward() * 4.2 - _toward().cross(Vector3.UP) * 1.6 + Vector3.UP * 1.3
	_look_from(from, k.global_position + Vector3.UP * 1.6, 50.0, 0.0)
	await _frames(22)
	await _snap("rises")
	await _frames(45)
	_look_from(from, k.global_position + Vector3.UP * 1.9, 50.0, 0.0)
	await _snap("stands")
	while k.stage != k.RAISES or k.t < 0.6:
		await _frames(1)
	from = k.global_position + _toward().cross(Vector3.UP) * 6.0 + Vector3.UP * 1.4 + _toward() * 1.5
	_look_from(from, k.global_position + Vector3.UP * 1.7 + _toward() * 1.2, 52.0, 0.0)
	await _snap("raises")
	while k.stage != k.STAYS:
		await _frames(1)
	await _snap("falls")
	_own_cam_off()
	await _frames(20)
	await _snap("game")

func _screen() -> void:
	studio.visible = true
	_own_cam_off()
	studio.fingers = true
	await _go(6.0)
	combat.signs.hands = {"L": {"id": 1, "from": Vector2(230, 470), "at": Vector2(230, 470), "spent": false}}
	await _snap("hud_open")
	await _sign("ROOT")
	await _sign("CLOSE", 5)
	combat.signs.hands = {"L": {"id": 1, "from": Vector2(230, 470), "at": Vector2(330, 462), "spent": true}, "R": {"id": 2, "from": Vector2(930, 470), "at": Vector2(840, 476), "spent": true}}
	await _snap("hud_two")
	combat.signs.hands = {}
	await _frames(10)
	await _sign("TURN")
	await _sign("OPEN", 40)
	await _snap("hud_call")
	await _frames(70)
	await _snap("hud_after")
	studio.fingers = false
	await _go(6.0)
	await _snap("hud_keys")

# A film with sound, in three parts that can be made side by side: part=edge|quick|toll, with --write-movie <file.avi> --fixed-fps 30. Real touches, the game's
# own camera and screen. CLIP_START and CLIP_END are the pictures to cut at.
func _finger(id: int, at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = id
	ev.position = at
	ev.pressed = down
	root.push_input(ev, true)

func _thumbs(made: String) -> void:
	var ways: Dictionary = {"RISE": [Vector2.UP, Vector2.UP], "ROOT": [Vector2.DOWN, Vector2.DOWN], "OPEN": [Vector2.LEFT, Vector2.RIGHT], "CLOSE": [Vector2.RIGHT, Vector2.LEFT], "TURN": [Vector2.UP, Vector2.DOWN]}
	var from: Array = [Vector2(230.0, 470.0), Vector2(900.0, 470.0)]
	for h in range(2):
		_finger(h + 1, from[h], true)
	for i in range(5):
		for h in range(2):
			var ev := InputEventScreenDrag.new()
			ev.index = h + 1
			ev.position = (from[h] as Vector2) + (ways[made][h] as Vector2) * 26.0 * float(i + 1)
			ev.relative = (ways[made][h] as Vector2) * 26.0
			root.push_input(ev, true)
		await _frames(1)
	for h in range(2):
		_finger(h + 1, (from[h] as Vector2) + (ways[made][h] as Vector2) * 130.0, false)
	await _frames(6)

func _start(gap: float) -> void:
	await _marks(gap)
	combat.signs.rest_s = 0.0
	studio.sync_touch()

func _button() -> void:
	_finger(5, studio.touch.centre("sign"), true)
	await _frames(2)
	_finger(5, studio.touch.centre("sign"), false)
	await _frames(8)

func _play() -> void:
	studio.visible = true
	_own_cam_off()
	studio.fingers = true
	var part: String = str(opt.get("part", "toll"))
	await _start({"edge": 3.0, "quick": 4.0, "toll": 7.0}[part])
	root.disable_3d = false
	print("CLIP_START %d" % Engine.get_process_frames())
	await _frames(10)
	await _button()
	match part:
		"edge":
			for made: String in ["RISE", "CLOSE", "TURN"]:
				await _thumbs(made)
			await _frames(26)
			for _i in range(4):
				combat.trigger_tap_attack()
				await _frames(13)
			combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
			await _frames(36)
		"quick":
			for made: String in ["CLOSE", "OPEN"]:
				await _thumbs(made)
			await _frames(26)
			await _button()
			for made: String in ["ROOT", "RISE"]:
				await _thumbs(made)
			await _frames(45)
		"toll":
			for made: String in ["ROOT", "CLOSE", "TURN", "OPEN"]:
				await _thumbs(made)
			await _frames(int(30.0 * 5.6))
	print("CLIP_END %d" % Engine.get_process_frames())
