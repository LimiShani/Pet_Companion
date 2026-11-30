-- WeGotPets: clear old crash reports with pg_cron. Available on the Supabase
-- free plan. No Edge Function and no secret: the job calls the database
-- function directly.
--
-- Run in the Supabase SQL editor AFTER 0040_crash_reports_limits.sql.
-- Safe to run more than once: the job is unscheduled before it is
-- scheduled again.
--
-- What goes: ownerless reports after 14 days, the others after 90.
-- When: '41 2 * * *' = 02:41 UTC every day.
--
-- Check it: select * from cron.job_run_details
--           where jobid = (select jobid from cron.job where jobname = 'crash-reports-housekeeping')
--           order by start_time desc limit 5;
-- Run it by hand: select usage_private.crash_reports_housekeeping();

create extension if not exists pg_cron;

select cron.unschedule(jobid) from cron.job where jobname = 'crash-reports-housekeeping';

select cron.schedule(
  'crash-reports-housekeeping',
  '41 2 * * *',
  $$set statement_timeout = '60s'; select usage_private.crash_reports_housekeeping();$$
);
