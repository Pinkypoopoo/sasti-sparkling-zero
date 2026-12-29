extends Node3D

# The view switch, playable:  godot --path . res://camera_lab/play.tscn
# An enemy who comes into the invisible sphere = first person, he leaves it = third person, a second one strikes from the blind spot = third
# person at once. The game's own arena, controls, blows and look are used as they are; nothing is saved and nothing outside this folder changes.
#   options after `--`:  tier=0..4 (else as the game is set), mode=1..4, old=1 (the switch the game has today)
const LabScene := preload("res://camera_lab/lab_scene.gd")
const Hud := preload("res://camera_lab/play_hud.gd")
const ARENA: int = 2 # Gothic Eclipse
const HOME := Vector3(0.0, 1.0, 5.0)
const MODES: Array = [["ONE ENEMY", "Fight. Let him come, push him away, dash out."],
	["TWO ENEMIES", "Look at one. The other goes for your back."],
	["EDGE DANCER", "He steps in and out all the time. It must not flicker."],
	["BACKSTAB", "One stands before you, one strikes from behind every few seconds."]]

var lab := LabScene.new()
var player: CharacterBody3D = null
var combat: Node = null
var hud: Hud = null
var mode: int = 0
var ready_now: bool = false
var old_way: bool = false
var help: bool = true
var ring: MeshInstance3D = null
var _t: float = 0.0
var _stab_s: float = 3.0
var _back_deg: float = 180.0

func _ready() -> void:
	var tier: float = -1.0
	for a in preload("res://play_all/tests.gd").words():
		match a.get_slice("=", 0):
			"tier": tier = float(a.get_slice("=", 1))
			"mode": mode = clampi(int(a.get_slice("=", 1)) - 1, 0, MODES.size() - 1)
			"old": old_way = a.get_slice("=", 1) == "1"
	process_physics_priority = 80
	lab.build(get_tree(), true, self)
	_start.call_deferred(tier)

func _start(tier: float) -> void:
	await lab.lend(get_tree(), tier, ARENA)
	player = lab.player
	combat = lab.combat
	ring = MeshInstance3D.new()
	ring.mesh = SphereMesh.new()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_color = Color(1.0, 0.25, 0.2, 0.10)
	ring.material_override = paint
	ring.visible = false
	add_child(ring)
	hud = Hud.new()
	lab.studio.get_parent().add_child(hud)
	hud.setup(self)
	switch_way(old_way)
	begin(mode)
	ready_now = true

func switch_way(old: bool) -> void:
	old_way = old
	player.set_new_view(not old)

func begin(which: int) -> void:
	mode = which
	_t = 0.0
	_stab_s = 3.0
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.thinkers.clear()
	var two: bool = mode in [1, 3]
	if (lab.foes.size() > 1) != two:
		lab.second(two)
	combat.reset_duel()
	player.revive(HOME)
	player.view_afresh()
	_put(0, HOME + Vector3(0.0, 0.0, -8.0))
	if two:
		_put(1, HOME + Vector3(3.0, 0.0, 8.0))
	player.is_locked_on = true
	player.lock_target = lab.foes[0]
	if mode < 2:
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		combat.thinkers.assign(lab.foes.slice(1))
	hud.say(MODES[mode][0], MODES[mode][1])

func _put(i: int, at: Vector3) -> void:
	lab.foes[i].global_position = at
	lab.foes[i].reset_physics_interpolation()
	var s: Dictionary = combat.target_stats[lab.foes[i]]
	s["vel"] = Vector3.ZERO
	s["ai_state"] = combat.AIState.IDLE
	s["hp"] = s["max_hp"]

func _physics_process(delta: float) -> void:
	if not ready_now or player.p5_camera_override:
		return
	_t += delta
	var me := Vector3(player.global_position.x, 1.0, player.global_position.z)
	if mode == 2: # round him and over the edge
		var way := Vector3(sin(_t * 0.35), 0.0, -cos(_t * 0.35))
		_walk(0, me + way * (3.6 + 1.7 * sin(_t * 2.6)), 9.0, delta)
	elif mode == 3:
		_stab(me, delta)

func _walk(i: int, to: Vector3, quick: float, delta: float) -> void:
	var one: Node3D = lab.foes[i]
	if int(combat.target_stats[one]["ai_state"]) in [combat.AIState.IDLE, combat.AIState.PURSUIT]:
		one.global_position = one.global_position.move_toward(to, quick * delta)
		combat.target_stats[one]["vel"] = Vector3.ZERO

func _stab(me: Vector3, delta: float) -> void:
	var front: Vector3 = lab.foes[0].global_position - me
	front.y = 0.0
	front = front.normalized() if front.length() > 0.3 else Vector3.FORWARD
	_walk(0, me + front * 2.0, 3.0, delta)
	var s: Dictionary = combat.target_stats[lab.foes[1]]
	if int(s["ai_state"]) == combat.AIState.IDLE:
		_stab_s -= delta
		combat.thinkers.clear()
		combat.ai_mode = combat.AIMode.STATIC_BAG
		_walk(1, me + front.rotated(Vector3.UP, deg_to_rad(_back_deg)) * 4.2, 7.0, delta)
		if _stab_s <= 0.0:
			_stab_s = randf_range(3.5, 6.0)
			_back_deg = [180.0, 130.0, -130.0, 160.0, -160.0][randi() % 5]
			combat.thinkers.assign([lab.foes[1]])
			combat.ai_mode = combat.AIMode.COMBO_ATTACKER
			s["combo_left"] = 1
			combat._begin_telegraph(s, lab.foes[1])

func _process(_delta: float) -> void:
	if ring != null and ring.visible:
		ring.global_position = player.get_global_transform_interpolated().origin
		var r: float = player.brain.way_out() if player.brain.fpp else player.brain.enter_m
		ring.scale = Vector3.ONE * 2.0 * r

func _unhandled_key_input(event: InputEvent) -> void:
	if not ready_now or not event.is_pressed() or event.is_echo():
		return
	var brain: RefCounted = player.brain
	match (event as InputEventKey).keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			begin((event as InputEventKey).keycode - KEY_1)
		KEY_F2:
			help = not help
		KEY_F3:
			switch_way(not old_way)
			hud.say("OLD SWITCH" if old_way else "NEW SWITCH", "F3 changes back")
		KEY_F4:
			ring.visible = not ring.visible
		KEY_BRACKETLEFT:
			brain.set_size(brain.enter_m - 0.25)
		KEY_BRACKETRIGHT:
			brain.set_size(brain.enter_m + 0.25)
		KEY_MINUS:
			player.set_glide(player.glide_s + 0.05)
		KEY_EQUAL:
			player.set_glide(player.glide_s - 0.05)
		KEY_M:
			hud.marks_on = not hud.marks_on
		_:
			return
	get_viewport().set_input_as_handled()
