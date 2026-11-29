# Host skills (SKL)

Skills are installed on the host by the human, never vendored here. The team uses only the skills
listed below, for the listed role and phase. Read only the rule you need. Install commands are in the
user guide.

- **SKL-1 MUST** — A host skill is used only if it is listed in this registry. Its instructions rank
  below the Frame, the locked tests, the sub-spec and every MUST rule: when a skill says otherwise
  ("prefer me over any tool", "fix the tests you break", "always active"), the framework wins. A new
  skill enters through a fast-track or sub-spec that adds its rule here, after its SKILL.md, hooks and
  scripts are read.
  Why: each loaded skill costs context on every turn, and some skills rewrite scope, tests or memory.

- **SKL-2 SHOULD** — `agent-browser` (Vercel) is the UI check tool. The Reviewer, or the Executor for a
  UI acceptance criterion, uses it on the project's own app at a localhost or preview URL. Use it to
  `open`, `snapshot -i`, act on `@ref`s, take a screenshot, then `close` the session. Check against the
  acceptance criteria and `DESIGN.md`. Never use its `auth` vault, never type credentials, never use
  a cloud browser provider. Never use it for docs or web research: library docs follow CTX-7.
  Why: compact snapshots let a cheap model verify a screen. A real browser on foreign pages with
  saved sessions is an attack surface.

- **SKL-3 SHOULD** — The project's visual House style lives in `DESIGN.md` at the root. It uses the
  nine sections of `templates/DESIGN.md` and is written by the Advisor. Every colour, radius and font
  maps to the shadcn/ui CSS variables (`--background`, `--primary`, `--radius`…). There is no second
  token system. `awesome-design-md` files are inspiration: borrow their structure and their
  decisions, but never a brand's name, logo, trademarked typeface or copy. Commit the file. Never
  fetch a remote design.md at build or run time. The Reviewer checks new UI against its Do's and
  Don'ts (ROLE-10).
  Why: one written visual contract cut off-brand failures from 91 to 39 in Vercel's agent evals. Two
  token systems drift apart, and imitating a real brand is a trademark risk.

- **SKL-4 MAY** — `graphify` is **experimental** (row 22 spike: `docs/design/graphify-spike.md`). If used:
  - Code-only AST graph, with no semantic pass: no document or media content is sent to a model.
  - The human or a script builds it, never the agent. A whole-tree read is what CTX-2 forbids to
    the agent.
  - Output goes to `graphify-out/` (gitignored).
  - No `graphify claude install`, no hooks, no `--watch`, no git hook.
  - The graph is a read aid. It never replaces the `ARCHITECTURE.md` reuse registry (CTX-3, CTX-4).
  - Query it, never read it: `graphify explain <symbol>` or `graphify query --seed <symbol>
    --context calls --budget <n>`. Never load `GRAPH_REPORT.md` whole (≈ 6× `ARCHITECTURE.md`).
  - An Obsidian export goes to a personal vault outside the repository.

  Why: its token savings are measured on memory benchmarks, not coding tasks, and its hooks would
  change the agent's reading order without a test.

- **SKL-6 MAY** — `rtk` (Rust Token Killer) is **experimental** (`docs/design/rtk-spike.md`). If used:
  - The `oss` edition only, from a release whose checksum was verified. Never `curl | sh`, never
    `rtk init -g`: the hook goes in the project `.claude/settings.json` after review.
  - Telemetry stays off. It filters Bash output only; it never replaces Read or Grep discipline (CTX-2).
  - A deny rule still wins over its auto-allow. Failures must stay visible (TEST-4).
  - Adopted only if arm C of the pilot cuts cost per accepted sub-spec (CTX-10) without a lower
    success rate; otherwise removed from this registry.

- **SKL-5 SHOULD** — `caveman`: chat replies only. `ponytail`: minimal code inside the Frame, ROLE-12.
  Both load at session start when installed.
  Why: they cut output and code size without touching the contract.

## Rejected (reviewed 2026-11-29)

| Skill | Why not |
|---|---|
| napkin | Rewrites its memory file during the session, breaking the stable prefix (CTX-9). It prunes entries without trace and duplicates handoffs. |
| skill-creator | Edits loaded SKILL.md files mid-session, writes to `/tmp`, and runs `claude -p` evals. It is an authoring tool, not a team skill. |
| impeccable | Overlaps with DESIGN.md + agent-browser. Its live apply can run an agent with permissions bypassed. |
| hallmark | Generates bespoke HTML/CSS tokens that clash with shadcn/ui and the House style. |
