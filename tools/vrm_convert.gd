extends SceneTree

# godot --headless --path . -s res://tools/vrm_convert.gd -- <name> [--face-blend 1.0] [--proxy-blend 0.85] [--no-masks] [--face-flat <tilt deg>] [--high 20000] [--low 6000] [--mode texture|palette] [--atlas 2048] [--roster <id>]
# Converts models/vrm/<name>.vrm into models/vrm/<name>.fighter.scn (+ <name>.face.png).
# --roster <id>: a roster fighter (data/roster/<id>.json): its base VRM plus its grafted parts, saved under its "out" name.
# Run `godot --headless --path . --import` once first so the .vrm is imported.

const Converter = preload("res://vrm_converter.gd")

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -- <name> [--face-blend 1.0] [--high 20000] [--low 6000] [--mode texture|palette] [--atlas 2048]")
		quit(2)
		return
	var vrm_name: String = args[0]
	var face_blend: float = 1.0
	var face_flat: float = -1.0
	var proxy_blend: float = Converter.PROXY_BLEND
	var high: int = Converter.BUDGET_HIGH
	var low: int = Converter.BUDGET_LOW
	var mode: String = "texture"
	var atlas_px: int = Converter.ALBEDO_SIZE
	var masks_on: bool = not args.has("--no-masks")
	var roster_id: String = ""
	var i: int = 1
	while i < args.size() - 1:
		match args[i]:
			"--face-blend":
				face_blend = float(args[i + 1])
			"--proxy-blend":
				proxy_blend = float(args[i + 1])
			"--face-flat":
				face_flat = float(args[i + 1])
			"--high":
				high = int(args[i + 1])
			"--low":
				low = int(args[i + 1])
			"--mode":
				mode = args[i + 1]
			"--atlas":
				atlas_px = int(args[i + 1])
			"--roster":
				roster_id = args[i + 1]
		i += 2
	var conv: RefCounted = Converter.new()
	# Block H: a roster fighter = a base VRM + the parts its Blender script built (data/roster/<id>.json).
	if not roster_id.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/%s.json" % roster_id))
		if not (parsed is Dictionary):
			print("VRM_CONVERT_ERROR: no data/roster/%s.json" % roster_id)
			print("VRM_CONVERT_FAIL")
			quit(1)
			return
		if (parsed as Dictionary).has("head"): # the TARGET tier's own head, finished in Blender
			conv = (load("res://tools/roster/vrm_converter_target.gd") as GDScript).new()
		conv.roster = parsed
		vrm_name = str((parsed as Dictionary).get("base_vrm", vrm_name))
	conv.proxy_blend = proxy_blend
	conv.face_flat_tilt = face_flat
	conv.masks_on = masks_on
	var t0: int = Time.get_ticks_msec()
	var ok: bool = conv.convert(vrm_name, face_blend, high, low, mode, atlas_px)
	for e in conv.errors:
		print("VRM_CONVERT_ERROR: ", e)
	if ok:
		print("VRM_CONVERT_OK ", JSON.stringify(conv.report), " in ", Time.get_ticks_msec() - t0, " ms")
	else:
		print("VRM_CONVERT_FAIL")
	quit(0 if ok else 1)
