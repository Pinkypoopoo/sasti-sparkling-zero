extends RefCounted

# Blows on the wire. Every blow gets a number; each SYNC repeats the last few, so one that arrives is enough and one that arrives
# five times still counts once. Text: "12.3,13.4" = blow 12 was move 3, blow 13 was move 4 (FighterStats.Move).

const KEEP: int = 6
var _sent: Array[Vector2i] = []
var _count: int = 0
var _seen: int = 0

func reset() -> void:
	_sent.clear()
	_count = 0
	_seen = 0

func add(move: int) -> void:
	_count += 1
	_sent.append(Vector2i(_count, move))
	if _sent.size() > KEEP:
		_sent.pop_front()

func count() -> int:
	return _count

func seen() -> int:
	return _seen

func text() -> String:
	var parts := PackedStringArray()
	for b in _sent:
		parts.append("%d.%d" % [b.x, b.y])
	return ",".join(parts)

# The moves in this text that were not seen before, oldest first. Junk is skipped; a number far ahead is refused.
func take(txt: String) -> Array[int]:
	var fresh: Array[int] = []
	if txt.length() > 96:
		return fresh
	for part in txt.split(",", false):
		var two: PackedStringArray = part.split(".")
		if two.size() != 2 or not two[0].is_valid_int() or not two[1].is_valid_int():
			continue
		var n: int = int(two[0])
		if n <= _seen or n > _seen + 500:
			continue
		_seen = n
		fresh.append(int(two[1]))
	return fresh
