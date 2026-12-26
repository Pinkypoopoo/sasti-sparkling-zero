extends "res://tools/target_clips.gd"

# Every move of the fighter and the changes between them, started the way the game starts them, filmed at 60 pictures a second (play it back at 15 = quarter speed).
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 960x540 --fixed-fps 60 --write-movie <file.avi> -s res://tools/move_film.gd -- <dir> view=<side|front|tpp|fpp> [only=idle,walk] [set=...] [arena=2]
# Prints MOVE <name> <first frame>, and with audit=1 the same measurements as tools/anim_audit.gd, taken from the pose that is really shown.
const Limits := preload("res://pose_limits.gd")
const LIST: Array[String] = ["idle", "walk", "walk_back", "walk_side", "run", "run_stop", "dash_f", "dash_b", "dash_l", "dash_r", "jump", "light", "heavy", "guard", "parry", "hurt_light", "hurt_heavy", "knockdown",
	"idles", "block", "ki_tap", "ki_hold", "cast", "dash_light", "run_heavy", "tired", "win", "lose",
	"w_draw", "w_idle", "w_walk", "w_run", "w_light", "w_heavy", "w_guard", "w_sheath"]

var view: String = "side"
var _body: RefCounted = null
var _move: String = ""
var _worst: Dictionary = {}
var _last: Dictionary = {}
var _t0: int = 0

func _main() -> void:
	opt["set"] = str(opt["set"])
	view = str(opt.get("view", "side"))
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.data_store.tuning["cam_view_lock"] = 2.0 if view == "fpp" else 1.0
	_body = Limits.new()
	_body.setup(player.active_skeleton)
	player.active_skeleton.skeleton_updated.connect(func() -> void: if _move != "": _measure())
	var only: PackedStringArray = str(opt.get("only", "")).split(",", false)
	for m in LIST:
		if not only.is_empty() and not only.has(m):
			continue
		await _stand(9.0 if m in ["w_run", "w_walk", "run", "run_stop", "dash_f", "dash_light", "run_heavy", "ki_tap", "ki_hold", "cast", "walk"] else (2.2 if m in ["light", "heavy", "parry", "w_light", "w_heavy"] else 3.2))
		_move = m
		_worst = {}
		_last = {}
		_t0 = Engine.get_process_frames()
		print("MOVE %s %d" % [m, _t0])
		await call("_do_" + m)
		await _wait(0.35)
		_report()
	print("CLIP_END %d" % Engine.get_process_frames())
	quit()

func _stand(gap: float) -> void:
	_stick(Vector2.ZERO)
	_move = ""
	await _marks(gap)

func _frames(n: int) -> void:
	for _i in range(n):
		if view in ["side", "front"] and player != null and _body != null:
			var at: Vector3 = player.global_position
			var way: Vector3 = _toward()
			_seen = at if _seen == Vector3.ZERO or _seen.distance_to(at) > 4.0 else _seen.lerp(at, 0.35)
			var from: Vector3 = way.rotated(Vector3.UP, deg_to_rad(-62.0 if view == "side" else -18.0)) * 4.7
			_look_from(_seen + from + Vector3(0.0, 0.25, 0.0), _seen + Vector3(0.0, 0.12, 0.0), 32.0, 0.0)
		elif own_cam != null:
			own_cam.make_current()
		await process_frame

func _measure() -> void:
	var skel: Skeleton3D = player.active_skeleton
	var t: float = float(Engine.get_process_frames() - _t0) / 60.0
	for f in _body.check(skel):
		if not _worst.has(f["what"]) or float(f["by"]) > float(_worst[f["what"]][0]):
			_worst[f["what"]] = [f["by"], t, player.current_anim_clip]
	var now: Dictionary = {}
	for n in ["Hand_L", "Hand_R", "Elbow_L", "Elbow_R", "Head", "Foot_L", "Foot_R", "Hips"]:
		now[n] = skel.global_transform * skel.get_bone_global_pose(skel.find_bone(n)).origin - player.global_position
	if not _last.is_empty():
		for n in now:
			var jump: float = (now[n] as Vector3).distance_to(_last[n])
			var key: String = "jump " + n
			if jump > 0.35 and (not _worst.has(key) or jump > float(_worst[key][0])):
				_worst[key] = [jump, t, player.current_anim_clip]
	_last = now

func _report() -> void:
	for key in _worst:
		print("WRONG %s | %s | +%.2f at %.2f s | clip %s" % [_move, key, _worst[key][0], _worst[key][1], _worst[key][2]])

func _stick(v: Vector2) -> void:
	player.is_left_dragging = v != Vector2.ZERO
	player.left_touch_id = 5 if v != Vector2.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	player.left_touch_current = player.left_touch_start + v

func _locked() -> void:
	player.is_locked_on = true
	player.lock_target = rival

func _do_idle() -> void:
	await _wait(2.6)

func _do_walk() -> void:
	_stick(Vector2(0.0, -26.0))
	await _wait(1.6)
	_stick(Vector2.ZERO)

func _do_walk_back() -> void:
	_stick(Vector2(0.0, 26.0))
	await _wait(1.4)
	_stick(Vector2.ZERO)

func _do_walk_side() -> void:
	_stick(Vector2(26.0, 0.0))
	await _wait(1.4)
	_stick(Vector2.ZERO)

