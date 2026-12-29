extends SceneTree

# Gate [45]: the new hits (switch "new_hits", solo fights of the fighter with a movement library of his own).
#   a blow for the face meets its spot of the face, from close and from farther off, and slides no farther than the old fight did
#   the face bends on that drawing, a strong blow takes the jaw along, it stays while the picture stands and comes back over the other side
#   guard, linked match and the switch turned off: nothing of all that
const Touch := preload("res://body_touch.gd")
const FaceHits := preload("res://face_hits.gd")
const MEETS_CM: float = 3.0
var fails: int = 0
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var ds: Node = null
var rival: Node3D = null
var _files: Dictionary = {}
var _hits: Array = []
var _gap_cm: float = -1.0
var _want: bool = false

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _restore() -> void:
	for path in _files:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(_files[path])
		f.close()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _marks(gap: float) -> void:
	combat.reset_duel()
	player.revive(Vector3(6.0, 1.0, gap * 0.5))
	rival.global_position = Vector3(6.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	combat.tap_combo_step = 0
	combat.player_habits.clear()
	combat.contact_log.clear()
	_hits.clear()
	await _ticks(24)

func _skel(who: Node3D) -> Skeleton3D:
	return FaceHits.skeleton_of(who if who == player else combat._rival_model_root(who))

func _on_pose() -> void: # the pose that is really shown
	if not _want:
		return
	_want = false
	var clip: String = str(player.current_anim_clip)
	var limb: String = combat._limb_of(player.active_anim_player, clip)
	var spot: Dictionary = FaceHits.spot(_skel(rival), clip, limb, player.global_position)
	_gap_cm = Touch.tip(player.active_skeleton, limb).distance_to(spot["at"]) * 100.0 if not spot.is_empty() else 999.0

func _do(what: String) -> void:
	match what:
		"light 1", "light 2":
			combat.tap_combo_step = int(what.right(1)) - 1
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		"heavy": combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		"swipe": combat.trigger_fast_swipe(Vector2.RIGHT, 500.0)

func _to_contact(most: int = 40) -> bool:
	for _i in range(most):
		await physics_frame
		if not combat.contact_log.is_empty():
			return true
	return false

func _main() -> void:
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 1.0], ["auto_quality", false], ["quality_tier", 4.0], ["render_scale", 1.0], ["cam_view_lock", 1.0], ["immortal_mode", true], ["rival_hp_mult", 40.0], ["vrm_blink_s", 60.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _ticks(30)
	rival = combat.primary_rival()
	combat.face_hit.connect(func(who: Node3D, side: int, strength: float, frame: int, at: Vector3, push: Vector3) -> void: _hits.append({"who": who, "side": side, "strength": strength, "frame": frame, "at": at, "push": push}))
	player.active_skeleton.skeleton_updated.connect(_on_pose)
	await _where()
	await _bent()
	await _not_now()
	await _on_him()
	await _feint()
	await _kick()
	await _parry()
	await _stops()
	await _flows()
	_tricks()
	_restore()
	print("HITS_TEST_PASS" if fails == 0 else "HITS_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

# The slides are those of the old fight (tools/hit_table.gd at d64e29f), a hand's breadth allowed.
func _where() -> void:
	for row in [["light 1", 0.02, 0.98], ["light 2", 0.15, 1.15], ["swipe", 0.02, 0.98], ["heavy", 0.04, 1.04]]:
		for k in range(2):
			await _marks([1.2, 2.2][k])
			var from: Vector3 = player.global_position
			var hp: float = combat.target_stats[rival]["hp"]
			_gap_cm = 999.0
			_do(row[0])
			await _to_contact()
			_want = true
			for _i in range(3):
				await process_frame
			var slid: float = Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
			check(combat.target_stats[rival]["hp"] < hp and _gap_cm <= MEETS_CM, "%s from %.1f m: the fist is on its spot of the face (%.1f cm)" % [row[0], [1.2, 2.2][k], _gap_cm])
			check(slid <= float(row[k + 1]) + 0.08, "... and he slides no farther than before (%.2f m)" % slid)
			await _ticks(50)

func _head_turned(rest: Basis) -> float:
	var now: Basis = FaceHits.axes(_skel(rival)).basis
	return rad_to_deg(Quaternion(rest.orthonormalized()).angle_to(Quaternion(now.orthonormalized())))

# Centimetres the jaw stands out of its place in the picture that was really shown.
var _jaw_cm := Vector3.ZERO

func _on_his_pose(sk: Skeleton3D) -> void:
	var b: int = sk.find_bone("FaceJaw_0")
	if b >= 0:
		_jaw_cm = (sk.get_bone_pose_position(b) - sk.get_bone_rest(b).origin) * 100.0

func _bent() -> void:
	var face: SkeletonModifier3D = _skel(rival).get_node("TargetFace")
	_skel(rival).skeleton_updated.connect(_on_his_pose.bind(_skel(rival)))
	for blow in ["heavy", "swipe"]:
		await _marks(1.4)
		var calm: Basis = FaceHits.axes(_skel(rival)).basis
		_do(blow)
		await _to_contact()
		for _i in range(4):
			await physics_frame
		await process_frame
		var strong: bool = blow == "heavy"
		var jaw: Vector3 = _jaw_cm
		var turned: float = _head_turned(calm)
		check(not _hits.is_empty() and _hits[0]["who"] == rival and is_equal_approx(float(_hits[0]["strength"]), 1.0 if strong else 0.5), "%s: the hit is told, with who and how hard" % blow)
		if strong:
			check(jaw.length() > 2.4 and _hits[0]["side"] != 0, "heavy: the jaw stands %.1f cm out of its place" % jaw.length())
			check(turned > 22.0 and turned < 70.0, "heavy: the head is thrown round by %.0f degrees" % turned)
			var held: int = 0
			while player.hitstop_timer > 0.0 and held < 60:
				held += 1
				if face.bent < 0.99:
					break
				await physics_frame
			check(player.hitstop_timer <= 0.0 and held > 2, "heavy: the face stays bent until the picture runs again (%d more frames)" % held)
			var over: bool = false
			var shown: Array[float] = []
			for _i in range(30):
				await physics_frame
				over = over or face.bent < -0.05
				if shown.is_empty() or not is_equal_approx(shown[-1], face.bent):
					shown.append(face.bent)
			check(over and is_zero_approx(face.bent) and shown.size() <= 5, "heavy: back in whole drawings, over the other side and still (%s)" % str(shown))
			check(is_zero_approx(float(_hits[-1]["strength"])), "heavy: letting go is told too")
		else:
			check(jaw.length() < 0.6, "swipe: a light blow leaves the jaw (%.1f cm)" % jaw.length())
			check(turned > 5.0 and turned < 45.0, "swipe: the head gives by %.0f degrees" % turned)
		await _ticks(50)

func _not_now() -> void:
	await _marks(1.4)
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	combat.target_stats[rival]["guard_timer"] = 5.0
	combat.target_stats[rival]["ai_state"] = combat.AIState.IDLE
	combat.target_stats[rival]["state_timer"] = 5.0
	_do("light 1")
	await _to_contact()
	check(_hits.is_empty(), "a guard before the face: no face is hit")
	combat.ai_mode = combat.AIMode.STATIC_BAG
	await _ticks(40)
	for how in ["switch", "linked"]:
		await _marks(1.4)
		ds.tuning["new_hits"] = how != "switch"
		player.pvp_rules = how == "linked"
		_do("heavy")
		await _to_contact()
		await _ticks(3)
		check(_hits.is_empty() and is_zero_approx(_skel(rival).get_node("TargetFace").bent), "%s: the old fight, no face bends" % ("switched off" if how == "switch" else "linked match"))
		ds.tuning["new_hits"] = true
		player.pvp_rules = false
		await _ticks(50)

# The finger on the ATK pad, tick by tick.
func _pad(steps: Array) -> void:
	combat._start_right_orb(Vector2(800.0, 400.0))
	for x in steps:
		await physics_frame
		combat._drag_right_orb(Vector2(800.0 + float(x), 400.0))

func _feint() -> void:
	for way in [-1, 1]:
		var name: String = "left" if way < 0 else "right"
		await _marks(1.6)
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		var s: Dictionary = combat.target_stats[rival]
		s["ai_state"] = combat.AIState.IDLE
		s["state_timer"] = 3.0
		combat.half.luck = 1.0
		var before: int = combat.duel_feint_breaks
		await _pad([way * 10, way * 26, way * 40, way * 52])
		var clip: String = str(player.current_anim_clip)
		check(clip == ("fake" if way < 0 else "fake_b") and not combat.strike_pending(), "half a swipe to the %s: the hand is on its way and nothing is struck yet (%s)" % [name, clip])
		await _ticks(1)
		check(combat.is_rival_guarding(), "... a rival who believes it covers")
		combat._drag_right_orb(Vector2(800.0 + way * 20.0, 400.0))
		var turn: int = Engine.get_physics_frames()
		var back: float = 1.0
		var lands: int = -1
		var hp: float = s["hp"]
		for _i in range(40):
			await physics_frame
			await process_frame
			if player.current_anim_clip.begins_with("feint_spin"):
				var chest: Transform3D = player.active_skeleton.global_transform * player.active_skeleton.get_bone_global_pose(player.active_skeleton.find_bone("Chest"))
				back = minf(back, chest.basis.z.normalized().dot((rival.global_position - player.global_position).normalized()))
			if not combat.contact_log.is_empty():
				lands = Engine.get_physics_frames() - turn
				break
		_want = true
		for _i in range(3):
			await process_frame
		check(player.current_anim_clip == ("feint_spin" if way < 0 else "feint_spin_b") and back < -0.7, "... turned back: he shows his back on the way round (%.2f)" % back)
		check(lands >= 13 and lands <= 19, "... the elbow is there %d frames after the finger turned" % lands)
		check(_gap_cm <= MEETS_CM and s["hp"] < hp and not combat.is_rival_guarding(), "... on the cheek, past the guard (%.1f cm)" % _gap_cm)
		check(not _hits.is_empty() and _hits[0]["side"] == -way * 1, "... on the side he did not cover (%s)" % str(_hits[0]["side"] if not _hits.is_empty() else null))
		combat._release_right_orb(Vector2(800.0 + way * 20.0, 400.0))
		await _ticks(40)
		check(combat.duel_feint_breaks == before + 1 and combat.contact_log.size() == 1, "... and lifting the finger strikes no second time")
	# Lifted without turning: the swipe it always was, once.
	await _marks(1.6)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	await _pad([-10, -30, -60])
	combat._release_right_orb(Vector2(740.0, 400.0))
	await _ticks(40)
	check(combat.contact_log.size() == 1 and not str(combat.contact_log[0]["clip"]).begins_with("f"), "lifted without the turn it is one swipe (%s)" % str(combat.contact_log.map(func(c: Dictionary) -> String: return c["clip"])))
	# Seen through: covered or quicker, both happen.
	var ends: Dictionary = {}
	for _k in range(2):
		await _marks(1.3)
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		var s: Dictionary = combat.target_stats[rival]
		s["ai_state"] = combat.AIState.IDLE
		s["state_timer"] = 3.0
		combat.half.luck = 0.0
		var had: float = s["hp"]
		ds.tuning["immortal_mode"] = false
		combat.half.key(combat, -1)
		for _i in range(40):
			await physics_frame
			if player.state == player.MoveState.HITSTUN:
				ends["jab"] = combat.contact_log.filter(func(c: Dictionary) -> bool: return c["who"] == "player").is_empty()
				break
			if not combat.contact_log.is_empty() and combat.contact_log[-1]["who"] == "player":
				ends["cover"] = had - float(s["hp"]) < 60.0
				break
		await _ticks(50)
	combat.half.luck = -1.0
	ds.tuning["immortal_mode"] = true
	combat.ai_mode = combat.AIMode.STATIC_BAG
	check(ends.get("jab", false) and ends.get("cover", false), "a rival who sees through it covers the right side or stops him with a jab (%s)" % str(ends))
	# On the PC one key does all of it, to one side and then to the other.
	var sides: Array[String] = []
	for _k in range(2):
		await _marks(1.4)
		combat.trigger_key_feint()
		await _to_contact()
		sides.append(combat.contact_log[-1]["clip"] if not combat.contact_log.is_empty() else "-")
		await _ticks(50)
	check(sides.has("feint_spin") and sides.has("feint_spin_b"), "the key does the whole feint, left and right in turn (%s)" % str(sides))

# His blow, parried in time: hand on the wrist, the arm pushed across, the counter on the jaw, all in one clip.
func _hand_to_wrist(limb: String, side: String) -> float:
	var his: Skeleton3D = _skel(rival)
	var at: int = his.find_bone(limb)
	var spot: Vector3 = his.get_bone_global_pose(at).origin
	if limb.begins_with("Foot"): # the shin, not the ankle
		spot = spot.lerp(his.get_bone_global_pose(his.get_bone_parent(at)).origin, combat.SHIN)
	return Touch.fist(player.active_skeleton, side).distance_to(his.global_transform * spot) * 100.0

func _faces(skel: Skeleton3D, bone: String) -> Vector3:
	return ((skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone))).basis.orthonormalized() * skel.get_bone_global_rest(skel.find_bone(bone)).basis.orthonormalized().inverse()).z

