# Look experiment "ink sketch" (plan, no code yet)

Status 2026-12-21: SK1 built (outline boil/weight, arena grain + lines, muted palette, switch off by default); fighter skin hatching, fighter accent colour and the smooth-idle motion note remain. Earlier: report + plan only. Off by default, no post-processing, all in materials, every value a slider in an existing Dev Studio tab,
pooled objects, no new CanvasLayer, no 9th tab. Target iQOO HIGH. Ships as patches on the CURRENT base **apk-40a2c0d**
(apk-8fb2316 cannot pick the right patch: its `Ota.pick_release` takes the first listed release; fixed in 40a2c0d).
Patch-safety rule: new shader parameters are plain material uniforms set from GDScript (a patch cannot add `global uniform`s: they live in project.godot, read at start).

## Does it exist? (searched 2026-12-21)
| Item | Status | Where |
|---|---|---|
| 1a Uneven line weight | partial | outline width by distance/min/max (`npr_outline_*`, `outline_dist_scale`), FPP taper; no per-vertex/noise weight variation |
| 1b Line boil (jitter every 2-3 frames) | partial | `punch_boil` (smear boil on punches only), `anime_step_fps` 12 Hz pose stepping, A4 holds + `A4Anim.freeze`; no outline jitter |
| 2 Shadow hatching, fighters | exists | `anime_hatch` global, `hatch_width`, diagonal ink hatch in the shadow band of armor/cloth/masked head (`character_body_3d.gd`); not on skin / VRM face |
| 2 Shadow hatching, arena | exists | `arena_cel.gd` hatch on the half-lit band + cast shadow; `hatch_density` / `hatch_angle` per look, A/B off switch |
| 3 Pencil/paper grain on walls + floor | missing | only screen film grain in `grade.gdshaderinc` (grade_grain, a screen effect, not a surface texture) |
| 3 Sketch lines on walls/floor | missing | arena panel seams are geometry, no drawn construction lines |
| 3 Muted palette | partial | looks + grades (`mono_grey`, `violet_night`), per-look palettes; no single "sketch" preset |
| 4 Flat desaturated colours, one accent | partial | grades have saturation; one accent per arena was an A5 item (not built) |
| Clip / stills tooling | exists | `tools/anime_stills.gd`, scrcpy `--record` in `post_patch_check.sh` |

## Plan (stops, each its own commit + patch, verify.sh + GPU playtest green)
1. **Outline**: noise-weighted width (object-space noise on the hull offset) + boil: hull vertices offset by a noise that changes every N frames (slider `sketch_boil_hold` 2-3 frames, `sketch_boil_amp`), clocked from the same 24 fps tick as A4 holds so line and pose change together on attacks; frozen during `A4Anim.frozen()`.
2. **Hatching**: reuse `anime_hatch`; add hatch to fighter skin + VRM body in the shadow band, density/angle/width sliders, second cross-hatch layer in the deepest shadow.
3. **Arena**: paper grain + pencil sketch lines in `arena_cel.gd`'s material via per-material uniforms (world-space triplanar noise for grain, thin screen-aligned construction lines on walls/floor), muted palette preset.
4. **Colour**: `sketch_sat` (saturation), `sketch_accent` colour kept only for the accent (rim/HUD/key props), flat black shadows.
5. A master `ink_sketch` bool (off by default) + sliders in the Look tab; gate: material parameters present, default off = unchanged output, sketch on stays inside the draw-call budget; before/after stills (face, full body, arena wide), 10 s clip.

## Motion note (user, 2026-12-21)
Idle, intro and camera moves are SMOOTH (not stepped): hair and ear trailing motion (spring bones on, secondary motion), and a slow camera push-in. Attacks stay on the A4 stepped holds.
- Idle/intro/camera: skip the 12 Hz pose quantisation (`anime_step_fps` path in `character_body_3d.gd`) while state is idle / intro, via slider `sketch_smooth_idle` (default on when `ink_sketch` is on). The outline boil still ticks at its own rate so the line stays alive on the smooth pose.
- Hair/ear trail: existing VRM spring bones (hair / cloak); add a slider for stiffness + a small ear chain only if the model has ear bones (otherwise hair only). No PhysicalBone3D.
- Camera: the existing `push_in` shot in `data/grades/shots.json` slowed down for idle/intro (slider for push-in distance and time), not for attack camera moves.
- Attacks: A4 holds (`a4_hold_<clip>`), key poses, smear and impact frame unchanged.

## A5 leftovers (not built, recorded 2026-12-21; plan only, no code)
Each is per-material uniforms (patch-safe) with a slider in an existing tab and a gate check, like the rest of A5. The A2 pass must price each on the Redmi LOW before it ships.
1. **aa / ih / ou mouth shapes.** The face has one mouth-open value, so only open/closed mouths show. Needs a viseme set in the face shader (or morph targets in the VRM) and `expression_for` mappings. Cost: one more uniform vec4 on the face material.
2. **Per-arena accent colour.** A5 tints motes and debris only. Add one accent per arena look (`data/grades/looks.json`) and feed it to rim, aura, crack glow, sky ring and props, so each arena has exactly one saturated colour.
3. **Foliage / cloth wind.** `a5_wind` only sways motes. Add vertex sway in the arena shader (per-material uniform, TIME based, stepped to 12 Hz on attacks) for foliage cards and hanging cloth props.
4. **Cel props on the fighter ramp.** Arena props (pillars, crates, banners) use the arena cel shader, not the fighter tone ramp. Move them onto the same 2-band ramp + rim so props and fighters share one light.
