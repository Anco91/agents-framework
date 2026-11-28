---
id: 15-event-ledger
status: in-progress
branch: feat/15-event-ledger
tier: medium
locked_at: ""
locked_tests:
  - tests/test_ledger.sh
---

# 15 — Event ledger

Master: `specs/SPEC_MASTER.md` · Rules: GIT-1, DD8 (spec v4.2) · Evidence: `docs/design/harness-research.md` §3.3

## Goal

Hooks write what happened, not the model. Every host hook event is appended to a per-session JSONL
ledger. Each line carries the sha256 of the line before it, so a changed, removed or reordered line
breaks the chain. A seal writes a small committed summary and prints the `Run:` trailer that anchors
the ledger head in git.

## Acceptance criteria

1. `framework/scripts/ledger.sh hook` reads the hook JSON on stdin and appends one line to
   `<runs>/<session_id>.jsonl` (`<runs>` = `AGENTS_FW_RUNS_DIR`, default `.agents-fw/runs`).
   The line is `{"seq":N,"ts":"<UTC>","prev":"<sha256 of previous line or 64 zeros>","ev":<payload>}`.
   The payload is minified to one line. A payload larger than `AGENTS_FW_LEDGER_MAX` bytes
   (default 65536) is replaced by `{"truncated":true,"bytes":B,"sha256":"…"}`, with
   `hook_event_name` and `tool_name` kept when present. A payload that is not a JSON object is
   stored as a JSON string. A missing or unsafe `session_id` gives `default`.
2. `ledger.sh append <session> <json-object>` appends a framework event (used by later rows).
3. Concurrent appends are serialized by a `mkdir` lock, so N parallel hooks give N chained lines.
4. `ledger.sh verify <session>` exits 0 and prints `OK <n> <head>` for an intact chain. Otherwise it
   exits 1 and names the first broken `seq`.
5. `ledger.sh head <session>` prints the head sha. `ledger.sh seal <session>` verifies, writes
   `<seal>/<session>.summary` (`AGENTS_FW_SEAL_DIR`, default `docs/runs`) with events, head, first
   and last ts, and counts per hook event and tool. It then prints `Run: <session>@<head12>`.
6. The runs directory gets a `.gitignore` containing `*`, so raw payloads (prompts, code) are never
   committed. Symlinked runs or seal directories are refused.
7. Hook mode never blocks the host: any error goes to stderr with exit 1, never exit 2.
8. Bash 3.2, no `jq`, no network. `sha256sum` with a `shasum -a 256` fallback.

## Frame

### Create
`framework/scripts/ledger.sh`.

### Modify
`framework/rules/git.md` (intro line, GIT-1 `Run:` trailer), `adapters/claude/settings.example.json`
(ledger hooks), `tests/test_tool_policy.sh` (no change expected), `docs/guide-utilisation.md`,
`ARCHITECTURE.md` (registry row), `CHANGELOG.md`, `specs/SPEC_MASTER.md`.

### Reuse
Session-id parsing from `session-gauge.sh`; symlink refusal from `new-handoff.sh`; sha fallback from
`test-lock.sh`.

### Forbidden
`init.sh` (hook installation is row 16), any budget raise, network calls.

## Tests
Locked: `tests/test_ledger.sh`.
