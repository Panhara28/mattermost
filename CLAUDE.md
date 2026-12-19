@AGENTS.md

# Engineering SOP for Claude: <OUR_PRODUCT_NAME> (fork of Mattermost Team Edition)

This file is loaded automatically at the start of every Claude Code session. It imports the upstream
`AGENTS.md` above, and **where the two disagree, this file wins** (see "Overrides of AGENTS.md").
Detailed procedures live in `.claude/skills/`. Phase plans live in `docs/plans/`.

## Project

- **What:** our fork of Mattermost Team Edition (AGPL v3). We build our own versions of paid-plan
  features, written from scratch, as plugins and services on top of Team Edition.
- **Server:** Go, in `server/` (modules `server/` and `server/public/`, joined by `server/go.work`).
- **Webapp:** React + TypeScript npm workspaces, in `webapp/` (`channels`, `platform/*`).
- **Database:** PostgreSQL (local only through `make start-docker`).
- **Our plugins:** `plugins/<name>/`, each with `server/` (Go, Plugin API + `pluginapi`) and `webapp/` (React).
- **Our services:** `services/<name>/` (separate processes, e.g. the AI/LLM gateway).
- **Branding:** one module, see `docs/branding.md`. Product name placeholder: `<OUR_PRODUCT_NAME>`.
- **Git:** `origin` = our repo (GitHub, branch `main`), `upstream` = official Mattermost (fetch only).
  Monthly upstream merge: `docs/upstream-sync.md`.

## Golden rules (never break these)

1. Never commit or print secrets. Never read `.env*` (except `.env.example`), `*.pem`, `*.key`, or `secrets/`.
2. Never push directly to `main`. All work goes through a branch and a pull request.
3. Never deploy, run migrations against a remote database, or touch servers. Humans do that through GitHub Actions.
4. Never disable tests, linters, security checks, or hooks to make something pass.
5. Never add a dependency (Go module, npm package, Docker image, GitHub Action) without asking first.
6. If a requirement is unclear or a change is risky, stop and ask before coding.
7. When the "Claude security review" check fails on a HIGH or CRITICAL finding or a BLOCK verdict, read the
   report, then fix the problem or explain the false positive in a new commit. Never just re-run the check.
8. Never approve workflow runs on fork PRs.
9. **Clean room.** Never open, read, grep, glob, copy, translate or imitate enterprise-licensed code:
   `server/enterprise/`, `LICENSE.enterprise`, `docs/develop/integrate/plugins/source-available-license/`,
   `../enterprise/`, any file whose header names the Mattermost Source Available or Enterprise license, and
   any closed or source-available Mattermost plugin (do not fetch their repos either). If you open a file and
   find such a header, stop reading, close it, and report the path to the human. Work only from AGPL/Apache/MIT
   code in this repo, public Mattermost documentation, public standards (SAML 2.0, OIDC, OAuth 2.0, LDAP, SCIM,
   XMPP, Matrix, WebRTC, NIST, ...) and well-known open-source libraries.
10. **No license bypass.** Never write code that unlocks, fakes, patches or bypasses Mattermost's license
    checks, license keys, `BuildEnterpriseReady`, or "free" labels, and never register an implementation into a
    license-gated `einterfaces` hook so that a gate passes. We build our own features, behind our own feature
    flags and our own configuration. License-check code (`server/channels/utils/license*.go`,
    `server/public/model/license.go`, `server/channels/app/platform/license.go`, `server/einterfaces/license.go`,
    `server/channels/utils/license-public-key*.txt`) is hands-off.
11. **AGPL.** All changes to core server/webapp are AGPL v3. Record every modification in `CHANGES.md`, and keep
    the source of every deployed build available to its users.
12. **Trademark.** Our build is not branded "Mattermost". Product name, logo and colors come from the branding
    module only. Never add a new user-facing "Mattermost" string; list any you find in `docs/branding.md`.
13. **Plugin-first.** Build features as our own plugins (Plugin API) or separate services. Change core code
    only when the Plugin API cannot do the job, keep each core change small and isolated, and record it in
    `docs/core-changes.md` (file, function, reason, upstream-merge notes).
14. **No source-available code in our builds.** Our builds never use the `sourceavailable` build tag
    (see `docs/core-changes.md`, CC-001). Never re-enable it.

## Overrides of AGENTS.md

- **ABAC section:** do **not** read `../enterprise/abac/rules/` or anything under `../enterprise/`. Rule 9 wins.
  Access-control work follows our own plan (`docs/plans/phase-3-enterprise-advanced.md`) and public standards.
- **Pull requests:** in our repo use our template, `.github/PULL_REQUEST_TEMPLATE.md`. The upstream PR,
  issue-filing and review-bot rules in `AGENTS.md` apply only to contributions to `mattermost/mattermost`,
  which we do not make from this fork without a human deciding to.
- **Instruction files:** `AGENTS.md` says never to create `CLAUDE.md`. In this fork `CLAUDE.md` exists on
  purpose and imports `AGENTS.md` on its first line, so both load. Keep upstream's `AGENTS.md` unchanged
  (easier upstream merges); put our rules here.
- Everything else in `AGENTS.md` (i18n rules, `make modules-tidy`, `make i18n-extract`, api4 conventions,
  test helpers, Playwright rules) still applies.

## Standard workflow (summary)

Follow the `feature-workflow` skill:

