extends RefCounted

# "Send feedback" for testers: four facts about this phone and this build, ready to copy, and a button that opens the web link of data/feedback.json.
# Nothing is sent by the game: he sees every line, copies it himself and pastes it into the form himself. No name, no account, no serial number, no
# place, nothing about other apps. While the link is empty the page says so and only offers to copy.

const Ota := preload("res://ota.gd")
const FILE: String = "res://data/feedback.json"

var _frames: int = 0
var _seconds: float = 0.0
var fight_fps: float = 0.0 # average of the running or last fight, 0 = none yet

# Fed by the HUD every frame; a fight counts from its third second on (the start still loads).
func tick(delta: float, fighting: bool) -> void:
	if not fighting:
		if _seconds > 0.0:
			_frames = 0
			_seconds = 0.0
		return
	_seconds += delta
	if _seconds > 3.0:
		_frames += 1
		if _seconds > 5.0:
			fight_fps = float(_frames) / (_seconds - 3.0)

# Only a plain https address counts, so a slip in the data file cannot open anything else.
static func link(file: String = FILE) -> String:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	var url: String = str((doc as Dictionary).get("url", "")).strip_edges() if doc is Dictionary else ""
	return url if url.begins_with("https://") and not url.contains(" ") and url.length() > 12 else ""

func lines(tier: String) -> PackedStringArray:
	return PackedStringArray([
		"Version: " + Ota.build_label(Ota.apk_build(), Ota.load_state()),
		"Device: " + OS.get_model_name(),
		"Graphics: " + tier,
		"Frames per second: " + ("%.0f in the last fight" % fight_fps if fight_fps > 0.0 else "no fight yet")])
