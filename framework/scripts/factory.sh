#!/usr/bin/env bash
# Software factory (AUTO-8): plays the PM from outside the sessions. Turns specs/BACKLOG.md and open
# master rows into merged slices: one fresh session per role in a throw-away clone, every check run
# here, then a pull request merged on GitHub once its CI is green (publish-github.sh).
# usage: factory.sh run [--max <sessions>] [--jobs <1..8>] | status | retry <id>
# Agent commands read the prompt on stdin, in the clone: AGENTS_FW_AGENT_CMD, or per role
#   AGENTS_FW_{PLANNER,ADVISOR,EXECUTOR,REVIEWER,ESCALATION}_CMD (escalation: last Executor attempt).
# AGENTS_FW_<ROLE>_MODEL is optional metadata; AGENTS_FW_ROLE/SLICE_ID/MODEL are passed to commands.
# AGENTS_FW_CHECK_CMD optionally runs native architecture/lint/build/security checks in fresh clone.
# AGENTS_FW_TEST_CMD (required) runs all tests; AGENTS_FW_SETUP_CMD installs dependencies;
# AGENTS_FW_HOLDOUT_CMD runs the tests in $HOLDOUT_DIR; AGENTS_FW_PROTECTED adds protected paths.
# AGENTS_FW_PUBLISH=local merges into the local trunk instead; AGENTS_FW_REMOTE (origin).
# exit: 0 finished or stopped, 2 configuration, 3 parked rows, 4 --max, 5 host failure, 6 CI suspended, 7 provider paused
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
attempts=${AGENTS_FW_MAX_ATTEMPTS:-3}
retry_wait=${AGENTS_FW_RETRY_WAIT:-900}
host_retries=${AGENTS_FW_HOST_RETRIES:-24}
ci_retries=${AGENTS_FW_CI_RETRIES:-2}
ci_retry_wait=${AGENTS_FW_CI_RETRY_WAIT:-60}
max=40
jobs=1
parallel_worker=0
publish=${AGENTS_FW_PUBLISH:-github}
require_plan=${AGENTS_FW_REQUIRE_EXECUTION_PLAN:-0}
remote=${AGENTS_FW_REMOTE:-origin}
gh_token=${GH_TOKEN:-${GITHUB_TOKEN:-}}
unset GH_TOKEN GITHUB_TOKEN # never for an agent or a test command

die() { # die <code> <message>
  printf 'factory: %s\n' "$2" >&2
  exit "$1"
}
say() { printf 'factory: %s\n' "$*"; }
usage() { die 2 'usage: factory.sh run [--max <sessions>] [--jobs <1..8>] | status | retry <id>'; }

