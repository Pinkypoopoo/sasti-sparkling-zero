# VISION GAP: from "anime-ish 3D" to a studio anime fight on Android

Written 2026-12-22 (overnight run, base a99749a). Goal from the user: the game should look and move like a studio
anime fight (dark seinen, MAPPA-level), on Android, with the Redmi (LOW) as the floor and the iQOO (HIGH) as the target.
Research only: no gameplay code came with this file. Numbers are from the repo and tonight's runs unless marked ESTIMATE.

## 1. Honest audit: what we do wrong

**Process**
1. **The look is spread over too many layers.** `combat_data.gd` has 324 sliders and 72 toggles. The look alone spans A1, A3, A5 (22 `a5_*`), the
   "reference look" (8 `ref_*`), SK1 ink sketch (6), C1, 30 `fx_*` and 14 `vrm_*`. Each block tuned its own layer against its own stills, and nobody owns
   the sum. Proof from tonight: the A3 "reference look" defaults (`ref_saturation` 0.35, `ref_shadow_flat` 0.8, `ref_fold_strength` 0.8) quietly turned the
   VRM fighter grey, put a black stripe down her face and cut her cloth into wedges and 1/16-size blocks. The user read that as "blocky characters".
   Fixed in 99063c5; evidence `bench/pc/2026-12-22_anime_v2_before_after.png`.
2. **Judging on the PC, shipping on the phone.** Stills come from the laptop at 2400x1080. The Redmi renders at scale 0.65 on LOW, which until tonight
   also meant a 6k-triangle LOD and no fighter ink. The phone image was a different, worse picture that nobody looked at side by side.
   The iQOO is not on adb, so the HIGH target is never captured.
3. **No target frame.** No single still says "the slice is done when it looks like this". Without one, every block adds effects instead of removing differences.
4. **Effects before fundamentals.** Speed lines, motes, cut-ins, 1-bit impact frames, sky paint and auras all exist. The character, its poses and the arena
   (the 90 % of every frame) are still a stock model, retargeted clips and grey boxes.

**Tech**
5. **Stock character.** The only anime model is `AvatarSample_D_Darkness` (CC0 VRoid sample, test-only per `models/vrm/CREDITS.md`). The player and every rival resolve to
   the same model (`VrmFighter.override_path` returns the first VRM).
6. **Retargeted, not authored, motion.** Clips are baked for the procedural hero (`hero.glb` / `demo_fighter.glb`: idle, run_stride, dash_lunge, slash_*,
   jab_l, cross_r, hook_heavy, uppercut_launch, ...) and retargeted onto the VRM (gate [19]: <= 12 degree error). A4 already holds them on 2s/3s, but
   no pose was drawn for this body. Anime reads from key poses, and ours are borrowed from a block figure.
7. **Greybox arenas.** Three regions (`data/baked/arena_0..2.res`) are boxes, pillars and slabs under a cel shader with hatching. Nothing is painted:
   no designed silhouettes, no hand-drawn texture, no colour script.
8. **Performance floor not met.** Redmi LOW (badfb1b): 45.1 fps avg, 1% low 21.7, GPU 19.68 ms. Acceptance is 55 / 40. Every look layer is paid for on
   a phone that is already GPU-bound (CPU 5-6 ms).

## 2. How shipped games got closest (sources)

