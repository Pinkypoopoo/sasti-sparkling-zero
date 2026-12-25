extends SceneTree

# Gate [32]: the touch layout. On nine screens (camera hole left or right, small, big, tablet, large display setting) and with every option:
# each button is at least 48 dp, nothing lies on anything else, nothing is under the hole or at the edge; the same after hundreds of random
# changes by the player and when his layout moves to another phone. Then with real touches in the game: the edit mode (drag, size, opacity,
# reset, saved, back after a restart), the moved button works where it is now and only there, a tap on a button never jumps or steers.
# And the menus, the pause menu, the result card and the PvP window: thumb-high rows inside the screen.
#   godot --headless --fixed-fps 60 --path . -s res://touch_layout_test.gd

const TouchLayout := preload("res://touch_layout.gd")
const BASE := Vector2(1152.0, 648.0)
const SCREENS: Array = [ # name, pixels, dpi, part free of the camera hole
	["Redmi Note 10 Pro", Vector2i(2400, 1080), 440, Rect2i(100, 0, 2300, 1080)],
	["the same, turned round", Vector2i(2400, 1080), 440, Rect2i(0, 0, 2300, 1080)],
	["2800x1260", Vector2i(2800, 1260), 560, Rect2i(120, 0, 2680, 1260)],
	["720p", Vector2i(1600, 720), 320, Rect2i(72, 0, 1528, 720)],
	["16:9", Vector2i(1920, 1080), 480, Rect2i(0, 0, 1920, 1080)],
	["everything large", Vector2i(2400, 1080), 540, Rect2i(100, 0, 2300, 1080)],
	["21:9", Vector2i(2520, 1080), 420, Rect2i(90, 0, 2430, 1080)],
	["tablet 4:3", Vector2i(2732, 2048), 264, Rect2i(0, 0, 2732, 2048)],
	["tablet 16:10", Vector2i(2560, 1600), 320, Rect2i(0, 0, 2560, 1600)],
]
var failures: Array[String] = []
var rng := RandomNumberGenerator.new()
var player: Node3D = null
var combat: Node = null
var studio: Control = null
var menu: Control = null
var _had: bool = false
var _saved := PackedByteArray()

func _initialize() -> void:
	_had = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	# The test phone, on a window of 1600 x 720 (_main sets it: before the first frame it does not take).
	TouchLayout.pretend = {"dpi": 293, "screen": Vector2i(1600, 720), "safe": Rect2i(67, 0, 1533, 720)}
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _main() -> void:
	rng.seed = 5
	_check_screens()
	_check_changes()
	await _frames(4)
	root.size = Vector2i(1600, 720)
	await _frames(40)
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	studio = root.find_child("DevStudio", true, false)
	menu = studio.menu
	combat.ai_mode = combat.AIMode.STATIC_BAG
	player.data_store.tuning["immortal_mode"] = true
	check(studio.get_viewport_rect().size.is_equal_approx(Vector2(1440.0, 648.0)) and absf(studio.touch.dp - 1.65) < 0.01, "the test phone's screen: %s units, %.2f of them to a dp" % [studio.get_viewport_rect().size, studio.touch.dp])
	await _check_edit()
	await _check_fight()
	await _check_menus()
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("TOUCH_LAYOUT_TEST_PASS" if failures.is_empty() else "TOUCH_LAYOUT_TEST_FAIL: %d check(s) failed" % failures.size())
	quit(0 if failures.is_empty() else 1)

# --- The rules ------------------------------------------------------------------------------------------------------------
func _tune(_key: String, fallback: float) -> float:
	return fallback

func _view_of(pixels: Vector2i) -> Vector2:
	return Vector2(pixels) / minf(float(pixels.x) / BASE.x, float(pixels.y) / BASE.y)

func _layout_on(screen: Array, options: Dictionary) -> TouchLayout:
	var out := TouchLayout.new()
	out.update(_view_of(screen[1]), {"dpi": screen[2], "screen": screen[1], "safe": screen[3]}, _tune, options)
	return out

