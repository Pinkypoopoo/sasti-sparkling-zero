class_name DevStudio
extends Control

const StallLog := preload("res://stall_log.gd")
const HudBatch = preload("res://hud_batch.gd")
var _hb: HudBatch = HudBatch.new()

const WorldStoryScript = preload("res://world_story.gd")
const FlameP5PvPScript = preload("res://flame_p5_pvp.gd")
const ArenaBatch := preload("res://arena_batch.gd")
const ShaderWarmup := preload("res://shader_warmup.gd")
const ArenaBounds := preload("res://arena_bounds.gd")
const LookDirector := preload("res://look_director.gd")
const LookEditor := preload("res://look_editor.gd")
const CameraZones := preload("res://camera_zones.gd")
const CameraZone := preload("res://camera_zone.gd")
const PerfHudScript = preload("res://perf_hud.gd")
const PerfGovernor = preload("res://perf_governor.gd")
const FightDirector = preload("res://fight_director.gd")
const AutoBench = preload("res://auto_bench.gd")
const AutoPvp = preload("res://auto_pvp.gd")
const MainMenu := preload("res://main_menu.gd")
var menu: Control = null
const GradeEditor = preload("res://grade_editor.gd")
const DisplayRefresh = preload("res://display_refresh.gd")
const Calibration = preload("res://calibration.gd")
var fp_mod: Node = null

@onready var player: PlayerController = get_node_or_null("../Player") as PlayerController
@onready var combat: GestureCombat = get_node_or_null("../CombatManager") as GestureCombat
@onready var world_env: WorldEnvironment = get_node_or_null("../WorldEnvironment") as WorldEnvironment
@onready var floor_mesh: MeshInstance3D = get_node_or_null("../Floor/MeshInstance3D") as MeshInstance3D
@onready var sun_light: DirectionalLight3D = get_node_or_null("../DirectionalLight3D") as DirectionalLight3D

var telemetry: Label
var btn_menu: Button
var dev_panel: PanelContainer
var tab_container: TabContainer
# The chosen cap (index into FPS_CAPS) lives in the profile, so it survives a restart (Tab 8 perf_fps_cap, menu FPS row).
var fps_mode_idx: int:
	get:
		return clampi(int(round(player.data_store.tuning_get("perf_fps_cap", 0.0))), 0, FPS_CAPS.size() - 1) if player != null and player.data_store != null else 0
	set(value):
		if player != null and player.data_store != null:
			player.data_store.tuning["perf_fps_cap"] = float(clampi(value, 0, FPS_CAPS.size() - 1))
var region_idx: int = 0
var guest_place: String = ""               # another country stands over the three arenas (world_lab/): what it is called. The benchmark then stays in it
const FPS_CAPS: Array[int] = [0, 60, 90, 120, 165, 40]   # 0 = match the display's refresh rate; the index is saved, so new ones go last
const FPS_ORDER: Array[int] = [0, 5, 1, 2, 3, 4]         # the order the FPS row steps through
var story_mgr: Node = null
var story_node_title: Label = null
var story_node_desc: Label = null
var story_progress_lbl: Label = null
var story_apex_lbl: Label = null
var story_choices_box: VBoxContainer = null
# Wave 3: the 5-chamber Ink Labyrinth controls in Tab 7.
var labyrinth_start_btn: Button = null
var labyrinth_status_lbl: Label = null
var labyrinth_choice_box: VBoxContainer = null
# V8 Task 8/11: the region's Seinen HUD accent, cached once per region switch.
var region_hud_accent: Color = Color(0.86, 0.26, 0.30)
# V8 Task 6: last tier forwarded to dash_vfx, so the 10 Hz sync is an int compare.
var _dash_quality_applied: int = -1
# V11: serial so a region re-apply only swaps the LUT when the index actually changed.
var _lut_serial: int = 0

const REGION_NAMES: Array[String] = ["INK_CATHEDRAL", "BLAME_MEGASTRUC", "GOTHIC_ECLIPSE"]

# --- V8 Task 1B: 3-stage BOSS RUSH, one row in the P5 blade list -------------
# Stage N is region N, so the rush never spawns a second rival: the KO that
# already grades the duel ends a stage and _apply_region() re-tunes the SAME
# guardian for the next one.
const BOSS_RUSH_STAGES: int = 3
# V8 Task 2: a cleared stage pays 35% of max HP - a gauntlet is never a free heal.
const BOSS_RUSH_HEAL_RATIO: float = 0.35
const BOSS_RUSH_SEPARATION: float = 7.0
var boss_rush_active: bool = false
var boss_rush_stage: int = 0
var boss_rush_clears: int = 0
var boss_rush_complete: bool = false
# Cumulative ledger, reset by start_boss_rush()/abort_boss_rush() and graded by
# compute_boss_rush_rank() only once the third guardian falls.
var boss_rush_elapsed: float = 0.0
var boss_rush_damage_taken: float = 0.0
var boss_rush_parries: int = 0
var boss_rush_finishers: int = 0
var boss_rush_rank: String = ""
var boss_rush_score: int = 0
var boss_rush_heals: int = 0
var last_boss_rush_summary: Dictionary = {}

# --- Mobile touch layout -----------------------------------------------------
# The 8 sections keep their engine tab names (verify.sh + combat_test assert them)
# but the tiny native tab bar is hidden and replaced by this 2 x 4 pill grid.
const ExpressionMaker := preload("res://expression_maker.gd")
const MOBILE_TAB_LABELS: Array[String] = [
	"1 · CAMERA", "2 · PROFILE", "3 · MOVES", "4 · SPELLS",
	"5 · SHADERS", "6 · WORLD", "7 · STORY", "8 · TUNING"
]
const TOUCH_ROW_H: float = 44.0
const TOUCH_PILL_H: float = 48.0
const BALANCE_PATH: String = "user://balance_values.txt"

var tab_pills: Array[Button] = []
var pause_button: Button = null
var pause_badge: Label = null
var god_button: Button = null
var boss_rush_button: Button = null
var copy_button: Button = null
var panel_telemetry: Label = null
var toast_label: Label = null
var dev_backdrop: ColorRect = null
var toast_timer: float = 0.0

var telemetry_accum: float = 0.0
var panel_hz_cached: int = 60
var combat_feel_vb: VBoxContainer = null
var result_overlay: PanelContainer = null
var result_title: Label = null
var result_sub: Label = null
var result_visible: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The panel must keep ticking (telemetry, toast, pause badge) while
	# get_tree().paused freezes the duel, so sliders can be tuned live.
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	panel_hz_cached = _screen_max_hz()
	_build_ui()
	_build_live_tuner()
	_build_build_label()
	_apply_display_mode()
	fp_mod = FlameP5PvPScript.new()
	fp_mod.name = "FlameP5PvPModule"
	add_child(fp_mod)
	fp_mod.call("setup_module", player, combat, self)
	_attach_pvp_rematch_button()
	_sync_seinen_visibility()
	combat.touch = touch
	sync_touch()
	get_viewport().size_changed.connect(sync_touch)
	perf_hud = PerfHudScript.new()
	perf_hud.setup(player, combat, self)
	add_child(perf_hud)
	governor = PerfGovernor.new()
	governor.name = "PerfGovernor"
	governor.player = player
	governor.studio = self
	add_child(governor)
	director = FightDirector.new()
	director.setup(player, combat, self)
	add_child(director)
	auto_bench = AutoBench.new()
	auto_bench.setup(self, perf_hud)
	add_child(auto_bench)
	auto_pvp = AutoPvp.new() # LAN PvP test hook: inert unless the launch carries "ssz_pvp ..." (auto_pvp.gd)
	auto_pvp.setup(self)
	add_child(auto_pvp)
	player.fight_director = director
	menu = MainMenu.new()
	menu.setup(self)
	add_child(menu)
	move_child(menu, 0) # above the HUD this node paints, below its panels and popups
	run = FiveRun.new()
	run.setup(self)
	add_child(run)
	teach = TeachFight.new()
	teach.setup(self)
	add_child(teach)
	move_child(teach, 0)
	signs_hud = SignsHud.new()
	signs_hud.setup(self)
	add_child(signs_hud)
	move_child(signs_hud, 0)
	get_tree().quit_on_go_back = false # Android back walks the screens (go_back), it never drops the player out
	apply_frame_cap()
	if OS.has_feature("template") and DisplayServer.get_name() != "headless" and _tune_bool("pc_fullscreen", true):
		set_fullscreen(true)
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		perf_hud.calib_pending = Calibration.record_for(OS.get_model_name()).is_empty()
	arena_batch = ArenaBatch.new()
	arena_batch.setup(player, story_mgr)
	get_parent().add_child.call_deferred(arena_batch)
	arena_bounds = ArenaBounds.new()
	arena_bounds.name = "ArenaBounds"
	arena_batch.bounds = arena_bounds
	get_parent().add_child.call_deferred(arena_bounds)
	camera_zones = CameraZones.new()
	camera_zones.name = "CameraZones"
	player.camera_zones = camera_zones
	get_parent().add_child.call_deferred(camera_zones)
	shader_warmup = ShaderWarmup.new()
	shader_warmup.setup(player)
	add_child(shader_warmup)
	# V8 Task 8/11: the initial arena boot runs the same region path as travel, so
	# region 0 spawns its landmark silhouettes + atmosphere on the first frame.
	call_deferred("_apply_region", region_idx)
	_open_menu_at_start.call_deferred()
	# V11: the initial arena boot also picks up the region LUT the same way travel does.
	# All three are built here: the first visit to a region used to pay for it.
	for r in range(3):
		_apply_region_lut(r)
	_apply_region_lut(region_idx)

var arena_batch: Node = null
# Milliseconds each part of the last region load took, for the benchmark card.
var load_parts: Dictionary = {}
var arena_bounds: Node3D = null
var look_director: Node = null
var look_editor: Control = null
var camera_zones: Node3D = null
var _zone_label: Label = null
# Finger holding the FPP/TPP button, and since when.
var _view_btn_down_ms: int = -1
# A dragged radius slider rebuilds the arena once it settles.
const RADIUS_SETTLE_S: float = 0.35
var _radius_pending: float = -1.0
var _radius_settle_s: float = 0.0
var shader_warmup: Control = null
var perf_hud: Control = null
var auto_bench: Node = null
var auto_pvp: Node = null
var governor: Node = null
var director: Control = null
# The frame cap first-launch tuning chose for this phone (0 = none).
var tuned_cap: float = 0.0
var refused_90: bool = false # the screen stayed at another rate when 90 was asked for: 60 is used instead

func run_sustained() -> void:
	if perf_hud == null:
		return
	if dev_panel.visible:
		_toggle_dev_panel()
	teach.stop()
	run.stop()
	if not perf_hud.start_sustained():
		_show_toast("Sustained test unavailable (already running, or in a PvP match)")

func run_calibration() -> void:
	if perf_hud == null:
		return
	if dev_panel.visible:
		_toggle_dev_panel()
	teach.stop()
	run.stop()
	if not perf_hud.start_calibration():
		_show_toast("Tuning unavailable (already running, or in a PvP match)")

# Tab 8 button: close the panel, unpause and let the bot fight.
func run_benchmark(ab: bool = false) -> void:
	if perf_hud == null:
		return
	if dev_panel.visible:
		_toggle_dev_panel()
	teach.stop()
	run.stop()
	if not (perf_hud.start_ab() if ab else perf_hud.start_benchmark()):
		_show_toast("Benchmark unavailable (already running, or in a PvP match)")

func in_menu() -> bool:
	return menu != null and menu.is_open()

# The teaching fight is on (teach_fight.gd).
const TeachFight := preload("res://teach_fight.gd")
const TargetLook := preload("res://target_look.gd")
const Feedback := preload("res://feedback.gd")
var feedback: Feedback = Feedback.new() # what a tester can copy
var target_tier: TargetLook = null # the tier above ULTRA
const FiveRun := preload("res://five_run.gd")
var run: FiveRun = null # the five-fight run
var teach: Control = null

func teaching() -> bool:
	return teach != null and teach.on

# The menu opens when the game was started for a person: from the boot scene, not from a test, a bench or a PvP rehearsal.
# (OtaConfirm is the timer boot.gd leaves at the root; APKs built before the menu existed have it too.)
func _open_menu_at_start() -> void:
	if not get_tree().root.has_node("OtaConfirm") or not _tune_bool("menu_at_start", true):
		return
	if not auto_pvp.cfg.is_empty() or FileAccess.file_exists(AutoBench.REMOTE_ARGS_PATH) or not AutoBench.parse_remote(OS.get_cmdline_user_args()).is_empty():
		return
	menu.open(MainMenu.Page.MAIN if _tune_bool("teach_seen", false) else MainMenu.Page.WELCOME)

# Android back button and Esc: closes the top-most thing. From a fight it opens the pause menu, from there back to the fight.
func go_back() -> void:
	var modal: Control = fp_mod.get("pvp_modal") if fp_mod != null else null
	if dev_panel.visible:
		_toggle_dev_panel()
	elif in_menu():
		menu.back()
	elif modal != null and modal.visible:
		modal.visible = false
	elif tuner_open:
		toggle_live_tuner()
	elif result_visible:
		menu.to_main()
	elif fp_mod != null:
		_abort_active_ink_cut_safe("pause")
		fp_mod.call("toggle_p5_pause")

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready() and OS.get_name() == "Android": # a new drawing surface knows nothing of the old one's wish
		_asked_again = 0
		get_tree().create_timer(1.0).timeout.connect(apply_frame_cap)
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and not Engine.has_meta("ssz_robot"): # the robot app plays alone
		go_back()

# Which hand plays. A key of the game or a real mouse button takes the touch buttons off the picture, a finger brings them back at once (and that
# touch already counts). Emulated events are the one wearing the other's costume and say nothing.
const Keys := preload("res://keys.gd")
var fingers: bool = true

func _note_hand(event: InputEvent) -> void:
	var now: bool = fingers
	if event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		now = true
	elif TouchLayout.pretend.is_empty() and ((event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION) or (event.is_pressed() and Keys.used(event))):
		now = false
	if now != fingers:
		fingers = now
		queue_redraw()

func pads_shown() -> bool:
	return fingers or menu.page == MainMenu.Page.LAYOUT

# PC: the whole screen or a window. Kept in the save; a build starts with it, a run from the project folder stays a window.
func set_fullscreen(on: bool) -> void:
	if not player.is_desktop_pc():
		return
	player.data_store.tuning["pc_fullscreen"] = on
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)

func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

func _input(event: InputEvent) -> void:
	_note_hand(event)
	if event is InputEventKey and event.is_pressed() and not event.is_echo() and (event as InputEventKey).keycode == KEY_F11 and player.is_desktop_pc():
		set_fullscreen(not is_fullscreen())
		menu.refresh()
		player.data_store.save_to_disk(player, combat)
		get_viewport().set_input_as_handled()
		return
	if in_menu():
		if menu.take_key(event):
			get_viewport().set_input_as_handled()
			return
		var esc: bool = event is InputEventKey and (event as InputEventKey).pressed and not event.is_echo() and (event as InputEventKey).keycode == KEY_ESCAPE
		if esc:
			go_back()
		if esc or menu.handle(event):
			get_viewport().set_input_as_handled()
		return
	if player and player.is_captured_mouse_touch(event):
		return
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed and fp_mod and bool(fp_mod.get("p5_pause_active")):
		_handle_p5_blade_tap((event as InputEventScreenTouch).position)
		return
	# V11: when Ink Cut is active the right-side Gesture ATK pad is fully suppressed
	# so a drawing swipe/tap can never be misinterpreted as a stray attack. Capture
	# is a strict fresh-down lock: only a NEW press inside the edge ring, armed and
	# no existing pointer, becomes the Ink Cut pointer; every secondary finger and
	# any pre-held pointer is ignored.
	var ink_active: bool = false
	if combat != null and combat.has_method("is_ink_cut_active") and combat.is_ink_cut_active():
		ink_active = true
	if ink_active:
		if event is InputEventScreenTouch:
			var _te := event as InputEventScreenTouch
			if _te.pressed:
				_ink_cut_touch_pressed(_te)
			else:
				_ink_cut_touch_released(_te)
			return
		if event is InputEventScreenDrag:
			_ink_cut_touch_dragged(event)
			return
		if event is InputEventMouseButton:
			_ink_cut_mouse_button(event)
			return
		if event is InputEventMouseMotion:
			_ink_cut_mouse_moved(event)
			return
	# When Ink Cut is NOT active, clear any stale capture state and fall through to
	# the normal Gesture/MOVE+ATK touch path.
	if not ink_active and _ink_cut_pointer_id != -1:
		_ink_cut_pointer_id = -1
		_ink_cut_pts.clear()
	if event is InputEventScreenTouch:
		var _te := event as InputEventScreenTouch
		if _te.pressed:
			_handle_mobile_touch_pressed(_te.position)
		else:
			_handle_mobile_touch_released(_te.position)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# Tab belongs to Lock-On, so the Dev Studio lives on F1.
		if event.keycode == KEY_F1:
			_toggle_dev_panel()
		elif event.keycode == KEY_H and not (get_viewport().gui_get_focus_owner() is LineEdit):
			toggle_trailer_hud()
		elif event.keycode == KEY_T and not (get_viewport().gui_get_focus_owner() is LineEdit):
			toggle_live_tuner()
		elif event.keycode == KEY_ESCAPE:
			go_back()

# PC only: the pointer is captured while fighting and freed for any UI. Applied on
# change, so a menu that frees the mouse is never overridden mid-frame.
var _pc_capture_wanted: bool = true

func _sync_pc_mouse_capture(menu_open: bool) -> void:
	if not player.is_desktop_pc():
		return
	var modal: Control = (fp_mod.get("pvp_modal") as Control) if fp_mod else null
	var tuning_live: bool = tuner_panel != null and tuner_panel.visible
	var want: bool = not menu_open and not tuning_live and not dev_panel.visible and combat.result_state == "" and not combat.is_ink_cut_active() and not combat.build_mode_active and not (modal != null and modal.visible)
	if want == _pc_capture_wanted:
		return
	_pc_capture_wanted = want
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if want else Input.MOUSE_MODE_VISIBLE)

# V7 Task 2: chunky rematch trigger inside the existing PvP lobby panel, so a
# finished round can be restarted without adding a 9th dev tab.
func _attach_pvp_rematch_button() -> void:
	if fp_mod == null:
		return
	var modal: Control = fp_mod.get("pvp_modal") as Control
	if modal == null or modal.get_child_count() == 0:
		return
	var box: VBoxContainer = modal.get_child(0) as VBoxContainer
	if box == null or box.has_node("PvpRematchButton"):
		return
	var rematch: Button = Button.new()
	rematch.name = "PvpRematchButton"
	rematch.visible = false # only between two rounds of a live match (flame_p5_pvp.gd)
	rematch.text = "[ REQUEST REMATCH ]"
	rematch.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
	rematch.focus_mode = Control.FOCUS_NONE
	rematch.modulate = Color(1.0, 0.92, 0.45)
	rematch.pressed.connect(func():
		if fp_mod != null and fp_mod.has_method("request_rematch"):
			fp_mod.call("request_rematch")
	)
	box.add_child(rematch)

func _toggle_dev_panel() -> void:
	dev_panel.visible = not dev_panel.visible
	if dev_backdrop:
		dev_backdrop.visible = dev_panel.visible
	if dev_panel.visible:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if _tuner_dirty:
			_tuner_dirty = false
			_rebuild_combat_feel()
		_apply_mobile_widgets(tab_container)
		_sync_tab_pills(tab_container.current_tab)
	else:
		# Closing the panel must never leave the duel frozen with no resume button.
		_set_paused(false)
		_show_toast("")
		if player and player.is_desktop_pc():
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _build_ui() -> void:
	telemetry = Label.new()
	telemetry.position = Vector2(16, 12)
	telemetry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	telemetry.add_theme_color_override("font_color", Color(0.25, 0.98, 0.75))
	telemetry.add_theme_color_override("font_outline_color", Color.BLACK)
	telemetry.add_theme_constant_override("outline_size", 4)
	add_child(telemetry)

	# One large, reliable tap target. Everything else lives in the in-game menu.
	btn_menu = Button.new()
	btn_menu.text = "MENU" # place, size and opacity: touch_layout.gd
	_style_plate(btn_menu, Color(0.72, 0.71, 0.7))
	btn_menu.pressed.connect(func(): if fp_mod: fp_mod.call("toggle_p5_pause"))
	add_child(btn_menu)

	_build_result_overlay()

	# Backdrop blocker: while the panel is open it consumes every touch, so a tap
	# can never fall through to the MOVE / ATK orbs drawn underneath.
	dev_backdrop = ColorRect.new()
	dev_backdrop.color = Color(0.0, 0.0, 0.0, 0.55)
	dev_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dev_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	dev_backdrop.visible = false
	add_child(dev_backdrop)

	dev_panel = PanelContainer.new()
	dev_panel.visible = false
	# Full-bleed on a phone instead of a fixed 820x500 box: every control stays
	# inside the thumb arc and nothing is clipped by a narrow portrait viewport.
	dev_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dev_panel.offset_left = 8
	dev_panel.offset_top = 8
	dev_panel.offset_right = -8
	dev_panel.offset_bottom = -8
	dev_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	dev_panel.theme = _build_mobile_theme()
	add_child(dev_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	dev_panel.add_child(root_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "SASTI SPARKLING ZERO — DEV STUDIO"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	header.add_child(title)
	var close_b := Button.new()
	close_b.text = "X"
	close_b.custom_minimum_size = Vector2(56, TOUCH_PILL_H)
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.pressed.connect(_toggle_dev_panel)
	header.add_child(close_b)
	root_vbox.add_child(header)

	# --- Telemetry & quick controls ----------------------------------------
	var tel_row := HBoxContainer.new()
	tel_row.add_theme_constant_override("separation", 10)
	panel_telemetry = Label.new()
	panel_telemetry.text = "FPS - · - ms · TS 1.00 · -"
	panel_telemetry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_telemetry.add_theme_color_override("font_color", Color(0.25, 0.98, 0.75))
	panel_telemetry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tel_row.add_child(panel_telemetry)
	pause_badge = Label.new()
	pause_badge.text = "PAUSED"
	pause_badge.visible = false
	pause_badge.add_theme_color_override("font_color", Color(1.0, 0.22, 0.3))
	pause_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tel_row.add_child(pause_badge)
	root_vbox.add_child(tel_row)

	var quick := GridContainer.new()
	quick.columns = 3
	quick.add_theme_constant_override("h_separation", 8)
	quick.add_theme_constant_override("v_separation", 8)
	pause_button = Button.new()
	pause_button.text = "[ PAUSE ]"
	pause_button.custom_minimum_size = Vector2(0, TOUCH_PILL_H)
	pause_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(_toggle_pause)
	quick.add_child(pause_button)
	god_button = Button.new()
	god_button.text = "[ GOD MODE ]"
	god_button.toggle_mode = true
	god_button.custom_minimum_size = Vector2(0, TOUCH_PILL_H)
	god_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	god_button.focus_mode = Control.FOCUS_NONE
	god_button.toggled.connect(_set_sandbox_immortal)
	quick.add_child(god_button)
	copy_button = Button.new()
	copy_button.text = "[ COPY ALL ]"
	copy_button.custom_minimum_size = Vector2(0, TOUCH_PILL_H)
	copy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_button.focus_mode = Control.FOCUS_NONE
	copy_button.pressed.connect(_export_all_values)
	quick.add_child(copy_button)
	root_vbox.add_child(quick)

	toast_label = Label.new()
	toast_label.text = ""
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(toast_label)

	# 2 x 4 thumb-sized category grid. Every one of the 8 sections is exactly one
	# tap away, with no horizontal < > arrow scrolling on a phone.
	var pill_grid := GridContainer.new()
	pill_grid.columns = 4
	pill_grid.add_theme_constant_override("h_separation", 8)
	pill_grid.add_theme_constant_override("v_separation", 8)
	root_vbox.add_child(pill_grid)

	tab_container = TabContainer.new()
	tab_container.tabs_visible = false
	tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_container.tab_changed.connect(_sync_tab_pills)
	root_vbox.add_child(tab_container)

	_build_tab_physics()
	_build_tab_races()
	_build_tab_moves()
	_build_tab_spells()
	_build_tab_visuals()
	_build_tab_world_and_char()
	_build_tab_world_map()
	_build_tab_combat_feel()

	for i in range(tab_container.get_tab_count()):
		var pill := Button.new()
		pill.text = MOBILE_TAB_LABELS[i] if i < MOBILE_TAB_LABELS.size() else tab_container.get_tab_title(i)
		pill.toggle_mode = true
		pill.focus_mode = Control.FOCUS_NONE
		pill.custom_minimum_size = Vector2(0, TOUCH_PILL_H)
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.add_theme_font_size_override("font_size", 14)
		var idx := i
		pill.pressed.connect(func(): _select_tab(idx))
		pill_grid.add_child(pill)
		tab_pills.append(pill)
	_select_tab(0)
	_apply_mobile_widgets(tab_container)
	_set_sandbox_immortal(_sandbox_immortal())

var result_row: HBoxContainer = null

func _build_result_overlay() -> void:
	result_overlay = PanelContainer.new()
	result_overlay.visible = false
	result_overlay.anchor_left = 0.5
	result_overlay.anchor_top = 0.5
	result_overlay.anchor_right = 0.5
	result_overlay.anchor_bottom = 0.5
	result_overlay.offset_left = -330
	result_overlay.offset_top = -105
	result_overlay.offset_right = 330
	result_overlay.offset_bottom = 105
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.02, 0.04, 0.96)
	sb.border_color = Color(0.95, 0.15, 0.22, 0.95)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	result_overlay.add_theme_stylebox_override("panel", sb)
	add_child(result_overlay)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	result_overlay.add_child(vb)

	result_title = Label.new()
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_title.add_theme_font_size_override("font_size", 46)
	vb.add_child(result_title)

	result_sub = Label.new()
	result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(result_sub)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	result_row = row

	var b_retry := Button.new()
	b_retry.text = "REMATCH"
	b_retry.custom_minimum_size = Vector2(0, 64)
	b_retry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_retry.pressed.connect(_on_retry_pressed)
	row.add_child(b_retry)

	# Block U: the two other ways on. Combat Feel stays in Tab 8 (Settings > All sliders).
	for entry in [["CHANGE FIGHTER", func() -> void: menu.change_fighter()], ["MAIN MENU", func() -> void: menu.to_main()]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(entry[1])
		row.add_child(b)
	for b in row.get_children():
		_style_result_button(b as Button, b == b_retry)
		_thumb_buttons.append(b as Button)

# Buttons that are real nodes and must be as high as a thumb needs (touch_layout.gd knows how much that is on this screen).
var _thumb_buttons: Array[Button] = []

# MENU and TUNE look like the painted plates beside them (LOCK, ART).
func _style_plate(b: Button, col: Color) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col)
	b.add_theme_color_override("font_pressed_color", Color(0.03, 0.02, 0.04))
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = _flat_box(SEINEN_INK_BONE if state == "pressed" else Color(0.05, 0.05, 0.08, 0.72), col, 0)
		box.set_border_width_all(2)
		b.add_theme_stylebox_override(state, box)

# The result card's buttons wear the menu's look: near-black slabs, bone text, one crimson edge.
func _style_result_button(b: Button, lead: bool) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", SEINEN_INK_BONE)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = SEINEN_INK_BONE if state == "pressed" else (Color(0.3, 0.04, 0.06) if lead else Color(0.085, 0.075, 0.095))
		box.border_color = SEINEN_INK_CRIMSON if lead else Color(SEINEN_INK_BONE, 0.55)
		box.border_width_left = 6
		box.border_width_bottom = 2
		box.set_content_margin_all(8)
		b.add_theme_stylebox_override(state, box)
	b.add_theme_color_override("font_pressed_color", Color(0.03, 0.02, 0.04))

func _on_retry_pressed() -> void:
	# V11: a RETRY is a fresh duel; tear down any live Ink Cut first so the next
	# round can never start with a half-committed cut stroke attached.
	_abort_active_ink_cut_safe("mode_switch")
	if fp_mod != null and fp_mod.is_p2p_connected:
		fp_mod.request_rematch() # both players have to ask
		return
	if combat: combat.reset_duel()

func _on_tune_pressed() -> void:
	dev_panel.visible = true
	if dev_backdrop:
		dev_backdrop.visible = true
	_select_tab(7)

# V11: single teardown funnel for the active Ink Cut. Clears the local capture
# state and tells combat to abort; combat's TimeScaleArbiter restores 1.0 so a
# paused/mode-switched tree can never leak a 0.15 slow-mo.
func _abort_active_ink_cut_safe(reason: String) -> void:
	_ink_cut_pointer_id = -1
	_ink_cut_pts.clear()
	if combat != null and combat.has_method("abort_ink_cut"):
		combat.abort_ink_cut(reason)

var _result_at_ms: int = 0

# VICTORY and the rank card come one after the other: the title first for ui_victory_s, then the rank card
# (the overlay keeps only its RETRY / COMBAT FEEL row).
func _victory_title_phase() -> bool:
	if not result_visible or combat == null or _match_result() != "VICTORY":
		return false
	return Time.get_ticks_msec() - _result_at_ms < int(_tune_float("ui_victory_s", 1.6) * 1000.0)

# "" | "VICTORY" | "DEFEAT". In a linked match the round decides (the local stand-in has no KO of its own).
func _match_result() -> String:
	if in_menu() or teaching(): # the teaching fight has its own last line
		return ""
	if fp_mod != null and fp_mod.is_p2p_connected:
		if fp_mod.match_state.round_state in ["KO", "REMATCH_READY"]:
			return "VICTORY" if fp_mod.match_state.remote_hp_ratio <= fp_mod.match_state.local_hp_ratio else "DEFEAT"
		return ""
	return combat.result_state

# Any card that ends something: a won or lost fight (a linked match has no result_state of its own), a benchmark, the menus.
func end_card_open() -> bool:
	return in_menu() or (fp_mod != null and bool(fp_mod.get("p5_pause_active"))) or perf_hud.card_visible or combat.result_state != "" or _match_result() != ""

# Hit words, sparks and rings lie on a layer above the whole HUD, and a card may freeze the game under them: while one is open
# they are gone and no new one comes. A card that opens calls this itself, so not even one frame shows both.
func hush_callouts() -> void:
	if player != null and player.dash_vfx != null and combat != null and perf_hud != null:
		player.dash_vfx.set_result_suppressed(end_card_open())

func _sync_result_overlay() -> void:
	if not result_overlay or not combat: return
	var want: String = _match_result()
	if result_visible and result_title != null:
		var title_on: bool = want != "VICTORY" or _victory_title_phase()
		result_title.visible = title_on
		result_row.visible = not run.on # in a run its own pages follow
		result_sub.visible = title_on
		_place_result_card(want == "VICTORY", title_on)
	if want != "" and not result_visible and not player.ko_holds():
		_result_at_ms = Time.get_ticks_msec()
		_close_pause_overlays()
		result_visible = true
		result_overlay.visible = true
		var immortal := bool(player and player.data_store and player.data_store.tuning_bool("immortal_mode", false))
		if want == "VICTORY":
			result_title.text = "VICTORY"
			result_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
			result_sub.text = "%s is down.%s" % [_rival_title(), "  (Sandbox Immortal is on)" if immortal else ""]
		else:
			result_title.text = "DEFEAT"
			result_title.add_theme_color_override("font_color", Color(1.0, 0.25, 0.3))
			result_sub.text = "%s still stands." % _rival_title()
	elif want == "" and result_visible:
		result_visible = false
		result_overlay.visible = false
	# A menu opened after the result hides the card until it closes again.
	if result_visible:
		result_overlay.visible = not (fp_mod != null and bool(fp_mod.get("p5_pause_active")))

# A win shows the fighter: he stands in the upper half (character_body_3d.gd, cam_win_*), the card lies in the middle under his feet. Once the
# title has had its time only the button row is left, under the rank card.
const RANK_CARD_BOTTOM: float = 196.0 # rank card's lower edge, px under the middle of the screen: the card lies in the middle, under the winner's feet

func _place_result_card(win: bool, title_on: bool) -> void:
	var half: float = 280.0 if win else 330.0
	var vp_w: float = get_viewport_rect().size.x
	var centre: float = vp_w * 0.5
	result_overlay.offset_left = centre - vp_w * 0.5 - half
	result_overlay.offset_right = centre - vp_w * 0.5 + half
	var down: float = RANK_CARD_BOTTOM + 7.0 if win else 0.0
	result_overlay.offset_top = -105.0 + down if title_on else RANK_CARD_BOTTOM + 12.0
	result_overlay.offset_bottom = 105.0 + down if title_on else RANK_CARD_BOTTOM + 112.0

func _rival_title() -> String:
	var td: Node3D = combat.primary_rival()
	return str((combat.target_stats[td] as Dictionary).get("boss_name", "The rival")) if td != null else "The rival"

func _close_pause_overlays() -> void:
	if fp_mod and bool(fp_mod.get("p5_pause_active")):
		fp_mod.call("toggle_p5_pause")
	if get_tree() and get_tree().paused:
		_set_paused(false)

func _build_tab_combat_feel() -> void:
	var vb := _make_scroll_tab("8. Combat Feel")
	combat_feel_vb = vb
	_fill_combat_feel(vb)

func _fill_combat_feel(vb: VBoxContainer) -> void:
	if not player or not player.data_store: return
	var ds = player.data_store
	var info := Label.new()
	info.text = "Every combat number lives in one place. Add a line to TUNING_SPEC or TUNING_BOOLS in combat_data.gd and it becomes a live, saved slider or checkbox here — no UI code."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(info)

	var bench := Button.new()
	bench.text = "RUN BENCHMARK (60 s per region, 3 regions)"
	bench.focus_mode = Control.FOCUS_NONE
	bench.custom_minimum_size = Vector2(0.0, 56.0)
	bench.pressed.connect(run_benchmark)
	vb.add_child(bench)
	var ab := Button.new()
	ab.text = "A/B FEATURE COST (about 13 min, random order, rests between regions)"
	ab.focus_mode = Control.FOCUS_NONE
	ab.custom_minimum_size = Vector2(0.0, 56.0)
	ab.pressed.connect(run_benchmark.bind(true))
	vb.add_child(ab)
	var long_run := Button.new()
	long_run.text = "15 MIN SUSTAINED (heat test, adapting on)"
	long_run.focus_mode = Control.FOCUS_NONE
	long_run.custom_minimum_size = Vector2(0.0, 56.0)
	long_run.pressed.connect(run_sustained)
	vb.add_child(long_run)
	var tune := Button.new()
	tune.text = "TUNE FOR THIS PHONE (12 s test fight)"
	tune.focus_mode = Control.FOCUS_NONE
	tune.custom_minimum_size = Vector2(0.0, 56.0)
	tune.pressed.connect(run_calibration)
	vb.add_child(tune)

	if OS.is_debug_build():
		_add_ota_row(vb)
	_add_quick_ab(vb, ds)

	# Four collapsible categories, one open at a time, so a phone never faces
	# eighty rows in one column.
	var sections: Array[VBoxContainer] = []
	tuning_section_headers.clear()
	tuning_section_bodies.clear()
	for i in range(TUNING_SECTION_NAMES.size()):
		var header := Button.new()
		header.focus_mode = Control.FOCUS_NONE
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		header.pressed.connect(toggle_tuning_section.bind(i))
		vb.add_child(header)
		var body := VBoxContainer.new()
		body.name = "TuningSection%d" % i
		vb.add_child(body)
		tuning_section_headers.append(header)
		tuning_section_bodies.append(body)
		sections.append(body)

	tuning_sliders.clear()
	for k in ds.TUNING_SPEC.keys():
		var spec: Array = ds.TUNING_SPEC[k]
		var row := HBoxContainer.new()
		sections[tuning_section_of(str(k))].add_child(row)
		var l := Label.new()
		l.text = str(spec[3])
		l.custom_minimum_size = Vector2(200, 0)
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = float(spec[0])
		s.max_value = float(spec[1])
		s.step = float(spec[2])
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sp := SpinBox.new()
		sp.min_value = float(spec[0])
		sp.max_value = float(spec[1])
		sp.step = float(spec[2])
		sp.allow_greater = true
		sp.allow_lesser = true
		sp.custom_minimum_size = Vector2(95, 0)
		var init_v: float = ds.tuning_get(str(k), float(spec[0]))
		s.value = init_v
		sp.value = init_v
		var guard: Array[bool] = [false]
		var key_name: String = str(k)
		s.value_changed.connect(func(v: float):
			if guard[0]: return
			guard[0] = true
			sp.value = v
			ds.tuning[key_name] = v
			guard[0] = false
		)
		sp.value_changed.connect(func(v: float):
			if guard[0]: return
			guard[0] = true
			s.value = v
			ds.tuning[key_name] = v
			guard[0] = false
		)
		row.add_child(s)
		row.add_child(sp)
		tuning_sliders[key_name] = s

	if tuning_sliders.has("fighter_ramp_set") and quick_ab_buttons.has("ramp"):
		(tuning_sliders["fighter_ramp_set"] as HSlider).value_changed.connect(func(v: float):
			(quick_ab_buttons["ramp"] as Button).text = "RAMP SET: " + RAMP_NAMES[clampi(int(v), 0, 2)])
	for bk in ds.TUNING_BOOLS.keys():
		if str(bk) == "auto_update" and Device.ios():
			continue
		var chk := CheckBox.new()
		chk.text = str(ds.TUNING_BOOLS[bk])
		chk.button_pressed = ds.tuning_bool(str(bk))
		var bkey: String = str(bk)
		if bkey == "auto_update":
			chk.button_pressed = Ota.auto_update(Ota.load_state())
			ds.tuning[bkey] = chk.button_pressed
		chk.toggled.connect(func(on: bool):
			ds.tuning[bkey] = on
			if bkey == "auto_update":
				Ota.set_auto_update(on))
		sections[tuning_section_of(bkey)].add_child(chk)

	var b_reset := Button.new()
	b_reset.text = " [ RESET ALL COMBAT FEEL ] "
	b_reset.pressed.connect(_reset_combat_feel)
	vb.add_child(b_reset)

	var b_save := Button.new()
	b_save.text = " [ SAVE LOADOUT + TUNING ] "
	b_save.pressed.connect(_save_loadout)
	vb.add_child(b_save)

	_sync_tuning_sections()
	# The auto-generated rows inherit the chunky mobile theme from the panel.
	_apply_mobile_widgets(vb)

# In-game OTA patches (debug builds): build id bottom-left, and the Tab 8 row. See ota.gd / boot.gd.
const Device := preload("res://device.gd")
const Ota := preload("res://ota.gd")
const OtaClient := preload("res://ota_client.gd")
var build_label: Label = null
var ota_status: Label = null
var ota_busy: bool = false

func _build_build_label() -> void:
	if not OS.is_debug_build():
		return
	build_label = Label.new()
	build_label.name = "BuildId"
	build_label.text = Ota.build_label(Ota.apk_build(), Ota.load_state())
	build_label.add_theme_font_size_override("font_size", 13)
	build_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.55))
	build_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	build_label.add_theme_constant_override("outline_size", 4)
	build_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	build_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	build_label.position = Vector2(8.0, -22.0)
	add_child(build_label)

