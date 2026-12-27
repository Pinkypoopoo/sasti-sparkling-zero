extends "res://tools/target_clips.gd"

# The sprite test: Varkhen in the real arena on TARGET, shown three ways (3D, fixed pictures, drawn). Stills, or numbers.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 960x540 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/lab.gd -- <dir> do=<fight,close,orbit,turn,punch,fpp,cost> [modes=0,1,2] [dirs=16] [size=768] [film=1]
const SpriteBody := preload("res://sprite_lab/sprite_body.gd")
const Rubber := preload("res://sprite_lab/rubber.gd")
const Gear := preload("res://sprite_lab/gear.gd")
const NAMES: Array[String] = ["3d", "sprite", "drawn", "gear", "gearpen"] # gear = the 3D body with drawn-looking shadows, gearpen = the pen over that
var him: Node3D = null
var foe: Node3D = null
var now: int = 0
var gear: RefCounted = Gear.new()
var dressed: bool = false

func _main() -> void:
	await _ready_scene()
	var ds: Node = player.data_store
	ds.tuning["vrm_blink_s"] = 60.0
	ds.tuning["rival_hp_mult"] = 40.0
	for key in ["target_grain", "a5_motes"]:
		ds.tuning[key] = 0.0
	await _marks(5.0)
	him = _wear(player, player.visual_root, player.custom_model_root, 20)
	foe = _wear(rival, _rival_front(), _rival_model(), 19)
	for part in str(opt.get("do", "fight")).split(",", false):
		for m in str(opt.get("modes", "0,1,2")).split(",", false):
			now = int(m)
			if now >= 3 and not dressed:
				var t: int = Time.get_ticks_msec()
				gear.dress(player.custom_model_root)
				for kv in str(opt.get("gear", "")).split("+", false):
					gear.tune(kv.get_slice(":", 0), float(kv.get_slice(":", 1)))
				dressed = true
				print("DRESSED %d ms" % (Time.get_ticks_msec() - t))
			elif now < 3 and dressed:
				gear.undress()
				dressed = false
			for one in [him, foe]:
				one.dirs = int(opt.get("dirs", "16"))
				one.mode = [0, 1, 2, 0, 2][now]
			await call("_do_" + part)
			_own_cam_off()
	print("LAB_END")
	quit()

func _lens() -> Camera3D:
	return own_cam if own_cam != null else player.camera

func _wear(who: Node3D, front: Node3D, model: Node3D, layer_no: int) -> Node3D:
	var one: Node3D = SpriteBody.new()
	root.add_child(one)
	one.size_px = int(opt.get("size", "768"))
	one.setup(who, front, model, _lens, layer_no)
	return one

func _rival_model() -> Node3D:
	var skel: Node = rival.find_children("*", "Skeleton3D", true, false)[0]
	var top: Node = skel
	while top.get_parent() != rival and top.find_children("*", "AnimationPlayer", true, false).is_empty():
		top = top.get_parent()
	return top as Node3D

func _rival_front() -> Node3D:
	var v: Node = rival.get_node_or_null("VisualRoot")
	return v as Node3D if v != null else rival

func _shoot(shot: String) -> void:
	await _save("%s_%s" % [shot, NAMES[now]])

func _still() -> void: # his pose stands, the lens may move
	player.active_anim_player.play("idle")
	player.current_anim_clip = "idle"
	player.slash_anim_lock = 999.0
	player.active_anim_player.seek(0.0, true)
	player.active_anim_player.pause()

func _do_fight() -> void: # the game's own shoulder camera
	await _marks(5.0)
	await _shoot("fight")

func _do_close() -> void:
	await _marks(9.0)
	_still()
	player.p5_camera_override = true
	await _frames(20)
	var h: Vector3 = _head()
	_look_from(h + _ahead().rotated(Vector3.UP, deg_to_rad(33.0)) * 1.0 + Vector3(0.0, -0.04, 0.0), h + Vector3(0.0, -0.05, 0.0), 40.0, 0.0)
	await _frames(12)
	await _shoot("close")

# The whole man from the front and from the side of the shoulder, standing still.
func _do_body() -> void:
	await _marks(9.0)
	_still()
	await _frames(20)
	var mid: Vector3 = player.global_position
	for a in [28.0, -70.0, 160.0]:
		_look_from(mid + _ahead().rotated(Vector3.UP, deg_to_rad(a)) * 3.4 + Vector3(0.0, 0.35, 0.0), mid + Vector3(0.0, 0.12, 0.0), 42.0, 0.0)
		await _frames(12)
		await _shoot("body_%d" % int(a))

# The lens walks round him in small steps; only the lens moves.
func _do_orbit() -> void:
	await _marks(9.0)
	_still()
	rival.visible = false
	player.p5_camera_override = true
	await _frames(20)
	var step: float = float(opt.get("step", "5"))
	var a: float = float(opt.get("from", "0"))
	var mid: Vector3 = player.global_position
	while a < float(opt.get("to", "90")) + 0.01:
		_look_from(mid + _ahead().rotated(Vector3.UP, deg_to_rad(a)) * 4.2 + Vector3(0.0, 0.55, 0.0), mid, 40.0, 0.0)
		await _frames(2)
		await _shoot("orbit_%05.1f" % a)
		a += step
	rival.visible = true

