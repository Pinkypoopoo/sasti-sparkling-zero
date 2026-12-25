extends RefCounted

# Where does a blow get lost? In a test match against a person (auto_pvp.gd, play=human) every touch gets a number, and each station it
# passes on its way to a hit says so: touch, pad, lift, buffer or queue, swing, contact, blow on the wire, verdict of the other phone.
# tools/atk_report.py puts the logs of both phones together. Off, a station costs one look at `on`.

static var on: bool = false
static var lines: PackedStringArray = PackedStringArray()
static var touch: int = 0    # the newest touch
static var acting: int = 0   # the touch whose press is being carried out

static func start() -> void:
	on = true
	touch = 0
	acting = 0
	lines.clear()

static func say(station: String, no: int, more: String = "") -> void:
	if on:
		lines.append("SSZ_ATK clock=%d touch=%d %s %s" % [Time.get_ticks_msec(), no, station, more])

static func take() -> PackedStringArray:
	var out: PackedStringArray = lines.duplicate()
	lines.clear()
	return out