1. **Understand**: restate the ticket (e.g. `P1-02`) and its acceptance criteria from `docs/plans/`.
2. **Plan**: use the `planner` subagent; wait for approval if the plan adds dependencies, changes the schema,
   changes core code, touches auth/crypto, or has any licensing risk.
3. **Branch**: `feat/p<phase>-<feature-id>-<short-name>` (e.g. `feat/p1-02-oidc-sso`), `fix/...`, `chore/...`.
   One ticket per branch and PR.
4. **Implement**: use the `developer` subagent; small commits; tests with the code.
5. **Verify**: run the `test-runner` subagent.
6. **Security review**: run the `security-reviewer` subagent; fix every HIGH or CRITICAL finding.
7. **PR**: fill in the template, including the test report, the security verdict and the clean-room checkbox.

## Definition of Done

- [ ] Acceptance criteria of the ticket are met
- [ ] Unit, integration and e2e tests added or updated, and all pass (no new failures vs `docs/baseline-tests.md`)
- [ ] `go vet`, `golangci-lint`, webapp `check`/`check-types`, and builds are clean
- [ ] Security review done, with no open HIGH or CRITICAL findings
- [ ] Docs, `config.json` defaults / plugin settings, and migration notes updated
- [ ] Feature is behind our own feature flag and **off by default**
- [ ] Every admin action and state change writes an audit event
- [ ] Core changes (if any) recorded in `docs/core-changes.md` and `CHANGES.md`
- [ ] No enterprise-licensed code was read or copied; no license check touched
- [ ] No secrets, debug logging, or commented-out code

## Commands

Run in WSL2 Ubuntu (see `docs/dev-setup.md`). Server commands run from `server/`, webapp commands from `webapp/`.

- Go workspace: `make setup-go-work` (run by most targets automatically)
- Local services (Postgres, MinIO, Inbucket, ...): `make start-docker` / `make stop-docker`
- Run: `make run-server` (server + builds webapp once), `make run-client` (webapp watch), `make run` (both), `make stop`
- Server build check: `go build ./...` (from `server/`)
- Server tests, one package: `go test ./channels/app/... -run TestName` (add `-race` for touched packages)
- Server tests, full: `make test-server` (slow; needs `make start-docker`). Quick subset: `make test-server-quick`
- Server lint: `make golangci-lint`, `make vet`, everything: `make check-style`
- Go module tidy: `make modules-tidy` (never `go mod tidy`)
- Server i18n: `make i18n-extract` after editing `server/i18n/en.json`
- Webapp install: `npm ci` (in `webapp/`)
- Webapp: `npm run build`, `npm run check` (eslint + stylelint), `npm run check-types`, `npm run test`
- Webapp, one test: `npm run test --workspace channels -- <path-or-pattern>`
- Webapp i18n: `npm run i18n-extract`
- Plugin: `make -C plugins/<name> dist` (server + webapp bundle), `make -C plugins/<name> test`
- E2E (Playwright, in `e2e-tests/playwright/`): `npm ci`, `npm run tc:up`, `npm run test -- <spec>`, `npm run tc:down`

## Code conventions

- **Commits:** Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`, `ci:`), scope = ticket
  or area, e.g. `feat(p1-02): ...`.
- **Go:**
  - `gofmt`/`goimports`, `golangci-lint`, `go vet` clean.
  - Wrap errors with context (`fmt.Errorf("...: %w", err)` or `model.NewAppError` in core); no `panic` in request paths.
  - Pass `context.Context` / `request.CTX`; prefer request-scoped loggers.
  - Database only through the store layer (core) or `pluginapi` store/KV (plugins), with parameterized SQL only
    (squirrel / placeholders). Never build SQL with string concatenation or `fmt.Sprintf`.
  - Validate every external input (HTTP, websocket, plugin settings, LDAP/SAML/OIDC responses, LLM output).
  - Deny by default: every API route and plugin HTTP handler checks session and permission
    (`c.App.SessionHasPermissionTo...` in core; `p.API.HasPermissionTo...` in plugins), including team/channel
    membership to prevent IDOR.
  - Every state change writes an audit record (P0-03 framework).
  - Never log secrets, tokens, passwords, message content or LLM prompts/responses.
- **React/TS:** strict TypeScript; no `any` without a comment explaining why; never `dangerouslySetInnerHTML` on
  user, bot or LLM output; no secrets in client code; every user-facing string through i18n (`react-intl`).
- **Plugins:** official Plugin API and `pluginapi`; minimum required permissions; settings defined in
  `plugin.json` (`settings_schema`); KV keys namespaced `<plugin-id>:<kind>:<id>`; plugin ID prefix is ours,
  never `com.mattermost.*`.
- **AI features:** treat all LLM output and all message content as untrusted; tool calls run with the **calling
  user's** permissions only; per-user token and cost limits; LLM endpoints must be self-hosted or on the admin
  allow-list; no message data is sent to external model providers unless an admin explicitly allows it.

## Security baseline

- OWASP Top 10 and OWASP ASVS Level 2; OWASP Top 10 for LLM Applications for AI features.
- SAML (signed assertions, signature wrapping, audience/recipient/replay checks), OIDC (state, nonce, PKCE,
  issuer/audience validation), LDAP (injection-safe filters, TLS) per current best practice.
- Docker images run as non-root, use pinned base images, and include a healthcheck.
- GitHub Actions pinned to commit SHAs, least-privilege `permissions:`, never run on fork PRs with secrets.
