"""Cuts the TARGET portrait out with its mask (tools/roster/target_card.gd): python3 -I tools/roster/cut_target_card.py <dir> <out.png>"""
import sys

import numpy as np
from PIL import Image, ImageFilter

where, out = sys.argv[1:3]
full, mask = (Image.open("%s/card_%s.png" % (where, n)).convert("RGB") for n in ("with", "mask"))
his = Image.fromarray(((np.asarray(mask).max(2) < 110) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))  # with his own outline
full.putalpha(his.filter(ImageFilter.GaussianBlur(0.8)))
full.resize((384, 480), Image.LANCZOS).save(out, optimize=True)
print("TARGET_CARD", out)
