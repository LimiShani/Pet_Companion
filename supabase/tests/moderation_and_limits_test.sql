\set ON_ERROR_STOP on
-- Disposable database only. What members may write on their own posts,
-- comments and messages, the feed's small photo, the text lengths and the
-- number swap's clean-up (0047_moderation_and_limits.sql).

-- Running the migration again changes nothing.
\i /tests/migrations/0047_moderation_and_limits.sql

begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('ad111111-1111-4111-8111-111111111111','ml-ana@example.test','{"display_name":"Ana"}'),
 ('ad222222-2222-4222-8222-222222222222','ml-ben@example.test','{"display_name":"Ben"}'),
 ('ad333333-3333-4333-8333-333333333333','ml-cat@example.test','{"display_name":"Cat"}'),
 ('ad444444-4444-4444-8444-444444444444','ml-dov@example.test','{"display_name":"Dov"}');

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

-- ---------------------------------------------------------------------------
-- Ana writes a post, a comment and a message, as the app does.
-- ---------------------------------------------------------------------------
select pg_temp.act_as('ad111111-1111-4111-8111-111111111111');
insert into public.community_posts(id, author_id, pet_name, body, photo_path, thumb_path, kind, audience) values
 ('ae000000-0000-4000-8000-000000000001', auth.uid(), 'Kelly', 'Hello', auth.uid() || '/a.jpg', auth.uid() || '/a_small.jpg', 'question', 'dog');
insert into public.community_comments(id, post_id, author_id, body) values
 ('ae000000-0000-4000-8000-000000000002', 'ae000000-0000-4000-8000-000000000001', auth.uid(), 'A comment');
insert into public.chat_messages(id, channel_id, author_id, body) values
 ('ae000000-0000-4000-8000-000000000003', 'general', auth.uid(), 'A message');
do $$ begin
 assert (select thumb_path from public.community_feed where id = 'ae000000-0000-4000-8000-000000000001') = auth.uid() || '/a_small.jpg',
  'the feed carries the small photo';
end $$;

-- What the app changes still works.
update public.community_posts set body = 'Hello again', kind = 'question', place_name = null
 where id = 'ae000000-0000-4000-8000-000000000001';
update public.community_posts set helpful_comment_id = 'ae000000-0000-4000-8000-000000000002'
 where id = 'ae000000-0000-4000-8000-000000000001';
do $$ begin
 assert (select body = 'Hello again' and edited_at is not null and helpful_comment_id is not null
         from public.community_posts where id = 'ae000000-0000-4000-8000-000000000001'), 'an edit is stored';
end $$;

-- Three reports hide each of them.
reset role;
insert into public.community_reports(post_id, reporter_id, reason)
 select 'ae000000-0000-4000-8000-000000000001', u::uuid, 'spam' from unnest(array[
  'ad222222-2222-4222-8222-222222222222','ad333333-3333-4333-8333-333333333333','ad444444-4444-4444-8444-444444444444']) u;
update public.community_posts set hidden_at = now() where id = 'ae000000-0000-4000-8000-000000000001';
update public.community_comments set hidden_at = now() where id = 'ae000000-0000-4000-8000-000000000002';
update public.chat_messages set hidden_at = now() where id = 'ae000000-0000-4000-8000-000000000003';

-- Ana cannot show them again, nor hide them from later reports.
select pg_temp.act_as('ad111111-1111-4111-8111-111111111111');
do $$ declare t text; begin
 foreach t in array array['community_posts','community_comments','chat_messages'] loop
  perform pg_temp.refused(format('update public.%I set hidden_at = null where author_id = auth.uid()', t), '42501', null, t || ': unhide');
  perform pg_temp.refused(format('update public.%I set moderated_at = %L where author_id = auth.uid()', t, '2099-01-01'), '42501', null, t || ': moderated by its author');
 end loop;
end $$;
select pg_temp.refused($q$insert into public.community_posts(author_id, body, moderated_at) values (auth.uid(), 'x', '2099-01-01')$q$, '42501', null, 'a post born moderated');
select pg_temp.refused($q$insert into public.community_comments(post_id, author_id, body, moderated_at)
 values ('ae000000-0000-4000-8000-000000000001', auth.uid(), 'x', '2099-01-01')$q$, '42501', null, 'a comment born moderated');
select pg_temp.refused($q$insert into public.chat_messages(channel_id, author_id, body, moderated_at) values ('general', auth.uid(), 'x', '2099-01-01')$q$, '42501', null, 'a message born moderated');
select pg_temp.refused($q$insert into public.chat_messages(channel_id, author_id, body, system) values ('general', auth.uid(), '', '{"event":"left"}')$q$, '42501', null, 'a system line');
-- A message stays in its room, and a post keeps its photo.
select pg_temp.refused($q$update public.chat_messages set channel_id = 'general' where id = 'ae000000-0000-4000-8000-000000000003'$q$, '42501', null, 'moving a message');
select pg_temp.refused($q$update public.community_posts set thumb_path = null where id = 'ae000000-0000-4000-8000-000000000001'$q$, '42501', null, 'changing the small photo');
select pg_temp.refused($q$insert into public.community_posts(author_id, body, photo_path, thumb_path)
 values (auth.uid(), 'x', auth.uid() || '/b.jpg', 'ad222222-2222-4222-8222-222222222222/b.jpg')$q$, '23514', null, 'a small photo from another folder');

