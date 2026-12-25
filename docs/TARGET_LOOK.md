# Target look (user order of 2026-12-25)

A tier above ULTRA, **TARGET**: how the game should look, with no frame budget. Only ever chosen by hand (GRAPHICS in the settings, or Tab 8 `quality_tier` 4). One fighter (Varkhen), one arena (Gothic Eclipse). Nothing of it exists on LOW to ULTRA (gate [36]).

## Baseline, 2026-12-25, commit feb12b0
`bash tools/tier_bench.sh <dir>`: the game's own benchmark, 30 s per arena, third person, Varkhen against Ismere, Ink v2, 2400 x 1080, no frame cap, laptop (Quadro T2000), a break before each tier until 55 C. Average / 1 % low in fps.

| Tier | Ink Cathedral | Megastructure | Gothic Eclipse | GPU ms | Heat before -> after (processor / graphics) |
|---|---|---|---|---|---|
| LOW | 239 / 98 | 238 / 88 | 247 / 96 | 0.45 to 0.48 | 49 / 39 -> 75 / 61 C |
| MID | 242 / 80 | 236 / 97 | 228 / 87 | 0.70 to 0.77 | 57 / 50 -> 69 / 59 C |
| HIGH | 241 / 93 | 239 / 99 | 228 / 94 | 0.92 to 1.00 | 55 / 46 -> 68 / 57 C |
| ULTRA | 239 / 92 | 223 / 91 | 225 / 89 | 1.02 to 1.13 | 55 / 46 -> 73 / 60 C |

All four tiers run at the same speed here because this laptop is held back by its processor and window system, not by the graphics: compare the GPU milliseconds.

| Device | Result |
|---|---|
| Laptop | above |
| Redmi Note 10 Pro | not tested (not connected) |
| iQOO 12 | not tested (not connected) |

## What it is made of
| Part | Where | Alone (GPU ms over 2.7, laptop, 2400 x 1080, rough) | Kept |
|---|---|---|---|
| Wet dark floor that mirrors | `target_scene.gdshader` `target_mirror` | +2.0 | yes, the biggest gain |
| One main colour | `target_finish.gdshader` `target_grade` | +1.1 | yes |
| Glow | environment, `target_glow` | +0.7 | yes |
| Light through the arches | `skyline.gd` `target_beams` | not measured alone | yes, in place of the shafts |
| Haze between the layers | `target_haze` | about 0 | yes |
| Halo, grain, dark corners | `target_halo`, `target_grain`, `target_vignette` | +0.5 to +1.2 | yes, quiet |
| Screen-space light shafts | `target_shafts` | +3.4 | **no** (0): hardly seen in the fight camera |
| All that is kept | | about 7 ms in all with the shafts | |

The clock of the graphics chip moves during such short runs: the single numbers are good for an order, not for a sum.

- **Fighter**: own model in three faces (`tools/roster/build_target.sh`, 22,700 triangles of parts), hair in big clumps, own key and rim light fixed to the view.
- **Motion**: `tools/roster/moves_target_varkhen.py`, eight pushed key poses and two more heavies; blows at 24 drawings a second, held poses at 12; contact frames and lengths unchanged, so the fight is the same.
- **Feel**: close shoulder camera, HUD at a quarter during strings, the lens closes in on a heavy hit (0.3 s), picture rush, heartbeat under a quarter of the health.
- **Debris**: `target_debris.gd`, floor slabs cut beforehand into 15 uneven pieces; they fall, lie and stay until the round ends; no bodies, picture only.

## To pick (waiting for the user)
Face `target_face` 0 clean, 1 worn, 2 possessed. Heavy `target_heavy` 0 door kick, 1 hammer, 2 scythe. Finish `target_finish` 0 blood moon, 1 ash and ember, 2 brass night. **Nothing goes to other fighters or lower tiers before the user says yes.**

The film: `tools/target_moment.gd` (Movie Maker).

## Found on the way
- The pointed arches of the drawn horizon have been invisible since look round 1: a wide flat wall bulged in front of them. Repaired on TARGET only, because the other tiers were to stay as they are.
