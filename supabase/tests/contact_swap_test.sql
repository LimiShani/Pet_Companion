\set ON_ERROR_STOP on
-- Disposable database only. Continue on WhatsApp (0043_contact_swap.sql):
-- nobody's number is shown before both agreed; only the two people of a
-- direct chat take part; a block, a decline and the daily limit stop it;
-- either one can stop sharing; nobody reads the numbers directly.

-- Running the migration again changes nothing.
\i /tests/migrations/0043_contact_swap.sql

begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('c1111111-1111-4111-8111-111111111111','cs-ron@example.test','{"display_name":"Ron"}'),
 ('c2222222-2222-4222-8222-222222222222','cs-maya@example.test','{"display_name":"Maya"}'),
 ('c3333333-3333-4333-8333-333333333333','cs-dana@example.test','{"display_name":"Dana"}');

create function pg_temp.act_as(p uuid) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claim.sub',p::text,true);
 perform set_config('role','authenticated',true);
end $$;
create function pg_temp.refused(statement text, code text, words text default null, why text default '')
returns void language plpgsql as $$
begin
 execute statement;
 raise exception 'Accepted, expected a refusal: % (%)', why, statement;
exception when others then
 if sqlerrm like 'Accepted, expected a refusal%' then raise; end if;
 if sqlstate <> code or (words is not null and position(words in sqlerrm) = 0) then
  raise exception 'Expected % % for "%" (%), got % %', code, coalesce(words,''), statement, why, sqlstate, sqlerrm;
 end if;
end $$;
create table pg_temp.ids(name text primary key, id text);
grant all on pg_temp.ids to authenticated;

-- Ron and Maya's direct chat (Maya joins), and a group of three.
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
insert into pg_temp.ids select 'direct', public.create_private_chat(array['c2222222-2222-4222-8222-222222222222']::uuid[]);
insert into pg_temp.ids select 'group', public.create_private_chat(
  array['c2222222-2222-4222-8222-222222222222','c3333333-3333-4333-8333-333333333333']::uuid[], 'Morning walks');

-- Before Maya joined, there is nobody to swap with.
select pg_temp.refused(format('select public.contact_swap_request(%L, %L)',
  (select id from pg_temp.ids where name='direct'), '+972501111111'), '42501', 'not_direct', 'Maya has not joined');
select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
select public.answer_chat_invitation((select id from pg_temp.ids where name='direct'), true);
select public.answer_chat_invitation((select id from pg_temp.ids where name='group'), true);

-- Only a direct chat, only its two people, only a real number.
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
select pg_temp.refused(format('select public.contact_swap_request(%L, %L)',
  (select id from pg_temp.ids where name='group'), '+972501111111'), '42501', 'not_direct', 'a group chat');
select pg_temp.refused(format('select public.contact_swap_request(%L, %L)',
  (select id from pg_temp.ids where name='direct'), '050-1111111'), '23514', 'invalid_phone', 'not E.164');
select pg_temp.act_as('c3333333-3333-4333-8333-333333333333');
select pg_temp.refused(format('select public.contact_swap_request(%L, %L)',
  (select id from pg_temp.ids where name='direct'), '+972503333333'), '42501', 'not_direct', 'Dana is not in it');

-- Ron asks. Nobody sees a number yet; Dana does not even see the request.
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
do $$ begin
 assert public.contact_swap_request((select id from pg_temp.ids where name='direct'), ' +972501111111 ') = 'pending';
 assert public.contact_swap_phone((select id from pg_temp.ids where name='direct')) is null, 'Ron sees no number yet';
end $$;
select pg_temp.refused('select * from community_private.contact_phones', '42501', null, 'the numbers are never read directly');
select pg_temp.refused(format('update public.chat_contact_swaps set status = %L', 'accepted'),
  '42501', null, 'the table is written only by the functions');
-- Ron cannot answer his own request.
select pg_temp.refused(format('select public.contact_swap_answer(%L, true, %L)',
  (select id from pg_temp.ids where name='direct'), '+972501111111'), 'P0002', 'no_request', 'his own request');

select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
do $$ begin
 assert (select status from public.chat_contact_swaps where channel_id = (select id from pg_temp.ids where name='direct')) = 'pending',
  'Maya sees the request';
 assert public.contact_swap_phone((select id from pg_temp.ids where name='direct')) is null, 'and no number before agreeing';
