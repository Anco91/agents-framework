---
id: 19-determinism-report
status: review
branch: feat/19-determinism-report
tier: medium
locked_at: 19aa920
locked_tests:
  - tests/test_run_report.sh
---

# 19 — Determinism report, conditional kickoff, pilot protocol

Master: `specs/SPEC_MASTER.md` · Rules: AUTO-4, CTX-10 · Spec v4.2: DD11–DD14
Evidence: `docs/design/harness-research.md` §3.1, §3.7, §4

## Goal

Measure determinism instead of assuming it. Over N runs of the same sub-spec, report:
- agreement on the final decision;
- agreement on the tool set and on the tool sequence;
- billed tokens per accepted run.

Skip the kickoff on `tier: small` slices. Ship a pilot protocol so v1.1 is compared with v1.0 on
real work before the 1.1.0 release.

## Acceptance criteria

1. `framework/scripts/run-report.sh <run-dir>...`:
   - verifies every session ledger and fails, naming the run, on a broken chain;
   - prints `runs`, `success` (final phase `done`), `decision_agreement`, `tool_set_agreement`,
     `tool_sequence_agreement` (share of runs equal to the most common value), and
     `billed_tokens_per_success` (all runs' billed tokens divided by the number of successes, or
     `unknown`);
   - prints one row per run.
2. AUTO-4: `tier: small` skips the three voices. The PM writes one `Decision:` line instead. The
   full kickoff stays for `medium` and after a routed blocker.
3. `docs/design/pilot-protocol.md` (French) covers baseline vs v1.1, N, which metrics and how to
   collect them, and the decision rule for the release.
4. Bash 3.2, no `jq`, no network.

## Frame

### Create
`framework/scripts/run-report.sh`, `docs/design/pilot-protocol.md`.

### Modify
`framework/rules/autonomy.md`, `framework/procedures/kickoff.md`, `docs/guide-utilisation.md`,
`ARCHITECTURE.md`, `CHANGELOG.md`, `specs/SPEC_MASTER.md`.

### Forbidden
`VERSION` (the release is a GIT-7 human gate after the pilot), budget raises.

## Tests
Locked: `tests/test_run_report.sh`.
