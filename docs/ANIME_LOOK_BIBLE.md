# Anime Look Bible

How the game gets its drawn look, and how to make more of it without new code.

## Where the look lives
- `data/looks/<name>.json`: one flat file per look.
- `data/looks/assignments.json`: which look each region, the hero and the rival use.
- Edit live in Dev Studio Tab 5, LOOK EDITOR. SAVE writes to `user://looks/`; to ship a change, press
  COPY JSON and paste it into `data/looks/<name>.json`.
- Tab 8's key-light, rim, outline, shadow-floor and terminator sliders edit the same active region look.

## Rules
1. **Palette 70 / 20 / 10.** 70% quiet base (floor, walls, sky), 20% secondary (props, shadow tint),
   10% accent (`accent`, rim, FX). If everything is saturated, nothing reads.
2. **Value first.** Squint: fighter, floor and sky must be three different values. The hero and rival
   are told apart by rim colour (`char_rim_color`), never by size of effect.
3. **Outlines.** Fighters heaviest (`npr_outline_px` x `char_outline_mult`), props next, floor paint
   and effects smoke none. Outline colour is a very dark tint, not pure black.
4. **Shadows are shapes.** Hard edges only, tinted by `shadow_tint`, hatched. No soft gradients except
   the wall gradient, ambient occlusion rings and the sky.
5. **Detail budget.** Most detail within 10 m of the duel ring. Big flat faces get edge ink, an edge
   rim and floor lines before they get more geometry. Arena paint stays in the one batch mesh.
6. **Effects.** Two hard bands plus an ink rim, stepped at 12 FPS (`fx_step_fps`). No effect covers
   more than `fx_max_screen` (never above 35%) of the view; only the 2-3 frame hit flash may.
   Effect materials use `cel_fx.gdshader`.
7. **Camera framing.** The fighter sits left or right of centre with the rival visible; horizon in the
   upper half; nothing opaque closer to the lens than the hero in third person.

## Recipe: a new region look
1. Tab 5, LOOK EDITOR: pick `region_N`, type a name, press **SAVE AS** (copies the current look and
   switches the region to it).
2. Set `sky_top` / `sky_horizon` / `sky_ground`, then `fog_color` close to the horizon.
3. Set `key_color`, then `shadow_tint` as its cool or warm opposite.
4. Set `sun_azimuth` / `sun_elevation` and release the slider to re-bake shadows. 40-55 degrees of
   height reads best; lower makes long shadows that can darken the ring.
5. Pick `floor_pattern` (0 tiles, 1 cracks, 2 mosaic) and tune `edge_ink` / `edge_rim`.
6. Set the `p2_*` colours for boss phase 2: a clear shift, not a slightly darker copy.
7. **SAVE**, then **COPY JSON** into `data/looks/` and run `bash verify.sh` (`look_test.gd`).

## Recipe: a new character look
1. Tab 5: pick `hero` or `rival`, type a name, **SAVE AS**.
2. `char_rim_color`: a hue the region's floor and sky do not use. `char_rim_mix` 0.4-0.7.
3. `char_outline_color` very dark; `char_outline_mult` 1.0-1.3 (heavier for the player's fighter).
4. The model uses the shared ink palette (`data/ink_palette.json`); never add a material per mesh.
5. **SAVE**, **COPY JSON**, run `bash verify.sh`.

## After changing a look, a layout or the arena code: re-bake
Arenas are baked on the PC so the phone only loads them:

    godot --headless --path . -s res://tools/bake_arenas.gd

Commit `data/baked/` with the change. `verify.sh` fails while the bakes are stale. A look edited on
the phone re-paints there once, a few ms per frame, and is kept in `user://`.

## Known limits
- Painted shadows fall from props onto the floor and the boundary wall. They do not fall from one prop
  onto another, and each shadow is the prop's outline (convex), so concave shapes read as solid.
- Water is painted by the floor shader itself, over the floor paint. Never add a second surface for it.
- Fighters share the region's key light and shadow tint; their own look sets rim and outline only.
