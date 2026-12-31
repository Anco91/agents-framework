#!/usr/bin/env bash
# Coordinator-owned lease state machine. Never signals a worker or dispatches commands.
# usage: parallel-leases.sh <absolute-work-dir> reserve <available-slots> <plan> |
#   dispatch <id> | start <id> <pid> | finish <id> <exit> | cancel <id> | status | close | recover-reserved
set -eu
die() { printf 'parallel-leases: %s\n' "$*" >&2; exit 2; }
[ "$#" -ge 2 ] || die 'work directory and action required'
work=$1; action=$2; shift 2
case "$work" in /*) ;; *) die 'work directory must be absolute' ;; esac
[ -d "$work" ] && [ ! -L "$work" ] || die 'work directory must exist and not be a symlink'
batch=$work/parallel-batch
lock=$work/parallel-lease-lock
mkdir "$lock" 2>/dev/null || die 'lease lock is held; recover only after verifying the coordinator stopped'
trap 'rmdir "$lock"' EXIT
valid_id() { case "$1" in ''|*[!A-Za-z0-9_-]*) die 'invalid slice id' ;; esac; }
positive() { case "$1" in ''|0*|*[!0-9]*) die 'expected positive integer' ;; esac; }
state() {
  [ -f "$batch/$1.state" ] && [ ! -L "$batch/$1.state" ] || die "unknown lease $1"
  cut -f 1 "$batch/$1.state"
}
write_state() {
  printf '%s\t%s\n' "$2" "$3" >"$batch/$1.tmp"
  mv "$batch/$1.tmp" "$batch/$1.state"
}
archive_batch() {
  mkdir -p "$work/parallel-history"
  mv "$batch" "$work/parallel-history/$(date -u +%Y%m%dT%H%M%SZ)-$$"
}
case "$action" in
  reserve)
    [ "$#" -eq 2 ] || die 'reserve <available-slots> <plan>'
    positive "$1"
    [ -f "$2" ] || die 'missing plan'
    if [ -e "$work/lock" ]; then
      [ -n "${AGENTS_FW_COORDINATOR_PID:-}" ] &&
        [ "$(cat "$work/lock/pid" 2>/dev/null)" = "$AGENTS_FW_COORDINATOR_PID" ] ||
        die 'sequential factory lock exists'
    fi
    if [ -e "$work/supervisor-lock" ]; then
      [ -f "$work/lock/pid" ] && [ -n "${AGENTS_FW_SUPERVISOR_PID:-}" ] &&
        [ "$(cat "$work/supervisor-lock/pid" 2>/dev/null)" = "$AGENTS_FW_SUPERVISOR_PID" ] ||
        die 'supervisor lock exists'
    fi
    [ ! -e "$batch" ] && [ ! -L "$batch" ] || die 'unresolved batch exists'
    ids=$(awk '
      {
        if ($0 !~ /^(specs|openspec)\/[A-Za-z0-9_.\/-]+\.md$/ || $0 ~ /(^|\/)\.\.(\/|$)/ || $0 ~ /\/\//) {bad=1; next}
        n=split($0,p,"/"); id=p[n]; if (id=="frame.md") id=p[n-1]; else sub(/\.md$/,"",id)
        if(id !~ /^[A-Za-z0-9_-]+$/ || seen[id]++) {bad=1; next}
        print id "\t" $0
      }
      END {if(bad || NR==0) exit 2}' "$2") || die 'invalid or duplicate plan rows'
    count=$(printf '%s\n' "$ids" | awk 'END {print NR}')
    [ "$count" -le "$1" ] || die 'batch exceeds reserved capacity'
    # Directory existence is a durable fail-closed marker even if interrupted during writing.
    mkdir "$batch"
    printf '%s\n' "$ids" >"$batch/manifest"
    while IFS="$(printf '\t')" read -r id frame; do
      printf '%s\n' "$frame" >"$batch/$id.frame"
      write_state "$id" reserved -
    done <<< "$ids"
    ;;
  dispatch|start|finish|cancel)
    [ "$#" -ge 1 ] || die 'slice id required'
    id=$1; valid_id "$id"; current=$(state "$id")
    case "$action" in
      dispatch) [ "$#" -eq 1 ] && [ "$current" = reserved ] || die 'not reserved'
        write_state "$id" launching - ;;
      start)
        [ "$#" -eq 2 ] && [ "$current" = launching ] || die 'not launching'
        positive "$2"; write_state "$id" running "$2" ;;
      finish)
        [ "$#" -eq 2 ] && [ "$current" = running ] || die 'not running'
        case "$2" in ''|*[!0-9]*) die 'invalid exit code' ;; esac
        [ "$2" -le 255 ] || die 'invalid exit code'
        pid=$(cut -f 2 "$batch/$id.state")
        if kill -0 "$pid" 2>/dev/null || [ -n "$(ps -p "$pid" -o pid= 2>/dev/null)" ]; then
          die 'worker still exists; wait before finishing lease'
        fi
        write_state "$id" finished "$2" ;;
      cancel)
        [ "$#" -eq 1 ] && [ "$current" = reserved ] || die 'only an undispatched reservation may be canceled'
        write_state "$id" canceled - ;;
    esac
    ;;
  status)
    [ "$#" -eq 0 ] || die 'status takes no arguments'
    [ -f "$batch/manifest" ] || die 'no complete active manifest'
    while IFS="$(printf '\t')" read -r id frame; do
      valid_id "$id"; state "$id" >/dev/null
      printf '%s\t%s\t%s\n' "$id" "$frame" "$(cat "$batch/$id.state")"
    done <"$batch/manifest"
    ;;
  close)
    [ "$#" -eq 0 ] || die 'close takes no arguments'
    [ -f "$batch/manifest" ] || die 'no complete active manifest'
    while IFS="$(printf '\t')" read -r id frame; do
      valid_id "$id"
      case "$(state "$id")" in finished|canceled) ;; *) die "unresolved lease: $id ($frame)" ;; esac
    done <"$batch/manifest"
    archive_batch
    ;;
  recover-reserved)
    [ "$#" -eq 0 ] || die 'recover-reserved takes no arguments'
    [ ! -e "$work/lock" ] && [ ! -e "$work/supervisor-lock" ] || die 'an owner lock exists'
    [ -d "$batch" ] && [ ! -L "$batch" ] && [ -f "$batch/manifest" ] && [ ! -L "$batch/manifest" ] ||
      die 'no complete active manifest'
    awk -F '\t' 'NF!=2 || $1 !~ /^[A-Za-z0-9_-]+$/ || seen[$1]++ ||
      $2 !~ /^(specs|openspec)\/[A-Za-z0-9_.\/-]+\.md$/ || $2 ~ /(^|\/)\.\.(\/|$)/ {bad=1}
      END {exit (bad || NR==0)}' "$batch/manifest" || die 'invalid manifest'
    expected=0
    while IFS="$(printf '\t')" read -r id frame; do
      valid_id "$id"
      [ -f "$batch/$id.frame" ] && [ ! -L "$batch/$id.frame" ] &&
        [ "$(cat "$batch/$id.frame")" = "$frame" ] || die 'incomplete reservation'
      current=$(state "$id")
      case "$current" in reserved|canceled) ;; *) die "ambiguous lease: $id" ;; esac
      [ "$(cat "$batch/$id.state")" = "$(printf '%s\t-' "$current")" ] || die 'invalid reservation state'
      expected=$((expected+1))
    done <"$batch/manifest"
    actual=0
    for entry in "$batch"/*.state; do
      [ -f "$entry" ] && [ ! -L "$entry" ] || die 'invalid lease state'
      actual=$((actual+1))
    done
    [ "$actual" -eq "$expected" ] || die 'unexpected lease state'
    for entry in "$batch"/*.journal; do
      [ ! -e "$entry" ] && [ ! -L "$entry" ] || die 'unexpected worker journal'
    done
    # All entries verified before changing any; crash during cancellation remains recoverable.
    while IFS="$(printf '\t')" read -r id frame; do
      write_state "$id" canceled -
    done <"$batch/manifest"
    archive_batch
    ;;
  *) die 'unknown action' ;;
esac
