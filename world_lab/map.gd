extends RefCounted

# The plan of the whole country round the nave. x runs east, z south, metres; the nave lies at 0, 0 and the great moon stands over the north-north-west.
# Only numbers: bake_land.gd turns them into the picture of the land (art/land.res), places.gd puts the stones on it.
# The fight happens on nearly level ground everywhere (the game knows one floor, at 0), so what is high here is built, not heaped: the few hills lie at the
# rim or behind things.
const SPAN: float = 1024.0       # one side of the land picture
const N: int = 1024              # one number per metre
const RADIUS: float = 480.0      # the edge of the country: the sea falls into the abyss there (field.gdshaderinc EDGE)
const CELL: float = 8.0          # the summary per grass cell: least and most height, most grass, most red

const MOON_WAY := Vector2(-0.2614, -0.9652) # flat way to the great moon
const AVENUE := Vector2(-24.0, -92.0)       # where the way of the guards begins
const AQUEDUCT: Array = [Vector2(96.0, -176.0), Vector2(402.0, 38.0)]
const FOREST := Vector2(-222.0, 18.0)       # pillars without a roof
const STREET := Vector2(-168.0, 224.0)      # two fronts of houses, nothing behind them
const STREET_WAY := Vector2(0.52, 0.8542)
const GIANT := Vector2(186.0, 246.0)        # the one that fell, its sword beside it, the red field
const GATE := Vector2(18.0, 398.0)
const BELL_ISLE := Vector2(-296.0, -196.0)
const WHEEL := Vector2(96.0, 112.0)
const BELFRY := Vector2(-110.0, -104.0)      # the tower the great bell fell from
const DEEP := Vector2(150.0, -306.0)         # the one deep place of the north lake; the dragon comes up there
const DEEP_R: float = 92.0
const ROUND := Vector2(92.0, -338.0)         # a round of stone in the deep; the dragon keeps what hangs under it (boss.gd)
const ROUND_R: float = 22.0
const ROUND_WAY: Array = [Vector2(84.0, -268.0), Vector2(94.0, -290.0), Vector2(92.0, -318.0)] # the broken way out to it
const MOAT: float = 58.0                     # deep water goes round it so far
const STAIR := Vector2(62.0, -198.0)         # the first step; it climbs toward the deep and ends in the air
const BONES := Vector2(-84.0, 116.0)         # the middle of the breast of an older one
const BONES_WAY := Vector2(-0.94, 0.34)      # from its skull to its tail
const SWORDS := Vector2(-276.0, 262.0)       # the foot of the hill of swords
const LIGHT_GATE := Vector2(118.0, -43.0)     # the two rings one walks through to the other worlds (gate.gd), beside the old roads east and west of the nave
const DARK_GATE := Vector2(-104.0, 15.0)
const TOWERS: Array = [[Vector2(262.0, -318.0), 24.0, 128.0], [Vector2(-414.0, -52.0), 20.0, 104.0], [Vector2(398.0, 232.0), 26.0, 142.0], [Vector2(-196.0, 404.0), 22.0, 118.0], [Vector2(-120.0, -404.0), 18.0, 86.0]]

# Where one can begin: [name, where he stands, which way he looks, in which world ("" = this one)]
const STARTS: Array = [
	["nave", Vector2(0.0, 0.0), Vector2(0.0, -1.0)],
	["guards", Vector2(-38.0, -146.0), Vector2(-0.2614, -0.9652)],
	["aqueduct", Vector2(176.0, -86.0), Vector2(0.55, -0.83)],
	["pillars", Vector2(-160.0, 22.0), Vector2(-1.0, 0.0)],
	["street", Vector2(-126.0, 293.0), Vector2(-0.52, -0.8542)],
	["giant", Vector2(196.0, 158.0), Vector2(0.1, 1.0)],
	["gate", Vector2(18.0, 312.0), Vector2(0.0, 1.0)],
	["bell", Vector2(-262.0, -168.0), Vector2(-0.75, -0.66)],
	["bones", Vector2(31.0, 98.0), Vector2(-0.99, -0.10)],
	["swords", Vector2(-236.0, 232.0), Vector2(-0.74, 0.67)],
	["stair", Vector2(20.0, -230.0), Vector2(0.87, -0.49)],
	["belfry", Vector2(-58.0, -58.0), Vector2(-0.75, -0.66)],
	["round", Vector2(88.0, -276.0), Vector2(0.15, -0.99)],
	["light gate", Vector2(109.0, -39.7), Vector2(0.94, -0.342)],
	["dark gate", Vector2(-94.5, 14.0), Vector2(-0.994, 0.105)],
	["planet of light", Vector2(0.0, 122.0), Vector2(0.0, -1.0), "light"],
	["planet of dark", Vector2(0.0, 122.0), Vector2(0.0, -1.0), "dark"]]

# The three worlds. A gate: where it stands, which way out of it one comes (to those who meet it), where it leads and at which place one arrives there.
const GATES: Dictionary = {
	"middle": [[LIGHT_GATE, Vector2(-0.94, 0.342), "light", "planet of light"], [DARK_GATE, Vector2(0.994, -0.105), "dark", "planet of dark"]],
	"light": [[Vector2(0.0, 140.0), Vector2(0.0, -1.0), "middle", "light gate"]],
	"dark": [[Vector2(0.0, 140.0), Vector2(0.0, -1.0), "middle", "dark gate"]]}
