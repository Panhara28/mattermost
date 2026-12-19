# Phase 3 plan: enterprise-advanced features (P3-33 to P3-46)

Status: **draft — awaiting approval**. Planner output only; no code. Every ticket below needs human approval before work starts, and the tickets marked **needs human sign-off** need it again for the items listed.

## Goal

Give `<OUR_PRODUCT_NAME>` the controls that defence, government and mission-partner deployments expect: attribute-based access with real-time revocation, classification markings and program masking, spillage handling, burn-on-read, disconnected operation with resync, sovereign Microsoft clouds, hardened mobile with Intune MAM, automatic translation, anonymous URLs, model fallback, and a path to 200,000 concurrent users. Each is our own clean-room implementation on Team Edition, shipped as a plugin under `plugins/<name>/` or a service under `services/<name>/`, behind our own config flag (P0-02, OFF by default), writing audit events (P0-03) for every admin action.

## Ground rules for every ticket

- Clean room: designs below come from public standards (NIST SP 800-162 ABAC, OASIS XACML 3.0 concepts, OPA/Rego, Cedar, ISOO marking guide 32 CFR 2001, NATO/FVEY public marking guidance, OWASP MASVS, Microsoft public sovereign-cloud docs). No file under `server/enterprise/`, `../enterprise/`, `LICENSE.enterprise` or a source-available plugin was opened.
- License gates found in AGPL code are **named and left alone**. We never register an implementation of a license-gated `einterfaces` interface, never flip `MinimumEnterpriseAdvancedLicense`/`hasLicense()`, and never reuse a core setting that is only honoured with a license. Where the plugin API is not enough, we propose a **new** extension point gated only by our own config, recorded in `docs/core-changes.md`.
- Plugin storage: each plugin owns its tables (prefix `<plugin>_`), created by the plugin's own migrations, never altering core tables. Any new table is a schema change: **needs human sign-off (schema)**.
- Every user-facing string goes in `en.json` only (AGENTS.md "Translations").
- The mobile app is a separate repo (`mattermost-mobile`). We do not have it here. A human must confirm its licence (we believe the main app is Apache-2.0 but have not verified, and it may contain source-available or licence-gated parts) before any ticket that needs a mobile fork starts.

## License gates found (verified in AGPL code)

| Feature             | Core gate (do not use)                                                                                                                                                                                   | Our route                                       |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------- |
| ABAC / PDP / PAP    | `einterfaces/access_control.go`, `pdp.go`, `pap.go`; `App.ChannelAccessEnforcementActive` (`channels/app/channel_access.go:305`) requires `MinimumEnterpriseAdvancedLicense`; `channel.go:4869,4973` too | Plugin + OPA/Cedar; new core hook (P3-33)       |
| Channel attributes  | `channels/app/channel_attribute_availability.go:33` (`ChannelAttributes` flag and Enterprise Advanced)                                                                                                     | Plugin tables (P3-36)                           |
| Post attributes     | `channels/app/post.go:228`                                                                                                                                                                                | Not used                                        |
| Channel banner      | `webapp/channels/src/components/channel_banner/channel_banner.tsx:41` (`isMinimumEnterpriseAdvancedLicense`)                                                                                              | Plugin webapp component (P3-34/36)              |
| Classification flag | `global_classification_banner.tsx:48` reads core feature flag `ClassificationMarkings` (`public/model/feature_flags.go:88`)                                                                               | Not used; own plugin and own flag (P3-34)       |
| Burn-on-read        | `channels/app/post.go:762` in `FillInPostProps` (`MinimumEnterpriseAdvancedLicense`), `post_helpers.go:270`                                                                                              | Own plugin post type (P3-37)                    |
| Anonymous URLs      | `PrivacySettings.UseAnonymousURLs` honoured only with Enterprise Advanced: `api4/team.go:86`, `api4/channel.go:171`, `app/plugin_api.go:201,513`                                                          | Own plugin (P3-45)                              |
| Auto-translation    | `einterfaces/autotranslation.go`, used at `channels/app/post.go:544,1232,1730,1770` via `IsFeatureAvailable()`                                                                                            | Own plugin + LibreTranslate/LLM (P3-44)         |
| Intune MAM          | `einterfaces/intune.go`, `App.LoginByIntune` (`channels/app/oauth.go:860`)                                                                                                                                | Own token-exchange endpoint (P3-43)             |
| Mobile security     | `NativeAppSettings.MobileEnableBiometrics/PreventScreenCapture/JailbreakProtection` (`public/model/config.go:3427-3430`) sent to clients only with `MinimumEnterpriseLicense` (`config/client.go:~446`)    | Own policy endpoint + mobile fork (P3-42)       |
| Shared channels     | `channels/app/server.go:885,914` (`HasRemoteClusterService`, `HasSharedChannels`)                                                                                                                         | Own resync service (P3-39)                      |
| DB read replicas    | `channels/store/sqlstore/store.go:477,551` (`!ss.hasLicense()`)                                                                                                                                           | Open question (P3-46)                           |
| Cluster / metrics   | `channels/app/platform/enterprise.go:11,41` (`clusterInterface`, `metricsInterfaceFn`)                                                                                                                    | As decided in P2-32; plugin `ServeMetrics` hook |

## Decisions / open questions

| #   | Question                                                                 | Recommendation                                                                                                                                                                                                                                                                  |
| --- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Policy engine for ABAC                                                   | **OPA embedded as a Go library** (Apache-2.0): mature, Rego is widely known, partial evaluation for bulk checks. Alternative: **cedar-go** (Apache-2.0), smaller and formally analysable but younger in Go. Do not write our own language. **needs approval**                    |
| 2   | Where is ABAC enforced?                                                  | Milestone 1: **membership is the enforcement point** (non-compliant users are refused at join and removed on revocation), which needs no core change. Milestone 2: a **new core hook** for per-session (device posture) read checks, only after a performance spike.            |
| 3   | Marking catalogs (US/CAPCO, FVEY, NATO)                                  | Data-driven catalogs loaded by an admin; we ship **examples only**. A security officer must validate them against current official guidance. The CAPCO register is itself controlled: we must not copy it into the repo.                                                       |
| 4   | Burn-on-read vs legal hold (P2-29) and compliance export (P2-30)         | Legal hold wins: a held user's burn-on-read content goes to the hold store before it is destroyed. Needs legal/policy decision.                                                                                                                                                 |
| 5   | Spillage detection                                                       | Start with **user-declared** markings and admin-defined keyword/regex rules; an LLM classifier (P0-05) is advisory only and only with an on-premises model.                                                                                                                      |
| 6   | Resync transport for air-gap                                             | Our own store-and-forward journal and signed bundles (works over a link or sneakernet/cross-domain solution). Matrix (P2-25) was considered and rejected for this: it would put a second message model inside each enclave.                                                    |
| 7   | Translation engine                                                       | **LibreTranslate** (AGPL-3.0, self-hosted, Argos models) by default; LLM gateway (P0-05) as an option. Model files carry their own licences (some OPUS-MT models are CC-BY-4.0); human to check each.                                                                            |
| 8   | "Anonymous URLs for mission partners" meaning                            | We assume **opaque team/channel URL slugs** so URLs and browser history don't reveal names. If it instead means account-less shareable links for partners, P3-45 must be re-planned.                                                                                           |
| 9   | Mobile                                                                   | We need a fork of `mattermost-mobile`. A human must check its licence and any licence-gated code before we start. If the fork is not acceptable, P3-42/P3-43 shrink to server-side policy only.                                                                                 |
| 10  | Intune App SDK                                                           | Microsoft's Intune App SDK is under Microsoft's own licence terms. Legal must confirm it can ship inside our mobile fork.                                                                                                                                                      |
| 11  | DB read replicas for 200k users                                          | Core replica routing is licence-gated (`sqlstore/store.go:477`). Changing it would unlock a paid feature, so we **won't**. Options: a larger primary plus caching, or an external read/write-splitting proxy (Pgpool-II). Needs a human decision before P3-46 milestone 2.      |
| 12  | One plugin or several                                                    | Three plugins share one data model: `plugins/secure-access` (P3-33, 35, 36), `plugins/markings` (P3-34, 38), `plugins/ephemeral` (P3-37). Others stand alone.                                                                                                                  |

