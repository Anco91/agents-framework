#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
cd "$TEST_ROOT"
mkdir -p specs
S="$ROOT/framework/scripts/design-gate.sh"
if bash "$S" check; then exit 1; fi
cp "$ROOT/framework/templates/PROJECT_DESIGN.md" specs/PROJECT_DESIGN.md
printf '%s\n' '- [ ] first feature' >specs/BACKLOG.md
if bash "$S" approve --confirm; then exit 1; fi
sed 's/TODO: /Defined: /g' specs/PROJECT_DESIGN.md >t && mv t specs/PROJECT_DESIGN.md
printf '%s\n' '- [ ] first feature' >specs/BACKLOG.md
bash "$S" approve --confirm
bash "$S" check
sed 's/\[ \]/[x]/' specs/BACKLOG.md >t && mv t specs/BACKLOG.md
bash "$S" check
echo '- [ ] new scope' >>specs/BACKLOG.md
if bash "$S" check; then exit 1; fi
bash "$S" approve --confirm
bash "$S" check
echo change >>specs/PROJECT_DESIGN.md
if bash "$S" check; then exit 1; fi
AGENTS_FW_ORCHESTRATED=1 bash "$S" approve --confirm && exit 1
exit 0
