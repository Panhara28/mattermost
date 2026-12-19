# Monthly upstream merge

`upstream` is the official Mattermost repo (fetch only: its push URL is disabled). Its default branch is
`master`; ours is `main`. We **merge** (never rebase or force-push) upstream into `main` once a month, through a
PR, so our history and every core change stay traceable.

## Setup (once per clone)

```bash
git remote add upstream https://github.com/mattermost/mattermost   # if missing
git remote set-url --push upstream DISABLED-do-not-push-upstream
git config merge.conflictstyle zdiff3
git config rerere.enabled true      # remembers how we resolved recurring conflicts
```

## Procedure

1. **Pick the target.** Prefer an upstream release tag (e.g. `v11.9.0`) over the tip of `master`:
   `git fetch upstream --tags && git tag -l 'v*' --sort=-v:refname | head`.
   Read its changelog for security fixes, schema migrations and breaking plugin API changes.
2. **Branch:** `git switch main && git pull --ff-only && git switch -c chore/upstream-sync-YYYY-MM`.
   The `chore/upstream-sync-` prefix tells the license guard that upstream-owned paths only warn.
3. **Merge:** `git merge --no-ff <tag>` (message: `chore: merge upstream <tag>`).
4. **Resolve conflicts** using `docs/core-changes.md` as the checklist:
   - CC-001 `server/Makefile`: keep the `sourceavailable` block removed and the `OURFORK_NO_SOURCEAVAILABLE` marker.
   - CC-002 `.gitignore`: keep our `.claude/` exceptions.
   - CC-003 PR template: take ours.
   - Every other applied core change: re-apply our minimal change on top of upstream's new code.
   - Agents never read or resolve files in `server/enterprise/`, `LICENSE.enterprise` or
     `docs/develop/integrate/plugins/source-available-license/`. For conflicts there, a human takes upstream's
     version (`git checkout --theirs -- <path>`) without reading it.
5. **Check new upstream material:**
   - New workflows in `.github/workflows/`: disable them in GitHub (Actions → workflow → Disable), and add them
     to the list below.
   - New `sourceavailable`/enterprise imports: run `.github/scripts/license-guard.sh origin/main HEAD
     chore/upstream-sync-YYYY-MM` and review every warning with a human.
   - New user-facing "Mattermost" strings: update the counts in `docs/branding.md`.
   - Plugin API changes (`server/public/plugin/api.go`, `hooks.go`): rebuild and test every plugin in `plugins/`.
6. **Verify:** `make setup-go-work && go build ./...`, the test-runner subagent on our plugins/services and on
   packages with core changes, then compare against `docs/baseline-tests.md` (update the baseline if upstream
   changed it). Run the smoke test from `docs/dev-setup.md` (log in, post, receive over WebSocket).
7. **PR:** `gh pr create --base main --title "chore: merge upstream <tag>"`, type "Upstream sync". The required
   **Claude security review** cannot read thousands of upstream files, so for sync PRs a human reviews:
   our re-applied core changes, the license-guard warnings, migrations, and upstream's security fixes. An admin
   then merges with a documented bypass of that one check (never of the license guard or CI).
8. **Merge** with a merge commit (not squash), so future syncs share history with upstream.

## Upstream workflows disabled in GitHub settings

All workflows that came with the fork on 2026-12-19 (65 files) except ours: `ci.yml`, `security.yml`,
`claude-code-review.yml`, `fork-guard.yml`, `restart-reviews.yml`. Add new upstream workflows here when you
disable them.
