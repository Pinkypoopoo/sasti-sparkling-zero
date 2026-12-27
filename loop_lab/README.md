# loop_lab: the loop boss

A playable test of one boss. He stabs you, lifts you on his sword, his bell tolls, and you wake in the same arena beside your old body. Bodies stay and pile up. Only his death ends it.

    godot --path . res://loop_lab/loop.tscn              # as your game is set
    godot --path . res://loop_lab/loop.tscn -- tier=4    # TARGET look (0 = LOW .. 4 = TARGET)

Your normal controls. New keys: **G** does what the line on the screen says, **C** play dead (opens after 4 deaths), **F2** list of ideas and numbers, **R** again (after the end, or while F2 is open). Any key skips the death scene. Nothing is saved.

## The boss (original, a draft)
The Tollkeeper. His head is a cracked bell; the light in the crack is his only eye and flares before every blow. Every life he takes is one glowing stroke on his blade, and heals 30 % of what you took from him.

Lore reason (a proposal, not decided): he collects tolls. Who dies to him is rung back, because a dead man cannot pay twice. The bodies are the receipts.

## How it grows
| Deaths | Opens (each one is a switch in F2) |
|---|---|
| 0 | just him and you |
| 1 | your blades stay in your old body, pull them out |
| 2 | he picks your bodies up and throws them |
| 3 | lift a body as a shield (takes one blow), then hurl it at him |
| 4 | lie down among your bodies: he takes the wrong one, shakes it, listens. Hit him then for double |

## Files
- `loop_lab.gd` the flow: fight, death, waking, end; every number is in `rules`
- `keeper.gd` his mind and weight, `keeper_moves.gd` his moves as drawings, `keeper_body.gd` his mesh and skeleton
- `pile.gd` the bodies, `old_body.gd` the newest one in full detail, `bodies_varkhen.res` the light ones (made by `bake_bodies.gd`)
- `hud.gd` lids, tally, F2 list; `bell.gd` the bell, made from tones, no recording
- `loop_test.gd` plays it without a screen (`mode=stand|fight|ideas|reach|cost`), `loop_film.gd` pictures, film, cost of drawing

He sits on the game's own rival (`combat.primary_rival()`), so your blows, posture, parry and dash are the real ones. No file outside this folder is changed.

## What the pile costs (cloud, 1280x720, everything in view; counts are exact, milliseconds are from the cloud's processor)
| Bodies | TARGET draw calls / triangles | LOW draw calls / triangles |
|---|---|---|
| 0 | 41 / 220 k | 29 / 80 k |
| 10 | 48 / 335 k | 33 / 107 k |
| 40 | 46 / 457 k | 30 / 186 k |
| 160 | 47 / 833 k | like 40: LOW draws only the nearest 40 |

The newest body in full detail costs 179 k triangles on TARGET and 51 k on LOW. ULTRA and TARGET keep it, the lower tiers swap it for a light one once it lies still. Physics: 40 bodies falling add about 0.2 ms, lying ones sleep. Not measured: frames per second on a real phone.

## Known limits
- Only Varkhen has baked bodies. Another fighter needs a run of `bake_bodies.gd`.
- You walk through bodies; only a dash and his blade push them.
- Bodies are stiff once they lie (one box pair each), no ragdoll.