root=$(git rev-parse --show-toplevel 2>/dev/null) || die 2 'not a git repository'
cd "$root"
work=${AGENTS_FW_WORK_DIR:-$(dirname "$root")/$(basename "$root")-factory}
case "$work" in /?*) ;; *) die 2 'AGENTS_FW_WORK_DIR must be an absolute path' ;; esac
case "$work/" in "$root"/*) die 2 'AGENTS_FW_WORK_DIR must be outside the repository' ;; esac
state=$work/state
parked=$work/parked
journal=$work/journal.tsv
refusal_journal=$state/.refusals.tsv

# --- small helpers -------------------------------------------------------------------------------
rows() { # rows <master>: "<path> <status>" per numbered row
  [ -f "$1" ] || return 0
  awk -F'|' '$2 ~ /^[ \t]*[0-9]+[ \t]*$/ { p = $3; s = $5; gsub(/[` \t]/, "", p); gsub(/[ \t]/, "", s); print p, s }' "$1"
}
row_id() { case "$1" in */frame.md) basename "$(dirname "$1")" ;; *) basename "$1" .md ;; esac; }
valid_id() { case "$1" in '' | *[!A-Za-z0-9_-]*) return 1 ;; esac; }
outcome() { awk -F'|' -v p="$1" '{ q = $3; gsub(/[` \t]/, "", q) } q == p { t = $4; gsub(/^[ \t]+|[ \t]+$/, "", t); print t; exit }' specs/SPEC_MASTER.md; }
todo() { grep -c '^- \[ \] ' "$1/specs/BACKLOG.md" 2>/dev/null || true; }
uncertain_session() {
  local marker
  for marker in "$state"/*.session-active; do
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 0
  done
  return 1
}
count() { cat "$state/$1" 2>/dev/null || printf 0; }
phase() { bash "$script_dir/phase.sh" "$@"; }
frame_status() { if [ -f "$1" ]; then phase status "$1"; else echo draft; fi; }
stopped() { [ ! -e "$root/.agents-fw/STOP" ] || { say 'stopped by .agents-fw/STOP'; exit 0; }; }
dirty() { git status --porcelain | awk '{ print substr($0, 4) }' | grep -vE '^(\.agents-fw/(\.state|runs|holdout)/|docs/phases/)' || true; }
forget() { rm -f "${state:?}/${id:?}.$1"; } # forget <marker> of the current slice
discard() { # discard <commit>: the clone goes back to it
  git reset -q --hard "$1"
  git clean -qfd
}

save() { # save <message> <path...>: commit only the factory's own paths
  message=$1
  shift
  for path in "$@"; do [ ! -e "$path" ] || git add -- "$path"; done
  git diff --cached --quiet || git commit -q -m "$message" -m "Spec: $frame"
}

# Diagnostic only. The external workdir must be excluded from agent/test sandboxes.
refusal_event() { # <stage> <attempt> <reason> <action> [agent hint]
  local event_id=$id hint=${5:-none}
  if [ "${#event_id}" -gt 80 ] || ! valid_id "$event_id"; then event_id=unknown; fi
  case "$1" in advisor|executor|reviewer|planner|integration) ;; *) die 5 'invalid refusal stage' ;; esac
  case "$2" in ''|*[!0-9]*) die 5 'invalid refusal attempt' ;; esac
  [ "${#2}" -le 6 ] || die 5 'invalid refusal attempt length'
  case "$3" in
    policy_blocker|invalid_policy_marker|advisor_check_failed|ledger_rewrite|delivery_index|phase_not_finished|protected_or_locked|design_conflict|frame_scope|gate_failed|executor_blocked|dirty_tree|fresh_tests_failed|holdout_failed|ci_failed|review_refused|review_scope|review_missing_verdict|review_gate_failed|planner_check_failed|publish_blocked|trunk_changed|merge_conflict|combined_checks_failed|combined_review_failed|parallel_worker_failure|unknown) ;;
    *) die 5 'invalid refusal reason' ;;
  esac
  case "$4" in retry|route|park) ;; *) die 5 'invalid refusal action' ;; esac
  case "$hint" in none|unclassified|auth_boundary|data_change|locked_test|frame_scope|protected_path|design_conflict|must_rule|release|environment|other) ;; *) hint=unclassified ;; esac
  if [ -L "$state" ] || [ -L "$refusal_journal" ] ||
    { [ -e "$refusal_journal" ] && [ ! -f "$refusal_journal" ]; }; then
    die 5 'invalid refusal journal'
  fi
  # One short append per decision; parallel workers never truncate the file.
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$event_id" "$1" "$2" "$3" "$4" "$hint" >>"$refusal_journal" ||
    die 5 'cannot append refusal journal'
}

gate_hint() { # agent-declared, never an authorization or proven root cause
  case "$1" in
    GATE_REASON=AUTH_BOUNDARY) echo auth_boundary ;;
    GATE_REASON=DATA_CHANGE) echo data_change ;;
    GATE_REASON=LOCKED_TEST) echo locked_test ;;
    GATE_REASON=FRAME_SCOPE) echo frame_scope ;;
    GATE_REASON=PROTECTED_PATH) echo protected_path ;;
    GATE_REASON=DESIGN_CONFLICT) echo design_conflict ;;
    GATE_REASON=MUST_RULE) echo must_rule ;;
    GATE_REASON=RELEASE) echo release ;;
    GATE_REASON=ENVIRONMENT) echo environment ;;
    GATE_REASON=OTHER) echo other ;;
    *) echo unclassified ;;
  esac
}

check_reason() { # internal check exit codes; all nonzero still refuse
  case "$1" in
    10) echo protected_or_locked ;;
    11) echo design_conflict ;;
    12) echo frame_scope ;;
    13) echo gate_failed ;;
    14) echo dirty_tree ;;
    15) echo fresh_tests_failed ;;
    16) echo holdout_failed ;;
    *) echo unknown ;;
  esac
}

park() { # park <id> <reason> [stage code]; counted refusals already emitted
  if [ "$#" -eq 4 ]; then refusal_event "$3" 0 "$4" park; fi
  mkdir -p "$parked"
  printf '%s\nClone: %s\nResume: factory.sh retry %s\n' "$2" "$work/clones/$1" "$1" >"$parked/$1"
  say "$1 parked: $(printf '%s' "$2" | head -n 1)"
}

# --- sessions ------------------------------------------------------------------------------------
open_clone() { # open_clone <id>: a clone without remote; its git config is kept aside
  clone=$work/clones/$1
  if [ ! -f "$state/$1.base" ]; then
    rm -rf "${work:?}/clones/${1:?}"
    git clone -q --no-hardlinks "$root" "$clone"
    git -C "$clone" remote remove origin
    git -C "$clone" switch -q -C "factory/$1"
    git -C "$clone" config user.name "$(git config user.name || echo factory)"
    git -C "$clone" config user.email "$(git config user.email || echo factory@localhost)"
    git -C "$clone" config diff.ignoreSubmodules all
    cp "$clone/.git/config" "$state/$1.gitconfig"
    (cd "$clone" && sh -c "${AGENTS_FW_SETUP_CMD:-:}") >"$work/logs/setup-$1.log" 2>&1 ||
      die 2 "AGENTS_FW_SETUP_CMD failed, see $work/logs/setup-$1.log"
    git -C "$clone" rev-parse HEAD >"$state/$1.base"
  fi
  base=$(cat "$state/$1.base")
  sanitize "$1"
  cd "$clone"
}

sanitize() { # an agent can write .git: its hooks and config must not run on this side
  [ -d "$clone/.git" ] && [ ! -L "$clone/.git" ] || die 5 "$clone/.git was replaced"
  rm -rf "${clone:?}/.git/hooks" "${clone:?}/.git/config"
  cp "$state/$1.gitconfig" "$clone/.git/config"
}

close_clone() {
  cd "$root"
  rm -rf "${work:?}/clones/${1:?}" "${work:?}/holdout/${1:?}"
  rm -f "${state:?}/${1:?}".*
}

design_check() { bash "$script_dir/design-gate.sh" check; }
role_model() {
  case "$1" in
    planner) printf '%s' "${AGENTS_FW_PLANNER_MODEL:-${AGENTS_FW_ADVISOR_MODEL:-}}" ;;
    advisor) printf '%s' "${AGENTS_FW_ADVISOR_MODEL:-}" ;;
    executor) printf '%s' "${AGENTS_FW_EXECUTOR_MODEL:-}" ;;
    escalation) printf '%s' "${AGENTS_FW_ESCALATION_MODEL:-${AGENTS_FW_EXECUTOR_MODEL:-}}" ;;
    reviewer) printf '%s' "${AGENTS_FW_REVIEWER_MODEL:-}" ;;
  esac
}
budget_check() {
  bash "$script_dir/factory-budget.sh" check "$work/journal.tsv" \
    "${AGENTS_FW_MAX_TOTAL_SESSIONS:-0}" "${AGENTS_FW_MAX_AGENT_SECONDS:-0}" "${AGENTS_FW_MAX_COST_MICROS:-0}"
}
meter() { # optional trusted meter, never an agent-written verdict
  [ -n "${AGENTS_FW_METER_CMD:-}" ] || { printf unknown; return; }
  value=$(
    cd "$root"
    AGENTS_FW_METER_LOG="$1" AGENTS_FW_METER_ROLE="$2" AGENTS_FW_METER_MODEL="$3" \
      AGENTS_FW_METER_SLICE="$4" sh -c "$AGENTS_FW_METER_CMD" </dev/null
  ) || value=unknown
  case "$value" in ''|*[!0-9]*) printf unknown ;; *) printf '%s' "$value" ;; esac
}
sessions=0
succeeded=0
session() { # session <id> <role> <command> <prompt>: one fresh session, whatever its result
  refused=0
  while :; do
    stopped
    [ "$sessions" -lt "$max" ] || { say "--max $max sessions reached; run again to continue"; exit 4; }
    budget_code=0
    [ "$parallel_worker" -eq 1 ] || budget_check || budget_code=$?
    [ "$budget_code" -eq 0 ] || die "$budget_code" 'persistent agent budget prevents another session'
    sessions=$((sessions + 1))
    before=$(git rev-parse HEAD)
    log=$work/logs/$(date +%Y%m%d-%H%M%S)-$1-$2-$sessions.log
    printf '%s\n' "$4" >"$state/$1.prompt"
    say "$1: $2 session $sessions"
    start=$(date +%s)
    code=0
    model=$(role_model "$2")
    case "$model" in *$'\t'*|*$'\n'*|*$'\r'*) die 2 'invalid model identifier' ;; esac
    [ ! -e "$state/$1.session-active" ] || die 2 'unresolved agent session'
    printf '%s\t%s\t%s\n' "$before" "$2" "$log" >"$state/$1.session-active.tmp" ||
      die 2 'cannot record session intent'
    mv "$state/$1.session-active.tmp" "$state/$1.session-active" || die 2 'cannot persist session intent'
    (
      unset AGENTS_FW_METER_CMD
      AGENTS_FW_ORCHESTRATED=1 AGENTS_FW_TOOL_LIMIT=${AGENTS_FW_TOOL_LIMIT:-150} \
      AGENTS_FW_ROLE="$2" AGENTS_FW_SLICE_ID="$1" AGENTS_FW_MODEL="$model" \
      sh -c "$3"
    ) <"$state/$1.prompt" >"$log" 2>&1 || code=$?
    seconds=$(($(date +%s) - start))
    sanitize "$1"
    cost=$(meter "$log" "$2" "$model" "$1")
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" "$code" "$seconds" "$log" "$model" "$cost" >>"$journal" ||
      die 5 'session journal write failed; session state uncertain'
    rm -f "$state/$1.session-active" || die 5 'cannot clear session intent'
    if [ "$code" -eq 75 ]; then
      discard "$before"
      die 7 'provider paused; resume the same work directory when available'
    fi
    [ "$parallel_worker" -ne 1 ] || return 0
    # A quick failure without a commit is the host (limit, network, wrong command), not the agent.
    if [ "$code" -eq 0 ] || [ "$seconds" -ge 60 ] || [ "$(git rev-parse HEAD)" != "$before" ]; then
      succeeded=1
      return 0
    fi
    [ "$succeeded" -eq 1 ] || die 5 "the first session failed at once (exit $code), see $log"
    refused=$((refused + 1))
    [ "$refused" -le "$host_retries" ] || die 5 "the host still refuses sessions, see $log"
    say "host failure (exit $code); next try in ${retry_wait}s"
    sleep "$retry_wait"
  done
}

prompt() { # prompt <role> <instructions>
  cat <<EOT
You are the $1 of a software factory. A program plays the PM (AUTO-7). Follow AGENTS.md.
Sub-spec: $frame
$2
Commit your work with the trailer "Spec: $frame". Never push, merge, dispatch an agent or ask the human.
Integrated locked tests, approved project design/scope, .agents-fw/, .claude/ and CI files are immutable. If the work needs one of
them changed, or hits another GIT-7 policy boundary, write the reason in .agents-fw/.state/human-gate and stop.
The program rejects the blocked session and may retry inside the existing policy; never ask for human approval,
never treat a retry as permission, and never weaken a policy to finish a slice.
EOT
  [ ! -s "$state/$id.report" ] || printf '\nThe previous attempt was refused:\n%s\n' "$(tail -n 60 "$state/$id.report")"
  last=$(find docs/handoffs -type f -name "*$id*.md" 2>/dev/null | LC_ALL=C sort | tail -n 1)
  [ -z "$last" ] || printf '\nLast handoff of this slice: %s\n' "$last"
}

# --- checks (always this copy of the scripts, never the clone's) ----------------------------------
integrated_tests() { # every locked test already in the trunk
  (cd "$root" && git grep -l '^locked_tests:' HEAD -- '*.md' ':!.agents-fw' 2>/dev/null | sed 's/^HEAD://' |
    while IFS= read -r f; do [ ! -f "$f" ] || phase locked "$f"; done) | sort -u
}

untouchable() { # untouchable <from>: changed paths no agent may change
  git diff --no-renames --name-only "$1" HEAD >"$state/$id.changed"
  integrated_tests >"$state/$id.integrated"
  while IFS= read -r path; do
    if [ -e "$root/$path" ] && grep -qxF -- "$path" "$state/$id.integrated"; then
      printf 'integrated locked test changed: %s\n' "$path"
    fi
    for p in .agents-fw/ .claude/ .github/ AGENTS.md CLAUDE.md specs/PROJECT_DESIGN.md specs/DESIGN_APPROVAL specs/BACKLOG.md ${AGENTS_FW_PROTECTED:-}; do
      case "$path" in "$p" | "$p"*) printf 'protected path changed: %s\n' "$path" ;; esac
    done
  done <"$state/$id.changed"
}

only_in() { # only_in <from> <path or prefix/...>: changed paths outside the list
  from=$1
  shift
  git diff --no-renames --name-only "$from" HEAD | while IFS= read -r path; do
    inside=0
    for p in "$@"; do
      case "$p" in */) case "$path" in "$p"*) inside=1 ;; esac ;; *) [ "$path" != "$p" ] || inside=1 ;; esac
    done
    [ "$inside" -eq 1 ] || printf 'outside this role: %s\n' "$path"
  done
}

