"""Paints his face on the flat map: he looks out of the dark of a hood. Strong brows, long narrow eyes, straight mouth. Coordinates of a 1400 sheet."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from facekit import *

stroke([(650, 604), (626, 583), (594, 572), (556, 574), (524, 588), (500, 584)], [3, 10, 15, 16, 12, .5], BLACK)
stroke([(530, 606), (556, 616), (588, 618), (622, 611)], [5, 4, 3, .5], BLACK, .9)
stroke([(640, 566), (604, 549), (560, 553), (522, 570)], [.5, 3, 3, .5], "1c1614", .8)
# brows: heavy, low, straight, thin at the end
stroke([(662, 545), (626, 527), (574, 517), (506, 537)], [13, 17, 13, .5], BLACK)
# nose and mouth
fill([(712, 690), (734, 742), (716, 754), (700, 750)], "1c1614", .55, both=False)
stroke([(676, 744), (688, 751), (700, 749)], [.5, 5, .5], "120d0c", .9, both=False)
stroke([(634, 838), (668, 838), (700, 843), (732, 838), (766, 838)], [1.5, 6, 6, 6, 1.5], BLACK, 1, both=False)
fill([(650, 836), (684, 822), (700, 826), (716, 822), (750, 836), (700, 841)], "2a201d", .6, both=False)
stroke([(672, 876), (700, 882), (728, 876)], [1, 9, 1], "120d0c", .8, both=False)
save(sys.argv[1])
