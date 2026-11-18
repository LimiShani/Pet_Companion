-- PetLoop: a WhatsApp or Telegram group link on a meetup ad and on a
-- household. Apply after 0041.
--
-- People plan in WhatsApp. An ad's author (or a household's owner) pastes
-- the invite link of a group they made there, and PetLoop shows an "Open
-- the group" button to the people it is for:
--
-- * a meetup's link: the author and whoever answered the ad. Ads are read
--   by everyone in the area, so the link sits in its own table, which row
--   level security shows only to them (the board view is left as 0028
--   defines it, so 0028 can still be run again);
-- * a household's link: its members, who are the only ones who can read
--   the household row anyway.
--
-- Only invite links pass: https://chat.whatsapp.com/<code> and
-- https://t.me/+<code> (or t.me/joinchat/<code>). Nothing else can be
-- stored, so the button can never send anyone to another site.
--
-- Additive and idempotent. No paid feature, no secret.
begin;

-- ---------------------------------------------------------------------------
-- The one rule for what a group link may be.
-- ---------------------------------------------------------------------------
create or replace function community_private.valid_group_link(p_url text)
returns boolean language sql immutable set search_path = '' as $$
  select p_url ~ '^https://chat\.whatsapp\.com/[A-Za-z0-9]{16,32}$'
      or p_url ~ '^https://t\.me/(\+|joinchat/)[A-Za-z0-9_-]{10,40}$'
$$;
revoke all on function community_private.valid_group_link(text) from public;
grant execute on function community_private.valid_group_link(text) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Meetups.
-- ---------------------------------------------------------------------------
create table if not exists public.community_meetup_group_links (
  meetup_id uuid primary key references public.community_meetups(id) on delete cascade,
  url text not null check (community_private.valid_group_link(url)),
  updated_at timestamptz not null default now()
);
comment on table public.community_meetup_group_links is
  'Meetups: the invite link of the author''s WhatsApp or Telegram group. Read by the author and those who answered; written only by meetup_set_group_link.';

alter table public.community_meetup_group_links enable row level security;
revoke all on public.community_meetup_group_links from anon, authenticated;
grant select on public.community_meetup_group_links to authenticated;
grant all on public.community_meetup_group_links to service_role;

drop policy if exists "community_meetup_group_links: author and responders read" on public.community_meetup_group_links;
create policy "community_meetup_group_links: author and responders read" on public.community_meetup_group_links
  for select to authenticated using (
    exists (select 1 from public.community_meetups m
            where m.id = meetup_id and m.author_id = (select auth.uid()))
    or exists (select 1 from public.community_meetup_answers a
               where a.meetup_id = community_meetup_group_links.meetup_id
                 and a.user_id = (select auth.uid()))
  );
drop policy if exists feature_read on public.community_meetup_group_links;
create policy feature_read on public.community_meetup_group_links
  as restrictive for select to authenticated using ((select public.can_use('community.meetups.view')));

-- The author sets or (with null or '') removes the link of their own ad.
create or replace function public.meetup_set_group_link(p_id uuid, p_url text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := community_private.require_meetups('community.meetups.view');
  clean text := nullif(btrim(coalesce(p_url, '')), '');
begin
  if not exists (select 1 from public.community_meetups where id = p_id and author_id = me) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if clean is null then
    delete from public.community_meetup_group_links where meetup_id = p_id;
    return;
  end if;
  if not community_private.valid_group_link(clean) then
    raise exception 'invalid_group_link' using errcode = '23514';
  end if;
  insert into public.community_meetup_group_links (meetup_id, url, updated_at)
  values (p_id, clean, now())
  on conflict (meetup_id) do update set url = excluded.url, updated_at = now();
end $$;
revoke all on function public.meetup_set_group_link(uuid, text) from public, anon;
grant execute on function public.meetup_set_group_link(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Households.
-- ---------------------------------------------------------------------------
alter table public.households add column if not exists group_link text;
alter table public.households drop constraint if exists households_group_link_check;
alter table public.households add constraint households_group_link_check
  check (group_link is null or community_private.valid_group_link(group_link));

-- The owner sets or (with null or '') removes the household's link.
create or replace function public.household_set_group_link(p_household uuid, p_url text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := household_private.require('household.manage');
  clean text := nullif(btrim(coalesce(p_url, '')), '');
begin
  if household_private.role_in(p_household, me) is distinct from 'owner' then
    raise exception 'owner_only' using errcode = '42501';
  end if;
  if clean is not null and not community_private.valid_group_link(clean) then
    raise exception 'invalid_group_link' using errcode = '23514';
  end if;
  update public.households set group_link = clean where id = p_household;
end $$;
revoke all on function public.household_set_group_link(uuid, text) from public, anon;
grant execute on function public.household_set_group_link(uuid, text) to authenticated;

commit;
