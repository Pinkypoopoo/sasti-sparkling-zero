#!/usr/bin/env python3
"""One table over several remote benches: rows are the settings (runs with the same label are averaged), columns the arenas.

  python3 tools/bench_table.py bench/M2101K6P/<date>_<label>.json ...
The label is what follows the date and time in the file name.
"""
import json
import os
import re
import sys

ARENAS = ["INK_CATHEDRAL", "BLAME_MEGASTRUC", "GOTHIC_ECLIPSE"]


def mean(values):
    values = list(values)
    return sum(values) / len(values) if values else 0.0


def main():
    groups = {}
    for path in sys.argv[1:]:
        found = re.match(r"\d{4}-\d\d-\d\d_\d{4}_?(.*)$", os.path.splitext(os.path.basename(path))[0])
        label = (found.group(1) if found else "") or "run"
        with open(path, encoding="utf-8") as handle:
            result = json.load(handle)["result"]
        groups.setdefault(label, []).append({r["region"]: r for r in result["regions"] if not r.get("feature")})
    if not groups:
        sys.exit("no result files given")
    first = next(iter(groups))
    print("| setting (runs) | " + " | ".join("%s avg / 1%% low / GPU ms" % a for a in ARENAS) + " | mean avg | against %s | worst ms | late frames |" % first)
    print("|---|" + "---|" * (len(ARENAS) + 4))
    base = None
    for label, runs in groups.items():
        cells = []
        for arena in ARENAS:
            rows = [r[arena] for r in runs if arena in r]
            cells.append("%.1f / %.1f / %.1f" % (mean(r["avg_fps"] for r in rows), mean(r["low1_fps"] for r in rows), mean(r["gpu_ms"] for r in rows)) if rows else "-")
        every = [r for run in runs for r in run.values()]
        fps = mean(r["avg_fps"] for r in every)
        base = fps if base is None else base
        print("| %s (%d) | %s | %.1f | %+.1f fps | %.0f | %.1f%% |" % (label, len(runs), " | ".join(cells), fps, fps - base, max(r["worst_ms"] for r in every), mean(r.get("late_pct", 0.0) for r in every)))


if __name__ == "__main__":
    main()
