# WeGotPets on iPhone

The app is one Flutter code base for Android and iPhone. Windows cannot
build for iPhone, so a Mac in the cloud does it: `.github/workflows/ios.yml`
builds on every push to `main` (or with "Run workflow" on GitHub's Actions
tab) and keeps an **unsigned** build as the artifact `WeGotPets-ios-unsigned`
for 14 days. That proves the iPhone app compiles. It cannot go on a phone
until it is signed.

## Ready today

- Bundle id `com.limi.petCompanion`, display name WeGotPets, iOS 13 or later,
  app icon from the WeGotPets pack, English and Hebrew (`CFBundleLocalizations`).
- Permission texts in `ios/Runner/Info.plist`: photo library, camera, saving
  to photos (the share sheet's "Save Image" needs it), and the export
  compliance answer (no special encryption) so TestFlight does not ask.
- Reminders: local notifications with the "In 15 min" action, and "Done"
  on meal, walk and medicine reminders (category `petloop_care`, registered
  in `FlutterNotificationPlatform.start`; both buttons run in the background
  isolate, which `ios/Runner/AppDelegate.swift` gives the plugins), at most
  60 waiting on iOS (Apple's limit
  is 64). iOS has no "Alarms & reminders" permission: reminders arrive on
  time once notifications are allowed.
- Calls, SMS, WhatsApp and web links open with `launchUrl`, which needs no
  extra settings.
- Push notifications, app side: `ios/Runner/Runner.entitlements`
  (`aps-environment`, set on the Runner target's three builds), the
  `remote-notification` background mode in `Info.plist`, and
  `FirebasePushMessaging` starting on iOS when `FIREBASE_IOS_API_KEY` and
  `FIREBASE_IOS_APP_ID` are in the build (see step 4 below). Without them
  the iPhone app runs without push, as before.

## When there is an iPhone and an Apple licence

The order to do all of this on the Mac, with the commands, is in
[MAC_RELEASE.md](MAC_RELEASE.md).

1. **Apple Developer Program** (USD 99 a year, enrolled by the owner).
   Create the app id `com.limi.petCompanion` and an App Store Connect app.
2. **Signing in the cloud build.** Add the signing certificate and the
   provisioning profile (or an App Store Connect API key) as GitHub secrets,
   and switch the workflow from `--no-codesign` to `flutter build ipa` with
   an export options file. Then upload to **TestFlight** from the workflow.
   The App ID needs the **Push Notifications** and **Associated Domains**
   capabilities, or signing fails on `ios/Runner/Runner.entitlements`
   (Associated Domains: shared links on `getpetloop.com` open the app; see
   `web_links/README.md`).
3. **Backend.** The repository secrets `SUPABASE_URL` and
   `SUPABASE_PUBLISHABLE_KEY` (the values of the local `env.json`) are
   needed for every build, signed or not: without them the workflow stops
   with an error rather than building an app with no server.
4. **Push notifications** (community comments, likes, chat answers). The
   app side is ready (see below); what is left needs the licence:
   - Apple Developer → Keys → create a key with *Apple Push Notifications
     service (APNs)*, download the `.p8` once and keep it private.
   - Firebase console → Project settings → *Your apps* → add an **iOS app**
     with bundle id `com.limi.petCompanion`. From its
     `GoogleService-Info.plist` (kept outside the repository, like
     `google-services.json`) copy `API_KEY` to `FIREBASE_IOS_API_KEY` and
     `GOOGLE_APP_ID` to `FIREBASE_IOS_APP_ID` in `env.json`.
   - Firebase → Project settings → *Cloud Messaging* → *Apple app
     configuration* → upload the `.p8` with its Key ID and your Team ID.
   - Add all the `FIREBASE_*` values of `env.json` as repository secrets
     (the workflow passes on whichever exist).

   Nothing changes on the server: the Edge Function already sends the iOS
   part of each message, and `push_devices` accepts `ios` phones.
5. **Hebrew permission texts.** The texts in `Info.plist` are English. Add
   `he.lproj/InfoPlist.strings` through Xcode (it must be registered in the
   project file, so do it on a Mac rather than by hand).
6. **Test on the phone**, the same list as on Android: sign-up and email
   confirmation, add a pet with a photo (camera and library), feeding and
   walks, the walk clock, reminders (allow, a reminder on time, "In 15 min",
   "Done" with the app open and closed, tapping opens the right page), emergency call / SMS / WhatsApp, PDF and
   lost-pet card sharing, the budget and basket, the first 30 days, Hebrew
   and English, and the back gesture (swipe from the edge).

Without a licence there is a free way to try a build on your own iPhone:
Sideloadly (Windows) re-signs the unsigned `.ipa` with a normal Apple ID.
Such an install expires after 7 days and has no push notifications (a
free Apple ID cannot use them); everything else works.
