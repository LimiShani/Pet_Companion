-- PetLoop: AI access (an assistant acts in PetLoop as the owner). Apply
-- after 0038. Design: docs/ai_access.md ("Contract (as built)").
--
-- An owner connects an AI client (Claude, ChatGPT...) through Supabase
-- Auth's OAuth 2.1 server; the client's token is the owner's own, with a
-- `client_id` claim. The tools below are plain functions the Edge Function
-- `mcp` calls through PostgREST with that token, so every policy, trigger
-- and household rule written for the app applies unchanged.
--
--   * ai_connections: one row per owner and AI client: the scopes the
--     owner allowed (read, care.write, health.write, chat.write), when it
--     was last used, whether it was revoked. Written only by the
--     functions below.
--   * agent_private.ai_actions: every write an AI made, what it made and
--     the result it got (so a repeated idempotency key answers the same),
--     and whether it was undone. agent_private.ai_calls: the 10-minute
--     call counter. agent_private.urgent_terms: words in a note that make
--     the answer carry "call your vet".
--   * via_agent on care_plan_items, health_events, health_issues,
--     health_observations, care_logs and chat_messages: set by a trigger
--     from the token's client_id, whoever inserts; the app shows "with AI".
--   * Capability ai.connect (feature 'access'): the whole thing, for the
--     Beta testers first. To open it to everyone later:
--       insert into public.group_capability_rules(group_id, capability, allowed)
--       values ('acc35500-0000-4000-8000-000000000001', 'ai.connect', true)
--       on conflict do nothing;
--   * Tools (security invoker, so row level security decides):
--     agent_list_pets, agent_get_today, agent_list_health_issues,
--     agent_search_chats, agent_create_reminder, agent_schedule_health_event,
--     agent_report_health_issue, agent_add_health_entry, agent_log_care_done,
--     agent_send_chat_message. Management (security definer, keyed on the
--     caller): agent_connect, agent_set_scopes, agent_revoke, agent_undo,
--     agent_my_connections, agent_my_actions.
--   * Limits per connection: 60 calls per 10 minutes, 200 writes a day,
--     20 chat messages a day. Undo within 24 hours.
--   * Never a diagnosis, no medicine by AI: a medicine reminder or a dose
--     log answers not_supported.
--
-- Errors are raised with errcode P0001 and one of these messages:
-- no_connection, revoked, scope_missing, not_allowed, rate_limited,
-- not_supported, invalid_request, not_found, undo_expired; the hint says
-- more (the scope, the capability, the field).
--
-- Additive and idempotent: running it again changes nothing. No new
-- bucket, no paid feature, no secret.
begin;

do $$
begin
  if to_regclass('public.health_issues') is null or to_regclass('public.household_members') is null then
    raise exception 'Run 0030_household.sql and 0033_health_issues.sql first.';
  end if;
end $$;

create schema if not exists agent_private;
revoke all on schema agent_private from public, anon;
grant usage on schema agent_private to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- The capability.
-- ---------------------------------------------------------------------------
insert into public.access_capabilities(id, feature_id) values ('ai.connect', 'access')
on conflict (id) do nothing;
insert into public.group_capability_rules(group_id, capability, allowed)
values ('acc35500-0000-4000-8000-000000000002', 'ai.connect', true)
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Tables.
-- ---------------------------------------------------------------------------
create table if not exists public.ai_connections (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  -- The OAuth client, as the token's client_id claim names it.
  client_id text not null check (char_length(client_id) between 1 and 200),
  client_name text not null check (char_length(client_name) between 1 and 80),
  scopes text[] not null default '{read,care.write,health.write}',
  created_at timestamptz not null default now(),
  last_used_at timestamptz,
  revoked_at timestamptz,
  unique (user_id, client_id)
);
comment on table public.ai_connections is
  'AI access: an AI client the owner connected, and what it may do. Written only by the agent_* functions.';
alter table public.ai_connections enable row level security;
revoke all on public.ai_connections from public, anon, authenticated;
grant select on public.ai_connections to authenticated;
drop policy if exists "ai_connections: owner reads" on public.ai_connections;
create policy "ai_connections: owner reads" on public.ai_connections
  for select to authenticated using (user_id = (select auth.uid()));

