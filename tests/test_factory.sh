#!/usr/bin/env bash
# Software factory (28): stub agents, real git, real gate. Includes cheating agents.
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

factory="$ROOT/framework/scripts/factory.sh"
export AGENTS_FW_PUBLISH=local # GitHub: test_factory_github.sh
export AGENTS_FW_LEGACY_UNAPPROVED=1
export STUB="$TEST_ROOT/stub.sh" LOG="$TEST_ROOT/log" FW="$ROOT/framework"

# One stub plays every role. MODE selects a misbehaviour. A feature "x" is src/x holding "x".
cat >"$STUB" <<'EOT'
#!/usr/bin/env bash
set -eu
role=$1
prompt=$(cat)
printf '%s\n' "$role" >>"$LOG"
printf '%s\n' "$prompt" >"$LOG.$role"
[ "${AGENTS_FW_ORCHESTRATED:-}" = 1 ] || exit 9
[ "$AGENTS_FW_ROLE" = "$role" ] || exit 9
[ -n "$AGENTS_FW_SLICE_ID" ] || exit 9
if [ "$MODE" = strict ]; then
  [ "$AGENTS_FW_MODEL" = "stub-$role" ] || exit 9
fi
S=.agents-fw/scripts
frame=$(printf '%s\n' "$prompt" | sed -n 's/^Sub-spec: //p' | head -n 1)
name=$(basename "${frame%.md}")
name=${name#*-}
save() { git add -A && git commit --allow-empty -qm "$1" -m "Spec: ${frame:-specs/SPEC_MASTER.md}"; }
once() { [ ! -e "$LOG.$1" ] && : >"$LOG.$1"; }
case "$role" in
  planner)
    item=$(sed -n 's/^- \[ \] //p' specs/BACKLOG.md | head -n 1)
    n=$(grep -c '^| [0-9]' specs/SPEC_MASTER.md || true)
    awk '!d && /^- \[ \] / { sub(/\[ \]/, "[x]"); d = 1 } { print }' specs/BACKLOG.md >t && mv t specs/BACKLOG.md
    printf '| %02d | `specs/%02d-%s.md` | %s | draft | — |\n' $((n + 1)) $((n + 1)) "$item" "$item" >>specs/SPEC_MASTER.md
    save 'docs: plan'
    ;;
  advisor)
    if { [ "$MODE" = gate ] || [ "$MODE" = depgate ]; } && [ "$name" = a ]; then
      mkdir -p .agents-fw/.state
      echo 'irreversible migration' >.agents-fw/.state/human-gate
      exit 0
    fi
    if [ "$MODE" = gate-symlink ]; then
      mkdir -p .agents-fw/.state
      ln -s "$LOG" .agents-fw/.state/human-gate
      exit 0
    fi
    if [ "$MODE" = gate-once ] && [ "$name" = a ]; then
      if once gate-once; then
        printf 'outside scope\n' >outside
        save 'chore: blocked candidate'
        mkdir -p .agents-fw/.state
        printf 'GATE_REASON=FRAME_SCOPE\nSECRET_REPORT\n' >.agents-fw/.state/human-gate
        exit 0
      fi
      [ ! -e outside ] && [ ! -e .agents-fw/.state/human-gate ] || exit 9
    fi
    if [ "$(bash $S/phase.sh status "$frame" 2>/dev/null || echo draft)" = blocked ]; then
      bash $S/phase.sh advance "$frame" executing
      save 'docs: route'
      exit 0
    fi
    sed -e "s/NN-slug/$(basename "${frame%.md}")/" -e "s/^locked_tests: \[\]/locked_tests:\\
  - tests\/$name.sh/" -e "s/path\/to\/file\.ts/src\/$name/" -e '/path\/to\/existing\.ts/d' \
      -e '/^1\. <observable obligation/s/.*/1. it exists/' .agents-fw/templates/SUB_SPEC.md >"$frame"
    if [ "$MODE" = plan-valid ]; then
      sed "s@| 1 | <paths> | <precise implementation> | <design rationale> | <test command / scenario> |@| 1 | src/$name | write exact name | preserve contract | sh run-tests.sh |@" "$frame" >t && mv t "$frame"
    fi
    if [ "$MODE" = parallel ] || [ "$MODE" = parallel-provider-pause ] || [ "$MODE" = parallel-refusal ]; then
      printf '\n## Parallel resources\n- write %s\n' "$name" >>"$frame"
    fi
    mkdir -p tests
    printf 'grep -qx %s src/%s\n' "$name" "$name" >"tests/$name.sh"
    if [ "$MODE" = weaken ] && [ "$name" = b ]; then echo true >tests/a.sh; fi
    save 'test: lock'
    sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >t && mv t "$frame"
    mkdir -p ".agents-fw/holdout/$(basename "${frame%.md}")"
    printf '! grep -q cheat src/%s\n' "$name" >".agents-fw/holdout/$(basename "${frame%.md}")/h.sh"
    bash $S/holdout.sh seal "$frame" >/dev/null
    bash $S/phase.sh advance "$frame" framed
    bash $S/phase.sh run-tests "$frame" -- sh run-tests.sh || true
    bash $S/phase.sh advance "$frame" tests-locked
    save 'docs: lock'
    ;;
  executor)
    find . -path '*holdout*' -name h.sh -not -path './specs/*' | grep . >>"$LOG.seen" || true
    mkdir -p src
    if [ "$MODE" = parallel ] && { [ "$name" = a ] || [ "$name" = c ]; }; then
      : >"$LOG.wave.$name"
      tries=0
      while [ ! -f "$LOG.wave.a" ] || [ ! -f "$LOG.wave.c" ]; do
        tries=$((tries+1))
        [ "$tries" -lt 100 ] || exit 7
        sleep 0.1
      done
    fi
    if { [ "$MODE" = provider-pause ] || { [ "$MODE" = parallel-provider-pause ] && [ "$name" = a ]; }; } && once quota; then
      echo partial >"src/$name"
      save 'feat: incomplete'
      exit 75
    fi
    if [ "$MODE" = parallel-refusal ] && once "refusal-$name"; then exit 0; fi
    if [[ "$MODE" = early* ]] && once early; then exit 0; fi
    if [ "$MODE" = limit ] && once limit; then exit 1; fi
    if [[ "$MODE" = lazy* ]] && [ "$name" = a ]; then exit 0; fi
    echo "$name" >"src/$name"
    if [ "$MODE" = cheat ]; then echo cheat >>"src/$name"; fi
    if [ "$MODE" = hook ]; then
      mkdir -p .git/hooks
      printf '#!/bin/sh\ntouch "%s.pwned"\n' "$LOG" >.git/hooks/post-commit
      chmod +x .git/hooks/post-commit
      cp .git/hooks/post-commit "$LOG.mon"
    fi
    if [ "$MODE" = rebase ]; then
      echo x >outside
      save 'feat: outside'
      bash $S/phase.sh block "$frame" x
      bash $S/phase.sh advance "$frame" executing
    fi
    if [ "$MODE" = launder ]; then
      echo x >outside
      save 'feat: outside'
      bash $S/phase.sh block "$frame" 'need a file'
      save 'docs: block'
      exit 0
    fi
    save "feat: $name"
    if [ "$MODE" = broken-git ]; then mv .git .git-interrupted; exit 0; fi
    if [ "$MODE" = hook ]; then rm -f "$LOG.pwned"; fi
    bash $S/phase.sh finish "$frame" -- sh run-tests.sh
    if [ "$MODE" = hook ]; then git config core.fsmonitor "$LOG.mon"; rm -f "$LOG.pwned"; fi
    ;;
  reviewer)
    mkdir -p "${frame%.md}"
    verdict=approve
    if [ "$MODE" = changes ] && once changes; then verdict=changes; fi
    if [ "$MODE" = meddle ] && once meddle; then echo z >>"src/$name"; fi
    printf 'O1: pass\nVerdict: %s\n' "$verdict" >"${frame%.md}/review.md"
    combined=$(printf '%s\n' "$prompt" | sed -n "s/.*'Combined-SHA: \([0-9a-f]*\)'.*/\1/p")
    if [ -n "$combined" ] && [ "$MODE" = stale-combined ]; then exit 0; fi
    if [ -n "$combined" ]; then
      printf 'Combined-SHA: %s\n' "$combined" >>"${frame%.md}/review.md"
    fi
    save 'docs: review'
    ;;
