#!/usr/bin/env python3
"""Style Match: measures colour grading in still frames and compares ours to them.

    python3 -I tools/style_match.py measure          # per colour beat, reference only
    python3 -I tools/style_match.py compare DIR      # DIR = tools/style_match.gd output
    python3 -I tools/style_match.py fit DIR          # first curve per grade, from plain captures
    python3 -I tools/style_match.py adjust           # nudge the curves from the last compare
(fit, then repeat "capture, compare, adjust" until the numbers settle.)

The reference frames are private study material in art/reference/tunnel_fight/
(git-ignored). Only numbers leave that folder; sheets are written back into it.
"""
import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
REF = ROOT / "art" / "reference" / "tunnel_fight"
WIDTH = 640  # everything is measured at this width, so line weights compare

BEATS = {
    "sickly_yellow": [6, 7, 9, 10, 11, 12, 13, 14, 15, 16, 17, 19, 20],
    "crimson_drench": [21, 22, 23, 24, 25, 26, 27, 28],
    "mono_grey": [29, 30, 32, 34, 35],
    "ice_blue": [31, 33],
    "violet_night": [1, 2, 3, 4],
    "drab_green": [37, 38, 39, 40],
    "ink_night": [6, 15, 35],
}


def load(path):
    img = Image.open(path).convert("RGB")
    img = img.resize((WIDTH, round(img.height * WIDTH / img.width)), Image.LANCZOS)
    return np.asarray(img, dtype=np.float32) / 255.0


def luma(rgb):
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def hue_sat(rgb):
    top = rgb.max(-1)
    bottom = rgb.min(-1)
    delta = top - bottom
    hue = np.zeros_like(top)
    nz = delta > 1e-5
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    m = nz & (top == r)
    hue[m] = ((g[m] - b[m]) / delta[m]) % 6
    m = nz & (top == g) & (top != r)
    hue[m] = (b[m] - r[m]) / delta[m] + 2
    m = nz & (top == b) & (top != r) & (top != g)
    hue[m] = (r[m] - g[m]) / delta[m] + 4
    return hue / 6.0, delta / np.maximum(top, 1e-5)


def band(rgb, lum, lo, hi):
    a, b = np.quantile(lum, [lo, hi])
    pick = rgb[(lum >= a) & (lum <= b)]
    return np.median(pick, axis=0) if len(pick) else np.zeros(3)


def neighbourhood(values, radius, fn):
    out = values.copy()
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            out = fn(out, np.roll(values, (dy, dx), (0, 1)))
    return out


def rim_pixels(lum):
    """Bright pixels right beside dark ones: the drawn rim light."""
    bright = lum >= max(np.quantile(lum, 0.88), 0.25)
    near_dark = neighbourhood(lum, 2, np.minimum) <= np.quantile(lum, 0.35)
    return bright & near_dark


def line_weight(lum):
    """Median width in pixels of thin dark strokes with lighter paint both sides."""
    widths = []
    for rows in (lum, lum.T):
        for line in rows[::4]:
            diff = np.diff(line)
            down = np.flatnonzero(diff < -0.12)
            up = np.flatnonzero(diff > 0.12)
            if not len(down) or not len(up):
                continue
            at = np.searchsorted(up, down, side="right")
            for start, k in zip(down, at):
                if k < len(up) and 0 < up[k] - start <= 9:
                    widths.append(up[k] - start)
    return float(np.median(widths)) if widths else 0.0


def measure(frames):
    """Metrics pooled over a list of RGB arrays."""
    stack = np.concatenate([f.reshape(-1, 3) for f in frames])
    lum = luma(stack)
    hue, sat = hue_sat(stack)
    weight = sat * stack.max(-1)
    hist = np.histogram(hue, bins=24, range=(0, 1), weights=weight)[0]
    hist = hist / max(hist.sum(), 1e-6)
    angle = hue * 2 * np.pi
    w = weight.sum() or 1.0
    resultant = np.hypot((np.cos(angle) * weight).sum(), (np.sin(angle) * weight).sum()) / w
    rims = [f[rim_pixels(luma(f))] for f in frames]
    rims = np.concatenate([r for r in rims if len(r)] or [np.zeros((1, 3))])
    return {
        "shadow": band(stack, lum, 0.05, 0.35),
        "mid": band(stack, lum, 0.45, 0.70),
        "high": band(stack, lum, 0.90, 0.99),
        "rim": np.median(rims, axis=0),
        "deep_shadow": float((lum < 0.15).mean()),
        "contrast": float(lum.std()),
        "mean_luma": float(lum.mean()),
        "saturation": float(sat.mean()),
        "hue_spread": float(1.0 - resultant),
        "hist": hist,
        "rim_luma": float(luma(rims).mean()),
        "line_px": float(np.mean([line_weight(luma(f)) for f in frames])),
    }


def hex_of(c):
    return "#%02x%02x%02x" % tuple(int(round(v * 255)) for v in c)


