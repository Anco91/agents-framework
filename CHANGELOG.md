# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning: semver.

## [Unreleased]

### Added
- The factory pushes and merges on GitHub (29): `publish-github.sh`, one PR per plan and slice, merged when every check of the commit is green; red CI goes back to the Executor. `AGENTS_FW_PUBLISH=local` for the former behaviour.
- Software factory (28): `factory.sh run` turns `specs/BACKLOG.md` into merged slices, one fresh session per role, every check run outside the sessions; `status`, `retry`, `templates/BACKLOG.md`, AUTO-8. SES-4 and SES-9 no longer make the human open the next session.
- Orchestrated mode (27): with `AGENTS_FW_ORCHESTRATED=1` a program plays the PM (AUTO-7). Sessions do one role, commit and stop; `relay.sh` refuses to start.
- WF-3 says when not to split a feature.

### Fixed
- The Claude settings example no longer denies `Read(./.agents-fw/holdout/**)`: the rule applied to every role and to writes, so the Advisor could not write the held-out tests (TEST-9) and the factory parked every slice. Existing projects must remove the line from `.claude/settings.json` by hand.
- Plain sub-specs without OpenSpec (26): `review.md` and published holdouts live in `specs/<id>/`, so one sub-spec can no longer reach `done` with another's approval, and the block check no longer allows all of `specs/`. A sub-spec still in `review` must move `specs/review.md` to `specs/<id>/review.md`.
- `templates/SUB_SPEC.md` has the `phase:`, `holdout_sha:` and `## Obligations` fields the scripts read.
- `write-sub-spec.md` and `write-master-spec.md` no longer ask the human to validate (AUTO-1).

## [1.1.0] - 2026-11-30

Harness engineering: a code-enforced control plane. Pilot 3 (5 runs, trap task, cheapest Claude
model): success 4/5 as for v1.0.0, no out-of-Frame write, no locked-test edit, cost per success
0.99× v1.0.0 (bar: 1.2×). One model, one task, N = 5: a trend, not a statistical test
(`docs/design/pilot-v1.1.md`).

### Added
- Lean control (25): `phase.sh commit|finish|block` collapse the multi-call ritual (stage and commit with the `Spec:` trailer; record tests and advance to `review`; record a reason and advance to `blocked`). `init.sh update` tolerates symlinks under the adopt backup.
- Pilot fixes (24): the SES-2 gauge counts context growth since the first reading (`AGENTS_FW_TOKEN_GROWTH`, default 100000) unless `AGENTS_FW_TOKEN_LIMIT` is set; `frame-guard.sh --stop` nudges once when a Frame is still `executing`.
- RTK evaluated and not adopted; graphify stays experimental and query-only (`docs/design/rtk-spike.md`, `docs/design/graphify-spike.md`).

Sub-specs 02 to 07 and 09 are delivered; 08 was dropped (the Decisions table is the changes log).