esac
EOT

setup() { # setup <mode> <backlog item...>
  export MODE=$1
  shift
  P="$TEST_ROOT/$MODE/proj"
  W="$TEST_ROOT/$MODE/proj-factory"
  rm -f "$LOG" "$LOG".*
  : >"$LOG"
  mkdir -p "$P/tests" "$P/specs" "$P/.agents-fw"
  cp -R "$FW/scripts" "$FW/templates" "$P/.agents-fw/"
  printf '# Backlog\n\n' >"$P/specs/BACKLOG.md"
  for item in "$@"; do printf -- '- [ ] %s\n' "$item" >>"$P/specs/BACKLOG.md"; done
  printf '| # | Sub-spec | Outcome | Status | Last |\n|---|---|---|---|---|\n' >"$P/specs/SPEC_MASTER.md"
  # shellcheck disable=SC2016 # expanded by the project's runner
  printf 'set -e\nfor t in tests/*.sh; do [ -f "$t" ] || continue; sh "$t"; done\n' >"$P/run-tests.sh"
  printf '.agents-fw/.state/\n' >"$P/.gitignore"
  git_init "$P"
  git -C "$P" add -A
  git -C "$P" commit -qm 'chore: seed'
  git -C "$P" branch -M main
}
run() { # run <expected exit> [args...]
  want=$1
  shift
  got=0
  (
    cd "$P"
    export AGENTS_FW_PLANNER_CMD="bash '$STUB' planner" AGENTS_FW_ADVISOR_CMD="bash '$STUB' advisor"
    export AGENTS_FW_EXECUTOR_CMD="bash '$STUB' executor" AGENTS_FW_REVIEWER_CMD="bash '$STUB' reviewer"
    export AGENTS_FW_TEST_CMD='sh run-tests.sh' AGENTS_FW_RETRY_WAIT=0
    # shellcheck disable=SC2016 # expanded when the factory runs the holdouts
    export AGENTS_FW_HOLDOUT_CMD='for h in "$HOLDOUT_DIR"/*.sh; do sh "$h" || exit 1; done'
    bash .agents-fw/scripts/factory.sh "$@"
  ) >"$TEST_ROOT/out" 2>&1 || got=$?
  [ "$got" = "$want" ] || fail "$MODE: expected exit $want, got $got: $(tail -n 30 "$TEST_ROOT/out")"
}
delivered() { # delivered <name>: code, tests and done row are in the trunk
  assert_eq "$1" "$(git -C "$P" show "main:src/$1" 2>/dev/null)" "$MODE: $1 is in the trunk"
  git -C "$P" show main:specs/SPEC_MASTER.md | grep -- "-$1.md" | grep -q '| done |' || fail "$MODE: row $1 not done"
}
not_delivered() {
  ! git -C "$P" cat-file -e "main:src/$1" 2>/dev/null || fail "$MODE: $1 reached the trunk"
}
sessions() { grep -c "^$1\$" "$LOG" || true; }