func _ota_refresh_labels() -> void:
	var text: String = Ota.build_label(Ota.apk_build(), Ota.load_state())
	if build_label != null:
		build_label.text = text
	if ota_status != null and ota_status.text.begins_with("BUILD "):
		ota_status.text = "BUILD " + text

func _add_ota_row(vb: VBoxContainer) -> void:
	ota_status = Label.new()
	ota_status.name = "OtaStatus"
	ota_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ota_status.text = "BUILD " + Ota.build_label(Ota.apk_build(), Ota.load_state())
	vb.add_child(ota_status)
	if Device.ios(): # patches are made for the Android app
		ota_status.text += ". No patches on this device: a new build comes as a new IPA."
		return
	var row := HFlowContainer.new()
	row.name = "OtaRow"
	vb.add_child(row)
	var check := Button.new()
	check.name = "OtaCheck"
	check.text = "CHECK NOW"
	check.focus_mode = Control.FOCUS_NONE
	check.custom_minimum_size = Vector2(0.0, 52.0)
	check.pressed.connect(_ota_check_now)
	row.add_child(check)
	var back := Button.new()
	back.name = "OtaRollback"
	back.text = "ROLL BACK"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(0.0, 52.0)
	back.pressed.connect(_ota_roll_back)
	row.add_child(back)

func _ota_roll_back() -> void:
	var state: Dictionary = Ota.load_state()
	if (state["active"] as Dictionary).is_empty():
		ota_status.text = "No patch active: already the bundled build."
		return
	var target: String = Ota.roll_back(state)
	ota_status.text = "Rolled back to %s. Close and reopen the game to apply." % target
	_ota_refresh_labels()

func _ota_check_now() -> void:
	if ota_busy:
		return
	ota_busy = true
	ota_status.text = "Checking..."
	var client: Node = OtaClient.new()
	add_child(client)
	var fetched: Dictionary = await client.fetch_manifest()
	var state: Dictionary = Ota.load_state()
	var verdict: String = Ota.decide(fetched["manifest"] as Dictionary, Ota.apk_build(), state) if bool(fetched.get("ok", false)) else "error"
	if verdict == "update":
		var m: Dictionary = fetched["manifest"]
		ota_status.text = "Downloading %s (%s)..." % [str(m["commit"]).left(7), Ota.megabytes(int(m["size"]))]
		var res: Dictionary = await client.download_pack(fetched)
		if bool(res.get("ok", false)):
			Ota.stage(state, m)
			Ota.save_state(state)
			ota_status.text = "Update %s installed. Close and reopen the game to start it." % str(m["commit"]).left(7)
		else:
			ota_status.text = "Update failed: %s" % str(res.get("error", "?"))
	elif verdict == "new_apk":
		ota_status.text = "New APK needed: %s" % str((fetched["release"] as Dictionary).get("html_url", Ota.RELEASES_PAGE))
	elif verdict == "error":
		ota_status.text = "Could not check: %s" % str(fetched.get("error", "?"))
	elif verdict == "skip":
		ota_status.text = "Newest patch was rolled back before; waiting for a newer one."
	else:
		ota_status.text = "Up to date. " + Ota.build_label(Ota.apk_build(), state)
	client.queue_free()
	ota_busy = false
	_ota_refresh_labels()

# A3: one row of A/B buttons at the top of Tab 8 (same tab, same saved keys as the sliders below). Tapping flips the value live.
const QUICK_AB_BOOLS: Array = [["strive_cel", "STRIVE CEL"], ["tonemap_linear", "LINEAR TONEMAP"], ["pendulum_enabled", "PENDULUM"]]
var quick_ab_buttons: Dictionary = {}
var tuning_sliders: Dictionary = {} # generated Tab 8 sliders by key, so the quick row can drive them
const RAMP_NAMES: Array[String] = ["STANDARD", "PHASE 2", "SOFT"]

func _add_quick_ab(vb: VBoxContainer, ds: Object) -> void:
	var title := Label.new()
	title.text = "QUICK A/B (tap to flip, live; saved with the loadout)"
	vb.add_child(title)
	var row := HFlowContainer.new()
	row.name = "QuickAB"
	vb.add_child(row)
	quick_ab_buttons.clear()
	for entry in QUICK_AB_BOOLS:
		var key: String = entry[0]
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0.0, 52.0)
		b.set_pressed_no_signal(ds.tuning_bool(key))
		b.text = "%s: %s" % [entry[1], "ON" if b.button_pressed else "OFF"]
		b.toggled.connect(func(on: bool):
			ds.tuning[key] = on
			b.text = "%s: %s" % [entry[1], "ON" if on else "OFF"])
		row.add_child(b)
		quick_ab_buttons[key] = b
	var ramp := Button.new()
	ramp.name = "QuickRamp"
	ramp.focus_mode = Control.FOCUS_NONE
	ramp.custom_minimum_size = Vector2(0.0, 52.0)
	ramp.text = "RAMP SET: " + RAMP_NAMES[clampi(int(ds.tuning_get("fighter_ramp_set", 0.0)), 0, 2)]
	ramp.pressed.connect(func():
		var nxt: int = (int(ds.tuning_get("fighter_ramp_set", 0.0)) + 1) % 3
		# Drive the generated sliders when they exist: they write the key and the number box, so the rows below stay in step.
		for k in ["fighter_ramp_set", "rival_ramp_set"]:
			if tuning_sliders.has(k) and is_instance_valid(tuning_sliders[k]):
				(tuning_sliders[k] as HSlider).value = float(nxt)
			else:
				ds.tuning[k] = float(nxt)
		ramp.text = "RAMP SET: " + RAMP_NAMES[nxt])
	row.add_child(ramp)
	quick_ab_buttons["ramp"] = ramp

const TUNING_SECTION_NAMES: Array[String] = ["CAMERA", "MOVEMENT & COMBAT", "SHADERS & ANIME LOOK", "AUDIO & PERF"]
# Key prefixes per section; anything unlisted is Movement & Combat, so a new
# knob in combat_data.gd always shows up somewhere.
const TUNING_SECTION_PREFIXES: Dictionary = {
	0: ["camera_", "cam_", "hud_", "touch_", "fpp_", "pc_mouse", "shake_scale", "auto_lock", "trailer_"],
	2: ["anime_", "anim_stepped", "cel_", "ink_outline", "ink_v2", "ic2_", "sdf_", "vertex_shadow", "outline_", "lut_", "water_", "impact_slash", "morph_", "dent_", "vfx_", "hurt_vignette", "dmg_number", "show_damage", "use_demo", "demo_", "vrm_", "fighter_", "seinen_", "light_", "npr_", "fx_", "a5_", "c1_", "target_", "sketch_", "ink_sketch", "ink_comic", "ic_"],
	3: ["sfx_", "music_", "perf_", "haptic", "quality_", "default_quality", "auto_quality", "render_scale", "thermal_"],
}
var tuning_section_headers: Array[Button] = []
var tuning_section_bodies: Array[VBoxContainer] = []
var tuning_open_section: int = 0

func tuning_section_of(key: String) -> int:
	for idx in TUNING_SECTION_PREFIXES.keys():
		for prefix in TUNING_SECTION_PREFIXES[idx]:
			if key.begins_with(str(prefix)):
				return int(idx)
	return 1

# Opening one section closes the rest; tapping the open one closes it.
func toggle_tuning_section(idx: int) -> void:
	tuning_open_section = -1 if tuning_open_section == idx else idx
	_sync_tuning_sections()

func _sync_tuning_sections() -> void:
	for i in range(tuning_section_bodies.size()):
		var open: bool = i == tuning_open_section
		tuning_section_bodies[i].visible = open
		tuning_section_headers[i].text = (" [-]  " if open else " [+]  ") + TUNING_SECTION_NAMES[i]

# =============================================================================
#  Live "Play & Tweak" rail
#  Eight sliders and three buttons on the right edge while the duel keeps
#  running. Only its own rows swallow input.
# =============================================================================
const TUNER_ROWS: Array = [
	["move_run_speed", "RUN SPEED"], ["hitstop_scale", "HITSTOP"], ["anime_step_fps", "ANIME FPS"],
	["dash_preset", "DASH A B C"], ["cel_shadow_cut", "CEL CUT"], ["ink_outline_width", "INK LINE"],
	["test_time_scale", "TIME"], ["cam_view_lock", "CAMERA"],
]
const TUNER_WIDTH: float = 268.0
const TUNER_ROW_H: float = 23.0
var tuner_pill: Button = null
var tuner_panel: PanelContainer = null
var tuner_sliders: Dictionary = {}
var tuner_values: Dictionary = {}
var tuner_rival_button: Button = null
var tuner_open: bool = false
var _tuner_dirty: bool = false

func _build_live_tuner() -> void:
	tuner_pill = _tuner_button("TUNE", toggle_live_tuner)
	_style_plate(tuner_pill, Color(0.86, 0.72, 0.36))
	tuner_pill.name = "TunerPill"
	add_child(tuner_pill)

	tuner_panel = PanelContainer.new()
	tuner_panel.name = "LiveTuner"
	tuner_panel.visible = false
	tuner_panel.add_theme_stylebox_override("panel", _flat_box(Color(0.03, 0.02, 0.04, 0.72), Color(0.72, 0.58, 0.26, 0.9), 4))
	add_child(tuner_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	tuner_panel.add_child(col)
	for entry in TUNER_ROWS:
		var key: String = entry[0]
		var spec: Array = CombatData.TUNING_SPEC[key]
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(0.0, TUNER_ROW_H)
		col.add_child(row)
		var title := Label.new()
		title.text = str(entry[1])
		title.custom_minimum_size = Vector2(86.0, 0.0)
		title.add_theme_font_size_override("font_size", 12)
		title.add_theme_color_override("font_color", Color(0.93, 0.89, 0.80))
		row.add_child(title)
		var slider := HSlider.new()
		slider.min_value = float(spec[0])
		slider.max_value = float(spec[1])
		slider.step = float(spec[2])
		slider.focus_mode = Control.FOCUS_NONE
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size = Vector2(46.0, 0.0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_size_override("font_size", 12)
		value.add_theme_color_override("font_color", Color(1.0, 0.82, 0.36))
		row.add_child(value)
		slider.value_changed.connect(_on_tuner_value.bind(key))
		tuner_sliders[key] = slider
		tuner_values[key] = value
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	col.add_child(actions)
	var reset := _tuner_button("RESET DUEL", _on_retry_pressed)
	tuner_rival_button = _tuner_button("RIVAL: DUEL", toggle_rival_idle)
	var save := _tuner_button("SAVE", _save_loadout)
	for b in [reset, tuner_rival_button, save]:
		(b as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(b)

func _tuner_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0.0, 28.0)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(1.0, 0.86, 0.48))
	b.add_theme_stylebox_override("normal", _flat_box(Color(0.05, 0.03, 0.06, 0.78), Color(0.72, 0.58, 0.26, 0.9), 4))
	b.pressed.connect(action)
	return b

func _on_tuner_value(v: float, key: String) -> void:
	if not (player and player.data_store):
		return
	player.data_store.tuning[key] = v
	_tuner_dirty = true
	_refresh_tuner_value(key, v)

func _refresh_tuner_value(key: String, v: float) -> void:
	var text: String = "%.2f" % v
	if key == "cam_view_lock":
		text = ["AUTO", "TPP", "FPP"][clampi(int(round(v)), 0, 2)]
	elif key == "anime_step_fps":
		text = "SMOOTH" if v <= 0.0 else str(int(v))
	elif key == "ink_outline_width" or key == "dent_heavy_depth":
		text = "%.3f" % v
	(tuner_values[key] as Label).text = text

func _pull_tuner_values() -> void:
	if not (player and player.data_store):
		return
	for key in tuner_sliders.keys():
		var v: float = player.data_store.tuning_get(str(key))
		(tuner_sliders[key] as HSlider).set_value_no_signal(v)
		_refresh_tuner_value(str(key), v)

func toggle_live_tuner() -> void:
	tuner_open = not tuner_open
	if tuner_open:
		_pull_tuner_values()
	_apply_tuner_pause()
	_sync_live_tuner()

# While the tuner is open the duel stands still (tuner_pauses_combat), so a slider is never moved
# with a thumb that is also on ATK / JUMP. With the option OFF the panel docks on the left instead.
var _tuner_paused_tree: bool = false

func _apply_tuner_pause() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var want: bool = tuner_open and _tune_bool("tuner_pauses_combat", true)
	if want and not _tuner_paused_tree and not tree.paused:
		tree.paused = true
		_tuner_paused_tree = true
	elif not want and _tuner_paused_tree:
		_tuner_paused_tree = false
		tree.paused = false

# IDLE parks the rival as a sandbag so a number can be judged without pressure.
func toggle_rival_idle() -> void:
	if combat == null:
		return
	var idle: bool = combat.ai_mode != GestureCombat.AIMode.STATIC_BAG
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG if idle else GestureCombat.AIMode.ADAPTIVE_RIVAL
	if idle:
		for t in combat.target_stats.keys():
			var s: Dictionary = combat.target_stats[t]
			if int(s["ai_state"]) != GestureCombat.AIState.DEAD:
				s["ai_state"] = GestureCombat.AIState.IDLE
				s["combo_left"] = 0
	tuner_rival_button.text = "RIVAL: IDLE" if idle else "RIVAL: DUEL"

func _sync_live_tuner() -> void:
	if tuner_pill == null or combat == null:
		return
	if _tuner_paused_tree and not get_tree().paused:
		# Something else unpaused the tree: the tuner no longer owns a pause.
		_tuner_paused_tree = false
	var paused: bool = (get_tree() and get_tree().paused and not _tuner_paused_tree) or (fp_mod != null and bool(fp_mod.get("p5_pause_active")))
	var shown: bool = hud_chrome_visible() and not in_menu() and not paused and not dev_panel.visible and combat.result_state == "" and not combat.is_ink_cut_active()
	# C1: the pill leaves the screen while a duel is on (rival alive and within 14 m); an open tuner keeps it.
	var duel_on: bool = false
	if combat.tune_bool("hud_hide_tune", true) and not tuner_open and combat.player != null:
		var rv: Node3D = combat.primary_rival()
		duel_on = is_instance_valid(rv) and rv.global_position.distance_to(combat.player.global_position) < 14.0
	tuner_pill.visible = shown and not duel_on and not teaching()
	tuner_panel.visible = shown and tuner_open
	combat.tuner_exclusion_rects.clear()
	if not shown:
		return
	tuner_pill.position = touch.rect("tune").position
	tuner_pill.size = touch.rect("tune").size
	combat.tuner_exclusion_rects.append(tuner_pill.get_rect())
	if tuner_panel.visible:
		tuner_panel.size = Vector2(TUNER_WIDTH, tuner_panel.get_combined_minimum_size().y)
		# Left of JUMP, clear of the thumb's buttons; while the duel runs on, at the left edge.
		var room: Rect2 = touch.area()
		var dock_x: float = touch.rect("jump").position.x - TUNER_WIDTH - 12.0 if _tune_bool("tuner_pauses_combat", true) else room.position.x - 16.0
		tuner_panel.position = Vector2(clampf(dock_x, 4.0, room.end.x - TUNER_WIDTH), touch.rect("tune").position.y)
		combat.tuner_exclusion_rects.append(tuner_panel.get_rect())

# One frame of black-and-white ink when the invited Heavy lands. Plain canvas
# fills, no shader and no screen read.
var _aura_flash_clear: bool = false

func _draw_aura_ink_flash() -> void:
	var view: Vector2 = get_viewport_rect().size
	_hb.draw_rect(Rect2(Vector2.ZERO, view), Color(0.94, 0.94, 0.94, 0.9))
	_hb.draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, view.y * 0.72), Vector2(view.x, view.y * 0.16),
		Vector2(view.x, view.y * 0.30), Vector2(0.0, view.y * 0.80)]), Color(0.02, 0.02, 0.02))

func _reset_combat_feel() -> void:
	if not player or not player.data_store or not combat_feel_vb: return
	player.data_store.reset_tuning()
	for c in combat_feel_vb.get_children():
		combat_feel_vb.remove_child(c)
		c.queue_free()
	_fill_combat_feel(combat_feel_vb)

func _rebuild_combat_feel() -> void:
	if not combat_feel_vb: return
	for c in combat_feel_vb.get_children():
		combat_feel_vb.remove_child(c)
		c.queue_free()
	_fill_combat_feel(combat_feel_vb)

# Presets first, then the raw numbers: picking a tier stamps render_scale, and the
# user can still nudge it afterwards. Auto detection turns itself off on touch.
func _cycle_quality_tier() -> void:
	if not (player and player.data_store): return
	var ds = player.data_store
	var tier: int = (int(round(ds.tuning_get("quality_tier", 2.0))) + 1) % CombatData.QUALITY_TIERS.size()
	ds.tuning["quality_tier"] = tier
	ds.tuning["render_scale"] = float(ds.tier_profile(tier)["scale"])
	ds.tuning["auto_quality"] = false
	# V8 Task 6: dash_vfx owns its own LOW readability switch, so the blade is a
	# live preview of the tier instead of a next-tick surprise.
	if player.dash_vfx:
		player.dash_vfx.set_quality_tier(tier)
		_dash_quality_applied = tier
	if player.has_method("set_user_quality_tier"):
		player.call("set_user_quality_tier", tier)
	else:
		ds.tuning["quality_user_locked"] = true
		ds.tuning["thermal_guard_enabled"] = false
	_rebuild_combat_feel()

func _step_render_scale() -> void:
	if not (player and player.data_store): return
	var ds = player.data_store
	var was: float = ds.tuning_get("render_scale", 0.92)
	# 0.95 goes to 1.0 first and only from there round to 0.5.
	ds.tuning["render_scale"] = 0.5 if was > 0.995 else clampf(snappedf(was + 0.05, 0.01), 0.5, 1.0)
	ds.tuning["auto_quality"] = false
	_sync_dash_quality()
	_rebuild_combat_feel()

func _cycle_region() -> void:
	_apply_region((region_idx + 1) % 3)

# V6 Task 2B: a shortcut gate jumps to a specific region. Palette, curated
# props, shortcut gates and the flooded floor all ride this one path, so a gate
# can never land on a half-applied arena.
func travel_to_region(idx: int) -> void:
	_apply_region(clampi(idx, 0, REGION_NAMES.size() - 1))

# V8 Task 4: one tap from Tab 7 travels to the node's authored region and starts
# that story duel. A live gauntlet is aborted first, so the authored rival can
# never be swapped out from under a run.
func launch_current_story_node() -> bool:
	if not (combat and story_mgr):
		return false
	var nd: Dictionary = story_mgr.get_current_node()
	if nd.is_empty():
		return false
	if boss_rush_active:
		abort_boss_rush()
	run.stop()
	var reg_i: int = REGION_NAMES.find(str(nd.get("region", "")))
	if reg_i != -1:
		travel_to_region(reg_i)
	combat.spawn_story_rival(nd)
	# V8 Task 9/9B: speak the authored pre-duel taunt in the combat readout. It is
	# set after the spawn so no boss-awaken banner can overwrite it.
	var brief: Dictionary = story_mgr.get_node_brief()
	var taunt: String = str(brief.get("rival_taunt", "")).strip_edges()
	if not taunt.is_empty():
		combat.last_combat_action = taunt
	dev_panel.visible = false
	if dev_backdrop:
		dev_backdrop.visible = false
	_set_paused(false)
	return true

func _launch_story_node_from_tab() -> void:
	launch_current_story_node()

# The P5 row's right-hand value: 1 tap from the menu tells the player whether a
# tap now starts the gauntlet or ends it.
func boss_rush_value_text() -> String:
	if not boss_rush_active:
		return "START 3-STAGE"
	return "ACTIVE %d/%d" % [boss_rush_stage + 1, BOSS_RUSH_STAGES]

func start_boss_rush() -> void:
	# V11: starting the gauntlet is a mode switch; clear any live Ink Cut and force
	# the time scale back so the 0.15 slow-mo from a paused menu can never leak in.
	_abort_active_ink_cut_safe("mode_switch")
	teach.stop()
	run.stop()
	boss_rush_active = true
	boss_rush_stage = 0
	boss_rush_clears = 0
	boss_rush_complete = false
	boss_rush_elapsed = 0.0
	boss_rush_damage_taken = 0.0
	boss_rush_parries = 0
	boss_rush_finishers = 0
	boss_rush_rank = ""
	boss_rush_score = 0
	boss_rush_heals = 0
	last_boss_rush_summary = {}
	# Stage 1 is the region's own guardian, even if the player just walked out of
	# an authored story duel that owned the rival's name.
	if combat:
		combat.clear_story_override()
	_apply_region(0)
	if combat:
		# A gauntlet starts whole: _apply_region() deliberately never heals a duel
		# in progress (a shortcut must not be a free heal), so stage 1 resets here.
		combat.reset_duel()
	_sync_boss_rush_button()

func abort_boss_rush() -> void:
	# V11: aborting the gauntlet is a mode switch too.
	_abort_active_ink_cut_safe("mode_switch")
	boss_rush_active = false
	boss_rush_stage = 0
	boss_rush_clears = 0
	boss_rush_complete = false
	# The ledger is per-run: an abort never leaks a score into the next gauntlet.
	boss_rush_elapsed = 0.0
	boss_rush_damage_taken = 0.0
	boss_rush_parries = 0
	boss_rush_finishers = 0
	boss_rush_rank = ""
	boss_rush_score = 0
	boss_rush_heals = 0
	last_boss_rush_summary = {}
	_sync_boss_rush_button()