end $$;
select pg_temp.act_as('c3333333-3333-4333-8333-333333333333');
do $$ begin
 assert (select count(*) from public.chat_contact_swaps) = 0, 'Dana sees nothing';
end $$;

-- Maya says not now: Ron sees no number and cannot ask again for 30 days.
select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
do $$ begin
 assert public.contact_swap_answer((select id from pg_temp.ids where name='direct'), false) = 'declined';
end $$;
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
do $$ begin
 assert public.contact_swap_phone((select id from pg_temp.ids where name='direct')) is null;
end $$;
select pg_temp.refused(format('select public.contact_swap_request(%L, %L)',
  (select id from pg_temp.ids where name='direct'), '+972501111111'), 'P0001', 'declined_recently', 'asked again at once');

-- Later, Maya asks herself; Ron says yes, and each sees the other's number.
select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
do $$ begin
 assert public.contact_swap_request((select id from pg_temp.ids where name='direct'), '+972502222222') = 'pending';
end $$;
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
select pg_temp.refused(format('select public.contact_swap_answer(%L, true, %L)',
  (select id from pg_temp.ids where name='direct'), 'nope'), '23514', 'invalid_phone', 'a yes needs a number');
do $$ begin
 assert public.contact_swap_answer((select id from pg_temp.ids where name='direct'), true, '+972501111111') = 'accepted';
 assert public.contact_swap_phone((select id from pg_temp.ids where name='direct')) = '+972502222222', 'Ron gets Maya''s number';
end $$;
select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
do $$ begin
 assert public.contact_swap_phone((select id from pg_temp.ids where name='direct')) = '+972501111111', 'Maya gets Ron''s number';
end $$;

-- A block hides the numbers.
reset role;
insert into public.user_blocks(blocker_id, blocked_id) values
 ('c1111111-1111-4111-8111-111111111111','c2222222-2222-4222-8222-222222222222');
select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
select pg_temp.refused(format('select public.contact_swap_phone(%L)',
  (select id from pg_temp.ids where name='direct')), '42501', 'chat_closed', 'blocked');
reset role;
delete from public.user_blocks where blocker_id = 'c1111111-1111-4111-8111-111111111111';

-- Either one stops sharing: no number for either.
select pg_temp.act_as('c2222222-2222-4222-8222-222222222222');
select public.contact_swap_cancel((select id from pg_temp.ids where name='direct'));
do $$ begin
 assert public.contact_swap_phone((select id from pg_temp.ids where name='direct')) is null, 'stopped';
end $$;
select pg_temp.act_as('c1111111-1111-4111-8111-111111111111');
do $$ begin
 assert public.contact_swap_phone((select id from pg_temp.ids where name='direct')) is null, 'stopped for both';
end $$;

-- Five requests a day at most (in five different chats).
reset role;
insert into pg_temp.ids values ('n', '0');
do $$ declare i int; uid uuid; begin
 for i in 1..6 loop
  uid := ('d000000' || i || '-0000-4000-8000-000000000000')::uuid;
  insert into auth.users(id,email,raw_user_meta_data) values (uid, 'cs-friend' || i || '@example.test', '{"display_name":"Friend"}');
 end loop;
end $$;
select pg_temp.act_as('c3333333-3333-4333-8333-333333333333');
do $$ declare i int; chat text; begin
 for i in 1..6 loop
  perform set_config('request.jwt.claim.sub','c3333333-3333-4333-8333-333333333333',true);
  chat := public.create_private_chat(array[('d000000' || i || '-0000-4000-8000-000000000000')::uuid]);
  insert into pg_temp.ids values ('friend' || i, chat);
  perform set_config('request.jwt.claim.sub','d000000' || i || '-0000-4000-8000-000000000000',true);
  perform public.answer_chat_invitation(chat, true);
 end loop;
 perform set_config('request.jwt.claim.sub','c3333333-3333-4333-8333-333333333333',true);
 for i in 1..5 loop
  perform public.contact_swap_request((select id from pg_temp.ids where name='friend' || i), '+972503333333');
 end loop;
end $$;
select pg_temp.refused(format('select public.contact_swap_request(%L, %L)',
  (select id from pg_temp.ids where name='friend6'), '+972503333333'), 'P0001', 'rate_limited', 'a sixth request today');

rollback;
\echo 'Contact swap tests passed.'
