# Changes from Mattermost Team Edition

<OUR_PRODUCT_NAME> is a modified version of Mattermost Team Edition, licensed under the GNU AGPL v3
(see `LICENSE.txt`). This file lists our modifications, as section 5(a) of the AGPL requires: "The work must
carry prominent notices stating that you modified it, and giving a relevant date."

- Upstream: https://github.com/mattermost/mattermost (forked from commit `ad500d6569`, 2026-12-19).
- Source of every deployed build: https://github.com/Panhara28/mattermost (keep it reachable by every user of a
  deployed build, AGPL section 13).
- Detailed register of core changes: `docs/core-changes.md`.
- Our builds do not include any enterprise-licensed or source-available Mattermost code.

## 2026-12-19: fork setup

- Build: removed the `sourceavailable` tag from dev builds (`server/Makefile`, CC-001).
- Repo config: versioned our Claude Code SDLC config (`.gitignore`, CC-002), replaced the PR template (CC-003),
  added our CI and security workflows (CC-004).
- Added: `CLAUDE.md`, `.claude/` agents, skills and hooks, `.ignore`, `docs/plans/`, `docs/core-changes.md`,
  `docs/branding.md`, `docs/upstream-sync.md`, `docs/dev-setup.md`, `docs/baseline-tests.md`.
