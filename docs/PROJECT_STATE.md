# Project state (rewritten at the end of every block)

**HEAD:** `83cc7c3` (backlog, work-loop, state docs; includes V3) on `Pinkypoopoo-patch-1`, pushed.
**Latest APK:** https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases/tag/apk-83cc7c3 (36 MB, includes the compressed face atlas).

## Built
- Combat/movement: lock-on, Z-vanish, wall-run, guard/punch/kick, hitstop, 60 Hz physics tick, bot fights.
- Perf (O): 4-tier quality, perf governor, baked arenas (gate [14]); phone acceptance numbers pending.
- Beat grades + Style Match (G-a): `fight_director.gd`, `data/grades/moments.json`, `tools/style_match.py`.
- Camera shots, speed tunnel, dash copies (G-b); wall slams, ink blood (G-c).
- Elemental WEAVE magic (D): fire / stone / water / air, 4 elements x 3 intensities, gate [17].
- VRM anime fighters (V, V2, V3): converter, textured atlas (VRAM compressed), finger-bone fists, silhouette-only ink, Tab 8 toggle `fighter_model` (default 0 = procedural).
- Tooling: lanes + merge routine, auto bench, Gemini worker, APK pre-release publishing (keeps newest 3).

## In progress
- G-perf: finding why Block G costs +7..11% GPU while beats fire constantly (limit 5%). Grade vignette/grain measured small.

## Next 5 (see `docs/BACKLOG.md`)
1. G-perf  2. G-d road-tunnel arena (blocked by 1)  3. Phone numbers (user)  4. VRM as default (blocked by 3)  5. (queue empty: ask the user)

## Known bugs / flaws
- VRM first-person hands are pale fists with long forearms (wide bell sleeves of the test model).
- VRM outline saving is small (-1.6% drawn tris); lace/print detail blurs in the atlas.
- Block G over the 5% GPU limit with constant beats (bench bot only).

## Phone numbers
None yet (`origin/bench-results` does not exist). iQOO 12 passed Block P earlier (118 avg, 53-54 1% low); everything since is PENDING PHONE.
PC (Quadro T2000, HIGH 960x540): GPU 2.8 / 2.4 / 2.7 ms, CPU 1.2 ms; VRM texture mode +1.0 MB VRAM on LOW.

## Locked rules
- Branch `Pinkypoopoo-patch-1` only; never main; no rebase; only Claude Code pushes it; `verify.sh` green before every commit.
- No post-processing passes, no new CanvasLayers, no 9th tab; every tunable in `combat_data.gd`; zero GDScript warnings; TAB indentation.
- Godot 4.7.1 Mobile + Jolt, 60 physics ticks, interpolation on; no PhysicalBone3D.
- Budgets: VRM fighter <= 20k tris HIGH / 6k LOW / 12 draw calls; Block G effects <= +5% GPU vs Block O.
- Reference frames in `art/reference/` are private study only.
