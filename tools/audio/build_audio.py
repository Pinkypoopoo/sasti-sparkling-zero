#!/usr/bin/env python3
"""Builds the game's sounds and music from their CC0 sources, and writes docs/AUDIO_LICENCES.md.

  python3 tools/audio/build_audio.py check  <work dir>   read every source's own page, note title, author and licence (stops on anything not CC0)
  python3 tools/audio/build_audio.py build  <work dir>   audio/sfx/*.wav and audio/music/*.ogg from <work dir>/clips/<id>.wav and <work dir>/music_src/<name>.mp3
  python3 tools/audio/build_audio.py doc                 docs/AUDIO_LICENCES.md from the two tables here and tools/audio/licences.json

The sources stay outside the repo. Needs ffmpeg and numpy.
What is done to a sound: mono, cut, short fades, a light saturation where a phone speaker could not play it (they roll off under
~250 Hz), and one loudness per set, measured the way a phone speaker weighs it. To the music: a loop on whole bars with a short
crossfade at the seam, less deep bass, one loudness.
"""
import datetime
import gzip
import html
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LICENCES = os.path.join(ROOT, "tools/audio/licences.json")
SR = 44100
AGENT = {"User-Agent": "generic-asset-licence-check/1.0"}

# set: (loudness dBFS on a phone speaker over 40 ms, what plays it, [(freesound id, from s, to s, fade out s, drive), ...])
SETS = {
    "swing": (-20.0, "swing, light", [(395368, 0.0, 0.30, 0.10, 0.0), (60007, 0.0, 0.36, 0.12, 0.0), (59995, 0.0, 0.30, 0.10, 1.5)]),
    "swing_heavy": (-18.0, "swing, heavy", [(395341, 0.0, 0.40, 0.14, 0.0), (60002, 0.0, 0.40, 0.14, 0.0), (60013, 0.0, 0.42, 0.14, 0.0)]),
    "crack": (-13.0, "contact: the crack on top", [(144890, 1.098, 1.22, 0.06, 0.0), (164472, 0.163, 0.33, 0.06, 0.0), (395423, 0.195, 0.46, 0.10, 0.0)]),
    "thud": (-13.0, "contact: the body of the blow", [(369103, 0.030, 0.26, 0.10, 1.5), (369107, 0.0, 0.22, 0.10, 1.5), (369092, 0.0, 0.24, 0.10, 1.5)]),
    "slam": (-16.0, "heavy contact, KO, breaking stone: the deep end", [(369109, 0.035, 0.40, 0.18, 4.0), (369079, 0.025, 0.42, 0.18, 4.0), (369120, 0.012, 0.36, 0.16, 4.0)]),
    "guard": (-13.0, "a blocked blow", [(386120, 0.0, 0.30, 0.16, 0.0), (386117, 0.0, 0.30, 0.16, 0.0), (386123, 0.0, 0.30, 0.16, 0.0)]),
    "parry": (-16.0, "parry, deflect, clash", [(386105, 0.0, 1.10, 0.70, 0.0), (386109, 0.0, 0.74, 0.40, 0.0), (386103, 0.0, 0.74, 0.40, 0.0)]),
    "dash": (-18.0, "dash, vanish, wall run", [(425704, 0.090, 0.42, 0.14, 0.0), (402260, 0.030, 0.36, 0.14, 0.0), (402262, 0.040, 0.36, 0.12, 0.0)]),
    "cast": (-13.0, "spell release", [(386379, 0.0, 0.40, 0.25, 1.5), (386163, 0.0, 0.70, 0.40, 1.5), (386165, 0.0, 0.60, 0.35, 1.5)]),
    "flare": (-24.0, "spell release: the hiss behind it", [(398448, 0.050, 0.65, 0.35, 0.0)]),
    "ko": (-11.0, "KO", [(388329, 0.020, 2.00, 1.20, 1.5), (430977, 0.075, 2.20, 1.20, 2.0), (394128, 0.0, 1.20, 0.60, 4.0)]),
    "break": (-14.0, "guard shattered, posture broken", [(127543, 0.070, 0.60, 0.20, 0.0), (389804, 0.300, 0.90, 0.25, 0.0), (417296, 0.110, 0.80, 0.25, 0.0)]),
    "tap": (-22.0, "menu tap", [(406273, 0.0, 0.10, 0.06, 0.0), (406275, 0.0, 0.10, 0.06, 0.0), (406277, 0.0, 0.10, 0.06, 0.0)]),
}

