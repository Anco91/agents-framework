# Git rules (GIT)

Git is the durable audit log. Hooks may add a sealed event ledger (`scripts/ledger.sh`); the model
never writes it. Cite rules by ID.

- **GIT-1 MUST** — One sub-spec = one branch `feat/<id>-<slug>` (or `fix/`, `chore/`) = one PR.
  Commits follow Conventional Commits and carry the trailer `Spec: specs/<id>-<slug>.md`.
  When a session ledger exists, the last commit of the session also carries the trailer printed by
  `ledger.sh seal <session>`: `Run: <session>@<head12>`, and adds the `docs/runs/<session>.summary`.
  Why: `git log --grep "Spec: specs/03"` returns the whole history of a feature; `Run:` anchors the
  ledger head in git, so a rewritten ledger no longer matches.
  ```
  feat(charges): filter charges by period

  Spec: specs/03-charges-period-filter.md
  ```

- **GIT-2 MUST** — A PR description follows `templates/PR.md`: sub-spec, changes, checks
  (`test-lock.sh`, `arch-check.sh`, tests), rule deviations.
  Why: the reviewer checks the frame, not only the diff.

- **GIT-3 SHOULD** — Small atomic commits: the locked tests commit first (Advisor), then code commits
  (Executor), then registry/docs. Audit with `git log --grep "Spec: "` or `--grep "Track: fast"`.
  Why: `locked_at` points to a clean commit; reverts stay surgical.

- **GIT-4 MUST** — Never push directly to the default branch, never merge with failing checks, never
  rewrite shared history. Work reaches the default branch only through a PR.
  Why: the PR is the audit unit; CI is the gate.

- **GIT-5 MUST** — Never commit secrets, `.env` files, API keys, or raw conversation dumps.
  Why: keys leak and get used; dumps are noise.

- **GIT-6 SHOULD** — Delete the branch after merge; one open branch per active sub-spec.
  Why: stale branches hide which work is live.

- **GIT-7 MUST** — The flow does not wait for the human. Commit, push, open the PR and merge it
  yourself once all checks pass (and the Reviewer approved, when a review is due). Do not ask first.
  Stop at the PR for an operation outside the approved scope (policy boundary):
  - a locked test changed, or `test-lock.sh` fails;
  - auth, permissions, secrets or CI/deploy configuration changed;
  - a file the agent or framework did not create is deleted or overwritten;
  - a database migration or any irreversible data change;
  - a line budget raised or a MUST rule changed (unless the human asked for that change);
  - a release, tag or publish.
  In orchestrated mode, report the policy blocker and stop the session. The factory rejects its work,
  permits only bounded compliant retries, and parks unresolved slices without awaiting a human.
  No retry grants permission to bypass this list; standalone interactive work still requires approval.
  Why: autonomous execution must not self-authorize risky actions.
