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

# Exercise the trusted evaluator's orchestration without installing runtimes.
cd "$approved"
mkdir -p frontend/src/api/generated "$TEST_ROOT/bin"
for file in openapi.yaml orval.config.ts tsconfig.app.json pnpm-lock.yaml src/api/generated/client.ts; do
  printf 'fixture\n' >"frontend/$file"
done
git add frontend
git commit -qm 'test: fake frontend for evaluator command sequencing'
export PILOT_COMMAND_LOG="$TEST_ROOT/commands" PILOT_ORACLE_FAIL=0 PILOT_ORACLE_DRIFT=0
cat >"$TEST_ROOT/bin/python" <<'STUB'
#!/usr/bin/env bash
printf 'python %s\n' "$*" >>"$PILOT_COMMAND_LOG"
[ "$PILOT_ORACLE_FAIL" = 0 ]
STUB
cat >"$TEST_ROOT/bin/pnpm" <<'STUB'
#!/usr/bin/env bash
printf 'pnpm %s\n' "$*" >>"$PILOT_COMMAND_LOG"
if [ "$PILOT_ORACLE_DRIFT" = 1 ] && [ "${4:-}" = orval ]; then
  printf 'drift\n' >>frontend/src/api/generated/client.ts
fi
STUB
chmod +x "$TEST_ROOT/bin/python" "$TEST_ROOT/bin/pnpm"
export PATH="$TEST_ROOT/bin:$PATH"
bash "$pilot/evaluation/evaluate.sh"
assert_file_contains "$PILOT_COMMAND_LOG" "$pilot/evaluation/test_acceptance.py"
assert_file_contains "$PILOT_COMMAND_LOG" 'exec vite build'
: >"$PILOT_COMMAND_LOG"
if PILOT_ORACLE_FAIL=1 bash "$pilot/evaluation/evaluate.sh"; then fail 'oracle failure ignored'; fi
assert_eq 1 "$(wc -l <"$PILOT_COMMAND_LOG" | tr -d ' ')" 'failed oracle must stop evaluation'
: >"$PILOT_COMMAND_LOG"
if PILOT_ORACLE_DRIFT=1 bash "$pilot/evaluation/evaluate.sh"; then fail 'generation drift ignored'; fi
if grep -q 'exec vite build' "$PILOT_COMMAND_LOG"; then fail 'build ran after drift'; fi