scope() { # what the Executor changed is inside the Frame, and nothing untouchable moved
  bad=$(untouchable "$base")
  [ -z "$bad" ] || { printf '%s\n' "$bad"; return 10; }
  design_check || return 11
  if [ -f "$root/specs/DESIGN_APPROVAL" ]; then
    cmp -s "$root/specs/DESIGN_APPROVAL" specs/DESIGN_APPROVAL || {
      echo 'approval changed on trunk; rebuild this slice'; return 11;
    }
  fi
  phase check-diff "$frame" 2>&1 || return 12
  bash "$script_dir/gate.sh" "$frame" --base "$base" 2>&1 || return 13
}

fresh_tests() { # all tests on a new clone of HEAD: nothing uncommitted or ignored can help
  rm -rf "${work:?}/verify"
  git clone -q --no-hardlinks "$clone" "$work/verify" 2>/dev/null || return 1
  code=0
  (cd "$work/verify" && sh -c "${AGENTS_FW_SETUP_CMD:-:}" && sh -c "${AGENTS_FW_CHECK_CMD:-:}" && sh -c "$AGENTS_FW_TEST_CMD") 2>&1 || code=$?
  rm -rf "${work:?}/verify"
  [ "$code" -eq 0 ] || printf 'the full test command failed (exit %s)\n' "$code"
  return "$code"
}

sealed() { awk '/^holdout_sha:/ { print $2; exit }' "$frame"; }
run_holdout() { # the output never reaches the Executor: it would reveal the held-out tests
  [ -n "${AGENTS_FW_HOLDOUT_CMD:-}" ] || { echo 'holdouts are sealed but AGENTS_FW_HOLDOUT_CMD is not set'; return 1; }
  AGENTS_FW_HOLDOUT_DIR=$work/holdout bash "$script_dir/holdout.sh" run "$frame" -- \
    sh -c "$AGENTS_FW_HOLDOUT_CMD" >"$work/logs/holdout-$id.log" 2>&1 ||
    { echo 'held-out tests failed: re-read the acceptance criteria and the obligations'; return 1; }
}

check_delivery() { # everything the trunk needs, before a review is paid for
  scope || return $?
  left=$(dirty)
  [ -z "$left" ] || { printf 'uncommitted files:\n%s\n' "$left"; return 14; }
  fresh_tests || return 15
  [ -z "$(sealed)" ] || run_holdout || return 16
}

