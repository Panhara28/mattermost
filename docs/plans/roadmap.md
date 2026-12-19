# Roadmap: Phase 0 → Phase 3

Status: **draft — awaiting approval** (2026-12-19). Detailed tickets:
[phase-1-professional.md](phase-1-professional.md) (P0 foundations + P1),
[phase-2-enterprise.md](phase-2-enterprise.md), [phase-3-enterprise-advanced.md](phase-3-enterprise-advanced.md).

One ticket per branch and PR (`feat/p<phase>-<id>-<name>`), following the `feature-workflow` skill. Every
feature is ours (plugin or service first), behind our own flag, off by default, and never touches Mattermost's
license checks.

## Sizes

S ≈ 1 engineer-week, M ≈ 2–3, L ≈ 4–8, XL ≥ 10 (or a milestone plan). Totals are rough planning numbers.

## Order and dependencies

### Wave 0 — foundations (block everything)

| ID | Ticket | Size | Risk | Depends on |
|----|--------|------|------|------------|
| P0-02 | Feature-flag and config framework | M | low | — |
| P0-01 | Branding module | M | low | — |
| P1-01 | Self-hosted deployment (Docker, PostgreSQL, file storage) | L | med | decisions |
| P0-03 | Audit-log framework | L | med | P0-02 |
| P0-04 | Permissions/RBAC foundation (narrows only, never widens) | M | med | P0-02, P0-03 |
| P0-05 | AI/LLM gateway service | L | high | P0-02..04, P1-01 |

### Wave 1 — Phase 1, Professional (≤ 250 users)

| ID | Ticket | Size | Risk | Depends on |
|----|--------|------|------|------------|
| P1-02 | SSO OIDC / OAuth 2.0 | L | high | P0-02, P0-03, P1-01 |
| P1-03 | SSO SAML 2.0 (brokered by Keycloak) | M (XL native) | med | P1-02 |
| P1-04 | MFA | M | med | P1-02 |
| P1-14 | Custom user groups | L | med | P0-04 |
| P1-05 | AD/LDAP user sync | L | med | P1-02, P1-14 |
| P1-09 | Channel controls: read-only, restricted, locked | M | med | P0-02..04 |
| P1-15 | Multi-language (29 locales already ship) | M | low | P0-01 |
| P1-10 | DevSecOps integrations | L | med | P0-03, P0-04 |
| P1-06 | Bring-your-own LLM bot | L | med | P0-05 |
| P1-07 | Multi-LLM | M | low | P1-06 |
| P1-08 | AI tool calling with the caller's permissions | L | high | P1-06, P0-04 |
| P1-11 | Group audio calls (LiveKit) | XL | high | P1-01, P0-02..04 |
| P1-12 | Screen sharing | M | med | P1-11 |
| P1-13 | Guest ("external") accounts | XL | high | P0-04, P1-09, P1-02 |

### Wave 2 — Phase 2, Enterprise

| ID | Ticket | Size | Risk | Depends on |
|----|--------|------|------|------------|
| P2-31 | Tamper-evident audit log | M | M | P0-03 |
| P2-21 | LLM management, per-user tokens | M | M | P0-05, P0-04 |
| P2-19 | AI tool policy controls | M | H | P0-04, P2-21 |
| P2-29 | Legal hold | M | H | P2-31, P0-03, P0-04 |
| P2-28 | Data retention | M | H | P2-29, P2-31, P0-02 |
| P2-30 | Compliance export / eDiscovery | L | M | P2-31, P2-29 |
| P2-26 | Granular RBAC | L | H | P0-04, P1-14 |
| P2-27 | LDAP group/team/channel sync | M/L | M | P1-05, P1-14, P0-04 |
| P2-16 | Playbooks with triggers | L | M | P0-02..04 |
| P2-17 | Playbook dashboards, AI retros | M | M | P2-16, P0-05, P2-21 |
| P2-18 | AI agents with MCP connector | L | H | P0-05, P1-06, P1-08, P2-19, P2-21 |
| P2-20 | AI search, summaries, briefings | L | M/H | P0-05, P2-21, P2-28, P2-29 |
| P2-22 | Out-of-band backup channel | L | M | P0-02, P0-03, P1-01 |
| P2-23 | Live transcription, call summaries | L | H | P1-11, P1-12, P0-05, P2-21, P2-28 |
| P2-24 | MS Teams federation | XL (M1 L) | H | P0-02..04 |
| P2-25 | Matrix / XMPP federation | XL (M1 L) | H | P2-24 |
| P2-32 | HA cluster (50k target) | XL (M0 S … M3 XL) | H | P1-01 |

### Wave 3 — Phase 3, Enterprise Advanced

| ID | Ticket | Size | Risk | Depends on (main) |
|----|--------|------|------|-------------------|
| P3-36 | Channel attributes driving banners | M | M | P0-04, P0-03 |
| P3-34 | Classification banners | M | M | P3-36 |
| P3-33 | ABAC (clearance, program, device, revocation) | XL (M1 L) | H | P0-04, P2-26, P3-36 |
| P3-35 | Program masking | L | H | P3-33 |
| P3-37 | Burn-on-read | M | M | P2-29 (precedence) |
| P3-38 | Spillage handling | L | H | P3-34, P2-28 core API, P2-31 |
| P3-41 | LLM model fallback | S–M | L | P0-05, P2-21, P3-34 |
| P3-44 | Automatic translation | M | M | P0-05, P3-34 |
| P3-45 | Anonymous URLs for mission partners | S–M | L | P0-02 |
| P3-40 | M365 Local / GCC High | M | M | P1-02, P2-24 |
| P3-39 | Air-gap / offline with resync | XL (M1 M) | H | P1-01, P2-31 |
| P3-42 | Secure mobile | XL (M1 L) | H | mobile fork decision |
| P3-43 | Intune MAM | L | H | P3-42 |
| P3-46 | 200k concurrent users | XL (M1 M) | H | P2-32 |

