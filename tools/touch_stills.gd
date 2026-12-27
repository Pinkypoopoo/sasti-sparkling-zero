extends SceneTree

# Stills of the touch layout at the test phone's resolution (Redmi Note 10 Pro: 2400 x 1080, 440 dpi, camera hole at the left edge, painted
# in as a black disc because a PC has none): a fight with the default layout, the edit mode with a button picked and moved, settings, main
# menu, pause menu.
#   godot --audio-driver Dummy --path . --resolution 2400x1080 -s res://tools/touch_stills.gd -- <folder> [fight edit settings main pause]

const HOLE := Vector2(52.0, 540.0)
const PHONE: Dictionary = {"dpi": 440, "screen": Vector2i(2400, 1080), "safe": Rect2i(100, 0, 2300, 1080)}
var out: String = OS.get_cache_dir() + "/ssz-work/stills"
var player: Node3D = null
var combat: Node = null
var studio: Control = null

func _initialize() -> void:
	if ResourceLoader.exists("res://touch_layout.gd"): # older commits, for a "before" picture, have none
		(load("res://touch_layout.gd") as GDScript).set("pretend", PHONE)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func _shot(title: String) -> void:
	studio.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	for y in range(int(HOLE.y) - 34, int(HOLE.y) + 35):
		for x in range(int(HOLE.x) - 34, int(HOLE.x) + 35):
			if Vector2(x, y).distance_to(HOLE) <= 34.0:
				img.set_pixel(x, y, Color.BLACK)
	img.save_png("%s/%s.png" % [out, title])
	print("STILL %s/%s.png %s" % [out, title, img.get_size()])

func _main() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else out
	var wanted: PackedStringArray = args.slice(1) if args.size() > 1 else PackedStringArray(["fight", "edit", "settings", "main", "pause"])
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(2.5)
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	studio = root.find_child("DevStudio", true, false)
	if root.size != PHONE["screen"]:
		print("STILL_WARNING the window is %s, not 2400 x 1080" % root.size)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	player.data_store.tuning["cam_view_lock"] = 1 # third person
	combat.reset_duel()
	var rival: Node3D = combat.primary_rival()
	player.global_position = Vector3(0.0, 0.95, 3.2)
	rival.global_position = Vector3(0.0, 1.0, 0.0)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana * 0.62
	await _wait(1.6)
	if wanted.has("fight"):
		await _shot("touch_fight")
	if wanted.has("pause"):
		studio.go_back()
		await _wait(1.0)
		await _shot("touch_pause")
		studio.go_back()
		await _wait(0.4)
	studio.menu.open()
	await _wait(1.6)
	if wanted.has("main"):
		await _shot("touch_main")
	studio.menu.act("settings")
	await _wait(0.8)
	if wanted.has("settings"):
		await _shot("touch_settings")
	if wanted.has("edit") and studio.get("touch") != null:
		studio.menu.act("touch_edit")
		await _wait(0.8)
		studio.menu.edit.picked = "jump"
		studio.menu._edited()
		await _wait(0.3)
		await _shot("touch_edit")
	quit(0)
