\set ON_ERROR_STOP on
-- Disposable database only. A phone that registers a Firebase Installation
-- ID replaces the same account's older FCM tokens on the same platform, and
-- nothing else (0045_push_installation_ids.sql).
begin;
insert into auth.users(id,email) values
 ('c1111111-1111-4111-8111-111111111111','owner@example.test'),
 ('c2222222-2222-4222-8222-222222222222','other@example.test');

create function pg_temp.act_as(p uuid) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claim.sub',p::text,true);
 perform set_config('role','authenticated',true);
end $$;

-- Before the update: older tokens (they carry a colon).
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
select public.register_push_device('ownerphone:APA91bOldAndroidToken', 'android', 'he');
select public.register_push_device('owneripad:APA91bOldIosToken', 'ios', 'he');
select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
select public.register_push_device('otherphone:APA91bOtherToken', 'android', 'en');
reset role;
do $$ begin
 assert (select count(*) from public.push_devices)=3, 'Three older tokens are registered';
end $$;

-- The owner's Android phone updates and registers its installation ID.
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
select public.register_push_device('cK3mP9xQ2rT7vW1yZ4aB6d', 'android', 'he');
reset role;
do $$ begin
 assert exists(select 1 from public.push_devices where token='cK3mP9xQ2rT7vW1yZ4aB6d'
   and user_id='c1111111-1111-4111-8111-111111111111' and platform='android'),
  'The installation ID is registered';
 assert not exists(select 1 from public.push_devices where token='ownerphone:APA91bOldAndroidToken'),
  'The same account''s older Android token is gone, so the phone is not sent everything twice';
 assert exists(select 1 from public.push_devices where token='owneripad:APA91bOldIosToken'),
  'An older token on the other platform stays';
 assert exists(select 1 from public.push_devices where token='otherphone:APA91bOtherToken'),
  'Another account''s token stays';
end $$;

-- Registering the same ID again, or an older token, removes nothing else.
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
select public.register_push_device('cK3mP9xQ2rT7vW1yZ4aB6d', 'android', 'en');
select public.register_push_device('secondphone:APA91bNotUpdatedYet', 'android', 'he');
reset role;
do $$ begin
 assert (select language from public.push_devices where token='cK3mP9xQ2rT7vW1yZ4aB6d')='en',
  'Registering again updates the language';
 assert (select count(*) from public.push_devices where user_id='c1111111-1111-4111-8111-111111111111')=3,
  'An older token registering does not remove the installation ID';
end $$;

rollback;
\echo 'Push installation ID tests passed.'
