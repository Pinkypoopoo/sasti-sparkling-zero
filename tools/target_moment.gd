extends "res://tools/look_shots.gd"

# The ten-second fight moment of the TARGET tier, played with the game's own moves and camera (Movie Maker writes it):
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 1920x1080 --fixed-fps 60 --write-movie <file.avi> -s res://tools/target_moment.gd -- <dir> [tier=4] [set=slider:value+...]
# mode=heavies: instead, the contact drawing of the heavy from the side (one still, <dir>/heavy_side.png).

func _wait(seconds: float) -> void:
	await _frames(int(round(seconds * 60.0)))

func _main() -> void:
	if not opt.has("tier") or opt["tier"] == "0":
		opt["tier"] = "4"
	await _frames(20)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 15.0], ["ink_v2", true], ["auto_quality", false], ["quality_tier", float(opt["tier"])], ["cam_view_lock", 1.0], ["perf_auto_bench", false],
			["render_scale", 1.0], ["immortal_mode", false], ["rival_hp_mult", 1.0], ["teach_seen", true]]:
		ds.tuning[kv[0]] = kv[1]
	for pair in str(opt["set"]).split("+", false):
		ds.tuning[pair.get_slice(":", 0)] = float(pair.get_slice(":", 1))
	player.apply_quality_tier()
	studio.travel_to_region(2)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	studio.visible = false
	combat.seat_rival_slot(-1)
	await _frames(70)
	rival = combat.primary_rival()
	if opt.get("mode", "") == "heavies":
		ds.tuning["target_rush"] = 0.0
		await _marks(2.7)
		combat.blow_landed.connect(func(_m: int) -> void: set_meta("hit", true))
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		for _i in range(90):
			await process_frame
			if has_meta("hit"):
				break
		var mid: Vector3 = player.global_position.lerp(rival.global_position, 0.5)
		var way: Vector3 = (rival.global_position - player.global_position).normalized()
		_look_from(mid + way.cross(Vector3.UP) * -4.1 + Vector3(0.0, -0.25, 0.0) - way * 1.0, mid + Vector3(0.0, 0.12, 0.0) - way * 0.2, 44.0, -5.0)
		await _frames(8)
		await _save("heavy_side")
		quit()
		return
	await _marks(9.0)
	print("MOMENT_START %d" % Engine.get_process_frames())
	await _wait(1.0)
	player.trigger_dash((rival.global_position - player.global_position).normalized())
	await _wait(0.55)
	for _k in range(3):
		combat.trigger_tap_attack()
		await _wait(0.42)
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _wait(1.05)
	player.is_locked_on = true
	player.trigger_dash((player.global_position - rival.global_position).normalized())
	await _wait(0.8)
	player.is_locked_on = true
	player.lock_target = rival
	await _wait(0.25)
	var keys: Array = ds.spell_slots.keys()
	combat._cast_matched_spell(str((ds.spell_slots[keys[0]] as Dictionary).get("sequence", "")).to_upper().replace(" ", ""))
	await _wait(1.1)
	player.hp = player.max_hp * 0.16 # one breath from the end: the heartbeat
	player.play_character_anim("hit_recoil")
	await _wait(1.3)
	player.trigger_dash((rival.global_position - player.global_position).normalized())
	await _wait(0.5)
	combat.trigger_tap_attack()
	await _wait(0.4)
	combat.target_stats[rival]["hp"] = 5.0
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _wait(1.8)
	print("MOMENT_END %d" % Engine.get_process_frames())
	quit()
