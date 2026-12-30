extends SceneTree

# Quick look at the baked movement: each clip as a row of drawings, his model under a plain light, from beside, from ahead or from behind his shoulder.
#   godot --path . --resolution 1600x900 -s res://tools/pose_sheet.gd -- <out dir> [clips=a,b] [view=side|front|back|eyes] [every=1] [who=Neris (another fighter in the borrowed drawings)]
const LIB: String = "res://models/moves/target_varkhen.res"
const MODEL: String = "res://models/vrm/target/Varkhen_B.fighter.scn"
var opt: Dictionary = {"clips": "", "view": "side", "every": "1"}

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(1, args.size()):
		opt[args[i].get_slice("=", 0)] = args[i].get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(args[0])
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.62, 0.64)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(6.0, 6.0)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.40, 0.40, 0.43)
	floor_mesh.material_override = dark
	root.add_child(floor_mesh)
	var who: String = str(opt.get("who", ""))
	var model: Node3D = (load(MODEL if who == "" else "res://models/vrm/%s.fighter.scn" % who) as PackedScene).instantiate()
	var meta: Dictionary = model.get_meta("vrm_fighter")
	var skin := StandardMaterial3D.new()
	skin.albedo_texture = load(str(meta.get("albedo_atlas", "")))
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	for m in model.find_children("*", "MeshInstance3D", true, false):
		for s in range((m as MeshInstance3D).mesh.get_surface_count()):
			(m as MeshInstance3D).set_surface_override_material(s, skin)
	root.add_child(model)
	var ap: AnimationPlayer = model.get_node("AnimationPlayer")
	if ap.has_animation_library(""):
		ap.remove_animation_library("")
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	if who == "":
		ap.add_animation_library("", ResourceLoader.load(LIB, "", ResourceLoader.CACHE_MODE_IGNORE))
	else:
		var game: GDScript = load("res://vrm_fighter.gd")
		var moves: Dictionary = game.call("_json_moves", who.to_lower())
		var lib: AnimationLibrary = game.call("_build_library", "res://models/hero.glb", model, skel, {"drop": 28.0, "spread": 14.0}, moves)["library"]
		(load("res://borrowed_moves.gd") as GDScript).call("lay", lib, skel, str(ap.get_node(ap.root_node).get_path_to(skel)), moves, game.get_script_constant_map()["LIBRARY_NAMES"])
		ap.add_animation_library("", lib)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var rig: Array = (load("res://vrm_fighter.gd") as GDScript).call("_hand_rig", skel)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var names: PackedStringArray = str(opt["clips"]).split(",", false)
	if names.is_empty():
		names = ap.get_animation_list()
	for clip in names:
		var full: String = clip + ("_fpp" if opt["view"] == "eyes" else "")
		var anim: Animation = ap.get_animation(full)
		var n: int = int(roundf(anim.length * 24.0))
		var cells: Array = []
		ap.play(full)
		for i in range(0, n + 1, maxi(1, int(opt["every"]))):
			ap.seek(minf(anim.length - 0.0001, float(i) / 24.0), true)
			(load("res://vrm_fighter.gd") as GDScript).call("_pose_hands", skel, rig, 0.35 if anim.has_meta("hands") else 1.0)
			match str(opt["view"]):
				"side":
					cam.fov = 32.0
					cam.position = Vector3(-4.4, 1.1, 0.35)
					cam.look_at(Vector3(0.0, 0.86, 0.35))
				"front":
					cam.fov = 32.0
					cam.position = Vector3(1.6, 1.3, 4.3)
					cam.look_at(Vector3(0.0, 0.86, 0.1))
				"back":
					cam.fov = 46.0
					cam.position = Vector3(-1.0, 1.65, -2.2)
					cam.look_at(Vector3(-0.35, 1.1, 1.6))
				"eyes":
					var head: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head")).origin
					cam.fov = 82.0
					cam.near = 0.05
					cam.position = Vector3(0.0, head.y + 0.08, 0.16)
					cam.look_at(cam.position + Vector3(0.0, -0.08, 1.0))
			await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			var h: int = img.get_height()
			img = img.get_region(Rect2i(int(img.get_width() * 0.5) - int(h * 0.5), 0, h, h) if opt["view"] != "eyes" else Rect2i(0, 0, img.get_width(), h))
			img.resize(220 if opt["view"] != "eyes" else 340, 220 if opt["view"] != "eyes" else 191)
			cells.append(img)
		var w: int = (cells[0] as Image).get_width()
		var cell_h: int = (cells[0] as Image).get_height()
		var cols: int = 9 if opt["view"] != "eyes" else 6
		var sheet := Image.create(cols * (w + 2), int(ceilf(float(cells.size()) / float(cols))) * (cell_h + 2), false, (cells[0] as Image).get_format())
		for i in range(cells.size()):
			sheet.blit_rect(cells[i], Rect2i(0, 0, w, cell_h), Vector2i((i % cols) * (w + 2), int(float(i) / float(cols)) * (cell_h + 2)))
		sheet.save_jpg("%s/%s_%s.jpg" % [args[0], opt["view"], clip], 0.9)
		print("SHEET ", clip, " ", cells.size())
	quit()