func toggle_boss_rush() -> bool:
	if boss_rush_active:
		abort_boss_rush()
		_show_toast("BOSS RUSH ABORTED")
		return false
	start_boss_rush()
	_show_toast("BOSS RUSH — STAGE 1/%d" % BOSS_RUSH_STAGES)
	return true

# Runs on the same 10 Hz telemetry throttle as the HUD. A cleared stage rolls
# into the next region; the third clear ends the run. A paused tree (P5 menu or
# the pause button) never advances the gauntlet behind the player's back.
func _tick_boss_rush() -> void:
	if not boss_rush_active or not combat:
		return
	var tree := get_tree()
	if tree and tree.paused:
		return
	if combat.result_state == "DEFEAT":
		var failed_stage: int = boss_rush_stage + 1
		# A defeat ends the run only: the region, the guardian, the tuning and the
		# persisted record all stay exactly where normal play left them.
		abort_boss_rush()
		_show_toast("BOSS RUSH FAILED — STAGE %d/%d" % [failed_stage, BOSS_RUSH_STAGES])
		return
	if combat.result_state != "VICTORY":
		return
	# The stage's own grade is still live here: reset_duel()/_apply_region() have
	# not run yet, so the ledger reads the same numbers the victory card shows.
	_accumulate_boss_rush_stage(combat.compute_duel_rank())
	# HP at the moment of the clear, before reset_duel() revives to full.
	var hp_at_clear: float = float(player.hp) if player else 0.0
	boss_rush_clears += 1
	if boss_rush_stage >= BOSS_RUSH_STAGES - 1:
		_finish_boss_rush()
		return
	boss_rush_stage += 1
	_apply_region(boss_rush_stage)
	# reset_duel() restores the next guardian to full HP and clears the victory
	# card the KO raised; the invariant keeps it the only registered rival.
	# V11: advancing to the next stage region is a mode switch.
	_abort_active_ink_cut_safe("mode_switch")
	combat.reset_duel()
	_heal_player_for_next_stage(hp_at_clear)
	_seat_boss_rush_stage()
	_sync_boss_rush_button()
	_show_toast("BOSS RUSH — STAGE %d/%d" % [boss_rush_stage + 1, BOSS_RUSH_STAGES])

# One stage of the ledger. Elapsed/damage are re-scaled by the gauntlet ranking
# because three guardians are not three 20 s duels.
func _accumulate_boss_rush_stage(stage: Dictionary) -> void:
	boss_rush_elapsed += maxf(0.0, float(stage.get("elapsed", 0.0)))
	boss_rush_damage_taken += maxf(0.0, float(stage.get("damage_taken", 0.0)))
	boss_rush_parries += maxi(0, int(stage.get("parries", 0)))
	boss_rush_finishers += maxi(0, int(stage.get("finishers", 0)))

# Pure and deterministic: the same ledger always grades the same. Speed costs
# 12 points/s and damage 1.2/hp (a whole gauntlet is long and bloody), while
# style still pays the duel rates. Bands are the duel's own S/A/B/C ladder.
func compute_boss_rush_rank() -> Dictionary:
	var elapsed: float = maxf(0.0, boss_rush_elapsed)
	var taken: float = maxf(0.0, boss_rush_damage_taken)
	var parries: int = maxi(0, boss_rush_parries)
	var finishers: int = maxi(0, boss_rush_finishers)
	var grade: Array = grade_gauntlet(elapsed, taken, parries, finishers)
	return {
		"rank": grade[0], "score": grade[1], "elapsed": elapsed,
		"damage_taken": taken, "parries": parries, "finishers": finishers,
		"clears": maxi(0, mini(boss_rush_clears, BOSS_RUSH_STAGES)),
	}

# [rank, score]; the five-fight run uses it too.
static func grade_gauntlet(elapsed: float, taken: float, parries: int, finishers: int) -> Array:
	var score: int = 1000 + parries * 90 + finishers * 140 - int(round(elapsed * 12.0)) - int(round(taken * 1.2))
	score = clampi(score, 0, 1700)
	for band in GestureCombat.DUEL_RANK_BANDS:
		if score >= int(band[1]):
			return [str(band[0]), score]
	return ["C", score]

# reset_duel() is the RETRY path and revives to full, so the partial heal is
# stamped over it: 35% of max HP on top of what the stage was cleared with.
func _heal_player_for_next_stage(hp_at_clear: float) -> void:
	if player == null or player.max_hp <= 0.0:
		return
	var healed: float = clampf(hp_at_clear, 0.0, player.max_hp) + player.max_hp * BOSS_RUSH_HEAL_RATIO
	player.hp = minf(player.max_hp, healed)
	boss_rush_heals += 1

# The next guardian stands a clean BOSS_RUSH_SEPARATION away from the re-seated
# player, and that seat becomes its home so a later RETRY reads the same gap.
func _seat_boss_rush_stage() -> void:
	if combat == null or player == null:
		return
	var rival: Node3D = combat.primary_rival()
	if rival == null:
		return
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -BOSS_RUSH_SEPARATION)
	var stats = combat.target_stats
	if typeof(stats) == TYPE_DICTIONARY and (stats as Dictionary).has(rival):
		var s: Dictionary = (stats as Dictionary)[rival]
		s["home_pos"] = rival.global_position

# The third clear: store the cumulative grade, then persist it through
# world_story's merged "story_state" writer (tuning + region mastery survive).
func _finish_boss_rush() -> void:
	boss_rush_active = false
	boss_rush_complete = true
	var total: Dictionary = compute_boss_rush_rank()
	boss_rush_rank = str(total["rank"])
	boss_rush_score = int(total["score"])
	last_boss_rush_summary = total.duplicate(true)
	last_boss_rush_summary["heals"] = boss_rush_heals
	last_boss_rush_summary["total_stages"] = BOSS_RUSH_STAGES
	if story_mgr != null and story_mgr.has_method("record_boss_rush_result"):
		var raw = story_mgr.call("record_boss_rush_result", boss_rush_rank, boss_rush_elapsed)
		if typeof(raw) == TYPE_DICTIONARY:
			var saved: Dictionary = raw
			last_boss_rush_summary["best_rank"] = str(saved.get("best_rank", ""))
			last_boss_rush_summary["best_time"] = float(saved.get("best_time", 0.0))
			last_boss_rush_summary["clears"] = int(saved.get("clears", 0))
	_sync_boss_rush_button()
	_show_toast("GAUNTLET COMPLETE — RANK %s" % boss_rush_rank)

func _apply_region(idx: int) -> void:
	# A beat grade never crosses a region change: the new palette is written clean.
	if director != null:
		director.reset_beat()
	region_idx = idx
	var env := world_env.environment if world_env else null
	var fmat := StandardMaterial3D.new()
	fmat.roughness = 0.92
	match region_idx:
		0:
			if env:
				env.background_color = Color(0.06, 0.06, 0.08)
				env.fog_light_color = Color(0.12, 0.12, 0.14)
			fmat.albedo_color = Color(0.56, 0.54, 0.53)
			if player and player.dash_vfx and player.dash_vfx.stone_mat:
				player.dash_vfx.stone_mat.albedo_color = Color(0.76, 0.75, 0.73)
		1:
			if env:
				env.background_color = Color(0.02, 0.05, 0.09)
				env.fog_light_color = Color(0.05, 0.16, 0.25)
			fmat.albedo_color = Color(0.14, 0.18, 0.24)
			if player and player.dash_vfx and player.dash_vfx.stone_mat:
				player.dash_vfx.stone_mat.albedo_color = Color(0.22, 0.28, 0.36)
		2:
			if env:
				env.background_color = Color(0.18, 0.05, 0.06)
				env.fog_light_color = Color(0.35, 0.12, 0.10)
			fmat.albedo_color = Color(0.38, 0.32, 0.26)
			if player and player.dash_vfx and player.dash_vfx.stone_mat:
				player.dash_vfx.stone_mat.albedo_color = Color(0.52, 0.44, 0.36)
	# V6 Task 2A: curated props ride the same switch as palette + floor. Region 2's
	# obsidian sanctum is flooded through the existing anime water plane; the
	# quality_tier >= 1 gate stays inside _push_water(), so LOW is always dry and fast.
	var wall_radius: float = ArenaBounds.DEFAULT_RADIUS
	if player and player.data_store:
		wall_radius = player.data_store.tuning_get("world_arena_radius_%d" % region_idx, ArenaBounds.DEFAULT_RADIUS)
	if story_mgr != null:
		story_mgr.set("arena_radius", wall_radius)
	var mark: int = Time.get_ticks_usec()
	if player and player.dash_vfx:
		player.dash_vfx.arena_radius = wall_radius
		player.dash_vfx.load_curated_region(region_idx)
	mark = _lap("props", mark)
	if arena_bounds != null:
		arena_bounds.build(region_idx, wall_radius)
	if camera_zones != null:
		camera_zones.load_region(region_idx)
		_sync_zone_label()
	# V6 Task 3: the rival hosting the arena changes with it. A story-authored
	# name/scale/slots survives, because the profile only rewrites the name when
	# no story override is active.
	if combat and combat.has_method("apply_region_boss_profile"):
		combat.apply_region_boss_profile(region_idx)
	if player and player.data_store:
		player.data_store.tuning["water_floor_enabled"] = region_idx == 2
		player._push_water()
	if floor_mesh:
		floor_mesh.material_override = fmat
	# V8 Task 8/11: one switch also rebuilds the arena silhouette and pushes this
	# region's atmosphere. Both read the preset ONCE, never from _process/_draw.
	mark = _lap("walls+rival", mark)
	_refresh_region_landmarks()
	mark = _lap("landmarks+lut", mark)
	_apply_region_atmosphere()
	mark = _lap("sky+look", mark)
	_sync_dash_quality()
	if player:
		player.apply_render_scale()
	if arena_batch != null:
		arena_batch.set_region(region_idx)
	if shader_warmup != null:
		shader_warmup.request()

func _lap(part: String, since: int) -> int:
	var now: int = Time.get_ticks_usec()
	load_parts[part] = snappedf(float(now - since) / 1000.0, 0.1)
	return now

# V8 Task 8: the landmark root is rebuilt, never accumulated. build_region_landmarks()
# frees the previous silhouette first, so a 0 -> 1 -> 2 -> 0 tour owns exactly one
# root with > 0 meshes at every stop and no stale child.
# V11: 3-region WorldEnvironment LUT switcher. Maps each region to its authored
# colour-grade LUT, assigns it to the live WorldEnvironment adjustment, and toggles
# adjustment_enabled only when a LUT was actually loaded and the player's tunables
# allow grading. Never leaves adjustment_color_correction null when toggling OFF.
const LUT_DIM: int = 16
const LUT_VOLUME: int = 32
# Share of the authored grade mixed over the untouched image.
const LUT_STRENGTH: float = 0.45
# lut path -> ImageTexture3D, so a region switch never rebuilds a volume twice.
var _lut_cache: Dictionary = {}
# Strength the cached volumes were baked at; a Tab 8 change rebuilds them.
var _lut_strength_applied: float = LUT_STRENGTH
# A rebuild bakes 32^3 texels on the CPU, so it waits for the slider to be let go.
const LUT_REBUILD_DELAY: float = 0.35
var _lut_pending_strength: float = -1.0
var _lut_settle_s: float = 0.0

func _tick_radius_debounce(delta: float, pointer_held: bool) -> void:
	if player == null or arena_bounds == null or arena_bounds.region < 0:
		return
	var want: float = player.arena_radius()
	if is_equal_approx(want, arena_bounds.radius):
		_radius_pending = -1.0
		return
	if pointer_held or not is_equal_approx(want, _radius_pending):
		_radius_pending = want
		_radius_settle_s = 0.0
		return
	_radius_settle_s += delta
	if _radius_settle_s >= RADIUS_SETTLE_S:
		_apply_region(region_idx)

func _tick_lut_debounce(delta: float, pointer_held: bool) -> void:
	var want: float = _lut_strength()
	if is_equal_approx(want, _lut_strength_applied):
		_lut_pending_strength = -1.0
		return
	if pointer_held or not is_equal_approx(want, _lut_pending_strength):
		_lut_pending_strength = want
		_lut_settle_s = 0.0
		return
	_lut_settle_s += delta
	if _lut_settle_s >= LUT_REBUILD_DELAY:
		_apply_region_lut(region_idx)

func _lut_strength() -> float:
	if player == null or player.data_store == null:
		return LUT_STRENGTH
	return clampf(player.data_store.tuning_get("lut_strength", LUT_STRENGTH), 0.0, 1.0)

# Trilinear read of the 256x16 strip (x = blue * 16 + red, y = green).
static func _sample_lut_strip(strip: Image, c: Color) -> Color:
	var top: int = LUT_DIM - 1
	var r: float = c.r * top
	var g: float = c.g * top
	var b: float = c.b * top
	var r0: int = int(r)
	var g0: int = int(g)
	var b0: int = int(b)
	var r1: int = mini(r0 + 1, top)
	var g1: int = mini(g0 + 1, top)
	var planes: Array[Color] = []
	for bi in [b0, mini(b0 + 1, top)]:
		var x0: int = bi * LUT_DIM
		var low: Color = strip.get_pixel(x0 + r0, g0).lerp(strip.get_pixel(x0 + r1, g0), r - r0)
		var high: Color = strip.get_pixel(x0 + r0, g1).lerp(strip.get_pixel(x0 + r1, g1), r - r0)
		planes.append(low.lerp(high, g - g0))
	return planes[0].lerp(planes[1], b - b0)

# Godot reads a Texture2D colour correction as a 1D per-channel ramp, so the strip
# must become a real 3D volume, one slice per blue step. The shader samples that
# volume by the raw colour, so texel i has to hold the grade of (i + 0.5) / N;
# anything else darkens the shadows even with an identity grade.
static func build_lut_slices(strip: Image, strength: float) -> Array[Image]:
	var slices: Array[Image] = []
	if strip == null or strip.get_width() != LUT_DIM * LUT_DIM or strip.get_height() != LUT_DIM:
		return slices
	var src := strip.duplicate() as Image
	if src.is_compressed():
		src.decompress()
	var mix_amount: float = clampf(strength, 0.0, 1.0)
	var n: float = float(LUT_VOLUME)
	for b in range(LUT_VOLUME):
		var slice := Image.create_empty(LUT_VOLUME, LUT_VOLUME, false, Image.FORMAT_RGB8)
		for g in range(LUT_VOLUME):
			for r in range(LUT_VOLUME):
				var identity := Color((r + 0.5) / n, (g + 0.5) / n, (b + 0.5) / n)
				slice.set_pixel(r, g, identity.lerp(_sample_lut_strip(src, identity), mix_amount))
		slices.append(slice)
	return slices

func _apply_region_lut(target_region_idx: int) -> void:
	var lut_path: String = ""
	match target_region_idx:
		0:
			lut_path = "res://assets/luts/lut_ink_cathedral.png"
		1:
			lut_path = "res://assets/luts/lut_megastructure.png"
		2:
			lut_path = "res://assets/luts/lut_gothic_eclipse.png"
	_lut_serial += 1
	var strength: float = _lut_strength()
	if not is_equal_approx(strength, _lut_strength_applied):
		_lut_cache.clear()
		_lut_strength_applied = strength
	var lut_tex: ImageTexture3D = _lut_cache.get(lut_path)
	if lut_tex == null and ResourceLoader.exists(lut_path):
		var strip_tex := load(lut_path) as Texture2D
		var slices: Array[Image] = build_lut_slices(strip_tex.get_image() if strip_tex else null, strength)
		if not slices.is_empty():
			lut_tex = ImageTexture3D.new()
			lut_tex.create(Image.FORMAT_RGB8, LUT_VOLUME, LUT_VOLUME, LUT_VOLUME, false, slices)
			_lut_cache[lut_path] = lut_tex
	for n in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (n as WorldEnvironment).environment
		if env == null:
			continue
		env.adjustment_color_correction = lut_tex
		env.adjustment_enabled = lut_tex != null and player != null and player.tune_bool("lut_grading_enabled", true)
		break
	# A beat grade on screen keeps the LUT out of its way.
	if director != null and director.grade_name != "":
		director.refresh()

func _refresh_region_landmarks() -> void:
	if story_mgr == null or not story_mgr.has_method("build_region_landmarks"):
		return
	story_mgr.call("build_region_landmarks", region_idx)
	if story_mgr.has_method("ensure_twin_moons"):
		story_mgr.call("ensure_twin_moons", get_parent())
	_apply_region_lut(region_idx)
	# V10: give the floating monoliths real Jolt collisions so they are
	# jumpable/wall-kickable and Superdash Pierce has something solid to shatter.
	# The bodies live INSIDE the landmark root, so a region switch frees them in
	# one go with no orphans. build_region_landmarks itself stays physics-free.
	if story_mgr.has_method("ensure_pillar_collisions"):
		story_mgr.call("ensure_pillar_collisions", story_mgr.get("landmark_root"))

# The region's look is data; look_director.gd is the one place that applies it.
func _apply_region_atmosphere() -> void:
	if look_director == null:
		return
	look_director.apply_region(region_idx)
	look_director.rebake()

# V8 Task 6: one forwarder for every path here that can move the tier - the P5
# blade, the render-scale step, a region quality sync and the player's own
# thermal step-down. Cached, so the 10 Hz telemetry tick costs one int compare.
func _sync_dash_quality() -> void:
	_sync_perf_sliders()
	if player == null or player.data_store == null or player.dash_vfx == null:
		return
	# One track per arena, one for the menu; asking for the track that already plays costs a compare.
	player.dash_vfx.sounds.play_music("menu" if in_menu() else player.dash_vfx.SoundBank.TRACKS[clampi(region_idx, 0, 2)])
	var tier: int = clampi(int(round(player.data_store.tuning_get("quality_tier", 2.0))), 0, CombatData.QUALITY_TIERS.size() - 1)
	if tier == _dash_quality_applied:
		return
	player.dash_vfx.set_quality_tier(tier)
	_dash_quality_applied = tier

func _screen_max_hz() -> int:
	var hz: float = DisplayServer.screen_get_refresh_rate()
	if hz <= 1.0:
		hz = 60.0
	return int(clampf(snappedf(hz, 1.0), 60.0, 240.0))

# Steady 40 needs a screen whose rate it divides (120 Hz: every picture stays for exactly three refreshes). Elsewhere it would
# stutter, so it is neither offered nor used there.
static func cap_fits(cap: int, panel_hz: int) -> bool:
	return cap != 40 or panel_hz % 40 == 0

func chosen_cap() -> int:
	var cap: int = FPS_CAPS[fps_mode_idx]
	return cap if cap_fits(cap, panel_hz_cached) else 0

func _apply_display_mode() -> int:
	var target: int = chosen_cap()
	var cap: int = panel_hz_cached if target == 0 else target
	if target == 0 and tuned_cap > 0.0:
		cap = mini(cap, int(tuned_cap))
	if target == 90 and refused_90:
		cap = 60
	Engine.max_fps = paced(cap)
	# Render at the panel's native rate, simulate at a fixed 60 Hz: same feel, ~1/3 of the CPU.
	# physics/common/physics_interpolation=true keeps 60 Hz movement smooth at 120-165 Hz.
	Engine.physics_ticks_per_second = 60
	if not (DisplayServer.get_name() in ["Android", "iOS", "Web"]):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if cap >= panel_hz_cached else DisplayServer.VSYNC_DISABLED)
	return cap

# Engine.max_fps for a wanted cap. At the screen's own rate two clocks would pace the same frame (the engine's sleep and
# vsync); they drift against each other and frames miss their slot. There the screen alone paces (0 = no engine limit).
static func pace_cap(cap: int, panel_hz: int, vsync_only: bool) -> int:
	return 0 if vsync_only and cap >= panel_hz else cap

func paced(cap: int) -> int:
	if DisplayServer.get_name() == "headless":
		return cap
	return pace_cap(cap, panel_hz_cached, _tune_bool("perf_vsync_only", false))

# Tab 8 perf sliders (cap, limiter, LOW savers) act as soon as one moves. Polled with the tier, 10 times a second.
var _perf_sig: Array = []

func _sync_perf_sliders() -> void:
	if player == null or player.data_store == null:
		return
	var ds: Node = player.data_store
	var sig: Array = [fps_mode_idx, ds.tuning_bool("perf_vsync_only", false), ds.quality_tier_index(), ds.tuning_get("perf_low_layers", 1.0),
		ds.tuning_bool("perf_low_occluder_fade", true), ds.tuning_bool("perf_low_simple_cel", false), ds.tuning_bool("perf_low_arena", true), ds.tuning_bool("low_scale_055", true)]
	if sig == _perf_sig:
		return
	var before: Array = _perf_sig
	_perf_sig = sig
	if before.is_empty():
		return # boot applied everything already
	if before[0] != sig[0] or before[1] != sig[1]:
		refused_90 = false
		apply_frame_cap()
	if before.slice(2) != sig.slice(2):
		player.apply_quality_tier()
		if look_director != null:
			look_director.apply()

# The cap the player (or first-launch tuning) asks for; the governor may go lower.
func user_cap_hz() -> float:
	# A phone that booted in its slow mode reports the fast one a moment later.
	panel_hz_cached = maxi(panel_hz_cached, _screen_max_hz())
	var target: int = chosen_cap()
	if target == 90 and refused_90:
		return 60.0
	if target > 0:
		return float(target)
	return minf(float(panel_hz_cached), tuned_cap) if tuned_cap > 0.0 else float(panel_hz_cached)

# Caps the frame rate and asks Android for the screen mode that matches it.
func apply_frame_cap() -> void:
	tuned_cap = float(Calibration.record_for(OS.get_model_name()).get("cap", 0.0))
	panel_hz_cached = maxi(panel_hz_cached, _screen_max_hz())
	var cap: int = _apply_display_mode()
	if not OS.has_feature("mobile"):
		return
	DisplayRefresh.request(DisplayRefresh.HIGHEST if ((_tune_bool("display_request_max", true) and cap != 90) or cap >= panel_hz_cached or cap == 40) else float(cap))
	if is_inside_tree():
		get_tree().create_timer(2.0).timeout.connect(_confirm_screen_mode.bind(cap))

var _asked_again: int = 0

# 90 only if the screen really switched; otherwise 60, which a 120 Hz panel can pace.
func _confirm_screen_mode(cap: int) -> void:
	# The drawing surface was not there yet, or Android has not switched: asked again, three times at most.
	if OS.get_name() == "Android" and _asked_again < 3 and (DisplayRefresh.surfaces == 0 or DisplayRefresh.asked_hz > DisplayRefresh.current_hz() + 5.0):
		_asked_again += 1
		DisplayRefresh.request(DisplayRefresh.asked_hz)
		get_tree().create_timer(2.0).timeout.connect(_confirm_screen_mode.bind(cap))
	if cap == 90 and absf(DisplayRefresh.current_hz() - 90.0) > 5.0:
		refused_90 = true
		if tuned_cap > 60.0:
			tuned_cap = 60.0
		_apply_display_mode()
		DisplayRefresh.request(60.0)
	elif cap >= panel_hz_cached:
		panel_hz_cached = maxi(panel_hz_cached, _screen_max_hz())
		_apply_display_mode()

func arena_loading() -> bool:
	return arena_batch == null or not arena_batch.settled() or shader_warmup == null or shader_warmup.busy()

func _cycle_fps() -> void:
	panel_hz_cached = maxi(panel_hz_cached, _screen_max_hz())
	var at: int = FPS_ORDER.find(fps_mode_idx)
	for step in range(1, FPS_ORDER.size() + 1):
		fps_mode_idx = FPS_ORDER[(at + step) % FPS_ORDER.size()]
		if cap_fits(FPS_CAPS[fps_mode_idx], panel_hz_cached):
			break
	refused_90 = false
	apply_frame_cap()
	_perf_sig = [] # applied here
	if player != null and player.data_store != null:
		player.data_store.save_to_disk(player, combat)

func _fps_text() -> String:
	if Engine.max_fps <= 0:
		return "%d Hz" % panel_hz_cached
	return "%d Hz" % Engine.max_fps

func _cycle_ai() -> void:
	if combat:
		combat.ai_mode = ((combat.ai_mode + 1) % 4) as GestureCombat.AIMode

func _toggle_build() -> void:
	if combat:
		combat.build_mode_active = not combat.build_mode_active

func _save_loadout() -> void:
	if player and player.data_store:
		if player.dash_vfx:
			player.data_store.placed_blocks = player.dash_vfx.serialize_user_blocks()
		player.data_store.save_to_disk(player, combat)
		if combat: combat.last_combat_action = "SAVED TO JSON!"

# =============================================================================
#  MOBILE TOUCH THEME
#  Obsidian card, 1 px crisp border, 10 px radius, >= 44 px tall controls. A
#  phone never has to hit a 14 px checkbox or a hairline spinner again.
# =============================================================================
func _build_mobile_theme() -> Theme:
	var t := Theme.new()
	var card := _flat_box(Color(0.045, 0.045, 0.058, 0.97), Color(0.26, 0.28, 0.36), 12)
	card.set_content_margin_all(14)
	card.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
	card.shadow_size = 10
	t.set_stylebox("panel", "PanelContainer", card)

	for btn_type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", btn_type, _flat_box(Color(0.10, 0.10, 0.13), Color(0.30, 0.32, 0.42), 10))
		t.set_stylebox("hover", btn_type, _flat_box(Color(0.15, 0.15, 0.20), Color(0.62, 0.64, 0.78), 10))
		t.set_stylebox("pressed", btn_type, _flat_box(Color(0.86, 0.10, 0.16), Color(1.0, 0.32, 0.36), 10))
		t.set_stylebox("disabled", btn_type, _flat_box(Color(0.07, 0.07, 0.09), Color(0.20, 0.21, 0.26), 10))
		t.set_stylebox("focus", btn_type, StyleBoxEmpty.new())
		t.set_color("font_color", btn_type, Color(0.93, 0.94, 0.98))
		t.set_color("font_hover_color", btn_type, Color(1.0, 1.0, 1.0))
		t.set_color("font_pressed_color", btn_type, Color(1.0, 1.0, 1.0))
		t.set_font_size("font_size", btn_type, 16)

	# Booleans read as big toggles: dark pill when OFF, crimson pill when ON.
	for chk_state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var lit: bool = chk_state in ["pressed", "hover_pressed"]
		var bg: Color = Color(0.58, 0.06, 0.12) if lit else Color(0.09, 0.09, 0.12)
		var bd: Color = Color(1.0, 0.35, 0.40) if lit else Color(0.30, 0.32, 0.42)
		var sb := _flat_box(bg, bd, 10)
		sb.content_margin_left = 12.0
		sb.content_margin_right = 12.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		t.set_stylebox(chk_state, "CheckBox", sb)
	t.set_color("font_color", "CheckBox", Color(0.88, 0.90, 0.96))
	t.set_color("font_pressed_color", "CheckBox", Color(1.0, 0.96, 0.96))
	t.set_color("font_hover_pressed_color", "CheckBox", Color(1.0, 1.0, 1.0))
	t.set_font_size("font_size", "CheckBox", 16)

	# Sliders: thick coloured track + a 30 px round grabber you can actually grab.
	var track := _flat_box(Color(0.14, 0.14, 0.19), Color(0.26, 0.28, 0.36), 7)
	track.content_margin_top = 7.0
	track.content_margin_bottom = 7.0
	t.set_stylebox("slider", "HSlider", track)
	var fill := _flat_box(Color(0.90, 0.13, 0.20), Color(1.0, 0.36, 0.40), 7)
	fill.content_margin_top = 7.0
	fill.content_margin_bottom = 7.0
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grab := _make_grabber_texture()
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)
	t.set_icon("grabber_disabled", "HSlider", grab)

	var line := _flat_box(Color(0.08, 0.08, 0.11), Color(0.30, 0.32, 0.42), 8)
	line.set_content_margin_all(6)
	t.set_stylebox("normal", "LineEdit", line)
	t.set_stylebox("focus", "LineEdit", _flat_box(Color(0.10, 0.10, 0.14), Color(0.90, 0.20, 0.26), 8))
	t.set_font_size("font_size", "LineEdit", 16)
	t.set_color("font_color", "LineEdit", Color(0.92, 0.93, 0.98))

	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_font_size("font_size", "Label", 15)
	t.set_color("font_color", "Label", Color(0.90, 0.91, 0.96))
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("separation", "VBoxContainer", 8)
	return t

func _flat_box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	return sb

# 30x30 anti-aliased disc, used as the HSlider grabber icon.
func _make_grabber_texture() -> ImageTexture:
	var s := 30
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(float(s), float(s)) * 0.5
	var r := float(s) * 0.5 - 1.0
	for y in range(s):
		for x in range(s):
			var d := Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(c)
			var a := clampf(r - d + 1.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.97, 0.98, 1.0, a))
	return ImageTexture.create_from_image(img)

# Walks a freshly built tab (or the rebuilt Tab 8) and stamps the touch sizes on
# every widget, including the auto-generated sliders. No per-key UI code.
func _apply_mobile_widgets(n: Node) -> void:
	if n == null:
		return
	if n is HSlider:
		(n as HSlider).custom_minimum_size.y = TOUCH_ROW_H
	elif n is OptionButton:
		(n as OptionButton).custom_minimum_size.y = TOUCH_ROW_H
	elif n is CheckBox:
		var cb := n as CheckBox
		cb.custom_minimum_size.y = TOUCH_ROW_H
		_style_toggle_label(cb)
		if not cb.has_meta("touch_wired"):
			cb.set_meta("touch_wired", true)
			cb.toggled.connect(_refresh_toggle_label.bind(cb))
	elif n is Button:
		(n as Button).custom_minimum_size.y = TOUCH_PILL_H
	elif n is SpinBox:
		(n as SpinBox).custom_minimum_size = Vector2(116, TOUCH_ROW_H)
	elif n is LineEdit:
		(n as LineEdit).custom_minimum_size.y = TOUCH_ROW_H
	for c in n.get_children():
		_apply_mobile_widgets(c)

# ON / OFF is spelled out on the pill itself, so the state is unmistakable on a
# sun-lit phone screen even before you read the crimson fill.
func _style_toggle_label(cb: CheckBox) -> void:
	var base: String = str(cb.get_meta("base_label", ""))
	if base.is_empty():
		base = cb.text.strip_edges()
		cb.set_meta("base_label", base)
	cb.text = ("[ ON ]  " if cb.button_pressed else "[ OFF ]  ") + base

