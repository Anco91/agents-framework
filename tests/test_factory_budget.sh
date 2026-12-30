#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
cd "$TEST_ROOT"
S="$ROOT/framework/scripts/factory-budget.sh"
printf 'date\ta\texecutor\t0\t5\tlog\tmodel-a\t10\ndate\tb\treviewer\t1\t7\tlog\tmodel-b\t20\n' >journal
bash "$S" check journal 3 13 31
code=0
bash "$S" check journal 2 0 0 || code=$?
assert_eq 4 "$code"
code=0
bash "$S" check journal 0 12 0 || code=$?
assert_eq 4 "$code"
code=0
bash "$S" check journal 0 0 30 || code=$?
assert_eq 4 "$code"
assert_contains "$(bash "$S" report journal)" 'model-a'
printf 'date\tc\texecutor\t0\t9\tlog\n' >>journal
code=0
bash "$S" check journal 0 0 100 || code=$?
assert_eq 4 "$code"
assert_contains "$(bash "$S" report journal)" unknown
if bash "$S" check journal invalid 0 0; then fail 'invalid budget accepted'; fi
bash "$S" check absent 1 1 1
