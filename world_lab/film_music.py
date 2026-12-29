#!/usr/bin/env python3
"""The calm music under film.gd's film, computed note by note: our own work, no samples of anybody else's music.
Felt piano, slow strings-like pad, a deep sine and a glassy high voice, one bar = 3.6 s (66.7 beats a minute), D minor. The wind, water and wings under it are the CC0
sounds of the game (AUDIO.md). Usage: python3 film_music.py <out.wav>"""
import subprocess, sys, os
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
SR = 48000
BEAT = 0.9
BARS = 14.75
LONG = int((BARS * 4 * BEAT + 0.02) * SR)
rng = np.random.default_rng(7)
HERE = os.path.dirname(os.path.abspath(__file__))
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

def hz(n):
    k = NAMES[n[0]] + (-1 if "b" in n[1:] else 0) + (1 if "#" in n else 0)
    return 440.0 * 2 ** ((k + 12 * (int(n[-1]) + 1) - 69) / 12)

def band(x, lo=None, hi=None, order=2):
    if lo: x = sosfilt(butter(order, lo, "high", fs=SR, output="sos"), x, axis=0)
    if hi: x = sosfilt(butter(order, hi, "low", fs=SR, output="sos"), x, axis=0)
    return x

def put(bus, x, at, pan=0.0, gain=1.0):
    i = int(at * SR)
    if i >= len(bus): return
    n = min(len(x), len(bus) - i)
    if x.ndim == 1:
        a = (pan + 1) * np.pi / 4
        x = np.stack([x * np.cos(a), x * np.sin(a)], 1) * 1.414
    bus[i:i + n] += x[:n] * gain

