extends "res://world_lab/fight_shots.gd"

# Varkhen in the drowned country, the same views in several looks, to lay side by side.
#   XDG_DATA_HOME=$(mktemp -d) xvfb-run -a godot --path . --resolution 960x1080 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/world_shots.gd -- <dir> look=drawn [only=round,close,turn,moves] [place=0] [set=slider:value+...]
#   look: today, drawn, and drawn cut into slices (stack.gd): coarse, middle, fine.   turn, moves: a film, reel=1
const Stack := preload("res://sprite_lab/stack.gd")
var stack: Stack = null

func _main() -> void:
	var look: String = str(opt.get("look", "drawn"))
	var ds: Node = root.find_child("DevStudio", true, false).player.data_store
	ds.tuning["look4"] = look != "today"
	if look in ["coarse", "middle", "fine"]:
		for key in ["look4_hair", "look4_tufts", "look4_shapes"]:
			ds.tuning[key] = 0.0
	opt["only"] = opt.get("only") if opt.get("only", "") != "face,idle,heavy,dash,spell,wide" else "round"
	await super._main()

func _marks(gap: float) -> void:
	await super._marks(gap)
	var look: Node = player.get_node("Look4")
	if player.data_store.tuning_bool("look4", false):
		var rolled: bool = _rolling
		_rolling = false
		while look.worn.size() < 1 or not look.worn.has(player.custom_model_root.get_instance_id()):
			await _frames(5)
		if stack == null and str(opt.get("look", "")) in ["coarse", "middle", "fine"]:
			await _frames(3)
			var one: Dictionary = look.worn[player.custom_model_root.get_instance_id()]
			stack = Stack.new()
			stack.build(player.custom_model_root, str(opt["look"]))
			one["mats"].append_array(stack.mats)
			process_frame.connect(stack.follow)
			print("STACK %s: %d slices, %d triangles" % [opt["look"], stack.layers, stack.rings * 2])
		_rolling = rolled

func _calm() -> void:
	player.active_anim_player.play("idle")
	player.current_anim_clip = "idle"
	player.slash_anim_lock = 999.0
	player.active_anim_player.seek(0.0, true)
	player.active_anim_player.pause()

func _ring(deg: float, far: float, up: float, at: float, fov: float) -> void:
	_look_from(player.global_position + _ahead().rotated(Vector3.UP, deg_to_rad(deg)) * far + Vector3(0.0, up, 0.0), player.global_position + Vector3(0.0, at, 0.0), fov, 0.0)

func _do_round() -> void:
	await _marks(14.0)
	_calm()
	for deg in [25, 100, 180, 250]:
		_ring(deg, 3.9, 0.5, 0.05, 36.0)
		await _frames(10)
		await _shot("round_%03d" % deg)

func _do_close() -> void:
	await _marks(14.0)
	_calm()
	for deg in [30, 90]:
		_ring(deg, 1.5, 0.75, 0.62, 34.0)
		await _frames(10)
		await _shot("close_%03d" % deg)

func _do_turn() -> void: # once round him
	await _marks(14.0)
	_calm()
	_ring(0.0, 3.9, 0.5, 0.05, 36.0)
	await _frames(1)
	await _shot("turn")
	for i in range(int(opt.get("pictures", "240"))):
		_ring(360.0 * i / float(opt.get("pictures", "240")), 3.9, 0.5, 0.05, 36.0)
		await _frames(1)
	player.slash_anim_lock = 0.0

func _do_moves() -> void: # his own camera: run, blows, dash
	await _marks(6.0)
	player.slash_anim_lock = 0.0
	player.active_anim_player.play()
	await _shot("moves")
	await _frames(20)
	for kind in ["dash", "light", "light", "heavy"]:
		if kind == "dash":
			player.trigger_dash(_toward())
		elif kind == "light":
			combat.trigger_tap_attack()
		else:
			combat.trigger_heavy_attack()
		await _frames(28)
	await _frames(40)
