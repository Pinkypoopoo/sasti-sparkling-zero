#!/usr/bin/env python3
"""Builds world_lab/audio/*.ogg.

  python3 world_lab/build_sound.py <folder with <freesound id>.wav files>

The recordings are CC0 (each page was read on 2026-12-28, see AUDIO.md); the wind bed, the bell and the falling stone are made of numbers here.
Needs ffmpeg and numpy. The recordings themselves stay outside the repo.
"""
import os
import subprocess
import sys

import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "audio")
rng = np.random.default_rng(11)


def load(work, i, channels=1):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{work}/{i}.wav", "-ac", str(channels), "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64).reshape(-1, channels)


def band(x, low=0.0, high=0.0, order=4):
    """Gain curve over frequency; low = everything under it goes, high = everything over it goes."""
    n = len(x)
    f = np.maximum(np.fft.rfftfreq(2 * n, 1 / SR), 1.0)
    g = np.ones_like(f)
    if low:
        g /= np.sqrt(1 + (low / f) ** (2 * order))
    if high:
        g /= np.sqrt(1 + (f / high) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x, 2 * n, axis=0) * g[:, None], 2 * n, axis=0)[:n]


def loop(x, fade=1.5):
    """The end is laid over the start with equal power: no seam."""
    n = int(fade * SR)
    t = np.linspace(0, np.pi / 2, n)[:, None]
    y = x[:-n].copy()
    y[:n] = x[:n] * np.sin(t) + x[-n:] * np.cos(t)
    return y


def even(x, window=2.0, amount=0.7):
    """Takes the slow ups and downs out: the game makes the gusts, not the recording."""
    n = int(window * SR)
    e = np.sqrt(np.convolve((x ** 2).mean(1), np.ones(n) / n, "same") + 1e-9)
    return x * ((e.mean() / e) ** amount)[:, None]


def shape(x, rise=0.005, fall=0.08):
    a, b = max(1, int(rise * SR)), max(1, int(fall * SR))
    x = x.copy()
    x[:a] *= np.linspace(0, 1, a)[:, None]
    x[-b:] *= (0.5 + 0.5 * np.cos(np.linspace(0, np.pi, b)))[:, None]
    return x


