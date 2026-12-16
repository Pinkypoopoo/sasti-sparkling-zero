# Backlog (work-loop queue)

Rules for working it: `.claude/rules/work-loop.md`. Top item = next. One block per commit, then APK.
Status: TODO / DOING / DONE / BLOCKED / PENDING PHONE (built and verified on PC, needs the phone).

## Queue

1. **P2 performance** (DOING, user priority override 2026-12-16; phone results of apk-64b5e0d: Redmi LOW avg 54/43/39, 1% low 16-19,
   worst 62-105 ms, GPU 13-19 ms, HUD draws 80-90 vs 3D 22-29, card "outline 8" on LOW; iQOO Gothic worst frame 6725.9 ms on
   "HYPER-ARMOR SWING!!", spikes 102-105 ms on flame awakening closing / HEAVY DEFLECT). Steps, each measured:
   (1) the 6.7 s freeze: reproduce on PC, root-cause, regression test worst frame < 50 ms; (2) HUD draws <= 20;
   (3) LOW: outlines truly off, cheapest sky/floor/hatch, no full-screen transparent quads; (4) rank top 5 GPU costs on LOW
   with the A/B tool, cut them, try render scale 0.55 as a LOW option; (5) request highest refresh rate, report if the Redmi
   switches; (6) toggleable Compatibility (GLES3) renderer experiment, not default.
   Targets: Redmi LOW avg >= 55 @60Hz, 1% low >= 40, worst < 70 ms; iQOO worst frame < 50 ms everywhere.
2. **Gemini QA items** (TODO, after P2, from apk-64b5e0d):
   - Replace the FPP 7-point cartoon hit-star with a directional ink slash/flash (G grammar).
   - Remove the noisy diagonal wall hatching on arenas; push arenas darker (~80% dark, characters carved by rim light) via look presets.
   - Void Wanderer: dotted white outline crawl on cloak/leg seams (outline colour/depth bias) and a stray black bar behind the right shoulder.
   - VRM face: head-locked face shading so no shadow line cuts across the nose.
   - UI: auto-close the PvP lobby when the benchmark opens, wrap card text so it never clips, lock the defeat state at VITAL 0%.
   - Low priority (test model only): VRM collar z-fighting, waist gap, arm-in-skirt clipping.
3. **G-d** (TODO): road-tunnel arena (Style Match grammar only, never shot-for-shot). Must replace an arena's cost, not add to it;
   needs a short design pass (no spec in the repo), a bake entry in `data/baked`, a look, gate [14] green.
4. **Phone numbers** (waiting on the user): iQOO + Redmi runs from `docs/PHONE_CHECKLIST_2026-12-15.md`. Nothing here closes from the PC.
5. **VRM as default fighter** (BLOCKED on phone numbers).
6. **G-perf** (DONE as measurement, 2026-12-15): same-session A/B, effects on vs `fx_beat_grades` off, GPU ms
   2.78/2.31/2.62 -> 2.83/2.47/2.76 = +1.6/+6.7/+5.6% (mean +4.6%); the earlier +7/+11/+9% was against Block O numbers
   from another session (drift). No code change.

## PENDING PHONE (built, verified on PC)

- Block O: acceptance numbers (iQOO ULTRA avg >= 110 / 1% low >= 50, 15 min stable), Redmi pending.
- Block G: beat grades, speed tunnel, blood + wall slams, camera shots feel, `fx_slam_speed` tuning.
- Block D: elemental WEAVE feel and cost.
- Block V/V2/V3: VRM colour mode, fists, FPP hands, outline, face at 512 on LOW, spring cost.

## DONE (see AGENT_HANDOFF.md for details)

X, O, G-a (Style Match, grades), G-b (camera, tunnel), G-c (slams, blood), D, Tooling, F6 lane scope, V stops 0-3, V2, V3.
