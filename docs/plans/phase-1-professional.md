# Phase 0 + Phase 1 plan: foundations and the Professional tier (≤250 users)

Status: **draft — awaiting approval** (2026-12-19). Nothing here is built yet.

## Goal

Ship `<OUR_PRODUCT_NAME>`, built from the AGPL/Apache Team Edition source in this repository, with our own clean-room versions of the Professional-tier features: SSO (OIDC, SAML), MFA enforcement, LDAP sync, self-hosted AI with permission-scoped tool calls, channel controls, security-tool integrations, group calls and screen sharing, guest accounts, custom groups and 20+ languages. Every feature is a plugin (`plugins/<name>/`) or a service (`services/<name>/`), is **off by default** behind our own flag, and writes an audit event for every admin or state-changing action. Core changes are rare, small and recorded in `docs/core-changes.md`.

We never unlock, fake, patch or bypass a Mattermost license check, and we never register implementations into license-gated `einterfaces` to make a gate pass. Where the natural hook is license-gated, the ticket names the gate and proposes another route.

## How this plan was checked

Claims below were verified against this checkout (`main` at `ad500d6569`). Clean-room rules held: nothing under `server/enterprise/`, `LICENSE.enterprise`, `../enterprise/` or any Mattermost plugin source was opened. No file with a Source Available header was opened.

Key facts found:

| Area | What the code says |
| --- | --- |
| Plugin server hooks | `server/public/plugin/hooks.go`: `ServeHTTP` (:128), `ExecuteCommand` (:134), `UserHasBeenCreated` (:139), `UserWillLogIn` can reject a login (:145), `UserHasLoggedIn` (:150), `MessageWillBePosted` (:166), `MessageWillBeUpdated` (:179), `ChannelWillBeArchived` (:237), `ChannelMemberWillBeAdded` (:247), `TeamMemberWillBeAdded` (:269), `FileWillBeUploaded` (:294), `ConfigurationWillBeSaved` (:395), `UserHasBeenDeactivated` (:428), `OnSAMLLogin` (:513, only fired by core SAML, which is licensed), `ChannelWillBeUpdated` (:526). **No hook replaces password/MFA authentication**; no hook can add a second login step. |
| Plugin API | `server/public/plugin/api.go`: `RegisterCommand` (:34), `CreateUser` (:125), `CreateSession`/`RevokeSession` (:217, :229), `UpdateUserActive` (:294), `RegisterChannelGuard` (:547), `RemoveReaction` (:721), `KVSet*` (:1024, :1051), `PublishWebSocketEvent` (:1106), `HasPermissionTo/ToTeam/ToChannel` (:1112–1126), `CreateBot`/`EnsureBotUser` (:1174, :1346), `PluginHTTP` inter-plugin calls (:1214), `SendPushNotification` (:1381), `UpdateUserAuth` (:1390), `CreateGroup`/`UpsertGroupMember(s)` (:1545, :1526), `UpdateUserRoles` (:1607), `LogAuditRec` (:1884). Plugins get a raw `*sql.DB` through `server/public/pluginapi/store.go:30` (`GetMasterDB`). |
| Plugin HTTP auth | `server/channels/app/plugin_requests.go:201–305`: core strips spoofed `Mattermost-User-Id`/`Mattermost-Plugin-ID`, validates CSRF for cookie sessions, and only then sets `Mattermost-User-Id`. |
| Fail-closed channel hooks | `server/channels/app/guarded_hooks.go`: a channel claimed with `RegisterChannelGuard` rejects posts, edits, member adds, channel updates, scheduled posts, drafts and restores when the guarding plugin is inactive or errors. |
| Webapp plugin slots | `webapp/channels/src/plugins/registry.ts`: `registerRootComponent` (:179), `registerChannelHeaderButtonAction` (:314), `registerCallButtonAction` (:396), `registerPostTypeComponent` (:444), `registerSlashCommandWillBePostedHook` (:1148), `registerAdminConsolePlugin` (:1224), `registerAdminConsoleCustomSetting` (:1250). Pre-auth bundles exist (`server/public/model/manifest.go:253`), but the **login page has no plugin slot**: `webapp/channels/src/components/login/login.tsx:169–240` builds a fixed list of providers. |
| OAuth/OIDC | `einterfaces/oauthproviders.go:47` registry; only GitLab is registered in this tree (`server/channels/app/oauthproviders/gitlab/gitlab.go:33`); `app/oauth.go:780–797` switches to the `openid` provider (absent) when the scope contains `openid`. **GitLab is not free here either:** `server/config/client.go:438–443` (`GenerateLimitedClientConfig`) sends the GitLab and OpenID login buttons only when `license.Features.OpenId`; the System Console OAuth page is hidden without a license (`admin_definition.tsx:5398–5402`). |
| MFA | TOTP enrolment and checking are free: `server/platform/shared/mfa/` and `app/authentication.go:451` `CheckUserMfa`. **Enforcement is gated**: `app/authentication.go:473` `MFARequired` returns early without `license.Features.MFA`; `config/client.go:419` and `admin_definition.tsx` (~:4794, `it.licensedForFeature('MFA')`) hide it. Passkeys are gated: `api4/passkey.go:73` `requirePasskeyFlagAndLicense`. |
| LDAP | `einterfaces/ldap.go:11`; every handler in `api4/ldap.go` (:49, :69, :88, :113, …) checks `license.Features.LDAP`/`LDAPGroups`; login needs `a.Ldap() != nil && license.Features.LDAP` (`app/authentication.go:554`). |
| SAML | `einterfaces/saml.go`; the login button needs `license.Features.SAML` (`config/client.go:409`). |
| Guests | Guest sign-in refused without a license: `api4/user.go` `checkUserMaySignIn` (~:2338); guest invites `api4/team.go:1750`; guest sign-up `api4/user.go:279`; demote `api4/user.go:~3596`; guest role permissions `api4/role.go:168–200`. |
| Custom groups | `api4/group.go:1593` (`licensedAndConfiguredForGroupBySource`) needs `MinimumProfessionalLicense`; plugin-sourced groups need `LDAPGroups` (:1589); **group @-mentions** are gated in `app/notification.go:1519–1521` `allowGroupMentions`. |
| Channel moderation | `api4/channel.go:3390` and `:3429` refuse without a license. Permission schemes: `api4/scheme.go:35`. |
| Audit | Basic file audit is free (`ExperimentalAuditSettings`, `app/audit.go:141`); advanced targets need `license.HasAdvancedLogging()` (`app/server.go:697`). |
| Branding | `TeamSettings.SiteName` (`model/config.go:2808`, default `"Mattermost"` at :159), `EnableCustomBrand`/`CustomBrandText`/`CustomDescriptionText` are **not** gated (`config/client.go:393–395`); brand image upload has no license check (`api4/brand.go`). Support/about links default to mattermost.com (`model/config.go:192–193`). `"Mattermost"` appears on 290 lines of `server/i18n/en.json` and 495 of `webapp/channels/src/i18n/en.json`. |
| i18n | Webapp ships 29 non-English catalogs plus `en-AU` (`webapp/channels/src/i18n/`), server 31 files (`server/i18n/`); `LocalizationSettings.AvailableLocales` (`model/config.go:3154`). No Khmer (`km`). |
| Build | `server/cmd/mattermost/main.go:16` imports `server/v8/enterprise` **unconditionally**, so a Team Edition binary built from this tree compiles that source-available package. `server/Makefile:163–177` bundles prepackaged Mattermost plugins (Calls, Agents, Playbooks, Boards, Legal Hold, …); `server/build/Dockerfile:13` downloads the enterprise package by default. |
| Reserved IDs | `model/plugin_constants.go:10,13` (`com.mattermost.calls`, `mattermost-ai`) are special-cased by core (`app/agents_bridge.go`). |

## Decisions / open questions

