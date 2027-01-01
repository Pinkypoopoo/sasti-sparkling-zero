extends SceneTree

const FaceFree := preload("res://tools/face_free.gd")

# Gate [37]: the movement of the fighter who has a library of his own (Varkhen on the TARGET tier).
#   every drawing keeps to the limits of a body (pose_limits.gd): no joint past them, no hand or elbow inside him
#   every change from one move into the next, played by the game itself, keeps to them too, and nothing snaps
#   a standing foot keeps its spot, a standing coat hangs still, a blow lands on its own drawing and time, first person has its own drawings
const Limits := preload("res://pose_limits.gd")
const VrmFighter := preload("res://vrm_fighter.gd")
const JOINT_SLACK: float = 9.0  # degrees past a limit that a drawing between two moves may show
const BODY_SLACK: float = 3.5   # centimetres of the padding round the hands
const LIB: String = "res://models/moves/target_varkhen.res"

var fails: int = 0
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var ds: Node = null
var rival: Node3D = null
var body: RefCounted = null
var _files: Dictionary = {}
var worst: Dictionary = {}
var told: bool = false

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	told = OS.get_cmdline_user_args().has("tell")
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

var _now: String = ""             # the change that is being measured
var _shown: Dictionary = {}       # joints of the last pose that was really shown

# Called when the skeleton is finished, his body and the cloth included: between two frames it holds the bare clip.
func _on_pose() -> void:
	_shown = body.joints(player.active_skeleton)
	if _now != "":
		_measure(_now)

func _frames(n: int, move: String = "") -> void:
	_now = move
	for _i in range(n):
		await process_frame
	_now = ""

func _measure(move: String) -> void:
	for f in body.check(player.active_skeleton):
		var inside: bool = str(f["what"]).contains(" in ")
		var past: float = float(f["by"]) - (BODY_SLACK if inside else JOINT_SLACK)
		if past > 0.0 and past > float((worst.get(move, [0.0, ""]) as Array)[0]):
			worst[move] = [past, "%s %.1f past, clip %s @%.2f" % [f["what"], f["by"], player.current_anim_clip, player.active_anim_player.current_animation_position]]

func _stick(v: Vector2) -> void:
	player.is_left_dragging = v != Vector2.ZERO
	player.left_touch_id = 5 if v != Vector2.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	player.left_touch_current = player.left_touch_start + v

