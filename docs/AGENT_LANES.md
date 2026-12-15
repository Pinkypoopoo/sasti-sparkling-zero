# Agent lanes

One writer to the main line, many writers to side lanes.

## The rules
1. **Only Claude Code commits or pushes to `Pinkypoopoo-patch-1`.** Nobody pushes to `main`, ever.
2. Every other agent works only on its own `lane/*` branch and only inside that lane's allowed files
   (`tools/lanes/<lane>.allow`, copied below). Touching anything else gets the lane refused at merge.
3. Before pushing a lane branch: read `AGENTS.md` and this file, commit, run `bash verify.sh` until it
   says `VERIFY_PASSED`, then `git push origin lane/<name>`.
4. No history rewriting (no rebase, no force-push). No `.gd` game code from a lane unless the lane's list says so.
5. Install the hooks once per clone: `bash tools/install_hooks.sh`. The pre-push hook blocks `main`
   always, and blocks `Pinkypoopoo-patch-1` and `lane/*` unless `verify.sh` passed on exactly the tree
   being pushed in the last 12 hours.

| Lane | Branch | Allowed files |
|---|---|---|
| F6 import tool (AI-mesh pipeline) | `lane/f6-import-tool` | `art/import_ai_mesh.py`, `art/IMPORT_AI_MESH.md`, `tests/f6/*` |
| Story content | `lane/story-content` | `data/story_nodes.json`, `data/story/*`, `docs/story/*` |
| Roster data | `lane/roster-data` | `data/roster/*`, `data/frame_data.json`, `docs/roster/*` |

(`*` matches any depth. The files `tools/lanes/*.allow` are the source of truth; changing a lane's
list is a Claude Code commit, never done from the lane.)

## "merge lane X" (Claude Code, on `Pinkypoopoo-patch-1`)
```
bash tools/merge_lane.sh <f6-import-tool|story-content|roster-data>
```
It fetches, lists the lane's changed files and refuses if any is outside the allowed list, merges
with `--no-ff --no-commit`, runs `verify.sh` on the merged tree, then commits with the default
message (the `merge --no-edit` behaviour). If anything is wrong it undoes the merge and prints why
(files outside the list, conflict, failing gate). It never pushes; the normal push rules apply after.

## Kickoff prompts (copy-paste into Freebuff, one per lane)

### lane/f6-import-tool
```
You work on ONE lane of the repo Pinkypoopoo/sasti-sparkling-zero: branch lane/f6-import-tool.
First: git fetch origin && git checkout -B lane/f6-import-tool origin/Pinkypoopoo-patch-1
Read AGENTS.md, art/MODELING_CONTRACT.md, character_test.gd and docs/AGENT_LANES.md completely first.
Task: Build art/import_ai_mesh.py: blender -b -P art/import_ai_mesh.py -- <in.glb> <name>.
Decimate to <=5,500 tris keeping the silhouette, fit our 21-22 bone rig with cleaned automatic
weights (cloak -> Veil_* bones), strip baked lighting and quantise colours to the data/ink_palette.json
palette indices + COLOR_0 r/g/b/a, split into the 5 Slot_* meshes (write a mask preview PNG if
unsure), output models/<name>.glb that passes character_test.gd + the deformity audit.
Test with a free CC0 humanoid GLB. No deformity audit exists in the repo yet: write one as
tests/f6/ (pose the rig in a few extreme poses headless, flag stretched or inverted triangles and
weight spikes) and run it on your output.
You may create or change ONLY: art/import_ai_mesh.py, art/IMPORT_AI_MESH.md, tests/f6/*.
Nothing else: no game .gd files, and do NOT commit anything under models/ (test output goes to a
scratch folder outside the repo; the user places finished models). Read-only use of models/,
character_test.gd and data/ink_palette.json is fine.
When done: commit, run `bash verify.sh` until VERIFY_PASSED (paste the last line in your report),
then `git push origin lane/f6-import-tool`. NEVER push to Pinkypoopoo-patch-1 or main. No history
rewriting. Do not ask me to merge; Claude Code merges. Report: files changed, how to run the tool.
```

### lane/story-content
```
You work on ONE lane of the repo Pinkypoopoo/sasti-sparkling-zero: branch lane/story-content.
First: git fetch origin && git checkout -B lane/story-content origin/Pinkypoopoo-patch-1
Read AGENTS.md, .claude/rules/world-story.md and docs/AGENT_LANES.md completely first.
Task: write story content as data: new nodes, choices, rival loadouts, flags and unlocks in
data/story_nodes.json (schema_version 1: every "next" must resolve to an existing node key; every
origin.start_node must exist). Keep our own characters and tone; no scripts, no game code.
You may change ONLY: data/story_nodes.json, data/story/*, docs/story/*.
When done: commit, run `bash verify.sh` until VERIFY_PASSED (story_test is part of it), paste the last
line, then `git push origin lane/story-content`. NEVER push to Pinkypoopoo-patch-1 or main.
No history rewriting. Report: nodes added, flags used.
```

### lane/roster-data
```
You work on ONE lane of the repo Pinkypoopoo/sasti-sparkling-zero: branch lane/roster-data.
First: git fetch origin && git checkout -B lane/roster-data origin/Pinkypoopoo-patch-1
Read AGENTS.md, .claude/rules/combat-feel.md and docs/AGENT_LANES.md completely first.
Task: roster data: fighter definitions (name, loadout, move list references, stats, notes) as JSON
under data/roster/, plus frame data in data/frame_data.json where a move needs it. Data only; do not
change any .gd file or tuning defaults. Our own fighters and moves only.
You may change ONLY: data/roster/*, data/frame_data.json, docs/roster/*.
When done: commit, run `bash verify.sh` until VERIFY_PASSED, paste the last line, then
`git push origin lane/roster-data`. NEVER push to Pinkypoopoo-patch-1 or main. No history
rewriting. Report: fighters added, any move you needed that does not exist yet.
```
