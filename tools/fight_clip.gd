extends "res://tools/bot_fights.gd"

# A fight in the game's own camera, with its HUD and its sound, as a movie. Needs a display (tools/fight_clip.sh runs it and packs an mp4):
#   godot --path . --resolution 1280x576 --fixed-fps 60 --write-movie /tmp/clip.avi -s res://tools/fight_clip.gd -- <player> <rival> <region> <seconds> <seed> [v2|current] [tier]
# The bot of bot_fights.gd plays, a little braver: it parries, guards, casts and ends the fight. Restores the profile.

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds: float = float(args[3])
	rng.seed = int(args[4])
	seed(int(args[4]))
	var had: bool = FileAccess.file_exists(CombatData.SAVE_PATH)
	var saved: PackedByteArray = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH) if had else PackedByteArray()
	for i in range(40):
		await physics_frame
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	var studio: Control = root.find_child("DevStudio", true, false)
	var tier: float = float(args[6]) if args.size() > 6 else 2.0
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", float(args[0])], ["vrm_rival_model", float(args[1])], ["immortal_mode", false], ["auto_quality", false], ["quality_tier", tier], ["ink_v2", args.size() > 5 and args[5] == "v2"]]:
		ds.tuning[kv[0]] = kv[1]
	ds.tuning["render_scale"] = float(ds.tier_profile(int(tier))["scale"])
	player.apply_quality_tier()
	studio.travel_to_region(int(args[2]))
	player.swap_custom_model("res://models/hero.glb")
	combat.seat_rival_slot(-1)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, 5.0))
	player.is_locked_on = true
	player.lock_target = rival
	rival.global_position = Vector3(0.0, 1.0, -2.0)
	player.mana = player.max_mana
	pause_s = 0.5
	print("FIGHT_CLIP starts at frame %d" % Engine.get_process_frames())
	var heard: Dictionary = {}
	var cast_at: float = 4.0
	var t: float = 0.0
	while t < seconds:
		await physics_frame
		t += 1.0 / 60.0
		# The last seconds belong to the knockout.
		if t > seconds - 4.0 and float(combat.target_stats[rival]["hp"]) > 120.0:
			combat.target_stats[rival]["hp"] = 120.0
		if t > cast_at and not combat.strike_pending() and player.state == PlayerController.MoveState.GROUND:
			cast_at = t + 7.0
			player.mana = player.max_mana
			combat.trigger_smart_art()
		if combat.result_state == "" and not player.is_defeated:
			player.hp = maxf(player.hp, 260.0)
			_bot(1.0 / 60.0)
		for cue in player.dash_vfx.sfx_history:
			heard[cue] = true
	print("FIGHT_CLIP cues heard: %s; result %s" % [", ".join(heard.keys()), combat.result_state])
	if had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
	quit()
