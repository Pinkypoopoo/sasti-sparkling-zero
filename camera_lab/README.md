# camera_lab: first person near, third person far, without a cut

A test on the branch `sprite-lab`. Only this folder is new; no file of the game is changed, nothing here is loaded by the game itself, nothing is saved.

Play it (fish or bash):

    godot --path . res://camera_lab/play.tscn

| Key | What |
|---|---|
| 1, 2, 3, 4 | one enemy, two enemies, an enemy who dances on the edge, one who stabs you in the back every few seconds |
| F3 | the switch the game has today / the new one |
| [ and ] | the sphere smaller / larger |
| - and = | the glide slower / faster |
| M, F4, F2 | ink marks, show the sphere, hide the help |
| C | the game's own key: automatic, always third, always first |

## The rules (`view_brain.gd`)
- An enemy inside 3.5 m = first person. Outside 5.0 m = third person. Whoever dances over the edge makes the way out longer (up to 8.2 m), so it does not flicker.
- Somebody outside the first-person picture begins a blow, or comes flying = third person at once, with everybody in the picture; it goes back in after 1 s of quiet (longer each time it happens again).
- An enemy who gets out of the first-person picture (behind him, over his head) for more than 0.3 s = third person too.
- An enemy flying high above or far below him (over 48 degrees) = third person with both in one tall picture. First person comes back when he has been level for 0.35 s, later each time (up to 1.4 s).
- No switch in the freeze of a hit or while one holds or throws the other (`close_fight.gd`; `grab_holds` on the player does the same by hand). A parry holds the view for 0.4 s at most, his own swing for 0.35 s.
- Somebody who only flies past is ignored.

## The way (`view_lens.gd`, `crowd_lens.gd`, `lab_player.gd`)
Both views are worked out in every picture; only the lens travels, about 0.4 s, past his shoulder. It can turn round at any moment. The lens turns as far as needed
to keep the enemy in the picture on the way, in one soft turn. When the game sets the player down metres away and the lens would stand in the floor, it stays and flies after him. "Up" on the stick keeps its direction during the way.

## Tests
    bash camera_lab/all_runs.sh 12        # 48 fights, about a minute; second argument 0 = the game's switch of today, third = pictures a second

Each fight is judged by one ruler: late, a jump of the lens over 0.20 m or 6 degrees between two steps, more than 16 degrees a picture, lens in stone, a switch in a grab or a hit,
flicker, enemy out of the picture for more than 0.3 s, a blow from behind seen less than 0.1 s before it lands.

All fights with seeds never used for tuning, with the combat of 2026-12-28 (grabs and throws included):

| | without a fault |
|---|---|
| the game's switch of today, 48 mixed fights | 7 |
| new, 120 mixed fights, 60 pictures a second | 118 |
| new, 112 wild free fights (one or two enemies who think for themselves, buttons at random) | 108 |
| the first version of this switch, 56 of those wild fights, same ruler | 37 |
| new, the same 56 | 54 |
| new, 36 mixed fights, 144 pictures a second | 33 |

What is left: a small hitch of 0.2 to 0.4 m about once in 40 fights, and in fights against two an enemy out of the picture for 0.3 to 0.5 s about once in 60.
The ruler was put right in this round: it now measures the picture as it is drawn (it was one picture late), and above 90 pictures a second it compares steps of about 1/60 s.
Not judged here: how it feels, whether it makes anybody dizzy, speed on real hardware, touch and controller.

`film.gd` saves pictures of the switch; `many_runs.gd -- say=1 kind=duo from=750 runs=1` prints the pictures round the worst jump of one fight.
