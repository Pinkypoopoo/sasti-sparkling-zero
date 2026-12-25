#!/usr/bin/env python3
"""Why the slowest frames of a benchmark were slow (perf_hud.gd keeps twenty per arena and pass, each taken apart).

  python3 -I tools/stutter_report.py bench/<device>/<file>.json [--frames N]
Every slow frame is blamed on the piece that took longest over its usual time (render, script, physics...), and for scripts on the part
of our code. Per arena and pass: the causes by the time they cost, what happened in those frames, and what the 1 % low would be without
each. `--frames N` also lists the N slowest frames one by one."""
import collections
import json
import sys

PIECES = ["wait", "physics script", "physics engine", "script", "ui", "render"]
# Which piece the timed parts of our own code belong to.
OF_PIECE = {"player physics": "physics script", "combat and rival physics": "physics script", "HUD drawing": "ui"}
MEANS = {
    "wait": "waiting for the screen, the frame limit or Android",
    "physics script": "our code in the physics steps",
    "physics engine": "the physics engine",
    "script": "our code and the animation players",
    "ui": "drawing the 2D parts",
    "render": "handing the picture to the graphics chip and waiting for it",
}


def blame(frame, typical, parts):
    """(cause, milliseconds over the usual)"""
    over = {p: frame.get(p, 0.0) - typical.get(p, 0.0) for p in PIECES}
    piece = max(over, key=over.get)
    if piece == "render" and frame.get("gpu", 0.0) > 0.7 * frame["ms"]:
        return "graphics chip busy", over[piece]
    if frame["ticks"] >= 3 and piece in ("physics script", "physics engine"):
        return "physics catching up (%s)" % piece, over[piece]
    mine = {n: v - parts.get(n, 0.0) for n, v in frame["parts"].items() if OF_PIECE.get(n, "script") == piece}
    if mine:
        top = max(mine, key=mine.get)
        if mine[top] > 0.4 * over[piece]:
            return "%s: %s" % (piece, top), over[piece]
    return piece, over[piece]


def low1(row, spared=None):
    """1 % low from the kept frames; `spared` = {index: ms taken off}."""
    n = max(1, int(row["frames"]) // 100)
    times = sorted((f["ms"] - (spared or {}).get(i, 0.0) for i, f in enumerate(row["worst"])), reverse=True)[:n]
    return 1000.0 / (sum(times) / len(times)) if times else 0.0


def main():
    args = sys.argv[1:]
    show = 0
    if "--frames" in args:
        i = args.index("--frames")
        show = int(args[i + 1])
        del args[i:i + 2]
    if not args:
        sys.exit(__doc__)
    totals = collections.Counter()
    for path in args:
        report = json.load(open(path, encoding="utf-8"))
        result = report.get("result", report)
        rows = [r for r in result["regions"] if r.get("worst")]
        if not rows:
            sys.exit("%s: no slow frames in it (measured with an older build)" % path)
        print("%s %s, look %s, %s, build %s" % (result.get("device"), result.get("tier"), result.get("look", "?"), result.get("fighters", "?"), result.get("build", "?")))
        for row in rows:
            typical, parts = row["typical"], row.get("typical_parts", {})
            print("\n%s, pass %d: %.1f fps, 1%% low %.1f, slowest %.0f ms" % (row["region"], row.get("pass", 1), row["avg_fps"], row["low1_fps"], row["worst"][0]["ms"]))
            print("  an ordinary frame: " + ", ".join("%s %.1f" % (p, typical.get(p, 0.0)) for p in PIECES) + " ms; graphics chip %.1f ms" % row["gpu_ms"])
            groups = collections.defaultdict(list)
            for i, frame in enumerate(row["worst"]):
                cause, over = blame(frame, typical, parts)
                groups[cause].append((i, over))
            for cause, hits in sorted(groups.items(), key=lambda kv: -sum(o for _, o in kv[1])):
                cost = sum(o for _, o in hits)
                totals[cause] += cost
                events = collections.Counter(e.split(" (")[0] if e[0].isdigit() else e for i, _ in hits for e in row["worst"][i]["events"])
                doing = collections.Counter(row["worst"][i]["doing"].split(" (")[0] for i, _ in hits)
                print("  %2d of %d slow frames: %s, %.1f ms too long on average; without it 1%% low %.1f" % (len(hits), len(row["worst"]), cause, cost / len(hits), low1(row, dict(hits))))
                print("       during " + ", ".join("%s x%d" % d for d in doing.most_common(4)) + ("; with " + ", ".join("%s x%d" % e for e in events.most_common(5)) if events else "; nothing special happened"))
            for frame in row["worst"][:show]:
                print("    %6.1f ms at %5.1f s, %d physics steps: %s (of it work %.1f); chip %.1f | %s / %s | %s" % (
                    frame["ms"], frame["t"], frame["ticks"], ", ".join("%s %.1f" % (p, frame.get(p, 0.0)) for p in PIECES), frame.get("render work", 0.0), frame["gpu"], frame["doing"], frame["action"],
                    "; ".join(frame["events"]) or "-"))
                print("               " + ", ".join("%s %.1f" % kv for kv in sorted(frame["parts"].items(), key=lambda kv: -kv[1])[:6]))
    print("\nTOP CAUSES over all arenas (milliseconds too long, added up):")
    for cause, cost in totals.most_common(5):
        print("  %6.0f ms  %s%s" % (cost, cause, " = " + MEANS[cause] if cause in MEANS else ""))


main()
