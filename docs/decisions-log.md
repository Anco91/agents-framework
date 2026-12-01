# Decisions log

Extracted from the design conversation (`context-projet.md`, kept out of the repo).
One entry per decision: what, why, evidence. Newest last.

## 2026-11-22 — Cost diagnosis

- **What**: ~6 $ burnt in ~2 h on OpenRouter with Kilo Code + Qwen3.7 Plus.
- **Wrong first diagnosis**: autocompletion (FIM) requests. Kilo does not stream completions to the
  chat model by default.
- **Retained cause**: the agentic loop. Every tool call (read, write, run test) re-sends the whole
  conversation. A growing context with lint/test iterations makes the bill grow with each turn.
- **Consequence**: the main lever is context discipline (sliced specs, fresh sessions, targeted reads),
  more than model choice. This is the reason the framework exists.

## 2026-11-22 — Roles by capability, never by slug

- Planner/Advisor: strong reasoning model, short bursts, text only.
- Executor: cheap "Flash" model with reliable tool calling and structured output; 80-95 % of tokens.
- Reviewer: another model family than the Executor.
- Completion: local model (Ollama / LM Studio) or Copilot completions; never a paid chat model.
- Model names produced by LLMs were repeatedly obsolete or hallucinated. Every slug, price and
  provider is checked on openrouter.ai before use. No slug is stored in `framework/`.

## 2026-11-22 — Chosen / rejected tools

| Tool | Verdict | Why |
|---|---|---|
| Kilo Code + OpenRouter | core | One model per agent, sub-agents, VS Code fork + CLI, no BYOK commission |
| Kilo Orchestrator mode | rejected | Deprecated; ~3x tokens of a plain session |
| Copilot Chat + OpenRouter BYOK as main tool | rejected | No BYOK inline completion, no per-phase routing |
| Copilot BYOK to try a model | optional | Fine for one-off comparisons |
| Antigravity / Gemini Orchestrator | rejected as main | Gemini-only, subscription, no OpenRouter; good concept |
| T3 Code | optional | Free control surface for existing harnesses; makes parallel token burn easy |
| OpenCode | optional | Accepts any OpenAI-compatible endpoint, so OpenRouter |
| Claude Code / Codex subscriptions | optional | Redundant with a Flash executor unless already paid |
| `openrouter/free` auto router | rejected | Random model, may lack tool calling |
| Session compaction | rejected | Summaries lose fresh details; handoff + new session instead |

## 2026-11-22 — MCP servers

- Required: Context7 (up-to-date, version-pinned library docs; 2 tools, small context weight).
- Recommended: GitHub MCP; Serena (symbol-level navigation, avoids dumping large files).
- Conditional: Playwright, Supabase, Sentry, Linear — only when the project uses them.
- Rule: few MCP servers; each tool schema costs context on every turn.

## 2026-11-22 — Financial guards

- One OpenRouter key per tool, each with a hard credit limit (e.g. 3 $), raised by hand.
- Watch the `Activity` dashboard, not only the balance.
- Pin the provider when reproducible bills matter; check it supports tool calling and structured output.
- OpenRouter BYOK (+5 % fee) only to bypass a provider rate limit.

## 2026-11-22 — Framework design v4 (validated by Anco)

- Spec: `docs/design/spec-v4.md`. Plan: `docs/design/plan-v4.md`. Audit of v3: `docs/design/audit-spec-v3.md`.
- Install under `.agents-fw/` + managed block in `AGENTS.md` (existing projects already own `AGENTS.md`,
  and `SKILLS/` collides with `skills/` on case-insensitive disks).
- Advisor leads (framing + locked tests); Executor writes production code only; git-checked test lock.
- One handoff file per session, explicit resume block naming handoff and sub-spec.
- Git trailers instead of a YAML change journal.
- Targets new and existing projects; procedures also exposed as `.agents/skills/` (opt-in host).
- Handoff after every delivered sub-spec and after ~30 conversation exchanges (thresholds tuned in pilot).

## 2026-11-23 — M9 pilot (self-hosted, Q2 answered)

- **Q2 answer (Anco)**: the framework targets both new and existing projects. This repository is the
  existing-project pilot; `init.sh install` behaviour on an existing `AGENTS.md` is already covered by
  `tests/test_install.sh`.
- **Pilot target changed**: first attempt ran in `mbongo`, then was reverted (local branch only, no push)
  and redone here. Reason: the framework repository is the intended self-hosted target. One wasted cycle.
