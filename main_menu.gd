extends Control

# Block U: title / main menu, fighter select, arena select, settings. One Control inside the DevStudio HUD (no CanvasLayer,
# no second viewport, no post-processing). It extends what exists: the pause menu's colours and draw batcher, the live player
# model as the only 3D fighter on screen, travel_to_region() for the arena, the Custom Room popup for PvP, the roster slot
# sliders (vrm_model / vrm_rival_model) for the choice, the profile for remembering it.
# DevStudio owns it: _input() hands it every touch first, go_back() is the Android back button / Esc.

const Device := preload("res://device.gd")
const HudBatch := preload("res://hud_batch.gd")
const Keys := preload("res://keys.gd")
const RosterInfo := preload("res://roster_info.gd")
const TouchEdit := preload("res://touch_edit.gd")
const TouchLayout := preload("res://touch_layout.gd")

enum Page { NONE, MAIN, PLAYER, RIVAL, ARENA, SETTINGS, ROOM, QUIT, COMPARE, LAYOUT, WELCOME, FEEDBACK, LEVEL, BONUS, RUN_END, KEYS, MOVES }

const INK: Color = Color(0.028, 0.022, 0.034)
const BONE: Color = Color(0.93, 0.90, 0.83)
const BONE_DIM: Color = Color(0.58, 0.55, 0.51)
const CRIMSON: Color = Color(0.88, 0.09, 0.13)
const ARENAS: Array = [["INK CATHEDRAL", "Pillars, window light, a black floor"], ["MEGASTRUCTURE", "Endless steel, cold haze"], ["GOTHIC ECLIPSE", "Red sky over shallow water"]]
const STANCE: String = "fist_idle"    # the guard he fights in

var studio: Control = null
var player: Node3D = null
var combat: Node = null
var page: int = Page.NONE
var intent: String = "fight"          # "fight" | "training" | "pvp" | "run"
var pick_level: String = "normal"     # of the five-fight run
var pick_player: int = 1
var pick_rival: int = 0               # 0 = random
var pick_arena: int = 0
var shown_slot: int = -1              # fighter the live model shows now

var _hb: HudBatch = HudBatch.new()
var _buttons: Array[Dictionary] = []  # {rect, id, text, kind, on}
var _pressed_id: String = ""
var _finger: int = -1
var _cam: Camera3D = null
var _textures: Dictionary = {}
var _want_slot: int = -1
var _want_left: float = 0.0
var _fade: float = 0.0
var _clock: float = 0.0
var _ai_before: int = -1
var _stage_wait: int = -1             # frames until the clear spot is looked for (after an arena load), -1 = found
var _twin: Node3D = null              # the second fighter of COMPARE LOOKS
var _twin_bones: Array[Skeleton3D] = []   # [live, twin]
var _twin_meshes: Array = []          # [live mesh, twin mesh] pairs
var _flip_left: float = 0.0
var _flip_v2: bool = false
var _last_view: Vector2 = Vector2.ZERO
var _last_insets: Vector4 = Vector4.ZERO
var edit: TouchEdit = TouchEdit.new()     # Page.LAYOUT: where the fight's buttons are
var _panel: Rect2 = Rect2()               # its tools

func setup(p_studio: Control) -> void:
	studio = p_studio
	player = studio.player
	combat = studio.combat
	name = "MainMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

func is_open() -> bool:
	return page != Page.NONE

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback)

# --- Opening and closing -------------------------------------------------------------------------------------------

func open(to: int = Page.MAIN) -> void:
	if player == null or combat == null:
		return
	var ds: Node = player.data_store
	if not is_open():
		_end_mode()
		pick_player = int(round(ds.tuning_get("vrm_model", 0.0)))
		if not RosterInfo.can_pick(pick_player, _bosses()):
			pick_player = RosterInfo.pick_slots(_bosses())[0] if not RosterInfo.pick_slots(_bosses()).is_empty() else 0
		pick_rival = 0 if ds.tuning_bool("menu_rival_random", true) else int(round(ds.tuning_get("vrm_rival_model", 0.0)))
		if pick_rival > 0 and not RosterInfo.can_pick(pick_rival, _bosses()):
			pick_rival = 0
		pick_arena = clampi(int(round(ds.tuning_get("menu_arena", 0.0))), 0, ARENAS.size() - 1)
		if get_tree().paused:
			studio._set_paused(false)
		if studio.boss_rush_active:
			studio.abort_boss_rush()
		if studio.run != null and studio.run.on and to != Page.BONUS: # left on the way: the run is over
			studio.run.stop()
		if not studio.fp_mod.is_p2p_connected:
			combat.reset_duel()
			player.global_position = Vector3(0.0, 0.9, 0.0)
		player.velocity = Vector3.ZERO
		player.p5_camera_override = true
		player.play_character_anim(STANCE)
		_show_rival(false)
		_stage_wait = 3
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		ds.tuning["fighter_model"] = 1.0
		if _cam == null:
			_cam = Camera3D.new()
			_cam.name = "MenuCamera"
			_cam.far = 300.0
			_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			player.get_parent().add_child(_cam)
		_cam.make_current()
		visible = true
	_go(to)

func _go(to: int) -> void:
	_drop_twin()
	page = to
	_pressed_id = ""
	_finger = -1
	_fade = 1.0
	_last_view = Vector2.ZERO # rebuild the buttons
	match page:
		Page.RIVAL:
			_preview(pick_rival if pick_rival > 0 else pick_player, true)
		Page.NONE:
			pass
		_:
			_preview(pick_player, true)
	if page == Page.COMPARE:
		_make_twin()
	if page == Page.LAYOUT:
		studio.sync_touch()
		edit.start(studio.touch)
		edit.step = _tune("touch_step", 0.1)
	_repaint()

# The HUD node paints the fight's buttons under the menu while they are being moved.
func _repaint() -> void:
	queue_redraw()
	studio.queue_redraw()

# Leaves the menu for the arena; the caller has set the fight up.
func close() -> void:
	if not is_open():
		return
	_drop_twin()
	page = Page.NONE
	visible = false
	_buttons.clear()
	_show_rival(true)
	player.p5_camera_override = false
	player.camera.make_current()
	if player.is_desktop_pc():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	studio.queue_redraw()

# One live 3D fighter in the menus: the rival is hidden and stops animating.
func _show_rival(on: bool) -> void:
	for t in combat.target_stats.keys():
		if is_instance_valid(t) and t is Node3D:
			(t as Node3D).visible = on
			(t as Node3D).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED

# Training changes two rules for its own fight; every way out gives them back (and no save made in it stores them). Same for the lesson.
func _end_mode() -> void:
	studio.teach.stop()
	player.data_store.give_back()
	if _ai_before >= 0:
		combat.ai_mode = _ai_before
		_ai_before = -1

# --- The live fighter ----------------------------------------------------------------------------------------------

# now = false waits for menu_swap_s, so running a finger over the grid does not load every fighter on the way.
func _preview(slot: int, now: bool) -> void:
	if slot <= 0 or not RosterInfo.is_built(slot):
		return
	_want_slot = slot
	_want_left = 0.0 if now else _tune("menu_swap_s", 0.12)
	if now:
		_swap_now()

func _swap_now() -> void:
	var slot: int = _want_slot
	_want_slot = -1
	if slot <= 0 or slot == shown_slot and str(player.active_model_path) == player._resolve_model_path(str(RosterInfo.of(slot)["path"])):
		return
	_wear(slot)

func _wear(slot: int) -> void:
	player.data_store.tuning["vrm_model"] = float(slot)
	player.swap_custom_model(player.requested_model_path if player.requested_model_path != "" else "res://models/hero.glb")
	if is_open():
		player.play_character_anim(STANCE)
	shown_slot = slot

# --- COMPARE LOOKS: the chosen fighter twice, same pose and light, Current left, Ink v2 right -------------------------------

func _v2() -> bool:
	return player.data_store.tuning_bool("ink_v2", false)

func _own_mode() -> int:
	return 1 if player.data_store.tuning_bool("ink_comic", false) else 0

# The live fighter keeps the look the game wears; his copy gets the other one.
func _make_twin() -> void:
	_flip_left = _tune("menu_compare_flip_s", 1.6)
	_flip_v2 = false
	_twin = (player.custom_model_root as Node3D).duplicate(Node.DUPLICATE_USE_INSTANTIATION) as Node3D
	_twin.name = "CompareTwin"
	_twin.process_mode = Node.PROCESS_MODE_DISABLED # his bones follow the live fighter's, nothing of his own runs
	player.tilt_pivot.add_child(_twin)
	_twin_bones = [player.active_skeleton, _twin.get_node_or_null(player.custom_model_root.get_path_to(player.active_skeleton)) as Skeleton3D]
	_twin_meshes.clear()
	for node in player.custom_model_root.find_children("*", "MeshInstance3D", true, false):
		var other := _twin.get_node_or_null(player.custom_model_root.get_path_to(node)) as MeshInstance3D
		if other == null:
			continue
		var mi := node as MeshInstance3D
		for s in range(mi.get_surface_override_material_count()):
			other.set_surface_override_material(s, mi.get_surface_override_material(s))
		_twin_meshes.append([mi, other])
	player.dress_in_look(_twin, _own_mode() if _v2() else 2, studio.look_director.ink_values())
	_tick_twin(0.0)

