"""Cuts the TARGET portrait out of its two pictures (tools/roster/target_card.gd): python3 -I tools/roster/cut_target_card.py <dir> <out.png> [x0 y0 x1 y1 = a patch of wall to leave out]"""
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

where, out = sys.argv[1:3]
full, bare = (Image.open("%s/card_%s.png" % (where, n)).convert("RGB") for n in ("with", "bare"))
diff = np.asarray(ImageChops.difference(full, bare)).max(2)
if len(sys.argv) > 6:
	x0, y0, x1, y1 = map(int, sys.argv[3:7])
	diff = diff.copy()
	diff[y0:y1, x0:x1] = 0
mask = Image.fromarray((diff > 26).astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(9)).filter(ImageFilter.MedianFilter(5))
# Where he is as dark as the wall behind him there are holes: what the outside cannot reach is his.
pad = Image.new("L", (mask.width + 2, mask.height + 2), 0)
pad.paste(mask, (1, 1))
for x in range(pad.width):  # his shoulders touch the lower edge: the outside is entered from the top and the sides only
	pad.putpixel((x, pad.height - 1), 255)
ImageDraw.floodfill(pad, (0, 0), 128)
his = Image.fromarray(((np.asarray(pad) != 128) * 255).astype(np.uint8)).crop((1, 1, mask.width + 1, mask.height + 1))
# Loose specks of light are not him: only the piece round his chest stays.
seed = (int(his.width * 0.5), int(his.height * 0.80))
while his.getpixel(seed) == 0:
	seed = (seed[0], seed[1] + 8)
ImageDraw.floodfill(his, seed, 77)
his = Image.fromarray(((np.asarray(his) == 77) * 255).astype(np.uint8))
full.putalpha(his.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8)))
full.resize((384, 480), Image.LANCZOS).save(out, optimize=True)
print("TARGET_CARD", out)
