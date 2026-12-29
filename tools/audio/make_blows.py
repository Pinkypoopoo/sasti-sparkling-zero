#!/usr/bin/env python3
"""The two layers of a blow that no recording gave: "flesh" (a cheek that gives: a dull knock at 130 to 340 Hz with a short wet edge) and "drop" (a short
tone that falls, the weight behind a heavy one). Made from sines and noise, nobody else's sound in them.

  python3 tools/audio/make_blows.py            writes audio/sfx/flesh_*.wav and drop_*.wav
  python3 tools/audio/make_blows.py measure    mixes the cues of sound_bank.gd as the game does and prints what is in them: bands, how fast they are over, the peak
"""
import os
import re
import sys
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SFX = os.path.join(ROOT, "audio/sfx")
SR = 44100


def write(name, x, peak):
    x = x / np.abs(x).max() * peak
    with wave.open(os.path.join(SFX, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def band(x, lo, hi):
    f = np.fft.rfftfreq(2 * len(x), 1 / SR)
    g = 1 / np.sqrt(1 + (lo / np.maximum(f, 1)) ** 6) / np.sqrt(1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x, 2 * len(x)) * g, 2 * len(x))[: len(x)]


def ends(x, fade=0.012):
    n = int(0.0006 * SR)
    x[:n] *= np.linspace(0, 1, n)
    n = int(fade * SR)
    x[-n:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, n))
    return x


def flesh(seed, top, low, length):
    rng = np.random.default_rng(seed)
    t = np.arange(int(length * SR)) / SR
    pitch = low + (top - low) * np.exp(-t / 0.012)
    knock = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * np.exp(-t / 0.030)
    skin = band(rng.standard_normal(len(t)), 220, 900) * np.exp(-t / 0.014) * 1.3
    slap = band(rng.standard_normal(len(t)), 900, 2600) * np.exp(-t / 0.005) * 0.5
    return ends(np.tanh(1.8 * (knock + skin + slap)))


def drop(top, low, length):
    t = np.arange(int(length * SR)) / SR
    pitch = low + (top - low) * np.exp(-t / 0.035)
    x = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * np.exp(-t / 0.060)
    return ends(np.tanh(2.6 * x), 0.03)  # the overtones let a phone play it too


def build():
    for i, (seed, top, low, length) in enumerate([(11, 380, 165, 0.085), (12, 340, 150, 0.090), (13, 420, 180, 0.075)]):
        write("flesh_%d" % (i + 1), flesh(seed, top, low, length), 0.80)
    for i, (top, low, length) in enumerate([(92, 45, 0.14), (100, 48, 0.13), (86, 43, 0.14)]):
        write("drop_%d" % (i + 1), drop(top, low, length), 0.80)


def read(name):
    with wave.open(os.path.join(SFX, name + ".wav"), "rb") as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768


def measure():
    text = open(os.path.join(ROOT, "sound_bank.gd")).read()
    for cue in re.findall(r'"((?:punch|guard|parry|slash)\w*)": \[', text):
        parts = re.findall(r'\["(\w+)", (-?[\d.]+), ([\d.]+)\]', re.search(r'"%s": \[(.*)\]' % cue, text).group(1))
        mix = np.zeros(SR)
        for name, db, pitch in parts:
            x = read(name + "_1")
            x = np.interp(np.arange(0, len(x) - 1, float(pitch)), np.arange(len(x)), x) * 10 ** (float(db) / 20)
            mix[: len(x)] += x[:SR]
        e = np.cumsum(mix**2)
        f = np.fft.rfftfreq(SR, 1 / SR)
        p = np.abs(np.fft.rfft(mix)) ** 2
        share = lambda lo, hi: 100 * p[(f >= lo) & (f < hi)].sum() / p.sum()
        print("%-20s 90 %% over after %3d ms, peak %.2f, under 120 Hz %2d %%, 120 to 400 Hz %2d %%, 400 to 2000 Hz %2d %%, above %2d %%"
              % (cue, 1000 * np.searchsorted(e, 0.9 * e[-1]) / SR, np.abs(mix).max(), share(0, 120), share(120, 400), share(400, 2000), share(2000, 22050)))


if __name__ == "__main__":
    measure() if sys.argv[1:] == ["measure"] else build()
