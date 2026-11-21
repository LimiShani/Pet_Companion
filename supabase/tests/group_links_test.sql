\set ON_ERROR_STOP on
-- Disposable database only. Group links (0042_group_links.sql): only an
-- ad's author sets its link and only invite links pass; only the author
-- and those who answered can read it; a
-- household's owner sets its link and every member reads it.

-- Running the migration again changes nothing.
\i /tests/migrations/0042_group_links.sql

begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('f1111111-1111-4111-8111-111111111111','gl-author@example.test','{"display_name":"Ron"}'),
 ('f2222222-2222-4222-8222-222222222222','gl-goer@example.test','{"display_name":"Shira"}'),
 ('f3333333-3333-4333-8333-333333333333','gl-stranger@example.test','{"display_name":"Dana"}');

create function pg_temp.act_as(p uuid) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claim.sub',p::text,true);
 perform set_config('role','authenticated',true);
end $$;
create function pg_temp.refused(statement text, code text, why text default '')
returns void language plpgsql as $$
begin
 execute statement;
 raise exception 'Accepted, expected a refusal: % (%)', why, statement;
exception when others then
 if sqlerrm like 'Accepted, expected a refusal%' then raise; end if;
 if sqlstate <> code then
  raise exception 'Expected % for "%" (%), got % %', code, statement, why, sqlstate, sqlerrm;
 end if;
end $$;
create table pg_temp.ids(name text primary key, id text);
grant all on pg_temp.ids to authenticated;

-- ---------------------------------------------------------------------------
-- The rule.
-- ---------------------------------------------------------------------------
do $$ begin
 assert community_private.valid_group_link('https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1');
 assert community_private.valid_group_link('https://t.me/+AbCdEfGh_12345');
 assert community_private.valid_group_link('https://t.me/joinchat/AbCdEfGh12345');
 assert not community_private.valid_group_link('http://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1');
 assert not community_private.valid_group_link('https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1?x=1');
 assert not community_private.valid_group_link('https://evil.example/chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1');
 assert not community_private.valid_group_link('https://wa.me/972501234567');
 assert not community_private.valid_group_link('https://t.me/somechannel');
 assert not community_private.valid_group_link('javascript:alert(1)');
end $$;

-- ---------------------------------------------------------------------------
-- Meetups.
-- ---------------------------------------------------------------------------
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
insert into pg_temp.ids select 'ad', public.meetup_save(null, jsonb_build_object(
  'kind','play','locality_code','tel-aviv-yafo','place_text','Yarkon Park, by the boats',
  'starts_at', now() + interval '1 day', 'ends_at', now() + interval '1 day 2 hours'))::text;

select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
select public.meetup_answer((select id::uuid from pg_temp.ids where name='ad'));

-- Only the author sets it; only an invite link passes; nobody writes the
-- table directly.
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
select pg_temp.refused(format('select public.meetup_set_group_link(%L, %L)',
  (select id from pg_temp.ids where name='ad'), 'https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1'),
  'P0002', 'someone who answered is not the author');
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
select pg_temp.refused(format('select public.meetup_set_group_link(%L, %L)',
  (select id from pg_temp.ids where name='ad'), 'https://evil.example/join'),
  '23514', 'not an invite link');
select pg_temp.refused(format('insert into public.community_meetup_group_links(meetup_id,url) values (%L,%L)',
  (select id from pg_temp.ids where name='ad'), 'https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1'),
  '42501', 'the table is written only by the function');
select public.meetup_set_group_link((select id::uuid from pg_temp.ids where name='ad'),
  '  https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1  ');

-- The author and the one who answered read it; a stranger sees the ad
-- but not its link.
do $$ begin
 assert (select url from public.community_meetup_group_links
         where meetup_id = (select id::uuid from pg_temp.ids where name='ad'))
        = 'https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1', 'the author reads the link, trimmed';
end $$;
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
do $$ begin
 assert (select url from public.community_meetup_group_links
         where meetup_id = (select id::uuid from pg_temp.ids where name='ad'))
        = 'https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1', 'who answered reads the link';
end $$;
select pg_temp.act_as('f3333333-3333-4333-8333-333333333333');
do $$ begin
 assert (select count(*) from public.community_meetup_board
         where id = (select id::uuid from pg_temp.ids where name='ad')) = 1, 'the stranger sees the open ad';
 assert (select count(*) from public.community_meetup_group_links) = 0, 'but not its link';
end $$;

-- An empty link removes it.
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
select public.meetup_set_group_link((select id::uuid from pg_temp.ids where name='ad'), '');
do $$ begin
 assert (select count(*) from public.community_meetup_group_links) = 0, 'removed';
end $$;

-- ---------------------------------------------------------------------------
-- Households.
-- ---------------------------------------------------------------------------
reset role;
insert into pg_temp.ids select 'home', id::text from public.households
 where owner_id = 'f1111111-1111-4111-8111-111111111111';
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
insert into pg_temp.ids select 'code', public.create_household_invite((select id::uuid from pg_temp.ids where name='home'))->>'code';
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
select public.accept_household_invite((select id from pg_temp.ids where name='code'));

-- A carer cannot set it; the owner can, with an invite link only.
select pg_temp.refused(format('select public.household_set_group_link(%L, %L)',
  (select id from pg_temp.ids where name='home'), 'https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1'),
  '42501', 'a carer is not the owner');
select pg_temp.refused(format('update public.households set group_link = %L where id = %L',
  'https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1', (select id from pg_temp.ids where name='home')),
  '42501', 'households are written only by the functions');
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
select pg_temp.refused(format('select public.household_set_group_link(%L, %L)',
  (select id from pg_temp.ids where name='home'), 'https://example.com/group'),
  '23514', 'not an invite link');
select public.household_set_group_link((select id::uuid from pg_temp.ids where name='home'),
  'https://t.me/+AbCdEfGh_12345');

-- Every member reads it; someone outside the household does not see the
-- household at all.
select pg_temp.act_as('f2222222-2222-4222-8222-222222222222');
do $$ begin
 assert (select group_link from public.households
         where id = (select id::uuid from pg_temp.ids where name='home')) = 'https://t.me/+AbCdEfGh_12345',
  'the carer reads the link';
end $$;
select pg_temp.act_as('f3333333-3333-4333-8333-333333333333');
do $$ begin
 assert (select count(*) from public.households
         where id = (select id::uuid from pg_temp.ids where name='home')) = 0, 'a stranger sees nothing';
end $$;
select pg_temp.act_as('f1111111-1111-4111-8111-111111111111');
select public.household_set_group_link((select id::uuid from pg_temp.ids where name='home'), null);
do $$ begin
 assert (select group_link from public.households
         where id = (select id::uuid from pg_temp.ids where name='home')) is null, 'removed';
end $$;

rollback;
\echo 'Group link tests passed.'
