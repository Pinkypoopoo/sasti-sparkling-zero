"""Block U: cuts one fighter-grid picture (called by build_cards.sh).

  python3 -I tools/roster/cut_card.py portrait <still.png> <out.png>              keys out the flat backdrop
  python3 -I tools/roster/cut_card.py silhouette <roster_sheet.png> <out.png> <slot 1..10>   white bust shape
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = (192, 240)
# Front figures on roster_sheet.png (1530 px wide): rows of two; x range per column, y range per row.
COLS = [(55, 385), (795, 1115)]
ROWS = [(200, 598), (712, 1118), (1238, 1640), (1752, 2160), (2268, 2682)]
BUST = 0.47  # upper share of the figure that is shown


def portrait(src, out):
    im = Image.open(src).convert("RGB")
    a = np.asarray(im).astype(int)
    far = np.abs(a - a[2, 2]).sum(axis=2) > 60
    keep = np.asarray(Image.fromarray((far * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(5)))  # no backdrop fringe
    rgba = np.dstack([a, keep]).astype(np.uint8)
    Image.fromarray(rgba).resize(SIZE, Image.LANCZOS).save(out)


def silhouette(src, out, slot):
    row, col = divmod(slot - 1, 2)
    x0, x1 = COLS[col]
    y0, y1 = ROWS[row]
    im = Image.open(src).convert("RGB").crop((x0, y0, x1, y1))
    a = np.asarray(im).astype(int)
    paper = a[3, 3]
    solid = np.abs(a - paper).sum(axis=2) > 150
    mask = Image.fromarray((solid * 255).astype(np.uint8))
    mask = mask.filter(ImageFilter.MaxFilter(5))
    # Everything the outside cannot reach is inside the figure.
    pad = Image.new("L", (mask.width + 2, mask.height + 2), 0)
    pad.paste(mask, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    full = np.asarray(pad)[1:-1, 1:-1] != 128
    m = Image.fromarray((full * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(5))
    # Rulings of the sheet are thinner than anything on a figure.
    m = m.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5))
    ys, xs = np.nonzero(np.asarray(m))
    top, bottom = ys.min(), ys.max()
    h = int((bottom - top) * BUST)
    cx = int(np.median(xs))
    w = int(h * SIZE[0] / SIZE[1])
    box = (cx - w // 2, top - int(h * 0.06), cx - w // 2 + w, top - int(h * 0.06) + h)
    alpha = m.crop(box).resize(SIZE, Image.LANCZOS)
    white = Image.new("RGBA", SIZE, (255, 255, 255, 0))
    white.putalpha(alpha)
    white.save(out)


if sys.argv[1] == "portrait":
    portrait(sys.argv[2], sys.argv[3])
else:
    silhouette(sys.argv[2], sys.argv[3], int(sys.argv[4]))
print("CARD_OK", sys.argv[3])
