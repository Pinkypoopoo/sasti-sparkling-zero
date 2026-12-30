extends CanvasLayer

# The robot of the phone app (MEASURE THE SPEED on its start page, phone.gd): it takes no finger from the glass, plays every test by itself, measures it, and at the end shows this build beside the last one.
#   one test per start of the app; where it stands is in user://robot/run.json, so after a crash or a phone call it goes on with the next one
#   stop without touching: a volume key twice within three seconds. The power button lets it sleep, on waking up the test begins again.
#   results: user://robot/ and Documents/ssz_robot/ (a page as a picture, the numbers, two pictures of every test)
# On a PC (for trying it): words after `--`: only=combat,boss  quick=0.2 (all times x 0.2)
const Plan := preload("res://play_all/robot/plan.gd")
const Meter := preload("res://play_all/robot/meter.gd")
const Search := preload("res://play_all/robot/search.gd")
const PhoneSide := preload("res://play_all/robot/phone_side.gd")
const Tests := preload("res://play_all/tests.gd")
const Keys := preload("res://keys.gd")
const DIR: String = "user://robot"
const RUN: String = DIR + "/run.json"
const HISTORY: String = DIR + "/history.json"
const GO_ON: String = DIR + "/go_on"    # it stands when the next start of the app belongs to the robot (robot_phone.sh writes it too)
const OWN_SAVE: String = DIR + "/own_save" # the player's save waits here while the tests start from the standard
const SAVES: Array[String] = ["dev_profile.json", "dev_profile.json.bak"]
const BONE := Color(0.96, 0.94, 0.88)
const NIGHT := Color(0.04, 0.03, 0.05)
const RED := Color(0.9, 0.2, 0.2)
const GREEN := Color(0.45, 0.85, 0.5)
const COUNTDOWN_S: float = 5.0
const LOAD_LIMIT_S: float = 150.0
const OLD_RUN_S: int = 3 * 3600
const STOP_WITHIN_MS: int = 3000
const HANG_S: float = 120.0     # no picture for so long: the app starts again by itself and goes on (_guard)

var run: Dictionary = {}
var blocked: int = 0            # fingers, real or not, that were turned away in this start
var quick: float = 1.0
var _own: Dictionary = {}       # words of the command line
var _meter: Meter = null
var _search: Search = null      # it listens from the first moment on
var _studio: Control = null
var _scene: Node = null
var _pad := Control.new()
var _line: String = ""
var _page: Array = []           # [text, colour, column x 0..1] rows of the end page
var _playing: bool = false
var _turn: int = 0 # which part is played: a long move of the part before must not go on playing in this one
var _hurt: bool = false         # something of Android lay over the game while it was measured
var _paused: bool = false
var _ending: bool = false
var _over: bool = false         # the end page stands and takes fingers again
var _volume: int = -1
var _volume_at: int = -100000
var _tick: float = 0.0
var _move: int = 0
var _alive_ms: int = 0          # written by the game's thread, read by the guard's
var _guard_thread: Thread = null
var _leave: bool = false

func _ready() -> void:
	name = "Robot"
	layer = 126
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 500
	Engine.set_meta("ssz_robot", true) # dev_studio.gd: Android's back gesture does nothing
	Input.emulate_mouse_from_touch = false
	get_tree().quit_on_go_back = false
	for a in OS.get_cmdline_user_args():
		_own[a.get_slice("=", 0)] = a.substr(a.find("=") + 1)
	quick = float(_own.get("quick", "1"))
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_draw_pad)
	add_child(_pad)
	DirAccess.make_dir_recursive_absolute(DIR)
	_search = Search.new()
	add_child(_search)
	_volume = PhoneSide.volume()
	_alive_ms = Time.get_ticks_msec()
	_guard_thread = Thread.new()
	_guard_thread.start(_guard.bind(float(_own.get("hang", HANG_S))))
	_begin.call_deferred()

func _exit_tree() -> void:
	_leave = true
	if _guard_thread != null and _guard_thread.is_started():
		_guard_thread.wait_to_finish()

# Nobody watches: when the game stands still for two minutes, Android is asked to start the app again, and this start ends. The next one counts it as stopped in
# the middle (_begin). While the phone sleeps the game stands still too; that is no hang.
func _guard(limit_s: float) -> void:
	while not _leave:
		OS.delay_msec(500)
		if _paused or _ending:
			_alive_ms = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - _alive_ms > int(limit_s * 1000.0):
			print("ROBOT_HANG, starting again")
			_write(GO_ON, "1")
			PhoneSide.start_again()
			OS.delay_msec(3000)
			OS.kill(OS.get_process_id())

