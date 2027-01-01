extends "res://sprite_lab/world_shots.gd"

# Studio fighters in the real game (moves, camera, map): like sprite_lab/world_shots.gd, plus only=low (from the ground up), duel, blows; me=1 rival=2 armed=1
func _main() -> void:
	var ds: Node = root.find_child("DevStudio", true, false).player.data_store
	ds.tuning["studio_me"] = float(opt.get("me", "1"))
	ds.tuning["studio_rival"] = float(opt.get("rival", "2"))
	opt["look"] = "today"
	opt["only"] = opt.get("only", "round")
	await super._main()

func _marks(gap: float) -> void:
	await super._marks(gap)
	if opt.get("armed", "0") == "1":
		player.WeaponMode.of(player.custom_model_root, true).armed = true
	await _frames(20)

func _tell() -> void:
	for f in player.get_node("Studio").worn.values():
		print("STUDIO ", f.who, " ", f.bearing._w if f.bearing else -1.0, " ", f._player().assigned_animation, " ", f.skel.get_children().map(func(n): return str(n.name) + ":" + n.get_class()))

func _do_low() -> void:
	await _marks(14.0)
	_calm()
	for deg in [20, -35]:
		_ring(deg, 2.1, -0.75, float(opt.get("look_at", "0.15")), 48.0)
		await _frames(10)
		await _shot("low_%03d" % deg)
	_tell()

func _do_plant() -> void: # nobody comes: the sword goes into the ground
	await _marks(14.0)
	_calm()
	await _frames(int(opt.get("wait", "260")))
	for row in [[-20, 2.2, -0.80, 0.15, 46.0, "low"], [-20, 3.6, 0.05, 0.0, 40.0, "whole"], [-12, 1.35, 0.50, 0.55, 30.0, "face"]]:
		_ring(row[0], row[1], row[2], row[3], row[4])
		await _frames(12)
		await _shot("plant_" + str(row[5]))
	_tell()

func _do_duel() -> void:
	await _marks(3.0)
	_look_from(player.global_position + _ahead() * 1.4 + _ahead().cross(Vector3.UP) * 4.6 + Vector3(0.0, 0.1, 0.0), player.global_position + _ahead() * 1.5 + Vector3(0.0, 0.05, 0.0), 40.0, 0.0)
	await _frames(12)
	await _shot("duel")

func _do_face() -> void:
	await _marks(14.0)
	_calm()
	_ring(12, 1.5, 0.45, 0.42, 36.0)
	await _frames(30)
	await _shot("face")

func _do_portrait() -> void: # her face beside the drawing: front, three-quarter, side
	await _marks(14.0)
	_calm()
	for a in [[4, "front"], [-38, "three_quarter"], [-82, "side"]]:
		_ring(a[0], 0.95, 0.72, 0.72, 26.0)
		await _frames(30)
		await _shot("portrait_" + str(a[1]))

func _do_fpp() -> void: # out of her own eyes: hands and blade, nothing before the lens
	await _marks(3.2)
	for _i in 3:
		if not player.fpp_view_active:
			player.cycle_camera_mode()
			await _frames(70)
	print("FPP ", player.fpp_view_active, " ", player.fpp_lens_active())
	await _shot("fpp")

func _do_bout() -> void: # a film of both: she opens, he answers (reel=2 keeps every second picture)
	await _marks(3.2)
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL if str(opt.get("bag", "0")) == "0" else combat.AIMode.STATIC_BAG
	player.slash_anim_lock = 0.0
	player.active_anim_player.play()
	await _shot("bout")
	var plan: Dictionary = {24: "light", 44: "light", 64: "heavy", 150: "dash", 176: "light", 196: "light", 220: "heavy", 300: "light", 322: "up", 350: "light", 370: "light"}
	var side := Vector3.ZERO
	for i in range(int(opt.get("pictures", "440"))):
		match str(plan.get(i, "")):
			"light": combat.trigger_tap_attack()
			"heavy": combat.trigger_heavy_attack()
			"dash": player.trigger_dash(_toward())
			"up": combat.trigger_fast_swipe(Vector2.UP, 700.0)
		if opt.get("eye", "side") == "side":
			var mid: Vector3 = (player.global_position + guest._rival_at()) * 0.5
			var wide: float = clampf(player.global_position.distance_to(guest._rival_at()) * 0.75, 1.9, 6.0)
			var across: Vector3 = (guest._rival_at() - player.global_position).cross(Vector3.UP).normalized()
			if side != Vector3.ZERO and across.dot(side) < 0.0:
				across = -across # they changed places: the lens stays
			side = across if side == Vector3.ZERO else side.lerp(across, 0.08).normalized()
			across = side
			_look_from(mid + across * (wide + 1.2) + Vector3(0.0, 0.15, 0.0), mid + Vector3(0.0, 0.15, 0.0), 46.0, 0.0)
		await _frames(1)