# Layers made by tools/audio/make_blows.py out of sines and noise: ours, given away like the rest.
MADE = {"flesh": ("contact on a face: the cheek that gives", 3), "drop": ("heavy contact: the weight behind it", 3)}

# track: (source, where it plays, title, author, page, file, first bar, bars, seconds per bar, crossfade s, how long pads ring on over the seam s)
MUSIC = {
    "ink_cathedral": ("ancient_rite", "Ink Cathedral", "Ancient Rite", "Kevin MacLeod", "https://web.archive.org/web/20231208221111/https://freepd.com/epic.php",
                      "https://web.archive.org/web/20200518205035/https://freepd.com/music/Ancient%20Rite.mp3", 3, 24, 60 / 70 * 4, 0.12, 2.8),
    "megastructure": ("industrial_matter", "Megastructure", "Industrial Matter", "Kevin MacLeod", "https://web.archive.org/web/20151012010649/http://freepd.com:80/Electronic/Industrial%20Matter",
                      "https://web.archive.org/web/20220306212417/https://freepd.com/Page2/music/Industrial%20Matter.mp3", 8, 48, 2.0, 0.06, 0.25),
    "gothic_eclipse": ("evil_incoming", "Gothic Eclipse", "Evil Incoming", "Kevin MacLeod", "https://web.archive.org/web/20151114001801/http://freepd.com:80/Cinematic/Evil%20Incoming",
                       "https://web.archive.org/web/20190403163151/https://freepd.com/music/Evil%20Incoming.mp3", 7, 32, 60 / 66 * 4, 0.08, 0.8),
    "menu": ("night_vigil", "main menu", "Night Vigil", "Kevin MacLeod", "https://web.archive.org/web/20231208221111/https://freepd.com/epic.php",
             "https://web.archive.org/web/20200526083000/https://freepd.com/music/Night%20Vigil.mp3", 0, 0, 0.0, 4.0, 4.0),
}
MUSIC_DB = -22.5


def load(path, channels=1):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", str(channels), "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    a = np.frombuffer(raw, np.float32).astype(np.float64)
    return a.reshape(-1, channels) if channels > 1 else a


def tilt(x, curve):
    """Filters by a gain curve over frequency, along the first axis."""
    n = len(x)
    f = np.fft.rfftfreq(2 * n, 1 / SR)
    g = curve(np.maximum(f, 1.0))
    if x.ndim == 2:
        g = g[:, None]
    return np.fft.irfft(np.fft.rfft(x, 2 * n, axis=0) * g, 2 * n, axis=0)[:n]


def phone(x):
    return tilt(x, lambda f: 1 / np.sqrt(1 + (250 / f) ** 4) / np.sqrt(1 + (f / 10000) ** 4))


def loudness(x):
    n = int(0.04 * SR)
    y = phone(x) ** 2
    if len(y) <= n:
        return 10 * np.log10(y.mean() + 1e-12)
    c = np.cumsum(np.concatenate([[0], y]))
    return 10 * np.log10(((c[n:] - c[:-n]) / n).max() + 1e-12)


def fit(x, target):
    """Brings a sound to its set's loudness; where the peak would clip, a soft knee takes it."""
    for _ in range(12):
        x = x * 10 ** ((target - loudness(x)) / 20)
        over = np.abs(x) > 0.7
        x = np.where(over, np.sign(x) * (0.7 + 0.25 * np.tanh((np.abs(x) - 0.7) / 0.25)), x)
        if abs(loudness(x) - target) < 0.2:
            break
    return x


def build_sfx(work):
    out = os.path.join(ROOT, "audio/sfx")
    os.makedirs(out, exist_ok=True)
    for name, (target, _where, takes) in SETS.items():
        for i, (cid, t0, t1, fade, drive) in enumerate(takes):
            x = load(f"{work}/clips/{cid}.wav")[int(t0 * SR):int(t1 * SR)]
            x = tilt(x, lambda f: 1 / np.sqrt(1 + (45 / f) ** 4))
            x = x / np.abs(x).max()
            if drive > 0:
                x = np.tanh(drive * x) / np.tanh(drive)
            n = int(0.001 * SR)
            x[:n] *= np.linspace(0, 1, n)
            n = min(len(x), int(fade * SR))
            x[-n:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, n))
            x = fit(x, target)
            path = f"{out}/{name}_{i + 1}.wav"
            pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact", path], input=pcm, check=True)
            print("%-16s %-8d %.2f s  peak %.2f  phone %.1f dB" % (os.path.basename(path), cid, len(x) / SR, np.abs(x).max(), loudness(x)))