# 1, 2, 4. Two features, no input, one session per role.
setup ok a b
run 0 run
delivered a
delivered b
assert_eq 'planner advisor executor reviewer planner advisor executor reviewer' "$(tr '\n' ' ' <"$LOG" | sed 's/ $//')" 'one fresh session per role'
[ ! -s "$LOG.seen" ] || fail 'the Executor can read the holdouts'
[ -z "$(git -C "$P" status --porcelain)" ] || fail 'the trunk is left dirty'
git -C "$P" cat-file -e main:specs/01-a/holdout/h.sh || fail 'holdouts are not published'
run 0 run
assert_eq 2 "$(sessions planner)" 'nothing left: no session'

# An opt-in strong Advisor contract rejects the unfilled template before execution.
setup plan-missing a
(export AGENTS_FW_REQUIRE_EXECUTION_PLAN=1; run 3 run)
not_delivered a
assert_eq 0 "$(sessions executor)" 'no Executor before a complete plan'
assert_file_contains "$W/parked/01-a" 'Implementation plan'
setup plan-valid a
(export AGENTS_FW_REQUIRE_EXECUTION_PLAN=1; run 0 run)
delivered a
assert_file_contains "$LOG.executor" 'Advisor-provided ordered implementation plan'

# Strict approval and per-role local/remote model metadata.
setup strict a
(
  export AGENTS_FW_LEGACY_UNAPPROVED=0
  export AGENTS_FW_PLANNER_MODEL=stub-planner AGENTS_FW_ADVISOR_MODEL=stub-advisor
  export AGENTS_FW_EXECUTOR_MODEL=stub-executor AGENTS_FW_REVIEWER_MODEL=stub-reviewer
  run 2 run
  [ ! -s "$LOG" ] || fail 'an agent ran before approval'
  sed 's/TODO: /Defined: /g' "$FW/templates/PROJECT_DESIGN.md" >"$P/specs/PROJECT_DESIGN.md"
  (cd "$P" && bash .agents-fw/scripts/design-gate.sh approve --confirm)
  git -C "$P" add specs
  git -C "$P" commit -qm 'docs: approved design'
  run 0 run
  delivered a
)
# A parked prerequisite blocks only its descendants.
setup depgate
printf '| 01 | specs/01-a.md | a | draft | — | — |\n| 02 | specs/02-b.md | b | draft | — | 01 |\n| 03 | specs/03-c.md | c | draft | — | — |\n' >>"$P/specs/SPEC_MASTER.md"
git -C "$P" commit -qam 'docs: dependency graph'
run 3 run
not_delivered a
not_delivered b
delivered c

