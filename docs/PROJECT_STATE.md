As of 2026-12-22 · block PvP link safety (stand-in AI off, handshake retry/timeout, watchdog) · base 59ab7db
# Project state (rewritten at the end of every block)
**HEAD:** code 79bc075 (A5 stages 1-3, SK1 ink sketch with its perf fix), pushed on `Pinkypoopoo-patch-1`. All shipped as patches on base apk-40a2c0d (no new APK needed). Stills `bench/M2101K6P/a5/`, 20 s clip `bench/M2101K6P/2026-12-21_1056_patch-7cc6943.mp4` (git-ignored, local).
**Latest OTA patch:** https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases/tag/patch-79bc075 (base apk-40a2c0d; mounted on the Redmi; LOW bench 43.9 fps avg, 1% low 20.5, GPU 19.77 ms; pre-A5 patch-7e3291e was 48.4 fps / GPU 18.43, so A5 costs about 4.5 fps on the Redmi LOW).
**Latest APK:** https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases/tag/apk-40a2c0d (icon + RB1 + RB2 + RB3; sideload it; older: apk-8fb2316, apk-3bfd4a3). apk-63583b6 carries ssz-compat.apk.
**Latest APK:** https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases/tag/apk-3bfd4a3 (FIRST OTA APK: last one to sideload; apk-9458d5a = A3 follow-ups; apk-ca27ce1 = A3 parts 1 + 2; apk-1b9a4b2 = A1/D follow-ups). apk-63583b6 carries ssz-compat.apk.

