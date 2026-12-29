extends "res://tools/target_clips.gd"

# The sprite test: Varkhen in the real arena on TARGET, shown three ways (3D, fixed pictures, drawn). Stills, or numbers.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 960x540 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/lab.gd -- <dir> do=<fight,close,orbit,turn,punch,fpp,cost> [modes=0,1,2] [dirs=16] [size=768] [film=1]
const SpriteBody := preload("res://sprite_lab/sprite_body.gd")
const Rubber := preload("res://sprite_lab/rubber.gd")
const Gear := preload("res://sprite_lab/gear.gd")
# Two drawings of a face that is being struck, in the numbers of the drawn face (target_face.gd PARAMS): the mouth torn to one side, one eye shut, one wide.
const SMASHED: Array[Dictionary] = [
	{"brow_in": [-0.5, 1.0], "brow_out": [-0.3, 0.9], "lid": [0.12, 1.35], "low_lid": [0.9, 0.0], "iris": 0.45, "pupil": 0.35, "open": 3.4, "upper": 0.42, "teeth_up": 1.3, "teeth_low": 1.2, "mouth_x": 0.8, "mouth_w": 1.2, "corner_out": [1.4, -0.2],
		"corner_up": [0.7, -1.1], "cheek": [1.2, 0.0], "cheek_line": [1.5, 1.0], "eye_line": 1.5, "jaw": 1.1, "nose_line": 1.2, "frown": 1.5, "head_line": 1.0, "sweat": 1.2},
	{"brow_in": [0.4, 1.2], "brow_out": [0.4, 0.9], "lid": [1.3, 1.35], "iris": 0.4, "pupil": 0.2, "open": 4.2, "upper": 0.36, "teeth_up": 1.2, "teeth_low": 1.2, "tongue": 0.7, "mouth_x": 0.6, "mouth_w": 1.05, "corner_out": [0.9, 0.1],
		"corner_up": [0.2, -0.9], "cheek_line": 1.3, "eye_line": 1.2, "jaw": 1.5, "head_line": 1.2, "sweat": 1.2}]
const Angles := preload("res://sprite_lab/angles.gd")
const NAMES: Array[String] = ["3d", "sprite", "drawn", "gear", "gearpen"] # gear = the 3D body with drawn-looking shadows, gearpen = the pen over that
var him: Node3D = null
var foe: Node3D = null
var now: int = 0
var gear: RefCounted = Gear.new()
var dressed: bool = false
var foe_gear: RefCounted = Gear.new()

func _main() -> void:
	await _ready_scene()
	var ds: Node = player.data_store
	ds.tuning["vrm_blink_s"] = 60.0
	ds.tuning["rival_hp_mult"] = 40.0
	for key in ["target_grain", "a5_motes"]:
		ds.tuning[key] = 0.0
	await _marks(5.0)
	ds.tuning["look4"] = opt.get("look4", "0") == "1" # the switch of the game itself; use it with modes=0
	for key in ["look4_tufts", "look4_favour", "look4_shapes", "look4_hair"]:
		if opt.has(key):
			ds.tuning[key] = float(opt[key])
	ds.tuning["look4_hold"] = float(opt.get("hold", "0"))
	ds.tuning["look4_flat"] = float(opt.get("flat", "1"))
	ds.tuning["motion_fps"] = float(opt.get("fps", "60"))
	ds.tuning["look4_timing"] = float(opt.get("timing", "1"))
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
			player.data_store.tuning["target_grade"] = float(opt.get("grade", "0.28")) if now >= 3 else 0.6
			him.look = {"brush": 0.0, "tones": 0.0, "inner": 0.25} if now == 4 else {"brush": 3.0, "tones": 0.75, "inner": 1.0}
			for one in [him, foe]:
				one.dirs = int(opt.get("dirs", "16"))
				one.mode = [0, 1, 2, 0, 2][now]
			await call("_do_" + part)
			_own_cam_off()
	print("LAB_END")
	quit()