func _drop_twin() -> void:
	if _twin != null and is_instance_valid(_twin):
		_twin.free()
	_twin = null
	_twin_bones.clear()
	_twin_meshes.clear()
	if player.custom_model_root != null:
		(player.custom_model_root as Node3D).visible = true

const TWIN_PARAMS: Array[String] = ["expr", "look", "fighter_key", "fighter_ramp", "char_rim", "char_outline"]

func _tick_twin(dt: float) -> void:
	if _twin == null or player.custom_model_root == null:
		return
	var live: Node3D = player.custom_model_root
	var flip: bool = player.data_store.tuning_bool("menu_compare_flip", false)
	if flip:
		_flip_left -= dt
		if _flip_left <= 0.0:
			_flip_left = _tune("menu_compare_flip_s", 1.6)
			_flip_v2 = not _flip_v2
			queue_redraw()
	live.visible = not flip or _flip_v2 == _v2()
	_twin.visible = not flip or _flip_v2 != _v2()
	# Beside him on the screen: Ink v2 always on the right.
	var gap: float = 0.0 if flip else _tune("menu_compare_gap", 1.7) * (-1.0 if _v2() else 1.0)
	_twin.global_transform = live.global_transform
	_twin.global_position += _cam.global_basis.x * gap
	var from: Skeleton3D = _twin_bones[0]
	var to: Skeleton3D = _twin_bones[1]
	if from != null and to != null:
		for b in range(from.get_bone_count()):
			to.set_bone_pose(b, from.get_bone_pose(b))
	for pair in _twin_meshes:
		var a: MeshInstance3D = pair[0]
		var c: MeshInstance3D = pair[1]
		c.visible = a.visible
		for key in TWIN_PARAMS:
			var v: Variant = a.get_instance_shader_parameter(key)
			if v != null:
				c.set_instance_shader_parameter(key, v)
		for s in range(a.get_surface_override_material_count()):
			var m := a.get_surface_override_material(s) as ShaderMaterial
			var n := c.get_surface_override_material(s) as ShaderMaterial
			if m != null and n != null and m != n:
				n.set_shader_parameter("head_forward", m.get_shader_parameter("head_forward"))
				n.set_shader_parameter("head_right", m.get_shader_parameter("head_right"))

# A spot in this arena with nothing between the fighter and the camera: the middle first, then rings round it.
func _find_stage() -> void:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var reach: float = maxf(_tune("menu_cam_dist", 3.6), _tune("menu_select_dist", 4.6)) + 0.6
	for ring in [0.0, 6.0, 10.0, 14.0]:
		for k in range(1 if ring == 0.0 else 8):
			var spot: Vector3 = Vector3(0.0, 0.9, 0.0) + Vector3(sin(TAU * float(k) / 8.0), 0.0, cos(TAU * float(k) / 8.0)) * float(ring)
			for turn in range(12):
				if _clear(space, spot, TAU * float(turn) / 12.0, reach):
					player.global_position = spot
					player.visual_root.rotation.y = TAU * float(turn) / 12.0
					player.reset_physics_interpolation()
					return

func _clear(space: PhysicsDirectSpaceState3D, spot: Vector3, yaw: float, reach: float) -> bool:
	var toward: Vector3 = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, yaw + deg_to_rad(_tune("menu_cam_yaw", 16.0)))
	var side: Vector3 = toward.cross(Vector3.UP)
	for from in [Vector3(0.0, -0.5, 0.0), Vector3(0.0, 0.2, 0.0), Vector3(0.0, 0.9, 0.0)]:
		for off in [-1.1, -0.4, 0.4, 1.1]:
			# Both ways: a ray that starts inside a block does not see it.
			var a: Vector3 = spot + from + side * float(off) - toward * 0.8
			var b: Vector3 = spot + Vector3(0.0, from.y * 0.4, 0.0) + side * float(off) * 0.6 + toward * reach
			for pair in [[a, b], [b, a]]:
				var q := PhysicsRayQueryParameters3D.create(pair[0], pair[1])
				q.exclude = [player.get_rid()]
				q.hit_from_inside = true
				if not space.intersect_ray(q).is_empty():
					return false
	return true

func _place_camera() -> void:
	if _cam == null:
		return
	var view: Vector2 = _view()
	var feet: Vector3 = player.global_position
	if player.custom_model_root != null:
		feet.y = player.custom_model_root.global_position.y
	var ahead: Vector3 = -player.tilt_pivot.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized().rotated(Vector3.UP, deg_to_rad(_tune("menu_cam_yaw", 16.0)))
	var close_up: bool = page in [Page.MAIN, Page.QUIT, Page.SETTINGS, Page.WELCOME, Page.FEEDBACK, Page.KEYS, Page.MOVES]
	var dist: float = _tune("menu_cam_dist", 3.6) if close_up else _tune("menu_select_dist", 4.6)
	_cam.fov = 32.0
	var aim_y: float = 1.12 if close_up else 0.98
	_cam.global_position = feet + ahead * dist + Vector3.UP * (aim_y - 0.12)
	_cam.look_at(feet + Vector3.UP * aim_y, Vector3.UP)
	if page == Page.COMPARE:
		dist = _tune("menu_compare_dist", 5.0)
		_cam.global_position = feet + ahead * dist + Vector3.UP * 0.86
		_cam.look_at(feet + Vector3.UP * 0.96, Vector3.UP)
		_cam.h_offset = 0.0 if player.data_store.tuning_bool("menu_compare_flip", false) else _tune("menu_compare_gap", 1.7) * (-0.5 if _v2() else 0.5)
		return
	if page == Page.LAYOUT: # alone in the middle, small, as in a fight
		_cam.h_offset = 0.0
		return
	# The fighter stands right of the middle, beside the text.
	var wide: float = 2.0 * dist * tan(deg_to_rad(_cam.fov * 0.5)) * view.x / maxf(1.0, view.y)
	_cam.h_offset = -wide * (0.3 if page in [Page.SETTINGS, Page.FEEDBACK] else (0.2 if close_up else 0.255))

func _process(delta: float) -> void:
	if not is_open():
		return
	var dt: float = minf(delta, 0.1)
	_clock += dt
	if _want_slot > 0:
		_want_left -= dt
		if _want_left <= 0.0:
			_swap_now()
			queue_redraw()
	if _fade > 0.0:
		_fade = maxf(0.0, _fade - dt / maxf(0.01, _tune("menu_fade_s", 0.18)))
		queue_redraw()
	if _stage_wait >= 0 and not studio.arena_loading():
		_stage_wait -= 1
		if _stage_wait < 0:
			_find_stage()
	_place_camera()
	_tick_twin(dt)
	if not _cam.is_current():
		_cam.make_current()
	if page == Page.ROOM and not studio.fp_mod.pvp_modal.visible and not studio.fp_mod.is_p2p_connected:
		_go(Page.PLAYER) # the room popup was closed without a link
	if _view() != _last_view or _insets() != _last_insets:
		_layout()
		queue_redraw()

# --- Flow ----------------------------------------------------------------------------------------------------------

# Android back / Esc. Always does something sensible, never quits without asking.
func back() -> void:
	match page:
		Page.MAIN:
			if not Device.ios():
				_go(Page.QUIT)
		Page.WELCOME:
			act("teach_skip")
		Page.QUIT, Page.SETTINGS:
			_go(Page.MAIN)
		Page.PLAYER:
			if studio.fp_mod.is_p2p_connected:
				studio.fp_mod.disconnect_p2p()
			_go(Page.MAIN)
		Page.LAYOUT, Page.FEEDBACK, Page.KEYS, Page.MOVES:
			_waits_for = ""
			_go(Page.SETTINGS)
		Page.RIVAL, Page.COMPARE, Page.LEVEL:
			_go(Page.PLAYER)
		Page.BONUS:
			pass # a slip of the thumb must not end a run: he picks, or leaves over MAIN MENU
		Page.RUN_END:
			_go(Page.MAIN)
		Page.ARENA:
			_go(Page.RIVAL)
		Page.ROOM:
			studio.fp_mod.pvp_modal.visible = false
			studio.fp_mod.disconnect_p2p()
			_go(Page.PLAYER)

