extends "res://tools/look_shots.gd"

# Short test films of single parts of the TARGET tier (Movie Maker writes them):
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 1280x720 --fixed-fps 60 --write-movie <file.avi> -s res://tools/target_clips.gd -- <dir> mode=<cloth|dash|ki> [set=slider:value+...] [arena=2]
# Prints CLIP_START / CLIP_END with the frame numbers, so tools can cut the loading time off.
var cam_from := Vector3(2.6, 0.55, 0.9) # beside the fighter, in his own directions
var cam_fov: float = 46.0
var chase: bool = false
var _seen := Vector3.ZERO

func _wait(seconds: float) -> void:
	await _frames(int(round(seconds * 60.0)))

func _frames(n: int) -> void:
	for _i in range(n):
		if chase and player != null:
			_follow()
		elif own_cam != null:
			own_cam.make_current()
		await process_frame

# The filming camera stands beside him and lets him run ahead a little.
func _follow() -> void:
	var at: Vector3 = player.global_position
	_seen = at if _seen == Vector3.ZERO else _seen.lerp(at, 0.16)
	_look_from(_seen + cam_from, _seen.lerp(at, 0.5) + Vector3(0.0, 0.05, 0.0), cam_fov, 0.0)

func _ready_scene() -> void:
	await _frames(20)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 15.0], ["ink_v2", true], ["auto_quality", false], ["quality_tier", 4.0], ["cam_view_lock", 1.0], ["perf_auto_bench", false],
			["render_scale", 1.0], ["immortal_mode", true], ["rival_hp_mult", 3.0], ["teach_seen", true]]:
		ds.tuning[kv[0]] = kv[1]
	for pair in str(opt["set"]).split("+", false):
		ds.tuning[pair.get_slice(":", 0)] = float(pair.get_slice(":", 1))
	player.apply_quality_tier()
	studio.travel_to_region(int(opt["arena"]))
	combat.ai_mode = combat.AIMode.STATIC_BAG
	studio.visible = false
	combat.seat_rival_slot(-1)
	await _frames(70)
	rival = combat.primary_rival()

func _main() -> void:
	await _ready_scene()
	match str(opt.get("mode", "cloth")):
		"cloth":
			await _cloth()
		"film":
			await _film(str(opt.get("part", "a")))
		"debris":
			await _broken()
		"ki":
			await _ki()
		"dash":
			await _dashes()
	print("CLIP_END %d" % Engine.get_process_frames())
	quit()

func _toward() -> Vector3:
	var way: Vector3 = rival.global_position - player.global_position
	way.y = 0.0
	return way.normalized()

# All directions with the game's own camera: forward, back, left, right, and the two diagonals.
func _dashes() -> void:
	await _marks(22.0)
	var first: bool = true
	for turn in [0.0, 180.0, 90.0, -90.0, 45.0, -135.0]:
		if turn != 0.0 and turn != 180.0:
			await _marks(12.0)
		if first:
			print("CLIP_START %d" % Engine.get_process_frames())
			first = false
		print("DASH %d %d" % [int(turn), Engine.get_process_frames()])
		await _wait(0.35)
		player.is_locked_on = true
		player.lock_target = rival
		player.trigger_dash(_toward().rotated(Vector3.UP, deg_to_rad(turn)))
		await _wait(1.0)

# The parts of the ten-second film; every CUT line is one shot, tools put them together: a = Gothic Eclipse, b = Ink Cathedral, c = Megastructure.
func _cut(shot: String) -> void:
	print("CUT %s %d" % [shot, Engine.get_process_frames()])

func _hold(seconds: float) -> void:
	combat.left_weave_touch_id = 77
	var began: int = Engine.get_process_frames()
	combat.magic.pick("UP")
	while float(Engine.get_process_frames() - began) / 60.0 < seconds:
		combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(Engine.get_process_frames() - began) / 60.0
		await _frames(1)
	combat.left_weave_touch_id = -1
	combat.magic.element = ""
	combat.magic.cast("fire", 1.0)

