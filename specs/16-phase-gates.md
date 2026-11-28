---
id: 16-phase-gates
status: in-progress
branch: feat/16-phase-gates
tier: medium
locked_at: ""
locked_tests:
  - tests/test_phase.sh
  - tests/test_gate.sh
  - tests/test_frame_guard.sh
---

# 16 — Phase state machine and fail-closed gates

Master: `specs/SPEC_MASTER.md` · Rules: ROLE-2, ROLE-4, TEST-4, TEST-5, GIT-1 · Spec v4.2: DD11, DD12
Evidence: `docs/design/harness-research.md` §3.2, §3.3

## Goal

Phase changes are checked by code, not stated by the agent. A sub-spec moves through
`draft → framed → tests-locked → executing → review → done` (plus `blocked`). Each transition is
accepted only if its check passes, and is appended to a committed, hash-chained phase ledger. The
Frame is guaranteed by a block check on the git diff, which no Bash command can bypass. A PreToolUse
hook is only an early tripwire.

## Acceptance criteria

1. `framework/scripts/phase.sh` with subcommands:
   - `status <frame>`: the current phase. It is the last `to` in `docs/phases/<id>.jsonl`, or
     `draft` when there is no ledger.
   - `run-tests <frame> -- <cmd…>`: runs the command and records
     `{"agents_fw":"tests","exit":N,"head":"<sha>","clean":true|false}`. It exits with the
     command's code.
   - `advance <frame> <to>`: checks the transition, appends
     `{"agents_fw":"phase","from":…,"to":…,"head":…}` and rewrites the mirror `phase:` in the
     front matter. A rejected check exits 1. An illegal transition exits 2.
2. Transitions and their checks:
   - `draft→framed`: the Frame has a non-empty Create or Modify list and a Forbidden section.
   - `framed→tests-locked`: `test-lock.sh` passes. If `locked_tests` is not empty, the last
     tests event is red (TEST-4).
   - `tests-locked→executing`: records `base` = HEAD and writes `.agents-fw/.state/active-frame`.
   - `executing→review`: all of the following must hold.
     - The block check passes.
     - `test-lock.sh` passes.
     - The last tests event is green, at the current HEAD, on a clean tree.
     - `arch-check.sh` passes when `ARCHITECTURE.md` exists.
   - `review→done`: `review.md` next to the frame has a line `Verdict: approve`.
   - `review→executing`, `*→blocked` and `blocked→framed|executing` are also legal.
3. Block check (`phase.sh check-diff <frame>`): every path changed since `base` must be in
   Create or Modify, or be the frame itself, a file in its directory, `docs/handoffs/*`,
   `docs/runs/*` or `docs/phases/*`. Untracked files count as changed. A locked test that
   differs from `locked_at` fails.
4. `framework/scripts/gate.sh <frame> [--base <ref>]` (for project CI and an optional
   `commit-msg` hook) fails when any of these holds:
   - the phase ledger is broken;
   - the phase ledger is not append-only relative to `<base>`;
   - the `phase:` mirror differs from the ledger;
   - the block check fails;
   - `test-lock.sh` fails;
   - a commit in `<base>..HEAD` has neither `Spec:` nor `Track: fast`.
5. `framework/scripts/frame-guard.sh` (PreToolUse hook): when the active frame is `executing`,
   it exits 2 on Edit/Write/MultiEdit/NotebookEdit outside the allowed set, or on a locked test.
   Otherwise it exits 0 silently. It is documented as bypassable through Bash.
6. `ledger.sh` honours `AGENTS_FW_LEDGER_COMMIT=1`, which skips the `.gitignore`, so the phase
   ledger is committed.
7. Bash 3.2, no `jq`, no network.

## Frame

### Create
`framework/scripts/phase.sh`, `framework/scripts/gate.sh`, `framework/scripts/frame-guard.sh`.

### Modify
`framework/scripts/ledger.sh`, `framework/templates/FRAME.md` (`phase:` mirror),
`framework/rules/workflow.md`, `framework/rules/roles.md`, `framework/rules/testing.md`,
`framework/procedures/execute.md`, `framework/procedures/openspec-flow.md`,
`adapters/claude/agents/agents-fw-executor.md`, `adapters/claude/agents/agents-fw-executor-small.md`,
`adapters/claude/settings.example.json`, `docs/guide-utilisation.md`, `ARCHITECTURE.md`,
`CHANGELOG.md`, `specs/SPEC_MASTER.md`.

### Forbidden
SPEC_MASTER status vocabulary (relay reads it), `relay.sh`, `tests/test_relay.sh`, budget raises.

## Tests
Locked: `tests/test_phase.sh`, `tests/test_gate.sh`, `tests/test_frame_guard.sh`.