def beat_frames(name):
    return [load(REF / ("frame_%03d.jpg" % i)) for i in BEATS[name]]


def report():
    out = {}
    for name in BEATS:
        m = measure(beat_frames(name))
        print("%-15s shadow %s %s  mid %s %s  high %s %s  rim %s" % (
            name, hex_of(m["shadow"]), np.round(m["shadow"], 3), hex_of(m["mid"]), np.round(m["mid"], 3),
            hex_of(m["high"]), np.round(m["high"], 3), hex_of(m["rim"])))
        print("%-15s deep %.0f%%  contrast %.3f  luma %.3f  sat %.2f  hue spread %.2f  rim luma %.2f  line %.1f px" % (
            "", m["deep_shadow"] * 100, m["contrast"], m["mean_luma"], m["saturation"],
            m["hue_spread"], m["rim_luma"], m["line_px"]))
        out[name] = {k: (np.round(v, 4).tolist() if isinstance(v, np.ndarray) else round(v, 4)) for k, v in m.items()}
    return out


def rgb_of(text):
    return np.array([int(text[i:i + 2], 16) / 255.0 for i in (1, 3, 5)], dtype=np.float32)


def grade_pixels(shown, g):
    """grade_apply() from grade.gdshaderinc on screen pixels, through the same
    conversions the engine makes: the shader works on linear light."""
    linear = np.where(shown <= 0.04045, shown / 12.92, ((shown + 0.055) / 1.055) ** 2.4)
    c = np.sqrt(linear)
    light = luma(c)
    crush, pivot = g["crush"], g["pivot"]
    white = max(pivot + 0.05, g["white"])
    t = np.clip((light - crush) / max(1.0 - crush, 0.01), 0.0, 1.0)
    t = np.clip((t - pivot) * (1.0 + g["contrast"]) + pivot, 0.0, 1.0)[..., None]
    lo, mid, hi = rgb_of(g["lo"]), rgb_of(g["mid"]), rgb_of(g["hi"])
    low = lo + (mid - lo) * (t / max(pivot, 0.01))
    high = mid + (hi - mid) * np.clip((t - pivot) / max(white - pivot, 0.01), 0.0, 1.0)
    ramp = np.where(t < pivot, low, high)
    ramp = (ramp + (np.repeat(t, 3, -1) - ramp) * g["mono"]) * rgb_of(g["tint"])
    sat = c.max(-1) - c.min(-1)
    keep = np.clip((sat - 0.35) / 0.25, 0.0, 1.0)
    keep = (keep * keep * (3 - 2 * keep) * g["accent_keep"])[..., None]
    ramp = ramp + (c - ramp) * keep
    graded = np.clip(c + (ramp - c) * g["strength"], 0.0, 1.0) ** 2
    return np.where(graded <= 0.0031308, graded * 12.92, 1.055 * graded ** (1 / 2.4) - 0.055)


def fit(shot_dir):
    """Per grade: the curve (pivot, white, contrast, crush) that brings our plain
    captures closest to the reference's shadow share, brightness and contrast."""
    plain = [load(p) for p in sorted(pathlib.Path(shot_dir).glob("plain__*.png"))]
    pixels = np.concatenate([f.reshape(-1, 3) for f in plain])[::7]
    for name in BEATS:
        path = ROOT / "data" / "grades" / (name + ".json")
        grade = json.loads(path.read_text())
        ref = np.concatenate([f.reshape(-1, 3) for f in beat_frames(name)])[::7]
        ref_lum = luma(ref)
        points = np.array([0.1, 0.25, 0.5, 0.75, 0.9, 0.98])
        want = np.quantile(ref_lum, points)
        deep = float((ref_lum < 0.15).mean())
        best = None
        for pivot in (0.06, 0.09, 0.12, 0.15, 0.18, 0.22, 0.26, 0.31, 0.37, 0.44):
            for above in (0.06, 0.1, 0.15, 0.22, 0.3, 0.42, 0.56):
                for contrast in (0.0, 0.15, 0.35, 0.6):
                    for crush in (0.0, 0.03, 0.06, 0.1):
                        trial = dict(grade, pivot=pivot, white=round(pivot + above, 2), contrast=contrast, crush=crush)
                        out = luma(grade_pixels(pixels, trial))
                        score = np.abs(np.quantile(out, points) - want).mean() \
                            + 0.25 * abs(float((out < 0.15).mean()) - deep) \
                            + 0.5 * abs(float(out.std()) - float(ref_lum.std()))
                        if best is None or score < best[0]:
                            best = (score, trial)
        path.write_text(json.dumps(best[1], indent="\t") + "\n")
        print("%-15s pivot %.2f white %.2f contrast %.2f crush %.2f  (score %.3f)" % (
            name, best[1]["pivot"], best[1]["white"], best[1]["contrast"], best[1]["crush"], best[0]))


