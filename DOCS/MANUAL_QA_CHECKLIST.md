# MANUAL QA — 2-Minute Android Glass Checklist

`verify.sh` proves the code compiles and the contracts hold. It cannot judge
**feel**, **contrast** or **gesture hygiene**. Run this on a real phone, in
portrait, at arm's length, before shipping a build. ~2 minutes.

Build: Export → *Android 144Hz Standalone* (`build/sasti_sparkling_zero_144hz.apk`).

## 1. Halo read (20 s)
- [ ] Ring stays attached to the head through `run_stride`, `air_slam` and
      `awaken_roar` — no floating, no detach on a clip change.
- [ ] Idle: slow `0.6 rev/s` spin, upright, `1.0` scale.
- [ ] 3-hit combo or rage: spin jumps to `2.6 rev/s`, ring **pitches 28°**
      forward, and jitters between `1.00` and `1.18` scale.
- [ ] Take a hit or drop under 30 % HP: spin stops dead, ring **droops 35°**
      and shrinks to `0.82`.
- [ ] Thumbnail test: screenshot and view it tiny — all three states still read.

## 2. Ink Cut on glass (40 s)
- [ ] The cut feels sharp — instant in, no ramp stutter.
- [ ] Android **edge back-gesture** never hijacks the slash (swipe in from both
      edges mid-cut).
- [ ] Releasing the ATK pad fires **no** stray slash during or after the cut.
- [ ] P5 pause mid-cut, then Home, then return: `time_scale` is back at `1.0`.
- [ ] The `3f` / `50 ms` crack beat lands **before** the cut, not over it.

## 3. Ink substance (30 s)
- [ ] Veil opening at `0.8 s` visibly clips a gold pillar → shrapnel.
- [ ] Superdash Pierce shatters a pillar into a **pulsing** Gold Crater.
- [ ] Heavy on that crater fires the `8 m` Bone-Crimson beam.
- [ ] "ALONG = CUT" crimson arrowheads vs "ACROSS = DEFLECT" midpoint
      cross-tick are distinguishable at a glance.

## 4. Visual language + perf (30 s)
- [ ] All 3 Region LUTs visibly shift mood in Tab 7 / Labyrinth.
- [ ] Sunlit silhouette stays readable in every LUT — nothing crushed.
- [ ] LOW tier holds a stable frametime (no rhythmic hitch) in a busy arena.
- [ ] Haptics: light hit ticks, `ink_cut_crack` snaps (`28 ms`), KO thumps
      (`90 ms`).
