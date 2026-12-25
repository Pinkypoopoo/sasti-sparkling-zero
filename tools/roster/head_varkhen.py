# The TARGET tier's own head for Varkhen, called by build_varkhen.py when the json has a "head" entry ({"base": "a" | "b"}).
#   a  the VRoid face he has worn so far (CC0, art/heads/vroid_face.json), reshaped point by point
#   b  Blender Studio's animation head (CC0, Dan Ulrich, Human Base Meshes bundle 1.4.1, art/heads/cc0_head.json), reshaped the same way
# Both get the same eyes, brows, scar and hair. Lengths in centimetres in the head's own frame: x his left, y from the eye line, z forward.
# Faces, cards and hair leave as ordinary parts; tools/roster/vrm_converter_target.gd reads their material names.
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, "..", "..", "art", "heads")
EYE_Y = 1.6545   # where the eye line sits on his rig (m)
SIZE = 1.05      # the head against its source, round the neck
PIVOT = np.array([0.0, -11.0, 3.0])
Z_SHIFT = -5.9
TEX = 3072


def d(v):
	return ("d", v)


# (source x, y, z or None = the front surface there, target x, y, z or d(change of depth)); mirrored to the other side.
MARKS_B = [
	(0, 11.4, 4, 0, 11.0, 4), (0, 7.5, None, 0, 7.5, d(0)), (0, 4.5, None, 0, 4.5, d(-.1)), (0, 2, None, 0, 1.9, d(.15)), (0, .4, None, 0, .4, d(.2)),
	(0, -1.5, None, 0, -1.6, d(.2)), (0, -3.4, None, 0, -3.75, 16.6), (0, -4.6, None, 0, -4.4, 15.3), (0, -5.3, None, 0, -5.3, 15.0),
	(0, -6.3, None, 0, -6.2, 15.15), (0, -7.9, None, 0, -7.35, 14.95), (0, -9.0, None, 0, -8.3, 14.3), (0, -10.2, None, 0, -9.7, 14.75),
	(0, -11.6, 13, 0, -11.0, 13.8), (0, -11.7, 10, 0, -10.4, 9.4), (0, -13.5, 7.5, 0, -13.0, 6.6),
	(.9, .4, None, .65, .4, d(.1)), (.8, -1.5, None, .45, -1.6, d(.1)), (1.8, -3.7, 14.5, 1.1, -3.85, 14.5), (1.0, -4.2, None, .6, -4.2, d(-.2)), (.8, -3.4, None, .42, -3.7, d(-.15)),
	(2.6, -7.0, None, 2.2, -6.85, d(0)), (1.3, -6.3, None, 1.1, -6.3, d(-.4)), (1.3, -7.9, None, 1.1, -7.3, d(-.35)),
	(2.2, -10.3, None, 1.7, -9.9, d(.45)), (2.2, -11.4, 12.5, 1.65, -10.9, 13.3),
	(4.4, -9.9, 9.5, 3.5, -9.2, 9.8), (5.9, -6.6, 5.2, 5.7, -6.6, 4.4), (5.2, -8.6, 7.6, 4.7, -8.1, 7.2),
	(5, -4.6, None, 4.5, -4.5, d(-.55)), (3.6, -5.4, None, 3.2, -5.3, d(-.35)), (5.8, -1.8, None, 5.65, -1.6, d(.15)), (4.2, -1.9, None, 4.1, -1.8, d(.1)), (6.9, -2.6, 7.5, 6.45, -2.3, 8.0),
	(7.3, 2.5, 9, 6.75, 2.5, 9), (7.7, 3.5, 3, 7.25, 3.5, 3), (6.5, 8, 3, 6.1, 7.8, 3), (0, 3, -4.5, 0, 3, -4.2), (5, 3, -2.5, 4.8, 3, -2.3),
	(8.6, -1, 3.6, 7.75, -1, 3.3), (8.7, .6, 3.0, 7.9, .6, 2.6), (7.4, -4.4, 4.5, 6.75, -4.0, 4.3),
	(3.2, 2.0, None, 3.3, 1.55, d(.4)), (1.4, 1.7, None, 1.4, 1.05, d(.35)), (5.2, 1.9, None, 5.3, 1.75, d(.25)), (3.2, 4.0, None, 3.2, 4.0, d(-.05)),
	(2.02, -.15, 13.0, 1.6, -.38, 12.95), (4.62, .13, 12.8, 5.0, .42, 12.4),
	(2.6, .40, 13.65, 2.45, .20, 13.75), (3.3, .49, 13.8, 3.3, .45, 13.85), (4.0, .42, 13.55, 4.2, .62, 13.4),
	(2.6, -.35, 13.45, 2.45, -.60, 13.45), (3.3, -.43, 13.55, 3.3, -.56, 13.5), (4.0, -.30, 13.2, 4.2, -.20, 13.0),
	(3.3, -1.5, None, 3.3, -1.6, d(0)), (5.7, -12.5, 3, 5.0, -12.8, 3), (0, -12.5, -2.6, 0, -12.5, -2.4),
]
# The VRoid face, in its own frame (its forehead stands 5.7 cm further back than b's).
MARKS_A = [
	(0, 13.5, -0.5, 0, 11.6, -1.5), (0, 9, None, 0, 8, d(0)), (0, 6, None, 0, 5, d(0.2)), (0, 2.3, None, 0, 1.8, d(.75)), (0, .3, None, 0, .4, d(.45)),
	(0, -1.8, None, 0, -1.8, d(1.0)), (0, -3.0, None, 0, -3.8, 11.0), (0, -4.0, None, 0, -4.5, 9.9), (0, -4.7, None, 0, -5.4, 9.55),
	(0, -5.2, None, 0, -6.3, 9.5), (0, -5.75, None, 0, -7.1, 9.35), (0, -6.8, None, 0, -8.3, 8.7), (0, -8.2, None, 0, -9.7, 9.0), (0, -8.65, 6.6, 0, -10.9, 7.8),
	(0.9, -1.8, None, .6, -1.8, d(.75)), (.9, -3.0, None, .75, -3.8, d(.55)), (1.5, -3.2, None, 1.35, -3.9, d(.2)),
	(.85, -5.33, None, 2.0, -6.75, d(.1)), (1.2, -7.7, None, 1.7, -9.8, d(1.0)), (1.0, -8.5, 6.4, 1.7, -10.8, 7.5),
	(2.6, -7.4, None, 3.5, -9.2, d(.8)), (4.6, -6.2, 1.5, 4.7, -8.1, 2.0), (5.9, -4.6, -.5, 5.7, -6.3, -.9),
	(3.0, -4.5, None, 3.2, -5.4, d(-.35)), (4.8, -3.4, None, 4.4, -4.5, d(-.45)), (5.6, -1.8, None, 5.6, -1.5, d(.45)), (7.3, -2, 1.5, 6.45, -2.2, 1.5),
	(8.4, 1.5, 1.5, 6.9, 1.5, 1.5), (8.9, 6, 1.5, 7.3, 4.5, 1.5), (7.2, 10.5, 1.5, 6.2, 8.5, 1.5), (5.5, 6, None, 4.9, 5.0, d(0)),
	(2.5, -.4, None, 1.65, -.42, d(.35)), (6.3, .6, None, 5.05, .45, d(.1)),
	(3.6, 1.0, None, 2.5, .22, d(.4)), (4.8, 1.25, None, 3.5, .50, d(.35)), (5.8, 1.1, None, 4.4, .68, d(.2)),
	(3.2, -1.1, None, 2.5, -.7, d(.2)), (4.4, -1.25, None, 3.5, -.66, d(.1)), (5.6, -.8, None, 4.4, -.25, d(0)),
	(1.6, 2.0, None, 1.4, 1.15, d(1.05)), (4.4, 2.9, None, 3.5, 1.7, d(1.0)), (6.6, 2.5, None, 5.5, 2.0, d(.6)),
	(4.4, 5, None, 3.8, 4.2, d(.2)), (4.4, -2.2, None, 3.8, -1.8, d(.2)),
]