func _refresh_toggle_label(_on: bool, cb: CheckBox) -> void:
	_style_toggle_label(cb)

# =============================================================================
#  HEADER QUICK CONTROLS
# =============================================================================
func _select_tab(idx: int) -> void:
	if tab_container == null or tab_container.get_tab_count() <= 0:
		return
	tab_container.current_tab = clampi(idx, 0, tab_container.get_tab_count() - 1)
	_sync_tab_pills(tab_container.current_tab)

func _sync_tab_pills(_idx: int = -1) -> void:
	if tab_container == null:
		return
	for i in range(tab_pills.size()):
		var pill: Button = tab_pills[i]
		if pill:
			pill.set_pressed_no_signal(i == tab_container.current_tab)

func _set_paused(on: bool) -> void:
	var tree := get_tree()
	if tree:
		A4Anim.clear_all(tree)
		tree.paused = on
	if on:
		# V11: opening the P5 pause menu must tear down any live Ink Cut stroke so a
		# half-drawn cut can never survive across the pause/camera-override boundary.
		_abort_active_ink_cut_safe("pause")
	if pause_button:
		pause_button.text = "[ RESUME ]" if on else "[ PAUSE ]"
	if pause_badge:
		pause_badge.visible = on

func _toggle_pause() -> void:
	_set_paused(not get_tree().paused)

func _sandbox_immortal() -> bool:
	return bool(player and player.data_store and player.data_store.tuning_bool("immortal_mode", false))

# God Mode pill target. The saved knob is immortal_mode (Tab 8 Sandbox Immortal);
# this is the one-tap shortcut the header exposes.
func _set_sandbox_immortal(on: bool) -> void:
	if player and player.data_store:
		player.data_store.tuning["immortal_mode"] = on
	if god_button and god_button.button_pressed != on:
		god_button.set_pressed_no_signal(on)

func _toggle_sandbox_immortal() -> void:
	_set_sandbox_immortal(not _sandbox_immortal())

func _show_toast(msg: String) -> void:
	if toast_label == null:
		return
	toast_label.text = msg
	toast_timer = 3.0 if not msg.is_empty() else 0.0

# "COPY ALL": one tap dumps every live tuning + combat number to the system
# clipboard and to user://balance_values.txt, so a playtest note survives the app.
func _export_all_values() -> String:
	var lines := PackedStringArray()
	lines.append("# SASTI SPARKLING ZERO - live balance values")
	lines.append("# %s" % Time.get_datetime_string_from_system())
	if player and player.data_store:
		var ds = player.data_store
		lines.append("")
		lines.append("[tuning]")
		for k in ds.TUNING_SPEC.keys():
			lines.append("%s = %s" % [str(k), _fmt_num(ds.tuning_get(str(k), float(ds.TUNING_SPEC[k][0])))])
		for bk in ds.TUNING_BOOLS.keys():
			lines.append("%s = %s" % [str(bk), "true" if ds.tuning_bool(str(bk)) else "false"])
		lines.append("")
		lines.append("[profile]")
		var tier: int = ds.quality_tier_index()
		lines.append("quality_tier = %d (%s)" % [tier, ds.tier_label(tier)])
		lines.append("render_scale = %s" % _fmt_num(ds.tuning_get("render_scale", 1.0)))
		lines.append("active_profile = %s" % player.active_race_name)
	if player:
		lines.append("")
		lines.append("[player]")
		for prop in ["run_speed", "sprint_speed", "base_fov",
				"anim_step_fps", "cel_cut_threshold", "outline_width", "rim_strength"]:
			lines.append("%s = %s" % [prop, _fmt_num(float(player.get(prop)))])
	if combat:
		lines.append("")
		lines.append("[ai]")
		for prop in ["ai_telegraph_time", "ai_attack_cooldown", "ai_adaptation_rate"]:
			lines.append("%s = %s" % [prop, _fmt_num(float(combat.get(prop)))])
	var txt: String = "\n".join(lines) + "\n"

	var clipboard_ok: bool = false
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(txt)
		clipboard_ok = true
	var f := FileAccess.open(BALANCE_PATH, FileAccess.WRITE)
	var file_ok := false
	if f:
		f.store_string(txt)
		f.close()
		file_ok = true
	if clipboard_ok and file_ok:
		_show_toast("Copied to clipboard & user://balance_values.txt")
	elif file_ok:
		_show_toast("Saved user://balance_values.txt")
	else:
		_show_toast("Export failed: check app storage")
	return txt

func _fmt_num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(round(v)))
	return "%.3f" % v

