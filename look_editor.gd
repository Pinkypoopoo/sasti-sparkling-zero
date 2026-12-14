extends VBoxContainer

# Tab 5 LOOK EDITOR. Edits the live dictionary of a look, so every change shows
# at once; SAVE writes it to user://looks/.

const LookLibrary := preload("res://look_library.gd")
const BAKED_KEYS: Array[String] = ["sun_azimuth", "sun_elevation", "floor_pattern"]

var director: Node = null
var slot: String = "region_0"
var _slot_pick: OptionButton = null
var _look_pick: OptionButton = null
var _name_edit: LineEdit = null
var _rows: VBoxContainer = null
var _status: Label = null

func setup(p_director: Node) -> void:
	director = p_director
	var title := Label.new()
	title.text = "--- LOOK EDITOR (data/looks) ---"
	add_child(title)
	_slot_pick = OptionButton.new()
	for s in LookLibrary.SLOTS:
		_slot_pick.add_item(s)
	_slot_pick.item_selected.connect(func(i: int) -> void:
		slot = LookLibrary.SLOTS[i]
		refresh())
	_add_labelled("Edit the look of", _slot_pick)
	_look_pick = OptionButton.new()
	_look_pick.item_selected.connect(func(i: int) -> void:
		LookLibrary.assign(slot, _look_pick.get_item_text(i))
		_live(true)
		refresh())
	_add_labelled("Uses look", _look_pick)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "new look name"
	add_child(_name_edit)
	var buttons := HFlowContainer.new()
	add_child(buttons)
	_button(buttons, "SAVE", save_look)
	_button(buttons, "SAVE AS", func() -> void: _copy_to(true))
	_button(buttons, "DUPLICATE", func() -> void: _copy_to(false))
	_button(buttons, "COPY JSON", func() -> void:
		DisplayServer.clipboard_set(JSON.stringify(current(), "\t"))
		_status.text = "Copied %s to the clipboard" % current_name())
	_status = Label.new()
	add_child(_status)
	_rows = VBoxContainer.new()
	add_child(_rows)
	refresh()

func current_name() -> String:
	return LookLibrary.assigned(slot)

func current() -> Dictionary:
	return LookLibrary.load_look(current_name())

func save_look() -> void:
	_status.text = ("Saved " if LookLibrary.save(current_name(), current()) else "Could not save ") + current_name()

# SAVE AS moves this slot to the new copy; DUPLICATE only makes the copy.
func _copy_to(switch_slot: bool) -> void:
	var made: String = LookLibrary.duplicate_look(current_name(), _name_edit.text)
	if switch_slot:
		LookLibrary.assign(slot, made)
		_live(true)
	_status.text = "Created " + made
	refresh()

func refresh() -> void:
	_look_pick.clear()
	for look_name in LookLibrary.names():
		var character: bool = LookLibrary.load_look(look_name).has("char_rim_color")
		if character == LookLibrary.is_character_slot(slot):
			_look_pick.add_item(look_name)
			if look_name == current_name():
				_look_pick.select(_look_pick.item_count - 1)
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var data: Dictionary = current()
	for spec in LookLibrary.spec_for(slot):
		var key: String = spec[0]
		if is_equal_approx(float(spec[1]), float(spec[2])):
			var picker := ColorPickerButton.new()
			picker.custom_minimum_size = Vector2(120, 40)
			picker.edit_alpha = false
			picker.color = LookLibrary.color(data, key)
			picker.color_changed.connect(func(c: Color) -> void:
				data[key] = "#" + c.to_html(false)
				_live(false))
			_add_labelled(str(spec[4]), picker, _rows)
			continue
		var box := VBoxContainer.new()
		var label := Label.new()
		var slider := HSlider.new()
		slider.min_value = float(spec[1])
		slider.max_value = float(spec[2])
		slider.step = float(spec[3])
		slider.value = LookLibrary.num(data, key, slider.min_value)
		slider.custom_minimum_size = Vector2(0, 36)
		label.text = "%s: %s" % [spec[4], str(slider.value)]
		slider.value_changed.connect(func(v: float) -> void:
			data[key] = v
			label.text = "%s: %s" % [spec[4], str(v)]
			_live(false))
		if BAKED_KEYS.has(key):
			slider.drag_ended.connect(func(_changed: bool) -> void: director.rebake())
		box.add_child(label)
		box.add_child(slider)
		_rows.add_child(box)

func _live(rebake: bool) -> void:
	director.apply()
	if rebake:
		director.rebake()

func _add_labelled(text: String, control: Control, parent: Control = self) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(230, 0)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)
	parent.add_child(row)

func _button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(110, 40)
	button.pressed.connect(action)
	parent.add_child(button)
