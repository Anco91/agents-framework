#!/usr/bin/env bash
# Run independent factory trials against a fixed Git fixture; no publication.
# run <role> <new-absolute-output-directory> <model> [...]
# rank <results.tsv>
set -eu
die() { printf 'benchmark: %s\n' "$*" >&2; exit 2; }
positive() { case "$1" in ''|*[!0-9]*|0|0*) die "$2 must be a positive integer" ;; esac; }
model_for() {
  case "$1" in
    planner) export AGENTS_FW_PLANNER_MODEL="$2" ;;
    advisor) export AGENTS_FW_ADVISOR_MODEL="$2" ;;
    executor) export AGENTS_FW_EXECUTOR_MODEL="$2" ;;
    reviewer) export AGENTS_FW_REVIEWER_MODEL="$2" ;;
    escalation) export AGENTS_FW_ESCALATION_MODEL="$2" ;;
    *) die "unknown role: $1" ;;
  esac
}
rank() {
  [ -f "$1" ] || die 'results file not found'
  printf 'model\tpasses/trials\tsuccess_pct\tmean_seconds\n'
  awk -F '\t' 'NR>1 && NF==8 {
    model=$3; n[model]++; sum[model]+=$7
    if($5==0 && $6==0) pass[model]++
  }
  END {for(m in n) printf "%s\t%d/%d\t%.6f\t%.3f\n", m, pass[m], n[m], 100*pass[m]/n[m], sum[m]/n[m]}' "$1" |
    LC_ALL=C sort -t "$(printf '\t')" -k3,3nr -k4,4n -k1,1
}
[ "$#" -ge 1 ] || die 'usage: benchmark.sh run|rank ...'
case "$1" in
  rank) [ "$#" -eq 2 ] || die 'rank <results.tsv>'; rank "$2"; exit ;;
  run) shift ;;
  *) die 'usage: benchmark.sh run|rank ...' ;;
esac
[ "$#" -ge 3 ] || die 'run <role> <new-absolute-output-directory> <model> [...]'
role=$1; output=$2; shift 2
case "$role" in planner|advisor|executor|reviewer|escalation) ;; *) die "unknown role: $role" ;; esac
[ -n "${AGENTS_FW_BENCH_ASSERT_CMD:-}" ] || die 'set AGENTS_FW_BENCH_ASSERT_CMD to an independent evaluator'
trials=${AGENTS_FW_BENCH_TRIALS:-3}
max=${AGENTS_FW_BENCH_MAX_SESSIONS:-40}
positive "$trials" trials; positive "$max" max
root=$(git rev-parse --show-toplevel 2>/dev/null) || die 'not a Git fixture'
base=$(git -C "$root" rev-parse HEAD)
git -C "$root" cat-file -e "$base:.agents-fw/scripts/factory.sh" 2>/dev/null || die 'install the framework in the committed fixture'
case "$output" in /*) ;; *) die 'output must be absolute' ;; esac
[ ! -e "$output" ] && [ ! -L "$output" ] || die 'output must be new'
parent=$(CDPATH='' cd -- "$(dirname "$output")" && pwd -P) || die 'output parent must exist'
output=$parent/$(basename "$output")
case "$output/" in "$root/"*) die 'output must be outside the fixture' ;; esac
for model in "$@"; do
  case "$model" in ''|-*|*$'\t'*|*$'\n'*|*$'\r'*) die 'invalid model identifier' ;; esac
done
mkdir "$output"
result=$output/results.tsv
printf 'base\trole\tmodel\ttrial\tfactory_exit\tassert_exit\tseconds\tsessions\n' >"$result"
candidate=0
for model in "$@"; do
  candidate=$((candidate + 1)); trial=1
  while [ "$trial" -le "$trials" ]; do
    run=$output/$candidate-$trial
    mkdir "$run"
    git clone -q --no-hardlinks "$root" "$run/repo"
    git -C "$run/repo" checkout -q --detach "$base"
    git -C "$run/repo" switch -q -c benchmark
    git -C "$run/repo" remote remove origin
    git -C "$run/repo" config user.name 'Factory benchmark'
    git -C "$run/repo" config user.email 'benchmark@localhost'
    start=$(date +%s); code=0; check=125
    (
      cd "$run/repo"
      model_for "$role" "$model"
      export AGENTS_FW_PUBLISH=local AGENTS_FW_WORK_DIR="$run/factory"
      unset GH_TOKEN GITHUB_TOKEN AGENTS_FW_BENCH_ASSERT_CMD
      bash .agents-fw/scripts/factory.sh run --max "$max"
    ) >"$run/factory.log" 2>&1 || code=$?
    if [ "$code" -eq 0 ]; then
      check=0
      (cd "$run/repo" && sh -c "$AGENTS_FW_BENCH_ASSERT_CMD") >"$run/assert.log" 2>&1 || check=$?
    fi
    seconds=$(($(date +%s) - start))
    sessions=0
    [ ! -f "$run/factory/journal.tsv" ] || sessions=$(awk 'END {print NR}' "$run/factory/journal.tsv")
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$base" "$role" "$model" "$trial" "$code" "$check" "$seconds" "$sessions" >>"$result"
    trial=$((trial + 1))
  done
done
rank "$result"
