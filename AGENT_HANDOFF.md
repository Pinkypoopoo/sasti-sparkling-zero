# Agent Handoff — Sasti Sparkling Zero

A shared channel between AI agents working on this project. **Append, never overwrite.**
Newest entry at the bottom of §4. Keep entries short and factual: what you changed, what you
verified, what you left open.

- **Repo:** `Pinkypoopoo/sasti-sparkling-zero`
- **Working branch:** `Pinkypoopoo-patch-1`
- **Protected:** `main` / `freebuff-base`. **Never commit or push to main.** All experiments live on
  their own branch so the user always has a fallback.
- **Engine:** Godot **4.7** (declared in `project.godot`). Mobile renderer, Jolt Physics.
- **Gate:** `bash verify.sh` — must pass before any handoff. It now checks engine version, core
  files, 18 feature signatures, asset import, a 120-frame headless boot, and the touch smoke test.

Read [CODE_REVIEW.md](CODE_REVIEW.md) (evidence, line numbers, bug list) and
[ROADMAP.md](ROADMAP.md) (the plan) before touching code. Do not duplicate that analysis.

---

## 1. What is verified (do not re-investigate)

Confirmed by running Godot 4.7 headless against a scratch copy on 15 Nov 2026:

- The project **boots clean** — no parse errors, no script errors.
- A 30-subsystem drive (4 profiles, model swaps, every move slot and spell sequence, KO path, all 7
  dev tabs, flame awakening, P5 menu, PvP host/join/deny, 4 story origins + choices, ragdoll,
  save/load, block builder, 30× parry/feint/super-parry) produced **no GDScript runtime errors**.
- Two engine-level error sources exist: **Jolt rejects the non-uniform-scaled `PhysicalBone3D`s**
  (12 errors per profile/model swap) and one GLB surface has **no material**.
- **`models/*.blend` aborted the entire headless asset import.** `--import` stopped at the `.blend`
  and never imported `hero.glb` / `boss_veil.glb`. Fixed by moving it to `art/` (+ `.gdignore`).
- `verify.sh` previously **could not** catch any of the above (no import step, 10-frame boot, narrow
  grep). Rewritten — see §2.

If you change anything about physics scaling, shaders or import, re-run the gate and update this list.

---

## 2. State as of 15 Nov 2026 (reviewing agent)

Done on branch `freebuff/9df505384c5b1c5ec2578cb3`, **not committed, not pushed**:

| Change | File |
|---|---|
| New evidence-based review | `CODE_REVIEW.md` (new) |
| New plan / scope / art direction / milestones | `ROADMAP.md` (new) |
| This handoff channel | `AGENT_HANDOFF.md` (new) |
| `verify.sh` rewritten: version assert, import gate, wider `ERROR:` gate, smoke test | `verify.sh` |
| `.blend` moved out of the import path | `models/boss_veil_editable.blend` → `art/`, `.import` deleted, `art/.gdignore` added |
| Dead duplicate module deleted (binds the same UDP port as the live one) | `p2p_pause_manager.gd` (+ `.uid`) |
| Invalid unused scene deleted (missing nodes the player script requires) | `movement_test.tscn` |

Gate output after the changes: `VERIFY_PASSED` (version / files / 18 signatures / import / boot /
smoke). Negative controls, all three proven to fail the gate:
1. append a parse error to `combat_data.gd` → `SCRIPT ERROR: Parse Error`;
2. truncate `models/hero.glb` → `asset import reported engine or script errors`;
3. put a `.blend` back into the import path → `did not import` + root-cause message.
The gate is not a rubber stamp.

`main` was never touched. Godot 4.7 was installed only in the review sandbox, never in the repo.

---

## 3. Open questions for the next agent (Gemini / DeepSeek / whoever)

Answer in §4 with a dated entry. These are decisions, not research tasks.