## Dependencies on earlier phases

P0-02 (flags/config), P0-03 (audit), P0-04 (RBAC: new permissions such as `manage_security_attributes`, `view_spillage_quarantine`), P0-05 (LLM gateway), P1-02/P1-03 (OIDC/SAML claims as attribute sources), P1-05/P2-27 (LDAP attributes), P1-13 (guests), P1-15 (user locale), P2-21 (token tracking), P2-24 (MS Teams), P2-28/29/30 (retention, legal hold, export), P2-31 (tamper-evident audit), P2-32 (HA cluster).

Suggested order: P3-41 → P3-34 → P3-36 → P3-33 (M1) → P3-35 → P3-38 → P3-37 → P3-45 → P3-44 → P3-40 → P3-39 (M1) → P3-46 (M1) → P3-42 (M1) → P3-43.

---

### P3-33 Attribute-based access control (clearance, program, device posture, real-time revocation)

**Goal and acceptance criteria**

1. An admin defines user attributes (`clearance`, `programs[]`, `nationality`, `org`) and channel/resource attributes (from P3-36), and writes policies in the chosen engine (decision 1). Every change is audited.
2. A user whose attributes don't satisfy a channel's policy cannot join or be added (`ChannelMemberWillBeAdded` returns a rejection); the API answers 403 with a generic message.
3. When a user's attributes change (LDAP/OIDC/SAML sync or an admin edit) and they no longer satisfy a policy, they are removed from every affected channel and their open sessions are revoked within **60 s** (p95), and they get no further WebSocket events for those channels.
4. Device posture (M2): a session flagged non-compliant (from P3-42/P3-43 attestations) gets 403 on reads of channels whose policy requires a compliant device, while the same user's compliant session still works.
5. Decisions are deterministic and explainable: `GET /plugins/secure-access/api/v1/explain?user=&channel=` (admin only) returns the rule that allowed or denied.
6. With the flag off, nothing changes and no hooks do work.

**Approach.** Plugin `plugins/secure-access` (server Go + webapp admin UI). M1 uses existing hooks only (`server/public/plugin/hooks.go`): `ChannelMemberWillBeAdded` (line 247), `UserHasJoinedChannel` (253) as a backstop, `OnSAMLLogin` (513) and `UserHasLoggedIn` (150) to refresh attributes, `MessagesWillBeConsumedWithContext` (216) and `FileWillBeDownloaded` (308) as defence in depth, `NotificationWillBePushed` (423) and `EmailNotificationWillBeSent` (410) to drop content. Revocation uses plugin API `DeleteChannelMember` (`api.go:703`) and `RevokeSession` (`api.go:229`), fanned out with `PublishPluginClusterEvent` (`api.go:1314`).
M2 (**core change**): there is no plugin hook for "may this session read this channel", and REST reads go through `App.SessionHasPermissionToChannel` (`channels/app/authorization.go:134`); WebSocket events are sent by `Hub.broadcastToConn` (`channels/app/platform/web_hub.go:783`). The core already has an ABAC path there (`channel_access.go:305` `ChannelAccessEnforcementActive`) but it is **licence-gated and tied to `einterfaces.AccessControlServiceInterface`**: we do not register an implementation of it (**needs human sign-off (licensing)**). Instead we propose a new, separate plugin hook `ChannelAccessWillBeChecked(c *Context, userID, channelID, action string) (allow bool, reason string)`, called only when our config `SecureAccessSettings.EnableSessionHook` is on, with a per-session decision cache invalidated by our revocation event.

**Design**

- Tables: `secacc_user_attributes(user_id, key, value, source, updated_at)`, `secacc_policies(id, name, scope, source_text, version, enabled, created_by, updated_at)`, `secacc_session_posture(session_id, user_id, compliant, evidence_hash, expires_at)`, `secacc_decision_log` (sampled).
- Attribute sources: LDAP (P1-05/P2-27), OIDC claims (P1-02), SAML assertions via `OnSAMLLogin`, admin edits. Source precedence is configurable; admin edits win.
- Policy model (NIST 800-162): subject (user + session), resource (channel attributes from P3-36), action (`join`, `read`, `post`, `download`), environment (time, network zone). Default **deny** on missing attributes for any channel with a policy.
- Revocation: attribute change → job computes affected channels (partial evaluation over channels with policies) → remove members → revoke sessions → audit. Hourly full reconciliation catches missed events.
- API: `/api/v1/policies` CRUD, `/api/v1/attributes/{user_id}`, `/api/v1/explain`, `/api/v1/simulate` (dry-run: who would lose access).
- Permissions (P0-04): `manage_security_policies`, `manage_security_attributes`, `view_security_decisions`.
- UI: admin console pages for attributes, policy editor with simulation, decision explorer.

**Open-source building blocks (each needs approval):** OPA Go library `github.com/open-policy-agent/opa` (Apache-2.0) **or** `github.com/cedar-policy/cedar-go` (Apache-2.0). Both are "use, don't build".

**Security and threat model**

- Spoofing: attributes only from signed IdP assertions/LDAP over TLS or audited admin edits; users can't set their own. Posture evidence is signed by the device attestation (P3-42).
- Tampering: policies versioned, hashed into the tamper-evident audit log (P2-31); two-person approval option for policy publish.
- Repudiation: every decision change and revocation audited with actor and policy version.
- Information disclosure: denial messages are generic; the explain endpoint is admin-only; channel existence stays hidden (P3-35).
- DoS: decision cache, partial evaluation, revocation job rate-limited; engine evaluation has a time budget, and on timeout the answer is deny.
- Elevation: admins without the permission can't edit policies; system admin bypass is configurable and audited.

**Tests:** unit (policy fixtures, default deny, precedence); integration (attribute change → removal + session revoke within 60 s across a 2-node cluster); e2e (Playwright: join refused, live eviction); security (missing attributes, IdP claim injection, race between join and revocation, cache staleness after revoke); performance (10k channels × 50k users decision latency).

**Dependencies:** P0-02, P0-03, P0-04, P1-02, P1-03, P1-05, P2-27, P2-31, P3-36. M2 needs P3-42/P3-43 for posture.

**Size / Risk:** XL / High. **First milestone (M1, L):** clearance + program checks enforced through membership, with revocation; no core change.

