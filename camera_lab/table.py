"""Adds up the RUN lines of many_runs.gd: one row for each kind of fight, then every fault."""
import collections, json, sys

rows = collections.defaultdict(list)
faults = []
for line in sys.stdin:
    if not line.startswith("RUN "):
        continue
    head, _, data = line.partition(" {")
    _, no, kind, *rest = head.split(" ", 3)
    rows[kind].append((json.loads("{" + data), rest[0].startswith("ok")))
    if not rest[0].startswith("ok"):
        faults.append(f"{no} {kind}: {rest[0]}")
cols = ["late_s", "glide_s", "jump_m", "jump_raw_m", "jump_deg", "turn_deg", "hidden_way", "gone_s", "flips"]
print(f"{'kind':9}{'runs':>5}{'ok':>5}" + "".join(f"{c:>11}" for c in cols) + "   (worst of all runs)")
total = good = 0
for kind, runs in rows.items():
    ok = sum(1 for _, o in runs if o)
    total += len(runs)
    good += ok
    extra = ""
    if kind == "blind":
        warned = sorted(n.get("warned_s", -9) for n, _ in runs)
        extra = f"  seen before the blow: least {warned[0]:.2f} s, middle {warned[len(warned) // 2]:.2f} s"
    if kind == "stick":
        extra = f"  way bends {max(n['bend_deg'] for n, _ in runs):.0f} deg"
    print(f"{kind:9}{len(runs):5}{ok:5}" + "".join(f"{max(n[c] for n, _ in runs):11.3f}" for c in cols) + extra)
print(f"TOTAL {good} of {total} without a fault")
for f in faults[:60]:
    print("  ", f)
