extends "res://world_lab/play.gd"

# A long fight nobody watches: does anything pile up? Prints what is alive and how much memory it holds, every half minute of fight.
#   env XDG_DATA_HOME=(mktemp -d) godot --path . --resolution 320x180 --fixed-fps 60 --audio-driver Dummy -s res://world_lab/soak.gd -- minutes=10
func _main() -> void:
	opt["minutes"] = opt.get("minutes", "10")
	await super._main()
	var player: Node3D = studio.player
	var combat: Node = studio.combat
	player.data_store.tuning["rival_hp_mult"] = 40.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opt.get("seed", "11"))
	var fell: int = 0
	var began: int = Time.get_ticks_msec()
	for tick in range(int(float(opt["minutes"]) * 3600.0)):
		root.disable_3d = tick % 300 != 0 # a picture now and then, so that what only drawing frees is freed
		await process_frame
		if tick % 90 == 45:
			match rng.randi() % 5:
				0: combat.trigger_heavy_attack()
				1: player.trigger_dash(Vector3(rng.randfn(), 0.0, rng.randfn()).normalized())
				2: combat.magic.cast(["fire", "air", "stone"][rng.randi() % 3], rng.randf())
				3: guest.world.hit(Vector3(rng.randf_range(-20, 20), 0.5, rng.randf_range(-20, 20)), Vector3(rng.randfn(), 0, rng.randfn()), rng.randf_range(0.2, 1.8))
				4: guest.world.dash(player.global_position, player.global_position + Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12)))
		if player.global_position.y < -3.0 or not player.global_position.is_finite():
			print("FELL at %d: %s" % [tick, player.global_position])
			player.revive(Vector3(0.0, 1.0, 5.0))
			guest.go_to(guest.place)
			fell += 1
		if tick % 1500 == 1499: # on to the next place
			guest.go_to(guest.place + 1)
		if tick % 1500 == 1000: # he runs away; does the rival come after him?
			player.global_position += Vector3(cos(float(tick)), 0.0, sin(float(tick))) * 90.0
			print("AWAY  %.0f m" % player.global_position.distance_to(guest._rival_at()))
		if tick % 1500 == 1240:
			print("BACK  %.0f m, rival at height %.1f" % [player.global_position.distance_to(guest._rival_at()), guest._rival_at().y])
		if player.is_defeated or not combat.result_state.is_empty():
			combat.reset_duel()
			player.revive(Vector3(0.0, 1.0, 5.0))
			guest.world.heal()
		if tick % 1800 == 0:
			print("SOAK %4.1f min  objects %d  nodes %d  loose %d  resources %d  memory %.1f MB  pictures %.1f MB  %.2f ms a step" % [tick / 3600.0, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, (Time.get_ticks_msec() - began) / 1800.0])
			began = Time.get_ticks_msec()
		if tick % 7200 == 7199:
			guest.world.heal()
	print("SOAK END  fell %d times, put back on the land %d times" % [fell, guest.lifted])
	quit()
