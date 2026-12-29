extends Node3D

# What the arena sounds like. Five beds lie under everything (air in the nave, wind round the pillars, grass, crickets, water at the shore) and follow the
# same wind and the same blows as the picture. After a heavy blow the night holds its breath: the beds drop, the crickets stop, then the wind comes back
# first and the crickets last. After a giant one the drowned bell answers. The punches themselves belong to the game's own sound bank.
const Field := preload("res://world_lab/field.gd")
const BEDS: Dictionary = {"deep": -10.0, "howl": -15.0, "grass": -13.0, "night": -7.0}
const SINGLES: Dictionary = {"caw": 4, "wings": 3, "swish": 3, "splash": 1, "stone": 3, "bell": 1, "stag": 1}
const VOICES: int = 10

var world: Node3D = null
var hush: float = 0.0            # 1 right after the heaviest blow, falls back to 0
var log_of: Array[String] = []   # what was started, for the checks
var _bed: Dictionary = {}
var _shore: AudioStreamPlayer3D = null
var _pool: Array[AudioStreamPlayer3D] = []
var _next: int = 0
var _streams: Dictionary = {}
var _last: Dictionary = {}
var _since: float = 60.0         # seconds since the last heavy blow
var _calls: float = 6.0
var _toll: float = -1.0
var _mute: bool = DisplayServer.get_name() == "headless"
var _rng := RandomNumberGenerator.new()
var _wind := Image.new()

var _look_s: float = 0.0
var _water := Vector3(0, 0, -30)

func _ready() -> void:
	_rng.seed = 9
	var bus: StringName = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"
	for k in BEDS:
		var p := AudioStreamPlayer.new()
		p.stream = _load("bed_%s" % k, true)
		p.volume_db = -70.0
		p.bus = bus
		add_child(p)
		_bed[k] = p
	_shore = AudioStreamPlayer3D.new()
	_shore.stream = _load("bed_water", true)
	_shore.unit_size = 9.0
	_shore.max_distance = 70.0
	_shore.volume_db = -70.0
	_shore.bus = bus
	add_child(_shore)
	for k in SINGLES:
		_streams[k] = []
		for i in range(SINGLES[k]):
			_streams[k].append(_load("%s_%d" % [k, i + 1], false))
	for i in range(VOICES):
		var p := AudioStreamPlayer3D.new()
		p.bus = bus
		add_child(p)
		_pool.append(p)
	if not _mute:
		for k in _bed:
			_bed[k].play(_rng.randf() * 5.0)
		_shore.play()

func _load(what: String, round_and_round: bool) -> AudioStreamOggVorbis:
	var s: AudioStreamOggVorbis = load("res://world_lab/audio/%s.ogg" % what)
	s.loop = round_and_round
	return s

# One sound at a place. near = metres at which it has its full loudness.
func one(sound_set: String, at: Vector3, db: float, near: float, pitch: float = 1.0, wobble: float = 0.08) -> void:
	log_of.append(sound_set)
	if log_of.size() > 40:
		log_of.pop_front()
	var gain: float = float(world.look["sound"])
	if _mute or gain < 0.01:
		return
	var all: Array = _streams[sound_set]
	var k: int = _rng.randi() % all.size()
	if all.size() > 1 and k == int(_last.get(sound_set, -1)):
		k = (k + 1) % all.size()
	_last[sound_set] = k
	var p: AudioStreamPlayer3D = null
	for i in range(VOICES):
		var q: AudioStreamPlayer3D = _pool[(_next + i) % VOICES]
		if not q.playing:
			p = q
			_next = (_next + i + 1) % VOICES
			break
	if p == null: # all busy: the oldest makes room, but never the bell
		p = _pool[_next]
		_next = (_next + 1) % VOICES
		if (_streams["bell"] as Array).has(p.stream):
			p = _pool[_next]
			_next = (_next + 1) % VOICES
	p.stream = all[k]
	p.position = at
	p.unit_size = near
	p.max_distance = near * 14.0
	p.volume_db = db + linear_to_db(gain)
	p.pitch_scale = pitch * (1.0 + _rng.randf_range(-wobble, wobble))
	p.play()

# --- called by world.gd, broken.gd and life.gd ---------------------------------------------------------------------------------------------------

func struck(at: Vector3, strength: float) -> void:
	if strength >= 0.7:
		hush = maxf(hush, clampf((strength - 0.4) * 0.9, 0.0, 1.0))
		_since = 0.0
	if strength >= 0.75 and at.y < 2.5:
		if world.field.at(at.x, at.z) < world.WATER_Y:
			one("splash", at, -2.0 + 5.0 * strength, 9.0, 0.95 - 0.2 * strength)
		else:
			one("stone", at, -13.0 + 8.0 * strength, 8.0, 1.25 - 0.3 * strength)
	elif strength >= 0.3:
		one("swish", at, -10.0, 5.0, 0.9)
	if strength >= 1.2 and _toll < 0.0:
		_toll = 1.7 # it answers when the stones have come down