# --- The player's own things ------------------------------------------------------------------------------------------------

static func goes_on() -> bool:
	if not FileAccess.file_exists(GO_ON):
		return false
	DirAccess.remove_absolute(GO_ON)
	return true

static func _keep_save() -> void:
	if DirAccess.dir_exists_absolute(OWN_SAVE):
		return
	DirAccess.make_dir_recursive_absolute(OWN_SAVE)
	for one in SAVES:
		if FileAccess.file_exists("user://" + one):
			DirAccess.rename_absolute("user://" + one, OWN_SAVE + "/" + one)

static func give_save_back() -> void:
	if not DirAccess.dir_exists_absolute(OWN_SAVE):
		return
	for one in SAVES:
		if FileAccess.file_exists("user://" + one):
			DirAccess.remove_absolute("user://" + one)
		if FileAccess.file_exists(OWN_SAVE + "/" + one):
			DirAccess.rename_absolute(OWN_SAVE + "/" + one, "user://" + one)
	DirAccess.remove_absolute(OWN_SAVE)

# --- The run ---------------------------------------------------------------------------------------------------------------

static func build() -> String:
	var b: Variant = _read("res://build_id.json")
	return str(b.get("hash", "?")) if b is Dictionary else "pc"

static func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null

static func _write(path: String, what: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(what, "\t") if path.get_extension() == "json" else str(what))
		f.close()

func _steps() -> Array:
	var only: PackedStringArray = str(_own.get("only", "")).split(",", false)
	return Plan.STEPS.filter(func(s: Dictionary) -> bool: return only.is_empty() or only.has(s["id"]))

func _begin() -> void:
	_keep_save()
	var old: Variant = _read(RUN)
	var now: int = int(Time.get_unix_time_from_system())
	if old is Dictionary and str(old.get("build", "")) == build() and now - int(old.get("began", 0)) < OLD_RUN_S and not bool(old.get("done", true)):
		run = old
		for k in ["step", "tries", "began"]:
			run[k] = int(run[k])
		if bool(run["open"]): # the last start did not come to its end
			run["tries"] += 1
			_note("%s stopped in the middle (%s)" % [_steps()[run["step"]]["name"], "the app was closed, closed by itself or hung"])
			if run["tries"] >= 2:
				run["step"] += 1
				run["tries"] = 0
			else: # measured again from its beginning
				_forget(_steps()[run["step"]]["id"])
	else:
		run = {"build": build(), "device": OS.get_model_name(), "android": OS.get_version(), "began": now, "step": 0, "tries": 0, "open": false, "done": false, "rows": [], "notes": [],
			"screen": "%d x %d" % [get_window().size.x, get_window().size.y], "panel_hz": roundi(DisplayServer.screen_get_refresh_rate()), "blocked": 0}
		var left: float = COUNTDOWN_S * quick
		while left > 0.0:
			_page = [["SSZ ROBOT", BONE], ["", BONE], ["Touch is off. It plays every test by itself, about %d minutes." % minutes(_steps(), quick), BONE], ["Stop: press a volume key twice.", RED],
				["", BONE], ["Best on the charger. It starts in %d" % ceili(left), BONE]]
			_pad.queue_redraw()
			await get_tree().process_frame
			if _ending: # stopped already, the end page stands
				return
			left -= get_process_delta_time()
		_page = []
	if _ending:
		return
	if run["step"] >= _steps().size():
		_finish()
	else:
		_step(_steps()[run["step"]])

static func minutes(steps: Array = Plan.STEPS, times: float = 1.0) -> int:
	var s: float = 0.0
	for one: Dictionary in steps:
		s += 12.0
		for p in one["parts"]:
			s += float(p[1]) * times + 3.0
	return ceili(s / 60.0)

func _note(what: String) -> void:
	run["notes"].append(what)
	print("ROBOT_NOTE ", what)

