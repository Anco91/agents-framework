#!/usr/bin/env bash
# Bounded supervisor of factory.sh. No agent calls, forced unlocks or process killing.
# usage: factory-supervisor.sh run [--max N] [--jobs N] | status
set -eu
die() { printf 'factory-supervisor: %s\n' "$2" >&2; exit "$1"; }
say() { printf 'factory-supervisor: %s\n' "$*"; }
script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
root=$(git rev-parse --show-toplevel 2>/dev/null) || die 2 'not a git repository'
cd "$root"
work=${AGENTS_FW_WORK_DIR:-$(dirname "$root")/$(basename "$root")-factory}
case "$work" in /?*) ;; *) die 2 'work directory must be absolute' ;; esac
case "$work/" in "$root"/*) die 2 'work directory must be outside the repository' ;; esac
lock=$work/supervisor-lock
coord=$work/parallel-lease-lock
journal=$work/journal.tsv
uncertain_session() {
  local marker
  for marker in "$work/state"/*.session-active; do
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 0
  done
  return 1
}
[ "$#" -ge 1 ] || die 2 'usage: factory-supervisor.sh run [--max N] [--jobs N] | status'
action=$1; shift
if [ "$action" = status ]; then
  [ "$#" -eq 0 ] || die 2 'status takes no arguments'
  for marker in supervisor-lock lock parallel-lease-lock parallel-batch; do
    [ ! -e "$work/$marker" ] || say "$marker present (no automatic unlock)"
  done
  for marker in "$work/state"/*.session-active; do
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || say "$(basename "$marker") unresolved"
  done
  if [ -f "$work/supervisor.tsv" ]; then tail -n 10 "$work/supervisor.tsv"; fi
  exit 0
fi
[ "$action" = run ] || die 2 'unknown action'
[ "${AGENTS_FW_ORCHESTRATED:-}" != 1 ] || die 2 'an agent cannot launch its supervisor'
max=40; jobs=1
retries=${AGENTS_FW_SUPERVISOR_RETRIES:-3}
delay=${AGENTS_FW_SUPERVISOR_RETRY_WAIT:-60}
while [ "$#" -gt 0 ]; do
  case "$1" in
    --max) [ "$#" -ge 2 ] || die 2 'missing --max'; max=$2; shift 2 ;;
    --jobs) [ "$#" -ge 2 ] || die 2 'missing --jobs'; jobs=$2; shift 2 ;;
    *) die 2 'unknown option' ;;
  esac
done
for n in "$max" "$retries" "$delay"; do
  case "$n" in ''|*[!0-9]*|0[0-9]*) die 2 'limits must be non-negative integers' ;; esac
  [ "$n" -le 2147483647 ] || die 2 'limit too large'
done
case "$jobs" in [1-8]) ;; *) die 2 '--jobs must be 1..8' ;; esac
stopped() { [ ! -e .agents-fw/STOP ] || { say 'stopped by .agents-fw/STOP'; exit 0; }; }
stopped
mkdir -p "$work"
[ ! -L "$work" ] || die 2 'work directory must not be a symlink'
# A fully reserved batch has no launched worker. Never clear a coordinator lock.
if [ -e "$work/parallel-batch" ]; then
  bash "$script_dir/parallel-leases.sh" "$work" recover-reserved || die 2 'unresolved batch requires recovery'
fi
mkdir "$coord" 2>/dev/null || die 2 'coordination lock exists'
if uncertain_session || [ -e "$work/lock" ] || [ -e "$work/parallel-batch" ] || ! mkdir "$lock" 2>/dev/null; then
  rmdir "$coord"
  die 2 'factory, supervisor or unresolved batch already exists'
fi
printf '%s\n' "$$" >"$lock/pid"
rmdir "$coord"
release=1
cleanup() {
  if [ "$release" -eq 1 ] && [ "$(cat "$lock/pid" 2>/dev/null)" = "$$" ]; then
    rm -f "$lock/pid"
    rmdir "$lock"
  fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM
journal_count() {
  source=$journal
  [ -f "$source" ] || source=/dev/null
  awk -F '\t' 'NF<6 || NF>8 || $4 !~ /^[0-9]+$/ || $5 !~ /^[0-9]+$/ {bad=1}
    END {if(bad) exit 2; print NR+0}' "$source"
}
prefix_digest() { # ensure existing rows are not truncated or rewritten
  source=$journal
  [ -f "$source" ] || source=/dev/null
  head -n "$1" "$source" | cksum
}
record() { # timestamp, supervisor pid, attempt, event, result, observed sessions
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$$" "$attempt" "$1" "$2" "$3" >>"$work/supervisor.tsv"
}
initial=$(journal_count) || die 2 'malformed session journal'
attempt=0
while :; do
  stopped
  ! uncertain_session && [ ! -e "$work/lock" ] && [ ! -e "$work/parallel-batch" ] && [ ! -e "$coord" ] ||
    die 2 'unresolved factory state; no relaunch'
  before=$(journal_count) || die 2 'malformed session journal'
  [ "$before" -ge "$initial" ] || die 2 'session journal shortened'
  used=$((before-initial))
  remaining=$((max-used))
  [ "$remaining" -gt 0 ] || die 4 'supervised session budget reached'
  before_digest=$(prefix_digest "$before")
  attempt=$((attempt+1))
  record start - "$used"
  code=0
  release=0 # an interruption or unknown exit cannot prove that descendants stopped
  AGENTS_FW_SUPERVISOR_PID=$$ bash "$script_dir/factory.sh" run --max "$remaining" --jobs "$jobs" || code=$?
  after=$(journal_count) || die 2 'malformed session journal after invocation'
  [ "$after" -ge "$before" ] && [ "$(prefix_digest "$before")" = "$before_digest" ] ||
    die 2 'session journal changed; no relaunch'
  [ "$((after-initial))" -le "$max" ] || die 2 'factory exceeded supervised session budget'
  record exit "$code" "$((after-initial))"
  case "$code" in 0|2|3|4|5|6|7) release=1 ;; esac
  if uncertain_session; then die 2 'unresolved agent session; no relaunch'; fi
  case "$code" in 5|6) ;; *) exit "$code" ;; esac
  stopped
  ! uncertain_session && [ ! -e "$work/lock" ] && [ ! -e "$work/parallel-batch" ] && [ ! -e "$coord" ] ||
    die 2 'unresolved factory state; no relaunch'
  [ "$attempt" -le "$retries" ] || die "$code" 'supervisor retry budget exhausted'
  [ "$((after-initial))" -lt "$max" ] || die 4 'supervised session budget reached'
  say "factory exited $code; relaunch $attempt/$retries in ${delay}s"
  sleep "$delay"
done