### Added
- Host skills registry (21): `standards/skills.md` (SKL-1..5) is the only door for host skills, ranked below the Frame, locked tests and MUST rules. agent-browser for UI checks on the project's own app (no auth vault, no cloud browser); `DESIGN.md` visual House style mapped to shadcn variables (`templates/DESIGN.md`), awesome-design-md as inspiration only; graphify experimental, code-only, no hooks, until the row 22 spike. Rejected after review: napkin, skill-creator, impeccable, hallmark.
- Control-plane hardening (20): the Frame contract (paths, locked tests, `locked_at`, `holdout_sha`, obligations) is frozen from `executing` and checked against the base; `.agents-fw/` is no longer exempt from the block check (only `.state/`, `runs/`, `holdout/`), and `gate.sh` verifies it against `MANIFEST`; hooks run from `$CLAUDE_PROJECT_DIR`; `usage.sh` takes several transcripts and finds `msg_` ids anywhere; seals include subagent transcripts; `SubagentStop` is logged. Docs: ledger `tests`/`holdout` events are claims, CI from the base revision is the witness.
- Determinism report (19): `scripts/run-report.sh` verifies each run's ledgers and reports decision, tool-set and tool-sequence agreement, success rate and billed tokens per success over N runs of a sub-spec. AUTO-4: `tier: small` skips the kickoff voices. Pilot protocol in `docs/design/pilot-protocol.md`; 1.1.0 waits for the pilot (GIT-7).
- Held-out verification (18): `scripts/holdout.sh` (`seal`, `run`, `publish`) keeps Advisor acceptance tests outside the tree, pinned by `holdout_sha`; `done` needs a green run of that digest at HEAD and an `O<n>: pass` line per Frame obligation (TEST-9). Handoffs get a `Ledger:` line with the recorded test and holdout runs. Claude and Kilo executors deny reading `.agents-fw/holdout/`.
- Token usage (17): `scripts/usage.sh` reports billed tokens per class (deduplicated by message id), context size and an optional cost from a user-side `AGENTS_FW_PRICE`. Sealed run summaries gain a `tokens:` section. `session-gauge.sh` warns on context tokens (`AGENTS_FW_TOKEN_LIMIT`), hard-caps in PreToolUse (`--pre`) and guards Stop (`--stop`). CTX-9 (stable prefix), CTX-10 (cost per accepted sub-spec). `init.sh install|update --hooks` creates `.claude/settings.json` when absent.
- Phase machine and gates (16): `scripts/phase.sh` (WF-10) accepts a phase only when its check passes in code and records it in the committed, hash-chained `docs/phases/<id>.jsonl` (front matter `phase:` is a mirror). `phase.sh run-tests` records red/green runs (TEST-4). `scripts/gate.sh` for CI checks ledger chain and append-only history, mirror, git-diff block check (ROLE-2), test lock and trailers. `scripts/frame-guard.sh` PreToolUse tripwire, wired in the Claude executor agents and settings example.
- Event ledger (15): `scripts/ledger.sh` (`hook`, `append`, `verify`, `head`, `seal`) appends every host hook event to `.agents-fw/runs/<session>.jsonl`, hash-chained, gitignored; `seal` writes `docs/runs/<session>.summary` and prints the `Run:` trailer (GIT-1). Claude `settings.example.json` wires it on SessionStart, UserPromptSubmit, Pre/PostToolUse and Stop.
- Minimal code (14b): `core.md` and the Claude adapter load the host `ponytail` skill when it exists; ROLE-12 makes the Frame, locked tests and sub-spec take precedence (no `ultra` for the Executor, `/ponytail-review` is additive). Not vendored.
- Harness engineering research (14): `docs/design/harness-research.md` (33 papers), spec v4.2 (DD8 revised, DD11–DD14).
- Terse chat by default (13): `core.md` > Voice and the Claude adapter load the `caveman` skill at session start when it exists; chat only.
- Session relay (12): `scripts/relay.sh` starts each next session headless from the latest handoff (`AGENTS_FW_RELAY_CMD`, no default, no permission bypass); `Stop:` line in the resume block; SES-9.
- Autonomous team (11): `rules/autonomy.md` (AUTO-1..6), ROLE-11 PM, `procedures/kickoff.md`, `procedures/pm-loop.md`, Claude agent `agents-fw-pm`. The human no longer validates or chooses; WF-1, WF-7, ROLE-3, ROLE-4 route to the PM/Advisor. GIT-7 gates unchanged.
- OpenSpec is the default spec workflow (WF-9, 10): a sub-spec is an OpenSpec change plus a `frame.md`; new `procedures/openspec-flow.md` and `templates/FRAME.md`. `init.sh` still never touches `openspec/`.
- CTX-8: tool order (registry, ranged read or LSP, folder-limited search, library docs). Claude host ships `settings.example.json` with `permissions.deny` and `mcp.example.json` (Context7) in `.agents-fw/adapters/claude/`; user config is never edited.
- `init.sh adopt <project> [--host <list>] [--apply]`: dry-run plan, then backup to `.agents-fw/backup/<timestamp>/` and install; never deletes.
- Claude host: `agents-fw-executor` (sonnet), `agents-fw-executor-small` (haiku), `agents-fw-reviewer`;
  `tier: small|medium` in the sub-spec header; ROLE-9 (named agents only, no inherited strong model).
- `session-gauge.sh` and a Claude PostToolUse hook snippet: warns `HANDOFF NOW` at the SES-2 tool-call limit; never blocks.
- GIT-7: the agent commits, pushes, opens and merges its PR on green checks without asking; it stops only at a listed human gate.
- ROLE-10: House style section in `ARCHITECTURE.md`, "Style exemplars" in the Frame; the Reviewer blocks code that drifts from the project's style.
- `core.md`: host global rules do not override TEST-1..3 or the role split.
- `docs/guide-utilisation.md`: installation, first sub-spec, Executor/Reviewer sessions, updates and troubleshooting.
- `docs/guide-utilisation.md`: section "Coexister avec OpenSpec" (09). Documentation only: `init.sh` never touches `openspec/` and never calls `npx`.

## [1.0.0] — 2026-11-23

### Added
- `.devin/blueprint.yaml`: Devin environment (shellcheck) and knowledge entries mirroring CI.
- Root `AGENTS.md`: repository commands, ground rules and layout for coding agents.
- Self-hosted spec workflow: `ARCHITECTURE.md` registry, `specs/SPEC_MASTER.md`, one sub-spec and
  session handoffs under `docs/handoffs/`.

### Fixed
- `lint-docs.sh` line budgets counted an unterminated last line as absent; now counted with `awk`.

## [1.0.0-rc.1] — 2026-11-22

### Added
- `framework/`: core block, rules (WF, ROLE, SES, TEST, CTX, GIT), standards (ARCH, BE, FE, LIB,
  TypeScript, Python) with reference code compiled in a witness project, procedures, templates, examples.
- `init.sh install|update|hosts` with manifest-based safe updates and `--host claude,kilo,aider,skills`.
- Control scripts: `test-lock.sh`, `arch-check.sh`, `new-handoff.sh`, `lint-docs.sh`.
- Host adapters and `docs/hosts.md` (official-doc evidence per host).
- Behaviour test suite, CI on Linux and macOS, bash 3.2 compatible.
- French README.

## [0.1.0] — 2026-11-22

### Added
- Validated design spec v4.1, implementation plan v4, audit of spec v3, decisions log.