# Do not switch RenderingServer.render_loop_enabled off here to save time: Godot 4.7 then waits for ever as soon as a new material or shader comes along.
func _frames(n: int) -> void:
	for _i in range(n):
		if now >= 3 and dressed and is_instance_valid(player.custom_model_root):
			gear.light(_lens(), player.custom_model_root)
			if not foe_gear._was.is_empty():
				foe_gear.light(_lens(), _rival_model())
		await super(1)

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

# The blow as it should be: his fist on her jaw, set by hand, no sparks before it. Three drawings: just before, the jaw carried away, thrown back.
func _do_smash() -> void:
	await _marks(1.6)
	var clip: String = str(opt.get("clip", "light_2"))
	var skel: Skeleton3D = player.active_skeleton
	var rs: Skeleton3D = rival.find_children("*", "Skeleton3D", true, false)[0]
	if now >= 3 and rs.owner != null and str((_rival_model().get_meta("vrm_fighter", {}) as Dictionary).get("roster", "")).begins_with("target/"):
		foe_gear.dress(_rival_model())
	player.active_anim_player.play(clip)
	player.current_anim_clip = clip
	player.slash_anim_lock = 999.0
	player.active_anim_player.seek(float(opt.get("frame", "2.5")) / 24.0, true)
	player.active_anim_player.pause()
	await _frames(3)
	var way: Vector3 = _toward()
	for one in [rival, player, combat]:
		one.set_physics_process(false)
		one.set_process(false)
	var front: Vector3 = rs.global_transform.basis.z
	rival.rotate_y(atan2(-way.x, -way.z) - atan2(front.x, front.z))
	for i in range(24):
		_bring(rs, skel, way)
		await _frames(1)
	print("HEIGHT fist %.2f head %.2f" % [_fist(skel).y, _head_of(rs).y])
	var side: Vector3 = way.rotated(Vector3.UP, deg_to_rad(float(opt.get("angle", "78"))))
	var mid: Vector3 = _head_of(rs) - way * float(opt.get("back", "0.22")) + Vector3(0.0, -0.06, 0.0)
	var face: Node = rs.get_node_or_null("TargetFace")
	var body: AnimationPlayer = foe.ap
	for part in str(opt.get("parts", "0,1,2")).split(",", false):
		if part != "0" and face != null:
			face.forced = "smashed"
			face.forced_values = SMASHED[int(part) - 1]
			for _k in range(6): # these stills are single drawings: the face is there at once
				face._choose(rs)
				for j in range(face.shown.size()):
					face.shown[j] = face._goal[j]
		if part != "0" and body != null and body.has_animation(str(opt.get("hurt", "hurt"))):
			body.play(str(opt.get("hurt", "hurt")))
			body.seek(float(str(opt.get("hurt_at", "0.5,2")).get_slice(",", int(part) - 1)) / 24.0, true)
			body.pause()
		for i in range(8):
			_look_from(mid + side * float(opt.get("far", "1.7")) + Vector3(0.0, 0.05, 0.0), mid, 44.0, 0.0)
			if i == 0 and part == "1":
				_rub(foe).play("jaw_heavy", func() -> Vector3: return _head_of(rs) + Vector3.DOWN * 0.005 - way * 0.06, (way * 0.9 + Vector3.DOWN * 0.35).normalized(), 0.105)
			elif i == 0 and part == "2":
				_rub(foe).tick(3.5 / 24.0)
			_bring(rs, skel, way, 0.10 if part == "2" else 0.0)
			await _frames(1)
		await _shoot("smash_" + part)
	for one in [rival, player, combat]:
		one.set_physics_process(true)
		one.set_process(true)
	_rub(foe).tick(1.0)
	if face != null:
		face.forced = ""
		face.forced_values = {}
	foe_gear.undress()

func _fist(skel: Skeleton3D) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(str(opt.get("hand", "Hand_R")))).origin