create table if not exists agent_private.ai_actions (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null references public.ai_connections (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  tool text not null,
  idempotency_key text,
  input jsonb not null default '{}'::jsonb,
  target_table text,
  target_id uuid,
  -- Other rows the action made or changed: [{"table": ..., "id": ...}],
  -- and what undo restores ({"restore_status": ...} for a replaced log).
  extra jsonb not null default '[]'::jsonb,
  summary text not null default '',
  result jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  undone_at timestamptz
);
-- Not unique: a key is replayed for a day only, then it may come again.
-- The mcp function puts the tool and a hash of the input in every key.
create index if not exists ai_actions_connection_key_idx
  on agent_private.ai_actions (connection_id, idempotency_key, created_at desc)
  where idempotency_key is not null;
create index if not exists ai_actions_connection_created_idx
  on agent_private.ai_actions (connection_id, created_at);
create index if not exists ai_actions_user_created_idx
  on agent_private.ai_actions (user_id, created_at);
alter table agent_private.ai_actions enable row level security;
revoke all on agent_private.ai_actions from public, anon, authenticated;

create table if not exists agent_private.ai_calls (
  connection_id uuid not null references public.ai_connections (id) on delete cascade,
  window_start timestamptz not null,
  calls integer not null default 0,
  primary key (connection_id, window_start)
);
alter table agent_private.ai_calls enable row level security;
revoke all on agent_private.ai_calls from public, anon, authenticated;

create table if not exists agent_private.urgent_terms (
  term text primary key
);
alter table agent_private.urgent_terms enable row level security;
revoke all on agent_private.urgent_terms from public, anon, authenticated;
-- From the "Is it urgent?" signs (lib/services/safety/data/urgent_signs.dart).
insert into agent_private.urgent_terms (term) values
  ('trouble breathing'), ('struggling for air'), ('cannot breathe'), ('can''t breathe'),
  ('collapse'), ('cannot stand'), ('can''t stand'), ('fainting'),
  ('pale gums'), ('white gums'), ('blue gums'),
  ('seizure'), ('convulsion'),
  ('poison'), ('antifreeze'), ('xylitol'), ('ate chocolate'),
  ('swollen belly'), ('bloat'), ('retching'),
  ('straining to pee'), ('no urine'), ('cannot pee'), ('can''t pee'),
  ('heavy bleeding'), ('bleeding that does not stop'),
  ('heatstroke'), ('heat stroke'),
  ('eye injury'), ('hit by a car'), ('bad fall'),
  ('snake bite'), ('snakebite'), ('processionary'),
  ('swollen face'), ('swollen throat'),
  ('vomiting that will not stop'), ('vomiting blood'), ('bloody diarrhoea'), ('bloody diarrhea'),
  ('dragging back legs'), ('dragged back legs'), ('back legs gave out'),
  ('severe pain'), ('trouble giving birth'),
  ('קושי לנשום'), ('מאמץ לנשום'), ('לא נושם'),
  ('התמוטטות'), ('לא מצליח לעמוד'), ('עילפון'),
  ('חניכיים חיוורות'), ('חניכיים לבנות'), ('חניכיים כחלחלות'),
  ('פרכוס'), ('רעל'), ('רעיל'), ('קסיליטול'), ('נוזל קירור'),
  ('בטן נפוחה'), ('ניסיונות הקאה'),
  ('מאמץ להטיל שתן'), ('בלי שתן'), ('חסימה בדרכי השתן'),
  ('דימום חזק'), ('דימום שלא נעצר'),
  ('מכת חום'), ('פגיעה בעין'), ('פגיעה של רכב'), ('נפילה קשה'),
  ('הכשת נחש'), ('זחלי תהלוכה'),
  ('נפיחות בפנים'), ('נפיחות בגרון'),
  ('הקאות שלא נפסקות'), ('הקאת דם'), ('שלשול דמי'),
  ('גרירה של הרגליים'), ('רגליים אחוריות חלשות'),
  ('כאב חזק'), ('קושי בלידה')
on conflict (term) do nothing;

-- ---------------------------------------------------------------------------
-- Identity: who is calling, and through which AI client.
-- ---------------------------------------------------------------------------
create or replace function agent_private.claims()
returns jsonb language sql stable set search_path = '' as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb)
$$;

-- The OAuth client of the token, or null for the app's own tokens.
create or replace function agent_private.client_id()
returns text language sql stable set search_path = '' as $$
  select nullif(btrim(agent_private.claims() ->> 'client_id'), '')
$$;

create or replace function agent_private.fail(p_code text, p_hint text default null)
returns void language plpgsql set search_path = '' as $$
begin
  raise exception '%', p_code using errcode = 'P0001', hint = coalesce(p_hint, '');
end $$;

create or replace function agent_private.valid_scopes(p_scopes text[])
returns boolean language sql immutable set search_path = '' as $$
  select p_scopes is not null
    and coalesce(array_length(p_scopes, 1), 0) between 1 and 4
    and p_scopes <@ array['read', 'care.write', 'health.write', 'chat.write']::text[]
$$;

create or replace function agent_private.connection_json(c public.ai_connections)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object(
    'id', c.id, 'client_id', c.client_id, 'client_name', c.client_name,
    'scopes', to_jsonb(c.scopes), 'created_at', c.created_at,
    'last_used_at', c.last_used_at, 'revoked_at', c.revoked_at)
$$;

-- Every tool starts here: a signed-in owner with ai.connect, a token from
-- an AI client, a live connection with the scope, the capability, and
-- room in the 10-minute window. Returns the connection.
create or replace function agent_private.require(p_scope text, p_capability text)
returns public.ai_connections language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  client text := agent_private.client_id();
  conn public.ai_connections;
  used integer;
begin
  if me is null then perform agent_private.fail('not_allowed', 'sign_in'); end if;
  if not access_private.evaluate(me, 'ai.connect') then
    perform agent_private.fail('not_allowed', 'ai.connect');
  end if;
  if client is null then perform agent_private.fail('no_connection', 'no_client'); end if;
  select * into conn from public.ai_connections where user_id = me and client_id = client;
  if not found then perform agent_private.fail('no_connection', 'not_connected'); end if;
  if conn.revoked_at is not null then perform agent_private.fail('revoked'); end if;
  if not (p_scope = any (conn.scopes)) then perform agent_private.fail('scope_missing', p_scope); end if;
  if not access_private.evaluate(me, p_capability) then
    perform agent_private.fail('not_allowed', p_capability);
  end if;
  insert into agent_private.ai_calls as c (connection_id, window_start, calls)
  values (conn.id, date_bin('10 minutes', now(), '2000-01-01'::timestamptz), 1)
  on conflict (connection_id, window_start) do update set calls = c.calls + 1
  returning c.calls into used;
  if used > 60 then perform agent_private.fail('rate_limited', 'slow_down'); end if;
  update public.ai_connections set last_used_at = now() where id = conn.id;
  return conn;
