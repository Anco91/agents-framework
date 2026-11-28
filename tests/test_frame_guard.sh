#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

guard="$ROOT/framework/scripts/frame-guard.sh"
ledger="$ROOT/framework/scripts/ledger.sh"
proj="$TEST_ROOT/proj"
frame=openspec/changes/c1/frame.md
mkdir -p "$proj/openspec/changes/c1" "$proj/.agents-fw/.state"
cd "$proj"
abs=$(pwd -P)

{
  printf -- '---\nid: c1\nphase: executing\nlocked_at: HEAD\nlocked_tests:\n  - tests/c1_test.sh\n---\n\n'
  printf '## Frame\n\n### Create\n\n| Path | Role | Exports |\n|---|---|---|\n| `src/a.sh` | new | `a` |\n\n'
  printf '### Modify\n\n`src/b.sh`, `docs/x.md`.\n\n### Forbidden\n\n- Anything else.\n'
} >"$frame"

payload() { # payload <tool> <path>
  printf '{"session_id":"s","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{"file_path":"%s","content":"x"}}' "$1" "$2"
}
status_of() { # status_of <tool> <path>
  code=0
  payload "$1" "$2" | bash "$guard" 2>"$TEST_ROOT/err" || code=$?
  printf '%s' "$code"
}

# No active frame: allow everything.
assert_eq 0 "$(status_of Write "$abs/src/evil.sh")" "no active frame"

# Active frame but not executing: allow.
printf '%s\n' "$frame" >.agents-fw/.state/active-frame
AGENTS_FW_RUNS_DIR=docs/phases AGENTS_FW_LEDGER_COMMIT=1 bash "$ledger" append c1 '{"agents_fw":"phase","from":"draft","to":"framed"}'
assert_eq 0 "$(status_of Write "$abs/src/evil.sh")" "framed phase"

# Executing: only Frame paths, never locked tests.
AGENTS_FW_RUNS_DIR=docs/phases AGENTS_FW_LEDGER_COMMIT=1 bash "$ledger" append c1 '{"agents_fw":"phase","from":"tests-locked","to":"executing"}'
assert_eq 0 "$(status_of Write "$abs/src/a.sh")" "create path"
assert_eq 0 "$(status_of Edit "$abs/src/b.sh")" "modify path"
assert_eq 0 "$(status_of Edit "docs/x.md")" "relative modify path"
assert_eq 0 "$(status_of Write "$abs/openspec/changes/c1/notes.md")" "frame directory"
assert_eq 0 "$(status_of Write "$abs/docs/handoffs/h.md")" "handoffs"
assert_eq 2 "$(status_of Write "$abs/src/evil.sh")" "outside the Frame"
assert_file_contains "$TEST_ROOT/err" 'Frame'
assert_file_contains "$TEST_ROOT/err" 'src/evil.sh'
assert_eq 2 "$(status_of Edit "$abs/tests/c1_test.sh")" "locked test"
assert_file_contains "$TEST_ROOT/err" 'locked'
assert_eq 2 "$(status_of MultiEdit "$abs/../outside.sh")" "path outside the project"

# Non-writing tools pass.
assert_eq 0 "$(status_of Read "$abs/src/evil.sh")" "read"
code=0
printf '{"tool_name":"Bash","tool_input":{"command":"ls"}}' | bash "$guard" || code=$?
assert_eq 0 "$code" "bash tool"
