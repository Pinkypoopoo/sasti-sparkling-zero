extends SceneTree

# Block H: stills of one roster fighter for the side-by-side with its design sheet (docs/roster/NN_<id>.png).
# Needs a real display. Run:
#   godot --path . --resolution 1200x540 -s res://tools/roster/roster_stills.gd -- <id> <label> <tier 0..3> [look: 0 current, 1 Ink Comic, 2 Ink v2] [mask]
# Writes ~/.cache/ssz-work/stills/<label>/<id>_{front,side,mid_hit,tpp_idle}.png and counts.txt (draw calls, tris, GPU ms).
# "mask" writes only <id>_mask.png (front) and <id>_mask_side.png: the fighter alone, flat black on white, orthographic,
# MASK_SIZE_M tall, Prop_* objects hidden (tools/roster/silhouette.sh measures them against the sheet).
# "face" writes close-ups only (use --resolution 900x900): <id>_{closeup,closeup_34}.png with the neutral face, one
# <id>_expr_<name>.png per expression key (VrmFighter.EXPRESSIONS: blink, fierce, pain...), and <id>_fight.png: the fighter
# as a rival 3 m away looks in third person (the game camera's own boom, height and field of view).
# "portrait" (--resolution 768x960) writes <id>_portrait.png: the bust on a flat backdrop, for ui/roster (build_cards.sh).
# The user's profile is restored afterwards.

const WATCHDOG_MS: int = 150000
const GPU_FRAMES: int = 90
const MASK_SIZE_M: float = 2.4
const MASK_LAYER: int = 1 << 19
const FIGHT_GAP_M: float = 3.0
# [name, yaw around the fighter (0 = in front), distance, camera height, look-at height, fov]: full body, like the sheet.
const VIEWS: Array = [
	["front", 0.0, 3.6, 1.1, 1.08, 36.0],   # pulled back in step 1b: a 1.80 m roster build with blades over his head
	["side", 90.0, 3.6, 1.1, 1.08, 36.0],
	["face", 15.0, 1.05, 1.76, 1.72, 32.0],
]

var scene_node: Node = null
var out_dir: String = ""
var fighter_id: String = "varkhen"
var tier: float = 2.0
var ink_comic: bool = false
var ink_v2: bool = false
var mask_only: bool = false
var face_only: bool = false
var portrait_only: bool = false
var saved_profile := PackedByteArray()
var had_profile: bool = false
var lines: PackedStringArray = PackedStringArray()
var free_cam: Camera3D = null

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("ROSTER_STILLS_FAIL: needs a real display")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	fighter_id = args[0] if args.size() > 0 else "varkhen"
	out_dir = OS.get_cache_dir() + "/ssz-work/stills/%s" % (args[1] if args.size() > 1 else "roster")
	tier = float(args[2]) if args.size() > 2 else 2.0
	ink_comic = args.size() > 3 and args[3] == "1"
	ink_v2 = args.size() > 3 and args[3] == "2"
	mask_only = args.size() > 4 and args[4] == "mask"
	face_only = args.size() > 4 and args[4] == "face"
	portrait_only = args.size() > 4 and args[4] == "portrait"
	DirAccess.make_dir_recursive_absolute(out_dir)
	had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if had_profile:
		saved_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > WATCHDOG_MS:
		print("ROSTER_STILLS_FAIL: watchdog")
		_restore()
		quit(1)
		return true
	return false

func _restore() -> void:
	if had_profile:
		var f := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(saved_profile)
		f.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CombatData.SAVE_PATH))

func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if free_cam != null:
			free_cam.make_current()
		await process_frame

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, fighter_id, file_name])

func _count(label: String) -> void:
	var vp: RID = root.get_viewport_rid()
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var draws: int = RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var tris: int = RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	lines.append("%s draws=%d tris=%d" % [label, draws, tris])

func _gpu_ms() -> float:
	var vp: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var total: float = 0.0
	for i in range(GPU_FRAMES):
		await RenderingServer.frame_post_draw
		total += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	return total / float(GPU_FRAMES)

# Silhouette: everything but the fighter culled (own render layer), the fighter flat black (no ink shell), white background, orthographic
# from the front at feet height + MASK_SIZE_M / 2, so one pixel row = MASK_SIZE_M / viewport height metres.
func _mask_shot(player: Node3D, cam: Camera3D) -> void:
	var keep: Node3D = player.custom_model_root
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi: GeometryInstance3D = node as GeometryInstance3D
		if keep.is_ancestor_of(gi):
			gi.material_override = black
			gi.layers = MASK_LAYER # the camera sees only this layer: hiding the rest fails, the arena re-shows its props
	cam.cull_mask = MASK_LAYER
	for prop in keep.find_children("Prop_*", "Node3D", true, false):
		(prop as Node3D).visible = false
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.WHITE
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = MASK_SIZE_M
	var forward: Vector3 = -player.tilt_pivot.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var feet: Vector3 = player.global_position
	feet.y = keep.global_position.y
	for view in [["mask", 0.0], ["mask_side", 90.0]]:
		var dir: Vector3 = forward.rotated(Vector3.UP, deg_to_rad(float(view[1])))
		cam.global_position = feet + dir * 6.0 + Vector3.UP * (MASK_SIZE_M * 0.5)
		cam.look_at(cam.global_position - dir, Vector3.UP)
		free_cam = cam
		cam.make_current()
		await _wait(0.5)
		await _shot(str(view[0]))
	print("ROSTER_MASK size_m=%.2f fit=%.3f" % [MASK_SIZE_M, keep.scale.y])

