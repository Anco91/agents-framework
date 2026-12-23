#!/usr/bin/env bash
# Orchestrated mode (27): a program plays the PM, so the relay must not start sessions.
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

proj="$TEST_ROOT/proj"
mkdir -p "$proj/docs/handoffs"
printf 'NEXT SESSION\nRole: executor\nStop: none\n' >"$proj/docs/handoffs/20260101-0000-a.md"
relay="$ROOT/framework/scripts/relay.sh"

code=0
AGENTS_FW_ORCHESTRATED=1 AGENTS_FW_RELAY_CMD="touch '$TEST_ROOT/started'" \
  bash "$relay" --root "$proj" >"$TEST_ROOT/out" 2>&1 || code=$?
assert_eq 2 "$code" 'relay refuses in orchestrated mode'
assert_file_contains "$TEST_ROOT/out" 'AGENTS_FW_ORCHESTRATED'
assert_no_file "$TEST_ROOT/started"

# Unset or 0: unchanged. The session writes no new handoff, so the relay stops with 3.
code=0
AGENTS_FW_ORCHESTRATED=0 AGENTS_FW_RELAY_CMD="touch '$TEST_ROOT/started'" \
  bash "$relay" --root "$proj" >/dev/null 2>&1 || code=$?
assert_eq 3 "$code" 'relay unchanged outside orchestrated mode'
assert_file "$TEST_ROOT/started"

assert_file_contains "$ROOT/framework/rules/autonomy.md" '**AUTO-7 MUST**'
assert_file_contains "$ROOT/framework/core.md" 'AGENTS_FW_ORCHESTRATED'