# Everything that breaks a rule, in words.
func _faults(l: TouchLayout) -> PackedStringArray:
	var out := PackedStringArray()
	var ids: Array = l.items.keys()
	for i in range(ids.size()):
		var id: String = ids[i]
		var r: Rect2 = l.rect(id)
		if l.kind(id) != "bar" and minf(r.size.x, r.size.y) < 48.0 * l.dp - 0.05:
			out.append("%s is only %.1f dp" % [id, minf(r.size.x, r.size.y) / l.dp])
		if not l.area().grow(0.05).encloses(r):
			out.append("%s leaves the free part of the screen" % id)
		for wall in l.walls():
			if TouchLayout.clash(r, l.is_round(id), wall, false, 0.0):
				out.append("%s covers a health bar" % id)
		for k in range(i + 1, ids.size()):
			if TouchLayout.clash(r, l.is_round(id), l.rect(ids[k]), l.is_round(ids[k]), 0.0):
				out.append("%s lies on %s" % [id, ids[k]])
	return out

func _check_screens() -> void:
	var wrong := PackedStringArray()
	var smallest: float = INF
	var layouts: int = 0
	for screen in SCREENS:
		for bits in range(32):
			var l: TouchLayout = _layout_on(screen, {"split": bits & 1 != 0, "pierce": bits & 2 != 0, "clustered": bits & 4 != 0, "radar": bits & 8 == 0, "teach": bits & 16 != 0})
			layouts += 1
			for fault in _faults(l):
				wrong.append("%s, options %d: %s" % [screen[0], bits, fault])
			for id in l.items:
				if l.kind(id) != "bar":
					smallest = minf(smallest, minf(l.rect(id).size.x, l.rect(id).size.y) / l.dp)
	check(wrong.is_empty(), "%d default layouts on %d screens: all buttons 48 dp or more (smallest %.1f), none on another, none at the hole or edge%s" % [layouts, SCREENS.size(), smallest, "" if wrong.is_empty() else ": " + " | ".join(wrong.slice(0, 6))])

func _check_changes() -> void:
	var wrong := PackedStringArray()
	var changes: int = 0
	var moved: int = 0
	for screen in SCREENS:
		var l: TouchLayout = _layout_on(screen, {"split": rng.randf() < 0.3, "pierce": rng.randf() < 0.3, "clustered": false, "radar": true})
		for i in range(40):
			var ids: Array[String] = l.editable()
			var id: String = ids[rng.randi() % ids.size()]
			match rng.randi() % 4:
				0, 1:
					l.place(id, Vector2(rng.randf_range(-100.0, l.view.x + 100.0), rng.randf_range(-100.0, l.view.y + 100.0)))
				2:
					l.resize(id, rng.randf_range(-0.5, 0.5))
				3:
					l.fade(id, rng.randf_range(-0.5, 0.5))
			changes += 1
			for fault in _faults(l):
				wrong.append("%s, change %d (%s): %s" % [screen[0], i, id, fault])
		# Saved as text, read back, and taken to every other phone.
		var saved: Dictionary = TouchLayout.clean(JSON.parse_string(JSON.stringify(l.user)))
		var same: TouchLayout = _layout_on(screen, {"split": l.off.has("art"), "pierce": not l.off.has("pierce"), "radar": true})
		same.user = saved
		same.solve()
		for id in same.items:
			if not same.rect(id).is_equal_approx(l.rect(id)) and same.centre(id).distance_to(l.centre(id)) > 0.2:
				moved += 1
		for other in SCREENS:
			var there: TouchLayout = _layout_on(other, {"split": false, "pierce": true, "radar": true, "teach": true})
			there.user = saved
			there.solve()
			for fault in _faults(there):
				wrong.append("from %s to %s: %s" % [screen[0], other[0], fault])
	check(wrong.is_empty(), "%d random changes, and each result on every other screen: the rules still hold%s" % [changes, "" if wrong.is_empty() else ": " + " | ".join(wrong.slice(0, 6))])
	check(moved == 0, "a saved layout comes back as it was (%d controls elsewhere)" % moved)
	var junk: Dictionary = TouchLayout.clean({"jump": {"x": 0.5, "y": "no", "s": 9e9, "a": -3}, "nobody": {"x": 0.1, "y": 0.1}, "atk": 7, "art": {"x": 0.2, "y": 0.9}, "lock": {}})
	check(junk == {"jump": {"s": 4.0, "a": 0.0}, "art": {"x": 0.2, "y": 0.9}} and TouchLayout.clean("text").is_empty() and TouchLayout.clean(null).is_empty(), "a damaged save gives up only its damaged parts (%s)" % str(junk))

