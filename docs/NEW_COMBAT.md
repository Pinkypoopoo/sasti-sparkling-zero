# New combat (in the game since 2026-12-29, still being tuned)

Nothing here is decided: it is a test for the user to play. Solo fights only (linked matches keep the old rules), TARGET look, fighters with a movement library of their own. Built and tested in the cloud without a graphics chip: feel, sound and real speed are not judged.

| What | Where | Switch or slider |
|---|---|---|
| A fist lands on cheek, jaw or chin (3 cm), strong blows bend cheek and jaw, the head goes round | `face_hits.gd`, `target_face.gd` `_bend`, `target_flinch.gd` | `new_hits` |
| Half a swipe is a fake, turned back it becomes a spinning elbow; a fooled rival covers the wrong side | `half_swipe.gd` | `new_hits`, `feint_*`; key N does the whole of it |
| Perfect parry: hand on his wrist, arm pushed across, counter in the same movement (18 frames after the touch) | `gesture_combat.gd`, clip `parry_answer` | `parry_touch_f`, `parry_answer_f` |
| The rival kicks: every fourth blow that can be parried is a round kick into the ribs, he folds over it. A perfect parry scoops the shin, carries the leg on and comes up with the fist on the jaw (18 frames after the touch) | `gesture_combat.gd` `_kicks_now`, clips `kick`, `parry_leg` | `rival_kick_every` (0 = never), `rival_kick_damage` |
| Short stops: light 4, parry 8, heavy 10 frames, a second heavy right after only half | `character_body_3d.gd` `hit_feel` | `stop_*_f` |
| Blow sounds with weight below 120 Hz and a short tail | `sound_bank.gd` `punch_face_*`, `punch_body_heavy` | |
| Rings, stars, sparks, cuts, words | `punch_fx.gd`, `dash_vfx.gd` | `fx_sparkle`, SETTINGS > HIT EFFECTS |
| Big tricks (ink, one bit, grade, slash, word, shot) only in real moments, a rest each, never the same twice in a row | `trick_director.gd`, count with `tools/trick_count.gd` | `trick_director`, `trick_*` |
| 60 poses a second; held drawings only after a big hit | `motion.gd` | `motion_fps`, `big_hold_s`, SETTINGS > MOTION |
| Hand to hand: grab, knee, four throws, the wrist after a parry, the rival's grabs | `close_fight.gd` | `close_fight`, `grab_*`, `rival_grab*` |
| Gore: CLEAN, INK (as before), BLOOD (red, stays on face and armour), FULL (a slam or the last heavy blow breaks a bone) | `gore.gd`, `impact_fx.gd` | `gore`, `gore_bone_s`, SETTINGS > GORE |

Start it on the laptop: `play_all/README.md`, entry "New combat" (F3 = the fight as it was, F4 = gore).

## How to grab

- Finger: rest on the ATK pad 0.2 s, push up. He has him. Pull left, right, down (floor) or up = throw; a tap = knee (three at most).
- After a perfect parry leave the finger (or the guard key) down: the hand keeps his wrist.
- Keyboard: Z. While he holds him: a run key and Z = that throw, Z alone = into the floor, J = knee.
- The rival's grab is announced for about half a second: dash away, or parry it and have him instead. Once caught, swipe, tap or dash within half a second.

## Counted

- Big tricks in three simulated fights of 5 minutes: 859 before (53 a minute, 72 times the same twice in a row), 125 after (8 a minute, never twice in a row).
- New poses in 30 pictures of the calm stance: 7 before, 30 after.

- The knee in the hold used to hurt while it was still 42 cm away (the picture stopped a drawing early). Now it lands 7 cm from the bone, inside the armour, and he folds by 38 degrees. The foot of the kick is on the ribs from 1.3, 1.7 and 2.1 m.

Gates [45] `hits_test.gd` and [46] `close_test.gd`. Pictures: `tools/blow_film.gd`, `tools/gore_shots.gd`; movie with sound: `tools/blow_clip.gd` in a copy made by `tools/clip_copy.sh`.

## Round 3: no more jumps (2026-12-29)

Pumpkin on the phone: the hits feel landed, the grab and the other new moves look janky. Measured picture by picture (`tools/jank.gd`):

| What was wrong | Before | Now |
| --- | --- | --- |
| Moves of the rival changed without any blend (`target_body.gd` measured the way between two moves before the new one was on the bones) | every change | fixed for all his moves |
| Side throw: his head jumps from one picture to the next | 136 cm | 30 cm |
| Slam into the floor | 81 cm | 34 cm |
| Knee | 75 cm | 22 cm |
| Lying: tipped over like a plank, up to 45 cm of him under the floor | 86 to 100 degrees | drawn, nothing under the floor |

