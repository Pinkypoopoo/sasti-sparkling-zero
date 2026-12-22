extends SceneTree

# Item k: prices the LOW tier GPU savers and compares frame pacing on this PC. Needs a real display. Run:
#   godot --path . --resolution 2400x1080 -s res://tools/perf_savers.gd -- savers|pacing|compiles
# savers:   LOW tier, third person at fight distance; every saver is measured against "all as shipped" in alternating
#           windows (median GPU ms), stills go to /tmp/ssz_stills/perf_savers/<name>.png.
# pacing:   HIGH tier; the engine limiter at the screen rate against vsync alone, then the 60 cap (late %, 1% low, spread).
# compiles: after a region has loaded and warmed up, runs every bench action once and lists shader compiles per action.
# The user's profile is restored afterwards.

const PerfHud := preload("res://perf_hud.gd")
const OUT: String = "/tmp/ssz_stills/perf_savers"
const ROUNDS: int = 5
const WINDOW_FRAMES: int = 90
const SETTLE_FRAMES: int = 30
const PACE_SEC: float = 8.0
const WATCHDOG_MS: int = 280000
# [name, {tuning key: value}]
const SAVERS: Array = [
	["as_shipped", {}],
	["no_occluder_fade", {"perf_low_occluder_fade": false}],
	["simple_cel", {"perf_low_simple_cel": true}],
	["layers_off", {"perf_low_layers": 0.0}],
	["scale_055", {"low_scale_055": true}],
	["all_four", {"perf_low_occluder_fade": false, "perf_low_simple_cel": true, "perf_low_layers": 0.0, "low_scale_055": true}],
]

var scene_node: Node = null
var player: Node3D = null
var combat: Node = null
var studio: Control = null
var saved_profile := PackedByteArray()
var had_profile: bool = false

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("PERF_SAVERS_FAIL: needs a real display")
		quit(1)
		return
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	DirAccess.make_dir_recursive_absolute(OUT)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("PERF_SAVERS_FAIL: watchdog")
		_restore()
		quit(1)
		return true
	return false

func _restore() -> void:
	if had_profile:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH))

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _setup(tier: float) -> void:
	await create_timer(1.5).timeout
	player = scene_node.get_node("Player")
	combat = scene_node.get_node("CombatManager")
	studio = scene_node.get_node("DevStudio")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	var ds: Node = player.data_store
	ds.tuning["auto_quality"] = false
	ds.tuning["quality_tier"] = tier
	ds.tuning["render_scale"] = float(ds.tier_profile(int(tier))["scale"])
	ds.tuning["cam_view_lock"] = 1
	ds.tuning["immortal_mode"] = true
	player.apply_quality_tier()
	studio.travel_to_region(0)
	combat.reset_duel()
	await create_timer(2.0).timeout
	studio._sync_perf_sliders()

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "savers"
	match mode:
		"pacing":
			await _pacing()
		"compiles":
			await _compiles()
		_:
			await _savers()
	_restore()
	print("PERF_SAVERS_DONE")
	quit(0)

func _set_saver(values: Dictionary) -> void:
	for row in SAVERS:
		for key in (row[1] as Dictionary):
			player.data_store.tuning[key] = CombatData.TUNING_DEFAULTS[key]
	for key in values:
		player.data_store.tuning[key] = values[key]
	studio._sync_perf_sliders()

func _savers() -> void:
	await _setup(0.0)
	# No limiter: the GPU stays at full clock, so windows compare.
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var costs: Dictionary = {}
	for r in range(ROUNDS):
		for row in SAVERS:
			_set_saver(row[1])
			Engine.max_fps = 0
			await _frames(SETTLE_FRAMES)
			var window: Array = []
			for _i in range(WINDOW_FRAMES):
				await process_frame
				window.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			window.sort()
			if not costs.has(row[0]):
				costs[row[0]] = []
			(costs[row[0]] as Array).append(window[window.size() >> 1])
			if r == 0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s.png" % [OUT, row[0]])
	var base: Array = costs["as_shipped"]
	for row in SAVERS:
		var saved: Array = []
		for i in range(ROUNDS):
			saved.append(float(base[i]) - float(costs[row[0]][i]))
		saved.sort()
		var mid: Array = (costs[row[0]] as Array).duplicate()
		mid.sort()
		print("SAVER %-18s gpu %.2f ms  saved %.2f ms (rounds %.2f .. %.2f)" % [row[0], float(mid[ROUNDS >> 1]), float(saved[ROUNDS >> 1]), float(saved[0]), float(saved[-1])])

func _pacing() -> void:
	await _setup(2.0)
	studio.governor.set_process(false)
	var hz: int = studio.panel_hz_cached
	print("PACING screen %d Hz, vsync mode %d" % [hz, DisplayServer.window_get_vsync_mode()])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	for _r in range(2):
		for row in [["limiter+vsync", hz], ["vsync only", 0], ["cap 60", 60]]:
			Engine.max_fps = int(row[1])
			await create_timer(1.0).timeout
			var ms := PackedFloat32Array()
			var last: int = Time.get_ticks_usec()
			var until: int = last + int(PACE_SEC * 1000000.0)
			while last < until:
				await process_frame
				var now: int = Time.get_ticks_usec()
				ms.append(float(now - last) / 1000.0)
				last = now
			var s: Dictionary = PerfHud.summarize(ms, ms.size())
			print("PACING %-14s avg %.1f  1%%low %.1f  late %.2f%%  spread %.2f ms  worst %.1f ms" % [row[0], s["avg_fps"], s["low1_fps"], s["late_pct"], s["sd_ms"], s["worst_ms"]])

# mesh = when a mesh is loaded, surface = when it enters the scene, draw = while drawing (the one that stalls a frame),
# spec = background specialisation.
func _compile_kinds() -> Array[int]:
	var out: Array[int] = []
	for monitor in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		out.append(int(Performance.get_monitor(monitor)))
	return out

func _compiles() -> void:
	await _setup(0.0)
	var hud: Control = studio.perf_hud
	var total: int = 0
	# What enters the scene mid-fight: a mesh or material the warm-up has not seen compiles on its first frame.
	node_added.connect(func(n: Node) -> void:
		if n is GeometryInstance3D and not studio.arena_loading():
			print("ADDED during '%s': %s (%s) under %s" % [hud._bot_label, n.name, n.get_class(), n.get_parent().name]))
	for region in range(3):
		studio.travel_to_region(region)
		combat.reset_duel()
		while studio.arena_loading():
			await process_frame
		await create_timer(1.0).timeout
		for i in range(PerfHud.BOT_ACTIONS.size()):
			var before: int = PerfHud.compile_count()
			var kinds: Array[int] = _compile_kinds()
			var worst: float = 0.0
			hud._bot_step = i
			player.hp = player.max_hp
			hud._bot_act(PerfHud.BOT_ACTIONS[i])
			var until: int = Time.get_ticks_msec() + 900
			var last: int = Time.get_ticks_usec()
			while Time.get_ticks_msec() < until:
				await process_frame
				worst = maxf(worst, float(Time.get_ticks_usec() - last) / 1000.0)
				last = Time.get_ticks_usec()
			var n: int = PerfHud.compile_count() - before
			total += n
			if n > 0:
				var now: Array[int] = _compile_kinds()
				print("COMPILES region %d, %s: canvas %d mesh %d surface %d draw %d spec %d, worst frame %.1f ms" % [region, hud._bot_label,
					now[0] - kinds[0], now[1] - kinds[1], now[2] - kinds[2], now[3] - kinds[3], now[4] - kinds[4], worst])
	print("COMPILES total %d" % total)
