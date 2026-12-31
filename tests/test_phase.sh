#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

phase="$ROOT/framework/scripts/phase.sh"
proj="$TEST_ROOT/proj"
frame=openspec/changes/c1/frame.md
mkdir -p "$proj/openspec/changes/c1" "$proj/src" "$proj/tests"
git_init "$proj"
cd "$proj"

write_frame() { # write_frame <path> <id> [no-forbidden]
  {
    printf -- '---\nid: %s\nstatus: draft\nphase: draft\ntier: small\nlocked_at:\n' "$2"
    printf 'locked_tests:\n  - tests/c1_test.sh\n---\n\n# Frame\n\n## Frame\n\n### Create\n\n'
    printf '| Path | Role | Exports |\n|---|---|---|\n| `src/a.sh` | new | `a` |\n\n### Modify\n\n'
    printf '| Path | Change |\n|---|---|\n| `src/b.sh` | edit |\n\n'
    [ "${3:-}" = no-forbidden ] || printf '### Forbidden\n\n- Any file not listed above.\n'
  } >"$1"
}
commit() { git add -A && git commit -qm "$1" -m 'Spec: openspec/changes/c1/frame.md'; }
expect_status() { # expect_status <code> <cmd...>
  want=$1
  shift
  got=0
  "$@" >"$TEST_ROOT/out" 2>&1 || got=$?
  [ "$got" = "$want" ] || fail "expected exit $want from '$*', got $got: $(cat "$TEST_ROOT/out")"
}

write_frame "$frame" c1
expect_status 1 bash "$phase" plan-check "$frame"
cat >>"$frame" <<'PLAN'

## Implementation plan

| Step | Paths | How | Why | Verify |
|---|---|---|---|---|
| 1 | src/a.sh | export a | reuse shell | bash tests/c1_test.sh |
| 2 | src/b.sh | call a | preserve contract | bash tests/c1_test.sh |
PLAN
expect_status 0 bash "$phase" plan-check "$frame"
cp "$frame" "$TEST_ROOT/valid-plan"
sed 's/| 2 | src\/b.sh/| 3 | src\/b.sh/' "$TEST_ROOT/valid-plan" >"$frame"
expect_status 1 bash "$phase" plan-check "$frame"
sed 's/| reuse shell |/|   |/' "$TEST_ROOT/valid-plan" >"$frame"
expect_status 1 bash "$phase" plan-check "$frame"
cp "$TEST_ROOT/valid-plan" "$frame"
printf 'echo b\n' >src/b.sh
printf '[ -f src/a.sh ]\n' >tests/c1_test.sh
commit 'chore: seed'

# Status defaults to draft; illegal jumps exit 2.
assert_eq draft "$(bash "$phase" status "$frame")" "initial phase"
expect_status 2 bash "$phase" advance "$frame" tests-locked
expect_status 2 bash "$phase" advance "$frame" bogus

# Frame without Forbidden cannot be framed.
write_frame openspec/changes/c1/other.md c2 no-forbidden
expect_status 1 bash "$phase" advance openspec/changes/c1/other.md framed
rm openspec/changes/c1/other.md

# draft -> framed: committed phase ledger, mirror updated, no gitignore.
bash "$phase" advance "$frame" framed >/dev/null
assert_eq framed "$(bash "$phase" status "$frame")" "framed"
assert_file docs/phases/c1.jsonl
assert_no_file docs/phases/.gitignore
assert_file_contains "$frame" 'phase: framed'
assert_file_contains docs/phases/c1.jsonl '"to":"framed"'

# framed -> tests-locked needs test-lock and a red tests event.
sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
commit 'test: lock'
expect_status 1 bash "$phase" advance "$frame" tests-locked
expect_status 1 bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh
assert_file_contains docs/phases/c1.jsonl '"agents_fw":"tests","exit":1'
bash "$phase" advance "$frame" tests-locked >/dev/null
commit 'chore: tests locked'

# tests-locked -> executing records base and the active frame.
bash "$phase" advance "$frame" executing >/dev/null
assert_file_contains docs/phases/c1.jsonl '"base":"'
assert_file .agents-fw/.state/active-frame
assert_file_contains .agents-fw/.state/active-frame "$frame"
commit 'chore: executing'

# The implementation instructions and signatures are immutable during execution.
sed 's/| new | `a` |/| new | `other` |/' "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
expect_status 1 bash "$phase" check-diff "$frame"
git checkout -q -- "$frame"
sed 's/reuse shell/choose a new architecture/' "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
expect_status 1 bash "$phase" check-diff "$frame"
git checkout -q -- "$frame"

# executing -> review: block check catches out-of-frame and locked-test edits.
printf 'echo a\n' >src/a.sh
printf 'echo b2\n' >src/b.sh
printf 'evil\n' >src/evil.sh
commit 'feat: work'
bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh >/dev/null
expect_status 1 bash "$phase" advance "$frame" review
assert_file_contains "$TEST_ROOT/out" 'src/evil.sh'
expect_status 1 bash "$phase" check-diff "$frame"
git rm -q src/evil.sh
printf '# tampered\n' >>tests/c1_test.sh
commit 'feat: drop evil, tamper test'
bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh >/dev/null
expect_status 1 bash "$phase" advance "$frame" review
assert_file_contains "$TEST_ROOT/out" 'tests/c1_test.sh'
git checkout -q HEAD~1 -- tests/c1_test.sh
commit 'fix: restore locked test'

# Green tests must be recorded at the current HEAD on a clean tree.
expect_status 1 bash "$phase" advance "$frame" review
bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh >/dev/null
commit 'chore: green'
expect_status 1 bash "$phase" advance "$frame" review
bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh >/dev/null
printf 'dirty\n' >>src/b.sh
expect_status 1 bash "$phase" advance "$frame" review
git checkout -q -- src/b.sh
bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh >/dev/null
bash "$phase" check-diff "$frame" >/dev/null
bash "$phase" advance "$frame" review >/dev/null
assert_eq review "$(bash "$phase" status "$frame")" "review"

# review -> done needs an approving review.md; done is final.
expect_status 1 bash "$phase" advance "$frame" 'done'
printf '# Review\n\nVerdict: changes\n' >openspec/changes/c1/review.md
expect_status 1 bash "$phase" advance "$frame" 'done'
printf '# Review\n\nVerdict: approve\n' >openspec/changes/c1/review.md
bash "$phase" advance "$frame" 'done' >/dev/null
assert_file_contains "$frame" 'phase: done'
expect_status 2 bash "$phase" advance "$frame" framed

# blocked is reachable and leaves to framed or executing.
write_frame openspec/changes/c1/b.md c3
bash "$phase" advance openspec/changes/c1/b.md blocked >/dev/null
expect_status 2 bash "$phase" advance openspec/changes/c1/b.md review
bash "$phase" advance openspec/changes/c1/b.md framed >/dev/null

# The phase ledger is a valid chain.
AGENTS_FW_RUNS_DIR=docs/phases bash "$ROOT/framework/scripts/ledger.sh" verify c1 >/dev/null
