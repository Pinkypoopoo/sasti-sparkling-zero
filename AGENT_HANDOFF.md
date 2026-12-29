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
VERIFY_PASSED, GPU PLAYTEST_PASS (Block V2; PENDING PHONE for all feel/fps). (1) Textures: the converter packs every body texture (face skin, body skin, clothes, hair; tint baked) into `<name>.albedo.png` (2048) + `<name>.albedo_low.png` (1024, LOW tier), shelf-packed with padding, face tile boosted (test model: 2048 body textures end up at scale 0.43). It writes `.png.import` files first (VRAM compressed, mipmaps) so the headless `--import` makes ETC2/ASTC (+BC on desktop); gate [18] checks compressed + mipmapped + <= 2048. Shader: `use_albedo_tex` / `albedo_tex` in the shared cel shader replace the palette colour (palette index still drives ink kind, hair rim). Per-model default `--mode texture|palette` in the scene meta; Tab 8 `vrm_albedo` 0 model default / 1 palette / 2 texture. Measured (PC): texture mode = +0.67 MB texture memory on LOW, +2.0 MB on HIGH over palette; LOW GPU ms procedural 2.20/1.88/2.10, VRM palette 2.15/1.86/2.10, VRM texture 2.23/1.90/2.12 (noise level), CPU +0.05 ms. The 1024 lossless face atlas (4 MB) is now the biggest VRM texture cost on LOW (could be VRAM compressed or halved later). (2) Fists: `vrm_fighter.gd` poses the finger bones (rig built from rest frames, one write per change, blend 12/s): fist by default, open while casting (`_cast_active`); rivals get fixed fists. `is_unarmed()` is now true for VRM fighters so they use the fist guard/punch clips, `punch_fx` smears and contact FX. FPP: the near-cut now applies to VRM (look_director), spares bare-hand vertices (UV2.y = 1) and hides sleeve cuffs near the wrist (UV2.y = 2, hidden in FPP); hand ink is thicker via `vrm_hand_outline` (default 1.4; the shared outline material's `hand_boost`, only while `fpp_near` > 0); hands scaled `vrm_fpp_hand_scale` 2.2 in FPP; FPP clips drop/spread the arms (`vrm_fpp_arm_drop` 28, `vrm_fpp_arm_spread` 14, baked into the retargeted `*_fpp` clips, library rebuilt on change). BUG FIXED on the way: the procedural rig's `_L` bones sit on the character's anatomical RIGHT (fighter faces -Z, Arm_L at +X), so VRM Left/Right bones are now named `_R`/`_L` (vrm_map TO_OURS swapped) and the retarget turns poses 180 deg about Y (`FRAME_TURN`); before this every VRM pose was mirrored/back-to-front (the V stop 2 stills hid it). (3) Outline cost: the converter now splits cel surfaces into `VrmCel` (ink pass: body, face, outer hair shell by radial-shell test, outfit) and `VrmCelFlat` (no ink pass: inner hair strands, accessories < 12 cm, hair strands < 6 cm); flat materials carry meta `no_outline` and `_sync_cel_materials` keeps them out of the ink pass. Test model: HIGH 19,269 tris (14,939 with ink pass + 2,522 flat + eyes etc.) so drawn tris incl. ink = 34,208 vs 34,752 before (-1.6%), draw calls 10 vs 9 (budget 12); LOW 5,514. The saving is small because only 13% of the triangles are inner/accessory and the LOD picker spent the freed budget on more geometry; raise `OUTER_SHELL` in vrm_converter.gd for more. (4) VRM stays OFF by default (`fighter_model` 0) until the user's phone numbers are in. New helper `tools/publish_apk.sh` (called by `tools/export_android.sh`): uploads the APK as a GitHub pre-release `apk-<hash>`, notes = commit subject, keeps the newest 3 `apk-*` pre-releases (first release: apk-8f4817b).
VERIFY_PASSED (Block V3, face atlas): the face-detail atlas is now VRAM compressed with mipmaps (converter writes the `.import`) and has a half-size twin `<name>.face_low.png` (512) used on LOW (`vrm_fighter._face_material`, shader sampler now mipmapped). Gate [18] checks both. VRM texture mode VRAM over procedural (PC): LOW +4.67 -> +1.00 MB, HIGH +13.04 -> +10.71 MB. Face stills unchanged by eye. PENDING PHONE: face readability at 512 on the Redmi.
VERIFY_PASSED (docs block): `docs/BACKLOG.md`, `.claude/rules/work-loop.md` (+ `.agents` mirror), `docs/PROJECT_STATE.md` added. G-perf re-measured in one session, alternating `fx_beat_grades` on/off (HIGH 960x540, 12 s x 3): GPU 2.78/2.31/2.62 -> 2.83/2.47/2.76 ms = +1.6/+6.7/+5.6% (mean +4.6%); the earlier +7/+11/+9% was against Block O numbers from another session. No shader change. Style Match was already built in G-a. User then put Block P2 (performance, from the apk-64b5e0d phone results) at the top of the backlog.
VERIFY_PASSED (new gate [20] `stall_test.gd`), GPU PLAYTEST_PASS (Block P2, performance from the apk-64b5e0d phone results; PENDING PHONE for every phone number). (1) 6.7 s freeze (iQOO, Gothic, "HYPER-ARMOR SWING!!"): NOT reproduced on PC. Forced every event in all 3 regions (3 rival counters, heavy parry, flame awakening on/off, swipes): worst frame 17-22 ms; the path has no runtime load()/instantiate, pipeline compiles were 0 on the phone, audio cues are pre-baked at start. The label is only `last_combat_action`, so the freeze may be an OS pause. Added a black box: `perf_hud.stall_context()` appends script/engine/GPU ms, memory and any OS pause/focus event (APPLICATION_PAUSED/FOCUS_OUT...) to every spike over 100 ms in the benchmark card, so the next phone run says which. Gate [20] asserts worst frame < 50 ms for those events (hook timeout in `.claude/settings.json` raised 180 -> 300 s because verify.sh now takes ~3.5 min). (2) HUD draws: the whole HUD is immediate-mode in `DevStudio._draw`; every polygon/arc/circle/line was its own canvas draw. New `hud_batch.gd` has the `draw_*` signatures but queues triangles; `_draw()` runs `_draw_all()` and flushes ONE triangle array (shapes, order kept) plus the text. Canvas draws in a fight HUD: 64 -> 13 (PC, 960x540); screenshots identical by eye. Shapes always sit under text now. (3) LOW: ink outlines OFF (tier profile `outline: false`; arena ink hull switched by `ArenaCel.set_outlines`, which ignored the tier before; FPP cut copies follow their source). "outline 8" was just the ink pass ON for LOW (rule book said outline ON; updated). No full-screen transparent quads exist: audited the visible transparent meshes in flame awakening, riposte, ultimate: only flat ground discs (5.6 m cylinder, torus ring) and blood drops. LOW sky/floor/hatch cheap paths already exist (`perf_cheap`). (4) A/B at LOW on PC (Intel UHD, scale 1.0, outlines off): everything is below noise except arena drawing +0.4-0.7 ms, render scale 0.65 +0.5-0.6 ms and look-director updates +0.1-0.3 ms of ~2.0 ms; the PC cannot rank Adreno costs, the Redmi A/B run must (PENDING PHONE). New Tab 8 bool `low_scale_055` (LOW render scale 0.55). PC LOW bench GPU ms 2.20/1.88/2.10 -> 2.02/1.81/1.97 (-8/-4/-6%). (5) Refresh rate: the game asked Android for the panel cap (60 on the Redmi) instead of the highest; new bool `display_request_max` (default on) asks for 165 Hz always (fps cap unchanged, 90 Hz special case kept) and `DisplayRefresh.request` now uses `Surface.setFrameRate(hz, 0, 1)` on Android 12+. The benchmark card prints "refresh: asked X Hz (...); screen now Y Hz". Why it matters: at 43 fps on a 60 Hz screen frames land on 16.7/33.3 ms steps (the 1% lows of 16-19 fps); a 120 Hz mode paces them evenly. (6) `bash tools/export_compat.sh` builds `build/ssz-compat.apk` (separate app "SSZ Compat", renderer gl_compatibility, patched copy only). PC check with `--rendering-method gl_compatibility`: boots with no shader errors, looks darker/different, GPU 6.5-7.6 ms vs ~2.0 on Mobile (desktop Intel, not Adreno): not promising, needs the Redmi.
VERIFY_PASSED (Block X2 part 1 + P2 follow-ups; PENDING PHONE for feel). (a) X2 item 1: proximity FPP defaults enter 3.5 m / exit 6.5 m / min hold 2.0 s (profile schema 5 migrates old default values only); new sliders `cam_fpp_after_s` (1.0 s calm after attack/combo/parry/hitstop, `view_action_now()`) and `cam_fpp_lock_dwell_s` (0.75 s: the new side must hold that long while locked on, and always when leaving FPP). `arena_test.gd` prox 2b replays a rival oscillating 3-7 m for 30 s: 1 switch unlocked, 0 locked (limit 2), none during a swing. (b) Look director: periodic per-fighter instance-uniform writes and `step_fps` writes are now dirty-flagged (`_painted`, `_step_applied`; 3 s safety rewrite kept, look edits force). The PC A/B row "look director updates" is unchanged after that (+0.2/+0.3/+0.3 ms GPU of ~2.0), so the writes were not the cost; the likely cause is the FPP near-cut path the director applies when the bot's proximity view flips (to be re-checked in X2 item 2). (c) Gate [20] retries a slow window once (a CI hiccup passes, a real stall fails twice). (d) `build/ssz-compat.apk` uploaded as an extra asset of release apk-2db33c9 (no new tag).
VERIFY_PASSED, GPU PLAYTEST_PASS (Block X2 item 2; PENDING PHONE for feel). FPP lens: the hero's `Slot_LowerSkirt_` was the black box tearing across the lens on dashes (it was not on the torso layer); `FPP_TORSO_SLOTS` now culls cloak, upper garb and skirt/legs in first person (Tab 8 `fpp_show_torso` brings them back). `tools/auto_playtest.gd` `_lens_sweep()`: punch spam (36 taps) and dashes in 4 directions, own-body share by render with/without the body (a second bodiless frame removes pixels the moving world changes); worst 6% punch spam, 10% dashes, limit 20%. Near-cut isolated on PC (director ON, FPP locked, rival static 2.5 m, HIGH and LOW, 3 reps): cut shader on 2.38 ms vs removed 2.36 ms (HIGH), 1.61 vs 1.64 (LOW); director on vs off identical, so the near-cut path is NOT the A/B cost and no pooling change was needed (cut materials already cached in `_cut_mats`, writes dirty-flagged). The A/B +0.2-0.3 ms "director" delta stays unexplained on PC (bot-flip transitions remain the suspect; PENDING PHONE). Backlog: G-art (backlog only), Block M (LAN PvP regression), N1 (local multiplayer plan), N2-N4 added.
VERIFY_PASSED (docs only): AGENTS.md + work-loop rules (both mirrors) gain the CROSS-AI PROVENANCE RULE (CONTEXT FOR BRAIN block, search the repo before building a new system); handoff packets now include PROJECT_STATE's Built section; PROJECT_STATE line 1 is `As of <date> · block · base <SHA>`. Repo search 2026-12-16: PvP/netcode = `flame_p5_pvp.gd` (PacketPeerUDP 7778, not ENet; `PvpMatchState`), no split-screen; `export_presets.cfg` lists only `permissions/vibrate=true` (INTERNET not enabled, first suspect for Block M). Backlog order now P2, M, N1 (extend the existing PvP, plan first), X2 3-9, ...
VERIFY_PASSED (new gate [21] `pvp_net_test.gd` + `tools/pvp_net_test.sh`), GPU PLAYTEST not re-run (no render change); PENDING PHONE (two phones). Block M, LAN PvP: ROOT CAUSES. (1) The Android preset never granted a network permission: `aapt dump permissions` on the APK showed only VIBRATE, and an export with every permissions/ key removed (the pre-Block-O preset) shows none at all, so no APK built from this repo could open a UDP socket (Android refuses sockets without INTERNET). No commit ever added it (git log -S on export_presets.cfg); older working builds must have come from an editor export with the box ticked. Fixed: permissions/internet, access_network_state, access_wifi_state, change_wifi_multicast_state in the Android preset (aapt on a test export lists all four); gate [21] checks the preset, `tools/export_android.sh` checks the APK with aapt. (2) Rematch race (V7 Task 2, f4b80fc, not a later regression): the side that started the next round cleared its ready flag before the peer ever saw it, so the peer waited forever, and the starter later re-read the peer's stale 0 HP as a second KO (wins counted twice). Fixed with a round counter in `PvpMatchState` (`round_no`, `peer_round_seen`, packet field 10): stale-round packets cannot decide a round, the rematch flag stays up until the peer catches up. (3) Silent failures: a bind error left no socket and no text; now `open_socket()` keeps `pvp_net_error`, host/join show it, the host status shows its IP:port, a join timeout explains same-Wi-Fi / client isolation / hotspot, `join_by_ip()` added (no UI yet, N1). (4) The lobby pauses a solo fight while open and resumes on close (`visibility_changed`), and never pauses while linked. The old code bound a fixed port so two instances could not run on one PC; `open_socket(port)`, `peer_port` (replies go to the sender's port) and `allow_loopback` make the two-process loopback test possible. Test (27 s, two rematch orders): host + client processes, wrong password refused, 30 Hz sync both ways, remote fighter position, 3 hits with HP parity (host 135/70/5 HP = client sees 0.135/0.070/0.005), KO counted once, rematch with either side first, fresh HP, lobby pause checks, 0 script errors/leaks. NOT done: a runtime bisect across old commits (the old module binds a fixed port, so the test cannot run there); the protocol paths added by Blocks A-P2 are covered at HEAD. (B) split-screen / shared screen: does not exist in the repo (no SubViewport, no split code).
VERIFY_PASSED (docs only): `docs/N1_PLAN.md` (N1 = extend the existing `flame_p5_pvp.gd`, no second netcode stack; split-screen plan only, absent in repo, not recommended on phones); APK apk-f4a8c31 published (aapt confirms INTERNET, ACCESS_NETWORK_STATE, ACCESS_WIFI_STATE, CHANGE_WIFI_MULTICAST_STATE; apk-64b5e0d pruned).

### Remote bench over Wi-Fi ADB (2026-12-17, base de5bb3a)
- Existing before: `auto_bench.gd` (idle + new build, writes Documents/ssz_bench), `perf_hud.gd` bench/A-B bot with fixed fight seed, result JSON (tier, scale, refresh note, GPU/CPU ms), Termux uploader. No ADB driver, no launch args, no summary existed.
- New: `auto_bench.gd` reads `ssz_bench tier= mode= seconds= seed=` (user args after `--` or `user://remote_bench.args`), runs once, writes `user://remote_bench.json`, prints `REMOTE_BENCH_START/DONE`; `perf_hud.start_ab(order_seed)`; sliders `perf_remote_seconds/start_s/seed`; `tools/remote_bench.sh`, `tools/bench_summary.py`, `tools/fixtures/remote_bench_ab_synthetic.json`, `docs/REMOTE_BENCH.md`, gate [22], perf_test parse checks.
- Verified on PC: windowed run with `-- ssz_bench tier=LOW mode=bench seconds=3` printed START and DONE and wrote the JSON; summary rendered from it. NOT run on a phone (launch extra, run-as pull, thermal parse = PENDING PHONE).

### Block Q1 wave 1 (2026-12-17, base 5eb5e5b, code `63583b6`, APK apk-63583b6)
- Item 1: hero `Body` mesh holds arms+torso+legs, so render layers cannot drop the torso alone; torso vertices (bones Hips/Spine/Chest/Neck > 0.5 weight, 96 of 552) get UV2.y = 3 at load (`_flag_torso_vertices`) and the near-cut shader discards flag 3 (unless Tab 8 `fpp_show_torso`: fpp_near < 0). Own-body share on PC (windowed, 1152x648 and 1440x648 = 20:9): level 5-6%, down 7-9%, WEAVE 4-11% (target <= 20%). The 35-45% iQOO dome did NOT reproduce on PC; cause unconfirmed.
- Item 2: yellow flash = Phase II awakening: `FlameDomeOuter` (5.2 m wide) and the additive `FlameAura` column wrap the FPP camera (the existing coverage guard `fx_guard` cannot measure a camera-inside mesh). Both now on render layer 3 (culled in FPP). Debug check `vfx_near_plane_offenders()` (group `fx_mesh`, log line `VFX_NEAR_PLANE`, debug builds); arena_test shows it flags them when the layer is undone. The dual-cast projectile used to spawn at the chest (inside the lens): fixed in item 4.
- Item 3: `cam_blink_s/cam_blink_fov` replaced by `cam_whip_s` (0.12) / `cam_whip_fov` (9 deg); the HUD eyelid shutter is gone. `view_action_now()` also holds the view during a WEAVE charge/cast; combo chains were held already (combo_timer); the calm window is the hysteresis. TPP hand leak: on leaving FPP the near-cut materials were dropped at once while the camera was still blending out (blend 0.62 after 5 frames); `fpp_lens_active()` keeps them until blend < 0.5.
- Item 4: `PalmAnchor` (one Node3D + BoneAttachment3D on Hand_L/Hand_R) carries the orb; the dual cast shows it at the hand midpoint; `release_origin()` pushes a cast >= `magic_release_fwd_m` (0.9) ahead of the eye; FPP cast IK targets sit in front of the lens (`fpp_cast_forward_m`, `fpp_cast_drop_m`): before, the hands hung below the camera and the arms were invisible during WEAVE.
- Item 5 (giant yellow shards): NOT confirmed. Measured: dome 5.2 x 2.6 m, shock ring 8.1 m, flame column 2.9 m, craters 6.5-7.6 m flat black discs, debris <= 0.6 m. Sliders `fx_dome_max_scale` (2.0, was 2.6) and `fx_flame_aura_width` (0.8). Needs footage timestamps. Linked to X2 item 9.
- Quick wins: minimap from `hud_minimap_enabled` alone; VICTORY title for `ui_victory_s` (1.6 s) then the rank card; `build <hash>` HUD corner. Gates: verify VERIFY_PASSED, GPU playtest PLAYTEST_PASS (guard after punches 8%, dual cast 3%).

### Block Q1 wave 2 (2026-12-17, base 120679f, code `799eea5`)
- Tooling: `export_compat.sh --attach <tag>` uploads `ssz-compat.apk` to a release (attached to apk-63583b6); `publish_apk.sh` keeps the newest 3 plus the newest release that carries a compat asset.
- Sleeve caps: the near-cut copy of the cel shader is `cull_disabled`; back faces within `fpp_sleeve_cap_m` of the cut are drawn flat dark cloth, other back faces discarded. Outline thins toward the cut edge (`fpp_outline_taper_m`, `fpp_outline_taper_min`). Per-instance `fpp_cut_params` (instance_index 9). Reading of "below 1.5x": the 1.5x FPP ink ramps down to 0.4x at the sleeve end.
- Cloak seams: `CLOTH_INNER_SEAM` (G = 0) for the capelet tiers and V strips in `build_demo_fighter.py`; GLB rebuilt with Blender.
- `[ TUNE ]`: pauses the tree while open (`tuner_pauses_combat`, default ON; only a pause the rail took is released); OFF docks the rail left. CLANNG! baseline `fx_word_floor_px` (96). Bench card: `wrap_lines`.
- Tests: combat_test 46c (docked left, pause option off) and 46c2 (pause on open, off on close, foreign pause untouched); perf_test card wrap; playtest rail checks flipped to the new default. Gates: verify VERIFY_PASSED, GPU playtest PLAYTEST_PASS. Phone feel PENDING PHONE.

### Block X2 items 3-8 (2026-12-17, base 2af4cd6, code `b59b6eb`)
- Item 3: cause = the punch smear drags rear vertices up to 0.8 m back along the punch; in FPP the forearm is tens of cm from the lens, so triangles cross the near plane and tear. `punch_fx.smear_len_now()` caps it at `fpp_smear_len` (0.12) in FPP. Debris/crater pools also drop any piece within `fx_lens_clear_m` (1.0) of the lens (a stray stone prism on the lens was found by a flaky dome check). Test: CPU-skinned vertex-from-bone <= 3 m (worst 1.44 m, cloak sheets).
- Item 4: pillars have StaticBody collision (1.15 m cylinder), but a dash/vanish can leave the body embedded. `_camera_clearance()`: core-to-pivot ray (static bodies only), lens sphere push-out (`cam_clear_m` 0.2), last-clear-pivot hold. Test sweeps 24 poses with the body embedded; fails with cam_clear_m 0.
- Item 5: lock already centred the rival; failures were (a) the 2.5 m pitch flatten for a close rival, (b) the -14 deg hands bias and 12 deg pitch ceiling for a high rival. FPP now aims from the lens with true close pitch, bias clamped to the central share (`cam_lock_center` 0.6), pitch ceiling 55 while locked in FPP; `compute_rival_offscreen_dir()` is 0 while locked in FPP. Test: marker rival at six spots, circling, 48 samples all inside 60%.
- Item 6: sleeve caps = Q1 wave 2; forearm radii ~8% down, wrist weights over four rings (GLB rebuilt). Item 7: obsolete (eyelid shutter removed in Q1 item 3). Item 8: benchmark card closes the lobby and pauses the duel (releases only its own pause); lobby and tuner already paused. CLANNG! was clamped to the screen; HUD pills clamp to the bar width.
- Process note: item 3's `punch_fx.gd` was missing from its commit (a blocked chained commit) and landed with item 6 (`e5c5592`). Gates: verify VERIFY_PASSED per commit, GPU playtest PLAYTEST_PASS. Item 9 waits for iQOO timestamps.

