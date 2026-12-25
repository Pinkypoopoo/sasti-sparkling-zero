#!/usr/bin/env python3
"""Where did a blow get lost? Follows every press on ATK in a match against a person (atk_trace.gd), over both phones, to its hit.

  python3 -I tools/atk_report.py <the person's log> <the other side's log> [--all]
Prints how many presses reached each station, every reason a press came to nothing, and with --all each press on one line."""
import collections
import re
import sys

LINE = re.compile(r"SSZ_ATK clock=(\d+) touch=(\d+) (\w+) ?(.*)")
NEAR = 2.2  # pad radii: a finger this close meant ATK


def read(path):
    run = open(path, encoding="utf-8", errors="replace").read().split("SSZ_MATCH_START ")[-1]
    return [(int(m[1]), int(m[2]), m[3], m[4].strip()) for m in LINE.finditer(run)]


def main():
    args = [a for a in sys.argv[1:] if a != "--all"]
    if len(args) != 2:
        sys.exit(__doc__)
    mine, theirs = read(args[0]), read(args[1])
    verdicts = {}
    for _, _, station, more in theirs:
        m = re.match(r"blow=(\d+) (.*)", more)
        if station == "verdict" and m:
            verdicts[int(m[1])] = m[2]
    story = collections.OrderedDict()
    for clock, no, station, more in mine:
        if no and station != "verdict":
            story.setdefault(no, []).append((clock, station, more))
    reached, lost, results, rows = collections.Counter(), collections.Counter(), collections.Counter(), []
    delay = []
    for no, steps in story.items():
        names = [s for _, s, _ in steps]
        first = steps[0]
        if first[1] != "touch" or "no match yet" in first[2]:
            continue
        off = float(re.search(r"([\d.]+) pad radii", first[2])[1])
        if "pad" not in names and off > NEAR:
            continue  # another button, the camera, walking
        reached["presses meant for ATK"] += 1
        end = ""
        sent = next(((c, m) for c, s, m in steps if s == "sent"), None)
        lift = next((m for _, s, m in steps if s == "lift"), "")
        if "pad" not in names:
            why = next((m for _, s, m in steps if s == "not_atk"), "beside the pad")
            end = "never reached ATK: " + why
        else:
            reached["taken by ATK"] += 1
            if "swing" in names:
                reached["started a swing"] += 1
            if sent:
                reached["landed and sent"] += 1
                blow = int(re.search(r"blow=(\d+)", sent[1])[1])
                told = verdicts.get(blow)
                if told is None:
                    end = "sent, but the other phone never saw it"
                else:
                    reached["arrived on the other phone"] += 1
                    results[re.split(r"[ ,:]", told)[0]] += 1
                    end = "= " + told
                delay.append(sent[0] - first[0])
            elif "dropped" in names:
                end = "lost: " + re.sub(r"[\d.]+ ms before contact", "before contact", next(m for _, s, m in steps if s == "dropped"))
            elif "nothing" in lift:
                end = "lost: " + lift[lift.index("nothing: ") + 9:]
            elif lift.startswith("HOLD"):
                end = "only a guard (held, no tap, no swipe)"
            elif not lift:
                end = "never lifted before the round ended"
            else:
                end = "lost: no station says why (%s)" % names[-1]
        if not end.startswith("="):
            lost[end] += 1
        rows.append("  touch %3d at %7.1f s: %s  %s" % (no, first[0] / 1000.0, " > ".join(names), end))
    print("ATK, press by press:")
    for name in ("presses meant for ATK", "taken by ATK", "started a swing", "landed and sent", "arrived on the other phone"):
        print("  %4d  %s" % (reached[name], name))
    print("  on the other phone: " + (", ".join("%s %d" % r for r in results.most_common()) or "nothing arrived"))
    if delay:
        delay.sort()
        print("  from the finger to the blow: typical %d ms, slowest %d ms" % (delay[len(delay) // 2], delay[-1]))
    for why, n in lost.most_common():
        print("  %4d x %s" % (n, why))
    if "--all" in sys.argv:
        print("\n".join(rows))


main()