**Needs human sign-off:** schema, dependency (OPA or Cedar), core change (M2 hook), auth (session revocation), licensing (existing ABAC path not used; new hook must be reviewed as not a bypass).

**Out of scope:** per-message ABAC; attribute-based file encryption; XACML wire protocol; editing core custom profile attributes.

---

### P3-34 Classification banners (US, FVEY, NATO markings)

**Goal and acceptance criteria**

1. When enabled, every web and desktop view shows a top and bottom banner with the system "high-water" marking (text, background and text colour from the catalog), present even on login, error and modal screens.
2. Admins load a **marking catalog** (JSON, schema-validated) defining levels, colours, caveats, dissemination controls and how they combine; we ship example catalogs for US (ISOO 32 CFR 2001 levels), NATO (NU/NR/NC/NS/CTS) and FVEY release markings (e.g. `REL TO USA, AUS, CAN, GBR, NZL`).
3. The banner text is built only by the catalog's rules; an invalid combination is refused at save time with a clear error.
4. Banner config changes are audited and take effect for connected clients within 10 s.
5. Colours meet WCAG 2.1 AA contrast or the save is refused; banners are announced to screen readers once per page.

**Approach.** Plugin `plugins/markings`. Webapp uses `registerGlobalComponent` and `registerRootComponent` (`webapp/channels/src/plugins/registry.ts:1898,179`) to render fixed top/bottom bars and add matching page padding. The core has its own `global_classification_banner` component gated by the core feature flag `ClassificationMarkings` (`public/model/feature_flags.go:88`): we neither read nor enable it, and design ours from ISOO/NATO public guidance. Server side stores the catalog and pushes changes with `PublishWebSocketEvent` (`api.go:1106`). Login page (unauthenticated) needs the banner too: the plugin serves a public, cacheable `GET /plugins/markings/public/banner` and the webapp component renders on the login route; **verify in spike** that plugin components mount before login. If they don't, it is a small **core change** in the login template to call our endpoint.

**Design**

- Tables: `markings_catalogs(id, name, version, json, sha256, active, created_by, created_at)`, `markings_system(id, marking_json, updated_by, updated_at)`.
- Marking value (shared by P3-35/36/38): `{level, caveats[], sci[], sap_masked_ids[], dissem[], rel_to[], declass_on}`; rendered text is derived, never stored free-form.
- API: `GET/PUT /api/v1/catalogs`, `GET/PUT /api/v1/system-marking`, public `GET /public/banner`.
- Config: `MarkingsSettings.Enable`, `ShowOnLogin`, `ActiveCatalogID`.
- Permissions: `manage_markings`.
- UI: catalog upload with diff, system marking picker, live preview.
- Desktop app: banner comes from the web view. Mobile: needs the fork (P3-42) to read `/public/banner`.

**Open-source building blocks:** JSON Schema validation `github.com/santhosh-tekuri/jsonschema` (Apache-2.0). Needs approval.

**Security and threat model**

- Spoofing: a plugin or post can't draw a fake banner over ours (z-index reserved; post content can't use fixed positioning; CSP unchanged).
- Tampering: catalog signed hash audited; only `manage_markings`.
- Information disclosure: banners never contain masked program names (P3-35).
- DoS: public endpoint cached, rate-limited.

**Tests:** unit (catalog validation, combination rules, contrast check); e2e (banner on login, channel, modal, print view; updates live); accessibility (axe); visual snapshot per example catalog.

**Dependencies:** P0-01 (branding), P0-02, P0-03, P0-04.

**Size / Risk:** M / Medium (marking correctness is a policy risk, not a code risk).

**Needs human sign-off:** schema; dependency; possible core change (login page); a security officer signs off the example catalogs.

**Out of scope:** portion marking of individual messages (P3-38 uses declared markings but rendering per-paragraph is later); printing and export banners on files.

---

### P3-35 Program masking

**Goal and acceptance criteria**

1. A program (compartment/SAP codeword) can be registered with a **real name** and a **masked alias** (e.g. `PROGRAM-7F3A`).
2. Users briefed into the program (attribute `programs[]`, P3-33) see the real name in channel names, banners and markings; everyone else, **including system admins who are not briefed**, sees only the alias via any API, UI, search, export, notification or log.
3. A program channel never appears in browse/search/autocomplete for non-briefed users (private channel, plus P3-33 join policy).
4. Brief/debrief is audited; debrief triggers P3-33 revocation.
5. No plaintext codeword is stored in core tables (`Channels.DisplayName`, `Channels.Purpose`, `Posts`, audit tables).

**Approach.** Plugin, part of `plugins/secure-access`. Core channel names and display names carry the alias only. The real name is stored **encrypted** in our table and returned by `GET /plugins/secure-access/api/v1/programs/resolve` only to briefed users; the webapp swaps it in on render (channel header/sidebar via `registerChannelHeaderIcon` etc. is limited, so **spike**: whether sidebar names can be replaced through the plugin registry; if not, show the real name only in our banner and channel header and accept the alias in the sidebar). `ChannelWillBeUpdated` (`hooks.go:526`) and `MessageWillBePosted` (166) refuse a codeword typed into core fields or messages in non-program channels (prevents leaks by name). This needs no core change. Core system admins can read any private channel through the API; we document that the server operator is trusted for confidentiality (decision for the human), and offer the aliasing so routine admin views don't expose names.

**Design**