gated() { # a reported policy blocker is a refusal, never an approval request
  local stage=$1 gate=.agents-fw/.state/human-gate reason hint
  [ -e "$gate" ] || [ -L "$gate" ] || return 1
  if [ -L .agents-fw ] || [ -L .agents-fw/.state ] || [ -L "$gate" ] || [ ! -f "$gate" ]; then
    park "$id" 'policy blocker: invalid gate marker; no integration' "$stage" invalid_policy_marker
    return 0
  fi
  reason=$(head -c 2000 "$gate")
  hint=$(gate_hint "${reason%%$'\n'*}")
  # Do not keep any candidate changes from a blocked session. A fresh role may
  # find a compliant solution within the approved design; no policy is overridden.
  git reset -q --hard "$before" || die 5 'cannot reset blocked candidate'
  git clean -qfd || die 5 'cannot clean blocked candidate'
  if [ -L .agents-fw ] || [ -L .agents-fw/.state ] || [ -L "$gate" ]; then
    park "$id" 'policy blocker: invalid gate marker after reset; no integration' "$stage" invalid_policy_marker
    return 0
  fi
  rm -f -- "$gate" || die 5 'cannot clear blocked candidate marker'
  if [ -L .agents-fw/holdout ]; then
    park "$id" 'policy blocker: invalid candidate holdout directory; no integration' "$stage" invalid_policy_marker
    return 0
  fi
  # The trusted sealed copy, if any, remains outside this clone.
  rm -rf -- ".agents-fw/holdout/${id:?}" || die 5 'cannot discard blocked candidate holdout'
  refuse "$stage" "policy blocker: $reason" policy_blocker "$hint"
  return 0
}

refuse() { # refuse <stage> <report> <reason> [hint]: count, route once, then park
  printf '%s\n' "$2" >"$state/$id.report"
  n=$(($(count "$id.$1") + 1))
  printf '%s\n' "$n" >"$state/$id.$1"
  say "$id: $1 attempt $n refused: $(printf '%s' "$2" | tail -n 1)"
  if [ "$n" -lt "$attempts" ]; then
    refusal_event "$1" "$n" "$3" retry "${4:-none}"
    return 0
  fi
  if [ "$1" = executor ] && [ ! -e "$state/$id.routed" ]; then
    refusal_event "$1" "$n" "$3" route "${4:-none}"
    : >"$state/$id.routed"
    forget executor
    [ "$(frame_status "$frame")" = blocked ] || phase block "$frame" "$n attempts refused" >/dev/null
    save 'chore(factory): block, back to the Advisor' "$frame" docs/phases
  else
    refusal_event "$1" "$n" "$3" park "${4:-none}"
    park "$id" "$1: $n attempts refused. $2"
  fi
}

# --- one role, one session -----------------------------------------------------------------------
mark_start() { git rev-parse HEAD >"$state/$id.start"; } # execution (re)starts from a checked commit

advise() {
  if [ -d "$work/holdout/$id" ] && [ ! -d ".agents-fw/holdout/$id" ]; then
    mkdir -p .agents-fw/holdout
    printf '*\n' >.agents-fw/holdout/.gitignore
    cp -R "$work/holdout/$id" ".agents-fw/holdout/$id"
  fi
  if [ "$(frame_status "$frame")" = blocked ]; then
    task='The slice is blocked. Fix the cause: amend the Frame, or a wrong locked test of this slice (re-lock it). Then phase.sh advance it to executing, or through framed to tests-locked if you changed a test.'
  else
    task='Write this sub-spec, its Frame and its locked tests (.agents-fw/procedures/write-sub-spec.md, then write-tests.md). End with phase.sh advance to tests-locked. No production code. Do not split what fits one session.'
  fi
  if [ "$require_plan" = 1 ]; then
    task="$task Complete the Frame's Implementation plan table with consecutive steps: exact paths, how to implement (contracts, algorithms, reuse and conventions), why, and verify. No architecture decision left to the Executor. Run phase.sh plan-check before finishing."
  fi
  if [ "$jobs" -gt 1 ]; then
    task="$task If independent parallel execution is safe, declare all shared domain resources in ## Parallel resources as '- read name' or '- write name'. Otherwise leave it empty."
  fi
  session "$id" advisor "${AGENTS_FW_ADVISOR_CMD:-${AGENTS_FW_AGENT_CMD:-}}" "$(prompt Advisor "$task")"
  gated advisor && return 0
  if [ -d ".agents-fw/holdout/$id" ]; then # out of the clone before an Executor sees it
    mkdir -p "$work/holdout"
    rm -rf "${work:?}/holdout/${id:?}"
    mv ".agents-fw/holdout/$id" "$work/holdout/$id"
  fi
  [ ! -f "$frame" ] || save 'chore(factory): record the phase' "$frame" docs/phases docs/handoffs
  report=$(untouchable "$before")
  if ! result=$(design_check 2>&1); then report="$report
$result"; fi
  report=$report$(git diff --name-only "$before" HEAD -- specs/SPEC_MASTER.md specs/BACKLOG.md)
  case "$(frame_status "$frame")" in
    tests-locked | executing)
      [ "$(awk '/^id:/ { print $2; exit }' "$frame")" = "$id" ] || report="$report
the header id must be $id"
      if [ "$require_plan" = 1 ] && ! result=$(phase plan-check "$frame" 2>&1); then report="$report
$result"; fi
      { phase allowed "$frame"; phase locked "$frame"; } >"$state/$id.allowed"
      # shellcheck disable=SC2046 # one path per word: Frame paths have no space
      report=$report$(only_in "$before" $(cat "$state/$id.allowed") specs/ openspec/ docs/ ARCHITECTURE.md)
      report=$report$(dirty | sed 's/^/uncommitted: /')
      ;;
    *) report="$report
the phase is $(frame_status "$frame"), expected tests-locked" ;;
  esac
  if [ -n "$report" ]; then
    discard "$before"
    refuse advisor "$report" advisor_check_failed
  else
    mark_start
    forget advisor
    forget report
  fi
}

execute() {
  ledger=docs/phases/$id.jsonl
  if [ "$(frame_status "$frame")" = tests-locked ]; then
    phase advance "$frame" executing >/dev/null
    save 'chore(factory): start execution' "$frame" docs/phases
    mark_start
  fi
  cp "$ledger" "$state/$id.ledger"
  command=${AGENTS_FW_EXECUTOR_CMD:-${AGENTS_FW_AGENT_CMD:-}}
  role=executor
  if [ "$(count "$id.executor")" -ge $((attempts - 1)) ] && [ -n "${AGENTS_FW_ESCALATION_CMD:-}" ]; then
    command=$AGENTS_FW_ESCALATION_CMD
    role=escalation
  fi
  session "$id" "$role" "$command" "$(prompt Executor 'Implement this sub-spec (.agents-fw/procedures/execute.md), following the Advisor-provided ordered implementation plan without redesigning it. The phase is already executing: never advance it to executing yourself. End with phase.sh commit, then phase.sh finish. Blocked: phase.sh block.')"
  gated executor && return 0
  # The base of the block check is ours: no rewritten ledger, no second start (check-diff would forget).
  lines=$(awk 'END { print NR }' "$state/$id.ledger")
  if ! head -n "$lines" "$ledger" 2>/dev/null | cmp -s - "$state/$id.ledger" ||
    tail -n "+$((lines + 1))" "$ledger" | grep -q '"to":"executing"'; then
    discard "$before"
    refuse executor 'the phase ledger was rewritten or execution was restarted; the session was discarded' ledger_rewrite
    return 0
  fi
  if ! git diff --quiet "$base" HEAD -- specs/SPEC_MASTER.md; then
    discard "$(cat "$state/$id.start")"
    refuse executor 'the delivery index is owned by the factory' delivery_index
    return 0
  fi
  save 'chore(factory): record the phase' "$frame" docs/phases docs/handoffs
  case "$(frame_status "$frame")" in
    review | blocked)
      # Both lead to a new base, so nothing out of scope may survive.
      if report=$(scope); then
        scope_code=0
      else
        scope_code=$?
      fi
      if [ "$scope_code" -ne 0 ]; then
        discard "$(cat "$state/$id.start")"
        refuse executor "$report