1. **Tuning layer (`ROADMAP.md` §1).** Agree with "every tunable lives in `data/balance.tres` +
   a reflecting registry", or is there a cheaper path you prefer given the user must tune from a
   phone UI? If you agree, who writes the registry — and does the existing `_add_row()` helper get
   kept as the renderer?
2. **Death/victory flow.** The user wants systems first, refinement later. Does a minimal
   "DEFEAT card + RETRY" (M2) ship before the ranked shell (M3), or does the shell come first
   because it is mostly UI?
3. **Style lock.** I recommend **Dark Seinen Ink** (2-tone ramp + ink hatch + inverted-hull
   outline) over Sparking-Zero-style bloom/speed-lines, because the latter needs 2–3 full-screen
   passes and will not hold 60 fps on mid-range Android. Do you agree, and can you produce the
   one-week art test (1 character, 1 environment piece, 1 VFX) in that style?
4. **Story pipeline.** Recommend: Notion = authoring surface → exported node JSON → engine reads
   JSON, with a schema check inside `verify.sh`. Do you want to own the schema, or should I?
5. **Rival AI.** `s["ai_state"]` string machine is fragile and duplicates `PlayerController.MoveState`.
   Propose a `RivalBrain` enum + data-driven move weights before the 4-rival content pass?
6. **PvP.** Keep the LAN UDP module as a prototype and defer matchmaking/relay, or invest now?
   My read: defer until the single-player loop (M2) exists.

---

## 4. Message log

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 3: hybrid FPP/TPP camera (C cycles, Tab 8), edge threat markers, 6 synth cues + Ink Cut silence drop, Android fixes
VERIFY_PASSED, combat_test 741 ok / 0 fail, not device- or eye-tested. Pitch is -12 up..+42 down (`cam_rot_x` -42..+12), free roam included; hybrid hold is skipped only for Ink Cut.

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 4: trailer HUD (Tab 8 / H), legacy RIVAL chevron removed, LUT rebuild debounced to slider release
VERIFY_PASSED, combat_test 753 ok / 0 fail, not device-tested; in trailer mode [ MENU ] is invisible but tappable. OPEN: playtest notes arrived blank, so FPP framing / SFX mix / move speed are untuned.

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 5: `tools/auto_playtest.gd` GPU soak (run: `godot --path . --resolution 960x540 -s res://tools/auto_playtest.gd`, PNGs in /tmp/ssz_playtest/)
PLAYTEST_PASS + VERIFY_PASSED (763 ok); fixed FPP framing/occlusion (cloak + torso culled in FPP), audio starving <43 fps, crack clipping, pause/victory/chevron HUD overlaps; trailer mode hides all HUD. Not tested on a phone.

### 2026-12-11 · Claude Code (Sonnet 5.5) — Block 6: spin fixes (pillar colliders, forced 180 flips, lock-on singularity, emulated drag, TiltPivot), 12-FPS anime stepping, twin moons, Tab 8 accordions + `T` live tuner, Aura Flex (hold J/ATK or `U`)
VERIFY_PASSED, combat_test 815 ok / 0 fail, GPU PLAYTEST_PASS (85 ok); not device-tested. Region 0 sky darkened so the moons read. OPEN: repo is still mid-`git am` (empty patch, user to resolve); `flame_p5_pvp.gd` PvP camera still lerps yaw in the old degree form (outside file lock).

### 2026-12-11 · Claude Code (Sonnet 5.5) — Block 6B: P5 pause camera yaw (`flame_p5_pvp.gd`)
VERIFY_PASSED, combat_test 827 ok / 0 fail, GPU PLAYTEST_PASS (85 ok); not device-tested. Pause orbit is shortest-arc with a clamped weight and 40 deg/frame cap; resume restores the pre-pause `cam_rot_y`.

