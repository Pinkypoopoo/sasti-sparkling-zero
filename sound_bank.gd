extends Node

# Plays every sound of the game: sixteen pooled players for the effects, two decks for the music. dash_vfx.play_sfx() is the one door
# for effects, the studio picks the music. The recordings under audio/ are all CC0 (docs/AUDIO_LICENCES.md, tools/audio/build_audio.py)
# and come in sets of three. A cue stacks up to three sets, never repeats the variant it used last and shifts the pitch a little.
# Finished streams on their own players: hitstop, slow motion and a slow frame cannot starve them.

const StallLog := preload("res://stall_log.gd")
const VOICES: int = 16
const BUS_FX: StringName = &"Effects"
const BUS_MUSIC: StringName = &"Music"
const SILENCE_DB: float = -80.0
const SAME_CUE_S: float = 0.04 # two calls for one event (posture break + guard shattered) sound once

const SETS: Dictionary = {"swing": 3, "swing_heavy": 3, "crack": 3, "thud": 3, "slam": 3, "guard": 3, "parry": 3, "dash": 3, "cast": 3, "flare": 1, "ko": 3, "break": 3, "tap": 3, "flesh": 3, "drop": 3}

# cue: [rank, pitch wobble, [[set, dB, pitch], ...]]. When all players are busy a sound takes the oldest one of its own rank or lower,
# never a higher one: a menu tap cannot cut a parry, a parry cuts nothing while a player is free.
const CUES: Dictionary = {
	"slash": [1, 0.07, [["swing", 0.0, 1.1]]],
	"slash_heavy": [1, 0.06, [["swing_heavy", 0.0, 0.9]]],
	"vanish": [1, 0.06, [["dash", -2.0, 1.0]]],
	"menu_tap": [1, 0.04, [["tap", 0.0, 1.0]]],
	"dual_cast_fire": [2, 0.05, [["cast", -1.0, 1.0], ["flare", 0.0, 1.0]]],
	"shatter": [2, 0.05, [["break", 0.0, 1.0], ["slam", -2.0, 1.0]]], # a guard or a posture
	"rubble": [2, 0.08, [["slam", -2.0, 0.7], ["thud", -5.0, 0.6], ["crack", -7.0, 0.6]]], # stone
	"clash": [2, 0.05, [["guard", -2.0, 1.15], ["parry", -4.0, 0.9]]],
	"guard": [3, 0.05, [["guard", -1.0, 1.0], ["thud", -8.0, 0.9]]],
	"punch_light": [3, 0.06, [["crack", -4.0, 1.1], ["thud", -2.0, 1.1]]],
	"punch_heavy": [4, 0.05, [["crack", 0.0, 0.9], ["thud", 1.0, 0.82], ["slam", 0.0, 1.0]]],
	# New hits: a cheek gives (flesh), a heavy one has weight behind it (drop) and is over sooner; what lands on the body has less crack.
	"punch_face_light": [3, 0.06, [["crack", -3.0, 1.1], ["flesh", -5.0, 1.1], ["thud", -6.0, 1.1]]],
	"punch_face_heavy": [4, 0.05, [["crack", -1.0, 0.9], ["flesh", -6.0, 0.85], ["drop", -8.0, 1.0], ["thud", -9.0, 0.82]]],
	"punch_body_heavy": [4, 0.05, [["thud", 0.0, 0.8], ["flesh", -7.0, 0.7], ["drop", -5.0, 0.92], ["crack", -11.0, 0.8]]],
	"bone_break": [4, 0.05, [["crack", 1.0, 0.62], ["flesh", -4.0, 0.7], ["crack", -3.0, 1.35]]], # gore FULL: dry wood and something soft
	"bone_set": [3, 0.05, [["crack", -5.0, 1.25], ["flesh", -10.0, 1.2]]],
	"parry": [4, 0.04, [["parry", 1.0, 1.0]]],
	"deflect_clang": [4, 0.03, [["parry", -1.0, 0.75], ["guard", -6.0, 1.3]]],
	"ko": [5, 0.03, [["ko", 0.0, 1.0], ["crack", 1.0, 0.75], ["slam", 1.0, 0.8]]],
}
const TONE_RANK: int = 2 # generated cues (dash_vfx.SYNTH_CUES) without a recording
const TRACKS: Array[String] = ["ink_cathedral", "megastructure", "gothic_eclipse"] # by region
const MENU_TRACK: String = "menu"
const FADE_S: float = 1.2

