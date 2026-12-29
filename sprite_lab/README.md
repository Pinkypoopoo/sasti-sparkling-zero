# sprite_lab: can the fighters look drawn?

A test, in the game since 2026-12-29. Only this folder belongs to it. The game loads one thing from here: `look4.gd`, behind a switch: `look4` = everywhere (off by default), `look4_land` = in the living drawn map (on by default).

**Result:** keep the 3D body and draw it the Guilty Gear way (`gear`), with rubber stretch and smooth motion. Pictures from fixed directions jump, blur close up and weigh gigabytes.

| File | What |
|---|---|
| `sheet.gdshader` | **How he is coloured (29 Dec):** one light and one shadow colour per material, both chosen (`SHEET` in `gear.gd`), no texture, drawn folds and chest lines, two brush marks on the plate, a thin ribbon of light from behind |
| `sheet_ink.gdshader` | The pen: thin inner line, thick outer line; as wide as on paper, never under 1.5 pixels |
| `card.gd` | Stands him in the world like a drawing: near parts no longer swell (`look4_flat`), and the same drawing may be held while the lens walks round (`look4_hold`, degrees) |
| `hair.gd` | **His hair as drawn tufts (29 Dec, afternoon):** 39 flat strips on soft joints, one draw. Every tuft is laid out anew for the angle he is seen from and is never foreshortened (`LIE`): a crown from the front, swept back from the side, and one drawing bends into the next. The solid hair is pressed onto the skull as the dark ground. `look4_tufts` 0 = solid hair with 14 loose locks. The same strips are the coat's long torn tails for dash, heavy blows and throws (`TAILS`) |
| `shapes.gd` | Another shape for a move, there at once and gone at once (`MOVES`): claws for a grab, big head and helpless hands when he is struck, bigger fist or boot in a blow and bigger still when it comes at the lens, a smear in the colours of his arm, the expression overdrawn. Picture only: the bones the fight measures with stay |
| `gear.gd`, `gear.gdshader` | `gear`: the 3D body with smoothed normals, chosen shadow colours, its own key light, hero build, drawn chest lines. `dress(model)`, `light(eye, model)` every frame, `undress()` |
| `look4.gd` | **The switch in the game** (`look4`, `look4_land`; Settings, FIGHTERS: DRAWN IN DRAWN MAP / DRAWN / TODAY, TARGET only). Dresses both fighters, plain build in first person, drawn blades and gore stains included; `look4_timing` 0 to 1. Off gives everything back |
| `angles.gd` | The face that changes shape with the lens: 8 places of the head and some numbers of the drawn face, mixed from the front, 45, 90 degrees, above and below. `look4_favour`: the head lingers at front, three-quarter and profile and passes quickly in between |
| `timing.gd` | Takes frozen holds out of the clips: a little past the pose, back, slowly on. Never before the contact, never the feet |
| `flesh.gd`, `flesh.gdshaderinc` | **His body in a fight (29 Dec, night):** biceps, thighs and calves swell when the joint closes and spring back a little too far, with the lines a pen would give them (`look4_flex`). Sleeve, trousers and hem tear in three steps at 72, 45 and 20 % health (`look4_tear`, never at gore CLEAN). A heavy blow cuts cloth and dents plate, with blood from gore BLOOD on; in 35 s the cut is a scar: a ridge with a light side, its own shadow and three stitch creases. The scar on his face is drawn the same way, only in the copy of the face's shader he wears |
| `fit.gd` | He takes the colours of a drawn arena: every colour of his sheet moves to the arena's at the same lightness, strong ones (red hem, blades) stay; hatching at the edge of the shadows (`look4_fit`) |
| `stack.gd` | An experiment, not in the game: the whole fighter as a stack of flat slices, skinned to his skeleton (`viewer.gd stack=coarse`, `middle`, `fine`). Coarse = a pixel figure; fine (1,125 slices, about 901,000 triangles against 66,277) = the drawn look again at many times the price |
| `world_shots.gd` | The same views of him in the living map in every look: `look=today`, `drawn`, `coarse`, `middle`, `fine`; `health=0.2 gore=0.65` after a fight; `reel=1` film |
| `look4_test.gd` | 9 seconds without a window: on, off, first person, blades, another rival, another tier, nothing left behind |
| `warm.gd` | All the look puts on later (other view, blades, hair, smear), drawn once behind the loading curtain. A new shader of this folder that is not on the stage from the start belongs in here |
| `first_use.gd` | Proof of that, about a minute with a picture: counts what is still built for the first time in a fight. Right is 0 (without `warm.gd`: 6) |
| `rubber.gd` | Stretch and squash in the vertex shader; the skeleton stays as it is. `play("heavy", place, way)`, `tick(delta)` |
| `sprite_body.gd` | Shows any fighter as SOLID (3D), SPRITE (fixed set of pictures) or DRAWN (hidden 3D body, photographed once per drawing, redrawn as ink) |
| `draw_look.gdshader` | The redrawing: flat brush shapes, uneven ink, living line, a blow that bends the drawing |
| `picture.gdshader` | The flat picture in the arena |
| `make_sheets.gd`, `sheets.json` | A colour sheet for every other fighter, read from the picture on his model: the light colour cleaned a little, the shadow moved towards violet. Run it again after a fighter changes |
| `lab.gd` | The test scene: Varkhen in the real Gothic Eclipse on TARGET; stills, counts, milliseconds |
| `viewer.gd` | A look at `gear` in seconds, without the game |
| `weigh.py` | What a set of baked pictures weighs |
| `ai/` | Three neighbouring views of the head, input for a test of AI redrawing (not run yet) |

