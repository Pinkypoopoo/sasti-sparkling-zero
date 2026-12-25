extends VBoxContainer

# EXPRESSION MAKER (Dev Studio, tab 6): the drawn face of the TARGET tier by sliders, with a live picture of him, a name to save it under and the event of
# the fight it belongs to. Own expressions go to user://expressions.json and are read before the game's own (target_face.gd).
const TargetFace := preload("res://target_face.gd")
const GROUPS: Array = [["BROWS", ["brow_in", "brow_out", "brow_bend", "brow_weight"]], ["EYES", ["lid", "lid_slant", "low_lid"]], ["PUPILS", ["iris", "pupil", "look_x", "look_y", "glow"]],
	["MOUTH", ["open", "upper", "corner_up", "corner_out", "mouth_w", "mouth_x", "teeth_up", "teeth_low", "clench", "tongue", "sneer", "jaw"]],
	["LINES AND SHADOW", ["cheek", "cheek_line", "eye_line", "bag", "frown", "nose_line", "head_line", "shade", "vein", "sweat", "comic"]]]

var studio: Control = null
var values: Dictionary = {}
var on: bool = false
var _pick: OptionButton = null
var _name: LineEdit = null
var _event: OptionButton = null
var _note: Label = null
var _view: SubViewport = null
var _cam: Camera3D = null
var _rows: Dictionary = {}      # param -> [slider left, slider right or null]
var _quiet: bool = false

func setup(p_studio: Control) -> void:
	studio = p_studio
	name = "ExpressionMaker"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := Label.new()
	head.text = "— EXPRESSION MAKER (Varkhen on GRAPHICS: TARGET) —"
	add_child(head)
	var show_it := CheckBox.new()
	show_it.text = "Show my expression on him"
	show_it.toggled.connect(set_on)
	show_it.name = "ShowIt"
	add_child(show_it)
	var top := HBoxContainer.new()
	add_child(top)
	var frame := SubViewportContainer.new()
	frame.custom_minimum_size = Vector2(300, 300)
	frame.stretch = true
	top.add_child(frame)
	_view = SubViewport.new()
	_view.size = Vector2i(300, 300)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	frame.add_child(_view)
	_cam = Camera3D.new()
	_cam.fov = 22.0
	_view.add_child(_cam)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(side)
	_pick = _choice(side, "Start from", TargetFace.names())
	_pick.item_selected.connect(func(i: int) -> void: load_face(_pick.get_item_text(i)))
	_name = LineEdit.new()
	_name.placeholder_text = "name of the expression"
	_name.max_length = 24
	side.add_child(_name)
	var labels := PackedStringArray()
	labels.append("no event")
	for e in TargetFace.EVENTS:
		labels.append(e[1])
	_event = _choice(side, "Used for", labels)
	var save := Button.new()
	save.text = " SAVE "
	save.pressed.connect(save_face)
	side.add_child(save)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_note)
	_slider(self, "Left and right differ x", 0.0, 2.0, studio.player.data_store.tuning_get("target_face_asym", 1.0), func(v: float) -> void:
		studio.player.data_store.tuning["target_face_asym"] = v
		_push())
	for g in GROUPS:
		var title := Label.new()
		title.text = g[0]
		add_child(title)
		for param in g[1]:
			for p in TargetFace.PARAMS:
				if p[0] == param:
					_param_row(p)
	load_face("calm")

func _choice(parent: Control, text: String, items: PackedStringArray) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(90, 0)
	row.add_child(l)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in items:
		o.add_item(t)
	row.add_child(o)
	return o

