extends SceneTree

# A studio fighter without the game round it: godot --path . --resolution 700x1000 -s res://studio/viewer.gd -- out.png who=thorn pose=idle:0 views=0,45,180 dist=3.2 at=1.0 fov=36 back=1c5a72
const Figure := preload("res://studio/figure.gd")
var opt: Dictionary = {"who": "thorn", "pose": "rest", "views": "0,45,180", "dist": "3.4", "at": "0.95", "fov": "34", "back": "1b6079", "up": "0", "x": "0"}

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(1, args.size()):
		opt[args[i].get_slice("=", 0)] = args[i].get_slice("=", 1)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(str(opt["back"]))
	root.add_child(env)
	var model: Node3D = (load("res://models/vrm/target/Varkhen_B.fighter.scn") as PackedScene).instantiate()
	root.add_child(model)
	var fig := Figure.new()
	fig.wear(model, str(opt["who"]))
	fig.face(int(opt.get("eyes", "0")), int(opt.get("lips", "0")))
	fig.armed(str(opt.get("armed", "0")) == "1")
	var skel: Skeleton3D = fig.skel
	if opt["pose"] != "rest":
		var ap: AnimationPlayer = model.get_node("AnimationPlayer")
		if ap.has_animation_library(""):
			ap.remove_animation_library("")
		ap.add_animation_library("", ResourceLoader.load("res://models/moves/target_varkhen.res", "", ResourceLoader.CACHE_MODE_IGNORE))
		ap.play(str(opt["pose"]).get_slice(":", 0))
		ap.seek(float(str(opt["pose"]).get_slice(":", 1)) / 24.0, true)
		ap.pause()
	for s: String in ["blink", "shout", "pain"]: # an expression held still: shout=1
		var i: int = fig.head.find_blend_shape_by_name(s)
		if opt.has(s) and i >= 0:
			fig.head.set_blend_shape_value(i, float(opt[s]))
	for kv in opt:
		if str(kv).begins_with("p_"):
			fig.tune(str(kv).substr(2), float(opt[kv]))
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = float(opt["fov"])
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for _i in 4:
		await process_frame
	var cells: Array[Image] = []
	for a in str(opt["views"]).split(",", false):
		var y: float = float(opt["at"])
		var mid := Vector3(float(opt["x"]), y, 0.0)
		if opt.has("head"):
			mid = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head"))).origin + Vector3(0.0, 0.07, 0.0)
		cam.position = mid + Vector3(0.0, 0.0, float(opt["dist"])).rotated(Vector3.RIGHT, -deg_to_rad(float(opt["up"]))).rotated(Vector3.UP, deg_to_rad(float(a)))
		cam.look_at(mid)
		fig.light(cam)
		for _i in range(int(opt.get("wait", "6"))):
			await process_frame
		await RenderingServer.frame_post_draw
		cells.append(root.get_texture().get_image())
	var w: int = cells[0].get_width()
	var sheet := Image.create(w * cells.size(), cells[0].get_height(), false, cells[0].get_format())
	for i in range(cells.size()):
		sheet.blit_rect(cells[i], Rect2i(Vector2i.ZERO, cells[i].get_size()), Vector2i(i * w, 0))
	sheet.save_png(args[0])
	quit()
