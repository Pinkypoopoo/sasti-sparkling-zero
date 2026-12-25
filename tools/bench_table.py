#!/usr/bin/env python3
"""One table over several benches: rows are the settings (runs with the same label are averaged), columns the arenas.

  python3 tools/bench_table.py bench/M2101K6P/<date>_<label>.json ...
The label is what follows the date and time in the file name. Under the table: what each setting costs per arena against the first one
measured in the same view (first and third person are never compared with each other), and the phone's battery and heat before and
after every run. Takes the files of remote_bench.sh and those the game saves when the benchmark is started by hand.
"""
import json
import os
import re
import sys

ARENAS = ["INK_CATHEDRAL", "BLAME_MEGASTRUC", "GOTHIC_ECLIPSE"]


def mean(values):
    values = list(values)
    return sum(values) / len(values) if values else 0.0


def view_of(runs):
    share = mean(r.get("fpp_pct", 100.0) for run in runs for r in run.values())
    return "first person" if share > 95.0 else "third person" if share < 5.0 else "mixed views"


def main():
    groups, phones = {}, []
    for path in sys.argv[1:]:
        found = re.match(r"\d{4}-\d\d-\d\d_\d{4}_?(.*)$", os.path.splitext(os.path.basename(path))[0])
        label = (found.group(1) if found else "") or "run"
        with open(path, encoding="utf-8") as handle:
            report = json.load(handle)
        result = report.get("result", report)  # a run started by hand in the game is saved without the wrapper of remote_bench.sh
        groups.setdefault(label, []).append({r["region"]: r for r in result["regions"] if not r.get("feature")})
        if "phone" in report:
            phones.append((label, report["phone"]))
    if not groups:
        sys.exit("no result files given")
    views = {label: view_of(runs) for label, runs in groups.items()}
    firsts = {}
    for label in groups:
        firsts.setdefault(views[label], label)
    print("| setting (runs) | view | " + " | ".join("%s avg / 1%% low / GPU ms" % a for a in ARENAS) + " | mean avg | against | worst ms | late frames |")
    print("|---|" + "---|" * (len(ARENAS) + 5))
    fps_of, mean_of = {}, {}
    for label, runs in groups.items():
        cells = []
        for arena in ARENAS:
            rows = [r[arena] for r in runs if arena in r]
            fps_of[label, arena] = mean(r["avg_fps"] for r in rows) if rows else None
            cells.append("%.1f / %.1f / %.1f" % (fps_of[label, arena], mean(r["low1_fps"] for r in rows), mean(r["gpu_ms"] for r in rows)) if rows else "-")
        every = [r for run in runs for r in run.values()]
        mean_of[label] = mean(r["avg_fps"] for r in every)
        first = firsts[views[label]]
        against = "-" if first == label else "%s %+.1f fps" % (first, mean_of[label] - mean_of[first])
        print("| %s (%d) | %s | %s | %.1f | %s | %.0f | %.1f%% |" % (label, len(runs), views[label], " | ".join(cells), mean_of[label], against, max(r["worst_ms"] for r in every), mean(r.get("late_pct", 0.0) for r in every)))
    for label in groups:
        first = firsts[views[label]]
        deltas = [(a, fps_of[label, a] - fps_of[first, a]) for a in ARENAS if fps_of[label, a] is not None and fps_of[first, a] is not None]
        if label != first and deltas:
            print("%s against %s: %s; worst arena %+.1f fps" % (label, first, ", ".join("%s %+.1f" % d for d in deltas), min(d for _, d in deltas)))
    # How far two runs of the same setting lie apart: a difference smaller than this says nothing.
    spread = [abs(runs[0][a]["avg_fps"] - runs[1][a]["avg_fps"]) for runs in groups.values() if len(runs) == 2 for a in ARENAS if a in runs[0] and a in runs[1]]
    if spread:
        print("two runs of the same setting differ by up to %.1f fps (%.1f on average)" % (max(spread), mean(spread)))
    for label, phone in phones:
        print("  %-18s before %s  |  after %s" % (label, phone.get("before", "?"), phone.get("after", "?")))


if __name__ == "__main__":
    main()