func _marks(gap: float) -> void:
	_stick(Vector2.ZERO)
	combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, gap * 0.5))
	rival.global_position = Vector3(0.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	await _frames(30)

func _do(what: String) -> void:
	var way: Vector3 = (rival.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)
	way = way.normalized()
	match what:
		"idle": pass
		"walk": _stick(Vector2(0.0, -26.0))
		"back": _stick(Vector2(0.0, 26.0))
		"side": _stick(Vector2(26.0, 0.0))
		"run": _stick(Vector2(-60.0, 0.0))
		"dash_f": player.trigger_dash(way)
		"dash_b": player.trigger_dash(-way)
		"dash_l": player.trigger_dash(way.rotated(Vector3.UP, PI * 0.5))
		"dash_r": player.trigger_dash(way.rotated(Vector3.UP, -PI * 0.5))
		"jump": player.request_jump()
		"light":
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		"heavy": combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		"guard": combat.set_pc_guard(true)
		"parry": combat._perform_deflect_parry(rival, combat.target_stats[rival], false)
		"hurt": player.apply_hitstun(0.2, -way * 5.0)
		"hurt_heavy": player.apply_hitstun(0.36, -way * 11.0 + Vector3.UP * 3.0)
		"down": player.trigger_ragdoll_ko(0.9, -way * 9.0 + Vector3.UP * 6.0)

# A light blow of the rival: the head goes away from the side it landed on, a blow under the chest folds him; a heavy one still throws him. How far he is
# pushed stays the same.
func _where_hit() -> void:
	var s: Dictionary = combat.target_stats[rival]
	var skel: Skeleton3D = player.active_skeleton
	var tilt: Dictionary = {}
	for row in [[Vector3(0.14, 0.20, 0.0), "hurt"], [Vector3(-0.14, 0.20, 0.0), "hurt_b"], [Vector3(0.0, -0.25, 0.0), "hurt_c"]]:
		await _marks(2.0)
		var chest: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Chest")).origin
		var right: Vector3 = player.visual_root.global_basis.x.normalized()
		player.own_moves.light_at(player, chest + right * row[0].x + Vector3.UP * row[0].y)
		player.apply_hitstun(0.36, -_way() * 14.0)
		await _frames(4)
		var up: Vector3 = (skel.global_basis * skel.get_bone_global_pose(skel.find_bone("Head")).basis.y).normalized()
		tilt[row[1]] = up.dot(right)
		check(str(player.current_anim_clip) == row[1], "hit at %s he shows %s (%s)" % [str(row[0]), row[1], player.current_anim_clip])
		await _frames(50)
	check(tilt["hurt"] < -0.35 and tilt["hurt_b"] > 0.35 and absf(tilt["hurt_c"]) < 0.35, "the head leaves the blow %s" % str(tilt))
	for kind in ["PARRIABLE", "UNBLOCKABLE"]:
		await _marks(1.6)
		player.hp = player.max_hp
		s["telegraph_kind"] = kind
		combat.parry_window_timer = 0.0
		var hp: float = player.hp
		combat._resolve_enemy_strike_on_player(rival, s)
		check(player.hp < hp and (str(player.current_anim_clip) == "hurt_heavy") == (kind == "UNBLOCKABLE") and player.velocity.length() > 13.0, "the rival's %s blow: %s, pushed at %.1f m/s" % [kind, player.current_anim_clip, player.velocity.length()])
		await _frames(60)
	player.hp = player.max_hp

func _way() -> Vector3:
	return ((rival.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()

# His plates never hide his face: standing and in the guard eyes and mouth are free from both sides, through the light string the eyes are, and an arm
# that strikes passes his mouth for a few pictures only. Between two drawings (motion.gd) the shoulder may cross an eye for a thirtieth of a second.
func _face_free() -> void:
	var look: RefCounted = FaceFree.Free.new()
	look.setup(player.custom_model_root, JSON.parse_string(FileAccess.get_file_as_string(FaceFree.HEAD)))
	for move in ["idle", "guard", "light", "light, flowing"]:
		var flowing: bool = move.ends_with("flowing")
		player.data_store.tuning["motion_fps"] = 24.0 if move == "light" else 60.0
		player.data_store.tuning["air_fight"] = false # this is about the string of the floor; up in the air he turns over
		await _marks(2.2)
		if move == "guard":
			combat.set_pc_guard(true)
			await _frames(14)
		var hid: Dictionary = {"eye": 0, "mouth": 0}
		for i in range(48 if not move.begins_with("light") else 90):
			if move.begins_with("light") and i % 9 == 0 and i < 60:
				_do("light")
			await _frames(1)
			await player.active_skeleton.skeleton_updated
			var seen: Dictionary = {}
			for c in look.covered():
				seen[c[0]] = true
			for what in seen:
				if not move.begins_with("light") or not (player.current_anim_clip in ["jump", "fall"]):
					hid[what] += 1
		combat.set_pc_guard(false)
		player.data_store.tuning["air_fight"] = true
		check(hid["eye"] <= (2 if flowing else 0) and hid["mouth"] <= (14 if move.begins_with("light") else 0), "%s: his plates leave the face free from both sides (pictures with something covered: %s)" % [move, str(hid)])

# A blow that stops against his guard drives him back; a parry freezes on its finished pose and flings the rival's arm open; left alone he does three
# different things.
func _answers() -> void:
	var s: Dictionary = combat.target_stats[rival]
	await _marks(2.4)
	combat.set_pc_guard(true)
	await _frames(14)
	var hits: Array = []
	for i in range(2):
		combat.parry_window_timer = 0.0
		s["telegraph_kind"] = "PARRIABLE"
		s["posture"] = 0.0
		var from: Vector3 = player.global_position
		var hp: float = player.hp
		combat._resolve_enemy_strike_on_player(rival, s)
		await _frames(3)
		var clip: String = player.current_anim_clip
		await _frames(40)
		var way: Vector3 = player.global_position - from
		hits.append([clip, way.length(), way.dot(from - rival.global_position) > 0.0, player.hp >= hp])
	combat.set_pc_guard(false)
	check(hits[0][0] != hits[1][0] and str(hits[0][0]).begins_with("guard_hit") and hits[0][1] > 0.35 and hits[0][1] < 1.1 and hits[0][2] and hits[0][3], "a blocked blow slides him %.2f m back, the arms give, first one shoulder, then the other, no health lost %s" % [hits[0][1], str(hits)])
	ds.tuning["guard_push"] = 0.0
	await _marks(2.4)
	combat.set_pc_guard(true)
	await _frames(14)
	combat.parry_window_timer = 0.0
	s["telegraph_kind"] = "PARRIABLE"
	var stood: Vector3 = player.global_position
	combat._resolve_enemy_strike_on_player(rival, s)
	await _frames(30)
	combat.set_pc_guard(false)
	ds.tuning.erase("guard_push")
	check(player.global_position.distance_to(stood) < 0.1, "with the slider at 0 he stands (%.2f m)" % player.global_position.distance_to(stood))
	await _marks(2.4)
	combat._perform_deflect_parry(rival, s, false)
	await _frames(8)
	var flinch: Node = null
	for part in get_nodes_in_group("target_ki"):
		for sk in combat._rival_model_root(rival).find_children("TargetFlinch", "SkeletonModifier3D", true, false):
			flinch = sk
	check(player.hitstop_timer > 0.0 and player.active_anim_player.current_animation_position > 0.035, "a parry freezes on the finished pose, not on the swing (drawing %.1f)" % (player.active_anim_player.current_animation_position * 24.0))
	check(flinch != null and flinch.kind == flinch.OPEN and flinch.strength() > 0.8, "the arm that struck is flung open and held there")
	ds.tuning["target_taunt_s"] = 5.0
	ds.tuning["target_restless_s"] = 1.0
	await _marks(6.0)
	var seen: Array[String] = []
	for _i in range(460):
		await _frames(1)
		if not seen.has(str(player.current_anim_clip)):
			seen.append(str(player.current_anim_clip))
	ds.tuning["target_taunt_s"] = 0.0
	check(seen == (["idle", "idle_b", "taunt"] as Array[String]), "left alone he breathes, gets restless, then taunts %s" % str(seen))
	player.hp = player.max_hp * 0.1
	await _frames(20)
	check(player.current_anim_clip == "idle_tired", "almost beaten he is bent over (%s)" % player.current_anim_clip)
	player.hp = player.max_hp

func _undo() -> void:
	_stick(Vector2.ZERO)
	combat.set_pc_guard(false)

func _library() -> void:
	var lib: AnimationLibrary = load(LIB)
	var ap: AnimationPlayer = player.active_anim_player
	var skel: Skeleton3D = player.active_skeleton
	player.p5_camera_override = true
	for m in skel.get_children():
		if m is SkeletonModifier3D:
			(m as SkeletonModifier3D).active = false
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var bad: PackedStringArray = []
	var seen: int = 0
	var clips: int = 0
	for name in lib.get_animation_list():
		if str(name).ends_with("_fpp"):
			continue
		clips += 1
		if not lib.has_animation(str(name) + "_fpp"):
			bad.append("%s has no first-person drawings" % name)
		ap.play(name)
		for i in range(int(roundf(lib.get_animation(name).length * 24.0)) + 1):
			ap.seek(minf(float(i) / 24.0, lib.get_animation(name).length - 0.0005), true)
			seen += 1
			for f in body.check(skel):
				if bad.size() < 12:
					bad.append("%s @%d %s by %.1f" % [name, i, f["what"], f["by"]])
	for m in skel.get_children():
		if m is SkeletonModifier3D and not (m is TwoBoneIK3D):
			(m as SkeletonModifier3D).active = true
	player.p5_camera_override = false
	check(bad.is_empty(), "%d drawings of %d clips keep every joint in its limits and every hand out of him %s" % [seen, clips, str(bad) if not bad.is_empty() else ""])

func _main() -> void:
	await _frames(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	ds.tuning["studio_me"] = 0.0 # his own body and plates are measured here; the studio bodies have studio/studio_test.gd
	ds.tuning["studio_rival"] = 0.0
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["rival_hp_mult", 40.0], ["target_taunt_s", 0.0], ["target_cloth_step", 0.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _frames(30)
	rival = combat.primary_rival()
	body = Limits.new()
	body.setup(player.active_skeleton)
	check(player.has_own_library() and player.active_skeleton.has_node("TargetBody"), "he moves by his own library (%s)" % player.active_model_path)
	_library()
	player.active_skeleton.skeleton_updated.connect(_on_pose)
	await _frames(3)

	# Every move into every other one.
	var moves: Array[String] = ["idle", "walk", "back", "side", "run", "dash_f", "dash_b", "dash_l", "dash_r", "jump", "light", "heavy", "guard", "parry", "hurt", "hurt_heavy", "down"]
	# The gate runs it in halves side by side (`-- half0`, `-- half1`: every second change); without a word it does everything.
	var words: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = -1
	for a in moves:
		for b in moves:
			if a == b and a != "light":
				continue
			count += 1
			if words.has("half%d" % (1 - count % 2)):
				continue
			await _marks(6.0 if a in ["dash_f", "run", "walk"] or b in ["dash_f", "run", "walk"] else 3.0)
			player.dash_cd_timer = 0.0
			_do(a)
			await _frames(9 if a != "down" else 40, "%s > %s" % [a, b])
			_undo()
			player.dash_cd_timer = 0.0
			_do(b)
			await _frames(16, "%s > %s" % [a, b])
			_undo()
			await _frames(6, "%s > %s" % [a, b])
	for key in worst:
		if told or fails < 10:
			print("       %s: %s" % [key, worst[key][1]])
	check(worst.is_empty(), "%d changes from one move into another keep to the limits (%d do not)" % [int((count + 1) * (0.5 if words.has("half0") or words.has("half1") else 1.0)), worst.size()])

	# Coming to rest: after each move he goes back to his stance without one drawing that jumps.
	var skel: Skeleton3D = player.active_skeleton
	for a in ["walk", "run", "dash_b", "guard", "light", "hurt"]:
		await _marks(5.0)
		_do(a)
		await _frames(24)
		_undo()
		var most: float = 0.0
		var was: Vector3 = _shown["Head"]
		for _i in range(70):
			await _frames(1)
			var now: Vector3 = _shown["Head"]
			if told and now.distance_to(was) > 0.12:
				print("       step %.2f m in picture %d, clip %s @%.2f" % [now.distance_to(was), _i, player.current_anim_clip, player.active_anim_player.current_animation_position])
			most = maxf(most, now.distance_to(was))
			was = now
		check(most < 0.30 and str(player.current_anim_clip) == "idle", "%s melts into the stance (largest step of the head %.2f m, clip %s)" % [a, most, player.current_anim_clip])

	# Standing: the feet keep their spot on the floor and the coat does not jump.
	await _marks(5.0)
	await _frames(60)
	var feet: Array = [Vector3.ZERO, Vector3.ZERO]
	var slid: float = 0.0
	var cloth: Node = skel.get_node("TargetCloth")
	var tips: Array = []
	var hop: float = 0.0
	var where: String = ""
	for i in range(420):
		await _frames(1)
		for k in range(2):
			var at: Vector3 = skel.global_transform * (_shown[["Foot_L", "Foot_R"][k]] as Vector3)
			if i > 0:
				slid = maxf(slid, at.distance_to(feet[k]))
			feet[k] = at
		for n in range(cloth.chains.size()):
			var c: Object = cloth.chains[n]
			var tip: Vector3 = c.cur[c.cur.size() - 1]
			if tips.size() > n:
				if tip.distance_to(tips[n]) > hop:
					hop = tip.distance_to(tips[n])
					where = "%s at %.1f s" % [skel.get_bone_name(c.bones[0]), float(i) / 60.0]
				tips[n] = tip
			else:
				tips.append(tip)
	check(slid < 0.004, "standing, a foot moves %.4f m at most in seven seconds" % slid)
	check(hop < 0.02, "standing, no end of the coat or the hair moves faster than %.3f m in one picture (%s)" % [hop, where])

	# A blow lands on its drawing, at the time his numbers say.
	for pair in [["light", "jab_l", 2, 5], ["heavy", "hook_heavy", 4, 10]]:
		await _marks(2.0)
		combat.contact_log.clear()
		var from: int = Engine.get_physics_frames()
		combat.tap_combo_step = 0
		_do(pair[0])
		await _frames(30)
		var entry: Dictionary = combat.contact_log[0] if not combat.contact_log.is_empty() else {}
		check(str(entry.get("clip", "")) == pair[1] and absf(float(entry.get("at", -1.0)) * 24.0 - float(pair[2])) < 0.1 and absi(int(entry.get("frame", 0)) - from - int(pair[3])) <= 2, "%s lands on drawing %d, %d ticks after the press %s" % [pair[0], pair[2], pair[3], str(entry)])

	await _answers()
	await _face_free()
	await _where_hit()

	# First person: his own drawings, and no plate of his shoulders before the lens.
	ds.tuning["cam_view_lock"] = 2.0
	await _marks(4.0)
	await _frames(40)
	check(str(player.current_anim_clip) == "idle_fpp", "first person shows its own drawings (%s)" % player.current_anim_clip)
	_do("light")
	await _frames(8)
	check(str(player.current_anim_clip).ends_with("_fpp"), "also for a blow (%s)" % player.current_anim_clip)
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("MOVES_TEST_PASS" if fails == 0 else "MOVES_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
