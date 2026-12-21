extends SceneTree

# A4 gate: stepped holds per clip, key-pose overlay, smear ribbon, impact-frame freeze, locked shadow while a drawing holds.
#   godot --headless --fixed-fps 60 --path . -s res://a4_test.gd

var scene_node: Node = null
var player: CharacterBody3D = null
var failures: Array[String] = []
var _profile := PackedByteArray()
var _had_profile: bool = false

func _initialize() -> void:
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _distinct_steps(ap: AnimationPlayer, ticks: int) -> int:
	var changes: int = 0
	var last: float = ap.current_animation_position
	for i in range(ticks):
		player._step_anime_pose(ap, 1.0 / 60.0)
		if not is_equal_approx(ap.current_animation_position, last):
			changes += 1
			last = ap.current_animation_position
	return changes

func _main() -> void:
	await _frames(40)
	player = scene_node.get_node("Player")
	var data: Node = player.data_store
	# Pure helpers.
	check(A4Anim.key_of("jab_l") == "jab_l" and A4Anim.key_of("hook_heavy_fpp") == "hook_heavy" and A4Anim.key_of("idle") == "", "key clips: 3 normals + 1 special, fpp variants included")
	check(is_equal_approx(A4Anim.hold_rate(2.0), 12.0) and is_equal_approx(A4Anim.hold_rate(3.0), 8.0) and A4Anim.hold_rate(0.0) == 0.0, "hold frames at 24/s -> 12 / 8 drawings per second, 0 = off")
	for key in A4Anim.KEYS.keys():
		check(A4Anim.pose_at(key, 0.0) == Vector3.ZERO and A4Anim.pose_at(key, 1.0) == Vector3.ZERO, "%s key poses start and end at the base pose" % key)
		var wind: Vector3 = A4Anim.pose_at(key, 0.2)
		var follow: Vector3 = A4Anim.pose_at(key, 0.7)
		check(wind.x > 3.0 and follow.x < -3.0 and wind.y * follow.y < 0.0, "%s anticipation leans back + coils, follow-through leans forward + uncoils" % key)
	for name in ["a4_hold_jab_l", "a4_hold_cross_r", "a4_hold_hook_heavy", "a4_hold_cleave_arc", "a4_key_pose", "a4_smear", "a4_smear_life", "a4_smear_width", "a4_impact_frames"]:
		check(CombatData.TUNING_SPEC.has(name) and CombatData.TUNING_DEFAULTS.has(name), "tunable registered: " + name)
	check(CombatData.TUNING_BOOLS.has("a4_lock_shadow") and CombatData.TUNING_DEFAULTS.has("a4_lock_shadow"), "tunable registered: a4_lock_shadow")

	# Hold on twos vs threes: one second of 60 Hz ticks.
	var ap: AnimationPlayer = player.active_anim_player
	check(ap != null and ap.has_animation("cross_r"), "the player has cross_r")
	data.tuning["anim_stepped_12fps"] = true
	ap.play("cross_r")
	ap.set_meta("step_clip", "")
	player._step_anime_pose(ap, 1.0 / 60.0)
	data.tuning["a4_hold_cross_r"] = 2.0
	var twos: int = _distinct_steps(ap, 30)
	check(twos >= 5 and twos <= 7, "cross_r on twos draws ~6 poses in half a second (%d)" % twos)
	ap.play("cross_r")
	ap.set_meta("step_clip", "")
	player._step_anime_pose(ap, 1.0 / 60.0)
	data.tuning["a4_hold_cross_r"] = 3.0
	var threes: int = _distinct_steps(ap, 30)
	check(threes >= 3 and threes <= 5 and threes < twos, "cross_r on threes draws ~4 poses (%d < %d)" % [threes, twos])

	# A held drawing locks the shadow; a new drawing releases it.
	ap.play("cross_r")
	ap.set_meta("step_clip", "")
	player._step_anime_pose(ap, 1.0 / 60.0)
	player._step_anime_pose(ap, 1.0 / 60.0)
	check(player.a4_pose_locked(), "shadow + head basis are locked while a drawing holds")
	for i in range(8):
		player._step_anime_pose(ap, 1.0 / 60.0)
	check(not player.a4_pose_locked() or not is_equal_approx(ap.current_animation_position, 0.0), "the lock lifts on the next drawing")

	# Impact frame: a heavy hit freezes poses for 2 frames at 24/s and stops the world with it.
	ap.play("cross_r")
	ap.set_meta("step_clip", "")
	player._step_anime_pose(ap, 1.0 / 60.0)
	player.a4_impact_frame()
	var frozen_at: float = ap.current_animation_position
	check(A4Anim.frozen() and player.hitstop_timer > 0.0, "a heavy hit starts the pose freeze and hitstop")
	var moved: bool = _distinct_steps(ap, 3) > 0
	check(not moved and is_equal_approx(ap.current_animation_position, frozen_at), "no pose advances during the impact frame")
	OS.delay_msec(150)
	check(not A4Anim.frozen(), "the freeze lasts about 2 frames, then ends")
	data.tuning["a4_impact_frames"] = 0.0
	A4Anim.freeze_until_ms = 0
	player.a4_impact_frame()
	check(not A4Anim.frozen(), "a4_impact_frames = 0 turns it off")
	data.tuning["a4_impact_frames"] = 2.0

	# Key-pose overlay moves the torso, and 0 removes it.
	var skel: Skeleton3D = ap.get_meta("a4_skel") as Skeleton3D
	check(skel != null and skel.get_node_or_null("A4KeyPose") != null, "the key-pose overlay hangs on the skeleton")
	if skel != null:
		ap.play("cross_r")
		ap.seek(ap.current_animation_length * 0.2, true)
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var chest: int = skel.find_bone("Chest")
		var mod: SkeletonModifier3D = skel.get_node("A4KeyPose")
		data.tuning["a4_key_pose"] = 1.0
		ap.advance(0.0)
		var plain: Quaternion = skel.get_bone_pose_rotation(chest)
		mod.call("_process_modification_with_delta", 0.0)
		var posed: Quaternion = skel.get_bone_pose_rotation(chest)
		var delta_deg: float = rad_to_deg((plain.inverse() * posed).get_angle())
		check(delta_deg > 4.0, "key pose at the anticipation frame turns the chest %.1f deg" % delta_deg)
		ap.advance(0.0)
		mod.call("_process_modification_with_delta", 0.0)
		check(skel.get_bone_pose_rotation(chest).is_equal_approx(posed), "a held drawing gives the identical pose on every render frame")
		data.tuning["a4_key_pose"] = 0.0
		ap.advance(0.0)
		mod.call("_process_modification_with_delta", 0.0)
		check(skel.get_bone_pose_rotation(chest).is_equal_approx(plain), "a4_key_pose = 0 leaves the clip untouched")
		data.tuning["a4_key_pose"] = 1.0

	# Smear ribbon.
	var smear: Variant = ap.get_meta("a4_smear")
	check(smear != null, "a pooled smear ribbon exists per fighter")
	if smear != null:
		var s: Object = smear
		s.call("show_sweep", Vector3.ZERO, Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 0.05)
		check((s.get("visible") as bool) and int(s.call("triangles")) == 12, "the smear is one 12-triangle strip")
		s.call("tick", 0.06)
		check(not (s.get("visible") as bool), "the smear is gone when the next drawing lands")
		var old_profile: Dictionary = CombatData.migrate_profile({"schema_version": 6, "tuning": {"a4_smear": 1.0}})
		check(is_equal_approx(float(old_profile["tuning"]["a4_smear"]), 0.5), "a profile saved with the old full-length smear moves to the new default once")
		var kept: Dictionary = CombatData.migrate_profile({"schema_version": 6, "tuning": {"a4_smear": 1.0, "a4_smear_life": 0.07}})
		check(is_equal_approx(float(kept["tuning"]["a4_smear"]), 1.0), "a profile that already has the new keys keeps its own length")
		# Lifetime: hard max 0.15 s, defaults to ~0.09 s, and the pooled ribbon clears itself.
		check(is_equal_approx(float(CombatData.TUNING_DEFAULTS["a4_smear_life"]), 0.04) and is_equal_approx(float(CombatData.TUNING_DEFAULTS["a4_smear"]), 0.5), "smear defaults: life 0.04 s (2-3 frames), length 0.5x")
		s.call("show_sweep", Vector3.ZERO, Vector3(3.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 5.0)
		check(float(s.get("life")) <= A4Anim.SMEAR_MAX_LIFE_S + 1e-6, "a ribbon never lives longer than 0.15 s, whatever is asked")
		# Attack ends: no ribbon 0.2 s later. (cross_r stopped = the attack state is over.)
		ap.play("cross_r")
		s.call("show_sweep", Vector3.ZERO, Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 0.15)
		ap.stop()
		OS.delay_msec(10)
		await _frames(14)
		check(not (s.get("visible") as bool), "no ribbon is active 0.2 s after an attack ends")
		# Ribbon on a live attack clip: it still dies on its own life.
		ap.play("cross_r")
		s.call("show_sweep", Vector3.ZERO, Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 0.15)
		await _frames(14)
		check(not (s.get("visible") as bool), "a ribbon on a live attack still expires after its life")
		# Idle clip: nothing can show.
		ap.play("idle")
		s.call("show_sweep", Vector3.ZERO, Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 0.15)
		await _frames(2)
		check(not (s.get("visible") as bool), "a ribbon is cleared when the fighter leaves its attack clip")
		# Pause, duel retry and revive clear every pooled ribbon.
		ap.play("cross_r")
		s.call("show_sweep", Vector3.ZERO, Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 0.15)
		scene_node.get_node("DevStudio").call("_set_paused", true)
		check(not (s.get("visible") as bool), "pausing clears the ribbons")
		scene_node.get_node("DevStudio").call("_set_paused", false)
		s.call("show_sweep", Vector3.ZERO, Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 0.15)
		scene_node.get_node("CombatManager").reset_duel()
		check(not (s.get("visible") as bool), "a duel retry clears the ribbons")
		s.call("show_sweep", Vector3.ZERO, Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.14, 0.15)
		player.revive()
		check(not (s.get("visible") as bool), "a revive / round reset clears the ribbons")

	if _had_profile:
		var f: FileAccess = FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	print("A4_TEST_PASS" if failures.is_empty() else "A4_TEST_FAIL %d" % failures.size())
	quit(0 if failures.is_empty() else 1)