const EXPR_NAMES: Array[String] = ["neutral", "blink_half", "blink_shut", "focus", "fierce", "guard", "pain", "ko", "joy", "scream", "surprised"]

# Holds one expression key on the fighter: runs the game's own expression tick once, then parks its timer.
func _hold_expression(player: Node3D, key: int) -> void:
	var model: Node = player.custom_model_root
	for _i in range(60): # the neutral key may start inside an idle blink: ask again until the eyes are open
		model.set_meta("vrm_expr_timer", 0.0)
		model.set_meta("vrm_expr_key", -1)
		player.VrmFighter.tick_expression(player, model, 0.0, key, null)
		if int(model.get_meta("vrm_expr_key", -1)) == key:
			break
		await process_frame
	model.set_meta("vrm_expr_timer", 1.0e9)

func _face_shots(player: Node3D, cam: Camera3D) -> void:
	var skel: Skeleton3D = player.active_skeleton
	var head: int = skel.find_bone("Head")
	cam.fov = 20.0
	free_cam = cam
	for shot in [["closeup", 0.0, 0], ["closeup_34", 32.0, 0]] + range(1, EXPR_NAMES.size()).map(func(k: int) -> Array: return ["expr_" + EXPR_NAMES[k], 12.0, k]):
		await _hold_expression(player, int(shot[2]))
		var forward: Vector3 = (skel.global_basis * skel.get_bone_global_pose(head).basis).z
		if forward.dot(-player.tilt_pivot.global_basis.z) < 0.0:
			forward = -forward
		forward.y = 0.0
		forward = forward.normalized().rotated(Vector3.UP, deg_to_rad(float(shot[1])))
		var eye: Vector3 = (skel.global_transform * skel.get_bone_global_pose(head)).origin + Vector3.UP * 0.06
		cam.global_position = eye + forward * 0.95
		cam.look_at(eye, Vector3.UP)
		cam.make_current()
		player.light_rig._primed = false
		player.light_rig.tick(1.0)
		await _wait(0.25)
		await _shot(str(shot[0]))
	# Fight distance: what the player sees of a rival 3 m away in third person. The game camera gives the boom length,
	# height and field of view; the still camera takes them, plus FIGHT_GAP_M, in front of the fighter.
	free_cam = null
	player.camera.make_current()
	await _wait(1.0)
	var feet: Vector3 = player.global_position
	feet.y = player.custom_model_root.global_position.y
	var boom: Vector3 = player.camera.global_position - feet
	var ahead: Vector3 = -player.tilt_pivot.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized().rotated(Vector3.UP, deg_to_rad(12.0))
	var reach: float = Vector2(boom.x, boom.z).length() + FIGHT_GAP_M
	cam.fov = player.camera.fov
	cam.global_position = feet + ahead * reach + Vector3.UP * boom.y
	cam.look_at(feet + Vector3.UP * 1.1, Vector3.UP)
	free_cam = cam
	player.light_rig._primed = false
	player.light_rig.tick(1.0)
	await _wait(0.4)
	print("ROSTER_FIGHT boom=%.2f reach=%.2f height=%.2f fov=%.0f" % [reach - FIGHT_GAP_M, reach, boom.y, cam.fov])
	await _shot("fight")

func _portrait_shot(player: Node3D, cam: Camera3D) -> void:
	var keep: Node3D = player.custom_model_root
	for node in keep.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).layers = MASK_LAYER
	cam.cull_mask = MASK_LAYER
	var env: Environment = (scene_node.get_node("WorldEnvironment") as WorldEnvironment).environment.duplicate()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 1.0, 0.0)
	env.fog_enabled = false
	cam.environment = env
	var skel: Skeleton3D = player.active_skeleton
	var eye: Vector3 = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head"))).origin
	var forward: Vector3 = -player.tilt_pivot.global_basis.z
	forward.y = 0.0
	forward = forward.normalized().rotated(Vector3.UP, deg_to_rad(18.0))
	_hold_expression(player, 0)
	cam.fov = 22.0
	cam.global_position = eye + forward * 2.0 + Vector3.UP * 0.02
	cam.look_at(eye - Vector3.UP * 0.04, Vector3.UP)
	free_cam = cam
	player.light_rig._primed = false
	player.light_rig.tick(1.0)
	await _wait(0.6)
	await _shot("portrait")