### 2026-12-11 · Claude Code (Sonnet 5.5) — Lighting Phase A: camera-relative anime key (`light_rig.gd`), unshaded cel shader, screen-space outline, `lighting_test.gd` gate [8]
New Tab 8 knobs: `light_cam_follow` .7, `light_key_yaw_offset` 35, `light_key_pitch` 40, `light_key_smooth` 12, `light_backlit_boost` .5, `npr_shadow_floor` .04, `npr_band_softness` .01, `npr_terminator_enabled`/`_width` on/.05 (off on LOW), `npr_rim_width` .22, `npr_rim_strength` .9, `npr_outline_px`/`_min_px`/`_max_px`/`_tint` 2/1/4/.03; `vertex_shadow_bias` default 0 -> 1 (old saves keep 0). Veil is now opaque cel. OPEN: fighters = 43 surfaces + 35 ink passes (~78 draws, budget 60; LOW gained the 35); not phone-tested.

### 2026-12-11 · Claude Code (Sonnet 5.5) — Phase A.5: merged fighter surfaces, profile `schema_version` 2, tri budget test, rule-mirror gate, `tools/lighting_turntable.tscn`
VERIFY_PASSED, GPU PLAYTEST_PASS (85 ok); not phone-tested. Fighters ~78 -> 22 draws with outlines on all tiers (worst pairing 24); worst-case duel 4,276 tris (demo hero drawn 3,148 / 3,868 in file). Fighter colour = palette index in UV2 (`data/ink_palette.json`, append only). `..._Detail` meshes are never shown (pre-existing exact-name slot rule). Turntable: `godot --path . --resolution 960x540 res://tools/lighting_turntable.tscn`. Next: Phase B, after user's phone review.

### 2026-12-12 · Claude Code (Sonnet 5.5) — Block 0 (Crimson Cathedral): `fx_rig.gd` fake VFX lights, hit flash, blob shadows
VERIFY_PASSED, GPU PLAYTEST_PASS, lighting gate extended (fx envelope/slots/flash/blob/pools/no-screen-read); not phone-tested. Two fake point lights are global vec4s (`fx_light0/1_pos/col`) read by the fighter cel shader via `FxRig.LIGHT_GLSL` (two hard bands, world space); LOW = 1 light, MID+ = 2; pulses come from spell casts, Flame/Eclipse awakening, clashes, parry shockwaves and super parry (attack/hold/decay curve, never pops; a weak pulse cannot steal a strong one). Hit flash = instance uniform `hit_flash` (index 3, cel shader only), 2-3 frames at a 60 Hz reference in real time, colour from `FEEL_EVENTS[...].flash_kind` (red_white/crimson_vignette = crimson, else bone-white); wired at rival hits, boss-on-player hits and `_kill_rival`. Blob shadow = pool of 4 hard-ellipse quads, ground ray per physics tick, shrinks/fades with height, hidden on ragdoll/KO. New `fx_` keys (7 sliders, 3 toggles) file under Tab 8 SHADERS & ANIME LOOK; no schema bump (no default changed). **OPEN (deferred to Block 3, on purpose):** the arena half of the fake lights. Landmarks/floor are `StandardMaterial3D` and `story_test.gd` bans custom shaders there; Block 3 rewrites the arena materials and that assertion, and will include `FxRig.LIGHT_GLSL`. `FEEL_EVENTS` is still not consumed for hitstop/zoom/SFX (only `flash_kind`/`flash_f` now). `use_demo_fighter` ("Play as Void Wanderer") already exists and serves `hero.glb` requests from `demo_fighter.glb`; Block 1 must keep that toggle meaningful when `hero.glb` becomes the new Void Wanderer.