func _bring(rs: Skeleton3D, skel: Skeleton3D, way: Vector3, off: float = 0.0) -> void:
	rival.global_position += _fist(skel) + way * (float(opt.get("gap", "0.17")) + off) + Vector3.UP * float(opt.get("up", "0.07")) - _head_of(rs)

# Is he drawn 12, 24 or 60 times a second? Counts how many different poses the right hand takes in one second, stepped and smooth.
func _do_steps() -> void:
	for smooth in [false, true]:
		_smooth(smooth)
		for move in ["idle", "heavy"]:
			await _marks(2.4 if move == "heavy" else 6.0)
			if move == "heavy":
				combat.trigger_heavy_attack()
			var seen: Dictionary = {}
			for i in range(60):
				await _frames(1)
				var sk: Skeleton3D = player.active_skeleton
				seen[str(sk.get_bone_global_pose(sk.find_bone("Hand_R")).origin.snappedf(0.00001))] = 1
			print("STEPS %s %s: %d poses in 60 frames" % [move, "smooth" if smooth else "stepped", seen.size()])

func _smooth(on: bool) -> void:
	player.data_store.tuning["anim_stepped_12fps"] = not on
	player.data_store.tuning["target_cloth_step"] = 0.0 if on else 1.0

# A few seconds of fight with the game's own camera, picture by picture (60 a second): film=<name>, smooth=0/1.
func _do_film() -> void:
	_smooth(opt.get("smooth", "0") == "1")
	player.data_store.tuning["reduce_flash"] = opt.get("calm", "1") == "1"
	await _marks(9.0)
	if now >= 3 and opt.get("foe", "0") == "1":
		foe_gear.dress(_rival_model())
	var shot: int = 0
	for i in range(int(opt.get("len", "230"))):
		match i:
			20:
				player.trigger_dash(_toward())
				if now >= 3:
					_rub(him).play("dash", _middle_of.bind(player), _toward())
			62, 82, 102:
				combat.tap_combo_last_ms = Time.get_ticks_msec()
				combat.trigger_tap_attack()
			150:
				combat.trigger_heavy_attack()
				if now >= 3:
					_rub(him).play("heavy", _middle_of.bind(player), _toward())
		await _tock()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/f_%04d.jpg" % [out, shot], 0.92)
		shot += 1
	print("FILM %d" % shot)

# A flat body with real 3D blades on it, seen from exactly one of the fixed directions and from the middle between two.
func _do_attach() -> void:
	await _marks(9.0)
	_still()
	him.solid = PackedStringArray(["Prop_Blade", "VRM_Arms"]) if opt.get("solid", "1") == "1" else PackedStringArray()
	await _frames(20)
	var mid: Vector3 = player.global_position
	var step: float = 360.0 / float(him.dirs)
	for a in [-3.0 * step, -2.5 * step + 0.5]:
		_look_from(mid + _ahead().rotated(Vector3.UP, deg_to_rad(180.0 + a)) * 2.9 + Vector3(0.0, 0.5, 0.0), mid + Vector3(0.0, 0.3, 0.0), 36.0, 0.0)
		await _frames(8)
		await _shoot("attach_%.0f" % absf(a))
	him.solid = PackedStringArray()

# The pictures themselves: every direction and height of some drawings, to weigh them.
func _do_bake() -> void:
	print("BAKE")
	await _marks(9.0)
	_still()
	him.mode = SpriteBody.SPRITE
	him.resize(int(opt.get("px", "512")))
	var c: Vector3 = him.middle()
	for shot in str(opt.get("poses", "idle:0,heavy:2,heavy:5,light_2:3,run:2,guard:4")).split(",", false):
		player.active_anim_player.play(shot.get_slice(":", 0))
		player.current_anim_clip = shot.get_slice(":", 0)
		player.active_anim_player.seek(float(shot.get_slice(":", 1)) / 24.0, true)
		player.active_anim_player.pause()
		await _frames(12)
		him.set_process(false)
		for h in range(him.heights.size()):
			for d in range(him.dirs):
				him.aim_fixed(d, h, c)
				him.snap()
				await _frames(1)
				await RenderingServer.frame_post_draw
				him.photo().get_texture().get_image().save_png("%s/s_%s_%d_%02d.png" % [out, shot.replace(":", "_"), h, d])
		him.set_process(true)