| # | Question | Proposal | Sign-off |
| --- | --- | --- | --- |
| 1 | `main.go:16` compiles the in-tree source-available `server/enterprise` package into every binary. | Core change C-01: drop that import in our build (build tag or delete line), prove the TE build still links, ship only that binary. | **licensing**, core |
| 2 | Prepackaged Mattermost plugins (`Makefile:163–177`) and `MM_PACKAGE` in `build/Dockerfile:13`. | Build with `PLUGIN_PACKAGES=` (empty) and our own Dockerfile from source; never download Mattermost release tarballs. | licensing |
| 3 | Identity: build OIDC, SAML, LDAP and MFA ourselves, or adopt an IdP? | **Adopt Keycloak** (Apache-2.0) as the bundled IdP/broker. We build one OIDC relying-party plugin; SAML, LDAP federation and MFA enforcement for SSO users live in Keycloak. | dependency |
| 4 | Login page has no plugin slot. | Core change C-02: a small `registerLoginOption` slot in `registry.ts` + `login.tsx`, shown only for pre-auth plugins, gated by our config. Alternative: our plugin serves its own `/plugins/<id>/login` page and the admin points `CustomDescriptionText` at it (no core change, worse UX). | core, **licensing** |
| 5 | Plugin data. | Plugins own tables prefixed `ourp_<plugin>_` through `GetMasterDB`, with their own migrations; no edits to core tables. | schema |
| 6 | Where flags, audit and RBAC live. | One **foundation plugin** (`plugins/foundation`) owns them; a shared Go module `libs/ourkit` and TS package `libs/ourkit-web` give every plugin the same client. Feature plugins refuse to activate without it. | — |
| 7 | Plugin IDs and signing. | IDs under our reverse domain (`<org>.<name>`), never `com.mattermost.*` or `mattermost-ai`. Our own GPG key in `PluginSettings.SignaturePublicKeyFiles`; keep `RequirePluginSignature` on. | auth-crypto |
| 8 | MFA enforcement is license-gated (`MFARequired`). | Enforce MFA in Keycloak for SSO users (real enforcement). For local password users: free TOTP + plugin "soft enforcement" (P1-04). A new core enforcement hook is the alternative and needs licensing sign-off. | **licensing** |
| 9 | Guest sign-in is license-gated. | Our "external user" is a normal account confined by our plugin, never `system_guest` (P1-13). | **licensing** |
| 10 | Group mentions and custom-group REST are license-gated. | Our groups plugin has its own UI and notifies through a bot reply (P1-14); no change to `allowGroupMentions`. | **licensing** |
| 11 | SFU for calls. | **LiveKit** server (Apache-2.0) as a separate container; plugin mints room tokens. | dependency |
| 12 | LLM runtime. | Our gateway speaks the OpenAI-compatible API; default upstream **Ollama** (MIT) for CPU/small GPU, **vLLM** (Apache-2.0) when a GPU server exists. Is a GPU available? | dependency |
| 13 | Mobile and desktop apps. | Phase 1 targets the web and desktop clients. Plugin UIs do not run in the mobile app; server-side enforcement (hooks) still applies there. Confirm. | — |
| 14 | Khmer and other new locales. | 29 locales already ship, so "20+" is met. Adding `km` needs a core `i18n.ts` entry and a translation run on a `translations/*` branch. Do you want it? | core |
| 15 | Upstream sync. | Rebase on upstream monthly; each core change is a separate commit listed in `docs/core-changes.md` with a test. | — |
| 16 | Trademark. | `LICENSE.txt` requires approval to use the Mattermost mark: all user-visible "Mattermost" must go before any external release (P0-01). | legal |

## Dependencies and order

```
Wave 0 (blocks all): P0-02 flags → P0-03 audit → P0-04 RBAC;  P0-01 branding;  P1-01 deployment
Wave 1: P1-02 OIDC (Keycloak) · P1-09 channel controls · P1-14 groups · P1-15 i18n · P0-05 AI gateway
Wave 2: P1-03 SAML · P1-04 MFA · P1-05 LDAP · P1-06 LLM bot · P1-10 DevSecOps
Wave 3: P1-07 multi-LLM · P1-08 AI tools · P1-11 calls · P1-13 guests
Wave 4: P1-12 screen sharing
```

| Ticket | Depends on |
| --- | --- |
| P0-01 | — |
| P0-02 | — |
| P0-03 | P0-02 |
| P0-04 | P0-02, P0-03 |
| P0-05 | P0-02, P0-03, P0-04, P1-01 |
| P1-01 | decisions 1, 2 |
| P1-02 | P0-02, P0-03, P1-01 |
| P1-03, P1-04, P1-05 | P1-02 (P1-05 also P1-14) |
| P1-06 | P0-05 |
| P1-07 | P1-06 |
| P1-08 | P1-06, P0-04 |
| P1-09 | P0-02, P0-03, P0-04 |
| P1-10 | P0-03, P0-04 |
| P1-11 | P1-01, P0-02, P0-03, P0-04 |
| P1-12 | P1-11 |
| P1-13 | P0-04, P1-09, P1-02 |
| P1-14 | P0-04 |
| P1-15 | P0-01 |

---

# Phase 0 — Foundations

### P0-01 Branding module

**Goal and acceptance criteria**
1. One file, `branding/brand.json` (name, short name, logo SVG/PNG paths, favicon set, primary/accent colours, support/about/help/privacy/terms URLs, support email), drives every branded surface.
2. After `make brand`, a fresh install shows `<OUR_PRODUCT_NAME>` in the browser title, login page, About dialog, emails, PWA manifest and favicon; no Mattermost logo is visible on those screens.
3. Defaults for `TeamSettings.SiteName`, `SupportSettings.*Link`, `SupportEmail` and `EnableCustomBrand` come from `brand.json` on first boot; an admin can still change them in the System Console.
4. `make brand-check` lists every remaining user-visible "Mattermost" string (both `en.json`, `server/templates/`, webapp TSX literals, `manifest.json`) and fails CI when the count rises above a checked-in baseline.
5. Technical identifiers are untouched: Go module paths, `/api/v4`, `MM_*` env vars, `MMAUTHTOKEN` cookie, plugin API names.

**Approach** — mostly configuration and build assets, plus one small core change.
- Free settings first: `SiteName` (`model/config.go:2808`), `EnableCustomBrand`/`CustomBrandText`/`CustomDescriptionText` (not gated, `config/client.go:393–395`), brand image (`api4/brand.go`, no license check).
- Core change C-03: `SetDefaults` reads defaults from an embedded `brand_defaults.json` instead of literals at `model/config.go:159, 192–193`. Small, isolated, no behaviour change when the file holds today's values.
- Build step swaps static assets (`webapp/channels/src/images/`, favicons, `manifest.json`) from `branding/assets/`.
- i18n strings: change only `en.json` (`"Mattermost"` → `{siteName}` placeholder or our name); other locales are fixed by our own translation run (repo rule, `i18n/README.md`).

**Design**
- `branding/brand.json` schema validated by a JSON Schema in CI; colours drive the default theme in `webapp/channels/src/utils/constants` (theme only, no layout change).
- No DB change, no API, no permissions. UI: none new.

**Open-source building blocks** — none beyond existing tooling. (`svgo`, MIT, for asset optimisation — needs approval.)

**Security and threat model**
- S: a fake support URL in a forged config → URLs validated `https://` only; links rendered with `rel="noopener noreferrer"` (existing).
- T: brand assets replaced in the image → assets hashed in the build manifest.
- I: none (no secrets).
- D/E: none.

**Tests** — unit: `SetDefaults` with and without `brand_defaults.json`; snapshot of the generated client config. e2e (Playwright): login page and About dialog show our name and logo. `brand-check` runs in CI.

**Dependencies** — none. **Size** M. **Risk** low (large string churn, low logic risk).
**Needs human sign-off** — core change (C-03), trademark/legal (decision 16).
**Out of scope** — mobile and desktop app rebranding; marketing site; renaming code identifiers.
**Steps** — 1 `brand.json` + schema; 2 C-03 defaults; 3 asset swap target; 4 `brand-check` + baseline; 5 `en.json` pass for top 50 visible strings.

### P0-02 Feature-flag and config framework

**Goal and acceptance criteria**
1. Every feature in this plan has a flag key `<plugin>.<feature>` that is **off** when absent, unknown or unreadable.
2. Admins see and change flags on one System Console page; a change takes effect within 5 s on every node without restart.
3. Each flag change writes one audit event (P0-03) with old and new value and the actor.
4. Feature plugins refuse to activate (with a clear log line) when the foundation plugin is missing or older than their declared minimum.
5. Plugins ship disabled: none appears in `PluginSettings.PluginStates` as enabled in our default config.

**Approach** — plugin (`plugins/foundation`), no core change. Flags live in the foundation plugin's own config (`PluginSettings.Plugins[<id>].flags`), which core already stores, validates (`ConfigurationWillBeSaved`, `hooks.go:395`) and propagates across the cluster (`OnConfigurationChange`). Other plugins read them via `libs/ourkit/flags`, which calls the foundation's `GET /flags` over `PluginHTTP` (`api.go:1214`) and caches for 5 s; on any error the answer is **off**.