func _slider(parent: Control, text: String, least: float, most: float, value: float, changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(230, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = least
	s.max_value = most
	s.step = 0.01
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(changed)
	row.add_child(s)
	return s

func _param_row(p: Array) -> void:
	var key: String = p[0]
	if not bool(p[4]):
		var one: HSlider = _slider(self, p[5], p[1], p[2], p[3], func(v: float) -> void: _moved(key, 0, v))
		one.step = 1.0 if key == "comic" else 0.01
		_rows[key] = [one, null]
		return
	var l: HSlider = _slider(self, str(p[5]) + "  his left", p[1], p[2], p[3], func(v: float) -> void: _moved(key, 0, v))
	var r: HSlider = _slider(self, "        his right", p[1], p[2], p[3], func(v: float) -> void: _moved(key, 1, v))
	_rows[key] = [l, r]

func _moved(key: String, half: int, v: float) -> void:
	if _quiet:
		return
	if (_rows[key] as Array)[1] == null:
		values[key] = snappedf(v, 0.01)
	else:
		values[key] = [snappedf((_rows[key][0] as HSlider).value, 0.01), snappedf((_rows[key][1] as HSlider).value, 0.01)]
		if half == 0 and v != (_rows[key][0] as HSlider).value:
			(values[key] as Array)[0] = snappedf(v, 0.01)
	_push()

func load_face(face_name: String) -> void:
	values = TargetFace.face(face_name).duplicate(true)
	_quiet = true
	for p in TargetFace.PARAMS:
		var v: Variant = values.get(p[0], p[3])
		var row: Array = _rows.get(p[0], [])
		if row.is_empty():
			continue
		(row[0] as HSlider).value = float((v as Array)[0]) if v is Array else float(v)
		if row[1] != null:
			(row[1] as HSlider).value = float((v as Array)[1]) if v is Array else float(v)
	_quiet = false
	_push()

func save_face() -> bool:
	var face_name: String = _name.text.strip_edges().to_lower()
	if face_name == "":
		_note.text = "Give it a name first."
		return false
	var event: String = "" if _event.selected <= 0 else str((TargetFace.EVENTS[_event.selected - 1] as Array)[0])
	if not TargetFace.save_own(face_name, values, event):
		_note.text = "Could not be saved."
		return false
	_note.text = "Saved as \"%s\"%s." % [face_name, "" if event == "" else ", shown for: " + str((TargetFace.EVENTS[_event.selected - 1] as Array)[1])]
	var known: bool = false
	for i in range(_pick.item_count):
		known = known or _pick.get_item_text(i) == face_name
	if not known:
		_pick.add_item(face_name)
	return true

func drawn_face() -> SkeletonModifier3D:
	var skel: Skeleton3D = studio.player.active_skeleton if studio != null and studio.player != null else null
	return skel.get_node_or_null("TargetFace") as SkeletonModifier3D if skel != null and is_instance_valid(skel) else null

func set_on(to: bool) -> void:
	on = to
	var face: SkeletonModifier3D = drawn_face()
	if face == null:
		_note.text = "Choose Varkhen and GRAPHICS: TARGET first." if to else ""
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_note.text = ""
	(face.get_skeleton() as Skeleton3D).process_mode = Node.PROCESS_MODE_ALWAYS if to else Node.PROCESS_MODE_INHERIT # also while the menu holds the game
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if to else SubViewport.UPDATE_DISABLED
	if not to:
		face.forced_values = {}
		face.forced = ""
	_push()

func _push() -> void:
	var face: SkeletonModifier3D = drawn_face()
	if on and face != null:
		face.forced = "own"
		face.forced_values = values

func _process(_delta: float) -> void:
	if not on or not is_visible_in_tree():
		if on and not is_visible_in_tree() and drawn_face() != null: # the menu is closed: he goes back to the fight
			(find_child("ShowIt", true, false) as CheckBox).button_pressed = false
		return
	var face: SkeletonModifier3D = drawn_face()
	if face == null:
		return
	var skel: Skeleton3D = face.get_skeleton()
	var b: int = skel.find_bone("Head")
	var at: Transform3D = skel.global_transform * skel.get_bone_global_pose(b)
	var axes: Basis = at.basis.orthonormalized() * skel.get_bone_global_rest(b).basis.orthonormalized().inverse()
	var middle: Vector3 = at.origin + Vector3(0.0, 0.08, 0.0)
	_cam.global_position = middle + (axes.z * 0.95 + axes.x * 0.28)
	_cam.look_at(middle, Vector3.UP)