func act(id: String) -> void:
	var ds: Node = player.data_store
	if id.begins_with("slot:"):
		var slot: int = int(id.get_slice(":", 1))
		if not RosterInfo.can_pick(slot, _bosses()):
			return
		if page == Page.RIVAL:
			pick_rival = slot
		else:
			pick_player = slot
		_preview(slot, false)
		_layout()
		queue_redraw()
		return
	if id.begins_with("arena:"):
		pick_arena = int(id.get_slice(":", 1))
		if studio.region_idx != pick_arena:
			studio.travel_to_region(pick_arena)
			_show_rival(false)
			_stage_wait = 3
		_layout()
		queue_redraw()
		return
	if id.begins_with("key:"):
		_waits_for = id.get_slice(":", 1)
		_key_note = ""
		refresh()
		return
	if id.begins_with("level:"):
		pick_level = id.get_slice(":", 1)
		_layout()
		queue_redraw()
		return
	if id.begins_with("bonus:"):
		close()
		studio.run.take(id.get_slice(":", 1))
		return
	if page == Page.LAYOUT and edit.act(id):
		_edited()
		return
	match id:
		"teach", "teach_skip":
			if not ds.tuning_bool("teach_seen", false): # offered once; after that it waits in the main menu
				ds.tuning["teach_seen"] = true
				_save()
			if id == "teach_skip":
				_go(Page.MAIN)
				return
			close()
			studio.teach.start()
		"touch_edit":
			_go(Page.LAYOUT)
		"keys":
			_waits_for = ""
			_key_note = ""
			_go(Page.KEYS)
		"keys_reset":
			_waits_for = ""
			_key_note = "ALL KEYS AS THEY WERE"
			ds.key_binds = {}
			_keys_changed()
		"set_screen":
			studio.set_fullscreen(not studio.is_fullscreen())
			_setting_changed()
		"feedback":
			_copied = false
			_go(Page.FEEDBACK)
		"feedback_copy":
			DisplayServer.clipboard_set("\n".join(studio.feedback.lines(_tier_name())))
			_copied = true
			_layout()
			queue_redraw()
		"feedback_open":
			var link: String = studio.feedback.link()
			if link != "":
				OS.shell_open(link)
		"fight", "training", "pvp", "run":
			intent = id
			_go(Page.PLAYER)
		"settings":
			_go(Page.SETTINGS)
		"run_again":
			start_run()
		"run_leave":
			studio.run.stop()
			_go(Page.MAIN)
		"run_fighter":
			intent = "run"
			_go(Page.PLAYER)
		"quit":
			_go(Page.QUIT)
		"quit_yes":
			get_tree().quit()
		"back":
			back()
		"random":
			pick_rival = 0
			_layout()
			queue_redraw()
		"next":
			_next()
		"set_quality":
			studio._cycle_quality_tier()
			_setting_changed()
		"set_fps":
			studio._cycle_fps()
			_setting_changed()
		"compare":
			_go(Page.COMPARE)
		"look_current", "look_v2":
			studio.set_look(id == "look_v2")
			_go(Page.COMPARE)
		"set_look":
			studio.set_look(not _v2())
			_setting_changed()
		"set_haptics":
			ds.tuning["haptics_enabled"] = not ds.tuning_bool("haptics_enabled", true)
			player.vibrate("heavy") # felt at once when it was switched on
			_setting_changed()
		"set_sparkle": # none, few, more, all
			var have: float = ds.tuning_get("fx_sparkle", 0.35)
			var steps: Array = [0.35, 0.7, 1.0].filter(func(v: float) -> bool: return v > have + 0.01)
			ds.tuning["fx_sparkle"] = steps[0] if not steps.is_empty() else 0.0
			_setting_changed()
		"set_motion": # smooth, or held drawings (the drawn fighters also keep their drawing until the lens has walked 15 degrees)
			var held: bool = ds.tuning_get("motion_fps", 60.0) > 24.0
			ds.tuning["motion_fps"] = 24.0 if held else 60.0
			ds.tuning["look4_hold"] = 15.0 if held else 0.0
			ds.tuning["look4_timing"] = 0.0 if held else 1.0
			_setting_changed()
		"set_gore": # clean, ink, blood, full
			var gore: RefCounted = player.fight_director.gore
			ds.tuning["gore"] = gore.STEPS[(gore.step_of(ds.tuning_get("gore", 0.35)) + 1) % gore.STEPS.size()]
			_setting_changed()
		"moves":
			_go(Page.MOVES)
		"set_moves": # steps by swipes, fakes up and down, the fight in the air, and the drawn moves for all fighters
			var fresh: bool = not new_moves(ds)
			for key in NEW_MOVES:
				ds.tuning[key] = fresh
			_setting_changed()
		"set_fighters": # drawn in the drawn country only, drawn everywhere, nowhere (sprite_lab/look4.gd)
			var all: bool = ds.tuning_bool("look4", false)
			var there: bool = ds.tuning_bool("look4_land", true)
			ds.tuning["look4"] = there and not all
			ds.tuning["look4_land"] = not all
			_setting_changed()
		"set_signs": # the casting mode (hand_signs.gd)
			ds.tuning["hand_signs"] = not ds.tuning_bool("hand_signs", true)
			_setting_changed()
		"set_flash":
			ds.tuning["reduce_flash"] = not ds.tuning_bool("reduce_flash", false)
			_setting_changed()
		"set_sfx", "set_music":
			var key: String = "sfx_volume" if id == "set_sfx" else "music_volume"
			ds.tuning[key] = next_volume(ds.tuning_get(key, 0.75))
			player._push_fx_budget()
			if id == "set_sfx":
				player.dash_vfx.play_sfx("punch_light")
			_setting_changed()
		"set_all":
			studio._toggle_dev_panel()
			studio._select_tab(7)

# --- Keys (a keyboard is there) ------------------------------------------------------------------------------------------------

var _waits_for: String = "" # the action whose new key is awaited
var _key_note: String = ""

func _keys_changed() -> void:
	player._register_input_actions()
	_setting_changed()

# True = this event is the key the page is waiting for. Esc leaves everything as it was.
func take_key(event: InputEvent) -> bool:
	if page != Page.KEYS or _waits_for == "" or not (event is InputEventKey):
		return false
	var key: InputEventKey = event
	if not key.pressed or key.echo:
		return true
	var id: String = _waits_for
	var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if KEY_ESCAPE in [key.keycode, key.physical_keycode]:
		_waits_for = ""
		_key_note = ""
	else:
		var other: String = Keys.give(player.data_store.key_binds, id, code)
		if other == "fixed":
			_key_note = "%s IS TAKEN BY THE GAME ITSELF, PRESS ANOTHER" % Keys.key_name(code)
		else:
			_waits_for = ""
			_key_note = "%s: %s" % [Keys.title(id), Keys.key_name(code)]
			if other != "":
				_key_note += ".   %s: %s" % [Keys.title(other), Keys.key_name(Keys.key_of(player.data_store.key_binds, other))]
			_click()
			_keys_changed()
	refresh()
	return true

func refresh() -> void:
	if is_open():
		_layout()
		queue_redraw()

func _has_keyboard() -> bool:
	return (player.is_desktop_pc() and TouchLayout.pretend.is_empty()) or not studio.fingers

var _copied: bool = false # the feedback lines are on the clipboard

func _tier_name() -> String:
	return str(player.data_store.tier_label(player.data_store.quality_tier_index()))

# Off, 25, 50, 75, 100 %, and round again.
const NEW_MOVES: Array[String] = ["swipe_steps", "level_fakes", "air_fight", "moves_for_all"]

# name, with the thumbs, at a keyboard
const MOVE_LIST: Array = [
	["STEP BACK", "left thumb flicks back: once a step, twice a dash, three times a leap", "{dash} + {move_back}: once a step, twice a dash, three times a leap"],
	["RUN ON", "left thumb flicks ahead: he runs by himself up to the rival", "{dash} + {move_forward}"],
	["TURN ROUND", "left thumb out and straight back again", "{turn}, once more: back to the rival"],
	["FAKE HIGH, HIT LOW", "ATK: half a swipe up, then back down", "{move_forward} + {feint}"],
	["FAKE LOW, HIT HIGH", "ATK: half a swipe down, then back up", "{move_back} + {feint}"],
	["FAKE, THEN THE ELBOW", "ATK: half a swipe to a side, then back", "{feint}, or {move_left} / {move_right} + {feint}"],
	["UP AFTER HIM", "he flies: jump, or tap ATK", "he flies: {jump} or {attack}"],
	["FIGHT IN THE AIR", "tap ATK four times. Swipe down: into the floor, up: higher, aside: away", "{attack} four times. {heavy}: into the floor, with a run key: up, aside"],
	["KICK OUT OF THE AIR", "jump, then tap ATK", "{jump}, then {attack}"],
	["GRAB", "rest on ATK, push up. Then pull: throw, tap: knee", "{grab}, then {move_left} / {move_right} / {move_forward} + {grab}: throw, {attack}: knee"]]