func rushed(at: Vector3, strength: float) -> void:
	if at.y - world.field.at(at.x, at.z) < 2.0:
		one("swish", at, -9.0 + 4.0 * strength, 5.0, 1.05)

func crumble(at: Vector3, strength: float) -> void:
	one("stone", at, -9.0 + 7.0 * strength, 7.0 + 6.0 * strength, 1.15 - 0.35 * strength)

func crows_up(at: Vector3, many: int) -> void: # a wave of them leaves the stones
	one("wings", at, -9.0 + minf(float(many), 8.0), 8.0, 0.95)
	one("caw", at + Vector3.UP * 3.0, -8.0, 12.0, 0.95)

func stag_leaves(at: Vector3) -> void:
	one("stag", at, -8.0, 16.0, 0.8, 0.02)

func clear() -> void:
	hush = 0.0
	_since = 60.0
	_toll = -1.0

# The same gust that bends the grass where the camera is (field.gdshaderinc), read from the same noise picture.
func _gust(p: Vector2) -> float:
	if _wind.is_empty():
		_wind = (preload("res://world_lab/noise.png") as Texture2D).get_image()
		if _wind.is_compressed():
			_wind.decompress()
	var way := Vector2(0.80, 0.60)
	var x: float = p.dot(way)
	var y: float = p.dot(Vector2(-way.y, way.x))
	var t: float = world.clock
	var a: float = _noise(x * 0.0085 - t * 0.060, y * 0.0030 + t * 0.004)
	var b: float = _noise(x * 0.021 - t * 0.125, y * 0.0075)
	return smoothstep(0.52, 0.95, a * 0.68 + b * 0.32)

func _noise(u: float, v: float) -> float:
	var n: int = _wind.get_width()
	return _wind.get_pixel(posmod(int(u * float(n)), n), posmod(int(v * float(n)), n)).r

func step(delta: float) -> void:
	_since += delta
	hush = maxf(0.0, hush - delta * 0.16)
	if _toll >= 0.0:
		_toll -= delta
		if _toll < 0.0:
			var from := Vector3(-1.5, 3.0, -56.0) # the nearest bell answers
			var cam_at: Vector3 = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() != null else Vector3.ZERO
			for b in world.bells:
				if (b as Vector3).distance_to(cam_at) < from.distance_to(cam_at):
					from = b
			one("bell", cam_at + (from - cam_at).limit_length(90.0), 7.0, 30.0, 1.0, 0.0)
	var gain: float = float(world.look["sound"])
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var ear: Vector3 = cam.global_position
	var blow: float = float(world.look["wind"])
	var g: float = _gust(Vector2(ear.x, ear.z))
	var stir: float = 0.0 # blows that still shake the grass near the ear
	for i in range(10):
		var h: Vector4 = world._hows[i]
		if h.z > 0.0 and h.x < 2.0:
			stir = maxf(stir, h.z * exp(-h.x * 1.6))
	var want: Dictionary = {
		"deep": 1.0 - 0.35 * hush,
		"howl": (0.25 + 1.1 * g) * blow * (1.0 - 0.6 * hush),
		"grass": ((0.22 + 1.3 * g) * blow + 1.1 * stir) * float(world.look["grass"]) * (1.0 - 0.5 * hush),
		"night": float(world.look["animals"]) * smoothstep(4.0, 11.0, _since)}
	for k in want:
		var db: float = BEDS[k] + linear_to_db(clampf(float(want[k]) * gain, 0.0001, 2.0))
		var p: AudioStreamPlayer = _bed[k]
		p.volume_db = move_toward(p.volume_db, db, delta * (60.0 if db < p.volume_db or k == "grass" else 22.0))
	_look_s -= delta
	if _look_s < 0.0: # the nearest water
		_look_s = 0.4
		var best: float = 61.0
		for j in range(-7, 8):
			for i in range(-7, 8):
				var p := Vector3(ear.x + 8.0 * float(i), 0.0, ear.z + 8.0 * float(j))
				var far: float = Vector2(p.x - ear.x, p.z - ear.z).length()
				if far < best and world.field.at(p.x, p.z) < world.WATER_Y:
					best = far
					_water = p
		if best > 60.0:
			_water = Vector3(ear.x, 0.0, minf(ear.z - 60.0, Field.shore(ear.x)))
	_shore.position = _shore.position.lerp(_water, clampf(delta * 1.5, 0.0, 1.0)) if _shore.position.distance_to(_water) < 80.0 else _water
	_shore.volume_db = -4.0 + linear_to_db(clampf((1.0 - 0.4 * hush) * gain, 0.0001, 2.0))
	_calls -= delta
	if _calls < 0.0:
		_calls = _rng.randf_range(5.0, 14.0)
		var up: Array = world.life.crows
		if _since > 6.0 and float(world.look["animals"]) > 0.02 and not up.is_empty():
			one("caw", up[_rng.randi() % up.size()].at, -10.0, 14.0, 0.95)
