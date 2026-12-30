extends SceneTree

# Play the real game inside the drowned nave (world_lab/play.sh starts it). TARGET look, Varkhen against his usual rival.
#   F6 sliders   F7 measure what every part costs   F8 a giant spell where the rival stands   F9 heal the arena   F5 on to the next place (eight places; place=N starts there, phone=1 = the light way of drawing)
const Guest := preload("res://world_lab/guest.gd")
const LIMITS: Dictionary = {"grass": [0.0, 1.0, 0.05], "grass_high": [0.3, 1.6, 0.05], "plants": [0.0, 1.0, 0.05], "wind": [0.0, 2.0, 0.05], "wind_fps": [0.0, 60.0, 6.0], "water_mirror": [0.0, 1.0, 0.1], "ripples": [0.0, 2.0, 0.1],
	"clouds": [0.0, 1.1, 0.05], "mist": [0.0, 1.5, 0.05], "lines": [0.0, 2.0, 0.1], "soft": [0.0, 1.0, 0.1], "shadows": [0.0, 2.0, 1.0], "animals": [0.0, 1.0, 1.0], "debris": [0.0, 1.0, 0.1], "craters": [0.0, 1.0, 1.0], "dust": [0.0, 1.0, 0.1], "page": [0.0, 1.0, 1.0], "sound": [0.0, 1.0, 0.05]}
const COSTLY: Array[String] = ["grass", "plants", "water_mirror", "clouds", "lines", "shadows", "animals"]
var opt: Dictionary = {"worlds": "1", "dragon": "1", "rival": "15", "bench": "0", "frames": "80", "stand_still": "0", "place": "0", "phone": "", "samples": "-1", "warm": "1"}
var guest: Guest = null
var studio: Control = null
var layer: CanvasLayer = null
var text: Label = null
var panel: PanelContainer = null
var sliders: Dictionary = {}
var busy: bool = false
var ready: bool = false          # the loading is over

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.substr(a.find("=") + 1)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _wait(n: int) -> void:
	for _i in range(n):
		await process_frame

func _main() -> void:
	await _wait(20)
	studio = root.find_child("DevStudio", true, false)
	var player: Node3D = studio.player
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", float(opt["rival"])], ["ink_v2", true], ["auto_quality", false], ["quality_tier", 4.0], ["perf_auto_bench", false], ["render_scale", 1.0], ["teach_seen", true]]:
		ds.borrow({kv[0]: kv[1]})
	player.apply_quality_tier()
	studio.travel_to_region(0)
	studio.combat.seat_rival_slot(-1)
	guest = Guest.new()
	guest.fierce = opt["dragon"] != "0"
	guest.more = opt["worlds"] != "0" # worlds=0: only the living country, without the two planets
	if opt["phone"] != "":
		guest.phone = opt["phone"] == "1"
	guest.samples = int(opt["samples"])
	root.add_child(guest)
	guest.move_in(studio)
	if opt["warm"] == "1":
		await guest.warm_both()
	ready = true
	_build_panel()
	studio.combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, 5.0))
	if int(opt["place"]) != 0:
		guest.go_to(int(opt["place"]))
	if opt["stand_still"] == "1" or opt["bench"] == "1":
		studio.combat.ai_mode = studio.combat.AIMode.STATIC_BAG
	if opt["bench"] == "1":
		await _wait(int(opt["frames"]) * 2)
		await _measure()
		quit()

func _build_panel() -> void:
	layer = CanvasLayer.new()
	layer.layer = 90
	root.add_child(layer)
	panel = PanelContainer.new()
	panel.position = Vector2(20, 60)
	panel.visible = false
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	for k in guest.world.look:
		var row := HBoxContainer.new()
		var name_tag := Label.new()
		name_tag.text = k
		name_tag.custom_minimum_size.x = 130.0
		var s := HSlider.new()
		s.custom_minimum_size = Vector2(230.0, 22.0)
		s.focus_mode = Control.FOCUS_NONE
		s.min_value = LIMITS[k][0]
		s.max_value = LIMITS[k][1]
		s.step = LIMITS[k][2]
		s.value = guest.world.look[k]
		var shown := Label.new()
		shown.text = str(s.value)
		s.value_changed.connect(func(v: float) -> void:
			guest.world.tune(k, v)
			shown.text = str(snappedf(v, 0.01)))
		for c in [name_tag, s, shown]:
			row.add_child(c)
		box.add_child(row)
		sliders[k] = s
	text = Label.new()
	text.position = Vector2(20, 24)
	text.add_theme_color_override("font_outline_color", Color.BLACK)
	text.add_theme_constant_override("outline_size", 6)
	text.text = "F5 next place   F6 sliders   F7 measure   F8 giant spell   F9 heal"
	layer.add_child(text)
	create_timer(9.0).timeout.connect(func() -> void: text.text = "" if not busy else text.text)
	root.window_input.connect(_on_key)

func _on_key(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	match (e as InputEventKey).keycode:
		KEY_F5:
			guest.go_to(guest.place + 1)
			text.text = "%s   (%d of %d)" % [guest.Map.STARTS[guest.place][0], guest.place + 1, guest.Map.STARTS.size()]
			create_timer(3.0).timeout.connect(func() -> void: text.text = "" if not busy else text.text)
		KEY_F6:
			panel.visible = not panel.visible
			if panel.visible:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		KEY_F7:
			if not busy:
				_measure()
		KEY_F8:
			var at: Vector3 = guest._rival_at()
			guest.world.hit(Vector3(at.x, 0.5, at.z), at - studio.player.global_position, 1.8, 18.0)
		KEY_F9:
			guest.world.heal()

# How many milliseconds of the graphics card every part takes: once with everything, then with one part taken out at a time.
func _measure() -> void:
	busy = true
	var rid: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var was: Dictionary = guest.world.look.duplicate()
	var out := PackedStringArray(["Drowned nave, %s, %s" % [root.size, RenderingServer.get_video_adapter_name()]])
	var all: float = await _gpu_ms(rid)
	out.append("everything on: %.2f ms on the graphics card, %.2f ms on the processor, %d fps" % [all, RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(), Engine.get_frames_per_second()])
	for k in COSTLY:
		guest.world.tune(k, 0.0)
		var ms: float = await _gpu_ms(rid)
		out.append("%-13s %5.2f ms" % [k, all - ms])
		guest.world.tune(k, was[k])
	guest.world.visible = false
	out.append("the arena as a whole: %.2f ms" % (all - await _gpu_ms(rid)))
	guest.world.visible = true
	RenderingServer.viewport_set_measure_render_time(rid, false)
	var path: String = OS.get_environment("NAVE_REPORT") if OS.has_environment("NAVE_REPORT") else "user://nave_cost.txt"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(out) + "\n")
	print("\n".join(out))
	text.text = "\n".join(out) + "\n(saved: %s)" % path
	busy = false

func _gpu_ms(rid: RID) -> float:
	text.text = "measuring, please leave the game alone ..."
	var n: int = int(opt["frames"])
	@warning_ignore("integer_division")
	await _wait(n / 3)
	var all: Array[float] = []
	for i in range(n):
		await process_frame
		all.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	all.sort()
	@warning_ignore("integer_division")
	return all[n / 2]