**Design**
- Config: `flags: {"<key>": {"enabled": bool, "teams": [ids]?}}`; registry of known keys per plugin, declared in each manifest's `props.ourFlags`.
- API (foundation, `ServeHTTP`): `GET /api/v1/flags` (any authenticated user or plugin, returns effective booleans only); `PUT /api/v1/flags/{key}` (system admin, CSRF via core).
- UI: `registerAdminConsolePlugin` page "Features" with a toggle per key and a per-team scope.
- Permissions: write requires `manage_system` (`HasPermissionTo`, `api.go:1112`) — RBAC (P0-04) may later delegate.

**Open-source building blocks** — none (stdlib).

**Security and threat model**
- S: another plugin forging a flag change → `PUT` only for user requests; inter-plugin calls (`Mattermost-Plugin-ID` header) are read-only.
- T: hand-edited `config.json` → `ConfigurationWillBeSaved` rejects unknown keys and non-boolean values.
- R: every change audited (P0-03).
- D: flag lookups cached; foundation down → features off (fail closed).
- E: per-team scope cannot widen a global off.

**Tests** — unit: default-off for missing/unknown/corrupt; cache expiry. Integration (plugin test helper): two plugins, flag flip, both see it within 5 s. e2e: toggle in console, feature button appears/disappears. Security: non-admin `PUT` → 403; inter-plugin `PUT` → 403.

**Dependencies** — none. **Size** M. **Risk** low.
**Needs human sign-off** — none (no schema, no core).
**Out of scope** — percentage rollouts, per-user flags, A/B testing.
**Steps** — 1 `libs/ourkit/flags`; 2 foundation plugin skeleton + config validation; 3 API; 4 admin page; 5 activation check in a sample plugin.

### P0-03 Audit-log framework

**Goal and acceptance criteria**
1. Every admin action and every state change made by our plugins/services writes exactly one audit event: who (user/bot/service), what (`<plugin>.<object>.<verb>`), target, team/channel, outcome, time, client IP, and an allow-listed metadata map.
2. A plugin's own DB change and its audit row commit in the same transaction; if the audit insert fails, the change is rolled back.
3. Events are tamper-evident: each row carries `hash = SHA-256(prev_hash || canonical(row))`; `GET /audit/verify` reports the first broken link.
4. Secrets, tokens, message bodies and LLM prompts never appear in events (enforced by an allow-list per action, not a deny-list).
5. Admins (and the `our_auditor` role from P0-04) can filter and export events as JSONL; export itself is audited.
6. Each event is also mirrored to core's audit log through `LogAuditRec` (`api.go:1884`), so file/syslog targets already configured in core receive it.

**Approach** — plugin (`plugins/foundation`) owns the table and API; `libs/ourkit/audit` gives plugins `audit.Record(tx, Event)` for same-transaction writes and `audit.Emit(Event)` (via `PluginHTTP`) when there is no transaction. Services write through the foundation's authenticated service endpoint. No core change: core admin actions are already audited by core (`auditRec` in `api4`), and basic file audit is free (`app/audit.go:141`). We do not touch advanced logging (`app/server.go:697`, licensed).

**Design**
- Migration `ourp_audit_event`: `id uuid(v7) PK`, `at timestamptz(3)`, `actor_type`, `actor_id`, `session_id_hash`, `ip inet`, `action varchar(96)`, `target_type`, `target_id`, `team_id`, `channel_id`, `outcome` (`success|denied|error`), `meta jsonb` (≤4 KB), `prev_hash bytea`, `hash bytea`; indexes on `(at)`, `(action, at)`, `(actor_id, at)`. Hash chain serialised with `pg_advisory_xact_lock`.
- Config: retention days (default 365), export row cap.
- API: `GET /api/v1/audit?from&to&action&actor` (paged, `c.Params`-style limits ≤200), `GET /api/v1/audit/export`, `GET /api/v1/audit/verify`.
- UI: System Console page "Audit log" (table + filters + export).

**Open-source building blocks** — `golang-migrate/migrate` (MIT) or `pressly/goose` (MIT) for plugin migrations — needs approval.

**Security and threat model**
- S: forged actor → actor comes from `Mattermost-User-Id` set by core after CSRF (`plugin_requests.go:291–305`) or the plugin ID header, never from the body.
- T: rows edited by someone with DB access → hash chain + verify endpoint; optional daily export of the head hash to an external store. (Grants cannot stop it: plugins share core's DB user. Recorded as a risk.)
- R: same-transaction write means no unaudited change.
- I: allow-listed `meta`; IP stored, user agent truncated; export admin-only.
- D: insert path is one indexed row; export paged and capped.
- E: read requires `manage_system` or `our_auditor`.

**Tests** — unit: canonical serialisation, hash chain, allow-list drops unknown keys. Integration (Postgres via `make start-docker`): rollback when audit insert fails; concurrent writers keep the chain linear. Security: canary secrets in metadata never stored; non-admin 403. e2e: console filter/export.

**Dependencies** — P0-02. **Size** L. **Risk** med (shared table, concurrency).
**Needs human sign-off** — schema (new table), dependency (migration lib).
**Out of scope** — SIEM connectors, WORM storage, auditing core actions twice.
**Steps** — 1 migration lib + `ourp_audit_event`; 2 `ourkit/audit` + same-tx writer; 3 hash chain + verify; 4 API + export; 5 console page; 6 `LogAuditRec` mirror; 7 canary tests.

### P0-04 Permissions/RBAC foundation

**Goal and acceptance criteria**
1. Every plugin endpoint and slash command checks **core permission AND our permission**; our layer can only narrow, never widen, what core allows.
2. Plugins declare permissions in code (`<plugin>.<resource>.<action>`); unknown permissions are denied.
3. Built-in roles: `our_feature_admin:<plugin>`, `our_auditor`, plus "system admin has everything". Admins can assign roles to users or to our groups (P1-14) at system, team or channel scope.
4. Assignment changes are audited and take effect within 5 s.
5. A single helper `rbac.Require(ctx, perm, scope)` is the only way handlers check access; a CI scan fails if a `ServeHTTP` route lacks it.

**Approach** — plugin (foundation) + `libs/ourkit/rbac`. Core custom roles and permission schemes are license-gated (`api4/scheme.go:35`; guest roles `api4/role.go:168–200`), so we **do not** use them; we store our own assignments. Core checks use `HasPermissionTo/ToTeam/ToChannel` (`api.go:1112–1126`).

**Design**
- Migration `ourp_role_assignment(id, principal_type user|group, principal_id, role, scope_type system|team|channel, scope_id, created_by, created_at)`; unique on all but ids/timestamps.
- Roles → permissions map in code (versioned), not in the DB.
- API: `GET/POST/DELETE /api/v1/roles/assignments` (system admin); `GET /api/v1/me/permissions?scope=` for the webapp.
- UI: console page "Roles" (assign by user/group, scope picker).
- Request identity: only `Mattermost-User-Id` from core; requests carrying `Mattermost-Plugin-ID` act as that plugin and are allowed only on routes marked `interPlugin`.

**Open-source building blocks** — build it (small). Considered `casbin` (Apache-2.0): more than we need. Needs approval if chosen.

**Security and threat model**
- S: header spoofing → core strips both headers (`plugin_requests.go:201–205`).
- T: assignment edits → admin-only, audited.
- R: audited.
- I: `/me/permissions` returns only the caller's.
- D: cached per user 5 s.
- E: the AND rule; deny on cache/DB error; route scan in CI; deactivated users (`UserHasBeenDeactivated`, `hooks.go:428`) lose assignments.

**Tests** — unit: AND rule truth table; scope inheritance (system > team > channel). Integration: deactivated user denied. Security: every route without `Require` fails the scan; fuzz on scope ids.

**Dependencies** — P0-02, P0-03. **Size** M. **Risk** med.
**Needs human sign-off** — schema.
**Out of scope** — editing core roles; ABAC; per-attribute policies.
**Steps** — 1 `ourkit/rbac` + AND helper; 2 table + API; 3 route scan; 4 console page.

### P0-05 AI/LLM gateway

**Goal and acceptance criteria**
1. A service `services/llm-gateway` is the only component that talks to models. Plugins never hold model credentials.
2. Upstreams come from an admin allow-list of base URLs; by default only private/loopback addresses are accepted. A public endpoint needs an explicit "allow external provider" switch per upstream, which is audited and shown as a warning banner to users of that model.
3. Per-user and global limits on requests/min, tokens/day and cost/day; a request that could exceed the remaining budget (input + `max_tokens`) is refused before it is forwarded.
4. Requests carry the calling user's id; tool calls are never executed by the gateway (they are returned to the plugin, which runs them with the user's permissions — P1-08).
5. Prompts and completions are not logged; usage rows record user, model, tokens, cost, latency, outcome.
6. Feature flag `ai.gateway` off ⇒ gateway refuses everything.

