-- WeGotPets: wire the database to the Edge Function `storage-cleanup`.
--
-- This is what removes the files of deleted accounts, pets and records. The
-- rows of `storage_cleanup_jobs` wait for it; without this schedule only the
-- uploader's own phone drains its jobs, so a deleted account's files stay
-- for good, against what docs/account_deletion.md and the Privacy Policy
-- promise.
--
-- Run in the Supabase SQL editor AFTER:
--   1. 0015_reliable_operations.sql and 0018_account_deletion_cleanup.sql
--      are applied,
--   2. the function is deployed:
--        npx supabase functions deploy storage-cleanup --project-ref <project-ref> --use-api
--   3. the function secret PETLOOP_CLEANUP_SECRET is set (any long random
--      value; it never ships in the app).
--
-- Before running, replace the two placeholders below:
--   <project-ref>                    your project's ref
--   <same as PETLOOP_CLEANUP_SECRET> the exact value of the function secret
-- Only edit the quoted placeholders on those two lines; this file holds no
-- other secret.
--
-- What it does: stores the project URL and the secret in Vault, and calls
-- the function every 15 minutes. Each run handles up to 100 jobs. Safe to
-- run more than once.

create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;

do $$
begin
  if not exists (select 1 from vault.secrets where name = 'cleanup_project_url') then
    perform vault.create_secret('https://<project-ref>.supabase.co', 'cleanup_project_url',
                                'WeGotPets: project URL for storage-cleanup');
  end if;
  if not exists (select 1 from vault.secrets where name = 'cleanup_job_secret') then
    perform vault.create_secret('<same as PETLOOP_CLEANUP_SECRET>', 'cleanup_job_secret',
                                'WeGotPets: bearer secret for storage-cleanup');
  end if;
end;
$$;

select cron.unschedule(jobid) from cron.job where jobname = 'storage-cleanup';

select cron.schedule(
  'storage-cleanup',
  '*/15 * * * *',
  $job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'cleanup_project_url')
           || '/functions/v1/storage-cleanup',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'cleanup_job_secret')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
  $job$
);

-- ---------------------------------------------------------------------------
-- To change a stored value later (for example after rotating the secret):
--   select vault.update_secret(
--     (select id from vault.secrets where name = 'cleanup_job_secret'),
--     '<new value>');
--
-- To see what is waiting (none older than an hour means it is working):
--   select count(*), min(created_at) from public.storage_cleanup_jobs;
--
-- To see the last calls:
--   select * from cron.job_run_details
--   where jobid = (select jobid from cron.job where jobname = 'storage-cleanup')
--   order by start_time desc limit 5;
