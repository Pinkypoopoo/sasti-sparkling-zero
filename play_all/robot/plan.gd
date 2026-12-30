extends RefCounted

# What the robot app does, in this order. One entry = one start of the app, so no test inherits anything from the one before.
#   open/words = what the test gets instead of a command line; parts = what is measured in it: [name, seconds, sharpness, how it plays, what is set before]
# how: "fight" the hero uses everything he has, "bench" the old speed test's own bot (comparable with its card), "look" nobody touches anything,
#   "signs" the four arts of the hand signs in turn, the Tollkeeper too
# The names are what the results of two builds are compared by: do not rename them.
const FIGHT: String = "res://play_all/fight.gd"
const STEPS: Array[Dictionary] = [
	{"id": "combat", "name": "NEW COMBAT", "words": ["open=" + FIGHT], "parts": [
		["new", 40, 1.0, "fight", ""], ["as it was", 20, 1.0, "fight", "key:F3"], ["new, 75 %", 15, 0.75, "fight", "key:F3"], ["hand signs", 24, 1.0, "signs", "key:2"]]},
	{"id": "camera", "name": "FIRST / THIRD PERSON", "words": ["open=res://camera_lab/play.tscn", "tier=4"], "parts": [
		["one enemy", 15, 1.0, "fight", "key:1"], ["two enemies", 15, 1.0, "fight", "key:2"], ["in and out", 12, 1.0, "look", "key:3"], ["backstab", 12, 1.0, "look", "key:4"]]},
	{"id": "arena", "name": "LIVING ARENA", "words": ["open=res://play_all/nave_phone.gd"], "parts": [
		["start, 100 %", 25, 1.0, "fight", ""], ["start, 75 %", 15, 0.75, "fight", ""], ["place 2, 100 %", 20, 1.0, "fight", "key:F5"], ["place 2, 75 %", 15, 0.75, "fight", ""],
		["giant spells", 12, 1.0, "giant", ""], ["standing", 6, 1.0, "look", "key:F9"], ["no grass", 6, 1.0, "look", "off:grass"], ["no lines", 6, 1.0, "look", "off:lines"], ["no animals", 6, 1.0, "look", "off:animals"], ["dragon", 14, 1.0, "look", "dragon"],
		["planet of light", 12, 1.0, "fight", "world:planet of light"], ["planet of dark", 12, 1.0, "fight", "world:planet of dark"], ["dragon boss", 30, 1.0, "fight", "boss"]]},
	{"id": "arena_pc", "name": "LIVING ARENA, DRAWN AS ON THE LAPTOP", "words": ["open=res://play_all/nave_phone.gd", "drawing=pc"], "parts": [["start, 100 %", 12, 1.0, "fight", ""]]},
	{"id": "arena_2x", "name": "LIVING ARENA, EDGES HALF AS SMOOTH", "words": ["open=res://play_all/nave_phone.gd", "samples=1"], "parts": [["start, 100 %", 15, 1.0, "fight", ""], ["standing", 6, 1.0, "look", "key:F9"]]},
	{"id": "boss", "name": "LOOP BOSS", "words": ["open=res://loop_lab/loop.tscn", "tier=4"], "parts": [["the loop", 45, 1.0, "fight", ""]]},
	{"id": "look", "name": "DRAWN LOOK", "words": ["open=" + FIGHT, "look=1"], "parts": [
		["drawn", 25, 1.0, "fight", ""], ["today", 25, 1.0, "fight", "key:F3"], ["drawn again", 12, 1.0, "fight", "key:F3"],
		["drawn, solid hair", 12, 1.0, "fight", "tune:look4_tufts=0"], ["drawn, no shapes", 12, 1.0, "fight", "tune:look4_tufts=1,look4_shapes=0"]]}, # again: is it the look or the warm phone?
	{"id": "look_ismere", "name": "DRAWN LOOK, AGAINST ISMERE", "words": ["open=" + FIGHT, "look=1", "rival=15"], "parts": [["drawn", 15, 1.0, "fight", ""], ["today", 15, 1.0, "fight", "key:F3"]]},
	{"id": "arenas", "name": "THE THREE ARENAS", "words": ["open=" + FIGHT], "parts": [
		["ink cathedral", 40, 1.0, "bench", "arena:0"], ["megastructure", 25, 1.0, "bench", "arena:1"], ["gothic eclipse", 25, 1.0, "bench", "arena:2"],
		["cathedral, 75 %", 15, 0.75, "bench", "arena:0"], ["cathedral, 60 a second", 15, 1.0, "bench", "cap:60"]]},
	{"id": "game", "name": "THE WHOLE GAME", "words": ["open=res://boot.tscn"], "parts": [["its menu", 8, 1.0, "look", ""]]}]

const SIGNS: Array[Array] = [["CLOSE", "OPEN"], ["ROOT", "RISE"], ["RISE", "CLOSE", "TURN"], ["ROOT", "CLOSE", "TURN", "OPEN"]] # hand_signs.gd ARTS

# The fight, always the same: [what, seconds]. A word of keys.gd = that key, "hold X" = held for the time, "spell" and "awaken" = the game's own calls.
const MOVES: Array[Array] = [
	["hold move_forward", 0.5], ["dash", 0.35], ["attack", 0.28], ["attack", 0.28], ["attack", 0.45], ["heavy", 0.6], ["feint", 0.5], ["attack", 0.4],
	["hold guard", 0.4], ["grab", 1.1], ["hold move_left", 0.4], ["attack", 0.3], ["jump", 0.3], ["attack", 0.5], ["spell", 0.8],
	["hold move_right", 0.3], ["dash", 0.35], ["heavy", 0.6], ["spell", 0.7], ["art", 0.8], ["weapon", 0.7], ["attack", 0.3], ["attack", 0.3], ["heavy", 0.7],
	["hold move_back", 0.4], ["dash", 0.3], ["awaken", 0.9], ["attack", 0.3], ["spell", 0.7], ["hold guard", 0.5], ["weapon", 0.5], ["view", 0.4]]
