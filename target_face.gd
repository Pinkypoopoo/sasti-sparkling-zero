extends SkeletonModifier3D

# What the face of the TARGET tier's own head does: a set of numbers per expression (data/expressions.json, own ones in user://expressions.json), drawn by
# target_face.gdshader and carried by a few bones (jaw, corners of the mouth, cheeks, brows, nose). Twelve drawings a second, a new expression is there in
# two of them. Which one: an event of the fight picks it ("events" in the same file); the maker in the Dev Studio can put another one on an event.
# [name, least, most, at rest, paired: left and right differ, label]
const PARAMS: Array = [
	["brow_in", -1.0, 1.2, 0.0, true, "Brow, inner end (cm)"], ["brow_out", -1.0, 1.2, 0.0, true, "Brow, outer end (cm)"], ["brow_bend", -0.6, 0.8, 0.0, true, "Brow, bend"], ["brow_weight", 0.4, 1.8, 1.0, true, "Brow, weight"],
	["lid", 0.0, 1.35, 0.82, true, "Eye, how open"], ["lid_slant", -0.6, 0.8, 0.1, true, "Eye, slant (+ anger, - grief)"], ["low_lid", 0.0, 1.0, 0.0, true, "Eye, lower lid up"],
	["corner_up", -1.2, 1.6, -0.12, true, "Mouth corner, up (cm)"], ["corner_out", -0.8, 1.4, 0.0, true, "Mouth corner, out (cm)"], ["cheek", 0.0, 1.2, 0.0, true, "Cheek, up"],
	["sneer", 0.0, 1.0, 0.0, true, "Upper lip bared"], ["cheek_line", 0.0, 1.5, 0.25, true, "Line round the mouth"], ["eye_line", 0.0, 1.5, 0.8, true, "Lines under the eye"],
	["iris", 0.4, 1.6, 1.0, false, "Iris, size"], ["pupil", 0.2, 2.2, 1.0, false, "Pupil, size"], ["look_x", -1.0, 1.0, 0.0, false, "Eyes, sideways"], ["look_y", -1.0, 1.0, 0.0, false, "Eyes, up"],
	["open", 0.0, 4.5, 0.0, false, "Mouth, open (cm)"], ["upper", 0.05, 0.8, 0.3, false, "Mouth, share above the line"], ["teeth_up", 0.0, 1.4, 0.9, false, "Upper teeth"], ["teeth_low", 0.0, 1.4, 0.8, false, "Lower teeth"],
	["clench", 0.0, 1.0, 0.0, false, "Teeth clenched"], ["tongue", 0.0, 1.0, 0.0, false, "Tongue"], ["mouth_w", 0.4, 1.4, 1.0, false, "Mouth, width"], ["mouth_x", -0.8, 0.8, 0.0, false, "Mouth, to one side (cm)"],
	["frown", 0.0, 1.5, 0.35, false, "Lines between the brows"], ["nose_line", 0.0, 1.2, 0.0, false, "Lines on the nose"], ["head_line", 0.0, 1.2, 0.0, false, "Lines on the forehead"], ["shade", 0.0, 1.0, 0.15, false, "Shadow over the eyes"],
	["sweat", 0.0, 1.2, 0.0, false, "Sweat"], ["vein", 0.0, 1.2, 0.0, false, "Vein"], ["bag", 0.0, 1.5, 0.2, false, "Bags under the eyes"], ["jaw", 0.0, 1.5, 0.0, false, "Chin, further down (cm)"],
	["comic", 0.0, 3.0, 0.0, false, "Comic face (0 none, 1 dots, 2 stare, 3 shout)"], ["glow", 0.0, 3.0, 1.0, false, "Eyes, glow"],
]
const FILE: String = "res://data/expressions.json"
const OWN_FILE: String = "user://expressions.json"
const EVENTS: Array = [["stand", "standing"], ["near", "rival close"], ["move", "running, dash"], ["guard", "guard"], ["light", "light blow"], ["light_b", "light blow, the second and third"], ["heavy_wind", "heavy, wind-up"], ["heavy", "heavy, the blow"], ["parry", "parry"],
	["blocked", "his blow was blocked"], ["hurt", "hit"], ["hurt_heavy", "hit hard"], ["down", "knocked down"], ["getup", "getting up"], ["low", "little health, still fighting"], ["tired", "little health, standing"], ["fear", "little health, rival strikes"],
	["charge_1", "charging, first stage"], ["charge_2", "charging, second stage"], ["charge_3", "charging, full"], ["release", "letting go"], ["awaken", "awakening"], ["taunt", "taunt"], ["string", "his third hit lands"],
	["win", "won"], ["lose", "beaten"], ["whiff", "his heavy hits air (comic)"], ["taunt_late", "end of a taunt (comic)"]]
