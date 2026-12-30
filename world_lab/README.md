# Three worlds, one map (it began as the drowned nave)

The drowned country, 960 m across, drawn by hand and alive, for fights and wall running, and two gates in it that lead to the Planet of Light and the Planet of Dark. Everything is in this folder; no file of the game is changed.

## Play it (fish)

    cd ~/sasti-sparkling-zero; git fetch origin Pinkypoopoo-patch-1; test -d ~/.cache/ssz-work/nave; or git worktree add --detach ~/.cache/ssz-work/nave origin/Pinkypoopoo-patch-1; git -C ~/.cache/ssz-work/nave checkout -q --detach origin/Pinkypoopoo-patch-1; bash ~/.cache/ssz-work/nave/world_lab/play.sh

It is a second copy with its own save. The first start prepares pictures and sounds. In the game: F5 the next place, F6 sliders, F7 measures what each part costs (also written to
`~/ssz-nave-cost.txt`), F8 a giant spell where the rival stands, F9 heals the arena.
`play.sh place=3` starts at a place, `play.sh phone=1` shows the light version that phones get. `dragon=0` keeps the dragon peaceful, `worlds=0` leaves the two planets out.

## The three worlds

- `map.gd` has the gates: LIGHT_GATE and DARK_GATE stand in the drowned country, each with a line of light over it that is seen from afar. Through the ring one sees the
  other world; whoever walks through it is there, his rival comes with him, and an ink iris hides the change. The way back is the same ring.
- Each world is a `World` of its own at the same coordinates (`World.plan` middle, light, dark). Only one is awake; the others are hidden, stand still and have no walls. They share
  every shader, so the first step into a new world builds nothing. All three are made while loading: about 165 MB more for the graphics chip (cloud, light version: 523 to 687 MB).
- `planets.gd` builds the two planets, LOOKS in it has their sky, light and air. **Planet of Light**: an avenue of pillars, rows of kneeling figures, identical towers, halos,
  an enormous figure on a throne; behind the walls red wild fields where the statues lie that were thrown away. **Planet of Dark**: a shaft between giant walls, shelves,
  cables, lamps with pools of light, figures that bow to whoever comes, a flooded round under a ring with an eclipse. All of it is Claude's proposal.
- `guest.go_to(n)` goes to any start, also in another world. `guest.worlds` holds the three, `guest.world` the one that is awake.

## The dragon as a boss

