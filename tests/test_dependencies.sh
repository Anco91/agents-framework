#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
cd "$TEST_ROOT"
mkdir -p parked
S="$ROOT/framework/scripts/dependencies.sh"
cat >master <<'EOT'
| # | Sub-spec | Outcome | Status | Last | Depends on |
|---|---|---|---|---|---|
| 01 | specs/01-a.md | a | draft | — | — |
| 02 | specs/02-b.md | b | draft | — | 01 |
| 03 | specs/03-c.md | c | draft | — | — |
EOT
[ "$(bash "$S" ready master)" = "$(printf 'specs/01-a.md\nspecs/03-c.md')" ]
sed 's/a | draft/a | done/' master >t && mv t master
[ "$(bash "$S" ready master)" = "$(printf 'specs/02-b.md\nspecs/03-c.md')" ]
sed 's/— | 01/— | 99/' master >t && mv t master
if bash "$S" ready master; then exit 1; fi
sed 's/— | 99/— | 01/;s/a | done | — | —/a | draft | — | 02/' master >t && mv t master
if bash "$S" ready master; then exit 1; fi
