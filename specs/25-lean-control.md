---
id: 25-lean-control
status: done
branch: feat/25-lean-control
tier: small
locked_at: 9624d4baa1cb2b54a08efb9e51af12bd1988f6f3
locked_tests:
  - tests/test_lean.sh
---

# 25 — Lean control plane: one-call phase steps, init update tolerates the adopt backup

Master: `specs/SPEC_MASTER.md` · Rules: WF-10, GIT-1 · Evidence: `docs/design/pilot-v1.1.md`

## Goal

Pilot 2 showed v1.1 costs 1.48× v1.0 per success, mostly from extra round trips (about 13 Bash
calls against 7), and 2 of 5 runs forgot the `Spec:` trailer. Fewer, fuller calls cut the turns.
Separately, `init.sh update` refused any project whose tracked `.agents-fw/backup/` (from `adopt`)
holds symlinks, such as mbongo.

## Acceptance criteria

1. `phase.sh commit <frame> <message>` stages everything and commits with the `Spec: <frame>`
   trailer appended.
2. `phase.sh finish <frame> -- <command...>` refuses a dirty tree (exit 1), runs the tests
   (recorded), and on green advances to `review` in the same call; on red it exits 1 and the
   phase stays `executing`.
3. `phase.sh block <frame> <reason>` advances to `blocked` and records the reason in the ledger.
4. `init.sh update` no longer refuses symlinks under `.agents-fw/backup/`; symlinks elsewhere in
   `.agents-fw` are still refused.
5. `procedures/execute.md` uses the one-call steps (≤ 80 lines).
