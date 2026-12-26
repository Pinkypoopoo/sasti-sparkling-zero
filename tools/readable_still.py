#!/usr/bin/env python3
"""Does a small, blurred, grey still show his pose?   python3 -I tools/readable_still.py <dir of readable_still.gd> <sheet.png>

Every still is made grey, 120 px high and blurred. Along his outline the light just inside is set against the light just outside; a point is readable when
they are 0.10 apart (0..1). Prints the readable share of the whole outline and of its lower half (legs and coat); then how much lighter the floor beside
the lower half is than the dark cloth in it, the number that tells whether black stands on black. Draws a sheet of the small stills.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

NEED = 0.10
where, sheet = sys.argv[1:3]
tiles, sums = [], {}
for path in sorted(glob.glob(where + "/*_with.png")):
	name = os.path.basename(path)[:-9]
	full = Image.open(path).convert("RGB")
	bare = Image.open(path.replace("_with", "_bare")).convert("RGB")
	diff = np.asarray(full, float).max(2) - np.asarray(bare, float).max(2)
	body = Image.fromarray((np.abs(np.asarray(full, float) - np.asarray(bare, float)).max(2) > 14).astype(np.uint8) * 255)
	body = body.filter(ImageFilter.MedianFilter(7)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
	size = (round(120 * full.width / full.height), 120)
	grey = np.asarray(full.convert("L").resize(size, Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.9)), float) / 255
	m = np.asarray(body.resize(size, Image.BOX), float) > 127
	# only the fighter himself: the largest piece, without his mirror image below his feet
	rows = np.where(m.any(1))[0]
	if len(rows) == 0:
		continue
	pad = np.pad(m, 2)
	edge = [(y, x) for y in range(size[1]) for x in range(size[0]) if m[y, x] and not (pad[y + 1:y + 4, x + 1:x + 4]).all()]
	good = {"all": [0, 0], "low": [0, 0]}
	top, low = rows.min(), min(rows.max(), 112)
	for y, x in edge:
		if y > low:
			continue
		ys, xs = slice(max(0, y - 3), y + 4), slice(max(0, x - 3), x + 4)
		inside, outside = grey[ys, xs][m[ys, xs]], grey[ys, xs][~m[ys, xs]]
		if len(outside) == 0:
			continue
		seen = max(abs(inside.max() - np.median(outside)), abs(inside.min() - np.median(outside)) if inside.min() < np.median(outside) else 0) >= NEED
		for part in ("all", "low") if y > (top + low) / 2 else ("all",):
			good[part][0] += seen
			good[part][1] += 1
	low_half = np.zeros_like(m)
	low_half[(top + low) // 2:low + 1] = True
	near = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9)), float) > 127
	floor_l, cloth = grey[near & ~m & low_half], grey[m & low_half]
	apart = float(np.median(floor_l) - np.percentile(cloth, 20)) if len(floor_l) and len(cloth) else 0.0
	sums.setdefault("floor", []).append(apart * 100.0)
	out = {k: 100.0 * v[0] / max(1, v[1]) for k, v in good.items()}
	print("READ %-12s outline %3.0f %%  legs and coat %3.0f %%  floor over cloth %.2f" % (name, out["all"], out["low"], apart))
	for k in out:
		sums.setdefault(k, []).append(out[k])
	tiles.append(Image.fromarray((grey * 255).astype(np.uint8)).resize((size[0] * 2, 240), Image.NEAREST))
print("READ MEAN outline %.0f %%  legs and coat %.0f %%  floor over cloth %.2f, least %.2f" % (np.mean(sums["all"]), np.mean(sums["low"]), np.mean(sums["floor"]) / 100.0, min(sums["floor"]) / 100.0))
cols = 3
w, h = tiles[0].size
out = Image.new("L", (cols * w, -(-len(tiles) // cols) * h))
for i, t in enumerate(tiles):
	out.paste(t, (i % cols * w, i // cols * h))
out.save(sheet)