static func new_moves(ds: Node) -> bool:
	return NEW_MOVES.all(func(key: String) -> bool: return ds.tuning_bool(key, true))

static func next_volume(now: float) -> float:
	return 0.0 if now > 0.99 else minf(1.0, (floorf(now * 4.0 + 0.01) + 1.0) * 0.25)

func _setting_changed() -> void:
	_save()
	_layout()
	queue_redraw()

func _save() -> void:
	player.data_store.save_to_disk(player, combat)

# Tab 8: the two rough boss models join the select.
func _bosses() -> bool:
	return player.data_store.tuning_bool("menu_show_bosses", false)

func _next() -> void:
	match page:
		Page.PLAYER:
			if intent == "pvp":
				_store_choice(pick_player, -1)
				if studio.fp_mod.is_p2p_connected:
					_resume_pvp()
				else:
					studio.fp_mod.pick_room_region(pick_arena) # the host's first offer: the arena fought in last
					_go(Page.ROOM)
					studio.fp_mod.pvp_modal.visible = true
			elif intent == "run":
				_go(Page.LEVEL)
			else:
				_go(Page.RIVAL)
		Page.LEVEL:
			start_run()
		Page.RIVAL:
			if ARENAS.size() > 1:
				_go(Page.ARENA)
			else:
				start_fight()
		Page.ARENA:
			start_fight()

# rival -1 = leave the saved rival alone (PvP: the other player decides).
func _store_choice(mine: int, rival: int) -> void:
	var ds: Node = player.data_store
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["vrm_model"] = float(mine)
	if rival >= 0:
		ds.tuning["menu_rival_random"] = pick_rival == 0
		ds.tuning["vrm_rival_model"] = float(rival)
		ds.tuning["menu_arena"] = float(pick_arena)
	_save()
	_wear(mine)

func start_run() -> void:
	_store_choice(pick_player, -1)
	close()
	studio.run.begin(pick_level, pick_player, studio.region_idx)

func start_fight() -> void:
	var rival: int = pick_rival if pick_rival > 0 else RosterInfo.random_slot(pick_player, _bosses())
	_store_choice(pick_player, rival)
	if studio.region_idx != pick_arena:
		studio.travel_to_region(pick_arena)
	close()
	combat.seat_rival_slot(-1)
	combat.name_rival(RosterInfo.full_name(rival))
	combat.reset_duel()
	if intent == "training":
		player.data_store.borrow({"immortal_mode": true})
		_ai_before = combat.ai_mode
		combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.play_intros()
	combat.last_combat_action = "TRAINING" if intent == "training" else "FIGHT"

# Called by the PvP module when a link stands: straight into the match.
func on_pvp_linked() -> void:
	if is_open():
		_wear(pick_player)
		close()

# "Change fighter" between two rounds of a live match: the new slot travels in the next SYNC.
func _resume_pvp() -> void:
	close()
	studio.fp_mod.request_rematch()

# --- After a match (result card) -----------------------------------------------------------------------------------

func change_fighter() -> void:
	intent = "pvp" if studio.fp_mod.is_p2p_connected else ("training" if _ai_before >= 0 else "fight")
	open(Page.PLAYER)

func to_main() -> void:
	if studio.fp_mod.is_p2p_connected or studio.fp_mod.is_p2p_host or studio.fp_mod.is_joining:
		studio.fp_mod.disconnect_p2p()
	open(Page.MAIN)

# --- Touch ---------------------------------------------------------------------------------------------------------

# True = the event belonged to the menu. A popup above it (room, all sliders) keeps its own touches.
func handle(event: InputEvent) -> bool:
	if not is_open():
		return false
	if studio.dev_panel.visible or studio.fp_mod.pvp_modal.visible:
		return false
	if page == Page.LAYOUT and _edit_event(event):
		return true
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed and _finger == -1:
			_finger = touch.index
			_pressed_id = button_at(touch.position)
		elif not touch.pressed and touch.index == _finger:
			var id: String = _pressed_id
			_finger = -1
			_pressed_id = ""
			if id != "" and not touch.is_canceled() and button_at(touch.position) == id:
				_click()
				act(id)
		queue_redraw()
	return true

# Edit mode: a finger on one of the fight's controls picks it up and carries it; the tools are ordinary menu buttons.
func _edit_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _finger != -1 or _panel.has_point(touch.position) or not edit.press(touch.index, touch.position):
				return false
		elif edit.holds(touch.index):
			edit.lift(touch.index, touch.position, touch.is_canceled())
		else:
			return false
	elif event is InputEventScreenDrag and edit.holds((event as InputEventScreenDrag).index):
		edit.drag((event as InputEventScreenDrag).index, (event as InputEventScreenDrag).position)
	else:
		return false
	_edited()
	return true

func _edited() -> void:
	if edit.changed:
		edit.changed = false
		_save()
		studio.place_touch()
	_layout()
	_repaint()

func _click() -> void:
	if player.dash_vfx != null:
		player.dash_vfx.play_sfx("menu_tap")

func button_at(at: Vector2) -> String:
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(at):
			return str(b["id"])
	return ""

func button_rect(id: String) -> Rect2:
	for b in _buttons:
		if b["id"] == id:
			return b["rect"]
	return Rect2()

func button_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for b in _buttons:
		out.append(str(b["id"]))
	return out

# --- Layout --------------------------------------------------------------------------------------------------------

func _view() -> Vector2:
	return get_viewport_rect().size

# Cut-outs and rounded corners: left, top, right, bottom in HUD units (phones only; a desktop "safe area" is the taskbar).
static func margins(safe: Rect2i, screen: Vector2i, view: Vector2) -> Vector4:
	return TouchLayout.insets({"safe": safe, "screen": screen}, view)

func _insets() -> Vector4:
	return studio.touch.inset

# No button is lower than a thumb needs (48 dp on this phone); the slider can only make them higher.
func _btn_h() -> float:
	return maxf(_tune("menu_btn_h", 64.0), studio.touch.thumb())

func _area() -> Rect2:
	var m: Vector4 = _insets()
	var pad: float = _tune("menu_pad", 28.0)
	var v: Vector2 = _view()
	return Rect2(m.x + pad, m.y + pad * 0.7, v.x - m.x - m.z - pad * 2.0, v.y - m.y - m.w - pad * 1.4 - 8.0)

func _add(id: String, rect: Rect2, text: String, kind: String = "button", on: bool = false, value: String = "") -> void:
	_buttons.append({"id": id, "rect": rect, "text": text, "kind": kind, "on": on, "value": value})