end $$;

-- The daily write limits.
create or replace function agent_private.write_limits(p_connection uuid, p_chat boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare writes integer; chats integer;
begin
  select count(*), count(*) filter (where tool = 'send_chat_message')
    into writes, chats
  from agent_private.ai_actions
  where connection_id = p_connection and created_at > now() - interval '1 day';
  if writes >= 200 then perform agent_private.fail('rate_limited', 'daily_writes'); end if;
  if p_chat and chats >= 20 then perform agent_private.fail('rate_limited', 'daily_chat'); end if;
end $$;

-- A repeated idempotency key within a day: the first answer again. An
-- undone action is not replayed (the retry makes it anew).
create or replace function agent_private.replay(p_connection uuid, p_key text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select a.result from agent_private.ai_actions a
  where a.connection_id = p_connection and p_key is not null and a.idempotency_key = p_key
    and a.created_at > now() - interval '24 hours' and a.undone_at is null
  order by a.created_at desc
  limit 1
$$;

-- Connections are managed from the app and the consent page only: an AI
-- client's token cannot widen its own scopes, connect another client or
-- undo its own revocation.
create or replace function agent_private.require_app()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then perform agent_private.fail('not_allowed', 'sign_in'); end if;
  if agent_private.client_id() is not null then perform agent_private.fail('not_allowed', 'app_only'); end if;
end $$;

-- Free text in the stored input is cut to 200 characters.
create or replace function agent_private.trim_input(p_input jsonb)
returns jsonb language sql immutable set search_path = '' as $$
  select coalesce(jsonb_object_agg(e.key,
    case when jsonb_typeof(e.value) = 'string' and char_length(e.value #>> '{}') > 200
         then to_jsonb(left(e.value #>> '{}', 200)) else e.value end), '{}'::jsonb)
  from jsonb_each(coalesce(p_input, '{}'::jsonb)) e
$$;

-- The audit row; returns the result with action_id and undo_until added,
-- stored as is so a replay is exact.
create or replace function agent_private.record(
  p_connection uuid, p_tool text, p_key text, p_input jsonb,
  p_table text, p_id uuid, p_extra jsonb, p_summary text, p_result jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare action uuid := gen_random_uuid(); made timestamptz := now(); final jsonb;
begin
  final := coalesce(p_result, '{}'::jsonb)
    || jsonb_build_object('action_id', action, 'undo_until', made + interval '24 hours');
  insert into agent_private.ai_actions
    (id, connection_id, user_id, tool, idempotency_key, input, target_table, target_id, extra, summary, result, created_at)
  values (action, p_connection, auth.uid(), p_tool, p_key, agent_private.trim_input(p_input),
          p_table, p_id, coalesce(p_extra, '[]'::jsonb), left(coalesce(p_summary, ''), 80), final, made);
  return final;
end $$;

create or replace function agent_private.urgent(p_text text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(p_text, '') <> '' and exists (
    select 1 from agent_private.urgent_terms t where p_text ilike '%' || t.term || '%')
$$;

create or replace function agent_private.urgent_line()
returns text language sql immutable set search_path = '' as $$
  select 'For anything urgent, call your vet or the emergency clinic now.'
$$;

-- A pet the caller may touch; otherwise not_found (whether or not it exists).
create or replace function agent_private.check_pet(p_pet uuid)
returns void language plpgsql set search_path = '' as $$
begin
  if p_pet is null or not public.health_owns_pet(p_pet) then
    perform agent_private.fail('not_found', 'pet');
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- via_agent: whoever inserts, the token says whether an AI did it.
-- ---------------------------------------------------------------------------
create or replace function agent_private.mark_via_agent()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.via_agent := agent_private.client_id() is not null;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array[
    'care_plan_items', 'health_events', 'health_issues', 'health_observations', 'care_logs', 'chat_messages'
  ] loop
    execute format('alter table public.%I add column if not exists via_agent boolean not null default false', t);
    execute format('comment on column public.%I.via_agent is %L', t,
      'True when an AI client wrote the row (the token''s client_id); the app shows "with AI".');
    -- "z_" runs after the tables'' own triggers.
    execute format('drop trigger if exists z_agent_via on public.%I', t);
    execute format('create trigger z_agent_via before insert on public.%I
      for each row execute function agent_private.mark_via_agent()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Connection management (the consent page and the app).
-- ---------------------------------------------------------------------------
create or replace function public.agent_connect(p_client_id text, p_client_name text, p_scopes text[])
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); conn public.ai_connections;
begin
  perform agent_private.require_app();
  if not access_private.evaluate(me, 'ai.connect') then
    perform agent_private.fail('not_allowed', 'ai.connect');
  end if;
  if nullif(btrim(coalesce(p_client_id, '')), '') is null or char_length(btrim(p_client_id)) > 200 then
    perform agent_private.fail('invalid_request', 'client_id');
  end if;
  if nullif(btrim(coalesce(p_client_name, '')), '') is null or char_length(btrim(p_client_name)) > 80 then
    perform agent_private.fail('invalid_request', 'client_name');
  end if;
  if not agent_private.valid_scopes(p_scopes) then
    perform agent_private.fail('invalid_request', 'scopes');
  end if;
  insert into public.ai_connections as c (user_id, client_id, client_name, scopes)
  values (me, btrim(p_client_id), btrim(p_client_name), p_scopes)
  on conflict (user_id, client_id) do update
    set client_name = excluded.client_name, scopes = excluded.scopes, revoked_at = null
  returning c.* into conn;
  return agent_private.connection_json(conn);
end $$;

create or replace function public.agent_set_scopes(p_connection uuid, p_scopes text[])
returns jsonb language plpgsql security definer set search_path = '' as $$
declare conn public.ai_connections;
begin
  perform agent_private.require_app();
  if not agent_private.valid_scopes(p_scopes) then
    perform agent_private.fail('invalid_request', 'scopes');
  end if;
  update public.ai_connections set scopes = p_scopes
  where id = p_connection and user_id = auth.uid()
  returning * into conn;
  if not found then perform agent_private.fail('not_found', 'connection'); end if;
  return agent_private.connection_json(conn);
end $$;

create or replace function public.agent_revoke(p_connection uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform agent_private.require_app();
  update public.ai_connections set revoked_at = coalesce(revoked_at, now())
  where id = p_connection and user_id = auth.uid();
  if not found then perform agent_private.fail('not_found', 'connection'); end if;
end $$;

create or replace function public.agent_my_connections()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(agent_private.connection_json(c) order by c.created_at desc), '[]'::jsonb)
  from public.ai_connections c
  where c.user_id = auth.uid() and agent_private.client_id() is null
$$;

create or replace function public.agent_my_actions(p_limit integer default 50)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(item order by made desc), '[]'::jsonb) from (
    select a.created_at as made, jsonb_build_object(
      'id', a.id, 'connection_id', a.connection_id, 'client_name', c.client_name,
      'tool', a.tool, 'summary', a.summary, 'target_table', a.target_table, 'target_id', a.target_id,
      'created_at', a.created_at, 'undo_until', a.created_at + interval '24 hours', 'undone_at', a.undone_at) as item
    from agent_private.ai_actions a
    join public.ai_connections c on c.id = a.connection_id
    where a.user_id = auth.uid()
    order by a.created_at desc
    limit greatest(1, least(coalesce(p_limit, 50), 200))
  ) rows
$$;

-- Undo: within 24 hours, by the owner (from the app) or the same AI client.
create or replace function public.agent_undo(p_action uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  action agent_private.ai_actions;
  item jsonb;
  edited timestamptz;
  restore text;
begin
  if me is null then perform agent_private.fail('not_allowed', 'sign_in'); end if;
  select * into action from agent_private.ai_actions where id = p_action and user_id = me;
  if not found or action.undone_at is not null then perform agent_private.fail('not_found', 'action'); end if;
  if action.created_at + interval '24 hours' < now() then perform agent_private.fail('undo_expired'); end if;
  if action.target_table is not null and action.target_table not in
     ('care_plan_items', 'health_events', 'health_issues', 'health_observations', 'care_logs', 'chat_messages') then
    perform agent_private.fail('not_found', 'action');
  end if;
  -- Edited in the app since: leave it to the owner.
  if action.target_table in ('care_plan_items', 'health_issues') and action.target_id is not null then
    execute format('select updated_at from public.%I where id = $1', action.target_table)
      into edited using action.target_id;
    if edited > action.created_at + interval '2 seconds' then
      perform agent_private.fail('undo_expired', 'edited');
    end if;
  end if;
  restore := action.extra ->> 'restore_status';
  if action.target_table = 'care_logs' and restore is not null then
    update public.care_logs set status = restore,
      done_at = case when restore = 'done' then coalesce(done_at, now()) else null end
    where id = action.target_id;
  elsif action.target_table is not null and action.target_id is not null then
    execute format('delete from public.%I where id = $1', action.target_table) using action.target_id;
  end if;
  if jsonb_typeof(action.extra) = 'array' then
    for item in select * from jsonb_array_elements(action.extra) loop
      if item ->> 'table' in ('health_observations', 'care_logs') and (item ->> 'id') is not null then
        execute format('delete from public.%I where id = $1', item ->> 'table') using (item ->> 'id')::uuid;
      end if;
    end loop;
  end if;
  update agent_private.ai_actions set undone_at = now() where id = action.id;
  return jsonb_build_object('action_id', action.id, 'undone_at', now());
end $$;

-- ---------------------------------------------------------------------------
-- Reading tools (security invoker: the caller's own view of the tables).
-- ---------------------------------------------------------------------------
create or replace function public.agent_list_pets()
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare conn public.ai_connections;
begin
  conn := agent_private.require('read', 'pets.view');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', p.id, 'name', p.name, 'species', p.species, 'breed', p.breed,
      'birth_date', p.birth_date, 'sex', p.sex, 'weight_kg', p.weight_kg,
      'my_role', public.pet_role(p.id), 'household_id', p.household_id)
      order by p.created_at)
    from public.pets p where p.archived_at is null
  ), '[]'::jsonb);
end $$;

create or replace function public.agent_get_today(p_pet uuid default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare conn public.ai_connections; today date := current_date;
begin
  conn := agent_private.require('read', 'care.view');
  if p_pet is not null then perform agent_private.check_pet(p_pet); end if;
  return jsonb_build_object('date', today, 'pets', coalesce((
    select jsonb_agg(jsonb_build_object(
      'pet_id', p.id, 'pet_name', p.name,
      'reminders', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', i.id, 'kind', i.kind, 'title', i.title, 'time', i.time_of_day,
          'status', coalesce((
            select case l.status when 'done' then 'done' when 'skipped' then 'skipped' else 'due' end
            from public.care_logs l where l.plan_item_id = i.id and l.due_on = today), 'due'))
          order by i.time_of_day)
        from public.care_plan_items i
        where i.pet_id = p.id and i.active
          and extract(isodow from today)::smallint = any (i.days_of_week)
          and (i.starts_on is null or i.starts_on <= today)
          and (i.ends_on is null or i.ends_on >= today)), '[]'::jsonb),
      'events', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', e.id, 'kind', e.kind, 'title', e.title, 'scheduled_at', e.scheduled_at,
          'done', e.done_at is not null) order by e.scheduled_at)
        from public.health_events e
        where e.pet_id = p.id and e.done_at is null
          and e.scheduled_at >= today and e.scheduled_at < today + 8), '[]'::jsonb),
      'open_issues', coalesce((
        select jsonb_agg(jsonb_build_object('id', h.id, 'title', h.title, 'started_on', h.started_on)
          order by h.started_on desc)
        from public.health_issues h where h.pet_id = p.id and h.status = 'open'), '[]'::jsonb))
      order by p.created_at)
    from public.pets p
    where p.archived_at is null and (p_pet is null or p.id = p_pet)
  ), '[]'::jsonb));