func _do_fpp() -> void:
	player.p5_camera_override = false
	if now >= 3:
		gear.undress()
		dressed = false
	player.data_store.tuning["cam_view_lock"] = 2.0
	await _marks(2.4)
	if now >= 3: # the hero build is made to be seen from outside, so his own eyes see the plain build; dressed now, over the game's first-person ink
		gear.hero = 0.0
		gear.dress(player.custom_model_root)
		dressed = true
		await _frames(6)
	await _shoot("fpp")
	player.data_store.tuning["cam_view_lock"] = 1.0
	if now >= 3:
		gear.undress()
		gear.hero = 1.0
		await _frames(30)
		gear.dress(player.custom_model_root)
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

# His head as a pile of flat drawings on the head bone (layers=1), against the real one (layers=0). The drawings are photographed from the front, each part
# alone, so what a nearer sheet covers is there too. Every sheet stands at the depth its part has on the model. The lens walks round.
func _do_layers() -> void:
	await _marks(9.0)
	_still()
	player.p5_camera_override = true
	await _frames(20)
	var head: MeshInstance3D = him.model.find_children("Slot_HeadMask*", "MeshInstance3D", true, false)[0]
	var whole: Mesh = head.mesh
	var skel: Skeleton3D = player.active_skeleton
	var h: Vector3 = _head()
	var ahead: Vector3 = _face_way(skel)
	var angles: PackedStringArray = str(opt.get("angles", "0,10,20,30,45,60")).split(",", false)
	for a in angles:
		_face_from(h, ahead, float(a))
		await _frames(6)
		await _shoot("layers_real_%s" % a)
	var photo_cam: Camera3D = him._cam
	him.resize(1536)
	photo_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	photo_cam.size = 0.62
	photo_cam.near = 0.05
	photo_cam.far = 4.0
	var hold := Node3D.new()
	root.add_child(hold)
	var own: int = head.layers
	for from in str(opt.get("sets", "0")).split(",", false): # one pile per direction it was drawn from
		var way: Vector3 = ahead.rotated(Vector3.UP, deg_to_rad(float(from)))
		var pile := Node3D.new()
		pile.set_meta("from", float(from))
		hold.add_child(pile)
		for part in ["back", "skin", "face", "front"]:
			var cut: Array = _only(whole, part)
			head.mesh = cut[0]
			head.layers = him.bit
			photo_cam.global_position = h + way * 2.0
			photo_cam.look_at(h)
			await _frames(2)
			him.snap()
			await _frames(2)
			await RenderingServer.frame_post_draw
			var pic := ImageTexture.create_from_image(him.photo().get_texture().get_image())
			var q := MeshInstance3D.new()
			q.mesh = QuadMesh.new()
			(q.mesh as QuadMesh).size = Vector2.ONE * 0.62
			var m := ShaderMaterial.new()
			m.shader = load("res://sprite_lab/picture.gdshader")
			m.set_shader_parameter("tex", pic)
			m.set_shader_parameter("gain", SpriteBody.GAIN)
			q.material_override = m
			pile.add_child(q)
			q.global_transform = Transform3D(Basis.looking_at(-way, Vector3.UP), h + way * float(cut[1]))
			print("LAYER %s %s depth %.3f m" % [from, part, cut[1]])
			pic.get_image().save_png("%s/layer_%s_%s.png" % [out, from, part])
	head.mesh = whole
	head.layers = 0
	for a in angles:
		_face_from(h, ahead, float(a))
		var best: Node3D = hold.get_child(0)
		for pile in hold.get_children():
			if absf(float(pile.get_meta("from")) - float(a)) < absf(float(best.get_meta("from")) - float(a)):
				best = pile
		for pile in hold.get_children():
			pile.visible = pile == best
		await _frames(6)
		await _shoot("layers_flat_%s" % a)
	hold.queue_free()
	head.layers = own

