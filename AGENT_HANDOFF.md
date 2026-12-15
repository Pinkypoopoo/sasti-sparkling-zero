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

Entries before 2026-12-14 are in `docs/archive/AGENT_HANDOFF_2026-12-10_to_13.md`.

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

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block G-a: beat grades, hard shadows, Style Match
VERIFY_PASSED (new gate [16] `fight_test.gd`), GPU PLAYTEST_PASS; not phone-tested. `grade.gdshaderinc` is in every shader we own (new shaders must include it or [16] fails); engine StandardMaterial3D colours and fog are swapped on the cut instead of being rewritten into one shader (deviation from plan, lower risk), and the region LUT is off while a grade shows. `fight_director.gd`: `player.moment(id)` -> `data/grades/moments.json` (grade, seconds, blend, priority, cooldown); seven presets incl. violet_night and drab_green (user approved), edited in Tab 5. Under a grade: bigger harder shadows, thinner brighter rim, thicker lines; vignette + 12 fps grain (none on LOW) on the HUD canvas. Style Match: `tools/style_match.gd` (captures) + `tools/style_match.py` (measure/fit/adjust/compare); frames and sheets stay in the ignored `art/reference/`. Matched within ~1 point on deep shadow and mean luma for most beats; hue distance stays high for violet/drab (the frames hold several hues, a grade has one ramp). PENDING PHONE: cost of an active grade. NEXT: G-b camera director + speed effects.

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block G-b: camera director, speed tunnel, dash copies
VERIFY_PASSED, GPU PLAYTEST_PASS; not phone-tested. `data/grades/shots.json`: push_in, dutch_close, low_heroic, top_down_drop, whip_follow, started by `moments.json` "camera" with rank + `cam_shot_gap`; strength `cam_drama` (Tab 8, 0.8 = ~18 deg roll / ~88 lens), values and TEST in Tab 5. Shots are offsets added in `character_body_3d._process`; in first person only roll (halved) and lens. `speed_tunnel.gdshader` on one tube under the camera during dash / over `fx_speed_threshold`, off on LOW; dashes leave ink copies from the punch pool. PENDING PHONE: how the shots feel, streak cost. NEXT: G-c wall slams + blood.

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block G-c: wall slams and ink blood
VERIFY_PASSED, GPU PLAYTEST_PASS; not phone-tested. `impact_fx.gd` (child of the director): cracks, floor splats and drops as three MultiMeshes (caps 6 / 24 / 40, three draws); dust and concrete chunks reuse the dash_vfx pools and caps. A rival knocked faster than `fx_slam_speed` head-on into a prop or the arena edge is pinned `fx_slam_hold` s, squashed, no AI, 1 s repeat guard; only rivals are pinned (the player only bleeds). `fx_blood_level` 0/1/2, `fx_blood_crimson` (default ink black). PENDING PHONE: how often slams happen in real play (tune `fx_slam_speed`), cost.

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block G regression check against Block O (PC, Intel UHD, 960x540, HIGH, 12 s x 3 regions, runs alternated)
GPU ms O 2.63/2.18/2.50 (Cathedral/Megastructure/Gothic). All G effects off: +2% (CPU +1-2%) = inside the 5% limit; the grade code alone is ~1.4%. Effects on (bench bot keeps a beat on screen about a third of the time): 2.82/2.43/2.72 = +7/+11/+9%, CPU +9%. **Over the 5% limit while beats fire constantly.** Fixed on the way: the vignette and grain were full-screen canvas draws (+0.1-0.25 ms on this GPU whatever their size) and are now inside `grade_view` in the shaders (`GRADE_VIEW(c)` macro, needs fragment()); the engine-material list is cached instead of walking the scene per cut. Grades cost the most; shots, blood, tunnel are ~0 here. `tools/style_match.py adjust` loop re-run after the change (deep shadow/luma within ~1 point again). **G-d (road-tunnel arena) NOT built: O's numbers leave no room.** PENDING PHONE: A/B rows "beat grades", "speed tunnel", "blood + wall slams", "camera shots" on iQOO + Redmi; if grades cost over 5% there, options: default `fx_beat_grades` off on LOW, or shorter beats.

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block D: elemental WEAVE magic
VERIFY_PASSED (new gate [17] `magic_test.gd`, 124 checks), GPU PLAYTEST_PASS; not phone-tested. `elemental_magic.gd` (child of the combat node, `combat.magic`): flick on the left orb picks the element (UP fire, DOWN stone, LEFT water, RIGHT air, last flick wins, no step dash), the lift casts it; intensity = thumb-down time / `magic_hold_s` through `magic_curve` (hold before or after the flick). Size, speed, damage, mana grow with it (per-element sliders `magic_<e>_size/_size_max/_speed/_speed_max/_dmg/_mana`, growth sliders, thresholds `magic_th1-3`: stage 0-3). Fire burns and (stage 2+) explodes; water slows and pushes; air long hitstun and (stage 2+) pulls; stone is HEAVY (breaks guard) with huge knockback so it feeds wall slams. Stage 3 cuts to the element's grade (`magic_fire/water/air/stone` in moments.json). Pooled: the combat script's 6 projectiles + one charge orb (shrunk in FPP). Not enough mana casts at the intensity it can pay for; under the quick-cast cost nothing happens. `magic_mode` 0 restores the Runic weave (default is 1). Impacts use existing FEEL_EVENTS ids (contract locked, none added). PENDING PHONE: feel of hold times, thumb flicks on glass, mana balance.

