-- WeGotPets: phones registered by Firebase Installation ID. Apply after 0044.
--
-- From firebase_messaging 17 the app registers a Firebase Installation ID
-- (22 characters, no colon) instead of an FCM registration token (about
-- 150 characters, with a colon). Both go in push_devices.token, and the
-- push sender tells them apart by shape (supabase/functions/_shared/fcm.ts).
--
-- The catch: on Android, once a phone uses installation IDs, the app can
-- no longer delete its old token, and FCM keeps delivering to it. The
-- server would then hold two addresses for one phone and send everything
-- twice. So when a phone registers an installation ID, this removes the
-- same account's older tokens on the same platform.
--
-- The cost: an account with two phones of the same platform, one updated
-- and one not, stops reaching the old one until it updates too (its next
-- start registers again). On 1 Dec 2026 the server held one token in all.
--
-- Only the function's body changes: same name, arguments, owner, grants.
-- Older app versions send tokens, which still register as before.
-- Idempotent: running it again changes nothing.
begin;

create or replace function community_private.register_push_device(p_token text, p_platform text, p_language text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  insert into public.push_devices(token, user_id, platform, language, updated_at)
  values (p_token, auth.uid(), p_platform, coalesce(p_language, 'he'), now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform,
        language = excluded.language, updated_at = now();
  -- An installation ID replaces this account's older tokens on this
  -- platform: one of them is this phone's, and FCM would still deliver
  -- to it.
  if p_token ~ '^[A-Za-z0-9_-]{22}$' then
    delete from public.push_devices
    where user_id = auth.uid()
      and platform = p_platform
      and token like '%:%';
  end if;
end $$;
revoke all on function community_private.register_push_device(text, text, text) from public, anon;
grant execute on function community_private.register_push_device(text, text, text) to authenticated;

commit;
