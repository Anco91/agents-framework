#!/usr/bin/env bash
# Fail-closed gate for CI or a commit-msg hook (DD11, DD12): phase ledger chain and append-only
# history, phase mirror, git-diff block check, test lock, commit trailers. Exit 1 on any failure.
# usage: gate.sh <frame> [--base <ref>]   (default base: merge-base with main or origin/main)
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
phases_dir=${AGENTS_FW_PHASES_DIR:-docs/phases}
frame=''
base=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --base) [ "$#" -ge 2 ] || { echo 'usage: gate.sh <frame> [--base <ref>]' >&2; exit 2; }; base=$2; shift 2 ;;
    -*) echo 'usage: gate.sh <frame> [--base <ref>]' >&2; exit 2 ;;
    *) frame=$1; shift ;;
  esac
done
[ -n "$frame" ] && [ -f "$frame" ] || { echo "gate: no frame: $frame" >&2; exit 2; }
if [ -z "$base" ]; then
  base=$(git merge-base HEAD main 2>/dev/null || git merge-base HEAD origin/main 2>/dev/null) ||
    { echo 'gate: no base; pass --base <ref>' >&2; exit 2; }
fi

failures=0
problem() {
  printf 'gate: %s\n' "$*"
  failures=$((failures + 1))
}

id=$(awk 'NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit } f && /^id:/ { sub(/^id:[ \t]*/, ""); print; exit }' "$frame")
ledger_file="$phases_dir/$id.jsonl"

# 1. Phase ledger: valid chain, and an extension of the base version (append-only).
if [ -f "$ledger_file" ]; then
  out=$(AGENTS_FW_RUNS_DIR=$phases_dir bash "$script_dir/ledger.sh" verify "$id" 2>&1) || problem "phase ledger $out"
  if git cat-file -e "$base:$ledger_file" 2>/dev/null; then
    n=$(git show "$base:$ledger_file" | awk 'END { print NR }')
    if [ "$(git show "$base:$ledger_file")" != "$(head -n "$n" "$ledger_file")" ]; then
      problem "phase ledger is not append-only against $base"
    fi
  fi
fi

# 2. The phase mirror equals the ledger.
mirror=$(awk 'NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit } f && /^phase:/ { sub(/^phase:[ \t]*/, ""); print; exit }' "$frame")
actual=$(bash "$script_dir/phase.sh" status "$frame")
[ -z "$mirror" ] || [ "$mirror" = "$actual" ] || problem "phase mirror '$mirror' differs from the ledger '$actual'"

# 3. Block check once execution started.
case "$actual" in
  executing | review | done)
    bash "$script_dir/phase.sh" check-diff "$frame" >/dev/null 2>"${TMPDIR:-/tmp}/gate.$$" ||
      while IFS= read -r line; do problem "$line"; done <"${TMPDIR:-/tmp}/gate.$$"
    rm -f "${TMPDIR:-/tmp}/gate.$$"
    ;;
esac

# 4. Framework files match the installed MANIFEST (the guards do not judge themselves).
if [ -f .agents-fw/MANIFEST ]; then
  while read -r hash path; do
    case "$path" in
      .agents-fw/.state/* | .agents-fw/runs/* | .agents-fw/holdout/*) continue ;;
      .agents-fw/*) ;;
      *) continue ;;
    esac
    if [ ! -f "$path" ]; then
      problem "MANIFEST: missing $path"
    elif [ "$( (sha256sum "$path" 2>/dev/null || shasum -a 256 "$path") | cut -d ' ' -f 1)" != "$hash" ]; then
      problem "MANIFEST: $path differs from the installed framework"
    fi
  done <.agents-fw/MANIFEST
fi

# 5. Locked tests unchanged since locked_at.
out=$(bash "$script_dir/test-lock.sh" "$frame" 2>&1) || problem "test-lock failed: $(printf '%s' "$out" | tr '\n' ' ')"

# 6. Every commit since base carries Spec: or Track: fast (GIT-1, WF-6).
for sha in $(git rev-list "$base..HEAD"); do
  git log -1 --format=%B "$sha" | grep -Eq '^(Spec: |Track: fast)' ||
    problem "missing Spec:/Track: fast trailer: $(git log -1 --format='%h %s' "$sha")"
done

if [ "$failures" -gt 0 ]; then
  printf 'gate: FAIL (%s)\n' "$failures"
  exit 1
fi
printf 'gate: OK\n'
