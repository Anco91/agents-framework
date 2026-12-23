#!/usr/bin/env bash
# Plain sub-specs (specs/<id>.md, no OpenSpec): isolated review, holdouts and allow-list (26).
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

S="$ROOT/framework/scripts"
proj="$TEST_ROOT/proj"
frame=specs/02-b.md
mkdir -p "$proj/specs" "$proj/src" "$proj/tests" "$proj/.agents-fw/holdout/02-b"
git_init "$proj"
cd "$proj"

commit() { git add -A && git commit -qm "$1" -m "Spec: $frame"; }
expect_status() { # expect_status <code> <cmd...>
  want=$1
  shift
  got=0
  "$@" >"$TEST_ROOT/out" 2>&1 || got=$?
  [ "$got" = "$want" ] || fail "expected exit $want from '$*', got $got: $(cat "$TEST_ROOT/out")"
}
from_template() { # from_template <id>: the delivered template, filled as write-sub-spec.md says
  sed -e "s/NN-slug/$1/" -e "s/^locked_tests: \[\]/locked_tests:\\
  - tests\/$1.sh/" -e "s/path\/to\/file\.ts/src\/$1.sh/" -e '/path\/to\/existing\.ts/d' \
    -e '/^1\. <observable obligation/s/.*/1. the file exists/' \
    "$ROOT/framework/templates/SUB_SPEC.md" >"specs/$1.md"
  printf '[ -f src/%s.sh ]\n' "$1" >"tests/$1.sh"
}

# The template carries what the scripts read.
for needle in 'phase: draft' 'holdout_sha:' '## Obligations'; do
  assert_file_contains "$ROOT/framework/templates/SUB_SPEC.md" "$needle"
done

from_template 01-a
from_template 02-b
printf '# Master\n' >specs/SPEC_MASTER.md
printf '[ -f src/02-b.sh ]\n' >.agents-fw/holdout/02-b/h.sh
commit 'test: seed'
bash "$S/phase.sh" advance "$frame" framed >/dev/null
sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
bash "$S/holdout.sh" seal "$frame" >/dev/null
expect_status 1 bash "$S/phase.sh" run-tests "$frame" -- sh tests/02-b.sh
bash "$S/phase.sh" advance "$frame" tests-locked >/dev/null
commit 'test: lock'
bash "$S/phase.sh" advance "$frame" executing >/dev/null

# Another sub-spec is outside the Frame; the master index is not (SES-5).
printf 'echo b\n' >src/02-b.sh
printf '| 02 | review |\n' >>specs/SPEC_MASTER.md
bash "$S/phase.sh" check-diff "$frame" >/dev/null
printf 'tampered\n' >>specs/01-a.md
expect_status 1 bash "$S/phase.sh" check-diff "$frame"
assert_file_contains "$TEST_ROOT/out" 'outside the Frame: specs/01-a.md'
git checkout -q -- specs/01-a.md
bash "$S/phase.sh" commit "$frame" 'feat: b' >/dev/null
bash "$S/phase.sh" finish "$frame" -- sh tests/02-b.sh >/dev/null

# A shared review.md approves nothing; the sub-spec's own does.
printf '# Review\n\nO1: pass\nVerdict: approve\n' >specs/review.md
expect_status 1 bash "$S/phase.sh" advance "$frame" 'done'
rm specs/review.md
mkdir -p specs/02-b
printf '# Review\n\nO1: pass\nVerdict: approve\n' >specs/02-b/review.md
assert_eq specs/02-b/holdout "$(bash "$S/holdout.sh" publish "$frame")" 'holdouts published per sub-spec'
assert_file specs/02-b/holdout/h.sh
assert_no_file specs/holdout
commit 'docs: review'
# shellcheck disable=SC2016 # HOLDOUT_DIR is expanded by the inner shell
bash "$S/holdout.sh" run "$frame" -- sh -c 'sh "$HOLDOUT_DIR/h.sh"'
bash "$S/phase.sh" advance "$frame" 'done' >/dev/null
assert_eq 'done' "$(bash "$S/phase.sh" status "$frame")" 'template sub-spec reaches done'
commit 'chore: done'
bash "$S/gate.sh" "$frame" --base "$(git rev-list --max-parents=0 HEAD)" >/dev/null || fail 'gate.sh rejects a clean plain sub-spec'

# Procedures follow AUTO-1.
for doc in write-sub-spec write-master-spec; do
  if grep -q 'ask the human to validate' "$ROOT/framework/procedures/$doc.md"; then
    fail "$doc.md still asks the human to validate"
  fi
done
