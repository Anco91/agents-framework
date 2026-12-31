# Architecture — agents-framework

Rules: CTX-1..4, ARCH-*, LIB-3. Read this before any search. Keep it true in the same commit as the code.
Checked by `bash framework/scripts/arch-check.sh ARCHITECTURE.md`.

## Stack

- Bash 3.2+ / POSIX sh; no `jq`, no associative arrays, no interactive prompt.
- `sha256sum` with a `shasum -a 256` fallback; no network access at runtime.
- GitHub Actions on Ubuntu and macOS; `shellcheck` for lint.
- Behaviour tests: shell scripts that install into a temporary project and assert the resulting state.

## Module map

- `framework/core.md` — managed block injected into a project's `AGENTS.md`.
- `framework/rules/` — WF, ROLE, SES, TEST, CTX, GIT rules.
- `framework/standards/` — ARCH, BE, FE, LIB, TypeScript, Python, plus reference code.
- `framework/procedures/` — Advisor/Executor/Reviewer step-by-step guides.
- `framework/templates/` — `ARCHITECTURE.md`, `SPEC_MASTER.md`, `SUB_SPEC.md`, `HANDOFF.md`, `PR.md`.
- `framework/scripts/` — enforcement gates and generators used by projects and by this repository.
- `adapters/` — per-host files for Claude, Kilo, Aider and generated skills.
- `init.sh` — `install`, `update` and `hosts` entry point.
- `tests/` — behavioural tests for every script and for the installer.

## Declared folders

- `framework/scripts/`

## Reuse registry

| Path | Kind | Purpose |
|---|---|---|
| `framework/scripts/arch-check.sh` | file | Registry and declared-folder gate |
| `framework/scripts/lint-docs.sh` | file | Line budgets, rule IDs, links, handoff block |
| `framework/scripts/new-handoff.sh` | file | Handoff file generator |
| `framework/scripts/test-lock.sh` | file | Locked-test integrity gate |
| `framework/scripts/ledger.sh` | file | Hash-chained event ledger from host hooks; verify, seal, `Run:` trailer |
| `framework/scripts/phase.sh` | file | Phase state machine: checked transitions, `run-tests`, `check-diff`, phase ledger |
| `framework/scripts/gate.sh` | file | Fail-closed CI gate: phase ledger, mirror, block check, test lock, trailers |
| `framework/scripts/frame-guard.sh` | file | PreToolUse tripwire: blocks Edit/Write outside the Frame while executing |
| `framework/scripts/usage.sh` | file | Token usage by class from a host transcript; context size; optional cost |
| `framework/scripts/holdout.sh` | file | Held-out tests outside the tree: seal digest, run, publish at review |
| `framework/scripts/run-report.sh` | file | Determinism over N runs: decision, tool-set and tool-sequence agreement, tokens per success |
| `framework/scripts/relay.sh` | file | Headless next-session loop from the latest handoff |
| `framework/scripts/session-gauge.sh` | file | SES-2 gauge: context tokens (tool calls as fallback); PreToolUse hard cap; Stop guard |
| `framework/scripts/agent-run.sh` | file | Host CLI adapter; explicit Codex auth and provider pause |
| `framework/scripts/agent-container.sh` | file | Containerized agent command isolation |
| `framework/scripts/design-gate.sh` | file | Approved design seal |
| `framework/scripts/dependencies.sh` | file | Dependency graph validation and scheduling |
| `framework/scripts/factory.sh` | file | Deterministic factory coordinator, delivery and provider pause |
| `framework/scripts/factory-supervisor.sh` | file | Bounded crash-aware supervisor |
| `framework/scripts/factory-budget.sh` | file | Persistent session, time and cost budget |
| `framework/scripts/benchmark.sh` | file | Isolated model benchmark and ranking |
| `framework/scripts/publish-github.sh` | file | GitHub publication and CI gate |
| `framework/scripts/parallel-plan.sh` | file | Independent executor plan |
| `framework/scripts/parallel-leases.sh` | file | Durable parallel worker reservations |
| `init.sh` | file | Installer and updater |
| `framework/core.md` | file | Managed project block |
| `framework/templates/` | folder | Project document templates |

## Libraries

| Need | Library |
|---|---|
| Shell lint | `shellcheck` |
| Hashing | `sha256sum` / `shasum` |
| CI | GitHub Actions |

## Decisions

| Date | Decision | Reason |
|---|---|---|
| 2026-11-23 | This repository runs its own scripts from `framework/scripts/` and does not vendor a generated `.agents-fw/` copy | The framework directory is the source of truth; a second copy would drift |
| 2026-11-23 | Self-hosted sub-specs live under `specs/`; handoffs under `docs/handoffs/` | Dogfood the workflow described in the framework |
| 2026-11-24 | `init.sh adopt` moves existing agent rules to `.agents-fw/backup/<timestamp>/`, never deletes, never touches `settings.json`, `.mcp.json` or `~/.claude` | Adoption must be reversible with plain `mv`; user config is not ours to edit |
| 2026-11-24 | Claude permission and MCP examples are shipped under `.agents-fw/adapters/claude/`; the framework never merges them into user config | `settings.json` and `.mcp.json` belong to the user; merging needs a human gate (GIT-7) |
| 2026-11-24 | Sub-spec 08 (changes log) is dropped; OpenSpec coexistence (09) is documentation only | The Decisions table is already the changes log and `arch-check.sh` already enforces the registry; the installer never touches `openspec/` and never calls `npx` |
| 2026-11-24 | OpenSpec is the default spec workflow (10); supersedes 09 "documentation only". Sub-spec = OpenSpec change + `frame.md`; `init.sh` still never touches `openspec/` or calls `npx` | The human asked for OpenSpec by default; the agent runs `openspec init`, the installer stays offline and idempotent |
| 2026-11-24 | A PM role decides in place of the human (AUTO-1..6); human gates stay exactly the GIT-7 list | The human asked for an autonomous team; they nearly always took the recommended option |
| 2026-11-24 | A running session cannot restart itself; continuation is an outer `relay.sh` loop started by the human, host command from `AGENTS_FW_RELAY_CMD` | No host exposes a safe self-reset; a bypass-permissions default is forbidden |
| 2026-12-31 | Codex auth mode explicitly selected; quota pause never triggers provider fallback | Keep subscription and API billing separate |