# A blow, from its first drawing to the end of the recoil: `cam` side or game; rubber=0 leaves the mesh as it is.
func _do_punch() -> void:
	for kind in str(opt.get("blow", "heavy")).split("+", false):
		await _marks(2.4)
		var landed: Array = [false]
		var note := func(_m: int) -> void: landed[0] = true
		combat.blow_landed.connect(note)
		if kind == "heavy":
			combat.trigger_heavy_attack()
		else:
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		if opt.get("rubber", "1") == "1":
			_rub(him).play("heavy", _middle_of.bind(player), _toward())
		var after: int = 0
		for i in range(80):
			if opt.get("cam", "side") == "side":
				var mid: Vector3 = (player.global_position + rival.global_position) * 0.5
				var way: Vector3 = _toward().rotated(Vector3.UP, deg_to_rad(float(opt.get("angle", "82"))))
				_look_from(mid + way * float(opt.get("far", "3.2")) + Vector3(0.0, 0.45, 0.0), mid + Vector3(0.0, 0.35, 0.0), 44.0, 0.0)
			if landed[0]:
				after += 1
				if after == 1:
					_smash(kind)
			await _tock()
			if (not landed[0] and i % 4 == 0 and opt.get("before", "0") == "1") or (landed[0] and after in [1, 4, 7, 10, 14, 20]):
				await _shoot("punch_%s_%s%02d" % [kind, "b" if not landed[0] else "c", i if not landed[0] else after])
			if after > 20:
				break
		combat.blow_landed.disconnect(note)
		_own_cam_off()
		await _wait(0.4)

func _fist_and_head(kind: String) -> Array[Vector3]:
	var skel: Skeleton3D = player.active_skeleton
	var rs: Skeleton3D = rival.find_children("*", "Skeleton3D", true, false)[0]
	return [(skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_R" if kind == "heavy" else "Hand_L"))).origin, _head_of(rs)]

func _head_of(rs: Skeleton3D) -> Vector3:
	return (rs.global_transform * rs.get_bone_global_pose(rs.find_bone("Head"))).origin

func _middle_of(who: Node3D) -> Vector3:
	return who.get_global_transform_interpolated().origin

# The struck head: the jaw goes with the fist, the rest of the skull stays behind for a moment.
func _smash(kind: String) -> void:
	var p: Array[Vector3] = _fist_and_head(kind)
	print("REACH %s fist to head bone %.3f m" % [kind, p[0].distance_to(p[1])])
	if opt.get("rubber", "1") != "1":
		return
	var rs: Skeleton3D = rival.find_children("*", "Skeleton3D", true, false)[0]
	var side: Vector3 = _toward().cross(Vector3.UP)
	_rub(foe).play("jaw_heavy" if kind == "heavy" else "jaw_light", func() -> Vector3: return _head_of(rs) + Vector3(0.0, -0.005, 0.0) - _toward() * 0.03, (_toward() + side * 0.9 + Vector3.DOWN * 0.25).normalized(), 0.11)

func _rub(one: Node3D) -> RefCounted:
	if one.rubber == null:
		one.rubber = Rubber.new()
		one.rubber.setup(one.model)
	return one.rubber

func _tock() -> void:
	for one in [him, foe]:
		if one.rubber != null:
			one.rubber.tick(1.0 / 60.0)
	await _frames(1)

func _do_dash() -> void:
	await _marks(16.0)
	var start: Vector3 = player.global_position
	var way: Vector3 = _toward()
	var side: Vector3 = way.rotated(Vector3.UP, deg_to_rad(80.0))
	player.trigger_dash(way)
	if opt.get("rubber", "1") == "1":
		_rub(him).play("dash", _middle_of.bind(player), way)
	for i in range(30):
		var at: Vector3 = _middle_of(player)
		_look_from(at + side * 4.6 + Vector3(0.0, 0.3, 0.0), at + way * -0.3, 44.0, 0.0)
		await _tock()
		if i % 3 == 2:
			await _shoot("dash_%02d" % i)
	print("DASHED %.2f m" % start.distance_to(player.global_position))

func _do_fpp() -> void:
	player.data_store.tuning["cam_view_lock"] = 2.0
	await _marks(2.4)
	await _shoot("fpp")
	player.data_store.tuning["cam_view_lock"] = 1.0
	await _frames(30)

# What the picture costs in orders and triangles. These counts are exact without a graphics chip; milliseconds are not measured here.
func _do_cost() -> void:
	await _marks(5.0)
	await _frames(4)
	var vps: Array = [root.get_viewport_rid(), him.photo().get_viewport_rid(), him._draw.get_viewport_rid()]
	var row: String = "COST %s" % NAMES[now]
	for v in vps:
		row += " | calls %d tris %d" % [RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)]
	var before: int = him.photos
	await _wait(2.0)
	print("%s | pictures in 2 s %d" % [row, him.photos - before])
