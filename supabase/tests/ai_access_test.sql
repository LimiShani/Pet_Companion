\set ON_ERROR_STOP on
-- Disposable database only. AI access (0039_ai_access.sql): an AI client's
-- token (the client_id claim) acts as the owner, with the owner's rights
-- and the connection's scopes; every write is marked via_agent, logged and
-- undoable for a day; limits per connection; revoking stops it at once;
-- the capability switches the whole thing off. Running the migration
-- again changes nothing.
\i /tests/migrations/0039_ai_access.sql
begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('f1111111-1111-4111-8111-111111111111','hana@example.test','{"display_name":"Hana"}'),
 ('f2222222-2222-4222-8222-222222222222','omer@example.test','{"display_name":"Omer"}'),
 ('f3333333-3333-4333-8333-333333333333','tal@example.test','{"display_name":"Tal"}');
-- Everyone here is a beta tester (ai.connect is beta-only).
insert into public.access_group_members(group_id,user_id)
select 'acc35500-0000-4000-8000-000000000002', id from auth.users where email like '%@example.test' and id::text like 'f%'
on conflict do nothing;

-- The app's own token: a user, no client.
create function pg_temp.act_as(p uuid) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claim.sub',p::text,true);
 perform set_config('request.jwt.claims',json_build_object('sub',p,'role','authenticated')::text,true);
 perform set_config('role','authenticated',true);
end $$;
-- An AI client's token: the same user, with the client it came through.
create function pg_temp.act_as_agent(p uuid, client text) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claim.sub',p::text,true);
 perform set_config('request.jwt.claims',json_build_object('sub',p,'role','authenticated','client_id',client)::text,true);
 perform set_config('role','authenticated',true);
end $$;
create table pg_temp.ids(name text primary key, id text);
grant all on pg_temp.ids to authenticated;
create function pg_temp.id(n text) returns uuid language sql stable as $$ select id::uuid from pg_temp.ids where name=n $$;
grant execute on function pg_temp.id(text) to authenticated;

-- Privileges: nothing of agent_private is readable, the tools are for
-- signed-in accounts only.
do $$ begin
 assert not has_function_privilege('anon','public.agent_list_pets()','execute'), 'Signed-out callers cannot list pets';
 assert has_function_privilege('authenticated','public.agent_list_pets()','execute'), 'Signed-in accounts can';
 assert not has_table_privilege('authenticated','agent_private.ai_actions','select'), 'The audit table is private';
 assert not has_table_privilege('authenticated','public.ai_connections','insert'), 'Connections are written by the functions only';
 assert exists(select 1 from public.access_capabilities where id='ai.connect' and feature_id='access'), 'The capability exists';
 assert exists(select 1 from public.group_capability_rules where group_id='acc35500-0000-4000-8000-000000000002' and capability='ai.connect' and allowed), 'Beta testers have it';
 assert not exists(select 1 from public.group_capability_rules where group_id='acc35500-0000-4000-8000-000000000001' and capability='ai.connect'), 'Standard owners do not yet';
end $$;

-- Hana adds Kelly and invites Omer, who joins as a carer. Tal has Rex.
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
with r as (insert into public.pets(name, species, weight_kg) values ('Kelly','dog', 23.5) returning id)
insert into pg_temp.ids select 'kelly', id::text from r;
insert into pg_temp.ids select 'code', public.create_household_invite(
 (select id from public.households where owner_id='f1111111-1111-4111-8111-111111111111'))->>'code';
-- A reminder the app made: never "with AI".
with r as (insert into public.care_plan_items(pet_id, kind, title, time_of_day)
 values (pg_temp.id('kelly'), 'feeding', 'Breakfast', '08:00') returning id)
insert into pg_temp.ids select 'breakfast', id::text from r;
do $$ begin
 assert not (select via_agent from public.care_plan_items where id=pg_temp.id('breakfast')), 'The app''s rows are not with AI';
 assert public.agent_my_connections()='[]'::jsonb, 'No connections yet';
 assert public.agent_my_actions(10)='[]'::jsonb, 'No actions yet';
