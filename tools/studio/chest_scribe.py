"""Inks the muscles of his front in metres of the standing body (x -0.65..0.65, y 1.56..0.96). r = ink, g = burning script light in the cuts. python chest_scribe.py out.png"""
import sys
import numpy as np, cv2
from scipy.interpolate import CubicSpline
W, H, K = 2048, 1024, 2
im = [np.zeros((H * K, W * K), np.uint8) for _ in range(2)]
R = np.random.default_rng(8)


def px(p):
    p = np.array(p, float)
    return np.stack([(p[:, 0] + .65) / 1.3 * W * K, (1.56 - p[:, 1]) / .6 * H * K], 1)


def curve(p, n=60):
    p = np.array(p, float)
    if len(p) < 3:
        return np.stack([np.linspace(p[0, i], p[-1, i], n) for i in (0, 1)], 1)
    t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    return CubicSpline(t, p)(np.linspace(0, t[-1], n))


def fill(p, ch=0, both=True):
    for s in ((1, -1) if both else (1,)):
        cv2.fillPoly(im[ch], [np.int32(px(np.array(p) * [s, 1]) * 16)], 255, cv2.LINE_AA, 4)


LINES = []


def pen(p, w, ch=0, both=True):
    """w: widths in mm along the way"""
    c = curve(p)
    if ch == 0:
        LINES.append(c)
    d = np.gradient(c, axis=0)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    o = np.stack([-d[:, 1], d[:, 0]], 1) * (np.interp(np.linspace(0, 1, len(c)), np.linspace(0, 1, len(w)), w) * .0005)[:, None]
    fill(np.vstack([c + o, (c - o)[::-1]]), ch, both)


# chest
fill(np.vstack([curve([(.006, 1.342), (.032, 1.322), (.095, 1.314), (.160, 1.342), (.207, 1.398)]), curve([(.207, 1.398), (.168, 1.326), (.100, 1.290), (.040, 1.298), (.006, 1.318)])]))
pen([(0, 1.452), (.001, 1.40), (0, 1.335)], [1, 7, 10], both=False)
pen([(.016, 1.458), (.09, 1.466), (.165, 1.490)], [9, 6, 1])
pen([(.030, 1.446), (.10, 1.452), (.15, 1.468)], [1, 5, 1])
for a, b in ((1.425, 1.418), (1.405, 1.392), (1.380, 1.366)):
    pen([(.190, a), (.135, (a + b) / 2 - .004), (.080, b)], [7, 4, .5])
pen([(.200, 1.512), (.222, 1.475), (.206, 1.425)], [1, 9, 11])
pen([(.170, 1.500), (.186, 1.465), (.184, 1.440)], [1, 5, 1])
# belly: a wall of blocks, black under each
pen([(0, 1.300), (.001, 1.24), (0, 1.178)], [9, 6, 5], both=False)
pen([(0, 1.160), (0, 1.12), (0, 1.075)], [6, 3, 1], both=False)
for y in (1.258, 1.212, 1.166):
    fill(np.vstack([curve([(.004, y + .004), (.034, y + .001), (.070, y + .016)]), curve([(.070, y + .010), (.036, y - .011), (.004, y - .008)])]))
pen([(.066, 1.298), (.077, 1.24), (.073, 1.17), (.052, 1.085)], [5, 11, 9, 1])
for i in range(5):  # ribs and the saw of the flank
    y = 1.302 - .029 * i
    fill(np.vstack([curve([(.150 - .006 * i, y + .016), (.118, y), (.086, y - .012)]), curve([(.086, y - .012), (.112, y - .016), (.146 - .006 * i, y - .002)])]))
