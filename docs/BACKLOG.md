# Backlog (work-loop queue)

Rules for working it: `.claude/rules/work-loop.md`. Top item = next. One block per commit, then APK.
Status: TODO / DOING / DONE / BLOCKED / PENDING PHONE (built and verified on PC, needs the phone).

## Queue

1. **G-perf** (TODO): get Block G under the 5% GPU limit while beats fire constantly (measured +7/+11/+9% GPU, CPU +9%).
   Grades cost the most (shots, blood, tunnel are ~0). Options: cheaper grade math in `grade.gdshaderinc`, fewer
   engine-material swaps per cut, shorter/rarer beats on LOW. Re-run `tools/style_match.py adjust` afterwards.
   Accept: PC bench (`pc_bench.gd`, HIGH 960x540, 3 regions) with effects on <= +5% vs Block O numbers
   (2.63 / 2.18 / 2.50 ms).
2. **G-d** (BLOCKED by G-perf): road-tunnel arena (Style Match reference grammar only, never shot-for-shot).
   Needs the cost headroom from G-perf, a bake entry in `data/baked`, a look, and gate [14] green.
3. **Phone numbers** (waiting on the user): iQOO + Redmi runs from `docs/PHONE_CHECKLIST_2026-12-15.md`
   (O acceptance, G rows, D rows, V/V2/V3 rows). Nothing here can be closed from the PC.
4. **VRM as default fighter** (BLOCKED on phone numbers): flip `fighter_model` default to 1 only after the numbers arrive.

## PENDING PHONE (built, verified on PC)

- Block O: acceptance numbers (iQOO ULTRA avg >= 110 / 1% low >= 50, 15 min stable), Redmi pending.
- Block G: beat grades, speed tunnel, blood + wall slams, camera shots feel, `fx_slam_speed` tuning.
- Block D: elemental WEAVE feel and cost.
- Block V/V2/V3: VRM colour mode, fists, FPP hands, outline, face at 512 on LOW, spring cost.

## DONE (see AGENT_HANDOFF.md for details)

X, O, G-a (Style Match, grades), G-b (camera, tunnel), G-c (slams, blood), D, Tooling, F6 lane scope, V stops 0-3, V2, V3.