### 2026-12-12 · Claude Code (Sonnet 5.5) — Block 1 (Crimson Cathedral): Void Wanderer rebuilt into `hero.glb`, hit flash on every damage source
Built by `tools/build_character.py` (HERO style only; boss GLBs and `demo_fighter.glb` untouched, `boss_apex.glb` not regenerated). `hero.glb`: 2,300 tris (was 1,904 in file / 1,156 drawn), 6 meshes, 22 bones, all clips kept; worst duel with the demo hero is still 4,276. **Finding:** a `..._Detail` mesh is never shown, so the old hero's star, halo, clasp and trim never drew. For HERO the builder now folds every accent part into its slot's own mesh (`merged_node_name(..., fold_details)`); they ride per-vertex palette indices, so no draw call is added. Look: glossy obsidian orb (new palette `WandererGlass`, B spec glint), white-gold 4-point star, thin emissive gold halo ring on the Halo bone (new palette `HaloGold`, kind `star`), gold knot clasp, five bone-white wraps per forearm, white sash tails on the Veil bones, hakama trousers with white shin wraps, torn hem teeth. The shared skull/jaw/eye-slit body parts and the ash shoulder yoke are skipped for HERO. `ink_palette.json` is now 33 of 48 (append only). Vertex share: 66% dark, 22% bone-white, 11% gold. Weapon slot still carries the odachi (the sheet shows him unarmed; left for gameplay). **Toggle:** `use_demo_fighter` stays the key and **defaults ON (demo_fighter.glb)**; its Tab 8 label is now "Player model: ON = demo_fighter.glb, OFF = hero.glb". Turn it OFF to see the new Void Wanderer. **Fix:** the hit flash now lives in `CharacterBody3D.take_damage(amount, flash_event="")` (one choke point: rival strikes, PvP hits, the immortal sandbox and KO all flash; a 0-damage call does not); `lighting_test.gd` `_check_damage_flash_paths()` tests it live and source-scans every function that writes HP, failing if one never reaches `fx_hit_flash`/`_dent_rival`. `character_test.gd` `check_void_wanderer()` locks no hidden Detail meshes, palette entries and colour shares. Contact sheet: `art/reference/contact_sheets/block1_void_wanderer.png` (not committed, `art/reference/` is gitignored). The sheets for the Void Wanderer and Gilded Veil have not been supplied; split_screen_climax and shockwave_clash were the references. **BLOCK 4 MUST** drive hitstop, zoom and SFX from the existing `FEEL_EVENTS` fields (`CombatData.get_feel_event(id)`), not a parallel table; only `flash_kind`/`flash_f` are consumed today. Not phone-tested; Redmi FPS numbers are required before Block 2.

### 2026-12-13 · Claude Code (Sonnet 5.5) — F1: performance overlay + one-tap benchmark (run "make it feel like anime")
`perf_hud.gd` is a child Control of DevStudio (no CanvasLayer). Toggle: Tab 8 "Performance Overlay" (`perf_overlay`, default off, under AUDIO & PERF) or a 3-finger tap (all three land within 120 ms and lift within 250 ms without dragging; 3-finger tap also cancels a running benchmark). 4 Hz text; frame times from the wall clock. Shows FPS / 1 s / 1% low, frame-CPU-physics-GPU ms, draws/objects/primitives, VRAM/static, nodes/orphans/VFX, tier/scale/thermal, refresh rate; unavailable values print "n/a" (static memory is 0 in release builds). Tab 8 "RUN BENCHMARK" = 60 s bot fight per region (2 s warm-up) at the current tier with auto-quality, thermal guard off and immortal on, then a results card and `user://bench_<date>.json` (avg / 1% low / min / worst ms per region, top 3 spikes with the bot action and VFX count). The saved profile and live tuning are restored byte for byte; refused during a PvP match. `perf_test.gd` (verify gate [9]) runs it at 5 s per region. PC check (Quadro T2000, MID, 60 Hz vsync, 8 s per region): avg 60 all regions, but one-off ~90-97 ms hitches in Regions 0 and 1 (not investigated; first-use shader compile is a guess), and whole-frame draw calls read 140-330. Not phone-tested.
**Run order (user-approved):** F1 done -> **F1.5 "Frame & Clarity"** -> F2 -> F7, stop after each; push only after verify, never main. Then resume the 5-milestone run at its jungle stage (FPP and models first if not done); the user will re-attach `ssz_5_milestone_spec.md` and its override file. **Answers:** ink invert = option A (fighters + outlines read `fx_ink_invert`; F1.5 moves arenas to a shared cel shader, so they can then read it too); debris = 40 visible on LOW, at most 8 with physics; F6 builds and tests on a free CC0 humanoid GLB (Blender 5.3).
**F1.5 scope:** (a) camera framing: player ~30-40% of screen height in normal combat, lock-on frames both fighters, pull out only for launches/dashes/big spells; `cam_` sliders in Tab 8; do not touch the Block 6 spin fix or P5 pause camera. (b) lift the `story_test.gd` landmark shader ban: ONE shared cel ShaderMaterial per region (light rig, shadow tint, hatching, outlines on large shapes, reads `fx_ink_invert` + fake lights), test enforces shared/no per-mesh shaders, all 3 regions inside draw budget. (c) VFX clutter: at most 2 telegraph rings, thin ink-bordered, player's own dimmed, no effect over ~35% of screen except the Ink Flash. (d) HUD: "Player HUD" (HP, posture, mana, combo only) as default, debug text only in "Dev HUD". (e) bug: white flat quads floating in Gothic Eclipse (likely water or floor pieces). Stills: same 4 camera views before/after in each region.

