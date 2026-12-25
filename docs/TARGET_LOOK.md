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

- **Fighter**: own model with a modelled head (`tools/roster/build_target.sh`, `head_varkhen.py`, 57,800 triangles in all), hair in layered clumps on bones, own key and rim light fixed to the view.
- **Motion** (replaced on 2026-12-26 by `varkhen_moves.gd`, see `docs/MOVES.md`): eight pushed key poses and two more heavies; blows at 24 drawings a second, held poses at 12; contact frames and lengths unchanged, so the fight is the same.
- **Feel**: close shoulder camera, HUD at a quarter during strings, the lens closes in on a heavy hit (0.3 s), picture rush, heartbeat under a quarter of the health.
- **Debris**: `target_debris.gd`, floor slabs cut beforehand into 15 uneven pieces; they fall, lie and stay until the round ends; no bodies, picture only.

## Picks (user, 2026-12-25)
Heavy C (scythe) and finish A (blood moon) for Gothic Eclipse: now the defaults. Faces A, B and C all rejected, so the head was built again.

## The head (second order, item 1): WAITING FOR THE USER'S YES
`target_face` 0 = his old VRoid head reshaped, 1 = Blender Studio's CC0 head reshaped (default, recommended). Both go through the same tool:
- `tools/roster/head_varkhen.py` moves about 60 measured points of the base head to Varkhen's own proportions (narrow skull, cheekbones, jaw, chin, nose bridge, brow ridge, slanted lids) and bends the rest smoothly after them.
- Eyeballs lie behind real lids; upper lash, brows and mouth are shapes of their own (`target_face.gdshader`); blink and expressions work as before.
- Skin picture 3072 px, painted by position on the head: eye hollow, lid crease, frown, nose, lip. The scar is dented into the mesh: pale raised edges, a dark line on one side, a gap in the brow. No jaw bars.
- The face is lit by its own softened shape (`target_face_cut`), no longer by the shared face mask.
- Hair: a flat under layer, seven big swept clumps with smaller points between them, combed sides, a tail behind a tie, two loose locks; the hairline is painted into the scalp in uneven points. Six bone chains, 14 joints.
- The collar ends below the chin.

## Cloth and hair
50 joints on 19 chains, `target_cloth.gd`. `target_cloth_step` 1 drawn 12 a second (default), 0 smooth; `target_cloth_whip`, `target_cloth_pull`.

## Dash, ki blast, arenas, debris (items 3 to 6)
- `target_dash` strokes over the picture in the real direction, gone in 0.22 s. Ki blast: `target_ki.gd`, stages at the thresholds `magic_th1..3`.
- `target_finish` 0 = by arena: ash and ember (Ink Cathedral), brass (Megastructure), blood moon (Gothic Eclipse); 1 to 3 force one.
- Films of single parts: `tools/target_clips.gd` mode = cloth, dash, ki, debris, film (part = a, b, c).
- Graphics cost of all this: not measured, on the laptop neither (no fps target for this work).

The older film: `tools/target_moment.gd` (Movie Maker).

## Found on the way
- The pointed arches of the drawn horizon have been invisible since look round 1: a wide flat wall bulged in front of them. Repaired on TARGET only, because the other tiers were to stay as they are.

## The drawn face (2026-12-26)

Quality target: a drawing the user sent (techniques only; it is not in the repo). Four rounds, all kept.
- One thin sheet lies over the front of the face (`head_varkhen.py` `sheet()`), UV = centimetres of the head. The shader draws on it: brows with a torn edge and the gap of the cut, folds and creases, nose, mouth with two rows of teeth, tongue and dark, shadow shapes (hair on the forehead, hollow of the eye, side of the nose, cheek seen from the side, jaw seen from below). Lines are thick in the corners and at the jaw, hair-thin elsewhere, with small breaks; fine ones thin out with distance (`target_face_far`) instead of flickering.
- Expressions are numbers (`target_face.gd` PARAMS), left and right apart; `target_face_asym` scales the difference.
- Bones: jaw, corners of the mouth, cheeks, brows, nose. The same bones carry the small corrections for side, 3/4 and low view (`target_face_fit`).
- Honest scores against the drawing (front / 3/4 / low): calm 7 / 7 / 6, wide grin 7 / 7 / 6, shout 7 / 7 / 6 (before: 4 / 4 / 3, 2 / 2 / 2, 2 / 2 / 2). Biggest difference left: two flat skin tones where the drawing has a soft warm one between them.
