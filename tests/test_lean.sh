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
expect_status() {
  want=$1
  shift
  got=0
  "$@" >"$TEST_ROOT/out" 2>&1 || got=$?
  [ "$got" = "$want" ] || fail "expected exit $want from '$*', got $got: $(cat "$TEST_ROOT/out")"
}
{
  printf -- '---\nid: c1\nstatus: draft\nphase: draft\ntier: small\nlocked_at:\nlocked_tests:\n  - tests/c1_test.sh\n---\n\n'
  printf '# Frame\n\n## Frame\n\n### Create\n\n| Path | Role | Exports |\n|---|---|---|\n| `src/a.sh` | new | `a` |\n\n### Forbidden\n\n- Any file not listed above.\n'
} >"$frame"
printf '[ -f src/a.sh ]\n' >tests/c1_test.sh
git add -A && git commit -qm 'chore: seed' -m 'Spec: x'
bash "$phase" advance "$frame" framed >/dev/null
sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
git add -A && git commit -qm 'test: lock' -m 'Spec: x'
bash "$phase" run-tests "$frame" -- bash tests/c1_test.sh >/dev/null 2>&1 || true
bash "$phase" advance "$frame" tests-locked >/dev/null
git add -A && git commit -qm 'chore: locked' -m 'Spec: x'
bash "$phase" advance "$frame" executing >/dev/null
git add -A && git commit -qm 'chore: executing' -m 'Spec: x'

# commit: stages everything and appends the Spec trailer.
printf 'echo a\n' >src/a.sh
bash "$phase" commit "$frame" 'feat: add a' >/dev/null
assert_contains "$(git log -1 --format=%B)" "Spec: $frame"
assert_contains "$(git log -1 --format=%s)" 'feat: add a'
assert_eq '' "$(git status --porcelain | grep -v '^.. \.agents-fw/' || true)" "tree clean after commit"

# finish: dirty tree refused; red keeps executing; green reaches review in one call.
printf 'x\n' >>src/a.sh
expect_status 1 bash "$phase" finish "$frame" -- bash tests/c1_test.sh
git checkout -q -- src/a.sh
expect_status 1 bash "$phase" finish "$frame" -- bash -c 'exit 1'
assert_eq executing "$(bash "$phase" status "$frame")" "red keeps executing"
git add -A && git commit -qm 'chore: ledger' -m 'Spec: x' || true
bash "$phase" finish "$frame" -- bash tests/c1_test.sh >/dev/null
assert_eq review "$(bash "$phase" status "$frame")" "green reaches review"

# block: records the reason and moves to blocked.
bash "$phase" block "$frame" 'locked test contradicts obligation 1' >/dev/null
assert_eq blocked "$(bash "$phase" status "$frame")" "blocked"
assert_file_contains docs/phases/c1.jsonl 'locked test contradicts obligation 1'

# init.sh update: symlinks under .agents-fw/backup are tolerated, elsewhere refused.
app="$TEST_ROOT/app"
mkdir -p "$app"
git_init "$app"
bash "$ROOT/init.sh" install "$app" --host claude >/dev/null
mkdir -p "$app/.agents-fw/backup/old"
ln -s /etc "$app/.agents-fw/backup/old/link"
expect_status 0 bash "$ROOT/init.sh" update "$app"
ln -s /etc "$app/.agents-fw/rules/evil"
expect_status 1 bash "$ROOT/init.sh" update "$app"
assert_file_contains "$TEST_ROOT/out" 'symlink'
