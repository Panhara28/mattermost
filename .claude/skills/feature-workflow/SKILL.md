---
name: feature-workflow
description: Standard operating procedure for implementing a ticket (e.g. P1-02), feature or bug fix end to end in our Mattermost fork, from ticket to pull request. Use whenever asked to build, add, change, or fix functionality.
---

# Feature / bug-fix SOP

Follow these steps in order. Don't skip a step; if one can't be done, say why.
One ticket per branch and PR. The clean-room and licensing rules in `CLAUDE.md` apply to every step.

## 1. Understand
- Find the ticket in `docs/plans/` and restate it in 2–3 sentences, with its numbered acceptance criteria.
- Check its dependencies are merged (see `docs/plans/roadmap.md`). If not, stop and say so.
- If anything is ambiguous, ask before continuing.

## 2. Plan
- For anything beyond a small edit, delegate to the **planner** subagent.
- Show the plan to the user and wait for approval if it includes new dependencies, schema or migration
  changes, core changes, config changes, auth/crypto, public API changes, infrastructure changes, or any
  licensing risk.

## 3. Branch
```bash
git switch main && git pull --ff-only
git switch -c feat/p<phase>-<feature-id>-<short-name>   # e.g. feat/p1-02-oidc-sso; or fix/..., chore/...
```

## 4. Implement
- Delegate to the **developer** subagent with the approved plan, or implement it directly for small changes.
- Commit after each logical step with a Conventional Commit message (`feat(p1-02): ...`).
- The feature is behind our own feature flag and off by default. Admin actions write audit events.
- Any core change: add it to `docs/core-changes.md` and `CHANGES.md` in the same commit.

## 5. Verify
- Delegate to the **test-runner** subagent.
- Fix every failure and re-run until all checks pass. Failures that are in `docs/baseline-tests.md` are
  KNOWN, not new. Never skip, delete, or weaken a test to make it pass.

## 6. Security review
- Delegate to the **security-reviewer** subagent.
- If the verdict is BLOCK, fix the findings, then re-run steps 5 and 6.

## 7. Open the PR
```bash
git push -u origin HEAD
gh pr create --fill --draft --base main
```
Then edit the PR body to match `.github/PULL_REQUEST_TEMPLATE.md`. Include:
- a summary and the ticket ID
- the test report table from step 5
- the security review verdict and table from step 6
- the clean-room checkbox (only tick it if it is true)
- any manual steps (config, migrations, plugin upload)

## 8. Hand off
Report the PR link and anything that still needs a human decision. Never merge your own PR.