- Tables: `secacc_programs(id, alias, name_ciphertext, key_id, created_by, created_at)`, `secacc_program_channels(program_id, channel_id)`, `secacc_briefings(program_id, user_id, briefed_by, briefed_at, debriefed_at)`.
- Encryption: AES-256-GCM, key from config/KMS envelope (P1-01 secrets), key id stored for rotation.
- API: programs CRUD (program security officer role), `brief`/`debrief`, `resolve` (batched, briefed users only).
- Permissions: `manage_programs` (scoped per program; a PSO for one program can't see another).
- UI: program admin page; alias→name substitution in our banners and header.

**Open-source building blocks:** Go standard library `crypto/aes`, `crypto/cipher` (BSD). No new dependency.

**Security and threat model**

- Information disclosure (main threat): alias names are random, not derived from the real name; resolve responses `Cache-Control: no-store`; real names never logged; error messages use the alias.
- Spoofing: briefing only by a PSO for that program; two-person rule optional.
- Tampering: briefing changes audited (P2-31).
- Elevation: system admin can't call `resolve` unless briefed; config to forbid system admins from creating PSOs.
- Inference: channel member counts and activity of program channels hidden from non-members (private channel default).

**Tests:** unit (encryption, rotation); integration (non-briefed admin sees only aliases in every API we return); e2e (brief → real name appears, debrief → disappears and access revoked); security (grep test over DB dump and logs for the codeword after a scripted session).

**Dependencies:** P3-33, P3-34, P0-04, P1-01.

**Size / Risk:** L / High (leaks through core surfaces we don't control: sidebar, email, push, search snippets).

**Needs human sign-off:** schema; auth-crypto (key management); policy decision on the trust placed in server operators.

**Out of scope:** masking inside file contents; masking in the mobile app until P3-42.

---

### P3-36 Channel attributes that drive classification banners

**Goal and acceptance criteria**

1. A channel admin with the permission sets a channel marking (catalog value, P3-34) and attributes (`programs[]`, `rel_to[]`, `requires_compliant_device`).
2. The channel's banner shows the channel marking; the system banner shows the higher of system and channel marking per the catalog's ordering.
3. A channel marking can't exceed the system high-water mark, and lowering a marking needs a second approver (downgrade control), both audited.
4. The attributes feed P3-33 policies as resource attributes; changing them re-evaluates membership within 60 s.
5. Unmarked channels show the catalog's default marking (configurable, e.g. `UNCLASSIFIED`).

**Approach.** Plugin (`plugins/secure-access` server + `plugins/markings` webapp). Core channel attributes and the core channel banner are **licence-gated** (`channels/app/channel_attribute_availability.go:33`; `webapp/.../channel_banner/channel_banner.tsx:41`), so we store attributes in our own tables and render with `registerChannelHeaderIcon` (`registry.ts:301`) and a global component positioned under the header. `ChannelHasBeenCreated` (`hooks.go:228`) applies the default marking; `ChannelWillBeArchived/Restored` keep records consistent. No core change.

**Design**

- Tables: `secacc_channel_attributes(channel_id PK, marking_json, attrs_json, version, updated_by, updated_at)`, `secacc_marking_change_requests(id, channel_id, from_json, to_json, requested_by, approved_by, state, created_at)`.
- API: `GET/PUT /api/v1/channels/{id}/attributes` (PUT creates a change request if it lowers the marking), `POST /api/v1/change-requests/{id}/approve`.
- Permission: `manage_channel_marking` (channel scheme), `approve_marking_downgrade` (security officer).
- WebSocket event `markings_channel_updated` to members.
- UI: channel settings tab "Classification", channel banner, change-request queue.

**Open-source building blocks:** none new.

**Security and threat model:** Tampering (unauthorised downgrade → two-person rule, audit); Information disclosure (marking leaks program alias only); Repudiation (approvals signed into audit chain); DoS (re-evaluation batched); Elevation (channel admins can raise, not lower).

**Tests:** unit (ordering, ceiling, downgrade workflow); integration (attribute change → P3-33 eviction); e2e (banner change visible live, downgrade needs approval); security (direct REST PUT by a channel member is refused).

**Dependencies:** P3-34, P3-33 (for enforcement), P0-04, P0-03.

**Size / Risk:** M / Medium.

**Needs human sign-off:** schema.

**Out of scope:** team-level markings; markings on DMs/GMs (DMs take the lower of members' clearance, decided later).

---

### P3-37 Burn-on-read messages

**Goal and acceptance criteria**

1. A user can send a burn-on-read message (and optional attachment) in channels where the admin allowed it.
2. The text is **never stored in core `Posts.Message`**, push notifications, email notifications, search index, link previews or edit history; core holds only a placeholder post.
3. Each recipient reveals it once; it is shown for a configured time (default 10 min) and then disappears from their client; after all recipients have read it or the maximum TTL (default 7 days) passes, the content is destroyed (crypto-shredded) and the placeholder says "expired".
4. The sender sees who has read it. Edits, forwards, replies-with-quote, copy-to-clipboard via our UI and bots reading content are disabled.
5. Legal hold (P2-29) takes precedence per decision 4.

**Approach.** Plugin `plugins/ephemeral`. Core burn-on-read exists but is **licence-gated** in `FillInPostProps` (`channels/app/post.go:762`) and uses core type `burn_on_read` (`public/model/post.go:72`); we don't use that type or its settings. Our custom post type `custom_ephemeral_bor` is rendered by `registerPostTypeComponent` (`registry.ts:444`). The composer action posts content to our endpoint, which encrypts it with a per-message key and creates the placeholder post through `CreatePost`. `MessageWillBeUpdated` (179) refuses edits; `NotificationWillBePushed` (423) and `EmailNotificationWillBeSent` (410) replace text with "You have a burn-on-read message". Destruction deletes the per-message key (crypto-shredding), then the ciphertext, then `DeletePost` (`api.go:753`). `DeletePost` is a soft delete, but the core post never held content, so that is acceptable. Attachments: uploaded to our own encrypted blob store, not to core `FileInfo`. No core change.

**Design**

- Tables: `ephemeral_messages(post_id PK, channel_id, sender_id, ciphertext, key_wrapped, key_id, ttl_at, created_at)`, `ephemeral_reads(post_id, user_id, revealed_at, expires_at)`.
- API: `POST /api/v1/messages`, `POST /api/v1/messages/{post_id}/reveal` (one-time, membership checked with `HasPermissionToChannel`), `GET /api/v1/messages/{post_id}/receipts` (sender only).
- Scheduler: cluster-safe job (plugin `cluster` mutex) every minute.
- Config: `EphemeralSettings.Enable`, `RevealSeconds`, `MaxTTLSeconds`, per-channel allow-list.
- UI: composer toggle, reveal card, countdown, receipts.

**Open-source building blocks:** Go stdlib crypto (AES-GCM); optional `github.com/google/tink` Go (Apache-2.0) for key wrapping. Needs approval.

**Security and threat model**

- Information disclosure: content never in core tables; clients can still screenshot (P3-42 mitigates on mobile; on desktop we only watermark with user name/time — screenshots can't be prevented on web, stated plainly).
- Tampering: reveal is single-use (row lock), keyed per user.
- Repudiation: reveals audited (not content).
- DoS: rate-limit sends; cap size (4 KB text, 10 MB file).
- Elevation: admins can't reveal others' messages (no endpoint); DB admin sees only ciphertext; master key in KMS.

**Tests:** unit (TTL math, shredding); integration (core DB dump contains no plaintext; push payload has no text); e2e (reveal, expiry, receipts, edit blocked); security (replay reveal, reveal by non-member, reveal after removal from channel).

**Dependencies:** P0-02, P0-03, P2-29 (hold), P3-42 (mobile rendering; until then mobile shows "open on desktop").

**Size / Risk:** M / Medium.

**Needs human sign-off:** schema; auth-crypto (key handling); dependency (if Tink); policy (decision 4).

**Out of scope:** end-to-end encryption between clients; burn-on-read in DMs with bots.

---

### P3-38 Cross-classification data spillage handling

**Goal and acceptance criteria**

1. Any user can report a post or file as spilled; detection rules (decision 5) can flag automatically, including a post whose declared marking is above its channel's marking.
2. On a report, the post is **quarantined within 5 s**: hidden from all clients (live WebSocket update), excluded from search, notifications and AI features (P2-18/P2-20), and copied with metadata to an encrypted quarantine store readable only by security officers.
3. The incident record lists likely exposure: channel members at the time, users who loaded the channel since the post was created (from our access log), push/email notifications sent, files and previews, edits, replies and quotes.
4. A security officer can **purge**: post, edit history, replies quoting it, file blobs, thumbnails and previews, link previews, search index entries, our AI caches; and request mobile clients to wipe their caches (P3-42). Each step's result is recorded; items we can't purge (backups, already-sent push notifications, exports) are listed as residual risk in the report.
5. The incident workflow (report → triage → contain → purge → close) is audited and exportable as a report.

**Approach.** Plugin `plugins/markings` (spillage module). Quarantine at read time uses `MessagesWillBeConsumedWithContext` (`hooks.go:216`) and the webapp hides the post on a WebSocket event. **Core change needed for purge**: the plugin API has `DeletePost` (soft delete, `api.go:753`) but no permanent delete of a post, its edit history and its files. We propose a new plugin API method `PermanentDeletePostForSpillage(postID string, opts SpillagePurgeOptions) (*model.SpillagePurgeReport, *model.AppError)`, available only when our config `SpillageSettings.EnablePurgeAPI` is on, which calls the existing app/store permanent delete paths (post, edits with `OriginalId`, `FileInfo` + file store objects, thumbnails, previews) and returns what it removed. Location: `server/public/plugin/api.go` + `channels/app/plugin_api.go`. Search index: DB full text goes with the row; Bleve/OpenSearch deletions verified in the spike.

**Design**

- Tables: `markings_spill_incidents(id, post_id, channel_id, reported_by, detected_by_rule, state, severity, created_at, closed_at)`, `markings_spill_evidence(incident_id, kind, ref, ciphertext, key_id)`, `markings_spill_actions(incident_id, action, actor, result_json, at)`, `markings_channel_access_log(channel_id, user_id, first_seen, last_seen)` (written from `MessagesWillBeConsumedWithContext`, sampled per user/channel/hour to keep it cheap).
- Rules: keyword/regex sets per catalog level; optional on-prem LLM classifier through P0-05 (advisory only).
- API: `/api/v1/spills` (report, list, get, transition, purge), `/api/v1/rules`.
- Permissions: `report_spillage` (all users), `manage_spillage` (ISSO), `view_spillage_quarantine`.
- UI: "Report spillage" in post menu (`registerPostDropdownMenuAction`, `registry.ts:842`), ISSO incident console.

**Open-source building blocks:** none required; rules use Go `regexp` (RE2, linear time, so no ReDoS). Playbooks (P2-16) for incident runbooks.

**Security and threat model**

- Information disclosure: quarantine store encrypted, ISSO-only; incident list shows alias names (P3-35); reporters can't see the content once quarantined.
- Tampering: purge requires two officers; actions chained in P2-31.
- Repudiation: every step audited.
- DoS: false reports could hide legitimate posts: rate-limit per user, ISSO can release.
- Elevation: purge API only callable by our plugin with config on; core change reviewed.

**Tests:** unit (rules, state machine); integration (purge removes rows/files and returns a full report; nothing left in DB dump/file store); e2e (report → hidden for others live → purge); security (non-ISSO can't read quarantine; spilled content not in AI summaries or search).

**Dependencies:** P3-34, P3-36, P3-35, P0-04, P2-31, P2-28/29/30 (holds and exports must record a spill), P3-42 (mobile wipe).

**Size / Risk:** L / High (completeness of purge across every store).

**Needs human sign-off:** schema; core change (purge API); auth-crypto (quarantine encryption); legal (interaction with legal hold).

**Out of scope:** purging backups and external systems; forensic imaging of devices.

---

### P3-39 Air-gapped / offline operation with smart resync

**Goal and acceptance criteria**

1. **M1 (offline):** a documented install from an offline bundle (images, plugins, models, docs) makes **zero outbound connections**, proved by an egress test in CI (network namespace with deny-all + DNS log). Telemetry, marketplace, notices, Gravatar-style lookups, link previews and update checks are off; push uses our self-hosted push proxy.
2. **M2 (resync):** two enclaves (e.g. ship and shore) linked intermittently sync selected channels: messages created on either side during a disconnect appear on the other side within 2 min of reconnection, in causal order, without duplicates.
3. Sync is prioritised and bandwidth-capped: text first, then small files, then large files; an admin sets a link budget.
4. Offline transfer: sync bundles can be exported as signed, encrypted files for sneakernet or a cross-domain solution, and imported on the other side; tampered or replayed bundles are refused.
5. Marking-aware: a channel only syncs to a peer whose accreditation level ≥ channel marking (P3-36).

**Approach.** M1 is configuration, packaging and tests in P1-01's deployment repo; no core change. M2 is a **service** `services/resync` plus a small plugin `plugins/resync` that captures events (`MessageHasBeenPosted`, `MessageHasBeenUpdated`, `MessageHasBeenDeleted`, `ReactionHasBeenAdded/Removed`, file uploads) into an outbox and applies inbound changes through the plugin API. Core shared channels would be the natural mechanism but are **licence-gated** (`channels/app/server.go:885,914`), so `RegisterPluginForSharedChannels` (`api.go:1399`) is not usable without a licence; we don't use it (**needs human sign-off (licensing)**). No core change planned; remote users appear as bot-like "remote" users with a display prefix.

**Design**

- Tables (plugin): `resync_outbox(seq, hlc, peer_id, kind, payload_ref, size, priority, state)`, `resync_peers(id, name, accreditation_marking, cert_fingerprint, link_budget_bps, last_ack_seq)`, `resync_idmap(local_id, peer_id, remote_id)`.
- Ordering: hybrid logical clocks; edits are last-writer-wins by HLC; deletes win over edits.
- Transport: mTLS gRPC/HTTP2 over the link; bundle format = tar of CBOR records, encrypted (age, X25519) and signed (Ed25519), with sequence ranges for replay protection.
- API (service): `/peers`, `/bundles/export`, `/bundles/import`, `/status`.
- UI: admin page for peers, budgets, backlog per channel.

**Open-source building blocks (need approval):** `filippo.io/age` (BSD-3), `github.com/fxamacker/cbor` (MIT), self-hosted `mattermost-push-proxy` (Apache-2.0, verify licence) for M1.

**Security and threat model:** Spoofing (peer certs pinned); Tampering (signed bundles, sequence numbers); Repudiation (bundle import/export audited with hashes); Information disclosure (marking ceiling per peer, encrypted bundles); DoS (bundle size limits, backlog caps, malformed-record fuzzing); Elevation (remote users have no permissions locally beyond posting in synced channels).

**Tests:** egress CI test (M1); unit (HLC ordering, conflict rules); integration (two servers, partition with toxiproxy, reconnect, verify convergence); fuzz (bundle parser); security (replayed, reordered, tampered bundles; peer above its accreditation).

**Dependencies:** P1-01, P3-36, P3-34, P0-05/P1-06 (offline LLM), P3-44 (offline translation), P2-31.

**Size / Risk:** XL / High. **M1 (M):** offline install and zero-egress proof. **M2 (XL):** resync for text only in one direction-pair; files next.

**Needs human sign-off:** schema; dependencies; crypto (bundle signing/encryption); licensing (shared channels not used); accreditation process for cross-domain use.

**Out of scope:** acting as a certified cross-domain solution; syncing user accounts or config; more than two peers in M2.

---

### P3-40 Microsoft 365 Local and GCC High compatibility

**Goal and acceptance criteria**

1. An admin selects a Microsoft cloud environment (`Commercial`, `GCC`, `GCCHigh`, `DoD`, `Custom/Local`) once; all our Microsoft integrations (OIDC with Entra ID P1-02, MS Teams federation P2-24, Graph calls, Intune P3-43) use only that environment's endpoints (e.g. `login.microsoftonline.us`, `graph.microsoft.us`, `dod-graph.microsoft.us` for GCC High/DoD, per Microsoft public docs).
2. In `GCCHigh`/`DoD` modes, a test proves no request goes to a commercial endpoint (egress allow-list test).
3. `Custom/Local` lets an admin enter endpoints for on-premises Microsoft 365 Local deployments (Azure Local), including a private CA bundle.
4. CI fails if any of our plugins hard-code a Microsoft hostname outside the shared package (lint rule).

**Approach.** A shared Go package `plugins/shared/mscloud` (endpoints, token audiences, authority hosts) used by our plugins, plus config in P0-02. No core change. Core's own Office 365 SSO uses `einterfaces/oauthproviders.go` and is an Enterprise feature; we use our generic OIDC (P1-02) instead and don't touch it.

**Design**

- Config: `MicrosoftCloudSettings.Environment`, `CustomAuthorityHost`, `CustomGraphHost`, `CustomCABundle`.
- No tables.
- API: `GET /plugins/<each>/api/v1/mscloud/check` runs a connectivity and token test (admin only).
- UI: one admin console page with environment picker and test button.

**Open-source building blocks:** `github.com/AzureAD/microsoft-authentication-library-for-go` (MIT) for token acquisition with custom authorities. Needs approval.

**Security and threat model:** Spoofing (pinned authority host per environment, issuer validation per cloud); Information disclosure (no fallback to commercial endpoints, ever); Tampering (config changes audited); DoS (timeouts, backoff).

**Tests:** unit (endpoint table per environment); integration against a mock authority per environment; egress test in GCCHigh mode; manual test plan against a real GCC High tenant (needs a test tenant — **open question**).

**Dependencies:** P1-02, P2-24, P3-43, P0-02.

**Size / Risk:** M / Medium (we can't test GCC High without a tenant; "Microsoft 365 Local" endpoints are still evolving).

**Needs human sign-off:** dependency; auth (token audiences); access to test tenants.

**Out of scope:** FedRAMP/IL accreditation itself; Exchange/SharePoint integrations not already in our plan.

---

### P3-41 LLM model fallback

**Goal and acceptance criteria**

1. An admin defines, per use (chat bot, summaries, agents, translation), an ordered fallback chain of models from P2-21's model registry.
2. On a retryable failure (connect error, timeout, HTTP 429/5xx, context-length error with a larger-context alternative), the gateway retries the next model within the request's deadline; non-retryable errors (400 validation, content policy) are not retried.
3. A circuit breaker opens after N failures in a window and skips that model until a health probe succeeds.
4. **Classification guard:** a request from a channel at marking M can only fall back to models accredited for ≥ M (e.g. never from an on-prem model to a cloud model for a classified channel). If no model qualifies, the request fails closed with a clear message.
5. Each fallback is recorded (P2-21 token tracking, P0-03 audit for config changes) and visible as a metric; responses say which model answered.

**Approach.** Extend the LLM gateway (P0-05) — a service, so no plugin or core change. If P0-05 adopted an existing gateway (e.g. LiteLLM, MIT, which already has fallbacks and cooldowns), configure it instead of building; otherwise implement in Go.

**Design**

- Gateway config: `chains: [{use, models: [{id, timeout_ms, max_retries}], breaker: {failures, window_s, cooldown_s}}]`; model registry gains `accreditation_marking`.
- Request carries `channel_marking` from the calling plugin (signed internal header).
- Tables: none new beyond P2-21 usage rows gaining `fallback_from`, `fallback_reason` (**schema**).
- Metrics: `llm_fallback_total{from,to,reason}`, breaker state.
- UI: chain editor in the LLM admin page (P2-21).

**Open-source building blocks (need approval):** `github.com/failsafe-go/failsafe-go` (MIT) or `github.com/sony/gobreaker` (MIT); or LiteLLM (MIT) if P0-05 chose it.

**Security and threat model:** Information disclosure (marking guard is the main control; fail closed); Tampering (signed internal header so a plugin can't lower its marking); DoS (deadline budget, no retry storms: jittered backoff, per-model concurrency caps); Repudiation (fallback logged per request).

**Tests:** unit (retryable classification, chain order, breaker); integration (fake providers returning 429/500/timeouts); security (classified request never reaches cloud model, including when all on-prem models are down).

**Dependencies:** P0-05, P2-21, P3-36 (markings), P1-07.

**Size / Risk:** S–M / Low (High impact if the guard is wrong).

**Needs human sign-off:** dependency; schema (usage columns).

**Out of scope:** response quality comparison; automatic model selection by cost.

---

### P3-42 Secure mobile: biometrics, encryption, ephemeral mode, screenshot prevention

**Goal and acceptance criteria (M1)**

1. The server publishes a signed mobile security policy at `GET /plugins/mobile-policy/api/v1/policy` (biometric lock, idle timeout, screenshot prevention, jailbreak/root block, ephemeral mode, wipe-on-logout), per user group.
2. The mobile fork enforces it: biometric/PIN app lock after idle; Android `FLAG_SECURE`; on iOS (no screenshot-blocking API exists) blur in app switcher, hide content during screen recording/mirroring (`UIScreen.isCaptured`) and report screenshots as audit events; block on jailbroken/rooted devices.
3. Data at rest: local DB encrypted (SQLCipher) with a key in Keychain/Keystore (hardware-backed where available); files cache encrypted.
4. **Ephemeral mode:** nothing persisted to disk (in-memory DB, no file cache, no notification content); all local data erased on background timeout or logout.
5. Remote wipe: an admin action (audited) sends a wipe event; the client erases local data at next connect; P3-38 uses the same event.
6. Device posture (compliant / not) is reported with platform attestation (Play Integrity, App Attest) to feed P3-33 M2.
7. Meets OWASP MASVS-STORAGE, -AUTH and -RESILIENCE controls listed in the ticket's test plan.

**Approach.** Plugin `plugins/mobile-policy` (server) + **fork of `mattermost-mobile`** (separate repo). Core has `NativeAppSettings.MobileEnableBiometrics`, `MobilePreventScreenCapture`, `MobileJailbreakProtection` (`public/model/config.go:3427-3430`), but they reach clients only with a licence (`config/client.go:~446`, `MinimumEnterpriseLicense`), so we don't use them; the fork reads our endpoint instead. We must not patch any licence check in the mobile app; where the mobile app's own code gates a feature on licence, we add a separate code path keyed on our policy. **A human must check the mobile repo's licence and whether those features live in source-available parts** before work starts.

**Design**

- Tables: `mobpol_policies(id, scope, json, version)`, `mobpol_devices(device_id, user_id, platform, attested_at, compliant, attestation_hash)`, `mobpol_wipe_requests(id, user_id, device_id, requested_by, state)`.
- API: `GET /policy`, `POST /attest`, `POST /wipe` (admin), `GET /wipe/pending` (client).
- WebSocket event `mobpol_wipe`.
- UI: admin policy editor, device list, wipe button.
- Mobile fork: policy fetch at login and on reconnect; lock screen; SQLCipher build of WatermelonDB's SQLite adapter (spike); ephemeral DB adapter.

**Open-source building blocks (need approval):** SQLCipher Community Edition (BSD-style), `react-native-keychain` (MIT), `expo-local-authentication` or `react-native-biometrics` (MIT), `jail-monkey` (MIT), Google Play Integrity / Apple App Attest (platform services, terms to check).

**Security and threat model:** Spoofing (attestation verified server-side, nonce-bound); Tampering (policy signed by server key; rooted devices blocked; root detection is best-effort, stated plainly); Information disclosure (encrypted DB, ephemeral mode, notification content off); DoS (wipe can't be triggered by non-admins); Elevation (a client claiming compliance without attestation is treated as non-compliant).

**Tests:** server unit/integration (policy, attestation verify, wipe flow); mobile unit; device e2e (Detox) on Android + iOS; security: MASVS checklist, MobSF static scan, filesystem inspection after logout in ephemeral mode, screenshot attempt on Android.

**Dependencies:** P0-02, P0-03, P0-04, P3-33 (posture consumer), P3-38 (wipe), P1-01.

**Size / Risk:** XL / High. **M1 (L):** server policy + Android `FLAG_SECURE` + biometric lock + root detection + remote wipe. M2: SQLCipher + ephemeral mode + attestation.

**Needs human sign-off:** licensing (mobile repo), schema, dependencies, auth-crypto (attestation, keys), app-store distribution (our own bundle IDs and signing).

**Out of scope:** MDM enrolment (P3-43 covers MAM); desktop app hardening; preventing photos of screens.

---

### P3-43 Microsoft Intune MAM support

**Goal and acceptance criteria**

1. Our mobile fork integrates the Intune App SDK so Intune app protection policies (PIN, copy/paste restriction, save-as restriction, selective wipe) apply on enrolled and unenrolled (MAM-WE) devices.
2. Sign-in with MSAL against Entra ID (environment from P3-40) yields an access token; our server exchanges it for a session only if signature, issuer, tenant, audience and expiry are valid, and maps it to an existing user (by immutable object id first, then UPN/email per config).
3. Selective wipe from Intune removes our app's data (reuses P3-42 wipe).
4. Login attempts and wipes are audited; failures return generic errors.

**Approach.** Server: plugin endpoint in the OIDC plugin (P1-02), `POST /plugins/oidc/api/v1/mam/exchange`, creating a session with `CreateSession` (`api.go:217`). Core has `App.LoginByIntune` (`channels/app/oauth.go:860`) backed by `einterfaces.IntuneInterface` (`einterfaces/intune.go`), registered only by the enterprise build; we don't implement or register that interface (**needs human sign-off (licensing)**). Our endpoint is independent. **Spike**: whether the mobile app's login flow can call a plugin endpoint and receive a normal session token; if not, a minimal **core change**: a new generic "external token exchange" extension point that a plugin implements, gated by our config. Client: mobile fork with Intune App SDK (iOS/Android) and MSAL.

**Design**

- Tables: `oidc_mam_logins(id, user_id, tenant_id, oid, device_id, at, result)`.
- Config: `MamSettings.Enable`, `TenantID`, `ClientID`, `Audience`, `UserMatch` (`oid|upn|email`), `AllowCreate=false` default.
- API: `POST /mam/exchange` (rate-limited per IP and per oid).
- UI: admin page; Entra app registration guide (docs).

**Open-source building blocks (need approval):** `github.com/coreos/go-oidc` (Apache-2.0) or `github.com/lestrrat-go/jwx` (MIT) for JWT/JWKS; MSAL for React Native (Microsoft, MIT); **Intune App SDK — Microsoft licence, legal must review** (decision 10).

**Security and threat model:** Spoofing (strict issuer/tenant/audience; JWKS rotation; token replay window via `jti`/`iat` cache); Tampering (TLS only, no token in logs); Repudiation (audit per exchange); Information disclosure (generic errors); DoS (rate limits); Elevation (no auto-create by default; no admin role mapping from claims).

**Tests:** unit (token validation matrix: wrong tenant, audience, expired, alg none, key rotation); integration with a mock JWKS; manual Intune tenant test plan (needs tenant); mobile e2e on enrolled device.

**Dependencies:** P1-02, P3-40, P3-42, P0-03.

**Size / Risk:** L / High (SDK licence, test tenant, mobile fork).

**Needs human sign-off:** licensing (Intune SDK, core interface not used), auth (token exchange), schema, dependency, possible core change.

**Out of scope:** Intune MDM device enrolment; Windows/desktop MAM.

---

### P3-44 Automatic message translation

**Goal and acceptance criteria**

1. When enabled for a channel, each message not in a reader's language (user locale, P1-15) shows a translation below the original with a "translated from X" label and a toggle to the original.
2. Translation is lazy and cached: first view triggers it; later viewers in the same language get the cached text; edits invalidate it.
3. Engine choice per marking: classified channels (P3-36) may only use engines accredited for that marking (default: the local LibreTranslate instance). With the flag off, no text leaves the server.
4. p95 extra latency for a cached translation < 50 ms; uncached < 2 s for 500 characters on the reference hardware.
5. Admin settings changes and per-channel toggles are audited; usage is metered (P2-21 when the LLM engine is used).

**Approach.** Plugin `plugins/translate` + engine service (LibreTranslate container, or the LLM gateway P0-05). Core auto-translation is an einterface (`einterfaces/autotranslation.go`) wired in `channels/app/post.go:544,1232,1730,1770` and only active with the enterprise implementation; we don't implement it. The webapp fetches translations in batches from our endpoint when posts render (`registerPostMessageAttachmentComponent`, `registry.ts:220` — **spike** to confirm it can render under every post; fallback `registerPostDropdownMenuAction` "Translate" on demand). Language detection server-side on `MessageHasBeenPosted` (`hooks.go:187`) so it's done once. No core change.

**Design**

- Tables: `translate_cache(post_id, edit_at, lang, text, engine, created_at)` with TTL cleanup tied to retention (P2-28) and spill purge (P3-38); `translate_channels(channel_id, enabled, engine)`; `translate_post_lang(post_id, lang, confidence)`.
- API: `POST /api/v1/translations:batch` (`{post_ids, lang}`; membership checked per post), `PUT /api/v1/channels/{id}`.
- Config: `TranslateSettings.Enable`, `Engines[]` (url, accreditation_marking), `DefaultEngine`, `MaxChars`.
- UI: channel toggle, translation block, user preference "always show original".

**Open-source building blocks (need approval):** LibreTranslate (AGPL-3.0) with Argos Translate models (licences vary per model — check each); `github.com/pemistahl/lingua-go` (Apache-2.0) for detection. This is a clear "use, don't build".

**Security and threat model:** Information disclosure (marking-bound engines; no translation of burn-on-read P3-37 or quarantined P3-38 posts; cache rows deleted with the post); Tampering (engine output rendered as plain text, Markdown re-sanitised; prompt-injection irrelevant for MT engine, handled by P0-05 for LLM engine); DoS (per-user and per-channel rate limits, max chars, queue); Elevation (batch endpoint checks channel read permission per post).

**Tests:** unit (cache key, invalidation on edit); integration (LibreTranslate container in CI); e2e (two users, two locales); security (non-member requests translation of a post → 403; classified channel never calls a cloud engine; translation removed after delete/purge).

**Dependencies:** P1-15, P0-05, P2-21, P3-36, P2-28, P3-38.

**Size / Risk:** M / Medium.

**Needs human sign-off:** schema; dependencies (LibreTranslate, models).

**Out of scope:** translating files, voice/call transcripts (P2-23 later), outgoing translation of the sender's text.

---

### P3-45 Anonymous URLs for mission partners

**Goal and acceptance criteria** (assumes decision 8)

1. When enabled, every new team and channel gets an opaque URL slug (random 26-char ID), so URLs, browser history, proxy logs and bookmarks don't reveal names; display names are unchanged.
2. Existing teams/channels can be converted by an admin job (dry-run first); old slugs stop resolving (documented as breaking links).
3. Users can't set a readable slug while enabled (`ChannelWillBeUpdated` refuses a non-opaque name).
4. Browser tab titles show a generic title (configurable), not channel/team display names.
5. Conversion and setting changes are audited.

**Approach.** Plugin `plugins/anon-urls`. Core `PrivacySettings.UseAnonymousURLs` (`public/model/config.go:2537`) is honoured only with Enterprise Advanced (`api4/team.go:86`, `api4/channel.go:171`, `app/plugin_api.go:201,513`): we leave it alone. Channels: `ChannelHasBeenCreated` (`hooks.go:228`) renames the new channel with `UpdateChannel` (`api.go:535`), and `ChannelWillBeUpdated` (`hooks.go:526`) enforces it. There is **no** `ChannelWillBeCreated` or `TeamWillBeCreated` hook, so the readable name exists briefly (in the create response, the `channel_created` WebSocket event and logs). To close that window we propose a small **core change**: new hooks `ChannelWillBeCreated(c, channel) (*model.Channel, string)` and `TeamWillBeCreated(c, team) (*model.Team, string)`, called from `App.CreateChannel` and `App.CreateTeam` in `server/channels/app`. Tab title: webapp plugin overrides `document.title` (spike: core may reset it on navigation; if so, a tiny core hook in the title component).

**Design**

- Tables: `anonurls_conversions(id, kind, object_id, old_name_hash, new_name, converted_by, at)` (old name hashed, not stored).
- API: `POST /api/v1/convert` (dry-run flag), `GET /api/v1/conversions`.
- Config: `AnonURLSettings.Enable`, `GenericTitle`.
- UI: admin page with dry-run report.

**Open-source building blocks:** none.

**Security and threat model:** Information disclosure (main goal; residual window without core hook stated); Tampering (slug enforcement on update); Repudiation (conversions audited); DoS (conversion job batched); Spoofing (n/a).

**Tests:** unit (slug generation, enforcement); integration (create channel via API, plugin API, import → slug opaque); e2e (URL and title don't contain names); security (logs/websocket events checked for readable names with and without the core hook).

**Dependencies:** P0-02, P0-03, P1-13 (guest mission partners).

**Size / Risk:** S–M / Low.

**Needs human sign-off:** schema; core change (create hooks); product (decision 8).

**Out of scope:** account-less partner links; hiding display names.

---

### P3-46 Scale to 200,000 concurrent users

**Goal and acceptance criteria**

1. **M1:** reproducible load-test harness and capacity model; measured ceiling of our P2-32 cluster published with bottlenecks ranked (DB, WebSocket hub, cluster messaging, file store, plugins).
2. **M2:** 100,000 concurrent users on the reference topology with p99 post latency < 500 ms and < 0.1 % errors for 2 h.
3. **M3:** 200,000 concurrent users under the same SLO, with all Phase 3 plugins enabled (ABAC hooks, markings, translation) and their overhead measured separately.
4. Every core change made for performance is isolated, benchmarked before/after, and recorded in `docs/core-changes.md`.

**Approach.** Mostly ops and profiling, building on P2-32's HA design (core clustering is `einterfaces.ClusterInterface`, registered in `channels/app/platform/enterprise.go:11`, licence-gated: whatever P2-32 decided applies here). Known gates: **DB read replicas** are ignored without a licence (`channels/store/sqlstore/store.go:477,551`), and core metrics use `metricsInterfaceFn` (`platform/enterprise.go:41`). We won't change those gates (decision 11). Our metrics come from plugin `ServeMetrics` (`hooks.go:435`), Postgres/node exporters and the load tool. Likely work: Postgres tuning and partitioning of large plugin tables, PgBouncer, WebSocket connection tiering behind HAProxy/nginx, cache sizing, plugin hook cost budgets (hooks like `MessagesWillBeConsumedWithContext` run on every read: each Phase 3 plugin gets a latency budget).

**Design**

- No product schema; load-test infra in `services/loadtest/` (Terraform/Ansible from P1-01).
- Dashboards: Grafana for API latency, WS connections, DB, hook timings.
- Capacity doc: users per app node, DB size and IOPS, connection counts.

**Open-source building blocks (need approval):** `mattermost-load-test-ng` (licence to verify; believed Apache-2.0), PgBouncer (ISC), HAProxy (GPL-2.0, used as a separate process), Prometheus (Apache-2.0), Grafana (AGPL-3.0), optional Pgpool-II (BSD-style) for decision 11.

**Security and threat model:** DoS (main: rate limits per user/IP, WS connection caps, backpressure); Information disclosure (load-test data synthetic only; test env isolated); Tampering (infra as code reviewed); Elevation (load-test admin tokens short-lived, not in prod).

**Tests:** the load tests themselves (soak, spike, reconnect storm after node loss); regression benchmarks for every perf core change; chaos (kill DB primary, kill app node at 100k).

**Dependencies:** P2-32, P1-01, all P3 plugins for M3.

**Size / Risk:** XL / High (cost of infrastructure; read-replica decision may cap DB scale). **M1 (M):** harness + baseline at 50k.

**Needs human sign-off:** infrastructure budget; dependencies; any core change; licensing (decision 11).

**Out of scope:** multi-region active-active; 200k on a single node.

---

## Risks

- **Core surfaces we don't control** (sidebar names, email, push, search snippets, mobile) are where masking, spillage and burn-on-read leak; each ticket lists them and has a DB/log grep test.
- **Hook performance:** P3-33, P3-35, P3-38 and P3-44 all add work to read paths; P3-46 assigns budgets and measures them.
- **Licensing:** several natural hooks are licence-gated; every new core extension point must be reviewed so it is a new capability gated by our config, not a way to turn on Mattermost's paid code.
- **Mobile:** P3-37/38/42/43 depend on a mobile fork whose licence is unverified.
- **Policy correctness:** marking catalogs and spillage procedures need a security officer, not engineers, to sign off.
- **Test environments:** GCC High and Intune need real tenants we don't have.

## Out of scope for Phase 3

Certification/accreditation (FedRAMP, IL5/6, NATO accreditation), cross-domain solution certification, end-to-end encryption, desktop app hardening beyond the web view, multi-region active-active.

## Core changes proposed (to record in docs/core-changes.md when approved)

| Ticket | Change                                                       | Where                                                                       |
| ------ | ------------------------------------------------------------ | --------------------------------------------------------------------------- |
| P3-33  | `ChannelAccessWillBeChecked` plugin hook (M2)                | `public/plugin/hooks.go`; calls from `app/authorization.go:134`, WS hub     |
| P3-34  | Login page banner mount (only if spike fails)                | webapp login route                                                          |
| P3-38  | `PermanentDeletePostForSpillage` plugin API                  | `public/plugin/api.go`, `channels/app/plugin_api.go`                        |
| P3-43  | External token exchange extension point (only if spike fails)| `channels/app` login path                                                   |
| P3-45  | `ChannelWillBeCreated`, `TeamWillBeCreated` hooks            | `public/plugin/hooks.go`; `App.CreateChannel`, `App.CreateTeam`             |
| P3-46  | Performance fixes, each benchmarked                          | TBD by profiling                                                            |