end $$;

create or replace function public.agent_list_health_issues(p_pet uuid default null, p_include_resolved boolean default false)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare conn public.ai_connections;
begin
  conn := agent_private.require('read', 'health.records.view');
  if p_pet is not null then perform agent_private.check_pet(p_pet); end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', h.id, 'pet_id', h.pet_id, 'title', h.title, 'body_area', h.body_area,
      'started_on', h.started_on, 'status', h.status, 'resolved_on', h.resolved_on,
      'entries', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', o.id, 'observed_at', o.observed_at, 'category', o.category, 'level', o.level,
          'value', o.value, 'unit', o.unit, 'note', o.note) order by o.observed_at desc)
        from (select * from public.health_observations x
              where x.issue_id = h.id order by x.observed_at desc limit 3) o), '[]'::jsonb))
      order by h.status, h.started_on desc)
    from public.health_issues h
    join public.pets p on p.id = h.pet_id
    where (p_pet is null or h.pet_id = p_pet)
      and (coalesce(p_include_resolved, false) or h.status = 'open')
  ), '[]'::jsonb);
end $$;

create or replace function public.agent_search_chats()
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare conn public.ai_connections; me uuid := auth.uid();
begin
  conn := agent_private.require('read', 'community.chat.private');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', c.id,
      'name', case when c.direct_key is not null then coalesce((
          select pr.display_name from public.profiles pr
          where pr.id = community_private.direct_other(c.direct_key, me)), '')
        else c.name end,
      'kind', c.kind,
      'members', coalesce((
        select jsonb_agg(coalesce(pr.display_name, '') order by m.joined_at)
        from public.chat_channel_members m left join public.profiles pr on pr.id = m.user_id
        where m.channel_id = c.id and m.status = 'joined'), '[]'::jsonb),
      'last_message_at', (select max(x.created_at) from public.chat_messages x where x.channel_id = c.id))
      order by c.created_at desc)
    from public.chat_channel_members mine
    join public.chat_channels c on c.id = mine.channel_id
    where mine.user_id = me and mine.status = 'joined' and c.kind = 'private'
  ), '[]'::jsonb);