end $$;
reset role;
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
select public.accept_household_invite((select id from pg_temp.ids where name='code'));
reset role;
select pg_temp.act_as('f3333333-3333-4333-8333-333333333333');
with r as (insert into public.pets(name, species) values ('Rex','dog') returning id)
insert into pg_temp.ids select 'rex', id::text from r;
reset role;

-- An AI token without a connection gets nothing.
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$ begin
 begin
  perform public.agent_list_pets();
  raise exception 'Listed pets without a connection';
 exception when raise_exception then assert sqlerrm='no_connection', sqlerrm; end;
end $$;
reset role;

-- Hana connects Claude from the consent page (an app token).
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
do $$
declare conn jsonb;
begin
 conn := public.agent_connect(' claude ', ' Claude ', array['read','care.write','health.write']);
 assert conn->>'client_id'='claude' and conn->>'client_name'='Claude', 'Trimmed';
 assert conn->'scopes'='["read","care.write","health.write"]'::jsonb, 'The scopes chosen';
 assert conn->>'revoked_at' is null and conn->>'last_used_at' is null, 'Fresh';
 insert into pg_temp.ids values ('conn', conn->>'id');
 assert jsonb_array_length(public.agent_my_connections())=1, 'One connection';
 assert (select count(*) from public.ai_connections)=1, 'The owner reads it';
 begin
  perform public.agent_connect('x', 'X', array['read','everything']);
  raise exception 'Unknown scopes accepted';
 exception when raise_exception then assert sqlerrm='invalid_request', sqlerrm; end;
end $$;
reset role;