def rbf(src, dst, pts):
	"""Biharmonic warp (distance kernel and an affine part) that carries src onto dst."""
	n = len(src)
	k = np.linalg.norm(src[:, None] - src[None], axis=2)
	a = np.block([[k, np.ones((n, 1)), src], [np.ones((1, n)), np.zeros((1, 4))], [src.T, np.zeros((3, 4))]])
	x = np.linalg.solve(a + np.eye(n + 4) * 1e-9, np.vstack([dst - src, np.zeros((4, 3))]))
	return pts + np.linalg.norm(pts[:, None] - src[None], axis=2) @ x[:n] + x[n] + pts @ x[n + 1:]


def tree_of(v, f):
	return BVHTree.FromPolygons([Vector(p) for p in v], f)


def landmarks(marks, v, f):
	tree = tree_of(v, f)
	src, dst = [], []
	for sx, sy, sz, tx, ty, tz in marks:
		if sz is None:
			hit = tree.ray_cast(Vector((sx, sy, 100)), Vector((0, 0, -1)))[0]
			if hit is None:  # inside an eye hole: its rim
				hit = tree.find_nearest(Vector((sx, sy, 7.2)))[0]
				sx, sy = hit.x, hit.y
			sz = hit.z
		else:
			p = tree.find_nearest(Vector((sx, sy, sz)))[0]
			tx, ty = (tx + p.x - sx if sx else 0.0), ty + p.y - sy
			if not isinstance(tz, tuple):
				tz += p.z - sz
			sx, sy, sz = (p.x if sx else 0.0), p.y, p.z
		z = sz + tz[1] if isinstance(tz, tuple) else tz
		for k in ((1, -1) if sx else (1,)):
			src.append((k * sx, sy, sz))
			dst.append((k * tx, ty, z))
	return np.array(src), np.array(dst)


