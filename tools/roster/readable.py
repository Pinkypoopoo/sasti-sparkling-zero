#!/usr/bin/env python3
"""How much of a fighter's outline can be seen against the arena behind it.

  python3 tools/roster/readable.py <dir of tools/roster/readable.gd> <label> [<label> ...]
For every point of the silhouette: the brightest and darkest tone up to 9 px inside it (and its light edge line) against the arena
6-16 px outside it.
A point is readable when they are at least 0.10 apart (0..1, as shown on the screen). Prints the readable share per arena.
"""
import glob
import os
import subprocess
import sys

import numpy as np

NEED = 0.10


def picture(path):
    size = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=width,height", "-of", "csv=p=0", path], capture_output=True, text=True, check=True).stdout.strip().split(",")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(int(size[1]), int(size[0]), 3).astype(np.float32) / 255


def blur(m, n):
    for axis in (0, 1):
        c = np.cumsum(np.pad(m, [(n + 1, n) if a == axis else (0, 0) for a in (0, 1)], mode="edge"), axis=axis)
        m = (np.take(c, range(2 * n + 1, c.shape[axis]), axis) - np.take(c, range(0, c.shape[axis] - 2 * n - 1), axis)) / (2 * n + 1)
    return m


def score(path):
    img = picture(path + ".png")
    mk = picture(path + "_mask.png")
    mask = (mk[..., 0] > 0.6) & (mk[..., 1] < 0.4) & (mk[..., 2] > 0.6)
    luma = img @ np.array([0.299, 0.587, 0.114], np.float32)
    inner = mask & ~(np.roll(mask, 1, 0) & np.roll(mask, -1, 0) & np.roll(mask, 1, 1) & np.roll(mask, -1, 1))
    ys, xs = np.nonzero(inner)
    keep = (ys > 24) & (ys < mask.shape[0] - 24) & (xs > 24) & (xs < mask.shape[1] - 24)
    ys, xs = ys[keep], xs[keep]
    if len(ys) < 200:
        return None
    soft = blur(mask.astype(np.float32), 5)
    gy, gx = np.gradient(soft)
    nx, ny = -gx[ys, xs], -gy[ys, xs]
    ln = np.hypot(nx, ny) + 1e-6
    nx, ny = nx / ln, ny / ln

    def along(d):
        y = np.clip(np.round(ys + ny * d).astype(int), 0, mask.shape[0] - 1)
        x = np.clip(np.round(xs + nx * d).astype(int), 0, mask.shape[1] - 1)
        return luma[y, x], mask[y, x]

    # Inside the body, and the first 3 px outside it where the light edge line is drawn (its black line is never the bright one).
    ins = np.stack([np.where(along(-d)[1], along(-d)[0], np.nan) for d in range(0, 10)])
    line = np.max(np.stack([along(d)[0] for d in (1, 2, 3)]), 0)
    outs = np.stack([np.where(~along(d)[1], along(d)[0], np.nan) for d in range(6, 17, 2)])
    ok = ~np.all(np.isnan(outs), 0) & ~np.all(np.isnan(ins), 0)
    ins, outs, line = ins[:, ok], outs[:, ok], line[ok]
    back = np.nanmean(outs, 0)
    diff = np.maximum(np.maximum(np.nanmax(ins, 0), line) - back, back - np.nanmin(ins, 0))
    dark = back < 0.2
    return (diff >= NEED).mean(), ((diff >= NEED) & dark).sum() / max(1, dark.sum()), dark.mean(), np.median(diff)


def main():
    folder = sys.argv[1]
    print("%-14s %-6s %9s %22s %14s" % ("label", "arena", "readable", "against dark places", "median step"))
    for label in sys.argv[2:]:
        for region, arena in enumerate(("Ink C.", "Mega", "Gothic")):
            rows = [score(p[:-9]) for p in sorted(glob.glob(os.path.join(folder, "%s_%d_*_mask.png" % (label, region))))]
            rows = [r for r in rows if r]
            if rows:
                m = np.mean(rows, 0)
                worst = min(r[1] for r in rows)
                print("%-14s %-6s %8.0f%% %12.0f%% (worst %2.0f%%) %10.2f   (%d pictures, %.0f%% of the outline is against dark)" % (label, arena, 100 * m[0], 100 * m[1], 100 * worst, m[3], len(rows), 100 * m[2]))


if __name__ == "__main__":
    main()
