# sprite_lab: can the fighters look drawn?

A test on its own branch (`sprite-lab`, from `Pinkypoopoo-patch-1` d64e29f). Only this folder is new; no file of the game is changed, nothing here is loaded by the game itself.

| File | What |
|---|---|
| `sprite_body.gd` | Shows any fighter as SOLID (3D), SPRITE (fixed set of pictures) or DRAWN (hidden 3D body, photographed once per drawing, redrawn as ink) |
| `draw_look.gdshader` | The redrawing: flat brush shapes, uneven ink, living line, a blow that bends the drawing |
| `picture.gdshader` | The flat picture in the arena |
| `lab.gd` | The test scene: Varkhen in the real Gothic Eclipse on TARGET; stills and counts |

Run (fish or bash):

    env XDG_DATA_HOME=(mktemp -d) godot --path . --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/lab.gd -- /tmp/lab do=fight,close,punch,fpp,cost