end $$;

-- ---------------------------------------------------------------------------
-- Writing tools (security invoker: the policies and triggers decide).
-- ---------------------------------------------------------------------------
create or replace function public.agent_create_reminder(
  p_pet uuid, p_kind text, p_title text, p_time time,
  p_days smallint[] default '{1,2,3,4,5,6,7}', p_starts_on date default null, p_key text default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  conn public.ai_connections; replay jsonb; row public.care_plan_items;
  title text := btrim(coalesce(p_title, ''));
  days smallint[] := coalesce(p_days, '{1,2,3,4,5,6,7}'::smallint[]);
begin
  conn := agent_private.require('care.write',
    case when p_kind in ('feeding', 'walk') then 'care.edit' else 'health.schedule.edit' end);
  if p_kind = 'medication' then
    perform agent_private.fail('not_supported', 'Add the medicine in the app first');
  end if;
  replay := agent_private.replay(conn.id, p_key);
  if replay is not null then return replay; end if;
  perform agent_private.write_limits(conn.id, false);
  perform agent_private.check_pet(p_pet);
  if p_kind is null or p_kind not in ('feeding', 'walk', 'grooming', 'cleaning', 'other') then
    perform agent_private.fail('invalid_request', 'kind');
  end if;
  if char_length(title) not between 1 and 120 then perform agent_private.fail('invalid_request', 'title'); end if;
  if p_time is null then perform agent_private.fail('invalid_request', 'time'); end if;
  if coalesce(array_length(days, 1), 0) not between 1 and 7
     or not (days <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[]) then
    perform agent_private.fail('invalid_request', 'days');
  end if;
  insert into public.care_plan_items (pet_id, kind, title, time_of_day, days_of_week, starts_on)
  values (p_pet, p_kind, title, p_time, (select array_agg(distinct d order by d) from unnest(days) d), p_starts_on)
  returning * into row;
  return agent_private.record(conn.id, 'create_reminder', p_key,
    jsonb_build_object('pet', p_pet, 'kind', p_kind, 'title', title, 'time', p_time, 'days', days, 'starts_on', p_starts_on),
    'care_plan_items', row.id, '[]'::jsonb, title,
    jsonb_build_object('reminder', jsonb_build_object(
      'id', row.id, 'pet_id', row.pet_id, 'kind', row.kind, 'title', row.title, 'time', row.time_of_day,
      'days_of_week', to_jsonb(row.days_of_week), 'starts_on', row.starts_on)));
end $$;

create or replace function public.agent_schedule_health_event(
  p_pet uuid, p_kind text, p_title text, p_at timestamptz, p_notes text default '', p_key text default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  conn public.ai_connections; replay jsonb; row public.health_events;
  title text := btrim(coalesce(p_title, ''));
  notes text := nullif(btrim(coalesce(p_notes, '')), '');
begin
  conn := agent_private.require('health.write', 'health.schedule.edit');
  if p_kind in ('medicine', 'document') then
    perform agent_private.fail('not_supported', 'Add it in the app');
  end if;
  replay := agent_private.replay(conn.id, p_key);
  if replay is not null then return replay; end if;
  perform agent_private.write_limits(conn.id, false);
  perform agent_private.check_pet(p_pet);
  if p_kind is null or p_kind not in ('checkup', 'vaccination', 'preventive', 'procedure', 'other') then
    perform agent_private.fail('invalid_request', 'kind');
  end if;
  if char_length(title) not between 1 and 120 then perform agent_private.fail('invalid_request', 'title'); end if;
  if p_at is null then perform agent_private.fail('invalid_request', 'at'); end if;
  if char_length(coalesce(notes, '')) > 4000 then perform agent_private.fail('invalid_request', 'notes'); end if;
  insert into public.health_events (pet_id, kind, title, notes, scheduled_at)
  values (p_pet, p_kind, title, notes, p_at)
  returning * into row;
  return agent_private.record(conn.id, 'schedule_health_event', p_key,
    jsonb_build_object('pet', p_pet, 'kind', p_kind, 'title', title, 'at', p_at, 'notes', notes),
    'health_events', row.id, '[]'::jsonb, title,
    jsonb_build_object('event', jsonb_build_object(
      'id', row.id, 'pet_id', row.pet_id, 'kind', row.kind, 'title', row.title,
      'scheduled_at', row.scheduled_at, 'notes', coalesce(row.notes, ''))));
end $$;

create or replace function public.agent_report_health_issue(
  p_pet uuid, p_title text, p_body_area text default null, p_started_on date default current_date,
  p_note text default '', p_level text default null, p_key text default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  conn public.ai_connections; replay jsonb; issue public.health_issues; entry public.health_observations;
  title text := btrim(coalesce(p_title, ''));
  area text := nullif(btrim(coalesce(p_body_area, '')), '');
  note text := btrim(coalesce(p_note, ''));
  started date := coalesce(p_started_on, current_date);
  entry_json jsonb; extra jsonb := '[]'::jsonb; urgent boolean;
begin
  conn := agent_private.require('health.write', 'health.records.edit');
  replay := agent_private.replay(conn.id, p_key);
  if replay is not null then return replay; end if;
  perform agent_private.write_limits(conn.id, false);
  perform agent_private.check_pet(p_pet);
  if char_length(title) not between 1 and 80 then perform agent_private.fail('invalid_request', 'title'); end if;
  if area is not null and char_length(area) > 60 then perform agent_private.fail('invalid_request', 'body_area'); end if;
  if started > current_date then perform agent_private.fail('invalid_request', 'started_on'); end if;
  if char_length(note) > 1000 then perform agent_private.fail('invalid_request', 'note'); end if;
  if p_level is not null and p_level not in ('usual', 'less', 'more', 'different', 'unsure') then
    perform agent_private.fail('invalid_request', 'level');
  end if;
  insert into public.health_issues (pet_id, title, body_area, started_on)
  values (p_pet, title, area, started)
  returning * into issue;
  if note <> '' then
    insert into public.health_observations (pet_id, category, level, note, issue_id)
    values (p_pet, 'other', p_level, note, issue.id)
    returning * into entry;
    entry_json := jsonb_build_object(
      'id', entry.id, 'pet_id', entry.pet_id, 'issue_id', entry.issue_id, 'category', entry.category,
      'level', entry.level, 'value', entry.value, 'unit', entry.unit, 'note', entry.note,
      'observed_at', entry.observed_at);
    extra := jsonb_build_array(jsonb_build_object('table', 'health_observations', 'id', entry.id));
  end if;
  urgent := agent_private.urgent(title || ' ' || note);
  return agent_private.record(conn.id, 'report_health_issue', p_key,
    jsonb_build_object('pet', p_pet, 'title', title, 'body_area', area, 'started_on', started, 'note', note, 'level', p_level),
    'health_issues', issue.id, extra, title,
    jsonb_build_object(
      'issue', jsonb_build_object(
        'id', issue.id, 'pet_id', issue.pet_id, 'title', issue.title, 'body_area', issue.body_area,
        'started_on', issue.started_on, 'status', issue.status),
      'entry', entry_json,
      'urgent_hint', urgent,
      'urgent_line', case when urgent then agent_private.urgent_line() end));
end $$;

create or replace function public.agent_add_health_entry(
  p_pet uuid, p_category text, p_issue uuid default null, p_level text default null,
  p_value numeric default null, p_unit text default null, p_note text default '',
  p_observed_at timestamptz default now(), p_key text default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  conn public.ai_connections; replay jsonb; entry public.health_observations;
  category text := btrim(coalesce(p_category, ''));
  note text := btrim(coalesce(p_note, ''));
  unit text := nullif(btrim(coalesce(p_unit, '')), '');
  urgent boolean;
begin
  conn := agent_private.require('health.write', 'health.records.edit');
  replay := agent_private.replay(conn.id, p_key);
  if replay is not null then return replay; end if;
  perform agent_private.write_limits(conn.id, false);
  perform agent_private.check_pet(p_pet);
  if char_length(category) not between 1 and 40 then perform agent_private.fail('invalid_request', 'category'); end if;
  if p_level is not null and p_level not in ('usual', 'less', 'more', 'different', 'unsure') then
    perform agent_private.fail('invalid_request', 'level');
  end if;
  if p_value is not null and p_value <= 0 then perform agent_private.fail('invalid_request', 'value'); end if;
  if unit is not null and char_length(unit) > 12 then perform agent_private.fail('invalid_request', 'unit'); end if;
  if char_length(note) > 1000 then perform agent_private.fail('invalid_request', 'note'); end if;
  if p_issue is not null and not exists (
    select 1 from public.health_issues h where h.id = p_issue and h.pet_id = p_pet) then
    perform agent_private.fail('not_found', 'issue');
  end if;
  insert into public.health_observations (pet_id, category, level, value, unit, note, observed_at, issue_id)
  values (p_pet, category, p_level, p_value, unit, note, coalesce(p_observed_at, now()), p_issue)
  returning * into entry;
  urgent := agent_private.urgent(note);
  return agent_private.record(conn.id, 'add_health_entry', p_key,
    jsonb_build_object('pet', p_pet, 'category', category, 'issue', p_issue, 'level', p_level,
      'value', p_value, 'unit', unit, 'note', note, 'observed_at', p_observed_at),
    'health_observations', entry.id, '[]'::jsonb,
    case when note <> '' then note else category end,
    jsonb_build_object(
      'entry', jsonb_build_object(
        'id', entry.id, 'pet_id', entry.pet_id, 'issue_id', entry.issue_id, 'category', entry.category,
        'level', entry.level, 'value', entry.value, 'unit', entry.unit, 'note', entry.note,
        'observed_at', entry.observed_at),
      'urgent_hint', urgent,
      'urgent_line', case when urgent then agent_private.urgent_line() end));
end $$;

create or replace function public.agent_log_care_done(
  p_reminder uuid, p_due_on date default current_date, p_status text default 'done',
  p_note text default '', p_key text default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  conn public.ai_connections; replay jsonb; plan public.care_plan_items; row public.care_logs;
  existing public.care_logs; extra jsonb := '[]'::jsonb;
  due date := coalesce(p_due_on, current_date);
  answer text := coalesce(p_status, 'done');
  new_note text := btrim(coalesce(p_note, ''));
begin
  conn := agent_private.require('care.write', 'care.edit');
  replay := agent_private.replay(conn.id, p_key);
  if replay is not null then return replay; end if;
  perform agent_private.write_limits(conn.id, false);
  select * into plan from public.care_plan_items where id = p_reminder;
  if not found or not public.health_owns_pet(plan.pet_id) then perform agent_private.fail('not_found', 'reminder'); end if;
  if plan.kind = 'medication' or plan.medication_id is not null then
    perform agent_private.fail('not_supported', 'Log medicine doses in the app');
  end if;
  if answer not in ('done', 'skipped', 'unknown') then perform agent_private.fail('invalid_request', 'status'); end if;
  if char_length(new_note) > 1000 then perform agent_private.fail('invalid_request', 'note'); end if;
  select * into existing from public.care_logs where plan_item_id = plan.id and due_on = due;
  if found then
    -- The answer already given is replaced; undo puts it back.
    update public.care_logs l set status = answer,
      done_at = case when answer = 'done' then coalesce(l.done_at, now()) else null end,
      note = case when new_note <> '' then new_note else l.note end,
      logged_at = now()
    where l.id = existing.id
    returning * into row;
    extra := jsonb_build_object('restore_status', existing.status);
  else
    insert into public.care_logs (pet_id, plan_item_id, title, due_on, due_time, status, done_at, note)
    values (plan.pet_id, plan.id, plan.title, due, plan.time_of_day, answer,
            case when answer = 'done' then now() end, new_note)
    returning * into row;
  end if;
  return agent_private.record(conn.id, 'log_care_done', p_key,
    jsonb_build_object('reminder', p_reminder, 'due_on', due, 'status', answer, 'note', new_note),
    'care_logs', row.id, extra, plan.title,
    jsonb_build_object('log', jsonb_build_object(
      'id', row.id, 'pet_id', row.pet_id, 'plan_item_id', row.plan_item_id, 'due_on', row.due_on,
      'status', row.status, 'done_at', row.done_at)));
end $$;

create or replace function public.agent_send_chat_message(p_channel text, p_body text, p_key text default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  conn public.ai_connections; replay jsonb; row public.chat_messages;
  body text := btrim(coalesce(p_body, ''));
begin
  conn := agent_private.require('chat.write', 'community.chat.send');
  replay := agent_private.replay(conn.id, p_key);
  if replay is not null then return replay; end if;
  perform agent_private.write_limits(conn.id, true);
  if char_length(body) not between 1 and 1000 then perform agent_private.fail('invalid_request', 'body'); end if;
  if p_channel is null
     or not exists (select 1 from public.chat_channels c where c.id = p_channel and c.kind = 'private')
     or not public.can_use('community.chat.private')
     or not community_private.chat_can_post(p_channel, true) then
    perform agent_private.fail('not_allowed', 'chat');
  end if;
  insert into public.chat_messages (channel_id, body) values (p_channel, body)
  returning * into row;
  return agent_private.record(conn.id, 'send_chat_message', p_key,
    jsonb_build_object('channel', p_channel, 'body', body),
    'chat_messages', row.id, '[]'::jsonb, body,
    jsonb_build_object('message', jsonb_build_object(
      'id', row.id, 'channel_id', row.channel_id, 'body', row.body, 'created_at', row.created_at)));
end $$;

-- ---------------------------------------------------------------------------
-- Privileges.
-- ---------------------------------------------------------------------------
revoke all on all functions in schema agent_private from public, anon, authenticated;
-- What the security invoker tools call as the signed-in account.
grant execute on function
  agent_private.claims(), agent_private.client_id(), agent_private.fail(text, text),
  agent_private.require(text, text), agent_private.write_limits(uuid, boolean),
  agent_private.replay(uuid, text), agent_private.trim_input(jsonb),
  agent_private.record(uuid, text, text, jsonb, text, uuid, jsonb, text, jsonb),
  agent_private.urgent(text), agent_private.urgent_line(), agent_private.check_pet(uuid),
  agent_private.connection_json(public.ai_connections)
  to authenticated, service_role;

revoke all on function public.agent_connect(text, text, text[]) from public, anon;
revoke all on function public.agent_set_scopes(uuid, text[]) from public, anon;
revoke all on function public.agent_revoke(uuid) from public, anon;
revoke all on function public.agent_my_connections() from public, anon;
revoke all on function public.agent_my_actions(integer) from public, anon;
revoke all on function public.agent_undo(uuid) from public, anon;
revoke all on function public.agent_list_pets() from public, anon;
revoke all on function public.agent_get_today(uuid) from public, anon;
revoke all on function public.agent_list_health_issues(uuid, boolean) from public, anon;
revoke all on function public.agent_search_chats() from public, anon;
revoke all on function public.agent_create_reminder(uuid, text, text, time, smallint[], date, text) from public, anon;
revoke all on function public.agent_schedule_health_event(uuid, text, text, timestamptz, text, text) from public, anon;
revoke all on function public.agent_report_health_issue(uuid, text, text, date, text, text, text) from public, anon;
revoke all on function public.agent_add_health_entry(uuid, text, uuid, text, numeric, text, text, timestamptz, text) from public, anon;
revoke all on function public.agent_log_care_done(uuid, date, text, text, text) from public, anon;
revoke all on function public.agent_send_chat_message(text, text, text) from public, anon;
grant execute on function
  public.agent_connect(text, text, text[]), public.agent_set_scopes(uuid, text[]), public.agent_revoke(uuid),
  public.agent_my_connections(), public.agent_my_actions(integer), public.agent_undo(uuid),
  public.agent_list_pets(), public.agent_get_today(uuid), public.agent_list_health_issues(uuid, boolean),
  public.agent_search_chats(),
  public.agent_create_reminder(uuid, text, text, time, smallint[], date, text),
  public.agent_schedule_health_event(uuid, text, text, timestamptz, text, text),
  public.agent_report_health_issue(uuid, text, text, date, text, text, text),
  public.agent_add_health_entry(uuid, text, uuid, text, numeric, text, text, timestamptz, text),
  public.agent_log_care_done(uuid, date, text, text, text),
  public.agent_send_chat_message(text, text, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- An AI client's token is a full session of the owner. Confine it to the
-- tools: PostgREST refuses every other path for it (tables, other
-- functions), and Storage refuses it every file. The tools themselves still
-- see the tables as the owner does (security invoker).
-- ---------------------------------------------------------------------------
create or replace function public.pgrst_pre_request()
returns void language plpgsql stable set search_path = '' as $$
declare claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
begin
  if nullif(btrim(claims ->> 'client_id'), '') is not null
     and coalesce(current_setting('request.path', true), '') not like '/rpc/agent\_%' then
    raise exception 'not_allowed' using errcode = 'P0001', hint = 'ai_tools_only';
  end if;
end $$;
revoke all on function public.pgrst_pre_request() from public;
grant execute on function public.pgrst_pre_request() to anon, authenticated, service_role;

do $$ begin
  if exists (select 1 from pg_roles where rolname = 'authenticator') then
    alter role authenticator set pgrst.db_pre_request = 'public.pgrst_pre_request';
    notify pgrst, 'reload config';
  end if;
end $$;

do $$ begin
  if to_regclass('storage.objects') is not null then
    drop policy if exists "No files for AI clients" on storage.objects;
    create policy "No files for AI clients" on storage.objects as restrictive
      for all to authenticated
      using ((select agent_private.client_id()) is null)
      with check ((select agent_private.client_id()) is null);
  end if;
end $$;

commit;
