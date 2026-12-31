#!/usr/bin/env bash
# Phase state machine for one sub-spec Frame (DD11, DD12). The phase ledger is the source of truth;
# the `phase:` front matter line is only a mirror. Exit 1: check failed; exit 2: illegal or usage.
# usage: phase.sh status|allowed|locked|reservations|plan-check|check-diff <frame>
#        phase.sh run-tests <frame> -- <command...>
#        phase.sh advance <frame> <framed|tests-locked|executing|review|done|blocked>
#        phase.sh commit <frame> <message>        stage all, commit with the Spec: trailer
#        phase.sh finish <frame> -- <command...>  record the tests, then advance to review (one call)
#        phase.sh block <frame> <reason>          record the reason and advance to blocked
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ledger="$script_dir/ledger.sh"
phases_dir=${AGENTS_FW_PHASES_DIR:-docs/phases}
state_dir=${AGENTS_FW_STATE_DIR:-.agents-fw/.state}

die() { # die <code> <message>
  printf 'phase: %s\n' "$2" >&2
  exit "$1"
}

usage() {
  die 2 'usage: phase.sh status|allowed|reservations|plan-check|check-diff <frame> | run-tests|finish <frame> -- <cmd> | advance <frame> <to> | commit <frame> <msg> | block <frame> <reason>'
}

front() { # front <key> <frame>: scalar front matter value
  awk -v k="$1" 'NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit }
    f && index($0, k ":") == 1 { v = substr($0, length(k) + 2); gsub(/^[ \t]+|[ \t]+$/, "", v); print v; exit }' "$2"
}

locked_tests() { # one path per line
  awk 'NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit }
    f && /^locked_tests:/ { l = 1; next }
    f && l && /^  -[ \t]*/ { v = $0; sub(/^  -[ \t]*/, "", v); sub(/[ \t]+$/, "", v); if (v != "") print v; next }
    f && l { l = 0 }' "$1"
}

frame_paths() { # paths listed under ### Create and ### Modify (first table cell, or inline code in prose)
  awk '/^#/ { s = ($0 ~ /^### (Create|Modify)[ \t]*$/); next }
    !s { next }
    /^\|/ { split($0, c, "|"); line = c[2] } !/^\|/ { line = $0 }
    { while (match(line, /`[^` ]+`/)) { print substr(line, RSTART + 1, RLENGTH - 2); line = substr(line, RSTART + RLENGTH) } }' "$1" | sort -u
}

read_paths() { # declared read paths, reuse and exemplars
  awk '/^#/ { s = ($0 ~ /^### (Read \(allow-list\)|Reuse|Style exemplars)([ \t]|$)/); next }
    s { line=$0; if ($0 ~ /^\|/) {split($0,c,"|"); line=c[2]}
      while (match(line, /`[^` ]+`/)) {print substr(line,RSTART+1,RLENGTH-2); line=substr(line,RSTART+RLENGTH)} }' "$1" | sort -u
}

reservations() { # resource claims must be explicit; read/read is shareable
  claims=$(awk '
    /^## Parallel resources[ \t]*$/ {s=1; next}
    /^#/ {s=0}
    s && /^- / {
      if ($0 !~ /^- (read|write) [A-Za-z0-9_][A-Za-z0-9_.\/-]*[ \t]*$/) {bad=1; next}
      print ($2=="read"?"R":"W") "\tresource:" $3
    }
    END {if(bad) exit 2}' "$1") || return 2
  [ -n "$claims" ] || return 2
  paths=$(frame_paths "$1")
  [ -n "$paths" ] || return 2
  { printf '%s\n' "$paths"; locked_tests "$1"; } | awk '{print "W\tfile:" $0}'
  read_paths "$1" | awk '{print "R\tfile:" $0}'
  printf '%s\n' "$claims"
}

evidence_dir() { # review.md and published holdouts: the change folder, or specs/<id>/ for a plain sub-spec
  case "$1" in */frame.md | frame.md) dirname "$1" ;; *) printf '%s\n' "${1%.md}" ;; esac
}

allowed() { # allowed <frame> [<frame path>]: Frame paths, then directory prefixes ending with /
  frame_paths "$1"
  case "${2:-$1}" in */frame.md | frame.md) ;; *) printf '%s\n' "${2:-$1}" specs/SPEC_MASTER.md ;; esac
  printf '%s/\n' "$(evidence_dir "${2:-$1}")" docs/handoffs docs/runs "$phases_dir"
}

