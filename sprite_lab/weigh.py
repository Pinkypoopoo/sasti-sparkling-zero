#!/usr/bin/env python3
"""How heavy is a fighter made of pictures? Measures the pictures lab.gd do=bake wrote.  weigh.py <dir> [poses today] [seconds of movement]"""
import glob, io, sys
import numpy as np
from PIL import Image

folder, poses, seconds = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 1050, float(sys.argv[3]) if len(sys.argv) > 3 else 58.5
area, disk = [], []
for name in sorted(glob.glob(folder + "/s_*.png")):
    im = Image.open(name).convert("RGBA")
    box = im.getchannel("A").point(lambda v: 255 if v > 10 else 0).getbbox()
    if box is None:
        continue
    w, h = [-(-n // 4) * 4 for n in (box[2] - box[0], box[3] - box[1])]  # graphics chips store blocks of 4 x 4
    area.append(w * h)
    buf = io.BytesIO()
    im.crop(box).save(buf, "WEBP", quality=85)
    disk.append(buf.tell())
a, d = float(np.mean(area)), float(np.mean(disk))
print(f"{len(area)} pictures, {im.width} px: trimmed {a / im.width ** 2:.0%} of the square, webp {d / 1024:.1f} KB each")
for label, p in (("today's drawings", poses), ("smooth, 60 a second", round(seconds * 60))):
    n = p * 48
    print(f"{label}: {p} poses x 16 directions x 3 heights = {n} pictures; graphics memory {n * a / 1e9:.1f} GB (BC7 / ASTC 4x4), {n * a * 3.56 / 8 / 1e9:.1f} GB (ASTC 6x6); on disk {n * d / 1e9:.1f} GB; at twice the size x4")
