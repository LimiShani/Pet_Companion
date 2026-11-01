-- PetLoop: tighter limits on crash reports, and a job that clears old ones.
-- Apply after 0031 (it uses usage_private). It does not need 0032 to 0039.
--
-- Why: the publishable key ships in the app, so anyone can reach the table
-- without an account. At 300 ownerless rows an hour of up to 10 KB each,
-- with nothing clearing them, a stranger could fill the free plan's 500 MB
-- in about a week, and then every write in the app would fail.
--
--   * ownerless reports: 30 an hour instead of 300, and each one cut down
--     to what is needed to recognise the crash. A crash loop before sign-in
--     still shows up; it just cannot fill the database;
--   * a signed-in account writes its own rows only, so an account cannot
--     spend the ownerless budget;
--   * usage_private.crash_reports_housekeeping(), for pg_cron: ownerless
--     rows go after 14 days, the others after 90 (the Privacy Policy's
--     period). crash_reports_prune stays for administrators; it needs a
--     signed-in administrator, so a scheduled job cannot call it;
--   * the three functions get an empty search_path, and nobody can call
--     the trigger function directly.
--
-- Schedule: supabase/scheduling/crash_reports_housekeeping.sql.
-- Additive and idempotent: running it again changes nothing.
begin;

do $$
begin
  if to_regclass('public.crash_reports') is null then
    raise exception 'Run 0024_crash_reports.sql first.';
  end if;
  if to_regnamespace('usage_private') is null then
    raise exception 'Run 0031_usage_counts.sql first.';
  end if;
end
$$;

drop policy if exists crash_reports_insert_own on public.crash_reports;
create policy crash_reports_insert_own on public.crash_reports
  for insert to authenticated
  with check (user_id = (select auth.uid()));

create or replace function public.crash_reports_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  recent integer;
begin
  if new.user_id is not null then
    select count(*) into recent from public.crash_reports
      where user_id = new.user_id and created_at > now() - interval '1 hour';
    if recent >= 60 then return null; end if;
  else
    select count(*) into recent from public.crash_reports
      where user_id is null and created_at > now() - interval '1 hour';
    if recent >= 30 then return null; end if;
    new.message := left(new.message, 500);
    new.stack := left(new.stack, 2000);
    new.context := left(new.context, 200);
  end if;
  return new;
end
$$;
revoke all on function public.crash_reports_rate_limit() from public, anon, authenticated;

create or replace function public.crash_reports_prune(p_days integer default 90)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  removed integer;
begin
  if not public.can_use('access.admin') then
    raise exception 'Permission administrators only'
      using errcode = 'insufficient_privilege';
  end if;
  delete from public.crash_reports
    where created_at < now() - make_interval(days => greatest(coalesce(p_days, 90), 7));
  get diagnostics removed = row_count;
  return removed;
end
$$;
revoke all on function public.crash_reports_prune(integer) from public, anon;
grant execute on function public.crash_reports_prune(integer) to authenticated;

create or replace function usage_private.crash_reports_housekeeping()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  removed integer;
begin
  delete from public.crash_reports
    where created_at < now() - case
      when user_id is null then interval '14 days'
      else interval '90 days'
    end;
  get diagnostics removed = row_count;
  return removed;
end
$$;
revoke all on function usage_private.crash_reports_housekeeping()
  from public, anon, authenticated;

commit;
