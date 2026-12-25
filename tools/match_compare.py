#!/usr/bin/env python3
"""Do two phones agree on the match they played? Lays the two logs of auto_pvp.gd (relay=...) over each other.

  python3 -I tools/match_compare.py <host log> <joiner log> [--code TWOBOTS]

The two clocks are matched by the packets themselves (each log line carries both clocks and the ping), never by the time of day.
Exit 0 = MATCH_AGREES. Limits: LIMITS below."""
import json
import re
import statistics
import sys

WRAP = 1000000  # CLOCK_WRAP_MS in flame_p5_pvp.gd
LIMITS = {
    "position_m": 0.35,       # typical distance between a fighter and his picture on the other screen, the way there taken out
    "health_share": 0.9,      # of the time both show the same health (within 2 %), the way there taken out
    "health_apart_ms": 500,   # a blow shows on one screen first; longer than this is a disagreement
    "ko_apart_ms": 700,       # the two KOs of one round
}
LINE = re.compile(r"SSZ_MATCH t=(\S+) clock=(\d+) peer=(-?\d+) me=(\S+) rival=(\S+) hp=(\S+) his=(\S+) round=(\d+) state=(\w+) ping=(-?\d+) in=(\d+) out=(\d+) cuts=(\d+) fps=(\d+)")


def read(path, code):
    """The last run in this log (with this room code, if one is given)."""
    text = open(path, encoding="utf-8", errors="replace").read()
    runs = re.split(r"(?=SSZ_MATCH_START )", text)
    runs = [r for r in runs if r.startswith("SSZ_MATCH_START ") and (not code or "code=%s " % code in r.split("\n", 1)[0])]
    if not runs:
        sys.exit("MATCH_UNREADABLE: %s holds no match%s" % (path, " with code " + code if code else ""))
    run = runs[-1]
    rows = []
    for m in LINE.finditer(run):
        rows.append({
            "t": float(m[1]), "clock": int(m[2]), "peer": int(m[3]),
            "me": tuple(float(v) for v in m[4].split(",")), "rival": tuple(float(v) for v in m[5].split(",")),
            "hp": float(m[6]), "his": float(m[7]), "round": int(m[8]), "state": m[9], "ping": int(m[10]), "fps": int(m[14]),
        })
    done = re.search(r"SSZ_MATCH_DONE (\{.*\})", run)
    return rows, json.loads(done[1]) if done else None