-- Claude, as Hana: reads, then every write.
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$
declare pets jsonb; today jsonb; r jsonb; again jsonb; n integer;
begin
 pets := public.agent_list_pets();
 assert jsonb_array_length(pets)=1 and pets->0->>'name'='Kelly' and pets->0->>'my_role'='owner', 'Kelly, owned';
 assert (pets->0->>'weight_kg')::numeric=23.5 and pets->0 ? 'breed' and pets->0 ? 'sex', 'The pet''s facts';
 assert (select last_used_at from public.ai_connections where id=pg_temp.id('conn')) is not null, 'Used now';

 today := public.agent_get_today(null);
 assert today->>'date'=current_date::text and jsonb_array_length(today->'pets')=1, 'Today for one pet';
 assert jsonb_array_length(today->'pets'->0->'reminders')=1 and today->'pets'->0->'reminders'->0->>'status'='due', 'Breakfast is due';

 -- A walk reminder.
 r := public.agent_create_reminder(pg_temp.id('kelly'), 'walk', ' Evening walk ', '18:30', array[1,2,3,4,5]::smallint[], null, 'k-walk');
 assert r->'reminder'->>'title'='Evening walk' and r->'reminder'->>'kind'='walk', 'Made';
 assert r ? 'action_id' and (r->>'undo_until')::timestamptz > now() + interval '23 hours', 'Undoable for a day';
 insert into pg_temp.ids values ('walk', r->'reminder'->>'id'), ('walk_action', r->>'action_id');
 assert (select via_agent from public.care_plan_items where id=pg_temp.id('walk')), 'With AI';
 assert (select owner_id from public.care_plan_items where id=pg_temp.id('walk'))='f1111111-1111-4111-8111-111111111111', 'Owned by Hana';
 assert (select days_of_week from public.care_plan_items where id=pg_temp.id('walk'))='{1,2,3,4,5}'::smallint[], 'Weekdays';
 -- The same key again: the same answer, no second row.
 again := public.agent_create_reminder(pg_temp.id('kelly'), 'walk', 'Evening walk', '18:30', array[1,2,3,4,5]::smallint[], null, 'k-walk');
 assert again=r, 'A repeated key answers the same';
 assert (select count(*) from public.care_plan_items where pet_id=pg_temp.id('kelly'))=2, 'and makes no second reminder';
 begin
  perform public.agent_create_reminder(pg_temp.id('kelly'), 'medication', 'Rimadyl', '08:00');
  raise exception 'A medicine reminder by AI';
 exception when raise_exception then assert sqlerrm='not_supported', sqlerrm; end;
 begin
  perform public.agent_create_reminder(pg_temp.id('kelly'), 'walk', '', '08:00');
  raise exception 'An empty title';
 exception when raise_exception then assert sqlerrm='invalid_request', sqlerrm; end;
 begin
  perform public.agent_create_reminder(pg_temp.id('kelly'), 'walk', 'Walk', '08:00', array[0,8]::smallint[]);
  raise exception 'Bad days';
 exception when raise_exception then assert sqlerrm='invalid_request', sqlerrm; end;

 -- A vet visit.
 r := public.agent_schedule_health_event(pg_temp.id('kelly'), 'checkup', 'Vet, yearly check', now() + interval '3 days', 'Bring the booklet', 'k-vet');
 assert r->'event'->>'kind'='checkup' and r->'event'->>'notes'='Bring the booklet', 'Scheduled';
 insert into pg_temp.ids values ('vet', r->'event'->>'id'), ('vet_action', r->>'action_id');
 assert (select via_agent from public.health_events where id=pg_temp.id('vet')), 'With AI';
 assert (select owner_id from public.health_events where id=pg_temp.id('vet'))='f1111111-1111-4111-8111-111111111111', 'Owned by Hana';
 begin
  perform public.agent_schedule_health_event(pg_temp.id('kelly'), 'medicine', 'Pill', now());
  raise exception 'A medicine record by AI';
 exception when raise_exception then assert sqlerrm='not_supported', sqlerrm; end;

 -- A problem, with a first entry that sounds urgent.
 r := public.agent_report_health_issue(pg_temp.id('kelly'), 'Limping', 'Right front leg', current_date - 1, 'Had a seizure this morning, then limped', 'less', 'k-limp');
 assert r->'issue'->>'title'='Limping' and r->'issue'->>'status'='open' and r->'issue'->>'body_area'='Right front leg', 'Followed';
 assert r->'entry' is not null and r->'entry'->>'category'='other' and r->'entry'->>'level'='less', 'With a first entry';
 assert (r->>'urgent_hint')::boolean and r->>'urgent_line' like 'For anything urgent%', 'A seizure is urgent';
 insert into pg_temp.ids values ('limp', r->'issue'->>'id'), ('limp_entry', r->'entry'->>'id'), ('limp_action', r->>'action_id');
 assert (select via_agent from public.health_issues where id=pg_temp.id('limp')), 'With AI';
 assert (select via_agent from public.health_observations where id=pg_temp.id('limp_entry')), 'The entry too';
 assert (select created_by from public.health_issues where id=pg_temp.id('limp'))='f1111111-1111-4111-8111-111111111111', 'Started by Hana';
 r := public.agent_report_health_issue(pg_temp.id('kelly'), 'Itchy ears', null, current_date, '', null, 'k-ears');
 assert r->'entry'='null'::jsonb and not (r->>'urgent_hint')::boolean, 'No note, no entry, nothing urgent';
 insert into pg_temp.ids values ('ears', r->'issue'->>'id');
 begin
  perform public.agent_report_health_issue(pg_temp.id('kelly'), repeat('x', 81));
  raise exception 'A long title';
 exception when raise_exception then assert sqlerrm='invalid_request' and sqlstate='P0001', sqlerrm; end;

 -- An entry on the problem, and one that is not.
 r := public.agent_add_health_entry(pg_temp.id('kelly'), 'mobility', pg_temp.id('limp'), 'usual', null, null, 'Walking fine now', now(), 'k-entry');
 assert r->'entry'->>'issue_id'=pg_temp.id('limp')::text and not (r->>'urgent_hint')::boolean, 'On the problem';
 insert into pg_temp.ids values ('entry2', r->'entry'->>'id'), ('entry2_action', r->>'action_id');
 r := public.agent_add_health_entry(pg_temp.id('kelly'), 'weight', null, null, 23.8, 'kg', '', now(), null);
 assert (r->'entry'->>'value')::numeric=23.8 and r->'entry'->>'unit'='kg', 'A weight';
 begin
  perform public.agent_add_health_entry(pg_temp.id('kelly'), 'mobility', gen_random_uuid(), 'usual');
  raise exception 'An entry on a problem that is not there';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
 begin
  perform public.agent_add_health_entry(pg_temp.id('kelly'), 'mobility', null, 'worse');
  raise exception 'An unknown level';
 exception when raise_exception then assert sqlerrm='invalid_request', sqlerrm; end;

 -- The problems, open ones first, with their last entries.
 r := public.agent_list_health_issues(pg_temp.id('kelly'), false);
 assert jsonb_array_length(r)=2, 'Two open problems';
 assert (select jsonb_array_length(x->'entries') from jsonb_array_elements(r) x where x->>'id'=pg_temp.id('limp')::text)=2, 'Two entries on the limp';

 -- Breakfast given.
 r := public.agent_log_care_done(pg_temp.id('breakfast'), current_date, 'done', '', 'k-bf');
 assert r->'log'->>'status'='done' and r->'log'->>'done_at' is not null, 'Logged';
 insert into pg_temp.ids values ('bf_log', r->'log'->>'id'), ('bf_action', r->>'action_id');
 assert (select via_agent from public.care_logs where id=pg_temp.id('bf_log')), 'With AI';
 assert (select logged_by from public.care_logs where id=pg_temp.id('bf_log'))='f1111111-1111-4111-8111-111111111111', 'Logged by Hana';
 today := public.agent_get_today(pg_temp.id('kelly'));
 assert (select x->>'status' from jsonb_array_elements(today->'pets'->0->'reminders') x where x->>'id'=pg_temp.id('breakfast')::text)='done', 'Today says done';
 assert jsonb_array_length(today->'pets'->0->'events')=1 and jsonb_array_length(today->'pets'->0->'open_issues')=2, 'Today lists the visit and the problems';
 -- Skipped instead: the same row changes, and undo would put "done" back.
 r := public.agent_log_care_done(pg_temp.id('breakfast'), current_date, 'skipped');
 assert r->'log'->>'id'=pg_temp.id('bf_log')::text and r->'log'->>'status'='skipped', 'One answer per day';
 insert into pg_temp.ids values ('skip_action', r->>'action_id');
 begin
  perform public.agent_log_care_done(pg_temp.id('breakfast'), current_date, 'maybe');
  raise exception 'A strange status';
 exception when raise_exception then assert sqlerrm='invalid_request', sqlerrm; end;

 -- Chat is not in the scopes.
 begin
  perform public.agent_send_chat_message('general', 'Hello');
  raise exception 'Sent chat without the scope';
 exception when raise_exception then assert sqlerrm='scope_missing' and sqlstate='P0001', sqlerrm; end;

 -- Every write is on the list for the app.
 select count(*) into n from jsonb_array_elements(public.agent_my_actions(50));
 assert n=8, 'Eight actions: ' || n;
 assert (public.agent_my_actions(50)->0->>'client_name')='Claude' and (public.agent_my_actions(50)->0) ? 'undo_until', 'With the client and the window';