func _answers() -> bool:
	return player.current_anim_clip.begins_with("parry_answer") or player.current_anim_clip.begins_with("parry_leg")

# Every so many of his blows is a kick: the foot is on the ribs in the picture that hurts, and he folds over it.
func _kick() -> void:
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	for gap in [1.3, 1.7, 2.1]:
		await _marks(gap)
		var s: Dictionary = combat.target_stats[rival]
		var seen: Array[String] = []
		s["blows"] = 0
		for k in range(8):
			s["telegraph_seq"] = 0 # never the one that cannot be parried
			s["feint_cd"] = 9.0
			combat._begin_telegraph(s, rival)
			seen.append(str(s["swing_clip"]))
		if gap == 1.3:
			check(seen.count("kick") == 2 and seen[3] == "kick" and seen[7] == "kick", "every fourth blow of his is a kick (%s)" % str(seen))
		s["state_timer"] = 0.25
		s["combo_left"] = 1
		combat._rival_windup(s, "kick", 0.25)
		var hp: float = player.hp
		var i: int = 0
		while i < 90 and player.hp >= hp:
			combat.parry_window_timer = 0.0
			await physics_frame
			i += 1
		await _skel(rival).skeleton_updated
		var foot: Vector3 = Touch.toes(_skel(rival), "R")
		var chest: Vector3 = player.active_skeleton.global_transform * player.active_skeleton.get_bone_global_pose(player.active_skeleton.find_bone("Chest")).origin
		var near: Dictionary = Touch.nearest(player.active_skeleton, foot)
		check(player.hp < hp and float(near["gap"]) * 100.0 <= 6.0, "a kick from %.1f m: the foot is on him (%.1f cm, %.2f m under the chest bone)" % [gap, float(near["gap"]) * 100.0, chest.y - foot.y])
		check(player.current_anim_clip.begins_with("hurt"), "... and he folds over it (%s)" % player.current_anim_clip)
		await _ticks(40)
	combat.ai_mode = combat.AIMode.STATIC_BAG