frame_id() {
  id=$(front id "$1")
  case "$id" in
    '' | *[!A-Za-z0-9_-]*) die 1 "frame has no valid id: $1" ;;
  esac
  printf '%s' "$id"
}

phase_ledger() { # phase_ledger <args...>: ledger.sh on the committed phase ledger
  AGENTS_FW_RUNS_DIR=$phases_dir AGENTS_FW_LEDGER_COMMIT=1 bash "$ledger" "$@"
}

last_event() { # last_event <id> <agents_fw kind>: last ledger line of that kind
  file="$phases_dir/$1.jsonl"
  [ -f "$file" ] || return 0
  grep -F "\"agents_fw\":\"$2\"" "$file" | tail -n 1
}

value() { # value <key> <json line>
  printf '%s' "$2" | sed -n "s/.*\"ev\":{.*\"$1\":\"*\([A-Za-z0-9_.-]*\)\"*[,}].*/\1/p"
}

status() {
  to=$(value to "$(last_event "$(frame_id "$1")" phase)")
  printf '%s\n' "${to:-draft}"
}

head_sha() {
  git rev-parse --verify -q HEAD 2>/dev/null || printf 'none'
}

clean_tree() { # true when only the phase ledger and framework state differ from HEAD
  dirty=$(git status --porcelain 2>/dev/null | awk '{ p = substr($0, 4) } p !~ "^(\\.agents-fw/(\\.state|runs|holdout)/|'"$phases_dir"'/)"' | head -n 1)
  [ -z "$dirty" ] && printf true || printf false
}

is_allowed() { # is_allowed <path> <allowed-list>
  printf '%s\n' "$2" | while IFS= read -r a; do
    case "$a" in
      */) case "$1" in "$a"*) echo yes; break ;; esac ;;
      *) [ "$1" != "$a" ] || { echo yes; break; } ;;
    esac
  done | grep -q yes
}

plan_check() { # Structural check only: the Advisor/Reviewer own semantic quality.
  awk '
    /^## Implementation plan[ \t]*$/ {sections++; s=1; next}
    /^## / {s=0}
    s && /^\|/ {
      if ($0 == "| Step | Paths | How | Why | Verify |" ||
          $0 == "|---|---|---|---|---|") next
      if (split($0, c, "|") != 7 || c[1] != "" || c[7] != "") {bad=1; next}
      for (i=2; i<=6; i++) {
        gsub(/^[ \t]+|[ \t]+$/, "", c[i])
        if (c[i] == "" || c[i] ~ /^<.*>$/) bad=1
      }
      n++
      if (c[2] !~ /^[1-9][0-9]*$/ || c[2]+0 != n) bad=1
    }
    END {if (sections != 1 || n < 1 || n > 30 || bad) exit 1}' "$1" ||
    die 1 'Implementation plan requires one table with 1–30 consecutive complete steps (Paths, How, Why, Verify)'
}

contract() { # the Frame contract the Executor may not change: paths, lock, holdouts, obligations
  # Keep the actual design/signatures/instructions, not just the listed paths.
  # Mutable test requests, proposed tests, handoffs and phase metadata are separate.
  awk '/^## / {s=($0 ~ /^## (Goal|Acceptance criteria|Interaction contract|Implementation plan|Frame|Out of scope)[ \t]*$/)}
    s {print "instruction: " $0}' "$1"
  frame_paths "$1"
  read_paths "$1" | sed 's/^/read: /'
  awk '/^## Parallel resources[ \t]*$/ {s=1; next} /^#/ {s=0} s {print "resource: " $0}' "$1"
  locked_tests "$1" | sed 's/^/locked: /'
  printf 'locked_at: %s\nholdout_sha: %s\n' "$(front locked_at "$1")" "$(front holdout_sha "$1")"
  awk '/^#/ { s = ($0 ~ /^## Obligations[ \t]*$/); next } s && /^[0-9]+\. / { print "obligation: " $0 }' "$1"
}