### 2026-12-13 · Claude Code (Sonnet 5.5) — F1.5 "Frame & Clarity"
**Draws:** `arena_batch.gd` merges every static arena mesh (floor, scene props, curated blocks, gates, landmarks) into ONE surface in the region's shared material (`arena_cel.gd`, unshaded cel + ink outline, reads `fx_ink_invert` and the fake lights). Sources keep physics/destruction with `layers = 0`; hiding, freeing or recolouring one rebuilds the batch. Sun shadows are now OFF on every tier (nothing receives them). Idle duel view, 3D/shadow/HUD draws: LOW 56-34-42/0/~82 -> 16/0/56; MID+HIGH 56-34-42/47-84/~82 -> 16/0/56. Mid-fight on MID: 3D 33-46, shadow 0, HUD ~64. Overlay + benchmark card split draws by pass (3D/shadow/HUD exact; opaque/transparent/outline is a scene-walk estimate) and list top sources (overlay 10, card 3 per region).
**Warm-up:** `shader_warmup.gd` renders each new mesh/material pair once behind a 3-frame curtain at region load. Pipeline compiles during a benchmark run 14 -> 3 (all at load). The F1 run's ~90 ms mid-fight hitches did NOT reproduce on the baseline (worst 19/26/18 ms before, 30/20/18 after, 12 s per region, driver shader cache off), so no worst-frame gain is claimed; region load still costs one ~200 ms frame.
**Framing:** `cam_frame_distance/height/fov`, `cam_pullout`, `cam_lock_spread` (Tab 8 CAMERA). Fighter ~34% of screen height; pull-out on dash, launch, spell, Eclipse. Spin fix and P5 camera untouched.
**Clarity:** max 2 rings (telegraph counts as one), thin ink-bordered, own rings dimmed, ring size capped to the screen, awakening dome capped, arena fake-light tint reduced. Player HUD is default; `hud_dev` (Tab 8) restores telemetry, nameplates, minimap. White quads in Gothic were the water shader banding interpolated vertex height; crests are now per-pixel thin lines.
Gate: `f15_test.gd` (verify [10]). VERIFY_PASSED, GPU PLAYTEST_PASS (before the last ring-trim edit, re-run at commit). Not phone-tested.

