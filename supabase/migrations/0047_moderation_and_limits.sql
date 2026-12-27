-- WeGotPets: what members may write on community content, and three smaller
-- gaps from the review of December 2026. Apply after 0045 (0046 is
-- independent of this file; either order works).
--
--   1. Moderation is the server's. An author could change every column of
--      their own post, comment or message, also `hidden_at` and
--      `moderated_at`, and so show again what reports had hidden. Members
--      now write only the columns the app uses.
--   2. A small version of a post's photo for the feed (`thumb_path`).
--   3. A length limit on texts that had none.
--   4. The WhatsApp number of a member goes once nothing uses it, and
--      withdrawing a request no longer resets the five a day.
--
-- Additive and idempotent. No paid feature, no secret.
begin;

-- ---------------------------------------------------------------------------
-- 2. The feed's small photo (before the grants, which name the column).
-- ---------------------------------------------------------------------------
alter table public.community_posts add column if not exists thumb_path text;
comment on column public.community_posts.thumb_path is
  'A smaller copy of photo_path in the same bucket, for the feed. Null for posts without a photo and for older ones.';
alter table public.community_posts drop constraint if exists community_posts_thumb_path_check;
alter table public.community_posts add constraint community_posts_thumb_path_check
  check (thumb_path is null or (photo_path is not null and char_length(thumb_path) <= 300
                                and thumb_path like author_id::text || '/%'));
create index if not exists community_posts_thumb_path_idx
  on public.community_posts (thumb_path) where thumb_path is not null;

create or replace view public.community_feed
with (security_invoker = true) as
select
  p.id,
  p.author_id,
  coalesce(pr.display_name, '') as author_name,
  p.pet_name,
  p.body,
  p.photo_path,
  p.created_at,
  (select count(*) from public.community_post_likes l where l.post_id = p.id)::integer as like_count,
  exists (
    select 1 from public.community_post_likes l
    where l.post_id = p.id and l.user_id = auth.uid()
  ) as liked_by_me,
  (select count(*) from public.community_comments c where c.post_id = p.id)::integer as comment_count,
  p.kind,
  p.audience,
  p.edited_at,
  p.helpful_comment_id,
  p.locality_code,
  p.place_name,
  p.thumb_path
from public.community_posts p
left join public.profiles pr on pr.id = p.author_id;
revoke all on public.community_feed from anon;
grant select on public.community_feed to authenticated;

-- The clean-up knows the small file too: it is in use while its post is
-- there, and goes with it.
create or replace function access_private.file_is_orphan(p_bucket text,p_path text)
returns boolean language sql stable security definer set search_path='' as $$
 select case p_bucket
 when 'pet-photos' then not exists(select 1 from public.pets where photo_path=p_path)
 when 'pet-documents' then not exists(select 1 from public.health_documents where storage_path=p_path)
 when 'community-photos' then not exists(select 1 from public.community_posts where photo_path=p_path)
   and not exists(select 1 from public.community_posts where thumb_path=p_path)
   and not exists(select 1 from public.chat_messages where photo_path=p_path)
 else false end
$$;

create or replace function access_private.queue_deleted_thumb()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.storage_cleanup_jobs(owner_id,bucket,path)
 values(old.author_id,'community-photos',old.thumb_path)
 on conflict(bucket,path) do update set not_before=now();
 return null;
end $$;
revoke all on function access_private.queue_deleted_thumb() from public,anon,authenticated;
drop trigger if exists cleanup_deleted_post_thumb on public.community_posts;
create trigger cleanup_deleted_post_thumb after delete on public.community_posts
  for each row when (old.thumb_path is not null)
  execute function access_private.queue_deleted_thumb();

-- ---------------------------------------------------------------------------
-- 1. Members write only what the app writes.
-- ---------------------------------------------------------------------------
-- `created_at` stays in the insert lists: the server sets it whatever is
-- sent (0029). Left out: hidden_at, moderated_at, and a message's `system`.
revoke insert, update on public.community_posts from authenticated;
grant insert (id, author_id, pet_name, body, photo_path, thumb_path, created_at, kind, audience,
              locality_code, place_name)
  on public.community_posts to authenticated;
grant update (pet_name, body, kind, audience, place_name, helpful_comment_id)
  on public.community_posts to authenticated;

-- A comment or a message is written once: the app has no way to edit one.
revoke insert, update on public.community_comments from authenticated;
grant insert (id, post_id, author_id, body, created_at)
  on public.community_comments to authenticated;

revoke insert, update on public.chat_messages from authenticated;
grant insert (id, channel_id, author_id, body, created_at, reply_to, photo_path)
  on public.chat_messages to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Lengths.
-- ---------------------------------------------------------------------------
-- A longer name at sign-up is cut rather than refused: the profile is made
-- in the same transaction as the account.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'display_name', ''), 80))
  on conflict (id) do nothing;
  return new;
end;
$$;

