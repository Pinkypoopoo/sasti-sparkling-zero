extends "res://tools/bot_fights.gd"

# A fight in the game's own camera, with its HUD and its sound, as a movie. Needs a display; tools/fight_clip.sh runs it and packs an mp4:
#   bash tools/fight_clip.sh <out.mp4> <player slot> <rival slot> <region> <seconds> <seed> [v2|current] [tier]
# Only the numbers, for many seeds, without a movie: tools/pair_view.sh.
# The bot of bot_fights.gd plays, a little braver: it parries, guards, casts and ends the fight. It steps back while the rival is up in
# the air. Prints how much of the time both fighters are in the picture, who leaves it and where, and how hard the camera moves.
# Restores the profile.

const CHEST := Vector3(0.0, 0.3, 0.0)
var _studio: Control = null
var _seen: Dictionary = {"frames": 0, "both": 0, "whole": 0, "up": 0, "down": 0, "side": 0, "behind": 0, "bar": 0, "player": 0, "shot": 0, "out": 0, "longest": 0, "top": 0.0, "turn": 0.0, "jolt": 0.0, "speed": 0.0, "arm": 0.0}
var _since_up: int = 999
var _since_vanish: int = 0
var _turn_was: float = 0.0
var _cam_was := Transform3D.IDENTITY
var _bodies_was: Array[Vector3] = []

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds: float = float(args[3])
	rng.seed = int(args[4])
	seed(int(args[4]))
	var had: bool = FileAccess.file_exists(CombatData.SAVE_PATH)
	var saved: PackedByteArray = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH) if had else PackedByteArray()
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1600, 720) # the movie's picture, the shape of the phones
	for i in range(40):
		await physics_frame
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	_studio = root.find_child("DevStudio", true, false)
	var tier: float = float(args[6]) if args.size() > 6 else 2.0
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", float(args[0])], ["vrm_rival_model", float(args[1])], ["immortal_mode", false], ["auto_quality", false], ["quality_tier", tier], ["cam_view_lock", 1], ["ink_v2", args.size() > 5 and args[5] == "v2"]]:
		ds.tuning[kv[0]] = kv[1]
	for extra in OS.get_environment("SSZ_SET").split("+", false): # SSZ_SET="key:value+key:value"
		var two: PackedStringArray = extra.split(":")
		ds.tuning[two[0]] = float(two[1])
	ds.tuning["render_scale"] = float(ds.tier_profile(int(tier))["scale"])
	player.apply_quality_tier()
	_studio.travel_to_region(int(args[2]))
	player.swap_custom_model("res://models/hero.glb")
	combat.seat_rival_slot(-1)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, 5.0))
	player.is_locked_on = true
	player.lock_target = rival
	rival.global_position = Vector3(0.0, 1.0, -2.0)
	pause_s = 0.4
	print("FIGHT_CLIP starts at frame %d" % Engine.get_process_frames())
	var heard: Dictionary = {}
	var cast_at: float = 3.5
	var ko_at: float = seconds - 3.2
	var t: float = 0.0
	while t < seconds:
		await physics_frame
		t += 1.0 / 60.0
		var s: Dictionary = combat.target_stats[rival]
		if t < ko_at:
			s["hp"] = maxf(float(s["hp"]), float(s["max_hp"]) * 0.55) # nobody goes down, and no second phase, before the end
		elif float(s["hp"]) > 60.0:
			s["hp"] = 60.0
		if combat.result_state == "" and not player.is_defeated:
			player.hp = maxf(player.hp, 300.0)
			var grounded: bool = rival.global_position.y < 2.4 and player.global_position.y < 2.2
			if t > cast_at and grounded and not combat.strike_pending() and player.state == PlayerController.MoveState.GROUND:
				cast_at = t + 6.5
				player.mana = player.max_mana
				combat.magic.cast(["fire", "air", "stone"][int(t / 6.5) % 3], 0.7)
			elif grounded:
				_bot(1.0 / 60.0)
			elif player.is_on_floor() and player.state == PlayerController.MoveState.GROUND:
				var off := Vector3(player.global_position.x - rival.global_position.x, 0.0, player.global_position.z - rival.global_position.z)
				if off.length() < 3.0:
					_walk(off.normalized() if off.length() > 0.2 else Vector3.BACK, 0.45)
		for cue in player.dash_vfx.sfx_history:
			heard[cue] = true
		_watch_view()
	var n: float = maxf(1.0, _seen["frames"])
	print("FIGHT_CLIP both in the picture %.0f%% of the time (head to foot %.0f%%), him behind his health bar %.1f%%; %d cues heard: %s; result %s" % [100.0 * _seen["both"] / n, 100.0 * _seen["whole"] / n, 100.0 * _seen["bar"] / n, heard.size(), ", ".join(heard.keys()), combat.result_state])
	print("FIGHT_CLIP view: rival over the top %.1f%%, under %.1f%%, to the side %.1f%%, behind %.1f%%; player out %.1f%%; %.1f%% of the time out during a camera shot; longest %.2f s; highest %.1f m; camera arm up to %.1f m; in juggles at most %.0f m/s, %.0f deg/s, and %.0f deg/s more or less from one picture to the next" % [
		100.0 * _seen["up"] / n, 100.0 * _seen["down"] / n, 100.0 * _seen["side"] / n, 100.0 * _seen["behind"] / n, 100.0 * _seen["player"] / n, 100.0 * _seen["shot"] / n, float(_seen["longest"]) / 60.0, _seen["top"], _seen["arm"], _seen["speed"], _seen["turn"], _seen["jolt"]])
	if had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
	quit()

