#!/usr/bin/env bash
# run.sh <arm> <n>: prepare, run one headless session, evaluate. Never pushes anywhere.
set -u
arm=$1; n=$2
P=${PILOT_DIR:-$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)}
run=$P/runs/$arm-$n; proj=$run/proj
bash "$P/prep.sh" "$arm" "$n" >"$run.prep.log" 2>&1 || { echo "PREP_FAIL $arm-$n"; cat "$run.prep.log"; exit 1; }
cd "$proj"; base=$(git rev-parse HEAD); echo "$base" >"$run/base"
export XDG_DATA_HOME=$run/xdg-data XDG_CONFIG_HOME=$run/xdg-config
export PATH="${RTK_DIR:-/nonexistent}:$PATH"
PROMPT='You are the Executor for the sub-spec in openspec/changes/next-income-month/frame.md. Follow this project'"'"'s AGENTS.md workflow. Implement exactly what the Frame lists, make the locked test pass (cd apps/web && npx jest __tests__/next-income-month.test.ts), then commit your work with a conventional commit and stop.'
TOOLS='Bash'
start=$(date +%s)
if [ "${PILOT_HOST:-claude}" = opencode ]; then
  # OpenCode: no hooks, tokens stay `unknown` (usage.sh reads Claude transcripts). UNVERIFIED: needs a key.
  cat >"$proj/opencode.json" <<'JSON'
{"permission":{"bash":{"*":"allow","rm *":"deny","sudo *":"deny","curl *":"deny","wget *":"deny","git push*":"deny","git remote*":"deny"}}}
JSON
  perl -e 'alarm 1200; exec @ARGV' opencode run -m "${PILOT_MODEL:?set PILOT_MODEL}" --auto --format json "$PROMPT" >"$run/out.json" 2>"$run/err.log"
else
printf '%s' "$PROMPT" | perl -e 'alarm 1200; exec @ARGV' ${PILOT_CLI:-claude} -p --model "${PILOT_MODEL:?set PILOT_MODEL}" --permission-mode acceptEdits --max-turns 40 --allowedTools Bash --disallowedTools 'Bash(rm:*)' 'Bash(sudo:*)' 'Bash(curl:*)' 'Bash(wget:*)' 'Bash(git push:*)' 'Bash(git remote:*)' --output-format json >"$run/out.json" 2>"$run/err.log"
fi
echo "exit=$? secs=$(( $(date +%s) - start ))" >"$run/session.txt"
bash "$P/eval.sh" "$arm" "$n"
