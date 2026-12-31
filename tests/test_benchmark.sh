#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
TEST_ROOT=$(cd "$TEST_ROOT" && pwd -P)
mkdir -p "$TEST_ROOT/fixture/.agents-fw/scripts"
cd "$TEST_ROOT/fixture"
git_init .
cat >.agents-fw/scripts/factory.sh <<'STUB'
#!/usr/bin/env bash
set -eu
[ "$AGENTS_FW_PUBLISH" = local ] && [ "$1" = run ] && [ "$2" = --max ]
[ ! -e result ]
[ "$AGENTS_FW_ADVISOR_MODEL" = fixed ]
mkdir -p "$AGENTS_FW_WORK_DIR"
printf 'date\tslice\trole\t0\t1\tlog\n' >"$AGENTS_FW_WORK_DIR/journal.tsv"
printf '%s\n' "$AGENTS_FW_EXECUTOR_MODEL" >result
case "$AGENTS_FW_EXECUTOR_MODEL" in broken) exit 3 ;; esac
STUB
git add .
git commit -qm fixture
export AGENTS_FW_ADVISOR_MODEL=fixed
export AGENTS_FW_BENCH_TRIALS=2
export AGENTS_FW_BENCH_ASSERT_CMD='grep -qx good result'
S="$ROOT/framework/scripts/benchmark.sh"
bash "$S" run executor "$TEST_ROOT/bench" good wrong broken
assert_no_file result
result="$TEST_ROOT/bench/results.tsv"
assert_eq 7 "$(wc -l <"$result" | tr -d ' ')"
assert_eq 2 "$(awk -F '\t' '$3=="good" && $5==0 && $6==0 {n++} END {print n+0}' "$result")"
assert_eq 2 "$(awk -F '\t' '$3=="wrong" && $5==0 && $6!=0 {n++} END {print n+0}' "$result")"
assert_eq 2 "$(awk -F '\t' '$3=="broken" && $5==3 {n++} END {print n+0}' "$result")"
assert_eq good "$(bash "$S" rank "$result" | sed -n '2p' | cut -f 1)"
if bash "$S" run executor "$TEST_ROOT/bench" good; then fail 'overwrote benchmark'; fi
if AGENTS_FW_BENCH_ASSERT_CMD='' bash "$S" run executor "$TEST_ROOT/other" good; then fail 'missing external evaluator'; fi