func _step(step: Dictionary) -> void:
	run["open"] = true
	_write(RUN, run)
	_page = [["LOADING  " + step["name"], BONE]]
	_pad.queue_redraw()
	for _i in range(3):
		await get_tree().process_frame
	for left in ["user://dev_profile.json", "user://dev_profile.json.bak"]: # every test starts from the standard, whatever the one before has saved
		if FileAccess.file_exists(left):
			DirAccess.remove_absolute(left)
	var t0: int = Time.get_ticks_msec()
	Tests.given = PackedStringArray(step["words"])
	OS.low_processor_usage_mode = false
	var what: String = Tests.arg("open")
	if what.ends_with(".gd"):
		_scene = (load(what) as GDScript).new()
		get_tree().root.add_child(_scene)
	else:
		get_tree().change_scene_to_file(what)
	if not await _standing(t0):
		if not _ending:
			_note("%s did not start within %d s" % [step["name"], LOAD_LIMIT_S])
			_next()
		return
	var load_ms: int = Time.get_ticks_msec() - t0
	var other_look: bool = _studio.player.data_store.quality_tier_index() != 4 # only the whole game: its own first look on this phone, not the best one
	_calm()
	if other_look: # changing it loads for up to two seconds, which once looked like a hang of the main menu
		_studio.player.apply_quality_tier()
		var until: int = Time.get_ticks_msec() + 20000
		for _i in range(90):
			await get_tree().process_frame
		while _studio.arena_loading() and Time.get_ticks_msec() < until and not _ending:
			await get_tree().process_frame
	_page = []
	_meter = Meter.new()
	add_child(_meter)
	_meter.studio = _studio
	for part: Array in step["parts"]:
		if str(part[4]).begins_with("world:") and not _with("guest").guest.more: # a phone with little memory has only the first world
			continue
		await _part(step, part, load_ms)
		if _ending or _paused:
			return
		load_ms = 0
	await _pictures(step)
	await _refusals(step)
	if not _ending:
		_next()

# The test stands: the game is there, its arena drawn, its shaders made, and the test says it is ready.
func _standing(t0: int) -> bool:
	while Time.get_ticks_msec() - t0 < int(LOAD_LIMIT_S * 1000.0):
		await get_tree().process_frame
		if _ending:
			return false
		if _studio == null:
			_studio = get_tree().root.find_child("DevStudio", true, false)
			continue
		if not _studio.is_node_ready() or _studio.arena_loading():
			continue
		_studio.perf_hud.calib_pending = false
		var lab: Node = _with("ready_now")
		if (lab == null or lab.get("ready_now")) and (_with("begun") == null or _with("begun").get("begun")) and (_with("warm") == null or _with("warm").get("warm")):
			for _i in range(30):
				await get_tree().process_frame
			return true
	return false

func _with(what: String) -> Node:
	for one: Node in get_tree().root.get_children():
		if one != self and what in one:
			return one
	return null

# Nothing may change the picture's cost while it is measured, and the phone does not shake for ten minutes.
func _calm() -> void:
	_lend({"perf_governor_enabled": false, "auto_quality": false, "thermal_guard_enabled": false, "perf_auto_bench": false, "haptics_enabled": false, "teach_seen": true, "quality_tier": 4.0})
	_studio.governor.release()
	if _studio.menu.page == _studio.menu.Page.WELCOME: # a phone that never had the game would show "First fight?" instead of the menu
		_studio.menu.open(_studio.menu.Page.MAIN)
	for one: Node in get_tree().root.get_children():
		if one.get("_help") is Label:
			(one.get("_help") as Label).visible = false
		if one.get("help") is bool:
			one.set("help", false)

func _lend(what: Dictionary) -> void:
	_studio.player.data_store.borrow(what)

