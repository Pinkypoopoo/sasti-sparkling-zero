extends "res://world_lab/fight_shots.gd"

# Varkhen in the drowned country, the same views in several looks, to lay side by side.
#   XDG_DATA_HOME=$(mktemp -d) xvfb-run -a godot --path . --resolution 960x1080 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/world_shots.gd -- <dir> look=drawn [only=round,close,turn,moves,air] [place=0] [set=slider:value+...]
#   look: today, drawn, and drawn cut into slices (stack.gd): coarse, middle, fine.   turn, moves, air: a film, reel=1
const Stack := preload("res://sprite_lab/stack.gd")
var stack: Stack = null

func _main() -> void:
	var look: String = str(opt.get("look", "drawn"))
	var ds: Node = root.find_child("DevStudio", true, false).player.data_store
	ds.tuning["look4"] = look != "today"
	ds.tuning["look4_land"] = false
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

		if opt.has("health"): # after a fight: torn, cut (gore=0.35 no blood, 1 = red), aged=1 the cuts are scars
			player.data_store.tuning["gore"] = float(opt.get("gore", "0.65"))
			player.hp = player.max_hp * float(opt["health"])
			var gore: RefCounted = player.fight_director.gore
			gore.wipe()
			gore._of[player.custom_model_root] = {"face": Vector4(0.6, 0.0, 0.0, 0.8) if gore.red() else Vector4.ZERO, "n": 3, "at": PackedVector4Array([Vector4(0.06, 1.36, 0.15, 0.13), Vector4(-0.10, 0.76, 0.07, 0.10), Vector4(-0.20, 1.46, 0.05, 0.07), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])}
			gore._paint(player.custom_model_root)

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

func _do_coat() -> void:
	await _marks(14.0)
	_calm()
	await _frames(20)
	for deg in [150, 200]:
		_ring(deg, 1.6, 0.0, -0.10, 36.0)
		await _frames(10)
		await _shot("coat_%03d" % deg)

func _do_rivals() -> void: # the others, one picture each: rivals=1,2,...
	for n in str(opt.get("rivals", "1")).split(",", false):
		player.data_store.tuning["vrm_rival_model"] = float(n)
		combat.seat_rival_slot(-1)
		await _marks(9.0)
		var model: Node3D = guest._rival().get_node("BossVeilModel")
		while player.data_store.tuning_bool("look4", false) and not player.get_node("Look4").worn.has(model.get_instance_id()):
			await _frames(5)
		if opt.has("health"):
			combat.target_stats[guest._rival()]["hp"] = float(combat.target_stats[guest._rival()]["max_hp"]) * float(opt["health"])
		var at: Vector3 = guest._rival_at()
		_look_from(at + (player.global_position - at).normalized().rotated(Vector3.UP, 0.45) * 3.4 + Vector3(0.0, 0.4, 0.0), at + Vector3(0.0, 0.05, 0.0), 38.0, 0.0)
		await _frames(10)
		await _shot("rival_%s_%s" % [n, str(model.get_meta("vrm_fighter", {}).get("name", "x"))])

func _do_turn() -> void: # once round him
	await _marks(14.0)
	_calm()
	_ring(0.0, 3.9, 0.5, 0.05, 36.0)
	await _frames(1)
	await _shot("turn")
	for i in range(int(opt.get("pictures", "240"))):
		_ring(360.0 * i / float(opt.get("pictures", "240")), 3.9, 0.5, 0.05, 36.0)
		if opt.has("every") and i % int(opt["every"]) == 0:
			await _shot("turn_%03d" % i)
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

func _do_air() -> void: # a kick up, four blows up there
	await _marks(1.9)
	player.slash_anim_lock = 0.0
	player.active_anim_player.play()
	await _shot("air")
	combat.trigger_fast_swipe(Vector2.UP, 700.0)
	for i in range(30):
		await _frames(1)
		if combat.air.paired(combat):
			break
	for i in range(int(opt.get("pictures", "120"))):
		if i % 16 == 0 and i < 60:
			combat.trigger_tap_attack()
		await _frames(1)