func _parry() -> void:
	for seq in [0, 2, 1]: # his first, his third, and a kick
		await _marks(1.7)
		combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
		var s: Dictionary = combat.target_stats[rival]
		s["telegraph_seq"] = seq
		s["combo_left"] = 1
		s["blows"] = int(ds.tuning["rival_kick_every"]) - 1 if seq == 1 else 0
		combat._begin_telegraph(s, rival)
		s["feint_pending"] = false
		s["feint_done"] = true
		s["state_timer"] = 0.25
		combat._rival_windup(s, str(s["swing_clip"]), 0.25)
		var seen: Dictionary = {"touch": 999.0, "turn": 0.0}
		var limb: String = combat._limb_of(s["anim"], str(s["swing_clip"]))
		var mine: Callable = func() -> void: # the pose that is shown, his was drawn just before or after
			if _answers() and player.active_anim_player.current_animation_position < 0.02:
				seen["touch"] = minf(seen["touch"], _hand_to_wrist(limb, limb.right(1)))
		var his: Callable = func() -> void:
			if _answers() and combat.contact_log[-1]["who"] == "rival":
				seen["turn"] = maxf(seen["turn"], rad_to_deg(_faces(_skel(rival), "Chest").signed_angle_to(seen["from"], Vector3.UP) * (-1.0 if limb.ends_with("L") else 1.0)) if seen.has("from") else 0.0)
				if not seen.has("from"):
					seen["from"] = _faces(_skel(rival), "Chest")
		player.active_skeleton.skeleton_updated.connect(mine)
		_skel(rival).skeleton_updated.connect(his)
		var hp: float = s["hp"]
		var own_hp: float = player.hp
		var from: Vector3 = player.global_position
		var clips: Dictionary = {}
		var began: int = -1
		var lands: int = -1
		for _i in range(90):
			combat.parry_window_timer = 0.2 if began < 0 else 0.0
			await physics_frame
			if began < 0 and _answers():
				began = Engine.get_physics_frames()
			if began > 0:
				clips[str(player.current_anim_clip)] = true
				if combat.contact_log[-1]["who"] == "player":
					lands = Engine.get_physics_frames() - began
					break
		_want = true
		for _i in range(3):
			await process_frame
		var slid: float = Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
		player.active_skeleton.skeleton_updated.disconnect(mine)
		_skel(rival).skeleton_updated.disconnect(his)
		check(clips.size() == 1 and clips.has(("parry_leg" if seq == 1 else "parry_answer") + ("" if limb.ends_with("L") else "_b")), "parry against %s: hand, push and counter are one clip (%s)" % [limb, str(clips.keys())])
		check(seen["touch"] <= 3.0, "... the hand is on his %s (%.1f cm)" % ["shin" if seq == 1 else "wrist", seen["touch"]])
		check(seen["turn"] > 30.0 and seen["turn"] < 80.0, "... he is turned after his arm by %.0f degrees" % seen["turn"])
		check(lands >= 16 and lands <= 20, "... the counter lands %d frames after the touch" % lands)
		check(_gap_cm <= MEETS_CM and s["hp"] < hp and player.hp >= own_hp, "... on his jaw (%.1f cm), and he took nothing" % _gap_cm)
		check(slid <= 0.45, "... and he slides %.2f m" % slid)
		await _ticks(60)
	# No arm there to push: the parry it always was.
	await _marks(1.6)
	combat._perform_deflect_parry(rival, combat.target_stats[rival], false)
	check(player.current_anim_clip.begins_with("parry_deflect"), "no arm to push: the old parry (%s)" % player.current_anim_clip)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	await _ticks(60)

