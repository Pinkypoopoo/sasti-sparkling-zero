"""Draws the marks of old fights for the TARGET tier's metal: models/vrm/target/metal_wear.png (512 px, tiles in both directions).

  python3 -I tools/roster/metal_wear.py

  R, G  the slope of dents (0.5 = flat)     B  thin bright scratches     A  deep black gashes, each with a bright lip in B
Everything is drawn by this script from a fixed seed: no photograph, no foreign texture.
"""
import math
import os
import random

import numpy as np
from PIL import Image

N = 512
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rng = random.Random(4711)
height = np.zeros((N, N), np.float32)
bright = np.zeros((N, N), np.float32)
dark = np.zeros((N, N), np.float32)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)


def away(a, b):
	d = np.abs(a - b)
	return np.minimum(d, N - d)


def signed(a, b):
	return (a - b + N / 2) % N - N / 2


# Dents: shallow bowls with a raised rim, a few big ones and many small.
for k in range(26):
	x, y = rng.uniform(0, N), rng.uniform(0, N)
	r = rng.uniform(34, 62) if k < 6 else rng.uniform(9, 24)
	turn, squash = rng.uniform(0, math.pi), rng.uniform(0.55, 1.0)
	dx, dy = signed(xx, x), signed(yy, y)
	u = dx * math.cos(turn) + dy * math.sin(turn)
	v = (-dx * math.sin(turn) + dy * math.cos(turn)) / squash
	t = np.sqrt(u * u + v * v) / r
	height -= np.where(t < 1.0, (1.0 - t * t) ** 2, 0.0) * r * 0.16
	height += np.exp(-((t - 1.08) / 0.12) ** 2) * r * 0.02


def stroke(x, y, turn, long, wide, target, value, bend=0.0):
	"""A cut that begins and ends in a point."""
	steps = int(long)
	for s in range(steps):
		t = s / max(1, steps - 1)
		a = turn + bend * (t - 0.5)
		x += math.cos(a)
		y += math.sin(a)
		w = wide * math.sin(math.pi * t) ** 0.6
		if w < 0.35:
			continue
		r = int(w + 2)
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				d = math.hypot(i - (x % 1.0), j - (y % 1.0))
				c = max(0.0, min(1.0, w - d + 0.5))
				px, py = int(x + i) % N, int(y + j) % N
				target[py, px] = max(target[py, px], c * value)


# Thin scratches: most of them lie one way, as a hand polishes and an arm parries.
for _ in range(120):
	turn = rng.gauss(0.6, 0.35) if rng.random() < 0.75 else rng.uniform(0, math.pi)
	stroke(rng.uniform(0, N), rng.uniform(0, N), turn, rng.uniform(22, 130), rng.uniform(0.7, 1.35), bright, rng.uniform(0.45, 1.0), rng.uniform(-0.2, 0.2))
# Gashes of old fights: a black cut and a bright lip beside it.
for _ in range(11):
	x, y, turn = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(0, math.pi)
	long, wide = rng.uniform(46, 120), rng.uniform(2.2, 4.2)
	stroke(x + math.sin(turn) * wide * 1.15, y - math.cos(turn) * wide * 1.15, turn, long, wide * 0.55, bright, 1.0)
	stroke(x, y, turn, long, wide, dark, 1.0)
bright *= 1.0 - np.clip(dark, 0, 1)
gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
img = np.stack([np.clip(0.5 + gx * 1.4, 0, 1), np.clip(0.5 + gy * 1.4, 0, 1), bright, dark], -1)
out = os.path.join(ROOT, "models", "vrm", "target", "metal_wear.png")
Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(out, optimize=True)
print("METAL_WEAR", out, os.path.getsize(out))
