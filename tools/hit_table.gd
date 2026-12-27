extends SceneTree

# How far the fist (or foot) is from the rival's body on the drawing that lands, for every blow at four distances, and whether it counted.
# "face": the same distance to the spot of the face this blow is meant for (face_hits.gd), or, without one, to the middle of the head.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . -s res://tools/hit_table.gd -- [fighter=1] [rival=15] [tier=4] [new=1]
const FaceHits := preload("res://face_hits.gd")
const Touch := preload("res://body_touch.gd")
const GAPS: Array = [["near", 1.2], ["middle", 2.2], ["far", 3.0], ["out", 5.0]]
var opt: Dictionary = {"fighter": "1", "rival": "15", "tier": "4", "new": "1"}
var player: PlayerController = null
var combat: Node = null
var rival: Node3D = null
var studio: Control = null
var _want: bool = false
var _trace: int = 0
var _seen: Dictionary = {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

func skeleton_of(node: Node3D) -> Skeleton3D:
	for s in node.find_children("*", "Skeleton3D", true, false):
		if (s as Skeleton3D).find_bone("Hand_L") >= 0 and (s as Skeleton3D).is_visible_in_tree():
			return s
	return null

func _on_pose() -> void:
	if OS.get_cmdline_user_args().has("why=2") and _trace > 0 and rival != null:
		_trace -= 1
		var with: String = combat._limb_of(player.active_anim_player, str(player.current_anim_clip))
		var aimed: Dictionary = FaceHits.spot(skeleton_of(rival), str(player.current_anim_clip), with, player.global_position) if with != "" else {}
		if not aimed.is_empty():
			var body: Node = player.active_skeleton.get_node("TargetBody")
			print("  | %s at %.3f fist to face %.1f cm, by %s, on %s, stop %.2f, rival %s" % [player.current_anim_clip, player.active_anim_player.current_animation_position, Touch.tip(player.active_skeleton, with).distance_to(aimed["at"]) * 100.0, body._mark_by, body._mark_on, player.hitstop_timer, combat.pose_of(rival)["pose"]])
	if _want:
		_seen = Touch.blow(player.active_skeleton, skeleton_of(rival))
		var limb: String = combat._limb_of(player.active_anim_player, str(player.current_anim_clip))
		if limb != "":
			var him: Skeleton3D = skeleton_of(rival)
			var tip: Vector3 = Touch.tip(player.active_skeleton, limb)
			var spot: Dictionary = FaceHits.spot(him, str(player.current_anim_clip), limb, player.global_position)
			_seen["face"] = tip.distance_to(spot["at"] if not spot.is_empty() else him.global_transform * him.get_bone_global_pose(him.find_bone("Head")).origin)
			_seen["on"] = "face" if not spot.is_empty() else "head"
		if OS.get_cmdline_user_args().has("why=1"):
			var b: Node = player.active_skeleton.get_node_or_null("TargetBody")
			print("  | y %.3f rival %.3f at %.3f clip %s mark %s by %s stop %.3f" % [player.global_position.y, rival.global_position.y, player.active_anim_player.current_animation_position, player.current_anim_clip, b._mark, b._mark_by, player.hitstop_timer])
		_want = false

func _marks(gap: float, lift: float) -> void:
	combat.reset_duel()
	player.revive(Vector3(6.0, 1.0 + lift, gap * 0.5))
	rival.global_position = Vector3(6.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	combat.tap_combo_step = 0
	combat.contact_log.clear()
	await _ticks(24)

func _do(what: String) -> void:
	match what:
		"light 1", "light 2", "light 3":
			combat.tap_combo_step = int(what.right(1)) - 1
			combat.tap_combo_last_ms = Time.get_ticks_msec()
			combat.trigger_tap_attack()
		"heavy": combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		"swipe": combat.trigger_fast_swipe(Vector2.RIGHT, 500.0)
		"swipe up": combat.trigger_fast_swipe(Vector2.UP, 500.0)
		"feint": combat.trigger_feint_break(Vector2.RIGHT, Vector2.LEFT)
		"spin": combat.trigger_feint_spin(-1)
		"spin b": combat.trigger_feint_spin(1)
		"riposte": combat._perform_deflect_parry(rival, combat.target_stats[rival], false)

func _main() -> void:
	await _ticks(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", float(opt["fighter"])], ["vrm_rival_model", float(opt["rival"])], ["auto_quality", false], ["quality_tier", float(opt["tier"])], ["cam_view_lock", 1.0], ["immortal_mode", true], ["rival_hp_mult", 40.0], ["new_hits", opt["new"] == "1"], ["target_taunt_s", 0.0], ["hitstop_scale", 1.0]]:
		player.data_store.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _ticks(30)
	rival = combat.primary_rival()
	player.active_skeleton.skeleton_updated.connect(_on_pose)
	print("fighter %s against %s, centimetres from the skin on the contact drawing; - = it did not count" % [player.active_model_path.get_file(), str((combat.target_stats[rival] as Dictionary).get("boss_name", ""))])
	if OS.get_cmdline_user_args().has("string=1"): # the whole string as a player taps it
		for beat in [0.16, 0.25, 0.33, 0.45]:
			await _marks(2.2, 0.0)
			for k in range(3):
				combat.tap_combo_last_ms = Time.get_ticks_msec()
				combat.trigger_tap_attack()
				var n: int = combat.contact_log.size()
				for i in range(int(beat * 60.0)):
					await physics_frame
					if beat == 0.33 and k == 1 and i % 2 == 0 or (beat == 0.33 and k == 2 and i < 8):
						print("  | t%d y %.2f v %.1f rival y %.2f v %.1f state %d stop %.2f pend %s" % [i, player.global_position.y, player.velocity.y, rival.global_position.y, combat.target_stats[rival]["vel"].y, combat.target_stats[rival]["ai_state"], player.hitstop_timer, combat.strike_pending()])
					if combat.contact_log.size() > n:
						n = combat.contact_log.size()
						print("  | beat %.2f blow %d %s: apart %.2f of %.2f, over him %.2f, hp %.0f" % [beat, n, combat.contact_log[-1]["clip"], Vector2(rival.global_position.x - player.global_position.x, rival.global_position.z - player.global_position.z).length(), combat._aim.want, player.global_position.y - rival.global_position.y, combat.target_stats[rival]["hp"]])
			for i in range(60):
				var m: int = combat.contact_log.size()
				await physics_frame
				if combat.contact_log.size() > m:
					print("  | beat %.2f late %s: apart %.2f of %.2f, over him %.2f, hp %.0f" % [beat, combat.contact_log[-1]["clip"], Vector2(rival.global_position.x - player.global_position.x, rival.global_position.z - player.global_position.z).length(), combat._aim.want, player.global_position.y - rival.global_position.y, combat.target_stats[rival]["hp"]])
			await _ticks(60)
		quit(0)
		return
	for what in ["light 1", "light 2", "light 3", "swipe", "swipe up", "heavy", "feint", "spin", "spin b", "riposte"]:
		var line: String = "%-9s" % what
		for g in GAPS:
			if what == "riposte" and g[0] in ["far", "out"]:
				continue
			await _marks(float(g[1]), 0.0)
			var from: Vector3 = player.global_position
			var hp: float = combat.target_stats[rival]["hp"]
			_seen = {}
			_trace = 16 if g[0] == "near" else 0
			_do(what)
			for i in range(40):
				await physics_frame
				if not combat.contact_log.is_empty():
					_want = true
					break
			for i in range(4):
				await process_frame
			var hit: bool = combat.target_stats[rival]["hp"] < hp
			var moved: float = Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
			if OS.get_cmdline_user_args().has("why=1"):
				print("   ", what, " ", g[0], " want %.2f reach %s clip %s now %.2f" % [combat._aim.want, str(player.custom_model_root.get_meta("fist_reach", {})), player.current_anim_clip, Vector2(rival.global_position.x - player.global_position.x, rival.global_position.z - player.global_position.z).length()])
			line += " | %-6s %s %6.1f cm, %s %5.1f (step %.2f m, %s)" % [g[0], "HIT " if hit else " -  ", float(_seen.get("gap", 9.99)) * 100.0, str(_seen.get("on", "?")), float(_seen.get("face", 9.99)) * 100.0, moved, str(_seen.get("limb", "?"))]
			await _ticks(50)
		print(line)
	quit(0)
