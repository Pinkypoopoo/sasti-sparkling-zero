# Block D item 6: original boss "multi-armed horned colossus with a gold halo ring" (PLAN ONLY, nothing built)

Original design, not a copy of any reference: a tall, hunched stone-pale giant. Six arms (three pairs, the lowest pair
heavy and dragging, the top pair raised in a guard), a broad horned skull with no face (one vertical slit of accent
light), a ring-shaped gold halo that floats behind the head and turns slowly, a tattered ash-white sash at the hips.
Same cel shader, same palette path (`ink_kind`), same near-cut, hit flash and fake lights as every fighter.

## Bones and arms on HIGH (budget is "look first", numbers below are the target to hand to A2)
| Part | Bones | Notes |
|---|---|---|
| Root, hips, spine, chest, neck, head, jaw | 7 | jaw only opens for the roar (expression key "shout") |
| Arms: 6 x (shoulder, upper, fore, hand) | 24 | hands are one fist lump each, no finger bones; the top pair opens for guard |
| Horns: 2 x 2 bone chain | 4 | animated, no spring simulation (springs stay for hair/cloth of VRM fighters) |
| Halo ring | 1 | spins about its own axis, also the Flame Awakening anchor |
| Legs: 2 x (hip, knee, foot) | 6 | |
| Sash / tatters | 6 | one chain, scripted sway like `Veil_*` |
| **Total** | **48** | 6 arms; 4 bone weights per vertex, max 2 for the fists |

- **Mesh:** sculpted in Blender from `art/`, apply modifiers, set sharp edges, vertex colours as in the contract
  (R shadow bias, G outline weight, B spec for the gold, A unused); about 14-18k tris on HIGH (body 8k, six arms 6k,
  horns/halo/sash 2k), LOD with the lower arm pairs merged to one static mesh at about 5k for LOW (A2).
- **Draw calls:** body + arms (one palette material, ink pass), halo (gold, unlit), sash = 3 material draws + 2 ink = about 5.
- **Rig contract:** the existing bone names the engine looks up (`Hips`, `Spine`, `Chest`, `Neck`, `Head`, `Arm_L/R`,
  `Elbow_L/R`, `Hand_L/R`, `Hip_*`, `Knee_*`, `Foot_*`, `Veil_*` for the sash, `Halo`) plus `Arm2_*`, `Arm3_*` for the extra pairs
  that only the new boss clips drive (hitboxes from the lowest pair, like `Arm_R` today).
- **Look:** palette = ash white 60 %, obsidian 30 %, one gold accent (halo + slit). Saturation slider 0.35 keeps the stone
  grey; the gold passes the accent exemption in `ref_desat`. Painted cloth folds from vertex colour R, not geometry.
- **Combat hooks (later):** phase 2 = top pair unlocks, halo speeds up and tilts; reuses Flame Awakening dome and the
  rival AI states, no new combat system.
- **Cost estimate to measure first:** one VRM-sized fighter is about 29k tris / 6 draws on HIGH today; the colossus at
  16k tris is cheaper than the VRM fighter, so HIGH is safe; LOW needs the LOD above.
- **Needs from the user:** go-ahead, and whether the colossus replaces the existing Void boss in region 2 or is a new rush stage.