var no_device: bool = DisplayServer.get_name() == "headless" # nobody listens: nothing is started (the sound gate switches it off)
var played: Array[Dictionary] = []  # what the last cue started: set, variant, pitch, voice (for the gate)
var track: String = ""              # the music that plays or fades in
var _streams: Dictionary = {}       # set -> [streams]; cue -> [tone]
var _swings: Array[AudioStream] = []
var _last: Dictionary = {}          # set -> variant used last
var _last_at: Dictionary = {}       # cue -> when it last sounded
var _voices: Array[AudioStreamPlayer] = []
var _rank: PackedInt32Array = PackedInt32Array()
var _since: PackedInt64Array = PackedInt64Array()
var _decks: Array[AudioStreamPlayer] = []
var _deck_gain: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _live: int = 0
var _loading: String = ""
var _fx_db: float = 0.0
var _music_db: float = 0.0
var _duck_db: float = 0.0           # how deep the music is ducked right now
var _duck_until: float = 0.0
var _duck_back: float = 12.0        # dB per second on the way back
var _hush: bool = false             # Ink Cut: everything fades to silence
var _hush_db: float = 0.0
var _clock: float = 1.0             # seconds, untouched by slow motion, one step per drawn frame (true in a rendered movie as well)
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # menu taps and music go on while the fight is paused
	_make_bus(BUS_FX)
	_make_bus(BUS_MUSIC)
	# A heavy hit is three recordings at once: the limiter keeps the sum from clipping.
	var limited: bool = false
	for i in range(AudioServer.get_bus_effect_count(0)):
		limited = limited or AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter
	if not limited:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, limiter)
	for key in SETS:
		var takes: Array[AudioStream] = []
		for i in range(int(SETS[key])):
			takes.append(load("res://audio/sfx/%s_%d.wav" % [key, i + 1]) as AudioStream)
		_streams[key] = takes
		if key.begins_with("swing"):
			_swings.append_array(takes)
	for i in range(VOICES):
		_voices.append(_player(BUS_FX))
	_rank.resize(VOICES)
	_since.resize(VOICES)
	for i in range(2):
		_decks.append(_player(BUS_MUSIC))

func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

static func _make_bus(bus: StringName) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")

func _exit_tree() -> void:
	stop_all()

func stop_all() -> void:
	stop_effects()
	for p in _decks:
		p.stop()

func stop_effects() -> void:
	for p in _voices:
		p.stop()

# --- Effects ----------------------------------------------------------------------------------------------------------------

func has_cue(cue: String) -> bool:
	return CUES.has(cue) or _streams.has("tone:" + cue)

func add_tone(cue: String, tone: AudioStream) -> void:
	_streams["tone:" + cue] = [tone]

func play(cue: String) -> void:
	if _clock - float(_last_at.get(cue, -1.0)) < SAME_CUE_S:
		return
	_last_at[cue] = _clock
	played.clear()
	var spec: Array = CUES.get(cue, [TONE_RANK, 0.02, [["tone:" + cue, -6.0, 1.0]]])
	for part in spec[2]:
		_start(str(part[0]), float(part[1]), float(part[2]) * _rng.randf_range(1.0 - float(spec[1]), 1.0 + float(spec[1])), int(spec[0]))

func _start(key: String, db: float, pitch: float, rank: int) -> void:
	var takes: Array = _streams.get(key, [])
	var v: int = _free_voice(rank)
	if takes.is_empty() or v < 0 or no_device:
		return
	var take: int = _rng.randi_range(0, takes.size() - 1)
	if takes.size() > 1 and take == int(_last.get(key, -1)):
		take = (take + 1) % takes.size()
	_last[key] = take
	var p: AudioStreamPlayer = _voices[v]
	p.stream = takes[take]
	p.volume_db = db
	p.pitch_scale = pitch
	var t0: int = Time.get_ticks_usec()
	p.play()
	if StallLog.on:
		StallLog.add("sound", t0)
		StallLog.used("sound", "%s %d" % [key, take])
	_rank[v] = rank
	_since[v] = Time.get_ticks_usec()
	played.append({"set": key, "take": take, "pitch": pitch, "voice": v})

