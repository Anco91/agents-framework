#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

usage="$ROOT/framework/scripts/usage.sh"
ledger="$ROOT/framework/scripts/ledger.sh"
fixture="$TEST_DIR/fixtures/transcript.jsonl"

# Totals deduplicate repeated assistant message ids; tool results never count.
out=$(bash "$usage" "$fixture")
assert_contains "$out" 'messages: 2'
assert_contains "$out" 'input: 15'
assert_contains "$out" 'cache_creation: 1200'
assert_contains "$out" 'cache_read: 1000'
assert_contains "$out" 'output: 80'
assert_contains "$out" 'billed_total: 2295'
assert_contains "$out" 'context: 1205'
assert_eq 1205 "$(bash "$usage" --field context "$fixture")" "context field"
assert_eq 2295 "$(bash "$usage" --field billed_total "$fixture")" "billed field"

# Cost only from a user-side price vector (per million tokens: input, cache write, cache read, output).
out=$(AGENTS_FW_PRICE='3,3.75,0.3,15' bash "$usage" "$fixture")
assert_contains "$out" 'cost: 0.006045'
case "$(bash "$usage" "$fixture")" in *cost:*) fail "cost without a price" ;; esac

# Unknown, never invented, when there is no usable transcript.
assert_eq unknown "$(bash "$usage" --field context "$TEST_ROOT/missing.jsonl")" "missing transcript"
printf '{"type":"user"}\n' >"$TEST_ROOT/empty.jsonl"
out=$(bash "$usage" "$TEST_ROOT/empty.jsonl")
assert_contains "$out" 'context: unknown'
assert_contains "$out" 'billed_total: unknown'

# The seal summary reports tokens from the transcript named in the ledger.
proj="$TEST_ROOT/proj"
mkdir -p "$proj"
cd "$proj"
printf '{"session_id":"s9","transcript_path":"%s","hook_event_name":"Stop"}' "$fixture" | bash "$ledger" hook
bash "$ledger" seal s9 >/dev/null
assert_file_contains docs/runs/s9.summary 'tokens:'
assert_file_contains docs/runs/s9.summary 'billed_total: 2295'
