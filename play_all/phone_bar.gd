extends CanvasLayer

# The one button the phone app lays over a test: TEST. It opens a small page with what the laptop has on keys, how the test is played with fingers,
# how sharp the picture is, and the way back to the list. The page stands over the game, the game goes on.
const Tests := preload("res://play_all/tests.gd")
const PhoneSide := preload("res://play_all/robot/phone_side.gd")
const GameMenu := preload("res://main_menu.gd")
const BONE := Color(0.96, 0.94, 0.88)
const INK := Color(0.04, 0.03, 0.05)
const RED := Color(0.82, 0.09, 0.13)
const SHARP: Array[float] = [1.0, 0.75, 0.6]
const FIRST_SHARP: int = 1
var test: Dictionary = {}
var open: bool = false
var _reads: bool = false         # the list of the new moves lies over the page
var _pad := Control.new()
var _studio: Control = null
var _sharp: int = FIRST_SHARP
var _spots: Array = []          # [Rect2, words, what it does]
var _held: Dictionary = {}      # fingers that belong to this layer
var _hot: String = ""
var _hot_s: float = 0.0
var _going: bool = false
var _shown: bool = true         # over the whole game only while its main menu is open, never in a fight
var _slow: float = 0.0          # ms, the slowest picture of the last second
var _slow_was: float = 0.0
var _tick: float = 0.0
var _memory: int = 0           # MB

func _ready() -> void:
	name = "PhoneBar"
	layer = 125
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_draw_pad)
	add_child(_pad)

func _process(delta: float) -> void:
	var home: Node = get_parent()
	if get_index() != home.get_child_count() - 1: # the last child is the first to be asked about a finger
		home.move_child.call_deferred(self, -1)
	if _studio == null:
		_studio = home.find_child("DevStudio", true, false)
		if _studio != null:
			_settle()
	if test["id"] == "game":
		var now: bool = _studio != null and _studio.menu != null and _studio.menu.page == _studio.menu.Page.MAIN
		if now != _shown:
			_shown = now
			_pad.queue_redraw()
	_slow = maxf(_slow, delta * 1000.0)
	_tick += delta
	_hot_s = maxf(0.0, _hot_s - delta)
	if _tick >= 1.0:
		_tick = 0.0
		_slow_was = _slow
		if open:
			_memory = PhoneSide.memory()["app"]
		_slow = 0.0
	if open or _hot_s > 0.0:
		_pad.queue_redraw()

# As soon as the game stands: no first-start measuring (it would change the look of the test), no lines about keys, the picture as sharp as chosen.
func _settle() -> void:
	_studio.perf_hud.calib_pending = false
	for _i in range(24): # the test lends its own settings after 20 pictures
		await get_tree().process_frame
	if test["id"] == "game" and not FileAccess.file_exists("user://best_look"):
		var tuning: Dictionary = _studio.player.data_store.tuning
		tuning["auto_quality"] = false
		tuning["quality_tier"] = 4.0
		tuning["render_scale"] = SHARP[FIRST_SHARP]
		_studio.player.apply_quality_tier()
		_studio.player.data_store.save_to_disk(_studio.player, _studio.combat)
		FileAccess.open("user://best_look", FileAccess.WRITE).store_string("1")
	elif test["id"] != "game":
		for one: Node in get_tree().root.get_children():
			while one.get("warm") is bool and not one.get("warm"):
				await get_tree().process_frame
		_sharpen()
	for one: Node in get_tree().root.get_children():
		if one.get("_help") is Label:
			(one.get("_help") as Label).visible = false
		if one.get("help") is bool:
			one.set("help", false)

func _smooth() -> bool:
	return float(_studio.player.data_store.tuning_get("motion_fps", 60.0)) > 24.0

# The same as SETTINGS, MOTION in the game (main_menu.gd, "set_motion"). In a test it is only lent, in the whole game it is the player's own setting.
func _change_motion() -> void:
	if test["id"] == "game":
		_studio.menu.act("set_motion")
		return
	var held: bool = _smooth()
	_studio.player.data_store.borrow({"motion_fps": 24.0 if held else 60.0, "look4_hold": 15.0 if held else 0.0, "look4_timing": 0.0 if held else 1.0})

func _sharpen() -> void:
	_studio.player.data_store.borrow({"render_scale": SHARP[_sharp]})
	_studio.player.apply_render_scale()

# --- The page --------------------------------------------------------------------------------------------------------------