const STEP: float = 1.0 / 12.0
const CM: float = 0.0105        # a centimetre of the drawn head in his rig (its size there is 1.05)

static var _table: Dictionary = {}   # name -> {param: number or [left, right]}
static var _events: Dictionary = {}
static var _loaded: bool = false
static var revision: int = 0

var data_store: Node = null
var material: ShaderMaterial = null
var host: Node3D = null            # the player whose state is read, null = told from outside
var aim: Variant = null
var shown: PackedFloat32Array = PackedFloat32Array()
var name_now: String = "calm"
var forced: String = ""            # the maker and the sheet put one on by hand
var forced_values: Dictionary = {}
var told_event: String = ""        # a rival's
var _goal: PackedFloat32Array = PackedFloat32Array()
var _tick: float = 0.0
var _time: float = 0.0
var _held: float = 0.0
var _event: String = ""
var _bone: Dictionary = {}
var _rest_at: Dictionary = {}
var _head: int = -1
var _turn := Basis.IDENTITY
var _seen: Array = [0, 0, "", 0.0]
var _comic_s: float = 0.0
var _comic: String = ""
var _look := Vector2.ZERO
var _uniform_left: float = 0.0

# ---- the list ---------------------------------------------------------------------------------------------------------------------------------
static func load_all(again: bool = false) -> void:
	if _loaded and not again:
		return
	_loaded = true
	_table = {}
	_events = {}
	for path in [FILE, OWN_FILE]:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if parsed is Dictionary:
			_table.merge((parsed as Dictionary).get("faces", {}), true)
			_events.merge((parsed as Dictionary).get("events", {}), true)
	revision += 1

static func names() -> PackedStringArray:
	load_all()
	var out := PackedStringArray(_table.keys())
	return out

static func face(face_name: String) -> Dictionary:
	load_all()
	return _table.get(face_name, _table.get("calm", {}))

static func event_face(event: String) -> String:
	load_all()
	return str(_events.get(event, "calm"))

# Saved beside the game's own list, never into it.
static func save_own(face_name: String, values: Dictionary, event: String = "") -> bool:
	load_all()
	var own: Dictionary = {"faces": {}, "events": {}}
	if FileAccess.file_exists(OWN_FILE):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OWN_FILE))
		if parsed is Dictionary:
			own.merge(parsed, true)
	if face_name != "":
		(own["faces"] as Dictionary)[face_name] = values
	if event != "" and face_name != "":
		(own["events"] as Dictionary)[event] = face_name
	var f := FileAccess.open(OWN_FILE, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(own, "\t"))
	f.close()
	load_all(true)
	return true