**Approach** — separate service (Go), because model traffic is long-lived, streaming and resource-heavy and must be isolated from the chat server. Plugins call it over mTLS on an internal network with a per-plugin credential. Building our own small gateway beats adopting LiteLLM (MIT core, but with a separately-licensed enterprise directory and a much larger surface).

**Design**
- API (OpenAI-compatible subset): `POST /v1/chat/completions` (streaming SSE), `GET /v1/models`; admin: `PUT /admin/upstreams`, `PUT /admin/limits`, `GET /admin/usage`.
- Request body allow-list (model, messages, tools, tool_choice, temperature, max_tokens, stream); everything else refused. `max_tokens` required and capped per model.
- Storage: own Postgres schema `llmgw` (separate DB user): `upstream`, `model`, `limit`, `usage` (+ reservation rows). Secrets for upstream API keys from files/env, never in DB or responses.
- Egress: DNS resolved once, IP re-checked against the allow-list (no DNS rebinding); redirects refused; per-call timeout.
- Admin UI: in the AI plugin (P1-06) console page, which proxies to the gateway admin API.

**Open-source building blocks** — `sashabaranov/go-openai` (Apache-2.0) or hand-written client; `golang.org/x/time/rate` (BSD-3) — needs approval.

**Security and threat model**
- S: a caller impersonating another user → user id comes from the plugin (after core auth), signed with the plugin credential; gateway trusts only that.
- T: prompt injection to exfiltrate via a "URL fetch" → gateway exposes no server-side tools; egress only to allow-listed upstreams.
- R: usage rows + P0-03 audit of admin changes.
- I: no prompt logging; external providers off by default; per-upstream data-handling warning.
- D: budgets, concurrency cap per user, request size cap (256 KB).
- E: admin API only on a Unix socket/admin port reachable from the plugin host, mTLS + admin credential.

**Tests** — unit: allow-list, budget reservation under parallel requests, SSRF (private-IP, rebinding, redirect). Integration: Ollama container in CI. Security: canary prompts never in logs; oversize/unknown fields refused.

**Dependencies** — P0-02, P0-03, P0-04, P1-01. **Size** L. **Risk** high (cost, data exposure).
**Needs human sign-off** — dependency, auth-crypto (mTLS, credentials), schema (own DB).
**Out of scope** — embeddings/RAG, fine-tuning, image models.
**Milestone 1** — non-streaming chat, one upstream, global limits only.
**Steps** — 1 service skeleton + config; 2 upstream allow-list + SSRF guard; 3 chat + streaming; 4 budgets; 5 usage + admin API; 6 mTLS.

---

# Phase 1 — Professional (≤250 users)

### P1-01 Self-hosted deployment (Docker, PostgreSQL, file storage)

**Goal and acceptance criteria**
1. `deploy/compose/` brings up our server (built from source), PostgreSQL 16, file storage, reverse proxy with TLS, and optional Keycloak, LiveKit and LLM gateway profiles with one command.
2. The image is built from this repo with `BUILD_ENTERPRISE=false`, `PLUGIN_PACKAGES=` empty and decision 1 applied; a CI check fails if the binary contains the `server/v8/enterprise` package path or any prepackaged Mattermost plugin.
3. Our plugins are bundled and signed with our key; `RequirePluginSignature` stays on.
4. Containers run as non-root, read-only root FS where possible, no Docker socket mounted, secrets via files.
5. Backup/restore scripts (Postgres dump + file store) are tested by a restore drill in CI.
6. Sized and documented for 250 users on one host (4 vCPU / 8 GB baseline, plus extra for calls/LLM).

**Approach** — deployment artefacts, plus core change C-01 (decision 1). Our own multi-stage Dockerfile, not `server/build/Dockerfile` (which downloads `mattermost-enterprise-linux`, `:13`).

**Design**
- Services: `app`, `postgres`, `minio` *or* local volume, `caddy`, profiles `idp` (Keycloak + its DB), `calls` (LiveKit + coturn), `ai` (gateway + Ollama).
- Config via `MM_*` env and a mounted `config.json` with `ReadOnlyConfig`-style lockdown for security settings.
- Networks: `edge` (proxy), `app`, `data` (DB/storage, internal), `ai` (internal).

**Open-source building blocks** (each needs approval) — PostgreSQL (PostgreSQL License); Caddy (Apache-2.0) or nginx (BSD-2); file storage: local volume by default, or SeaweedFS (Apache-2.0) / MinIO (AGPL-3.0; note its community edition has dropped features and binaries — prefer SeaweedFS or Garage, AGPL-3.0); `restic` (BSD-2) for backups.

**Security and threat model**
- S: TLS everywhere at the edge; HSTS.
- T: signed images (cosign, Apache-2.0) and signed plugins.
- R: deploy actions logged; config changes audited by core + P0-03.
- I: DB and storage on internal networks only; secrets as files, never in images.
- D: proxy rate limits on `/api/v4/users/login` and plugin webhooks.
- E: non-root, dropped capabilities, `no-new-privileges`.

**Tests** — CI: build image, `docker compose up`, smoke (login, post, upload, plugin active); image scan (Trivy, Apache-2.0); restore drill. Security: enterprise-path and prepackaged-plugin checks.

**Dependencies** — decisions 1, 2, 7. **Size** L. **Risk** med.
**Needs human sign-off** — core change (C-01), licensing (decisions 1–2), dependencies.
**Out of scope** — Kubernetes/Helm, HA cluster, managed cloud.
**Steps** — 1 C-01 + build check; 2 Dockerfile; 3 compose base; 4 profiles; 5 backup/restore; 6 sizing docs.

### P1-02 SSO with OIDC / OAuth 2.0

**Goal and acceptance criteria**
1. With flag `sso.oidc` on, the login page shows "Sign in with `<IdP name>`"; Authorization Code + PKCE with any standards-compliant OIDC provider (Keycloak bundled; also Entra ID, Google, Okta via discovery).
2. ID token signature (JWKS), `iss`, `aud`, `exp`, `nonce`, `state` are all verified; any failure ⇒ no session and an audited `sso.login.denied`.
3. First login creates the user (JIT) with `AuthService` set to our service name; later logins match on the IdP `sub` (never on email alone).
4. Admin config: issuer, client id/secret, scopes, claim mappings (username, email, first/last name), allowed email domains, auto-create on/off.
5. Users disabled in the IdP cannot log in; with back-channel logout or periodic introspection their sessions are revoked within 15 min.
6. Flag off ⇒ the button disappears and the callback returns 404.

**Approach** — plugin `plugins/sso-oidc` + core change C-02 (login slot). The natural core hook is gated: an `openid` `OAuthProvider` is not registered in this tree (`einterfaces/oauthproviders.go:47`, `app/oauth.go:780–797`) and the button is sent only with `license.Features.OpenId` (`config/client.go:438–443`). **We do not register an OpenID provider into that einterface** and do not use the GitLab provider through its unadvertised route. Instead the plugin does the full RP flow in `ServeHTTP`, creates/links the user (`CreateUser` `api.go:125`, `UpdateUserAuth` `:1390`), and creates a session with `CreateSession` (`:217`), setting the same cookies core sets. **Needs human sign-off (licensing).**
- C-02: `registerLoginOption({id, label, url, icon})` in `webapp/channels/src/plugins/registry.ts`, rendered by `login.tsx` after the built-in list; only for pre-auth plugins (`manifest.go:253`), only when our config `OurSettings.PluginLoginOptions` is true. It does not read or change any license field.

**Design**
- Tables: `ourp_ssooidc_identity(user_id, issuer, subject, created_at, last_login_at)` unique `(issuer, subject)`; `ourp_ssooidc_flow(state_hash, nonce_hash, pkce_verifier_enc, redirect, expires_at)` (or KV with TTL via `KVSetWithOptions`).
- Endpoints: `GET /login` (start), `GET /callback`, `POST /backchannel-logout`.
- Session: `CreateSession` with `Props{login_method: "our_oidc"}`; cookies `MMAUTHTOKEN` (HttpOnly, Secure, SameSite=Lax), `MMUSERID`, `MMCSRF` mirroring core's cookie code.
- Config: per manifest; secret via env/file reference. Permissions: config admin-only.

