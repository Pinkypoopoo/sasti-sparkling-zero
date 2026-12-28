extends RefCounted

# The big tricks of the picture (switch "trick_director"): the drawing in black, white and one colour, the one-bit silhouette, the colour grade, the cut across
# the screen, the drawn word, the camera shot. Shown at every heavy blow they wear off within a quarter of an hour. Here a moment of the fight asks, and gets one
# trick or none: big moments nearly always, an ordinary heavy only when nothing has happened for a while. No trick twice in a row, each has its own rest.
# What belongs to every blow (the bent face, the stop, the smear, the ink lines, the dust) is no trick and never asks.
const WINDOW_F: int = 12          # what the same moment sets off elsewhere belongs to it
const TRICKS: Array[String] = ["ink", "one_bit", "grade", "slash", "word", "shot"]
# moment: [rank, the tricks that fit it]. Rank 5 always gets one, 0 only after trick_quiet_s without any.
const MOMENTS: Dictionary = {
	"ko": [5, ["ink", "grade", "slash"]],
	"guard_break": [4, ["ink", "shot", "one_bit", "grade"]],
	"super_parry": [4, ["one_bit", "word", "shot", "grade", "ink"]],
	"comeback": [4, ["grade", "ink", "slash"]],
	"finisher": [3, ["slash", "ink", "one_bit"]],
	"parry": [3, ["word", "shot", "one_bit", "slash"]],
	"counter": [2, ["slash", "ink"]],
	"feint": [2, ["one_bit", "slash", "ink"]],
	"throw": [2, ["shot", "ink", "one_bit"]],
	"taken": [2, ["ink", "one_bit"]],
	"clash": [2, ["grade", "shot"]],
	"air_slam": [2, ["shot", "ink", "grade"]],
	"wall_slam": [2, ["shot", "grade"]],
	"magic_fire": [2, ["grade", "shot"]], "magic_water": [2, ["grade", "shot"]], "magic_air": [2, ["grade", "shot"]], "magic_stone": [2, ["grade", "shot"]],
	"blast": [1, ["ink", "one_bit", "slash"]],
	"launch": [0, ["shot"]],
	"heavy_hit": [0, ["ink", "slash", "one_bit", "shot"]],
}
const REST: Array[float] = [-1.0, 1.4, 1.0, 0.66, 0.33, 0.0] # by rank: how much of trick_gap_s has to be over since the last one
const GRADES: Dictionary = {"ko": ["crimson_drench", 1.6], "guard_break": ["violet_night", 0.6], "super_parry": ["ice_blue", 0.5], "comeback": ["crimson_drench", 0.8], "clash": ["mono_grey", 0.7],
	"air_slam": ["violet_night", 0.8], "wall_slam": ["drab_green", 0.7], "magic_fire": ["crimson_drench", 1.0], "magic_water": ["ice_blue", 1.0], "magic_air": ["sickly_yellow", 1.0], "magic_stone": ["drab_green", 1.0]}
const SHOTS: Dictionary = {"guard_break": "guard_break_low", "super_parry": "push_in", "parry": "parry_two_shot", "air_slam": "top_down_drop", "wall_slam": "dutch_close", "launch": "low_heroic", "clash": "dutch_close", "throw": "low_heroic", "heavy_hit": "push_in",
	"magic_fire": "push_in", "magic_water": "whip_follow", "magic_air": "whip_follow", "magic_stone": "dutch_close"}

var player: Node = null
var now: String = ""              # the trick of this moment
var last: String = ""
var moment: String = ""
var shown: Array[Array] = []      # [frame, trick, moment], the last 400, for the gate and tools/trick_count.gd
var given: Array[Array] = []      # the same for what was handed out; a trick given and not shown is one lost
var _rank: int = -1
var _from: int = -100000
var _last_f: int = -100000
var _own: Dictionary = {}         # trick -> frame of its last time
var _logged: Dictionary = {}
var ahead: int = 0                # tests: frames that are taken as gone by

func _now() -> int:
	return Engine.get_physics_frames() + ahead

func _init(p_player: Node) -> void:
	player = p_player

func enabled() -> bool:
	return player.data_store != null and player.data_store.tuning_bool("trick_director", true)

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback)

func reset() -> void:
	now = ""
	_rank = -1
	_from = -100000

# A moment of the fight. Returns its trick, "" = it goes by without one.
func begin(what: String) -> String:
	if not enabled() or not MOMENTS.has(what):
		return ""
	var frame: int = _now()
	var rank: int = int(MOMENTS[what][0])
	if frame - _from <= WINDOW_F and (rank <= _rank or now != ""): # one moment, one trick; a smaller one inside it changes nothing
		return now
	_from = frame
	_rank = rank
	moment = what
	now = _pick(what, rank, frame)
	if now == "":
		return ""
	last = now
	_last_f = frame
	_own[now] = frame
	given.append([frame, now, what])
	if given.size() > 400:
		given.pop_front()
	if now == "grade" or now == "shot":
		_note(now)
		if player.fight_director != null:
			if now == "grade":
				player.fight_director.show_grade(str(GRADES[what][0]), float(GRADES[what][1]), 0.12)
			else:
				player.fight_director.start_shot(str(SHOTS[what]), rank)
	return now

func _pick(what: String, rank: int, frame: int) -> String:
	var since: float = float(frame - _last_f) / 60.0
	if since < (_tune("trick_quiet_s", 20.0) if rank == 0 else REST[rank] * _tune("trick_gap_s", 8.0)):
		return ""
	var best: String = ""
	var waited: float = -1.0
	for trick: String in MOMENTS[what][1]:
		var own: float = float(frame - int(_own.get(trick, -100000))) / 60.0
		if trick == last or _tune("trick_" + trick, 1.0) <= 0.0 or (rank < 5 and own < _tune("trick_rest_s", 16.0) * _tune("trick_" + trick, 1.0)):
			continue
		if own > waited + 0.01: # the one that was away the longest
			waited = own
			best = trick
	return best

# Whoever draws a trick asks here first. Without the director everything is drawn as it always was.
func on(trick: String) -> bool:
	if not is_on(trick):
		return false
	_note(trick)
	return true

func is_on(trick: String) -> bool:
	return not enabled() or (now == trick and _now() - _from <= WINDOW_F)

func _note(trick: String) -> void:
	var frame: int = _now()
	if frame - int(_logged.get(trick, -1000)) > WINDOW_F:
		shown.append([frame, trick, moment])
		if shown.size() > 400:
			shown.pop_front()
	_logged[trick] = frame
