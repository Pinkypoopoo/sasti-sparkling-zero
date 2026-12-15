# Making an anime character (VRM pipeline)

A `.vrm` file made in VRoid Studio becomes a fighter that wears our whole NPR look (light rig, looks, grades,
ink outline, rim, hit flash, fake lights). The raw `.vrm` is only an input: you convert it once, the game ships
the converted `models/vrm/<name>.fighter.scn`.

## 1. Build the character in VRoid Studio

Goal characters: **Void Wanderer** (player) and **Gilded Veil** (boss).

Palette discipline matters more than detail. The converter flattens every material to a small colour palette
(24 colours for the test model, 48 max), so prints, gradients and fine texture work are lost by design.

| Choice | Do | Avoid |
|---|---|---|
| Colours | 3 skin tones, 3 to 5 hair colours, up to 16 cloth/metal colours; strong value contrast | many near-identical shades, gradients, patterns |
| Hair | a few big chunks; fringe and side locks | hundreds of thin strands (each is triangles you pay for) |
| Outfit | one-piece or two-piece clothes, skirts and capes as simple shapes | layered frills, transparent layers, lace |
| Eyes | VRoid default eye shapes; keep colour and highlight simple | extra eye overlays |
| Accessories | at most a few | many small meshes |

Void Wanderer: obsidian coat, bone-white skin and hair, one saturated accent (eyes or a ribbon).
Gilded Veil: pale veil/cape, gold trim as a single cloth colour, long hair as a few chunks.

## 2. Export settings (VRoid Studio: Export, VRM)

- Format **VRM 1.0** (0.x also works).
- Polygon reduction: **on**, and use the **Reduce polygons** / **Merge meshes** options; fewer, larger meshes convert better.
- Materials: reduce the number of materials ("Reduce materials" in the export dialog), keep the face and body separate.
- Licence fields: set them to allow modification and use in games. The converter copies them into the scene so they travel with it.
- Spring bones: keep hair and skirt/cape spring bones on; the game caps them (24 joints by default, off on the LOW tier).
- Do not add expression morph targets you do not need.

## 3. Put the file in the project

Save the export as `models/vrm/<name>.vrm` (for example `models/vrm/VoidWanderer.vrm`).
`*.vrm` is git-ignored and excluded from game exports. Only the converted scene is committed.
Record where the model came from and its licence in `models/vrm/CREDITS.md`.

## 4. Convert it

Run from the project folder (never open the editor for this):

```
godot --headless --path . --import
godot --headless --path . -s res://tools/vrm_convert.gd -- VoidWanderer
godot --headless --path . --import
```

The first import lets the VRM addon read the file, the converter writes `models/vrm/VoidWanderer.fighter.scn`
and `VoidWanderer.face.png`, the last import picks up the new PNG. Options: `--high 20000` and `--low 6000`
(triangle budgets), `--face-blend 1.0` (how strongly face shadows follow a smooth sphere: 1 is cleanest from
every angle, lower keeps more of the model's own face shape).

The converter prints `VRM_CONVERT_OK` with triangles (HIGH and LOW), draw calls, palette size and spring joints.
If the HIGH budget cannot be met without breaking the face or hair silhouette it stops with an error.

Then check it:

```
godot --headless --fixed-fps 60 --path . --script res://vrm_test.gd
godot --headless --fixed-fps 60 --path . --script res://vrm_runtime_test.gd
bash verify.sh
```

## 5. Use it

Tab 8, **Fighter model**: 0 procedural, 1 VRM. With it on, the player (immediately) and rivals (when they are
next seated: duel reset or region change) use the first converted fighter in `models/vrm/` (alphabetical).
To make a specific character the one that loads, keep it as the only `*.fighter.scn` in the folder, or tell the
agent to wire it into a loadout `model_path` in `combat_data.gd`.

Other VRM sliders in Tab 8: **VRM hair rim** (strength of the hair rim light) and **VRM hair/cloth spring joints**
(0 makes hair rigid and is the cheapest).

## What the converter does (so you know what to expect)

- Merges the model into 5 meshes by body region (head, torso, arms, legs, cape) plus one small unlit surface for eyes, brows and mouth.
  At most 9 draw calls per fighter (budget 12).
- Triangles: 20,000 or fewer on MID/HIGH/ULTRA, 6,000 or fewer on LOW (separate pre-decimated meshes that protect face and hair).
- Renames the humanoid bones to ours (Hips, Spine, Chest, Neck, Head, Arm_L/R, Elbow, Hand, Hip, Knee, Foot) so hitboxes, IK,
  hit flash, blob shadow and the first-person near-cut work unchanged.
- Our animation clips are retargeted onto the model at load (worst measured limb error 6 degrees on the test model).
- The model is scaled to the procedural fighter's height and turned to face forward.

## Known limits

- Fine texture detail is gone (flat palette). Lace, tattoos and gradients turn into patches of the nearest palette colour.
- Wide sleeves and skirts can poke through at extreme poses; the retarget does not know about cloth.
- First-person hands are the model's own arms and sleeves, not the hand-drawn fists of the procedural fighter.
- Reach and hitboxes are tied to the fighter height, not the model's real arm length.