def smoothstep(a, b, x):
	t = np.clip((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


def load(base):
	data = json.load(open(os.path.join(ART, "vroid_face.json" if base == "a" else "cc0_head.json")))
	v = np.array(data["v"])
	f = data["f"]
	if base == "a":
		key, idx = {}, []
		for p in v:
			idx.append(key.setdefault(tuple(np.round(p, 5)), len(key)))
		f = [[idx[i] for i in q] for q in f]
		v = np.array(list(key)) * 100.0
		v[:, 1] -= 165.0
		f = [q[::-1] for q in f if max(abs(v[i][0]) for i in q) < 8.6 and len(set(q)) == len(q)]  # without its folded ears
		s, t = landmarks(MARKS_A, v, f)
		v = rbf(s, t, v)
		v[:, 2] += 5.7
	else:
		v = v * 100.0
		v[:, 1] -= 76.5
		s, t = landmarks(MARKS_B, v, f)
		v = rbf(s, t, v)
	return v, f


def drop_unused(v, f):
	used = sorted({i for q in f for i in q})
	new = {o: n for n, o in enumerate(used)}
	return v[used], [[new[i] for i in q] for q in f]


def subdivide(v, f, levels=1):
	"""Catmull-Clark through Blender's modifier."""
	me = bpy.data.meshes.new("sub")
	me.from_pydata([tuple(p) for p in v], [], f)
	ob = bpy.data.objects.new("sub", me)
	bpy.context.scene.collection.objects.link(ob)
	mod = ob.modifiers.new("s", "SUBSURF")
	mod.levels = mod.render_levels = levels
	mod.boundary_smooth = "ALL"
	ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
	m2 = ev.to_mesh()
	out_v = np.array([tuple(p.co) for p in m2.vertices])
	out_f = [list(p.vertices) for p in m2.polygons]
	ev.to_mesh_clear()
	bpy.data.objects.remove(ob)
	return out_v, out_f


def vertex_normals(v, f):
	n = np.zeros_like(v)
	for q in f:
		c = np.cross(v[q[1]] - v[q[0]], v[q[2]] - v[q[0]])
		if len(q) == 4:
			c = c + np.cross(v[q[2]] - v[q[0]], v[q[3]] - v[q[0]])
		for i in q:
			n[i] += c
	return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def neighbours(n, f):
	a, b = [], []
	for q in f:
		for i, j in zip(q, q[1:] + q[:1]):
			a += [i, j]
			b += [j, i]
	return np.array(a), np.array(b), np.maximum(np.bincount(a, minlength=n), 1)


class Head:
	def __init__(self, base):
		self.base = base
		v, f = load(base)
		self.full = tree_of(v, f)
		self.v0, self.f0 = v, f
		self.lids = {}
		for k in (1, -1):
			self.lids[k] = self._aperture(k)

	def front(self, x, y):
		return self.full.ray_cast(Vector((x, y, 100.0)), Vector((0, 0, -1)))[0]

	def _aperture(self, k):
		"""The eye opening seen from the front: per column (x, lower y, upper y, z of the lower and the upper lid edge)."""
		rows = []
		for x in np.arange(1.3, 5.6, 0.1):
			ys = np.arange(-1.6, 1.6, 0.02)
			zs = []
			for y in ys:
				hit = self.front(k * x, y)
				zs.append(hit.z if hit is not None else -99.0)
			zs = np.array(zs)
			near = np.interp(ys, [ys[0], ys[-1]], [zs[0], zs[-1]])
			hole = zs < near - 1.6
			if hole.sum() < 4:
				continue
			i = np.where(hole)[0]
			lo, hi = i[0], i[-1]
			rows.append((x, ys[lo], ys[hi], zs[max(lo - 1, 0)], zs[min(hi + 1, len(zs) - 1)]))
		r = np.array(rows)
		for c in range(1, 5):  # the steps of the rays
			r[1:-1, c] = (r[:-2, c] + r[1:-1, c] * 2 + r[2:, c]) / 4.0
		return r

	def surf(self, x, y, lift=0.0):
		"""A point on the face, over the eye opening bridged between the lids."""
		r = self.lids[1 if x > 0 else -1]
		ax = abs(x)
		if r[0, 0] - 0.05 < ax < r[-1, 0] + 0.05:
			lo, hi = np.interp(ax, r[:, 0], r[:, 1]), np.interp(ax, r[:, 0], r[:, 2])
			if lo - 0.06 < y < hi + 0.06:
				t = np.clip((y - lo) / max(hi - lo, 1e-6), 0.0, 1.0)
				return np.array([x, y, np.interp(ax, r[:, 0], r[:, 3]) * (1 - t) + np.interp(ax, r[:, 0], r[:, 4]) * t + lift])
		hit = self.front(x, y)
		return np.array([x, y, (hit.z if hit is not None else 12.0) + lift])


def rig(v):
	"""Head frame (cm) -> his rig (m)."""
	p = (np.asarray(v, float) - PIVOT) * SIZE + PIVOT
	return np.stack([p[..., 0] * 0.01, p[..., 1] * 0.01 + EYE_Y, (p[..., 2] + Z_SHIFT) * 0.01], axis=-1)


# ---- the skin's picture ---------------------------------------------------------------------------------------------
def hexc(h):
	h = h.lstrip("#")
	return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float) / 255.0


UV_AXIS_Z = 8.0


def skin_uv(v, f):
	"""Per corner: the face round a standing axis on the left three quarters of the tile, everything else beside it."""
	uv = []
	for q in f:
		c = v[q].mean(axis=0)
		az = math.degrees(math.atan2(c[0], c[2] - UV_AXIS_Z))
		if abs(az) < 104.0 and -12.0 < c[1] < 9.0 and np.hypot(c[0], c[2] - UV_AXIS_Z) > 2.2:
			uv.append([((math.degrees(math.atan2(v[i][0], v[i][2] - UV_AXIS_Z)) + 112.0) / 224.0 * 0.78, (v[i][1] + 13.0) / 23.0) for i in q])
		else:
			# ears and temples from the side, the back of the head and the neck from the front or behind: small
			across = np.cross(v[q[1]] - v[q[0]], v[q[2]] - v[q[0]])
			if abs(c[0]) > 6.6 and -5.6 < c[1] < 1.6 and 0.0 < c[2] < 6.6:  # the ear, away from the head behind it
				uv.append([((0.79 if across[0] * c[0] > 0 else 0.89) + (v[i][2] + 0.5) / 8.0 * 0.09, 0.82 + (v[i][1] + 6.0) / 8.0 * 0.17) for i in q])
			elif abs(across[0]) > 0.75 * abs(across[2]):
				uv.append([((0.79 if across[0] > 0 else 0.845) + (v[i][2] + 6.0) / 18.0 * 0.05, (v[i][1] + 20.0) / 34.0 * 0.80) for i in q])
			else:
				uv.append([((0.90 if across[2] > 0 else 0.95) + (v[i][0] + 10.0) / 20.0 * 0.048, (v[i][1] + 20.0) / 34.0 * 0.80) for i in q])
	return uv


def raster(v, f, uv):
	"""Position on the head of every texel (NaN where nothing is)."""
	pos = np.full((TEX, TEX, 3), np.nan, np.float32)
	for q, u in zip(f, uv):
		for tri in ((0, 1, 2), (0, 2, 3)) if len(q) == 4 else ((0, 1, 2),):
			a, b, c = (np.array(u[i]) * TEX for i in tri)
			pa, pb, pc = (v[q[i]] for i in tri)
			lo = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 2, 0)
			hi = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 2, TEX - 1)
			den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
			if abs(den) < 1e-9 or (hi < lo).any():
				continue
			xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
			w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
			w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
			w2 = 1.0 - w0 - w1
			inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
			edge = 2.5 / max(np.ptp([a[0], b[0], c[0]]), np.ptp([a[1], b[1], c[1]]), 1.0)
			near = (w0 > -edge) & (w1 > -edge) & (w2 > -edge)
			block = pos[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1]
			put = inside | (near & np.isnan(block[..., 0]))
			block[put] = (w0[..., None] * pa + w1[..., None] * pb + w2[..., None] * pc)[put]
	return pos