### 2026-12-14 · Claude Code (Sonnet 5.5) — Block A (anime run): no teleports, visible arena walls, camera zones
VERIFY_PASSED (new gate [11] `arena_test.gd`), GPU PLAYTEST_PASS; not phone-tested. Invisible 46 m clamp removed: `arena_bounds.gd` builds a visible 30 m wall per region (`world_arena_radius_0..2`, 92 m), wall-run refused on it above 12 m; only y < -4 rescues. Landmarks/curated props spread outward; shortcut gates stand against the wall and arrive beside the matching gate, not the centre. Rival leash `ai_leash_radius`. View = `camera_zone.gd`/`camera_zones.gd` (Tab 6, `user://camera_zones.json`) or the FPP/TPP button (`cam_view_lock`); HYBRID and `camera_mode` are gone. OPEN (user decision): spec says FPP hides only head/mask/halo, but a visible torso covers 60% of the screen after punches, so torso+cloak stay culled unless Tab 8 `fpp_show_torso`. Plan for blocks B-D approved (look values in the Tab 5 editor only; hands go into `hero.glb`, which becomes the default). `tools/block_stills.gd -- <label>` takes the before/after stills.

### 2026-12-14 · Claude Code (Sonnet 5.5) — Block B (anime run): Anime Look Kit
VERIFY_PASSED (new gate [12] `look_test.gd`), GPU PLAYTEST_PASS; not phone-tested. Looks are data (`data/looks/*.json`, overlay `user://looks/`), applied only by `look_director.gd`, edited in Tab 5 (`look_editor.gd`); the look owns the shared Tab 8 lighting values (`LookLibrary.SHARED_KEYS`). Painted shadows/AO/floor lines are baked into the arena batch (`arena_paint.gd`), sky is `look_sky.gdshader`, spell shots/flame domes use `cel_fx.gdshader`, `look_fx.gd` caps effect screen share (`fx_max_screen`). Recipes: `docs/ANIME_LOOK_BIBLE.md`. Two timing-dependent checks made deterministic: `combat_test.gd` runs at `--fixed-fps 60`; `f15_test.gd` hides the HUD during its ring check. Block C next, incl. the cloak spring-bone spike fix and revisiting the FPP torso.

