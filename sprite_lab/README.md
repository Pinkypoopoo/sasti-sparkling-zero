# sprite_lab: can the fighters look drawn?

A test on its own branch (`sprite-lab`, from `Pinkypoopoo-patch-1` d64e29f). Only this folder belongs to it; nothing here is loaded by the game itself.

**Result:** keep the 3D body and draw it the Guilty Gear way (`gear`), with rubber stretch and smooth motion. Pictures from fixed directions jump, blur close up and weigh gigabytes.

| File | What |
|---|---|
| `gear.gd`, `gear.gdshader` | `gear`: the 3D body with smoothed normals, chosen shadow colours, its own key light, hero build, drawn chest lines. `dress(model)`, `light(eye, model)` every frame, `undress()` |
| `rubber.gd` | Stretch and squash in the vertex shader; the skeleton stays as it is. `play("heavy", place, way)`, `tick(delta)` |
| `sprite_body.gd` | Shows any fighter as SOLID (3D), SPRITE (fixed set of pictures) or DRAWN (hidden 3D body, photographed once per drawing, redrawn as ink) |
| `draw_look.gdshader` | The redrawing: flat brush shapes, uneven ink, living line, a blow that bends the drawing |
| `picture.gdshader` | The flat picture in the arena |
| `lab.gd` | The test scene: Varkhen in the real Gothic Eclipse on TARGET; stills, counts, milliseconds |
| `viewer.gd` | A look at `gear` in seconds, without the game |
| `weigh.py` | What a set of baked pictures weighs |
| `ai/` | Three neighbouring views of the head, input for a test of AI redrawing (not run yet) |

Run (fish; bash needs `$(mktemp -d)`):

    env XDG_DATA_HOME=(mktemp -d) godot --path . --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/lab.gd -- /tmp/lab do=fight,close,fpp modes=0,1,2,3

`do=` fight, close, body, orbit, punch, dash, smash, steps, film, attach, layers, bake, fpp, cost, bench. `modes=` 0 3d, 1 sprite, 2 drawn, 3 gear, 4 gearpen.

Measured (cloud, no graphics chip: counts and pictures, no milliseconds):

- Orbit of 45 degrees in steps of 1.5: 3D and gear 0 jumps, sprites 1 jump (8 directions) or 2 (16 directions).
- 1050 drawings x 48 pictures = 50,400 pictures, 1.4 to 3.2 GB of graphics memory per fighter; at 60 poses a second 4.8 to 10.7 GB.
- Main picture: 26 calls and 246,640 triangles in 3D and in gear; 17 calls and 22,932 triangles with flat fighters, plus 7 calls and 178,663 triangles per photograph.
- Hand poses in 60 frames: idle 11 stepped, 58 smooth; heavy 14 stepped, 44 smooth.
- Head as four flat drawings: good at 0 to 10 degrees, broken from 20.
