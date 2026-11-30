# Renaming PetLoop to WeGotPets

The name "PetLoop" was taken, so the app is now **WeGotPets** (decided
30 November 2026). Tagline: "Life with your pet, all in one place." The
paw-and-loop mark is unchanged; the lettering comes from the brand kit in
`Design Assets/WeGotPets/` (untracked).

## Phase 1: the app (branch `chore/rename-wegotpets`)

Everything inside the repository that says PetLoop now says WeGotPets:
the name on the home screen and in both languages, the wordmark, share
texts, notifications copy, docs, tests, tools, the web pages, the local
package (`packages/wegotpets_access`), Dart names (`WeGotPetsIcon`,
`WeGotPetsGlyph`, `WeGotPetsMark`, `WeGotPetsWordmark`, `parseWeGotPetsLink`,
...), Android resources (`ic_stat_wegotpets`, `wegotpets_foreground`,
`@color/wegotpets_background`), build defines (`WEGOTPETS_DEMO`,
`WEGOTPETS_LINK_HOST`, `WEGOTPETS_LEGAL_URL`, `WEGOTPETS_MODULES`) and the
build flag `WEGOTPETS_ALLOW_DEBUG_SIGNED_RELEASE` /
`-Pwegotpets.allowDebugSignedRelease`. The wiki (`../petloop_wiki`) is
renamed the same way, and its main page is now `WeGotPets-Main-Page`.

The launcher icons did not change: the mark is the same.

### Still named petloop on purpose

Each of these is shared with something outside the repository, so
renaming it in code alone would break that link. Each moves in phase 2,
together with its other side.

| Identifier | Where the other side is | Why it waits |
|---|---|---|
| `getpetloop.com`, `applinks:getpetloop.com` | the bought domain, Cloudflare Pages, `assetlinks.json`, Apple's association file | shared links already point there |
| `petloop://auth/...` (scheme in `AndroidManifest.xml`, `Info.plist`, `lib/auth/auth_links.dart`) | Supabase Auth redirect allowlist | password-reset links stop opening the app until the dashboard lists the new scheme |
| Firebase projects `petloop-510512`, `petloop-test` | Firebase console | project ids cannot be renamed |
| `PETLOOP_CLEANUP_SECRET` | Supabase function secret and the Vault entry | the secret is set in the dashboard |
| `x-petloop-timestamp`, `x-petloop-signature` | partners' signed requests | an API contract |
| `PETLOOP_DB_URL` | an environment variable on the owner's PC | used by `tool/backup_database.ps1` |
| `petloop_reminder`, `petloop_care`, `petloop.notifications.done` | notification categories already scheduled on phones | reminders scheduled before the update would lose their buttons |
| triggers `petloop_standard_member`, `petloop_beta_member`, `petloop_household`, lock `petloop.rewards.rollup` | the live database | applied migrations are never edited |
| comments in `supabase/migrations/` | the live database | applied migrations are never edited |

## Phase 2: domains, stores and the project folder

Do these after the branch is merged, in this order.

1. **Domain.** Buy the new link domain (for example `getwegotpets.com`, or
   `wegotpets.app` and `wegotpets.co.il`, free on 30 November 2026). Put
   `web_links/` on it, then change `WEGOTPETS_LINK_HOST`, the iOS
   entitlement and `web_links` files to it. Keep `getpetloop.com` redirecting
   (Cloudflare redirect rule, `/*` to the new host with the path) so links
   already shared still open.
2. **Sign-in scheme.** Add `wegotpets://auth/reset-password` to the Supabase
   Auth redirect allowlist, then switch the scheme in the three files above
   in one release. Remove `petloop://` from the allowlist a few releases
   later.
3. **Supabase.** Redeploy the edge functions (push texts, the AI access
   server's name), rename the project in the dashboard (display name only),
   and update the email templates' sender name and wording.
4. **Google Play.** The app id `com.limi.pet_companion` stays (it can never
   change for a published app). Change the store listing name, short
   description, icon set and screenshots to WeGotPets.
5. **App Store.** The bundle id `com.limi.petCompanion` stays. In App Store
   Connect change the app name (subject to availability), subtitle,
   keywords and screenshots; the home-screen name already comes from
   `CFBundleDisplayName`.
6. **Firebase.** Rename the projects' display names (ids stay).
7. **Project folder and package.** The repository folder `pet_companion`,
   the Dart package name `pet_companion`, the GitHub repository and the
   local wiki folder `petloop_wiki` are renamed last, from outside any
   session that runs inside them, after every feature worktree is merged or
   rebased.
8. **The Mac.** Update the Mac's `env.json` key `PETLOOP_LINK_HOST` to
   `WEGOTPETS_LINK_HOST` (and its value, after step 1).
