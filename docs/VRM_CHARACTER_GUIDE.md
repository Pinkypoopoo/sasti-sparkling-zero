# Making an anime character (VRM pipeline)

A `.vrm` file made in VRoid Studio becomes a fighter that wears our whole NPR look (light rig, looks, grades,
ink outline, rim, hit flash, fake lights). The raw `.vrm` is only an input: you convert it once, the game ships
the converted `models/vrm/<name>.fighter.scn`.

## 1. Build the character in VRoid Studio

Goal characters: **Void Wanderer** (player) and **Gilded Veil** (boss).

The converter keeps your textures: every body texture is packed into one albedo atlas (2048 max, 1024 on LOW,
VRAM compressed with mipmaps) and our cel shader lights it (2-band, rim, terminator, hatching, ink outline).
It also builds a small colour palette per model, so a character can run in **palette mode** (flat colours, the
old look) instead; see section 5. Keep textures simple anyway: the atlas is shrunk to fit (the test model's
2048 body textures end up around 880 px, the face keeps more), so tiny print details blur.

| Choice | Do | Avoid |
|---|---|---|
| Colours | strong value contrast; 3 skin tones, 3 to 5 hair colours, up to 16 cloth/metal colours (they also drive palette mode and the hair rim) | muddy mid-tones |
| Hair | a few big chunks; fringe and side locks | hundreds of thin strands (each is triangles you pay for) |
| Outfit | one-piece or two-piece clothes, skirts and capes as simple shapes; **sleeves that end at the wrist or have a snug cuff** | very wide bell sleeves (they hide the fists in first person; the converter hides the cuff there), layered frills, transparent layers |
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
(triangle budgets), `--mode texture|palette` (the model's default colour mode, default texture), `--atlas 2048` (albedo atlas size), `--face-blend 1.0` (how strongly face shadows follow a smooth sphere: 1 is cleanest from
every angle, lower keeps more of the model's own face shape).

The converter prints `VRM_CONVERT_OK` with triangles (HIGH and LOW), draw calls, palette size, spring joints, the atlas scale,
and how many triangles carry the ink outline (`outline_tris`) and how many do not (`flat_tris`).
It writes `<name>.albedo.png` and `<name>.albedo_low.png` and their `.import` files (VRAM compression is set there: do not
re-import them as lossless).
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

Other VRM sliders in Tab 8:
- **VRM colour**: 0 the model's own default, 1 palette (flat colours), 2 texture.
- **VRM hair rim**: strength of the hair rim light. **VRM hair/cloth spring joints**: 0 makes hair rigid and is the cheapest.
- **VRM fists: finger curl**: 1 is a full fist. Fists are the default (our fighters punch); the hands open while casting.
- **VRM first person: arms down / arms out / hand size**: where the fists sit in the first-person view and how big they are.
- **VRM hands: first-person ink width**: thicker ink on the bare hands in first person.

## What the converter does (so you know what to expect)

- Merges the model into 5 meshes by body region (head, torso, arms, legs, cape) plus one small unlit surface for eyes, brows and mouth.
  Inside a region, silhouette triangles (body, face, outer hair shell, outfit) get the ink outline; inner hair strands and small
  accessories go on a second, outline-free surface. At most 12 draw calls per fighter (the test model uses 10).
- Triangles: 20,000 or fewer on MID/HIGH/ULTRA, 6,000 or fewer on LOW (separate pre-decimated meshes that protect face and hair).
- Renames the humanoid bones to ours (Hips, Spine, Chest, Neck, Head, Arm_L/R, Elbow, Hand, Hip, Knee, Foot) so hitboxes, IK,
  hit flash, blob shadow and the first-person near-cut work unchanged.
- Our animation clips are retargeted onto the model at load (worst measured limb error 6 degrees on the test model). The procedural
  rig names its sides from the skeleton axes, so a VRM's Left bones are named `_R` and its Right bones `_L`; do not "fix" that.
- Finger bones are posed in code: fists for guard, punches and smears, open hands while casting. Models without finger bones
  keep their rest-pose hands.
- The model is scaled to the procedural fighter's height and turned to face forward.

## Known limits

- Textures shrink to fit the atlas, and UVs past 1.0 clamp (no tiling): a texture that relies on wrapping stretches at its edge.
- Palette mode loses lace, tattoos and gradients (blocky patches of the nearest colour); texture mode keeps them.
- Wide sleeves and skirts can poke through at extreme poses; the retarget does not know about cloth.
- First-person hands are the model's own hands (scaled up, cuffs hidden, forearm cut by the near-cut), not the hand-drawn gauntlets.
- Reach and hitboxes are tied to the fighter height, not the model's real arm length.