New drawings: `got_him` / `seized` (contact, his head stays behind, one yank), `kneed`, `flung_*` (carried), `thrown_*` (in the air), `pushed_off`, `break_free`; the rival now also uses `down` and `getup`, after every fall and when he is beaten. The thrower steps round instead of sliding, his hands are on the body until he lets go, and stay there while the picture stands. A parried arm or leg goes over six pictures, not in one.
The damage, the stops, the sounds and the shake of a hit are the same as before. A thrown rival lies 0.36 s and is up 0.72 s later (before 0.50 and 0.80); after the throw up he now comes down on his back.
`close_test.gd` fails if a body jumps more than 55 cm between two pictures, sinks into the floor or is tipped as a whole.

## Round 4: steps, fakes up and down, the air, all fighters (2026-12-30)

SETTINGS > NEW MOVES shows how each one is done and switches all four together (`swipe_steps`, `level_fakes`, `air_fight`, `moves_for_all`). Numbers are proposals, nobody has played them. Solo fights only.

| Move | Finger | Keyboard | Where |
| --- | --- | --- | --- |
| Step back 2 m, dash back, leap over backwards (each of them slips a blow) | left thumb flicks back once, twice, three times | Shift + S once, twice, three times | `swipe_steps.gd`, `step_back_*`, `leap_back_*`, `step_gap_s` |
| Run on by himself until he is near the rival or the stick is touched | left thumb flicks ahead | | `swipe_run_on`, `run_on_gap_m` |
| Turn round, and back to the rival | left thumb out and straight back | B | `turn_s` |
| Looks high, sweeps the feet: he lies | ATK pad: half a swipe up, then back down | N with W | `half_swipe.gd`, `level_*`, `sweep_dmg` |
| Looks low, comes up under the chin: he flies | ATK pad: half a swipe down, then back up | N with S | the same |
| In the air: hook, straight, heel, then the axe into the floor | taps, after the launcher or the rise | J | `air_fight.gd`, `air_*` |
| Axe at once, higher (once), away to a side | swipe down, up, to a side | K, K with W, K with A or D | the same |
| Up to him while he hangs in the air | jump, or a tap | Space, J | `air_chase_*` |
| A kick down at one who stands, carries the kicker off again | tap in the air | J | `dive_*` |

- A rival who has been fooled the same way before sees through it: he covers the right side and the blow only scratches.
- The other ten fighters wear Varkhen's drawings on their own bodies (`borrowed_moves.gd`, made while loading, about 0.2 s a fighter in the cloud). How they stand, guard, their string of three, heavy blow, cleave, awakening and victory stay their own. They have no weapon mode of their own yet, and the four original fighters (slots 11 to 14, another skeleton) keep the old moves.
- A rival thrown up no longer stands on air between two blows: he hangs limp (`air_limp`) and tips over before the floor (`air_sink`).
- Repaired on the way: the landing drawing was never shown, blows in the air were cut off by the crouch of the jump, and a changed setting stopped with an error once a fist had left its stroke.

Gate [47] `steps_test.gd`. Pictures and movie: `tools/new_moves_clip.gd`; single drawings of any fighter: `tools/pose_sheet.gd ... who=Neris`.

## First person: the hands really arrive (2026-12-30, from the iQOO test)

The drawn first-person poses were laid at the body, not at the lens: with the look down at a rival, or from the air, the fists stopped 47 to 97 cm short while the flash stood on him, and the shoulders came into the picture as cut-off arms.

- `target_body.gd _before_the_eyes`: the arms go along with the look (`eyes_carry`, from the slope `eyes_level_deg`), the shoulder line stands square behind the lens and out of the picture, and the arm that strikes may be up to `eyes_long_arm` times as long to reach the skin. Nobody else sees that body. Now 0 to 2 cm, the spinning elbow 20, the hand of the parry answer 16.
- A leg that strikes is shown (`player.show_own_legs`, `legs_shown`): the leg meshes leave layer 3 and the near cut (`fpp_near` -0.3) for as long as the kick lasts.
- The other ten fighters use Varkhen's first-person drawings for their own blows too (`borrowed_moves.gd`). Slots 11 to 14 (other skeleton) are as before.
- Awakening: `flame_aura.gdshader` and `flame_burst.gdshader` draw only their far side, so the flames stand behind the fighter; they begin at the floor and go along with him.

Gate [49] `eyes_test.gd`. Blow by blow, with pictures: `tools/eyes_check.gd`.

## Rig names

`Arm_L` of the rig is the fighter's true right arm; the bones of the face are named truly. In a pose a positive pelvis or chest turns him to his true left.
