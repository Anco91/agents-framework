#!/usr/bin/env bash
# Read-only greedy batch selector: never dispatches, mutates, or integrates anything.
set -eu
die() { printf 'parallel-plan: %s\n' "$*" >&2; exit 2; }
[ "$#" -eq 3 ] || die 'usage: parallel-plan.sh <master> <factory-work-dir> <limit>'
master=$1; work=$2; limit=$3
case "$limit" in ''|0*|*[!0-9]*) die 'limit must be a positive integer' ;; esac
script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
case "$work" in /*) ;; *) die 'work directory must be absolute' ;; esac
base=$(git rev-parse HEAD)
ready=$(bash "$script_dir/dependencies.sh" ready "$master") || exit 2
selected=''
count=0
# A conflict between path ancestors is conservatively rejected, not only exact matches.
compatible() {
  printf '%s\n' "$1" | CLAIMS_IN_USE="$2" awk -F '\t' '
    function overlap(a,b) {a=tolower(a); b=tolower(b); sub(/\/$/,"",a); sub(/\/$/,"",b); return a==b || index(a,b "/")==1 || index(b,a "/")==1}
    BEGIN {n=split(ENVIRON["CLAIMS_IN_USE"],lines,"\n")}
    NF==2 {
      if ($1 !~ /^(R|W)$/ || $2 !~ /^(file|resource):[A-Za-z0-9_.][A-Za-z0-9_.\/-]*$/ ||
          $2 ~ /(^|[:\/])\.\.?($|\/)/ || $2 ~ /\/\//) {bad=1; next}
      for (i=1;i<=n;i++) {split(lines[i],r,"\t"); if(($1=="W"||r[1]=="W") && overlap($2,r[2])) bad=1}
    }
    NF!=2 {bad=1}
    END {exit bad}'
}
while IFS= read -r frame; do
  [ -n "$frame" ] || continue
  case "$frame" in */frame.md) id=$(basename "$(dirname "$frame")") ;; *) id=$(basename "$frame" .md) ;; esac
  case "$id" in ''|*[!A-Za-z0-9_-]*) die 'invalid slice id' ;; esac
  [ ! -e "$work/parked/$id" ] || continue
  clone=$work/clones/$id
  [ -f "$clone/$frame" ] && [ ! -L "$clone/$frame" ] && [ -f "$work/state/$id.base" ] || continue
  [ "$(cat "$work/state/$id.base")" = "$base" ] || continue
  claims=$(
    cd "$clone"
    [ "$(bash "$script_dir/phase.sh" status "$frame")" = tests-locked ] || exit 2
    [ "$(awk '/^id:/ {print $2; exit}' "$frame")" = "$id" ] || exit 2
    AGENTS_FW_RUNS_DIR=docs/phases bash "$script_dir/ledger.sh" verify "$id" >/dev/null || exit 2
    bash "$script_dir/test-lock.sh" "$frame" >/dev/null || exit 2
    git merge-base --is-ancestor "$base" HEAD || exit 2
    git diff --quiet HEAD -- || exit 2
    bash "$script_dir/phase.sh" reservations "$frame" || exit 2
    git diff --no-renames --name-only "$base" HEAD | awk '{print "W\tfile:" $0}'
  ) || continue
  compatible "$claims" "$selected" || continue
  selected=${selected:+$selected$'\n'}$claims
  printf '%s\n' "$frame"
  count=$((count+1))
  [ "$count" -lt "$limit" ] || break
done <<< "$ready"
