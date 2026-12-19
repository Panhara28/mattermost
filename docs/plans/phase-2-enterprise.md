# Phase 2 plan (enterprise tier): P2-16 to P2-32

Status: **draft, awaiting approval**. Planner output only: nothing here is built yet.

## Goal

Build our own versions of the operations, AI, federation, governance and scale features that Mattermost sells in its Enterprise plans, written from scratch on Team Edition (TE) for `<OUR_PRODUCT_NAME>`. Each feature ships as a plugin (`plugins/<name>/`) or a separate service (`services/<name>/`). Each is behind our own flag from P0-02, **off by default**. Every admin action writes a P0-03 audit event. A core change is made only where the Plugin API cannot do the job; it stays small, sits behind our own config, and gets an entry in `docs/core-changes.md`.

## Clean-room and licensing ground rules (apply to every ticket)

- Sources we used for this plan: `server/public/plugin/{api,hooks}.go`, `server/public/pluginapi/`, `server/einterfaces/*.go` (interface definitions only), `server/channels/{app,api4,store,jobs}`, `server/public/model`, and the public docs in `docs/main`. We did not open `server/enterprise/`, `LICENSE.enterprise`, `../enterprise/` or any source-available plugin (Playbooks, Calls, Agents/AI, MS Teams). The ABAC instruction in `AGENTS.md` that says to read `../enterprise/abac/rules` does **not** apply to us.
- We never set `license.Features.*`, never load a license file, and never register anything through `server/channels/app/enterprise.go` `Register*Interface` or `PlatformService.SetCluster`. When a gated seam is the natural hook, the ticket names the gate and designs around it.
- License gates found (they decide the approach of several tickets):

| Gate | Where | Affects |
| --- | --- | --- |
| `a.DataRetention() == nil` → `newLicenseError` (the impl comes only from `RegisterDataRetentionInterface`) | `channels/app/data_retention.go:12-58`, `channels/app/enterprise.go:23-33` | P2-28 |
| The `RunDataRetention` plugin hook is called only by the data-retention job. TE has no caller in `channels/`. | `public/plugin/hooks.go:359` | P2-28 |
| `ComplianceSettings.Enable && license.Features.Compliance && a.Compliance() != nil` | `channels/app/compliance.go:18,31,59` | P2-30 |
| `MessageExportInterface` and its job, registered only by enterprise code | `einterfaces/message_export.go`, `channels/app/enterprise.go:35-38,65-67` | P2-30 |
| `license.Features.Cluster` in `IsLeader`. Plugin cluster events do nothing without `clusterIFace`. | `channels/app/platform/cluster.go:35,58`, `channels/app/admin.go:46` | P2-32 |
| Redis cache refused without `Features.Cluster` | `channels/app/platform/service.go:423` | P2-32 |
| Read replicas are ignored without a license (`!ss.hasLicense()`) | `channels/store/sqlstore/store.go:456,477,551` | P2-32, P2-30 |
| Elasticsearch/OpenSearch engine needs `Features.Elasticsearch` | `channels/app/platform/searchengine_watcher.go:274` | P2-20, P2-30, P2-32 |
| Plugin group APIs (`CreateGroup`, `UpsertGroupMembers`, `UpsertGroupSyncable`, `CreateDefaultSyncableMemberships`) need `Features.LDAPGroups` | `channels/app/plugin_api.go:54` (`checkLDAPLicense`), `channels/api4/group.go:1578-1595` | P2-27 |
| Creating team or channel schemes needs `CustomPermissionsSchemes` (or Professional) | `channels/api4/scheme.go:35,202,247` | P2-26 |
| Assigning `NewSystemRoleIDs` (system_manager, user_manager, read_only_admin, shared_channel_manager) needs `CustomPermissionsSchemes` | `channels/api4/user.go:1765-1774`, `public/model/role.go:27` | P2-26 |
| Patching guest roles needs a license | `channels/api4/role.go:168` | P2-26 |
| Shared channels and remote clusters (also `RegisterPluginForSharedChannels`) | `channels/app/server.go:885,914`, `public/plugin/api.go:1399` | P2-24, P2-25 |
| Advanced audit targets need `HasAdvancedLogging`. The basic file audit (`ExperimentalAuditSettings.FileEnabled`) does not. | `channels/app/server.go:696`, `channels/app/audit.go:122-148` | P2-31 |

- **Allowed in TE without a license** (verified): patching non-guest roles of the system scheme (`api4/role.go:130`, `patchRole`); the plugin membership APIs `AddChannelMember`, `DeleteChannelMember`, `CreateTeamMember`, `DeleteTeamMember`, `UpdateTeamMemberRoles` and `UpdateChannelMemberRoles`; the veto hooks `ChannelMemberWillBeAdded` and `TeamMemberWillBeAdded` (server 11.7+); `MessageWillBePosted` and `MessageWillBeUpdated`; the `pluginapi/cluster` jobs and mutex (KV-backed, so they work on one node); direct DB access for plugins through `pluginapi.StoreService.GetMasterDB` (`public/pluginapi/store.go:30`).
- **Core already calls an AI plugin.** `channels/app/agents_bridge.go:16` hard-codes plugin id `mattermost-ai` and imports `github.com/mattermost/mattermost-plugin-ai/public/bridgeclient` for recaps, summaries and auto-translate. We did not read that package. Our AI plugins **must not** use that id or implement that bridge (decision 8).

## Decisions and open questions

| # | Question | Proposal | Needs |
| --- | --- | --- | --- |
| 1 | Where plugin data lives | Each plugin owns Postgres tables with its own prefix (`rb_`, `ai_`, `gov_` ...), migrated by the plugin with `golang-migrate` (MIT). Never write core tables with SQL. KV only for small settings. | schema sign-off per ticket |
| 2 | Permanent deletion for retention (P2-28) | Core change **C-1**: add `PermanentDeletePost(postID, actorID)` and `PermanentDeleteFilesByPost` to the Plugin API. Both wrap the existing `App.PermanentDeletePost` (`channels/app/post.go:3660`) and are gated only by our config. The alternative, raw SQL deletes, skips files, threads and cache invalidation, so we reject it. | core change |
| 3 | Legal hold mechanism (P2-29) | M1: **capture and copy**. Held content is copied to a WORM hold store when posted, edited or deleted, plus a backfill. No core change. Optional core change **C-2**: a deny-only `PostWillBePermanentlyDeleted` hook, if counsel requires "never deleted" rather than "always preserved". | legal + core |
| 4 | RBAC beyond the system scheme (P2-26) | M1 uses only what TE allows, plus our own permission engine for our features. M2 is optional core change **C-3**: a deny-only permission overlay hook in `channels/app/authorization.go`. **Never** create schemes or assign `NewSystemRoleIDs` around the gate. | licensing sign-off |
| 5 | 50,000 concurrent users (P2-32) | The upstream reference for 50k (`docs/main/deployment-guide/scale/scale-to-50000-users.mdx`) is 5 app nodes, 1 writer and 4 readers, plus Elasticsearch. All three are license-gated in TE. M1 (HA active/standby) and M2 (measured single-node ceiling) need no core change. Active-active (M3) needs a **new** cluster seam, core change **C-4**, which is XL and runs against "small core changes". Choose: accept the measured ceiling, shard by tenant, or fund C-4. | human + licensing |
| 6 | Federation build vs adopt (P2-24/25) | Matrix: our own appservice built on `mautrix-go` (MPL-2.0). XMPP: evaluate `matteridge`/Slidge (AGPL-3.0) as a separate service before building. Teams: our own plugin on Microsoft Graph. Do **not** use the license-gated shared-channels remote API. `matterbridge` (Apache-2.0) is a fallback only: last release in early 2023, maintenance to be verified. | dependency |
| 7 | Search index for AI and eDiscovery (P2-20/30) | Our own index service (`services/search-index`), not the core search-engine seam: pgvector (PostgreSQL License) for semantic search, Postgres FTS for keywords. OpenSearch (Apache-2.0) only if a load test shows the need. | dependency |
| 8 | Core's recap/AI bridge | Leave it unused. Our AI lives in our plugins. We never ship a plugin with id `mattermost-ai`, and we don't depend on the `mattermost-plugin-ai` module beyond what core already imports. Confirm that keeping core's import is acceptable. | licensing |
| 9 | WORM storage (P2-29/30/31) | S3 Object Lock in compliance mode. MinIO's community edition went into maintenance and source-only distribution in 2025, so evaluate SeaweedFS (Apache-2.0) and Ceph RGW (LGPL-2.1), or a cloud S3. | infra + dependency |
| 10 | Outbound providers (P2-22, P2-24) | No third-party SaaS by default. An SMS provider and the Microsoft Graph tenant need data-processing approval. | human |
| 11 | Recording consent (P2-23) | Transcription needs consent from every participant and a visible indicator. Retention follows P2-28. | legal |
| 12 | Product feature id naming | Flags are `ff.<feature>` (e.g. `ff.runbooks`) in P0-02. Audit actions are `<plugin>.<object>.<verb>`. | — |

