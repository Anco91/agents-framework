---
id: 20-hardening
status: in-progress
branch: feat/20-hardening
tier: medium
locked_at: ""
locked_tests:
  - tests/test_hardening.sh
  - tests/fixtures/subagent.jsonl
---

# 20 — Hardening the control plane

Master: `specs/SPEC_MASTER.md` · Rules: WF-10, ROLE-2, TEST-9, CTX-10 · Spec v4.2: DD11–DD14
Evidence: review of rows 15–19, real transcripts of this repository, Claude Code hook docs

## Goal

Close the holes the review of rows 16 to 18 found:
- The Executor could widen its own Frame, re-lock its tests or drop obligations by editing
  `frame.md`, because the guards read the Frame at HEAD.
- The guards exempted all of `.agents-fw/`, including their own scripts.
- Hooks used relative paths.
- `usage.sh` missed subagent transcripts and assumed `id` was the first key of `message`.

## Acceptance criteria

1. Frame contract: `phase.sh check-diff` and `gate.sh` compare the contract at the executing
   `base` (`git show base:frame`) with HEAD, and fail with `Frame contract changed` when it
   differs. The contract is the Create/Modify paths, `locked_tests`, `locked_at`, `holdout_sha`
   and the Obligations.
2. Only `.agents-fw/.state/`, `.agents-fw/runs/` and `.agents-fw/holdout/` are exempt from the
   block check. `gate.sh` checks every `.agents-fw/` entry of `.agents-fw/MANIFEST` against its
   hash and fails with `MANIFEST`.
3. Hook entry points (`ledger.sh hook`, `frame-guard.sh`, `session-gauge.sh` with a mode) `cd`
   to `$CLAUDE_PROJECT_DIR` when it is set. The examples call
   `"$CLAUDE_PROJECT_DIR"/.agents-fw/scripts/…`.
4. `usage.sh <transcript>...`:
   - takes the first `"id":"msg_…"` of an assistant line as the message id;
   - sums several transcripts, deduplicating across them;
   - takes `context` from the first transcript.

   `ledger.sh seal` adds `<transcript without .jsonl>/subagents/*.jsonl` and every
   `agent_transcript_path` from the ledger. The settings example logs `SubagentStop`.
5. Documentation:
   - `tests` and `holdout` events are claims written by scripts the agent can call. CI must re-run
     the locked tests and the published holdouts (TEST-9, WF-10, guide).
   - The CI gate runs from the base revision.
   - Holdouts are "untracked, absent from git and the diff".

## Frame

### Modify
`framework/scripts/phase.sh`, `framework/scripts/gate.sh`, `framework/scripts/ledger.sh`,
`framework/scripts/usage.sh`, `framework/scripts/frame-guard.sh`, `framework/scripts/session-gauge.sh`,
`adapters/claude/settings.example.json`, `adapters/claude/agents/agents-fw-executor.md`,
`adapters/claude/agents/agents-fw-executor-small.md`, `framework/rules/testing.md`,
`framework/rules/workflow.md`, `docs/guide-utilisation.md`, `CHANGELOG.md`, `specs/SPEC_MASTER.md`.

### Forbidden
Earlier locked tests, budget raises, network.

## Tests
Locked: `tests/test_hardening.sh`, `tests/fixtures/subagent.jsonl`.
