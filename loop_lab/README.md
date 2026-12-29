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
- `pile.gd` the bodies, `old_body.gd` the newest one in full detail, `bodies_varkhen*.res` the light ones (made by `bake_bodies.gd`)
- `hud.gd` lids, tally, F2 list; `bell.gd` the bell, made from tones, no recording
- `loop_jank.gd` measures how he moves, every picture: jerks, limbs too short, blade in the ground or in himself
- `loop_test.gd` plays it without a screen (`mode=stand|fight|ideas|reach|cost`), `loop_film.gd` pictures (`mode=strip` one sheet per move), film (`mode=show` all moves in a row), cost of drawing

He sits on the game's own rival (`combat.primary_rival()`), so your blows, posture, parry and dash are the real ones. No file outside this folder is changed.

## How he moves
A move is a row of drawings with seconds, but he never stops at one: every part runs through its drawings on a smooth line and starts with the speed it already had, so one move flows into the next.
- `LEAD`: hips first, then chest, hands, sword last. A parry or a stagger runs the other way, from the blade into him.
- `feet`: his own steps in a move. Otherwise a sole stays where it stands until he must step; he sinks into a wide step and his heel comes up behind. A foot in the air stays within reach of his hip, also in the 3.4 m lunge.
- Walking has no clip: the pelvis, the shoulders and the free arm follow from where his feet are, and the bell looks at you before he turns.
- The ground stops the blade (`dig` lets it in), an elbow can't flip over, blows bend the chest first and the bell later.
- `smear` is the flat crescent a fast blade leaves, only in a blow.

Measured with `loop_jank.gd only=fight seed=1`, `2` and `3` (25 s of a test fight each): 178, 77 and 179 jerks before; 45, 12 and 49 now. Most of the rest are 8 to 9 cm where a foot lands while he runs; the biggest are inside a blow
(the slam stopping in the ground 44 cm, the arms in the lunge 47 cm). Before: elbows flipped by up to 139 cm in one picture, the point went 181 cm under the floor, the feet came 144 cm off his legs in the lunge. Now 0, 0 and, in the one
of the fights measured where he turns fastest, 14 cm for a moment. One seed is not enough: the first one tried hid the worst lunge. Hit times, reach and damage are as before, except that the back of his hand also reaches somebody 2 m away.

## What the pile costs (cloud, 1280x720; counts are exact, milliseconds are from the cloud's processor)
Triangles the bodies add to the picture, before and after the third mesh and leaving out what the lens cannot see:

| Bodies | LOW, whole heap seen from 11 m | LOW, standing at it (5 m) | TARGET, 11 m | TARGET, 5 m |
|---|---|---|---|---|
| 10 | 27 k, now 4 k | 26 k, now 42 k (the two nearest are finer now) | 115 k, now 5 k | 115 k, now 54 k |
| 40 | 106 k, now 21 k | 106 k, now 61 k | 237 k, now 25 k | 234 k, now 175 k |
| 160 (LOW draws the nearest 40) | not measured before, now 67 k | 89 k, now 52 k | 613 k, now 174 k | 606 k, now 211 k |

Up to 10 more draw calls, placing 40 bodies takes about 0.2 ms. Without any body the picture has 80 k (LOW) and 220 k (TARGET) triangles from 11 m.
Three meshes: about 2600 triangles within 5 m, 800 within 9 m, 400 without an ink line beyond (blades in the ground: 324, then about 70). The newest body is the full fighter (179 k on TARGET, 51 k on LOW)
while he hangs and falls; lying, it becomes a light one, on ULTRA and TARGET only when seen from more than 8 m. Two sets, because TARGET has a Varkhen of its own:
`bodies_varkhen.res` and `bodies_varkhen_light.res`. Physics: 40 bodies falling add about 0.2 ms, lying ones sleep. Not measured: frames per second on a real phone.

## Known limits
- Only Varkhen has baked bodies. Another fighter needs a run of `bake_bodies.gd`.
- You walk through bodies; only a dash and his blade push them.
- Bodies are stiff once they lie (one box pair each), no ragdoll.
