# Implement a sub-spec

Use when: a sub-spec has status `ready` and locked tests. Role: Executor.
Rules: ROLE-2..4, CTX-1..4, TEST-5, GIT-1, SES-1, SES-2.

1. Read `AGENTS.md`, `ARCHITECTURE.md`, the sub-spec (or the handoff). Nothing else yet.
2. In orchestrated mode, the program owns branch and phase transitions; skip the following manual step.
   Otherwise, `git switch -c <branch from header>` (or switch to it). Set status `in-progress`;
   `.agents-fw/scripts/phase.sh advance <frame> executing` (WF-10).
3. Read only the Read list and the standard sections cited in the Frame, plus the Frame's style
   exemplar. Write new files in that style (ROLE-10).
4. Follow the Advisor’s numbered implementation plan, file by file; do not redesign it. Exact paths, names and signatures.
   - Reuse what the Frame lists; use the libraries it lists.
   - Need a file outside the Frame, a new dependency, or a different signature: stop, handoff
     with blocker (ROLE-4), then `phase.sh block <frame> "<reason>"` (one call).
5. Run the locked tests after each file with `phase.sh run-tests <frame> -- <test command>`.
   Make them pass by changing production code only.
   - A test looks wrong: stop, add a row in "Test change requests", handoff (ROLE-3), then
     `phase.sh block <frame> "<reason>"`.
   - Same failure 3 times: handoff (SES-2).
6. Extra tests you think are useful: new files only, add a row in "Proposed by the Executor",
   status `pending-review` (ROLE-2).
7. Before each commit: `.agents-fw/scripts/test-lock.sh <sub-spec>` and the project's tests, lint,
   typecheck. Commit with `phase.sh commit <frame> "<type: subject>"` (stages all, adds `Spec:`).
8. Update `ARCHITECTURE.md` registry for every public file created; run
   `.agents-fw/scripts/arch-check.sh`.
9. Commit, then one call: `phase.sh finish <frame> -- <test command>` (records the run, advances
   to `review`), then `.agents-fw/scripts/gate.sh <frame>`. In orchestrated mode, stop here; the program publishes.
   Otherwise push, open the PR from `templates/PR.md`, set status `review`, then hand off (SES-1).

Never: read `.agents-fw/holdout/` (TEST-9), edit a locked test, touch a file outside the Frame, search the whole workspace, add
`useEffect` to fetch or derive, write a date/form/validation helper by hand.
