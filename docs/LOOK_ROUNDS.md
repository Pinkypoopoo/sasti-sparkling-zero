# Look rounds (order of 2026-12-25, A)

Goal: Ink v2 as close as possible to the user's description of the ink repaint (the picture itself never arrived) and to the saved private references, in
technique only. One fighter (01 Varkhen), one arena (Gothic Eclipse), LOW at 2400x1080. Six fixed shots: `tools/look_shots.gd`. Scores 1 to 10, harsh, mine.

| round | what | face | silhouette, pose | shadow shapes | line | colour | background | effects |
|---|---|---|---|---|---|---|---|---|
| 0 | state of fbb074a | 4 | 3 | 4 | 3 | 3 | 2 | 2 |
| 1 | arena: drawn gothic horizon in three depth layers, light on the floor in two steps, haze, own colours | 4 | 3 | 5 | 3 | 6 | 6 | 2 |
| 2 | fighter: steel, coat, hair and leather keep their own dark tones; light edge on the lit side only; blades on LOW; camera over the shoulder | 6 | 6 | 6 | 5 | 7 | 6 | 2 |
| 3 | effects: drawn hit burst on the chest, ink thrown on the floor, brush stroke for the dash, effect light tints instead of bleaching | 6 | 6 | 6 | 6 | 7 | 6 | 6 |
| 4 | hair after the design sheet: one swept mass in broad locks, points at the hairline, grey sheen | 7 | 7 | 6 | 6 | 7 | 6 | 6 |
| 5 | a spell is one drawn stroke with the light before the hands; hard black figure as the shadow; warning rings on the floor; light line only on clean edges | 7 | 7 | 7 | 7 | 7 | 6 | 7 |
| 6 | wider and lower stance, a kick and a cast that read from behind, a pose for every spell, uneven sheen | 7 | 8 | 7 | 7 | 7 | 6 | 7 |

Why it looked like cheap 3D at the start: (1) an evenly lit arena without depth, plank walls with the same stripes near and far; (2) the fighter seen small
from behind, hiding the rival, all armour one brown; (3) effects that are bare geometry (flat black polygon as crater, whole body pink, a tiny star, nobody
there in a dash).

## Round 1: arena (Ink v2, Gothic Eclipse only)
- `skyline.gd`: far scenery as flat cut-outs in one mesh, drawn from numbers; the plank wall behind it is folded away in the vertex shader, its collider stays.
- `data/ink_v2_looks.json`: what Ink v2 changes in a region's look; Current never reads it.
- `arena_cel.gd`: `ic2_pool_m`, `ic2_pool_out_m` (light under the fight), `ic2_haze_m`, `ic2_haze` (two flat steps), strokes end before the haze, no water squiggles. Switch `ic2_skyline`.
- Redmi cost: unproven until the phone is benched.

## Round 2: the fighter reads
- Cause of the one brown: `vrm_black_floor` (0.07) lifted every dark texel to one value before the look saw it, then Ink v2 lifted it again to one earth tone. In Ink v2 the floor is gone; dark
  tones are lit together (`ic2_dark_gain`), so their order from the design sheet stays. "Painted detail is ink" (`ic2_detail`) had never worked because of that floor and would now eat hair and coat: off.
- `ic2_rim_side`: the light inner edge only where the light comes from, thicker (3 px); the all-round line broke into dots at the phone's render scale.
- Camera (both looks): `cam_shoulder_x` 0.45 -> 1.0, `cam_tpp_height` 1.25 -> 1.05. Distance and lens stay: the user's rule from C1 is that the fighter fills 45 to 55 % of the picture's height. Profile schema 16 moves saved old defaults.

## Round 3: effects
- The hit burst stood 1.35 m above the body's middle, over the rival's head: it sits on the chest now, more than twice as large (`punch_burst_size` 2.4), thirteen uneven spikes, white, colour, ink.
- `dash_vfx._ink_burst_mesh()`: spikes and drops of ink instead of a flat twelve-sided disc (unlit, one mesh).
- `dash_brush.gd`: Z-Vanish switches the fighter off for 80 % of a dash and drew nothing in between; ragged ink streaks with a little of his accent colour carry the way now. Feel and timing are unchanged.
- Ink v2 multiplied: `fx_lights_total` was added to black cloth, so a spell in the hand turned it pink.