func _part(step: Dictionary, part: Array, load_ms: int) -> void:
	var row: Dictionary = {"test": step["id"], "part": part[0], "scale": part[2]}
	if load_ms > 0:
		row["load_ms"] = load_ms
	Engine.max_fps = _studio.paced(_studio.panel_hz_cached)
	var set_it: String = part[4]
	if set_it.begins_with("key:"):
		_tap(OS.find_keycode_from_string(set_it.substr(4)))
	elif set_it.begins_with("arena:"):
		var at: int = Time.get_ticks_msec()
		_studio.travel_to_region(int(set_it.substr(6)))
		_studio.combat.reset_duel()
		await get_tree().process_frame
		while (_studio.arena_loading() or not _studio.perf_hud._loaded()) and Time.get_ticks_msec() - at < 40000:
			await get_tree().process_frame
		row["load_ms"] = Time.get_ticks_msec() - at
	elif set_it.begins_with("cap:"):
		Engine.max_fps = int(set_it.substr(4))
	elif set_it.begins_with("tune:"):
		for pair: String in set_it.substr(5).split(","):
			_lend({pair.get_slice("=", 0): float(pair.get_slice("=", 1))})
	elif set_it == "dragon":
		_without("") # the animals are back
		_tap(KEY_F3)
	elif set_it == "boss":
		await _with("guest").on_the_round()
	elif set_it.begins_with("world:"):
		_with("guest").in_world(set_it.substr(6))
	elif set_it.begins_with("off:"):
		_without(set_it.substr(4))
	_lend({"render_scale": float(part[2])})
	_studio.player.apply_render_scale()
	seed(7000)
	_move = 0
	_hurt = false
	_line = "%d / %d   %s: %s" % [run["step"] + 1, _steps().size(), step["name"], part[0]]
	_playing = true
	_play(part[3])
	await _real(1.5 * quick) # what is new on the picture is made in the first second; it is not measured
	_meter.begin()
	var secs: float = float(part[1]) * quick
	await _real(secs)
	if _ending or _paused:
		return
	row.merge(_meter.row())
	_playing = false
	row["sharp"] = snappedf(get_viewport().scaling_3d_scale, 0.01)
	row["arena_from"] = _studio.arena_batch.bake_origin
	row["hz"] = roundi(DisplayServer.screen_get_refresh_rate())
	row["heat"] = PhoneSide.heat()
	row["disturbed"] = _hurt
	row["memory"] = PhoneSide.memory()
	run["rows"].append(row)
	print("ROBOT_ROW ", JSON.stringify(row))
	_write(RUN, run)
	await _real(0.3 * quick)

func _real(secs: float) -> void:
	var until: int = Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until and not _ending and not _paused:
		await get_tree().process_frame

func _without(part: String) -> void:
	var nave: Node = _with("guest")
	if nave == null:
		return
	if not has_meta("nave"):
		set_meta("nave", nave.guest.world.look.duplicate())
	var was: Dictionary = get_meta("nave")
	for k in ["grass", "lines", "animals"]:
		nave.guest.world.tune(k, 0.0 if k == part else was[k])

# --- Playing ---------------------------------------------------------------------------------------------------------------

func _play(how: String) -> void:
	var next_reset: int = 0
	_turn += 1
	var mine: int = _turn
	while _playing and mine == _turn and not _ending and not _paused:
		var combat: Node = _studio.combat
		var player: Node3D = _studio.player
		if run["step"] < _steps().size() and _steps()[run["step"]]["id"] not in ["boss", "game"]:
			player.hp = player.max_hp
			if str(combat.result_state) != "" and Time.get_ticks_msec() > next_reset:
				combat.reset_duel()
				next_reset = Time.get_ticks_msec() + 1000
		player.mana = player.max_mana
		match how:
			"fight":
				var move: Array = Plan.MOVES[_move % Plan.MOVES.size()]
				_move += 1
				_meter.doing = move[0]
				await _do(move[0], move[1])
			"bench":
				var hud: Node = _studio.perf_hud
				var act: String = hud.BOT_ACTIONS[_move % hud.BOT_ACTIONS.size()]
				hud._bot_step = _move
				_move += 1
				_meter.doing = act
				hud._bot_act(act)
				await _real(hud.BOT_STEP_SEC)
			"giant":
				_meter.doing = "giant spell"
				_tap(KEY_F8)
				await _real(2.5)
			"signs":
				await _signs(Plan.SIGNS[_move % Plan.SIGNS.size()])
				_move += 1
			_:
				_meter.doing = "standing"
				await _real(0.25)

func _signs(row: Array) -> void:
	var c: Node = _studio.combat
	_meter.doing = "hand signs " + " ".join(PackedStringArray(row))
	var until: int = Time.get_ticks_msec() + 1500
	while not c.signs.can_begin(c) and Time.get_ticks_msec() < until and not _ending: # he lands first
		await get_tree().process_frame
	_studio.player.mana = _studio.player.max_mana
	c.signs.rest_s = 0.0
	if c.signs.begin(c):
		for one: String in row:
			await _real(0.35)
			if c.signs.on and not _ending:
				c.signs._sign(c, one)
	await _real(5.0 if row.size() == 4 else 1.4)

