extends SceneTree

# Block M2: a contact sheet of one fighter's key poses beside the shared clips, and a fight clip. Needs a display. Run:
#   godot --path . --resolution 900x900 -s res://tools/roster/moves_sheet.gd -- <id> <label> [side|front]        contact sheet cells
#   godot --path . --resolution 1280x576 -s res://tools/roster/moves_sheet.gd -- <id> <label> fight [seconds]   frames of a fight
# Sheet: ~/.cache/ssz-work/stills/<label>/<own|shared>_<clip>_<n>.png + cells.txt (tools/roster/moves_sheet.sh joins them); it also
# prints how far the striking limb reaches on the contact drawing. Fight: f0000.png ... at 24 pictures a second of game time.

const RosterInfo := preload("res://roster_info.gd")
# [game clip, times (s) of its key poses, contact time or -1]
const ROWS: Array = [
	["fist_idle", [0.0, 0.25, 0.75], -1.0],
	["run_stride", [0.0, 0.17, 0.34], -1.0],
	["dash_lunge", [0.0, 0.12, 0.25], -1.0],
	["jab_l", [0.0, 0.0834, 0.25], 0.0834],
	["cross_r", [0.0, 0.0834, 0.25], 0.0834],
	["light_3", [0.0, 0.25, 0.42], 0.25],
	["hook_heavy", [0.0, 0.167, 0.25, 0.42], 0.25],
	["cleave_arc", [0.17, 0.3, 0.46], -1.0],
	["awaken_roar", [0.2, 0.34, 0.5], -1.0],
	["hit_recoil", [0.0, 0.17, 0.25], -1.0],
	["walk_prowl", [0.0, 0.25, 0.5], -1.0],
	["guard_sway", [0.0, 0.125, 0.375], -1.0],
	["intro", [0.0, 0.25, 0.9, 1.4], -1.0],
	["win_pose", [0.33, 0.7, 1.6], -1.0],
]
# The shared clip a fighter without his own set plays for that action.
const SHARED_FOR: Dictionary = {"light_3": "hook_heavy", "hook_heavy": "uppercut_launch", "walk_prowl": "run_stride", "intro": "fist_idle", "win_pose": "fist_idle"}

var scene_node: Node = null
var out_dir: String = ""
var saved_profile := PackedByteArray()
var had_profile: bool = false
var player: Node3D = null
var combat: Node = null
var studio: Control = null
var cam: Camera3D = null

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = OS.get_cache_dir() + "/ssz-work/stills/%s" % args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred(args)

func _restore() -> void:
	if had_profile:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH))

func _main(args: PackedStringArray) -> void:
	await create_timer(1.5).timeout
	player = scene_node.get_node("Player")
	combat = scene_node.get_node("CombatManager")
	studio = scene_node.get_node("DevStudio")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	var ds: Node = player.data_store
	var slot: int = 0
	for e in RosterInfo.all():
		if e["id"] == args[0]:
			slot = int(e["slot"])
	ds.tuning["auto_quality"] = false
	ds.tuning["quality_tier"] = 2.0
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["vrm_model"] = float(slot)
	ds.tuning["vrm_rival_model"] = 4.0 if slot != 4 else 1.0
	ds.tuning["cam_view_lock"] = 1
	ds.tuning["trailer_minimal_hud"] = true
	ds.tuning["immortal_mode"] = true
	ds.tuning["a5_debris"] = 0.0 # nothing drifts through the picture
	studio.travel_to_region(0)
	combat.reset_duel()
	cam = Camera3D.new()
	cam.far = 300.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	studio.visible = false
	if args.size() > 2 and args[2] == "fight":
		await _fight(float(args[3]) if args.size() > 3 else 10.0)
	else:
		await _sheet(args.size() > 2 and args[2] == "front")
	_restore()
	print("MOVES_SHEET_PASS " + out_dir)
	quit(0)

func _sheet(front: bool) -> void:
	combat.primary_rival().visible = false
	var cells := PackedStringArray()
	for own in [true, false]:
		player.data_store.tuning["own_moves"] = own
		player.swap_custom_model("res://models/hero.glb")
		await create_timer(0.8).timeout
		player.p5_camera_override = true # the fight stands still, the poses are ours to set
		player.global_position = Vector3(0.0, 0.9, 0.0)
		player.data_store.tuning["anim_stepped_12fps"] = true
		var ap: AnimationPlayer = player.active_anim_player
		var skel: Skeleton3D = player.active_skeleton
		var ahead: Vector3 = -player.tilt_pivot.global_basis.z
		ahead.y = 0.0
		ahead = ahead.normalized()
		var side: Vector3 = ahead.rotated(Vector3.UP, deg_to_rad(28.0 if front else 78.0))
		var feet: Vector3 = Vector3(0.0, player.custom_model_root.global_position.y, 0.0) # 0.9 m under the body in third person
		cam.fov = 30.0
		cam.global_position = feet + side * 5.0 + Vector3.UP * 1.15
		cam.look_at(feet + Vector3.UP * 0.95, Vector3.UP)
		cam.make_current()
		for row in ROWS:
			var clip: String = row[0] if own else str(SHARED_FOR.get(row[0], row[0]))
			for i in range((row[1] as Array).size()):
				var at: float = float(row[1][i])
				ap.play(clip)
				ap.seek(minf(at, ap.get_animation(clip).length - 0.001), true)
				ap.set_meta("step_clip", clip)
				ap.set_meta("step_accum", -100.0) # hold this drawing
				player._step_anime_pose(ap, 0.0)
				ap.set_meta("step_accum", -100.0)
				for _f in range(3):
					cam.make_current()
					await process_frame
				player.light_rig._primed = false
				player.light_rig.tick(1.0)
				await create_timer(0.12).timeout
				await RenderingServer.frame_post_draw
				var name: String = "%s_%s_%d" % ["own" if own else "shared", row[0], i]
				root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
				cells.append(name)
				if absf(at - float(row[2])) < 0.001:
					var limb: String = str(player.VrmFighter.move_of(player.custom_model_root, clip).get("limb", ""))
					if limb == "":
						limb = "Hand_L" if clip == "jab_l" else "Hand_R"
					var hit: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone(limb)).origin
					print("CONTACT %s %s at %.3f s: %s reaches %.2f m ahead at height %.2f m" % ["own" if own else "shared", row[0], at, limb, (hit - player.global_position).dot(ahead), hit.y - feet.y])
	var f := FileAccess.open("%s/cells.txt" % out_dir, FileAccess.WRITE)
	f.store_string("\n".join(cells) + "\n")
	f.close()