func _unit() -> float:
	return _pad.size.y / 648.0

func _tab() -> Rect2:
	var u: float = _unit()
	return Rect2(_pad.size.x * 0.5 + 236.0 * u, 8.0 * u, (92.0 if test["id"] != "game" else 130.0) * u, 48.0 * u)

func _page() -> Rect2:
	var u: float = _unit()
	if _ideas() != null: # beside the boss's list, which fills the left half
		return Rect2(692.0 * u, 92.0 * u, _pad.size.x - 722.0 * u, 500.0 * u)
	return Rect2(_pad.size.x * 0.5 - 420.0 * u, 92.0 * u, 840.0 * u, (minf(530.0, 230.0 + 74.0 * ceilf(_rows().size() / 3.0)) if not _reads else 530.0) * u)

func _lay_out() -> void:
	_spots = [[_tab(), "CLOSE" if open else "TEST", "tab"]] if test["id"] != "game" else ([[_tab(), "START PAGE", "back"]] if _shown else [])
	if not open:
		return
	var u: float = _unit()
	var page: Rect2 = _page()
	if _reads:
		_spots.append([Rect2(page.position + Vector2(20.0 * u, page.size.y - 72.0 * u), Vector2(page.size.x - 40.0 * u, 56.0 * u)), "BACK TO THE BUTTONS", "moves"])
		return
	var rows: Array = _rows()
	var gap: float = 14.0 * u
	var wide: float = (page.size.x - 40.0 * u - 2.0 * gap) / 3.0
	for i in range(rows.size()):
		_spots.append([Rect2(page.position + Vector2(20.0 * u + float(i % 3) * (wide + gap), 130.0 * u + floorf(i / 3.0) * 74.0 * u), Vector2(wide, 60.0 * u)), rows[i][0], rows[i][1]])
	if _ideas() != null: # the eight lines of the boss's own list
		for i in range(8):
			var w: float = (page.size.x - 40.0 * u - 3.0 * gap) / 4.0
			_spots.append([Rect2(page.position + Vector2(20.0 * u + float(i % 4) * (w + gap), 306.0 * u + floorf(i / 4.0) * 54.0 * u), Vector2(w, 46.0 * u)), str(i + 1), str(i + 1)])
	_spots.append([Rect2(page.position + Vector2(20.0 * u, page.size.y - 84.0 * u), Vector2(page.size.x - 40.0 * u, 64.0 * u)), "BACK TO THE START PAGE", "back"])

func _rows() -> Array:
	var rows: Array = []
	for one: Array in test["taps"]:
		rows.append(["FIGHTERS: " + ("DRAWN" if _drawn() else "TODAY"), "fighters"] if one[1] == "fighters" else one)
	if _studio != null:
		rows.append(["MOTION: " + ("SMOOTH" if _smooth() else "HELD"), "motion"])
	rows.append(["PICTURE %d %%" % roundi(SHARP[_sharp] * 100.0), "sharp"])
	return rows

func _drawn() -> bool: # in the new map they are drawn by themselves (sprite_lab/look4.gd)
	return _studio == null or _studio.player.data_store.tuning_bool("look4_land", true)

func _ideas() -> Node:
	var lab: Node = _with("begin_fight")
	return lab if lab != null and lab.get("hud") != null and lab.hud.menu else null

func _with(what: String) -> Node:
	for one: Node in get_tree().root.get_children():
		if one.has_method(what):
			return one
	return null

