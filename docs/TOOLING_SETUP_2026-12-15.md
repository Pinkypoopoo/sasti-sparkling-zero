# Tooling setup checklist (lanes, automation, Gemini) — 2026-12-15

Do the steps in order. Laptop steps are fish. Phone steps are Termux (bash).
Everything here is tooling only; no game behaviour changed except one new Tab 8 toggle.

## A. Agent lanes (laptop, once per clone)
1. `cd ~/sasti-sparkling-zero; bash tools/install_hooks.sh` installs the pre-push hook.
   - `main` can never be pushed to or deleted.
   - `Pinkypoopoo-patch-1` and `lane/*` can only be pushed when `bash verify.sh` passed on exactly the
     tree being pushed in the last 12 hours (the commit hook already runs it, so a normal commit then push works).
2. Give each Freebuff agent its kickoff prompt from `docs/AGENT_LANES.md` (one per lane). Each agent clone
   should also run step 1.
3. To bring a lane in: tell Claude Code "merge lane story-content" (or run
   `bash tools/merge_lane.sh story-content`). It refuses with the reason if the lane touched other files,
   conflicts or fails `verify.sh`. It merges but never pushes.

## B1. Laptop autostart of the Claude session
1. `fish tools/install_autostart.fish` (no sudo). Creates `~/.config/systemd/user/ssz-claude.service`,
   enables and starts it. The session runs inside tmux "ssz" with
   `systemd-inhibit --what=idle:sleep:handle-lid-switch claude --remote-control "SSZ"`.
2. Look at it: `tmux attach -t ssz` (detach with Ctrl-b then d).
3. Stop for now: `systemctl --user stop ssz-claude.service`.
   Turn off for good: `systemctl --user disable --now ssz-claude.service` or `fish tools/install_autostart.fish remove`.
4. Logs: `journalctl --user -u ssz-claude.service -e`.
5. It restarts 15 s after claude exits for any reason (tmux hides the exit code, so "on failure" cannot be told apart).
   Use `systemctl --user stop`, not `/exit`, to stop it.
6. Optional, to start at boot before you log in: `loginctl enable-linger $USER` (asks for your password once).
7. The lid inhibitor works only while the service runs. Plug in power for lid-closed use.

## B2. Phone auto-sync (Termux)
1. Install **Termux** and **Termux:API** from F-Droid (same source for both, not Play Store). Open Termux:API once
   and allow notifications. Android Settings > Apps > Termux > Battery > Unrestricted (else Android kills it).
2. In Termux: `pkg update && pkg install git termux-api` then `termux-setup-storage` (allow storage).
3. `git clone https://github.com/Pinkypoopoo/sasti-sparkling-zero.git ~/sasti-sparkling-zero`
   then `cd ~/sasti-sparkling-zero && git checkout Pinkypoopoo-patch-1`.
4. `echo 'source ~/sasti-sparkling-zero/tools/termux/ssz-aliases.sh' >> ~/.bashrc` and reopen Termux.
5. `ssz-start` begins; it takes the wake lock, checks every 2 min, and on a new commit hard-resets to
   `origin/Pinkypoopoo-patch-1`, writes `build_id.json`, and notifies "SSZ build <hash> ready: <subject>".
   `ssz-stop`, `ssz-status`, `ssz-log` do what they say. This clone must stay read-only: the reset discards local edits.
6. Test: `termux-notification --title test --content hi` should pop up.

## B3. Auto-benchmark (in the game)
- The game reads `build_id.json` (made by ssz-watch, or by `tools/export_android.sh` into the APK). If that hash has not
  been measured on this phone yet, it waits for **5 s without touching the screen**, shows a toast and runs a short
  benchmark (20 s per region, 3 regions). Touching the screen during the run cancels it, and it tries again next idle.
- The result is saved to `Documents/ssz_bench/<device>_<hash>.json` (falls back to the app folder if Android blocks
  the Documents folder; then give the app "files and media" access).
- Tab 8 > "Auto benchmark a new build once the phone is idle" turns it off. PCs never run it.
- The APK built before this commit has no build id and will not auto-run. Rebuild with `bash tools/export_android.sh`.