# The numbers in the shader's order. asym: 0 = both halves the same, 1 = as drawn, more = pushed.
static func pack(values: Dictionary, asym: float = 1.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in PARAMS:
		var v: Variant = values.get(p[0], p[3])
		if bool(p[4]):
			var l: float = float((v as Array)[0]) if v is Array else float(v)
			var r: float = float((v as Array)[1]) if v is Array else float(v)
			var mean: float = (l + r) * 0.5
			out.append(clampf(mean + (l - mean) * asym, p[1], p[2]))
			out.append(clampf(mean + (r - mean) * asym, p[1], p[2]))
		else:
			out.append(clampf(float(v), p[1], p[2]))
	return out

static func at(param: String) -> int:
	var i: int = 0
	for p in PARAMS:
		if p[0] == param:
			return i
		i += 2 if bool(p[4]) else 1
	return -1

# ---- in the game --------------------------------------------------------------------------------------------------------------------------------
func setup(skel: Skeleton3D, ds: Node) -> void:
	name = "TargetFace"
	data_store = ds
	add_to_group("target_face")
	_head = skel.find_bone("Head")
	for b in ["FaceJaw", "FaceLipL", "FaceLipR", "FaceCheekL", "FaceCheekR", "FaceBrowL", "FaceBrowR", "FaceNose"]:
		_bone[b] = skel.find_bone(b + "_0")
		if _bone[b] >= 0:
			_rest_at[b] = skel.get_bone_rest(_bone[b])
	_turn = skel.get_bone_global_rest(_head).basis.orthonormalized().inverse()
	shown = pack(face("calm"))
	_goal = shown.duplicate()

func _tune(key: String, fallback: float) -> float:
	return data_store.tuning_get(key, fallback) if data_store != null else fallback

func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or shown.is_empty(): # a copy of the fighter (duplicate()) carries this node, but nobody has set it up: it keeps a calm face
		return
	_time += delta
	_tick += delta
	_held = maxf(0.0, _held - delta)
	_comic_s = maxf(0.0, _comic_s - delta)
	if _tick >= STEP:
		_tick = fmod(_tick, STEP)
		_choose(skel)
		for i in range(shown.size()):
			shown[i] = lerpf(shown[i], _goal[i], 0.62)
		var comic_at: int = at("comic")
		shown[comic_at] = roundf(_goal[comic_at])
	_bones(skel)
	_paint(skel, delta)

func _choose(skel: Skeleton3D) -> void:
	var values: Dictionary
	if not forced_values.is_empty():
		values = forced_values
		name_now = forced
	elif forced != "":
		values = face(forced)
		name_now = forced
	else:
		var event: String = _happening()
		if event != _event and (_held <= 0.0 or event in ["hurt", "hurt_heavy", "down", "lose", "win", "heavy", "release"]):
			_event = event
			_held = {"light": 0.22, "light_b": 0.3, "heavy": 0.4, "parry": 0.7, "string": 0.6, "release": 0.45, "blocked": 0.4, "hurt": 0.25}.get(event, 0.0)
		name_now = _comic if _comic_s > 0.0 else event_face(_event)
		values = face(name_now)
	_goal = pack(values, _tune("target_face_asym", 1.0))
	if forced_values.is_empty() and forced == "":
		# Eyes: they follow the rival, now and then they jump; lids shut for two drawings.
		_eyes(skel)
		var every: float = maxf(0.5, _tune("vrm_blink_s", 3.4))
		var phase: float = fposmod(_time + float(get_instance_id() % 997) * 0.013, every)
		var shut: float = 0.0
		if phase < STEP * 4.0 and _goal[at("lid")] > 0.3:
			shut = 1.0 if phase >= STEP and phase < STEP * 3.0 else 0.55
		for i in range(2):
			var l: int = at("lid") + i
			_goal[l] *= 1.0 - shut
			if shut > 0.0:
				shown[l] = _goal[l]
	var jaw: int = at("jaw")
	_goal[jaw] += _goal[at("open")] * (1.0 - _goal[at("upper")]) * 0.92

func _eyes(skel: Skeleton3D) -> void:
	var want := Vector2.ZERO
	if aim is Vector3:
		var head: Transform3D = skel.global_transform * skel.get_bone_global_pose(_head)
		var to: Vector3 = (head.basis.orthonormalized() * _turn).inverse() * ((aim as Vector3) - head.origin)
		if to.z > 0.05:
			want = Vector2(clampf(to.x / to.z * 1.5, -1.0, 1.0), clampf(to.y / to.z * 1.5, -0.9, 0.9)) * _tune("vrm_look_strength", 1.0)
	_look = Vector2(snappedf(want.x, 0.2), snappedf(want.y, 0.2))
	var x: int = at("look_x")
	_goal[x] = clampf(_goal[x] + _look.x, -1.0, 1.0)
	_goal[x + 1] = clampf(_goal[x + 1] + _look.y, -1.0, 1.0)

# Which event of the list is on. Read from the fight as it stands; nothing here changes the fight.
func _happening() -> String:
	if host == null or not is_instance_valid(host):
		return told_event if told_event != "" else "stand"
	var p: Node3D = host
	var c: Node = p.combat
	var clip: String = str(p.current_anim_clip).trim_suffix("_fpp").trim_prefix("w_")
	if p.is_defeated:
		return "lose"
	if c != null and str(c.result_state) == "VICTORY":
		return "win"
	if clip in ["fly", "down"]:
		return "down"
	if clip == "getup":
		return "getup"
	if p.state == p.MoveState.HITSTUN or clip in ["hurt", "hurt_b", "hurt_heavy"]:
		return "hurt_heavy" if clip == "hurt_heavy" else "hurt"
	if c != null:
		var action: String = str(c.last_combat_action)
		if action != str(_seen[2]):
			_seen[2] = action
			_seen[3] = _time
			if action.contains("WHIFF") and action.contains("Slot_2_Down"):
				_play_comic("whiff", 0.9)
		if clip.begins_with("parry"):
			return "parry"
		if c.magic != null and c.magic.charging():
			return "charge_%d" % clampi(int(c.magic.stage_for(c.cast_charge if c.is_spell_weaving() else c.magic.held_intensity())), 1, 3)
		var swinging: bool = c.strike_pending()
		if clip in ["hook_heavy", "slam", "cleave_arc", "air_slam", "light_3"]:
			if swinging:
				return "heavy_wind"
			if p.active_anim_player.current_animation_position < 0.5:
				return "heavy"
		if clip in ["jab_l", "cross_r", "launch", "feint_snap", "parry_riposte"] and p.active_anim_player.current_animation_position < 0.33:
			return "light" if clip in ["jab_l", "feint_snap"] else "light_b"
		if clip.begins_with("ki_") or clip.begins_with("cast_"):
			return "release"
		if action.contains("BLOCK") and _time - float(_seen[3]) < 0.5:
			return "blocked"
		if int(c.combo_hits) >= 3 and float(c.combo_timer) > 0.0:
			return "string"
	if clip == "awaken_roar":
		return "awaken"
	if clip == "taunt":
		if p.active_anim_player.current_animation_position > 1.35 and _comic_s <= 0.0 and int(_time) % 2 == 0:
			_play_comic("taunt_late", 0.4)
		return "taunt"
	if p.state == p.MoveState.GUARD:
		return "guard"
	var low: bool = p.hp < p.max_hp * _tune("target_tired_share", 0.25)
	if low and clip != "idle_tired":
		return "low"
	if p.state == p.MoveState.DASH or clip in ["run", "stop", "jump", "fall", "land"]:
		return "move"
	if low:
		var rival: Node3D = c.primary_rival() if c != null else null
		if rival != null and int((c.target_stats[rival] as Dictionary).get("ai_state", 0)) in [2, 3]:
			return "fear"
		return "tired"
	if c != null and c.primary_rival() != null and p.global_position.distance_to(c.primary_rival().global_position) < 5.0:
		return "near"
	return "stand"

# Short, only when nothing serious happens, and only while the switch is on.
func _play_comic(event: String, seconds: float) -> void:
	if data_store != null and not data_store.tuning_bool("target_comic", true):
		return
	_comic = event_face(event)
	_comic_s = seconds

func stop_comic() -> void:
	_comic_s = 0.0

func _bones(skel: Skeleton3D) -> void:
	if int(_bone.get("FaceJaw", -1)) < 0:
		return
	var jaw: float = shown[at("jaw")]
	_shift(skel, "FaceJaw", Vector3(shown[at("mouth_x")] * 0.35, 0.0, -0.10 * jaw), Basis(_turn * Vector3.RIGHT, jaw / 9.9))
	# Small corrections for the eye of the beholder: seen from the side the nose and the lips come forward, in three-quarter view the far cheek draws in,
	# seen from below the chin is shorter.
	var fit: float = _tune("target_face_fit", 1.0)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var from := Vector3.BACK
	if cam != null and fit > 0.0:
		var head: Transform3D = skel.global_transform * skel.get_bone_global_pose(_head)
		from = ((head.basis.orthonormalized() * _turn).inverse() * (cam.global_position - head.origin)).normalized()
	var aside: float = absf(from.x)
	var quarter: float = smoothstep(0.25, 0.6, aside) * (1.0 - smoothstep(0.8, 1.0, aside))
	var low: float = smoothstep(0.15, 0.6, -from.y)
	for k in range(2):
		var s: String = ["L", "R"][k]
		var x: float = 1.0 if k == 0 else -1.0
		var far: float = quarter if x * from.x < 0.0 else 0.0
		_shift(skel, "FaceLip" + s, Vector3(x * shown[at("corner_out") + k] * 0.45, shown[at("corner_up") + k] * 0.40 + 0.12 * shown[at("cheek") + k], 0.12 * smoothstep(0.6, 1.0, aside) * fit - 0.10 * maxf(0.0, shown[at("corner_out") + k])))
		_shift(skel, "FaceCheek" + s, Vector3(x * (0.16 * shown[at("cheek") + k] - 0.34 * far * fit), 0.42 * shown[at("cheek") + k], 0.22 * shown[at("cheek") + k] - 0.10 * shown[at("open")] * 0.4))
		_shift(skel, "FaceBrow" + s, Vector3(-x * maxf(0.0, -shown[at("brow_in") + k]) * 0.16, shown[at("brow_in") + k] * 0.26, 0.16 * maxf(0.0, -shown[at("brow_in") + k])))
	_shift(skel, "FaceNose", Vector3(0.0, 0.10 * (shown[at("sneer")] + shown[at("sneer") + 1]) + 0.10 * low * fit, 0.26 * smoothstep(0.55, 1.0, aside) * fit))

func _shift(skel: Skeleton3D, bone: String, cm: Vector3, turned: Basis = Basis.IDENTITY) -> void:
	var b: int = _bone[bone]
	if b < 0:
		return
	var rest: Transform3D = _rest_at[bone]
	skel.set_bone_pose_position(b, rest.origin + _turn * cm * CM)
	skel.set_bone_pose_rotation(b, (turned * rest.basis).get_rotation_quaternion())

func _paint(skel: Skeleton3D, delta: float) -> void:
	if material == null:
		return
	var v := shown.duplicate()
	v.resize(50)
	# The shader's places are those of PARAMS with one jump: 46 comic, 48 the clock of the sweat, 49 glow.
	var out := PackedFloat32Array()
	out.resize(50)
	for i in range(46):
		out[i] = v[i]
	out[46] = v[at("comic")]
	out[45] = v[at("jaw")]
	out[48] = fposmod(_time * 0.35, 1.0)
	out[49] = v[at("glow")]
	material.set_shader_parameter("v", out)
	var axes: Basis = (skel.global_transform * skel.get_bone_global_pose(_head)).basis.orthonormalized() * _turn
	material.set_shader_parameter("face_left", axes.x)
	material.set_shader_parameter("face_up", axes.y)
	_uniform_left -= delta
	if _uniform_left <= 0.0:
		_uniform_left = 0.25
		_look_values(skel)

# The skin's light is the body's light: the same numbers, asked for four times a second.
func _look_values(_skel: Skeleton3D) -> void:
	material.set_shader_parameter("lines", _tune("target_face_lines", 1.0))
	material.set_shader_parameter("line_far", _tune("target_face_far", 0.075))
	material.set_shader_parameter("shadow_shapes", _tune("target_face_shapes", 1.0))
	var from: ShaderMaterial = (material.get_meta("body") if material.has_meta("body") else null) as ShaderMaterial
	if from == null:
		return
	for key in ["ic2_tone", "ic2_earth", "ic2_front", "tg_key", "tg_shade", "tg_light", "ic_skin_tint"]:
		var value: Variant = from.get_shader_parameter(key)
		if value != null:
			material.set_shader_parameter(key, value)
