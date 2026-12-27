extends "res://tools/target_clips.gd"

# The real game standing in the drowned nave: stills of Varkhen and his rival with the game's own camera and from the side.
#   env XDG_DATA_HOME=(mktemp -d) godot --path . --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy -s res://world_lab/fight_shots.gd -- <dir> [only=stand,side,...] [nave=slider:value+...]
const Guest := preload("res://world_lab/guest.gd")
var guest: Guest = null

func _main() -> void:
	opt["only"] = opt.get("only") if str(opt.get("only", "")) != "face,idle,heavy,dash,spell,wide" else "stand,side,heavy,blast"
	opt["arena"] = "0" # its lights are pale; the picture of it is hidden
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.data_store.tuning["vrm_blink_s"] = 60.0
	guest = Guest.new()
	root.add_child(guest)
	guest.move_in(studio)
	for pair in str(opt.get("nave", "")).split("+", false):
		guest.world.tune(pair.get_slice(":", 0), float(pair.get_slice(":", 1)))
	for part in str(opt["only"]).split(",", false):
		await call("_do_" + part)
		_own_cam_off()
	print("NAVE_END")
	quit()

func _frames(n: int) -> void: # nothing is drawn while nobody looks: on a machine without a graphics card that is the difference between minutes and seconds
	root.disable_3d = true
	await super._frames(n)

func _shot(what: String) -> void:
	root.disable_3d = false
	await super._frames(2)
	await _save("w_f_" + what)

func _do_stand() -> void: # the game's own shoulder camera
	await _marks(5.0)
	await _shot("stand")

func _do_side() -> void:
	await _marks(3.4)
	_look_from(Vector3(5.2, 1.0, 1.6), Vector3(0.0, 1.35, -0.2), 50.0, 0.0)
	await _frames(8)
	await _shot("side")
	_look_from(Vector3(-2.4, 0.5, -5.6), Vector3(0.3, 1.9, 0.6), 56.0, 0.0)
	await _frames(8)
	await _shot("back")

func _do_close() -> void:
	await _marks(9.0)
	var h: Vector3 = _head()
	_look_from(h + _ahead().rotated(Vector3.UP, deg_to_rad(33.0)) * 1.25 + Vector3(0.0, -0.10, 0.0), h + Vector3(0.0, -0.08, 0.0), 40.0, 0.0)
	await _frames(8)
	await _shot("close")

func _do_heavy() -> void:
	await _marks(2.4)
	var landed: Array = [false]
	var note := func(_m: int) -> void: landed[0] = true
	combat.blow_landed.connect(note)
	combat.trigger_heavy_attack()
	var after: int = 0
	for i in range(90):
		if landed[0]:
			after += 1
		await _frames(1)
		if after in [2, 12, 30]:
			await _shot("heavy_%02d" % after)
		if after > 30:
			break
	combat.blow_landed.disconnect(note)
	await _wait(1.6)
	await _shot("heavy_after")

func _do_dash() -> void:
	await _marks(16.0)
	player.trigger_dash(_toward())
	await _frames(8)
	await _shot("dash")

func _do_blast() -> void: # the longest hold, let go, and what is left of the ground
	await _marks(11.0)
	combat.left_weave_touch_id = 77
	var began: int = Engine.get_process_frames()
	combat.magic.pick("UP")
	while Engine.get_process_frames() - began < 130:
		combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(Engine.get_process_frames() - began) / 60.0
		await _frames(1)
	await _shot("blast_hold")
	combat.left_weave_touch_id = -1
	combat.magic.element = ""
	combat.magic.cast("fire", 1.0)
	var before: int = guest.world.broken.craters.size()
	var left: int = -1
	for i in range(150):
		await _frames(1)
		if left < 0 and guest.world.broken.craters.size() > before:
			left = 26
		if left == 20:
			await _shot("blast_hit")
		if left > 0:
			left -= 1
		if left == 0:
			break
	print("CRATERS %d" % guest.world.broken.craters.size())
	await _shot("blast_out")
	await _wait(2.5)
	await _shot("blast_after")
