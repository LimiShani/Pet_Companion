# Push notifications (community)

WeGotPets tells a member's phones when someone comments on their post, likes
it (if they switched that on), or answers their chat message. Firebase
Cloud Messaging (FCM, free) carries the notifications; a Supabase Edge
Function sends them.

```
comment / like / chat answer
  └─ trigger (0023) ─ checks: not one's own, not blocked, switched on,
     │                has access, has a phone; likes once an hour per post
     ├─ push_outbox row
     └─ pg_net poke ──> Edge Function community-push ──> FCM ──> phone
                         (also every 5 minutes, only when something waits)
```

## Setup (owner, once)

Nothing here costs money: Firebase's Spark plan includes FCM, pg_net and
pg_cron are on the Supabase free plan.

1. **Firebase project.** In the [Firebase console](https://console.firebase.google.com)
   choose *Add project* and pick the existing Google Cloud project
   `petloop-510512` (the one Find a vet uses). Analytics is not needed.
2. **Android app.** Project settings → *Your apps* → Android. Package name
   `com.limi.pet_companion`. Download `google-services.json` and keep it
   outside the repository (for example in
   `C:/Work/Flutter_projects/wegotpets_secrets/`). Copy four values from it
   into `env.json` (not committed):

   | env.json key | google-services.json |
   |---|---|
   | `FIREBASE_API_KEY` | `client[0].api_key[0].current_key` |
   | `FIREBASE_APP_ID` | `client[0].client_info.mobilesdk_app_id` |
   | `FIREBASE_PROJECT_ID` | `project_info.project_id` |
   | `FIREBASE_SENDER_ID` | `project_info.project_number` |

   These are client identifiers, not secrets; the app is not built with the
   Google Services Gradle plugin, so the file itself is not needed in the
   build.
3. **Service account for sending.** Project settings → *Service accounts* →
   *Generate new private key*. Keep the JSON file private (never in the
   repository or in chat).
4. **Function secrets** (Supabase dashboard → Edge Functions → Secrets):
   - `FCM_SERVICE_ACCOUNT`: the whole content of that JSON file;
   - `PUSH_JOB_SECRET`: a long random string you make up.
5. **Database.** Run `supabase/migrations/0023_community_push.sql` in the
   SQL editor (backup first).
6. **Deploy the function:**
   ```bash
   npx supabase@2.121.0 functions deploy community-push --project-ref rogmiiusncgmxjqpwgsn --use-api
   ```
7. **Connect the database to the function.** Open
   `supabase/scheduling/community_push.sql`, replace `<project-ref>` and
   `<same as PUSH_JOB_SECRET>` on their two lines only, and run it in the SQL
   editor. Do not save the filled-in copy anywhere. Running the file again
   later needs no editing: both values are in Vault by then.
8. **Build the app** with the new `env.json`:
   ```bash
   flutter build apk --debug --dart-define-from-file=env.json
   ```

Without the Firebase values in `env.json` the app simply runs without push;
without the function secrets the outbox fills and waits.

## Checking it works

- Settings → Notifications shows a **Community** card with its switches.
- From a second account, comment on a post of the first one: within a few
  seconds the first phone shows "{name} commented on your post". Tapping it
  opens the post.
- In the SQL editor:
  ```sql
  select kind, created_at, sent_at, attempts from public.push_outbox order by id desc limit 20;
  ```
  `sent_at` filled means FCM accepted it. Rows with `attempts` 5 and no
  `sent_at` failed five times: check the function's logs in the dashboard
  (they never contain tokens, names or texts).

A quiet `community-push` job is normal: every five minutes it looks at the
outbox and calls the function only when a row waits (since 28 December 2026).
Its runs with nothing to send show "0 rows" in `cron.job_run_details`, which a
daily job keeps short (`supabase/scheduling/cron_log_housekeeping.sql`).

## How it behaves

- **Who gets what.** Comments on one's posts and answers to one's chat
  messages are on by default; likes are off and, when on, come at most once
  an hour per post. Nothing comes from a member one blocked, or about one's
  own doings.
- **Private chats** (0026). Messages in one's private chats and invitations
  to a chat are on by default (two more switches in the Settings card). A
  private chat sends no "answer" notification: every joined member but the
  author hears of each message, unless they muted the chat (the mute is on
  the server). A message notification counts the unread messages of the
  chat ("3 new messages"); while one is waiting, the next message of the
  same chat updates it instead of queueing another. A chat of two is
  titled with the other person, a group with its name.
- **Language.** Each phone registers with the app's language; texts are
  written in it (English or Hebrew).
- **One per post or room.** A newer notification about the same post or
  room replaces the older one on the phone.
- **While the app is open** the phone shows nothing; the Activity bell and
  the room list refresh instead.
- **The phone's address** (from firebase_messaging 17, Dec 2026) is its
  Firebase Installation ID: 22 characters, no colon, from `register()` /
  `onRegistered`, switched on by `firebase_messaging_installation_id_enabled`
  in the Android manifest and `FirebaseMessagingInstallationIdEnabled` in
  Info.plist. Older app versions registered an FCM token (with a colon).
  Both live in `push_devices.token`; the sender sends an ID through FCM's
  `fid` field and a token through `token` (`_shared/fcm.ts`). With the ID
  switched on the app can no longer delete its old token, so registering an
  ID removes the same account's older tokens on that platform (0045);
  otherwise the phone would get everything twice.
- **Signing out** removes the phone from the account first. A session that
  ended elsewhere unregisters the phone from FCM; the server's next send to
  it fails and the server removes it.
- **Privacy.** The notification text (who, and up to 140 characters of the
  comment or message) passes through Google's FCM. The legal document lists
  it.
- **iPhone.** The app side is ready; it starts push on iOS once the build
  has `FIREBASE_IOS_API_KEY` and `FIREBASE_IOS_APP_ID` (from the Firebase
  console's iOS app). That needs an Apple developer account and an APNs
  key uploaded to Firebase: the steps are in [IOS.md](IOS.md), step 4.

## Replying from the notification (not built yet)

A Reply field in the notification itself would spare a trip into the app,
but it does not fit how pushes work today, and it cannot be checked
without phones:

- **Android.** The pushes are FCM *notification* messages, drawn by the
  system; the app's code does not run, so it cannot add actions. A Reply
  needs *data* messages that the app draws with flutter_local_notifications
  (an action with a text input), and a background handler that sends the
  reply. That handler runs in a separate isolate: it must start Supabase
  from the session saved on the phone, send, and update the notification,
  all without the app open.
- **iOS.** A notification category with a text input action works with the
  current pushes (`aps.category`), but the answer arrives through the
  system's notification delegate, which firebase_messaging and
  flutter_local_notifications both claim; one of them must hand it on.

Order of work when it is picked up: switch `community-push` to data
messages for chat messages only (comments and alerts stay as they are),
draw them in the app with a "Reply" action, queue a reply typed while the
app is closed (like the reminders' "Done", `DoneQueue`) and send it at the
next start if the background send fails, then the iOS category. Test on one
Android and one iPhone before turning it on.

## Code

| Part | Where |
|---|---|
| Tables, triggers, claim/finish | `supabase/migrations/0023_community_push.sql`; installation IDs replacing older tokens in `0045_push_installation_ids.sql`; private chat kinds in `0026_private_chats.sql`; meetup kinds (`meetup`, `meetup_renew`) and the meetups housekeeping in `push_claim` in `0028_meetups.sql` ([meetups.md](meetups.md)) |
| Vault secrets and the 5-minute schedule | `supabase/scheduling/community_push.sql` |
| Edge Function | `supabase/functions/community-push/`, `_shared/push_handler.ts`, `_shared/fcm.ts` |
| Phone side | `lib/notifications/push.dart` (`FirebasePushMessaging`, `PushRegistrar`), `notifications_host.dart` (taps, arrivals) |
| Sign-out hook | `beforeSignOutProvider` in `lib/auth/auth_controller.dart` |
| Settings card, preferences | `lib/features/community/members/community_push_card.dart`, `lib/services/community/data/push_preferences_repository.dart` |
| Opening a post or room | community module actions `post` and `room` |
| Tests | `supabase/tests/community_push_test.sql`, `supabase/tests/push_installation_ids_test.sql`, `supabase/functions/_tests/push.test.ts`, `test/notifications/push_test.dart` |
