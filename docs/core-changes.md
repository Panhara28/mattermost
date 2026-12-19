# Core changes register

Every change we make to upstream Mattermost code or repo configuration (anything outside `plugins/`,
`services/`, `deploy/`, our docs and `.claude/`) is listed here. Keep each one small and isolated so the monthly
upstream merge (`docs/upstream-sync.md`) stays easy. Each change is AGPL v3 and is also summarized in
`CHANGES.md`.

Status: **applied** (in `main` or in the open setup PR), **proposed** (in a phase plan, waiting for sign-off),
**rejected**.

## Applied

| ID | Files | What and why | Upstream-merge notes |
|----|-------|--------------|----------------------|
| CC-001 | `server/Makefile` (the `ifeq ($(BUILD_NUMBER),dev)` block after "Clean up the old means of importing enterprise source") | Upstream adds the `sourceavailable` build tag to every dev build, which compiles source-available code from `server/enterprise/` into the binary. We removed those three lines and left a comment with the marker `OURFORK_NO_SOURCEAVAILABLE`, which `.github/scripts/license-guard.sh` checks. | If upstream edits this block, keep it removed. The license guard fails if the marker disappears or the tag comes back. |
| CC-002 | `.gitignore` (after `!/.claude/launch.json`) | Upstream ignores `.claude/*`. We un-ignore `.claude/settings.json`, `agents/`, `skills/`, `hooks/` so our agentic SDLC config is versioned. | Additive lines; conflicts only if upstream rewrites that block. |
| CC-003 | `.github/PULL_REQUEST_TEMPLATE.md` | Replaced with our template (test report, security verdict, clean-room checkbox). Keeps the release-note block. | Take ours on conflict. |
| CC-004 | `.github/workflows/` (new files only: `ci.yml`, `security.yml`, `claude-code-review.yml`, `fork-guard.yml`, `restart-reviews.yml`) and `.github/CODEOWNERS`, `.github/scripts/license-guard.sh` | Our CI and security gates. Upstream workflows are left in place but **disabled in GitHub settings** (they need Mattermost's secrets and infrastructure). | New files: no conflicts. Re-check the disabled list after each sync for new upstream workflows. |

## Proposed (from the phase plans; each needs human sign-off before it is built)

| Plan ID | Ticket | Where | Purpose | Sign-off |
|---------|--------|-------|---------|----------|
| P1 C-01 | foundation | `server/cmd/mattermost/main.go:16` | Drop (behind a build tag) the blank import of `server/v8/enterprise`, so no source-available package is linked at all. Complements CC-001. | licensing |
| P1 C-02 | P1-02 | `webapp/channels/src/plugins/registry.ts`, `components/login/login.tsx` | `registerLoginOption` slot so our SSO plugin can add a login button. | core change, auth |
| P1 C-03 | P0-01 | `server/public/model/config.go` `SetDefaults` | Branding defaults (site name etc.) from the branding module. | core change |
| P1 C-04 | P1-13 | `server/channels/app/authorization.go` | Optional deny-only plugin hook (can only remove permissions). | licensing |
| P2 C-1 | P2-28 | `server/public/plugin/api.go`, `channels/app/plugin_api.go` | `PermanentDeletePost` / `PermanentDeleteFilesByPost` plugin API wrapping `App.PermanentDeletePost`. | core change, licensing |
| P2 C-2 | P2-29 | `server/public/plugin/hooks.go` | Optional deny-only `PostWillBePermanentlyDeleted` hook (legal hold). | legal, core change |
| P2 C-3 | P2-26 | `server/channels/app/authorization.go` | Optional deny-only permission overlay (likely the same seam as P1 C-04: merge them). | licensing |
| P2 C-4 | P2-32 M3 | cluster layer | New cluster seam for active-active HA (XL). | licensing, budget |
| P3 hook | P3-33 M2 | `public/plugin/hooks.go`, `app/authorization.go`, WS hub | `ChannelAccessWillBeChecked` hook. | licensing, auth |
| P3 API | P3-38 | `public/plugin/api.go` | `PermanentDeletePostForSpillage` (likely the same as P2 C-1: merge them). | core change |
| P3 hooks | P3-45 | `public/plugin/hooks.go`, `App.CreateChannel`, `App.CreateTeam` | `ChannelWillBeCreated`, `TeamWillBeCreated`. | core change |
| P3 misc | P3-34, P3-43, P3-46 | login page, login path, hot paths | Only if spikes fail / profiling demands. | core change |

When a proposed change is approved and built, move it to **Applied** with a `CC-0xx` ID.