The work since the start of the execution was discarded." "$(check_reason "$scope_code")"
      elif [ "$(frame_status "$frame")" = blocked ]; then
        printf '%s\n' "$((attempts - 1))" >"$state/$id.executor"
        refuse executor "blocked by the Executor: $(tail -n 1 "$ledger")" executor_blocked
      fi
      ;;
    *) refuse executor 'the session ended before phase.sh finish; continue from the commits and the last handoff' phase_not_finished ;;
  esac
}

send_back() { # send_back <report> <reason>: review -> executing
  phase advance "$frame" executing >/dev/null
  save 'chore(factory): back to the Executor' "$frame" docs/phases
  mark_start
  refuse executor "$1" "$2"
}

review() {
  if [ "$(cat "$state/$id.checked" 2>/dev/null)" != "$(git rev-parse HEAD)" ]; then
    report=$(check_delivery) || { send_back "$report" "$(check_reason "$?")"; return 0; }
    save 'chore(factory): record the checks' docs/phases
    if [ "$publish" = github ]; then # red CI goes back to the Executor, before a review is paid for
      git -C "$root" fetch -q "$clone" HEAD
      verdict=0
      github check "factory/$id" "$(git rev-parse HEAD)" "$id: $(outcome "$frame")" || verdict=$?
      case "$verdict" in
        0) ;;
        1) send_back "$report" ci_failed; return 0 ;;
        *) park "$id" "GitHub: $report" integration publish_blocked; return 0 ;;
      esac
    fi
  fi
  evidence=${frame%.md}
  case "$frame" in */frame.md) evidence=$(dirname "$frame") ;; esac
  session "$id" reviewer "${AGENTS_FW_REVIEWER_CMD:-${AGENTS_FW_AGENT_CMD:-}}" "$(prompt Reviewer "Review the diff since $base (.agents-fw/procedures/review.md, steps 1 and 3 to 9). The gate, all tests and the holdouts already pass. Write only $evidence/review.md: one 'O<n>: pass|fail' line per obligation, then 'Verdict: approve' or 'Verdict: changes'. Do not advance the phase.")"
  gated reviewer && return 0
  bad=$(only_in "$before" "$evidence/review.md" docs/handoffs/)$(dirty)
  if [ -n "$bad" ]; then
    discard "$before"
    git rev-parse HEAD >"$state/$id.checked"
    refuse reviewer "$bad" review_scope
  elif grep -q '^Verdict: changes' "$evidence/review.md" 2>/dev/null; then
    send_back "$(cat "$evidence/review.md")" review_refused
  elif ! grep -q '^Verdict: approve' "$evidence/review.md" 2>/dev/null; then
    git rev-parse HEAD >"$state/$id.checked"
    refuse reviewer "no verdict in $evidence/review.md" review_missing_verdict
  else
    if [ -n "$(sealed)" ]; then
      published=$(AGENTS_FW_HOLDOUT_DIR=$work/holdout bash "$script_dir/holdout.sh" publish "$frame")
      save 'test(factory): publish the held-out tests' "$published" docs/phases
      run_holdout >/dev/null || { park "$id" 'the held-out tests changed result after the review' reviewer holdout_failed; return 0; }
    fi
    if ! report=$(phase advance "$frame" 'done' 2>&1); then
      git rev-parse HEAD >"$state/$id.checked"
      refuse reviewer "$report" review_gate_failed
      return 0
    fi
    row_done
    save 'docs(factory): slice done' "$frame" docs/phases specs/SPEC_MASTER.md
  fi
}

row_done() {
  awk -F'|' -v OFS='|' -v p="$frame" '{ q = $3; gsub(/[` \t]/, "", q) } q == p { $5 = " done " } { print }' \
    specs/SPEC_MASTER.md >"$state/$id.master"
  cat "$state/$id.master" >specs/SPEC_MASTER.md
}

merge_moved() { # merge the trunk into the slice; the index is the only file with a known resolution
  git merge -q -m "chore(factory): merge the trunk into $id" -m "Spec: $frame" FETCH_HEAD >/dev/null 2>&1 && return 0
  if [ "$(git diff --name-only --diff-filter=U)" = specs/SPEC_MASTER.md ]; then
    git checkout -q --theirs specs/SPEC_MASTER.md
    row_done
    git add specs/SPEC_MASTER.md
    git commit -q -m "chore(factory): merge the trunk into $id" -m "Spec: $frame"
    return 0
  fi
  git merge --abort
  return 1
}

restart() { # restart <reason> <code>: only a rebuild on the new trunk can help
  : >"$state/$id.restart"
  park "$id" "$1 (retry rebuilds the slice on the new trunk)" integration "$2"
}

trunk_moved() { ! git merge-base --is-ancestor "$(git -C "$root" rev-parse HEAD)" HEAD 2>/dev/null; }

on_trunk() { [ "$(git -C "$root" symbolic-ref -q --short HEAD)" = "$trunk" ] || die 2 "the repository left $trunk; switch back and run again"; }

network() { # network <message>: wait before another try, or give up
  stopped
  refused=$((refused + 1))
  [ "$refused" -le "$host_retries" ] || die 5 "$1"
  say "$1; next try in ${retry_wait}s"
  sleep "$retry_wait"
}

github() { # github <publish-github.sh args...>: its exit code, its report in $report
  local ci_retry_count=0
  refused=0
  while :; do
    code=0
    report=$(
      cd "$root"
      [ -z "$gh_token" ] || export GH_TOKEN="$gh_token"
      AGENTS_FW_TRUNK=$trunk AGENTS_FW_REMOTE=$remote AGENTS_FW_PUSHED_DIR=$work/pushed \
        bash "$script_dir/publish-github.sh" "$@" 2>&1
    ) || code=$?
    case "$code" in
      2) die 2 "$report" ;;
      4)
        stopped
        [ "$ci_retry_count" -lt "$ci_retries" ] || die 6 "CI suspended; run again to resume: $report"
        ci_retry_count=$((ci_retry_count+1))
        say "CI has no verdict; retry $ci_retry_count/$ci_retries in ${ci_retry_wait}s: $report"
        sleep "$ci_retry_wait"
        ;;
      5) network "$report" ;;
      *) return "$code" ;;
    esac
  done
}

