extends SceneTree

# The moon does not move and the stones do not either, so their shadows can be worked out once for the whole country: art/shade.res, one texel per half
# metre. r = up to which height the air over this spot lies in shade (0 = none, else (height + 2) / 52), g = how far the next stone stands (0..4 m, for the
# foam round it). A phone reads this one picture instead of drawing every stone a second time for the moon (phone.gdshaderinc); it also gives the
# shade of what is too far away for the live shadows.
#   godot --path . --rendering-method mobile -s res://world_lab/bake_shade.gd -- step=1 dir=/tmp/shade   draws the country as the moon sees it, in 16 tiles
#   python3 world_lab/bake_shade.py /tmp/shade                                                             works out the heights
#   godot --headless --path . -s res://world_lab/bake_shade.gd -- step=2 dir=/tmp/shade                    packs them
const World := preload("res://world_lab/world.gd")
const TILE: float = 256.0
const WIDE: float = 460.0
const PX: int = 3680
const CODE: String = "shader_type spatial; render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled; varying float v; uniform vec3 way; void vertex() { v = dot((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, way) + 1000.0; } void fragment() { ALBEDO = vec3(floor(v / 4.0) / 1024.0, fract(v / 4.0), 1.0); }"
var opt: Dictionary = {"step": "1", "dir": "/tmp/shade", "plan": "middle"} # plan=light, plan=dark: the two other worlds

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.substr(a.find("=") + 1)
	if opt["step"] == "2":
		var img := Image.load_from_file(str(opt["dir"]) + "/shade.png")
		img.convert(Image.FORMAT_RG8)
		print("SHADE saved ", ResourceSaver.save(img, World.Field.pic("shade", str(opt["plan"])), ResourceSaver.FLAG_COMPRESS), " ", img.get_size())
		quit()
		return
	_draw.call_deferred()

func _draw() -> void:
	var world := World.new()
	world.plan = opt["plan"]
	root.add_child(world)
	world.set_process(false)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = CODE
	m.set_shader_parameter("way", world.light_way)
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var own := g.material_override as ShaderMaterial
		var stone: bool = own != null and own.shader.resource_path.get_file().begins_with("stone") and not world.life.is_ancestor_of(g) and not world.flock.is_ancestor_of(g) and not world.broken.is_ancestor_of(g)
		g.visible = stone
		if stone:
			g.material_override = m
			var p: Node = g.get_parent()
			while p != world:
				(p as Node3D).visible = true
				p = p.get_parent()
	var sv := SubViewport.new()
	sv.size = Vector2i(PX, PX)
	sv.use_hdr_2d = true
	sv.own_world_3d = false
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	root.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = WIDE
	cam.near = 1.0
	cam.far = 1200.0
	sv.add_child(cam)
	cam.make_current()
	for j in range(4):
		for i in range(4):
			var mid := Vector3((float(i) - 1.5) * TILE, 0.0, (float(j) - 1.5) * TILE)
			cam.look_at_from_position(mid + world.light_way * 500.0, mid)
			for k in range(3):
				await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = sv.get_texture().get_image()
			if i + j == 0:
				print("FORMAT ", img.get_format(), " basis ", cam.global_basis)
			img.convert(Image.FORMAT_RGBAF)
			img.convert(Image.FORMAT_RGF)
			FileAccess.open("%s/tile_%d_%d.raw" % [opt["dir"], i, j], FileAccess.WRITE).store_buffer(img.get_data())
	var solid: Array = []
	for b in world.bodies:
		var t: Transform3D = b["t"]
		var wide: Vector3 = b["box"]
		solid.append([t.origin.x, t.origin.y - wide.y * 0.5, t.origin.z, t.basis.x.x, t.basis.x.z, t.basis.z.x, t.basis.z.z, wide.x * 0.5, wide.z * 0.5, 1.0 if b.has("mesh") else 0.0, float(b.get("scale", 1.0))])
	for s in world.solids:
		if s["kind"] == "pier":
			solid.append([s["at"].x, -1.0, s["at"].z, 1, 0, 0, 1, float(s["r"]), 0.0, 2.0, 1.0])
	var c: Basis = cam.global_basis
	FileAccess.open("%s/info.json" % opt["dir"], FileAccess.WRITE).store_string(JSON.stringify({"x": [c.x.x, c.x.y, c.x.z], "y": [c.y.x, c.y.y, c.y.z], "way": [world.light_way.x, world.light_way.y, world.light_way.z], "solid": solid, "px": PX, "wide": WIDE, "tile": TILE}))
	FileAccess.open("%s/land.raw" % opt["dir"], FileAccess.WRITE).store_buffer(world.field.heights.get_data())
	print("SHADE drawn")
	quit()
