extends SceneTree

# How dangerous are the hand signs? The game's own rival fights, the player only signs (a sign every 0.35 s, as a practised hand would), from a distance or right
# after he has thrown the rival away. Prints for each art how often it came out, and how often the Tollkeeper hit.
#   godot --headless --fixed-fps 60 --path . -s res://tools/sign_risk.gd -- <difficulty number> <tries> [seconds for a sign] [art or all] [slider=value ...]
const WAYS: Dictionary = {"RISE": ["UP", "UP"], "ROOT": ["DOWN", "DOWN"], "OPEN": ["LEFT", "RIGHT"], "CLOSE": ["RIGHT", "LEFT"], "TURN": ["UP", "DOWN"]}
var each_s: float = 0.35
var _ends: Dictionary = {}       # where he was struck
var player: Node3D = null
var combat: Node = null
var rival: Node3D = null

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	seed(4242)
	if args.size() > 2:
		each_s = float(args[2])
	await _ticks(40)
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	var ds: Node = player.data_store
	var preset: String = ds.DIFFICULTY_PRESETS.keys()[int(args[0])]
	ds.set_active_preset(preset)
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 1.0], ["immortal_mode", true], ["rival_hp_mult", 30.0], ["quality_tier", 4.0], ["auto_quality", false]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	var hud: Node = root.find_child("DevStudio", true, false)
	hud.visible = false
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	player.swap_custom_model("res://models/hero.glb")
	for i in range(4, args.size()):
		ds.tuning[args[i].get_slice("=", 0)] = float(args[i].get_slice("=", 1))
	combat.seat_rival_slot(-1)
	rival = combat.primary_rival()
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	for from: Array in [["3 m", 3.0, false], ["7 m", 7.0, false], ["12 m", 12.0, false], ["thrown away", 2.0, true], ["guard broken", 2.0, false]]:
		var line: String = "RISK %-9s from %-11s" % [preset, from[0]]
		for art: Dictionary in combat.signs.ARTS:
			if args.size() > 3 and args[3] != "all" and args[3] != art["id"]:
				continue
			var out: int = 0
			var blows: int = 0
			var landed: int = 0
			for _n in range(int(args[1])):
				var got: Array = await _try(art, from[1], from[2], str(from[0]) == "guard broken")
				out += int(got[0])
				blows += int(got[1])
				landed += int(got[2])
			line += "  %s %d/%d" % [art["id"], out, int(args[1])]
			if art["id"] == "toll":
				line += " (its hand hit %d of %d)" % [landed, blows]
		print(line, "  broken at ", _ends)
		_ends.clear()
	quit()

func _try(art: Dictionary, gap: float, thrown: bool, broken: bool) -> Array:
	combat.reset_duel()
	combat.player_habits.clear()
	player.revive(Vector3(0.0, 1.0, gap * 0.5))
	rival.global_position = Vector3(0.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	await _ticks(20 + randi() % 50)
	if thrown:
		var way: Vector3 = (rival.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)
		combat.apply_damage(rival, 60.0, 10.0, way.normalized() * 12.0 + Vector3.UP * 7.0)
		await _ticks(6)
	if broken:
		combat._break_posture(combat.target_stats[rival], "POSTURE BREAK")
	var signs: RefCounted = combat.signs
	signs.rest_s = 0.0
	for _i in range(60): # he waits until he may
		if signs.begin(combat):
			break
		await _ticks(1)
	for made: String in art["signs"]:
		await _ticks(int(each_s * 60.0))
		if not signs.on:
			_ends["sign %d" % (art["signs"] as Array).find(made)] = int(_ends.get("sign %d" % (art["signs"] as Array).find(made), 0)) + 1
			return [0, 0, 0]
		signs.flick(combat, "L", WAYS[made][0])
		signs.flick(combat, "R", WAYS[made][1])
	if art["id"] != "toll":
		return [int(signs.said == art["id"]), 0, 0]
	var last: float = 0.0
	while signs.calling >= 0.0:
		last = signs.calling
		await _ticks(1)
	var k: Node3D = signs.fx.keeper
	if k.stage == k.SINKS or not k.here():
		_ends["call %.1f" % last] = int(_ends.get("call %.1f" % last, 0)) + 1
		return [0, 0, 0]
	while k.here():
		await _ticks(1)
	return [1, k.blows, k.landed]
