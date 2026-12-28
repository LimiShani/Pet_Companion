# What is live

The one place that says what the live Supabase project actually runs.
Migrations are applied by hand in the SQL editor and nothing records them, so
the repository cannot tell you. **Update this file on the day you change the
live project.** Agents never touch the live project: every step below is the
owner's.

Last checked: 28 December 2026, read-only.

## Database

| Item | State |
|---|---|
| Migrations | `0001` to `0038`, `0040` to `0045` and `0047` applied. `0039` not applied; see "AI access" below. `0046` is on a branch of its own. |
| Migration tracking | None (`supabase_migrations` is empty). This table is the record. |
| Backups | None on the free plan. Use `tool/backup_database.ps1`. |
| Last backup | 28 December 2026, before `0047` |
| Accounts | 1 |

## Edge Functions and scheduled jobs

| Job | Schedule file | Live |
|---|---|---|
| `vet-directory-weekly` | `vet_directory_weekly.sql` | Yes, Mondays 00:00 UTC |
| `parks-import` | `parks_import.sql` | Yes, the 3rd of each month |
| `usage-housekeeping` | `usage_housekeeping.sql` | Yes, daily |
| `hazards-housekeeping` | `hazards_housekeeping.sql` | Yes, daily |
| `community-push` | `community_push.sql` | Yes, every 5 minutes; calls the function only when something waits |
| `storage-cleanup` | `storage_cleanup.sql` | Yes, every 15 minutes, since 28 December 2026 |
| `crash-reports-housekeeping` | `crash_reports_housekeeping.sql` | Yes, daily |
| `cron-log-housekeeping` | `cron_log_housekeeping.sql` | Yes, daily, since 28 December 2026 |
| `rewards-rollup` | `rewards_rollup.sql` | **No.** Milestones and standing are not computed |

Vault holds `vet_*`, `parks_*`, `push_*` and `cleanup_*` secrets.

## Before inviting beta testers

Everything here needs the dashboard, the SQL editor or the owner's decision.

**Back up first.** Run `tool/backup_database.ps1` and keep the file off this PC.

Authentication settings in the dashboard:

1. Turn on leaked-password protection and set the minimum password length to 8.
2. Keep "Confirm email" on.
3. Set up custom SMTP. The built-in mailer sends only a few emails an hour, so
   a few sign-ups on one evening would stop confirmation emails arriving. A
   free tier of Brevo or Resend is enough.
4. Set the Site URL to
   `https://limishani.github.io/Pet_Companion/legal/email-confirmed.html`, once
   that page is published. This is where the confirmation link lands. Left at
   its default, the owner confirms successfully and then sees a browser error.
5. Add `petloop://auth/reset-password` to the redirect allowlist, then test the
   password reset on a real phone. The app now accepts only this link as a
   sign-in link, so a reset that fails here does not fall back to anything.

SQL editor and deployment:

6. Redeploy `find-vet` if that was not done since October: it gives each
   caller three live searches a day and reads the caller from
   `cf-connecting-ip`. The database cannot show which version is live.
7. Decide on `scheduling/rewards_rollup.sql`.
8. Pushes need the Firebase settings in the build's `env.json`.

Decisions only the owner can make:

10. `rewards_private.settings.beta_auto_join` is on, so every new account joins
    Beta testers and sees the yearly vaccine plan, "Is it urgent?" and "Can they
    eat this?". Get the vet review first, or turn it off and add testers by hand.
11. Fill the `[company name]`, `[contact email]` and `[region]` placeholders in
    `docs/legal` and have an Israeli lawyer read the pages. The Privacy Policy
    is at 1.4 (28 December 2026, a draft for that review): it adds WhatsApp
    number swaps, group links, partner ads and dog parks, and the copy kept on
    the phone. GitHub Pages is not on yet, so the app's links to these pages
    open a "not found" page (steps in `docs/legal_pages.md`).
12. Add a second `access_admins` account and a support mailbox.
13. Put the keystore, `key.properties`, `env.json`, the FCM service account, the
    job secrets and the Google Places key in a password manager. They exist only
    on one PC, and losing the keystore means a new app identity on Play.
14. Seed two or three chat rooms and a few feed posts, so the community does not
    look abandoned on day one.
15. Shared links that open the app: buy `getpetloop.com` at Cloudflare, host
    `web_links/` on it, fill the Android signing keys, then add
    `WEGOTPETS_LINK_HOST` to `env.json`; the Team ID once there is an Apple
    licence (steps in `web_links/README.md`). Until then shares carry text only.

## AI access stays off for now

Keep `0039` and the `mcp` function off the live project until its SQL tests
have passed once (`tool/test_database.ps1`). The two findings that kept it off
are fixed in code: a replay now needs the same tool and input within a day
(the `mcp` function puts both in the key), and an AI client's token can no
longer manage connections, reach any table or function outside `agent_*`
through PostgREST (the `pgrst_pre_request` hook), or open any file in Storage.

Still true after the fix: a token keeps working for Realtime until it expires
(an hour), revoking included. Realtime is not used by any AI client today.

When `0039` is applied, check in Settings → API that PostgREST picked up the
pre-request hook (`select rolconfig from pg_roles where rolname = 'authenticator'`
lists `pgrst.db_pre_request`).