**Open-source building blocks** — `coreos/go-oidc` (Apache-2.0), `golang.org/x/oauth2` (BSD-3); Keycloak (Apache-2.0) as the bundled IdP. Each needs approval.

**Security and threat model**
- S: token substitution/mix-up → verify `iss`/`aud`/`nonce`, PKCE S256, one issuer per config.
- T: open redirect → `redirect` limited to same-origin relative paths.
- R: audit every login, link, deny.
- I: tokens never logged/stored except refresh token encrypted (only if back-channel logout unavailable).
- D: flow rows expire in 10 min; per-IP rate limit.
- E: account takeover via email match → link only by `sub`; linking an existing local account needs that user's password-authenticated session.

**Tests** — unit: claim mapping, validation failures (expired, wrong aud, bad sig, replayed state). Integration: Keycloak container; full login with Playwright. Security: CSRF on callback, open-redirect cases, alg=none, key rotation.

**Dependencies** — P0-02, P0-03, P1-01. **Size** L. **Risk** high (auth).
**Needs human sign-off** — auth-crypto, core change (C-02), dependency, schema, **licensing**.
**Out of scope** — acting as an OAuth provider; mobile app SSO (uses core flows); SCIM.
**Milestone 1** — Keycloak only, JIT create, no back-channel logout.
**Steps** — 1 C-02 slot; 2 plugin skeleton + config; 3 flow + verification; 4 user link/create; 5 session + cookies; 6 logout/revocation; 7 e2e.

### P1-03 SSO with SAML 2.0

**Goal and acceptance criteria**
1. Users of a SAML IdP (e.g. AD FS, Entra ID, Okta) can sign in.
2. Assertions must be signed; audience, recipient, `NotOnOrAfter` and `InResponseTo` are checked; replayed assertion IDs are refused.
3. Attribute mapping for username, email, names, groups.

**Approach** — **adopt, don't build**: Keycloak brokers the SAML IdP and presents OIDC to our P1-02 plugin. No SAML code in our product. Core SAML is licensed (`einterfaces/saml.go`, button gated at `config/client.go:409`) and `OnSAMLLogin` (`hooks.go:513`) is only fired by it, so we do not use either. If a customer cannot run Keycloak, milestone 2 adds native SAML SP to the OIDC plugin with `crewjam/saml` (BSD-2) — clean-room risk low, security risk high (XML signature wrapping).

**Design** — Keycloak realm template `deploy/keycloak/realm-saml.json` with an IdP broker, mappers and "first broker login" flow; documented setup. No schema, no API in our code.

**Open-source building blocks** — Keycloak (Apache-2.0); later `crewjam/saml` (BSD-2). Needs approval.

**Security and threat model**
- S/T: signature wrapping, unsigned assertions → Keycloak config requires signed assertions + `Want AuthnRequests signed`; covered by realm template tests.
- R: Keycloak events + our P1-02 audit.
- I: attribute release minimised in mappers.
- D: Keycloak rate limiting/brute-force detection on.
- E: group claims map only to our groups (P1-14), never to system admin.

**Tests** — integration: Keycloak + a SAML IdP container (SimpleSAMLphp, LGPL-2.1, test-only) end-to-end login; negative: unsigned/expired assertion refused.

**Dependencies** — P1-02. **Size** M (brokered) / XL (native). **Risk** med.
**Needs human sign-off** — dependency (Keycloak, test IdP), licensing (confirm brokered approach).
**Out of scope** — SAML single logout, encrypted assertions in milestone 1.

### P1-04 Multi-factor authentication

**Goal and acceptance criteria**
1. Local (email/password) users can enrol TOTP — already in Team Edition and free (`platform/shared/mfa/`, `app/authentication.go:451`, `app/user.go:989–1036`); we turn on `ServiceSettings.EnableMultifactorAuthentication` in our defaults.
2. SSO users get MFA enforced at the IdP: the Keycloak realm template requires OTP/WebAuthn for the realm or for chosen groups.
3. With flag `mfa.require-local` on, a local user without MFA is (a) blocked by a full-screen enrolment prompt in the webapp and (b) refused by our hooks for posting, joining channels and uploading files after a grace period (default 7 days); after the grace period `UserWillLogIn` (`hooks.go:145`) refuses login and the admin must reset.
4. Admins see MFA status per user and can reset it; resets are audited.

**Approach** — plugin `plugins/mfa-policy` + Keycloak config. **Core enforcement is license-gated**: `app/authentication.go:473` (`MFARequired` returns nil without `license.Features.MFA`), client flag at `config/client.go:419`, console hides "Enforce MFA" (`admin_definition.tsx` ~:4794). We do not touch them. **Needs human sign-off (licensing)**. Known gap: plugin "soft enforcement" cannot block read-only API calls by a session that logged in before enrolment; true enforcement for local users would need a new core extension point (e.g. a `SessionWillBeUsed` hook gated by our config) — proposed only if the human approves. Recommendation: make SSO (with IdP MFA) the default, and use local accounts only for break-glass admins.

**Design**
- Data: KV `mfa_grace:<userId>` (first seen time).
- Hooks: `UserWillLogIn`, `MessageWillBePosted`, `ChannelMemberWillBeAdded`, `FileWillBeUploaded`.
- UI: `registerRootComponent` enrolment overlay using core's existing MFA setup route; console page listing users and status.
- API: `GET /api/v1/status` (admin), `POST /api/v1/users/{id}/reset` (admin) → core `DeactivateMfa` via API.

**Open-source building blocks** — none new (Keycloak from P1-02).

**Security and threat model**
- S: password-only session after grace → login refused (hook).
- T: user disabling the overlay client-side → server-side hooks still refuse writes.
- R: resets and refusals audited.
- I: TOTP secrets stay in core; plugin never reads them.
- D: lockout of all admins → a break-glass list exempted, audited.
- E: none beyond core.

**Tests** — unit: grace logic. Integration: post refused for un-enrolled user after grace; login refused. e2e: overlay. Security: break-glass exemption only for listed ids.

**Dependencies** — P1-02. **Size** M. **Risk** med.
**Needs human sign-off** — **licensing** (approach), auth-crypto.
**Out of scope** — passkeys (license-gated, `api4/passkey.go:73`; can be done in Keycloak), SMS OTP.

### P1-05 AD/LDAP user sync

**Goal and acceptance criteria**
1. Users from AD/LDAP can sign in (via Keycloak LDAP federation + P1-02); passwords are checked by the directory, never stored by us.
2. A scheduled sync (default hourly, manual trigger) creates missing users, updates names/emails, and **deactivates** users removed or disabled in the directory; reactivates when restored.
3. Directory groups sync into our groups (P1-14) with membership; optional group → team/channel membership rules.
4. Sync is idempotent, dry-run capable, and writes one audit summary per run plus one event per user change.

**Approach** — split. Login: Keycloak user federation (LDAP/AD) — adopt, don't build. Sync: plugin `plugins/dir-sync` using `go-ldap` directly (LDAPS/StartTLS) so deactivation works even for users who never log in. Core LDAP is licensed (`einterfaces/ldap.go:11`, `api4/ldap.go:49…`, `app/authentication.go:554`) and plugin-sourced groups are gated in REST (`api4/group.go:1589`), so we use none of them: users are created via `CreateUser`/`UpdateUserActive` (`api.go:125, :294`) and groups live in our own tables (P1-14).

**Design**
- Config: URL, bind DN, bind secret (file ref), base DNs, user/group filters, attribute map, page size, schedule, "deactivate missing" (default on, with a max-change safety threshold, e.g. refuse if >10 % of users would be deactivated).
- Tables: `ourp_dirsync_user(user_id, dn, object_guid, last_seen)`, `ourp_dirsync_run(id, started, finished, stats jsonb, dry_run)`.
- Job: cluster-safe via `pluginapi` cluster mutex/job (`server/public/pluginapi/cluster`).
- UI: console page with test-connection, dry-run diff, run history.

**Open-source building blocks** — `go-ldap/ldap/v3` (MIT); Keycloak (Apache-2.0). Needs approval.

**Security and threat model**
- S: rogue LDAP server → LDAPS with CA pinning; no plaintext bind unless explicitly allowed.
- T: LDAP filter injection → no user input in filters (admin-configured only, escaped).
- R: per-run and per-user audit.
- I: bind secret never echoed; least-privilege read-only bind account.
- D: paged search, timeouts, safety threshold against mass deactivation.
- E: directory attributes never map to system admin.

**Tests** — unit: diff engine, threshold. Integration: OpenLDAP container (`osixia/openldap`, test-only) and the repo's own LDAP test setup in `make start-docker`. Security: injection strings in attributes; TLS failure refuses sync.

