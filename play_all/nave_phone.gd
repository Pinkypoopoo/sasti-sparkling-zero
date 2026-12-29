extends Node

# The living arena inside the phone app: what world_lab/play.gd does as a program of its own, as a node. F5 next place, F8 giant spell, F9 heal, F7 how fast it runs with
# and without the costly parts (the keys are pressed by phone_bar.gd).
const Tests := preload("res://play_all/tests.gd")
const Guest := preload("res://world_lab/guest.gd")
const PARTS: Array[String] = ["grass", "plants", "water_mirror", "clouds", "lines", "shadows", "animals"]
const FRAMES: int = 45
var guest: Guest = null
var studio: Control = null
var busy: bool = false
var warm: bool = false # the sharpness is this file's own until everything has been drawn once (phone_bar.gd waits)
var _text := Label.new()

func _ready() -> void:
	add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_start.call_deferred()

func _start() -> void:
	await _wait(20)
	studio = find_child("DevStudio", true, false)
	var player: Node3D = studio.player
	player.data_store.borrow({"fighter_model": 1.0, "vrm_model": 1.0, "vrm_rival_model": 15.0, "ink_v2": true, "auto_quality": false, "quality_tier": 4.0,
		"perf_auto_bench": false, "teach_seen": true})
	player.apply_quality_tier()
	studio.travel_to_region(0)
	studio.combat.practice = true
	studio.combat.seat_rival_slot(-1)
	guest = Guest.new()
	if Tests.arg("drawing") == "pc": # the full drawing of the laptop, to see what the light one saves
		guest.phone = false
	guest.samples = int(Tests.arg("samples", "-1"))
	add_child(guest)
	guest.move_in(studio)
	await guest.warm_both()
	warm = true
	studio.combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, 5.0))
	var on := CanvasLayer.new()
	on.layer = 90
	add_child(on)
	_text.add_theme_font_size_override("font_size", 16)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_text.add_theme_constant_override("outline_size", 8)
	_text.position = Vector2(60.0, 130.0)
	on.add_child(_text)

func _wait(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _unhandled_key_input(e: InputEvent) -> void:
	if guest == null or not e.is_pressed() or e.is_echo():
		return
	match (e as InputEventKey).keycode:
		KEY_F5:
			guest.go_to(guest.place + 1)
			if not busy:
				_text.text = "%s   (%d of %d)" % [str(guest.Map.STARTS[guest.place][0]).to_upper(), guest.place + 1, guest.Map.STARTS.size()]
				await get_tree().create_timer(3.0).timeout
				if not busy:
					_text.text = ""
		KEY_F7:
			if not busy:
				_measure()
		KEY_F8:
			var at: Vector3 = guest._rival_at()
			guest.world.hit(Vector3(at.x, 0.5, at.z), at - studio.player.global_position, 1.8, 18.0)
		KEY_F9:
			guest.world.heal()

# Milliseconds from picture to picture, first with everything, then with one part taken out at a time. (Phones do not tell the time of their graphics chip.)
func _measure() -> void:
	busy = true
	var was: Dictionary = guest.world.look.duplicate()
	var all: float = await _ms()
	var out: PackedStringArray = ["%s, %d x %d" % [OS.get_model_name(), get_window().size.x, get_window().size.y], "everything on: %.1f ms, %d pictures a second" % [all, roundi(1000.0 / all)]]
	for k in PARTS:
		guest.world.tune(k, 0.0)
		var ms: float = await _ms()
		out.append("without %s: %.1f ms" % [k.replace("_", " "), ms])
		guest.world.tune(k, was[k])
	print("\n".join(out))
	_text.text = "\n".join(out)
	busy = false
	await get_tree().create_timer(25.0).timeout
	if not busy:
		_text.text = ""

func _ms() -> float:
	_text.text = "measuring, please do not touch ..."
	await _wait(12)
	var from: int = Time.get_ticks_usec()
	await _wait(FRAMES)
	return float(Time.get_ticks_usec() - from) / 1000.0 / FRAMES
