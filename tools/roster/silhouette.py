"""Block H: front silhouette of a roster fighter against its design sheet, as widths per height.

  python3 -I tools/roster/silhouette.py <sheet.pgm> <mask.pgm>

Both inputs are plain PGM (P2), dark = figure: the sheet's front figure (cropped by silhouette.sh from the box in
data/roster/<id>.json "sheet_front") and the game's flat-black mask (roster_stills.gd ... mask). Each is measured from
the sole to the hair top (on the sheet the hair top is the first dark row in the central band, so blades rising beside
the head do not count; the mask is shot without blades). Widths are printed as metres for a 1.80 m figure, so the two
columns compare shape, not scale. The sheet stands in an A-pose and the game fighter in his guard, so arm rows differ.
"""
import sys

HEIGHT_M = 1.80
BANDS = [("hem", 0.15, 0.30), ("coat", 0.30, 0.45), ("hips", 0.45, 0.58), ("waist", 0.58, 0.68),
	("chest", 0.68, 0.78), ("shoulders", 0.76, 0.84), ("head", 0.86, 0.97)]


def load(path):
	tok = open(path).read().split()
	assert tok[0] == "P2", path + " is not a plain PGM"
	w, h, mx = int(tok[1]), int(tok[2]), int(tok[3])
	px = list(map(int, tok[4:4 + w * h]))
	rows = []
	for y in range(h):
		row = px[y * w:(y + 1) * w]
		dark = [x for x in range(w) if row[x] < mx // 2]
		rows.append((dark[0], dark[-1], len(dark)) if len(dark) > 2 else None)
	return rows


def measure(rows):
	ys = [y for y, r in enumerate(rows) if r]
	sole = ys[-1]
	xs = sorted(x for r in rows if r for x in (r[0], r[1]))
	centre = xs[len(xs) // 2]
	span = sole - ys[0]
	band = max(4, int(span * 0.05))
	top = next(y for y in ys if rows[y][0] <= centre + band and rows[y][1] >= centre - band)
	return sole, top


def width_at(rows, sole, top, frac):
	"""Widest dark run (outer extent) over +-1% of the height around frac, in metres of a 1.80 m figure."""
	h = sole - top
	y0, y1 = int(sole - (frac + 0.01) * h), int(sole - (frac - 0.01) * h)
	best = 0
	for y in range(max(0, y0), min(len(rows), y1 + 1)):
		if rows[y]:
			best = max(best, rows[y][1] - rows[y][0])
	return best * HEIGHT_M / h


def main():
	sheet, game = load(sys.argv[1]), load(sys.argv[2])
	s_sole, s_top = measure(sheet)
	g_sole, g_top = measure(game)
	print("SILHOUETTE sheet %d px tall, game %d px tall (both scaled to %.2f m)" % (s_sole - s_top, g_sole - g_top, HEIGHT_M))
	print("%-10s %8s %8s %8s" % ("band", "sheet", "game", "game/sheet"))
	for name, lo, hi in BANDS:
		fr = [lo + (hi - lo) * k / 6 for k in range(7)]
		s = max(width_at(sheet, s_sole, s_top, f) for f in fr)
		g = max(width_at(game, g_sole, g_top, f) for f in fr)
		print("%-10s %7.3fm %7.3fm %8.2f" % (name, s, g, g / s if s > 0 else 0.0))
	print("rows (height m: sheet / game width m)")
	for k in range(2, 20):
		f = k / 20
		print("  %.2f: %.3f / %.3f" % (f * HEIGHT_M, width_at(sheet, s_sole, s_top, f), width_at(game, g_sole, g_top, f)))


main()