# The whoosh makes room for the blow: what still sounds of it goes down just before the contact.
func hush_swing() -> void:
	for v in range(VOICES):
		if _voices[v].playing and _swings.has(_voices[v].stream):
			_voices[v].volume_db = minf(_voices[v].volume_db, -20.0)

func _free_voice(rank: int) -> int:
	var pick: int = -1
	for i in range(VOICES):
		if not _voices[i].playing:
			return i
		if _rank[i] <= rank and (pick < 0 or _rank[i] < _rank[pick] or (_rank[i] == _rank[pick] and _since[i] < _since[pick])):
			pick = i
	return pick

func voices_busy() -> int:
	var n: int = 0
	for p in _voices:
		n += 1 if p.playing else 0
	return n

# --- Volume, ducking, the Ink Cut's silence -----------------------------------------------------------------------------------

func set_volumes(effects: float, music: float) -> void:
	_fx_db = linear_to_db(maxf(0.0001, clampf(effects, 0.0, 1.0)))
	_music_db = linear_to_db(maxf(0.0001, clampf(music, 0.0, 1.0)))

# Pulls the music down at once, holds, then lets it back up over `back_s`. A deeper duck wins over a shallow one.
func duck(db: float, hold_s: float, back_s: float) -> void:
	if db <= 0.0 or (_clock < _duck_until and -_duck_db > db):
		return
	_duck_db = minf(_duck_db, -db)
	_duck_until = _clock + hold_s
	_duck_back = db / maxf(0.05, back_s)

# Ink Cut: what still rings fades out and nothing but silence is left, music included, until it is let go.
func hush(on: bool) -> void:
	_hush = on
	if not on:
		_hush_db = 0.0
		stop_effects() # whatever outlived the silence does not come back
		_apply_volumes()

func music_db() -> float:
	return maxf(SILENCE_DB, _music_db + _duck_db + _hush_db)

func _apply_volumes() -> void:
	_set_bus(BUS_FX, maxf(SILENCE_DB, _fx_db + _hush_db))
	_set_bus(BUS_MUSIC, music_db())

static func _set_bus(bus: StringName, db: float) -> void:
	var i: int = AudioServer.get_bus_index(bus)
	if i >= 0 and absf(AudioServer.get_bus_volume_db(i) - db) > 0.05:
		AudioServer.set_bus_volume_db(i, db)

# --- Music --------------------------------------------------------------------------------------------------------------------

func play_music(wanted: String) -> void:
	if wanted == track or no_device:
		return
	track = wanted
	if wanted != "" and _loading == "":
		_loading = wanted
		ResourceLoader.load_threaded_request(_music_path(wanted))

static func _music_path(wanted: String) -> String:
	return "res://audio/music/%s.ogg" % wanted

func deck_playing() -> bool:
	return _decks[_live].playing and _deck_gain[_live] > 0.0

func _process(delta: float) -> void:
	# The KO's slow motion must not stretch a fade.
	var dt: float = minf(0.1, delta / maxf(0.05, Engine.time_scale))
	_clock += dt
	if _clock >= _duck_until and _duck_db < 0.0:
		_duck_db = minf(0.0, _duck_db + _duck_back * dt)
	if _hush:
		_hush_db = maxf(SILENCE_DB, _hush_db - 180.0 * dt) # gone in under half a second
	_apply_volumes()
	if _loading != "":
		var state: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_music_path(_loading))
		if state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var tune: AudioStreamOggVorbis = ResourceLoader.load_threaded_get(_music_path(_loading)) as AudioStreamOggVorbis if state == ResourceLoader.THREAD_LOAD_LOADED else null
			var asked: String = _loading
			_loading = ""
			if asked != track:
				if track != "":
					_loading = track # the arena changed while the last track was loading
					ResourceLoader.load_threaded_request(_music_path(track))
			elif tune != null:
				tune.loop = true
				_live = 1 - _live
				_decks[_live].stream = tune
				_decks[_live].play()
				_deck_gain[_live] = 0.0
	for i in range(2):
		var goal: float = 1.0 if i == _live and track != "" else 0.0
		if _deck_gain[i] != goal: # exactly: "approximately" skipped the last step now and then, and the old track ran on unheard
			_deck_gain[i] = move_toward(_deck_gain[i], goal, dt / FADE_S)
			_decks[i].volume_db = linear_to_db(maxf(0.0001, _deck_gain[i]))
			if _deck_gain[i] <= 0.0:
				_decks[i].stop()