do $$
declare c record;
begin
  for c in select * from (values
    ('profiles', 'display_name', 80),
    ('profiles', 'avatar_path', 300),
    ('pets', 'species', 40),
    ('pets', 'breed', 80),
    ('pets', 'photo_path', 300),
    ('chat_channels', 'description', 300)
  ) as v(tbl, col, most) loop
    execute format('alter table public.%I drop constraint if exists %I', c.tbl, c.tbl || '_' || c.col || '_length');
    execute format('alter table public.%I add constraint %I check (char_length(%I) <= %s)',
      c.tbl, c.tbl || '_' || c.col || '_length', c.col, c.most);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 4. The number swap (0043).
-- ---------------------------------------------------------------------------
-- Each request counts, whatever became of it. Kept for a day.
create table if not exists community_private.contact_swap_requests (
  id bigint generated always as identity primary key,
  requester_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
comment on table community_private.contact_swap_requests is
  'Contact swap: when each member asked, for the limit of five a day. Older rows go with the next request.';
create index if not exists contact_swap_requests_requester_idx
  on community_private.contact_swap_requests (requester_id, created_at);
revoke all on community_private.contact_swap_requests from public, anon, authenticated;
grant all on community_private.contact_swap_requests to service_role;

-- Forgets the number of [p_user] unless a request of theirs is waiting or a
-- swap they are in is agreed.
create or replace function community_private.forget_contact_phone(p_user uuid)
returns void language sql security definer set search_path = '' as $$
  delete from community_private.contact_phones p
  where p.user_id = p_user and not exists (
    select 1 from public.chat_contact_swaps s
    join public.chat_channels c on c.id = s.channel_id
    where (s.status = 'pending' and s.requester_id = p_user)
       or (s.status = 'accepted' and c.direct_key is not null
           and p_user::text in (split_part(c.direct_key, ':', 1), split_part(c.direct_key, ':', 2)))
  );
$$;
revoke all on function community_private.forget_contact_phone(uuid) from public, anon, authenticated;

create or replace function public.contact_swap_request(p_channel text, p_phone text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := community_private.require_private_chats();
  other uuid := community_private.swap_other(p_channel);
  swap public.chat_contact_swaps;
begin
  select * into swap from public.chat_contact_swaps where channel_id = p_channel for update;
  if found and swap.status = 'accepted' then
    perform community_private.save_contact_phone(me, p_phone);
    return 'accepted';
  end if;
  if found and swap.status = 'pending' and swap.requester_id = other then
    perform community_private.save_contact_phone(me, p_phone);
    update public.chat_contact_swaps set status = 'accepted', answered_at = now() where channel_id = p_channel;
    return 'accepted';
  end if;
  if found and swap.status = 'declined' and swap.requester_id = me
     and swap.answered_at > now() - interval '30 days' then
    raise exception 'declined_recently' using errcode = 'P0001';
  end if;
  -- One request at a time for each member, so the count holds.
  perform pg_advisory_xact_lock(hashtextextended('contact_swap:' || me::text, 0));
  delete from community_private.contact_swap_requests
   where requester_id = me and created_at < now() - interval '1 day';
  if (select count(*) from community_private.contact_swap_requests r where r.requester_id = me) >= 5 then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  perform community_private.save_contact_phone(me, p_phone);
  insert into community_private.contact_swap_requests (requester_id) values (me);
  insert into public.chat_contact_swaps (channel_id, requester_id, status, created_at, answered_at)
  values (p_channel, me, 'pending', now(), null)
  on conflict (channel_id) do update
    set requester_id = excluded.requester_id, status = 'pending', created_at = now(), answered_at = null;
  return 'pending';
end $$;

create or replace function public.contact_swap_answer(p_channel text, p_accept boolean, p_phone text default null)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := community_private.require_private_chats();
  other uuid := community_private.swap_other(p_channel);
begin
  -- Locked: the other person may be withdrawing it at this moment.
  perform 1 from public.chat_contact_swaps
   where channel_id = p_channel and status = 'pending' and requester_id = other for update;
  if not found then
    raise exception 'no_request' using errcode = 'P0002';
  end if;
  if coalesce(p_accept, false) then
    perform community_private.save_contact_phone(me, p_phone);
    update public.chat_contact_swaps set status = 'accepted', answered_at = now() where channel_id = p_channel;
    return 'accepted';
  end if;
  update public.chat_contact_swaps set status = 'declined', answered_at = now() where channel_id = p_channel;
  perform community_private.forget_contact_phone(other);
  return 'declined';
end $$;

create or replace function public.contact_swap_cancel(p_channel text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := community_private.require_private_chats();
  key text;
begin
  select c.direct_key into key from public.chat_channels c where c.id = p_channel;
  if key is null or me::text not in (split_part(key, ':', 1), split_part(key, ':', 2)) then
    raise exception 'not_direct' using errcode = '42501';
  end if;
  delete from public.chat_contact_swaps where channel_id = p_channel and status in ('pending', 'accepted');
  perform community_private.forget_contact_phone(me);
  perform community_private.forget_contact_phone(community_private.direct_other(key, me));
end $$;

do $$
declare f text;
begin
  foreach f in array array['public.contact_swap_request(text, text)',
    'public.contact_swap_answer(text, boolean, text)', 'public.contact_swap_cancel(text)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

commit;
