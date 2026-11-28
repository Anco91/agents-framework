#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

gauge="$ROOT/framework/scripts/session-gauge.sh"
fixture="$TEST_DIR/fixtures/transcript.jsonl"
proj="$TEST_ROOT/proj"
mkdir -p "$proj/docs/handoffs"
cd "$proj"
export AGENTS_FW_STATE_DIR="$TEST_ROOT/state" AGENTS_FW_TOOL_LIMIT=1000

post() { printf '{"session_id":"t1","transcript_path":"%s","hook_event_name":"PostToolUse","tool_name":"Read"}' "$fixture"; }
pre() { # pre <tool> <field> <value>
  printf '{"session_id":"t1","transcript_path":"%s","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{"%s":"%s"}}' \
    "$fixture" "$1" "$2" "$3"
}
code_of() { c=0; "$@" >/dev/null 2>"$TEST_ROOT/err" || c=$?; printf '%s' "$c"; }

# Below the token limit: silent; at the limit: HANDOFF NOW with the context size.
out=$(post | AGENTS_FW_TOKEN_LIMIT=5000 bash "$gauge" --hook)
assert_eq '' "$out" "silent below the token limit"
out=$(post | AGENTS_FW_TOKEN_LIMIT=1000 bash "$gauge" --hook)
assert_contains "$out" 'HANDOFF NOW'
assert_contains "$out" '1205'
assert_contains "$out" '"additionalContext"'

# Hard cap (limit + 20 %) in PreToolUse: blocks work, allows writing the handoff.
export AGENTS_FW_TOKEN_LIMIT=1000
assert_eq 2 "$(code_of sh -c "printf '%s' '$(pre Bash command ls)' | bash '$gauge' --pre")" "work blocked over the cap"
assert_file_contains "$TEST_ROOT/err" 'SES-2'
assert_eq 0 "$(code_of sh -c "printf '%s' '$(pre Write file_path "$proj/docs/handoffs/h.md")' | bash '$gauge' --pre")" "handoff write allowed"
assert_eq 0 "$(code_of sh -c "printf '%s' '$(pre Bash command '.agents-fw/scripts/new-handoff.sh x')' | bash '$gauge' --pre")" "new-handoff allowed"
assert_eq 0 "$(code_of sh -c "printf '%s' '$(pre Bash command 'git commit -m x')' | bash '$gauge' --pre")" "git commit allowed"
assert_eq 0 "$(code_of sh -c "printf '%s' '$(pre Bash command ls)' | AGENTS_FW_TOKEN_LIMIT=2000 bash '$gauge' --pre")" "under the cap"

# Stop: refuse to end the turn after HANDOFF NOW until a newer handoff exists; never loop.
stop() { printf '{"session_id":"t1","transcript_path":"%s","hook_event_name":"Stop","stop_hook_active":%s}' "$fixture" "$1"; }
assert_eq 2 "$(code_of sh -c "printf '%s' '$(stop false)' | bash '$gauge' --stop")" "stop without handoff"
assert_file_contains "$TEST_ROOT/err" 'handoff'
assert_eq 0 "$(code_of sh -c "printf '%s' '$(stop true)' | bash '$gauge' --stop")" "stop_hook_active"
sleep 1
printf 'handoff\n' >docs/handoffs/20261129-0000-x.md
assert_eq 0 "$(code_of sh -c "printf '%s' '$(stop false)' | bash '$gauge' --stop")" "stop after handoff"

# A session never warned is free to stop.
printf '{"session_id":"t2","hook_event_name":"Stop","stop_hook_active":false}' | bash "$gauge" --stop
