extends SceneTree

# Gate [29]: sound. The recordings are there and licensed, eight and more sound at once, a parry never cuts a punch, variants and pitch
# change from blow to blow, effects and music have their own volume, each arena and the menu has its own looping track, a heavy hit and
# a KO pull the music down, and a blow is a whoosh first and crack + thud on contact.
#   godot --headless --path . -s res://sound_test.gd      (real time: fades and players run on the clock, not on frames)

const SoundBank := preload("res://sound_bank.gd")
var failures: Array[String] = []
var player: Node3D = null
var combat: Node = null
var studio: Control = null
var fx: Node = null
var bank: Node = null
var _had: bool = false
var _saved := PackedByteArray()

func _initialize() -> void:
	_had = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had:
		_saved = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _bus_db(bus: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))

func _main() -> void:
	await _wait(0.6)
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	studio = root.find_child("DevStudio", true, false)
	fx = player.dash_vfx
	bank = fx.sounds
	bank.no_device = false
	combat.ai_mode = combat.AIMode.STATIC_BAG
	player.data_store.tuning["immortal_mode"] = true
	_check_files()
	_check_doors()
	await _check_pool()
	await _check_volumes()
	await _check_music()
	await _check_blow()
	if _had:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("SOUND_TEST_PASS" if failures.is_empty() else "SOUND_TEST_FAIL: %d check(s) failed" % failures.size())
	root.get_child(root.get_child_count() - 1).queue_free()
	await _wait(0.2)
	quit(0 if failures.is_empty() else 1)

func _check_files() -> void:
	var bad := PackedStringArray()
	var files: int = 0
	var bytes: int = 0
	for key in SoundBank.SETS:
		for take in bank._streams[key]:
			files += 1
			var wav := take as AudioStreamWAV
			if wav == null or wav.stereo or wav.loop_mode != AudioStreamWAV.LOOP_DISABLED or wav.get_length() < 0.05 or wav.get_length() > 2.5 or wav.mix_rate != 44100:
				bad.append(str(key))
			else:
				bytes += wav.data.size()
	check(bad.is_empty() and files == 43, "43 recordings load: mono, 44.1 kHz, 0.05-2.5 s, none loops (%.0f KB in memory) %s" % [bytes / 1024.0, ", ".join(bad)])
	var small := PackedStringArray()
	for need in ["swing", "swing_heavy", "crack", "thud", "guard", "parry", "dash", "cast", "ko", "tap", "flesh", "drop"]:
		if (bank._streams[need] as Array).size() < 3:
			small.append(need)
	check(small.is_empty(), "three variants each: swing, crack, thud, guard, parry, dash, cast, KO, menu tap %s" % ", ".join(small))
	# Every file has its row, every row its file.
	var table: String = FileAccess.get_file_as_string("res://docs/AUDIO_LICENCES.md")
	var missing := PackedStringArray()
	for dir in ["res://audio/sfx", "res://audio/music"]:
		for file in DirAccess.get_files_at(dir):
			if (file.ends_with(".wav") or file.ends_with(".ogg")) and not table.contains("| %s |" % file):
				missing.append(file)
	var rows: int = 0
	for line in table.split("\n"):
		if line.contains(".wav |") or line.contains(".ogg |"):
			rows += 1
			if not line.contains("CC0 1.0") or not line.contains("https://"):
				missing.append(line.left(30))
	check(missing.is_empty() and rows == 47, "docs/AUDIO_LICENCES.md names author, page and CC0 for all 47 files (%d rows) %s" % [rows, ", ".join(missing)])

# Every name that any script plays has a sound behind it.
func _check_doors() -> void:
	var silent := PackedStringArray()
	var seen: Dictionary = {}
	var by_text := RegEx.create_from_string("play_sfx\\(\"([a-z_]+)\"")
	var by_name := RegEx.create_from_string("\\b(SFX_[A-Z_]+): String = \"([a-z_]+)\"")
	for file in DirAccess.get_files_at("res://"):
		if file.ends_with(".gd") and not file.ends_with("_test.gd"):
			var code: String = FileAccess.get_file_as_string("res://" + file)
			for m in by_text.search_all(code):
				seen[m.get_string(1)] = true
			for m in by_name.search_all(code):
				seen[m.get_string(2)] = true
	for cue in seen:
		if not bank.has_cue(cue):
			silent.append(cue)
	check(silent.is_empty() and seen.size() >= 20, "all %d cues in the code have a sound %s" % [seen.size(), ", ".join(silent)])

