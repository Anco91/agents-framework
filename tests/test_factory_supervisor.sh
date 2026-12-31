#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
export T="$TEST_ROOT"
mkdir "$T/bin" "$T/project" "$T/project/.agents-fw"
cp "$ROOT/framework/scripts/factory-supervisor.sh" "$ROOT/framework/scripts/parallel-leases.sh" "$T/bin/"
git_init "$T/project"
cd "$T/project"
export AGENTS_FW_WORK_DIR="$T/work" AGENTS_FW_SUPERVISOR_RETRIES=3 AGENTS_FW_SUPERVISOR_RETRY_WAIT=0
S="$T/bin/factory-supervisor.sh"
cat >"$T/bin/factory.sh" <<'STUB'
#!/usr/bin/env bash
set -eu
[ "$1" = run ]
[ "$2" = --max ]
[ "$4" = --jobs ]
[ "$AGENTS_FW_SUPERVISOR_PID" = "$(cat "$AGENTS_FW_WORK_DIR/supervisor-lock/pid")" ]
printf '%s %s\n' "$3" "$5" >>"$T/calls"
n=$(wc -l <"$T/calls" | tr -d ' ')
code=$(sed -n "${n}p" "$T/codes")
[ -n "$code" ] || exit 99
if [ "$code" = 5 ] || [ "$code" = 6 ] || [ "$code" = 7 ]; then
  printf 'date\ta\texecutor\t0\t1\tlog\tmodel\tunknown\n' >>"$AGENTS_FW_WORK_DIR/journal.tsv"
fi
[ ! -e "$T/stop" ] || touch .agents-fw/STOP
[ ! -e "$T/hold" ] || mkdir "$AGENTS_FW_WORK_DIR/parallel-batch"
if [ -e "$T/uncertain" ]; then
  mkdir -p "$AGENTS_FW_WORK_DIR/state"
  : >"$AGENTS_FW_WORK_DIR/state/a.session-active"
fi
exit "$code"
STUB
setup() {
  rm -rf "$AGENTS_FW_WORK_DIR"
  rm -f "$T/calls" "$T/stop" "$T/hold" "$T/uncertain" .agents-fw/STOP
  printf '%s\n' "$@" >"$T/codes"
}
run() {
  expected=$1; shift
  code=0
  bash "$S" run "$@" >"$T/out" 2>&1 || code=$?
  [ "$code" = "$expected" ] || fail "expected $expected, got $code: $(cat "$T/out")"
}
setup 5 6 0
run 0 --max 5 --jobs 2
assert_eq "$(printf '5 2\n4 2\n3 2')" "$(cat "$T/calls")" 'shared session limit'
assert_no_file "$AGENTS_FW_WORK_DIR/supervisor-lock"
assert_file "$AGENTS_FW_WORK_DIR/supervisor.tsv"
setup 6 0
run 4 --max 1
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'max cannot reset'
setup 4 0
run 4
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'budget exit never retried'
setup 3 0
run 3
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'parked exit never retried'
setup 6 6 0
AGENTS_FW_SUPERVISOR_RETRIES=1 run 6
assert_eq 2 "$(wc -l <"$T/calls" | tr -d ' ')" 'retry limit'
setup 6 0
touch "$T/stop"
run 0
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'STOP prevents relaunch'
setup 137 0
run 137
assert_file "$AGENTS_FW_WORK_DIR/supervisor-lock/pid"
run 2
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'uncertain crash stays locked'
setup 6 0
touch "$T/hold"
run 2
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'ambiguous batch prevents retry'
setup 0
mkdir -p "$AGENTS_FW_WORK_DIR/lock"
printf '999999999\n' >"$AGENTS_FW_WORK_DIR/lock/pid"
run 2
assert_no_file "$T/calls"
assert_file "$AGENTS_FW_WORK_DIR/lock/pid"
bash "$S" status >"$T/out"
assert_file_contains "$T/out" 'lock'
# Only undispatched complete batches are recoverable.
setup 0
mkdir "$AGENTS_FW_WORK_DIR"
printf 'specs/a.md\nspecs/b.md\n' >"$T/plan"
bash "$T/bin/parallel-leases.sh" "$AGENTS_FW_WORK_DIR" reserve 2 "$T/plan"
run 0
assert_no_file "$AGENTS_FW_WORK_DIR/parallel-batch"
assert_eq 1 "$(find "$AGENTS_FW_WORK_DIR/parallel-history" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"
setup 0
mkdir "$AGENTS_FW_WORK_DIR"
bash "$T/bin/parallel-leases.sh" "$AGENTS_FW_WORK_DIR" reserve 2 "$T/plan"
bash "$T/bin/parallel-leases.sh" "$AGENTS_FW_WORK_DIR" dispatch a
run 2
assert_no_file "$T/calls"
assert_file "$AGENTS_FW_WORK_DIR/parallel-batch/a.state"

setup 5 0
touch "$T/uncertain"
run 2
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'unaccounted session prevents retry'
assert_file "$AGENTS_FW_WORK_DIR/state/a.session-active"
run 2
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'unaccounted session prevents new supervisor'


setup 7 0
run 7 --max 5
assert_eq 1 "$(wc -l <"$T/calls" | tr -d ' ')" 'provider pause is never retried'
assert_no_file "$AGENTS_FW_WORK_DIR/supervisor-lock"
run 0 --max 4
