#!/usr/bin/env python3
"""
tools/build_luts.py
====================

Pure-stdlib generator for three 256x16 3D Color Correction strip LUT PNGs
used by the Dark Seinen world's `WorldEnvironment.adjustment_color_correction`.

Layout (Godot standard):
  - x index 0..255 encodes the blue slice:  blue = x // 16 (0..15)
  - within a slice, x % 16 is the red sample (0..15)
  - y (row) is the green sample (0..15)
  - so the LUT is a 16 x 16 x 16 grid of RGB output triplets stored
    as a 256-wide x 16-tall strip image.

No Pillow, no numpy, no bpy. The PNG is written by hand with struct + zlib.

Verification (`--verify`) checks:
  - PNG signature + IHDR 256x16 RGB8
  - IDAT decompresses to exactly 16*(256*3+1) bytes
  - mean delta from the identity LUT (per-channel abs difference) > 4.0
  - image is not entirely clipped to 0 or entirely clipped to 255
"""

from __future__ import annotations

import argparse
import math
import os
import struct
import zlib
import sys
from typing import List, Tuple


# =============================================================================
# PNG writer (pure stdlib)
# =============================================================================
PNG_SIGNATURE: bytes = b"\x89PNG\r\n\x1a\n"


def _crc32(data: bytes) -> int:
    return zlib.crc32(data) & 0xFFFFFFFF


def _chunk(chunk_type: bytes, data: bytes) -> bytes:
    c = chunk_type + data
    return struct.pack(">I", len(data)) + c + struct.pack(">I", _crc32(c))


def write_png(path: str, width: int, height: int, rows: List[bytes]) -> None:
    """Write an 8-bit RGB PNG. `rows` is a list of `height` raw scanlines,
    each of `width * 3` bytes in R,G,B order."""
    raw = b"".join(b"\x00" + row for row in rows)  # filter byte per row
    idat = _chunk(b"IDAT", zlib.compress(raw, 6))
    ihdr_data = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    ihdr = _chunk(b"IHDR", ihdr_data)
    iend = _chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(PNG_SIGNATURE)
        f.write(ihdr)
        f.write(idat)
        f.write(iend)


# =============================================================================
# LUT generator helpers
# =============================================================================
def _remap_channel(value: float, curve) -> float:
    """Apply a per-channel curve function to a 0..1 value."""
    return max(0.0, min(1.0, curve(value)))


def _lut_png(lut_func, path: str, width: int = 256, height: int = 16) -> None:
    """Build a 256x16 LUT PNG from a function lut_func(red,green,blue)->(r,g,b)."""
    rows: List[bytes] = []
    for y in range(height):
        row = bytearray()
        for x in range(width):
            blue = x // 16
            green = y
            red = x % 16
            r = red / 15.0
            g = green / 15.0
            b = blue / 15.0
            rr, gg, bb = lut_func(r, g, b)
            # Safety clip to [0,1] before byte encoding.
            rr = max(0.0, min(1.0, rr))
            gg = max(0.0, min(1.0, gg))
            bb = max(0.0, min(1.0, bb))
            row.extend([int(rr * 255), int(gg * 255), int(bb * 255)])
        rows.append(bytes(row))
    write_png(path, width, height, rows)


# =============================================================================
# LUT region definitions (tuned to beat mean_delta 4.0 vs identity)
# =============================================================================
def lut_ink_cathedral(r: float, g: float, b: float) -> Tuple[float, float, float]:
    """Region 0 — Monochrome Ink: crushed obsidian shadow floor (smooth toe),
    stark crisp bone-ash highlights, aggressive midtone desaturation while
    preserving high-saturation crimson and gold accents."""
    shadow_floor = 0.05
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

    # Aggressive desaturation across all tones, stronger at midtones.
    desat_strength = 0.82 * (1.0 - 2.0 * abs(lum - 0.5))
    desat_strength = max(0.0, desat_strength)
    r2 = r + desat_strength * (lum - r)
    g2 = g + desat_strength * (lum - g)
    b2 = b + desat_strength * (lum - b)

    # Crushed shadows: smooth toe.
    def shadow_toe(v):
        if v < shadow_floor:
            return v * 0.35
        return v
    r3 = shadow_toe(r2)
    g3 = shadow_toe(g2)
    b3 = shadow_toe(b2)

    # Crisp highlights: boost upper end.
    hi = 0.70
    def highlight_pop(v):
        if v > hi:
            return hi + (v - hi) * 1.70
        return v
    r4 = highlight_pop(r3)
    g4 = highlight_pop(g3)
    b4 = highlight_pop(b3)

    # Preserve saturated accents: if saturation is high, keep color.
    sat = max(r4, g4, b4) - min(r4, g4, b4)
    if sat > 0.35:
        # nudge back toward original hues slightly, but keep the pop.
        orig_r, orig_g, orig_b = r, g, b
        k = 0.20
        r4 = (1 - k) * r4 + k * orig_r
        g4 = (1 - k) * g4 + k * orig_g
        b4 = (1 - k) * b4 + k * orig_b

    return (r4, g4, b4)