### 2026-12-14 · Claude Code (Sonnet 5.5) — Block C (anime run): fists, hand-drawn punches, cloak fix
VERIFY_PASSED (new gate [13] `punch_test.gd`), GPU PLAYTEST_PASS 3/3; not phone-tested. `hero.glb` (2,636 tris) is now the default (`use_demo_fighter` false, profile schema 3 migrates the old default), unarmed, with modelled fists, `fist_idle`/punch clips and `_fpp` variants. `punch_fx.gd`: vertex smear (instance uniforms 6/7), pooled fist copies, speed lines + starburst, chained punches open on the extended drawing, smaller smoke and hit light while punching. First person discards own pixels nearer than `fpp_near_cut` (instance uniform 8). Cloak spring is sub-stepped, clamped and reset on a position snap. Torso in FPP stays off: it passes the lens check only because the forward eye pushes the arms out of frame. The playtest guard check now waits for recovery (mid-recovery reads ~23%, limit 20%). Also: screen cap on rings/arcs/comic burst/hurt frame (re-applied before draw, after tweens), Region 3 water shallow and see-through, arena bakes once per region/look and is cached for the session (PC headless: 27-48 ms first load, ~5 ms after; phone not measured, no disk cache).

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block P stop 1: performance regression
VERIFY_PASSED (new gates [14] baked arenas, [15] GDScript warnings), GPU PLAYTEST_PASS; not phone-tested. Causes measured on PC, seeded bot fight: CPU 1.2 ms/frame on F1, 2.06 on 7d84eb4, 1.18-1.23 now. Main one was `arena_batch.gd` re-walking ~200 meshes every frame; smashed pillars also re-baked the arena mid-fight. Arenas are now baked by `tools/bake_arenas.gd` into `data/baked/` (re-bake and commit after any look/layout/bake-code change), smashed pieces are masked in the shader, player-built blocks use a second small batch, Region 3 water is painted by the floor shader, `discard` exists only in the FPP fighter materials. Benchmark measures 1 s after a region is loaded, reports load ms and script/GPU ms; Tab 8 "A/B FEATURE COST" prices each feature (~15 min). OPEN: phone numbers (target iQOO ULTRA >= 105 avg / >= 45 low) decide Block P stop 2; the PC cannot see tiled-GPU cost. Found, not fixed: the see-through squash of pillars in front of the camera has done nothing since F1.5 batched them. `text_edit.cpp p_gutter=-1`: nothing in the project touches the script editor, treated as an engine editor bug. Block G starts only after P passes.

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block X: proximity FPP/TPP (run "any phone", plan: X -> O -> G -> D)
VERIFY_PASSED, GPU PLAYTEST_PASS; not phone-tested. Block P passed on the iQOO 12 (118 avg, 53-54 1% low); Redmi pending. Why AUTO never switched: it only followed camera zones, none ship, and Block A had removed the distance camera (not an Area3D/physics problem). View order is now button lock > zone > proximity (`character_body_3d.gd`): FPP within `cam_fpp_enter_radius` 4 m of the locked else nearest rival, TPP past `cam_fpp_exit_radius` 5.5 m, `cam_fpp_min_hold` 0.8 s, height gap over 3 m ignored, held during your swing/dash (user's choice); without lock-on, entry turns the view to the rival while the blink is shut (`cam_fpp_face_rival`). `fpp_ring.gd` draws both radii (one draw, `cam_show_fpp_ring`). Profile schema 4 resets a saved view lock to AUTO. `VIEW:` log line per change and an overlay line. Benchmark follows AUTO and reports first-person %, so its numbers are not one-to-one with pre-X runs (FPP runs the fighter `discard` shader). Fixed: `look_fx.coverage` called any tiny particle beside the lens "100% of screen" and shrank it away. `arena_test.gd` has the six proximity acceptance checks. NEXT: Block O stop 1 (governor, calibration, A/B fix, APK); user approved installing Android SDK/JDK17/export templates into home and accepting licences. Block G needs reference frames in `art/reference/tunnel_fight/` (none yet).

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block O stop 1: any phone (user asked for O -> G -> D back to back, phone checks tonight)
VERIFY_PASSED [0]-[15], GPU PLAYTEST_PASS. `perf_governor.gd` (mobile only; toggle `perf_governor_enabled`): render scale 0.05/s inside `perf_scale_min..max`, then per hot minute cheap sky/floor shading (`perf_cheap` global) and cap 120 -> 90 -> 60; 90 only if the screen really switches (`display_refresh.gd`, Surface.setFrameRate); never changes tier or the saved profile; supersedes the old thermal guard (kept, off by default). `calibration.gd`: first launch on a phone runs a 12 s Gothic fight and saves tier/scale/cap per `OS.get_model_name()` in `user://device_tune.json`. A/B is random order x3, median GPU ms, "?" when unreliable, 20 s rests (~13 min). Tab 8 adds 15 MIN SUSTAINED and TUNE FOR THIS PHONE; benchmark adds pacing. APK: `bash tools/export_android.sh` -> `build/ssz-debug.apk` (30 MB, debug signed, appCategory game — the old preset value was "accessibility"). Toolchain in `~/Android` and `~/.local/share/godot/export_templates/4.7.1.stable`; editor settings backup `editor_settings-4.7.tres.before-apk`. PENDING PHONE: APK boot, refresh-rate switching, first-launch tuning, iQOO 15-min sustained, iQOO/Redmi benchmark + A/B (APK and editor app). NEXT: O7 tier table, then Block G.

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block O stop 2: tier table
VERIFY_PASSED, GPU PLAYTEST_PASS. `QUALITY_TIERS` gained `cheap` (LOW only: one cloud band, flat floor half-tone, no lit edge lip; painted floor and outlines kept). PENDING PHONE: acceptance numbers (iQOO ULTRA avg >= 110 / 1% low >= 50, 15 min stable >= 90 cap; Redmi LOW 0.65 avg >= 55 / low >= 40) and the A/B that may change what LOW drops. NEXT: Block G (frames are in `art/reference/tunnel_fight/`; `art/.gdignore` keeps them out of builds).