### 2026-12-15 · Claude Code (Sonnet 5.5) — end of the unattended run: APK + phone checklist
`bash tools/export_android.sh` rebuilt `build/ssz-debug.apk` (30 MB, git-ignored) from the Block D commit: exported pack boots from an empty folder, new shaders, grades, shots and scripts inside, no `art/reference` inside. The one combined checklist for the iQOO and Redmi (install steps, the exact benchmark / A/B / 15 min runs, acceptance numbers) is `docs/PHONE_CHECKLIST_2026-12-15.md`. Every phone item stays PENDING PHONE until those numbers come back. Not built: G-d (road-tunnel arena), because Block G's own cost already exceeds the 5% limit while beats fire constantly.

### 2026-12-15 · Claude Code (Sonnet 5.5) — Tooling block (lanes, automation, Gemini); no gameplay change
Checked: shellcheck/fish/systemd-analyze clean, sandbox test of pre-push + merge routine, perf_test covers the auto benchmark, verify.sh passed. Setup steps: `docs/TOOLING_SETUP_2026-12-15.md`. **Lanes:** `docs/AGENT_LANES.md`, allow lists `tools/lanes/*.allow`, `tools/merge_lane.sh <lane>`, pre-push hook `tools/hooks/pre-push` (install with `tools/install_hooks.sh`; main always blocked; patch-1 and lane/* need a verify.sh pass on the exact tree, stamps in `.git/ssz_verify_stamps` written by verify.sh). **Automation:** `auto_bench.gd` (child of DevStudio; runs a 20 s/region benchmark after 5 s idle when `build_id.json` has a hash not yet measured, saves `Documents/ssz_bench/<device>_<hash>.json`; Tab 8 `perf_auto_bench`; never on PC unless `SSZ_AUTO_BENCH=1`), `tools/termux/ssz-{watch,report,aliases}`, `tools/systemd/ssz-claude.service` + `tools/install_autostart.fish`; `build_id.json` is git-ignored and written by ssz-watch and export_android.sh. **Gemini:** `tools/ask_gemini.fish`, output in git-ignored `ai_out/`; rules in AGENTS.md sections 4-6. PENDING PHONE: auto-benchmark run and file save, Termux scripts, token upload to `bench-results`, service on the laptop.

### 2026-12-15 · Claude Code (Sonnet 5.5) — F6 lane scoped, ruleset steps (docs only)
`lane/f6-import-tool` = AI-mesh import pipeline: allowed `art/import_ai_mesh.py`, `art/IMPORT_AI_MESH.md`, `tests/f6/*`; kickoff prompt updated. No "deformity audit" exists in the repo, so the prompt makes the lane write one under `tests/f6/`. `docs/TOOLING_SETUP_2026-12-15.md` gained the GitHub ruleset steps (main: no updates/deletes/force; patch-1: no deletes/force). APK rebuilt after this commit with build id (see chat for path).

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block V stop 0: VRM addon spike (anime characters)
VERIFY_PASSED, GPU PLAYTEST_PASS. Added `addons/vrm` (v2.0.1) + `addons/Godot-MToon-Shader` (v3.4.0), both **MIT** (pins and notes in `addons/VERSIONS.md`), enabled in `project.godot`; `check_warnings.gd` skips `res://addons/` and no longer reloads itself (that crashed Godot 4.7.1 with the plugins on). Proven on 4.7.1: headless import of a VRM works; scene = `VRMTopLevel` > Skeleton3D (Godot humanoid bone names: Hips, Spine, LeftUpperArm...) + meshes + `VRMSecondary` (spring chains as `VRMSpringBone` resources, `joint_nodes` are bone-name strings, runtime states have `reset(skel)`). Test model: **AvatarSample_D_Darkness.vrm**, CC0 (embedded meta read: CC0, Everyone, commercial + modification + redistribution allowed), source/sha256 in `models/vrm/CREDITS.md`; `.vrm` files are git-ignored (21 MB). Measured raw: 33,750 tris, 63 surfaces (46 are hair), 148 bones, 26 spring chains / 100 joints, 10 MToon textures up to 2048 px: the converter must merge to a handful of surfaces and decimate for HIGH (<= 20k) as well as LOW (<= 6k). Next: stop 1 (converter + `vrm_test.gd` gate [18]). No `bench-results` branch exists yet (no phone numbers).

### 2026-12-15 · Claude Code (Sonnet 5.5) — Block V stop 1: VRM converter (anime characters)
VERIFY_PASSED (new gate [18] `vrm_test.gd`), GPU PLAYTEST_PASS. `tools/vrm_convert.gd -- <name>` (core: `vrm_converter.gd`, tables: `vrm_map.gd`, no class_name: use `preload`) turns `models/vrm/<name>.vrm` into `models/vrm/<name>.fighter.scn` (+ `.face.png`). Measured on AvatarSample_D_Darkness (CC0): 33,750 tris / 63 surfaces / 148 bones -> **17,376 tris HIGH, 5,698 LOW**, 5 surfaces = **9 draw calls** (cel + ink pass per region, one unlit face-detail surface), 24-colour palette. How: surfaces flattened, humanoid bones renamed to OUR names (Arm_R, Elbow_R, Hand_R, Hip_L, Knee_L, Foot_L, Chest = UpperChest...; spring joints, colliders and the humanoid BoneMap renamed too), triangles split by bone region into `Slot_HeadMask_HERO`, `Slot_UpperGarb_HERO`, `Slot_LowerSkirt_HERO`, `Slot_VeilCloak_HERO` and an unslotted `VRM_Arms` (hands stay visible in FPP); colours = vertex albedo sampled and median-cut to a per-model palette in UV2.x (hair = new ink kind 7); face-skin normals baked to a head sphere (bake-time `--face-blend`, not a runtime slider); eyes/brows/mouth packed into one atlas; per-region meshopt LODs, greedy step-down with face/hair protected. LOW meshes ride in root meta `vrm_fighter.low_meshes`; palette/kinds/atlas path too. Surfaces carry placeholder materials named `VrmCel` / `VrmFace`: the runtime builds the real materials (stop 2). Raw `.vrm` git-ignored and excluded from exports (`*.vrm` in export_presets). Not yet: retargeted clips, runtime loading, Tab 8 toggle, spring guard, stills (stop 2/3).
VERIFY_PASSED (new gate [19] `vrm_runtime_test.gd`), GPU PLAYTEST_PASS; not phone-tested, no stills yet (stop 3). Runtime = `vrm_fighter.gd` (static helpers, `preload` const `VrmFighter` in `character_body_3d.gd`): `swap_custom_model` runs `VrmFighter.prepare` on a `.fighter.scn` before it enters the tree (palette cel material = a duplicate of `anime_mat`, so looks/grades/rim/outline pass/hit flash/near-cut/fake lights apply; shader gets ink kind 7 hair rim via `hair_rim_boost`; a separate unlit face-detail shader for eyes/brows/mouth with grade + hit flash; cached `vrm:<name>` entry in `_cel_mat_cache` so `_sync_cel_materials` keeps it in step). Clips: every clip of the procedural fighter that would be worn (`_resolve_model_path(HERO_MODEL_PATH)`) is retargeted once per model into the scene's AnimationPlayer (rest-frame conjugation, hips travel / height fit); measured worst limb error vs the hero over 6 clips x 3 times = **6.1 deg** (gate limit 12). Height fit scales the model to the procedural height (`vrm_fit_scale`, applied in `apply_character_proportions`). Springs: capped joints (`vrm_spring_joints`, default 24, 0 on LOW), physics-tick modifier mode, `reset_cloak()` (teleport/respawn/region change/dash, `cloak_snap_m`) also resets VRM spring tails; LOW tier swaps in the 6k meshes. Slots: VRM slot meshes carry meta `vrm_slot` and show for HERO/VEIL/MASKLESS styles, hide for NONE. Tab 8 (section Look): `fighter_model` 0 procedural / 1 VRM (default 0; resolves the player AND rivals to the first converted fighter via `override_path`; also reseats on change through `_sync_demo_fighter`), `vrm_hair_rim`, `vrm_spring_joints`. Face normal blend stays bake-time (`--face-blend`), not a slider. Not done: stills, perf numbers, guide, APK (stop 3). PENDING PHONE: how retargeted moves read, spring cost on Redmi.
VERIFY_PASSED, GPU PLAYTEST_PASS (stop 3 of Block V). Fixed on the way: a VRM faces +Z while our rig faces -Z (the hero GLB's armature is turned), so VRM roots get `VrmFighter.FACING_TURN` (PI) for the player and rivals; the retarget itself is skeleton-local and was already right. Stills: `tools/vrm_stills.gd -- <label>` (real display) saves procedural vs VRM front, 3/4, side, back, face, FPP idle and punch into `/tmp/ssz_stills/<label>/`. Looks: cel bands, hatch, ink outline, rim and unlit eyes all work on the VRM; known flaws: lace/collar patches from flat palette, FPP hands are the model's sleeves. Numbers (PC Quadro T2000, HIGH, 960x540, fighter_model 0 -> 1): GPU 2.79/2.42/2.72 -> 2.96/2.52/3.04 ms, CPU 1.19 -> 1.21 ms, 60 fps both; fighter = 17,376 tris (x2 with the ink pass) vs ~1k, 9 draw calls (budget 12); LOW = 5,698 tris. Guide: `docs/VRM_CHARACTER_GUIDE.md`; phone rows in checklist section 4b. PENDING PHONE: everything on devices.