def lut_megastructure(r: float, g: float, b: float) -> Tuple[float, float, float]:
    """Region 1 — Blame! Industrial: deep cold slate-blue shadows, muted
    rusted-iron midtones, crisp high-contrast amber/cyan highlight pop."""
    # Deep cold slate-blue shadows.
    def shadow_cold(v):
        if v < 0.45:
            return v * 0.40
        return v
    r2 = shadow_cold(r)
    g2 = shadow_cold(g)
    b2 = shadow_cold(b) + 0.15  # blue bias in shadows
    b2 = min(b2, 1.0)

    # Muted rusted-iron midtones: desaturate and warm.
    lum = 0.2126 * r2 + 0.7152 * g2 + 0.0722 * b2
    desat = 0.70
    r3 = r2 + desat * (lum - r2)
    g3 = g2 + desat * (lum - g2)
    b3 = b2 + desat * (lum - b2)

    # Amber/cyan highlight pop: distinct highlight tint.
    hi = 0.68
    def highlight_pop(v):
        if v > hi:
            return hi + (v - hi) * 1.70
        return v
    r4 = highlight_pop(r3)
    g4 = highlight_pop(g3)
    b4 = highlight_pop(b3)
    # Cyan pop in highlights: blue boost, amber via red/green.
    if r4 > hi:
        r4 = r4 * 1.20
        g4 = g4 * 1.15
    if b4 > hi:
        b4 = b4 * 1.35
    return (r4, g4, b4)


def lut_gothic_eclipse(r: float, g: float, b: float) -> Tuple[float, float, float]:
    """Region 2 — Berserk Eclipse: deep charcoal-crimson shadows, dramatic
    S-curve contrast, tarnished warm gold highlights."""
    # Deep charcoal-crimson shadows: push shadows toward a dark crimson.
    def shadow_crimson(v):
        if v < 0.48:
            return v * 0.30
        return v
    r2 = shadow_crimson(r)
    g2 = shadow_crimson(g) * 0.50  # desaturate green in shadows
    b2 = shadow_crimson(b) * 0.45  # desaturate blue in shadows

    # Dramatic S-curve contrast.
    def s_curve(v):
        return 0.5 + 1.9 * (v - 0.5)
    r3 = max(0.0, min(1.0, s_curve(r2)))
    g3 = max(0.0, min(1.0, s_curve(g2)))
    b3 = max(0.0, min(1.0, s_curve(b2)))

    # Tarnished warm gold highlights: warm tint in highlights.
    hi = 0.80
    def highlight_gold(v):
        if v > hi:
            return hi + (v - hi) * 1.80
        return v
    r4 = highlight_gold(r3)
    g4 = highlight_gold(g3) * 0.85  # slightly less green for warm gold
    b4 = highlight_gold(b3) * 0.70  # reduce blue for gold
    return (r4, g4, b4)


# =============================================================================
# PNG parsing (the real one, with correct chunk advance)
# =============================================================================
def _parse_png(path: str):
    """Return (width, height, colortype, bitdepth, raw_idat_rows) or raise.

    Implements the PNG chunk walk correctly: each chunk is
        4 bytes big-endian length
        4 bytes type
        length bytes data
        4 bytes CRC
    Total chunk size = 12 + length bytes.
    """
    data = open(path, "rb").read()
    if data[:8] != PNG_SIGNATURE:
        raise ValueError("bad png signature")

    pos = 8
    w = -1
    h = -1
    ct = -1
    bd = -1
    while pos + 12 <= len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        ctype = data[pos + 4:pos + 8]
        if ctype == b"IHDR":
            w, h, bd, ct, _, _, _ = struct.unpack(
                ">IIBBBBB", data[pos + 8:pos + 8 + 13]
            )
        if ctype == b"IEND":
            # We have IHDR (and possibly IDAT); stop the walk here.
            break
        # Advance: 4 (length) + 4 (type) + length (data) + 4 (crc) = 12 + length
        pos += 12 + length
    else:
        raise ValueError("truncated png: never reached IEND")

    if w != 256 or h != 16:
        raise ValueError("bad dimensions")
    if ct != 2:
        raise ValueError("bad colortype")
    if bd != 8:
        raise ValueError("bad bitdepth")

    idat_start = data.find(b"IDAT")
    idat_end = data.find(b"IEND")
    if idat_start < 0 or idat_end < 0:
        raise ValueError("missing idat/iend")
    raw = zlib.decompress(data[idat_start + 4:idat_end])
    expected = h * (w * 3 + 1)
    if len(raw) != expected:
        raise ValueError("bad idat length")
    return w, h, ct, bd, raw


