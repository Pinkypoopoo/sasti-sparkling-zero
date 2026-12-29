extends Node3D

# A plain fight, Varkhen against Varkhen (rival=N: against another of the roster), for the two tests that have no scene of their own:
#   the new combat (F3 = the fight as it was) and, with look=1, the drawn look, the game's own switch "look4" (F3 = the look of today).
# Settings are only lent, nothing is saved, no file outside this folder changes.
const Gear := preload("res://sprite_lab/gear.gd")
const Tests := preload("res://play_all/tests.gd")
const Keys := preload("res://keys.gd")
const ARENA: int = 2 # Gothic Eclipse
# What the fight was before the branch (a switch the game does not know yet is passed over).
const OLD: Dictionary = {"new_hits": false, "close_fight": false, "hand_signs": false, "trick_director": false, "fx_sparkle": 1.0, "motion_fps": 24.0, "big_hold_s": 0.0, "gore": 0.35}
const GORE: Array = [[0.0, "GORE: CLEAN"], [0.35, "GORE: BLACK INK"], [0.65, "GORE: RED BLOOD"], [1.0, "GORE: EVERYTHING"]]

var studio: Control = null
var player: Node3D = null
var combat: Node = null
var look: bool = false
var new_way: bool = true
var begun: bool = false
var _new: Dictionary = {}
var _told := Label.new()
var _help := Label.new()
var _told_s: float = 0.0

func _ready() -> void:
	look = Tests.arg("look") == "1"
	add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_start.call_deferred()

func _start() -> void:
	for _i in range(20):
		await get_tree().process_frame
	studio = find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var tuning: Dictionary = player.data_store.tuning
	for key: String in OLD:
		if tuning.has(key):
			_new[key] = tuning[key]
	player.data_store.borrow(_new) # so that "as it was" is never saved
	player.data_store.borrow({"fighter_model": 1.0, "vrm_model": 1.0, "vrm_rival_model": float(Tests.arg("rival", "1")), "ink_v2": true, "auto_quality": false, "quality_tier": float(Tests.arg("tier", "4")), "render_scale": 1.0,
		"perf_auto_bench": false, "immortal_mode": true, "rival_hp_mult": 3.0, "teach_seen": true, "boss_phase2_enabled": false, "look4": look})
	player.apply_quality_tier()
	studio.travel_to_region(ARENA)
	combat.practice = true
	combat.seat_rival_slot(-1)
	_say_it()
	for _i in range(40):
		await get_tree().process_frame
	switch(true)
	fights(true)
	begun = true

func switch(to_new: bool) -> void:
	new_way = to_new
	if look:
		player.data_store.tuning["look4"] = to_new
		tell("DRAWN LOOK" if to_new else "LOOK OF TODAY")
	else:
		for key: String in _new:
			player.data_store.tuning[key] = _new[key] if to_new else OLD[key]
		tell("NEW COMBAT" if to_new else "COMBAT AS IT WAS")

func fights(yes: bool) -> void:
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL if yes else combat.AIMode.STATIC_BAG

func _process(delta: float) -> void:
	_told_s = maxf(0.0, _told_s - delta)
	_told.modulate.a = minf(1.0, _told_s)

func _unhandled_key_input(event: InputEvent) -> void:
	if not begun or not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_1:
			fights(true)
			tell("HE FIGHTS")
		KEY_2:
			fights(false)
			tell("HE STANDS STILL")
		KEY_F2:
			_help.visible = not _help.visible
		KEY_F3:
			switch(not new_way)
		KEY_F4:
			if not _new.has("gore"):
				return
			var now: float = player.data_store.tuning["gore"]
			var next: Array = GORE[0]
			for step: Array in GORE:
				if float(step[0]) > now + 0.01:
					next = step
					break
			player.data_store.tuning["gore"] = next[0]
			tell(next[1])
		_:
			return
	get_viewport().set_input_as_handled()

func tell(text: String) -> void:
	_told.text = text
	_told_s = 2.6

func _say_it() -> void:
	var on := CanvasLayer.new()
	on.layer = 90
	add_child(on)
	for l: Label in [_told, _help]:
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 8)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		on.add_child(l)
	_told.add_theme_font_size_override("font_size", 30)
	_told.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_told.offset_top = 74.0
	_told.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_help.add_theme_font_size_override("font_size", 15)
	var rows: PackedStringArray = ["F3  " + ("drawn look / look of today" if look else "new combat / as it was"), "1  he fights     2  he stands still", ""]
	if _new.has("gore"):
		rows.insert(1, "F4  gore: clean, ink, blood, everything")
	for a: Array in Keys.ACTIONS:
		if a[0] in ["attack", "heavy", "feint", "grab", "guard", "dash", "weapon", "view"]:
			rows.append("%s  %s" % [Keys.key_name(Keys.key_of(player.data_store.key_binds, a[0])), str(a[1]).to_lower()])
	rows.append("F2  hide this")
	_help.text = "\n".join(rows)
	_help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_help.offset_left = 18.0
	_help.grow_vertical = Control.GROW_DIRECTION_BOTH

# The drawn look smooths its meshes beside the game for the first seconds. Godot hangs if it is closed in the middle of that, so F10 waits for it (about a second).
func _exit_tree() -> void:
	for key in Gear._busy.keys():
		Gear._finish(key)
