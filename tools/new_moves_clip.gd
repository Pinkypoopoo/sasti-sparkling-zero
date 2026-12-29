extends "res://tools/blow_clip.gd"

# The steps, the fakes up and down and the fight in the air as a movie, or as stills with every=<n> (one picture in n, into <dir>). Movie: see blow_clip.gd.
#   ... -s res://tools/new_moves_clip.gd -- <dir> [part=steps,turn,sweep,rise,air,higher,away,chase,dive] [every=4] [lens=game]
const PARTS: Array[String] = ["steps", "sweep", "rise", "air", "away", "chase", "dive", "turn"]
var _n: int = 0
var _part: String = ""

func _main() -> void:
	opt["set"] = "vrm_rival_model:1+%s" % str(opt["set"])
	opt["blow"] = "none"
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	var first: bool = true
	for part in (str(opt["part"]).split(",") if opt.has("part") else PackedStringArray(PARTS)):
		combat.ai_mode = combat.AIMode.STATIC_BAG
		await _marks({"steps": 2.4, "dive": 4.8, "turn": 3.4, "chase": 2.6}.get(part, 1.9))
		if first:
			print("CLIP_FROM %d" % Engine.get_process_frames())
		first = false
		_part = part
		_n = 0
		_mid = Vector3.INF
		_beside = ((player.global_position - rival.global_position) * Vector3(1.0, 0.0, 1.0)).normalized().rotated(Vector3.UP, deg_to_rad(72.0))
		var began: int = Engine.get_process_frames()
		await _watch(10)
		await _play(part)
		print("CLIP_BLOW %s %d %d" % [part, began, Engine.get_process_frames()])
	print("CLIP_TO %d" % Engine.get_process_frames())
	quit()

func _play(part: String) -> void:
	var s: Dictionary = combat.target_stats[rival]
	match part:
		"steps":
			for i in range(3):
				player.steps.back(player)
				await _watch([20, 24, 70][i])
		"turn":
			player.steps.turn(player)
			await _watch(45)
			player.steps.turn(player)
			await _watch(45)
		"sweep", "rise":
			combat.half.key_level(combat, -1 if part == "sweep" else 1)
			await _watch(125 if part == "sweep" else 60)
		"air", "higher", "away":
			combat.trigger_fast_swipe(Vector2.UP, 700.0)
			await _watch(20)
			if part != "air":
				combat.trigger_tap_attack()
				await _watch(16)
				combat.trigger_fast_swipe(Vector2.UP if part == "higher" else Vector2.LEFT, 700.0)
			else:
				for _i in range(4):
					combat.trigger_tap_attack()
					await _watch(15)
			await _watch(110)
		"chase":
			rival.global_position.y = 1.3
			s["vel"] = Vector3(0.0, 13.0, 0.0)
			s["ai_state"] = combat.AIState.LAUNCHED
			s["state_timer"] = 1.3
			await _watch(14)
			player._trigger_jump()
			await _watch(18)
			combat.trigger_tap_attack()
			await _watch(16)
			combat.trigger_fast_swipe(Vector2.DOWN, 700.0)
			await _watch(100)
		"dive":
			player._trigger_jump()
			await _watch(18)
			combat.trigger_tap_attack()
			await _watch(75)

func _watch(frames: int) -> void:
	for _i in range(frames):
		if opt.get("lens", "side") == "side":
			await super(1)
		else:
			_lens(str(opt["lens"]))
			await process_frame
		_n += 1
		if opt.has("every") and _n % int(opt["every"]) == 0:
			root.get_texture().get_image().save_jpg("%s/%s_%03d.jpg" % [OS.get_cmdline_user_args()[0], _part, _n], 0.85)