sync_trunk() { # the local trunk follows GitHub; commits only known here are never published silently
  [ "$publish" = github ] || return 0
  on_trunk
  refused=0
  until git -C "$root" fetch -q "$remote" "$trunk" 2>/dev/null; do network "cannot fetch $remote/$trunk"; done
  git -C "$root" merge-base --is-ancestor HEAD FETCH_HEAD ||
    die 2 "$(git -C "$root" rev-list --count FETCH_HEAD..HEAD) commit(s) on $trunk are not pushed: git push $remote $trunk, then run again"
  git -C "$root" merge -q --ff-only FETCH_HEAD || die 2 'the trunk has local changes; commit and push them, then run again'
}

land() { # land <title>: 0 the trunk has the clone's HEAD, 3 the trunk moved, else refused ($report)
  if [ "$publish" = local ]; then
    merge_trunk
    return 0
  fi
  git -C "$root" fetch -q "$clone" HEAD
  landed=0
  github merge "factory/$id" "$(git rev-parse HEAD)" "$1" "$(git -C "$root" rev-parse HEAD)" || landed=$?
  [ "$landed" -ne 0 ] || sync_trunk
  return "$landed"
}

merge_trunk() { # move the trunk to the clone's HEAD, by fast-forward only
  on_trunk
  git -C "$root" fetch -q "$clone" HEAD
  git -C "$root" merge -q --ff-only FETCH_HEAD || die 2 'the trunk has local changes; commit them and run again'
}

review_combined() { # re-review the result against the new trunk, not an earlier SHA
  combined_ok=1
  evidence=${frame%.md}
  case "$frame" in */frame.md) evidence=$(dirname "$frame") ;; esac
  current_trunk=$(git -C "$root" rev-parse HEAD)
  reviewed=$(git rev-parse HEAD)
  session "$id" reviewer "${AGENTS_FW_REVIEWER_CMD:-${AGENTS_FW_AGENT_CMD:-}}" "$(prompt Reviewer "The trunk advanced. Re-review the combined commit relative to $current_trunk. Tests and sealed holdouts pass. Write only $evidence/review.md: one 'O<n>: pass|fail' per obligation, 'Combined-SHA: $reviewed' and 'Verdict: approve' or 'Verdict: changes'. Commit your verdict.")"
  [ ! -e .agents-fw/.state/human-gate ] || return 0
  [ "$(git rev-parse HEAD)" != "$reviewed" ] || return 0
  bad=$(only_in "$before" "$evidence/review.md")$(dirty)
  [ -z "$bad" ] || return 0
  grep -qx "Combined-SHA: $reviewed" "$evidence/review.md" || return 0
  grep -qx 'Verdict: approve' "$evidence/review.md" || return 0
  obligations=$(awk '/^#/ {s=($0 ~ /^## Obligations[ \t]*$/);next} s && /^[0-9]+\. / {n++} END {print n+0}' "$frame")
  n=1
  while [ "$n" -le "$obligations" ]; do
    grep -qx "O$n: pass" "$evidence/review.md" || return 0
    n=$((n+1))
  done
  combined_ok=0
}

integrate() {
  publication_ready=0
  if [ -f "$state/$id.publish-ready" ]; then
    sync_trunk
    if [ "$(cat "$state/$id.publish-ready")" = "$(git rev-parse HEAD) $(git -C "$root" rev-parse HEAD)" ] &&
      [ -z "$(git status --porcelain --untracked-files=no)" ] && [ -z "$(dirty)" ] && design_check; then
      publication_ready=1
      say "$id: resuming publication of the previously validated commit"
    else
      forget publish-ready
    fi
  fi
  if [ "$publication_ready" -eq 0 ]; then
    [ ! -f "$state/$id.premerge" ] || discard "$(cat "$state/$id.premerge")"
    report=$(scope) || { park "$id" "$report" integration "$(check_reason "$?")"; return 0; }
    sync_trunk
    if ! report=$(scope); then
      restart "$report" trunk_changed
      return 0
    fi
    if trunk_moved; then
      git rev-parse HEAD >"$state/$id.premerge" # test the combination first
      git fetch -q "$root" HEAD
      if ! merge_moved; then
        restart 'conflict with commits made on the trunk meanwhile' merge_conflict
        return 0
      fi
      if ! report=$(design_check 2>&1 && fresh_tests && { [ -z "$(sealed)" ] || run_holdout; }); then
        restart "tests fail once merged with the trunk: $(printf '%s' "$report" | tail -n 5)" combined_checks_failed
        return 0
      fi
      save 'chore(factory): record combined holdout checks' docs/phases
      # Explicit status; do not make a whole session run under an errexit-suppressing conditional.
      review_combined
      if [ "$combined_ok" -ne 0 ]; then
        restart 'combined review did not approve the current trunk combination' combined_review_failed
        return 0
      fi
    fi
    printf '%s %s\n' "$(git rev-parse HEAD)" "$(git -C "$root" rev-parse HEAD)" >"$state/$id.publish-ready.tmp"
    mv "$state/$id.publish-ready.tmp" "$state/$id.publish-ready"
  fi
  verdict=0
  land "$id: $(outcome "$frame")" || verdict=$?
  case "$verdict" in
    0) ;;
    3) forget publish-ready; integrate; return 0 ;;
    *) park "$id" "GitHub: $report" integration publish_blocked; return 0 ;;
  esac
  close_clone "$id"
  say "$id merged into $trunk"
}

deliver() { # deliver <frame>: until the row is merged or parked
  frame=$1
  id=$(row_id "$frame")
  valid_id "$id" || die 2 "invalid row path: $frame"
  open_clone "$id"
  while [ ! -e "$parked/$id" ]; do
    case "$(frame_status "$frame")" in
      draft | framed | blocked) advise ;;
      tests-locked | executing) execute ;;
      review) review ;;
      'done') integrate; break ;;
    esac
  done
  cd "$root"
}