def save(name, x, db, quality=4):
    """db = loudness (RMS) for a bed, for a single sound the loudest 50 ms."""
    n = int(0.05 * SR)
    p = (x ** 2).mean(1)
    loud = p.mean() if name.startswith("bed_") else np.convolve(p, np.ones(n) / n, "valid").max()
    x = x * 10 ** (db / 20) / np.sqrt(loud + 1e-12)
    x = np.where(np.abs(x) > 0.7, np.sign(x) * (0.7 + 0.25 * np.tanh((np.abs(x) - 0.7) / 0.25)), x)
    path = f"{OUT}/{name}.ogg"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[1]), "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact", "-c:a", "libvorbis", "-q:a", str(quality), path], input=x.astype("<f4").tobytes(), check=True)
    print("%-14s %5.2f s  peak %.2f  %4d KB" % (name, len(x) / SR, np.abs(x).max(), os.path.getsize(path) // 1024))


def noise(seconds, channels=2):
    return rng.standard_normal((int(round(seconds * SR)), channels))


def slow(seconds, period):
    """A smooth random curve 0..1."""
    n = int(seconds / period) + 4
    k = rng.random(n)
    t = np.arange(int(seconds * SR)) / SR / period
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    return (k[i] * (1 - f) + k[i + 1] * f)[:, None]


def main(work):
    os.makedirs(OUT, exist_ok=True)
    # --- beds: always there, the game only moves their loudness
    deep = band(noise(26), 45, 130, 2) * (0.5 + 0.5 * slow(26, 3.1)) + 0.45 * band(noise(26), 160, 420, 2) * slow(26, 1.9)
    save("bed_deep", loop(deep, 3.0), -24, 3)                                           # the air in the broken nave
    save("bed_howl", loop(even(band(load(work, 45642, 2), 220, 3000), 1.5, 0.4), 2.0), -24)  # round the pillars
    reeds = even(band(load(work, 411846, 2), 700, 0, 3), 1.0, 0.8)
    leaves = even(band(load(work, 405139, 2), 1100, 0, 3), 1.0, 0.8)[:len(reeds) * 2]
    both = leaves / leaves.std()
    both[:len(reeds)] += 0.8 * reeds / reeds.std()
    both[len(reeds) // 2:len(reeds) // 2 + len(reeds)] += 0.5 * reeds[::-1] / reeds.std()
    save("bed_grass", loop(both, 2.5), -24)
    chirps = band(load(work, 134772, 2), 2600, 9000, 6)
    late = np.roll(chirps[:, ::-1], int(5.37 * SR), axis=0) * 0.35                       # a second one answers from the other side, further off
    save("bed_night", loop(chirps + band(late, 0, 5200, 2), 1.0), -30)
    save("bed_water", loop(even(band(load(work, 363117, 1), 180, 7000, 2), 3.0, 0.5), 2.0), -24)
    # --- single sounds
    crow = load(work, 389609)
    e = np.sqrt(np.convolve((crow ** 2).mean(1), np.ones(882) / 882, "same"))
    on = e > e.max() * 0.10
    edge = np.flatnonzero(np.diff(on.astype(int)))
    calls = [(a, b) for a, b in zip(edge[::2], edge[1::2]) if b - a > 0.12 * SR]
    for k, c in enumerate([0, 2, 4, 6]):
        a, b = calls[min(c, len(calls) - 1)]
        save(f"caw_{k + 1}", shape(band(crow[max(0, a - 800):b + 2500], 350, 7000), 0.008, 0.05), -20)
    wing = load(work, 390558)
    save("wings_1", shape(band(wing[int(0.42 * SR):int(1.55 * SR)], 200, 8000), 0.02, 0.35), -22)
    save("wings_2", shape(band(load(work, 414671), 200, 9000), 0.02, 0.3), -22)
    save("wings_3", shape(band(load(work, 240469), 250, 9000), 0.01, 0.15), -22)
    step = load(work, 411148)
    e = np.convolve((band(step, 900) ** 2).mean(1), np.ones(4410) / 4410, "same")
    tops = []
    for i in np.argsort(-e[::200]) * 200:
        if all(abs(i - t) > 0.2 * SR for t in tops) and 0.12 * SR < i < len(step) - 0.17 * SR:
            tops.append(i)
        if len(tops) == 4:
            break
    for k in range(3):                                                                    # a dash through high grass: a few steps of it laid over each other
        n = int(0.55 * SR)
        x = np.zeros((n, 1))
        for q in range(4):
            i = tops[(q + k) % 4]
            s = shape(band(step[i - int(0.11 * SR):i + int(0.16 * SR)], 700, 0, 3), 0.05, 0.10)
            at = int(q * 0.075 * SR)
            x[at:at + len(s)] += s * (1.0 - 0.18 * q)
        save(f"swish_{k + 1}", shape(x, 0.03, 0.2), -20)
    save("splash_1", shape(band(load(work, 189504), 120, 9000), 0.004, 0.4), -20)
    clack = band(load(work, 363114), 250, 9000)
    ce = np.convolve((clack ** 2).mean(1), np.ones(441) / 441, "same")
    hits = []
    for i in np.argsort(-ce[::50]) * 50:
        if all(abs(i - t) > 0.08 * SR for t in hits) and 0.01 * SR < i < len(clack) - 0.2 * SR:
            hits.append(i)
        if len(hits) == 9:
            break
    for k, (secs, big) in enumerate([(1.6, 0.6), (2.0, 0.8), (3.6, 1.0)]):               # falling stone: thumps of noise and the clack of real stones
        n = int((secs + 0.6) * SR)
        x = np.zeros((n, 1))
        for q in range(int(26 * secs)):
            t = secs * rng.random() ** 1.7
            low = 60 + 190 * rng.random() ** 2
            m = int((0.05 + 0.20 * rng.random()) * SR)
            thump = band(noise(m / SR, 1), low, low * 3.2, 2) * np.exp(-np.linspace(0, 6, m))[:, None]
            at = int(t * SR)
            x[at:at + m] += 2.2 * big * thump / (np.abs(thump).max() + 1e-9) * rng.random() ** 1.5 * (1 - 0.6 * t / secs)
            if q % 2 == 0:
                c = hits[int(rng.random() * len(hits))]
                g = clack[c - 200:c + int(0.14 * SR)]
                r = 0.55 + 0.9 * rng.random()
                g = np.interp(np.arange(0, len(g) - 1, r), np.arange(len(g)), g[:, 0])[:, None]
                g = shape(g, 0.002, 0.05)
                g = g[:n - at]
                x[at:at + len(g)] += 0.8 * g / (np.abs(g).max() + 1e-9) * rng.random() * (1 - 0.5 * t / secs)
        grit = band(noise(n / SR, 1)[:n], 900, 5000, 2) * (np.exp(-np.arange(n) / SR * 2.2 / big))[:, None]
        x += 0.05 * grit / grit.std() * 0.6
        save(f"stone_{k + 1}", shape(x, 0.003, 0.6), -15)
    # --- the drowned bell: partials of a real church bell (hum, prime, minor third, fifth, nominal ...), very low, each dying at its own speed
    t = np.arange(int(11.0 * SR)) / SR
    x = np.zeros((len(t), 2))
    for ratio, loud, life in [(0.5, 0.9, 6.5), (1.0, 0.8, 4.6), (1.183, 0.75, 3.8), (1.506, 0.35, 2.6), (2.0, 0.8, 2.4), (2.514, 0.28, 1.5), (2.662, 0.22, 1.4), (3.011, 0.30, 1.1), (4.166, 0.22, 0.7), (5.433, 0.14, 0.45)]:
        for side in range(2):                                                             # every partial is a pair a hair apart: the slow beating of a big bell
            f = 98.0 * ratio
            x[:, side] += loud * np.exp(-t / life) * (np.sin(2 * np.pi * f * t + side) + 0.6 * np.sin(2 * np.pi * (f * 1.0021 + 0.13 * side) * t))
    x += 0.5 * band(noise(11.0), 200, 1500, 2) * np.exp(-t * 30)[:, None]
    x[:int(0.012 * SR)] *= np.linspace(0, 1, int(0.012 * SR))[:, None]
    wet = np.zeros_like(x)                                                                # the far wall and the water
    for d, g in [(0.19, 0.35), (0.43, 0.28), (0.83, 0.20), (1.37, 0.12)]:
        k = int(d * SR)
        wet[k:] += g * x[:-k, ::-1]
    save("bell_1", shape(band(x + band(wet, 0, 900, 2), 40, 2600, 2), 0.002, 3.0), -20)
    save("stag_1", shape(band(load(work, 263487)[int(0.35 * SR):int(4.6 * SR)], 900, 9000, 6), 0.25, 1.4), -24)


if __name__ == "__main__":
    main(sys.argv[1])