func _layout() -> void:
	_buttons.clear()
	_last_view = _view()
	_last_insets = _insets()
	var a: Rect2 = _area()
	var h: float = _btn_h()
	var gap: float = _tune("menu_btn_gap", 10.0)
	var col_w: float = minf(a.size.x * 0.4, 430.0)
	match page:
		Page.MAIN:
			# SETTINGS and QUIT share the last row. iOS lets no app close itself, so there is no QUIT.
			var rows: Array = [["fight", "FIGHT"], ["pvp", "MULTIPLAYER"], ["run", "FIVE FIGHTS"], ["training", "TRAINING", "teach", "HOW TO FIGHT"], ["settings", "SETTINGS"] if Device.ios() else ["settings", "SETTINGS", "quit", "QUIT"]]
			if studio.fp_mod.udp_beacon == null and not studio.fp_mod.can_play_online():
				rows.remove_at(1) # no network socket: the room cannot work, so it is not offered
			h = minf(h, (a.size.y - _title_px() * 2.6 - gap * float(rows.size() - 1)) / float(rows.size()))
			var y: float = a.end.y - (h + gap) * float(rows.size()) + gap
			for i in range(rows.size()):
				var share: int = floori(float((rows[i] as Array).size()) * 0.5)
				var w: float = (col_w - gap * float(share - 1)) / float(share)
				for k in range(share):
					_add(rows[i][k * 2], Rect2(a.position.x + (w + gap) * float(k), y + (h + gap) * float(i), w, h), rows[i][k * 2 + 1], "button", i == 0)
		Page.LEVEL:
			var y5: float = a.position.y + _title_px() * 1.7
			var row5: float = minf(h * 1.5, (a.end.y - h - gap * 2.0 - y5) / 3.0 - gap)
			for i in range(3):
				var lv: String = studio.run.LEVELS[i]
				_add("level:" + lv, Rect2(a.position.x, y5 + (row5 + gap) * float(i), minf(a.size.x * 0.56, 640.0), row5), lv.to_upper(), "lines", lv == pick_level, studio.run.LEVEL_TEXT[lv])
			_bottom_row(a, h, gap, "FIGHT")
		Page.BONUS:
			var y6: float = a.position.y + _title_px() * 2.6
			var row6: float = minf(h * 1.5, (a.end.y - h - gap * 2.0 - y6) / 3.0 - gap)
			for i in range(studio.run.offer.size()):
				var b: String = studio.run.offer[i]
				_add("bonus:" + b, Rect2(a.position.x, y6 + (row6 + gap) * float(i), minf(a.size.x * 0.56, 640.0), row6), studio.run.BONUSES[b][0], "lines", false, studio.run.BONUSES[b][1])
			_add("run_leave", Rect2(a.position.x, a.end.y - h, 230.0, h), "END THE RUN")
		Page.RUN_END:
			var bw7: float = (minf(a.size.x * 0.62, 760.0) - gap * 2.0) / 3.0
			for i in range(3):
				_add(["run_again", "run_fighter", "run_leave"][i], Rect2(a.position.x + (bw7 + gap) * float(i), a.end.y - h, bw7, h), ["AGAIN", "FIGHTER", "MAIN MENU"][i], "button", i == 0)
		Page.WELCOME:
			_add("teach", Rect2(a.position.x, a.end.y - h * 2.0 - gap, col_w, h), "SHOW ME", "button", true)
			_add("teach_skip", Rect2(a.position.x, a.end.y - h, col_w, h), "SKIP")
		Page.QUIT:
			var y2: float = a.end.y - h * 2.0 - gap
			_add("quit_yes", Rect2(a.position.x, y2, col_w, h), "QUIT GAME", "button", true)
			_add("back", Rect2(a.position.x, y2 + h + gap, col_w, h), "STAY")
		Page.SETTINGS:
			var ds: Node = player.data_store
			var rows3: Array = [
				["set_quality", "GRAPHICS", str(ds.tier_label(ds.quality_tier_index()))],
				["set_fps", "FRAME RATE", studio._fps_text()],
				["set_look", "LOOK", "INK V2" if _v2() else "CURRENT"],
				["set_sfx", "EFFECTS", "%d %%" % roundi(100.0 * ds.tuning_get("sfx_volume", 0.75))],
				["set_music", "MUSIC", "%d %%" % roundi(100.0 * ds.tuning_get("music_volume", 0.75))],
				["set_haptics", "VIBRATION", "ON" if ds.tuning_bool("haptics_enabled", true) else "OFF"],
				["set_flash", "FLASHES", "REDUCED" if ds.tuning_bool("reduce_flash", false) else "FULL"],
				["set_sparkle", "HIT EFFECTS", "%d %%" % roundi(100.0 * ds.tuning_get("fx_sparkle", 0.35))],
				["set_motion", "MOTION", "SMOOTH" if ds.tuning_get("motion_fps", 60.0) > 24.0 else "HELD"],
				["set_gore", "GORE", player.fight_director.gore.NAMES[player.fight_director.gore.step_of(ds.tuning_get("gore", 0.35))]],
				["moves", "NEW MOVES", "ON" if new_moves(ds) else "OFF"],
				["set_fighters", "FIGHTERS", "DRAWN" if ds.tuning_bool("look4", false) else ("DRAWN (MAP)" if ds.tuning_bool("look4_land", true) else "TODAY")],
				["set_signs", "HAND SIGNS", "ON" if ds.tuning_bool("hand_signs", true) else "OFF"],
				["touch_edit", "BUTTONS", "MOVE" if studio.touch.user.is_empty() else "YOURS"],
				["set_all", "ALL SLIDERS", "OPEN"]]
			if ds.quality_tier_index() != ds.TARGET_TIER: # drawn fighters exist on TARGET only
				rows3 = rows3.filter(func(row: Array) -> bool: return row[0] != "set_fighters")
			if Device.ios(): # no motor, no switch for it
				rows3 = rows3.filter(func(row: Array) -> bool: return row[0] != "set_haptics")
			if _has_keyboard():
				rows3.insert(rows3.size() - 1, ["keys", "KEYS", "CHANGE" if ds.key_binds.is_empty() else "YOURS"])
				if player.is_desktop_pc():
					rows3.insert(2, ["set_screen", "FULL SCREEN", "ON" if studio.is_fullscreen() else "OFF"])
			# Two columns, three from the eleventh row on: more than five in one have no room for thumb-high ones. BACK keeps the corner it has everywhere.
			var cols: int = 2 if rows3.size() <= 10 else 3
			var per: int = ceili(float(rows3.size()) / float(cols))
			var tight: float = gap * 0.6 # five rows and BACK stay thumb-high on a 16:9 phone
			h = minf(h, (a.size.y - _title_px() * 1.2 - tight * float(per)) / float(per + 1))
			var w3: float = (a.size.x * (0.68 if cols == 2 else 1.0) - gap * 2.0 * float(cols - 1)) / float(cols)
			var y3: float = a.end.y - (h + tight) * float(per + 1) + tight
			for i in range(rows3.size()):
				var at3 := Vector2(a.position.x + (w3 + gap * 2.0) * float(floori(float(i) / float(per))), y3 + (h + tight) * float(i % per))
				_add(rows3[i][0], Rect2(at3, Vector2(w3, h)), rows3[i][1], "button", false, rows3[i][2])
			_add("back", Rect2(a.position.x, a.end.y - h, 190.0, h), "BACK")
			_add("feedback", Rect2(a.position.x + 190.0 + gap, a.end.y - h, 270.0, h), "SEND FEEDBACK")
		Page.KEYS:
			var lines: int = ceili(float(Keys.ACTIONS.size()) / 3.0)
			var top: float = a.position.y + _title_px() * 2.4
			var kh: float = minf(h, (a.end.y - h - gap - top) / float(lines) - gap)
			var kw: float = (a.size.x - gap * 4.0) / 3.0
			for i in range(Keys.ACTIONS.size()):
				var id: String = Keys.ACTIONS[i][0]
				var shown: String = "PRESS A KEY" if id == _waits_for else Keys.key_name(Keys.key_of(player.data_store.key_binds, id))
				_add("key:" + id, Rect2(a.position.x + (kw + gap * 2.0) * float(floori(float(i) / float(lines))), top + (kh + gap) * float(i % lines), kw, kh), Keys.ACTIONS[i][1], "button", id == _waits_for, shown)
			_add("back", Rect2(a.position.x, a.end.y - h, 190.0, h), "BACK")
			_add("keys_reset", Rect2(a.position.x + 190.0 + gap, a.end.y - h, 270.0, h), "AS THEY WERE")
		Page.MOVES:
			_add("back", Rect2(a.position.x, a.end.y - h, 190.0, h), "BACK")
			_add("set_moves", Rect2(a.position.x + 190.0 + gap, a.end.y - h, 380.0, h), "NEW MOVES", "button", false, "ON" if new_moves(player.data_store) else "OFF")
		Page.FEEDBACK:
			_add("back", Rect2(a.position.x, a.end.y - h, 190.0, h), "BACK")
			_add("feedback_copy", Rect2(a.position.x + 190.0 + gap, a.end.y - h, 200.0, h), "COPIED" if _copied else "COPY", "button", studio.feedback.link() == "")
			if studio.feedback.link() != "":
				_add("feedback_open", Rect2(a.position.x + 390.0 + gap * 2.0, a.end.y - h, 270.0, h), "OPEN THE FORM", "button", true)
		Page.LAYOUT:
			_panel = Rect2()
			if edit.dragging:
				return # nothing may hide the place he is looking for
			var thumb: float = studio.touch.thumb()
			var pad: float = 14.0
			var value: float = 104.0 # between - and +
			var wide: float = (thumb * 2.0 + value) * 2.0 + gap * 3.0
			_panel = edit.panel_place(Vector2(wide + pad * 2.0, 34.0 + thumb * 2.0 + gap + pad * 2.0))
			var row_y: float = _panel.position.y + pad + 34.0
			for i in range(2):
				var left: float = _panel.position.x + pad + (thumb * 2.0 + value + gap * 3.0) * float(i)
				_add(["edit_smaller", "edit_faint"][i], Rect2(left, row_y, thumb, thumb), "-", "sign")
				_add(["edit_bigger", "edit_solid"][i], Rect2(left + thumb + value, row_y, thumb, thumb), "+", "sign")
			var third: float = (wide - gap * 2.0) / 3.0
			for i in range(3):
				_add(["edit_reset", "edit_reset_all", "back"][i], Rect2(_panel.position.x + pad + (third + gap) * float(i), row_y + thumb + gap, third, thumb), ["RESET", "RESET ALL", "DONE"][i], "button", i == 2)
		Page.PLAYER, Page.RIVAL:
			var top: float = a.position.y + _title_px() * 1.5
			var bottom: float = a.end.y - h - gap * 1.6
			var cards: Array[Dictionary] = RosterInfo.shown(_bosses())
			var columns: int = ceili(float(cards.size()) * 0.5) # always two rows, and every card as wide as a thumb needs
			var grid_w: float = maxf(a.size.x * clampf(_tune("menu_grid_share", 0.58), 0.4, 0.7), float(columns) * studio.touch.thumb() + gap * float(columns - 1))
			var cell := Vector2((grid_w - gap * float(columns - 1)) / float(columns), (bottom - top - gap) * 0.5)
			var chosen: int = pick_rival if page == Page.RIVAL else pick_player
			for i in range(cards.size()):
				var e: Dictionary = cards[i]
				var at := Vector2(a.position.x + float(i % columns) * (cell.x + gap), top + floorf(float(i) / float(columns)) * (cell.y + gap))
				_add("slot:%d" % int(e["slot"]), Rect2(at, cell), str(e["name"]), "card", int(e["slot"]) == chosen)
			_bottom_row(a, h, gap, "NEXT" if page == Page.PLAYER or ARENAS.size() > 1 else "FIGHT")
		Page.ARENA:
			var y4: float = a.position.y + _title_px() * 1.7
			var row_h: float = minf(h * 1.5, (a.end.y - h - gap * 2.0 - y4) / float(ARENAS.size()) - gap)
			for i in range(ARENAS.size()):
				_add("arena:%d" % i, Rect2(a.position.x, y4 + (row_h + gap) * float(i), minf(a.size.x * 0.5, 560.0), row_h), str(ARENAS[i][0]), "arena", i == pick_arena)
			_bottom_row(a, h, gap, "FIGHT")
		Page.COMPARE:
			_add("back", Rect2(a.position.x, a.end.y - h, 190.0, h), "BACK")
			var bw: float = minf(300.0, (a.size.x - 190.0 - gap * 3.0) * 0.5)
			_add("look_v2", Rect2(a.end.x - bw, a.end.y - h, bw, h), "USE INK V2", "button", _v2())
			_add("look_current", Rect2(a.end.x - bw * 2.0 - gap, a.end.y - h, bw, h), "USE CURRENT", "button", not _v2())
		Page.ROOM:
			_add("back", Rect2(a.position.x, a.end.y - h, 190.0, h), "BACK")

