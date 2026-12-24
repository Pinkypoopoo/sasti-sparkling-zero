extends "res://tools/bot_fights.gd"

# A fight in the game's own camera, with its HUD and its sound, as a movie. Needs a display; tools/fight_clip.sh runs it and packs an mp4:
#   bash tools/fight_clip.sh <out.mp4> <player slot> <rival slot> <region> <seconds> <seed> [v2|current] [tier]
# The bot of bot_fights.gd plays, a little braver: it parries, guards, casts and ends the fight. It steps back while the rival is up in
# the air (the locked camera loses a rival who is juggled high). Prints how much of the time both fighters are in the picture.
# Restores the profile.

var _studio: Control = null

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
	_studio = root.find_child("DevStudio", true, false)
	var tier: float = float(args[6]) if args.size() > 6 else 2.0
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", float(args[0])], ["vrm_rival_model", float(args[1])], ["immortal_mode", false], ["auto_quality", false], ["quality_tier", tier], ["cam_view_lock", 1], ["ink_v2", args.size() > 5 and args[5] == "v2"]]:
		ds.tuning[kv[0]] = kv[1]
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
	var both: int = 0
	var frames: int = 0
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
				# He comes down again: step back, or he lands on the player's head and stays there.
				var off := Vector3(player.global_position.x - rival.global_position.x, 0.0, player.global_position.z - rival.global_position.z)
				if off.length() < 3.0:
					_walk(off.normalized() if off.length() > 0.2 else Vector3.BACK, 0.45)
		for cue in player.dash_vfx.sfx_history:
			heard[cue] = true
		frames += 1
		var view: Rect2 = root.get_visible_rect().grow(-20.0)
		var chest := Vector3(0.0, 0.3, 0.0)
		if view.has_point(player.camera.unproject_position(player.global_position + chest)) and view.has_point(player.camera.unproject_position(rival.global_position + chest)):
			both += 1
	print("FIGHT_CLIP both in the picture %.0f%% of the time; %d cues heard: %s; result %s" % [100.0 * both / maxf(1.0, frames), heard.size(), ", ".join(heard.keys()), combat.result_state])
	if had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved)
		f.close()
	quit()