func _do(what: String, secs: float) -> void:
	var binds: Dictionary = _studio.player.data_store.key_binds
	match what:
		"spell":
			var slots: Dictionary = _studio.player.data_store.spell_slots
			var slot: Dictionary = slots[slots.keys()[_move % slots.size()]]
			_studio.combat._cast_matched_spell(str(slot.get("sequence", "")).to_upper().replace(" ", ""))
		"awaken":
			_studio.combat.trigger_eclipse_awakening()
		_:
			if what.begins_with("hold "):
				var code: int = Keys.key_of(binds, what.substr(5))
				_key(code, true)
				await _real(secs)
				_key(code, false)
				return
			_tap(Keys.key_of(binds, what))
	await _real(secs)

func _tap(code: int) -> void:
	_key(code, true)
	for _i in range(2):
		await get_tree().process_frame
	_key(code, false)

func _key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code as Key
	e.physical_keycode = code as Key
	e.pressed = down
	Input.parse_input_event(e)

# Two pictures of the test while the fight goes on; they are taken after the measuring because taking one costs a moment.
func _pictures(step: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_playing = true
	_play("look" if step["id"] == "game" else "fight")
	for i in range(2):
		await _real(1.3 * quick)
		await RenderingServer.frame_post_draw
		if _ending or _paused:
			return
		_shoot("%s_%d" % [step["id"], i + 1])
	_playing = false
	if str(step["id"]).begins_with("arena") and step["id"] != "arenas":
		await _heavy_picture(step["id"])

# Did the phone refuse a shader in this test? Then find out which one (search.gd). On a phone that takes them all this costs nothing.
func _refusals(step: Dictionary) -> void:
	var heard: int = _search.ear.count()
	if (heard == 0 and not _own.has("pretend")) or _ending or _paused:
		return
	_meter.doing = "looking for the refused shader"
	_line = "%s: this phone refuses a shader, looking for its name" % step["name"]
	var found: Array[Dictionary] = await _search.find(_studio, str(_own.get("pretend", "")))
	if _ending or _paused:
		return
	if not run.has("refused"):
		run["refused"] = []
	run["refused"].append({"test": step["id"], "while_loading": heard, "tried": _search.tried, "engine_made": _search.engine_made, "found": found})
	print("ROBOT_REFUSED ", JSON.stringify(run["refused"][-1]))
	_write(RUN, run)

func _shoot(called: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	img.resize(1400, roundi(1400.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_jpg("%s/%s.jpg" % [_out(), called], 0.85)

# The black and white drawing of a heavy hit stands for two or three pictures only: struck by hand, caught while it stands.
func _heavy_picture(called: String) -> void:
	var impact: Node = _studio.find_child("TargetImpact", true, false)
	if impact == null:
		return
	impact.strike(_studio.combat.primary_rival().global_position + Vector3.UP, 1.0)
	for _i in range(40):
		await RenderingServer.frame_post_draw
		if _ending or _paused:
			return
		if impact.drawing > 0:
			_shoot(called + "_hit")
			return
	_note("%s: the drawing of a heavy hit did not come" % called)

# --- From test to test, and the end ----------------------------------------------------------------------------------------

func _next() -> void:
	run["blocked"] = int(run["blocked"]) + blocked
	blocked = 0
	run["step"] += 1
	run["tries"] = 0
	run["open"] = false
	_write(RUN, run)
	_again()

# Every test gets a fresh start of the app. Where Android does not do that, the next one is opened in the same start.
func _again() -> void:
	_playing = false
	print("ROBOT_AGAIN step ", run["step"])
	_page = [["NEXT TEST", BONE]]
	_line = ""
	_pad.queue_redraw()
	await get_tree().process_frame
	_write(GO_ON, "1")
	if PhoneSide.start_again():
		await get_tree().create_timer(5.0, true, false, true).timeout
		_note("Android did not start the app again, the next test ran in the same start")
	DirAccess.remove_absolute(GO_ON)
	for one: Node in get_tree().root.get_children():
		if one != self:
			one.queue_free()
	if _meter != null:
		_meter.queue_free()
	_meter = null
	_studio = null
	_scene = null
	_paused = false
	remove_meta("nave")
	Engine.time_scale = 1.0
	get_tree().paused = false
	for _i in range(5):
		await get_tree().process_frame
	_begin()

func _out() -> String:
	var base: String = "/storage/emulated/0/Documents" if OS.get_name() == "Android" else ProjectSettings.globalize_path("user://")
	var stamp: String = Time.get_datetime_string_from_unix_time(int(run["began"])).replace(":", "").replace("T", "_")
	var dir: String = "%s/ssz_robot/%s_%s" % [base, run["build"], stamp]
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		dir = ProjectSettings.globalize_path("%s/%s_%s" % [DIR, run["build"], stamp])
		DirAccess.make_dir_recursive_absolute(dir)
	return dir

func _finish(why: String = "") -> void:
	_playing = false
	_ending = true
	if why != "":
		_note(why)
	run["done"] = true
	run["open"] = false
	run["blocked"] = int(run["blocked"]) + blocked
	_write(RUN, run)
	var past: Variant = _read(HISTORY)
	var history: Array = past if past is Array else []
	var before: Dictionary = {}
	for one: Dictionary in history: # the newest run of another build, else the newest of this one
		if before.is_empty() or str(one["build"]) != run["build"] or str(before["build"]) == run["build"]:
			before = one
	_fill_page(before)
	if not (run["rows"] as Array).is_empty():
		var short: Array = []
		for r: Dictionary in run["rows"]:
			short.append({"test": r["test"], "part": r["part"], "avg_fps": r["avg_fps"], "low1_fps": r["low1_fps"], "worst_ms": r["worst_ms"], "gpu_ms": r["gpu_ms"], "freezes": r["freezes"]})
		history.append({"build": run["build"], "began": run["began"], "rows": short})
		_write(HISTORY, history.slice(-30))
	var dir: String = _out()
	_write(dir + "/robot.json", run)
	get_tree().paused = true
	AudioServer.set_bus_mute(0, true)
	_pad.queue_redraw()
	for _i in range(4):
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/result.png")
	for one: Node in get_tree().root.get_children(): # nothing left to warm the phone with
		if one != self:
			one.queue_free()
	for _i in range(3):
		await get_tree().process_frame
	give_save_back()
	_over = true
	_pad.queue_redraw()
	DisplayServer.screen_set_keep_on(false)
	OS.low_processor_usage_mode = true
	print("ROBOT_DONE ", dir)
	if _own.has("quit"):
		get_tree().quit()

func _fill_page(before: Dictionary) -> void:
	var was: Dictionary = {}
	for r: Dictionary in before.get("rows", []):
		was["%s/%s" % [r["test"], r["part"]]] = r
	_page = [["SSZ ROBOT   build %s   %s   %s" % [run["build"], run["device"], run["screen"]], BONE]]
	_page.append([["test", "fps", "1 % low", "slowest", "chip ms", "freezes", "against " + str(before.get("build", "-")) if not before.is_empty() else ""], Color(BONE, 0.6)])
	var hot: int = -1
	var room: float = -1.0
	var most: Dictionary = {}
	for r: Dictionary in run["rows"]:
		var tells: String = ""
		var colour: Color = BONE
		var old: Variant = was.get("%s/%s" % [r["test"], r["part"]])
		if old is Dictionary and float(old["avg_fps"]) > 0.0:
			var gain: float = 100.0 * (float(r["avg_fps"]) / float(old["avg_fps"]) - 1.0)
			tells = "%+d %%" % roundi(gain)
			colour = GREEN if gain > 4.0 else (RED if gain < -4.0 else BONE)
		_page.append([["%s, %s%s" % [r["test"], r["part"], " *" if r["disturbed"] else ""], "%d" % roundi(r["avg_fps"]), "%d" % roundi(r["low1_fps"]), "%d ms" % roundi(r["worst_ms"]), "%.1f" % float(r["gpu_ms"]), str(int(r["freezes"])), tells], colour])
		hot = maxi(hot, int(r["heat"]["status"]))
		room = maxf(room, float(r["heat"]["room"]))
		if r.has("memory") and (most.is_empty() or r["memory"]["app"] > most["memory"]["app"]):
			most = r
	var heat: String = "" if hot < 0 else "Heat: %s. " % ["cool", "a little warm", "warm", "hot, Android slowed it down", "very hot", "very hot", "very hot"][mini(hot, 6)]
	if not most.is_empty() and most["memory"]["app"] > 0:
		_page.append(["Most memory: %d MB in %s, %s (graphics %d MB). The phone had %d MB left." % [most["memory"]["app"], most["test"], most["part"], most["video_mb"], most["memory"]["free"]], Color(BONE, 0.8)])
	_page.append(["%sTouches turned away: %d. Everything is saved in Documents/ssz_robot." % [heat, int(run["blocked"])], Color(BONE, 0.8)])
	var refused: Dictionary = {} # name and place -> the tests
	for one: Dictionary in run.get("refused", []):
		if (one["found"] as Array).is_empty():
			refused["a shader, not found among %d" % int(one["tried"])] = true
		for f: Dictionary in one["found"]:
			refused["%s (%s)" % [f["shader"], f["on"]]] = true
	for n: String in refused.keys().slice(0, 4):
		_page.append(["Refused by this phone: " + n, RED])
	for n: String in (run["notes"] as Array).slice(-3):
		_page.append([n, RED])
	print("ROBOT_PAGE ", JSON.stringify(_page.map(func(x: Array) -> Variant: return x[0])))

# --- The picture on top ----------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_alive_ms = Time.get_ticks_msec()
	var home: Node = get_parent()
	if get_index() != home.get_child_count() - 1: # the last child is the first to be asked about a finger
		home.move_child.call_deferred(self, -1)
	_tick += delta
	if _tick < 0.25:
		return
	_tick = 0.0
	if _line != "":
		_pad.queue_redraw()
	var now: int = PhoneSide.volume()
	if now != _volume and not _ending:
		var at: int = Time.get_ticks_msec()
		_volume = now
		if at - _volume_at < STOP_WITHIN_MS:
			_finish("stopped with the volume key")
		_volume_at = at

func _draw_pad() -> void:
	var size: Vector2 = _pad.size
	var u: float = size.y / 648.0
	var font: Font = ThemeDB.fallback_font
	if _page.is_empty():
		if _line != "":
			_pad.draw_rect(Rect2(0.0, size.y - 30.0 * u, size.x, 26.0 * u), Color(NIGHT, 0.7))
			_pad.draw_string(font, Vector2(0.0, size.y - 11.0 * u), "%s   %d fps   touch is off, volume key twice = stop" % [_line, Engine.get_frames_per_second()], HORIZONTAL_ALIGNMENT_CENTER, size.x, int(14.0 * u), BONE)
		return
	_pad.draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	var table: bool = _page.size() > 7
	var high: float = minf(30.0, 560.0 / float(_page.size())) * u if table else 44.0 * u
	var y: float = 34.0 * u if table else size.y * 0.5 - high * float(_page.size()) * 0.4
	for row: Array in _page:
		if row[0] is Array:
			var x: Array[float] = [0.05, 0.40, 0.48, 0.57, 0.67, 0.76, 0.85]
			for i in range(x.size()):
				_pad.draw_string(font, Vector2(size.x * x[i], y), str(row[0][i]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(high * 0.62), row[1])
		else:
			_pad.draw_string(font, Vector2(size.x * 0.05, y), str(row[0]), HORIZONTAL_ALIGNMENT_LEFT if table else HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.9, int(high * 0.62), row[1])
		y += high
	if _over:
		var r: Rect2 = _way_back()
		_pad.draw_rect(r, RED)
		_pad.draw_string(font, Vector2(r.position.x, r.get_center().y + 6.0 * u), "BACK TO THE START PAGE", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(16.0 * u), BONE)

func _way_back() -> Rect2:
	var u: float = _pad.size.y / 648.0
	return Rect2(_pad.size.x * 0.5 - 150.0 * u, 594.0 * u, 300.0 * u, 48.0 * u)

func _go_back() -> void:
	_over = false
	print("ROBOT_BACK")
	if PhoneSide.start_again():
		await get_tree().create_timer(2.0, true, false, true).timeout
	get_tree().quit()

# --- No finger gets through ------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse or event is InputEventGesture or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		if event is InputEventScreenTouch and event.is_pressed():
			if _over and _way_back().has_point((event as InputEventScreenTouch).position):
				_go_back()
			blocked += 1

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if _over:
				_go_back()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_hurt = true
		NOTIFICATION_APPLICATION_PAUSED: # power button, home, a call: Android stops the game here
			_hurt = true
			_paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			if _paused and not _ending and _studio != null:
				_back_again.call_deferred()
			_paused = false

func _forget(id: String) -> void:
	run["rows"] = (run["rows"] as Array).filter(func(r: Dictionary) -> bool: return r["test"] != id)

# Asleep in the middle of a test: that test is measured again from its beginning (twice at most, _begin counts).
func _back_again() -> void:
	_forget(_steps()[run["step"]]["id"])
	_write(RUN, run)
	_paused = true
	_again()