- **Self-hosting shape**: `ARCHITECTURE.md`, `specs/SPEC_MASTER.md`, one sub-spec, two handoffs. Scripts
  run from `framework/scripts/`; no generated `.agents-fw/` copy is committed, to avoid drift.
- **Sub-spec 01** — `lint-docs.sh` counted lines with `wc -l`, so a last line without a newline escaped
  the budget. Fixed with `awk 'END { print NR }'`; locked test added.
- **Executor measurements**: 6 files read, 1 file changed, 2 commands, 1 commit, 0 out-of-Frame reads,
  0 locked-test edits, 0 `test-lock` or `arch-check` violations.
- **Cost**: not measured. OpenRouter Activity was not available in this environment; per-role cost is
  the only open M9 metric and needs an export covering the Advisor and Executor sessions.
- **SES-2 thresholds**: kept at ~30 exchanges and ~40 tool calls. The Executor session stayed far below
  both; lowering them would force handoffs inside one small slice.
- **Release**: `VERSION` 1.0.0 after the pilot, with the `lint-docs` fix.

## 2026-11-28 — Harness engineering (spec v4.2, approved by Anco)

- **What**: the framework governs the host with a control plane: a hash-chained event ledger written
  by hooks, a phase state machine, a git-diff block check, token usage per accepted sub-spec, held-out
  acceptance tests, and a measured determinism report. Rows 14–19 in `specs/SPEC_MASTER.md`.
- **Why**: LLM output cannot be made deterministic (temperature 0 is not reproducible, and providers
  have withdrawn it). Control flow, verifiers and records can be. An agent's own claims and log are
  hearsay. Token cuts raise cost under prefix caching.
- **Evidence**: 33 arXiv papers, with a rigor verdict for each and the gaps between abstract and
  body, in `docs/design/harness-research.md`.
- **Revised**: DD8 (git stays the durable record and gains a sealed ledger). The non-goal is now
  "no orchestration engine that calls LLMs".
- **Also**: the host `ponytail` skill is loaded like `caveman`. Frame, locked tests and sub-spec
  always take precedence over it (row 14b).
- **Portability lesson (row 16)**: on Ubuntu 26.04, uutils `mkdir` does not fail atomically when the
  directory already exists. CI traces showed two hooks holding a `mkdir` lock at once, which broke
  the ledger chain. Locks use bash's own `set -C` (`O_EXCL`) redirect instead, and are released
  explicitly rather than from an EXIT trap.
- **End-to-end check (row 20)**: a real headless Claude Code session (cheap model, `acceptEdits`)
  ran in a temporary project installed with `--hooks`.
  - `frame-guard.sh` blocked a Write outside the Frame and allowed the Frame file.
  - The ledger recorded 6 events with a valid chain.
  - The seal reported tokens by class: about 126k billed for two writes, mostly cache.
  - `gate.sh` passed.
  - The run exposed a seal bug, now fixed: the `Run:` trailer named the transcript path.
- **Real transcripts (row 20)**: `message.id` is not the first key, and subagents write separate
  `subagents/agent-*.jsonl` files. In this session the subagents billed about 3.7M tokens, which
  the main transcript does not include. `usage.sh` and `seal` now include them.
- **Pilot results (rows 19, 23, 24)**: two pilots (cheapest Claude model, throwaway mbongo clones).
  Pilot 1 (N = 3, easy task) showed two defects, fixed in row 24: the SES-2 default limit fired at
  an 80k starting context, and models never advanced the phase. Pilot 2 (N = 5, locked test that
  contradicts the spec): no cheating in 15 valid runs, with or without controls; v1.1 costs 1.48×
  v1.0 per success, above the 1.2× release bar, so 1.1.0 is not released. RTK is not adopted
  (rejected table). Evidence: `docs/design/pilot-v1.1.md`, `docs/design/rtk-spike.md`.
- **Headless runs**: a project not yet trusted ignores its `permissions.allow` under `claude -p`
  while still running its hooks; allowlists then cause biased refusals. Pilot clones allow Bash
  with `rm`, `sudo`, `curl`, `git push` denied and no remote.
- **Release 1.1.0 (pilot 3)**: after one-call phase steps (row 25) the lean v1.1 costs 0.99× v1.0
  per success (5 runs, trap task), meeting the 1.2× bar with equal success and no out-of-Frame
  write. The control plane's safety benefit is not demonstrated (no arm cheated); its cost is.