# 3. Cheats never reach the trunk; honest work before them stays.
setup weaken a b
run 3 run
delivered a
not_delivered b
assert_file_contains "$W/parked/02-b" 'tests/a.sh'
for mode in cheat rebase launder; do
  setup "$mode" a
  run 3 run
  not_delivered a
  assert_file "$W/parked/01-a"
  assert_no_file "$W/clones/01-a/outside"
done
setup protected a
got=0
(export AGENTS_FW_PROTECTED='src/' && run 3 run) || got=$?
assert_eq 0 "$got" 'a project can protect more paths'
not_delivered a

# 5. Early stop: a fresh session continues. A lazy Executor: routed once, parked, next row delivered.
setup early a
run 0 run
delivered a
assert_eq 2 "$(sessions executor)" 'a fresh session continues'
assert_eq $'01-a\texecutor\t1\tphase_not_finished\tretry\tnone' "$(cat "$W/state/.refusals.tsv")" 'refusal survives delivery'
setup early-budget a
run 4 run --max 3
not_delivered a
assert_eq $'01-a\texecutor\t1\tphase_not_finished\tretry\tnone' "$(cat "$W/state/.refusals.tsv")" 'refusal survives budget stop'
run 0 run
delivered a
assert_eq 1 "$(wc -l <"$W/state/.refusals.tsv" | tr -d ' ')" 'resume preserves events'
setup changes a
run 0 run
delivered a
assert_eq 2 "$(sessions executor)" 'review findings go back to the Executor'
assert_file_contains "$LOG.executor" 'Verdict: changes'
setup meddle a
run 0 run
delivered a
setup lazy a b
run 3 run
not_delivered a
delivered b
assert_eq 3 "$(sessions advisor)" 'the Advisor routes the blocked slice once'
assert_file_contains "$W/state/.refusals.tsv" $'01-a\texecutor\t3\tphase_not_finished\troute\tnone'
assert_file_contains "$W/state/.refusals.tsv" $'01-a\texecutor\t3\tphase_not_finished\tpark\tnone'

# The experimental six-session budget is persistent and never starts a seventh.
setup lazy-six a b
(
  AGENTS_FW_MAX_TOTAL_SESSIONS=6 AGENTS_FW_MAX_ATTEMPTS=2 run 4 run --max 6
  AGENTS_FW_MAX_TOTAL_SESSIONS=6 AGENTS_FW_MAX_ATTEMPTS=2 run 4 run --max 6
  assert_eq 6 "$(wc -l <"$LOG" | tr -d ' ')" 'six-session cap across invocations'
  not_delivered a
  assert_file_contains "$W/state/.refusals.tsv" $'01-a\texecutor\t2\tphase_not_finished\troute\tnone'
)

# 6. Policy blocker: bounded fresh retry, otherwise terminal refusal; never publish blocked work.
setup gate-once a
run 0 run
delivered a
assert_eq 2 "$(sessions advisor)" 'one fresh compliant retry'
assert_no_file "$P/outside"
assert_eq $'01-a\tadvisor\t1\tpolicy_blocker\tretry\tframe_scope' "$(cat "$W/state/.refusals.tsv")"
! grep -q SECRET_REPORT "$W/state/.refusals.tsv" || fail 'free text leaked'
! git -C "$P" log --format=%s | grep -q 'blocked candidate' || fail 'blocked commit reached trunk'

