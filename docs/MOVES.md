# Movement (block "MOVE LIKE ANIME", 2026-12-26)

Varkhen on the TARGET tier only. Nothing here reaches another fighter or a lower tier before the user says yes.

## What was there, and what was wrong with it (A1)

Every move and the changes between them were filmed at 60 pictures a second and measured on the skeleton (`tools/move_film.gd`, `tools/anim_audit.gd`, limits in `pose_limits.gd`).
Before: 239 findings over 26 moves. The causes:

| What was seen | Where | Cause |
|---|---|---|
| knee twisted 81 deg too far, arm across the head in the first pictures of a dash | all four dashes | every dash began with the wind-up of the shoulder blow, whichever way he went |
| forearm and wrist in the head, shoulder wrung to 133-177 deg | light 1, light 2, parry, dash | the key poses were solved on another skeleton (the demo fighter's) and carried over as turns; the arms and legs of both differ |
| fists and wrists 3-5 cm in the belly | walk, run, win | the same |
| feet slide 0.3-1.7 m in a clip, sink up to 21 cm into the floor | 13 of 22 clips | the clips blended the turns of the joints, so a foot was wherever hip and knee happened to put it |
| a guard flashes up before every blow | light, heavy | a finger on ATK is a guard until it lifts, and the guard was drawn at once |
| snap back to the stance | after a hit, a parry, a fall | the end of a hit stun started the idle clip without a transition |
| parry, riposte and the combined cast were a side slash | parry, cast | those clips never existed in the file the game takes them from; it fell back without a word |
| the energy ball of the combined blast sat BEHIND his back | cast | the hands were sent ahead along -Z; converted models look along +Z. **Every converted fighter has this** |
| arms spin like a propeller | knocked down, beaten | the "rag doll" wrote sine waves into the arms, the spine and the head |
| no jump, no landing, no getting up, no braking | jump, fall, dash | he stood or ran in the air; there were no such clips |
| the coat jumps up while he stands still | stance | the leg pushed the cloth out and the push stayed in it as speed: it bounced six times a second for ever |

## How it works now

- `varkhen_moves.gd`: his key drawings, 37 clips, each with a first-person sister. Original, hand-keyed; no motion file from anybody.
- `pose_solver.gd` solves a drawing on HIS skeleton: feet by the ball of the foot, arms with a bend left in them, the shoulder blade goes with the arm, a wrung upper arm shares with the elbow, a hand that would lie in his body is pushed out.
- `tools/bake_moves.gd` writes `models/moves/target_varkhen.res` and stops on a broken limit. `tools/pose_sheet.gd` draws the clips under a plain light.
- `target_body.gd` (in the game): the difference to the last move melts away over a few drawings; a standing foot keeps its spot and takes a step when the body leaves it; chest, neck and head turn to the rival; finger shapes.
- `target_moves.gd` picks the clip when he is not striking. Damage, reach, wind-up and recovery times are unchanged.
- First person: the lens stands at his real eye height, forearms and hands are drawn, plates and blades are not.
- Sliders (Tab 8): `target_blend`, `target_feet`, `target_step_lift`, `target_face_rival`, `target_guard_wait_s`, `target_taunt_s`, `target_tired_share`, `target_fpp_cut`, `target_fpp_hands`.
- Gate [37] `moves_test.gd`: 720 drawings and 273 changes from one move into another; fails when a joint passes its limit, a hand enters the body, a standing foot moves or the coat jumps.

## The other fighters (A5, list only, nothing changed)

Measured with `tools/anim_audit.gd` on HIGH. Numbers = clips with the finding.

| Fighter | clean clips | foot slides | hand or elbow in the body | foot in the floor | joints past their limit |
|---|---|---|---|---|---|
| Neris | 4 of 22 | 13 | 8 | - | wrist twist 2, shoulder twist 2, elbow 1 |
| Zevrik | 3 of 22 | 18 | 5 | 8 | shoulder back 7, shoulder twist 4, knee 3, neck 3, thigh 2 |
| Dromak | 4 of 22 | 17 | 5 | 4 | neck 3, thigh 1, shoulder twist 1, elbow 1 |
| Ilyth | 1 of 22 | 17 | 5 | 2 | wrist twist 13, shoulder twist 2, knee 1 |
| Othren | 0 of 22 | 18 | 12 | 6 | wrist twist 20, shoulder twist 3, knee 2 |
| Saevra | 2 of 22 | 18 | 5 | 2 | neck 3, shoulder twist 2, knee 1 |
| Kharzul | 0 of 22 | 18 | 10 | 9 | knee turned out 17 (also standing) |
| Rhaziel | 3 of 22 | 17 | 6 | 3 | shoulder twist 3, elbow 2 |
| Maelith | 0 of 22 | 18 | 11 | - | shoulder twist 19 (also standing) |
| Ismere | 6 of 22 | 14 | 4 | 2 | knee 3, shoulder twist 2 |
| Void Wanderer | 2 of 18 | 13 | 9 | - | shoulder twist 7, elbow 3 |
| Gilded Veil | 0 of 13 | 13 | 7 | - | shoulder twist 7 |
| Ink-Vein Oni | 0 of 13 | 13 | 10 | - | shoulder twist 7 |
| Eclipse Sovereign | 0 of 13 | 13 | 10 | - | shoulder twist 7 |

All of them share: no parry, riposte or combined-cast clip on the converted models, no jump, landing, braking or getting up, and (converted ones) the ball behind the back.

## Item C: his moves

- String: jab, rising uppercut (both go into the air), overhead hammer from the air down to the floor; heavy hook, guard, parry, two hurts, knock-down, getting up, taunt, tired stance, win, lose. 42 clips (`varkhen_moves.gd`).
- `target_smear.gd`: one brush stroke of the fist on the contact drawing (sliders `target_smear`, `target_smear_width`); the hit pose is held, the recovery comes back through the hips.
- Neck: what looking at the rival bends too far goes back (`target_body.gd`).
- Films from the side, in third and in first person, 26 moves each: one finding left that is not the speed of a blow (left fist 3.5 cm into the padding of the hip while he runs).

## Blows that touch (FEEL FIRST, item 2)

Measured with `tools/hit_table.gd`: centimetres between the front of the fist and the rival's skin on the drawing that lands (minus = in the armour). "misses" = it does not count.

| Blow | near 1.2 m, before | after | middle 2.2 m, before | after | far 3.0 m, before | after | 5 m, before | after |
|---|---|---|---|---|---|---|---|---|
| light 1 | 11 | -8 | 45 | -8 | 105 | misses | HIT at 302 | misses |
| light 2 (uppercut) | 66 | 8 | 115 | 7 | 163 | misses | HIT at 358 | misses |
| light 3 (hammer) | 7 | -3 | 75 | -3 | 130 | -3 | HIT at 269 | misses |
| swipe | 7 | -8 | 34 | -7 | 103 | -8 | HIT at 288 | misses |
| swipe up | 8 | -6 | 39 | -6 | 99 | -6 | HIT at 284 | misses |
| heavy | 51 | -7 | 89 | -7 | 137 | -7 | HIT at 269 | misses |
| feint (elbow) | not measured | -4 | not measured | -4 | not measured | -4 | not measured | misses |
| riposte | 26 | 4 | 120 | 3 | | | | |

- Cause: a blow counted for every rival within 5.2 m, the step in was 0.3 to 1.1 m, and an unhit body never moved: only a parry showed a recoil.
- `strike_reach.gd`: the reach of each drawing is measured on the fighter; the step in is at most 1.4 m (light), 1.9 (swipe), 2.3 (heavy), times the fighter's own reach number; without a lock he turns to a rival within 50 degrees; out of reach he steps 0.6 m and misses.
- `target_body.gd` `_touch`: the arm finds the last hand's breadth over two drawings (Varkhen only). `body_touch.gd` knows where a body is.
- The rival bends and recoils in the tick of the blow, away from it: straight for a jab, sideways for the hook, up for the uppercut, folding for the hammer. After the uppercut both stay at one height, so the hammer finds him.
- The rival's own blow counts at 1.4 m from body to body (it was 4.2 m); his lunge has to bring him there.
- Linked: the phone that is hit allows 1.45 m plus 1.2 m for what one of them walks while the packets travel (it was 5.7 m).
- Open: the other fighters step and miss by the same rule, but their fists stop 10 to 95 cm short of the skin (Kharzul measured); the arm that finds the body is for Varkhen only until the user says yes.

## Held blasts (item D)

Measured by `blast_test.gd` against a rival 5 m away. ki = one thumb on WEAVE, cast = both thumbs (magic and fist together).

| | held | strength | mana | damage | lands after letting go |
|---|---|---|---|---|---|
| ki | tap | 0 | 10 | 45 | 0.08 s |
| ki | 0.72 s | 1 | 24 | 90 | 0.10 s |
| ki | 1.28 s | 2 | 37 | 150 | 0.08 s |
| ki | 1.63 s and more | 3 | 45 | 230 | 0.08 s |
| cast | 0.38 s | 0 | 24 | 70 | 0.20 s |
| cast | 0.85 s | 1 | 35 | 130 | 0.18 s |
| cast | 1.52 s | 2 | 52 | 210 | 0.17 s |
| cast | 1.94 s and more | 3 | 58 | 320 | 0.17 s |

- `ki_charge.gd` has the rules, the numbers stand in `data/fighter_stats.json` (`blast`), which both phones of a linked match compare. One second past the full strength it leaves by itself; so it does when the mana is gone. A hit or a dash takes it from him and what was paid is lost; a raised guard too.
- `varkhen_blasts.gd`: 14 clips: start and gather, a hold for each strength, strain, throw or fist through the ball, recoil, recovery, broken off. The stance sinks up to 3 cm more and shakes, coat and hair lift, the floor cracks and stones rise with each strength, sound, vibration and face follow.
- In a linked match the ki blasts hurt now; before, only the runic spells crossed the wire. The other phone sees him gather.
- Third person looks past his shoulder while he gathers, first person shows the ball between his hands (it showed none).

## Pose loop (2026-12-26, Varkhen on TARGET)

Five rounds. Every round: same moves, same camera, key drawings also as plain black shapes (`tools/shape_sheet.gd`). Scores are Claude's own, given by eye from stills
(silhouette, weight, rhythm, impact, appeal; the mean). The first column is the user's rating. A dash = not changed in that round.

| move | user | 1 | 2 | 3 | 4 | 5 | what changed |
|---|---|---|---|---|---|---|---|
| idle | 3.5 | 6.5 | - | - | - | 6.5 | low and wide, weight on the back leg, both elbows clear of the coat |
| guard | 3.5 | 5 | 6.5 | - | - | 6.5 | both forearms up and wide outside the shoulders |
| tired | 3.5 | 6.5 | - | - | - | 6.5 | bent over, a hand on the knee, one arm hanging |
| hurt, light | 3.5 | 5 | 5 | 7 | - | 7 | spine whips, head snaps, back foot slips; two mirrored ones instead of one that looked tired |
| hurt, heavy | 3.5 | 5.5 | - | - | - | 5.5 | wider stagger; the fold itself still looks like "tired" from behind |
| light combo | 6.5 | 6.5 | 6.5 | 7 | - | 7 | jab along the line of the shoulders, uppercut with the fist outside the outline |
| heavy | 5.5 | 5.5 | 7 | - | - | 7 | fist farther behind him, back leg higher |
| parry | 5.5 | 5.5 | 6.5 | - | - | 6.5 | knock, then a dead stop of five drawings |
| jump | 4.5 | 5 | 5.5 | - | - | 6 | one line from toe to fist; dust, jolt and vibration on landing |
| knockdown | 3 | 3.5 | 5 | 5 | 7 | 7 | crack and dust, whole body in the picture, slower get-up over the knee |
| run | 6 | 6 | - | - | - | 6 | not worked on |
| first person | 3.5 | 6 | - | 6 | 7 | 7 | hits tilt the view, a fall takes the eyes to the floor, the parrying arm is beside the rival |

- No move reached 8, so the loop ended on its fifth round. Weakest three: heavy hurt 5.5, run 6, jump 6.
- The rival answers with the part that was struck (`target_flinch.gd`): head for a jab, chin for the uppercut, side for a hook, the whole back for the hammer, which lays him on the floor.
- Reach, damage and contact drawings are the same: the hit table shows the same hits and misses at every distance; the second light blow touches now (it stopped 8 cm short).
- Slider `fpp_feel` (0 = the view never moves with a hit).

### Pose loop 2 (2026-12-26, afternoon), three rounds

Same way of scoring: Claude's own, by eye. Black shapes and stills from the game went to the user.

| move | before | 1 | 2 | 3 | what changed |
|---|---|---|---|---|---|
| heavy hurt | 5.5 | 7 | 7.5 | 7.5 | thrown off his axis, one foot in the air, both arms left behind; then a wide catch on one leg. It no longer shares anything with "tired" |
| run | 6 | 6.5 | 7 | 7 | trunk 59 degrees ahead (was 46), stride 1.55 m (was 1.30), toes push off to 66 degrees |
| jump | 6 | 7 | 7 | 7.5 | deep crouch, one long stretch, tucked top, opens, lands at half his height and holds it for a fifth of a second. It leaves the floor as fast as before |
| weapon stance | 6 | 7 | 7 | 7.5 | weight goes from the back leg to the front and home, the high blade circles, the low one dips and flicks; both show their broad side from behind |
| first person, armed | 6.5 | 7 | 7.5 | 7.5 | blade 14 cm farther out and 16 cm lower at rest |

Weakest three then: guard, parry and idle or tired (6.5 each).

### Pose loop 3 (2026-12-26, evening), three rounds

Same way of scoring. What was found first: from behind idle, guard and parry were nearly the same black shape, because the two blades and the shoulder plates hide what he does with his
arms; the drawing for a blocked blow existed, but no code ever played it; and the freeze of a parry held the swing, not the finished pose.

| move | before | 1 | 2 | 3 | what changed |
|---|---|---|---|---|---|
| guard | 6.5 | 8 | - | 8 | a gate: feet far apart, deep in both knees, forearms up like posts beside the blades. A blocked blow crushes the arms onto his chest, slides him 0.7 m back with dust at the feet, one shoulder first, then the other (`guard_push`) |
| parry | 6.5 | 7 | 8 | 8 | one swing, then arm, back and rear leg stand in one line for the whole freeze and longer; the rival's weapon arm is flung up and open (`target_flinch.gd`, OPEN) |
| idle | 6.5 | 7 | - | 7.5 | three: breathing; restless (up on one leg, a shoulder rolls, the hand is shaken out, the neck to the other side); a taunt with both arms wide (`target_restless_s`, `target_taunt_s`) |
| tired | 6.5 | 7 | 7.5 | 7.5 | bent to the hips, a hand on the ribs, back and shoulders heave fast in and slowly out, then the back of the hand over the mouth |

- Armed he has his own guard hit and his own tired stance (points of the blades down).
- First person: the parry has drawings of its own ("eyes" in `varkhen_moves.gd`); a blade on his back no longer swings before the lens.
- Input, damage and reach are the same. New: after a blocked blow he stands 0.7 m farther away.
- The heavy goes from 7 to 8 with the drawn pictures and the thrown rival (2026-12-27, below).
- Weakest now: light hurt, light combo, run, knock-down (7 each). The wipe of the mouth is hard to see from behind.

### Pose loop 4 (2026-12-27), three rounds

Same way of scoring (Claude's own, by eye; the user has not scored it). Found first: in a fight the light hurt was never seen, because every blow of the rival pushes him at 14 m/s and the
picture was chosen by the push; and a run began without any start.

| move | before | 1 | 2 | 3 | what changed |
|---|---|---|---|---|---|
| light combo | 7 | 7.5 | 8 | 8 | three shapes: a low lunge in one line with the other arm flung back · from under everything to an upright line, knee up · an axe kick out of the air, the leg straight up past his face. Wind-up of one drawing, contact on the same drawing as before |
| light hurt | 7 | 8 | - | 8 | three: hit from the left, from the right, in the body. The spot decides (`target_moves.gd`, `light_at`). Gone from the blow in one drawing, back in the stance after eleven (was thirteen). The rival's normal blows show it now, only his unblockable one throws |
| run | 7 | 7.5 | 8 | 8 | a start (`run_in`: one line from the back toes to the head, dust), stride 1.72 m, coat flat behind him, a skid of 0.6 s that leans back against the front leg and ploughs dust |
| knock-down | 7 | 8 | - | 8 | arms and legs whip up as the back is stopped, one bounce of 18 cm with a second small thud, a slide with dust, the legs fall one after the other, then nothing moves |
| first person, unarmed | 7 | 7 | 8 | 8 | drawings of its own for five blows: the fist comes out of a lower corner, stands beside the rival for three or four drawings and is gone again |

- Reach is locked: a blow that was drawn anew carries the reach it had (`reach` in `varkhen_moves.gd`, read by `strike_reach.gd`). Damage, contact times and pushes are the same.
- A foot finds the rival's body like a fist does (`target_body.gd`).
- Weakest now: idle, tired, heavy hurt, jump, weapon stance and armed first person (7.5 each).

## Wall run (item F, 2026-12-26, Varkhen)

`wall_test.gd` runs and jumps at the walls and pillars of every arena from 0, 30, 60 and 78 degrees; `-- old` measures the first version, `-- film` with `--write-movie` shows it.

| | before | now |
|---|---|---|
| gets on the wall | every run | every run |
| stays on for 0.75 s, then jumps off | 117 of 175 | 127 of 135 (the rest: a pillar that ends) |
| torn off and on again | 11 runs | none |
| jump-off, half a second later | 0.9 m from the wall | 4.7 to 4.9 m |
| ankles from the stone | 0.41 to 0.46 m, upright | 0.13 m, body leans 50 degrees |
| a blow from the wall | struck the air | flies over (up to 12 m) and lands |

What was wrong:
- entry: any touch at speed took him, also thin pillars and while he meant to run past; it needed contact first.
- sticking: `is_on_wall()` flickers on seams and curved stone; one missed tick threw him off for a quarter of a second.
- speed: 26 m/s from the first tick, whatever he came with; full gravity worked on top of the wall's own.
- pose: the running clip upright beside the stone, feet in the air, body turned to the rival.
- camera: 26 m/s past a locked rival swung it round and lost one of them.
- exit and jump-off: with the stick let go the usual air control took the kick back within a tenth of a second.

Now: `wall_run.gd` looks for the stone instead of touching it, keeps its own speed and height, climbs when the stick points into the wall (0.9 s), and ends with a reason (`why`). `target_body.gd` puts the soles on the stone. Clips `wall_climb`, `wall_jump`. Sliders `wall_*`, switch `wall_run_new`. The other fighters keep the first version until the user says yes.
Camera, for every fighter: `fight_camera.gd` turns after him when he would leave the picture and hurries when the rival has left it: racing past a rival 18 times, he is gone for 0.13 s at most.
Linked: the leap and the run are only movement, which the packets carry already; the blow is sent when he arrives.

## Weapon mode (item E, 2026-12-26, Varkhen on TARGET)

One tap on DRAW (round button on the arc of the right thumb, down and left of ATK; key X) takes the two crescents off his back, one more puts them back. Drawing 0.17 s until they count, 0.58 s in all; a hit before that stops it.

| | fists | crescents |
|---|---|---|
| light 1 / 2 / 3 | 59 / 64 / 89 | 70 / 75 / 105 |
| heavy | 134 | 158 |
| wind-up light / heavy | 5 / 10 frames | 7 / 13 frames |
| pauses in the string | 13, 16, 26 frames | 15, 18, 29 frames |
| damage a second over the whole string | 170 | 169 |
| farthest light 1 | misses at 3.05 m | lands at 3.05 m |

- So: the same damage over time, reach against speed. All numbers stand in `data/fighter_stats.json` (`weapon`), which both phones compare on connecting.
- `weapon_mode.gd` is for everybody: a `weapon` block in the stats, a worn piece on the model (it is cut into harness and blades while loading), clips called `w_` + the usual name. A missing clip falls back to the bare-handed one.
- Linked: drawing and putting back are numbered moves (DRAW, SHEATH), repeated in every packet like blows, also between two rounds.
- Own clips: draw, sheath, stance, walk in four directions, run, guard, light 1 to 3, heavy (`varkhen_blades.gd`). Jump, dash, parry, feint and blasts are the usual ones with the blades in his fists.

### One weapon for each of the others (proposal only, nothing built)

| fighter | weapon | why |
|---|---|---|
| Zevrik, the Hollow Gale | two feather-thin wing blades along the forearms | fast, fights in the air, hands stay free |
| Dromak, the Burial King | a coffin lid of stone on a chain | grappler: pulls in, then crushes |
| Kharzul, the Fault Walker | a short pillar as a hammer | breaks the floor, his crack goes farther |
| Neris, the Drowned Saint | a bell on a long cord | flowing circles, answers a blow |
| Ilyth, the Cinder Widow | burning claws on every finger | already fights with claws, only longer |
| Othren, the Tide Collector | a harpoon with a line | holds the middle distance and pulls |
| Saevra, the Silent Vulture | one long needle | one exact stab, then gone |
| Rhaziel, the Furnace Pilgrim | a glowing censer on a chain | heavy swings that leave fire |
| Maelith, the Frozen Oracle | a staff that grows ice at its tip | keeps everybody far away |
| Ismere, the Pale Moth | two fans | circles, cuts with the edge, hides the hand |
| Void Wanderer, the First Blade | the hilt of a sword whose blade is only a shadow | "swordless": it appears for the cut |
| Gilded Veil, the Apostate | a mirror shield | patient counter: turns blows back |
| Ink-Vein Oni | an iron club | breaks guards |
| Eclipse Sovereign | a ring blade that comes back | feint and pursuit |

## One fight, watched as a scene (2026-12-27)

`tools/anime_fight.gd`: dash in, three light blows, parry and answer, heavy, along the wall and off it with a blow, blades drawn, a cut, the full blast, knock-out; 13 seconds, the game's own
inputs, camera and HUD. The rival does not roam in it: he takes the blows, strikes when he is told to and is weak enough for the last blast.
The five moments that looked least like anime, and what became of them:

| moment | before | now |
|---|---|---|
| knock-out | the VICTORY box with its buttons came in the picture of the blow; his head behind the health bar | 1.5 s without card or bars, then the pose, his head under the bars |
| heavy | two drawings, and the rival stood there one step away | he slides 4 m, bent backward, dust at his feet (alone against the machine; a linked match keeps its numbers) |
| full blast | his own back hid the ball | the lens looks from the side (76 degrees) while he gathers |
| end of the string | the rival went from lying to standing in a sixth of a second | over a crouch, 0.8 s; quicker when he already strikes |
| clutter | round red dots in the air, the mana bar across his feet | torn slivers of ash; the bar comes when mana is used |

Also: near a wall the lens prefers half a side view to a full one when the rival is far, so the wall no longer fills the picture. A column that hid him for a tenth of a
second on the way to a wall is torn open in front of both fighters now (`target_uncover`).
