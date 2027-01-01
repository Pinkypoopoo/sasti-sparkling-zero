#!/usr/bin/env bash
# =============================================================================
#  Sasti Sparkling Zero — verification gate
#  Usage:  bash verify.sh
#          GODOT_BIN=/path/to/godot bash verify.sh
#          SKIP_IMPORT=1 bash verify.sh      (fast re-run; import is NOT verified)
# =============================================================================
set -uo pipefail

REQUIRED_GODOT="4.7"
GODOT_BIN="${GODOT_BIN:-godot}"
TMP_DIR="$(mktemp -d)"
# override.cfg is written by the warnings gate and must never outlive the run.
trap 'rm -rf "$TMP_DIR"; [ -z "${ARMED_OVERRIDE:-}" ] || rm -f override.cfg' EXIT

# Environment noise that is not a project defect.
BENIGN='Unable to load fontconfig|Blender path is invalid'

fail() { echo; echo "VERIFY_FAILED: $*"; exit 1; }
ok()   { echo "  ok   $*"; }

# Anything in a Godot log that means the project is broken.
scan() { # $1 = gate label, $2 = log file
    local label="$1" log="$2" hits
    hits="$(grep -nE '^ERROR:|SCRIPT ERROR|Parse Error|Failed to load script|Failed loading resource|Cannot open file .res://\.godot/imported|Failed to correctly scale body|InputMap action .* doesn.t exist|same name as a built-in|Invalid access to property or key|Invalid get index|Invalid set index|Invalid call\.|Cannot convert argument' "$log" 2>/dev/null | grep -vE "$BENIGN" || true)"
    if [ -n "$hits" ]; then
        echo "$hits"
        fail "$label reported engine or script errors (see above)"
    fi
}

# --- GUARDRAIL 0: engine version ---------------------------------------------
echo "[0/7] engine"
command -v "$GODOT_BIN" >/dev/null 2>&1 \
    || fail "Godot not found. Install Godot ${REQUIRED_GODOT}.x or run: GODOT_BIN=/path/to/godot bash verify.sh"
GODOT_VER="$("$GODOT_BIN" --version 2>/dev/null | head -n1)"
case "$GODOT_VER" in
    "$REQUIRED_GODOT"*) ok "Godot $GODOT_VER" ;;
    *) fail "project targets Godot ${REQUIRED_GODOT}.x but '$GODOT_BIN --version' reported '$GODOT_VER'" ;;
esac

# --- GUARDRAIL 1: required files ---------------------------------------------
echo "[1/7] required files"
for f in combat_data.gd dash_vfx.gd character_body_3d.gd gesture_combat.gd dev_studio.gd world_story.gd flame_p5_pvp.gd smoke_test.gd data/story_nodes.json; do
    [ -f "$f" ] || fail "GUARDRAIL_VIOLATION: missing core file $f"
done
ok "8 core scripts + story data present"

# --- GUARDRAIL 2: feature presence (blocks silent AI deletions) ---------------
echo "[2/7] features"
REQUIRED_SIGNATURES=(
    "1. Camera & Physics:dev_studio.gd"
    "2. Profile & Dash:dev_studio.gd"
    "3. Move Slots:dev_studio.gd"
    "4. Spell Maker:dev_studio.gd"
    "5. Shaders & AI:dev_studio.gd"
    "6. World & Char Maker:dev_studio.gd"
    "7. World Map & Story:dev_studio.gd"
    "_register_input_actions:character_body_3d.gd"
    "apply_modular_clothing_slots:character_body_3d.gd"
    "_update_spring_bone_jiggle:character_body_3d.gd"
    "_setup_physical_ragdoll:character_body_3d.gd"
    "is_target_in_blade_arc:character_body_3d.gd"
    "spawn_arena_block:dash_vfx.gd"
    "spawn_story_rival:gesture_combat.gd"
    "try_vanish_counter_on_dash:gesture_combat.gd"
    "toggle_flame_awakening:flame_p5_pvp.gd"
    "host_custom_room:flame_p5_pvp.gd"
    "make_choice:world_story.gd"
    "8. Combat Feel:dev_studio.gd"
    "TUNING_SPEC:combat_data.gd"
    "tuning_get:combat_data.gd"
    "take_damage:character_body_3d.gd"
    "result_state:gesture_combat.gd"
    "reset_duel:gesture_combat.gd"
    "_pop_damage_number:gesture_combat.gd"
    "_boss_anim:gesture_combat.gd"
    "_move_body:gesture_combat.gd"
    "MAX_USER_BLOCKS:dash_vfx.gd"
    "COMBAT_TEST_PASS:combat_test.gd"
    "STORY_SCHEMA_PASS:story_test.gd"
    # V4: device quality tiers, SDF face pipeline, typed AI state, story loader
    "QUALITY_TIERS:combat_data.gd"
    "detect_quality_tier:combat_data.gd"
    "tier_profile:combat_data.gd"
    "apply_quality_tier:character_body_3d.gd"
    "sdf_face_tex:character_body_3d.gd"
    "face_sdf_enabled:character_body_3d.gd"
    "debris_cap:dash_vfx.gd"
    "AIState:gesture_combat.gd"
    "ai_state_label:gesture_combat.gd"
    "_cycle_quality_tier:dev_studio.gd"
    "_rebuild_combat_feel:dev_studio.gd"
    "load_story_data:world_story.gd"
    "save_state:world_story.gd"
    "paint_vertex_channels:build_models.py"
    "proxy_smooth_normals:build_models.py"
    # V5: safe legacy profile load, parkour wall-run, anime water, celestial eye,
    # NOBI_2D screen-space impact slash + 2-tone cel smoke
    "ensure_tuning:combat_data.gd"
    "wall_run_gate:character_body_3d.gd"
    "_apply_wall_run_velocity:character_body_3d.gd"
    "wall_run_enabled:combat_data.gd"
    "wall_kick_force:combat_data.gd"
    "WALL_RUN_MIN_SPEED:character_body_3d.gd"
    "_ledge_vault_clear:character_body_3d.gd"
    "_vault_onto_ledge:character_body_3d.gd"
    "_has_floor_below:character_body_3d.gd"
    "_push_water:character_body_3d.gd"
    "water_ripple_strength:combat_data.gd"
    "water_floor_enabled:combat_data.gd"
    "water_wave_height:combat_data.gd"
    "set_water_enabled:dash_vfx.gd"
    "spawn_cel_smoke:dash_vfx.gd"
    "trigger_impact_slash:gesture_combat.gd"
    "impact_slash_timer:gesture_combat.gd"
    "trigger_screen_slash:dash_vfx.gd"
    "ScreenSlash:dash_vfx.gd"
    "set_fx_budget:dash_vfx.gd"
    "impact_slash_enabled:combat_data.gd"
    "cel_smoke_density:combat_data.gd"
    "CELESTIAL_CONSTELLATION:dev_studio.gd"
    # V5 character pipeline: dependency-free GLB generator + contract test
    "Slot_VeilCloak_:tools/build_character.py"
    "_apply_wall_run_velocity:character_body_3d.gd"
    "CHARACTER_TEST_PASS:character_test.gd"
    # V6: touch-first Dev Studio (hidden tab bar, 2x4 pill grid, pause/god/copy)
    "MOBILE_TAB_LABELS:dev_studio.gd"
    "_select_tab:dev_studio.gd"
    "_sync_tab_pills:dev_studio.gd"
    "_build_mobile_theme:dev_studio.gd"
    "_apply_mobile_widgets:dev_studio.gd"
    "_set_paused:dev_studio.gd"
    "_set_sandbox_immortal:dev_studio.gd"
    "_export_all_values:dev_studio.gd"
)
for item in "${REQUIRED_SIGNATURES[@]}"; do
    sig="${item%%:*}"
    file="${item##*:}"
    grep -Fq "$sig" "$file" || fail "GUARDRAIL_VIOLATION: feature '$sig' was removed from $file"
done
ok "${#REQUIRED_SIGNATURES[@]} signatures intact"

