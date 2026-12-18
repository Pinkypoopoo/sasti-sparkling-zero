# Q1 wave 3 plan (PLAN ONLY, nothing built; wait for the user's OK)

State 2026-12-18, base `ca97eb6`. Each item says what exists first. Cost target: no new draw call on LOW, no post-processing, no new CanvasLayer.

## 1. Beat grades: report quad vs uniforms
- **Exists:** grades are already global shader uniforms (`grade.gdshaderinc`, `GRADE_VIEW()` in every cel shader; `fight_director.gd` pushes `grade_*`
  via `RenderingServer.global_shader_parameter_set`, header says "no extra pass, quad or CanvasLayer"). 8 grade JSONs in `data/grades/`, moments in `moments.json`.
- **So the "quad" half of the question is answered: there is no quad, and none should be added.** Remaining work is only the A/B number.
- **Plan:** (a) add a Tab 8 A/B row `fx_beat_grades` is already a bool, so use the existing remote A/B bench (`docs/REMOTE_BENCH.md`) with a scripted KO moment on the iQOO and Redmi; (b) log GPU ms with grades off / on / mid-blend in `docs/A1_COST_LOG.md`.
- Acceptance: <= 0.15 ms difference on HIGH, no change in draw calls. Cost: 0 code, 1 bench run.

## 2. Shader-uniform rim/sky tint + 2-frame ink impact frame
- **Exists:** `grade_rim` + `grade_rim_boost` globals (rim tint per grade); `npr_*` rim globals from `light_rig.gd`; no sky tint uniform (fighters are unshaded, sky never reaches them).
  Impact flash: `gesture_combat.gd impact_flash_timer` (0.055 s, 1.5 s cooldown, only on clash) read by the HUD redraw gate in `dev_studio.gd`; `punch_fx.gd` has a pooled starburst quad.
- **Plan:** (a) one new global `npr_sky_tint` (vec4, rgb + strength) added to the rim term only (`rim = mix(rim, sky_tint, strength)` weighted by n.y), set from the arena look; 1 ALU. (b) "ink impact frame" = for 2 render frames on heavy hits, `npr_impact` global (x 0..1) makes the cel shader output
  hard black/white by the existing terminator (lit = paper, shade = ink) and the arena shaders do the same through `GRADE_VIEW`. No quad, no CanvasLayer, driven by the same timer type as `impact_flash_timer`, cooldown 1.5 s, off on LOW.
- Risks: photosensitivity (two full-screen flips): gate behind a Tab 8 bool default ON with a `reduce_flashes` ceiling of 2 flips per 1.5 s; check against `fx_max_screen`.
- Cost: +1 uniform read per fragment; tests: lighting_test global list, fight_test cooldown.

## 3. VFX ban list
- **Exists (greps):** cel-smoke puffs (`dash_vfx.gd`, pool 14, `cel_smoke_*` sliders, used by dash/punch/meteor); six-point starburst in `punch_fx.gd` (the "7-point hit star" candidate); blood pools/decals `impact_fx.gd`; no "neon mint tuft" or "matte-black floor disc" or red parry arrow strings found by name (they may be generated shapes in `dash_vfx.gd`/`arena_paint.gd`: needs the footage timestamps to identify them).
- **Plan:** step 1 identify each ban item from the user's iQOO timestamps (do not guess); step 2 per item a Tab 8 bool `fx_ban_<name>` default ON (= suppressed), so nothing is deleted and the user can A/B; step 3 replacements: smoke puffs -> shorter 2-tone puffs only on dash start (cap 6), starburst -> 4-point or shape-matched slash, floor discs -> hatched ground sigil already in `arena_paint.gd`, parry arrow -> existing `impact_slash`.
- Test: `look_test` asserts every ban bool exists and a suppressed effect spawns 0 pool entries.

## 4. FPP cast-pose set (gather / hold / release)
- **Exists:** `set_dual_cast_pose` (charge ratio, thumb spread, aim tilt), clips `dual_cast_charge` / `dual_cast_release`, `cast_ik` TwoBoneIK3D, FPP lift/push constants (`FPP_CAST_LIFT 0.2`, `FPP_CAST_PUSH 0.14`), hold timer `dual_cast_hold_ms`.
- **Gap:** one pose for all three phases in first person (the chase-camera pose, raised and pushed).
- **Plan:** three FPP targets keyed off `_cast_charge`: gather (hands pulled to the chest, palms in, charge 0..0.4), hold (hands apart at lens height, 0.4..1), release (snap forward + 80 ms recoil, uses the existing `_cast_blend` drop). Only constants + `_update_cast_targets()` change; reuse the A3 pendulum retimer for the release clip. VRM hands use the same IK, so one set covers both.
- Cost: CPU only. Tests: vrm_runtime_test hand positions per phase inside the frame; phone feel PENDING PHONE.

## 5. Pillar occlusion dither
- **Exists:** `dash_vfx.gd update_vfx` "Camera-to-Player Wall Occlusion Dithering" is actually a SCALE squash (`upper.scale.y` lerps to 0.22 when a pillar blocks the camera), not a dither; the pop is visible as geometry shrinking.
- **Plan:** replace the squash with a screen-door dither on the pillar's cel material: instance uniform `occlude` (0..1, lerped as now) discards fragments by a 4x4 Bayer threshold on FRAGCOORD, so the pillar fades out without changing its silhouette; hull outline gets the same discard. Pillars keep collision. Pooled materials already shared: one extra instance uniform (index 14, under the cap of 16).
- Cost: 1 compare + 1 discard on pillar fragments only. Test: arena_test asserts pillar scale unchanged while occluding.

## Order and cost
1 (bench only) -> 5 -> 4 -> 2 -> 3 (needs footage). Each ends with verify.sh + playtest + phone checklist rows; items 2 and 5 are the only ones touching shaders.