## B4. Results upload (needs a GitHub token)
Create it at GitHub > Settings > Developer settings > Personal access tokens > **Fine-grained tokens** > Generate:
| Field | Value |
|---|---|
| Token name | `ssz-phone-bench` |
| Expiration | 90 days (calendar a renewal) |
| Resource owner | `Pinkypoopoo` |
| Repository access | **Only select repositories** > `sasti-sparkling-zero` |
| Permissions > Repository > **Contents** | **Read and write** |
| Everything else (Metadata is added read-only automatically) | No access |
Then in Termux:
```
printf '%s' 'github_pat_PASTE_HERE' > ~/.ssz_token
chmod 600 ~/.ssz_token
```
The token never goes in the repo. `ssz-report.sh` refuses a token file that is not `chmod 600`, hands the token to git through
a helper (not in a URL or argument), and only ever writes the orphan branch `bench-results` (folder `results/`) from its own
separate clone `~/.ssz-bench-repo`. A fine-grained token cannot be limited to one branch, so it could in principle push
elsewhere; if you want a hard stop, add a branch rule on GitHub (Settings > Rules > Rulesets) that blocks pushes to
`Pinkypoopoo-patch-1` and `main` for everyone except you.
**GitHub ruleset (do this once; it is the hard stop the local hook cannot give you).**
GitHub > repo `sasti-sparkling-zero` > Settings > Rules > Rulesets > New ruleset > **New branch ruleset**.
1. Ruleset for `main`:
   - Name `protect-main`, Enforcement status **Active**.
   - Bypass list: leave it **empty** (so nobody, including you, can push by accident; to change main later, edit the ruleset).
   - Target branches > Add target > **Include by pattern** > `main`.
   - Branch rules: tick **Restrict updates** (blocks every push) and **Restrict deletions**; also tick **Block force pushes**.
     (Merging through a pull request still needs the ruleset off or a bypass, which is the point.)
   - Create.
2. Ruleset for `Pinkypoopoo-patch-1`:
   - Name `protect-patch-1`, Enforcement **Active**, bypass list empty.
   - Target branches > Include by pattern > `Pinkypoopoo-patch-1`.
   - Branch rules: tick **Restrict deletions** and **Block force pushes**. Leave "Restrict updates" and
     "Require a pull request" **off**, or Claude Code and you could not push normal commits.
   - Create.
3. The phone token needs no change: it only needs to push `bench-results`, which no rule covers. If you ever add a rule for
   `bench-results`, do not enable "Restrict updates" on it.
4. Test (safe): `git push origin HEAD:refs/heads/main` should now be rejected by GitHub with "Repository rule violations".
   Only run it on a clone whose local hook you have not installed, or the hook will answer first (also a pass).
   Fine-grained token pushes to `main` are blocked by the same rule, so a leaked token cannot change main.

`ssz-watch` calls it every cycle; run it by hand with `bash ~/sasti-sparkling-zero/tools/termux/ssz-report.sh`.
Claude Code now reads the newest file from `origin/bench-results` at the start of every block (AGENTS.md section 4).

## C. Gemini worker
1. Installed for your user: `~/.npm-global/bin/gemini` (0.73.0). A system copy at `/usr/bin/gemini` also exists (0.64.0);
   yours comes first in PATH. Update with `npm install -g @google/gemini-cli`.
2. **Login with your second Google AI Pro account:** run `gemini` in a terminal, choose "Login with Google", finish the browser
   step. I could not tell which account the existing login on this laptop uses, so check with `/auth` inside `gemini`
   and switch if it is the first account. (The test below ran on whichever account that was.)
3. `fish tools/ask_gemini.fish "your question" [files...]` saves the answer to `ai_out/gemini_<timestamp>.md`
   (git-ignored) and prints the path. Text files go into the prompt; images and PDFs are attached. It runs from an empty
   scratch folder in read-only mode and I treat its answers as drafts (AGENTS.md section 6).

## D. Clipboard bridge (laptop <-> phone)
Laptop (GNOME, fish):
```
sudo pacman -S --needed gnome-shell-extension-gsconnect
gnome-extensions enable gsconnect@andyholmes.github.io
```
(Or install "GSConnect" from extensions.gnome.org in the browser; log out and in once.) Open the firewall for it:
`sudo firewall-cmd --permanent --add-service=kdeconnect; sudo firewall-cmd --reload` (only if you use firewalld).
Phone: install **KDE Connect** (Play Store or F-Droid), same Wi-Fi as the laptop, open it, tap the laptop name > Pair, accept on
the laptop (GNOME top-bar menu > Mobile Devices). Then enable "Clipboard" under the paired device's plugins on both sides.
Check: copy text on one device and paste on the other. Clipboard sync works while both are on the same network.

## Verified on the PC
- `shellcheck` clean on all bash scripts; `fish --no-execute` clean on both fish scripts; the systemd unit passes
  `systemd-analyze --user verify`.
- A sandbox test (14 checks) of the pre-push hook and `merge_lane.sh`: main blocked, no stamp blocked, stale or foreign tree
  blocked, stamped push ok, allowed lane merges, lane touching other files refused, failing verify undone.
- `perf_test.gd` covers the auto-benchmark decision (new hash, idle 5 s, repeat, busy, toggle, no build id, safe file name).
- Gemini test: three stills described (see ai_out, git-ignored).
- NOT verified (needs the real thing): the Termux scripts on a phone, the GitHub token and push to `bench-results`,
  the auto-benchmark on a phone (PENDING PHONE), GSConnect/KDE Connect, and the systemd service (I did not enable it, so I
  would not start a second Claude session on the laptop).
