# Work loop (backlog)

When told to "work the backlog" or "continue":
1. Read `docs/BACKLOG.md`; take the top item that is not BLOCKED or PENDING PHONE. Do the AGENTS.md §4 bench check first.
2. One block at a time: plan in 5 lines, build, `bash verify.sh` + GPU playtest (`tools/auto_playtest.gd`), PC bench when it touches rendering.
3. Update the item in `docs/BACKLOG.md` (DONE or PENDING PHONE) and append the verified entry to `AGENT_HANDOFF.md §4`.
4. Rewrite (never append) `docs/PROJECT_STATE.md` (line 1 is `As of <date> · block <name> · base <previous HEAD short SHA>`; max ~1 page: HEAD + latest APK link, what is built one line per system, in progress, next 5 backlog items, known bugs, phone numbers, locked rules) and commit it with the block. The APK link is filled in after the publish step (amend nothing: a follow-up docs commit is fine).
5. Commit on `Pinkypoopoo-patch-1` (never main), push, then `bash tools/export_android.sh` (it publishes the pre-release and keeps the newest 3).
6. Report: gate status, numbers (draw calls / tris / GPU ms before and after), the release link, and the compact handoff packet (it includes PROJECT_STATE's "Built" section).
7. Phone-only checks are never marked done: mark them PENDING PHONE and add a row to the phone checklist.
8. Stop and ask only if a gate fails and the root cause cannot be fixed, a decision is the user's, or a change would break an earlier block's acceptance numbers.

=== CROSS-AI PROVENANCE RULE ===
When you reference an existing SSZ system, file, metric or past decision that shaped your answer, end with === CONTEXT FOR BRAIN === (max 10 one-line bullets, omit if none): - [item] | [source + SHA/date] | VERIFIED or UNVERIFIED.
VERIFIED only if read from the live repo this turn, docs/PROJECT_STATE.md current with HEAD, or user-pasted logs/footage this turn. Everything else is UNVERIFIED. Never invent paths, line numbers or fps numbers.
Before building any new system, search the repo for an existing one and report it first.
