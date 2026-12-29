extends Control

# First scene of the phone app "SSZ Tests" (build_phone.sh). A phone cannot start Godot again with other words as start.sh does, so the list and the
# picked test share one start: the test takes the place of the list, and TEST > BACK TO THE LIST starts the whole app afresh (phone_bar.gd).
const Tests := preload("res://play_all/tests.gd")
const Menu := preload("res://play_all/menu.gd")
const Bar := preload("res://play_all/phone_bar.gd")
const LAST: String = "user://ssz_last_test"
var _menu: Menu = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pick: String = Tests.arg("phone_pick") # only for trying the app on a PC
	if pick != "":
		start.call_deferred(int(pick) - 1)
		return
	_menu = Menu.new()
	_menu.phone = self
	add_child(_menu)

func last() -> String:
	return FileAccess.get_file_as_string(LAST) if FileAccess.file_exists(LAST) else ""

func version() -> String:
	var build: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://build_id.json")) if FileAccess.file_exists("res://build_id.json") else null
	return "SSZ Tests, version %s, %s" % [build.get("hash", "?"), build.get("made", "")] if build is Dictionary else ""

func start(i: int) -> void:
	var test: Dictionary = Tests.LIST[i]
	var f := FileAccess.open(LAST, FileAccess.WRITE)
	if f != null:
		f.store_string(str(test["id"]))
		f.close()
	OS.low_processor_usage_mode = false # the list had it on
	if _menu != null:
		_menu.queue_free()
	Tests.heal()
	_say("LOADING\n%s" % test["name"])
	for _i in range(3): # until the word is on the screen
		await get_tree().process_frame
	var shot: PackedStringArray = OS.get_cmdline_user_args()
	var run: Array = test["run"]
	Tests.given = PackedStringArray(run.slice(run.find("--") + 1) if run.has("--") else ["open=res://play_all/nave_phone.gd"]) + shot
	var tree: SceneTree = get_tree()
	var bar := Bar.new()
	bar.test = test
	tree.root.add_child(bar)
	var what: String = Tests.arg("open")
	if what.ends_with(".gd"):
		tree.root.add_child((load(what) as GDScript).new())
		queue_free()
	else:
		tree.change_scene_to_file(what)

func _say(words: String) -> void:
	var night := ColorRect.new()
	night.color = Menu.NIGHT
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(night)
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", Menu.BONE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(l)
