\set ON_ERROR_STOP on
-- Crash reports (0024, 0040): who may write, who may read, the rate limits,
-- the prune and the housekeeping. Runs in the disposable test database only.
begin;
insert into auth.users(id,email) values
 ('a1a1a1a1-a1a1-4a1a-8a1a-a1a1a1a1a1a1','admin@example.test'),
 ('b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2','owner@example.test');
insert into public.access_admins(user_id) values('a1a1a1a1-a1a1-4a1a-8a1a-a1a1a1a1a1a1');

-- An ordinary signed-in owner.
select set_config('request.jwt.claim.sub','b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2',true);
set local role authenticated;
insert into public.crash_reports(user_id,session_id,occurred_at,kind,fatal,message,stack,app_version,build_number,platform,os_version,locale)
 values('b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2','run-1',now(),'dart',true,'Null check operator used on a null value','#0 main','0.1.0','1','android','Android 15','he-IL');
do $$ begin
 begin
  insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,app_version,build_number,platform)
   values('a1a1a1a1-a1a1-4a1a-8a1a-a1a1a1a1a1a1','run-1',now(),'dart','Forged owner','0.1.0','1','android');
  raise exception 'A report was written in another account''s name';
 exception when insufficient_privilege then null; end;
 begin
  insert into public.crash_reports(user_id,session_id,occurred_at,kind,fatal,message,app_version,build_number,platform)
   values(null,'run-1',now(),'flutter',false,'Ownerless','0.1.0','1','android');
  raise exception 'A signed-in account spent the ownerless budget';
 exception when insufficient_privilege then null; end;
 begin
  insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,app_version,build_number,platform)
   values('b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2','run-1',now(),'native','Unknown kind','0.1.0','1','android');
  raise exception 'An unknown kind was accepted';
 exception when check_violation then null; end;
 assert (select count(*) from public.crash_reports)=0, 'Owners cannot read crash reports';
 begin
  update public.crash_reports set message='changed';
  raise exception 'An owner changed a report';
 exception when insufficient_privilege then null; end;
 begin
  delete from public.crash_reports;
  raise exception 'An owner deleted reports';
 exception when insufficient_privilege then null; end;
 begin
  perform public.crash_reports_prune(1);
  raise exception 'An owner pruned reports';
 exception when insufficient_privilege then null; end;
end $$;

-- The per-account limit: 60 rows an hour, the rest dropped quietly.
do $$ begin
 for i in 1..70 loop
  insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,app_version,build_number,platform)
   values('b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2','run-2',now(),'dart','Loop '||i,'0.1.0','1','android');
 end loop;
end $$;
reset role;
do $$ begin
 assert (select count(*) from public.crash_reports where user_id='b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2')=60,
  'An account writes at most 60 reports an hour';
 assert (select count(*) from public.crash_reports where user_id is null)=0, 'No ownerless report so far';
end $$;

-- A signed-out app.
select set_config('request.jwt.claim.sub','',true);
set local role anon;
insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,app_version,build_number,platform)
 values(null,'run-3',now(),'dart','Crash before sign-in','0.1.0','1','ios');
do $$ begin
 begin
  insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,app_version,build_number,platform)
   values('a1a1a1a1-a1a1-4a1a-8a1a-a1a1a1a1a1a1','run-3',now(),'dart','Forged owner','0.1.0','1','ios');
  raise exception 'A signed-out app wrote in an account''s name';
 exception when insufficient_privilege then null; end;
 begin
  perform (select count(*) from public.crash_reports);
  raise exception 'A signed-out app read reports';
 exception when insufficient_privilege then null; end;
 -- The ownerless limit: 30 rows an hour, each cut down.
 for i in 1..40 loop
  insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,stack,context,app_version,build_number,platform)
   values(null,'run-4',now(),'dart',repeat('m',2000),repeat('s',8000),repeat('c',500),'0.1.0','1','ios');
 end loop;
end $$;
reset role;
do $$ begin
 assert (select count(*) from public.crash_reports where user_id is null)=30,
  'Signed-out apps write at most 30 reports an hour';
 assert (select max(char_length(message)) from public.crash_reports where user_id is null)=500,
  'An ownerless message is cut down';
 assert (select max(char_length(stack)) from public.crash_reports where user_id is null)=2000,
  'An ownerless stack is cut down';
 assert (select max(char_length(context)) from public.crash_reports where user_id is null)=200,
  'An ownerless context is cut down';
 assert not has_function_privilege('anon','public.crash_reports_rate_limit()','execute'),
  'Nobody calls the trigger function directly';
 assert not has_function_privilege('authenticated','usage_private.crash_reports_housekeeping()','execute'),
  'The housekeeping is for the scheduled job only';
end $$;

-- The hourly budgets are spent by now, and the trigger would drop the old
-- rows set up from here on.
alter table public.crash_reports disable trigger crash_reports_rate_limit;

-- A permission administrator reads everything and prunes old rows.
insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,app_version,build_number,platform,created_at)
 values(null,'run-0',now()-interval '100 days','dart','Old','0.0.9','1','android',now()-interval '100 days');
select set_config('request.jwt.claim.sub','a1a1a1a1-a1a1-4a1a-8a1a-a1a1a1a1a1a1',true);
set local role authenticated;
do $$ begin
 assert (select count(*) from public.crash_reports)=91, 'Administrators read every report';
 assert (select message from public.crash_reports where kind='dart' and fatal order by id limit 1)
  ='Null check operator used on a null value', 'The report keeps its message';
 assert public.crash_reports_prune(90)=1, 'Prune removes the rows older than the given days';
 assert public.crash_reports_prune(1)=0, 'Prune never goes under seven days';
 assert (select count(*) from public.crash_reports)=90, 'Fresh reports stay';
end $$;
reset role;

-- The scheduled job: ownerless rows after 14 days, the others after 90.
insert into public.crash_reports(user_id,session_id,occurred_at,kind,message,app_version,build_number,platform,created_at) values
 (null,'run-5',now(),'dart','Ownerless, 15 days','0.1.0','1','ios',now()-interval '15 days'),
 (null,'run-5',now(),'dart','Ownerless, 13 days','0.1.0','1','ios',now()-interval '13 days'),
 ('b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2','run-5',now(),'dart','Owned, 89 days','0.1.0','1','ios',now()-interval '89 days'),
 ('b2b2b2b2-b2b2-4b2b-8b2b-b2b2b2b2b2b2','run-5',now(),'dart','Owned, 91 days','0.1.0','1','ios',now()-interval '91 days');
do $$ begin
 assert usage_private.crash_reports_housekeeping()=2, 'The old rows go';
 assert not exists(select 1 from public.crash_reports where message in ('Ownerless, 15 days','Owned, 91 days')),
  'Past their period';
 assert (select count(*) from public.crash_reports where message in ('Ownerless, 13 days','Owned, 89 days'))=2,
  'Within their period';
end $$;
rollback;
\echo 'Crash report tests passed.'