def line_mask(pos, pts, width, taper=True):
	"""1 along a polyline in space; width(t) in cm (full width), t 0..1 along it."""
	pts = np.array(pts, float)
	seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
	at = np.concatenate([[0.0], np.cumsum(seg)]) / max(seg.sum(), 1e-9)
	lo, hi = pts.min(axis=0) - 0.6, pts.max(axis=0) + 0.6
	box = ((pos >= lo) & (pos <= hi)).all(axis=-1)
	p = pos[box]
	best = np.full(len(p), 1e9)
	t_best = np.zeros(len(p))
	for i in range(len(pts) - 1):
		ab = pts[i + 1] - pts[i]
		t = np.clip(((p - pts[i]) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
		dist = np.linalg.norm(p - (pts[i] + t[:, None] * ab), axis=1)
		hit = dist < best
		best[hit] = dist[hit]
		t_best[hit] = at[i] + t[hit] * (at[i + 1] - at[i])
	w = np.array([width(t) for t in np.linspace(0, 1, 65)]) if callable(width) else np.full(65, float(width))
	if taper:
		w = w * np.sin(np.pi * np.linspace(0.02, 0.98, 65)) ** 0.6
	half = np.interp(t_best, np.linspace(0, 1, 65), w) * 0.5
	out = np.zeros(pos.shape[:2])
	out[box] = np.clip((half - best) / 0.012 + 0.5, 0.0, 1.0)
	return out


def smooth_curve(ctl, n=24):
	"""Catmull-Rom through the points."""
	c = [np.array(p, float) for p in ctl]
	out = []
	for i in range(n + 1):
		x = i / n * (len(c) - 1)
		k = min(int(x), len(c) - 2)
		t = x - k
		p0, p1, p2, p3 = (c[max(0, min(len(c) - 1, k + o))] for o in (-1, 0, 1, 2))
		out.append(0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
	return out


# The old cut: from the forehead through his right brow, past the outer corner of the eye, down over the cheekbone.
SCAR = [(-2.55, 4.0), (-3.25, 2.6), (-4.0, 1.35)], [(-4.75, -.75), (-4.55, -1.9), (-3.9, -3.3), (-3.55, -4.15)]
SCAR_SIDE = -1


def hair_edge(x, y, z):
	"""How far (cm) a point of the scalp lies inside the hair: > 0 = hair. The line runs in uneven points."""
	ax = np.abs(x)
	line = np.interp(ax, [0.0, 1.2, 2.6, 4.2, 5.4, 6.1, 6.6], [6.0, 6.5, 6.9, 6.1, 4.6, 2.6, 0.2])
	h = y - line
	side = np.where(z < 9.2, np.minimum(6.4 - z + np.clip(y, -9, 6) * 0.35, 3.0), -9.0)  # before the ear, a short sideburn
	nape = np.where(z < 2.2, y + 7.0, -9.0)
	behind = np.where((z < 5.6) & (y > -2.4), 1.0, -9.0)
	inside = np.maximum(np.maximum(h, np.minimum(side, y + 2.2)), np.maximum(np.minimum(nape, 2.4 - z), np.minimum(behind, 5.6 - z)))
	inside = np.where((ax > 6.0) & (y > -5.6) & (y < 1.4) & (z > 0.9) & (z < 5.6), -9.0, inside)  # the ear
	teeth = 0.55 * np.abs(((ax * 0.9 + y * 0.35 + z * 0.55) * 1.05 + 0.23 * np.sin(ax * 3.1 + z)) % 1.0 - 0.5) * 2.0
	return inside - teeth


def paint_skin(head, v, f, uv, pal):
	pos = raster(v, f, uv)
	skin, shade, ink, hair = hexc(pal["skin"]), hexc(pal["skin_shade"]), hexc(pal["skin_ink"]), hexc(pal["hair"])
	img = np.empty((TEX, TEX, 3))
	img[:] = skin
	known = ~np.isnan(pos[..., 0])
	p = np.where(known[..., None], pos, 0.0)
	x, y, z = p[..., 0], p[..., 1], p[..., 2]

	def lay(mask, colour):
		m = (mask * known)[..., None]
		img[:] = img * (1.0 - m) + np.asarray(colour) * m

	def on(points):
		return [head.surf(a, b) for a, b in points]
	for k in (1, -1):
		r = head.lids[k]
		up = [(k * r[i, 0], r[i, 2]) for i in range(0, len(r), 2)]
		lo = [(k * r[i, 0], r[i, 1]) for i in range(0, len(r), 2)]
		# the hollow between brow and lid is a tone darker: it frames the eye
		ax = x * k
		top = np.interp(ax, r[:, 0], r[:, 2])
		brow = np.interp(ax, [1.2, 3.2, 5.8], [1.0, 1.85, 2.4])
		hollow = np.clip(np.minimum(np.minimum(brow - y, y - top + 0.4), np.minimum((ax - 1.3) * 0.8, (5.75 - ax) * 0.42 - np.maximum(top + 0.55 - y, 0.0) * 0.3)) / 0.03, 0, 1) * (z > 9)
		lay(hollow, shade)
		crease = [(a + k * 0.02, b + 0.22 + 0.10 * math.sin(math.pi * i / max(len(up) - 1, 1))) for i, (a, b) in enumerate(up)]
		lay(line_mask(pos, on(smooth_curve(crease[1:], 20)), 0.05), ink)
		lay(line_mask(pos, on(lo[len(lo) // 3:]), lambda t: 0.05 + 0.05 * t), ink)
		bag = [(k * 1.75, -.85), (k * 2.5, -1.35), (k * 3.5, -1.45), (k * 4.3, -1.15)]
		lay(line_mask(pos, on(smooth_curve(bag, 16)), 0.045) * 0.75, ink)
		lay(line_mask(pos, on(smooth_curve([(k * .42, 1.05), (k * .55, 1.7), (k * .42, 2.3)], 10)), 0.07), ink)  # the frown
		lay(line_mask(pos, on(smooth_curve([(k * 1.25, -4.0), (k * 1.12, -3.55), (k * .95, -3.35)], 8)), 0.05), ink)  # the wing of the nose
		lay(line_mask(pos, on(smooth_curve([(k * 2.35, -6.65), (k * 2.5, -7.0), (k * 2.45, -7.35)], 8)), 0.06), ink)  # the corner of the mouth
	if head.base == "a":  # this face has no nostrils of its own
		for k in (1, -1):
			lay(line_mask(pos, on([(k * .25, -4.28), (k * .6, -4.2)]), 0.10), ink)
	lay(line_mask(pos, on(smooth_curve([(-1.0, -8.15), (0, -8.3), (1.0, -8.15)], 10)), 0.07), ink)  # under the lower lip
	lip = np.clip((np.minimum(y + 7.5, -6.95 - y) * np.clip(1.5 - np.abs(x), 0, 1)) / 0.05, 0, 1) * (z > 13)
	lay(lip * 0.5, shade)
	# the cut: a pale raised edge on both sides, a thin dark line on the side the light does not reach
	for part in SCAR:
		c = on(smooth_curve(part, 28))
		lay(line_mask(pos, c, lambda t: 0.36), np.minimum(skin * 1.16 + 0.05, 1.0))
		lay(line_mask(pos, c, lambda t: 0.18), shade * 0.9)
		lay(line_mask(pos, [q + np.array([-0.05, 0.0, 0.0]) for q in c], lambda t: 0.085), ink)
	lay(np.clip(hair_edge(x, y, z) / 0.03 + 0.5, 0, 1), hair)
	im = bpy.data.images.new("VarkhenFaceSkin", TEX, TEX, alpha=False)
	flat = np.ones((TEX, TEX, 4), np.float32)
	flat[..., :3] = img
	im.pixels.foreach_set(flat.ravel())  # row 0 = the bottom, as v runs in Blender
	im.filepath_raw = os.path.join(bpy.app.tempdir, "varkhen_face.png")
	im.file_format = "PNG"
	im.save()
	im.pack()
	return im


def sink_scar(head, v, n):
	"""The cut lies a little in the skin."""
	for part in SCAR:
		c = np.array([head.surf(a, b) for a, b in smooth_curve(part, 28)])
		dist = np.min(np.linalg.norm(v[:, None] - c[None], axis=2), axis=1)
		v -= n * (0.10 * np.exp(-(dist / 0.13) ** 2) - 0.05 * np.exp(-((dist - 0.28) / 0.10) ** 2))[:, None]
	return v


def bone_weights(v):
	s = v[:, 1] + 11.0 + (v[:, 2] - 5.0) * 0.35
	w = smoothstep(-2.5, 1.5, s)
	return [{"Head": 1.0} if a > 0.995 else ({"Neck": 1.0} if a < 0.005 else {"Head": float(a), "Neck": float(1.0 - a)}) for a in w]


def build(cfg, pal, tools):
	"""tools: part(name, material, verts, faces, weights, smooth), mat(name, hex), G(p)."""
	part, mat, G = tools
	head = Head(cfg.get("base", "b"))
	v, f = head.v0, head.f0
	if head.base == "b":
		def keep(q):
			c = v[q].mean(axis=0)
			if c[1] < -16.5:
				return False
			if 2.0 < c[2] < 13.6 and abs(c[0]) < 5.4 and -9.0 < c[1] < 1.8:  # the inside of the sockets and of the mouth
				hit = head.front(c[0], c[1])
				inner = 1.0 < abs(c[0]) and c[1] > -1.6
				return hit is None or hit.z - c[2] < 0.9 and not (inner and c[2] < 11.3)
			return True
		f = [q for q in f if keep(q)]
	v, f = drop_unused(v, f)
	v, f = subdivide(v, f, 1 if head.base == "b" else 2)
	if head.base == "a":  # the VRoid face is a mask: skull, ears and neck come from the other head
		v2, f2 = load("b")
		f2 = [q for q in f2 if v2[q][:, 1].mean() > -16.5 and (v2[q][:, 2].mean() < np.interp(v2[q][:, 1].mean(), [-10.0, -4.0, 4.0, 9.0], [7.5, 5.4, 4.4, 5.0]))]
		v2, f2 = subdivide(*drop_unused(v2, f2))
		v, f = np.vstack([v, v2]), f + [[i + len(v) for i in q] for q in f2]
	n = vertex_normals(v, f)
	if head.base == "a":  # its skull is a little wider than the hair was laid on
		under = np.clip(hair_edge(v[:, 0], v[:, 1], v[:, 2]) / 1.5, 0.0, 1.0)[:, None] * 0.07
		v = v + (MID - v) * under
	uv = skin_uv(v, f)
	im = paint_skin(head, v, f, uv, pal)
	v = sink_scar(head, v, n)
	n = vertex_normals(v, f)
	m = mat("Varkhen_Face_SKIN", "#FFFFFF")
	tree = m.node_tree
	node = tree.nodes.new("ShaderNodeTexImage")
	node.image = im
	tree.links.new(node.outputs["Color"], tree.nodes.get("Principled BSDF").inputs["Base Color"])
	ob = part("FaceSkin", m, [Vector(p) for p in rig(v)], f, bone_weights(v), True)
	layer = ob.data.uv_layers.new(name="UVMap")
	layer.data.foreach_set("uv", [c for q in uv for p in q for c in p])
	# Clean shapes: the normals of a softened head, the modelled ones where the drawing needs them (nose, lids, lips).
	a, b, cnt = neighbours(len(v), f)
	soft = v.copy()
	for _ in range(int(cfg.get("soften", 26))):
		acc = np.zeros_like(soft)
		np.add.at(acc, a, soft[b])
		soft = soft * 0.4 + acc / cnt[:, None] * 0.6
	ns = vertex_normals(soft, f)
	sharp = np.exp(-((v[:, 0] / 1.5) ** 2 + ((v[:, 1] + 2.4) / 2.4) ** 2)) * (v[:, 2] > 12.5)
	k = np.clip(0.25 + sharp * 0.75, 0, 1)[:, None]
	nn = ns * (1 - k) + n * k
	nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
	ob.data.set_sharp_from_angle(angle=math.pi)
	ob.data.normals_split_custom_set_from_vertices([G(p) for p in nn])
	cards(head, tools)
	if "info" in cfg:  # what the converter has to know: the lids, the middle of the left eye, the mouth
		r = head.lids[1]
		lids = np.stack([r[:, 0], r[:, 1], r[:, 3]], axis=1), np.stack([r[:, 0], r[:, 2], r[:, 4]], axis=1)
		lo, up = rig(lids[0]), rig(lids[1])
		info = {"lids": [[round(float(a[0]), 5), round(float(a[1]), 5), round(float(b[1]), 5)] for a, b in zip(lo, up)],
			"eye": [round(float(c), 5) for c in rig(head.surf(3.3, 0.0))], "mouth": [round(float(c), 5) for c in rig(head.surf(0.001, -6.8))]}
		json.dump(info, open(os.path.join(HERE, "..", "..", cfg["info"].replace("res://", "")), "w"))
	return head


def card(name, material, tools, verts, faces, uvs):
	part, _mat, _G = tools
	ob = part(name, material, [Vector(p) for p in rig(np.array(verts))], faces, {"Head": 1.0}, True)
	layer = ob.data.uv_layers.new(name="UVMap")
	layer.data.foreach_set("uv", [c for q in faces for i in q for c in (uvs[i][0], 1.0 - uvs[i][1])])  # glTF turns v round
	return ob


def grid_faces(rows, cols, base, flip):
	out = []
	for r in range(rows - 1):
		for c in range(cols - 1):
			q = (base + r * cols + c, base + r * cols + c + 1, base + (r + 1) * cols + c + 1, base + (r + 1) * cols + c)
			out.append(tuple(reversed(q)) if flip else q)
	return out


def cards(head, tools):
	"""Eyes, lashes, brows and mouth: unlit drawing on the face surface (vrm_converter_target.gd gives them their feature numbers)."""
	mat = tools[1]
	white, lash, brow, mouth = (mat("Varkhen_%s" % s, "#FFFFFF") for s in ("EyeWhite", "EyeLash", "FaceBrow", "FaceMouth"))
	for k, side in ((1, "L"), (-1, "R")):
		r = head.lids[k]
		cx, cy = 3.3, 0.03
		# the ball: behind the lids, a slice of a wide sphere
		vs, us = [], []
		rows, cols = 11, 15
		for i in range(rows):
			for j in range(cols):
				x = r[0, 0] - 0.2 + (r[-1, 0] - r[0, 0] + 0.6) * j / (cols - 1)
				y = -1.05 + 2.2 * i / (rows - 1)
				lid = np.interp(x, r[:, 0], (r[:, 3] + r[:, 4]) * 0.5)
				depth = 0.24 + 0.16 * ((x - cx) / 1.8) ** 2
				vs.append((k * x, y, lid - depth - 1.2 * max(x - r[-1, 0], 0.0)))
				us.append((0.5 + (x - cx) * 0.01 / 0.1, 0.5 + (y - cy) * 0.01 / 0.1))
		card("EyeBall_" + side, white, tools, vs, grid_faces(rows, cols, 0, k < 0), us)
		# the upper lash: one thick stroke that swells outward and runs out in a point past the corner
		vs, us = [], []
		xs = np.concatenate([np.linspace(r[0, 0] - 0.10, r[-1, 0], 18), [r[-1, 0] + 0.16, r[-1, 0] + 0.36]])
		for i, x in enumerate(xs):
			t = i / (len(xs) - 1)
			inside = np.clip(x, r[0, 0], r[-1, 0])
			y = np.interp(inside, r[:, 0], r[:, 2]) + (x - inside) * 0.62
			low = np.interp(inside, r[:, 0], r[:, 1])
			thick = (0.10 + 0.20 * smoothstep(0.1, 0.75, t)) * min(1.0, (1.0 - t) / 0.16)
			for part_y in (-0.10 * min(1.0, (1.0 - t) / 0.16), thick * 0.5, thick):
				p = head.surf(k * x, y + part_y, 0.10)
				vs.append(p)
				us.append((t, max((y - low) * 0.01 * SIZE, 0.0)))
		card("EyeLash_" + side, lash, tools, vs, [q for q in grid_faces(len(xs), 3, 0, k > 0)], us)
		# the brow: a wedge, low and heavy at the nose; his right one has the gap the cut left
		ctl = smooth_curve([(1.05, .92), (2.2, 1.52), (3.7, 2.18), (5.0, 2.52), (6.0, 2.32)], 30)
		gap = (0.535, 0.60) if k == SCAR_SIDE else (2.0, 2.0)
		vs, us, fs = [], [], []
		for i, (x, y) in enumerate((c[0], c[1]) for c in ctl):
			t = i / 30.0
			half = np.interp(t, [0.0, 0.06, 0.35, 0.7, 1.0], [0.10, 0.31, 0.36, 0.24, 0.02])
			if gap[0] < 1.0:
				half *= np.clip(min(abs(t - gap[0]), abs(t - gap[1])) / 0.03, 0.0, 1.0) if not gap[0] < t < gap[1] else 0.0
			for o in (-1.0, 0.0, 1.0):
				p = head.surf(k * (x - o * half * 0.35), y + o * half, 0.07 if o else 0.14)
				vs.append(p)
				us.append((t, 0.0))
			if i and not (gap[0] < t < gap[1] + 0.034):
				b = (i - 1) * 3
				for c in range(2):
					q = (b + c, b + c + 1, b + c + 4, b + c + 3)
					fs.append(q if k > 0 else tuple(reversed(q)))
		card("Brow_" + side, brow, tools, vs, [tuple(reversed(q)) for q in fs], us)
	vs, us = [], []
	rows, cols = 9, 17
	for i in range(rows):
		for j in range(cols):
			x = -2.7 + 5.4 * j / (cols - 1)
			y = -8.6 + 3.0 * i / (rows - 1)
			z = max(head.surf(x + dx, y + dy)[2] for dx in (-0.15, 0, 0.15) for dy in (-0.25, 0, 0.25))
			vs.append((x, y, z + 0.06))
			us.append((0.5 + x * 0.01 / 0.1, 0.5 + (y + 6.80) * 0.01 / 0.1))
	card("Mouth", mouth, tools, vs, grid_faces(rows, cols, 0, False), us)


# ---- hair -------------------------------------------------------------------------------------------------------------
# Few big clumps in layers, each growing out of the scalp and lying on the one under it: swept back from the brow over the crown to a tie at the
# back of the head, short at the sides, a tail behind the tie, two locks that have come loose at the front.
MID = np.array([0.0, 3.0, 4.5])
TIE = np.array([0.0, 4.6, -5.6])
# bone chains of the hair: name -> joints (head frame, cm); the last point only gives the last bone its length
CHAINS = {
	"HairTail": [(0, 4.6, -5.4), (0, 4.4, -9.5), (0, 1.0, -13.0), (0, -4.0, -15.0), (0, -9.0, -16.0)],
	"HairTopL": [(3.4, 11.0, 4.5), (3.9, 13.0, 0.0), (4.0, 13.6, -5.0)],
	"HairTopC": [(0.0, 12.4, 5.0), (0.0, 14.6, 0.0), (0.0, 15.0, -5.5)],
	"HairTopR": [(-3.4, 11.0, 4.5), (-3.9, 13.0, 0.0), (-4.0, 13.6, -5.0)],
	"HairLockL": [(1.6, 7.3, 14.4), (2.7, 5.2, 15.7), (3.3, 2.0, 15.6)],
	"HairLockR": [(-0.5, 7.4, 14.0), (-1.1, 5.2, 16.0), (-1.0, 2.6, 15.8)],
}


def direction(az, el):
	a, e = math.radians(az), math.radians(el)
	return np.array([math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)])


def slerp(a, b, t):
	w = math.acos(max(-1.0, min(1.0, float(a @ b))))
	return a if w < 1e-5 else (math.sin((1 - t) * w) * a + math.sin(t * w) * b) / math.sin(w)


def on_scalp(tree, way):
	hit = tree.ray_cast(Vector(MID + way * 40.0), Vector(-way))[0]
	return np.array(hit) if hit is not None else MID + way * 8.0


class Hair:
	def __init__(self):
		self.v, self.f, self.w = [], [], []

	def clump(self, pts, width, thick, chain=None, samples=12, roll=0.0, up_from=None, root=0.62, blunt=0.8):
		"""A bent blade along pts: lens section with a ridge off its middle, so it always shows a lit and a dark plane; one clean tip."""
		c = [np.array(p, float) for p in smooth_curve(pts, samples)]
		b0 = len(self.v)
		ring = ((-1.0, 0.0), (-0.45, 0.62), (0.18, 1.0), (0.62, 0.55), (1.0, 0.0), (0.45, -0.42), (-0.45, -0.42))
		m = len(ring)
		middle = MID if up_from is None else np.array(up_from, float)
		for i in range(samples):
			t = i / samples
			along = c[min(i + 1, samples)] - c[max(i - 1, 0)]
			along /= max(np.linalg.norm(along), 1e-9)
			out = c[i] - middle
			side = np.cross(along, out)
			side /= max(np.linalg.norm(side), 1e-9)
			up = np.cross(side, along)
			r = math.radians(roll * t)
			side, up = side * math.cos(r) + up * math.sin(r), up * math.cos(r) - side * math.sin(r)
			w = width * (root + (1.0 - root) * min(1.0, t / 0.3)) * (1.0 - max(0.0, t - 0.32) / 0.68) ** blunt
			h = thick * (1.0 - t) ** 0.6 * (0.7 + 0.3 * min(1.0, t / 0.25))
			for a, b in ring:
				self.v.append(c[i] + side * (w * a) + up * (h * b))
				self.w.append(self._bones(chain, t))
		self.v.append(c[-1])
		self.w.append(self._bones(chain, 1.0))
		tip = len(self.v) - 1
		for i in range(samples - 1):
			for j in range(m):
				a, b = b0 + i * m + j, b0 + i * m + (j + 1) % m
				self.f.append((a, a + m, b + m, b))
		for j in range(m):
			a, b = b0 + (samples - 1) * m + j, b0 + (samples - 1) * m + (j + 1) % m
			self.f.append((a, tip, b))

	@staticmethod
	def _bones(chain, t):
		"""chain: (name, bones in it, t where the first one takes over)."""
		if chain is None:
			return {"Head": 1.0}
		name, count, start = chain
		x = (t - start) / max(1.0 - start, 1e-6) * count
		if x <= 0.0:
			return {"Head": 1.0}
		i = min(int(x), count - 1)
		f = min(x - i, 1.0)
		here = {"%s_%d" % (name, i): 1.0}
		if f < 0.5:  # share with the one before
			before = "Head" if i == 0 else "%s_%d" % (name, i - 1)
			return {before: 0.5 - f, "%s_%d" % (name, i): 0.5 + f}
		return here

	def sweep(self, tree, a, b, offs, width, thick, chain=None, reach=1.0, **kw):
		"""From one place on the scalp to another (azimuth 0 = front, 90 = his left; elevation), lifted off it by offs."""
		d0, d1 = direction(*a), direction(*b)
		pts = []
		for i, off in enumerate(offs):
			way = slerp(d0, d1, reach * i / (len(offs) - 1))
			pts.append(on_scalp(tree, way) + way * off)
		self.clump(pts, width, thick, chain, **kw)


def hair(head, pal, tools, _cfg):
	part, mat, _G = tools
	v, f = load("b")
	tree = tree_of(v, f)
	h = Hair()
	# under layer: broad and flat, closes the scalp from the hairline to the tie
	for az, el, w in ((0, 19, 2.6), (22, 20, 2.6), (-22, 20, 2.6), (42, 17, 2.4), (-42, 17, 2.4)):
		h.sweep(tree, (az, el), (az + (180 - abs(az) * 0.55) * 0.0, 86 - abs(az) * 0.25), (-0.2, 0.9, 1.1, 1.0), w, 0.9, root=0.75, blunt=0.55)
	for az in (0, 40, -40, 80, -80, 120, -120, 160, -160):
		h.sweep(tree, (az, 62), (180, 12), (0.0, 0.8, 0.9, 0.9), 2.5, 0.8, reach=0.95, root=0.8, blunt=0.5)
	for k in (1, -1):  # the sides, combed back over the ear to the tie
		for az, el, el1, w, off in ((50, 6, 22, 1.7, 0.5), (60, -6, 12, 1.6, 0.45), (72, -18, 2, 1.4, 0.4), (96, 2, 6, 1.7, 0.5), (112, -14, 0, 1.6, 0.4), (128, -34, -6, 1.5, 0.35)):
			h.sweep(tree, (k * az, el), (k * 178, el1), (-0.1, off, off + 0.15, 0.7), w, 0.55, reach=0.86, root=0.7, blunt=0.6)
		h.sweep(tree, (k * 63, -10), (k * 70, -38), (-0.1, 0.25, 0.25, 0.2), 1.0, 0.3, root=0.9, samples=8)  # the sideburn
		h.sweep(tree, (k * 150, -30), (k * 160, -58), (0.0, 0.3, 0.4, 0.7), 1.5, 0.4, root=0.9, samples=8)  # the nape
	h.sweep(tree, (180, -30), (180, -60), (0.0, 0.3, 0.4, 0.8), 1.6, 0.4, root=0.9, samples=8)
	# upper layer: the big swept clumps, rising off the brow and breaking away behind the crown
	for az, el, az1, el1, offs, w, th, name in (
		(-3, 21, -4, 118, (-0.3, 2.0, 3.4, 5.0, 8.2), 2.4, 1.5, "HairTopC"),
		(17, 21, 22, 122, (-0.3, 1.5, 2.6, 4.0, 6.8), 2.3, 1.4, "HairTopL"),
		(-24, 21, -30, 116, (-0.3, 1.8, 3.1, 4.7, 7.6), 2.4, 1.4, "HairTopR"),
		(35, 20, 60, 118, (-0.3, 1.4, 2.4, 3.8, 6.2), 2.1, 1.2, "HairTopL"),
		(-41, 18, -66, 114, (-0.3, 1.3, 2.3, 3.5, 5.6), 2.0, 1.2, "HairTopR"),
		(49, 10, 96, 78, (-0.2, 1.0, 1.7, 2.8, 4.8), 1.7, 0.9, "HairTopL"),
		(-54, 8, -100, 80, (-0.2, 1.0, 1.7, 3.0, 5.2), 1.7, 0.9, "HairTopR")):
		d0 = direction(az, el)
		over = direction(az1, 180 - el1) if el1 > 90 else direction(az1, el1)
		if el1 > 90:  # past the top: down the back
			over = np.array([math.sin(math.radians(az1)) * 0.55, math.sin(math.radians(el1)), math.cos(math.radians(el1))])
			over /= np.linalg.norm(over)
		pts = []
		for i, off in enumerate(offs):
			way = slerp(d0, over, i / (len(offs) - 1))
			pts.append(on_scalp(tree, way) + way * off)
		h.clump(pts, w, th, (name, 2, 0.35), samples=14, roll=14 if az > 0 else -14, root=0.7, blunt=0.95)
	# smaller points that break away between the big ones
	for az, el, reach, w, off, name in ((8, 40, 0.42, 1.1, 5.4, "HairTopC"), (-14, 48, 0.44, 1.2, 6.0, "HairTopC"), (32, 46, 0.42, 1.1, 4.9, "HairTopL"), (-40, 44, 0.42, 1.1, 5.2, "HairTopR"), (66, 34, 0.40, 1.0, 4.0, "HairTopL"), (-72, 32, 0.40, 1.0, 4.2, "HairTopR")):
		h.sweep(tree, (az, el), (180 + az * 0.2, 25), (0.6, 2.4, 3.6, off), w, 0.8, (name, 2, 0.3), reach=reach, root=0.9, blunt=0.9, samples=9)
	for az, el, reach, w, off, name in ((14, 74, 0.72, 2.2, 4.2, "HairTopC"), (-34, 70, 0.66, 2.1, 3.8, "HairTopR"), (58, 66, 0.62, 2.0, 3.4, "HairTopL"), (-92, 56, 0.55, 1.8, 2.9, "HairTopR"), (104, 52, 0.55, 1.8, 2.8, "HairTopL")):
		h.sweep(tree, (az, el), (180 + az * 0.12, 20), (0.2, 1.6, 2.6, off), w, 1.2, (name, 2, 0.4), reach=reach, roll=-12 if az > 0 else 12, root=0.75)
	# the tail behind the tie: a sheaf that opens
	for x, y, z, w, ln in ((0.0, 0.6, 0.0, 2.0, 1.0), (1.3, 0.2, 0.3, 1.7, 0.86), (-1.4, 0.1, 0.2, 1.7, 0.92), (0.6, -0.9, 0.6, 1.6, 0.74), (-0.7, 1.2, -0.3, 1.5, 0.66), (2.1, 0.9, 0.2, 1.2, 0.58), (-2.2, 0.8, 0.0, 1.2, 0.62)):
		pts = [TIE + np.array([x * 0.25, y * 0.4, 0.9])]
		for t, (_cx, cy, cz) in ((0.3, CHAINS["HairTail"][1]), (0.55, CHAINS["HairTail"][2]), (0.8, CHAINS["HairTail"][3]), (1.0, CHAINS["HairTail"][4])):
			p = TIE + (np.array([0.0, cy, cz]) - TIE) * ln
			pts.append(p + np.array([x * (0.5 + 1.3 * t), y * (0.8 + 0.9 * t), z]))
		h.clump(pts, w, w * 0.62, ("HairTail", 4, 0.05), samples=14, up_from=(0.0, -6.0, -5.0), root=0.55, roll=x * 12)
	# two locks come loose over the brow, thick at the root
	h.clump([(1.0, 7.0, 13.2), (1.9, 7.4, 14.8), (2.7, 5.2, 15.7), (3.3, 2.0, 15.6)], 0.85, 0.5, ("HairLockL", 2, 0.15), samples=12, up_from=(1.0, 2.0, 6.0), root=0.9, blunt=0.7)
	h.clump([(-0.2, 7.1, 13.3), (-0.7, 7.7, 15.0), (-1.1, 5.4, 16.0), (-1.0, 3.2, 15.7)], 0.6, 0.4, ("HairLockR", 2, 0.15), samples=12, up_from=(-0.6, 2.0, 6.0), root=0.9, blunt=0.7)
	part("HairClumps", mat("Varkhen_Clumps_HAIR", pal["hair"]), [Vector(p) for p in rig(np.array(h.v))], h.f, h.w, True)
	# the tie
	tie_v, tie_f = [], []
	for i in range(3):
		for j in range(14):
			a = 2 * math.pi * j / 14
			tie_v.append((math.cos(a) * 1.25, TIE[1] + 0.3 + math.sin(a) * 1.25 - 0.3 * i, TIE[2] - 0.2 - 0.6 * i))
	for i in range(2):
		for j in range(14):
			tie_f.append((i * 14 + j, i * 14 + (j + 1) % 14, (i + 1) * 14 + (j + 1) % 14, (i + 1) * 14 + j))
	part("HairTie", mat("Varkhen_Tie_Cloth", pal.get("tie", "#7A2A20")), [Vector(p) for p in rig(np.array(tie_v))], tie_f, {"Head": 1.0}, True)
