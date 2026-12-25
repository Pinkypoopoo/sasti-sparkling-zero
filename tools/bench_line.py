#!/usr/bin/env python3
"""One-line bench summary against the previous run of the same device and tier.
   python3 -I tools/bench_line.py bench/<device>/<stamp>.json --patch 1a2b3c4 [--label "apk 40a2c0d + patch 1a2b3c4"]
   Prints: device | patch | tier | avg fps | 1% low | GPU ms | vs previous (fps, GPU ms, previous file)."""
import argparse, glob, json, os
from statistics import mean

def stats(path):
    data = json.load(open(path))
    res = data.get("result", {})
    rows = [r for r in res.get("regions", []) if r.get("feature", "") == ""]
    if not rows:
        return None
    return {"tier": str(res.get("tier", "?")), "mode": str(res.get("mode", "?")), "device": str(res.get("device", "?")),
            "fps": mean(r["avg_fps"] for r in rows), "low": mean(r["low1_fps"] for r in rows), "gpu": mean(r["gpu_ms"] for r in rows),
            "first_person": mean(r.get("fpp_pct", 100.0) for r in rows) > 50.0}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("json")
    ap.add_argument("--patch", default="?")
    ap.add_argument("--label", default="")
    a = ap.parse_args()
    cur = stats(a.json)
    if cur is None:
        print("bench line: no baseline rows in %s" % a.json)
        return 1
    prev = None
    prev_name = ""
    me = os.path.abspath(a.json)
    for p in sorted(glob.glob(os.path.join(os.path.dirname(me), "*.json")), reverse=True):
        if os.path.abspath(p) == me or os.path.abspath(p) > me:
            continue
        s = stats(p)
        if s and s["tier"] == cur["tier"] and s["mode"] == cur["mode"] and s["first_person"] == cur["first_person"]:
            prev, prev_name = s, os.path.basename(p)
            break
    vs = "no previous run on this device and tier"
    if prev:
        vs = "vs %s: %+.1f fps, %+.1f 1%% low, %+.2f GPU ms" % (prev_name, cur["fps"] - prev["fps"], cur["low"] - prev["low"], cur["gpu"] - prev["gpu"])
    print("%s | patch %s | %s | avg %.1f fps | 1%% low %.1f | GPU %.2f ms | %s" % (cur["device"], a.patch, cur["tier"], cur["fps"], cur["low"], cur["gpu"], vs))
    return 0

raise SystemExit(main())