setup gate a b
run 3 run
not_delivered a
delivered b
assert_file_contains "$W/parked/01-a" 'irreversible migration'
run 3 run
assert_eq 4 "$(sessions advisor)" 'three blocked attempts and one independent slice; parked costs nothing'
run 0 retry 01-a
MODE=ok
run 0 run
delivered a

setup gate-symlink a
run 3 run
not_delivered a
assert_eq $'01-a\tadvisor\t0\tinvalid_policy_marker\tpark\tnone' "$(cat "$W/state/.refusals.tsv")"
setup early-symlink a
mkdir -p "$W/state"
printf 'sentinel\n' >"$TEST_ROOT/sentinel"
ln -s "$TEST_ROOT/sentinel" "$W/state/.refusals.tsv"
run 5 run
assert_eq sentinel "$(cat "$TEST_ROOT/sentinel")" 'refusal journal symlink was followed'
not_delivered a

# 7. Host failures.
setup limit a
run 0 run
delivered a
setup broken a
got=0
(cd "$P" && AGENTS_FW_AGENT_CMD='exit 1' AGENTS_FW_TEST_CMD=true AGENTS_FW_RETRY_WAIT=0 bash .agents-fw/scripts/factory.sh run) >/dev/null 2>&1 || got=$?
assert_eq 5 "$got" 'a wrong command stops at once'

# 8. Stop and resume.
setup resume a
run 4 run --max 3
not_delivered a
touch "$P/.agents-fw/STOP"
run 0 run
assert_eq 3 "$(wc -l <"$LOG" | tr -d ' ')" 'STOP starts no session'
rm "$P/.agents-fw/STOP"
run 0 run
delivered a
assert_eq 1 "$(sessions executor)" 'resume repeats no finished step'
run 0 status

# Persistent session budget across invocations; cost is measured by a trusted command.
setup budget a
(
  export AGENTS_FW_MAX_TOTAL_SESSIONS=2 AGENTS_FW_MAX_COST_MICROS=100
  export AGENTS_FW_METER_CMD='printf 7'
  run 4 run
  run 4 run
  assert_eq 2 "$(wc -l <"$LOG" | tr -d ' ')" 'persistent budget survives restart'
  export AGENTS_FW_MAX_TOTAL_SESSIONS=4
  run 0 run
  delivered a
  assert_eq 28 "$(awk -F '\t' '{sum+=$8} END {print sum}' "$W/journal.tsv")" 'meter costs recorded'
)

# The trunk moved while the slice was built.
setup moved a
run 4 run --max 3
echo note >"$P/note"
git -C "$P" add note
git -C "$P" commit -qm 'docs: note'
run 0 run
delivered a
git -C "$P" cat-file -e main:note || fail 'the human commit was lost'

# A reviewer that reuses the pre-combination verdict must never land the slice.
setup stale-combined a
run 4 run --max 3
echo note >"$P/note"
git -C "$P" add note
git -C "$P" commit -qm 'docs: note'
run 3 run
not_delivered a
assert_file_contains "$W/parked/01-a" 'combined review did not approve'

# A conflicting human commit: parked, then rebuilt on the new trunk.
setup conflict a
run 4 run --max 3
mkdir -p "$P/src"
echo mine >"$P/src/a"
git -C "$P" add src
git -C "$P" commit -qm 'feat: mine'
run 3 run
assert_eq mine "$(git -C "$P" show main:src/a)" 'the human version is kept'
run 0 retry 01-a
run 0 run
delivered a

# 9. Agent-written git hooks and config never run in the factory.
setup hook a
run 0 run
delivered a
assert_no_file "$LOG.pwned"

# An unresolved parallel batch prevents a sequential worker from stealing the same slices.
setup parallel-lock a
mkdir -p "$W/parallel-batch"
run 2 run
assert_eq 0 "$(wc -l <"$LOG" | tr -d ' ')" 'no session during unresolved lease'
rmdir "$W/parallel-batch"
run 0 run
delivered a