-- ---------------------------------------------------------------------------
-- The small photo is in use while its post is there, and goes with it.
-- ---------------------------------------------------------------------------
reset role;
do $$ begin
 assert not access_private.file_is_orphan('community-photos', 'ad111111-1111-4111-8111-111111111111/a_small.jpg'), 'in use';
end $$;
delete from public.community_posts where id = 'ae000000-0000-4000-8000-000000000001';
do $$ begin
 assert access_private.file_is_orphan('community-photos', 'ad111111-1111-4111-8111-111111111111/a_small.jpg'), 'not any more';
 assert (select count(*) from public.storage_cleanup_jobs where path like 'ad111111-1111-4111-8111-111111111111/a%') = 2, 'both files are queued';
end $$;

-- ---------------------------------------------------------------------------
-- Lengths: a long name never stops a sign-up; later it is refused.
-- ---------------------------------------------------------------------------
insert into auth.users(id,email,raw_user_meta_data) values
 ('ad555555-5555-4555-8555-555555555555','ml-long@example.test', jsonb_build_object('display_name', repeat('n', 500)));
do $$ begin
 assert (select char_length(display_name) from public.profiles where id = 'ad555555-5555-4555-8555-555555555555') = 80, 'cut at 80';
end $$;
select pg_temp.act_as('ad111111-1111-4111-8111-111111111111');
select pg_temp.refused($q$update public.profiles set display_name = repeat('n', 81) where id = auth.uid()$q$, '23514', null, 'a long name');
select pg_temp.refused($q$insert into public.pets(name, species, breed) values ('Kelly', 'dog', repeat('b', 81))$q$, '23514', null, 'a long breed');

-- ---------------------------------------------------------------------------
-- The number swap: withdrawing forgets the number and does not reset the
-- five a day.
-- ---------------------------------------------------------------------------
insert into pg_temp.ids select 'ab', public.create_private_chat(array['ad222222-2222-4222-8222-222222222222']::uuid[]);
insert into pg_temp.ids select 'ac', public.create_private_chat(array['ad333333-3333-4333-8333-333333333333']::uuid[]);
select pg_temp.act_as('ad222222-2222-4222-8222-222222222222');
select public.answer_chat_invitation((select id from pg_temp.ids where name='ab'), true);
select pg_temp.act_as('ad333333-3333-4333-8333-333333333333');
select public.answer_chat_invitation((select id from pg_temp.ids where name='ac'), true);

-- Agreed with Ben and asked Cat (requests 1 and 2).
select pg_temp.act_as('ad111111-1111-4111-8111-111111111111');
select public.contact_swap_request((select id from pg_temp.ids where name='ab'), '+972501111111');
select public.contact_swap_request((select id from pg_temp.ids where name='ac'), '+972501111111');
select pg_temp.act_as('ad222222-2222-4222-8222-222222222222');
select public.contact_swap_answer((select id from pg_temp.ids where name='ab'), true, '+972502222222');
-- Cat declines: Ana's number stays, Ben still uses it.
select pg_temp.act_as('ad333333-3333-4333-8333-333333333333');
select public.contact_swap_answer((select id from pg_temp.ids where name='ac'), false);
reset role;
do $$ begin
 assert (select count(*) from community_private.contact_phones where user_id in
  ('ad111111-1111-4111-8111-111111111111','ad222222-2222-4222-8222-222222222222')) = 2, 'both numbers are in use';
end $$;
-- Ben stops sharing: neither number is kept.
select pg_temp.act_as('ad222222-2222-4222-8222-222222222222');
select public.contact_swap_cancel((select id from pg_temp.ids where name='ab'));
reset role;
do $$ begin
 assert not exists (select 1 from community_private.contact_phones where user_id in
  ('ad111111-1111-4111-8111-111111111111','ad222222-2222-4222-8222-222222222222')), 'both numbers are forgotten';
end $$;
-- Requests 3 to 5, each withdrawn; the sixth is refused.
select pg_temp.act_as('ad111111-1111-4111-8111-111111111111');
do $$ begin
 for i in 1..3 loop
  perform public.contact_swap_request((select id from pg_temp.ids where name='ab'), '+972501111111');
  perform public.contact_swap_cancel((select id from pg_temp.ids where name='ab'));
 end loop;
end $$;
select pg_temp.refused(format('select public.contact_swap_request(%L, %L)',
 (select id from pg_temp.ids where name='ab'), '+972501111111'), 'P0001', 'rate_limited', 'a sixth request today');
select pg_temp.refused('select * from community_private.contact_swap_requests', '42501', null, 'the log is not read by the app');
reset role;
do $$ begin
 assert not exists (select 1 from community_private.contact_phones where user_id = 'ad111111-1111-4111-8111-111111111111'),
  'a refused request leaves no number';
end $$;

rollback;
\echo 'Moderation and limits tests passed.'
