"""An alphabet of our own for the scribe's ribbon: 32 signs drawn with a broad pen. r = the sign, g = its glow. python glyphs.py out.png"""
import sys
import numpy as np, cv2
R = np.random.default_rng(41)
S, K = 128, 4
im = np.zeros((2 * S * K, 16 * S * K), np.uint8)


def pen(img, pts, w):
    for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
        for t in np.linspace(0, 1, 26):
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            cv2.ellipse(img, (int(x), int(y)), (int(w), int(w * 0.52)), -38, 0, 360, 255, -1, cv2.LINE_AA)


def arc(cx, cy, r, a, b, k=1.0):
    t = np.radians(np.linspace(a, b, 22))
    return list(zip(cx + np.cos(t) * r * k, cy + np.sin(t) * r))


for g in range(32):
    c = np.zeros((S * K, S * K), np.uint8)
    u = lambda x, y: (x * S * K, y * S * K)
    x = R.uniform(.38, .62)
    strokes = [[u(x, .17), u(x + R.uniform(-.08, .08), .83)]] if g % 4 != 3 else [arc(.5 * S * K, .5 * S * K, .25 * S * K, R.uniform(0, 90), R.uniform(260, 330))]
    for _ in range(2 + g % 2):
        k = R.integers(0, 5)
        y = R.uniform(.25, .72)
        if k == 0:
            strokes.append([u(x - .20, y), u(x + .20, y - R.uniform(-.08, .08))])
        elif k == 1:
            strokes.append(arc((x + .02) * S * K, y * S * K, .15 * S * K, -100, R.uniform(60, 130)))
        elif k == 2:
            strokes.append([u(x - .02, y), u(x + R.choice([-1, 1]) * .21, y + R.choice([-1, 1]) * .19)])
        elif k == 3:
            strokes.append(arc((x - .10) * S * K, y * S * K, .12 * S * K, 40, 280))
        else:
            strokes.append([u(x + .17, y), u(x + .185, y + .01)])
    for s in strokes:
        pen(c, s, S * K * 0.050)
    r, q = divmod(g, 16)
    im[r * S * K:(r + 1) * S * K, q * S * K:(q + 1) * S * K] = c
a = cv2.resize(im, (16 * S, 2 * S), interpolation=cv2.INTER_AREA)
b = np.clip(cv2.GaussianBlur(a, (0, 0), 7).astype(float) * 1.7, 0, 255)
cv2.imwrite(sys.argv[1], np.dstack([a * 0, b, a]).astype(np.uint8))
