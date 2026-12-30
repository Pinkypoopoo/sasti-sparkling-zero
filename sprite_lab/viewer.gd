extends SceneTree

# A quick look at the gear dress without the game around it (a few seconds instead of a minute): one pose, several views, one sheet.
#   godot --path . --resolution 700x900 -s res://sprite_lab/viewer.gd -- <out.png> [pose=idle:0] [views=20,90,180,-60] [dist=3.2] [at=1.0] [fov=36] [dress=1] [gear=cut:0.1+deep:0.5]
const Gear := preload("res://sprite_lab/gear.gd")
var opt: Dictionary = {"pose": "idle:0", "views": "20,90,180,-60", "dist": "3.2", "at": "1.0", "fov": "36", "dress": "1", "gear": ""}

func _initialize() -> void:
	_main.call_deferred()

func _grow(_delta: float, hair: Node) -> void:
	for k in range(12): # the springs come to rest at once
		hair.follow(str(opt.get("does", str(opt["pose"]).get_slice(":", 0))), opt.get("does", "") == "dash", 0.016)

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(1, args.size()):
		opt[args[i].get_slice("=", 0)] = args[i].get_slice("=", 1)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(str(opt.get("back", "5a1512")))
	root.add_child(env)
	var model: Node3D = (load("res://models/vrm/target/Varkhen_B.fighter.scn") as PackedScene).instantiate()
	root.add_child(model)
	var ap: AnimationPlayer = model.get_node("AnimationPlayer")
	if ap.has_animation_library(""):
		ap.remove_animation_library("")
	ap.add_animation_library("", ResourceLoader.load("res://models/moves/target_varkhen.res", "", ResourceLoader.CACHE_MODE_IGNORE))
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	if opt.has("bones"):
		for b in ["Arm_L", "Elbow_L", "Hand_L", "Hip_L", "Knee_L", "Foot_L", "Chest", "Neck", "Head", "Spine"]:
			if skel.find_bone(b) >= 0:
				print(b, " ", skel.get_bone_global_rest(skel.find_bone(b)).origin)
	var face := ShaderMaterial.new() # his drawn face, with the calm expression, as vrm_fighter.gd puts it on
	var meta: Dictionary = model.get_meta("vrm_fighter")
	face.shader = Shader.new()
	face.shader.code = FileAccess.get_file_as_string("res://target_face.gdshader").replace("//FX_LIGHT_GLSL", (load("res://fx_rig.gd") as GDScript).get("LIGHT_GLSL"))
	face.set_shader_parameter("atlas", load(str(meta["face_atlas"])))
	for key in meta.get("eyes", {}):
		face.set_shader_parameter(key, meta["eyes"][key])
	for n in model.find_children("*", "MeshInstance3D", true, false):
		for s in range(n.mesh.get_surface_count()):
			if n.mesh.surface_get_name(s) == "VrmFace":
				n.set_surface_override_material(s, face)
	var drawn: SkeletonModifier3D = (load("res://target_face.gd") as GDScript).new()
	drawn.setup(skel, null)
	drawn.material = face
	face.set_shader_parameter("bleed", Vector4.ONE * float(opt.get("bleed", "0")))
	drawn.forced = str(opt.get("face", "calm"))
	skel.add_child(drawn)
	var gear: RefCounted = null
	if opt["dress"] == "1":
		gear = Gear.new()
		gear.sheet = opt.get("sheet", "1") == "1"
		gear.dress(model)
		for kv in str(opt["gear"]).split("+", false):
			gear.tune(kv.get_slice(":", 0), float(kv.get_slice(":", 1)))
	if opt["pose"] != "rest":
		ap.play(str(opt["pose"]).get_slice(":", 0))
		ap.seek(float(str(opt["pose"]).get_slice(":", 1)) / 24.0, true)
		ap.pause()
		var rig: Array = (load("res://vrm_fighter.gd") as GDScript).call("_hand_rig", skel)
		(load("res://vrm_fighter.gd") as GDScript).call("_pose_hands", skel, rig, 1.0)
	var hair: MeshInstance3D = null
	if opt["dress"] == "1" and opt.get("hair", "1") == "1":
		hair = (load("res://sprite_lab/hair.gd") as GDScript).new()
		hair.setup(skel, gear.head_mats)
		hair.drawn = opt.get("drawn", "1") == "1"
		skel.add_child(hair)
		var bend: SkeletonModifier3D = (load("res://sprite_lab/angles.gd") as GDScript).new()
		bend.setup(skel, drawn, gear.head_mats)
		bend.favour = float(opt.get("favour", "1"))
		skel.add_child(bend)
		var shapes: SkeletonModifier3D = (load("res://sprite_lab/shapes.gd") as GDScript).new()
		shapes.setup(skel, ap)
		shapes.amount = float(opt.get("shapes", "1"))
		var tails: MeshInstance3D = (load("res://sprite_lab/hair.gd") as GDScript).new()
		tails.coat = true
		tails.setup(skel)
		skel.add_child(tails)
		shapes.after = func(d: float) -> void:
			bend.push = shapes.push
			_grow(d, hair)
			_grow(d, tails)
		skel.add_child(shapes)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = float(opt["fov"])
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	var stack: RefCounted = null
	if opt.has("stack"): # coarse, middle, fine: cut into slices (stack.gd)
		await process_frame
		gear.light(cam, model)
		stack = (load("res://sprite_lab/stack.gd") as GDScript).new()
		var t: int = Time.get_ticks_msec()
		stack.build(model, opt["stack"])
		print("SLOT stack %s: %d slices, %d triangles, cut in %d ms" % [opt["stack"], stack.layers, stack.rings * 2, Time.get_ticks_msec() - t])
	if gear != null: # health=0.3 strain=1 wounds=x:y:z:w/... aged=0..1 blood=1
		var many := PackedVector4Array()
		for w in str(opt.get("wounds", "")).split("/", false):
			var n: PackedFloat64Array = w.split_floats(":")
			many.append(Vector4(n[0], n[1], n[2], n[3]))
		many.resize(6)
		gear.opened(many, Color(0.40, 0.006, 0.022, float(opt.get("blood", "1"))))
		if opt.has("fit"): # the living map's colours
			gear.paint(Gear.Fit.ramp(load("res://world_lab/world.gd").PALETTES["moonlit"]["pal"]), 1.0)
		var flesh: RefCounted = (load("res://sprite_lab/flesh.gd") as GDScript).new()
		flesh.setup(skel, gear)
		flesh.amount = float(opt.get("flex", "1"))
		await process_frame
		flesh.tick(0.016, "heavy" if opt.get("strain", "0") == "1" else str(opt["pose"]), 0.0, float(opt.get("health", "1")), 1.0, true)
		flesh.aged(float(opt.get("aged", "0")))
	var cells: Array[Image] = []
	for _i in range(12): # the expression takes a moment
		await process_frame
	for a in str(opt["views"]).split(",", false):
		var y: float = float(opt["at"])
		cam.position = Vector3(0.0, y + 0.1, 0.0) + Vector3(sin(deg_to_rad(float(a))), 0.0, cos(deg_to_rad(float(a)))) * float(opt["dist"])
		if opt.has("up"): # the lens looks down on him, degrees
			cam.position = Vector3(0.0, y, 0.0) + Vector3(0.0, 0.0, float(opt["dist"])).rotated(Vector3.RIGHT, -deg_to_rad(float(opt["up"]))).rotated(Vector3.UP, deg_to_rad(float(a)))
		cam.look_at(Vector3(0.0, y, 0.0))
		if opt.has("head"): # the lens on his head, whatever he does; views are counted from the way his face looks
			var h: Transform3D = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head"))
			var way: Vector3 = (h.basis.orthonormalized() * skel.get_bone_global_rest(skel.find_bone("Head")).basis.orthonormalized().inverse()).z * Vector3(1.0, 0.0, 1.0)
			cam.position = h.origin + Vector3(0.0, 0.10, 0.0) + way.normalized().rotated(Vector3.UP, deg_to_rad(float(a))) * float(opt["dist"])
			cam.look_at(h.origin + Vector3(0.0, 0.08, 0.0))
		if gear != null:
			gear.light(cam, model)
		for _i in range(4):
			await process_frame
		await RenderingServer.frame_post_draw
		cells.append(root.get_texture().get_image())
		if opt.has("time"): # what one picture costs the graphics chip, to compare two ways of drawing the same
			RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
			var ms: PackedFloat32Array = []
			for _i in range(80):
				await process_frame
				ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			ms.sort()
			print("SLOT time at %s: %.2f ms" % [a, ms[40]])
	var w: int = cells[0].get_width()
	var sheet := Image.create(w * cells.size(), cells[0].get_height(), false, cells[0].get_format())
	for i in range(cells.size()):
		sheet.blit_rect(cells[i], Rect2i(Vector2i.ZERO, cells[i].get_size()), Vector2i(i * w, 0))
	sheet.save_png(args[0])
	quit()
