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
- No switch in the freeze of a hit, a parry or a grab (`grab_holds` on the player is the hook for the new grabs). His own swing is waited for, 0.35 s at most.
- Somebody who only flies past is ignored.

## The way (`view_lens.gd`, `crowd_lens.gd`, `lab_player.gd`)
Both views are worked out in every picture; only the lens travels, about 0.4 s, past his shoulder. It can turn round at any moment. "Up" on the stick keeps its direction during the way.

## Tests
    bash camera_lab/all_runs.sh 12        # 48 fights, about a minute; second argument 0 = the game's switch of today, third = pictures a second

Each fight is judged by one ruler: late, a jump of the lens over 0.20 m or 6 degrees between two steps, more than 16 degrees a picture, lens in stone, a switch in a grab or a hit,
flicker, enemy out of the picture for more than 0.3 s, a blow from behind seen less than 0.1 s before it lands.

| | without a fault |
|---|---|
| the game's switch of today, 48 fights | 9 |
| new, 120 fights with fresh seeds, 60 pictures a second | 110 |
| new, 24 fights, 144 pictures a second | 22 |

What is left is in the free fights: a small hitch of 0.2 to 0.4 m or a fast turn when somebody is thrown or dashes over his head, now and then an enemy unseen for up to half a second.
Not judged here: how it feels, whether it makes anybody dizzy, speed on real hardware, touch and controller.

`film.gd` saves pictures of the switch; `many_runs.gd -- say=1 kind=duo from=750 runs=1` prints the pictures round the worst jump of one fight.
