# The drowned nave

A test arena that looks drawn by hand and is alive. Everything is in this folder; no file of the game is changed. Branch `sprite-lab`.

## Play it (fish)

    cd ~/sasti-sparkling-zero; git fetch origin sprite-lab; git worktree add --detach ~/.cache/ssz-work/nave origin/sprite-lab; bash ~/.cache/ssz-work/nave/world_lab/play.sh

It is a second copy with its own save. The first start prepares pictures and sounds. In the game: F6 sliders, F7 measures what each part costs (also written to
`~/ssz-nave-cost.txt`), F8 a giant spell where the rival stands, F9 heals the arena.

## How it is drawn

- **Seven colours.** Every shader answers with a tone 0 (ink) to 5 (paper) on one ramp of six colours; the seventh is the red of the bell flowers. Air and
  shadow are other tones of the same ramp, never a grey laid over it. A new palette row in `world.gd` repaints the whole arena.
- **Lines are geometry.** Each edge of each stone carries the direction of its two faces. The graphics card shows it only where it is a real crease or the
  outline, as wide as a pen, in pixels. So a line is as sharp from 20 cm as from 200 m, and no filter runs over the picture.
- **Edges of light and shade** are cut one pixel wide at any distance; between them lie pen strokes that thin out in pairs when one walks away.
- **Far city**: built from the same kit, 20 million triangles, photographed once into three round tone pictures. At run time it costs three cylinders.
- **Meadow**: tufts in 8 m cells, three rings of detail, moving smoothly (slider wind_fps holds the drawings instead). One wind, one list of blows. Grass, plants, water rings, animals and
  sound all read that same list, so everything answers to one hit, and nothing has to be sent online.

## What the fight tells it

    world.hit(at, push, strength, radius)   0.3 a jab, 1 the heaviest, up to 2 a giant spell
    world.dash(from, to, strength)
    world.stand(who, soles, reach)          every picture, up to four
    world.lamp(slot, at, reach, core, edge) the light of a blast, every picture, up to four; reach 0 = out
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
- **The edge** at 38 m is the fallen chain of the bell, lying in a ring.

## Files

`world.gd` puts it together · `kit.gd`, `ink_mesh.gd` stones and their lines · `field.gd` height, grass, scars · `leaf_mesh.gd`, `plants.gd` · `life.gd` animals ·
`broken.gd` what breaks · `sound.gd`, `build_sound.py`, `AUDIO.md` sound and licences · `bake_city.gd` the horizon · `guest.gd`, `bridge.gd` put the running game
into it · `play.gd`, `play.sh` play and measure · `shots.gd`, `fight_shots.gd` stills and films (reel=1) · `soak.gd` a long fight nobody watches.

## Known limits

- The cost on a real graphics card is not measured yet: only draw calls and triangles are known. F7 measures it.
- Nobody has heard the sound. Movement was checked in films drawn picture by picture, not by playing.
- The rival's body stays at its old height while his picture stands in the crater (at most 0.85 m apart).
- One stands at most 0.85 m deep. Where many craters lie on each other the hole is deeper than that, and until the water is in, a fighter stands above its bottom.
- Pillars and side walls stop a fighter; loose stones do not.