## Very large items and their first milestone

| Item | First milestone (what we commit to first) |
|------|-------------------------------------------|
| P1-11 Calls | 1:1 and small-group audio on a self-hosted LiveKit, no recording |
| P1-13 Guests | External users confined to invited channels through hooks; directory hiding later |
| P2-24 / P2-25 Federation | One-way-then-two-way text bridge for one platform (Matrix via mautrix-go first) |
| P2-32 HA | M0 measure single-node ceiling; M1 active/standby. Active-active only after decision 3 below |
| P3-33 ABAC | Clearance + program enforced through channel membership, with revocation; no core change |
| P3-39 Air-gap | Offline install with a CI test proving zero outbound connections |
| P3-42 Mobile | Server policy endpoint + Android screenshot block + biometric lock + remote wipe |
| P3-46 200k | Load-test harness and a measured baseline at 50k |

## Where clean-room is risky, or adopting open source beats building

- **SAML, LDAP, MFA enforcement:** broker through **Keycloak** (Apache-2.0) instead of native implementations.
- **Calls / screen share:** **LiveKit** (Apache-2.0) SFU; do not look at Mattermost's Calls plugin.
- **Federation:** **mautrix-go** (MPL-2.0) for Matrix; evaluate matteridge (AGPL-3.0) for XMPP.
- **Policy engine (ABAC):** **OPA** (Apache-2.0) or cedar-go (Apache-2.0).
- **Transcription:** Whisper / whisper.cpp (MIT). **Translation:** LibreTranslate / Argos (AGPL/MIT; check each model).
- **Highest clean-room risk** (Mattermost sells these and has in-tree hooks, gates or UI for them): ABAC
  (`access_control*.go`, PDP/PAP interfaces), classification markings and channel banners, data retention,
  compliance export, custom groups, guest accounts, shared channels, playbooks, AI agents. Design these only from
  public standards and public docs; the planners recorded the license gates they found so we avoid them.

## Team estimate

- Waves 0–1 (Phase 1): ~45–60 engineer-weeks. With 4 engineers (2 Go, 1 full-stack/React, 1 DevOps/security):
  ~4–5 months. Calls and guests dominate.
- Wave 2 (Phase 2): ~70–90 engineer-weeks without active-active HA; add 6–12 months for C-4 active-active.
  5–6 engineers (+1 AI/ML, +1 compliance-focused): ~5–7 months.
- Wave 3 (Phase 3): ~60–80 engineer-weeks plus the mobile fork (separate team of 2 mobile engineers).
- Plus throughout: 1 security engineer part-time for reviews, and a legal/licensing reviewer per sign-off item.

## Out of scope: business and compliance tasks (not code)

- Vendor support contracts and SLAs.
- FIPS 140-3 validation and official DISA STIG images. We can use FIPS-capable crypto modules (Go's FIPS mode)
  and harden images, but certification is a separate formal process.
- ISO 27001, SOC 2, GDPR, NIS2, DORA compliance: organizational audits. Our audit log, retention, legal hold and
  export features support them, but do not make an organization compliant.

## Decisions needed before Phase 1 starts

See the "Decisions" tables at the top of each phase file for the full lists. The ones that block Wave 0/1:

1. **Enterprise code in the binary.** CC-001 (done, pending your approval of the setup PR) stops the
   `sourceavailable` tag. Also approve P1 C-01 (drop `main.go`'s blank import of `server/v8/enterprise`), our own
   Dockerfile, and an **empty prepackaged-plugin list** (upstream bundles Calls, Agents, Legal Hold, ...).
2. **Licensing approach for gated features.** Confirm the rule the planners applied: never flip a
   `license.Features` gate or register into a gated `einterfaces` hook; build beside it (plugin, service, or new
   deny-only seams). Get one legal review of every ticket marked "licensing".
3. **Scale target.** 50k (P2-32) and 200k (P3-46) need clustering, Redis, read replicas and Elasticsearch, all
   license-gated in TE. Choose: accept a measured single-node ceiling, shard by tenant, or fund new seam C-4.
4. **Keycloak** as the identity broker for SAML, LDAP federation and MFA enforcement.
5. **LiveKit** for calls/screen share; **Ollama or vLLM** for self-hosted models; GPU availability; each model's
   weights license.
6. **Approve core changes** P1 C-01…C-04 (and later P2 C-1…C-4, Phase 3 hooks); merge duplicates (P1 C-04 =
   P2 C-3 deny overlay; P2 C-1 = P3 spillage delete API).
7. **Mobile and desktop.** Support the official mobile app in Phase 1? (Plugin UIs don't show there.) Fork
   `mattermost-mobile` later for P3-42/43 after a license check.
8. **Product name, logo, colors** to replace `<OUR_PRODUCT_NAME>`, and the trademark review of ~416 English
   strings.
9. **Dependency policy.** Who approves new Go modules / npm packages / images, and the allowed licenses
   (AGPL-compatible: MIT, BSD, Apache-2.0, MPL-2.0, AGPL/GPL-3.0).
10. **Upstream sync PRs vs. the required Claude security review.** A monthly merge changes thousands of files;
    the review cannot read them all. Proposal: sync PRs get a human review plus the license guard, and an admin
    bypass of the Claude check (documented in `docs/upstream-sync.md`).