# --- Real touches ---------------------------------------------------------------------------------------------------------
func _touch(at: Vector2, down: bool, index: int = 0, lost: bool = false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = root.get_final_transform() * at
	ev.pressed = down
	ev.canceled = lost
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await _frames(2)

func _drag(from: Vector2, to: Vector2, index: int = 0) -> void:
	for i in range(1, 9):
		var ev := InputEventScreenDrag.new()
		ev.index = index
		ev.position = root.get_final_transform() * from.lerp(to, float(i) / 8.0)
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame

func _tap(at: Vector2) -> void:
	await _touch(at, true)
	await _touch(at, false)

func _press(id: String) -> void:
	var r: Rect2 = menu.button_rect(id)
	if r.size == Vector2.ZERO:
		check(false, "button '%s' is on menu page %d (%s)" % [id, menu.page, ", ".join(menu.button_ids())])
		return
	await _tap(r.get_center())

func _on_disk() -> Dictionary:
	var doc: Variant = CombatData.read_profile()
	return (doc as Dictionary).get("touch_layout", {}) if doc is Dictionary else {}

func _check_edit() -> void:
	var t: TouchLayout = studio.touch
	menu.open()
	await _frames(4)
	await _press("settings")
	await _press("touch_edit")
	check(menu.page == menu.Page.LAYOUT and not menu.edit.dragging, "SETTINGS > BUTTONS opens the edit mode")
	var home: Vector2 = t.centre("jump")
	var goal := Vector2(1330.0, 330.0)
	await _touch(home, true)
	check(menu.edit.picked == "jump", "a finger on a button picks it up")
	await _drag(home, goal)
	check(menu.edit.dragging and t.centre("jump").distance_to(goal) < 1.0 and menu.button_ids().is_empty(), "it follows the finger and the tools step aside")
	await _touch(goal, false)
	check(t.centre("jump").distance_to(goal) < 1.0 and _faults(t).is_empty() and _on_disk().has("jump"), "let go on a free place it stays there, saved at once (%s)" % str(_on_disk()))
	# On top of ATK: beside it.
	await _touch(goal, true)
	await _drag(goal, t.centre("atk"))
	check(menu.edit.in_the_way() == "atk", "over another button it says who is in the way")
	await _touch(t.centre("atk"), false)
	check(_faults(t).is_empty() and t.centre("jump").distance_to(t.centre("atk")) < 160.0, "let go on ATK it lands right beside it (%.0f units off)" % t.centre("jump").distance_to(t.centre("atk")))
	# The system takes the touch away while he drags: as if nothing had happened.
	var before: Rect2 = t.rect("jump")
	await _touch(before.get_center(), true)
	await _drag(before.get_center(), Vector2(720.0, 300.0))
	await _touch(Vector2(720.0, 300.0), false, 0, true)
	check(t.rect("jump").is_equal_approx(before), "a lost touch puts the button back")
	# Size and opacity.
	var small: float = t.rect("jump").size.x
	for i in range(3):
		await _press("edit_bigger")
	var big: float = t.rect("jump").size.x
	check(absf(big / small - 1.3) < 0.02 and _faults(t).is_empty(), "+ three times: 30 %% bigger (%.0f to %.0f units), still on nothing" % [small, big])
	for i in range(9):
		await _press("edit_smaller")
	check(absf(t.rect("jump").size.x - 48.0 * t.dp) < 0.1, "- never goes under 48 dp (%.1f)" % (t.rect("jump").size.x / t.dp))
	for i in range(6):
		await _press("edit_faint")
	check(absf(t.alpha("jump") - 0.4) < 0.01, "opacity goes down in steps of 10 %% (%.0f %%)" % (t.alpha("jump") * 100.0))
	for i in range(6):
		await _press("edit_faint")
	check(absf(t.alpha("jump") - 0.2) < 0.01, "... and stops while it can still be seen (%.0f %%)" % (t.alpha("jump") * 100.0))
	# WEAVE to the other side of the left half, ATK bigger: then the game is closed and started again.
	await _touch(t.centre("weave"), true)
	await _drag(t.centre("weave"), Vector2(330.0, 480.0))
	await _touch(Vector2(330.0, 480.0), false)
	await _tap(t.centre("atk"))
	await _press("edit_bigger")
	var kept: Dictionary = {}
	for id in t.items:
		kept[id] = [t.rect(id), t.alpha(id)]
	player.data_store.touch_layout = {}
	studio.sync_touch()
	var gone: bool = t.centre("jump").distance_to(home) < 1.0
	player.data_store.load_from_disk(player, combat)
	studio.sync_touch()
	var back: bool = true
	for id in kept:
		back = back and t.centre(id).distance_to((kept[id][0] as Rect2).get_center()) < 0.2 and is_equal_approx(t.alpha(id), kept[id][1])
	check(gone and back and (t.user as Dictionary).size() == 3, "after a restart the layout is the player's again (%s changed)" % ", ".join(PackedStringArray(t.user.keys())))
	# One button back, then all.
	menu._go(menu.Page.LAYOUT)
	await _frames(3)
	await _tap(t.centre("atk"))
	await _press("edit_reset")
	check(not t.user.has("atk") and t.user.has("weave"), "RESET puts one button back")
	await _press("edit_reset_all")
	check(t.user.is_empty() and _on_disk().is_empty() and t.centre("jump").distance_to(home) < 1.0, "RESET ALL puts all of them back, on the phone too")
	await _press("back")
	check(menu.page == menu.Page.SETTINGS, "DONE goes back to the settings")
	menu.close()
	await _frames(4)

func _check_fight() -> void:
	var t: TouchLayout = studio.touch
	combat.reset_duel()
	player.global_position = Vector3(0.0, 0.95, 8.0)
	await _frames(40)
	# A tap on every button's left and right part: it does its own thing, nobody jumps or steers.
	var stray := PackedStringArray()
	for id in ["art", "lock", "view", "menu"]:
		for share in [0.2, 0.8]:
			var r: Rect2 = t.rect(id)
			var at := Vector2(lerpf(r.position.x, r.end.x, share), r.get_center().y)
			await _touch(at, true)
			if player.left_touch_id != -1 or player.right_look_touch_id != -1 or combat.right_touch_id != -1 or combat.left_weave_touch_id != -1:
				stray.append("%s also steers" % id)
			await _touch(at, false)
			if player.velocity.y > 2.0:
				stray.append("%s also jumps" % id)
			if studio.fp_mod.p5_pause_active:
				studio.go_back()
			await _frames(3)
	check(stray.is_empty(), "a tap on ART, LOCK, VIEW or MENU does only that%s" % ("" if stray.is_empty() else ": " + ", ".join(stray)))
	# JUMP moved to the left half: it jumps there, and the old place is empty.
	var old: Vector2 = t.centre("jump")
	t.place("jump", Vector2(420.0, 500.0))
	studio.place_touch()
	await _frames(30)
	await _tap(old)
	var old_place: float = player.velocity.y
	await _frames(20)
	await _touch(t.centre("jump"), true)
	var up: float = player.velocity.y
	var steering: bool = player.left_touch_id != -1
	await _touch(t.centre("jump"), false)
	check(old_place < 1.0 and up > 3.0 and not steering, "a moved JUMP jumps where it is now and only there (%.1f / %.1f m/s)" % [old_place, up])
	await _frames(60)
	# ATK moved: the pad strikes at its new place; an open pad does not swallow the button beside it.
	t.place("atk", Vector2(1100.0, 300.0))
	t.place("jump", Vector2(1100.0, 440.0))
	studio.place_touch()
	await _frames(30)
	check(combat.right_dot_pos.distance_to(t.centre("atk")) < 0.1 and combat.is_point_in_right_dot(t.centre("atk")), "the pad's touch code follows")
	combat.right_dot_pinned = true
	await _touch(t.centre("jump"), true)
	check(combat.right_touch_id == -1 and player.velocity.y > 3.0, "a button inside the ring of an open pad stays a button")
	await _touch(t.centre("jump"), false)
	combat.right_dot_pinned = false
	t.reset()
	player.data_store.save_to_disk(player, combat)
	studio.place_touch()
	await _frames(60)

# --- Menus ----------------------------------------------------------------------------------------------------------------
func _too_small(rects: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var view: Rect2 = Rect2(Vector2.ZERO, studio.get_viewport_rect().size)
	var need: float = studio.touch.thumb() - 0.1
	var names: Array = rects.keys()
	for i in range(names.size()):
		var r: Rect2 = rects[names[i]]
		if minf(r.size.x, r.size.y) < need:
			out.append("%s %.0f dp" % [names[i], minf(r.size.x, r.size.y) / studio.touch.dp])
		if not view.encloses(r) or r.position.x < studio.touch.inset.x:
			out.append("%s off the screen" % names[i])
		for k in range(i + 1, names.size()):
			if r.grow(-0.5).intersects((rects[names[k]] as Rect2).grow(-0.5)):
				out.append("%s on %s" % [names[i], names[k]])
	return out

func _nodes(under: Node) -> Dictionary:
	var out: Dictionary = {}
	for n in under.find_children("*", "", true, false):
		if (n is Button or n is LineEdit) and (n as Control).is_visible_in_tree():
			out[str(n.get("text")) + " " + str(out.size())] = (n as Control).get_global_rect()
	return out

func _check_menus() -> void:
	# iPads in points: 11 and 13 inch, the strip at the bottom belongs to the system.
	for shape in [["20:9", Vector2i(1600, 720), 293, Rect2i(67, 0, 1533, 720)], ["16:9", Vector2i(1280, 720), 320, Rect2i(0, 0, 1280, 720)],
			["iPad 11 inch", Vector2i(1180, 820), 132, Rect2i(0, 0, 1180, 800)], ["iPad 13 inch, 4:3", Vector2i(1366, 1024), 132, Rect2i(0, 0, 1366, 1004)]]:
		root.size = shape[1]
		TouchLayout.pretend = {"dpi": shape[2], "screen": shape[1], "safe": shape[3]}
		await _frames(8) # the HUD asks the phone ten times a second
		var wrong := PackedStringArray()
		menu.intent = "fight"
		menu.open()
		for page in ["MAIN", "SETTINGS", "FEEDBACK", "PLAYER", "RIVAL", "ARENA", "QUIT", "COMPARE", "LAYOUT"]:
			menu._go(menu.Page[page])
			await _frames(3)
			var rects: Dictionary = {}
			for b in menu._buttons:
				rects[b["id"]] = b["rect"]
			for fault in _too_small(rects):
				wrong.append("%s: %s" % [page, fault])
		menu.close()
		await _frames(3)
		if not studio.fp_mod.p5_pause_active:
			studio.go_back()
		await _frames(3)
		var view: Vector2 = studio.get_viewport_rect().size
		var rows: Dictionary = {"MAIN MENU": studio.fp_mod.main_menu_rect(view), "LOOK": studio.fp_mod.look_rect(view)}
		for i in range(20):
			rows["row %d" % (i + 1)] = studio._p5_row_rect(i)
		for fault in _too_small(rows):
			wrong.append("pause: %s" % fault)
		if not studio.fp_mod.blades_fit(view) or not studio.fp_mod.blade_labels_fit(view):
			wrong.append("pause: the rows or their names do not fit")
		studio.go_back()
		await _frames(3)
		studio.fp_mod.pvp_modal.visible = true
		await _frames(4)
		for fault in _too_small(_nodes(studio.fp_mod.pvp_modal)):
			wrong.append("PvP window: %s" % fault)
		studio.fp_mod.pvp_modal.visible = false
		await _frames(3)
		for result in ["VICTORY", "DEFEAT"]:
			combat.result_state = result
			await _frames(6)
			for fault in _too_small(_nodes(studio.result_overlay)):
				wrong.append("%s: %s" % [result, fault])
			combat.reset_duel()
			await _frames(4)
		check(wrong.is_empty(), "%s: menu pages, pause menu, PvP window and result card have thumb-high buttons, none on another%s" % [shape[0], "" if wrong.is_empty() else ": " + " | ".join(wrong.slice(0, 10))])
