extends RefCounted

# Everything the start menu offers. One entry = one test: "run" is what Godot gets on its command line.
# For the phone app (phone.gd): "touch" says how it is played with fingers, "taps" are its extra buttons, [what it says, the key it presses or a word phone_bar.gd knows].
const OPEN: String = "res://play_all/open.gd"
const LARGE: Array[String] = ["game", "arena"] # the large cards of the phone's start page
const LIST: Array[Dictionary] = [
	{"id": "combat", "name": "NEW COMBAT", "line": "Hits, feints, parries, steps, the air, hand signs.",
		"keys": "J K hit   N feint   F parry   Z grab   F3 old / new",
		"touch": "ATK: tap = hit, swipe = strong, half a swipe and back = feint.\nHold = guard, tap as his fist comes = parry, rest and push up = grab. SIGNS: flick both thumbs.",
		"taps": [["HOW: THE NEW MOVES", "moves"], ["OLD / NEW", "F3"], ["GORE", "F4"], ["HE STANDS STILL", "2"], ["HE FIGHTS", "1"]],
		"run": ["-s", OPEN, "--", "open=res://play_all/fight.gd"]},
	{"id": "camera", "name": "FIRST / THIRD PERSON", "line": "The view glides when he comes close.",
		"keys": "1 to 4 situations   F3 old / new",
		"touch": "Let him come close and push him away. The view changes by itself.",
		"taps": [["OLD / NEW", "F3"], ["ONE ENEMY", "1"], ["TWO ENEMIES", "2"], ["IN AND OUT", "3"], ["BACKSTAB", "4"], ["SHOW THE CIRCLE", "F4"]],
		"run": ["-s", OPEN, "--", "open=res://camera_lab/play.tscn", "tier=4"]},
	{"id": "arena", "name": "LIVING ARENA", "title": "THE NEW MAP", "line": "Three worlds joined by gates, and a dragon to fight.",
		"keys": "F5 next place   F6 sliders   F8 giant spell   F9 heal",
		"touch": "Fight, run through grass and water, blast the ground. The great rings are gates to the two planets.\nFIGHT THE DRAGON: run ahead onto the round of stone, then it comes.",
		"taps": [["FIGHT THE DRAGON", "F2"], ["PLANET OF LIGHT", "F11"], ["PLANET OF DARK", "F12"], ["NEXT PLACE", "F5"], ["SEE THE DRAGON", "F3"], ["GIANT SPELL", "F8"],
			["HEAL THE ARENA", "F9"], ["HOW: THE NEW MOVES", "moves"], ["FIGHTERS", "fighters"], ["MEASURE SPEED", "F7"]],
		"run": ["-s", "res://play_all/nave.gd"]},
	{"id": "boss", "name": "LOOP BOSS", "line": "He kills you, you wake, your body stays.",
		"keys": "G touch a body   C play dead   F2 ideas",
		"touch": "He kills you, you wake.\nTap the line of help when it shows.",
		"taps": [["PLAY DEAD", "C"], ["IDEAS ON / OFF", "F2"], ["START AGAIN", "begin_fight"]],
		"run": ["-s", OPEN, "--", "open=res://loop_lab/loop.tscn", "tier=4"]},
	{"id": "look", "name": "DRAWN LOOK", "line": "The same fight, drawn the Guilty Gear way.",
		"keys": "F3 today / drawn   2 he stands still",
		"touch": "The same fight. TODAY / DRAWN changes the look while you play.",
		"taps": [["TODAY / DRAWN", "F3"], ["HE STANDS STILL", "2"], ["HE FIGHTS", "1"]],
		"run": ["-s", OPEN, "--", "open=res://play_all/fight.gd", "look=1"]},
	{"id": "game", "name": "THE WHOLE GAME", "title": "PLAY THE GAME", "line": "The normal game with the new combat in it.",
		"keys": "Its own menu, all fighters and arenas",
		"touch": "Its own menu. The drawn look is in SETTINGS, FIGHTERS.",
		"taps": [],
		"run": ["-s", OPEN, "--", "open=res://boot.tscn", "best=1"]}]

static var given: PackedStringArray = [] # a phone has no command line: phone.gd puts the words of the picked test here

static func words() -> PackedStringArray:
	return OS.get_cmdline_user_args() if given.is_empty() else given

static func arg(key: String, other: String = "") -> String:
	for a in words():
		if a.get_slice("=", 0) == key:
			return a.substr(key.length() + 1)
	return other

# Until version 16a6fe1-6 the Living Arena left its size (480 m) and its switched-off effects in the save, for every test after it. Back to the standard.
static func heal() -> void:
	var saved: Variant = CombatData.read_profile()
	if not (saved is Dictionary) or not (saved as Dictionary).get("tuning") is Dictionary:
		return
	var tuning: Dictionary = saved["tuning"]
	if float(tuning.get("world_arena_radius_0", 92.0)) <= 140.0 and float(tuning.get("ai_leash_radius", 40.0)) <= 90.0:
		return
	for key: String in (load("res://world_lab/guest.gd") as GDScript).get_script_constant_map()["TUNING"]:
		tuning.erase(key)
	for key: String in ["ai_leash_radius", "world_arena_radius_0", "world_arena_radius_1", "world_arena_radius_2"]:
		tuning.erase(key)
	print("SAVE_HEALED ", CombatData.write_profile_atomic(saved))
