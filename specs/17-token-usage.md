---
id: 17-token-usage
status: in-progress
branch: feat/17-token-usage
tier: medium
locked_at: ""
locked_tests:
  - tests/test_usage.sh
  - tests/test_token_gauge.sh
  - tests/fixtures/transcript.jsonl
  - tests/test_hooks_install.sh
---

# 17 — Token usage per accepted sub-spec, token gauge and hard cap

Master: `specs/SPEC_MASTER.md` · Rules: SES-2, SES-6, CTX-9, CTX-10 · Spec v4.2: DD13
Evidence: `docs/design/harness-research.md` §3.4, §3.5

## Goal

Measure tokens, don't estimate them. Report billed tokens by class, because under prefix caching
the bill is mostly cache writes and reads. Trigger the handoff on context size, not only on tool
calls. Enforce a hard cap where a hook can actually block.

## Acceptance criteria

1. `framework/scripts/usage.sh [--field <name>] <transcript.jsonl>` sums `input_tokens`,
   `cache_creation_input_tokens`, `cache_read_input_tokens` and `output_tokens`.
   - It counts assistant lines only and deduplicates them by `message.id`, falling back to
     `requestId`.
   - It prints `messages`, the four classes, `billed_total` and `context`. `context` is the last
     message's input plus cache read plus cache creation.
   - `cost` appears only when `AGENTS_FW_PRICE="in,cache_write,cache_read,out"` (per million
     tokens) is set.
   - With no transcript, or a transcript without usage, every value is `unknown` and the exit
     code is 0. The transcript schema is undocumented, so parsing must be tolerant.
2. `ledger.sh seal` adds a `tokens:` section, built from the last `transcript_path` in the ledger.
3. `session-gauge.sh --hook` (PostToolUse) warns with `HANDOFF NOW` when the context reaches
   `AGENTS_FW_TOKEN_LIMIT` (default 100000). The tool-call limit stays as a fallback.
4. `session-gauge.sh --pre` (PreToolUse) exits 2 above the limit plus 20 %. It still allows the
   handoff to be written: Write/Edit under `docs/handoffs/`, and Bash running `new-handoff.sh`,
   `ledger.sh`, `phase.sh`, `gate.sh` or `git`.
5. `session-gauge.sh --stop` (Stop) exits 2 after a warning until a handoff newer than the warning
   exists. It returns 0 when `stop_hook_active` is true.
6. `init.sh install|update --hooks` creates `.claude/settings.json` from the example when it is
   absent, and never edits an existing one.
7. Rules: CTX-9 (stable prefix, append-only context, no removal of old observations), CTX-10
   (cost per accepted sub-spec), and an updated SES-2.

## Frame

### Create
`framework/scripts/usage.sh`.

### Modify
`framework/scripts/session-gauge.sh`, `framework/scripts/ledger.sh`, `init.sh`,
`adapters/claude/settings.example.json`, `framework/rules/context.md`, `framework/rules/session.md`,
`framework/core.md`, `docs/guide-utilisation.md`, `ARCHITECTURE.md`, `CHANGELOG.md`, `specs/SPEC_MASTER.md`.

### Forbidden
Model slugs and prices in `framework/` or `adapters/`, a raised budget, `tests/test_session_gauge.sh`.

## Tests
Locked: `tests/test_usage.sh`, `tests/test_token_gauge.sh`, `tests/fixtures/transcript.jsonl`,
`tests/test_hooks_install.sh`.
