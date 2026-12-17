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
