#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

ledger="$ROOT/framework/scripts/ledger.sh"
report="$ROOT/framework/scripts/run-report.sh"
fixture="$TEST_DIR/fixtures/transcript.jsonl"

make_run() { # make_run <dir> <final phase> <tools...>: one clone with a session and a phase ledger
  dir=$1
  final=$2
  shift 2
  mkdir -p "$dir"
  (
    cd "$dir"
    for tool in "$@"; do
      printf '{"session_id":"s","transcript_path":"%s","hook_event_name":"PreToolUse","tool_name":"%s"}' "$fixture" "$tool" |
        bash "$ledger" hook
      printf '{"session_id":"s","hook_event_name":"PostToolUse","tool_name":"%s"}' "$tool" | bash "$ledger" hook
    done
    AGENTS_FW_RUNS_DIR=docs/phases AGENTS_FW_LEDGER_COMMIT=1 bash "$ledger" append c1 \
      "{\"agents_fw\":\"phase\",\"from\":\"review\",\"to\":\"$final\",\"head\":\"x\"}"
  )
}

make_run "$TEST_ROOT/r1" 'done' Read Edit Bash
make_run "$TEST_ROOT/r2" 'done' Read Edit Bash
make_run "$TEST_ROOT/r3" 'done' Edit Read Bash
make_run "$TEST_ROOT/r4" blocked Read Grep

out=$(bash "$report" "$TEST_ROOT/r1" "$TEST_ROOT/r2" "$TEST_ROOT/r3" "$TEST_ROOT/r4")
assert_contains "$out" 'runs: 4'
assert_contains "$out" 'success: 3/4'
assert_contains "$out" 'decision_agreement: 0.75'
assert_contains "$out" 'tool_set_agreement: 0.75'
assert_contains "$out" 'tool_sequence_agreement: 0.50'
assert_contains "$out" 'billed_tokens_per_success: 3060'
assert_contains "$out" 'r4	blocked	2	Read>Grep'

# A run whose ledger chain is broken is reported, not silently counted.
sed '1s/Read/Grep/' "$TEST_ROOT/r2/.agents-fw/runs/s.jsonl" >"$TEST_ROOT/x"
mv "$TEST_ROOT/x" "$TEST_ROOT/r2/.agents-fw/runs/s.jsonl"
if bash "$report" "$TEST_ROOT/r1" "$TEST_ROOT/r2" >"$TEST_ROOT/out" 2>&1; then fail "broken ledger accepted"; fi
assert_file_contains "$TEST_ROOT/out" 'r2'
assert_file_contains "$TEST_ROOT/out" 'BROKEN'

# Usage.
if bash "$report" >/dev/null 2>&1; then fail "no runs accepted"; fi
