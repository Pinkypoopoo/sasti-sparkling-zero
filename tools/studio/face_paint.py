"""Her painted features, lifted from the drawing of face 2 onto face_form.flat(): brows, lashes and lids from the close-up of the eyes, nose and mouth from the front.
python face_paint.py out.png eyes.png front.png   Only what differs from the plain skin is kept; the skin itself is lit in the game."""
import sys
import numpy as np, cv2
N = 2048
S = N / 500.0
SKIN = np.array([0.930, 0.868, 0.828])   # of the drawing
LIT = np.array([0.855, 0.800, 0.770])    # of the game


def lift(img, kx, ox, ky, oy):
    """img px = front px * k + o, onto the map, twice as fine, sharp"""
    im = cv2.cvtColor(cv2.imread(img), cv2.COLOR_BGR2RGB).astype(np.float32) / 255
    im = cv2.bilateralFilter(im, 5, 0.06, 2.0)  # the paper's grain goes, the lines stay
    g = (np.arange(N * 2) + 0.5) / (2 * S)
    mx, my = np.meshgrid((g + 182) * kx + ox, (g + 340) * ky + oy)
    out = cv2.remap(im, mx.astype(np.float32), my.astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    soft = cv2.GaussianBlur(out, (0, 0), 2 * S / kx * 0.55)
    return np.clip(out + (out - soft) * 0.9, 0, 1)


def box(x0, x1, y0, y1, soft=5.0):
    g = (np.arange(N * 2) + 0.5) / (2 * S)
    x, y = np.meshgrid(g + 182, g + 340)
    e = lambda a: np.clip(a / soft, 0, 1)
    return (e(x - x0) * e(x1 - x) * e(y - y0) * e(y1 - y)).astype(np.float32)


out, eyes, front = sys.argv[1:4]
K = 1 / 0.4333
A = lift(eyes, K, 578.5 - 432 * K, K, 485 - 508 * K)
A = np.where((np.arange(N * 2) < N)[None, :, None], A, A[:, ::-1])  # both eyes alike: the clean side, mirrored
B = lift(front, 1.0, -0.5, 1.0, -0.5)
wa = box(196, 668, 418, 556)
wn = box(398, 482, 556, 704)
wm = box(352, 512, 708, 776)
rgb = np.where(wa[..., None] > 0, A, B)
far = np.abs(rgb - SKIN).max(-1)
al = np.clip((far - 0.045) / 0.07, 0, 1) * np.maximum(wa, np.maximum(wn, wm))
hi = (rgb.min(-1) > 0.93).astype(np.float32)
ratio = np.minimum(rgb / SKIN, 1.08) ** 1.45  # the game lays grain and light over it: a little stronger than drawn
col = np.clip(ratio * LIT * np.where(hi > 0, 1.12, 1.0)[..., None], 0, 1)
pre = cv2.resize(col * al[..., None], (N, N), interpolation=cv2.INTER_AREA)
al = cv2.resize(al, (N, N), interpolation=cv2.INTER_AREA)
# colour runs on under the clear parts, so that no seam shows when it is seen small
c, w = pre.copy(), al.copy()
for s in (3, 9, 27, 80):
    c += cv2.GaussianBlur(pre, (0, 0), s) * 1e-3
    w += cv2.GaussianBlur(al, (0, 0), s) * 1e-3
c /= np.maximum(w, 1e-7)[..., None]
cv2.imwrite(out, (np.clip(np.dstack([c[..., ::-1], al]), 0, 1) * 255).astype(np.uint8))

# the same seen on the eye itself (face_form.eyes): everything outside the drawn opening, and the inner half of its black line
UP = [(148, 463), (185, 452), (240, 443), (290, 447), (340, 462), (385, 488), (427, 533)]
LOW = [(405, 547), (350, 558), (290, 563), (230, 553), (185, 526), (160, 496)]
from scipy.interpolate import splprep, splev
t, _ = splprep(np.array(UP, float).T, s=0)
a = np.stack(splev(np.linspace(0, 1, 60), t), 1)
t, _ = splprep(np.array([UP[-1]] + LOW + [UP[0]], float).T, s=0)
b = np.stack(splev(np.linspace(0, 1, 60), t), 1)
poly = (np.vstack([a, b]) - [578.5, 485]) * 0.4333 + [432 - 182, 508 - 340]
hole = np.zeros((N * 2, N * 2), np.uint8)
for m in (1, -1):
    q = poly * [1, 1] if m == 1 else [500, 0] + poly * [-1, 1]
    cv2.fillPoly(hole, [np.int32(q * 2 * S * 16)], 255, cv2.LINE_AA, 4)
inside = cv2.distanceTransform(hole, cv2.DIST_L2, 5) / (2 * S)
line = np.clip((0.36 - A.max(-1)) / 0.14, 0, 1) * np.clip((7.5 - inside) / 1.5, 0, 1)
open_ = hole / 255.0
g = (np.arange(N * 2) + 0.5) / (2 * S) + 182
gx, gy = np.meshgrid(g, g + 158)
iris = np.minimum(np.hypot(gx - 304.4, gy - 507), np.hypot(gx - 559.6, gy - 507)) < 31.5
line = np.where(iris & (gy > 497), 0, line)  # the dark ring of the iris is not a lid
al2 = np.maximum(1 - open_, line)
col2 = np.where((open_ > 0.5)[..., None], 0.035, np.clip(np.minimum(A / SKIN, 1.0) ** 1.45 * LIT, 0, 1))
im = np.dstack([col2[..., ::-1], al2]).astype(np.float32)
im = cv2.resize(im, (N, N), interpolation=cv2.INTER_AREA)[int(120 * S):int(230 * S)]
cv2.imwrite(out.replace("_face", "_lids"), (np.clip(im, 0, 1) * 255).astype(np.uint8))
