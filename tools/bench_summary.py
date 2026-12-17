#!/usr/bin/env python3
"""One-screen summary of a remote benchmark run (tools/remote_bench.sh).

  python3 tools/bench_summary.py result.json [--device NAME] [--thermal-before T] [--thermal-after T]
                                 [--refresh-line L] [--serial S]
Prints Markdown to stdout. Reads the JSON the game wrote (user://remote_bench.json).
"""
import argparse
import json
import sys


def mean(values):
    values = list(values)
    return sum(values) / len(values) if values else 0.0


def frame_ms(row):
    fps = float(row.get("avg_fps", 0.0))
    return 1000.0 / fps if fps > 0.0 else 0.0


def summarize(report, args):
    result = report.get("result", {})
    build = report.get("build", {})
    request = report.get("request", {})
    rows = result.get("regions", [])
    hz = float(result.get("refresh_hz", 0.0))
    note = result.get("refresh_note", "")
    asked = "asked" in note
    # "Switched" = the screen reports more than 60 Hz after the request.
    switched = "yes" if hz > 61.0 else "no"
    out = []
    out.append("# Remote bench: %s" % (args.device or result.get("device", "?")))
    out.append("")
    out.append("- Device: %s (serial %s)" % (result.get("device", "?"), args.serial or "?"))
    out.append("- Build: %s %s" % (build.get("hash", "?"), build.get("subject", "")))
    out.append("- Date: %s   Mode: %s   Tier: %s   Render scale: %.2f   Seconds per window: %s"
               % (result.get("date", "?"), result.get("mode", "?"), result.get("tier", "?"),
                  float(result.get("render_scale", 0.0)), result.get("seconds_per_region", "?")))
    out.append("- Refresh rate: %.0f Hz, switched above 60: **%s** (%s)"
               % (hz, switched, note if asked else (note or "no request line")))
    out.append("- Thermal: before %s, after %s" % (args.thermal_before or "n/a", args.thermal_after or "n/a"))
    if args.refresh_line:
        out.append("- Log line: `%s`" % args.refresh_line)
    out.append("")
    regions = []
    for row in rows:
        if row.get("region") not in regions:
            regions.append(row.get("region"))
    out.append("## Regions (everything on)")
    out.append("")
    out.append("| region | avg fps | 1% low | frame ms | worst ms | GPU ms | CPU ms |")
    out.append("|---|---|---|---|---|---|---|")
    base = {}
    for region in regions:
        windows = [r for r in rows if r.get("region") == region and r.get("feature", "") == ""]
        base[region] = windows
        if not windows:
            continue
        out.append("| %s | %.1f | %.1f | %.1f | %.1f | %.2f | %.2f |" % (
            region, mean(w["avg_fps"] for w in windows), mean(w["low1_fps"] for w in windows),
            mean(frame_ms(w) for w in windows), mean(w["worst_ms"] for w in windows),
            mean(w["gpu_ms"] for w in windows), mean(w["cpu_ms"] for w in windows)))
    features = []
    for row in rows:
        feature = row.get("feature", "")
        if feature not in ("", "cooldown", "minute") and feature not in features:
            features.append(feature)
    if features:
        out.append("")
        out.append("## A/B rows: GPU ms with one feature off (negative = the feature costs that much)")
        out.append("")
        out.append("| feature | " + " | ".join(regions) + " |")
        out.append("|---|" + "---|" * len(regions))
        for feature in features:
            cells = []
            for region in regions:
                windows = [r for r in rows if r.get("region") == region and r.get("feature") == feature]
                if not windows or not base.get(region):
                    cells.append("-")
                    continue
                gpu = mean(w["gpu_ms"] for w in windows)
                delta = gpu - mean(w["gpu_ms"] for w in base[region])
                cells.append("%.2f (%+.2f)" % (gpu, delta))
            out.append("| %s | %s |" % (feature, " | ".join(cells)))
    spikes = result.get("spikes", [])
    if spikes:
        out.append("")
        out.append("Worst frames: " + "; ".join("%.0f ms in %s (%s)" % (s["ms"], s["region"], s["doing"]) for s in spikes))
    if request:
        out.append("")
        out.append("Request: `%s`" % json.dumps(request))
    return "\n".join(out) + "\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("result")
    parser.add_argument("--device", default="")
    parser.add_argument("--serial", default="")
    parser.add_argument("--thermal-before", default="")
    parser.add_argument("--thermal-after", default="")
    parser.add_argument("--refresh-line", default="")
    args = parser.parse_args()
    with open(args.result, encoding="utf-8") as handle:
        report = json.load(handle)
    sys.stdout.write(summarize(report, args))


if __name__ == "__main__":
    main()