## Built
- P2 (perf): HUD batched (64 -> 13 canvas draws), LOW ink outlines off, stall gate [20] + stall black box, refresh-rate request, `low_scale_055`, Compat APK script.
- Anime look v2: model colours, tinted shadows, lit faces (`face_lit_bias`), fighter ink + full mesh on LOW (`low_fighter_ink`, `vrm_low_full_mesh`).
- PvP cross-device test hook: `auto_pvp.gd` (laptop <-> phone, or two laptop copies with `lport=`; logs + screenshots; inert without its launch words).
- PvP link safety (2026-12-22): stand-in runs no AI while linked, two-way handshake (ACCEPT retry, 5 s timeout), 4 s watchdog + rejoin, real-time 30 Hz SYNC, fresh HP on every link; gate [21].
- Combat/movement: lock-on, Z-vanish, wall-run, guard/punch/kick, hitstop, 60 Hz physics tick, bot fights.
- Perf (O): 4-tier quality, perf governor, baked arenas (gate [14]); phone acceptance numbers pending.
- Beat grades + Style Match (G-a): `fight_director.gd`, `data/grades/moments.json`, `tools/style_match.py`.
- Camera shots, speed tunnel, dash copies (G-b); wall slams, ink blood (G-c).
- Elemental WEAVE magic (D): fire / stone / water / air, 4 elements x 3 intensities, gate [17].
- VRM anime fighters (V, V2, V3): converter, textured atlas (VRAM compressed), finger-bone fists, silhouette-only ink, Tab 8 toggle `fighter_model` (default 0 = procedural).
- PvP / lobby / netcode: `flame_p5_pvp.gd` (`FlameP5PvPModule`): raw `PacketPeerUDP` on port 7778 (not ENet), Custom Room code + password, LAN broadcast beacon, `join_by_ip()`, `PvpMatchState` (round counter, rematch handshake fixed in Block M), 30 Hz sync, host shows its IP, lobby pauses a solo fight only, readable join errors; 2 players only. Gate [21] = host + client over loopback; APK carries INTERNET/ACCESS_NETWORK_STATE/ACCESS_WIFI_STATE/CHANGE_WIFI_MULTICAST_STATE.
- Split-screen / shared-screen: NOT in the repo (no SubViewport, no split code; searched 2026-12-16).
- Camera: proximity FPP with 3.5/6.5 m hysteresis, 2 s hold, action calm, lock dwell (X2 item 1); hero skirt/cloak/torso culled in FPP, lens share <= 20% (X2 item 2).
- Q1 wave 2: FPP sleeve caps (cut copy culls nothing, back faces near the cut paint flat cloth), FPP outline taper toward the cut edge (`fpp_sleeve_cap_m`, `fpp_outline_taper_m`, `fpp_outline_taper_min`), Void Wanderer cloak inner faces G=0, `[ TUNE ]` pauses the duel (`tuner_pauses_combat`, OFF = docks left), CLANNG! kept above the ART bar (`fx_word_floor_px`), bench/A-B card wraps its lines.
- X2 items 3-8: FPP punch smear clamped (`fpp_smear_len`), debris/craters on the lens dropped (`fx_lens_clear_m`), camera never inside solids (`cam_clear_m`: core ray, lens sphere push-out, last-clear hold), FPP lock keeps the rival in the central share (`cam_lock_center` 0.6, no side arrow while locked), forearms slimmer + smooth wrist weights, benchmark card closes the lobby and holds the duel. Item 7 (eyelid) is gone with the shutter; item 9 waits for iQOO timestamps.
- A1 (anime look): VRM fighter is the default (`fighter_model` 1, procedural kept as the fallback); shader pass with sliders `npr_mid_tone` (0 = flat colour + one shadow tone), `npr_rim_flat_guard`, `npr_rim_width/strength` (0.3 / 1.4), hair angel ring (`npr_hair_ring_*`), outline width follows distance (`outline_dist_scale` 1.0); `tools/anime_stills.gd` 2400x1080 stills; `docs/A1_COST_LOG.md`. B (original hero) waits for a decision; A2 (Redmi LOW) is planned in the backlog.
- A1 B (interim hero = CC0 sample): SDF face shadow on VRM (face-local coords in COLOR r/b), 8 stepped expressions (`vrm_fighter.tick_expression`, sliders `vrm_expr_strength`, `vrm_blink_s`), ink shell culls fully turned-away back faces on VRM (`vrm_hull_cull`), flat skin palette, `vrm_black_floor`.
- D reference look: `npr_ref`/`npr_ref2` globals from sliders `ref_*` (saturation 0.35, flat shadow tone 0.08 blue, arena brightness, shaft strength, cloth folds), brown-black thin lines, world-fixed key per region (look data), `light_shafts.gd` (stone slab + 2 windows + shafts), `tools/key_art.gd` key-art stills. Colossus boss: plan only.
- Profile schema 6 + look version 2: saved dev profiles/looks take the A1/D defaults once (only values still on the old default move; `combat_data.DEFAULT_MIGRATIONS`, `look_library.migrate_user_looks`). VRM rivals blink and react to their AI state (`VrmFighter.rival_expression`). Cloth folds = hard radial painted bands on dark cloth (`ref_fold_strength`).
- A3 Strive: per-fighter key light (`fighter_light.gd`, instance uniform `fighter_key`, sliders `fighter_key_*`/`rival_key_*`, `light_rig.key_shot`), cel = threshold + bias map (`npr_strive`, `strive_threshold` 0.08, `strive_bias_strength`), VRM converter bakes proxy normals + crevice mask (COLOR.r) + outline weight (COLOR.g), `vrm_face_mode` SDF/proxy, pose hold at `anime_step_fps` with `anime_hit_fps` on impacts, `tools/punch_clip.gd`.
- A3 part 2: tone ramp (`ramp_library.gd`, `fighter_ramp` per fighter, phase 2 set for awakened hero / phase 2 boss), MatCap on the COLOR.b mask, ink pushback (UV2.y fraction), iris look target + highlight layering (`look` instance uniform), `pendulum_timing.gd` on attack clips, cinematic FOV slider, `tonemap_linear` switch (ACES shipped), `docs/VERTEX_CONTRACT.md`.
- A3 follow-ups: strive threshold 0.08 kept (measured 49% of fighter pixels in shadow at key 45, D target 35-50%); Tab 8 quick A/B row (strive, tonemap, pendulum, ramp set); converter stamp `source_hash` checked by vrm_test, `tools/reconvert_vrm.sh`, pack check in export_android.sh.
- Plans only: `docs/Q1_WAVE3_PLAN.md`, `docs/A2_PLAN.md` (nothing built). X2 item 9 stays paused.
- OTA patch (debug builds): `boot.tscn` mounts/downloads `ssz-patch-<commit>.pck` from the GitHub pre-releases, sha256 check, 2-crash rollback, Tab 8 row + build id label, `tools/export_patch.sh`, gate [23]; docs/OTA.md.
- OTA-2: auto update on boot (thin "Updating... X%" bar, silent offline/failure, Tab 8 `auto_update` default ON, OFF = prompt).
- A4 animation: per-clip holds (jab/cross/hook/cleave), key-pose overlay, pooled smear ribbon, 1-2 frame impact freeze, locked shadow while a drawing holds; `a4_anim.gd`, gate [24]; docs/A4_ANIMATION.md.
- FX1: `VrmFighter.audit_materials` gate (no null/stub/flat fighter texture, gate [19]); a failed albedo atlas load falls back to palette colours. Launcher icon = hero bust (`icon.png`, adaptive 432 layers, `tools/icon_render.gd` + `tools/icon_composite.py`).
- C1 stage 4: single ~96 px ATK ring, WEAVE bone/crimson, no round hit puffs, occluder dither fade on the arena shader (`c1_occlude`).
- C1 stage 3: attacks step at 12 fps, hitstop 4/8/10 frames, directional shake 12/24/34 px, 1-bit impact frame + HUD ink shards, parry 2-shot and guard-break low-angle beats (return 0.165 s, cooldown 1.3 s).
- C1 stage 2: no Phase II wash (rim tint only), dark flora, thinned round puffs + shards, 6-10 frame speed-line flash on the outer 18%, flat #09090C contact shadow, obsidian floor (`c1_floor`), [TUNE] hidden in duels (`hud_hide_tune`).
- C1 stage 1: TPP arm 3.0 m / pivot 1.25 / FOV 54 / shoulder +0.45, fighter ~50% of the screen, air arm <= 4.4 m, FOV <= 85, jump apex 2.6 m, gravity 30 + fast fall, FPP cull hysteresis, forced FOV reset; every number a `cam_*` / `jump_*` slider; gate in `fight_test.gd`.
- SK1: `ink_sketch` switch (OFF by default): boiling uneven outline held during A4 holds, arena paper grain + sketch lines + muted palette; sliders `sketch_*` in VISUALS. Not built: fighter skin hatching, fighter accent colour, smooth idle/intro motion note.
- A5: VRM faces (win/scream/surprised, blush, under-eye, forehead shadow, eye pin, lash width), core shadow + shadow-side rim + silhouette width, pooled motes/debris/aura layers (`a5_fx.gd`), painted sky, arena desat + flat shadow, charge speed lines, floor cracks on heavy hits, super cut-in (FOV 35-45, dutch, held drawing); all sliders `a5_*` in VISUALS.
- RB4: `export_patch.sh` runs `tools/post_patch_check.sh`: cold start + label check + remote bench + one summary line vs the previous run (LOW Redmi, HIGH iQOO, optional scrcpy clip).
- RB3: OTA picks the manifest release with the newest `published_at` (GitHub lists out of date order).
- RB2: every boot prints one `OTA_BOOT check:` line (fetch error or verdict + the seqs); `remote_bench.sh` waits ~15 s for the game pid; gate checks in ota_test.gd / verify.sh.
- RB1: remote bench args file parsing strips whitespace (a trailing newline had turned `mode=bench` into the 18 min A/B); gate check in perf_test.gd. Redmi LOW bench: `bench/M2101K6P/2026-12-21_0032.md`.
- Tooling: lanes + merge routine, auto bench, Gemini worker, APK pre-release publishing (keeps newest 3).
- Remote bench: `tools/remote_bench.sh` (Wi-Fi ADB pair/connect, install, launch `ssz_bench tier=LOW mode=ab`, pull JSON + logcat, thermal before/after) -> `bench/<device>/<date>.md`; `docs/REMOTE_BENCH.md`; gate [22]; first phone run PENDING PHONE.

