#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
cd "$TEST_ROOT"
mkdir repo work
git_init repo
cd repo
mkdir specs
cat >specs/SPEC_MASTER.md <<'MASTER'
| # | Sub-spec | Outcome | Status | Last | Depends on |
|---|---|---|---|---|---|
| 01 | specs/a.md | a | draft | — | — |
| 02 | specs/b.md | b | draft | — | 01 |
| 03 | specs/c.md | c | draft | — | — |
| 04 | specs/d.md | d | draft | — | — |
| 05 | specs/e.md | e | draft | — | — |
| 06 | specs/f.md | f | draft | — | — |
MASTER
git add .
git commit -qm seed
base=$(git rev-parse HEAD)
work="$TEST_ROOT/work"
mkdir -p "$work/clones" "$work/state" "$work/parked"
phase="$ROOT/framework/scripts/phase.sh"
prep() {
  id=$1; write=$2; read_path=$3; res=$4
  git clone -q --no-hardlinks . "$work/clones/$id"
  (
    cd "$work/clones/$id"
    git config user.name test
    git config user.email test@example.com
    cat >"specs/$id.md" <<FRAME
---
id: $id
phase: draft
locked_tests: []
---
## Parallel resources
- write $res
## Frame
### Create
- \`$write\`
### Read (allow-list)
- \`$read_path\`
### Forbidden
- other files
FRAME
    bash "$phase" advance "specs/$id.md" framed >/dev/null
    bash "$phase" advance "specs/$id.md" tests-locked >/dev/null
    git add .
    git commit -qm frame
  )
  printf '%s\n' "$base" >"$work/state/$id.base"
}
prep a src/shared/ ARCHITECTURE.md catalog
prep b src/b ARCHITECTURE.md other
prep c src/c src/shared/file checkout
prep d src/d ARCHITECTURE.md independent
prep e src/e ARCHITECTURE.md catalog
prep f src/f ARCHITECTURE.md '<declare>'
# BSD awk rejects literal newlines in -v assignments. Simulate that constraint
# on every OS so the multi-claim case is also a regression test on Linux.
export REAL_AWK
REAL_AWK=$(command -v awk)
mkdir "$TEST_ROOT/bin"
cat >"$TEST_ROOT/bin/awk" <<'AWK'
#!/usr/bin/env bash
assignment=0
for arg in "$@"; do
  if [ "$assignment" -eq 1 ]; then
    case "$arg" in *$'\n'*) echo 'newline in awk assignment' >&2; exit 2 ;; esac
  fi
  assignment=0
  [ "$arg" != -v ] || assignment=1
done
exec "$REAL_AWK" "$@"
AWK
chmod +x "$TEST_ROOT/bin/awk"
export PATH="$TEST_ROOT/bin:$PATH"
S="$ROOT/framework/scripts/parallel-plan.sh"
assert_eq "$(printf 'specs/a.md\nspecs/d.md')" "$(bash "$S" specs/SPEC_MASTER.md "$work" 4)"
assert_eq specs/a.md "$(bash "$S" specs/SPEC_MASTER.md "$work" 1)"
touch "$work/parked/a"
assert_eq "$(printf 'specs/c.md\nspecs/d.md\nspecs/e.md')" "$(bash "$S" specs/SPEC_MASTER.md "$work" 4)"
git commit --allow-empty -qm moved
assert_eq '' "$(bash "$S" specs/SPEC_MASTER.md "$work" 4)"
