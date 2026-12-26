extends SceneTree

# Gate [44]: the keyboard. Every key has a name, can be changed on Settings > KEYS and is kept; a key or the mouse takes the touch buttons off the
# picture, a finger brings them back.
#   godot --headless --path . --fixed-fps 60 --script res://keys_test.gd

const Keys := preload("res://keys.gd")
const TouchLayout := preload("res://touch_layout.gd")
var failures: Array[String] = []
var player: Node3D
var combat: Node
var studio: Control
var menu: Control
var _had: bool = false
var _saved := PackedByteArray()

func _initialize() -> void:
	_had = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	change_scene_to_file("res://main.tscn")
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _press(code: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code as Key
	ev.keycode = code as Key
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _type(code: int) -> void:
	_press(code, true)
	await _frames(2)
	_press(code, false)
	await _frames(2)

func _finger(at: Vector2, down: bool, device: int = 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.position = at
	ev.pressed = down
	ev.device = device
	studio._input(ev)

func _tap(id: String) -> void:
	var at: Vector2 = menu.button_rect(id).get_center()
	_finger(at, true)
	_finger(at, false)
	await _frames(2)

func _main() -> void:
	for i in range(60):
		await physics_frame
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	studio = root.find_child("DevStudio", true, false)
	menu = studio.menu
	if menu.is_open():
		menu.close()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	_names()
	_one_place()
	await _page()
	await _hands()
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("KEYS_TEST_PASS" if failures.is_empty() else "KEYS_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)

func _names() -> void:
	var seen: Dictionary = {}
	var fine: bool = true
	for a in Keys.ACTIONS:
		var events: Array[InputEvent] = InputMap.action_get_events(a[0]) if InputMap.has_action(a[0]) else []
		fine = fine and events.size() == (a[2] as Array).size()
		for code: int in a[2]:
			fine = fine and not seen.has(code) and not Keys.FIXED.has(code)
			seen[code] = true
	check(fine, "%d actions have a name and their usual keys, no key twice, none of the game's own" % Keys.ACTIONS.size())
	var binds: Dictionary = {}
	check(Keys.give(binds, "heavy", KEY_J) == "attack" and Keys.key_of(binds, "heavy") == KEY_J and Keys.key_of(binds, "attack") == KEY_K, "a taken key is exchanged: nobody is left without one")
	check(Keys.give(binds, "attack", KEY_J) == "heavy" and binds.is_empty(), "changed back, nothing is stored")
	check(Keys.give(binds, "jump", KEY_ESCAPE) == "fixed" and binds.is_empty(), "Esc cannot be taken")
	check(Keys.clean({"jump": 74.0, "nonsense": 5, "dash": "x"}).is_empty() and Keys.clean({"jump": 66.0, "dash": -3, "view": KEY_ESCAPE}) == {"jump": 66} and Keys.clean("junk").is_empty(), "a damaged save gives the usual keys, a good one is read")

# Nobody else may ask for a key of his own: it could not be changed.
func _one_place() -> void:
	var own: Array[String] = []
	var rx := RegEx.create_from_string("is_(physical_)?key_pressed\\(|physical_keycode ==|match [a-z_.]*keycode")
	for file in DirAccess.get_files_at("res://"):
		if file.ends_with(".gd") and not file.ends_with("_test.gd") and file != "keys.gd" and rx.search(FileAccess.get_file_as_string("res://" + file)) != null:
			own.append(file)
	check(own.is_empty(), "no script asks for a key by itself %s" % [own])

func _page() -> void:
	var ds: Node = player.data_store
	menu.open(menu.Page.MAIN)
	await _frames(3)
	await _tap("settings")
	check(menu.button_rect("keys").size.y > 0.0 and menu.button_rect("set_screen").size.y > 0.0, "on a PC the settings offer KEYS and FULL SCREEN")
	await _tap("keys")
	var area: Rect2 = menu._area()
	var clear: bool = true
	var ids: PackedStringArray = menu.button_ids()
	for i in range(ids.size()):
		var r: Rect2 = menu.button_rect(ids[i])
		clear = clear and area.grow(1.0).encloses(r) and r.size.y >= 30.0
		for j in range(i):
			clear = clear and not r.intersects(menu.button_rect(ids[j]))
	check(menu.page == menu.Page.KEYS and ids.size() == Keys.ACTIONS.size() + 2 and clear, "the page shows all %d, inside the screen, none over another" % Keys.ACTIONS.size())
	await _tap("key:attack")
	await _type(KEY_P)
	check(Keys.key_of(ds.key_binds, "attack") == KEY_P and menu.page == menu.Page.KEYS, "click ATTACK, press P: P attacks")
	await _tap("key:jump")
	await _type(KEY_ESCAPE)
	check(Keys.key_of(ds.key_binds, "jump") == KEY_SPACE and menu.page == menu.Page.KEYS, "Esc leaves the key as it was and stays on the page")
	await _tap("key:jump")
	await _type(KEY_T)
	check(Keys.key_of(ds.key_binds, "jump") == KEY_SPACE and menu._waits_for == "jump", "a key of the game itself is refused and it goes on waiting")
	await _type(KEY_ESCAPE)
	var kept: Dictionary = ds.key_binds.duplicate()
	ds.key_binds = {}
	ds.load_from_disk(player, combat)
	check(ds.key_binds == kept and not kept.is_empty(), "the change is in the save and comes back %s" % [ds.key_binds])
	menu.close()
	await _frames(5)
	combat.reset_duel()
	await _frames(5)
	var struck: Array[int] = []
	for code: int in [KEY_J, KEY_P]:
		combat.reset_duel()
		player.state = player.MoveState.GROUND
		await _frames(30)
		var before: int = combat.habit_tap_count
		_press(code, true)
		await _frames(3)
		struck.append(combat.habit_tap_count - before)
		_press(code, false)
		await _frames(30)
	check(struck == [0, 1], "in the fight P strikes and J does nothing %s" % [struck])
	check(not InputMap.action_has_event("attack", _event(KEY_J)) and InputMap.action_has_event("attack", _event(KEY_P)), "the old key is free")
	studio.teach.step = 3
	studio.teach.hanging = false
	Keys.give(ds.key_binds, "guard", KEY_B)
	check(str(studio.teach.line()).contains("HOLD B "), "the first lesson names the player's own key: %s" % studio.teach.line())
	studio.teach.step = 0
	menu.open(menu.Page.KEYS)
	await _frames(2)
	await _tap("keys_reset")
	check(ds.key_binds.is_empty() and InputMap.action_has_event("guard", _event(KEY_F)) and InputMap.action_has_event("guard", _event(KEY_L)), "AS THEY WERE brings all of them back")
	menu.close()
	await _frames(3)

func _event(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code as Key
	return ev

func _drawn() -> bool:
	studio.drawn_hud_layers.erase("touch_controls")
	studio.queue_redraw()
	await _frames(2)
	return studio.pads_shown()

func _hands() -> void:
	_finger(Vector2(640.0, 200.0), true)
	_finger(Vector2(640.0, 200.0), false)
	check(await _drawn(), "a finger: the touch buttons are there")
	await _type(KEY_W)
	check(not await _drawn() and is_zero_approx(studio.btn_menu.modulate.a), "a key of the game: they are gone, MENU too (Esc does it)")
	_finger(Vector2(640.0, 200.0), true, InputEvent.DEVICE_ID_EMULATION)
	_finger(Vector2(640.0, 200.0), false, InputEvent.DEVICE_ID_EMULATION)
	check(not await _drawn(), "the mouse dressed up as a finger does not bring them back")
	_finger(Vector2(640.0, 200.0), true)
	_finger(Vector2(640.0, 200.0), false)
	check(await _drawn() and studio.btn_menu.modulate.a > 0.0, "a real finger does")
	await _type(KEY_VOLUMEUP)
	check(await _drawn(), "a volume key of a phone is no keyboard")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	studio._input(click)
	check(not await _drawn(), "a mouse click: gone")
	TouchLayout.pretend = {"screen": Vector2i(2400, 1080), "safe": Rect2i(0, 0, 2400, 1080), "dpi": 395}
	_finger(Vector2(640.0, 200.0), true)
	_finger(Vector2(640.0, 200.0), false)
	studio._input(click)
	menu.open(menu.Page.SETTINGS)
	await _frames(2)
	check(await _drawn() and menu.button_rect("keys").size.y == 0.0, "a phone keeps its buttons and has no KEYS row")
	TouchLayout.pretend = {}
	menu.close()
