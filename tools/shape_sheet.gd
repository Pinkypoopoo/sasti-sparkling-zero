extends SceneTree

# His key drawings as the game camera sees them, plain (top) and as a black shape (below): does each one read at once?
#   godot --path . --resolution 900x900 -s res://tools/shape_sheet.gd -- <out.jpg> shots=idle:0,guard:4,... [cols=8]
const LIB: String = "res://models/moves/target_varkhen.res"
const MODEL: String = "res://models/vrm/target/Varkhen_B.fighter.scn"
var opt: Dictionary = {}

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(1, args.size()):
		opt[args[i].get_slice("=", 0)] = args[i].get_slice("=", 1)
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
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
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
	ap.add_animation_library("", ResourceLoader.load(LIB, "", ResourceLoader.CACHE_MODE_IGNORE))
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var blades: Node = (load("res://weapon_mode.gd") as GDScript).call("of", model, true)
	var rig: Array = (load("res://vrm_fighter.gd") as GDScript).call("_hand_rig", skel)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	cam.fov = 40.0
	var look: Vector3 = Vector3(sin(deg_to_rad(float(opt.get("across", "38")))), 0.0, cos(deg_to_rad(float(opt.get("across", "38"))))) # past his shoulder at the rival, as in fight_camera.gd
	cam.position = Vector3(0.0, 1.25, 0.0) - look * 3.9
	cam.look_at(Vector3(0.0, 0.98, 0.0) + look * 0.2)
	var shots: PackedStringArray = str(opt.get("shots", "idle:0")).split(",", false)
	var cols: int = int(opt.get("cols", "8"))
	var size_px: int = 300
	var rows: int = int(ceilf(float(shots.size()) / float(cols)))
	var sheet := Image.create(cols * (size_px + 2), rows * 2 * (size_px + 2), false, Image.FORMAT_RGB8)
	for k in range(shots.size()):
		var clip: String = shots[k].get_slice(":", 0)
		var anim: Animation = ap.get_animation(clip)
		if anim == null:
			print("NO CLIP ", clip)
			continue
		ap.play(clip)
		ap.seek(minf(anim.length - 0.0001, float(shots[k].get_slice(":", 1)) / 24.0), true)
		(load("res://vrm_fighter.gd") as GDScript).call("_pose_hands", skel, rig, 0.35 if str(anim.get_meta("hands", "fist")) == "open" else 1.0)
		if blades != null: # armed clips show them in his hands from the drawing on which he takes them
			var at: float = float(shots[k].get_slice(":", 1))
			var takes: float = float(anim.get_meta("grab", 0.0))
			blades.set_process(false)
			blades.held = 0.0 if not clip.begins_with("w_") or (clip == "w_draw" and at < takes) or (clip == "w_sheath" and at >= takes) else 1.0
			blades._place()
		for shape in [false, true]:
			env.environment.background_color = Color.WHITE if shape else Color(0.62, 0.62, 0.64)
			floor_mesh.visible = not shape
			for m in model.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).material_override = black if shape else null
			await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			var h: int = mini(img.get_height(), img.get_width())
			img = img.get_region(Rect2i(int(img.get_width() * 0.5) - int(h * 0.5), 0, h, h))
			img.resize(size_px, size_px)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(0, 0, size_px, size_px), Vector2i((k % cols) * (size_px + 2), (floori(float(k) / float(cols)) * 2 + (1 if shape else 0)) * (size_px + 2)))
	sheet.save_jpg(args[0], 0.9)
	print("SHAPES ", shots.size())
	quit()