**Dependencies** — P1-02, P1-14. **Size** L. **Risk** med.
**Needs human sign-off** — schema, dependency, auth-crypto (bind credentials), licensing (confirm route).
**Out of scope** — writing back to LDAP; nested-group expansion beyond 1 level in milestone 1.

### P1-06 Bring-your-own LLM bot (self-hosted models only)

**Goal and acceptance criteria**
1. With flag `ai.bot` on, a bot account (`EnsureBotUser`, `api.go:1346`) answers DMs and @-mentions, streaming the reply into a post.
2. Context sent to the model is limited to posts the asking user can read (`HasPermissionToChannel`, `api.go:1126`), current thread only by default.
3. Only models registered in the gateway (P0-05) can be used; external providers stay off unless the admin enabled them there.
4. Users can stop generation; limits from P0-05 are shown as friendly errors.
5. Each conversation start, admin config change and refusal is audited (not the content).

**Approach** — plugin `plugins/ai-assistant` (server + webapp). The official Agents plugin (`mattermost-ai`, special-cased by `app/agents_bridge.go`) is source-available and must not be read or reused; our ID is different. Hooks: `MessageHasBeenPosted` (`hooks.go:187`) to trigger; replies posted and updated via the API; streaming via `PublishWebSocketEvent` (`api.go:1106`).

**Design**
- Data: KV for per-channel bot settings; table `ourp_ai_conversation(id, user_id, channel_id, root_post_id, model, created_at)` (no content).
- Endpoints: `POST /api/v1/stop/{postId}`, `GET /api/v1/models` (from gateway).
- UI: RHS panel (`registerRightHandSidebarComponent`), post type for streaming (`registerPostTypeComponent`, `registry.ts:444`), console settings page.
- System prompt and per-team overrides in config.

**Open-source building blocks** — none beyond P0-05; `react-markdown` is already in the webapp. Self-hosted model weights must have licences that allow our use (e.g. Llama licence, Apache-2.0 Mistral/Qwen) — **each model needs approval**.

**Security and threat model**
- S: someone triggering the bot as another user → trigger user = post author from core.
- T: prompt injection from channel content → no tools in this ticket; bot output rendered as normal markdown (no HTML), links not auto-fetched.
- R: audit start/refusal.
- I: context only from channels the user can read; bot never posts in channels the requester cannot see; DMs between other users never read.
- D: P0-05 limits; one active generation per user.
- E: bot account has no admin roles.

**Tests** — unit: context builder respects permissions (private channel, archived, DM of others). Integration: mock gateway; Ollama in CI nightly. e2e: DM the bot, stop button. Security: injection corpus does not change the bot's permissions.

**Dependencies** — P0-05. **Size** L. **Risk** med.
**Needs human sign-off** — schema, dependency (model weights).
**Out of scope** — RAG over whole workspace, summaries of meetings, file analysis.
**Milestone 1** — DM only, non-streaming.

### P1-07 Multi-LLM support (switching between models)

**Goal and acceptance criteria**
1. Admins register several models (different upstreams) in the gateway and choose which are visible per team.
2. Users pick a model per conversation in the RHS; the default is per team.
3. Several bots (one per persona/model) can exist, each with its own name, avatar, system prompt and model.
4. Switching never sends history to a model on an upstream marked external unless that upstream is allowed and the user confirms.

**Approach** — extends P1-06 plugin and P0-05 gateway; no core change.

**Design** — table `ourp_ai_bot(id, bot_user_id, name, model_id, system_prompt, teams[])`; gateway `model` rows have `display_name`, `context_window`, `external bool`. API: `GET/POST/PUT /api/v1/bots` (feature admin via P0-04). UI: model picker, bot editor in console.

**Open-source building blocks** — none new.

**Security and threat model** — I: external-model confirmation and banner; E: bot creation requires `ai-assistant.bot.manage`; T: system prompts admin-only; R: audited; D: per-model limits.

**Tests** — unit: visibility per team; external confirmation required. e2e: switch model mid-thread.

**Dependencies** — P1-06. **Size** M. **Risk** low.
**Needs human sign-off** — schema.
**Out of scope** — automatic routing between models, model benchmarking.

### P1-08 AI tool calling limited to the calling user's permissions

**Goal and acceptance criteria**
1. The bot can call tools (search posts, read channel, list channels, create post, look up user) and each call is executed **as the requesting user**: every tool checks core permissions for that user before running.
2. A tool can never return data from a channel the user cannot read, even if the model asks for it by id.
3. Write tools (create post, etc.) require explicit user confirmation in the UI before execution.
4. Tool calls are audited with tool name, arguments' ids (not content) and outcome.
5. Max tool calls per request (default 5) and per day per user.

**Approach** — plugin (P1-06). The plugin API runs with plugin privileges, so each tool wraps its call in `HasPermissionTo*` (`api.go:1112–1126`) for the requesting user **and** P0-04 `rbac.Require`. Search uses the API's search with the user's id as the searcher; results are filtered again by channel permission before returning to the model.

**Design** — tool registry in code (JSON Schema per tool; arguments validated strictly); confirmation via ephemeral post with buttons (interactive message actions) or RHS dialog; state in KV with 5 min TTL. Admin config: which tools are enabled per team.

**Open-source building blocks** — `santhosh-tekuri/jsonschema` (Apache-2.0) for argument validation — needs approval.

**Security and threat model**
- S: confirmation by another user → confirmation token bound to user + session.
- T: prompt injection asking the model to call write tools → write tools need confirmation; arguments re-validated.
- R: audited.
- I: double permission check (before and after fetching); no cross-user caches.
- D: call caps.
- E: the "confused deputy" is the core risk: every tool test includes a user without access.

**Tests** — unit: each tool with an unauthorised user (private channel, DM, archived, other team) returns "not found". Security: injection corpus; id-guessing; confirmation replay. Integration: end-to-end tool loop with a mock model.

**Dependencies** — P1-06, P0-04. **Size** L. **Risk** high.
**Needs human sign-off** — dependency, auth (confirmation tokens).
**Out of scope** — third-party tools/MCP servers; tools that change admin settings.

### P1-09 Channel controls: read-only, restricted, locked

**Goal and acceptance criteria**
1. Channel admins (or our `channel-controls` role) can set a channel to:
   - **read-only**: only channel admins and allow-listed bots can post; others may reply in threads only if "allow replies" is on;
   - **restricted**: only users in allowed groups/roles can join or be added;
   - **locked**: no member changes, no rename/header/purpose changes, no archive.
2. Enforcement is server-side and fail-closed: if the plugin is down, posting and member changes in controlled channels are refused (via `RegisterChannelGuard`, `api.go:547`; behaviour in `app/guarded_hooks.go`).
3. The webapp shows a banner and disables the composer for users who cannot post.
4. Every mode change and every refused action is audited (refusals rate-limited per user).

**Approach** — plugin `plugins/channel-controls`. Core channel moderation is licensed (`api4/channel.go:3390, :3429`) and schemes too (`api4/scheme.go:35`), so we use hooks: `MessageWillBePosted`/`MessageWillBeUpdated` (`hooks.go:166, :179`), `ChannelMemberWillBeAdded` (`:247`), `ChannelWillBeUpdated` (`:526`), `ChannelWillBeArchived` (`:237`), plus the guard. Reactions cannot be blocked before the fact (`ReactionHasBeenAdded` is after); optional removal via `RemoveReaction` (`api.go:721`).

**Design**
- Table `ourp_chanctl_policy(channel_id PK, mode_flags, allow_replies, allowed_group_ids[], allowed_bot_ids[], updated_by, updated_at)`.
- API: `GET/PUT /api/v1/channels/{id}/policy` (channel admin + `channel-controls.policy.manage`).
- UI: channel header button + modal; composer replacement via root component; banner.
- Slash command `/channel-controls` (`RegisterCommand`, `api.go:34`).

**Open-source building blocks** — none.

**Security and threat model**
- S: posting via webhook/bot into a read-only channel → hook sees every `CreatePost`; allow-list by bot user id.
- T: editing old posts to change content → `MessageWillBeUpdated` enforced too.
- R: audited.
- I: policy readable only by channel members.
- D: hook cost O(1) with an in-memory cache invalidated on change (cluster event).
- E: a channel admin removing the lock in a locked channel → unlocking needs system/feature admin.

**Tests** — unit: decision matrix per mode/role. Integration: posts via API, webhook, bot, scheduled post and draft all refused; plugin disabled ⇒ refused (guard). e2e: composer disabled. Security: race between policy change and post.