func _draw_pad() -> void:
	_lay_out()
	var u: float = _unit()
	var font: Font = ThemeDB.fallback_font
	if open:
		var page: Rect2 = _page()
		_pad.draw_rect(page, Color(INK, 0.96 if _reads else 0.9))
		_pad.draw_rect(page, Color(BONE, 0.5), false, 1.5 * u)
		_pad.draw_string(font, page.position + Vector2(20.0, 34.0) * u, str(test["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * u), BONE)
		_pad.draw_string(font, page.position + Vector2(20.0, 34.0) * u, "%d pictures a second, slowest one %d ms, memory %d MB" % [Engine.get_frames_per_second(), roundi(_slow_was), _memory], HORIZONTAL_ALIGNMENT_RIGHT, page.size.x - 40.0 * u, int(15.0 * u), Color(BONE, 0.8))
		var y: float = 62.0
		if _reads:
			var tall: float = (page.size.y / u - 150.0) / float(GameMenu.MOVE_LIST.size())
			for i in range(GameMenu.MOVE_LIST.size()):
				var at: Vector2 = page.position + Vector2(20.0, 66.0 + tall * (float(i) + 0.4)) * u
				_pad.draw_string(font, at, GameMenu.MOVE_LIST[i][0], HORIZONTAL_ALIGNMENT_LEFT, 250.0 * u, int(14.0 * u), Color(1.0, 0.45, 0.42))
				_pad.draw_string(font, at + Vector2(262.0 * u, 0.0), GameMenu.MOVE_LIST[i][1], HORIZONTAL_ALIGNMENT_LEFT, page.size.x - 300.0 * u, int(14.0 * u), BONE)
		for line in ("" if _reads else "Left thumb: run, flick = dash.  " + str(test["touch"])).split("\n"):
			_pad.draw_string(font, page.position + Vector2(20.0, y) * u, line, HORIZONTAL_ALIGNMENT_LEFT, page.size.x - 40.0 * u, int(14.5 * u), Color(BONE, 0.85))
			y += 22.0
		if _ideas() != null:
			_pad.draw_string(font, page.position + Vector2(20.0, 296.0) * u, "A number changes its line in the list:", HORIZONTAL_ALIGNMENT_LEFT, -1, int(14.5 * u), Color(BONE, 0.85))
	for one: Array in _spots:
		var r: Rect2 = one[0]
		var hot: bool = _hot_s > 0.0 and _hot == one[2]
		_pad.draw_rect(r, Color(RED, 0.85) if hot or one[2] == "back" else Color(INK, 0.62))
		_pad.draw_rect(r, Color(BONE, 0.75), false, 1.5 * u)
		_pad.draw_string(font, Vector2(r.position.x, r.get_center().y + 6.0 * u), one[1], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(16.0 * u), BONE)

# --- Fingers ---------------------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			if _held.erase(touch.index):
				get_viewport().set_input_as_handled()
			return
		if not _mine(touch.position):
			return
		_held[touch.index] = true
		get_viewport().set_input_as_handled()
		_lay_out()
		for one: Array in _spots:
			if (one[0] as Rect2).has_point(touch.position):
				_hot = one[2]
				_hot_s = 0.18
				_do(one[2])
				break
		_pad.queue_redraw()
	elif event is InputEventScreenDrag and _held.has((event as InputEventScreenDrag).index):
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and _mine((event as InputEventMouseButton).position):
		get_viewport().set_input_as_handled() # the same finger once more, dressed as a mouse
	elif event is InputEventKey and (event as InputEventKey).keycode == KEY_F10 and event.is_pressed():
		_back()

func _mine(at: Vector2) -> bool:
	return (_shown and _tab().grow(6.0 * _unit()).has_point(at)) or (open and _page().has_point(at))

func _do(what: String) -> void:
	match what:
		"tab":
			open = not open
			_memory = PhoneSide.memory()["app"]
			_reads = false
		"moves":
			_reads = not _reads
		"fighters":
			_studio.player.data_store.borrow({"look4_land": not _drawn()})
		"back":
			_back()
		"sharp":
			_sharp = (_sharp + 1) % SHARP.size()
			_sharpen()
		"motion":
			_change_motion()
		"begin_fight":
			var lab: Node = _with(what)
			if lab != null and lab.get("ready_now"):
				lab.hud.menu = false
				lab.hud.told = ""
				lab.hud.told_small = ""
				lab.begin_fight()
				open = false
		_:
			_press(what)
			if (test["id"] == "arena" or not what in ["F2", "F4"]) and _ideas() == null:
				open = false # so that one sees what it did

func _press(key: String) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = OS.find_keycode_from_string(key)
		e.physical_keycode = e.keycode
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame
	if _studio != null: # a key takes the touch buttons off the picture; this one was a finger
		_studio.fingers = true
		_studio.queue_redraw()

# Android starts the app again by itself (Godot's own ProcessPhoenix, made for this). Where that does not work the app only closes: opening it shows the list.
func _back() -> void:
	if _going:
		return
	_going = true
	print("PHONE_BACK")
	if OS.get_name() == "Android" and Engine.has_singleton("AndroidRuntime"):
		var phoenix: JavaClass = JavaClassWrapper.wrap("org.godotengine.godot.utils.ProcessPhoenix")
		if phoenix != null:
			phoenix.triggerRebirth(Engine.get_singleton("AndroidRuntime").getActivity())
			await get_tree().create_timer(2.0, true, false, true).timeout
	get_tree().quit()
