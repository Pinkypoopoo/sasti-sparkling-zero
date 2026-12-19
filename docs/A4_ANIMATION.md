# A4: stepped, key-posed animation (technique only)

Inspired by the technique of limited animation in anime-style fighters: drawings held on twos and threes, exaggerated key poses, smear drawings, impact freezes. No copied characters, moves or shots; the clips are our own jab / cross / hook / cleave.

Existed before A4 (not rebuilt): global 12 fps pose stepping (`_step_anime_pose`, `anime_step_fps`, `anime_hit_fps`), pendulum timing (`pendulum_timing.gd`, anticipation / burst / hold as playback speed), the punch vertex smear + fist copies (`punch_fx.gd`), FEEL_EVENTS hitstop (contract-locked, untouched), light rig shadow stepped at the pose rate.
New (`a4_anim.gd`, `class_name A4Anim`):
1. **Holds per clip**: `a4_hold_jab_l / cross_r / hook_heavy / cleave_arc` = drawings held N frames at 24 per second (2 = 12 drawings/s, 3 = 8). 0 = use the global rate. Time is sampled, never blended; attack clips already start with no blend.
2. **Key poses**: `a4_key_pose` (0..2). A modifier after the mixer adds torso lean, coil and arm pull from a key table per clip (anticipation back, follow-through overshoot). It reads only the held clip time, so a held drawing is identical on every render frame. Applies to any fighter whose AnimationPlayer plays a key clip (player and rivals).
3. **Smear** (fixed after iQOO QA): `a4_smear` (length, default 0.5, 0 = off), `a4_smear_life` (default 0.09 s, hard max 0.15 s), `a4_smear_width`. The ribbon expires itself (it did not before: nothing ticked it), clears when its fighter leaves a key attack clip, on pause, duel retry, round reset and revive (`A4Anim.clear_all`), and a sweep is capped at 0.9 m and ignored when the previous drawing is older than 0.3 s. Profiles saved with the old length 1.0 move to 0.5 once. One pooled ribbon mesh per fighter (12 triangles, unshaded, no post), drawn for one held drawing along the hand's sweep when the hand moved more than 0.22 m between drawings. Off in first person. The old punch vertex smear is unchanged.
4. **Impact frame**: `a4_impact_frames` (0..2, at 24/s). A heavy hit (player `take_damage` >= 60, rival `heavy_blow`) freezes every fighter's pose stepping and adds that much hitstop (on top of the existing damage scaled hitstop).
5. **Locked shadow**: `a4_lock_shadow`. While a key clip holds a drawing, the light rig does not update the key-light shadow and the head basis (SDF face shadow) keeps the drawing's value.

Clips that exist: normals jab_l, cross_r, hook_heavy; special cleave_arc. There is no kick clip in the repo, so no kick key pose.
Gate: `a4_test.gd` (verify [24]). Stills: `tools/a4_stills.gd`; clip: `tools/punch_clip.gd -- <label> <tier> _secs=5 ...`. Before = `a4_key_pose=0 a4_smear=0 a4_impact_frames=0 a4_hold_jab_l=0 a4_hold_cross_r=0 a4_lock_shadow=0`.
