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
		_ring(deg, 2.1, -0.75, 0.15, 48.0)
		await _frames(10)
		await _shot("low_%03d" % deg)
	_tell()

func _do_duel() -> void:
	await _marks(3.0)
	_look_from(player.global_position + _ahead() * 1.4 + _ahead().cross(Vector3.UP) * 4.6 + Vector3(0.0, 0.1, 0.0), player.global_position + _ahead() * 1.5 + Vector3(0.0, 0.05, 0.0), 40.0, 0.0)
	await _frames(12)
	await _shot("duel")