func _check_pool() -> void:
	bank.stop_effects()
	await _wait(0.1)
	for cue in ["punch_heavy", "punch_light", "parry", "guard", "ko", "slash"]:
		fx.play_sfx(cue)
	check(bank.voices_busy() >= 8 and bank.VOICES >= 8, "six cues in one frame sound together (%d of %d players)" % [bank.voices_busy(), bank.VOICES])
	bank.stop_effects()
	await _wait(0.1)
	fx.play_sfx("punch_heavy")
	var punch: Array[Dictionary] = bank.played.duplicate(true)
	fx.play_sfx("parry")
	fx.play_sfx("deflect_clang")
	var alive: int = 0
	for p in punch:
		var v: AudioStreamPlayer = bank._voices[int(p["voice"])]
		alive += 1 if v.playing and v.stream == bank._streams[p["set"]][int(p["take"])] else 0
	check(punch.size() == 3 and alive == 3, "a parry on top of a heavy punch leaves the punch alone (%d of %d parts play on)" % [alive, punch.size()])
	# All players busy with low sounds: a parry finds a place, and nothing small takes it back.
	bank.stop_effects()
	await _wait(0.1)
	for i in range(bank.VOICES):
		bank._start("ko", -40.0, 1.0, 1)
	fx.play_sfx("parry")
	var at: int = int(bank.played[0]["voice"]) if not bank.played.is_empty() else -1
	for i in range(30):
		bank._start("tap", -40.0, 1.0, 1)
	check(at >= 0 and bank._rank[at] == 4 and bank._voices[at].stream in bank._streams["parry"], "with every player busy the parry still sounds and thirty taps do not cut it")
	bank.stop_effects()
	await _wait(0.1)
	# Variety.
	var takes: Array[int] = []
	var pitches: Dictionary = {}
	for i in range(24):
		bank._last_at.clear()
		bank.stop_effects()
		bank.play("punch_light")
		takes.append(int(bank.played[0]["take"]))
		pitches[snappedf(float(bank.played[0]["pitch"]), 0.001)] = true
	var repeats: int = 0
	for i in range(1, takes.size()):
		repeats += 1 if takes[i] == takes[i - 1] else 0
	var low: float = pitches.keys().min()
	var high: float = pitches.keys().max()
	check(repeats == 0 and takes.has(0) and takes.has(1) and takes.has(2) and pitches.size() > 12 and low >= 1.1 * 0.94 - 0.001 and high <= 1.1 * 1.06 + 0.001, "24 light hits: never the same variant twice running, pitch %.2f-%.2f" % [low, high])
	bank._last_at.clear()
	fx.play_sfx("shatter")
	var count: int = bank.voices_busy()
	fx.play_sfx("shatter")
	check(bank.voices_busy() == count, "two calls for one event sound once")
	bank.stop_effects()

func _check_volumes() -> void:
	var ds: Node = player.data_store
	bank._duck_until = 0.0
	bank._duck_db = 0.0
	ds.tuning["sfx_volume"] = 0.5
	ds.tuning["music_volume"] = 1.0
	await _wait(0.15)
	var a := Vector2(_bus_db(SoundBank.BUS_FX), _bus_db(SoundBank.BUS_MUSIC))
	ds.tuning["music_volume"] = 0.25
	await _wait(0.15)
	var b := Vector2(_bus_db(SoundBank.BUS_FX), _bus_db(SoundBank.BUS_MUSIC))
	ds.tuning["sfx_volume"] = 1.0
	await _wait(0.15)
	var c := Vector2(_bus_db(SoundBank.BUS_FX), _bus_db(SoundBank.BUS_MUSIC))
	check(absf(a.x + 6.02) < 0.1 and absf(a.y) < 0.1 and absf(b.x - a.x) < 0.1 and absf(b.y + 12.04) < 0.1 and absf(c.x) < 0.1 and absf(c.y - b.y) < 0.1, "effects and music each follow their own slider (%s %s %s dB)" % [a, b, c])
	var menu: GDScript = load("res://main_menu.gd")
	var steps: Array[float] = [0.6]
	for i in range(6):
		steps.append(menu.call("next_volume", steps[-1]))
	check(steps == [0.6, 0.75, 1.0, 0.0, 0.25, 0.5, 0.75], "the Settings rows step through 0-100 %% (%s)" % str(steps))
	ds.tuning["sfx_volume"] = 0.75
	ds.tuning["music_volume"] = 0.75