**Dependencies** — P0-02, P0-03, P0-04. **Size** M. **Risk** med.
**Needs human sign-off** — schema.
**Out of scope** — per-channel permission schemes, mobile UI.

### P1-10 DevSecOps and security tool integrations

**Goal and acceptance criteria**
1. Signed inbound webhooks from GitHub, GitLab, Trivy/Grype (CI output), Dependabot/GitHub code scanning, SonarQube and DefectDojo create formatted alert posts in mapped channels.
2. Each source has its own secret; signature (HMAC-SHA256 or the source's scheme) verified in constant time before parsing; replays (same delivery id or same body hash within 24 h) ignored.
3. Severity routing (e.g. critical → `#sec-alerts` + mention on-call group), de-duplication per finding id, and a `/secops` command to acknowledge/assign (audited).
4. Unknown events: 200 `ignored`; bodies over 1 MB: 413.

**Approach** — plugin `plugins/secops` with `ServeHTTP` endpoints (`hooks.go:128`). The free incoming webhooks in core are an option for simple sources, but they lack signature verification and routing, so we build the plugin. The official GitHub/GitLab plugins are Apache-2.0 but we keep them out of the bundle (decision 2) and write our own receivers.

**Design** — tables `ourp_secops_source(id, type, secret_ref, channel_map jsonb, enabled)`, `ourp_secops_delivery(source_id, delivery_id, body_sha256, at)` unique on both, `ourp_secops_finding(source_id, external_id, severity, status, post_id, assignee)`; API: `POST /hooks/{sourceId}` (public, signature-guarded), `GET/POST /api/v1/sources` (feature admin); UI: console page for sources and mappings; post attachments with buttons (ack/assign).

**Open-source building blocks** — none required (stdlib HMAC); Trivy (Apache-2.0), Grype (Apache-2.0), DefectDojo (BSD-3) are external tools we integrate with, not bundle.

**Security and threat model**
- S: forged webhooks → per-source HMAC, constant-time compare, unauthenticated failures not audited (log-rate-limited).
- T: replay → delivery id + body hash.
- R: ack/assign audited.
- I: payloads not stored; only normalised fields; secrets never echoed.
- D: 1 MB limit before parsing; proxy rate limit on `/plugins/<id>/hooks/`.
- E: routing config only by feature admins.

**Tests** — unit: signature verification with real example payloads as fixtures; replay. Integration: each source fixture → expected post. Security: malformed/oversized/compressed bodies.

**Dependencies** — P0-03, P0-04. **Size** L (M per first two sources). **Risk** med.
**Needs human sign-off** — schema.
**Out of scope** — running scanners ourselves; outbound ticketing (Jira) in milestone 1.
**Milestone 1** — GitHub + GitLab + generic SARIF upload.

### P1-11 Group audio calls

**Goal and acceptance criteria**
1. With flag `calls.audio` on, members of a channel or DM/GM can start and join an audio call (up to 50 participants; tested at 25).
2. Only current channel members can obtain a room token; tokens expire in 5 min and are bound to user id and room.
3. Media is encrypted (DTLS-SRTP); the SFU runs on our infrastructure; a TURN server is available for restrictive networks.
4. Start/join/leave/end events are audited; a call ends when the last participant leaves or after a max duration.
5. Removing a user from the channel kicks them from the call within 10 s.

**Approach** — plugin `plugins/calls` (server + webapp) + LiveKit as a separate service. We must not read or reuse the Mattermost Calls plugin (`com.mattermost.calls`, `plugin_constants.go:10`). **SFU choice: LiveKit** (Apache-2.0): production SFU in Go, built-in TURN, room/participant APIs and JWT access tokens, maintained Go server SDK and JS client. Pion (MIT) is a library — building an SFU on it is XL. Jitsi (Apache-2.0) is a full meeting product with its own UI and XMPP stack: heavier and harder to integrate natively. Webapp: call button via `registerCallButtonAction` (`registry.ts:396`), call widget via root component.

**Design**
- Tables: `ourp_calls_call(id, channel_id, room_name, started_by, started_at, ended_at)`, `ourp_calls_participant(call_id, user_id, joined_at, left_at)`.
- API: `POST /api/v1/calls/{channelId}/start`, `POST …/join` (returns LiveKit URL + token), `POST …/end` (starter or channel admin).
- Events: `PublishWebSocketEvent` for call state; `UserHasLeftChannel` (`hooks.go:259`) → LiveKit `RemoveParticipant`.
- LiveKit config: API key/secret only on the plugin host; webhook from LiveKit to the plugin (signed) for participant events.

**Open-source building blocks** — LiveKit server, `livekit/server-sdk-go`, `livekit-client` (JS) (all Apache-2.0); coturn (BSD-3) if not using LiveKit's TURN. Needs approval.

**Security and threat model**
- S: joining without membership → token only after `HasPermissionToChannel` and membership check.
- T: forged LiveKit webhooks → signature verified with LiveKit SDK.
- R: audited events.
- I: no recording; SFU logs without media; TURN credentials short-lived.
- D: per-user and global concurrent-call caps; UDP port range sized.
- E: token grants only `canPublish` audio + `canSubscribe`; no room admin grants to clients.

**Tests** — unit: token claims, membership revocation. Integration: LiveKit container + headless browsers (Playwright with fake media) for a 3-party call. Load: 25 participants. Security: expired/foreign token refused.

**Dependencies** — P1-01, P0-02, P0-03, P0-04. **Size** XL. **Risk** high.
**Needs human sign-off** — dependency, schema, auth-crypto (token signing).
**Milestone 1** — 1:1 and channel audio, web only, no TURN.
**Out of scope** — recording, transcription, mobile app, dial-in.

### P1-12 Screen sharing

**Goal and acceptance criteria**
1. A participant in a call can share a screen/window/tab; others see it in the call widget and can pop it out.
2. Only one active share per call by default; the host (starter/channel admin) can stop someone's share.
3. Sharing permission granted per token (`canPublishSources: [microphone, screen_share]`).
4. Works in Chromium, Firefox and the desktop app (see open question).

**Approach** — extends P1-11 (LiveKit screen-share tracks, `getDisplayMedia`). The desktop app needs a source picker for Electron; whether its existing picker can be driven by a non-Mattermost plugin must be checked against the desktop app's public (Apache-2.0) code — open question.

**Design** — no new tables (`participant.screen_sharing_at`); API `POST …/screen/stop/{userId}` (host); UI: share button, viewer, pop-out window.

**Open-source building blocks** — LiveKit (already approved in P1-11).

**Security and threat model** — I: accidental sharing → explicit picker and visible "you are sharing" banner; E: only host can stop others; S/T: same token rules; D: one share per call, bitrate cap.

**Tests** — e2e with fake display media; permission tests for host-only stop.

**Dependencies** — P1-11. **Size** M. **Risk** med.
**Needs human sign-off** — none new (desktop question).
**Out of scope** — remote control, annotation, recording.

### P1-13 Guest accounts

**Goal and acceptance criteria**
1. With flag `guests.enabled` on, a team admin can invite an external person by email to specific channels; the person signs up (or uses SSO) and becomes an **external user**.
2. External users can only be members of channels they were invited to; joins and adds elsewhere are refused server-side.
3. External users cannot create channels, cannot DM people outside their shared channels, and are visibly labelled in the UI.
4. Admins can list, convert to member, or deactivate external users; all actions audited.
5. Optional expiry date per external user (auto-deactivate).

**Approach** — plugin `plugins/external-users`. **The natural hook is license-gated**: core guests use `system_guest`, and guest sign-in is refused without a license (`api4/user.go` `checkUserMaySignIn` ~:2338), as are guest invites (`api4/team.go:1750`), guest sign-up (`api4/user.go:279`), demotion (~:3596) and guest role edits (`api4/role.go:168–200`). We **do not** use `system_guest`. External users are regular accounts tagged by our plugin and confined by hooks: `ChannelMemberWillBeAdded` (`hooks.go:247`), `TeamMemberWillBeAdded` (`:269`), `MessageWillBePosted` (DM/GM targets). There is no hook that can refuse channel creation (`ChannelHasBeenCreated` fires afterwards). **Needs human sign-off (licensing).**
- Gaps (core RBAC, not license): channel creation and the user directory (`view_members`) are controlled by `system_user` permissions, which we cannot vary per user without schemes. Options: (a) core change C-04: a new hook `UserPermissionWillBeChecked` gated by our config, letting a plugin *remove* permissions (never add) for tagged users; (b) accept the gap for milestone 1 and restrict DMs with `TeamSettings.RestrictDirectMessage = team` plus a dedicated "external" team. Recommend (b) then (a) after sign-off.

**Design** — table `ourp_ext_user(user_id PK, invited_by, expires_at, allowed_channel_ids[])`; invite tokens in KV (single use, 7-day TTL, hashed); API: `POST /api/v1/invites`, `GET/DELETE /api/v1/external-users/{id}`, `POST …/convert`; UI: invite modal from channel menu, "External" badge (post/profile components), console list.

**Open-source building blocks** — none.

**Security and threat model**
- S: invite token theft → single use, hashed, bound to email, short TTL.
- T: external user adding themselves via another API path → `ChannelMemberWillBeAdded` covers every add path (`app/channel.go:2116`) and the guard makes it fail closed.
- R: audited.
- I: user enumeration via directory APIs → documented gap until C-04; mitigated by dedicated team.
- D: invite rate limits per admin.
- E: conversion to member requires team admin + feature permission.

**Tests** — integration: every join/add path refused; DM to outsider refused; expiry job. Security: token replay, email mismatch. e2e: invite → sign-up → limited view.

**Dependencies** — P0-04, P1-09, P1-02. **Size** XL. **Risk** high.
**Needs human sign-off** — **licensing**, schema, core change (C-04 if chosen), auth (invite tokens).
**Milestone 1** — invite to channels, confinement hooks, badge, dedicated team; no directory hiding.
**Out of scope** — guest magic links (core feature tied to guest role), billing per guest.

### P1-14 Custom user groups

**Goal and acceptance criteria**
1. With flag `groups.custom` on, users with `groups.manage` (P0-04) create groups with a unique handle, name and members.
2. Typing `@handle` in a post notifies members who can read the channel, without notifying anyone who can't.
3. Groups can be used in P0-04 role assignments, P1-09 restricted channels and P1-05 directory sync.
4. Create/rename/delete/member changes audited.

**Approach** — plugin `plugins/groups`. Core custom groups and group mentions are licensed: REST create/read (`api4/group.go:173`, `:1593` `licensedAndConfiguredForGroupBySource`), plugin-sourced groups via REST need `LDAPGroups` (`:1589`), mentions gated in `app/notification.go:1519–1521` (`allowGroupMentions`). We keep groups in our own tables (not core `UserGroups`, so the gated UI and mention paths never see them) and, on `MessageHasBeenPosted` (`hooks.go:187`), the group bot replies in thread with `@user1 @user2 …` for members who can read the channel — this uses ordinary user mentions, so notifications, badges and push work through core. Alternative (needs licensing sign-off): a new core hook to add mention keys. **Needs human sign-off (licensing)** for the chosen approach.

**Design** — tables `ourp_group(id, handle unique (citext), display_name, created_by, deleted_at)`, `ourp_group_member(group_id, user_id)`; handle must not collide with any username (checked on create and via `UserHasBeenCreated`). API: CRUD + members (`/api/v1/groups…`). UI: group list/editor modal, autocomplete via `registerSlashCommandWillBePostedHook`-free approach (custom autocomplete provider if available, else `/groups` command). Limits: max 250 members per group, max 5 group expansions per post.

**Open-source building blocks** — none.

**Security and threat model**
- S: handle squatting/impersonation (`@admins`) → reserved-word list; handle ≠ any username.
- T: editing a post to re-trigger mass mentions → only on create, not edit.
- R: audited.
- I: member list visible only to users who can see the group (team scope).
- D: expansion caps; per-user rate limit.
- E: membership edits need `groups.manage` or being group owner.

**Tests** — unit: expansion filters by channel read permission. Integration: mention post → bot reply with correct members; archived/private channel. Security: collisions, caps.

**Dependencies** — P0-04. **Size** L. **Risk** med.
**Needs human sign-off** — **licensing**, schema.
**Out of scope** — nested groups, syncing into core `UserGroups`.

### P1-15 Multi-language support (20+ languages)

**Goal and acceptance criteria**
1. Already met by core: 29 non-English webapp catalogs plus `en-AU` (`webapp/channels/src/i18n/`), 31 server files (`server/i18n/`), admin-selectable via `LocalizationSettings.AvailableLocales` (`model/config.go:3154`). We keep them and verify they render.
2. Every string in our plugins is translatable (server: `server/public/pluginapi/i18n`; webapp: `react-intl` with plugin catalogs), with `description` text for translators, and ships in the same locales.
3. Our product name in translated strings comes from the branding module (P0-01), not a literal.
4. CI fails if a plugin adds a string without an English description or edits a non-English catalog outside a `translations/*` branch (mirrors the repo rule in `i18n/README.md`).
5. Optional: add Khmer (`km`) and other requested locales (decision 14).

**Approach** — mostly process + tooling in plugins; one possible core change (new locale entry in `webapp/channels/src/i18n/i18n.ts` and `server/i18n/km.json`) if decision 14 is yes. Translation runs reuse the repo's pipeline (`i18n/scripts/`, `translate-i18n` skill) extended to plugin catalogs.

**Design** — plugin catalogs at `plugins/<name>/assets/i18n/<locale>.json` (server) and `plugins/<name>/webapp/i18n/<locale>.json`; a shared extractor in `libs/ourkit-web`; RTL check (Persian `fa` ships today).

**Open-source building blocks** — `react-intl`/FormatJS (BSD-3), `nicksnyder/go-i18n` (MIT) — both already used by core.

**Security and threat model** — T: translated strings injecting markup → translations rendered as text/ICU only, CI rejects HTML in catalogs; I/D/E/S/R: none notable.

**Tests** — unit: every plugin key present in `en`; pseudo-locale build to catch hard-coded strings; e2e smoke in `fa` (RTL) and `ja`.

**Dependencies** — P0-01. **Size** M (S without new locales). **Risk** low.
**Needs human sign-off** — core change (only for a new locale).
**Out of scope** — machine translation of messages (that is a separate, AI-gated feature).

---

## Core changes proposed (to be recorded in `docs/core-changes.md` when approved)

| ID | File / function | Why | Gate |
| --- | --- | --- | --- |
| C-01 | `server/cmd/mattermost/main.go:16` (remove `_ ".../server/v8/enterprise"` import, behind a build tag) | Ship no source-available code (decision 1) | build tag |
| C-02 | `webapp/channels/src/plugins/registry.ts` (`registerLoginOption`), `components/login/login.tsx:169–240` | Login button for our SSO plugin | our config `OurSettings.PluginLoginOptions` |
| C-03 | `server/public/model/config.go` `SetDefaults` (`:159`, `:192–193`) | Branding defaults from `brand_defaults.json` | none (same values by default) |
| C-04 (optional) | New plugin hook in `server/channels/app/authorization.go` that may only *remove* permissions for a user | External-user directory/channel-creation confinement | our config; **licensing sign-off** |

None of them reads, writes or reinterprets any `license.*` field, `BuildEnterpriseReady` or an `einterfaces` registration.

## Risks

- **Licensing perception:** plugins that re-create licensed features (guests, groups, SSO, MFA enforcement) are legal clean-room work only if no gate is touched and nothing source-available is read. The `Needs human sign-off (licensing)` tickets (P1-02, P1-03, P1-04, P1-05, P1-13, P1-14, C-01, C-02, C-04) should get one legal review together.
- **Plugin sessions (P1-02):** creating sessions and cookies from a plugin duplicates security-sensitive core logic; core changes to cookie handling must be tracked on every upstream rebase.
- **Shared DB user:** plugins share core's DB login, so "append-only audit" is tamper-evident, not tamper-proof.
- **Soft enforcement gaps:** MFA for local users (P1-04) and directory visibility for external users (P1-13) are weaker than core's licensed equivalents until a core hook is approved.
- **Upstream drift:** hook/API changes upstream (e.g. guarded hooks need server ≥11.9) can break plugins; pin plugin `min_server_version` and run plugin tests on every rebase.
- **Mobile:** plugin UIs (calls, AI, controls UI) are absent from the official mobile app.
- **Calls ops:** UDP ports, TURN and NAT are the usual failure point; budget time for network testing.
- **Model licences:** open-weight model licences differ (some restrict use or user counts); each model needs approval.

## Out of scope (whole plan)

High availability/clustering, Kubernetes, compliance export/eDiscovery, data retention policies, ABAC, SCIM, mobile/desktop app forks, shared channels, Boards/Playbooks equivalents, message export, Enterprise-tier features. Building anything by reading Mattermost enterprise or source-available plugin code.