const CALLED: Dictionary = {"middle": "THE DROWNED COUNTRY", "light": "THE PLANET OF LIGHT", "dark": "THE PLANET OF DARK"}

static func start(what: String) -> int:
	for i in range(STARTS.size()):
		if STARTS[i][0] == what:
			return i
	return 0

static func world_of(n: int) -> String:
	return str(STARTS[n][3]) if (STARTS[n] as Array).size() > 3 else "middle"

const HILLS: Array = [[-7.0, 66.0, 40.0, 5.2], [-338.0, 330.0, 150.0, 24.0], [430.0, 330.0, 120.0, 19.0], [-452.0, 96.0, 92.0, 13.0], [352.0, -356.0, 110.0, 12.0], [60.0, 474.0, 90.0, 9.0]]
const WAYS: Array = [ # the old paved roads: width, then the places they join
	[3.2, [Vector2(0, 36), Vector2(26, 52), Vector2(38, 88), Vector2(24, 150), Vector2(8, 230), Vector2(18, 330), Vector2(18, 396)]],
	[2.6, [Vector2(38, 88), Vector2(84, 100), Vector2(120, 160), Vector2(150, 205)]],
	[2.6, [Vector2(24, 150), Vector2(-40, 210), Vector2(-108, 302), Vector2(-168, 224), Vector2(-216, 146), Vector2(-200, 70)]],
	[2.8, [Vector2(-27, 6), Vector2(-90, 14), Vector2(-164, 18)]],
	[2.6, [Vector2(27, -4), Vector2(90, -20), Vector2(150, -70), Vector2(200, -96)]],
	[2.4, [Vector2(84, 100), Vector2(200, 60), Vector2(320, 10), Vector2(386, 38), Vector2(396, 200)]]]
const PATHS: Array = [ # younger ways, trodden, to the places that came later
	[2.0, [Vector2(-27, 6), Vector2(-30, 60), Vector2(-34, 96), Vector2(-84, 116), Vector2(-150, 140), Vector2(-216, 146)]],
	[2.0, [Vector2(-168, 224), Vector2(-226, 240), Vector2(-262, 254), Vector2(-318, 306)]]]
const RIVER: Array = [Vector2(330, 236), Vector2(262, 178), Vector2(236, 120), Vector2(170, 92), Vector2(142, 40), Vector2(96, 28), Vector2(72, -8), Vector2(66, -46)]

static func shore(x: float) -> float: # south of this line is land
	var wide: float = smoothstep(70.0, 220.0, absf(x))
	return -27.0 - 5.0 * sin(x * 0.07 + 0.8) - 2.0 * sin(x * 0.19) + wide * (55.0 * sin(x * 0.0125 + 0.7) + 28.0 * sin(x * 0.027 + 2.0))

static func off_line(p: Vector2, line: Array) -> float:
	var best: float = 1.0e9
	for i in range(line.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best

# Is this spot taken by something big? (metres of free ground left, negative = inside)
static func spare(p: Vector2) -> float:
	var d: float = p.length() - 60.0
	d = minf(d, off_line(p, AQUEDUCT) - 9.0)
	d = minf(d, off_line(p, [AVENUE, AVENUE + MOON_WAY * 330.0]) - 34.0)
	var f: Vector2 = (p - FOREST).abs() - Vector2(62.0, 50.0)
	d = minf(d, maxf(f.x, f.y))
	var s: Vector2 = p - STREET
	d = minf(d, maxf(absf(s.dot(STREET_WAY)) - 100.0, absf(s.dot(Vector2(-STREET_WAY.y, STREET_WAY.x))) - 22.0))
	d = minf(d, p.distance_to(GIANT) - 62.0)
	d = minf(d, p.distance_to(GATE) - 58.0)
	d = minf(d, p.distance_to(BELL_ISLE) - 24.0)
	d = minf(d, p.distance_to(WHEEL) - 24.0)
	for t in TOWERS:
		d = minf(d, p.distance_to(t[0]) - float(t[1]) * 1.2)
	for w in WAYS:
		d = minf(d, off_line(p, w[1]) - float(w[0]) - 1.0)
	return d

# The same for the places that were built later (places.gd _strewn: what would have stood there is left out, everything else stays where it was).
static func later(p: Vector2) -> float:
	var d: float = p.distance_to(BELFRY) - 24.0
	d = minf(d, p.distance_to(DEEP) - DEEP_R)
	d = minf(d, p.distance_to(ROUND) - MOAT - 8.0)
	d = minf(d, minf(p.distance_to(LIGHT_GATE), p.distance_to(DARK_GATE)) - 15.0)
	var go: Vector2 = (DEEP - STAIR).normalized()
	d = minf(d, off_line(p, [STAIR - go * 6.0, STAIR + go * 84.0]) - 18.0)
	d = minf(d, off_line(p, [BONES - BONES_WAY * 78.0, BONES + BONES_WAY * 88.0]) - 17.0)
	d = minf(d, p.distance_to(SWORDS + Vector2(-30.0, 34.0)) - 62.0)
	for w in PATHS:
		d = minf(d, off_line(p, w[1]) - float(w[0]) - 1.0)
	return d
