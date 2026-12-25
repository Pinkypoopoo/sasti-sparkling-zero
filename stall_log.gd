extends RefCounted

# What happened inside a slow frame. While a benchmark runs (`on`), the places that can cost time tell this log what they did and how long
# it took; perf_hud.gd takes it at the end of every frame and keeps the slowest twenty of each arena. Off, it costs one look at `on`.

static var on: bool = false
static var parts: Dictionary = {}          # name -> microseconds in this frame
static var events: PackedStringArray = PackedStringArray()
static var spawned: int = 0
static var _seen: Dictionary = {}          # what this run has already used once
static var _names: PackedStringArray = PackedStringArray()
const KEEP_EVENTS: int = 12
const KEEP_NAMES: int = 4

static func start() -> void:
	on = true
	_seen.clear()
	next_frame()

static func stop() -> void:
	on = false
	_seen.clear()
	next_frame()

static func next_frame() -> void:
	parts.clear()
	events.clear()
	_names.clear()
	spawned = 0

# t0 = Time.get_ticks_usec() before the work.
static func add(part: String, t0: int) -> void:
	parts[part] = int(parts.get(part, 0)) + Time.get_ticks_usec() - t0

static func note(what: String) -> void:
	if on and events.size() < KEEP_EVENTS:
		events.append(what)

# Something that costs more the first time it is used (a sound, an effect): the first use says so.
static func used(kind: String, what: String) -> void:
	if not on:
		return
	var key: String = kind + ":" + what
	note("%s%s %s" % ["" if _seen.has(key) else "first ", kind, what])
	_seen[key] = true

# Letters no text of this run has shown in this size have to be drawn into the font's picture first.
static func text(said: String, size: int) -> void:
	var key: int = hash(said) * 397 + size
	if _seen.has(key):
		return
	_seen[key] = true
	var fresh: String = ""
	for i in range(said.length()):
		var letter: int = said.unicode_at(i) * 1024 + size
		if not _seen.has(letter):
			_seen[letter] = true
			fresh += said[i]
	if fresh != "":
		note("new letters '%s' in size %d" % [fresh, size])

static func node_added(node: Node) -> void:
	spawned += 1
	if _names.size() < KEEP_NAMES:
		_names.append("%s %s" % [node.get_class(), str(node.name).trim_prefix("@")])

static func spawn_text() -> String:
	return "" if spawned == 0 else "%d new nodes (%s)" % [spawned, ", ".join(_names)]
