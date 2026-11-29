---
id: 24-enforce-control
status: done
branch: feat/24-enforce-control
tier: small
locked_at: f75bd9bd79c2e19b5526162662de0219f3f19348
locked_tests:
  - tests/test_enforce.sh
---

# 24 — Pilot fixes: session gauge relative to the starting context, phase nudge at stop

Master: `specs/SPEC_MASTER.md` · Rules: SES-2, WF-10 · Evidence: `docs/design/pilot-v1.1.md`

## Goal

The pilot showed two defects: with the default 100 000-token limit a run stopped itself at a
starting context of about 80 000 tokens (false handoff), and a model that finishes without ever
calling `phase.sh` leaves the Frame in `executing`.

## Acceptance criteria

1. `session-gauge.sh`, with `AGENTS_FW_TOKEN_LIMIT` unset, warns and caps on the **growth** of the
   context since the session's first reading (`AGENTS_FW_TOKEN_GROWTH`, default 100000), kept in
   the state dir. An explicit `AGENTS_FW_TOKEN_LIMIT` stays an absolute limit (unchanged).
2. `frame-guard.sh --stop` exits 2 once, with a message naming `phase.sh` run-tests and advance
   `review`, when the active frame is `executing`; it exits 0 with `stop_hook_active`, in any other
   phase, or with no active frame.
3. `settings.example.json` runs `frame-guard.sh --stop` on Stop.
