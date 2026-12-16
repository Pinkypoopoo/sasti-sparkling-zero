# Sasti Sparkling Zero — Agent Constitution

## 1. Branch & Gate Rules (NON-NEGOTIABLE)
- Repo: `Pinkypoopoo/sasti-sparkling-zero` | Active branch: `Pinkypoopoo-patch-1`.
- NEVER checkout, commit, merge, or push to `main` (`0c80d97` fallback).
- **Cloud sandboxes: never `git rebase`, `git pull --rebase`, or detach HEAD.** Several agents share
  this branch, so integrate with `git merge --ff-only origin/<branch>` (or `git pull --no-rebase`)
  only; a rebase rewrites commits a sibling sandbox already pushed.
- Code changes MUST pass `bash verify.sh` on PC/CI before committing (Termux has no Godot CLI).
- Zero new GDScript warnings: never shadow built-ins (`snapped`, `scale`), cast ints to enums with `as`, prefix unused args with `_`.

## 2. Engine Lock
- Godot 4.7-stable, Mobile renderer, Jolt Physics, `physics_ticks_per_second = 60`, `physics_interpolation = true`, render FPS matched to display refresh rate.
- Solo dev workflow: every tunable gameplay/visual parameter belongs in `combat_data.gd` (`TUNING_SPEC` / `TUNING_BOOLS`) so Tab 8 auto-generates UI controls.

## 3. Modular Playbooks (Read ONLY the book matching your task)
- Combat, AI, Tuning, Wall-Run -> `.agents/rules/combat-feel.md`
- Shaders, Blender, NPR, VFX, Water -> `.agents/rules/art-npr-blender.md`
- Story JSON, Regions, Arenas -> `.agents/rules/world-story.md`
- Pause Menu, 4-Tier GPU Perf, PvP, CI -> `.agents/rules/ui-pvp-perf.md`
- Working the backlog ("continue") -> `.agents/rules/work-loop.md`, queue in `docs/BACKLOG.md`, one-page state in `docs/PROJECT_STATE.md`
- Rolling state (last 3–5 verified commits) -> `AGENT_HANDOFF.md` (archive older entries to `docs/archive/` once >150 lines).

## 4. Start of every block: phone numbers
- First step of every block: `git fetch origin bench-results` and read the newest `results/*.json`
  (`git show origin/bench-results:results/<file>`). Put a 3-line summary in the plan: device, build hash,
  avg fps / 1% low / GPU ms per region, and whether it meets or misses the last acceptance numbers.
  No branch or no file yet = say so in one line. Only the phone writes that branch (`tools/termux/ssz-report.sh`).

## 5. Agent lanes
- Only Claude Code commits or pushes `Pinkypoopoo-patch-1`. Other agents use `lane/*` branches and their allowed
  files only. Rules, the "merge lane X" routine (`bash tools/merge_lane.sh <lane>`) and kickoff prompts:
  `docs/AGENT_LANES.md`. Install the pre-push hook once per clone: `bash tools/install_hooks.sh`.

## 6. Gemini worker (read-only helper)
- Run it with `fish tools/ask_gemini.fish "prompt" [files]`; the answer lands in `ai_out/gemini_<time>.md` (git-ignored).
- Delegate: story/lore drafts, art/FX briefs, second-opinion plan reviews, reading long logs, describing stills or
  screenshots. Do not delegate code edits, git, or decisions.
- Summarise what it returned in <= 5 lines. Gemini never edits files and never runs git. Its output is never pasted
  blindly into code or data: read it, check it against the repo, then write the change yourself.
- `art/reference/` frames are private study material: send only the few stills a question needs, and only when the
  user has asked for that.

## 7. Mandatory Handoff Protocol
- Append verified changes + gate status to `AGENT_HANDOFF.md §4` when committing.
- End every chat turn with a compact `=== MANDATORY AI HANDOFF PACKET ===` that includes the "Built" section of `docs/PROJECT_STATE.md` (one line per system).

=== CROSS-AI PROVENANCE RULE ===
When you reference an existing SSZ system, file, metric or past decision that shaped your answer, end with === CONTEXT FOR BRAIN === (max 10 one-line bullets, omit if none): - [item] | [source + SHA/date] | VERIFIED or UNVERIFIED.
VERIFIED only if read from the live repo this turn, docs/PROJECT_STATE.md current with HEAD, or user-pasted logs/footage this turn. Everything else is UNVERIFIED. Never invent paths, line numbers or fps numbers.
Before building any new system, search the repo for an existing one and report it first.