### Block A1 steps A + C (2026-12-17, base 9894cd8, code `507ca4b`)
- User amendment: look first, no perf budgets (1.3x cap, tri and bone limits dropped), target PC + iQOO 12 HIGH; Redmi LOW only has to launch. No gate relaxed; see `docs/A1_COST_LOG.md`.
- Existing before: toon shader = 2-band cel + hatch mid tone (0.45) + warm terminator, step() rim away from the key, inverted-hull outline (distance falloff default 0), SDF face shadow only for the procedural hero (Col.a + 64x64 SDF, `face_sdf_enabled`), no hair specular (VRM hair = rim boost only).
- A: `fighter_model` default 1. Tests that exercise the procedural fighter reset to it (`combat_test._reset_tuning_procedural`); the playtest only asserts the Halo/aura IK on the procedural hero.
- C: new global `npr_cel` (x mid tone, y rim flat guard, z/w hair ring width/strength; ring height in `npr_band.w`), sliders `npr_mid_tone` 0, `npr_rim_flat_guard` 1.0, `npr_hair_ring_width/strength/pos`, `npr_rim_width` 0.3, `npr_rim_strength` 1.4, `outline_dist_scale` 1.0. Saved profiles keep their old values for existing keys (new defaults reach fresh installs / reset only).
- Stills (/tmp/ssz_stills, 2400x1080): before_low, c_low, c2_low (LOW) and step0_high, step1_high (HIGH). Known artifacts: black disc inside sleeve openings (outline hull), lavender flat face skin.
- B (original hero from a VRoid base) NOT started: no VRoid Studio here; options sent to the user. Gates: verify VERIFY_PASSED, GPU playtest PLAYTEST_PASS.

### Block A1 step B + Block D reference look (2026-12-17, base 73eceb7)
- B (option 3, CC0 sample as interim hero): face-skin vertices carry face-local coords in COLOR r/b and a=1, shader `face_vrm` uniform reads them as the SDF UV (hard nose/cheek shadow follows the key); detail vertices carry (feature, dy) in UV2, face shader squashes eyes/mouth around baked centres and shifts brows by `expr` (instance uniform 10), driven by `VrmFighter.tick_expression` at 12 Hz from player state (neutral, 2 blink steps, focus, fierce, guard, pain, KO). Skin = flat palette (kind 8), black texels lifted (`albedo_floor`), black sleeve disc was the ink shell's back faces (own VRM ink material `vrm_outline_mat` discards faces turned away by more than `hull_cull`). Converter re-run needed after edits: `godot --headless --path . -s res://tools/vrm_convert.gd -- AvatarSample_D_Darkness`, then `git checkout` the two `.face*.png.import` files and `--import` again (the converter deletes them).
- D: globals `npr_ref` (sat, flat shadow, tone, blue) and `npr_ref2` (arena brightness, shaft strength, fold strength, fold threshold) pushed by `light_rig.gd`; helpers `ref_desat`/`ref_shade` in `grade.gdshaderinc`; looks: `light_cam_follow` 0 in the three regions, outline colours brown-black, `npr_outline_px` 1.4; defaults `npr_outline_*` 1.4/0.75/3.0; `light_shafts.gd` created by `look_director._place_shafts`. `fight_test.SHADER_FILES` lists `light_shafts.gd`. Relaxed gates: none (no perf threshold touched). Cost: `docs/A1_COST_LOG.md`.
- Stills (/tmp/ssz_stills): b11 (B), expressions.png, s0_base..s3_lines (D items, cumulative), d5_high, d_key/key_art_region0..2 (key art). Gates: verify VERIFY_PASSED, PLAYTEST_PASS.

### A1/D follow-ups (2026-12-17, base 315ca0c)
- Profile schema 6: `fighter_model` 0->1, rim, outline px move only while still on the old default; look version 2 (`look_library.gd`, marker `user://looks/_look_version.json`) drops user-look keys still equal to the old shipped value (light_cam_follow 0.7, outline 2.0, old outline colours). Tests in lighting_test.
- Rivals: `gesture_combat._tick_rival_pose_steps` ticks `VrmFighter.tick_expression` with `rival_expression(ai_state)`; blink phase differs per fighter. Key art re-seats the rival as VRM (`_seat_rival_model`), twin of the real rival model; new args `_cam_yaw/_cam_dist/_fov`.
- Folds: character shader paints radial hard bands on dark cloth lit areas (v_obj varying); the coat texture itself has no fold detail. Docs: `docs/VROID_EXPORT_CHECKLIST.md`, colossus entry in BACKLOG (new boss, blocked on the iQOO look approval). Gates: VERIFY_PASSED, PLAYTEST_PASS.

### Block A3 Strive method (2026-12-17, base 5987bf0)
- Existing before A3: pooled blob shadows + cast_shadow off (fx_rig, vrm converter), stepped 12 fps pose (`_step_anime_pose`, `anime_step_fps`), COLOR.g read by the hull shader, face sphere normals + SDF face (A1 B). Built on top, not duplicated.
- New: `fighter_light.gd` + `LightRig._push_fighter_keys` (instance uniform 11 `fighter_key`; `key_shot` hooked to Eclipse Awakening), shader `npr_strive` global (cut = threshold + (0.5 - bias) * strength; face skin ignores R because it holds SDF coordinates; sign follows our contract, R 1 = highlight), converter `_bake_strive_masks` (proxy normals: capsule per dominant bone, cloth 45 %, hair toward a head volume; 12-ray occlusion in 2 cm cells into COLOR.r; outline weight into COLOR.g, thin near eyes/mouth), `vrm_face_mode`, `anime_hit_fps` for impacts (player hitstun/swing, rival staggered/strike/launched).
- Reconvert recipe unchanged (`--proxy-blend`, `--face-blend`, `--no-masks` for a before file). Gates: lighting_test `_check_strive`, vrm_test crevice/width checks. Stills and GIFs in /tmp/ssz_stills (sheet_item*.png, punch_pose12.gif, punch_smooth.gif).