## Round 4: hair (01 Varkhen)
- `tools/roster/build_varkhen.py`: 9 locks from the brow, 9 over the crown, 9 at the back, short sides and neck, three loose strands, six strokes of sheen. 17,198 / 5,592 triangles (HIGH / LOW), 11 draw calls.

## Round 5: spell, shadow, rings, light line
- `gesture_combat.stroke_behind()`: the orb crosses the ring in nine frames and left nothing to see. White core, spell colour, torn ink edge, 0.3 s; two pooled strokes (`dash_brush.gd` with `beam`). Damage, speed and range are unchanged.
- The spell light stood inside the caster and painted him maroon; it stands 1.1 m before his hands now.
- `fx_rig.gd`: in Ink v2 the shadow is a drawn black figure away from the light (`ic2_cast_shadow`), still one quad per fighter. It does not follow the pose.
- `dash_vfx._ring_at()`: rings lie on the floor in Ink v2. Same colour, size and moment.
- The light inner line leaves hair and creases from 2.6 m on; there it fell apart into dots at the LOW render scale.
- The dash and spell strokes are in the tree from the start, so the shader warm-up builds them before the fight.

## Round 6: poses
- `tools/roster/moves_varkhen.py`: ground pose, heavy and cast are wider and lower, fists outside the outline; all other clips follow the ground pose.
- `character_body_3d.trigger_cast_pose()`: a cast began a side slash and the orb was gone before the arms had moved; it starts on the release drawing now. Timing of the spell unchanged.
- `tools/roster/pose_view.sh`: poses from behind in 2 s, without baking.

## Carried over to the other arenas and fighters
- `skyline.gd`: Ink Cathedral (a choir with rose windows at dusk) and Megastructure (slabs, bridges, slots of light) have their own drawn horizon, one draw call each, with their own tones in `data/ink_v2_looks.json`; light pool and haze in all three.
- The old wall is folded away 2 m before the horizon instead of 0.6 m: there no block of any arena is cut (measured; at 0.6 m half slabs of the Megastructure folded to the middle and stood across the picture).
- All ten other roster fighters looked at in idle and cast: shadow, stroke, cast pose and line work on every one. Their hair and poses are unchanged; only Varkhen got new ones.

## Tool tests
- **Blender MCP** (ahujasid/mcp-for-blender 2.7.0, GPL-3.0 since 2.4.0; localhost, telemetry off, safe mode on, no paid generator): DROPPED. The three poses above were found with it (1.0-1.6 s per try), the same script in plain Blender takes 2.1 s without a window, a server or a telemetry address. It cannot see the face or the game's shader. Safe mode did refuse a script that read the home folder.
- **Material Maker** 1.8 (MIT, own folder outside the repo, exported from the command line; it needs a GPU and does not quit by itself): KEPT as a tool. Its dry brush (`art/ink/brush.ptex` -> `ui/ink/brush.png`, 512 x 512, one grey channel, 81 KB) replaces the formula strokes on the walls: `ic2_brush_m` (3 m per picture, 0 = the old strokes). Its cracks and ink blots were no better than the shader's own and are not used. One texture fetch per wall pixel, Redmi cost UNPROVEN.
  Again: `material_maker.x86_64 --export-material --target "Godot/Godot 4 Standard" -o <dir> art/ink/brush.ptex`, then `magick <dir>/brush_albedo.png -colorspace Gray -resize 512x512 -equalize -depth 8 ui/ink/brush.png`.
- **Effekseer** 1.80 (MIT, CC0 samples; plugin 1.80.5.1 loads on Godot 4.7.1, Mobile renderer): DROPPED. Six hits at once, PC, 1200 x 540: its ToonHit 3.6 ms and 82 draw calls, our drawn burst 0.19 ms and 6. Its ribbon slash costs the same as ours but is a soft gradient. It needs a native library (2.6 MB per processor type) and so a new APK for every update. Compared with its own samples only; an effect drawn for this game was not made (that needs its editor by hand). Numbers taken while the gate ran on the same PC.