def offset(rows):
    """The other side's clock minus this one's, from the quickest packets (a slow one says less)."""
    known = sorted((r for r in rows if r["peer"] >= 0 and r["ping"] >= 0), key=lambda r: r["ping"])
    if not known:
        return None
    best = known[: max(5, len(known) // 5)]
    first = (best[0]["peer"] + best[0]["ping"] / 2 - best[0]["clock"]) % WRAP
    near = [((r["peer"] + r["ping"] / 2 - r["clock"] - first + WRAP / 2) % WRAP) - WRAP / 2 for r in best]
    return (first + statistics.median(near)) % WRAP


def at(rows, clock, key):
    """What this side logged at that moment of its own clock (between two lines: in between)."""
    lo, hi = 0, len(rows) - 1
    if hi < 1 or clock < rows[0]["clock"] or clock > rows[-1]["clock"]:
        return None
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if rows[mid]["clock"] <= clock:
            lo = mid
        else:
            hi = mid
    a, b = rows[lo], rows[hi]
    if a["state"] != "ACTIVE" or b["state"] != "ACTIVE" or a["round"] != b["round"] or b["clock"] - a["clock"] > 400:
        return None
    k = (clock - a["clock"]) / max(1, b["clock"] - a["clock"])
    if key == "hp":
        return (a["hp"], b["hp"]), a["round"]
    return tuple(p + (q - p) * k for p, q in zip(a[key], b[key])), a["round"]


def far(a, b):
    return sum((p - q) ** 2 for p, q in zip(a, b)) ** 0.5


def shift(rows, by):
    """These rows on the other side's clock, whole wraps taken out."""
    return [dict(r, clock=r["clock"] + by) for r in rows]


def pictures(screen, owner, late):
    """Distance between the fighter on this screen and where his owner had him `late` ms before."""
    out = []
    for r in screen:
        if r["state"] != "ACTIVE":
            continue
        true = at(owner, r["clock"] - late, "me")
        if true and true[1] == r["round"]:
            out.append(far(r["rival"], true[0]))
    return out


def same_health(screen, owner, late):
    ok = n = 0
    longest = since = 0
    for r in screen:
        if r["state"] != "ACTIVE":
            continue
        true = at(owner, r["clock"] - late, "hp")
        if not true or true[1] != r["round"]:
            continue
        n += 1
        if min(true[0]) - 0.02 <= r["his"] <= max(true[0]) + 0.02:
            ok += 1
            since = 0
        else:
            since = since or r["clock"]
            longest = max(longest, r["clock"] - since + 100)
    return ok, n, longest


def main():
    args = sys.argv[1:]
    code = ""
    if "--code" in args:
        i = args.index("--code")
        code = args[i + 1]
        del args[i:i + 2]
    if len(args) != 2:
        sys.exit(__doc__)
    a, done_a = read(args[0], code)
    b, done_b = read(args[1], code)
    wrong = []
    names = ["host", "joiner"]
    for name, rows, done in (("host", a, done_a), ("joiner", b, done_b)):
        if not rows:
            sys.exit("MATCH_UNREADABLE: the %s never got into the match%s" % (name, ": " + done["why"] if done else ""))
        if done is None:
            wrong.append("the %s's log stops in the middle" % name)
        elif not done["ok"]:
            wrong.append("the %s did not finish: %s" % (name, done["why"]))

    ab, ba = offset(a), offset(b)
    if ab is None or ba is None:
        sys.exit("MATCH_UNREADABLE: no ping in a log (is one of the games older?)")
    slack = (ab + ba + WRAP / 2) % WRAP - WRAP / 2  # the two answers must cancel out
    ab = (ab - slack / 2) % WRAP
    # The joiner's rows on the host's clock. The logs run for minutes, a wrap is 16: the starts are closer than half a wrap.
    by = -ab
    while by + b[0]["clock"] - a[0]["clock"] > WRAP / 2:
        by -= WRAP
    while by + b[0]["clock"] - a[0]["clock"] < -WRAP / 2:
        by += WRAP
    b = shift(b, by)
    print("clocks matched to %.0f ms" % abs(slack / 2))

    for screen, owner, who, whose in ((a, b, "host", "joiner"), (b, a, "joiner", "host")):
        now = pictures(screen, owner, 0)
        if len(now) < 20:
            wrong.append("too little of the fight is in both logs")
            continue
        late = min(range(0, 420, 20), key=lambda ms: statistics.median(pictures(screen, owner, ms) or [9e9]))
        fixed = sorted(pictures(screen, owner, late))
        ok, n, longest = same_health(screen, owner, late)
        print("the %s on the %s's screen: %d ms late; %.2f m from the real place at the same moment, %.2f m with the way taken out (95 of 100 under %.2f m); health the same %.1f %% of the time, never apart for longer than %d ms"
              % (whose, who, late, statistics.median(now), statistics.median(fixed), fixed[len(fixed) * 95 // 100], 100.0 * ok / max(1, n), longest))
        if statistics.median(fixed) > LIMITS["position_m"]:
            wrong.append("the %s sees the %s in the wrong place" % (who, whose))
        if ok < n * LIMITS["health_share"] or longest > LIMITS["health_apart_ms"]:
            wrong.append("the %s shows a wrong health for the %s" % (who, whose))

    if done_a and done_b:
        ra, rb = done_a["rounds"], done_b["rounds"]
        if len(ra) != len(rb) or not ra:
            wrong.append("KOs: %d for the host, %d for the joiner" % (len(ra), len(rb)))
        for x, y in zip(ra, rb):
            apart = abs(x["clock"] - (y["clock"] + by))
            agree = x["round"] == y["round"] and x["won"] != y["won"]
            print("round %d: %s; the %s wins with %.0f %% health left (%.0f %% on the other screen), the two KOs %.0f ms apart"
                  % (x["round"] + 1, "both agree" if agree else "THEY DISAGREE", "host" if x["won"] else "joiner",
                     100 * max(x["hp"], x["his"]), 100 * max(y["hp"], y["his"]), apart))
            if not agree:
                wrong.append("round %d has two results" % (x["round"] + 1))
            if apart > LIMITS["ko_apart_ms"]:
                wrong.append("the KOs of round %d are %.0f ms apart" % (x["round"] + 1, apart))
            if abs(max(x["hp"], x["his"]) - max(y["hp"], y["his"])) > 0.02:
                wrong.append("round %d ends with different health" % (x["round"] + 1))
        for name, d, other in zip(names, (done_a, done_b), (done_b, done_a)):
            p = d["ping_ms"]
            print("%s (%s, %s, fighter %d): ping %s ms, slow %s, worst %s; packets %d in of %d sent; longest silence %d ms; line cut %d times, match lost %d times; script errors %d; lowest fps %d; hits taken %d %s"
                  % (name, d["model"], d["play"], d["fighter"], p.get("typical"), p.get("slow"), p.get("worst"), d["packets_in"], other["packets_out"], d["longest_silence_ms"],
                     d["line_cuts"], d["links_lost"], d["errors"], d["fps_low"], d["hits_taken"], json.dumps(d["bot"]) if d["bot"] else ""))
            for text in d["error_texts"]:
                print("   error: " + text[:220])
            if d["errors"]:
                wrong.append("%d script errors on the %s's side" % (d["errors"], name))
            if d["links_lost"]:
                wrong.append("the match was lost %d times on the %s's side" % (d["links_lost"], name))
    if wrong:
        print("MATCH_DIFFERS: " + "; ".join(wrong))
        sys.exit(1)
    print("MATCH_AGREES")


main()