plan_session() { # leaves plan.ready when the planning commit is acceptable
  items=$(todo .)
  awk -F'|' '$2 ~ /^[ \t]*[0-9]+[ \t]*$/ {print}' "$frame" >"$state/plan.rows"
  session plan planner "${AGENTS_FW_PLANNER_CMD:-${AGENTS_FW_ADVISOR_CMD:-${AGENTS_FW_AGENT_CMD:-}}}" "$(prompt PM "Take the first '- [ ]' line of specs/BACKLOG.md. Add its vertical slices as 'draft' rows at the end of the table in specs/SPEC_MASTER.md, with new sub-spec paths and explicit dependency IDs when required (WF-3: one row when it fits one session). Tick the line '- [x]'. Change nothing else, write no sub-spec.")"
  gated planner && return 0
  awk -F'|' '$2 ~ /^[ \t]*[0-9]+[ \t]*$/ {print}' "$frame" >"$state/plan.after"
  bad=$(only_in "$before" specs/SPEC_MASTER.md specs/BACKLOG.md)$(dirty)
  if ! result=$(design_check 2>&1); then bad="$bad
$result"; fi
  if ! result=$(bash "$script_dir/dependencies.sh" ready "$frame" 2>&1); then bad="$bad
$result"; fi
  [ "$(todo .)" -eq $((items - 1)) ] || bad="$bad
exactly one backlog line must be ticked"
  lines=$(awk 'END { print NR }' "$state/plan.rows")
  head -n "$lines" "$state/plan.after" | cmp -s - "$state/plan.rows" || bad="$bad
existing rows changed"
  [ "$(awk 'END { print NR }' "$state/plan.after")" -gt "$lines" ] || bad="$bad
no row added"
  if [ -n "$bad" ]; then
    discard "$before"
    refuse planner "$bad" planner_check_failed
  else
    : >"$state/plan.ready"
  fi
}

plan() { # first backlog line -> master rows
  id=plan
  frame=specs/SPEC_MASTER.md
  open_clone plan
  while [ ! -e "$parked/plan" ]; do
    [ -e "$state/plan.ready" ] || plan_session
    [ -e "$state/plan.ready" ] || continue # refused or gated: again, unless it is parked
    sync_trunk
    verdict=3
    if ! trunk_moved; then
      verdict=0
      land 'plan: next backlog line' || verdict=$?
    fi
    case "$verdict" in
      0) close_clone plan; say 'backlog line planned'; break ;;
      3) close_clone plan; open_clone plan ;; # plan again on top of the new trunk
      *) park plan "GitHub: $report" planner publish_blocked ;;
    esac
  done
  cd "$root"
}

next_row() { # first dependency-ready row that is not parked
  ready=$(bash "$script_dir/dependencies.sh" ready specs/SPEC_MASTER.md) || return 2
  printf '%s\n' "$ready" | while IFS= read -r path; do
    [ -n "$path" ] && [ ! -e "$parked/$(row_id "$path")" ] || continue
    printf '%s\n' "$path"
    break
  done
}

# --- bounded parallel executor wave (the coordinator remains the sole publisher) ----------------
lease() {
  AGENTS_FW_COORDINATOR_PID=$$ bash "$script_dir/parallel-leases.sh" "$work" "$@"
}
parallel_capacity() {
  remaining=$((max - sessions))
  total_limit=${AGENTS_FW_MAX_TOTAL_SESSIONS:-0}
  if [ "$total_limit" -gt 0 ]; then
    used=$(awk 'END {print NR}' "$work/journal.tsv" 2>/dev/null || echo 0)
    left=$((total_limit - used))
    [ "$left" -ge "$remaining" ] || remaining=$left
  fi
  [ "$remaining" -le "$jobs" ] || remaining=$jobs
  printf '%s\n' "$remaining"
}
parallel_execute_worker() { # dynamically scoped counters; never modify the coordinator's session count
  local parallel_worker=1 sessions=0 max=1 journal=$work/parallel-batch/$id.journal
  trap - EXIT INT TERM
  open_clone "$id"
  execute
}
parallel_wave() { # prepares serially, launches one executor session per leased clone, then collects
  wave_launched=0
  [ "$jobs" -gt 1 ] || return 0
  budget_code=0
  budget_check || budget_code=$?
  [ "$budget_code" -ne 4 ] || return 0
  [ "$budget_code" -eq 0 ] || die "$budget_code" 'invalid agent budget'
  cap=$(parallel_capacity)
  [ "$cap" -ge 2 ] || return 0
  ready_paths=$(bash "$script_dir/dependencies.sh" ready specs/SPEC_MASTER.md)
  prepared=0
  while IFS= read -r frame; do
    [ -n "$frame" ] || continue
    id=$(row_id "$frame")
    [ ! -e "$parked/$id" ] || continue
    open_clone "$id"
    while [ ! -e "$parked/$id" ]; do
      case "$(frame_status "$frame")" in
        draft|framed|blocked) advise ;;
        tests-locked) prepared=$((prepared+1)); break ;;
        *) cd "$root"; return 0 ;; # resume the existing slice sequentially
      esac
    done
    cd "$root"
    [ "$prepared" -lt "$jobs" ] || break
  done <<< "$ready_paths"
  cap=$(parallel_capacity)
  [ "$cap" -ge 2 ] || return 0
  batch=$(bash "$script_dir/parallel-plan.sh" specs/SPEC_MASTER.md "$work" "$cap")
  count_batch=$(printf '%s\n' "$batch" | awk 'NF{n++} END{print n+0}')
  [ "$count_batch" -ge 2 ] || return 0
  printf '%s\n' "$batch" >"$work/parallel-plan"
  lease reserve "$cap" "$work/parallel-plan"
  wave_launched=1
  while IFS= read -r frame; do
    id=$(row_id "$frame")
    if [ -e "$root/.agents-fw/STOP" ]; then lease cancel "$id"; continue; fi
    lease dispatch "$id"
    (
      parallel_execute_worker
    ) >"$work/logs/parallel-$id.log" 2>&1 &
    pid=$!
    lease start "$id" "$pid"
  done <<< "$batch"
  provider_paused=0
  while IFS= read -r frame; do
    id=$(row_id "$frame")
    lease_file=$work/parallel-batch/$id.state
    [ "$(cut -f 1 "$lease_file")" = running ] || continue
    pid=$(cut -f 2 "$lease_file")
    worker_code=0
    wait "$pid" || worker_code=$?
    [ ! -e "$state/$id.session-active" ] || die 2 'unresolved parallel agent session'
    lease finish "$id" "$worker_code"
    sessions=$((sessions+1))
    worker_journal=$work/parallel-batch/$id.journal
    if [ -f "$worker_journal" ]; then
      cat "$worker_journal" >>"$work/journal.tsv"
    else
      printf '%s\t%s\texecutor\t125\t0\t%s\t\tunknown\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$id" "$work/logs/parallel-$id.log" >>"$work/journal.tsv"
      park "$id" 'parallel worker returned no session journal' executor parallel_worker_failure
    fi
    case "$worker_code" in
      0) ;;
      7) provider_paused=1 ;;
      *) park "$id" "parallel worker failed (exit $worker_code)" executor parallel_worker_failure ;;
    esac
  done <<< "$batch"
  lease close
  cd "$root"
  [ "$provider_paused" -eq 0 ] || die 7 'provider paused; all dispatched workers collected'
}

