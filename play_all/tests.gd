extends RefCounted

# Everything the start menu offers. One entry = one test: "run" is what Godot gets on its command line, "needs" the files of other folders it stands on
# (check.sh looks whether they are still there). `%s` stands for open.gd.
const OPEN: String = "res://play_all/open.gd"
const LIST: Array[Dictionary] = [
	{"id": "combat", "name": "NEW COMBAT", "line": "Hits on the face, feints, parries, grabs, gore.",
		"keys": "J K hit   N feint   F parry   Z grab   F3 old / new",
		"run": ["-s", OPEN, "--", "open=res://play_all/fight.gd"], "needs": ["res://face_hits.gd", "res://trick_director.gd"]},
	{"id": "camera", "name": "FIRST / THIRD PERSON", "line": "The view glides when he comes close.",
		"keys": "1 to 4 situations   F3 old / new",
		"run": ["-s", OPEN, "--", "open=res://camera_lab/play.tscn", "tier=4"], "needs": ["res://camera_lab/play.tscn"]},
	{"id": "arena", "name": "LIVING ARENA", "line": "The drowned nave: grass, water, animals, craters.",
		"keys": "F6 sliders   F8 giant spell   F9 heal",
		"run": ["-s", "res://play_all/nave.gd"], "needs": ["res://world_lab/play.gd"]},
	{"id": "boss", "name": "LOOP BOSS", "line": "He kills you, you wake, your body stays.",
		"keys": "G touch a body   C play dead   F2 ideas",
		"run": ["-s", OPEN, "--", "open=res://loop_lab/loop.tscn", "tier=4"], "needs": ["res://loop_lab/loop.tscn"]},
	{"id": "look", "name": "DRAWN LOOK", "line": "The same fight, drawn the Guilty Gear way.",
		"keys": "F3 today / drawn   2 he stands still",
		"run": ["-s", OPEN, "--", "open=res://play_all/fight.gd", "look=1"], "needs": ["res://sprite_lab/gear.gd", "res://sprite_lab/gear.gdshader"]},
	{"id": "game", "name": "THE WHOLE GAME", "line": "The normal game with the new combat in it.",
		"keys": "Its own menu, all fighters and arenas",
		"run": ["-s", OPEN, "--", "open=res://boot.tscn", "best=1"], "needs": ["res://boot.tscn"]}]

static func arg(key: String, other: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.get_slice("=", 0) == key:
			return a.substr(key.length() + 1)
	return other
