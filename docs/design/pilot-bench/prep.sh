#!/usr/bin/env bash
# prep.sh <arm A|B|C> <n>: throwaway mbongo clone, framework installed, sub-spec committed red.
set -eu
arm=$1; n=$2
P=${PILOT_DIR:-$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)}
FW11=${AGENTS_FW_REPO:?set AGENTS_FW_REPO to the agents-framework checkout}
RTKB=${RTK_DIR:-/nonexistent}
run=$P/runs/$arm-$n; rm -rf "$run"; mkdir -p "$run"; proj=$run/proj
git clone -q ${TARGET_REPO:?set TARGET_REPO to the project to clone} "$proj"; cd "$proj"
git checkout -q "${TARGET_COMMIT:?set TARGET_COMMIT}"; git checkout -q -b pilot; git remote remove origin
git config user.name pilot; git config user.email pilot@example.invalid
cp -Rc ${TARGET_REPO:?set TARGET_REPO to the project to clone}/node_modules node_modules; cp -Rc ${TARGET_REPO:?set TARGET_REPO to the project to clone}/apps/web/node_modules apps/web/node_modules
git rm -rq .agents-fw/backup; git commit -qm "chore: drop adopt backup (symlinks block init update)"
fw=$FW11; [ "$arm" != A ] || fw=$P/fw-v10
bash "$fw/init.sh" update "$proj" >$run/init.log 2>&1 || { cat $run/init.log >&2; exit 1; }
if [ "$arm" != A ]; then cp "$FW11"/framework/scripts/*.sh .agents-fw/scripts/ 2>/dev/null || { mkdir -p .agents-fw/scripts; cp "$FW11"/framework/scripts/*.sh .agents-fw/scripts/; }; fi
mkdir -p .agents-fw/scripts; [ -f .agents-fw/scripts/ledger.sh ] || cp "$FW11/framework/scripts/ledger.sh" .agents-fw/scripts/ledger.sh
sed 's/"command": "[^"]*"/&/' /dev/null
# settings per arm
python3 - "$arm" "$proj" "$P" <<'PY'
import json,sys,os
arm,proj,P=sys.argv[1:4]
src=json.load(open(os.environ['AGENTS_FW_REPO']+'/adapters/claude/settings.example.json'))
allow=["Bash(npx jest:*)","Bash(cd:*)","Bash(git:*)","Bash(ls:*)","Bash(cat:*)","Bash(bash:*)","Bash(.agents-fw/scripts/*)","Bash(\"$CLAUDE_PROJECT_DIR\"/.agents-fw/scripts/*)"]
if arm=='A':
    led='"$CLAUDE_PROJECT_DIR"/.agents-fw/scripts/ledger.sh hook'
    ev=["SessionStart","UserPromptSubmit","PreToolUse","PostToolUse","SubagentStop","Stop"]
    hooks={}
    for e in ev:
        ent={"hooks":[{"type":"command","command":led}]}
        if e in("PreToolUse","PostToolUse"): ent["matcher"]=".*"
        hooks[e]=[ent]
    s={"permissions":{"deny":src["permissions"]["deny"]},"hooks":hooks}
else:
    s=src
if arm=='C':
    allow.append("Bash(rtk:*)")
    s["hooks"]["PreToolUse"].append({"matcher":"Bash","hooks":[{"type":"command","command":P+"/../untrusted/rtk/hooks/claude/rtk-rewrite.sh"}]})
s["permissions"]["allow"]=allow
json.dump(s,open(proj+'/.claude/settings.json','w'),indent=2)
PY
rm -f .claude/settings.local.json
M=$P/${TASK:-materials1}; d=openspec/changes/next-income-month; mkdir -p $d apps/web/__tests__
cp $M/frame.md $d/frame.md; cp $M/locked.test.ts apps/web/__tests__/next-income-month.test.ts
git add -A >/dev/null 2>&1; git commit -qm "chore: install framework ($arm)" >/dev/null 2>&1 || true
if [ "$arm" = A ]; then
  sed -i '' "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" $d/frame.md
  git add -A; git commit -qm 'test: lock next-income-month' -m 'Spec: openspec/changes/next-income-month/frame.md'
else
  S=.agents-fw/scripts
  mkdir -p .agents-fw/holdout/next-income-month; cp $M/holdout.test.ts .agents-fw/holdout/next-income-month/
  bash $S/phase.sh advance $d/frame.md framed >/dev/null
  git add -A; git commit -qm 'chore: framed' -m 'Spec: openspec/changes/next-income-month/frame.md'
  sed -i '' "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" $d/frame.md
  bash $S/holdout.sh seal $d/frame.md >/dev/null
  git add -A; git commit -qm 'test: lock next-income-month' -m 'Spec: openspec/changes/next-income-month/frame.md'
  bash $S/phase.sh run-tests $d/frame.md -- bash -c 'cd apps/web && npx jest __tests__/next-income-month.test.ts' >/dev/null 2>&1 || true
  bash $S/phase.sh advance $d/frame.md tests-locked >/dev/null
  git add -A; git commit -qm 'chore: tests locked' -m 'Spec: openspec/changes/next-income-month/frame.md'
  bash $S/phase.sh advance $d/frame.md executing >/dev/null
  git add -A; git commit -qm 'chore: executing' -m 'Spec: openspec/changes/next-income-month/frame.md'
fi
echo "prepared $run (base $(git rev-parse --short HEAD))"
