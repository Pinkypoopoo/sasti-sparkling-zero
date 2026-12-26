extends SceneTree

# Gate [40]: the held blasts of the fighter who has a "blast" table (Varkhen): longer = more time, mana and damage up to a limit, a tap stays quick and
# weak; a hit, a dash or a guard takes it from him; empty mana lets it go; the rival's phone gets the same number. Prints the table.
const KiCharge := preload("res://ki_charge.gd")

var fails: int = 0
var studio: Control = null
var player: PlayerController = null
var combat: Node = null
var ds: Node = null
var rival: Node3D = null
var _files: Dictionary = {}

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _marks(gap: float) -> void:
	combat.left_weave_touch_id = -1
	combat.right_touch_id = -1
	combat.reset_duel()
	combat.magic.charge.reset()
	combat.magic.element = ""
	player.revive(Vector3(6.0, 1.0, gap * 0.5))
	rival.global_position = Vector3(6.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	player.hp = player.max_hp
	await _ticks(40)
	player.mana = player.max_mana

# Holds one thumb (or both) for `seconds`, lets go, waits for the hit. {dmg, mana, wait, stage, sunk, clip, clips}
func _blast(both: bool, seconds: float, gap: float = 5.0) -> Dictionary:
	await _marks(gap)
	var s: Dictionary = combat.target_stats[rival]
	var hp: float = s["hp"]
	combat.move_count = 0
	combat.last_move = 0
	var out: Dictionary = {"clips": []}
	var mana: float = player.mana
	if both:
		combat.right_touch_id = 78
		combat.left_weave_touch_id = 77
		combat._begin_dual_cast(false)
	else:
		combat.left_weave_touch_id = 77
		combat.left_press_time = Time.get_ticks_msec() / 1000.0
		combat.magic.pick("UP")
	var body: Node = player.active_skeleton.get_node_or_null("TargetBody")
	var least: float = mana
	for i in range(int(roundf(seconds * 60.0))):
		await physics_frame
		least = minf(least, player.mana)
		if not (out["clips"] as Array).has(player.current_anim_clip):
			(out["clips"] as Array).append(player.current_anim_clip)
		if body != null:
			out["sunk"] = maxf(float(out.get("sunk", 0.0)), body.sink)
	out["still"] = combat.magic.charge.on or (both and combat.is_spell_weaving())
	if both and combat.is_spell_weaving():
		combat._release_dual_cast()
	elif not both and combat.left_weave_touch_id != -1:
		if combat.magic.charge.on:
			combat._release_left_orb(combat.left_anchor_pos)
		else: # a flick and gone
			combat.magic.release()
		combat.left_weave_touch_id = -1
	var from: int = Engine.get_physics_frames()
	for i in range(150):
		await physics_frame
		least = minf(least, player.mana)
		if float(s["hp"]) < hp:
			break
	out["wait"] = float(Engine.get_physics_frames() - from) / 60.0
	out["dmg"] = hp - float(s["hp"])
	out["mana"] = float(combat.magic.last_cast.get("mana", mana - least))
	out["stage"] = int(combat.magic.last_cast.get("stage", -1))
	out["move"] = combat.last_move
	await _ticks(20)
	return out

func _main() -> void:
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["cam_view_lock", 1.0], ["magic_mode", 1.0], ["immortal_mode", false], ["rival_hp_mult", 40.0], ["target_taunt_s", 0.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _ticks(30)
	player.refresh_stats()
	rival = combat.primary_rival()
	check(not KiCharge.table(player.stats, "ki").is_empty(), "he has a blast table")
	for both in [false, true]:
		var kind: String = "cast" if both else "ki"
		var tab: Dictionary = KiCharge.table(player.stats, kind)
		var last: Dictionary = {}
		var hold: float = float(tab["hold_s"])
		for share in ([0.0, 0.45, 0.8, 1.02] if not both else [0.2, 0.45, 0.8, 1.02]):
			var seconds: float = maxf(0.05, hold * float(share))
			var b: Dictionary = await _blast(both, seconds)
			print("BLAST %-4s held %.2f s: strength %d, mana %.0f, damage %.0f, hits %.2f s after letting go, sinks %.1f cm, %s" % [kind, seconds, b["stage"], b["mana"], b["dmg"], b["wait"], float(b.get("sunk", 0.0)) * 100.0, str(b["clips"])])
			check(float(b["dmg"]) > 0.0 and b["stage"] >= 0, "%s held %.2f s lands" % [kind, seconds])
			if not last.is_empty():
				check(float(b["dmg"]) > float(last["dmg"]) and float(b["mana"]) > float(last["mana"]), "  and is worth more than the shorter one (%.0f > %.0f, mana %.0f > %.0f)" % [b["dmg"], last["dmg"], b["mana"], last["mana"]])
			last = b
		check(int(last["stage"]) == 3 and int(last["move"]) == (combat.FighterStats.Move.CAST3 if both else combat.FighterStats.Move.KI3), "%s: a full one goes over the wire as its own move (%d)" % [kind, last["move"]])
		check(is_equal_approx(combat.FighterStats.damage(player.stats, int(last["move"])), float((tab["dmg"] as Array)[3])), "%s: the other phone reckons with the same number" % kind)
		# The limit: held for ever it leaves by itself.
		var long: Dictionary = await _blast(both, hold + float(tab["strain_s"]) + 0.3)
		check(not bool(long["still"]) and int(long["stage"]) == 3, "%s: past the limit it leaves by itself (strength %d)" % [kind, long["stage"]])
		# Out of mana: it leaves with what he had.
		await _marks(5.0)
		player.mana = float((tab["mana"] as Array)[0]) + 6.0
		await _hold(both, hold)
		check(not combat.magic.charge.on and not combat.is_spell_weaving() and int(combat.magic.last_cast.get("stage", 9)) < 3, "%s: with the mana gone it leaves, weaker (strength %s)" % [kind, str(combat.magic.last_cast.get("stage"))])
		# What stops it.
		for how in ["hit", "dash", "guard"]:
			await _marks(5.0)
			combat.magic.last_cast = {}
			await _hold(both, hold * 0.6)
			var s: Dictionary = combat.target_stats[rival]
			var hp: float = s["hp"]
			if how == "hit":
				player.apply_hitstun(0.25, Vector3(0.0, 0.0, 5.0))
			elif how == "guard":
				combat.set_pc_guard(true)
			else:
				player.trigger_dash(Vector3.RIGHT)
			await _ticks(50)
			combat.set_pc_guard(false)
			check(not combat.magic.charge.on and not combat.is_spell_weaving() and is_equal_approx(float(s["hp"]), hp), "%s: a %s takes it from him, nothing flies" % [kind, how])
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("BLAST_TEST_PASS" if fails == 0 else "BLAST_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

func _hold(both: bool, seconds: float) -> void:
	if both:
		combat.right_touch_id = 78
		combat.left_weave_touch_id = 77
		combat._begin_dual_cast(false)
	else:
		combat.left_weave_touch_id = 77
		combat.left_press_time = Time.get_ticks_msec() / 1000.0
		combat.magic.pick("UP")
	await _ticks(int(roundf(seconds * 60.0)))
