extends Control

# The list of all tests. A choice is written down for start.sh (SSZ_CHOICE), which starts it after this window has closed and comes back here when it ends.
const Tests := preload("res://play_all/tests.gd")
const NIGHT := Color(0.043, 0.032, 0.048)
const BONE := Color(0.93, 0.90, 0.83)
const DIM := Color(0.62, 0.58, 0.54)
const RED := Color(0.88, 0.09, 0.13)

var cards: Array[Button] = []
var phone: Node = null # phone.gd, which starts the test itself
var _robot: Button = null
var _sure_s: float = 0.0

func _ready() -> void:
	OS.low_processor_usage_mode = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var night := ColorRect.new()
	night.color = NIGHT
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(night)
	var edge := MarginContainer.new()
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		edge.add_theme_constant_override("margin_" + side, 44)
	for side in ["top", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 22)
	add_child(edge)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	edge.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := _text("PICK A TEST", 28, BONE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_text("Click one, or press 1 to 6.   In a test, F10 comes back here." if phone == null else "In a test, TEST at the top comes back here. In the game, START PAGE does.", 15, DIM))
	if phone != null:
		title.text = "SASTI SPARKLING ZERO"
		_phone_page(column)
	else:
		_grid(column)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	column.add_child(foot)
	var note: Label = _text(_last(), 14, RED if _last_failed() else DIM)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(note)
	if phone != null:
		_robot = Button.new()
		_robot.custom_minimum_size = Vector2(0.0, 52.0)
		_robot.pressed.connect(_measure)
		foot.add_child(_robot)
	var out := Button.new()
	out.text = "  QUIT (Esc)  " if phone == null else "      QUIT      "
	out.pressed.connect(get_tree().quit)
	foot.add_child(out)
	cards[_start_at()].grab_focus()
	var shot: String = Tests.arg("shot")
	if shot != "":
		_picture(shot)
	elif Tests.arg("pick") != "": # check.sh
		choose.call_deferred(int(Tests.arg("pick")) - 1)

func _grid(column: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 14)
	column.add_child(grid)
	for i in range(Tests.LIST.size()):
		var card: Button = _card(i, Tests.LIST[i])
		cards.append(card)
		grid.add_child(card)

# On a phone: the game and the new map large, the four tests small below them.
func _phone_page(column: VBoxContainer) -> void:
	var rows: Array[HBoxContainer] = []
	for share: float in [1.7, 1.0]:
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.size_flags_stretch_ratio = share
		row.add_theme_constant_override("separation", 16)
		column.add_child(row)
		rows.append(row)
	cards.resize(Tests.LIST.size())
	for i in range(Tests.LIST.size()):
		cards[i] = _card(i, Tests.LIST[i])
	for id: String in Tests.LARGE:
		for i in range(Tests.LIST.size()):
			if Tests.LIST[i]["id"] == id:
				rows[0].add_child(cards[i])
	for card in cards:
		if card.get_parent() == null:
			rows[1].add_child(card)

func _process(delta: float) -> void:
	if _robot == null:
		return
	_sure_s = maxf(0.0, _sure_s - delta)
	_robot.text = "    TAP AGAIN: IT PLAYS BY ITSELF, TOUCH IS OFF    " if _sure_s > 0.0 else "    MEASURE THE SPEED (about %d minutes)    " % phone.Robot.minutes()

func _measure() -> void:
	if _sure_s > 0.0:
		phone.measure()
	else:
		_sure_s = 4.0

func _text(words: String, tall: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size", tall)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _card(i: int, test: Dictionary) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	for look in [["normal", 0], ["hover", 2], ["pressed", 3], ["focus", 3]]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.09, 0.07, 0.09)
		box.draw_center = look[0] != "focus"
		box.border_color = RED
		box.set_border_width_all(look[1])
		b.add_theme_stylebox_override(look[0], box)
	var inside := VBoxContainer.new()
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 2)
	b.add_child(inside)
	var face := TextureRect.new()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.size_flags_vertical = Control.SIZE_EXPAND_FILL
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var file: String = "res://play_all/pictures/%s.jpg" % test["id"]
	if phone != null: # packed into the app
		face.texture = load(file)
	else:
		var picture: Image = Image.load_from_file(ProjectSettings.globalize_path(file))
		if picture != null:
			face.texture = ImageTexture.create_from_image(picture)
	inside.add_child(face)
	var large: bool = phone != null and test["id"] in Tests.LARGE
	inside.add_child(_text(" %d  %s" % [i + 1, test["name"]] if phone == null else "  " + str(test.get("title", test["name"])), 24 if large else 18, BONE))
	inside.add_child(_text("  " + str(test["line"]), 15 if large else 13, BONE))
	if phone == null:
		inside.add_child(_text("  " + str(test["keys"]), 12, DIM))
	b.pressed.connect(choose.bind(i))
	b.mouse_entered.connect(b.grab_focus)
	return b

func choose(i: int) -> void:
	if phone != null:
		phone.start(i)
		return
	var run: Array = Tests.LIST[i]["run"]
	var to: String = OS.get_environment("SSZ_CHOICE")
	if to != "":
		var f := FileAccess.open(to, FileAccess.WRITE)
		f.store_string("%s\n%s\n" % [Tests.LIST[i]["id"], "\n".join(run)])
		f.close()
	else: # started without start.sh
		OS.create_process(OS.get_executable_path(), ["--path", ProjectSettings.globalize_path("res://")] + run)
	get_tree().quit()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key: int = (event as InputEventKey).keycode
	if key == KEY_ESCAPE:
		get_tree().quit()
	for i in range(cards.size()):
		if key in [KEY_1 + i, KEY_KP_1 + i]:
			choose(i)

# SSZ_LAST is "<id> <exit code>" of the test before.
func _start_at() -> int:
	var id: String = OS.get_environment("SSZ_LAST").get_slice(" ", 0) if phone == null else phone.last()
	for i in range(Tests.LIST.size()):
		if Tests.LIST[i]["id"] == id:
			return i
	return 0 if phone == null else Tests.LIST.size() - 1 # the game

func _last_failed() -> bool:
	return OS.get_environment("SSZ_LAST").get_slice_count(" ") == 2 and OS.get_environment("SSZ_LAST").get_slice(" ", 1) != "0"

func _last() -> String:
	if _last_failed():
		return "%s stopped by itself. What it said: %s" % [Tests.LIST[_start_at()]["name"], OS.get_environment("SSZ_LOG")]
	return OS.get_environment("SSZ_VERSION") if phone == null else phone.version()

func _picture(to: String) -> void:
	OS.low_processor_usage_mode = false # else no picture is drawn while nothing moves
	for _i in range(12):
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(to)
	print("PLAY_ALL_SHOWN")
	get_tree().quit()
