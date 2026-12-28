# New combat (test on branch `sprite-lab`, 2026-12-28)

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

## Rig names

`Arm_L` of the rig is the fighter's true right arm; the bones of the face are named truly. In a pose a positive pelvis or chest turns him to his true left.