def piano(f, vel, hold):
    """A string struck by felt: partials a little sharp, the high ones die first, two strings that drift against each other."""
    ring = float(np.clip(9.0 * (110.0 / f) ** 0.45, 2.0, 11.0))
    n = int(min(ring, hold + 2.0) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    stiff = 0.00022 * (f / 220.0) ** 1.2
    for k in range(1, 26):
        fk = f * k * np.sqrt(1 + stiff * k * k)
        if fk > 7000: break
        a = k ** -1.25 * np.exp(-fk / (1300 + 2400 * vel)) * (0.35 + abs(np.sin(np.pi * k / 7.3)))
        tau = ring / 3.2 / (1 + 0.45 * (k - 1))
        env = 0.72 * np.exp(-t / (tau * 0.45)) + 0.28 * np.exp(-t / (tau * 1.5))
        p = rng.random(2) * 6.283
        out += a * env * (np.sin(2 * np.pi * fk * t + p[0]) + 0.8 * np.sin(2 * np.pi * fk * 1.0007 * t + p[1]))
    out *= 1 - np.exp(-t / (0.004 + 0.006 * (1 - vel)))
    knock = band(rng.standard_normal(int(0.09 * SR)), 90, 520) * np.exp(-np.arange(int(0.09 * SR)) / SR / 0.016)
    out[:len(knock)] += knock * 0.10
    rel = np.clip((hold + 0.5 - t) / 0.5, 0, 1) ** 1.5 if hold < ring else 1.0 # the damper comes down softly
    tail = np.minimum(1.0, (n - np.arange(n)) / (0.05 * SR))
    return out * rel * tail * vel

def pad(f, dur, bright=700.0):
    n = int((dur + 2.6) * SR)
    t = np.arange(n) / SR
    out = np.zeros((n, 2))
    for v in range(6):
        d = 2 ** ((v - 2.5) * 5.0 / 1200)
        drift = 0.0022 * np.sin(2 * np.pi * (0.11 + 0.05 * v) * t + v * 1.7) / (2 * np.pi * 0.12)
        ph = 2 * np.pi * f * d * (t + drift * 0.5) + v * 2.1
        x = sum(np.sin(ph * k) / k * np.exp(-f * k / bright) for k in range(1, 13) if f * k < 9000)
        a = (v / 5.0) * np.pi / 2
        out[:, 0] += x * np.cos(a); out[:, 1] += x * np.sin(a)
    env = np.clip(t / 1.6, 0, 1); env = env * env * (3 - 2 * env)
    end = np.clip((dur + 2.4 - t) / 2.4, 0, 1); end = end * end * (3 - 2 * end)
    return out * (env * end)[:, None] / 6

def glass(f, dur):
    n = int((dur + 2.0) * SR); t = np.arange(n) / SR
    vib = 0.6 * np.sin(2 * np.pi * 4.3 * t) * np.clip(t / 2, 0, 1)
    x = np.sin(2 * np.pi * f * t + vib) + 0.22 * np.sin(4 * np.pi * f * t + 0.4 * vib)
    env = np.sin(np.pi * np.clip(t / (dur + 2.0), 0, 1)) ** 1.4
    return x * env

def room(s, seconds=5.2, wet_hi=4200):
    n = int(seconds * SR); t = np.arange(n) / SR
    r = rng.standard_normal((n, 2))
    lo = band(r, 120, 900) * np.exp(-t / (seconds / 5.0))[:, None]
    hi = band(r, 900, wet_hi) * np.exp(-t / (seconds / 9.0))[:, None]
    ir = (lo * 1.2 + hi) * np.clip(t / 0.035, 0, 1)[:, None]
    ir /= np.sqrt((ir ** 2).sum(0))
    return np.stack([fftconvolve(s[:, c], ir[:, c])[:len(s)] for c in range(2)], 1)

def sound(name, speed=1.0):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{HERE}/audio/{name}.ogg", "-ac", "2", "-ar", str(int(SR / speed)), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(float)

def bed(name, spans, gain):
    s = sound(name); s /= np.sqrt((s ** 2).mean()) + 1e-9
    x = np.tile(s, (LONG // len(s) + 1, 1))[:LONG]
    t = np.arange(LONG) / SR / (4 * BEAT); e = np.zeros(LONG)
    for a, b, g in spans: # bars, softened 0.35 bar at both ends
        e = np.maximum(e, g * np.clip((t - a) / 0.35 + 0.5, 0, 1) * np.clip((b - t) / 0.35 + 0.5, 0, 1))
    return x * e[:, None] * gain

# --- the score: one line a bar: left hand broken chord (eighths, "." = rest), pad, bass, melody (beat, note, length, strength)
S = [
 ("D2 A2 E3 F3 A3 F3 E3 A2",  "D3 A3 E4",    "D2",  [(1, "A4", 1, .42), (2, "D5", 1, .46), (3, "E5", 1, .48)]),
 ("Bb1 F2 D3 F3 A3 F3 D3 F2", "Bb2 F3 A3 D4", "Bb1", [(0, "F5", 2.4, .55), (2.5, "D5", .5, .42), (3, "A4", 1, .44)]),
 ("A1 F2 C3 G3 A3 G3 C3 F2",  "A2 F3 C4",    "A1",  [(0, "C5", 2, .50), (2, "G4", 1, .42), (3, "A4", 1, .45)]),
 ("C2 G2 D3 E3 G3 E3 D3 G2",  "C3 G3 E4",    "C2",  [(0, "G4", 2.6, .48), (3, "E4", 1, .38)]),
 ("G1 D2 Bb2 F3 A3 F3 Bb2 D3","G2 Bb3 F4",   "G1",  [(0, "A4", 1, .44), (1, "Bb4", 1, .48), (2, "D5", 1, .54), (3, "F5", 1, .60)]),
 ("Bb1 F2 D3 F3 A3 F3 D3 F2", "Bb2 F3 D4 A4", "Bb1", [(0, "A5", 2, .64), (2, "G5", 1, .50), (3, "F5", 1, .50)]),
 ("D2 A2 D3 . E3 . A2 .",     "D3 A3 F4",    "D1",  [(0, "E5", 3, .52), (3, "D5", 1, .40)]),
 ("Bb1 F2 D3 F3 C4 F3 D3 F2", "Bb2 F3 D4",   "Bb1", [(0, "D5", 1.5, .50), (1.5, "F5", .5, .46), (2, "C6", 2, .58)]),
 ("G1 D2 Bb2 F3 A3 F3 Bb2 D2","G2 D3 Bb3 F4","G1",  [(0, "Bb5", 2, .60), (2, "A5", 1, .54), (3, "F5", 1, .50)]),
 ("F1 C2 A2 E3 G3 E3 A2 C3",  "F2 C3 A3 E4", "F1",  [(0, "G5", 2, .56), (2, "E5", 1, .48), (3, "C5", 1, .44)]),
 ("E2 C3 G3 D4 G3 D4 G3 C3",  "E3 G3 C4 D4", "C2",  [(0, "D5", 1, .46), (1, "E5", 1, .50), (2, "G5", 2, .56)]),
 ("D2 A2 E3 . . . . .",       "D3 A3 E4",    "D2",  [(0, "A4", 2, .46), (2, "E5", 1.6, .42)]),
 ("A1 . E3 . . . G3 .",       "A2 E3 G3 D4", "A1",  [(1, "D5", 2.8, .40)]),
 ("Bb1 F2 D3 A3 C4 A3 D3 F2", "Bb2 F3 A3 D4", "Bb1", [(0, "F5", 1, .50), (1, "E5", 1, .46), (2, "D5", 1, .46), (3, "A4", 1, .42)]),
 ("D2 A2 E3 A3 E4 . . .",     "D3 A3 E4 A4", "D2",  [(0, "D5", 4, .50), (2, "A5", 3, .34)]),
]

def main(out):
    dry = np.zeros((LONG, 2)); far = np.zeros((LONG, 2)); low = np.zeros((LONG, 2))
    for b, (left, chord, bass, tune) in enumerate(S):
        t0 = b * 4 * BEAT
        for i, n in enumerate(left.split()):
            if n == ".": continue
            v = (0.36 if i == 0 else 0.24 + 0.05 * (i == 4)) * (0.8 if b in (0, 12, 14) else 1.0) * rng.uniform(0.92, 1.08)
            put(dry, piano(hz(n), v, (8 - i) * BEAT / 2 + 0.3), max(0, t0 + i * BEAT / 2 + rng.normal(0, 0.007)), -0.35 + 0.06 * i)
        for at, n, l, v in tune:
            x = piano(hz(n), v, l * BEAT + 0.9)
            put(dry, x, t0 + at * BEAT + 0.012 + abs(rng.normal(0, 0.008)), 0.18, 1.15)
            put(far, x, t0 + at * BEAT + 0.012, 0.3, 0.5)
        lift = [.55, .7, .75, .75, .9, 1, .9, 1, 1.05, 1, 1, .55, .5, .9, .8][b]
        for k, n in enumerate(chord.split()):
            put(far, pad(hz(n), 4 * BEAT, 520 + 500 * lift), t0 - 0.25 if b else 0.0, 0, 0.30 * lift)
        t = np.arange(int((4 * BEAT + 0.6) * SR)) / SR; f = hz(bass); f = f * 2 if f < 40 else f
        e = np.clip(t / 0.5, 0, 1) * np.clip((4 * BEAT + 0.6 - t) / 0.6, 0, 1)
        put(low, (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t)) * e, t0, 0, 0.13 * lift)
    for bar, n, l, g in [(4, "D6", 7, .035), (5, "A6", 4, .028), (5.5, "F5", 6, .05), (7, "C6", 7, .035), (8, "D6", 7, .035), (9, "E6", 7, .032), (10, "G6", 5, .022), (13, "A6", 6, .022), (14, "E6", 4, .025)]:
        put(far, glass(hz(n), l * BEAT), bar * 4 * BEAT, 0.25 * (-1) ** int(bar), g * 2.2)
    music = band(dry, 45, 8000) * 1.05 + room(dry) * 0.55 + band(far, 110) * 0.75 + room(far) * 0.8 + low
    # the place itself, far under the music: shots at bars 0 grass 1 guards 2 street 3 pillars 4 herons 5.5 deep 7 arches 8 sword 9 bell 10 gate 11 fighters 13 above
    amb = bed("bed_grass", [(-1, 1, 1), (3, 4, .8), (8, 9, .9), (11, 13, 1.15), (13, 16, .6)], 0.016)
    amb += bed("bed_water", [(1, 2, .8), (4, 7, 1), (7, 8, .8), (10, 11, .5)], 0.014)
    amb += bed("bed_howl", [(2, 4, .7), (5.6, 7, .9), (9, 11, .8), (13, 16, .7)], 0.007)
    amb += bed("bed_night", [(-1, 1.2, .7), (11, 13, .5)], 0.005)
    spot = np.zeros((LONG, 2))
    up = 4 * 3.6 + 62 / 60.0
    for i, (w, d) in enumerate([("wings_1", .15), ("wings_3", .45), ("wings_2", .8), ("wings_3", 1.3)]):
        x = sound(w, 0.92 + 0.05 * i); put(spot, x / abs(x).max(), up + d, 0, 0.055 * (1 - 0.18 * i))
    x = sound("bell_1"); x = x / abs(x).max(); f0 = pitch(x[:, 0]); want = 440.0 * 2 ** (round(12 * np.log2(f0 / 440.0) - 0.0) / 12)
    best = min((hz(n + o) for n in ("F", "A", "C", "E") for o in "12345"), key=lambda q: abs(np.log2(q / f0)))
    x = sound("bell_1", best / f0); x /= abs(x).max(); put(spot, x, 9 * 3.6 + 0.35, 0.2, 0.10)
    n = int(1.6 * SR); t = np.arange(n) / SR # two blades leave their sheaths, soft
    sheen = band(rng.standard_normal(n), 2500, 9000) * np.clip(t / 0.10, 0, 1) * np.exp(-t / 0.10) * 0.5 + sum(np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, d in [(1174.7, .5), (1764, .35), (2637, .22), (3520, .15)]) * 0.10 * np.clip(t / 0.05, 0, 1)
    put(spot, sheen, 11 * 3.6 + 205 / 60.0, 0.0, 0.10)
    mix = music / abs(music).max() * 0.8 + amb + spot + room(spot, 3.5) * 0.6
    t = np.arange(LONG) / SR; T = LONG / SR
    e = np.clip(t / 0.5, 0, 1) * np.clip((T - t) / 2.2, 0, 1) ** 1.3
    mix = np.tanh(band(mix, 28) * e[:, None] * 1.1) / 1.1
    print("bell %.1f -> %.1f Hz, peak %.2f, rms %.3f, %.2f s" % (f0, best, abs(mix).max(), np.sqrt((mix ** 2).mean()), T))
    for b in range(15):
        c = mix[int(b * 3.6 * SR):int((b + 1) * 3.6 * SR)]; print("bar %2d rms %.1f dB peak %.2f" % (b, 20 * np.log10(np.sqrt((c ** 2).mean())), abs(c).max()))
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "pcm_s24le", out], input=mix.astype(np.float32).tobytes(), check=True)

def pitch(x):
    x = x[int(0.15 * SR):int(1.8 * SR)]; s = abs(np.fft.rfft(x * np.hanning(len(x)))); f = np.fft.rfftfreq(len(x), 1 / SR)
    s[f < 60] = 0
    return float(f[np.argmax(s)])

if __name__ == "__main__":
    main(sys.argv[1])
