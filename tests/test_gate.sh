#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

phase="$ROOT/framework/scripts/phase.sh"
gate="$ROOT/framework/scripts/gate.sh"
ledger="$ROOT/framework/scripts/ledger.sh"
proj="$TEST_ROOT/proj"
frame=openspec/changes/c1/frame.md
mkdir -p "$proj/openspec/changes/c1" "$proj/src" "$proj/tests"
git_init "$proj"
cd "$proj"

commit() { git add -A && git commit -qm "$1" -m 'Spec: openspec/changes/c1/frame.md'; }
expect_fail() { # expect_fail <needle> : gate must fail and mention needle
  if bash "$gate" "$frame" --base "$base" >"$TEST_ROOT/out" 2>&1; then
    fail "gate accepted: $1"
  fi
  assert_file_contains "$TEST_ROOT/out" "$1"
}

{
  printf -- '---\nid: c1\nstatus: draft\nphase: draft\ntier: small\nlocked_at:\n'
  printf 'locked_tests:\n  - tests/c1_test.sh\n---\n\n## Frame\n\n### Create\n\n'
  printf '| Path | Role | Exports |\n|---|---|---|\n| `src/a.sh` | new | `a` |\n\n'
  printf '### Modify\n\n| Path | Change |\n|---|---|\n| `src/b.sh` | edit |\n\n'
  printf '### Forbidden\n\n- Any file not listed above.\n'
} >"$frame"
printf 'echo b\n' >src/b.sh
printf '[ -f src/a.sh ]\n' >tests/c1_test.sh
commit 'chore: seed'
git branch -q -M main
git checkout -q -b feat/c1
bash "$phase" advance "$frame" framed >/dev/null
sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh >/dev/null || true
bash "$phase" advance "$frame" tests-locked >/dev/null
commit 'test: lock c1'
base=$(git rev-parse HEAD)
bash "$phase" advance "$frame" executing >/dev/null
commit 'chore: executing'
printf 'echo a\n' >src/a.sh
commit 'feat: a'

# A conforming branch passes.
bash "$gate" "$frame" --base "$base" >"$TEST_ROOT/out" 2>&1 || fail "gate rejected a valid branch: $(cat "$TEST_ROOT/out")"
assert_file_contains "$TEST_ROOT/out" 'gate: OK'

# A commit without Spec: or Track: fast fails.
printf 'echo b2\n' >src/b.sh
git add -A && git commit -qm 'feat: no trailer'
expect_fail 'trailer'
git reset -q --hard HEAD~1

# A forged phase mirror fails.
sed 's/^phase:.*/phase: done/' "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
commit 'chore: forge'
expect_fail 'mirror'
git reset -q --hard HEAD~1

# A rewritten (still valid) phase ledger is not append-only against the base.
cp docs/phases/c1.jsonl "$TEST_ROOT/keep.jsonl"
rm docs/phases/c1.jsonl
AGENTS_FW_RUNS_DIR=docs/phases AGENTS_FW_LEDGER_COMMIT=1 bash "$ledger" append c1 '{"agents_fw":"phase","from":"draft","to":"executing"}'
commit 'chore: rewrite ledger'
expect_fail 'append-only'
git reset -q --hard HEAD~1

# A broken chain fails.
sed '1s/"to":"framed"/"to":"done"/' docs/phases/c1.jsonl >"$TEST_ROOT/x" && mv "$TEST_ROOT/x" docs/phases/c1.jsonl
commit 'chore: tamper ledger'
expect_fail 'BROKEN'
git reset -q --hard HEAD~1

# An out-of-frame file fails the block check.
printf 'x\n' >src/evil.sh
commit 'feat: evil'
expect_fail 'src/evil.sh'
git reset -q --hard HEAD~1

# A changed locked test fails.
printf '# edit\n' >>tests/c1_test.sh
commit 'test: edit locked'
expect_fail 'tests/c1_test.sh'
git reset -q --hard HEAD~1

bash "$gate" "$frame" --base "$base" >/dev/null 2>&1 || fail "gate should pass again"