func _bottom_row(a: Rect2, h: float, gap: float, next_text: String) -> void:
	_add("back", Rect2(a.position.x, a.end.y - h, 190.0, h), "BACK")
	if page == Page.RIVAL:
		_add("random", Rect2(a.position.x + 190.0 + gap, a.end.y - h, 220.0, h), "RANDOM", "button", pick_rival == 0)
	if page == Page.PLAYER:
		_add("compare", Rect2(a.position.x + 190.0 + gap, a.end.y - h, 270.0, h), "COMPARE LOOKS")
	_add("next", Rect2(a.end.x - 260.0, a.end.y - h, 260.0, h), next_text, "button", true)

# --- Painting ------------------------------------------------------------------------------------------------------

func _title_px() -> float:
	return clampf(_view().y * 0.06, 22.0, 44.0) * _tune("menu_text_scale", 1.0)

# The one accent on screen: the shown fighter's own.
func accent() -> Color:
	var slot: int = pick_rival if page == Page.RIVAL and pick_rival > 0 else pick_player
	var e: Dictionary = RosterInfo.of(slot)
	return e["accent"] if not e.is_empty() else CRIMSON

func _slab(r: Rect2, skew: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(r.position.x + skew, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x - skew, r.end.y), Vector2(r.position.x, r.end.y)])

func _text(at: Vector2, text: String, px: float, col: Color, edge: float = 0.0, width: float = -1.0, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font: Font = ThemeDB.fallback_font
	var size_px: int = maxi(8, int(px))
	while width > 0.0 and size_px > 8 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > width:
		size_px -= 1
	if edge > 0.0:
		draw_string_outline(font, at, text, align as HorizontalAlignment, width, size_px, int(edge), INK)
	draw_string(font, at, text, align as HorizontalAlignment, width, size_px, col)

func _card_texture(e: Dictionary) -> Texture2D:
	var path: String = str(e["card"])
	if path == "":
		return null
	if studio.target_tier != null and studio.target_tier.on: # the tier with a model of his own has a portrait of its own
		var own: String = path.replace(".png", "_target.png")
		path = own if ResourceLoader.exists(own) else path
	if not _textures.has(path):
		_textures[path] = load(path)
	return _textures[path]

func _draw() -> void:
	if not is_open():
		return
	var v: Vector2 = _view()
	var a: Rect2 = _area()
	var acc: Color = accent()
	var ink_w: float = _tune("menu_ink_px", 5.0)
	var shade: float = _tune("menu_shade", 0.9)
	_hb.begin()
	# Near-black sheets: heavy under the text, light over the fighter, cut on a diagonal with one accent slash.
	var top_x: float = v.x * (1.2 if page in [Page.KEYS, Page.MOVES] else 0.76 if page in [Page.SETTINGS, Page.FEEDBACK] else (0.64 if page in [Page.PLAYER, Page.RIVAL] else 0.5))
	var low_x: float = top_x - v.y * 0.16
	if page in [Page.COMPARE, Page.LAYOUT]:
		shade = 0.0 # both fighters in full light, no sheets; in the edit mode the HUD node paints the background
		acc = Color(acc, 0.0)
	_hb.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(top_x, 0.0), Vector2(low_x, v.y), Vector2(0.0, v.y)]), Color(INK, shade))
	_hb.draw_colored_polygon(PackedVector2Array([Vector2(top_x, 0.0), Vector2(v.x, 0.0), Vector2(v.x, v.y), Vector2(low_x, v.y)]), Color(INK, shade * 0.22))
	_hb.draw_colored_polygon(PackedVector2Array([Vector2(top_x, 0.0), Vector2(top_x + ink_w * 1.6, 0.0), Vector2(low_x + ink_w * 1.6, v.y), Vector2(low_x, v.y)]), Color(acc, 0.9 * acc.a))
	acc = accent()
	if page == Page.LAYOUT:
		if _panel.size.x > 0.0:
			_hb.draw_rect(_panel.grow(3.0), Color(0.0, 0.0, 0.0, 0.95))
			_hb.draw_rect(_panel, Color(0.05, 0.045, 0.06, 0.94))
			_hb.draw_rect(Rect2(_panel.position, Vector2(_panel.size.x, ink_w)), acc)
	else:
		_hb.draw_rect(Rect2(0.0, v.y - v.y * 0.05, v.x, v.y * 0.05), Color(INK, 0.55))
	for b in _buttons:
		if b["kind"] == "card":
			_card_box(b, acc, ink_w)
		else:
			_button_box(b, acc, ink_w)
	_hb.flush(self)
	# Pictures, then strips, then text: the canvas batches each group.
	for step in range(3):
		for b in _buttons:
			if b["kind"] == "card":
				_card_face(b, acc, step)
	for b in _buttons:
		if b["kind"] != "card":
			_button_text(b)
	_titles(a, acc)
	if _fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, v), Color(INK, _fade))

func _button_box(b: Dictionary, acc: Color, ink_w: float) -> void:
	var r: Rect2 = b["rect"]
	var skew: float = r.size.y * 0.18
	var down: bool = b["id"] == _pressed_id
	var hot: bool = bool(b["on"])
	_hb.draw_colored_polygon(_slab(r.grow(ink_w * 0.5), skew), Color(0.0, 0.0, 0.0, 0.95))
	_hb.draw_colored_polygon(_slab(r, skew), BONE if down else (Color(acc.r * 0.34, acc.g * 0.34, acc.b * 0.34) if hot else Color(0.085, 0.075, 0.095)))
	var edge := PackedVector2Array([Vector2(r.position.x + skew, r.position.y), Vector2(r.position.x + skew + ink_w * 1.4, r.position.y), Vector2(r.position.x + ink_w * 1.4, r.end.y), Vector2(r.position.x, r.end.y)])
	_hb.draw_colored_polygon(edge, acc if hot or down else Color(BONE, 0.55))
	_hb.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x - skew, r.end.y), acc if hot else Color(BONE, 0.3), 2.0)