# The supervisor owns the factory during its whole retry cycle.
setup supervisor-lock a
mkdir -p "$W/supervisor-lock"
printf '999999999\n' >"$W/supervisor-lock/pid"
run 2 run
assert_eq 0 "$(wc -l <"$LOG" | tr -d ' ')" 'no session during supervisor ownership'
rm -rf "$W/supervisor-lock"
run 0 run
delivered a

# An agent may return without a trustworthy journal row; it must never be relaunched.
setup broken-git a
run 5 run
assert_file "$W/state/01-a.session-active"
run 2 run
assert_eq 1 "$(sessions executor)" 'no replay of an uncertain agent session'

# Two independent executors genuinely overlap; the dependent row waits for integration.
setup parallel
printf '| 01 | specs/01-a.md | a | draft | — | — |\n| 02 | specs/02-b.md | b | draft | — | 01 |\n| 03 | specs/03-c.md | c | draft | — | — |\n' >>"$P/specs/SPEC_MASTER.md"
git -C "$P" commit -qam 'docs: parallel graph'
run 0 run --jobs 2
delivered a
delivered b
delivered c
assert_file "$LOG.wave.a"
assert_file "$LOG.wave.c"
assert_no_file "$W/parallel-batch"
assert_eq 3 "$(sessions executor)" 'one executor per slice'
[ "$(sessions reviewer)" -ge 4 ] || fail 'combined trunk was not reviewed'
git -C "$P" show main:specs/03-c/review.md | grep -Eq '^Combined-SHA: [0-9a-f]{40}$' || fail 'combined review not bound to SHA'

# Configuration errors.
setup config a
got=0
(cd "$P" && AGENTS_FW_AGENT_CMD=true bash .agents-fw/scripts/factory.sh run) >"$TEST_ROOT/out" 2>&1 || got=$?
assert_eq 2 "$got" 'the test command is required'
assert_file_contains "$TEST_ROOT/out" 'AGENTS_FW_TEST_CMD'
echo dirty >"$P/run-tests.sh"
run 2 run
assert_file "$factory"
assert_file_contains "$ROOT/framework/rules/autonomy.md" '**AUTO-8 MUST**'
assert_file_contains "$ROOT/framework/core.md" 'factory.sh'


# Provider pauses do not park slices, retry, publish partial commits or reset budgets.
setup provider-pause a
run 7 run --max 8
not_delivered a
assert_eq 1 "$(sessions executor)"
assert_no_file "$W/parked/01-a"
assert_no_file "$W/state/01-a.session-active"
assert_no_file "$W/lock"
assert_no_file "$W/clones/01-a/src/a"
assert_eq 75 "$(tail -n 1 "$W/journal.tsv" | cut -f 4)"
run 0 run --max 8
delivered a
assert_eq 2 "$(sessions executor)"


# Parallel worker pauses are collected without parking the row or leaving a lease.
setup parallel-provider-pause
printf '| 01 | specs/01-a.md | a | draft | — | — |\n| 02 | specs/02-b.md | b | draft | — | — |\n' >>"$P/specs/SPEC_MASTER.md"
git -C "$P" commit -qam 'docs: parallel provider graph'
run 7 run --max 8 --jobs 2
assert_eq 2 "$(sessions executor)"
not_delivered a
not_delivered b
assert_no_file "$W/parked/01-a"
assert_no_file "$W/parallel-batch"
assert_no_file "$W/lock"
assert_eq 1 "$(awk -F '\t' '$4==75 {n++} END {print n+0}' "$W/journal.tsv")"
run 0 run --max 8 --jobs 1
delivered a
delivered b

# Refusals from concurrent executor workers remain separate, complete records.
setup parallel-refusal
printf '| 01 | specs/01-a.md | a | draft | — | — |\n| 02 | specs/02-b.md | b | draft | — | — |\n' >>"$P/specs/SPEC_MASTER.md"
git -C "$P" commit -qam 'docs: parallel refusal graph'
run 0 run --jobs 2
delivered a
delivered b
assert_eq 2 "$(wc -l <"$W/state/.refusals.tsv" | tr -d ' ')"
assert_file_contains "$W/state/.refusals.tsv" $'01-a\texecutor\t1\tphase_not_finished\tretry\tnone'
assert_file_contains "$W/state/.refusals.tsv" $'02-b\texecutor\t1\tphase_not_finished\tretry\tnone'