# --- GUARDRAIL 2b: project invariants ---------------------------------------
echo "[2b/7] invariants"
# A merge or a stash pop that was committed half-done (AGENT_HANDOFF.md carried one for a day).
MARKERS="$(git grep -nE '^(<{7} |>{7} |={7}$)' -- . ':!docs/archive' 2>/dev/null | head -3)"
[ -z "$MARKERS" ] || fail "merge markers left in: $MARKERS"
# 60 Hz physics is only smooth on a 120-165 Hz panel WITH interpolation enabled.
grep -q "physics_interpolation=true" project.godot \
    || fail "physics/common/physics_interpolation is OFF: 60 Hz physics will micro-stutter on a 120 Hz+ panel"
# PhysicalBone3D under a non-uniformly scaled model root = 12 Jolt scale errors per swap.
if grep -q "PhysicalBone3D.new(" character_body_3d.gd; then
    fail "PhysicalBone3D reintroduced in character_body_3d.gd (Jolt rejects bones under a non-uniformly scaled model root)"
fi
# Enemy AI / projectiles must not run on the render tick (framerate-dependent speed).
if ! grep -q "func _physics_process" gesture_combat.gd; then
    fail "gesture_combat.gd lost its _physics_process: enemies and projectiles would run at render rate and speed up with refresh rate"
fi
# Wall-running must never tilt the capsule: only VisualRoot + the camera roll.
if grep -nE '^[[:space:]]*up_direction[[:space:]]*=' character_body_3d.gd | grep -vq 'Vector3\.UP'; then
    fail "up_direction is reassigned away from Vector3.UP (character_body_3d.gd): a tilted capsule slides down the wall"
fi
grep -q 'deg_to_rad(-8.0 \* wall_run_side)' character_body_3d.gd \
    || fail "wall-run camera roll lost its 8 degree limit"
grep -q '_ledge_vault_clear()' character_body_3d.gd \
    || fail "auto ledge-vault lost its chest/head clearance raycast"
ok "interpolation on, no physics bone bodies, combat on the physics tick, capsule stays upright"

# Hand-crafted art pipeline. A .blend inside models/ is imported by Godot as a
# mesh and ships broken into the mobile build; art/.gdignore keeps the sources
# out of the import scan entirely.
BLEND_IN_MODELS="$(find models -name '*.blend' 2>/dev/null || true)"
[ -z "$BLEND_IN_MODELS" ] \
    || fail "a .blend file lives inside models/ (move it to art/): $BLEND_IN_MODELS"
[ -f art/.gdignore ] \
    || fail "art/.gdignore is missing: Godot will try to import the .blend sources"
# No cyclic class_name hints inside the PvP module (it is attached at runtime).
if grep -q 'PlayerController' flame_p5_pvp.gd; then
    fail "flame_p5_pvp.gd reintroduced a cyclic PlayerController type hint"
fi
python3 -m py_compile art/export_handcrafted.py \
    || fail "art/export_handcrafted.py does not compile"
rm -rf art/__pycache__
ok "hand-crafted art: no .blend in models/, art/.gdignore present, exporter compiles"

# GDScript hygiene: these are compiler WARNINGS, so they never fail a headless boot
# and they were shipped twice already (snapped/scale shadowing in the phone log).
# The pattern also matches typed locals ("var scale: float = ...") - the second
# SHADOWED_VARIABLE_BASE_CLASS report from the 4.7.2 editor debugger.
SHADOW_HITS="$(grep -nE '^[[:space:]]*var[[:space:]]+(snapped|snappedf|size|scale|rotation|position|basis|transform|visible|velocity|lerp|clamp|abs|sign|min|max|str|range|print)([[:space:]]*:[^=]*)?[[:space:]]*=' ./*.gd 2>/dev/null || true)"
if [ -n "$SHADOW_HITS" ]; then
    echo "$SHADOW_HITS"
    fail "a local variable shadows a built-in (SHADOWED_VARIABLE): rename it"
fi
# SHADOWED_VARIABLE_BASE_CLASS also fires on a Control method PARAMETER, which the
# local-var pattern above never saw: 4.7.2 flagged _ink_quad(pos, size, slant) in
# dev_studio.gd (Control.size). Any parameter named size/position/scale/rotation
# fails here, so a rename cannot silently regress.
PARAM_SHADOW="$(grep -nE '^func [^(]*\([^)]*\b(size|position|scale|rotation)\b[^)]*\)' dev_studio.gd || true)"
if [ -n "$PARAM_SHADOW" ]; then
    echo "$PARAM_SHADOW"
    fail "a dev_studio.gd function parameter shadows a Control property (rename it, e.g. box_size / bar_size / panel_size)"