### Block A3 part 2 (2026-12-17, base 17e2334)
- Existed: hard cel cut + 2-band + hatch, stepped spec on COLOR.b (half-vector), unshaded fighter shader (no ambient/sky), tonemap ACES (mode 3, scene environment), concave-free VRM eyes (flat atlas decals, alpha-test, one surface), hull = screen-constant px width, near-cut variants. Contract: `docs/VERTEX_CONTRACT.md` (all four COLOR channels were taken; the pushback share rides in UV2.y's fraction).
- New: `ramp_library.gd` (4 x 24 nearest ramp, instance uniform 12, MatCap texture), shader ramp branch (`dot(n,l) - cut` half-Lambert, so threshold + bias feed it), `npr_strive.w` ramp switch, `pendulum_timing.gd` (speed only, clip length unchanged) in `_step_anime_pose`, `look` instance uniform 13 + `_tick_look`, vrm_map feature ids 4/5 + `is_gloss_material`, converter `--face-flat`, `ink_push` uniform, `cam_cinematic_fov` in `fight_director`, `tonemap_linear`.
- Decisions: SDF face stays default (flat plane flips the whole face lit/shadow, proxy normals give a mask shape); ACES kept (visible difference is small, linear lifts the dark arena the accepted D look relies on). Reconvert needed after pulling (scn changed). Gates: lighting_test `_check_strive_part2`, fight_test cinematic lens.

### Block A3 follow-ups (2026-12-18, base 04fde8c)
- Shadow share at key 45: OFF 72%, ON 0.08 49% (default kept), ON 0.14 53% (docs/A1_COST_LOG.md).
- Tab 8 quick A/B row (`dev_studio.gd _add_quick_ab`): strive_cel, tonemap_linear, pendulum_enabled, ramp set cycle. Test in combat_test.
- Reconvert guard: converter writes `source_hash` (vrm_converter.gd + vrm_map.gd) into the scene; vrm_test fails if stale; `tools/reconvert_vrm.sh`; export_android.sh fails if the pack lacks the scene.

### Ramp-button fix + plans (2026-12-18, base ca97eb6)
- Tab 8 RAMP SET button now drives the generated `fighter_ramp_set` / `rival_ramp_set` sliders (`tuning_sliders` registry), and the slider updates the button label. combat_test covers both ways.
- Plan-only: `docs/Q1_WAVE3_PLAN.md` (grades are already uniforms; pillar "dither" is really a scale squash; VFX ban items need footage timestamps) and `docs/A2_PLAN.md` (measure on the Redmi first). No build, no look change. X2 item 9 paused.

### OTA patch (2026-12-18, base 4a62a25)
- Existed: nothing (no checker, no pck loading, no HTTPRequest); only `build_id.json` + `auto_bench.gd` + the INTERNET permission.
- New: `ota.gd` (state, manifest, decisions, rollback), `ota_client.gd` (GitHub API + download), `boot.tscn/boot.gd` (new main scene; mounts before the game loads), Tab 8 row + bottom-left build id in `dev_studio.gd`,
  `tools/native_fp.sh`, `tools/make_patch.sh`, `tools/export_patch.sh`, patch + manifest attached by `publish_apk.sh`, gate [23] (`ota_test.gd`). Docs: `docs/OTA.md`.
- Limits: a patch cannot change engine/preset/project settings (native fingerprint; `export_patch.sh` stops with NEW_APK_NEEDED); Tab 8 CHECK NOW stages the patch and needs a reopen (a live reload would keep stale cached scripts).

### Block OTA-2 + A4 (2026-12-19, base d6ebe0b)
- OTA-2 existed: boot UPDATE/LATER prompt only. New: `ota.gd auto_update/set_auto_update`, `boot.gd _auto_download` (slim "Updating... X%" bar, silent on failure), Tab 8 `auto_update` checkbox (mirrors into the OTA state file), `ota_test.gd` checks. Docs: `docs/OTA.md`.
- A4 existed: global 12 fps stepping + impact rate, pendulum timing, punch vertex smear, hitstop events, stepped light rig. New: `a4_anim.gd` (per-clip holds, key-pose modifier, pooled smear ribbon, impact-frame freeze, shadow lock), tunables `a4_*`, `a4_test.gd` + gate [24], `tools/a4_stills.gd`, `punch_clip.gd _secs`. Docs: `docs/A4_ANIMATION.md`.
- No kick clip exists (3 normals = jab, cross, hook; special = cleave). Phone feel of holds/key poses is PENDING PHONE.

### Block A4-fix (2026-12-20, base 68a2d3a)
- Cause of the stuck smear (iQOO QA 01:13.5 / 01:22.6 / 01:29.4): `A4Anim.Smear.tick()` was never called, so a ribbon never expired. Now `_process` ticks it, hides it when paused / when the fighter is not in a key attack clip, and `A4Anim.clear_all` runs on pause, `reset_duel`, `revive`. New slider `a4_smear_life` (0.09 s, hard max 0.15 s), `a4_smear` default 0.5, reach cap 0.9 m, stale-drawing guard. Old profiles with `a4_smear` 1.0 migrate once (`migrate_profile`).
- Gate: `a4_test.gd` checks no ribbon 0.2 s after an attack ends, expiry, clear on pause / retry / revive, defaults, migration. Stills: `tools/a4_smear_still.gd` (before = 3e9deb9 worktree).
- FPP charge orb (report only): see the chat report; not changed.

### Block RB2 OTA check log + pidof wait (2026-12-21, base 19163b3)
- `Ota.check_summary(fetched, verdict, build, state)` + `boot.gd` print one `OTA_BOOT check: ...` line per boot: fetch error (network/releases/manifest), `verdict=` update/current/new_apk/skip with the apk_seq / active_seq / manifest_seq it was decided from, or `disabled`. Gate: `ota_test.gd` (4 checks). Before this, only a failed download printed.
- `tools/remote_bench.sh` waits up to ~15 s for the game pid after `am start` (was one check); `verify.sh` greps for the wait. Not exercisable without a phone: real check = the USB run after the new APK.

### TARGET LOOK 2, item 5: the other two arenas (2026-12-25)
- On TARGET only: Ink Cathedral = a nave (bays as wide as a house, rose windows of nine metres over lancets, clustered columns, ribs, banks of candles) in ash and ember; Megastructure = a machine wall (slots of light of every width, a turbine, gates that step inward, leaning pylons, decks) in brass. `skyline.gd` `_nave`, `_engine`; light sheets from every window; `t0`, `t1` in `data/ink_v2_looks.json` (dark mirror floor, own fighter key and rim, dark fog instead of the pale grey one).
- `target_finish` 0 = by arena (default), 1 to 3 force one. Gothic Eclipse looks as before. Gate [36].

### TARGET LOOK 2, item 6: debris (2026-12-25)
- Floor pieces 20 to 40 cm thick (were 9 to 22), cuts broken once more, sides that bulge and break back twice, nearly black stone with pits, grains and cracks; light only along the broken edges that face up or the light behind. Nothing else changed: no bodies, they fall, lie, stay until the round ends.

### TARGET LOOK 2, item 4: ki blast (2026-12-25)
- The blast is the held element of `elemental_magic.gd` (three thresholds, damage, speed unchanged). On TARGET `target_ki.gd` + `target_ki.gdshader` draw it: a ball that pulls light in, floor glow, 5 / 11 / 18 floor stones that rise with the stages, arcs, a ring at every step up; a comet with a white core and torn spikes, light on floor and fighters, a tail that runs into the hit; one 0.05 s white-and-ink picture, a burst BEHIND the rival with him as an ink figure in front of it, floor shockwave, sparks, embers, smoke.
- `target_flinch.gd` tips his bones over whatever he does: head snap, stagger, thrown back. A full blast slides him further (19 m/s) against the machine only; a match keeps its numbers.
- `magic.own_pictures` / `combat.hush` keep the general hit drawings away meanwhile; the old flame cards are off (`target_aura` 0). Gate [36].

### TARGET LOOK 2, item 3: the dash (2026-12-25)
- `target_dash.gdshader`: one screen pass, on only while a dash lasts and 0.22 s after it. Every line of sight is split into the angle round the direction of the dash and the place along it, so the strokes rush past forward, are pulled inward backward, sweep sideways, and every diagonal comes by itself. Thick orange, white and ink strokes, thin lines between, depth-tested, a free oval round him.
- On TARGET he stays visible in a dash (`dash_vfx.body_stays`), the old brush and the speed tunnel are off there. `target_dash` 0..1. Gate [36]: he is seen, the direction is his, gone within 0.25 s. The picture the user meant did not arrive; built from the words.

### TARGET LOOK 2, item 2: cloth and hair (2026-12-25)
- Before: only the coat moved, three chains of three joints on the add-on's springs; flap, belts and all hair were stiff.
- Now 50 joints on 19 chains (coat 9 x 3, flap 3, two belt ends 3 each, tail 4, crown clumps and loose locks 2 each), swung by `target_cloth.gd` in world space: a dash leaves them behind, `heavy_contact` throws them, they settle within two seconds. Legs, floor and lens push them away; a panel's outer chains share the swing of its middle one. `target_cloth_step` 1 = drawn 12 a second (default), 0 = smooth. Gate [36] checks throw, settling and legs. `tools/target_clips.gd` films single parts.

### Phones: found over USB or Wi-Fi, four different answers (2026-12-25, base 187b81c, user order)
- Why the Redmi was called "not connected": the kernel log shows its USB data link breaking off all day (error -71 / -32) and for good at 14:33:20; since then the plug gives power only, so Linux itself lists no phone. My watcher looked only for the USB serial and called that "not connected", and never tried the Wi-Fi address. It announces itself there but does not answer.
- `tools/find_phone.sh <name|serial|address>`: READY, UNAUTHORIZED, PLUGGED_NOT_VISIBLE, WIFI_NO_ANSWER, USB_DATA_LOST, NOT_CONNECTED; never restarts the adb server. Names, serials and addresses stand in `~/.config/ssz/phones`, outside the repo. Used by `phone_state.sh`, `remote_bench.sh`, `bench_looks.sh`, `bot_match.sh`; checked in the gate with a made-up phone.

### TARGET LOOK 2, item 1: Varkhen's head built again (2026-12-25, base a86eba3)
- Picks of the user are the defaults now: heavy C, finish A. The three rejected faces are gone from the repo.
- `tools/roster/head_varkhen.py` (two CC0 bases in `art/heads/`, landmark warp, painted skin, lids, lashes, brows, scar, hair clumps on six chains), `vrm_converter_target.gd` (subclass, so the shared converter and its hash stay as they are), `target_face.gdshader`, own normals and `target_face_cut` in the cel shader (TARGET only), no pale inner line on hair and face, a dull sheen on the clumps. `target_face` 0 / 1; gate [36] checks both.
- OPEN: the user's yes on the head. Not carried to other fighters or tiers.

### Tester build: send feedback, download page draft (2026-12-25, base f2a5ac1)
- SETTINGS > SEND FEEDBACK (`feedback.gd`, `main_menu.gd` Page.FEEDBACK): version, device model, tier, fps of the last fight, ready to copy; a button opens the https link of `data/feedback.json` (empty: the button is not there). Nothing is sent, no serial, no account, no path. Checks in `menu_test`, thumb sizes in `touch_layout_test`.
- `docs/tester_page/index.html`: draft for Android testers, one button, three steps, NOT published, the button leads nowhere yet.

### Block TARGET LOOK, steps 1 and 2 (2026-12-25, base feb12b0; rule change by the user: no fps target, post-processing allowed, for this work only)
- Baseline of the laptop on all four tiers in all arenas: `docs/TARGET_LOOK.md`; both phones not tested (not connected).
- Tier TARGET (`target_look.gd`, two picture passes, `target_debris.gd`, own Varkhen in three faces, own clips, `skyline.gd` with light behind the arches); every part has a `target_*` slider. LOW to ULTRA unchanged: gate [36] `target_test.gd`. The rules against screen reads in `lighting_test` and `fight_test` name the two target files as the only exception.
- OPEN: the user's pick (3 faces, 3 heavies, 3 finishes; sheets sent 2026-12-25). Nothing is carried over before that. The five-fight run is parked on a local branch, not in the repo.

### The look in all three arenas; Effekseer test (2026-12-25, order items A end and B3)
- Ink Cathedral and Megastructure have a drawn horizon, light pool, haze and tones of their own (`skyline.gd`, `data/ink_v2_looks.json`); the old wall folds 2 m before it (no block is cut there). Ten other fighters checked by eye in idle and cast.
- Effekseer: dropped, numbers in `docs/LOOK_ROUNDS.md`; nothing of it is in the repo. OPEN: Redmi cost of the whole look UNPROVEN.

### Material Maker test: a painted brush on the walls (2026-12-25, order item B2)
- `ui/ink/brush.png` (own graph `art/ink/brush.ptex`, MIT tool, nothing of the tool in the repo) draws the Ink v2 wall strokes; slider `ic2_brush_m`, 0 = formula strokes as before; mipmaps are made at load (`look_director.brush_texture()`). Before / after in all three arenas looked at; Redmi cost UNPROVEN.

### Look round 6 and the Blender MCP test (2026-12-25, base 2c3c933)
- Varkhen's ground pose, heavy and cast are wider and lower (`moves_varkhen.py`, all 18 clips baked again); `trigger_cast_pose()` gives every spell its release drawing (all fighters: `cleave_arc`), timing unchanged; `tools/roster/pose_view.sh` shows key poses from behind in 2 s.
- Blender MCP: tried 30 minutes, dropped (plain Blender does the same in 2.1 s); nothing of it is in the repo. Rounds 1-6 are done, scores in `docs/LOOK_ROUNDS.md`.

### Look rounds 1 to 5: Varkhen in Gothic Eclipse, LOW, Ink v2 (2026-12-25, order "look first", base fbb074a)
- Six fixed shots (`tools/look_shots.gd`), scored every round in `docs/LOOK_ROUNDS.md`.
- b3d0cf5, rounds 1-4: `skyline.gd` (one draw call instead of the plank wall), light pool and haze on the floor, steel / coat / hair keep their own tones, over-the-shoulder camera (fighter 57 % of the screen height), drawn hit burst on the chest (it stood over the head), ink splash, `dash_brush.gd`, swept hair after the sheet (17,198 / 5,592 tris).
- Round 5: a spell is a drawn stroke, its light stands before the hands, `ic2_cast_shadow` (black figure away from the light), warning rings on the floor, light line on clean edges only.
- The Current look shares burst, splash, dash and spell strokes, hair and the shoulder camera; everything else is Ink v2 only.
- OPEN: Redmi cost UNPROVEN (battery); the shadow does not follow the pose; only Varkhen and Gothic Eclipse are done.

### Order of 2026-12-25, item 7, the log: every press on ATK followed to its hit
- What was there: `tools/tap_loss.gd` (presses against swings, solo, on this PC), the bot match's verdict list; nothing joined a finger with its blow.
- `atk_trace.gd`: in a test match against a person every touch gets a number; touch, pad, lift, stun buffer, queue, swing, contact, blow on the wire and the other phone's verdict each write a line with it, or the reason why it ended there. `tools/bot_match.sh ... --human` prints `tools/atk_report.py` at the end.
- With simulated fingers on this PC, every fifth press beside the pad: 55 presses, 36 arrived (32 hits, 4 parries), 19 lost, every one with its reason (9 beside the pad, 4 queue full, 4 after the KO, 2 stopped by a hit). The match with the user is still to be played.
- Gates: [30] (a tap says pad, lift, swing; silent in a normal fight), [35] (the report on made-up logs).

### Order of 2026-12-25, item 3: light strokes on black walls beside the lens (Ink v2)
- What was there: `ic2_wall_foot` (black up to 1.1 m on dark walls), black pen strokes (`ic2_stroke_*`), `ic2_edge_w` for the inked edges of blocks.
- Cause of the black third on the Redmi: that edge ink. It is measured in metres, about 30 cm wide, so beside the lens it covers a third of the picture; the black foot comes on top. The shadow colour itself is brown, not black.
- Now both solid areas carry a few light strokes in the pen direction of the wall, in its lit colour, only near the lens; they get thinner with distance and end at 5 m. Sliders `ic2_light` (0.14, 0 = off) and `ic2_light_m` (5). Share of black in the six blackest views: 43 / 34 / 32 / 14 / 29 / 20 % before, 42 / 34 / 31 / 14 / 28 / 20 % after. PC, LOW, 2400x1080, camera at the wall: no measurable cost (1.90 -> 1.91, 1.82 -> 1.85, 1.99 -> 1.97, 1.84 -> 1.82 ms).
- TRAP: `look_test.gd` put only the save aside; the game then reads `dev_profile.json.bak`, and the test's own last backup had Ink v2 on, so a second run in a row failed seven checks. It puts both aside now. The other tests that set the save aside still leave the backup in place.

### Order of 2026-12-25, item 2: the stutter tool (base d8d3426)
- What was there: the benchmark kept the three worst frames of the whole run and explained those over 45 ms (script, "engine proc / phys", GPU, compiles, first draws in the first six seconds only); gate [20] forces events and looks for frames over 50 ms on this PC.
- Fault in it: Godot's TIME_PROCESS and TIME_PHYSICS_PROCESS hold the highest value of the last second, not of that frame, so the "engine" numbers in every stall line up to now say little.
- Now every arena keeps its 20 slowest frames in the result file (`worst`, with `typical` for comparison). A frame is cut into wait / physics script / physics engine / script / ui / render at the engine's own borders (two stamps, `frame_pre_draw`, `frame_post_draw`), the pieces add up to its length; GPU time is read two frames later, when it belongs to that frame. `stall_log.gd` collects what happened: first and later use of a sound or hit word, new letters, shader compiles, new nodes, things shown for the first time, vibration, saves, and how long player, combat, effects, HUD, camera, magic, lights, sound took. On only during a benchmark.
- `passes=2` (`remote_bench.sh --passes 2`): every arena twice without a restart. `tools/stutter_report.py <file> [--frames N]`: causes per arena and pass, by the time they cost, and the 1 % low without each.
- Gates: [9] (pieces add up, a staged stall of 70 ms is found with its cause), [22] (the report on a made-up result).

### Order of 2026-12-25, item 1: nothing over an end card (base d7e1cfa)
- What was there: `set_result_suppressed` in `dash_vfx.gd` hides and empties the impact layer (hit words, sparks, slash, rings), used for menus and solo results, since e538918 also for the benchmark card, one frame late.
- Cause: that layer lies above the whole HUD, and the benchmark card pauses the game, so the word and sparks of the last parry froze over the numbers. The cards of a linked match were never covered: it has no `combat.result_state` of its own.
- Now `dev_studio.end_card_open()` is the one answer for every card (fight won or lost, solo or linked, benchmark, menus), `hush_callouts()` acts on it each frame and in the frame a card opens. No new layer. Gates: [9] (a parry on the last frame), [28] (linked match). Stills before and after went to the user.

### Phone tests: a match two bots play, bench tools that leave a phone alone, the patch safety net (2026-12-25, base 4015b8d)
- What was there: `auto_pvp.gd` (both fighters stand on a mark and swing on a beat, same Wi-Fi only), `tools/bot_fights.gd` (a program of its own, solo), the bench bot in `perf_hud.gd`, gate [28] (scripted blows over the relay). None could play an online match to its KO on a phone, nothing measured a ping.
- `pvp_bot.gd` (new) plays one side through the calls a finger makes: walks, dashes, guards (which opens the parry window), tap string, heavy, 0.18 to 0.34 s to react. `auto_pvp.gd` got `relay= play=bot|human slot= rounds= hp=`: opens or joins an online room, plays to the KO and through rematches, ten log lines a second, counts script errors itself (not every phone shows an app's log over USB), lends its settings and gives them back (`borrow`), hears no touch while the bot plays. The automatic benchmark waits for it.
- Ping: two more numbers at the end of each SYNC (my clock, the peer's clock moved on by the time it lay here), so the wait for the next packet is not counted; older games ignore them. `ping_ms`, `ping_last_ms`, `peer_clock_now()` in `flame_p5_pvp.gd`; not shown to players.
- `tools/bot_match.sh <side 1> <side 2> [--human]`, a side = a phone's serial or `pc`: relay on this laptop, each phone through its own cable (`adb reverse`). `tools/match_compare.py` lays both logs over each other by the packets' clocks and says MATCH_AGREES or why not. PC, two full-health rounds over 60 ms + 25 ms jitter each way: ping 132 ms, both KOs agreed, health the same 99 % of the time and never apart for longer than one packet, a fighter's picture 0.1 m from the real place once the way is taken out.
- Safety net of the patches never worked (since 3bfd4a3, 2026-12-18): JSON gives numbers back as floats, `Ota.load_state` wanted an int, so the count of failed starts was always read as 0 and "two failed starts, back to the built-in version" never happened. Repaired and tested through the file; rehearsed with a killed game: two dead starts, the third runs the built-in version. Phones get it with the next APK only, they keep the `ota.gd` of their APK.
- Bench tools: `tools/phone_state.sh` (battery, heat, saver in one line; `--ready` refuses at 40 % or less, over 36 C, saver on, throttled), asked before every run and by `post_patch_check.sh`; `bench_looks.sh` rests the phone after every run (60 s at least, until within 1 C of the start); results carry the phone's state; `bench_table.py` shows each arena against the first setting and how far equal runs lie apart. Nothing wipes a phone's log or deletes a file there any more.
- TRAP: any Godot import or export on this PC ends the adb server when it closes (editor setting `export/android/shutdown_adb_on_exit`), which cuts off whatever runs on a phone. Use a config folder of its own (`XDG_CONFIG_HOME`) with that setting off for gates and exports while phones are busy.
- On the phones (2026-12-25, patch e538918): Redmi against PC, Redmi against iQOO (bots), a person on the Redmi against the bot on the iQOO: MATCH_AGREES every time, ping 18 to 25 ms, no disconnect, 0 script errors. The person's rounds had no strike of theirs in the log (bot: no guard, no dash either); checked: simulated fingers in the same mode win, taps placed on the Redmi's ATK button land as hits. Since then the bot waits in every round until the person moves or strikes (`wait=1`).
- TRAP: `dumpsys audio` also lists the calls of the last days; only its line "Actual mode" says whether a call is on now.
- Redmi: apk-b2da901 -> apk-bdaa38d in place (`install -r`), saves identical by checksum, the two old patches were dropped, patch 6ba9087 came by itself: F2 item 3 is proven on a phone. Its look bench waits for the battery; the user ran the benchmark by hand on both phones (numbers in PROJECT_STATE, files `bench/*/2026-12-25_*_by-hand.json`).
- TRAP in the benchmark, found with those two runs: while the bot fights the camera never changes over, so a run kept the view it happened to begin in: every remote run 100 % first person, the Redmi's by hand 0 %. `perf_hud._begin` pins it now: the player's own lock, else first person as in all older results. `bench_looks.sh looks` measures both looks in both views, `bench_table.py` compares within one view only.
- The result card names look, fighters and build, and nothing stands frozen over it (`set_result_suppressed`). Embers and floating rocks follow `fx_lens_clear_m` like the other debris: one ember half a metre from the lens was a red disc of 150 pixels on the Redmi.
- Gate [35] `tools/bot_match_test.sh` (24 s): one round between two copies, no trace in the save, eight falsified logs refused, a phone whose clock runs 40 minutes ahead accepted. Gate [28] checks the ping, [22] the new bench tools, [23] the safety net. GitHub's limit for Verify raised from 10 to 15 minutes (it needed 8 min 40 s before this).

### iPad test build (2026-12-25, base e701b3d)
- What was there: an iOS preset and a hand-started job `ios_ipa.yml`, here and on `main` (there for Godot 4.3). Neither could work: Godot exports nothing for iOS without a Team ID, the preset had none, and the job swallowed the error (`|| true`) and would have ended green without an IPA. It had never been started.
- Preset "iOS 120Hz ProMotion" completed, Android's untouched: iPad and iPhone, both landscape sides (`orientation.ios` in `project.godot`), stops at the Xcode project, placeholder Team ID, a sentence for the local-network question, folder visible in the Files app. Mobile renderer as everywhere (Metal on iOS).
- `tools/export_ios.sh` (Mac: project, xcodebuild without signing, strip, zip; anywhere: `--project`), `tools/ipa_check.py` (config / project / ipa). The job: standard runner `macos-26`, free in a public repository, refuses to run in a private one, Godot 4.7.1 with pinned checksums, no secrets. It starts from our branch (`gh workflow run ios_ipa.yml --ref Pinkypoopoo-patch-1`), because `main` has a file of that name.
- `device.gd`: on iOS nothing vibrates, no patch is asked for, offered or named (label `ipa <commit>`), benchmark files go to `user://ssz_bench`, no QUIT and no VIBRATION row. TRAP: phones keep the `ota.gd` of their APK in memory, so scripts that travel in a patch must not call anything new in it; that is why `ota.gd` checks for iOS itself.
- `tools/native_fp.sh` counted every preset, so an iOS setting would have cost all phones a new 123 MB APK. It counts the Android preset only now and skips `.ios` settings; `export_patch.sh` still accepts apk-bdaa38d (its old number comes out again from its own commit). Rehearsed, not published: the next patch boots on apk-bdaa38d.
- Rehearsed on this PC in a fresh clone: import, export, checks and a start of the pack as an iPad in 28 s. iPad pack and Android pack: 719 of 720 files identical (`project.binary` differs), so patches could work on iOS; off on purpose.
- Gate [34] (3 s): preset, job rules, fingerprint, `ios_test.gd` plays as an iPad and as Android; gate [32] has the menus of 11 and 13 inch iPads. GitHub's Verify needs 8 min 40 s of its 10 min limit: raise the limit before the next long gate.
- GitHub's Verify had failed on four commits while the PC gate passed: F1 3, F1 5 and F2 2 in the sound test (the two faults fixed in F2 3 and F2 5), F1 4 in the online rooms (36 packets in one second, the gate allows 31; seen once, not looked into). Green since F2 3.

### F2 item 5: the teaching fight (2026-12-25)
- What was there: nothing that teaches (no tutorial in the repo); TRAINING is a rival who stands still.
- `teach_fight.gd` (a Control in the HUD): move, 3-tap string, dodge, guard, parry, one spell, KO; what takes timing is done twice. One short line at a time (36 letters at most), a gold ring on the control, a fingertip that shows the gesture, one mark per thing done, SKIP all the time. It waits: just before a blow lands the rival hangs in the air (time at 0.05) until the player has answered; doing nothing or the wrong thing costs nothing. String too slow: "QUICKER: TAP, TAP, TAP", and the third try counts anyway.
- Offered once at the first start (`main_menu.gd` Page.WELCOME, remembered as `teach_seen`; everybody gets it once after this update), always in the main menu as HOW TO FIGHT. The KO ends in the main menu, without a result card.
- No trace: `CombatData.borrow()` / `give_back()` lend it its rules, a save made meanwhile stores the player's own (TRAINING uses it too: a save made there would have kept the player immortal for good); `combat.practice`: the KO unlocks no gate and counts for no record. The automatic benchmark and the first-start tuning of a new phone wait until it is over.
- Keyboard players get their own lines. SKIP, the line and the free place for the left thumb are guests in `touch_layout.gd`, so they never lie on a button the player moved.
- Sliders `teach_*` (start distance, wind-up, slow time, guard time, pauses, rival's health in the last step, text size).
- Measured: a bot that answers at once needs about 57 s in the clip with 2.6 s of reading per line and two mistakes; "about 90 s" for a real beginner is an estimate, PENDING PHONE.
- Gate [33] `teach_test.gd` (real touches, real time), [25] has the offer, [32] the guests. `tools/teach_clip.sh` makes the clip with painted fingers, `tools/teach_bot.gd` is the player both share.
- Also: the audio line of `combat-feel.md` says how sound works today (both copies, the user allowed that edit).
- Gate [29] found a small bug of F1: the music's crossfade compared "approximately", so now and then its last step was skipped and the old track ran on unheard (3 % of the fades at the gate's picture rate, 0.04 % at 60 a second). Compared exactly now; 12 of 12 runs pass.

### F2 item 4: touch layout, every button a thumb wide (2026-12-25)
- What was there: each control worked its own place out in a formula of its own (`dev_studio.gd`, `gesture_combat.gd`), in HUD units that ignore the phone's density. On the Redmi: LOCK and ART 27 dp high, TUNE 18, MENU 35, FPP/TPP 36, JUMP 37, pause rows 33, main menu rows 38. A tap on the left half of ART also jumped (12 m/s), on its right half it also took hold of the camera.
- Now `touch_layout.gd` is the one place: painter, both halves of the touch code, edit mode and gate read it. dp come from the phone (`screen_get_dpi`), the camera hole from its safe area. Always true: 48 dp or more, nothing on anything else (health bars, mana bar and radar included), nothing under the hole or within 16 dp of the edge; who would break it goes to the nearest free place. Sliders `touch_min_dp` 48, `touch_edge_dp` 16, `touch_gap_dp` 8, `touch_max_scale` 2, `touch_min_alpha` 0.2, `touch_step` 0.1.
- Edit mode: main menu > SETTINGS > BUTTONS (`touch_edit.gd`, page in `main_menu.gd`): drag, SIZE, OPACITY, RESET, RESET ALL. Saved at every change in the profile (`touch_layout`, shares of the screen, only what was changed); a damaged entry falls back alone.
- A finger on a button belongs to that button only: no jump, no steering, no camera; a button inside the ring of an open pad stays a button.
- Same rule in the menus: SETTINGS in two columns, the 20 pause rows in four columns (name above, value below), PvP window wider, result card. Not changed: the eight developer tabs and the tuning rail (rows of 27 to 29 dp; at 48 only two sliders would fit).
- Gate [32] `touch_layout_test.gd`: 144 default layouts on nine screens, 360 random changes each taken to every other screen, then real touches. `tools/touch_stills.gd` takes the stills at 2400 x 1080.
- `.agents/rules/ui-pvp-perf.md` still says JUMP belongs on the left half; code and gate have had it beside ATK since block 41c. Not edited (rules need the user's word).

### F2 item 3: a new base APK, so patches are small again (2026-12-25)
- The question was whether every later patch carries the audio again: YES. Each patch is made against the base APK's pack, not against the patch before it. The 73.8 MB of `patch-0f2e4c9` are 352 files: fighter pictures 48.8, fighter models 16.9, music 4.6, imported models 1.6, scripts 1.2, sounds 0.3. So it is eleven fighters far more than the recordings.
- Found before building it: a newer APK installed over `b2da901` would have started with the old patch on top of itself. The APKs up to `b2da901` save a patch without the APK it belongs to, and an entry without one counted as fitting. Shown with the old code ("apk new + patch 0f2e4c9", the old build runs), and online the phone would have fetched the new APK's own full pack once more. The boot code runs from the APK, so this could only be fixed in the new APK.
- Now `Ota.drop_stale()` runs first at every start: a stored patch goes, with its file, when it names another APK or its order number is not newer than the APK's own. `Ota.decide()` ignores anything not newer than the APK. The phone asks for 30 releases instead of 8 (exactly 8 exist, and GitHub's list is not in date order).
- `tools/apk_update_rehearsal.sh`, called by `export_android.sh` BEFORE it publishes: same signing key, package and version code as the published APK; its pack boots with its newest patch and a changed save; then the new pack boots in the same user folder without network. Anything wrong = nothing is published. `tools/pack_list.py` shows what is in a pack; `export_patch.sh` prints it and says from 15 MB on that a new base APK is due.
- `docs/OTA.md` described the first version (full packs of 9 MB): corrected. Gate [23] has the new rules.
- Published as `apk-bdaa38d` (123 MB, "Latest"), rehearsed over `apk-b2da901` + `patch-0f2e4c9`. Checked against the public list: the old APK answers "New APK needed", the new one downloads nothing.
- The first patch on it, `patch-6ba9087` (items 4 and 5): 31 files, 0.8 MB instead of 73.8. The phone's way against the real release list: old patch dropped, 0.8 MB downloaded, checked, mounted, the new build runs. GitHub's list shows a new release about a minute late.
- On the way: gate [29] asked for the menu's track while the HUD asked for the arena's ten times a second, a race the test could lose; it opens the real menu now (8 of 8, half of them on a busy PC).

### F2 item 2: nobody on a head, both in the picture, blows taken are felt (2026-12-25)
- 2a, what was there: two upright capsules, so whoever came down on the other stood there like on a floor; the rival's fall speed never saw the contact, and a walking player carried him along (12 s in one bot fight). Now `off_head.gd`: one per body, asked by the side that moves it (rival `gesture_combat.gd`, player `character_body_3d.gd`); while he slides the two do not collide and he follows the round of the head, on top of the pace of the one below. Slider `head_slide_s` 0.2. Measured: 96 falls (dummy and live rival, five offsets, standing / walking / running below, both ways round, arena edge): off within 0.20 s at most. Online each phone moves only its own fighter; two linked copies: 0.18 s on the falling side, 0.17-0.18 s on the other screen.
- 2b, what was there: the lens may look up 12 degrees, the arm is at most 4.4 m, the rival flies up to 16 m; and the old camera already whipped at 2400 degrees a second when he passed overhead. Now `pair_camera.gd`, locked on, only while the rival is high: long low arm, lens tilts up, both aim at where the two will be 0.4 s ahead, everything on springs, the turn has a top speed, camera shots stand back. On the ground it is exactly zero. Sliders `cam_juggle_*` (max arm 0 = off).
- Seed 19, 20 s: both in the picture 77% -> 100%; not counting the time he is behind his own health bar 74% -> 95%; longest gap 1.03 s -> none; fastest turn in a juggle 2400 -> 373 degrees a second. 18 fights with ten fighters in all arenas: 49-82% -> 98-100% (before the room for the bar was added). `tools/pair_view.sh` measures many seeds without a movie, `tools/clip_copy.sh` is the shared copy step; clips have the phone's HUD size now.
- 2c: `take_damage()` vibrates: 18 ms light, 32 ms heavy, a deadly blow has the KO pattern; one pulse at a time, VIBRATION switch, nothing for burning. The STRENGTH per kind comes from `CombatData.FEEL_EVENTS` times the slider (lengths only from the sliders).
- GATE HOLE closed: `pvp_net_test.sh` and `pvp_online_test.sh` piped the error search into `head -3 | grep`, which under pipefail reads as "no errors" as soon as there are many; a run with 1,600 script errors passed. Errors are captured first now; the repaired gate failed on the broken script and passes on the healthy one.
- Gate [31] `pair_test.gd`; [21] has the head fall between two copies.

### F2 item 1: one swipe is one strike (2026-12-25)
- What was there: two handlers for one touch. The old orb (`gesture_combat.gd`) struck on lift from 90 px on and faked a feint below it; the HUD (`dev_studio.gd`) read the same touch again and struck too. The HUD's half also ignored which finger moved, took the jitter of a finger for a bend, and handed positions instead of directions to the feint break, which therefore never worked from the pad.
- Measured with real touches (`tools/swipe_count.gd`, real time, 160 single swipes of 30 to 600 px in 60 ms to 1.5 s per frame rate), old code, 45 / 60 fps: 30 and 60 px gave no blow in 17 / 21 of 32, 120 px and longer gave two in 29 / 29 of 48; while the left thumb steered, 30 and 60 px gave none at all. A bent swipe: 0 of 8 struck. A guard held perfectly still for 0.3 s and let go threw an uppercut that carried the player to 5.5 m.
- Now `atk_gesture.gd` reads the finished line once and `gesture_combat.gd` alone owns the ATK finger from press to lift: tap = the string, swipe = one strike, sharply bent swipe = the feint break, still press = only the guard; a touch the system takes away strikes nothing. New code: exactly one blow for all 160 swipes at 45 and at 60 fps, 8 of 8 bent ones, 0 for holds; separate swipes all count up to 4 a second for 10 s (40 of 40), three in a row at 5 a second too.
- Sliders `atk_swipe_px` 24, `atk_tap_ms` 220, `atk_bend_deg` 100 (Tab 8, the values of the touch rules). Gone: the half-swipe feint (a short swipe also baited the rival, so its blow did 1.5x) and its slider `feint_threshold_px`.
- Gate [30] `touch_test.gd` (real time, 45 and 60 fps).

### F1 item 5: patch, stills, clip with sound; STOPPED for the user's review (2026-12-25)
- No phone was on adb during the whole block, so nothing of F1 is measured or felt on the Redmi. Open there, in this order: `bash tools/bench_looks.sh looks 9a53428b` (decides 3c), `pace`, `scale`, then the rows "Block F1" of the phone checklist.
- `tools/fight_clip.sh` renders a bot fight as an mp4 with the game's sound. It works on a throwaway copy of the project in `~/.cache/ssz-clip` whose wall clock is replaced by the picture count, because the movie is drawn slower than real time and slow motion, combo windows and flashes would be cut short. The clip for the review: slot 1 against slot 9, Ink Cathedral, LOW, Ink v2, seed 19 (17 different sounds with parry, spell and KO; both fighters in the picture 77% of the time; -15 LUFS). It is a chosen seed: ten measured ones keep both in the picture 49 to 77% of the time.
- What 0.55 does to the ink in Gothic Eclipse (stills shown to the user): the fighters' contours and the floor cracks keep their look, but the wall strokes keep a distance of 9 rendered pixels, so walls at middle distance switch to the next pen size earlier: half as many strokes, twice as large. Only in Ink v2; the Current look has no such strokes.
- Found while filming, older than this block, NOT changed: a rival launched straight up can land on the head of a player who stands still and stay there (4 to 5 s in a test; a training dummy had not come down after 5 s).
- `tools/perf_savers.gd` priced its rows at the default tier's render scale instead of LOW's own; fixed.

### F1 item 4: Gothic Eclipse renders smaller on LOW, steady 40 (2026-12-25)
- 4a: `low_scale_055` now belongs to Gothic Eclipse alone, on LOW alone, and is on (schema 15 switches it on once). Checked in the game's own bench on the PC: 0.65 / 0.65 / 0.55. While the governor runs (normal play on a phone) it starts Gothic from 0.55 and may go down to it; its floor elsewhere stays 0.6.
- 4b: FRAME RATE offers 40 on screens whose rate is a multiple of it (120 Hz): screen rate > 40 > 60 > 90 > 120 > 165. Not the default. A saved 40 on a 60 Hz screen runs at the screen's rate. The 120 Hz mode is always asked for with it, so every picture stays for three refreshes.
- 4c and the 40-against-uncapped bench are PENDING PHONE: `bash tools/bench_looks.sh pace 9a53428b` and `bash tools/bench_looks.sh scale 9a53428b`. Last known Redmi numbers on LOW (48fa203): 56.7 / 52.8 / 46.3 fps; 0.55 saved 2.3-3.4 ms there in the earlier A/B, so Gothic should land above 50, but that is an estimate until measured.
- The bench rows now carry the render scale per arena.

### F1 item 3: Ink v2 readable in the dark, look bench ready (2026-12-25)
- 3b, readable fighters in Ink v2: the light inner edge was read from the surface normals, so hair spikes, plates and cloth hems (flat normals) had none, dark on dark. It is now a line of its own: a second, narrower ink shell inside the black outline, on every contour, never thinner than 1.6 px of the rendered picture (LOW renders at 0.65, the old edge broke into dots). No arena was made brighter. Measured with `tools/roster/readable.gd` + `readable.py` (LOW, 2400x1080, four dark fighters, three places per arena): outline readable against dark places 91 / 90 / 92% before, 94 / 97 / 94% after (Ink Cathedral / Megastructure / Gothic); worst picture 75% before, 82% after. PC GPU at LOW: +0.015 ms of 0.48 (+3%), one more draw per fighter surface, only in Ink v2; none on one's own arms in first person. Sliders `ic2_rim_px` 1.8, `ic2_rim_break` 0.25, `ic2_line_px` 4.2 (schema 14 moves the old defaults).
- 3c: the pause LOOK button already showed only Current / Ink v2; the Settings page lost its OLD INK COMIC row (older looks stay in Dev Studio, Tab 8). Default look NOT changed: that depends on the Redmi bench.
- 3a PENDING PHONE (no phone connected): one command does it, `bash tools/bench_looks.sh looks 9a53428b` (Current, Ink v2, Ink v2 + linear tonemap; two runs each in mirrored order, all arenas, one table). `strokes` retests without the wall strokes. `tools/remote_bench.sh` takes `--set key:value`, `--cap N`, `--label`. Rehearsed on the PC with the game's own bench.
- Seen: the bench gate (perf_test) leans on this PC's profile; with an empty one two checks fail, with or without this change (the VRM outline drops pixels in open sleeves by design).

### F1 item 2: real sound and music (2026-12-25)
- Audio path until now: no sound file and no music at all. `dash_vfx.gd` baked 22 tones in GDScript at load and pushed them by hand into ONE AudioStreamGenerator player every frame, so each new sound cut the last one off (a parry was only its clang, a hit after a block sounded like a hit). Fists had no swing sound.
- Now `sound_bank.gd`: 16 pooled players and two music decks. 37 recordings (308 KB in memory) in sets of three (one hiss set has one): swing, heavy swing, crack, thud, slam, guard, parry, dash, cast, KO, break, menu tap; a cue stacks up to three sets, never repeats a variant, pitch +-3..8%. The arm is heard when it sets off, crack + thud on the tick of the damage. A blocked blow is a steel guard sound, not a punch. The rival's swing is heard too. When all players are busy a sound takes the oldest of its own rank or lower.
- Music: Ancient Rite (Ink Cathedral), Industrial Matter (Megastructure), Evil Incoming (Gothic Eclipse), Night Vigil (menu), all Kevin MacLeod, CC0 from FreePD. Bar-exact loops (82 / 96 / 116 / 102 s), 4.4 MB. Heavy hit -7 dB, KO -20 dB, Ink Cut silent, all on real time. Settings: EFFECTS and MUSIC rows; Tab 8 `sfx_volume`, `music_volume` (both 75%), `music_duck_*`.
- Licences: every sound's own Freesound page read on 2026-12-25 (all CC0), table with author and link in `docs/AUDIO_LICENCES.md`; rebuild with `tools/audio/build_audio.py`. OpenGameArt and kenney.nl refuse automated visitors and BigSoundBank asks scripts not to fetch its audio, so nothing was taken there. FreePD closed in 2025: pages and files are the Internet Archive's copies.
- Still generated: boss awakening, unblockable warning, posture-break and finisher tones, gates, wall kick, cast hum, Ink Cut crack, aura chime, block placing.
- I cannot hear: levels were set by measurement (a phone speaker plays nothing under about 250 Hz, so loudness is weighed that way). A limiter on the output keeps piles of hits under 0 dB (six cues at once peak at 0.94).
- Gate [29] `sound_test.gd`; `tools/fight_clip.gd` renders a bot fight with sound. GPU playtest passed.
- Seen in the clip, not changed: when the rival is juggled high (up to 16 m) the locked camera loses both fighters for seconds.

### F1 item 1: hits you can feel (2026-12-25)
- Vibration never fired: the only vibrate call sat in a dash_vfx function nobody calls. Now `haptic_pulse.gd` (the only file that vibrates) is called from hit_feel(): light 18 ms, heavy 32 ms, parry two 24 ms ticks 45 ms apart, KO 45 then 90 ms. One pulse at a time: an equal or weaker one is skipped, a stronger one takes over; real time, so hitstop and slow motion do not stretch it. Follows the VIBRATION switch; Tab 8 `haptic_*_ms`, `haptic_strength`. Online the winner's KO pulse comes from the packet. Not felt on a phone yet. Blows the player takes do not go through hit_feel(), so they do not vibrate.
- Hitstop 6 / 12 / 15 frames (was 4 / 8 / 10). The three-tap string is not longer: 81.9 frames = 1.37 s on average before and after, for all thirteen fighters (the recovery runs during the freeze), `tools/string_time.gd`. So 5 / 10 / 12 is not needed.
- Input buffer: `buffer_window_ms` was read nowhere, 240 ms was fixed. Now connected, default 240, up to 300; profile schema 13 moves the old values once (4/8/10 and 130), changed sliders stay. Also found: the buffer only ever held old-orb swipes and dashes; taps, pad swipes and feints made while stunned were thrown away. They wait in it now (contract §7).
- `tools/tap_loss.gd`, real touches, 60 s per row, a stun about once a second: at 5 taps/s the blow comes at once after 81% (45 fps) / 72% (60 fps) of the stuns with 130 ms and after 100% / 100% with 240 ms; from 7 taps/s on both give 98-100%. Before: 8-40%. The window changes nothing while nobody hits you.
- Found with it and fixed: a tap that the full two-tap queue dropped still moved the string on, so tapping 9 times a second gave the third blow again and again (3 3 3 3) and fewer blows (199-259 a minute). Now 1 2 3 1 2 3 at any speed, 237-244 a minute. The queue still holds two.
- Found and NOT changed: one swipe of 90 px or more on the ATK pad strikes twice, because the pad's old and new handler both answer the same touch. Fixing it halves swipe damage on the phone; the user decides.
- Gates: contact_test (pulses, buffer, string order), fight_test (6 / 12 / 15, migration).

### F1 item 0: merge markers, permissions (2026-12-25)
- The three merge markers in this file (Ink v2 entry) came from my own half-applied `git stash pop` of 2026-12-24; removed. verify.sh [2b] now fails on markers in any tracked file outside docs/archive.
- Permissions, read from the published base APK (`apk-b2da901`, sha256 62eeffc4..., `aapt2 dump permissions`): VIBRATE and INTERNET are both in it. No new base APK is needed. verify.sh [21] checks `permissions/vibrate` in the preset too.

### Balance of thirteen fighters, state after the run (2026-12-25)
- All thirteen fighters of the select retuned together (health and damage only) after the counter fix moved everybody; numbers, table and how to read it: `docs/STATS_PLAN.md`. `tools/bot_fights.gd` is levelled anew (rival 1.5x health, 100 damage) and does no HUD work.
- Not done / PENDING PHONE: no phone was connected all day (Redmi fps for both looks, LOW setting, feel; iQOO check). The user's repaint picture never arrived. The relay is not deployed.

### Ink v2: clean faces against the light (2026-12-25)
- Ink v2 faces take the same camera-side share of light as the bodies (`IC2_BAND_FACE`): no hard stripe down the nose when the sun stands behind the fighter. The current look is unchanged. PC only, Redmi PENDING PHONE.

### 10 Maelith, the Frozen Oracle (2026-12-24)
- No sheet of her own: built from the small front and side on the roster sheet. Ice crown, ice-pale drawn face, straight black hair, layered plate, ice-edged coat. 18 own clips (still as a statue, one arm behind her, blows that stop dead), card, stats, trait Black Ice (her heavy slows for 1.2 s). All ten roster slots are built.

### 09 Rhaziel, the Furnace Pilgrim (2026-12-24)
- Helm with a fluted chimney and a burning slit, a barred breastplate with fire behind it, a torn robe with embers in the hem, chain links round the waist, iron cuffs, grey mane. 18 own clips (bent, one leg dragged, both fists together, the helm as a weapon), card, stats, trait Last Ember (one killing blow a round leaves him at 1).

### 02 Neris, the Drowned Saint (2026-12-24)
- Porcelain mask with teal veins under a thorned hood, short cape, waist lames, twisted teal ropes with tassels, a three-layer dress on four chains. 18 own clips (she drifts, palms up; blows are gestures of a rite), card, stats, trait Still Water (mends below 30%, 110 a round at most).

### 06 Othren, the Tide Collector (2026-12-24)
- Crossed robe, blue sash with two ends, baggy trousers, bandaged shins, sandals, topknot, the rune wheel of wood, bone and spikes on his back. 18 own clips (a tide: both palms together, weight back and forth), card, stats, trait Undertow (heavies lose a fifth on him).

### 05 Ilyth, the Cinder Widow (2026-12-24)
- Ribbed collar with a torn red skin, spiked shoulders, corset with red seams, long split skirt, claw gauntlets, black bob over the right eye; the sheet's bare neckline and thighs are covered by the dark suit. 18 own clips (a spider: wide stance, forelegs high, raking from above), card, stats, trait Widow's Fire (her heavy burns 30 more over 3 s).

### 07 Saevra, the Silent Vulture (2026-12-24)
- Beaked bone mask with violet slits, high ponytail, feather mantle, long lined cape, folded-wing hip plates, clawed gloves; body, 18 own clips (hunched, straight pecks, a stoop from above), card, stats, trait Carrion Eye (harder below 35% health).
- `vrm_converter.gd`: a hand under the suit colour is still marked as the hand (first person keeps gloves); every fighter scene reconverted. `roster_wear.py`: masks with a drawn edge.

### The rival's counters hit the player; the Redmi goes to LOW (2026-12-24)
- The rival's answers to blind mashing (RIPOSTE, HYPER-ARMOR) took 140 / 49 health from the rival himself; now they are blows of his on the player (`gesture_combat.gd _counter_blow`): his own numbers x `rival_counter_mult` (1.5), inside his reach; guard, parry or dash answers the riposte, parry or dash the armoured swing. Solo is harder for mashers. Gate [27].
- Redmi to LOW: the phone was not connected, so profile schema 12 does it once on model M2101K6P when it takes the next patch (tier LOW, its render scale); any later choice on the phone stays. PENDING PHONE.

### Ink v2 against the light (2026-12-24)
- Found while shooting from a clean profile: this PC has an old saved look (`user://looks/ink_cathedral.json`, light_cam_follow 0.7) that lights every fighter from the camera side. Phones have the shipped, world-fixed light; there a backlit fighter in Ink v2 was nearly solid black. New uniform + slider `ic2_front` (1.1): the ink light takes a share from the camera side. Current look untouched.
- Online: a refusal (P2PDENY) now carries the number of the JOIN it answers; a late "wrong password" could cancel the next, correct try (gate [28] caught it once in eight runs).
- Stills are shot from an empty profile from now on (XDG_DATA_HOME), so they show what a phone shows.

### Online rooms over a relay, not deployed yet (2026-12-24)
- Transport until now: one raw UDP socket on 7778 (`flame_p5_pvp.gd`), same Wi-Fi only: host broadcasts P2PROOM, JOIN / ACCEPT with the stats checksum, SYNC at 30 Hz with the last six blows repeated, 4 s watchdog + rejoin.
- New: `relay/` (Cloudflare Worker + Durable Object per room code, rules in `room.js`, `README.md` with the deploy commands) and `relay_link.gd`, which answers to the UDP socket's calls; `net()` picks one. Same packets, checksum, repeats, room screen. Buttons ONLINE / SAME WI-FI (`pvp_online` remembers).
- Online: 6-letter codes, <= 30 packets/s (relay enforces it too), clear texts for wrong code, full room, code taken, host left, no relay; a cut line dials back by itself for 14 s and the match goes on (link timeout 10 s); rooms per address limited.
- NOT deployed: `data/online.json` is empty, so ONLINE says it is not switched on. No new APK needed (internet permission has been there since the LAN PvP); address + game side ship as a patch.
- Gate [28]: relay rules over real sockets, then two game processes through 100 ms + 40 ms jitter and one cut line. The same rules also ran on Cloudflare's own local runtime (`wrangler dev`, by hand). LAN gate [21] unchanged and green. Two real phones: PENDING PHONE.

### Ismere, the Pale Moth: the white-haired sample becomes a fighter (2026-12-24)
- Who she was: `AvatarSample_D_Darkness`, VRoid Project's stock sample, CC0 (models/vrm/CREDITS.md), slot 0, not selectable; the default rival (`vrm_rival_model` 0) and the stills' stand-in.
- Now: slot 15 Ismere, the Pale Moth (`data/roster/ismere.json`, `build_ismere.py`, `moves_ismere.py`): reshaped adult body, drawn face, white hair + plait, long ears and red eyes kept, moth-wing capes, 18 own clips, card, stats, trait Dust Veil. Default rival is slot 15; the sample stays as slot 0 for tests.
- `fighter_traits.gd`: rules for seven new traits (blow scaling, burn, slow, mending, last stand), one state per body, judged by the victim's side in solo and PvP; `tools/roster/roster_wear.py`: shared wardrobe (legs, bracers, capes, long hair, masks).
- Gates: [18] [19] [25] [26] [27] pass with her; RosterInfo.SLOTS = 15.

### Ink Comic v2, LOOK button, COMPARE LOOKS (2026-12-24)
- Done: `ink_v2` (OFF by default): a second compiled variant beside Ink Comic. Fighters: black shapes with a brushed edge, painted gradients snapped to flat steps, two tones, earthy pull (eyes untouched), light broken inner edge on dark cloth, outline that swells on the shadow side; faces keep the clean SDF band only. Arena: black cast shadows, broken diagonal strokes on walls, long floor cracks, uneven block edges. 24 `ic2_*` sliders; no screen read, no new CanvasLayer.
- LOOK button in the pause menu (left of MAIN MENU) and in Settings, live + saved (`dev_studio.set_look`). COMPARE LOOKS on the select: `main_menu._make_twin` (same bones, own shaders via `character_body_3d.dress_in_look`), Current left, Ink v2 right; `menu_compare_flip` flips one fighter instead.
- Tool: `tools/roster/compare_looks.gd`; roster_stills look argument 2 = Ink v2.
- PC (T2000, 1200x540): HIGH 2.6-3.2 ms Current, 2.6-3.1 Ink v2; LOW Varkhen 2.00 / 1.98. Gates [25] and look_test extended.
- Open: the user's repaint picture never reached the session (text only), so v2 follows the written description. Redmi was not connected: fps for both looks PENDING PHONE.

### Stall log from 45 ms, state of the night run (2026-12-23, base 4724c5c)
- `perf_hud.gd`: frames over 45 ms (was 100) say what they were made of. It named the heavy parry: script 10 ms, GPU 9 ms, about 50 ms inside the engine and 5 MB more memory = the outlined letters of CLANNG! built on first use. The letters are now built under the load curtain (`shader_warmup._warm_letters`), and the combo counter grows in four sizes instead of at every hit.

### Worst frames: 2D warm-up, no scene walk at a beat (2026-12-23, base 0fce593)
- The 74 ms frame was a canvas compile: the first impact slash drawn across the screen. `shader_warmup.gd` now draws one speck of each 2D shape under the load curtain. PC bench replay on LOW: no compile of any kind in the first seconds of a fight.
- The other worst frames (first clash, heavy parry, feint; no compiles) were `fight_director._engine_materials`: at a beat it walked the whole scene for its materials, again every 6 s, and the first beat also read the grade files. Now the files are read at start and the list is renewed 24 nodes per frame between beats. First clash on the PC 11 ms -> 2 ms. Gate [16] (fight_test).

### Phone check: scarf, camera, Varkhen's face (2026-12-23, base 25320a2)
- Redmi, LOW, patch 25320a2, screenshots: Zevrik's scarf trails with its springs; locked on up close his legs ran out of the picture. `cam_ground_follow` 0.75 -> 1.0 (profile schema 11 moves saved profiles still on 0.75). In the menu Varkhen's raised forearm hid his face: it now stands out below his chin.
- Redmi LOW bench: sample fighter 52.7 fps (25320a2), Zevrik 56.5 fps avg over the three arenas. The phone's own saved graphics setting is ULTRA at 120 Hz (left as it was).

### Movement for Varkhen, Kharzul, Dromak (2026-12-23, base c72b54f) — for user review
- 18 own clips each, original hand-keyed poses (`tools/roster/moves_varkhen.py`, `moves_kharzul.py`, `moves_dromak.py`), licence in each json. Varkhen: a gate that walks (upright forearm, shoulder ram, boot). Kharzul: a landslide behind the stone shoulder, bare hand near the floor, heavy = stamp (Fault Line). Dromak: a pair of jaws, both gauntlets open, third tap = clamp (Grave Grip), heavy = buried from above.
- Torso Z+ = left shoulder forward: a right-hand blow turns Z-. First-person punches stay the shared ones.
- `vrm_runtime_test.gd` ended on its third frame, so nothing after its first wait ever ran (since M2): it now runs to the end and checks win pose, intro, contact and fallback for all four. Found with it: a model swap kept the old model's intro lock for a second (`swap_custom_model` clears it).

### PvP on the same stats (2026-12-23, base dbc2695)
- JOIN (field 5) and ACCEPT (field 4) carry `FighterStats.checksum()`. Different or missing = P2PDENY / no link with "UPDATE BOTH PHONES ..." on both screens. An older build is turned away the same way.
- SYNC field 13 = the last 6 blows as "number.move" (`pvp_blows.gd`), field 14 = the move winding up and how far. The receiver counts each number once; a lost packet is covered by the next one. The phone that is hit judges the blow (`gesture_combat.take_net_blow`): reach + 0.5 m, facing, dash, timed parry, guard (0.25x; heavy, feint, cleave, slam and Dromak's grip break it). Aureate Cage sends a quarter back as move 32 + n.
- While linked (`player.pvp_rules`): no Tab 8 damage / health / speed / immortal, no health regeneration, the other phone owns its health and its KO.
- Not covered: thrown spells (one 65-damage blow in reach, as before). Gate [21]: refused version, lost packets round a blow, every packet handled twice, three different moves, both bars equal; gate [27]: guard, grip, parry, dash, cage.

### Fighter stats, solo (2026-12-23, base abefd9a)
- `data/fighter_stats.json` (one line per fighter) read by `fighter_stats.gd` (`of`, `damage(move)`, `power`, `bars`, `checksum`); `player.stats`, rival `s["stats"]`. Traits: Second Wind, Ember Plate, Fault Line, Grave Grip, Clean Read, Aureate Cage; the rival has them too. Tab 8 `fighter_stats`, `rival_hp_mult`. Table + changes against the plan: docs/STATS_PLAN.md.
- Tuning: three rounds of bot fights; Zevrik was at 31% and Kharzul at 61% with the plan's numbers. Final: every fighter 47.5-52.5% overall, 12 of 15 pairings inside 45-55% (Kharzul over Zevrik 58%).
- `vrm_runtime_test.gd` no longer depends on the PC's saved profile.

### Contact sync (2026-12-23, base 92de913)
- `contact_sync.gd` + `gesture_combat.gd` (`_begin_strike`, `_tick_strike`, `_land_strike`): press = facing, step in and wind-up drawings; the contact drawing, damage, sparks, sound, hitstop and launch come in one physics tick. Wind-up 5 frames light / 10 heavy (Tab 8 `contact_light_f`, `contact_heavy_f`); the heavy drawings were squeezed from 15 frames to 10. Two taps queue behind a pending strike; a dash or a hit taken cancels it.
- Covers taps, swipes, burst, feint, riposte, resonance cleave, air slam (contact = landing). Rival: his warning time is his wind-up, the contact drawing goes up on the tick he connects; his timing is unchanged. Not covered on purpose: thrown spells (they hurt when they arrive), nova and the ink-cut overlay (no arm swing).
- The third hit of a string no longer switches to the shared cleave clip after the blow, so a fighter's own finisher is seen. Json clip key `contact` = his drawing lands at another time than the shared one.
- Seen, not changed: the rival's "read" counters (RIPOSTE / HYPER-ARMOR) take health from the rival himself. Gate [26] `contact_test.gd`.

### Rough bosses out of the select (2026-12-22, base 9b50140)
- json `boss_only` + Tab 8 `menu_show_bosses` (OFF): Ink-Vein Oni and Eclipse Sovereign have no card, cannot be picked and are never rolled; slots 13 / 14, the story and the boss rush are unchanged. The grid is always two rows. Gate [25].

### First-spell stall: stale shader warm-up (2026-12-22, base 7b5c545)
- Cause: `shader_warmup.gd` kept its "already warmed" list across a change of picture settings (tier, MSAA, render scale, fog), but a pipeline only fits the settings it was built for. After such a change the first use of each pooled effect built its own mid-fight; the wall cracks of the first landing spell cost about 110 ms on the Adreno. Pools at rest (all instances scaled to zero) were not drawn by the warm-up either.
- Fix: `picture_format()` starts the list over at the next region load after a change; `_one_instance()` warms a pool with one real instance. PC bench replay on LOW: 7-8 pipeline builds in the first seconds -> 0 (one canvas build left). Gate [10].
- Redmi LOW (fab85a5): worst frame 156 -> 74 ms, INK_CATHEDRAL 1% low 10.6 -> 16.3, overall 51.2 avg / 24.4 1% low. Stats plan: `docs/STATS_PLAN.md` (no code, waits for the user).

### Stall log names its cause (2026-12-22, base a0dd403)
- `perf_hud.gd`: a bench frame over 100 ms now also says the compile kind (canvas / mesh / surface / draw / special), what was drawn for the first time (first region, first 6 s), and the render thread's CPU time. Gate [9].

### Room arena (2026-12-22, base a3a54f3)
- The host picks the arena in the Custom Room (one row, a tap = the next one; first offer = the arena fought in last). It rides ACCEPT (field 3) and the host's SYNC (field 12); the joiner travels there on the link and follows if it missed it. An older host names none = first arena. `flame_p5_pvp.gd` (`room_region`, `host_region`, `match_region()`), gate [21] (host picks 2, joiner offers 1, both stand in 2).
- Redmi bench a3a54f3 (LOW): 46.5 and 48.5 fps in two runs (51.9 before M2). On the PC, old and new code alternated: +0.03 ms script time (4%), so about 1 fps is real, the rest is spread between runs. Looping clips measured: no cost.

### The four original fighters are selectable (2026-12-22, base 68dd672; user request)
- Slots 11 Void Wanderer (`hero.glb` -> `demo_fighter.glb`), 12 Gilded Veil, 13 Ink-Vein Oni, 14 Eclipse Sovereign: `data/roster/*.json` with `model` + `outfit`, `VrmFighter.original_path / outfit_for`, `RosterInfo.SLOTS` 14, grid 7 x 2 ("OG"), cards by `build_cards.sh`. Old models as they are (no VRM, shared clips); Oni and Sovereign are rough box models. An older build reads slots 11-14 as "none sent".
- `menu_test.gd` + `menu_stills.gd` now also put `dev_profile.json.bak` back: "new player" gates were starting from its leftovers (cause of the odd punch_test and a4_test failures).
- Gate [25]: every fighter incl. the originals previewed, fought and left twice, own outfit only, no leak. The previous commit's push waited for this one: its verify tree held an untracked .uid file.

### Block M2 Zevrik's own movement (2026-12-22, base 626b7c7) — STOPPED for user review before Varkhen, Kharzul, Dromak
- Existing before: 23 shared clips in `models/hero.glb` (our own scripted key poses, no mocap), retargeted to every VRM fighter; combat picks them by fixed name. No per-fighter clips.
- New: json `moves` block (file, tap string, heavy string, per clip speed / hold / lean / trail / limb), read by `vrm_fighter.gd` (`moves_of`, `move_of`, `_own_clips`, `_shape_clip`); anything missing is the shared clip. Tab 8 `own_moves` (ON), `moves_walk_share`.
- Zevrik: 18 clips in `models/moves/zevrik_moves.glb`, keyed by `tools/roster/moves_zevrik.py` + `build_moves.py` (Blender). Licence: original, hand-keyed for this game, nothing traced or copied. Idle in menu + select, intro at fight start, win pose in third person under the result card (card moved to the right).
- Same length and contact time as the shared clips (gate [19]). Pose vs hit: tap damage still lands on the tap, 0.083 s (lights) / 0.25 s (third tap, heavy) before the contact drawing, as it always did for every fighter; no new mismatch.
- Bugs found and fixed for every fighter: no clip looped (idle froze after 1 s, run after one stride); the player's model hung 0.9 m over the floor in third person (`model_on_ground`, `cam_ground_follow` keeps the framing); the heavy-hit crater disc hung at knee height.
- `punch_test.gd` now selects the procedural fighter itself (it relied on the saved profile); `arena_test.gd` holds the body up in the pillar check (it was falling through the floor, collision off). Tools: `moves_sheet.sh <id> <label> side|front|fight [s]`.

### LOW arena shader (2026-12-22, base cbe073f)
- `arena_cel.gd` `set_low` / `_tier_code`: on LOW with `perf_low_arena` (default ON) `ref_desat` / `ref_shade` (3 pow) / key colour run per vertex, the half-tone and edge-lip code with its derivatives is not compiled, the beat grade has no grain on the arena. Kept: hard bands, wall gradient, ink edges, floor tone, fake lights, vignette, water.
- PC, LOW, 2400x1080: 0.67 -> 0.56 ms whole frame. `tools/perf_savers.gd -- arena` shoots the same frozen frame with both shaders: worst pixel 6 / 255 (region 2 differs by its moving water).
- Redmi LOW: 41.0 / 18.0 / 21.26 ms (cbe073f) -> 51.9 / 21.8 / 15.25 ms (0f1e1c8). A/B in one run: old shader +5.23 / +4.53 / +6.52 ms (INK / BLAME / GOTHIC), scale 0.55 -2.36 / -2.32 / -3.39. bench/M2101K6P/2026-12-22_2033.md, _2034.md.
- Phone A/B can price chosen rows only: `bash tools/remote_bench.sh --serial S --no-install --only low_arena,scale` (five rounds each).
- `export_patch.sh` waits until GitHub's public list shows the new patch, and `post_patch_check.sh` starts the phone once more if it still saw the old one (today's LABEL_FAILs were that lag; every patch mounted on the next start).

### Block U main menu + character select (2026-12-22, base fc32d44)
- Existing before: 20-row in-fight pause menu (`flame_p5_pvp.gd`), OTA boot screen, Custom Room popup, result card (Retry / Combat Feel), `tools/key_art.gd` (dev only). No title, main menu or fighter picker.
- `main_menu.gd`: one Control inside DevStudio, painted with `hud_batch.gd`. The live fighter is the player's own model (rival hidden and frozen, `p5_camera_override` freezes the fight); a second Camera3D frames him on a spot found clear by rays. Opens only when boot.gd started the game (root timer `OtaConfirm`), never for tests, remote bench or `ssz_pvp`; Tab 8 `menu_at_start` turns it off.
- Choice = `vrm_model` / `vrm_rival_model` (roster slot), `menu_rival_random`, `menu_arena`, saved in the profile. `gesture_combat.gd` `seat_rival_slot` / `name_rival`. Sizes and timings: `menu_*` sliders.
- `DevStudio.go_back()` = Android back + Esc; `quit_on_go_back` is off. Training = STATIC_BAG + immortal, both restored on the way out.
- PvP: roster slot in JOIN field 4, ACCEPT field 2, SYNC field 11; a build without it leaves the peer's fighter to the own rival pick. Links from the menu start in arena 0 (no arena pick in the room yet).
- Fixed on the way: every model swap leaked its A4 smear ribbon (2 nodes per match); a rival seated before `fighter_model` was on kept the old model.
- Unbuilt fighters: json with name / element / style / accent only (no `base_vrm`; `reconvert_all.sh` skips them); locked silhouettes cut from roster_sheet. Styles are printed on the sheets for Zevrik and Saevra only, the other eight are my wording.
- Gate [25] `menu_test.gd`; stills `tools/menu_stills.gd`.

### Block H mouths (2026-12-22, base 0d5d527)
- json `face.mouth` (mm; defaults in `roster_shape.gd MOUTH_DEFAULTS`): the converter closes the lip slit, drops the base mouth and lays one card (feature 9); `FACE_GLSL drawn_mouth` draws the line from `expr.z` (1 closed, below 1 pressed, above 1 open with teeth) and `expr.w` (win grin, set for key 8 only; the base model ignores it). The "under the chin" shadow no longer paints the lips. Same draw calls; the sample has no `mouth` entry and is unchanged.
- Redmi bench 2026-12-22_1922 (patch 0d5d527): 41.7 / 18.6 / 21.11 ms.

### Item k follow-up: Redmi numbers, OTA base guard (2026-12-22, base 781ae03)
- Redmi: apk-b2da901 installed over adb, patch-781ae03 (0.4 MB) downloaded and mounted by itself (LABEL_OK). Bench and A/B: bench/M2101K6P/2026-12-22_1855.md, _1856.md (numbers in PROJECT_STATE). The A/B `scale` row was a no-op on LOW (0.65 -> 0.65); it now tests 0.55 there.
- OTA: state entries store `base`; a stored patch made for another APK is dropped at boot and skipped by roll back (`Ota.fits`). "New APK needed" links the release that has the APK. Both run from the APK's own boot code, so phones get them with the NEXT APK.
- `remote_bench.sh` no longer switches stay-awake off at the end (`--stay-awake` to opt in).
- Open: a 123 ms Redmi frame with 1 compile in a closing spell. `perf_savers.gd compiles` logs nodes added mid-fight: none.

### Item k: frame pacing, LOW GPU savers, small OTA patches (2026-12-22, base b2da901)
- Existing before: menu FPS row (60/120/165, forgotten at restart), `display_refresh.gd` request, governor, `low_scale_055`, `c1_occlude`, shader warm-up, physics interpolation on.
- Pacing: `perf_fps_cap` in the profile (0 screen rate, 60, 90, 120, 165; 90 falls back to 60 if the screen refuses), `perf_vsync_only` (OFF: on the 60 Hz PC it made no difference, the idea is for the 120 Hz iQOO). Swappy mode is a project setting (`display/window/frame_pacing/android/*`): needs a new APK, not changed.
- LOW savers, all neutral by default: `perf_low_occluder_fade`, `perf_low_simple_cel` (`//LOW_CUT{ }` blocks of the fighter cel shader not compiled), `perf_low_layers`. PC, LOW, 2400x1080, median GPU ms: shipped 0.69; no fade 0.63; simple cel 0.68; layers off 0.69; scale 0.55 0.57; all four 0.52. A/B bench rows `occlude`, `low_cel`, `layers` price them on the phone.
- Shader compiles after warm-up (PC, 3 regions, every bench action): 0 while drawing, 11 background specialisations + 1 surface + 1 canvas, worst frame 24.7 ms. No pre-warm change.
- OTA: every patch used to be the full project pack (45.5 MB), so a new base APK alone would not shrink it. `export_patch.sh` now uses `--export-patch` against the base APK's pack (from its release, checksum checked) and rehearses the phone boot. Proof: base + small patch = full export, 406 files byte-identical.
- Gates: `perf_test.gd` `_check_pacing_and_savers`; verify.sh greps for `--export-patch` + the rehearsal.

### Block H eye pass + Zevrik hair (2026-12-22, base aac7e3e)
- Existing before: `roster_shape.gd face_field` eye_open (vertical squash of eye + socket), `vrm_converter.gd` iris scale / brow tilt / lash hide. They only squashed the base model's quads: eyes stayed wide, and a blink showed an open dark socket with a white slit.
- New: json `face.eyes` (defaults + docs in `roster_shape.gd EYE_DEFAULTS`, mm). The converter measures the socket holes (open mesh edges round each iris), closes them round the new eye (`eye_field`), drops the base eyes / brows, lays one card per eye (features 6 / 7) and one strip per brow (8) on the skin. `FACE_GLSL drawn_eye` draws lid line, white, iris, pupil; the lid closes onto the lower line with `expr.x`; look and brow travel are scaled by `eye_move`. The shadow under the brow and an eye bag go into the painted face tile. No new surface: same draw calls. Base model: no `eyes` = old path.
- Also: the thin light line across the cheek (a gap between two paint shapes) is gone on every roster face. Zevrik's hair: head band 1.38 -> 1.09 (front), side unchanged at 1.40.
- Tools: `roster_stills.gd ... face` (close-ups, all expressions, fight distance), `tools/roster/face_look.sh`, `face_set.sh`.
- Gates: [18] drawn eyes present, base eyes gone, iris visible, sample keeps its own; [19] eye uniforms, blink and every expression reach the four fighters.

### Block H 04 Dromak, the Burial King (2026-12-22, base ef5ffbe) — STOPPED for user review of Zevrik, Kharzul, Dromak
- Heavyweight: shoulder span x1.42, tomb-stone gauntlets (rock blocks with bevelled faces, gold runes on the outer slab, stone fists), slab breastplate and yokes on ropes over a ragged sleeveless vest, stone hip slabs, hide apron over a torn skirt (4 spring panels), stone knees, wrapped shins, shaved head with a short crest, face scars.
- `roster_parts.py`: json `trunk_min` [half width, front, back] gives the trunk surface a minimum bulk (the base torso is hollow at the small of the back; cover it with a full vest), `trunk_cap` raises the shoulder-row limit.
- Ink Comic paints plain stone black: big blocks need lit bevels (`plate` on a flat surf) or they vanish.
- Silhouette game/sheet front: hem 1.00, shoulders 1.01, chest 0.85, waist 0.81; coat / hips 0.55 / 0.52 and head 0.48 because the sheet's gauntlets hang there (head band: ragged shoulders) while the game holds them up in guard. Skin rendered #C3A18C vs sheet #BF9F88.
- Numbers: 18,589 / 5,828 tris, 9 draw calls; GPU HIGH 2.80 / LOW 1.96 / Ink Comic 2.73 ms. Pose error 8.3 deg.
- Open for all three: eyes keep the base model's large whites and lashes, so faces read softer than the sheets; phone look and Redmi / iQOO numbers PENDING PHONE.

### Block H 08 Kharzul, the Fault Walker (2026-12-22, base 0f65a0f)
- Lopsided on purpose: one huge horned rock pauldron on his left with lit jade faults and two lames, stone vambrace on the left arm, bandages on the bare right arm; cracked stone cuirass with ink gaps, leather harness with an iron ring, sash with a spring tail, jade-trimmed overskirt over a torn kilt (4 spring panels), stone knees and shins, shoulder-length hair parted in the middle, face scars.
- Parts are authored in T-pose: "up" on a lowered arm is back along the bone, so horns on a pauldron lean toward the body in the builder.
- Converter fix (`_median_cut`): a colour group with no more distinct colours than palette slots keeps them exactly. The cut splits by vertex count, so small accents were averaged away (jade #64E39B came out #6ED999; gate [18] caught it). Sample + all roster fighters reconverted; Varkhen checked before/after in HIGH and Ink Comic: no visible change.
- `bash tools/roster/reconvert_all.sh`: converter over the sample and every roster fighter (after any converter / map / shape edit).
- Silhouette game/sheet front: hem 0.96, coat 0.70, waist 0.83, chest 0.99, shoulders 0.98, head 1.14 (coat / hips / waist: the sheet's hanging arms are in those bands). Skin rendered #B28D76 vs sheet #AE8A75.
- Numbers: 19,445 / 5,361 tris, 9 draw calls; GPU HIGH 2.83 / LOW 2.00 / Ink Comic 2.80 ms. Pose error 7.2 deg.

### Block H 03 Zevrik, the Hollow Gale (2026-12-22, base 46c6698)
- Shared builders: `tools/roster/roster_parts.py` (surfaces for trunk / arms / legs; bevelled plates, stone tiles, glow + ink lines, bands, wraps, rocks, spikes, skirts and ribbons on spring chains, scarf, hair cap + locks, face marks). Each fighter is now a short `build_<id>.py`; Varkhen's builder stays standalone (approved; sharing would reshuffle his random hair).
- `tools/roster/look.sh <id> <label>`: build + HIGH stills + one strip next to the sheet.
- `vrm_model` / `vrm_rival_model` now mean the roster SLOT (0 sample, 1 Varkhen, 3 Zevrik; empty slot = sample), read from `data/roster/<id>.json`, not a file-name list index: a new fighter never changes who a saved value points at. Range 0-10.
- Zevrik: slim build (shoulder span x1.25), wound scarf + two spring tails with green burning tips, three-layer winged chest plate with green veins, crossed sash, torn half-skirt, hip plates, winged vambraces, tall pointed boots, hair combed back with the fringe over the right eye.
- Silhouette game/sheet front: hem 1.03, coat 0.93, waist 0.99, chest 1.16, shoulders 0.83 (guard pose lifts the arms), head 1.38 (spiky hair wider than the sheet's from the front). Skin rendered #DDCBBD vs sheet #DFCCBC.
- Dark cloth is navy under the shader's tint, so scarf / skirt / wraps are a step lighter than the sheet to stay separate from the suit.
- Numbers: 16,714 / 4,982 tris, 9 draw calls; GPU HIGH 2.74 / LOW 1.91 / Ink Comic 2.66 ms. Gate [19] now checks every roster fighter (slot, load, pose error 6.1 deg, fit, painted skin).

### Block H Varkhen approved + 2 review fixes (2026-12-22, base 09e76f0)
- User approved Varkhen (1c) with two fixes. Roster order after them: 03 Zevrik, 08 Kharzul, 04 Dromak, then STOP for review; later 07, 05, 06, 02, 09, 10 (Maelith has only `roster_sheet.png`).
- Breastplate: the cream squares were the stepped highlight + MatCap on gloss-masked facets ("Armor" in the material name). The cuirass is now non-gloss (`Varkhen_Cuirass_Plate`): one keeled breastplate over 3 chevron lames, each overlapping the next, with a lit lower lip and an ink gap under it (`trunk_strip`). Tones sampled from the sheet (#5A5857 plate, #979491 lip): on near-black plates `vrm_black_floor` lifted the black gaps to the plate tone and they vanished.
- Coat: `COAT_DEPTH` 1.3 (front to back, 0 at the belt, full at the hem). Side hem 0.584 -> 0.637 m incl. the striding legs; front table unchanged.
- `silhouette.sh` also measures the side view when the json has "sheet_side"; masks now use an own render layer (a drifting arena crate had got into the frame). New `tools/roster/strip.sh` (crops side by side).
- Numbers: 17,977 / 5,945 tris, 11 draw calls; GPU HIGH 2.87 / LOW 1.93 / Ink Comic 2.79 ms.

### Block H step 1c: Varkhen armour bulk + painted face (2026-12-22, base 9247d8b) — APPROVED 2026-12-22
- Existing-system search first: no face-paint system existed (skin was one flat palette colour; the A5 shader shapes only tint blush / under-eye / forehead); Ink Comic used the global `ic_skin_*` colours for every fighter. `_paint_face_skin` (converter), `skin_tex` / `face_rim` / `ic_skin_tint` (shader, per material) are new.
- Armour (`tools/roster/build_varkhen.py`, Blender parts 7,287 tris, 55 objects): pauldrons x1.6 (`PAUL`), 4 layered lames with a bell-domed top shell and upright crest spikes; `trunk_plate` replaces `trunk_band` (multi-row plates 4-5 cm off the body, 8 mm thick, keel ridge, dipped neckline): breastplate, backplate, 3 stepped faulds; gauntlets/greaves/knee cops/boots/sabatons thicker with flared rims; 3-lame tassets; coat panels flare with `coat_flare(y) = 1 + 1.05 t^0.8` (bones, vertices and ember teeth).
- Silhouette tool: `bash tools/roster/silhouette.sh <id> [label]` (stills `mask` mode = orthographic flat-black fighter on white, `silhouette.py` = band widths sheet vs game at 1.80 m; json `sheet_front` box + threshold). Varkhen game/sheet: hem 0.62 -> 0.94, coat 0.54 -> 0.76, shoulders 0.98 -> 1.13, chest 1.11; hips 0.60 only because the sheet's A-pose arms hang in that band (the game is in guard).
- Face paint (`vrm_converter.gd _paint_face_skin`, json `face.paint`): a 1024 px atlas tile rasterised from the face triangles in rest space; landmarks from the iris boxes, mouth, brow fit and the kept face triangles; shadow under the brow, temple, below the cheekbone (wedge), jaw, under the nose, one nose side; ink on the nose side + nostril and along the jaw, traced from the face's own front contour (`jaw_line_m` 5 mm, `jaw_facing` 0.6; thinner lines vanished in the mips). 1,130 tris, 835,991 texels, 0 mirrored, ~5 s. Shader: kind 8 skin reads the atlas only with `skin_tex` 1 (no new branch).
- Skin colour: the albedo is pre-compensated so the arena render (region 0, HIGH) lands on the sheet. Rendered lit #DEB99D / shadow #AB8776 vs sheet #DEBA9D / #AF8A76 (with the sheet hex itself as albedo the arena key lifted it to #FAE2BE, pale yellow). Ink Comic: own painted skin (`ink_comic_own_skin`) x `ic_tint` #FFF7E0 -> #DDBAA0 / #AA8879.
- Face rim: painted faces keep only `roster_face_rim` (Tab 8, default 0.15) of the back-light rim; the sphere normals put the whole jaw in the rim and washed the jaw ink out. Sample: full rim.
- `roster_stills.gd`: mid-hit re-aims on the hips for 3 frames before the shot (a single placement framed a stale hips point, 1 m from the camera).
- Numbers: 17,733 tris HIGH / 5,197 LOW, 11 draw calls, palette 18 (1b: 16,248 / 5,764 / 11). PC (Quadro T2000, 1200x540) TPP idle GPU ms: HIGH 2.85 / LOW 1.88 / HIGH + Ink Comic 2.77 (1b: 2.76 / 1.89 / 2.67; sample 2.67).
- Gates: [18] Varkhen `skin_painted` + `ink_comic_own_skin` match the json, sample keeps palette skin; [19] Varkhen `skin_tex` 1, `ic_own_skin` 1, `face_rim` = slider, `ic_skin_tint` set; sample 0 / 0 / 1.0 / white. Warnings gate: 82 scripts clean. Sample reconverted (source hash).
- Still unlike the sheet: breastplate reads as stacked bands with stepped cream MatCap squares, not scale plates; paint shapes are hard polygons; side view coat stays narrow; bandaged forearms hidden in guard.

### Block H step 1b: Varkhen body + face (2026-12-22, base 47e392e) — STOPPED for user approval before chars 02-10
- Existing-system search first: only `DEMO_MORPHS` (blend shapes of the procedural demo fighter) existed; nothing reshaped a VRM body or face, so `roster_shape.gd` is new (shared by `vrm_converter.gd` and `tools/roster/dump_rig.gd`).
- Body (`data/roster/<id>.json` "body"): per-bone "scale" (skin + child offsets) and "joint" (offsets only), keyed by bone name, side-less name or "~word"; leg/spine growth lifts everything above the hips so the feet stay on the floor; `flat_front` presses the base bust flat. Rests keep their rotations (only origins move), binds are rewritten, no new bones, so every clip retargets as before. Varkhen: shoulder span x1.25, upper-arm / forearm radius +29% / +41%, neck +28%, hip half-width 0.139 m vs chest 0.146 m, head top 1.797 m in the asset. In game the head-height fit scales him to the hero's head like every VRM (fit 1.040), so the build reads as adult proportions, not a taller fighter.
- Face ("face"): jaw_long / jaw_wide / chin_square, brow_fwd / brow_down, eye_open (vertical squash of lids, whites, lines), iris scale 0.78, brow tilt/drop, `brow_px` thick ink brows (alpha dilation of the brow texture), eyeline recoloured + thinned (`line_color`, `line_open_px`), `FaceEyelash` hidden, `a5_scale` per fighter (blush 0, under-eye 0, lash width 0.4), flat `skin` colour. Red eyes + right-cheek scar kept. The sample model is untouched (gate: its blush stays).
- Blades: wider crescent (control points x sqrt(1.25), width 0.165); each slab side is baked as vertex colour (red +Z, green -Z) -> converter meta `vrm_thick` -> Tab 8 `fighter_blade_thick_cm` (default 4.0 cm, built 2.4) pushes the two faces apart at load, one cached mesh per value.
- Converter fix: `_skin_count` (a flat skin colour gave fewer than 3 skin palette entries, so a hair colour was marked as skin).
- Numbers: 16,248 tris HIGH / 5,764 LOW, 11 draw calls, palette 18, tiles 14 (step 1: 16,472 / 5,067). PC (Quadro T2000, 1200x540) TPP idle GPU ms: HIGH 2.76 / LOW 1.89 / HIGH + Ink Comic 2.67 (step 1: 2.77 / 1.89 / 2.68; sample 2.67).
- Gates: [18] `_check_build` (0 extra bones, 0 turned rests, shoulder span x1.250 and head bone +0.085 m against the json's "expect"), blade slab sides (+568 / -568) + slider registered; [19] Varkhen pose error 6.6 deg (<= 12) at hit_recoil@0.50 Elbow_L>Hand_L, fit 1.040, thickness slider swaps + caches + keeps the material, Varkhen blush 0, sample blush > 0. Warnings gate: 82 scripts clean.
- `roster_stills.gd`: front/side camera 3.6 m (was 3.2) so the 1.80 m build + blades fit; mid-hit aims at the Hips bone (the attack clip carries the hips forward). `art/roster/varkhen_rig.json` replaces `AvatarSample_D_Darkness_rig.json` (the dump is per roster entry now).
- Still unlike the sheet: torso reads slimmer than the sheet's plate bulk (plates follow the body, not oversized); face skin is flat (no painted shading); skin reads pale under the arena key.

### Block H step 1: Varkhen, the Ash Warden (2026-12-22, base e38111d) — STOPPED for user approval before chars 02-10
- Sheets: the user's 10 attachments saved as `docs/roster/01_varkhen.png` ... `09_rhaziel.png` + `roster_sheet.png` (`.gdignore`, never imported); no single sheet for 10 Maelith. Accents recorded in `docs/roster/README.md`.
- Pipeline (`tools/roster/`): `dump_rig.gd` (base VRM bones, limb radii, torso, head, face points -> `art/roster/<base>_rig.json`), `build_varkhen.py` (Blender 5.3 CLI: rigid plates weighted to one base bone each, 3 x 3-bone `CoatSkirt_*` coat chains, hair cap + spikes, scar, `Prop_BackBlades`), `build_fighter.sh <id>` (rig -> Blender -> import -> convert -> import), `roster_stills.gd` (front/side/face/mid-hit/TPP idle + GPU ms), `compare_sheet.sh` (sheet beside the stills).
- Converter: `--roster <id>` grafts the parts GLB onto the base skeleton (new bones by name, own skins), hides base materials (`hide_materials`, base meshes only), undersuit on body skin, ear trim, iris tint, drops base hair/skirt/sleeve/bust springs and adds the coat chains; props become their own node; roster parts always inked. Data: `data/roster/varkhen.json` (accent #FF482B, palette, props, springs).
- Runtime: Tab 8 `vrm_model` / `vrm_rival_model` (index into models/vrm; 0 = sample, default unchanged), `fighter_back_blades` (on) + `fighter_back_blades_low` (off = hidden on LOW); cel materials keyed per owner (`vrm_owner` "rival" set in `_dress_rival`), so the rival never shares the hero's material; `ic_own_accent` uniform keeps the fighter's own accent in Ink Comic.
- Bugs found + fixed on the way: hair spikes were dropped by `hide_materials` "_HAIR" (now base meshes only); new atlases were never imported (face drew white) -> `build_fighter.sh` imports after converting and gate [18] checks each atlas loads; hair cap and blade strips had inward winding. A `models/roster/*` export exclusion was tried and reverted (`export_patch.sh`: NEW_APK_NEEDED, presets cannot ride a patch); it goes in with the next APK, so the 500 KB parts GLB ships in patches until then.
- Numbers: Varkhen 16,472 tris HIGH / 5,067 LOW, 11 draw calls, palette 20, face atlas 1024 (512 LOW), albedo atlas 2048 (1024 LOW), parts GLB 5,802 tris / 31 bones. PC (Quadro T2000, 1200x540, TPP idle frame GPU ms): HIGH 2.76, LOW 1.89, HIGH + Ink Comic 2.67 (sample at the same framing 2.68).
- Gates: [18] Varkhen roster checks (prop node + sliders, 3 coat chains live, accent in palette, every atlas loads), [19] `_check_roster` (slider picks Varkhen, blades HIGH on / LOW off / LOW slider / Tab 8 off, refresh leaves slot visibility alone, rival gets its own material, Ink Comic own accent).
- Not like the sheet yet (base body + face are the CC0 sample girl's): slim build, big-eyed face, bandages hidden in the guard pose. Options for step 2 in the report.

### Block S "Ink Comic" look preset (2026-12-22, base 3f1d807)
- Tab 8 `ink_comic` (off by default, not default until the user approves on phone) + 16 `ic_*` sliders (VISUALS); 12 `ic_*` palette colours in every region look (Tab 5 colour rows, `LookLibrary.INK_COMIC_DEFAULTS` = the spec hexes).
- Fighters (`character_body_3d.gd`): `//IC_*` placeholders compiled into the 5 fighter shaders only while on (`_compile_fighter_shaders`, `set_ink_comic`). Hard 2 bands (face SDF + body), flat palette colour per class (skin = kind 8 / face, dark cloth = luma < `ic_dark_luma`, accent = saturation > `ic_accent_sat`), object-space diagonal hatch in shadow (no swim; skin hatch slider, 0 by default), bone inner rim on dark cloth (`ic_rim_px` @1080p via fwidth of N.V), one black ink at constant screen width (`ic_outline_px`). VRM eyes and kinds 3-6 untouched. IC params ride `CEL_SHARED_PARAMS`, so VRM copies and FPP cut copies get them.
- Arena (`arena_cel.gd`): `//IC_GLSL` + `IC_EDGE_INK` compiled in only while on (`set_ink_comic`, `set_ink_comic_values` per region). Floor / wall / pillar classes with their own 2 tones, world-space hatch in shadow, hand-wobbled tile seams + sparse tapered cracks; lines thinner than a pixel fade out (no distance dots or moire). Wall/pillar ink hull stays tier-gated (MED/HIGH).
- `look_director.gd`: `_apply_ink_comic` on every look apply + a signature poll every 0.5 s, so Tab 8 edits show live.
- Gate: `look_test.gd` `_check_ink_comic` (37 checks: off by default, sliders/colours registered, code absent when off, compiled into arena + hull + cel + all ink shells when on, slider and colour values reach arena + fighter + every cached VRM copy, taken out again). New tool `tools/stills_pair.sh` (before/after sheets).
- PC numbers (Quadro T2000, 1200x540 stills, VRM avg GPU ms): HIGH 2.42 off / 2.30 on; LOW 1.75 off / 1.62 on (code compiled out when off; on, it replaces the lit path's extras). Phone captures, 10 s clip, Redmi + iQOO bench lines: PENDING PHONE (stop if Redmi LOW drops > 5 fps).

### Profile schema 10: anime_step_fps 24 -> 12 (2026-12-22, base a6dfe89)
- User: "anime_step_fps: migrate my profile to 12 (the new default)". `DEFAULT_MIGRATIONS[10] = {"anime_step_fps": [24.0, 12.0]}`, `PROFILE_SCHEMA_VERSION` 10: a saved 24 (old default) moves to 12 on the next load, any other value stays. Gate: `fight_test.gd` (24 -> 12, a picked 18 stays, stamped 10). The Redmi profile moves when it mounts the patch.

### PvP: stand-in runs no AI, two-way handshake with retry + timeout, link watchdog, real 30 Hz (2026-12-22, base 59ab7db)
- User: "the remote stand-in must never run AI (input from network only), and handshake needs a timeout + retry on both sides. Add both to gate [21]." Both OPEN BUGs of the entries below are fixed in `flame_p5_pvp.gd`.
- Stand-in: while a match or its handshake is live the module holds `combat.ai_mode` at `NET_AI_MODE` (0 = STATIC_BAG) every frame and gives the solo mode back on disconnect / link loss / give-up. Before: a phone boots ADAPTIVE_RIVAL and the stand-in fought on its own.
- Handshake: the host no longer links on a JOIN. It answers ACCEPT, waits in `host_pending` resending ACCEPT every 0.25 s, links on the client's first SYNC (packets proven both ways), gives up after 5 s with "CHALLENGER AT x NEVER ANSWERED ... Still hosting". One challenger at a time (other IPs ignored while pending/linked). Client unchanged: JOIN every 0.25 s, 5 s timeout text.
- Watchdog (both sides): nothing from the peer for 4 s = link lost. Host keeps the room open; client rejoins the same host (JOIN marked `:R`) for 5 s, the host restarts its side on that mark, both start a fresh match. Every link (first or relink) now refills HP and resets the duel (`_refill_fighters`, shared with the rematch); a relink used to keep the dropped round's HP.
- Network clocks run on real time (`Time.get_ticks_usec`), not `delta`: KO slow-mo / hitstop scale `delta`, so a side in slow-mo sent SYNC a few times a second. The send accumulator keeps its remainder: resetting it to 0 sent on every 3rd frame at 60 fps (2 x 16.67 ms is a hair under 33.33 ms) = the 20-23 packets/s seen last night. SYNC is accepted only from the peer's IP and port.
- Numbers, laptop, two windowed copies (`auto_pvp.gd`, new `lport=7779` for the 2nd copy), rival AI live: before (10 s) 21 SYNC/s (min 15), 483 phantom damage vs 260 real, max gap 117 ms; after (20 s) 30 SYNC/s both ways (min 29, 600 in / 599 out), phantom damage 0.0 on both sides, 7 swings = 7 hits = 7 pulses each way, max gap 35-50 ms.
- Gate [21] (`pvp_net_test.gd`) new checks: client drops the first 2 ACCEPTs and still links; ADAPTIVE switched on mid-match is undone within 0.1 s and comes back on disconnect; no damage before the peer swings; a link starts with full HP; host goes silent -> client drops after 4.3 s, rejoins, both relink with fresh HP, 31 SYNC/s again; a ghost joiner that never answers gets 5 ACCEPTs in 1.2 s and the handshake times out with the room still open. Test pacing: the client waits 0.5 s before its first swing (the host now links one SYNC later; the "stray early hit" of the first run was the client's scripted swing 1 landing before the host's check: pulses in = hits taken, proxy AI idle), and the host goes silent only after it sees the client in the new round. Both rematch orders pass.
- Phone / two-device run: PENDING (Redmi PIN-locked; laptop still on the isolating router, waiting for the hotspot).

### Anime look v2: no more blocky fighters (2026-12-22, base 2db90c4)
- User: "make the game look anime ... I don't want to look at blocky character anymore" (green light for the whole look). Cause found in stills (PC, HIGH + LOW): the A3 "reference look" defaults, not the model. `ref_saturation` 0.35 greyed every colour, `ref_shadow_flat` 0.8 painted every shadow as a near-black slab (the hard stripe down the face), `ref_fold_strength` 0.8 drew 7 radial wedges on dark cloth and posterised the texture against a 1/16-size blur (the "blocks"); `a5_core_shadow` 0.5 darkened more. On LOW the 6k LOD broke the hair into shards and LOW had no fighter ink.
- New defaults (schema 9 migration, only untouched values move): saturation 1.0, flat shadow 0, folds 0, core shadow 0, hair ring 0.45 (was 0.8), VRM hair rim 1.0 (was 1.8). New: `face_lit_bias` 0.3 (the face SDF threshold leans to lit, so only a strong side/back light shades the face), `low_fighter_ink` (on: fighters keep their ink on LOW, arena hull lines stay off), `vrm_low_full_mesh` (on: LOW wears the full ~19k mesh, off = old 6k LOD).
- PC (Quadro T2000, 1200x540 stills): LOW scene 16.7k -> 45k tris, GPU 1.40 -> 1.63 ms; HIGH unchanged (56k, 2.24 ms). Redmi cost PENDING PHONE (the phone was PIN-locked from 05:28): if LOW avg drops > 5 fps, turn `vrm_low_full_mesh` off first, then `low_fighter_ink`.
- Gates: `vrm_runtime_test` (LOW full mesh, LOW ink, 6k LOD still works with the toggle off), `lighting_test` (LOW fighter ink on/off; arena hull still off). Playbook `ui-pvp-perf.md` LOW line updated (both copies). Evidence: `bench/pc/2026-12-22_anime_v2_before_after.png` (left old, right new).

### FPP orb + hands, broadcast switch for the PvP hook (2026-12-22, base badfb1b)
- FPP charge orb: on the Redmi the full-charge orb hid the lower right of the screen (still taken on badfb1b). `fpp_orb_scale` (0.38 constant -> slider, default 0.18) and `fpp_orb_drop_m` (0.05). New keys, so no migration. Gate: `magic_test.gd` (orb under 22 % of the screen height, measured 14 %).
- FPP hands: they left the screen while running and when hit, because `run_stride` / `hit_recoil` are third-person clips. `fpp_arms_always` (default on) keeps `fist_idle_fpp` playing there. Gate: `magic_test.gd`. Phone look: PENDING PHONE.
- PvP hook `via=broadcast`: `flame_p5_pvp.gd send_via_broadcast` (default false; only `auto_pvp.gd` sets it, and clears it at the end) sends ACCEPT / DENY / SYNC as broadcasts, because this router drops direct packets between two Wi-Fi clients (client isolation; ARP fails both ways with the game closed). A normal match is unchanged (gate in `fight_test.gd`).
- OPEN BUG 2 (not fixed): the link can be one-sided. The host marked the phone as linked although its ACCEPT never arrived, then waited with 0 packets/s and never timed out.

### LAN PvP cross-device test hook (2026-12-22)
- `auto_pvp.gd` (wired in `dev_studio.gd` next to AutoBench): inert unless the launch carries `ssz_pvp role=host|join ip= port= code= pass= seconds= ai=live|bag` after `--` (desktop) or in `user://remote_pvp.args` (phone, read once then deleted). It only drives the existing module: host_custom_room / join_by_ip, pins both fighters 3 m apart, swings on a fixed beat, logs `SSZ_PVP` lines (also `user://remote_pvp.log` / `.json`), counts hits from both sides and damage that did not come from the peer's swings, saves viewport screenshots. Gate: `fight_test.gd` `_check_auto_pvp`.
- Gate [21] flake "host HP is 5 (is 0)": SOLVED, a race in the test, not a double hit. Host and client ran free 0.9 s timers; 20-40 ms of drift put the client's next (KO) swing before the host's "hit 3" check. Reproduced on demand by adding 0.02 / 0.04 s per loop to the host (pulses in = hits taken = real swings every time). `pvp_net_test.gd` now waits for each hit, then 0.5 s more, and checks one swing = one hit; it passes with 0.1 s drift and still fails when a second swing is forced. Netcode untouched.
- OPEN BUG (not fixed, needs a go-ahead): in a real match `flame_p5_pvp.gd` never sets `combat.ai_mode`, so the peer's stand-in keeps running the rival AI and hits the local player. Desktop loopback, 10 s: 483 damage from the AI against 260 from the peer's 4 real swings. The gate never saw it because the test sets STATIC_BAG.

### Block C1 stage 4: HUD, last puff, occluder fade + gate [21] investigation (2026-12-21, base apk-40a2c0d)
- ATK: the three-ring cluster (cyan 32 px, yellow feint ring, red outer) is one ~96 px bone ring (`hud_atk_ring_px`); touch logic keeps its old radii. WEAVE: ink disc, bone rim (crimson while the sequence pad is open), crimson active nodes, no blue.
- Round hit puffs: the stage 2 throttle left 1-2 per hit (count x 0.35). `fx_puff_scale` now defaults to 0 (schema 8 moves profiles still on 0.35); tests that exercise the puff pool set it to 1.
- Occluder fade: ONE arena shader covers every wall and pillar (and one ink-hull shader the outlines), so the dither is in the shader: vertical faces nearer than the player (by 0.6 m) dissolve in an ordered dither inside a smooth circle (`c1_occlude_radius` 0.2 of the screen height, `c1_occlude_max` 0.9) around the player's screen position; the director pushes the position each frame, off in FPP. Compiled in only while `c1_occlude` is 1 (a `discard` is not free on the phone: bench it). Floors and tops are excluded; the ink hull is faded too (it has no normal, so floor hull lines in the circle fade as well). Real-GPU check: tools/auto_playtest.gd PASS, no shader errors.
- Gate [21] "host HP is 5 (is 0)": the first guess here (the proxy's AI striking the host) was WRONG for the gate, which runs a static AI. The proven cause is in the entry above.
- Phase II on the phone: the yellow wash is gone, but the awakening frames show a saturated crimson sky (stage 3 sheet, last two frames). Not a screen wash (the arena stays dark), but tell me if it is still too much.

### Block C1 stage 3: anime timing (2026-12-21, base apk-40a2c0d)
- 13 Why Gemini saw smooth motion: (a) A3 held impacts at `anime_hit_fps` 20, so attacks stepped at 20/s, not 12; (b) the Redmi's saved profile has `anime_step_fps` 24 (a user value, left alone: set it to 12 in Tab 8 or tell me to). Default `anime_hit_fps` is now 12 (schema 7 moves profiles still on 20), smear life 0.04 s (2-3 frames; profiles still on 0.09 move). Hitstop now 4 / 8 / 10 frames (light / heavy / parry, 60 Hz) through `PlayerController.hit_feel(kind, dir)`, wired to melee hits (a KO uses the parry numbers), deflect parries and the super parry. Was 3 / 5 / 4.
- 14 1-bit impact frame: the character shader flips to flat black/white when the flash alpha is > 1.5 (`FxRig.ONEBIT_KIND`); heavy hit 2 frames, parry / KO / finisher 4 (`fx_onebit_*`); parries now flash the rival too. Ink shards on the HUD slash layer (`ScreenSlash`, `fx_hud_shards` 7, only power >= 1.0).
- 15 Directional shake 12 / 24 / 34 px over 5 / 6 / 8 frames along the blow, hard back-and-forth every 2 frames, decaying (`shake_px_*`, `shake_f_*`); the old random trauma shake is no longer fed by these hits.
- 16 Shots `parry_two_shot` (1.85 m, FOV 40, dutch +-6 either way, 13 frames, small sideways shift `beat_parry_side`) and `guard_break_low` (2.0 m, FOV 42, 10 frames, low angle) via moments `parry` / `guard_break` (posture break); return ease 0.165 s, cooldown 1.3 s. The two-shot is a sideways shift of the camera, not a true orbit to the side.
- Gate: `fight_test.gd` `_check_c1_stage3` (50 checks), a4_test defaults, shots count 8, lighting_test slider list.

### Block C1 stage 2: bans + clarity (2026-12-21, base apk-40a2c0d)
- 8 Phase II wash removed: `boss_phase2` now uses `data/grades/phase2_rim.json` (strength 0, vignette 0, gold rim boost 0.85): rim tint on the characters only, no full-screen colour. The flame dome / embers stay as the local aura.
- 9 Flora recoloured to #3C443D / #252B26 (`dash_vfx.gd flora_mat`). Round hit puffs thinned to `fx_puff_scale` 0.35 of their count inside `spawn_cel_smoke`; crater hits add `fx_hit_shards` 5 angular chunks (`burst_chunks`). The screen-space diagonal ink slash already existed. Red debug tether: NOT found in the code (the red lines on the phone are the arena ring rules), so nothing removed.
- 10 Speed lines: a 6-10 frame flash (`fx_speed_flash_s` 0.15, 0.6 s pause before the next, so no strobing) from `fx_speed_line_ms` 14 m/s or a dash; thinner, tapered streaks (`fx_speed_width` 0.5), only the outer 18% (`fx_speed_margin`). The A5 charge lines stay sustained while charging.
- 11 Contact shadow is flat unlit #09090C (it already shrank with height). Floor: low-contrast obsidian #16151C / #211F2A and the bright floor lip lines off, compiled into the arena shader only while `c1_floor` is 1 (the lesson of SK1: a uniform `if` costs GPU on the Redmi).
- 12 HUD: `hud_hide_tune` (default on) hides the [ TUNE ] pill while a rival is within 14 m (an open tuner keeps it). NOT done: the single ~96 px ATK ring and the bone / crimson WEAVE orb (the ring cluster is drawn per touch in `dev_studio.gd`; needs its own look at the draw code).
- Gate: `fight_test.gd` `_check_c1_stage2` (grade, flora, sliders, speed flash then gone, margin, shadow colour, [TUNE] hidden/back), `look_test.gd` `_check_c1_floor` (code compiled in / out). Old speed check now expects the flash.
- Evidence of stage 1 (Redmi, patch 218c4b0) in `bench/M2101K6P/c1/`.

### Block C1 (replaces the first C1) stage 1: camera + jump (2026-12-21, base apk-40a2c0d)
- Source: Gemini frame-by-frame vs studio refs. Report table was given before fixing (items 1-16: exists / partial / missing). `apk-86a2d86` (the v4 clip) is not in this repo or the releases.
- New slider keys (saved profiles keep their old values under the old names, so every number has a new key): `cam_tpp_dist` 3.0 m, `cam_tpp_height` 1.25 m, `cam_tpp_fov` 54, `cam_shoulder_x` +0.45, `cam_pitch_down` 16 / `cam_pitch_up` 12 / `cam_pitch_down_air` 45, lock-on arm `cam_lock_min` 2.5 -> `cam_lock_far` 3.1 (scales with rival distance, `cam_lock_cap` 4.2), air `cam_air_pullout` 1.25 / `cam_air_dist_max` 4.4 (hard 5.0 incl. shots) / `cam_air_fov` 58 / `cam_air_follow` 0.65, `cam_dash_fov` 78, `cam_fpp_fov` 82, FOV kick `cam_kick_fov` 14 over `cam_kick_in_s` 0.1 (6 f) and back over `cam_kick_out_s` 0.167 (10 f), `cam_fov_max` 85 (nothing exceeds it, shots included), FPP body cull at arm <= `cam_fpp_hide_m` 0.45 and back at >= `cam_fpp_show_m` 0.55 (hysteresis), `jump_apex_m` 2.6, `jump_launcher_m` 4.6 (only launchers pass 4 m), `player_gravity` 30, `fast_fall_mult` 1.35. Removed: `cam_frame_*`, `cam_pull_fov`, `cam_pullout`, `jump_apex_x`.
- Gravity is code side (`player_gravity()`): the project setting would change the native fingerprint and need a new APK. Air pivot follows player y x 0.65 + rival (or floor) y x 0.35.
- Measured (headless, GPU-less): fighter fills 51% of the screen height at rest; jump rises 2.70 m; attack spam stops at 3.64 m; FOV 54 / dash 77.9 / FPP 82; arm 3.0 m back after jump + dash + cut-in + FPP.
- Not done in stage 1: item 6 (occluder dither fade: the arena is one batched mesh, a per-prop fade needs its own block), FPP "no wrist bar / no cloak clip on exit" (needs a phone look), void-edge guard (only the -45 pitch limit).
- Gate: `fight_test.gd` `_check_c1_camera` (sliders, defaults, jump / spam / air arm + FOV + pitch, dash, cut-in, FPP cull both ways, then arm / FOV / pitch / fighter size back in range); `f15_test.gd` fighter 42-62% of the screen.

### Block C1 gameplay camera fix (2026-12-21, base apk-40a2c0d)
- Report: `jump_velocity` 13.5 and gravity 9.8 were never changed since 2026-11-04 (`35566ce`; 7.5 -> 12.0 -> 13.5): apex rise 9.41 m, 11.7 m with the air step, no cap. F1.5 (2026-12-13) pulls the camera out above 4 m / faster than 9 m/s (distance x1.55, pivot to full height, FOV to `base_fov` 78): the fighter fell from 40% to 10% of the screen on every jump. Grounded TPP was right (3.74 m, FOV 62, 40%).
- Fix (character_body_3d.gd): `jump_apex_speed` caps the jump apex at `jump_apex_x` fighter heights (default 1.5 x 1.8 m = 2.7 m; measured 2.76 m; the air step gets at least 40% of the apex). Pull-out keeps TPP in 55-65 deg (`cam_pull_fov` 65), lifts the pivot by 30% only, `cam_pullout` 1.55 -> 1.15, lock-on spread capped at 1.0 m (was 2.5). `cam_frame_fov` slider range 55-65.
- Redmi clip after patch 3f2f35b still showed the fighter at ~15% in TPP: attack spam in the air re-launched the fighter on every swing (`player.velocity =` lunge + lift, `trigger_air_hang` raises vy to 1.5, hang gravity x0.15), so it climbed without limit and the pull-out triggered. Fixed: air ceiling at 1.4 apex heights above the last floor (not during wall-run / wall-kick latch), uppercut lift obeys the apex cap (`gesture_combat.gd`), gate drives attack spam.
- Forced reset: `camera_beat_end()` (called from `cancel_shot` and when first person ends) snaps the lens to its resting FOV 0.45 s later. Wall kick, dash FOV kick (100) and uppercut launches are unchanged.
- Gate: `fight_test.gd` `_check_c1_camera` (jump + air step under the cap, cut-in, FPP toggle, then FOV 55-65, distance, no pull/roll, fighter 28-45% of screen height).

### Block SK1 ink sketch experiment (2026-12-21, base apk-40a2c0d)
- Master switch `ink_sketch` (TUNING_BOOLS, default OFF; with it off every sketch uniform is zero and nothing runs). Per-material uniforms only, patch-safe.
- Outline (character_body_3d.gd outline shader, `sketch_ink`): uneven line weight (`sketch_line_noise`) and boil (`sketch_boil_amp`, vertex jitter along the normal) that changes at `sketch_boil_fps` (8 = every 3rd frame @24) and STANDS STILL while `A4Anim.frozen()` (held drawings / impact frame). Driven per character in `_sync_sketch`.
- Arena (`arena_cel.gd`, `sketch_world`): world-space pencil grain (`sketch_grain`) and wobbly 2 m construction lines on floors and walls (`sketch_lines`); muted palette = arena desaturation raised to `sketch_sat` through the A5 `a5_world` uniform. `a5_fx.gd` re-applies the look when the switch or a world slider moves.
- Existing (reused, not rebuilt): arena hatching (`anime_hatch`), fighter hatch on armor/cloth.
- NOT built (honest): hatching on fighter skin / VRM body, the one-accent colour rule for fighters, the smooth idle/intro + hair/ear trail + slow push-in motion note (needs the 12 Hz pose-step exception in `character_body_3d.gd` and a slower `push_in`; left in docs/INK_SKETCH_PLAN.md).
- PERF FINDING (Redmi LOW, switch OFF): the arena sketch block as a uniform `if` cost +4.3 ms GPU (43.3 -> 37.6 fps); moved to compile time (`ArenaCel.SKETCH_GLSL`, `set_sketch`, recompiles once when the switch flips; gate asserts the code is absent while off).
- Gate: `look_test.gd` `_check_ink_sketch` (off = zero uniforms, on = uniforms reach arena + outline, boil frozen during a hold and resumes, off restores, sliders registered).
- Still: `bench/M2101K6P/a5/ink_sketch_off_on.png` (desktop, off left / on right). 20 s clip of the ink sketch not recorded.

### Block A5 stage 3 combat drama (2026-12-21, base apk-40a2c0d)
- Aura flames: third pooled MultiMesh in `a5_fx.gd` (14 hard-edged flame cards, 12 fps redraw, additive, rim-colour tinted) while `VrmFighter.is_charging` (left thumb spell charge), eased in/out; slider `a5_aura`.
- Charge speed lines: `fight_director._advance_speed` also turns the existing speed tunnel on while charging (`a5_charge_lines`); like dash lines it needs quality tier > 0 (so the Redmi LOW never shows it; iQOO does).
- Ground cracks: `ImpactFx.ground_crack` (pooled with the wall cracks, floor-aligned, a few chunks, no sfx) fires from `hit()` on heavy blows within 2.4 m of the floor; skipped for 0.3 s after a wall slam (which draws its own crack); `a5_ground_cracks`.
- Super cut-in: shot `super_cutin` in `data/grades/shots.json` (FOV 35-45 slider `a5_cutin_fov` default 40, dutch `a5_cutin_roll` 9 deg, push-in dist 0.72) and the `ultimate` moment now uses it; held drawing = `A4Anim.freeze(a5_cutin_hold frames @24)` at shot start. Existing test updated: six shots; the cinematic-FOV check now uses the KO beat (ultimate has its own lens slider).
- Impact stars: existing comic layer left as is. Gates: `fight_test.gd` `_check_a5_drama`, `look_test.gd` (three pooled layers, aura hidden when idle).

### Block A5 stage 2 environment (2026-12-21, base apk-40a2c0d)
- `a5_fx.gd` (new, listed in fight_test SHADER_FILES): two pooled MultiMeshes (motes = dust/ash/embers billboard dots with wind sway, 160 max; foreground debris = 28 flat dark chunks with an accent-lit top), positioned in the vertex shader from TIME around a `center` uniform (one uniform set per frame, no per-instance CPU). Counts follow sliders and the quality tier (LOW 0.45 / 0.4 of HIGH). Colours from the look (`rim_color`, `outline_color`).
- `look_sky.gdshader`: `a5_paint` (far ridge silhouette = farthest depth layer, moon ring, ink stars; no TIME). `arena_cel.gd`: `a5_world` per-material uniform (x desaturate, z flat black shadow). Wired in `look_director._apply_a5`. All per-material uniforms: patch-safe, no globals.
- Sliders (VISUALS, prefix `a5_` added to section 2): a5_motes, a5_mote_count, a5_mote_glow, a5_wind, a5_debris, a5_sky_paint, a5_world_desat, a5_flat_shadow. Gate: `look_test.gd` `_check_a5_world` (two pooled layers, counts vs tier, sky + arena uniforms, sliders registered).
- Existing before: light shafts, height fog (look data), far silhouettes (world_story), cel arena ramp. Not built: per-arena accent colour beyond the mote/debris tint; wind on cloth/foliage (cloak spring only).

### Block RB5 APK = Latest release (2026-12-21, base 40a2c0d)
- User sideloaded the wrong APK on both phones (patches show "New APK needed" unless the APK is the patch's base). `publish_apk.sh` now marks the newest `apk-*` as Latest (`gh release edit --prerelease=false --latest`), demotes older apk-* to pre-release (so pruning keeps working) and prints `APK_DIRECT:`; patches stay pre-releases. apk-40a2c0d set to Latest by hand; Redmi reinstalled over adb, label `apk 40a2c0d + patch 7e3291e`. Gate: verify.sh greps for `--latest` + `APK_DIRECT`.

### Block A5 stage 1 faces + character render (2026-12-21, base apk-40a2c0d)
- VRM expressions 8 joy (win grin), 9 scream (charge), 10 surprised (rival baited whiff); `VrmFighter.is_charging`. Face shader: eye highlight pin (`a5_eye_pin`), lash-line width (`a5_lash_w`, eyes only). Cel shader (per-material uniforms `a5_face`, `a5_look`, no globals so patches carry it): flat blush ellipse, under-eye band, forehead fringe shadow (`a5_blush/under_eye/forehead_shadow`), second deeper core shadow (`a5_core_shadow`), accent rim on the shadow side (`a5_rim_shadow`), silhouette outline width x (`a5_sil_width`). All sliders in `combat_data.gd`. Gate [19] (`vrm_runtime_test.gd`) checks the table, state->expression mapping and slider->uniform wiring.
- Step 0 report: aa/ih/ou visemes are not representable (one mouth-open scalar in the face mesh); hair angel ring, spring bones, cloth folds, cloak motion already existed.

### Block RB4 post-patch phone check (2026-12-21, base 40a2c0d)
- New `tools/post_patch_check.sh` (called at the end of `export_patch.sh`), `tools/bench_line.py`, `--record` via scrcpy. Existing before: remote_bench.sh + bench_summary.py only. Gate: verify.sh (syntax, hook present, SSZ_NO_POST, bench_line format on the fixture). Docs: docs/REMOTE_BENCH.md. Also `phone_ready` before the cold start and the bench: adb reachable / awake / unlocked, else ADB_LOST / PHONE_ASLEEP / PHONE_LOCKED and that phone is skipped (no retries). post_patch_check `awake()`/`locked()` capture output before grep (a `grep -q` under pipefail read an awake phone as asleep). Proven 2026-12-21: patch-7e3291e mounted on the Redmi, bench line printed. Redmi is a permanent USB rig: `svc power stayon usb`, `screen_off_timeout 2147483647`.

### Block RB3 OTA release picking (2026-12-21, base 13c3d99)
- Found on the Redmi after `restricted_networking_mode` was set to 0 (it was 1: DNS `releases: 3/0`, the reason no patch ever mounted): the GitHub releases list is NOT in date order (patch-1e6e563 listed before patch-13c3d99), and `Ota.pick_release` took the first release with a manifest, so the phone saw the old base and answered `new_apk`.
- Fix: `pick_release` takes the manifest release with the newest `published_at`. Gate: `ota_test.gd` (unordered list). This runs from the APK's own boot code before any mount, so it needs a new APK (apk after 8fb2316).

### Block RB1 remote-bench args fix (2026-12-21, base 4bfcb40)
- Bug: `remote_bench.sh` writes `user://remote_bench.args` with `echo` (trailing newline); `auto_bench.gd` split on spaces only, so the last word `mode=bench\n` never matched and every run silently became the ~18 min A/B (`mode=ab`). Seen on the Redmi (M2101K6P, USB) as `REMOTE_BENCH_START mode=ab` despite `mode=bench`.
- Fix: `parse_remote` strips every word (drops empties), `_read_remote_request` strips the file text. Gate: `perf_test.gd` (gate [13]-style perf gate) checks `mode=bench\n`, CRLF, and the args file written with a newline (read + deleted). PERF_TEST_PASS.
- Also seen: `remote_bench.sh` checks `pidof` once right after `am start`; on this Redmi the process is not up yet (cold start ~2 s to Godot, ~15 s to the bench), so it dies with "game is no longer running" (not changed, not a code request).
- OTA on the fresh install: `OTA_BOOT mounted=false apk 3bfd4a3 (no patch)`; cause not found (report only, see chat). No OTA state/ota dir on the phone, so no patch was ever staged.
- Redmi LOW bench (apk 3bfd4a3, no patch, manual launch): bench/M2101K6P/2026-12-21_0032.md (46 fps avg, 1% low 15-26, GPU 19 ms).

### Block FX1 face-texture guard (2026-12-20, base 62f7595)
- Report: an iQOO screenshot showed a red/yellow/green/black checker on the hero's face and ears. HEAD 62f7595 has no checker code or texture (`git grep` clean); the pattern equals the debug stripe shader the A5 work used on a desktop stills run (never committed, never exported). Desktop stills at HEAD show a normal face. Cause on the phone: NOT REPRODUCED, UNVERIFIED.
- Built: `VrmFighter.audit_materials` (null sampler, stub under 8 px, one flat colour) + gate check in `vrm_runtime_test.gd` (gate [19]); a face/albedo atlas that fails to load now drops to palette colours instead of a null sampler.
- Hair reads blown-out white: report only (pale hair albedo + rim + angel ring under a strong key; slider `vrm_hair_rim`).
- Launcher icon (NEW_APK_NEEDED, batch with the next APK; OTA patches cannot change it): hero bust, 3/4 view, dark gradient, accent-red rim on the shadow side. `tools/icon_render.gd` (two stills: hero + empty arena) -> `tools/icon_composite.py` -> `icon.png` 1024, `icon_192.png`, `icon_adaptive_fg.png` / `icon_adaptive_bg.png` 432; `export_presets.cfg` launcher_icons keys, `project.godot` config/icon = icon.png. Patch `patch-1e6e563` ships only the texture guard.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item A: movement faults, fitted skeleton, blends, coat, audit
- Varkhen on the TARGET tier only. 239 measured faults over 26 moves, causes in `docs/MOVES.md`. His movement is now a library solved on his own skeleton (`varkhen_moves.gd`, `pose_solver.gd`, `tools/bake_moves.gd`), worn through `target_body.gd` and `target_moves.gd`. The two earlier heavies (kick, hammer) and `target_heavy` are gone: the user picked the scythe.
- Coat: the leg's push stayed in the cloth as speed; a contact now takes it. First person: lens at his eye height, forearms whole, no plates before the lens.
- Combined cast: the hands (and the ball) were behind the back on every converted fighter; corrected for Varkhen on TARGET only, listed for the others.
- Damage, reach, wind-up and recovery times unchanged. Gate [37] new (720 drawings, 273 changes of move).
- Redmi baseline of the installed build (fbb074a): LOW 44 / 49 / 48 fps, MID 28 / 29 / 24, HIGH 20 / 21 / 18, ULTRA 18 / 20 / 15 (Ink Cathedral / Megastructure / Gothic), `bench/M2101K6P/2026-12-26_*`. Not measured: the cost of the new movement.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item B: the drawn face
- `target_face.gdshader` + `target_face.gd`: 20 expressions, 26 events, blinks, eyes on the rival, comic faces for a heavy that hits air and the end of a taunt (switch `target_comic`), EXPRESSION MAKER in tab 6. Hair with painted strands and a fringe (`head_varkhen.py`). Head A and `target_face` removed. Gate [38] new.
- Not measured: its cost on any phone.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item C: his moves
- String is now jab, rising uppercut, hammer from the air; one brush stroke of the fist on contact (`target_smear.gd`); the neck keeps its limit while he looks at the rival. Damage, reach and times unchanged.
- The user's new block "FEEL FIRST" is on top of `docs/BACKLOG.md`; items D to I wait behind it.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "FEEL FIRST", item 5: faster gate
- `verify.sh` 669 s -> 208 s on the laptop (8 cores, 6 at once because of the free memory). No test removed or weakened. Slowest before: arena 104, overlay 68, movement 66, teaching fight 65, LAN PvP 63, two fighters 31, menu 30, online rooms 28, touch 26, two bots 24, contact 18, sound 15 s.
- How: 26 tests side by side, each with a home of its own (`XDG_DATA_HOME`), then the 9 that live by the clock; stall, OTA export and warnings alone. Arena runs in four parts, movement in two halves. `GATE_JOBS=1` = one after the other. The same results are asked for in the old order.
- Found: `perf_test.gd` judged whichever fighter the save of the computer had chosen; it now names the one it is about (hero.glb).

### 2026-12-26 · Claude Code (Opus 5.6) — Block "FEEL FIRST", item 1: dash
- `dash_rules.gd`: a dash is metres in seconds. `dash_preset` (tab 8, and on the TUNE rail in place of DENT DEPTH): A 6 m 0.22 s, B 8 m 0.30 s (default), C 10 m 0.40 s; measured 6.0 / 8.0 / 10.0 m, first speed 36 / 35 / 33 m/s, a tenth of it at the end. Before: 62 m/s x 1.15 for 0.20 s = 14 m, and near a locked rival a jump behind their back.
- It ends 1.5 m in front of a rival (superdash too), the body is never hidden, 0.25 s pause, a press in the pause waits for it, a blow pressed in the dash comes out of its brake instead of being lost. Only the first 0.20 s slip a blow, as before.
- Superdash 14 m in 0.42 s (was 25 m). Near the rival (14 m) run and sprint are at 70 % (11 and 19.6 m/s), farther out as before (16 and 28). Dash FOV 78 -> 62. The speed strokes brake with him.
- Drawings for Varkhen: push-off, flight, a planted brake for each of the four ways. For all fighters: the rule. Linked: always B, with fixed numbers.
- Gate [39] `feel_test.gd` new.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "FEEL FIRST", item 2: blows that touch
- `strike_reach.gd`, `body_touch.gd`, `_touch` in `target_body.gd`, `_react` in `gesture_combat.gd`; table and causes in `docs/MOVES.md`. Every blow of Varkhen lands within 8 cm of the skin (was 7 to 358 cm); from 5 m every blow misses (every one counted before). The rival's blow counts at 1.4 m, not 4.2 m.
- Hit star 2.4 -> 1.4 m and drawn where the fist lands. Sliders `hit_*`. Gate [39] measures both sides.
- `FighterStats` reach is now a share of the step in, no longer metres.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "FEEL FIRST", item 3: camera
- `fight_camera.gd` (switch `cam_fight`, on; off = the old one): solves for the nearest place from which both whole bodies fit, on the floor and in the air; looks across the two when they are close (40 deg), over the shoulder when far; at a wall it takes another side. The stick's "up" is the way to the rival. All fighters, all tiers.
- The recording's fault, reproduced: with the back at the wall the old lens went behind the DRAWN wall (columns and windows stand up to 1 m before the solid one). Old: 36 of 54 stands along the wall with the lens behind it, 18 of 54 without a fighter in the picture for as long as they stood there. New: 0 and 0 in all three arenas.
- Wild fight, 60 s per arena, old -> new: feet or head cut 18.3 / 10.2 / 18.0 % -> 3.6 / 0.5 / 2.0 %; lens in a wall 226 / 37 / 191 pictures -> 0; rival gone at most 0.70 / 0.57 / 0.52 s -> 0.63 / 0.38 / 0.40 s (time behind a ruin that stands between the two is cover and counted apart: no lens beside him sees round it).
- No switch between first and third person by itself: default is third person (saved AUTO becomes it), button and C key go between the two, the choice is saved.
- First person: hands low at the sides except for his own blows; `look_director.gd` put off its own safety net in first person, so after a change of model or tier his shoulders stayed before the lens for good: fixed.
- Shake x 0.45, roll x 0.3, zooms x 0.5 (sliders `cam_*_share`). Victory: winner in the middle, card centred under his feet, the beaten rival falls and stays down (he stood there before).
- Gate [39] holds all of this; `feel_test.gd -- watch both` is the long comparison.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "FEEL FIRST", item 4: performance of TARGET on the laptop (Quadro T2000)
| cause | cost | gain of the fix | risk | done |
|---|---|---|---|---|
| 3D picture drawn at 4590 x 2580 | 12.5 of 22 ms | 22.2 -> 9.5 ms (1440 lines) | a little softer; 1080 lines show steps at edges | yes, `target_lines` 1440, HUD full size |
| first blow that breaks the floor builds its shaders | 179-196 ms once per install | worst picture of a cold start 196 -> 24 ms | none | yes, `made_late` group behind the curtain |
| mirror + light shafts (`target_scene`) | 5.1-5.8 ms | 1.2 ms | none, same picture (error 0.003 %) | yes, view-space march |
| soft light of the film finish (mip chain of the full-size picture) | 1.8-2.2 ms | about 2 ms | another look | no |
| arena batch | 3-4.5 ms | open | another look | no |
| 4x MSAA | 0.8-0.9 ms against 2x | 0.8 ms | edges | no |
| pull of a heavy hit (ten full-size reads a pixel) | 1 % low 42.7 in Ink Cathedral | 45.1 | none seen | yes, eight half-size reads, none in the middle |
- Bench `tools/tier_bench.gd` tier=4, 4590 x 2580, 30 s an arena, before -> after: Ink Cathedral 37.7 / 21.5 -> 59.9 / 45.1 fps (average / 1 % low), graphics chip 22.2 -> 9.1 ms; Megastructure 39.4 / 27.4 -> 60.0 / 49.2, 21.2 -> 8.0 ms; Gothic Eclipse 39.7 / 26.1 -> 60.0 / 52.4, 20.9 -> 8.8 ms. Measured on an invisible screen.
- The 407 / 118 / 108 ms freezes of the user's bench (01:55) do not come back, not even on a cold start. In that minute this agent's own test gate ran on the same laptop (01:53 to 02:08); the pictures show waiting and even slowness in every part, not one cause. The bench has to be repeated on the user's screen.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "FEEL FIRST", item 6: face
- Rage: clenched teeth, corners down, lids slanted, nose and brow lines (`data/expressions.json`). The strands of the fringe grow out of the scalp behind the hairline and come over it (`head_varkhen.py`); before they stood on its edge as cut-off tubes. Comic faces: no shadow of lids and brow, the real eye corners and lashes no longer come through, round eyes from every side (`target_face.gdshader`).
- The block is through; next are items D to I of "MOVE LIKE ANIME" (drafts of D and F on the local branch `blasts_draft` of the work copy).

### 2026-12-26 · Claude Code (Opus 5.6) — linked matches: the other fighter keeps his height
- The stand-in of the other phone built up falling speed for ever, so a jumping opponent was drawn to the floor between two packets (0.60 m off in the test, now under 0.3 m and the check is that strict). His height comes from the packets alone.
- `pvp_net_test.gd` needed a second try in four of five gates: under load the client stood on its next mark when the host looked. It waits now.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item D: blasts
- `ki_charge.gd`, `varkhen_blasts.gd`, `blast` table for Varkhen in `data/fighter_stats.json`, moves KI0..CAST3 on the wire, gate [40] `blast_test.gd`. Table in `docs/MOVES.md`. Other fighters keep the old blasts.
- `reset_duel` clears burning and slowing. The pull of a heavy hit scatters its samples (no ghost copies). `cam_fight_charge`.
- Draft of the wall run (item F) lies outside the repo: `~/.cache/ssz-work/wall_run_draft.gd`, local branch `blasts_draft`.

### 2026-12-26 · Claude Code (Opus 5.6) — night order: smaller cuffs (from item G)
- Three sizes built and compared (`SSZ_CUFF=from,to,near,far` for `build_target.sh`): slim, short, long bracer. Kept: short (`cuff` in `target_variants.py`), hand plate a third as wide. Arms take 2.6 % of the picture at rest in first person, 6.6 % in a guard (was 2.9 and 10.0). Other fighters and tiers unchanged.

### 2026-12-26 · Claude Code (Opus 5.6) — POSE LOOP, five rounds
- Stance, guard, tired, hurts, blows, parry, jump, landing, knockdown and get-up redrawn in `varkhen_moves.gd`; 0 joint limits broken. Table of scores in `docs/MOVES.md`; nothing reached 8 of 10. Tool: `tools/shape_sheet.gd` (black shapes from the game camera).
- `fight_camera.gd` frames head and feet of a lying fighter (`target_moves.gd` `lying`), `fpp_feel` moves the eyes with hits and falls, `target_flinch.gd` kinds 3 to 6 by the part that was struck, the hammer lays the rival down.
- Gate [39] checks all of it.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item F: wall run
- `wall_run.gd` (Varkhen; `wall_run_new`), gate [41] `wall_test.gd`; before/after table and the list of faults in `docs/MOVES.md`.
- `fight_camera.gd`: `_hold` keeps the fighter in the picture, a lost rival is found within 0.34 s; the correction is kept apart from the camera's own movement (fed back into it, it lost the rival for over a second).

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item E: weapon mode
- `weapon_mode.gd`, `varkhen_blades.gd` (13 clips), `weapon` block in `data/fighter_stats.json`, moves DRAW / SHEATH on the wire, touch button `weapon`, key X, gate [42] `weapon_test.gd`. Table and the proposals for the other fighters in `docs/MOVES.md`.
- `target_body.gd`: the arm brings the edge of a blade to the body like it brings a fist.
- Stats file changed, so both phones need this patch before a linked match.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item G: armour
- TARGET shader: plates (COLOR.b) are drawn metal: a dark ground, two hard streaks and slanting glints fixed to the view, dents that bend them, scratches, gashes, worn edges. Sliders `target_metal`, `target_metal_dark`, `target_scratch`, `target_dent`, `target_worn`.
- `tools/roster/mark_metal.gd` (last step of `build_target.sh`) bakes the place in the rest pose and the edges into CUSTOM0, so marks stay on the plate; `tools/roster/metal_wear.py` draws `metal_wear.png` (original, fixed seed). The breastplate counts as metal on TARGET only. The model file is compressed now: 4.8 -> 2.8 MB.
- The coat stays cloth; its hem and front edges carry one continuous worn steel band that bends with it (`build_varkhen.py`, TARGET only). Separate plates looked like beads because every loose part gets an ink line.
- Cost at 4590 x 2580 on the laptop: 0.1 to 0.2 ms, 60 fps in all three arenas. Other fighters and tiers unchanged.

### 2026-12-26 · Claude Code (Opus 5.6) — Block "MOVE LIKE ANIME", item H: living Gothic Eclipse, fighters stand free, two plans
- `target_life.gd` + `target_life.gdshader` (TARGET, Gothic Eclipse): clouds, crows that scatter, lanterns on chains, banners, hooded figures in the arches (they step back from whoever comes near), dust; windows flicker (`skyline.gd`, alpha of the glass). A heavy blow stirs all of it. Six draw calls, no script work a frame beyond a few numbers. Sliders `target_life`, `target_wind`. Film: `tools/life_shots.gd`.
- `target_scene.gdshader` `part`: the arena right behind each fighter is calmer and darker (`target_part_0..2`, most in the brass arena: 31 % less light round the rival). Fighters themselves are exempt.
- Cost on the laptop at 4590 x 2580: +0.6 ms in Gothic Eclipse, +0.2 ms in the others; 60 fps everywhere.
- Plans, nothing built: `docs/WORLD_PLAN.md` (ways between arenas, loading in rings, two moons), `docs/PC_PLAN.md` (Windows, Linux, controller).
- NOT built from item H: the reachable area beyond the wall. It is the "smallest first test" of the world plan.
- Key X answered on release too; repaired.

### 2026-12-26 · Claude Code (Opus 5.6) — item H, last part: a court beyond the wall
- Gothic Eclipse on TARGET: an east gate of iron bars goes up when the fighter is within 20 m; behind it a passage of 16 m and a round court of 24 m radius with an arcade of its own. The rival comes after him through smoke; the duel's middle, the rival's leash, the clamp and the ring of the camera know both places (`arena_court.gd`, `target_gate.gd`, `keep_inside_arena`, `duel_middle`). Switch `world_court`.
- Shut in linked matches and on every other tier; whoever is behind it then stands in the arena again. Gate [39] walks through it.
- East, not south: in the south stands a travel gate. The towers of the horizon leave the sector free, the one block of the old wall in the opening is not built while the gate exists.
- No measurable cost (Gothic Eclipse 9.6 ms, 60 fps).

### 2026-12-26 · Claude Code (Opus 5.6) — the five-fight run (was parked)
- FIVE FIGHTS in the main menu: fighter, level, five different rivals in a row through the three arenas; health carries over, one of three bonuses after every win (seven kinds), a result card with a rank, the best run per level is kept (`five_run.gd`, pages in `main_menu.gd`). What is lent for a run never reaches the save.
- The parked test failed only because it read the menu's buttons before the page was laid out. Gate [43] `run_test.gd`.
- Balance by bots that hardly parry, 20 runs a level (`tools/bot_runs.sh`): finished Easy 60 %, Normal 25 %, Hard 10 % (before: 65 / 0 / 0); fights won 3.8 / 2.3 / 1.1 of 5; 90 s on average for Normal. A person has not played it yet.

### 2026-12-26 · Claude Code (Opus 5.6) — PC plan, end of the night order
- `docs/PC_PLAN.md`: what works on a PC today, what is missing (export presets and templates, controller, rebinding, window), order of work, three questions for the user. Plan only.
- Rule from the user: clips sent to them are small (5 MB at most).

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER, item 1: framing, dash A
- He filled 43 to 45 % of the height at every distance: the least distance of the lens (3.5 m) held it back, not the rival. Now 2.7 m: 55 to 56 % head to sole at 1.4 to 3.2 m from the rival (about 64 % with the blades on his back), both whole in the picture (gate [39]; [C1] of fight_test asks for 55 to 65 %).
- On a wall he stays in the middle 60 % of the width (`cam_wall_mid`, gate [41]: 0 pictures outside in three arenas).
- The clip that ended on the ceiling was the court clip: the last second came from the film tool's own overview camera, 52 m up. Removed. Play cannot get there; gate [39] now also asks that he is in every picture through gate, passage and court.
- Dash preset A (6 m, 0.22 s) is the default, also in linked matches; B and C stay in tab 8 and the TUNE rail. Profile schema 18 moves saved old defaults over.

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER, item 2: he can be read from behind
- Why black merged into black: the rim of the TARGET light gives dark cloth only 6 % of its strength, and `target_part` darkened the floor round him too.
- `target_scene.gdshader`: a thin line of light on every outline of a fighter, taken from the depth (`target_edge`, `target_edge_px` 2.8 at 1080 lines), in the colour of each arena; a lighter floor round each fighter, more behind him than before him (`target_pool`); the floor is no longer darkened.
- The user's test is a tool: `tools/readable_still.gd` + `.py` (six moves, three arenas, 120 px, blurred, grey). Floor against dark cloth: -0.05 before, +0.17 now (0..1); readable outline 89 -> 91 %. No cost that can be told from noise.

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER, item 3: pose loop 2
- `varkhen_moves.gd`: heavy hurt, run, jump, fall, landing; `varkhen_blades.gd`: stance, idle, run; first-person rest of the blades in `bake_moves.gd`. 0 joint limits broken. Scores in `docs/MOVES.md`.
- The crouch of the jump is drawn while he already rises, so the button answers as fast as before.

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER, item 4: the moons (plan only)
- The sky holds four discs in every arena and tier: Shukla (white) and Krishna (black) from `ensure_twin_moons`, the arena's light drawn as a disc with a ring, and a small painted moon opposite it (`a5_paint`). `docs/WORLD_PLAN.md` now has exactly two moons, normal until halfway, then one red and one in eclipse, by the player's kind mistake; the climb to the moon is the second half. Regions joined by paths. Nothing in the game changed.

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER, item 5: result of the five fights, TARGET in the menus
- The picture with 0 damage, 0 parries and score 0 was test data, set by hand for the screenshot. Damage and parries are counted (24 bot runs: 980 to 5332 damage, 2 to 24 parries).
- But the score was broken: the formula of the three-fight boss rush gave most finished runs 0 points and rank C, and a run lost in the first fight up to 741. `five_run.gd` has a grade of its own now (S 1250, A 1050, B 880; Normal x1.15, Hard x1.3). Gate [43] checks the sums, that every finished run beats every lost one, and that a clean one is an S.
- With TARGET on every menu page showed the TARGET Varkhen already; new is his portrait in the fighter grid (`ui/roster/varkhen_target.png`, made in the game by `tools/roster/target_card.gd` + `cut_target_card.py`).

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER, item 6: new base APK
- apk-f4073d6 (149 MB) published; `tools/apk_update_rehearsal.sh` PASS against apk-bdaa38d with patch db35126: same key, the old patch is dropped, sliders, fighter, volume, vibration and a story flag stay. The first try wrote no APK: my private Godot settings had no Java path and another debug key; both now point at the usual ones.

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER, item 7: PC steps 1 and 2
- `keys.gd`: 18 actions by name, read through the InputMap everywhere (no script asks for a key by itself, gate [44] looks); SETTINGS > KEYS (`main_menu.gd` Page.KEYS) changes them, a taken key is exchanged, Esc, F1, F11, H and T cannot be taken; saved as `key_binds` in the profile. The teaching fight names the player's own keys.
- `dev_studio._note_hand`: a key of the game or a mouse click takes the touch buttons and MENU off the picture, a finger brings them back; phones see no KEYS and no FULL SCREEN row.
- Full screen: `pc_fullscreen`, F11, SETTINGS > FULL SCREEN; an exported build starts with it, a run from the project folder stays a window. Checked in the exported file: 1920 x 1080 with it on, 1152 x 648 with it off.
- `tools/export_linux.sh`, preset "Linux PC" (the Android fingerprint is unchanged, so patches still fit the APK). Nothing published. Only this laptop has run it, and nobody has played with changed keys yet.

### 2026-12-26 · Claude Code (Opus 5.6) — DAY ORDER closed: phone check of the new APK
- Redmi: apk-f4073d6 installed over the old one (`install -r`), the save byte for byte the same, old patches dropped, main menu up, no script error; then patch-cde0912 (0.7 MB instead of 26) fetched and running. Not measured: frame rate, TARGET, a fight. The iQOO was not connected.

### 2026-12-26 · Claude Code (Opus 5.6) — EVENING ORDER, item 1: exactly two moons
- `look_sky.gdshader`: the arena light's disc and ring and the small painted moon opposite it are gone, on every tier; what is left of the light in the sky is a wide faint glow. The light itself, its direction and the shadows did not change. `look_test.gd` fails if the sky draws a disc again or if there are not exactly two moons.
- `docs/IPAD.md`: Apple's login refuses iLoader (-29004) and Impactor (503); no iPad files until the user asks.

### 2026-12-26 · Claude Code (Opus 5.6) — EVENING ORDER, item 2: pose loop 3
- `varkhen_moves.gd`, `varkhen_blades.gd`: guard, guard_hit, guard_hit_b, parry, idle_b, taunt, idle_tired redrawn or new (75 clips, 0 limits broken). `target_moves.gd` `blocked()` is called now (`character_body_3d.guard_struck`, from `gesture_combat.gd` for the rival's blow and for a linked one): 0.7 m of slide, slider `guard_push`.
- A parry's freeze shows drawing 1; `target_flinch.gd` kind OPEN throws the rival's arm open; sliders `target_restless_s`, `target_taunt_s`.
- Found on the way: a fighter copied with `duplicate()` ran an unprepared `TargetFace` (122 script errors in the playtest with TARGET on in the profile); it stays calm now. A blade on his back covered the left of the picture in first person during the riposte; it only throws a shadow there now.

### 2026-12-26 · Claude Code (Opus 5.6) — EVENING ORDER, item 3: his face in the fight, his hair
- What was there: 20 expressions tied to 26 events, eyes and head that follow the rival. New: event "low" (little health, still fighting) = rage, exhausted only while he stands; "light_b" = a short shout for the second and third light blow and the riposte; the shout of the heavy is wider; the rival striking a nearly beaten Varkhen no longer shows fear but rage.
- Hair: a crown of 13 big spikes with gaps, five broad locks over the brow (were nine strings), bold ink wedges instead of fine lines (`tools/roster/head_varkhen.py`, `build_target.sh b`; same bones, 72 067 triangles). New portrait for the fighter grid.
- `tools/face_fight.gd` rides a lens before his head during real moves (front, 3/4, side); nothing posed.

### 2026-12-27 · Claude Code (Opus 5.6) — EVENING ORDER, item 4: a heavy hit as a drawing
- What was there: a 12-picture freeze, camera push, blur, slabs that stay, both fighters flipped to black and white. New: `target_impact.gd` + "impact" in `target_scene.gdshader` (figures cut out by depth): one picture on the arena's colour, one on white paper, 0.05 s each, never twice within 0.45 s; then ink lines, dust over the floor, a stain that stays until the round ends. Also for a heavy blow he takes.
- Third light blow, launcher, riposte: lines and dust by their size, fewer and smaller stones. Jabs: hit star x0.6. Stones between the lens and the fighters stay low; before they hid both.
- `reduce_flash` (SETTINGS > FLASHES, FULL / REDUCED; also tab 8): no full-screen picture, no black-and-white flip, white flashes at 45 %, half the lines. Off by default; with it off the other tiers look as before.
- Freeze, damage, reach, input: unchanged.

### 2026-12-27 · Claude Code (Opus 5.6) — EVENING ORDER, item 5: one fight as a scene, five fixes
- `tools/anime_fight.gd` (13 s, own inputs, own camera; the rival is told when to strike). The list of the five weakest moments and their fixes: `docs/MOVES.md`, last section.
- `player.ko_holds()` keeps card, bars and winner's pose back for `target_ko_s`; `target_look._on_heavy` throws the rival (`target_throw` 24 m/s, solo only); `target_flinch.gd` kind RISE + `gesture_combat._tick_drop`; `a5_fx.gd` uniform `flake`; `studio.mana_shown`; `fight_camera.gd` marks full side views down when the rival is farther than 4 m (every tier).
- Balance: thrown back 4 m he needs a moment longer to answer a heavy; the five-fight run was not measured again. TARGET only.

### 2026-12-27 · Claude Code (Opus 5.6) — EVENING ORDER closed: builds and speed
- patch-5bc6267 (19.5 MB, base apk-f4073d6) published, rehearsal passed; Linux build from the same commit starts (first page seen). No phone was connected.
- Laptop, 2400x1080, 15 s an arena: TARGET 60 / 60 / 60 fps, 1 % low 51 / 50 / 54, GPU 4.4 to 4.9 ms; ULTRA 60, 1 % low 52 to 54.
- `project.godot` in the main folder is the editor's re-saved copy (same values); left as it is.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER, item 0: the laptop after its system update
- Godot is the same official 4.7.1 build (a13da4feb), NVIDIA driver 620.85.02 works (Vulkan, Quadro T2000), the game starts, the playtest passes, the full gate passes on 149d2c8 under kernel 7.4.0.
- TARGET at 2400x1080, 15 s an arena: 60 / 60 / 60 fps, 1 % low 52 / 51 / 51, GPU 4.4 to 4.9 ms: yesterday 51 / 50 / 54 and 4.4 to 4.9. The very first run after the update had 1 % lows of 38 to 45: most likely the new driver's empty shader cache, a second and third run were back to normal.
- /tmp is a RAM disk: the tools' stills now go to `~/.cache/ssz-work/stills`, and the tools that make a throwaway user folder remove it again (bot fights and runs, tier bench, rehearsal, Linux export, pair view). `TMPDIR` decides where those folders lie.
- The main folder's `project.godot` is still the editor's copy: it dropped `physics_ticks_per_second=60` (the engine's default, same behaviour), so `verify.sh` fails there in [34]. Left alone, it is the user's; the gate clone has the committed file.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER, item 1: hair in ten flat wedges
- Existed: `head_varkhen.py` with 13 lens-shaped prongs, a comb of flat under-layers, five fringe locks and a tail; painted strands; tips on bones (`target_cloth.gd`).
- Now ten flat wedges and no more: seven on the crown, two over the brow, one tail (`CROWN`). Each keeps its whole width until it leaves the skull and then runs straight to one point; all swept up, back and over to his left; the three in front are turned about their own line, so they are broad from the side too. The picture on them: one dark plane, one light plane, one hard highlight, no strands.
- Under them a closed cap made from the head's own scalp. The build asks from 600 sides, above included, whether the scalp can be seen and stops if it can (0 of 600).
- The tips hang on four chains (HairTopL/C/R/B): 3.6 cm in a dash and under a blow, still again within the 80 pictures (gate [36], `_hair`).
- Portrait: `target_card.gd` takes him in one held drawing and cuts him out with a mask of him alone (the old way compared brightness and ate dark hair). The old portrait's back blade is left out: cut off by the frame it read as a horn.
- `tools/bust_shots.gd`: head and shoulders from five angles, plain and as a black shape, in any drawing.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER 2: shoulder plates low and tilted out, the face is free from both sides
- Existing: plates from Block M / evening order G (`tools/roster/build_varkhen.py`), four big rings per shoulder standing at the height of his mouth. Measured (`tools/face_free.gd`): from the side the mouth was covered in 150 of 150 pictures standing, eye and mouth in 70 of 70 in the guard.
- Now (TARGET only): the plates start under the collar bone line, lie along the upper arm, are turned 24 degrees outward and carry spikes that point back and out. The lower tiers keep the old ones.
- The guard is drawn with the forearms wide of the face; the third light blow is an axe kick out of the air instead of two fists over a sunken head (contact drawing, length, damage and reach unchanged; first person keeps its two fists); jab and uppercut stretched.
- Measured now, both sides: standing 0, guard 0, light combo eye 0 and mouth 8 of 90 pictures (the striking arm passes it). New test in `moves_test.gd` ([37]). New portrait.
- Gate: full `verify.sh` before the commit.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER 3: pose loop 4
- Existing: pose loops 1 to 3 (`varkhen_moves.gd`, baked by `tools/bake_moves.gd`), two light hurts that alternated, `down` with a bounce of 10 cm, no start of a run, first person derived from the third-person drawings.
- Light combo: jab, uppercut and axe kick are three shapes. Light hurt: left, right, body, chosen by where the rival's fist is (`own_moves.light_at`); his normal blows show it now, before every blow showed the heavy one because the push is always 14 m/s (push unchanged).
- Run: `run_in`, longer stride, a skid with dust. Knock-down: whip, bounce, second thud, slide, stillness. First person: own drawings for jab, cross, uppercut, third blow and heavy.
- Reach, damage, contact drawing and push unchanged (reach pinned per clip, `feel_test` and `contact_test` green). Own scores 7 to 8 for all five; table in `docs/MOVES.md`.
- 154 clips, 2960 drawings, no limit broken; new checks in `moves_test.gd` ([37]) for the three hurts.
- Gate: full `verify.sh` before the commit.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER 4: a drawn column never hides a fighter
- Existing: the lens stays inside the solid wall and leaves a side that is blocked by something solid (`fight_camera.gd`); walls and pillars of the arena dissolve round the player (`c1_occlude`, `arena_cel.gd`). Neither knew the drawn wall of the TARGET tier (`skyline.gd`), whose columns stand up to a metre before the solid one and have no body.
- Now the drawn wall dissolves in a dither where it stands between the lens and one of the two fighters, in the shape of a body (`target_uncover`, 0 = never). TARGET only: the other tiers keep their shader word for word.
- Measured by `target_test.gd` ([33]): 432 looks per arena, on the way to the wall and at it; the drawn wall covers a fighter in 9, 0 and 3 of them, dissolved in all of these. Looked at by eye with and without.
- Gate: full `verify.sh` before the commit.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER 5: the balance with the throw
- Existing: `tools/bot_runs.sh` (60 / 25 / 10 % on 2026-12-26). It played on LOW, where the throw does not exist, and about twice as fast as life, while the game reads mashing on the real clock: the bots looked like mashers.
- Now: a tier (4 = TARGET) and sliders for the bots, real speed (FAST=1 = as before), throws counted. 40 runs a level, finished Easy / Normal / Hard: LOW 98 / 75 / 15 · TARGET without the throw 98 / 65 / 20 · with it 80 / 50 / 5 · with it and the new recovery 88 / 60 / 15. The old numbers and these cannot be compared.
- Why the throw cost the player: his next taps met air, the rival "read" the mashing while he still flew, and stepped behind him or struck (122 of 151 blows that followed a throw).
- Recovery (`target_look.gd` `_rest`, `gesture_combat.gd` clock `thrown_s`): thrown, he reads nobody, does not step aside, lies 0.4 s longer (`target_throw_rest`, 0 = as before). TARGET and alone against the machine only. Damage, reach, input and the 4 m are the same.
- `target_test.gd` ([33]): thrown he strikes nobody, reads no mashing; a training dummy never stays thrown.
- Gate: full `verify.sh` before the commit.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER 4b: a torn edge instead of dots
- Seen in the filmed fight: the finish drew a light line round every dot of the dither, a bright crescent beside him. The hole has one hard, torn edge now, like cut paper (`skyline.gd`).
- Speed, 2400x1080 on the PC, same hour: TARGET 60 fps, 1 % low 37 to 42, GPU 4.2 to 4.9 ms; this morning's commit d835fae measured again: 60, 38 to 43, 4.4 to 4.9 ms. No cost found; the laptop itself was slower than in the morning (1 % low 51 to 52).
- Gate: full `verify.sh` before the commit.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER 6: builds
- patch-9c893ae (19.3 MB, base apk-f4073d6, rehearsed) and the Linux build from the same commit; both start.
- No phone answered over USB or Wi-Fi: the fight on LOW and the TARGET measurement on the Redmi are open (PENDING PHONE).
- Gate: full `verify.sh` before the commit.

### 2026-12-27 · Claude Code (Opus 5.6) — FINISHING ORDER 6b: the Redmi
- Corrects the entry before: the Redmi answered over USB a little later and took patch-9c893ae by the game's own update.
- LOW, 40 s an arena against the live rival: 50.6 / 49.4 / 60.2 fps, 1 % low 25.2 / 26.1 / 30.7, worst frame 46 ms. TARGET, measurement only: 5.1 / 5.5 / 6.7 fps, worst frame 231 ms.
- It was the benchmark, where nobody dies, not a round to the knock-out. The iQOO was not connected.
- Gate: full `verify.sh` before the commit.
### 2026-12-30 · Claude Code (Opus 5.6) — hand signs, first version to try
- New mode behind `hand_signs` (solo only, SETTINGS > HAND SIGNS): button SIGNS / Left CTRL, both thumbs flick together, he stands still. INK BURST, INK FANG, BLACK EDGE (own blows x 1.35), TOLLKEEPER (summon). A proposal, not a decision. All of it in `docs/HAND_SIGNS.md`.
- Touches in old files: one early line in `gesture_combat.gd` `_input` and `_unhandled_input`, tick and reset, a factor in `apply_damage`; `character_body_3d.gd` no steering and no camera while he signs; new button in `touch_layout.gd`, new key in `keys.gd`.
- Gate: new [48] `signs_test.gd`.