func _button_text(b: Dictionary) -> void:
	var r: Rect2 = b["rect"]
	var down: bool = b["id"] == _pressed_id
	var px: float = clampf(r.size.y * 0.4, 14.0, 30.0) * _tune("menu_text_scale", 1.0)
	var col: Color = INK if down else BONE
	var x: float = r.position.x + r.size.y * 0.42
	if b["kind"] == "sign":
		_text(Vector2(r.position.x, r.get_center().y + px * 0.55), str(b["text"]), px * 1.6, col, 0.0, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if b["kind"] == "arena":
		px = clampf(r.size.y * 0.3, 14.0, 30.0) * _tune("menu_text_scale", 1.0)
		_text(Vector2(x, r.position.y + r.size.y * 0.46), str(b["text"]), px, col, 0.0, r.size.x - r.size.y)
		_text(Vector2(x, r.position.y + r.size.y * 0.78), str(ARENAS[int(str(b["id"]).get_slice(":", 1))][1]), px * 0.6, INK if down else BONE_DIM, 0.0, r.size.x - r.size.y)
		return
	if b["kind"] == "lines": # a name and what it means
		px = clampf(r.size.y * 0.3, 14.0, 30.0) * _tune("menu_text_scale", 1.0)
		_text(Vector2(x, r.position.y + r.size.y * 0.46), str(b["text"]), px, col, 0.0, r.size.x - r.size.y)
		_text(Vector2(x, r.position.y + r.size.y * 0.78), str(b["value"]), px * 0.6, INK if down else BONE_DIM, 0.0, r.size.x - r.size.y * 0.6)
		return
	_text(Vector2(x, r.position.y + r.size.y * 0.5 + px * 0.36), str(b["text"]), px, col, 0.0, r.size.x * (0.6 if str(b["value"]) != "" else 0.9) - r.size.y * 0.42)
	if str(b["value"]) != "":
		_text(Vector2(r.position.x + r.size.x * 0.6, r.position.y + r.size.y * 0.5 + px * 0.36), str(b["value"]), px * 0.85, INK if down else accent(), 0.0, r.size.x * 0.36, HORIZONTAL_ALIGNMENT_RIGHT)

func _card_box(b: Dictionary, acc: Color, ink_w: float) -> void:
	var r: Rect2 = b["rect"]
	var e: Dictionary = RosterInfo.of(int(str(b["id"]).get_slice(":", 1)))
	var own: Color = e["accent"]
	var built: bool = bool(e["built"])
	_hb.draw_rect(r.grow(ink_w * 0.5), Color(0.0, 0.0, 0.0, 0.95))
	if bool(b["on"]):
		_hb.draw_rect(r.grow(ink_w * 0.9), acc)
	_hb.draw_rect(r, Color(own.r * 0.16 + 0.03, own.g * 0.16 + 0.03, own.b * 0.16 + 0.03) if built else Color(0.05, 0.045, 0.055))
	if b["id"] == _pressed_id and built:
		_hb.draw_rect(r, Color(BONE, 0.18))

func _card_face(b: Dictionary, acc: Color, step: int) -> void:
	var r: Rect2 = b["rect"]
	var e: Dictionary = RosterInfo.of(int(str(b["id"]).get_slice(":", 1)))
	var built: bool = bool(e["built"])
	var strip: float = clampf(r.size.y * 0.17, 18.0, 34.0)
	var tex: Texture2D = _card_texture(e) if step == 0 else null
	if tex != null:
		# Fill the card, keep the picture's shape, crop from below.
		var room := Rect2(r.position, Vector2(r.size.x, r.size.y - strip))
		var src := tex.get_size()
		var want: float = room.size.x / maxf(1.0, room.size.y)
		var part := Rect2(0.0, 0.0, src.x, src.y)
		if src.x / src.y > want:
			part.size.x = src.y * want
			part.position.x = (src.x - part.size.x) * 0.5
		else:
			part.size.y = src.x / want
		draw_texture_rect_region(tex, room, part, Color.WHITE if built else Color(0.13, 0.12, 0.145))
	if step == 1:
		draw_rect(Rect2(r.position.x, r.end.y - strip, r.size.x, strip), INK if not bool(b["on"]) else Color(acc.r * 0.4, acc.g * 0.4, acc.b * 0.4))
		draw_rect(Rect2(r.position.x, r.end.y - strip, r.size.x, 2.0), e["accent"] if built else Color(BONE_DIM, 0.4))
	if step < 2:
		return
	var px: float = strip * 0.62
	_text(Vector2(r.position.x + 8.0, r.end.y - strip * 0.27), str(e["name"]).to_upper(), px, BONE if built else BONE_DIM, 0.0, r.size.x - 16.0)
	_text(Vector2(r.position.x + 7.0, r.position.y + px * 1.15), "%02d" % int(e["slot"]) if int(e["slot"]) < RosterInfo.FIRST_ORIGINAL else "OG", px, BONE if built else BONE_DIM)
	if not built:
		_text(Vector2(r.position.x, r.position.y + (r.size.y - strip) * 0.6), "LOCKED", px * 0.95, BONE_DIM, 0.0, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)

func _titles(a: Rect2, acc: Color) -> void:
	var t: float = _title_px()
	match page:
		Page.MAIN:
			_text(Vector2(a.position.x, a.position.y + t * 1.3), "SASTI", t * 1.75, BONE, 12.0)
			_text(Vector2(a.position.x + 3.0, a.position.y + t * 2.3), "SPARKLING ZERO", t * 0.82, acc, 8.0)
		Page.WELCOME:
			_text(Vector2(a.position.x, a.position.y + t * 1.3), "FIRST FIGHT?", t * 1.5, BONE, 12.0)
			_text(Vector2(a.position.x, a.position.y + t * 2.6), "Learn it by doing, in about 90 seconds.", t * 0.62, BONE, 7.0, a.size.x * 0.42)
			_text(Vector2(a.position.x, a.position.y + t * 3.5), "It waits for you. You cannot lose.", t * 0.62, BONE_DIM, 7.0, a.size.x * 0.42)
		Page.QUIT:
			_text(Vector2(a.position.x, a.position.y + t * 1.3), "LEAVE THE ARENA?", t * 1.2, BONE, 10.0)
		Page.SETTINGS:
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "SETTINGS", t * 1.2, BONE, 10.0)
		Page.KEYS:
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "KEYS", t * 1.2, BONE, 10.0)
			var said: String = _key_note if _key_note != "" else ("Press the new key. Esc: leave it" if _waits_for != "" else "Click a line, then press the key you want. Mouse: left click attacks, right click is the heavy blow, middle click locks on.")
			_text(Vector2(a.position.x + t * 4.2, a.position.y + t * 0.95), said, t * 0.5, acc if _key_note != "" else BONE_DIM, 6.0, a.size.x - t * 4.2)
		Page.MOVES:
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "NEW MOVES", t * 1.2, BONE, 10.0)
			_text(Vector2(a.position.x + t * 7.6, a.position.y + t * 0.95), "A test. OFF brings the old fight back. On the TARGET graphics only.", t * 0.5, BONE_DIM, 6.0, a.size.x - t * 7.6)
			var many: float = float(MOVE_LIST.size())
			var tall: float = minf(t * 1.25, (a.end.y - t * 2.6 - _title_px() * 2.0 - a.position.y) / many)
			var names: Dictionary = Keys.names(player.data_store.key_binds)
			for i in range(MOVE_LIST.size()):
				var line_y: float = a.position.y + t * 2.6 + tall * float(i)
				_text(Vector2(a.position.x, line_y), MOVE_LIST[i][0], tall * 0.62, acc, 7.0, a.size.x * 0.30)
				_text(Vector2(a.position.x + a.size.x * 0.32, line_y), str(MOVE_LIST[i][2 if _has_keyboard() else 1]).format(names), tall * 0.58, BONE, 7.0, a.size.x * 0.68)
		Page.FEEDBACK:
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "SEND FEEDBACK", t * 1.2, BONE, 10.0)
			var y: float = a.position.y + t * 2.3
			for line in studio.feedback.lines(_tier_name()):
				_text(Vector2(a.position.x, y), line, t * 0.6, BONE, 7.0, a.size.x * 0.6)
				y += t * 0.85
			var how: String = "Copy this, open the form, paste it there and write what you saw." if studio.feedback.link() != "" else "The form has no address yet. Copy this and send it the way you got the game."
			_text(Vector2(a.position.x, y + t * 0.35), how, t * 0.5, BONE_DIM, 6.0, a.size.x * 0.62)
			_text(Vector2(a.position.x, y + t * 1.05), "The game sends nothing by itself. These four lines are all there is.", t * 0.5, BONE_DIM, 6.0, a.size.x * 0.62)
		Page.LAYOUT:
			if _panel.size.x <= 0.0:
				return
			var x0: float = _panel.position.x + 14.0
			_text(Vector2(x0, _panel.position.y + 36.0), edit.title(), 24.0, BONE)
			_text(Vector2(x0, _panel.position.y + 36.0), "drag any button, let go to drop it", 16.0, BONE_DIM, 0.0, _panel.size.x - 28.0, HORIZONTAL_ALIGNMENT_RIGHT)
			for pair in [["edit_smaller", "SIZE", edit.size_text()], ["edit_faint", "OPACITY", edit.alpha_text()]]:
				var r: Rect2 = button_rect(pair[0])
				_text(Vector2(r.end.x, r.get_center().y - 6.0), pair[1], 15.0, BONE_DIM, 0.0, 104.0, HORIZONTAL_ALIGNMENT_CENTER)
				_text(Vector2(r.end.x, r.get_center().y + 20.0), pair[2], 22.0, BONE, 0.0, 104.0, HORIZONTAL_ALIGNMENT_CENTER)
		Page.ARENA:
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "CHOOSE THE ARENA", t, BONE, 10.0)
		Page.COMPARE:
			var flip: bool = player.data_store.tuning_bool("menu_compare_flip", false)
			if flip:
				_text(Vector2(a.position.x, a.position.y + t * 1.05), "INK V2" if _flip_v2 else "CURRENT", t, BONE, 10.0)
			else:
				# Each name stands over its own fighter: half the gap either side of the middle.
				var half: float = _tune("menu_compare_gap", 1.7) * 0.5 / (2.0 * _tune("menu_compare_dist", 5.0) * tan(deg_to_rad(16.0))) * _view().y
				for side in [[-1.0, "CURRENT"], [1.0, "INK V2"]]:
					_text(Vector2(_view().x * 0.5 + half * float(side[0]) - 200.0, a.position.y + t * 1.05), str(side[1]), t, BONE, 10.0, 400.0, HORIZONTAL_ALIGNMENT_CENTER)
		Page.LEVEL:
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "FIVE FIGHTS", t, BONE, 10.0)
			var best: Dictionary = studio.story_mgr.run_best.get(pick_level, {}) if studio.story_mgr != null else {}
			if not best.is_empty():
				_text(Vector2(a.position.x + a.size.x * 0.3, a.position.y + t * 1.05), best_text(best), t * 0.5, acc, 6.0, a.size.x * 0.26, HORIZONTAL_ALIGNMENT_RIGHT)
		Page.BONUS:
			var run: Node = studio.run
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "%d OF %d WON" % [run.wins, run.STAGES], t, BONE, 10.0)
			_text(Vector2(a.position.x, a.position.y + t * 1.95), "Pick one. Next: %s" % RosterInfo.full_name(run.rivals[run.stage + 1]), t * 0.55, acc, 7.0, a.size.x * 0.56)
			_health(a, t, acc, run.hp_left / maxf(1.0, player.max_hp))
		Page.RUN_END:
			_run_card(a, t, acc)
		Page.ROOM:
			_text(Vector2(a.position.x, a.position.y + t * 1.05), "CUSTOM ROOM", t, BONE, 10.0)
		Page.PLAYER, Page.RIVAL:
			var mode: String = {"fight": "FIGHT", "training": "TRAINING", "pvp": "MULTIPLAYER", "run": "FIVE FIGHTS"}[intent]
			_text(Vector2(a.position.x, a.position.y + t * 0.95), "CHOOSE YOUR FIGHTER" if page == Page.PLAYER else "CHOOSE YOUR RIVAL", t, BONE, 10.0)
			_text(Vector2(a.position.x + a.size.x * 0.4, a.position.y + t * 0.95), mode, t * 0.55, acc, 6.0, a.size.x * 0.18, HORIZONTAL_ALIGNMENT_RIGHT)
			_info(a, t, acc)