Run (fish; bash needs `$(mktemp -d)`):

    env XDG_DATA_HOME=(mktemp -d) godot --path . --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/lab.gd -- /tmp/lab do=fight,close,fpp modes=0,1,2,3

**Motion (Pumpkin, 29 Dec: keep both):** Settings, MOTION. SMOOTH = `motion_fps` 60, `look4_hold` 0, `look4_timing` 1 (standard). HELD = 24, 15, 0.

`do=shot` is the measuring stick, ten seconds that are always the same (`part=circle,dash,blows,face`, `every=`, `hold=`, `flat=`, `fps=`). `do=leave` films the way out of his eyes and back in.

`do=` fight, close, body, orbit, punch, dash, smash, steps, film, attach, layers, bake, fpp, cost, bench, heads, switch, circle, moves. With `modes=0 look4=1` the switch of the game is on. `modes=` 0 3d, 1 sprite, 2 drawn, 3 gear, 4 gearpen.

Measured (cloud, no graphics chip: counts and pictures, no milliseconds):

- Orbit of 45 degrees in steps of 1.5: 3D and gear 0 jumps, sprites 1 jump (8 directions) or 2 (16 directions).
- 1050 drawings x 48 pictures = 50,400 pictures, 1.4 to 3.2 GB of graphics memory per fighter; at 60 poses a second 4.8 to 10.7 GB.
- Main picture: 26 calls and 246,640 triangles in 3D and in gear; 17 calls and 22,932 triangles with flat fighters, plus 7 calls and 178,663 triangles per photograph.
- Hand poses in 60 frames: idle 11 stepped, 58 smooth; heavy 14 stepped, 44 smooth.
- Head as four flat drawings: good at 0 to 10 degrees, broken from 20.

Traps: the lines for the bends go into copies of shaders (`gear.gd` `taught()`), never into a shader that is on the stage, and `RenderingServer.render_loop_enabled` stays on: with it off Godot 4.7 waited for ever when new materials came. **Never write `shader.code` of a shader that is on the stage:** Godot 4.7 (Mobile) can then freeze for ever (seen in about 1 start in 12; a tiny scene froze 5 times out of 5). Use `shader_swap.gd` `write()`, which empties the shader first. All 16 per-instance shader values are used. New clothes cost about 0.9 s of arithmetic per build, done once beside the game in `prepare()`.
