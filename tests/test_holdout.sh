#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

S="$ROOT/framework/scripts"
proj="$TEST_ROOT/proj"
frame=openspec/changes/c1/frame.md
hdir=.agents-fw/holdout/c1
mkdir -p "$proj/openspec/changes/c1" "$proj/src" "$proj/tests" "$proj/$hdir"
git_init "$proj"
cd "$proj"
commit() { git add -A && git commit -qm "$1" -m 'Spec: openspec/changes/c1/frame.md'; }
code_of() { c=0; "$@" >"$TEST_ROOT/out" 2>&1 || c=$?; printf '%s' "$c"; }
run_holdout() { bash "$S/holdout.sh" run "$frame" -- sh -c 'for f in "$HOLDOUT_DIR"/*.sh; do sh "$f" || exit 1; done'; }

{
  printf -- '---\nid: c1\nstatus: draft\nphase: draft\ntier: small\nlocked_at:\n'
  printf 'locked_tests:\n  - tests/c1_test.sh\n---\n\n## Obligations\n\n'
  printf '1. `a` prints a.\n2. `a` exits 0.\n\n## Frame\n\n### Create\n\n`src/a.sh`.\n\n'
  printf '### Forbidden\n\n- Anything else.\n'
} >"$frame"
printf '[ -f src/a.sh ]\n' >tests/c1_test.sh
printf '[ "$(sh src/a.sh)" = a ]\n' >"$hdir/h1.sh"

# seal: the digest goes in the front matter; the holdout dir is gitignored.
digest=$(bash "$S/holdout.sh" seal "$frame")
assert_eq 64 "${#digest}" "sha256 digest"
assert_file_contains "$frame" "holdout_sha: $digest"
assert_file .agents-fw/holdout/.gitignore
commit 'chore: seed'
if git ls-files | grep -q '^.agents-fw/holdout/c1/'; then fail "holdout committed before review"; fi

# Phase flow up to review.
bash "$S/phase.sh" advance "$frame" framed >/dev/null
sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
bash "$S/phase.sh" run-tests "$frame" -- sh tests/c1_test.sh >/dev/null 2>&1 || true
bash "$S/phase.sh" advance "$frame" tests-locked >/dev/null
commit 'test: lock'
bash "$S/phase.sh" advance "$frame" executing >/dev/null
commit 'chore: executing'
printf 'echo a\n' >src/a.sh
commit 'feat: a'
bash "$S/phase.sh" run-tests "$frame" -- sh tests/c1_test.sh >/dev/null
bash "$S/phase.sh" advance "$frame" review >/dev/null

# run: records the result in the phase ledger; a changed holdout is refused before running.
assert_eq 0 "$(code_of run_holdout)" "holdout green"
assert_file_contains docs/phases/c1.jsonl '"agents_fw":"holdout","exit":0'
printf '# edited\n' >>"$hdir/h1.sh"
assert_eq 1 "$(code_of run_holdout)" "tampered holdout refused"
assert_file_contains "$TEST_ROOT/out" 'digest'
sed '$d' "$hdir/h1.sh" >"$TEST_ROOT/h" && mv "$TEST_ROOT/h" "$hdir/h1.sh"

# done needs: green holdout at HEAD, every obligation passed, and approval.
printf '# Review\n\nO1: pass\nVerdict: approve\n' >openspec/changes/c1/review.md
assert_eq 1 "$(code_of bash "$S/phase.sh" advance "$frame" 'done')" "missing O2"
assert_file_contains "$TEST_ROOT/out" 'O2'
printf '# Review\n\nO1: pass\nO2: fail\nVerdict: approve\n' >openspec/changes/c1/review.md
assert_eq 1 "$(code_of bash "$S/phase.sh" advance "$frame" 'done')" "failed obligation"
printf '# Review\n\nO1: pass\nO2: pass\nVerdict: approve\n' >openspec/changes/c1/review.md
printf 'echo b\n' >src/a.sh
commit 'feat: regress'
assert_eq 1 "$(code_of bash "$S/phase.sh" advance "$frame" 'done')" "holdout not green at HEAD"
assert_file_contains "$TEST_ROOT/out" 'holdout'
assert_eq 1 "$(code_of run_holdout)" "holdout red"
git revert -q --no-edit HEAD
git commit -q --amend -m 'revert regress' -m 'Spec: openspec/changes/c1/frame.md'
run_holdout >/dev/null
bash "$S/phase.sh" advance "$frame" 'done' >/dev/null

# publish: holdouts land beside the frame (allowed by the block check) for the review commit.
bash "$S/holdout.sh" publish "$frame" >/dev/null
assert_file openspec/changes/c1/holdout/h1.sh
commit 'test: publish holdouts'
bash "$S/phase.sh" check-diff "$frame" >/dev/null

# The handoff states the recorded test facts, not the agent's claim.
created=$(bash "$S/new-handoff.sh" "$frame")
assert_file_contains "$created" 'Ledger: tests green'
assert_file_contains "$created" 'holdout green'