func _film(part: String) -> void:
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.data_store.tuning["vrm_blink_s"] = 9.0
	print("CLIP_START %d" % Engine.get_process_frames())
	if part == "a":
		await _marks(9.0)
		for i in range(80): # slowly past his face
			var h: Vector3 = _head()
			var ahead: Vector3 = _ahead()
			var t: float = float(i) / 80.0
			_look_from(h + ahead.rotated(Vector3.UP, deg_to_rad(lerpf(48.0, 20.0, t))) * lerpf(0.95, 0.72, t) + Vector3(0.0, lerpf(-0.18, -0.02, t), 0.0), h + Vector3(0.0, 0.01, 0.0), 30.0, lerpf(9.0, 3.0, t))
			if i == 20:
				_cut("face")
			if i == 44:
				for cloth in get_nodes_in_group("target_cloth"):
					cloth.whip(ahead * -4.0)
			await _frames(1)
		_cut("face_end")
		_own_cam_off()
		await _marks(13.0)
		await _wait(0.3)
		_cut("dash")
		player.trigger_dash(_toward())
		await _wait(0.62)
		player.is_locked_on = true
		player.lock_target = rival
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		await _wait(1.0)
		_cut("dash_end")
		await _marks(9.0)
		_look_from(Vector3(-1.9, 0.62, 2.2), Vector3(0.12, 1.15, 4.4), 50.0, 5.0) # low before him, so his face and the light show
		await _wait(0.2)
		await _hold(1.6)
		_cut("charge")
		combat.magic.cancel()
		await _wait(0.5)
	elif part == "b":
		await _marks(12.0)
		await _wait(0.3)
		_cut("side")
		player.trigger_dash(_toward().rotated(Vector3.UP, deg_to_rad(90.0)))
		await _wait(0.7)
		player.is_locked_on = true
		player.lock_target = rival
		await _hold(0.75)
		_cut("side_go")
		await _wait(0.9)
		_cut("side_end")
	else:
		await _marks(11.0)
		_look_from(Vector3(8.6, 1.3, 1.2), Vector3(0.0, 1.0, -0.6), 58.0, 0.0)
		await _wait(0.2)
		await _hold(1.75)
		_cut("blast")
		await _wait(1.3)
		_cut("blast_end")
		_own_cam_off()
		await _marks(3.0)
		_cut("last")
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		await _wait(1.3)
		_cut("last_end")

# Floor broken twice, seen from close by, then lying still.
func _broken() -> void:
	await _marks(6.0)
	player.global_position = Vector3(0.0, 1.0, 9.0)
	_look_from(Vector3(1.6, 1.15, 4.6), Vector3(0.0, 0.25, 0.6), 46.0, 0.0)
	print("CLIP_START %d" % Engine.get_process_frames())
	await _wait(0.2)
	studio.target_tier.debris.burst(Vector3(-0.2, 0.0, 1.0), Vector3.FORWARD, 1.0)
	await _wait(0.8)
	studio.target_tier.debris.burst(Vector3(1.7, 0.0, 0.0), Vector3.RIGHT, 0.8)
	await _wait(2.2)

# A tap, then the three stages of the charge, each let go at a rival who stands still. The thumb is played by the game's own fields.
func _ki() -> void:
	player.data_store.tuning["rival_hp_mult"] = 40.0
	await _marks(15.0)
	print("CLIP_START %d" % Engine.get_process_frames())
	for hold in [0.0, 0.62, 1.1, 1.75]:
		await _blast(hold, 15.0, "KI")
	cam_from = Vector3(7.5, 0.9, -3.4) # and once more from the side
	cam_fov = 58.0
	await _blast(1.75, 11.0, "SIDE")

func _blast(hold: float, gap: float, label: String) -> void:
	await _marks(gap)
	if label == "SIDE":
		_look_from(Vector3(8.6, 1.3, 1.2), Vector3(0.0, 1.0, -0.6), 58.0, 0.0)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	print("%s %.2f %d" % [label, hold, Engine.get_process_frames()])
	await _wait(0.2)
	if hold > 0.0:
		combat.left_weave_touch_id = 77
		var began: int = Engine.get_process_frames()
		combat.magic.pick("UP")
		while float(Engine.get_process_frames() - began) / 60.0 < hold:
			combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(Engine.get_process_frames() - began) / 60.0
			await _frames(1)
		combat.left_weave_touch_id = -1
	print("KI_GO %d" % Engine.get_process_frames())
	combat.magic.element = ""
	combat.magic.cast("fire", combat.magic.intensity_for(hold))
	await _wait(1.9)

func _cloth() -> void:
	await _marks(11.0)
	chase = true
	await _wait(0.4)
	print("CLIP_START %d" % Engine.get_process_frames())
	await _wait(0.8)
	player.trigger_dash(_toward())
	await _wait(1.3)
	player.trigger_dash(-_toward())
	await _wait(1.3)
	player.trigger_dash(_toward())
	await _wait(1.0)
	player.is_locked_on = true
	player.lock_target = rival
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _wait(1.9)
	for cloth in get_nodes_in_group("target_cloth"): # and a hard hit from the front
		cloth.whip(-_toward() * 9.0)
	player.play_character_anim("hit_recoil")
	await _wait(1.8)
