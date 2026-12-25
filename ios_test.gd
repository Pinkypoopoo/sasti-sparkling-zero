extends SceneTree

# Gate [34]: the game acts as an iPad (SSZ_PRETEND_OS=iOS, see device.gd). What was made for Android must do nothing there: nothing vibrates,
# no patch is looked for, offered or named, results go where an iPad app may write, and no row is shown that would do nothing. Every check
# is made as Android too, so a check that can never fail would show.
#   godot --headless --path . -s res://ios_test.gd

const AutoBench := preload("res://auto_bench.gd")
const Device := preload("res://device.gd")
const DisplayRefresh := preload("res://display_refresh.gd")
const Ota := preload("res://ota.gd")

var failures: Array[String] = []
var studio: Control = null
var menu: Control = null
var player: Node3D = null
var _kept: Dictionary = {}

func _initialize() -> void:
	for path in [CombatData.SAVE_PATH, CombatData.SAVE_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			_kept[path] = FileAccess.get_file_as_bytes(path)
	Ota.state_path = "user://ota_gate_state.json"
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end and not cond.call():
		await process_frame
	return bool(cond.call())

func _act_as(system: String) -> void:
	OS.set_environment("SSZ_PRETEND_OS", system)

func _main() -> void:
	# A patch lies ready, as if somebody had copied a phone's folder over: it must be neither used nor named.
	var state: Dictionary = Ota.default_state()
	state["active"] = {"commit": "patch11", "seq": 999999, "file": "none.pck", "sha256": "0", "size": 1, "base": ""}
	Ota.save_state(state)
	_act_as("iOS")
	change_scene_to_file("res://boot.tscn")
	var up: bool = await _until(func() -> bool: return current_scene != null and current_scene.has_node("DevStudio") and current_scene.get_node("DevStudio").is_node_ready(), 20.0)
	check(up and Device.ios(), "the boot scene starts the game on an iPad")
	if not up:
		return _end()
	studio = current_scene.get_node("DevStudio")
	menu = studio.menu
	player = studio.player
	check(await _until(func() -> bool: return menu.is_open(), 5.0), "and opens the menu")
	check(not Ota.enabled() and not Engine.has_singleton("AndroidRuntime") and not DisplayRefresh.request(120.0), "no patch is asked for at the start, no screen mode of Android's")
	check(str(studio.build_label.text).begins_with("ipa ") and not "patch11" in str(studio.build_label.text), "the label in the corner says ipa (%s)" % studio.build_label.text)
	check(_felt() == 0, "hits, parry and KO ask for no vibration")
	check(AutoBench.save_dir() == "user://ssz_bench" and DirAccess.make_dir_recursive_absolute(AutoBench.save_dir()) == OK, "benchmark results go into the app's own folder")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AutoBench.save_dir()))
	var row: PackedStringArray = _update_row()
	check(row.size() == 1 and "IPA" in row[0] and not "apk" in row[0].to_lower(), "the developer tab has no update buttons, only words (%s)" % " | ".join(row))
	var auto_text: String = str(CombatData.TUNING_BOOLS["auto_update"])
	var switches: Array[Node] = studio.dev_panel.find_children("*", "CheckBox", true, false)
	check(switches.size() > 50 and not switches.any(func(c: Node) -> bool: return str(c.get("text")) == auto_text), "nor the switch for automatic updates")
	await _pages(false)
	check(menu.page == menu.Page.MAIN, "back on the main page asks nothing: no app may close itself there")

	_act_as("")
	check(not Device.ios() and _felt() > 0 and Ota.build_label(Ota.apk_build(), Ota.load_state()).begins_with("apk ") and AutoBench.save_dir() != "user://ssz_bench" and _update_row().size() == 3,
		"as before everywhere else: vibration, apk label, update buttons")
	await _pages(true)
	check(menu.page == menu.Page.QUIT, "and back asks before quitting")
	_end()

# The rows an iPad must not show, and the ones it must.
func _pages(android: bool) -> void:
	menu._go(menu.Page.SETTINGS)
	await _frames(2)
	var settings: PackedStringArray = menu.button_ids()
	menu._go(menu.Page.MAIN)
	await _frames(2)
	var main: PackedStringArray = menu.button_ids()
	check(settings.has("set_haptics") == android and main.has("quit") == android and settings.has("touch_edit") and settings.has("back") and main.has("settings") and main.has("fight"),
		"%s: VIBRATION and QUIT are %s (%s / %s)" % ["Android" if android else "iPad", "there" if android else "gone", ", ".join(main), ", ".join(settings)])
	menu.back()
	await _frames(2)

# How many times the phone is asked to vibrate for one blow of each kind.
func _felt() -> int:
	var asked: Array[int] = []
	var h: RefCounted = player.haptics
	var real: Callable = h.vibrate
	h.vibrate = func(ms: int, _strength: float) -> void: asked.append(ms)
	var was: bool = player.data_store.tuning_bool("haptics_enabled", true)
	player.data_store.tuning["haptics_enabled"] = true
	var t: int = Time.get_ticks_msec() + 100000
	for kind in ["light", "heavy", "parry", "ko"]:
		t += 1000
		h.play(kind, player.data_store, t)
		h.tick(t + 50)
	player.data_store.tuning["haptics_enabled"] = was
	h.vibrate = real
	h._ends_ms = 0
	h._beats.clear()
	return asked.size()

func _update_row() -> PackedStringArray:
	var box := VBoxContainer.new()
	var shown: Label = studio.ota_status
	studio._add_ota_row(box)
	studio.ota_status = shown
	var out := PackedStringArray()
	for n in box.find_children("*", "", true, false):
		if n is Label or n is Button:
			out.append(str(n.get("text")))
	box.free()
	return out

func _end() -> void:
	if FileAccess.file_exists(Ota.state_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Ota.state_path))
	for path in [CombatData.SAVE_PATH, CombatData.SAVE_PATH + ".bak"]:
		if _kept.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_kept[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("IOS_TEST_PASS" if failures.is_empty() else "IOS_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)
