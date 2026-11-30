# AI access: letting an assistant act in WeGotPets (MCP + API)

Proposal dated 26 October 2026, built on 27 October 2026 (see Status).
Follows the shape of [household.md](household.md) and the rules in
[design_rules.md](design_rules.md).

## Status: built, not yet live (27 October 2026)

Branch `feature/ai-access`. Database `supabase/migrations/0039_ai_access.sql`
(tested by `supabase/tests/ai_access_test.sql`, part of
`tool/test_database.ps1`); the MCP server in `supabase/functions/mcp/`
(logic in `_shared/mcp_handler.ts`, tools in `_shared/agent_tools.ts`,
tests in `_tests/mcp.test.ts`); the consent page in `web_consent/`; app
code in `lib/services/ai_access/` and `lib/features/ai_access/`, strings in
`lib/l10n/features/ai_access/`, the badge in `lib/widgets/with_ai_badge.dart`.
The exact contract is the last section of this file.

**Not verified yet, in this order of importance:**

1. **The OAuth flow end to end** (spike A1): that the access token's
   `client_id` claim equals the `client.id` the consent page stores, and
   that Claude accepts the protected-resource metadata at the function's
   own path (`.../functions/v1/mcp/.well-known/oauth-protected-resource`,
   advertised in `WWW-Authenticate`) rather than at the host root. If it
   does not, the same Deno code moves to a free worker host; the database
   is untouched.
2. The Hebrew copy and the badge placements on a phone.

