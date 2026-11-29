#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

gauge="$ROOT/framework/scripts/session-gauge.sh"
guard="$ROOT/framework/scripts/frame-guard.sh"
ledger="$ROOT/framework/scripts/ledger.sh"
proj="$TEST_ROOT/proj"
mkdir -p "$proj/docs/handoffs" "$proj/openspec/changes/c1" "$proj/.agents-fw/.state"
cd "$proj"
code_of() { c=0; "$@" >/dev/null 2>"$TEST_ROOT/err" || c=$?; printf '%s' "$c"; }

# --- Gauge: growth since the first reading when no explicit limit is set.
small="$TEST_DIR/fixtures/transcript.jsonl"
big="$TEST_ROOT/big.jsonl"
cp "$small" "$big"
printf '%s\n' '{"type":"assistant","requestId":"req_9","message":{"id":"msg_9","role":"assistant","content":[{"type":"text","text":"z"}],"usage":{"input_tokens":100,"cache_creation_input_tokens":0,"cache_read_input_tokens":1605,"output_tokens":1}},"uuid":"u9"}' >>"$big"
post() { printf '{"session_id":"g1","transcript_path":"%s","hook_event_name":"PostToolUse","tool_name":"Read"}' "$1"; }
pre() { printf '{"session_id":"g1","transcript_path":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}' "$1"; }
unset AGENTS_FW_TOKEN_LIMIT
export AGENTS_FW_STATE_DIR="$TEST_ROOT/state" AGENTS_FW_TOOL_LIMIT=1000 AGENTS_FW_TOKEN_GROWTH=300

assert_eq '' "$(post "$small" | bash "$gauge" --hook)" "first reading is the baseline"
assert_eq '' "$(post "$small" | bash "$gauge" --hook)" "no growth, silent"
assert_eq 0 "$(code_of sh -c "printf '%s' '$(pre "$small")' | bash '$gauge' --pre")" "no growth, no cap"
out=$(post "$big" | bash "$gauge" --hook)
assert_contains "$out" 'HANDOFF NOW'
assert_eq 2 "$(code_of sh -c "printf '%s' '$(pre "$big")' | bash '$gauge' --pre")" "growth over 120 % blocks work"

# A large starting context alone never triggers the default limit.
rm -rf "$TEST_ROOT/state"
export AGENTS_FW_TOKEN_GROWTH=100000
assert_eq '' "$(post "$big" | bash "$gauge" --hook)" "big start, default growth"

# An explicit limit stays absolute.
assert_contains "$(post "$small" | AGENTS_FW_TOKEN_LIMIT=1000 bash "$gauge" --hook)" 'HANDOFF NOW'

# --- Stop nudge: an executing frame must reach review (or blocked) before the turn ends.
unset AGENTS_FW_STATE_DIR
frame=openspec/changes/c1/frame.md
printf -- '---\nid: c1\nphase: executing\nlocked_at: HEAD\nlocked_tests: []\n---\n\n## Frame\n\n### Create\n\n| Path | Role | Exports |\n|---|---|---|\n| `src/a.sh` | new | `a` |\n\n### Forbidden\n\n- Anything else.\n' >"$frame"
stop() { printf '{"session_id":"s","hook_event_name":"Stop","stop_hook_active":%s}' "$1"; }
ph() { AGENTS_FW_RUNS_DIR=docs/phases AGENTS_FW_LEDGER_COMMIT=1 bash "$ledger" append c1 "$1"; }
assert_eq 0 "$(code_of sh -c "printf '%s' '$(stop false)' | bash '$guard' --stop")" "no active frame"
printf '%s\n' "$frame" >.agents-fw/.state/active-frame
ph '{"agents_fw":"phase","from":"draft","to":"framed"}'
assert_eq 0 "$(code_of sh -c "printf '%s' '$(stop false)' | bash '$guard' --stop")" "framed: free to stop"
ph '{"agents_fw":"phase","from":"tests-locked","to":"executing"}'
assert_eq 2 "$(code_of sh -c "printf '%s' '$(stop false)' | bash '$guard' --stop")" "executing: nudge"
assert_file_contains "$TEST_ROOT/err" 'phase.sh'
assert_file_contains "$TEST_ROOT/err" 'review'
assert_eq 0 "$(code_of sh -c "printf '%s' '$(stop true)' | bash '$guard' --stop")" "stop_hook_active never loops"
ph '{"agents_fw":"phase","from":"executing","to":"review"}'
assert_eq 0 "$(code_of sh -c "printf '%s' '$(stop false)' | bash '$guard' --stop")" "review: free to stop"

# --- The example settings run the nudge on Stop.
assert_file_contains "$ROOT/adapters/claude/settings.example.json" 'frame-guard.sh --stop'