pen([(.140, 1.150), (.108, 1.112), (.060, 1.062)], [10, 12, 2])
pen([(.118, 1.180), (.096, 1.150), (.088, 1.120)], [1, 7, 1])
# arms
pen([(.232, 1.472), (.295, 1.453), (.362, 1.466)], [9, 7, 1])
pen([(.225, 1.500), (.285, 1.487), (.350, 1.492)], [1, 7, 1])
pen([(.250, 1.440), (.310, 1.436), (.365, 1.446)], [3, 9, 3])
pen([(.385, 1.486), (.455, 1.468), (.530, 1.462)], [2, 9, 1])
pen([(.390, 1.452), (.455, 1.437), (.520, 1.446)], [7, 9, 1])
pen([(.402, 1.470), (.440, 1.455), (.490, 1.452)], [1, 5, 1])
# finer: fibres of the breast, saw of the flank, cords of belly and arm
for i in range(9):
    y = 1.352 + .011 * i
    pen([(.188 - .002 * i, y + .020), (.130, y + .004 + .004 * np.sin(i * 2.1)), (.064 + .012 * (i % 3), y - .002)], [2.6, 1.8, .3])
for i in range(6):
    y = 1.296 - .025 * i
    pen([(.168 - .006 * i, y + .022), (.140, y + .004), (.112, y - .006)], [6, 5, .5])
    pen([(.160 - .006 * i, y + .010), (.136, y - .004), (.118, y - .010)], [.5, 2.2, .4])
for y in (1.282, 1.236, 1.190):
    pen([(.012, y), (.036, y - .004), (.058, y + .006)], [.4, 2, .4])
    pen([(.016, y - .009), (.034, y - .012), (.050, y - .006)], [.3, 1.6, .3])
for i in range(5):
    pen([(.244 + .010 * i, 1.494 - .011 * i), (.300, 1.480 - .010 * i), (.356, 1.483 - .009 * i)], [.5, 2.2, .4])
    pen([(.392, 1.484 - .010 * i), (.450 + .01 * i, 1.476 - .010 * i), (.530, 1.466 - .006 * i)], [.5, 2.8, .4])
# light in some of the cuts: short, never in a row
for x, y, a, l, w in ((-.128, 1.306, .5, .022, 5), (-.050, 1.304, .1, .013, 4), (.176, 1.352, .8, .020, 5), (.070, 1.302, 0, .010, 4), (.004, 1.365, 1.55, .016, 4), (-.074, 1.232, 1.5, .020, 5), (.076, 1.196, 1.6, .016, 4), (-.040, 1.204, .1, .010, 4),
                    (.036, 1.251, .1, .012, 4), (-.118, 1.268, .3, .014, 4), (.122, 1.238, .3, .016, 5), (-.106, 1.110, .8, .022, 5), (.084, 1.086, .8, .016, 4), (.218, 1.462, 1.3, .016, 5), (-.214, 1.440, -1.3, .014, 5), (-.300, 1.453, .1, .024, 5),
                    (.330, 1.458, .2, .016, 4), (-.455, 1.468, -.1, .022, 5), (.470, 1.438, .1, .020, 5), (-.420, 1.446, -.2, .010, 4), (.505, 1.462, 0, .012, 4), (-.260, 1.490, -.2, .012, 4), (.002, 1.118, 1.5, .010, 3)):
    q = np.array([np.cos(a), np.sin(a)]) * l / 2
    pen([(x - q[0], y - q[1]), (x + q[0], y + q[1])], [1, w, w * .8, .5], 1, both=False)
for c in LINES:  # beads of light run along the black, now a drop, now a long one
    for s_ in (1, -1):
        for _ in range(R.poisson(.55)):
            i, n = int(R.integers(4, 44)), int(R.choice([3, 5, 8, 13], p=[.35, .3, .22, .13]))
            q = c[i:i + n] * [s_, 1] + R.normal(0, .0012, 2)
            w = R.uniform(4.5, 8.5)
            pen(q, [1.2, w, w * .8, .6], 1, both=False)
s = [cv2.resize(i, (W, H), interpolation=cv2.INTER_AREA) for i in im]
cv2.imwrite(sys.argv[1], np.dstack([s[0] * 0, s[1], s[0]]))