static func best_text(best: Dictionary) -> String:
	var wins: int = int(best.get("wins", 0))
	return "BEST: RANK %s, %s" % [best.get("rank", "-"), clock(float(best.get("time", 0.0)))] if wins >= 5 else "BEST: %d OF 5" % wins

static func clock(seconds: float) -> String:
	var whole: int = int(seconds)
	return "%d:%02d" % [floori(float(whole) / 60.0), whole % 60]

# The health he takes into the next fight, as a bar at the right edge.
func _health(a: Rect2, t: float, acc: Color, share: float) -> void:
	var w: float = a.size.x * 0.26
	var r := Rect2(a.end.x - w, a.position.y + t * 0.9, w, t * 0.34)
	_text(Vector2(r.position.x, r.position.y - t * 0.22), "YOUR HEALTH", t * 0.46, BONE, 7.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(r.grow(2.0), Color(0.0, 0.0, 0.0, 0.9))
	draw_rect(Rect2(r.position, Vector2(w * clampf(share, 0.0, 1.0), r.size.y)), acc)

# How a run ended: five fights in five marks, then the numbers, then what he had picked.
func _run_card(a: Rect2, t: float, acc: Color) -> void:
	var s: Dictionary = studio.run.summary
	if s.is_empty():
		return
	var wins: int = int(s["wins"])
	_text(Vector2(a.position.x, a.position.y + t * 1.3), "RUN COMPLETE" if bool(s["won"]) else "FALLEN IN FIGHT %d" % (wins + 1), t * 1.35, BONE, 12.0, a.size.x * 0.62)
	_text(Vector2(a.position.x, a.position.y + t * 2.2), "%s   %s" % [str(s["level"]).to_upper(), "RANK %s" % s["rank"] if bool(s["won"]) else "%d OF 5 WON" % wins], t * 0.72, acc, 8.0, a.size.x * 0.5)
	var y: float = a.position.y + t * 2.75
	for i in range(5):
		var x: float = a.position.x + (t * 3.0) * float(i)
		draw_rect(Rect2(x, y, t * 2.8, t * 0.16), acc if i < wins else Color(BONE_DIM, 0.35))
		var who: Dictionary = RosterInfo.of(int(s["rivals"][i]))
		_text(Vector2(x, y + t * 0.62), str(who.get("name", "")).to_upper(), t * 0.36, BONE if i < wins else BONE_DIM, 5.0, t * 2.8)
	var rows: Array = [["TIME", clock(float(s["elapsed"]))], ["DAMAGE TAKEN", str(roundi(float(s["damage_taken"])))], ["PARRIES", str(int(s["parries"]))], ["SCORE", str(int(s["score"]))]]
	for i in range(rows.size()):
		var x2: float = a.position.x + t * 3.75 * float(i)
		_text(Vector2(x2, y + t * 1.65), rows[i][0], t * 0.4, BONE_DIM, 6.0, t * 3.6)
		_text(Vector2(x2, y + t * 2.4), rows[i][1], t * 0.8, BONE, 8.0, t * 3.6)
	var names := PackedStringArray()
	for b in s["bonuses"]:
		names.append(str(studio.run.BONUSES[b][0]))
	_text(Vector2(a.position.x, y + t * 3.3), "  /  ".join(names) if not names.is_empty() else "No bonus picked", t * 0.44, BONE_DIM, 6.0, a.size.x * 0.62)
	var best: Dictionary = s["best"]
	if not best.is_empty():
		_text(Vector2(a.position.x, y + t * 4.0), "NEW BEST" if bool(best.get("new", false)) else best_text(best), t * 0.5, acc, 7.0, a.size.x * 0.5)

# Name, title, element, style beside the live fighter.
func _info(a: Rect2, t: float, acc: Color) -> void:
	var slot: int = pick_rival if page == Page.RIVAL else pick_player
	var w: float = a.size.x * 0.34
	var x: float = a.end.x - w
	if slot == 0:
		_text(Vector2(x, a.position.y + t * 0.95), "RANDOM", t * 1.3, BONE, 12.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(x, a.position.y + t * 1.75), "Any fighter that is ready", t * 0.55, BONE_DIM, 6.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	var e: Dictionary = RosterInfo.of(slot)
	_text(Vector2(x, a.position.y + t * 0.95), str(e["name"]).to_upper(), t * 1.3, BONE, 12.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(x, a.position.y + t * 1.7), str(e["title"]).to_upper(), t * 0.58, acc, 8.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
	var y: float = _area().end.y - _btn_h() - t * 1.3
	draw_rect(Rect2(a.end.x - 8.0, y - t * 0.62, 8.0, t * 1.45), acc)
	# Health, speed, power and the trait, under the title.
	var st: Dictionary = player.FighterStats.of(slot)
	if not st.is_empty():
		var three: Vector3 = player.FighterStats.bars(slot)
		var bw: float = a.size.x * 0.13
		var bh: float = t * 0.24
		for i in range(3):
			var by: float = a.position.y + t * (2.2 + 0.52 * float(i))
			_text(Vector2(a.end.x - bw - 10.0 - w, by + bh), ["HEALTH", "SPEED", "POWER"][i], t * 0.42, BONE_DIM, 6.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
			draw_rect(Rect2(a.end.x - bw - 2.0, by - 2.0, bw + 4.0, bh + 4.0), Color(0.0, 0.0, 0.0, 0.9))
			draw_rect(Rect2(a.end.x - bw, by, bw * three[i], bh), acc)
		_text(Vector2(x, a.position.y + t * 4.05), str(st["trait_name"]).to_upper(), t * 0.46, acc, 7.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(x, a.position.y + t * 4.5), str(st["trait_text"]), t * 0.42, BONE, 7.0, w, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(x, y), str(e["element"]).to_upper(), t * 0.62, acc, 8.0, w - 18.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(x, y + t * 0.72), str(e["style"]), t * 0.55, BONE, 8.0, w - 18.0, HORIZONTAL_ALIGNMENT_RIGHT)
