"""Win table from tools/bot_fights.sh: a pairing's rate = mean of (row fighter wins as the bot) and (row fighter wins as the rival)."""
import json
import sys

raw, stats = open(sys.argv[1]).read().split("\n"), json.load(open(sys.argv[2]))["fighters"]
win, n, sec = {}, {}, []
for line in raw:
    p = line.split()
    if len(p) >= 9:
        win[p[1], p[2]] = float(p[4]) / float(p[6])
        n[p[1], p[2]] = int(p[6])
        sec.append(float(p[8]))
slots = list(stats)
name = {s: stats[s]["name"] for s in slots}
print("%-14s" % "row beats col" + "".join("%9s" % name[s][:8] for s in slots) + "     mean")
bad = 0
for a in slots:
    row, vals = "%-14s" % name[a], []
    for b in slots:
        if a == b or (a, b) not in win or (b, a) not in win:
            row += "%9s" % "-"
            continue
        r = 50.0 * (win[a, b] + 1.0 - win[b, a])
        vals.append(r)
        bad += not 45.0 <= r <= 55.0
        row += "%8.1f%%" % r
    print(row + "%8.1f%%" % (sum(vals) / max(1, len(vals))))
mirror = [win[s, s] for s in slots if (s, s) in win]
print("bot side wins %.1f%% (mirror %.1f%%), %d fights per side, %.1f s each, pairings outside 45-55%%: %d of %d" % (
    100 * sum(win.values()) / max(1, len(win)), 100 * sum(mirror) / max(1, len(mirror)), max(n.values(), default=0),
    sum(sec) / max(1, len(sec)), bad // 2, len(slots) * (len(slots) - 1) // 2))