fi
# INT_AS_ENUM_WITHOUT_CAST: assigning int() straight to a typed enum var.
if grep -nE 'dash_style[[:space:]]*=[[:space:]]*int\(' ./*.gd 2>/dev/null | grep -v 'as DashStyle'; then
    fail "int assigned to an enum without an \`as DashStyle\` cast (INT_AS_ENUM_WITHOUT_CAST)"
fi
# Same rule for native engine enums (Viewport.MSAA is what 4.7.2 flagged).
if grep -nE '(msaa_3d|msaa_2d)[[:space:]]*=[[:space:]]*int\(' ./*.gd 2>/dev/null | grep -v 'as Viewport\.'; then
    fail "int assigned to a Viewport MSAA enum without an \`as Viewport.MSAA\` cast (INT_AS_ENUM_WITHOUT_CAST)"
fi
# UNUSED_PARAMETER: the ragdoll pose is a function of stepped_time, not the frame
# delta, so the argument must stay underscored or 4.7.2 warns on every boot.
grep -q 'func _update_ragdoll_bones(_dt: float)' character_body_3d.gd \
    || fail "character_body_3d.gd: _update_ragdoll_bones() must keep its unused frame arg as _dt (UNUSED_PARAMETER)"
# The camera rig is written from _process(); leaving it interpolated makes 4.7 log
# "[Physics interpolation] Interpolated Camera3D triggered from outside physics process".
grep -q 'PHYSICS_INTERPOLATION_MODE_OFF' character_body_3d.gd \
    || fail "character_body_3d.gd: the camera rig must opt out of physics interpolation or the Camera3D interpolation warning returns"
ok "no shadowed built-ins, no bare int-to-enum cast, camera rig off interpolation"

# Two agent toolchains read the same playbooks from two folders. Their YAML
# frontmatter differs on purpose; everything below it must match. .claude/ is
# gitignored, so CI and fresh clones have no mirrors to compare.
rule_body() { awk 'NR==1 && $0=="---" {skip=1; next} skip && $0=="---" {skip=0; next} !skip' "$1"; }
if [ -d .claude/rules ]; then
    for src in .agents/rules/*.md; do
        mirror=".claude/rules/$(basename "$src")"
        [ -f "$mirror" ] || fail "rules drift: $mirror is missing (mirror of $src)"
        if ! diff <(rule_body "$src") <(rule_body "$mirror") > "$TMP_DIR/rules.diff"; then
            cat "$TMP_DIR/rules.diff"
            fail "rules drift: $src and $mirror differ"
        fi
    done
    for mirror in .claude/rules/*.md; do
        [ -f ".agents/rules/$(basename "$mirror")" ] || fail "rules drift: $mirror has no source in .agents/rules/"
    done
    ok "rule playbooks match their .claude mirrors"
else
    echo "  skip rule mirror check (no local .claude/rules)"
fi

# Every agent must leave a handoff entry (protocol rule, enforced here so it
# cannot be skipped by the next model in the chain).
[ -f AGENT_HANDOFF.md ] || fail "AGENT_HANDOFF.md is missing, the AI handoff channel must exist"
grep -qE '=== AI HANDOFF|^### ?\[?2026-' AGENT_HANDOFF.md \
    || fail "AGENT_HANDOFF.md has no dated entry or '=== AI HANDOFF' packet"
ok "AGENT_HANDOFF.md present with a dated entry"

# --- GUARDRAIL 3: assets actually import -------------------------------------
echo "[3/7] asset import"
# A .blend anywhere in the import path aborts the whole import batch (verified on 4.7).
STRAY_BLEND="$(find . -name '*.blend' -not -path './art/*' -not -path './.godot/*' 2>/dev/null | head -n1)"
[ -z "$STRAY_BLEND" ] || fail "blender source inside the import path: $STRAY_BLEND - move it to art/ (it aborts headless asset import)"

if [ "${SKIP_IMPORT:-0}" = "1" ]; then
    echo "  WARN import skipped (SKIP_IMPORT=1) — assets are NOT verified"
else
    "$GODOT_BIN" --headless --path . --import > "$TMP_DIR/import.log" 2>&1
    IMPORT_RC=$?
    scan "asset import" "$TMP_DIR/import.log"
    [ "$IMPORT_RC" -eq 0 ] || fail "asset import exited with $IMPORT_RC"
    for glb in models/*.glb; do
        [ -f "$glb" ] || continue
        dest="$(grep -o 'res://\.godot/imported/[^"]*' "$glb.import" 2>/dev/null | head -n1)"
        if [ -z "$dest" ] || [ ! -f "${dest#res://}" ]; then
            fail "$glb did not import (expected ${dest:-no import path}) - open the project once in the Godot editor"
        fi
    done
    ok "models/*.glb imported"
fi

# --- The tests run side by side, each in a home of its own (saves, profiles, records), so none sees another's files. The sections below only
# ask for the results, in their old order. Tests that live by the clock (real time, two processes) begin when the others have all started and
# at most two still run, three at a time. What measures milliseconds (stall), exports a pack or writes override.cfg (warnings) runs alone, after them.
# GATE_JOBS=1 brings back one after the other.
if [ -z "${GATE_JOBS:-}" ]; then # half the threads, and never more than fit into the free memory (0.6 GB each)
    GATE_JOBS=$(( $(nproc) / 2 ))
    FREE_JOBS=$(( $(awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo 2>/dev/null || echo 4000) / 600 ))
    [ "$GATE_JOBS" -le "$FREE_JOBS" ] || GATE_JOBS=$FREE_JOBS
    [ "$GATE_JOBS" -ge 1 ] || GATE_JOBS=1
fi
POOL=(   # log|arguments, the longest first
    "arena|--fixed-fps 60 --script res://arena_test.gd -- walls0"
    "arena1|--fixed-fps 60 --script res://arena_test.gd -- walls1"
    "arena2|--fixed-fps 60 --script res://arena_test.gd -- walls2"
    "arena3|--fixed-fps 60 --script res://arena_test.gd -- views"
    "moves|--fixed-fps 60 --script res://moves_test.gd -- half0"
    "moves2|--fixed-fps 60 --script res://moves_test.gd -- half1"
    "feel|--fixed-fps 60 --script res://feel_test.gd"
    "hits|--fixed-fps 60 --script res://hits_test.gd"
    "close|--fixed-fps 60 --script res://close_test.gd"
    "steps|--fixed-fps 60 --script res://steps_test.gd"
    "eyes|--fixed-fps 60 --script res://eyes_test.gd"
    "signs|--fixed-fps 60 --script res://signs_test.gd"
    "studio|--fixed-fps 60 --script res://studio/studio_test.gd"
    "blast|--fixed-fps 60 --script res://blast_test.gd"
    "wall|--fixed-fps 60 --script res://wall_test.gd"
    "weapon|--fixed-fps 60 --script res://weapon_test.gd"
    "run|--fixed-fps 60 --script res://run_test.gd"
    "keys|--fixed-fps 60 --script res://keys_test.gd"
    "pair|--fixed-fps 60 --script res://pair_test.gd"
    "contact|--fixed-fps 60 --script res://contact_test.gd"
    "f15|--script res://f15_test.gd"
    "touch_layout|--fixed-fps 60 --script res://touch_layout_test.gd"
    "stats|--fixed-fps 60 --script res://stats_test.gd"
    "look|--fixed-fps 60 --script res://look_test.gd"
    "combat|--fixed-fps 60 --script res://combat_test.gd"
    "target|--fixed-fps 60 --script res://target_test.gd"
    "fight|--fixed-fps 60 --script res://fight_test.gd"
    "face|--fixed-fps 60 --script res://face_test.gd"
    "vrm_rt|--fixed-fps 60 --script res://vrm_runtime_test.gd"
    "chars|--script res://character_test.gd"
    "story|--script res://story_test.gd"
    "light|--script res://lighting_test.gd"
    "punch|--fixed-fps 60 --script res://punch_test.gd"
    "magic|--fixed-fps 60 --script res://magic_test.gd"
    "vrm|--fixed-fps 60 --script res://vrm_test.gd"
    "a4|--fixed-fps 60 --script res://a4_test.gd"
    "ios|--script res://ios_test.gd"
    "bake|--script res://tools/bake_arenas.gd -- --check"
)
CLOCK=(
    "teach|--script res://teach_test.gd"
    "perf|--script res://perf_test.gd"
    "menu|--script res://menu_test.gd"
    "online|bash tools/pvp_online_test.sh"
    "touch|--script res://touch_test.gd"
    "bots|bash tools/bot_match_test.sh"
    "sound|--script res://sound_test.gd"
    "smoke|--script res://smoke_test.gd"
)
run_one() { # $1 = log|arguments
    local n="${1%%|*}" a="${1#*|}" t0 rc
    t0=$(date +%s%N)
    mkdir -p "$TMP_DIR/home/$n"
    # shellcheck disable=SC2086
    if [ "${a#bash }" != "$a" ]; then
        XDG_DATA_HOME="$TMP_DIR/home/$n" $a "$TMP_DIR/$n" > "$TMP_DIR/$n.out" 2>&1
    else
        XDG_DATA_HOME="$TMP_DIR/home/$n" timeout 900 "$GODOT_BIN" --headless --path . $a > "$TMP_DIR/$n.log" 2>&1 # a test that never ends is a failed test
    fi
    rc=$?
    echo "$(( ($(date +%s%N) - t0) / 1000000 )) $n" >> "$TMP_DIR/times"
    echo $rc > "$TMP_DIR/$n.rc"
}
room_for() { while [ "$(jobs -rp | wc -l)" -ge "$1" ]; do wait -n; done; }
result() { # $1 = log; sets $? to the exit code of that test
    [ -f "$TMP_DIR/$1.rc" ] || fail "the test behind $1.log never ran"
    return "$(cat "$TMP_DIR/$1.rc")"
}
echo "[3a] ${#POOL[@]} tests, $GATE_JOBS at once, then $((${#CLOCK[@]} + 1)) by the clock"
GATE_T0=$SECONDS
for ROW in "${POOL[@]}"; do room_for "$GATE_JOBS"; run_one "$ROW" & done
CLOCK_JOBS=$(( GATE_JOBS < 5 ? GATE_JOBS : 5 ))
[ "$GATE_JOBS" -lt 3 ] || room_for 3
for ROW in "${CLOCK[@]}"; do room_for "$CLOCK_JOBS"; run_one "$ROW" & done
[ "$GATE_JOBS" -lt 3 ] || room_for 3 # two copies of the game that measure each other to the tenth of a second: when the laptop is nearly free
run_one "pvp|bash tools/pvp_net_test.sh" &
wait
ok "$((SECONDS - GATE_T0)) s side by side; the longest: $(sort -rn "$TMP_DIR/times" | head -5 | awk '{printf "%s %.0f s, ", $2, $1 / 1000}')"

# The import above can pass while the model quietly loses a bone or a Slot_ node,
# so the engine-facing names get their own check.
echo "[3b/7] character contract"
result chars
CHARS_RC=$?
scan "character contract" "$TMP_DIR/chars.log"
grep -q "CHARACTER_TEST_PASS" "$TMP_DIR/chars.log" \
    || fail "character contract test failed (exit $CHARS_RC): $(grep -m2 'FAIL' "$TMP_DIR/chars.log" | tr '\n' ' ')"
ok "hero + boss expose the bones, Slot_ nodes and clips the engine asks for"

# --- GUARDRAIL 4: headless boot ----------------------------------------------
echo "[4/7] headless boot (120 frames)"
"$GODOT_BIN" --headless --path . --quit-after 120 > "$TMP_DIR/boot.log" 2>&1
scan "headless boot" "$TMP_DIR/boot.log"
ok "booted clean"

# --- GUARDRAIL 5: smoke test (touch input + dev panel) -----------------------
echo "[5/7] smoke test"
result smoke
SMOKE_RC=$?
scan "smoke test" "$TMP_DIR/smoke.log"
grep -q "SMOKE_TEST_PASS" "$TMP_DIR/smoke.log" \
    || fail "smoke test did not reach SMOKE_TEST_PASS (exit $SMOKE_RC)"
ok "touch input + dev panel"

# --- GUARDRAIL 6: combat loop (damage, KO, retry, tuning, save/load) ---------
echo "[6/7] combat loop"
result combat
COMBAT_RC=$?
# The dummy renderer (servers/rendering/dummy) logs a null theme/font material when
# fontconfig is missing in CI. That file only exists in --headless builds, so the
# message cannot occur on the mobile/Vulkan renderer. Drop only that exact pair of
# lines; the same message from any other source still fails the gate below.
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/combat.log"
scan "combat loop" "$TMP_DIR/combat.log"
grep -q "COMBAT_TEST_PASS" "$TMP_DIR/combat.log" \
    || fail "combat loop test did not reach COMBAT_TEST_PASS (exit $COMBAT_RC)"
ok "combat checks (hit, combo, KO, retry, immortal, defeat, tuning, tiers, menu)"

# --- GUARDRAIL 7: story schema ----------------------------------------------
echo "[7/7] story schema"
result story
STORY_RC=$?
scan "story schema" "$TMP_DIR/story.log"
grep -q "STORY_SCHEMA_PASS" "$TMP_DIR/story.log" \
    || fail "story schema test did not reach STORY_SCHEMA_PASS (exit $STORY_RC): $(grep -m2 'FAIL' "$TMP_DIR/story.log" | tr '\n' ' ')"
ok "data/story_nodes.json valid (origins, nodes, choices, links)"

# --- GUARDRAIL 8: anime lighting ---------------------------------------------
echo "[8] lighting"
result light
LIGHT_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/light.log"
scan "lighting" "$TMP_DIR/light.log"
grep -q "LIGHTING_TEST_PASS" "$TMP_DIR/light.log" \
    || fail "lighting test did not reach LIGHTING_TEST_PASS (exit $LIGHT_RC): $(grep -m2 'FAIL' "$TMP_DIR/light.log" | tr '\n' ' ')"
ok "key light math, shader wiring, tunables round-trip, no post effects"

# --- GUARDRAIL 9: performance HUD + benchmark --------------------------------
echo "[9] performance overlay + benchmark"
result perf
PERF_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/perf.log"
scan "perf" "$TMP_DIR/perf.log"
grep -q "PERF_TEST_PASS" "$TMP_DIR/perf.log" \
    || fail "perf test did not reach PERF_TEST_PASS (exit $PERF_RC): $(grep -m2 'FAIL' "$TMP_DIR/perf.log" | tr '\n' ' ')"
ok "overlay reports its metrics, 5 s per region benchmark runs and restores the profile"

# --- GUARDRAIL 10: F1.5 frame & clarity --------------------------------------
echo "[10] frame & clarity"
result f15
F15_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/f15.log"
scan "frame & clarity" "$TMP_DIR/f15.log"
grep -q "F15_TEST_PASS" "$TMP_DIR/f15.log" \
    || fail "frame & clarity test did not reach F15_TEST_PASS (exit $F15_RC): $(grep -m2 'FAIL' "$TMP_DIR/f15.log" | tr '\n' ' ')"
ok "shared cel arena batch, ring rules, framing, Player HUD, shader warm-up"

# --- GUARDRAIL 11: arena walls + camera zones --------------------------------
echo "[11] arena walls + camera zones"
for HALF in arena arena1 arena2 arena3; do # the walls of each arena, the views
    result $HALF
    ARENA_RC=$?
    sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/$HALF.log"
    scan "arena" "$TMP_DIR/$HALF.log"
    grep -q "ARENA_TEST_PASS" "$TMP_DIR/$HALF.log" \
        || fail "arena test did not reach ARENA_TEST_PASS (exit $ARENA_RC): $(grep -m2 'FAIL' "$TMP_DIR/$HALF.log" | tr '\n' ' ')"
done
ok "visible walls hold in 8 directions, nothing moves the player, zones own the camera"

# --- GUARDRAIL 12: anime look kit ---------------------------------------------
echo "[12] anime look kit"
result look
LOOK_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/look.log"
scan "look" "$TMP_DIR/look.log"
grep -q "LOOK_TEST_PASS" "$TMP_DIR/look.log" \
    || fail "look test did not reach LOOK_TEST_PASS (exit $LOOK_RC): $(grep -m2 'FAIL' "$TMP_DIR/look.log" | tr '\n' ' ')"
ok "valid looks, shared materials, painted shadows, effects under 35% of the screen"

# --- GUARDRAIL 13: hand-drawn punches ----------------------------------------
echo "[13] hand-drawn punches"
result punch
PUNCH_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/punch.log"
scan "punch" "$TMP_DIR/punch.log"
grep -q "PUNCH_TEST_PASS" "$TMP_DIR/punch.log" \
    || fail "punch test did not reach PUNCH_TEST_PASS (exit $PUNCH_RC): $(grep -m2 'FAIL' "$TMP_DIR/punch.log" | tr '\n' ' ')"
ok "fists, smears, pooled copies, cloak clamp, hero.glb budget"

# --- GUARDRAIL 16: fight direction -------------------------------------------
echo "[16] fight direction"
result fight
FIGHT_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/fight.log"
scan "fight direction" "$TMP_DIR/fight.log"
grep -q "FIGHT_TEST_PASS" "$TMP_DIR/fight.log" \
    || fail "fight direction test did not reach FIGHT_TEST_PASS (exit $FIGHT_RC): $(grep -m2 'FAIL' "$TMP_DIR/fight.log" | tr '\n' ' ')"
ok "every shader graded, grades cut and restore cleanly"

# --- GUARDRAIL 17: elemental magic -------------------------------------------
echo "[17] elemental magic"
result magic
MAGIC_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/magic.log"
scan "elemental magic" "$TMP_DIR/magic.log"
grep -q "MAGIC_TEST_PASS" "$TMP_DIR/magic.log" \
    || fail "magic test did not reach MAGIC_TEST_PASS (exit $MAGIC_RC): $(grep -m2 'FAIL' "$TMP_DIR/magic.log" | tr '\n' ' ')"
ok "4 elements x 3 intensities: size, speed, mana, effects, no orphans"

# --- GUARDRAIL 18: VRM fighters -------------------------------------------
echo "[18] VRM fighters"
result vrm
VRM_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/vrm.log"
scan "VRM fighters" "$TMP_DIR/vrm.log"
grep -q "VRM_TEST_PASS" "$TMP_DIR/vrm.log" \
    || fail "VRM test did not reach VRM_TEST_PASS (exit $VRM_RC): $(grep -m2 'FAIL' "$TMP_DIR/vrm.log" | tr '\n' ' ')"
ok "converted VRM fighters: budgets (20k / 6k tris, 12 draw calls), rig names, slots, palette, springs"

# --- GUARDRAIL 19: VRM fighter in the live player ------------------------------
echo "[19] VRM runtime"
result vrm_rt
VRMRT_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/vrm_rt.log"
scan "VRM runtime" "$TMP_DIR/vrm_rt.log"
grep -q "VRM_RUNTIME_TEST_PASS" "$TMP_DIR/vrm_rt.log" \
    || fail "VRM runtime test did not reach VRM_RUNTIME_TEST_PASS (exit $VRMRT_RC): $(grep -m2 'FAIL' "$TMP_DIR/vrm_rt.log" | tr '\n' ' ')"
ok "VRM fighter live: toggle, retargeted clips (<=12 deg), palette cel + face materials, near-cut, LOW LOD, spring cap, slots"

# --- GUARDRAIL 25: main menu + fighter select -------------------------------------
echo "[25] main menu"
result menu
MENU_RC=$?
sed -i '/^ERROR: Parameter "material" is null\.$/{N;/at: material_get_instance_shader_parameters (servers\/rendering\/dummy\//d}' "$TMP_DIR/menu.log"
scan "main menu" "$TMP_DIR/menu.log"
grep -q "MENU_TEST_PASS" "$TMP_DIR/menu.log" \
    || fail "menu test did not reach MENU_TEST_PASS (exit $MENU_RC): $(grep -m2 'FAIL' "$TMP_DIR/menu.log" | tr '\n' ' ')"
ok "boot > menu > each built fighter > fight > result > menu, back button, training, no leaked nodes"

# --- GUARDRAIL 20: no combat event stalls a frame -------------------------------
echo "[20] frame stalls"
"$GODOT_BIN" --headless --path . --script res://stall_test.gd > "$TMP_DIR/stall.log" 2>&1
STALL_RC=$?
scan "frame stalls" "$TMP_DIR/stall.log"
grep -q "STALL_TEST_PASS" "$TMP_DIR/stall.log" \
    || fail "stall test did not reach STALL_TEST_PASS (exit $STALL_RC): $(grep -m2 'FAIL' "$TMP_DIR/stall.log" | tr '\n' ' ')"
ok "rival counters, deflects, flame awakening, swipes: worst frame < 50 ms in all three regions"

# --- GUARDRAIL 21: LAN PvP over loopback (Block M) --------------------------------
echo "[21] LAN PvP"
for PERM in internet vibrate access_network_state access_wifi_state change_wifi_multicast_state; do
    grep -q "^permissions/$PERM=true" export_presets.cfg \
        || fail "the Android preset lacks permissions/$PERM=true (no network socket, or no vibration, without it)"
done
result pvp
PVP_RC=$?
grep -q "PVP_NET_ALL_PASS" "$TMP_DIR/pvp.out" \
    || { grep -E 'FAIL|PVP_NET' "$TMP_DIR/pvp.out" | head -8; fail "the two-process PvP test did not pass (exit $PVP_RC)"; }
ok "network permissions in the preset; host + client over loopback: link, wrong password, sync, hit/damage parity, KO, rematch (either side first), lobby pause, 0 errors"

# --- GUARDRAIL 28: online rooms over a local relay ---------------------------------
echo "[28] online rooms"
command -v node > /dev/null || fail "node is missing: the relay gate runs relay/local.mjs with it"
result online
grep -q "PVP_ONLINE_ALL_PASS" "$TMP_DIR/online.out" \
    || { grep -E 'FAIL|relay:' "$TMP_DIR/online.out" | head -8; fail "the online match over the local relay did not pass"; }
ok "relay rules (full, wrong code, rate limits, seats) and a match through 100 ms, jitter and a cut line: blows count once, 30 packets/s at most"

# --- GUARDRAIL 35: two bots in one online match (real time) -------------------------
echo "[35] two bots"
bash -n tools/bot_match.sh || fail "tools/bot_match.sh has a syntax error"
result bots
grep -q "BOT_MATCH_TEST_PASS" "$TMP_DIR/bots.out" \
    || { tail -8 "$TMP_DIR/bots.out"; fail "two copies of the game did not agree on the match their bots played"; }
python3 -I tools/atk_report.py tools/fixtures/atk_person.log tools/fixtures/atk_other.log > "$TMP_DIR/atk.txt" 2>&1
grep -q "5  presses meant for ATK" "$TMP_DIR/atk.txt" && grep -q "on the other phone: hit 1" "$TMP_DIR/atk.txt" && grep -q "1 x lost: still stunned when the buffer ran out" "$TMP_DIR/atk.txt" \
    && grep -q "1 x lost: stopped by a hit before contact" "$TMP_DIR/atk.txt" && grep -q "beside the pad" "$TMP_DIR/atk.txt" && grep -q "still counts as down" "$TMP_DIR/atk.txt" \
    || fail "tools/atk_report.py loses a press: $(head -12 "$TMP_DIR/atk.txt" | tr '\n' ' ')"
ok "a round to the KO over the relay: both sides agree on health, places and the winner, no trace in the save; falsified logs are caught"

# --- GUARDRAIL 22: remote bench tooling (Wi-Fi ADB) -------------------------------
echo "[22] remote bench tooling"
bash -n tools/remote_bench.sh || fail "tools/remote_bench.sh has a syntax error"
grep -q -- "--latest" tools/publish_apk.sh && grep -q "APK_DIRECT" tools/publish_apk.sh || fail "tools/publish_apk.sh no longer marks the newest APK as Latest / prints the direct link"
bash -n tools/post_patch_check.sh || fail "tools/post_patch_check.sh has a syntax error"
grep -q "ADB_LOST" tools/post_patch_check.sh && grep -q "PHONE_LOCKED" tools/post_patch_check.sh && grep -q 'phone_ready "before the bench"' tools/post_patch_check.sh \
    || fail "post_patch_check.sh lost its awake / unlocked / adb-lost check before the bench"
grep -q "post_patch_check.sh" tools/export_patch.sh || fail "export_patch.sh no longer runs the post-publish phone check"
SSZ_NO_POST=1 bash tools/post_patch_check.sh abc1234 | grep -q "skipped" || fail "post_patch_check.sh ignores SSZ_NO_POST=1"
python3 -I tools/bench_line.py tools/fixtures/remote_bench_ab_synthetic.json --patch abc1234 | grep -q "avg .* fps | 1% low .* | GPU .* ms" || fail "tools/bench_line.py lost its one-line format"
grep -q "without a process" tools/remote_bench.sh && grep -q "for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15" tools/remote_bench.sh \
    || fail "tools/remote_bench.sh lost the ~15 s wait for the game process after launch (the pidof race)"
python3 -I tools/bench_summary.py tools/fixtures/remote_bench_ab_synthetic.json --serial test --thermal-before "none, battery 30 C" --thermal-after "light, battery 33 C" > "$TMP_DIR/bench_summary.md" 2>&1 \
    || fail "tools/bench_summary.py failed on its fixture: $(head -3 "$TMP_DIR/bench_summary.md")"
grep -q "switched above 60: \*\*yes\*\*" "$TMP_DIR/bench_summary.md" && grep -q "| outlines | 1.60 (-0.41) |" "$TMP_DIR/bench_summary.md" \
    && grep -q "Thermal: before none, battery 30 C, after light, battery 33 C" "$TMP_DIR/bench_summary.md" \
    || fail "the bench summary lost the refresh answer, an A/B delta or the thermal line: $(head -12 "$TMP_DIR/bench_summary.md" | tr '\n' ' ')"
bash -n tools/bench_looks.sh || fail "tools/bench_looks.sh has a syntax error"
python3 -I tools/bench_table.py tools/fixtures/remote_bench_ab_synthetic.json | grep -q "INK_CATHEDRAL avg" || fail "tools/bench_table.py failed on the fixture"
python3 -I tools/stutter_report.py tools/fixtures/stutter_synthetic.json --frames 1 > "$TMP_DIR/stutter.txt" 2>&1
grep -q "1 of 3 slow frames: script: effects, 40.0 ms too long on average; without it 1% low 30.6" "$TMP_DIR/stutter.txt" && grep -q "ui: HUD drawing, 30.0 ms" "$TMP_DIR/stutter.txt" && grep -q "with shader compile: 1 surface" "$TMP_DIR/stutter.txt" \
    || fail "tools/stutter_report.py blames the wrong thing: $(head -8 "$TMP_DIR/stutter.txt")"
# A phone that is low, warm, saving or throttled is not benched: asked of a made-up phone.
cat > "$TMP_DIR/fake_adb" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    devices) printf 'List of devices attached\n%b\n' "${FAKE_LIST:-fake\tdevice}"; exit ;;
    mdns | connect) exit 1 ;;
esac
printf 'Current Battery Service state:\n  status: 2\n  level: %s\n  temperature: %s\nBattery Saver is currently: %s\nThermal Status: %s\n' $FAKE_PHONE
EOF
chmod +x "$TMP_DIR/fake_adb"
phone_says() { FAKE_PHONE="$1" ADB="$TMP_DIR/fake_adb" bash tools/phone_state.sh fake --ready; }
phone_says "60 301 OFF 0" > "$TMP_DIR/phone.txt" && grep -q "^60 % 30.1 C charging saver:OFF heat:none" "$TMP_DIR/phone.txt" || fail "tools/phone_state.sh refuses a phone that is fit: $(cat "$TMP_DIR/phone.txt")"
for PHONE in "40 301 OFF 0" "60 370 OFF 0" "60 301 ON 0" "60 301 OFF 2"; do
    if phone_says "$PHONE" > /dev/null; then fail "tools/phone_state.sh lets a phone be benched at (level, heat, saver, throttled) $PHONE"; fi
done
# A phone is found over USB or Wi-Fi, and "plugged in but not visible to adb" is not called "not connected".
mkdir -p "$TMP_DIR/usb/1-1"; echo fakeserial > "$TMP_DIR/usb/1-1/serial"; echo Phone > "$TMP_DIR/usb/1-1/product"
echo "myphone fakeserial 127.0.0.9:5555" > "$TMP_DIR/phones"
where_is() { FAKE_LIST="$1" ADB="$TMP_DIR/fake_adb" SSZ_PHONES="$TMP_DIR/phones" SSZ_USB_SYS="$2" SSZ_KERNEL_LOG="$3" bash tools/find_phone.sh myphone; }
[ "$(where_is 'fakeserial\tdevice' "$TMP_DIR/usb" true)" = "READY  adb -s fakeserial" ] && [ "$(where_is '127.0.0.9:5555\tdevice' "$TMP_DIR/usb" true)" = "READY  adb -s 127.0.0.9:5555" ] || fail "tools/find_phone.sh does not find a phone by serial and by Wi-Fi address"
[[ "$(where_is 'fakeserial\tunauthorized' "$TMP_DIR/usb" true || true)" == UNAUTHORIZED* && "$(where_is ' ' "$TMP_DIR/usb" true || true)" == PLUGGED_NOT_VISIBLE* && "$(where_is ' ' "$TMP_DIR/none" true || true)" == NOT_CONNECTED* ]] \
    || fail "tools/find_phone.sh mixes up plugged in and not connected"
grep -q 'phone_state.sh "$S" --ready' tools/post_patch_check.sh && grep -q -- '--ready' tools/bench_looks.sh || fail "a bench no longer asks whether the phone is fit for it"
if grep -nE 'logcat -c|adb.* uninstall|shell rm |kill-server' tools/*.sh; then fail "a tool deletes something on a phone"; fi
ok "remote_bench.sh parses; the summary shows refresh switched, A/B GPU deltas and thermal before/after; several looks fit one table; a low, warm or saving phone is not benched, a phone is found over USB or Wi-Fi, nothing on a phone is deleted"

# --- GUARDRAIL 23: OTA patch -------------------------------------------------------
echo "[23] OTA patch"
bash -n tools/patch_rehearsal.sh && grep -q -- '--export-patch' tools/export_patch.sh && grep -q 'patch_rehearsal.sh' tools/export_patch.sh || fail "export_patch.sh no longer exports changed files only, or skips the boot rehearsal"
bash -n tools/export_patch.sh && bash -n tools/make_patch.sh && bash -n tools/native_fp.sh && bash -n tools/apk_update_rehearsal.sh || fail "an OTA tooling script has a syntax error"
[ "$(grep -n 'apk_update_rehearsal.sh ||' tools/export_android.sh | cut -d: -f1)" -lt "$(grep -n 'bash tools/publish_apk.sh' tools/export_android.sh | cut -d: -f1)" ] || fail "export_android.sh publishes an APK without rehearsing the update of the published one"
FP_A="$(bash tools/native_fp.sh)"; FP_B="$(bash tools/native_fp.sh)"
[ -n "$FP_A" ] && [ "$FP_A" = "$FP_B" ] || fail "tools/native_fp.sh is empty or not stable"
OTA_BUILD_BAK="$TMP_DIR/build_id.json.bak"
if [ -f build_id.json ]; then cp build_id.json "$OTA_BUILD_BAK"; else : > "$OTA_BUILD_BAK.none"; fi
printf '{"hash": "otagate", "apk": "otagate", "seq": 999999, "native_fp": "%s", "subject": "verify gate patch"}\n' "$FP_A" > build_id.json
"$GODOT_BIN" --headless --path . --export-pack "Android 144Hz Standalone" "$TMP_DIR/ota_patch.pck" > "$TMP_DIR/ota_export.log" 2>&1
OTA_EXPORT_RC=$?
if [ -f "$OTA_BUILD_BAK" ]; then cp "$OTA_BUILD_BAK" build_id.json; else rm -f build_id.json; fi
[ $OTA_EXPORT_RC -eq 0 ] && [ -s "$TMP_DIR/ota_patch.pck" ] || fail "the OTA patch pack did not export: $(grep -m2 -E 'ERROR|error' "$TMP_DIR/ota_export.log" | tr '\n' ' ')"
"$GODOT_BIN" --headless --fixed-fps 60 --path . --script res://ota_test.gd -- "$TMP_DIR/ota_patch.pck" otagate > "$TMP_DIR/ota.log" 2>&1
scan "OTA patch" "$TMP_DIR/ota.log"
grep -q "OTA_TEST_PASS" "$TMP_DIR/ota.log" \
    || fail "the OTA test did not reach OTA_TEST_PASS: $(grep -m3 'FAIL' "$TMP_DIR/ota.log" | tr '\n' ' ')"
ok "a patch exports, verifies (sha256), mounts headless, and changes the build id; decisions, rollback and previous-pack rules hold"

# --- GUARDRAIL 24: A4 animation technique ------------------------------------------
echo "[24] A4 animation technique"
result a4
scan "A4 animation" "$TMP_DIR/a4.log"
grep -q "A4_TEST_PASS" "$TMP_DIR/a4.log" \
    || fail "the A4 test did not reach A4_TEST_PASS: $(grep -m3 'FAIL' "$TMP_DIR/a4.log" | tr '\n' ' ')"
ok "key clips hold on twos/threes, key poses move the torso, the smear ribbon is one strip, an impact frame freezes poses, held drawings lock the shadow"

# --- GUARDRAIL 26: contact sync -----------------------------------------------
echo "[26] contact sync"
result contact
scan "contact sync" "$TMP_DIR/contact.log"
grep -q "CONTACT_TEST_PASS" "$TMP_DIR/contact.log" \
    || fail "the contact test did not reach CONTACT_TEST_PASS: $(grep -m3 'FAIL' "$TMP_DIR/contact.log" | tr '\n' ' ')"
ok "every fighter, every move: damage, hitstop and the contact drawing share one tick; quick taps queue, a dash or a hit cancels"

# --- GUARDRAIL 27: fighter stats ----------------------------------------------
echo "[27] fighter stats"
result stats
scan "fighter stats" "$TMP_DIR/stats.log"
grep -q "STATS_TEST_PASS" "$TMP_DIR/stats.log" \
    || fail "the stats test did not reach STATS_TEST_PASS: $(grep -m3 'FAIL' "$TMP_DIR/stats.log" | tr '\n' ' ')"
ok "health, damage, reach, wind-ups and the unique trait of every selectable fighter reach the fight, player and rival"

# --- GUARDRAIL 29: sound ---------------------------------------------------------
echo "[29] sound"
result sound
scan "sound" "$TMP_DIR/sound.log"
grep -q "SOUND_TEST_PASS" "$TMP_DIR/sound.log" \
    || fail "the sound test did not reach SOUND_TEST_PASS: $(grep -m3 'FAIL' "$TMP_DIR/sound.log" | tr '\n' ' ')"
ok "41 licensed CC0 files, eight and more at once, a parry never cuts a punch, own volumes, a looping track per arena, ducking, whoosh then crack + thud"

# --- GUARDRAIL 30: touch (real time) ------------------------------------------
echo "[30] touch"
result touch
TOUCH_RC=$?
scan "touch" "$TMP_DIR/touch.log"
grep -q "TOUCH_TEST_PASS" "$TMP_DIR/touch.log" \
    || fail "touch test did not reach TOUCH_TEST_PASS (exit $TOUCH_RC): $(grep -m2 'FAIL' "$TMP_DIR/touch.log" | tr '\n' ' ')"
ok "one swipe is one strike at 45 and 60 fps, quick swipes all count, a guard let go strikes nothing"

# --- GUARDRAIL 31: two fighters -------------------------------------------------
echo "[31] two fighters"
result pair
PAIR_RC=$?
scan "two fighters" "$TMP_DIR/pair.log"
grep -q "PAIR_TEST_PASS" "$TMP_DIR/pair.log" \
    || fail "the two-fighters test did not reach PAIR_TEST_PASS (exit $PAIR_RC): $(grep -m3 'FAIL' "$TMP_DIR/pair.log" | tr '\n' ' ')"
ok "nobody stands on a head (off within 0.3 s), the locked camera keeps both in the picture in high juggles without a jump, blows taken vibrate"

# --- GUARDRAIL 32: touch layout ---------------------------------------------------
echo "[32] touch layout"
result touch_layout
LAYOUT_RC=$?
scan "touch layout" "$TMP_DIR/touch_layout.log"
grep -q "TOUCH_LAYOUT_TEST_PASS" "$TMP_DIR/touch_layout.log" \
    || fail "the touch layout test did not reach TOUCH_LAYOUT_TEST_PASS (exit $LAYOUT_RC): $(grep -m3 'FAIL' "$TMP_DIR/touch_layout.log" | tr '\n' ' ')"
ok "every button 48 dp or more, none on another, clear of hole and edges on nine screens and after any change; edit mode, saving, menus"

# --- GUARDRAIL 33: teaching fight (real time) ---------------------------------------
echo "[33] teaching fight"
bash -n tools/teach_clip.sh || fail "tools/teach_clip.sh has a syntax error"
result teach
TEACH_RC=$?
scan "teaching fight" "$TMP_DIR/teach.log"
grep -q "TEACH_TEST_PASS" "$TMP_DIR/teach.log" \
    || fail "the teaching fight did not reach TEACH_TEST_PASS (exit $TEACH_RC): $(grep -m3 'FAIL' "$TMP_DIR/teach.log" | tr '\n' ' ')"
ok "move, string, dodge, guard, parry, spell, KO with real touches: every step waits, a wrong move costs nothing, nothing is saved or recorded, SKIP, again from the menu"

# --- GUARDRAIL 36: the TARGET tier ----------------------------------------------------
echo "[36] target tier"
bash -n tools/tier_bench.sh || fail "tools/tier_bench.sh has a syntax error"
bash -n tools/roster/build_target.sh || fail "tools/roster/build_target.sh has a syntax error"
result target
TARGET_RC=$?
scan "target tier" "$TMP_DIR/target.log"
grep -q "TARGET_TEST_PASS" "$TMP_DIR/target.log" \
    || fail "the target tier did not reach TARGET_TEST_PASS (exit $TARGET_RC): $(grep -m3 'FAIL' "$TMP_DIR/target.log" | tr '\n' ' ')"
ok "TARGET is whole when chosen; on LOW to ULTRA nothing of it exists; floor pieces block nobody and go with the round; no control lost for 0.3 s"

# --- GUARDRAIL 37: movement ----------------------------------------------------------
echo "[37] movement"
for HALF in moves moves2; do # every second change from one move into another
    result $HALF
    MOVES_RC=$?
    scan "movement" "$TMP_DIR/$HALF.log"
    grep -q "MOVES_TEST_PASS" "$TMP_DIR/$HALF.log" \
        || fail "the movement did not reach MOVES_TEST_PASS (exit $MOVES_RC): $(grep -m3 'FAIL' "$TMP_DIR/$HALF.log" | tr '\n' ' ')"
done
ok "every drawing and every change from one move into another keeps to the limits of a body, no hand in him, feet stand, the coat hangs still, blows land on their drawing"

# --- GUARDRAIL 38: the drawn face ------------------------------------------------------
echo "[38] drawn face"
result face
FACE_RC=$?
scan "drawn face" "$TMP_DIR/face.log"
grep -q "FACE_TEST_PASS" "$TMP_DIR/face.log" \
    || fail "the drawn face did not reach FACE_TEST_PASS (exit $FACE_RC): $(grep -m3 'FAIL' "$TMP_DIR/face.log" | tr '\n' ' ')"
ok "every event of a fight has its expression, both halves differ, he blinks and follows the rival, comic faces stay short and out of real hits, the maker saves and loads"

# --- GUARDRAIL 39: how it feels in the hand ------------------------------------------------
echo "[39] feel"
result feel
FEEL_RC=$?
scan "feel" "$TMP_DIR/feel.log"
grep -q "FEEL_TEST_PASS" "$TMP_DIR/feel.log" \
    || fail "the feel test did not reach FEEL_TEST_PASS (exit $FEEL_RC): $(grep -m3 'FAIL' "$TMP_DIR/feel.log" | tr '\n' ' ')"
ok "three dashes go their metres in their seconds, begin at once, brake, stand, are seen all the time and end in front of a rival; no press is lost; every blow counts with the fist within 10 cm of the skin and misses from 5 m; the rival bends at once; the camera keeps both whole, before every wall, and never changes the view by itself"

# --- GUARDRAIL 40: held blasts ------------------------------------------------
echo "[40] blasts"
result blast
BLAST_RC=$?
scan "blasts" "$TMP_DIR/blast.log"
grep -q "BLAST_TEST_PASS" "$TMP_DIR/blast.log" \
    || fail "the blast test did not reach BLAST_TEST_PASS (exit $BLAST_RC): $(grep -m3 'FAIL' "$TMP_DIR/blast.log" | tr '\n' ' ')"
ok "a longer hold costs more time and mana and hurts more, up to a limit; a hit or a dash takes it from him; empty mana lets it go; the other phone reckons with the same number"

# --- GUARDRAIL 41: running on walls ------------------------------------------------
echo "[41] wall run"
result wall
WALL_RC=$?
scan "wall run" "$TMP_DIR/wall.log"
grep -q "WALL_TEST_PASS" "$TMP_DIR/wall.log" \
    || fail "the wall test did not reach WALL_TEST_PASS (exit $WALL_RC): $(grep -m3 'FAIL' "$TMP_DIR/wall.log" | tr '\n' ' ')"
ok "in every arena, from every angle: he gets on the wall, stays on it with his soles on the stone, jumps clear of it, strikes from it; the camera keeps him and finds the rival again"

# --- GUARDRAIL 42: weapon mode ------------------------------------------------
echo "[42] weapon mode"
result weapon
WEAPON_RC=$?
scan "weapon mode" "$TMP_DIR/weapon.log"
grep -q "WEAPON_TEST_PASS" "$TMP_DIR/weapon.log" \
    || fail "the weapon test did not reach WEAPON_TEST_PASS (exit $WEAPON_RC): $(grep -m3 'FAIL' "$TMP_DIR/weapon.log" | tr '\n' ' ')"
ok "one tap draws, one tap puts back, a hit stops it; armed blows are later, harder and reach farther, the edge within 10 cm of the skin; the other phone counts the same numbers; without a weapon there is no button"

# --- GUARDRAIL 43: the five-fight run ------------------------------------------------
echo "[43] five fights"
result run
RUN_RC=$?
scan "five fights" "$TMP_DIR/run.log"
grep -q "RUN_TEST_PASS" "$TMP_DIR/run.log" \
    || fail "the run test did not reach RUN_TEST_PASS (exit $RUN_RC): $(grep -m3 'FAIL' "$TMP_DIR/run.log" | tr '\n' ' ')"
ok "five different rivals, health carries over, one bonus of three after a win, a result card, the best run per level is kept, nothing lent lands in the save"

# --- GUARDRAIL 44: keyboard ------------------------------------------------
echo "[44] keyboard"
result keys
KEYS_RC=$?
scan "keyboard" "$TMP_DIR/keys.log"
grep -q "KEYS_TEST_PASS" "$TMP_DIR/keys.log" \
    || fail "the key test did not reach KEYS_TEST_PASS (exit $KEYS_RC): $(grep -m3 'FAIL' "$TMP_DIR/keys.log" | tr '\n' ' ')"
ok "every key has a name and can be changed and kept, no key twice; a key or the mouse takes the touch buttons away, a finger brings them back; a phone sees none of it"

# --- GUARDRAIL 45: new hits (sprite-lab) ----------------------------------------------
echo "[45] new hits"
result hits
HITS_RC=$?
scan "new hits" "$TMP_DIR/hits.log"
grep -q "HITS_TEST_PASS" "$TMP_DIR/hits.log" \
    || fail "the test of the new hits did not reach HITS_TEST_PASS (exit $HITS_RC): $(grep -m3 'FAIL' "$TMP_DIR/hits.log" | tr '\n' ' ')"
ok "fists meet the face and bend it, a strong one the jaw too; half a swipe is a fake, turned back it is a spinning elbow; switched off or linked the old fight"

# --- GUARDRAIL 46: hands on each other (sprite-lab) ----------------------------------
echo "[46] close fighting"
result close
CLOSE_RC=$?
scan "close fighting" "$TMP_DIR/close.log"
grep -q "CLOSE_TEST_PASS" "$TMP_DIR/close.log" \
    || fail "the test of the grabs did not reach CLOSE_TEST_PASS (exit $CLOSE_RC): $(grep -m3 'FAIL' "$TMP_DIR/close.log" | tr '\n' ' ')"
ok "hands really hold him; the pull says which throw, a tap is the knee; the rival grabs too, with a warning, and a dash, a parry or a swipe gets out"

# --- GUARDRAIL 47: steps, fakes up and down, the fight in the air ---------------------
echo "[47] steps, fakes up and down, air"
result steps
STEPS_RC=$?
scan "steps, fakes up and down, air" "$TMP_DIR/steps.log"
grep -q "STEPS_TEST_PASS" "$TMP_DIR/steps.log" \
    || fail "the test of the newer moves did not reach STEPS_TEST_PASS (exit $STEPS_RC): $(grep -m3 'FAIL' "$TMP_DIR/steps.log" | tr '\n' ' ')"
ok "one flick is a step, two a dash, three a leap; he looks high and sweeps, looks low and rises; four blows in the air end in the floor; all fighters can"

# --- GUARDRAIL 49: first person really hits, the awakening does not hide him ----------
echo "[49] first person hits, awakening flames"
result eyes
EYES_RC=$?
scan "first person hits, awakening flames" "$TMP_DIR/eyes.log"
grep -q "EYES_TEST_PASS" "$TMP_DIR/eyes.log" \
    || fail "the first-person test did not reach EYES_TEST_PASS (exit $EYES_RC): $(grep -m3 'FAIL' "$TMP_DIR/eyes.log" | tr '\n' ' ')"
ok "in first person the limb that strikes is on his skin and in the picture; no cut-off shoulders; the flames burn behind the fighter and go along"

# --- GUARDRAIL 34: iPad build ---------------------------------------------------------
echo "[34] iPad build"
bash -n tools/export_ios.sh || fail "tools/export_ios.sh has a syntax error"
python3 -I tools/ipa_check.py config > "$TMP_DIR/ios_config.log" 2>&1 \
    || fail "the iOS preset or its GitHub job breaks a rule: $(grep -m3 -E 'FAIL|Error' "$TMP_DIR/ios_config.log" | tr '\n' ' ')"
# What only iOS reads must never ask the phones for a new APK; what Android reads must.
mkdir -p "$TMP_DIR/fp/tools" && cp tools/native_fp.sh "$TMP_DIR/fp/tools/"
fp_with() { # $1 = file, $2 = what sed changes in it
    cp export_presets.cfg project.godot "$TMP_DIR/fp/"
    sed -i "$2" "$TMP_DIR/fp/$1"
    [ -z "$2" ] || ! cmp -s "$1" "$TMP_DIR/fp/$1" || { echo "nothing changed"; return; }
    bash "$TMP_DIR/fp/tools/native_fp.sh"
}
FP_NOW="$(fp_with project.godot '')"
[ "$(fp_with export_presets.cfg 's/min_ios_version="15.0"/min_ios_version="16.0"/')" = "$FP_NOW" ] && [ "$(fp_with project.godot 's/orientation.ios=4/orientation.ios=0/')" = "$FP_NOW" ] \
    || fail "an iOS setting asks the phones for a new APK (tools/native_fp.sh)"
for CHANGE in 'export_presets.cfg|s/permissions\/internet=true/permissions\/internet=false/' 'project.godot|s/physics_ticks_per_second=60/physics_ticks_per_second=30/'; do
    FP_THEN="$(fp_with "${CHANGE%%|*}" "${CHANGE#*|}")"
    [ "${#FP_THEN}" = 64 ] && [ "$FP_THEN" != "$FP_NOW" ] || fail "an Android setting no longer asks for a new APK (${CHANGE%%|*}: $FP_THEN)"
done
result ios
IOS_RC=$?
scan "iPad build" "$TMP_DIR/ios.log"
grep -q "IOS_TEST_PASS" "$TMP_DIR/ios.log" \
    || fail "the iPad test did not reach IOS_TEST_PASS (exit $IOS_RC): $(grep -m3 'FAIL' "$TMP_DIR/ios.log" | tr '\n' ' ')"
ok "iPad preset and its free, hand-started job; vibration, APK patches and QUIT do nothing on iOS; its settings never cost the phones a new APK"

# --- GUARDRAIL 14: baked arenas ----------------------------------------------
echo "[14] baked arenas"
result bake
BAKE_RC=$?
scan "bake check" "$TMP_DIR/bake.log"
grep -q "BAKE_PASS" "$TMP_DIR/bake.log" \
    || fail "committed arena bakes are stale (exit $BAKE_RC): $(grep -m1 'BAKE_FAIL' "$TMP_DIR/bake.log")"
ok "data/baked matches the layouts and looks, so phones never bake"

# --- GUARDRAIL 15: GDScript warnings -----------------------------------------
echo "[15] GDScript warnings"
[ ! -e override.cfg ] || fail "override.cfg exists: the warnings gate needs to write its own"
ARMED_OVERRIDE=1
"$GODOT_BIN" --headless --path . -s res://tools/check_warnings.gd -- --arm > "$TMP_DIR/arm.log" 2>&1
grep -q "^ARMED" "$TMP_DIR/arm.log" || fail "could not arm the warnings gate"
"$GODOT_BIN" --headless --path . -s res://tools/check_warnings.gd > "$TMP_DIR/warn.log" 2>&1
rm -f override.cfg
grep -q "WARNINGS_PASS" "$TMP_DIR/warn.log" \
    || { grep -A1 'SCRIPT ERROR' "$TMP_DIR/warn.log" | head -20; fail "a script reload reports GDScript warnings"; }
ok "no script reports a warning on reload"

# --- GUARDRAIL 50: studio fighters ---------------------------------------------------
echo "[50] studio fighters"
result studio
STUDIO_RC=$?
scan "studio fighters" "$TMP_DIR/studio.log"
grep -q "STUDIO_TEST_PASS" "$TMP_DIR/studio.log" \
    || fail "the test of the studio fighters did not reach STUDIO_TEST_PASS (exit $STUDIO_RC): $(grep -m3 'FAIL' "$TMP_DIR/studio.log" | tr '\n' ' ')"
ok "on TARGET both wear their studio bodies, blades and clothes below stay hidden, on LOW and at slider 0 everything is back as it was"

# --- GUARDRAIL 48: hand signs --------------------------------------------------------
echo "[48] hand signs"
result signs
SIGNS_RC=$?
scan "hand signs" "$TMP_DIR/signs.log"
grep -q "SIGNS_TEST_PASS" "$TMP_DIR/signs.log" \
    || fail "the test of the hand signs did not reach SIGNS_TEST_PASS (exit $SIGNS_RC): $(grep -m3 'FAIL' "$TMP_DIR/signs.log" | tr '\n' ' ')"
ok "two thumbs or two hands on the keys draw a sign, he stands still for it, a hit breaks it; four arts, the Tollkeeper strikes who stays and misses who runs"

# Record this tree as verified, for the pre-push hook (tools/hooks/pre-push).
if STAMP_TREE="$(TMP_IDX="$(mktemp -u)"; GIT_INDEX_FILE="$TMP_IDX" bash -c 'git read-tree HEAD 2>/dev/null; git add -A >/dev/null 2>&1; git write-tree; rm -f "$GIT_INDEX_FILE"' 2>/dev/null)"; then
    STAMPS="$(git rev-parse --git-dir 2>/dev/null)/ssz_verify_stamps"
    if [ -n "$STAMP_TREE" ] && [ -d "$(dirname "$STAMPS")" ]; then
        { tail -n 19 "$STAMPS" 2>/dev/null; echo "$STAMP_TREE $(date +%s)"; } > "$STAMPS.new" && mv "$STAMPS.new" "$STAMPS"
    fi
fi

echo
echo "took $SECONDS s"
echo "VERIFY_PASSED: 8 tabs, ${#REQUIRED_SIGNATURES[@]} signatures, invariants, import, boot, smoke, combat loop, story schema, lighting, perf, frame & clarity, arena, looks, punches, fight direction, magic, VRM fighters, main menu, frame stalls, LAN PvP, online rooms, two bots, remote bench tooling, OTA patch, A4 animation, contact sync, fighter stats, sound, touch, two fighters, touch layout, teaching fight, iPad build, bakes, warnings."
exit 0