# Light, heavy, and a second heavy right after: how long the picture stands. And what a blow sets off with all effects, few and none.
# Flowing motion: a new pose in every picture, the old drawings with the slider at 24, and only after a heavy blow the picture stands in held drawings.
func _flows() -> void:
	var got: Dictionary = {}
	for fps in [24.0, 60.0]:
		ds.tuning["motion_fps"] = fps
		await _marks(1.4)
		got["idle %d" % int(fps)] = await _poses(30)
		_do("light 1")
		got["blow %d" % int(fps)] = await _poses(5)
		await _ticks(50)
	await _marks(1.4)
	_do("heavy")
	await _to_contact()
	while player.hitstop_timer > 0.0:
		await physics_frame
	got["after a heavy"] = await _poses(5)
	await _ticks(20)
	got["later"] = await _poses(6)
	# (the arm follows the rival's body on its own, so the hold is read off the clip)
	check(got["idle 24"] <= 8 and got["blow 24"] <= 3 and got["idle 60"] >= 29 and got["blow 60"] >= 5 and got["after a heavy"] <= 2 and got["later"] >= 6, "poses flow, only a heavy blow is held (new poses in 30, 5, 5 and 6 pictures: %s)" % str(got))

func _poses(pictures: int) -> int:
	var ap: AnimationPlayer = player.active_anim_player
	var was: float = -1.0
	var n: int = 0
	for _i in range(pictures):
		await player.active_skeleton.skeleton_updated
		n += 1 if absf(ap.current_animation_position - was) > 0.001 else 0
		was = ap.current_animation_position
		await physics_frame
	return n