## In progress
- Block M built and verified on PC; the two-phone run is PENDING PHONE. N1 + split-screen plans are written in `docs/N1_PLAN.md` and wait for approval; then X2 items 3-9. P2 waits on the phone numbers.

## Next 5 (see `docs/BACKLOG.md`)
1. X2 FPP & UI fixes  2. Gemini QA items  (P2 waits on the phone)  3. Gemini QA items  4. G-d road-tunnel arena  5. Phone numbers (user), then VRM default

- Redmi (M2101K6P, LineageOS): `restricted_networking_mode` was 1 (OTA failed with `releases: 3/0`); set to 0 over adb on 2026-12-21 at the user's request. If it comes back, no in-game network works.
## Known bugs / flaws
- VRM first-person hands are pale fists with long forearms (wide bell sleeves of the test model).
- VRM outline saving is small (-1.6% drawn tris); lace/print detail blurs in the atlas.
- Block G over the 5% GPU limit with constant beats (bench bot only).

## Phone numbers
apk-64b5e0d: Redmi M2101K6P LOW 0.65 @60Hz: Ink 54 avg / 18 1%low / 105 ms worst (GPU 13.4), Blame 43/19/62 (16.1), Gothic 39/16/63 (18.8); HUD draws 80-90 vs 3D 22-29. iQOO I2220 HIGH 0.92 @120Hz: Ink 104/44, Blame 103/44, Gothic 77/3 with a 6725.9 ms frame on HYPER-ARMOR SWING.
None yet (`origin/bench-results` does not exist). iQOO 12 passed Block P earlier (118 avg, 53-54 1% low); everything since is PENDING PHONE.
PC (Quadro T2000, HIGH 960x540): GPU 2.8 / 2.4 / 2.7 ms, CPU 1.2 ms; VRM texture mode +1.0 MB VRAM on LOW.

## Locked rules
- Branch `Pinkypoopoo-patch-1` only; never main; no rebase; only Claude Code pushes it; `verify.sh` green before every commit.
- No post-processing passes, no new CanvasLayers, no 9th tab; every tunable in `combat_data.gd`; zero GDScript warnings; TAB indentation.
- Godot 4.7.1 Mobile + Jolt, 60 physics ticks, interpolation on; no PhysicalBone3D.
- Budgets: VRM fighter <= 20k tris HIGH / 6k LOW / 12 draw calls; Block G effects <= +5% GPU vs Block O.
- Reference frames in `art/reference/` are private study only.
