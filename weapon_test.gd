extends "res://feel_test.gd"

# Gate [42]: weapon mode in the running game. One tap draws, one tap puts back, a hit before his hands close on it stops it; armed he hits harder, later and
# from farther away, with the edge in the rival's body; both phones of a linked match count the same numbers; the button is there only for who has a weapon.
const FighterStats := preload("res://fighter_stats.gd")

func _draw(on: bool) -> float:
	var t: int = 0
	if player.weapon_armed() != on:
		player.toggle_weapon()
		while player.weapon_armed() != on and t < 90:
			await physics_frame
			t += 1
	await _ticks(40)
	return t / 60.0

# How long after the press it counts, from how far, and how much it takes.
func _cut(what: String, gap: float) -> Dictionary:
	await _marks(gap)
	combat.contact_log.clear()
	var s: Dictionary = combat.target_stats[rival]
	var hp: float = s["hp"]
	if what == "heavy":
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	else:
		combat.tap_combo_step = int(what) - 1
		combat.tap_combo_last_ms = Time.get_ticks_msec()
		combat.trigger_tap_attack()
	var out: Dictionary = {"wind": 0.0, "edge": INF}
	for i in range(40):
		await physics_frame
		if not combat.contact_log.is_empty():
			out["wind"] = i / 60.0
			break
	for i in range(3): # the drawing that counts
		await _last.done
		if player.weapon_armed():
			for side in ["L", "R"]:
				for at: Vector3 in player.weapon.edge(side):
					out["edge"] = minf(float(out["edge"]), float(Touch.nearest(_skeleton(rival), at)["gap"]))
	out["dmg"] = hp - float(s["hp"])
	out["clip"] = str(player.current_anim_clip)
	await _ticks(60)
	return out

func _main() -> void:
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["rival_hp_mult", 40.0], ["target_taunt_s", 0.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _ticks(60)
	rival = combat.primary_rival()
	studio.sync_touch()

	check(player.WeaponMode.offered(player) and studio.touch.has("weapon"), "Varkhen has a weapon and the button for it (%d dp)" % studio.touch.size_dp("weapon"))
	var bare: Dictionary = {}
	for what in ["1", "2", "3", "heavy"]:
		bare[what] = await _cut(what, 1.6)
	var fists_far: Dictionary = await _cut("1", 3.05)
	await _marks(3.0)
	studio._handle_mobile_touch_pressed(studio.touch.centre("weapon"))
	var wait: int = 0
	while not player.weapon_armed() and wait < 60:
		await physics_frame
		wait += 1
	check(player.weapon_armed() and wait <= 20, "one tap on the button: they are in his hands after %.2f s" % (wait / 60.0))
	await _ticks(50)
	check(str(player.current_anim_clip) == "w_idle" and player.weapon.held >= 1.0, "he stands in his armed stance (%s)" % player.current_anim_clip)
	var harness := player.custom_model_root.find_child("Prop_BackBlades", true, false) as MeshInstance3D
	var left: int = harness.mesh.surface_get_array_index_len(0)
	player.apply_quality_tier()
	check(harness.mesh.surface_get_array_index_len(0) == left and left < 100, "a change of tier does not hang the drawn blades on his back a second time (%d triangles there)" % (harness.mesh.surface_get_array_index_len(0) / 3.0))
	for what in ["1", "2", "3", "heavy"]:
		var cut: Dictionary = await _cut(what, 1.9)
		var fist: Dictionary = bare[what]
		check(float(cut["dmg"]) > float(fist["dmg"]) and float(cut["wind"]) > float(fist["wind"]) and float(cut["edge"]) < 0.10 and str(cut["clip"]).begins_with("w_"),
			"%s: %.0f damage after %.2f s, the edge %.0f cm from the skin (with his fists %.0f after %.2f s)" % [str(cut["clip"]), cut["dmg"], cut["wind"], float(cut["edge"]) * 100.0, fist["dmg"], fist["wind"]])
	var far: Dictionary = await _cut("1", 3.05)
	check(float(far["dmg"]) > 0.0 and float(fists_far["dmg"]) == 0.0, "from 3.05 m the blade lands and the fist does not")
	await _draw(false)
	check(not player.weapon_armed() and player.weapon.held <= 0.0 and float(player.stats["heavy"]) == float(FighterStats.of(1)["heavy"]), "one more tap: on his back again, his old numbers")
	# Struck before his hands close on them.
	await _marks(3.0)
	player.toggle_weapon()
	await _ticks(4)
	player.apply_hitstun(0.2, -_toward() * 4.0)
	await _ticks(60)
	check(not player.weapon_armed(), "a hit in the first moment of drawing stops it")
	# The wire: what the other phone gets, given to this one as if it came from there.
	var pvp: Node = root.find_child("*PvP*", true, false)
	if pvp == null:
		for n in root.find_children("*", "Node", true, false):
			if n.has_method("_take_blows"):
				pvp = n
	var wire := FighterStats.armed(FighterStats.of(1))
	check(FighterStats.damage(wire, FighterStats.Move.TAP1) == float(FighterStats.of(1)["weapon"]["taps"][0]) and FighterStats.damage(wire, FighterStats.Move.KI2) == FighterStats.damage(FighterStats.of(1), FighterStats.Move.KI2),
		"linked: armed blows count by the weapon's numbers, blasts as before")
	if pvp != null:
		await _marks(3.0)
		var there: RefCounted = pvp.PvpBlows.new()
		pvp.blows.reset()
		there.add(FighterStats.Move.DRAW)
		pvp._take_blows(there.text(), rival, rival.global_position, 0.0, true)
		check(pvp.peer_armed, "linked: the other phone's fighter drew his weapon")
		there.add(FighterStats.Move.SHEATH)
		pvp._take_blows(there.text(), rival, rival.global_position, 0.0, false)
		check(not pvp.peer_armed, "linked: and put it back, also between two rounds")
	else:
		check(false, "linked: no node takes blows")
	# Somebody without one has no button.
	ds.tuning["vrm_model"] = 3.0
	player.swap_custom_model("res://models/hero.glb")
	await _ticks(40)
	studio.sync_touch()
	check(not player.WeaponMode.offered(player) and not studio.touch.has("weapon") and not player.toggle_weapon(), "a fighter without a weapon has no button")
	_restore()
	print("WEAPON_TEST_PASS" if fails == 0 else "WEAPON_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
