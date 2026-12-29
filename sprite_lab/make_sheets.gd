extends SceneTree

# Writes sprite_lab/sheets.json: a colour sheet for every fighter of the roster, taken from the picture on his model. On these models one material is one flat
# colour already, so the light colour is that colour, a little cleaner, and the shadow colour is the same one moved towards violet, as a painter would.
# Hand-made sheets (gear.gd SHEET) win over these.   godot --headless --path . -s res://sprite_lab/make_sheets.gd
const LEAST: float = 0.0005          # square metres (twice): less than that is a splinter
const MOST_ART: float = 0.09         # how much the colour may vary before it counts as a painting that has to stay

func _initialize() -> void:
	var out: Dictionary = {}
	for file in DirAccess.get_files_at("res://models/vrm"):
		if file.ends_with(".fighter.scn"):
			var model: Node = (load("res://models/vrm/" + file) as PackedScene).instantiate()
			var meta: Dictionary = model.get_meta("vrm_fighter")
			var sheet: Dictionary = _sheet(model, meta)
			out[str(meta["name"])] = sheet
			print("%s %d colours" % [meta["name"], sheet.size()])
			model.free()
	var f := FileAccess.open("res://sprite_lab/sheets.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t", true))
	f.close()
	quit()

func _sheet(model: Node, meta: Dictionary) -> Dictionary:
	var img: Image = (load(str(meta["albedo_atlas"])) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var size := Vector2(img.get_size())
	var by: Dictionary = {}
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for s in range(mesh.get_surface_count()):
			var a: Array = mesh.surface_get_arrays(s)
			if a[Mesh.ARRAY_TEX_UV2] == null or str((mesh as ArrayMesh).surface_get_name(s)) == "VrmFace":
				continue
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var slots: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
			var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for i in range(0, ix.size(), 3):
				var slot: int = int(slots[ix[i]].x + 0.5)
				var area: float = (p[ix[i + 1]] - p[ix[i]]).cross(p[ix[i + 2]] - p[ix[i]]).length()
				var at: Vector2 = (uv[ix[i]] + uv[ix[i + 1]] + uv[ix[i + 2]]) / 3.0 * size
				var c: Color = img.get_pixel(clampi(int(at.x), 0, img.get_width() - 1), clampi(int(at.y), 0, img.get_height() - 1))
				var v := Vector3(c.r, c.g, c.b)
				var got: Array = by.get(slot, [0.0, Vector3.ZERO, 0.0])
				by[slot] = [got[0] + area, got[1] + v * area, got[2] + v.length_squared() * area]
	var kinds: PackedFloat32Array = meta["kinds"]
	var out: Dictionary = {}
	for slot in by:
		var mean: Vector3 = by[slot][1] / maxf(by[slot][0], 1e-9)
		var art: float = sqrt(maxf(0.0, by[slot][2] / maxf(by[slot][0], 1e-9) - mean.length_squared()))
		var kind: int = int(kinds[slot] + 0.5) if slot < kinds.size() else 0
		if kind == 8 or by[slot][0] < LEAST or art > MOST_ART:
			continue
		var pair: Array = pair_of(Color(mean.x, mean.y, mean.z), kind == 7)
		out[str(slot)] = [pair[0].to_html(false), pair[1].to_html(false), 0.0 if kind == 7 else 0.05]
	return out

static func pair_of(c: Color, hair: bool) -> Array:
	var lit := Color.from_hsv(c.h, minf(1.0, c.s * 1.25), clampf(c.v * 1.12 + 0.05, 0.0, 0.94))
	if c.s < 0.12: # a plain grey is a dead colour on paper: a breath of violet
		lit = Color.from_hsv(0.70, 0.12 + c.s * 0.5 if c.v < 0.6 else 0.04 + c.s, lit.v)
	var to: float = wrapf(0.74 - lit.h, -0.5, 0.5) # the short way round to violet
	var dark := Color.from_hsv(wrapf(lit.h + to * 0.30, 0.0, 1.0), minf(1.0, lit.s * 0.95 + 0.20), lit.v * lerpf(0.36, 0.58, lit.v) * (0.75 if hair and lit.v < 0.5 else 1.0))
	return [lit, dark]
