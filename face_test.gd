extends SceneTree

# Gate [38]: the drawn face of the TARGET tier (target_face.gd, target_face.gdshader, data/expressions.json) and the EXPRESSION MAKER.
const TargetFace := preload("res://target_face.gd")
const ORDERED: Array[String] = ["calm", "focused", "angry", "rage", "attack shout", "pain", "shock", "fear", "smirk", "laugh", "disgust", "sad", "exhausted", "knocked out", "sneer", "wide grin", "clenched teeth", "comic dots", "comic stare", "comic shout"]
var fails: int = 0
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var ds: Node = null
var rival: Node3D = null
var _files: Dictionary = {}

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak", TargetFace.OWN_FILE]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _face() -> SkeletonModifier3D:
	return player.active_skeleton.get_node("TargetFace")

func _marks(gap: float) -> void:
	combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, gap * 0.5))
	rival.global_position = Vector3(0.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	await _frames(40)

func _value(param: String, half: int = 0) -> float:
	return _face().shown[TargetFace.at(param) + half]

# The eyes jump to him and come back to the middle as the head follows: the furthest look on the way, whatever drawing the count starts on.
func _far_look() -> float:
	var far: float = 0.0
	for _i in range(20):
		await _frames(1)
		var now: float = _value("look_x")
		if _i >= 6 and absf(now) > absf(far):
			far = now
	return far

func _list() -> void:
	var names: PackedStringArray = TargetFace.names()
	var missing: Array = ORDERED.filter(func(n: String) -> bool: return not names.has(n))
	check(missing.is_empty(), "%d expressions, every one that was asked for %s" % [names.size(), str(missing) if not missing.is_empty() else ""])
	var known: Dictionary = {}
	var stray: Array = []
	for p in TargetFace.PARAMS:
		known[p[0]] = p
	for n in names:
		for key in TargetFace.face(n):
			var v: Variant = TargetFace.face(n)[key]
			for one in (v if v is Array else [v]):
				if not known.has(key) or float(one) < float(known[key][1]) or float(one) > float(known[key][2]):
					stray.append("%s.%s" % [n, key])
	check(stray.is_empty(), "every number lies on its slider %s" % str(stray))
	var lost: Array = []
	for e in TargetFace.EVENTS:
		if not names.has(TargetFace.event_face(e[0])):
			lost.append(e[0])
	check(lost.is_empty(), "%d events of the fight have an expression %s" % [TargetFace.EVENTS.size(), str(lost)])
	var same: Array = []
	for n in ["angry", "rage", "attack shout", "pain", "fear", "smirk", "wide grin", "disgust", "sneer", "laugh"]:
		var v: PackedFloat32Array = TargetFace.pack(TargetFace.face(n))
		var apart: Array = [0.0, 0.0, 0.0] # brows, lids, mouth
		for group in [[0, ["brow_in", "brow_out"]], [1, ["lid", "low_lid"]], [2, ["corner_up", "corner_out"]]]:
			for key in group[1]:
				apart[group[0]] = maxf(apart[group[0]], absf(v[TargetFace.at(key)] - v[TargetFace.at(key) + 1]))
		if minf(minf(apart[0], apart[1]), apart[2]) < 0.04:
			same.append(n)
		var flat: PackedFloat32Array = TargetFace.pack(TargetFace.face(n), 0.0)
		if not is_equal_approx(flat[0], flat[1]):
			same.append(n + " (slider)")
	check(same.is_empty(), "strong expressions differ left to right in brows, lids and mouth; the slider takes it away %s" % str(same))

func _fight() -> void:
	var way := Vector3(0.0, 0.0, -1.0)
	await _marks(9.0)
	check(_face().name_now == "calm", "far from the rival he is calm (%s)" % _face().name_now)
	await _marks(3.0)
	check(_face().name_now == "focused", "close to him he is focused (%s)" % _face().name_now)
	player.apply_hitstun(0.3, -way * 5.0)
	await _frames(8)
	check(_face().name_now == "pain" and _value("lid", 1) < 0.35, "hit: pain, one eye shut (%s, %.2f)" % [_face().name_now, _value("lid", 1)])
	await _marks(3.0)
	player.apply_hitstun(0.36, -way * 12.0)
	await _frames(10)
	check(_face().name_now == "shock" and _value("open") > 0.7, "hit hard: shock, the mouth open %.1f cm (%s)" % [_value("open"), _face().name_now])
	await _marks(2.2)
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _frames(7)
	var before: String = _face().name_now
	await _frames(20)
	check(before == "rage" and _face().name_now == "attack shout", "heavy blow: %s, then %s" % [before, _face().name_now])
	check(_value("jaw") > 0.8, "a shout takes the jaw along (%.1f cm)" % _value("jaw"))
	await _marks(9.0)
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _frames(26)
	check(_face().name_now == "comic stare", "a heavy that hits air: a blank stare (%s)" % _face().name_now)
	player.apply_hitstun(0.3, -way * 5.0)
	await _frames(3)
	_face().stop_comic()
	await _frames(70)
	check(not _face().name_now.begins_with("comic"), "and it is gone within a second (%s)" % _face().name_now)
	ds.tuning["target_comic"] = false
	await _marks(9.0)
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _frames(26)
	check(not _face().name_now.begins_with("comic"), "switched off there are none (%s)" % _face().name_now)
	ds.tuning["target_comic"] = true
	# A parry: he smirks; the second blow of the string is a shout.
	await _marks(2.4)
	combat._perform_deflect_parry(rival, combat.target_stats[rival], false)
	await _frames(12)
	check(_face().name_now == "smirk" and absf(_value("corner_up", 1) - _value("corner_up", 0)) > 0.4, "after a parry: a smirk with one corner (%s)" % _face().name_now)
	await _marks(2.2)
	for _i in range(2):
		combat.tap_combo_last_ms = Time.get_ticks_msec()
		combat.trigger_tap_attack()
		await _frames(26)
	check(_face().name_now == "short shout" and _value("open") > 0.8, "the second light blow is a shout (%s, %.1f cm)" % [_face().name_now, _value("open")])
	# A blink, and eyes that stay with the rival.
	await _marks(9.0)
	ds.tuning["vrm_blink_s"] = 1.0
	var least: float = 9.0
	for _i in range(90):
		await _frames(1)
		least = minf(least, _value("lid"))
	check(least < 0.1, "he blinks (%.2f)" % least)
	ds.tuning["vrm_blink_s"] = 30.0
	player.is_locked_on = false
	rival.global_position = player.global_position + Vector3(6.0, 0.0, -6.0)
	var right: float = await _far_look()
	rival.global_position = player.global_position + Vector3(-6.0, 0.0, -6.0)
	var left: float = await _far_look()
	check(right * left < 0.0 and minf(absf(right), absf(left)) > 0.3, "his eyes go with the rival, first right, then left (%.2f, %.2f)" % [right, left])
	player.hp = player.max_hp * 0.1
	player.is_left_dragging = true # still walking: he has not given up
	player.left_touch_id = 5
	player.left_touch_start = Vector2(200.0, 400.0)
	player.left_touch_current = Vector2(226.0, 400.0)
	await _frames(20)
	check(_face().name_now == "rage", "almost beaten and still fighting: rage (%s)" % _face().name_now)
	player.is_left_dragging = false
	player.left_touch_id = -1
	await _frames(60)
	check(_face().name_now == "exhausted", "almost beaten and standing: exhausted (%s)" % _face().name_now)
	player.hp = player.max_hp

# A copy of the whole fighter (the playtest makes some) carries a face that nobody has set up: it only has to stay calm and quiet.
func _copied() -> void:
	var twin: Node3D = (player.custom_model_root as Node3D).duplicate() as Node3D
	player.get_parent().add_child(twin)
	await _frames(20)
	var faces: Array[Node] = twin.find_children("TargetFace", "SkeletonModifier3D", true, false)
	check(faces.is_empty() or str(faces[0].get("name_now")) == "calm", "a copy of him keeps a calm face (%d copied)" % faces.size())
	twin.free()

func _maker() -> void:
	var maker: Control = studio.find_child("ExpressionMaker", true, false)
	check(maker != null and studio.tab_container.get_tab_count() == 8, "the maker stands in a tab that was there before (%d tabs)" % studio.tab_container.get_tab_count())
	maker.load_face("smirk")
	maker._moved("open", 0, 1.2)
	maker._name.text = "Test Face"
	maker._event.selected = 1
	check(maker.save_face() and TargetFace.names().has("test face") and TargetFace.event_face("stand") == "test face", "an own face is saved under its name and belongs to the event")
	var back: Dictionary = TargetFace.face("test face")
	check(is_equal_approx(float(back.get("open", 0.0)), 1.2) and back.get("corner_up", 0.0) is Array, "it comes back as it was made %s" % str(back.get("corner_up", 0.0)))
	check(not str(FileAccess.get_file_as_string(TargetFace.FILE)).contains("test face"), "the game's own list is not touched")
	maker.set_on(true)
	await _frames(12)
	check(_face().name_now == "own" and _value("open") > 0.9, "he wears it while it is being made")
	maker.set_on(false)
	DirAccess.remove_absolute(TargetFace.OWN_FILE)
	TargetFace.load_all(true)

func _main() -> void:
	await _frames(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	TargetFace.load_all(true)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["rival_hp_mult", 40.0], ["target_taunt_s", 0.0], ["vrm_blink_s", 30.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _frames(30)
	rival = combat.primary_rival()
	check(player.active_skeleton.has_node("TargetFace") and _face().material != null, "he has a drawn face")
	_list()
	await _fight()
	await _copied()
	await _maker()
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak", TargetFace.OWN_FILE]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("FACE_TEST_PASS" if fails == 0 else "FACE_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