func _check_music() -> void:
	var heard: Dictionary = {}
	for region in range(3):
		studio.travel_to_region(region)
		await _until(func() -> bool: return bank.deck_playing() and (bank._decks[bank._live].stream as AudioStream).resource_path.contains(SoundBank.TRACKS[region]) and bank._deck_gain[bank._live] >= 0.99, 6.0)
		var tune := bank._decks[bank._live].stream as AudioStreamOggVorbis
		if tune != null and tune.loop and tune.get_length() > 60.0 and bank._decks[bank._live].playing:
			heard[tune.resource_path.get_file()] = snappedf(tune.get_length(), 0.1)
	check(heard.size() == 3, "each arena has its own looping track (%s)" % str(heard))
	var other: AudioStreamPlayer = bank._decks[1 - bank._live]
	check(await _until(func() -> bool: return not other.playing, 3.0), "the last arena's track has faded out")
	# The real menu: the HUD picks the track ten times a second, so a mere play_music("menu") was a race against the arena's own track.
	studio.menu.open()
	var ok: bool = await _until(func() -> bool: return bank.deck_playing() and (bank._decks[bank._live].stream as AudioStream).resource_path.ends_with("menu.ogg"), 6.0)
	check(ok, "the menu has its own")
	studio.menu.close()
	# Ducking, on the bus.
	await _wait(1.4)
	var calm: float = _bus_db(SoundBank.BUS_MUSIC)
	bank._last_at.clear()
	fx.play_sfx("punch_light")
	await _wait(0.05)
	var light: float = _bus_db(SoundBank.BUS_MUSIC)
	fx.play_sfx("punch_heavy")
	await _wait(0.05)
	var heavy: float = _bus_db(SoundBank.BUS_MUSIC)
	await _wait(0.9)
	var back: float = _bus_db(SoundBank.BUS_MUSIC)
	fx.play_sfx("ko")
	await _wait(0.4)
	var ko: float = _bus_db(SoundBank.BUS_MUSIC)
	check(absf(light - calm) < 0.1 and absf(calm - heavy - 7.0) < 0.5 and absf(back - calm) < 0.2 and absf(calm - ko - 20.0) < 0.5, "a heavy hit pulls the music down 7 dB and lets it back, a KO 20 dB, a light hit leaves it (%.1f, %.1f, %.1f, %.1f, %.1f dB)" % [calm, light, heavy, back, ko])
	# Ink Cut: silence, then everything is back.
	await _wait(3.0)
	fx.begin_ink_duck()
	await _wait(0.6)
	var hushed := Vector2(_bus_db(SoundBank.BUS_FX), _bus_db(SoundBank.BUS_MUSIC))
	fx.end_ink_duck(true)
	await _wait(0.05)
	check(hushed.x <= -79.0 and hushed.y <= -79.0 and absf(_bus_db(SoundBank.BUS_MUSIC) - calm) < 0.1 and fx.last_sfx_cue == "ink_cut_crack", "the Ink Cut fades effects and music to silence and gives both back (%s dB)" % hushed)

# The arm is heard when it sets off, the blow on the tick of the damage; a blocked blow is a guard, not a punch.
func _check_blow() -> void:
	studio.travel_to_region(0)
	var rival: Node3D = combat.primary_rival()
	var s: Dictionary = combat.target_stats[rival]
	var said := PackedStringArray()
	var right: bool = true
	for blow in [["tap", func() -> void: combat.trigger_tap_attack(), "slash", "punch_light"], ["heavy", func() -> void: combat.trigger_fast_swipe(Vector2.DOWN, 500.0), "slash_heavy", "punch_heavy"], ["blocked tap", func() -> void: combat.trigger_tap_attack(), "slash", "guard"]]:
		combat.reset_duel()
		combat.ai_mode = combat.AIMode.STATIC_BAG
		rival.global_position = Vector3(0.0, 1.0, 0.0)
		player.global_position = Vector3(0.0, 0.9, 2.2)
		player.is_locked_on = true
		player.lock_target = rival
		player.state = PlayerController.MoveState.GROUND
		player.hitstop_timer = 0.0
		await _wait(0.3)
		if blow[0] == "blocked tap":
			combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
			s["guard_timer"] = 5.0
			s["ai_state"] = combat.AIState.IDLE
			s["state_timer"] = 5.0
			rival.look_at(Vector3(0.0, 1.0, 2.2), Vector3.UP, false)
		var hp: float = float(s["hp"])
		fx.sfx_history.clear()
		(blow[1] as Callable).call()
		var first: Array = fx.sfx_history.duplicate()
		for i in range(90):
			await physics_frame
			if float(s["hp"]) < hp - 0.01:
				break
		var landed: Array = fx.sfx_history.duplicate()
		right = right and first == [blow[2]] and ["punch_", "punch_face_", "punch_body_"].any(func(where: String) -> bool: return landed.has(str(blow[3]).replace("punch_", where))) and (blow[3] != "guard" or not landed.any(func(cue: String) -> bool: return cue.begins_with("punch_")))
		said.append("%s: %s then %s" % [blow[0], str(first), str(landed.slice(1))])
		combat.ai_mode = combat.AIMode.STATIC_BAG
	check(right, "whoosh when the arm sets off, crack and thud on contact (%s)" % "; ".join(said))
	player.is_defeated = true
	fx.sfx_history.clear()
	player.trigger_ragdoll_ko(0.2, Vector3.ZERO)
	check(fx.sfx_history.has("ko"), "going down has the KO sound too")
	player.is_defeated = false
