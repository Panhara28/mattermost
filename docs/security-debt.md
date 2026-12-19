# Security debt inherited from upstream

Findings our scanners report in code and dependencies **we inherited from upstream Mattermost**
(`ad500d6569`), not in our own work. PRs do not fail on these: `.github/workflows/security.yml` compares
each PR with its base and fails only on findings the PR **adds**
(`.github/scripts/scan-new-findings.sh`, semgrep `--baseline-commit`, gitleaks on the PR's commits).
The weekly scheduled run lists every finding in its job summary without failing; compare it with this
file.

Rules:

- A finding leaves this list when an upstream sync or an approved dependency bump fixes it. Bumping a
  dependency needs approval (CLAUDE.md, golden rule 5), one ticket per fix.
- Adding a finding to this list (accepting new debt) is a human decision, recorded here with a reason.
- Re-check this list after every monthly upstream sync (`docs/upstream-sync.md`).

Last full scan: 2026-12-19, branch `chore/agentic-sdlc-setup`.

## Priority: shipped server and webapp code

| Scanner | Where | Package | IDs | Severity | Notes |
|---------|-------|---------|-----|----------|-------|
| govulncheck | `server` | `golang.org/x/net` v0.63.0 | GO-2026-7051 | called by our code | **Fix first.** Fixed in v0.64.0. Needs approval for the bump. |
| trivy | `server/go.mod`, `server/public/go.mod` | `golang.org/x/net` | CVE-2026-97044, CVE-2026-97047 | HIGH | Same bump as above. |
| npm audit / trivy | `webapp` (production deps) | `dompurify` | GHSA-hrxw-jjj6-2g2j / CVE-2026-144292 | high | Sanitizer: matters for XSS. |
| npm audit / trivy | `webapp` | `marked` (<=4.0.9) | GHSA-5v2h-r2cx-5xgj, GHSA-rrrm-qjm4-v8hf, GHSA-x5pg-88wf-qq4p | high | Old markdown parser in a transitive dependency; check where it is used. |
| npm audit / trivy | `webapp` | `cross-spawn` | GHSA-ghv9-86vm-4v8m (critical), GHSA-m6qr-m48x-3xhh, GHSA-w3gc-668g-rf8f | critical/high | Build-time tool listed as a production dependency; check reachability. |
| npm audit / trivy | `webapp` | `js-yaml` | GHSA-2883-xcg3-v3hh, GHSA-52cp-r559-cp3m, GHSA-5p4m-2wfm-xmqj | high | |
| npm audit / trivy | `webapp` | `js-cookie` | GHSA-qjx8-664m-686j | high | |
| npm audit / trivy | `webapp` | `brace-expansion` | GHSA-3jxr-9vmj-r5cp, GHSA-6j4f-fj2g-mc7p, GHSA-mh99-v99m-4gvg, GHSA-qhr7-859c-m2p7, GHSA-rgw5-rvv9-x895 | high | ReDoS. |
| npm audit | `webapp` | `mattermost-webapp` | GHSA-r5gc-r4qf-2vh7 | critical | **Probably a false positive**: the advisory is for the published npm package of that name, which matches our workspace's own name. Confirm, then record the decision here. |

## Lower priority: build, docs, test and tooling (not in the shipped product)

| Scanner | Where | Findings | Notes |
|---------|-------|----------|-------|
| trivy | `docs/site/package-lock.json` | 53 HIGH, 7 CRITICAL | Docs site build. |
| trivy | `api/package-lock.json` | 29 HIGH, 4 CRITICAL | API reference build (handlebars, form-data, js-yaml, ...). |
| trivy | `e2e-tests/playwright/package-lock.json` | 24 HIGH, 1 CRITICAL | Test tooling. |
| trivy | `api/server/go.mod`, `tools/mattermost-govet/go.mod` | `golang.org/x/mod` CVE-2026-56864, CVE-2026-56865 | Dev tools. |
| trivy | `tools/sharedchannel-test/go.mod` | `golang.org/x/net` CVE-2026-97044, CVE-2026-97047 | Test tool. |
| trivy (misconfig) | upstream Dockerfiles: `server/build/Dockerfile.buildenv` (+`-fips`), `server/build/Dockerfile.{elasticsearch,opensearch}`, `server/build/docker-preview/Dockerfile`, `webapp/channels/build/Dockerfile`, `e2e-tests/**/Dockerfile.*` | 13 HIGH, 1 CRITICAL (DS-0002 runs as root, DS-0029 apt without `--no-install-recommends`, DS-0031 secrets in ENV) | We will ship our **own** Dockerfile (non-root, pinned, healthcheck); these upstream ones are not used for our images. |
| semgrep | upstream Go and webapp code (e.g. `server/channels/web/*`, `server/platform/shared/filestore/*`, webapp markdown/latex components) | 72 | Rules p/golang, p/react, p/owasp-top-ten. Review when we change those files; any finding a PR adds fails it. |
| gitleaks | upstream git history | 444 (fingerprints in `.gitleaksignore`) | Test fixtures, sample configs, API docs. None in our commits. The fingerprints match gitleaks v8.30.1 (pinned by digest in `security.yml`). |
