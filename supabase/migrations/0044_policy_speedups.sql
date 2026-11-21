-- PetLoop: the database advisor's performance warnings, fixed without
-- changing who may see or change what. Apply after 0043.
--
-- 1. auth.uid() once per query, not once per row. The oldest policies
--    (0001 to 0005, 0011) compare a column with auth.uid() directly, which
--    Postgres evaluates again for every row it looks at. Written as
--    (select auth.uid()) it is computed once. Later migrations already do
--    this. ALTER POLICY keeps each policy's name, command and roles; only
--    the expression's form changes, not its meaning.
-- 2. One read policy instead of two on profiles, vets and coupon_offers.
--    Permissive policies are OR-ed, so the merged one allows exactly what
--    the pair allowed, but each row is checked once:
--      * profiles: "members can read" (every signed-in member, all rows)
--        already covers "owner can read" (a signed-in member, their own
--        row; nobody else has an id to match), so the latter goes;
--      * vets: the owner's ALL policy also granted reading, beside the
--        household's read; it is split into insert, update and delete, and
--        one read policy says owner or household;
--      * coupon_offers: administrators, or an open offer for the reader's
--        tier, in one policy.
-- 3. Indexes on the foreign keys that point at a person (and meetups' pet):
--    deleting an account must find that person's rows in each table, and
--    without an index that is a full scan of the table, once per table.
--
-- Additive and idempotent: running it again changes nothing. The new
-- indexes are small; CREATE INDEX locks writes to each table for the
-- moment it takes.
begin;

-- ---------------------------------------------------------------------------
-- 1. (select auth.uid())
-- ---------------------------------------------------------------------------
alter policy "profiles: owner can update" on public.profiles
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

alter policy "community_posts: author can update" on public.community_posts
  using (author_id = (select auth.uid())) with check (author_id = (select auth.uid()));
alter policy "community_posts: author can delete" on public.community_posts
  using (author_id = (select auth.uid()));
alter policy "community_posts: insert as yourself" on public.community_posts
  with check (author_id = (select auth.uid()));
alter policy "community_posts: members can read" on public.community_posts
  using (not exists (select 1 from public.community_reports r
                     where r.post_id = community_posts.id and r.reporter_id = (select auth.uid())));

alter policy "community_post_likes: like as yourself" on public.community_post_likes
  with check (user_id = (select auth.uid()));
alter policy "community_post_likes: remove your own" on public.community_post_likes
  using (user_id = (select auth.uid()));

alter policy "community_comments: insert as yourself" on public.community_comments
  with check (author_id = (select auth.uid()));
alter policy "community_comments: author can update" on public.community_comments
  using (author_id = (select auth.uid())) with check (author_id = (select auth.uid()));
alter policy "community_comments: author can delete" on public.community_comments
  using (author_id = (select auth.uid()));

alter policy "community_reports: reporter can read" on public.community_reports
  using (reporter_id = (select auth.uid()));
alter policy "community_reports: report as yourself" on public.community_reports
  with check (reporter_id = (select auth.uid()));

alter policy "chat_messages: insert as yourself" on public.chat_messages
  with check (author_id = (select auth.uid()));
alter policy "chat_messages: author can update" on public.chat_messages
  using (author_id = (select auth.uid())) with check (author_id = (select auth.uid()));
alter policy "chat_messages: author can delete" on public.chat_messages
  using (author_id = (select auth.uid()));

alter policy cleanup_owner_read on public.storage_cleanup_jobs
  using (owner_id = (select auth.uid()));
alter policy cleanup_owner_ack on public.storage_cleanup_jobs
  using (owner_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- 2. One read policy each.
-- ---------------------------------------------------------------------------
-- profiles: "members can read" (true, for every signed-in member) covers it.
drop policy if exists "profiles: owner can read" on public.profiles;

-- vets: owner writes, owner or household reads.
drop policy if exists "vets: owner has full access" on public.vets;
drop policy if exists "vets: household reads" on public.vets;
drop policy if exists "vets: owner or household reads" on public.vets;
create policy "vets: owner or household reads" on public.vets
  for select to authenticated using (
    owner_id = (select auth.uid())
    or exists (select 1 from public.health_profiles hp
               where hp.regular_vet_id = vets.id or hp.emergency_vet_id = vets.id)
  );
drop policy if exists "vets: owner adds" on public.vets;
create policy "vets: owner adds" on public.vets
  for insert to authenticated with check (owner_id = (select auth.uid()));
drop policy if exists "vets: owner changes" on public.vets;
create policy "vets: owner changes" on public.vets
  for update to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
drop policy if exists "vets: owner deletes" on public.vets;
create policy "vets: owner deletes" on public.vets
  for delete to authenticated using (owner_id = (select auth.uid()));

-- coupon_offers: administrators, or an open offer for the reader's tier.
drop policy if exists "coupon_offers: administrators read" on public.coupon_offers;
drop policy if exists "coupon_offers: open offers for your tier" on public.coupon_offers;
drop policy if exists "coupon_offers: administrators or your tier read" on public.coupon_offers;
create policy "coupon_offers: administrators or your tier read" on public.coupon_offers
  for select to authenticated using (
    (select public.can_use('access.admin'))
    or (
      active and now() >= valid_from and now() < valid_until
      and rewards_private.tier_rank(min_tier) <= (select rewards_private.my_tier_rank())
      and rewards_private.partner_open(partner_id)
      and (select public.can_use('rewards.claim_coupons'))
    )
  );

-- ---------------------------------------------------------------------------
-- 3. Indexes on the foreign keys to a person (and to a pet).
-- ---------------------------------------------------------------------------
create index if not exists care_plan_items_owner_id_idx on public.care_plan_items (owner_id);
create index if not exists health_documents_owner_id_idx on public.health_documents (owner_id);
create index if not exists health_events_owner_id_idx on public.health_events (owner_id);
create index if not exists health_observations_owner_id_idx on public.health_observations (owner_id);
create index if not exists health_observations_logged_by_idx on public.health_observations (logged_by);
create index if not exists medications_owner_id_idx on public.medications (owner_id);
create index if not exists pet_care_settings_owner_id_idx on public.pet_care_settings (owner_id);
create index if not exists pet_first_days_owner_id_idx on public.pet_first_days (owner_id);
create index if not exists care_logs_logged_by_idx on public.care_logs (logged_by);
create index if not exists household_members_invited_by_idx on public.household_members (invited_by);
create index if not exists household_invites_accepted_by_idx on public.household_invites (accepted_by);
create index if not exists chat_channel_members_invited_by_idx on public.chat_channel_members (invited_by);
create index if not exists chat_channels_created_by_idx on public.chat_channels (created_by);
create index if not exists push_outbox_actor_id_idx on public.push_outbox (actor_id);
create index if not exists community_meetups_pet_id_idx on public.community_meetups (pet_id);

commit;