def adjust():
    """One closed-loop step from the last compare: brightness moves where the
    highlight sits, missing shadow raises the crush, a hot rim is turned down."""
    rows = json.loads((REF / "sheets" / "metrics.json").read_text())
    for r in rows:
        path = ROOT / "data" / "grades" / (r["beat"] + ".json")
        g = json.loads(path.read_text())
        ref_luma, our_luma = r["mean_luma"]
        ref_deep, our_deep = r["deep_shadow"]
        g["white"] = round(float(np.clip(g["white"] * (our_luma / max(ref_luma, 0.01)) ** 0.3, g["pivot"] + 0.06, 0.95)), 3)
        short = ref_deep - our_deep
        g["crush"] = round(float(np.clip(g["crush"] + short * 0.05, 0.0, 0.2)), 3)
        g["pivot"] = round(float(np.clip(g["pivot"] + short * 0.04, 0.05, 0.45)), 3)
        g["white"] = round(max(g["white"], g["pivot"] + 0.06), 3)
        g["rim_boost"] = round(float(np.clip(g["rim_boost"] - (r["rim_luma"][1] - r["rim_luma"][0]) * 0.3, 0.0, 0.8)), 2)
        path.write_text(json.dumps(g, indent="\t") + "\n")


def compare(shot_dir):
    shot_dir = pathlib.Path(shot_dir)
    sheets = REF / "sheets"
    sheets.mkdir(exist_ok=True)
    rows = []
    for name in BEATS:
        shots = sorted(shot_dir.glob(name + "__*.png"))
        if not shots:
            continue
        ref_frames = beat_frames(name)
        our_frames = [load(p) for p in shots]
        ref, ours = measure(ref_frames), measure(our_frames)
        distance = float(0.5 * np.abs(ref["hist"] - ours["hist"]).sum())
        row = {
            "beat": name,
            "deep_shadow": (ref["deep_shadow"], ours["deep_shadow"]),
            "contrast": (ref["contrast"], ours["contrast"]),
            "mean_luma": (ref["mean_luma"], ours["mean_luma"]),
            "hue_distance": distance,
            "rim_luma": (ref["rim_luma"], ours["rim_luma"]),
            "line_px": (ref["line_px"], ours["line_px"]),
        }
        rows.append(row)
        picks = ref_frames[:: max(1, len(ref_frames) // len(our_frames))][: len(our_frames)]
        h = max(f.shape[0] for f in picks + our_frames)
        head = 58
        sheet = Image.new("RGB", (WIDTH * 2 + 6, head + (h + 4) * len(our_frames)), (10, 10, 12))
        draw = ImageDraw.Draw(sheet)
        draw.text((8, 6), "%s   reference | ours" % name, fill=(240, 236, 224))
        draw.text((8, 22), "deep shadow %.0f%% | %.0f%%   contrast %.3f | %.3f   luma %.3f | %.3f" % (
            ref["deep_shadow"] * 100, ours["deep_shadow"] * 100, ref["contrast"], ours["contrast"],
            ref["mean_luma"], ours["mean_luma"]), fill=(240, 236, 224))
        draw.text((8, 38), "hue distance %.2f   rim %.2f | %.2f   line %.1f | %.1f px" % (
            distance, ref["rim_luma"], ours["rim_luma"], ref["line_px"], ours["line_px"]), fill=(240, 236, 224))
        for i, shot in enumerate(our_frames):
            y = head + i * (h + 4)
            left = picks[min(i, len(picks) - 1)]
            sheet.paste(Image.fromarray((left * 255).astype(np.uint8)), (0, y))
            sheet.paste(Image.fromarray((shot * 255).astype(np.uint8)), (WIDTH + 6, y))
            draw.text((WIDTH + 12, y + 4), shots[i].stem.split("__")[1], fill=(255, 230, 120))
        sheet.save(sheets / (name + ".jpg"), quality=88)
    print("beat             deep shadow %   contrast      mean luma     hue dist   rim luma     line px")
    for r in rows:
        print("%-15s  %3.0f | %3.0f      %.3f|%.3f   %.3f|%.3f   %.2f       %.2f|%.2f    %.1f|%.1f" % (
            r["beat"], r["deep_shadow"][0] * 100, r["deep_shadow"][1] * 100, *r["contrast"], *r["mean_luma"],
            r["hue_distance"], *r["rim_luma"], *r["line_px"]))
    (sheets / "metrics.json").write_text(json.dumps(rows, indent="\t"))
    print("sheets in %s" % sheets)


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "measure":
        report()
    elif len(sys.argv) >= 2 and sys.argv[1] == "adjust":
        adjust()
    elif len(sys.argv) >= 3 and sys.argv[1] == "fit":
        fit(sys.argv[2])
    elif len(sys.argv) >= 3 and sys.argv[1] == "compare":
        compare(sys.argv[2])
    else:
        print(__doc__)
        sys.exit(2)
