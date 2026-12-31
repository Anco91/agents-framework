#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
pilot=$ROOT/docs/design/pilot-django
dest=$TEST_ROOT/fixture
bash "$pilot/prepare.sh" "$dest"
assert_file "$dest/specs/PROJECT_DESIGN.md"
assert_file "$dest/specs/SPEC_MASTER.md"
assert_file "$dest/backend/config/settings.py"
assert_file "$dest/.agents-fw/scripts/factory-supervisor.sh"
assert_no_file "$dest/specs/DESIGN_APPROVAL"
assert_no_file "$dest/evaluation"
assert_eq '' "$(git -C "$dest" remote)"
assert_eq '' "$(git -C "$dest" status --porcelain)"
assert_eq 1 "$(git -C "$dest" rev-list --count HEAD)"
assert_eq specs/01-accounts.md "$(cd "$dest" && bash .agents-fw/scripts/dependencies.sh ready specs/SPEC_MASTER.md)"
if (cd "$dest" && bash .agents-fw/scripts/design-gate.sh check); then fail 'unapproved fixture passed'; fi
if bash "$pilot/prepare.sh" "$dest"; then fail 'existing destination was overwritten'; fi
approved=$TEST_ROOT/approved
bash "$pilot/prepare.sh" "$approved" --approve
assert_file "$approved/specs/DESIGN_APPROVAL"
(cd "$approved" && bash .agents-fw/scripts/design-gate.sh check)
assert_eq '' "$(git -C "$approved" status --porcelain)"
assert_eq 6 "$(grep -c '^| 0[1-6] |' "$approved/specs/SPEC_MASTER.md")"
assert_eq 6 "$(grep -c '^- \[x\] ' "$approved/specs/BACKLOG.md")"
