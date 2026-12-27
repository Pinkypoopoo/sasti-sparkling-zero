extends SceneTree

# The six fixed test shots of the look work (order of 2026-12-25, A): face, idle, heavy hit, dash, spell, wide arena. Same fighters, places, frames and
# seeds every time, so two sheets differ only in what was changed. The fight shots use the game's own third-person camera. HUD off.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 2400x1080 --fixed-fps 60 --audio-driver Dummy -s res://tools/look_shots.gd -- <out dir> [key=value ...]
# keys: fighter=1 rival=15 arena=2 tier=0 look=2 (0 Current, 2 Ink v2) only=face,idle,heavy,dash,spell,wide set=slider:value+slider:value

var opt: Dictionary = {"fighter": "1", "rival": "15", "arena": "2", "tier": "0", "look": "2", "only": "face,idle,heavy,dash,spell,wide", "set": ""}
var out: String = OS.get_cache_dir() + "/ssz-work/stills/look_shots"
var player: Node3D = null
var combat: Node = null
var studio: Control = null
var rival: Node3D = null
var own_cam: Camera3D = null

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	for i in range(1, args.size()):
		opt[args[i].get_slice("=", 0)] = args[i].substr(args[i].find("=") + 1)
	DirAccess.make_dir_recursive_absolute(out)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _frames(n: int) -> void:
	for _i in range(n):
		if own_cam != null:
			own_cam.make_current()
		await process_frame

func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, shot])
	print("SHOT %s" % shot)

# Both fighters back on their marks, calm, the camera settled behind the player.
func _marks(gap: float) -> void:
	seed(4711)
	combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, gap * 0.5))
	player.velocity = Vector3.ZERO
	rival.global_position = Vector3(0.0, 1.0, -gap * 0.5)
	player.is_locked_on = true
	player.lock_target = rival
	player.mana = player.max_mana
	await _frames(100)

func _look_from(at: Vector3, to: Vector3, fov: float, roll: float) -> void:
	if own_cam == null:
		own_cam = Camera3D.new()
		root.add_child(own_cam)
	own_cam.fov = fov
	own_cam.global_position = at
	own_cam.look_at(to)
	own_cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(roll))
	own_cam.make_current()

func _own_cam_off() -> void:
	if own_cam != null:
		own_cam.queue_free()
		own_cam = null
	player.camera.make_current()

func _main() -> void:
	await _frames(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", float(opt["fighter"])], ["vrm_rival_model", float(opt["rival"])], ["ink_v2", opt["look"] == "2"], ["auto_quality", false], ["quality_tier", float(opt["tier"])],
			["cam_view_lock", 1.0], ["perf_auto_bench", false], ["immortal_mode", true], ["render_scale", float(ds.tier_profile(int(opt["tier"]))["scale"])]]:
		ds.tuning[kv[0]] = kv[1]
	for pair in str(opt["set"]).split("+", false):
		var key: String = pair.get_slice(":", 0)
		if CombatData.TUNING_BOOLS.has(key):
			ds.tuning[key] = pair.get_slice(":", 1) == "1"
		else:
			ds.tuning[key] = pair.get_slice(":", 1).to_float()
	player.apply_quality_tier()
	studio.look_director.apply()
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(int(opt["arena"]))
	combat.ai_mode = combat.AIMode.STATIC_BAG
	studio.visible = false
	await _frames(120)
	rival = combat.primary_rival()
	var want: PackedStringArray = str(opt["only"]).split(",")
	if "face" in want:
		await _marks(6.0)
		var head: Vector3 = _head()
		var ahead: Vector3 = _ahead()
		_look_from(head + ahead.rotated(Vector3.UP, deg_to_rad(24.0)) * 0.95 + Vector3(0.0, -0.10, 0.0), head + Vector3(0.0, 0.0, 0.0), 30.0, 7.0)
		await _frames(30)
		await _save("1_face")
		_own_cam_off()
	if "idle" in want:
		await _marks(5.0)
		await _save("2_idle")
	if "heavy" in want:
		await _marks(3.2)
		var landed: Array = [false]
		var note := func(_m: int) -> void: landed[0] = true
		combat.blow_landed.connect(note)
		combat.trigger_fast_swipe(Vector2.DOWN, 900.0)
		for _i in range(60):
			if landed[0]:
				break
			await _frames(1)
		await _frames(2)
		await _save("3_heavy")
		await _frames(4)
		await _save("3_heavy_late")
		combat.blow_landed.disconnect(note)
	if "dash" in want:
		await _marks(12.0)
		player.trigger_dash(Vector3(0.35, 0.0, -1.0).normalized())
		await _frames(7)
		await _save("4_dash")
	if "spell" in want:
		await _marks(7.0)
		var keys: Array = ds.spell_slots.keys()
		combat._cast_matched_spell(str((ds.spell_slots[keys[0]] as Dictionary).get("sequence", "")).to_upper().replace(" ", ""))
		await _frames(9)
		await _save("5_spell")
		await _frames(9)
		await _save("5_spell_late")
	if "wide" in want:
		await _marks(5.0)
		_look_from(Vector3(8.5, 0.9, 9.0), Vector3(-1.0, 3.4, -3.0), 52.0, 0.0)
		await _frames(20)
		await _save("6_wide")
		_own_cam_off()
	quit()

func _head() -> Vector3:
	var sk: Skeleton3D = player.active_skeleton
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin + Vector3(0.0, 0.07, 0.0)

func _ahead() -> Vector3:
	var f: Vector3 = -player.visual_root.global_transform.basis.z
	return Vector3(f.x, 0.0, f.z).normalized()