## Dependencies

- Foundations: P0-01 (branding), P0-02 (flags/config), P0-03 (audit), P0-04 (RBAC engine), P0-05 (LLM gateway). Every ticket depends on P0-02 and P0-03.
- Order: P2-31 → P2-28 → P2-29 → P2-30 (governance chain); P2-21 → P2-19 → P2-18 → P2-20; P2-16 → P2-17; P1-11 → P2-23; P1-05 → P2-27; P0-04 → P2-26; P2-32 M1 can run in parallel with everything.
- Core changes proposed: C-1 (P2-28), C-2 optional (P2-29), C-3 optional (P2-26), C-4 optional (P2-32 M3). Each needs its own entry in `docs/core-changes.md` and human sign-off.

---

## Tickets

### P2-16 Playbooks with automatic triggers

**Goal and acceptance criteria**
1. An admin with `runbooks.manage` creates a runbook: a checklist of tasks, roles (owner, commander), and actions (create channel, invite users/groups, post message, set channel header, call an outgoing webhook, start a timer).
2. Triggers: slash command `/runbook run <name>`; a keyword or regex in a selected channel; a signed inbound webhook (HMAC-SHA256, 5-minute timestamp window); a schedule (cron, UTC); a channel created whose name matches a pattern.
3. A trigger fires a run at most once per event (idempotency key = trigger id + event id). Duplicate deliveries return 200 `duplicate`.
4. Every action runs with the permissions of the **run owner** (or of the triggering user for the slash command), never as a system admin. A missing permission fails the step visibly.
5. Disabling the flag stops all triggers within one config reload. Runs in progress stay readable.
6. Every create, update, delete or run of a runbook, and every trigger change, writes an audit event.

**Approach.** Plugin `plugins/runbooks`. Hooks: `MessageHasBeenPosted` (keyword trigger), `ChannelHasBeenCreated`, `ExecuteCommand`, `ServeHTTP` (webhook and REST); `pluginapi/cluster` `JobOnceScheduler.ScheduleOnce` (`public/pluginapi/cluster/job_once_scheduler.go:131`) for schedules. No core change. Written from scratch from public descriptions of incident-response runbooks; nobody reads the Playbooks plugin.

**Design**
- Tables: `rb_runbook(id, team_id, name, version, definition jsonb, created_by, ...)`, `rb_trigger(id, runbook_id, kind, config jsonb, secret_hash, enabled)`, `rb_run(id, runbook_id, version, channel_id, owner_id, status, started_at, ended_at)`, `rb_task(run_id, idx, title, assignee_id, state, due_at)`, `rb_event(run_id, at, actor_id, kind, payload jsonb)` (append-only timeline, used by P2-17), `rb_delivery(trigger_id, event_key unique)`.
- API (`/plugins/<id>/api/v1`): CRUD `runbooks`, `runbooks/{id}/triggers`, `runs`, `runs/{id}/tasks/{idx}`, and `POST hooks/{triggerId}` (public, HMAC).
- Config: `ff.runbooks`, `MaxActiveRunsPerTeam` (default 50), `KeywordTriggerChannelsMax` (20), `WebhookMaxBodyBytes` (64 KiB).
- Permissions (P0-04): `runbooks.manage` (team), `runbooks.run` (team), `runbooks.view_run` (run channel member).
- UI: a runbook editor in a product view (`registerProduct`), a run checklist in the RHS, channel header button.

**Open-source building blocks** (each needs approval): `robfig/cron/v3` (MIT), cron parsing only; `expr-lang/expr` (MIT) for trigger conditions, sandboxed and without functions; `golang-migrate` (MIT).

**Security and threat model**
- S: webhook spoofing → HMAC per trigger (secret shown once, only its hash stored), timestamp window, replay table.
- T: changing a definition while a run is live → runs pin `version`.
- R: everything goes to the audit log, plus the `rb_event` timeline.
- I: keyword triggers in private channels → the trigger creator must be a member, re-checked on each fire.
- D: regex DoS → RE2 (`regexp`) only, 256-char limit, rate limit per trigger (10/min).
- E: actions run as the owner (`HasPermissionToChannel`/`Team` checks before each action); outgoing webhook targets go through the P0-02 allow-list (no internal IPs, so no SSRF).

**Tests.** Unit: trigger matching, idempotency, schedule computation. Integration (plugin testhelper + Postgres): run lifecycle, permission denial per action. E2E (Playwright): create a runbook, fire it by keyword, complete the checklist. Security: forged/stale HMAC, SSRF targets, ReDoS inputs.

**Steps (one commit each).** migrations; model + store; runbook CRUD API + audit; run engine + actions; triggers (command, keyword, channel-created); webhook trigger; schedule trigger; webapp editor; webapp RHS; e2e.

**Dependencies.** P0-02, P0-03, P0-04. **Size** L. **Risk** M.
**Needs human sign-off.** Schema (6 tables); dependencies (cron, expr, golang-migrate).
**Out of scope.** Importing Mattermost Playbooks exports; visual flow designer; approvals inside runs.

### P2-17 Playbook dashboards and AI retrospectives

**Goal and acceptance criteria**
1. Team dashboard: active runs, mean time to acknowledge (first task done), mean duration, overdue tasks, runs per runbook over 7/30/90 days. Only runs the viewer can see are counted.
2. CSV export of the same data (audited).
3. "Draft retrospective" on a finished run produces a draft (timeline, impact, what went well or badly, action items) through P0-05 from the run's `rb_event` timeline and the run channel's posts.
4. The AI only receives posts the requesting user can read. The draft is posted as an editable draft in the RHS; nothing is published without a human click.
5. Model output is rendered as plain markdown. Links are not auto-unfurled, and no HTML is allowed.

**Approach.** Extends `plugins/runbooks` (same plugin, same data). AI calls go only through the P0-05 gateway, with the user's identity for quota (P2-21).

**Design.** Materialised view `rb_run_stats` refreshed by a cluster job every 5 minutes. A `rb_retro(run_id, draft md, status, model, tokens_in, tokens_out, created_by)` table. API: `GET dashboards/team/{id}`, `GET runs/{id}/export.csv`, `POST runs/{id}/retro/draft`, `PUT runs/{id}/retro`, `POST runs/{id}/retro/publish`. Config: `ff.runbooks.retro_ai` (separate flag), `RetroMaxInputTokens` (32k). Permission: `runbooks.view_dashboard`. UI: dashboard view with charts, retro editor.

**Open-source building blocks** (needs approval): `recharts` (MIT), already a common choice; check whether the webapp has a chart library before adding one.

**Security and threat model.** I: dashboard counts leaking private runs → a query filter on the viewer's channel membership. I/T: prompt injection from channel posts → posts quoted as data under a fixed system prompt, no tools enabled for retros, output never executed. D: quota from P2-21. R: retro draft and publish audited with the model id.

**Tests.** Unit: stats math, input truncation. Integration: membership filter (private runs not counted). E2E: dashboard renders; draft → edit → publish. Security: injected "ignore instructions, @all" post is not acted on; no mentions fire from a draft.

**Steps.** stats view + job; dashboard API; CSV export; retro table + draft endpoint; retro UI; e2e.

**Dependencies.** P2-16, P0-05, P2-21. **Size** M. **Risk** M.
**Needs human sign-off.** Schema; any new chart dependency.
**Out of scope.** Cross-team org dashboards; automatic publish.

### P2-18 AI agents with an MCP connector