func _main() -> void:
	await _wait(1.5)
	var player: Node3D = scene_node.get_node("Player")
	var combat: Node = scene_node.get_node("CombatManager")
	var studio: Control = scene_node.get_node("DevStudio")
	combat.ai_mode = GestureCombat.AIMode.STATIC_BAG
	var ds: Object = player.data_store
	ds.tuning["auto_quality"] = false
	ds.tuning["trailer_minimal_hud"] = true
	ds.tuning["cam_view_lock"] = 1
	ds.tuning["fighter_model"] = 1.0
	ds.tuning["quality_tier"] = tier
	ds.tuning["ink_comic"] = ink_comic
	ds.tuning["ink_v2"] = ink_v2
	# "sample" = the base VRM (slot 0), as a control at the same framing.
	var slot: int = 0 if fighter_id == "sample" else -1
	for e in load("res://roster_info.gd").all():
		if str(e["id"]) == fighter_id and bool(e["built"]):
			slot = int(e["slot"])
	if slot < 0:
		print("ROSTER_STILLS_FAIL: no model for " + fighter_id)
		_restore()
		quit(1)
		return
	ds.tuning["vrm_model"] = float(slot)
	player.apply_quality_tier()
	studio.travel_to_region(0)
	combat.reset_duel()
	player.swap_custom_model("res://models/hero.glb")
	await _wait(1.5)
	var cam := Camera3D.new()
	cam.far = 300.0
	root.add_child(cam)
	studio.visible = false
	var rival: Node3D = combat.primary_rival()
	rival.visible = false
	if mask_only:
		await _mask_shot(player, cam)
		_restore()
		print("ROSTER_STILLS_PASS " + out_dir)
		quit(0)
		return
	if portrait_only:
		await _portrait_shot(player, cam)
		_restore()
		print("ROSTER_STILLS_PASS " + out_dir)
		quit(0)
		return
	if face_only:
		await _face_shots(player, cam)
		_restore()
		print("ROSTER_STILLS_PASS " + out_dir)
		quit(0)
		return
	for view in VIEWS:
		var forward: Vector3 = -player.tilt_pivot.global_basis.z
		forward.y = 0.0
		forward = forward.normalized().rotated(Vector3.UP, deg_to_rad(float(view[1])))
		var feet: Vector3 = player.global_position
		feet.y = player.custom_model_root.global_position.y
		cam.global_position = feet + forward * float(view[2]) + Vector3.UP * float(view[3])
		cam.look_at(feet + Vector3.UP * float(view[4]), Vector3.UP)
		cam.fov = float(view[5])
		free_cam = cam
		cam.make_current()
		player.light_rig._primed = false
		player.light_rig.tick(1.0)
		await _wait(0.4)
		_count(str(view[0]))
		await _shot(str(view[0]))
	# Mid-hit: a punch landing, seen from three-quarter side, rival in frame.
	rival.visible = true
	combat.trigger_tap_attack()
	await _wait(0.14)
	var hit_fwd: Vector3 = -player.tilt_pivot.global_basis.z
	hit_fwd.y = 0.0
	hit_fwd = hit_fwd.normalized().rotated(Vector3.UP, deg_to_rad(70.0))
	# Aim at the hips, not the body origin: the attack clip carries the hips forward. The lunge keeps moving, so
	# re-aim for a few frames and shoot from the last one (a single placement framed a stale hips point).
	var skel: Skeleton3D = player.active_skeleton
	var hips: int = skel.find_bone("Hips") if skel != null else -1
	cam.fov = 40.0
	free_cam = cam
	for _i in range(3):
		var hit_feet: Vector3 = (skel.global_transform * skel.get_bone_global_pose(hips)).origin if hips >= 0 else player.global_position
		hit_feet.y = player.custom_model_root.global_position.y
		cam.global_position = hit_feet + hit_fwd * 3.4 + Vector3.UP * 1.3
		cam.look_at(hit_feet + Vector3.UP * 1.1, Vector3.UP)
		cam.make_current()
		await process_frame
	print("ROSTER_MIDHIT cam_to_hips=%.2f" % cam.global_position.distance_to((skel.global_transform * skel.get_bone_global_pose(hips)).origin if hips >= 0 else player.global_position))
	await _shot("mid_hit")
	# TPP idle: the game's own third-person camera, locked on to the rival.
	free_cam = null
	studio.visible = true
	studio.travel_to_region(0)
	combat.reset_duel()
	rival.global_position = Vector3(0.0, rival.global_position.y, -5.0)
	player.global_position = Vector3(0.0, 1.6, -1.0)
	player.cam_rot_y = 0.0
	if not player.is_locked_on:
		player.toggle_lock_on()
	studio.visible = false
	player.camera.make_current()
	await _wait(2.0)
	_count("tpp_idle")
	await _shot("tpp_idle")
	var ms: float = await _gpu_ms()
	lines.append("tpp_idle gpu_ms=%.2f tier=%d ink_comic=%s" % [ms, int(tier), str(ink_comic)])
	var f := FileAccess.open("%s/counts.txt" % out_dir, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("\n".join(lines))
	_restore()
	print("ROSTER_STILLS_PASS " + out_dir)
	quit(0)
