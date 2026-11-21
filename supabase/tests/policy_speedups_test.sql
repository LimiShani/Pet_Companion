\set ON_ERROR_STOP on
-- Disposable database only. 0044_policy_speedups.sql: the advisor's
-- performance findings are gone, and nobody can see or change more, or
-- less, than before. (The feature suites that run after this file test
-- the same tables' rules in depth.)

-- Running the migration again changes nothing.
\i /tests/migrations/0044_policy_speedups.sql

-- No policy on these tables calls auth.uid() once per row any more.
do $$ declare bare text; begin
 select string_agg(tablename || ' / ' || policyname, ', ') into bare
 from pg_policies
 where schemaname = 'public'
   and tablename in ('profiles','community_posts','community_post_likes','community_comments',
                     'community_reports','chat_messages','storage_cleanup_jobs','vets','coupon_offers')
   and replace(coalesce(qual, '') || coalesce(with_check, ''), '( SELECT auth.uid() AS uid)', '') like '%auth.uid()%';
 assert bare is null, 'auth.uid() still per row in: ' || bare;
end $$;

-- One permissive read policy for signed-in members on each merged table.
do $$ declare t text; n int; begin
 foreach t in array array['profiles','vets','coupon_offers'] loop
  select count(*) into n from pg_policies
  where schemaname = 'public' and tablename = t and permissive = 'PERMISSIVE'
    and cmd in ('SELECT','ALL')
    and (roles @> array['authenticated']::name[] or roles @> array['public']::name[]);
  assert n = 1, t || ' has ' || n || ' permissive read policies';
 end loop;
end $$;

-- The foreign keys to a person have their indexes.
do $$ declare missing text; begin
 select string_agg(i, ', ') into missing from unnest(array[
  'care_plan_items_owner_id_idx','health_documents_owner_id_idx','health_events_owner_id_idx',
  'health_observations_owner_id_idx','health_observations_logged_by_idx','medications_owner_id_idx',
  'pet_care_settings_owner_id_idx','pet_first_days_owner_id_idx','care_logs_logged_by_idx',
  'household_members_invited_by_idx','household_invites_accepted_by_idx',
  'chat_channel_members_invited_by_idx','chat_channels_created_by_idx','push_outbox_actor_id_idx',
  'community_meetups_pet_id_idx']) as i
 where to_regclass('public.' || i) is null;
 assert missing is null, 'missing indexes: ' || missing;
end $$;

begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('b1111111-1111-4111-8111-111111111111','ps-ana@example.test','{"display_name":"Ana"}'),
 ('b2222222-2222-4222-8222-222222222222','ps-ben@example.test','{"display_name":"Ben"}');

create function pg_temp.act_as(p uuid) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claim.sub',p::text,true);
 perform set_config('role','authenticated',true);
end $$;
create table pg_temp.ids(name text primary key, id uuid);
grant all on pg_temp.ids to authenticated;

-- Profiles: every member reads every profile; each changes only their own.
select pg_temp.act_as('b2222222-2222-4222-8222-222222222222');
do $$ begin
 assert (select count(*) from public.profiles where id in
   ('b1111111-1111-4111-8111-111111111111','b2222222-2222-4222-8222-222222222222')) = 2, 'members read profiles';
 update public.profiles set display_name = 'Benny' where id = 'b2222222-2222-4222-8222-222222222222';
 assert found, 'Ben changes his own profile';
 update public.profiles set display_name = 'Nope' where id = 'b1111111-1111-4111-8111-111111111111';
 assert not found, 'Ben cannot change Ana''s profile';
end $$;

-- Vets: the owner adds, reads, changes and deletes; another member does
-- none of it (they share no household).
select pg_temp.act_as('b1111111-1111-4111-8111-111111111111');
with v as (insert into public.vets(name) values ('Dr. Paws') returning id)
insert into pg_temp.ids select 'vet', id from v;
do $$ begin
 assert (select count(*) from public.vets where id = (select id from pg_temp.ids where name = 'vet')) = 1, 'Ana reads her vet';
 update public.vets set phone = '03-5550142' where id = (select id from pg_temp.ids where name = 'vet');
 assert found, 'Ana changes her vet';
end $$;
select pg_temp.act_as('b2222222-2222-4222-8222-222222222222');
do $$ begin
 assert (select count(*) from public.vets where id = (select id from pg_temp.ids where name = 'vet')) = 0, 'Ben does not see Ana''s vet';
 update public.vets set name = 'Hacked' where id = (select id from pg_temp.ids where name = 'vet');
 assert not found, 'Ben cannot change Ana''s vet';
 delete from public.vets where id = (select id from pg_temp.ids where name = 'vet');
 assert not found, 'Ben cannot delete Ana''s vet';
 begin
  insert into public.vets(owner_id, name) values ('b1111111-1111-4111-8111-111111111111', 'Planted');
  raise exception 'Ben added a vet in Ana''s name';
 exception when insufficient_privilege then null;
 end;
end $$;
select pg_temp.act_as('b1111111-1111-4111-8111-111111111111');
do $$ begin
 delete from public.vets where id = (select id from pg_temp.ids where name = 'vet');
 assert found, 'Ana deletes her vet';
end $$;

rollback;
\echo 'Policy speed-up tests passed.'
