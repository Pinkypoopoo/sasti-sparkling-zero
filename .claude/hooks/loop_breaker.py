#!/usr/bin/env python3
"""Loop guard for Claude Code (PostToolUse / PostToolUseFailure on Edit|Write|Bash).

Stops the turn only for a real loop:
  - the SAME step (same tool + same command or file) fails STEP_LIMIT times in a row without succeeding once
    (so 3 failures of one step are always allowed; the 4th stops);
  - ANY_LIMIT failures in a row across all steps with no success in between;
  - EDIT_LIMIT edits to one file with no successful command in between.
Never stops on a syntax/parse check or a single test script (the thing being iterated on): those failures are
reported back as feedback only. Everything else that fails gets a one-line "inspect before retrying" note.
"""
import json, os, re, sys

STEP_LIMIT = 4      # stop on the 4th consecutive failure of one step
ANY_LIMIT = 8       # stop on 8 failures in a row across different steps
EDIT_LIMIT = 20     # stop after 20 edits to one file with no successful command between; nudge every 6
ITERATE = re.compile(
    r"--check-only|py_compile|python3? -m pyflakes|\bbash -n\b|"
    r"res://tests/|\btests/[\w./-]+\.gd\b|_test\.gd\b|\bgdlint\b|\bgdformat --check\b"
)

data = json.load(sys.stdin)
event = data.get("hook_event_name", "")
sid = re.sub(r"[^a-zA-Z0-9_-]", "", data.get("session_id", "default")) or "default"
tool = data.get("tool_name", "unknown")
ti = data.get("tool_input", {}) or {}
raw = str(ti.get("command") or ti.get("file_path") or "none")
target = " ".join(raw.split())[:160]
step = f"{tool}:{target}"
state_path = f"/tmp/claude_loop_{sid}.json"

state = {"step_fails": {}, "any_fail": 0, "same_file_edits": 0, "last_file": ""}
if os.path.isfile(state_path):
    try:
        with open(state_path, "r", encoding="utf-8") as f:
            old = json.load(f)
        if isinstance(old.get("step_fails"), dict):
            state.update(old)
    except Exception:
        pass


def save_state():
    if len(state["step_fails"]) > 50:
        state["step_fails"] = dict(list(state["step_fails"].items())[-50:])
    with open(state_path + ".tmp", "w", encoding="utf-8") as f:
        json.dump(state, f)
    os.replace(state_path + ".tmp", state_path)


def stop(reason):
    print(json.dumps({"continue": False, "stopReason": reason}))
    sys.exit(0)


if event == "PostToolUse":
    state["any_fail"] = 0
    state["step_fails"].pop(step, None)
    if tool in ("Edit", "Write"):
        state["same_file_edits"] = state["same_file_edits"] + 1 if target == state["last_file"] else 1
        state["last_file"] = target
        save_state()
        edits = state["same_file_edits"]
        if edits >= EDIT_LIMIT:
            stop(f"CIRCUIT BREAKER: {edits} edits to {target} with no successful command in between.")
        if edits % 6 == 0:
            print(f"EDIT CHECK ({edits}/{EDIT_LIMIT}): run a check on {target} before more edits.", file=sys.stderr)
            sys.exit(2)
    else:
        state["same_file_edits"] = 0
        save_state()
    sys.exit(0)

if event == "PostToolUseFailure":
    if tool == "Bash" and ITERATE.search(raw):
        save_state()
        print("CHECK FAILED: read the error lines, fix, re-run (parse checks and tests never trip the breaker).", file=sys.stderr)
        sys.exit(2)
    n = state["step_fails"].get(step, 0) + 1
    state["step_fails"][step] = n
    state["any_fail"] += 1
    save_state()
    if n >= STEP_LIMIT:
        stop(f"CIRCUIT BREAKER: [{tool}: {target}] failed {n} times in a row.")
    if state["any_fail"] >= ANY_LIMIT:
        stop(f"CIRCUIT BREAKER: {state['any_fail']} failures in a row across steps (last [{tool}: {target}]).")
    print(f"LOOP GUARD (step {n}/{STEP_LIMIT - 1} allowed, run {state['any_fail']}/{ANY_LIMIT}): inspect the exact error before retrying.", file=sys.stderr)
    sys.exit(2)

sys.exit(0)
