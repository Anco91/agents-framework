#!/usr/bin/env bash
# Run only from a disposable, completed fixture with its trusted environment configured.
set -eu
here=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
[ -f specs/PROJECT_DESIGN.md ] && [ -f pytest.ini ] || { echo 'run from fixture root' >&2; exit 2; }
[ "${AGENTS_FW_ORCHESTRATED:-}" != 1 ] || { echo 'external evaluator cannot run within agent session' >&2; exit 2; }
bash .agents-fw/scripts/design-gate.sh check
# Explicit config and Python path: the acceptance file lives outside the fixture.
PYTHONPATH="$PWD/backend" python -m pytest -c pytest.ini "$here/test_acceptance.py"
git ls-files --error-unmatch frontend/openapi.yaml frontend/orval.config.ts frontend/tsconfig.app.json frontend/pnpm-lock.yaml >/dev/null
[ -n "$(git ls-files frontend/src/api/generated/)" ]
pnpm --dir frontend install --frozen-lockfile
python backend/manage.py spectacular --file frontend/openapi.yaml --validate
pnpm --dir frontend exec orval --config orval.config.ts
git diff --exit-code -- frontend
[ -z "$(git status --porcelain --untracked-files=all -- frontend)" ]
pnpm --dir frontend exec tsc --noEmit -p tsconfig.app.json
pnpm --dir frontend exec vite build
