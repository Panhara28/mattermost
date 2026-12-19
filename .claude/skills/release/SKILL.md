---
name: release
description: Prepare a versioned release of our Mattermost fork and/or its plugins (changelog, version bump, tag PR). Use when asked to cut, prepare, or tag a release. Does not deploy.
---

# Release SOP

Claude prepares the release. A human approves the deploy in GitHub Actions.

1. **Check state:** `git switch main && git pull --ff-only`, and confirm CI is green on `main` with
   `gh run list --branch main --limit 5`. Confirm the last upstream sync (`docs/upstream-sync.md`) is merged or
   deliberately deferred.
2. **Pick the version** using SemVer, based on the commits since the last tag
   (`git log $(git describe --tags --abbrev=0)..HEAD --oneline`):
   - a breaking change (`!` or `BREAKING CHANGE`) means a **major** bump
   - any `feat:` commit means a **minor** bump
   - otherwise, a **patch** bump
   Our server version is `<upstream version>-<OUR_PRODUCT_NAME>.<N>`; each plugin has its own SemVer in its
   `plugin.json`. Tell the user the proposed versions and the reason.
3. **Branch:** `git switch -c release/vX.Y.Z`
4. **Changelog:** add a section to `CHANGES.md` grouped by Added, Changed, Fixed, and Security, written for
   users rather than as a raw commit list, and list core changes since the last release (`docs/core-changes.md`).
5. **Bump versions** wherever they are defined: plugin `plugin.json` files, service versions, image tags in
   `deploy/` if they are pinned.
6. **Licensing check:** confirm the build does not use the `sourceavailable` tag and contains nothing from
   `server/enterprise/` beyond its empty placeholder; confirm the source for this tag will be published
   (AGPL) and that branding uses the branding module.
7. **Verify:** run the **test-runner** subagent, then the **security-reviewer** subagent on the full diff since
   the last tag.
8. **Open the PR:** `gh pr create --title "release: vX.Y.Z" --body-file <notes>`
9. **After a human merges it,** if asked, create the tag:
   `git switch main && git pull --ff-only && git tag -a vX.Y.Z -m "vX.Y.Z" && git push origin vX.Y.Z`
   Pushing the tag starts the release workflow. Production waits for human approval.