def seam_search(a, lo, hi, length, x):
    """For music without a beat: the two moments, `length` or more seconds apart, that sound most alike."""
    mono = a.mean(1)
    hop, n = 2205, 4096
    frames = np.lib.stride_tricks.sliding_window_view(mono, n)[::hop] * np.hanning(n)
    f = np.fft.rfftfreq(n, 1 / SR)
    mag = np.abs(np.fft.rfft(frames))
    edges = np.geomspace(60, 9000, 41)
    b = np.log(np.stack([mag[:, (f >= p) & (f < q)].sum(1) + 1e-2 for p, q in zip(edges[:-1], edges[1:])], 1))
    w = int(x * SR / hop)
    best = (1e9, 0, 0)
    for s in range(int(lo * SR / hop), int((hi - length) * SR / hop), 4):
        for e in range(s + int(length * SR / hop), int(hi * SR / hop) - w, 4):
            d = np.abs(b[s:s + w] - b[e:e + w]).mean()
            if d < best[0]:
                best = (d, s * hop / SR, e * hop / SR)
    return best


def build_music(work):
    out = os.path.join(ROOT, "audio/music")
    os.makedirs(out, exist_ok=True)
    for name, (src, _where, _t, _a, _p, _f, first, bars, bar, x, ring) in MUSIC.items():
        a = load(f"{work}/music_src/{src}.mp3", 2)
        if bars:
            s, e = first * bar, (first + bars) * bar
        else:
            d, s, e = seam_search(a, 74.0, 205.0, 95.0, x)
            print("   seam %.2f s and %.2f s, distance %.3f" % (s, e, d))
        i, j, n, m = int(round(s * SR)), int(round(e * SR)), int(x * SR), int(ring * SR)
        loop = a[i:j].copy()
        # What follows the end runs out under the start: the deep end over the short crossfade (no doubled drum), the pads longer.
        k = np.linspace(0, np.pi / 2, n)[:, None]
        gone, come = np.zeros((m, 1)), np.ones((m, 1))
        gone[:n], come[:n] = np.cos(k), np.sin(k)
        tail = a[j:j + m]
        pads = tilt(tail, lambda f: 1 / np.sqrt(1 + (300 / f) ** 6))
        loop[:m] = a[i:i + m] * come + (tail - pads) * gone + pads * np.cos(np.linspace(0, np.pi / 2, m))[:, None]
        wrapped = np.vstack([loop[-SR:], loop, loop[:SR]])  # filter it as a loop
        tmp = f"{work}/{name}.f32"
        inp = ["-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", tmp]
        wrapped = tilt(wrapped, lambda f: 1 / np.sqrt(1 + (38 / f) ** 4) * 10 ** (-6.0 / 20 / (1 + (f / 170) ** 2)))
        loop = wrapped[SR:SR + len(loop)]
        loop.astype("<f4").tofile(tmp)
        log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", *inp, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
        lufs = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
        # Level halfway between what headphones and what a phone speaker (nothing under ~250 Hz) makes of the track.
        small = 10 * np.log10((phone(loop.mean(1)) ** 2).mean())
        gain = min(MUSIC_DB - 0.5 * (lufs + small), -20 * np.log10(np.abs(loop).max()) - 0.5)
        (loop * 10 ** (gain / 20)).astype("<f4").tofile(tmp)
        path = f"{out}/{name}.ogg"
        subprocess.run(["ffmpeg", "-v", "error", "-y", *inp, "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "2", path], check=True)
        os.remove(tmp)
        print("%-20s %.2f s from %.2f s, %.1f LUFS -> %.1f, on a phone speaker %.1f dB, %d KB" % (os.path.basename(path), len(loop) / SR, s, lufs, lufs + gain, small + gain, os.path.getsize(path) // 1024))


def page_text(url):
    raw = urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=90).read()
    if raw[:2] == b"\x1f\x8b":
        raw = gzip.decompress(raw)
    return raw.decode("utf-8", "replace")


def check(_work):
    found = json.load(open(LICENCES)) if os.path.exists(LICENCES) else {}
    ids = sorted({t[0] for s in SETS.values() for t in s[2]})
    for cid in ids:
        if str(cid) in found:
            continue
        s = page_text(f"https://freesound.org/s/{cid}/")
        title = html.unescape(re.search(r"<title>Freesound - (.*?)</title>", s, re.S).group(1))
        name, _, author = title.rpartition(" by ")
        kinds = sorted(set(re.findall(r"https?://creativecommons\.org/([a-z0-9/.+-]+)", s)))
        if kinds != ["publicdomain/zero/1.0/"] or "Creative Commons 0" not in html.unescape(re.sub(r"<[^>]+>", " ", s)):
            sys.exit(f"{cid} {title}: not CC0 on its page ({kinds})")
        found[str(cid)] = {"title": name, "author": author, "page": f"https://freesound.org/s/{cid}/", "licence": "CC0 1.0", "read": datetime.date.today().isoformat()}
        print(cid, "|", name, "|", author)
        json.dump(found, open(LICENCES, "w"), indent=1, sort_keys=True, ensure_ascii=False)
        time.sleep(4)
    print(len(found), "of", len(ids), "pages read, all CC0")


def doc():
    found = json.load(open(LICENCES))
    rows = ["# Audio licences", "",
            "Everything under `audio/` is CC0 1.0 (public domain dedication): free to use, change and sell, no credit owed. Credit is given here anyway.",
            "Nothing comes from a game, a film or an anime. Built by `tools/audio/build_audio.py` (cuts, fades, loudness; the sources are not in the repo).", "",
            "## Sound effects", "",
            "Each licence was read on the sound's own page (link) on the date in the last column. The files themselves are the copies in FSD50K, the research set",
            "that Freesound's makers publish (https://zenodo.org/records/4060432, file by file at https://huggingface.co/datasets/Fhrozen/FSD50k); its own",
            "licence list says CC0 for each of these clips too.", "",
            "| file (`audio/sfx/`) | used for | original | author | page | licence | read |", "|---|---|---|---|---|---|---|"]
    for name, (_l, where, takes) in SETS.items():
        for i, t in enumerate(takes):
            d = found[str(t[0])]
            rows.append("| %s_%d.wav | %s | %s | %s | %s | %s | %s |" % (name, i + 1, where, d["title"].replace("|", "/"), d["author"], d["page"], d["licence"], d["read"]))
    for name, (where, count) in MADE.items():
        for i in range(count):
            rows.append("| %s_%d.wav | %s | made for this game from sines and noise | tools/audio/make_blows.py | nobody else's sound in it | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | |" % (name, i + 1, where))
    rows += ["", "## Music", "",
             "From FreePD.com, a site that gave away music under CC0 until it closed in 2025; the pages and files are the Internet Archive's copies. The site's",
             "licence line: \"FreePD.com - 100% Free Music - Free for Commercial Use, Free Of Royalties, Free Of Attribution, Creative Commons 0\"",
             "(https://web.archive.org/web/20190331192519/https://freepd.com/legal.php). Looped on whole bars, less deep bass, one loudness.", "",
             "| file (`audio/music/`) | plays in | original | author | its page | file taken | licence |", "|---|---|---|---|---|---|---|"]
    for name, (_s, where, title, author, page, link, *_r) in MUSIC.items():
        rows.append("| %s.ogg | %s | %s | %s | %s | %s | CC0 1.0 |" % (name, where, title, author, page, link))
    rows += ["", "Sounds that are still generated by the game itself (no file, no licence): boss awakening, unblockable warning, posture-break and finisher tones,",
             "gates, wall kick, cast hum, the Ink Cut crack, the aura chime, block placing.", ""]
    open(os.path.join(ROOT, "docs/AUDIO_LICENCES.md"), "w").write("\n".join(rows))
    print("docs/AUDIO_LICENCES.md written")


if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    if what == "check":
        check(sys.argv[2] if len(sys.argv) > 2 else "")
    elif what in ("build", "sfx", "music"):
        if what != "music":
            build_sfx(sys.argv[2])
        if what != "sfx":
            build_music(sys.argv[2])
    elif what == "doc":
        doc()
    else:
        sys.exit(__doc__)
