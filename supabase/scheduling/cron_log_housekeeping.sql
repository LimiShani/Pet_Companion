-- WeGotPets: clear pg_cron's own log. Available on the Supabase free plan.
-- No Edge Function and no secret.
--
-- pg_cron writes a row to cron.job_run_details for every run of every job
-- and never removes one: by December 2026 it was the largest table of the
-- project. A week is enough to see what a job has been doing.
--
-- Run in the Supabase SQL editor. Safe to run more than once: the job is
-- unscheduled before it is scheduled again.
--
-- When: '53 2 * * *' = 02:53 UTC every day.
--
-- Check it: select count(*), min(end_time) from cron.job_run_details;

create extension if not exists pg_cron;

select cron.unschedule(jobid) from cron.job where jobname = 'cron-log-housekeeping';

select cron.schedule(
  'cron-log-housekeeping',
  '53 2 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '7 days';$$
);
