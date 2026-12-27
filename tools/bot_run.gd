extends "res://tools/bot_fights.gd"

# Balance of the five-fight run: the bot of bot_fights.gd plays whole runs and picks its bonuses at random.
#   godot --headless --fixed-fps 60 --path . -s res://tools/bot_run.gd -- <easy|normal|hard> <runs> <seed> [tier = 0] [slider=value ...]
# Tier 4 = TARGET: there a heavy blow throws the rival some metres away; its part of the HUD keeps running, the rest is switched off.
# Prints one RUN line per run. tools/bot_runs.sh plays 20 per level and prints the table. The bot does not learn and hardly parries: a person who has
# played for an hour should do better, a beginner worse.

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var level: String = args[0]
	var tier: float = float(args[3]) if args.size() > 3 else 0.0
	for i in range(40):
		await physics_frame
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["immortal_mode", false], ["cam_view_lock", 1], ["fx_blood_level", 0.0], ["a5_debris", 0.0], ["auto_quality", false], ["quality_tier", tier]]:
		ds.tuning[kv[0]] = kv[1]
	for i in range(4, args.size()):
		ds.tuning[args[i].get_slice("=", 0)] = float(args[i].get_slice("=", 1))
	player.apply_quality_tier()
	var hud: Control = root.find_child("DevStudio", true, false)
	if tier > 3.5:
		for i in range(40):
			await physics_frame
	hud.visible = false
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	if tier > 3.5:
		hud.target_tier.process_mode = Node.PROCESS_MODE_PAUSABLE
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	var run: Node = hud.run
	rival = combat.primary_rival()
	for n in range(int(args[1])):
		var run_seed: int = int(args[2]) + n
		rng.seed = run_seed * 7919
		seed(run_seed * 77)
		var picks: Array = RosterInfoScript.pick_slots(false)
		var mine: int = picks[run_seed % picks.size()]
		ds.tuning["vrm_model"] = float(mine)
		player.swap_custom_model("res://models/hero.glb")
		run.begin(level, mine, run_seed % 3, run_seed)
		var end_hp := PackedStringArray()
		while run.on:
			var won: bool = await _one()
			end_hp.append("%d" % roundi(100.0 * player.hp / player.max_hp) if won else "KO")
			if won:
				run.won()
			else:
				run.lost()
			if run.state == "over":
				run.finish()
				break
			run.draw_offer()
			run.take(run.offer[rng.randi() % 3])
		print("THROWS %d" % (hud.target_tier.throws if hud.target_tier != null else 0))
		print("RUN %s seed %d fighter %d wins %d time %.0f health %s bonuses %s damage %.0f parries %d finishers %d score %s rank %s" % [level, run_seed, mine, run.wins, float(run.ledger["elapsed"]), "/".join(end_hp), "+".join(PackedStringArray(run.taken)), float(run.summary["damage_taken"]), int(run.summary["parries"]), int(run.summary["finishers"]), str(run.summary["score"]), str(run.summary["rank"])])
	quit()

const RosterInfoScript := preload("res://roster_info.gd")

func _one() -> bool:
	combat.player_habits.clear()
	player.is_locked_on = true
	player.lock_target = rival
	_seen_seq = -1
	_plan = ""
	_press = 0.0
	_tap_burst = 0
	var t: float = 0.0
	while t < FIGHT_CAP_S * 2.0:
		await physics_frame
		t += 1.0 / 60.0
		if player.is_defeated or player.hp <= 0.0:
			return false
		if str(combat.result_state) == "VICTORY" or float(combat.target_stats[rival]["hp"]) <= 0.0:
			return true
		if not player.is_locked_on:
			player.is_locked_on = true
			player.lock_target = rival
		_bot(1.0 / 60.0)
	return false