func _face_way(skel: Skeleton3D) -> Vector3:
	var i: int = skel.find_bone("Head")
	var b: Basis = skel.global_transform.basis * skel.get_bone_global_pose(i).basis.orthonormalized() * skel.get_bone_global_rest(i).basis.orthonormalized().inverse()
	return (b * Vector3.BACK * Vector3(1.0, 0.0, 1.0)).normalized()

func _face_from(h: Vector3, ahead: Vector3, a: float) -> void:
	_look_from(h + ahead.rotated(Vector3.UP, deg_to_rad(a)) * 1.0, h, 34.0, 0.0)

# The head mesh with one part of it left, and how far in front of the bone that part's visible side stands (rest pose).
func _only(whole: Mesh, part: String) -> Array:
	var made := ArrayMesh.new()
	var deep: PackedFloat32Array = []
	var bone: Vector3 = player.active_skeleton.get_bone_global_rest(player.active_skeleton.find_bone("Head")).origin
	for s in range(whole.get_surface_count()):
		var a: Array = whole.surface_get_arrays(s)
		var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var kind: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var keep: PackedInt32Array = []
		for t in range(0, idx.size(), 3):
			var i: int = idx[t]
			var hair: bool = s == 0 and int(round(kind[i].x)) == 2
			var mine: bool = false
			match part:
				"back": mine = hair and at[i].z - bone.z < 0.02
				"front": mine = hair and at[i].z - bone.z >= 0.02
				"skin": mine = s == 0 and not hair
				"face": mine = s == 1
			if mine:
				keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
				if nrm[i].z > 0.3:
					deep.append(at[i].z - bone.z)
		if keep.is_empty():
			keep = [0, 0, 0]
		a[Mesh.ARRAY_INDEX] = keep
		var custom: int = whole.surface_get_format(s) & ((7 << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (7 << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (7 << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (7 << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT))
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, custom)
		made.surface_set_material(s, whole.surface_get_material(s))
	deep.sort()
	return [made, deep[deep.size() >> 1] if not deep.is_empty() else 0.0]

# Milliseconds of the graphics chip, only worth something on a real one: bench=<seconds>. Standing 5 m apart, then the lens walks round him (new pictures).
func _do_bench() -> void:
	await _marks(5.0)
	var vps: Array = [root.get_viewport_rid(), him.photo().get_viewport_rid(), him._draw.get_viewport_rid(), foe.photo().get_viewport_rid(), foe._draw.get_viewport_rid()]
	for v in vps:
		RenderingServer.viewport_set_measure_render_time(v, true)
	for walk in [false, true]:
		await _wait(1.0)
		var gpu: PackedFloat32Array = []
		var whole: PackedFloat32Array = []
		var mid: Vector3 = player.global_position
		var start: int = Time.get_ticks_msec()
		var last: int = Time.get_ticks_usec()
		var i: int = 0
		while Time.get_ticks_msec() - start < int(float(opt.get("bench", "10")) * 1000.0):
			if walk:
				_look_from(mid + _ahead().rotated(Vector3.UP, float(i) * 0.02) * 3.2 + Vector3(0.0, 0.5, 0.0), mid, 42.0, 0.0)
			await _frames(1)
			var ms: float = 0.0
			for v in vps:
				ms += RenderingServer.viewport_get_measured_render_time_gpu(v)
			gpu.append(ms)
			whole.append(float(Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
			i += 1
		gpu.sort()
		whole.sort()
		var n: int = gpu.size()
		print("BENCH %s %s | gpu ms middle %.2f, worst 1 in 100 %.2f | frame ms middle %.2f, worst 1 in 100 %.2f | %d frames | %s" % [NAMES[now], "walk" if walk else "stand", gpu[n >> 1], gpu[int(n * 0.99)], whole[n >> 1], whole[int(n * 0.99)], n, RenderingServer.get_video_adapter_name()])
	_own_cam_off()

# His head from many sides, for the face that follows the lens: at=<yaw:height in degrees>, + = his left / from above.
func _do_heads() -> void:
	await _marks(9.0)
	_still()
	player.p5_camera_override = true
	if opt.get("angles", "0") == "1" and dressed:
		var skel: Skeleton3D = player.active_skeleton
		var bend: SkeletonModifier3D = Angles.new()
		bend.setup(skel, skel.get_node_or_null("TargetFace"), gear.head_mats)
		skel.add_child(bend)
	await _frames(20)
	var h: Vector3 = _head() + Vector3(0.0, 0.01, 0.0)
	var ahead: Vector3 = _face_way(player.active_skeleton)
	for one in str(opt.get("at", "0:0,25:0,45:0,65:0,90:0,-45:0,0:-30,40:-30,0:30,40:30")).split(",", false):
		var yaw: float = deg_to_rad(float(one.get_slice(":", 0)))
		var up: float = deg_to_rad(float(one.get_slice(":", 1)))
		var from: Vector3 = ahead.rotated(Vector3.UP, yaw) * cos(up) + Vector3.UP * sin(up)
		_look_from(h + from * 0.75, h, 30.0, 0.0)
		await _frames(10)
		await _shoot("head_%s" % one.replace(":", "_"))

# The switch as the player will use it (look4.gd): off, on, through his own eyes, back, off again. The first and the last picture must be the same.
const Look4 := preload("res://sprite_lab/look4.gd")

func _pose_hash() -> int:
	var h: int = 0
	for clip in ["heavy", "hurt_heavy", "parry"]:
		var a: Animation = player.active_anim_player.get_animation(clip)
		for t in range(a.get_track_count()):
			for k in range(a.track_get_key_count(t)):
				h = hash([h, a.track_get_key_value(t, k)])
	return h

func _do_switch() -> void:
	var node: Node = player.get_node_or_null("Look4")
	if node == null:
		node = Look4.new()
		node.name = "Look4"
		player.add_child(node)
	var t: Dictionary = player.data_store.tuning
	for step in str(opt.get("steps", "off,on,eyes,back,off_again")).split(",", false):
		t["look4"] = step in ["on", "eyes", "back"]
		t["cam_view_lock"] = 2.0 if step.begins_with("eyes") else 1.0
		await _marks(4.0)
		if not step.begins_with("eyes"):
			_still()
		await _frames(int(opt.get("settle", "45")))
		print("SWITCH %s | dressed %d | clips %d" % [step, node.worn.size(), _pose_hash()])
		await _save("switch_" + step)

# Every fighter of the roster as the rival, standing: from the front, and his head. who=1,2,15
func _do_roster() -> void:
	for slot in str(opt.get("who", "1,2,3,4,5,6,7,8,9,10,15")).split(",", false):
		combat.seat_rival_slot(int(slot))
		await _frames(30)
		rival = combat.primary_rival()
		await _marks(4.0)
		player.p5_camera_override = true
		var at: Vector3 = rival.global_position
		var ahead: Vector3 = (player.global_position - at) * Vector3(1.0, 0.0, 1.0)
		ahead = ahead.normalized().rotated(Vector3.UP, deg_to_rad(24.0))
		player.visible = false
		_look_from(at + ahead * 3.0 + Vector3(0.0, 0.35, 0.0), at + Vector3(0.0, 0.05, 0.0), 40.0, 0.0)
		await _frames(6)
		await _save("roster_%02d" % int(slot))
		player.visible = true
		player.p5_camera_override = false

# From his own eyes to the lens behind him and back, a picture for every frame of the way (len = 14).
func _do_leave() -> void:
	await _marks(6.0)
	player.data_store.tuning["cam_view_lock"] = 2.0
	await _frames(70)
	for way in ["out", "in"]:
		player.data_store.tuning["cam_view_lock"] = 1.0 if way == "out" else 2.0
		for i in range(int(opt.get("len", "14"))):
			await _frames(1)
			await _save("%s_%02d" % [way, i])
			if opt.has("props"):
				for n in player.custom_model_root.find_children("*", "MeshInstance3D", true, false):
					var mi := n as MeshInstance3D
					if i % 6 == 0:
						if str(mi.name).begins_with("Prop"):
							print("  %s %d %s vis %s lay %d sh %d at %s big %s mat %s cut %s look %s" % [way, i, mi.name, mi.is_visible_in_tree(), mi.layers, mi.cast_shadow, mi.global_position.snappedf(0.01), mi.global_basis.get_scale().snappedf(0.01), mi.get_surface_override_material(0), mi.get_instance_shader_parameter("fpp_near"), player.current_anim_clip])
		await _frames(int(opt.get("rest", "60")))

# The measuring stick: ten seconds that are the same every time. He stands and the lens walks slowly round him (0 to 5 s), he dashes past it (5 to 6), strikes
# three times and once hard (6.2 to 8.6), and the lens comes to his face. every=2 films 30 pictures a second. part=circle,dash,blows,face picks pieces.
func _do_shot() -> void:
	var t: Dictionary = player.data_store.tuning
	t["reduce_flash"] = true
	t["target_taunt_s"] = 0.0
	await _marks(9.0)
	player.p5_camera_override = true
	await _frames(30)
	var parts: PackedStringArray = str(opt.get("part", "circle,dash,blows,face")).split(",", false)
	var each: int = int(opt.get("every", "2"))
	var shot: Array = [0, 0]
	var film := func() -> void:
		await _frames(1)
		if shot[1] % each == 0:
			await _shot_no(shot[0])
			shot[0] += 1
		shot[1] += 1
	if parts.has("circle"):
		var mid: Vector3 = player.global_position
		var ahead: Vector3 = _ahead()
		for i in range(300):
			var a: float = deg_to_rad(30.0 + 360.0 * float(i) / 300.0)
			_look_from(mid + ahead.rotated(Vector3.UP, a) * 3.7 + Vector3(0.0, 0.42, 0.0), mid + Vector3(0.0, 0.10, 0.0), 40.0, 0.0)
			await film.call()
	player.p5_camera_override = false # with it on, nobody strikes
	if parts.has("dash"):
		await _marks(12.0)
		var way: Vector3 = _toward()
		var side: Vector3 = way.rotated(Vector3.UP, deg_to_rad(58.0))
		var seen: Vector3 = player.global_position
		for i in range(66):
			if i == 14:
				player.trigger_dash(way)
			seen = seen.lerp(player.get_global_transform_interpolated().origin, 0.30)
			_look_from(seen + side * 3.9 + way * 0.8 + Vector3(0.0, 0.30, 0.0), seen + way * 0.2 + Vector3(0.0, 0.05, 0.0), 46.0, 0.0)
			await film.call()
	if parts.has("blows"):
		await _marks(2.4)
		for i in range(150):
			if i in [6, 26, 46]:
				combat.tap_combo_last_ms = Time.get_ticks_msec()
				combat.trigger_tap_attack()
			elif i == 84:
				combat.trigger_heavy_attack()
			var mid: Vector3 = (player.global_position + rival.global_position) * 0.5
			_look_from(mid + _toward().rotated(Vector3.UP, deg_to_rad(74.0 - 0.10 * i)) * 3.3 + Vector3(0.0, 0.40, 0.0), mid + Vector3(0.0, 0.18, 0.0), 44.0, 0.0)
			await film.call()
		_own_cam_off()
	if parts.has("grab"): # he takes him by the collar, a knee, and over the head into the floor (way=down,up,left)
		await _marks(1.8)
		combat.close.luck = 0.99
		combat.close._wait = 0.0
		var way: Vector2 = {"down": Vector2.DOWN, "up": Vector2.UP, "left": Vector2.LEFT}[str(opt.get("way", "down"))]
		var stand: Vector3 = _toward()
		for i in range(130):
			if i == 4:
				print("REACH ", combat.close.reach(combat))
			elif i == 36:
				print("KNEE ", combat.close.gesture(combat, Vector2.ZERO))
			elif i == 66:
				print("THROW ", combat.close.gesture(combat, way), " ", combat.close.said)
			var mid: Vector3 = (player.global_position + rival.global_position) * 0.5
			_look_from(mid + stand.rotated(Vector3.UP, deg_to_rad(74.0 - 0.15 * i)) * 3.3 + Vector3(0.0, 0.35, 0.0), mid + Vector3(0.0, 0.18, 0.0), 44.0, 0.0)
			await film.call()
		print("SAID ", combat.close.said)
		_own_cam_off()
	if parts.has("face"):
		await _marks(9.0)
		player.p5_camera_override = true
		await _frames(20)
		var h: Vector3 = _head()
		var ahead: Vector3 = _face_way(player.active_skeleton)
		for i in range(84):
			var u: float = smoothstep(0.0, 1.0, float(i) / 84.0)
			_look_from(h + ahead.rotated(Vector3.UP, deg_to_rad(lerpf(65.0, 8.0, u))) * lerpf(1.7, 0.85, u) + Vector3(0.0, -0.05, 0.0), h + Vector3(0.0, lerpf(-0.14, 0.0, u), 0.0), 32.0, 0.0)
			await film.call()
	print("FILM %d" % shot[0])

func _shot_no(i: int) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/f_%04d.jpg" % [out, i], 0.92)

# Slowly from the front to his left, back and to his right, a little from above and from below, while he breathes: look4=0/1, bend=0/1 (does the face
# follow the lens), len = pictures for the whole way, last = stop after so many.
func _do_circle() -> void:
	await _marks(9.0)
	rival.visible = false
	player.p5_camera_override = true
	await _frames(30)
	var bend: Node = player.active_skeleton.get_node_or_null("FaceAngles")
	if bend != null:
		bend.amount = float(opt.get("bend", "1"))
	var h: Vector3 = _head() + Vector3(0.0, -0.005, 0.0)
	var ahead: Vector3 = _face_way(player.active_skeleton)
	var n: int = int(opt.get("len", "240"))
	var last: int = int(opt.get("last", str(n)))
	for i in range(last):
		var u: float = float(i) / float(n)
		var side: float = sin(u * TAU) * deg_to_rad(90.0)
		var up: float = sin(u * TAU * 2.0) * deg_to_rad(24.0)
		_look_from(h + (ahead.rotated(Vector3.UP, side) * cos(up) + Vector3.UP * sin(up)) * 0.80, h, 32.0, 0.0)
		await _frames(int(opt.get("every", "2")))
		await _shot_no(i)
	print("FILM %d" % last)

# His moves one after the other from the side, 60 pictures a second: timing=0 as they were drawn, timing=1 without frozen holds.
func _do_moves() -> void:
	await _marks(9.0)
	rival.visible = false
	player.p5_camera_override = true
	player.slash_anim_lock = 999.0
	player.data_store.tuning["target_cloth_step"] = 0.0
	var mid: Vector3 = player.global_position
	_look_from(mid + _ahead().rotated(Vector3.UP, deg_to_rad(62.0)) * 4.3 + Vector3(0.0, 0.35, 0.0), mid + Vector3(0.0, 0.05, 0.0), 40.0, 0.0)
	await _frames(30)
	var shot: int = 0
	var ap: AnimationPlayer = player.active_anim_player
	for clip in str(opt.get("clips", "heavy,slam,hurt_heavy,parry,light_2")).split(",", false):
		ap.play(clip)
		player.current_anim_clip = clip
		ap.pause()
		var frames: int = int(ap.get_animation(clip).length * 60.0)
		for i in range(frames):
			ap.seek(float(i) / 60.0, true)
			await _frames(1)
			await _shot_no(shot)
			shot += 1
	print("FILM %d" % shot)