check_diff() {
  id=$(frame_id "$1")
  base=$(value base "$(grep -F '"base":"' "$phases_dir/$id.jsonl" 2>/dev/null | tail -n 1)")
  [ -n "$base" ] || die 1 "no executing base recorded for $id"
  bad=0
  reference=$1
  if git cat-file -e "$base:$1" 2>/dev/null; then
    reference="${TMPDIR:-/tmp}/frame-base.$$"
    git show "$base:$1" >"$reference"
    if [ "$(contract "$reference")" != "$(contract "$1")" ]; then
      printf 'Frame contract changed since base %s (instructions, paths, locked tests, locked_at, holdout_sha or obligations; a re-lock is a GIT-7 gate)\n' "$base" >&2
      bad=1
    fi
  fi
  list=$(allowed "$reference" "$1")
  locked=$(locked_tests "$reference")
  [ "$reference" = "$1" ] || rm -f "$reference"
  changed=$( { git diff --name-only "$base" --; git ls-files --others --exclude-standard; } | sort -u)
  for path in $changed; do
    case "$path" in .agents-fw/.state/* | .agents-fw/runs/* | .agents-fw/holdout/*) continue ;; esac
    if printf '%s\n' "$locked" | grep -qxF "$path"; then
      printf 'locked test changed since base: %s\n' "$path" >&2
      bad=1
    elif ! is_allowed "$path" "$list"; then
      printf 'outside the Frame: %s\n' "$path" >&2
      bad=1
    fi
  done
  [ "$bad" -eq 0 ] || exit 1
  printf 'check-diff: OK\n'
}

legal() { # legal <from> <to>
  case "$1>$2" in
    'draft>framed' | 'framed>tests-locked' | 'tests-locked>executing' | 'executing>review') return 0 ;;
    'review>done' | 'review>executing' | 'blocked>framed' | 'blocked>executing') return 0 ;;
    'done>blocked' | 'blocked>blocked') return 1 ;;
    *'>blocked') return 0 ;;
  esac
  return 1
}

check() { # check <frame> <to>: exit 1 with a reason when the transition check fails
  id=$(frame_id "$1")
  case "$2" in
    framed)
      [ -n "$(frame_paths "$1")" ] || die 1 "Frame lists no Create or Modify path"
      grep -q '^### Forbidden' "$1" || die 1 "Frame has no ### Forbidden section"
      ;;
    tests-locked)
      bash "$script_dir/test-lock.sh" "$1" >/dev/null || die 1 "test-lock.sh failed"
      if [ -n "$(locked_tests "$1")" ]; then
        code=$(value exit "$(last_event "$id" tests)")
        [ -n "$code" ] && [ "$code" != 0 ] || die 1 "no red run of the locked tests recorded (TEST-4)"
      fi
      ;;
    review)
      check_diff "$1" >/dev/null || die 1 "block check failed"
      bash "$script_dir/test-lock.sh" "$1" >/dev/null || die 1 "test-lock.sh failed"
      event=$(last_event "$id" tests)
      [ "$(value exit "$event")" = 0 ] || die 1 "no green test run recorded"
      [ "$(value head "$event")" = "$(head_sha)" ] || die 1 "green run is not at the current HEAD"
      [ "$(value clean "$event")" = true ] || die 1 "green run was on a dirty tree"
      [ "$(clean_tree)" = true ] || die 1 "working tree changed since the green run"
      if [ -f ARCHITECTURE.md ]; then
        bash "$script_dir/arch-check.sh" >/dev/null || die 1 "arch-check.sh failed"
      fi
      ;;
    done)
      review="$(evidence_dir "$1")/review.md"
      grep -q '^Verdict: approve' "$review" 2>/dev/null || die 1 "$review has no 'Verdict: approve'"
      count=$(awk '/^#/ { s = ($0 ~ /^## Obligations[ \t]*$/); next } s && /^[0-9]+\. / { n++ } END { print n + 0 }' "$1")
      n=1
      while [ "$n" -le "$count" ]; do
        grep -q "^O$n: pass" "$review" || die 1 "obligation O$n has no 'O$n: pass' in $review"
        n=$((n + 1))
      done
      expected=$(front holdout_sha "$1")
      if [ -n "$expected" ]; then
        event=$(last_event "$id" holdout)
        [ "$(value exit "$event")" = 0 ] && [ "$(value sha "$event")" = "$expected" ] &&
          [ "$(value head "$event")" = "$(head_sha)" ] || die 1 "no green holdout run of the sealed digest at HEAD (DD14)"
      fi
      ;;
  esac
}

mirror() { # mirror <frame> <phase>: rewrite or insert the phase: line in the front matter
  tmp="$1.tmp.$$"
  awk -v p="$2" 'NR == 1 && $0 == "---" { f = 1; print; next }
    f && /^phase:/ { print "phase: " p; done = 1; next }
    f && $0 == "---" { if (!done) print "phase: " p; f = 0; print; next }
    { print }' "$1" >"$tmp"
  mv "$tmp" "$1"
}

advance() {
  [ "$#" -eq 2 ] || usage
  [ -f "$1" ] || die 2 "no frame: $1"
  id=$(frame_id "$1")
  from=$(status "$1")
  case "$2" in framed | tests-locked | executing | review | done | blocked) ;; *) die 2 "unknown phase: $2" ;; esac
  legal "$from" "$2" || die 2 "illegal transition: $from -> $2"
  check "$1" "$2"
  extra=''
  [ "$2" != executing ] || extra=",\"base\":\"$(head_sha)\""
  phase_ledger append "$id" "{\"agents_fw\":\"phase\",\"from\":\"$from\",\"to\":\"$2\",\"head\":\"$(head_sha)\"$extra}"
  mirror "$1" "$2"
  mkdir -p "$state_dir"
  if [ "$2" = executing ]; then
    printf '%s\n' "$1" >"$state_dir/active-frame"
  elif [ "$2" = 'done' ] && [ "$(cat "$state_dir/active-frame" 2>/dev/null)" = "$1" ]; then
    rm -f "$state_dir/active-frame"
  fi
  printf '%s: %s -> %s\n' "$id" "$from" "$2"
}

run_tests() {
  [ "$#" -ge 3 ] && [ "$2" = -- ] || usage
  frame=$1
  shift 2
  id=$(frame_id "$frame")
  code=0
  "$@" || code=$?
  phase_ledger append "$id" "{\"agents_fw\":\"tests\",\"exit\":$code,\"head\":\"$(head_sha)\",\"clean\":$(clean_tree)}"
  exit "$code"
}

commit_work() { # commit_work <frame> <message>
  [ "$#" -eq 2 ] || usage
  git add -A
  git commit -q -m "$2" -m "Spec: $1" || die 1 'nothing to commit'
  git log -1 --format='commit %h %s'
}

finish() { # finish <frame> -- <command...>
  [ "$#" -ge 3 ] && [ "$2" = -- ] || usage
  frame=$1
  shift 2
  [ "$(clean_tree)" = true ] || die 1 'working tree is dirty: run phase.sh commit first'
  code=0
  (run_tests "$frame" -- "$@") || code=$?
  [ "$code" -eq 0 ] || die 1 "tests failed (exit $code); the phase stays $(status "$frame")"
  advance "$frame" review
}

block() { # block <frame> <reason>
  [ "$#" -eq 2 ] || usage
  reason=$(printf '%s' "$2" | tr -c 'A-Za-z0-9 ._-' ' ')
  id=$(frame_id "$1")
  from=$(status "$1")
  legal "$from" blocked || die 2 "illegal transition: $from -> blocked"
  phase_ledger append "$id" "{\"agents_fw\":\"phase\",\"from\":\"$from\",\"to\":\"blocked\",\"head\":\"$(head_sha)\",\"reason\":\"$reason\"}"
  mirror "$1" blocked
  printf '%s: %s -> blocked (%s)\n' "$id" "$from" "$reason"
}

[ "$#" -ge 2 ] || usage
command=$1
shift
[ -f "$1" ] || die 2 "no frame: $1"
case "$command" in
  status) status "$1" ;;
  allowed) allowed "$1" ;;
  reservations) reservations "$1" ;;
  locked) locked_tests "$1" ;;
  plan-check) plan_check "$1" ;;
  check-diff) check_diff "$1" ;;
  run-tests) run_tests "$@" ;;
  advance) advance "$@" ;;
  commit) commit_work "$@" ;;
  finish) finish "$@" ;;
  block) block "$@" ;;
  *) usage ;;
esac
