#!/usr/bin/env python3
# After bake_city.gd: counts again how high the three far pictures reach and writes city_tops.gd.   python3 world_lab/count_tops.py
import os, re
import numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
here = os.path.dirname(os.path.abspath(__file__))
src = open(f"{here}/city_tops.gd").read()
for ring in ("near", "mid", "far", "light_far", "light_mid", "dark_far", "dark_mid"):
    a = np.array(Image.open(f"{here}/art/city_{ring}.png")) > 12
    high, wide = a.shape
    text = ""
    for i in range(512):
        c = a[:, i * wide // 512:(i + 1) * wide // 512].any(axis=1)
        y = int(np.argmax(c)) if c.any() else high
        text += "%02x" % min(255, int(np.ceil((high - y) / high * 255)) + 2)
    src = re.sub(r'("%s": ")[0-9a-f]+"' % ring, lambda m: m.group(1) + text + '"', src)
open(f"{here}/city_tops.gd", "w").write(src)