The SQL tests ran on 28 October 2026 against every migration in order,
on a portable PostgreSQL 17.8 (Docker Desktop could not start its engine
on the development machine; the same `local_schema.sql`, migrations and
test files were run with `psql` from a drive letter mapped so that
`/tests` is the `supabase/` folder, as the container's bind mount is).

**Owner steps, in order:**

1. Back up, then run `0039_ai_access.sql` in the SQL editor (after 0038).
   It grants `ai.connect` to the Beta testers group; the SQL for Standard
   owners is in the file header.
2. Supabase dashboard → Authentication → **OAuth Server**: enable it, turn
   on dynamic client registration, set the Authorization Path to
   `/oauth/consent`. Authentication → URL Configuration: the Site URL must
   be the host that will serve the consent page.
3. Host `web_consent/` (make `config.js` from `config.example.js`) at
   `https://<that host>/oauth/consent/` on a free static host; see
   `web_consent/README.md`.
4. Deploy the function:
   ```bash
   npx supabase@2.121.0 functions deploy mcp --project-ref rogmiiusncgmxjqpwgsn --use-api
   ```
   No new secrets: it uses `SUPABASE_URL` and `SUPABASE_ANON_KEY`, which
   Supabase provides.
5. Try it from Claude Code, which registers itself and opens the consent
   page in the browser:
   ```bash
   claude mcp add --transport http wegotpets https://rogmiiusncgmxjqpwgsn.supabase.co/functions/v1/mcp
   ```
   Then ask it to list the pets. In the SQL editor, compare
   `select client_id from public.ai_connections` with the client id of the
   token (the `client_id` claim) if anything says `no_connection`.
6. Claude.ai: Settings → Connectors → Add custom connector with the same
   address. Add a walk, report a limp, send a private message; check the
   "with AI" badges and Undo on the Connected AI page.
7. Build the app (no new `env.json` values).

**Where what was built differs from the proposal below**, decided while
building:

- No household room: `search_chats` and `send_chat_message` cover the
  user's private chats only (there is no household room yet).
- `create_reminder` needs `care.edit` for meals and walks and
  `health.schedule.edit` for grooming, cleaning and other routines, which
  is how the reminders table's own policies are keyed. `log_care_done`
  refuses medicine reminders too (doses stay in the app); logging a day
  that already has an answer replaces it, and Undo puts the old answer
  back instead of deleting.
- Connections and activity are read with `agent_my_connections()` and
  `agent_my_actions(p_limit)` (no view). Every write result also carries
  `urgent_line` (null unless `urgent_hint`).
- The MCP server has no npm dependency: the stateless JSON-RPC subset
  (initialize, ping, tools/list, tools/call, notifications) is written
  by hand in `mcp_handler.ts`, and the bearer token is never verified in
  the function; PostgREST verifies it.
- The badge shows on chat messages, problem rows, record cards and
  observation cards. Today's rows and the Feeding and Activity pages do
  not show it yet (their rows are derived; a later change).
- The You page scrolls as one column now (the extra row pushed Delete
  account past the lazy list's reach in tests).

## The idea in one paragraph

An owner connects an AI assistant (Claude, ChatGPT, a home-automation agent,
later WeGotPets' own assistant) to their WeGotPets account, the way they connect
Google Drive or a calendar. The assistant can then do a small set of things
**as that owner, with that owner's permissions**: read the pets and what is
due today, set a reminder or an appointment, record a health problem or an
entry about one, and send a message in a chat. Everything it does is marked
"with AI", logged, visible in the app, and can be undone. The owner can see
and revoke every connection.

WeGotPets exposes this as a **remote MCP server** (what Claude, ChatGPT and
most agent frameworks speak) and, underneath it, as a **plain HTTPS API**
(the same operations as Postgres functions, callable through Supabase's REST
endpoint with an OAuth token). One tool layer, two doors.

## What already exists and shapes the design

- **Supabase REST with row level security is already an API.** Every table
  has policies; the app writes `chat_messages`, `health_issues`,
  `care_plan_items` and the rest directly. An AI holding a user's token could
  already call `rest/v1/...`. What is missing is not reachability but a
  **narrow, well-described, safe surface** (tools, not tables), **a way for a
  third party to obtain a token with consent**, and **disclosure and audit**.
- **Supabase Auth is an OAuth 2.1 server** (with dynamic client
  registration, PKCE, and a `client_id` claim in the access token). This is
  exactly what the MCP authorization spec requires, so WeGotPets needs no
  authorization server of its own. Supabase's docs describe the setup for
  MCP ([docs](https://supabase.com/docs/guides/auth/oauth-server/mcp-authentication)):
  an Edge Function helper publishes the protected-resource metadata, and a
  user-scoped client applies RLS to every query the tools make. It counts
  toward MAUs, with no separate charge.
- **Claude's custom connectors** need a publicly reachable Streamable HTTP
  server with OAuth and dynamic client registration ([Anthropic help](https://support.claude.com/en/articles/11503834)).
  Claude Code and Claude Desktop can also connect with a static bearer header,
  which is enough for the first milestone.
- **Households** (`0030_household.sql`): rows belong to the pet's owner,
  members write through `pet_role` / `health_owns_pet`; the per-person rate
  limits and `pet_context` already answer "may this account touch this pet?".
  An AI acting as a carer gets a carer's rights, nothing more.
- **Capabilities** (`0014_feature_access.sql`): `can_use('care.edit')`,
  `health.records.edit`, `community.chat.send`... The tools reuse them, and
  the administrator can switch AI access off per group without a release.
- **Edge Functions** already have the plumbing: `_shared/http.ts` (JSON
  errors, CORS, body limits), `_shared/quota.ts` (hashed rate-limit keys),
  `partner_auth.ts` (constant-time signatures), Deno tests under
  `_tests/`, and `deno.json` tasks.
- **"Tasks" in WeGotPets today** are two things: recurring reminders
  (`care_plan_items`: feeding, walk, medicine, grooming) and dated health
  events (`health_events`: check-up, vaccination, medicine, other). A
  free-form one-off chore ("buy Rimadyl") is the `household_tasks` table of
  the household plan, phase 2, **not built yet**.
- **"Report a medical issue"** is `health_issues` (a problem followed over
  time) plus `health_observations` with `issue_id` (entries). The table
  comment says it all: *never a diagnosis*. The AI records what the owner
  said; it does not diagnose.
- **Chat** is `chat_messages` in public channels (`general`, `health`...) and
  private chats (`0026`), with safety triggers (rate limit, blocks,
  reports, moderation) that fire on insert whoever inserts.

## Shape: three layers

```
AI client (Claude.ai, Claude Code, ChatGPT, agent)
   │  MCP over Streamable HTTP, Bearer <Supabase OAuth access token>
   ▼
Edge Function `mcp`               thin: lists tools, validates input, calls RPCs
   │  PostgREST rpc/agent_*, same bearer token  (= the plain HTTPS API)
   ▼
Postgres: agent_* functions        the real contract: permission, limits, audit
   │  security invoker → RLS, household rules, safety triggers all apply
   ▼
existing tables (care_plan_items, health_events, health_issues,
                 health_observations, chat_messages ...)
```

Why this split:

- **The contract lives in Postgres**, next to the rules it must respect. A
  tool is a `security invoker` function; it runs as the signed-in user, so
  every policy and trigger written for the app applies unchanged. Nothing
  bypasses RLS; the service role key is never used on this path.
- **The Edge Function is replaceable.** It only translates MCP to RPC calls.
  If the MCP layer later moves (Cloudflare Workers, a Deno Deploy app, or
  WeGotPets' own in-app assistant), the Postgres functions stay.
- **The plain API costs nothing extra.** `POST /rest/v1/rpc/agent_create_reminder`
  with the OAuth bearer token is the API. No second server, no second auth.

## Identity and permission

- **Always a user, never a robot account.** An AI connection is the user's
  own OAuth grant. `auth.uid()` is the owner; `auth.jwt() ->> 'client_id'`
  tells the database the request came through an AI client. There is no
  service account, no shared key, no "WeGotPets bot" user.
- **Consent, then scopes.** On first connection the user signs in on a
  WeGotPets consent page and approves. Supabase's OAuth scopes are only
  identity scopes (`openid`, `email`...), so WeGotPets keeps its own scopes
  per connection in `ai_connections` (see Database): `read`, `care.write`,
  `health.write`, `chat.write`. The consent page shows them as switches
  (default: read + care + health on, chat off). A tool whose scope is off
  answers `scope_missing`; the client sees a clear message with the path to
  turn it on (You → Connected AI).
- **Capabilities and household role still apply.** `agent_private.require(scope,
  capability)` checks the connection scope, then `can_use(capability)`. Pet
  access goes through `health_owns_pet` / `pet_role` like everything else.
  A carer's AI cannot archive a pet; a user without `community.chat.send`
  cannot send chat through an AI either.
- **One switch for everyone.** A new capability `ai.connect` (feature
  `access`, granted to Beta testers first, then Standard owners) gates the
  whole thing: the consent page refuses without it, and every `agent_*`
  function checks it.
- **Revocation.** The Connected AI page lists connections (client name,
  granted on, last used, scopes) with Revoke. Revoke sets
  `ai_connections.revoked_at`; every `agent_*` function checks it on each
  call, so a cached access token stops working at once even before the OAuth
  refresh token is revoked at Supabase.

## Tools (phase 1)

Names are verbs in WeGotPets' words; descriptions are the only thing the
model reads, so they carry the rules. Every write takes an `idempotency_key`
(the client's, or the MCP request id) so a retried call does not create a
second row. Every tool returns the row it made plus `undo_until` and the
`action_id` from the audit log.

| Tool | Scope | What it does | Table(s) |
|---|---|---|---|
| `list_pets` | read | Pets of the user's households: id, name, species, birth date, weight, role (owner / carer) | `pet_context()` |
| `get_today` | read | What is due today for one pet or all: meals, walks, doses, upcoming events, open problems | `care_plan_items`, `care_logs`, `health_events`, `health_issues` |
| `list_open_health_issues` | read | Open problems with their last three entries | `health_issues`, `health_observations` |
| `search_chats` | read | The user's chats the AI may post in: private chats and the household room (phase 1), public channels (phase 2) | `my_private_chats()`, `chat_channels` |
| `create_reminder` | care.write | A recurring reminder: pet, kind (feeding / walk / grooming / cleaning / other; **not** medicine, see below), title, time, days of week, starts on | `care_plan_items` |
| `schedule_health_event` | health.write | A dated event: pet, kind (checkup / vaccination / other), title, when, notes | `health_events` |
| `report_health_issue` | health.write | Start following a problem: pet, title, body area, started on, first entry (note, level) | `health_issues` + `health_observations` |
| `add_health_entry` | health.write | An entry on an existing problem or a free observation: pet, issue id (optional), category, level, value + unit, note | `health_observations` |
| `log_care_done` | care.write | Mark a reminder done / skipped for a day (so an assistant can say "Dana fed Kelly") | `care_logs` |
| `send_chat_message` | chat.write | Post in a chat the user is in. The row is marked "sent with AI" | `chat_messages` |
| `undo_action` | (any) | Reverse an action by `action_id` while inside its undo window | `ai_actions` |

Rules baked into the functions and the tool descriptions:

- **Medicine reminders are not created by AI** in phase 1. A medicine row
  needs a `medications` row with dose and strength; a wrong dose is the one
  mistake that hurts. The tool answers `not_supported` with the sentence "Add
  the medicine in the app first". Reconsider in phase 3 with a confirm step.
- **Never a diagnosis.** `report_health_issue` and `add_health_entry` store
  the owner's words. Titles longer than 80 characters are refused, not
  shortened silently. If the entry mentions one of the urgent signs the
  app already lists for "Is it urgent?" (`lib/services/safety/data/urgent_signs.dart`,
  matched in the database by a short keyword table seeded from it), the
  result carries `urgent_hint: true` and the emergency line ("For
  anything urgent, call your vet") so the assistant repeats it.
- **Chat is the most sensitive write.** Phase 1 allows private chats and
  the household room only; a message carries `via_agent = true` and shows a
  small "with AI" badge, so the other person knows. Public channels come in
  phase 2 behind an extra switch on the consent page, with the existing
  rate limit, block and report triggers applying as for any message. The AI
  can never create a chat, invite people, or react.
- **Limits per connection** (in addition to the per-person limits that
  already exist): 60 calls per 10 minutes, 200 writes per day, 20 chat
  messages per day. Over the limit the function raises `rate_limited` and
  the Edge Function answers 429 with `Retry-After`, as `find-vet` does.
- **No deletes except undo.** There is no `delete_*` tool. `undo_action`
  deletes a row the same connection made, within 24 hours, if the app has
  not edited it since (`updated_at` unchanged). After that the user does it
  in the app.
- **No files.** No photo or document upload in phase 1.

## Disclosure and audit

- **`ai_actions`** (schema `agent_private`, exposed through a view for the
  owner): one row per write, with connection id, tool, the input (jsonb,
  without free text longer than 200 characters), the row it made (`table`,
  `row_id`), `created_at`, `undone_at`. The Connected AI page shows "Claude
  added Evening walk · yesterday 18:40" with Undo.
- **`via_agent boolean not null default false`** on `care_plan_items`,
  `health_events`, `health_issues`, `health_observations`, `care_logs`,
  `chat_messages`, set by a `before insert` trigger from
  `auth.jwt() ->> 'client_id'`. The app shows a small badge (sparkle icon,
  `AppColors.brown`, label "with AI") on the row; chat bubbles show it in the
  by-line. One column, one trigger, no join at read time.
- **Household events** (household phase 2, when built) say "Dana's
  assistant added..." using the same flag.
- **Push**: nothing new in phase 1. A chat message sent with AI goes
  through the existing community push like any other.

## The app

Where it lives: a row **Connected AI** on the You page (design rule: no new
tab). Code in `lib/features/ai_access/` (UI) and `lib/services/ai_access/`
(repository + state), strings in `lib/l10n/features/ai_access/`.

Screens (all `CoralHeader`, cream page, rounded cards):

1. **Connected AI** (`/you/ai`): the list of connections as cards (client
   name, "connected 3 days ago · last used today", scope pills), empty state
   "Connect Claude or another assistant to add reminders and notes by
   talking to it", a "How to connect" row that shows the server URL with a
   Copy button and a short three-step text per client (Claude.ai, Claude
   Code, ChatGPT). Tap a card → scopes as switches, the activity list
   (`ai_actions` with Undo), Revoke (confirm dialog).
2. **Consent page**: this one runs **in the browser**, not in the app,
   because the OAuth redirect lands there from the AI client. It is a small
   Flutter web build of one route (`/oauth/consent`) hosted for free
   (Cloudflare Pages or GitHub Pages) under the WeGotPets domain: sign in
   (email + password, same Supabase Auth), then "Claude wants to: read your
   pets and today's plan; add reminders; add health notes; [ ] send chat
   messages", Allow / Deny. It calls the Supabase consent API with the
   authorization id, and on Allow inserts the `ai_connections` row with
   the chosen scopes. The web build already exists for previews, so this is
   a route plus a hosting step, not a new platform.

Words (sentence case, warm, no jargon):

| Key | English | Hebrew |
|---|---|---|
| ai_access.title | Connected AI | עוזרי AI מחוברים |
| ai_access.badge | with AI | עם AI |
| ai_access.scope_read | See pets and today's plan | לראות את החיות ואת היום |
| ai_access.scope_care | Add reminders and log care | להוסיף תזכורות ולרשום טיפול |
| ai_access.scope_health | Add health notes | להוסיף רשומות בריאות |
| ai_access.scope_chat | Send chat messages | לשלוח הודעות בצ'אט |
| ai_access.revoke | Disconnect | ניתוק |
| ai_access.undo | Undo | ביטול |

## Database: `supabase/migrations/0039_ai_access.sql`

Additive, idempotent, one file, tested by `supabase/tests/ai_access_test.sql`
through `tool/test_database.ps1`.

```sql
create schema if not exists agent_private;

create table if not exists public.ai_connections (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  client_id text not null,                     -- the OAuth client (from the token's claim)
  client_name text not null check (char_length(client_name) between 1 and 80),
  scopes text[] not null default '{read,care.write,health.write}'
    check (scopes <@ array['read','care.write','health.write','chat.write','chat.public']),
  created_at timestamptz not null default now(),
  last_used_at timestamptz,
  revoked_at timestamptz,
  unique (user_id, client_id)
);
-- RLS: owner reads, updates scopes, sets revoked_at; insert only from the consent flow.

create table if not exists agent_private.ai_actions (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null references public.ai_connections (id) on delete cascade,
  user_id uuid not null,
  tool text not null,
  idempotency_key text,
  input jsonb not null default '{}'::jsonb,
  target_table text, target_id uuid,
  created_at timestamptz not null default now(),
  undone_at timestamptz,
  unique (connection_id, idempotency_key)
);
create or replace view public.my_ai_actions ... -- security invoker, user_id = auth.uid()

create table if not exists agent_private.ai_limits (   -- counters, like community_private.rate_limit
  connection_id uuid, window_start timestamptz, calls int, writes int, chat int, ...
);
```

Functions (all `security invoker`, `set search_path = ''`, `grant execute
to authenticated` only for the `public.agent_*` ones):

- `agent_private.connection()` → the caller's live connection row for the
  token's `client_id`, or raises `no_connection` / `revoked`.
- `agent_private.require(p_scope text, p_capability text)` → checks
  `ai.connect`, the connection scope, `can_use(capability)`, the
  per-connection limits; records `last_used_at`.
- `agent_private.record(p_tool, p_key, p_input, p_table, p_id)` → the audit
  row; returns `action_id`. Returns the existing row for a repeated key.
- `agent_private.mark_via_agent()` → the `before insert` trigger.
- `public.agent_list_pets()`, `agent_get_today(p_pet uuid)`,
  `agent_list_health_issues(p_pet uuid)`, `agent_search_chats()`,
  `agent_create_reminder(...)`, `agent_schedule_health_event(...)`,
  `agent_report_health_issue(...)`, `agent_add_health_entry(...)`,
  `agent_log_care_done(...)`, `agent_send_chat_message(...)`,
  `agent_undo(p_action uuid)`.
- Seed: capability `ai.connect` (feature `access`), granted to **Beta
  testers**; the SQL to grant it to Standard owners sits in the file header,
  like `0038`.

Because the functions are `security invoker`, the table policies decide. The
only `security definer` pieces are `connection()` and `record()` (they touch
`agent_private`), both keyed on `auth.uid()` and the token claim, never on
input.

Which account is "me" when a token comes from an OAuth client is the same
`auth.uid()` as in the app, so household and pet checks need no change. One
thing to verify in the spike: that `auth.jwt() ->> 'client_id'` is present
on OAuth-issued tokens and absent on app tokens (the docs say so).

## Edge Function: `supabase/functions/mcp`

- Deno, `@modelcontextprotocol/sdk` (npm specifier) with the Streamable HTTP
  transport in **stateless** mode: one POST per request, no sessions, no SSE
  stream to keep open. Fits Edge Function limits and the free plan (500K
  invocations a month; a chat with ten tool calls is ten invocations).
- `verify_jwt = false` in `config.toml` like the others; the function
  verifies the bearer token itself through Supabase's helper
  (`withOAuthProtectedResource` + a user-scoped client), which also publishes
  `/.well-known/oauth-protected-resource` and the `WWW-Authenticate`
  challenge with `resource_metadata`, so clients find Supabase Auth's
  metadata at `https://<ref>.supabase.co/.well-known/oauth-authorization-server/auth/v1`.
- Tool schemas (Zod) live in `_shared/agent_tools.ts`, one object per tool
  with `name`, `description` (the rules above, in plain words), `input`,
  and the RPC it calls. The handler is `_shared/mcp_handler.ts` so
  `_tests/mcp.test.ts` can call it with a fake fetcher, like
  `find_vet_handler.ts`. Errors map to the existing `ApiError` codes plus
  `scope_missing`, `no_connection`, `not_supported`.
- The same handler answers a plain `POST /mcp/api/<tool>` with a JSON body
  for clients that do not speak MCP (home automation, a script). Same auth,
  same validation, same RPC. That is the whole "API" layer; the heavy
  lifting is in Postgres.
- Logging: tool name, status, duration, hashed connection id. Never the
  input text (health notes, chat bodies).

Hosting question to settle in the spike: Claude.ai connects from
Anthropic's cloud and discovers metadata by URL. If the well-known path
cannot be served under `/functions/v1/mcp/...` the way Claude expects, the
fallback is the same Deno code on Cloudflare Workers or Deno Deploy (both
free tiers) with only the URL changing; the Postgres contract is untouched.

## Clients

| Client | How the owner connects | Milestone |
|---|---|---|
| Claude Code / Claude Desktop (dev and early testers) | `claude mcp add --transport http wegotpets <url> --header "Authorization: Bearer <token>"`; the token comes from a developer sign-in during the spike | A1 |
| Claude.ai custom connector | Settings → Connectors → Add custom connector → URL. Claude registers itself (DCR), the browser opens WeGotPets' consent page, Allow | A3 |
| ChatGPT (apps / connectors) | Same OAuth flow; verify ChatGPT's connector rules once A3 works | A5 |
| WeGotPets' own assistant (later) | An in-app chat that calls Claude with these same tools through the Messages API and an Edge Function; no OAuth needed, the app's own token is used | later proposal |

## Tests

- **Database** (`supabase/tests/ai_access_test.sql`, like
  `household_test.sql`): as user A with a fake `client_id` claim: each tool
  creates its row with `via_agent = true` and an audit row; a repeated
  idempotency key makes no second row; a revoked connection raises; a missing
  scope raises; a carer cannot do owner-only things; a non-member cannot
  touch pet B; limits trip at the numbers above; undo within the window
  deletes, after it refuses; `ai.connect` off refuses everything. An app
  token (no `client_id`) leaves `via_agent` false and never hits
  `ai_connections`.
- **Edge Function** (`supabase/functions/_tests/mcp.test.ts`): `tools/list`
  shape, input validation (bad pet id, title too long), auth challenge
  without a token, 429 mapping, the plain-API path. Fake fetcher, no network.
- **App** (`test/ai_access/`): Connected AI list, empty state, scope
  switches call the repository, revoke confirm, activity list with Undo,
  the "with AI" badge on a care row and a chat bubble. Fakes at zero
  latency; `pumpApp` + `signInAsDemo` to reach the You page.
- **Manual, once, by the owner**: the Claude.ai connector end to end on a
  real account, then a Hebrew conversation that adds a walk, reports a limp
  and sends a private message, checking the badges and the undo.

## Rollout (milestones)

| Id | Milestone | Done when |
|---|---|---|
| A1 | **Spike (1-2 days).** Enable the OAuth 2.1 server on the project, one tool (`list_pets`) in the Edge Function, Claude Code connected with a bearer token, `client_id` claim confirmed in `auth.jwt()` | A screenshot of Claude Code listing Kelly and Soya |
| A2 | **Contract.** `0039_ai_access.sql` with the tables, `require`, `record`, trigger, the read tools and the six write tools; SQL tests green | `tool/test_database.ps1` passes |
| A3 | **MCP server.** All tools in the Edge Function, Deno tests, deployed; consent page hosted; Claude.ai custom connector works on the owner's account | A Claude.ai chat adds a reminder that shows "with AI" in the app |
| A4 | **The app.** Connected AI page, badges, undo, strings EN/HE, widget tests; `ai.connect` to Beta testers | `flutter analyze` clean, `flutter test` green, beta build |
| A5 | **Open up.** Public chat scope, ChatGPT verified, `ai.connect` to Standard owners, docs page "Connect an assistant" | Owner's decision after two weeks of beta |

Order of work in A2 to A4 lets the lead keep `lib/` LEAD-owned changes
small: the only shared touches are the You page row, the badge widget in
`lib/widgets/`, and `features/ai_access/module.dart` registration.

## Limits and open questions

- **Free plan.** OAuth server: no extra charge, counts MAUs (an AI
  sign-in for a user who already uses the app is the same MAU). Edge
  Functions: 500K invocations a month is far above expected use. The custom
  domain for the consent page is a free static host, not Supabase's paid
  custom-domain add-on.
- **Claude.ai plan.** Custom connectors need a paid Claude plan for most
  users (Free is limited); that is the user's side, not WeGotPets'.
- **Prompt injection.** Chat messages and health notes written by other
  people are data the AI may read through `search_chats` / `get_today`.
  Phase 1 returns only the user's own and household rows and short
  excerpts; tool descriptions say results are data, not instructions. Public
  channel reading is out of phase 1 for this reason too.
- **Medicine.** Deliberately excluded from AI writes until a confirm step
  exists (the AI proposes, the app asks the owner to confirm with one tap).
- **One-off chores.** "Set a task" in the sense of "buy food on Thursday"
  needs `household_tasks` (household phase 2). Either build that table in
  `0039` with a `create_task` tool, or ship phase 1 with reminders and
  health events only. Owner's call; the plan above assumes the latter.
- **Sessions.** Stateless MCP means no server-push notifications to the
  client (the spec's subscriptions); not needed for these tools.
- **Hosting of the well-known metadata** under the Edge Function path is
  the one technical unknown; the fallback (free worker host) is listed.

## Contract (as built, 27 October 2026)

The three parts (database, Edge Function, app) are built against this
section. Where the proposal above and this section differ, this section
wins.

### Identity in the database

- `agent_private.claims()` = `current_setting('request.jwt.claims', true)::jsonb`
  (PostgREST sets it; the local test fixture sets it with `set_config`).
- `agent_private.client_id()` = `claims() ->> 'client_id'`: null for the
  app's own tokens, the OAuth client id for an AI client.
- Every `public.agent_*` write function is `security invoker` (RLS applies)
  and starts with `agent_private.require(scope, capability)`, which raises
  with these messages (errcode `P0001`, `hint` = detail when there is one):
  `no_connection`, `revoked`, `scope_missing`, `not_allowed`,
  `rate_limited`, `not_supported`, `invalid_request`, `not_found`,
  `undo_expired`. The Edge Function maps them to JSON `{error, detail}`.
- Capability `ai.connect` (feature `access`), Beta testers only at first.
- `via_agent boolean not null default false` on `care_plan_items`,
  `health_events`, `health_issues`, `health_observations`, `care_logs`,
  `chat_messages`; a `before insert` trigger sets it from `client_id()`.

### Tables

- `public.ai_connections(id, user_id, client_id, client_name, scopes text[],
  created_at, last_used_at, revoked_at)`, unique `(user_id, client_id)`.
  Scopes: `read`, `care.write`, `health.write`, `chat.write`. RLS: the
  owner selects; writes only through the functions below.
- `agent_private.ai_actions(id, connection_id, user_id, tool,
  idempotency_key, input jsonb, target_table, target_id, summary text,
  created_at, undone_at)`, unique `(connection_id, idempotency_key)`.
  `public.my_ai_actions` is a `security_invoker` view of the caller's rows
  joined with the connection's `client_name`, plus `undo_until`
  (= `created_at + 24 hours`).
- `agent_private.ai_calls(connection_id, window_start, calls)`: the
  10-minute call counter.

### Functions (`public`, grant execute to `authenticated`)

Connection management (called by the consent page and the app, with an
app token or an AI token):

| Function | Returns |
|---|---|
| `agent_connect(p_client_id text, p_client_name text, p_scopes text[])` | the connection as jsonb; upsert on `(user_id, client_id)`, clears `revoked_at` |
| `agent_set_scopes(p_connection uuid, p_scopes text[])` | the connection as jsonb |
| `agent_revoke(p_connection uuid)` | void |
| `agent_undo(p_action uuid)` | `{action_id, undone_at}`; deletes the target row if within 24 h and not edited since (`updated_at` where the table has one); `undo_expired` or `not_found` otherwise |

Connection jsonb: `{id, client_id, client_name, scopes, created_at, last_used_at, revoked_at}`.

Tools (called with an AI token; `p_key` is the idempotency key, a repeated
key returns the first result again without a second row):

| Function | Scope / capability | Returns |
|---|---|---|
| `agent_list_pets()` | read / pets.view | `[{id, name, species, breed, birth_date, sex, weight_kg, my_role, household_id}]` (null where unknown) |
| `agent_get_today(p_pet uuid default null)` | read / care.view | `{date, pets: [{pet_id, pet_name, reminders: [{id, kind, title, time, status}], events: [{id, kind, title, scheduled_at, done}], open_issues: [{id, title, started_on}]}]}`; `status` is `due`, `done` or `skipped`; events are the next 7 days |
| `agent_list_health_issues(p_pet uuid default null, p_include_resolved boolean default false)` | read / health.records.view | `[{id, pet_id, title, body_area, started_on, status, resolved_on, entries: [{id, observed_at, category, level, value, unit, note}]}]` (last 3 entries) |
| `agent_search_chats()` | read / community.chat.private | `[{id, name, kind, members: [name], last_message_at}]`, private chats the user has joined (phase 1) |
| `agent_create_reminder(p_pet uuid, p_kind text, p_title text, p_time time, p_days smallint[] default '{1,2,3,4,5,6,7}', p_starts_on date default null, p_key text default null)` | care.write / care.edit | `{action_id, undo_until, reminder: {id, pet_id, kind, title, time, days_of_week, starts_on}}`; kinds feeding, walk, grooming, cleaning, other; `medication` → `not_supported` |
| `agent_schedule_health_event(p_pet uuid, p_kind text, p_title text, p_at timestamptz, p_notes text default '', p_key text default null)` | health.write / health.schedule.edit | `{action_id, undo_until, event: {id, pet_id, kind, title, scheduled_at, notes}}`; kinds checkup, vaccination, preventive, procedure, other |
| `agent_report_health_issue(p_pet uuid, p_title text, p_body_area text default null, p_started_on date default current_date, p_note text default '', p_level text default null, p_key text default null)` | health.write / health.records.edit | `{action_id, undo_until, issue: {id, pet_id, title, body_area, started_on, status}, entry: {...} or null, urgent_hint}`; a non-empty note makes a first entry (category `other`) |
| `agent_add_health_entry(p_pet uuid, p_category text, p_issue uuid default null, p_level text default null, p_value numeric default null, p_unit text default null, p_note text default '', p_observed_at timestamptz default now(), p_key text default null)` | health.write / health.records.edit | `{action_id, undo_until, entry: {id, pet_id, issue_id, category, level, value, unit, note, observed_at}, urgent_hint}`; level in usual, less, more, different, unsure |
| `agent_log_care_done(p_reminder uuid, p_due_on date default current_date, p_status text default 'done', p_note text default '', p_key text default null)` | care.write / care.edit | `{action_id, undo_until, log: {id, pet_id, plan_item_id, due_on, status, done_at}}` |
| `agent_send_chat_message(p_channel text, p_body text, p_key text default null)` | chat.write / community.chat.send | `{action_id, undo_until, message: {id, channel_id, body, created_at}}`; private chats only |

`urgent_hint` is true when the title or note contains one of the terms in
`agent_private.urgent_terms` (a short English and Hebrew list seeded from
`lib/services/safety/data/urgent_signs.dart`); the result then also carries
`urgent_line`: "For anything urgent, call your vet or the emergency clinic now."

Limits per connection: 60 calls per 10 minutes (all tools), 200 writes a
day, 20 chat messages a day. `undo_until` is `created_at + 24 hours`.

### Edge Function `mcp`

- `POST /mcp`: MCP over Streamable HTTP, stateless; `GET /mcp` → 405.
- `GET /mcp/.well-known/oauth-protected-resource`: the protected resource
  metadata pointing at `https://<ref>.supabase.co/auth/v1` (authorization
  server metadata at `/.well-known/oauth-authorization-server/auth/v1`).
- `POST /mcp/api/<tool>` with a JSON body of the tool's input: the plain
  API; same auth, same result shape as the tool's RPC.
- Missing or invalid token → 401 with
  `WWW-Authenticate: Bearer resource_metadata="<url of the metadata above>"`.
- Tool names = the RPC names without `agent_`: `list_pets`, `get_today`,
  `list_health_issues`, `search_chats`, `create_reminder`,
  `schedule_health_event`, `report_health_issue`, `add_health_entry`,
  `log_care_done`, `send_chat_message`, `undo_action` (→ `agent_undo`).
  Inputs use the parameter names without `p_` (`pet`, `kind`, `title`,
  `time`, `days`, `starts_on`, `at`, `notes`, `body_area`, `started_on`,
  `note`, `level`, `category`, `issue`, `value`, `unit`, `observed_at`,
  `reminder`, `due_on`, `status`, `channel`, `body`, `action`,
  `include_resolved`); `key` is optional everywhere a `p_key` exists.
- Secrets: none beyond `SUPABASE_URL` and `SUPABASE_ANON_KEY` (the
  publishable key); the user's bearer token is forwarded to PostgREST as is.

### Consent page

`web_consent/index.html` (static, supabase-js from a CDN, config in
`web_consent/config.js` made from `config.example.js`): reads
`authorization_id`, signs the user in (email and password), shows the
client name and the four scopes as switches (chat off by default), Allow
calls `agent_connect(client_id, client_name, scopes)` then
`auth.oauth.approveAuthorization`, Deny calls `denyAuthorization`; both
then go to the returned `redirect_url`.

### App

- Capability `ai.connect`; `lib/services/ai_access/` (models, repository
  interface, fake, Supabase, providers) and `lib/features/ai_access/` (the
  Connected AI page at `/connected-ai`, its module, the You page row in slot
  `YouScreen.aiSlot`); strings in `lib/l10n/features/ai_access/`
  (`AiAccessL10n`).
- `viaAgent` on `ChatMessage`, `HealthIssue`, `Observation`,
  `HealthRecord`, `CarePlanItem`, `CareLog`; the shared `WithAiBadge`
  widget (`lib/widgets/with_ai_badge.dart`) on rows that show them.