func _make_scroll_tab(tab_name: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = tab_name
	# Vertical drag only: a horizontal scroll inside a phone panel would compete
	# with the slider drags, and there is nothing to scroll sideways.
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.follow_focus = true
	tab_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	sc.add_child(vb)
	return vb

func _add_row(parent: Control, obj: Object, prop: String, min_v: float, max_v: float, step_v: float = 0.5) -> void:
	if not obj: return
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := Label.new()
	l.text = prop
	l.custom_minimum_size = Vector2(180, 0)
	h.add_child(l)

	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sp := SpinBox.new()
	sp.min_value = min_v
	sp.max_value = max_v
	sp.step = step_v
	sp.allow_greater = true
	sp.allow_lesser = true
	sp.custom_minimum_size = Vector2(95, 0)

	var init_val: float = float(obj.get(prop)) if obj.get(prop) != null else 0.0
	s.value = init_val
	sp.value = init_val

	var guard: Array[bool] = [false]
	var apply_fn := func(v: float):
		obj.set(prop, v)
		if prop in ["cel_cut_threshold", "outline_width", "rim_strength", "hatch_width"] and player:
			player.update_cel_shader(player.cel_cut_threshold, player.outline_width, player.rim_strength)
		elif prop in ["char_height", "char_width", "weapon_scale", "model_scale"] and player:
			player.apply_character_proportions()
		elif prop in ["eye_hue", "eye_pupil_scale", "eye_glow_strength"] and player:
			player.update_eye_shader()
	s.value_changed.connect(func(v: float):
		if guard[0]: return
		guard[0] = true; sp.value = v; apply_fn.call(v); guard[0] = false
	)
	sp.value_changed.connect(func(v: float):
		if guard[0]: return
		guard[0] = true; s.value = v; apply_fn.call(v); guard[0] = false
	)
	h.add_child(s)
	h.add_child(sp)

func _build_tab_physics() -> void:
	var vb := _make_scroll_tab("1. Camera & Physics")
	var p_defs := [
		["camera_offset_y", 0.8, 6.0, 0.1], ["camera_offset_x", -2.5, 2.5, 0.05],
		["camera_pitch_bias", -45.0, 15.0, 1.0], ["camera_distance", 1.5, 14.0, 0.2],
		["base_fov", 50.0, 115.0, 1.0], ["camera_sensitivity", 0.05, 1.0, 0.01],
		["run_speed", 4.0, 45.0, 0.5], ["sprint_speed", 10.0, 70.0, 0.5],
		["jump_velocity", 5.0, 35.0, 0.5],
		["air_combo_gravity_scale", 0.02, 1.0, 0.02]
	]
	for d in p_defs:
		_add_row(vb, player, d[0], d[1], d[2], d[3])

func _build_tab_races() -> void:
	var vb := _make_scroll_tab("2. Profile & Dash")
	var top := HBoxContainer.new()
	vb.add_child(top)
	var r_opt := OptionButton.new()
	r_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["Profile_1", "Profile_2", "Profile_3", "Profile_4"]:
		r_opt.add_item(k)
	top.add_child(r_opt)

	var style_row := HBoxContainer.new()
	var s_lbl := Label.new(); s_lbl.text = "Dash Style:"; s_lbl.custom_minimum_size = Vector2(140, 0)
	style_row.add_child(s_lbl)
	var style_opt := OptionButton.new()
	for st in PlayerController.DashStyle.keys(): style_opt.add_item(st)
	style_row.add_child(style_opt)

	var chk_after := CheckBox.new()
	chk_after.text = "Paradox Afterimage Clones"
	chk_after.button_pressed = false
	style_row.add_child(chk_after)
	vb.add_child(style_row)

	style_opt.item_selected.connect(func(idx: int):
		if player:
			player.dash_style = idx as PlayerController.DashStyle
			if player.data_store:
				player.data_store.profiles[player.active_race_name]["dash_style"] = idx
	)
	chk_after.toggled.connect(func(on: bool):
		if player:
			player.afterimage_enabled = on
			if player.data_store:
				player.data_store.profiles[player.active_race_name]["afterimage_on"] = on
			if not on and player.dash_vfx:
				player.dash_vfx.clear_afterimages()
	)
	r_opt.item_selected.connect(func(idx: int):
		if player:
			player.apply_race_by_name(r_opt.get_item_text(idx))
			style_opt.selected = player.dash_style
			chk_after.button_pressed = player.afterimage_enabled
	)

	for d in [["max_hp", 200.0, 5000.0, 50.0], ["max_mana", 20.0, 500.0, 10.0], ["physical_strength", 0.2, 5.0, 0.05], ["base_power", 0.2, 5.0, 0.05], ["step_mult", 0.5, 3.0, 0.05]]:
		_add_row(vb, player, d[0], d[1], d[2], d[3])

func _build_tab_moves() -> void:
	var vb := _make_scroll_tab("3. Move Slots")
	var top := HBoxContainer.new(); vb.add_child(top)
	var m_opt := OptionButton.new(); m_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var slot_keys := ["Slot_1_Up", "Slot_2_Down", "Slot_3_Left", "Slot_4_Right", "Slot_5_Diag_UL", "Slot_6_Diag_UR", "Slot_7_Burst", "Slot_8_Counter"]
	for k in slot_keys: m_opt.add_item(k)
	top.add_child(m_opt)

	var new_m := LineEdit.new(); new_m.placeholder_text = "New Move Slot Name..."; top.add_child(new_m)
	var b_add := Button.new(); b_add.text = "+ Add Slot"; top.add_child(b_add)

	var dyn := VBoxContainer.new(); vb.add_child(dyn)
	var rebuild := func(m_key: String):
		for c in dyn.get_children(): c.queue_free()
		if not player or not player.data_store or not player.data_store.move_slots.has(m_key): return
		var entry: Dictionary = player.data_store.move_slots[m_key]
		for f in [["step_force", 0.0, 50.0], ["lunge_force", 0.0, 60.0], ["vertical_lift", -30.0, 30.0], ["dmg", 10.0, 600.0], ["posture", 5.0, 300.0], ["knockback", 0.0, 45.0], ["launch_y", -25.0, 25.0], ["roll_deg", -180.0, 180.0]]:
			var row := HBoxContainer.new(); dyn.add_child(row)
			var l := Label.new(); l.text = f[0]; l.custom_minimum_size = Vector2(160, 0); row.add_child(l)
			var sp := SpinBox.new(); sp.min_value = f[1]; sp.max_value = f[2]; sp.step = 0.5; sp.allow_greater = true
			sp.value = float(entry.get(f[0], 10.0))
			var k_name: String = f[0]
			sp.value_changed.connect(func(v: float): entry[k_name] = v)
			row.add_child(sp)

	m_opt.item_selected.connect(func(i: int): rebuild.call(m_opt.get_item_text(i)))
	b_add.pressed.connect(func():
		if not player or not player.data_store or new_m.text.strip_edges().is_empty(): return
		var nk := new_m.text.strip_edges()
		player.data_store.move_slots[nk] = {"dir": "UP", "step_force": 15.0, "lunge_force": 18.0, "vertical_lift": 5.0, "dmg": 100.0, "posture": 45.0, "knockback": 8.0, "launch_y": 5.0, "roll_deg": 45.0}
		m_opt.add_item(nk)
		m_opt.selected = m_opt.item_count - 1
		rebuild.call(nk)
	)
	call_deferred("_deferred_init_moves", rebuild)

func _deferred_init_moves(cb: Callable) -> void:
	cb.call("Slot_1_Up")

func _build_tab_spells() -> void:
	var vb := _make_scroll_tab("4. Spell Maker")
	var top := HBoxContainer.new(); vb.add_child(top)
	var sp_opt := OptionButton.new(); sp_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["Spell_Slot_1", "Spell_Slot_2", "Spell_Slot_3", "Spell_Slot_4", "Spell_Slot_5", "Spell_Slot_6"]:
		sp_opt.add_item(k)
	top.add_child(sp_opt)

	var new_sp := LineEdit.new(); new_sp.placeholder_text = "New Spell Slot Name..."; top.add_child(new_sp)
	var b_add := Button.new(); b_add.text = "+ Add Spell"; top.add_child(b_add)

	var dyn := VBoxContainer.new(); vb.add_child(dyn)
	var rebuild := func(s_key: String):
		for c in dyn.get_children(): c.queue_free()
		if not player or not player.data_store or not player.data_store.spell_slots.has(s_key): return
		var entry: Dictionary = player.data_store.spell_slots[s_key]

		var seq_row := HBoxContainer.new(); dyn.add_child(seq_row)
		var sl := Label.new(); sl.text = "Swipe Sequence (UP,DOWN,LEFT,RIGHT):"; sl.custom_minimum_size = Vector2(240, 0); seq_row.add_child(sl)
		var seq_edit := LineEdit.new(); seq_edit.text = str(entry.get("sequence", "UP,UP")); seq_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seq_edit.text_changed.connect(func(txt: String): entry["sequence"] = txt.to_upper().strip_edges())
		seq_row.add_child(seq_edit)

		for f in [["step_force", 5.0, 50.0], ["vertical_hop", 0.0, 25.0], ["dmg", 20.0, 600.0], ["posture", 10.0, 300.0], ["proj_speed", 15.0, 120.0]]:
			var row := HBoxContainer.new(); dyn.add_child(row)
			var l := Label.new(); l.text = f[0]; l.custom_minimum_size = Vector2(180, 0); row.add_child(l)
			var sp := SpinBox.new(); sp.min_value = f[1]; sp.max_value = f[2]; sp.step = 1.0; sp.allow_greater = true
			sp.value = float(entry.get(f[0], 20.0))
			var k_name: String = f[0]
			sp.value_changed.connect(func(v: float): entry[k_name] = v)
			row.add_child(sp)

	sp_opt.item_selected.connect(func(i: int): rebuild.call(sp_opt.get_item_text(i)))
	b_add.pressed.connect(func():
		if not player or not player.data_store or new_sp.text.strip_edges().is_empty(): return
		var nk := new_sp.text.strip_edges()
		player.data_store.spell_slots[nk] = {"sequence": "UP,DOWN,UP", "step_force": 24.0, "vertical_hop": 6.0, "dmg": 175.0, "posture": 80.0, "proj_speed": 52.0, "color": [0.95, 0.15, 0.2]}
		sp_opt.add_item(nk)
		sp_opt.selected = sp_opt.item_count - 1
		rebuild.call(nk)
	)
	call_deferred("_deferred_init_spells", rebuild)

func _deferred_init_spells(cb: Callable) -> void:
	cb.call("Spell_Slot_1")

func _build_tab_visuals() -> void:
	var vb := _make_scroll_tab("5. Shaders & AI")
	if look_director == null:
		look_director = LookDirector.new()
		look_director.setup(self, player)
		target_tier = TargetLook.new()
		target_tier.setup(self)
		add_child(target_tier)
		add_child(look_director)
	look_editor = LookEditor.new()
	look_editor.setup(look_director)
	vb.add_child(look_editor)
	var grade_editor := GradeEditor.new()
	grade_editor.setup(self)
	vb.add_child(grade_editor)
	_add_row(vb, player, "anim_step_fps", 6.0, 60.0, 1.0)
	_add_row(vb, player, "cel_cut_threshold", 0.05, 0.95, 0.02)
	_add_row(vb, player, "hatch_width", 0.0, 0.25, 0.01)
	_add_row(vb, player, "outline_width", 0.0, 0.08, 0.002)
	_add_row(vb, player, "rim_strength", 0.0, 2.5, 0.05)
	_add_row(vb, combat, "ai_telegraph_time", 0.15, 1.2, 0.05)
	_add_row(vb, combat, "ai_attack_cooldown", 0.4, 3.5, 0.1)
	_add_row(vb, combat, "ai_adaptation_rate", 0.05, 1.0, 0.05)
	var rst := Button.new()
	rst.text = " [ Reset Dummies & Rebuild Shattered Pillars ] "
	rst.pressed.connect(func():
		if combat:
			combat._init_targets()
			combat.player_habits.clear()
		if player and player.dash_vfx:
			player.dash_vfx.reset_destructibles()
	)
	vb.add_child(rst)

	# V8 Task 1B: the ONLY way back to a second live dummy. Boot, region travel and
	# Boss Rush all keep one regional boss, so a phone never meets two rivals.
	var multi_chk := CheckBox.new()
	multi_chk.text = "Multi-Enemy Sandbox (wake the parked second dummy)"
	multi_chk.toggled.connect(func(on: bool):
		if combat: combat.set_multi_enemy_sandbox(on)
	)
	vb.add_child(multi_chk)

func _build_tab_world_and_char() -> void:
	var vb := _make_scroll_tab("6. World & Char Maker")

	var lbl_c := Label.new(); lbl_c.text = "— CHARACTER PROPORTIONS & OUTFIT LOADER —"
	vb.add_child(lbl_c)
	_add_row(vb, player, "char_height", 0.65, 1.65, 0.02)
	_add_row(vb, player, "char_width", 0.65, 1.55, 0.02)
	_add_row(vb, player, "weapon_scale", 0.5, 2.5, 0.05)

	var lbl_eye := Label.new(); lbl_eye.text = "— 2D UV EYE SHAPE & COLOR CUSTOMIZER —"
	vb.add_child(lbl_eye)
	var erow := HBoxContainer.new(); vb.add_child(erow)
	var elbl := Label.new(); elbl.text = "2D Eye Shape:"; elbl.custom_minimum_size = Vector2(160, 0); erow.add_child(elbl)
	var eopt := OptionButton.new(); eopt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for es in ["0: SLIT_DEMON", "1: HOLLOW_RING", "2: CROSS_STAR", "3: CRESCENT_ECLIPSE", "4: CELESTIAL_CONSTELLATION"]:
		eopt.add_item(es)
	if player: eopt.selected = clampi(player.eye_shape, 0, 4)
	eopt.item_selected.connect(func(idx: int):
		if player:
			player.eye_shape = idx
			player.update_eye_shader()
	)
	erow.add_child(eopt)
	_add_row(vb, player, "eye_hue", 0.0, 1.0, 0.02)
	_add_row(vb, player, "eye_pupil_scale", 0.4, 2.2, 0.05)
	_add_row(vb, player, "eye_glow_strength", 0.2, 5.0, 0.1)
	var maker := ExpressionMaker.new()
	maker.setup(self)
	vb.add_child(maker)

	var lbl_j := Label.new(); lbl_j.text = "— SPRING-BONE JIGGLE & KNOCKOUT RAGDOLL PHYSICS —"
	vb.add_child(lbl_j)
	_add_row(vb, player, "jiggle_stiffness", 2.0, 45.0, 1.0)
	_add_row(vb, player, "jiggle_damping", 0.5, 15.0, 0.5)
	_add_row(vb, player, "jiggle_gravity", -1.5, 2.5, 0.1)
	_add_row(vb, player, "ragdoll_bouncy", 0.1, 0.9, 0.05)

	var rag_row := HBoxContainer.new(); vb.add_child(rag_row)
	var b_rag_p := Button.new(); b_rag_p.text = " [ Test Player Ragdoll KO ] "
	b_rag_p.pressed.connect(func():
		if player: player.trigger_ragdoll_ko(1.25, Vector3(0, 12.0, 14.0))
	)
	rag_row.add_child(b_rag_p)

	var b_rag_e := Button.new(); b_rag_e.text = " [ Trigger Boss Ragdoll KO ] "
	b_rag_e.pressed.connect(func():
		if combat:
			for t in combat.target_stats.keys():
				if is_instance_valid(t):
					combat.target_stats[t]["posture"] = combat.target_stats[t]["max_posture"]
					combat.apply_damage(t as Node3D, 250.0, 100.0, Vector3(0, 13.0, -16.0))
	)
	rag_row.add_child(b_rag_e)

	var lbl_slots := Label.new(); lbl_slots.text = "— MODULAR CLOTHING SLOT SWITCHER (MIX & MATCH) —"
	vb.add_child(lbl_slots)
	var slot_defs := [
		["Head / Mask:", "slot_head"],
		["Veil / Cloak:", "slot_veil"],
		["Upper Armor:", "slot_upper"],
		["Lower Garb:", "slot_lower"],
		["Weapon Kit:", "slot_weapon"]
	]
	for sd in slot_defs:
		var srow := HBoxContainer.new(); vb.add_child(srow)
		var slbl := Label.new(); slbl.text = sd[0]; slbl.custom_minimum_size = Vector2(160, 0); srow.add_child(slbl)
		var sopt := OptionButton.new(); sopt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var styles := ["HERO", "VEIL", "NONE"]
		for st in styles: sopt.add_item(st)
		var prop_name: String = sd[1]
		if player:
			var cur_val := str(player.get(prop_name))
			var idx := styles.find(cur_val)
			if idx != -1: sopt.selected = idx
		sopt.item_selected.connect(func(i: int):
			if player:
				var chosen := sopt.get_item_text(i)
				player.set(prop_name, chosen)
				if player.data_store and player.data_store.profiles.has(player.active_race_name):
					player.data_store.profiles[player.active_race_name][prop_name] = chosen
				player.apply_modular_clothing_slots()
		)
		srow.add_child(sopt)

	var m_row := HBoxContainer.new(); vb.add_child(m_row)
	var b_hero := Button.new(); b_hero.text = "Equip Dark Seinen Hero"; b_hero.pressed.connect(func(): if player: player.swap_custom_model("res://models/hero.glb")); m_row.add_child(b_hero)
	var b_boss := Button.new(); b_boss.text = "Equip Gilded Veil Boss"; b_boss.pressed.connect(func(): if player: player.swap_custom_model("res://models/boss_veil.glb")); m_row.add_child(b_boss)

	var p_edit := LineEdit.new(); p_edit.placeholder_text = "user://assets/custom.glb or res://models/hero.glb"; p_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; m_row.add_child(p_edit)
	var b_load := Button.new(); b_load.text = " Load .GLB "; b_load.pressed.connect(func(): if player: player.swap_custom_model(p_edit.text)); m_row.add_child(b_load)

	var lbl_w := Label.new(); lbl_w.text = "— MINECRAFT-STYLE ARENA BLOCK & FLORA BUILDER —"
	vb.add_child(lbl_w)

	var b_row := HBoxContainer.new(); vb.add_child(b_row)
	var chk_build := CheckBox.new(); chk_build.text = "Enable Tap-to-Place Build Mode"
	chk_build.toggled.connect(func(on: bool):
		if combat:
			combat.build_mode_active = on
	)
	b_row.add_child(chk_build)

	var chk_del := CheckBox.new(); chk_del.text = "Delete Mode (Tap Block to Remove)"
	chk_del.toggled.connect(func(on: bool): if combat: combat.delete_mode_active = on)
	b_row.add_child(chk_del)

	var kind_row := HBoxContainer.new(); vb.add_child(kind_row)
	var k_lbl := Label.new(); k_lbl.text = "Block / Tile Type:"; k_lbl.custom_minimum_size = Vector2(160, 0); kind_row.add_child(k_lbl)
	var k_opt := OptionButton.new(); k_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for bk in ["GOTHIC_PILLAR", "BLAME_MONOLITH", "RUINED_ARCH", "ANIME_FLORA_PATCH"]:
		k_opt.add_item(bk)
	k_opt.item_selected.connect(func(idx: int): if combat: combat.selected_block_kind = k_opt.get_item_text(idx))
	kind_row.add_child(k_opt)

	_add_row(vb, combat, "build_rot_deg", 0.0, 270.0, 45.0)
	_build_zone_editor(vb)

# Place, move and resize camera zones. Outlines show while this tab is open.
func _build_zone_editor(vb: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "— CAMERA ZONES (inside FPP zone = first person) —"
	vb.add_child(title)
	_zone_label = Label.new()
	vb.add_child(_zone_label)
	_zone_buttons(vb, [["ADD SPHERE", func(): _add_zone(CameraZone.Kind.SPHERE)], ["ADD BOX", func(): _add_zone(CameraZone.Kind.BOX)], ["DELETE", func(): camera_zones.remove_current()]])
	_zone_buttons(vb, [["< PREV", func(): camera_zones.select_next(-1)], ["NEXT >", func(): camera_zones.select_next(1)], ["MOVE HERE", func(): _edit_zone(func(z): z.position = player.global_position)]])
	_zone_buttons(vb, [["FPP / TPP", func(): _edit_zone(func(z): z.view = 1 - z.view)], ["SPHERE / BOX", func(): _edit_zone(func(z): z.shape_kind = 1 - z.shape_kind)]])
	_zone_buttons(vb, [["X -", func(): _nudge_zone(Vector3(-1, 0, 0))], ["X +", func(): _nudge_zone(Vector3(1, 0, 0))], ["Z -", func(): _nudge_zone(Vector3(0, 0, -1))], ["Z +", func(): _nudge_zone(Vector3(0, 0, 1))]])
	_zone_buttons(vb, [["Y -", func(): _nudge_zone(Vector3(0, -1, 0))], ["Y +", func(): _nudge_zone(Vector3(0, 1, 0))], ["PRIORITY -", func(): _edit_zone(func(z): z.priority_rank -= 1)], ["PRIORITY +", func(): _edit_zone(func(z): z.priority_rank += 1)]])
	_zone_buttons(vb, [["WIDTH -", func(): _size_zone(Vector3(-1, 0, 0))], ["WIDTH +", func(): _size_zone(Vector3(1, 0, 0))], ["DEPTH -", func(): _size_zone(Vector3(0, 0, -1))], ["DEPTH +", func(): _size_zone(Vector3(0, 0, 1))]])
	_zone_buttons(vb, [["HEIGHT -", func(): _size_zone(Vector3(0, -1, 0))], ["HEIGHT +", func(): _size_zone(Vector3(0, 1, 0))], ["BLEND -", func(): _edit_zone(func(z): z.blend_time = maxf(0.0, z.blend_time - 0.05))], ["BLEND +", func(): _edit_zone(func(z): z.blend_time = minf(2.0, z.blend_time + 0.05))]])
	_sync_zone_label()

func _zone_buttons(vb: VBoxContainer, entries: Array) -> void:
	var row := HBoxContainer.new()
	vb.add_child(row)
	for entry in entries:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		var action: Callable = entry[1]
		b.pressed.connect(func():
			if camera_zones != null and player != null:
				action.call()
				_sync_zone_label()
		)
		row.add_child(b)

func _add_zone(kind: int) -> void:
	camera_zones.add_zone(kind, player.global_position,
		player.data_store.tuning_get("cam_zone_default_size", 8.0),
		player.data_store.tuning_get("cam_zone_default_blend", 0.22))

func _edit_zone(edit: Callable) -> void:
	var z = camera_zones.current()
	if z == null:
		return
	edit.call(z)
	camera_zones.changed()

func _nudge_zone(by: Vector3) -> void:
	_edit_zone(func(z): z.position += by)

# A sphere has one size (the radius), so every size button drives it.
func _size_zone(by: Vector3) -> void:
	_edit_zone(func(z):
		if z.shape_kind == CameraZone.Kind.SPHERE:
			z.extent = Vector3.ONE * maxf(1.0, z.extent.x + by.x + by.y + by.z)
		else:
			z.extent = (z.extent + by).max(Vector3.ONE))

func _sync_zone_label() -> void:
	if _zone_label == null or camera_zones == null:
		return
	var z = camera_zones.current()
	if z == null:
		_zone_label.text = "No zones in this region: third person everywhere."
		return
	_zone_label.text = "Zone %d/%d  %s %s  pri %d  blend %.2fs\nat (%.0f, %.0f, %.0f)  size (%.0f, %.0f, %.0f)" % [camera_zones.selected + 1, camera_zones.zones.size(),
		"FPP" if z.view == CameraZone.View.FPP else "TPP", "sphere" if z.shape_kind == CameraZone.Kind.SPHERE else "box",
		z.priority_rank, z.blend_time, z.position.x, z.position.y, z.position.z, z.extent.x, z.extent.y, z.extent.z]

func _reset_progression() -> void:
	if story_mgr != null and story_mgr.has_method("reset_progression_flags"):
		story_mgr.call("reset_progression_flags")
	if player != null and player.has_method("_refresh_shortcut_visuals"):
		player.call("_refresh_shortcut_visuals")
	_show_toast("PROGRESSION RESET — all 3 regions re-lockable")
	_refresh_story_ui()

# The tab row and the P5 blade call the same toggle, so the two can never
# disagree about whether a run is live. Starting one closes the panel.
func _toggle_boss_rush_from_tab() -> void:
	var started: bool = toggle_boss_rush()
	_sync_boss_rush_button()
	if started:
		_toggle_dev_panel()

func _sync_boss_rush_button() -> void:
	if boss_rush_button == null:
		return
	boss_rush_button.text = "[ ABORT RUSH ]" if boss_rush_active else "[ BOSS RUSH ]"

func _process(delta: float) -> void:
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("HUD logic", t0)

func _do_process(delta: float) -> void:
	feedback.tick(delta, combat != null and not in_menu() and not get_tree().paused and combat.result_state == "" and not perf_hud.bench_running)
	_mana_dry_flash = maxf(0.0, _mana_dry_flash - delta)
	if toast_timer > 0.0:
		toast_timer = maxf(0.0, toast_timer - delta)
		if toast_timer == 0.0:
			_show_toast("")
	_sync_result_overlay()
	if not player or not combat: return
	_sync_live_tuner()
	_tick_view_controls()
	if combat.aura_flash_frames > 0:
		_aura_flash_clear = true
		queue_redraw()
	elif _aura_flash_clear:
		_aura_flash_clear = false
		queue_redraw()
	var menu_open: bool = in_menu() or (fp_mod != null and bool(fp_mod.get("p5_pause_active")))
	if btn_menu:
		btn_menu.visible = not menu_open
		# Invisible, not hidden: on a phone this corner is the only way back out.
		btn_menu.modulate.a = touch.alpha("menu") if hud_chrome_visible() and fingers else 0.0
	if toast_label:
		toast_label.modulate.a = 1.0 if hud_chrome_visible() else 0.0
	_tick_lut_debounce(delta / maxf(0.05, Engine.time_scale), dev_panel != null and dev_panel.visible and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	_tick_radius_debounce(delta / maxf(0.05, Engine.time_scale), dev_panel != null and dev_panel.visible and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	_sync_pc_mouse_capture(menu_open)
	hush_callouts()
	_touch_shows("view", not (combat.is_left_dot_active or combat.left_dot_pinned))
	_touch_shows("gate", _gate_near)
	_touch_shows("tune", tuner_pill.visible)
	# The overlay used to re-shape every string and redraw the whole HUD on EVERY
	# rendered frame (165x/s). 10 Hz for text, instant redraw only while a short
	# impact flash or hurt vignette is on screen.
	telemetry_accum += delta
	if telemetry_accum >= 0.1:
		telemetry_accum = 0.0
		sync_touch()
		_refresh_telemetry()
		_sync_seinen_visibility()
		_sync_dash_quality()
		# V11: Tempo Ribbon glides at full frame rate toward the live tempo advantage.
		if combat.has_method("get_tempo_advantage"):
			var target: float = float(combat.get_tempo_advantage())
			_tempo_ribbon_display = lerp(_tempo_ribbon_display, target, clampf(delta / 0.08, 0.0, 1.0))

		if player and player.has_method("is_near_shortcut_gate"):
			var near_var: Variant = player.call("is_near_shortcut_gate")
			if near_var is Dictionary:
				_gate_near = bool((near_var as Dictionary).get("near", false))
				_gate_region = str((near_var as Dictionary).get("region", ""))
			else:
				_gate_near = bool(near_var)
				_gate_region = str(player.get("current_region_name") if player.get("current_region_name") != null else "")
		else:
			_gate_near = false
		queue_redraw()
	elif combat.impact_flash_timer > 0.0 or combat.hurt_vignette_timer > 0.0 or combat.impact_slash_timer > 0.0 or player.shortcut_banner_timer > 0.0 or player.thermal_status_timer > 0.0 or combat.pursuit_banner_timer > 0.0 or (combat and float(combat.perfect_dodge_banner_timer) > 0.0) or (combat.has_method("is_ink_cut_active") and combat.is_ink_cut_active()) or _has_telegraph_threat() or not hud_chrome_visible():
		queue_redraw()

func _refresh_telemetry() -> void:
	_tick_boss_rush()
	run.tick()
	var fps := Engine.get_frames_per_second()
	# Panel header readout: refreshed on the same 10 Hz throttle as the HUD text.
	var tier_txt := "-"
	if player and player.data_store:
		var tier_i: int = player.data_store.quality_tier_index()
		tier_txt = "%d %s" % [tier_i, player.data_store.tier_label(tier_i)]
	var paused_now: bool = get_tree() != null and get_tree().paused
	if panel_telemetry:
		panel_telemetry.text = "FPS %d · %.1f ms · TS %.2f · %s%s" % [
			fps, 1000.0 / maxf(1.0, float(fps)), Engine.time_scale, tier_txt,
			"  ·  PAUSED" if paused_now else ""]
	if pause_badge:
		pause_badge.visible = paused_now
	if god_button:
		god_button.set_pressed_no_signal(_sandbox_immortal())
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	var cpu_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var st_name: String = PlayerController.MoveState.keys()[player.state]
	var dash_name: String = PlayerController.DashStyle.keys()[player.dash_style]
	var seq_txt := " -> ".join(combat.current_swipe_chain) if not combat.current_swipe_chain.is_empty() else combat.active_infusion
	var b_tag := " | [BUILD: %s]" % combat.selected_block_kind if combat.build_mode_active else ""
	telemetry.text = "FPS: %d | Panel Hz: %d (OS Cap) | GPU: %.2f ms | CPU: %.2f ms%s\nProfile: %s | Dash: %s | State: %s | Weave: [%s] | Action: %s" % [
		fps, panel_hz_cached, gpu_ms, cpu_ms, b_tag, player.active_race_name, dash_name, st_name, seq_txt, combat.last_combat_action
	]

# =============================================================================
#  V6 Task 4: Dark Seinen Ink playable HUD
#  Pure data first (get_hud_snapshot), then one _draw() pass on the existing
#  10 Hz redraw throttle. No nodes, no shaders, no per-frame allocations.
# =============================================================================
const SEINEN_INK_BG: Color = Color(0.035, 0.035, 0.045, 0.95)
const SEINEN_INK_BORDER: Color = Color(0.93, 0.91, 0.86, 0.90)
const SEINEN_INK_CRIMSON: Color = Color(0.82, 0.09, 0.13)
const SEINEN_INK_GOLD: Color = Color(1.0, 0.82, 0.30)
const SEINEN_INK_BONE: Color = Color(0.96, 0.94, 0.88)
const SEINEN_INK_DIM: Color = Color(0.62, 0.60, 0.57, 0.95)
const SEINEN_SLANT: float = 9.0
const SEINEN_MENU_RESERVE: float = 176.0

# The one place the cinematic HUD's visibility rule lives, so the snapshot, the
# _draw() pass and the dev telemetry label can never disagree.
func _seinen_hud_active() -> bool:
	if not (player and combat):
		return false
	if not player.data_store or not player.data_store.tuning_bool("seinen_hud_enabled", true):
		return false
	if dev_panel and dev_panel.visible:
		return false
	if in_menu() or (fp_mod and bool(fp_mod.get("p5_pause_active"))):
		return false
	return true

func _sync_seinen_visibility() -> void:
	# The debug telemetry line is the only thing that would sit under the player
	# cluster, so it steps aside while the cinematic HUD is on. It must also hide
	# while the P5 pause menu is open.
	if build_label != null:
		build_label.visible = hud_chrome_visible() and OS.is_debug_build() and (not in_menu() or menu.page == menu.Page.MAIN)
	if telemetry:
		telemetry.visible = hud_chrome_visible() and not in_menu() and (not _seinen_hud_active()) and not (fp_mod != null and bool(fp_mod.get("p5_pause_active")))

# False in trailer mode: telemetry and touch controls stop drawing, but every
# hit zone stays live.
func hud_chrome_visible() -> bool:
	return not _tune_bool("trailer_minimal_hud", false)

func toggle_trailer_hud() -> void:
	if not (player and player.data_store):
		return
	player.data_store.tuning["trailer_minimal_hud"] = hud_chrome_visible()
	_rebuild_combat_feel()
	_sync_seinen_visibility()
	queue_redraw()

# V8 Task 4: which edge an off-screen rival sits behind. -1 = off-screen left /
# behind-left, +1 = right / behind-right, 0 = on screen, no rival or no camera.
# Read-only: it projects the same rival the boss cluster already names.
func compute_rival_offscreen_dir() -> int:
	if not (player and combat and player.camera):
		return 0
	# X2 item 5: while locked on in first person the lens keeps the rival central, so no side arrow.
	if player.is_locked_on and player.fpp_lens_active():
		return 0
	var rival: Node3D = combat.primary_rival()
	if rival == null or not is_instance_valid(rival):
		return 0
	var cam: Camera3D = player.camera
	var focus: Vector3 = rival.global_position + Vector3(0.0, 1.0, 0.0)
	if cam.is_position_behind(focus):
		# Behind the camera: fall back to the rival's side of the player.
		var rel: Vector3 = rival.global_position - player.global_position
		rel.y = 0.0
		if rel.length_squared() < 0.01:
			return 0
		return 1 if rel.dot(cam.global_transform.basis.x) >= 0.0 else -1
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return 0
	var screen_pos: Vector2 = cam.unproject_position(focus)
	var edge: float = 36.0
	if screen_pos.x < -edge:
		return -1
	if screen_pos.x > vp.x + edge:
		return 1
	return 0

func get_hud_snapshot() -> Dictionary:
	var snap: Dictionary = {
		"visible": _seinen_hud_active(),
		"player": {"hp_ratio": 0.0, "posture_ratio": 0.0, "combo": 0, "origin_id": "", "origin_title": "", "vanish_pursuits": 0, "pursuit_callout": "", "perfect_dodges": 0, "evade_callout": ""},
		"boss": {
			"name": "", "phase": 1, "archetype": "", "hp_ratio": 0.0,
			"posture_ratio": 0.0, "telegraph_kind": "NONE", "staggered": false, "present": false,
			"story_rival": false, "offscreen_dir": 0,
		},
		"world": {"region_title": "", "gate_status": "", "gate_dwell_ratio": 0.0},
		"victory": {
			"active": false, "region_title": "", "rank": "", "score": 0, "elapsed": 0.0,
			"damage_taken": 0.0, "parries": 0, "finishers": 0, "unlock_note": "",
			"best_rank": "", "vertical_slice_cleared": false,
			"origin_title": "", "story_rival": false, "story_rivals_defeated_count": 0,
		},
		"pvp": {
			"active": false, "room_code": "", "round_state": "IDLE", "local_wins": 0,
			"remote_wins": 0, "local_hp_ratio": 1.0, "remote_hp_ratio": 1.0,
			"remote_name": "", "local_rematch_ready": false, "remote_rematch_ready": false,
		},
		# V8 Task 2: gauntlet telemetry + the non-blocking thermal toast string.
		"boss_rush": {
			"active": false, "stage": 0, "total_stages": BOSS_RUSH_STAGES, "complete": false,
			"rank": "", "score": 0, "best_rank": "", "clears": 0,
		},
		"thermal_status": "",
	}
	# The persisted record is read live from world_story, so a run that is played
	# after boot still reports the best rank it just wrote to disk.
	var br_mastery: Dictionary = {}
	if story_mgr != null and story_mgr.has_method("get_boss_rush_mastery"):
		var raw_br = story_mgr.call("get_boss_rush_mastery")
		if typeof(raw_br) == TYPE_DICTIONARY:
			br_mastery = raw_br
	snap["boss_rush"] = {
		"active": boss_rush_active,
		"stage": boss_rush_stage,
		"total_stages": BOSS_RUSH_STAGES,
		"complete": boss_rush_complete,
		"rank": boss_rush_rank,
		"score": boss_rush_score,
		"best_rank": str(br_mastery.get("best_rank", "")),
		"clears": int(br_mastery.get("clears", 0)),
	}
	# V7 Task 2: PvP telemetry is owned by the module's RefCounted state.
	var raw_pvp = fp_mod.get("match_state") if fp_mod != null else null
	if raw_pvp != null and raw_pvp.has_method("to_hud_dict"):
		var pvp_dict = raw_pvp.call("to_hud_dict")
		if typeof(pvp_dict) == TYPE_DICTIONARY:
			snap["pvp"] = pvp_dict
	if not (player and combat):
		return snap
	var evade_callout: String = ""
	if combat and float(combat.perfect_dodge_banner_timer) > 0.0:
		evade_callout = "SHADOW STEP!!"
	snap["player"] = {
		"hp_ratio": clampf(player.hp / maxf(1.0, player.max_hp), 0.0, 1.0),
		"posture_ratio": player.guard_ratio(),
		"combo": combat.combo_hits,
		"origin_id": str(story_mgr.active_origin_id) if story_mgr != null else "",
		"origin_title": str(story_mgr.call("active_origin_title")) if (story_mgr != null and story_mgr.has_method("active_origin_title")) else "",
		"vanish_pursuits": int(combat.duel_vanish_pursuits),
		"pursuit_callout": "Z-CHASE!!" if float(combat.pursuit_banner_timer) > 0.0 else "",
		"perfect_dodges": int(combat.duel_perfect_dodges) if combat != null else 0,
		"evade_callout": evade_callout,
	}
	snap["thermal_status"] = str(player.thermal_status) if float(player.thermal_status_timer) > 0.0 else ""
	var rival: Node3D = combat.primary_rival()
	snap["boss"] = {
		"name": combat.boss_display_name() if rival != null else "NO RIVAL",
		"phase": combat.current_boss_phase(),
		"archetype": combat.current_region_archetype(),
		"hp_ratio": combat.boss_hp_ratio(),
		"posture_ratio": combat.boss_posture_ratio(),
		"telegraph_kind": combat.current_telegraph_kind(),
		"staggered": combat.is_boss_staggered(),
		"present": rival != null,
		"story_rival": combat.is_story_rival_duel() if combat.has_method("is_story_rival_duel") else false,
		"offscreen_dir": compute_rival_offscreen_dir(),
	}
	var ri: int = clampi(int(region_idx), 0, REGION_NAMES.size() - 1)
	var titles: Array = player.SHORTCUT_REGION_BANNERS
	var title: String = str(titles[clampi(ri, 0, titles.size() - 1)]) if not titles.is_empty() else str(REGION_NAMES[ri]).replace("_", " ")
	snap["world"] = {
		"region_title": title,
		"gate_status": player.shortcut_status,
		"gate_dwell_ratio": player.shortcut_dwell_ratio(),
	}
	# V6 Task 6: the victory card reads the same cached summary the KO wrote.
	var summary: Dictionary = {}
	if typeof(combat.last_victory_summary) == TYPE_DICTIONARY:
		summary = combat.last_victory_summary
	var cleared_region: int = clampi(int(summary.get("region", region_idx)), 0, REGION_NAMES.size() - 1)
	var mastery: Dictionary = {}
	if story_mgr != null and story_mgr.has_method("get_region_mastery"):
		var raw_mastery = story_mgr.call("get_region_mastery", cleared_region)
		if typeof(raw_mastery) == TYPE_DICTIONARY:
			mastery = raw_mastery
	var cleared_title: String = str(titles[clampi(cleared_region, 0, titles.size() - 1)]) if not titles.is_empty() else ""
	snap["victory"] = {
		"active": combat.result_state == "VICTORY" and not player.ko_holds() and not summary.is_empty() and not teaching() and not run.on,
		"region_title": cleared_title,
		"rank": str(summary.get("rank", "")),
		"score": int(summary.get("score", 0)),
		"elapsed": float(summary.get("elapsed", 0.0)),
		"damage_taken": float(summary.get("damage_taken", 0.0)),
		"parries": int(summary.get("parries", 0)),
		"finishers": int(summary.get("finishers", 0)),
		"unlock_note": str(summary.get("unlock_note", "")),
		"best_rank": str(mastery.get("best_rank", summary.get("best_rank", ""))),
		"vertical_slice_cleared": bool(story_mgr.call("is_vertical_slice_cleared")) if (story_mgr != null and story_mgr.has_method("is_vertical_slice_cleared")) else false,
		"origin_title": str(summary.get("origin_title", "")),
		"story_rival": bool(summary.get("story_rival", false)),
		"story_rivals_defeated_count": int(summary.get("story_rivals_defeated", 0)),
	}
	return snap

# A slanted ink quad: the shared silhouette for every bar and badge.
# A slanted ink quad: the shared silhouette for every bar and badge. The box is
# `box_size`, never `size` — Control already owns `size`, and 4.7.2 flags the
# shadowed parameter (SHADOWED_VARIABLE_BASE_CLASS).
func _ink_quad(pos: Vector2, box_size: Vector2, slant: float) -> PackedVector2Array:
	var s: float = minf(slant, box_size.x * 0.35)
	return PackedVector2Array([
		pos + Vector2(s, 0.0),
		pos + Vector2(box_size.x, 0.0),
		pos + Vector2(box_size.x - s, box_size.y),
		pos + Vector2(0.0, box_size.y),
	])

func _draw_ink_bar(pos: Vector2, bar_size: Vector2, ratio: float, fill: Color, border: Color) -> void:
	_hb.draw_colored_polygon(_ink_quad(pos, bar_size, SEINEN_SLANT), border)
	var inner := Vector2(maxf(0.0, bar_size.x - 2.0), maxf(0.0, bar_size.y - 2.0))
	_hb.draw_colored_polygon(_ink_quad(pos + Vector2(1.0, 1.0), inner, SEINEN_SLANT), SEINEN_INK_BG)
	var fw: float = inner.x * clampf(ratio, 0.0, 1.0)
	if fw > 2.0:
		_hb.draw_colored_polygon(_ink_quad(pos + Vector2(2.0, 2.0), Vector2(fw, maxf(2.0, inner.y - 2.0)), SEINEN_SLANT * 0.7), fill)

func _draw_ink_panel(pos: Vector2, panel_size: Vector2, border: Color) -> void:
	_hb.draw_colored_polygon(_ink_quad(pos, panel_size, SEINEN_SLANT * 1.4), border)
	_hb.draw_colored_polygon(_ink_quad(pos + Vector2(2.0, 2.0), Vector2(maxf(0.0, panel_size.x - 4.0), maxf(0.0, panel_size.y - 4.0)), SEINEN_SLANT), SEINEN_INK_BG)

# The top-left cluster is one vertical stack: every visible element takes the next
# free slot, so no two can ever collide whatever combination is live.
func compute_left_hud_layout(vp: Vector2, flags: Dictionary) -> Dictionary:
	var margin: float = 22.0
	var pw: float = minf(300.0, vp.x * 0.24)
	var out: Dictionary = {
		"hp": Rect2(margin, 22.0, pw, 18.0),
		"guard": Rect2(margin, 45.0, pw * 0.82, 10.0),
		"aura": Rect2(margin, 60.0, 120.0, 4.0),
	}
	var y: float = 70.0
	var optional: Array = [
		["combo", 84.0, 26.0],
		["origin", minf(252.0, vp.x * 0.34), 18.0],
		["gauntlet", minf(196.0, vp.x * 0.30), 26.0],
		["evade", 144.0, 22.0],
		["chase", minf(150.0, vp.x * 0.24), 24.0],
		["style", 110.0, 21.0],
		["rival", minf(300.0, vp.x * 0.36), 20.0],
	]
	for row in optional:
		if bool(flags.get(row[0], false)):
			out[row[0]] = Rect2(margin, y, float(row[1]), float(row[2]))
			y += float(row[2]) + 5.0
	return out

# --- Block 3: screen-edge threat markers --------------------------------------
const THREAT_VIEW_HALF_ANGLE: float = PI * 0.25
const THREAT_BEHIND_ANGLE: float = PI * 0.75
const THREAT_NEAR_M: float = 3.0
const THREAT_FAR_M: float = 25.0
const THREAT_BOTTOM_CLEARANCE: float = 190.0

# `local` is the enemy offset in camera space (-Z forward, +X right). Returns ""
# inside the forward cone, otherwise the screen edge: "right", "left" or "behind".
static func classify_threat_sector(local: Vector3) -> String:
	var bearing: float = atan2(local.x, -local.z)
	if absf(bearing) <= THREAT_VIEW_HALF_ANGLE:
		return ""
	if absf(bearing) >= THREAT_BEHIND_ANGLE:
		return "behind"
	return "right" if local.x > 0.0 else "left"

func compute_threat_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player == null or combat == null or player.camera == null or combat.result_state != "":
		return out
	# Yaw only: camera pitch must not push a side threat into the behind sector.
	var to_camera: Basis = Basis(Vector3.UP, player.camera.global_rotation.y).inverse()
	for enemy in combat.get_active_enemies():
		var offset: Vector3 = (enemy as Node3D).global_position - player.global_position
		var local: Vector3 = to_camera * offset
		var sector: String = classify_threat_sector(local)
		if sector.is_empty():
			continue
		var closeness: float = 1.0 - clampf((offset.length() - THREAT_NEAR_M) / (THREAT_FAR_M - THREAT_NEAR_M), 0.0, 1.0)
		var flat: Vector2 = Vector2(local.x, local.z).normalized()
		out.append({
			"sector": sector,
			"dir": flat,
			"alpha": lerpf(0.3, 0.95, closeness),
			"telegraph": int(combat.target_stats[enemy]["ai_state"]) == combat.AIState.TELEGRAPH,
		})
	return out

func _has_telegraph_threat() -> bool:
	for marker in compute_threat_markers():
		if bool(marker["telegraph"]):
			return true
	return false

func _draw_threat_markers(vp: Vector2) -> void:
	for marker in compute_threat_markers():
		var sector: String = marker["sector"]
		var dir: Vector2 = marker["dir"]
		var alpha: float = marker["alpha"]
		var grow: float = 1.0
		if bool(marker["telegraph"]):
			var beat: float = pow(absf(sin(Time.get_ticks_msec() / 90.0)), 3.0)
			alpha = lerpf(0.55, 1.0, beat)
			grow = 1.0 + 0.45 * beat
		var outward := Vector2.DOWN
		var tip := Vector2(vp.x * 0.5 + dir.x * vp.x * 0.35, vp.y - 6.0)
		if sector != "behind":
			outward = Vector2.RIGHT if sector == "right" else Vector2.LEFT
			tip = Vector2(vp.x - 6.0 if sector == "right" else 6.0, vp.y * 0.5 + dir.y * vp.y * 0.22)
		elif hud_chrome_visible():
			# Step aside from the ART button and mana bar at bottom centre.
			var off: float = tip.x - vp.x * 0.5
			tip.x = vp.x * 0.5 + (1.0 if off >= 0.0 else -1.0) * maxf(absf(off), THREAT_BOTTOM_CLEARANCE)
		var side: Vector2 = outward.orthogonal()
		var depth: float = 26.0 * grow
		var half: float = 34.0 * grow
		var chevron := PackedVector2Array([
			tip,
			tip - outward * depth + side * half,
			tip - outward * depth * 0.45,
			tip - outward * depth - side * half,
		])
		_hb.draw_colored_polygon(chevron, Color(0.86, 0.04, 0.09, alpha))
		chevron.append(tip)
		_hb.draw_polyline(chevron, Color(1.0, 0.45, 0.4, alpha), 1.5, true)

func _draw_ink_cut_guide(vp: Vector2, ic: Dictionary) -> void:
	# --- V11: Ink Cut overlay (zero new CanvasLayers, zero new shaders) --------	# Reads the live cut state from combat via has_method() and paints the crimson
	# guide line, directional arrowheads, the bone-white perpendicular cross-tick,
	# the player's live stroke and any pop-up pill.
	var ink_crimson: Color = Color(0.85, 0.10, 0.16, 0.92)
	var ink_bone: Color = Color(0.96, 0.94, 0.88, 0.95)
	if ic is Dictionary and bool(ic.get("active", false)):
		# Phase A: four thin crimson edge strips (alpha-only border quads) frame the
		# cut zone without painting a full-screen quad.
		if bool(ic.get("phase_a", false)):
			var edge_w: float = maxf(3.0, vp.x * 0.006)
			_hb.draw_rect(Rect2(Vector2.ZERO, Vector2(edge_w, vp.y)), ink_crimson)
			_hb.draw_rect(Rect2(Vector2(vp.x - edge_w, 0.0), Vector2(edge_w, vp.y)), ink_crimson)
			_hb.draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(vp.x, edge_w)), ink_crimson)
			_hb.draw_rect(Rect2(Vector2(0.0, vp.y - edge_w), Vector2(vp.x, edge_w)), ink_crimson)
		var guide_visible_ms: float = float(ic.get("guide_visible_ms", 0.0))
		var fade: float = clampf(guide_visible_ms / 100.0, 0.0, 1.0)
		if fade > 0.0:
			var guide_origin: Vector2 = Vector2(float(ic.get("guide_origin_x", 0.0)), float(ic.get("guide_origin_y", 0.0)))
			var guide_length_px: float = float(ic.get("guide_length_px", 0.0))
			var guide_angle_rad: float = float(ic.get("guide_angle_rad", 0.0))
			var ax: float = cos(guide_angle_rad)
			var ay: float = sin(guide_angle_rad)
			var g_start: Vector2 = guide_origin - Vector2(ax, ay) * guide_length_px * 0.5
			var g_end: Vector2 = guide_origin + Vector2(ax, ay) * guide_length_px * 0.5
			var guide_col: Color = Color(ink_crimson.r, ink_crimson.g, ink_crimson.b, ink_crimson.a * fade)
			# Directional arrowheads at BOTH ends so "ALONG = CUT" is unmistakable.
			var arrow_len: float = maxf(8.0, guide_length_px * 0.10)
			var arrow_w: float = maxf(4.0, guide_length_px * 0.05)
			if guide_length_px > 12.0:
				var along := Vector2(ax, ay)
				var side := Vector2(-ay, ax) * arrow_w
				_hb.draw_line(g_start, g_end, guide_col, 4.0, true)
				_hb.draw_colored_polygon(PackedVector2Array([g_start - along * arrow_len, g_start + side, g_start - side]), guide_col)
				_hb.draw_colored_polygon(PackedVector2Array([g_end + along * arrow_len, g_end + side, g_end - side]), guide_col)
			# Crisp bone-white perpendicular cross-tick at the midpoint: "ACROSS = DEFLECT".
			var mid_pt: Vector2 = guide_origin
			var nx: float = -ay
			var ny: float = ax
			var tick_half: float = maxf(10.0, guide_length_px * 0.06)
			_hb.draw_line(mid_pt - Vector2(nx, ny) * tick_half, mid_pt + Vector2(nx, ny) * tick_half, ink_bone, 2.0)
			# Compact remaining-window bar under the guide.
			var bar_w: float = minf(120.0, vp.x * 0.18)
			var bar_h: float = 6.0
			var bar_x: float = clampf(guide_origin.x - bar_w * 0.5, 12.0, vp.x - bar_w - 12.0)
			var bar_y: float = clampf(guide_origin.y + guide_length_px * 0.5 + 14.0, 40.0, vp.y - bar_h - 12.0)
			_hb.draw_rect(Rect2(Vector2(bar_x, bar_y), Vector2(bar_w, bar_h)), Color(0.10, 0.10, 0.12, 0.9))
			_hb.draw_rect(Rect2(Vector2(bar_x, bar_y), Vector2(bar_w * fade, bar_h)), ink_crimson)
		# Live player stroke: crimson outer + bone-white core.
		if _ink_cut_pts.size() >= 2:
			_hb.draw_polyline(_ink_cut_pts, ink_crimson, 4.0)
			_hb.draw_polyline(_ink_cut_pts, ink_bone, 1.5)

func _draw_seinen_hud(snap: Dictionary) -> void:
	drawn_hud_layers["health_bars"] = true
	var vp := get_viewport_rect().size
	var margin: float = 22.0
	var font := ThemeDB.fallback_font
	# V11: current Ink Cut state, read locally in the HUD so the overlay is
	# completely independent of the _input capture state.
	var ic: Dictionary = {}
	if combat != null and combat.has_method("get_ink_cut_state"):
		var st: Variant = combat.get_ink_cut_state()
		if st is Dictionary:
			ic = st
	var player_max_x: float = maxf(margin, vp.x - SEINEN_MENU_RESERVE)
	# F1.5: Player HUD = HP, posture, mana and combo. Everything that reads as
	# telemetry is Dev HUD only.
	var dev: bool = _tune_bool("hud_dev", false)

	# --- Player cluster (top-left): VITAL, GUARD, combo badge ----------------
	# Narrow enough that the top-left cluster can never reach the centred boss
	# cluster on a phone-width viewport.
	var pstat: Dictionary = snap["player"]
	var br: Dictionary = snap["boss_rush"]
	var combo: int = int(pstat["combo"])
	var origin_title: String = str(pstat["origin_title"])
	var style: Dictionary = {}
	if combat != null and combat.has_method("get_duel_style_grade"):
		var sg: Variant = combat.get_duel_style_grade()
		if sg is Dictionary and int(sg.get("score", 0)) > 0:
			style = sg
	var slots: Dictionary = compute_left_hud_layout(vp, {
		"combo": combo > 1,
		"origin": dev and not origin_title.is_empty(),
		"gauntlet": dev and bool(br["active"]),
		"evade": dev and not str(pstat.get("evade_callout", "")).is_empty(),
		"chase": dev and not str(pstat.get("pursuit_callout", "")).is_empty(),
		"style": dev and not style.is_empty(),
		"rival": dev and combat != null,
	})
	var hp_slot: Rect2 = slots["hp"]
	var guard_slot: Rect2 = slots["guard"]
	_draw_ink_bar(hp_slot.position, hp_slot.size, float(pstat["hp_ratio"]), SEINEN_INK_CRIMSON, SEINEN_INK_BORDER)
	_hb.draw_string(font, hp_slot.position + Vector2(10.0, 13.0), "VITAL %d%%" % int(round(float(pstat["hp_ratio"]) * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, SEINEN_INK_BONE)
	_draw_ink_bar(guard_slot.position, guard_slot.size, float(pstat["posture_ratio"]), SEINEN_INK_GOLD, Color(SEINEN_INK_BORDER.r, SEINEN_INK_BORDER.g, SEINEN_INK_BORDER.b, 0.55))
	_hb.draw_string(font, Vector2(guard_slot.end.x + 8.0, guard_slot.end.y), "GUARD", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, SEINEN_INK_DIM)
	if slots.has("combo"):
		var c_slot: Rect2 = slots["combo"]
		_draw_ink_panel(c_slot.position, c_slot.size, SEINEN_INK_GOLD)
		_hb.draw_string(font, c_slot.position + Vector2(0.0, 18.0), "%d HIT" % combo, HORIZONTAL_ALIGNMENT_CENTER, c_slot.size.x, 14, SEINEN_INK_GOLD)
	# --- Active origin tag (bone ink) ---
	if slots.has("origin"):
		var o_slot: Rect2 = slots["origin"]
		_draw_ink_panel(o_slot.position, o_slot.size, SEINEN_INK_BORDER)
		_hb.draw_string(font, o_slot.position + Vector2(13.0, 13.0), "ORIGIN · %s" % origin_title, HORIZONTAL_ALIGNMENT_LEFT, o_slot.size.x - 24.0, 9, SEINEN_INK_BONE)
	# --- V8 Task 2: gauntlet badge (stage X of 3) --
	if slots.has("gauntlet"):
		var g_slot: Rect2 = slots["gauntlet"]
		_draw_ink_panel(g_slot.position, g_slot.size, SEINEN_INK_CRIMSON)
		_hb.draw_string(font, g_slot.position + Vector2(0.0, 18.0), "[ GAUNTLET %d/%d ]" % [int(br["stage"]) + 1, int(br["total_stages"])], HORIZONTAL_ALIGNMENT_CENTER, g_slot.size.x, 14, SEINEN_INK_BONE)
	# --- V8 Task 3: SHADOW STEP callout pill --
	if slots.has("evade"):
		var es_slot: Rect2 = slots["evade"]
		_draw_ink_panel(es_slot.position, es_slot.size, SEINEN_INK_GOLD)
		_hb.draw_string(font, es_slot.position + Vector2(0.0, 15.0), "[ SHADOW STEP ]", HORIZONTAL_ALIGNMENT_CENTER, es_slot.size.x, 11, SEINEN_INK_BONE)
	# --- V8 Task 4: [ Z-CHASE ] ink pill ----
	if slots.has("chase"):
		var zc_slot: Rect2 = slots["chase"]
		_draw_ink_panel(zc_slot.position, zc_slot.size, SEINEN_INK_CRIMSON)
		_hb.draw_string(font, zc_slot.position + Vector2(0.0, 17.0), "[ Z-CHASE ]", HORIZONTAL_ALIGNMENT_CENTER, zc_slot.size.x, 13, SEINEN_INK_GOLD)

	# --- Boss cluster (top-centre, always left of [ MENU ]) ------------------
	var bstat: Dictionary = snap["boss"]
	var bw: float = minf(440.0, vp.x * 0.42)
	var bx: float = clampf(vp.x * 0.5 - bw * 0.5, margin, maxf(margin, player_max_x - bw))
	var by: float = 16.0
	var callout_y: float = by + 66.0
	var pvp: Dictionary = snap["pvp"]
	var pvp_on: bool = bool(pvp["active"])
	if pvp_on:
		# --- V7 Task 2: PvP Duel Bar (opponent, room, round score, HP) -------
		var code_w: float = 104.0
		_hb.draw_string(font, Vector2(bx, by + 9.0), "PVP DUEL — %s" % str(pvp["remote_name"]), HORIZONTAL_ALIGNMENT_LEFT, bw - code_w - 8.0, 11, SEINEN_INK_GOLD)
		_draw_ink_panel(Vector2(bx + bw - code_w, by - 3.0), Vector2(code_w, 16.0), SEINEN_INK_BORDER)
		_hb.draw_string(font, Vector2(bx + bw - code_w, by + 9.0), "ROOM %s" % str(pvp["room_code"]), HORIZONTAL_ALIGNMENT_CENTER, code_w, 9, SEINEN_INK_BONE)
		_draw_ink_bar(Vector2(bx, by + 18.0), Vector2(bw, 16.0), float(pvp["remote_hp_ratio"]), SEINEN_INK_CRIMSON, SEINEN_INK_CRIMSON)
		_hb.draw_string(font, Vector2(bx + 8.0, by + 29.0), "REMOTE VITAL %d%%" % int(round(float(pvp["remote_hp_ratio"]) * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, bw - 16.0, 9, SEINEN_INK_BONE)
		_draw_ink_bar(Vector2(bx, by + 36.0), Vector2(bw * 0.82, 8.0), float(pvp["local_hp_ratio"]), SEINEN_INK_GOLD, Color(SEINEN_INK_BORDER.r, SEINEN_INK_BORDER.g, SEINEN_INK_BORDER.b, 0.55))
		_hb.draw_string(font, Vector2(bx, by + 60.0), "LOCAL %d — %d REMOTE" % [int(pvp["local_wins"]), int(pvp["remote_wins"])], HORIZONTAL_ALIGNMENT_LEFT, bw, 12, SEINEN_INK_BONE)
		callout_y = by + 70.0
	else:
		if dev:
			_hb.draw_string(font, Vector2(bx, by + 9.0), str(snap["world"]["region_title"]), HORIZONTAL_ALIGNMENT_LEFT, bw, 10, SEINEN_INK_GOLD)
		callout_y = by + 66.0
		if bool(bstat["present"]):
			var phase: int = int(bstat["phase"])
			var accent: Color = SEINEN_INK_CRIMSON if phase >= 2 else SEINEN_INK_BORDER
			_hb.draw_string(font, Vector2(bx, by + 26.0), str(bstat["name"]), HORIZONTAL_ALIGNMENT_LEFT, bw * 0.62, 14, SEINEN_INK_BONE)
			if bool(bstat["story_rival"]):
				# Authored story-choice rival: crimson ink on gold so it never reads as
				# a generic regional guardian.
				var sr_w: float = 132.0
				_draw_ink_panel(Vector2(bx + bw - sr_w, by + 13.0), Vector2(sr_w, 16.0), SEINEN_INK_GOLD)
				_hb.draw_string(font, Vector2(bx + bw - sr_w, by + 25.0), "[ STORY RIVAL ]", HORIZONTAL_ALIGNMENT_CENTER, sr_w, 10, SEINEN_INK_CRIMSON)
			elif dev:
				_hb.draw_string(font, Vector2(bx, by + 26.0), "[ %s ]" % str(bstat["archetype"]), HORIZONTAL_ALIGNMENT_RIGHT, bw, 10, SEINEN_INK_DIM)
			_draw_ink_bar(Vector2(bx, by + 32.0), Vector2(bw, 18.0), float(bstat["hp_ratio"]), SEINEN_INK_CRIMSON.lerp(SEINEN_INK_GOLD, 0.3), accent)
			_draw_ink_bar(Vector2(bx, by + 54.0), Vector2(bw, 8.0), float(bstat["posture_ratio"]), SEINEN_INK_GOLD, Color(accent.r, accent.g, accent.b, 0.55))
			if phase >= 2:
				_draw_ink_panel(Vector2(bx, by + 66.0), Vector2(210.0, 18.0), SEINEN_INK_CRIMSON)
				_hb.draw_string(font, Vector2(bx, by + 79.0), "PHASE II — AWAKENED", HORIZONTAL_ALIGNMENT_CENTER, 210.0, 10, SEINEN_INK_BONE)
				callout_y = by + 90.0

	# --- Combat callout pill (centred below the boss bar) --------------------
	var label: String = ""
	var label_border: Color = SEINEN_INK_BONE
	var label_col: Color = SEINEN_INK_BONE
	if pvp_on:
		var pvp_round: String = str(pvp["round_state"])
		if pvp_round == "KO":
			label = "WAITING FOR OPPONENT..." if bool(pvp["local_rematch_ready"]) else "ROUND OVER — TAP REMATCH"
			label_border = SEINEN_INK_GOLD
			label_col = SEINEN_INK_GOLD
		elif pvp_round == "REMATCH_READY":
			label = "WAITING FOR OPPONENT..."
			label_border = SEINEN_INK_BORDER
			label_col = SEINEN_INK_BONE
	else:
		var tk: String = str(bstat["telegraph_kind"])
		if bool(bstat["staggered"]):
			label = "STAGGERED — STRIKE FOR FINISHER!"
			label_border = SEINEN_INK_GOLD
			label_col = SEINEN_INK_GOLD
		elif tk == "UNBLOCKABLE":
			label = "UNBLOCKABLE — DODGE!"
			label_border = SEINEN_INK_CRIMSON
			label_col = Color(1.0, 0.86, 0.82)
		elif tk == "GRAB":
			label = "GRAB — DODGE OR PARRY!"
			label_border = SEINEN_INK_CRIMSON
			label_col = Color(1.0, 0.86, 0.82)
		elif tk == "PARRIABLE":
			label = "PARRIABLE"
			label_border = SEINEN_INK_BONE
			label_col = SEINEN_INK_GOLD
	if dev and not label.is_empty():
		var cw: float = minf(360.0, vp.x * 0.52)
		var cx: float = clampf(vp.x * 0.5 - cw * 0.5, margin, maxf(margin, player_max_x - cw))
		_draw_ink_panel(Vector2(cx, callout_y), Vector2(cw, 26.0), label_border)
		_hb.draw_string(font, Vector2(cx, callout_y + 18.0), label, HORIZONTAL_ALIGNMENT_CENTER, cw, 13, label_col)

	var ink_crimson: Color = Color(0.85, 0.10, 0.16, 0.92)
	var ink_bone: Color = Color(0.96, 0.94, 0.88, 0.95)
	var ink_gold: Color = Color(1.0, 0.82, 0.30, 0.95)
	_draw_ink_cut_guide(vp, ic)
	# Pop-up pill for the last result timer.
	var popup_timer: float = float(ic.get("last_popup_timer", 0.0)) if ic is Dictionary else 0.0
	if popup_timer > 0.0 and ic is Dictionary:
		var grade: String = str(ic.get("grade", "")) if ic.get("grade") != null else ""
		var callout: String = "DEFLECT!!" if bool(ic.get("deflected", false)) else ("INK CUT  ·  " + grade)
		var callout_col: Color = ink_gold if bool(ic.get("deflected", false)) else ink_crimson
		var font_size := 16
		var tw: float = font.get_string_size(callout, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pill_w: float = tw + 28.0
		var pill_h: float = font_size + 16.0
		var pill_x: float = clampf(vp.x * 0.5 - pill_w * 0.5, 12.0, vp.x - pill_w - 12.0)
		var pill_y: float = vp.y * 0.24
		_draw_ink_panel(Vector2(pill_x, pill_y), Vector2(pill_w, pill_h), callout_col)
		_hb.draw_string(font, Vector2(pill_x + 14.0, pill_y + 13.0), callout, HORIZONTAL_ALIGNMENT_LEFT, pill_w - 20.0, font_size, ink_bone)

	# --- V11: 3px Tempo Ribbon + Style Rank badge + Boss Phase II sync ---------
	var ribbon_col: Color = SEINEN_INK_CRIMSON.lerp(SEINEN_INK_GOLD, clampf(_tempo_ribbon_display, 0.0, 1.0))
	var ribbon_w: float = maxf(3.0, vp.x * 0.004)
	var ribbon_alpha: float = 0.50 + 0.40 * clampf(_tempo_ribbon_display, 0.0, 1.0)
	# Tapered ink stroke in the player's own slot and above the boss cluster.
	if _tempo_ribbon_display > 0.01:
		var aura_slot: Rect2 = slots["aura"]
		_hb.draw_rect(Rect2(aura_slot.position, Vector2(aura_slot.size.x, ribbon_w)), Color(ribbon_col, ribbon_alpha))
		var boss_ribbon_x: float = clampf(vp.x * 0.5 - 60.0, margin, maxf(margin, player_max_x - 120.0))
		_hb.draw_rect(Rect2(Vector2(boss_ribbon_x, 8.0), Vector2(120.0, ribbon_w)), Color(ribbon_col, ribbon_alpha))
	# Style rank badge, when the duel reports a score.
	if slots.has("style"):
		var st_slot: Rect2 = slots["style"]
		var badge_col: Color = style.get("color", SEINEN_INK_GOLD) if style.get("color") is Color else SEINEN_INK_GOLD
		var badge_txt: String = "%s · %d" % [str(style.get("rank", "")), int(style.get("score", 0))]
		_draw_ink_panel(st_slot.position, st_slot.size, badge_col)
		_hb.draw_string(font, st_slot.position + Vector2(13.0, 14.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, st_slot.size.x - 12.0, 11, ink_bone)
	# Sync the crimson PHASE II badge to the duel's rival phase, not just the snap.
	if combat != null and combat.has_method("get_rival_phase"):
		var rp := int(combat.get_rival_phase())
		if rp >= 2 and bool(bstat["present"]):
			if bstat["phase"] is int and int(bstat["phase"]) < 2:
				bstat["phase"] = 2

	# --- Wave 3: Rival telemetry (GUARD / CHAIN / THREAT TIER) --------------
	# Read-only, all via has_method() so this HUD stays usable standalone and
	# when merged into a build that lacks some of the newer combat accessors.
	# Folded into the top-left cluster so it never collides with the centred
	# boss bar or the [ MENU ] button.
	if dev and combat != null:
		var rival_tier: int = 1
		if combat.has_method("get_rival_ai_threat_tier"):
			rival_tier = maxi(1, int(combat.call("get_rival_ai_threat_tier")))
		var rival_tier_label: String = "I" if rival_tier == 1 else ("II" if rival_tier == 2 else "III")
		var rival_col: Color = SEINEN_INK_BONE if rival_tier == 1 else (SEINEN_INK_GOLD if rival_tier == 2 else SEINEN_INK_CRIMSON)
		var rt_slot: Rect2 = slots["rival"]
		var rt_parts: Array[String] = []
		if combat.has_method("is_rival_guarding") and bool(combat.call("is_rival_guarding")):
			rt_parts.append("[ GUARD ]")
		if combat.has_method("get_rival_combo_step"):
			var chain_step: int = maxi(0, int(combat.call("get_rival_combo_step")))
			if chain_step >= 2:
				rt_parts.append("CHAIN x%d" % chain_step)
		rt_parts.append("TIER %s" % rival_tier_label)
		if not rt_parts.is_empty():
			var rt_txt: String = "  ".join(rt_parts)
			_draw_ink_panel(rt_slot.position, rt_slot.size, rival_col)
			_hb.draw_string(font, rt_slot.position + Vector2(13.0, 14.0), rt_txt, HORIZONTAL_ALIGNMENT_LEFT, rt_slot.size.x - 24.0, 10, rival_col)

	# --- Wave 3: world-space mana arc off the hero's shoulder ---------------
	# A compact 3-segment curved arc that tracks live 20/50/100 mana, drawn in
	# screen space from the active camera. Zero CanvasLayers, zero per-frame
	# allocations: the segments and their fill are plain primitives.
	_draw_mana_arc(snap)
	_draw_threat_markers(vp)

	# --- Shortcut dwell bar, above the bottom touch zone --------------------
	var dwell: float = float(snap["world"]["gate_dwell_ratio"])
	if dwell > 0.0:
		var gw: float = minf(320.0, vp.x * 0.5)
		var gx: float = clampf(vp.x * 0.5 - gw * 0.5, margin, maxf(margin, player_max_x - gw))
		var gy: float = touch.default_centre("gate").y - touch.base_size("gate").y * 0.5 - 22.0 # above the ENTER GATE button
		_hb.draw_string(font, Vector2(gx, gy - 7.0), "TRAVELING...", HORIZONTAL_ALIGNMENT_CENTER, gw, 11, SEINEN_INK_GOLD)
		_draw_ink_bar(Vector2(gx, gy), Vector2(gw, 12.0), dwell, SEINEN_INK_GOLD, SEINEN_INK_BORDER)

	# --- Victory rank stamp (sits clear of the RETRY card and the boss cluster) --
	var vic: Dictionary = snap["victory"]
	if bool(vic["active"]) and not _victory_title_phase():
		var card_w: float = minf(430.0, vp.x - margin * 2.0)
		var story_rival: bool = bool(vic["story_rival"])
		var card_h: float = 196.0 if story_rival else 176.0
		# V8 Task 2: the GAUNTLET COMPLETE stamp rides this same card, so the card
		# grows by one row instead of overlapping the grade or the RETRY overlay.
		var gauntlet_done: bool = bool(br["complete"])
		if gauntlet_done:
			card_h += 22.0
		var card_y: float = vp.y * 0.5 + RANK_CARD_BOTTOM - card_h
		var card_x: float = clampf(vp.x * 0.5 - card_w * 0.5, margin, maxf(margin, vp.x - margin - card_w))
		var stamp: String = str(vic["rank"])
		var stamp_col: Color = SEINEN_INK_GOLD if stamp == "S" else (SEINEN_INK_BONE if stamp == "A" else SEINEN_INK_CRIMSON)
		_draw_ink_panel(Vector2(card_x, card_y), Vector2(card_w, card_h), SEINEN_INK_GOLD)
		_hb.draw_string(font, Vector2(card_x + 14.0, card_y + 22.0), "RANK", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, SEINEN_INK_DIM)
		var box := Vector2(card_x + 14.0, card_y + 30.0)
		_draw_ink_panel(box, Vector2(92.0, 92.0), stamp_col)
		_hb.draw_string(font, box + Vector2(0.0, 70.0), stamp, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 58, stamp_col)
		_hb.draw_string(font, Vector2(card_x + 14.0, card_y + 143.0), "DUEL GRADE", HORIZONTAL_ALIGNMENT_CENTER, 92.0, 9, SEINEN_INK_DIM)
		var tx: float = card_x + 120.0
		var tw: float = card_w - 134.0
		_hb.draw_string(font, Vector2(tx, card_y + 24.0), "%s — CLEARED" % str(vic["region_title"]), HORIZONTAL_ALIGNMENT_LEFT, tw, 11, SEINEN_INK_GOLD)
		var card_origin: String = str(vic["origin_title"])
		if not card_origin.is_empty():
			_hb.draw_string(font, Vector2(tx, card_y + 40.0), "ORIGIN · %s" % card_origin, HORIZONTAL_ALIGNMENT_LEFT, tw, 9, SEINEN_INK_DIM)
		_hb.draw_string(font, Vector2(tx, card_y + 60.0), "TIME %.1fs  ·  PARRIES %d  ·  FINISHERS %d" % [float(vic["elapsed"]), int(vic["parries"]), int(vic["finishers"])], HORIZONTAL_ALIGNMENT_LEFT, tw, 11, SEINEN_INK_BONE)
		_hb.draw_string(font, Vector2(tx, card_y + 78.0), "DAMAGE TAKEN %d   SCORE %d" % [int(round(float(vic["damage_taken"]))), int(vic["score"])], HORIZONTAL_ALIGNMENT_LEFT, tw, 11, SEINEN_INK_DIM)
		if not str(vic["best_rank"]).is_empty():
			_hb.draw_string(font, Vector2(tx, card_y + 96.0), "BEST %s" % str(vic["best_rank"]), HORIZONTAL_ALIGNMENT_LEFT, tw, 11, SEINEN_INK_BONE)
		_hb.draw_string(font, Vector2(tx, card_y + 118.0), str(vic["unlock_note"]), HORIZONTAL_ALIGNMENT_LEFT, tw, 12, SEINEN_INK_GOLD)
		if bool(vic["vertical_slice_cleared"]):
			_hb.draw_string(font, Vector2(tx, card_y + 140.0), "VERTICAL SLICE CLEARED", HORIZONTAL_ALIGNMENT_LEFT, tw, 10, SEINEN_INK_CRIMSON)
		if story_rival:
			# Crisp stamp on its own ink plate: the card is 20 px taller for it, so
			# it cannot touch the unlock line or the centred RETRY overlay.
			var stamp_w: float = minf(tw, 190.0)
			_draw_ink_panel(Vector2(tx, card_y + 158.0), Vector2(stamp_w, 18.0), SEINEN_INK_CRIMSON)
			_hb.draw_string(font, Vector2(tx, card_y + 171.0), "STORY RIVAL DEFEATED", HORIZONTAL_ALIGNMENT_CENTER, stamp_w, 10, SEINEN_INK_GOLD)
		if gauntlet_done:
			# Full-width ink plate on the extra row: a cleared gauntlet is stamped on
			# the very card the third guardian's KO already raised.
			_draw_ink_panel(Vector2(card_x + 14.0, card_y + card_h - 24.0), Vector2(card_w - 28.0, 20.0), SEINEN_INK_CRIMSON)
			_hb.draw_string(font, Vector2(card_x + 14.0, card_y + card_h - 10.0), "GAUNTLET COMPLETE — RANK %s" % str(br["rank"]), HORIZONTAL_ALIGNMENT_CENTER, card_w - 28.0, 11, SEINEN_INK_GOLD)

	# --- V8 Task 2: thermal toast (subtle, non-blocking, never captures input) --
	var thermal_txt: String = str(snap.get("thermal_status", ""))
	if not thermal_txt.is_empty():
		var toast_w: float = minf(320.0, vp.x * 0.56)
		var toast_x: float = clampf(vp.x * 0.5 - toast_w * 0.5, margin, maxf(margin, player_max_x - toast_w))
		var toast_y: float = maxf(120.0, touch.default_centre("gate").y - touch.base_size("gate").y * 0.5 - 66.0)
		_draw_ink_panel(Vector2(toast_x, toast_y), Vector2(toast_w, 22.0), SEINEN_INK_BORDER)
		_hb.draw_string(font, Vector2(toast_x, toast_y + 15.0), thermal_txt, HORIZONTAL_ALIGNMENT_CENTER, toast_w, 10, SEINEN_INK_GOLD)

	# The Tab 8 toggle alone decides (it used to need the Dev HUD as well, so ON drew nothing).
	if _tune_bool("hud_minimap_enabled", true):
		_draw_minimap(snap)
	var build_hash: String = str(auto_bench.build.get("hash", "")) if auto_bench != null else ""
	if not build_hash.is_empty() and not (build_label != null and build_label.visible): # that one says more, at the same place
		_hb.draw_string(font, Vector2(margin, vp.y - 6.0), "build " + build_hash, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(SEINEN_INK_DIM, 0.75))

# --- Wave 3: world-space cooldown/mana arc (20/50/100) ----------------------
# Drawn in screen space from the active camera, just right of the hero. Three
# segments = 20 / 50 / 100 mana, so the fill reads as three thresholds rather
# than a bar. Crimson at 50+, blazing gold at 100 or during Eclipse Awakening,
# dimmed while mana is dry. Uses only the already-populated player state and
# preallocated primitives: no new CanvasLayer, no new shader, no per-frame
# allocation. Skips entirely when the hero is behind the camera or the HUD is
# hidden (P5 menu / Dev Panel), which _draw_seinen_hud already guards.
func _draw_mana_arc(_snap: Dictionary) -> void:
	if player == null or not is_instance_valid(player):
		return
	if not _seinen_hud_active():
		return
	var cam: Camera3D = player.camera if player.get("camera") != null else null
	if cam == null or not is_instance_valid(cam):
		return
	var arc_pos: Vector3 = player.global_position + Vector3(0.0, 1.35, 0.0)
	if cam.is_position_behind(arc_pos):
		return
	var sp: Vector2 = cam.unproject_position(arc_pos)
	if not get_viewport_rect().has_point(sp):
		return
	var mana_ratio: float = clampf(float(player.mana) / maxf(1.0, float(player.max_mana)), 0.0, 1.0)
	# Segment 0 fills 0-20, segment 1 20-50, segment 2 50-100.
	var s0: float = clampf(mana_ratio * 5.0, 0.0, 1.0)
	var s1: float = clampf((mana_ratio - 0.2) / 0.3, 0.0, 1.0) if mana_ratio > 0.2 else 0.0
	var s2: float = clampf((mana_ratio - 0.5) / 0.5, 0.0, 1.0) if mana_ratio > 0.5 else 0.0
	# Blazing gold at full, crimson once past half, gold-dim below that.
	var arc_c: Color = SEINEN_INK_GOLD
	if mana_ratio >= 1.0:
		arc_c = Color(1.0, 0.9, 0.4)
	elif mana_ratio >= 0.5:
		arc_c = SEINEN_INK_CRIMSON
	elif mana_ratio > 0.0:
		arc_c = SEINEN_INK_BORDER
	var dry: float = maxf(0.0, _mana_dry_flash)
	if dry > 0.0 and mana_ratio < 0.5:
		arc_c = arc_c.lerp(Color(0.45, 0.45, 0.5), 0.35)
	var radius: float = 13.0
	var base: Vector2 = sp + Vector2(26.0, 4.0)
	var start_a: float = -PI * 0.5 - 0.9
	var end_a: float = start_a + 1.8
	var seg_fills: Array[float] = [s0, s1, s2]
	for i in range(3):
		var sweep: float = seg_fills[i]
		if sweep <= 0.02:
			continue
		var pts := PackedVector2Array()
		var steps: int = 6
		for k in range(steps + 1):
			var t: float = float(k) / float(steps)
			var a: float = lerpf(start_a, end_a, t)
			pts.append(base + Vector2(cos(a), sin(a)) * radius)
		pts.append(base + Vector2(cos(end_a), sin(end_a)) * radius)
		var seg_col: Color = arc_c if i < 2 else SEINEN_INK_GOLD
		_hb.draw_polyline(pts, Color(seg_col.r, seg_col.g, seg_col.b, 0.85), 2.0, true)
		_hb.draw_circle(base, 2.5, seg_col)
	# Tail marker at the current fill.
	_hb.draw_line(base + Vector2(0.0, -radius), base + Vector2(0.0, -radius - 5.0), arc_c, 2.0, true)

const WEAVE_BONE: Color = Color(0.93, 0.90, 0.82, 0.95)
const WEAVE_CRIMSON: Color = Color(0.80, 0.10, 0.16, 0.95)

# Diameter of the single ATK ring in px (slider `hud_atk_ring_px`).
func atk_ring_px() -> float:
	if combat != null and combat.player != null and combat.player.data_store != null:
		return float(combat.player.data_store.tuning_get("hud_atk_ring_px", 96.0))
	return 96.0

func _draw_gesture_pads() -> void:
	if not pads_shown():
		return
	var l_pos := combat.left_dot_pos
	var l_open := combat.is_left_dot_active or combat.left_dot_pinned
	# C1 stage 4: WEAVE is an ink disc with a bone rim (crimson while the sequence pad is open), not a blue orb.
	_hb.fade = touch.alpha("weave")
	_draw_pad_disc(l_pos, combat.left_dot_collapsed_r, Color(0.07, 0.05, 0.06, 0.72), WEAVE_CRIMSON if l_open else WEAVE_BONE, "WEAVE", touch.zoom("weave"))
	if l_open:
		_hb.draw_circle(l_pos, combat.left_dot_expanded_r, Color(0.05, 0.04, 0.05, 0.72))
		_hb.draw_arc(l_pos, combat.left_dot_expanded_r, 0.0, TAU, 48, WEAVE_CRIMSON, 2.5)
		var out: float = combat.left_dot_expanded_r - 50.0
		var dirs := [["UP", Vector2(0, -out)], ["DOWN", Vector2(0, out)], ["LEFT", Vector2(-out, 0)], ["RIGHT", Vector2(out, 0)]]
		for d in dirs:
			var dp: Vector2 = l_pos + d[1]
			var active_d := combat.current_swipe_chain.has(d[0])
			_hb.draw_circle(dp, 22.0, WEAVE_CRIMSON if active_d else Color(0.16, 0.14, 0.15, 0.78))
			_hb.draw_string(ThemeDB.fallback_font, dp + Vector2(-14, 5), str(d[0]).substr(0, 2), HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color.WHITE)
		var chain_str := " -> ".join(combat.current_swipe_chain) if not combat.current_swipe_chain.is_empty() else "SWIPE SEQUENCE"
		_hb.draw_string(ThemeDB.fallback_font, l_pos + Vector2(-55, -combat.left_dot_expanded_r - 12), chain_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(1.0, 0.85, 0.2))

	var r_pos := combat.right_dot_pos
	var r_open := combat.is_right_dot_active or combat.right_dot_pinned
	var r_col := Color(0.2, 0.9, 1.0, 0.65) if combat.sonic_sway_holding else Color(0.95, 0.22, 0.28, 0.5)
	_hb.fade = touch.alpha("atk")
	_draw_pad_disc(r_pos, combat.right_dot_collapsed_r, r_col, Color(1.0, 0.75, 0.75, 0.95), "SWAY" if combat.sonic_sway_holding else "ATK", touch.zoom("atk"))
	if r_open:
		var center := combat.right_touch_start if combat.is_right_dot_active else r_pos
		# C1 stage 4: ONE ring about 96 px across (the three-ring cluster covered the fight). The touch logic still uses the old radii.
		var ring_r: float = atk_ring_px() * 0.5
		_hb.draw_circle(center, ring_r, Color(0.08, 0.04, 0.06, 0.35))
		_hb.draw_arc(center, ring_r, 0.0, TAU, 40, Color(WEAVE_BONE.r, WEAVE_BONE.g, WEAVE_BONE.b, 0.9), 2.0)
	_hb.fade = 1.0

func _draw_pad_disc(at: Vector2, radius: float, fill: Color, rim: Color, word: String, z: float) -> void:
	_hb.draw_circle(at, radius, fill)
	_hb.draw_arc(at, radius, 0.0, TAU, 40, rim, 2.5)
	_hb.draw_string(ThemeDB.fallback_font, at + Vector2(-radius, 5.0 * z), word, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(15.0 * z), Color(WEAVE_BONE, 1.0))

# Which HUD groups the last _draw() actually painted; the playtests read it.
var drawn_hud_layers: Dictionary = {}
const NAMEPLATE_MIN_Y: float = 140.0

# Marketing capture: only what belongs to the fight itself. VFX, impact words and
# the slash ribbon live in dash_vfx and are unaffected.
func _draw_trailer_overlay() -> void:
	var vp := get_viewport_rect().size
	if combat.hurt_vignette_timer > 0.0 and combat.result_state == "":
		var v_strength: float = combat.tune("hurt_vignette", 0.55) * clampf(combat.hurt_vignette_timer / 0.5, 0.0, 1.0)
		_draw_hurt_frame(v_strength)
	if fp_mod and bool(fp_mod.get("p5_pause_active")):
		_draw_p5_menu()
		return
	_draw_threat_markers(vp)
	_draw_ink_cut_guide(vp, combat.get_ink_cut_state())

# A red frame, not a full-screen wash: only the impact flash may fill the view.
const HURT_EDGE: float = 0.07

func _draw_hurt_frame(strength: float) -> void:
	var view: Vector2 = get_viewport_rect().size
	var col := Color(0.6, 0.02, 0.04, strength * 0.5)
	var side: float = view.x * HURT_EDGE
	var cap: float = view.y * HURT_EDGE
	_hb.draw_rect(Rect2(0.0, 0.0, view.x, cap), col)
	_hb.draw_rect(Rect2(0.0, view.y - cap, view.x, cap), col)
	_hb.draw_rect(Rect2(0.0, cap, side, view.y - cap * 2.0), col)
	_hb.draw_rect(Rect2(view.x - side, cap, side, view.y - cap * 2.0), col)

# The HUD is queued into the batcher and sent as two draws (shapes, then text).
func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	_hb.begin()
	_draw_all()
	_hb.flush(self)
	if StallLog.on:
		StallLog.add("HUD drawing", t0)

func _draw_all() -> void:
	drawn_hud_layers.clear()
	if not player or not combat: return
	if in_menu(): # the menu paints the whole screen; in its edit mode the fight's controls lie under its tools
		if menu.page == MainMenu.Page.LAYOUT:
			_draw_touch_editor()
		return
	if arena_batch != null and arena_batch.baking():
		_hb.draw_string(ThemeDB.fallback_font, Vector2(16.0, get_viewport_rect().size.y - 16.0), "re-painting...", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.96, 0.94, 0.88))
	if combat.aura_flash_frames > 0:
		combat.aura_flash_frames -= 1
		_draw_aura_ink_flash()
		return
	if not hud_chrome_visible():
		_draw_trailer_overlay()
		return
	if fp_mod and bool(fp_mod.get("p5_pause_active")):
		_draw_p5_menu()
		return
	var hud := get_hud_snapshot()
	# A finished duel has nothing to steer, and the pads would crowd the card.
	var duel_live: bool = combat.result_state == ""
	var signing: bool = combat.signs.holds_still() # both halves of the screen are his hands then
	if duel_live and not signing:
		_draw_gesture_pads()
		_draw_view_button()
	elif duel_live:
		_draw_sign_button()

	# The old bottom-left HP/TOUKI strip only draws while the cinematic HUD is
	# off, so the same numbers never appear twice on screen.
	if not bool(hud["visible"]):
		drawn_hud_layers["health_bars"] = true
		var hud_p := Vector2(20, get_viewport_rect().size.y - 68)
		var hp_r := clampf(player.hp / maxf(1.0, player.max_hp), 0.0, 1.0)
		var mp_r := clampf(player.mana / maxf(1.0, player.max_mana), 0.0, 1.0)
		_hb.draw_rect(Rect2(hud_p, Vector2(240, 18)), Color(0.06, 0.07, 0.1, 0.9))
		_hb.draw_rect(Rect2(hud_p + Vector2(2, 2), Vector2(236 * hp_r, 14)), Color(0.2, 0.85, 0.45))
		_hb.draw_string(ThemeDB.fallback_font, hud_p + Vector2(8, 14), "HP: %d / %d" % [int(player.hp), int(player.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

		var mp_p := hud_p + Vector2(0, 22)
		_hb.draw_rect(Rect2(mp_p, Vector2(200, 14)), Color(0.06, 0.07, 0.1, 0.9))
		_hb.draw_rect(Rect2(mp_p + Vector2(2, 2), Vector2(196 * mp_r, 10)), Color(0.95, 0.18, 0.25))
		_hb.draw_string(ThemeDB.fallback_font, mp_p + Vector2(8, 11), "TOUKI: %d / %d (%s)" % [int(player.mana), int(player.max_mana), combat.active_infusion], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

	if bool(hud["visible"]):
		_draw_seinen_hud(hud)

	var telegraph_rings: int = 0
	for t in combat.target_stats.keys():
		if is_instance_valid(t) and t is Node3D and not player.camera.is_position_behind(t.global_position):
			drawn_hud_layers["nameplates"] = true
			var td := t as Node3D
			var sp := player.camera.unproject_position(td.global_position + Vector3(0, 2.2, 0))
			# A rival high in frame must not print its plate over the boss bar.
			if bool(hud["visible"]):
				sp.y = maxf(sp.y, NAMEPLATE_MIN_Y)
			var s: Dictionary = combat.target_stats[td]
			var dev: bool = _tune_bool("hud_dev", false)
			if dev:
				var thp := clampf(s["hp"] / s["max_hp"], 0.0, 1.0)
				var tpo := clampf(s["posture"] / s["max_posture"], 0.0, 1.0)
				_hb.draw_rect(Rect2(sp - Vector2(45, 0), Vector2(90, 8)), Color(0.05, 0.05, 0.07, 0.9))
				_hb.draw_rect(Rect2(sp - Vector2(44, -1), Vector2(88 * thp, 6)), Color(0.9, 0.2, 0.22))
				_hb.draw_rect(Rect2(sp - Vector2(45, -10), Vector2(90, 5)), Color(0.05, 0.05, 0.07, 0.9))
				_hb.draw_rect(Rect2(sp - Vector2(44, -9), Vector2(88 * tpo, 3)), Color(1.0, 0.82, 0.15))

			var st_txt: String = combat.ai_state_label(s)
			var st_col := Color(1, 0.9, 0.4)
			if st_txt == "TELEGRAPH":
				st_txt = "!! PARRY / SWAY NOW !!"
				st_col = Color(1.0, 0.15, 0.2)
				var body_sp := player.camera.unproject_position(td.global_position + Vector3(0, 1.0, 0))
				var ring_r := clampf((s["state_timer"] / maxf(0.1, combat.ai_telegraph_time)) * 75.0, 18.0, 75.0)
				# One thin ink-bordered ring; it closes onto the body as the hit lands.
				_hb.draw_arc(body_sp, ring_r, 0.0, TAU, 36, Color(0.02, 0.01, 0.03, 0.9), 4.0)
				_hb.draw_arc(body_sp, ring_r, 0.0, TAU, 36, Color(1.0, 0.15, 0.2, 0.95), 1.6)
				telegraph_rings += 1
			elif st_txt == "STRIKE_ACTIVE":
				st_txt = ">> STRIKE! <<"
				st_col = Color(1.0, 0.95, 0.3)
			if not dev:
				continue
			_hb.draw_string(ThemeDB.fallback_font, sp + Vector2(-52, -14), st_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, st_col)
			var b_title := str(s.get("boss_name", "RIVAL DUELIST"))
			_hb.draw_string(ThemeDB.fallback_font, sp + Vector2(-58, -28), b_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.92, 0.55))
			# V10: a crisp thin READ warning bar / pulse near the rival nameplate
			# whenever the AI read ratio climbs past the threshold or a counter is
			# glinting. Both probes are has_method()-guarded so a stripped
			# CombatManager still draws the nameplate untouched.
			var read_ratio: float = 0.0
			if combat.has_method("get_ai_read_ratio"):
				read_ratio = maxf(read_ratio, float(combat.call("get_ai_read_ratio")))
			var counter_glinting: bool = false
			if combat.has_method("is_ai_counter_glinting"):
				counter_glinting = bool(combat.call("is_ai_counter_glinting"))
			if read_ratio > 0.1 or counter_glinting:
				var read_pulse: float = 0.55 + 0.45 * sin(Time.get_ticks_msec() / 180.0)
				var read_col: Color = Color(1.0, 0.82, 0.15) if counter_glinting else Color(1.0, 0.22, 0.3)
				var read_w: float = 96.0 * clampf(read_ratio, 0.0, 1.0)
				if read_w < 12.0:
					read_w = 12.0
				var read_base: Vector2 = sp + Vector2(-58.0, -18.0)
				_hb.draw_rect(Rect2(read_base, Vector2(96.0, 4.0)), Color(0.04, 0.04, 0.06, 0.85))
				_hb.draw_rect(Rect2(read_base, Vector2(read_w, 4.0)), Color(read_col.r, read_col.g, read_col.b, 0.55 + 0.45 * read_pulse))
				_hb.draw_string(ThemeDB.fallback_font, read_base + Vector2(0.0, -4.0), "READ" if counter_glinting else "RATIO", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(read_col.r, read_col.g, read_col.b, 0.85 + 0.15 * read_pulse))

	if player.dash_vfx:
		player.dash_vfx.ring_reserved = mini(telegraph_rings, 1)
	# --- Floating damage numbers, combo counter and hurt vignette ---
	if player.camera and combat.result_state == "":
		var dn_mult: float = combat.tune("dmg_number_size", 1.0)
		for d in combat.dmg_numbers:
			if float(d["timer"]) <= 0.0: continue
			var wpos: Vector3 = d["pos"] + Vector3(0, float(d["rise"]) * 1.6, 0)
			if player.camera.is_position_behind(wpos): continue
			var dn_sp := player.camera.unproject_position(wpos)
			var dn_a: float = clampf(float(d["timer"]) / 0.85, 0.0, 1.0)
			var dn_fs: int = maxi(10, int((20.0 if bool(d["crit"]) else 14.0) * dn_mult))
			var dn_col: Color = d["col"]
			dn_col.a = dn_a
			_hb.draw_string(ThemeDB.fallback_font, dn_sp + Vector2(-16, 0), str(d["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, dn_fs, dn_col)

	if not bool(hud["visible"]) and combat.result_state == "" and combat.tune_bool("show_combo_counter", true) and combat.combo_hits >= 2:
		var c_size: int = 30 + mini(18, int(combat.combo_hits / 5.0) * 6) # four sizes: a new size builds new digits, and it grew at every hit
		var c_col := Color(1.0, 0.86, 0.25).lerp(Color(1.0, 0.25, 0.2), clampf(float(combat.combo_hits) / 20.0, 0.0, 1.0))
		var c_pos := Vector2(get_viewport_rect().size.x * 0.5 - 70.0, 132.0)
		_hb.draw_string(ThemeDB.fallback_font, c_pos, "%d HIT" % combat.combo_hits, HORIZONTAL_ALIGNMENT_LEFT, -1, c_size, c_col)
		var grace: float = maxf(0.1, combat.tune("combo_grace", 1.4))
		_hb.draw_rect(Rect2(c_pos + Vector2(0, 8), Vector2(150.0 * clampf(combat.combo_timer / grace, 0.0, 1.0), 3)), c_col)

	if combat.hurt_vignette_timer > 0.0 and combat.result_state == "":
		var v_strength: float = combat.tune("hurt_vignette", 0.55) * clampf(combat.hurt_vignette_timer / 0.5, 0.0, 1.0)
		_draw_hurt_frame(v_strength)

	if duel_live and not signing:
		_draw_mobile_controls()
		_draw_gate_prompt()

	# V6 Task 2B: non-blocking shortcut feedback. Never pauses, never gates input.
	var vp_w: float = get_viewport_rect().size.x
	if player.shortcut_banner_timer > 0.0:
		_hb.draw_string(ThemeDB.fallback_font, Vector2(0.0, 214.0), player.shortcut_banner, HORIZONTAL_ALIGNMENT_CENTER, vp_w, 34, Color(1.0, 0.86, 0.35, clampf(player.shortcut_banner_timer, 0.0, 1.0)))
	if not player.shortcut_status.is_empty():
		_hb.draw_string(ThemeDB.fallback_font, Vector2(0.0, 246.0), player.shortcut_status, HORIZONTAL_ALIGNMENT_CENTER, vp_w, 17, Color(0.94, 0.92, 0.88, 0.9))

func _build_tab_world_map() -> void:
	var vb := _make_scroll_tab("7. World Map & Story")
	story_mgr = WorldStoryScript.new()
	story_mgr.name = "WorldStoryManager"
	add_child(story_mgr)

	# V6 Task 6: replay the 3-region progression without touching tuned sliders.
	var reset_btn := Button.new()
	reset_btn.text = "[ RESET PROGRESSION ]"
	reset_btn.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(_reset_progression)
	vb.add_child(reset_btn)
	var reset_note := Label.new()
	reset_note.text = "Clears the shortcut + finale flags and every per-region rank. Tuned sliders are kept."
	reset_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(reset_note)

	# V8 Task 2: the gauntlet lives in this same tab - one chunky 44 px row, no 9th
	# tab and no extra P5 blade. It drives the same toggle the blade row does.
	boss_rush_button = Button.new()
	boss_rush_button.text = "[ BOSS RUSH ]"
	boss_rush_button.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
	boss_rush_button.focus_mode = Control.FOCUS_NONE
	boss_rush_button.pressed.connect(_toggle_boss_rush_from_tab)
	vb.add_child(boss_rush_button)
	var rush_note := Label.new()
	rush_note.text = "3 regional guardians back to back. Each cleared stage pays +35% max HP."
	rush_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(rush_note)

	# V8 Task 4: one tap unlocks the authored node's arena and starts its duel.
	var story_duel_btn := Button.new()
	story_duel_btn.text = "[ DUEL CURRENT STORY NODE ]"
	story_duel_btn.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
	story_duel_btn.focus_mode = Control.FOCUS_NONE
	story_duel_btn.pressed.connect(_launch_story_node_from_tab)
	vb.add_child(story_duel_btn)

	var orig_lbl := Label.new()
	orig_lbl.text = "— 1. CHOOSE STARTING CHARACTER ORIGIN (INTERTWINED PATHS) —"
	vb.add_child(orig_lbl)

	var orig_row := HBoxContainer.new()
	vb.add_child(orig_row)
	for p_key in ["Profile_1", "Profile_2", "Profile_3", "Profile_4"]:
		var ob := Button.new()
		var o_info: Dictionary = story_mgr.origins[p_key]
		ob.text = str(o_info.get("title", p_key)).split(" (")[0]
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pk: String = str(p_key)
		ob.pressed.connect(func():
			var nd: Dictionary = story_mgr.select_origin(pk)
			if player:
				player.apply_race_by_name(pk)
				player.eye_shape = int(story_mgr.origins[pk].get("eye_shape", 0))
				player.eye_hue = float(story_mgr.origins[pk].get("eye_hue", 0.98))
				player.update_eye_shader()
			if combat:
				combat.spawn_story_rival(nd)
			_refresh_story_ui()
		)
		orig_row.add_child(ob)

	var title_lbl := Label.new()
	title_lbl.text = "— 2. ACTIVE STORY NODE & RIVAL BOSS ENCOUNTER —"
	vb.add_child(title_lbl)

	story_node_title = Label.new()
	story_node_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	vb.add_child(story_node_title)

	story_node_desc = Label.new()
	story_node_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(story_node_desc)

	# V8 Task 7/9/9B: live campaign telemetry + the regional apex target. Two plain
	# Labels refreshed by _refresh_story_ui(), never rebuilt per frame.
	story_progress_lbl = Label.new()
	story_progress_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(story_progress_lbl)

	story_apex_lbl = Label.new()
	story_apex_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_apex_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	vb.add_child(story_apex_lbl)

	var spawn_btn := Button.new()
	spawn_btn.text = " [ Summon This Node's Rival Boss Into Arena Now ] "
	spawn_btn.pressed.connect(func():
		if combat and story_mgr:
			combat.spawn_story_rival(story_mgr.get_current_node())
			_toggle_dev_panel()
	)
	vb.add_child(spawn_btn)

	story_choices_box = VBoxContainer.new()
	vb.add_child(story_choices_box)

	# --- Wave 3: INK LABYRINTH (5-CHAMBER GAUNTLET) ------------------------
	# Lives in this tab (still exactly 8 tabs): a start button, a live
	# chamber/modifier readout and two tappable next-chamber choices. Choosing a
	# entry advances the run and swaps the region so the arena + Jolt pillars
	# render the room the player just walked into.
	var labyrinth_lbl := Label.new()
	labyrinth_lbl.text = "— INK LABYRINTH (5-CHAMBER GAUNTLET) —"
	labyrinth_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.82))
	vb.add_child(labyrinth_lbl)
	labyrinth_start_btn = Button.new()
	labyrinth_start_btn.text = "[ START INK LABYRINTH ]"
	labyrinth_start_btn.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
	labyrinth_start_btn.focus_mode = Control.FOCUS_NONE
	labyrinth_start_btn.pressed.connect(_start_labyrinth_from_tab)
	vb.add_child(labyrinth_start_btn)
	labyrinth_status_lbl = Label.new()
	labyrinth_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(labyrinth_status_lbl)
	labyrinth_choice_box = VBoxContainer.new()
	vb.add_child(labyrinth_choice_box)

	var free_roam_btn := Button.new()
	free_roam_btn.text = "[ FREE ROAM ]"
	free_roam_btn.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
	free_roam_btn.focus_mode = Control.FOCUS_NONE
	free_roam_btn.toggle_mode = true
	free_roam_btn.button_pressed = _tune_bool("free_roam", false)
	free_roam_btn.toggled.connect(func(on: bool):
		# V11: toggling FREE ROAM is a mode switch; tear down any live Ink Cut first.
		_abort_active_ink_cut_safe("mode_switch")
		if player and player.has_method("set_free_roam"):
			player.call("set_free_roam", on)
		if player and player.data_store:
			player.data_store.tuning["free_roam"] = on
	)
	vb.add_child(free_roam_btn)

	_refresh_story_ui()

func _refresh_story_ui() -> void:
	if not story_mgr or not story_choices_box: return
	for c in story_choices_box.get_children():
		story_choices_box.remove_child(c)
		c.queue_free()
	var nd: Dictionary = story_mgr.get_current_node()
	story_node_title.text = "%s  |  RIVAL: %s" % [str(nd.get("title", "")), str(nd.get("rival_name", ""))]
	story_node_desc.text = str(nd.get("desc", ""))

	# V8 Task 7/9/9B/11: live campaign telemetry. A UI rebuild NEVER travels - the
	# region only moves through travel_to_region() / launch_current_story_node().
	var prog: Dictionary = story_mgr.get_story_progress_summary()
	if story_progress_lbl:
		story_progress_lbl.text = "PROGRESS %d%%  •  NODES %d/%d  •  RIVALS %d  •  REGIONS %d/%d  •  APEX %d/%d" % [
			int(prog.get("completion_pct", 0)),
			int(prog.get("visited_count", 0)), int(prog.get("total_nodes", 0)),
			int(prog.get("rivals_defeated_count", 0)),
			int(prog.get("regions_cleared", 0)), REGION_NAMES.size(),
			int(prog.get("boss_nodes_defeated", 0)), int(prog.get("boss_nodes_total", 0)),
		]
		story_progress_lbl.add_theme_color_override("font_color", region_hud_accent)

	var apex: Dictionary = story_mgr.get_region_apex_node(region_idx)
	if story_apex_lbl:
		if apex.is_empty():
			story_apex_lbl.text = "APEX TARGET [%s]: no authored climax" % REGION_NAMES[region_idx]
		else:
			var apex_tag: String = "  CLEARED" if bool(apex.get("defeated", false)) else ""
			story_apex_lbl.text = "APEX TARGET [%s]: %s  (HP %.0f)%s" % [
				str(apex.get("region_name", REGION_NAMES[region_idx])),
				str(apex.get("rival_name", "")),
				float(apex.get("rival_hp", 0.0)), apex_tag,
			]
		story_apex_lbl.add_theme_color_override("font_color", region_hud_accent)

	# The preview already ranks each badge (CLEARED > APEX > NEW) and carries the
	# original choice_index, so a badge can never break make_choice().
	var preview: Array = story_mgr.get_current_choices_preview()
	for i in range(preview.size()):
		var ch: Dictionary = preview[i]
		var badge: String = str(ch.get("badge", ""))
		var b := Button.new()
		b.text = ">> " + str(ch.get("label", "")) + (("  [ %s ]" % badge) if not badge.is_empty() else "")
		var choice_idx: int = int(ch.get("choice_index", i))
		b.pressed.connect(func():
			var next_nd: Dictionary = story_mgr.make_choice(choice_idx)
			if combat:
				combat.spawn_story_rival(next_nd)
			_refresh_story_ui()
		)
		story_choices_box.add_child(b)

	_refresh_labyrinth_ui()

func _refresh_labyrinth_ui() -> void:
	# Rebuild only the labyrinth controls (the story controls above are separate).
	if labyrinth_choice_box == null:
		return
	if story_mgr == null or not story_mgr.has_method("get_labyrinth_status"):
		if labyrinth_status_lbl:
			labyrinth_status_lbl.text = "INK LABYRINTH: world_story manager unavailable."
		if labyrinth_start_btn:
			labyrinth_start_btn.disabled = true
		for c in labyrinth_choice_box.get_children():
			labyrinth_choice_box.remove_child(c)
			c.queue_free()
		return
	var st: Dictionary = story_mgr.call("get_labyrinth_status")
	if labyrinth_start_btn:
		labyrinth_start_btn.disabled = bool(st.get("active", false))
		labyrinth_start_btn.text = "[ START INK LABYRINTH ]" if not bool(st.get("active", false)) else "[ LABYRINTH IN PROGRESS ]"
	if labyrinth_status_lbl:
		var room: Dictionary = st.get("current_room", {}) if st.get("current_room", {}) is Dictionary else {}
		var region_txt: String = ""
		if not room.is_empty():
			region_txt = " · region %d" % int(room.get("region", 0))
		var mod_txt: String = ""
		if not room.is_empty():
			mod_txt = " · %s" % str(room.get("modifier", ""))
		if bool(st.get("completed", false)):
			labyrinth_status_lbl.text = "INK LABYRINTH COMPLETE — chamber %d/%d%s%s" % [int(st.get("chamber", 5)), int(st.get("total_chambers", 5)), region_txt, mod_txt]
		elif bool(st.get("active", false)):
			labyrinth_status_lbl.text = "INK LABYRINTH — chamber %d/%d · %s%s%s · choose a path below" % [int(st.get("chamber", 1)), int(st.get("total_chambers", 5)), str(room.get("id", "?")), region_txt, mod_txt]
		else:
			labyrinth_status_lbl.text = "INK LABYRINTH — idle. Press START to run the 5 chambers."
	# Two choice buttons for the current chamber.
	for c in labyrinth_choice_box.get_children():
		labyrinth_choice_box.remove_child(c)
		c.queue_free()
	var choices: Array = st.get("choices", [])
	if bool(st.get("active", false)) and not bool(st.get("completed", false)):
		for i in range(choices.size()):
			var ch: Dictionary = choices[i]
			var b := Button.new()
			var ch_mod: String = ""
			if ch is Dictionary:
				ch_mod = str(ch.get("modifier", ""))
			b.text = ">> CHOICE %d · %s%s" % [i + 1, str(ch.get("id", "?")), (" · " + ch_mod) if not ch_mod.is_empty() else ""]
			b.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
			b.focus_mode = Control.FOCUS_NONE
			var idx: int = i
			b.pressed.connect(func() -> void:
				_advance_labyrinth_from_tab(idx)
			)
			labyrinth_choice_box.add_child(b)
	elif bool(st.get("completed", false)):
		var done := Button.new()
		done.text = "[ RUN COMPLETE — START A NEW GAUNTLET ]"
		done.custom_minimum_size = Vector2(0, TOUCH_ROW_H)
		done.focus_mode = Control.FOCUS_NONE
		done.pressed.connect(func() -> void:
			_start_labyrinth_from_tab()
		)
		labyrinth_choice_box.add_child(done)

func _start_labyrinth_from_tab() -> void:
	# V11: entering a new mode/region must never carry a live Ink Cut or a 0.15
	# time scale across the scene switch.
	_abort_active_ink_cut_safe("mode_switch")
	if story_mgr == null or not story_mgr.has_method("start_labyrinth_run"):
		return
	story_mgr.call("start_labyrinth_run", 0)
	if story_mgr.has_method("build_region_landmarks"):
		var st: Dictionary = story_mgr.call("get_labyrinth_status")
		var room: Dictionary = st.get("current_room", {}) if st.get("current_room", {}) is Dictionary else {}
		var r: int = int(room.get("region", 0))
		story_mgr.call("build_region_landmarks", r)
		if story_mgr.has_method("ensure_pillar_collisions"):
			story_mgr.call("ensure_pillar_collisions", story_mgr.get("landmark_root"))
	_refresh_labyrinth_ui()
	_refresh_story_ui()

func _advance_labyrinth_from_tab(idx: int) -> void:
	if story_mgr == null or not story_mgr.has_method("advance_labyrinth_room"):
		return
	var st: Dictionary = story_mgr.call("advance_labyrinth_room", idx)
	var room: Dictionary = st.get("current_room", {}) if st.get("current_room", {}) is Dictionary else {}
	var r: int = int(room.get("region", 0))
	if story_mgr.has_method("build_region_landmarks"):
		story_mgr.call("build_region_landmarks", r)
	if story_mgr.has_method("ensure_pillar_collisions"):
		story_mgr.call("ensure_pillar_collisions", story_mgr.get("landmark_root"))
	# Entering the apex hands control back to the arena for the boss fight.
	if bool(st.get("completed", false)):
		if combat != null and story_mgr != null:
			combat.spawn_story_rival(story_mgr.get_current_node())
	_refresh_labyrinth_ui()
	_refresh_story_ui()

func _p5_row_count() -> int:
	if not fp_mod: return 0
	return (fp_mod.get("MENU_ITEMS") as Array).size()

# V8 Task 5A: the flame module owns the one auto-fit layout cache (1 column on a
# tall screen, 2 columns on a short landscape phone). This panel only reads it, so
# a paused menu repaints and hit-tests with ZERO layout allocations and a painted
# blade can never disagree with its tap target.
func _p5_row_rect(idx: int) -> Rect2:
	if fp_mod == null:
		return Rect2()
	var rect: Rect2 = fp_mod.call("blade_rect_at", get_viewport_rect().size, idx)
	return rect

# Returns true when the tap was consumed by the blade list. The consume happens
# first (set_input_as_handled) so the same physical tap never reaches btn_menu;
# the bool is only there so a test can prove that path ran.
func _handle_p5_blade_tap(pos: Vector2) -> bool:
	if not fp_mod: return false
	if not bool(fp_mod.get("p5_pause_active")): return false
	get_viewport().set_input_as_handled()
	# Exact inverse of the paint pass: the shared hit-test owns row mapping, so no
	# replayed tap can land on a row the player did not see.
	var vp: Vector2 = get_viewport_rect().size
	if (fp_mod.main_menu_rect(vp) as Rect2).has_point(pos):
		fp_mod.call("toggle_p5_pause")
		menu.to_main()
		return true
	if (fp_mod.look_rect(vp) as Rect2).has_point(pos):
		set_look(not ink_v2())
		return true
	var hit: int = int(fp_mod.call("blade_hit_index", pos, vp))
	if hit >= 0:
		fp_mod.set("p5_selected_idx", hit)
		_p5_menu_action(hit)
		return true
	# Only the character-preview side rolls a new pose. Tapping the empty gutter on
	# the right no longer silently changes the camera.
	if pos.x < vp.x * 0.5:
		fp_mod.call("roll_next_pose")
	return true

func ink_v2() -> bool:
	return _tune_bool("ink_v2", false)

# LOOK: the game's own look or Ink v2, live and saved.
func set_look(v2: bool) -> void:
	player.data_store.tuning["ink_v2"] = v2
	look_director.apply()
	player.data_store.save_to_disk(player, combat)
	queue_redraw()

func _p5_menu_action(idx: int) -> void:
	match idx:
		0:
			fp_mod.call("toggle_p5_pause")
			fp_mod.call("toggle_flame_awakening")
		1:
			if player: player.toggle_lock_on()
		2:
			if player: player.cycle_lock_target()
		3:
			fp_mod.call("roll_next_pose")
		4:
			fp_mod.call("toggle_p5_pause")
			if fp_mod.get("pvp_modal"): (fp_mod.get("pvp_modal") as Control).visible = true
		5:
			_toggle_build()
		6:
			fp_mod.call("toggle_p5_pause")
			_cycle_region()
		7:
			_cycle_ai()
		8:
			_cycle_fps()
		9:
			_save_loadout()
		10:
			fp_mod.call("toggle_p5_pause")
			dev_panel.visible = true
			if dev_backdrop: dev_backdrop.visible = true
			_select_tab(0)
		11:
			fp_mod.call("toggle_p5_pause")
			dev_panel.visible = true
			if dev_backdrop: dev_backdrop.visible = true
			_select_tab(5)
		12:
			fp_mod.call("toggle_p5_pause")
			dev_panel.visible = true
			if dev_backdrop: dev_backdrop.visible = true
			_select_tab(6)
		13:
			fp_mod.call("toggle_p5_pause")
			dev_panel.visible = true
			if dev_backdrop: dev_backdrop.visible = true
			_select_tab(7)
		14:
			_cycle_quality_tier()
		15:
			_step_render_scale()
		16:
			if player and player.data_store:
				player.data_store.tuning["immortal_mode"] = not player.data_store.tuning_bool("immortal_mode", false)
		17:
			fp_mod.call("toggle_p5_pause")
			if combat: combat.reset_duel()
		18:
			# V8 Task 1B: BOSS RUSH. Closing the menu and starting/aborting the
			# gauntlet is the same tap, so the row can never leave a paused menu.
			fp_mod.call("toggle_p5_pause")
			toggle_boss_rush()
		19:
			fp_mod.call("toggle_p5_pause")

func _p5_value_text(idx: int) -> String:
	match idx:
		0: return "ON" if fp_mod and bool(fp_mod.get("is_flame_awakened")) else "OFF"
		1: return "LOCKED" if player and player.is_locked_on else "FREE"
		4: return "LINKED" if fp_mod and bool(fp_mod.get("is_p2p_connected")) else "SOLO"
		5: return "ON" if combat and combat.build_mode_active else "OFF"
		6: return REGION_NAMES[region_idx]
		7: return GestureCombat.AIMode.keys()[combat.ai_mode] if combat else "-"
		8: return _fps_text()
		14:
			if not (player and player.data_store): return "-"
			var auto_txt: String = " AUTO" if player.data_store.tuning_bool("auto_quality", true) else ""
			return player.data_store.tier_label(int(round(player.data_store.tuning_get("quality_tier", 2.0)))) + auto_txt
		15: return "%.2f" % (player.data_store.tuning_get("render_scale", 0.92) if player and player.data_store else 1.0)
		16: return "ON" if player and player.data_store and player.data_store.tuning_bool("immortal_mode", false) else "OFF"
		17: return "VICTORY" if combat and combat.result_state == "VICTORY" else ("DEFEAT" if combat and combat.result_state == "DEFEAT" else "")
		18: return boss_rush_value_text()
	return ""

func _draw_p5_menu() -> void:
	if fp_mod == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	var pi: int = int(fp_mod.get("p5_pose_idx"))
	var si: int = int(fp_mod.get("p5_selected_idx"))
	var font: Font = ThemeDB.fallback_font
	var skew: float = float(fp_mod.call("blade_skew_px", vp))
	var header_h: float = float(fp_mod.call("blade_header_h", vp))
	var bone := Color(0.96, 0.94, 0.88)
	var crimson := Color(0.88, 0.09, 0.13)
	var ink := Color(0.03, 0.015, 0.035)
	# Translucent ink sheet: the paused fighter stays dimly visible. The right
	# side is cut on a diagonal and left a shade lighter.
	_hb.draw_colored_polygon(PackedVector2Array([
		Vector2.ZERO, Vector2(vp.x * 0.70, 0.0), Vector2(vp.x * 0.52, vp.y), Vector2(0.0, vp.y)
	]), Color(ink, 0.86))
	_hb.draw_colored_polygon(PackedVector2Array([
		Vector2(vp.x * 0.70, 0.0), Vector2(vp.x, 0.0), Vector2(vp.x, vp.y), Vector2(vp.x * 0.52, vp.y)
	]), Color(ink, 0.80))
	_hb.draw_colored_polygon(PackedVector2Array([
		Vector2(vp.x * 0.70, 0.0), Vector2(vp.x * 0.735, 0.0), Vector2(vp.x * 0.555, vp.y), Vector2(vp.x * 0.52, vp.y)
	]), Color(crimson, 0.12 if fp_mod.blade_is_tall(vp) else 0.55)) # four columns lie across it
	var items: Array = fp_mod.get("MENU_ITEMS")
	var first: Rect2 = _p5_row_rect(0)
	var cols: int = fp_mod.blade_columns(vp)
	var tall: bool = fp_mod.blade_is_tall(vp)
	# Header + section sub-headers sit in the band the layout reserves for them.
	var title_px: int = int(clampf(header_h * 0.42, 15.0, 40.0))
	var sub_px: int = int(clampf(header_h * 0.22, 10.0, 18.0))
	var title_y: float = maxf(float(title_px) + 1.0, first.position.y - float(sub_px) - 10.0)
	_hb.draw_string(font, Vector2(first.position.x, title_y), "SASTI // PAUSE", HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, bone)
	var out: Rect2 = fp_mod.main_menu_rect(vp)
	_hb.draw_colored_polygon(_ink_quad(out.position, out.size, skew), Color(crimson.r * 0.34, crimson.g * 0.1, crimson.b * 0.1))
	_hb.draw_line(Vector2(out.position.x, out.end.y), Vector2(out.end.x, out.end.y), crimson, 3.0)
	_hb.draw_string(font, Vector2(out.position.x, out.position.y + out.size.y * 0.5 + 6.0), "MAIN MENU", HORIZONTAL_ALIGNMENT_CENTER, out.size.x, int(clampf(out.size.y * 0.42, 12.0, 20.0)), bone)
	var look_r: Rect2 = fp_mod.look_rect(vp)
	_hb.draw_colored_polygon(_ink_quad(look_r.position, look_r.size, skew), Color(bone, 0.92) if ink_v2() else Color(0.09, 0.08, 0.1))
	_hb.draw_line(Vector2(look_r.position.x, look_r.end.y), Vector2(look_r.end.x, look_r.end.y), bone, 3.0)
	_hb.draw_string(font, Vector2(look_r.position.x, look_r.position.y + look_r.size.y * 0.5 + 6.0), "LOOK: INK V2" if ink_v2() else "LOOK: CURRENT", HORIZONTAL_ALIGNMENT_CENTER, look_r.size.x, int(clampf(look_r.size.y * 0.42, 12.0, 20.0)), ink if ink_v2() else bone)
	if cols > 1:
		var titles: Array = fp_mod.BLADE_SECTION_TITLES[cols]
		for col in range(cols):
			var head: Rect2 = _p5_row_rect(col * ceili(float(items.size()) / float(cols)))
			var sub_y: float = head.position.y - 5.0
			_hb.draw_string(font, Vector2(head.position.x + skew, sub_y), str(titles[col]), HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px, crimson.lerp(bone, 0.35))
			var text_w: float = font.get_string_size(str(titles[col]), HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px).x
			_hb.draw_line(Vector2(head.position.x + skew + text_w + 10.0, sub_y - 4.0), Vector2(head.end.x, sub_y - 4.0), Color(crimson, 0.6), 2.0)
	for i in range(items.size()):
		var r: Rect2 = _p5_row_rect(i)
		if r.size == Vector2.ZERO:
			continue
		var sel: bool = (i == si)
		var prio: bool = bool(fp_mod.call("is_priority_blade", i))
		# The lean stays inside the rect, so paint and tap target never diverge.
		var blade_quad: PackedVector2Array = fp_mod.call("blade_quad_at", vp, i)
		if blade_quad.is_empty():
			continue
		var style: StyleBoxFlat = fp_mod.call("p5_blade_style", sel, prio)
		_hb.draw_colored_polygon(blade_quad, style.bg_color)
		if sel:
			# Bone slash along the leading edge of the active blade.
			_hb.draw_colored_polygon(PackedVector2Array([
				blade_quad[0], blade_quad[0] + Vector2(8.0, 0.0), blade_quad[3] + Vector2(8.0, 0.0), blade_quad[3]
			]), bone)
			_hb.draw_line(blade_quad[3], blade_quad[2], bone, 2.0)
		else:
			_hb.draw_line(blade_quad[0], blade_quad[3], Color(crimson, 0.9 if prio else 0.55), 3.0)
		var f_size: int = int(fp_mod.call("blade_label_font_px", vp, i))
		var ty: float = r.position.y + r.size.y * (0.3 if tall else 0.5) + float(f_size) * 0.36
		var blade_label: String = str(fp_mod.call("blade_label_text", vp, i))
		var label_col: Color = fp_mod.call("p5_blade_text_color", sel, prio)
		_hb.draw_string(font, Vector2(r.position.x + 14.0 + skew, ty), blade_label, HORIZONTAL_ALIGNMENT_LEFT, -1, f_size, label_col if sel else bone)
		var vt: String = _p5_value_text(i)
		if not vt.is_empty():
			_draw_p5_pill(Rect2(r.position + Vector2(0.0, r.size.y * 0.5), Vector2(r.size.x, r.size.y * 0.46)) if tall else r, vt, f_size, sel, 0.85 if tall else 0.38)
	# The footer only paints when the auto-fit left room for it; a blade never
	# loses a pixel of its own touch target to chrome.
	var last_r: Rect2 = _p5_row_rect(items.size() - 1)
	if last_r.size != Vector2.ZERO and vp.y - last_r.end.y >= 14.0:
		var pnames: Array = fp_mod.get("POSE_NAMES")
		_hb.draw_string(font, Vector2(last_r.position.x, vp.y - 4.0), "MIND_EYE // " + str(pnames[pi]) + "  •  tap a blade once", HORIZONTAL_ALIGNMENT_RIGHT, last_r.size.x, 10, Color(bone, 0.75)) # the build label has the left corner

# Right-aligned skewed value badge: ON is crimson, OFF is hollow, modes are bone.
func _draw_p5_pill(row: Rect2, text: String, row_px: int, selected: bool, share: float) -> void:
	var font: Font = ThemeDB.fallback_font
	var px: int = maxi(9, row_px - 2)
	var max_w: float = row.size.x * share
	var text_w: float = minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, max_w - 16.0)
	var pill_w: float = maxf(text_w + 16.0, 40.0)
	var pill_h: float = minf(row.size.y - 8.0, float(px) + 10.0)
	var at := Vector2(row.end.x - pill_w - 12.0, row.position.y + (row.size.y - pill_h) * 0.5)
	var bone := Color(0.96, 0.94, 0.88)
	var ink := Color(0.05, 0.03, 0.05)
	var quad := _ink_quad(at, Vector2(pill_w, pill_h), 5.0)
	var text_col: Color = ink
	if selected:
		_hb.draw_colored_polygon(quad, ink)
		text_col = bone
	elif text == "ON":
		_hb.draw_colored_polygon(quad, Color(0.88, 0.09, 0.13))
		text_col = bone
	elif text == "OFF":
		quad.append(quad[0])
		_hb.draw_polyline(quad, Color(bone, 0.4), 1.5)
		text_col = Color(bone, 0.6)
	else:
		_hb.draw_colored_polygon(quad, Color(bone, 0.92))
	_hb.draw_string(font, Vector2(at.x, at.y + pill_h * 0.5 + float(px) * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, pill_w, px, text_col)


func _tune_float(key: String, default: float) -> float:
	if player and player.data_store:
		return float(player.data_store.tuning_get(key, default))
	return default

func _tune_bool(key: String, default: bool = false) -> bool:
	if player and player.data_store:
		return player.data_store.tuning_bool(key, default)
	return default


var _gate_near: bool = false
var _gate_region: String = ""
var _mana_dry_flash: float = 0.0
var mana_shown: float = 1.0 # TARGET: the bar lies across his feet, so it is there only while he uses it (target_look.gd)
# V11: Ink Cut stroke capture state (fresh-down multi-touch + desktop mouse).
var _ink_cut_pointer_id: int = -1
var _ink_cut_pts: PackedVector2Array = PackedVector2Array()
var _ink_cut_down_visible_ms: float = 0.0
# V11: smoothed Tempo Ribbon display value, lerped toward the live tempo advantage
# each frame so the 3px ribbon glides rather than stutters.
var _tempo_ribbon_display: float = 0.0
var _lock_tap_ms: int = 0

# V11: fresh-down capture for a NEW touch press inside the edge ring while Ink
# Cut is armed and no pointer is yet held. The left-stick hijack guard (pos.x >=
# vp.x * 0.40) keeps the thumb stick from starting a cut; the edge_pad ring keeps
# the cut inside the viewport border so the guide line never lands offscreen.
func _ink_cut_touch_pressed(ev: InputEventScreenTouch) -> void:
	if _ink_cut_pointer_id != -1:
		return
	var _ic: Dictionary = {}
	if combat != null and combat.has_method("get_ink_cut_state"):
		var _st: Variant = combat.get_ink_cut_state()
		if _st is Dictionary:
			_ic = _st
	var armed: bool = bool(_ic.get("capture_armed", false))
	if not armed:
		return
	var pos: Vector2 = ev.position
	var vp: Vector2 = get_viewport_rect().size
	if pos.x < vp.x * 0.40:
		return
	var min_dim: float = minf(vp.x, vp.y)
	var edge_pad: float = maxf(24.0, min_dim * 0.045)
	if pos.x < edge_pad or pos.y < edge_pad or pos.x > vp.x - edge_pad or pos.y > vp.y - edge_pad:
		return
	_ink_cut_pointer_id = ev.index
	_ink_cut_down_visible_ms = float(_ic.get("guide_visible_ms", 0.0))
	_ink_cut_pts = PackedVector2Array([pos])

# V11: append drag points ONLY for the pointer that started the cut, so a second
# finger dragging across the screen can never pollute the stroke.
func _ink_cut_touch_dragged(ev: InputEventScreenDrag) -> void:
	if ev.index == _ink_cut_pointer_id:
		_ink_cut_pts.push_back(ev.position)

# V11: commit strictly on release of the Ink Cut pointer. Computes chord ratio and
	# max perpendicular deviation of the intermediate points, then hands the stroke
	# to combat and clears the capture state.
func _ink_cut_touch_released(ev: InputEventScreenTouch) -> void:
	if ev.index != _ink_cut_pointer_id:
		return
	if _ink_cut_pts.size() < 2:
		_ink_cut_pointer_id = -1
		_ink_cut_pts.clear()
		return
	var start_pt: Vector2 = _ink_cut_pts[0]
	var end_pt: Vector2 = _ink_cut_pts[_ink_cut_pts.size() - 1]
	var chord_len: float = start_pt.distance_to(end_pt)
	var path_len: float = 0.0
	for i in range(1, _ink_cut_pts.size()):
		path_len += _ink_cut_pts[i - 1].distance_to(_ink_cut_pts[i])
	var chord_ratio: float = 0.0
	if path_len >= 1e-3:
		chord_ratio = chord_len / path_len
	var max_perp_px: float = 0.0
	var seg: Vector2 = end_pt - start_pt
	var seg_len_sq: float = seg.length_squared()
	for i in range(1, _ink_cut_pts.size() - 1):
		var p: Vector2 = _ink_cut_pts[i]
		var w: float = clampf(((p - start_pt).dot(seg)) / maxf(seg_len_sq, 0.001), 0.0, 1.0)
		var proj: Vector2 = start_pt + seg * w
		var perp: float = p.distance_to(proj)
		if perp > max_perp_px:
			max_perp_px = perp
	if combat != null and combat.has_method("submit_ink_cut_stroke"):
		combat.submit_ink_cut_stroke(start_pt, end_pt, chord_ratio, max_perp_px, _ink_cut_down_visible_ms)
	_ink_cut_pointer_id = -1
	_ink_cut_pts.clear()

# V11: desktop mirror of the same fresh-down capture/edit/release path, using the
# left mouse button (pointer id -2) so the Ink Cut guide can be tested on desktop.
func _ink_cut_mouse_button(ev: InputEventMouseButton) -> void:
	if ev.button_index != MOUSE_BUTTON_LEFT:
		return
	# A finger owns the stroke: its emulated mouse twin must not dispatch it again.
	if ev.device == InputEvent.DEVICE_ID_EMULATION or _ink_cut_pointer_id >= 0:
		return
	if ev.pressed:
		if _ink_cut_pointer_id != -1:
			return
		var _ic: Dictionary = {}
		if combat != null and combat.has_method("get_ink_cut_state"):
			var _st: Variant = combat.get_ink_cut_state()
			if _st is Dictionary:
				_ic = _st
		var armed: bool = bool(_ic.get("capture_armed", false))
		if not armed:
			return
		var pos: Vector2 = ev.position
		var vp := get_viewport_rect().size
		if pos.x < vp.x * 0.40:
			return
		var min_dim := minf(vp.x, vp.y)
		var edge_pad := maxf(24.0, min_dim * 0.045)
		if pos.x < edge_pad or pos.y < edge_pad or pos.x > vp.x - edge_pad or pos.y > vp.y - edge_pad:
			return
		_ink_cut_pointer_id = -2
		_ink_cut_down_visible_ms = float(_ic.get("guide_visible_ms", 0.0))
		_ink_cut_pts = PackedVector2Array([pos])
	else:
		if _ink_cut_pointer_id == -2:
			_ink_cut_mouse_released()

func _ink_cut_mouse_moved(ev: InputEventMouseMotion) -> void:
	if _ink_cut_pointer_id == -2:
		_ink_cut_pts.push_back(ev.position)

func _ink_cut_mouse_released() -> void:
	if _ink_cut_pts.size() < 2:
		_ink_cut_pointer_id = -1
		_ink_cut_pts.clear()
		return
	var start_pt: Vector2 = _ink_cut_pts[0]
	var end_pt: Vector2 = _ink_cut_pts[_ink_cut_pts.size() - 1]
	var chord_len: float = start_pt.distance_to(end_pt)
	var path_len: float = 0.0
	for i in range(1, _ink_cut_pts.size()):
		path_len += _ink_cut_pts[i - 1].distance_to(_ink_cut_pts[i])
	var chord_ratio: float = 0.0
	if path_len >= 1e-3:
		chord_ratio = chord_len / path_len
	var max_perp_px: float = 0.0
	var seg: Vector2 = end_pt - start_pt
	var seg_len_sq: float = seg.length_squared()
	for i in range(1, _ink_cut_pts.size() - 1):
		var p: Vector2 = _ink_cut_pts[i]
		var w: float = clampf(((p - start_pt).dot(seg)) / maxf(seg_len_sq, 0.001), 0.0, 1.0)
		var proj: Vector2 = start_pt + seg * w
		var perp: float = p.distance_to(proj)
		if perp > max_perp_px:
			max_perp_px = perp
	if combat != null and combat.has_method("submit_ink_cut_stroke"):
		combat.submit_ink_cut_stroke(start_pt, end_pt, chord_ratio, max_perp_px, _ink_cut_down_visible_ms)
	_ink_cut_pointer_id = -1
	_ink_cut_pts.clear()

# --- The touch controls: place, size and opacity come from touch_layout.gd (Settings > BUTTONS changes them) -----------------------------
const TouchLayout := preload("res://touch_layout.gd")
var touch: TouchLayout = TouchLayout.new()
const SignsHud := preload("res://signs_hud.gd")
var signs_hud: SignsHud = null
var _jump_flash_until_ms: int = 0

# Ten times a second and when the window changes: works the layout out again only when the screen, an option, a slider or the player's own
# changes are new.
func sync_touch() -> void:
	if not (player and player.data_store):
		return
	touch.user = player.data_store.touch_layout
	if not touch.update(get_viewport_rect().size, TouchLayout.screen_facts(), player.data_store.tuning_get, {"split": _tune_bool("ab_art_split_buttons", false),
			"pierce": _tune_bool("ab_superdash_dedicated_btn", false), "clustered": _tune_bool("ab_hud_lock_clustered", false), "radar": _tune_bool("hud_minimap_enabled", true), "teach": teaching(), "weapon": player.WeaponMode.offered(player), "sign": combat.HandSigns.allowed(player) and not teaching()}):
		return
	place_touch()

func place_touch() -> void:
	combat._update_dot_positions()
	btn_menu.position = touch.rect("menu").position
	btn_menu.size = touch.rect("menu").size
	for b in _thumb_buttons:
		b.custom_minimum_size.y = touch.thumb()
	if fp_mod != null:
		fp_mod.fit_thumbs(touch)
	queue_redraw()

# Edit mode: every control as it looks in a fight, on a dimmed picture, with what is fixed as faint frames. Gold = picked, red = it would
# lie on something here (let go, it lands beside it).
func _draw_touch_editor() -> void:
	var view: Vector2 = get_viewport_rect().size
	var bone := Color(0.96, 0.94, 0.88)
	_hb.draw_rect(Rect2(Vector2.ZERO, view), Color(0.028, 0.022, 0.034, 0.6))
	_hb.draw_rect(touch.area(), Color(bone, 0.16), false, 1.5)
	for wall in touch.walls():
		_hb.draw_rect(wall, Color(bone, 0.07))
		_hb.draw_string(ThemeDB.fallback_font, Vector2(wall.position.x, wall.get_center().y + 5.0), "HEALTH", HORIZONTAL_ALIGNMENT_CENTER, wall.size.x, 14, Color(bone, 0.4))
	_draw_gesture_pads()
	_draw_view_button()
	_draw_mobile_controls()
	_draw_mobile_button("menu", "MENU", Color(0.72, 0.71, 0.7))
	if touch.has("radar"):
		_hb.fade = touch.alpha("radar")
		_hb.draw_rect(touch.rect("radar"), Color(0.02, 0.02, 0.03, 0.9))
		_hb.draw_rect(touch.rect("radar"), Color(bone, 0.9), false, 2.0)
		_hb.fade = 1.0
	var wrong: String = menu.edit.in_the_way()
	for id in touch.editable():
		var r: Rect2 = touch.rect(id)
		var mine: bool = id == menu.edit.picked
		var col: Color = Color(0.95, 0.15, 0.2) if id == wrong or (mine and wrong != "") else (Color(1.0, 0.82, 0.3) if mine else Color(bone, 0.3))
		if touch.is_round(id):
			_hb.draw_arc(r.get_center(), r.size.x * 0.5, 0.0, TAU, 48, col, 3.5 if mine else 1.5)
		else:
			_hb.draw_rect(r.grow(3.0), col, false, 3.5 if mine else 1.5)
		if touch.kind(id) == "bar":
			_hb.draw_string(ThemeDB.fallback_font, Vector2(r.position.x - 40.0, r.get_center().y + 5.0), str(touch.SPEC[id][0]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 80.0, 14, bone)

func _touch_shows(id: String, on: bool) -> void:
	if on:
		touch.hidden.erase(id)
	else:
		touch.hidden[id] = true

func _mobile_jump_rect() -> Rect2:
	return touch.rect("jump")

# Long press returns to AUTO; the blink needs a redraw on every frame.
func _tick_view_controls() -> void:
	if _view_btn_down_ms >= 0 and Time.get_ticks_msec() - _view_btn_down_ms >= int(player.data_store.tuning_get("cam_btn_hold_s", 0.45) * 1000.0):
		_view_btn_down_ms = -1
		player.set_view_lock(0)
		queue_redraw()
	if camera_zones != null:
		camera_zones.set_outlines(dev_panel != null and dev_panel.visible and tab_container.current_tab == 5)

func _draw_view_button() -> void:
	if not pads_shown():
		return
	if not touch.hidden.has("view"):
		var locked: bool = player.view_lock() != 0
		_draw_disc("view", "FPP" if player.fpp_view_active else "TPP", "LOCKED" if locked else "AUTO", locked)
	if touch.has("weapon"):
		_draw_disc("weapon", "SHEATH" if player.weapon_armed() else "DRAW", str(player.stats.get("weapon", {}).get("word", "")), player.weapon_armed())
	_draw_sign_button()

func _draw_sign_button() -> void:
	if pads_shown() and touch.has("sign"):
		_draw_disc("sign", "SIGNS", "LEAVE" if combat.signs.on else "TWO HANDS", combat.signs.holds_still())

# A round control: ink disc, bone rim, one word, a small second line.
func _draw_disc(id: String, word: String, under: String, hot: bool) -> void:
	var centre: Vector2 = touch.centre(id)
	var radius: float = touch.drawn(id)
	var z: float = touch.zoom(id)
	var bone := Color(0.96, 0.94, 0.88)
	_hb.fade = touch.alpha(id)
	_hb.draw_circle(centre, radius, Color(0.82, 0.09, 0.13, 0.7) if hot else Color(0.04, 0.03, 0.06, 0.58))
	_hb.draw_arc(centre, radius, 0.0, TAU, 40, Color(bone, 0.95), 2.5, true)
	_hb.draw_string(ThemeDB.fallback_font, centre + Vector2(-radius, 1.0 * z), word, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(13.0 * z), bone)
	_hb.draw_string(ThemeDB.fallback_font, centre + Vector2(-radius, 13.0 * z), under, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(8.0 * z), bone)
	_hb.fade = 1.0

func _draw_jump_orb() -> void:
	if not pads_shown():
		return
	var centre: Vector2 = touch.centre("jump")
	var radius: float = touch.drawn("jump")
	var z: float = touch.zoom("jump")
	var bone := Color(0.96, 0.94, 0.88)
	var pressed: bool = Time.get_ticks_msec() < _jump_flash_until_ms
	_hb.fade = touch.alpha("jump")
	_hb.draw_circle(centre, radius, Color(0.82, 0.09, 0.13, 0.75) if pressed else Color(0.04, 0.03, 0.06, 0.58))
	_hb.draw_arc(centre, radius, 0.0, TAU, 40, Color(bone, 0.95), 2.5, true)
	_hb.draw_arc(centre, radius - 4.0, 0.0, TAU, 40, Color(0.88, 0.11, 0.15, 0.85), 1.5, true)
	_hb.draw_polyline(PackedVector2Array([centre + Vector2(-11.0, -1.0) * z, centre + Vector2(0.0, -13.0) * z, centre + Vector2(11.0, -1.0) * z]), bone, 3.5, true)
	_hb.draw_string(ThemeDB.fallback_font, centre + Vector2(-radius, 15.0 * z), "JUMP", HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(9.0 * z), bone)
	if _tune_bool("ab_jump_air_step", false):
		_hb.draw_circle(centre + Vector2(radius, -radius) * 0.7, 4.0, bone)
	_hb.fade = 1.0

# The round ATK pad is the one attack surface; this is what answers a touch around it (more while it is open).
func _mobile_atk_rect() -> Rect2:
	if combat.is_right_dot_active or combat.right_dot_pinned:
		return Rect2(combat.right_dot_pos - Vector2.ONE * combat.right_dot_expanded_r, Vector2.ONE * combat.right_dot_expanded_r * 2.0)
	return touch.rect("atk")

func _mobile_lock_rect() -> Rect2:
	return touch.rect("lock")

func _draw_mobile_button(id: String, text: String, col: Color) -> void:
	if not touch.has(id) or not pads_shown():
		return
	var r: Rect2 = touch.rect(id)
	var px: int = int(clampf(r.size.y * 0.22, 12.0, 26.0))
	_hb.fade = touch.alpha(id)
	_hb.draw_rect(r, Color(0.05, 0.05, 0.08, 0.72))
	_hb.draw_rect(r, col, false, 2.5)
	_hb.draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 4.0, r.get_center().y + float(px) * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8.0, px, col)
	_hb.fade = 1.0

func _draw_mobile_controls() -> void:
	if not player:
		return
	drawn_hud_layers["touch_controls"] = pads_shown()
	var font := ThemeDB.fallback_font
	_draw_jump_orb()
	# No square ATK box and no DASH box: the circular Gesture ATK pad above is the
	# single unified attack surface (tap / swipe / feint) and DASH lives in the
	# left-thumb flick. PIERCE exists only while its A/B switch is ON.
	_draw_mobile_button("pierce", "PIERCE", Color(0.95, 0.35, 0.2))
	_draw_mobile_button("lock", "LOCK", Color(0.95, 0.2, 0.25) if player.is_locked_on else Color(0.72, 0.71, 0.7))
	var bar: Rect2 = touch.rect("mana")
	_hb.fade = touch.alpha("mana") * mana_shown
	_hb.draw_rect(bar, Color(0.05, 0.05, 0.08, 0.9))
	var mana_ratio := 0.0
	if player.max_mana > 0.0:
		mana_ratio = clampf(player.mana / player.max_mana, 0.0, 1.0)
	_hb.draw_rect(Rect2(bar.position + Vector2(2.0, 2.0), Vector2((bar.size.x - 4.0) * mana_ratio, bar.size.y - 4.0)), Color(0.9, 0.18, 0.25))
	for thr in [0.2, 0.5, 1.0]:
		var tx: float = bar.position.x + bar.size.x * thr
		_hb.draw_line(Vector2(tx, bar.position.y), Vector2(tx, bar.end.y), Color(0.96, 0.94, 0.88, 0.7), 1.5)
	if mana_ratio < 0.2 and _mana_dry_flash > 0.0:
		_hb.draw_string(font, Vector2(bar.position.x, bar.position.y - 6.0), "MANA DRY", HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 11, Color(1.0, 0.3, 0.3, _mana_dry_flash))
	_hb.fade = 1.0
	_draw_mobile_button("cleave", "CLEAVE", Color(0.85, 0.18, 0.22))
	_draw_mobile_button("awaken", "AWAKEN", Color(0.95, 0.72, 0.2))
	var art_col := Color(0.6, 0.6, 0.63)
	if mana_ratio >= 1.0:
		art_col = Color(0.95, 0.72, 0.2)
	elif mana_ratio >= 0.5:
		art_col = Color(0.95, 0.25, 0.3)
	_draw_mobile_button("art", "ART", art_col)

func _draw_gate_prompt() -> void:
	if not _gate_near:
		return
	drawn_hud_layers["gate_prompt"] = true
	var r: Rect2 = touch.rect("gate")
	var font := ThemeDB.fallback_font
	_hb.draw_rect(r, Color(0.05, 0.05, 0.08, 0.92))
	_hb.draw_rect(r, Color(1.0, 0.82, 0.24), false, 2.0)
	var region := _gate_region
	if region.is_empty():
		region = "REGION"
	_hb.draw_string(font, r.position + Vector2(10.0, r.size.y * 0.65), ("[ ENTER GATE: %s ]" % region) if fingers else "[ %s: GATE TO %s ]" % [Keys.key_name(Keys.key_of(player.data_store.key_binds, "gate")), region], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, 13, Color(1.0, 0.82, 0.24))

func _draw_minimap(_snap: Dictionary) -> void:
	drawn_hud_layers["minimap"] = true
	var size_px: float = touch.rect("radar").size.x
	var origin: Vector2 = touch.rect("radar").position
	var center := origin + Vector2(size_px * 0.5, size_px * 0.5)
	_hb.fade = touch.alpha("radar")
	_hb.draw_rect(Rect2(origin, Vector2(size_px, size_px)), Color(0.02, 0.02, 0.03, 0.95))
	_hb.draw_rect(Rect2(origin, Vector2(size_px, size_px)), Color(0.96, 0.94, 0.88, 0.9), false, 2.0)
	var radius_m: float = player.arena_radius()
	var scale_px := (size_px * 0.5 - 6.0) / radius_m
	_hb.draw_arc(center, size_px * 0.5 - 4.0, 0.0, TAU, 48, Color(0.96, 0.94, 0.88, 0.5), 1.5)
	_hb.draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -8.0), center + Vector2(6.0, 6.0), center + Vector2(-6.0, 6.0)]), Color(0.96, 0.94, 0.88))
	var glinting := false
	if combat and combat.has_method("is_ai_counter_glinting"):
		glinting = bool(combat.call("is_ai_counter_glinting"))
	if combat:
		for t in combat.target_stats.keys():
			if t is Node3D:
				var td := t as Node3D
				var rel := td.global_position - player.global_position
				var px := center.x + rel.x * scale_px
				var py := center.y + rel.z * scale_px
				if Vector2(px, py).distance_to(center) <= size_px * 0.5 - 4.0:
					var col := Color(1.0, 0.82, 0.24) if glinting else Color(0.9, 0.15, 0.2)
					_hb.draw_colored_polygon(PackedVector2Array([Vector2(px, py - 5.0), Vector2(px + 5.0, py), Vector2(px, py + 5.0), Vector2(px - 5.0, py)]), col)
	if player and player.dash_vfx:
		for pillar in player.dash_vfx.destructible_pillars:
			if not bool(pillar.get("intact", true)):
				continue
			var ppos: Vector3 = pillar["pos"]
			var rel := ppos - player.global_position
			var px := center.x + rel.x * scale_px
			var py := center.y + rel.z * scale_px
			if Vector2(px, py).distance_to(center) <= size_px * 0.5 - 4.0:
				_hb.draw_circle(Vector2(px, py), 2.0, Color(0.6, 0.6, 0.6, 0.8))
		for gate in player.dash_vfx.shortcut_gates:
			if gate is Dictionary:
				var gpos: Vector3 = (gate as Dictionary).get("pos", Vector3.ZERO)
				var rel := gpos - player.global_position
				var px := center.x + rel.x * scale_px
				var py := center.y + rel.z * scale_px
				if Vector2(px, py).distance_to(center) <= size_px * 0.5 - 4.0:
					_hb.draw_circle(Vector2(px, py), 2.5, Color(1.0, 0.82, 0.24))
	_hb.fade = 1.0

# The buttons answer when they are pressed (the pads are not here: gesture_combat.gd owns their fingers from press to lift).
func _handle_mobile_touch_pressed(pos: Vector2) -> void:
	if player == null or combat == null or combat.is_point_in_tuner(pos):
		return
	if combat.signs.holds_still() and touch.button_at(pos) != "sign":
		return
	match touch.button_at(pos):
		"skip":
			teach.skip()
		"gate":
			player.confirm_shortcut_gate_travel()
			_gate_near = false
		"view":
			_view_btn_down_ms = Time.get_ticks_msec()
		"jump":
			_jump_flash_until_ms = Time.get_ticks_msec() + 140
			queue_redraw()
			player.request_jump()
		"weapon":
			player.toggle_weapon()
			queue_redraw()
		"sign":
			combat.signs.toggle(combat)
			queue_redraw()
		"lock":
			var now: int = Time.get_ticks_msec()
			player.toggle_lock_on(now - _lock_tap_ms < 280)
			_lock_tap_ms = now
		"pierce":
			player.trigger_superdash_pierce()
		"cleave":
			combat.trigger_resonance_cleave()
		"awaken":
			combat.trigger_eclipse_awakening()
		"art":
			if player.mana < player.max_mana * 0.2:
				_mana_dry_flash = 0.7
			combat.trigger_smart_art()

func _handle_mobile_touch_released(pos: Vector2) -> void:
	if _view_btn_down_ms >= 0 and touch.answers("view", pos):
		_view_btn_down_ms = -1
		player.tap_view_button()
		queue_redraw()