- **Guilty Gear Xrd (Arc System Works, GDC 2015).** Junya C. Motomura's talk "GuiltyGearXrd's Art Style: The X Factor Between 2D and 3D" covers
  hand-edited vertex normals so the cel shadow falls where an artist would draw it, vertex-colour channels as per-vertex shadow thresholds, inner lines drawn in the
  texture along straight UVs, limited animation (keys held, no interpolation) and per-shot model deformation for the camera.
  [GDC Vault](https://gdcvault.com/play/1022031/GuiltyGearXrd-s-Art-Style-The),
  [talk text, ggxrd.com](https://www.ggxrd.com/Motomura_Junya_GuiltyGearXrd.pdf),
  [Game Developer write-up](https://gamedeveloper.com/art/see-i-guilty-gear-xrd-i-s-striking-2d-3d-art-deconstructed-at-gdc-2015).
  Japanese coverage stresses that artists tuned light and shading by hand rather than computing it
  ([Game Watch](https://game.watch.impress.co.jp/docs/news/20150307_691725.html)).
- **Dragon Ball FighterZ (same director).** 3D models so the camera can recreate famous anime shots; limited animation so the models stop reading as 3D.
  [Kotaku breakdown](https://kotaku.com/breaking-down-the-animation-of-guilty-gear-and-dragonba-1836849279),
  [Game Informer interview](https://www.gameinformer.com/b/features/archive/2017/06/16/bandai-namco-on-why-a-2d-fighting-game-was-the-right-choice-for-dragon-ball.aspx).
- **Guilty Gear Strive.** The same pipeline in UE4, pushed further. [Unreal Engine interview](https://www.unrealengine.com/en-US/developer-interviews/how-guilty-gear--strive--hits-an-ultra-combo-with-groundbreaking-visuals-and-gameplay).
- **Hi-Fi Rush (Tango, GDC 2024).** Toon shading on the whole world (characters and environments) in deferred UE4 at 60 fps native, plus 2D stylisation passes.
  [GDC Vault](https://gdcvault.com/play/1034330/3D-Toon-Rendering-in-Hi), [80.lv article](https://80.lv/articles/the-making-of-hi-fi-rush-s-3d-toon-rendering-style).
- **Genshin Impact face shadow.** A per-face shadow-threshold texture (SDF), indexed by light angle, so the face never shows a topology-driven N·L shadow.
  Only third-party breakdowns, no official talk found:
  [stylized facial shadow workflow](https://sydianandrewchen.github.io/projects/3-stylized-facial-shadow-workflow),
  [stylized character rendering notes](https://tianc377.github.io/posts/StylizedCharacterRendering). We already ship this idea (`face_vrm`, `sdf_face_tex`).
- **Zenless Zone Zero / Sparking Zero:** no primary technical source found tonight (UNVERIFIED). Nothing here relies on them.

**What they share:** (a) one authored model per character, with normals, shadow thresholds and lines baked by hand; (b) limited animation from drawn key poses;
(c) a camera that frames shots like a storyboard; (d) the background designed with the characters, not after them.

## 3. What our hardware can and cannot do

| technique | Redmi LOW (GPU-bound ~19 ms @ 0.65) | iQOO HIGH | cheap fake / note |
|---|---|---|---|
| 2-band cel, hand-placed shadow (vertex colour) | yes (now) | yes | baked at convert time, free at runtime |
| Face shadow SDF | yes (now) | yes | one 256-512 px texture |
| Inverted-hull ink on fighters | yes since tonight (`low_fighter_ink`), Redmi cost PENDING PHONE | yes | screen-space edge detection: no on LOW (full-screen pass) |
| Ink on the arena | no (P2: 39-54 fps with all outlines) | yes | lines painted in the arena textures instead |
| Limited animation (2s/3s), impact frames | yes (A4, C1) | yes | free: fewer pose updates |
| Hand-posed key frames | yes | yes | runtime cost zero; the cost is authoring |
| Real shadows, SSAO, volumetrics, MSAA | no | partly | baked AO in vertex colour, painted shadow shapes, sky cards |
| Painted backgrounds | yes | yes | 1-2 painted 2048 textures per arena + card skyline |
| Full-screen FX (speed lines, flashes) | short bursts only | yes | 12 fps flipbooks, small screen share (gate [12] caps FX at 35 %) |

## 4. Plan: one vertical slice

**Slice:** 1 original hero, 1 painted arena, 1 hand-posed 5 s combo, matched to 1 target frame, at 55 fps on the Redmi LOW.

| milestone | what | who | done when |
|---|---|---|---|
| M0 target frame | one still (paintover of our own screenshot) that defines palette, line weight, shadow share | user picks, I paint over / mock | the user says "this" |
| M1 hero | VRoid character (see section 7), converted (`tools/vrm_convert.gd`), faces/normals checked in stills at both tiers | user models, I convert + shade | stills match M0 at 90 % on a side-by-side |
| M2 arena | one arena repainted: designed silhouette, painted wall/floor textures with drawn seams and cracks, 1 accent colour | I build the kit, user approves | phone screenshot next to M0 |
| M3 combo | 12 key poses posed by hand (Blender or in-game key-pose tool), held on 2s/3s, 4 camera shots | user poses (or approves mine), I time + shoot | 5 s clip reads like a storyboard |
| M4 perf | Redmi LOW >= 55 avg / 40 1% low with M1-M3 in | me | phone bench JSON |

**Tools:** VRoid Studio (hero), Blender 5.3 (poses, normal edits; `blender-artist` lane), Godot 4.7.1 (convert, shade, time), scrcpy + adb (phone truth), Krita/GIMP (paintovers).

## 5. Top 10 next blocks (visual gain per effort), paste-ready

1. **"Phone truth pass":** unlock the Redmi, run `bash tools/post_patch_check.sh`, capture face/full body/mid-hit/arena wide at LOW and ULTRA, bench; revert `vrm_low_full_mesh` / `low_fighter_ink` if LOW drops > 5 fps. (1 h)
2. **"Target frame M0":** paint over one phone screenshot into the frame we aim for; commit it as `art/target/m0.png` with a 5-line spec. (user 30 min + me 1 h)
3. **"One look owner":** fold `ref_*`, `a5_*` look, `npr_*` and SK1 into one `look_preset` table (Anime default, Seinen dark, Ink Comic), each a full value set; delete dead combos from Tab 8. (half day)
4. **"Rival is not me":** give rivals their own VRM (second CC0 VRoid sample or the user's), or at least a palette swap + hair colour, so the duel stops being two copies. (2 h)
5. **"Paint arena 1":** Block S arena items: wall/floor/pillar palette, hand-inked tile seams and sparse cracks in the floor texture, outlines on MED/HIGH only. (half day)
6. **"Ink weight":** constant-screen-width fighter ink ~2 px at 1080p, dark #0B0A0C, thin bone inner rim on dark cloth (Block S items 1 + 4), A/B stills at both tiers. (2 h)
7. **"Key poses, not clips":** author 12 poses for the jab-cross-hook-uppercut string on the VRM rig (Blender), hold on 2s/3s through A4; the retargeted clips become the fallback. (user poses + me 1 day)
8. **"Storyboard camera":** 4 fixed shot templates for the combo (low angle launch, dutch impact, wide follow, close-up finish) in `data/grades/shots.json`, cut on hits. (half day)
9. **"Redmi floor":** A2 fixes 1-3 from section 6 (scale 0.55 on LOW, LOW cel variant, no dither discard on LOW). (half day)
10. **"Hero by the user":** VRoid export per section 7, convert, replace the sample everywhere. (user 2-4 h + me 1 h)

## 6. A2 report (report only): Redmi GPU ~19 ms, iQOO late frames

**Redmi (measured, badfb1b, LOW, scale 0.65, 120 Hz panel):** INK_CATHEDRAL 42.0 fps / 1% low 13.2 / GPU 20.69 ms; BLAME_MEGASTRUC 49.8 / 26.6 / 17.36;
GOTHIC_ECLIPSE 43.4 / 25.3 / 21.00. CPU 5.0-5.75 ms, so the phone is GPU-bound. Stage 4 added 1.06 GPU ms (the occluder dither `discard`, 18.62 -> 19.68).
The worst frame (118 ms, INK_CATHEDRAL) was a spell closing with a shader compile in the same frame.

**iQOO (user numbers, not captured: the phone is not on adb):** 22 % late frames, 1% low ~38. UNVERIFIED cause, most likely: the 120 Hz panel gives an
8.3 ms budget, and any frame over it waits a whole refresh (a "late" frame), so 1% lows sit near 40. Thermal throttling after a few minutes and first-use
shader compiles are the next suspects.

**Top 5 fixes (expected savings are ESTIMATES until benched):**
1. LOW render scale 0.65 -> 0.55 (`low_scale_055` exists): 28 % fewer pixels, about -3 to -5 ms on the Redmi (it is fill-bound). Softer image.
2. No occluder dither on LOW (compile it out like the other LOW switches): -1.0 ms (measured cost tonight).
3. LOW cel shader variant (A2 plan step 2: ramp, MatCap, bias and hatch compiled out): -0.5 to -1 ms (fighters cover a small part of the screen).
4. Cap full-screen layers on LOW (motes, light shafts, sky paint, speed lines): -1 to -2 ms, measure each with the A/B bench.
5. Pre-warm spell and VFX materials at region load: removes the 118 ms compile stall (1% low, not avg). On the iQOO: offer a 60/90 Hz cap on HIGH, which removes most late frames.

## 7. Vertical-slice prep (report only)

**Exists today:** procedural `hero.glb` + bosses (`boss_apex/oni/veil.glb`) + `demo_fighter.glb`; one CC0 VRoid sample converted to
`models/vrm/AvatarSample_D_Darkness.fighter.scn`; 3 arenas (Ink Cathedral, BLAME megastructure, Gothic Eclipse); clips idle, run_stride, dash_lunge,
hit_recoil, ko_collapse, guard_sway, slash_up/down/side, feint_snap, cleave_arc, air_slam, awaken_roar, fist_idle(_fpp), jab_l, cross_r, hook_heavy,
uppercut_launch (+ first-person versions), retargeted onto the VRM; A4 holds and key-pose tools; the converter + guide (`docs/VRM_CHARACTER_GUIDE.md`,
`docs/VROID_EXPORT_CHECKLIST.md`).

**What the user makes:**
- **Hero (VRoid Studio):** VRM 1.0 (0.x works), after VRoid's polygon reduction <= 20k triangles (hair <= ~6k), at most ~8 materials, textures at 2048 or less
  (the converter writes a 1024 LOW atlas), no transparent layers except the eyes, outfit in large flat dark/light blocks (reads at phone size), a silhouette
  that differs from the rival's. Put it at `models/vrm/<name>.vrm`; I convert it.
- **Poses (12, for the 5 s combo):** guard, step-in anticipation, jab extend, jab recoil, cross wind-up, cross impact, hook wind-up, hook impact,
  uppercut crouch, uppercut apex, air follow-up, landing. Front and side reference sketches or VRoid/Blender poses; I time them on 2s/3s at 12 fps.
- **Target frame:** one image (or an OK on my paintover) for M0.
