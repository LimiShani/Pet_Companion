-- PetLoop: a one-number check of whether the permissions changed. Apply
-- after 0040.
--
-- The app polled get_my_access every minute (all capabilities evaluated,
-- about 3.5 KB). It now reads this between full loads and fetches the
-- snapshot only when the revision moved, and at least every 15 minutes.
-- Every change to the access tables moves the revision (the audit trigger
-- of 0014). Until this is applied the app keeps doing full loads.
--
-- Additive and idempotent. No new table, no paid feature, no secret.
begin;

create or replace function public.get_my_access_revision()
returns bigint language sql stable security definer set search_path = '' as $$
  select revision from public.access_revision where singleton
$$;
revoke all on function public.get_my_access_revision() from public;
grant execute on function public.get_my_access_revision() to anon, authenticated, service_role;

commit;
