---
name: security-audit
description: Full security audit of our Mattermost fork (not just a diff) covering our plugins, services, core changes, dependencies, secrets, Docker, and CI workflows. Use when asked for a security audit, a pre-release security check, or a periodic review.
---

# Repository security audit SOP

Never read `server/enterprise/`, `LICENSE.enterprise`, `docs/develop/integrate/plugins/source-available-license/`
or `../enterprise/`. Upstream Mattermost code is audited by upstream; focus on what we own.

1. **Inventory:** list our plugins (`plugins/`), services (`services/`), core changes (`docs/core-changes.md`),
   their entry points (api4 routes, plugin `ServeHTTP` routes, slash commands, websocket events, jobs, LLM tool
   calls), and where authentication and permission checks happen.
2. **Automated scans:** run whichever of these are installed, and record any that are missing:
   - Secrets: `gitleaks detect --no-banner --redact`
   - Go SAST: `gosec -quiet ./...` in each of our Go modules
   - Go dependencies: `govulncheck ./...` in `server/` and each of our Go modules
   - SAST: `semgrep scan --config p/golang --config p/react --config p/owasp-top-ten --quiet`
   - npm dependencies: `npm audit --omit=dev` in `webapp/` and each plugin `webapp/`
   - Containers and IaC: `trivy fs --severity HIGH,CRITICAL .`, `hadolint` on our Dockerfiles, `helm lint`
   - CI: `actionlint`, plus a manual check of `permissions:`, unpinned actions, and `pull_request_target`
   - Licensing: `.github/scripts/license-guard.sh` against `main`
3. **Manual review:** delegate to the **security-reviewer** subagent, pointing it at the highest-risk areas
   first: SSO (SAML/OIDC/LDAP/MFA), permission checks and IDOR, guest isolation, websocket fan-out, search,
   file upload/download, outbound HTTP (SSRF), raw SQL, admin endpoints, AI tool calls and LLM egress, audit log.
4. **Triage:** remove false positives, and explain each one you drop in a single line.
5. **Report:** write `security-audit-<YYYY-MM-DD>.md` with:
   - a summary (counts by severity, plus an overall risk rating)
   - a findings table (severity, location, issue, exploit scenario, fix, effort)
   - the top 5 fixes in priority order
   - a list of tools that were not available
6. Don't fix anything during an audit unless the user asks. Offer to open one fix branch per CRITICAL or HIGH finding.