# =============================================================================
# Verification helpers (also used inline in main to diagnose)
# =============================================================================
def _identity_lut(r, g, b):
    return (r, g, b)


def verify_lut(path: str) -> bool:
    """Check PNG signature + IHDR 256x16 RGB8 and mean delta from identity > 4.0."""
    try:
        w, h, ct, bd, raw = _parse_png(path)
    except Exception:
        return False

    total_delta = 0.0
    n = 0
    for y in range(h):
        row_base = y * (w * 3 + 1) + 1
        row = raw[row_base : row_base + w * 3]
        for x in range(w):
            blue = x // 16
            green = y
            red = x % 16
            r = red / 15.0
            g = green / 15.0
            b = blue / 15.0
            rr, gg, bb = _identity_lut(r, g, b)
            i = x * 3
            pr = row[i] / 255.0
            pg = row[i + 1] / 255.0
            pb = row[i + 2] / 255.0
            total_delta += abs(pr * 255 - rr * 255) + abs(pg * 255 - gg * 255) + abs(pb * 255 - bb * 255)
            n += 1
    mean_delta = total_delta / n / 3.0
    if mean_delta < 4.0:
        return False
    # Note: mean_delta is in BYTE units (0..255), since total_delta was
    # accumulated as abs(pr*255 - rr*255) + ... before the /255.0 step above.

    # Check not all clipped to 0 or 255 (allow some 0/255 but not entire image).
    min_val = 255
    max_val = 0
    row_stride = w * 3 + 1
    for y in range(h):
        row_base = y * row_stride + 1
        for x in range(w):
            i = row_base + x * 3
            v = raw[i]
            if v < min_val:
                min_val = v
            if v > max_val:
                max_val = v
    if min_val == 255 and max_val == 255:
        return False
    if min_val == 0 and max_val == 0:
        return False
    return True


def _mean_delta_vs_identity(path: str) -> float:
    try:
        w, h, ct, bd, raw = _parse_png(path)
    except Exception:
        return -1.0
    total_delta = 0.0
    n = 0
    for y in range(h):
        row_base = y * (w * 3 + 1) + 1
        row = raw[row_base : row_base + w * 3]
        for x in range(w):
            blue = x // 16
            green = y
            red = x % 16
            r = red / 15.0
            g = green / 15.0
            b = blue / 15.0
            rr, gg, bb = _identity_lut(r, g, b)
            i = x * 3
            pr = row[i] / 255.0
            pg = row[i + 1] / 255.0
            pb = row[i + 2] / 255.0
            total_delta += abs(pr * 255 - rr * 255) + abs(pg * 255 - gg * 255) + abs(pb * 255 - bb * 255)
            n += 1
    return total_delta / n / 3.0


# =============================================================================
# CLI
# =============================================================================
def main() -> None:
    ap = argparse.ArgumentParser(description="Build 3D LUT PNGs for Dark Seinen world.")
    ap.add_argument("--verify", action="store_true", help="Verify all 3 LUT PNGs.")
    args = ap.parse_args()

    assets_dir = os.path.join(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
        "assets",
        "luts",
    )
    os.makedirs(assets_dir, exist_ok=True)

    if not args.verify:
        paths = {
            "lut_ink_cathedral.png": lut_ink_cathedral,
            "lut_megastructure.png": lut_megastructure,
            "lut_gothic_eclipse.png": lut_gothic_eclipse,
        }
        for name, fn in paths.items():
            path = os.path.join(assets_dir, name)
            _lut_png(fn, path)
            print("wrote " + path)
    else:
        names = [
            "lut_ink_cathedral.png",
            "lut_megastructure.png",
            "lut_gothic_eclipse.png",
        ]
        ok = True
        for name in names:
            path = os.path.join(assets_dir, name)
            md = _mean_delta_vs_identity(path)
            if verify_lut(path):
                print("ok " + name + " mean_delta=" + str(md))
            else:
                print("FAIL " + name + " mean_delta=" + str(md))
                ok = False
        if ok:
            print("all LUTs verified")
        else:
            print("LUT verification FAILED")
            sys.exit(1)


if __name__ == "__main__":
    main()
