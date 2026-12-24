extends SceneTree

# How long the three-tap string takes, per fighter, for one or more hitstop settings (light / heavy / parry, 60 Hz frames).
#   godot --headless --fixed-fps 60 --path . -s res://tools/string_time.gd -- 4,8,10 6,12,15 5,10,12
# Three taps are pressed at once (one runs, two wait in the queue), the rival stands still in reach. Prints the frame of the third
# contact, the frame on which the fighter can act again, the change against the first setting, and how many frames were frozen.

const RosterInfo := preload("res://roster_info.gd")
var player: Node3D = null
var combat: Node = null
var rival: Node3D = null

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _ticks(n: int) -> void:
	for i in range(n):
		await physics_frame

func _string() -> Array[int]:
	combat.reset_duel()
	combat.combo_hits = 0
	combat.player_habits.clear()
	combat.tap_combo_step = 0
	player.hitstop_timer = 0.0
	player.velocity = Vector3.ZERO
	player.state = PlayerController.MoveState.GROUND
	player.is_locked_on = true
	player.lock_target = rival
	rival.global_position = Vector3(0.0, 1.0, 0.0)
	player.global_position = Vector3(0.0, 0.9, 2.2)
	player.visual_root.rotation.y = 0.0
	var s: Dictionary = combat.target_stats[rival]
	s["hp"] = 90000.0
	s["max_hp"] = 90000.0
	s["max_posture"] = 90000.0
	await _ticks(4)
	var hp: float = float(s["hp"])
	var contacts: Array[int] = []
	var frozen: int = 0
	for i in range(3):
		combat.trigger_tap_attack()
	for f in range(400):
		await physics_frame
		rival.global_position = Vector3(0.0, maxf(1.0, player.global_position.y), 0.0) # never knocked away, up with the launcher as in a fight
		s["vel"] = Vector3.ZERO
		frozen += 1 if player.hitstop_timer > 0.0 else 0
		if float(s["hp"]) < hp - 0.01:
			hp = float(s["hp"])
			contacts.append(f + 1)
		if contacts.size() >= 3 and not combat.strike_pending() and combat._strike_gap <= 0.0 and player.hitstop_timer <= 0.0:
			return [contacts[0], contacts[1], contacts[2], f + 1, frozen]
	return [0, 0, 0, 0, 0]

func _main() -> void:
	await _ticks(40)
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var ds: Node = player.data_store
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["immortal_mode"] = true
	ds.tuning["cam_view_lock"] = 1
	var sets: Array[PackedFloat64Array] = []
	for a in OS.get_cmdline_user_args():
		sets.append(a.split_floats(","))
	if sets.is_empty():
		sets.append(PackedFloat64Array([ds.tuning_get("hitstop_light_f"), ds.tuning_get("hitstop_heavy_f"), ds.tuning_get("hitstop_parry_f")]))
	var sum: Array[float] = []
	sum.resize(sets.size())
	sum.fill(0.0)
	var worst: Array[float] = []
	worst.resize(sets.size())
	worst.fill(0.0)
	for slot in RosterInfo.pick_slots(false):
		ds.tuning["vrm_model"] = float(slot)
		player.swap_custom_model("res://models/hero.glb")
		await _ticks(6)
		var line: String = "STRING %-14s" % RosterInfo.of(slot)["name"]
		var first: Array[int] = []
		for i in range(sets.size()):
			ds.tuning["hitstop_light_f"] = sets[i][0]
			ds.tuning["hitstop_heavy_f"] = sets[i][1]
			ds.tuning["hitstop_parry_f"] = sets[i][2]
			var r: Array[int] = await _string()
			if i == 0:
				first = r
			var grew: float = 100.0 * (float(r[3]) / maxf(1.0, float(first[3])) - 1.0)
			sum[i] += float(r[3])
			worst[i] = maxf(worst[i], grew)
			line += " | %d/%d/%d: contacts %d %d %d, free at %d (%+.0f%%), frozen %d" % [int(sets[i][0]), int(sets[i][1]), int(sets[i][2]), r[0], r[1], r[2], r[3], grew, r[4]]
		print(line)
	for i in range(sets.size()):
		print("STRING_MEAN %s free at %.1f frames = %.2f s, %+.1f%% against the first, worst fighter %+.1f%%" % [str(sets[i]), sum[i] / 13.0, sum[i] / 13.0 / 60.0, 100.0 * (sum[i] / maxf(1.0, sum[0]) - 1.0), worst[i]])
	quit()