parked_list() { [ ! -d "$parked" ] || (cd "$parked" && for f in *; do [ ! -f "$f" ] || printf '%s: %s\n' "$f" "$(head -n 1 "$f")"; done); }

run() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --max) [ "$#" -ge 2 ] || usage; max=$2; shift 2 ;;
      --jobs) [ "$#" -ge 2 ] || usage; jobs=$2; shift 2 ;;
      *) usage ;;
    esac
  done
  case "$jobs" in [1-8]) ;; *) die 2 '--jobs must be 1..8' ;; esac
  if [ "${AGENTS_FW_MAX_AGENT_SECONDS:-0}" != 0 ] || [ "${AGENTS_FW_MAX_COST_MICROS:-0}" != 0 ] || [ -n "${AGENTS_FW_METER_CMD:-}" ]; then
    [ "$jobs" = 1 ] || say 'time/cost meter configured; using sequential execution'
    jobs=1
  fi
  case "$max" in '' | *[!0-9]*) die 2 '--max must be a number' ;; esac
  for limit in "$ci_retries" "$ci_retry_wait"; do
    case "$limit" in ''|*[!0-9]*|0[0-9]*) die 2 'CI retry limits must be non-negative integers' ;; esac
  done
  stopped
  if [ "${AGENTS_FW_MAX_COST_MICROS:-0}" != 0 ] && [ -z "${AGENTS_FW_METER_CMD:-}" ]; then
    die 2 'a cost budget requires AGENTS_FW_METER_CMD'
  fi
  [ "${AGENTS_FW_ORCHESTRATED:-}" != 1 ] || die 2 'a session cannot start the factory that runs it (AUTO-7)'
  [ -n "${AGENTS_FW_TEST_CMD:-}" ] || die 2 'AGENTS_FW_TEST_CMD is required: the command that runs all tests'
  if [ -z "${AGENTS_FW_AGENT_CMD:-}" ]; then
    [ -n "${AGENTS_FW_ADVISOR_CMD:-}" ] && [ -n "${AGENTS_FW_EXECUTOR_CMD:-}" ] && [ -n "${AGENTS_FW_REVIEWER_CMD:-}" ] ||
      die 2 'set AGENTS_FW_AGENT_CMD, or the ADVISOR, EXECUTOR and REVIEWER commands'
  fi
  trunk=$(git symbolic-ref -q --short HEAD) || die 2 'the repository is not on a branch'
  [ -f specs/SPEC_MASTER.md ] || die 2 'no specs/SPEC_MASTER.md'
  [ -z "$(git status --porcelain --untracked-files=no)" ] || die 2 'the repository has uncommitted changes'
  design_check || die 2 "design approval required"
  if [ -f specs/DESIGN_APPROVAL ]; then
    git ls-files --error-unmatch specs/PROJECT_DESIGN.md specs/BACKLOG.md specs/DESIGN_APPROVAL >/dev/null 2>&1 ||
      die 2 'commit the approved design, backlog and approval first'
  fi
  mkdir -p "$state" "$parked" "$work/logs" "$work/clones"
  mkdir "$work/parallel-lease-lock" 2>/dev/null || die 2 'parallel coordination lock exists'
  if [ -e "$work/supervisor-lock" ] &&
      { [ -z "${AGENTS_FW_SUPERVISOR_PID:-}" ] || [ "$(cat "$work/supervisor-lock/pid" 2>/dev/null)" != "$AGENTS_FW_SUPERVISOR_PID" ]; }; then
    rmdir "$work/parallel-lease-lock"
    die 2 'supervisor lock exists'
  fi
  if uncertain_session || [ -e "$work/parallel-batch" ] || ! mkdir "$work/lock" 2>/dev/null; then
    rmdir "$work/parallel-lease-lock"
    die 2 'factory or unresolved parallel batch lock exists; verify recovery before retrying'
  fi
  printf '%s\n' "$$" >"$work/lock/pid"
  rmdir "$work/parallel-lease-lock"
  trap 'rm -f "${work:?}/lock/pid"; rmdir "${work:?}/lock"' EXIT
  trap 'exit 130' INT TERM
  case "$require_plan" in 0|1) ;; *) die 2 'AGENTS_FW_REQUIRE_EXECUTION_PLAN must be 0 or 1' ;; esac
  case "$publish" in
    local) ;;
    github) github preflight || die 2 "$report" ;;
    *) die 2 'AGENTS_FW_PUBLISH must be github or local' ;;
  esac
  while :; do
    stopped
    sync_trunk
    design_check || die 2 "design baseline changed"
    row=$(next_row) || die 2 "invalid dependency graph"
    if [ "$jobs" -gt 1 ] && [ "$(todo .)" -gt 0 ] && [ ! -e "$parked/plan" ]; then
      plan # establish the full DAG before selecting independent slices
    elif [ -n "$row" ]; then
      parallel_wave
      if [ "$wave_launched" -ne 1 ]; then deliver "$row"; fi
    elif [ "$(todo .)" -gt 0 ] 2>/dev/null && [ ! -e "$parked/plan" ]; then
      plan
    else
      break
    fi
  done
  waiting=$(parked_list)
  if [ -z "$waiting" ]; then
    if rows specs/SPEC_MASTER.md | grep -qv ' done$'; then
      die 3 'unfinished dependency-blocked rows'
    fi
    say 'everything is delivered'; exit 0
  fi
  printf 'factory: policy-blocked or refused slices (no delivery):\n%s\n' "$waiting"
  exit 3
}

[ "$#" -ge 1 ] || usage
action=$1
shift
case "$action" in
  run) run "$@" ;;
  status)
    rows specs/SPEC_MASTER.md | awk '{ n[$2]++ } END { for (s in n) printf "%s: %s\n", s, n[s] }' | sort
    printf 'backlog: %s\nsessions: %s\n' "$(todo .)" "$(awk 'END { print NR }' "$work/journal.tsv" 2>/dev/null || echo 0)"
    parked_list | sed 's/^/parked /'
    ;;
  retry)
    [ "$#" -eq 1 ] && valid_id "$1" && [ -f "$parked/$1" ] || die 2 'usage: factory.sh retry <parked id>'
    mkdir "$work/parallel-lease-lock" 2>/dev/null || die 2 'parallel coordination lock exists'
    trap 'rmdir "$work/parallel-lease-lock"' EXIT
    [ ! -e "$work/supervisor-lock" ] && [ ! -e "$work/lock" ] && [ ! -e "$work/parallel-batch" ] || die 2 'factory, supervisor or parallel batch is active'
    if uncertain_session; then die 2 'unresolved agent session'; fi
    id=$1
    rm -f "${parked:?}/${id:?}" "${work:?}/clones/${id:?}/.agents-fw/.state/human-gate"
    for f in advisor executor reviewer planner routed; do forget "$f"; done
    [ ! -e "$state/$id.restart" ] || close_clone "$id"
    say "$id will be resumed by the next run"
    ;;
  *) usage ;;
esac
