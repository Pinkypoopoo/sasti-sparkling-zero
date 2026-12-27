extends RefCounted

# Puts the real fight scene together for the camera test: the game's own arena, fighters, blows and AI, with two scripts swapped for
# children of theirs (lab_player.gd = the new view switch, lab_combat.gd = a second rival who thinks). No file of the game is changed.
const LabPlayer := preload("res://camera_lab/lab_player.gd")
const LabCombat := preload("res://camera_lab/lab_combat.gd")
const HOME := Vector3(0.0, 1.0, 0.0)

var main: Node = null
var studio: Control = null
var player: CharacterBody3D = null
var combat: Node = null
var foes: Array[Node3D] = []

# new_view = false leaves the game's own camera in, for comparing.
func build(tree: SceneTree, new_view: bool, under: Node = null) -> void:
	main = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	if new_view:
		main.get_node("Player").set_script(LabPlayer)
	main.get_node("CombatManager").set_script(LabCombat)
	(under if under != null else tree.root).add_child(main)

func ready_up(tree: SceneTree, tier: int, arena: int, extra: Dictionary = {}) -> void:
	for _i in range(20):
		await tree.process_frame
	studio = tree.root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var ds: Node = player.data_store
	var values: Dictionary = {"fighter_model": 1.0, "vrm_model": 1.0, "vrm_rival_model": 15.0, "ink_v2": true, "auto_quality": false, "quality_tier": float(tier),
		"cam_view_lock": 0.0, "perf_auto_bench": false, "render_scale": 1.0, "immortal_mode": true, "rival_hp_mult": 6.0, "teach_seen": true, "cam_show_fpp_ring": false}
	values.merge(extra, true)
	for key: String in values:
		ds.tuning[key] = values[key]
	player.apply_quality_tier()
	studio.travel_to_region(arena)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.seat_rival_slot(-1)
	for _i in range(60):
		await tree.process_frame
	foes = [combat.primary_rival()]

# For playing: the values are only lent, nothing of it lands in the save. tier -1 = as the game is set.
func lend(tree: SceneTree, tier: float, arena: int) -> void:
	for _i in range(20):
		await tree.process_frame
	studio = main.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var lent: Dictionary = {"fighter_model": 1.0, "vrm_model": 1.0, "vrm_rival_model": 15.0, "ink_v2": true, "auto_quality": false, "cam_view_lock": 0.0, "perf_auto_bench": false,
		"immortal_mode": true, "rival_hp_mult": 6.0, "teach_seen": true, "cam_show_fpp_ring": false, "boss_phase2_enabled": false}
	if tier >= 0.0:
		lent["quality_tier"] = tier
	player.data_store.borrow(lent)
	player.apply_quality_tier()
	studio.travel_to_region(arena)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.practice = true
	combat.seat_rival_slot(-1)
	for _i in range(40):
		await tree.process_frame
	foes = [combat.primary_rival()]

# The second rival: the scene's own spare body, woken up.
func second(on: bool) -> void:
	player.is_locked_on = true
	player.lock_target = foes[0]
	combat.set_multi_enemy_sandbox(on)
	while foes.size() > 1:
		foes.pop_back()
	if on:
		combat.seat_rival_slot(-1)
		for one: Node3D in combat.get_active_enemies():
			if one != foes[0]:
				one.global_position.y = 1.0
				foes.append(one)