func _stops() -> void:
	ds.tuning["trick_quiet_s"] = 90.0 # no drawing in between
	ds.tuning["trick_gap_s"] = 40.0
	player.tricks._last_f = Engine.get_physics_frames()
	var stood: Dictionary = {}
	for blow in ["light 1", "heavy", "heavy again"]:
		await _marks(1.4)
		player._big_stop_at = Engine.get_physics_frames() if blow == "heavy again" else -1000
		combat.contact_log.clear()
		_do(blow.trim_suffix(" again"))
		await _to_contact()
		var n: int = 0
		while player.hitstop_timer > 0.0 and n < 60:
			n += 1
			await physics_frame
		stood[blow] = n
		await _ticks(50)
	check(stood["light 1"] >= 3 and stood["light 1"] <= 5 and stood["heavy"] >= 9 and stood["heavy"] <= 11 and stood["heavy again"] >= 4 and stood["heavy again"] <= 6, "the picture stands 4 frames for a light one, 10 for a heavy one, half of it when one follows at once (%s)" % str(stood))
	var rings: Dictionary = {}
	for much in [0.0, 0.35, 1.0]:
		ds.tuning["fx_sparkle"] = much
		await _marks(1.4)
		_do("heavy")
		await _to_contact()
		await _ticks(2)
		var face: SkeletonModifier3D = _skel(rival).get_node("TargetFace")
		var star: float = 0.0
		for slot in player.punch_fx.bursts:
			if (slot["mi"] as MeshInstance3D).visible:
				star = maxf(star, (slot["mi"] as MeshInstance3D).scale.x)
		rings[much] = [star, face.bent > 0.9, player.hitstop_timer > 0.0]
		await _ticks(50)
	ds.tuning["fx_sparkle"] = 0.35
	check(rings[0.0][0] == 0.0 and rings[0.35][0] > 0.0 and rings[0.35][0] < rings[1.0][0] * 0.7 and rings.values().all(func(r: Array) -> bool: return r[1] and r[2]), "HIT EFFECTS 0, 35, 100 %%: no star, a small one, the whole one; face and stop stay (%s)" % str(rings))
	ds.tuning["trick_quiet_s"] = 20.0
	ds.tuning["trick_gap_s"] = 8.0