func _do_run() -> void:
	_stick(Vector2(-60.0, 0.0))
	await _wait(1.6)
	_stick(Vector2.ZERO)

func _do_run_stop() -> void:
	_stick(Vector2(0.0, -60.0))
	await _wait(0.45)
	_stick(Vector2.ZERO)
	await _wait(0.5)

func _dash(turn: float) -> void:
	_locked()
	player.trigger_dash(_toward().rotated(Vector3.UP, deg_to_rad(turn)))
	await _wait(0.7)

func _do_dash_f() -> void:
	await _dash(0.0)

func _do_dash_b() -> void:
	await _dash(180.0)

func _do_dash_l() -> void:
	await _dash(90.0)

func _do_dash_r() -> void:
	await _dash(-90.0)

func _do_jump() -> void:
	player.request_jump()
	await _wait(1.3)

func _do_light() -> void:
	for _i in range(3):
		combat.tap_combo_last_ms = Time.get_ticks_msec() # filming is slower than playing: the string must not run out
		combat.trigger_tap_attack()
		await _wait(0.33)
	await _wait(0.6)

func _do_heavy() -> void:
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _wait(1.0)

func _do_guard() -> void:
	combat.set_pc_guard(true)
	await _wait(0.8)
	combat.set_pc_guard(false)
	await _wait(0.3)

# Left alone for a while: breathing, restless, a taunt.
func _do_idles() -> void:
	player.data_store.tuning["target_taunt_s"] = 5.6
	await _marks(6.0)
	await _wait(8.6)
	player.data_store.tuning["target_taunt_s"] = 7.0

# Three blows of the rival stop against his guard.
func _do_block() -> void:
	combat.set_pc_guard(true)
	await _wait(0.45)
	for _i in range(3):
		combat.parry_window_timer = 0.0
		var s: Dictionary = combat.target_stats[rival]
		s["telegraph_kind"] = "PARRIABLE"
		s["posture"] = 0.0
		combat._resolve_enemy_strike_on_player(rival, s)
		await _wait(0.62)
	combat.set_pc_guard(false)
	await _wait(0.3)

func _do_parry() -> void:
	combat._perform_deflect_parry(rival, combat.target_stats[rival], false)
	await _wait(1.0)

func _do_hurt_light() -> void:
	player.apply_hitstun(0.2, -_toward() * 5.0)
	await _wait(0.6)

func _do_hurt_heavy() -> void:
	player.apply_hitstun(0.36, -_toward() * 11.0 + Vector3.UP * 3.0)
	await _wait(0.9)

func _do_knockdown() -> void:
	player.trigger_ragdoll_ko(1.15, -_toward() * 9.0 + Vector3.UP * 6.0)
	await _wait(2.3)

func _do_ki_tap() -> void:
	combat.magic.element = ""
	combat.magic.cast("fire", 0.05)
	await _wait(0.9)

func _do_ki_hold() -> void:
	combat.left_weave_touch_id = 77
	var began: int = Engine.get_process_frames()
	combat.magic.pick("UP")
	while float(Engine.get_process_frames() - began) / 60.0 < 1.75:
		combat.left_press_time = Time.get_ticks_msec() / 1000.0 - float(Engine.get_process_frames() - began) / 60.0
		await _frames(1)
	combat.magic.release()
	combat.left_weave_touch_id = -1
	await _wait(1.0)

func _do_cast() -> void:
	combat.right_touch_id = 78
	combat.left_weave_touch_id = 77
	combat._begin_dual_cast(false)
	await _wait(1.4)
	combat._release_dual_cast()
	await _wait(1.0)

func _do_dash_light() -> void:
	await _dash(0.0)
	await _do_light()

func _do_run_heavy() -> void:
	_stick(Vector2(0.0, -60.0))
	await _wait(0.3)
	_stick(Vector2.ZERO)
	await _do_heavy()

func _do_tired() -> void:
	player.hp = player.max_hp * 0.15
	await _wait(3.7)
	player.hp = player.max_hp

# With the weapon in his hands; the first of them draws it if nobody has.
func _arm(on: bool) -> void:
	if player.weapon_armed() != on:
		player.toggle_weapon()
		await _wait(0.9)

func _do_w_draw() -> void:
	await _arm(true)

func _do_w_idle() -> void:
	await _arm(true)
	await _wait(1.8)

func _do_w_walk() -> void:
	await _arm(true)
	await _do_walk()

func _do_w_run() -> void:
	await _arm(true)
	await _do_run()

func _do_w_light() -> void:
	await _arm(true)
	for _i in range(3):
		combat.tap_combo_last_ms = Time.get_ticks_msec()
		combat.trigger_tap_attack()
		await _wait(0.42)
	await _wait(0.7)

func _do_w_heavy() -> void:
	await _arm(true)
	await _do_heavy()

func _do_w_guard() -> void:
	await _arm(true)
	await _do_guard()

func _do_w_sheath() -> void:
	await _arm(true)
	await _arm(false)

func _do_win() -> void:
	combat.result_state = "VICTORY"
	await _wait(2.2)
	combat.result_state = ""

func _do_lose() -> void:
	player.is_defeated = true
	player.trigger_ragdoll_ko(1.4, -_toward() * 7.0 + Vector3.UP * 5.0)
	await _wait(2.4)
	player.is_defeated = false
