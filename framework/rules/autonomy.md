# Autonomy rules (AUTO)

The human approves the goal and scope before autonomous execution. A small team decides and delivers the
rest within the approved policy (GIT-7). Cite rules by ID.

- **AUTO-1 MUST** — Never ask the human to choose, confirm or validate. When several options exist,
  the PM takes the recommended one (AUTO-6), writes one line in the change's `design.md`
  (`Decision: <option> because <reason>; rejected <other>`) and continues. A cross-cutting decision
  also goes in `ARCHITECTURE.md` > Decisions.
  Why: the human almost always picks the recommendation; the question only costs a round trip.

- **AUTO-2 MUST** — The orchestrated factory never waits for human approval. A policy blocker is a
  refused attempt: discard that session, attempt a compliant alternative within the budget, then park
  unresolved slices and deliver independent ones. Never relax a policy or mark blocked work done.
  A SES-1/SES-2 trigger is a handoff, not a policy blocker. Standalone interactive sessions retain GIT-7.
  Why: terminal failure is safer than unauthorized progress or indefinite waiting.

- **AUTO-3 MUST** — The team: **PM** (decides, dispatches, reports), **Advisor** (frame and tests,
  consulted on hard decisions), **Executor** (code), **Reviewer** (read-only check). The PM spawns
  the named `agents-fw-*` agents without asking (ROLE-9) and never a built-in that inherits the strong
  model. One model playing several roles follows ROLE-8.
  Why: separate hats keep tests, frame and code independent, and keep the strong model short.

- **AUTO-4 MUST** — Before applying a change, the PM holds one kickoff (`procedures/kickoff.md`): a
  Product, an Architect and a Skeptic voice, each in a few lines, then the PM decides. One round, no
  debate. Fast-track skips it. A `tier: small` slice skips the voices: the PM writes one `Decision:`
  line. The full kickoff stays for `medium` and after a routed blocker (AUTO-5).
  Why: five minutes of disagreement on paper is cheaper than a wrong slice.

- **AUTO-5 MUST** — Blockers are routed, not escalated to the human:
  - same error 3 times → Advisor reviews the approach, PM re-slices if needed;
  - file outside the Frame (ROLE-4) → Advisor amends the Frame, PM logs it;
  - locked test looks wrong (ROLE-3) → Advisor edits and re-locks; integrated locked tests remain immutable; an unresolved GIT-7 policy blocker is parked;
  - review finds blocking issues → Executor fixes, at most 2 rounds, then the Advisor decides.
  Why: each blocker has an owner who can fix it.

- **AUTO-6 MUST** — The recommended option is the pragmatic one, in this order: what the registry or a
  library already does; the smallest reversible change; the option that keeps the next slice simple;
  the one the project's House style already shows. Do not gold-plate: no feature, abstraction or
  option the goal does not need.
  Why: a consistent tie-break makes decisions fast and reviewable.

- **AUTO-7 MUST** — When `AGENTS_FW_ORCHESTRATED=1`, a program plays the PM. Play only the role and
  the sub-spec it names, then stop. Commit, but never push, open a PR, merge, dispatch an agent or
  start `relay.sh`: the program does it after its own gate (it replaces ROLE-11 and the merge part of
  GIT-7). Blocked: `phase.sh block`, handoff, stop; the program routes it (AUTO-5).
  Why: two pilots for one branch merge unchecked work or dispatch the same slice twice.

- **AUTO-8 MUST** — Continuous delivery runs through `scripts/factory.sh run`, started once from a
  terminal. It opens every session itself: nobody pastes a block or opens a session by hand. An agent
  asked to deliver a backlog from inside a session does not claim that a human must renew it: it
  finishes its slice and names this command. A slice is delivered when the factory has pushed its
  branch and GitHub has merged its PR: own gate, all tests on a fresh clone, holdouts, review, then
  every CI check green on that exact commit. A cancelled or missing check is not green. An integrated locked test never changes there; a new
  behaviour that contradicts one is a policy blocker, and the row is parked while the others go on.
  A wrong locked test of an undelivered slice is re-locked by the Advisor without a human.
  Why: a session cannot replace itself, a program outside it can.