# An hour of heavies every 3 s, a parry every 11 s, a broken guard every 47 s and a KO every 90 s, without waiting for it.
func _tricks() -> void:
	var t: RefCounted = player.tricks
	var got: Array[Array] = []
	t.shown.clear()
	for second in range(1, 3601):
		t.ahead += 60
		var what: String = "ko" if second % 90 == 0 else ("guard_break" if second % 47 == 0 else ("parry" if second % 11 == 0 else ("heavy_hit" if second % 3 == 0 else "")))
		if what != "":
			got.append([second, what, t.begin(what)])
	var shown: Array = got.filter(func(g: Array) -> bool: return g[2] != "")
	var twice: int = 0
	var kinds: Dictionary = {}
	for i in range(shown.size()):
		kinds[shown[i][2]] = int(kinds.get(shown[i][2], 0)) + 1
		twice += 1 if i > 0 and shown[i][2] == shown[i - 1][2] else 0
	var plain: int = got.filter(func(g: Array) -> bool: return g[1] == "heavy_hit" and g[2] != "").size()
	var kos: Array = got.filter(func(g: Array) -> bool: return g[1] == "ko")
	check(twice == 0 and kinds.size() == t.TRICKS.size(), "an hour of blows: never the same trick twice in a row, all six come (%s)" % str(kinds))
	check(kos.all(func(g: Array) -> bool: return g[2] != "") and plain * 8 < got.filter(func(g: Array) -> bool: return g[1] == "heavy_hit").size(), "every KO has one, plain heavies hardly ever (%d)" % plain)
	check(shown.size() > 180 and shown.size() < 520, "%.1f a minute" % (float(shown.size()) / 60.0))
	ds.tuning["trick_director"] = false
	check(t.is_on("ink") and t.is_on("slash"), "switched off: everything shows as it did")
	ds.tuning["trick_director"] = true
	t.ahead = 0
	t._last_f = -100000
	t._own.clear()
	t.reset()

# The rival's fist on him.
func _on_him() -> void:
	await _marks(1.6)
	var s: Dictionary = combat.target_stats[rival]
	combat._rival_windup(s, "slash_down", 0.1)
	combat._rival_contact(rival, s)
	s["telegraph_kind"] = "PARRIABLE"
	combat.parry_window_timer = 0.0
	combat.sonic_sway_holding = false
	combat._resolve_enemy_strike_on_player(rival, s)
	await _ticks(2)
	check(_hits.size() >= 1 and _hits[0]["who"] == player and player.active_skeleton.get_node("TargetFace").bent > 0.9, "the rival's blow bends his face as well")
	await _ticks(40)