# A stretch of open floor for a side view: [centre, direction of the fight, side the camera stands on].
func _lane(rival: Node3D) -> Array:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	for ring in [0.0, 5.0, 10.0, 15.0, 20.0, 25.0]:
		for k in range(12):
			var centre: Vector3 = Vector3(sin(TAU * float(k) / 12.0), 0.0, cos(TAU * float(k) / 12.0)) * float(ring)
			for turn in range(16):
				var fwd: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * float(turn) / 16.0)
				var side: Vector3 = fwd.cross(Vector3.UP)
				var free: bool = true
				for along in [-7.0, -4.0, -1.5, 1.5, 4.0, 7.0]:
					for h in [0.4, 1.5, 3.2]:
						var a: Vector3 = centre + fwd * float(along) + Vector3.UP * float(h)
						for pair in [[a - side * 1.5, a + side * 6.6], [a + side * 6.6, a - side * 1.5]]:
							var q := PhysicsRayQueryParameters3D.create(pair[0], pair[1])
							q.exclude = [player.get_rid(), (rival as CollisionObject3D).get_rid()]
							q.hit_from_inside = true
							free = free and space.intersect_ray(q).is_empty()
				if free:
					return [centre, fwd, side]
	return [Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT]

# A scripted round from the side: intro, stalk, run in, the string twice, heavy, special, a hit taken, a dash, win pose.
func _fight(seconds: float) -> void:
	player.swap_custom_model("res://models/hero.glb")
	await create_timer(1.0).timeout
	var rival: Node3D = combat.primary_rival()
	combat.reset_duel()
	var lane: Array = _lane(rival)
	var centre: Vector3 = lane[0]
	var fwd: Vector3 = lane[1]   # player -> rival
	var side: Vector3 = lane[2]  # towards the camera
	player.global_position = centre - fwd * 6.0 + Vector3.UP
	rival.global_position = centre + fwd * 3.0 + Vector3.UP
	player.visual_root.rotation.y = atan2(-fwd.x, -fwd.z)
	rival.rotation.y = atan2(fwd.x, fwd.z)
	combat.play_intros()
	var script: Array = [[1.7, "walk"], [2.6, "run"], [3.3, "dash"], [3.9, "tap"], [4.25, "tap"], [4.65, "tap"], [5.7, "tap"], [6.0, "tap"], [6.35, "tap"], [7.2, "heavy"], [8.1, "special"], [9.0, "hurt"], [9.7, "win"]]
	var next: int = 0
	var frame: int = 0
	var walk: float = 0.0
	var look_at_point: Vector3 = centre - fwd * 5.0 + Vector3.UP
	var start: int = Engine.get_physics_frames()
	Engine.max_fps = 0
	while float(frame) / 24.0 < seconds:
		var t: float = float(Engine.get_physics_frames() - start) / 60.0
		if next < script.size() and t >= float(script[next][0]):
			var what: String = script[next][1]
			next += 1
			walk = 2.4 if what == "walk" else (9.0 if what == "run" else 0.0)
			player.mana = player.max_mana
			match what:
				"tap": combat.trigger_tap_attack()
				"heavy": combat.trigger_fast_swipe(Vector2(0.0, 1.0), 1200.0)
				"special": combat._play_player_combat_clip("cleave_arc", "slash_down", 0.6)
				"hurt": player.apply_hitstun(0.38, -fwd * 4.0)
				"dash": player.trigger_dash(fwd)
				"win": combat.result_state = "VICTORY"
		var gap: Vector3 = rival.global_position - player.global_position
		if walk > 0.0 and Vector2(gap.x, gap.z).length() > 2.2:
			player.velocity = Vector3(fwd.x * walk, player.velocity.y, fwd.z * walk)
		var mid: Vector3 = (player.global_position * 0.8 + rival.global_position * 0.2)
		mid.y = maxf(0.95, player.global_position.y * 0.85)
		look_at_point = look_at_point.lerp(mid, 0.2)
		cam.fov = 34.0
		cam.global_position = look_at_point + side * 5.6 + Vector3.UP * 0.35 - fwd * 0.6
		cam.look_at(look_at_point, Vector3.UP)
		cam.make_current()
		await process_frame
		if t >= float(frame) / 24.0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/f%04d.jpg" % [out_dir, frame], 0.92)
			frame += 1
	print("FIGHT_FRAMES %d" % frame)

