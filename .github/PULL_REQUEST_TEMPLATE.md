## Summary
<!-- What does this change and why? Name the ticket (e.g. P1-02) from docs/plans/. -->

Ticket:

## Type
- [ ] Feature (ticket)
- [ ] Bug fix
- [ ] Hotfix
- [ ] Upstream sync (`chore/upstream-sync-*`)
- [ ] Refactor / chore
- [ ] CI/CD / infrastructure

## Approach
- [ ] Plugin (`plugins/...`)
- [ ] Service (`services/...`)
- [ ] Core change, recorded in `docs/core-changes.md` and `CHANGES.md`:

## Test evidence
<!-- Paste the test-runner report table. Mark failures already in docs/baseline-tests.md as KNOWN. -->

| Check | Result | Notes |
|-------|--------|-------|
|       |        |       |

## Security review
<!-- Paste the security-reviewer verdict and findings table. -->
Verdict: PASS / PASS WITH NOTES / BLOCK

## Deployment notes
- [ ] New config settings / plugin settings (defaults documented, feature **off by default**):
- [ ] Database migration:
- [ ] Manual steps (plugin upload, secrets, IdP setup):
- [ ] Rollback plan:

## Definition of Done
- [ ] Acceptance criteria met
- [ ] Unit, integration and e2e tests added or updated, and all pass
- [ ] Lint, vet, type checks and builds are clean
- [ ] No open HIGH or CRITICAL security findings
- [ ] Behind our own feature flag, off by default; admin actions write audit events
- [ ] Docs updated if behavior changed
- [ ] No new user-facing "Mattermost" branding
- [ ] No enterprise-licensed code was read or copied, and no license check was touched

#### Release Note
```release-note
NONE
```
