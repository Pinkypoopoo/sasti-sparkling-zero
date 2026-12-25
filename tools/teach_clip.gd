extends "res://tools/teach_bot.gd"

# The teaching fight as a movie, from the first start's offer to "YOU ARE READY": a patient beginner (the bot reads each line first, makes
# two mistakes) plays it with real touches, and its fingers are painted. Needs a display; tools/teach_clip.sh runs it and packs an mp4.
#   ... -s res://tools/teach_clip.gd -- <player slot> <seconds to read a line> [folder for one still per step]

const TouchLayout := preload("res://touch_layout.gd")

class Fingers extends Control:
	var bot: SceneTree = null
	var _trail: Dictionary = {} # index: the last places
	func _process(_dt: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var bone := Color(0.97, 0.96, 0.93)
		for index in _trail.keys():
			if not bot.fingers.has(index):
				_trail.erase(index)
		for index in bot.fingers:
			var at: Vector2 = bot.fingers[index]
			if not _trail.has(index):
				_trail[index] = PackedVector2Array()
			_trail[index].append(at)
			if _trail[index].size() > 9:
				_trail[index].remove_at(0)
			if _trail[index].size() > 1:
				draw_polyline(_trail[index], Color(bone, 0.45), 16.0, true)
			draw_circle(at, 30.0, Color(bone, 0.55))
			draw_arc(at, 30.0, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 0.8), 3.0, true)

func _initialize() -> void:
	# The test phone's screen at 1600 x 720.
	TouchLayout.pretend = {"dpi": 293, "screen": Vector2i(1600, 720), "safe": Rect2i(67, 0, 1533, 720)}
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _still(folder: String, title: String) -> void:
	if folder != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/teach_%s.png" % [folder, title])

func _main() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var think: float = float(args[1]) if args.size() > 1 else 1.8
	var folder: String = args[2] if args.size() > 2 else ""
	await rest(0.6)
	find_parts()
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", float(args[0]) if args.size() > 0 else 1.0], ["auto_quality", false], ["quality_tier", 2.0], ["teach_seen", false]]:
		ds.tuning[kv[0]] = kv[1]
	ds.tuning["render_scale"] = float(ds.tier_profile(2)["scale"])
	player.apply_quality_tier()
	menu.open(menu.Page.WELCOME)
	var painted := Fingers.new()
	painted.bot = self
	painted.set_anchors_preset(Control.PRESET_FULL_RECT)
	painted.mouse_filter = Control.MOUSE_FILTER_IGNORE
	studio.add_child(painted)
	await until(func() -> bool: return not studio.arena_loading(), 20.0)
	await rest(1.0)
	print("TEACH_CLIP starts at frame %d" % Engine.get_process_frames())
	await rest(2.4)
	await _still(folder, "0_offer")
	await tap_menu("teach")
	var began: float = now_s()
	await until(func() -> bool: return teach.on and not studio.arena_loading(), 20.0)
	var steps := PackedStringArray()
	for id in ["move", "string", "string", "dodge", "dodge", "guard", "parry", "parry", "spell", "ko"]:
		await until(func() -> bool: return still_at(id), 8.0)
		var came: float = now_s()
		if teach.round_no > 0:
			await answer(id, think * 0.4) # he knows it now
			await until(func() -> bool: return not still_at(id), 6.0)
			steps.append("again %.1f s" % (now_s() - came))
			continue
		if id == "string": # a beginner: one tap, a look, then the string
			await rest(think)
			await press(RIGHT, studio.touch.centre("atk"), 0.08)
			await rest(1.3)
		elif id == "dodge": # first he is too surprised, then he presses the wrong thing
			await until(func() -> bool: return teach.hanging, 8.0)
			await _still(folder, "2_dodge")
			await rest(0.8)
			await press(RIGHT, studio.touch.centre("atk"), 0.1)
			await rest(0.6)
		if folder != "" and id != "dodge":
			await rest(0.7)
			if id == "parry":
				await until(func() -> bool: return teach.hanging, 8.0)
			await _still(folder, "%d_%s" % [["move", "string", "dodge", "guard", "parry", "spell", "ko"].find(id), id])
		await answer(id, think)
		await until(func() -> bool: return not still_at(id), 6.0)
		steps.append("%s %.1f s" % [id, now_s() - came])
	await until(func() -> bool: return teach.id() == "end", 6.0)
	await rest(1.6)
	await _still(folder, "7_end")
	await until(func() -> bool: return menu.is_open(), 8.0)
	print("TEACH_CLIP lesson took %.1f s (%s)" % [now_s() - began, ", ".join(steps)])
	await rest(1.6)
	quit(0)
