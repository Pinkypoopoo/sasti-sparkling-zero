extends "res://tools/bot_fights.gd"

# How often each big trick is shown while a bot fights the game's own rival, in TARGET, without a picture.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . -s res://tools/trick_count.gd -- [min=5] [seed=1] [director=1]
# Prints TRICKS <minutes> <trick>:<times> ... and how the time between two of them is spread; twice = the same one again right after itself.
func _main() -> void:
	var opt: Dictionary = {"min": "5", "seed": "1", "director": "1"}
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	rng.seed = int(opt["seed"]) * 1000 + 7
	seed(int(opt["seed"]) * 77 + 5)
	for _i in range(40):
		await physics_frame
	var studio: Control = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 1.0], ["rival_hp_mult", 1.5], ["immortal_mode", false], ["cam_view_lock", 1.0], ["enemy_damage", ENEMY_DAMAGE], ["auto_quality", false], ["quality_tier", 4.0],
			["trick_director", opt["director"] == "1"]]:
		player.data_store.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	for _i in range(30):
		await physics_frame
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	var all: Array = []
	var asked: Dictionary = {}
	physics_frame.connect(func() -> void: # nothing is lost when the list is full
		while not player.tricks.shown.is_empty():
			all.append(player.tricks.shown.pop_front()))
	var from: int = Engine.get_physics_frames()
	var heavies: Array[int] = [0]
	player.heavy_contact.connect(func(_at: Vector3) -> void: heavies[0] += 1)
	var fights: int = 0
	while Engine.get_physics_frames() - from < int(float(opt["min"]) * 3600.0):
		await _fight()
		fights += 1
		for _i in range(120): # the fall is part of it
			await physics_frame
	var lost: Array = player.tricks.given.filter(func(g: Array) -> bool: return not all.any(func(a: Array) -> bool: return a[1] == g[1] and absi(int(a[0]) - int(g[0])) <= 14))
	print("  given and never drawn: ", lost.map(func(g: Array) -> String: return "%s for %s" % [g[1], g[2]]))
	var minutes: float = float(Engine.get_physics_frames() - from) / 3600.0
	var twice: int = 0
	var gaps: Array[float] = []
	for i in range(all.size()):
		asked[all[i][1]] = int(asked.get(all[i][1], 0)) + 1
		if i > 0:
			gaps.append(float(int(all[i][0]) - int(all[i - 1][0])) / 60.0)
			if all[i][1] == all[i - 1][1]:
				twice += 1
				if opt["director"] == "1":
					print("  twice: %s and %s" % [all[i - 1], all[i]])
	gaps.sort()
	var by_moment: Dictionary = {}
	for row in all:
		by_moment[row[2]] = int(by_moment.get(row[2], 0)) + 1
	print("TRICKS %s" % JSON.stringify({"minutes": snappedf(minutes, 0.1), "fights": fights, "heavy_blows": heavies[0], "all": all.size(), "by_trick": asked, "by_moment": by_moment, "twice_in_a_row": twice,
		"middle_gap_s": gaps[gaps.size() >> 1] if not gaps.is_empty() else 0.0, "longest_gap_s": gaps[-1] if not gaps.is_empty() else 0.0}))
	quit()

func _bot(dt: float) -> void: # and now and then the half swipe
	if rng.randf() < 0.002 and not combat.strike_pending() and rival.global_position.distance_to(player.global_position) < 3.0:
		combat.half.key(combat, 1 if rng.randf() < 0.5 else -1)
	super(dt)
