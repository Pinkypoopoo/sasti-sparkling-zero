extends Node

# Who wears a studio body (figure.gd) in the running game: sliders "studio_me" and "studio_rival". TARGET only. Picture only: reach, damage, moves and the wire stay.
const Figure := preload("res://studio/figure.gd")
const WHO: Array[String] = ["", "thorn", "scribe", "thorn_full"]
const TIER: int = 4
const GRADE: float = 0.20 # the arena's one colour lies thin over them
var player: Node3D = null
var worn: Dictionary = {} # model's id -> Figure
var _studio: Node = null

func _ready() -> void:
	process_priority = 1101 # after look4
	player = get_parent() as Node3D

func _wish(model: Node3D) -> String:
	var ds: Node = player.data_store
	if ds == null or ds.quality_tier_index() != TIER:
		return ""
	var n: int = int(player.tune_f("studio_me" if model == player.custom_model_root else "studio_rival", 0.0))
	var who: String = WHO[clampi(n, 0, WHO.size() - 1)]
	return who if who != "" and ResourceLoader.exists("res://studio/%s.res" % who) else ""

func _models() -> Array[Node3D]:
	if _studio == null or not is_instance_valid(_studio):
		_studio = get_tree().root.find_child("DevStudio", true, false)
	var ask: Array = [player.custom_model_root]
	var combat: Node = _studio.get("combat") if _studio != null else null
	if combat != null:
		for t in combat.target_stats:
			if is_instance_valid(t):
				ask.append((t as Node).get_node_or_null("BossVeilModel"))
	var out: Array[Node3D] = []
	for m in ask:
		if m != null and is_instance_valid(m) and m.is_inside_tree() and not m.is_queued_for_deletion() and m.has_meta("vrm_fighter"):
			out.append(m)
	return out

func _process(delta: float) -> void:
	var here: Array[Node3D] = _models()
	for id in worn.keys():
		if not is_instance_valid(worn[id].model) or not here.has(worn[id].model) or _wish(worn[id].model) != worn[id].who:
			if is_instance_valid(worn[id].model):
				worn[id].model.remove_meta("studio")
			worn[id].off()
			worn.erase(id)
	var eye: Camera3D = get_viewport().get_camera_3d()
	for m in here:
		var id: int = m.get_instance_id()
		var who: String = _wish(m)
		if who == "" or eye == null:
			continue
		if not worn.has(id):
			if not m.has_meta("studio"):
				m.set_meta("studio", who) # look4 takes its clothes off him first
				continue
			worn[id] = Figure.new()
			worn[id].wear(m, who)
		var one: Figure = worn[id]
		one.keep()
		one.light(eye)
		one.face(int(player.tune_f("studio_eyes", 0.0)), int(player.tune_f("studio_lips", 0.0)))
		one.live(delta)
		var mine: bool = m == player.custom_model_root
		one.eyes(mine and player.fpp_lens_active())
		var weapon: Node = player.WeaponMode.of(m) if mine else null
		one.draw_blade(weapon != null and weapon.armed)
	_weather()
	var look: Node = _studio.get("target_tier") if _studio != null else null
	if worn.is_empty():
		if _line >= 0.0 and look != null and look.get("_scene") is ShaderMaterial: # his outline and the arena's colour come back
			var had: Variant = (look.get("_scene") as ShaderMaterial).get_shader_parameter("edge_col")
			if had is Color:
				(look.get("_scene") as ShaderMaterial).set_shader_parameter("edge_col", Color(had, _line))
			if look.get("_finish") is ShaderMaterial:
				(look.get("_finish") as ShaderMaterial).set_shader_parameter("grade", player.tune_f("target_grade", 0.6))
		_line = -1.0
		return
	if look != null and look.get("_finish") is ShaderMaterial:
		(look.get("_finish") as ShaderMaterial).set_shader_parameter("grade", minf(GRADE, player.tune_f("target_grade", 0.6)))
	if look != null and look.get("_scene") is ShaderMaterial:
		var line: Variant = (look.get("_scene") as ShaderMaterial).get_shader_parameter("edge_col")
		if line is Color:
			if (line as Color).a > 0.0:
				_line = (line as Color).a
			(look.get("_scene") as ShaderMaterial).set_shader_parameter("edge_col", Color(line, 0.0))

# Her light and her sky come with her: the country turns to charcoal under deep blue.
const WEATHER: Dictionary = {"thorn": "storm", "thorn_full": "storm", "scribe": "ember"}
var _land: Node = null
func _weather() -> void:
	var now: Node = player.get_node("Look4")._land() if player.has_node("Look4") else null
	if now != _land:
		_land = now
		_mood = ""
	if _land == null:
		return
	var want: String = ""
	for id in worn:
		if worn[id].model == player.custom_model_root and player.tune_f("studio_mood", 1.0) > 0.5:
			want = str(WEATHER.get(worn[id].who, ""))
	if want != _mood:
		_mood = want
		_land.mood(want)
var _mood: String = ""
var _line: float = -1.0 # how strong the tier's own outline was before

func _exit_tree() -> void:
	for id in worn:
		if is_instance_valid(worn[id].model):
			worn[id].off()
	worn.clear()
