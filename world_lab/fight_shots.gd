extends "res://tools/target_clips.gd"

# The real game standing in the drowned nave: stills of Varkhen and his rival with the game's own camera and from the side.
#   env XDG_DATA_HOME=(mktemp -d) godot --path . --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy -s res://world_lab/fight_shots.gd -- <dir> [only=stand,side,...] [nave=slider:value+...]
const Guest := preload("res://world_lab/guest.gd")
var guest: Guest = null
var _rolling: bool = false
var _reel_n: int = 0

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

# nothing is drawn while nobody looks: on a machine without a graphics card that is the difference between minutes and seconds
# reel=N keeps every Nth picture instead, for ffmpeg: r_00001.jpg, r_00002.jpg ...
func _frames(n: int) -> void:
	if not _rolling:
		root.disable_3d = true
		await super._frames(n)
		return
	for _i in range(n):
		_reel_n += 1
		var kept: bool = _reel_n % int(opt["reel"]) == 0
		root.disable_3d = not kept
		await super._frames(1)
		if kept:
			await RenderingServer.frame_post_draw
			@warning_ignore("integer_division")
			root.get_texture().get_image().save_jpg("%s/r_%05d.jpg" % [out, _reel_n / int(opt["reel"])], 0.93)

func _marks(gap: float) -> void:
	_rolling = false
	await super._marks(gap)
	_rolling = opt.has("reel")

func _shot(what: String) -> void:
	if _rolling:
		@warning_ignore("integer_division")
		print("CUT %s %d" % [what, _reel_n / int(opt["reel"])])
		return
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

func _heights(what: String) -> void:
	var line: String = "FEET %s" % what
	for who in [player, guest._rival()]:
		var at: Vector3 = who.global_position
		line += "  %.2f over the ground (land %.2f, on floor %s)" % [at.y - guest.world.field.at(at.x, at.z), guest.world.field.at(at.x, at.z), who.is_on_floor() if who.has_method("is_on_floor") else "?"]
	print(line)

func _do_crater() -> void: # stand on the edge of a fresh hole, go down into it, then wade
	await _marks(4.0)
	_heights("before")
	var mid: Vector3 = (player.global_position + guest._rival_at()) * 0.5
	guest.world.hit(mid, Vector3.UP, 1.5)
	await _wait(1.6)
	_heights("after the hit")
	_look_from(Vector3(6.0, 1.9, 2.6), Vector3(0.0, 0.7, -1.6), 50.0, 0.0)
	await _frames(8)
	await _shot("crater_fresh")
	player.global_position = mid + Vector3.UP * 1.5
	await _wait(1.0)
	_heights("player in the middle")
	await _shot("crater_in")
	await _wait(9.0)
	await _shot("crater_wade")
	player.trigger_dash(_toward())
	await _wait(1.0)
	_heights("after a dash out")
	await _shot("crater_out")

func _do_miss() -> void: # a full blast that goes past the rival
	await _marks(14.0)
	combat.left_weave_touch_id = 77
	var began: int = Engine.get_process_frames()
	combat.magic.pick("UP")
	while Engine.get_process_frames() - began < 130:
		combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(Engine.get_process_frames() - began) / 60.0
		await _frames(1)
	combat.left_weave_touch_id = -1
	combat.magic.element = ""
	combat.magic.cast("fire", 1.0)
	_look_from(Vector3(6.5, 4.5, 5.5), Vector3(-6.0, 0.5, -5.0), 66.0, 0.0)
	var seen: int = 0
	for i in range(150):
		await _frames(1)
		var alive: bool = false
		for p in combat.projectiles:
			if p["timer"] > 0.0:
				alive = true
				if seen == 0: # past his shoulder
					p["vel"] = (p["vel"] as Vector3).rotated(Vector3.UP, deg_to_rad(float(opt.get("turn", "62"))))
		seen += 1 if alive else 0
		if seen == 5:
			await _shot("miss_fly")
		if seen > 0 and not alive:
			break
	print("MISS ended after %d pictures, craters %d" % [seen, guest.world.broken.craters.size()])
	await _frames(12)
	await _shot("miss_hit")
	_look_from(Vector3(6.5, 4.5, 5.5), Vector3(-6.0, 0.5, -5.0), 66.0, 0.0)
	await _wait(2.5)
	await _shot("miss_after")

func _do_eyes() -> void: # through his own eyes: at rest, in a blow, and standing in the water of a crater
	player.data_store.tuning["cam_view_lock"] = 2
	await _marks(3.0)
	_own_cam_off()
	await _wait(1.2)
	await _shot("eyes")
	combat.trigger_heavy_attack()
	await _frames(26)
	await _shot("eyes_blow")
	await _wait(1.0)
	guest.world.hit(player.global_position + _ahead() * 2.0, Vector3.UP, 1.6)
	await _wait(9.0)
	await _shot("eyes_water")
	player.data_store.tuning["cam_view_lock"] = 0

func _do_fall() -> void: # does the land hold him, whatever is done to it?
	await _marks(6.0)
	for i in range(12): # craters round his feet, their lips come up under him
		var a: float = TAU * float(i) / 12.0
		guest.world.hit(player.global_position + Vector3(cos(a), 0.0, sin(a)) * (1.0 + 0.5 * float(i % 7)), Vector3.UP, 1.7)
		await _frames(20)
	_heights("after twelve craters")
	guest.world.heal() # the land comes back up while he stands in the hole
	await _frames(30)
	_heights("after the ground is whole again")
	player.global_position.y = -2.0
	await _frames(30)
	_heights("after being put under the land")
	print("LIFTED %d" % guest.lifted)
