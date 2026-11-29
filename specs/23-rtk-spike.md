---
id: 23-rtk-spike
status: review
branch: docs/23-rtk-spike
tier: small
---

# 23 — RTK spike (static phase)

Master: `specs/SPEC_MASTER.md` · Rules: SKL-6, CTX-10

## Goal

Decide whether RTK enters the host skills registry. Static phase done: code read, checksum,
output-size and failure-fidelity measures. Session phase (arm C of the row 19 pilot) is pending.

## Acceptance criteria

1. Hook and telemetry read before any execution; edition and license checked.
2. Binary verified against the release checksum and installed outside the user config.
3. Output sizes measured on real commands; test failures keep their detail and exit code.
4. SKL-6 added as experimental with limits; results in `docs/design/rtk-spike.md`.