end $$;
reset role;

-- Omer, a carer, connects ChatGPT and adds to Kelly; the rows belong to Hana.
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
select public.agent_connect('gpt', 'ChatGPT', array['read','care.write']);
reset role;
select pg_temp.act_as_agent('f2222222-2222-4222-8222-222222222222','gpt');
do $$
declare r jsonb;
begin
 assert (public.agent_list_pets()->0->>'my_role')='carer', 'Omer is a carer';
 r := public.agent_create_reminder(pg_temp.id('kelly'), 'grooming', 'Brush', '19:00');
 assert (select owner_id from public.care_plan_items where id=(r->'reminder'->>'id')::uuid)='f1111111-1111-4111-8111-111111111111', 'Owned by the pet''s owner';
 assert (select via_agent from public.care_plan_items where id=(r->'reminder'->>'id')::uuid), 'With AI';
 insert into pg_temp.ids values ('brush_action', r->>'action_id');
 begin
  perform public.agent_report_health_issue(pg_temp.id('kelly'), 'Cough');
  raise exception 'Wrote health without the scope';
 exception when raise_exception then assert sqlerrm='scope_missing', sqlerrm; end;
end $$;
reset role;

-- Tal is not in the household: Kelly is not there for Tal's assistant.
select pg_temp.act_as('f3333333-3333-4333-8333-333333333333');
select public.agent_connect('claude', 'Claude', array['read','care.write','health.write']);
reset role;
select pg_temp.act_as_agent('f3333333-3333-4333-8333-333333333333','claude');
do $$ begin
 assert jsonb_array_length(public.agent_list_pets())=1 and public.agent_list_pets()->0->>'name'='Rex', 'Only Rex';
 begin
  perform public.agent_create_reminder(pg_temp.id('kelly'), 'walk', 'Walk', '08:00');
  raise exception 'A reminder on someone else''s pet';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
 begin
  perform public.agent_add_health_entry(pg_temp.id('kelly'), 'mobility');
  raise exception 'An entry on someone else''s pet';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
 begin
  perform public.agent_log_care_done(pg_temp.id('breakfast'));
  raise exception 'A log on someone else''s reminder';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
 begin
  perform public.agent_get_today(pg_temp.id('kelly'));
  raise exception 'Someone else''s day';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
 begin
  perform public.agent_undo(pg_temp.id('walk_action'));
  raise exception 'Undid someone else''s action';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
 assert public.agent_list_health_issues(null, true)='[]'::jsonb, 'No problems of Rex, none of Kelly';