# One picture: both chests inside, 20 px from the edge? Who is out, and where? How far did the lens go and turn since the last one
# (pictures in which a fighter vanished somewhere else are left out)?
func _watch_view() -> void:
	var cam: Camera3D = player.camera
	var full: Rect2 = root.get_visible_rect()
	var view: Rect2 = full.grow(-20.0)
	var me: Vector2 = cam.unproject_position(player.global_position + CHEST)
	var him: Vector2 = cam.unproject_position(rival.global_position + CHEST)
	var me_in: bool = not cam.is_position_behind(player.global_position + CHEST) and view.has_point(me)
	var him_behind: bool = cam.is_position_behind(rival.global_position + CHEST)
	var him_in: bool = not him_behind and view.has_point(him)
	_seen["frames"] += 1
	if me_in and him_in:
		_seen["both"] += 1
		_seen["out"] = 0
	else:
		_seen["out"] += 1
		_seen["longest"] = maxi(_seen["longest"], _seen["out"])
		_seen["shot"] += 1 if player.fight_director.shot_weight > 0.0 else 0
	# In the picture, but his chest is behind his own health bar (dev_studio.gd: 440 wide, down to 100 units from the top)?
	var bar := Rect2(full.size.x * 0.5 - 220.0, 0.0, 440.0, 100.0)
	_seen["bar"] += 1 if him_in and bar.has_point(him) else 0
	_seen["player"] += 0 if me_in else 1
	if him_behind:
		_seen["behind"] += 1
	elif not him_in:
		_seen["up" if him.y < view.position.y else ("down" if him.y > view.end.y else "side")] += 1
	var whole: bool = true
	for body in [player, rival]:
		for y in [-0.9, 0.85]:
			var p: Vector3 = body.global_position + Vector3(0.0, y, 0.0)
			whole = whole and not cam.is_position_behind(p) and full.has_point(cam.unproject_position(p))
	_seen["whole"] += 1 if whole else 0
	_seen["top"] = maxf(_seen["top"], rival.global_position.y)
	_seen["arm"] = maxf(_seen["arm"], player.spring_arm.spring_length)
	var now: Array[Vector3] = [player.global_position, rival.global_position]
	# How the camera moves in a juggle: from the moment he is 2.4 m up until half a second after he is down. A vanish may whip it round.
	var turn: float = rad_to_deg(cam.global_transform.basis.get_rotation_quaternion().angle_to(_cam_was.basis.get_rotation_quaternion())) * 60.0
	var speed: float = cam.global_position.distance_to(_cam_was.origin) * 60.0
	_since_up = 0 if rival.global_position.y > 2.4 else _since_up + 1
	_since_vanish = 0 if _bodies_was.is_empty() or now[0].distance_to(_bodies_was[0]) > 1.5 or now[1].distance_to(_bodies_was[1]) > 1.5 else _since_vanish + 1
	if _since_up <= 30 and _since_vanish > 30:
		if OS.get_environment("SSZ_TRACE") != "" and (turn > 420.0 or speed > 60.0):
			print("FAST %4d turn %.0f deg/s move %.0f m/s | him y %.1f st %d me y %.1f, %.0f m/s | arm %.1f of %.1f | %s" % [_seen["frames"], turn, speed, rival.global_position.y, int(combat.target_stats[rival]["ai_state"]), player.global_position.y, player.velocity.length(), player.spring_arm.get_hit_length(), player.spring_arm.spring_length, str(player.camera_pivot.rotation_degrees.round())])
		_seen["speed"] = maxf(_seen["speed"], speed)
		_seen["turn"] = maxf(_seen["turn"], turn)
		_seen["jolt"] = maxf(_seen["jolt"], absf(turn - _turn_was))
	_turn_was = turn
	if OS.get_environment("SSZ_TRACE") != "": # one line per bad picture: who is out, or a turn faster than 6 degrees a picture
		var turned: float = rad_to_deg(cam.global_transform.basis.get_rotation_quaternion().angle_to(_cam_was.basis.get_rotation_quaternion()))
		if not (me_in and him_in) or turned > 6.0:
			var flat := Vector2(rival.global_position.x - player.global_position.x, rival.global_position.z - player.global_position.z)
			var pair: Variant = player.get("_pair")
			if pair != null:
				print("TRACE      share %.2f arm %.1f -> %.1f tilt %.1f -> %.1f lens y %.1f" % [pair.share, pair.arm, pair.arm_goal, pair.tilt, pair.tilt_goal, cam.global_position.y])
			print("TRACE %4d %s%s me (%.1f, y %.1f) him (%.1f, y %.1f, vy %.1f) beside %.1f | screen %s %s | arm %.1f of %.1f pitch %.0f tilt %.0f fov %.0f turned %.0f yaw %.0f shot %.1f stop %.2f slow %.2f st %d" % [
				_seen["frames"], "" if me_in else "ME ", "" if him_in else "HIM", player.global_position.z, player.global_position.y, rival.global_position.z, rival.global_position.y, combat.target_stats[rival]["vel"].y, flat.length(),
				str(me.round()), str(him.round()), player.spring_arm.get_hit_length(), player.spring_arm.spring_length, player.camera_pivot.rotation_degrees.x, rad_to_deg(cam.rotation.x), cam.fov, turned, player.camera_pivot.rotation_degrees.y, player.fight_director.shot_weight, player.hitstop_timer, Engine.time_scale, int(combat.target_stats[rival]["ai_state"])])
	_bodies_was = now
	_cam_was = cam.global_transform
