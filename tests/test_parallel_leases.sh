#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
cd "$TEST_ROOT"
S="$ROOT/framework/scripts/parallel-leases.sh"
mkdir work
work="$TEST_ROOT/work"
printf 'specs/a.md\nspecs/b.md\n' >plan
if bash "$S" "$work" reserve 1 plan; then fail 'oversubscribed'; fi
mkdir "$work/lock"
if bash "$S" "$work" reserve 2 plan; then fail 'reserved alongside running factory'; fi
rmdir "$work/lock"
bash "$S" "$work" reserve 2 plan
if bash "$S" "$work" reserve 2 plan; then fail 'overwrote lease'; fi
bash "$S" "$work" dispatch a
if bash "$S" "$work" cancel a; then fail 'ambiguous dispatch canceled'; fi
if bash "$S" "$work" close; then fail 'closed live batch'; fi
sleep 30 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; rm -rf "$TEST_ROOT"' EXIT
bash "$S" "$work" start a "$pid"
if bash "$S" "$work" finish a 0; then fail 'finished running worker'; fi
if bash "$S" "$work" start a "$pid"; then fail 'started twice'; fi
kill "$pid"
wait "$pid" 2>/dev/null || true
bash "$S" "$work" finish a 1
bash "$S" "$work" cancel b
assert_contains "$(bash "$S" "$work" status)" 'finished'
bash "$S" "$work" close
assert_no_file "$work/parallel-batch"
assert_eq 1 "$(find "$work/parallel-history" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"
# Crash between dispatch and PID is persisted and cannot be auto reassigned.
bash "$S" "$work" reserve 2 plan
bash "$S" "$work" dispatch a
if bash "$S" "$work" reserve 2 plan; then fail 'reassigned ambiguous worker'; fi
if bash "$S" "$work" cancel a; then fail 'canceled ambiguous worker'; fi
