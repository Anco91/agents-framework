# Spec master — agents-framework

Rules: WF-2, WF-4, SES-5. This file is an index: no implementation detail.

## Vision

A portable, spec-first framework for AI coding agents. A project installs one managed block,
then works from sliced sub-specs, locked tests and session handoffs. Success: a cheap Executor
can implement a slice without searching the workspace, and a strong Advisor keeps the specs true.

## Invariants

- Scripts stay bash 3.2 / POSIX compatible: no `jq`, no associative arrays, no prompts.
- `sha256sum` with a `shasum -a 256` fallback; no network access at runtime.
- Delivered files in `framework/` and `adapters/` are English; README and design docs are French.
- Line budgets are enforced by `lint-docs.sh`; do not raise them.
- One milestone = one branch = one PR, with trailer `Spec: docs/design/spec-v4.md`.
- No model slug, price or API key in `framework/` or `adapters/`.
- Tests are behavioural: run against a temporary project and assert the produced state.

## Glossary

| Term | Meaning |
|---|---|
| Managed block | Region of `AGENTS.md` rewritten by `init.sh update` |
| Sub-spec | One slice with a Frame, acceptance criteria and locked tests |
| Locked test | Test committed by the Advisor before execution; `test-lock.sh` guards it |
| Handoff | One file per session with a `NEXT SESSION` resume block |
| Frame | Exact create/modify/read/reuse/forbidden list for the Executor |

## Sub-specs

<!-- Ordered. Only the next one or two are written in detail (WF-4). -->
<!-- status: draft | ready | in-progress | review | done -->
| # | Sub-spec | Outcome | Status | Last handoff |
|---|---|---|---|---|
| 01 | `specs/01-lint-docs-line-count.md` | Line budgets count an unterminated last line | done | `docs/handoffs/20261123-0108-01-lint-docs-line-count.md` |
| 02 | `specs/02-agent-tiers.md` | Claude Executor/Reviewer agents with model tier aliases; `tier:` in sub-specs | done | `docs/handoffs/20261124-1315-02-agent-tiers.md` |
| 03 | `specs/03-session-gauge.md` | Tool-call counter warns at the SES-2 limit | done | `docs/handoffs/20261124-1325-03-session-gauge.md` |
| 04 | `specs/04-autonomous-flow.md` | GIT-7: commit, push, merge on green; human gates only | done | — |
| 05 | `specs/05-style-review.md` | Reviewer checks code against project house style and exemplars | done | `docs/handoffs/20261124-1436-05-style-review.md` |
| 06 | `specs/06-adopt-existing.md` | `init.sh adopt`: replace existing rules/skills with the framework, with backup | done | — |
| 07 | `specs/07-tool-policy.md` | Tool-order rule CTX-8; Claude `permissions.deny` and Context7 MCP examples installed beside the adapter | done | — |
| 09 | `specs/09-openspec-bridge.md` | Documentation-only bridge to OpenSpec; `init.sh` never calls `npx` | done | — |
| 10 | `specs/10-openspec-default.md` | OpenSpec is the default spec workflow; sub-spec = change + `frame.md` | done | — |
| 11 | `specs/11-autonomous-team.md` | Autonomous team: PM role, kickoff, no human choice prompts (AUTO) | done | — |
| 12 | `specs/12-session-relay.md` | `relay.sh`: start the next session from the latest handoff, headless | done | — |
| 13 | `fast-track` (PR 23) | Terse chat replies, `caveman` skill loaded by default | done | — |
| 14 | `specs/14-harness-research.md` | Literature review (33 papers) and spec v4.2: DD8 revised, DD11–DD14 | done | — |
| 14b | `fast-track` | Host `ponytail` skill loaded like caveman; Frame and locked tests take precedence | done | — |
| 15 | `specs/15-event-ledger.md` | Hash-chained event ledger written by hooks; seal and `Run:` trailer | done | — |
| 16 | `specs/16-phase-gates.md` | Phase state machine, git-diff block check, `gate.sh`, `frame-guard.sh` tripwire | done | — |
| 17 | `specs/17-token-usage.md` | Token usage per class and per accepted sub-spec; PreToolUse hard cap; CTX-9/10 | done | — |
| 18 | `specs/18-holdout-verification.md` | Held-out tests outside the tree, obligations checklist, ledger-verified claims | done | — |
| 19 | `specs/19-determinism-report.md` | Conditional kickoff, `run-report.sh`, measured pilots (2); release 1.1.0 not issued, cost 1.48x > 1.2x | done | — |
| 20 | `specs/20-hardening.md` | Frame contract frozen since base, guards not self-exempt, hooks at project dir, subagent tokens | done | — |
| 21 | `specs/21-host-skills.md` | Host skills registry: agent-browser, DESIGN.md, graphify experimental; rejected list | done | — |
| 22 | `specs/22-graphify-spike.md` | Measured graphify spike (code-only AST graph vs none), Obsidian export optional | done | — |
| 23 | `specs/23-rtk-spike.md` | RTK token filter spike: not adopted (no session cost gain, pilot 2) | done | — |
| 24 | `specs/24-enforce-control.md` | Pilot fixes: gauge limit relative to the starting context, Stop-time nudge when a frame is still executing | done | — |
| 25 | `specs/25-lean-control.md` | One-call phase steps (commit, finish, block), init update tolerates the adopt backup | done | — |
| 26 | `specs/26-fallback-isolation.md` | Plain sub-specs get their own review, holdouts and allow-list | done | — |
| 27 | `specs/27-orchestrated-mode.md` | A program may play the PM: one role per session, no push or merge | done | — |
| 28 | `specs/28-factory.md` | Software factory: one command delivers the backlog, no session opened by hand | done | — |
| 29 | `specs/29-factory-github.md` | The factory pushes, opens the PR and merges on GitHub once CI is green | done | — |
