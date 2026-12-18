# A1 cost log (what each look change costs, so A2 knows what to cut)

PC, 2400x1080 window, GPU timings are `viewport_get_measured_render_time_gpu` averaged over 30 frames in
`tools/anime_stills.gd` (noisy: +-0.5 ms between views; read them as "no visible change", not as phone numbers).
Tris/draws are whole-frame (arena included). Phone numbers: PENDING PHONE.

| Step | Tier | Fighter | draws | tris (frame) | GPU ms | Notes |
|---|---|---|---|---|---|---|
| 0 before | LOW | procedural | 12-15 | 13.2k | ~1.9 | old shader, procedural default |
| 0 before | LOW | VRM (LOD) | 8-11 | 16.3k | ~1.9 | |
| 0 before | HIGH | procedural | 11-13 | 26.3k | ~1.9 | |
| 0 before | HIGH | VRM (full) | 6-7 | 55.8k | ~1.9 | VRM fighter is ~29k tris + ink hull on HIGH |
| C shader pass | LOW | procedural | 11-15 | 13.2k | ~1.9 | mid tone 0, rim guard 1.0, rim 0.3 / 1.4, hair ring, dist falloff 1.0: no mesh change |
| C shader pass | LOW | VRM | 8-10 | 16.3k | ~1.8 | |
| C shader pass | HIGH | procedural | 10-14 | 26.3k | ~2.1 | |
| C shader pass | HIGH | VRM | 6-7 | 55.8k | ~1.7 | one `fwidth` + one hair `if` per fragment, no extra pass |
| A default flip | HIGH | VRM | 6-7 | 55.8k | ~1.7 | fighter_model default 1: the HIGH cost above IS the new default |
| B (SDF face, expressions, ink cull, flat skin) | HIGH | VRM | 6-7 | 55.8k | ~1.4-2.9 | no new mesh; expression = 4 vertex ops in the face shader; ink shell adds one discard (HIGH only, LOW has no ink) |
| D reference look (sat, flat shadow, fold, lines) | HIGH | VRM | 6-7 | 55.8k | ~1.5-2.0 | shader maths only |
| D light shafts + stone slab | HIGH | VRM | 10-13 | 55.8k (+18) | ~1.4-2.8 | +7 draws (slab, 2x window, 2x shaft, 2x pool), additive overdraw; A2: drop on LOW or merge |

Fixed in B: black disc in open sleeves (the ink shell painted the inside of the single-sided cloth), flat face (SDF face shadow now on VRM).
Still open for A2 / later: hair is the CC0 sample's, cloth fold shadows only show in lit areas, hull-cull discard removes early-z on the VRM ink pass.

## Relaxed gates (A1)
None. No perf threshold was relaxed. Test-side changes only: `combat_test.gd` resets to the procedural fighter after every
`reset_tuning()` (its subject is the procedural slots/clips; VRM has gates [18] and [19]), and the GPU playtest only asserts
the Halo / aura arm IK on the procedural hero.

## A3 Strive method (HIGH, PC, VRM fighter, three-quarter view; GPU ms is noisy)
| Item | draws | tris | gpu_ms | cost / note for A2 |
|---|---|---|---|---|
| 1 self-shadows off + blob | unchanged | unchanged | n/a | already existed (fx_rig pooled blob quads); added a gate and a sweep that forces cast_shadow off on every fighter mesh |
| 2 per-fighter key | +0 | +0 | within noise | one instance uniform (index 11) per mesh, pushed only when the key changes; no real lights |
| 3 threshold + bias | +0 | +0 | within noise | a few ALU ops per fragment; cut is now a per-fragment value |
| 4 proxy normals | +0 | +0 | n/a | converter only (normals baked); no runtime cost |
| 5 impact pose rate | +0 | +0 | n/a | CPU: pose advances up to 20 times a second during impacts instead of 12 |
| 6 outline width per vertex | +0 | +0 | n/a | converter only; the hull shader already multiplied by COLOR.g |
Measured (anime_stills, HIGH, 13 draws, 55.8k tris in every row): legacy cut 1.51 ms, threshold only 1.56 ms, threshold + baked bias 2.22 ms / 2.11 ms (SDF face) / 1.59 ms (proxy face). The spread between runs is the noise floor of this measurement, not a proven per-item cost; a phone run (PENDING PHONE) decides.

## A3 part 2 (HIGH, PC, VRM fighter; draws/tris from anime_stills: 13 draws, 55.8k tris before and after, so no row adds geometry or draws)
| Item | Cost | Note for A2 |
|---|---|---|
| 8 tone ramp | +1 texture fetch per lit fragment (4 x 24 texture, nearest) | LOW can skip it (`tone_ramp_enabled`); replaces two smoothsteps with one fetch |
| 9 tonemap | none | ACES kept; `tonemap_linear` switch added to compare |
| 10 flat face normals | none at runtime | converter option `--face-flat <deg>` |
| 11 eyes | +4 ALU ops in the face vertex shader, one instance uniform | look written at 12 Hz only when it changes |
| 12 ink pushback | +1 smoothstep, 1 fract per hull vertex | HIGH only (LOW has no ink pass) |
| 13 MatCap | +1 fetch (32x32) on masked fragments only | skip on LOW |
| 14 pendulum | CPU: one function call per pose step | none |
| FOV slider | none | |

## A3 shadow share (key 45 deg, HIGH, 2400x1080, VRM fighter; shadow = fighter pixel below 80% of its fully-lit render)
| Setting | 3/4 view | front | side | mean |
|---|---|---|---|---|
| strive_cel OFF (cut 0.45) | 71.0% | 75.6% | 69.9% | 72.2% |
| ON, threshold 0.08 | 55.0% | 41.7% | 49.5% | 48.7% |
| ON, threshold 0.14 | 58.0% | 48.8% | 51.8% | 52.9% |
D target 35-50%: 0.08 lands at 48.7% mean, so it stays the default. OFF is far too dark; 0.14 is slightly over.
