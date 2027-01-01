extends SceneTree

# The studio fighters in the running game, without pictures: godot --headless --path . --fixed-fps 60 -s res://studio/studio_test.gd
var fails: int = 0
var player: Node3D = null
var tune: Dictionary = {}

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _until(what: Callable, most: int = 600) -> bool:
	for _i in range(most):
		if what.call():
			return true
		await process_frame
	return false

func _tier(t: int) -> void:
	tune["quality_tier"] = float(t)
	player.apply_quality_tier()
	await _frames(8)

func _state(on: Node3D) -> Dictionary: # everything of his own: mesh and layers
	var out: Dictionary = {}
	for n in on.find_children("*", "MeshInstance3D", true, false):
		if not str(n.name).begins_with("Studio"):
			out[str(on.get_path_to(n))] = [(n as MeshInstance3D).mesh, (n as MeshInstance3D).layers]
	return out

func _main() -> void:
	await _frames(60)
	var studio_tab: Node = root.find_child("DevStudio", true, false)
	player = studio_tab.player
	tune = player.data_store.tuning
	var suit: Node = player.get_node_or_null("Studio")
	check(suit != null, "the game carries the wardrobe")
	tune["studio_me"] = 0.0
	tune["studio_rival"] = 0.0
	await _tier(4)
	await _frames(40)
	var me: Node3D = player.custom_model_root
	var before: Dictionary = _state(me)
	var scene_mat: ShaderMaterial = studio_tab.target_tier._scene
	var edge: float = (scene_mat.get_shader_parameter("edge_col") as Color).a
	check(suit.worn.is_empty() and edge > 0.5, "slider 0: nobody wears a studio body")
	for who in range(1, suit.WHO.size()):
		tune["studio_me"] = float(who)
		tune["studio_rival"] = float(1 + who % 2)
		var ok: bool = await _until(func() -> bool: return suit.worn.size() == 2 and suit.worn.has(me.get_instance_id()) and suit.worn[me.get_instance_id()].who == suit.WHO[who])
		check(ok, "%s: both are dressed" % suit.WHO[who])
		if not ok:
			continue
		await _frames(10)
		var fig: RefCounted = suit.worn[me.get_instance_id()]
		check(fig.body.mesh.get_surface_count() >= 3 and fig.head != null and fig.head.mesh.get_blend_shape_count() == 3 and fig.head.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES != 0, "%s: body and face stand on his bones" % fig.who)
		var bare: int = 0
		for n in me.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if fig._his(mi) and mi.layers != 0 and mi.mesh != null and not mi.mesh.has_meta("nothing"):
				bare += 1
		check(bare == 0, "%s: nothing of the clothes below looks out (%d)" % [fig.who, bare])
	tune["studio_me"] = 0.0
	tune["studio_rival"] = 0.0
	await _frames(12)
	var after: Dictionary = _state(me)
	var wrong: Array = []
	for k in before:
		if after.get(k) != before[k]:
			wrong.append(k)
	check(suit.worn.is_empty() and wrong.is_empty() and me.find_children("Studio*", "", true, false).is_empty(), "slider 0 again: every mesh is back as it was %s" % [wrong])
	check(is_equal_approx((scene_mat.get_shader_parameter("edge_col") as Color).a, edge), "and the tier's outline too")
	tune["studio_me"] = 1.0
	await _until(func() -> bool: return suit.worn.size() == 1)
	await _tier(0)
	check(await _until(func() -> bool: return suit.worn.is_empty()), "on LOW nothing of it exists")
	print("STUDIO_TEST_PASS" if fails == 0 else "STUDIO_TEST_FAIL %d" % fails)
	quit(1 if fails > 0 else 0)
