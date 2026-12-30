extends Node

# The living arena inside the phone app: what world_lab/play.gd does as a program of its own, as a node. F5 next place, F2 the dragon as a boss, F4 F12 the two planets, F3 the dragon looks up, F8 giant spell, F9 heal, F7 how fast it runs with
# and without the costly parts (the keys are pressed by phone_bar.gd).
const Tests := preload("res://play_all/tests.gd")
const Guest := preload("res://world_lab/guest.gd")
const PARTS: Array[String] = ["grass", "plants", "water_mirror", "clouds", "lines", "shadows", "animals"]
const FRAMES: int = 45
const ALL_WORLDS_MB: int = 7000 # a phone with less memory gets only the drowned country: the three worlds take about 1 GB of graphics memory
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
	studio.guest_place = "THE DROWNED COUNTRY" # from now on; guest.gd says it anew at every gate
	studio.combat.practice = true
	studio.combat.seat_rival_slot(-1)
	guest = Guest.new()
	if Tests.arg("drawing") == "pc": # the full drawing of the laptop, to see what the light one saves
		guest.phone = false
	guest.samples = int(Tests.arg("samples", "-1"))
	var has: int = int(OS.get_memory_info().get("physical", -1))
	guest.more = Tests.arg("more") != "0" and (has <= 0 or has / 1048576.0 > ALL_WORLDS_MB)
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
			_go(guest.place + 1)
		KEY_F2:
			_go(guest.Map.start("round"))
		KEY_F4:
			_go(guest.Map.start("planet of light"))
		KEY_F12:
			_go(guest.Map.start("planet of dark"))
		KEY_F3:
			_dragon()
		KEY_F7:
			if not busy:
				_measure()
		KEY_F8:
			var at: Vector3 = guest._rival_at()
			guest.world.hit(Vector3(at.x, 0.5, at.z), at - studio.player.global_position, 1.8, 18.0)
		KEY_F9:
			guest.world.heal()

func _go(n: int) -> void:
	if guest.alone or guest.crossing: # the boss fight and the way through a gate end by themselves
		_say("THE DRAGON FIGHTS YOU. RUN FAR AWAY TO END IT." if guest.alone else "")
		return
	if not guest.worlds.has(guest.Map.world_of(posmod(n, guest.Map.STARTS.size()))):
		_say("THIS PHONE HAS TOO LITTLE MEMORY FOR THE OTHER PLANETS")
		if n == guest.place + 1: # NEXT PLACE goes round without them
			guest.go_to(0)
		return
	guest.go_to(n)
	_say("%s   (%d of %d)" % [str(guest.Map.STARTS[guest.place][0]).to_upper(), guest.place + 1, guest.Map.STARTS.size()])

# For the speed robot: he does not walk there, he stands on the round at once and the dragon comes.
func on_the_round() -> void:
	guest.crossing = false
	guest.go_to(guest.Map.start("round"))
	await _wait(3)
	for _i in range(120): # it may still be out on a walk of its own; that ends here
		if guest.boss.on:
			break
		if guest.boss.dragon.t >= 0.0:
			guest.boss.dragon.t = -1.0
		studio.player.global_position = guest.Boss.mid() + Vector3.UP * (guest.Boss.LAND + 1.0)
		studio.player.reset_physics_interpolation()
		await get_tree().process_frame

# And his own fighter must not run back through the gate while a planet is measured.
func in_world(called: String) -> void:
	guest.go_to(guest.Map.start(called))
	guest.crossing = true # guest.gd: no gate opens meanwhile

func _say(words: String) -> void:
	if busy:
		return
	_text.text = words
	await get_tree().create_timer(3.0).timeout
	if not busy and _text.text == words:
		_text.text = ""

# The dragon comes up beside the great stair. Meanwhile the rival stands behind the player and waits, and the look is turned to the deep water.
func _dragon() -> void:
	if guest.alone or guest.crossing:
		return
	var player: Node3D = studio.player
	var combat: Node = studio.combat
	var dragon: Node3D = guest.world.flock.dragon
	for i in range(guest.Map.STARTS.size()):
		if guest.Map.STARTS[i][0] == "stair":
			guest.go_to(i)
	var here: int = guest.place
	var to := Vector2(guest.Map.DEEP.x - player.global_position.x, guest.Map.DEEP.y - player.global_position.z).normalized()
	var near: Vector2 = guest.Map.DEEP - to * 104.0 # the last shallow water before the deep
	player.global_position = Vector3(near.x, maxf(guest.world.field.at(near.x, near.y), guest.DEEPEST) + 1.0, near.y)
	player.reset_physics_interpolation()
	var rival: Node3D = guest._rival()
	if rival != null:
		rival.global_position = Vector3(near.x, player.global_position.y, near.y)
		rival.global_position -= Vector3(to.x, 0.0, to.y) * 12.0
		rival.reset_physics_interpolation()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	player.is_locked_on = false
	player.lock_target = null
	player.cam_rot_y = rad_to_deg(atan2(-to.x, -to.y)) + 11.0 # beside the player, not behind them
	player.cam_rot_x = 8.0
	await _wait(3)
	dragon.rise()
	dragon.t = maxf(0.0, (dragon._hold - 40.0) / 24.0 - 3.0) # the first seconds it is still under the water
	while guest.place == here and dragon.deep and dragon.t >= 0.0 and dragon.waits() < 1.3:
		await get_tree().process_frame
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL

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