VAURETH, THE CHAINED DEEP (name: Claude's proposal) keeps a drowned bell. Step on the round of stone in the lake (place "round") and it comes up (`boss.gd`). It bites, sweeps the stone with its
head, spits a jet of water (a pillar stops it for a while), dives and comes up elsewhere, and below half its health it leaps over the round and sends a wave one has to jump
over. Bite and sweep can be parried: then its head lies there for 4.6 s. Its head can be hit whenever it lies on the stone. Beaten, it lays down its head, the ring round its
neck breaks and the bell comes up and tolls. The game's own rival stands unseen in its head, so hits, health bar, parry and posture are the game's own; he gets his numbers
back afterwards. `boss.damage` makes it harder or softer.

## The country

Seventeen places to start from, two of them on the planets, two before the gates. The older ones (`map.gd` STARTS): the nave, the two stone guards in the lake, the aqueduct, the field of pillars, the drowned street (the best walls to run
on), the fallen giant, the great gate, the bell, the bones of a dragon (a way leads through the ribs), the hill of swords, the great stair out of the lake (one can climb
it, 30 m), the belfry. Between them meadow, water and paths, and everything can be walked. The names and figures are Claude's proposals.

- **How far things are drawn** was planned first: full stones only near the lens, whole squares of far stones as one mesh each, grass in rings that travel with the
  lens, ground in rings that get coarser, the horizon as three pictures. So the cost stays about the same wherever one stands.
- **The floor travels too**: nine pieces of 32 m round the player, shaped from the land. Craters are kept in a window of 192 m round the fight.
- **Walls** are solid for fighters and blasts, and they carry a wall run. Blasts and landing blows leave cracks in them (`world.chip`).
- **A rival left more than 62 m behind** comes down from the sky ahead of the player.
- **Herons and crows** are drawn feather by feather (`bird_mesh.gd`, `bird.gdshader`); herons go up in a wave when somebody comes near.
- **The dragon of the lake** (`beast.gd`, `beast_mesh.gd`) rises from the deep water beside the great stair or passes far away, every 35 to 90 seconds. It looks at the
  player, roars, and drags a ring and three torn chains. A giant spell near the deep calls it. `rise()`, `pass_by(degrees)`, `call_out()`.
- **Every chain ends at something**: towers, yokes, stones, rings. Bells hang on a yoke under a stone crown and carry a cast relief (`bell.gdshaderinc`).

## The light version for phones

On by itself on a phone. No light and no shadow pass: the moon's shadows are baked once into `art/shade.res`, the lake mirrors by calculation instead of reading the
screen, squares of stones are smaller, grass is thinner. In numbers: 0.25 to 0.63 million triangles in the old places, 0.57 at the bones, 0.73 at the swords (the first arena: 3.1 to 4.6 million, drawn
again for the shadows). The dragon, birds, bells and joints made a picture 6 to 20 % dearer on the cloud's software renderer; not measured on a phone. If stones move, bake again: `bake_shade.gd`, then `bake_shade.py`. For the planets add `plan=light` or `plan=dark`, also for `bake_land.gd`. Each `*_light.gdshader` is the phone's twin of the shader with that name.

What was too slow on the iQOO 12 (build 16a6fe1-7: 49 pictures a second at full sharpness, 16 ms on the graphics chip) and what was done, measured in the cloud only:
- Two sheets of the TARGET look copied the finished picture in every frame. `guest.gd` now shows them only for the drawing of a heavy hit and the flash of a
  great blast; the ink lines (`rush.gdshader`) and dark corners (`corners.gdshader`) are drawn without a copy. Both ways are shown once at the start.
- Sky, city, ground, water and stone skip work that cannot be seen; the rings of the city are cut along their drawing (`city_tops.gd`: run `count_tops.py`
  after `bake_city.gd`). `shots.gd only=pixels views=fight,guards,street` tells what each kind of drawing costs, part per picture and part per pixel.
- The floor of a crater took 50 ms in one picture, now 3 (`field.fine`). Looking for the old stage took 20 ms every 0.4 s, now under 1.
- `guest.warm_both()` runs the game's warm-up twice, with and without the screen copy, so that nothing is built at the first blow. Call it after `move_in()`.
- `samples=1` (or 0) as an option of `play.sh` smooths the edges with 2 instead of 4 looks per pixel. Not the default: nobody has judged it on a phone.

## The film

`film.gd` draws the calm film picture by picture, the shot with the fighters is `fight_shots.gd only=calm reel=1`, and `film_music.py` computes the music: no samples of
anybody's music, only our own notes and the CC0 sounds of `AUDIO.md`, so it may be posted anywhere.

## How it is drawn

- **Seven colours.** Every shader answers with a tone 0 (ink) to 5 (paper) on one ramp of six colours; the seventh is the red of the bell flowers. Air and
  shadow are other tones of the same ramp, never a grey laid over it. A new palette row in `world.gd` repaints the whole arena.
- **Lines are geometry.** Each edge of each stone carries the direction of its two faces. The graphics card shows it only where it is a real crease or the
  outline, as wide as a pen, in pixels. So a line is as sharp from 20 cm as from 200 m, and no filter runs over the picture.
- **Edges of light and shade** are cut one pixel wide at any distance; between them lie pen strokes that thin out in pairs when one walks away.
- **Water** (`water.gdshaderinc`): what lies under it is seen near the shore and sinks into dark tones where it is deep; drawn lines of light move over the ground, foam lies in broken
  lines at stones and shores, and two wave fields on the graphics card (one round the player, one for the lake) carry every ring, wake and splash. What rises out of it drags water up and lets it run off.
- **Far city**: built from the same kit, 20 million triangles, photographed once into three round tone pictures. At run time it costs three cylinders.
- **Softer world** (slider `soft`, 1 = Pumpkin's choice of 12-30, 0 = the heavy ink of before): pen lines end between 13 and 28 m, less hatching, tones closer together, a paler far city.
  The fighter keeps his full range (`colours()` is not touched), so he stands out. In the shaders it is called `hush`; the inked page stays hard, the Planet of Dark gets 0.6 of it and keeps its lamps lit.
- **No invisible walls** (Pumpkin's rule, 12-30). The country ends 480 m out in a visible edge: the sea falls into the abyss (`over_edge` in `field.gdshaderinc`, `falls` in `water.gdshaderinc`).
  Whoever goes over is brought back to the shallows behind closing ink (`guest.gd _edge`). Bodies take the shape that is drawn (`bodies` with `of`), so one can go through every window one sees through.
- **Meadow**: tufts in 8 m cells, three rings of detail, moving smoothly (slider wind_fps holds the drawings instead). One wind, one list of blows. Grass, plants, water rings, animals and
  sound all read that same list, so everything answers to one hit, and nothing has to be sent online.

## What the fight tells it

    world.hit(at, push, strength, radius)   0.3 a jab, 1 the heaviest, up to 2 a giant spell
    world.dash(from, to, strength)
    world.stand(who, soles, reach)          every picture, up to four
    world.lamp(slot, at, reach, core, edge) the light of a blast, every picture, up to four; reach 0 = out
    world.chip(at, normal, strength, way)   cracks in a wall where a blast or a body lands
    world.built_on(p, room)                 is there a stone within room metres?
    world.unshade(stone)                    a stone fell: its baked shadow goes too
    world.page()                            the arena as an inked page for a moment (comes by itself with the first giant spell of a round)
    world.heal()                            whole ground again; guest.gd calls it when a new duel starts
    world.tune(slider, value)

From 0.75 the ground breaks, from 0.85 a pillar within reach falls (with the ribs that rested on it), from 1.2 there is a crater. The ground is full of water:
a crater fills from its deepest place within about nine seconds. Stones, stumps, mown grass and craters stay until `heal()`.

What `guest.gd` adds to the running game, without touching its files:

- **The floor is the land.** A height map takes the place of the flat floor and follows every crater, so one steps down into it and wades. The game holds the
  rival's body at one height, so only his picture is seated on the land.
- **A blast that misses** mows a lane, throws its light on the grass, breaks the first pillar in its way and tears the ground where it ends.
- **A blast's light is drawn**: two hard colours on grass, plants, ground and stone. The game's flat disc of light is hidden, it was cut to pieces by the grass.
- **Nothing blurs and nothing breaks into dots**: the game's rush blur and its outline from the depth picture are off here; the fighters keep their pen line.
- **The picture of a heavy hit** covers everything: water and fish, which are drawn after it, are hidden while it stands.

## Files

`world.gd` puts it together · `kit.gd`, `ink_mesh.gd` stones and their lines · `field.gd` height, grass, scars · `leaf_mesh.gd`, `plants.gd` · `life.gd` animals ·
`broken.gd` what breaks · `sound.gd`, `build_sound.py`, `AUDIO.md` sound and licences · `bake_city.gd` the horizon · `map.gd`, `places.gd` where
everything stands · `yard.gd` near and far stones · `flock.gd`, `bird_mesh.gd` birds · `beast.gd`, `beast_mesh.gd` the dragon, `boss.gd` its fight · `planets.gd`, `gate.gd` the other worlds and the way there · `guest.gd`, `bridge.gd` put the running game
into it · `play.gd`, `play.sh` play and measure · `shots.gd`, `fight_shots.gd` stills and films (reel=1) · `soak.gd` a long fight nobody watches.

## Known limits

- The first arena ran at only 6 to 10 pictures a second on an iQOO 12. The light version ran at 49 at full sharpness and at 59 at 75 % (12-29). What was changed after that is not measured on a phone yet.
- Nobody has heard the sound. Movement was checked in films drawn picture by picture, not by playing.
- The rival's body stays at its old height while his picture stands in the crater (at most 0.85 m apart).
- One stands at most 0.85 m deep. Where many craters lie on each other the hole is deeper than that, and until the water is in, a fighter stands above its bottom.
- Walls, pillars and towers stop a fighter; loose stones do not. Pillars and the guards' feet are too round to run up from the ground (the game's own rule).
