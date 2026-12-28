extends CanvasLayer

# F10 ends the test; start.sh then shows the list again.
# For check.sh: keys=F3:200+C:260 presses keys by itself at those pictures, shot=<file.png> after=240 saves a picture, then presses F10.
const Tests := preload("res://play_all/tests.gd")
const TOLD_S: float = 9.0
var _note := Label.new()
var _t: float = 0.0
var _n: int = 0
var _shot: String = Tests.arg("shot")

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_note.text = "F10  back to the list"
	_note.add_theme_font_size_override("font_size", 18)
	_note.add_theme_color_override("font_outline_color", Color.BLACK)
	_note.add_theme_constant_override("outline_size", 8)
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_note.offset_top = 6.0
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_note)

func _process(delta: float) -> void:
	if Input.is_physical_key_pressed(KEY_F10): # asked for, not waited for: a menu of the game may keep every key to itself
		get_tree().quit()
	_t += delta
	_note.modulate.a = clampf(TOLD_S - _t, 0.0, 1.0)
	_n += 1
	if _shot == "":
		return
	for one in Tests.arg("keys").split("+", false):
		if int(one.get_slice(":", 1)) in [_n, _n - 4]:
			_press(OS.find_keycode_from_string(one.get_slice(":", 0)), int(one.get_slice(":", 1)) == _n)
	if _n == int(Tests.arg("after", "240")):
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_shot)
		print("PLAY_ALL_SHOWN")
		_press(KEY_F10, true)

func _press(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = down
	Input.parse_input_event(e)
