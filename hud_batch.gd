extends RefCounted

# One-frame HUD batcher. The HUD is drawn immediate-mode and every polygon, arc, circle and
# line used to be its own canvas draw call (80-100 per frame on the Redmi). The methods
# here have the CanvasItem.draw_* signatures, but they only queue triangles; flush() then
# sends the whole frame's shapes as ONE triangle array and the text in a second pass.
# Shapes keep their order; text always lands on top of the shapes. 2 draws instead of ~90.

const StallLog := preload("res://stall_log.gd")
const CIRCLE_SEGMENTS: int = 24

var _pts: PackedVector2Array = PackedVector2Array()
var _cols: PackedColorArray = PackedColorArray()
var _idx: PackedInt32Array = PackedInt32Array()
var _texts: Array = []
var shapes: int = 0
var strings: int = 0
var fade: float = 1.0 # opacity of whatever is queued from here on (the touch controls have their own)

func begin() -> void:
	fade = 1.0
	_pts.clear()
	_cols.clear()
	_idx.clear()
	_texts.clear()
	shapes = 0
	strings = 0

func _tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	col.a *= fade
	var base: int = _pts.size()
	_pts.append(a)
	_pts.append(b)
	_pts.append(c)
	_cols.append(col)
	_cols.append(col)
	_cols.append(col)
	_idx.append(base)
	_idx.append(base + 1)
	_idx.append(base + 2)

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	_tri(a, b, c, col)
	_tri(a, c, d, col)

func draw_rect(r: Rect2, col: Color, filled: bool = true, width: float = 1.0) -> void:
	shapes += 1
	if filled:
		_quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col)
		return
	var w: float = maxf(width, 1.0)
	var tl: Vector2 = r.position
	var br: Vector2 = r.end
	_quad(tl, Vector2(br.x, tl.y), Vector2(br.x, tl.y + w), Vector2(tl.x, tl.y + w), col)
	_quad(Vector2(tl.x, br.y - w), Vector2(br.x, br.y - w), br, Vector2(tl.x, br.y), col)
	_quad(Vector2(tl.x, tl.y + w), Vector2(tl.x + w, tl.y + w), Vector2(tl.x + w, br.y - w), Vector2(tl.x, br.y - w), col)
	_quad(Vector2(br.x - w, tl.y + w), Vector2(br.x, tl.y + w), Vector2(br.x, br.y - w), Vector2(br.x - w, br.y - w), col)

func draw_colored_polygon(points: PackedVector2Array, col: Color) -> void:
	shapes += 1
	var n: int = points.size()
	if n < 3:
		return
	if n == 3:
		_tri(points[0], points[1], points[2], col)
		return
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	for i in range(0, tris.size() - 2, 3):
		_tri(points[tris[i]], points[tris[i + 1]], points[tris[i + 2]], col)

func draw_circle(center: Vector2, radius: float, col: Color) -> void:
	shapes += 1
	var prev: Vector2 = center + Vector2(radius, 0.0)
	for i in range(1, CIRCLE_SEGMENTS + 1):
		var a: float = TAU * float(i) / float(CIRCLE_SEGMENTS)
		var cur: Vector2 = center + Vector2(cos(a), sin(a)) * radius
		_tri(center, prev, cur, col)
		prev = cur

func draw_line(from: Vector2, to: Vector2, col: Color, width: float = -1.0, _aa: bool = false) -> void:
	shapes += 1
	_segment(from, to, col, maxf(width, 1.0))

func _segment(from: Vector2, to: Vector2, col: Color, width: float) -> void:
	var d: Vector2 = to - from
	if d.length_squared() < 0.0001:
		return
	var n: Vector2 = Vector2(-d.y, d.x).normalized() * (width * 0.5)
	_quad(from + n, to + n, to - n, from - n, col)

func draw_polyline(points: PackedVector2Array, col: Color, width: float = -1.0, _aa: bool = false) -> void:
	shapes += 1
	for i in range(points.size() - 1):
		_segment(points[i], points[i + 1], col, maxf(width, 1.0))

func draw_arc(center: Vector2, radius: float, start: float, end: float, point_count: int, col: Color, width: float = -1.0, _aa: bool = false) -> void:
	shapes += 1
	var segs: int = maxi(point_count, 3)
	var half: float = maxf(width, 1.0) * 0.5
	var a0: float = start
	var prev_o: Vector2 = center + Vector2(cos(a0), sin(a0)) * (radius + half)
	var prev_i: Vector2 = center + Vector2(cos(a0), sin(a0)) * maxf(radius - half, 0.0)
	for k in range(1, segs + 1):
		var a: float = start + (end - start) * float(k) / float(segs)
		var dir: Vector2 = Vector2(cos(a), sin(a))
		var o: Vector2 = center + dir * (radius + half)
		var i: Vector2 = center + dir * maxf(radius - half, 0.0)
		_quad(prev_i, prev_o, o, i, col)
		prev_o = o
		prev_i = i

func draw_string(font: Font, pos: Vector2, text: String, align: int, width: float, size: int, col: Color) -> void:
	strings += 1
	if StallLog.on:
		StallLog.text(text, size)
	col.a *= fade
	_texts.append([font, pos, text, align, width, size, col])

# Shapes in one triangle array (one draw), then every string (one draw per font atlas).
func flush(item: CanvasItem) -> void:
	if not _idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), _idx, _pts, _cols)
	for t in _texts:
		item.draw_string(t[0] as Font, t[1] as Vector2, str(t[2]), int(t[3]) as HorizontalAlignment, float(t[4]), int(t[5]), t[6] as Color)
