As of 2026-12-22 · block H step 1 "Varkhen" · base e38111d
# Project state (rewritten at the end of every block)
**HEAD:** the Block H step 1 commit on top of e38111d (Block S), pushed on `Pinkypoopoo-patch-1`. Shipped as an OTA patch on base apk-40a2c0d (no new APK needed).
**Latest OTA patch:** https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases (newest `patch-<sha>`; previous patch-e38111d; base apk-40a2c0d). Redmi post-patch checks skipped while the phone is locked.
**Latest APK:** https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases/tag/apk-40a2c0d (icon + RB1-RB3; sideload once, patches mount on top). apk-63583b6 carries ssz-compat.apk.

## Built
- Block H step 1 Varkhen (2026-12-22): roster pipeline `tools/roster/` (rig dump, Blender parts, `build_fighter.sh`, stills + sheet compare), converter `--roster` graft, `data/roster/varkhen.json`; Tab 8 `vrm_model` / `vrm_rival_model`, `fighter_back_blades` (+ `_low`), per-owner cel materials, Ink Comic own accent; gates [18] + [19].
- Block S Ink Comic (2026-12-22): Tab 8 `ink_comic` (OFF by default) + `ic_*` sliders, `ic_*` palette per region look; hard 2 bands, object-space hatch, bone rim on dark cloth, constant-width black ink; inked floor seams + cracks; gate in look_test.
- PvP link safety (2026-12-22): stand-in runs no AI while linked, two-way handshake, 4 s watchdog + rejoin, real-time 30 Hz SYNC, fresh HP on every link; gate [21].
- Profile schema 10: `anime_step_fps` 24 -> 12 for profiles still on the old default.
- P2 (perf): HUD batched (64 -> 13 canvas draws), stall gate [20] + black box, refresh-rate request, `low_scale_055`, Compat APK script.
- Anime look v2: model colours, tinted shadows, lit faces, fighter ink + full mesh on LOW (`low_fighter_ink`, `vrm_low_full_mesh`).
- PvP cross-device test hook: `auto_pvp.gd` (laptop <-> phone, or two laptop copies with `lport=`).
- Combat/movement: lock-on, Z-vanish, wall-run, guard/punch/kick, hitstop, 60 Hz physics tick, bot fights.
- Perf (O): 4-tier quality, perf governor, baked arenas (gate [14]).
- Beat grades + Style Match (G-a); camera shots, speed tunnel, dash copies (G-b); wall slams, ink blood (G-c).
- Elemental WEAVE magic (D): 4 elements x 3 intensities, gate [17].
- VRM anime fighters (V-V3, A1, A1 B, A3): converter, atlas, fists, SDF face, expressions, per-fighter key light, tone ramp, MatCap, `fighter_model` 1 default.
- PvP / lobby / netcode: `flame_p5_pvp.gd`, raw UDP 7778, room code + password, LAN beacon, `join_by_ip()`, rematch, gate [21]. Split-screen: not in the repo.
- Camera: proximity FPP with hysteresis, FPP sleeve caps / outline taper, X2 items 3-8.
- D reference look, profile/look migrations, A5 faces + world layers, SK1 ink sketch (OFF by default).
- C1 stages 1-4: camera/jump numbers, obsidian floor, 12 fps attacks + impact frames, ATK ring, occluder dither.
- A4 animation: per-clip holds, key-pose overlay, smear ribbon, impact freeze, gate [24].
- OTA patch + auto update (gate [23]); RB1-RB4 remote bench + post-patch check; FX1 material audit + launcher icon.
- Tooling: lanes + merge routine, auto bench, Gemini worker, APK pre-releases (newest 3), `tools/stills_pair.sh`; loop-guard hook allows 3 tries per step, never stops on parse checks/tests.

## In progress
- Block H "Roster 10": step 1 (Varkhen) done on PC, WAITING FOR USER APPROVAL before chars 02-10 (and on the step 2 choice: male base body / face).
- Queued after H: k (frame pacing + Redmi GPU savers), l (VISION_GAP top-10 without user input), m (slice scene + stills compare), n (state + Drive note).

## Next 5 (see `docs/BACKLOG.md`)
1. User approval of Varkhen -> Block H chars 02-10  2. k: iQOO pacing cap + Redmi GPU savers  3. l: look owner, rival palette swap, storyboard camera  4. m: vertical slice scaffolding  5. Phone: Block S + Block H + Block M checks

## Known bugs / flaws
- Varkhen sits on the CC0 sample body + face: slim build and big-eyed face, unlike the sheet's broad male warrior; bandaged forearms hidden in the guard pose.
- VRM first-person hands are pale fists with long forearms (bell sleeves of the test model).
- Block G over the 5% GPU limit with constant beats (bench bot only).
- Ink Comic: dark cloth is near-black in both bands by spec, so its folds read only through the bone rim and the hatch.
- Redmi: `restricted_networking_mode` was 1 (OTA failed); set to 0 on 2026-12-21. If it returns, no in-game network works.

## Phone numbers
- Redmi M2101K6P LOW (badfb1b): 45.1 avg / 21.7 1% low / GPU 19.68 ms; target 55 / 40, missed.
- iQOO I2220 ULTRA 120 Hz (315ca0c, newest bench-results file): about 97-102 avg / 39-42 1% low / GPU 6.3-6.5 ms, 14.6-15.7% late frames (pacing, not GPU); target 120, missed.
- PC (Quadro T2000, 1200x540): Ink Comic off/on HIGH 2.42 / 2.30 ms, LOW 1.75 / 1.62 ms. Varkhen TPP idle HIGH 2.76 / LOW 1.89 / HIGH + Ink Comic 2.67 ms (sample 2.68).

## Locked rules
- Branch `Pinkypoopoo-patch-1` only; never main; no rebase; only Claude Code pushes it; `verify.sh` green before every commit.
- No post-processing passes, no new CanvasLayers, no 9th tab; every tunable in `combat_data.gd`; zero GDScript warnings; TAB indentation.
- Godot 4.7.1 Mobile + Jolt, 60 physics ticks, interpolation on; no PhysicalBone3D.
- Budgets: VRM fighter <= 20k tris HIGH / 6k LOW / 12 draw calls; Block G effects <= +5% GPU vs Block O.
- Reference frames in `art/reference/` are private study only; the Block S reference artist is never named. Roster sheets in `docs/roster/` never ship.