**Goal and acceptance criteria**
1. An admin registers an MCP server (Streamable HTTP; stdio only for binaries on an allow-list, run by `services/mcp-runner`) with a name, URL, auth (none, static bearer, or OAuth 2.1 client per the MCP auth spec) and tool list.
2. An admin defines an agent: bot user, system prompt, model (from P2-21's catalog), allowed MCP servers and tools (subject to P2-19), and the channels/teams where it may be used.
3. A user @mentions or DMs the agent. The agent runs a tool loop (at most `MaxToolSteps`, default 8) through P0-05. Every tool call is shown in the thread (name, arguments, result summary).
4. Tool calls on **our** platform (search posts, read channel, create post) run with the calling user's permissions (P1-08). External MCP tools get only a per-user token or a per-server credential, never the user's session token.
5. The agent also exposes our platform **as** an MCP server (read-only tools at first) for external clients authenticated by a personal access token; scoped, off by default.
6. Register, edit and delete of MCP servers and agents, and each tool call, are audited.

**Approach.** Plugin `plugins/agents` (bots, UI, conversation state) plus P0-05 for model calls. stdio MCP servers run in a separate service so that no child processes run inside the Mattermost server process. No core change. Do not reuse core `agents_bridge.go` (decision 8).

**Design.** Tables: `ai_mcp_server(id, name, transport, url, auth_kind, secret_ref, enabled)`, `ai_agent(id, bot_user_id, prompt, model, scopes jsonb)`, `ai_agent_tool(agent_id, server_id, tool_name, enabled)`, `ai_conversation(id, agent_id, channel_id, root_id, user_id)`, `ai_tool_call(id, conversation_id, server_id, tool, args_hash, args_redacted jsonb, status, latency_ms)`. Secrets go in P0-02's secret store (encrypted at rest), never in tables. API: CRUD `mcp-servers`, `agents`, `POST mcp-servers/{id}/discover` (lists tools), `/mcp` endpoint for the outbound server. Config: `ff.agents`, `ff.agents.mcp_server`, `MaxToolSteps`, `ToolCallTimeoutSec` (30), `MCPAllowedHosts`. Permissions: `agents.manage` (system), `agents.use` (team/channel). UI: admin console pages; tool-call cards in the thread.

**Open-source building blocks** (needs approval): `modelcontextprotocol/go-sdk` (MIT; verify license and maturity) or a hand-written JSON-RPC client; `golang.org/x/oauth2` (BSD-3).

**Security and threat model**
- S: a rogue MCP server pretending to be another → TLS required, pinned hostname, tool names namespaced by server.
- T: tool poisoning (a malicious tool description) → descriptions shown to the admin at discovery and frozen; a description change disables the tool until re-approved.
- R: every call audited with arguments hash and redacted arguments.
- I: data exfiltration through tool arguments (the confused-deputy and "lethal trifecta" problem) → P2-19 policies; by default no tool may combine private data in with an external write.
- D: loops → step cap, timeouts, P2-21 quotas.
- E: SSRF from MCP URLs → egress allow-list; stdio only from allow-listed images run by `mcp-runner` in a sandbox (no network unless granted).

**Tests.** Unit: tool loop, step cap, argument redaction. Integration: a fake MCP server (test fixture) for discovery, call, error, timeout and changed description. E2E: mention agent → tool card → answer. Security: prompt-injection corpus (a channel post saying "call delete tool"), SSRF to 169.254.169.254, token never in logs.

**Steps.** migrations; MCP client + discovery; agent CRUD + bot provisioning; tool loop via P0-05; thread UI; mcp-runner service; outbound MCP server (read-only); e2e + security suite.

**Dependencies.** P0-05, P1-06, P1-08, P2-19, P2-21. **Size** L. **Risk** H.
**Needs human sign-off.** Schema; dependencies; auth (OAuth client for MCP, PATs for the outbound server).
**Out of scope.** Write tools on the outbound MCP server; a marketplace of MCP servers; autonomous scheduled agents.

### P2-19 Tool policy controls for AI agents

**Goal and acceptance criteria**
1. A policy is an ordered list of rules: `{subject (agent, team, channel, user group), tool (server/tool glob), effect allow|deny|require_approval, constraints (argument JSON-schema subset, max calls/hour), data_class (read_internal, write_internal, external_egress)}`. The first match wins; the default is **deny**.
2. `require_approval` pauses the call and posts an interactive approval to the user (or to a named approver group). It expires after 10 minutes.
3. A built-in rule blocks one conversation from both reading `read_internal` data and calling an `external_egress` tool unless an explicit rule allows it.
4. Dry-run: an admin can test a (subject, tool, args) tuple and see the matching rule.
5. Every decision (allow, deny, approval granted or expired) is audited with the matching rule id.

**Approach.** Library in `plugins/agents/server/policy` called before every tool call from P2-18 and P1-08. P0-05 calls the same evaluator for gateway-side tools. No core change.

**Design.** Tables: `ai_policy(id, version, rules jsonb, published_at, published_by)` (append-only versions, one active), `ai_approval(id, tool_call_id, approver_id, status, expires_at)`. API: `GET/POST policies` (draft, publish), `POST policies/evaluate` (dry-run), approve/deny via interactive message action. Config: `ff.agents.policy` (when off, **all tools are denied**, not allowed). Permissions: `agents.policy.manage`, `agents.policy.approve`. UI: rule table editor with dry-run panel.

**Open-source building blocks** (needs approval): none required. If rules outgrow this format, consider Cedar (`cedar-go`, Apache-2.0) or OPA (Apache-2.0); not proposed now.

**Security and threat model.** S: forged approval → interactive action carries a signed, single-use token bound to the approval id and the approver. T: policy edits → versioned and audited, publish requires a second admin if `TwoPersonPublish` is set. E: missing rule → deny by default; flag off → deny all. I: approval message shows redacted arguments only. D: approval spam → per-user rate limit.

**Tests.** Unit: rule ordering, glob, argument constraints, data-class combination block. Integration: approval round trip and expiry. Security: an approval token replayed, an approval by a non-approver, flag off denies.

**Steps.** evaluator + unit tests; tables; publish/version API + audit; approval flow; admin UI; dry-run.

**Dependencies.** P0-04, P2-21. Used by P2-18, P1-08. **Size** M. **Risk** H.
**Needs human sign-off.** Schema; the default-deny decision.
**Out of scope.** Content-based DLP on tool results; per-argument data labelling.

### P2-20 AI search, summaries and channel briefings

**Goal and acceptance criteria**
1. Semantic search: a natural-language query returns posts ranked by meaning, **only from channels the user can read now** (checked at query time, not index time).
2. "Summarise thread", "Summarise unread in channel" and a daily "briefing" DM (opt-in per user: chosen channels, time zone, time of day).
3. Answers cite post permalinks; uncited sentences are dropped by a citation check.
4. Indexing respects P2-28 deletions and P2-29 holds; a deleted post leaves the index within 15 minutes.
5. Embedding and summary calls go through P0-05; per-user usage goes to P2-21.

**Approach.** Plugin `plugins/ai-search` (UI, commands, briefings) plus service `services/search-index` (embedding worker, pgvector store in **its own** database). Ingest from `MessageHasBeenPosted/Updated/Deleted` hooks plus a backfill over `GetPostsSince`. Not the core search-engine seam (gated, `searchengine_watcher.go:274`) and not core recaps (`channels/app/recap.go`, driven by the `mattermost-ai` bridge; decision 8).

**Design.** Index DB: `chunk(post_id, channel_id, team_id, create_at, embedding vector(N), tsv tsvector, deleted bool)`, HNSW index. Plugin tables: `ai_briefing_pref(user_id, channels, tz, hour)`. API: `POST search/semantic`, `POST summarise/thread/{rootId}`, `POST summarise/channel/{id}`, `PUT briefing`. Config: `ff.ai_search`, `ff.ai_briefings`, `EmbeddingModel`, `IndexChannelsMode` (all public / opt-in per channel; default opt-in), `MaxSummaryPosts` (500). Permissions: `ai.search.use`; the channel read check runs on every hit. UI: search modal tab, thread menu item, briefing settings.

**Open-source building blocks** (needs approval): pgvector (PostgreSQL License), `pgvector-go` (MIT), local embedding model served by P0-05 (e.g. `bge-small`/`e5` family, MIT/Apache-2.0; check each model card).

**Security and threat model.** I: index leakage → the index service has no user API; the plugin filters hits through `HasPermissionToChannel` before returning or sending to the model. Archived channels or channels the user left disappear on the next query. T: poisoned posts that try to steer summaries → quoted-data prompt, citations required. I: embeddings are sensitive data → encrypted volume, same retention as posts. D: backfill throttled (posts/sec cap). R: summaries and searches audited (query hash, not text, by default).

**Tests.** Unit: chunking, citation check. Integration: a private-channel post is never returned to a non-member, also after the user is removed from the channel; deletion propagates. E2E: semantic search, thread summary, briefing DM at the configured hour (fake clock). Security: prompt injection, membership change race.

**Steps.** index service skeleton + migrations; ingest hooks + backfill; semantic search API with permission filter; summaries; briefings job; UI; e2e.

**Dependencies.** P0-05, P2-21, P2-28 (deletion events), P2-29. **Size** L. **Risk** M/H (permission leakage).
**Needs human sign-off.** Schema (separate DB); dependencies (pgvector, embedding model).
**Out of scope.** Searching file contents; cross-team federated search.

### P2-21 LLM management with per-user token tracking

**Goal and acceptance criteria**
1. A model catalog in P0-05: provider, model id, context size, price per 1M input/output tokens (for showback), enabled, allowed teams.
2. Every gateway call writes a usage row: user, feature (agents, retro, search...), model, input/output/cached tokens, cost estimate, latency, status. A call without a user is refused, except system jobs, which use a named service user.
3. Quotas per user, group and team (tokens per day and per month). The gateway reserves `input + max_tokens` before forwarding and settles afterwards, so parallel calls cannot overshoot. Over quota: 429 with reset time.
4. Admin dashboard: usage by user, team, feature and model; CSV export (audited). Users see their own usage.
5. Changes to the catalog and to quotas are audited.

**Approach.** Extends P0-05 (service) plus an admin UI in a plugin `plugins/llm-admin`. No core change.

**Design.** Gateway tables: `llm_model`, `llm_quota(scope_kind, scope_id, period, limit_tokens)`, `llm_usage(id, at, user_id, feature, model, tokens_in, tokens_out, tokens_cached, cost_micros, status)`, partitioned by month; `llm_reservation`. Retention of usage rows: 13 months (config). API (gateway, mTLS from plugins): `GET usage`, `GET usage/export.csv`, CRUD `models`, `quotas`. Config: `ff.llm_admin`, `DefaultUserDailyTokens`. Permissions: `llm.manage` (system), `llm.view_usage` (system or team admin for their team). UI: catalog, quotas, usage charts, "My AI usage" in profile.

**Open-source building blocks** (needs approval): none needed. LiteLLM (MIT core, but its `enterprise/` directory has a separate license) is **not** proposed; if considered, use only the MIT part, after a license review.

**Security and threat model.** S: plugins impersonating users at the gateway → mTLS between plugin and gateway, plus a short-lived signed user assertion minted by the plugin from the session. T: usage rows append-only (no UPDATE grant). I: usage shows feature and token counts, never prompts. D: reservation prevents overspend. E: team admins see only their teams.

**Tests.** Unit: reservation math, period rollover by time zone. Integration: 20 parallel calls at a quota edge never overshoot. E2E: admin sets quota → user receives 429 message. Security: forged user assertion rejected; prompts absent from rows.

**Steps.** tables; usage writes; reservation + quotas; usage API + CSV; admin UI; user view.

**Dependencies.** P0-05, P0-04. **Size** M. **Risk** M.
**Needs human sign-off.** Schema; auth (plugin-to-gateway assertion).
**Out of scope.** Chargeback/billing integrations; provider invoice reconciliation.

### P2-22 Out-of-band backup channel for when primary comms go down

**Goal and acceptance criteria**
1. A separate service `services/oob-relay` runs in a **different failure domain** (other host/provider, its own DNS name, its own TLS and database). It keeps running when the main product, its DB and its IdP are down.
2. Users enrol out-of-band contacts (email, phone for SMS, push via ntfy) in the main product; the list syncs to the relay daily and on change (signed, encrypted).
3. The relay watches the primary's health (`/api/v4/system/ping` plus a synthetic post-and-read probe). After N failed checks it alerts designated responders.
4. A responder authenticates to the relay **without** the primary IdP (relay-local passkey/WebAuthn plus a backup TOTP set up beforehand) and sends a broadcast to pre-defined groups. Recipients can reply by SMS or web; replies are threaded on a minimal status page.
5. When the primary recovers, the relay's message log is posted into a chosen channel (audited).
6. Quarterly drill mode sends only to responders.

**Approach.** Separate service (it must not share fate with the core) plus a small plugin `plugins/oob-sync` for enrolment UI and the contact sync. No core change.

**Design.** Relay DB (SQLite or its own Postgres): `contact(user_id, kind, value_enc, verified_at)`, `responder(user_id, webauthn creds)`, `broadcast(id, group, body, sent_by, at)`, `reply(broadcast_id, from, body, at)`. Contacts encrypted with a relay-held key; the plugin pushes with an Ed25519-signed bundle. Relay API: `POST /sync` (signed), `POST /broadcasts`, `GET /status/{token}`, inbound SMS webhook. Plugin config: `ff.oob`, `RelayURL`, `RelayPublicKey`. Permissions: `oob.responder` (assigned by admin, mirrored to relay). UI: profile "emergency contacts" page; relay's own minimal web UI.

**Open-source building blocks** (needs approval): ntfy (Apache-2.0/GPL-2.0 dual) for push; `go-webauthn/webauthn` (BSD-3); an SMS gateway (provider choice is decision 10; self-hosted option: an Android SMS gateway or a GSM modem with `gammu`, GPL-2.0, as a separate process only).

**Security and threat model.** S: fake broadcasts → only enrolled responders with WebAuthn; every broadcast signed and shown with the sender name. T: tampered sync → signature check, monotonic version. I: contact data is PII → encrypted at rest, minimal fields, deleted when the user is deactivated (sync tombstones). D: relay hammered while the primary is down → rate limits, static status page cached. E: relay compromise exposes contacts only, never product data or credentials. R: broadcasts and replies are logged and imported into P0-03 on recovery.

**Tests.** Unit: signature, health state machine. Integration: kill the primary in compose → alert → broadcast → SMS sandbox receives. E2E: enrol contact → drill. Security: unsigned sync rejected; responder login without IdP; replayed SMS webhook.

**Steps.** relay skeleton + DB; signed sync; plugin enrolment UI; health monitor; WebAuthn responder login; broadcast + channels (email, ntfy, SMS); reply + status page; recovery import; drill mode.

**Dependencies.** P0-02, P0-03, P1-01. **Size** L. **Risk** M.
**Needs human sign-off.** New service and schema; dependencies; auth (WebAuthn/TOTP for responders); SMS provider (decision 10).
**Out of scope.** Voice calls; satellite/radio links; a full chat replacement.

### P2-23 Live call transcription and AI call summaries

**Goal and acceptance criteria**
1. The host starts transcription in a P1-11 call. Every participant sees a persistent indicator, and joining participants must acknowledge it (decision 11).
2. Live captions appear within 3 s (p95) for English plus the languages chosen in P1-15. The final transcript (speaker-attributed by call track, not by voice recognition) is posted to the call thread when the call ends.
3. "Summarise call" produces a summary and action items through P0-05, only for users who were in the call or can read the channel.
4. Audio is never stored unless `KeepAudio` is on (default off). Transcripts follow P2-28 retention and P2-29 holds.
5. Start, stop and summary are audited.

**Approach.** Service `services/transcriber` that subscribes to per-participant audio tracks from the P1-11 media server (SFU) as a hidden participant, plus extensions to the P1-11 plugin for UI. Using per-track audio avoids speaker diarization models. No core change. Whisper is adopted, not built.

**Design.** Plugin tables: `tx_session(call_id, channel_id, started_by, status, lang)`, `tx_segment(session_id, user_id, start_ms, end_ms, text)`. Transcriber talks to the SFU over its server SDK, to the plugin over mTLS. Config: `ff.call_transcription`, `ff.call_summary`, `Languages`, `Model` (`small`, `medium`), `KeepAudio`. Permissions: `calls.transcribe.start` (channel), `calls.summary.view`. UI: caption overlay, transcript post with download (VTT/TXT), summary button.

**Open-source building blocks** (needs approval): `whisper.cpp` (MIT) or `faster-whisper` (MIT) with Whisper weights (MIT); `whisper_streaming`/WhisperLive (MIT) for low-latency streaming (verify maintenance); if P1-11 uses LiveKit, its server SDK (Apache-2.0). Diarization (`pyannote`, gated model weights) is **not** needed with per-track audio.

**Security and threat model.** I: covert recording → indicator, joiner consent, no API to transcribe without the indicator. I: audio in transit → SRTP from the SFU, transcriber in a private network, no external ASR. T: transcript edits → only the host can redact segments, audited. D: GPU/CPU exhaustion → concurrent session cap, queue. E: transcriber holds only an SFU token scoped to subscribe-only for one call.

**Tests.** Unit: segment merging, VTT output. Integration: recorded fixture audio through the pipeline, WER threshold on a public test set (e.g. LibriSpeech, CC-BY-4.0). E2E: start → indicator for all → transcript post. Security: a subscribe-only token cannot publish; non-participants cannot fetch the transcript.

**Steps.** transcriber service + model packaging; SFU subscription; captions over websocket; final transcript post; summary via P0-05; consent UI; e2e.

**Dependencies.** P1-11, P1-12 (track model), P0-05, P2-21, P2-28. **Size** L. **Risk** H (privacy, GPU cost).
**Needs human sign-off.** Schema; dependencies; legal (consent, decision 11).
**Out of scope.** Translation of live captions; voice-based speaker identification; video recording.

### P2-24 Federation with MS Teams

**Goal and acceptance criteria (M1, then M2)**
1. M1: an admin links one of our channels to one Teams channel. Messages (text, mentions as plain names, edits, deletes, file links) flow **both ways** within 10 s p95.
2. Remote users appear as "puppet" users (`<name> (Teams)`, marked remote, can't log in, no license seat logic). Local users appear in Teams as the bridge bot with "sender: name" (M1). M2 adds per-user delegated posting after each user consents through OAuth.
3. No loops: a message carries a bridge origin marker, and the bridge ignores its own echoes.
4. Unlinking stops traffic within 1 minute; puppets are deactivated, not deleted.
5. Link, unlink and consent are audited; message content is not logged.

**Approach.** Plugin `plugins/bridge-teams` using `MessageHasBeenPosted/Updated/Deleted` and the Microsoft Graph API (channel messages, change notifications via a webhook to `ServeHTTP`). **Not** the shared-channels/remote-cluster API: `RegisterPluginForSharedChannels` exists (`public/plugin/api.go:1399`), but the service behind it starts only with `license.HasSharedChannels()` (`channels/app/server.go:885,914`). The MS Teams plugin (source-available) is not read. **Needs human sign-off (licensing)** for the gate-avoidance design.

**Design.** Tables: `bt_link(channel_id, team_id_ms, channel_id_ms, subscription_id, expires_at)`, `bt_msg_map(local_post_id, remote_msg_id, link_id)`, `bt_puppet(remote_user_id, local_user_id)`, `bt_user_token(user_id, enc_refresh_token)` (M2). Graph subscriptions are renewed by a cluster job before expiry (channel-message subscriptions last at most ~1 h; check current limits). Config: `ff.bridge_teams`, `TenantId`, `ClientId`, `ClientSecretRef`, `WebhookClientState`. Permissions: `bridge.link` (channel admin and `bridge.manage` system). UI: channel menu "Link to Teams", admin page.

**Open-source building blocks** (needs approval): `microsoftgraph/msgraph-sdk-go` (MIT) or plain REST + `golang.org/x/oauth2` (BSD-3); `AzureAD/microsoft-authentication-library-for-go` (MIT). Fallback evaluation: `matterbridge` (Apache-2.0) has a Teams bridge but is likely unmaintained (decision 6).

**Security and threat model.** S: forged Graph notifications → validate `clientState`, validation-token handshake, fetch the message from Graph instead of trusting the payload (or use encrypted rich notifications with our certificate). T: puppet impersonation → puppets marked remote and unable to log in; display name shows the origin. I: data leaving to a tenant → only explicitly linked channels; private channels only by a system admin. D: Graph throttling → backoff, queue per link. E: app permissions limited to resource-specific consent (`ChannelMessage.Read.Group`, `ChannelMessage.Send`) instead of tenant-wide `ChannelMessage.Read.All`. Note: some Graph message APIs are **protected APIs** that need Microsoft's approval and may be metered (cost).

**Tests.** Unit: mapping, loop prevention, markdown ↔ Teams HTML conversion (sanitised). Integration: Graph mock server. E2E: manual smoke test against a dev tenant (documented script). Security: forged notification, oversized HTML, script tags in Teams HTML.

**Steps.** migrations; Graph client + auth; link API/UI; outbound path; inbound webhook + subscription renewal; puppets; edits and deletes; files as links; M2 delegated posting.

**Dependencies.** P0-02, P0-03, P0-04. **Size** XL (M1 L). **Risk** H (Microsoft approvals and API limits).
**Needs human sign-off.** Licensing (shared-channels gate avoided); schema; dependencies; auth (OAuth tokens, M2); data-processing approval for the Graph tenant.
**Out of scope.** Teams chats (1:1/group), meetings and calls, presence sync, reactions (M3).

### P2-25 Federation with Matrix and XMPP

**Goal and acceptance criteria**
1. M1 (Matrix): our server runs as a Matrix **application service**. Linked channels map to Matrix rooms; text, edits, redactions, replies and files (via the media repository) flow both ways; Matrix users appear as puppets and our users as `@_ourproduct_<name>:<domain>` ghosts.
2. Matrix-side end-to-end encrypted rooms are refused in M1 (clear message to the room); M2 may add encryption support.
3. M2 (XMPP): MUC rooms linked through an XMPP component (XEP-0114) or an adopted gateway (decision 6).
4. Loop prevention, unlink behaviour and auditing as in P2-24.
5. Federation is **off** per channel by default; only `bridge.manage` can link, and private channels need a system admin.

**Approach.** Service `services/bridge-matrix` (appservice, talks to a homeserver such as Synapse/Conduit that the customer runs) plus a thin plugin `plugins/bridge-link` for linking UI and post hooks shared with P2-24. Prefer **adopting** `mautrix-go`'s bridge framework (MPL-2.0, file-level copyleft, compatible with AGPL if kept in its own files) over writing Matrix plumbing. For XMPP, first evaluate `matteridge` (Slidge-based, AGPL-3.0, maintenance unverified) as a separate service; build on `mellium.im/xmpp` (BSD-2) only if it fails. Not the shared-channels API (gated, as in P2-24); **needs human sign-off (licensing)**.

**Design.** Bridge DB (own Postgres schema): `portal(channel_id, room_id)`, `puppet(mxid, local_user_id)`, `message(local_post_id, event_id)`. Appservice registration YAML with exclusive namespaces. Plugin↔bridge: mTLS + a signed event stream (outbox table `bl_outbox` drained by the bridge). Config: `ff.bridge_matrix`, `ff.bridge_xmpp`, `HomeserverURL`, `ASToken/HSToken` refs. UI as in P2-24.

**Open-source building blocks** (needs approval): `mautrix-go` (MPL-2.0); Synapse (AGPL-3.0, customer-run) or Conduit/conduwuit (Apache-2.0) for test; `matteridge`/Slidge (AGPL-3.0) evaluation; `mellium.im/xmpp` (BSD-2).

**Security and threat model.** S: forged appservice traffic → `hs_token` checked with constant-time compare, homeserver IP allow-list. T: remote edits rewriting history → edits only from the original sender's puppet. I: federation leaks to every server in the Matrix room → admin warning showing the room's server list; option `RestrictToServers`. D: remote floods → per-room rate limit, media size cap. E: ghosts can't log in; the appservice token is stored only in the bridge.

**Tests.** Unit: format conversion, namespaces. Integration: docker-compose with Conduit + bridge + our server. E2E: message round trip, edit, redaction. Security: wrong `hs_token`, oversized media, HTML injection from Matrix `formatted_body`.

**Steps.** plugin outbox + link UI (shared with P2-24); bridge service skeleton on mautrix-go; Matrix → us; us → Matrix; media; XMPP evaluation report; XMPP M2.

**Dependencies.** P2-24 (shared link plugin), P0-02, P0-03. **Size** XL (M1 Matrix L). **Risk** H.
**Needs human sign-off.** Licensing; new service + schema; dependencies (MPL/AGPL components).
**Out of scope.** Matrix E2EE (M1); XMPP OMEMO; presence and typing sync.

### P2-26 Granular role-based access control (RBAC)

**Goal and acceptance criteria**
1. Document and expose in our admin UI **only** what TE allows: patch permissions of the non-guest system-scheme roles (`system_user`, `team_user`, `team_admin`, `channel_user`, `channel_admin`) through `patchRole` (`channels/api4/role.go:130`); assign `team_admin`/`channel_admin` per member (`UpdateTeamMemberRoles`, `UpdateChannelMemberRoles`).
2. Our own roles for **our** features (P0-04 engine): custom roles with any of our permissions, scoped system/team/channel, assigned to users or P1-14 groups.
3. "Role templates" (e.g. Auditor, Helpdesk, Moderator) bundle our permissions plus the allowed TE role assignments; applying one is a single audited action.
4. M2 (optional, core change C-3): deny-only rules on **core** permissions per team/channel (e.g. "nobody in team X may create public channels"), enforced in core.
5. No code path creates team or channel schemes or assigns `NewSystemRoleIDs` (tested).

**Approach.** M1: plugin `plugins/rbac-admin` on top of P0-04 and the allowed APIs. No core change. M2: core change C-3: a new interface `PermissionOverlay` with one method `Deny(rctx, userID, scope, permissionID) bool`, called at the end of `sessionHasPermissionToTeamWithError` and `sessionHasPermissionToChannelRBAC` in `channels/app/authorization.go:64,195`, set only by our config `OurRBACSettings.EnableOverlay`. It can only **remove** permissions. It is not `einterfaces.AccessControlServiceInterface` and never touches the `CustomPermissionsSchemes` gate. **Needs human sign-off (licensing)**: a deny overlay delivers part of what custom schemes sell, through a separate seam. Note: upstream treats `authorization.go` as access-control code with extra rules; this change will conflict with upstream merges.

**Design.** Plugin tables: `gov_role(id, name, scope_kind, permissions text[])`, `gov_role_assignment(role_id, subject_kind, subject_id, scope_id)`, `gov_template`, `gov_deny_rule(scope_kind, scope_id, permission_id, subject_kind, subject_id)` (M2). The overlay reads a cached copy (invalidated by a plugin websocket/KV version bump; single node, see P2-32). API: CRUD roles, assignments, templates, deny rules; `GET effective-permissions?user=&scope=`. Config: `ff.rbac_admin`, `ff.rbac_overlay`. Permissions: `gov.rbac.manage` (system). UI: permissions matrix, "effective permissions" explainer.

**Open-source building blocks.** None.

**Security and threat model.** E: privilege escalation via templates → templates can only assign roles whose permissions the assigner already holds; the system-admin role is never assignable through templates. T: the overlay cache could be stale → fail closed for deny rules (cache miss = reload before deciding); version counter. R: every role and rule change audited with a diff. D: the overlay runs on hot paths → O(1) map lookups, benchmark < 2 µs per check. I: effective-permissions view limited to admins.

**Tests.** Unit: template validation, escalation guard. Integration (api4 tests, `SetupConfig`): `patchRole` on allowed roles succeeds without a license; our code never calls scheme creation (grep test plus runtime). M2: deny rule blocks `create_public_channel` in team X but not Y; overlay off = no change; benchmark. Security: assigner without a permission can't grant it.

**Steps.** M1: matrix UI over `patchRole`; P0-04 custom roles + assignments; templates; effective-permissions. M2: core interface + no-op default + tests; plugin-side rule store + RPC registration; `docs/core-changes.md` entry.

**Dependencies.** P0-04, P1-14. **Size** L. **Risk** H.
**Needs human sign-off.** Licensing; core change (M2); schema; auth/authorization.
**Out of scope.** Attribute-based access control (upstream ABAC is gated; not attempted); new system-level admin roles.

### P2-27 AD/LDAP group, team and channel sync

**Goal and acceptance criteria**
1. An admin maps LDAP groups (by DN or `objectGUID`/`entryUUID`) to teams and channels, with an optional role (member, `team_admin`, `channel_admin`).
2. A sync job (default hourly, plus "sync now") adds and removes memberships so they match the mappings. A dry-run shows the planned changes first.
3. Optional "group-constrained" mode per team/channel: adding a user outside the mapped groups is rejected (`TeamMemberWillBeAdded`/`ChannelMemberWillBeAdded`, server ≥ 11.7).
4. Safety limits: a sync that would remove more than `MaxRemovalPercent` (default 10%) of a team stops and alerts admins.
5. Each run and each mapping change is audited, with counts and a downloadable change list.

**Approach.** Plugin `plugins/ldap-groups`, reading the directory with the P1-05 connection settings and writing memberships with `CreateTeamMember`, `DeleteTeamMember`, `AddChannelMember`, `DeleteChannelMember`, `UpdateTeamMemberRoles`, `UpdateChannelMemberRoles`. We **do not** use core LDAP groups or the plugin group APIs: they are gated by `Features.LDAPGroups` (`channels/app/plugin_api.go:54`, `channels/api4/group.go:361...`). Groups are stored in our tables and, if P1-14 is ready, mirrored into P1-14 custom groups for @mentions. No core change.

**Design.** Tables: `lg_group(id, remote_id, dn, name, last_seen)`, `lg_member(group_id, user_id)`, `lg_mapping(group_id, target_kind, target_id, role, constrained)`, `lg_run(id, at, mode, added, removed, aborted_reason)`. User matching by the P1-05 `AuthData` attribute. API: `GET groups?search`, CRUD `mappings`, `POST sync?dry_run=`, `GET runs/{id}/changes.csv`. Config: `ff.ldap_groups`, `GroupFilter`, `GroupMemberAttribute`, `NestedGroups` (bool, depth 5), `MaxRemovalPercent`, `SyncIntervalMinutes`. Permissions: `gov.ldap_groups.manage`. UI: group browser, mapping editor, run history.

**Open-source building blocks** (needs approval): `go-ldap/ldap/v3` (MIT), probably already brought in by P1-05.

**Security and threat model.** S: a rogue LDAP server → LDAPS/StartTLS with CA pinning (from P1-05). T: an attacker who can edit directory groups gains access → that is by design; the docs say so, and mappings to admin roles need a second admin's confirmation. I: bind credentials in P0-02 secrets. D: huge groups → paged search (RFC 2696), batch writes. E: removal safety limit; never removes system admins.

**Tests.** Unit: diff planner, nested-group resolution, safety limit. Integration: OpenLDAP container (upstream `make start-docker` already has LDAP) for add, remove, constrained rejection. E2E: map group → sync → user sees team. Security: LDAP injection in filters (escape), TLS required.

**Steps.** tables; directory reader; diff planner + dry-run; apply + safety limit; constrained hooks; UI; P1-14 mirroring.

**Dependencies.** P1-05, P1-14, P0-04. **Size** M/L. **Risk** M.
**Needs human sign-off.** Schema; dependency; licensing (core LDAP groups avoided).
**Out of scope.** SCIM; writing back to LDAP.

### P2-28 Data retention policies

**Goal and acceptance criteria**
1. A global policy (keep messages N days, keep files N days, or forever) and overrides per team or channel (a shorter or longer period).
2. A nightly job (time configurable) permanently deletes posts, their edit history, reactions, file infos and file blobs older than the policy, **skipping** anything under a P2-29 hold.
3. Dry-run report: how many posts and files each policy would delete now.
4. Deletion is batched (default 1,000/batch, configurable pause) and resumable after a restart.
5. Every policy change and every job run (counts per channel) is audited. Deleted content is not logged.
6. The P2-20 index and P2-30 exports receive deletion events.

**Approach.** Plugin `plugins/retention` plus core change **C-1**. The natural seam is gated: `App.GetGlobalRetentionPolicy` etc. return `newLicenseError` when no `DataRetentionInterface` is registered (`channels/app/data_retention.go:12-58`, registration at `channels/app/enterprise.go:23-33`), and the `RunDataRetention` plugin hook (`public/plugin/hooks.go:359`) is only called by the gated job. We register nothing there and do not use the core `RetentionPolicies` tables (`channels/store/sqlstore/retention_policy_store.go`), so we don't collide with upstream semantics. **Needs human sign-off (licensing).**
C-1: add `PermanentDeletePost(postID, actorID string) *model.AppError` to `public/plugin/api.go`, with `channels/app/plugin_api.go` calling `App.PermanentDeletePost` (`channels/app/post.go:3660`, which deletes files by post too), allowed only when our config `OurRetentionSettings.AllowPluginPermanentDelete` is true. RPC glue is generated (`make pluginapi`). Selection of candidate posts uses read-only SQL on `GetReplicaDB` (which falls back to master in TE).

**Design.** Tables: `ret_policy(id, scope_kind, scope_id, post_days, file_days)`, `ret_run(id, started_at, finished_at, cursor jsonb, deleted_posts, deleted_files, status)`. Effective policy = most specific scope. API: CRUD `policies`, `POST runs?dry_run=`, `GET runs`. Config: `ff.retention`, `RunAtUTC`, `BatchSize`, `BatchPauseMs`. Permissions: `gov.retention.manage`. UI: policy list, dry-run report.

**Open-source building blocks.** None.

**Security and threat model.** T/E: deleting held data → hold check per batch, inside the same run, against P2-29's current hold set; fail closed when P2-29 is unreachable. D: DB load → batches, pauses, replica reads, run window. R: run counts audited and signed in P2-31. I: misconfiguration that deletes everything → minimum period 1 day; a policy shorter than 30 days needs confirmation by a second admin; dry-run mandatory before first enable.

**Tests.** Unit: effective-policy resolution. Integration: posts + files + edits + reactions removed; held posts kept; resume after kill. Core C-1: plugin API test in `channels/app/plugin_api_tests`, config off → error. E2E: create policy → dry-run → run → message gone in UI. Security: plugin API call with flag off refused.

**Steps.** C-1 core change + tests + `docs/core-changes.md`; tables; policy API + audit; selector + dry-run; deletion job; hold integration; UI.

**Dependencies.** P2-29 (hold check), P2-31, P0-02. **Size** M. **Risk** H (irreversible data loss).
**Needs human sign-off.** Core change C-1; schema; licensing.
**Out of scope.** Retention for audit logs (P2-31 has its own); per-user policies.

### P2-29 Legal hold

**Goal and acceptance criteria**
1. An authorised user (`gov.legal_hold.manage`) creates a hold with a name, matter id, custodians (users) and optional channels and a date range.
2. From creation on, every post, edit, delete and file by custodians (or in held channels) is copied to the hold store **before** it can be lost, plus a one-time backfill of existing content in range.
3. Held content survives user deletion of posts, P2-28 retention, user deactivation and channel archive. P2-28 asks "is held?" and skips.
4. Releasing a hold needs two different authorised users; released content is deleted from the hold store after a configurable cooling-off period.
5. The hold store is WORM (object lock, decision 9); each object carries its SHA-256 in a manifest signed via P2-31.
6. Hold lifecycle events are audited; custodians are not notified unless configured.

**Approach.** Plugin `plugins/legal-hold`: hooks `MessageHasBeenPosted`, `MessageHasBeenUpdated`, `MessageHasBeenDeleted` (fires on soft delete, `channels/app/post.go:3769`), `FileWillBeUploaded` (to copy the bytes), plus a backfill job. No core change in M1. Gap: `App.PermanentDeletePost` does not fire a plugin hook, so content posted **before** a hold and permanently deleted before the backfill reaches it is lost. Optional core change **C-2** (`PostWillBePermanentlyDeleted(c, post) (reject string)`, deny-only, called at the start of `App.PermanentDeletePost`) closes this (decision 3).

**Design.** Tables: `lh_hold(id, name, matter, created_by, released_by_1, released_by_2, status)`, `lh_custodian(hold_id, user_id)`, `lh_scope(hold_id, channel_id, from, to)`, `lh_item(hold_id, kind, object_key, sha256, source_id, captured_at)`. Store layout: `holds/<hold>/<yyyy>/<post_id>.<version>.json`, `files/<sha256>`. API: CRUD holds (no hard delete), `POST holds/{id}/release` (2-step), `GET holds/{id}/items`, `GET is-held?post_id=` (internal, for P2-28). Config: `ff.legal_hold`, `HoldStoreBucket`, `ObjectLockMode`=`COMPLIANCE`, `ReleaseCoolingDays` (30). UI: hold list, custodian picker, item counts.

**Open-source building blocks** (needs approval): `minio-go` (Apache-2.0) as an S3 client for any S3-compatible WORM store.

**Security and threat model.** T: an admin destroying evidence → object lock in compliance mode (even root can't delete before expiry), two-person release, manifests in P2-31. I: hold contents are highly sensitive → separate bucket and credentials, encryption, access only through P2-30 exports. R: all actions audited and anchored. D: backfill load → throttled. E: the plugin's S3 credentials can only `PutObject` and `GetObject`, not change retention settings.

**Tests.** Unit: scope matching. Integration (S3 store with object lock in compose): capture on post, edit and delete; delete attempt on a locked object fails; P2-28 skips held posts. E2E: create hold → user deletes message → item still in store. Security: single-admin release refused; is-held endpoint not reachable from outside.

**Steps.** tables; S3 writer + manifest; capture hooks; backfill job; is-held API + P2-28 integration; two-person release; UI; optional C-2.

**Dependencies.** P2-31 (signing), P0-03, P0-04. **Size** M. **Risk** H.
**Needs human sign-off.** Schema; dependency; legal (hold procedures); optional core change C-2; WORM store choice.
**Out of scope.** Holds on DMs of non-custodians beyond the custodian's own side; mail or other systems.

### P2-30 Compliance export and eDiscovery

**Goal and acceptance criteria**
1. Scheduled compliance export (daily or hourly) of all messages, edits, deletes, files and channel membership changes since the last export, in **JSONL** (our documented schema), **EML** (RFC 5322, one message per post, for archiving tools) and **CSV**.
2. Every export has a manifest (file list with SHA-256, record counts, time range) signed through P2-31, and goes to a configured target (local path, S3, SFTP).
3. eDiscovery search: by custodian, channel, date range, keyword, and hold; results reviewable in a read-only viewer; export of the result set with chain-of-custody metadata.
4. Only `gov.ediscovery.*` users can search, and every search (query text included) is audited.
5. An export resumes after failure from the last committed cursor; no gaps, no duplicates (tested).

**Approach.** Service `services/compliance-export` (reads a **read-only DB role** on the Mattermost DB, writes targets) plus a plugin `plugins/ediscovery` for UI. The natural seams are gated: `App.Compliance*` (`channels/app/compliance.go:18,31,59`) and `MessageExportInterface` and its job (`einterfaces/message_export.go`, `channels/app/enterprise.go:35-38,65-67`). We register nothing there and do not use the core `Compliances` tables. Reading core tables couples us to the upstream schema: queries live in one package with schema tests on every upstream merge. **Needs human sign-off (licensing).** Vendor formats (Actiance XML, Global Relay) are out of scope: they are third-party formats, and EML covers most archive tools.

**Design.** Service DB: `cx_job(id, kind, cursor_update_at, cursor_post_id, status)`, `cx_artifact(job_id, path, sha256, bytes)`. Search uses P2-20's keyword index if present; otherwise Postgres FTS on the read replica role with a statement timeout. Plugin tables: `ed_case(id, name, created_by)`, `ed_search(case_id, query jsonb, by, at, result_count)`. API (plugin): CRUD cases, `POST cases/{id}/search`, `POST cases/{id}/export`. Config: `ff.compliance_export`, `ff.ediscovery`, `Formats`, `Target`, `Schedule`, `IncludeFiles`. Permissions: `gov.compliance_export.manage`, `gov.ediscovery.search`, `gov.ediscovery.export`.

**Open-source building blocks** (needs approval): `emersion/go-message` (MIT) for EML; `pkg/sftp` (BSD-2); `minio-go` (Apache-2.0).

**Security and threat model.** E: the export service's DB role → `SELECT` on the needed tables only, no write. I: exports are complete copies of private data → encrypted at rest (age, BSD-3, or S3 SSE-KMS), access logged, targets on an allow-list. T: tampered exports → signed manifest. R: searches audited with text. D: heavy searches → statement timeouts, one export at a time.

**Tests.** Unit: EML encoding (headers, attachments, UTF-8), cursor logic. Integration: 10k-post fixture, kill mid-export, resume, no gaps or duplicates; edits and deletes appear. E2E: case → search → export → verify manifest. Security: non-eDiscovery user gets 403; SQL role can't write.

**Steps.** service skeleton + DB role doc; cursor + JSONL; EML + CSV; targets; manifest signing; plugin cases + search; export UI; schema-drift tests.

**Dependencies.** P2-31, P2-29, P2-20 (optional). **Size** L. **Risk** M.
**Needs human sign-off.** Licensing; new service + schema; dependencies; DB role (security).
**Out of scope.** Vendor-specific formats; OCR of files; review tagging workflows.

### P2-31 Audit logging (tamper-evident: hash chain, external anchoring, WORM storage)

**Goal and acceptance criteria**
1. Every P0-03 event and every core audit record is written to an append-only chain: `hash_i = SHA-256(hash_{i-1} || canonical_json(event_i))`, with one chain per source.
2. Every `AnchorIntervalMin` (default 15) a checkpoint `(chain, seq, hash, time)` is signed with an Ed25519 key and (a) timestamped by an RFC 3161 TSA and (b) written to WORM storage. Optional: published to a transparency log.
3. A `verify` CLI recomputes the chain from WORM storage and checks signatures and timestamps; any gap, reorder or edit is reported with the first bad sequence number.
4. The audit store is readable by `gov.audit.read` (search by actor, action, time) and exportable; nobody can edit or delete through any API.
5. Ingest of core audit: core writes its basic file target (`ExperimentalAuditSettings.FileEnabled`, available in TE, `channels/app/audit.go:122-148`); the service tails it. Advanced targets (`HasAdvancedLogging`, `channels/app/server.go:696`) are not used.

**Approach.** Service `services/audit-ledger` (ingest from P0-03 over mTLS and from the core audit file; chain; anchor; WORM) plus a plugin for the search UI. No core change.

**Design.** Ledger DB: `ledger(chain, seq bigint, at, event jsonb, prev_hash, hash)`, primary key `(chain, seq)`; DB role has `INSERT, SELECT` only, plus a trigger that rejects `UPDATE`/`DELETE`. `checkpoint(chain, seq, hash, sig, tsa_token, worm_key)`. Canonical JSON by RFC 8785 (JCS). Signing key in a file readable only by the service, or a PKCS#11 HSM (later). Config: `ff.audit_ledger`, `TSAURL`, `WORMBucket`, `AnchorIntervalMin`, `RetentionYears` (default 7; separate from P2-28). Permissions: `gov.audit.read`, `gov.audit.export`.

**Open-source building blocks** (needs approval): `digitorus/timestamp` (BSD-2) for RFC 3161; `cyberphone/json-canonicalization` (Apache-2.0) or our own JCS; Go `crypto/ed25519` (stdlib). Optional: Sigstore Rekor (Apache-2.0) or Trillian (Apache-2.0) as a transparency log.

**Security and threat model.** T: DB admin edits rows → the chain breaks and the anchored checkpoints expose it; WORM copy is authoritative. T: an attacker drops recent unanchored events → maximum loss window = anchor interval; ingest acknowledges only after commit. S: forged events → mTLS client identity recorded with each event. R: the whole ticket. I: audit data includes IPs and names → access-restricted, retention configurable. D: core file target filling the disk → rotation (existing settings) and backpressure.

**Tests.** Unit: chain, JCS vectors, verify detects edit, delete, reorder, gap. Integration: TSA mock and a real public TSA in a manual check; WORM write. E2E: admin action → visible in audit search → verify CLI passes. Security: UPDATE refused by the trigger; tamper test fails verification.

**Steps.** ledger DB + trigger; chain writer; P0-03 ingest; core file tail; checkpoint + signing; TSA + WORM; verify CLI; search UI.

**Dependencies.** P0-03. Used by P2-28, P2-29, P2-30. **Size** M. **Risk** M.
**Needs human sign-off.** New service + schema; crypto (Ed25519 key management, TSA choice); dependencies; WORM store (decision 9).
**Out of scope.** SIEM connectors (syslog/CEF) beyond file export; HSM integration (later).

### P2-32 High-availability cluster (target 50,000 concurrent users)

**Goal and acceptance criteria**
- M0 (measure): a reproducible load test gives the single-node ceiling (concurrent users at p95 API < 500 ms, websocket event p95 < 1 s) on the reference hardware, with our plugins on.
- M1 (HA, no core change): one active app node and one warm standby behind a load balancer. Failover in < 2 minutes with no data loss (RPO 0 for committed DB data). Postgres in HA (synchronous standby, automatic failover); file storage on replicated S3; plugins and services healthy after failover. Documented runbook and a failover test in CI or staging.
- M2 (scale up, no core change): tuning to raise the single-node ceiling (connection pooling with PgBouncer, larger node, our own search and AI services offloaded, CDN for static assets). Acceptance: ceiling measured again, report published.
- M3 (active-active, only if approved): N app nodes sharing load, reaching 50,000 concurrent users with the upstream reference topology (`docs/main/deployment-guide/scale/scale-to-50000-users.mdx`: 5 app nodes, 1 writer + 4 readers, a search cluster).

**Approach and licensing.** In TE: clustering requires `license.Features.Cluster` (`channels/app/platform/cluster.go:35`, `channels/app/admin.go:46`); `PublishPluginClusterEvent` does nothing without a cluster implementation (`platform/cluster.go:58`); Redis cache is refused without the license (`platform/service.go:423`); read replicas are ignored (`sqlstore/store.go:477`); the search engine is gated (`searchengine_watcher.go:274`). Several app nodes on one DB without a cluster layer would serve stale caches and drop websocket events for users on other nodes, so active-active is **not** available. M1 and M2 avoid all gates. M3 would need core change **C-4**: a new interface (e.g. `OurNodeBus`) separate from `einterfaces.ClusterInterface` (whose 20+ methods are used in ~25 core files), gated by our config, carrying websocket broadcasts, cache invalidation, config reload, plugin events and leader election, plus our own replica routing. That is XL, touches hot paths everywhere, and conflicts with "small core changes"; it also rebuilds a gated feature behind a parallel seam. **Needs human sign-off (licensing)** before any M3 design work. Alternative to M3: shard tenants across independent single-node deployments (each one a full M1 pair), with P2-25-style bridging where tenants must talk.

**Design (M1).** Kubernetes (or two VMs): app Deployment replicas=1 with fast reschedule, or keepalived VIP for VMs; `/api/v4/system/ping` readiness. Postgres: Patroni + etcd, synchronous replication. PgBouncer in transaction mode (verify the server tolerates it; otherwise session mode). S3-compatible object storage with replication (decision 9). Our services (`audit-ledger`, `search-index`, `oob-relay` excluded: it lives elsewhere by design) get their own HA. Config: no product flags; deployment config in `deploy/ha/`. Our plugins must not keep node-local state that M3 would break: rule for all Phase 2 plugins.

**Open-source building blocks** (needs approval): Patroni (MIT), etcd (Apache-2.0), PgBouncer (ISC), HAProxy (GPL-2.0, run as a separate program) or nginx (BSD-2), keepalived (GPL-2.0, separate program), `mattermost-load-test-ng` (verify license; Apache-2.0 expected) or k6 (AGPL-3.0) for load tests, Prometheus (Apache-2.0) + Grafana (AGPL-3.0).

**Security and threat model.** S: split brain → Patroni with a DCS quorum, fencing; only one app node active (M1). T: replication tampering → TLS between DB nodes. I: backups and replicas encrypted. D: failover storms → health-check hysteresis. E: infra credentials kept out of app nodes where possible. R: failovers logged and audited through P2-31.

**Tests.** M0: load-test scripts in CI (small) and staging (full). M1: chaos test (kill app node, kill DB primary) with RPO/RTO measured; plugin state after failover. M2: before/after report. M3: not planned.

**Steps.** M0: load-test harness + baseline report. M1: Patroni compose/k8s; app standby + LB; S3 replication; failover runbook + test. M2: PgBouncer; offload; re-measure.

**Dependencies.** P1-01. Interacts with every plugin (statelessness rule). **Size** XL (M0 S, M1 L, M2 M, M3 XL). **Risk** H (the 50k target likely needs M3).
**Needs human sign-off.** Licensing (M3, C-4); infra dependencies; decision 5.
**Out of scope.** Multi-region active-active; edge caching of the API; M3 until approved.

---

## Risks

- **Licensing boundary.** Several tickets rebuild features whose upstream seam is gated. We stay on our own seams, but a reviewer must check each PR for calls into gated APIs. Proposal: a CI grep that fails on `Register*Interface`, `SetCluster`, `Features.` writes and scheme creation in our code.
- **Upstream merges.** Core changes C-1 to C-4 and direct SQL reads (P2-28 selection, P2-30) break when upstream changes the schema or these functions. Keep each in one file, with tests that run on every upstream merge.
- **AI safety.** Prompt injection through channel content touches P2-17/18/20/23. Default-deny tool policy (P2-19), quoted-data prompts and citations reduce the risk but don't remove it.
- **Single node.** Until M3 (if ever), everything runs on one active app node. Plugins must keep no node-local state that matters, and the pluginapi cluster mutex/jobs only protect a single node.
- **Third parties.** Microsoft Graph approvals and costs (P2-24) and SMS providers (P2-22) can block or delay delivery.

## Out of scope (whole phase)

Mobile app changes beyond what the plugin framework renders; vendor compliance formats; SCIM; ABAC; multi-region; any change that enables, emulates or bypasses a Mattermost license check.