end $$;
reset role;

-- Undo: Hana from the app (no client), within the day.
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
do $$
declare r jsonb;
begin
 r := public.agent_undo(pg_temp.id('walk_action'));
 assert r->>'action_id'=pg_temp.id('walk_action')::text and r->>'undone_at' is not null, 'Undone';
 assert not exists(select 1 from public.care_plan_items where id=pg_temp.id('walk')), 'The walk is gone';
 begin
  perform public.agent_undo(pg_temp.id('walk_action'));
  raise exception 'Undone twice';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
 -- The problem and its first entry go together.
 perform public.agent_undo(pg_temp.id('limp_action'));
 assert not exists(select 1 from public.health_issues where id=pg_temp.id('limp')), 'The problem is gone';
 assert not exists(select 1 from public.health_observations where id=pg_temp.id('limp_entry')), 'and its first entry';
 assert exists(select 1 from public.health_observations where id=pg_temp.id('entry2') and issue_id is null), 'A later entry stays, unlinked';
 -- The replaced breakfast answer goes back to done.
 perform public.agent_undo(pg_temp.id('skip_action'));
 assert (select status from public.care_logs where id=pg_temp.id('bf_log'))='done', 'Done again';
 perform public.agent_undo(pg_temp.id('bf_action'));
 assert not exists(select 1 from public.care_logs where id=pg_temp.id('bf_log')), 'The log is gone';
 assert (select count(*) from jsonb_array_elements(public.agent_my_actions(50)) x where x->>'undone_at' is not null)=4, 'Four undone';
end $$;
reset role;
-- The undone walk's key again: made anew, not the old answer replayed.
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$
declare r jsonb;
begin
 r := public.agent_create_reminder(pg_temp.id('kelly'), 'walk', 'Evening walk', '18:30', array[1,2,3,4,5]::smallint[], null, 'k-walk');
 assert r->>'action_id'<>pg_temp.id('walk_action')::text, 'A new action';
 assert exists(select 1 from public.care_plan_items where id=(r->'reminder'->>'id')::uuid), 'A new reminder';
 perform public.agent_undo((r->>'action_id')::uuid);
