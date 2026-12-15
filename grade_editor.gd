extends VBoxContainer

# Tab 5 GRADES. Edits the live dictionary of a beat grade, so every change shows
# at once; SAVE writes it to user://grades/.

const Grade := preload("res://grade.gd")

var studio: Control = null
var current_name: String = ""
var _pick: OptionButton = null
var _show: CheckButton = null
var _rows: VBoxContainer = null
var _status: Label = null
var shot_name: String = ""
var _shot_pick: OptionButton = null
var _shot_rows: VBoxContainer = null

func setup(p_studio: Control) -> void:
	studio = p_studio
	var title := Label.new()
	title.text = "--- GRADES (data/grades): the colour cut of each fight beat ---"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(title)
	_pick = OptionButton.new()
	for grade_name in Grade.names():
		_pick.add_item(grade_name)
	_pick.item_selected.connect(func(i: int) -> void:
		current_name = _pick.get_item_text(i)
		if _show.button_pressed:
			studio.director.set_preview(current_name)
		refresh())
	add_child(_pick)
	if _pick.item_count > 0:
		current_name = _pick.get_item_text(0)
	_show = CheckButton.new()
	_show.text = "Show this grade while editing"
	_show.focus_mode = Control.FOCUS_NONE
	_show.toggled.connect(func(on: bool) -> void:
		studio.director.set_preview(current_name if on else ""))
	add_child(_show)
	var buttons := HFlowContainer.new()
	add_child(buttons)
	_button(buttons, "SAVE GRADE", save_grade)
	_button(buttons, "COPY JSON", func() -> void:
		DisplayServer.clipboard_set(JSON.stringify(current(), "\t"))
		_status.text = "Copied %s to the clipboard" % current_name)
	_status = Label.new()
	add_child(_status)
	_rows = VBoxContainer.new()
	add_child(_rows)
	refresh()
	_build_shots()

# Camera shots (data/grades/shots.json): the same live editing, with a TEST.
const SHOT_SPEC: Array = [
	["seconds", 0.2, 4.0, 0.05, "Shot length (s)"], ["roll", -30.0, 30.0, 1.0, "Roll (degrees)"],
	["fov", 0.0, 110.0, 1.0, "Field of view (0 = unchanged)"], ["dist", 0.3, 2.0, 0.05, "Distance x"],
	["height", 0.1, 2.5, 0.05, "Camera height x"], ["pitch", -60.0, 40.0, 1.0, "Pitch added (degrees)"],
	["lag", 0.0, 1.0, 0.05, "Whip lag (s)"], ["ease_in", 0.0, 1.0, 0.01, "Ease in (s)"],
	["ease_out", 0.0, 1.0, 0.01, "Ease out (s)"],
]

func _build_shots() -> void:
	var title := Label.new()
	title.text = "--- CAMERA SHOTS: strength is Tab 8 camera drama ---"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(title)
	_shot_pick = OptionButton.new()
	for key in Grade.shots():
		_shot_pick.add_item(key)
	_shot_pick.item_selected.connect(func(i: int) -> void:
		shot_name = _shot_pick.get_item_text(i)
		_refresh_shot())
	add_child(_shot_pick)
	if _shot_pick.item_count > 0:
		shot_name = _shot_pick.get_item_text(0)
	var buttons := HFlowContainer.new()
	add_child(buttons)
	_button(buttons, "TEST SHOT", func() -> void:
		studio.director.start_shot(shot_name, 0, true))
	_button(buttons, "SAVE SHOTS", func() -> void:
		_status.text = "Saved camera shots" if Grade.save_shots() else "Could not save the shots")
	_shot_rows = VBoxContainer.new()
	add_child(_shot_rows)
	_refresh_shot()

func _refresh_shot() -> void:
	for child in _shot_rows.get_children():
		_shot_rows.remove_child(child)
		child.queue_free()
	var data: Dictionary = Grade.shots().get(shot_name, {})
	for spec in SHOT_SPEC:
		_slider(_shot_rows, data, spec, float(data.get(spec[0], 0.0)), Callable())

func current() -> Dictionary:
	return Grade.load_grade(current_name)

func save_grade() -> void:
	_status.text = ("Saved " if Grade.save(current_name) else "Could not save ") + current_name

func refresh() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var data: Dictionary = current()
	if data.is_empty():
		return
	for key in Grade.COLOR_KEYS:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = {"lo": "Shadow colour", "mid": "Mid colour", "hi": "Highlight colour", "rim": "Rim colour", "tint": "Overall tint"}[key]
		label.custom_minimum_size = Vector2(230, 0)
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(120, 40)
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.edit_alpha = false
		picker.color = Grade.color(data, key)
		picker.color_changed.connect(func(c: Color) -> void:
			data[key] = "#" + c.to_html(false)
			studio.director.refresh())
		row.add_child(label)
		row.add_child(picker)
		_rows.add_child(row)
	for spec in Grade.SPEC:
		_slider(_rows, data, spec, Grade.num(data, spec[0]), func() -> void:
			studio.director.refresh())

# One labelled slider writing into data[spec[0]].
func _slider(parent: Control, data: Dictionary, spec: Array, value: float, changed: Callable) -> void:
	var key: String = spec[0]
	var box := VBoxContainer.new()
	var label := Label.new()
	var slider := HSlider.new()
	slider.min_value = float(spec[1])
	slider.max_value = float(spec[2])
	slider.step = float(spec[3])
	slider.value = value
	slider.custom_minimum_size = Vector2(0, 36)
	label.text = "%s: %s" % [spec[4], str(slider.value)]
	slider.value_changed.connect(func(v: float) -> void:
		data[key] = v
		label.text = "%s: %s" % [spec[4], str(v)]
		if changed.is_valid():
			changed.call())
	box.add_child(label)
	box.add_child(slider)
	parent.add_child(box)

func _button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 40)
	button.pressed.connect(action)
	parent.add_child(button)
