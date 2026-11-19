-- PetLoop: "Continue on WhatsApp" in a chat of two, with both people
-- agreeing. Apply after 0042.
--
-- Two people who met in PetLoop and want to keep talking in WhatsApp swap
-- phone numbers, and neither number is shown until both have said yes:
--
--   1. one asks (contact_swap_request) and gives their number;
--   2. the other sees the request in the chat and agrees with their own
--      number, or says not now (contact_swap_answer);
--   3. once both agreed, each one's app may read the other's number
--      (contact_swap_phone) and opens WhatsApp with it.
--
-- The numbers sit in community_private.contact_phones, which the app
-- cannot read: only contact_swap_phone returns one, the other person's,
-- for an accepted swap in a direct chat with no block between the two.
-- Either person can stop it (contact_swap_cancel); the numbers are then
-- hidden again. A request that was declined cannot be repeated for 30
-- days, and nobody asks more than five times a day.
--
-- Additive and idempotent. No paid feature, no secret.
begin;

-- ---------------------------------------------------------------------------
-- Tables.
-- ---------------------------------------------------------------------------
create table if not exists community_private.contact_phones (
  user_id uuid primary key references auth.users(id) on delete cascade,
  -- E.164: a plus, the country code, the number (9 to 15 digits).
  phone text not null check (phone ~ '^\+[1-9][0-9]{8,14}$'),
  updated_at timestamptz not null default now()
);
comment on table community_private.contact_phones is
  'Contact swap: the number each member gave for WhatsApp. Never read by the app; contact_swap_phone hands out the other person''s after both agreed.';
revoke all on community_private.contact_phones from public, anon, authenticated;
grant all on community_private.contact_phones to service_role;

create table if not exists public.chat_contact_swaps (
  channel_id text primary key references public.chat_channels(id) on delete cascade,
  requester_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  answered_at timestamptz
);
comment on table public.chat_contact_swaps is
  'Contact swap: one request per direct chat. Read by the two people of the chat; written only by the contact_swap functions.';
create index if not exists chat_contact_swaps_requester_idx on public.chat_contact_swaps (requester_id, created_at);

alter table public.chat_contact_swaps enable row level security;
revoke all on public.chat_contact_swaps from anon, authenticated;
grant select on public.chat_contact_swaps to authenticated;
grant all on public.chat_contact_swaps to service_role;

drop policy if exists "chat_contact_swaps: the two read" on public.chat_contact_swaps;
create policy "chat_contact_swaps: the two read" on public.chat_contact_swaps
  for select to authenticated using (
    exists (select 1 from public.chat_channels c
            where c.id = channel_id and c.direct_key is not null
              and (select auth.uid())::text in (split_part(c.direct_key, ':', 1), split_part(c.direct_key, ':', 2)))
  );
drop policy if exists feature_read on public.chat_contact_swaps;
create policy feature_read on public.chat_contact_swaps
  as restrictive for select to authenticated using ((select public.can_use('community.chat.private')));

-- ---------------------------------------------------------------------------
-- Helpers.
-- ---------------------------------------------------------------------------
-- The other person of the signed-in member's open direct chat [p_channel]:
-- both joined, no block between them. Refuses anything else.
create or replace function community_private.swap_other(p_channel text)
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare me uuid := community_private.require_private_chats(); key text; other uuid;
begin
  select c.direct_key into key from public.chat_channels c
   where c.id = p_channel and c.kind = 'private' and c.direct_key is not null;
  if key is null or me::text not in (split_part(key, ':', 1), split_part(key, ':', 2)) then
    raise exception 'not_direct' using errcode = '42501';
  end if;
  other := community_private.direct_other(key, me);
  if (select count(*) from public.chat_channel_members m
      where m.channel_id = p_channel and m.user_id in (me, other) and m.status = 'joined') < 2 then
    raise exception 'not_direct' using errcode = '42501';
  end if;
  if community_private.blocked_between(me, other) then
    raise exception 'chat_closed' using errcode = '42501';
  end if;
  return other;
end $$;
revoke all on function community_private.swap_other(text) from public, anon, authenticated;

create or replace function community_private.save_contact_phone(p_user uuid, p_phone text)
returns void language plpgsql security definer set search_path = '' as $$
declare clean text := btrim(coalesce(p_phone, ''));
begin
  if clean !~ '^\+[1-9][0-9]{8,14}$' then
    raise exception 'invalid_phone' using errcode = '23514';
  end if;
  insert into community_private.contact_phones (user_id, phone, updated_at)
  values (p_user, clean, now())
  on conflict (user_id) do update set phone = excluded.phone, updated_at = now();
end $$;
revoke all on function community_private.save_contact_phone(uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The API.
-- ---------------------------------------------------------------------------
-- Asks to continue on WhatsApp, with the asker's number. When the other
-- person already asked, this is a yes.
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
  if (select count(*) from public.chat_contact_swaps s
      where s.requester_id = me and s.created_at > now() - interval '1 day') >= 5 then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  perform community_private.save_contact_phone(me, p_phone);
  insert into public.chat_contact_swaps (channel_id, requester_id, status, created_at, answered_at)
  values (p_channel, me, 'pending', now(), null)
  on conflict (channel_id) do update
    set requester_id = excluded.requester_id, status = 'pending', created_at = now(), answered_at = null;
  return 'pending';
end $$;

-- The other person answers a pending request: yes with their number, or
-- not now.
create or replace function public.contact_swap_answer(p_channel text, p_accept boolean, p_phone text default null)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := community_private.require_private_chats();
  other uuid := community_private.swap_other(p_channel);
begin
  if not exists (select 1 from public.chat_contact_swaps
                 where channel_id = p_channel and status = 'pending' and requester_id = other) then
    raise exception 'no_request' using errcode = 'P0002';
  end if;
  if coalesce(p_accept, false) then
    perform community_private.save_contact_phone(me, p_phone);
    update public.chat_contact_swaps set status = 'accepted', answered_at = now() where channel_id = p_channel;
    return 'accepted';
  end if;
  update public.chat_contact_swaps set status = 'declined', answered_at = now() where channel_id = p_channel;
  return 'declined';
end $$;

-- Either person withdraws a request or stops sharing: the numbers are
-- hidden again. A declined request stays, so it is not asked again at once.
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
end $$;

-- The other person's number, once both agreed; null otherwise.
create or replace function public.contact_swap_phone(p_channel text)
returns text language plpgsql stable security definer set search_path = '' as $$
declare
  other uuid := community_private.swap_other(p_channel);
begin
  if not exists (select 1 from public.chat_contact_swaps where channel_id = p_channel and status = 'accepted') then
    return null;
  end if;
  return (select phone from community_private.contact_phones where user_id = other);
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.contact_swap_request(text, text)', 'public.contact_swap_answer(text, boolean, text)',
    'public.contact_swap_cancel(text)', 'public.contact_swap_phone(text)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

commit;