end $$;
reset role;
-- A day later the visit cannot be undone; an edited reminder neither.
update agent_private.ai_actions set created_at = now() - interval '25 hours' where id=pg_temp.id('vet_action');
-- (The whole test is one transaction, so now() stands still: the edit's
-- updated_at equals the action's created_at unless the action is older.)
update agent_private.ai_actions set created_at = now() - interval '1 minute' where id=pg_temp.id('brush_action');
update public.care_plan_items set title='Brush gently'
 where id=(select target_id from agent_private.ai_actions where id=pg_temp.id('brush_action'));
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
do $$ begin
 begin
  perform public.agent_undo(pg_temp.id('vet_action'));
  raise exception 'Undid after a day';
 exception when raise_exception then assert sqlerrm='undo_expired', sqlerrm; end;
 assert exists(select 1 from public.health_events where id=pg_temp.id('vet')), 'The visit stays';
 -- Omer's action is not Hana's to undo, edited or not.
 begin
  perform public.agent_undo(pg_temp.id('brush_action'));
  raise exception 'Undid someone else''s action';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
end $$;
reset role;
-- Omer made it, but the app changed it since: left to the owner.
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
do $$ begin
 begin
  perform public.agent_undo(pg_temp.id('brush_action'));
  raise exception 'Undid an edited row';
 exception when raise_exception then assert sqlerrm='undo_expired', sqlerrm; end;
 assert exists(select 1 from public.care_plan_items where title='Brush gently'), 'The edited reminder stays';
end $$;
reset role;

-- Limits: the 61st call in ten minutes; the 21st chat message of a day.
update agent_private.ai_calls set calls=60 where connection_id=pg_temp.id('conn');
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$ begin
 begin
  perform public.agent_list_pets();
  raise exception 'A 61st call';
 exception when raise_exception then assert sqlerrm='rate_limited', sqlerrm; end;
end $$;
reset role;
update agent_private.ai_calls set calls=0 where connection_id=pg_temp.id('conn');

-- Revoked: the token stops at once; connecting again brings it back.
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
select public.agent_revoke(pg_temp.id('conn'));
reset role;
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$ begin
 begin
  perform public.agent_list_pets();
  raise exception 'A revoked connection worked';
 exception when raise_exception then assert sqlerrm='revoked', sqlerrm; end;
end $$;
reset role;
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
do $$
declare conn jsonb;
begin
 assert (public.agent_my_connections()->0->>'revoked_at') is not null, 'Shown as revoked';
 conn := public.agent_connect('claude', 'Claude', array['read','care.write','health.write']);
 assert conn->>'id'=pg_temp.id('conn')::text and conn->>'revoked_at' is null, 'The same connection, live again';
 conn := public.agent_set_scopes(pg_temp.id('conn'), array['read','care.write','health.write','chat.write']);
 assert conn->'scopes' ? 'chat.write', 'Chat allowed now';
 begin
  perform public.agent_set_scopes(gen_random_uuid(), array['read']);
  raise exception 'Scopes on a connection that is not there';
 exception when raise_exception then assert sqlerrm='not_found', sqlerrm; end;
end $$;
-- The AI token cannot manage connections: no wider scopes, no revoking
-- or re-connecting, no list of the owner's other clients.
reset role;
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$ begin
 begin
  perform public.agent_set_scopes(pg_temp.id('conn'), array['read','care.write','health.write','chat.write']);
  raise exception 'An AI widened its own scopes';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 begin
  perform public.agent_connect('other', 'Other', array['read']);
  raise exception 'An AI connected another client';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 begin
  perform public.agent_revoke(pg_temp.id('conn'));
  raise exception 'An AI managed its connection';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 assert public.agent_my_connections()='[]'::jsonb, 'No list of connections for an AI';
 -- Outside the tools, PostgREST refuses the token.
 perform set_config('request.path', '/rpc/agent_list_pets', true);
 perform public.pgrst_pre_request();
 begin
  perform set_config('request.path', '/health_documents', true);
  perform public.pgrst_pre_request();
  raise exception 'An AI token read a table directly';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 begin
  perform set_config('request.path', '/rpc/delete_my_account', true);
  perform public.pgrst_pre_request();
  raise exception 'An AI token called an app function';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 perform set_config('request.path', '', true);
end $$;
reset role;
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
do $$ begin
 perform set_config('request.path', '/health_documents', true);
 perform public.pgrst_pre_request();
 perform set_config('request.path', '', true);
 assert exists(select 1 from pg_policies where schemaname='storage' and tablename='objects'
   and policyname='No files for AI clients' and permissive='RESTRICTIVE'), 'Files are closed to AI tokens';
end $$;
reset role;
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
-- Hana opens a chat with Omer (the app), who accepts.
insert into pg_temp.ids values ('chat', public.create_private_chat(array['f2222222-2222-4222-8222-222222222222']::uuid[], ''));
reset role;
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
select public.answer_chat_invitation((select id from pg_temp.ids where name='chat'), true);
reset role;

-- Chat with AI: private chats only, marked, counted.
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$
declare r jsonb; chats jsonb;
begin
 chats := public.agent_search_chats();
 assert jsonb_array_length(chats)=1 and chats->0->>'id'=(select id from pg_temp.ids where name='chat'), 'The chat with Omer';
 assert chats->0->>'name'='Omer' and chats->0->'members' @> '["Hana","Omer"]'::jsonb, 'Named after the other person';
 begin
  perform public.agent_send_chat_message('general', 'Hello everyone');
  raise exception 'Posted in a topic room';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 begin
  perform public.agent_send_chat_message(gen_random_uuid()::text, 'Hello');
  raise exception 'Posted in a chat that is not there';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 r := public.agent_send_chat_message((select id from pg_temp.ids where name='chat'), ' Kelly had her walk ', 'k-msg');
 assert r->'message'->>'body'='Kelly had her walk', 'Sent';
 assert (select via_agent from public.chat_messages where id=(r->'message'->>'id')::uuid), 'With AI';
 assert (select author_id from public.chat_messages where id=(r->'message'->>'id')::uuid)='f1111111-1111-4111-8111-111111111111', 'As Hana';
 assert (public.agent_search_chats()->0->>'last_message_at') is not null, 'The chat moved';
 begin
  perform public.agent_send_chat_message((select id from pg_temp.ids where name='chat'), repeat('x', 1001));
  raise exception 'A long message';
 exception when raise_exception then assert sqlerrm='invalid_request', sqlerrm; end;
end $$;
reset role;
-- Nineteen more today, then no more.
insert into agent_private.ai_actions(connection_id, user_id, tool, summary)
select pg_temp.id('conn'), 'f1111111-1111-4111-8111-111111111111', 'send_chat_message', 'x' from generate_series(1, 19);
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$ begin
 begin
  perform public.agent_send_chat_message((select id from pg_temp.ids where name='chat'), 'One more');
  raise exception 'A 21st message of the day';
 exception when raise_exception then assert sqlerrm='rate_limited', sqlerrm; end;
 -- Other writes still go.
 perform public.agent_add_health_entry(pg_temp.id('kelly'), 'energy', null, 'more');
end $$;
reset role;

-- Omer reads Hana's message with the badge; the app's own message is plain.
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
insert into public.chat_messages(channel_id, body) values ((select id from pg_temp.ids where name='chat'), 'Great');
do $$ begin
 assert (select count(*) from public.chat_messages where channel_id=(select id from pg_temp.ids where name='chat') and via_agent)=1, 'One message with AI';
 assert (select count(*) from public.chat_messages where channel_id=(select id from pg_temp.ids where name='chat') and not via_agent and system is null)=1, 'One plain';
end $$;
reset role;

-- The capability off: nothing works, not even connecting.
delete from public.group_capability_rules where capability='ai.connect';
select pg_temp.act_as_agent('f1111111-1111-4111-8111-111111111111','claude');
do $$ begin
 begin
  perform public.agent_list_pets();
  raise exception 'Worked without ai.connect';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
end $$;
reset role;
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
do $$ begin
 begin
  perform public.agent_connect('other', 'Other', array['read']);
  raise exception 'Connected without ai.connect';
 exception when raise_exception then assert sqlerrm='not_allowed', sqlerrm; end;
 assert jsonb_array_length(public.agent_my_connections())=1, 'Still listed, so it can be revoked';
end $$;
reset role;

-- Running the migration again changed nothing (it ran once at the top of
-- this file, after the full set).
do $$ begin
 assert (select count(*) from pg_trigger where tgname='z_agent_via' and not tgisinternal)=6, 'One via_agent trigger per table';
 assert (select count(*) from agent_private.urgent_terms) > 40, 'The urgent words are there';
end $$;
rollback;
